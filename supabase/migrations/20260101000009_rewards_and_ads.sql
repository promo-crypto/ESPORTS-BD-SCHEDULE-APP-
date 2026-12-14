-- Wallet, daily rewards (backend-validated), advertisements, sponsored tournaments, rewarded ads
create table public.user_wallets (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  coins bigint not null default 0 check (coins >= 0),
  points bigint not null default 0 check (points >= 0),
  updated_at timestamptz not null default now()
);

create table public.daily_rewards (
  day_number smallint primary key check (day_number between 1 and 7),
  coins integer not null default 0 check (coins >= 0),
  points integer not null default 0 check (points >= 0),
  gift text
);
insert into public.daily_rewards(day_number, coins, points, gift) values
  (1, 10, 5, null), (2, 15, 5, null), (3, 20, 10, null), (4, 25, 10, null),
  (5, 30, 15, null), (6, 40, 20, null), (7, 60, 30, 'Special gift')
on conflict do nothing;

create table public.reward_claims (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  claim_date date not null,                      -- Asia/Dhaka calendar day
  day_number smallint not null check (day_number between 1 and 7),
  streak integer not null check (streak >= 1),
  coins integer not null, points integer not null, gift text,
  created_at timestamptz not null default now(),
  unique (user_id, claim_date)
);

create table public.reward_transactions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('daily_claim','ad_reward','admin_grant','admin_deduct')),
  coins integer not null default 0,
  points integer not null default 0,
  ref_id uuid,
  note text,
  created_at timestamptz not null default now()
);
create index reward_tx_user_idx on public.reward_transactions(user_id, created_at desc);

create or replace function public.credit_wallet(p_user uuid, p_coins integer, p_points integer)
returns void language sql security definer set search_path = public as $$
  insert into public.user_wallets(user_id, coins, points) values (p_user, p_coins, p_points)
  on conflict (user_id) do update
    set coins = public.user_wallets.coins + excluded.coins,
        points = public.user_wallets.points + excluded.points, updated_at = now();
$$;
revoke all on function public.credit_wallet(uuid,integer,integer) from public, anon, authenticated;

create or replace function public.claim_daily_reward()
returns jsonb language plpgsql security definer set search_path = public as $$
declare today date := (now() at time zone 'Asia/Dhaka')::date;
        last_claim record; new_streak integer; d smallint; rw public.daily_rewards;
begin
  if auth.uid() is null or not public.is_active_user() then raise exception 'Not allowed'; end if;
  select claim_date, streak into last_claim from public.reward_claims
   where user_id = auth.uid() order by claim_date desc limit 1;
  if found and last_claim.claim_date = today then raise exception 'Already claimed today'; end if;
  new_streak := case when found and last_claim.claim_date = today - 1 then last_claim.streak + 1 else 1 end;
  d := ((new_streak - 1) % 7) + 1;
  select * into rw from public.daily_rewards where day_number = d;
  begin
    insert into public.reward_claims(user_id, claim_date, day_number, streak, coins, points, gift)
    values (auth.uid(), today, d, new_streak, rw.coins, rw.points, rw.gift);
  exception when unique_violation then raise exception 'Already claimed today';
  end;
  insert into public.reward_transactions(user_id, kind, coins, points, note)
  values (auth.uid(), 'daily_claim', rw.coins, rw.points, 'Day ' || d);
  perform public.credit_wallet(auth.uid(), rw.coins, rw.points);
  return jsonb_build_object('day', d, 'streak', new_streak, 'coins', rw.coins, 'points', rw.points, 'gift', rw.gift);
end $$;
revoke all on function public.claim_daily_reward() from public, anon;

create or replace function public.admin_adjust_wallet(p_user uuid, p_coins integer, p_points integer, p_note text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.has_permission('manage_rewards') then raise exception 'Not allowed'; end if;
  perform public.credit_wallet(p_user, p_coins, p_points);
  insert into public.reward_transactions(user_id, kind, coins, points, note)
  values (p_user, case when p_coins < 0 or p_points < 0 then 'admin_deduct' else 'admin_grant' end, p_coins, p_points, p_note);
end $$;
revoke all on function public.admin_adjust_wallet(uuid,integer,integer,text) from public, anon;

-- Advertisements
create type public.ad_type as enum ('banner','native','rewarded','interstitial');
create table public.advertisements (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  ad_type public.ad_type not null,
  screen_key text not null,
  admob_unit_id text not null,
  reward_coins integer not null default 0 check (reward_coins >= 0),
  is_active boolean not null default true,
  starts_at timestamptz,
  ends_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  -- ads must never appear in these areas
  constraint ad_forbidden_screens check (screen_key not in
    ('private_chat','team_chat','tournament_chat','tournament_registration','room_credentials','active_match')),
  constraint reward_only_rewarded check (ad_type = 'rewarded' or reward_coins = 0)
);
create trigger trg_ads_updated before update on public.advertisements
  for each row execute function public.set_updated_at();

create table public.sponsored_tournaments (
  tournament_id uuid primary key references public.tournaments(id) on delete cascade,
  sponsor_name text not null,
  sponsor_logo_url text,
  link_url text check (link_url is null or link_url ~* '^https?://'),
  priority integer not null default 0,
  starts_at timestamptz,
  ends_at timestamptz,
  created_by uuid references public.profiles(id),
  created_at timestamptz not null default now()
);

create table public.ad_reward_transactions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  advertisement_id uuid not null references public.advertisements(id) on delete restrict,
  external_txn_id text not null unique,          -- AdMob server-side verification transaction id
  coins integer not null check (coins >= 0),
  created_at timestamptz not null default now()
);
create index ad_reward_user_idx on public.ad_reward_transactions(user_id, created_at desc);

-- Called only by the backend (Edge Function) after AdMob SSV verification
create or replace function public.grant_ad_reward(p_user uuid, p_ad uuid, p_txn text)
returns boolean language plpgsql security definer set search_path = public as $$
declare ad public.advertisements; today_count integer; inserted uuid;
begin
  select * into ad from public.advertisements where id = p_ad and is_active and ad_type = 'rewarded';
  if not found then raise exception 'Invalid rewarded ad'; end if;
  select count(*) into today_count from public.ad_reward_transactions
   where user_id = p_user and (created_at at time zone 'Asia/Dhaka')::date = (now() at time zone 'Asia/Dhaka')::date;
  if today_count >= 10 then raise exception 'Daily rewarded ad limit reached'; end if;
  insert into public.ad_reward_transactions(user_id, advertisement_id, external_txn_id, coins)
  values (p_user, p_ad, p_txn, ad.reward_coins) on conflict (external_txn_id) do nothing returning id into inserted;
  if inserted is null then return false; end if;      -- replayed verification, no double credit
  insert into public.reward_transactions(user_id, kind, coins, ref_id, note)
  values (p_user, 'ad_reward', ad.reward_coins, inserted, 'Rewarded ad');
  perform public.credit_wallet(p_user, ad.reward_coins, 0);
  return true;
end $$;
revoke all on function public.grant_ad_reward(uuid,uuid,text) from public, anon, authenticated;
grant execute on function public.grant_ad_reward(uuid,uuid,text) to service_role;

create or replace view public.leaderboard as
  select p.id as user_id, p.username, p.gaming_name, p.avatar_url, w.points,
         rank() over (order by w.points desc) as rank
    from public.user_wallets w join public.profiles p on p.id = w.user_id
   where w.points > 0 order by w.points desc limit 100;
revoke all on public.leaderboard from anon;
grant select on public.leaderboard to authenticated;

create trigger trg_audit_ads after insert or update or delete on public.advertisements
  for each row execute function public.audit_row();
create trigger trg_audit_daily_rewards after insert or update or delete on public.daily_rewards
  for each row execute function public.audit_row();
create trigger trg_audit_sponsored after insert or update or delete on public.sponsored_tournaments
  for each row execute function public.audit_row();

alter table public.user_wallets enable row level security;
alter table public.daily_rewards enable row level security;
alter table public.reward_claims enable row level security;
alter table public.reward_transactions enable row level security;
alter table public.advertisements enable row level security;
alter table public.sponsored_tournaments enable row level security;
alter table public.ad_reward_transactions enable row level security;

create policy wallet_select on public.user_wallets for select to authenticated using (user_id = auth.uid());
create policy dr_select on public.daily_rewards for select to authenticated using (true);
create policy dr_admin on public.daily_rewards for all to authenticated
  using (public.has_permission('manage_rewards')) with check (public.has_permission('manage_rewards'));
create policy claims_select on public.reward_claims for select to authenticated using (user_id = auth.uid());
create policy rtx_select on public.reward_transactions for select to authenticated
  using (user_id = auth.uid() or public.has_permission('manage_rewards'));
create policy ads_select on public.advertisements for select to authenticated
  using (is_active and (starts_at is null or starts_at <= now()) and (ends_at is null or ends_at >= now())
         or public.has_permission('manage_ads'));
create policy ads_admin on public.advertisements for all to authenticated
  using (public.has_permission('manage_ads')) with check (public.has_permission('manage_ads'));
create policy sponsored_select on public.sponsored_tournaments for select to authenticated using (true);
create policy sponsored_admin on public.sponsored_tournaments for all to authenticated
  using (public.has_permission('manage_ads')) with check (public.has_permission('manage_ads'));
create policy adrtx_select on public.ad_reward_transactions for select to authenticated
  using (user_id = auth.uid() or public.has_permission('manage_rewards'));
-- no client INSERT/UPDATE/DELETE on wallets, claims, transactions or ad rewards
revoke insert, update, delete on public.user_wallets, public.reward_claims,
  public.reward_transactions, public.ad_reward_transactions from authenticated, anon;
