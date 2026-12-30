import { createClient } from "jsr:@supabase/supabase-js@2";
import { sniffImageMime } from "../_shared/social_media.ts";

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
  let body: { storage_path?: unknown; session_token?: unknown };
  try { body = await req.json(); } catch { return json(400, { error: "invalid_json" }); }
  if (typeof body.storage_path !== "string") return json(400, { error: "storage_path_required" });
  const token = typeof body.session_token === "string" ? body.session_token : null;
  const url = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  if (!url || !serviceKey || !anonKey) return json(500, { error: "service_not_configured" });
  const service = createClient(url, serviceKey, { auth: { persistSession: false } });

  let allowed = false;
  if (token) {
    const { data, error } = await service.rpc("can_verify_profile_picture_upload", {
      p_storage_path: body.storage_path, p_session_token: token,
    });
    allowed = !error && data === true;
  } else {
    try {
      const response = await fetch(`${url}/rest/v1/rpc/can_verify_profile_picture_upload`, {
        method: "POST",
        headers: { "Content-Type": "application/json", Authorization: authorization, apikey: anonKey },
        body: JSON.stringify({ p_storage_path: body.storage_path, p_session_token: null }),
      });
      allowed = response.ok && await response.json() === true;
    } catch { /* fail closed */ }
  }
  if (!allowed) return json(403, { error: "forbidden" });

  const { data: object, error: downloadError } = await service.storage.from("profile-pictures").download(body.storage_path);
  if (downloadError || !object) return json(404, { error: "upload_not_found" });
  const bytes = new Uint8Array(await object.arrayBuffer());
  const mime = sniffImageMime(bytes);
  if (!mime || bytes.length > 5 * 1024 * 1024) {
    await service.rpc("reject_profile_picture_upload", { p_storage_path: body.storage_path });
    await service.storage.from("profile-pictures").remove([body.storage_path]);
    return json(415, { error: "unsupported_or_invalid_image" });
  }
  const { error: registerError } = await service.rpc("register_profile_picture_upload", {
    p_storage_path: body.storage_path, p_verified_mime: mime, p_file_size_bytes: bytes.length,
  });
  if (registerError) {
    await service.rpc("reject_profile_picture_upload", { p_storage_path: body.storage_path });
    await service.storage.from("profile-pictures").remove([body.storage_path]);
    return json(422, { error: "verification_failed" });
  }
  return json(200, { status: "approved", mime_type: mime });
});
