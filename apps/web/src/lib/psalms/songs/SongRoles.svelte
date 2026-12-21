<script lang="ts">
	// Moderators give and take the song workshop's roles (docs/feature_psalm_songs.md §2):
	// poet, composer and reviewer, any combination per person.
	import { onMount } from 'svelte';
	import { grantSongRole, listSongRoles, revokeSongRole, type SongRoleMember } from './repo';

	let { ta }: { ta: boolean } = $props();
	const L = $derived(ta ? 'ta' : 'en');
	const ROLES = [
		['poet', 'Poet', 'கவிஞர்'],
		['composer', 'Composer', 'இசையமைப்பாளர்'],
		['reviewer', 'Reviewer', 'மதிப்பாய்வாளர்']
	] as const;

	let people = $state<SongRoleMember[]>([]);
	let email = $state('');
	let role = $state<'poet' | 'composer' | 'reviewer'>('poet');
	let msg = $state('');
	let err = $state('');

	async function load() {
		try { people = await listSongRoles(); } catch (e) { err = (e as Error).message; }
	}
	onMount(load);

	async function grant(e: Event) {
		e.preventDefault();
		msg = ''; err = '';
		try {
			await grantSongRole(email.trim(), role);
			const r = ROLES.find((x) => x[0] === role)!;
			msg = ta ? `${email.trim()} இப்போது ${r[2]}.` : `${email.trim()} is now a ${r[1].toLowerCase()}.`;
			email = '';
			await load();
		} catch (e2) { err = (e2 as Error).message; }
	}
	async function revoke(u: string, r: string) {
		msg = ''; err = '';
		try { await revokeSongRole(u, r); await load(); } catch (e) { err = (e as Error).message; }
	}
	const name = (r: string) => { const x = ROLES.find((y) => y[0] === r); return x ? x[ta ? 2 : 1] : r; };
</script>

<section class="songs">
	<h2 lang={L}>{ta ? 'சங்கீதப் பாடல் பட்டறை' : 'Psalm song workshop'}</h2>
	<p class="muted small" lang={L}>
		{ta ? 'கவிஞர்கள் பாடல்களைத் தொடங்கி வரிகளை எழுதுகிறார்கள், இசையமைப்பாளர்கள் இசை அமைக்கிறார்கள், மதிப்பாய்வாளர்கள் (இறையியல் உட்பட) கருத்து சொல்லி இறுதி மதிப்பாய்வு செய்கிறார்கள். மதிப்பீட்டாளர்கள் வெளியிடுகிறார்கள்.' : 'Poets start songs and write lyrics, composers set the music, reviewers (theology included) comment and do the final review. Moderators publish.'}
		<a href="/psalms/workshop">{ta ? 'பட்டறைக்குச் செல்' : 'Open the workshop'} ›</a>
	</p>
	<form class="appoint" onsubmit={grant}>
		<label><span lang={L}>{ta ? 'மின்னஞ்சல்' : 'Email'}</span><input type="email" bind:value={email} required placeholder="name@example.com" /></label>
		<label><span lang={L}>{ta ? 'பங்கு' : 'Role'}</span>
			<select bind:value={role}>{#each ROLES as r (r[0])}<option value={r[0]}>{ta ? r[2] : r[1]}</option>{/each}</select>
		</label>
		<button type="submit" class="primary" lang={L}>{ta ? 'நியமி' : 'Appoint'}</button>
	</form>
	{#if err}<p class="err" role="alert">{err}</p>{/if}
	{#if msg}<p class="ok">{msg}</p>{/if}
	{#if people.length}
		<table>
			<thead><tr><th lang={L}>{ta ? 'பெயர்' : 'Name'}</th><th>Email</th><th lang={L}>{ta ? 'பங்குகள்' : 'Roles'}</th></tr></thead>
			<tbody>
				{#each people as p (p.user_id)}
					<tr>
						<td>{p.display_name ?? '—'}</td>
						<td>{p.email}</td>
						<td class="chips">
							{#each p.roles as r (r)}
								<span class="chip" lang={L}>{name(r)} <button type="button" onclick={() => revoke(p.user_id, r)} aria-label={ta ? `${name(r)} பங்கை நீக்கு` : `Remove ${name(r)}`}>✕</button></span>
							{/each}
						</td>
					</tr>
				{/each}
			</tbody>
		</table>
	{/if}
</section>

<style>
	.songs { margin-top: 2.5rem; }
	h2 { font-size: 1.2rem; margin: 0 0 0.4rem; }
	[lang='ta'] { font-family: var(--tamil); }
	.appoint { display: flex; flex-wrap: wrap; gap: 0.7rem; align-items: end; max-width: 44rem; margin-top: 0.8rem; }
	.appoint label { display: grid; gap: 0.25rem; }
	.appoint label:first-child { flex: 1; min-width: 16rem; }
	.appoint label span { font-size: 0.72rem; font-weight: 700; letter-spacing: 0.06em; text-transform: uppercase; color: var(--muted); }
	input, select { font: inherit; padding: 0.5rem 0.7rem; border: 1px solid var(--line); border-radius: var(--r-s); background: var(--surface); color: inherit; min-height: 42px; }
	button { font: inherit; font-size: 0.85rem; font-weight: 600; padding: 0.5rem 1rem; border-radius: 999px; border: 1px solid var(--line); background: var(--surface); color: inherit; cursor: pointer; min-height: 40px; }
	.primary { background: var(--ink); color: var(--surface); border-color: var(--ink); }
	table { border-collapse: collapse; margin-top: 1.2rem; max-width: 48rem; width: 100%; }
	th, td { text-align: left; padding: 0.5rem 0.6rem; border-bottom: 1px solid var(--line); font-size: 0.92rem; }
	th { font-size: 0.72rem; letter-spacing: 0.06em; text-transform: uppercase; color: var(--muted); }
	.chips { display: flex; flex-wrap: wrap; gap: 0.3rem; }
	.chip { display: inline-flex; align-items: center; gap: 0.2rem; padding: 0.1rem 0.2rem 0.1rem 0.6rem; border-radius: 999px; background: var(--surface-3); font-size: 0.82rem; }
	.chip button { min-height: 24px; padding: 0 0.4rem; border: 0; background: none; font-size: 0.75rem; }
	.muted { color: var(--muted); margin: 0; }
	.small { font-size: 0.85rem; }
	.err { color: var(--bad); }
	.ok { color: var(--good); }
</style>
