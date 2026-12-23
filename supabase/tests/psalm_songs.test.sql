-- Tamil psalm songs workshop (docs/feature_psalm_songs.md): roles, the stage
-- machine, versions, comment threads and what anonymous readers can see.
begin;
create extension if not exists pgtap with schema extensions;
select plan(44);

insert into auth.users (id, instance_id, aud, role, email, raw_user_meta_data, created_at, updated_at)
values
  ('00000000-0000-0000-0000-0000000005a1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 's-poet@test.local',     '{"name":"S Poet"}',     now(), now()),
  ('00000000-0000-0000-0000-0000000005a2', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 's-composer@test.local', '{"name":"S Composer"}', now(), now()),
  ('00000000-0000-0000-0000-0000000005a3', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 's-reviewer@test.local', '{"name":"S Reviewer"}', now(), now()),
  ('00000000-0000-0000-0000-0000000005a4', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 's-reader@test.local',   '{"name":"S Reader"}',   now(), now()),
  ('00000000-0000-0000-0000-0000000005a5', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 's-mod@test.local',      '{"name":"S Mod"}',      now(), now());
update public.profiles set role = 'moderator' where user_id = '00000000-0000-0000-0000-0000000005a5';

create or replace function pg_temp.login(p_user uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', p_user::text, true);
  perform set_config('role', 'authenticated', true);
end $$;
create or replace function pg_temp.anon() returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('role', 'anon', true);
end $$;
create or replace function pg_temp.logout() returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('role', 'postgres', true);
end $$;

-- ---- roles ----
select pg_temp.login('00000000-0000-0000-0000-0000000005a4');
select throws_ok($$ select public.grant_song_role_by_email('s-poet@test.local', 'poet') $$, '42501', null, 'a reader cannot grant song roles');
select throws_ok($$ select public.psalm_song_start(23, 'கர்த்தர் என் மேய்ப்பர்') $$, '42501', null, 'a reader cannot start a song');
select pg_temp.logout();

select pg_temp.login('00000000-0000-0000-0000-0000000005a5');
select lives_ok($$ select public.grant_song_role_by_email('s-poet@test.local', 'poet') $$, 'a moderator makes a poet');
select lives_ok($$ select public.grant_song_role_by_email('S-Composer@test.local', 'composer') $$, 'email is matched without case');
select lives_ok($$ select public.grant_song_role_by_email('s-reviewer@test.local', 'reviewer') $$, 'a moderator makes a reviewer');
select lives_ok($$ select public.grant_song_role_by_email('s-poet@test.local', 'reviewer') $$, 'a poet can also be a reviewer');
select throws_ok($$ select public.grant_song_role_by_email('s-poet@test.local', 'moderator') $$, '22023', null, 'only song roles can be granted');
select is((select count(*)::int from public.list_song_roles()), 3, 'the role list has three people');
select pg_temp.logout();

-- ---- lyrics ----
select pg_temp.login('00000000-0000-0000-0000-0000000005a1');
select is(public.my_song_roles(), array['poet', 'reviewer'], 'my_song_roles lists the poet''s roles');
select public.psalm_song_start(23, 'கர்த்தர் என் மேய்ப்பர்');
select pg_temp.logout();
create temp table t_song as select id from public.psalm_songs where psalm = 23 and title = 'கர்த்தர் என் மேய்ப்பர்';
grant select on t_song to authenticated, anon;
select pg_temp.login('00000000-0000-0000-0000-0000000005a1');
select throws_ok($$ select public.psalm_song_save_lyrics((select id from t_song), '{"stanzas":["The Lord is my shepherd"]}') $$, '22023', null, 'lyrics must be Tamil');
select throws_ok($$ select public.psalm_song_save_lyrics((select id from t_song), '{"stanzas":[]}') $$, '22023', null, 'lyrics need a stanza');
select throws_ok($$ select public.psalm_song_save_lyrics((select id from t_song), '{"stanzas":["<b>கர்த்தர்</b>"]}') $$, '22023', null, 'lyrics must not contain HTML');
select is(public.psalm_song_save_lyrics((select id from t_song),
  '{"pallavi":"கர்த்தர் என் மேய்ப்பர்\nகுறைவில்லை எனக்கு","stanzas":["புல்லுள்ள இடங்களில்\nமேய்க்கிறார் என்னை"]}', 'first draft'), 1, 'the first lyrics are version 1');
select is(public.psalm_song_save_lyrics((select id from t_song),
  '{"pallavi":"கர்த்தர் என் மேய்ப்பர்\nகுறைவு இல்லை","stanzas":["புல்லுள்ள இடங்களில்\nமேய்க்கிறார் என்னை","அமர்ந்த தண்ணீர்களண்டை\nநடத்துகிறார்"]}'), 2, 'a second save is version 2');
select throws_ok($$ select public.psalm_song_submit((select id from t_song)) $$, '22023', 'the song has no music yet', 'no review before there is music');
select pg_temp.logout();

-- ---- music, alongside the lyrics in the draft ----
select pg_temp.login('00000000-0000-0000-0000-0000000005a4');
select throws_ok($$ select public.psalm_song_save_music((select id from t_song), '{"notation":"western","key":"G","meter":"4/4","stanza":["G A B"]}') $$, '42501', null, 'a reader cannot write music');
select pg_temp.logout();

select pg_temp.login('00000000-0000-0000-0000-0000000005a2');
select throws_ok($$ select public.psalm_song_save_music((select id from t_song), '{"notation":"western","key":"","meter":"4/4","stanza":["G"]}') $$, '22023', null, 'music needs a key');
select is(public.psalm_song_save_music((select id from t_song),
  '{"notation":"western","key":"G","meter":"4/4","tempo":72,"pallavi":["G2 A B | c4"],"stanza":["B c d2 | c B A2"]}'), 1, 'the composer sets music in the draft');
select pg_temp.logout();

-- ---- comments ----
select pg_temp.login('00000000-0000-0000-0000-0000000005a4');
select lives_ok($$ select public.psalm_song_comment((select id from t_song), 'stanza:1', 'இரண்டாம் வரியில் ஒரு அசை கூடுதல்') $$, 'any signed-in user comments on a stanza');
select throws_ok($$ select public.psalm_song_comment((select id from t_song), 'verse:1', 'x') $$, '22023', null, 'an unknown anchor is refused');
select throws_ok($$ select public.psalm_song_submit((select id from t_song)) $$, '42501', null, 'a reader cannot send a song to review');
select pg_temp.logout();

-- The tables are closed to signed-in users (everything goes through the
-- functions), so the thread's id is read here, outside any login.
create temp table t_thread as select id from public.psalm_song_comments where anchor = 'stanza:1' and parent_id is null;
grant select on t_thread to authenticated;

select pg_temp.login('00000000-0000-0000-0000-0000000005a1');
select throws_ok($$ select public.psalm_song_submit((select id from t_song)) $$, '22023', 'resolve the open comments first', 'an open thread blocks the review');
select pg_temp.logout();

select pg_temp.login('00000000-0000-0000-0000-0000000005a3');
select lives_ok($$ select public.psalm_song_comment((select id from t_song), null, 'சரி, திருத்தலாம்', (select id from t_thread)) $$, 'a reviewer replies');
select pg_temp.logout();
select is((select anchor from public.psalm_song_comments where parent_id is not null), 'stanza:1', 'a reply takes its thread''s anchor');

select pg_temp.login('00000000-0000-0000-0000-0000000005a3');
select throws_ok($$ select count(*) from public.psalm_song_comments $$, '42501', null, 'signed-in users cannot read the comments table directly');
select lives_ok($$ select public.psalm_song_resolve((select id from t_thread), true) $$, 'a reviewer resolves the thread');
select pg_temp.logout();

-- ---- the final review ----
select pg_temp.login('00000000-0000-0000-0000-0000000005a2');
select is(public.psalm_song_submit((select id from t_song), 'ready'), 'review', 'the composer sends the song to review');
select throws_ok($$ select public.psalm_song_submit((select id from t_song)) $$, '22023', null, 'a song in review is not sent again');
select pg_temp.logout();

select pg_temp.login('00000000-0000-0000-0000-0000000005a1');
select is(public.psalm_song_save_lyrics((select id from t_song),
  '{"pallavi":"கர்த்தர் என் மேய்ப்பர்\nகுறைவு இல்லை","stanzas":["புல்லுள்ள இடங்களில்\nமேய்க்கிறார்","அமர்ந்த தண்ணீர்களண்டை\nநடத்துகிறார்"]}', 'a small fix'), 3, 'the poet still fixes the lyrics in review');
select pg_temp.logout();

select pg_temp.login('00000000-0000-0000-0000-0000000005a3');
select throws_ok($$ select public.psalm_song_approve((select id from t_song)) $$, '42501', null, 'a reviewer cannot approve');
select throws_ok($$ select public.psalm_song_send_back((select id from t_song), 'draft', '') $$, '22023', null, 'sending back needs a reason');
select lives_ok($$ select public.psalm_song_send_back((select id from t_song), 'draft', 'மூன்றாம் சரணம் வேண்டும்') $$, 'a reviewer sends the song back to the draft');
select pg_temp.logout();

select pg_temp.login('00000000-0000-0000-0000-0000000005a1');
select is(public.psalm_song_submit((select id from t_song)), 'review', 'the poet sends it to review again');
select pg_temp.logout();

-- ---- publishing ----
select pg_temp.anon();
select is(jsonb_array_length(public.published_psalm_songs(23)), 0, 'nothing is public before publishing');
select pg_temp.logout();

select pg_temp.login('00000000-0000-0000-0000-0000000005a5');
select throws_ok($$ select public.psalm_song_publish((select id from t_song)) $$, '22023', 'approve the song first', 'a song is approved before it is published');
select is(public.psalm_song_approve((select id from t_song), 'looks right'), 'approved', 'a moderator approves');
select pg_temp.logout();

select pg_temp.login('00000000-0000-0000-0000-0000000005a1');
select is(public.psalm_song_save_lyrics((select id from t_song),
  '{"pallavi":"கர்த்தர் என் மேய்ப்பர்\nகுறைவு இல்லை","stanzas":["புல்லுள்ள இடங்களில்\nமேய்க்கிறார்","அமர்ந்த தண்ணீர்களண்டை\nநடத்துகிறார் என்னை"]}', 'one more word'), 4, 'the poet fixes the lyrics after approval');
select is(public.psalm_song_get((select id from t_song))->'song'->>'approved_at', null, 'a change after approval clears it');
select pg_temp.logout();

select pg_temp.login('00000000-0000-0000-0000-0000000005a5');
select lives_ok($$ select public.psalm_song_approve((select id from t_song)) $$, 'the moderator approves the fixed song');
select is(public.psalm_song_publish((select id from t_song)), 'published', 'a moderator publishes the approved song');
select pg_temp.logout();

select pg_temp.login('00000000-0000-0000-0000-0000000005a1');
select throws_ok($$ select public.psalm_song_save_lyrics((select id from t_song), '{"stanzas":["கர்த்தர்"]}') $$, '42501', null, 'a published song is locked');
select pg_temp.logout();

select pg_temp.anon();
select is(public.published_psalm_songs(23)->0->'lyrics'->'stanzas'->>0, E'புல்லுள்ள இடங்களில்\nமேய்க்கிறார்', 'anonymous readers get the latest lyrics');
select throws_ok($$ select public.psalm_song_list() $$, '42501', null, 'anonymous readers cannot list the workshop');
select pg_temp.logout();

select pg_temp.login('00000000-0000-0000-0000-0000000005a3');
select throws_ok($$ select public.psalm_song_send_back((select id from t_song), 'review', 'a wrong note') $$, '42501', null, 'only a moderator unpublishes');
select pg_temp.logout();

select * from finish();
rollback;
