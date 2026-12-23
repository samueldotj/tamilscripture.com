-- Psalm songs with an anupallavi (docs/feature_psalm_songs.md §4): optional text in
-- the lyrics and optional melody lines in the music, checked like the pallavi's,
-- and a place for comments.
begin;
create extension if not exists pgtap with schema extensions;
select plan(9);

select lives_ok($$ select public.psalm_song_check_lyrics('{"pallavi":"கர்த்தரே","anupallavi":"நித்தமும் நீர்","stanzas":["ஆத்துமா"]}') $$, 'lyrics with an anupallavi are valid');
select lives_ok($$ select public.psalm_song_check_lyrics('{"pallavi":null,"anupallavi":null,"stanzas":["ஆத்துமா"]}') $$, 'the anupallavi can be null');
select lives_ok($$ select public.psalm_song_check_lyrics('{"pallavi":"கர்த்தரே","stanzas":["ஆத்துமா"]}') $$, 'lyrics saved before the anupallavi stay valid');
select throws_ok($$ select public.psalm_song_check_lyrics('{"anupallavi":["நித்தமும்"],"stanzas":["ஆத்துமா"]}') $$, '22023', null, 'the anupallavi must be text');
select throws_ok($$ select public.psalm_song_check_lyrics('{"anupallavi":"<b>நித்தமும்</b>","stanzas":["ஆத்துமா"]}') $$, '22023', null, 'HTML in the anupallavi is refused');
select lives_ok($$ select public.psalm_song_check_music('{"notation":"western","key":"G","meter":"4/4","anupallavi":["d2 c B"],"stanza":["G A B"]}') $$, 'music with an anupallavi melody is valid');
select throws_ok($$ select public.psalm_song_check_music('{"notation":"western","key":"G","meter":"4/4","anupallavi":"d2 c B","stanza":["G A B"]}') $$, '22023', null, 'the anupallavi melody must be lines');
select throws_ok($$ select public.psalm_song_check_music('{"notation":"western","key":"G","meter":"4/4","anupallavi":["K:D"],"stanza":["C"]}') $$, '22023', null, 'an ABC header in the anupallavi is refused');
select matches(
  (select pg_get_constraintdef(oid) from pg_constraint where conname = 'psalm_song_comments_anchor_check'),
  'anupallavi', 'a comment can hang on the anupallavi');

select * from finish();
rollback;
