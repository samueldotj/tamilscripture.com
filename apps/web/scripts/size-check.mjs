// Client JavaScript budgets that size-limit cannot express: SvelteKit names
// chunks by hash, so the reader route, the moderation pages (both from the
// build manifest) and the atlas map engine (MapLibre, found by content) are
// each budgeted on their own, and everything else — what readers can load —
// must fit the site budget.
//   node scripts/size-check.mjs        (after `pnpm build`)
import { existsSync, readdirSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { gzipSync } from 'node:zlib';

const toPath = (u) => new URL(u, import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1');
const client = toPath('../.svelte-kit/output/client/');
const root = join(client, '_app/immutable/');
// gzip, what a chapter page downloads before any lazy import: the client entry,
// the root layout, the chapter route and every chunk they import statically.
// Until 23 Sep 2026 this was a size-limit entry summing every route's node file
// and no shared chunk, so it grew with each new page yet missed MapLibre, which
// a static import of its worker URL had pulled into every chapter page.
const READER_LIMIT = 120 * 1024;
// gzip, every chunk a reader can load except the map engine, summed over all
// pages; it grows with each new page, so READER_LIMIT is the guard on what one
// visit downloads. Raised from
// 200 kB to 240 kB on 20 Sep 2026 when the concordance pages were added, and
// to 260 kB on 22 Sep 2026 for the presentation pages (editor, presenter, stats),
// and to 270 kB on 25 Sep 2026 for the audio player (the store rides with the
// reader, 97 of its 120 kB; the bar is a 2.4 kB chunk loaded on first play),
// and to 285 kB on 26 Sep 2026 for the reading plans (Today, Plans, Stats and
// their store, 14.5 kB), and to 295 kB on 27 Sep 2026 for the commentaries
// (the focus pane and inline views are a chunk loaded when a reader turns
// commentary on; about 7 kB in all), and to 310 kB on 7 Oct 2026 for the privacy
// page, the Google sign-in button and "Share as image" (the picker and its canvas
// templates ride with the single-verse page; about 12 kB in all), and to 325 kB on
// 11 Oct 2026 for the Psalms explorer (its page 7 kB, and "Sing this psalm" with the
// tune player 4 kB, a chunk loaded only when a psalm with metrical text is open),
// and to 330 kB on 14 Oct 2026 for Spurgeon on the Psalms explorer (the card's overview
// 0.8 kB, and the exposition, notes and hints below it 1.8 kB, a chunk loaded once
// the psalm's commentary has arrived), and to 350 kB on 20 Oct 2026 for the home page's
// feature bands (eight sample cards, 10.8 kB), the family tree on person pages (1.8 kB),
// reading history in the player store (2.1 kB) and the entity search helpers (0.4 kB),
// and to 360 kB on 8 Nov 2026 for highlighted words and the Highlight and Draw controls
// in the presenter and editor (353.0 kB measured; Excalidraw itself is DRAW_LIMIT's),
// and to 370 kB on 21 Dec 2026 for the Tamil psalm songs under "Sing this psalm" (the
// sheet, sargam player and parser, 6.8 kB, a chunk loaded when the Tamil view opens,
// and the published-songs fetch, 0.9 kB; the ABC parser and staff line for songs in
// western notation, about 3 kB more; abcjs is NOTATION_LIMIT's and the workshop
// STAFF_LIMIT's).
const SITE_LIMIT = 370 * 1024;
const MAP_LIMIT = 480 * 1024; // gzip, the map engine chunk plus its bundled web worker
// gzip, abcjs: staff notation for psalm songs written in western notation, imported
// only when such a song is on the screen (21 Dec 2026; about 145 kB)
const NOTATION_LIMIT = 170 * 1024;
// gzip, chunks only the /mod pages and the psalm song workshop load (reviewers,
// moderators, poets and composers; the workshop joined on 21 Dec 2026)
const STAFF_LIMIT = 60 * 1024;
// gzip, the presenter's drawing layer: React and Excalidraw with every chunk only
// it loads (its locales among them; one locale is fetched per visit). Loaded only
// when a presenter presses D (8 Nov 2026).
const DRAW_LIMIT = 2900 * 1024;

function walk(dir) {
	const out = [];
	for (const name of readdirSync(dir)) {
		const p = join(dir, name);
		if (statSync(p).isDirectory()) out.push(...walk(p));
		else if (name.endsWith('.js') || name.endsWith('.mjs')) out.push(p);
	}
	return out;
}

/** Output files that only /mod routes and the psalm song workshop load (both
 *  for contributors, not readers): their route nodes, and any chunk every
 *  importer of which is itself staff-only. */
function staffFiles() {
	const manifestPath = join(client, '.vite/manifest.json');
	const nodesDir = toPath('../.svelte-kit/generated/client-optimized/nodes/');
	if (!existsSync(manifestPath) || !existsSync(nodesDir)) return new Set();
	const manifest = JSON.parse(readFileSync(manifestPath, 'utf8'));
	const staff = new Set();
	for (const [key, entry] of Object.entries(manifest)) {
		const m = /nodes\/(\d+)\.js$/.exec(key);
		if (!m) continue;
		const src = readFileSync(join(nodesDir, `${m[1]}.js`), 'utf8');
		if (/src\/routes\/(mod|psalms\/workshop)\//.test(src)) staff.add(key);
	}
	// importer lists, static and dynamic
	const importers = new Map();
	for (const [key, entry] of Object.entries(manifest)) {
		for (const dep of [...(entry.imports ?? []), ...(entry.dynamicImports ?? [])]) {
			if (!importers.has(dep)) importers.set(dep, new Set());
			importers.get(dep).add(key);
		}
	}
	let grew = true;
	while (grew) {
		grew = false;
		for (const [key, from] of importers) {
			if (staff.has(key) || manifest[key]?.isEntry) continue;
			if ([...from].every((f) => staff.has(f))) {
				staff.add(key);
				grew = true;
			}
		}
	}
	return new Set([...staff].map((k) => join(client, manifest[k].file)));
}

/** Output files only the drawing layer loads: whatever src/lib/present/draw
 *  reaches (static and dynamic imports) that no entry or route reaches without
 *  going through it. Reachability, not importer lists, since Excalidraw's
 *  chunks (mermaid's among them) import each other in cycles. */
function drawFiles() {
	const manifestPath = join(client, '.vite/manifest.json');
	if (!existsSync(manifestPath)) return new Set();
	const manifest = JSON.parse(readFileSync(manifestPath, 'utf8'));
	const roots = Object.keys(manifest).filter((k) => k.includes('src/lib/present/draw/'));
	const reach = (starts, stop) => {
		const seen = new Set();
		const visit = (key) => {
			if (seen.has(key) || stop.has(key) || !manifest[key]) return;
			seen.add(key);
			for (const dep of [...(manifest[key].imports ?? []), ...(manifest[key].dynamicImports ?? [])]) visit(dep);
		};
		starts.forEach(visit);
		return seen;
	};
	const others = Object.keys(manifest).filter((k) => !roots.includes(k) && (manifest[k].isEntry || /nodes\/\d+\.js$/.test(k)));
	const elsewhere = reach(others, new Set(roots));
	const draw = [...reach(roots, new Set())].filter((k) => !elsewhere.has(k));
	return new Set(draw.map((k) => join(client, manifest[k].file)));
}

/** Output files a chapter page loads up front: the static import closure of the
 *  client entry, the root layout and the chapter route. */
function readerFiles() {
	const manifestPath = join(client, '.vite/manifest.json');
	const nodesDir = toPath('../.svelte-kit/generated/client-optimized/nodes/');
	if (!existsSync(manifestPath) || !existsSync(nodesDir)) return new Set();
	const manifest = JSON.parse(readFileSync(manifestPath, 'utf8'));
	const roots = [];
	let chapter = false;
	for (const [key, entry] of Object.entries(manifest)) {
		const m = /nodes\/(\d+)\.js$/.exec(key);
		if (!m) {
			if (entry.isEntry) roots.push(key);
			continue;
		}
		const src = readFileSync(join(nodesDir, `${m[1]}.js`), 'utf8');
		if (m[1] === '0') roots.push(key);
		else if (/\[chapter=int\]\/\+page\.svelte/.test(src)) {
			roots.push(key);
			chapter = true;
		}
	}
	if (!chapter) return new Set();
	const seen = new Set();
	const visit = (key) => {
		if (seen.has(key)) return;
		seen.add(key);
		for (const dep of manifest[key].imports ?? []) visit(dep);
	};
	roots.forEach(visit);
	return new Set([...seen].map((k) => join(client, manifest[k].file)));
}

const readerSet = readerFiles();
let reader = 0;
for (const file of readerSet) reader += gzipSync(readFileSync(file)).length;
const staffSet = staffFiles();
const drawSet = drawFiles();
let draw = 0;
let site = 0;
let map = 0;
let staff = 0;
let notation = 0;
const mapFiles = [];
const notationFiles = [];
for (const file of walk(root)) {
	const src = readFileSync(file);
	const gz = gzipSync(src).length;
	if ((src.includes('maplibregl') && gz > 50 * 1024) || file.includes('maplibre-gl-worker')) {
		map += gz;
		mapFiles.push(file.slice(root.length));
	} else if (src.includes('abcjs-note') && gz > 50 * 1024) {
		notation += gz;
		notationFiles.push(file.slice(root.length));
	} else if (drawSet.has(file)) {
		draw += gz;
	} else if (staffSet.has(file)) {
		staff += gz;
	} else {
		site += gz;
	}
}
const kb = (n) => `${(n / 1024).toFixed(1)} kB`;
console.log(`reader route (gzip, loaded before any lazy import): ${kb(reader)} / ${kb(READER_LIMIT)} in ${readerSet.size} files`);
console.log(`site JavaScript (gzip, excluding map engine and /mod): ${kb(site)} / ${kb(SITE_LIMIT)}`);
console.log(`moderation pages (gzip, /mod and /psalms/workshop): ${kb(staff)} / ${kb(STAFF_LIMIT)} in ${staffSet.size} chunks`);
console.log(`drawing layer (gzip, presenter only, on first D): ${kb(draw)} / ${kb(DRAW_LIMIT)} in ${drawSet.size} chunks`);
console.log(`map engine (gzip): ${kb(map)} / ${kb(MAP_LIMIT)}${mapFiles.length ? ` in ${mapFiles.join(', ')}` : ' (chunk not found)'}`);
console.log(`notation engine (gzip, western psalm songs only): ${kb(notation)} / ${kb(NOTATION_LIMIT)}${notationFiles.length ? ` in ${notationFiles.join(', ')}` : ' (chunk not found)'}`);
let ok = true;
if (!readerSet.size) {
	console.error('FAIL: chapter route not found; has the manifest layout changed?');
	ok = false;
} else if (reader > READER_LIMIT) {
	console.error('FAIL: reader route exceeds its budget');
	ok = false;
}
if (site > SITE_LIMIT) {
	console.error('FAIL: site JavaScript exceeds its budget');
	ok = false;
}
if (notation > NOTATION_LIMIT) {
	console.error('FAIL: the notation engine exceeds its budget');
	ok = false;
}
if (staff > STAFF_LIMIT) {
	console.error('FAIL: moderation pages exceed their budget');
	ok = false;
}
if (draw > DRAW_LIMIT) {
	console.error('FAIL: drawing layer exceeds its budget');
	ok = false;
}
if (!drawSet.size) {
	console.error('FAIL: drawing layer chunk not found; is src/lib/present/draw still loaded on demand?');
	ok = false;
}
if (map > MAP_LIMIT) {
	console.error('FAIL: map engine exceeds its budget');
	ok = false;
}
if (!mapFiles.length) {
	console.error('FAIL: map engine chunk not found; is /atlas/explore still code-split?');
	ok = false;
}
if (!staffSet.size) {
	console.error('FAIL: no /mod chunks found; has the manifest layout changed?');
	ok = false;
}
process.exit(ok ? 0 : 1);
