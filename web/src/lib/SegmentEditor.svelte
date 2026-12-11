<script lang="ts">
	import {
		BAR_SEGMENTS,
		LINE_BREAK,
		SEGMENT_LABELS,
		SEGMENTS,
		segmentList,
		type Segment,
		type Settings
	} from './settings.ts';

	let { settings = $bindable() }: { settings: Settings } = $props();

	let dragged = $state<number | null>(null);

	const tokens = $derived(segmentList(settings.SEGMENTS));
	const unused = $derived(SEGMENTS.filter((name) => !tokens.includes(name)));
	const bars = $derived(segmentList(settings.BARS));

	// Line breaks are numbered so that their buttons have distinct names.
	function label(token: string, index: number): string {
		if (token !== LINE_BREAK) return SEGMENT_LABELS[token as Segment];
		return `New line ${tokens.slice(0, index + 1).filter((t) => t === LINE_BREAK).length}`;
	}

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

	function toggleBar(name: string, on: boolean) {
		const kept = bars.filter((bar) => bar !== 'none' && bar !== name);
		if (on) kept.push(name);
		settings.BARS = kept.join(' ') || 'none';
	}
</script>

<h3>Segments</h3>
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
			<span class="grip" aria-hidden="true" title="Drag to reorder">⠿</span>
			<span class="name">{token === LINE_BREAK ? 'New line' : label(token, index)}</span>
			{#if (BAR_SEGMENTS as string[]).includes(token)}
				<label>
					<input
						type="checkbox"
						checked={bars.includes(token)}
						onchange={(event) => toggleBar(token, event.currentTarget.checked)}
						aria-label="Progress bar for {label(token, index)}"
					/>
					bar
				</label>
			{/if}
			<button
				type="button"
				aria-label="Move {label(token, index)} up"
				disabled={index === 0}
				onclick={() => move(index, index - 1)}>↑</button
			>
			<button
				type="button"
				aria-label="Move {label(token, index)} down"
				disabled={index === tokens.length - 1}
				onclick={() => move(index, index + 1)}>↓</button
			>
			<button
				type="button"
				aria-label="Remove {label(token, index)}"
				onclick={() => remove(index)}>✕</button
			>
		</li>
	{/each}
</ol>
<div class="add">
	{#each unused as name (name)}
		<button type="button" onclick={() => setTokens([...tokens, name])}>
			+ {SEGMENT_LABELS[name]}
		</button>
	{/each}
	<button type="button" onclick={() => setTokens([...tokens, LINE_BREAK])}>+ New line</button>
</div>

<style>
	h3 {
		margin: 0 0 0.4rem;
		font-size: 0.95rem;
	}

	ol {
		list-style: none;
		margin: 0;
		padding: 0;
	}

	li {
		display: flex;
		align-items: center;
		gap: 0.3rem;
		margin-bottom: 0.2rem;
		padding: 0.1rem 0.3rem 0.1rem 0.5rem;
		border: 1px solid var(--border);
		border-radius: 6px;
		background: var(--panel);
		font-size: 0.9rem;
		cursor: grab;
	}

	li.break {
		border-style: dashed;
		color: var(--muted);
	}

	li.dragged {
		opacity: 0.4;
	}

	.grip {
		color: var(--muted);
	}

	.name {
		flex: 1;
	}

	label {
		font-size: 0.8rem;
		color: var(--muted);
	}

	li button {
		padding: 0 0.45rem;
		line-height: 1.6;
	}

	.add {
		display: flex;
		flex-wrap: wrap;
		gap: 0.3rem;
		margin-top: 0.4rem;
	}

	.add button {
		padding: 0.1rem 0.5rem;
		font-size: 0.85rem;
	}
</style>
