<script lang="ts">
	import { SAMPLE } from './sample.ts';
	import { PRESETS, presetSettings, type Preset } from './settings.ts';
	import Terminal from './Terminal.svelte';

	let {
		selected,
		onchoose,
		oncustomize
	}: {
		selected: string | undefined;
		onchoose: (preset: Preset) => void;
		oncustomize: () => void;
	} = $props();

	// Narrow enough for the "auto" layout to break lines in a thumbnail.
	const THUMB_SAMPLE = { ...SAMPLE, columns: 90 };
</script>

<fieldset>
	<legend class="sr-only">Ready-made styles</legend>
	{#each PRESETS as preset, index (preset.name)}
		<label class:selected={selected === preset.name}>
			<span class="head">
				<input
					type="radio"
					name="style"
					value={preset.name}
					checked={selected === preset.name}
					onchange={() => onchoose(preset)}
					aria-labelledby="style-{index}"
					aria-describedby="style-{index}-description"
				/>
				<span class="text">
					<strong id="style-{index}">{preset.name}</strong>
					{#if selected === preset.name}<em>✓ Selected</em>{/if}
					<small id="style-{index}-description">{preset.description}</small>
				</span>
			</span>
			<Terminal settings={presetSettings(preset)} data={THUMB_SAMPLE} thumb />
		</label>
	{/each}
</fieldset>
<button type="button" onclick={oncustomize}>Customize this style →</button>

<style>
	fieldset {
		display: grid;
		gap: 0.5rem;
		margin: 0 0 0.75rem;
		padding: 0;
		border: 0;
		min-width: 0;
	}

	label {
		display: grid;
		grid-template-columns: minmax(0, 14rem) minmax(0, 1fr);
		align-items: center;
		gap: 0.75rem;
		padding: 0.5rem;
		border: 2px solid var(--border);
		border-radius: 10px;
		background: var(--panel);
		cursor: pointer;
	}

	label.selected {
		border-color: var(--accent);
	}

	.head {
		display: flex;
		gap: 0.5rem;
		align-items: start;
	}

	input {
		margin: 0.3rem 0 0;
	}

	em {
		margin-left: 0.4rem;
		color: var(--accent);
		font-size: 0.8rem;
		font-style: normal;
	}

	small {
		display: block;
		color: var(--muted);
		line-height: 1.35;
	}

	@media (max-width: 40rem) {
		label {
			grid-template-columns: minmax(0, 1fr);
			gap: 0.4rem;
		}
	}
</style>
