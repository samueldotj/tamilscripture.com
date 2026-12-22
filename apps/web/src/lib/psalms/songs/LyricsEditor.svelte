<script lang="ts">
	// The poet's editor (docs/feature_psalm_songs.md §5): an optional pallavi and anupallavi, and the
	// stanzas, one sung line per line of text. Each line shows its syllable count as
	// sung, so lines meant for one tune can be matched. Saving makes a new version.
	import { lineSyllables, type Lyrics } from './sargam';

	let {
		initial,
		ta,
		onsave,
		oncancel
	}: { initial: Lyrics | null; ta: boolean; onsave: (l: Lyrics, note: string) => Promise<void>; oncancel: () => void } = $props();

	// svelte-ignore state_referenced_locally
	const start = JSON.parse(JSON.stringify(initial ?? { pallavi: '', stanzas: [''] })) as Lyrics;
	let pallavi = $state(start.pallavi ?? '');
	let anupallavi = $state(start.anupallavi ?? '');
	let stanzas = $state<string[]>(start.stanzas.length ? start.stanzas : ['']);
	let note = $state('');
	let busy = $state(false);
	let err = $state('');

	// One count per textarea row, blank for an empty row, so they line up.
	const counts = (t: string) => (t ? t.split('\n').map((l) => (l.trim() ? String(lineSyllables(l).length) : '\u00a0')) : []);

	function move(i: number, d: number) {
		const j = i + d;
		if (j < 0 || j >= stanzas.length) return;
		const s = [...stanzas];
		[s[i], s[j]] = [s[j], s[i]];
		stanzas = s;
	}
	async function save(e: Event) {
		e.preventDefault();
		busy = true;
		err = '';
		try {
			await onsave({ pallavi: pallavi.trim() || null, anupallavi: anupallavi.trim() || null, stanzas: stanzas.map((s) => s.trim()).filter(Boolean) }, note.trim());
		} catch (e2) {
			err = (e2 as Error).message;
		} finally {
			busy = false;
		}
	}
</script>

<form class="ed" onsubmit={save}>
	<p class="hint" lang={ta ? 'ta' : 'en'}>
		{ta
			? 'ஒவ்வொரு வரியையும் தனி வரியாக எழுதுங்கள். வலப்பக்க எண்கள் பாடும்போது வரும் அசைகள்; ஒரே மெட்டுக்கான வரிகள் சமமாக இருக்க வேண்டும்.'
			: 'Write each sung line on its own line. The numbers are the syllables as sung; lines sung to the same tune should match.'}
	</p>
	<p class="hint" lang={ta ? 'ta' : 'en'}>
		{ta ? 'ஒரு சொல் தானாகப் பிரிவது சரியில்லை எனில், அசைகளுக்கு இடையே இடைவெளி இல்லாத சிறு கோடு இடுங்கள்: ' : 'If a word is split wrongly, mark its syllables with hyphens, no spaces: '}<code lang="ta">இயே-சு</code>, <code lang="ta">ஸ்தோத்-தி-ரம்</code>.
		{ta ? 'அப்போது ஒவ்வொரு பகுதியும் ஒரு ஸ்வரத்தில் பாடப்படும். கோடுகள் படிப்பவருக்குத் தெரியாது; இடைவெளியுடன் வரும் கோடு (“ - ”) நிறுத்தக்குறியாகவே இருக்கும்.' : 'Each piece is then sung on one note. Readers do not see the hyphens; a dash with spaces around it (“ - ”) stays punctuation.'}
	</p>
	<label class="blk">
		<span lang={ta ? 'ta' : 'en'}>{ta ? 'பல்லவி (விருப்பம்)' : 'Pallavi (refrain, optional)'}</span>
		<div class="field">
			<textarea bind:value={pallavi} rows="3" lang="ta" maxlength="2000"></textarea>
			<ol class="counts" aria-label={ta ? 'அசைகள்' : 'Syllables'}>{#each counts(pallavi) as c, i (i)}<li>{c}</li>{/each}</ol>
		</div>
	</label>
	<label class="blk">
		<span lang={ta ? 'ta' : 'en'}>{ta ? 'அனுபல்லவி (விருப்பம்; பல்லவிக்குப் பின் ஒருமுறை)' : 'Anupallavi (optional; sung once, after the pallavi)'}</span>
		<div class="field">
			<textarea bind:value={anupallavi} rows="3" lang="ta" maxlength="2000"></textarea>
			<ol class="counts" aria-label={ta ? 'அசைகள்' : 'Syllables'}>{#each counts(anupallavi) as c, i (i)}<li>{c}</li>{/each}</ol>
		</div>
	</label>
	{#each stanzas as _, i (i)}
		<div class="blk">
			<div class="row">
				<span lang={ta ? 'ta' : 'en'}>{ta ? `சரணம் ${i + 1}` : `Stanza ${i + 1}`}</span>
				<span class="tools">
					<button type="button" onclick={() => move(i, -1)} disabled={i === 0} aria-label={ta ? 'மேலே' : 'Move up'}>↑</button>
					<button type="button" onclick={() => move(i, 1)} disabled={i === stanzas.length - 1} aria-label={ta ? 'கீழே' : 'Move down'}>↓</button>
					<button type="button" onclick={() => (stanzas = stanzas.filter((__, k) => k !== i))} disabled={stanzas.length === 1} aria-label={ta ? 'நீக்கு' : 'Remove'}>✕</button>
				</span>
			</div>
			<div class="field">
				<textarea bind:value={stanzas[i]} rows="4" lang="ta" maxlength="2000"></textarea>
				<ol class="counts">{#each counts(stanzas[i]) as c, k (k)}<li>{c}</li>{/each}</ol>
			</div>
		</div>
	{/each}
	<button type="button" onclick={() => (stanzas = [...stanzas, ''])}>+ {ta ? 'சரணம்' : 'Stanza'}</button>
	<label class="blk">
		<span lang={ta ? 'ta' : 'en'}>{ta ? 'இந்தப் பதிப்பில் என்ன மாறியது (விருப்பம்)' : 'What changed in this version (optional)'}</span>
		<input bind:value={note} maxlength="500" />
	</label>
	{#if err}<p class="err" role="alert">{err}</p>{/if}
	<div class="acts">
		<button type="submit" class="primary" disabled={busy}>{ta ? 'புதிய பதிப்பாகச் சேமி' : 'Save as new version'}</button>
		<button type="button" onclick={oncancel}>{ta ? 'ரத்து' : 'Cancel'}</button>
	</div>
</form>

<style>
	.ed { display: flex; flex-direction: column; gap: 0.9rem; align-items: flex-start; }
	.hint { margin: 0; font-size: 0.85rem; color: var(--muted); }
	[lang='ta'] { font-family: var(--tamil); }
	.blk { display: flex; flex-direction: column; gap: 0.3rem; width: 100%; }
	.blk > span, .row > span:first-child { font-size: 0.78rem; font-weight: 700; color: var(--muted); }
	.row { display: flex; justify-content: space-between; align-items: center; }
	.tools { display: flex; gap: 0.25rem; }
	.tools button { min-height: 30px; padding: 0.1rem 0.55rem; }
	.field { display: flex; gap: 0.5rem; }
	textarea { flex: 1; font-size: 1.02rem; line-height: 1.6; padding: 0.5rem 0.7rem; border: 1px solid var(--line); border-radius: var(--r-s); background: var(--surface); color: inherit; resize: vertical; font-family: var(--tamil); }
	.counts { list-style: none; margin: 0; padding: 0.55rem 0 0; font-size: 0.75rem; line-height: calc(1.02rem * 1.6); color: var(--muted); font-variant-numeric: tabular-nums; min-width: 1.5rem; text-align: right; }
	input { width: 100%; box-sizing: border-box; font: inherit; padding: 0.5rem 0.7rem; border: 1px solid var(--line); border-radius: var(--r-s); background: var(--surface); color: inherit; }
	button { font: inherit; font-size: 0.85rem; font-weight: 600; padding: 0.4rem 0.9rem; border-radius: 999px; border: 1px solid var(--line); background: var(--surface); color: inherit; cursor: pointer; min-height: 38px; }
	button:disabled { opacity: 0.45; cursor: default; }
	.primary { background: var(--ink); color: var(--surface); border-color: var(--ink); }
	.acts { display: flex; gap: 0.5rem; }
	.err { color: var(--bad); margin: 0; }
</style>
