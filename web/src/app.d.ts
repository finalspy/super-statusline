declare global {
	/** Injected at build time, see vite.config.ts. */
	const __APP_VERSION__: string;
	const __BUILD_DATE__: string;
}

export {};
