-- Psalm songs: approval and publishing are two steps, and the music is written
-- in western notation only (docs/feature_psalm_songs.md §2, §4).
--
-- In the final review a moderator first approves the song as it stands (its
-- lyrics and music versions), then publishes it. Any change to the lyrics or the
-- music, or a move to another stage, clears the approval, so what is published is
-- what was approved. Sargam is no longer accepted: no song was set in it.

alter table public.psalm_songs
  add column approved_by uuid references auth.users(id) on delete set null,
  add column approved_at timestamptz;

create or replace function public.psalm_song_clear_approval()
returns trigger
language plpgsql
as $$
begin
  if new.lyrics_version is distinct from old.lyrics_version
     or new.music_version is distinct from old.music_version
     or (new.stage is distinct from old.stage and new.stage <> 'published') then
    new.approved_by := null;
    new.approved_at := null;
  end if;
  return new;
end;
$$;
create trigger psalm_songs_clear_approval before update on public.psalm_songs
  for each row execute function public.psalm_song_clear_approval();

-- A moderator approves a song in review: it has lyrics and music and every
-- thread is resolved. The song stays in review until it is published.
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
    raise exception 'only a moderator approves a song' using errcode = '42501';
  end if;
  perform public.psalm_song_check_text(p_note, 1000, 'the note');
  select * into s from public.psalm_songs where id = p_song for update;
  if not found then raise exception 'unknown song' using errcode = '22023'; end if;
  if s.stage <> 'review' then
    raise exception 'only a song in review is approved' using errcode = '22023';
  end if;
  if s.approved_at is not null then
    raise exception 'the song is already approved' using errcode = '22023';
  end if;
  if s.lyrics_version is null or s.music_version is null then
    raise exception 'the song needs lyrics and music' using errcode = '22023';
  end if;
  if exists (select 1 from public.psalm_song_comments
              where song_id = p_song and parent_id is null and not resolved and not deleted) then
    raise exception 'resolve the open comments first' using errcode = '22023';
  end if;
  update public.psalm_songs set approved_by = auth.uid(), approved_at = now(), updated_at = now() where id = p_song;
  perform public.psalm_song_log(p_song, 'approve', s.stage, s.stage, p_note);
  return 'approved';
end;
$$;
revoke execute on function public.psalm_song_approve(uuid, text) from public, anon;
grant execute on function public.psalm_song_approve(uuid, text) to authenticated;

-- A moderator publishes an approved song to "Sing this psalm".
create or replace function public.psalm_song_publish(p_song uuid, p_note text default null)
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
  if s.approved_at is null then
    raise exception 'approve the song first' using errcode = '22023';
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
revoke execute on function public.psalm_song_publish(uuid, text) from public, anon;
grant execute on function public.psalm_song_publish(uuid, text) to authenticated;

-- Western notation only: a key, a time signature and ABC note lines.
create or replace function public.psalm_song_check_music(p_body jsonb)
returns void
language plpgsql
immutable
as $$
declare
  v_l jsonb;
  v_k text;
begin
  if jsonb_typeof(p_body) <> 'object' then
    raise exception 'music must be an object' using errcode = '22023';
  end if;
  if octet_length(p_body::text) > 60000 then
    raise exception 'the music is too long' using errcode = '22023';
  end if;
  if coalesce(p_body->>'notation', '') <> 'western' then
    raise exception 'write the music in western notation' using errcode = '22023';
  end if;
  if coalesce(p_body->>'key', '') !~ '^[A-G][#b]?m?$' then
    raise exception 'the key must be like G, Bb or F#m' using errcode = '22023';
  end if;
  if coalesce(p_body->>'meter', '') !~ '^(C|C\||[1-9][0-9]?/(2|4|8|16))$' then
    raise exception 'the time signature must be like 4/4, 3/4 or 6/8' using errcode = '22023';
  end if;
  perform public.psalm_song_check_text(p_body->>'notes', 4000, 'the notes');
  if p_body ? 'tempo' and (jsonb_typeof(p_body->'tempo') <> 'number' or (p_body->>'tempo')::numeric not between 20 and 300) then
    raise exception 'the tempo must be between 20 and 300' using errcode = '22023';
  end if;
  foreach v_k in array array['pallavi', 'anupallavi', 'stanza'] loop
    if p_body ? v_k then
      if jsonb_typeof(p_body->v_k) <> 'array' or jsonb_array_length(p_body->v_k) > 40 then
        raise exception 'the % melody must be at most 40 lines', v_k using errcode = '22023';
      end if;
      for v_l in select * from jsonb_array_elements(p_body->v_k) loop
        if jsonb_typeof(v_l) <> 'string' then
          raise exception 'a melody line must be text' using errcode = '22023';
        end if;
        perform public.psalm_song_check_text(v_l #>> '{}', 600, 'a melody line');
        -- ABC header and directive lines would change the whole tune.
        -- ("G:|" is a note and a repeat bar, not a header.)
        if (v_l #>> '{}') ~ '(^|\n)\s*([A-Za-z]:(?!\|)|%%)' then
          raise exception 'write notes only, not ABC header lines' using errcode = '22023';
        end if;
      end loop;
    end if;
  end loop;
  if jsonb_array_length(coalesce(p_body->'stanza', '[]'::jsonb)) = 0 then
    raise exception 'write the stanza melody' using errcode = '22023';
  end if;
end;
$$;

-- The song's detail, now with who approved it.
create or replace function public.psalm_song_get(p_song uuid)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select jsonb_build_object(
    'song', jsonb_build_object(
      'id', s.id, 'psalm', s.psalm, 'title', s.title, 'stage', s.stage,
      'poet', s.poet, 'poet_name', public.psalm_song_name(s.poet),
      'composer', s.composer, 'composer_name', public.psalm_song_name(s.composer),
      'lyrics_version', s.lyrics_version, 'music_version', s.music_version,
      'approved_by_name', public.psalm_song_name(s.approved_by), 'approved_at', s.approved_at,
      'published_at', s.published_at, 'created_at', s.created_at, 'updated_at', s.updated_at),
    'versions', coalesce((select jsonb_agg(jsonb_build_object(
        'kind', v.kind, 'n', v.n, 'body', v.body, 'note', v.note,
        'author_name', public.psalm_song_name(v.author), 'created_at', v.created_at) order by v.kind, v.n)
      from public.psalm_song_versions v where v.song_id = s.id), '[]'::jsonb),
    'comments', coalesce((select jsonb_agg(jsonb_build_object(
        'id', c.id, 'parent_id', c.parent_id, 'anchor', c.anchor, 'stage', c.stage,
        'lyrics_version', c.lyrics_version, 'music_version', c.music_version,
        'author', c.author, 'author_name', public.psalm_song_name(c.author),
        'body', c.body, 'resolved', c.resolved, 'resolved_by_name', public.psalm_song_name(c.resolved_by),
        'deleted', c.deleted, 'created_at', c.created_at, 'edited_at', c.edited_at) order by c.created_at)
      from public.psalm_song_comments c where c.song_id = s.id), '[]'::jsonb),
    'events', coalesce((select jsonb_agg(jsonb_build_object(
        'action', e.action, 'from_stage', e.from_stage, 'to_stage', e.to_stage, 'note', e.note,
        'actor_name', public.psalm_song_name(e.actor), 'at', e.at) order by e.at)
      from public.psalm_song_events e where e.song_id = s.id), '[]'::jsonb),
    'me', jsonb_build_object('id', auth.uid(), 'roles', to_jsonb(public.my_song_roles()))
  )
  from public.psalm_songs s
  where s.id = p_song and auth.uid() is not null;
$$;
revoke execute on function public.psalm_song_get(uuid) from public, anon;
grant execute on function public.psalm_song_get(uuid) to authenticated;
