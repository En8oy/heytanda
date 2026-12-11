-- a full, healthy tanda
begin;
\ir helpers.psql

create temp table ctx as select pg_temp.new_tanda(10) as tanda;
select is((select count(*) from payments where tanda_id = (select tanda from ctx)), 80::bigint, 'start creates the 80 payments');
select pg_temp.pay_round(tanda, r) from ctx, generate_series(1, 9) r;
select is((select status from tandas where id = (select tanda from ctx)), 'active', 'still active before the last round');
select pg_temp.pay_round(tanda, 10) from ctx;
select is((select status from tandas where id = (select tanda from ctx)), 'completed', 'completes itself with the last payment');
select is_empty($$ select 1 from tanda_members, ctx where tanda_id = tanda and pg_temp.net(tanda, profile_id) <> 0 $$, 'everyone received what they paid');
select results_eq($$ select paid_on_time, paid_late, completed, level, max_contribution_cents from rating_of(pg_temp.uid(3)) $$,
  $$ values (8, 0, 1, 2, 50000) $$, 'finishing raises the level');

select * from finish();
rollback;
