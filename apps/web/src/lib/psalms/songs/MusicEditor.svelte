<script lang="ts">
	// The composer's editor (docs/feature_psalm_songs.md §4), in the workshop's Music
	// tab. The composer sets the key, time signature and tempo, and writes ABC note
	// lines, one per lyric line, for the pallavi, the anupallavi and the stanzas
	// (every stanza is sung to the same melody). The preview lines the lyrics up
	// under the notes, marks lines that do not fit, and plays the tune. Save makes a
	// new version; unsaved changes are kept when switching tabs.
	import { type Lyrics, type Music } from './syllables';
	import { KEYS, METERS } from './western';
	import { fitIssues } from './notation';
	import SongSheet from './SongSheet.svelte';
	import SongPlayer from './SongPlayer.svelte';

	let {
		initial,
		lyrics,
		title = '',
		ta,
		dirty = $bindable(false),
		onsave
	}: { initial: Music | null; lyrics: Lyrics; title?: string; ta: boolean; dirty?: boolean; onsave: (m: Music, note: string) => Promise<void> } = $props();

	// svelte-ignore state_referenced_locally
	const start = JSON.parse(JSON.stringify(initial ?? {})) as Partial<Music>;
	let tempo = $state(start.tempo ?? 72);
	let keySig = $state(start.key ?? 'G');
	let meter = $state(start.meter ?? '4/4');
	const startText = (l: string[] | undefined) => (l ?? []).join('\n');
	let pallavi = $state(startText(start.pallavi));
	let anupallavi = $state(startText(start.anupallavi));
	let stanza = $state(startText(start.stanza));
	let notes = $state(start.notes ?? '');
	let note = $state('');
	let busy = $state(false);
	let err = $state('');
	let saved = $state('');
	let help = $state(false);
	let place = $state<{ block: string; line: number; cell: number } | null>(null);

	const lines = (t: string) => t.split('\n').map((l) => l.trim()).filter(Boolean);
	const music = $derived<Music>({
		notation: 'western',
		key: keySig,
		meter,
		tempo: Number(tempo) || 72,
		pallavi: lines(pallavi),
		anupallavi: lines(anupallavi),
		stanza: lines(stanza),
		notes: notes.trim() || undefined
	});
	// svelte-ignore state_referenced_locally
	let baseline = $state(JSON.stringify(music));
	$effect(() => {
		dirty = JSON.stringify(music) !== baseline;
	});
	const issues = $derived(fitIssues(lyrics, music));
	const hasPallavi = $derived(!!lyrics.pallavi?.trim());
	const hasAnupallavi = $derived(!!lyrics.anupallavi?.trim());

	async function save(e: Event) {
		e.preventDefault();
		busy = true;
		err = '';
		saved = '';
		try {
			const m = $state.snapshot(music) as Music;
			await onsave(m, note.trim());
			baseline = JSON.stringify(m);
			note = '';
			saved = ta ? 'சேமிக்கப்பட்டது' : 'Saved';
		} catch (e2) {
			err = (e2 as Error).message;
		} finally {
			busy = false;
		}
	}
</script>

<form class="ed" onsubmit={save}>
	<div class="grid">
		<label><span>{ta ? 'சுருதி (Key)' : 'Key'}</span>
			<select bind:value={keySig}>{#each KEYS as k (k)}<option value={k}>{k.endsWith('m') ? `${k.slice(0, -1)} minor` : `${k} major`}</option>{/each}</select>
		</label>
		<label><span>{ta ? 'தாளக் குறி' : 'Time signature'}</span>
			<select bind:value={meter}>{#each METERS as m (m)}<option value={m}>{m}</option>{/each}</select>
		</label>
		<label><span>{ta ? 'வேகம் (♩/நிமிடம்)' : 'Tempo (♩ per minute)'}</span><input type="number" min="20" max="300" bind:value={tempo} /></label>
	</div>

	<button type="button" class="link" aria-expanded={help} onclick={() => (help = !help)}>{ta ? 'குறிப்புகளை எழுதும் முறை' : 'How to type the notes'} {help ? '▴' : '▾'}</button>
	{#if help}
		<div class="help" lang={ta ? 'ta' : 'en'}>
			<p>{ta ? 'பாடல் வரி ஒன்றுக்கு ABC குறிப்பு வரி ஒன்று. சுருதியும் தாளக் குறியும் மேலே அமைக்கப்படுகின்றன; இங்கு குறிப்புகள் மட்டும்.' : 'One line of ABC notes per line of lyrics. The key and time signature are set above; write notes only.'}</p>
			<table>
				<tbody>
					<tr><td><code>C D E F G A B c d</code></td><td>{ta ? 'குறிப்புகள்: C நடு C; சிறிய எழுத்து ஒரு ஸ்தாயி மேல்' : 'notes: C is middle C; lower case is an octave up'}</td></tr>
					<tr><td><code>c'  C,</code></td><td>{ta ? "' இன்னும் மேல், , கீழ்" : "' one octave higher, , one lower"}</td></tr>
					<tr><td><code>^F  _B  =F</code></td><td>{ta ? 'ஷார்ப், ஃப்ளாட், நேச்சுரல் (அந்த அளவின் இறுதி வரை)' : 'sharp, flat, natural (to the end of the bar)'}</td></tr>
					<tr><td><code>C  C2  C4  C/  C3/2</code></td><td>{ta ? 'கால், அரை, முழு, எட்டில் ஒன்று, புள்ளியிட்ட கால் குறிப்பு' : 'quarter, half, whole, eighth, dotted quarter'}</td></tr>
					<tr><td><code>C&gt;D</code></td><td>{ta ? 'புள்ளியிட்ட ஜோடி' : 'dotted pair'}</td></tr>
					<tr><td><code>C2-C</code></td><td>{ta ? 'இணைப்பு (ஒரே ஒலி)' : 'tie (one sound)'}</td></tr>
					<tr><td><code>(D E)</code></td><td>{ta ? 'ஒரே அசையில் பாடும் குறிப்புகள்' : 'notes sung on one syllable'}</td></tr>
					<tr><td><code>(3CDE</code></td><td>{ta ? 'மூவிணை (triplet)' : 'triplet'}</td></tr>
					<tr><td><code>z  z2</code></td><td>{ta ? 'ஓய்வு' : 'rests'}</td></tr>
					<tr><td><code>|  ||  |]</code></td><td>{ta ? 'அளவுக் கோடுகள்' : 'bar lines'}</td></tr>
				</tbody>
			</table>
			<p>{ta ? 'சரணத்தில் மெட்டை விட அதிக வரிகள் இருந்தால் மெட்டு மீண்டும் தொடங்கும்.' : 'When a stanza has more lines than the melody, the melody starts again.'}</p>
		</div>
	{/if}

	{#if hasPallavi}
		<label class="blk"><span>{ta ? 'பல்லவி மெட்டு' : 'Pallavi melody'}</span>
			<textarea bind:value={pallavi} rows="3" class="abc" spellcheck="false" placeholder="G2 A B | c2 B A | G4 |]"></textarea>
		</label>
	{/if}
	{#if hasAnupallavi}
		<label class="blk"><span>{ta ? 'அனுபல்லவி மெட்டு' : 'Anupallavi melody'}</span>
			<textarea bind:value={anupallavi} rows="3" class="abc" spellcheck="false" placeholder="d2 c B | A2 B c | d4 |]"></textarea>
		</label>
	{/if}
	<label class="blk"><span>{ta ? 'சரண மெட்டு (எல்லாச் சரணங்களுக்கும்)' : 'Stanza melody (for every stanza)'}</span>
		<textarea bind:value={stanza} rows="4" class="abc" spellcheck="false" placeholder="B c d2 | c B A2 | G4 |]"></textarea>
	</label>
	<label class="blk"><span>{ta ? 'பாடுவோருக்குக் குறிப்புகள் (விருப்பம்)' : 'Notes for singers (optional)'}</span>
		<textarea bind:value={notes} rows="2" maxlength="4000"></textarea>
	</label>

	<section class="preview" aria-label={ta ? 'முன்னோட்டம்' : 'Preview'}>
		<h3 lang={ta ? 'ta' : 'en'}>{ta ? 'முன்னோட்டம்' : 'Preview'}</h3>
		{#if music.stanza.length}
			<SongPlayer {lyrics} {music} {title} {ta} bind:place />
		{/if}
		{#if issues.length}
			<p class="warn" lang={ta ? 'ta' : 'en'}>
				{ta ? `${issues.length} வரிகளில் அசைகளும் குறிப்புகளும் பொருந்தவில்லை.` : `${issues.length} ${issues.length === 1 ? 'line has' : 'lines have'} a different number of syllables and notes.`}
			</p>
		{/if}
		<SongSheet {lyrics} {music} {ta} {place} showFit />
	</section>

	<label class="blk"><span>{ta ? 'இந்தப் பதிப்பில் என்ன மாறியது (விருப்பம்)' : 'What changed in this version (optional)'}</span><input bind:value={note} maxlength="500" /></label>
	{#if err}<p class="err" role="alert">{err}</p>{/if}
	<div class="acts">
		<button type="submit" class="primary" disabled={busy || !dirty || !music.stanza.length}>{ta ? 'சேமி' : 'Save'}</button>
		{#if dirty}<span class="muted" lang={ta ? 'ta' : 'en'}>{ta ? 'சேமிக்காத மாற்றங்கள்' : 'Unsaved changes'}</span>{:else if saved}<span class="muted" role="status" lang={ta ? 'ta' : 'en'}>{saved}</span>{/if}
	</div>
</form>

<style>
	.ed { display: flex; flex-direction: column; gap: 0.9rem; }
	[lang='ta'] { font-family: var(--tamil); }
	.grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(11rem, 1fr)); gap: 0.7rem; }
	label { display: flex; flex-direction: column; gap: 0.25rem; }
	label > span { font-size: 0.75rem; font-weight: 700; color: var(--muted); }
	select, input, textarea { font: inherit; padding: 0.45rem 0.65rem; border: 1px solid var(--line); border-radius: var(--r-s); background: var(--surface); color: inherit; min-height: 40px; box-sizing: border-box; width: 100%; }
	textarea { font-family: var(--tamil); font-size: 1.02rem; line-height: 1.7; resize: vertical; }
	textarea.abc { font-family: ui-monospace, SFMono-Regular, Consolas, monospace; font-size: 0.95rem; }
	.help { background: var(--surface-2); border-radius: var(--r-s); padding: 0.7rem 0.9rem; font-size: 0.85rem; }
	.help p { margin: 0 0 0.5rem; }
	.help table { border-collapse: collapse; margin-bottom: 0.5rem; }
	.help td { padding: 0.2rem 0.8rem 0.2rem 0; vertical-align: top; }
	code { font-family: ui-monospace, monospace; background: var(--surface); padding: 0 0.3rem; border-radius: 4px; white-space: pre; }
	.preview { border: 1px dashed var(--line-2); border-radius: var(--r); padding: 0.9rem; display: flex; flex-direction: column; gap: 0.8rem; }
	.preview h3 { margin: 0; font-size: 0.85rem; color: var(--muted); }
	.warn { margin: 0; color: var(--bad); font-size: 0.85rem; }
	button { font: inherit; font-size: 0.85rem; font-weight: 600; padding: 0.4rem 0.9rem; border-radius: 999px; border: 1px solid var(--line); background: var(--surface); color: inherit; cursor: pointer; min-height: 38px; }
	button:disabled { opacity: 0.45; }
	.primary { background: var(--ink); color: var(--surface); border-color: var(--ink); }
	.link { border: 0; background: none; color: var(--accent); padding: 0; min-height: 0; align-self: flex-start; }
	.acts { display: flex; gap: 0.7rem; align-items: center; position: sticky; bottom: 0; padding: 0.5rem 0; background: var(--surface); }
	.muted { color: var(--muted); font-size: 0.85rem; }
	.err { color: var(--bad); margin: 0; }
</style>
