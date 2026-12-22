<script lang="ts">
	// The song workshop's list (docs/feature_psalm_songs.md §5): every Tamil psalm song
	// in progress, by stage, and "New song" for poets.
	import { onMount } from 'svelte';
	import { goto } from '$app/navigation';
	import { settings } from '$lib/settings/store.svelte';
	import { loadPsalmsIndex } from '$lib/psalms/load';
	import type { PsalmRow } from '$lib/psalms/types';
	import { profile } from '$lib/personal/repo';
	import { listSongs, mySongRoles, startSong, STAGES, stageName, type SongRole, type SongRow, type Stage } from '$lib/psalms/songs/repo';

	const ta = $derived(settings.value.uiLang === 'ta');
	let songs = $state<SongRow[]>([]);
	let roles = $state<SongRole[]>([]);
	let psalms = $state<PsalmRow[]>([]);
	let filter = $state<Stage | 'all'>('all');
	let loading = $state(true);
	let err = $state('');
	let noName = $state(false);

	let creating = $state(false);
	let psalm = $state(23);
	let title = $state('');
	let busy = $state(false);

	onMount(async () => {
		try {
			const [s, r] = await Promise.all([listSongs(), mySongRoles()]);
			songs = s;
			roles = r;
			if (r.length) profile().then((p) => (noName = !!p && !p.display_name?.trim())).catch(() => {});
		} catch (e) {
			err = (e as Error).message;
		} finally {
			loading = false;
		}
		loadPsalmsIndex(fetch).then((i) => (psalms = i.psalms)).catch(() => {});
	});

	const shown = $derived(filter === 'all' ? songs : songs.filter((s) => s.stage === filter));
	const count = (st: Stage) => songs.filter((s) => s.stage === st).length;
	const psalmTitle = (n: number) => psalms.find((p) => p[0] === n)?.[ta ? 4 : 5] ?? '';
	const isPoet = $derived(roles.includes('poet'));

	async function create(e: Event) {
		e.preventDefault();
		busy = true;
		err = '';
		try {
			const id = await startSong(psalm, title.trim());
			await goto(`/psalms/workshop/${id}`);
		} catch (e2) {
			err = (e2 as Error).message;
		} finally {
			busy = false;
		}
	}
	const when = (s: string) => new Date(s).toLocaleDateString(ta ? 'ta-IN' : 'en-GB', { day: 'numeric', month: 'short', year: 'numeric' });
	const roleName: Record<SongRole, [string, string]> = {
		poet: ['poet', 'கவிஞர்'],
		composer: ['composer', 'இசையமைப்பாளர்'],
		reviewer: ['reviewer', 'மதிப்பாய்வாளர்'],
		moderator: ['moderator', 'மதிப்பீட்டாளர்']
	};
</script>

<svelte:head><title>{ta ? 'சங்கீதப் பாடல் பட்டறை' : 'Psalm song workshop'} · Tamil Scripture</title></svelte:head>

<div class="wrap">
	<p class="kicker"><a href="/psalms">{ta ? 'சங்கீதங்கள்' : 'Psalms'}</a> ›</p>
	<h1 lang={ta ? 'ta' : 'en'}>{ta ? 'சங்கீதப் பாடல் பட்டறை' : 'Psalm song workshop'}</h1>
	<p class="intro" lang={ta ? 'ta' : 'en'}>
		{ta
			? 'கவிஞர்கள் சங்கீதங்களுக்குத் தமிழ்ப் பாடல் வரிகளை எழுதுகிறார்கள், இசையமைப்பாளர்கள் இசை அமைக்கிறார்கள், மதிப்பாய்வாளர்கள் வரிகளையும் இறையியலையும் பார்க்கிறார்கள், எல்லாரும் ஒரே வரைவில் சேர்ந்து. பின் ஒரு இறுதி மதிப்பாய்வு; வெளியிடப்பட்ட பாடல்கள் “பாடுங்கள்” பகுதியில் தோன்றும்.'
			: 'Poets write Tamil lyrics for the psalms, composers set them to music and reviewers check the words and the theology, all together in one draft. Then comes one final review; published songs appear under “Sing this psalm”.'}
	</p>
	{#if roles.length}
		<p class="roles" lang={ta ? 'ta' : 'en'}>{ta ? 'உங்கள் பங்கு:' : 'Your roles:'} {roles.map((r) => roleName[r][ta ? 1 : 0]).join(', ')}</p>
		{#if noName}
			<p class="noname" lang={ta ? 'ta' : 'en'}>{ta ? 'மற்றவர்கள் உங்களை ஒரு எண்ணாகப் பார்க்கிறார்கள்.' : 'Others see you as a number.'} <a href="/me/account">{ta ? 'உங்கள் பெயரைச் சேர்க்கவும்' : 'Add your name'}</a></p>
		{/if}
	{/if}

	{#if isPoet}
		{#if creating}
			<form class="new" onsubmit={create}>
				<label><span>{ta ? 'சங்கீதம்' : 'Psalm'}</span>
					<select bind:value={psalm}>
						{#each Array.from({ length: 150 }, (_, i) => i + 1) as n (n)}
							<option value={n}>{n}{psalmTitle(n) ? ` · ${psalmTitle(n)}` : ''}</option>
						{/each}
					</select>
				</label>
				<label class="grow"><span>{ta ? 'பாடலின் தலைப்பு (முதல் வரி)' : 'Song title (its first line)'}</span>
					<input bind:value={title} required maxlength="200" lang="ta" placeholder="கர்த்தர் என் மேய்ப்பராயிருக்கிறார்" />
				</label>
				<p class="lic" lang={ta ? 'ta' : 'en'}>{ta ? 'வெளியிடப்படும் பாடல்கள் உங்கள் பெயருடன் CC BY 4.0 உரிமத்தில் பகிரப்படும்.' : 'Published songs are shared under CC BY 4.0, with your name.'}</p>
				<div class="acts">
					<button type="submit" class="primary" disabled={busy || !title.trim()}>{ta ? 'தொடங்கு' : 'Start'}</button>
					<button type="button" onclick={() => (creating = false)}>{ta ? 'ரத்து' : 'Cancel'}</button>
				</div>
			</form>
		{:else}
			<button type="button" class="primary" onclick={() => (creating = true)}>+ {ta ? 'புதிய பாடல்' : 'New song'}</button>
		{/if}
	{/if}

	<div class="filters" role="group" aria-label={ta ? 'நிலை' : 'Stage'}>
		<button type="button" class:on={filter === 'all'} aria-pressed={filter === 'all'} onclick={() => (filter = 'all')}>{ta ? 'எல்லாம்' : 'All'} <span>{songs.length}</span></button>
		{#each STAGES as st (st)}
			<button type="button" class:on={filter === st} aria-pressed={filter === st} onclick={() => (filter = st)} lang={ta ? 'ta' : 'en'}>{stageName(st, ta)} <span>{count(st)}</span></button>
		{/each}
	</div>

	{#if err}<p class="err" role="alert">{err}</p>{/if}
	{#if loading}
		<p class="muted">…</p>
	{:else if !shown.length}
		<p class="muted" lang={ta ? 'ta' : 'en'}>{ta ? 'இங்கே இன்னும் பாடல்கள் இல்லை.' : 'No songs here yet.'}</p>
	{:else}
		<ul class="list">
			{#each shown as s (s.id)}
				<li>
					<a href="/psalms/workshop/{s.id}">
						<span class="n">{s.psalm}</span>
						<span class="main">
							<span class="title" lang="ta">{s.title}</span>
							<span class="sub" lang={ta ? 'ta' : 'en'}>
								{ta ? 'கவிஞர்' : 'Poet'}: {s.poet_name}{#if s.composer_name}{' · '}{ta ? 'இசை' : 'Music'}: {s.composer_name}{/if}
								· {when(s.updated_at)}
							</span>
						</span>
						<span class="stage stage-{s.stage}" lang={ta ? 'ta' : 'en'}>{stageName(s.stage, ta)}</span>
						{#if s.open_comments}<span class="open" title={ta ? 'திறந்த கருத்துகள்' : 'Open comments'}>💬 {s.open_comments}</span>{/if}
					</a>
				</li>
			{/each}
		</ul>
	{/if}
</div>

<style>
	.wrap { max-width: 56rem; margin: 0 auto; }
	.kicker { margin: 0; font-size: 0.85rem; }
	.kicker a { color: var(--muted); }
	h1 { font-size: 1.6rem; margin: 0.2rem 0 0.5rem; }
	[lang='ta'] { font-family: var(--tamil); }
	.intro { color: var(--ink-2, var(--muted)); max-width: 44rem; line-height: 1.6; margin: 0 0 0.6rem; }
	.roles { font-size: 0.85rem; color: var(--muted); margin: 0 0 1rem; }
	.noname { font-size: 0.9rem; margin: -0.6rem 0 1rem; padding: 0.5rem 0.8rem; border-left: 3px solid var(--accent); background: var(--surface); }
	button { font: inherit; font-size: 0.88rem; font-weight: 600; padding: 0.45rem 1rem; border-radius: 999px; border: 1px solid var(--line); background: var(--surface); color: inherit; cursor: pointer; min-height: 40px; }
	button:disabled { opacity: 0.5; }
	.primary { background: var(--ink); color: var(--surface); border-color: var(--ink); }
	.new { display: flex; flex-wrap: wrap; gap: 0.7rem; align-items: end; padding: 1rem; border: 1px solid var(--line); border-radius: var(--r); background: var(--surface); }
	.new label { display: grid; gap: 0.25rem; }
	.new label.grow { flex: 1; min-width: 16rem; }
	.new label span { font-size: 0.72rem; font-weight: 700; color: var(--muted); }
	select, input { font: inherit; padding: 0.5rem 0.7rem; border: 1px solid var(--line); border-radius: var(--r-s); background: var(--surface); color: inherit; min-height: 42px; max-width: 22rem; }
	input { max-width: none; }
	.acts { display: flex; gap: 0.4rem; }
	.lic { flex-basis: 100%; margin: 0; font-size: 0.78rem; color: var(--muted); }
	.filters { display: flex; flex-wrap: wrap; gap: 0.35rem; margin: 1.4rem 0 0.8rem; }
	.filters button { font-size: 0.82rem; padding: 0.3rem 0.8rem; min-height: 36px; }
	.filters button span { color: var(--muted); font-weight: 500; margin-left: 0.2rem; }
	.filters button.on { background: var(--accent); border-color: var(--accent); color: var(--on-accent); }
	.filters button.on span { color: inherit; }
	.list { list-style: none; padding: 0; margin: 0; display: flex; flex-direction: column; gap: 0.4rem; }
	.list a { display: flex; gap: 0.9rem; align-items: center; padding: 0.7rem 0.9rem; border: 1px solid var(--line); border-radius: var(--r); background: var(--surface); text-decoration: none; color: inherit; }
	.list a:hover { border-color: var(--accent); }
	.n { font-size: 1.3rem; font-weight: 700; color: var(--accent); min-width: 2.4rem; text-align: right; font-variant-numeric: tabular-nums; }
	.main { flex: 1; display: flex; flex-direction: column; gap: 0.1rem; min-width: 0; }
	.title { font-weight: 600; font-size: 1.02rem; }
	.sub { font-size: 0.78rem; color: var(--muted); }
	.stage { font-size: 0.75rem; font-weight: 700; padding: 0.15rem 0.6rem; border-radius: 999px; background: var(--surface-3); white-space: nowrap; }
	.stage-published { background: var(--good-soft); color: var(--good); }
	.stage-review { background: var(--accent-soft); color: var(--accent); }
	.open { font-size: 0.8rem; color: var(--amber); white-space: nowrap; }
	.muted { color: var(--muted); }
	.err { color: var(--bad); }
</style>
