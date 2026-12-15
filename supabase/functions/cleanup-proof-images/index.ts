// =============================================================================
// Edge Function: cleanup-proof-images (DATABASE_DESIGN.md 14.4)
//
// Deletes proof photos that are no longer needed. It's started every hour by
// the pg_cron job in migration 5 and runs on Supabase's servers, never in the app.
//
// Steps:
//   1. Refuse the request unless it carries the CLEANUP_SECRET.
//   2. Ask the database for a batch of paths that are safe to delete.
//   3. Delete those files through the Storage API.
//   4. Tell the database which paths were deleted, or that the batch failed.
//   5. Repeat until nothing is left, or 30 seconds have passed.
//
// Secrets come from the environment, never from this file:
//   CLEANUP_SECRET            set by the team (Edge Function secrets, or functions/.env locally)
//   SUPABASE_URL              provided automatically by Supabase
//   SUPABASE_SERVICE_ROLE_KEY provided automatically by Supabase; never leaves the server
// =============================================================================

import { createClient } from "npm:@supabase/supabase-js@2.49.4";

const BUCKET = "proof-images";
const BATCH_SIZE = 100;
const TIME_LIMIT_MS = 30_000;

// Compares two strings in constant time: it always checks every character,
// so the response time doesn't reveal how much of a guess was right.
function safeEqual(a: string, b: string): boolean {
  const x = new TextEncoder().encode(a);
  const y = new TextEncoder().encode(b);
  let diff = x.length ^ y.length;
  for (let i = 0; i < Math.max(x.length, y.length); i++) {
    diff |= (x[i] ?? 0) ^ (y[i] ?? 0);
  }
  return diff === 0;
}

function reply(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

Deno.serve(async (req) => {
  // 1. Only the scheduled job knows the secret.
  const secret = Deno.env.get("CLEANUP_SECRET") ?? "";
  const given = req.headers.get("Authorization") ?? "";
  if (secret === "" || !safeEqual(given, `Bearer ${secret}`)) {
    return reply(401, { error: "Unauthorized" });
  }

  // Admin client: the service role key may call the cleanup functions.
  const supabase = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false } },
  );

  const started = Date.now();
  let deleted = 0;
  let failed = 0;

  while (Date.now() - started < TIME_LIMIT_MS) {
    // 2. A batch of paths that no proof uses.
    const { data: paths, error: claimError } = await supabase
      .rpc("claim_proof_images_for_cleanup", { p_limit: BATCH_SIZE });
    if (claimError) {
      return reply(500, { error: claimError.message, deleted, failed });
    }
    if (!paths || paths.length === 0) break;

    // 3. Delete the files. A file that is already gone counts as success.
    const { error: removeError } = await supabase.storage.from(BUCKET).remove(paths);

    // 4. Report the result to the database.
    if (removeError) {
      await supabase.rpc("fail_proof_image_cleanup", {
        p_paths: paths,
        p_error: removeError.message,
      });
      failed += paths.length;
      break; // try again at the next scheduled run
    }
    await supabase.rpc("complete_proof_image_cleanup", { p_paths: paths });
    deleted += paths.length;
  }

  return reply(200, { deleted, failed });
});
