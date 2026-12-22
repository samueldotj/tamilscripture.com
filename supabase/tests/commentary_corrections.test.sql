-- Corrections to the Tamil commentary drafts (docs/feature_commentary.md,
-- "Corrections"): the commentary target is accepted for verse, range and
-- introduction units, bounded and Tamil-only, and flows through suggestion
-- and acceptance like dictionary paragraphs. Earlier kinds still pass.
begin;
create extension if not exists pgtap with schema extensions;
select plan(12);

insert into auth.users (id, instance_id, aud, role, email, raw_user_meta_data, created_at, updated_at)
values
  ('00000000-0000-0000-0000-0000000000d1', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'c-reader@test.local',   '{"name":"C Reader"}',   now(), now()),
  ('00000000-0000-0000-0000-0000000000d2', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'c-reviewer@test.local', '{"name":"C Reviewer"}', now(), now());
update public.profiles set role = 'reviewer' where user_id = '00000000-0000-0000-0000-0000000000d2';

create or replace function pg_temp.login(p_user uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', p_user::text, true);
  perform set_config('role', 'authenticated', true);
end $$;
create or replace function pg_temp.logout() returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('role', 'postgres', true);
end $$;

select lives_ok($$ select public.check_correction('commentary:calvin/JHN.3.16#p2-d3832fbe', 'இந்த வரிசைமுறை') $$, 'a paragraph of a verse''s comment is valid');
select lives_ok($$ select public.check_correction('commentary:calvin/JHN.3.14-15#p1-0a1b2c3d', 'மோசே') $$, 'a verse range is valid');
select lives_ok($$ select public.check_correction('commentary:henry/JHN.3#p4-0a1b2c3d', 'முன்னுரை') $$, 'a chapter introduction is valid');
select lives_ok($$ select public.check_correction('commentary:spurgeon/PSA#p1-0a1b2c3d', 'முன்னுரை') $$, 'a book introduction is valid');
select throws_ok($$ select public.check_correction('commentary:calvin/john.3.16#p2-d3832fbe', 'இந்த') $$, '22023', null, 'a lower-case book is refused');
select throws_ok($$ select public.check_correction('commentary:calvin/JHN.3.16', 'இந்த') $$, '22023', null, 'a unit without a paragraph is refused');
select throws_ok($$ select public.check_correction('commentary:calvin/JHN.3.16#p2-d3832fbe', 'This order') $$, '22023', null, 'a correction must be Tamil');
select throws_ok($$ select public.check_correction('commentary:calvin/JHN.3.16#p2-d3832fbe', repeat('அ', 4001)) $$, '22023', null, 'a paragraph is at most 4000 characters');
select lives_ok($$ select public.check_correction('article:eastons/damascus#p1-ee1db5fc', 'தமஸ்கு') $$, 'dictionary paragraphs still pass');
select lives_ok($$ select public.check_correction('gloss:G0026', 'அன்பு') $$, 'glosses still pass');

select pg_temp.login('00000000-0000-0000-0000-0000000000d1');
select lives_ok($$ select public.suggest_correction('commentary:calvin/JHN.3.16#p2-d3832fbe', 'இந்த வரிசைமுறையை', 'இந்த ஒழுங்கை', 'wrong-word') $$, 'a reader suggests a commentary correction');
select pg_temp.logout();

select pg_temp.login('00000000-0000-0000-0000-0000000000d2');
select public.accept_suggestion((select id from public.entity_suggestions where target = 'commentary:calvin/JHN.3.16#p2-d3832fbe'), 'இந்த ஒழுங்கை');
select pg_temp.logout();
select is((select text from public.entity_accepted where target = 'commentary:calvin/JHN.3.16#p2-d3832fbe'), 'இந்த ஒழுங்கை', 'the accepted correction is ready for export');

select * from finish();
rollback;
