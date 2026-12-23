<script lang="ts">
	// One Tamil psalm song in the workshop (docs/feature_psalm_songs.md §5): the stage
	// bar, then four tabs. Psalm shows the psalm's verses; Lyrics is the poet's
	// editor (or the lyrics at any saved version) with a comment thread on every
	// part; Music is the composer's editor (or the music at any version); Review
	// shows the whole song with every thread, the stage's actions (send to final
	// review, approve, publish, send back) and the song's history. Every tab stays
	// mounted, so unsaved work survives switching tabs.
	import { page } from '$app/state';
	import { beforeNavigate, replaceState } from '$app/navigation';
	import { settings } from '$lib/settings/store.svelte';
	import { diffWords } from '$lib/community/diff';
	import {
		approve, getSong, publish, retitleSong, saveLyrics, saveMusic, sendBack, submitForReview,
		STAGES, stageName as nameOf, type SongDetail, type Stage
	} from '$lib/psalms/songs/repo';
	import type { Lyrics, Music } from '$lib/psalms/songs/syllables';
	import SongSheet from '$lib/psalms/songs/SongSheet.svelte';
	import SongPlayer from '$lib/psalms/songs/SongPlayer.svelte';
	import Thread from '$lib/psalms/songs/Thread.svelte';
	import LyricsEditor from '$lib/psalms/songs/LyricsEditor.svelte';
	import MusicEditor from '$lib/psalms/songs/MusicEditor.svelte';
	import PsalmText from '$lib/psalms/songs/PsalmText.svelte';

	type Tab = 'psalm' | 'lyrics' | 'music' | 'review';
	const TABS: Tab[] = ['psalm', 'lyrics', 'music', 'review'];

	const ta = $derived(settings.value.uiLang === 'ta');
	const L = $derived(ta ? 'ta' : 'en');
	const id = $derived(page.params.id!);

	let detail = $state<SongDetail | null>(null);
	let missing = $state(false);
	let err = $state('');
	let tab = $state<Tab | null>(null);
	let seen = $state<Set<Tab>>(new Set());
	let lyricsN = $state<number | null>(null);
	let musicN = $state<number | null>(null);
	let compare = $state(false);
	let lyricsDirty = $state(false);
	let musicDirty = $state(false);
	let renaming = $state(false);
	let newTitle = $state('');
	let action = $state<'submit' | 'approve' | 'publish' | 'back' | null>(null);
	let actionNote = $state('');
	let backTo = $state<Stage>('draft');
	let busy = $state(false);
	let placeMusic = $state<{ block: string; line: number; cell: number } | null>(null);
	let placeReview = $state<{ block: string; line: number; cell: number } | null>(null);

	async function load() {
		try {
			const d = await getSong(id);
			if (!d) { missing = true; return; }
			const followLyrics = lyricsN === null || lyricsN === detail?.song.lyrics_version;
			const followMusic = musicN === null || musicN === detail?.song.music_version;
			detail = d;
			if (followLyrics) lyricsN = d.song.lyrics_version;
			if (followMusic) musicN = d.song.music_version;
			if (!tab) show(firstTab(d));
		} catch (e) {
			err = (e as Error).message;
		}
	}
	$effect(() => {
		void id;
		lyricsN = null;
		musicN = null;
		tab = null;
		load();
	});

	/** The tab in the address (#lyrics), else the one the reader works in. */
	function firstTab(d: SongDetail): Tab {
		const h = page.url.hash.slice(1) as Tab;
		if (TABS.includes(h)) return h;
		const me = d.me.id;
		if (d.song.stage !== 'published') {
			if (d.song.poet === me) return 'lyrics';
			if (d.song.composer === me || (!d.song.composer && d.me.roles.includes('composer'))) return 'music';
		}
		return 'review';
	}
	function show(t: Tab) {
		tab = t;
		seen = new Set([...seen, t]);
		replaceState(`#${t}`, {});
	}

	const song = $derived(detail?.song);
	const roles = $derived(detail?.me.roles ?? []);
	const isMod = $derived(roles.includes('moderator'));
	const meId = $derived(detail?.me.id);
	const stageNo = $derived(song ? STAGES.indexOf(song.stage) : 0);
	const versionsOf = (k: 'lyrics' | 'music') => detail?.versions.filter((v) => v.kind === k) ?? [];
	const lyricsV = $derived(versionsOf('lyrics').find((v) => v.n === lyricsN));
	const prevLyricsV = $derived(versionsOf('lyrics').find((v) => v.n === (lyricsN ?? 0) - 1));
	const musicV = $derived(versionsOf('music').find((v) => v.n === musicN));
	const lyrics = $derived(lyricsV?.body as Lyrics | undefined);
	const music = $derived(musicV?.body as Music | undefined);
	const latestLyrics = $derived(versionsOf('lyrics').at(-1)?.body as Lyrics | undefined);
	const latestMusic = $derived(versionsOf('music').at(-1)?.body as Music | undefined);
	const openCount = $derived(detail?.comments.filter((c) => !c.parent_id && !c.resolved && !c.deleted).length ?? 0);

	const working = $derived(!!song && (song.stage === 'draft' || song.stage === 'review'));
	const canEditLyrics = $derived(!!song && working && (song.poet === meId || isMod));
	const canEditMusic = $derived(!!song && working && !!song.lyrics_version && roles.includes('composer') && (!song.composer || song.composer === meId || isMod));
	const atLatestLyrics = $derived(lyricsN === song?.lyrics_version && !compare);
	const atLatestMusic = $derived(musicN === song?.music_version);
	const canSubmit = $derived(!!song && song.stage === 'draft' && (song.poet === meId || song.composer === meId || roles.includes('reviewer') || isMod));
	const approved = $derived(!!song?.approved_at);
	const canApprove = $derived(!!song && song.stage === 'review' && isMod && !approved);
	const canPublish = $derived(!!song && song.stage === 'review' && isMod);
	const canSendBack = $derived(!!song && ((song.stage === 'review' && (roles.includes('reviewer') || isMod)) || (song.stage === 'published' && isMod)));
	const missingParts = $derived(!song ? [] : [!song.lyrics_version && (ta ? 'வரிகள்' : 'lyrics'), !song.music_version && (ta ? 'இசை' : 'music')].filter(Boolean) as string[]);

	const STAGE_HELP: Record<Stage, [string, string]> = {
		draft: ['The poet writes the lyrics and a composer sets the music, together. Reviewers read for the psalm’s meaning and sound doctrine and comment on each stanza. When there are lyrics and music and every comment is resolved, any of them sends the song to the final review.', 'கவிஞர் வரிகளை எழுத, இசையமைப்பாளர் இசை அமைக்க, இருவரும் சேர்ந்து உழைக்கிறார்கள். மதிப்பாய்வாளர்கள் சங்கீதத்தின் பொருளுக்கும் சரியான உபதேசத்துக்கும் ஏற்றதா எனப் பார்த்து ஒவ்வொரு சரணத்திலும் கருத்து சொல்கிறார்கள். வரிகளும் இசையும் இருந்து எல்லாக் கருத்துகளும் தீர்ந்ததும், இவர்களில் யாரும் பாடலை இறுதி மதிப்பாய்வுக்கு அனுப்பலாம்.'],
		review: ['The one review before publishing. Reviewers read and listen to the whole song; the poet and composer can still make small fixes. A reviewer sends it back to the draft for larger changes. A moderator approves the song as it stands, then publishes it to “Sing this psalm”; any change after the approval needs a new one.', 'வெளியிடுவதற்கு முன் ஒரே மதிப்பாய்வு. மதிப்பாய்வாளர்கள் முழுப் பாடலையும் படித்துக் கேட்கிறார்கள்; கவிஞரும் இசையமைப்பாளரும் சிறு திருத்தங்கள் செய்யலாம். பெரிய மாற்றங்களுக்கு மதிப்பாய்வாளர் வரைவுக்குத் திருப்பி அனுப்புகிறார். மதிப்பீட்டாளர் பாடலை உள்ளபடி ஒப்புதல் தந்து, பின் “பாடுங்கள்” பகுதியில் வெளியிடுகிறார்; ஒப்புதலுக்குப் பின் ஏதும் மாறினால் மீண்டும் ஒப்புதல் தேவை.'],
		published: ['The song is in “Sing this psalm” on the Psalms explorer. A moderator can take it down to change it.', 'பாடல் சங்கீதங்கள் பக்கத்தின் “பாடுங்கள்” பகுதியில் உள்ளது. மாற்ற வேண்டுமெனில் மதிப்பீட்டாளர் அதை நீக்கலாம்.']
	};

	async function doRename(e: Event) {
		e.preventDefault();
		await act(async () => { await retitleSong(id, newTitle); renaming = false; });
	}
	async function act(f: () => Promise<unknown>) {
		busy = true;
		err = '';
		try {
			await f();
			await load();
		} catch (e) {
			err = (e as Error).message;
		} finally {
			busy = false;
		}
	}
	async function doAction(e: Event) {
		e.preventDefault();
		const done = () => { action = null; actionNote = ''; };
		if (action === 'submit') await act(async () => { await submitForReview(id, actionNote); done(); });
		else if (action === 'approve') await act(async () => { await approve(id, actionNote); done(); });
		else if (action === 'publish') await act(async () => { await publish(id, actionNote); done(); });
		else if (action === 'back') await act(async () => { await sendBack(id, backTo, actionNote); done(); });
	}
	async function onSaveLyrics(l: Lyrics, note: string) {
		const n = await saveLyrics(id, l, note);
		lyricsN = n;
		await load();
	}
	async function onSaveMusic(m: Music, note: string) {
		const n = await saveMusic(id, m, note);
		musicN = n;
		await load();
	}

	// Unsaved lyrics or music: ask before leaving the page.
	const unsaved = $derived(lyricsDirty || musicDirty);
	const leaveText = $derived(ta ? 'சேமிக்காத மாற்றங்கள் உள்ளன. பக்கத்தை விட்டு வெளியேறவா?' : 'You have unsaved changes. Leave the page?');
	beforeNavigate((nav) => {
		if (unsaved && nav.type !== 'leave' && !confirm(leaveText)) nav.cancel();
	});
	function onBeforeUnload(e: BeforeUnloadEvent) {
		if (unsaved) e.preventDefault();
	}

	const when = (s: string) => new Date(s).toLocaleString(ta ? 'ta-IN' : 'en-GB', { dateStyle: 'medium', timeStyle: 'short' });
	const stageName = (s: string | null) => nameOf(s, ta);
	const eventText = (a: string) =>
		({
			create: ta ? 'பாடலைத் தொடங்கினார்' : 'started the song',
			lyrics: ta ? 'வரிகளைச் சேமித்தார்' : 'saved lyrics',
			music: ta ? 'இசையைச் சேமித்தார்' : 'saved music',
			submit: ta ? 'இறுதி மதிப்பாய்வுக்கு அனுப்பினார்' : 'sent to the final review',
			approve: ta ? 'ஒப்புதல் தந்தார்' : 'approved',
			send_back: ta ? 'திருப்பி அனுப்பினார்' : 'sent back',
			publish: ta ? 'வெளியிட்டார்' : 'published',
			unpublish: ta ? 'வெளியீட்டை நீக்கினார்' : 'unpublished',
			retitle: ta ? 'தலைப்பை மாற்றினார்' : 'renamed'
		})[a] ?? a;
	const tabName = (t: Tab) =>
		({ psalm: ta ? 'சங்கீதம்' : 'Psalm', lyrics: ta ? 'வரிகள்' : 'Lyrics', music: ta ? 'இசை' : 'Music', review: ta ? 'மதிப்பாய்வு' : 'Review' })[t];
	const earlier = $derived(STAGES.slice(0, Math.min(stageNo, 2)));
	$effect(() => {
		if (action === 'back' && !earlier.includes(backTo)) backTo = earlier[0] ?? 'draft';
	});

	/** Blocks of two lyric versions, paired for the word diff. */
	const diffBlocks = $derived.by(() => {
		if (!compare || !lyrics || !prevLyricsV) return [];
		const a = prevLyricsV.body as Lyrics;
		const out: { name: string; pieces: ReturnType<typeof diffWords> }[] = [];
		if (a.pallavi || lyrics.pallavi) out.push({ name: ta ? 'பல்லவி' : 'Pallavi', pieces: diffWords(a.pallavi ?? '', lyrics.pallavi ?? '') });
		if (a.anupallavi || lyrics.anupallavi) out.push({ name: ta ? 'அனுபல்லவி' : 'Anupallavi', pieces: diffWords(a.anupallavi ?? '', lyrics.anupallavi ?? '') });
		const n = Math.max(a.stanzas.length, lyrics.stanzas.length);
		for (let i = 0; i < n; i++) out.push({ name: ta ? `சரணம் ${i + 1}` : `Stanza ${i + 1}`, pieces: diffWords(a.stanzas[i] ?? '', lyrics.stanzas[i] ?? '') });
		return out;
	});
</script>

<svelte:window onbeforeunload={onBeforeUnload} />
<svelte:head><title>{song ? `${song.title} · ${ta ? 'சங்கீதம்' : 'Psalm'} ${song.psalm}` : ta ? 'பாடல்' : 'Song'} · Tamil Scripture</title></svelte:head>

{#snippet thread(anchor: string)}
	<Thread detail={detail!} {anchor} {ta} onchange={load} />
{/snippet}

<div class="wrap">
	<p class="kicker"><a href="/psalms/workshop" lang={L}>‹ {ta ? 'பாடல் பட்டறை' : 'Song workshop'}</a></p>

	{#if missing}
		<p class="muted" lang={L}>{ta ? 'இந்தப் பாடல் இல்லை.' : 'There is no such song.'}</p>
	{:else if !detail || !song}
		{#if err}<p class="err">{err}</p>{:else}<p class="muted">…</p>{/if}
	{:else}
		<header class="head">
			<a class="n" href="/psalms#{song.psalm}" title={ta ? 'சங்கீதம்' : 'Psalm'}>{song.psalm}</a>
			<div class="titles">
				{#if renaming}
					<form class="rename" onsubmit={doRename}>
						<input bind:value={newTitle} maxlength="200" lang="ta" required />
						<button type="submit" disabled={busy}>{ta ? 'சேமி' : 'Save'}</button>
						<button type="button" onclick={() => (renaming = false)}>{ta ? 'ரத்து' : 'Cancel'}</button>
					</form>
				{:else}
					<h1 lang="ta">{song.title}
						{#if (song.poet === meId || isMod) && song.stage !== 'published'}
							<button type="button" class="tiny" onclick={() => { renaming = true; newTitle = song!.title; }} aria-label={ta ? 'தலைப்பை மாற்று' : 'Rename'}>✎</button>
						{/if}
					</h1>
				{/if}
				<p class="people" lang={L}>
					{ta ? 'சங்கீதம்' : 'Psalm'} {song.psalm} · {ta ? 'கவிஞர்' : 'Poet'}: <b>{song.poet_name}</b>
					· {ta ? 'இசை' : 'Composer'}: <b>{song.composer_name ?? (ta ? 'இன்னும் இல்லை' : 'not yet')}</b>
				</p>
			</div>
		</header>

		<ol class="stages" aria-label={ta ? 'நிலைகள்' : 'Stages'}>
			{#each STAGES as st, i (st)}
				<li class:done={i < stageNo} class:now={i === stageNo} aria-current={i === stageNo ? 'step' : undefined} lang={L}>
					<span class="dot">{i < stageNo ? '✓' : i + 1}</span>{stageName(st)}{#if st === 'review' && song.stage === 'review' && approved}<span class="ok"> · {ta ? 'ஒப்புதல் பெற்றது' : 'approved'}</span>{/if}
				</li>
			{/each}
		</ol>

		{#if err && tab !== 'review'}<p class="err" role="alert">{err}</p>{/if}

		<div class="tabs" role="tablist" aria-label={ta ? 'பாடல்' : 'Song'}>
			{#each TABS as t (t)}
				<button type="button" role="tab" id="tab-{t}" aria-controls="panel-{t}" aria-selected={tab === t} onclick={() => show(t)} lang={L}>
					{tabName(t)}
					{#if (t === 'lyrics' && lyricsDirty) || (t === 'music' && musicDirty)}<span class="dirty" title={ta ? 'சேமிக்காத மாற்றங்கள்' : 'Unsaved changes'}>●</span>{/if}
					{#if t === 'review' && openCount}<span class="count">{openCount}</span>{/if}
				</button>
			{/each}
		</div>

		<!-- Psalm -->
		<div class="card" role="tabpanel" id="panel-psalm" aria-labelledby="tab-psalm" hidden={tab !== 'psalm'}>
			{#if seen.has('psalm')}<PsalmText psalm={song.psalm} {ta} />{/if}
		</div>

		<!-- Lyrics -->
		<div class="card" role="tabpanel" id="panel-lyrics" aria-labelledby="tab-lyrics" hidden={tab !== 'lyrics'}>
			<div class="bar">
				<h2 lang={L}>{ta ? 'பாடல் வரிகள்' : 'Lyrics'}</h2>
				{#if versionsOf('lyrics').length}
					<label class="ver"><span lang={L}>{ta ? 'பதிப்பு' : 'Version'}</span>
						<select bind:value={lyricsN}>
							{#each versionsOf('lyrics').toReversed() as v (v.n)}<option value={v.n}>v{v.n} · {v.author_name} · {when(v.created_at)}{v.n === song.lyrics_version ? (ta ? ' (இப்போது)' : ' (current)') : ''}</option>{/each}
						</select>
					</label>
					{#if prevLyricsV}
						<label class="chk"><input type="checkbox" bind:checked={compare} /> <span lang={L}>{ta ? `v${prevLyricsV.n} உடன் ஒப்பிடு` : `Compare with v${prevLyricsV.n}`}</span></label>
					{/if}
				{/if}
			</div>
			{#if lyricsV?.note && !(canEditLyrics && atLatestLyrics)}<p class="vnote" lang="ta">“{lyricsV.note}”</p>{/if}
			{@render thread('general')}

			{#if canEditLyrics}
				<div hidden={!atLatestLyrics}>
					{#key song.id}
						<LyricsEditor initial={latestLyrics ?? null} {ta} bind:dirty={lyricsDirty} onsave={onSaveLyrics} after={thread} />
					{/key}
				</div>
			{/if}
			{#if !(canEditLyrics && atLatestLyrics)}
				{#if !lyrics}
					<p class="muted" lang={L}>{ta ? 'கவிஞர் இன்னும் வரிகளை எழுதவில்லை.' : 'The poet has not written the lyrics yet.'}</p>
				{:else if compare && diffBlocks.length}
					<div class="diff">
						{#each diffBlocks as b (b.name)}
							<h4 lang={L}>{b.name}</h4>
							<p lang="ta">{#each b.pieces as p, i (i)}{#if p.op === 'same'}{p.text}{:else if p.op === 'add'}<ins>{p.text}</ins>{:else}<del>{p.text}</del>{/if}{/each}</p>
						{/each}
					</div>
				{:else}
					<SongSheet {lyrics} music={null} {ta} after={thread} />
				{/if}
			{/if}
		</div>

		<!-- Music -->
		<div class="card" role="tabpanel" id="panel-music" aria-labelledby="tab-music" hidden={tab !== 'music'}>
			<div class="bar">
				<h2 lang={L}>{ta ? 'இசை' : 'Music'}</h2>
				{#if versionsOf('music').length}
					<label class="ver"><span lang={L}>{ta ? 'பதிப்பு' : 'Version'}</span>
						<select bind:value={musicN}>
							{#each versionsOf('music').toReversed() as v (v.n)}<option value={v.n}>v{v.n} · {v.author_name} · {when(v.created_at)}{v.n === song.music_version ? (ta ? ' (இப்போது)' : ' (current)') : ''}</option>{/each}
						</select>
					</label>
				{/if}
			</div>
			{#if !latestLyrics}
				<p class="muted" lang={L}>{ta ? 'கவிஞர் வரிகளை எழுதிய பின் இசை அமைக்கலாம்.' : 'The music is set once the poet has written the lyrics.'}</p>
			{:else}
				{#if musicV?.note && !(canEditMusic && atLatestMusic)}<p class="vnote" lang="ta">“{musicV.note}”</p>{/if}
				{@render thread('music')}
				{#if canEditMusic}
					<div hidden={!atLatestMusic}>
						{#key song.id}
							<MusicEditor initial={latestMusic ?? null} lyrics={latestLyrics} title={song.title} {ta} bind:dirty={musicDirty} onsave={onSaveMusic} />
						{/key}
					</div>
				{/if}
				{#if !(canEditMusic && atLatestMusic)}
					{#if music}
						<div class="music">
							<SongPlayer lyrics={latestLyrics} {music} title={song.title} {ta} bind:place={placeMusic} />
							{#if music.notes}<p class="vnote">{music.notes}</p>{/if}
						</div>
						<SongSheet lyrics={latestLyrics} {music} {ta} place={placeMusic} showFit={song.stage !== 'published'} />
					{:else}
						<p class="muted" lang={L}>
							{#if song.composer && roles.includes('composer') && song.composer !== meId}
								{ta ? `${song.composer_name} இந்தப் பாடலுக்கு இசை அமைக்கிறார்.` : `${song.composer_name} is setting this song.`}
							{:else}
								{ta ? 'இன்னும் இசை அமைக்கப்படவில்லை.' : 'The music has not been set yet.'}
							{/if}
						</p>
					{/if}
				{/if}
			{/if}
		</div>

		<!-- Review -->
		<div class="card" role="tabpanel" id="panel-review" aria-labelledby="tab-review" hidden={tab !== 'review'}>
			<div class="panel" lang={L}>
				<p class="help">{STAGE_HELP[song.stage][ta ? 1 : 0]}</p>
				{#if song.stage === 'review'}
					<p class="status" class:good={approved}>
						{#if approved}
							✓ {ta ? `${song.approved_by_name} ஒப்புதல் தந்தார் · ${when(song.approved_at!)}` : `Approved by ${song.approved_by_name} · ${when(song.approved_at!)}`}
						{:else}
							{ta ? 'இன்னும் ஒப்புதல் இல்லை.' : 'Not approved yet.'}
						{/if}
					</p>
				{/if}
				{#if openCount}
					<p class="open">💬 {ta ? `${openCount} கருத்துகள் தீர்க்கப்பட வேண்டும்.` : `${openCount} open ${openCount === 1 ? 'comment needs' : 'comments need'} resolving first.`}</p>
				{/if}
				{#if song.stage === 'draft' && missingParts.length}
					<p class="open">{ta ? `இறுதி மதிப்பாய்வுக்கு முன் தேவை: ${missingParts.join(', ')}.` : `Before the final review the song needs ${missingParts.join(' and ')}.`}</p>
				{/if}
				{#if unsaved}
					<p class="open">{ta ? 'சேமிக்காத மாற்றங்கள் உள்ளன; மதிப்பாய்வு சேமித்த பதிப்பைப் பார்க்கிறது.' : 'You have unsaved changes; the review sees the saved version.'}</p>
				{/if}
				<div class="acts">
					{#if canSubmit}
						<button type="button" class="primary" disabled={missingParts.length > 0 || openCount > 0} onclick={() => { action = 'submit'; actionNote = ''; }}>{ta ? 'இறுதி மதிப்பாய்வுக்கு அனுப்பு' : 'Send to final review'}</button>
					{/if}
					{#if canApprove}
						<button type="button" class="primary" disabled={openCount > 0} onclick={() => { action = 'approve'; actionNote = ''; }}>✓ {ta ? 'ஒப்புதல் தா' : 'Approve'}</button>
					{/if}
					{#if canPublish}
						<button type="button" class="primary" disabled={!approved || openCount > 0} title={approved ? '' : ta ? 'முதலில் ஒப்புதல் தேவை' : 'Approve the song first'} onclick={() => { action = 'publish'; actionNote = ''; }}>{ta ? 'வெளியிடு' : 'Publish'}</button>
					{/if}
					{#if canSendBack}
						<button type="button" onclick={() => { action = 'back'; actionNote = ''; }}>{song.stage === 'published' ? (ta ? 'வெளியீட்டை நீக்கு' : 'Unpublish') : ta ? 'திருப்பி அனுப்பு' : 'Send back'}</button>
					{/if}
				</div>
				{#if action}
					<form class="action" onsubmit={doAction}>
						{#if action === 'back' && earlier.length > 1}
							<label><span>{ta ? 'எந்த நிலைக்கு' : 'Back to'}</span>
								<select bind:value={backTo}>{#each earlier as st (st)}<option value={st}>{stageName(st)}</option>{/each}</select>
							</label>
						{/if}
						<label class="grow"><span>{action === 'back' ? (ta ? 'காரணம் (தேவை)' : 'Reason (required)') : ta ? 'குறிப்பு (விருப்பம்)' : 'Note (optional)'}</span>
							<input bind:value={actionNote} maxlength="1000" required={action === 'back'} />
						</label>
						<button type="submit" class="primary" disabled={busy}>
							{action === 'approve' ? (ta ? 'ஒப்புதல் தா' : 'Approve') : action === 'publish' ? (ta ? 'வெளியிடு' : 'Publish') : ta ? 'உறுதிசெய்' : 'Confirm'}
						</button>
						<button type="button" onclick={() => (action = null)}>{ta ? 'ரத்து' : 'Cancel'}</button>
					</form>
				{/if}
				{#if err}<p class="err" role="alert">{err}</p>{/if}
			</div>

			{@render thread('general')}
			{#if !latestLyrics}
				<p class="muted" lang={L}>{ta ? 'கவிஞர் இன்னும் வரிகளை எழுதவில்லை.' : 'The poet has not written the lyrics yet.'}</p>
			{:else}
				{#if latestMusic}
					<div class="music">
						<SongPlayer lyrics={latestLyrics} music={latestMusic} title={song.title} {ta} bind:place={placeReview} />
						{#if latestMusic.notes}<p class="vnote">{latestMusic.notes}</p>{/if}
						{@render thread('music')}
					</div>
				{/if}
				<SongSheet lyrics={latestLyrics} music={latestMusic ?? null} {ta} place={placeReview} showFit={!!latestMusic && song.stage !== 'published'} after={thread} />
			{/if}

			<h3 lang={L}>{ta ? 'வரலாறு' : 'History'}</h3>
			<ol class="events">
				{#each detail.events.toReversed() as e, i (i)}
					<li lang={L}>
						<span class="when">{when(e.at)}</span>
						<b>{e.actor_name}</b> {eventText(e.action)}
						{#if e.from_stage !== e.to_stage && e.to_stage}<span class="tag">{stageName(e.from_stage)} → {stageName(e.to_stage)}</span>{/if}
						{#if e.note}<span class="note" lang="ta">“{e.note}”</span>{/if}
					</li>
				{/each}
			</ol>
		</div>
	{/if}
</div>

<style>
	.wrap { max-width: 60rem; margin: 0 auto; display: flex; flex-direction: column; gap: 1rem; }
	[lang='ta'] { font-family: var(--tamil); }
	[hidden] { display: none !important; }
	.kicker { margin: 0; font-size: 0.85rem; }
	.kicker a { color: var(--muted); }
	.head { display: flex; gap: 1rem; align-items: center; }
	.n { font-size: 2.6rem; font-weight: 700; color: var(--accent); text-decoration: none; line-height: 1; font-variant-numeric: tabular-nums; }
	.titles { min-width: 0; }
	h1 { font-size: 1.5rem; margin: 0; display: flex; gap: 0.5rem; align-items: center; }
	.people { margin: 0.2rem 0 0; font-size: 0.85rem; color: var(--muted); }
	.people b { color: var(--ink); font-weight: 600; }
	.rename { display: flex; gap: 0.4rem; flex-wrap: wrap; }
	.rename input { min-width: 18rem; }
	.stages { list-style: none; padding: 0; margin: 0; display: flex; flex-wrap: wrap; gap: 0.3rem; }
	.stages li { display: inline-flex; align-items: center; gap: 0.4rem; padding: 0.35rem 0.8rem 0.35rem 0.4rem; border-radius: 999px; background: var(--surface-3); color: var(--muted); font-size: 0.85rem; font-weight: 600; }
	.stages .dot { display: inline-grid; place-items: center; width: 1.5rem; height: 1.5rem; border-radius: 50%; background: var(--surface); font-size: 0.75rem; }
	.stages li.done { color: var(--good); background: var(--good-soft); }
	.stages li.now { background: var(--accent); color: var(--on-accent); }
	.stages li.now .dot { color: var(--accent); }
	.stages .ok { font-weight: 500; }
	.tabs { display: flex; gap: 0.2rem; border-bottom: 1px solid var(--line); overflow-x: auto; }
	.tabs button { border: 0; border-radius: 0; background: none; border-bottom: 2px solid transparent; padding: 0.55rem 1rem; color: var(--muted); display: inline-flex; gap: 0.35rem; align-items: center; }
	.tabs button[aria-selected='true'] { color: var(--ink); border-bottom-color: var(--accent); }
	.dirty { color: var(--amber); font-size: 0.6rem; }
	.count { font-size: 0.72rem; min-width: 1.2rem; padding: 0 0.3rem; border-radius: 999px; background: var(--amber); color: var(--surface); }
	.card { border: 1px solid var(--line); border-radius: var(--r); background: var(--surface); padding: 1rem 1.1rem 1.2rem; display: flex; flex-direction: column; gap: 0.9rem; }
	.panel { border-radius: var(--r-s); background: var(--surface-2); padding: 0.9rem 1rem; display: flex; flex-direction: column; gap: 0.6rem; }
	.help { margin: 0; color: var(--ink-2, var(--ink)); line-height: 1.55; }
	.status { margin: 0; font-weight: 600; font-size: 0.9rem; color: var(--muted); }
	.status.good { color: var(--good); }
	.open { margin: 0; color: var(--amber); font-weight: 600; font-size: 0.88rem; }
	.acts { display: flex; flex-wrap: wrap; gap: 0.5rem; }
	.action { display: flex; flex-wrap: wrap; gap: 0.6rem; align-items: end; padding-top: 0.4rem; border-top: 1px solid var(--line); }
	.action label { display: grid; gap: 0.2rem; }
	.action label.grow { flex: 1; min-width: 14rem; }
	.action label span, .ver span { font-size: 0.72rem; font-weight: 700; color: var(--muted); }
	button { font: inherit; font-size: 0.86rem; font-weight: 600; padding: 0.4rem 0.95rem; border-radius: 999px; border: 1px solid var(--line); background: var(--surface); color: inherit; cursor: pointer; min-height: 38px; }
	button:disabled { opacity: 0.45; cursor: not-allowed; }
	.primary { background: var(--ink); color: var(--surface); border-color: var(--ink); }
	.tiny { min-height: 28px; padding: 0 0.5rem; font-size: 0.8rem; border-color: transparent; color: var(--muted); }
	input, select { font: inherit; padding: 0.4rem 0.65rem; border: 1px solid var(--line); border-radius: var(--r-s); background: var(--surface); color: inherit; min-height: 38px; }
	h2 { margin: 0; font-size: 1.05rem; }
	h3 { margin: 0.6rem 0 0; font-size: 0.95rem; }
	.bar { display: flex; flex-wrap: wrap; gap: 0.6rem 1rem; align-items: end; }
	.bar h2 { margin-right: auto; }
	.ver { display: grid; gap: 0.15rem; }
	.ver select { font-size: 0.82rem; max-width: 20rem; }
	.chk { display: inline-flex; gap: 0.35rem; align-items: center; font-size: 0.85rem; min-height: 38px; }
	.vnote { margin: 0; font-size: 0.85rem; color: var(--muted); font-style: italic; white-space: pre-wrap; }
	.music { display: flex; flex-direction: column; gap: 0.6rem; padding: 0.8rem; border-radius: var(--r-s); background: var(--surface-2); }
	.diff h4 { margin: 0.8rem 0 0.2rem; font-size: 0.78rem; color: var(--muted); }
	.diff p { margin: 0; white-space: pre-wrap; line-height: 1.7; font-size: 1.02rem; }
	ins { background: var(--good-soft); color: var(--good); text-decoration: none; }
	del { background: var(--bad-soft); color: var(--bad); }
	.events { list-style: none; padding: 0; margin: 0; display: flex; flex-direction: column; gap: 0.55rem; }
	.events li { font-size: 0.9rem; display: flex; flex-wrap: wrap; gap: 0.3rem 0.5rem; align-items: baseline; }
	.when { font-size: 0.75rem; color: var(--muted); min-width: 10rem; }
	.tag { font-size: 0.72rem; padding: 0.05rem 0.5rem; border-radius: 999px; background: var(--surface-3); color: var(--muted); }
	.note { color: var(--muted); font-style: italic; }
	.muted { color: var(--muted); }
	.err { color: var(--bad); margin: 0; }
</style>
