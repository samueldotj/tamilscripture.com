<script lang="ts">
	// "Suggest a correction" for one commentary unit (docs/feature_commentary.md,
	// "Corrections"): one control, its paragraphs offered as choices with the
	// Tamil as it stands and the English under it, as dictionary articles have
	// it. With `badge`, the draft or community badge goes beside it, for places
	// without a CommentaryFoot (the verse page). Psalms pass a whole tab's
	// paragraphs as one unit, so the control starts again when they change.
	import SuggestControl from '$lib/community/SuggestControl.svelte';
	import Provenance from '$lib/community/Provenance.svelte';
	import { commentaryTarget } from '$lib/community/repo';
	import type { CommentaryUnit } from './load';

	let { unit, lang, badge = false }: { unit: CommentaryUnit; lang: 'ta' | 'en'; badge?: boolean } = $props();

	const ta = $derived(lang === 'ta');
	const hasTa = $derived(unit.paragraphs.some((p) => p.ta));
	const corrected = $derived(unit.paragraphs.some((p) => p.ta_source === 'community' || p.ta_source === 'owner'));
	const choices = $derived(
		unit.paragraphs.map((p, i) => {
			const text = (p.ta ?? p.text).replace(/\s+/g, ' ');
			return { target: commentaryTarget(p.id), current: p.ta ?? '', source: p.text, label: `${i + 1}. ${text.length > 70 ? text.slice(0, 70) + '…' : text}` };
		})
	);
</script>

<div class="cs">
	{#if badge && ta && hasTa}<Provenance kind={corrected ? 'community' : 'draft'} {lang} />{/if}
	{#key unit.id + (unit.paragraphs[0]?.id ?? '')}<SuggestControl {choices} {lang} />{/key}
</div>

<style>
	.cs { display: flex; align-items: center; gap: 0.6rem; flex-wrap: wrap; }
	.cs:has(:global(form)) { display: grid; justify-items: start; }
</style>
