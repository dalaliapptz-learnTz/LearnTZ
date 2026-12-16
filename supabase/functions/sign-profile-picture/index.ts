import { createClient } from "jsr:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

Deno.serve(async (req) => {
  const json = (status: number, body: Record<string, unknown>) => new Response(JSON.stringify(body), {
    status, headers: { "Content-Type": "application/json", ...cors },
  });
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json(405, { error: "method_not_allowed" });
  const authorization = req.headers.get("Authorization") ?? "";
  if (!authorization.startsWith("Bearer ") || authorization === "Bearer ") return json(401, { error: "unauthorized" });
  let body: { storage_path?: unknown; viewer_kind?: unknown; viewer_learner_id?: unknown; session_token?: unknown };
  try { body = await req.json(); } catch { return json(400, { error: "invalid_json" }); }
  if (typeof body.storage_path !== "string" || !["learner", "teacher", "parent"].includes(String(body.viewer_kind))) {
    return json(400, { error: "invalid_request" });
  }
  const token = typeof body.session_token === "string" ? body.session_token : null;
  const url = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  if (!url || !serviceKey || !anonKey) return json(500, { error: "service_not_configured" });
  const service = createClient(url, serviceKey, { auth: { persistSession: false } });
  const params = {
    p_storage_path: body.storage_path,
    p_viewer_kind: body.viewer_kind,
    p_viewer_learner_id: typeof body.viewer_learner_id === "string" ? body.viewer_learner_id : null,
    p_session_token: token,
  };
  let approvedPath: string | null = null;
  if (token) {
    const { data, error } = await service.rpc("get_profile_picture_signed_path", params);
    if (!error && typeof data === "string") approvedPath = data;
  } else {
    try {
      const gate = body.viewer_kind === "parent"
        ? "get_parent_social_picture_signed_path"
        : "get_profile_picture_signed_path";
      const response = await fetch(`${url}/rest/v1/rpc/${gate}`, {
        method: "POST",
        headers: { "Content-Type": "application/json", Authorization: authorization, apikey: anonKey },
        body: JSON.stringify(body.viewer_kind === "parent"
          ? { p_storage_path: body.storage_path }
          : params),
      });
      if (response.ok) {
        const data: unknown = await response.json();
        if (typeof data === "string") approvedPath = data;
      }
    } catch { /* fail closed */ }
  }
  if (!approvedPath) return json(403, { error: "forbidden" });
  const { data: signed, error } = await service.storage.from("profile-pictures").createSignedUrl(approvedPath, 60);
  if (error || !signed?.signedUrl) return json(502, { error: "signing_failed" });
  return json(200, { url: signed.signedUrl, expires_in: 60 });
});
