# Memory HQ for Claude Code and Codex

[Memory HQ](https://memoryhq.io) keeps your notes across your AI apps. This plugin has two hooks and nothing else:

- At the start of a session, and after a clear or a compact, it asks Memory HQ for your notes. It loads your notes for this project, and those without a project.
- After each turn it sends the closing answer to Memory HQ in the background. We keep it only if you switched on "Save automatically in coding tools" under Connected apps. Each session makes one memory. The plugin sends each closing answer even while this is off. We then throw it away.

You need a Memory HQ account. What we keep is in our [privacy policy](https://memoryhq.io/privacy).

## Add your key

Make a key under Computers on [app.memoryhq.io](https://app.memoryhq.io). One key can serve both apps on a computer. This puts it in a
file that only you can read. Paste the key, press Enter, then Ctrl-D:

```bash
mkdir -p ~/.config/memoryhq && (umask 077 && cat > ~/.config/memoryhq/key) && chmod 600 ~/.config/memoryhq/key
```

## Claude Code

```bash
claude plugin marketplace add memoryhq/memoryhq-connect
claude plugin install memoryhq-connect@memoryhq-connect
```

Claude Code can also keep the key itself, instead of the file: type `/plugin configure memoryhq-connect@memoryhq-connect`.

## Codex

```bash
codex plugin marketplace add memoryhq/memoryhq-connect
codex plugin add memoryhq-connect@memoryhq-connect
```

Then start Codex, type `/hooks` and trust the two hooks. Codex runs them only after that.

## Good to know

The hooks need `sh` and `curl`, which Macs and Linux have. On Windows they need Git for Windows, and in Codex on Windows they do nothing.
Without a key or without the network they do nothing, and the session goes on.

Questions: support@memoryhq.io

Copyright (c) 2026 Danish Ali. All rights reserved. You may use the plugin for free, but not change, sell or publish it: see [LICENSE](LICENSE).
