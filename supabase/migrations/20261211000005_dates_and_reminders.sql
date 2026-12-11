-- Paydays on the 15th and the last day of the month, a grace period chosen by the
-- organizer, and reminders by WhatsApp (send-reminders Edge Function).

-- ------------------------------------------------------------------ dates
alter table public.tandas drop constraint tandas_frequency_check, drop constraint tandas_grace_days_check;
update public.tandas set frequency = 'semimonthly' where frequency = 'biweekly';
alter table public.tandas
  add constraint tandas_frequency_check check (frequency in ('weekly', 'semimonthly', 'monthly')),
  add constraint tandas_grace_days_check check (grace_days in (1, 3, 5, 7)),
  alter column grace_days set default 3;

-- semimonthly: the first payday on or after p_start, then one every half month.
create or replace function public.round_date(p_start date, p_frequency text, p_round int) returns date
language sql immutable set search_path = '' as $$
  select case p_frequency
    when 'weekly' then p_start + (p_round - 1) * 7
    when 'monthly' then (p_start + (p_round - 1) * interval '1 month')::date
    when 'semimonthly' then (
      select case when n % 2 = 0 then month_start + 14 else (month_start + interval '1 month')::date - 1 end
      from (select n, (date_trunc('month', p_start::timestamp) + (n / 2) * interval '1 month')::date as month_start
            from (select p_round - 1 + case when extract(day from p_start) > 15 then 1 else 0 end as n) a) b)
  end
$$;

-- The calendar people see before they accept. If the tanda fills up late, it starts today.
create function public.tanda_dates(p_start date, p_frequency text, p_size int)
returns table (round int, due_date date)
language sql stable security definer set search_path = '' as $$
  select r, public.round_date(greatest(p_start, public.mx_today()), p_frequency, r)
  from generate_series(1, least(p_size, 20)) r
$$;

drop function public.create_tanda(uuid, text, int, int, text, date, boolean);
create function public.create_tanda(
  p_network uuid, p_name text, p_contribution_cents int, p_size int, p_frequency text, p_start_date date,
  p_accept_terms boolean, p_grace_days int default 3
) returns uuid
language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  if not public.is_network_member(p_network) then raise exception 'NOT_A_MEMBER'; end if;
  if p_start_date < public.mx_today() then raise exception 'START_DATE_IN_PAST'; end if;
  insert into public.tandas (network_id, organizer_id, name, contribution_cents, size, frequency, start_date, grace_days)
  values (p_network, auth.uid(), trim(p_name), p_contribution_cents, p_size, p_frequency,
          -- An unknown frequency has no date: keep the original so the check constraint answers.
          coalesce(public.round_date(p_start_date, p_frequency, 1), p_start_date), p_grace_days)
  returning id into v_id;
  perform public.join_tanda(v_id, p_accept_terms);
  return v_id;
end $$;

-- ------------------------------------------------------------------ reminders
-- One row per message. Nobody can turn them off: being out of a tanda is serious
-- enough that everyone must have been told before.
--   before  up to 2 days before      today  the due date
--   late    from the day after       last   the last day of the grace period
--   collect the receiver, when their round is near
create table public.reminders (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('before', 'today', 'late', 'last', 'collect')),
  -- Payment and due date (a hold can move the date), or tanda and round for "collect".
  subject text not null,
  attempts int not null default 1,
  claimed_at timestamptz not null default now(),
  sent_at timestamptz,
  unique (profile_id, kind, subject)
);
alter table public.reminders enable row level security;
revoke all on public.reminders from anon, authenticated;
grant all on public.reminders to service_role;

-- What has to be sent today, from live data: whoever already paid is never bothered.
create function public.pending_reminders(p_tanda uuid default null, p_today date default public.mx_today())
returns table (profile_id uuid, kind text, subject text, tanda_id uuid, tanda_name text, payment_id uuid,
               other_name text, amount_cents bigint, due_date date, last_date date)
language sql stable security definer set search_path = '' as $$
  select p.payer_id,
         case when p.status = 'late' and p.due_date + t.grace_days = p_today then 'last'
              when p.status = 'late' then 'late'
              when p.due_date = p_today then 'today'
              else 'before' end,
         p.id || ':' || p.due_date, t.id, t.name, p.id, payee.full_name, p.amount_cents::bigint,
         p.due_date, p.due_date + t.grace_days
  from public.payments p
  join public.tandas t on t.id = p.tanda_id and t.status = 'active'
  join public.profiles payee on payee.id = p.payee_id
  where (p_tanda is null or t.id = p_tanda) and p.kind <> 'recovery' and (
    (p.status = 'late' and p.due_date + t.grace_days >= p_today)
    -- While the receiver is on hold this payment cannot be made.
    or (p.status = 'pending' and p.due_date between p_today and p_today + 2 and not public.is_on_hold(t.id, p.payee_id)))
  union all
  select p.payee_id, 'collect', t.id || ':' || p.round, t.id, t.name, null, null, sum(p.amount_cents),
         max(p.due_date), max(p.due_date) + t.grace_days
  from public.payments p
  join public.tandas t on t.id = p.tanda_id and t.status = 'active'
  where (p_tanda is null or t.id = p_tanda) and p.kind = 'contribution' and p.status <> 'cancelled'
    and not public.is_on_hold(t.id, p.payee_id)
  group by t.id, p.round, p.payee_id
  having max(p.due_date) between p_today and p_today + 2 and bool_or(p.status = 'pending')
$$;

-- Reserves what is about to be sent, so two runs never send the same message. One that
-- failed is offered again after 30 minutes, 3 times at most. 50 per run: the job runs
-- 8 times a day, so raise it once there are more than 400 messages a day.
-- The secret is created below and only the database knows it.
create function public.claim_reminders(p_secret text, p_tanda uuid default null, p_today date default public.mx_today())
returns table (id uuid, kind text, phone text, full_name text, tanda_id uuid, tanda_name text, payment_id uuid,
               other_name text, amount_cents bigint, due_date date, last_date date)
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_column
begin
  if not exists (select 1 from vault.decrypted_secrets s where s.name = 'reminders_secret' and s.decrypted_secret = p_secret) then
    raise exception 'NOT_ALLOWED';
  end if;
  return query
    with due as (
      select d.*, pr.phone, pr.full_name
      from public.pending_reminders(p_tanda, p_today) d
      join public.profiles pr on pr.id = d.profile_id and pr.phone_verified_at is not null
      left join public.reminders r on r.profile_id = d.profile_id and r.kind = d.kind and r.subject = d.subject
      where r.id is null or (r.sent_at is null and r.attempts < 3 and r.claimed_at < now() - interval '30 minutes')
      order by d.last_date, d.profile_id limit 50
    ), claimed as (
      insert into public.reminders as r (profile_id, kind, subject)
      select due.profile_id, due.kind, due.subject from due
      on conflict (profile_id, kind, subject) do update set attempts = r.attempts + 1, claimed_at = now()
        where r.sent_at is null and r.attempts < 3 and r.claimed_at < now() - interval '30 minutes'
      returning r.id, r.profile_id, r.kind, r.subject
    )
    select c.id, d.kind, d.phone, d.full_name, d.tanda_id, d.tanda_name, d.payment_id,
           d.other_name, d.amount_cents, d.due_date, d.last_date
    from claimed c join due d on d.profile_id = c.profile_id and d.kind = c.kind and d.subject = c.subject;
end $$;

create extension if not exists pg_net;
select vault.create_secret(encode(extensions.gen_random_bytes(32), 'hex'), 'reminders_secret', 'Shared by the cron job and send-reminders');

-- Once per environment: select configure_reminders('https://<ref>.supabase.co/functions/v1');
create function public.configure_reminders(p_functions_url text) returns void
language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  select id into v_id from vault.secrets where name = 'functions_url';
  if v_id is null then perform vault.create_secret(p_functions_url, 'functions_url');
  else perform vault.update_secret(v_id, p_functions_url); end if;
end $$;

-- Calls the Edge Function. Does nothing until configure_reminders() has run.
create function public.trigger_reminders(p_tanda uuid default null) returns bigint
language plpgsql security definer set search_path = '' as $$
declare v_url text; v_secret text;
begin
  select decrypted_secret into v_url from vault.decrypted_secrets where name = 'functions_url';
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'reminders_secret';
  if v_url is null or v_secret is null then return null; end if;
  return net.http_post(
    url := v_url || '/send-reminders',
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-reminders-secret', v_secret),
    body := jsonb_build_object('tanda_id', p_tanda),
    timeout_milliseconds := 150000);
end $$;

create or replace function public.start_tanda(p_tanda uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare t public.tandas; m record;
begin
  select * into t from public.tandas where id = p_tanda for update;
  if not found or t.organizer_id is distinct from auth.uid() then raise exception 'NOT_ORGANIZER'; end if;
  if t.status <> 'forming' then raise exception 'TANDA_CLOSED'; end if;
  if (select count(*) from public.tanda_members where tanda_id = p_tanda) <> t.size then raise exception 'TANDA_NOT_FULL'; end if;
  for m in select profile_id from public.tanda_members where tanda_id = p_tanda order by profile_id loop
    perform public.assert_can_join(m.profile_id, t.contribution_cents, p_tanda);
  end loop;

  -- Best track record collects first. Members of the last pair have always paid in
  -- at least what they have received, so that is where newcomers go.
  with ranked as (
    select tm.profile_id, row_number() over (
      order by r.level desc, r.completed desc, r.paid_late, r.paid_on_time desc, random()) as n
    from public.tanda_members tm cross join lateral public.rating_of(tm.profile_id) r
    where tm.tanda_id = p_tanda
  )
  update public.tanda_members tm
  set position = case when n % 2 = 1 then (n + 1) / 2 else n / 2 + t.size / 2 end
  from ranked where ranked.profile_id = tm.profile_id and tm.tanda_id = p_tanda;

  insert into public.payments (tanda_id, round, payer_id, payee_id, amount_cents, due_date)
  select p_tanda, s.round, a.profile_id, b.profile_id, t.contribution_cents, d.due_date
  from public.tanda_schedule(t.size) s
  join public.tanda_dates(t.start_date, t.frequency, t.size) d on d.round = s.round
  join public.tanda_members a on a.tanda_id = p_tanda and a.position = s.payer_position
  join public.tanda_members b on b.tanda_id = p_tanda and b.position = s.payee_position
  order by s.round;
  update public.tandas set status = 'active',
    start_date = (select min(due_date) from public.payments where tanda_id = p_tanda)
  where id = p_tanda;

  -- The first round can be today or tomorrow: tell them now.
  perform public.trigger_reminders(p_tanda);
end $$;

revoke execute on function public.tanda_dates(date, text, int), public.pending_reminders(uuid, date),
  public.claim_reminders(text, uuid, date), public.configure_reminders(text), public.trigger_reminders(uuid),
  public.create_tanda(uuid, text, int, int, text, date, boolean, int)
from public, anon, authenticated;
grant execute on function public.claim_reminders(text, uuid, date) to service_role;
grant execute on function public.tanda_dates(date, text, int),
  public.create_tanda(uuid, text, int, int, text, date, boolean, int) to authenticated;

-- 10:00 to 17:00 in Mexico City. Runs after the first one only pick up what failed.
select cron.schedule('heytanda-reminders', '0 16-23 * * *', 'select public.trigger_reminders()');
