---
name: Bug report
about: Something is displayed wrong, or not at all
title: ""
labels: bug
---

**What happened, and what did you expect?**

**Environment**

- Tool and version (Claude Code, Copilot CLI or Droid):
- Operating system and `bash --version`:
- super-statusline version (release number):

**Configuration**

Content of `~/.claude/statusline.conf`, and the `statusLine` entry of your
settings file.

**Reproduction**

If you can, the JSON sent to the script (remove personal paths and session ids):

```sh
echo '<json>' | ~/.claude/scripts/statusline-command.sh
```
