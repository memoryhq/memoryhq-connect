# Memory HQ for Claude Code and Codex

[Memory HQ](https://memoryhq.io) keeps your notes across your AI apps. One command sets it up. On a Mac or Linux:

```bash
curl -fsSL https://memoryhq.io/install.sh | sh
```

On Windows 10 or 11, in PowerShell:

```powershell
irm https://memoryhq.io/install.ps1 | iex
```

It asks where you want Memory HQ and for a key, which you make under Computers on [app.memoryhq.io](https://app.memoryhq.io). You need an account. Run it again to update the plugin.

In Codex there is one more step: start it, type `/hooks` and trust the two hooks. Codex runs them only after that.

To choose without being asked, add `--claude`, `--codex` or `--both`, on Windows `-Claude`, `-Codex` or `-Both`:

```bash
curl -fsSL https://memoryhq.io/install.sh | sh -s -- --both
```

```powershell
& ([scriptblock]::Create((irm https://memoryhq.io/install.ps1))) -Both
```

## What it does

- At the start of a session, and after a clear or a compact, it asks Memory HQ for your notes. It loads your notes for this project, and those without a project.
- After each turn, in the background, it first asks Memory HQ if it should save, and sends only the ID of the session. After a yes it sends the message of the hook, with the closing answer and the project folder. After anything else it sends nothing. Each session makes one memory.
- It connects your AI to Memory HQ over MCP, so you can ask it to search your notes, save one or delete one.

All of it uses the same key, so it counts as one computer. What we keep is in our [privacy policy](https://memoryhq.io/privacy).

## Automatic saving

Automatic saving is on for new accounts. Accounts from before keep their setting. To switch it off, turn off "Save automatically in coding tools" under [Connected apps](https://app.memoryhq.io/account/apps). While it is off, the plugin sends only the ID of the session, to ask.

There is a limit for each week, which depends on your plan. You find it on the [price page](https://memoryhq.io/pricing).

## By hand

Make a key under Computers on [app.memoryhq.io](https://app.memoryhq.io). One key can serve both apps on a computer. On Windows, let the command above put it in its file. On a Mac or Linux this puts it in a
file that only you can read. Paste the key, press Enter, then Ctrl-D:

```bash
mkdir -p ~/.config/memoryhq && (umask 077 && cat > ~/.config/memoryhq/key) && chmod 600 ~/.config/memoryhq/key
```

Claude Code:

```bash
claude plugin marketplace add memoryhq/memoryhq-connect
claude plugin install memoryhq-connect@memoryhq-connect
```

Claude Code can also keep the key itself, instead of the file: type `/plugin configure memoryhq-connect@memoryhq-connect`. If there is a key in the file too, the file counts.

Codex:

```bash
codex plugin marketplace add memoryhq/memoryhq-connect
codex plugin add memoryhq-connect@memoryhq-connect
```

Then start Codex, type `/hooks` and trust the two hooks.

## Good to know

If you connected Memory HQ to Claude Code or Codex by hand before, that connection stays in use for searching and saving, and it counts as a computer of its own. To use only the key, remove it with `claude mcp remove memoryhq` or `codex mcp remove memoryhq`, and disconnect it under Connected apps.

The plugin needs nothing else: Macs and Linux have `sh` and `curl`, and Windows has PowerShell. On Windows the command that sets it up needs `claude` or `codex` in the terminal, and does not find the ones inside the desktop apps.
Without a key or without the network your session goes on, without your notes.

Questions: support@memoryhq.io

Copyright (c) 2026 Danish Ali. All rights reserved. You may use the plugin for free, but not change, sell or publish it: see [LICENSE](LICENSE).
