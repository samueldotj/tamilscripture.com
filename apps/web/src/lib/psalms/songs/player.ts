// Sings a sargam melody in the browser (docs/feature_psalm_songs.md §4): a soft
// voice-like tone for the swaras over a tanpura-like drone on Sa and Pa. It is a
// guide for poets, composers and reviewers to hear the tune, not a performance:
// gamakas are not drawn. Everything is scheduled on one AudioContext up front,
// and the note being sung is reported from the context's own clock.
import type { ParsedLine } from './sargam';

export interface PlaySection {
	/** 'pallavi', 'anupallavi' or 'stanza:N' */
	id: string;
	/** The melody of each lyric line, in order. */
	lines: ParsedLine[];
	/** The lyric lines, for a MIDI download's syllables. */
	text?: string[];
}

export interface Place {
	section: number;
	line: number;
	cell: number;
}

interface Ev {
	t: number;
	end: number;
	place: Place;
}

export class SargamPlayer {
	private ctx: AudioContext | null = null;
	private evs: Ev[] = [];
	private t0 = 0;
	private raf = 0;
	private total = 0;

	constructor(
		public opts: {
			saHz: number;
			/** Beats a minute. */
			tempo: number;
			/** Notes (units) a beat. */
			speed: number;
			drone?: boolean;
			onplace: (p: Place | null) => void;
			onend: () => void;
		}
	) {}

	get playing() {
		return this.ctx !== null;
	}

	/** Seconds in the whole schedule (set once play() has run). */
	get duration() {
		return this.total;
	}

	async play(sections: PlaySection[], from: { section: number; line: number } = { section: 0, line: 0 }) {
		this.stop();
		const Ctx = window.AudioContext ?? (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext;
		const ctx = new Ctx();
		this.ctx = ctx;
		if (ctx.state === 'suspended') await ctx.resume();

		const unit = 60 / this.opts.tempo / Math.max(1, this.opts.speed);
		const master = ctx.createGain();
		master.gain.value = 0.9;
		master.connect(ctx.destination);
		const start = ctx.currentTime + 0.25;
		let t = start;
		this.evs = [];

		for (let si = from.section; si < sections.length; si++) {
			const sec = sections[si];
			for (let li = si === from.section ? from.line : 0; li < sec.lines.length; li++) {
				const line = sec.lines[li];
				const cells = line.cells;
				for (let ci = 0; ci < cells.length; ci++) {
					const c = cells[ci];
					if (c.kind === 'bar') continue;
					const dur = c.dur * unit;
					this.evs.push({ t, end: t + dur, place: { section: si, line: li, cell: ci } });
					if (c.kind === 'note') {
						// The note sounds through the holds that follow it.
						let len = dur;
						for (let k = ci + 1; k < cells.length; k++) {
							const n = cells[k];
							if (n.kind === 'hold') len += n.dur * unit;
							else if (n.kind !== 'bar') break;
						}
						this.tone(ctx, master, this.opts.saHz * Math.pow(2, c.semitone / 12), t, len);
					}
					t += dur;
				}
			}
			t += unit * 2; // a breath between sections
		}
		this.total = t - start;
		if (this.opts.drone !== false) this.droneFor(ctx, master, start - 0.2, t + 0.6);
		this.t0 = start;
		const tick = () => {
			if (this.ctx !== ctx) return;
			const now = ctx.currentTime;
			if (now >= t) {
				this.stop();
				this.opts.onend();
				return;
			}
			this.opts.onplace(this.at(now));
			this.raf = requestAnimationFrame(tick);
		};
		this.raf = requestAnimationFrame(tick);
	}

	/** Seconds since the start of the schedule. */
	get position() {
		return this.ctx ? Math.max(0, this.ctx.currentTime - this.t0) : 0;
	}

	stop() {
		cancelAnimationFrame(this.raf);
		const ctx = this.ctx;
		this.ctx = null;
		if (ctx) void ctx.close().catch(() => {});
		this.opts.onplace(null);
	}

	private at(now: number): Place | null {
		let lo = 0;
		let hi = this.evs.length - 1;
		while (lo <= hi) {
			const mid = (lo + hi) >> 1;
			const e = this.evs[mid];
			if (now < e.t) hi = mid - 1;
			else if (now >= e.end) lo = mid + 1;
			else return e.place;
		}
		return null;
	}

	private tone(ctx: AudioContext, out: AudioNode, hz: number, t: number, len: number) {
		const g = ctx.createGain();
		const a = 0.03;
		const r = Math.min(0.12, len * 0.3);
		g.gain.setValueAtTime(0, t);
		g.gain.linearRampToValueAtTime(0.22, t + a);
		g.gain.setValueAtTime(0.2, Math.max(t + a, t + len - r));
		g.gain.linearRampToValueAtTime(0, t + len);
		g.connect(out);
		const o1 = ctx.createOscillator();
		o1.type = 'triangle';
		o1.frequency.setValueAtTime(hz, t);
		const o2 = ctx.createOscillator();
		o2.type = 'sine';
		o2.frequency.setValueAtTime(hz * 2, t);
		const g2 = ctx.createGain();
		g2.gain.value = 0.25;
		// A slight vibrato after the attack, so held notes sound sung.
		const lfo = ctx.createOscillator();
		lfo.frequency.value = 5.5;
		const depth = ctx.createGain();
		depth.gain.setValueAtTime(0, t);
		depth.gain.linearRampToValueAtTime(hz * 0.006, t + Math.min(0.4, len));
		lfo.connect(depth);
		depth.connect(o1.frequency);
		o1.connect(g);
		o2.connect(g2);
		g2.connect(g);
		for (const o of [o1, o2, lfo]) {
			o.start(t);
			o.stop(t + len + 0.05);
		}
	}

	private droneFor(ctx: AudioContext, out: AudioNode, from: number, to: number) {
		const sa = this.opts.saHz;
		const lp = ctx.createBiquadFilter();
		lp.type = 'lowpass';
		lp.frequency.value = 1100;
		const g = ctx.createGain();
		g.gain.setValueAtTime(0, from);
		g.gain.linearRampToValueAtTime(0.035, from + 0.6);
		g.gain.setValueAtTime(0.035, Math.max(from + 0.6, to - 0.6));
		g.gain.linearRampToValueAtTime(0, to);
		lp.connect(g);
		g.connect(out);
		for (const hz of [sa / 2, (sa * 3) / 4, sa]) {
			const o = ctx.createOscillator();
			o.type = 'sawtooth';
			o.frequency.value = hz;
			o.detune.value = (Math.random() - 0.5) * 4;
			o.connect(lp);
			o.start(from);
			o.stop(to);
		}
	}
}
