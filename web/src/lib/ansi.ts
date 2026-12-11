// Turns the SGR sequences the renderer emits into styled spans.

export interface Span {
	text: string;
	style: string;
}

// Basic colors 0-15, close to common terminal themes.
const BASIC = [
	'#45475a', '#f38ba8', '#8cc265', '#e5c07b', '#6c9ef8', '#c678dd', '#56c2cf', '#c8ccd4',
	'#7f849c', '#ff6b81', '#a6e36e', '#ffe066', '#8ab4ff', '#e39bff', '#6ee7f0', '#ffffff'
];

export function xterm(n: number): string {
	if (n < 16) return BASIC[n];
	if (n >= 232) {
		const level = 8 + (n - 232) * 10;
		return `rgb(${level}, ${level}, ${level})`;
	}
	const i = n - 16;
	const steps = [0, 95, 135, 175, 215, 255];
	return `rgb(${steps[Math.floor(i / 36)]}, ${steps[Math.floor(i / 6) % 6]}, ${steps[i % 6]})`;
}

function style(parameters: string): string {
	const codes = parameters.split(';').map(Number);
	let color = BASIC[7];
	let bold = false;
	let dim = false;
	let reverse = false;
	for (let i = 0; i < codes.length; i++) {
		const code = codes[i];
		if (code === 1) bold = true;
		else if (code === 2) dim = true;
		else if (code === 7) reverse = true;
		else if (code >= 30 && code <= 37) color = BASIC[code - 30];
		else if (code >= 90 && code <= 97) color = BASIC[code - 82];
		else if (code === 38 && codes[i + 1] === 5) {
			color = xterm(codes[i + 2]);
			i += 2;
		}
	}
	const paint = reverse ? `background:${color};color:#1e1e2e` : `color:${color}`;
	return `${paint}${bold ? ';font-weight:700' : ''}${dim ? ';opacity:.8' : ''}`;
}

export function toSpans(output: string): Span[] {
	const spans: Span[] = [];
	let current = '';
	// Splitting on a captured group alternates text and SGR parameters.
	// eslint-disable-next-line no-control-regex
	output.split(/\x1b\[([0-9;]*)m/).forEach((part, index) => {
		if (index % 2 === 1) current = part === '0' ? '' : style(part);
		else if (part) spans.push({ text: part, style: current });
	});
	return spans;
}
