alter table public.profiles enable row level security;
alter table public.payout_accounts enable row level security;
alter table public.networks enable row level security;
alter table public.network_members enable row level security;
alter table public.network_invites enable row level security;
alter table public.tandas enable row level security;
alter table public.tanda_members enable row level security;
alter table public.payments enable row level security;
alter table public.charges enable row level security;
alter table public.transfers enable row level security;

revoke all on all tables in schema public from anon, authenticated;
grant all on all tables in schema public to service_role;

-- Names only. Phones are private: my_profile() returns your own.
grant select (id, full_name) on public.profiles to authenticated;
grant select on public.payout_accounts, public.networks, public.network_members, public.tandas,
  public.tanda_members, public.payments, public.charges to authenticated;

create policy "people who share a network" on public.profiles for select to authenticated
  using (id = (select auth.uid()) or exists (
    select 1 from public.network_members nm where nm.profile_id = profiles.id and public.is_network_member(nm.network_id)));
create policy "own accounts" on public.payout_accounts for select to authenticated
  using (profile_id = (select auth.uid()));
create policy "members see their networks" on public.networks for select to authenticated
  using (public.is_network_member(id));
create policy "members see each other" on public.network_members for select to authenticated
  using (public.is_network_member(network_id));
create policy "network sees its tandas" on public.tandas for select to authenticated
  using (public.is_network_member(network_id));
create policy "network sees tanda members" on public.tanda_members for select to authenticated
  using (exists (select 1 from public.tandas t where t.id = tanda_id and public.is_network_member(t.network_id)));

create function public.is_tanda_member(p_tanda uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.tanda_members
                 where tanda_id = p_tanda and profile_id = (select auth.uid()))
$$;
create policy "tanda sees its payments" on public.payments for select to authenticated
  using (public.is_tanda_member(tanda_id));
create policy "payer sees the charge" on public.charges for select to authenticated
  using (exists (select 1 from public.payments p where p.id = payment_id and p.payer_id = (select auth.uid())));

-- Functions are closed by default; only the client RPCs are opened.
revoke execute on all functions in schema public from public, anon, authenticated;
alter default privileges in schema public revoke execute on functions from public, anon, authenticated;
alter default privileges revoke execute on functions from public;
grant execute on all functions in schema public to service_role;
grant execute on function
  public.is_network_member(uuid), public.is_tanda_member(uuid), public.network_ratings(uuid),
  public.save_profile(text, text), public.my_profile(),
  public.create_network(text), public.create_invite(uuid), public.accept_invite(text),
  public.create_tanda(uuid, text, int, int, text, date, boolean), public.join_tanda(uuid, boolean),
  public.leave_tanda(uuid), public.start_tanda(uuid)
to authenticated;
