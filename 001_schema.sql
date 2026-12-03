-- MY LIFE: Phase 1 schema (Supabase / PostgreSQL)
-- Every table is owned by one user and locked down with Row Level Security.

create extension if not exists "pgcrypto";

-- Generic updated_at trigger
create or replace function set_updated_at() returns trigger as $$
begin new.updated_at = now(); return new; end; $$ language plpgsql;

-- ---------- PROFILE ----------
create table profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null,
  avatar_path text,
  date_of_birth date,
  birthplace text,
  current_location text,
  nationality text,
  languages text[] default '{}',
  about text,
  biography text,
  email text,
  phone text,
  interests text[] default '{}',
  goals_summary text,
  theme text default 'system' check (theme in ('light','dark','system')),
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);

-- ---------- PEOPLE ----------
create table people (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  name text not null,
  kind text not null check (kind in ('parent','sibling','relative','friend','important')),
  relationship text,
  birthday date,
  photo_path text,
  description text,
  memories text,
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);

-- ---------- ALBUMS & MEDIA ----------
create table albums (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  title text not null,
  category text,
  description text,
  created_at timestamptz default now()
);

create table media (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  album_id uuid references albums(id) on delete set null,
  storage_path text not null,            -- path inside the private 'media' bucket
  media_type text not null check (media_type in ('photo','video','document','screenshot')),
  category text,
  caption text,
  taken_on date,
  tags text[] default '{}',
  size_bytes bigint,
  created_at timestamptz default now()
);
create index on media using gin (tags);

-- ---------- TIMELINE ----------
create table life_events (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  title text not null,
  category text not null check (category in (
    'birth_childhood','school','college','university','relationship','family',
    'achievement','special_occasion','travel','important','future_plan')),
  event_date date not null,
  location text,
  description text,
  notes text,
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);
create index on life_events (user_id, event_date);

create table event_media (
  event_id uuid references life_events(id) on delete cascade,
  media_id uuid references media(id) on delete cascade,
  primary key (event_id, media_id)
);

create table event_people (
  event_id uuid references life_events(id) on delete cascade,
  person_id uuid references people(id) on delete cascade,
  primary key (event_id, person_id)
);

-- ---------- EDUCATION & CAREER ----------
create table education (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  institution text not null,
  level text,
  field text,
  start_date date,
  end_date date,
  results text,
  notes text,
  created_at timestamptz default now()
);

create table career (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  kind text not null check (kind in ('job','project','skill','certificate','achievement','career_goal')),
  title text not null,
  organization text,
  start_date date,
  end_date date,
  description text,
  created_at timestamptz default now()
);

-- ---------- SOCIAL ACCOUNTS (no passwords, ever) ----------
create table social_accounts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  platform text not null,
  username text,
  profile_url text check (profile_url is null or profile_url ~* '^https?://'),
  image_path text,
  created_on date,
  description text,
  category text,
  created_at timestamptz default now()
);

-- ---------- TRAVEL ----------
create table trips (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  country text not null,
  city text,
  destination text,
  latitude double precision,
  longitude double precision,
  start_date date,
  end_date date,
  companions text[] default '{}',
  story text,
  created_at timestamptz default now()
);

-- ---------- CALENDAR ----------
create table important_dates (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  title text not null,
  kind text not null check (kind in ('birthday','anniversary','event','achievement','plan','reminder')),
  on_date date not null,
  repeats_yearly boolean default false,
  notes text,
  created_at timestamptz default now()
);

-- ---------- JOURNAL ----------
create table journal_entries (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  entry_date date not null default current_date,
  title text,
  body text not null,
  kind text default 'daily' check (kind in ('daily','thought','memory','lesson','reflection','plan')),
  tags text[] default '{}',
  search tsvector generated always as (
    to_tsvector('english', coalesce(title,'') || ' ' || body)) stored,
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);
create index on journal_entries using gin (search);

-- ---------- DOCUMENTS ----------
create table documents (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  category text not null check (category in (
    'certificate','educational','personal','award','important','other')),
  title text not null,
  storage_path text not null,
  notes text,
  created_at timestamptz default now()
);

-- ---------- GOALS ----------
create table goals (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  title text not null,
  kind text not null check (kind in ('short_term','long_term','dream','bucket_list','milestone')),
  target_date date,
  completed boolean default false,
  completed_on date,
  notes text,
  created_at timestamptz default now()
);

-- ---------- updated_at triggers ----------
do $$
declare t text;
begin
  foreach t in array array['profiles','people','life_events','journal_entries'] loop
    execute format('create trigger %I_updated before update on %I
      for each row execute function set_updated_at()', t, t);
  end loop;
end $$;

-- ---------- ROW LEVEL SECURITY: owner only ----------
do $$
declare t text;
begin
  foreach t in array array[
    'people','albums','media','life_events','education','career',
    'social_accounts','trips','important_dates','journal_entries','documents','goals'] loop
    execute format('alter table %I enable row level security', t);
    execute format('create policy "%s owner all" on %I
      for all to authenticated
      using (user_id = auth.uid()) with check (user_id = auth.uid())', t, t);
  end loop;
end $$;

alter table profiles enable row level security;
create policy "profiles owner all" on profiles for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Junction tables: allowed only if you own the parent event
alter table event_media enable row level security;
create policy "event_media owner" on event_media for all to authenticated
  using (exists (select 1 from life_events e where e.id = event_id and e.user_id = auth.uid()))
  with check (exists (select 1 from life_events e where e.id = event_id and e.user_id = auth.uid()));

alter table event_people enable row level security;
create policy "event_people owner" on event_people for all to authenticated
  using (exists (select 1 from life_events e where e.id = event_id and e.user_id = auth.uid()))
  with check (exists (select 1 from life_events e where e.id = event_id and e.user_id = auth.uid()));

-- ---------- PRIVATE STORAGE ----------
-- Files live under <user_id>/... in one private bucket; served only via signed URLs.
insert into storage.buckets (id, name, public) values ('media', 'media', false)
  on conflict (id) do nothing;

create policy "media owner read" on storage.objects for select to authenticated
  using (bucket_id = 'media' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "media owner write" on storage.objects for insert to authenticated
  with check (bucket_id = 'media' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "media owner update" on storage.objects for update to authenticated
  using (bucket_id = 'media' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "media owner delete" on storage.objects for delete to authenticated
  using (bucket_id = 'media' and (storage.foldername(name))[1] = auth.uid()::text);

-- Single-user lockdown: after you sign up, disable public signups in
-- Supabase Dashboard → Authentication → Providers → Email → "Allow new users to sign up" OFF.
