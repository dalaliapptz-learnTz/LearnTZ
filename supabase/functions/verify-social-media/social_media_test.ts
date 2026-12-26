import {
  decideVerifyAuthorization,
  handleVerifySocialMedia,
  MAX_SOCIAL_MEDIA_BYTES,
  verifySocialMediaBytes,
  type MediaVerifierDeps,
  type VerifyCallerSignals,
} from "../_shared/social_media.ts";

function assertEquals(actual: unknown, expected: unknown): void {
  if (actual !== expected) {
    throw new Error(`Expected ${JSON.stringify(expected)}, got ${JSON.stringify(actual)}`);
  }
}

function pngBytes(): Uint8Array {
  // Minimal PNG: signature + IHDR-ish payload + IEND chunk.
  const sig = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
  const crlf = [0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4e, 0x44, 0xae, 0x42, 0x60, 0x82];
  return new Uint8Array([...sig, 0x00, 0x00, 0x00, 0x0d, ...crlf]);
}

function jpegBytes(): Uint8Array {
  return new Uint8Array([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10, 0x4a, 0x46, 0xff, 0xd9]);
}

function webpBytes(): Uint8Array {
  return new Uint8Array([
    0x52, 0x49, 0x46, 0x46, 0x10, 0x00, 0x00, 0x00,
    0x57, 0x45, 0x42, 0x50, 0x56, 0x50, 0x38, 0x20,
  ]);
}

Deno.test("approves genuine png/jpeg/webp by magic bytes", () => {
  assertEquals(verifySocialMediaBytes(pngBytes(), "image/png").mime, "image/png");
  assertEquals(verifySocialMediaBytes(jpegBytes(), "image/jpeg").mime, "image/jpeg");
  assertEquals(verifySocialMediaBytes(webpBytes(), null).mime, "image/webp");
});

Deno.test("rejects disguised executable and svg content", () => {
  const exe = new Uint8Array([0x4d, 0x5a, 0x90, 0x00, 0x03, 0x00]);
  assertEquals(verifySocialMediaBytes(exe, "image/png").reason, "unsupported_content");
  const svg = new TextEncoder().encode("<svg xmlns='http://www.w3.org/1999/xhtml'><script>x</script></svg>");
  assertEquals(verifySocialMediaBytes(svg, "image/png").ok, false);
});

Deno.test("rejects declared/actual mismatch and oversize", () => {
  assertEquals(verifySocialMediaBytes(pngBytes(), "image/jpeg").reason, "content_mismatch");
  const big = new Uint8Array(MAX_SOCIAL_MEDIA_BYTES + 1);
  big.set(pngBytes());
  assertEquals(verifySocialMediaBytes(big, "image/png").reason, "file_too_large");
});

Deno.test("rejects truncated header-only spoof", () => {
  const headerOnly = new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
  assertEquals(verifySocialMediaBytes(headerOnly, "image/png").ok, false);
});

function fakeDeps(bytes: Uint8Array | null): MediaVerifierDeps & {
  calls: string[];
} {
  const calls: string[] = [];
  return {
    calls,
    downloadObject: () => Promise.resolve(bytes),
    registerMedia: (_l, _p, mime) => {
      calls.push(`register:${mime}`);
      return Promise.resolve({ ok: true });
    },
    rejectMedia: (_p, reason) => {
      calls.push(`reject:${reason}`);
      return Promise.resolve();
    },
    removeObject: () => {
      calls.push("remove");
      return Promise.resolve();
    },
  };
}

const PATH = "learners/12345678-1234-4234-8234-123456789abc/photo.png";

Deno.test("handler approves and registers valid png", async () => {
  const deps = fakeDeps(pngBytes());
  const req = new Request("https://edge.local/verify-social-media", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ storage_path: PATH, declared_mime: "image/png" }),
  });
  const resp = await handleVerifySocialMedia(req, deps);
  assertEquals(resp.status, 200);
  assertEquals(deps.calls.join(","), "register:image/png");
});

Deno.test("handler rejects, records, and deletes invalid content", async () => {
  const deps = fakeDeps(new TextEncoder().encode("not an image"));
  const req = new Request("https://edge.local/verify-social-media", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ storage_path: PATH }),
  });
  const resp = await handleVerifySocialMedia(req, deps);
  assertEquals(resp.status, 200);
  assertEquals(deps.calls.join(","), "reject:unsupported_content,remove");
});

Deno.test("handler rejects malformed paths without touching storage", async () => {
  const deps = fakeDeps(pngBytes());
  const req = new Request("https://edge.local/verify-social-media", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ storage_path: "../etc/passwd" }),
  });
  const resp = await handleVerifySocialMedia(req, deps);
  assertEquals(resp.status, 400);
  assertEquals(deps.calls.length, 0);
});

// --- Video helpers -----------------------------------------------------------
function box(type: string, body: number[]): number[] {
  const size = body.length + 8;
  return [
    (size >>> 24) & 0xff, (size >>> 16) & 0xff, (size >>> 8) & 0xff, size & 0xff,
    ...type.split("").map((c) => c.charCodeAt(0)), ...body,
  ];
}
function u32(n: number): number[] {
  return [(n >>> 24) & 0xff, (n >>> 16) & 0xff, (n >>> 8) & 0xff, n & 0xff];
}
function mp4Bytes(durationSec: number): Uint8Array {
  const ftyp = box("ftyp", [..."isom".split("").map((c) => c.charCodeAt(0)), 0, 0, 0, 0,
    ..."isom".split("").map((c) => c.charCodeAt(0))]);
  // mvhd v0: version/flags(4) ctime(4) mtime(4) timescale(4) duration(4)
  const mvhd = box("mvhd", [0, 0, 0, 0, ...u32(0), ...u32(0), ...u32(1000), ...u32(durationSec * 1000)]);
  // tkhd v0: width/height are last 8 bytes (16.16 fixed)
  const tkhdBody = new Array(84).fill(0);
  tkhdBody[76] = 640 >> 8; tkhdBody[77] = 640 & 0xff; // 640.0 in 16.16 at +8? set below properly
  const tkhd = box("tkhd", [0, 0, 0, 0, ...new Array(72).fill(0), ...u32(640 << 16), ...u32(360 << 16)]);
  void tkhdBody;
  const moov = box("moov", [...mvhd, ...box("trak", tkhd)]);
  return new Uint8Array([...ftyp, ...moov]);
}
function webmBytes(): Uint8Array {
  // EBML(size4: DocTypeVersion) + Segment(unknown size)>Info>Duration f64 4.0
  return new Uint8Array([
    0x1a, 0x45, 0xdf, 0xa3, 0x84, 0x42, 0x86, 0x81, 0x01, // EBML header
    0x18, 0x53, 0x80, 0x67, 0xff, // Segment, unknown size
    0x15, 0x49, 0xa9, 0x66, 0x93, // Info, size 19
    0x2a, 0xd7, 0xb1, 0x83, 0x0f, 0x42, 0x40, // TimecodeScale = 1000000
    0x44, 0x89, 0x88, 0x40, 0xaf, 0x40, 0x00, 0x00, 0x00, 0x00, 0x00, // Duration f64 = 4000.0 (x1e6ns = 4s)
  ]);
}

Deno.test("approves genuine mp4 with parsed duration/dimensions", () => {
  const r = verifySocialMediaBytes(mp4Bytes(4), "video/mp4");
  assertEquals(r.ok, true);
  assertEquals(r.mime, "video/mp4");
  assertEquals(r.durationSeconds, 4);
  assertEquals(r.width, 640);
  assertEquals(r.height, 360);
});

Deno.test("rejects mp4 longer than 300s and declared mismatch", () => {
  assertEquals(verifySocialMediaBytes(mp4Bytes(301), "video/mp4").reason, "video_too_long");
  assertEquals(verifySocialMediaBytes(mp4Bytes(4), "video/webm").reason, "content_mismatch");
});

Deno.test("approves webm by EBML magic with duration", () => {
  const r = verifySocialMediaBytes(webmBytes(), "video/webm");
  assertEquals(r.ok, true);
  assertEquals(r.mime, "video/webm");
  assertEquals(r.durationSeconds, 4);
});

Deno.test("sniffVideoMime ftyp + EBML", async () => {
  const { sniffVideoMime } = await import("../_shared/social_media.ts");
  assertEquals(sniffVideoMime(mp4Bytes(1)), "video/mp4");
  assertEquals(sniffVideoMime(webmBytes()), "video/webm");
  assertEquals(sniffVideoMime(pngBytes()), null);
});

// --- Verify caller gate ----------------------------------------------------
function gateSignals(patch: Partial<VerifyCallerSignals>): VerifyCallerSignals {
  return {
    isServiceKey: false,
    hasSessionToken: false,
    sessionOwnsPath: false,
    hasUserBearer: false,
    userIsAuthorizedParent: false,
    userIsAdmin: false,
    ...patch,
  };
}

Deno.test("verify gate allows service key", () => {
  assertEquals(decideVerifyAuthorization(gateSignals({ isServiceKey: true })), true);
});

Deno.test("verify gate allows session-owner token, rejects foreign session", () => {
  assertEquals(
    decideVerifyAuthorization(gateSignals({ hasSessionToken: true, sessionOwnsPath: true })),
    true,
  );
  assertEquals(
    decideVerifyAuthorization(gateSignals({ hasSessionToken: true, sessionOwnsPath: false })),
    false,
  );
});

Deno.test("verify gate allows authorized parent or admin JWT only", () => {
  assertEquals(
    decideVerifyAuthorization(gateSignals({ hasUserBearer: true, userIsAuthorizedParent: true })),
    true,
  );
  assertEquals(
    decideVerifyAuthorization(gateSignals({ hasUserBearer: true, userIsAdmin: true })),
    true,
  );
  // Any other signed-in user must not verify someone else's media.
  assertEquals(decideVerifyAuthorization(gateSignals({ hasUserBearer: true })), false);
});

Deno.test("verify gate rejects publishable-key / no-credential calls", () => {
  assertEquals(decideVerifyAuthorization(gateSignals({})), false);
});

// --- B2 teacher media ---------------------------------------------------------
const TEACHER_PATH =
  "teachers/22345678-1234-4234-8234-123456789abc/photo.png";
const TEACHER_ID = "22345678-1234-4234-8234-123456789abc";

Deno.test("handler approves teacher png via teacher registration", async () => {
  const calls: string[] = [];
  const deps: MediaVerifierDeps = {
    downloadObject: () => Promise.resolve(pngBytes()),
    registerMedia: () => Promise.resolve({ ok: true }),
    registerTeacherMedia: (_t, _p, mime) => {
      calls.push(`teacher-register:${mime}`);
      return Promise.resolve({ ok: true, mediaId: "media-t1" });
    },
    rejectMedia: (_p, reason) => {
      calls.push(`reject:${reason}`);
      return Promise.resolve();
    },
    removeObject: () => Promise.resolve(),
  };
  const req = new Request("https://edge.local/verify-social-media", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ storage_path: TEACHER_PATH, declared_mime: "image/png" }),
  });
  const resp = await handleVerifySocialMedia(req, deps);
  assertEquals(resp.status, 200);
  assertEquals(calls.join(","), "teacher-register:image/png");
});

Deno.test("handler rejects teacher path content via shared reject path", async () => {
  const calls: string[] = [];
  const deps: MediaVerifierDeps = {
    downloadObject: () => Promise.resolve(new TextEncoder().encode("exe")),
    registerMedia: () => Promise.resolve({ ok: true }),
    registerTeacherMedia: () => Promise.resolve({ ok: true }),
    rejectMedia: (_p, reason) => {
      calls.push(`reject:${reason}`);
      return Promise.resolve();
    },
    removeObject: () => {
      calls.push("remove");
      return Promise.resolve();
    },
  };
  const req = new Request("https://edge.local/verify-social-media", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ storage_path: TEACHER_PATH }),
  });
  const resp = await handleVerifySocialMedia(req, deps);
  assertEquals(resp.status, 200);
  assertEquals(calls.join(","), "reject:unsupported_content,remove");
});

Deno.test("parseMediaPath resolves teacher prefix and rejects forgeries", async () => {
  const { parseMediaPath } = await import("../_shared/social_media.ts");
  const parsed = parseMediaPath(TEACHER_PATH);
  assertEquals(parsed && "teacherId" in parsed ? parsed.teacherId : null, TEACHER_ID);
  assertEquals(parseMediaPath("teachers/not-a-uuid/photo.png"), null);
  assertEquals(parseMediaPath("admins/" + TEACHER_ID + "/photo.png"), null);
  assertEquals(parseMediaPath("teachers/" + TEACHER_ID + "/nested/photo.png"), null);
});

Deno.test("parent media verification requires the authenticated owner signal", async () => {
  const { parseMediaPath } = await import("../_shared/social_media.ts");
  const path = `parents/${TEACHER_ID}/photo.jpg`;
  const parsed = parseMediaPath(path);
  assertEquals(parsed && "parentId" in parsed ? parsed.parentId : null, TEACHER_ID);
  assertEquals(parseMediaPath(`parents/${TEACHER_ID}/nested/photo.jpg`), null);
  assertEquals(decideVerifyAuthorization(gateSignals({ hasUserBearer: true })), false);
  assertEquals(decideVerifyAuthorization(gateSignals({ hasUserBearer: true, userIsParentOwner: true })), true);
});

Deno.test("parent media verification registers against the parent actor id", async () => {
  let registeredOwner: string | null = null;
  const req = new Request("https://edge.local/verify-social-media", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ storage_path: `parents/${TEACHER_ID}/image.png`, declared_mime: "image/png" }),
  });
  const deps: MediaVerifierDeps = {
    downloadObject: async () => pngBytes(),
    registerMedia: async () => ({ ok: false, error: "wrong learner path" }),
    registerParentMedia: async (owner, _path, _mime, _size) => {
      registeredOwner = owner;
      return { ok: true, mediaId: "parent-media" };
    },
    rejectMedia: async () => {},
    removeObject: async () => {},
  };
  const response = await handleVerifySocialMedia(req, deps);
  assertEquals(response.status, 200);
  assertEquals(registeredOwner, TEACHER_ID);
});

Deno.test("verify gate allows teacher owner JWT, rejects bare bearer", () => {
  assertEquals(
    decideVerifyAuthorization(
      gateSignals({ hasUserBearer: true, userIsTeacherOwner: true }),
    ),
    true,
  );
  assertEquals(
    decideVerifyAuthorization(gateSignals({ hasUserBearer: true })),
    false,
  );
});

