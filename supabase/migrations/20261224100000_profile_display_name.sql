-- People's names in the psalm song workshop (docs/feature_psalm_songs.md §2).
-- profiles.display_name was filled once at signup from the sign-in provider, so
-- email-link accounts showed as "user 1a2b3c4d". People now set their name on
-- /me/account; this fills the empty ones that a provider name can fill, and keeps
-- typed names short.

update public.profiles p
   set display_name = btrim(coalesce(u.raw_user_meta_data->>'full_name', u.raw_user_meta_data->>'name'))
  from auth.users u
 where u.id = p.user_id
   and nullif(btrim(p.display_name), '') is null
   and nullif(btrim(coalesce(u.raw_user_meta_data->>'full_name', u.raw_user_meta_data->>'name')), '') is not null;

alter table public.profiles
  add constraint profiles_display_name_len
  check (display_name is null or char_length(display_name) <= 60) not valid;
