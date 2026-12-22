<script lang="ts">
	// The published Tamil songs of a psalm under "Sing this psalm" (docs/feature_psalm_songs.md §7):
	// a chip per song when there are several, the raga and tala with the player, and the
	// lyrics with the swaras above them.
	import type { PublishedSong } from './repo';
	import SongSheet from './SongSheet.svelte';
	import SongPlayer from './SongPlayer.svelte';

	let { songs, ta }: { songs: PublishedSong[]; ta: boolean } = $props();
	let i = $state(0);
	let place = $state<{ block: string; line: number; cell: number } | null>(null);
	const song = $derived(songs[Math.min(i, songs.length - 1)]);
</script>

<div class="tamil">
	{#if songs.length > 1}
		<div class="pick" role="group" aria-label={ta ? 'பாடல்' : 'Song'}>
			{#each songs as s, k (s.id)}
				<button type="button" class:on={k === i} aria-pressed={k === i} onclick={() => { i = k; place = null; }} lang="ta">{s.title}</button>
			{/each}
		</div>
	{/if}
	{#key song.id}
		<h4 lang="ta">{song.title}</h4>
		{#if song.music}
			<SongPlayer lyrics={song.lyrics} music={song.music} title={song.title} {ta} bind:place />
		{/if}
		<SongSheet lyrics={song.lyrics} music={song.music} {ta} {place} />
		{#if song.music?.notes}<p class="note" lang="ta">{song.music.notes}</p>{/if}
		<p class="note" lang={ta ? 'ta' : 'en'}>
			{ta ? 'வரிகள்' : 'Words'}: {song.poet}{#if song.composer}{' · '}{ta ? 'இசை' : 'Music'}: {song.composer}{/if}
			· tamilscripture.com · <a href="/licences">CC BY 4.0</a>
		</p>
	{/key}
</div>

<style>
	.tamil { display: flex; flex-direction: column; gap: 0.9rem; }
	[lang='ta'] { font-family: var(--tamil); }
	h4 { margin: 0; font-size: 1.1rem; }
	.pick { display: flex; flex-wrap: wrap; gap: 0.35rem; }
	.pick button { min-height: 36px; padding: 0.25rem 0.75rem; border: var(--bw) solid var(--line-2); border-radius: 999px; background: var(--surface); color: var(--ink); font-size: 0.85rem; font-weight: 600; cursor: pointer; }
	.pick button.on { background: var(--accent); border-color: var(--accent); color: var(--on-accent); }
	.note { margin: 0; font-size: 0.8rem; color: var(--muted); }
</style>
