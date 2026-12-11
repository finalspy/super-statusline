<script lang="ts">
	import { onMount } from 'svelte';
	import { xterm } from '#lib/ansi.ts';
	import { SAMPLE } from '#lib/sample.ts';
	import {
		applyCommand,
		BAR_SEGMENTS,
		CHOICES,
		COLOR_KEYS,
		configFile,
		changedSettings,
		DEFAULTS,
		LINE_BREAK,
		PRESETS,
		sanitize,
		SEGMENT_LABELS,
		SEGMENTS,
		segmentList,
		type ColorKey,
		type Preset,
		type Segment,
		type Settings
	} from '#lib/settings.ts';
	import Terminal from '#lib/Terminal.svelte';

	const REPOSITORY = 'https://github.com/finalspy/super-statusline';
	const INSTALL =
		'curl -fsSL https://raw.githubusercontent.com/finalspy/super-statusline/main/install.sh | bash';

	const OPTIONS: { key: keyof typeof CHOICES; label: string; names: Record<string, string> }[] = [
		{
			key: 'THEME',
			label: 'Color theme',
			names: { default: 'Default', pastel: 'Pastel', contrast: 'High contrast', mono: 'Monochrome' }
		},
		{
			key: 'LAYOUT',
			label: 'Layout',
			names: { auto: 'Fit the terminal width', one: 'One line', two: 'Always break lines' }
		},
		{ key: 'ICONS', label: 'Icons', names: { none: 'None', emoji: 'Emoji', nerd: 'Nerd Font' } },
		{ key: 'BAR_STYLE', label: 'Bar style', names: { blocks: 'Blocks', ascii: 'ASCII' } },
		{
			key: 'RESET',
			label: 'Quota renewal',
			names: { clock: 'Time of day', remaining: 'Time left' }
		},
		{
			key: 'QUOTA_COLOR',
			label: 'Quota color',
			names: { usage: 'By usage', pace: 'By pace' }
		}
	];

	const TOGGLES: { key: 'SHOW_GIT_STATUS' | 'SHOW_EFFORT' | 'PATH_ABBREV'; label: string }[] = [
		{ key: 'SHOW_GIT_STATUS', label: 'Mark uncommitted changes' },
		{ key: 'SHOW_EFFORT', label: 'Show the reasoning effort' },
		{ key: 'PATH_ABBREV', label: 'Abbreviate long paths' }
	];

	const COLOR_LABELS: Record<ColorKey, string> = {
		COLOR_PATH: 'Path',
		COLOR_GIT: 'Git',
		COLOR_MODEL: 'Model',
		COLOR_COST: 'Cost',
		COLOR_SEPARATOR: 'Separator'
	};

	// A readable subset of the 256-color palette.
	const SWATCHES = [
		203, 209, 215, 221, 227, 191, 149, 114, 79, 80, 81, 75, 69, 105, 141, 177, 213, 205, 255, 245
	];

	// Narrow enough for the "auto" layout to break lines in the gallery.
	const PRESET_SAMPLE = { ...SAMPLE, columns: 90 };

	let settings = $state<Settings>({ ...DEFAULTS });
	let columns = $state(120);
	let context = $state(SAMPLE.contextPct ?? 43);
	let dragged = $state<number | null>(null);
	let copied = $state('');
	let dark = $state(false);
	let ready = $state(false);

	const tokens = $derived(segmentList(settings.SEGMENTS));
	const unused = $derived(SEGMENTS.filter((name) => !tokens.includes(name)));
	const bars = $derived(segmentList(settings.BARS));
	const data = $derived({ ...SAMPLE, contextPct: context, columns });

	function setTokens(next: string[]) {
		settings.SEGMENTS = next.join(' ');
	}

	function move(from: number, to: number) {
		if (to < 0 || to >= tokens.length || from === to) return;
		const next = [...tokens];
		next.splice(to, 0, ...next.splice(from, 1));
		setTokens(next);
	}

	function remove(index: number) {
		// An empty list means "the defaults" to the script: keep at least one segment.
		const next = tokens.filter((_, i) => i !== index);
		if (next.some((token) => token !== LINE_BREAK)) setTokens(next);
	}

	function toggleBar(name: Segment, on: boolean) {
		const kept = bars.filter((bar) => bar !== 'none' && bar !== name);
		if (on) kept.push(name);
		settings.BARS = kept.join(' ') || 'none';
	}

	function applyPreset(preset: Preset) {
		settings = { ...DEFAULTS, ...preset.settings };
	}

	function shareLink(): string {
		const params = new URLSearchParams(changedSettings(settings));
		return `${location.origin}${location.pathname}#${params}`;
	}

	async function copy(label: string, text: string) {
		try {
			await navigator.clipboard.writeText(text);
			copied = `${label} copied`;
		} catch (error) {
			console.error('clipboard write failed', error);
			copied = 'Copy failed: select the text and copy it by hand';
		}
	}

	function download() {
		const url = URL.createObjectURL(new Blob([configFile(settings)], { type: 'text/plain' }));
		const link = document.createElement('a');
		link.href = url;
		link.download = 'statusline.conf';
		link.click();
		URL.revokeObjectURL(url);
	}

	function toggleDark() {
		dark = !dark;
		document.documentElement.dataset.theme = dark ? 'dark' : 'light';
		localStorage.setItem('theme', dark ? 'dark' : 'light');
	}

	function loadHash() {
		const hash = location.hash.slice(1);
		// In-page anchors have no "=".
		if (hash.includes('=')) settings = sanitize(Object.fromEntries(new URLSearchParams(hash)));
	}

	onMount(() => {
		if (localStorage.getItem('theme') === 'dark') toggleDark();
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
		<button type="button" onclick={toggleDark} aria-pressed={dark}>
			{dark ? 'Light theme' : 'Dark theme'}
		</button>
	</nav>
</header>

<main data-ready={ready}>
	<section aria-labelledby="presets-title">
		<h2 id="presets-title">Start from a ready-made one</h2>
		<ul class="presets">
			{#each PRESETS as preset (preset.name)}
				<li>
					<div class="preset-head">
						<div>
							<h3>{preset.name}</h3>
							<p>{preset.description}</p>
						</div>
						<button type="button" onclick={() => applyPreset(preset)}>Use</button>
					</div>
					<Terminal settings={{ ...DEFAULTS, ...preset.settings }} data={PRESET_SAMPLE} />
				</li>
			{/each}
		</ul>
	</section>

	<section class="preview" aria-labelledby="preview-title">
		<h2 id="preview-title">Preview</h2>
		<Terminal {settings} {data} />
		<div class="sliders">
			<label>
				Context used: {context}%
				<input type="range" min="0" max="100" bind:value={context} />
			</label>
			<label>
				Terminal width: {columns} columns
				<input type="range" min="50" max="220" bind:value={columns} />
			</label>
		</div>
		{#if settings.ICONS === 'nerd'}
			<p class="note">
				Nerd Font icons only show if such a font is installed on this computer.
				<a href="{REPOSITORY}#icons">How to install one</a>.
			</p>
		{/if}
	</section>

	<div class="editor">
		<section aria-labelledby="segments-title">
			<h2 id="segments-title">Segments</h2>
			<p class="note">Drag to reorder, or use the arrows.</p>
			<ol>
				{#each tokens as token, index (token === LINE_BREAK ? `break-${index}` : token)}
					<li
						draggable="true"
						class:break={token === LINE_BREAK}
						class:dragged={dragged === index}
						ondragstart={(event) => {
							dragged = index;
							event.dataTransfer?.setData('text/plain', token);
						}}
						ondragover={(event) => event.preventDefault()}
						ondrop={(event) => {
							event.preventDefault();
							if (dragged !== null) move(dragged, index);
						}}
						ondragend={() => (dragged = null)}
					>
						<span class="name">
							{token === LINE_BREAK ? 'New line' : SEGMENT_LABELS[token as Segment]}
						</span>
						{#if BAR_SEGMENTS.includes(token as Segment)}
							<label class="bar-toggle">
								<input
									type="checkbox"
									checked={bars.includes(token)}
									onchange={(event) => toggleBar(token as Segment, event.currentTarget.checked)}
								/>
								bar
							</label>
						{/if}
						<button
							type="button"
							aria-label="Move up"
							disabled={index === 0}
							onclick={() => move(index, index - 1)}>↑</button
						>
						<button
							type="button"
							aria-label="Move down"
							disabled={index === tokens.length - 1}
							onclick={() => move(index, index + 1)}>↓</button
						>
						<button type="button" aria-label="Remove" onclick={() => remove(index)}>✕</button>
					</li>
				{/each}
			</ol>
			<div class="add">
				{#each unused as name (name)}
					<button type="button" onclick={() => setTokens([...tokens, name])}>
						+ {SEGMENT_LABELS[name]}
					</button>
				{/each}
				<button type="button" onclick={() => setTokens([...tokens, LINE_BREAK])}>
					+ New line
				</button>
			</div>
		</section>

		<section aria-labelledby="options-title">
			<h2 id="options-title">Options</h2>
			{#each OPTIONS as option (option.key)}
				<label class="option">
					{option.label}
					<select bind:value={settings[option.key]}>
						{#each CHOICES[option.key] as value (value)}
							<option {value}>{option.names[value]}</option>
						{/each}
					</select>
				</label>
			{/each}
			{#each TOGGLES as toggle (toggle.key)}
				<label class="toggle">
					<input
						type="checkbox"
						checked={settings[toggle.key] === '1'}
						onchange={(event) => (settings[toggle.key] = event.currentTarget.checked ? '1' : '0')}
					/>
					{toggle.label}
				</label>
			{/each}
			{#if settings.PATH_ABBREV === '1'}
				<label class="option">
					Abbreviate paths longer than
					<input
						type="number"
						min="0"
						max="999"
						value={settings.PATH_MAX_LEN}
						onchange={(event) =>
							(settings.PATH_MAX_LEN = sanitize({
								PATH_MAX_LEN: event.currentTarget.value
							}).PATH_MAX_LEN)}
					/>
				</label>
			{/if}

			<h2>Colors</h2>
			<p class="note">Override one color of the theme. Usage levels always follow the theme.</p>
			{#each COLOR_KEYS as key (key)}
				<fieldset>
					<legend>{COLOR_LABELS[key]}</legend>
					<button
						type="button"
						class="swatch-default"
						aria-pressed={settings[key] === ''}
						onclick={() => (settings[key] = '')}>Theme</button
					>
					{#each SWATCHES as color (color)}
						<button
							type="button"
							class="swatch"
							style="background:{xterm(color)}"
							aria-label="Color {color}"
							aria-pressed={settings[key] === String(color)}
							onclick={() => (settings[key] = String(color))}
						></button>
					{/each}
				</fieldset>
			{/each}
		</section>
	</div>

	<section aria-labelledby="apply-title">
		<h2 id="apply-title">Use it</h2>
		<h3>1. Install super-statusline, if you have not yet</h3>
		<pre class="code">{INSTALL}</pre>
		<button type="button" onclick={() => copy('Install command', INSTALL)}>Copy</button>

		<h3>2. Paste this in your terminal to apply your configuration</h3>
		<pre class="code">{applyCommand(settings)}</pre>
		<div class="actions">
			<button
				type="button"
				class="primary"
				onclick={() => copy('Command', applyCommand(settings))}>Copy command</button
			>
			<button type="button" onclick={download}>Download statusline.conf</button>
			<button type="button" onclick={() => copy('Link', shareLink())}>Copy share link</button>
			<button type="button" onclick={() => (settings = { ...DEFAULTS })}>Reset</button>
		</div>
		<p role="status">{copied}</p>
	</section>
</main>

<footer>
	<p>
		super-statusline {__APP_VERSION__}, {__BUILD_DATE__}. MIT license. ©@finalspy. Started from
		<a href="https://github.com/MrZzE00/2026-statusline">2026-statusline</a> by Norbert Jeff Nadir.
	</p>
</footer>

<style>
	header,
	main,
	footer {
		max-width: 64rem;
		margin: 0 auto;
		padding: 0 1rem;
	}

	header {
		display: flex;
		flex-wrap: wrap;
		justify-content: space-between;
		align-items: center;
		gap: 1rem;
		padding-top: 1rem;
	}

	h1,
	header p {
		margin: 0;
	}

	nav {
		display: flex;
		gap: 1rem;
		align-items: center;
	}

	h2 {
		margin: 1.5rem 0 0.5rem;
		font-size: 1.15rem;
	}

	h3 {
		margin: 0.75rem 0 0.25rem;
		font-size: 1rem;
	}

	ul,
	ol {
		list-style: none;
		margin: 0;
		padding: 0;
	}

	.presets {
		display: grid;
		grid-template-columns: minmax(0, 1fr);
		gap: 0.75rem;
	}

	.presets li {
		min-width: 0;
		padding: 0.75rem;
		border: 1px solid var(--border);
		border-radius: 10px;
		background: var(--panel);
	}

	.preset-head {
		display: flex;
		justify-content: space-between;
		align-items: start;
		gap: 0.75rem;
		margin-bottom: 0.5rem;
	}

	.preset-head h3,
	.preset-head p {
		margin: 0;
	}

	.preset-head p,
	.note {
		color: var(--muted);
		font-size: 0.9rem;
	}

	.preview {
		position: sticky;
		top: 0;
		z-index: 1;
		background: var(--bg);
		padding-bottom: 0.5rem;
	}

	.sliders {
		display: flex;
		flex-wrap: wrap;
		gap: 1.5rem;
		margin-top: 0.5rem;
		font-size: 0.9rem;
	}

	.sliders label {
		display: flex;
		align-items: center;
		gap: 0.5rem;
	}

	.editor {
		display: grid;
		grid-template-columns: repeat(auto-fit, minmax(min(100%, 22rem), 1fr));
		gap: 1.5rem;
		align-items: start;
	}

	ol li {
		display: flex;
		align-items: center;
		gap: 0.35rem;
		margin-bottom: 0.35rem;
		padding: 0.35rem 0.6rem;
		border: 1px solid var(--border);
		border-radius: 8px;
		background: var(--panel);
		cursor: grab;
	}

	ol li.break {
		border-style: dashed;
		color: var(--muted);
	}

	ol li.dragged {
		opacity: 0.4;
	}

	.name {
		flex: 1;
	}

	.bar-toggle {
		font-size: 0.85rem;
		color: var(--muted);
	}

	.add,
	.actions {
		display: flex;
		flex-wrap: wrap;
		gap: 0.4rem;
		margin-top: 0.6rem;
	}

	.option {
		display: flex;
		justify-content: space-between;
		align-items: center;
		gap: 1rem;
		margin-bottom: 0.4rem;
	}

	.toggle {
		display: block;
		margin-bottom: 0.25rem;
	}

	fieldset {
		display: flex;
		flex-wrap: wrap;
		gap: 0.25rem;
		align-items: center;
		margin: 0 0 0.5rem;
		padding: 0;
		border: 0;
	}

	legend {
		margin-bottom: 0.2rem;
		font-size: 0.9rem;
	}

	.swatch {
		width: 1.3rem;
		height: 1.3rem;
		padding: 0;
		border-radius: 50%;
	}

	.swatch-default {
		font-size: 0.8rem;
		padding: 0.05rem 0.5rem;
	}

	fieldset button[aria-pressed='true'] {
		outline: 2px solid var(--text);
		outline-offset: 1px;
	}

	.code {
		margin: 0 0 0.4rem;
		padding: 0.75rem 1rem;
		overflow-x: auto;
		border: 1px solid var(--border);
		border-radius: 8px;
		background: var(--panel);
		font-size: 0.85rem;
	}

	footer {
		margin-top: 2rem;
		padding-bottom: 2rem;
		color: var(--muted);
		font-size: 0.85rem;
	}
</style>
