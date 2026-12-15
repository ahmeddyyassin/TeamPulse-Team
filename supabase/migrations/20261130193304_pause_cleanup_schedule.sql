-- =============================================================================
-- Migration 6: pause_cleanup_schedule
--
-- Automatic photo cleanup is deferred for the MVP: its Edge Function
-- (cleanup-proof-images) is not deployed, so the hourly job from migration 5
-- would only call a missing function. This pauses the job; it does not delete it.
--
-- Nothing else changes. Deleted proofs are still added to
-- storage_cleanup_queue by the trigger, and submit_proof still refuses queued
-- photos. Their files simply stay in Storage until cleanup is turned back on.
--
-- To turn cleanup back on later: deploy the Edge Function (DATABASE_DESIGN.md
-- 14.4), then add a new migration that runs the same statement with active := true.
--
-- Never edit this file after it has been pushed: write a new migration.
-- =============================================================================

select cron.alter_job(
  job_id := (select jobid from cron.job where jobname = 'cleanup-proof-images'),
  active := false
);
