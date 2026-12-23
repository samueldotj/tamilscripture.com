<script lang="ts">
	// A Tamil psalm song on the page (docs/feature_psalm_songs.md §5): the pallavi,
	// the anupallavi and the stanzas, each lyric line with its melody as a staff
	// with the syllables under it (StaffLine, loaded only when there is music).
	// Without music it is the lyrics alone. The workshop passes `after`
	// to put a comment thread under each block; the player passes `place` to light
	// the note being sung.
	import type { Snippet } from 'svelte';
	import { lineSyllables, melodyFor, readText, textLines, type Lyrics, type Music, type ParsedLine } from './syllables';
	import { parseMusic } from './notation';

	let {
		lyrics,
		music = null,
		ta,
		place = null,
		showFit = false,
		after
	}: {
		lyrics: Lyrics;
		music?: Music | null;
		ta: boolean;
		/** The block ('pallavi', 'anupallavi', 'stanza:2'), line and cell being sung. */
		place?: { block: string; line: number; cell: number } | null;
		/** Mark lines whose syllables and notes differ (the workshop). */
		showFit?: boolean;
		after?: Snippet<[string]>;
	} = $props();

	const pm = $derived(music ? parseMusic(music) : null);

	const blocks = $derived([
		...(lyrics.pallavi?.trim() ? [{ id: 'pallavi', name: ta ? 'பல்லவி' : 'Pallavi', lines: textLines(lyrics.pallavi), melody: pm?.pallavi ?? [], src: pm?.pallaviSrc ?? [] }] : []),
		...(lyrics.anupallavi?.trim() ? [{ id: 'anupallavi', name: ta ? 'அனுபல்லவி' : 'Anupallavi', lines: textLines(lyrics.anupallavi), melody: pm?.anupallavi ?? [], src: pm?.anupallaviSrc ?? [] }] : []),
		...lyrics.stanzas.map((s, i) => ({ id: `stanza:${i + 1}`, name: ta ? `சரணம் ${i + 1}` : `Stanza ${i + 1}`, lines: textLines(s), melody: pm?.stanza ?? [], src: pm?.stanzaSrc ?? [] }))
	]);

	function rows(line: string, m: ParsedLine | undefined, src: string | undefined) {
		if (!m) return null;
		const syl = lineSyllables(line);
		return { line: m, src: src ?? '', syllables: syl, fit: syl.length === m.slots, syl: syl.length, slots: m.slots, errors: m.errors };
	}
</script>

<div class="sheet">
	{#each blocks as b (b.id)}
		<section class="block" class:pallavi={b.id === 'pallavi'} data-block={b.id}>
			<h4 lang={ta ? 'ta' : 'en'}>{b.name}</h4>
			{#each b.lines as line, li (li)}
				{@const r = rows(line, melodyFor(b.melody, li), b.src.length ? b.src[li % b.src.length] : undefined)}
				{@const sung = place?.block === b.id && place?.line === li}
				{#if r}
					<div class="row" class:sung>
						{#await import('./StaffLine.svelte') then { default: StaffLine }}
							<StaffLine notes={r.src} line={r.line} syllables={r.syllables} keySig={music?.key ?? 'C'} meter={music?.meter ?? '4/4'} showMeter={li === 0} active={sung ? place!.cell : null} />
						{/await}
						{#if showFit && (!r.fit || r.errors.length)}
							<p class="fit" lang={ta ? 'ta' : 'en'}>
								{#if r.errors.length}{r.errors.join(' · ')}{/if}
								{#if !r.fit}{ta ? `${r.syl} அசைகள் · ${r.slots} குறிப்புகள்` : `${r.syl} syllables · ${r.slots} notes`}{/if}
							</p>
						{/if}
					</div>
				{:else}
					<p class="text" lang="ta">{readText(line)}</p>
				{/if}
			{/each}
			{#if after}{@render after(b.id)}{/if}
		</section>
	{/each}
</div>

<style>
	.sheet { display: flex; flex-direction: column; gap: 1.1rem; }
	.block { display: flex; flex-direction: column; gap: 0.35rem; }
	h4 { margin: 0; font-size: 0.78rem; font-weight: 700; letter-spacing: 0.04em; color: var(--muted); }
	h4[lang='ta'] { font-family: var(--tamil); letter-spacing: 0; }
	.pallavi .text { font-weight: 600; }
	.text { margin: 0; font-family: var(--tamil); font-size: 1.05rem; line-height: 1.6; }
	.row { border-radius: var(--r-s); padding: 0.15rem 0.25rem; transition: background-color 0.2s; }
	.row.sung { background: var(--hl); }
	.fit { margin: 0.1rem 0 0; font-size: 0.75rem; color: var(--bad); }
	.fit[lang='ta'] { font-family: var(--tamil); }
	@media (prefers-reduced-motion: reduce) { .row { transition: none; } }
</style>
