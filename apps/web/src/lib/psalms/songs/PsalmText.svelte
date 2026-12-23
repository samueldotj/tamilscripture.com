<script lang="ts">
	// The psalm a song is written for, verse by verse (docs/feature_psalm_songs.md §5):
	// the reader's Tamil version, with the English beside each verse, so the poet
	// and reviewers can hold the lyrics against the text.
	import { onMount } from 'svelte';
	import { chapterUrl, defaultFor, findBook, findVersion } from '$lib/content/manifest';
	import { chapterCached, lastVerse, verseList } from '$lib/content/verses';
	import { settings } from '$lib/settings/store.svelte';

	let { psalm, ta }: { psalm: number; ta: boolean } = $props();

	const reader = $derived(findVersion(settings.value.version) ?? defaultFor('ta')!);
	const taV = $derived(reader.lang === 'ta' ? reader : defaultFor('ta')!);
	const enV = $derived(reader.lang === 'en' ? reader : defaultFor('en')!);
	let verses = $state<{ n: string; ta: string; en: string }[] | null>(null);
	let failed = $state(false);

	onMount(() => {
		Promise.all([taV, enV].map((v) => chapterCached(fetch, v.code, 'PSA', psalm)))
			.then(([t, e]) => {
				const last = lastVerse(t);
				const en = new Map(verseList(e, 1, lastVerse(e)).map((v) => [v.n, v.text]));
				verses = verseList(t, 1, last).map((v) => ({ n: v.n, ta: v.text, en: en.get(v.n) ?? '' }));
			})
			.catch(() => (failed = true));
	});
</script>

<div class="psalm">
	<p class="src" lang={ta ? 'ta' : 'en'}>
		{taV.name_native} · {enV.name}
		· <a href={chapterUrl(taV.code, findBook('PSA')!, psalm)}>{ta ? 'வாசிப்பில் திற' : 'Open in the reader'}</a>
	</p>
	{#if failed}
		<p class="muted" lang={ta ? 'ta' : 'en'}>{ta ? 'சங்கீதத்தை ஏற்ற முடியவில்லை.' : 'The psalm could not be loaded.'}</p>
	{:else if !verses}
		<p class="muted">…</p>
	{:else}
		<ol class="verses">
			{#each verses as v (v.n)}
				<li>
					<span class="n">{v.n}</span>
					<p lang="ta">{v.ta}</p>
					{#if v.en}<p class="en" lang="en">{v.en}</p>{/if}
				</li>
			{/each}
		</ol>
	{/if}
</div>

<style>
	.psalm { display: flex; flex-direction: column; gap: 0.8rem; }
	.src { margin: 0; font-size: 0.8rem; color: var(--muted); }
	.src[lang='ta'] { font-family: var(--tamil); }
	.verses { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; gap: 0.75rem; }
	li { display: grid; grid-template-columns: 2rem 1fr; column-gap: 0.4rem; }
	.n { grid-row: span 2; font-size: 0.78rem; font-weight: 700; color: var(--accent); padding-top: 0.25rem; text-align: right; font-variant-numeric: tabular-nums; }
	p { margin: 0; grid-column: 2; }
	p[lang='ta'] { font-family: var(--tamil); font-size: 1.05rem; line-height: 1.7; }
	.en { color: var(--muted); font-size: 0.88rem; line-height: 1.5; }
	.muted { color: var(--muted); margin: 0; }
</style>
