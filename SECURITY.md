# Security policy

## Supported versions

Only the [latest release](https://github.com/finalspy/super-statusline/releases/latest)
receives fixes.

## Reporting a vulnerability

Please do not open a public issue. Use the
[private report form](https://github.com/finalspy/super-statusline/security/advisories/new)
and include the version, your operating system, and the input or steps that
reproduce the problem.

This is a spare-time project: expect a first answer within two weeks.

## Scope

The status line runs on your machine at every refresh and displays data it does
not control (directory names, branch names, model names). Reports about these are
especially welcome:

- terminal escape sequences reaching the output through displayed data;
- code execution through the config file, the session JSON or a repository;
- problems in the install instructions.
