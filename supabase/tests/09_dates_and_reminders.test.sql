-- paydays, grace period and reminders
begin;
\ir helpers.psql

-- dates
select is((select array_agg(round_date('2026-12-11', 'semimonthly', r) order by r) from generate_series(1, 6) r),
  '{2026-12-15,2026-12-31,2027-01-15,2027-01-31,2027-02-15,2027-02-28}'::date[], 'the 15th and the last day, even in February');
select is(round_date('2026-12-15', 'semimonthly', 1), '2026-12-15'::date, 'a payday is its own first round');
select is(round_date('2026-12-16', 'semimonthly', 1), '2026-12-31'::date, 'after the 15th: the last day');
select is(round_date('2026-12-31', 'semimonthly', 2), '2027-01-15'::date, 'from the last day to the 15th');
select is(round_date('2027-01-31', 'monthly', 2), '2027-02-28'::date, 'monthly from the 31st');
select is((select min(due_date) from tanda_dates(mx_today() - 30, 'weekly', 4)), mx_today(), 'the calendar never starts in the past');

-- grace period
select pg_temp.act_as(25);
create temp table g as select create_network('Grace') as net;
select throws_ok($$ select create_tanda((select net from g), 'Bad', 10000, 4, 'weekly', mx_today(), true, 10) $$, '23514', null, 'grace: only 1, 3, 5 or 7');
select throws_ok($$ select create_tanda((select net from g), 'Bad', 10000, 4, 'biweekly', mx_today(), true) $$, '23514', null, 'every 14 days is gone');
select lives_ok($$ select create_tanda((select net from g), 'Half', 10000, 4, 'semimonthly', '2030-01-03', true) $$, 'semimonthly');
select results_eq($$ select start_date, grace_days from tandas where name = 'Half' $$, $$ values ('2030-01-15'::date, 3) $$, 'starts on a payday; 3 days by default');

-- reminders: 4 people, weekly, grace of 3 days
create temp table ctx as select pg_temp.new_tanda(4) as tanda;
update tandas set grace_days = 3 where id = (select tanda from ctx);
create function pg_temp.kinds(d int) returns text language sql as
  $$ select string_agg(kind || ' ' || n, ', ' order by kind) from (
       select kind, count(*) n from pending_reminders((select tanda from ctx), mx_today() + d) group by kind) x $$;
create function pg_temp.claim(d int) returns bigint language sql as
  $$ select count(*) from claim_reminders((select decrypted_secret from vault.decrypted_secrets where name = 'reminders_secret'), (select tanda from ctx), mx_today() + d) $$;

select is(pg_temp.kinds(0), 'collect 2, today 2', 'due date: two pay, two collect');
select is((select distinct amount_cents from pending_reminders((select tanda from ctx)) where kind = 'collect'), 20000::bigint, 'the receiver is told the whole amount of the round');
select throws_ok($$ select * from claim_reminders('guess') $$, 'P0001', 'NOT_ALLOWED', 'only with the secret');
select throws_ok($$ select * from claim_reminders(null) $$, 'P0001', 'NOT_ALLOWED', 'no secret is not a secret');
select is(pg_temp.claim(0), 4::bigint, 'claims the four messages');
select is(pg_temp.claim(0), 0::bigint, 'a second run repeats nothing');
update reminders set claimed_at = now() - interval '1 hour', sent_at = case when kind = 'today' then now() end;
select is(pg_temp.claim(0), 2::bigint, 'only what failed is tried again');
update reminders set claimed_at = now() - interval '1 hour', attempts = 3;
select is(pg_temp.claim(0), 0::bigint, 'three attempts at most');

-- One of them pays; the other does not.
create temp table r1 as select * from payments where tanda_id = (select tanda from ctx) and round = 1;
select pg_temp.pay((select id from r1 order by id limit 1));
select is((select count(*) from pending_reminders((select tanda from ctx)) where kind = 'today'), 1::bigint, 'whoever paid is not reminded');
select run_daily(mx_today() + 1);
select is(pg_temp.kinds(1), 'late 1', 'one day after: late');
select is((select last_date from pending_reminders((select tanda from ctx), mx_today() + 1)), mx_today() + 3, 'with the last day to pay');
select is(pg_temp.claim(1), 1::bigint, 'told once');
select is(pg_temp.claim(2), 0::bigint, 'not every day');
select is(pg_temp.kinds(3), 'last 1', 'last day of grace');
select is(run_daily(mx_today() + 3)->>'defaults', '0', 'still in on the last day');
select is((select count(*) from pending_reminders((select tanda from ctx), mx_today() + 5)
           where kind = 'before' and payment_id in (select id from payments where payee_id = (select payer_id from r1 order by id desc limit 1))),
  0::bigint, 'no reminder to pay someone on hold');
select is(run_daily(mx_today() + 4)->>'defaults', '1', 'out the day after');
select is((select count(*) from pending_reminders((select tanda from ctx), mx_today() + 4) where kind in ('late', 'last')), 0::bigint, 'and no more reminders');
select is((select count(*) > 0 from pending_reminders((select tanda from ctx), mx_today() + 5) where kind = 'before'), true, 'two days before the next round');

-- access
select is(has_function_privilege('authenticated', 'claim_reminders(text, uuid, date)', 'execute')
  or has_function_privilege('authenticated', 'pending_reminders(uuid, date)', 'execute')
  or has_function_privilege('authenticated', 'trigger_reminders(uuid)', 'execute')
  or has_function_privilege('authenticated', 'configure_reminders(text)', 'execute')
  or has_table_privilege('authenticated', 'reminders', 'select'), false, 'reminders are closed to the client');
select is(has_function_privilege('authenticated', 'tanda_dates(date, text, int)', 'execute'), true, 'the calendar is open');

select * from finish();
rollback;
