// Runs statusline-command.sh and the TypeScript renderer on the same cases and
// compares their output byte for byte. The site is not deployed if they differ.
// Needs bash, jq, git.
import { execFileSync } from 'node:child_process';
import { chmodSync, mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { render, type Data } from '../src/lib/render.ts';
import { BAR_SEGMENTS, CHOICES, DEFAULTS, PRESETS, SEGMENTS, type Settings } from '../src/lib/settings.ts';

// Both sides format local times.
process.env.TZ = 'UTC';

const script = join(dirname(fileURLToPath(import.meta.url)), '..', '..', 'statusline-command.sh');
const tmp = mkdtempSync(join(tmpdir(), 'statusline-conformance-'));
const home = join(tmp, 'home');
const project = join(home, 'projects', 'my-app');
const bin = join(tmp, 'bin');
mkdirSync(project, { recursive: true });
mkdirSync(bin);
execFileSync('git', ['init', '-q', project]);
execFileSync('git', ['-C', project, 'symbolic-ref', 'HEAD', 'refs/heads/develop']);
writeFileSync(join(project, 'notes.txt'), 'uncommitted\n');

const now = Date.parse('2030-01-01T12:00:00Z') / 1000;

const full: Data = {
	path: '~/projects/my-app',
	branch: 'develop',
	dirty: true,
	model: 'Opus 5',
	effort: 'high',
	contextPct: 43,
	contextSize: 200000,
	costUsd: 1.23,
	fiveHour: { pct: 18, resetsAt: now + 9000 },
	sevenDay: { pct: 83, resetsAt: now + 270000 },
	cache: { warm: true, expiresAt: now + 3600 },
	pr: { number: 8, state: 'pending' },
	ram: 62,
	cpu: 35,
	disk: 91,
	battery: { pct: 47, charging: false },
	now
};

// Creates the files and JSON that make the script see the same data.
function runScript(settings: Settings, data: Data): string {
	const machine = mkdtempSync(join(tmp, 'machine-'));
	const proc = join(machine, 'proc');
	const power = join(machine, 'power');
	mkdirSync(proc);
	mkdirSync(join(power, 'BAT0'), { recursive: true });
	if (data.ram !== undefined) {
		writeFileSync(join(proc, 'meminfo'), `MemTotal: 100 kB\nMemAvailable: ${100 - data.ram} kB\n`);
	}
	if (data.cpu !== undefined) {
		writeFileSync(join(proc, 'loadavg'), `${(data.cpu / 100).toFixed(2)} 0.00 0.00 1/1 1\n`);
	}
	if (data.battery) {
		writeFileSync(join(power, 'BAT0', 'capacity'), `${data.battery.pct}\n`);
		writeFileSync(
			join(power, 'BAT0', 'status'),
			data.battery.charging ? 'Charging\n' : 'Discharging\n'
		);
	}
	const df = join(bin, 'df');
	writeFileSync(df, `#!/bin/sh\necho header\necho "/dev/x 100 1 1 ${data.disk ?? ''}% /"\n`);
	chmodSync(df, 0o755);

	const quota = (q: Data['fiveHour']) => q && { used_percentage: q.pct, resets_at: q.resetsAt };
	const payload = {
		workspace: { current_dir: data.path.replace(/^~/, home) },
		model: data.model ? { display_name: data.model } : undefined,
		effort: data.effort ? { level: data.effort } : undefined,
		context_window: { used_percentage: data.contextPct, context_window_size: data.contextSize },
		cost: { total_cost_usd: data.costUsd, total_premium_requests: data.premiumRequests },
		ai_used: data.aiUnits ? { formatted: data.aiUnits } : undefined,
		rate_limits: { five_hour: quota(data.fiveHour), seven_day: quota(data.sevenDay) },
		prompt_cache: data.cache && { warm: data.cache.warm, expires_at: data.cache.expiresAt },
		pr: data.pr && { number: data.pr.number, review_state: data.pr.state, kind: data.pr.kind }
	};
	const env: Record<string, string> = {
		PATH: `${bin}:${process.env.PATH}`,
		HOME: home,
		TZ: 'UTC',
		STATUSLINE_CONFIG: '/dev/null',
		STATUSLINE_NOW: String(data.now),
		STATUSLINE_PROC_DIR: proc,
		STATUSLINE_POWER_DIR: power,
		STATUSLINE_CORES: '1'
	};
	for (const [key, value] of Object.entries(settings)) env[`STATUSLINE_${key}`] = value;
	if (data.columns !== undefined) env.COLUMNS = String(data.columns);
	return execFileSync('bash', [script], { env, input: JSON.stringify(payload), encoding: 'utf8' });
}

const cases: [string, Partial<Settings>, Partial<Data>?][] = [];
const everything = `${SEGMENTS.slice(0, 3).join(' ')} / ${SEGMENTS.slice(3, 9).join(' ')} / ${SEGMENTS.slice(9).join(' ')}`;

for (const preset of PRESETS) cases.push([`preset ${preset.name}`, preset.settings]);
for (const [key, values] of Object.entries(CHOICES)) {
	for (const value of values) {
		cases.push([`${key}=${value}`, { SEGMENTS: everything, [key]: value }]);
	}
}
for (const theme of CHOICES.THEME) {
	for (const pct of [10, 60, 80, 95]) {
		cases.push([
			`theme ${theme} at ${pct}%`,
			{ SEGMENTS: 'context quota_5h ram battery', THEME: theme },
			{ contextPct: pct, ram: pct, fiveHour: { pct }, battery: { pct: 100 - pct, charging: false } }
		]);
	}
}
for (const style of CHOICES.BAR_STYLE) {
	cases.push([`bars everywhere, ${style}`, { SEGMENTS: everything, BARS: BAR_SEGMENTS.join(' '), BAR_STYLE: style }]);
}
cases.push(['no bar', { SEGMENTS: everything, BARS: 'none' }]);
for (const left of [600, 7500, 14400]) {
	cases.push([
		`pace and time left, ${left}s`,
		{ SEGMENTS: 'quota_5h', QUOTA_COLOR: 'pace', RESET: 'remaining' },
		{ fiveHour: { pct: 80, resetsAt: now + left } }
	]);
}
for (const icons of CHOICES.ICONS) {
	for (const columns of [60, 120, 200]) {
		cases.push([`auto layout, ${icons} icons, ${columns} columns`, { SEGMENTS: everything, ICONS: icons }, { columns }]);
	}
}
cases.push(['color overrides', { COLOR_PATH: '205', COLOR_GIT: '1', COLOR_MODEL: '255', COLOR_COST: '0', COLOR_SEPARATOR: '240' }]);
cases.push(['abbreviated path', { PATH_ABBREV: '1', PATH_MAX_LEN: '5' }]);
cases.push([
	'Copilot data',
	{},
	{ costUsd: undefined, premiumRequests: 2, aiUnits: '0.26', fiveHour: undefined, sevenDay: undefined, cache: undefined, pr: undefined, effort: undefined, contextSize: 1000000 }
]);
cases.push(['charging battery', { SEGMENTS: 'battery' }, { battery: { pct: 8, charging: true } }]);
cases.push(['cold cache, merge request', { SEGMENTS: 'cache pr' }, { cache: { warm: false }, pr: { number: 3, kind: 'mr' } }]);
for (const state of ['approved', 'changes_requested', 'draft']) {
	cases.push([`pull request ${state}`, { SEGMENTS: 'pr' }, { pr: { number: 1, state } }]);
}

let failures = 0;
for (const [name, partial, override] of cases) {
	const settings: Settings = { ...DEFAULTS, ...partial };
	const data: Data = { ...full, ...override };
	const expected = runScript(settings, data);
	const actual = render(settings, data);
	if (actual !== expected) {
		failures += 1;
		console.error(`FAIL ${name}\n  script: ${JSON.stringify(expected)}\n  web:    ${JSON.stringify(actual)}`);
	}
}
rmSync(tmp, { recursive: true, force: true });

console.log(`${cases.length - failures}/${cases.length} cases identical`);
if (failures > 0) process.exit(1);
