// Pure magic-byte verification for learner social-media uploads.
// Client-declared MIME types are never trusted: the verifier sniffs the
// actual leading bytes and only approves PNG/JPEG/WebP (<=10MB) and
// MP4/WebM videos (<=50MB, <=300s) within per-kind limits.
// Teacher uploads (B2) share the same sniffing; only the path prefix,
// owner resolution, and register RPC differ.

export const MAX_SOCIAL_MEDIA_BYTES = 10 * 1024 * 1024;
export const MAX_SOCIAL_VIDEO_BYTES = 50 * 1024 * 1024;
export const MAX_SOCIAL_VIDEO_SECONDS = 300;

export type VerifiedMime =
  | "image/png" | "image/jpeg" | "image/webp" | "video/mp4" | "video/webm";

export interface MediaVerification {
  ok: boolean;
  mime?: VerifiedMime;
  reason?: string;
  durationSeconds?: number | null;
  width?: number | null;
  height?: number | null;
}

export function mediaKindOf(mime: string): "image" | "video" {
  return mime.startsWith("video/") ? "video" : "image";
}

function u32be(b: Uint8Array, o: number): number {
  return ((b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3]) >>> 0;
}
function u64be(b: Uint8Array, o: number): number {
  return u32be(b, o) * 4294967296 + u32be(b, o + 4);
}
function ascii(b: Uint8Array, s: number, e: number): string {
  let out = "";
  for (let i = s; i < e; i++) out += String.fromCharCode(b[i]);
  return out;
}

/** MP4: mvhd duration + first tkhd width/height (fixed 16.16). */
export function parseMp4Metadata(bytes: Uint8Array): {
  durationSeconds: number | null; width: number | null; height: number | null;
} {
  const out = { durationSeconds: null as number | null, width: null as number | null, height: null as number | null };
  const walk = (start: number, end: number, depth: number): void => {
    let p = start;
    while (p + 8 <= end && depth < 6) {
      let size = u32be(bytes, p);
      const type = ascii(bytes, p + 4, p + 8);
      let header = 8;
      if (size === 1 && p + 16 <= end) { size = u64be(bytes, p + 8); header = 16; }
      else if (size === 0) size = end - p;
      if (size < header) break;
      const body = p + header;
      const boxEnd = Math.min(end, p + size);
      if (type === "mvhd" && body + 4 <= boxEnd) {
        const version = bytes[body];
        if (version === 1 && body + 32 <= boxEnd) {
          const scale = u32be(bytes, body + 20);
          const dur = u64be(bytes, body + 24);
          if (scale > 0) out.durationSeconds = Math.round((dur / scale) * 100) / 100;
        } else if (body + 20 <= boxEnd) {
          const scale = u32be(bytes, body + 12);
          const dur = u32be(bytes, body + 16);
          if (scale > 0) out.durationSeconds = Math.round((dur / scale) * 100) / 100;
        }
      } else if (type === "tkhd" && out.width === null && body + 4 <= boxEnd) {
        const version = bytes[body];
        const wOff = version === 1 ? body + 92 : body + 76;
        if (wOff + 8 <= boxEnd) {
          out.width = Math.round(u32be(bytes, wOff) / 65536) || null;
          out.height = Math.round(u32be(bytes, wOff + 4) / 65536) || null;
        }
      } else if (["moov", "trak", "mdia", "minf", "stbl"].includes(type)) {
        walk(body, boxEnd, depth + 1);
      }
      if (size <= 0) break;
      p += size;
    }
  };
  try { walk(0, bytes.length, 0); } catch { /* keep nulls */ }
  return out;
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

/** WebM: EBML Duration (Segment>Info), best-effort; null when unknown. */
export function parseWebmDuration(bytes: Uint8Array): { durationSeconds: number | null } {
  try {
    const limit = Math.min(bytes.length, 1 << 20);
    let timecodeScale = 1000000;
    let duration = -1;
    const idHex = (o: number, len: number): string => {
      let s = "";
      for (let i = 0; i < len; i++) s += bytes[o + i].toString(16).padStart(2, "0");
      return s;
    };
    const idLen = (o: number): number => {
      const f = bytes[o];
      if (f & 0x80) return 1; if (f & 0x40) return 2;
      if (f & 0x20) return 3; if (f & 0x10) return 4; return 0;
    };
    const readSize = (o: number): { size: number; len: number } => {
      const f = bytes[o];
      let len = 0; let mask = 0;
      if (f & 0x80) { len = 1; mask = 0x7f; }
      else if (f & 0x40) { len = 2; mask = 0x3f; }
      else if (f & 0x20) { len = 3; mask = 0x1f; }
      else if (f & 0x10) { len = 4; mask = 0x0f; }
      else if (f & 0x08) { len = 5; mask = 0x07; }
      else if (f & 0x04) { len = 6; mask = 0x03; }
      else if (f & 0x02) { len = 7; mask = 0x01; }
      else return { size: -1, len: 0 };
      let size = f & mask;
      for (let i = 1; i < len; i++) size = size * 256 + bytes[o + i];
      if (size === Math.pow(2, 7 * len) - 1) size = -1;
      return { size, len };
    };
    const walk = (start: number, end: number, depth: number): void => {
      let p = start;
      while (p < end && depth < 5) {
        const il = idLen(p);
        if (!il) break;
        const id = idHex(p, il);
        const sz = readSize(p + il);
        if (sz.len === 0) break;
        const body = p + il + sz.len;
        const size = sz.size < 0 ? end - body : sz.size;
        const boxEnd = Math.min(end, body + size);
        if (id === "2ad7b1") {
          let v = 0;
          for (let i = body; i < boxEnd; i++) v = v * 256 + bytes[i];
          if (v > 0) timecodeScale = v;
        } else if (id === "4489") {
          if (boxEnd - body === 4) duration = new DataView(bytes.buffer, bytes.byteOffset + body, 4).getFloat32(0, false);
          else if (boxEnd - body === 8) duration = new DataView(bytes.buffer, bytes.byteOffset + body, 8).getFloat64(0, false);
        } else if (["18538067", "114d9b74", "1549a966"].includes(id)) {
          walk(body, boxEnd, depth + 1);
        }
        if (sz.size < 0) break;
        p = body + size;
      }
    };
    walk(0, limit, 0);
    if (duration >= 0 && timecodeScale > 0) {
      return { durationSeconds: Math.round((duration * timecodeScale) / 1e7) / 100 };
    }
  } catch { /* best-effort */ }
  return { durationSeconds: null };
}

export function sniffVideoMime(bytes: Uint8Array): VerifiedMime | null {
  if (bytes.length >= 12 && ascii(bytes, 4, 8) === "ftyp") return "video/mp4";
  if (bytes.length >= 4 && bytes[0] === 0x1a && bytes[1] === 0x45 &&
      bytes[2] === 0xdf && bytes[3] === 0xa3) return "video/webm";
  return null;
}

export function verifySocialMediaBytes(
  bytes: Uint8Array,
  declaredMime?: string | null,
): MediaVerification {
  if (bytes.length === 0) return { ok: false, reason: "empty_file" };
  const sniffed = sniffImageMime(bytes) ?? sniffVideoMime(bytes);
  if (sniffed === null) return { ok: false, reason: "unsupported_content" };
  const kind = mediaKindOf(sniffed);
  if (kind === "video" && bytes.length > MAX_SOCIAL_VIDEO_BYTES) {
    return { ok: false, reason: "file_too_large" };
  }
  if (kind === "image" && bytes.length > MAX_SOCIAL_MEDIA_BYTES) {
    return { ok: false, reason: "file_too_large" };
  }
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
  if (kind === "video") {
    const meta = sniffed === "video/mp4"
      ? parseMp4Metadata(bytes)
      : { ...parseWebmDuration(bytes), width: null, height: null };
    if (meta.durationSeconds !== null &&
        (meta.durationSeconds <= 0 || meta.durationSeconds > MAX_SOCIAL_VIDEO_SECONDS)) {
      return { ok: false, reason: "video_too_long" };
    }
    return {
      ok: true, mime: sniffed,
      durationSeconds: meta.durationSeconds,
      width: meta.width, height: meta.height,
    };
  }
  return { ok: true, mime: sniffed };
}

export interface MediaRegisterInfo {
  durationSeconds?: number | null;
  width?: number | null;
  height?: number | null;
  thumbnailStoragePath?: string | null;
}

// Caller-gate decision for the verify endpoint. Pure so it can be unit
// tested without Supabase: the production handler resolves each signal
// server-side and passes it here.
export interface VerifyCallerSignals {
  isServiceKey: boolean;
  hasSessionToken: boolean;
  sessionOwnsPath: boolean;
  hasUserBearer: boolean;
  userIsAuthorizedParent: boolean;
  userIsAdmin: boolean;
  /// B2: valid user JWT that owns the pending teacher row at this path
  /// (resolved server-side via can_teacher_verify_social_media as-user).
  userIsTeacherOwner?: boolean;
  userIsParentOwner?: boolean;
}

export function decideVerifyAuthorization(s: VerifyCallerSignals): boolean {
  if (s.isServiceKey) return true;
  if (s.hasSessionToken && s.sessionOwnsPath) return true;
  if (s.hasUserBearer && (s.userIsAuthorizedParent || s.userIsAdmin)) return true;
  if (s.hasUserBearer && s.userIsTeacherOwner) return true;
  if (s.hasUserBearer && s.userIsParentOwner) return true;
  return false;
}

export interface MediaVerifierDeps {
  downloadObject: (path: string) => Promise<Uint8Array | null>;
  registerMedia: (
    learnerId: string,
    path: string,
    verifiedMime: VerifiedMime,
    sizeBytes: number,
    info?: MediaRegisterInfo,
  ) => Promise<{ ok: boolean; error?: string; mediaId?: string }>;
  /// B2 teacher branch: registers approval of a teacher-owned pending row.
  registerTeacherMedia?: (
    teacherId: string,
    path: string,
    verifiedMime: VerifiedMime,
    sizeBytes: number,
    info?: MediaRegisterInfo,
  ) => Promise<{ ok: boolean; error?: string; mediaId?: string }>;
  registerParentMedia?: (
    parentId: string, path: string, verifiedMime: VerifiedMime, sizeBytes: number,
    info?: MediaRegisterInfo,
  ) => Promise<{ ok: boolean; error?: string; mediaId?: string }>;
  rejectMedia: (path: string, reason: string) => Promise<void>;
  removeObject: (path: string) => Promise<void>;
}

const UUID_RE =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function parseMediaPath(
  path: string,
): { learnerId: string } | { teacherId: string } | { parentId: string } | null {
  const parts = path.split("/");
  if (parts.length !== 3 || !UUID_RE.test(parts[1])) return null;
  if (parts[0] === "learners") return { learnerId: parts[1] };
  if (parts[0] === "teachers") return { teacherId: parts[1] };
  if (parts[0] === "parents") return { parentId: parts[1] };
  return null;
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

  let payload: {
    storage_path?: unknown;
    declared_mime?: unknown;
    thumbnail_storage_path?: unknown;
  };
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

  const thumb = typeof payload.thumbnail_storage_path === "string" &&
      payload.thumbnail_storage_path.length > 0
    ? payload.thumbnail_storage_path
    : null;
  const registerInfo: MediaRegisterInfo = {
    durationSeconds: result.durationSeconds ?? null,
    width: result.width ?? null,
    height: result.height ?? null,
    thumbnailStoragePath: thumb,
  };
  const registered = "teacherId" in parsed
    ? (deps.registerTeacherMedia
      ? await deps.registerTeacherMedia(
        parsed.teacherId, path, result.mime, bytes.length, registerInfo,
      )
      : { ok: false, error: "teacher_registration_not_configured" })
    : "parentId" in parsed
    ? (deps.registerParentMedia
      ? await deps.registerParentMedia(parsed.parentId, path, result.mime, bytes.length, registerInfo)
      : { ok: false, error: "parent_registration_not_configured" })
    : await deps.registerMedia(
      parsed.learnerId, path, result.mime, bytes.length, registerInfo,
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
