create function public.mx_today() returns date
language sql stable set search_path = '' as $$
  select (now() at time zone 'America/Mexico_City')::date
$$;

create function public.is_network_member(p_network uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.network_members
                 where network_id = p_network and profile_id = (select auth.uid()))
$$;

-- ------------------------------------------------------------------ rating

-- Track record, only from what happened in tandas. Never call it from the client:
-- network_ratings() limits it to people who share a network.
create function public.rating_of(p_profile uuid)
returns table (paid_on_time int, paid_late int, completed int, defaults int, open_debt_cents bigint,
               level int, max_contribution_cents int)
language sql stable security definer set search_path = '' as $$
  with p as (
    select
      count(*) filter (where status = 'paid' and kind <> 'recovery'
        and (paid_at at time zone 'America/Mexico_City')::date <= due_date)::int as on_time,
      count(*) filter (where status = 'late' or (status = 'paid' and kind <> 'recovery'
        and (paid_at at time zone 'America/Mexico_City')::date > due_date))::int as late,
      coalesce(sum(amount_cents) filter (where kind = 'recovery' and status = 'pending'), 0) as debt
    from public.payments where payer_id = p_profile
  ), m as (
    select count(*) filter (where t.status = 'completed' and tm.status = 'active')::int as completed,
           count(*) filter (where tm.status = 'defaulted')::int as defaults
    from public.tanda_members tm join public.tandas t on t.id = tm.tanda_id
    where tm.profile_id = p_profile
  ), l as (
    select case when defaults > 0 or completed = 0 then 1
                when completed < 3 or late * 10 > on_time + late then 2
                else 3 end as level
    from p, m
  )
  select on_time, late, completed, defaults, debt, level,
         case level when 1 then 20000 when 2 then 50000 else 200000 end
  from p, m, l
$$;

create function public.network_ratings(p_network uuid)
returns table (profile_id uuid, full_name text, paid_on_time int, paid_late int, completed int,
               defaults int, open_debt_cents bigint, level int, max_contribution_cents int)
language sql stable security definer set search_path = '' as $$
  select pr.id, pr.full_name, r.*
  from public.network_members nm
  join public.profiles pr on pr.id = nm.profile_id
  cross join lateral public.rating_of(pr.id) r
  where nm.network_id = p_network and public.is_network_member(p_network)
  order by r.level desc, r.completed desc, pr.full_name
$$;

-- ------------------------------------------------------------------ people

create function public.save_profile(p_full_name text, p_phone text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'NOT_SIGNED_IN'; end if;
  insert into public.profiles (id, full_name, phone) values (auth.uid(), trim(p_full_name), p_phone)
  on conflict (id) do update set
    full_name = excluded.full_name,
    phone = excluded.phone,
    phone_verified_at = case when profiles.phone = excluded.phone then profiles.phone_verified_at end;
end $$;

create function public.my_profile()
returns table (id uuid, full_name text, phone text, phone_verified boolean, can_receive boolean)
language sql stable security definer set search_path = '' as $$
  select p.id, p.full_name, p.phone, p.phone_verified_at is not null,
         exists (select 1 from public.payout_accounts a where a.profile_id = p.id and a.status = 'active')
  from public.profiles p where p.id = (select auth.uid())
$$;

-- Verified phone, active account, no debt, and within what the level allows: as many
-- tandas at once as the level number. Raises the first thing that is missing.
create function public.assert_can_join(p_profile uuid, p_contribution_cents int, p_tanda uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  if not exists (select 1 from public.profiles where id = p_profile and phone_verified_at is not null) then
    raise exception 'PHONE_NOT_VERIFIED';
  end if;
  if not exists (select 1 from public.payout_accounts where profile_id = p_profile and status = 'active') then
    raise exception 'NO_ACTIVE_ACCOUNT';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(p_profile::text, 0));
  select * into r from public.rating_of(p_profile);
  if r.open_debt_cents > 0 then raise exception 'HAS_DEBT'; end if;
  if p_contribution_cents > r.max_contribution_cents then raise exception 'ABOVE_LEVEL_LIMIT'; end if;
  if (select count(*) from public.tanda_members tm join public.tandas t on t.id = tm.tanda_id
      where tm.profile_id = p_profile and tm.status = 'active' and t.status in ('forming', 'active')
        and t.id <> p_tanda) >= r.level then
    raise exception 'TOO_MANY_TANDAS';
  end if;
end $$;

-- ------------------------------------------------------------------ networks

create function public.create_network(p_name text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  if not exists (select 1 from public.profiles where id = auth.uid()) then raise exception 'NO_PROFILE'; end if;
  insert into public.networks (name, owner_id) values (trim(p_name), auth.uid()) returning id into v_id;
  insert into public.network_members (network_id, profile_id) values (v_id, auth.uid());
  return v_id;
end $$;

create function public.create_invite(p_network uuid) returns text
language plpgsql security definer set search_path = '' as $$
declare v_token text;
begin
  if not public.is_network_member(p_network) then raise exception 'NOT_A_MEMBER'; end if;
  insert into public.network_invites (network_id, created_by) values (p_network, auth.uid()) returning token into v_token;
  return v_token;
end $$;

create function public.accept_invite(p_token text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare i public.network_invites;
begin
  if not exists (select 1 from public.profiles where id = auth.uid()) then raise exception 'NO_PROFILE'; end if;
  select * into i from public.network_invites where token = p_token for update;
  if not found then raise exception 'INVITE_NOT_VALID'; end if;
  if exists (select 1 from public.network_members where network_id = i.network_id and profile_id = auth.uid()) then
    return i.network_id;
  end if;
  if i.uses_left = 0 or i.expires_at < now() then raise exception 'INVITE_NOT_VALID'; end if;
  insert into public.network_members (network_id, profile_id, invited_by) values (i.network_id, auth.uid(), i.created_by);
  update public.network_invites set uses_left = uses_left - 1 where token = p_token;
  return i.network_id;
end $$;

-- ------------------------------------------------------------------ tandas

create function public.join_tanda(p_tanda uuid, p_accept_terms boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare t public.tandas;
begin
  select * into t from public.tandas where id = p_tanda for update;
  if not found or not public.is_network_member(t.network_id) then raise exception 'NOT_A_MEMBER'; end if;
  if t.status <> 'forming' then raise exception 'TANDA_CLOSED'; end if;
  if p_accept_terms is not true then raise exception 'TERMS_REQUIRED'; end if;
  if exists (select 1 from public.tanda_members where tanda_id = p_tanda and profile_id = auth.uid()) then return; end if;
  if (select count(*) from public.tanda_members where tanda_id = p_tanda) >= t.size then raise exception 'TANDA_FULL'; end if;
  perform public.assert_can_join(auth.uid(), t.contribution_cents, p_tanda);
  insert into public.tanda_members (tanda_id, profile_id) values (p_tanda, auth.uid());
end $$;

create function public.create_tanda(
  p_network uuid, p_name text, p_contribution_cents int, p_size int, p_frequency text, p_start_date date,
  p_accept_terms boolean
) returns uuid
language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  if not public.is_network_member(p_network) then raise exception 'NOT_A_MEMBER'; end if;
  if p_start_date < public.mx_today() then raise exception 'START_DATE_IN_PAST'; end if;
  insert into public.tandas (network_id, organizer_id, name, contribution_cents, size, frequency, start_date)
  values (p_network, auth.uid(), trim(p_name), p_contribution_cents, p_size, p_frequency, p_start_date)
  returning id into v_id;
  perform public.join_tanda(v_id, p_accept_terms);
  return v_id;
end $$;

create function public.leave_tanda(p_tanda uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare t public.tandas;
begin
  select * into t from public.tandas where id = p_tanda for update;
  if not found or t.status <> 'forming' then raise exception 'TANDA_CLOSED'; end if;
  if t.organizer_id = auth.uid() then
    update public.tandas set status = 'cancelled' where id = p_tanda;
  else
    delete from public.tanda_members where tanda_id = p_tanda and profile_id = auth.uid();
  end if;
end $$;

create function public.round_date(p_start date, p_frequency text, p_round int) returns date
language sql immutable set search_path = '' as $$
  select (p_start + case p_frequency
    when 'weekly' then (p_round - 1) * interval '7 days'
    when 'biweekly' then (p_round - 1) * interval '14 days'
    else (p_round - 1) * interval '1 month' end)::date
$$;

-- The two-halves schedule for n members (positions 1..n, h = n/2).
-- Round r pays positions k and k+h, with k = ((r-1) mod h) + 1, so each member
-- collects in rounds k and k+h. The other n-2 members each make ONE payment: half
-- of them to each receiver, and in the second cycle they swap receivers. Hence every
-- member pays every other member (except their pair) exactly once.
create function public.tanda_schedule(p_size int)
returns table (round int, payer_position int, payee_position int)
language sql immutable set search_path = '' as $$
  with r as (
    select g as round, p_size / 2 as h, ((g - 1) % (p_size / 2)) + 1 as k, (g - 1) / (p_size / 2) as cycle
    from generate_series(1, p_size) g
  ), payers as (
    select r.*, pos, row_number() over (partition by r.round order by pos) as n
    from r cross join generate_series(1, p_size) pos
    where pos not in (r.k, r.k + r.h)
  )
  select round, pos, case when (n + cycle) % 2 = 1 then k else k + h end from payers
$$;

create function public.start_tanda(p_tanda uuid) returns void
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

  -- A tanda that filled up late starts today, not in the past.
  t.start_date := greatest(t.start_date, public.mx_today());
  update public.tandas set status = 'active', start_date = t.start_date where id = p_tanda;

  insert into public.payments (tanda_id, round, payer_id, payee_id, amount_cents, due_date)
  select p_tanda, s.round, a.profile_id, b.profile_id, t.contribution_cents,
         public.round_date(t.start_date, t.frequency, s.round)
  from public.tanda_schedule(t.size) s
  join public.tanda_members a on a.tanda_id = p_tanda and a.position = s.payer_position
  join public.tanda_members b on b.tanda_id = p_tanda and b.position = s.payee_position
  order by s.round;
end $$;

-- ------------------------------------------------------------------ collecting

-- Late members do not collect: no new charges are created in their favor.
create function public.is_on_hold(p_tanda uuid, p_profile uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.payments
                 where tanda_id = p_tanda and payer_id = p_profile and status = 'late')
$$;

-- Gate for the function that calls Pey. Returns what it needs to build the charge.
-- A payment that is already late can always be paid, so two late members cannot
-- block each other forever.
create function public.prepare_charge(p_payment uuid, p_payer uuid)
returns table (payment_id uuid, folio bigint, amount_cents int, payer_phone text,
               payout_account_id uuid, pey_account_id text, tanda_name text)
language plpgsql security definer set search_path = '' as $$
declare p public.payments; a public.payout_accounts;
begin
  select * into p from public.payments where id = p_payment and payer_id = p_payer;
  if not found then raise exception 'PAYMENT_NOT_FOUND'; end if;
  if p.status not in ('pending', 'late') then raise exception 'PAYMENT_CLOSED'; end if;
  if p.status = 'pending' and p.kind <> 'recovery' and public.is_on_hold(p.tanda_id, p.payee_id) then
    raise exception 'PAYEE_ON_HOLD';
  end if;
  select * into a from public.payout_accounts
  where profile_id = p.payee_id and status = 'active' order by created_at desc limit 1;
  if not found then raise exception 'PAYEE_WITHOUT_ACCOUNT'; end if;
  return query select p.id, p.folio, p.amount_cents, pr.phone, a.id, a.pey_id, t.name
    from public.profiles pr, public.tandas t where pr.id = p.payer_id and t.id = p.tanda_id;
end $$;

create function public.complete_if_done(p_tanda uuid) returns void
language sql security definer set search_path = '' as $$
  update public.tandas set status = 'completed'
  where id = p_tanda and status = 'active' and not exists (
    select 1 from public.payments
    where tanda_id = p_tanda and kind <> 'recovery' and status in ('pending', 'late'))
$$;

-- Applies a confirmed CoDi transfer. Idempotent by transaction id.
-- Returns: applied | duplicate | surplus | unknown
create function public.record_transfer(
  p_pey_id text, p_transaction_id text, p_amount_cents int, p_paid_at timestamptz default now()
) returns text
language plpgsql security definer set search_path = '' as $$
declare c public.charges; p public.payments; v_tanda uuid; v_surplus boolean;
begin
  select * into c from public.charges where pey_id = p_pey_id;
  if not found then return 'unknown'; end if;
  -- Always lock the tanda first: the daily job and other transfers change the same rows.
  select tanda_id into v_tanda from public.payments where id = c.payment_id;
  perform 1 from public.tandas where id = v_tanda for update;
  select * into p from public.payments where id = c.payment_id for update;

  v_surplus := p.status not in ('pending', 'late') or p_amount_cents < p.amount_cents;
  insert into public.transfers (transaction_id, charge_id, amount_cents, surplus)
  values (p_transaction_id, c.id, p_amount_cents, v_surplus) on conflict do nothing;
  if not found then return 'duplicate'; end if;
  if v_surplus then return 'surplus'; end if;

  update public.payments set status = 'paid', paid_at = p_paid_at where id = p.id;
  -- Back up to date: whoever was waiting to pay this member gets two days to do it.
  if p.status = 'late' and not public.is_on_hold(p.tanda_id, p.payer_id) then
    update public.payments set due_date = greatest(due_date, public.mx_today() + 2)
    where tanda_id = p.tanda_id and payee_id = p.payer_id and status = 'pending' and kind <> 'recovery';
  end if;
  perform public.complete_if_done(p.tanda_id);
  return 'applied';
end $$;

-- ------------------------------------------------------------------ default

-- Closes a member's participation and shares the gap. No fund is involved:
--   1. Unpaid payments to and from the member are cancelled. Whoever was not paid
--      simply does not pay them back (their second half stays with the group).
--   2. The remaining gap is split evenly among the active members and settled with
--      the fewest direct payments between them ("coverage").
--   3. The member owes each of them their share ("recovery").
-- If the member had paid in more than received, the group pays them the difference.
create function public.settle_default(p_tanda uuid, p_member uuid, p_today date default public.mx_today())
returns int
language plpgsql security definer set search_path = '' as $$
declare
  t public.tandas;
  v_ids uuid[]; v_delta bigint[]; v_share bigint; v_gap bigint; v_n int; v_total int; v_extra int;
  i int; j int; v_amount bigint;
begin
  select * into t from public.tandas where id = p_tanda for update;
  if not found or t.status <> 'active' then raise exception 'TANDA_NOT_ACTIVE'; end if;
  update public.tanda_members set status = 'defaulted', defaulted_at = now()
  where tanda_id = p_tanda and profile_id = p_member and status = 'active';
  if not found then raise exception 'MEMBER_NOT_ACTIVE'; end if;

  -- What each member is out of pocket because of this one (negative = ahead). Active
  -- members go first in the arrays. Someone who left earlier only counts if this
  -- member still had to pay them a difference: they get it, but share no gap.
  select array_agg(id order by active desc, id), array_agg(balance order by active desc, id),
         sum(balance), count(*) filter (where active), count(*)
  into v_ids, v_delta, v_gap, v_n, v_total
  from (
    select tm.profile_id as id, tm.status = 'active' as active, coalesce(sum(case
      when x.kind = 'contribution' and x.status = 'paid' and tm.status = 'active' then case when x.payer_id = p_member then -x.amount_cents else x.amount_cents end
      when x.kind = 'coverage' and x.status in ('pending', 'late') then case when x.payer_id = p_member then x.amount_cents else -x.amount_cents end
      else 0 end), 0)::bigint as balance
    from public.tanda_members tm
    left join public.payments x on x.tanda_id = p_tanda
      and ((x.payer_id = p_member and x.payee_id = tm.profile_id) or (x.payee_id = p_member and x.payer_id = tm.profile_id))
    where tm.tanda_id = p_tanda and tm.profile_id <> p_member
    group by tm.profile_id, tm.status
  ) b;

  update public.payments set status = 'cancelled'
  where tanda_id = p_tanda and status in ('pending', 'late') and kind <> 'recovery'
    and p_member in (payer_id, payee_id);

  if v_n = 0 then  -- nobody left to share it: the debt stays between the two of them
    insert into public.payments (tanda_id, kind, payer_id, payee_id, amount_cents)
    select p_tanda, 'recovery', p_member, x.id, x.balance
    from unnest(v_ids, v_delta) as x(id, balance) where x.balance > 0;
    perform public.complete_if_done(p_tanda);
    return 0;
  end if;

  if v_gap > 0 then
    v_share := v_gap / v_n;
    v_extra := (v_gap % v_n)::int;  -- leftover cents, one each
    for i in 1 .. v_n loop
      v_amount := v_share + case when i <= v_extra then 1 else 0 end;
      v_delta[i] := v_delta[i] - v_amount;
      if v_amount > 0 then
        insert into public.payments (tanda_id, kind, payer_id, payee_id, amount_cents)
        values (p_tanda, 'recovery', p_member, v_ids[i], v_amount);
      end if;
    end loop;
  elsif v_gap < 0 then
    v_ids := v_ids || p_member;
    v_delta := v_delta || -v_gap;
    v_total := v_total + 1;
  end if;

  -- Deltas add up to zero: match who is ahead with who is behind.
  i := 1; j := 1;
  loop
    while i <= v_total and v_delta[i] >= 0 loop i := i + 1; end loop;
    while j <= v_total and v_delta[j] <= 0 loop j := j + 1; end loop;
    exit when i > v_total or j > v_total;
    v_amount := least(-v_delta[i], v_delta[j]);
    insert into public.payments (tanda_id, kind, payer_id, payee_id, amount_cents, due_date)
    values (p_tanda, 'coverage', v_ids[i], v_ids[j], v_amount, p_today + 7);
    v_delta[i] := v_delta[i] + v_amount;
    v_delta[j] := v_delta[j] - v_amount;
  end loop;

  perform public.complete_if_done(p_tanda);
  return greatest(v_gap, 0)::int;
end $$;

-- Runs every morning: marks late payments and closes members past the grace period.
create function public.run_daily(p_today date default public.mx_today()) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_late int := 0; v_defaults int := 0; v_rows int; t record; d record;
begin
  for t in select id, grace_days from public.tandas where status = 'active' order by id for update loop
    -- Not the payer's fault if the receiver was on hold.
    update public.payments p set status = 'late'
    where p.tanda_id = t.id and p.status = 'pending' and p.kind <> 'recovery' and p.due_date < p_today
      and not public.is_on_hold(t.id, p.payee_id);
    get diagnostics v_rows = row_count;
    v_late := v_late + v_rows;

    for d in
      select p.payer_id from public.payments p
      join public.tanda_members m on m.tanda_id = t.id and m.profile_id = p.payer_id and m.status = 'active'
      where p.tanda_id = t.id and p.status = 'late' and p.due_date + t.grace_days < p_today
      group by p.payer_id order by min(p.due_date), p.payer_id
    loop
      -- Settling one member can cancel what another one owed: check again.
      if exists (select 1 from public.payments where tanda_id = t.id and payer_id = d.payer_id
                 and status = 'late' and due_date + t.grace_days < p_today) then
        perform public.settle_default(t.id, d.payer_id, p_today);
        v_defaults := v_defaults + 1;
      end if;
    end loop;
  end loop;
  return jsonb_build_object('late', v_late, 'defaults', v_defaults);
end $$;
