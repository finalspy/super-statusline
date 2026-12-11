// Generates the README images in docs/media/ by running the real scripts in a
// throwaway HOME and drawing their terminal output as SVG (animated for the
// screencasts). Needs node, bash, jq and git; no packages.
// Usage: node scripts/generate-media.mjs
import { execFileSync } from "node:child_process";
import { copyFileSync, mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const out = join(root, "docs", "media");

const COLUMNS = 108;
const CHAR_WIDTH = 8.4;
const LINE_HEIGHT = 19;
const PADDING = 16;
const TITLE_BAR = 30;

const FOREGROUND = "#cdd6f4";
const COLORS = {
  31: "#e8808c",
  32: "#8fc878",
  33: "#dcb35c",
  34: "#74a8f0",
  35: "#c792ea",
  36: "#62c4d0",
  37: "#9399b2",
  208: "#fa9a50",
};

const home = mkdtempSync(join(tmpdir(), "statusline-demo-"));
const scripts = join(home, ".claude", "scripts");
const project = join(home, "projects", "my-app");
mkdirSync(scripts, { recursive: true });
mkdirSync(project, { recursive: true });
for (const name of ["statusline-command.sh", "statusline-configure.sh"]) {
  copyFileSync(join(root, name), join(scripts, name));
}

// A minimal environment, so nothing from the machine running this shows up.
const env = {
  PATH: process.env.PATH,
  HOME: home,
  TERM: "xterm",
  TZ: "UTC",
  COLUMNS: String(COLUMNS),
};
execFileSync("git", ["init", "-q", project], { env });
execFileSync("git", ["-C", project, "symbolic-ref", "HEAD", "refs/heads/develop"], { env });
writeFileSync(join(project, "notes.txt"), "uncommitted\n");

const at = (time) => Date.parse(`2030-01-01T${time}:00Z`) / 1000;

const claudeSession = {
  workspace: { current_dir: project },
  model: { display_name: "Opus 5" },
  effort: { level: "high" },
  context_window: { used_percentage: 43, context_window_size: 200000 },
  cost: { total_cost_usd: 1.23 },
  rate_limits: {
    five_hour: { used_percentage: 18, resets_at: at("14:30") },
    seven_day: { used_percentage: 83, resets_at: at("09:00") + 5 * 86400 },
  },
  prompt_cache: { warm: true, expires_at: at("13:30") },
  pr: { number: 8, review_state: "pending" },
};

const copilotSession = {
  cwd: project,
  model: { display_name: "Copilot Fusion" },
  cost: { total_premium_requests: 2 },
  context_window: { displayed_context_limit: 200000, current_context_used_percentage: 15 },
  ai_used: { formatted: "0.26" },
};

function statusLine(session, settings = {}) {
  return execFileSync("bash", [join(scripts, "statusline-command.sh")], {
    env: { ...env, ...settings },
    input: JSON.stringify(session),
    encoding: "utf8",
  });
}

const dim = (text) => `\x1b[2;37m${text}\x1b[0m`;
const bold = (text) => `\x1b[36m${text}\x1b[0m`;

// Splits a line holding ANSI color codes into [text, color] runs, wrapped to the
// terminal width.
function wrap(line) {
  const rows = [[]];
  let color = FOREGROUND;
  let column = 0;
  for (const part of line.split(/(\x1b\[[0-9;]*m)/)) {
    const code = /^\x1b\[([0-9;]*)m$/.exec(part);
    if (code) {
      const last = code[1].split(";").pop();
      color = COLORS[last] ?? FOREGROUND;
      continue;
    }
    for (const piece of part.split(/(\p{Emoji_Presentation})/u)) {
      const wide = /^\p{Emoji_Presentation}$/u.test(piece);
      let rest = [...piece];
      while (rest.length > 0) {
        const cells = wide ? 2 : 1;
        if (column + cells > COLUMNS) {
          rows.push([]);
          column = 0;
        }
        const chunk = rest.slice(0, wide ? 1 : COLUMNS - column);
        const width = chunk.length * cells;
        rows.at(-1).push({ text: chunk.join(""), color, column, width });
        column += width;
        rest = rest.slice(chunk.length);
      }
    }
  }
  return rows;
}

const escape = (text) => text.replaceAll("&", "&amp;").replaceAll("<", "&lt;").replaceAll(">", "&gt;");

function drawRows(rows) {
  return rows
    .map((runs, index) => {
      const y = TITLE_BAR + PADDING + index * LINE_HEIGHT + 12;
      const spans = runs
        .map(({ text, color, column, width }) => {
          const x = (PADDING + column * CHAR_WIDTH).toFixed(1);
          const length = (width * CHAR_WIDTH).toFixed(1);
          return `<tspan x="${x}" fill="${color}" textLength="${length}">${escape(text)}</tspan>`;
        })
        .join("");
      return `<text y="${y}" xml:space="preserve">${spans}</text>`;
    })
    .join("\n");
}

// frames: [{ lines: string[], seconds: number }]. One frame gives a still image.
function terminal(title, frames) {
  const screens = frames.map((frame) => ({ ...frame, rows: frame.lines.flatMap(wrap) }));
  const height = TITLE_BAR + 2 * PADDING + Math.max(...screens.map((s) => s.rows.length)) * LINE_HEIGHT;
  const width = Math.ceil(2 * PADDING + COLUMNS * CHAR_WIDTH);
  const total = screens.reduce((sum, s) => sum + s.seconds, 0);

  let style = "";
  let start = 0;
  const body = screens
    .map((screen, index) => {
      if (screens.length === 1) return drawRows(screen.rows);
      const from = ((start / total) * 100).toFixed(3);
      start += screen.seconds;
      const to = ((start / total) * 100).toFixed(3);
      const before = index === 0 ? "" : "0%{visibility:hidden}";
      const after = index === screens.length - 1 ? "100%{visibility:visible}" : `${to}%{visibility:hidden}`;
      style += `@keyframes f${index}{${before}${from}%{visibility:visible}${after}}`;
      style += `.f${index}{visibility:hidden;animation:f${index} ${total.toFixed(1)}s step-end infinite}`;
      return `<g class="f${index}">\n${drawRows(screen.rows)}\n</g>`;
    })
    .join("\n");

  return `<svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}" viewBox="0 0 ${width} ${height}" role="img" aria-label="${escape(title)}">
<style>text{font-family:ui-monospace,SFMono-Regular,Menlo,Consolas,'DejaVu Sans Mono',monospace;font-size:14px}${style}</style>
<rect width="${width}" height="${height}" rx="8" fill="#1e1e2e"/>
<circle cx="18" cy="15" r="5" fill="#f38ba8"/><circle cx="36" cy="15" r="5" fill="#f9e2af"/><circle cx="54" cy="15" r="5" fill="#a6e3a1"/>
<text x="${width / 2}" y="19" text-anchor="middle" fill="#9399b2">${escape(title)}</text>
${body}
</svg>
`;
}

const rule = dim("─".repeat(COLUMNS));
const session = (tool, line) => [bold(tool), rule, "> ", rule, ...line.split("\n")];

function overview() {
  return terminal("super-statusline", [
    {
      seconds: 1,
      lines: [
        ...session("Claude Code", statusLine(claudeSession, { STATUSLINE_LAYOUT: "two" })),
        "",
        ...session("GitHub Copilot CLI", statusLine(copilotSession, { STATUSLINE_LAYOUT: "two" })),
        "",
        bold("With emoji icons and bars on the quotas"),
        ...statusLine(claudeSession, {
          STATUSLINE_LAYOUT: "two",
          STATUSLINE_ICONS: "emoji",
          STATUSLINE_BARS: "context quota_5h quota_7d",
          STATUSLINE_SEGMENTS: "path git pr / model context quota_5h quota_7d cost",
        }).split("\n"),
      ],
    },
  ]);
}

function install() {
  const frames = [];
  const screen = [];
  const show = (seconds) => frames.push({ lines: [...screen], seconds });
  const say = (text, seconds = 1.2) => {
    screen.push(dim(`# ${text}`));
    show(seconds);
  };
  const type = (command, prompt = "$") => {
    screen.push("");
    for (let end = 0; end < command.length; end += 6) {
      screen[screen.length - 1] = `${prompt} ${command.slice(0, end)}█`;
      show(0.07);
    }
    screen[screen.length - 1] = `${prompt} ${command}`;
    show(0.8);
  };

  // Run the real installer against the demo HOME, from this checkout, answering
  // its two questions: tools 1 and 2, no configurator.
  mkdirSync(join(home, ".copilot"), { recursive: true });
  const answers = join(home, "answers");
  writeFileSync(answers, "1 2\nn\n");
  const output = execFileSync("bash", [join(root, "install.sh")], {
    env: { ...env, STATUSLINE_BASE_URL: `file://${root}`, STATUSLINE_TTY: answers },
    encoding: "utf8",
  })
    .replaceAll(home, "~")
    // Answers read from a file are not echoed: show what a user would type.
    .replace(/(Numbers, separated by spaces[^:]*: )/, "$11 2\n")
    .replace("Run the configurator now? [Y/n] ", "Run the configurator now? [Y/n] n\n");

  say("Install: one command, then follow the steps");
  type("curl -fsSL https://raw.githubusercontent.com/finalspy/super-statusline/main/install.sh | bash");
  for (const line of output.trimEnd().split("\n")) {
    screen.push(line);
    // Leave time to read the question about tools.
    show(line.startsWith("Numbers") ? 2.5 : 0.35);
  }
  show(3);
  screen.length = 0;
  say("Restart the tool");
  type("claude");
  screen.push(rule, "> ", rule, ...statusLine(claudeSession, { STATUSLINE_LAYOUT: "two" }).split("\n"));
  show(6);
  return terminal("Installation", frames);
}

function configure() {
  // One answer per question: full preset, keep the order, git status, effort,
  // no path abbreviation, bars on quotas too, blocks, time left, colors by
  // usage, emoji icons, default theme, automatic layout, save.
  const answers = ["3", "", "y", "y", "n", "2", "1", "2", "1", "2", "1", "3", "y"];
  const output = execFileSync("bash", [join(scripts, "statusline-configure.sh")], {
    cwd: project,
    env,
    input: answers.map((a) => `${a}\n`).join(""),
    encoding: "utf8",
  }).replaceAll(home, "~");

  const marker = "Status line configuration - ";
  const screens = output.split(marker).slice(1);
  if (screens.length !== answers.length) {
    throw new Error(`configurator asked ${screens.length} questions, expected ${answers.length}`);
  }

  const frames = [{ seconds: 1.5, lines: ["$ ~/.claude/scripts/statusline-configure.sh"] }];
  screens.forEach((text, index) => {
    const isLast = index === screens.length - 1;
    // Piped input is not echoed: the saved message follows the last prompt.
    const [question, saved] = isLast ? text.split("[Y/n] ") : [text, ""];
    const lines = `${marker}${question}${isLast ? "[Y/n] " : ""}`.trimEnd().split("\n");
    const typed = [...lines.slice(0, -1), `${lines.at(-1)} ${answers[index]}`];
    frames.push({ seconds: 2.5, lines }, { seconds: 0.8, lines: typed });
    if (isLast) frames.push({ seconds: 5, lines: [...typed, ...saved.trimEnd().split("\n")] });
  });
  return terminal("Configurator", frames);
}

try {
  mkdirSync(out, { recursive: true });
  for (const [name, draw] of Object.entries({ overview, install, configure })) {
    writeFileSync(join(out, `${name}.svg`), draw());
    console.log(`docs/media/${name}.svg`);
  }
} finally {
  rmSync(home, { recursive: true, force: true });
}
