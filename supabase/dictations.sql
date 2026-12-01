-- Koovu iPhone dictation history.
-- Run in the Supabase SQL editor for project kvvdscjpyvodmnuuqwul
-- if it is not already applied. The iOS app reads and writes these.

create table if not exists public.dictations (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references auth.users (id) on delete cascade,
  text       text not null,
  words      integer not null default 0,
  source     text not null default 'iphone',
  asr_model  text,
  llm_model  text,
  created_at timestamptz not null default now()
);

alter table public.dictations enable row level security;

drop policy if exists "select own dictations" on public.dictations;
drop policy if exists "insert own dictations" on public.dictations;
drop policy if exists "delete own dictations" on public.dictations;

create policy "select own dictations" on public.dictations
  for select using (auth.uid() = user_id);
create policy "insert own dictations" on public.dictations
  for insert with check (auth.uid() = user_id);
create policy "delete own dictations" on public.dictations
  for delete using (auth.uid() = user_id);

revoke all on public.dictations from anon;
grant select, insert, delete on public.dictations to authenticated;

create index if not exists dictations_user_created
  on public.dictations (user_id, created_at desc);

create or replace function public.my_dictation_stats()
returns table (
  words bigint,
  sessions bigint,
  today_words bigint,
  today_sessions bigint
)
language sql
stable
security invoker
set search_path = public
as $$
  select
    coalesce(sum(d.words), 0)::bigint,
    count(*)::bigint,
    coalesce(sum(d.words) filter (where d.created_at >= date_trunc('day', now())), 0)::bigint,
    (count(*) filter (where d.created_at >= date_trunc('day', now())))::bigint
  from public.dictations d
  where d.user_id = auth.uid();
$$;

revoke all on function public.my_dictation_stats() from public;
grant execute on function public.my_dictation_stats() to authenticated;
