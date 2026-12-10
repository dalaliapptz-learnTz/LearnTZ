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
  const supabase = serviceClient();
  const deps: MediaVerifierDeps = {
    downloadObject: async (path) => {
      const { data, error } = await supabase.storage
        .from("social-media")
        .download(path);
      if (error || !data) return null;
      return new Uint8Array(await data.arrayBuffer());
    },
    registerMedia: async (learnerId, path, mime, size) => {
      const { data, error } = await supabase
        .rpc("register_social_media_upload", {
          p_learner_id: learnerId,
          p_storage_path: path,
          p_verified_mime: mime,
          p_file_size_bytes: size,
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
