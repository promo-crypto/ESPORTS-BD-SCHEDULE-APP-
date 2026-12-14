-- Full-flow tests: tournaments, registration, schedules, credentials, chat, rewards, admin, storage.
-- Depends on users/teams created by 01_batch1_rls.sql (mgr 'a', players 'b' (player_one, in team), 'c' (invited, not joined)).
reset role;
create or replace function pg_temp.as_user(u text) returns void language plpgsql as $$
begin perform set_config('request.jwt.claim.sub', u, false); end $$;
create or replace function pg_temp.check(name text, ok boolean) returns void language plpgsql as $$
begin raise notice '% : %', case when coalesce(ok,false) then 'PASS' else 'FAIL' end, name; end $$;
create or replace function pg_temp.expect_fail(name text, stmt text) returns void language plpgsql as $$
begin
  begin execute stmt; raise notice 'FAIL : % (was allowed)', name;
  exception when others then raise notice 'PASS : %', name; end;
end $$;

create or replace function pg_temp.expect_zero_rows(name text, stmt text) returns void language plpgsql as $$
declare n bigint;
begin
  begin execute stmt; get diagnostics n = row_count;
    raise notice '% : %', case when n = 0 then 'PASS' else 'FAIL' end, name;
  exception when others then raise notice 'PASS : %', name; end;
end $$;

-- extra users (as superuser): outsider player e, super admin d, permissionless admin f
insert into auth.users(id,email) values
 ('00000000-0000-0000-0000-00000000000e','e@t.com'),
 ('00000000-0000-0000-0000-00000000000d','d@t.com'),
 ('00000000-0000-0000-0000-00000000000f','f@t.com');
update profiles set full_name='E', username='outsider', avatar_url='x', country='BD', gaming_name='E', free_fire_uid='555555555', bio='b', account_type='player' where id='00000000-0000-0000-0000-00000000000e';
update profiles set full_name='D', username='superadmin', avatar_url='x', country='BD', gaming_name='D', free_fire_uid='444444444', bio='b' where id='00000000-0000-0000-0000-00000000000d';
update profiles set full_name='F', username='plainadmin', avatar_url='x', country='BD', gaming_name='F', free_fire_uid='666666666', bio='b' where id='00000000-0000-0000-0000-00000000000f';
insert into user_roles(user_id, admin_level) values ('00000000-0000-0000-0000-00000000000d','super_admin'),('00000000-0000-0000-0000-00000000000f','admin');

-- player p2 ('c') joins the team too, so the roster has two players
set role authenticated;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select accept_team_invitation(id) from team_invitations where invited_player_id = auth.uid();

-- ===== tournaments =====
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select pg_temp.expect_fail('player cannot create tournament',
  $$insert into tournaments(organizer_id,name,category,format,match_at,registration_deadline,max_slots) values (auth.uid(),'Hack Cup','custom','league',now()+interval '3 days',now()+interval '2 days',10)$$);

select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
insert into tournaments(organizer_id,name,category,format,match_at,registration_deadline,max_slots,status,entry_fee)
 values (auth.uid(),'Dhaka Cup','battle_royale','qualifier',now()+interval '3 days',now()+interval '2 days',12,'published',0);
insert into tournaments(organizer_id,name,category,format,match_at,registration_deadline,max_slots,status,entry_fee)
 values (auth.uid(),'Paid Cup','clash_squad','knockout',now()+interval '4 days',now()+interval '3 days',12,'published',100);
select pg_temp.check('primary schedule auto-created', (select count(*)=2 from tournament_schedules where is_primary));
select pg_temp.expect_fail('manager cannot publish official tournament',
  $$insert into tournaments(organizer_id,is_official,name,category,format,match_at,registration_deadline,max_slots,status) values (auth.uid(),true,'Fake Official','custom','league',now()+interval '3 days',now()+interval '2 days',10,'published')$$);

select pg_temp.as_user('00000000-0000-0000-0000-00000000000d');
insert into tournaments(organizer_id,is_official,name,category,format,match_at,registration_deadline,max_slots,status)
 values (auth.uid(),true,'Official Free Cup','battle_royale','grand_final',now()+interval '5 days',now()+interval '4 days',50,'published');
select pg_temp.check('super admin published official tournament', (select count(*)=1 from tournaments where is_official));
select pg_temp.as_user('00000000-0000-0000-0000-00000000000f');
select pg_temp.expect_fail('admin without permission cannot create official tournament',
  $$insert into tournaments(organizer_id,is_official,name,category,format,match_at,registration_deadline,max_slots,status) values (auth.uid(),true,'No Perm','custom','league',now()+interval '3 days',now()+interval '2 days',10,'published')$$);

-- ===== registration =====
select pg_temp.as_user('00000000-0000-0000-0000-00000000000e');
select pg_temp.expect_fail('outsider cannot register someone else''s team',
  $$select register_team_for_tournament((select id from tournaments where name='Dhaka Cup'), (select id from teams), array[auth.uid()])$$);

select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select pg_temp.expect_fail('cannot register a player outside the team',
  $$select register_team_for_tournament((select id from tournaments where name='Dhaka Cup'), (select id from teams), array['00000000-0000-0000-0000-00000000000e'::uuid])$$);
select pg_temp.expect_fail('cannot register 6 main players',
  $$select register_team_for_tournament((select id from tournaments where name='Dhaka Cup'), (select id from teams), array[gen_random_uuid(),gen_random_uuid(),gen_random_uuid(),gen_random_uuid(),gen_random_uuid(),gen_random_uuid()])$$);
select register_team_for_tournament((select id from tournaments where name='Dhaka Cup'), (select id from teams),
  array['00000000-0000-0000-0000-00000000000b'::uuid]);   -- incomplete lineup (1 main) is allowed
select pg_temp.check('free registration auto-confirmed', (select status='confirmed' from tournament_registrations limit 1));
select pg_temp.expect_fail('duplicate registration blocked',
  $$select register_team_for_tournament((select id from tournaments where name='Dhaka Cup'), (select id from teams), array['00000000-0000-0000-0000-00000000000b'::uuid])$$);
select pg_temp.check('manager + 1 player are participants', (select count(*)=2 from tournament_participants));

-- ===== automatic schedule =====
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select pg_temp.check('player sees match in My Schedule automatically', (select count(*)=1 from user_schedule_entries));
select pg_temp.check('player got registration notification', (select count(*)=1 from notifications where type='tournament_registration'));
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select pg_temp.check('non-selected teammate has no schedule entry', (select count(*)=0 from user_schedule_entries));

-- optional substitute: manager adds player c as substitute, c then gets schedule
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select update_lineup((select id from tournament_registrations limit 1), array['00000000-0000-0000-0000-00000000000b'::uuid], '00000000-0000-0000-0000-00000000000c'::uuid);
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select pg_temp.check('optional substitute receives schedule entry', (select count(*)=1 from user_schedule_entries where participant_role='substitute'));
-- replace main player b with c: b loses entry
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select update_lineup((select id from tournament_registrations limit 1), array['00000000-0000-0000-0000-00000000000c'::uuid], null);
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select pg_temp.check('replaced player loses schedule entry', (select count(*)=0 from user_schedule_entries));
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select update_lineup((select id from tournament_registrations limit 1), array['00000000-0000-0000-0000-00000000000b'::uuid,'00000000-0000-0000-0000-00000000000c'::uuid], null);

-- ===== schedule change =====
update tournaments set match_at = match_at + interval '1 day' where name='Dhaka Cup';
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select pg_temp.check('schedule entry updated on date change', (select count(*)=1 from user_schedule_entries where starts_at > now()+interval '3 days 23 hours'));
select pg_temp.check('date-change notification sent', (select count(*)=1 from notifications where type='match_date_changed'));
select pg_temp.check('schedule change history recorded', (select count(*)=1 from schedule_change_history));

-- ===== room credentials =====
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
insert into tournament_room_credentials(tournament_id, room_id, room_password, instructions, discord_link)
 select id,'ROOM123','pw999','Be on time','https://discord.gg/x' from tournaments where name='Dhaka Cup';
select pg_temp.as_user('00000000-0000-0000-0000-00000000000e');
select pg_temp.check('unrelated user cannot read credentials', (select count(*)=0 from tournament_room_credentials));
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select pg_temp.check('registered participant can read credentials', (select count(*)=1 from tournament_room_credentials));
select pg_temp.check('room credential notification delivered once', (select count(*)=1 from notifications where type='room_credentials'));
select pg_temp.expect_zero_rows('participant cannot edit credentials',
  $$update tournament_room_credentials set room_password='hacked'$$);
select pg_temp.check('participant update affected 0 rows', (select room_password='pw999' from tournament_room_credentials));

-- ===== paid registration is not auto-confirmed =====
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select register_team_for_tournament((select id from tournaments where name='Paid Cup'), (select id from teams), array['00000000-0000-0000-0000-00000000000b'::uuid]);
select pg_temp.check('paid registration stays payment_pending', (select r.status='payment_pending' from tournament_registrations r join tournaments t on t.id=r.tournament_id where t.name='Paid Cup'));
select pg_temp.check('paid registration creates no participants', (select count(*)=0 from tournament_participants p join tournaments t on t.id=p.tournament_id where t.name='Paid Cup'));
select pg_temp.expect_fail('manager cannot self-confirm paid registration',
  $$select confirm_registration((select r.id from tournament_registrations r join tournaments t on t.id=r.tournament_id where t.name='Paid Cup'))$$);
select pg_temp.expect_zero_rows('client cannot write registrations directly',
  $$update tournament_registrations set status='confirmed'$$);

-- ===== chat =====
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select get_or_create_private_conversation('00000000-0000-0000-0000-00000000000a');
insert into private_messages(conversation_id, sender_id, body) select id, auth.uid(), 'hello manager' from private_conversations;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000e');
select pg_temp.check('outsider cannot read private messages', (select count(*)=0 from private_messages));
select pg_temp.expect_fail('outsider cannot open private chat with a player',
  $$select get_or_create_private_conversation('00000000-0000-0000-0000-00000000000b')$$);
reset role;
select set_config('t.pconv', (select id::text from private_conversations limit 1), false);
select set_config('t.tconv', (select c.id::text from tournament_conversations c join tournaments t on t.id=c.tournament_id where t.name='Dhaka Cup'), false);
set role authenticated;
select pg_temp.expect_fail('outsider cannot post into private chat (known conversation id)',
  $$insert into private_messages(conversation_id,sender_id,body) values (current_setting('t.pconv')::uuid, auth.uid(), 'spam')$$);
select pg_temp.as_user('00000000-0000-0000-0000-00000000000f');
select pg_temp.check('admin cannot read private messages', (select count(*)=0 from private_messages));
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select pg_temp.check('manager sees unread count 1', unread_count('private', (select id from private_conversations))=1);
select mark_chat_read('private', (select id from private_conversations));
select pg_temp.check('unread cleared after read', unread_count('private', (select id from private_conversations))=0);
select pg_temp.check('manager notified of new message', (select count(*)=1 from notifications where type='new_message'));
-- team group chat
insert into team_messages(conversation_id, sender_id, body) select id, auth.uid(), 'team meeting at 8' from team_conversations;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select pg_temp.check('team member reads team chat', (select count(*)=1 from team_messages));
select pg_temp.as_user('00000000-0000-0000-0000-00000000000e');
select pg_temp.check('outsider cannot read team chat', (select count(*)=0 from team_messages));
-- tournament chat
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
insert into tournament_messages(conversation_id, sender_id, body)
 select c.id, auth.uid(), 'gl hf' from tournament_conversations c join tournaments t on t.id=c.tournament_id where t.name='Dhaka Cup';
select pg_temp.as_user('00000000-0000-0000-0000-00000000000e');
select pg_temp.expect_fail('non-participant cannot post in tournament chat (known conversation id)',
  $$insert into tournament_messages(conversation_id,sender_id,body) values (current_setting('t.tconv')::uuid, auth.uid(), 'x')$$);

-- ===== rewards =====
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select pg_temp.check('daily reward claim works', (claim_daily_reward()->>'day')::int = 1);
select pg_temp.expect_fail('duplicate daily claim blocked', $$select claim_daily_reward()$$);
select pg_temp.check('wallet credited by backend', (select coins=10 and points=5 from user_wallets));
select pg_temp.expect_fail('client cannot edit wallet', $$update user_wallets set coins = 999999$$);
select pg_temp.expect_fail('client cannot insert reward claim', $$insert into reward_claims(user_id,claim_date,day_number,streak,coins,points) values (auth.uid(), current_date+1, 1,1,1000,1000)$$);
select pg_temp.expect_fail('client cannot call grant_ad_reward', $$select grant_ad_reward(auth.uid(), gen_random_uuid(), 'x')$$);
select pg_temp.expect_fail('client cannot call notify', $$select notify(auth.uid(),'x','t','b')$$);
select pg_temp.check('leaderboard visible to players', (select count(*)=1 from leaderboard));

-- ===== ads =====
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select pg_temp.expect_fail('non-admin cannot create ads', $$insert into advertisements(name,ad_type,screen_key,admob_unit_id) values ('x','banner','home','ca-app-pub-1')$$);
select pg_temp.as_user('00000000-0000-0000-0000-00000000000d');
insert into advertisements(name,ad_type,screen_key,admob_unit_id) values ('Home banner','banner','home','ca-app-pub-1');
select pg_temp.expect_fail('ads blocked in private chat (db constraint)', $$insert into advertisements(name,ad_type,screen_key,admob_unit_id) values ('bad','banner','private_chat','ca-app-pub-2')$$);
select pg_temp.expect_fail('ads blocked on room credential screen', $$insert into advertisements(name,ad_type,screen_key,admob_unit_id) values ('bad','banner','room_credentials','ca-app-pub-3')$$);

-- ===== admin / permissions / audit =====
select pg_temp.as_user('00000000-0000-0000-0000-00000000000d');
select pg_temp.expect_fail('super admin cannot self-assign permissions',
  $$insert into admin_permissions(user_id, permission) values (auth.uid(), 'manage_ads')$$);
insert into admin_permissions(user_id, permission) values ('00000000-0000-0000-0000-00000000000f','manage_reports');
select pg_temp.as_user('00000000-0000-0000-0000-00000000000f');
select pg_temp.check('plain admin cannot read audit logs', (select count(*)=0 from audit_logs));
select pg_temp.expect_fail('plain admin cannot grant itself permissions',
  $$insert into admin_permissions(user_id, permission) values (auth.uid(), 'view_audit_logs')$$);
select pg_temp.as_user('00000000-0000-0000-0000-00000000000d');
select pg_temp.check('super admin reads audit logs', (select count(*)>0 from audit_logs));
select pg_temp.expect_fail('audit logs cannot be modified', $$delete from audit_logs$$);
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select pg_temp.check('non-admin cannot read audit logs', (select count(*)=0 from audit_logs));

-- ===== reports & moderation =====
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select report_message('private', (select id from private_messages limit 1), 'abusive language');
select pg_temp.as_user('00000000-0000-0000-0000-00000000000f');
select pg_temp.check('admin with manage_reports sees report snapshot', (select snapshot->>'body'='hello manager' from reports limit 1));
insert into moderation_actions(admin_id, target_user_id, action_type, reason)
  values (auth.uid(), '00000000-0000-0000-0000-00000000000b', 'suspend', 'test');
select pg_temp.check('suspend action applied to profile', (select is_suspended from profiles where id='00000000-0000-0000-0000-00000000000b'));
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select pg_temp.expect_fail('suspended user cannot send messages',
  $$insert into private_messages(conversation_id,sender_id,body) values (current_setting('t.pconv')::uuid, auth.uid(), 'still here')$$);
select pg_temp.expect_fail('suspended user cannot claim rewards', $$select claim_daily_reward()$$);
update profiles set is_suspended = false, bio = 'unsuspend me' where id = auth.uid();
select pg_temp.check('user cannot unsuspend self', (select is_suspended from profiles where id = auth.uid()));
select pg_temp.as_user('00000000-0000-0000-0000-00000000000e');
select pg_temp.check('non-admin sees no reports', (select count(*)=0 from reports));

-- ===== profile privacy =====
select pg_temp.check('outsider cannot read teammate contact links', (select count(*)=0 from profile_contacts where user_id <> auth.uid()));

-- ===== storage =====
select pg_temp.as_user('00000000-0000-0000-0000-00000000000e');
insert into storage.objects(bucket_id, name) values ('avatars', '00000000-0000-0000-0000-00000000000e/me.png');
select pg_temp.expect_fail('cannot upload avatar into another user folder',
  $$insert into storage.objects(bucket_id,name) values ('avatars','00000000-0000-0000-0000-00000000000b/hack.png')$$);
select pg_temp.expect_fail('non-manager cannot upload team logo',
  $$insert into storage.objects(bucket_id,name) values ('team-logos',(select id::text from public.teams)||'/logo.png')$$);
select pg_temp.expect_fail('outsider cannot upload to private chat bucket',
  $$insert into storage.objects(bucket_id,name) values ('chat-images','team/'||(select id::text from public.team_conversations)||'/x.png')$$);
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
insert into storage.objects(bucket_id, name) values ('team-logos', (select id::text from public.teams)||'/logo.png');
insert into storage.objects(bucket_id, name) values ('chat-images', 'team/'||(select id::text from public.team_conversations)||'/x.png');
select pg_temp.as_user('00000000-0000-0000-0000-00000000000e');
select pg_temp.check('outsider cannot read private chat image', (select count(*)=0 from storage.objects where bucket_id='chat-images'));
reset role;
