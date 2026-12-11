import type { Data } from './render.ts';

// A fixed clock keeps the preview stable between the build and the browser.
const now = Date.UTC(2030, 0, 1, 12, 0, 0) / 1000;

export const SAMPLE: Data = {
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
	disk: 57,
	battery: { pct: 47, charging: false },
	now
};
