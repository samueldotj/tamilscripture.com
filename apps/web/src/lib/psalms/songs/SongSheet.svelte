<script lang="ts">
	// A Tamil psalm song on the page (docs/feature_psalm_songs.md §5): the pallavi,
	// the anupallavi and the stanzas, each lyric line with its melody: swaras above the sung syllables for
	// sargam, or a staff with the syllables under it for western notation
	// (StaffLine, loaded only then). Without music it is the lyrics alone. The workshop passes `after`
	// to put a comment thread under each block; the player passes `place` to light
	// the note being sung.
	import type { Snippet } from 'svelte';
	import { lineSyllables, melodyFor, readText, textLines, underlay, type Lyrics, type Music, type ParsedLine } from './sargam';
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
	const western = $derived(!!pm?.western);

	const blocks = $derived([
		...(lyrics.pallavi?.trim() ? [{ id: 'pallavi', name: ta ? 'பல்லவி' : 'Pallavi', lines: textLines(lyrics.pallavi), melody: pm?.pallavi ?? [], src: pm?.pallaviSrc ?? [] }] : []),
		...(lyrics.anupallavi?.trim() ? [{ id: 'anupallavi', name: ta ? 'அனுபல்லவி' : 'Anupallavi', lines: textLines(lyrics.anupallavi), melody: pm?.anupallavi ?? [], src: pm?.anupallaviSrc ?? [] }] : []),
		...lyrics.stanzas.map((s, i) => ({ id: `stanza:${i + 1}`, name: ta ? `சரணம் ${i + 1}` : `Stanza ${i + 1}`, lines: textLines(s), melody: pm?.stanza ?? [], src: pm?.stanzaSrc ?? [] }))
	]);

	function rows(line: string, m: ParsedLine | undefined, src: string | undefined) {
		if (!m) return null;
		const syl = lineSyllables(line);
		const under = underlay(m, syl);
		return { line: m, src: src ?? '', syllables: syl, cells: m.cells, under, fit: syl.length === m.slots, syl: syl.length, slots: m.slots, errors: m.errors };
	}
</script>

<div class="sheet">
	{#each blocks as b (b.id)}
		<section class="block" class:pallavi={b.id === 'pallavi'} data-block={b.id}>
			<h4 lang={ta ? 'ta' : 'en'}>{b.name}</h4>
			{#each b.lines as line, li (li)}
				{@const r = rows(line, melodyFor(b.melody, li), b.src.length ? b.src[li % b.src.length] : undefined)}
				{@const sung = place?.block === b.id && place?.line === li}
				{#if r && western}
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
				{:else if r}
					<div class="row" class:sung>
						<div class="cells">
							{#each r.cells as c, ci (ci)}
								{#if c.kind === 'bar'}
									<span class="bar" class:double={c.double} aria-hidden="true"></span>
								{:else}
									<span class="cell" class:on={sung && place?.cell === ci} class:fast={c.dur < 1} class:hold={c.kind !== 'note'}>
										<span class="sw">
											{#if c.kind === 'note'}<span class="note" class:up={c.octave > 0} class:down={c.octave < 0}>{c.label}</span>{:else if c.kind === 'hold'}{c.dur > 1 ? ';' : ','}{:else}-{/if}
										</span>
										<span class="syl" lang="ta">{r.under.get(ci) ?? ''}</span>
									</span>
								{/if}
							{/each}
						</div>
						{#if showFit && (!r.fit || r.errors.length)}
							<p class="fit" lang={ta ? 'ta' : 'en'}>
								{#if r.errors.length}{r.errors.join(' · ')}{/if}
								{#if !r.fit}{ta ? `${r.syl} அசைகள் · ${r.slots} ஸ்வரங்கள்` : `${r.syl} syllables · ${r.slots} notes`}{/if}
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
	.pallavi .text, .pallavi .syl { font-weight: 600; }
	.text { margin: 0; font-family: var(--tamil); font-size: 1.05rem; line-height: 1.6; }
	.row { border-radius: var(--r-s); padding: 0.15rem 0.25rem; transition: background-color 0.2s; }
	.row.sung { background: var(--hl); }
	/* Each cell holds its swara and its syllable, so a long line wraps between cells. */
	.cells { display: flex; flex-wrap: wrap; align-items: stretch; gap: 0.2rem 0.1rem; }
	.cell { display: inline-flex; flex-direction: column; align-items: flex-start; min-width: 1.6rem; padding: 0 0.15rem; border-radius: 4px; }
	.cell.fast .sw { border-top: 1.5px solid var(--ink-2, var(--muted)); }
	.cell.on { background: var(--accent); color: var(--on-accent); }
	.cell.on .syl { color: var(--on-accent); }
	.sw { font-family: var(--tamil); font-size: 0.95rem; color: var(--accent); font-weight: 600; line-height: 1.5; min-height: 1.5em; }
	.cell.on .sw { color: var(--on-accent); }
	.cell.hold .sw { color: var(--muted); }
	.note { position: relative; }
	.note.up::after, .note.down::after { content: '•'; position: absolute; left: 50%; transform: translateX(-50%); font-size: 0.6em; }
	.note.up::after { top: -0.75em; }
	.note.down::after { bottom: -0.8em; }
	.syl { font-family: var(--tamil); font-size: 1rem; white-space: pre; line-height: 1.6; min-height: 1.6em; color: var(--ink); }
	.bar { width: 1px; background: var(--line-2); margin: 0.2rem 0.25rem; align-self: stretch; }
	.bar.double { width: 3px; border-left: 1px solid var(--line-2); border-right: 1px solid var(--line-2); background: none; }
	.fit { margin: 0.1rem 0 0; font-size: 0.75rem; color: var(--bad); }
	.fit[lang='ta'] { font-family: var(--tamil); }
	@media (prefers-reduced-motion: reduce) { .row { transition: none; } }
</style>
