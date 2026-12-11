<script lang="ts">
	import CopyButton from './CopyButton.svelte';
	import { applyCommand, configFile, type Settings } from './settings.ts';

	let {
		settings,
		style,
		shareLink
	}: { settings: Settings; style: string | undefined; shareLink: () => string } = $props();

	const INSTALL =
		'curl -fsSL https://raw.githubusercontent.com/finalspy/super-statusline/main/install.sh | bash';

	const command = $derived(applyCommand(settings));

	let installElement = $state<HTMLElement>();
	let commandElement = $state<HTMLElement>();

	function download() {
		const url = URL.createObjectURL(new Blob([configFile(settings)], { type: 'text/plain' }));
		const link = document.createElement('a');
		link.href = url;
		link.download = 'statusline.conf';
		link.click();
		URL.revokeObjectURL(url);
	}
</script>

<h2 id="apply-title">Use it in your terminal</h2>
<p class="tools">
	For Claude Code, GitHub Copilot CLI and Factory Droid (experimental): they share the same
	configuration file.
</p>
<h3>1. First time? Install once and pick your tools</h3>
<pre class="code" id="install-command" bind:this={installElement}>{INSTALL}</pre>
<div class="actions">
	<CopyButton label="Copy install command" text={() => INSTALL} fallback={() => installElement} />
</div>

<h3>2. Apply {style ? `“${style}”` : 'your style'}</h3>
<!-- Recreated on every change, which replays the highlight. -->
{#key command}
	<pre class="code flash" id="apply-command" bind:this={commandElement}>{command}</pre>
{/key}
<div class="actions">
	<CopyButton label="Copy command" text={() => command} fallback={() => commandElement} primary />
	<button type="button" onclick={download}>Download .conf</button>
	<CopyButton label="Copy share link" text={shareLink} />
</div>

<style>
	h2 {
		margin: 0;
		font-size: 1.05rem;
	}

	.tools {
		margin: 0.2rem 0 0;
		color: var(--muted);
		font-size: 0.85rem;
	}

	h3 {
		margin: 0.6rem 0 0.25rem;
		font-size: 0.95rem;
	}

	/* Wrapping is only visual: the copied text keeps its lines. */
	.code {
		margin: 0 0 0.35rem;
		padding: 0.5rem 0.7rem;
		border: 1px solid var(--border);
		border-radius: 8px;
		background: var(--panel);
		font-size: 0.78rem;
		line-height: 1.45;
		white-space: pre-wrap;
		overflow-wrap: anywhere;
	}

	.flash {
		animation: flash 400ms ease-out;
	}

	@keyframes flash {
		from {
			border-color: var(--accent);
			background: var(--highlight);
		}
	}

	@media (prefers-reduced-motion: reduce) {
		.flash {
			animation: none;
		}
	}

	.actions {
		display: flex;
		flex-wrap: wrap;
		align-items: center;
		gap: 0.4rem;
		font-size: 0.9rem;
	}
</style>
