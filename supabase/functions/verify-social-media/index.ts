import { createClient } from "jsr:@supabase/supabase-js@2";
import {
  handleVerifySocialMedia,
  type MediaVerifierDeps,
} from "../_shared/social_media.ts";

// Verifies a pending learner social-media upload: downloads the object with
// the service role, sniffs magic bytes (never trusts client MIME), then
// registers approval via RPC or rejects + deletes the object.

function serviceClient() {
  const url = Deno.env.get("SUPABASE_URL");
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !key) throw new Error("Supabase service credentials are not configured");
  return createClient(url, key, { auth: { persistSession: false } });
}

Deno.serve(async (req) => {
  // Caller gate (config.toml verify_jwt=false): allow the service-role
  // key, a session learner token in the body (verified below against the
  // pending row's owner), or a valid user JWT. Bare anon-key calls with
  // no token are rejected — the handler deletes objects on rejection.
  const url0 = Deno.env.get("SUPABASE_URL") ?? "";
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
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
  if (!authorized && sessionToken && payloadPath) {
    const { data, error } = await supabase.rpc("can_upload_social_media_object", {
      p_storage_path: payloadPath,
      p_session_token: sessionToken,
    }).single();
    if (!error && data === true) authorized = true;
  }
  if (!authorized && bearer && bearer !== anonKey && url0) {
    const userClient = createClient(url0, anonKey, {
      auth: { persistSession: false },
      global: { headers: { Authorization: `Bearer ${bearer}` } },
    });
    const { data } = await userClient.auth.getUser(bearer);
    if (data?.user) authorized = true;
  }
  if (!authorized) {
    return new Response(JSON.stringify({ error: "unauthorized" }), {
      status: 401,
      headers: { "Content-Type": "application/json" },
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
  return handleVerifySocialMedia(req, deps);
});
