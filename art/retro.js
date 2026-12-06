// Shared drawing helpers for the store art: a bright, sunny "classic Roblox" look.
// Blocky shapes are drawn as 3D boxes (front, top and right side), lit from the top left.
// Used by icon.html and thumbnail.html.

const NS = "http://www.w3.org/2000/svg";

function el(tag, attrs, parent) {
	const e = document.createElementNS(NS, tag);
	for (const k in attrs) e.setAttribute(k, attrs[k]);
	if (parent) parent.appendChild(e);
	return e;
}

// Lighten (f > 1) or darken (f < 1) a "#rrggbb" colour.
function shade(hex, f) {
	const n = parseInt(hex.slice(1), 16);
	const parts = [(n >> 16) & 255, (n >> 8) & 255, n & 255].map(c =>
		Math.round(f >= 1 ? c + (255 - c) * (f - 1) : c * f));
	return "#" + parts.map(c => Math.max(0, Math.min(255, c)).toString(16).padStart(2, "0")).join("");
}

// How depth ("z", into the picture) shows on screen: up and to the right.
const ZX = 0.5, ZY = -0.35;

// A box whose front face starts at (x, y), pushed z units back, w wide, h tall, d deep.
function box(parent, x, y, z, w, h, d, color) {
	const fx = x + z * ZX, fy = y + z * ZY;
	const dx = d * ZX, dy = d * ZY;
	const g = el("g", { stroke: shade(color, 0.55), "stroke-width": 1.2, "stroke-linejoin": "round" }, parent);
	el("polygon", { points: `${fx},${fy} ${fx + w},${fy} ${fx + w + dx},${fy + dy} ${fx + dx},${fy + dy}`, fill: shade(color, 1.3) }, g);
	el("polygon", { points: `${fx + w},${fy} ${fx + w + dx},${fy + dy} ${fx + w + dx},${fy + h + dy} ${fx + w},${fy + h}`, fill: shade(color, 0.7) }, g);
	el("rect", { x: fx, y: fy, width: w, height: h, fill: color }, g);
	return { g, fx, fy, w, h, d };
}

// A group for drawing on a box's front face (0..w across, 0..h down).
function frontFace(b) { return el("g", { transform: `translate(${b.fx} ${b.fy})` }, b.g); }
// A group for drawing on a box's right side face (0..d across, 0..h down).
function sideFace(b) { return el("g", { transform: `matrix(${ZX} ${ZY} 0 1 ${b.fx + b.w} ${b.fy})` }, b.g); }

// ---------- Scenery ----------

function cloud(parent, x, y, s) {
	const g = el("g", { transform: `translate(${x} ${y}) scale(${s})`, fill: "#ffffff", opacity: 0.95 }, parent);
	el("ellipse", { cx: 0, cy: 10, rx: 120, ry: 26 }, g);
	el("circle", { cx: -55, cy: -2, r: 38 }, g);
	el("circle", { cx: 5, cy: -22, r: 52 }, g);
	el("circle", { cx: 62, cy: -2, r: 36 }, g);
	el("ellipse", { cx: 0, cy: 22, rx: 110, ry: 14, fill: "#dcefff" }, g);
}

// A round "lollipop" tree standing on the ground at (x, groundY).
function tree(parent, x, groundY, r) {
	const g = el("g", {}, parent);
	el("ellipse", { cx: x + r * 0.15, cy: groundY, rx: r * 0.8, ry: r * 0.2, fill: "#000", opacity: 0.15 }, g);
	box(g, x - r * 0.12, groundY - r * 0.95, 0, r * 0.24, r * 0.95, r * 0.2, "#8a5a3a");
	el("circle", { cx: x, cy: groundY - r * 1.45, r, fill: "url(#treeGrad)", stroke: "#2c7a2e", "stroke-width": Math.max(1, r * 0.02) }, g);
	return g;
}

// ---------- Characters ----------

// The Brute, drawn in a 512-wide frame with its feet centred on (256, 330).
function brute(parent) {
	const g = el("g", {}, parent);
	const red = "#e0443c", dark = "#a8322e", fist = "#ea5646";

	el("ellipse", { cx: 270, cy: 332, rx: 120, ry: 22, fill: "#000", opacity: 0.25 }, g);

	// arms raised, fists overhead (drawn first so the head sits in front)
	for (const x of [150, 310]) {
		box(g, x, 66, 10, 52, 96, 44, dark);
		const f = box(g, x - 10, 14, 4, 72, 62, 56, fist);
		const ff = frontFace(f);
		for (const kx of [18, 36, 54]) el("line", { x1: kx, y1: 0, x2: kx, y2: 20, stroke: shade(fist, 0.55), "stroke-width": 2.5 }, ff);
	}
	// legs
	box(g, 196, 252, 8, 50, 78, 48, dark);
	box(g, 266, 252, 8, 50, 78, 48, dark);
	// torso, shoulders, belt
	const torso = box(g, 168, 146, 0, 176, 114, 64, red);
	const tf = frontFace(torso);
	el("path", { d: "M32 32 H82 M94 32 H144 M88 44 V96", stroke: shade(red, 0.7), "stroke-width": 3, fill: "none" }, tf);
	box(g, 148, 138, 0, 58, 52, 64, fist);
	box(g, 306, 138, 0, 58, 52, 64, fist);
	// belt sits flush with the torso, so drop its top face
	const belt = box(g, 168, 238, 0, 176, 22, 64, "#3a2626");
	belt.g.firstChild.remove();
	el("rect", { x: 74, y: 0, width: 28, height: 22, fill: "#ffcc33", stroke: "#a07a10", "stroke-width": 2 }, frontFace(belt));
	// head and face
	const head = box(g, 214, 92, 6, 84, 74, 56, red);
	const hf = frontFace(head);
	el("polygon", { points: "10,18 36,26 36,33 10,25", fill: "#3a1414" }, hf);
	el("polygon", { points: "74,18 48,26 48,33 74,25", fill: "#3a1414" }, hf);
	const eyes = el("g", { filter: "url(#eyeGlow)" }, hf);
	el("rect", { x: 14, y: 32, width: 20, height: 11, fill: "#ffe94a" }, eyes);
	el("rect", { x: 50, y: 32, width: 20, height: 11, fill: "#ffe94a" }, eyes);
	el("rect", { x: 20, y: 54, width: 44, height: 11, rx: 2, fill: "#3a1414" }, hf);
	for (const tx of [24, 39, 54]) el("rect", { x: tx, y: 55, width: 6, height: 5, fill: "#fff1cf" }, hf);
	// horns
	const horn = { fill: "#fff1cf", stroke: "#b89a6a", "stroke-width": 2, "stroke-linejoin": "round" };
	el("polygon", { points: `${head.fx + 4},${head.fy + 4} ${head.fx + 24},${head.fy} ${head.fx - 8},${head.fy - 34}`, ...horn }, g);
	el("polygon", { points: `${head.fx + 80},${head.fy + 4} ${head.fx + 60},${head.fy} ${head.fx + 96},${head.fy - 34}`, ...horn }, g);
	return g;
}

// A classic blocky player facing right, holding a blaster.
// Feet at (x, y); aimDeg tilts the arms up (negative = up). flip mirrors it to face left.
// Returns the blaster tip in parent coordinates.
function player(parent, x, y, s, shirt, pants, aimDeg, flip = false) {
	const skin = "#f5cd30";
	const sx = flip ? -s : s;
	const g = el("g", { transform: `translate(${x} ${y}) scale(${sx} ${s})` }, parent);
	el("ellipse", { cx: 8, cy: 0, rx: 34, ry: 8, fill: "#000", opacity: 0.2 }, g);

	const pivotX = 2, pivotY = -74;
	const farArm = el("g", { transform: `rotate(${aimDeg} ${pivotX} ${pivotY})` }, g);
	box(farArm, 0, -80, 40, 42, 16, 18, skin);

	box(g, -10, -40, 20, 20, 40, 20, pants);
	box(g, -10, -40, 0, 20, 40, 20, pants);
	box(g, -10, -80, 0, 20, 40, 40, shirt);
	const head = box(g, -12, -106, 8, 24, 24, 26, skin);
	const face = sideFace(head);
	el("rect", { x: 6, y: 7, width: 3, height: 5, fill: "#222" }, face);
	el("rect", { x: 16, y: 7, width: 3, height: 5, fill: "#222" }, face);
	el("path", { d: "M6 15 Q12.5 21 19 15", stroke: "#222", "stroke-width": 1.8, fill: "none" }, face);

	const nearArm = el("g", { transform: `rotate(${aimDeg} ${pivotX} ${pivotY})` }, g);
	box(nearArm, 30, -90, 6, 44, 12, 26, "#3b3f4a");
	el("rect", { x: 30 + 3 + 44, y: -90 - 2.1 + 3, width: 6, height: 6, fill: "#ffe94a" }, nearArm);
	box(nearArm, 0, -80, -18, 42, 16, 18, skin);

	// blaster tip, local, then rotated about the shoulder
	const tx = 84, ty = -88;
	const a = aimDeg * Math.PI / 180;
	const rx = pivotX + (tx - pivotX) * Math.cos(a) - (ty - pivotY) * Math.sin(a);
	const ry = pivotY + (tx - pivotX) * Math.sin(a) + (ty - pivotY) * Math.cos(a);
	return { x: x + sx * rx, y: y + s * ry };
}

// Angle (degrees) a player at (x, y), scale s, should tilt its arms to aim at (tx, ty).
function aimAt(x, y, s, tx, ty, flip = false) {
	const dx = (tx - x) * (flip ? -1 : 1), dy = ty - (y - 80 * s);
	return Math.atan2(dy, dx) * 180 / Math.PI;
}

// Tracer streaks from a blaster tip to a target, with a muzzle flash.
function tracer(parent, from, to, width) {
	const dx = to.x - from.x, dy = to.y - from.y;
	for (const [a, b] of [[0.15, 0.35], [0.55, 0.8]]) {
		const p = { x1: from.x + dx * a, y1: from.y + dy * a, x2: from.x + dx * b, y2: from.y + dy * b, "stroke-linecap": "round" };
		el("line", { ...p, stroke: "#ffcf2e", "stroke-width": width * 1.8, opacity: 0.6 }, parent);
		el("line", { ...p, stroke: "#fffbe0", "stroke-width": width * 0.7 }, parent);
	}
	el("circle", { cx: from.x, cy: from.y, r: width * 1.8, fill: "#fff3a0", filter: "url(#softGlow)" }, parent);
}

// A star-shaped burst.
function burst(parent, x, y, r, fill) {
	const pts = [];
	for (let i = 0; i < 16; i++) {
		const rr = i % 2 === 0 ? r : r * 0.45, ang = i * Math.PI / 8;
		pts.push(`${x + Math.cos(ang) * rr},${y + Math.sin(ang) * rr}`);
	}
	return el("polygon", { points: pts.join(" "), fill }, parent);
}

// ---------- Title text ----------

// Chunky title: dark 3D extrusion, dark outline, white outline, gradient fill.
// Shrinks the font if the text is wider than maxWidth.
function chunkyText(parent, text, x, y, size, fill, maxWidth, opts = {}) {
	const g = el("g", {}, parent);
	const font = opts.font || `"Arial Black", "Segoe UI Black", sans-serif`;
	const darkColor = opts.dark || "#5a0a30";
	const spacing = opts.spacing ?? 0.02;
	const measure = el("text", { x, y, "font-size": size, "font-family": font, "text-anchor": "middle", "letter-spacing": size * spacing }, g);
	measure.textContent = text;
	const w = measure.getBBox().width;
	measure.remove();
	if (w > maxWidth) size = size * maxWidth / w;

	const common = {
		x, "font-size": size, "font-family": font, "text-anchor": "middle",
		"letter-spacing": size * spacing, "stroke-linejoin": "round", "paint-order": "stroke fill",
	};
	const depth = Math.round(size * 0.09);
	for (let i = depth; i >= 1; i--) {
		el("text", { ...common, y: y + i, fill: darkColor, stroke: darkColor, "stroke-width": size * 0.16 }, g).textContent = text;
	}
	el("text", { ...common, y, fill: darkColor, stroke: darkColor, "stroke-width": size * 0.16 }, g).textContent = text;
	el("text", { ...common, y, fill, stroke: "#ffffff", "stroke-width": size * 0.08 }, g).textContent = text;
	return g;
}

// Scatter small sparkles with a fixed seed so the picture is the same every time.
function makeRandom(seed) {
	return () => { seed = (seed * 16807) % 2147483647; return seed / 2147483647; };
}
