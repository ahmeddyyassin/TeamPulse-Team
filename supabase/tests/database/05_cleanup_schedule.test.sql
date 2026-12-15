-- =============================================================================
-- Tests for migration 5: cleanup_schedule (DATABASE_DESIGN.md 14.4 and 14.6),
-- and migration 6: pause_cleanup_schedule (the job is paused for the MVP).
-- Run with: supabase test db
--
-- These tests check the schedule only. The rules for which photos are safe
-- to delete are tested in file 02 (cleanup functions). Deleting the files
-- (the Edge Function) is manual test 24.
--
-- The job's SQL is run directly instead of waiting for the clock. pg_net only
-- sends a request after the transaction commits, and this file is rolled
-- back, so no request ever leaves the database.
-- =============================================================================

begin;

create extension if not exists pgtap with schema extensions;

select plan(12);


-- =============================================================================
-- Extensions and the job
-- =============================================================================
select is((select extnamespace::regnamespace::text from pg_extension where extname = 'pg_cron'),
  'pg_catalog', 'extensions: pg_cron is installed in pg_catalog');
select is((select extnamespace::regnamespace::text from pg_extension where extname = 'pg_net'),
  'extensions', 'extensions: pg_net is installed in extensions');

select is((select count(*)::int from cron.job where jobname = 'cleanup-proof-images'), 1,
  'job: the cleanup job exists once');
select is((select schedule from cron.job where jobname = 'cleanup-proof-images'), '15 * * * *',
  'job: it runs every hour at :15');
select ok((select not active from cron.job where jobname = 'cleanup-proof-images'),
  'job: it is paused (cleanup is deferred for the MVP, migration 6)');
select ok((select command like '%vault.decrypted_secrets%' and command not like '%Bearer ey%'
           from cron.job where jobname = 'cleanup-proof-images'),
  'job: it reads the URL and secret from Vault (no secret in the migration)');


-- =============================================================================
-- Without the Vault values (a fresh local database): the job does nothing
-- =============================================================================
create function pg_temp.run_job() returns void
language plpgsql as $$
begin
  execute (select command from cron.job where jobname = 'cleanup-proof-images');
end;
$$;

create function pg_temp.queued_requests() returns int
language sql as $$
  select count(*)::int from net.http_request_queue;
$$;

select is((select count(*)::int from vault.secrets where name in ('project_url', 'cleanup_secret')), 0,
  'no Vault values: none are set on a fresh database');

create temp table before_run as select pg_temp.queued_requests() as n;
select lives_ok($$ select pg_temp.run_job() $$, 'no Vault values: the job runs without an error');
select is(pg_temp.queued_requests(), (select n from before_run),
  'no Vault values: the job sends no request');


-- =============================================================================
-- With the Vault values (as in 14.6): the job calls the Edge Function
-- =============================================================================
select vault.create_secret('http://kong:8000', 'project_url');
select vault.create_secret('test-only-secret', 'cleanup_secret');

select pg_temp.run_job();

select is(pg_temp.queued_requests(), (select n from before_run) + 1,
  'with Vault values: the job sends one request');
select is(
  (select url || ' | ' || (headers ->> 'Authorization')
   from net.http_request_queue order by id desc limit 1),
  'http://kong:8000/functions/v1/cleanup-proof-images | Bearer test-only-secret',
  'with Vault values: it calls the cleanup function with the secret');


-- =============================================================================
-- App users can't see or change the schedule
-- =============================================================================
select ok(
  not has_schema_privilege('authenticated', 'cron', 'usage')
  and not has_schema_privilege('anon', 'cron', 'usage'),
  'privileges: app users cannot see or change scheduled jobs');


select * from finish();
rollback;
