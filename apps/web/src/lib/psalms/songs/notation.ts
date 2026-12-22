// A song's melody in either notation (docs/feature_psalm_songs.md §4): sargam
// (sargam.ts) or western ABC (western.ts), parsed to the same cells so the sheet,
// the syllable fit and the player need not care which.
import { findRaga, lineSyllables, melodyFor, parseLine, saHz, textLines, type Lyrics, type Music, type ParsedLine } from './sargam';
import { C4_HZ, parseAbcLine } from './western';

export const isWestern = (m: Music | null | undefined) => m?.notation === 'western';

export interface ParsedMusic {
	western: boolean;
	pallavi: ParsedLine[];
	anupallavi: ParsedLine[];
	stanza: ParsedLine[];
	/** The source text of each melody line, for drawing western lines. */
	pallaviSrc: string[];
	anupallaviSrc: string[];
	stanzaSrc: string[];
	/** Hz of semitone 0: Sa for sargam, middle C for western. */
	baseHz: number;
	/** Cells a beat: the speed for sargam; western lengths are in quarter notes. */
	perBeat: number;
}

export function parseMusic(m: Music): ParsedMusic {
	const western = isWestern(m);
	const raga = western ? undefined : findRaga(m.raga);
	const src = (l: string[] | undefined) => (l ?? []).filter((x) => x.trim());
	const parse = (l: string) => (western ? parseAbcLine(l, m.key ?? 'C') : parseLine(l, raga));
	const pallaviSrc = src(m.pallavi);
	const anupallaviSrc = src(m.anupallavi);
	const stanzaSrc = src(m.stanza);
	return {
		western,
		pallavi: pallaviSrc.map(parse),
		anupallavi: anupallaviSrc.map(parse),
		stanza: stanzaSrc.map(parse),
		pallaviSrc,
		anupallaviSrc,
		stanzaSrc,
		baseHz: western ? C4_HZ : saHz(m.sruti),
		perBeat: western ? 1 : (m.speed ?? 2)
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
