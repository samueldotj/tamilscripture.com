-- Corrections to the Tamil commentary drafts (docs/feature_commentary.md,
-- "Corrections"): readers suggest a correction to one paragraph of a
-- commentary unit, reviewers accept it, and the export job writes it into
-- overrides/ in the bible-commentaries repository, whose build lays it over
-- the draft. The only change is a fourth target kind,
-- `commentary:calvin/JHN.3.16#p2-d3832fbe`, under the same rules and RLS as
-- dictionary paragraphs.
create or replace function public.check_correction(p_target text, p_text text)
returns void
language plpgsql
immutable
as $$
begin
  if p_target is null or p_target !~ '^(name:[^:]{1,80}|article:[a-z0-9]+/[a-z0-9]+(-[a-z0-9]+)*#p[0-9]+-[0-9a-f]{8}|gloss:[HG][0-9]{4}[A-Za-z]?|commentary:[a-z]+/[1-4A-Z]{3}(\.[0-9]+(\.[0-9]+(-[0-9]+)?)?)?#p[0-9]+-[0-9a-f]{8})$' then
    raise exception 'invalid target' using errcode = '22023';
  end if;
  if p_text is null or length(btrim(p_text)) = 0 or length(p_text) > 4000 then
    raise exception 'text must be between 1 and 4000 characters' using errcode = '22023';
  end if;
  -- A gloss is a word or a short phrase, not a paragraph.
  if p_target like 'gloss:%' and length(btrim(p_text)) > 200 then
    raise exception 'a gloss must be at most 200 characters' using errcode = '22023';
  end if;
  if p_text !~ '[஀-௿]' then
    raise exception 'text must contain Tamil script' using errcode = '22023';
  end if;
  if p_text ~ '<[A-Za-z/]' then
    raise exception 'text must not contain HTML' using errcode = '22023';
  end if;
end;
$$;
