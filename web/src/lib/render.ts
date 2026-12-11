// TypeScript mirror of the rendering in statusline-command.sh, for the web
// preview. test/conformance.ts runs both on the same cases and fails on any
// difference: change them together.
import { DEFAULT_SEGMENTS, segmentList, type Settings } from './settings.ts';

export interface Quota {
	pct: number;
	resetsAt?: number;
}

export interface Data {
	/** Current directory as displayed, with the home directory written "~". */
	path: string;
	branch?: string;
	dirty?: boolean;
	model?: string;
	effort?: string;
	contextPct?: number;
	contextSize?: number;
	costUsd?: number;
	premiumRequests?: number;
	aiUnits?: string;
	fiveHour?: Quota;
	sevenDay?: Quota;
	cache?: { warm: boolean; expiresAt?: number };
	pr?: { number: number; state?: string; kind?: string };
	ram?: number;
	cpu?: number;
	disk?: number;
	battery?: { pct: number; charging: boolean };
	/** Current time, epoch seconds. */
	now: number;
	/** Terminal width; unknown when absent. */
	columns?: number;
}

type Palette = Record<
	'model' | 'branch' | 'path' | 'sep' | 'cost' | 'info' | 'ok' | 'notice' | 'warn' | 'alert',
	string
>;

const THEMES: Record<string, Palette> = {
	default: {
		model: '2;36', branch: '2;33', path: '2;32', sep: '2;37', cost: '2;35', info: '2;34',
		ok: '32', notice: '33', warn: '38;5;208', alert: '31'
	},
	pastel: {
		model: '38;5;117', branch: '38;5;223', path: '38;5;151', sep: '38;5;245',
		cost: '38;5;183', info: '38;5;111',
		ok: '38;5;114', notice: '38;5;222', warn: '38;5;216', alert: '38;5;210'
	},
	contrast: {
		model: '1;96', branch: '1;93', path: '1;92', sep: '97', cost: '1;95', info: '1;94',
		ok: '1;92', notice: '1;93', warn: '1;38;5;208', alert: '1;91'
	},
	mono: {
		model: '37', branch: '37', path: '37', sep: '2;37', cost: '37', info: '37',
		ok: '2;37', notice: '37', warn: '1;37', alert: '1;7;37'
	}
};

const ICONS: Record<string, Record<string, string>> = {
	emoji: {
		path: '📁', git: '🌿', pr: '🔀', model: '🤖', context: '🧠', quota_5h: '⏳',
		quota_7d: '📅', cost: '💰', cache: '💾', ram: '🧮', cpu: '🔥', disk: '💽', battery: '🔋'
	},
	nerd: {
		path: '', git: '', pr: '', model: '', context: '',
		quota_5h: '', quota_7d: '', cost: '', cache: '',
		ram: '', cpu: '', disk: '', battery: ''
	}
};

const DAYS = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

function palette(settings: Settings): Palette {
	const colors = { ...(THEMES[settings.THEME] ?? THEMES.default) };
	const overrides: [keyof Palette, string][] = [
		['path', settings.COLOR_PATH],
		['branch', settings.COLOR_GIT],
		['model', settings.COLOR_MODEL],
		['cost', settings.COLOR_COST],
		['sep', settings.COLOR_SEPARATOR]
	];
	for (const [name, value] of overrides) {
		if (/^[0-9]{1,3}$/.test(value) && Number(value) <= 255) colors[name] = `38;5;${value}`;
	}
	return colors;
}

const paint = (sgr: string, text: string) => `\x1b[${sgr}m${text}\x1b[0m`;

function levelColor(colors: Palette, pct: number): string {
	if (pct < 50) return colors.ok;
	if (pct < 75) return colors.notice;
	if (pct < 90) return colors.warn;
	return colors.alert;
}

function paceColor(colors: Palette, used: number, elapsed: number): string {
	const gap = used - elapsed;
	if (used >= 95 || gap > 25) return colors.alert;
	if (gap > 10) return colors.warn;
	if (gap > 0) return colors.notice;
	return colors.ok;
}

function bar(settings: Settings, pct: number, width: number): string {
	const ascii = settings.BAR_STYLE === 'ascii';
	const filled = Math.max(0, Math.min(width, Math.trunc((pct * width) / 100)));
	const cells = (ascii ? '#' : '█').repeat(filled) + (ascii ? '-' : '░').repeat(width - filled);
	return ascii ? `[${cells}]` : cells;
}

const hasBar = (settings: Settings, name: string) =>
	segmentList(settings.BARS || 'context').includes(name);

const two = (n: number) => String(n).padStart(2, '0');

function clock(epoch: number): string {
	const date = new Date(epoch * 1000);
	return `${two(date.getHours())}:${two(date.getMinutes())}`;
}

function duration(seconds: number): string {
	const days = Math.trunc(seconds / 86400);
	const hours = Math.trunc((seconds % 86400) / 3600);
	const minutes = Math.trunc((seconds % 3600) / 60);
	if (days > 0) return `${days}d${hours}h`;
	if (hours > 0) return `${hours}h${two(minutes)}`;
	return `${minutes}m`;
}

// Assumes no sibling directory shares a prefix: the browser cannot list them.
function abbreviate(path: string): string {
	const home = path.startsWith('~/');
	if (!home && !path.startsWith('/')) return path;
	const parts = path.slice(home ? 2 : 1).split('/');
	const cut = parts.map((part, index) =>
		index < parts.length - 1 ? part.slice(0, part.startsWith('.') ? 2 : 1) : part
	);
	return `${home ? '~' : ''}/${cut.join('/')}`;
}

function quota(
	settings: Settings,
	colors: Palette,
	name: string,
	label: string,
	value: Quota | undefined,
	now: number,
	window: number,
	withDay: boolean
): string {
	if (!value) return '';
	const pct = Math.round(value.pct);
	let color = levelColor(colors, pct);
	let text = hasBar(settings, name) ? `${label} ${bar(settings, pct, 5)} ${pct}%` : `${label}:${pct}%`;
	if (value.resetsAt !== undefined) {
		const left = value.resetsAt - now;
		if (settings.QUOTA_COLOR === 'pace' && left > 0 && left <= window) {
			color = paceColor(colors, pct, Math.trunc(((window - left) * 100) / window));
		}
		if (settings.RESET === 'remaining') {
			if (left > 0) text += ` in ${duration(left)}`;
		} else {
			const day = withDay ? `${DAYS[new Date(value.resetsAt * 1000).getDay()]} ` : '';
			text += ` @${day}${clock(value.resetsAt)}`;
		}
	}
	return paint(color, text);
}

function machine(
	settings: Settings,
	colors: Palette,
	name: string,
	label: string,
	pct: number | undefined,
	level: number,
	suffix = ''
): string {
	if (pct === undefined) return '';
	const text = hasBar(settings, name)
		? `${label} ${bar(settings, pct, 5)} ${pct}%${suffix}`
		: `${label} ${pct}%${suffix}`;
	return paint(levelColor(colors, level), text);
}

function segmentText(name: string, settings: Settings, colors: Palette, data: Data): string {
	switch (name) {
		case 'path': {
			const max = /^[0-9]+$/.test(settings.PATH_MAX_LEN) ? Number(settings.PATH_MAX_LEN) : 40;
			const short =
				settings.PATH_ABBREV === '1' && data.path.length > max ? abbreviate(data.path) : data.path;
			return paint(colors.path, short);
		}
		case 'git': {
			if (!data.branch) return '';
			const state = settings.SHOW_GIT_STATUS === '1' && data.dirty ? ' *' : '';
			return paint(colors.branch, data.branch + state);
		}
		case 'pr': {
			if (!data.pr) return '';
			const { number, state, kind } = data.pr;
			const text = kind === 'mr' ? `MR !${number}` : `PR #${number}`;
			if (state === 'approved') return paint(colors.ok, `${text} approved`);
			if (state === 'changes_requested') return paint(colors.alert, `${text} changes requested`);
			if (state === 'pending') return paint(colors.notice, `${text} pending`);
			if (state === 'draft') return paint(colors.sep, `${text} draft`);
			return paint(colors.info, text);
		}
		case 'model': {
			if (!data.model) return '';
			const effort = data.effort && settings.SHOW_EFFORT === '1' ? ` (${data.effort})` : '';
			return paint(colors.model, data.model + effort);
		}
		case 'context': {
			if (data.contextPct === undefined) return '';
			const pct = Math.round(data.contextPct);
			const size = data.contextSize ?? 0;
			let label = '';
			if (size >= 1000000) label = ` (${Math.trunc(size / 1000000)}M)`;
			else if (size >= 1000) label = ` (${Math.trunc(size / 1000)}k)`;
			let text = `${pct}%${label}`;
			if (hasBar(settings, 'context')) text = `${bar(settings, pct, 10)} ${text}`;
			return paint(levelColor(colors, pct), text);
		}
		case 'quota_5h':
			return quota(settings, colors, name, '5h', data.fiveHour, data.now, 18000, false);
		case 'quota_7d':
			return quota(settings, colors, name, '7d', data.sevenDay, data.now, 604800, true);
		case 'cost': {
			if (data.costUsd !== undefined) return paint(colors.cost, `$${data.costUsd.toFixed(2)}`);
			const parts = [];
			if (data.premiumRequests !== undefined) parts.push(`${data.premiumRequests} req`);
			if (data.aiUnits) parts.push(`${data.aiUnits} AIU`);
			return parts.length > 0 ? paint(colors.cost, parts.join(', ')) : '';
		}
		case 'cache': {
			if (!data.cache) return '';
			if (!data.cache.warm) return paint(colors.notice, 'cache:cold');
			const until = data.cache.expiresAt;
			return until === undefined ? '' : paint(colors.info, `cache @${clock(until)}`);
		}
		case 'ram':
			return machine(settings, colors, name, 'ram', data.ram, data.ram ?? 0);
		case 'cpu':
			return machine(settings, colors, name, 'cpu', data.cpu, data.cpu ?? 0);
		case 'disk':
			return machine(settings, colors, name, 'disk', data.disk, data.disk ?? 0);
		case 'battery': {
			if (!data.battery) return '';
			const { pct, charging } = data.battery;
			// Worse when low: colored by what is missing, green on charge.
			return machine(settings, colors, name, 'bat', pct, charging ? 0 : 100 - pct, charging ? '+' : '');
		}
		default:
			return '';
	}
}

/** Returns the status line with its ANSI color codes, like the script does. */
export function render(settings: Settings, data: Data): string {
	const colors = palette(settings);
	const separator = ` ${paint(colors.sep, '|')} `;
	const all: string[] = [];
	const lines: string[][] = [[]];
	let extraColumns = 0;

	for (const name of segmentList(settings.SEGMENTS || DEFAULT_SEGMENTS)) {
		if (name === '/') {
			lines.push([]);
			continue;
		}
		let text = segmentText(name, settings, colors, data);
		if (!text) continue;
		const icon = ICONS[settings.ICONS]?.[name];
		if (icon) {
			// Inside the segment's own color, right after its first escape sequence.
			const color = text.slice(0, text.indexOf('m') + 1);
			text = `${color}${icon} ${text.slice(color.length)}`;
			// Emoji take two terminal columns.
			if (settings.ICONS === 'emoji') extraColumns += 1;
		}
		all.push(text);
		lines[lines.length - 1].push(text);
	}

	const single = all.join(separator);
	const broken = lines
		.filter((line) => line.length > 0)
		.map((line) => line.join(separator))
		.join('\n');

	if (settings.LAYOUT === 'one') return single;
	if (settings.LAYOUT === 'two') return broken;
	if (data.columns === undefined) return single;
	// eslint-disable-next-line no-control-regex
	const width = [...single.replace(/\x1b\[[0-9;]*m/g, '')].length + extraColumns;
	return width > data.columns - 4 ? broken : single;
}
