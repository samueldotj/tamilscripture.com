<script lang="ts">
	// Comment threads on one part of a song (docs/feature_psalm_songs.md §6): the
	// pallavi, the anupallavi, a stanza, the music or the song as a whole. Anyone signed in writes and
	// replies; the commenter, the song's poet or composer, and reviewers resolve.
	import { comment, deleteComment, editComment, resolveComment, stageName, type SongComment, type SongDetail } from './repo';

	let {
		detail,
		anchor,
		ta,
		onchange
	}: { detail: SongDetail; anchor: string; ta: boolean; onchange: () => Promise<void> } = $props();

	const all = $derived(detail.comments.filter((c) => c.anchor === anchor));
	const threads = $derived(all.filter((c) => !c.parent_id));
	const repliesOf = (id: string) => all.filter((c) => c.parent_id === id);
	const open = $derived(threads.filter((t) => !t.resolved && !t.deleted).length);
	const isReviewer = $derived(detail.me.roles.includes('reviewer'));
	const canResolve = (c: SongComment) =>
		c.author === detail.me.id || detail.song.poet === detail.me.id || detail.song.composer === detail.me.id || isReviewer;

	let expanded = $state(false);
	let showResolved = $state(false);
	let draft = $state('');
	let replyTo = $state<string | null>(null);
	let reply = $state('');
	let editing = $state<string | null>(null);
	let editText = $state('');
	let busy = $state(false);
	let err = $state('');

	$effect(() => {
		if (open > 0) expanded = true;
	});

	async function run(f: () => Promise<unknown>) {
		busy = true;
		err = '';
		try {
			await f();
			await onchange();
			return true;
		} catch (e) {
			err = (e as Error).message;
			return false;
		} finally {
			busy = false;
		}
	}
	async function post(e: Event) {
		e.preventDefault();
		if (!draft.trim()) return;
		if (await run(() => comment(detail.song.id, anchor, draft))) draft = '';
	}
	async function postReply(e: Event, parent: string) {
		e.preventDefault();
		if (!reply.trim()) return;
		if (await run(() => comment(detail.song.id, anchor, reply, parent))) {
			reply = '';
			replyTo = null;
		}
	}
	async function saveEdit(e: Event, id: string) {
		e.preventDefault();
		if (await run(() => editComment(id, editText))) editing = null;
	}

	function versionTag(c: SongComment): string {
		const parts: string[] = [];
		if (anchor === 'music') {
			if (c.music_version) parts.push(`${ta ? 'இசை' : 'music'} v${c.music_version}`);
		} else if (c.lyrics_version) parts.push(`${ta ? 'வரிகள்' : 'lyrics'} v${c.lyrics_version}`);
		return parts.join(' · ');
	}
	const stale = (c: SongComment) =>
		anchor === 'music' ? c.music_version !== detail.song.music_version : c.lyrics_version !== detail.song.lyrics_version;
	const when = (s: string) => new Date(s).toLocaleString(ta ? 'ta-IN' : 'en-GB', { dateStyle: 'medium', timeStyle: 'short' });
	const shown = $derived(threads.filter((t) => showResolved || !t.resolved));
	const resolvedCount = $derived(threads.filter((t) => t.resolved && !t.deleted).length);
</script>

<div class="thread" class:has-open={open > 0}>
	<button type="button" class="toggle" aria-expanded={expanded} onclick={() => (expanded = !expanded)} lang={ta ? 'ta' : 'en'}>
		💬
		{#if open}<strong>{open} {ta ? 'திறந்த கருத்து' : open === 1 ? 'open comment' : 'open comments'}</strong>
		{:else if threads.length}{threads.length} {ta ? 'கருத்து' : threads.length === 1 ? 'comment' : 'comments'}
		{:else}{ta ? 'கருத்து சொல்' : 'Comment'}{/if}
	</button>

	{#if expanded}
		<div class="body">
			{#each shown as t (t.id)}
				<article class="c" class:resolved={t.resolved}>
					<header>
						<b>{t.author_name}</b>
						<span class="meta">{when(t.created_at)}{#if t.edited_at && !t.deleted} · {ta ? 'திருத்தப்பட்டது' : 'edited'}{/if}</span>
						{#if versionTag(t)}<span class="tag" class:stale={stale(t)} title={stale(t) ? (ta ? 'பழைய பதிப்பில் எழுதியது' : 'Written on an earlier version') : ''}>{versionTag(t)}</span>{/if}
						<span class="tag">{stageName(t.stage, ta)}</span>
						{#if t.resolved && !t.deleted}<span class="tag ok">✓ {ta ? 'தீர்ந்தது' : 'resolved'}{#if t.resolved_by_name} · {t.resolved_by_name}{/if}</span>{/if}
					</header>
					{#if t.deleted}
						<p class="deleted">{ta ? 'நீக்கப்பட்ட கருத்து' : 'Comment deleted'}</p>
					{:else if editing === t.id}
						<form onsubmit={(e) => saveEdit(e, t.id)}>
							<textarea bind:value={editText} rows="3" maxlength="4000"></textarea>
							<div class="acts"><button type="submit" disabled={busy}>{ta ? 'சேமி' : 'Save'}</button><button type="button" onclick={() => (editing = null)}>{ta ? 'ரத்து' : 'Cancel'}</button></div>
						</form>
					{:else}
						<p class="text">{t.body}</p>
					{/if}
					{#each repliesOf(t.id) as r (r.id)}
						<div class="reply">
							<header><b>{r.author_name}</b> <span class="meta">{when(r.created_at)}</span></header>
							{#if r.deleted}<p class="deleted">{ta ? 'நீக்கப்பட்டது' : 'Deleted'}</p>
							{:else if editing === r.id}
								<form onsubmit={(e) => saveEdit(e, r.id)}>
									<textarea bind:value={editText} rows="2" maxlength="4000"></textarea>
									<div class="acts"><button type="submit" disabled={busy}>{ta ? 'சேமி' : 'Save'}</button><button type="button" onclick={() => (editing = null)}>{ta ? 'ரத்து' : 'Cancel'}</button></div>
								</form>
							{:else}
								<p class="text">{r.body}</p>
								{#if r.author === detail.me.id}
									<div class="acts small">
										<button type="button" onclick={() => { editing = r.id; editText = r.body; }}>{ta ? 'திருத்து' : 'Edit'}</button>
										<button type="button" onclick={() => run(() => deleteComment(r.id))}>{ta ? 'நீக்கு' : 'Delete'}</button>
									</div>
								{/if}
							{/if}
						</div>
					{/each}
					{#if !t.deleted}
						{#if replyTo === t.id}
							<form class="replyform" onsubmit={(e) => postReply(e, t.id)}>
								<textarea bind:value={reply} rows="2" maxlength="4000" placeholder={ta ? 'பதில் எழுதுங்கள்' : 'Write a reply'}></textarea>
								<div class="acts"><button type="submit" class="primary" disabled={busy || !reply.trim()}>{ta ? 'பதில்' : 'Reply'}</button><button type="button" onclick={() => (replyTo = null)}>{ta ? 'ரத்து' : 'Cancel'}</button></div>
							</form>
						{:else}
							<div class="acts small">
								<button type="button" onclick={() => { replyTo = t.id; reply = ''; }}>{ta ? 'பதில்' : 'Reply'}</button>
								{#if canResolve(t)}
									<button type="button" onclick={() => run(() => resolveComment(t.id, !t.resolved))}>{t.resolved ? (ta ? 'மீண்டும் திற' : 'Reopen') : ta ? 'தீர்ந்தது' : 'Resolve'}</button>
								{/if}
								{#if t.author === detail.me.id}
									<button type="button" onclick={() => { editing = t.id; editText = t.body; }}>{ta ? 'திருத்து' : 'Edit'}</button>
									<button type="button" onclick={() => run(() => deleteComment(t.id))}>{ta ? 'நீக்கு' : 'Delete'}</button>
								{/if}
							</div>
						{/if}
					{/if}
				</article>
			{/each}
			{#if resolvedCount && !showResolved}
				<button type="button" class="link" onclick={() => (showResolved = true)}>{ta ? `தீர்ந்த ${resolvedCount} கருத்துகளைக் காட்டு` : `Show ${resolvedCount} resolved`}</button>
			{/if}
			<form class="new" onsubmit={post}>
				<textarea bind:value={draft} rows="2" maxlength="4000" placeholder={ta ? 'இந்தப் பகுதியைப் பற்றி கருத்து எழுதுங்கள்' : 'Comment on this part'}></textarea>
				<button type="submit" class="primary" disabled={busy || !draft.trim()}>{ta ? 'கருத்து' : 'Comment'}</button>
			</form>
			{#if err}<p class="err" role="alert">{err}</p>{/if}
		</div>
	{/if}
</div>

<style>
	.thread { margin: 0.25rem 0 0.4rem; border-left: 2px solid var(--line); padding-left: 0.7rem; }
	.thread.has-open { border-left-color: var(--amber); }
	.toggle { border: 0; background: none; padding: 0.2rem 0; color: var(--muted); font: inherit; font-size: 0.82rem; cursor: pointer; }
	.toggle[lang='ta'] { font-family: var(--tamil); }
	.has-open .toggle strong { color: var(--amber); }
	.body { display: flex; flex-direction: column; gap: 0.6rem; margin-top: 0.3rem; }
	.c { background: var(--surface-2); border-radius: var(--r-s); padding: 0.55rem 0.7rem; }
	.c.resolved { opacity: 0.7; }
	header { display: flex; flex-wrap: wrap; gap: 0.25rem 0.5rem; align-items: baseline; font-size: 0.8rem; }
	.meta { color: var(--muted); font-size: 0.75rem; }
	.tag { font-size: 0.7rem; padding: 0 0.4rem; border-radius: 999px; background: var(--surface-3); color: var(--muted); }
	.tag.stale { background: var(--bad-soft); color: var(--bad); }
	.tag.ok { background: var(--good-soft); color: var(--good); }
	.text { margin: 0.3rem 0 0; white-space: pre-wrap; font-size: 0.92rem; line-height: 1.5; }
	:global(.thread .text), textarea { font-family: var(--tamil), var(--sans); }
	.deleted { margin: 0.3rem 0 0; font-style: italic; color: var(--muted); font-size: 0.85rem; }
	.reply { margin: 0.5rem 0 0 0.9rem; padding-left: 0.6rem; border-left: 2px solid var(--line); }
	.acts { display: flex; gap: 0.4rem; margin-top: 0.35rem; flex-wrap: wrap; }
	.acts.small button { font-size: 0.76rem; padding: 0.15rem 0.55rem; min-height: 28px; }
	button { font: inherit; font-size: 0.82rem; padding: 0.3rem 0.8rem; border-radius: 999px; border: 1px solid var(--line); background: var(--surface); color: inherit; cursor: pointer; min-height: 32px; }
	button:disabled { opacity: 0.5; cursor: default; }
	.primary { background: var(--ink); color: var(--surface); border-color: var(--ink); }
	.link { border: 0; background: none; color: var(--accent); padding: 0; min-height: 0; text-align: left; }
	textarea { width: 100%; box-sizing: border-box; font-size: 0.92rem; padding: 0.45rem 0.6rem; border: 1px solid var(--line); border-radius: var(--r-s); background: var(--surface); color: inherit; resize: vertical; }
	.new { display: flex; flex-direction: column; gap: 0.35rem; align-items: flex-start; }
	.replyform { margin: 0.5rem 0 0 0.9rem; }
	.err { color: var(--bad); font-size: 0.85rem; margin: 0; }
</style>
