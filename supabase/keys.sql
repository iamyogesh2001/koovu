-- Encrypted API keys. The settings JSON never contains the raw key.
-- A wrap secret lives in Supabase Vault. Only a signed-in user can ask
-- for their own keys, and a phone that does not have a key cannot erase one.

do $$
begin
  if not exists (select 1 from vault.secrets where name = 'koovu_key_wrap') then
    perform vault.create_secret(
      encode(extensions.gen_random_bytes(32), 'hex'),
      'koovu_key_wrap',
      'Wraps API keys for signed-in devices');
  end if;
end $$;

create or replace function public.save_my_api_keys(payload jsonb)
returns void
language plpgsql
security definer
set search_path = public, vault, extensions
as $$
declare
  uid uuid := auth.uid();
  wrap text;
  raw text;
  body jsonb := '{}'::jsonb;
  groq text := left(coalesce(payload->>'groq_api_key', ''), 500);
  deepgram text := left(coalesce(payload->>'deepgram_api_key', ''), 500);
begin
  if uid is null then
    raise exception 'Not signed in';
  end if;
  select decrypted_secret into wrap
  from vault.decrypted_secrets
  where name = 'koovu_key_wrap'
  limit 1;
  if wrap is null or wrap = '' then
    raise exception 'Key wrap is not configured';
  end if;
  select keys_enc into raw from public.user_settings where user_id = uid;
  if raw is not null and raw <> '' then
    begin
      body := pgp_sym_decrypt(dearmor(raw), wrap)::jsonb;
    exception when others then
      body := '{}'::jsonb;
    end;
  end if;
  if payload ? 'groq_api_key' and groq <> '' then
    body := body || jsonb_build_object('groq_api_key', groq);
  end if;
  if payload ? 'deepgram_api_key' and deepgram <> '' then
    body := body || jsonb_build_object('deepgram_api_key', deepgram);
  end if;
  insert into public.user_settings (user_id, keys_enc)
  values (uid, armor(pgp_sym_encrypt(body::text, wrap)))
  on conflict (user_id) do update
    set keys_enc = excluded.keys_enc;
end $$;

create or replace function public.my_api_keys()
returns jsonb
language plpgsql
security definer
set search_path = public, vault, extensions
as $$
declare
  uid uuid := auth.uid();
  wrap text;
  raw text;
begin
  if uid is null then
    raise exception 'Not signed in';
  end if;
  select decrypted_secret into wrap
  from vault.decrypted_secrets
  where name = 'koovu_key_wrap'
  limit 1;
  select keys_enc into raw from public.user_settings where user_id = uid;
  if raw is null or raw = '' then
    return '{}'::jsonb;
  end if;
  return pgp_sym_decrypt(dearmor(raw), wrap)::jsonb;
end $$;

revoke all on function public.save_my_api_keys(jsonb) from public, anon;
revoke all on function public.my_api_keys() from public, anon;
grant execute on function public.save_my_api_keys(jsonb) to authenticated;
grant execute on function public.my_api_keys() to authenticated;
