<script lang="ts">
	// Play controls for a Tamil psalm song (docs/feature_psalm_songs.md §4): the raga,
	// tala and sruti, play and stop, tempo, the drone, and whether the pallavi comes
	// back after the anupallavi and each stanza. It reports the note being sung through `place`.
	// The melody can be downloaded as MIDI or WAV (export.ts), as it would be played.
	import { onDestroy } from 'svelte';
	import { SargamPlayer, type PlaySection } from './player';
	import { findRaga, findTala, melodyFor, textLines, type Lyrics, type Music } from './sargam';
	import { isWestern, parseMusic } from './notation';

	let {
		lyrics,
		music,
		ta,
		title = '',
		place = $bindable(null)
	}: {
		lyrics: Lyrics;
		music: Music;
		ta: boolean;
		/** Names the downloaded files. */
		title?: string;
		place?: { block: string; line: number; cell: number } | null;
	} = $props();

	let playing = $state(false);
	let rate = $state(1);
	let drone = $state(true);
	let repeatPallavi = $state(true);
	let sections: PlaySection[] = [];

	const western = $derived(isWestern(music));
	const raga = $derived(findRaga(music.raga));
	const tala = $derived(findTala(music.tala));
	const tempo = $derived(Math.round((music.tempo ?? 72) * rate));
	const hasPallavi = $derived(!!lyrics.pallavi?.trim() && (music.pallavi?.length ?? 0) > 0);
	const hasAnupallavi = $derived(!!lyrics.anupallavi?.trim() && (music.anupallavi?.length ?? 0) > 0);

	function build(): PlaySection[] {
		const pm = parseMusic(music);
		const pal = pm.pallavi;
		const st = pm.stanza;
		const linesOf = (text: string, m: typeof st) =>
			textLines(text).map((_, i) => melodyFor(m, i)).filter((x) => !!x);
		const out: PlaySection[] = [];
		const p = hasPallavi ? { id: 'pallavi', lines: linesOf(lyrics.pallavi!, pal), text: textLines(lyrics.pallavi) } : null;
		if (p) out.push(p);
		const anu = linesOf(lyrics.anupallavi ?? '', pm.anupallavi);
		if (anu.length) {
			out.push({ id: 'anupallavi', lines: anu, text: textLines(lyrics.anupallavi) });
			if (p && repeatPallavi) out.push(p);
		}
		lyrics.stanzas.forEach((s, i) => {
			const lines = linesOf(s, st);
			if (lines.length) out.push({ id: `stanza:${i + 1}`, lines, text: textLines(s) });
			if (p && repeatPallavi) out.push(p);
		});
		return out;
	}

	const player = new SargamPlayer({
		saHz: 0,
		tempo: 72,
		speed: 2,
		onplace: (p) => {
			place = p ? { block: sections[p.section]?.id ?? '', line: p.line, cell: p.cell } : null;
		},
		onend: () => (playing = false)
	});

	async function toggle() {
		if (playing) {
			player.stop();
			playing = false;
			return;
		}
		sections = build();
		Object.assign(player.opts, {
			saHz: parseMusic(music).baseHz,
			tempo,
			speed: parseMusic(music).perBeat,
			// A drone on Sa belongs to sargam; western songs play the melody alone.
			drone: drone && !western
		});
		playing = true;
		try {
			await player.play(sections);
		} catch {
			playing = false;
		}
	}

	let saving = $state(false);
	let saveErr = $state(false);
	async function save(kind: 'mid' | 'wav') {
		saving = true;
		saveErr = false;
		try {
			const { toMidi, toWav, download } = await import('./export');
			const pm = parseMusic(music);
			const [n, d] = (music.meter ?? '4/4').split('/').map(Number);
			const beats = tala?.angas.reduce((a, b) => a + b, 0) ?? 4;
			const song = {
				title: title || (ta ? 'பாடல்' : 'song'),
				sections: build().map((s) => ({ ...s, name: s.id === 'pallavi' ? 'Pallavi' : s.id === 'anupallavi' ? 'Anupallavi' : `Stanza ${s.id.split(':')[1]}` })),
				baseHz: pm.baseHz,
				perBeat: pm.perBeat,
				tempo,
				meter: (western ? [n || 4, d || 4] : [beats, 4]) as [number, number]
			};
			download(kind === 'mid' ? toMidi(song) : await toWav(song), song.title, kind);
		} catch {
			saveErr = true;
		} finally {
			saving = false;
		}
	}

	function setRate(r: number) {
		rate = r;
		if (playing) {
			player.stop();
			playing = false;
			void toggle();
		}
	}

	onDestroy(() => player.stop());
</script>

<div class="player">
	<dl class="facts" lang={ta ? 'ta' : 'en'}>
		{#if western}
		<div><dt>{ta ? 'சுருதி' : 'Key'}</dt><dd>{music.key ?? 'C'}</dd></div>
		<div><dt>{ta ? 'தாளக் குறி' : 'Time'}</dt><dd>{music.meter ?? '4/4'}</dd></div>
		{:else}
		<div><dt>{ta ? 'ராகம்' : 'Raga'}</dt><dd>{raga ? (ta ? raga.ta : raga.en) : music.raga}</dd></div>
		<div><dt>{ta ? 'தாளம்' : 'Tala'}</dt><dd>{tala ? (ta ? tala.ta : tala.en) : music.tala}</dd></div>
		<div><dt>{ta ? 'சுருதி' : 'Sruti'}</dt><dd>{music.sruti ?? 'C'}</dd></div>
		{#if music.arohanam || raga?.arohanam}
			<div class="wide"><dt>{ta ? 'ஆரோகணம்' : 'Arohanam'}</dt><dd lang="ta">{music.arohanam || raga?.arohanam}</dd></div>
		{/if}
		{#if music.avarohanam || raga?.avarohanam}
			<div class="wide"><dt>{ta ? 'அவரோகணம்' : 'Avarohanam'}</dt><dd lang="ta">{music.avarohanam || raga?.avarohanam}</dd></div>
		{/if}
		{/if}
	</dl>
	<div class="controls">
		<button type="button" class="play" onclick={toggle} aria-pressed={playing}>
			{#if playing}■ {ta ? 'நிறுத்து' : 'Stop'}{:else}▶ {ta ? 'இசை கேள்' : 'Play'}{/if}
		</button>
		<div class="seg" role="group" aria-label={ta ? 'வேகம்' : 'Tempo'}>
			{#each [[0.8, ta ? 'மெதுவாக' : 'Slower'], [1, ta ? 'இயல்பு' : 'Normal'], [1.2, ta ? 'வேகமாக' : 'Faster']] as [r, label] (r)}
				<button type="button" class:on={rate === r} aria-pressed={rate === r} onclick={() => setRate(r as number)}>{label}</button>
			{/each}
		</div>
		<span class="tempo">♩ = {tempo}</span>
		{#if !western}<label class="opt"><input type="checkbox" bind:checked={drone} /> <span lang={ta ? 'ta' : 'en'}>{ta ? 'சுருதிப் பெட்டி' : 'Drone'}</span></label>{/if}
		{#if hasPallavi}
			<label class="opt"><input type="checkbox" bind:checked={repeatPallavi} /> <span lang={ta ? 'ta' : 'en'}>{hasAnupallavi ? (ta ? 'ஒவ்வொரு பகுதிக்கும் பின் பல்லவி' : 'Pallavi after each section') : ta ? 'ஒவ்வொரு சரணத்துக்கும் பின் பல்லவி' : 'Pallavi after each stanza'}</span></label>
		{/if}
	</div>
	<div class="save" role="group" aria-label={ta ? 'மெட்டைப் பதிவிறக்கு' : 'Download the melody'}>
		<span lang={ta ? 'ta' : 'en'}>{ta ? 'மெட்டைப் பதிவிறக்கு' : 'Download the melody'}</span>
		<button type="button" disabled={saving} onclick={() => save('wav')} title={ta ? 'ஒலிக் கோப்பு' : 'Audio, the melody alone'}>↓ WAV</button>
		<button type="button" disabled={saving} onclick={() => save('mid')} title={ta ? 'இசை மென்பொருளுக்கான குறிப்புகள், அசைகளுடன்' : 'Notes with the syllables, for music software'}>↓ MIDI</button>
		{#if saveErr}<span class="err" role="alert" lang={ta ? 'ta' : 'en'}>{ta ? 'கோப்பை உருவாக்க முடியவில்லை.' : 'The file could not be made.'}</span>{/if}
	</div>
</div>

<style>
	.player { display: flex; flex-direction: column; gap: 0.7rem; }
	.facts { display: flex; flex-wrap: wrap; gap: 0.4rem 1.2rem; margin: 0; }
	.facts div { display: flex; gap: 0.4rem; align-items: baseline; }
	.facts dt { font-size: 0.75rem; color: var(--muted); font-weight: 600; }
	.facts dd { margin: 0; font-weight: 600; }
	.facts[lang='ta'] { font-family: var(--tamil); }
	dd[lang='ta'] { font-family: var(--tamil); }
	.controls { display: flex; flex-wrap: wrap; gap: 0.5rem 0.9rem; align-items: center; }
	button { font: inherit; cursor: pointer; }
	.play { min-height: 40px; padding: 0.4rem 1.1rem; border-radius: 999px; border: 0; background: var(--accent); color: var(--on-accent); font-weight: 700; }
	.seg { display: inline-flex; border: var(--bw, 1px) solid var(--line-2); border-radius: 999px; overflow: hidden; }
	.seg button { min-height: 36px; padding: 0.25rem 0.7rem; border: 0; background: var(--surface); color: var(--ink); font-size: 0.82rem; font-weight: 600; }
	.seg button.on { background: var(--ink); color: var(--surface); }
	.save { display: flex; flex-wrap: wrap; gap: 0.4rem 0.5rem; align-items: center; font-size: 0.82rem; color: var(--muted); }
	.save button { min-height: 36px; padding: 0.25rem 0.8rem; border: var(--bw, 1px) solid var(--line-2); border-radius: 999px; background: var(--surface); color: var(--ink); font-size: 0.82rem; font-weight: 600; }
	.save button:disabled { opacity: 0.5; cursor: default; }
	.save .err { color: var(--bad); }
	.tempo { font-size: 0.82rem; color: var(--muted); font-variant-numeric: tabular-nums; }
	.opt { display: inline-flex; gap: 0.35rem; align-items: center; font-size: 0.85rem; }
	.opt span[lang='ta'], .play, .seg button { font-family: inherit; }
	:global(.player [lang='ta']) { font-family: var(--tamil); }
</style>
