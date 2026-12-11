-- joining rules
begin;
\ir helpers.psql

select pg_temp.act_as(1);
create temp table ctx as select create_network('Friends') as net;
select throws_ok($$ select create_tanda((select net from ctx), 'Big', 20001, 4, 'weekly', mx_today(), true) $$, 'P0001', 'ABOVE_LEVEL_LIMIT', 'newcomers: up to $200');
select throws_ok($$ select create_tanda((select net from ctx), 'Odd', 20000, 5, 'weekly', mx_today(), true) $$, '23514', null, 'the size must be even');
select throws_ok($$ select create_tanda((select net from ctx), 'Terms', 20000, 4, 'weekly', mx_today(), false) $$, 'P0001', 'TERMS_REQUIRED', 'terms must be accepted');
alter table ctx add tanda uuid;
update ctx set tanda = create_tanda(net, 'Ok', 20000, 4, 'weekly', mx_today(), true);
select throws_ok($$ select create_tanda((select net from ctx), 'Second', 20000, 4, 'weekly', mx_today(), true) $$, 'P0001', 'TOO_MANY_TANDAS', 'newcomers: one tanda at a time');
select throws_ok($$ select start_tanda((select tanda from ctx)) $$, 'P0001', 'TANDA_NOT_FULL', 'cannot start until full');
select pg_temp.act_as(2);
select throws_ok($$ select join_tanda((select tanda from ctx), true) $$, 'P0001', 'NOT_A_MEMBER', 'only people in the network can join');
select throws_ok($$ select accept_invite('nope') $$, 'P0001', 'INVITE_NOT_VALID', 'a made up invite does not work');
select pg_temp.act_as(1);
alter table ctx add token text;
update ctx set token = create_invite(net);
select pg_temp.act_as(2);
select lives_ok($$ select accept_invite((select token from ctx)) $$, 'enters with the invite');
update payout_accounts set status = 'error' where profile_id = pg_temp.uid(2);
select throws_ok($$ select join_tanda((select tanda from ctx), true) $$, 'P0001', 'NO_ACTIVE_ACCOUNT', 'needs an active CLABE');
update payout_accounts set status = 'active' where profile_id = pg_temp.uid(2);
update profiles set phone_verified_at = null where id = pg_temp.uid(2);
select throws_ok($$ select join_tanda((select tanda from ctx), true) $$, 'P0001', 'PHONE_NOT_VERIFIED', 'needs a verified phone');

select * from finish();
rollback;
