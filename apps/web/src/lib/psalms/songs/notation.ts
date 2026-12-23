// A song's melody (docs/feature_psalm_songs.md §4), western ABC note lines
// (western.ts) parsed to cells, so the sheet, the syllable fit and the player can
// share them.
import { lineSyllables, melodyFor, textLines, type Lyrics, type Music, type ParsedLine } from './syllables';
import { C4_HZ, parseAbcLine } from './western';

export interface ParsedMusic {
	pallavi: ParsedLine[];
	anupallavi: ParsedLine[];
	stanza: ParsedLine[];
	/** The source text of each melody line, for drawing the staff. */
	pallaviSrc: string[];
	anupallaviSrc: string[];
	stanzaSrc: string[];
	/** Hz of semitone 0, middle C. */
	baseHz: number;
	/** Cells a beat: lengths are in quarter notes. */
	perBeat: number;
}

export function parseMusic(m: Music): ParsedMusic {
	const src = (l: string[] | undefined) => (l ?? []).filter((x) => x.trim());
	const parse = (l: string) => parseAbcLine(l, m.key ?? 'C');
	const pallaviSrc = src(m.pallavi);
	const anupallaviSrc = src(m.anupallavi);
	const stanzaSrc = src(m.stanza);
	return {
		pallavi: pallaviSrc.map(parse),
		anupallavi: anupallaviSrc.map(parse),
		stanza: stanzaSrc.map(parse),
		pallaviSrc,
		anupallaviSrc,
		stanzaSrc,
		baseHz: C4_HZ,
		perBeat: 1
	};
}

export interface FitIssue {
	section: string;
	line: number;
	syllables: number;
	notes: number;
}

/** Lines whose syllable count differs from their melody's note slots. */
export function fitIssues(lyrics: Lyrics, music: Music): FitIssue[] {
	const p = parseMusic(music);
	const out: FitIssue[] = [];
	const check = (section: string, lines: string[], melody: ParsedLine[]) => {
		lines.forEach((l, i) => {
			const m = melodyFor(melody, i);
			if (!m) return;
			const s = lineSyllables(l).length;
			if (s !== m.slots) out.push({ section, line: i + 1, syllables: s, notes: m.slots });
		});
	};
	if (lyrics.pallavi && p.pallavi.length) check('pallavi', textLines(lyrics.pallavi), p.pallavi);
	if (lyrics.anupallavi && p.anupallavi.length) check('anupallavi', textLines(lyrics.anupallavi), p.anupallavi);
	lyrics.stanzas.forEach((s, i) => check(`stanza:${i + 1}`, textLines(s), p.stanza));
	return out;
}
