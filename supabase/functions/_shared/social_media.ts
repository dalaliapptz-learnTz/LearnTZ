// Pure magic-byte verification for learner social-media uploads.
// Client-declared MIME types are never trusted: the verifier sniffs the
// actual leading bytes and only approves PNG/JPEG/WebP within size limits.

export const MAX_SOCIAL_MEDIA_BYTES = 10 * 1024 * 1024;

export type VerifiedMime = "image/png" | "image/jpeg" | "image/webp";

export interface MediaVerification {
  ok: boolean;
  mime?: VerifiedMime;
  reason?: string;
}

const PNG_SIGNATURE = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];

export function sniffImageMime(bytes: Uint8Array): VerifiedMime | null {
  if (bytes.length >= PNG_SIGNATURE.length &&
      PNG_SIGNATURE.every((b, i) => bytes[i] === b)) {
    return "image/png";
  }
  if (bytes.length >= 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) {
    return "image/jpeg";
  }
  if (bytes.length >= 12 &&
      bytes[0] === 0x52 && bytes[1] === 0x49 && bytes[2] === 0x46 && bytes[3] === 0x46 &&
      bytes[8] === 0x57 && bytes[9] === 0x45 && bytes[10] === 0x42 && bytes[11] === 0x50) {
    return "image/webp";
  }
  return null;
}

export function verifySocialMediaBytes(
  bytes: Uint8Array,
  declaredMime?: string | null,
): MediaVerification {
  if (bytes.length === 0) return { ok: false, reason: "empty_file" };
  if (bytes.length > MAX_SOCIAL_MEDIA_BYTES) {
    return { ok: false, reason: "file_too_large" };
  }
  const sniffed = sniffImageMime(bytes);
  if (sniffed === null) return { ok: false, reason: "unsupported_content" };
  if (declaredMime && declaredMime !== sniffed) {
    return { ok: false, reason: "content_mismatch" };
  }
  // PNG/JPEG/WebP decoders in clients reject truncated files; require a
  // minimal end marker so header-only spoofs do not pass.
  if (sniffed === "image/png") {
    const iend = [0x49, 0x45, 0x4e, 0x44, 0xae, 0x42, 0x60, 0x82];
    const tail = bytes.subarray(Math.max(0, bytes.length - 12));
    if (!iend.every((b, i) => tail[4 + i] === b)) {
      return { ok: false, reason: "truncated_or_invalid_image" };
    }
  } else if (sniffed === "image/jpeg") {
    if (!(bytes[bytes.length - 2] === 0xff && bytes[bytes.length - 1] === 0xd9)) {
      return { ok: false, reason: "truncated_or_invalid_image" };
    }
  }
  return { ok: true, mime: sniffed };
}

export interface MediaVerifierDeps {
  downloadObject: (path: string) => Promise<Uint8Array | null>;
  registerMedia: (
    learnerId: string,
    path: string,
    verifiedMime: VerifiedMime,
    sizeBytes: number,
  ) => Promise<{ ok: boolean; error?: string; mediaId?: string }>;
  rejectMedia: (path: string, reason: string) => Promise<void>;
  removeObject: (path: string) => Promise<void>;
}

const UUID_RE =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function parseMediaPath(
  path: string,
): { learnerId: string } | null {
  const parts = path.split("/");
  if (parts.length !== 3 || parts[0] !== "learners") return null;
  if (!UUID_RE.test(parts[1])) return null;
  return { learnerId: parts[1] };
}

export async function handleVerifySocialMedia(
  req: Request,
  deps: MediaVerifierDeps,
): Promise<Response> {
  const json = (status: number, body: Record<string, unknown>) =>
    new Response(JSON.stringify(body), {
      status,
      headers: { "Content-Type": "application/json" },
    });

  if (req.method !== "POST") return json(405, { error: "method_not_allowed" });

  let payload: { storage_path?: unknown; declared_mime?: unknown };
  try {
    payload = await req.json();
  } catch {
    return json(400, { error: "invalid_json" });
  }
  const path = payload.storage_path;
  if (typeof path !== "string") return json(400, { error: "storage_path_required" });
  const parsed = parseMediaPath(path);
  if (!parsed) return json(400, { error: "invalid_storage_path" });

  const rejectAndClean = async (reason: string) => {
    await deps.rejectMedia(path, reason);
    await deps.removeObject(path);
    return json(200, { status: "rejected", reason });
  };

  const bytes = await deps.downloadObject(path);
  if (bytes === null) return rejectAndClean("object_not_found");

  const declared = typeof payload.declared_mime === "string"
    ? payload.declared_mime
    : null;
  const result = verifySocialMediaBytes(bytes, declared);
  if (!result.ok || !result.mime) {
    return rejectAndClean(result.reason ?? "verification_failed");
  }

  const registered = await deps.registerMedia(
    parsed.learnerId,
    path,
    result.mime,
    bytes.length,
  );
  if (!registered.ok) {
    return json(502, { error: "registration_failed", detail: registered.error ?? null });
  }
  return json(200, {
    status: "approved",
    mime: result.mime,
    size: bytes.length,
    media_id: registered.mediaId ?? null,
  });
}
