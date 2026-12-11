# Install with a coding agent

These are instructions for a coding agent (OpenCode, Claude Code, Codex …) installing this Emacs
configuration on the user's Mac. People can follow them by hand too.

The user started you with a prompt like:

> Install the Emacs agentic coding setup from https://github.com/sudoish/emacs.d on this Mac.
> Follow https://raw.githubusercontent.com/sudoish/emacs.d/main/INSTALL.md step by step.

## Ground rules

- Before changing the system, say what you'll do and wait for a yes. That means installing
  software, moving an existing Emacs configuration, or writing outside `~/.config/emacs`.
  Ask once for all of it where you can.
- Never delete anything. An existing Emacs configuration is moved aside, never removed.
- Don't ask for, read or print API keys, tokens or passwords. Signing in to an agent is
  something the user does.
- Some steps open a macOS dialog or need the user's password: the Xcode command line tools,
  Homebrew itself, signing in to an agent. Tell the user what to do and wait for them.
- If a step fails, stop, show the error, and suggest a fix. Don't work around a failed check.

## 1. Check the machine

```sh
uname -s          # must be Darwin: this configuration is macOS only
uname -m          # arm64 (Apple silicon) or x86_64 (Intel)
command -v brew   # Homebrew is needed for the rest
```

If Homebrew is missing, ask the user to install it from https://brew.sh. Its installer asks for
their password. Then continue.

Find out what's already there:

```sh
ls -d /Applications/Emacs.app ~/.emacs ~/.emacs.el ~/.emacs.d ~/.config/emacs 2>/dev/null
/Applications/Emacs.app/Contents/MacOS/Emacs --version 2>/dev/null | head -1
git -C ~/.config/emacs remote get-url origin 2>/dev/null
xcode-select -p
for c in git rg sqlite3 node opencode claude-agent-acp codex-acp; do printf '%s: ' "$c"; command -v "$c" || echo missing; done
ls ~/Library/Fonts /Library/Fonts 2>/dev/null | grep -i 'JetBrainsMono.*Nerd' | head -1
```

## 2. Ask the user

Ask these in one message, with the defaults, so a plain "go ahead" works:

1. **Which agents** should start threads? OpenCode is the default. Claude Code and Codex
   are also supported. Any or all.
2. **Which one is the default** for new threads? (default: the first one they picked)
3. **Font size:** 15pt by default. Smaller screens often want 13 or 14.
4. **Existing Emacs config:** if step 1 found `~/.emacs`, `~/.emacs.el`, `~/.emacs.d`, or a
   `~/.config/emacs` that isn't this repo, say it will be moved to `<path>.bak-<date>`.
5. Then list what you'll install, from the table below, and ask to go ahead.

## 3. Install what's missing

Install only what step 1 found missing:

| What | Command |
| --- | --- |
| Emacs 31 (macOS app) | `brew install --cask emacs-app`, or `brew upgrade --cask emacs-app` if it's older than 31 |
| Xcode command line tools | `xcode-select --install` (opens a dialog: the user clicks Install and waits) |
| git, ripgrep, sqlite | `brew install git ripgrep sqlite` |
| JetBrainsMono Nerd Font | `brew install --cask font-jetbrains-mono-nerd-font` |
| OpenCode | `brew install anomalyco/tap/opencode-v2`, or `curl -fsSL https://opencode.ai/v2/install \| bash` |
| Node.js (for Claude Code and Codex) | `brew install node` |
| Claude Code | `npm install -g @agentclientprotocol/claude-agent-acp` |
| Codex | `npm install -g @agentclientprotocol/codex-acp` |

The configuration expects the app at `/Applications/Emacs.app`. If the user has another macOS
Emacs build (emacs-plus or emacs-mac), ask before adding `emacs-app` next to it.

## 4. Get the configuration

Move an existing configuration aside, with the user's yes from step 2:

```sh
stamp=$(date +%Y%m%d-%H%M%S)
for p in ~/.emacs ~/.emacs.el ~/.emacs.d; do [ -e "$p" ] && mv "$p" "$p.bak-$stamp"; done
```

For `~/.config/emacs`: if it's already a clone of this repo, update it with
`git -C ~/.config/emacs pull --ff-only`. Otherwise move it aside the same way, then clone:

```sh
git clone https://github.com/sudoish/emacs.d.git ~/.config/emacs
```

## 5. Build

```sh
~/.config/emacs/install.sh
```

It checks Emacs and the location, builds the two native modules and the tree-sitter grammars,
and creates `~/.config/emacs/local.el`. Every line should start with ✓. A `!` names something
optional that's missing; fix it if the user wanted it. An ✗ stops the script: fix the cause and
run it again. It's safe to run again.

## 6. Configure

Edit `~/.config/emacs/local.el` (`local.example.el` documents every setting). From the answers in
step 2, set only what differs from the defaults:

```elisp
(setq my/default-agent 'claude-code)   ; 'opencode (default), 'claude-code or 'codex
(setq my/font-height 140)              ; tenths of a point: 140 is 14pt (default 150)
```

## 7. First start

The first start downloads about 36 Emacs packages. Run it in the background, without a window,
and check that it comes up clean. Allow up to five minutes on a slow connection:

```sh
app=/Applications/Emacs.app/Contents/MacOS
"$app/Emacs" --fg-daemon=emacs-setup >/tmp/emacs-setup.log 2>&1 &
for i in $(seq 1 75); do sleep 4; "$app/bin/emacsclient" -s emacs-setup -e t >/dev/null 2>&1 && break; done
"$app/bin/emacsclient" -s emacs-setup -e '(list :packages (length package-alist)
  :warnings (and (get-buffer "*Warnings*") (with-current-buffer "*Warnings*" (buffer-string))))'
grep -E '^Error|Error running' /tmp/emacs-setup.log
"$app/bin/emacsclient" -s emacs-setup -e '(kill-emacs)'
```

Expect about 36 packages, no warnings and no errors. The log has compile warnings from
third-party packages; those are normal.

## 8. Hand over

Tell the user:

- **Open Emacs** from Applications (or `open -a Emacs`).
- **Sign in to their agents** if they haven't: run `opencode`, then `/connect` to pick a
  provider. Claude Code and Codex use their own sign-in (`claude`, `codex`).
- **First keys:**
  - `SPC a n`: new agent thread. `SPC a a`: pick any thread. `C-n`: threads sidebar.
  - `Cmd-P`: the command palette. `SPC` then wait: every key binding.
  - When an agent asks for permission, a card appears above the input: `y` allow, `n` reject.
- **Their settings** are in `~/.config/emacs/local.el`. **Updating** later:
  `cd ~/.config/emacs && git pull && ./install.sh`
- What you installed, and where any old configuration was moved.
