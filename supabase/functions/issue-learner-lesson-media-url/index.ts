import { createClient } from "jsr:@supabase/supabase-js@2";

export const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

export const SIGNED_URL_TTL_SECONDS = 300;

export interface IssueMediaUrlDeps {
  authorizeWithJwt(args: {
    bearer: string;
    lessonId: string;
    learnerId: string;
    storagePath: string;
  }): Promise<string | null>;
  authorizeWithSessionToken(args: {
    lessonId: string;
    learnerId: string;
    storagePath: string;
    sessionToken: string;
  }): Promise<string | null>;
  mintSignedUrl(
    approvedPath: string,
    ttlSeconds: number,
  ): Promise<string | null>;
}

function createLiveDeps(): IssueMediaUrlDeps | null {
  const url = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? serviceKey;
  if (!url || !serviceKey || !anonKey) return null;

  const serviceClient = createClient(url, serviceKey, {
    auth: { persistSession: false },
  });

  return {
    async authorizeWithJwt({ bearer, lessonId, learnerId, storagePath }) {
      try {
        const res = await fetch(
          `${url}/rest/v1/rpc/get_learner_lesson_media_signed_path`,
          {
            method: "POST",
            headers: {
              "Content-Type": "application/json",
              Authorization: `Bearer ${bearer}`,
              apikey: anonKey,
            },
            body: JSON.stringify({
              p_lesson_id: lessonId,
              p_learner_id: learnerId,
              p_storage_path: storagePath,
              p_session_token: null,
            }),
          },
        );
        if (!res.ok) return null;
        const data = (await res.json()) as unknown;
        return typeof data === "string" && data.length > 0 ? data : null;
      } catch {
        return null;
      }
    },
    async authorizeWithSessionToken({
      lessonId,
      learnerId,
      storagePath,
      sessionToken,
    }) {
      const { data, error } = await serviceClient.rpc(
        "get_learner_lesson_media_signed_path",
        {
          p_lesson_id: lessonId,
          p_learner_id: learnerId,
          p_storage_path: storagePath,
          p_session_token: sessionToken,
        },
      );
      if (error || typeof data !== "string" || data.length === 0) return null;
      return data;
    },
    async mintSignedUrl(approvedPath, ttlSeconds) {
      const { data, error } = await serviceClient.storage
        .from("lesson-media")
        .createSignedUrl(approvedPath, ttlSeconds);
      if (error || !data?.signedUrl) return null;
      return data.signedUrl;
    },
  };
}

export async function handleIssueLearnerLessonMediaUrl(
  req: Request,
  deps: IssueMediaUrlDeps | null,
): Promise<Response> {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  const json = (status: number, body: Record<string, unknown>) =>
    new Response(JSON.stringify(body), {
      status,
      headers: { "Content-Type": "application/json", ...corsHeaders },
    });

  if (req.method !== "POST") {
    return json(405, { error: "method_not_allowed" });
  }

  const authHeader = req.headers.get("Authorization") ?? "";
  const bearer = authHeader.startsWith("Bearer ")
    ? authHeader.slice("Bearer ".length).trim()
    : "";
  if (bearer.length === 0) {
    return json(401, { error: "unauthorized" });
  }

  let payload: {
    lesson_id?: unknown;
    learner_id?: unknown;
    storage_path?: unknown;
    session_token?: unknown;
  };
  try {
    payload = await req.json();
  } catch {
    return json(400, { error: "invalid_json" });
  }

  const lessonId =
    typeof payload.lesson_id === "string" ? payload.lesson_id.trim() : "";
  const learnerId =
    typeof payload.learner_id === "string" ? payload.learner_id.trim() : "";
  const storagePath =
    typeof payload.storage_path === "string" ? payload.storage_path.trim() : "";
  const sessionToken =
    typeof payload.session_token === "string" &&
      payload.session_token.trim().length > 0
      ? payload.session_token.trim()
      : null;

  if (!lessonId) return json(400, { error: "lesson_id_required" });
  if (!learnerId) return json(400, { error: "learner_id_required" });
  if (!storagePath) return json(400, { error: "storage_path_required" });

  if (!deps) {
    return json(500, { error: "service_not_configured" });
  }

  const approvedPath = sessionToken
    ? await deps.authorizeWithSessionToken({
      lessonId,
      learnerId,
      storagePath,
      sessionToken,
    })
    : await deps.authorizeWithJwt({
      bearer,
      lessonId,
      learnerId,
      storagePath,
    });

  if (!approvedPath) {
    return json(403, { error: "forbidden" });
  }

  const signedUrl = await deps.mintSignedUrl(
    approvedPath,
    SIGNED_URL_TTL_SECONDS,
  );
  if (!signedUrl) {
    return json(500, { error: "signing_failed" });
  }

  return json(200, {
    signed_url: signedUrl,
    expires_in: SIGNED_URL_TTL_SECONDS,
  });
}

if (import.meta.main) {
  Deno.serve((req) => handleIssueLearnerLessonMediaUrl(req, createLiveDeps()));
}
