// A psalm song's melody as a file to download (docs/feature_psalm_songs.md §4):
// a MIDI file with the syllables on the notes, for music software, and a WAV of
// the melody alone, for tools that listen to a tune. Both are made in the browser
// from the sections the player plays, so they follow its tempo and its pallavi
// repeats, but they keep to the beat: the player's breath between sections and
// its drone are left out. Loaded only when a download is asked for.
import type { PlaySection } from './player';
import { lineSyllables, underlay } from './sargam';

export interface ExportSong {
	title: string;
	sections: (PlaySection & { name: string })[];
	/** Hz of semitone 0. */
	baseHz: number;
	/** Units a beat, and beats (quarter notes) a minute. */
	perBeat: number;
	tempo: number;
	/** The time signature, as [beats, beat unit]. */
	meter: [number, number];
}

interface Note {
	/** Beats from the start. */
	at: number;
	len: number;
	semitone: number;
	syllable?: string;
}

function timeline(song: ExportSong) {
	const notes: Note[] = [];
	const marks: { at: number; name: string }[] = [];
	const per = Math.max(1, song.perBeat);
	let t = 0;
	for (const sec of song.sections) {
		marks.push({ at: t / per, name: sec.name });
		sec.lines.forEach((line, li) => {
			const under = underlay(line, lineSyllables(sec.text?.[li] ?? ''));
			line.cells.forEach((c, i) => {
				if (c.kind !== 'note') return;
				// The note sounds through the holds that follow it, as in the player.
				let len = c.dur;
				for (let k = i + 1; k < line.cells.length; k++) {
					const n = line.cells[k];
					if (n.kind === 'hold') len += n.dur;
					else if (n.kind !== 'bar') break;
				}
				notes.push({ at: (t + c.start) / per, len: len / per, semitone: c.semitone, syllable: under.get(i) });
			});
			t += line.units;
		});
	}
	return { notes, marks, beats: t / per };
}

const TPQ = 480;

/** A standard MIDI file (format 0): tempo, metre, a marker per section, a lyric per syllable. */
export function toMidi(song: ExportSong): Blob {
	const { notes, marks, beats } = timeline(song);
	const base = Math.round(69 + 12 * Math.log2(song.baseHz / 440));
	const utf8 = new TextEncoder();
	const vlq = (n: number) => {
		const b = [n & 127];
		while ((n >>= 7)) b.unshift((n & 127) | 128);
		return b;
	};
	const meta = (type: number, data: number[] | string) => {
		const d = typeof data === 'string' ? [...utf8.encode(data)] : data;
		return [0xff, type, ...vlq(d.length), ...d];
	};
	const us = Math.round(60e6 / song.tempo);
	const ticks = (b: number) => Math.round(b * TPQ);
	// [tick, order within the tick, bytes]
	const evs: [number, number, number[]][] = [
		[0, 1, meta(0x03, song.title)],
		[0, 1, meta(0x51, [us >> 16, (us >> 8) & 255, us & 255])],
		[0, 1, meta(0x58, [song.meter[0], Math.log2(song.meter[1]), 24, 8])],
		[0, 1, [0xc0, 52]], // choir
		...marks.map((m): [number, number, number[]] => [ticks(m.at), 2, meta(0x06, m.name)])
	];
	for (const n of notes) {
		const key = Math.min(127, Math.max(0, base + n.semitone));
		const on = ticks(n.at);
		const len = ticks(n.at + n.len) - on;
		if (n.syllable) evs.push([on, 3, meta(0x05, n.syllable)]);
		evs.push([on, 4, [0x90, key, 90]]);
		// A hair early, so a repeated note is struck again.
		evs.push([on + Math.max(1, len - 10), 0, [0x80, key, 0]]);
	}
	evs.push([ticks(beats), 9, meta(0x2f, [])]);
	evs.sort((a, b) => a[0] - b[0] || a[1] - b[1]);
	const track: number[] = [];
	let last = 0;
	for (const [t, , bytes] of evs) {
		track.push(...vlq(t - last), ...bytes);
		last = t;
	}
	const head = new DataView(new ArrayBuffer(22));
	head.setUint32(0, 0x4d546864); // MThd
	head.setUint32(4, 6);
	head.setUint16(8, 0);
	head.setUint16(10, 1);
	head.setUint16(12, TPQ);
	head.setUint32(14, 0x4d54726b); // MTrk
	head.setUint32(18, track.length);
	return new Blob([head, new Uint8Array(track)], { type: 'audio/midi' });
}

const RATE = 44100;

/** The melody alone as a 16-bit mono WAV, in a plain tone with a slight vibrato. */
export async function toWav(song: ExportSong): Promise<Blob> {
	const { notes, beats } = timeline(song);
	const spb = 60 / song.tempo;
	const pcm = new Int16Array(Math.ceil((beats * spb + 0.5) * RATE));
	let slice = performance.now();
	for (const n of notes) {
		const hz = song.baseHz * Math.pow(2, n.semitone / 12);
		const from = Math.round(n.at * spb * RATE);
		const d = n.len * spb;
		const release = Math.min(0.08, d * 0.3);
		const count = Math.min(Math.round(d * RATE), pcm.length - from);
		let ph = 0;
		for (let i = 0; i < count; i++) {
			const t = i / RATE;
			const vibrato = 1 + 0.004 * Math.min(1, Math.max(0, (t - 0.25) / 0.3)) * Math.sin(2 * Math.PI * 5.5 * t);
			ph += (2 * Math.PI * hz * vibrato) / RATE;
			const env = Math.max(0, Math.min(1, t / 0.025, (d - t) / release)) * (0.8 + 0.2 * Math.exp(-3 * t));
			// The partials add up to at most 1.6, so 0.6 cannot clip.
			pcm[from + i] = 32767 * 0.6 * env * (Math.sin(ph) + 0.35 * Math.sin(2 * ph) + 0.18 * Math.sin(3 * ph) + 0.07 * Math.sin(4 * ph));
		}
		// Let the page breathe on a slow phone.
		if (performance.now() - slice > 50) {
			await new Promise((r) => setTimeout(r));
			slice = performance.now();
		}
	}
	const head = new DataView(new ArrayBuffer(44));
	head.setUint32(0, 0x52494646); // RIFF
	head.setUint32(4, 36 + pcm.byteLength, true);
	head.setUint32(8, 0x57415645); // WAVE
	head.setUint32(12, 0x666d7420); // fmt
	head.setUint32(16, 16, true);
	head.setUint16(20, 1, true);
	head.setUint16(22, 1, true);
	head.setUint32(24, RATE, true);
	head.setUint32(28, RATE * 2, true);
	head.setUint16(32, 2, true);
	head.setUint16(34, 16, true);
	head.setUint32(36, 0x64617461); // data
	head.setUint32(40, pcm.byteLength, true);
	return new Blob([head, pcm], { type: 'audio/wav' });
}

/** Save a file from the page, named after the song. */
export function download(blob: Blob, title: string, ext: string) {
	const a = document.createElement('a');
	a.href = URL.createObjectURL(blob);
	a.download = `${title.replace(/[\\/:*?"<>|\s]+/g, '-').replace(/^[-.]+|[-.]+$/g, '') || 'song'}.${ext}`;
	a.click();
	setTimeout(() => URL.revokeObjectURL(a.href), 10_000);
}
