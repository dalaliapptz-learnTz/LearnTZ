import { createClient } from "jsr:@supabase/supabase-js@2";

// Session learners call PostgREST as anon and hold no auth JWT, so storage
// RLS cannot receive their session token. This gate re-checks visibility
// server-side via get_social_media_signed_path, then mints a short-lived
// signed URL with the service role. config.toml sets verify_jwt=false.
// Try `deno check` after deploy if jsr resolution differs.
//
// Parent-managed viewers pass no session token: the gate must then run AS
// the signed-in parent (can_access_social_learner checks auth.uid() via
// is_authorized_learner_parent / has_role), so that branch calls the RPC
// with the caller's JWT instead of the service client — otherwise auth.uid()
// is the service role and every parent-managed sign call 403s.
//
// B2 teacher viewers send viewer_kind='teacher' (teachers are real auth
// users, no learner id/session token): the gate runs as the caller via
// get_teacher_social_media_signed_path, which covers teacher-owned media
// and learner media on posts the teacher may view.
const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

Deno.serve(async (req) => {
  // Browsers preflight with OPTIONS before the credentialed POST; answer
  // it without auth so Chrome sends the real request.
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  const json = (status: number, body: Record<string, unknown>) =>
    new Response(JSON.stringify(body), {
      status,
      headers: { "Content-Type": "application/json", ...corsHeaders },
    });
  if (req.method !== "POST") return json(405, { error: "method_not_allowed" });
  const authHeader = req.headers.get("Authorization") ?? "";
  if (!authHeader.startsWith("Bearer ") || authHeader === "Bearer ") {
    return json(401, { error: "unauthorized" });
  }
  let payload: {
    storage_path?: unknown;
    viewer_learner_id?: unknown;
    viewer_kind?: unknown;
    session_token?: unknown;
  };
  try {
    payload = await req.json();
  } catch {
    return json(400, { error: "invalid_json" });
  }
  const path = payload.storage_path;
  const viewer = payload.viewer_learner_id;
  const isTeacherViewer = payload.viewer_kind === "teacher";
  const isParentViewer = payload.viewer_kind === "parent";
  if (typeof path !== "string") return json(400, { error: "storage_path_required" });
  if (!isTeacherViewer && !isParentViewer && typeof viewer !== "string") {
    return json(400, { error: "viewer_learner_id_required" });
  }
  const token = typeof payload.session_token === "string" ? payload.session_token : null;

  const url = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !serviceKey) {
    return json(500, { error: "service_not_configured" });
  }
  const supabase = createClient(url, serviceKey, {
    auth: { persistSession: false },
  });
  let approvedPath: string | null = null;
  if (isParentViewer) {
    if (token) return json(403, { error: "forbidden" });
    const bearer = authHeader.slice("Bearer ".length);
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? serviceKey;
    try {
      const res = await fetch(`${url}/rest/v1/rpc/get_parent_social_media_signed_path`, {
        method: "POST",
        headers: { "Content-Type": "application/json", Authorization: `Bearer ${bearer}`, apikey: anonKey },
        body: JSON.stringify({ p_storage_path: path }),
      });
      if (!res.ok) return json(403, { error: "forbidden" });
      const data = await res.json() as unknown;
      approvedPath = typeof data === "string" ? data : null;
    } catch { return json(403, { error: "forbidden" }); }
  } else if (isTeacherViewer) {
    // Teacher viewer: run the gate as the caller so auth.uid() inside
    // get_teacher_social_media_signed_path is the signed-in teacher. Same
    // publishable-key pattern as the parent branch below. A session token
    // is never valid for teachers (they hold real auth JWTs).
    if (token) return json(403, { error: "forbidden" });
    const bearer = authHeader.slice("Bearer ".length);
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? serviceKey;
    try {
      const res = await fetch(
        `${url}/rest/v1/rpc/get_teacher_social_media_signed_path`,
        {
          method: "POST",
          headers: {
            "Content-Type": "application/json",
            Authorization: `Bearer ${bearer}`,
            apikey: anonKey,
          },
          body: JSON.stringify({ p_storage_path: path }),
        },
      );
      if (!res.ok) return json(403, { error: "forbidden" });
      const data = await res.json() as unknown;
      approvedPath = typeof data === "string" ? data : null;
    } catch {
      return json(403, { error: "forbidden" });
    }
  } else if (token) {
    // Learner session token: validate_learner_session does not depend on
    // auth.uid(), so the service client can evaluate the gate.
    const { data, error } = await supabase
      .rpc("get_social_media_signed_path", {
        p_storage_path: path,
        p_viewer_learner_id: viewer,
        p_session_token: token,
      })
      .single();
    if (error) return json(403, { error: "forbidden", detail: error.message });
    approvedPath = data as string | null;
  } else {
    // Parent/admin viewer: run the gate as the caller so auth.uid() inside
    // can_access_social_learner is the signed-in parent. The apikey must be
    // the publishable/anon key (a service/secret apikey makes PostgREST
    // evaluate auth.uid() as service_role); the caller JWT stays in
    // Authorization. Same pattern as verify-social-media's rpcAsUser.
    const bearer = authHeader.slice("Bearer ".length);
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? serviceKey;
    try {
      const res = await fetch(`${url}/rest/v1/rpc/get_social_media_signed_path`, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Authorization: `Bearer ${bearer}`,
          apikey: anonKey,
        },
        body: JSON.stringify({
          p_storage_path: path,
          p_viewer_learner_id: viewer,
          p_session_token: null,
        }),
      });
      if (!res.ok) return json(403, { error: "forbidden" });
      const data = await res.json() as unknown;
      approvedPath = typeof data === "string" ? data : null;
    } catch {
      return json(403, { error: "forbidden" });
    }
  }
  if (!approvedPath) return json(403, { error: "forbidden" });

  // Per-kind expiry: 60s is fine for images/thumbnails; videos need longer
  // for progressive playback. Still short-lived and visibility-gated above.
  const lower = approvedPath.toLowerCase();
  const isVideo = lower.endsWith(".mp4") || lower.endsWith(".webm");
  const expiresIn = isVideo ? 3600 : 60;
  const { data: signed, error: signError } = await supabase.storage
    .from("social-media")
    .createSignedUrl(approvedPath, expiresIn);
  if (signError || !signed?.signedUrl) {
    return json(502, { error: "signing_failed", detail: signError?.message ?? null });
  }
  return json(200, {
    url: signed.signedUrl,
    storage_path: approvedPath,
    expires_in: expiresIn,
    media_kind: isVideo ? "video" : "image",
  });
});
