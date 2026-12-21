<script lang="ts">
	// Sign-in gate for the song workshop: any signed-in user reads drafts and comments.
	import { page } from '$app/state';
	import { goto } from '$app/navigation';
	import { session } from '$lib/supabase/session.svelte';

	let { children } = $props();
	$effect(() => {
		if (session.ready && !session.signedIn) goto(`/signin?next=${encodeURIComponent(page.url.pathname)}`, { replaceState: true });
	});
</script>

<svelte:head><meta name="robots" content="noindex" /></svelte:head>

{#if session.ready && session.signedIn}
	{@render children()}
{:else}
	<p class="muted">…</p>
{/if}

<style>
	.muted { color: var(--muted); }
</style>
