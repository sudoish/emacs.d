# Emacs for agent work

An Emacs configuration for working with coding agents ([OpenCode](https://opencode.ai), Claude,
Codex) on macOS, with Neovim's keys. Agent sessions are ordinary Emacs buffers
([agent-shell](https://github.com/xenodium/agent-shell) over ACP), one tab each, with a sidebar
of threads and a chat input docked at the bottom.

- **Neovim keys:** evil, with `SPC` as leader. Press `SPC` and wait to see every binding.
- **Agent threads:** `SPC a a` picks any thread, open or earlier. `SPC a n` starts a new one
  (`SPC o o`, `o c`, `o x` with OpenCode, Claude or Codex), and `C-n` toggles the threads
  sidebar. The input is docked under the conversation and stays at the bottom while it
  scrolls. `SPC a R` asks the agent to review a branch, with the prompt in
  `prompts/review-branch.md`.
- **Permission card:** when an agent asks to run a command or edit a file, the request floats
  just above the input, wherever the conversation is scrolled. Answer from the input with `y`
  (allow), `!` (always allow), `n` (reject) or `v` (view the diff).
- **Crew:** if you run an [OpenCode](https://opencode.ai) crew (bots that start threads on
  their own), the sidebar lists the bots and their threads. Without one it simply doesn't show.
- **Command palette:** every prompt (`Cmd-P`, `M-x`, `:`, files, buffers, grep) opens in a
  floating palette near the top of the screen, with rounded corners and a shadow. Key menus
  (which-key, magit) open in the same place.
- **Toasts:** messages and eldoc hints show as small toasts in the bottom-right corner,
  instead of flashing in the echo area.
- **Also:** harpoon, an oil-like file browser, magit, tree-sitter, an embedded browser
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
