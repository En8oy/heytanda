-- collects first and disappears
begin;
\ir helpers.psql

create temp table ctx as select pg_temp.new_tanda(10) as tanda;
alter table ctx add bad uuid;
update ctx set bad = pg_temp.at(tanda, 1);
select pg_temp.pay_round(tanda, 1) from ctx;
select is((select pg_temp.net(tanda, bad) from ctx), 80000::bigint, 'receives 4 quotas in round 1');
select pg_temp.pay(id, due_date + time '18:00') from payments, ctx where tanda_id = tanda and round = 2 and payer_id <> bad;
select is(run_daily(mx_today() + 8)->>'late', '1', 'misses round 2');
select is(run_daily(mx_today() + 14)->>'defaults', '0', 'grace period: 7 days');
select pg_temp.pay(id, due_date + time '18:00') from payments, ctx where tanda_id = tanda and round = 3 and payer_id <> bad;
select is(run_daily(mx_today() + 15)->>'defaults', '1', 'after the grace period the member is out');
select is((select sum(amount_cents) from payments, ctx where tanda_id = tanda and kind = 'recovery'), 80000::bigint, 'owes exactly what was received');
select is((select count(*) from payments, ctx where tanda_id = tanda and bad in (payer_id, payee_id) and kind <> 'recovery' and status in ('pending', 'late')), 0::bigint, 'loses the second half');
select is((select array_agg(distinct amount_cents order by amount_cents) from payments, ctx where tanda_id = tanda and kind = 'recovery'), array[8888, 8889], 'the gap is split evenly among 9');
select is((select open_debt_cents from ctx, rating_of(bad)), 80000::bigint, 'the debt shows in the rating');
select throws_ok($$ select assert_can_join((select bad from ctx), 10000, null) $$, 'P0001', 'HAS_DEBT', 'cannot join another tanda while in debt');

select pg_temp.pay(id) from payments, ctx where tanda_id = tanda and kind = 'coverage';
select pg_temp.pay_round(tanda, r) from ctx, generate_series(3, 10) r;
select is((select status from tandas where id = (select tanda from ctx)), 'completed', 'the tanda still finishes');
select is_empty($$ select 1 from tanda_members m, ctx where m.tanda_id = tanda and profile_id <> bad and pg_temp.net(tanda, profile_id) not in (-8888, -8889) $$, 'everyone else loses the same: 1/9 of the gap');
select pg_temp.pay(id) from payments, ctx where tanda_id = tanda and kind = 'recovery';
select is_empty($$ select 1 from tanda_members, ctx where tanda_id = tanda and pg_temp.net(tanda, profile_id) <> 0 $$, 'once the debt is paid, everyone is even');
select is((select open_debt_cents from ctx, rating_of(bad)), 0::bigint, 'and the debt is cleared');

select * from finish();
rollback;
