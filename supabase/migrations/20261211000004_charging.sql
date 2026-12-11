-- What the Edge Functions need: phone codes, consent for CoDi accounts, invite
-- preview, live updates and the daily job.

alter table public.payout_accounts
  add column terms_accepted_at timestamptz not null default now();  -- CLABE use + Pey API terms

-- ------------------------------------------------------------------ phone codes
-- Only a hash is stored. 10 minutes, 5 attempts, 1 message per minute and 5 per hour.
create table public.phone_codes (
  profile_id uuid primary key references public.profiles(id) on delete cascade,
  phone text not null,
  code_hash text not null,
  expires_at timestamptz not null,
  attempts int not null default 0,
  last_sent_at timestamptz not null default now(),
  window_start timestamptz not null default now(),
  sent_in_window int not null default 1
);
alter table public.phone_codes enable row level security;
revoke all on public.phone_codes from anon, authenticated;
grant all on public.phone_codes to service_role;

create function public.issue_phone_code(p_profile uuid, p_hash text) returns text
language plpgsql security definer set search_path = '' as $$
declare p public.profiles; c public.phone_codes;
begin
  select * into p from public.profiles where id = p_profile for update;
  if not found then raise exception 'NO_PROFILE'; end if;
  if p.phone_verified_at is not null then raise exception 'ALREADY_VERIFIED'; end if;
  if exists (select 1 from public.profiles where phone = p.phone and phone_verified_at is not null) then
    raise exception 'PHONE_TAKEN';
  end if;
  select * into c from public.phone_codes where profile_id = p_profile;
  if found then
    if c.last_sent_at > now() - interval '1 minute' then raise exception 'WAIT_A_MINUTE'; end if;
    if c.window_start > now() - interval '1 hour' and c.sent_in_window >= 5 then raise exception 'TOO_MANY_CODES'; end if;
  end if;
  insert into public.phone_codes (profile_id, phone, code_hash, expires_at)
  values (p_profile, p.phone, p_hash, now() + interval '10 minutes')
  on conflict (profile_id) do update set
    phone = excluded.phone, code_hash = excluded.code_hash, expires_at = excluded.expires_at,
    attempts = 0, last_sent_at = now(),
    window_start = case when phone_codes.window_start > now() - interval '1 hour' then phone_codes.window_start else now() end,
    sent_in_window = case when phone_codes.window_start > now() - interval '1 hour' then phone_codes.sent_in_window + 1 else 1 end;
  return p.phone;
end $$;

-- Returns: verified | wrong | expired | taken. It does not raise on a wrong code,
-- because that would roll back the attempt counter.
create function public.confirm_phone_code(p_profile uuid, p_hash text) returns text
language plpgsql security definer set search_path = '' as $$
declare p public.profiles; c public.phone_codes;
begin
  select * into p from public.profiles where id = p_profile for update;
  select * into c from public.phone_codes where profile_id = p_profile for update;
  if c.profile_id is null or c.phone <> p.phone or c.expires_at <= now() or c.attempts >= 5 then return 'expired'; end if;
  if c.code_hash <> p_hash then
    update public.phone_codes set attempts = attempts + 1 where profile_id = p_profile;
    return 'wrong';
  end if;
  begin
    update public.profiles set phone_verified_at = now() where id = p_profile;
  exception when unique_violation then return 'taken';
  end;
  -- Kept (already used) so the hourly limit still counts.
  update public.phone_codes set expires_at = now() where profile_id = p_profile;
  return 'verified';
end $$;

-- ------------------------------------------------------------------ invite preview
-- Opened before signing in: only the network name and who invites.
create function public.invite_info(p_token text)
returns table (network_name text, invited_by text, members int, is_valid boolean)
language sql stable security definer set search_path = '' as $$
  select n.name, split_part(p.full_name, ' ', 1),
         (select count(*)::int from public.network_members m where m.network_id = n.id),
         i.uses_left > 0 and i.expires_at > now()
  from public.network_invites i
  join public.networks n on n.id = i.network_id
  join public.profiles p on p.id = i.created_by
  where i.token = p_token
$$;

revoke execute on function public.issue_phone_code(uuid, text), public.confirm_phone_code(uuid, text),
  public.invite_info(text) from public, anon, authenticated;
grant execute on function public.issue_phone_code(uuid, text), public.confirm_phone_code(uuid, text) to service_role;
grant execute on function public.invite_info(text) to anon, authenticated, service_role;

-- ------------------------------------------------------------------ live updates
alter publication supabase_realtime add table public.payments, public.tandas, public.tanda_members;

-- ------------------------------------------------------------------ daily job (7:00 in Mexico City)
create extension if not exists pg_cron;
select cron.schedule('heytanda-daily', '0 13 * * *', 'select public.run_daily()');
