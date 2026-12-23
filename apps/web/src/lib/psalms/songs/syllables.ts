// Tamil psalm song lyrics and melodies (docs/feature_psalm_songs.md §4): the song's
// types, and Tamil lyrics split into sung syllables and lined up with a melody's
// notes. The melody itself is western ABC notation (western.ts). No DOM or audio,
// so the workshop, "Sing this psalm" and the player share it.

export interface Music {
	notation: 'western';
	/** The key ("G", "Bb", "F#m") and time signature ("4/4"). */
	key: string;
	meter: string;
	/** Quarter notes a minute. */
	tempo?: number;
	/** ABC note lines, one per lyric line. */
	pallavi?: string[];
	anupallavi?: string[];
	stanza: string[];
	notes?: string;
}

export interface Lyrics {
	pallavi?: string | null;
	/** Sung once, after the first pallavi, to its own melody. */
	anupallavi?: string | null;
	stanzas: string[];
}

export type Cell =
	| { kind: 'note'; label: string; octave: number; semitone: number; start: number; dur: number; syllable: boolean }
	| { kind: 'hold'; start: number; dur: number }
	| { kind: 'rest'; start: number; dur: number }
	| { kind: 'bar'; double: boolean };

export interface ParsedLine {
	cells: Cell[];
	/** Quarter notes in the line. */
	units: number;
	/** Notes that start a syllable. */
	slots: number;
	errors: string[];
}

// ---- Tamil syllables -------------------------------------------------------------

/** Paamaalai's singing rules (feature_psalms_explorer.md §11). */
const OVERRIDES: Record<string, string[]> = {
	'இயேசு': ['இயே', 'சு'],
	'இயேசுவே': ['இயே', 'சு', 'வே'],
	'இயேசுவின்': ['இயே', 'சு', 'வின்'],
	'கிறிஸ்து': ['கிறிஸ்', 'து'],
	'கிறிஸ்துவே': ['கிறிஸ்', 'து', 'வே'],
	'கிறிஸ்துவின்': ['கிறிஸ்', 'து', 'வின்'],
	'கிரீடம்': ['கிரீ', 'டம்'],
	'திரியேக': ['திரி', 'யே', 'க']
};

const isMark = (c: number) => (c >= 0x0bbe && c <= 0x0bcd) || c === 0x0bd7;
const isTamil = (c: number) => c >= 0x0b80 && c <= 0x0bff;
const PULLI = '\u0bcd';

/** A hyphen between two letters of a word is the poet's syllable mark
 *  ("இயே-சு"): the pieces are then the word's syllables, as written. */
const MARK = /(?<=\S)-(?=\S)/;

/** A line as read: the poet's syllable marks taken out ("இயே-சு" → "இயேசு").
 *  A dash with a space on either side is punctuation and stays. */
export const readText = (line: string) => line.replace(/(?<=\S)-(?=\S)/g, '');

/** A Tamil word as sung: a letter with its vowel sign is a syllable, and a
 *  consonant with pulli (or ஃ) closes the syllable before it. The poet can mark
 *  the syllables of a word with hyphens instead (MARK); a word with no letter
 *  in it (a dash, a stray mark) is not sung. */
export function wordSyllables(word: string): string[] {
	if (!/[\p{L}\p{N}]/u.test(word)) return [];
	if (MARK.test(word)) {
		const parts = word.split(MARK).filter((x) => x);
		// A piece with no letter ("கர்த்தர்-!") belongs with the piece before it.
		const out: string[] = [];
		for (const x of parts) {
			if (out.length && !/[\p{L}\p{N}]/u.test(x)) out[out.length - 1] += x;
			else out.push(x);
		}
		return out;
	}
	const bare = word.replace(/[^\u0b80-\u0bff]/g, '');
	if (OVERRIDES[bare]) {
		const parts = [...OVERRIDES[bare]];
		// Keep punctuation around the word on its first and last syllable.
		const lead = word.slice(0, word.indexOf(bare[0]));
		const tail = word.slice(word.lastIndexOf(bare[bare.length - 1]) + 1);
		parts[0] = lead + parts[0];
		parts[parts.length - 1] += tail;
		return parts;
	}
	const clusters: string[] = [];
	for (const ch of word) {
		const c = ch.codePointAt(0)!;
		if (clusters.length && (isMark(c) || !isTamil(c))) clusters[clusters.length - 1] += ch;
		else clusters.push(ch);
	}
	if (!clusters.some((x) => isTamil(x.codePointAt(0)!))) return word ? [word] : [];
	const out: string[] = [];
	let pending = ''; // a closing consonant with nothing before it yet ("ஸ்ரீ")
	for (const cl of clusters) {
		const closes = cl.includes(PULLI) || cl.startsWith('ஃ');
		if (closes && out.length) out[out.length - 1] += cl;
		else if (closes) pending += cl;
		else { out.push(pending + cl); pending = ''; }
	}
	if (pending) out.length ? (out[out.length - 1] += pending) : out.push(pending);
	return out;
}

/** A line's syllables, with a trailing space marking the end of a word. */
export function lineSyllables(line: string): string[] {
	const out: string[] = [];
	for (const w of line.trim().split(/\s+/).filter(Boolean)) {
		const s = wordSyllables(w);
		if (!s.length) continue;
		out.push(...s.slice(0, -1), s[s.length - 1] + ' ');
	}
	return out;
}

/** Text lines of a stanza, pallavi or anupallavi, blank lines dropped. */
export function textLines(text: string | null | undefined): string[] {
	return (text ?? '').split('\n').map((l) => l.trim()).filter(Boolean);
}

/** The syllable written under each note cell of a melody line (by cell index).
 *  Too many syllables: the rest share the last note. Too few: later notes are
 *  sung on the last syllable and get nothing written. */
export function underlay(line: ParsedLine, syllables: string[]): Map<number, string> {
	const out = new Map<number, string>();
	const slots: number[] = [];
	line.cells.forEach((c, i) => { if (c.kind === 'note' && c.syllable) slots.push(i); });
	const n = Math.min(slots.length, syllables.length);
	for (let i = 0; i < n; i++) out.set(slots[i], syllables[i]);
	if (syllables.length > slots.length && slots.length) {
		const last = slots[slots.length - 1];
		out.set(last, out.get(last)! + syllables.slice(slots.length).join(''));
	}
	return out;
}

/** The melody line a lyric line is sung to: lines repeat when the stanza is
 *  longer than the melody (a two-line tune for a four-line stanza). */
export function melodyFor(melody: ParsedLine[], lineIndex: number): ParsedLine | undefined {
	return melody.length ? melody[lineIndex % melody.length] : undefined;
}
