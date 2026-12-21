-- Psalm songs in western notation (docs/feature_psalm_songs.md §4). Per song the
-- composer writes either sargam (raga, tala, sruti, swaras) or western notation
-- (key, metre, ABC note lines). A music body names its notation; a body without
-- one is sargam, as every body saved before this was.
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
  foreach v_k in array array['pallavi', 'stanza'] loop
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
