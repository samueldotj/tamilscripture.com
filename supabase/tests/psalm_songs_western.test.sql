-- Psalm songs in western notation (docs/feature_psalm_songs.md §4): a music body
-- names its notation; western needs a key and a time signature and note lines
-- without ABC headers. Since 23 Dec 2026 western is the only notation: sargam,
-- or a body without a notation, is refused.
begin;
create extension if not exists pgtap with schema extensions;
select plan(11);

select lives_ok($$ select public.psalm_song_check_music('{"notation":"western","raga":"","tala":"","key":"G","meter":"4/4","tempo":84,"stanza":["G2 A B | c2 B A | G4 |]"]}') $$, 'a western body with key and metre is valid');
select lives_ok($$ select public.psalm_song_check_music('{"notation":"western","raga":"","tala":"","key":"F#m","meter":"6/8","stanza":["c3 B3 | A6 |]"]}') $$, 'a minor key and 6/8 are valid');
select lives_ok($$ select public.psalm_song_check_music('{"notation":"western","raga":"","tala":"","key":"Bb","meter":"C","stanza":["G:| B"]}') $$, 'a note before a repeat bar is not a header');
select throws_ok($$ select public.psalm_song_check_music('{"notation":"western","raga":"","tala":"","key":"H","meter":"4/4","stanza":["C"]}') $$, '22023', null, 'an unknown key is refused');
select throws_ok($$ select public.psalm_song_check_music('{"notation":"western","raga":"","tala":"","key":"G","meter":"5/7","stanza":["C"]}') $$, '22023', null, 'an odd time signature is refused');
select throws_ok($$ select public.psalm_song_check_music('{"notation":"western","raga":"","tala":"","key":"G","meter":"4/4","stanza":["K:D"]}') $$, '22023', null, 'an ABC header line is refused');
select throws_ok($$ select public.psalm_song_check_music('{"notation":"western","raga":"","tala":"","key":"G","meter":"4/4","stanza":["%%scale 2"]}') $$, '22023', null, 'an ABC directive is refused');
select throws_ok($$ select public.psalm_song_check_music('{"notation":"western","key":"G","meter":"4/4","stanza":[]}') $$, '22023', null, 'western music still needs a stanza melody');
select throws_ok($$ select public.psalm_song_check_music('{"notation":"staff","raga":"x","tala":"y","stanza":["C"]}') $$, '22023', null, 'an unknown notation is refused');
select throws_ok($$ select public.psalm_song_check_music('{"raga":"மோகனம்","tala":"ஆதி","stanza":["ஸ ரி க"]}') $$, '22023', 'write the music in western notation', 'a body without a notation is refused');
select throws_ok($$ select public.psalm_song_check_music('{"notation":"sargam","raga":"மோகனம்","tala":"ஆதி","stanza":["ஸ"]}') $$, '22023', 'write the music in western notation', 'sargam is no longer accepted');

select * from finish();
rollback;
