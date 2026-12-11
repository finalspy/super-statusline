<script lang="ts">
	import { onMount } from 'svelte';
	import ApplyPanel from '#lib/ApplyPanel.svelte';
	import CopyButton from '#lib/CopyButton.svelte';
	import LookEditor from '#lib/LookEditor.svelte';
	import { SAMPLE } from '#lib/sample.ts';
	import SegmentEditor from '#lib/SegmentEditor.svelte';
	import {
		applyCommand,
		changedSettings,
		configFile,
		DEFAULTS,
		matchPreset,
		PRESETS,
		presetSettings,
		sanitize,
		type Preset,
		type Settings
	} from '#lib/settings.ts';
	import StylePicker from '#lib/StylePicker.svelte';
	import Terminal from '#lib/Terminal.svelte';

	const REPOSITORY = 'https://github.com/finalspy/super-statusline';

	const TABS = [
		{ id: 'styles', label: 'Ready-made styles' },
		{ id: 'customize', label: 'Customize' }
	] as const;

	type Tab = (typeof TABS)[number]['id'];

	let settings = $state<Settings>({ ...DEFAULTS });
	// The last ready-made style chosen, which "Reset" goes back to.
	let base = $state<Preset>(PRESETS[0]);
	// Own settings that ready-made styles replaced, the latest last.
	let replaced = $state<{ settings: Settings; base: Preset }[]>([]);
	// The configuration the last undo brought back.
	let restored = $state('');
	let announcement = $state('');
	let tab = $state<Tab>('styles');
	let columns = $state(120);
	let context = $state(SAMPLE.contextPct ?? 43);
	let adjusting = $state(false);
	let bandHeight = $state(0);
	let dark = $state(false);
	let ready = $state(false);

	const style = $derived(matchPreset(settings)?.name);
	// Offered only when it loses nothing: on a ready-made style, or on settings
	// just brought back and not edited since.
	const canUndo = $derived(
		replaced.length > 0 && (style !== undefined || configFile(settings) === restored)
	);
	const data = $derived({ ...SAMPLE, contextPct: context, columns });

	// What sticks under the preview, and scrolling to a focused control, need to
	// know how tall the preview is.
	$effect(() => {
		document.documentElement.style.setProperty('--band-height', `${bandHeight}px`);
	});

	function choose(preset: Preset) {
		// Going from one ready-made style to another loses nothing.
		if (!matchPreset(settings)) replaced.push({ settings: { ...settings }, base });
		settings = presetSettings(preset);
		base = preset;
		announcement = `${preset.name} applied. Command updated.`;
	}

	function undo() {
		const previous = replaced.pop();
		if (!previous) return;
		settings = previous.settings;
		base = previous.base;
		restored = configFile(settings);
		announcement = 'Your settings are back.';
	}

	// Left and right arrows move between tabs, as screen reader users expect.
	function onTabKey(event: KeyboardEvent) {
		if (event.key !== 'ArrowLeft' && event.key !== 'ArrowRight') return;
		event.preventDefault();
		tab = tab === 'styles' ? 'customize' : 'styles';
		document.getElementById(`tab-${tab}`)?.focus();
	}

	function shareLink(): string {
		const params = new URLSearchParams(changedSettings(settings));
		const page = typeof location === 'undefined' ? '' : location.origin + location.pathname;
		return `${page}#${params}`;
	}

	function setDark(value: boolean) {
		dark = value;
		document.documentElement.dataset.theme = dark ? 'dark' : 'light';
		localStorage.setItem('theme', dark ? 'dark' : 'light');
	}

	function loadHash() {
		const hash = location.hash.slice(1);
		// In-page anchors have no "=".
		if (!hash.includes('=')) return;
		settings = sanitize(Object.fromEntries(new URLSearchParams(hash)));
		base = matchPreset(settings) ?? PRESETS[0];
		replaced = [];
	}

	onMount(() => {
		if (localStorage.getItem('theme') === 'dark') setDark(true);
		loadHash();
		ready = true;
		window.addEventListener('hashchange', loadHash);
		return () => window.removeEventListener('hashchange', loadHash);
	});
</script>

<svelte:head>
	<title>super-statusline configurator</title>
	<meta
		name="description"
		content="Build your Claude Code or GitHub Copilot CLI status line in the browser, then copy the configuration."
	/>
</svelte:head>

<header>
	<div>
		<h1>super-statusline</h1>
		<p>Build your status line for Claude Code or GitHub Copilot CLI, then paste one command.</p>
	</div>
	<nav>
		<a href={REPOSITORY}>GitHub</a>
		<button type="button" onclick={() => setDark(!dark)} aria-pressed={dark}>Dark theme</button>
	</nav>
</header>

<main data-ready={ready}>
	<section class="band" aria-labelledby="preview-title" bind:clientHeight={bandHeight}>
		<div class="band-head">
			<h2 id="preview-title">Preview · {style ?? 'Custom'}</h2>
			{#if canUndo}
				<button type="button" class="undo" onclick={undo}>Undo, back to my settings</button>
			{/if}
			<button
				type="button"
				class="adjust"
				aria-expanded={adjusting}
				aria-controls="sliders"
				onclick={() => (adjusting = !adjusting)}>Adjust preview</button
			>
			<div class="sliders" id="sliders" class:open={adjusting}>
				<label>
					Context used: {context}%
					<input type="range" min="0" max="100" bind:value={context} />
				</label>
				<label>
					Terminal width: {columns} columns
					<input type="range" min="50" max="170" bind:value={columns} />
				</label>
			</div>
		</div>
		<Terminal {settings} {data} {columns} />
		{#if settings.LAYOUT !== 'auto'}
			<p class="fixed-layout">
				This layout is fixed: the width crops the lines but does not move the breaks.
			</p>
		{/if}
	</section>
	<p class="sr-only" role="status">{announcement}</p>

	<div class="columns">
		<div class="choose">
			<div class="tabs" role="tablist" aria-label="How to build your status line">
				{#each TABS as { id, label } (id)}
					<button
						type="button"
						role="tab"
						id="tab-{id}"
						aria-selected={tab === id}
						aria-controls="panel-{id}"
						tabindex={tab === id ? 0 : -1}
						onclick={() => (tab = id)}
						onkeydown={onTabKey}>{label}</button
					>
				{/each}
			</div>

			<div role="tabpanel" id="panel-styles" aria-labelledby="tab-styles" hidden={tab !== 'styles'}>
				<StylePicker selected={style} onchoose={choose} oncustomize={() => (tab = 'customize')} />
			</div>

			<div
				role="tabpanel"
				id="panel-customize"
				aria-labelledby="tab-customize"
				hidden={tab !== 'customize'}
			>
				<div class="based">
					<span>
						{style ? `Style: ${style}` : `Custom, based on ${base.name}`}
					</span>
					<button type="button" disabled={style === base.name} onclick={() => choose(base)}>
						Reset to {base.name}
					</button>
				</div>
				<div class="editor">
					<div><SegmentEditor bind:settings /></div>
					<div><LookEditor bind:settings repository={REPOSITORY} /></div>
				</div>
			</div>
		</div>

		<aside aria-labelledby="apply-title">
			<ApplyPanel {settings} {style} {shareLink} />
		</aside>
	</div>
</main>

<footer>
	<p>
		super-statusline {__APP_VERSION__}, {__BUILD_DATE__}. MIT license. ©@finalspy. Started from
		<a href="https://github.com/MrZzE00/2026-statusline">2026-statusline</a> by Norbert Jeff Nadir.
	</p>
</footer>

<!-- Small screens: the command is far down the page, its buttons are not. -->
<div class="bottom-bar">
	<CopyButton label="Copy command" text={() => applyCommand(settings)} primary />
	<CopyButton label="Share link" text={shareLink} />
</div>

<style>
	header,
	main,
	footer {
		max-width: 90rem;
		margin: 0 auto;
		padding: 0 1rem;
	}

	header {
		display: flex;
		flex-wrap: wrap;
		justify-content: space-between;
		align-items: center;
		gap: 0.5rem 1rem;
		padding-top: 0.6rem;
	}

	h1 {
		margin: 0;
		font-size: 1.4rem;
		line-height: 1.3;
	}

	header p {
		margin: 0;
		color: var(--muted);
		font-size: 0.9rem;
	}

	nav {
		display: flex;
		gap: 1rem;
		align-items: center;
	}

	nav button[aria-pressed='true'] {
		border-color: var(--accent);
	}

	.band {
		position: sticky;
		top: 0;
		z-index: 2;
		padding: 0.5rem 0;
		background: var(--bg);
	}

	.band-head {
		display: flex;
		flex-wrap: wrap;
		align-items: center;
		gap: 0.25rem 1rem;
		margin-bottom: 0.35rem;
	}

	h2 {
		margin: 0;
		font-size: 1.05rem;
	}

	.fixed-layout {
		margin: 0.25rem 0 0;
		color: var(--muted);
		font-size: 0.8rem;
	}

	.undo,
	.adjust {
		padding: 0.1rem 0.6rem;
		font-size: 0.85rem;
	}

	.adjust {
		display: none;
	}

	.sliders {
		display: flex;
		flex-wrap: wrap;
		gap: 0.25rem 1.5rem;
		margin-left: auto;
		font-size: 0.85rem;
	}

	.sliders label {
		display: flex;
		align-items: center;
		gap: 0.5rem;
	}

	.columns {
		display: grid;
		grid-template-columns: minmax(0, 3fr) minmax(0, 2fr);
		gap: 1.5rem;
		align-items: start;
	}

	aside {
		position: sticky;
		top: var(--band-height, 0);
		max-height: calc(100vh - var(--band-height, 0px));
		overflow-y: auto;
		padding-bottom: 0.5rem;
	}

	.tabs {
		display: flex;
		gap: 0.25rem;
		margin-bottom: 0.75rem;
		border-bottom: 1px solid var(--border);
	}

	[role='tab'] {
		border: 0;
		border-bottom: 3px solid transparent;
		border-radius: 0;
		background: none;
	}

	[role='tab'][aria-selected='true'] {
		border-bottom-color: var(--accent);
		font-weight: 700;
	}

	.based {
		display: flex;
		flex-wrap: wrap;
		justify-content: space-between;
		align-items: center;
		gap: 0.5rem;
		margin-bottom: 0.5rem;
		color: var(--muted);
		font-size: 0.9rem;
	}

	.editor {
		display: grid;
		grid-template-columns: repeat(auto-fit, minmax(min(100%, 18rem), 1fr));
		gap: 1.25rem;
		align-items: start;
	}

	footer {
		margin-top: 2rem;
		padding-bottom: 1rem;
		color: var(--muted);
		font-size: 0.85rem;
	}

	.bottom-bar {
		display: none;
	}

	@media (max-width: 60rem) {
		.columns {
			grid-template-columns: minmax(0, 1fr);
		}

		aside {
			position: static;
			max-height: none;
		}

		.adjust {
			display: inline-block;
			margin-left: auto;
		}

		.sliders {
			display: none;
			width: 100%;
			margin: 0;
		}

		.sliders.open {
			display: flex;
		}

		footer {
			padding-bottom: 5rem;
		}

		.bottom-bar {
			position: fixed;
			inset: auto 0 0 0;
			z-index: 3;
			display: flex;
			flex-wrap: wrap;
			justify-content: center;
			align-items: center;
			gap: 0.5rem;
			padding: 0.6rem;
			border-top: 1px solid var(--border);
			background: var(--bg);
		}
	}

	/* On a very short screen a stuck preview would leave nothing else visible. */
	@media (max-height: 30rem) {
		.band,
		aside {
			position: static;
			max-height: none;
		}
	}
</style>
