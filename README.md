<div align="center">

# Emacs for agent work

**Run your coding agents inside Emacs, with Neovim's keys.**<br>
Agent threads in tabs, a floating command palette, and permission requests you can't miss.

[OpenCode](https://opencode.ai) · Claude Code · Codex  ·  macOS  ·  Emacs 31

<a href="docs/demo.mp4"><img src="docs/demo.gif" alt="A short demo: three agent threads (two OpenCode, one Claude Code) working at once in their own tabs, answering their permission requests from the thread that needs you, opening Claude's review from the thread picker, and reviewing every change in Magit" width="100%"></a>

<sub>[Watch the demo in full quality](docs/demo.mp4)</sub>

</div>

## Install in one prompt

Paste this into OpenCode, Claude Code, Codex or any coding agent on your Mac:

```text
Install the Emacs agentic coding setup from https://github.com/sudoish/emacs.d on this Mac.
Follow https://raw.githubusercontent.com/sudoish/emacs.d/main/INSTALL.md step by step.
```

It checks your Mac, asks a few questions (which agents, the default one, the font size), and
waits for your yes before installing anything. More under [Install](#install-with-your-coding-agent).

## What you get

- **Agent threads, one per tab.** Agent sessions are ordinary Emacs buffers
  ([agent-shell](https://github.com/xenodium/agent-shell) over ACP). `SPC a n` starts one
  (`SPC o o`, `o c`, `o x` for OpenCode, Claude or Codex), `SPC a a` picks any thread, open or
  earlier, and `C-n` shows them all in a sidebar. The input stays docked at the bottom while
  the conversation scrolls. `SPC a R` asks the agent to review a branch, with the prompt in
  `prompts/review-branch.md`.
- **Permission requests you can't miss.** When an agent wants to run a command or edit a file,
  a card floats right above the input, wherever the conversation is scrolled. Answer from the
  input with `y` (allow), `!` (always allow), `n` (reject) or `v` (view the diff).
- **A palette for everything.** Every prompt (`Cmd-P`, `M-x`, `:`, files, buffers, grep) opens
  in a floating palette near the top of the screen, with rounded corners and a shadow. Key
  menus (which-key, Magit) open in the same place.
- **Neovim keys.** Evil, with `SPC` as leader. Press `SPC` and wait to see every binding.
- **Quiet notifications.** Messages and eldoc hints show as small toasts in the bottom-right
  corner instead of flashing in the echo area.
- **Crew.** If you run an [OpenCode](https://opencode.ai) crew (bots that start threads on
  their own), the sidebar lists the bots and their threads. Without one it simply doesn't show.
- **Also:** Harpoon, an oil-like file browser, Magit, tree-sitter, an embedded browser
  (`SPC b`), a terminal (`SPC ;`) and a welcome screen (`SPC w`).

`init.el` is one file, split into sections with a comment at the top of each explaining what it
does and why. Read it like a manual.

## Requirements

- macOS. The palette, toasts and native modules use the macOS (NS) build of Emacs.
- Emacs 31: `brew install --cask emacs-app`
- Xcode command line tools, to build the two native modules: `xcode-select --install`
- [JetBrainsMono Nerd Font](https://www.nerdfonts.com/): `brew install --cask font-jetbrains-mono-nerd-font`
  (or set another font in `local.el`)
- `git`, to build the tree-sitter grammars: `brew install git`
- An agent: [OpenCode](https://opencode.ai) is the default. Claude and Codex need an ACP adapter:
  `npm install -g @agentclientprotocol/claude-agent-acp @agentclientprotocol/codex-acp`
- Optional: `rg` for grep and `sqlite3` for the crew sidebar: `brew install ripgrep sqlite`

## Install with your coding agent

Paste this into OpenCode, Claude Code, Codex or any coding agent on your Mac:

```text
Install the Emacs agentic coding setup from https://github.com/sudoish/emacs.d on this Mac.
Follow https://raw.githubusercontent.com/sudoish/emacs.d/main/INSTALL.md step by step.
```

The agent checks your machine and asks you a few questions: which agents, which one is the
default, and the font size. It tells you what it will install and waits for your yes. Then it
installs what's missing, moves any existing Emacs configuration aside (it never deletes it),
builds everything and checks the first start. [INSTALL.md](INSTALL.md) has the steps it
follows, which work by hand too.

## Install by hand

If you have everything under [Requirements](#requirements):

```sh
git clone https://github.com/sudoish/emacs.d.git ~/.config/emacs
~/.config/emacs/install.sh
```

The script checks Emacs and the location, builds the native modules and the tree-sitter
grammars, and creates your `local.el`. Start Emacs afterwards. The first start downloads the
packages, which takes about a minute.

Emacs reads `~/.emacs.d` or `~/.emacs` before `~/.config/emacs`. If you have either, move it
away first; the script stops if it finds one.

## Your settings

`local.el` holds settings for one machine and isn't in the repo. `install.sh` starts it from
`local.example.el`. It loads before the rest of the config, so a `setq` there wins over the
defaults: the default agent, fonts, the review prompt, the project the threads sidebar falls back to, and so on.

## Update

```sh
cd ~/.config/emacs && git pull && ./install.sh
```

Then restart Emacs. Running `install.sh` again rebuilds the native modules, builds any new
grammars, and leaves your `local.el` alone.

## What's where

| Path | What |
| --- | --- |
| `early-init.el` | Settings that must apply before the first frame: no toolbar, frame size |
| `init.el` | Everything else |
| `local.example.el` | Template for `local.el` |
| `docs/` | The demo video and GIF |
| `prompts/` | Prompts sent to agents (`SPC a R` reviews a branch) |
| `INSTALL.md` | Step-by-step install, written for a coding agent to follow |
| `install.sh` | Checks, builds the native modules and grammars, starts `local.el` |
| `site/frame-style/` | Small native module: rounded corners and shadows for the palette and the chat input |
| `site/appine/` | [Appine](https://github.com/chaoswork/appine), the embedded browser, vendored at v0.1.0 |
| `bin/emacs-watchdog` | Watches Emacs from outside and interrupts it if it freezes |

Packages (`elpa/`), compiled code (`eln-cache/`), grammars (`tree-sitter/`) and state (`var/`,
thread history) are created on each machine and are not in the repo.

## License

GPL-3.0, like Emacs. See [LICENSE](LICENSE). Appine keeps its own license in `site/appine/`.
