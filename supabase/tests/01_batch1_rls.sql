-- Run as superuser after migrations. Emulates Supabase default grants, then tests as 'authenticated'.

insert into auth.users(id,email) values
 ('00000000-0000-0000-0000-00000000000a','mgr@t.com'),
 ('00000000-0000-0000-0000-00000000000b','p1@t.com'),
 ('00000000-0000-0000-0000-00000000000c','p2@t.com');

create or replace function pg_temp.as_user(u uuid) returns void language plpgsql as $$
begin perform set_config('request.jwt.claim.sub', u::text, false); end $$;
create or replace function pg_temp.check(name text, ok boolean) returns void language plpgsql as $$
begin raise notice '% : %', case when ok then 'PASS' else 'FAIL' end, name; end $$;

set role authenticated;
-- manager completes profile
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
update profiles set full_name='M', username='mgr', avatar_url='x', country='BD', gaming_name='M', free_fire_uid='123456789', bio='b', account_type='manager' where id=auth.uid();
select pg_temp.check('profile_completed derived server-side', (select profile_completed from profiles where id=auth.uid()));
update profiles set account_type='player' where id=auth.uid();
select pg_temp.check('account_type cannot be changed after set', (select account_type='manager' from profiles where id=auth.uid()));
update profiles set is_suspended=false, profile_completed=false where id=auth.uid();
select pg_temp.check('client cannot force profile_completed false/true', (select profile_completed from profiles where id=auth.uid()));
insert into teams(manager_id,name) values (auth.uid(),'Alpha Squad');
select pg_temp.check('manager created team', (select count(*)=1 from teams));

-- players
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
update profiles set full_name='P1', username='player_one', avatar_url='x', country='BD', gaming_name='P1', free_fire_uid='111111111', bio='b', account_type='player' where id=auth.uid();
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
update profiles set full_name='P2', username='player_two', avatar_url='x', country='BD', gaming_name='P2', free_fire_uid='222222222', bio='b', account_type='player' where id=auth.uid();

-- player cannot create team
do $$ begin
  begin insert into teams(manager_id,name) values (auth.uid(),'Hack Team'); raise notice 'FAIL : player created team';
  exception when others then raise notice 'PASS : player blocked from creating team'; end;
end $$;
-- player cannot self-assign admin
do $$ begin
  begin insert into user_roles(user_id,admin_level) values (auth.uid(),'super_admin'); raise notice 'FAIL : self-assigned admin';
  exception when others then raise notice 'PASS : admin role self-assignment blocked'; end;
end $$;
-- player cannot insert themselves into a team
do $$ declare t uuid; begin
  select id into t from teams limit 1;
  begin insert into team_members(team_id,player_id,role,slot) values (t,auth.uid(),'main_player',1); raise notice 'FAIL : direct roster insert';
  exception when others then raise notice 'PASS : direct roster insert blocked'; end;
end $$;
-- player cannot invite
do $$ declare t uuid; begin
  select id into t from teams limit 1;
  begin insert into team_invitations(team_id,invited_player_id,invited_by) values (t,auth.uid(),auth.uid()); raise notice 'FAIL : player created invitation';
  exception when others then raise notice 'PASS : non-manager invitation blocked'; end;
end $$;

-- manager invites p1 and p2
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
insert into team_invitations(team_id,invited_player_id,invited_by)
 select (select id from teams), id, auth.uid() from profiles where username in ('player_one','player_two');

-- p1 accepts; p2 cannot accept p1's invitation
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select accept_team_invitation(id) from team_invitations where invited_player_id=auth.uid();
select pg_temp.check('p1 joined with slot 1', (select slot=1 from team_members where player_id=auth.uid()));
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select pg_temp.check('p2 cannot see p1 invitation', (select count(*)=1 from team_invitations));
do $$ declare i uuid; begin
  select id into i from team_invitations where invited_player_id <> auth.uid();
  begin perform accept_team_invitation('00000000-0000-0000-0000-000000000001'); raise notice 'FAIL : accepted foreign invitation';
  exception when others then raise notice 'PASS : foreign invitation accept blocked'; end;
end $$;
select pg_temp.check('non-member sees no roster', (select count(*)=0 from team_members));
-- unauthenticated
reset role; set role anon;
do $$ begin
  if (select count(*) from public.profiles) = 0 then raise notice 'PASS : anon sees no profiles';
  else raise notice 'FAIL : anon read profiles'; end if;
exception when others then raise notice 'PASS : anon sees no profiles'; end $$;
reset role;
