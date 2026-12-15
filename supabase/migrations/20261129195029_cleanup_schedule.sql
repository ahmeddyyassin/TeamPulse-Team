-- =============================================================================
-- Migration 5 of 5: cleanup_schedule
--
-- Every hour, calls the cleanup-proof-images Edge Function, which deletes
-- proof photos that are no longer needed:
--   - photos of deleted proofs (queued by the trigger in migration 2)
--   - uploads that no proof used within 24 hours
-- Source: DATABASE_DESIGN.md 14.4 and 14.6.
--
-- SQL can't delete Storage files, so the database only starts the job; the
-- Edge Function deletes the files through the Storage API.
--
-- No secrets are in this file. The job reads two values from Supabase Vault
-- (project_url and cleanup_secret), which are set once per project by hand.
-- Until both exist (for example on a fresh local database) the job does nothing.
--
-- Never edit this file after it has been pushed: write a new migration.
-- =============================================================================


-- pg_cron runs scheduled jobs; pg_net lets SQL make web requests.
-- Schemas as Supabase recommends.
create extension if not exists pg_cron with schema pg_catalog;
create extension if not exists pg_net  with schema extensions;


select cron.schedule(
  'cleanup-proof-images',
  '15 * * * *',   -- every hour at :15
  $$
  select net.http_post(
    url     := (select decrypted_secret from vault.decrypted_secrets where name = 'project_url')
               || '/functions/v1/cleanup-proof-images',
    headers := jsonb_build_object(
      'Content-Type',  'application/json',
      'Authorization', 'Bearer ' || (select decrypted_secret from vault.decrypted_secrets
                                     where name = 'cleanup_secret')
    ),
    body    := '{}'::jsonb
  )
  -- Skip quietly until both Vault values exist (for example on a fresh local database).
  where exists (select 1 from vault.decrypted_secrets where name = 'project_url')
    and exists (select 1 from vault.decrypted_secrets where name = 'cleanup_secret');
  $$
);
