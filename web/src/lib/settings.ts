// The settings of statusline-command.sh, as the web configurator handles them.
// Keys are the environment variable names without their STATUSLINE_ prefix.

export const SEGMENTS = [
	'path',
	'git',
	'pr',
	'model',
	'context',
	'quota_5h',
	'quota_7d',
	'cost',
	'cache',
	'ram',
	'cpu',
	'disk',
	'battery'
] as const;

export type Segment = (typeof SEGMENTS)[number];

export const LINE_BREAK = '/';

export const SEGMENT_LABELS: Record<Segment, string> = {
	path: 'Current directory',
	git: 'Git branch and status',
	pr: 'Pull request',
	model: 'Model',
	context: 'Context window',
	quota_5h: '5-hour quota',
	quota_7d: 'Weekly quota',
	cost: 'Session cost',
	cache: 'Prompt cache',
	ram: 'Memory',
	cpu: 'CPU load',
	disk: 'Disk space',
	battery: 'Battery'
};

export const BAR_SEGMENTS: Segment[] = [
	'context',
	'quota_5h',
	'quota_7d',
	'ram',
	'cpu',
	'disk',
	'battery'
];

export const CHOICES = {
	LAYOUT: ['auto', 'one', 'two'],
	THEME: ['default', 'pastel', 'contrast', 'mono'],
	ICONS: ['none', 'emoji', 'nerd'],
	BAR_STYLE: ['blocks', 'ascii'],
	RESET: ['clock', 'remaining'],
	QUOTA_COLOR: ['usage', 'pace'],
	SHOW_GIT_STATUS: ['1', '0'],
	SHOW_EFFORT: ['1', '0'],
	PATH_ABBREV: ['0', '1']
} as const;

export const COLOR_KEYS = [
	'COLOR_PATH',
	'COLOR_GIT',
	'COLOR_MODEL',
	'COLOR_COST',
	'COLOR_SEPARATOR'
] as const;

export type ColorKey = (typeof COLOR_KEYS)[number];

type ChoiceKey = keyof typeof CHOICES;

export type Settings = Record<ChoiceKey | ColorKey, string> & {
	SEGMENTS: string;
	BARS: string;
	PATH_MAX_LEN: string;
};

export const DEFAULT_SEGMENTS = 'path git pr / model context quota_5h quota_7d cost cache';

export const DEFAULTS: Settings = {
	SEGMENTS: DEFAULT_SEGMENTS,
	LAYOUT: 'auto',
	THEME: 'default',
	ICONS: 'none',
	BARS: 'context',
	BAR_STYLE: 'blocks',
	RESET: 'clock',
	QUOTA_COLOR: 'usage',
	SHOW_GIT_STATUS: '1',
	SHOW_EFFORT: '1',
	PATH_ABBREV: '0',
	PATH_MAX_LEN: '40',
	COLOR_PATH: '',
	COLOR_GIT: '',
	COLOR_MODEL: '',
	COLOR_COST: '',
	COLOR_SEPARATOR: ''
};

export interface Preset {
	name: string;
	description: string;
	settings: Partial<Settings>;
}

export const PRESETS: Preset[] = [
	{
		name: 'Standard',
		description: 'Everything about the session, on two lines when needed.',
		settings: {}
	},
	{
		name: 'Minimal',
		description: 'Where you are and how full the context is.',
		settings: { SEGMENTS: 'path git / model context', LAYOUT: 'one', PATH_ABBREV: '1' }
	},
	{
		name: 'Budget watcher',
		description: 'Bars on every quota, time left, colored by pace.',
		settings: {
			SEGMENTS: 'model context cost / quota_5h quota_7d cache',
			LAYOUT: 'two',
			BARS: 'context quota_5h quota_7d',
			RESET: 'remaining',
			QUOTA_COLOR: 'pace'
		}
	},
	{
		name: 'Emoji',
		description: 'An icon in front of everything, in pastel.',
		settings: { ICONS: 'emoji', THEME: 'pastel', LAYOUT: 'two' }
	},
	{
		name: 'Laptop',
		description: 'The session, plus memory, load, disk and battery.',
		settings: {
			SEGMENTS: 'path git / model context quota_5h / ram cpu disk battery',
			LAYOUT: 'two',
			BARS: 'context ram battery'
		}
	},
	{
		name: 'High contrast',
		description: 'Bright, bold, ASCII bars: for projectors and tired eyes.',
		settings: { THEME: 'contrast', BAR_STYLE: 'ascii', LAYOUT: 'two' }
	}
];

export function presetSettings(preset: Preset): Settings {
	return { ...DEFAULTS, ...preset.settings };
}

// The ready-made style these settings are, if any.
export function matchPreset(settings: Settings): Preset | undefined {
	const wanted = configFile(settings);
	return PRESETS.find((preset) => configFile(presetSettings(preset)) === wanted);
}

export function segmentList(value: string): string[] {
	return value.replaceAll(',', ' ').split(/\s+/).filter(Boolean);
}

// Settings can come from a shared link, and end up in a shell command the user
// pastes: only known keys with well-formed values get through.
export function sanitize(input: Record<string, unknown>): Settings {
	const settings: Settings = { ...DEFAULTS };
	for (const [key, value] of Object.entries(input)) {
		if (typeof value !== 'string') continue;
		if (key === 'SEGMENTS' || key === 'BARS') {
			const allowed: readonly string[] =
				key === 'SEGMENTS' ? [...SEGMENTS, LINE_BREAK] : [...BAR_SEGMENTS, 'none'];
			// A name can appear once: the editor keys its list on it. Line breaks repeat.
			const kept = segmentList(value).filter(
				(name, i, all) =>
					allowed.includes(name) && (name === LINE_BREAK || all.indexOf(name) === i)
			);
			// The order of the bars changes nothing: a fixed one lets two identical
			// configurations compare equal.
			if (key === 'BARS') kept.sort((a, b) => allowed.indexOf(a) - allowed.indexOf(b));
			if (kept.length > 0) settings[key] = kept.join(' ');
		} else if (key === 'PATH_MAX_LEN') {
			if (/^[0-9]{1,3}$/.test(value)) settings.PATH_MAX_LEN = value;
		} else if ((COLOR_KEYS as readonly string[]).includes(key)) {
			if (/^[0-9]{1,3}$/.test(value) && Number(value) <= 255) settings[key as ColorKey] = value;
		} else if (Object.hasOwn(CHOICES, key)) {
			const choices: readonly string[] = CHOICES[key as ChoiceKey];
			if (choices.includes(value)) settings[key as ChoiceKey] = value;
		}
	}
	return settings;
}

// Only what differs from the defaults, plus the segments, which people edit most.
export function changedSettings(settings: Settings): [string, string][] {
	return (Object.keys(DEFAULTS) as (keyof Settings)[])
		.filter((key) => key === 'SEGMENTS' || settings[key] !== DEFAULTS[key])
		.map((key) => [key, settings[key]]);
}

export function configFile(settings: Settings): string {
	const lines = changedSettings(sanitize(settings)).map(
		([key, value]) => `STATUSLINE_${key}=${value}`
	);
	return ['# super-statusline configuration', ...lines, ''].join('\n');
}

// Keeps the previous configuration as statusline.conf.bak.
export function applyCommand(settings: Settings): string {
	const file = '~/.claude/statusline.conf';
	return [
		`mkdir -p ~/.claude && { [ ! -f ${file} ] || cp ${file} ${file}.bak; }`,
		`cat > ${file} <<'EOF'`,
		`${configFile(settings)}EOF`
	].join('\n');
}
