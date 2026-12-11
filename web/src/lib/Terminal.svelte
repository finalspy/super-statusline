<script lang="ts">
	import { toSpans } from './ansi.ts';
	import { render, type Data } from './render.ts';
	import type { Settings } from './settings.ts';

	// With "columns", the frame is as wide as that terminal, up to the room there is.
	// A thumbnail only illustrates: it is cut off rather than scrolled, and hidden
	// from screen readers.
	let {
		settings,
		data,
		thumb = false,
		columns
	}: { settings: Settings; data: Data; thumb?: boolean; columns?: number } = $props();

	const spans = $derived(toSpans(render(settings, data)));
</script>

<pre
	class="terminal"
	class:thumb
	aria-hidden={thumb}
	style:width={columns ? `calc(${columns}ch + 2rem)` : undefined}>{#each spans as span, index (index)}<span style={span.style}>{span.text}</span>{/each}</pre>

<style>
	.terminal {
		margin: 0;
		max-width: 100%;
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
		/* Dark scrollbar, whatever the page theme. */
		color-scheme: dark;
	}

	.thumb {
		position: relative;
		min-height: 0;
		padding: 0.45rem 0.7rem;
		overflow: hidden;
		font-size: 0.7rem;
		line-height: 1.5;
	}

	/* Fades what is cut off. */
	.thumb::after {
		content: '';
		position: absolute;
		inset: 0 0 0 auto;
		width: 2rem;
		background: linear-gradient(to right, transparent, #1e1e2e);
	}
</style>
