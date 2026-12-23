# Feature design: Tamil psalm songs workshop

Status: built 21 Dec 2026; tabs, separate approve and publish, and western notation only on 23 Dec 2026.

This builds track A, step T5, of the Psalms explorer's Tamil milestone (`feature_psalms_explorer.md` §11). It differs from the original plan in three ways:
- The words are new Tamil songs, not 1650-style metrical texts.
- The music is typed by the composer in western notation, not taken from the psalter tunes.
- The text lives in Postgres, not in `data/psalter/tamil/`, so a poet, a composer and reviewers can work on a song together before anyone publishes it.

A poet writes Tamil lyrics for a psalm while a composer sets them to music and reviewers, theologians among them, read and comment: all three work together in one draft. The song then goes to one final review, where a moderator approves it and then publishes it to "Sing this psalm" on the Psalms explorer. Every stanza has its own comment thread with replies. Every save of the lyrics or the music is kept as a version.

## 1. Decisions

| Question | Decision |
|---|---|
| Stages | Draft → Final review → Published. Until 21 Dec 2026 there were four stages before publishing (Lyrics → Theology → Music → Final); the migration `20261223100000_psalm_songs_two_stages.sql` moved songs in the first three to the draft and songs in Final to the review. |
| Roles | Site-wide song roles (poet, composer, reviewer), given by moderators. They are separate from the dictionary's reviewer role. A site moderator holds every song role. |
| Who sees drafts | Any signed-in user reads the workshop and comments. Anonymous readers see only published songs. |
| Music | Typed western notation (ABC note text, with key, time signature and tempo), drawn as staff notation. There is no audio file. Western notation was added on 21 Dec 2026 beside Carnatic sargam; on 23 Dec 2026 sargam was removed, before any song was set in it (`20261227100000_psalm_songs_approve_publish.sql`). |
| Melody scope | One melody each for the pallavi, the anupallavi and the stanzas. The pallavi and anupallavi are optional. Every stanza is sung to the stanza melody. The anupallavi was added on 21 Dec 2026 (`20261225100000_psalm_songs_anupallavi.sql`). |
| Approval | One approval, at the end. The song's poet or composer, or a reviewer, sends the draft to the final review. There a moderator approves the song as it stands, and then publishes it with a separate button. A change to the lyrics or the music after the approval, or a move to another stage, clears it, so what is published is what was approved. Approving and publishing became two steps on 23 Dec 2026. Theology is reviewed in the draft by reviewers; there is no separate theologian role. |
| Fixes in review | The poet and composer can still save small fixes in the final review. Larger changes go back to the draft. |
| Sending back | Reviewers send a song in review back to the draft and must give a reason. Only a moderator can unpublish (to the draft or the review). |
| Versions | Every save is a numbered version. Comments record the lyrics and music versions they were written on. |
| Licence | Published songs are CC BY 4.0, credited to the poet and the composer. |

## 2. Roles and rules

Roles are stored in `psalm_song_roles (user_id, role)`. A moderator grants them by email under /mod → Roles → "Psalm song workshop" (`SongRoles.svelte`). One person may hold several roles.

| Action | Who | When |
|---|---|---|
| Start a song (choose a psalm and a title) | poet | any time |
| Save lyrics (new version), rename | the song's poet, or a moderator | Draft, Final review |
| Save music (new version) | a composer (the page offers the editor once there are lyrics). The first to save takes the song; after that, only they or a moderator | Draft, Final review |
| Comment, reply | any signed-in user | any stage |
| Edit or delete a comment | its author (a moderator may delete) | any stage |
| Resolve or reopen a thread | the commenter, the song's poet or composer, reviewers | any stage |
| Send to the final review (`psalm_song_submit`) | the song's poet or composer, a reviewer, or a moderator. The song needs lyrics and music, and every thread must be resolved | Draft |
| Approve (`psalm_song_approve`) | moderator, with lyrics and music and every thread resolved | Final review |
| Publish (`psalm_song_publish`) | moderator, once the song is approved and every thread is resolved | Final review |
| Send back to the draft, with a reason | reviewer or moderator | Final review |
| Unpublish, with a reason | moderator | Published |

A reply to a resolved thread reopens it. A deleted comment is kept as a tombstone and counts as resolved.

## 3. Data

The migration is `supabase/migrations/20261221100000_psalm_songs.sql` and its tests are in `supabase/tests/psalm_songs.test.sql`. No table is granted to `anon` or `authenticated`. Every read and write goes through a security-definer function. Publishing and unpublishing are also written to `moderation_log`, as `song_publish` and `song_unpublish`.

| Table | What |
|---|---|
| `psalm_songs` | psalm (1–150), title, stage, poet, composer, the latest lyrics and music version numbers, approved_by and approved_at (cleared by a trigger when the lyrics, the music or the stage change), published_at |
| `psalm_song_versions` | (song, kind `lyrics`/`music`, n) → `body` jsonb, note, author |
| `psalm_song_comments` | anchor (`general`, `pallavi`, `anupallavi`, `stanza:N`, `music`), parent (one level of replies), stage and versions at the time, resolved |
| `psalm_song_events` | create, lyrics, music, submit, approve, send_back, publish, unpublish, retitle: from and to stage, note, actor. Older events keep the old stage names |
| `psalm_song_roles` | user, role |

Bodies:

```jsonc
// lyrics: lines are separated by \n; must contain Tamil; no HTML
{ "pallavi": "கர்த்தர் என் மேய்ப்பர்\nகுறைவு எனக்கில்லை", "anupallavi": "…", "stanzas": ["…", "…"] }
// music
{ "notation": "western", "key": "G", "meter": "4/4", "tempo": 72,
  "pallavi": ["G2 A B | c2 B A"], "anupallavi": ["…"], "stanza": ["…"], "notes": "…" }
```

The functions used for reading are:
- `psalm_song_list(stage)`
- `psalm_song_get(id)`: the song with every version, comment and event, and the caller's roles
- `my_song_roles()`
- `published_psalm_songs(psalm)`: granted to `anon`

People appear by their display name only (`psalm_song_name`). Emails are shown only to moderators, in `list_song_roles`. The name is filled at signup from the sign-in provider. People set or change it under "Your name" on /me/account (up to 60 characters). Anyone who has none shows as "user" and the first 8 characters of their id, and the workshop list asks them to add a name (21 Dec 2026).

## 4. Notation and playback

`lib/psalms/songs/western.ts` parses one melody line per lyric line, and `syllables.ts` splits the lyrics into sung syllables and lines them up with the notes. When a stanza has more lines than the melody, the melody repeats.

**Syllables.** A Tamil letter with its vowel sign is one syllable. A consonant with pulli (or ஃ) closes the syllable before it. Paamaalai's overrides are applied: இயேசு and கிறிஸ்து are two syllables each, திரியேக is three. The poet can mark a word's syllables with hyphens (`இயே-சு`, `ஸ்தோத்-தி-ரம்`, added 21 Dec 2026): a hyphen with a letter on both sides is a mark, the pieces are then the word's syllables exactly as written, and the automatic rule is not used for that word. Readers never see the marks (`readText`); a dash with a space beside it is punctuation, and a word with no letter in it is not sung. Each syllable is written under a note that starts a syllable. Rests, tied notes and the later notes of a slur get no syllable. A line whose syllable count differs from its note count is marked in the workshop, so the poet and composer can fix one or the other.

### Western notation

A music body has `"notation": "western"`, a `key` (`G`, `Bb`, `F#m`; 21 offered) and a `meter` (`4/4`, `3/4`, `6/8` and others). Its melody lines are ABC note text. `psalm_song_check_music` (last replaced in `20261227100000_psalm_songs_approve_publish.sql`) refuses any other notation, needs a valid key and time signature, and refuses ABC header or directive lines (`K:D`, `%%scale`), which would change the whole tune. Its tests are `psalm_songs_western.test.sql`.

| Typed | Means |
|---|---|
| `C D E F G A B c d` … | notes. `C` is middle C; lower case is an octave up |
| `c'` / `C,` | one octave higher / lower |
| `^F` `_B` `=F` | sharp, flat, natural, for the rest of the bar (the key signature applies otherwise) |
| `C` `C2` `C4` `C/` `C3/2` | quarter, half, whole, eighth, dotted quarter (`L:1/4`) |
| `C>D` `C<D` | a dotted pair |
| `C2-C` | a tie: one sound, and the tied note takes no syllable |
| `(D E)` | a slur: notes sung on one syllable |
| `(3CDE` | a triplet |
| `[CEG]` | a chord. Its top note is the melody that is played |
| `z` | a rest |
| `\|` `\|\|` `\|]` `\|:` `:\|` | bar lines |

**Drawing.** abcjs 6.7.3 (MIT) draws each lyric line as its own one-line tune (`StaffLine.svelte`). The clef and key signature appear on every line, and the time signature on the first line of each block. The syllables go in a `w:` line (`abcLyrics`). abcjs gives every note a lyric slot, tied and slurred ones too, so those get `*` and `_`. A syllable that continues its word ends in `-` and takes a space before `*` or `_`, because `*-பர்` would shift the rest of the line. abcjs is about 145 kB gzipped. It is imported only when a song with music is on the screen, and the size check gives it its own budget (`NOTATION_LIMIT`, 170 kB), as it does the map engine.

**Player** (`player.ts`, `SongPlayer.svelte`). It shows the key and time signature, and plays from middle C, with the lengths in quarter notes at the tempo's ♩ per minute. Web Audio plays a soft voice-like tone with vibrato. The order is the pallavi, the anupallavi (once), then each stanza, with the pallavi again after the anupallavi and after each stanza (this can be turned off). The tempo can be set to 0.8×, 1× or 1.2×. The note being sung is lit on the staff, read from the AudioContext's clock. The player is a guide to the tune, not a performance.

**Downloads** (`export.ts`, loaded on the first download; added 21 Dec 2026). Under the player, in the workshop, the music editor's preview and "Sing this psalm", the melody can be saved as WAV or MIDI. Both are made in the browser from the sections the player plays, at the tempo and with the pallavi repeats chosen there. They keep strictly to the beat, without the player's breath between sections. The WAV is the melody alone, 44.1 kHz mono (about 5 MB a minute), for tools that take a recorded tune. The MIDI file has the tempo, the time signature, a marker for each section and the syllables as lyric events in UTF-8, for music software.

## 5. Pages

- **`/psalms/workshop`** (`ssr = false`, signed in). Lists every song, with filter chips by stage and a count of open comments. Poets see "New song": a psalm picker showing Tamil titles, and a title field.
- **`/psalms/workshop/{id}`**: the title, the poet and composer, and the stage bar (with "approved" once a moderator has approved), then four tabs. The tab is kept in the address (`#lyrics`); without one, the song's poet starts on Lyrics, its composer (or any composer while it has none) on Music, and everyone else on Review. Every tab stays mounted, so unsaved work survives switching tabs, and leaving the page with unsaved changes asks first. Tabs since 23 Dec 2026:
  - **Psalm** (`PsalmText.svelte`): the psalm verse by verse, in the reader's Tamil version with the English under each verse, and a link to the reader.
  - **Lyrics**: for the song's poet (or a moderator), while the song is in the draft or the review, the `LyricsEditor` with a Save button, and the thread of each part under its text. The version picker shows any saved version read-only, and "Compare with v(n−1)" shows a word diff. Others see the lyrics with their threads. The general thread is at the top.
  - **Music**: for the song's composer, the `MusicEditor` with a Save button and the music's thread; others see the player and the staff. The version picker shows older music.
  - **Review**: the stage's note, the approval ("Approved by … · date", or not yet), open comments, and the actions the caller may take: send to the final review, **Approve**, **Publish** (greyed out until approved), send back or unpublish. Below is the whole song as saved, with the player and every thread, and the song's history.
- **Editors.**
  - `LyricsEditor`: the pallavi, the anupallavi and the stanzas (add, move, remove), with a syllable count beside each line. Save is enabled when something has changed; the tab shows a dot while there are unsaved changes.
  - `MusicEditor`: key, time signature and tempo, the ABC note lines and their help panel, and a live preview with the player and the fit warnings. Save works as in the lyrics.
- The workshop is linked from /mod (the "Songs" tab), from /mod → Roles, and from under "Sing this psalm" for signed-in users.

## 6. Comments

Threads hang on the whole song, the pallavi, the anupallavi, a stanza, or the music. Each comment shows:
- the lyrics or music version it was written on (red when that is no longer the current version)
- the stage it was written in
- whether it is resolved, and by whom

Open threads expand by themselves. Resolved threads collapse behind "Show n resolved".

## 7. On the Psalms explorer

`SingPsalm.svelte` asks for the psalm's published songs with a plain PostgREST call (`publishedSongs`, no supabase-js), and caches the answer per psalm. When there are songs, chips for **English** and **தமிழ்** appear. The Tamil chip is chosen by default when the interface is Tamil. The Tamil view (`TamilSongs.svelte`, loaded lazily) shows:
- a chip for each song, when the psalm has several
- the key and time signature, with the player
- the lyrics on the staff
- the credits (words, music, CC BY 4.0)

/licences mentions the songs.

## 8. Not done / next

- The Android app does not show the Tamil songs yet. It would read `published_psalm_songs` and draw the same sheet, and the parser would need porting to Kotlin.
- Published songs are not in the `study.psalms` pack or the static content. They are read live from Supabase.
- No notifications. Poets and composers find new comments from the open-comment counts on the list page.
- No Carnatic notation (removed on 23 Dec 2026), and no audio recordings (track B, keerthanai, stays a separate milestone).
- Western notation is one melody line. There is no harmony, no second voice and no chord symbols; a chord plays only its top note.
- The lyrics diff is word by word. A changed line break shows as a joined line.
