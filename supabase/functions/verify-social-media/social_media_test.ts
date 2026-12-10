import {
  handleVerifySocialMedia,
  MAX_SOCIAL_MEDIA_BYTES,
  verifySocialMediaBytes,
  type MediaVerifierDeps,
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
