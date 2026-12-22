// Typed Carnatic notation for the Tamil psalm songs (docs/feature_psalm_songs.md §4).
// A composer writes one line of swaras per line of lyrics; this file parses it,
// splits Tamil lyrics into sung syllables, and lines the two up. It has no DOM or
// audio, so the workshop, "Sing this psalm" and the player share it.
//
// Notation, one melody line:
//   ஸ ரி க ம ப த நி     swaras (also S R G M P D N, or sa ri ga ma pa dha ni)
//   ரி1 க2 ம2 …          an explicit swarasthana; otherwise the raga's
//   ஸ'  ப.              ' an octave up, . an octave down (repeat for two)
//   ,  ;                hold one more unit, two more units
//   -                   rest for one unit
//   [ரி க]              notes sharing one unit (a faster passage)
//   (ப த)               notes sung on one syllable (a melisma)
//   |  ||               anga and avartanam lines, for reading only
// A unit is one note's time: `speed` units make a beat.

export interface RagaDef {
	id: string;
	ta: string;
	en: string;
	/** Swarasthana per swara: semitones above Sa for R, G, M, D, N. */
	sthana: Partial<Record<Swara, number>>;
	arohanam?: string;
	avarohanam?: string;
}

export type Swara = 'S' | 'R' | 'G' | 'M' | 'P' | 'D' | 'N';

/** Semitones above Sa for each named swarasthana. */
const STHANA: Record<string, number> = {
	S: 0, R1: 1, R2: 2, R3: 3, G1: 2, G2: 3, G3: 4, M1: 5, M2: 6, P: 7, D1: 8, D2: 9, D3: 10, N1: 9, N2: 10, N3: 11
};

function raga(id: string, ta: string, en: string, s: string, aro?: string, ava?: string): RagaDef {
	const sthana: Partial<Record<Swara, number>> = { S: 0, P: 7 };
	for (const k of s.split(' ')) sthana[k[0] as Swara] = STHANA[k];
	return { id, ta, en, sthana, arohanam: aro, avarohanam: ava };
}

/** Common ragas for songs, with the swarasthanas a plain ரி or க means in each. */
export const RAGAS: RagaDef[] = [
	raga('mayamalavagowla', 'மாயாமாளவகௌளை', 'Mayamalavagowla', 'R1 G3 M1 D1 N3', "ஸ ரி க ம ப த நி ஸ'", "ஸ' நி த ப ம க ரி ஸ"),
	raga('shankarabharanam', 'சங்கராபரணம்', 'Shankarabharanam', 'R2 G3 M1 D2 N3', "ஸ ரி க ம ப த நி ஸ'", "ஸ' நி த ப ம க ரி ஸ"),
	raga('kalyani', 'கல்யாணி', 'Kalyani', 'R2 G3 M2 D2 N3', "ஸ ரி க ம ப த நி ஸ'", "ஸ' நி த ப ம க ரி ஸ"),
	raga('kharaharapriya', 'கரகரப்பிரியா', 'Kharaharapriya', 'R2 G2 M1 D2 N2', "ஸ ரி க ம ப த நி ஸ'", "ஸ' நி த ப ம க ரி ஸ"),
	raga('harikambhoji', 'அரிகாம்போதி', 'Harikambhoji', 'R2 G3 M1 D2 N2', "ஸ ரி க ம ப த நி ஸ'", "ஸ' நி த ப ம க ரி ஸ"),
	raga('natabhairavi', 'நடபைரவி', 'Natabhairavi', 'R2 G2 M1 D1 N2', "ஸ ரி க ம ப த நி ஸ'", "ஸ' நி த ப ம க ரி ஸ"),
	raga('keeravani', 'கீரவாணி', 'Keeravani', 'R2 G2 M1 D1 N3', "ஸ ரி க ம ப த நி ஸ'", "ஸ' நி த ப ம க ரி ஸ"),
	raga('charukesi', 'சாருகேசி', 'Charukesi', 'R2 G3 M1 D1 N2', "ஸ ரி க ம ப த நி ஸ'", "ஸ' நி த ப ம க ரி ஸ"),
	raga('hanumatodi', 'தோடி', 'Todi', 'R1 G2 M1 D1 N2', "ஸ ரி க ம ப த நி ஸ'", "ஸ' நி த ப ம க ரி ஸ"),
	raga('shanmukhapriya', 'சண்முகப்பிரியா', 'Shanmukhapriya', 'R2 G2 M2 D1 N2', "ஸ ரி க ம ப த நி ஸ'", "ஸ' நி த ப ம க ரி ஸ"),
	raga('simhendramadhyamam', 'சிம்மேந்திரமத்யமம்', 'Simhendramadhyamam', 'R2 G2 M2 D1 N3', "ஸ ரி க ம ப த நி ஸ'", "ஸ' நி த ப ம க ரி ஸ"),
	raga('mohanam', 'மோகனம்', 'Mohanam', 'R2 G3 D2', "ஸ ரி க ப த ஸ'", "ஸ' த ப க ரி ஸ"),
	raga('hamsadhwani', 'ஹம்சத்வனி', 'Hamsadhwani', 'R2 G3 N3', "ஸ ரி க ப நி ஸ'", "ஸ' நி ப க ரி ஸ"),
	raga('hindolam', 'இந்தோளம்', 'Hindolam', 'G2 M1 D1 N2', "ஸ க ம த நி ஸ'", "ஸ' நி த ம க ஸ"),
	raga('madhyamavati', 'மத்யமாவதி', 'Madhyamavati', 'R2 M1 N2', "ஸ ரி ம ப நி ஸ'", "ஸ' நி ப ம ரி ஸ"),
	raga('abhogi', 'ஆபோகி', 'Abhogi', 'R2 G2 M1 D2', "ஸ ரி க ம த ஸ'", "ஸ' த ம க ரி ஸ"),
	raga('sriranjani', 'ஸ்ரீரஞ்சனி', 'Sriranjani', 'R2 G2 M1 D2 N2', "ஸ ரி க ம த நி ஸ'", "ஸ' நி த ம க ரி ஸ"),
	raga('shivaranjani', 'சிவரஞ்சனி', 'Shivaranjani', 'R2 G2 D2', "ஸ ரி க ப த ஸ'", "ஸ' த ப க ரி ஸ"),
	raga('revati', 'ரேவதி', 'Revati', 'R1 M1 N2', "ஸ ரி ம ப நி ஸ'", "ஸ' நி ப ம ரி ஸ"),
	raga('bilahari', 'பிலஹரி', 'Bilahari', 'R2 G3 M1 D2 N3', "ஸ ரி க ப த ஸ'", "ஸ' நி த ப ம க ரி ஸ"),
	raga('kambhoji', 'காம்போதி', 'Kambhoji', 'R2 G3 M1 D2 N2', "ஸ ரி க ம ப த ஸ'", "ஸ' நி த ப ம க ரி ஸ"),
	raga('sindhubhairavi', 'சிந்துபைரவி', 'Sindhubhairavi', 'R1 G2 M1 D1 N2', "ஸ ரி க ம ப த நி ஸ'", "நி த ப ம க ரி ஸ நி. ஸ")
];

export interface TalaDef {
	id: string;
	ta: string;
	en: string;
	/** Beats in each anga; their sum is the avartanam. */
	angas: number[];
}

export const TALAS: TalaDef[] = [
	{ id: 'adi', ta: 'ஆதி', en: 'Adi', angas: [4, 2, 2] },
	{ id: 'rupakam', ta: 'ரூபகம்', en: 'Rupakam', angas: [1, 2] },
	{ id: 'misra-chapu', ta: 'மிஸ்ர சாபு', en: 'Misra Chapu', angas: [3, 2, 2] },
	{ id: 'khanda-chapu', ta: 'கண்ட சாபு', en: 'Khanda Chapu', angas: [2, 3] },
	{ id: 'tisra-eka', ta: 'திஸ்ர ஏகம்', en: 'Tisra Eka', angas: [3] },
	{ id: 'chatusra-eka', ta: 'சதுஸ்ர ஏகம்', en: 'Chatusra Eka', angas: [4] }
];

export const SRUTIS = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'] as const;

/** Find a raga or tala by its id or either name, as typed. */
export function findRaga(name: string | undefined): RagaDef | undefined {
	const n = (name ?? '').trim().toLowerCase();
	return n ? RAGAS.find((r) => r.id === n || r.en.toLowerCase() === n || r.ta === name!.trim()) : undefined;
}
export function findTala(name: string | undefined): TalaDef | undefined {
	const n = (name ?? '').trim().toLowerCase();
	return n ? TALAS.find((t) => t.id === n || t.en.toLowerCase() === n || t.ta === name!.trim()) : undefined;
}

/** Defaults when a raga is not one we know: Shankarabharanam (the major scale). */
const DEFAULT_STHANA: Record<Swara, number> = { S: 0, R: 2, G: 4, M: 5, P: 7, D: 9, N: 11 };

export interface Music {
	/** How the melody lines are written; a body without it is sargam. */
	notation?: 'sargam' | 'western';
	/** Sargam: the raga and tala. Western: unused. */
	raga: string;
	tala: string;
	/** Western: the key ("G", "Bb", "F#m") and time signature ("4/4"). */
	key?: string;
	meter?: string;
	sruti?: string;
	tempo?: number;
	speed?: number;
	arohanam?: string;
	avarohanam?: string;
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
	| { kind: 'note'; swara?: Swara; label: string; octave: number; semitone: number; start: number; dur: number; syllable: boolean }
	| { kind: 'hold'; start: number; dur: number }
	| { kind: 'rest'; start: number; dur: number }
	| { kind: 'bar'; double: boolean };

export interface ParsedLine {
	cells: Cell[];
	/** Units in the line. */
	units: number;
	/** Notes that start a syllable. */
	slots: number;
	errors: string[];
}

const TA_LABEL: Record<Swara, string> = { S: 'ஸ', R: 'ரி', G: 'க', M: 'ம', P: 'ப', D: 'த', N: 'நி' };
const SWARA_RE = /^(ஸ|ச|ரி|க|ம|ப|த|நி|sa|ri|ga|ma|pa|dha|da|ni|s|r|g|m|p|d|n)([1-3])?('+|\.+)?/i;
const TOKEN_RE = /\|\||\||\[|\]|\(|\)|,|;|-|[^\s|[\](),;-]+/g;

function swaraOf(head: string): Swara {
	const h = head.toLowerCase();
	if (h === 'ஸ' || h === 'ச' || h.startsWith('s')) return 'S';
	if (h === 'ரி' || h.startsWith('r')) return 'R';
	if (h === 'க' || h.startsWith('g')) return 'G';
	if (h === 'ம' || h.startsWith('m')) return 'M';
	if (h === 'ப' || h.startsWith('p')) return 'P';
	if (h === 'த' || h.startsWith('d')) return 'D';
	return 'N';
}

/** Parse one line of swaras. Unknown words are reported, not fatal. */
export function parseLine(src: string, raga?: RagaDef): ParsedLine {
	const cells: Cell[] = [];
	const errors: string[] = [];
	const sthana = { ...DEFAULT_STHANA, ...(raga?.sthana ?? {}) };
	let t = 0;
	let fast: Cell[] | null = null; // notes inside [ ], timed when ] closes
	let melisma = false;
	let melismaStarted = false;

	const add = (c: Cell) => {
		if (fast && c.kind !== 'bar') fast.push(c);
		else {
			cells.push(c);
			if (c.kind !== 'bar') t += c.dur;
		}
	};
	const hold = (n: number) => {
		// A hold right after a note lengthens it on screen as its own cell, so
		// the player sees the note and the hold as one sound.
		add({ kind: 'hold', start: t, dur: n });
	};

	for (const tok of src.match(TOKEN_RE) ?? []) {
		if (tok === '|' || tok === '||') { cells.push({ kind: 'bar', double: tok === '||' }); continue; }
		if (tok === ',') { hold(1); continue; }
		if (tok === ';') { hold(2); continue; }
		if (tok === '-') { add({ kind: 'rest', start: t, dur: 1 }); continue; }
		if (tok === '[') { if (fast) errors.push('“[” inside “[”'); fast = []; continue; }
		if (tok === ']') {
			if (!fast) { errors.push('“]” without “[”'); continue; }
			const group = fast;
			fast = null;
			const share = group.length ? 1 / group.length : 1;
			for (const c of group) {
				if (c.kind === 'bar') continue;
				c.start = t;
				c.dur = share;
				cells.push(c);
				t += share;
			}
			continue;
		}
		if (tok === '(') { melisma = true; melismaStarted = false; continue; }
		if (tok === ')') { if (!melisma) errors.push('“)” without “(”'); melisma = false; continue; }
		// One token may hold several swaras written together: "ஸரிக".
		let rest = tok;
		while (rest) {
			const m = SWARA_RE.exec(rest);
			if (!m) { errors.push(`“${rest}” is not a swara`); break; }
			const swara = swaraOf(m[1]);
			const marks = m[3] ?? '';
			const octave = marks.startsWith("'") ? marks.length : marks.startsWith('.') ? -marks.length : 0;
			let semi = sthana[swara];
			if (m[2]) {
				const key = `${swara}${m[2]}`;
				if (key in STHANA) semi = STHANA[key];
				else errors.push(`“${m[1]}${m[2]}” is not a swarasthana`);
			}
			const syllable = !melisma || !melismaStarted;
			if (melisma) melismaStarted = true;
			add({ kind: 'note', swara, label: TA_LABEL[swara], octave, semitone: semi + 12 * octave, start: t, dur: 1, syllable });
			rest = rest.slice(m[0].length);
		}
	}
	if (fast) errors.push('“[” is not closed');
	if (melisma) errors.push('“(” is not closed');
	const slots = cells.filter((c) => c.kind === 'note' && c.syllable).length;
	return { cells, units: t, slots, errors };
}

/** Parse a whole melody (one entry per line of lyrics). */
export function parseMelody(lines: string[] | undefined, raga?: RagaDef): ParsedLine[] {
	return (lines ?? []).filter((l) => l.trim()).map((l) => parseLine(l, raga));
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

/** Hz of Sa for a sruti name, kept in a range most voices sing (≈196–370 Hz). */
export function saHz(sruti: string | undefined): number {
	const i = Math.max(0, SRUTIS.indexOf((sruti ?? 'C') as (typeof SRUTIS)[number]));
	const c4 = 261.6256;
	let f = c4 * Math.pow(2, i / 12);
	if (f > 370) f /= 2;
	return f;
}

/** The beat count of a line against the tala, for a gentle warning. */
export function beatsOf(line: ParsedLine, speed = 2): number {
	return line.units / Math.max(1, speed);
}
