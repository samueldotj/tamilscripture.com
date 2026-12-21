-- Tamil psalm songs workshop (docs/feature_psalm_songs.md). A poet writes Tamil
-- lyrics for a psalm, reviewers check them (lyrics, then theology), a composer
-- sets one sargam melody for the stanzas (and one for the pallavi), reviewers
-- check the music, and a moderator publishes the song to "Sing this psalm".
--
-- Stages: lyrics -> theology -> music -> final -> published. Every save of the
-- lyrics or the music is kept as a numbered version; comments record the
-- versions they were written on. Any signed-in user reads the workshop and
-- comments; only the roles below change a song. Anonymous readers see only
-- published songs, through published_psalm_songs().

-- ---- roles -----------------------------------------------------------------

-- Song roles are separate from profiles.role (the dictionary's reviewer and
-- moderator): a poet is not a dictionary reviewer. A site moderator holds every
-- song role implicitly.
create table public.psalm_song_roles (
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('poet', 'composer', 'reviewer')),
  granted_by uuid references auth.users(id) on delete set null,
  granted_at timestamptz not null default now(),
  primary key (user_id, role)
);

create or replace function public.has_song_role(p_role text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select auth.uid() is not null and (
    public.my_role() = 'moderator'
    or exists (select 1 from public.psalm_song_roles where user_id = auth.uid() and role = p_role)
  );
$$;
revoke execute on function public.has_song_role(text) from public, anon;
grant execute on function public.has_song_role(text) to authenticated;

create or replace function public.my_song_roles()
returns text[]
language sql
stable
security definer
set search_path = public
as $$
  select case
    when auth.uid() is null then '{}'::text[]
    when public.my_role() = 'moderator' then array['poet', 'composer', 'reviewer', 'moderator']
    else coalesce((select array_agg(role order by role) from public.psalm_song_roles where user_id = auth.uid()), '{}'::text[])
  end;
$$;
revoke execute on function public.my_song_roles() from public, anon;
grant execute on function public.my_song_roles() to authenticated;

-- A person's public name in the workshop. Profiles stay private; only the
-- display name (or a short id) leaves through the functions below.
create or replace function public.psalm_song_name(p_user uuid)
returns text
language sql
stable
security definer
set search_path = public
as $$
  select case when p_user is null then null else
    coalesce(nullif(btrim((select display_name from public.profiles where user_id = p_user)), ''), 'user ' || left(p_user::text, 8))
  end;
$$;
revoke execute on function public.psalm_song_name(uuid) from public, anon, authenticated;

-- ---- tables ----------------------------------------------------------------

create table public.psalm_songs (
  id uuid primary key default gen_random_uuid(),
  psalm int not null check (psalm between 1 and 150),
  title text not null check (length(btrim(title)) between 1 and 200),
  stage text not null default 'lyrics' check (stage in ('lyrics', 'theology', 'music', 'final', 'published')),
  poet uuid not null references auth.users(id),
  composer uuid references auth.users(id),
  lyrics_version int,                   -- latest lyrics version number
  music_version int,                    -- latest music version number
  published_at timestamptz,
  published_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index psalm_songs_stage on public.psalm_songs (stage, updated_at desc);
create index psalm_songs_psalm on public.psalm_songs (psalm) where stage = 'published';

create table public.psalm_song_versions (
  id bigserial primary key,
  song_id uuid not null references public.psalm_songs(id) on delete cascade,
  kind text not null check (kind in ('lyrics', 'music')),
  n int not null,
  body jsonb not null,
  note text,
  author uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  unique (song_id, kind, n)
);

create table public.psalm_song_comments (
  id uuid primary key default gen_random_uuid(),
  song_id uuid not null references public.psalm_songs(id) on delete cascade,
  parent_id uuid references public.psalm_song_comments(id) on delete cascade,
  anchor text not null check (anchor ~ '^(general|pallavi|music|stanza:[0-9]{1,2})$'),
  stage text not null,
  lyrics_version int,
  music_version int,
  author uuid not null references auth.users(id) on delete cascade,
  body text not null,
  resolved boolean not null default false,
  resolved_by uuid references auth.users(id) on delete set null,
  resolved_at timestamptz,
  deleted boolean not null default false,
  created_at timestamptz not null default now(),
  edited_at timestamptz
);
create index psalm_song_comments_song on public.psalm_song_comments (song_id, created_at);

create table public.psalm_song_events (
  id bigserial primary key,
  song_id uuid not null references public.psalm_songs(id) on delete cascade,
  actor uuid not null references auth.users(id),
  action text not null check (action in ('create', 'lyrics', 'music', 'approve', 'send_back', 'publish', 'unpublish', 'retitle')),
  from_stage text,
  to_stage text,
  note text,
  at timestamptz not null default now()
);
create index psalm_song_events_song on public.psalm_song_events (song_id, at);

-- Everything is read and written through the functions below.
revoke all on public.psalm_song_roles, public.psalm_songs, public.psalm_song_versions,
              public.psalm_song_comments, public.psalm_song_events from anon, authenticated;
alter table public.psalm_song_roles enable row level security;
alter table public.psalm_songs enable row level security;
alter table public.psalm_song_versions enable row level security;
alter table public.psalm_song_comments enable row level security;
alter table public.psalm_song_events enable row level security;

-- ---- helpers ----------------------------------------------------------------

create or replace function public.psalm_song_require_user()
returns void
language plpgsql
stable
as $$
begin
  if auth.uid() is null then
    raise exception 'sign in to use the song workshop' using errcode = '42501';
  end if;
end;
$$;
revoke execute on function public.psalm_song_require_user() from public, anon, authenticated;

create or replace function public.psalm_song_stage_no(p_stage text)
returns int
language sql
immutable
as $$
  select case p_stage when 'lyrics' then 1 when 'theology' then 2 when 'music' then 3
                      when 'final' then 4 when 'published' then 5 end;
$$;

create or replace function public.psalm_song_check_text(p_text text, p_max int, p_what text)
returns void
language plpgsql
immutable
as $$
begin
  if p_text is not null and length(p_text) > p_max then
    raise exception '% is limited to % characters', p_what, p_max using errcode = '22023';
  end if;
  if p_text ~ '<[A-Za-z/!]' then
    raise exception '% must not contain HTML', p_what using errcode = '22023';
  end if;
end;
$$;

-- Lyrics: { "pallavi": "line\nline" | null, "stanzas": ["line\nline", ...] }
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

-- Music: { raga, tala, sruti, tempo, speed, arohanam, avarohanam,
--          pallavi: [swara lines], stanza: [swara lines], notes }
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
  if length(btrim(coalesce(p_body->>'raga', ''))) = 0 or length(btrim(coalesce(p_body->>'tala', ''))) = 0 then
    raise exception 'name the raga and the tala' using errcode = '22023';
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
      end loop;
    end if;
  end loop;
  if jsonb_array_length(coalesce(p_body->'stanza', '[]'::jsonb)) = 0 then
    raise exception 'write the stanza melody' using errcode = '22023';
  end if;
end;
$$;

create or replace function public.psalm_song_log(p_song uuid, p_action text, p_from text, p_to text, p_note text)
returns void
language sql
security definer
set search_path = public
as $$
  insert into public.psalm_song_events (song_id, actor, action, from_stage, to_stage, note)
  values (p_song, auth.uid(), p_action, p_from, p_to, nullif(btrim(coalesce(p_note, '')), ''));
$$;
revoke execute on function public.psalm_song_log(uuid, text, text, text, text) from public, anon, authenticated;

-- ---- poets ------------------------------------------------------------------

create or replace function public.psalm_song_start(p_psalm int, p_title text)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_id uuid;
begin
  perform public.psalm_song_require_user();
  if not public.has_song_role('poet') then
    raise exception 'only poets can start a song' using errcode = '42501';
  end if;
  if p_psalm is null or p_psalm not between 1 and 150 then
    raise exception 'choose a psalm from 1 to 150' using errcode = '22023';
  end if;
  if p_title is null or length(btrim(p_title)) not between 1 and 200 then
    raise exception 'the title must be between 1 and 200 characters' using errcode = '22023';
  end if;
  perform public.psalm_song_check_text(p_title, 200, 'the title');
  insert into public.psalm_songs (psalm, title, poet) values (p_psalm, btrim(p_title), auth.uid())
  returning id into v_id;
  perform public.psalm_song_log(v_id, 'create', null, 'lyrics', null);
  return v_id;
end;
$$;
revoke execute on function public.psalm_song_start(int, text) from public, anon;
grant execute on function public.psalm_song_start(int, text) to authenticated;

create or replace function public.psalm_song_retitle(p_song uuid, p_title text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  s public.psalm_songs%rowtype;
begin
  perform public.psalm_song_require_user();
  select * into s from public.psalm_songs where id = p_song for update;
  if not found then raise exception 'unknown song' using errcode = '22023'; end if;
  if s.poet <> auth.uid() and public.my_role() <> 'moderator' then
    raise exception 'only the song''s poet can rename it' using errcode = '42501';
  end if;
  if s.stage = 'published' then
    raise exception 'unpublish the song before changing it' using errcode = '42501';
  end if;
  if p_title is null or length(btrim(p_title)) not between 1 and 200 then
    raise exception 'the title must be between 1 and 200 characters' using errcode = '22023';
  end if;
  perform public.psalm_song_check_text(p_title, 200, 'the title');
  update public.psalm_songs set title = btrim(p_title), updated_at = now() where id = p_song;
  perform public.psalm_song_log(p_song, 'retitle', s.stage, s.stage, s.title);
end;
$$;
revoke execute on function public.psalm_song_retitle(uuid, text) from public, anon;
grant execute on function public.psalm_song_retitle(uuid, text) to authenticated;

-- The song's poet revises the lyrics while they are under review (the lyrics
-- and theology stages). Later changes need the song sent back.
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
  if s.stage not in ('lyrics', 'theology') then
    raise exception 'the lyrics can be changed only in the lyrics and theology stages; send the song back first' using errcode = '42501';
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

-- ---- composers ----------------------------------------------------------------

-- The first composer to save music in the music stage takes the song; after
-- that only they (or a moderator) change it.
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
  if s.stage <> 'music' then
    raise exception 'the music can be changed only in the music stage' using errcode = '42501';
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

-- ---- reviewers: moving between stages ---------------------------------------------

-- Approve the current stage. Reviewers approve lyrics, theology and music;
-- only a moderator publishes. No one approves their own lyrics or music, and a
-- stage moves on only when every comment thread is resolved.
create or replace function public.psalm_song_approve(p_song uuid, p_note text default null)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  s public.psalm_songs%rowtype;
  v_to text;
  v_mod boolean := public.my_role() = 'moderator';
begin
  perform public.psalm_song_require_user();
  if not public.has_song_role('reviewer') then
    raise exception 'only reviewers can approve a stage' using errcode = '42501';
  end if;
  perform public.psalm_song_check_text(p_note, 1000, 'the note');
  select * into s from public.psalm_songs where id = p_song for update;
  if not found then raise exception 'unknown song' using errcode = '22023'; end if;
  v_to := case s.stage when 'lyrics' then 'theology' when 'theology' then 'music'
                       when 'music' then 'final' when 'final' then 'published' end;
  if v_to is null then
    raise exception 'the song is already published' using errcode = '22023';
  end if;
  if v_to = 'published' and not v_mod then
    raise exception 'only a moderator publishes a song' using errcode = '42501';
  end if;
  if s.lyrics_version is null then
    raise exception 'the song has no lyrics yet' using errcode = '22023';
  end if;
  if s.stage = 'music' and s.music_version is null then
    raise exception 'the song has no music yet' using errcode = '22023';
  end if;
  if not v_mod and s.stage in ('lyrics', 'theology') and s.poet = auth.uid() then
    raise exception 'another reviewer must approve your own lyrics' using errcode = '42501';
  end if;
  if not v_mod and s.stage = 'music' and s.composer = auth.uid() then
    raise exception 'another reviewer must approve your own music' using errcode = '42501';
  end if;
  if exists (select 1 from public.psalm_song_comments
              where song_id = p_song and parent_id is null and not resolved and not deleted) then
    raise exception 'resolve the open comments first' using errcode = '22023';
  end if;
  update public.psalm_songs
     set stage = v_to, updated_at = now(),
         published_at = case when v_to = 'published' then now() else published_at end,
         published_by = case when v_to = 'published' then auth.uid() else published_by end
   where id = p_song;
  perform public.psalm_song_log(p_song, case when v_to = 'published' then 'publish' else 'approve' end, s.stage, v_to, p_note);
  if v_to = 'published' then
    insert into public.moderation_log (actor, action, target, detail)
    values (auth.uid(), 'song_publish', 'psalm_song:' || p_song, jsonb_build_object('psalm', s.psalm, 'title', s.title));
  end if;
  return v_to;
end;
$$;
revoke execute on function public.psalm_song_approve(uuid, text) from public, anon;
grant execute on function public.psalm_song_approve(uuid, text) to authenticated;

-- Send the song back to an earlier stage with a reason. Taking a published
-- song down (to any earlier stage) is a moderator's decision.
create or replace function public.psalm_song_send_back(p_song uuid, p_to text, p_note text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  s public.psalm_songs%rowtype;
begin
  perform public.psalm_song_require_user();
  if not public.has_song_role('reviewer') then
    raise exception 'only reviewers can send a song back' using errcode = '42501';
  end if;
  if p_note is null or length(btrim(p_note)) = 0 then
    raise exception 'say why the song is going back' using errcode = '22023';
  end if;
  perform public.psalm_song_check_text(p_note, 1000, 'the note');
  select * into s from public.psalm_songs where id = p_song for update;
  if not found then raise exception 'unknown song' using errcode = '22023'; end if;
  if public.psalm_song_stage_no(p_to) is null or p_to = 'published'
     or public.psalm_song_stage_no(p_to) >= public.psalm_song_stage_no(s.stage) then
    raise exception 'choose an earlier stage' using errcode = '22023';
  end if;
  if s.stage = 'published' and public.my_role() <> 'moderator' then
    raise exception 'only a moderator unpublishes a song' using errcode = '42501';
  end if;
  update public.psalm_songs
     set stage = p_to, updated_at = now(),
         published_at = case when s.stage = 'published' then null else published_at end
   where id = p_song;
  perform public.psalm_song_log(p_song, case when s.stage = 'published' then 'unpublish' else 'send_back' end, s.stage, p_to, p_note);
  if s.stage = 'published' then
    insert into public.moderation_log (actor, action, target, detail)
    values (auth.uid(), 'song_unpublish', 'psalm_song:' || p_song, jsonb_build_object('psalm', s.psalm, 'note', p_note));
  end if;
end;
$$;
revoke execute on function public.psalm_song_send_back(uuid, text, text) from public, anon;
grant execute on function public.psalm_song_send_back(uuid, text, text) to authenticated;

-- ---- comments (any signed-in user) -------------------------------------------------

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
  elsif v_anchor is null or v_anchor !~ '^(general|pallavi|music|stanza:[0-9]{1,2})$' then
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
revoke execute on function public.psalm_song_comment(uuid, text, text, uuid) from public, anon;
grant execute on function public.psalm_song_comment(uuid, text, text, uuid) to authenticated;

create or replace function public.psalm_song_edit_comment(p_id uuid, p_body text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  c public.psalm_song_comments%rowtype;
begin
  perform public.psalm_song_require_user();
  select * into c from public.psalm_song_comments where id = p_id for update;
  if not found or c.deleted then raise exception 'unknown comment' using errcode = '22023'; end if;
  if c.author <> auth.uid() then
    raise exception 'you can edit only your own comments' using errcode = '42501';
  end if;
  if p_body is null or length(btrim(p_body)) = 0 then
    raise exception 'write a comment' using errcode = '22023';
  end if;
  perform public.psalm_song_check_text(p_body, 4000, 'a comment');
  update public.psalm_song_comments set body = btrim(p_body), edited_at = now() where id = p_id;
end;
$$;
revoke execute on function public.psalm_song_edit_comment(uuid, text) from public, anon;
grant execute on function public.psalm_song_edit_comment(uuid, text) to authenticated;

create or replace function public.psalm_song_delete_comment(p_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  c public.psalm_song_comments%rowtype;
begin
  perform public.psalm_song_require_user();
  select * into c from public.psalm_song_comments where id = p_id for update;
  if not found or c.deleted then raise exception 'unknown comment' using errcode = '22023'; end if;
  if c.author <> auth.uid() and public.my_role() <> 'moderator' then
    raise exception 'you can delete only your own comments' using errcode = '42501';
  end if;
  -- Kept as a tombstone so replies still read in order; a deleted thread
  -- counts as resolved.
  update public.psalm_song_comments set deleted = true, body = '', resolved = true, edited_at = now() where id = p_id;
end;
$$;
revoke execute on function public.psalm_song_delete_comment(uuid) from public, anon;
grant execute on function public.psalm_song_delete_comment(uuid) to authenticated;

-- Resolve or reopen a thread: its author, the song's poet or composer,
-- reviewers and moderators.
create or replace function public.psalm_song_resolve(p_id uuid, p_resolved boolean)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  c public.psalm_song_comments%rowtype;
  s public.psalm_songs%rowtype;
begin
  perform public.psalm_song_require_user();
  select * into c from public.psalm_song_comments where id = p_id for update;
  if not found or c.deleted then raise exception 'unknown comment' using errcode = '22023'; end if;
  if c.parent_id is not null then
    raise exception 'resolve the thread, not a reply' using errcode = '22023';
  end if;
  select * into s from public.psalm_songs where id = c.song_id;
  if not (c.author = auth.uid() or s.poet = auth.uid() or s.composer = auth.uid() or public.has_song_role('reviewer')) then
    raise exception 'only the commenter, the song''s poet or composer, or a reviewer can resolve this' using errcode = '42501';
  end if;
  update public.psalm_song_comments
     set resolved = coalesce(p_resolved, true),
         resolved_by = case when coalesce(p_resolved, true) then auth.uid() end,
         resolved_at = case when coalesce(p_resolved, true) then now() end
   where id = p_id;
end;
$$;
revoke execute on function public.psalm_song_resolve(uuid, boolean) from public, anon;
grant execute on function public.psalm_song_resolve(uuid, boolean) to authenticated;

-- ---- reading the workshop (any signed-in user) ----------------------------------------

create or replace function public.psalm_song_list(p_stage text default null)
returns table (
  id uuid, psalm int, title text, stage text, poet_name text, composer_name text,
  lyrics_version int, music_version int, open_comments bigint, created_at timestamptz, updated_at timestamptz
)
language sql
stable
security definer
set search_path = public
as $$
  select s.id, s.psalm, s.title, s.stage, public.psalm_song_name(s.poet), public.psalm_song_name(s.composer),
         s.lyrics_version, s.music_version,
         (select count(*) from public.psalm_song_comments c
           where c.song_id = s.id and c.parent_id is null and not c.resolved and not c.deleted),
         s.created_at, s.updated_at
    from public.psalm_songs s
   where auth.uid() is not null
     and (p_stage is null or s.stage = p_stage)
   order by s.updated_at desc
   limit 500;
$$;
revoke execute on function public.psalm_song_list(text) from public, anon;
grant execute on function public.psalm_song_list(text) to authenticated;

-- One song with every version, comment and event, for the song page.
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

-- ---- published songs (everyone, for "Sing this psalm") -----------------------------------

create or replace function public.published_psalm_songs(p_psalm int)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', s.id, 'title', s.title,
      'poet', public.psalm_song_name(s.poet), 'composer', public.psalm_song_name(s.composer),
      'lyrics', l.body, 'music', m.body, 'published_at', s.published_at) order by s.published_at),
    '[]'::jsonb)
    from public.psalm_songs s
    join public.psalm_song_versions l on l.song_id = s.id and l.kind = 'lyrics' and l.n = s.lyrics_version
    left join public.psalm_song_versions m on m.song_id = s.id and m.kind = 'music' and m.n = s.music_version
   where s.psalm = p_psalm and s.stage = 'published';
$$;
revoke execute on function public.published_psalm_songs(int) from public;
grant execute on function public.published_psalm_songs(int) to anon, authenticated;

-- ---- roles (moderators) ----------------------------------------------------------------

create or replace function public.grant_song_role_by_email(p_email text, p_role text)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user uuid;
begin
  perform public.require_moderator();
  if p_role not in ('poet', 'composer', 'reviewer') then
    raise exception 'the song roles are poet, composer and reviewer' using errcode = '22023';
  end if;
  select id into v_user from auth.users where lower(email) = lower(btrim(p_email)) limit 1;
  if v_user is null then
    raise exception 'no account with that email' using errcode = '22023';
  end if;
  insert into public.psalm_song_roles (user_id, role, granted_by) values (v_user, p_role, auth.uid())
  on conflict do nothing;
  insert into public.moderation_log (actor, action, target, detail)
  values (auth.uid(), 'song_role', v_user::text, jsonb_build_object('grant', p_role));
  return v_user;
end;
$$;
revoke execute on function public.grant_song_role_by_email(text, text) from public, anon;
grant execute on function public.grant_song_role_by_email(text, text) to authenticated;

create or replace function public.revoke_song_role(p_user uuid, p_role text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.require_moderator();
  delete from public.psalm_song_roles where user_id = p_user and role = p_role;
  insert into public.moderation_log (actor, action, target, detail)
  values (auth.uid(), 'song_role', p_user::text, jsonb_build_object('revoke', p_role));
end;
$$;
revoke execute on function public.revoke_song_role(uuid, text) from public, anon;
grant execute on function public.revoke_song_role(uuid, text) to authenticated;

create or replace function public.list_song_roles()
returns table (user_id uuid, display_name text, email text, roles text[])
language sql
stable
security definer
set search_path = public
as $$
  select r.user_id, p.display_name, u.email::text, array_agg(r.role order by r.role)
    from public.psalm_song_roles r
    join auth.users u on u.id = r.user_id
    left join public.profiles p on p.user_id = r.user_id
   where public.my_role() = 'moderator'
   group by r.user_id, p.display_name, u.email
   order by u.email;
$$;
revoke execute on function public.list_song_roles() from public, anon;
grant execute on function public.list_song_roles() to authenticated;
