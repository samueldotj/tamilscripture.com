// The Tamil psalm songs workshop's data (docs/feature_psalm_songs.md §3). Every
// workshop call is an RPC with the user's session; the security-definer functions
// in supabase/migrations/20261221100000_psalm_songs.sql enforce who may do what.
// Published songs are read without supabase-js (publishedSongs), so the psalms
// page does not load the client for anonymous readers.
import { sb } from '$lib/supabase/client';
import { SUPABASE_ANON_KEY, SUPABASE_URL } from '$lib/supabase/config';
import type { Lyrics, Music } from './syllables';

// Two stages before publishing (20261223100000_psalm_songs_two_stages.sql): the
// poet, composer and reviewers work together in the draft, then one final review.
export type Stage = 'draft' | 'review' | 'published';
export type SongRole = 'poet' | 'composer' | 'reviewer' | 'moderator';

export const STAGES: Stage[] = ['draft', 'review', 'published'];
/** Names of the stages, and of the four older ones that history and comments
 * written before the change to two stages (21 Dec 2026) still carry. */
export const STAGE_NAMES: Record<string, { en: string; ta: string }> = {
	draft: { en: 'Draft', ta: 'வரைவு' },
	review: { en: 'Final review', ta: 'இறுதி மதிப்பாய்வு' },
	published: { en: 'Published', ta: 'வெளியிடப்பட்டது' },
	lyrics: { en: 'Lyrics', ta: 'பாடல் வரிகள்' },
	theology: { en: 'Theology', ta: 'இறையியல்' },
	music: { en: 'Music', ta: 'இசை' },
	final: { en: 'Final', ta: 'இறுதி' }
};
export const stageName = (s: string | null | undefined, ta: boolean) => (s ? (STAGE_NAMES[s]?.[ta ? 'ta' : 'en'] ?? s) : '');

export interface SongRow {
	id: string;
	psalm: number;
	title: string;
	stage: Stage;
	poet_name: string;
	composer_name: string | null;
	lyrics_version: number | null;
	music_version: number | null;
	open_comments: number;
	created_at: string;
	updated_at: string;
}

export interface SongVersion {
	kind: 'lyrics' | 'music';
	n: number;
	body: Lyrics | Music;
	note: string | null;
	author_name: string;
	created_at: string;
}

export interface SongComment {
	id: string;
	parent_id: string | null;
	anchor: string;
	stage: string;
	lyrics_version: number | null;
	music_version: number | null;
	author: string;
	author_name: string;
	body: string;
	resolved: boolean;
	resolved_by_name: string | null;
	deleted: boolean;
	created_at: string;
	edited_at: string | null;
}

export interface SongEvent {
	action: 'create' | 'lyrics' | 'music' | 'submit' | 'approve' | 'send_back' | 'publish' | 'unpublish' | 'retitle';
	from_stage: string | null;
	to_stage: string | null;
	note: string | null;
	actor_name: string;
	at: string;
}

export interface SongDetail {
	song: {
		id: string;
		psalm: number;
		title: string;
		stage: Stage;
		poet: string;
		poet_name: string;
		composer: string | null;
		composer_name: string | null;
		lyrics_version: number | null;
		music_version: number | null;
		approved_by_name: string | null;
		approved_at: string | null;
		published_at: string | null;
		created_at: string;
		updated_at: string;
	};
	versions: SongVersion[];
	comments: SongComment[];
	events: SongEvent[];
	me: { id: string; roles: SongRole[] };
}

export interface PublishedSong {
	id: string;
	title: string;
	poet: string;
	composer: string | null;
	lyrics: Lyrics;
	music: Music | null;
	published_at: string;
}

async function rpc<T>(fn: string, args: Record<string, unknown> = {}): Promise<T> {
	const { data, error } = await (await sb()).rpc(fn, args);
	if (error) throw new Error(error.message.replace(/^.*?: /, '').trim() || error.message);
	return data as T;
}

export const mySongRoles = () => rpc<SongRole[]>('my_song_roles');
export const listSongs = (stage?: Stage) => rpc<SongRow[]>('psalm_song_list', { p_stage: stage ?? null });
export const getSong = (id: string) => rpc<SongDetail | null>('psalm_song_get', { p_song: id });
export const startSong = (psalm: number, title: string) => rpc<string>('psalm_song_start', { p_psalm: psalm, p_title: title });
export const retitleSong = (id: string, title: string) => rpc<void>('psalm_song_retitle', { p_song: id, p_title: title });
export const saveLyrics = (id: string, body: Lyrics, note?: string) =>
	rpc<number>('psalm_song_save_lyrics', { p_song: id, p_body: body, p_note: note || null });
export const saveMusic = (id: string, body: Music, note?: string) =>
	rpc<number>('psalm_song_save_music', { p_song: id, p_body: body, p_note: note || null });
export const submitForReview = (id: string, note?: string) => rpc<Stage>('psalm_song_submit', { p_song: id, p_note: note || null });
export const approve = (id: string, note?: string) => rpc<string>('psalm_song_approve', { p_song: id, p_note: note || null });
export const publish = (id: string, note?: string) => rpc<Stage>('psalm_song_publish', { p_song: id, p_note: note || null });
export const sendBack = (id: string, to: Stage, note: string) => rpc<void>('psalm_song_send_back', { p_song: id, p_to: to, p_note: note });
export const comment = (id: string, anchor: string, body: string, parent?: string) =>
	rpc<string>('psalm_song_comment', { p_song: id, p_anchor: anchor, p_body: body, p_parent: parent ?? null });
export const editComment = (id: string, body: string) => rpc<void>('psalm_song_edit_comment', { p_id: id, p_body: body });
export const deleteComment = (id: string) => rpc<void>('psalm_song_delete_comment', { p_id: id });
export const resolveComment = (id: string, resolved: boolean) => rpc<void>('psalm_song_resolve', { p_id: id, p_resolved: resolved });

export interface SongRoleMember {
	user_id: string;
	display_name: string | null;
	email: string;
	roles: SongRole[];
}
export const listSongRoles = () => rpc<SongRoleMember[]>('list_song_roles');
export const grantSongRole = (email: string, role: 'poet' | 'composer' | 'reviewer') =>
	rpc<string>('grant_song_role_by_email', { p_email: email, p_role: role });
export const revokeSongRole = (user: string, role: string) => rpc<void>('revoke_song_role', { p_user: user, p_role: role });

const published = new Map<number, Promise<PublishedSong[]>>();

/** Published Tamil songs of a psalm, for "Sing this psalm". Plain PostgREST, no client. */
export function publishedSongs(psalm: number, f: typeof fetch = fetch): Promise<PublishedSong[]> {
	let p = published.get(psalm);
	if (!p) {
		p = f(`${SUPABASE_URL}/rest/v1/rpc/published_psalm_songs`, {
			method: 'POST',
			headers: { apikey: SUPABASE_ANON_KEY, 'content-type': 'application/json' },
			body: JSON.stringify({ p_psalm: psalm })
		})
			.then((r) => (r.ok ? r.json() : []))
			.then((x) => (Array.isArray(x) ? (x as PublishedSong[]) : []))
			.catch(() => []);
		published.set(psalm, p);
	}
	return p;
}

/** Comment anchors: the whole song, the pallavi, the anupallavi, a stanza (1-based) or the music. */
export function anchorName(anchor: string, ta: boolean): string {
	if (anchor === 'general') return ta ? 'பொது' : 'General';
	if (anchor === 'pallavi') return ta ? 'பல்லவி' : 'Pallavi';
	if (anchor === 'anupallavi') return ta ? 'அனுபல்லவி' : 'Anupallavi';
	if (anchor === 'music') return ta ? 'இசை' : 'Music';
	const n = anchor.split(':')[1];
	return ta ? `சரணம் ${n}` : `Stanza ${n}`;
}
