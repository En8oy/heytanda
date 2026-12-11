-- access
begin;
\ir helpers.psql

create temp table ctx as select pg_temp.new_tanda(4) as tanda;
grant select on ctx to authenticated;
select pg_temp.act_as(2);
set local role authenticated;
select is((select count(*) from payments), 8::bigint, 'a member sees the payments of the tanda');
select is((select count(*) from profiles), 4::bigint, 'and the names in the network');
select throws_ok('select phone from profiles', '42501', null, 'never the phones');
select is((select count(*) from payout_accounts), 1::bigint, 'only their own account');
select throws_ok($$ update payments set status = 'paid', paid_at = now() $$, '42501', null, 'cannot mark payments as paid');
select throws_ok($$ select record_transfer('a', 'b', 1) $$, '42501', null, 'cannot report transfers');
select throws_ok($$ select settle_default((select tanda from ctx), null) $$, '42501', null, 'cannot remove a member');
select throws_ok($$ select * from rating_of(null) $$, '42501', null, 'cannot look up ratings of strangers');
reset role;
select pg_temp.act_as(20);
set local role authenticated;
select is((select count(*) from payments) + (select count(*) from tandas) + (select count(*) from networks), 0::bigint, 'an outsider sees nothing');
select is((select count(*) from profiles), 1::bigint, 'only themselves');
reset role;
set local role anon;
select throws_ok('select * from tandas', '42501', null, 'without a session there is no access');
select throws_ok($$ select create_network('x') $$, '42501', null, 'and no RPCs');
reset role;

select * from finish();
rollback;
