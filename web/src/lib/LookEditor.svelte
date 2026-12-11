<script lang="ts">
	import { xterm } from './ansi.ts';
	import { CHOICES, COLOR_KEYS, sanitize, type ColorKey, type Settings } from './settings.ts';

	let { settings = $bindable(), repository }: { settings: Settings; repository: string } =
		$props();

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
		{ key: 'RESET', label: 'Quota renewal', names: { clock: 'Time of day', remaining: 'Time left' } },
		{ key: 'QUOTA_COLOR', label: 'Quota color', names: { usage: 'By usage', pace: 'By pace' } }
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
	const SWATCHES: [number, string][] = [
		[203, 'Coral'], [209, 'Orange'], [215, 'Apricot'], [221, 'Gold'], [227, 'Yellow'],
		[191, 'Lime'], [149, 'Olive'], [114, 'Green'], [79, 'Aqua'], [80, 'Turquoise'],
		[81, 'Sky'], [75, 'Azure'], [69, 'Blue'], [105, 'Periwinkle'], [141, 'Lavender'],
		[177, 'Orchid'], [213, 'Pink'], [205, 'Hot pink'], [255, 'White'], [245, 'Grey']
	];

	function colorName(value: string): string {
		if (value === '') return 'Theme';
		const swatch = SWATCHES.find(([color]) => String(color) === value);
		return swatch ? `${swatch[1]} ${value}` : `Color ${value}`;
	}
</script>

<h3>Look</h3>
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
{#if settings.ICONS === 'nerd'}
	<p class="note">
		Nerd Font icons only show if such a font is installed on this computer.
		<a href="{repository}#icons">How to install one</a>.
	</p>
{/if}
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

<h3 class="colors">Colors</h3>
<p class="note">Override one color of the theme. Usage levels always follow the theme.</p>
{#each COLOR_KEYS as key (key)}
	<!-- Sharing a name, only one palette is open at a time. -->
	<details name="colors">
		<summary>
			{COLOR_LABELS[key]}
			<span class="current">
				{#if settings[key] !== ''}
					<span class="dot" style="background:{xterm(Number(settings[key]))}"></span>
				{/if}
				{colorName(settings[key])}
			</span>
		</summary>
		<fieldset>
			<legend class="sr-only">{COLOR_LABELS[key]} color</legend>
			<label class="theme">
				<input type="radio" name={key} value="" bind:group={settings[key]} />
				Theme
			</label>
			{#each SWATCHES as [color, name] (color)}
				<input
					type="radio"
					class="swatch"
					name={key}
					value={String(color)}
					bind:group={settings[key]}
					style="background:{xterm(color)}"
					aria-label="{name} {color}"
					title="{name} {color}"
				/>
			{/each}
		</fieldset>
	</details>
{/each}

<style>
	h3 {
		margin: 0 0 0.4rem;
		font-size: 0.95rem;
	}

	h3.colors {
		margin-top: 0.75rem;
	}

	.option {
		display: flex;
		justify-content: space-between;
		align-items: center;
		gap: 0.75rem;
		margin-bottom: 0.25rem;
		font-size: 0.9rem;
	}

	select,
	input[type='number'] {
		padding: 0.1rem 0.4rem;
	}

	.toggle {
		display: block;
		font-size: 0.9rem;
	}

	.note {
		margin: 0.25rem 0;
		color: var(--muted);
		font-size: 0.85rem;
	}

	details {
		border-top: 1px solid var(--border);
		font-size: 0.9rem;
	}

	summary {
		padding: 0.15rem 0;
		cursor: pointer;
	}

	.current {
		margin-left: 0.5rem;
		color: var(--muted);
	}

	.dot {
		display: inline-block;
		width: 0.8rem;
		height: 0.8rem;
		border-radius: 50%;
		vertical-align: middle;
	}

	fieldset {
		display: flex;
		flex-wrap: wrap;
		gap: 0.3rem;
		align-items: center;
		margin: 0;
		padding: 0.3rem 0 0.5rem;
		border: 0;
	}

	.swatch {
		appearance: none;
		display: grid;
		place-content: center;
		width: 1.4rem;
		height: 1.4rem;
		margin: 0;
		border: 1px solid var(--border);
		border-radius: 50%;
		cursor: pointer;
	}

	.swatch:checked {
		outline: 2px solid var(--text);
		outline-offset: 1px;
	}

	.swatch:checked::after {
		content: '✓';
		color: #000;
		font-size: 0.85rem;
		font-weight: 700;
	}

	.swatch:focus-visible {
		outline: 2px solid var(--accent);
		outline-offset: 2px;
	}
</style>
