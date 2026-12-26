import {
  handleIssueLearnerLessonMediaUrl,
  SIGNED_URL_TTL_SECONDS,
  type IssueMediaUrlDeps,
} from "./index.ts";

function assertEquals(actual: unknown, expected: unknown): void {
  if (actual !== expected) {
    throw new Error(
      `Expected ${JSON.stringify(expected)}, got ${JSON.stringify(actual)}`,
    );
  }
}

interface FakeTracker {
  deps: IssueMediaUrlDeps;
  mintedPaths: Array<{ path: string; ttl: number }>;
}

function makeFakeDeps(options?: {
  validJwt?: string;
  validSessionToken?: string;
  allowedLessonId?: string;
  allowedLearnerId?: string;
  canonicalPath?: string;
}): FakeTracker {
  const validJwt = options?.validJwt ?? "valid-parent-jwt";
  const validToken = options?.validSessionToken ?? "alpha-valid-session";
  const allowedLesson = options?.allowedLessonId ?? "lesson-unlocked-2";
  const allowedLearner = options?.allowedLearnerId ?? "learner-alpha";
  const canonical = options?.canonicalPath ?? "teachers/t1/l2.pdf";
  const mintedPaths: Array<{ path: string; ttl: number }> = [];

  return {
    mintedPaths,
    deps: {
      authorizeWithJwt({ bearer, lessonId, learnerId, storagePath }) {
        if (bearer !== validJwt) return Promise.resolve(null);
        const cleaned = storagePath.startsWith("lesson-media/")
          ? storagePath.slice("lesson-media/".length)
          : storagePath;
        if (
          lessonId === allowedLesson &&
          learnerId === allowedLearner &&
          cleaned === canonical
        ) {
          return Promise.resolve(canonical);
        }
        return Promise.resolve(null);
      },
      authorizeWithSessionToken({
        lessonId,
        learnerId,
        storagePath,
        sessionToken,
      }) {
        if (sessionToken !== validToken) return Promise.resolve(null);
        const cleaned = storagePath.startsWith("lesson-media/")
          ? storagePath.slice("lesson-media/".length)
          : storagePath;
        if (
          lessonId === allowedLesson &&
          learnerId === allowedLearner &&
          cleaned === canonical
        ) {
          return Promise.resolve(canonical);
        }
        return Promise.resolve(null);
      },
      mintSignedUrl(approvedPath, ttlSeconds) {
        mintedPaths.push({ path: approvedPath, ttl: ttlSeconds });
        return Promise.resolve(
          `https://local.storage.test/object/sign/lesson-media/${approvedPath}?token=short-lived`,
        );
      },
    },
  };
}

function postReq(
  body: unknown,
  authHeader = "Bearer valid-parent-jwt",
): Request {
  const headers: Record<string, string> = {
    "Content-Type": "application/json",
  };
  if (authHeader) headers["Authorization"] = authHeader;
  return new Request("https://edge.local/issue-learner-lesson-media-url", {
    method: "POST",
    headers,
    body: typeof body === "string" ? body : JSON.stringify(body),
  });
}

Deno.test("1-2. missing or empty Bearer JWT returns 401 and mints nothing", async () => {
  const tracker = makeFakeDeps();
  for (const header of ["", "Bearer ", "Basic abc"]) {
    const res = await handleIssueLearnerLessonMediaUrl(
      postReq(
        { lesson_id: "l1", learner_id: "u1", storage_path: "teachers/t1/a.pdf" },
        header,
      ),
      tracker.deps,
    );
    assertEquals(res.status, 401);
  }
  assertEquals(tracker.mintedPaths.length, 0);
});

Deno.test("3-5. missing learner_id, lesson_id, or storage_path returns 400", async () => {
  const tracker = makeFakeDeps();
  const r1 = await handleIssueLearnerLessonMediaUrl(
    postReq({ lesson_id: "l1", storage_path: "teachers/t1/a.pdf" }),
    tracker.deps,
  );
  assertEquals(r1.status, 400);

  const r2 = await handleIssueLearnerLessonMediaUrl(
    postReq({ learner_id: "u1", storage_path: "teachers/t1/a.pdf" }),
    tracker.deps,
  );
  assertEquals(r2.status, 400);

  const r3 = await handleIssueLearnerLessonMediaUrl(
    postReq({ lesson_id: "l1", learner_id: "u1", storage_path: "   " }),
    tracker.deps,
  );
  assertEquals(r3.status, 400);
  assertEquals(tracker.mintedPaths.length, 0);
});

Deno.test("6-12. invalid JWT, unauthorized parent/guardian, bad session, sibling mismatch, locked/unpublished lesson, and wrong object path all return 403 without signing", async () => {
  const tracker = makeFakeDeps();
  const deniedCases: Array<{ body: Record<string, unknown>; auth?: string }> = [
    // Invalid / unauthorized parent JWT
    {
      auth: "Bearer wrong-parent-jwt",
      body: {
        lesson_id: "lesson-unlocked-2",
        learner_id: "learner-alpha",
        storage_path: "teachers/t1/l2.pdf",
      },
    },
    // Sibling progression mismatch (learner-beta is still locked on lesson 2!)
    {
      body: {
        lesson_id: "lesson-unlocked-2",
        learner_id: "learner-beta-locked",
        storage_path: "teachers/t1/l2.pdf",
      },
    },
    // Locked or unpublished lesson
    {
      body: {
        lesson_id: "lesson-draft-or-locked",
        learner_id: "learner-alpha",
        storage_path: "teachers/t1/l2.pdf",
      },
    },
    // Wrong / arbitrary storage path
    {
      body: {
        lesson_id: "lesson-unlocked-2",
        learner_id: "learner-alpha",
        storage_path: "teachers/t1/other-lesson.pdf",
      },
    },
    // Invalid learner session token
    {
      auth: "Bearer anon-publishable-key",
      body: {
        lesson_id: "lesson-unlocked-2",
        learner_id: "learner-alpha",
        storage_path: "teachers/t1/l2.pdf",
        session_token: "expired-or-forged-token",
      },
    },
  ];

  for (const c of deniedCases) {
    const res = await handleIssueLearnerLessonMediaUrl(
      postReq(c.body, c.auth),
      tracker.deps,
    );
    assertEquals(res.status, 403);
  }
  assertEquals(tracker.mintedPaths.length, 0);
});

Deno.test("13a. authorized parent + exact unlocked learner mints 300s signed URL for only approved canonical object without leaking secrets", async () => {
  const tracker = makeFakeDeps();
  const res = await handleIssueLearnerLessonMediaUrl(
    postReq({
      lesson_id: "lesson-unlocked-2",
      learner_id: "learner-alpha",
      storage_path: "lesson-media/teachers/t1/l2.pdf",
    }),
    tracker.deps,
  );
  assertEquals(res.status, 200);
  const body = (await res.json()) as Record<string, unknown>;
  assertEquals(body.expires_in, SIGNED_URL_TTL_SECONDS);
  assertEquals(SIGNED_URL_TTL_SECONDS, 300);
  assertEquals(
    body.signed_url,
    "https://local.storage.test/object/sign/lesson-media/teachers/t1/l2.pdf?token=short-lived",
  );
  // Response contains ONLY signed_url and expires_in (no service-role or DB internals)
  assertEquals(Object.keys(body).sort().join(","), "expires_in,signed_url");
  assertEquals(tracker.mintedPaths.length, 1);
  assertEquals(tracker.mintedPaths[0].path, "teachers/t1/l2.pdf");
  assertEquals(tracker.mintedPaths[0].ttl, 300);
});

Deno.test("13b. valid independent learner session token mints 300s signed URL for exact learner", async () => {
  const tracker = makeFakeDeps();
  const res = await handleIssueLearnerLessonMediaUrl(
    postReq(
      {
        lesson_id: "lesson-unlocked-2",
        learner_id: "learner-alpha",
        storage_path: "teachers/t1/l2.pdf",
        session_token: "alpha-valid-session",
      },
      "Bearer anon-publishable-key",
    ),
    tracker.deps,
  );
  assertEquals(res.status, 200);
  assertEquals(tracker.mintedPaths.length, 1);
  assertEquals(tracker.mintedPaths[0].path, "teachers/t1/l2.pdf");
});

Deno.test("14. non-POST methods return 405 and OPTIONS returns 200 without minting", async () => {
  const tracker = makeFakeDeps();
  const getRes = await handleIssueLearnerLessonMediaUrl(
    new Request("https://edge.local/issue-learner-lesson-media-url", {
      method: "GET",
      headers: { Authorization: "Bearer valid-parent-jwt" },
    }),
    tracker.deps,
  );
  assertEquals(getRes.status, 405);

  const optRes = await handleIssueLearnerLessonMediaUrl(
    new Request("https://edge.local/issue-learner-lesson-media-url", {
      method: "OPTIONS",
    }),
    tracker.deps,
  );
  assertEquals(optRes.status, 200);
  assertEquals(tracker.mintedPaths.length, 0);
});
