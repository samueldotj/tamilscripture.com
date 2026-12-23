<script lang="ts">
	// One lyric line of a western-notation song as staff notation (docs/feature_psalm_songs.md §5):
	// abcjs draws the line's ABC notes with the sung syllables under them. abcjs
	// (about 145 kB) is imported only when a western song is on the screen. The note
	// being sung is lit by its position among the drawn notes and rests.
	import { abcLine, abcLyrics } from './western';
	import type { ParsedLine } from './syllables';

	let {
		notes,
		line,
		syllables,
		keySig,
		meter,
		showMeter,
		active = null
	}: {
		notes: string;
		line: ParsedLine;
		syllables: string[];
		keySig: string;
		meter: string;
		showMeter: boolean;
		/** Index into line.cells of the cell being sung. */
		active?: number | null;
	} = $props();

	let el = $state<HTMLDivElement>();
	let drawn: Element[] = [];
	let failed = $state(false);

	const abc = $derived(abcLine(notes, { key: keySig, meter, showMeter, lyrics: abcLyrics(line, syllables) }));

	$effect(() => {
		const target = el;
		const text = abc;
		if (!target) return;
		let gone = false;
		import('abcjs')
			.then((mod) => {
				if (gone) return;
				const abcjs = (mod as unknown as { default?: typeof mod }).default ?? mod;
				abcjs.renderAbc(target, text, {
					add_classes: true,
					responsive: 'resize',
					paddingtop: 0,
					paddingbottom: 4,
					paddingleft: 0,
					paddingright: 0,
					foregroundColor: 'currentColor'
				});
				drawn = [...target.querySelectorAll('.abcjs-note, .abcjs-rest')];
				failed = false;
			})
			.catch(() => (failed = true));
		return () => (gone = true);
	});

	// Cells that are drawn (notes, tied notes and rests), in order; bars are not.
	const drawnIndex = $derived.by(() => {
		const map = new Map<number, number>();
		let k = 0;
		line.cells.forEach((c, i) => {
			if (c.kind !== 'bar') map.set(i, k++);
		});
		return map;
	});

	$effect(() => {
		const k = active === null ? -1 : (drawnIndex.get(active) ?? -1);
		void abc;
		drawn.forEach((d, i) => d.classList.toggle('on', i === k));
	});
</script>

<div class="staff" bind:this={el} aria-label={notes}></div>
{#if failed}<p class="fail">{notes}</p>{/if}

<style>
	.staff { color: var(--ink); width: 100%; min-height: 4.5rem; }
	.staff :global(svg) { overflow: visible; }
	.staff :global(.abcjs-lyric) { font-family: var(--tamil); }
	.staff :global(.on), .staff :global(.on path) { fill: var(--accent); color: var(--accent); }
	.fail { margin: 0; font-family: monospace; color: var(--muted); }
</style>
