<script lang="ts">
	// The composer's editor (docs/feature_psalm_songs.md §4): raga, tala, sruti and
	// tempo, and the swaras typed one line per lyric line, for the pallavi and for the
	// stanzas (every stanza is sung to the same melody). The preview below lines the
	// lyrics up under the notes, marks lines that do not fit, and plays the tune.
	import { RAGAS, SRUTIS, TALAS, findRaga, fitIssues, type Lyrics, type Music } from './sargam';
	import SongSheet from './SongSheet.svelte';
	import SongPlayer from './SongPlayer.svelte';

	let {
		initial,
		lyrics,
		ta,
		onsave,
		oncancel
	}: { initial: Music | null; lyrics: Lyrics; ta: boolean; onsave: (m: Music, note: string) => Promise<void>; oncancel: () => void } = $props();

	// svelte-ignore state_referenced_locally
	const start = JSON.parse(JSON.stringify(initial ?? {})) as Partial<Music>;
	let ragaPick = $state(findRaga(start.raga)?.id ?? (start.raga ? 'other' : 'shankarabharanam'));
	let ragaOther = $state(findRaga(start.raga) ? '' : (start.raga ?? ''));
	let tala = $state(start.tala ?? 'adi');
	let sruti = $state(start.sruti ?? 'C');
	let tempo = $state(start.tempo ?? 72);
	let speed = $state(start.speed ?? 2);
	let arohanam = $state(start.arohanam ?? '');
	let avarohanam = $state(start.avarohanam ?? '');
	let pallavi = $state((start.pallavi ?? []).join('\n'));
	let stanza = $state((start.stanza ?? []).join('\n'));
	let notes = $state(start.notes ?? '');
	let note = $state('');
	let busy = $state(false);
	let err = $state('');
	let help = $state(false);
	let place = $state<{ block: string; line: number; cell: number } | null>(null);

	const raga = $derived(ragaPick === 'other' ? undefined : RAGAS.find((r) => r.id === ragaPick));
	const lines = (t: string) => t.split('\n').map((l) => l.trim()).filter(Boolean);
	const music = $derived<Music>({
		raga: ragaPick === 'other' ? ragaOther.trim() : ragaPick,
		tala,
		sruti,
		tempo: Number(tempo) || 72,
		speed: Number(speed) || 2,
		arohanam: arohanam.trim() || undefined,
		avarohanam: avarohanam.trim() || undefined,
		pallavi: lines(pallavi),
		stanza: lines(stanza),
		notes: notes.trim() || undefined
	});
	const issues = $derived(fitIssues(lyrics, music));
	const hasPallavi = $derived(!!lyrics.pallavi?.trim());

	async function save(e: Event) {
		e.preventDefault();
		busy = true;
		err = '';
		try {
			await onsave($state.snapshot(music) as Music, note.trim());
		} catch (e2) {
			err = (e2 as Error).message;
		} finally {
			busy = false;
		}
	}
</script>

<form class="ed" onsubmit={save}>
	<div class="grid">
		<label><span>{ta ? 'ராகம்' : 'Raga'}</span>
			<select bind:value={ragaPick}>
				{#each RAGAS as r (r.id)}<option value={r.id}>{r.ta} · {r.en}</option>{/each}
				<option value="other">{ta ? 'வேறு ராகம்…' : 'Another raga…'}</option>
			</select>
		</label>
		{#if ragaPick === 'other'}
			<label><span>{ta ? 'ராகத்தின் பெயர்' : 'Raga name'}</span><input bind:value={ragaOther} maxlength="80" lang="ta" required /></label>
		{/if}
		<label><span>{ta ? 'தாளம்' : 'Tala'}</span>
			<select bind:value={tala}>{#each TALAS as t (t.id)}<option value={t.id}>{t.ta} · {t.en} ({t.angas.join('+')})</option>{/each}</select>
		</label>
		<label><span>{ta ? 'சுருதி (ஸ)' : 'Sruti (Sa)'}</span>
			<select bind:value={sruti}>{#each SRUTIS as s (s)}<option value={s}>{s}</option>{/each}</select>
		</label>
		<label><span>{ta ? 'வேகம் (♩/நிமிடம்)' : 'Tempo (beats/min)'}</span><input type="number" min="20" max="300" bind:value={tempo} /></label>
		<label><span>{ta ? 'ஒரு தாளத்துக்கு ஸ்வரங்கள்' : 'Swaras per beat'}</span>
			<select bind:value={speed}>{#each [1, 2, 3, 4] as n (n)}<option value={n}>{n}</option>{/each}</select>
		</label>
		<label class="wide"><span>{ta ? 'ஆரோகணம்' : 'Arohanam'}</span><input bind:value={arohanam} maxlength="200" lang="ta" placeholder={raga?.arohanam ?? ''} /></label>
		<label class="wide"><span>{ta ? 'அவரோகணம்' : 'Avarohanam'}</span><input bind:value={avarohanam} maxlength="200" lang="ta" placeholder={raga?.avarohanam ?? ''} /></label>
	</div>

	<button type="button" class="link" aria-expanded={help} onclick={() => (help = !help)}>{ta ? 'ஸ்வரக் குறிப்பு எழுதும் முறை' : 'How to type the notation'} {help ? '▴' : '▾'}</button>
	{#if help}
		<div class="help" lang={ta ? 'ta' : 'en'}>
			<p>{ta ? 'பாடல் வரி ஒன்றுக்கு ஸ்வர வரி ஒன்று. ஸ்வரங்களுக்கு இடையே இடைவெளி விடுங்கள்.' : 'One line of swaras per line of lyrics, swaras separated by spaces.'}</p>
			<table>
				<tbody>
					<tr><td><code>ஸ ரி க ம ப த நி</code></td><td>{ta ? 'ஸ்வரங்கள் (S R G M P D N என்றும் எழுதலாம்)' : 'swaras (or S R G M P D N)'}</td></tr>
					<tr><td><code>ரி1 க2 ம2</code></td><td>{ta ? 'ஸ்வரஸ்தானம்; இல்லையெனில் ராகத்தினுடையது' : 'a swarasthana; otherwise the raga’s'}</td></tr>
					<tr><td><code>ஸ'  ப.</code></td><td>{ta ? "' மேல் ஸ்தாயி, . கீழ் ஸ்தாயி" : "' upper octave, . lower octave"}</td></tr>
					<tr><td><code>,  ;</code></td><td>{ta ? 'ஒரு அலகு, இரண்டு அலகு நீட்டு' : 'hold one unit, two units'}</td></tr>
					<tr><td><code>-</code></td><td>{ta ? 'ஓய்வு' : 'rest'}</td></tr>
					<tr><td><code>[ரி க]</code></td><td>{ta ? 'ஒரு அலகில் பல ஸ்வரங்கள் (துரித காலம்)' : 'several swaras in one unit (faster)'}</td></tr>
					<tr><td><code>(ப த)</code></td><td>{ta ? 'ஒரே அசையில் பாடும் ஸ்வரங்கள்' : 'swaras sung on one syllable'}</td></tr>
					<tr><td><code>|  ||</code></td><td>{ta ? 'அங்கம், ஆவர்த்தனம் (வாசிக்க மட்டும்)' : 'anga and avartanam lines (for reading)'}</td></tr>
				</tbody>
			</table>
			<p>{ta ? 'சரணத்தில் மெட்டை விட அதிக வரிகள் இருந்தால் மெட்டு மீண்டும் தொடங்கும்.' : 'When a stanza has more lines than the melody, the melody starts again.'}</p>
		</div>
	{/if}

	{#if hasPallavi}
		<label class="blk"><span>{ta ? 'பல்லவி மெட்டு' : 'Pallavi melody'}</span>
			<textarea bind:value={pallavi} rows="3" lang="ta" spellcheck="false" placeholder="ஸ ரி க , | ப த ஸ' , ||"></textarea>
		</label>
	{/if}
	<label class="blk"><span>{ta ? 'சரண மெட்டு (எல்லாச் சரணங்களுக்கும்)' : 'Stanza melody (for every stanza)'}</span>
		<textarea bind:value={stanza} rows="4" lang="ta" spellcheck="false" placeholder="க ப த ஸ' | த ப க ரி ||"></textarea>
	</label>
	<label class="blk"><span>{ta ? 'பாடுவோருக்குக் குறிப்புகள் (விருப்பம்)' : 'Notes for singers (optional)'}</span>
		<textarea bind:value={notes} rows="2" maxlength="4000"></textarea>
	</label>

	<section class="preview" aria-label={ta ? 'முன்னோட்டம்' : 'Preview'}>
		<h3 lang={ta ? 'ta' : 'en'}>{ta ? 'முன்னோட்டம்' : 'Preview'}</h3>
		{#if music.stanza.length}
			<SongPlayer {lyrics} {music} {ta} bind:place />
		{/if}
		{#if issues.length}
			<p class="warn" lang={ta ? 'ta' : 'en'}>
				{ta ? `${issues.length} வரிகளில் அசைகளும் ஸ்வரங்களும் பொருந்தவில்லை.` : `${issues.length} ${issues.length === 1 ? 'line has' : 'lines have'} a different number of syllables and notes.`}
			</p>
		{/if}
		<SongSheet {lyrics} {music} {ta} {place} showFit />
	</section>

	<label class="blk"><span>{ta ? 'இந்தப் பதிப்பில் என்ன மாறியது (விருப்பம்)' : 'What changed in this version (optional)'}</span><input bind:value={note} maxlength="500" /></label>
	{#if err}<p class="err" role="alert">{err}</p>{/if}
	<div class="acts">
		<button type="submit" class="primary" disabled={busy}>{ta ? 'புதிய பதிப்பாகச் சேமி' : 'Save as new version'}</button>
		<button type="button" onclick={oncancel}>{ta ? 'ரத்து' : 'Cancel'}</button>
	</div>
</form>

<style>
	.ed { display: flex; flex-direction: column; gap: 0.9rem; }
	[lang='ta'] { font-family: var(--tamil); }
	.grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(11rem, 1fr)); gap: 0.7rem; }
	.grid .wide { grid-column: span 2; }
	label { display: flex; flex-direction: column; gap: 0.25rem; }
	label > span { font-size: 0.75rem; font-weight: 700; color: var(--muted); }
	select, input, textarea { font: inherit; padding: 0.45rem 0.65rem; border: 1px solid var(--line); border-radius: var(--r-s); background: var(--surface); color: inherit; min-height: 40px; box-sizing: border-box; width: 100%; }
	textarea { font-family: var(--tamil); font-size: 1.02rem; line-height: 1.7; resize: vertical; }
	.help { background: var(--surface-2); border-radius: var(--r-s); padding: 0.7rem 0.9rem; font-size: 0.85rem; }
	.help p { margin: 0 0 0.5rem; }
	.help table { border-collapse: collapse; margin-bottom: 0.5rem; }
	.help td { padding: 0.2rem 0.8rem 0.2rem 0; vertical-align: top; }
	code { font-family: var(--tamil); background: var(--surface); padding: 0 0.3rem; border-radius: 4px; white-space: pre; }
	.preview { border: 1px dashed var(--line-2); border-radius: var(--r); padding: 0.9rem; display: flex; flex-direction: column; gap: 0.8rem; }
	.preview h3 { margin: 0; font-size: 0.85rem; color: var(--muted); }
	.warn { margin: 0; color: var(--bad); font-size: 0.85rem; }
	button { font: inherit; font-size: 0.85rem; font-weight: 600; padding: 0.4rem 0.9rem; border-radius: 999px; border: 1px solid var(--line); background: var(--surface); color: inherit; cursor: pointer; min-height: 38px; }
	button:disabled { opacity: 0.45; }
	.primary { background: var(--ink); color: var(--surface); border-color: var(--ink); }
	.link { border: 0; background: none; color: var(--accent); padding: 0; min-height: 0; align-self: flex-start; }
	.acts { display: flex; gap: 0.5rem; }
	.err { color: var(--bad); margin: 0; }
</style>
