-- =============================================================================
-- Migration 2 of 5: functions_and_triggers
--
-- Source: DATABASE_DESIGN.md sections 9 (helpers), 10 (triggers),
-- 11 (RPC and cleanup functions) and 11.9 (who may call them).
--
-- Every security definer function:
--   * uses set search_path = '' and full names (public.tasks), and
--   * checks permissions itself before changing anything.
--
-- Row Level Security and table grants come in migration 3.
-- Never edit this file after it has been pushed: write a new migration.
-- =============================================================================


-- =============================================================================
-- 1. Helper functions (section 9)
-- Used by RLS policies (migration 3) and Storage policies (migration 4).
-- security definer lets them read project_members without looping through
-- that table's own RLS policy.
-- =============================================================================

-- Is the current user a member of this project?
create function public.is_project_member(p_project_id uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.project_members
    where project_id = p_project_id
      and user_id = (select auth.uid())
  );
$$;

-- Is the current user a leader of this project? (The owner is always a leader.)
create function public.is_project_leader(p_project_id uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.project_members
    where project_id = p_project_id
      and user_id = (select auth.uid())
      and role = 'leader'
  );
$$;

-- Is the current user the owner of this project?
create function public.is_project_owner(p_project_id uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.projects
    where id = p_project_id
      and owner_id = (select auth.uid())
  );
$$;

-- Do the current user and p_user_id share at least one project?
-- Used by the profiles policy, so strangers can't list users.
create function public.shares_project_with(p_user_id uuid)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1
    from public.project_members me
    join public.project_members them on them.project_id = me.project_id
    where me.user_id   = (select auth.uid())
      and them.user_id = p_user_id
  );
$$;

-- Reads one folder of a storage path as a uuid; returns null for invalid
-- paths instead of failing. Path format: {project_id}/{task_id}/{user_id}/{file}
create function public.storage_path_uuid(p_name text, p_part int)
returns uuid
language plpgsql stable set search_path = ''
as $$
begin
  return (storage.foldername(p_name))[p_part]::uuid;
exception when others then
  return null;
end;
$$;


-- =============================================================================
-- 2. Triggers (section 10)
-- =============================================================================

-- 10.1 Create a profile when a user signs up. The app passes the name in
-- signUp(data: {'full_name': ...}); without one, 'New user' is used.
create function public.handle_new_user()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name)
  values (
    new.id,
    left(coalesce(nullif(btrim(new.raw_user_meta_data ->> 'full_name'), ''), 'New user'), 100)
  );
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();


-- 10.2 Make the owner a leader when a project is created.
create function public.handle_new_project()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.project_members (project_id, user_id, role)
  values (new.id, new.owner_id, 'leader');
  return new;
end;
$$;

create trigger on_project_created
  after insert on public.projects
  for each row execute function public.handle_new_project();


-- 10.3 New tasks: start as to-do, future deadline, assignee is a member.
create function public.guard_task_insert()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  if new.status <> 'todo' then
    raise exception 'A new task must start as to-do' using errcode = '23514';
  end if;

  if new.due_date <= now() then
    raise exception 'The deadline must be in the future' using errcode = '23514';
  end if;

  if new.assignee_id is not null and not exists (
       select 1 from public.project_members
       where project_id = new.project_id and user_id = new.assignee_id)
  then
    raise exception 'A task can only be assigned to a member of its project'
      using errcode = '23514';
  end if;

  return new;
end;
$$;

create trigger tasks_guard_insert
  before insert on public.tasks
  for each row execute function public.guard_task_insert();


-- 10.4 The workflow guard: checks EVERY task update, whoever makes it.
create function public.guard_task_update()
returns trigger
language plpgsql security definer set search_path = ''
as $$
declare
  v_has_pending   boolean;
  v_latest_proof  public.proof_status;
begin
  select exists (
    select 1 from public.proofs_of_work
    where task_id = new.id and status = 'pending'
  ) into v_has_pending;

  -- 1. A changed deadline must be in the future.
  if new.due_date is distinct from old.due_date and new.due_date <= now() then
    raise exception 'The deadline must be in the future' using errcode = '23514';
  end if;

  -- 2. Reassigning
  if new.assignee_id is distinct from old.assignee_id then
    if v_has_pending then
      raise exception 'A proof is waiting for review. Review it before reassigning the task.'
        using errcode = '23514';
    end if;

    if old.status = 'done' and new.assignee_id is not null then
      raise exception 'Reopen the task before reassigning it' using errcode = '23514';
    end if;

    if new.assignee_id is not null and not exists (
         select 1 from public.project_members
         where project_id = new.project_id and user_id = new.assignee_id)
    then
      raise exception 'A task can only be assigned to a member of its project'
        using errcode = '23514';
    end if;

    -- The new assignee (or nobody) starts from the beginning.
    if old.status in ('in_progress', 'submitted') then
      new.status := 'todo';
    end if;
  end if;

  -- 3. Status may only change along the workflow (DATABASE_DESIGN.md 10.4).
  if new.status is distinct from old.status then
    select status into v_latest_proof
    from public.proofs_of_work
    where task_id = new.id
    order by created_at desc
    limit 1;

    if not (
         (old.status = 'todo'        and new.status = 'in_progress')
      or (old.status = 'in_progress' and new.status = 'submitted'   and v_has_pending)
      or (old.status = 'submitted'   and new.status = 'in_progress' and not v_has_pending)
      or (old.status = 'submitted'   and new.status = 'done'
          and not v_has_pending and v_latest_proof = 'approved')
      or (old.status = 'done'        and new.status in ('todo', 'in_progress'))
      or (old.status in ('in_progress', 'submitted') and new.status = 'todo'
          and new.assignee_id is distinct from old.assignee_id and not v_has_pending)
    ) then
      raise exception 'A task cannot move from % to %', old.status, new.status
        using errcode = '23514';
    end if;
  end if;

  return new;
end;
$$;

create trigger tasks_guard_update
  before update on public.tasks
  for each row execute function public.guard_task_update();


-- 10.5 When a member leaves or is removed: withdraw their pending proofs,
-- then unassign their unfinished tasks (10.4 resets those to 'todo').
-- Their finished tasks keep them as assignee, for history.
create function public.handle_member_removed()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  -- The whole project is being deleted: cascades remove everything anyway.
  if not exists (select 1 from public.projects where id = old.project_id) then
    return old;
  end if;

  -- 1. Withdraw their pending proofs (must happen before step 2).
  delete from public.proofs_of_work p
   using public.tasks t
   where p.task_id    = t.id
     and t.project_id = old.project_id
     and p.user_id    = old.user_id
     and p.status     = 'pending';

  -- 2. Unassign their unfinished tasks.
  update public.tasks
     set assignee_id = null
   where project_id  = old.project_id
     and assignee_id = old.user_id
     and status <> 'done';

  return old;
end;
$$;

create trigger on_member_removed
  after delete on public.project_members
  for each row execute function public.handle_member_removed();


-- 10.6 Queue the photo for deletion whenever a proof is deleted.
create function public.queue_proof_image_cleanup()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  insert into public.storage_cleanup_queue (path, reason)
  values (old.image_path, 'proof_deleted')
  on conflict (path) do nothing;
  return old;
end;
$$;

create trigger on_proof_deleted
  after delete on public.proofs_of_work
  for each row execute function public.queue_proof_image_cleanup();


-- 10.7 Keep updated_at current.
create function public.set_updated_at()
returns trigger
language plpgsql set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

create trigger profiles_set_updated_at before update on public.profiles
  for each row execute function public.set_updated_at();
create trigger projects_set_updated_at before update on public.projects
  for each row execute function public.set_updated_at();
create trigger tasks_set_updated_at    before update on public.tasks
  for each row execute function public.set_updated_at();


-- 10.8 Before an account is deleted, remove the user from every project,
-- so the member-removal rules (10.5) run first. Otherwise the automatic
-- deletes could run in an order that the workflow guard rejects.
create function public.handle_profile_deleting()
returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  delete from public.project_members where user_id = old.id;
  return old;
end;
$$;

create trigger on_profile_deleting
  before delete on public.profiles
  for each row execute function public.handle_profile_deleting();


-- =============================================================================
-- 3. App functions (RPC, section 11)
-- Called from Flutter with supabase.rpc('name', params: {...}).
-- Error messages are written so the app can show them directly.
-- =============================================================================

-- 11.1 Leaders add a registered user by email. Returns their id and name,
-- so the app can show "Added: Sara Ali". Adding an existing member does nothing.
create function public.add_member_by_email(p_project_id uuid, p_email text)
returns table (added_user_id uuid, added_full_name text)
language plpgsql security definer set search_path = ''
as $$
declare
  v_user_id uuid;
begin
  if not public.is_project_leader(p_project_id) then
    raise exception 'Only project leaders can add members' using errcode = '42501';
  end if;

  select u.id into v_user_id
  from auth.users u
  where lower(u.email) = lower(btrim(p_email));

  if v_user_id is null then
    raise exception 'No TeamPulse account uses this email' using errcode = 'P0002';
  end if;

  insert into public.project_members (project_id, user_id, role)
  values (p_project_id, v_user_id, 'member')
  on conflict (project_id, user_id) do nothing;

  return query
    select p.id, p.full_name from public.profiles p where p.id = v_user_id;
end;
$$;


-- 11.2 The owner promotes or demotes a member. The owner always stays a leader.
create function public.set_member_role(
  p_project_id uuid, p_user_id uuid, p_role public.member_role)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if not public.is_project_owner(p_project_id) then
    raise exception 'Only the project owner can change roles' using errcode = '42501';
  end if;

  if p_user_id = (select owner_id from public.projects where id = p_project_id) then
    raise exception 'The project owner always stays a leader' using errcode = '42501';
  end if;

  update public.project_members
     set role = p_role
   where project_id = p_project_id and user_id = p_user_id;

  if not found then
    raise exception 'This user is not a member of the project' using errcode = 'P0002';
  end if;
end;
$$;


-- 11.3 The assignee starts their task: todo -> in_progress.
create function public.start_task(p_task_id uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  update public.tasks
     set status = 'in_progress'
   where id = p_task_id
     and assignee_id = (select auth.uid())
     and status = 'todo';

  if not found then
    raise exception 'You can only start a to-do task that is assigned to you'
      using errcode = '42501';
  end if;
end;
$$;


-- 11.4 The assignee submits proof, AFTER uploading the photo to Storage.
-- Saves a pending proof and moves the task to 'submitted'. Returns the proof id.
create function public.submit_proof(
  p_task_id     uuid,
  p_image_path  text,
  p_latitude    double precision,
  p_longitude   double precision,
  p_captured_at timestamptz,
  p_note        text default null)
returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  v_task     public.tasks;
  v_proof_id uuid;
begin
  -- Lock the task so two submissions can't happen at the same time.
  select * into v_task from public.tasks where id = p_task_id for update;

  if not found or v_task.assignee_id is distinct from (select auth.uid()) then
    raise exception 'You can only submit proof for tasks assigned to you'
      using errcode = '42501';
  end if;

  if v_task.status <> 'in_progress' then
    raise exception 'Proof can only be submitted for a task that is in progress'
      using errcode = '23514';
  end if;

  -- The photo must be in this task's folder, uploaded by this user in the
  -- last 12 hours, and not waiting to be deleted. (Unused uploads are only
  -- cleaned up after 24 hours, so submit and cleanup can never clash.)
  if p_image_path not like
       v_task.project_id::text || '/' || v_task.id::text || '/' || (select auth.uid())::text || '/%'
     or not exists (
       select 1 from storage.objects o
       where o.bucket_id = 'proof-images'
         and o.name = p_image_path
         and o.created_at > now() - interval '12 hours')
     or exists (
       select 1 from public.storage_cleanup_queue q where q.path = p_image_path)
  then
    raise exception 'The photo is missing, too old, or does not belong to this task. Please take it again.'
      using errcode = '23514';
  end if;

  if p_captured_at > now() + interval '5 minutes' then
    raise exception 'The photo time is in the future' using errcode = '23514';
  end if;

  insert into public.proofs_of_work
    (task_id, user_id, image_path, latitude, longitude, captured_at, note)
  values
    (p_task_id, (select auth.uid()), p_image_path, p_latitude, p_longitude,
     p_captured_at, nullif(btrim(p_note), ''))
  returning id into v_proof_id;

  update public.tasks set status = 'submitted' where id = p_task_id;

  return v_proof_id;
end;
$$;


-- 11.5 The submitter withdraws their pending proof: the proof is deleted
-- (its photo is queued by 10.6) and the task goes back to in_progress.
create function public.withdraw_proof(p_proof_id uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  v_task_id uuid;
begin
  delete from public.proofs_of_work
   where id = p_proof_id
     and user_id = (select auth.uid())
     and status = 'pending'
  returning task_id into v_task_id;

  if not found then
    raise exception 'You can only withdraw your own pending proof' using errcode = '42501';
  end if;

  update public.tasks
     set status = 'in_progress'
   where id = v_task_id and status = 'submitted';
end;
$$;


-- 11.6 Leaders approve (task -> done) or reject (task -> in_progress, note
-- required). This is the ONLY way a task can become 'done'.
create function public.review_proof(
  p_proof_id uuid, p_approve boolean, p_note text default null)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  v_proof      public.proofs_of_work;
  v_project_id uuid;
begin
  -- Lock order: the existing proof first, then its task.
  select * into v_proof from public.proofs_of_work where id = p_proof_id for update;
  if not found then
    raise exception 'Proof not found' using errcode = 'P0002';
  end if;

  select project_id into v_project_id
  from public.tasks where id = v_proof.task_id for update;

  if not public.is_project_leader(v_project_id) then
    raise exception 'Only project leaders can review proofs' using errcode = '42501';
  end if;

  -- POSTPONED DECISION (DATABASE_DESIGN.md 11.6): leaders may currently review
  -- their own proof. To forbid it, add this check in a NEW migration:
  -- if v_proof.user_id = (select auth.uid()) then
  --   raise exception 'You cannot review your own proof' using errcode = '42501';
  -- end if;

  if v_proof.status <> 'pending' then
    raise exception 'This proof has already been reviewed' using errcode = '23514';
  end if;

  if not p_approve and nullif(btrim(p_note), '') is null then
    raise exception 'Please explain why the proof was rejected' using errcode = '23514';
  end if;

  update public.proofs_of_work
     set status      = case when p_approve then 'approved'::public.proof_status
                            else 'rejected'::public.proof_status end,
         reviewed_by = (select auth.uid()),
         reviewed_at = now(),
         review_note = nullif(btrim(p_note), '')
   where id = p_proof_id;

  update public.tasks
     set status = case when p_approve then 'done'::public.task_status
                       else 'in_progress'::public.task_status end
   where id = v_proof.task_id;
end;
$$;


-- 11.7 Leaders reopen a finished task: back to in_progress with the same
-- assignee, or to an unassigned to-do task if that person has left.
create function public.reopen_task(p_task_id uuid)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  v_task         public.tasks;
  v_still_member boolean;
begin
  select * into v_task from public.tasks where id = p_task_id for update;

  if not found or not public.is_project_leader(v_task.project_id) then
    raise exception 'Only project leaders can reopen tasks' using errcode = '42501';
  end if;

  if v_task.status <> 'done' then
    raise exception 'Only finished tasks can be reopened' using errcode = '23514';
  end if;

  select exists (
    select 1 from public.project_members
    where project_id = v_task.project_id and user_id = v_task.assignee_id
  ) into v_still_member;

  update public.tasks
     set assignee_id = case when v_still_member then assignee_id end,
         status      = case when v_still_member then 'in_progress'::public.task_status
                            else 'todo'::public.task_status end
   where id = p_task_id;
end;
$$;


-- =============================================================================
-- 4. Cleanup functions (section 11.8). Server only: used by the
-- cleanup-proof-images Edge Function with the service role key.
-- =============================================================================

-- Queues uploads that no proof used after 24 hours, then hands out a batch
-- of paths that are safe to delete.
create function public.claim_proof_images_for_cleanup(p_limit int default 100)
returns setof text
language plpgsql security definer set search_path = ''
as $$
begin
  -- 1. Uploads that no proof ever used (e.g. the app crashed before submit_proof).
  insert into public.storage_cleanup_queue (path, reason)
  select o.name, 'unused_upload'
  from storage.objects o
  where o.bucket_id = 'proof-images'
    and o.created_at < now() - interval '24 hours'
    and not exists (select 1 from public.proofs_of_work p where p.image_path = o.name)
  on conflict (path) do nothing;

  -- 2. Safety: never delete a file that a proof uses.
  delete from public.storage_cleanup_queue q
  where exists (select 1 from public.proofs_of_work p where p.image_path = q.path);

  -- 3. Hand out a batch, oldest first, skipping paths that keep failing.
  return query
    select q.path
    from public.storage_cleanup_queue q
    where q.attempts < 10
    order by q.queued_at
    limit p_limit;
end;
$$;

-- Removes successfully deleted paths from the queue.
create function public.complete_proof_image_cleanup(p_paths text[])
returns void
language sql security definer set search_path = ''
as $$
  delete from public.storage_cleanup_queue where path = any (p_paths);
$$;

-- Records a failed attempt. After 10 failures a path is skipped for a human to check.
create function public.fail_proof_image_cleanup(p_paths text[], p_error text)
returns void
language sql security definer set search_path = ''
as $$
  update public.storage_cleanup_queue
     set attempts = attempts + 1,
         last_error = left(p_error, 1000)
   where path = any (p_paths);
$$;


-- =============================================================================
-- 5. Who may call the functions (section 11.9)
-- By default everyone, including anon (not logged in), may call new functions.
-- =============================================================================

-- App functions: logged-in users only (each one also checks permissions itself).
revoke execute on function
  public.add_member_by_email(uuid, text),
  public.set_member_role(uuid, uuid, public.member_role),
  public.start_task(uuid),
  public.submit_proof(uuid, text, double precision, double precision, timestamptz, text),
  public.withdraw_proof(uuid),
  public.review_proof(uuid, boolean, text),
  public.reopen_task(uuid)
from public, anon;

grant execute on function
  public.add_member_by_email(uuid, text),
  public.set_member_role(uuid, uuid, public.member_role),
  public.start_task(uuid),
  public.submit_proof(uuid, text, double precision, double precision, timestamptz, text),
  public.withdraw_proof(uuid),
  public.review_proof(uuid, boolean, text),
  public.reopen_task(uuid)
to authenticated;

-- Helper functions: RLS policies run as the logged-in user, so they need these.
revoke execute on function
  public.is_project_member(uuid),
  public.is_project_leader(uuid),
  public.is_project_owner(uuid),
  public.shares_project_with(uuid),
  public.storage_path_uuid(text, int)
from public, anon;

grant execute on function
  public.is_project_member(uuid),
  public.is_project_leader(uuid),
  public.is_project_owner(uuid),
  public.shares_project_with(uuid),
  public.storage_path_uuid(text, int)
to authenticated;

-- Cleanup functions: the server (service_role) only.
revoke execute on function
  public.claim_proof_images_for_cleanup(int),
  public.complete_proof_image_cleanup(text[]),
  public.fail_proof_image_cleanup(text[], text)
from public, anon, authenticated;

grant execute on function
  public.claim_proof_images_for_cleanup(int),
  public.complete_proof_image_cleanup(text[]),
  public.fail_proof_image_cleanup(text[], text)
to service_role;

-- Trigger functions: nobody calls these directly.
revoke execute on function
  public.handle_new_user(),
  public.handle_new_project(),
  public.guard_task_insert(),
  public.guard_task_update(),
  public.handle_member_removed(),
  public.queue_proof_image_cleanup(),
  public.set_updated_at(),
  public.handle_profile_deleting()
from public, anon, authenticated;
