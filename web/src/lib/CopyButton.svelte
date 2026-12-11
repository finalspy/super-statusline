<script lang="ts">
	// A copy button that says what happened right next to itself.
	let {
		label,
		text,
		primary = false,
		fallback
	}: {
		label: string;
		text: () => string;
		primary?: boolean;
		/** Element holding the text, selected when the clipboard is refused. */
		fallback?: () => HTMLElement | undefined;
	} = $props();

	let copied = $state<string | null>(null);
	let failed = $state(false);
	let timer: ReturnType<typeof setTimeout> | undefined;

	// "Copied" disappears as soon as the text to copy is no longer what was copied.
	const done = $derived(copied !== null && copied === text());

	async function copy() {
		const value = text();
		clearTimeout(timer);
		failed = false;
		try {
			await navigator.clipboard.writeText(value);
			copied = value;
			timer = setTimeout(() => (copied = null), 2000);
		} catch (error) {
			console.error('clipboard write failed', error);
			copied = null;
			failed = true;
			const element = fallback?.();
			if (element) getSelection()?.selectAllChildren(element);
		}
	}
</script>

<button type="button" class:primary onclick={copy}>{done ? '✓ Copied' : label}</button>
<span role="status" class:sr-only={!failed}>
	{#if failed}
		{fallback
			? 'Copy failed: the text is selected, press Ctrl+C.'
			: 'Copy failed: copy the text from the box.'}
	{:else if done}
		Copied
	{/if}
</span>
<!-- Without an element on the page that holds the text, show it. -->
{#if failed && !fallback}
	<textarea
		readonly
		rows="3"
		aria-label="Text of “{label}”"
		value={text()}
		onfocus={(event) => event.currentTarget.select()}
	></textarea>
{/if}

<style>
	textarea {
		width: 100%;
		border: 1px solid var(--border);
		border-radius: 6px;
		background: var(--panel);
		color: inherit;
		font-family: ui-monospace, monospace;
		font-size: 0.78rem;
	}
</style>
