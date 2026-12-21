# Feature design: Tamil psalm songs workshop

Status: built 21 Dec 2026. The migration `20261221100000_psalm_songs.sql` applies on the next deploy.

This builds track A, step T5, of the Psalms explorer's Tamil milestone (`feature_psalms_explorer.md` §11). It differs from the original plan in three ways:
- The words are new Tamil songs, not 1650-style metrical texts.
- The music is typed Carnatic sargam, not psalter tunes.
- The text lives in Postgres, not in `data/psalter/tamil/`, so a poet, a composer and reviewers can work on a song together before anyone publishes it.

A poet writes Tamil lyrics for a psalm. Reviewers check the words, then the theology. A composer sets the lyrics to one sargam melody. Reviewers listen and comment. A moderator then publishes the song to "Sing this psalm" on the Psalms explorer. Every stanza has its own comment thread with replies. Every save of the lyrics or the music is kept as a version.

## 1. Decisions

| Question | Decision |
|---|---|
| Stages | Lyrics → Theology → Music → Final → Published. |
| Roles | Site-wide song roles (poet, composer, reviewer), given by moderators. They are separate from the dictionary's reviewer role. A site moderator holds every song role. |
| Who sees drafts | Any signed-in user reads the workshop and comments. Anonymous readers see only published songs. |
| Music | Typed Carnatic sargam (swaras), with raga, tala, sruti and tempo. There is no staff notation and no audio file. |
| Melody scope | One melody for the pallavi and one for the stanzas. Every stanza is sung to the stanza melody. |
| Approval | Any reviewer approves the Lyrics, Theology and Music stages. Only a moderator publishes. |
| Sending back | Reviewers send a song back to any earlier stage and must give a reason. Only a moderator can unpublish. |
| Versions | Every save is a numbered version. Comments record the lyrics and music versions they were written on. |
| Licence | Published songs are CC BY 4.0, credited to the poet and the composer. |

## 2. Roles and rules

Roles are stored in `psalm_song_roles (user_id, role)`. A moderator grants them by email under /mod → Roles → "Psalm song workshop" (`SongRoles.svelte`). One person may hold several roles.

| Action | Who | When |
|---|---|---|
| Start a song (choose a psalm and a title) | poet | any time |
| Save lyrics (new version), rename | the song's poet, or a moderator | Lyrics, Theology |
| Save music (new version) | a composer. The first to save takes the song; after that, only they or a moderator | Music |
| Comment, reply | any signed-in user | any stage |
| Edit or delete a comment | its author (a moderator may delete) | any stage |
| Resolve or reopen a thread | the commenter, the song's poet or composer, reviewers | any stage |
| Approve the stage | reviewer. Not the poet on their own lyrics, nor the composer on their own music, unless they are a moderator. Every thread must be resolved first | Lyrics, Theology, Music |
| Publish | moderator, with every thread resolved | Final |
| Send back to an earlier stage, with a reason | reviewer (from Published, a moderator only) | Theology onward |

A reply to a resolved thread reopens it. A deleted comment is kept as a tombstone and counts as resolved.

## 3. Data

The migration is `supabase/migrations/20261221100000_psalm_songs.sql` and its tests are in `supabase/tests/psalm_songs.test.sql`. No table is granted to `anon` or `authenticated`. Every read and write goes through a security-definer function. Publishing and unpublishing are also written to `moderation_log`, as `song_publish` and `song_unpublish`.

| Table | What |
|---|---|
| `psalm_songs` | psalm (1–150), title, stage, poet, composer, the latest lyrics and music version numbers, published_at |
| `psalm_song_versions` | (song, kind `lyrics`/`music`, n) → `body` jsonb, note, author |
| `psalm_song_comments` | anchor (`general`, `pallavi`, `stanza:N`, `music`), parent (one level of replies), stage and versions at the time, resolved |
| `psalm_song_events` | create, lyrics, music, approve, send_back, publish, unpublish, retitle: from and to stage, note, actor |
| `psalm_song_roles` | user, role |

Bodies:

```jsonc
// lyrics: lines are separated by \n; must contain Tamil; no HTML
{ "pallavi": "கர்த்தர் என் மேய்ப்பர்\nகுறைவு எனக்கில்லை", "stanzas": ["…", "…"] }
// music
{ "raga": "mohanam", "tala": "adi", "sruti": "C", "tempo": 72, "speed": 2,
  "arohanam": "…", "avarohanam": "…", "pallavi": ["ஸ ரி க , | …"], "stanza": ["…"], "notes": "…" }
```

The functions used for reading are:
- `psalm_song_list(stage)`
- `psalm_song_get(id)`: the song with every version, comment and event, and the caller's roles
- `my_song_roles()`
- `published_psalm_songs(psalm)`: granted to `anon`

People appear by their display name only (`psalm_song_name`). Emails are shown only to moderators, in `list_song_roles`.

## 4. Notation and playback

`lib/psalms/songs/sargam.ts` parses one melody line per lyric line:

| Typed | Means |
|---|---|
| `ஸ ரி க ம ப த நி` (or `S R G M P D N`, `sa ri ga …`) | swaras. Several may be written together: `ஸரிக` |
| `ரி1 க2 ம2` … | an explicit swarasthana. Otherwise the raga's own (22 common ragas are built in; an unknown raga uses Shankarabharanam) |
| `ஸ'` / `ப.` | one octave up / down. Repeat the mark for two octaves |
| `,` / `;` | hold for one more unit / two more units |
| `-` | a rest |
| `[ரி க]` | notes sharing one unit (a faster passage) |
| `(ப த)` | notes sung on one syllable (a melisma) |
| `\|` `\|\|` | anga and avartanam lines, for reading only |

A unit is one swara's time, and `speed` units make a beat. When a stanza has more lines than the melody, the melody repeats.

**Syllables.** A Tamil letter with its vowel sign is one syllable. A consonant with pulli (or ஃ) closes the syllable before it. Paamaalai's overrides are applied: இயேசு and கிறிஸ்து are two syllables each, திரியேக is three. Each syllable is written under a note that starts a syllable. Holds, rests and the later notes of a melisma get no syllable. A line whose syllable count differs from its note count is marked in the workshop, so the poet and composer can fix one or the other.

**Player** (`player.ts`). Web Audio plays a soft voice-like tone with vibrato over a drone of sawtooth Sa, Pa and lower Sa. The order is the pallavi, then each stanza, with the pallavi again after each stanza (this can be turned off). The tempo can be set to 0.8×, 1× or 1.2×. The note being sung is lit, read from the AudioContext's clock. Gamakas are not drawn: the player is a guide to the tune, not a performance.

## 5. Pages

- **`/psalms/workshop`** (`ssr = false`, signed in). Lists every song, with filter chips by stage and a count of open comments. Poets see "New song": a psalm picker showing Tamil titles, and a title field.
- **`/psalms/workshop/{id}`**:
  - The stage bar, and a short note on what happens in this stage.
  - The actions the caller's roles allow: write or revise lyrics, compose or revise music, approve or publish, send back or unpublish.
  - A Song tab with version pickers for the lyrics and the music, and "Compare with v(n−1)", a word diff of the lyrics.
  - The player and the music's own thread, a general thread, and the sheet with a thread under the pallavi and under each stanza.
  - A History tab listing every event and its note.
- **Editors.**
  - `LyricsEditor`: the pallavi and the stanzas (add, move, remove), with a syllable count beside each line.
  - `MusicEditor`: raga, tala, sruti, tempo, swaras per beat, arohanam and avarohanam, a notation help panel, and a live preview with the player and the fit warnings.
- The workshop is linked from /mod (the "Songs" tab), from /mod → Roles, and from under "Sing this psalm" for signed-in users.

## 6. Comments

Threads hang on the whole song, the pallavi, a stanza, or the music. Each comment shows:
- the lyrics or music version it was written on (red when that is no longer the current version)
- the stage it was written in
- whether it is resolved, and by whom

Open threads expand by themselves. Resolved threads collapse behind "Show n resolved".

## 7. On the Psalms explorer

`SingPsalm.svelte` asks for the psalm's published songs with a plain PostgREST call (`publishedSongs`, no supabase-js), and caches the answer per psalm. When there are songs, chips for **English** and **தமிழ்** appear. The Tamil chip is chosen by default when the interface is Tamil. The Tamil view (`TamilSongs.svelte`, loaded lazily) shows:
- a chip for each song, when the psalm has several
- the raga, tala and sruti, with the player
- the lyrics with the swaras above
- the credits (words, music, CC BY 4.0)

/licences mentions the songs.

## 8. Not done / next

- The Android app does not show the Tamil songs yet. It would read `published_psalm_songs` and draw the same sheet, and the parser would need porting to Kotlin.
- Published songs are not in the `study.psalms` pack or the static content. They are read live from Supabase.
- No notifications. Poets and composers find new comments from the open-comment counts on the list page.
- No gamaka marks, and no audio recordings (track B, keerthanai, stays a separate milestone).
- The lyrics diff is word by word. A changed line break shows as a joined line.
