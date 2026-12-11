-- late members do not collect
begin;
\ir helpers.psql

create temp table ctx as select pg_temp.new_tanda(10) as tanda;
-- Position 2 does not pay in round 1 and collects in round 2.
select pg_temp.pay(id) from payments, ctx where tanda_id = tanda and round = 1 and payer_id <> pg_temp.at(tanda, 2);
select is(run_daily(mx_today()), '{"late": 0, "defaults": 0}'::jsonb, 'on the due date nobody is late yet');
select is(run_daily(mx_today() + 1), '{"late": 1, "defaults": 0}'::jsonb, 'the next day the payment is late');
create temp table to2 as select p.id, p.payer_id from payments p, ctx where tanda_id = tanda and round = 2 and payee_id = pg_temp.at(tanda, 2) limit 1;
select throws_ok($$ select * from prepare_charge((select id from to2), (select payer_id from to2)) $$, 'P0001', 'PAYEE_ON_HOLD', 'a late member does not collect');
select is(pg_temp.pay(p.id, (mx_today() + 3)::timestamptz), 'applied', 'a late payment can always be made') from payments p, ctx where tanda_id = tanda and p.status = 'late';
select lives_ok($$ select * from prepare_charge((select id from to2), (select payer_id from to2)) $$, 'up to date again: collects');
select is((select paid_late from ctx, rating_of(pg_temp.at(tanda, 2))), 1, 'the delay stays in the rating');

select * from finish();
rollback;
