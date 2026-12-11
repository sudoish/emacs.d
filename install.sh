#!/bin/sh
# Sets this Emacs configuration up on a Mac: checks Emacs, builds the two native
# modules, and starts a local.el.  Run it from the clone, which must live at
# ~/.config/emacs.  Packages and tree-sitter grammars install themselves the
# first time Emacs starts.
set -eu

here="$(cd "$(dirname "$0")" && pwd)"
ok() { printf '  \033[32m✓\033[0m %s\n' "$1"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$1"; }
fail() { printf '  \033[31m✗\033[0m %s\n' "$1"; exit 1; }

echo "Emacs configuration: $here"

[ "$(uname -s)" = Darwin ] || fail "macOS only: the palette, toasts and modules use the macOS (NS) build of Emacs."

# Emacs reads ~/.emacs.d or ~/.emacs before ~/.config/emacs, so either would hide this one.
[ "$here" = "$HOME/.config/emacs" ] || fail "Clone into ~/.config/emacs (this clone is at $here)."
for old in "$HOME/.emacs" "$HOME/.emacs.el" "$HOME/.emacs.d"; do
  [ -e "$old" ] && fail "$old exists and Emacs would load it instead.  Move it away (e.g. mv $old $old.bak)."
done
ok "location"

app=/Applications/Emacs.app
[ -x "$app/Contents/MacOS/Emacs" ] || fail "No $app.  Install Emacs 31: brew install --cask emacs-app"
version="$("$app/Contents/MacOS/Emacs" --version | head -1 | sed 's/[^0-9.]//g')"
case "$version" in
  3[1-9]*|[4-9]*) ok "Emacs $version" ;;
  *) fail "Emacs $version is too old; this needs 31 or newer: brew upgrade --cask emacs-app" ;;
esac

xcode-select -p >/dev/null 2>&1 || fail "No compiler.  Install the Xcode command line tools: xcode-select --install"
command -v git >/dev/null 2>&1 || fail "No git: brew install git"

include="$app/Contents/Resources/include"
make -s -C "$here/site/frame-style" EMACS_INCLUDE_DIR="$include" && ok "built site/frame-style (rounded palette and fields)"
make -s -C "$here/site/appine" EMACS_INCLUDE_DIR="$include" && ok "built site/appine (embedded browser)"

# The tree-sitter grammars listed in init.el (they colour code, and the code
# blocks in agent replies).  Already built ones are skipped.
echo "  … building tree-sitter grammars (the first time takes a minute or two)"
"$app/Contents/MacOS/Emacs" --batch --eval '
(with-temp-buffer
  (insert-file-contents (locate-user-emacs-file "init.el"))
  (re-search-forward "^(setq treesit-language-source-alist")
  (goto-char (match-beginning 0))
  (eval (read (current-buffer)) t)
  (let ((failed nil))
    (dolist (entry treesit-language-source-alist)
      (unless (treesit-language-available-p (car entry))
        (condition-case nil
            (let ((inhibit-message t)) (treesit-install-language-grammar (car entry)))
          (error (push (car entry) failed)))))
    (when failed (message "  could not build: %s" (mapconcat (function symbol-name) failed " ")))))' \
  2>&1 | grep -v -E '^(Cloning|Compiling|Copying|Library|Installing|Building|\s*$)' || true
ok "tree-sitter grammars"

if [ ! -e "$here/local.el" ]; then
  cp "$here/local.example.el" "$here/local.el"
  ok "created local.el from local.example.el: edit it for this machine"
else
  ok "local.el already there"
fi

# Optional tools: things work without them, with less.
for tool in rg sqlite3; do
  command -v "$tool" >/dev/null 2>&1 && ok "$tool" || warn "$tool not found (brew install $tool)"
done
command -v opencode >/dev/null 2>&1 || [ -x "$HOME/.opencode/bin/opencode" ] \
  && ok "opencode" || warn "opencode not found: the agent threads need it (https://opencode.ai)"
if ls "$HOME/Library/Fonts" /Library/Fonts 2>/dev/null | grep -qi 'JetBrainsMono.*Nerd'; then
  ok "JetBrainsMono Nerd Font"
else
  warn "JetBrainsMono Nerd Font not found (brew install --cask font-jetbrains-mono-nerd-font), or set my/font in local.el"
fi

echo
echo "Done.  Start Emacs: the first start downloads the packages, which takes about a minute."
