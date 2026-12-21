-- Psalm songs in two stages (docs/feature_psalm_songs.md §2). The poet, the
-- composer and the reviewers (who read for theology) work on a song together in
-- one draft: the poet writes the lyrics, the composer sets the music, everyone
-- comments. When it is ready, one of them sends it to the final review. In the
-- review the poet and composer can still make small fixes; reviewers comment
-- or send it back to the draft, and a moderator publishes it.
--
-- Stages: draft -> review -> published. Songs in the old stages move to the
-- draft (lyrics, theology, music) or the review (final). Events keep the stage
-- names they were written with.

alter table public.psalm_songs drop constraint psalm_songs_stage_check;
update public.psalm_songs set stage = 'draft' where stage in ('lyrics', 'theology', 'music');
update public.psalm_songs set stage = 'review' where stage = 'final';
alter table public.psalm_songs alter column stage set default 'draft';
alter table public.psalm_songs add constraint psalm_songs_stage_check check (stage in ('draft', 'review', 'published'));

alter table public.psalm_song_events drop constraint psalm_song_events_action_check;
alter table public.psalm_song_events add constraint psalm_song_events_action_check
  check (action in ('create', 'lyrics', 'music', 'submit', 'approve', 'send_back', 'publish', 'unpublish', 'retitle'));

create or replace function public.psalm_song_stage_no(p_stage text)
returns int
language sql
immutable
as $$
  select case p_stage when 'draft' then 1 when 'review' then 2 when 'published' then 3 end;
$$;

-- The song's poet (or a moderator) changes the lyrics in the draft and, for
-- small fixes, in the review. A published song must be taken down first.
create or replace function public.psalm_song_save_lyrics(p_song uuid, p_body jsonb, p_note text default null)
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  s public.psalm_songs%rowtype;
  v_n int;
begin
  perform public.psalm_song_require_user();
  select * into s from public.psalm_songs where id = p_song for update;
  if not found then raise exception 'unknown song' using errcode = '22023'; end if;
  if s.poet <> auth.uid() and public.my_role() <> 'moderator' then
    raise exception 'only the song''s poet can change the lyrics' using errcode = '42501';
  end if;
  if s.stage not in ('draft', 'review') then
    raise exception 'a published song is changed only after a moderator takes it down' using errcode = '42501';
  end if;
  perform public.psalm_song_check_lyrics(p_body);
  perform public.psalm_song_check_text(p_note, 500, 'the note');
  v_n := coalesce(s.lyrics_version, 0) + 1;
  insert into public.psalm_song_versions (song_id, kind, n, body, note, author)
  values (p_song, 'lyrics', v_n, p_body, nullif(btrim(coalesce(p_note, '')), ''), auth.uid());
  update public.psalm_songs set lyrics_version = v_n, updated_at = now() where id = p_song;
  perform public.psalm_song_log(p_song, 'lyrics', s.stage, s.stage, p_note);
  return v_n;
end;
$$;
revoke execute on function public.psalm_song_save_lyrics(uuid, jsonb, text) from public, anon;
grant execute on function public.psalm_song_save_lyrics(uuid, jsonb, text) to authenticated;

-- A composer sets the music alongside the lyrics, in the draft and (small
-- fixes) in the review. The first composer to save takes the song; after that
-- only they (or a moderator) change it.
create or replace function public.psalm_song_save_music(p_song uuid, p_body jsonb, p_note text default null)
returns int
language plpgsql
security definer
set search_path = public
as $$
declare
  s public.psalm_songs%rowtype;
  v_n int;
begin
  perform public.psalm_song_require_user();
  select * into s from public.psalm_songs where id = p_song for update;
  if not found then raise exception 'unknown song' using errcode = '22023'; end if;
  if not public.has_song_role('composer') then
    raise exception 'only composers can write the music' using errcode = '42501';
  end if;
  if s.composer is not null and s.composer <> auth.uid() and public.my_role() <> 'moderator' then
    raise exception 'another composer is setting this song' using errcode = '42501';
  end if;
  if s.stage not in ('draft', 'review') then
    raise exception 'a published song is changed only after a moderator takes it down' using errcode = '42501';
  end if;
  perform public.psalm_song_check_music(p_body);
  perform public.psalm_song_check_text(p_note, 500, 'the note');
  v_n := coalesce(s.music_version, 0) + 1;
  insert into public.psalm_song_versions (song_id, kind, n, body, note, author)
  values (p_song, 'music', v_n, p_body, nullif(btrim(coalesce(p_note, '')), ''), auth.uid());
  update public.psalm_songs set music_version = v_n, composer = coalesce(composer, auth.uid()), updated_at = now() where id = p_song;
  perform public.psalm_song_log(p_song, 'music', s.stage, s.stage, p_note);
  return v_n;
end;
$$;
revoke execute on function public.psalm_song_save_music(uuid, jsonb, text) from public, anon;
grant execute on function public.psalm_song_save_music(uuid, jsonb, text) to authenticated;

-- Send the draft to the final review: the song's poet or composer, a reviewer
-- or a moderator, once it has lyrics and music and every thread is resolved.
create or replace function public.psalm_song_submit(p_song uuid, p_note text default null)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  s public.psalm_songs%rowtype;
begin
  perform public.psalm_song_require_user();
  perform public.psalm_song_check_text(p_note, 1000, 'the note');
  select * into s from public.psalm_songs where id = p_song for update;
  if not found then raise exception 'unknown song' using errcode = '22023'; end if;
  if not (s.poet = auth.uid() or s.composer = auth.uid() or public.has_song_role('reviewer')) then
    raise exception 'only the song''s poet or composer or a reviewer sends it to review' using errcode = '42501';
  end if;
  if s.stage <> 'draft' then
    raise exception 'the song is not a draft' using errcode = '22023';
  end if;
  if s.lyrics_version is null then
    raise exception 'the song has no lyrics yet' using errcode = '22023';
  end if;
  if s.music_version is null then
    raise exception 'the song has no music yet' using errcode = '22023';
  end if;
  if exists (select 1 from public.psalm_song_comments
              where song_id = p_song and parent_id is null and not resolved and not deleted) then
    raise exception 'resolve the open comments first' using errcode = '22023';
  end if;
  update public.psalm_songs set stage = 'review', updated_at = now() where id = p_song;
  perform public.psalm_song_log(p_song, 'submit', s.stage, 'review', p_note);
  return 'review';
end;
$$;
revoke execute on function public.psalm_song_submit(uuid, text) from public, anon;
grant execute on function public.psalm_song_submit(uuid, text) to authenticated;

-- The final approval: a moderator publishes a song in review once every
-- thread is resolved.
create or replace function public.psalm_song_approve(p_song uuid, p_note text default null)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  s public.psalm_songs%rowtype;
begin
  perform public.psalm_song_require_user();
  if public.my_role() <> 'moderator' then
    raise exception 'only a moderator publishes a song' using errcode = '42501';
  end if;
  perform public.psalm_song_check_text(p_note, 1000, 'the note');
  select * into s from public.psalm_songs where id = p_song for update;
  if not found then raise exception 'unknown song' using errcode = '22023'; end if;
  if s.stage <> 'review' then
    raise exception 'only a song in review is published' using errcode = '22023';
  end if;
  if s.lyrics_version is null or s.music_version is null then
    raise exception 'the song needs lyrics and music' using errcode = '22023';
  end if;
  if exists (select 1 from public.psalm_song_comments
              where song_id = p_song and parent_id is null and not resolved and not deleted) then
    raise exception 'resolve the open comments first' using errcode = '22023';
  end if;
  update public.psalm_songs
     set stage = 'published', updated_at = now(), published_at = now(), published_by = auth.uid()
   where id = p_song;
  perform public.psalm_song_log(p_song, 'publish', s.stage, 'published', p_note);
  insert into public.moderation_log (actor, action, target, detail)
  values (auth.uid(), 'song_publish', 'psalm_song:' || p_song, jsonb_build_object('psalm', s.psalm, 'title', s.title));
  return 'published';
end;
$$;
revoke execute on function public.psalm_song_approve(uuid, text) from public, anon;
grant execute on function public.psalm_song_approve(uuid, text) to authenticated;
