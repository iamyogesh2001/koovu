-- Koovu account sync schema
-- Paste this whole file into Supabase: SQL Editor -> New query -> Run.

-- One row per user. Sign-in is passwordless (emailed code).
-- Dictionary and settings sync as JSON. API keys are not in that JSON.
-- keys_enc holds them encrypted; only the signed-in user can ask for them.
create table if not exists public.user_settings (
  user_id     uuid primary key references auth.users (id) on delete cascade,
  settings    jsonb not null default '{}'::jsonb,
  keys_enc    text,                          -- encrypted API keys, see keys.sql
  kdf_salt    text,                          -- unused
  updated_at  timestamptz not null default now()
);

-- Row Level Security: enforced by Postgres itself. A user can only ever
-- touch their own row, no matter what the client sends.
alter table public.user_settings enable row level security;

drop policy if exists "select own"  on public.user_settings;
drop policy if exists "insert own"  on public.user_settings;
drop policy if exists "update own"  on public.user_settings;
drop policy if exists "delete own"  on public.user_settings;

create policy "select own" on public.user_settings
  for select using (auth.uid() = user_id);
create policy "insert own" on public.user_settings
  for insert with check (auth.uid() = user_id);
create policy "update own" on public.user_settings
  for update using (auth.uid() = user_id) with check (auth.uid() = user_id);
create policy "delete own" on public.user_settings
  for delete using (auth.uid() = user_id);

-- Keep updated_at accurate on every write.
create or replace function public.touch_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end $$;

drop trigger if exists user_settings_touch on public.user_settings;
create trigger user_settings_touch
  before update on public.user_settings
  for each row execute function public.touch_updated_at();

-- Lock the table down for anonymous API access entirely (RLS already
-- blocks it, this is belt-and-braces).
revoke all on public.user_settings from anon;
grant select, insert, update, delete on public.user_settings to authenticated;

-- Lets a signed-in user delete their own account. Settings and dictations
-- go with it through "on delete cascade".
create or replace function public.delete_my_account()
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'Not signed in';
  end if;
  delete from auth.users where id = auth.uid();
end $$;

revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
