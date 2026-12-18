import { createClient } from "jsr:@supabase/supabase-js@2";
import {
  decideVerifyAuthorization,
  handleVerifySocialMedia,
  parseMediaPath,
  type MediaVerifierDeps,
} from "../_shared/social_media.ts";

// Verifies a pending learner or teacher (B2) social-media upload: downloads
// the object with the service role, sniffs magic bytes (never trusts client
// MIME), then registers approval via RPC or rejects + deletes the object.

function serviceClient() {
  const url = Deno.env.get("SUPABASE_URL");
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !key) throw new Error("Supabase service credentials are not configured");
  return createClient(url, key, { auth: { persistSession: false } });
}

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

Deno.serve(async (req) => {
  // Browsers send a CORS preflight before the credentialed POST. It must
  // succeed without caller auth, otherwise Chrome blocks the real request
  // (function-edge logs showed `OPTIONS | 401` for every web upload).
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  // Caller gate (config.toml verify_jwt=false): allow the service-role
  // key, a session learner token in the body (verified below against the
  // pending row's owner), or a valid user JWT. Bare anon-key calls with
  // no token are rejected — the handler deletes objects on rejection.
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  const authHeader = req.headers.get("Authorization") ?? "";
  const bearer = authHeader.startsWith("Bearer ") ? authHeader.slice(7) : "";
  let authorized = bearer !== "" && bearer === serviceKey;
  const supabase = serviceClient();
  let sessionToken: string | null = null;
  let payloadPath: string | null = null;
  try {
    const body = await req.clone().json();
    if (typeof body?.session_token === "string") sessionToken = body.session_token;
    if (typeof body?.storage_path === "string") payloadPath = body.storage_path;
  } catch { /* handler will return invalid_json */ }

  // Resolve caller signals, then apply the pure decision in _shared. The
  // publishable-key system (`sb_publishable_*`) means the anon key is no
  // longer distinguishable from a bare client call by shape, so the parent
  // branch must validate the JWT *and* that this user is an authorized
  // parent (or admin) of the path owner — never any signed-in user.
  const signals = {
    isServiceKey: authorized,
    hasSessionToken: !!sessionToken,
    sessionOwnsPath: false,
    hasUserBearer: bearer !== "",
    userIsAuthorizedParent: false,
    userIsAdmin: false,
    userIsTeacherOwner: false,
    userIsParentOwner: false,
  };
  if (!authorized && sessionToken && payloadPath) {
    const { data, error } = await supabase.rpc("can_upload_social_media_object", {
      p_storage_path: payloadPath,
      p_session_token: sessionToken,
    }).single();
    if (!error && data === true) signals.sessionOwnsPath = true;
  }
  if (!authorized && bearer) {
    // Direct REST calls with the caller's JWT as the apikey-less bearer:
    // PostgREST evaluates auth.uid() from the JWT, which is exactly what
    // is_authorized_learner_parent / has_role check. Using a service-key
    // client with a header override is fragile under the publishable-key
    // system, so go straight to the REST endpoint.
    const baseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    // The apikey must be the publishable/anon key: PostgREST derives the
    // caller's role from `apikey` when it is a service/secret key, which
    // would make auth.uid() evaluate as service_role instead of the parent
    // and is_authorized_learner_parent would never match. The parent JWT
    // stays in Authorization so auth.uid() is the signed-in parent.
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? serviceKey;
    const rpcAsUser = async (fn: string, body: Record<string, unknown>) => {
      try {
        const res = await fetch(`${baseUrl}/rest/v1/rpc/${fn}`, {
          method: "POST",
          headers: {
            "Content-Type": "application/json",
            Authorization: `Bearer ${bearer}`,
            apikey: anonKey,
          },
          body: JSON.stringify(body),
        });
        if (!res.ok) return null;
        return await res.json() as unknown;
      } catch {
        return null;
      }
    };
    const userClient = createClient(baseUrl, serviceKey, {
      auth: { persistSession: false },
    });
    const { data } = await userClient.auth.getUser(bearer);
    if (data?.user) {
      const parsedPath = payloadPath ? parseMediaPath(payloadPath) : null;
      const owner = parsedPath && "learnerId" in parsedPath
        ? parsedPath.learnerId
        : null;
      if (owner) {
        const isParent = await rpcAsUser("is_authorized_learner_parent", {
          p_learner_id: owner,
        });
        if (isParent === true) signals.userIsAuthorizedParent = true;
      }
      // B2: a teacher verifying their OWN pending upload proves ownership
      // via can_teacher_verify_social_media evaluated as the caller (the
      // RPC keys on auth.uid()); it returns true only for the owner's own
      // pending teacher row at this exact path.
      if (payloadPath) {
        const isTeacherOwner = await rpcAsUser(
          "can_teacher_verify_social_media",
          { p_storage_path: payloadPath },
        );
        if (isTeacherOwner === true) signals.userIsTeacherOwner = true;
      if (payloadPath) {
        const isParentOwner = await rpcAsUser(
          "can_verify_parent_social_media", { p_storage_path: payloadPath },
        );
        if (isParentOwner === true) signals.userIsParentOwner = true;
      }
      }
      const isAdmin = await rpcAsUser("has_role", { p_role: "super_admin" });
      if (isAdmin === true) signals.userIsAdmin = true;
    }
  }
  authorized = decideVerifyAuthorization(signals);
  if (!authorized) {
    return new Response(JSON.stringify({ error: "unauthorized" }), {
      status: 401,
      headers: { "Content-Type": "application/json", ...corsHeaders },
    });
  }
  const deps: MediaVerifierDeps = {
    downloadObject: async (path) => {
      const { data, error } = await supabase.storage
        .from("social-media")
        .download(path);
      if (error || !data) return null;
      return new Uint8Array(await data.arrayBuffer());
    },
    registerMedia: async (learnerId, path, mime, size, info) => {
      const { data, error } = await supabase
        .rpc("register_social_media_upload", {
          p_learner_id: learnerId,
          p_storage_path: path,
          p_verified_mime: mime,
          p_file_size_bytes: size,
          p_duration_seconds: info?.durationSeconds ?? null,
          p_width: info?.width ?? null,
          p_height: info?.height ?? null,
          p_thumbnail_storage_path: info?.thumbnailStoragePath ?? null,
        })
        .single();
      if (error) return { ok: false, error: error.message };
      const row = data as { id?: string } | null;
      return { ok: true, mediaId: row?.id };
    },
    registerTeacherMedia: async (teacherId, path, mime, size, info) => {
      const { data, error } = await supabase
        .rpc("register_teacher_social_media_upload", {
          p_teacher_user_id: teacherId,
          p_storage_path: path,
          p_verified_mime: mime,
          p_file_size_bytes: size,
          p_duration_seconds: info?.durationSeconds ?? null,
          p_width: info?.width ?? null,
          p_height: info?.height ?? null,
          p_thumbnail_storage_path: info?.thumbnailStoragePath ?? null,
        })
        .single();
      if (error) return { ok: false, error: error.message };
      const row = data as { id?: string } | null;
      return { ok: true, mediaId: row?.id };
    },
    registerParentMedia: async (parentId, path, mime, size, info) => {
      const { data, error } = await supabase.rpc("register_parent_social_media_upload", {
        p_parent_user_id: parentId,
        p_storage_path: path,
        p_verified_mime: mime,
        p_file_size_bytes: size,
        p_duration_seconds: info?.durationSeconds ?? null,
        p_width: info?.width ?? null,
        p_height: info?.height ?? null,
        p_thumbnail_storage_path: info?.thumbnailStoragePath ?? null,
      }).single();
      if (error) return { ok: false, error: error.message };
      const row = data as { id?: string } | null;
      return { ok: true, mediaId: row?.id };
    },
    rejectMedia: async (path, reason) => {
      await supabase.rpc("reject_social_media_upload", {
        p_storage_path: path,
        p_reason: reason,
      });
    },
    removeObject: async (path) => {
      await supabase.storage.from("social-media").remove([path]);
    },
  };
  const response = await handleVerifySocialMedia(req, deps);
  for (const [name, value] of Object.entries(corsHeaders)) {
    response.headers.set(name, value);
  }
  return response;
});
