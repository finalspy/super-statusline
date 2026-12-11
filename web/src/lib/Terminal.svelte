<script lang="ts">
	import { toSpans } from './ansi.ts';
	import { render, type Data } from './render.ts';
	import type { Settings } from './settings.ts';

	let { settings, data }: { settings: Settings; data: Data } = $props();

	const spans = $derived(toSpans(render(settings, data)));
</script>

<pre class="terminal">{#each spans as span, index (index)}<span style={span.style}>{span.text}</span>{/each}</pre>

<style>
	.terminal {
		margin: 0;
		padding: 0.9rem 1rem;
		overflow-x: auto;
		border-radius: 8px;
		background: #1e1e2e;
		color: #c8ccd4;
		font-family: 'JetBrainsMono Nerd Font', 'MesloLGS NF', 'FiraCode Nerd Font', ui-monospace,
			'DejaVu Sans Mono', Menlo, monospace;
		font-size: 0.85rem;
		line-height: 1.6;
		min-height: 4.6rem;
	}
</style>
