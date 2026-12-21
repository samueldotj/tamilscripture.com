// Western notation for the Tamil psalm songs (docs/feature_psalm_songs.md §4): a
// composer may write a song's melody as ABC note text instead of sargam, one line
// per lyric line, with the key and time signature set once for the song. This
// parses the subset of ABC a melody needs into the same cells the sargam parser
// gives, so the syllable fit and the player work alike; abcjs draws the staff
// (StaffLine.svelte) from abcLine().
//
//   C D E F G A B c d e …   notes: C is middle C, lower case an octave up,
//                           ' an octave higher, , an octave lower
//   ^F _B =F               sharp, flat, natural (for the rest of the bar)
//   C2 C/ C3/2 C/2          lengths: a quarter note is 1
//   C>D  C<D               dotted pair
//   C2-C                   a tie: one sound across the bar
//   (C D E)                notes sung on one syllable (a slur)
//   (3CDE                  a triplet
//   [CEG]                  a chord (its top note is sung)
//   z                      a rest
//   | || |] |: :|          bar lines
import type { Cell, ParsedLine } from './sargam';

export const KEYS = ['C', 'G', 'D', 'A', 'E', 'B', 'F#', 'F', 'Bb', 'Eb', 'Ab', 'Db', 'Am', 'Em', 'Bm', 'F#m', 'C#m', 'Dm', 'Gm', 'Cm', 'Fm'] as const;
export const METERS = ['4/4', '3/4', '2/4', '6/8', '9/8', '12/8', '2/2', '3/2'] as const;

/** Hz of middle C: western semitones count from it. */
export const C4_HZ = 261.6256;

const SHARPS = ['F', 'C', 'G', 'D', 'A', 'E', 'B'];
const FLATS = ['B', 'E', 'A', 'D', 'G', 'C', 'F'];
/** Sharps (+) or flats (−) in each key's signature. */
const SIGNATURE: Record<string, number> = {
	C: 0, G: 1, D: 2, A: 3, E: 4, B: 5, 'F#': 6, 'C#': 7, F: -1, Bb: -2, Eb: -3, Ab: -4, Db: -5, Gb: -6, Cb: -7,
	Am: 0, Em: 1, Bm: 2, 'F#m': 3, 'C#m': 4, 'G#m': 5, Dm: -1, Gm: -2, Cm: -3, Fm: -4, Bbm: -5, Ebm: -6
};

/** Each letter's alteration in a key: { F: 1 } in G major. */
export function keyAlterations(key: string): Record<string, number> {
	const n = SIGNATURE[key] ?? 0;
	const out: Record<string, number> = {};
	if (n > 0) SHARPS.slice(0, n).forEach((l) => (out[l] = 1));
	if (n < 0) FLATS.slice(0, -n).forEach((l) => (out[l] = -1));
	return out;
}

const STEP: Record<string, number> = { C: 0, D: 2, E: 4, F: 5, G: 7, A: 9, B: 11 };
const NAMES = ['C', 'C♯', 'D', 'E♭', 'E', 'F', 'F♯', 'G', 'A♭', 'A', 'B♭', 'B'];

// One token: a decoration or chord symbol to skip, a grace group to skip, an
// inline field, a bar, a tuplet, a slur, a broken-rhythm mark, a tie, a chord or
// a note or rest with its length.
const TOKEN_RE =
	/![^!]*!|"[^"]*"|\{[^}]*\}|\[[A-Za-z]:[^\]]*\]|:*\|[\]|:]*[0-9]?|\[[0-9]|::|\(\d|\(|\)|[<>]+|-|\[[^\]]*\][0-9/]*|(?:\^{1,2}|_{1,2}|=)?[A-Ga-g][',]*[0-9]*\/*[0-9]*|[zx][0-9]*\/*[0-9]*|\S/g;
const NOTE_RE = /^((?:\^{1,2}|_{1,2}|=)?)([A-Ga-g])([',]*)([0-9]*\/*[0-9]*)$/;

function length(s: string): number {
	if (!s) return 1;
	const m = /^([0-9]*)(\/*)([0-9]*)$/.exec(s);
	if (!m) return 1;
	const num = m[1] ? Number(m[1]) : 1;
	if (!m[2]) return num;
	const den = m[3] ? Number(m[3]) : Math.pow(2, m[2].length);
	return num / den;
}

/** Parse one line of ABC notes. Semitones count from middle C. */
export function parseAbcLine(src: string, key: string): ParsedLine {
	const cells: Cell[] = [];
	const errors: string[] = [];
	const sig = keyAlterations(key);
	let bar: Record<string, number> = {};
	let t = 0;
	let slur = 0;
	let slurStarted = false;
	let tieNext = false;
	let tuplet: { left: number; factor: number } | null = null;
	let broken: number | null = null; // factor for the next note after > or <

	const pitch = (acc: string, letter: string, marks: string) => {
		const up = letter === letter.toLowerCase();
		const L = letter.toUpperCase();
		let octave = up ? 1 : 0;
		for (const c of marks) octave += c === "'" ? 1 : -1;
		const id = `${L}${octave}`;
		let alter: number;
		if (acc) {
			alter = acc === '=' ? 0 : acc.startsWith('^') ? acc.length : -acc.length;
			bar[id] = alter;
		} else alter = bar[id] ?? sig[L] ?? 0;
		const semi = STEP[L] + alter + 12 * octave;
		return { semi, label: `${NAMES[(((STEP[L] + alter) % 12) + 12) % 12]}${4 + octave}` };
	};

	const push = (kind: 'note' | 'rest', dur: number, semi = 0, label = '') => {
		if (tuplet) {
			dur *= tuplet.factor;
			if (--tuplet.left <= 0) tuplet = null;
		}
		if (broken !== null) {
			dur *= broken;
			broken = null;
		}
		if (kind === 'rest') {
			cells.push({ kind: 'rest', start: t, dur });
		} else if (tieNext) {
			cells.push({ kind: 'hold', start: t, dur });
		} else {
			const syllable = slur === 0 || !slurStarted;
			if (slur > 0) slurStarted = true;
			cells.push({ kind: 'note', label, octave: 0, semitone: semi, start: t, dur, syllable });
		}
		tieNext = false;
		t += dur;
	};

	for (const tok of src.match(TOKEN_RE) ?? []) {
		if (/^[!"{]/.test(tok) || /^\[[A-Za-z]:/.test(tok) || /^\[[0-9]$/.test(tok)) continue;
		if (/^:*\|/.test(tok) || tok === '::') {
			cells.push({ kind: 'bar', double: /\|\||\|\]|:/.test(tok) });
			bar = {};
			continue;
		}
		if (/^\(\d$/.test(tok)) {
			const p = Number(tok[1]);
			const q = p === 3 || p === 6 ? 2 : p === 2 || p === 4 || p === 8 ? 3 : 2;
			tuplet = { left: p, factor: q / p };
			continue;
		}
		if (tok === '(') { slur++; if (slur === 1) slurStarted = false; continue; }
		if (tok === ')') { if (slur > 0) slur--; else errors.push('“)” without “(”'); continue; }
		if (tok === '-') { tieNext = true; continue; }
		if (/^[<>]+$/.test(tok)) {
			// The note before is lengthened (>) or shortened (<); the next one the other way.
			const prev = [...cells].reverse().find((c) => c.kind !== 'bar') as Exclude<Cell, { kind: 'bar' }> | undefined;
			const dots = tok.length;
			const short = Math.pow(0.5, dots);
			const long = 2 - short;
			if (prev) {
				const f = tok[0] === '>' ? long : short;
				t += prev.dur * (f - 1);
				prev.dur *= f;
			}
			broken = tok[0] === '>' ? short : long;
			continue;
		}
		if (tok.startsWith('[')) {
			// A chord: the melody is its top note; the length may sit after the bracket.
			const inner = tok.slice(1, tok.indexOf(']'));
			const after = tok.slice(tok.indexOf(']') + 1);
			const notes = inner.match(/(?:\^{1,2}|_{1,2}|=)?[A-Ga-g][',]*[0-9]*\/*[0-9]*/g) ?? [];
			if (!notes.length) { errors.push(`“${tok}” is not a chord`); continue; }
			let top: { semi: number; label: string } | null = null;
			let dur = 1;
			for (const n of notes) {
				const m = NOTE_RE.exec(n)!;
				const p = pitch(m[1], m[2], m[3]);
				if (!top || p.semi > top.semi) { top = p; dur = length(m[4]); }
			}
			push('note', after ? length(after) : dur, top!.semi, top!.label);
			continue;
		}
		const r = /^([zx])([0-9]*\/*[0-9]*)$/.exec(tok);
		if (r) {
			if (r[1] === 'x') errors.push('write rests as “z”');
			push('rest', length(r[2]));
			continue;
		}
		const m = NOTE_RE.exec(tok);
		if (m) {
			const p = pitch(m[1], m[2], m[3]);
			push('note', length(m[4]), p.semi, p.label);
			continue;
		}
		errors.push(`“${tok}” is not a note`);
	}
	if (slur > 0) errors.push('“(” is not closed');
	const slots = cells.filter((c) => c.kind === 'note' && c.syllable).length;
	return { cells, units: t, slots, errors };
}

/** Lyrics for abcjs's w: line: a token per note (rests take none), syllables of a
 *  word joined by "-", "_" holding a syllable over a slurred note, "*" for a tied
 *  note. Extra syllables share the last note, as in the sargam sheet. */
export function abcLyrics(line: ParsedLine, syllables: string[]): string {
	const clean = (s: string) => s.replace(/[-_*~\\|]/g, '‐').trim();
	const notes = line.cells.filter((c) => c.kind === 'note' || c.kind === 'hold');
	const slots = notes.filter((c) => c.kind === 'note' && c.syllable).length;
	const syl = syllables.length > slots && slots > 0
		? [...syllables.slice(0, slots - 1), syllables.slice(slots - 1).join('')]
		: syllables;
	// abcjs gives every note a token, tied and slurred ones too. A syllable that
	// continues its word ends in "-" and runs straight into the next syllable
	// ("கர்த்-தர்"), but takes a space before a "*" or "_" ("மேய்ப்- * பர்"):
	// "*-பர்" would count the hyphen as a note of its own.
	let out = '';
	let i = 0;
	for (const c of notes) {
		let tok: string;
		if (c.kind === 'hold' || (c.kind === 'note' && c.syllable && i >= syl.length)) tok = '*';
		else if (!c.syllable) tok = '_';
		else {
			const s = syl[i++];
			tok = clean(s) + (s.endsWith(' ') || i >= syl.length ? '' : '-');
		}
		out += out.endsWith('-') && tok !== '*' && tok !== '_' ? tok : (out ? ' ' : '') + tok;
	}
	return out.trim();
}

/** A one-line ABC tune for abcjs: the line's notes with its lyrics. */
export function abcLine(notes: string, opts: { key: string; meter: string; showMeter: boolean; lyrics: string }): string {
	return [
		'X:1',
		'L:1/4',
		`M:${opts.showMeter ? opts.meter : 'none'}`,
		`K:${opts.key}`,
		notes.replace(/\n/g, ' '),
		...(opts.lyrics ? [`w:${opts.lyrics}`] : [])
	].join('\n');
}
