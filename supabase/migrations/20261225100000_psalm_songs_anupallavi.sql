-- Psalm songs: an optional anupallavi (docs/feature_psalm_songs.md §4). It is sung
-- once, after the first pallavi, to its own melody. Lyrics carry it as text and
-- music as melody lines, both under "anupallavi"; bodies without one stay valid.
-- It has a comment thread of its own.

-- Lyrics: { "pallavi": text | null, "anupallavi": text | null, "stanzas": [text, ...] }
create or replace function public.psalm_song_check_lyrics(p_body jsonb)
returns void
language plpgsql
immutable
as $$
declare
  v_s jsonb;
begin
  if jsonb_typeof(p_body) <> 'object' then
    raise exception 'lyrics must be an object' using errcode = '22023';
  end if;
  if p_body ? 'pallavi' and jsonb_typeof(p_body->'pallavi') not in ('string', 'null') then
    raise exception 'the pallavi must be text' using errcode = '22023';
  end if;
  perform public.psalm_song_check_text(p_body->>'pallavi', 2000, 'the pallavi');
  if p_body ? 'anupallavi' and jsonb_typeof(p_body->'anupallavi') not in ('string', 'null') then
    raise exception 'the anupallavi must be text' using errcode = '22023';
  end if;
  perform public.psalm_song_check_text(p_body->>'anupallavi', 2000, 'the anupallavi');
  if jsonb_typeof(p_body->'stanzas') <> 'array' or jsonb_array_length(p_body->'stanzas') not between 1 and 40 then
    raise exception 'write between 1 and 40 stanzas' using errcode = '22023';
  end if;
  for v_s in select * from jsonb_array_elements(p_body->'stanzas') loop
    if jsonb_typeof(v_s) <> 'string' or length(btrim(v_s #>> '{}')) = 0 then
      raise exception 'a stanza is empty' using errcode = '22023';
    end if;
    perform public.psalm_song_check_text(v_s #>> '{}', 2000, 'a stanza');
  end loop;
  if p_body::text !~ '[஀-௿]' then
    raise exception 'the lyrics must be in Tamil' using errcode = '22023';
  end if;
end;
$$;

-- Music: as before (20261222100000_psalm_songs_western.sql), with anupallavi lines.
create or replace function public.psalm_song_check_music(p_body jsonb)
returns void
language plpgsql
immutable
as $$
declare
  v_l jsonb;
  v_k text;
  v_notation text := coalesce(p_body->>'notation', 'sargam');
begin
  if jsonb_typeof(p_body) <> 'object' then
    raise exception 'music must be an object' using errcode = '22023';
  end if;
  if octet_length(p_body::text) > 60000 then
    raise exception 'the music is too long' using errcode = '22023';
  end if;
  if v_notation not in ('sargam', 'western') then
    raise exception 'the notation must be sargam or western' using errcode = '22023';
  end if;
  if v_notation = 'sargam' then
    if length(btrim(coalesce(p_body->>'raga', ''))) = 0 or length(btrim(coalesce(p_body->>'tala', ''))) = 0 then
      raise exception 'name the raga and the tala' using errcode = '22023';
    end if;
  else
    if coalesce(p_body->>'key', '') !~ '^[A-G][#b]?m?$' then
      raise exception 'the key must be like G, Bb or F#m' using errcode = '22023';
    end if;
    if coalesce(p_body->>'meter', '') !~ '^(C|C\||[1-9][0-9]?/(2|4|8|16))$' then
      raise exception 'the time signature must be like 4/4, 3/4 or 6/8' using errcode = '22023';
    end if;
  end if;
  perform public.psalm_song_check_text(p_body->>'raga', 80, 'the raga');
  perform public.psalm_song_check_text(p_body->>'tala', 80, 'the tala');
  perform public.psalm_song_check_text(p_body->>'sruti', 8, 'the sruti');
  perform public.psalm_song_check_text(p_body->>'arohanam', 200, 'the arohanam');
  perform public.psalm_song_check_text(p_body->>'avarohanam', 200, 'the avarohanam');
  perform public.psalm_song_check_text(p_body->>'notes', 4000, 'the notes');
  if p_body ? 'tempo' and (jsonb_typeof(p_body->'tempo') <> 'number' or (p_body->>'tempo')::numeric not between 20 and 300) then
    raise exception 'the tempo must be between 20 and 300' using errcode = '22023';
  end if;
  if p_body ? 'speed' and (p_body->>'speed') not in ('1', '2', '3', '4') then
    raise exception 'notes per beat must be 1 to 4' using errcode = '22023';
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
        if v_notation = 'western' and (v_l #>> '{}') ~ '(^|\n)\s*([A-Za-z]:(?!\|)|%%)' then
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

alter table public.psalm_song_comments drop constraint psalm_song_comments_anchor_check;
alter table public.psalm_song_comments add constraint psalm_song_comments_anchor_check
  check (anchor ~ '^(general|pallavi|anupallavi|music|stanza:[0-9]{1,2})$');

create or replace function public.psalm_song_comment(p_song uuid, p_anchor text, p_body text, p_parent uuid default null)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  s public.psalm_songs%rowtype;
  p public.psalm_song_comments%rowtype;
  v_anchor text := p_anchor;
  v_id uuid;
  v_recent int;
begin
  perform public.psalm_song_require_user();
  select * into s from public.psalm_songs where id = p_song;
  if not found then raise exception 'unknown song' using errcode = '22023'; end if;
  if p_body is null or length(btrim(p_body)) = 0 then
    raise exception 'write a comment' using errcode = '22023';
  end if;
  perform public.psalm_song_check_text(p_body, 4000, 'a comment');
  if p_parent is not null then
    select * into p from public.psalm_song_comments where id = p_parent;
    if not found or p.song_id <> p_song or p.parent_id is not null then
      raise exception 'reply to a comment on this song' using errcode = '22023';
    end if;
    v_anchor := p.anchor;
  elsif v_anchor is null or v_anchor !~ '^(general|pallavi|anupallavi|music|stanza:[0-9]{1,2})$' then
    raise exception 'unknown place for a comment' using errcode = '22023';
  end if;
  select count(*) into v_recent from public.psalm_song_comments
   where author = auth.uid() and created_at > now() - interval '1 hour';
  if v_recent >= 120 then
    raise exception 'too many comments in the last hour' using errcode = '54000';
  end if;
  insert into public.psalm_song_comments (song_id, parent_id, anchor, stage, lyrics_version, music_version, author, body)
  values (p_song, p_parent, v_anchor, s.stage, s.lyrics_version, s.music_version, auth.uid(), btrim(p_body))
  returning id into v_id;
  -- A reply reopens a resolved thread: the conversation is not over.
  if p_parent is not null then
    update public.psalm_song_comments set resolved = false, resolved_by = null, resolved_at = null
     where id = p_parent and resolved;
  end if;
  update public.psalm_songs set updated_at = now() where id = p_song;
  return v_id;
end;
$$;
