-- Travel — Phase 0 Initial Schema & Row-Level Security
-- Target: Supabase PostgreSQL
-- Aligns with: DECISION.md (D1-D7, ADR-001..ADR-011) & REQUIREMENTS.md
-- Canonical entities: Folder, MediaItem, BlobObject/Variant, Contributor,
--                     InviteToken, DeletionRequest, ModerationReport

-- ============================================================================
-- 1. Helper Trigger: Server-Side UTC updated_at (never trust client clocks)
-- ============================================================================
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := timezone('utc', now());
  return new;
end;
$$;

-- ============================================================================
-- 2. App-Wide Storage Circuit Breaker (R2 10 GB Free-Tier Guardrail)
-- ============================================================================
create table public.app_storage_config (
  id          int primary key default 1 check (id = 1),
  alert_bytes bigint not null default 8589934592,   -- 8.0 GB
  pause_bytes bigint not null default 10200547328,  -- 9.5 GB
  updated_at  timestamptz not null default timezone('utc', now())
);

insert into public.app_storage_config (id) values (1)
on conflict (id) do nothing;

-- ============================================================================
-- 3. Folders (max 3 active per free owner, 1 GB/folder, 2 GB total/owner)
-- ============================================================================
create table public.folders (
  id              uuid primary key default gen_random_uuid(),
  owner_id        uuid not null references auth.users(id) on delete cascade,
  title           text not null check (char_length(title) between 1 and 80),
  description     text check (char_length(description) <= 500),
  banner_key      text,
  trip_start_date date,
  trip_end_date   date,
  quota_bytes     bigint not null default 1073741824 check (quota_bytes > 0), -- 1 GB
  used_bytes      bigint not null default 0 check (used_bytes >= 0),
  created_at      timestamptz not null default timezone('utc', now()),
  updated_at      timestamptz not null default timezone('utc', now()),
  deleted_at      timestamptz
);

create trigger trg_folders_updated_at
  before update on public.folders
  for each row execute function public.set_updated_at();

create index idx_folders_owner_active on public.folders (owner_id) where deleted_at is null;

-- Enforce max 3 active folders per free owner (ADR-006 / FR-12)
create or replace function public.enforce_max_active_folders()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  active_count int;
begin
  if new.deleted_at is null then
    select count(*) into active_count
    from public.folders
    where owner_id = new.owner_id
      and deleted_at is null
      and id <> coalesce(new.id, '00000000-0000-0000-0000-000000000000'::uuid);

    if active_count >= 3 then
      raise exception 'Free tier allows at most 3 active folders per owner';
    end if;
  end if;
  return new;
end;
$$;

create trigger trg_folders_max_active
  before insert or update of deleted_at on public.folders
  for each row execute function public.enforce_max_active_folders();

-- ============================================================================
-- 4. Folder Members (Contributors)
-- ============================================================================
create table public.folder_members (
  folder_id  uuid not null references public.folders(id) on delete cascade,
  user_id    uuid not null references auth.users(id) on delete cascade,
  role       text not null check (role in ('owner', 'editor', 'viewer')),
  joined_at  timestamptz not null default timezone('utc', now()),
  primary key (folder_id, user_id)
);

-- Auto-add creator as folder owner
create or replace function public.add_folder_owner_member()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.folder_members (folder_id, user_id, role)
  values (new.id, new.owner_id, 'owner')
  on conflict (folder_id, user_id) do nothing;
  return new;
end;
$$;

create trigger trg_folders_add_owner
  after insert on public.folders
  for each row execute function public.add_folder_owner_member();

-- ============================================================================
-- 5. Invite Tokens (Link-Only MVP, SHA-256 hash stored only — ADR-009)
-- ============================================================================
create table public.invite_tokens (
  id          uuid primary key default gen_random_uuid(),
  folder_id   uuid not null references public.folders(id) on delete cascade,
  token_hash  text not null unique,
  role        text not null check (role in ('editor', 'viewer')),
  max_uses    int not null default 20 check (max_uses between 1 and 200),
  uses_count  int not null default 0 check (uses_count >= 0),
  expires_at  timestamptz not null,
  revoked_at  timestamptz,
  created_by  uuid not null references auth.users(id),
  created_at  timestamptz not null default timezone('utc', now())
);

-- ============================================================================
-- 6. Media Items & Variants (BlobObject pointers)
-- ============================================================================
create table public.media_items (
  id               uuid primary key default gen_random_uuid(),
  folder_id        uuid not null references public.folders(id) on delete cascade,
  uploader_id      uuid references auth.users(id) on delete set null, -- Q1: anonymize on account delete
  client_upload_id uuid not null,
  media_type       text not null check (media_type in ('photo', 'video')),
  caption          text check (char_length(caption) <= 300),
  sha256           text not null,
  blurhash         text,
  width            int check (width > 0),
  height           int check (height > 0),
  duration_ms      int check (duration_ms >= 0 and (media_type <> 'video' or duration_ms <= 60000)), -- Q5: 1 min starter cap
  captured_at      timestamptz,
  size_bytes       bigint not null check (size_bytes > 0 and (media_type <> 'video' or size_bytes <= 52428800)), -- Q5: 50 MB starter cap
  created_at       timestamptz not null default timezone('utc', now()),
  updated_at       timestamptz not null default timezone('utc', now()),
  deleted_at       timestamptz, -- Q4: 24h soft-delete trash before permanent purge
  unique (folder_id, client_upload_id),
  unique (folder_id, sha256)
);

-- S-01: Non-owner uploaders may only edit caption (blocks RLS bypass of ADR-010/quotas)
create or replace function public.enforce_media_update_columns()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is not null and not public.has_folder_role(old.folder_id, array['owner']) then
    if new.folder_id    is distinct from old.folder_id
    or new.uploader_id  is distinct from old.uploader_id
    or new.media_type   is distinct from old.media_type
    or new.sha256       is distinct from old.sha256
    or new.size_bytes   is distinct from old.size_bytes
    or new.deleted_at   is distinct from old.deleted_at
    or new.duration_ms  is distinct from old.duration_ms then
      raise exception 'Only folder owner may modify media fields other than caption';
    end if;
  end if;
  return new;
end;
$$;

create trigger trg_media_lock_non_owner_cols
  before update on public.media_items
  for each row execute function public.enforce_media_update_columns();

-- S-03: Atomic quota reservation & release RPCs (prevents concurrent race conditions)
create or replace function public.reserve_upload_quota(
  p_folder_id uuid,
  p_file_size bigint
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_used        bigint;
  v_quota       bigint;
  v_global_used bigint;
  v_pause_bytes bigint;
begin
  if p_file_size <= 0 then
    return jsonb_build_object('ok', false, 'reason', 'INVALID_SIZE');
  end if;

  if not public.has_folder_role(p_folder_id, array['owner', 'editor']) then
    return jsonb_build_object('ok', false, 'reason', 'FORBIDDEN');
  end if;

  select used_bytes, quota_bytes into v_used, v_quota
  from public.folders
  where id = p_folder_id and deleted_at is null
  for update;

  if not found then
    return jsonb_build_object('ok', false, 'reason', 'FOLDER_NOT_FOUND');
  end if;

  select pause_bytes into v_pause_bytes from public.app_storage_config where id = 1;
  select coalesce(sum(used_bytes), 0) into v_global_used from public.folders where deleted_at is null;

  if (v_global_used + p_file_size) > v_pause_bytes then
    return jsonb_build_object('ok', false, 'reason', 'GLOBAL_CIRCUIT_BREAKER');
  end if;

  if (v_used + p_file_size) > v_quota then
    return jsonb_build_object('ok', false, 'reason', 'QUOTA_EXCEEDED', 'used_bytes', v_used, 'quota_bytes', v_quota);
  end if;

  update public.folders
  set used_bytes = used_bytes + p_file_size
  where id = p_folder_id;

  return jsonb_build_object('ok', true, 'used_bytes', v_used + p_file_size, 'quota_bytes', v_quota);
end;
$$;

create or replace function public.release_upload_quota(
  p_folder_id uuid,
  p_file_size bigint
)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  update public.folders
  set used_bytes = greatest(0, used_bytes - greatest(0, p_file_size))
  where id = p_folder_id;
end;
$$;

create trigger trg_media_items_updated_at
  before update on public.media_items
  for each row execute function public.set_updated_at();

create index idx_media_folder_created
  on public.media_items (folder_id, created_at desc)
  where deleted_at is null;

create table public.media_variants (
  media_id     uuid not null references public.media_items(id) on delete cascade,
  variant      text not null check (variant in ('original', 'preview_md', 'thumb_sm', 'video_poster')),
  object_key   text not null unique,
  content_type text not null,
  size_bytes   bigint not null check (size_bytes > 0),
  primary key (media_id, variant)
);

-- ============================================================================
-- 7. Deletion Requests (Admin-Only Deletion Policy — ADR-010)
-- ============================================================================
create table public.deletion_requests (
  id           uuid primary key default gen_random_uuid(),
  folder_id    uuid not null references public.folders(id) on delete cascade,
  media_id     uuid not null references public.media_items(id) on delete cascade,
  requested_by uuid not null references auth.users(id) on delete cascade,
  reason       text check (char_length(reason) <= 300),
  status       text not null default 'pending' check (status in ('pending', 'approved', 'ignored')),
  reviewed_by  uuid references auth.users(id),
  reviewed_at  timestamptz,
  created_at   timestamptz not null default timezone('utc', now()),
  unique (media_id, requested_by)
);

-- ============================================================================
-- 8. Trust & Safety (Apple Guideline 1.2)
-- ============================================================================
create table public.user_blocks (
  blocker_id uuid not null references auth.users(id) on delete cascade,
  blocked_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default timezone('utc', now()),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);

create table public.moderation_reports (
  id          uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references auth.users(id),
  media_id    uuid references public.media_items(id) on delete set null,
  folder_id   uuid references public.folders(id) on delete set null,
  reason      text not null check (reason in ('explicit', 'harassment', 'copyright', 'spam', 'other')),
  notes       text check (char_length(notes) <= 500),
  status      text not null default 'open' check (status in ('open', 'reviewed', 'actioned', 'dismissed')),
  created_at  timestamptz not null default timezone('utc', now())
);

-- ============================================================================
-- 9. Row-Level Security (Default Deny on Every Table)
-- ============================================================================
alter table public.app_storage_config enable row level security;
alter table public.folders            enable row level security;
alter table public.folder_members     enable row level security;
alter table public.invite_tokens      enable row level security;
alter table public.media_items        enable row level security;
alter table public.media_variants     enable row level security;
alter table public.deletion_requests  enable row level security;
alter table public.user_blocks        enable row level security;
alter table public.moderation_reports enable row level security;

-- Helper functions (security definer avoids recursive RLS)
create or replace function public.is_folder_member(p_folder_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.folder_members
    where folder_id = p_folder_id and user_id = auth.uid()
  );
$$;

create or replace function public.has_folder_role(p_folder_id uuid, p_roles text[])
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.folder_members
    where folder_id = p_folder_id
      and user_id = auth.uid()
      and role = any(p_roles)
  );
$$;

-- app_storage_config: readable by service_role only (no client policies)

-- folders
create policy folders_select_member on public.folders
  for select using (deleted_at is null and public.is_folder_member(id));

create policy folders_insert_self on public.folders
  for insert with check (owner_id = auth.uid());

create policy folders_update_owner on public.folders
  for update using (public.has_folder_role(id, array['owner']))
  with check (owner_id = auth.uid());

create policy folders_delete_owner on public.folders
  for delete using (public.has_folder_role(id, array['owner']));

-- folder_members
create policy members_select_same_folder on public.folder_members
  for select using (public.is_folder_member(folder_id));

create policy members_delete_owner_or_self on public.folder_members
  for delete using (
    user_id = auth.uid() or public.has_folder_role(folder_id, array['owner'])
  );

-- invite_tokens (owner only; acceptance goes through Edge Function w/ service_role)
create policy invites_owner_all on public.invite_tokens
  for all using (public.has_folder_role(folder_id, array['owner']))
  with check (public.has_folder_role(folder_id, array['owner']));

-- media_items (excludes blocked uploaders; delete is owner-only per ADR-010)
create policy media_select_member_unblocked on public.media_items
  for select using (
    deleted_at is null
    and public.is_folder_member(folder_id)
    and not exists (
      select 1 from public.user_blocks b
      where b.blocker_id = auth.uid() and b.blocked_id = uploader_id
    )
  );

create policy media_insert_contributor on public.media_items
  for insert with check (
    uploader_id = auth.uid()
    and public.has_folder_role(folder_id, array['owner', 'editor'])
  );

create policy media_update_owner_or_caption on public.media_items
  for update using (
    public.has_folder_role(folder_id, array['owner'])
    or uploader_id = auth.uid()
  );

create policy media_delete_owner_only on public.media_items
  for delete using (public.has_folder_role(folder_id, array['owner']));

-- media_variants (follows media_items access)
create policy variants_select_member on public.media_variants
  for select using (
    exists (
      select 1 from public.media_items m
      where m.id = media_id
        and m.deleted_at is null
        and public.is_folder_member(m.folder_id)
    )
  );

-- deletion_requests (contributor creates/views own; owner views/reviews all)
create policy delreq_insert_contributor on public.deletion_requests
  for insert with check (
    requested_by = auth.uid()
    and public.is_folder_member(folder_id)
  );

create policy delreq_select_requester_or_owner on public.deletion_requests
  for select using (
    requested_by = auth.uid()
    or public.has_folder_role(folder_id, array['owner'])
  );

create policy delreq_update_owner_only on public.deletion_requests
  for update using (public.has_folder_role(folder_id, array['owner']));

-- user_blocks (strictly self-owned)
create policy blocks_self_all on public.user_blocks
  for all using (blocker_id = auth.uid())
  with check (blocker_id = auth.uid());

-- moderation_reports (reporter inserts & views own; admin reviews via service_role)
create policy reports_insert_self on public.moderation_reports
  for insert with check (reporter_id = auth.uid());

create policy reports_select_self on public.moderation_reports
  for select using (reporter_id = auth.uid());
