;;; init.el --- Emacs for agent work, with the Neovim keys -*- lexical-binding: t; -*-

;; The keys follow a Neovim setup built on NvChad (Telescope, Harpoon, oil,
;; fugitive, treesitter text objects), so the same fingers work in both.
;; Leader is SPC.  `SPC' then wait shows every binding (which-key).
;;
;; Sections: packages, PATH, options, look, evil, pickers, harpoon, files,
;; git, code, terminal, agents, leader keys.

;;; Packages ------------------------------------------------------------------

(require 'package)
(add-to-list 'package-archives '("melpa" . "https://melpa.org/packages/") t)
(require 'use-package)
(setq use-package-always-ensure t)

(setq custom-file (locate-user-emacs-file "custom.el"))
(load custom-file 'noerror 'nomessage)

;; Settings for this machine only, kept out of the repo: local.el.  Copy
;; local.example.el to start one.  It loads before everything below, so its
;; `setq's win over the defaults here.
(load (locate-user-emacs-file "local.el") 'noerror 'nomessage)

(defconst my/var-dir (locate-user-emacs-file "var/")
  "Where state files go, so they stay out of the config and out of projects.")
(make-directory my/var-dir t)

;; `emacsclient FILE' from a terminal (or an agent) opens it in this Emacs.
(require 'server)
(unless (or noninteractive (server-running-p))
  (server-start))

;; A watchdog outside Emacs (bin/emacs-watchdog).  If Emacs stops answering for
;; about 20 seconds it saves a stack sample under var/hangs/, and after about
;; 35 it sends SIGUSR2, which interrupts the running Lisp and opens the
;; debugger instead of leaving a frozen window to force-quit.  By hand, from a
;; terminal: pkill -USR2 Emacs
(setq debug-on-event 'sigusr2)
;; The signal also switches `debug-on-quit' on, and it stayed on: after one
;; freeze, every Escape or C-g opened the debugger.  Once the debugger has
;; gone, it goes back off.
(run-with-idle-timer 2 t (lambda ()
                           (when (and debug-on-quit (not (get-buffer-window "*Backtrace*" t)))
                             (setq debug-on-quit nil))))
(defvar my/watchdog nil)
(let ((script (locate-user-emacs-file "bin/emacs-watchdog")))
  (when (and (not noninteractive) (bound-and-true-p server-process)
             (file-executable-p script) (not (process-live-p my/watchdog)))
    (setq my/watchdog (start-process "emacs-watchdog" nil script
                                     (number-to-string (emacs-pid))))
    (set-process-query-on-exit-flag my/watchdog nil)))

;;; PATH ----------------------------------------------------------------------

;; Emacs.app started from the Dock doesn't get the shell's PATH.  These are the
;; directories the agents and tools live in.  The Mason directory reuses the
;; language servers Neovim already installed.
(dolist (dir '("/usr/local/bin" "/opt/homebrew/sbin" "/opt/homebrew/bin" "~/.local/bin"
               "~/.opencode/bin" "~/.local/share/nvim/mason/bin"))
  (let ((dir (expand-file-name dir)))
    (when (file-directory-p dir)
      (add-to-list 'exec-path dir)
      (unless (member dir (split-string (or (getenv "PATH") "") ":"))
        (setenv "PATH" (concat dir ":" (getenv "PATH")))))))

;;; Options ---------------------------------------------------------------------

(setq-default indent-tabs-mode nil
              tab-width 4
              fill-column 110)
(setq scroll-margin 10
      scroll-conservatively 101
      display-line-numbers-type 'relative
      ring-bell-function #'ignore
      use-short-answers t
      confirm-kill-emacs #'y-or-n-p       ; quitting Emacs stops running agents
      create-lockfiles nil
      make-backup-files nil
      auto-save-list-file-prefix (expand-file-name "auto-save-list/" my/var-dir)
      auto-save-file-name-transforms `((".*" ,(expand-file-name "auto-save/" my/var-dir) t))
      recentf-save-file (expand-file-name "recentf" my/var-dir)
      recentf-max-saved-items 300
      savehist-file (expand-file-name "history" my/var-dir)
      save-place-file (expand-file-name "places" my/var-dir)
      project-list-file (expand-file-name "projects" my/var-dir)
      global-auto-revert-non-file-buffers t
      mac-command-modifier 'super
      mac-option-modifier 'meta)
(make-directory (expand-file-name "auto-save/" my/var-dir) t)

(dolist (hook '(prog-mode-hook text-mode-hook conf-mode-hook))
  (add-hook hook #'display-line-numbers-mode))
(global-hl-line-mode 1)
(global-visual-line-mode 1)            ; wrap = true
(global-auto-revert-mode 1)            ; agents edit files under you (autoread)
(recentf-mode 1)
(savehist-mode 1)
(save-place-mode 1)                    ; reopen files where you left them
(electric-pair-mode 1)
(pixel-scroll-precision-mode 1)
(setq tab-bar-new-tab-choice #'my/welcome-get-buffer) ; see "Welcome screen"
;; The tab bar itself is set up under "Tabs".

;; macOS shortcuts that should work everywhere.
(global-set-key (kbd "s-v") #'yank)
(global-set-key (kbd "s-c") #'kill-ring-save)
(global-set-key (kbd "s-s") #'save-buffer)
(global-set-key (kbd "s-=") #'text-scale-increase)
(global-set-key (kbd "s--") #'text-scale-decrease)
(global-set-key (kbd "s-0") #'text-scale-adjust)
(global-set-key (kbd "s-p") #'execute-extended-command) ; the command palette, not Print

;;; Look ----------------------------------------------------------------------

;; Same font as Ghostty.  Prose can switch to a proportional font with SPC t v.
;; Set these in local.el to use others.
(defvar my/font "JetBrainsMono Nerd Font" "The code font.")
(defvar my/font-height 195 "Size of the code font, in tenths of a point.")
(defvar my/prose-font "Avenir Next" "The proportional font for prose.")
(set-face-attribute 'default nil :family my/font :height my/font-height)
(set-face-attribute 'fixed-pitch nil :family my/font :height 1.0)
(set-face-attribute 'variable-pitch nil :family my/prose-font :height 1.1)

;; The theme Emacs starts with.  SPC t h tries others for the session; to keep
;; one, put its name here.  (doom-gruvbox is the dark variant of this one, and
;; doom-one is what NvChad's "doomchad" copies.)
(defvar my/theme 'doom-gruvbox-light)
(use-package doom-themes
  :config
  (load-theme my/theme t))

(use-package nerd-icons
  :custom (nerd-icons-font-family "JetBrainsMono Nerd Font"))

(use-package doom-modeline
  :custom
  (doom-modeline-height 28)
  (doom-modeline-buffer-file-name-style 'relative-from-project)
  :config (doom-modeline-mode 1))

(use-package which-key
  :ensure nil
  :custom (which-key-idle-delay 0.4)
  :config (which-key-mode 1))

;;; Evil ----------------------------------------------------------------------

(use-package evil
  :init
  (setq evil-want-keybinding nil       ; evil-collection provides these
        evil-want-C-u-scroll t
        evil-want-Y-yank-to-eol t
        evil-undo-system 'undo-redo
        evil-search-module 'evil-search
        evil-ex-search-case 'smart     ; ignorecase + smartcase
        evil-vsplit-window-right t     ; splitright
        evil-split-window-below t      ; splitbelow
        evil-symbol-word-search t)
  :config
  (evil-mode 1)
  (defun my/escape ()
    "Back to normal state and clear the search highlight."
    (interactive)
    (evil-ex-nohighlight)
    (evil-force-normal-state))
  (define-key evil-normal-state-map (kbd "<escape>") #'my/escape)
  ;; map("n", ";", ":")
  (define-key evil-normal-state-map (kbd ";") #'evil-ex)
  (define-key evil-motion-state-map (kbd ";") #'evil-ex)
  (setq evil-lookup-func (lambda () (call-interactively #'eldoc-doc-buffer))))

(use-package evil-collection           ; vim keys in magit, dired, help, etc.
  :after evil
  :config (evil-collection-init))

(use-package evil-escape               ; map("i", "jk", "<ESC>")
  :after evil
  :init
  (setq evil-escape-key-sequence "jk"
        evil-escape-delay 0.3
        evil-escape-excluded-states '(normal visual motion emacs))
  :config (evil-escape-mode 1))

(use-package evil-surround
  :after evil
  :config (global-evil-surround-mode 1))

(use-package evil-commentary           ; gc / gcc
  :after evil
  :config (evil-commentary-mode 1))

(use-package undo-fu-session           ; undofile
  :custom (undo-fu-session-directory (expand-file-name "undo/" my/var-dir))
  :config (undo-fu-session-global-mode 1))

;;; Pickers and completion (Telescope, blink.cmp) -------------------------------

(use-package vertico
  :custom (vertico-count 12) (vertico-cycle t)    ; 12 rows fit the palette
  :config
  (vertico-mode 1)
  (define-key vertico-map (kbd "C-j") #'vertico-next)
  (define-key vertico-map (kbd "C-k") #'vertico-previous))

(use-package orderless
  :custom
  (completion-styles '(orderless basic))
  (completion-category-overrides '((file (styles basic partial-completion)))))

(use-package marginalia
  :config (marginalia-mode 1))

(use-package consult
  :custom
  (xref-show-xrefs-function #'consult-xref)
  (xref-show-definitions-function #'consult-xref))

(use-package corfu
  :custom
  (corfu-auto t)
  (corfu-auto-delay 0.15)
  (corfu-cycle t)
  :config (global-corfu-mode 1))

(defun my/find-files ()
  "Find a file in the project, or in the current directory outside one."
  (interactive)
  (if (project-current)
      (project-find-file)
    (call-interactively #'find-file)))

;;; Harpoon ---------------------------------------------------------------------

;; A list of pinned files per project, kept in var/harpoon.eld.

(defvar my/harpoon-file (expand-file-name "harpoon.eld" my/var-dir))
(defvar my/harpoon-alist nil "Alist of (project root . pinned files).")
(defvar my/harpoon-loaded nil)

(defun my/harpoon--root ()
  (expand-file-name (if-let* ((project (project-current)))
                        (project-root project)
                      default-directory)))

(defun my/harpoon--load ()
  (unless my/harpoon-loaded
    (setq my/harpoon-loaded t)
    (when (file-exists-p my/harpoon-file)
      (setq my/harpoon-alist
            (with-temp-buffer
              (insert-file-contents my/harpoon-file)
              (read (current-buffer)))))))

(defun my/harpoon-files ()
  (my/harpoon--load)
  (alist-get (my/harpoon--root) my/harpoon-alist nil nil #'equal))

(defun my/harpoon--set (files)
  (my/harpoon--load)
  (setf (alist-get (my/harpoon--root) my/harpoon-alist nil 'remove #'equal) files)
  (with-temp-file my/harpoon-file
    (prin1 my/harpoon-alist (current-buffer))))

(defun my/harpoon-add ()
  "Pin the current file."
  (interactive)
  (let ((file (or buffer-file-name (user-error "This buffer has no file")))
        (files (my/harpoon-files)))
    (unless (member file files)
      (my/harpoon--set (append files (list file))))
    (message "Harpoon %d: %s"
             (1+ (seq-position (my/harpoon-files) file))
             (file-relative-name file (my/harpoon--root)))))

(defun my/harpoon-remove ()
  "Unpin the current file."
  (interactive)
  (my/harpoon--set (remove buffer-file-name (my/harpoon-files)))
  (message "Unpinned"))

(defun my/harpoon-clear ()
  "Unpin every file of this project."
  (interactive)
  (my/harpoon--set nil)
  (message "Harpoon list cleared"))

(defun my/harpoon-go (n)
  "Open pinned file number N."
  (interactive "p")
  (if-let* ((file (nth (1- n) (my/harpoon-files))))
      (find-file file)
    (message "Harpoon %d is empty" n)))

(defun my/harpoon--step (delta)
  (let* ((files (or (my/harpoon-files) (user-error "No pinned files in this project")))
         (index (or (seq-position files buffer-file-name) (if (> delta 0) -1 0))))
    (find-file (nth (mod (+ index delta) (length files)) files))))

(defun my/harpoon-next () "Open the next pinned file." (interactive) (my/harpoon--step 1))
(defun my/harpoon-prev () "Open the previous pinned file." (interactive) (my/harpoon--step -1))

(defun my/harpoon-menu ()
  "Pick a pinned file."
  (interactive)
  (let* ((root (my/harpoon--root))
         (files (or (my/harpoon-files) (user-error "No pinned files in this project")))
         (names (seq-map-indexed
                 (lambda (file i) (format "%d  %s" (1+ i) (file-relative-name file root)))
                 files))
         (table (lambda (string pred action)
                  (if (eq action 'metadata)
                      '(metadata (display-sort-function . identity))
                    (complete-with-action action names string pred))))
         (choice (completing-read "Harpoon: " table nil t)))
    (find-file (nth (seq-position names choice) files))))

(defun my/leader-s ()
  "SPC s pins the file; SPC s f and SPC s g search.
Neovim tells them apart with timeoutlen=300, so this waits the same 300ms."
  (interactive)
  (let ((event (read-event nil nil 0.3)))
    (pcase event
      (?f (my/find-files))
      (?g (call-interactively #'consult-ripgrep))
      ('nil (my/harpoon-add))
      (_ (push event unread-command-events)
         (my/harpoon-add)))))

;;; Files (oil.nvim) ------------------------------------------------------------

;; `-' opens the directory of the current file, `_' the project root.  Inside,
;; `-' goes up, RET opens, and `i' makes the listing editable like oil (wdired).
(use-package dired
  :ensure nil
  :custom
  (dired-listing-switches "-alh")
  (dired-dwim-target t)
  (dired-kill-when-opening-new-dired-buffer t)
  (dired-use-ls-dired nil))

(defun my/dired-project-root ()
  "Open the project root directory."
  (interactive)
  (dired (my/harpoon--root)))

;;; Git (fugitive, lazygit, gitsigns) -------------------------------------------

(use-package magit
  :commands (magit-status magit-run-git magit-run-git-async)
  :custom (magit-display-buffer-function #'magit-display-buffer-same-window-except-diff-v1))

(use-package diff-hl
  :config
  (global-diff-hl-mode 1)
  (with-eval-after-load 'magit
    (add-hook 'magit-post-refresh-hook #'diff-hl-magit-post-refresh)))

(defun my/git-add-file () "git add %" (interactive)
       (magit-run-git "add" "--" (or buffer-file-name (user-error "This buffer has no file"))))
(defun my/git-add-all () "git add ." (interactive) (magit-run-git "add" "."))
(defun my/git-commit () "git commit --no-verify" (interactive) (magit-commit-create '("--no-verify")))
(defun my/git-push () "git push origin HEAD" (interactive) (magit-run-git-async "push" "origin" "HEAD"))
(defun my/git-fetch () "git fetch" (interactive) (magit-run-git-async "fetch"))
(defun my/git-verify () "Run pre-commit." (interactive)
       (let ((default-directory (my/harpoon--root))) (compile "pre-commit")))

;;; Code (treesitter, lspsaga, render-markdown) ---------------------------------

;; Tree-sitter modes where a grammar is installed.  The grammars below also
;; colour the code blocks in agent replies, which stay plain without them.
;; M-x my/install-grammars builds the missing ones (it needs a C compiler).
(setopt treesit-enabled-modes t)
(setq treesit-language-source-alist
      '((bash "https://github.com/tree-sitter/tree-sitter-bash")
        (css "https://github.com/tree-sitter/tree-sitter-css")
        (go "https://github.com/tree-sitter/tree-sitter-go")
        (html "https://github.com/tree-sitter/tree-sitter-html")
        (javascript "https://github.com/tree-sitter/tree-sitter-javascript")
        (json "https://github.com/tree-sitter/tree-sitter-json")
        (python "https://github.com/tree-sitter/tree-sitter-python")
        (rust "https://github.com/tree-sitter/tree-sitter-rust")
        (toml "https://github.com/tree-sitter-grammars/tree-sitter-toml")
        (tsx "https://github.com/tree-sitter/tree-sitter-typescript" nil "tsx/src")
        (typescript "https://github.com/tree-sitter/tree-sitter-typescript" nil "typescript/src")
        (yaml "https://github.com/tree-sitter-grammars/tree-sitter-yaml")))

;; Fence names in replies ("typescript", "ts", "bash", "json" ...) to the mode
;; that colours them.  agent-shell looks for "<name>-mode", which doesn't exist
;; for most of these.
(with-eval-after-load 'agent-shell-markdown
  (pcase-dolist (`(,name . ,mode)
                 '(("typescript" . "typescript-ts") ("ts" . "typescript-ts") ("tsx" . "tsx-ts")
                   ("javascript" . "js") ("jsx" . "js") ("mjs" . "js")
                   ("json" . "json-ts") ("jsonc" . "json-ts") ("json5" . "json-ts")
                   ("bash" . "bash-ts") ("shell" . "bash-ts") ("zsh" . "sh") ("console" . "sh")
                   ("yaml" . "yaml-ts") ("yml" . "yaml-ts") ("toml" . "toml-ts")
                   ("go" . "go-ts") ("golang" . "go-ts") ("rust" . "rust-ts") ("rs" . "rust-ts")
                   ("py" . "python") ("html" . "html-ts") ("xml" . "nxml")
                   ("elisp" . "emacs-lisp") ("el" . "emacs-lisp") ("patch" . "diff")))
    (when (fboundp (intern (concat mode "-mode")))
      (setf (alist-get name agent-shell-markdown-language-mapping nil nil #'equal) mode))))

(defun my/install-grammars ()
  "Build the tree-sitter grammars that aren't installed yet."
  (interactive)
  (dolist (entry treesit-language-source-alist)
    (unless (treesit-language-available-p (car entry))
      (message "Building the %s grammar..." (car entry))
      (treesit-install-language-grammar (car entry))))
  (message "Grammars are installed"))
(setq treesit-font-lock-level 4)

;; Eglot is the built-in LSP client.  It starts by itself for TypeScript and
;; JavaScript when the server is on PATH; M-x eglot starts it anywhere else.
(use-package eglot
  :ensure nil
  :custom (eglot-autoshutdown t)
  :init
  (defun my/eglot-maybe ()
    (when (executable-find "typescript-language-server")
      (eglot-ensure)))
  (dolist (hook '(typescript-ts-mode-hook tsx-ts-mode-hook js-ts-mode-hook
                  typescript-mode-hook js-mode-hook))
    (add-hook hook #'my/eglot-maybe)))

(use-package markdown-mode
  :custom
  (markdown-fontify-code-blocks-natively t)
  (markdown-header-scaling t)
  (markdown-hide-urls t))

;; af/if, ac/ic, aa/ia ... and ]f [f, as with nvim-treesitter-textobjects.
(use-package evil-textobj-tree-sitter
  :after evil
  :config
  ;; `evil-textobj-tree-sitter-get-textobj' is a macro and needs literal names.
  (defmacro my/textobj (key name)
    `(progn
       (define-key evil-outer-text-objects-map ,key
                   (evil-textobj-tree-sitter-get-textobj ,(concat name ".outer")))
       (define-key evil-inner-text-objects-map ,key
                   (evil-textobj-tree-sitter-get-textobj ,(concat name ".inner")))))
  (my/textobj "f" "function")
  (my/textobj "c" "class")
  (my/textobj "a" "parameter")
  (my/textobj "i" "conditional")
  (my/textobj "l" "loop")
  (my/textobj "C" "comment")
  (pcase-dolist (`(,key ,name ,previous ,end)
                 '(("]f" "function.outer" nil nil) ("[f" "function.outer" t nil)
                   ("]F" "function.outer" nil t)   ("[F" "function.outer" t t)
                   ("]c" "class.outer" nil nil)    ("[c" "class.outer" t nil)
                   ("]a" "parameter.inner" nil nil) ("[a" "parameter.inner" t nil)))
    (define-key evil-normal-state-map (kbd key)
                (lambda () (interactive)
                  (evil-textobj-tree-sitter-goto-textobj name previous end)))))

(defun my/comment-toggle ()
  "Toggle comments on the region or the current line."
  (interactive)
  (if (use-region-p)
      (comment-or-uncomment-region (region-beginning) (region-end))
    (comment-line 1)))

;;; Web (SPC b) -----------------------------------------------------------------

;; Two browsers inside Emacs, plus the system one:
;; - Appine (SPC b b) embeds the native macOS WebKit view, the engine Safari
;;   uses, in an Emacs window.  It runs JavaScript, so web apps work.
;; - EWW (SPC b t) shows a page as text.  Fast, follows the theme, good for docs.
;;   Vim-like keys (evil-collection): j/k scroll, RET follows a link, [ / ] go
;;   back and forward, & hands the page to the system browser, q closes.
;;
;; Appine is a third-party native module (github.com/chaoswork/appine), built
;; from source into site/appine at commit b68ecef (2026-05-25, v0.1.0) after
;; reading it.  Its self-update is switched off below, so the code that runs is
;; the code that was read: to update, replace site/appine and run make there.
;; While the page has focus it takes the keyboard like a Mac app: Cmd-t new tab,
;; Cmd-w close tab, Cmd-r reload, Cmd-f find, f shows link hints.  C-h / C-l move
;; back to the Emacs windows beside it.
(defvar my/appine-dir (locate-user-emacs-file "site/appine/"))

(when (file-exists-p (expand-file-name "appine.el" my/appine-dir))
  (add-to-list 'load-path my/appine-dir)
  (autoload 'appine "appine" "Open the embedded browser window." t)
  (autoload 'appine-open-url "appine" "Open a URL in the embedded browser." t)
  (autoload 'appine-open-file "appine" "Open a PDF or other file natively." t)
  (autoload 'appine-kill "appine" "Close the embedded browser completely." t)
  (with-eval-after-load 'appine
    ;; No version check against GitHub at load, and no `git pull' of new code.
    (advice-add 'appine--check-update :override #'ignore)
    (define-key appine-active-map (kbd "C-h") (my/window 'left))
    (define-key appine-active-map (kbd "C-l") (my/window 'right))
    (define-key appine-active-map (kbd "C-j") (my/window 'down))
    (define-key appine-active-map (kbd "C-k") (my/window 'up))
    (define-key appine-active-map (kbd "C-.") #'my/agent-toggle)))

(defun my/web-open-rich (url)
  "Open URL (or search for the words typed) in the embedded browser.
The browser has one tab of its own, \"Browser\"; its pages are its own tabs
inside it (Cmd-t)."
  (interactive (list (read-string "URL or search: " (thing-at-point 'url))))
  (require 'appine)
  (my/tab-show (get-buffer-create "*Appine Window*") "Browser")
  (with-current-buffer "*Appine Window*"
    (setq-local mode-line-format nil
                header-line-format nil
                cursor-type nil))
  (appine-open-url url)
  (when-let* ((buffer (get-buffer "*Appine Window*")))
    (with-current-buffer buffer
      (when (fboundp 'evil-emacs-state) (evil-emacs-state)))))

(use-package eww
  :ensure nil
  :commands (eww eww-browse-url)
  :custom
  (eww-search-prefix "https://duckduckgo.com/html/?q=")
  (shr-use-colors nil)                  ; pages follow the theme, not their own colours
  (shr-max-width 100))

;; H and L move between tabs, so EWW's back and forward go to [ and ].
(with-eval-after-load 'eww
  (with-eval-after-load 'evil
    (evil-define-key 'normal eww-mode-map
      "[" #'eww-back-url
      "]" #'eww-forward-url)))

(defun my/web-open (url)
  "Open URL (or search for the words typed) in EWW, in a tab of its own."
  (interactive (list (read-string "URL or search: " (thing-at-point 'url))))
  (my/tab-new)
  (eww url 4))

(defun my/web-open-external (url)
  "Open URL in the system browser."
  (interactive (list (read-string "Open in browser: "
                                  (or (thing-at-point 'url)
                                      (and (derived-mode-p 'eww-mode) (eww-current-url))))))
  (browse-url-default-browser url))

;;; Terminal (SPC ;) ------------------------------------------------------------

(use-package eat
  :commands eat
  :custom (eat-kill-buffer-on-exit t))

(add-to-list 'display-buffer-alist
             '("\\*eat\\*" (display-buffer-reuse-window display-buffer-at-bottom)
               (window-height . 0.35)))

(defun my/toggle-terminal ()
  "Show or hide a terminal at the bottom."
  (interactive)
  (if-let* ((buffer (get-buffer "*eat*"))
            (window (get-buffer-window buffer)))
      (delete-window window)
    (eat)))

;;; Agents (sidekick.nvim, opencode.nvim, claudecode.nvim) ----------------------

;; agent-shell talks to agents over ACP: each session is an ordinary buffer.
;; OpenCode speaks ACP itself (`opencode acp').  Claude and Codex need an adapter:
;;   npm install -g @agentclientprotocol/claude-agent-acp
;;   npm install -g @agentclientprotocol/codex-acp
(defvar my/default-agent 'opencode
  "The agent new threads start with: `opencode', `claude-code', `codex' or `pi'.
Set it in local.el; SPC a M changes it for the session, and it is remembered.")

(use-package agent-shell
  :commands (agent-shell agent-shell-toggle agent-shell-new-shell agent-shell-insert
             agent-shell-opencode-start-agent agent-shell-prompt-compose)
  :init
  (setq agent-shell-preferred-agent-config my/default-agent
        ;; Every thread opens in its own tab, or goes to the tab it already
        ;; has (see "Tabs").
        agent-shell-display-action
        '((display-buffer-reuse-window my/display-buffer-in-tab)
          (reusable-frames . visible)))
  ;; Transcripts and screenshots go under ~/.config/emacs/agent-shell/<project>/
  ;; instead of a .agent-shell/ directory (and a .gitignore edit) in every repo.
  (defun my/agent-shell-dot-subdir (subdir)
    (let* ((cwd (string-remove-suffix "/" (expand-file-name (agent-shell-cwd))))
           (name (replace-regexp-in-string "/" "-" (string-remove-prefix "/" cwd))))
      (expand-file-name subdir (locate-user-emacs-file (concat "agent-shell/" name)))))
  (setq agent-shell-dot-subdir-function #'my/agent-shell-dot-subdir)
  ;; A clean thread: no welcome banner, and SPC a c starts a new session without
  ;; asking (earlier ones are opened from the sidebar).  Opening an earlier
  ;; thread replays its whole conversation.
  ;; Starting a thread from a file used to pre-fill the prompt with that file's
  ;; current line ("notes.txt:1").  A selection, marked files or the error at
  ;; point are still picked up; SPC a b and SPC a s add context on purpose.
  (setq agent-shell-context-sources '(files region error))
  (setq agent-shell-show-welcome-message nil
        agent-shell-session-strategy 'new
        ;; `last' shows the final exchange under a "truncated history" line.
        ;; `full' replayed everything and froze Emacs on a long-running thread
        ;; (4.7 MB for one crew bot).  SPC a H loads the full history of the
        ;; current thread when it is wanted.
        agent-shell-session-restore-verbosity 'last)
  :config
  ;; Drop the reference sections agent-shell prints when a session starts (the
  ;; command list alone is thousands of lines here).  The model and mode stay
  ;; in the header, and typing / still completes commands.  The one-line
  ;; "Starting agent" section stays because connection errors show up there.
  ;; This advises an internal function: if an agent-shell update renames it,
  ;; the sections simply come back.
  (defvar my/agent-hidden-sections
    '("available_commands_update" "agent_capabilities" "available_config_options"
      "available_models" "available_modes" "resumed_session"))
  (defun my/agent-hide-sections (orig &rest args)
    (unless (member (plist-get args :block-id) my/agent-hidden-sections)
      (apply orig args)))
  (when (fboundp 'agent-shell--update-bootstrapping-fragment)
    (advice-add 'agent-shell--update-bootstrapping-fragment :around #'my/agent-hide-sections))
  ;; Agents get the same environment as Emacs (PATH, HOME, tokens).
  (setq agent-shell-opencode-environment (agent-shell-make-environment-variables :inherit-env t)
        agent-shell-anthropic-claude-environment (agent-shell-make-environment-variables :inherit-env t)
        agent-shell-openai-codex-environment (agent-shell-make-environment-variables :inherit-env t)
        agent-shell-pi-environment (agent-shell-make-environment-variables :inherit-env t))
  (evil-set-initial-state 'agent-shell-mode 'insert)
  ;; RET sends, Shift-RET adds a line, as in the terminal agents.
  ;; evil-collection makes Return insert a line in insert state, so both
  ;; spellings of the key are bound here: <return> is the GUI key.
  (evil-define-key 'insert agent-shell-mode-map
    (kbd "<return>") #'agent-shell-submit
    (kbd "RET") #'agent-shell-submit
    (kbd "S-<return>") #'newline)
  ;; Permission diffs take single keys (y/n/...), so they open in Emacs state.
  (add-hook 'diff-mode-hook
            (lambda ()
              (when (string-match-p "\\*agent-shell-diff\\*" (buffer-name))
                (evil-emacs-state)))))

;; Typing always goes to the prompt.  Entering insert state anywhere in the
;; transcript (i, a, o, A ...) jumps to the prompt at the end, and showing the
;; agent with SPC a c or C-. lands there ready to type.
(defun my/agent-goto-prompt ()
  (when (derived-mode-p 'agent-shell-mode)
    (let ((process (get-buffer-process (current-buffer))))
      (when (and process (< (point) (process-mark process)))
        ;; With the input docked, typing happens in its own window.
        (or (and (fboundp 'my/agent-dock-focus) (my/agent-dock-focus))
            (goto-char (point-max)))))))
(add-hook 'evil-insert-state-entry-hook #'my/agent-goto-prompt)

(defun my/agent-focus-prompt (&rest _)
  (when (derived-mode-p 'agent-shell-mode)
    (when (fboundp 'my/agent-dock-sync) (my/agent-dock-sync))
    (or (and (fboundp 'my/agent-dock-focus) (my/agent-dock-focus))
        (goto-char (point-max)))
    (evil-insert-state)))
(dolist (command '(agent-shell agent-shell-toggle))
  (advice-add command :after #'my/agent-focus-prompt))

;; Esc closes any popup menu (the agent menu, magit menus).
(with-eval-after-load 'transient
  (define-key transient-map (kbd "<escape>") #'transient-quit-all))

(defun my/agent-new ()
  "Start another session with the default agent (SPC a n)."
  (interactive)
  (let ((current-prefix-arg '(4)))
    (call-interactively #'agent-shell)))

;; Comment on part of the conversation.  Select text in a thread (v or V), press
;; c, type the comment: the selection lands in the prompt as a quote with the
;; comment under it, and the cursor waits there.  Repeat for more comments, add
;; anything else, then RET sends it all.  The quote is the reference: it is the
;; original markdown of what was selected, so the agent can find the exact spot.
(defun my/agent--prompt-start ()
  (when-let* ((process (get-buffer-process (current-buffer))))
    (marker-position (process-mark process))))

(defun my/agent-comment (beg end)
  "Quote the text between BEG and END into the prompt, with a comment."
  (interactive "r")
  (unless (derived-mode-p 'agent-shell-mode) (user-error "Not in a thread"))
  (let* ((text (string-trim
                (or (ignore-errors (agent-shell-markdown-reconstruct beg end))
                    (buffer-substring-no-properties beg end))))
         (_ (when (string-empty-p text) (user-error "Nothing selected")))
         (comment (string-trim (read-string "Comment: ")))
         (quote (mapconcat (lambda (line) (concat "> " line))
                           (split-string text "\n") "\n"))
         (block (concat quote "\n" (unless (string-empty-p comment) (concat comment "\n"))
                        "\n")))
    (when (fboundp 'evil-exit-visual-state) (evil-exit-visual-state))
    (goto-char (point-max))
    (let ((draft (buffer-substring-no-properties (or (my/agent--prompt-start) (point-max))
                                                 (point-max))))
      (cond ((string-blank-p draft))
            ((string-suffix-p "\n\n" draft))
            ((string-suffix-p "\n" draft) (insert "\n"))
            (t (insert "\n\n"))))
    (insert block)
    (evil-insert-state)))

(defun my/agent-comment-or-change ()
  "In the conversation, comment on the selection; in the prompt, change it."
  (interactive)
  (let ((start (my/agent--prompt-start)))
    (if (and start (< (region-beginning) start))
        ;; Evil keeps the exact bounds of the selection, whole lines included.
        (let ((beg (marker-position evil-visual-beginning))
              (end (marker-position evil-visual-end)))
          (my/agent-comment beg (min end start)))
      (call-interactively #'evil-change))))

(with-eval-after-load 'agent-shell
  (evil-define-key 'visual agent-shell-mode-map "c" #'my/agent-comment-or-change))

;; RET on a link or a file path in a thread, in normal state.
;; - A link or a bare URL opens in the browser inside Emacs (`my/link-browser').
;; - A file path opens in the window beside the chat, at its line when the text
;;   says one ("src/runner.ts:42").  Relative paths are looked up from the
;;   thread's directory.  Only paths that exist are treated as files.
;; - Anywhere else RET does what it did: act on the fold or button at point, or
;;   send the prompt.
(defvar my/link-browser 'embedded
  "Where RET on a link in a thread opens it: `embedded' (Appine) or `system'.")

(defun my/main-window ()
  "The window for files and pages: not the sidebar, a thread, or the browser.
Made by splitting the selected window when there is none."
  (or (seq-find (lambda (window)
                  (and (not (window-parameter window 'window-side))
                       (not (window-dedicated-p window))
                       (with-current-buffer (window-buffer window)
                         (not (or (derived-mode-p 'agent-shell-mode 'my/threads-mode)
                                  (equal (buffer-name) "*Appine Window*"))))))
                (window-list nil 'no-minibuffer))
      (split-window (selected-window) nil 'left)))

(defun my/display-in-main-window (buffer alist)
  (window--display-buffer buffer (my/main-window) 'reuse alist))

(defun my/agent-open-file (file &optional line column)
  (select-window (my/main-window))
  (find-file file)
  (when line
    (goto-char (point-min))
    (forward-line (1- line))
    (when column (move-to-column (max 0 (1- column))))
    (recenter)))

(defun my/agent-browse-url (url &rest _)
  (if (and (eq my/link-browser 'embedded) (fboundp 'appine-open-url))
      (my/web-open-rich url)
    (browse-url-default-browser url)))

(defun my/agent--file-at-point ()
  "The existing file named at point as (FILE LINE COLUMN), or nil."
  (when-let* ((raw (thing-at-point 'filename t))
              (text (replace-regexp-in-string "[.,;:)\\]'\"`]+\\'" "" raw))
              ((string-match "\\`\\(.+?\\)\\(?::\\([0-9]+\\)\\)?\\(?::\\([0-9]+\\)\\)?\\'" text)))
    (let* ((name (match-string 1 text))
           (line (and (match-string 2 text) (string-to-number (match-string 2 text))))
           (column (and (match-string 3 text) (string-to-number (match-string 3 text))))
           (roots (delq nil (list (ignore-errors (agent-shell-cwd)) default-directory)))
           (file (seq-some (lambda (root)
                             (let ((candidate (expand-file-name name root)))
                               (and (file-exists-p candidate)
                                    (not (file-directory-p candidate))
                                    candidate)))
                           roots)))
      (and file (string-match-p "[/.]" name) (list file line column)))))

(defun my/agent-ret ()
  "Follow the link or file at point; otherwise act as RET did before."
  (interactive)
  (let* ((map (get-char-property (point) 'keymap))
         (action (and (keymapp map)
                      (seq-find #'commandp (list (lookup-key map (kbd "RET"))
                                                 (lookup-key map (kbd "<return>"))))))
         (file (and (not action) (my/agent--file-at-point)))
         (url (and (not action) (not file) (thing-at-point 'url t))))
    (cond (action (call-interactively action))
          (file (apply #'my/agent-open-file file))
          (url (my/agent-browse-url url))
          (t (call-interactively #'agent-shell-submit)))))

(with-eval-after-load 'agent-shell
  (setq agent-shell-file-display-action '(my/display-in-main-window))
  (add-hook 'agent-shell-mode-hook
            (lambda () (setq-local browse-url-browser-function #'my/agent-browse-url)))
  (evil-define-key 'normal agent-shell-mode-map
    (kbd "RET") #'my/agent-ret
    (kbd "<return>") #'my/agent-ret))

(defun my/agent-full-history ()
  "Reload the current thread with its whole conversation (SPC a H)."
  (interactive)
  (unless (derived-mode-p 'agent-shell-mode) (user-error "Not in a thread"))
  (when (y-or-n-p "Load the whole history? Emacs can freeze for a while on a long thread. ")
    ;; agent-shell reads the setting a moment after the reload starts, so it is
    ;; switched for a few seconds rather than bound around the call.
    (setq agent-shell-session-restore-verbosity 'full)
    (run-at-time 20 nil (lambda () (setq agent-shell-session-restore-verbosity 'last)))
    (agent-shell-reload)))

;; Choosing the agent.  Each of these speaks ACP, the protocol agent-shell
;; uses: OpenCode does so itself, the others through a small adapter
;;   npm install -g @agentclientprotocol/claude-agent-acp    (Claude Code)
;;   npm install -g pi-acp                                   (Pi)
;;   npm install -g @agentclientprotocol/codex-acp           (Codex)
;; Only the ones whose command is installed are offered.
;;   SPC a m   new thread, pick the agent     SPC a M   pick the default agent
;;   SPC o o / SPC o c / SPC o p / SPC o x    new OpenCode / Claude / Pi / Codex thread
;; The default is what SPC a c and SPC a n start, and it is remembered.
(defvar my/agents
  '((opencode "OpenCode" "opencode")
    (claude-code "Claude Code" "claude-agent-acp")
    (pi "Pi" "pi-acp")
    (codex "Codex" "codex-acp"))
  "Agents offered, as (IDENTIFIER NAME COMMAND).")

(defun my/agents-installed ()
  (seq-filter (lambda (agent) (executable-find (nth 2 agent))) my/agents))

(defun my/agent--read (prompt)
  "Ask for one of the installed agents; return its identifier."
  (let* ((agents (my/agents-installed))
         (default (nth 1 (assq agent-shell-preferred-agent-config agents)))
         (names (mapcar (lambda (agent) (nth 1 agent)) agents))
         (name (completing-read (if default (format "%s (default %s): " prompt default)
                                  (concat prompt ": "))
                                names nil t nil nil default)))
    (car (seq-find (lambda (agent) (equal (nth 1 agent) name)) agents))))

(defun my/agent-start (identifier)
  "Start a new thread with the agent IDENTIFIER in the current project."
  (let* ((agent (or (assq identifier my/agents) (user-error "Unknown agent: %s" identifier))))
    (unless (executable-find (nth 2 agent))
      (user-error "%s needs `%s' on PATH; see the note above `my/agents' in init.el"
                  (nth 1 agent) (nth 2 agent)))
    (let ((agent-shell-preferred-agent-config identifier)
          (default-directory (my/harpoon--root)))
      (my/agent-new))))

(defun my/agent-select ()
  "Start a new thread, choosing the agent (SPC a m)."
  (interactive)
  (my/agent-start (my/agent--read "New thread with")))

(defun my/agent-set-default ()
  "Choose the agent that SPC a c and SPC a n start (SPC a M)."
  (interactive)
  (setq agent-shell-preferred-agent-config (my/agent--read "Default agent"))
  (my/threads-save-state)
  (message "New threads start with %s"
           (nth 1 (assq agent-shell-preferred-agent-config my/agents))))

(defun my/agent-start-opencode () (interactive) (my/agent-start 'opencode))
(defun my/agent-start-claude () (interactive) (my/agent-start 'claude-code))
(defun my/agent-start-pi () (interactive) (my/agent-start 'pi))
(defun my/agent-start-codex () (interactive) (my/agent-start 'codex))

(defun my/agent-send (text)
  "Put TEXT in the prompt of the project's agent session, without sending it."
  (require 'agent-shell)
  (agent-shell-insert :text text))

(defun my/git (&rest args)
  (with-temp-buffer
    (apply #'process-file "git" nil t nil args)
    (buffer-string)))

(defun my/agent-smart-commit ()
  "Ask the agent for a commit message for the current changes (SPC g m)."
  (interactive)
  (let* ((default-directory (my/harpoon--root))
         (staged (my/git "diff" "--cached"))
         (kind (if (string-blank-p staged) "unstaged" "staged"))
         (diff (if (string-blank-p staged) (my/git "diff") staged)))
    (when (string-blank-p diff)
      (let ((status (my/git "status" "--short")))
        (when (string-blank-p status) (user-error "No changes to commit"))
        (setq diff (concat "No diff available. Untracked files:\n" status)
              kind "untracked")))
    (my/agent-send
     (concat "## Task: Create a Git Commit Message\n\n"
             "Analyze the following git changes and propose a concise commit message.\n\n"
             "### Requirements:\n"
             "- Follow conventional commit format if the project uses it\n"
             "- Be concise (ideally one line, max 72 characters for the subject)\n"
             "- Focus on WHAT changed and WHY, not HOW\n"
             "- Do NOT include any co-authoring lines\n"
             "- Do NOT execute the commit, just propose the message\n\n"
             "### Recent commit messages (for style reference):\n```\n"
             (my/git "log" "--oneline" "-5")
             "```\n\n### Changes (" kind "):\n```diff\n" diff "```\n\n"
             "Propose a commit message based on these changes."))))

(defvar my/review-branch-template (locate-user-emacs-file "prompts/review-branch.md")
  "Prompt for SPC a R.  {branch} and {base} are filled in.")

(defun my/agent-review-branch ()
  "Ask the agent to review a branch, with `my/review-branch-template' (SPC a R)."
  (interactive)
  (let* ((default-directory (my/harpoon--root))
         (template (expand-file-name my/review-branch-template))
         (branch (read-string "Branch to review: "
                              (string-trim (my/git "branch" "--show-current"))))
         (base (read-string "Base branch: " "main")))
    (unless (file-readable-p template)
      (user-error "Could not read prompt template: %s" template))
    (my/agent-send
     (with-temp-buffer
       (insert-file-contents template)
       (dolist (pair `(("{branch}" . ,branch) ("{base}" . ,base)))
         (goto-char (point-min))
         (while (search-forward (car pair) nil t)
           (replace-match (cdr pair) t t)))
       (buffer-string)))))

;;; Threads (SPC a a) -----------------------------------------------------------

;; One picker for every thread: the sessions open in Emacs (with their state,
;; across all projects) and the earlier OpenCode sessions of the current project.
;; RET on an open one shows it; RET on an earlier one resumes it.

(defun my/threads--age (ms)
  (let ((seconds (- (float-time) (/ ms 1000.0))))
    (cond ((< seconds 3600) (format "%dm" (max 1 (/ seconds 60))))
          ((< seconds 86400) (format "%dh" (/ seconds 3600)))
          (t (format "%dd" (/ seconds 86400))))))

(defun my/threads--status (buffer)
  (pcase (ignore-errors (agent-shell-status :shell-buffer buffer))
    ('busy (propertize "● working" 'face 'warning))
    ('blocked (propertize "● needs you" 'face 'error))
    ('failed (propertize "● failed" 'face 'error))
    (_ (propertize "○ idle" 'face 'shadow))))

(defun my/threads--show (buffer)
  (pop-to-buffer buffer agent-shell-display-action)
  (my/agent-focus-prompt))

(defun my/threads--open-ids ()
  (delq nil (mapcar (lambda (buffer) (agent-shell-session-id :shell-buffer buffer))
                    (agent-shell-buffers))))

(defun my/threads--earlier ()
  "Earlier OpenCode sessions of this project that aren't open, newest first.
Returns an alist of (candidate . session)."
  (let* ((default-directory (my/harpoon--root))
         (open (my/threads--open-ids))
         (sessions (with-temp-buffer
                     (when (eq 0 (ignore-errors
                                   (process-file "opencode" nil '(t nil) nil
                                                 "session" "list" "--format" "json" "-n" "60")))
                       (goto-char (point-min))
                       (ignore-errors (json-parse-buffer :object-type 'alist :array-type 'list)))))
         (seen (make-hash-table :test #'equal))
         result)
    (dolist (session sessions)
      (unless (member (alist-get 'id session) open)
        (let* ((title (or (alist-get 'title session) "(untitled)"))
               (count (puthash title (1+ (gethash title seen 0)) seen))
               (name (if (> count 1) (format "%s (%d)" title count) title)))
          (push (cons name session) result))))
    (nreverse result)))

(defun my/threads ()
  "Pick a thread: open sessions first, then earlier ones to resume."
  (interactive)
  (require 'agent-shell)
  (require 'consult)
  (let* ((earlier (my/threads--earlier))
         (root (my/harpoon--root))
         (open-source
          ;; No :state (preview): showing a thread in this window, even for a
          ;; preview, made RET open it here or in a second tab instead of
          ;; going to the tab it already has.
          `(:name "Open" :category buffer :face consult-buffer
            :items ,(lambda () (mapcar #'buffer-name (agent-shell-buffers)))
            :annotate ,(lambda (name) (concat "  " (my/threads--status (get-buffer name))))
            :action ,(lambda (name) (my/threads--show (get-buffer name)))))
         (earlier-source
          `(:name ,(format "Earlier in %s" (abbreviate-file-name root))
            :category agent-thread
            :items ,(lambda () (mapcar #'car earlier))
            :annotate ,(lambda (name)
                         (concat "  " (propertize
                                       (my/threads--age
                                        (alist-get 'updated (cdr (assoc name earlier))))
                                       'face 'shadow)))
            :action ,(lambda (name)
                       (let* ((session (cdr (assoc name earlier)))
                              (default-directory
                               (file-name-as-directory
                                (or (alist-get 'directory session) root)))
                              (agent-shell-preferred-agent-config 'opencode))
                         (agent-shell-resume-session (alist-get 'id session)))))))
    (consult--multi (list open-source earlier-source)
                    :prompt "Thread: " :sort nil :require-match t)))

(defun my/threads--cycle (delta)
  (let* ((buffers (sort (agent-shell-buffers)
                        (lambda (a b) (string< (buffer-name a) (buffer-name b)))))
         (current (seq-find (lambda (buffer) (get-buffer-window buffer)) buffers))
         (index (or (seq-position buffers current) (if (> delta 0) -1 0))))
    (unless buffers (user-error "No open threads"))
    (my/threads--show (nth (mod (+ index delta) (length buffers)) buffers))))

(defun my/threads-next () "Show the next open thread." (interactive) (my/threads--cycle 1))
(defun my/threads-prev () "Show the previous open thread." (interactive) (my/threads--cycle -1))

;;; Attention signals -----------------------------------------------------------

;; A thread wants attention when its agent finished a turn (or failed) while
;; you were looking elsewhere, or when it waits on a permission.  The mark
;; clears when you visit the thread or send it a new prompt.

(defvar-local my/thread-last-status nil)
(defvar-local my/thread-unseen nil "`done' or `failed' until the thread is visited.")

(defun my/thread--watched-p (buffer)
  "Non-nil when BUFFER is in the selected window of a focused frame."
  (and (eq (window-buffer (selected-window)) buffer)
       (frame-focus-state)))

(defun my/thread--on-status (buffer event)
  (when (buffer-live-p buffer)
    (with-current-buffer buffer
      (let ((status (map-nested-elt event '(:data :status)))
            (was my/thread-last-status))
        (setq my/thread-last-status status)
        (pcase status
          ('busy (setq my/thread-unseen nil))
          ((or 'ready 'failed)
           (when (and (memq was '(busy blocked)) (not (my/thread--watched-p buffer)))
             (setq my/thread-unseen (if (eq status 'failed) 'failed 'done)))))))
    (force-mode-line-update t)
    (my/threads-save-state)             ; so a crash loses nothing either
    (when (my/threads--window)
      (ignore-errors (my/threads--render))
      (ignore-errors (my/threads--spin-maybe)))))

(defun my/thread--subscribe ()
  (let ((buffer (current-buffer)))
    (setq my/thread-last-status (ignore-errors (agent-shell-status)))
    (agent-shell-subscribe-to
     :shell-buffer buffer
     :event 'status-changed
     :on-event (lambda (event) (my/thread--on-status buffer event)))))
(add-hook 'agent-shell-mode-hook #'my/thread--subscribe)

(defun my/thread--mark-seen (&rest _)
  (let ((buffer (window-buffer (selected-window))))
    (when (buffer-local-value 'my/thread-unseen buffer)
      (with-current-buffer buffer (setq my/thread-unseen nil))
      (force-mode-line-update t))))
(add-hook 'window-selection-change-functions #'my/thread--mark-seen)
(add-hook 'window-buffer-change-functions #'my/thread--mark-seen)

(defun my/thread-attention (buffer)
  "What BUFFER wants from you: `blocked', `done', `failed' or nil."
  (or (and (eq (ignore-errors (agent-shell-status :shell-buffer buffer)) 'blocked) 'blocked)
      (buffer-local-value 'my/thread-unseen buffer)))

;; The mode line shows how many threads want attention, with or without the
;; sidebar: red when one waits on a permission, green when they just finished.
(defun my/threads-mode-line ()
  (when (fboundp 'agent-shell-buffers)
    (let* ((wants (delq nil (mapcar #'my/thread-attention (agent-shell-buffers))))
           (count (length wants)))
      (when (> count 0)
        (propertize (format " ● %d " count)
                    'face (if (memq 'blocked wants) 'error 'success)
                    'help-echo "Threads that want attention (SPC a u)")))))
(add-to-list 'global-mode-string '(:eval (my/threads-mode-line)) t)

(defun my/threads-goto-attention ()
  "Go to a thread that wants attention, permissions first (SPC a u)."
  (interactive)
  (let* ((buffers (seq-filter #'my/thread-attention (agent-shell-buffers)))
         (target (or (seq-find (lambda (b) (eq (my/thread-attention b) 'blocked)) buffers)
                     (car buffers))))
    (if target
        (my/threads--show target)
      (message "No thread wants attention"))))

;;; Threads sidebar (C-n or SPC a l) ---------------------------------------------

;; A list on the left, like nvim-tree but for threads.  Open threads come first
;; with their state, then the earlier OpenCode sessions of the project you were
;; in when the sidebar opened.  It redraws every 2 seconds while visible.
;;   j / k     move between threads        RET / l / o  open and go to its prompt
;;   p         peek, staying in the list   n            new thread
;;   d         close an open thread        r            refresh (and follow the
;;   q         hide the sidebar                         project of the last file)
;;   Tab / za  fold or unfold the section or bot around the cursor
;;   zM / zR   fold / unfold everything    c            fold the Crew section

(defconst my/threads-buffer "*Threads*")
(defvar my/threads-width 32 "Columns of the sidebar.  It keeps this width.")
(defvar my/threads-root nil "Project whose earlier sessions the sidebar lists.")
(defvar my/threads-home nil
  "The project the sidebar falls back to: where the crew lives, if you have
one (set it in local.el).  Without it the sidebar falls back to your home.")

;; The sidebar follows the project you work in, but not into a worktree
;; OpenCode made for one thread, and not from a thread buffer: opening a crew
;; thread that ran in such a worktree used to move the sidebar there, which
;; emptied it and dropped the Crew section, and it stayed that way across
;; restarts.
(defvar my/threads-ignored-roots
  (list (expand-file-name "~/.local/share/opencode/worktree/"))
  "Directories under which the sidebar never takes a project.")

(defun my/threads--root-ok-p (dir)
  (and dir (file-directory-p dir)
       (not (seq-some (lambda (ignored) (string-prefix-p ignored (expand-file-name dir)))
                      my/threads-ignored-roots))))

(defun my/threads--followed-root ()
  "The project of the current buffer for the sidebar to follow, or nil."
  (unless (derived-mode-p 'agent-shell-mode 'my/threads-mode 'my/welcome-mode)
    (when-let* ((project (project-current))
                (root (expand-file-name (project-root project)))
                ((my/threads--root-ok-p root)))
      root)))

(defun my/threads--fallback-root ()
  (if (my/threads--root-ok-p my/threads-home) my/threads-home (expand-file-name "~/")))
(defvar my/threads-earlier nil "Cached result of `my/threads--earlier'.")
(defvar my/threads-timer nil)

(defun my/threads--window () (get-buffer-window my/threads-buffer))

;; What survives a restart: the project the sidebar was following, and the
;; threads that were open.  A thread's agent process ends with Emacs, so those
;; come back as "paused" rows under Open: RET resumes one with its history, and
;; `d' drops it from the list.  Starting them all again by themselves would
;; mean one agent process and one full replay per thread at every launch.
(defvar my/threads-state-file (expand-file-name "threads.eld" my/var-dir))
(defvar my/threads-paused nil
  "Threads open in an earlier Emacs and not resumed yet.
Each is an alist with `id', `title' and `directory', like an OpenCode session.")

(defun my/threads--snapshot ()
  "The open threads, most recent first, as session alists."
  (delq nil
        (mapcar (lambda (buffer)
                  (when-let* ((id (agent-shell-session-id :shell-buffer buffer)))
                    `((id . ,id)
                      (title . ,(my/threads--title buffer))
                      (directory . ,(buffer-local-value 'default-directory buffer))
                      (agent . ,(ignore-errors
                                  (map-elt (agent-shell-get-config buffer) :identifier))))))
                (agent-shell-buffers))))

(defun my/threads-save-state (&optional closing)
  "Write the sidebar state.  CLOSING is a thread buffer being closed on purpose."
  (when (fboundp 'agent-shell-buffers)
    (ignore-errors
      (let* ((closing-id (and closing (agent-shell-session-id :shell-buffer closing)))
             (open (seq-remove (lambda (s) (equal (alist-get 'id s) closing-id))
                               (my/threads--snapshot)))
             (open-ids (mapcar (lambda (s) (alist-get 'id s)) open))
             (paused (seq-remove (lambda (s) (member (alist-get 'id s) open-ids))
                                 my/threads-paused)))
        (with-temp-file my/threads-state-file
          (prin1 (list :root my/threads-root :threads (append open paused)
                       :folded my/threads-folded
                       :agent agent-shell-preferred-agent-config)
                 (current-buffer)))))))

(defun my/threads-load-state ()
  (when (file-readable-p my/threads-state-file)
    (ignore-errors
      (let ((state (with-temp-buffer
                     (insert-file-contents my/threads-state-file)
                     (read (current-buffer)))))
        (setq my/threads-root (let ((root (plist-get state :root)))
                                (if (my/threads--root-ok-p root)
                                    root
                                  (my/threads--fallback-root))))
        (setq my/threads-folded (plist-get state :folded))
        (when-let* ((agent (plist-get state :agent))
                    ((assq agent my/agents))
                    ((executable-find (nth 2 (assq agent my/agents)))))
          (setq agent-shell-preferred-agent-config agent))
        (setq my/threads-paused
              (seq-filter (lambda (s) (file-directory-p (or (alist-get 'directory s) "")))
                          (plist-get state :threads))))))
  ;; A first start has no saved state.
  (unless my/threads-root (setq my/threads-root (my/threads--fallback-root))))

(add-hook 'kill-emacs-hook #'my/threads-save-state)
(add-hook 'agent-shell-mode-hook
          (lambda ()
            ;; Closing a thread yourself takes it off the list for good.
            (add-hook 'kill-buffer-hook
                      (lambda () (my/threads-save-state (current-buffer))) nil t)))

(defun my/threads--fit (text width)
  (truncate-string-to-width text (max 8 width) nil nil "…"))

(defun my/threads--title (buffer)
  "The thread title of BUFFER: its name without the \"Agent @ project: \" part."
  (let ((name (buffer-name buffer)))
    (if (string-match "\\`[^@]+@ [^:]+: \\(.+\\)\\'" name)
        (match-string 1 name)
      "New thread")))

(defun my/threads--reload-earlier ()
  (ignore-errors (my/crew-reload))
  (let ((default-directory (or my/threads-root default-directory)))
    (setq my/threads-earlier (my/threads--earlier))))


(defun my/threads--crew-title-p (title)
  "Crew bots are the sessions whose title starts with the robot emoji."
  (string-prefix-p "🤖" (or title "")))

(defun my/threads--plain-title (title)
  (string-trim (string-remove-prefix "🤖" (or title ""))))

;; A working thread shows a spinner.  It only animates while the sidebar is on
;; screen and at least one thread is working; otherwise no timer runs.
(defconst my/threads-spinner-frames ["⠋" "⠙" "⠹" "⠸" "⠼" "⠴" "⠦" "⠧" "⠇" "⠏"])
(defvar my/threads-spinner-index 0)
(defvar my/threads-spinner-timer nil)

;; Threads a crew bot started.  OpenCode marks them in its session store (each
;; carries the bot that started it), so they are read from there: the sidebar
;; shows them under their bot, like files in a folder, including ones running
;; in the OpenCode app that were never opened in Emacs.  The store is only ever
;; read, never written.  If its layout changes the query fails quietly and the
;; bots simply show without their threads.
(defvar my/crew-db (expand-file-name "~/.local/share/opencode/opencode.db"))
(defvar my/crew-threads-per-bot 4 "Finished threads listed under a bot; running ones always show.")
(defvar my/crew-bots nil "Alist of (bot session id . bot slug).")
(defvar my/crew-bot-sessions nil
  "The bots' own sessions, as OpenCode session alists, newest first.")
(defvar my/crew-threads nil "Alist of (bot slug . threads), newest first.")

(defun my/crew--query (sql)
  (when (and (file-readable-p my/crew-db) (executable-find "sqlite3"))
    (with-temp-buffer
      (when (eq 0 (ignore-errors
                    (process-file "sqlite3" nil '(t nil) nil "-readonly" "-json"
                                  (concat "file:" my/crew-db "?mode=ro") sql)))
        (goto-char (point-min))
        (unless (eobp)
          (ignore-errors (json-parse-buffer :object-type 'alist :array-type 'list
                                            :null-object nil)))))))

(defun my/crew-reload ()
  "Read the bots and the threads they started from OpenCode's session store."
  (setq my/crew-bot-sessions
        (my/crew--query
         "select id, json_extract(metadata,'$.crew.bot') as bot, title, directory,
                 time_updated as updated
          from session_v2
          where json_extract(metadata,'$.crew.bot') is not null and time_archived is null
          order by time_updated desc"))
  (setq my/crew-bots
        (mapcar (lambda (row) (cons (alist-get 'id row) (alist-get 'bot row)))
                my/crew-bot-sessions))
  (let (grouped)
    (dolist (row (my/crew--query
                  "select id, title, directory, time_updated as updated, idle_outcome as outcome,
                          (time_busy is not null and (time_idle is null or time_busy > time_idle)) as running,
                          coalesce(json_extract(metadata,'$.crew.startedBy'), substr(agent, 6)) as bot
                   from session_v2
                   where time_archived is null and parent_id is null
                     and json_extract(metadata,'$.crew.bot') is null
                     and (json_extract(metadata,'$.crew.startedBy') is not null or agent like 'crew/%')
                     and time_updated > (strftime('%s','now') - 14*86400) * 1000
                   order by time_updated desc limit 300"))
      (push row (alist-get (alist-get 'bot row) grouped nil nil #'equal)))
    (setq my/crew-threads
          (mapcar (lambda (entry) (cons (car entry) (nreverse (cdr entry)))) grouped))))

(defun my/crew--bot-entries (exclude-ids)
  "The bots of this project and of the crew home, as (name . session) entries.
Sessions in EXCLUDE-IDS (open or paused) are left out."
  (let ((dirs (delete-dups (mapcar (lambda (d) (file-name-as-directory (expand-file-name d)))
                                   (delq nil (list my/threads-root my/threads-home)))))
        (seen (make-hash-table :test #'equal))
        result)
    (dolist (session my/crew-bot-sessions)
      (when (and (not (member (alist-get 'id session) exclude-ids))
                 (member (file-name-as-directory (alist-get 'directory session)) dirs))
        (let* ((title (or (alist-get 'title session) "(untitled)"))
               (count (puthash title (1+ (gethash title seen 0)) seen)))
          (push (cons (if (> count 1) (format "%s (%d)" title count) title) session)
                result))))
    (nreverse result)))

(defun my/crew--running-p (thread)
  (eql (alist-get 'running thread) 1))

(defun my/crew--started-ids ()
  "Session ids of every thread a bot started."
  (mapcan (lambda (entry) (mapcar (lambda (thread) (alist-get 'id thread)) (cdr entry)))
          my/crew-threads))

(defun my/threads--any-working-p ()
  (or (seq-some (lambda (buffer)
                  (eq (ignore-errors (agent-shell-status :shell-buffer buffer)) 'busy))
                (agent-shell-buffers))
      (seq-some (lambda (entry) (seq-some #'my/crew--running-p (cdr entry)))
                my/crew-threads)))

(defun my/threads--spin ()
  (if (and (my/threads--window) (my/threads--any-working-p))
      (unless (active-minibuffer-window)
        (setq my/threads-spinner-index
              (% (1+ my/threads-spinner-index) (length my/threads-spinner-frames)))
        (ignore-errors (my/threads--render)))
    (when my/threads-spinner-timer
      (cancel-timer my/threads-spinner-timer)
      (setq my/threads-spinner-timer nil))))

(defun my/threads--spin-maybe ()
  "Start the spinner when a thread is working and the sidebar is showing."
  (when (and (not my/threads-spinner-timer)
             (my/threads--window)
             (my/threads--any-working-p))
    (setq my/threads-spinner-timer (run-with-timer 0.1 0.1 #'my/threads--spin))))

(defun my/threads--icon (kind)
  "The mark for KIND, from the icon font the tabs use."
  (if (eq kind 'busy)
      (propertize (aref my/threads-spinner-frames my/threads-spinner-index)
                  'face '(:inherit warning :weight bold))
    (pcase-let ((`(,name . ,face)
                 (pcase kind
                   ('blocked '("nf-cod-bell_dot" . error))
                   ('failed '("nf-cod-error" . error))
                   ('done '("nf-cod-circle_filled" . success))
                   ;; A small dim dot: the pause symbol read as two stray pipes.
                   ('paused '("nf-cod-circle_small_filled" . shadow))
                   ;; An open thread at rest: the same bubble as its tab.
                   ('idle '("nf-cod-comment_discussion" . my/sidebar-thread-icon-face))
                   ('bot '("nf-cod-hubot" . my/sidebar-bot-icon-face))
                   ('folded '("nf-cod-chevron_right" . shadow))
                   ('unfolded '("nf-cod-chevron_down" . shadow))
                   (_ '("nf-cod-circle" . shadow)))))
      (if (fboundp 'nerd-icons-codicon)
          (my/tab--propo (nerd-icons-codicon name :face face :height 0.9 :v-adjust 0.0))
        (propertize "●" 'face face)))))

;; Layout.  The sidebar uses the UI's proportional font, so rows are placed in
;; pixels rather than characters: a fold chevron at the left edge, then the
;; icon, the title, and a note (age or state) against the right edge.  Every
;; title starts at the same x, whatever the icon before it.
(defvar my/threads-x-lead 10 "Pixels from the left edge to a fold chevron.")
(defvar my/threads-x-icon 28 "Pixels from the left edge to a top-level icon.")
(defvar my/threads-x-indent 18 "Pixels each level of nesting moves a row right.")
(defvar my/threads-x-text 24 "Pixels from an icon to its title.")
(defvar my/threads-x-right 14 "Pixels kept clear at the right edge.")

;; Measuring text is the costly part of a redraw (and the spinner redraws ten
;; times a second), so widths are remembered.  A theme change clears them.
(defvar my/threads--px-cache (make-hash-table :test #'equal))

(defun my/threads--px (string)
  "Width of STRING in pixels, in the sidebar's fonts."
  (let ((key (list (get-text-property 0 'face string) (substring-no-properties string))))
    (or (gethash key my/threads--px-cache)
        (progn
          (when (> (hash-table-count my/threads--px-cache) 4000)
            (clrhash my/threads--px-cache))
          (puthash key (string-pixel-width string (current-buffer)) my/threads--px-cache)))))

(defun my/threads--fit-px (string pixels)
  "STRING cut to PIXELS wide, with an ellipsis."
  (if (<= (my/threads--px string) pixels)
      string
    (let ((key (list 'fit pixels (get-text-property 0 'face string)
                     (substring-no-properties string))))
      (or (gethash key my/threads--px-cache)
          (puthash key (truncate-string-pixelwise string (max 20 pixels) (current-buffer) "…")
                   my/threads--px-cache)))))

(defun my/threads--at (x)
  (propertize " " 'display `(space :align-to (,x))))

(defun my/threads--row (level icon title &optional note lead)
  "A row: LEAD at the left edge, ICON and TITLE indented by LEVEL, NOTE at the
right edge.  TITLE and NOTE carry their faces; the title is cut to fit."
  (let* ((window (my/threads--window))
         (body (if window (window-body-width window t)
                 (* (- my/threads-width 2) (frame-char-width))))
         (icon-x (+ my/threads-x-icon (* level my/threads-x-indent)))
         (text-x (+ icon-x my/threads-x-text))
         (note (or note ""))
         ;; A note never takes more than a third of the row: a long project
         ;; name used to squeeze its thread's title down to an ellipsis.
         (note (if (> (my/threads--px note) (/ body 3))
                   (my/threads--fit-px note (/ body 3))
                 note))
         (note-px (if (string-empty-p note) 0 (my/threads--px note)))
         (room (- body text-x my/threads-x-right note-px (if (> note-px 0) 10 0))))
    (concat (my/threads--at my/threads-x-lead) (or lead "")
            (my/threads--at icon-x) (or icon "")
            (my/threads--at text-x) (my/threads--fit-px title room)
            (if (> note-px 0)
                (concat (propertize " " 'display
                                    `(space :align-to (- right (,(+ note-px my/threads-x-right)))))
                        note)
              "")
            "\n")))

;; Folding.  Every section (Open, Earlier, Crew) and every bot that has threads
;; under it can be folded.  With the cursor anywhere inside one:
;;   Tab or za   fold or unfold it        zM  fold everything
;;   RET on a section heading does too    zR  unfold everything
;; What is folded is remembered across restarts.
(defvar my/threads-folded nil
  "Keys of the folded parts: \"open\", \"earlier\", \"crew\", or \"bot:SLUG\".")

(defun my/threads--folded-p (key) (member key my/threads-folded))

(defun my/threads--insert-heading (text key &optional extra count face)
  "Insert a section heading for TEXT that folds the part named KEY.
EXTRA is drawn after the title, COUNT at the right edge, FACE colours TEXT."
  (let* ((folded (my/threads--folded-p key))
         (title (concat (propertize (upcase text) 'face (or face 'my/sidebar-heading-face))
                        (or extra "")))
         (row (my/threads--row 0 nil title
                               (and count (propertize count 'face 'my/sidebar-heading-face))
                               (my/threads--icon (if folded 'folded 'unfolded)))))
    ;; A little more air under a heading than between rows.
    (put-text-property (1- (length row)) (length row) 'line-spacing 0.6 row)
    (insert (propertize row
                        'my/thread (list 'heading key)
                        'my/thread-key (concat "heading:" key)
                        'my/thread-fold key
                        'my/thread-fold-head key))))

(defun my/threads--mark-fold (start key)
  "Rows from START to point belong to the part KEY, unless a row says otherwise."
  (let ((pos start))
    (while (< pos (point))
      (let ((next (or (next-single-property-change pos 'my/thread-fold nil (point)) (point))))
        (unless (get-text-property pos 'my/thread-fold)
          (put-text-property pos next 'my/thread-fold key))
        (setq pos next)))))

(defun my/threads--kind (buffer)
  "The state of the open thread BUFFER: blocked, busy, failed, done or nil."
  (let ((status (ignore-errors (agent-shell-status :shell-buffer buffer)))
        (unseen (buffer-local-value 'my/thread-unseen buffer)))
    (cond ((eq status 'blocked) 'blocked)
          ((eq status 'busy) 'busy)
          ((or (eq status 'failed) (eq unseen 'failed)) 'failed)
          ((eq unseen 'done) 'done))))

(defun my/threads--note-face (kind)
  (pcase kind
    ((or 'blocked 'failed) 'error)
    ('done 'success)
    ('busy 'warning)
    (_ 'shadow)))

(defun my/threads--title-face (kind weight &optional shown)
  "The face of a title: semi-bold when its thread wants something, and in
the accent when it is the thread on screen."
  (let ((weight (if (or shown (memq kind '(blocked failed done busy))) 'semi-bold weight)))
    (if shown
        `(my/sidebar-accent-face (:weight ,weight))
      `(:weight ,weight))))

(defun my/threads--shown (row)
  "ROW, marked as the thread on screen: it takes the page's surface, as the
current tab does."
  (add-face-text-property 0 (length row) 'my/sidebar-shown-face t row)
  row)

(defun my/threads--render ()
  "Redraw the sidebar, keeping the cursor on the same thread."
  (when-let* ((buffer (get-buffer my/threads-buffer)))
    (with-current-buffer buffer
      (let* ((window (my/threads--window))
             (at (lambda (pos) (get-text-property pos 'my/thread-key)))
             (key (funcall at (if window (window-point window) (point))))
             (line (line-number-at-pos (if window (window-point window) (point))))
             (root (and my/threads-root (file-name-as-directory (expand-file-name my/threads-root))))
             (inhibit-read-only t))
        (erase-buffer)
        (let* ((all-open (agent-shell-buffers))
               (crew-p (lambda (thread) (my/threads--crew-title-p (my/threads--title thread))))
               (started-ids (my/crew--started-ids))
               (started-p (lambda (thread)
                            (member (agent-shell-session-id :shell-buffer thread) started-ids)))
               ;; Threads a bot started are listed under that bot, not here.
               (open (seq-remove (lambda (thread)
                                   (or (funcall crew-p thread) (funcall started-p thread)))
                                 all-open))
               (crew-open (seq-filter crew-p all-open))
               (open-ids (my/threads--open-ids))
               (paused (seq-remove (lambda (s) (member (alist-get 'id s) open-ids))
                                   my/threads-paused))
               (paused-ids (mapcar (lambda (s) (alist-get 'id s)) paused))
               (crew-paused (seq-filter (lambda (s) (my/threads--crew-title-p (alist-get 'title s)))
                                        paused))
               (mine-paused (seq-remove (lambda (s) (my/threads--crew-title-p (alist-get 'title s)))
                                        paused))
               (earlier (seq-remove (lambda (entry)
                                      (or (member (alist-get 'id (cdr entry)) open-ids)
                                          (member (alist-get 'id (cdr entry)) paused-ids)))
                                    my/threads-earlier))
               (crew-earlier (my/crew--bot-entries (append open-ids paused-ids)))
               (mine-earlier (seq-remove (lambda (entry) (my/threads--crew-title-p (car entry)))
                                         earlier))
               ;; Each insert-* draws one row.  ICON replaces the row's own
               ;; icon and LEAD goes in front of it: a bot's row passes its
               ;; robot and its fold chevron.
               (insert-open
                (lambda (thread &optional icon lead)
                  (let* ((kind (my/threads--kind thread))
                         (dir (file-name-as-directory
                               (expand-file-name (buffer-local-value 'default-directory thread))))
                         (note (pcase kind
                                 ('blocked "needs you") ('busy "working")
                                 ('failed "failed") ('done "done")
                                 ;; A thread from another project says which.
                                 (_ (if (and root (not (string-prefix-p root dir)))
                                        (file-name-nondirectory (directory-file-name dir))
                                      ""))))
                         (row (my/threads--row
                               0 (if (and icon (not kind)) icon (my/threads--icon (or kind 'idle)))
                               (propertize (my/threads--plain-title (my/threads--title thread))
                                           'face (my/threads--title-face
                                                  kind 'medium (get-buffer-window thread)))
                               (propertize note 'face (my/threads--note-face kind))
                               lead)))
                    (insert (propertize (if (get-buffer-window thread) (my/threads--shown row) row)
                                        'my/thread (cons 'open thread)
                                        'my/thread-key (buffer-name thread))))))
               (insert-paused
                (lambda (session &optional icon lead)
                  (insert (propertize
                           (my/threads--row
                            0 (or icon (my/threads--icon 'paused))
                            (propertize (my/threads--plain-title (alist-get 'title session))
                                        'face '(:weight normal))
                            (propertize "paused" 'face 'shadow)
                            lead)
                           'my/thread (cons 'paused session)
                           'my/thread-key (alist-get 'id session)))))
               (insert-earlier
                (lambda (entry &optional icon lead)
                  (let ((session (cdr entry)))
                    (insert (propertize
                             (my/threads--row
                              0 icon
                              (propertize (my/threads--plain-title (car entry))
                                          'face '(:weight normal))
                              (propertize (my/threads--age (alist-get 'updated session))
                                          'face 'shadow)
                              lead)
                             'my/thread (cons 'earlier session)
                             'my/thread-key (alist-get 'id session)))))))
          (let ((start (point)))
            (my/threads--insert-heading
             "Open" "open" nil
             (and (my/threads--folded-p "open")
                  (format "%d" (+ (length open) (length mine-paused))))
             'my/sidebar-heading-open-face)
            (unless (my/threads--folded-p "open")
              (unless (or open mine-paused)
                (insert (my/threads--row 0 nil (propertize "None yet · n starts one" 'face 'shadow))))
              (mapc insert-open open)
              (mapc insert-paused mine-paused))
            (my/threads--mark-fold start "open"))
          (insert "\n")
          (let ((start (point)))
            (my/threads--insert-heading
             "Earlier" "earlier"
             (propertize (concat "   " (file-name-nondirectory
                                          (directory-file-name (or my/threads-root "~"))))
                         'face '(:inherit shadow :height 0.85))
             (and (my/threads--folded-p "earlier") (format "%d" (length mine-earlier))))
            (unless (my/threads--folded-p "earlier")
              (mapc insert-earlier mine-earlier))
            (my/threads--mark-fold start "earlier"))
          ;; Crew bots get their own section.  Folded, its heading still says
          ;; when one of them wants attention or is working.
          (when (or crew-open crew-paused crew-earlier)
            (let* ((wants (delq nil (mapcar #'my/thread-attention crew-open)))
                   (count (format "%d" (+ (length crew-open) (length crew-paused)
                                          (length crew-earlier))))
                   (section-start nil))
              (insert "\n")
              (setq section-start (point))
              (my/threads--insert-heading
               "Crew" "crew"
               (cond (wants
                      (concat "  " (my/threads--icon (if (memq 'blocked wants) 'blocked 'done))))
                     ((or (seq-some (lambda (thread)
                                      (eq (ignore-errors
                                            (agent-shell-status :shell-buffer thread))
                                          'busy))
                                    crew-open)
                          (seq-some (lambda (entry)
                                      (seq-some #'my/crew--running-p (cdr entry)))
                                    my/crew-threads))
                      (concat "  " (my/threads--icon 'busy))))
               count 'my/sidebar-heading-crew-face)
              (unless (my/threads--folded-p "crew")
                (let* ((insert-started
                        ;; One thread under its bot: one level in, with its state.
                        (lambda (thread)
                          (let* ((id (alist-get 'id thread))
                                 (buffer (seq-find (lambda (b)
                                                     (equal (agent-shell-session-id :shell-buffer b) id))
                                                   all-open))
                                 (status (and buffer (ignore-errors
                                                       (agent-shell-status :shell-buffer buffer))))
                                 (kind (cond ((eq status 'blocked) 'blocked)
                                             ((or (eq status 'busy) (my/crew--running-p thread)) 'busy)
                                             ((equal (alist-get 'outcome thread) "failed") 'failed)
                                             (buffer 'idle)
                                             (t 'paused)))
                                 (note (pcase kind
                                         ('busy "working") ('blocked "needs you")
                                         (_ (my/threads--age (alist-get 'updated thread)))))
                                 (row (my/threads--row
                                       1 (my/threads--icon kind)
                                       (propertize (or (alist-get 'title thread) "(untitled)")
                                                   'face (my/threads--title-face
                                                          kind 'normal
                                                          (and buffer (get-buffer-window buffer))))
                                       (propertize note 'face (my/threads--note-face kind)))))
                            (insert (propertize
                                     (if (and buffer (get-buffer-window buffer))
                                         (my/threads--shown row)
                                       row)
                                     'my/thread (if buffer (cons 'open buffer) (cons 'earlier thread))
                                     'my/thread-key id)))))
                       (insert-bot
                        ;; A bot's own row, then, unless folded, the threads it
                        ;; started.  INSERT-ROW draws the row given its icon and
                        ;; lead; SESSION-ID is the bot's.
                        (lambda (insert-row session-id)
                          (let* ((row-start (point))
                                 (slug (cdr (assoc session-id my/crew-bots)))
                                 (threads (and slug (cdr (assoc slug my/crew-threads))))
                                 (key (and threads (concat "bot:" slug)))
                                 (folded (and key (my/threads--folded-p key)))
                                 (running (seq-filter #'my/crew--running-p threads))
                                 ;; Folded, the chevron spins while a thread under it works.
                                 (lead (cond ((not key) nil)
                                             ((and folded running) (my/threads--icon 'busy))
                                             (folded (my/threads--icon 'folded))
                                             (t (my/threads--icon 'unfolded)))))
                            (funcall insert-row (my/threads--icon 'bot) lead)
                            (when key
                              (put-text-property row-start (point) 'my/thread-fold-head key)
                              (unless folded
                                (let* ((rest (seq-remove #'my/crew--running-p threads))
                                       (shown (seq-take rest my/crew-threads-per-bot))
                                       (hidden (- (length rest) (length shown))))
                                  (mapc insert-started running)
                                  (mapc insert-started shown)
                                  (when (> hidden 0)
                                    (insert (my/threads--row
                                             1 nil (propertize (format "%d earlier" hidden)
                                                               'face 'shadow))))))
                              (put-text-property row-start (point) 'my/thread-fold key))))))
                  (dolist (thread crew-open)
                    (funcall insert-bot (lambda (icon lead) (funcall insert-open thread icon lead))
                             (agent-shell-session-id :shell-buffer thread)))
                  (dolist (session crew-paused)
                    (funcall insert-bot (lambda (icon lead) (funcall insert-paused session icon lead))
                             (alist-get 'id session)))
                  (dolist (entry crew-earlier)
                    (funcall insert-bot (lambda (icon lead) (funcall insert-earlier entry icon lead))
                             (alist-get 'id (cdr entry))))))
              (my/threads--mark-fold section-start "crew"))))
        ;; Back to the same thread, or the same line when it's gone.
        (goto-char (point-min))
        (let ((match (and key (text-property-any (point-min) (point-max) 'my/thread-key key))))
          (if match
              (goto-char match)
            (forward-line (1- line))
            (unless (funcall at (point))
              (goto-char (or (text-property-not-all (point-min) (point-max) 'my/thread nil)
                             (point-min))))))
        (when window (set-window-point window (point)))
        ;; Redrawing replaces the text the row highlight sat on, so put it back.
        (when (bound-and-true-p hl-line-mode)
          (hl-line-highlight))))))

(defun my/threads--hold-width ()
  "Bring the sidebar back to `my/threads-width' when a layout change moved it."
  (when-let* ((window (my/threads--window))
              (delta (- my/threads-width (window-total-width window)))
              ((not (zerop delta)))
              ((not (one-window-p))))
    (with-current-buffer (window-buffer window)
      (let ((window-size-fixed nil))
        (window-preserve-size window t nil)
        (ignore-errors (window-resize window delta t))
        (window-preserve-size window t t)))))

(defun my/threads--tick ()
  (if (my/threads--window)
      (unless (active-minibuffer-window)
        (my/threads--hold-width)
        (ignore-errors (my/crew-reload))
        (ignore-errors (my/threads--render))
        (ignore-errors (my/welcome--render-if-shown))
        (my/threads--spin-maybe))
    (when my/threads-timer
      (cancel-timer my/threads-timer)
      (setq my/threads-timer nil))))

(defun my/threads--move (delta)
  (let ((pos (point)) found)
    (save-excursion
      (while (and (not found) (zerop (forward-line delta)) (not (eobp)))
        (when (get-text-property (point) 'my/thread)
          (setq found (point)))))
    (when found (goto-char found))))

(defun my/threads-sidebar-next () (interactive) (my/threads--move 1))
(defun my/threads-sidebar-prev () (interactive) (my/threads--move -1))

(defun my/threads-sidebar-open (&optional stay)
  "Open the thread at point.  With STAY, keep the cursor in the list."
  (interactive)
  (pcase (get-text-property (point) 'my/thread)
    (`(open . ,buffer)
     (if stay
         (progn (display-buffer buffer agent-shell-display-action)
                ;; Showing it may have moved to its tab, with a sidebar of its own.
                (when-let* ((sidebar (my/threads--window))) (select-window sidebar)))
       (my/threads--show buffer)))
    (`(,(or 'earlier 'paused) . ,session)
     (let ((default-directory (file-name-as-directory
                               (or (alist-get 'directory session) my/threads-root)))
           ;; A paused thread remembers its agent; the Earlier and Crew
           ;; lists come from OpenCode's history.
           (agent-shell-preferred-agent-config (or (alist-get 'agent session) 'opencode)))
       (agent-shell-resume-session (alist-get 'id session))
       (when-let* ((stay) (sidebar (my/threads--window))) (select-window sidebar))))
    (`(heading ,key) (my/threads--toggle-fold key))
    (_ (user-error "No thread on this line")))
  (my/threads--render))

(defun my/threads--toggle-fold (key)
  (setq my/threads-folded (if (my/threads--folded-p key)
                              (remove key my/threads-folded)
                            (cons key my/threads-folded)))
  (my/threads-save-state))

(defun my/threads--goto-fold-head (key)
  "Put the cursor on the heading or bot row that folds KEY."
  ;; Keys are strings, which `text-property-any' would compare by identity.
  (when-let* ((pos (let ((pos (point-min)) found)
                     (while (and pos (not found))
                       (if (equal (get-text-property pos 'my/thread-fold-head) key)
                           (setq found pos)
                         (setq pos (next-single-property-change pos 'my/thread-fold-head))))
                     found)))
    (goto-char pos)
    (when-let* ((window (my/threads--window))) (set-window-point window pos))))

(defun my/threads-sidebar-toggle-fold ()
  "Fold or unfold the section, or the bot's threads, around the cursor."
  (interactive)
  (let ((key (or (get-text-property (point) 'my/thread-fold)
                 (user-error "Nothing to fold here"))))
    (my/threads--toggle-fold key)
    (my/threads--render)
    (my/threads--goto-fold-head key)
    (when (bound-and-true-p hl-line-mode) (hl-line-highlight))))

(defun my/threads-sidebar-toggle-crew ()
  "Fold or unfold the Crew section."
  (interactive)
  (my/threads--toggle-fold "crew")
  (my/threads--render)
  (my/threads--goto-fold-head "crew"))

(defun my/threads-sidebar-fold-all ()
  "Fold every section and every bot."
  (interactive)
  (setq my/threads-folded
        (append '("open" "earlier" "crew")
                (mapcar (lambda (entry) (concat "bot:" (car entry))) my/crew-threads)))
  (my/threads-save-state)
  (my/threads--render))

(defun my/threads-sidebar-unfold-all ()
  "Unfold every section and every bot."
  (interactive)
  (setq my/threads-folded nil)
  (my/threads-save-state)
  (my/threads--render))

(defun my/threads-sidebar-peek () (interactive) (my/threads-sidebar-open t))

(defun my/threads-sidebar-close-thread ()
  "Close the open thread at point.  Its session stays in OpenCode's history."
  (interactive)
  (pcase (get-text-property (point) 'my/thread)
    (`(open . ,buffer)
     (when (y-or-n-p (format "Close \"%s\"? " (my/threads--title buffer)))
       (let ((kill-buffer-query-functions nil))
         (kill-buffer buffer))
       (my/threads--reload-earlier)
       (my/threads--render)))
    (`(paused . ,session)
     (setq my/threads-paused (delq session my/threads-paused))
     (my/threads-save-state)
     (my/threads--render))
    (_ (user-error "Only open and paused threads can be closed"))))

(defun my/threads-sidebar-new ()
  (interactive)
  (let ((default-directory (or my/threads-root default-directory)))
    (select-window (or (get-mru-window nil nil t) (selected-window)))
    (my/agent-new)))

(defun my/threads-sidebar-refresh ()
  "Reload the list, following the project of the most recent file window."
  (interactive)
  (when-let* ((window (seq-find (lambda (w)
                                  (not (with-current-buffer (window-buffer w)
                                         (derived-mode-p 'my/threads-mode 'agent-shell-mode))))
                                (window-list)))
              (root (with-current-buffer (window-buffer window) (my/threads--followed-root))))
    (setq my/threads-root root))
  (my/threads--reload-earlier)
  (my/threads--render))

(define-derived-mode my/threads-mode special-mode "Threads"
  "List of agent threads."
  (setq truncate-lines t
        window-size-fixed 'width        ; other windows resize, this one doesn't
        cursor-type nil
        mode-line-format nil)
  ;; No cursor: the whole row under it is highlighted instead, even while the
  ;; cursor is in another window.
  (setq-local evil-normal-state-cursor '(bar . 0)
              cursor-in-non-selected-windows nil
              hl-line-sticky-flag t)
  (display-line-numbers-mode -1)
  ;; One line per row, whatever `global-visual-line-mode' says.
  (visual-line-mode -1)
  (hl-line-mode 1))

(with-eval-after-load 'evil
  (evil-set-initial-state 'my/threads-mode 'normal)
  (evil-define-key 'normal my/threads-mode-map
    "j" #'my/threads-sidebar-next
    "k" #'my/threads-sidebar-prev
    (kbd "<down>") #'my/threads-sidebar-next
    (kbd "<up>") #'my/threads-sidebar-prev
    (kbd "RET") #'my/threads-sidebar-open
    (kbd "<return>") #'my/threads-sidebar-open
    "l" #'my/threads-sidebar-open
    "o" #'my/threads-sidebar-open
    "p" #'my/threads-sidebar-peek
    (kbd "TAB") #'my/threads-sidebar-toggle-fold
    (kbd "<tab>") #'my/threads-sidebar-toggle-fold
    "zM" #'my/threads-sidebar-fold-all
    "zR" #'my/threads-sidebar-unfold-all
    "zo" #'my/threads-sidebar-toggle-fold
    "zc" #'my/threads-sidebar-toggle-fold
    "n" #'my/threads-sidebar-new
    "za" #'my/threads-sidebar-toggle-fold
    "c" #'my/threads-sidebar-toggle-crew
    "d" #'my/threads-sidebar-close-thread
    "r" #'my/threads-sidebar-refresh
    "q" #'my/threads-sidebar-toggle))

(defvar my/threads-sidebar-wanted nil
  "Non-nil while the sidebar is switched on; it then shows in every tab.")

(defun my/threads-sidebar-toggle ()
  "Show the threads sidebar and go to it, or hide it."
  (interactive)
  (if-let* ((window (my/threads--window)))
      (progn (setq my/threads-sidebar-wanted nil)
             (delete-window window))
    (select-window (my/threads-sidebar-show))))

(defun my/threads-sidebar-show ()
  "Show the threads sidebar in this tab and return its window."
  (require 'agent-shell)
  (setq my/threads-sidebar-wanted t)
  (or
   (my/threads--window)
   (progn
     ;; Follow the project of the current buffer.  Outside one (a fresh Emacs
     ;; started from the Dock sits in ~), keep the project from last time.
     (setq my/threads-root (or (my/threads--followed-root)
                               (and (my/threads--root-ok-p my/threads-root) my/threads-root)
                               (my/threads--fallback-root)))
     (my/threads--reload-earlier)
     (with-current-buffer (get-buffer-create my/threads-buffer)
       (unless (derived-mode-p 'my/threads-mode) (my/threads-mode)))
     ;; The sidebar is made by splitting a window, and Emacs refuses when that
     ;; window can't get narrower: a width it was told to keep, or the wide
     ;; margins that centre a thread.  Let go of both; the margins come back
     ;; from `my/agent-fit-windows' once the layout changes.
     (walk-windows (lambda (w)
                     (window-preserve-size w t nil)
                     (when (window-parameter w 'my/agent-fitted)
                       (set-window-margins w 0 0)))
                   'no-minibuffer)
     (let ((window (or (display-buffer-in-side-window
			(get-buffer my/threads-buffer)
			`((side . left) (slot . 0) (window-width . ,my/threads-width)
                          (window-parameters (no-delete-other-windows . t))))
                       (progn (my/agent-fit-windows)
                              (user-error "No room for the threads sidebar")))))
       (window-preserve-size window t t)
       (my/threads--render)
       (unless my/threads-timer
         (setq my/threads-timer (run-with-timer 2 2 #'my/threads--tick)))
       window))))

;;; Welcome screen (SPC w) --------------------------------------------------------

;; What a fresh Emacs and a new tab open on, instead of *scratch*: the things
;; worth diving back into.  Every row opens with RET; the first nine are
;; numbered and open with their digit.
;;   Needs you     open threads waiting on a permission, or done and unseen
;;   Continue      open and paused threads, then earlier sessions of the project
;;   Crew          the bots, with how many threads each is working on
;;   Recent files, Projects
;;   j / k  move   RET / l  open   1-9  open that row   r  refresh
;;   n  new thread   f  find file   p  switch project   /  grep
;;   s  the *scratch* buffer          C-n  the threads sidebar, as anywhere
;; A thread opens in its own tab, so the welcome screen stays in the first one
;; (SPC w comes back to it); a file or project opens here.  The screen redraws
;; with the sidebar's 2-second tick while both are on screen.

(defconst my/welcome-buffer "*Welcome*")
(defvar my/welcome-width 76 "Columns of the welcome text, centred in its window.")
(defvar my/welcome-continue 6 "Most rows under Continue (open threads always show).")
(defvar my/welcome-crew 8 "Most rows under Crew.")
(defvar my/welcome-files 6 "Most rows under Recent files.")
(defvar my/welcome-projects 5 "Most rows under Projects.")

(defun my/welcome--greeting ()
  (let ((hour (decoded-time-hour (decode-time)))
        (name (car (split-string (if (string-empty-p (user-full-name))
                                     (user-login-name)
                                   (user-full-name))))))
    (format "%s, %s"
            (cond ((< hour 5) "Up late") ((< hour 12) "Good morning")
                  ((< hour 18) "Good afternoon") (t "Good evening"))
            (capitalize name))))

(defun my/welcome--heading (pad text)
  (insert "\n" pad (propertize (upcase text) 'face '(:inherit shadow :height 0.8 :weight bold))
          "\n"))

(defun my/welcome--row (pad number icon title note action &optional title-face note-face)
  "Insert a row: NUMBER, ICON, TITLE and, at the right edge, NOTE.
RET on it does ACTION; see `my/welcome-open'."
  (let* ((note (or note ""))
         (right (+ (length pad) my/welcome-width (- (length note)))))
    (insert (propertize
             (concat pad
                     (propertize (if number (format "%d" number) " ") 'face 'shadow)
                     "  " (or icon " ") "  "
                     (propertize (my/threads--fit title (- my/welcome-width 8 (length note)))
                                 'face (or title-face 'default))
                     (propertize " " 'display `(space :align-to ,right))
                     (propertize note 'face (or note-face 'shadow))
                     "\n")
             'my/welcome action
             'my/welcome-number number))))

(defun my/welcome--thread-kind (buffer)
  (let ((status (ignore-errors (agent-shell-status :shell-buffer buffer)))
        (unseen (buffer-local-value 'my/thread-unseen buffer)))
    (cond ((eq status 'blocked) 'blocked)
          ((eq status 'busy) 'busy)
          ((or (eq status 'failed) (eq unseen 'failed)) 'failed)
          ((eq unseen 'done) 'done))))

(defun my/welcome--kind-note (kind)
  (pcase kind
    ('blocked (cons "needs you" 'error)) ('failed (cons "failed" 'error))
    ('done (cons "done" 'success)) ('busy (cons "working" 'warning))
    (_ (cons "open" 'shadow))))

(defun my/welcome--files ()
  (let ((skip (list (expand-file-name my/var-dir) (expand-file-name package-user-dir))))
    (seq-take (seq-filter (lambda (file)
                            (and (not (file-remote-p file))
                                 (not (seq-some (lambda (dir) (string-prefix-p dir file)) skip))
                                 (file-exists-p file)))
                          (bound-and-true-p recentf-list))
              my/welcome-files)))

(defun my/welcome--projects ()
  (require 'project)
  (let ((roots (append (ignore-errors (project-known-project-roots))
                       (list my/threads-root my/threads-home))))
    (seq-take (seq-uniq (seq-filter #'my/threads--root-ok-p
                                    (mapcar (lambda (dir)
                                              (and dir (file-name-as-directory
                                                        (abbreviate-file-name dir))))
                                            roots)))
              my/welcome-projects)))

(defun my/welcome--render ()
  "Redraw the welcome screen, keeping the cursor on the same line."
  (when-let* ((buffer (get-buffer my/welcome-buffer)))
    (with-current-buffer buffer
      (let* ((window (get-buffer-window buffer))
             (columns (if window (window-body-width window) (frame-width)))
             (pad (make-string (max 2 (/ (- columns my/welcome-width) 2)) ?\s))
             (line (line-number-at-pos (if window (window-point window) (point))))
             (inhibit-read-only t)
             (number 0)
             (next (lambda () (and (< number 9) (setq number (1+ number)))))
             (all-open (if (fboundp 'agent-shell-buffers) (agent-shell-buffers)))
             (crew-p (lambda (b) (my/threads--crew-title-p (my/threads--title b))))
             (started-ids (my/crew--started-ids))
             (mine (seq-remove (lambda (b)
                                 (or (funcall crew-p b)
                                     (member (agent-shell-session-id :shell-buffer b)
                                             started-ids)))
                               all-open))
             (wants (seq-filter #'my/thread-attention all-open))
             (open-ids (if all-open (my/threads--open-ids)))
             (paused (seq-remove (lambda (s)
                                   (or (member (alist-get 'id s) open-ids)
                                       (my/threads--crew-title-p (alist-get 'title s))))
                                 my/threads-paused))
             (paused-ids (mapcar (lambda (s) (alist-get 'id s)) my/threads-paused))
             (earlier (seq-remove (lambda (entry)
                                    (or (my/threads--crew-title-p (car entry))
                                        (member (alist-get 'id (cdr entry)) open-ids)
                                        (member (alist-get 'id (cdr entry)) paused-ids)))
                                  my/threads-earlier))
             (bots (seq-take (my/crew--bot-entries nil) my/welcome-crew))
             (working (seq-reduce (lambda (n entry)
                                    (+ n (seq-count #'my/crew--running-p (cdr entry))))
                                  my/crew-threads 0))
             (files (my/welcome--files))
             (projects (my/welcome--projects)))
        (erase-buffer)
        ;; Header: a greeting, the date, and the state of things in one line.
        (insert "\n\n" pad
                (propertize (my/welcome--greeting) 'face '(:weight bold :height 1.4))
                (let ((date (format-time-string "%A %-e %B")))
                  (concat (propertize " " 'display
                                      `(space :align-to ,(+ (length pad) my/welcome-width
                                                            (- (length date)))))
                          (propertize date 'face 'shadow)))
                "\n" pad
                (propertize
                 (string-join
                  (delq nil
                        (list (abbreviate-file-name (or my/threads-root "~"))
                              (and all-open (format "%d open" (length all-open)))
                              (and wants (format "%d need you" (length wants)))
                              (and (> working 0) (format "%d crew working" working))))
                  "  ·  ")
                 'face 'shadow)
                "\n")
        (when wants
          (my/welcome--heading pad "Needs you")
          (dolist (buffer wants)
            (let ((kind (my/welcome--thread-kind buffer)))
              (my/welcome--row pad (funcall next) (my/threads--icon kind)
                               (my/threads--plain-title (my/threads--title buffer))
                               (car (my/welcome--kind-note kind)) (cons 'open buffer)
                               'bold (cdr (my/welcome--kind-note kind))))))
        (let* ((open (seq-remove (lambda (b) (memq b wants)) mine))
               (room (max 0 (- my/welcome-continue (length open))))
               (paused (seq-take paused room))
               (earlier (seq-take earlier (max 0 (- room (length paused))))))
          (when (or open paused earlier)
            (my/welcome--heading pad "Continue")
            (dolist (buffer open)
              (let ((kind (my/welcome--thread-kind buffer)))
                (my/welcome--row pad (funcall next) (my/threads--icon kind)
                                 (my/threads--plain-title (my/threads--title buffer))
                                 (car (my/welcome--kind-note kind)) (cons 'open buffer)
                                 nil (cdr (my/welcome--kind-note kind)))))
            (dolist (session paused)
              (my/welcome--row pad (funcall next) (my/threads--icon 'paused)
                               (my/threads--plain-title (alist-get 'title session))
                               "paused" (cons 'paused session)))
            (dolist (entry earlier)
              (my/welcome--row pad (funcall next) (my/threads--icon nil)
                               (my/threads--plain-title (car entry))
                               (my/threads--age (alist-get 'updated (cdr entry)))
                               (cons 'earlier (cdr entry))))))
        (when bots
          (my/welcome--heading pad "Crew")
          (dolist (entry bots)
            (let* ((session (cdr entry))
                   (buffer (seq-find (lambda (b) (equal (agent-shell-session-id :shell-buffer b)
                                                        (alist-get 'id session)))
                                     all-open))
                   (running (seq-count #'my/crew--running-p
                                       (cdr (assoc (alist-get 'bot session) my/crew-threads))))
                   (kind (cond (buffer (my/welcome--thread-kind buffer))
                               ((> running 0) 'busy)))
                   (note (cond ((memq kind '(blocked failed done))
                                (car (my/welcome--kind-note kind)))
                               ((> running 0) (format "%d working" running))
                               (t (my/threads--age (alist-get 'updated session))))))
              (my/welcome--row pad (funcall next) (my/threads--icon (or kind 'paused))
                               (my/threads--plain-title (car entry)) note
                               (if buffer (cons 'open buffer) (cons 'earlier session))
                               nil (cdr (my/welcome--kind-note kind))))))
        (when files
          (my/welcome--heading pad "Recent files")
          (dolist (file files)
            (my/welcome--row pad (funcall next)
                             (if (fboundp 'nerd-icons-icon-for-file)
                                 (nerd-icons-icon-for-file file)
                               "·")
                             (file-name-nondirectory file)
                             (my/threads--fit (abbreviate-file-name (file-name-directory file)) 30)
                             (cons 'file file))))
        (when projects
          (my/welcome--heading pad "Projects")
          (dolist (root projects)
            (my/welcome--row pad (funcall next)
                             (if (fboundp 'nerd-icons-codicon)
                                 (nerd-icons-codicon "nf-cod-folder" :face 'shadow)
                               "·")
                             (file-name-nondirectory (directory-file-name root))
                             (my/threads--fit (abbreviate-file-name root) 30)
                             (cons 'project root))))
        (insert "\n\n" pad
                (propertize "n new thread   f find file   p project   / grep   "
                            'face 'shadow)
                (propertize "C-n threads   r refresh   s scratch" 'face 'shadow)
                "\n")
        (goto-char (point-min))
        (forward-line (1- line))
        (unless (get-text-property (point) 'my/welcome)
          (goto-char (or (text-property-not-all (point) (point-max) 'my/welcome nil)
                         (text-property-not-all (point-min) (point-max) 'my/welcome nil)
                         (point-min))))
        (when window (set-window-point window (point)))
        (when (bound-and-true-p hl-line-mode) (hl-line-highlight))))))

(defun my/welcome--render-if-shown (&rest _)
  (when (get-buffer-window my/welcome-buffer t)
    (my/welcome--render)))

(defun my/welcome-get-buffer ()
  "The welcome buffer, freshly drawn.  `initial-buffer-choice' calls this."
  (require 'agent-shell)
  (unless my/threads-root (my/threads-load-state))
  (unless my/threads-earlier (ignore-errors (my/threads--reload-earlier)))
  (with-current-buffer (get-buffer-create my/welcome-buffer)
    (unless (derived-mode-p 'my/welcome-mode) (my/welcome-mode))
    (setq default-directory (file-name-as-directory (or my/threads-root "~/")))
    (my/welcome--render)
    (current-buffer)))

(defun my/welcome ()
  "Go to the welcome screen's tab, or open it in a new one."
  (interactive)
  (my/tab-show (my/welcome-get-buffer))
  (my/welcome--render))

(defun my/welcome-refresh ()
  (interactive)
  (ignore-errors (my/threads--reload-earlier))
  (ignore-errors (recentf-cleanup))
  (my/welcome--render))

(defun my/welcome-open (&optional number)
  "Open the row at point, or the row numbered NUMBER."
  (interactive)
  (let* ((pos (if number
                  (let ((pos (point-min)) found)
                    (while (and pos (not found))
                      (if (eql (get-text-property pos 'my/welcome-number) number)
                          (setq found pos)
                        (setq pos (next-single-property-change pos 'my/welcome-number))))
                    (or found (user-error "No row %d" number)))
                (point)))
         (action (get-text-property pos 'my/welcome)))
    (pcase action
      (`(open . ,buffer) (my/threads--show buffer))
      (`(,(or 'earlier 'paused) . ,session)
       (let ((default-directory (file-name-as-directory
                                 (or (alist-get 'directory session) my/threads-root)))
             (agent-shell-preferred-agent-config (or (alist-get 'agent session) 'opencode)))
         (agent-shell-resume-session (alist-get 'id session))))
      (`(file . ,file) (find-file file))
      (`(project . ,root)
       (let ((default-directory (expand-file-name root)))
         (setq my/threads-root default-directory)
         (my/find-files)))
      (_ (user-error "Nothing to open on this line")))))

(defun my/welcome--move (delta)
  (let (found)
    (save-excursion
      (while (and (not found) (zerop (forward-line delta)) (not (eobp)))
        (when (get-text-property (point) 'my/welcome) (setq found (point)))))
    (when found (goto-char found))))

(defun my/welcome-next () (interactive) (my/welcome--move 1))
(defun my/welcome-prev () (interactive) (my/welcome--move -1))

(defun my/welcome-new-thread ()
  (interactive)
  (let ((default-directory (file-name-as-directory (or my/threads-root default-directory))))
    (my/agent-new)))

(defun my/welcome-scratch () (interactive) (switch-to-buffer (get-scratch-buffer-create)))

(define-derived-mode my/welcome-mode special-mode "Welcome"
  "Things to dive back into."
  (setq truncate-lines t
        cursor-type 'box)
  (setq-local evil-normal-state-cursor 'box
              line-spacing 0.25)
  (display-line-numbers-mode -1)
  (hl-line-mode 1)
  (face-remap-add-relative 'hl-line 'my/sidebar-current-face)
  ;; Stay centred when the sidebar opens or the frame changes size.
  (add-hook 'window-size-change-functions #'my/welcome--render-if-shown nil t))

(with-eval-after-load 'evil
  (evil-set-initial-state 'my/welcome-mode 'normal)
  (evil-define-key 'normal my/welcome-mode-map
    "j" #'my/welcome-next  "k" #'my/welcome-prev
    (kbd "<down>") #'my/welcome-next  (kbd "<up>") #'my/welcome-prev
    (kbd "RET") #'my/welcome-open  (kbd "<return>") #'my/welcome-open  "l" #'my/welcome-open
    "r" #'my/welcome-refresh
    "n" #'my/welcome-new-thread
    "f" #'my/find-files
    "p" #'project-switch-project
    "/" #'consult-ripgrep
    "s" #'my/welcome-scratch)
  (dotimes (i 9)
    (let ((n (1+ i)))
      (evil-define-key 'normal my/welcome-mode-map (number-to-string n)
        (lambda () (interactive) (my/welcome-open n))))))

(unless noninteractive
  (setq initial-buffer-choice #'my/welcome-get-buffer))

;;; Tabs (H / L) ------------------------------------------------------------------

;; One tab per piece of work, as in a browser: every thread opens in a tab of
;; its own, and so do web pages.  The embedded browser keeps one "Browser" tab;
;; its pages are tabs inside it (Cmd-t).  Asking for a thread or page that
;; already has a tab goes to that tab, and closing a thread closes its tab.
;;   H / L          the tab on the left / right (Cmd-{ / Cmd-} too, also from
;;                  inside the browser)
;;   SPC t n / t c  new tab, on the welcome screen / close this tab
;;   SPC t m        pick a tab by name
;;   C-.            in a thread's tab: back to the tab you came from
;;   SPC q          close what the tab shows, and the tab with it (a thread
;;                  keeps running in the sidebar)
;; A tab is named after what it shows, with an icon.  A thread's tab has a dot
;; while it works (yellow), waits on you (red), or finished while you were
;; elsewhere (green).  The sidebar, when on, shows in every tab.

(defvar my/tab-max-width 30 "Longest tab name, in characters.")

(defun my/tab--main-window ()
  "The window a tab is about: not the sidebar, not a thread's input."
  (let ((windows (seq-remove (lambda (w) (or (window-parameter w 'window-side)
                                             (window-parameter w 'my/agent-input-for)))
                             (window-list nil 'no-minibuffer))))
    (if (memq (selected-window) windows) (selected-window) (car windows))))

(defun my/tab--label (buffer)
  (with-current-buffer buffer
    (cond ((derived-mode-p 'agent-shell-mode)
           (my/threads--plain-title (my/threads--title buffer)))
          ((derived-mode-p 'my/welcome-mode) "Home")
          ((equal (buffer-name) "*Appine Window*") "Browser")
          ((derived-mode-p 'eww-mode)
           (let ((title (plist-get (bound-and-true-p eww-data) :title)))
             (if (and title (not (string-blank-p title))) title "Web")))
          ((derived-mode-p 'magit-mode)
           (concat "git · " (file-name-nondirectory (directory-file-name default-directory))))
          ((derived-mode-p 'dired-mode)
           (file-name-nondirectory (directory-file-name default-directory)))
          (buffer-file-name (file-name-nondirectory buffer-file-name))
          (t (string-trim (buffer-name) "[ *]+" "[ *]+")))))

(defvar my/tab-icon-family "JetBrainsMono Nerd Font Propo"
  "Font for the icons in tabs.  The default Nerd Font draws an icon wider than
the space it takes, so the spacing after it cut its right side off; the
proportional variant gives every icon its full width.")

(defvar my/tab--propo-available 'unknown)
(defun my/tab--propo-available-p ()
  "Whether `my/tab-icon-family' is installed.  Asked once: listing the
fonts is slow, and tabs and the sidebar ask on every redraw."
  (when (eq my/tab--propo-available 'unknown)
    (setq my/tab--propo-available
          (and (display-graphic-p) (member my/tab-icon-family (font-family-list)) t)))
  my/tab--propo-available)

(defun my/tab--propo (icon)
  "ICON drawn in `my/tab-icon-family', when that font is installed."
  (if (and icon (my/tab--propo-available-p))
      (let ((icon (copy-sequence icon)))
        (add-face-text-property 0 (length icon) `(:family ,my/tab-icon-family) nil icon)
        icon)
    icon))

(defun my/tab--icon (buffer)
  (my/tab--propo (my/tab--icon-1 buffer)))

(defun my/tab--icon-1 (buffer)
  (when (fboundp 'nerd-icons-codicon)
    (with-current-buffer buffer
      (cond ((derived-mode-p 'agent-shell-mode)
             (nerd-icons-codicon (if (my/threads--crew-title-p (my/threads--title buffer))
                                     "nf-cod-hubot"
                                   "nf-cod-comment_discussion")))
            ((derived-mode-p 'my/welcome-mode) (nerd-icons-codicon "nf-cod-home"))
            ((or (equal (buffer-name) "*Appine Window*") (derived-mode-p 'eww-mode))
             (nerd-icons-codicon "nf-cod-globe"))
            ((derived-mode-p 'magit-mode) (nerd-icons-codicon "nf-cod-source_control"))
            ((derived-mode-p 'dired-mode) (nerd-icons-codicon "nf-cod-folder"))
            (buffer-file-name (nerd-icons-icon-for-file buffer-file-name))
            (t (let ((icon (nerd-icons-icon-for-mode major-mode)))
                 ;; Modes without an icon get their name back instead.
                 (if (and (stringp icon) (= (length icon) 1)) icon
                   (nerd-icons-codicon "nf-cod-file"))))))))

(defun my/tab--dot (buffer)
  (when (with-current-buffer buffer (derived-mode-p 'agent-shell-mode))
    (when-let* ((kind (my/welcome--thread-kind buffer)))
      (let ((face (pcase kind
                    ('busy 'warning)
                    ((or 'blocked 'failed) 'error)
                    (_ 'success))))
        (if (fboundp 'nerd-icons-codicon)
            (my/tab--propo (nerd-icons-codicon "nf-cod-circle_filled" :face face
                                               :height 0.75 :v-adjust 0.1))
          (propertize "●" 'face face))))))

;; The name carries its buffer as a text property, so the bar can show the
;; icon and state of tabs that aren't current, and their latest title.
(defun my/tab-name ()
  (if-let* ((window (my/tab--main-window))
            (buffer (window-buffer window)))
      (propertize (or (ignore-errors (my/tab--label buffer)) (buffer-name buffer))
                  'my/tab-buffer buffer)
    (buffer-name)))

(defun my/tab--buffer (tab)
  (let ((buffer (get-text-property 0 'my/tab-buffer (or (alist-get 'name tab) ""))))
    (and (buffer-live-p buffer) buffer)))

(defvar my/tab-padding 14 "Pixels between a tab's edge and its contents.")
(defvar my/tab-icon-gap 8 "Pixels between a tab's icon and its name.")

(defun my/tab--space (pixels)
  (propertize " " 'display `(space :width (,pixels))))

;; A tab: padding, icon, name, the thread's state dot, padding.  Two inactive
;; tabs side by side get a thin divider between them, centred in the padding;
;; next to the current tab, whose own surface marks its edges, it is left out.
(defun my/tab-format (tab i)
  (let* ((current (eq (car tab) 'current-tab))
         (previous (and (> i 1) (nth (- i 2) (funcall tab-bar-tabs-function))))
         (divider (and previous (not current) (not (eq (car previous) 'current-tab))))
         (name (or (alist-get 'name tab) ""))
         (buffer (my/tab--buffer tab))
         (label (or (and buffer (not (alist-get 'explicit-name tab))
                         (ignore-errors (my/tab--label buffer)))
                    name))
         (icon (and buffer (ignore-errors (my/tab--icon buffer))))
         (dot (and buffer (ignore-errors (my/tab--dot buffer))))
         (body (concat (my/tab--space my/tab-padding)
                       (when icon
                         (when current
                           (setq icon (copy-sequence icon))
                           (add-face-text-property 0 (length icon) 'my/tab-icon-face nil icon))
                         (concat icon (my/tab--space my/tab-icon-gap)))
                       (my/threads--fit (substring-no-properties label) my/tab-max-width)
                       (when dot (concat (my/tab--space 7) dot))
                       (my/tab--space my/tab-padding))))
    (add-face-text-property 0 (length body) (if current 'tab-bar-tab 'tab-bar-tab-inactive)
                            t body)
    (concat (if divider
                (propertize " " 'display '(space :width (1)) 'face 'my/tab-divider-face)
              (my/tab--space 1))
            (propertize body 'mouse-face 'tab-bar-tab-highlight))))

(defun my/tab-bar-margin ()
  `((my/margin menu-item ,(my/tab--space 6) ignore)))

;; The rest of the bar takes the face of whatever comes last, which made the
;; current tab's surface and accent line run to the right edge when it was
;; the last tab.  This ends the bar in its own face.
(defun my/tab-bar-end ()
  `((my/end menu-item ,(propertize (my/tab--space 1) 'face 'tab-bar) ignore)))

(setq tab-bar-show t
      ;; A small margin before the first tab; tabs draw their own spacing.
      tab-bar-format '(my/tab-bar-margin tab-bar-format-tabs my/tab-bar-end)
      tab-bar-separator ""
      tab-bar-close-button-show nil
      tab-bar-new-button-show nil
      tab-bar-tab-hints nil
      tab-bar-auto-width nil              ; each tab as wide as its name
      tab-bar-new-tab-to 'right
      tab-bar-tab-name-function #'my/tab-name
      tab-bar-tab-name-format-function #'my/tab-format)
(tab-bar-mode 1)

(defun my/tab--leave-side-window ()
  "Select a main window: a tab made from the sidebar, or from a thread's
input, would carry that window's settings into the new tab."
  (when (or (window-minibuffer-p)
            (window-parameter nil 'window-side)
            (window-parameter nil 'my/agent-input-for))
    (when-let* ((window (my/tab--main-window))) (select-window window))))

(defun my/display-buffer-in-tab (buffer alist)
  "`display-buffer-in-tab', made from a main window.  A display action.
The tab that already belongs to BUFFER is found by its name's buffer first:
Emacs looks for it by the buffer names it saved when the tab was left, so a
thread renamed since then (its title came in later) would get a second tab."
  (my/tab--leave-side-window)
  (or (when-let* ((index (seq-position (funcall tab-bar-tabs-function) buffer
                                       (lambda (tab buffer) (eq (my/tab--buffer tab) buffer)))))
        (tab-bar-select-tab (1+ index))
        (when-let* ((window (get-buffer-window buffer)))
          (select-window window)))
      (display-buffer-in-tab buffer alist)))

(defun my/tab-show (buffer)
  "Go to the tab showing BUFFER, or open a tab for it."
  (when-let* ((window (display-buffer buffer '((display-buffer-reuse-window
                                                my/display-buffer-in-tab)
                                               (reusable-frames . visible)))))
    (select-window window)))

(defun my/tab-new ()
  "Open a new tab, for the caller to fill."
  (my/tab--leave-side-window)
  (let ((tab-bar-new-tab-choice #'get-scratch-buffer-create))
    (tab-bar-new-tab)))

(defun my/tab--sync-sidebar (&rest _)
  "Show the sidebar in this tab when it's on, hide it when it's off."
  (if my/threads-sidebar-wanted
      (unless (my/threads--window)
        (save-selected-window (ignore-errors (my/threads-sidebar-show))))
    (when-let* ((window (my/threads--window)))
      (ignore-errors (delete-window window)))))
(add-hook 'tab-bar-tab-post-open-functions #'my/tab--sync-sidebar)
(add-hook 'tab-bar-tab-post-select-functions #'my/tab--sync-sidebar)

(defun my/tab--close-for (buffer)
  "Close the tabs that are about BUFFER, keeping at least one tab."
  (let ((i 0) doomed)
    (dolist (tab (funcall tab-bar-tabs-function))
      (setq i (1+ i))
      (when (eq (my/tab--buffer tab) buffer) (push i doomed)))
    ;; Highest first, so the numbers of the others stay right.
    (dolist (n doomed)
      (when (> (length (funcall tab-bar-tabs-function)) 1)
        (ignore-errors (tab-bar-close-tab n))))))

(add-hook 'agent-shell-mode-hook
          (lambda ()
            (add-hook 'kill-buffer-hook
                      (lambda () (ignore-errors (my/tab--close-for (current-buffer))))
                      nil t)))

(global-set-key (kbd "s-{") #'tab-bar-switch-to-prev-tab)
(global-set-key (kbd "s-}") #'tab-bar-switch-to-next-tab)
(with-eval-after-load 'appine
  (define-key appine-active-map (kbd "s-{") #'tab-bar-switch-to-prev-tab)
  (define-key appine-active-map (kbd "s-}") #'tab-bar-switch-to-next-tab))

;;; Polish ----------------------------------------------------------------------

;; Decisions, so they can be argued with:
;; - Secondary text is a mix of the theme's text and background colours at
;;   about 5:1 contrast (the theme's own was 2.3:1), so ages, notes and tool
;;   details are readable.
;; - Replies use the theme's syntax colours for structure: headings, bold
;;   lead-ins, list markers, inline code and table headers each have one.
;; - A reply is capped at `my/agent-measure' columns and centred, and keeps at
;;   least `my/agent-min-margin' columns on each side, sidebar open or not.
;; - The sidebar sits on a darker surface than the chat, with quiet labels.

(defvar my/agent-measure 120 "Widest a thread's text gets, in columns.")
(defvar my/agent-min-margin 6
  "Columns kept empty on each side of a thread's text and input, at least.")
;; Every colour below is worked out from the active theme, so SPC t h (pick a
;; theme) recolours the chat, the sidebar and the tables together.  Accents come
;; from the theme's own syntax colours; neutrals are mixes of its text and
;; background colours.
(defvar my/ui-secondary nil "Colour of secondary text: ages, labels, tool details.")
(defvar my/ui-accent nil "Colour of what is current or selected (the theme's blue).")
(defvar my/ui-crew nil "Colour of the crew bots (the theme's violet).")
(defvar my/ui-dark nil "Non-nil when the theme is dark.")

(defun my/ui-blend (from to amount)
  "The colour AMOUNT of the way from colour FROM to colour TO, as #rrggbb."
  (let ((a (color-name-to-rgb from))
        (b (color-name-to-rgb to)))
    (if (and a b)
        (apply #'color-rgb-to-hex
               (append (cl-mapcar (lambda (x y) (+ x (* amount (- y x)))) a b) '(2)))
      from)))

(defun my/ui-luminance (color)
  (let ((rgb (color-name-to-rgb color)))
    (if (not rgb) 0.5
      (apply #'+ (cl-mapcar (lambda (c w)
                              (* w (if (<= c 0.03928) (/ c 12.92) (expt (/ (+ c 0.055) 1.055) 2.4))))
                            rgb '(0.2126 0.7152 0.0722))))))

(defun my/ui-contrast (a b)
  "The WCAG contrast ratio between colours A and B."
  (let ((la (my/ui-luminance a)) (lb (my/ui-luminance b)))
    (/ (+ (max la lb) 0.05) (+ (min la lb) 0.05))))

(defun my/ui-readable (color surface fg &optional ratio)
  "COLOR, moved toward FG until it reaches RATIO (default 4.5) on SURFACE."
  (let ((ratio (or ratio 4.5)) (amount 0.0) (result color))
    (while (and (< (my/ui-contrast result surface) ratio) (< amount 1.0))
      (setq amount (+ amount 0.1)
            result (my/ui-blend color fg amount)))
    result))

(defun my/ui-palette (name fallback-face)
  "The theme's colour NAME (a doom theme's palette), or FALLBACK-FACE's."
  (or (and (fboundp 'doom-color) (ignore-errors (doom-color name)))
      (my/ui-color fallback-face)))

(defun my/ui-color (face)
  "The theme's foreground for FACE, or the normal text colour."
  (let ((color (face-attribute face :foreground nil t)))
    (if (stringp color) color (face-attribute 'default :foreground))))

(defface my/sidebar-face nil "Surface of the threads sidebar.")
(defface my/sidebar-current-face nil "Row under the cursor in the threads sidebar.")
(defface my/sidebar-shown-face nil "The thread shown in the chat pane, in the sidebar.")
(defface my/sidebar-heading-face nil "Section headings and counts in the sidebar.")
(defface my/sidebar-heading-open-face nil "The Open heading: open work, in the accent.")
(defface my/sidebar-heading-crew-face nil "The Crew heading, in the crew's colour.")
(defface my/sidebar-accent-face nil "The title of the thread on screen.")
(defface my/sidebar-thread-icon-face nil "The icon of an open thread at rest.")
(defface my/sidebar-bot-icon-face nil "The robot of a crew bot.")
(defface my/agent-header-face nil "Top bar of a thread.")
(defface my/tab-divider-face nil "The thin line between two inactive tabs.")
(defface my/tab-icon-face nil "The icon of the current tab.")
(defface my/agent-input-face nil "The band behind a thread's prompt.")

(defun my/ui-faces (&rest _)
  (let* ((fg (face-attribute 'default :foreground))
         (bg (face-attribute 'default :background))
         (dark (< (apply #'+ (or (color-name-to-rgb bg) '(0 0 0))) 1.5))
         ;; Surfaces a step darker than the background; a light theme needs
         ;; a much smaller step to read as the same thing.
         (edge "#000000")
         (step (if dark 1.0 0.3))
         (secondary (my/ui-blend fg bg 0.32))       ; about 5:1 on the background
         (blue (my/ui-color 'font-lock-keyword-face))
         (magenta (my/ui-color 'font-lock-function-name-face))
         (yellow (my/ui-color 'font-lock-type-face))
         (violet (my/ui-color 'font-lock-constant-face))
         (green (my/ui-color 'font-lock-string-face))
         ;; Roles for the sidebar and tabs.  Accent marks what is current or
         ;; selected; crew marks the bots.  Both come from the theme's palette
         ;; and are nudged until they read on the sidebar's surface.
         (surface (my/ui-blend bg edge (* step 0.18)))
         (accent (my/ui-readable (my/ui-palette 'blue 'font-lock-variable-name-face) surface fg))
         (crew (my/ui-readable (my/ui-palette 'violet 'font-lock-constant-face) surface fg)))
    (setq my/ui-secondary secondary
          my/ui-accent accent
          my/ui-crew crew
          my/ui-dark dark)
    (set-face-attribute 'shadow nil :foreground secondary)
    ;; The sidebar sits a step darker than the chat.
    ;; It uses the UI's sans font, like the tabs.
    (set-face-attribute 'my/sidebar-face nil :background (my/ui-blend bg edge (* step 0.18))
                        :family (face-attribute 'variable-pitch :family)
                        :height (round (* 0.9 (face-attribute 'default :height))))
    (set-face-attribute 'my/sidebar-heading-face nil :foreground secondary
                        :weight 'semi-bold :height 0.8)
    ;; Open work and the crew are told apart by colour, history stays neutral.
    (set-face-attribute 'my/sidebar-heading-open-face nil :inherit 'my/sidebar-heading-face
                        :foreground accent)
    (set-face-attribute 'my/sidebar-heading-crew-face nil :inherit 'my/sidebar-heading-face
                        :foreground crew)
    (set-face-attribute 'my/sidebar-accent-face nil :foreground accent)
    (set-face-attribute 'my/sidebar-thread-icon-face nil
                        :foreground (my/ui-readable (my/ui-blend accent surface 0.3) surface fg 3.0))
    (set-face-attribute 'my/sidebar-bot-icon-face nil
                        :foreground (my/ui-readable (my/ui-blend crew surface 0.25) surface fg 3.0))
    (when (boundp 'my/threads--px-cache) (clrhash my/threads--px-cache))
    ;; The row under the cursor: a clear band.  The thread on screen in the
    ;; chat pane takes the page's own surface, as the current tab does.
    ;; The selection band is a tint of the accent rather than a grey step.
    (set-face-attribute 'my/sidebar-current-face nil
                        :background (my/ui-blend surface accent (if dark 0.25 0.14))
                        :extend t)
    (set-face-attribute 'my/sidebar-shown-face nil :foreground 'unspecified :weight 'unspecified
                        :background bg :extend t)
    ;; Tabs: the bar shares the sidebar's darker surface and the UI's sans
    ;; font.  The current tab takes the page's own surface, so it reads as the
    ;; top of what's below, with an accent line over it and an accent icon.
    ;; Inactive tabs sit on the bar with thin dividers between them.  Height
    ;; comes from box lines in each surface's own colour (Emacs 31 rejects a
    ;; zero side width, and 1 in the same colour looks the same); the spacing
    ;; inside and between tabs is drawn by `my/tab-format'.
    (when-let* (((color-name-to-rgb bg))      ; a terminal may have no colours to mix
                (bar (my/ui-blend bg edge (* step 0.18))))
      (set-face-attribute 'tab-bar nil :inherit nil
                          :family (face-attribute 'variable-pitch :family)
                          :height (round (* 0.9 (face-attribute 'default :height)))
                          :weight 'normal :background bar :foreground secondary
                          :box `(:line-width (1 . 7) :color ,bar))
      (set-face-attribute 'tab-bar-tab nil :inherit 'tab-bar :background bg :foreground fg
                          :weight 'semi-bold :overline accent
                          :box `(:line-width (1 . 7) :color ,bg))
      (set-face-attribute 'tab-bar-tab-inactive nil :inherit 'tab-bar :background bar
                          :foreground secondary :weight 'normal :overline nil
                          :box `(:line-width (1 . 7) :color ,bar))
      (set-face-attribute 'tab-bar-tab-highlight nil :background (my/ui-blend bar fg 0.07)
                          :foreground fg :box nil)
      (set-face-attribute 'my/tab-divider-face nil :background (my/ui-blend bar fg 0.2))
      (set-face-attribute 'my/tab-icon-face nil :foreground accent))
    ;; The prompt sits on a band a step away from the chat's surface.
    (set-face-attribute 'my/agent-input-face nil :background (my/ui-blend bg fg 0.075)
                        :extend t)
    ;; The top bar shares the chat's surface, with a little air around the line.
    (set-face-attribute 'my/agent-header-face nil :background bg :foreground fg
                        :box `(:line-width (1 . 14) :color ,bg))
    (when (facep 'agent-shell-secondary)
      (set-face-attribute 'agent-shell-secondary nil
                          :inherit nil :foreground secondary :slant 'normal)
      ;; Headings step down in size and each level has its own colour.
      (pcase-dolist (`(,face ,height ,color)
                     `((agent-shell-markdown-header-1 1.3 ,blue)
                       (agent-shell-markdown-header-2 1.15 ,magenta)
                       (agent-shell-markdown-header-3 1.0 ,violet)
                       (agent-shell-markdown-header-4 1.0 ,violet)))
        (when (facep face)
          (set-face-attribute face nil :inherit nil :foreground color
                              :weight 'bold :height height)))
      ;; Bold text is what replies use for lead-ins ("Goal:", "Next step:"),
      ;; so it carries a warm accent and the page gets some structure.
      (set-face-attribute 'agent-shell-markdown-bold nil
                          :inherit nil :weight 'bold :foreground yellow)
      (when (facep 'agent-shell-markdown-list-marker)
        (set-face-attribute 'agent-shell-markdown-list-marker nil
                            :inherit nil :foreground blue :weight 'bold))
      ;; Inline code: the theme's string colour on a slightly darker patch.
      ;; Code faces name the monospaced family so they stay aligned if a
      ;; thread is switched to the proportional font.
      (set-face-attribute 'agent-shell-markdown-inline-code nil
                          :inherit 'fixed-pitch :foreground green
                          :background (my/ui-blend bg edge (* step 0.14)) :height 'unspecified)
      (dolist (face '(agent-shell-markdown-source-block agent-shell-markdown-source-block-language
                      agent-shell-markdown-table agent-shell-markdown-table-header
                      agent-shell-markdown-table-border agent-shell-markdown-table-zebra))
        (when (facep face)
          (set-face-attribute face nil :family (face-attribute 'fixed-pitch :family)
                              :height 'unspecified)))
      (set-face-attribute 'agent-shell-markdown-source-block nil
                          :background (my/ui-blend bg edge (* step 0.14)))
      (set-face-attribute 'agent-shell-markdown-source-block-language nil
                          :inherit nil :foreground yellow :slant 'normal :weight 'normal)
      ;; Top bar: the title carries it; the agent mode takes an accent, the
      ;; rest is secondary.  The context meter keeps its own state colour.
      (set-face-attribute 'agent-shell-buffer-name nil
                          :inherit nil :foreground fg :weight 'bold)
      (dolist (face '(agent-shell-model agent-shell-session-title agent-shell-session-directory
                      agent-shell-thought-level agent-shell-session-id))
        (set-face-attribute face nil :foreground secondary :weight 'normal))
      (set-face-attribute 'agent-shell-session-mode nil :foreground magenta :weight 'normal)
      ;; Tables: coloured headers, a faint band on alternate rows, quiet rules.
      (set-face-attribute 'agent-shell-markdown-table-header nil
                          :inherit 'agent-shell-markdown-table :foreground blue :weight 'bold)
      (set-face-attribute 'agent-shell-markdown-table-zebra nil
                          :inherit 'agent-shell-markdown-table
                          :background (my/ui-blend bg fg 0.045)
                          :foreground 'unspecified :weight 'normal)
      (set-face-attribute 'agent-shell-markdown-table-border nil
                          :inherit 'agent-shell-markdown-table
                          :foreground (my/ui-blend bg fg 0.22))
      ;; Quotes: readable grey italics behind an accent bar.
      (set-face-attribute 'agent-shell-markdown-blockquote nil
                          :inherit nil :foreground (my/ui-blend fg magenta 0.35) :slant 'italic)
      ;; "Me" and the agent's name are small labels in two accents.
      (when (facep 'agent-shell-chat-me-label)
        (set-face-attribute 'agent-shell-chat-me-label nil
                            :inherit nil :inverse-video nil :box nil :weight 'bold
                            :height 0.85 :foreground blue)
        (set-face-attribute 'agent-shell-chat-agent-label nil
                            :inherit nil :inverse-video nil :box nil :weight 'bold
                            :height 0.85 :foreground magenta)))))
(my/ui-faces)

(defun my/ui-theme-changed (&rest _)
  "Recolour everything for the new theme, including the top bar of open threads."
  (my/ui-faces)
  (when (fboundp 'agent-shell-buffers)
    (dolist (buffer (agent-shell-buffers))
      (with-current-buffer buffer
        (setq agent-shell--header-cache nil)
        (ignore-errors (agent-shell--update-header-and-mode-line))))))
(add-hook 'enable-theme-functions #'my/ui-theme-changed)
;; After the line above, so the palette reads the new theme's colours.
(add-hook 'enable-theme-functions
          (lambda (&rest _) (when (fboundp 'my/palette-faces) (my/palette-faces)))
          t)
(with-eval-after-load 'agent-shell (my/ui-faces))
(with-eval-after-load 'agent-shell-chat-mode (my/ui-faces))

(defun my/agent-fit-window (window)
  "Centre WINDOW's text when it is wider than `my/agent-measure'.
A narrower window still keeps `my/agent-min-margin' on each side."
  (when (window-live-p window)
    (let* ((agent (with-current-buffer (window-buffer window)
                    (derived-mode-p 'agent-shell-mode)))
           (margin (if agent
                       (max my/agent-min-margin
                            (/ (- (window-total-width window) 2 my/agent-measure) 2))
                     0))
           (now (window-margins window)))
      (when (or agent (window-parameter window 'my/agent-fitted))
        (unless (equal (or (car now) 0) margin)
          (set-window-margins window margin margin)
          ;; The top bar lines up with the text column, so redraw it too.
          (when agent
            (with-current-buffer (window-buffer window)
              (ignore-errors (agent-shell--update-header-and-mode-line)))))
        (set-window-parameter window 'my/agent-fitted agent)))))

(defun my/agent-fit-windows (&rest _)
  (walk-windows #'my/agent-fit-window 'no-minibuffer))
(add-hook 'window-configuration-change-hook #'my/agent-fit-windows)
(add-hook 'window-size-change-functions #'my/agent-fit-windows)

(defvar my/agent-prose-font nil
  "Non-nil shows replies in the proportional font, with code kept monospaced.
Off: tried on 2026-12-10 and it looked worse than JetBrains Mono throughout.
SPC t v still switches it in one thread.")

;; Wrapped lines of a list item or a quote hang under their own text instead of
;; returning to the margin.  agent-shell gives every line of a reply the same
;; wrap indent, so this corrects it for the lines on screen as they are drawn.
(defun my/agent-hang-wraps (beg end)
  (with-silent-modifications
    (save-excursion
      (goto-char beg)
      (beginning-of-line)
      (my/each-line-until end
        (let* ((bol (point))
               (eol (line-end-position))
               (base (or (get-text-property bol 'line-prefix) ""))
               (hang
                (cond
                 ((get-text-property bol 'agent-shell-markdown-blockquote-rendered)
                  (concat base (propertize "▌" 'face 'agent-shell-markdown-blockquote) " "))
                 ((and (looking-at " *\\(?:[•◦▪▸‣☐☑✓✗-]\\|[0-9]+[.)]\\|\\[[ xX]\\]\\) +")
                       (text-property-any bol (min eol (match-end 0))
                                          'agent-shell-markdown-list-rendered t))
                  (concat base (make-string (- (match-end 0) bol) ?\s))))))
          (when (and hang (not (equal hang (get-text-property bol 'wrap-prefix))))
            (put-text-property bol (min (point-max) (1+ eol)) 'wrap-prefix hang))))))
  nil)

;; Wide tables.  agent-shell squeezes every table into the window, and when the
;; columns can't fit it breaks words apart ("Ow/ne/r") and rows grow very tall.
;; Here a table that would need that keeps readable column widths instead, is
;; shown one window-width at a time, and scrolls sideways:
;;   w b l h f 0 $ ...  move the cursor along a row; the view follows it
;;   zl / zh  a few columns     zL / zH  half a screen     z0 / z$  either end
;; and the trackpad's sideways swipe (or Shift + wheel) over the table.
;; The arrows ‹ › at the edges of a table mean there is more that way.
;; Walking lines up to a position.  Three loops here used to be written as
;; "while point is before END, step one line".  At the end of the buffer a step
;; does not move, so whenever END lay past what the buffer could reach (it is
;; narrowed while a reply streams in) they never finished, and Emacs froze.
;; This form stops when a step fails to advance, whatever END says.
(defmacro my/each-line-until (end &rest body)
  "Run BODY at the start of each line from point up to END, always terminating."
  (declare (indent 1))
  (let ((limit (make-symbol "limit")) (before (make-symbol "before")) (go (make-symbol "go")))
    `(let ((,limit (min ,end (point-max))) (,go t))
       (while (and ,go (< (point) ,limit))
         ,@body
         (let ((,before (point)))
           (forward-line 1)
           (when (or (<= (point) ,before) (eobp))
             (setq ,go nil)))))))

(defun my/window-columns (&optional window)
  "Columns of text that fit WINDOW at its buffer's current text size.
`window-body-width' counts in the frame's font, so it is wrong for a buffer
zoomed with Cmd-= / Cmd--.

`window-max-chars-per-line' briefly selects WINDOW.  When WINDOW isn't the
selected window, selecting it moves its buffer's point to WINDOW's own point,
and that stays after it returns.  A loop walking lines called this on every
line, was sent back to the window's point each time and never finished: the
freezes of 2026-12-11.  `save-excursion' keeps point where the caller had it."
  (save-excursion
    (window-max-chars-per-line (or window (selected-window)))))

(defvar my/table-cell-width 56
  "Columns a cell may take before its text wraps, in a table too wide to fit.")

(defun my/table-widths (orig natural-widths min-widths target)
  (if (<= (agent-shell-markdown--table-total-width min-widths) target)
      (funcall orig natural-widths min-widths target)   ; fits without breaking words
    (seq-mapn (lambda (natural longest-word)
                (min natural (max longest-word my/table-cell-width)))
              natural-widths min-widths)))
(with-eval-after-load 'agent-shell-markdown
  (when (fboundp 'agent-shell-markdown--table-allocate-widths)
    (advice-add 'agent-shell-markdown--table-allocate-widths :around #'my/table-widths)))

(defun my/table-clip (beg end window)
  "Show the table lines between BEG and END one WINDOW width at a time.
The columns outside the view are hidden, not removed: the cursor still moves
through the real text, so w, b, f, 0 and $ work along a row."
  (let ((columns (my/window-columns window)))   ; once: it selects WINDOW
  (with-silent-modifications
    (save-excursion
      (goto-char beg)
      (beginning-of-line)
      (my/each-line-until end
        (let ((bol (point))
              (eol (line-end-position)))
          (when (and (< bol eol) (get-text-property bol 'agent-shell-markdown-table-source))
            (let* ((offset (or (get-text-property bol 'my/table-offset) 0))
                   (room (- columns
                            (string-width (or (get-text-property bol 'line-prefix) ""))
                            1))
                   (width (- eol bol))
                   (first (or (= bol (point-min))
                              (not (get-text-property (1- bol)
                                                      'agent-shell-markdown-table-source))))
                   (state (list offset room width first)))
              (unless (equal state (get-text-property bol 'my/table-clip))
                (remove-list-of-text-properties bol eol '(display))
                (unless (and (<= width room) (zerop offset))
                  (let ((mark (lambda (char)
                                (if first
                                    (propertize char 'face '(:inherit warning :weight bold))
                                  " ")))
                        (left (min eol (+ bol offset)))
                        (right (min eol (+ bol offset room))))
                    ;; One column on each clipped side holds the arrow.
                    (when (> offset 0)
                      (put-text-property bol (min eol (1+ left)) 'display (funcall mark "‹")))
                    (when (< right eol)
                      (put-text-property (1- right) eol 'display (funcall mark "›")))))
                (put-text-property bol eol 'my/table-clip state))))))))))

(defun my/table--room (position window)
  (- (my/window-columns window)
     (string-width (or (get-text-property position 'line-prefix) "")) 1))

(defun my/table--set-offset (table offset window)
  "Show TABLE from column OFFSET, kept within the table."
  (let* ((start (map-elt table :start))
         (end (map-elt table :end))
         (room (my/table--room start window))
         (widest (save-excursion
                   (goto-char start)
                   (let ((max 0))
                     (my/each-line-until end
                       (setq max (max max (- (line-end-position) (point)))))
                     max)))
         (new (max 0 (min offset (max 0 (- widest room))))))
    (unless (eql new (or (get-text-property start 'my/table-offset) 0))
      (with-silent-modifications
        (put-text-property start end 'my/table-offset new))
      (my/table-clip start end window))
    new))

;; The view follows the cursor: moving past either edge of the visible part of a
;; row (w, b, l, h, f, $, 0 ...) scrolls the table to keep the cursor in sight.
(defun my/table-follow-point ()
  (when (get-text-property (point) 'agent-shell-markdown-table-source)
    (ignore-errors
      (when-let* ((window (selected-window))
                  ((eq (window-buffer window) (current-buffer)))
                  (table (agent-shell-markdown-table-at (point))))
        (let* ((column (- (point) (line-beginning-position)))
               (offset (or (get-text-property (point) 'my/table-offset) 0))
               (room (my/table--room (point) window)))
          (cond ((and (> offset 0) (< column (+ offset 2)))
                 (my/table--set-offset table (- column 6) window))
                ((> column (- (+ offset room) 3))
                 (my/table--set-offset table (- column room -10) window))))))))

(defun my/table-scroll (delta &optional position)
  "Scroll the table at POSITION (or point) sideways by DELTA columns.
Returns nil when there is no table there."
  (when-let* ((table (ignore-errors
                       (agent-shell-markdown-table-at (or position (point)))))
              (window (if (eq (window-buffer (selected-window)) (current-buffer))
                          (selected-window)
                        (get-buffer-window (current-buffer)))))
    (let* ((start (map-elt table :start))
           (old (or (get-text-property start 'my/table-offset) 0))
           (new (my/table--set-offset table (+ old delta) window))
           (room (my/table--room start window)))
      ;; Keep the cursor inside the part that is shown, or the view would
      ;; follow it straight back.
      (when (and (>= (point) start) (< (point) (map-elt table :end)))
        (let* ((bol (line-beginning-position))
               (eol (line-end-position))
               (column (- (point) bol))
               (low (if (> new 0) (+ new 2) 0))
               (high (- (+ new room) 4)))
          (goto-char (min eol (+ bol (max low (min column high)))))))
      t)))

(defun my/table-clip-whole (position window)
  "Clip every line of the table at POSITION, not only the lines on screen."
  (when-let* ((table (ignore-errors (agent-shell-markdown-table-at position))))
    (my/table-clip (map-elt table :start) (map-elt table :end) window)))

;; A table is clipped as soon as agent-shell lays it out, so it never shows up
;; wrapped first.  A fresh layout starts again from the first columns.
(defun my/table-after-render (table)
  (ignore-errors
    (when-let* ((start (map-elt table :start))
                (position (if (markerp start) (marker-position start) start))
                (window (get-buffer-window (current-buffer) t))
                (fresh (agent-shell-markdown-table-at position)))
      (with-silent-modifications
        (remove-list-of-text-properties (map-elt fresh :start) (map-elt fresh :end)
                                        '(my/table-clip my/table-offset display)))
      (my/table-clip (map-elt fresh :start) (map-elt fresh :end) window))))
(with-eval-after-load 'agent-shell-markdown
  (when (fboundp 'agent-shell-markdown--render-table)
    (advice-add 'agent-shell-markdown--render-table :after #'my/table-after-render)))

(defmacro my/table-scroll-command (name delta fallback doc)
  `(defun ,name ()
     ,doc
     (interactive)
     (unless (my/table-scroll ,delta)
       (call-interactively #',fallback))))
(my/table-scroll-command my/table-right 8 evil-scroll-column-right "Scroll the table right.")
(my/table-scroll-command my/table-left -8 evil-scroll-column-left "Scroll the table left.")
(my/table-scroll-command my/table-right-far (/ (my/window-columns) 2) evil-scroll-right
                         "Scroll the table half a screen right.")
(my/table-scroll-command my/table-left-far (- (/ (my/window-columns) 2)) evil-scroll-left
                         "Scroll the table half a screen left.")
(my/table-scroll-command my/table-start -100000 evil-beginning-of-line "Show the table's first columns.")
(my/table-scroll-command my/table-end 100000 evil-end-of-line "Show the table's last columns.")

(defun my/table-wheel (event)
  "Scroll the table under the pointer sideways."
  (interactive "e")
  (let* ((start (event-start event))
         (window (posn-window start))
         (position (posn-point start))
         (right (memq (event-basic-type event) '(wheel-right wheel-down))))
    (when (and (windowp window) position)
      (with-selected-window window
        (my/table-scroll (if right 6 -6) position)))))

(with-eval-after-load 'agent-shell
  (evil-define-key 'normal agent-shell-mode-map
    "zl" #'my/table-right      "zh" #'my/table-left
    "zL" #'my/table-right-far  "zH" #'my/table-left-far
    "z0" #'my/table-start      "z$" #'my/table-end)
  (dolist (key '([wheel-right] [wheel-left] [S-wheel-down] [S-wheel-up]))
    (define-key agent-shell-mode-map key #'my/table-wheel)))

;; agent-shell sets its indents after the text is first drawn, so the hanging
;; indents are applied to what is on screen each time Emacs goes idle.
(defvar-local my/agent-header-name nil "Buffer name the top bar was last drawn for.")

(defun my/agent-hang-visible ()
  (dolist (window (window-list-1 nil 'no-minibuffer 'visible))
    (with-current-buffer (window-buffer window)
      (when (derived-mode-p 'agent-shell-mode)
        ;; A thread is renamed once its title is known; redraw the top bar then.
        (unless (equal my/agent-header-name (buffer-name))
          (setq my/agent-header-name (buffer-name))
          (ignore-errors (agent-shell--update-header-and-mode-line)))
        (ignore-errors
          (my/agent-hang-wraps (window-start window)
                               (or (window-end window t) (point-max))))
        ;; Tables that were laid out while the thread wasn't on screen.
        (ignore-errors
          (let ((pos (window-start window))
                (end (or (window-end window t) (point-max))))
            (while (and pos (< pos end))
              (if (get-text-property pos 'agent-shell-markdown-table-source)
                  (progn
                    (my/table-clip-whole pos window)
                    (setq pos (next-single-property-change
                               pos 'agent-shell-markdown-table-source nil end)))
                (setq pos (next-single-property-change
                           pos 'agent-shell-markdown-table-source nil end))))))))))
(defvar my/agent-hang-timer (run-with-idle-timer 0.3 t #'my/agent-hang-visible))

(defun my/agent-look ()
  (add-hook 'post-command-hook #'my/table-follow-point nil t)
  ;; No extra line spacing here: it would cut the vertical rules of tables.
  (setq-local line-spacing nil)
  (when my/agent-prose-font (variable-pitch-mode 1))
  ;; The header already names the agent, model and session, so the mode line
  ;; keeps only the evil state and the attention count.
  (when (fboundp 'doom-modeline-set-modeline)
    (doom-modeline-set-modeline 'my/agent)))
(with-eval-after-load 'doom-modeline
  ;; The bottom bar of a thread: evil state, then provider, model and mode on
  ;; the left; context, tokens and cost on the right, before the count of
  ;; threads that want attention.
  (doom-modeline-def-segment my/agent-model
    (concat "  " (or (ignore-errors (my/agent-status-model)) "")))
  (doom-modeline-def-segment my/agent-usage
    ;; A literal % is doubled for the mode line, and doubled again because
    ;; doom-modeline formats the segment once more.
    (concat (string-replace "%" "%%%%" (or (ignore-errors (my/agent-status-usage)) "")) "  "))
  (doom-modeline-def-modeline 'my/agent '(bar modals my/agent-model) '(my/agent-usage misc-info))
  (add-to-list 'doom-modeline-mode-alist '(agent-shell-mode . my/agent)))
(add-hook 'agent-shell-mode-hook #'my/agent-look)

;; The top bar of a thread: one quiet line with the thread title on the left
;; and its project on the right.  The agent logo and the arrows are gone, and
;; the model, mode and usage moved to the status line under the prompt.  It replaces agent-shell's own header renderer, an internal
;; function: if an update renames it, the stock header comes back.
(defun my/agent-header (orig header-model)
  (condition-case nil
      (let* ((title (my/threads--plain-title (my/threads--title (current-buffer))))
             ;; The model, mode and usage are on the status line under the
             ;; prompt; up here is only what the thread is and where it runs.
             (right (concat (propertize (or (map-elt header-model :project-name) "")
                                        'face 'shadow)
                            " "))
             ;; Lined up with the centred text column.  The gap is counted in
             ;; columns because :align-to ignores window margins in a header.
             (window (get-buffer-window (current-buffer) t))
             (pad (+ 2 (or (and window (car (window-margins window))) 0)))
             (total (if window (window-total-width window) (frame-width)))
             (room (- total (* 2 pad) (string-width right) 3))
             (title (truncate-string-to-width title (max 10 room) nil nil "…"))
             (gap (max 2 (- total (* 2 pad) (string-width title) (string-width right)))))
        (concat (make-string pad ?\s)
                (propertize title 'face 'bold)
                (make-string gap ?\s)
                right))
    (error (funcall orig header-model))))
(with-eval-after-load 'agent-shell
  (when (fboundp 'agent-shell--render-header-model-uncached)
    (advice-add 'agent-shell--render-header-model-uncached :around #'my/agent-header)))

(defun my/agent-header-look ()
  (face-remap-add-relative 'header-line 'my/agent-header-face))
(add-hook 'agent-shell-mode-hook #'my/agent-header-look)

;; The prompt, in the style of the Codex CLI: a band across the text column
;; with a `›' marker, a placeholder while it is empty, and a line of key hints
;; under it.  While the agent works, a line above the band shows the same
;; spinner as the sidebar, how long the turn has run, and how to interrupt.
;; The model and usage figures are in the mode line, not here.
;; The pieces hang off one overlay per thread, redrawn on agent-shell's own
;; heartbeat, so the spinner here and in the prompt marker stay in step.
(defvar-local my/agent-input-overlay nil)
(defvar-local my/agent-input-label-overlay nil
  "Covers the live prompt's \"Me\" label: the band needs none, and the
working line is drawn in its place.")
(defvar-local my/agent-input-marker-overlay nil)
(defvar-local my/agent-input-draft-overlay nil)
(defvar-local my/agent-busy-since nil)

(setq agent-shell-prompt-busy-frames (append my/threads-spinner-frames nil))

(defun my/agent-live-marker (marker)
  "Restyle agent-shell's prompt MARKER as a plain `›' on the band.
The spinner lives on the working line above, not in the marker."
  (ignore marker)
  (concat (propertize "  " 'face 'my/agent-input-face)
          (propertize "› " 'face '(:inherit (shadow my/agent-input-face) :weight bold))))

(defun my/agent--count (n)
  "N as a short count: 950, 48k, 1.2m."
  (cond ((>= n 999500)
         (concat (string-remove-suffix ".0" (format "%.1f" (/ n 1000000.0))) "m"))
        ((>= n 1000) (format "%.0fk" (/ n 1000.0)))
        (t (format "%d" n))))

(defun my/agent-status-model ()
  "Provider, model, agent mode and effort of the current thread, for the mode line."
  (let* ((model (or agent-shell--header-last-model
                    (ignore-errors (agent-shell--make-header-model (agent-shell--state)))))
         (dim (lambda (text) (propertize text 'face 'shadow)))
         (sep (funcall dim "  ·  "))
         (name (and (map-elt model :model-name)
                    (substring-no-properties (map-elt model :model-name))))
         ;; "Anthropic / Claude Opus 5.5" from OpenCode, "anthropic/Claude Opus 5.5" from Pi.
         (pieces (and name (split-string name " */ *")))
         (provider (and (cdr pieces) (car pieces)))
         (level (map-elt model :thought-level-name)))
    (string-join
     ;; Some agents report the same thing as both mode and effort.
     (seq-uniq
      (delq nil
           (list (and (map-elt model :buffer-name)
                      (propertize (substring-no-properties (map-elt model :buffer-name))
                                  'face 'bold))
                 (and provider (funcall dim provider))
                 (and pieces (car (last pieces)))
                 (and (map-elt model :mode-name)
                      (propertize (substring-no-properties (map-elt model :mode-name))
                                  'face 'agent-shell-session-mode))
                 (and level (not (string-match-p "\\`default\\'" (downcase level)))
                      (funcall dim (substring-no-properties level)))))
      (lambda (a b) (string= (downcase a) (downcase b))))
     sep)))

(defun my/agent-status-usage ()
  "Context used, tokens in and out, and cost of the current thread, for the mode line."
  (let* ((usage (map-elt agent-shell--state :usage))
         (dim (lambda (text) (propertize text 'face 'shadow)))
         (sep (funcall dim "  ·  "))
         (used (or (map-elt usage :context-used) 0))
         (size (or (map-elt usage :context-size) 0))
         (percent (and (> size 0) (/ (* 100.0 used) size)))
         (context (and percent
                       (concat (funcall dim (format "%s / %s" (my/agent--count used)
                                                    (my/agent--count size)))
                               " "
                               (propertize (format "%.0f%%" percent)
                                           'face (cond ((>= percent 85) 'error)
                                                       ((>= percent 60) 'warning)
                                                       (t 'success))))))
         (in (or (map-elt usage :input-tokens) 0))
         (out (or (map-elt usage :output-tokens) 0))
         (cached (or (map-elt usage :cached-read-tokens) 0))
         (tokens (and (> (+ in out) 0)
                      (funcall dim (concat (format "in %s  out %s" (my/agent--count in)
                                                   (my/agent--count out))
                                           (and (> cached 0)
                                                (format "  cache %s" (my/agent--count cached)))))))
         (amount (or (map-elt usage :cost-amount) 0))
         (currency (map-elt usage :cost-currency))
         (cost (and (> amount 0)
                    (funcall dim (if (member currency '(nil "USD" "usd"))
                                     (format "$%.2f" amount)
                                   (format "%.2f %s" amount currency))))))
    (string-join (delq nil (list context tokens cost)) sep)))

(defun my/agent-input--eol ()
  "End a row of band: a line break that paints the rest of the row.
The band face extends past the end of a line, so a banded line break fills
to the edge of the text column whether or not the line wrapped."
  (propertize "\n" 'face 'my/agent-input-face))

(defun my/agent-input-update (&rest _)
  "Redraw the band, the working line and the hints of the current thread."
  (when (derived-mode-p 'agent-shell-mode)
    (ignore-errors
      (let* ((marker (agent-shell-chat--find-live-marker-overlay))
             (start (and marker (overlay-start marker)))
             (process (get-buffer-process (current-buffer)))
             (draft-start (and process (marker-position (process-mark process)))))
        (if (not (and start draft-start))
            (dolist (overlay (list my/agent-input-overlay my/agent-input-label-overlay
                                   my/agent-input-marker-overlay my/agent-input-draft-overlay))
              (when (overlayp overlay) (delete-overlay overlay)))
          (unless (overlayp my/agent-input-overlay)
            (setq my/agent-input-overlay (make-overlay start (point-max) nil nil t))
            (overlay-put my/agent-input-overlay 'face 'my/agent-input-face)
            ;; Above agent-shell's own draft overlay, so the indent of every
            ;; line of the draft is band-coloured too.
            (overlay-put my/agent-input-overlay 'priority 200))
          (move-overlay my/agent-input-overlay start (point-max))
          ;; Indents.  The first line starts with the marker, which is four
          ;; columns wide, so it takes none; every other line of the draft,
          ;; and the wrapped part of any line, gets four columns of band.
          (unless (overlayp my/agent-input-marker-overlay)
            (setq my/agent-input-marker-overlay (make-overlay start draft-start))
            (overlay-put my/agent-input-marker-overlay 'line-prefix "")
            (overlay-put my/agent-input-marker-overlay 'priority 300))
          (move-overlay my/agent-input-marker-overlay start draft-start)
          (unless (overlayp my/agent-input-draft-overlay)
            (setq my/agent-input-draft-overlay (make-overlay draft-start (point-max) nil nil t))
            (let ((indent (propertize "    " 'face 'my/agent-input-face)))
              (overlay-put my/agent-input-draft-overlay 'line-prefix indent)
              (overlay-put my/agent-input-draft-overlay 'wrap-prefix indent))
            (overlay-put my/agent-input-draft-overlay 'priority 300))
          (move-overlay my/agent-input-draft-overlay draft-start (point-max))
          (unless (overlayp my/agent-input-label-overlay)
            (setq my/agent-input-label-overlay (make-overlay start start))
            (overlay-put my/agent-input-label-overlay 'priority 300))
          (let ((inhibit-field-text-motion t))
            (move-overlay my/agent-input-label-overlay
                          (save-excursion (goto-char start) (line-beginning-position))
                          start))
          ;; With the input docked, the band belongs to the input window
          ;; only; the conversation window above must not draw it again.
          (let ((dock (and my/agent-dock-input (my/agent-dock-input-window))))
            (dolist (overlay (list my/agent-input-overlay my/agent-input-label-overlay
                                   my/agent-input-marker-overlay my/agent-input-draft-overlay))
              (overlay-put overlay 'window dock)))
          (let* ((status (agent-shell-status))
                 (busy (memq status '(busy blocked)))
                 (empty (= draft-start (point-max)))
                 (frame (or (agent-shell-chat--busy-frame) "⠿"))
                 (dim (lambda (text) (propertize text 'face 'shadow)))
                 (key (lambda (text) (propertize text 'face '(:inherit shadow :weight bold)))))
            (setq my/agent-busy-since (and busy (or my/agent-busy-since (float-time))))
            (overlay-put
             my/agent-input-label-overlay 'display
             (concat
              "\n"
              (when busy
                (let ((seconds (floor (- (float-time) my/agent-busy-since))))
                  (concat "  "
                          (propertize frame 'face '(:inherit warning :weight bold))
                          " "
                          (propertize (if (eq status 'blocked) "Needs you" "Working")
                                      'face (if (eq status 'blocked) 'error 'warning))
                          (funcall dim (format "  %s"
                                               (if (>= seconds 60)
                                                   (format "%dm %02ds" (/ seconds 60) (% seconds 60))
                                                 (format "%ds" seconds))))
                          (funcall dim "  ·  ") (funcall key "gx") (funcall dim " to interrupt")
                          "\n\n")))))
            ;; A blank row of band above the text.
            (overlay-put my/agent-input-overlay 'before-string
                         (my/agent-input--eol))
            (overlay-put
             my/agent-input-overlay 'after-string
             (concat
              (when empty
                (propertize (if busy "Queue a follow-up" "Ask anything")
                            'face '(:inherit (shadow my/agent-input-face))
                            'cursor t))
              ;; With text in the prompt, a space holds the cursor at the end
              ;; of it; without one the cursor would be drawn after the hints.
              (unless empty (propertize " " 'face 'my/agent-input-face 'cursor t))
              (my/agent-input--eol)
              (my/agent-input--eol)
              "  "
              (if busy
                  (concat (funcall key "⏎") (funcall dim " queue    ")
                          (funcall key "⌥⏎") (funcall dim " steer    ")
                          (funcall key "gx") (funcall dim " interrupt"))
                (concat (funcall key "⏎") (funcall dim " send    ")
                        (funcall key "⇧⏎") (funcall dim " newline    ")
                        (funcall key "/") (funcall dim " commands    ")
                        (funcall key "@") (funcall dim " files")))
              "\n"))))))))

;; The input is docked: it lives in its own small window under the conversation,
;; so it stays at the bottom of the screen while the conversation scrolls above.
;; Both windows show the same thread buffer.  The lower one is pinned to the
;; prompt and grows with what is typed; in the upper one the prompt is hidden,
;; so it is not shown twice.  The thread's bottom bar sits under the input.
;;   i / a / o in the conversation   jump down to the input
;;   Esc (or jk)                     up into the conversation, in normal state
;; Set `my/agent-dock-input' to nil for one window with the prompt at the end.
(defvar my/agent-dock-input t)
(defvar my/agent-dock--busy nil "Guard against re-entering the dock upkeep.")

(defun my/agent-dock--input-window-p (window)
  (window-parameter window 'my/agent-input-for))

(defun my/agent-dock-input-window (&optional buffer)
  "The docked input window of BUFFER (default: the current buffer), if any."
  ;; On any frame: this runs from timers too, with any frame selected.
  (let ((windows (seq-filter #'my/agent-dock--input-window-p
                             (get-buffer-window-list (or buffer (current-buffer)) nil t))))
    (or (seq-find (lambda (window) (eq (window-frame window) (selected-frame))) windows)
        (car windows))))

(defun my/agent-dock--prompt-start (buffer)
  "Start of the line holding BUFFER's live prompt, or nil."
  (with-current-buffer buffer
    (when-let* ((process (get-buffer-process buffer)))
      (save-excursion
        (goto-char (process-mark process))
        (let ((inhibit-field-text-motion t))
          (line-beginning-position))))))

(defun my/agent-dock--hide-prompt (window buffer start)
  "In the conversation WINDOW, hide BUFFER's prompt from START to the end."
  (let ((overlay (window-parameter window 'my/agent-hide-overlay)))
    (unless (and (overlayp overlay) (eq (overlay-buffer overlay) buffer))
      (when (overlayp overlay) (delete-overlay overlay))
      (setq overlay (with-current-buffer buffer (make-overlay start start nil nil t)))
      (overlay-put overlay 'window window)
      ;; agent-shell keeps its own list of what counts as invisible, so the
      ;; dock registers a name of its own there.
      (with-current-buffer buffer (add-to-invisibility-spec 'my/agent-dock))
      (overlay-put overlay 'invisible 'my/agent-dock)
      ;; agent-shell draws the label and marker with display strings, which
      ;; invisibility alone does not cover: a higher-priority empty one does.
      (overlay-put overlay 'display "")
      (overlay-put overlay 'priority 400)
      (set-window-parameter window 'my/agent-hide-overlay overlay))
    (with-current-buffer buffer
      (move-overlay overlay start (point-max)))))

(defun my/agent-dock--fit (input buffer start)
  "Pin the INPUT window to BUFFER's prompt at START and size it to fit."
  (with-current-buffer buffer
    (set-window-start input start t)
    (when (< (window-point input) (or (my/agent--prompt-start) start))
      (set-window-point input (point-max)))
    ;; Window heights count in lines of the frame's font, but a zoomed thread
    ;; has taller lines: sizing by its own line count left the window a few
    ;; pixels short, and Emacs then scrolled the working line out of view.
    (let* ((pixels (cdr (window-text-pixel-size input start (point-max) nil nil nil t)))
           (line (frame-char-height (window-frame input)))
           (lines (max 4 (ceiling (/ (+ 4.0 pixels) (max 1 line)))))
           (limit (max 6 (/ (frame-height (window-frame input)) 2)))
           (want (min limit lines))
           (delta (- want (window-body-height input))))
      (unless (zerop delta)
        (let ((window-size-fixed nil))
          (window-preserve-size input nil nil)
          (ignore-errors (window-resize input delta nil t))
          (window-preserve-size input nil t))))))

(defun my/agent-dock-sync (&rest _)
  "Give every thread window its input window, and keep the two in step."
  (when (and my/agent-dock-input (not my/agent-dock--busy) (not (active-minibuffer-window)))
    (let ((my/agent-dock--busy t))
      (ignore-errors
        (dolist (frame (frame-list))
          ;; 1. Input windows whose conversation went away, or changed thread.
          (dolist (window (window-list frame 'no-minibuffer))
            (when-let* ((top (my/agent-dock--input-window-p window)))
              (cond ((not (and (window-live-p top)
                               (with-current-buffer (window-buffer top)
                                 (derived-mode-p 'agent-shell-mode))))
                     (set-window-dedicated-p window nil)
                     (ignore-errors (delete-window window)))
                    ((not (eq (window-buffer window) (window-buffer top)))
                     (set-window-dedicated-p window nil)
                     (set-window-buffer window (window-buffer top))
                     (set-window-dedicated-p window t)))))
          ;; 2. Conversation windows: make sure each has an input, then fit it.
          (dolist (top (window-list frame 'no-minibuffer))
            (when (and (window-live-p top)
                       (not (my/agent-dock--input-window-p top))
                       (with-current-buffer (window-buffer top)
                         (derived-mode-p 'agent-shell-mode)))
              (let* ((buffer (window-buffer top))
                     (start (my/agent-dock--prompt-start buffer))
                     (input (seq-find (lambda (window)
                                        (eq (my/agent-dock--input-window-p window) top))
                                      (window-list frame 'no-minibuffer))))
                (when start
                  (unless input
                    (when (>= (window-total-height top) 14)
                      (setq input (split-window top -6 'below))
                      (set-window-parameter input 'my/agent-input-for top)
                      (set-window-parameter input 'no-delete-other-windows t)
                      (set-window-parameter input 'header-line-format 'none)
                      (set-window-buffer input buffer)
                      (set-window-dedicated-p input t)
                      (set-window-point input (with-current-buffer buffer (point-max)))))
                  (when input
                    ;; The bar under the input is the thread's; the
                    ;; conversation above it needs none.
                    (set-window-parameter top 'mode-line-format 'none)
                    (my/agent-dock--hide-prompt top buffer start)
                    ;; Follow new output, but only while the cursor up here
                    ;; was resting at the end; once you move it, it is yours.
                    (let ((last (window-parameter top 'my/agent-last-start)))
                      (when (and (not (eql last start))
                                 (or (null last)
                                     (>= (window-point top) (1- (min last start)))))
                        (set-window-point top (max (point-min) (1- start))))
                      (set-window-parameter top 'my/agent-last-start start))
                    ;; An idle thread has no heartbeat to redraw its band,
                    ;; so draw it here, for this input window, then fit.
                    (with-current-buffer buffer
                      (ignore-errors (my/agent-input-update)))
                    (my/agent-dock--fit input buffer start)))))))
        ;; 3. Windows that stopped being conversations get their bar back.
        (walk-windows
         (lambda (window)
           (when (and (eq (window-parameter window 'mode-line-format) 'none)
                      (not (seq-find (lambda (other)
                                       (eq (my/agent-dock--input-window-p other) window))
                                     (window-list (window-frame window) 'no-minibuffer))))
             (set-window-parameter window 'mode-line-format nil)
             (when-let* ((overlay (window-parameter window 'my/agent-hide-overlay)))
               (when (overlayp overlay) (delete-overlay overlay))
               (set-window-parameter window 'my/agent-hide-overlay nil))))
         'no-minibuffer t)))))

(defun my/agent-toggle ()
  "Hide the thread on screen, with its input; or show the last thread.
agent-shell's own toggle only knows about one window per thread."
  (interactive)
  (let ((tops (seq-filter (lambda (window)
                            (and (not (my/agent-dock--input-window-p window))
                                 (with-current-buffer (window-buffer window)
                                   (derived-mode-p 'agent-shell-mode))))
                          (window-list nil 'no-minibuffer))))
    (cond
     ;; A tab that holds only the thread: go back to the tab you came from.
     ((and tops
           (cdr (funcall tab-bar-tabs-function))
           (seq-every-p (lambda (window)
                          (or (memq window tops)
                              (my/agent-dock--input-window-p window)
                              (window-parameter window 'window-side)))
                        (window-list nil 'no-minibuffer)))
      (tab-bar-switch-to-recent-tab))
     ((not tops)
      (agent-shell-toggle)
      (my/agent-focus-prompt))
     (t
      (let ((my/agent-dock--busy t))
        (dolist (top tops)
          (dolist (window (window-list nil 'no-minibuffer))
            (when (eq (my/agent-dock--input-window-p window) top)
              (set-window-dedicated-p window nil)
              (ignore-errors (delete-window window))))
          (if (one-window-p)
              (switch-to-buffer (other-buffer (window-buffer top) t))
            (ignore-errors (delete-window top)))))
      (my/agent-dock-sync)))))

(defun my/agent-dock-focus ()
  "Select the input window of the current thread, if it has one."
  (when-let* ((input (my/agent-dock-input-window)))
    (unless (eq (selected-window) input)
      (select-window input))
    (goto-char (point-max))
    input))

;; Esc (or jk) in the input leaves insert state and moves up into the
;; conversation, ready to navigate it: j/k, Ctrl-d/u, gg/G, / to search, v to
;; select.  i comes back down to the input.  To edit the draft itself in
;; normal state, come back down with C-j instead: the cursor then stays there.
(defun my/agent-dock-leave-input ()
  (when (and (derived-mode-p 'agent-shell-mode)
             (eq evil-previous-state 'insert))
    (when-let* ((top (my/agent-dock--input-window-p (selected-window)))
                ((window-live-p top)))
      (select-window top)
      ;; The prompt is hidden up here, so rest on the last line above it.
      (let ((start (my/agent-dock--prompt-start (current-buffer))))
        (when (and start (>= (point) start))
          (goto-char (max (point-min) (1- start)))
          (beginning-of-line))))))
(add-hook 'evil-normal-state-entry-hook #'my/agent-dock-leave-input)

;; Sending a prompt brings the conversation back to its end, wherever it was
;; scrolled to, so the reply is in view as it arrives.
(defun my/agent-dock-jump-to-end (&rest _)
  (when (derived-mode-p 'agent-shell-mode)
    (dolist (window (get-buffer-window-list (current-buffer) nil t))
      (unless (my/agent-dock--input-window-p window)
        ;; Forgetting where the prompt was makes the next upkeep pass put the
        ;; cursor at the end and follow from there.
        (set-window-parameter window 'my/agent-last-start nil)))
    (my/agent-dock-sync)))
(with-eval-after-load 'agent-shell
  (dolist (command '(agent-shell-submit agent-shell-submit-override))
    (when (fboundp command)
      (advice-add command :after #'my/agent-dock-jump-to-end))))

;; Smooth scrolling in a thread.  The trackpad already scrolls by pixels
;; (`pixel-scroll-precision-mode'); these make the keys glide too instead of
;; jumping: C-d / C-u half a screen, C-f / C-b a full one.
(setq pixel-scroll-precision-interpolate-page t
      pixel-scroll-precision-interpolation-total-time 0.18)

(defun my/smooth-scroll (fraction)
  "Glide the window by FRACTION of its height: positive is down the buffer."
  (let ((pixels (round (* fraction (window-text-height nil t)))))
    ;; Reaching either end of the thread is not an error worth a beep.
    (condition-case nil
        (if (fboundp 'pixel-scroll-precision-interpolate)
            ;; Its argument is the distance the text moves: negative shows later text.
            (pixel-scroll-precision-interpolate (- pixels) nil 1)
          (scroll-up (round (* fraction (window-text-height)))))
      ((beginning-of-buffer end-of-buffer) nil))))

(defun my/smooth-half-down () (interactive) (my/smooth-scroll 0.5))
(defun my/smooth-half-up () (interactive) (my/smooth-scroll -0.5))
(defun my/smooth-page-down () (interactive) (my/smooth-scroll 0.9))
(defun my/smooth-page-up () (interactive) (my/smooth-scroll -0.9))

(with-eval-after-load 'agent-shell
  (evil-define-key '(normal visual) agent-shell-mode-map
    (kbd "C-d") #'my/smooth-half-down
    (kbd "C-u") #'my/smooth-half-up
    (kbd "C-f") #'my/smooth-page-down
    (kbd "C-b") #'my/smooth-page-up)
  ;; A margin of lines kept around the cursor makes pixel scrolling stutter.
  (add-hook 'agent-shell-mode-hook (lambda () (setq-local scroll-margin 0))))

(add-hook 'window-configuration-change-hook #'my/agent-dock-sync)
(add-hook 'window-buffer-change-functions #'my/agent-dock-sync)

(with-eval-after-load 'agent-shell-chat-mode
  (when (fboundp 'agent-shell-chat--live-marker)
    (advice-add 'agent-shell-chat--live-marker :filter-return #'my/agent-live-marker))
  (when (fboundp 'agent-shell-chat--animate-live-marker)
    (advice-add 'agent-shell-chat--animate-live-marker :after #'my/agent-input-refresh)))

(defun my/agent-input-refresh (&rest _)
  (my/agent-input-update)
  (my/agent-dock-sync))

;; In a thread, C-n was taken by agent-shell for prompt history, so the key that
;; shows and hides the sidebar everywhere else silently did something else here
;; (it pulled old prompts into the input).  History stays on the arrow keys.
(with-eval-after-load 'agent-shell
  (evil-define-key 'normal agent-shell-mode-map (kbd "C-n") #'my/threads-sidebar-toggle))

(defun my/agent-input-setup ()
  (add-hook 'post-command-hook #'my/agent-input-refresh nil t)
  ;; The band is redrawn on agent-shell's heartbeat, which stops once the
  ;; agent goes idle: without this, "Working" stayed on screen after the reply
  ;; until the next key press.
  (let ((buffer (current-buffer)))
    (agent-shell-subscribe-to
     :shell-buffer buffer
     :event 'status-changed
     :on-event (lambda (_)
                 (when (buffer-live-p buffer)
                   (with-current-buffer buffer (ignore-errors (my/agent-input-refresh))))))))
(add-hook 'agent-shell-mode-hook #'my/agent-input-setup)

(defun my/threads-look ()
  (setq-local line-spacing 0.3)
  (face-remap-add-relative 'default 'my/sidebar-face)
  (face-remap-add-relative 'fringe 'my/sidebar-face)
  (face-remap-add-relative 'hl-line 'my/sidebar-current-face))
(add-hook 'my/threads-mode-hook #'my/threads-look)

;; A fresh Emacs comes up where the last one stopped: the welcome screen, and
;; the sidebar open on the same project with the threads that were open listed
;; as paused.
(defun my/threads-startup ()
  (require 'agent-shell)
  (unless my/threads-root (my/threads-load-state))
  (dolist (name (list my/welcome-buffer "*scratch*"))
    (when-let* ((buffer (get-buffer name)))
      (with-current-buffer buffer
        (setq default-directory (file-name-as-directory my/threads-root)))))
  (unless (my/threads--window)
    (save-selected-window (my/threads-sidebar-toggle)))
  (my/welcome--render-if-shown))
(unless noninteractive
  (add-hook 'emacs-startup-hook
            (lambda () (run-with-idle-timer 0.2 nil #'my/threads-startup))))

;; Emacs runs timers and process output with quitting switched off, so a loop
;; in code called from there can't be interrupted by C-g or by the watchdog.
;; Everything of mine that runs that way gets quitting switched back on.
(defun my/quittable (function &rest arguments)
  (with-local-quit (apply function arguments)))
(dolist (function '(my/threads--tick my/threads--spin my/threads--render my/crew-reload
                    my/agent-hang-visible my/agent-dock-sync my/agent-input-update
                    my/agent-input-refresh my/agent-fit-windows my/thread--on-status
                    my/table-after-render my/table-clip my/table-follow-point
                    my/agent-header my/ui-theme-changed))
  (advice-add function :around #'my/quittable))

;;; Palette, key menus and toasts ---------------------------------------------

;; The bottom of the frame used to grow into a panel for every prompt, list and
;; key menu, and messages flashed there.  Now:
;; - Every prompt (: or ;, M-x, SPC f f, buffers, grep, y/n questions, branch
;;   names) opens in a floating palette near the top centre, its matches listed
;;   under the input.  It stays at one height, so the input never moves; the
;;   list grows down toward the middle.
;; - Key menus (which-key after SPC, magit's menus) open in the same place.
;; - Messages show as a small toast in the bottom-right corner and fade after
;;   3 seconds (errors after 6).  *Messages* (SPC h e) still has every one.
;;   Eldoc's hint about the code at point shows there too.
;; The palette keeps the code font: the notes beside each match are aligned
;; by character width and would scatter in a proportional font.
;; If any of this misbehaves, M-x my/palette-mode turns it all off.

(defvar my/palette-width 0.56 "Width of the palette, as a fraction of the frame.")
(defvar my/palette-top 0.14 "Distance of the palette from the top, as a fraction of the frame.")
(defvar my/palette-pad 16 "Pixels of padding at the sides of the palette and menus.")
(defvar my/palette-surface nil "Background of the palette, menus and toasts.")
(defvar my/palette-border nil "Colour of their 1px border.")

(defface my/toast-face nil "Text of a toast.")
(defface my/toast-icon-face nil "Icon of an ordinary toast.")

(defun my/palette-faces ()
  "Colour the palette, menus and toasts from the theme.  The surface sits a
step above the page (lighter on a light theme), with a quiet border; the
prompt and the selected match use the accent, as the sidebar does."
  (let* ((bg (face-attribute 'default :background))
         (fg (face-attribute 'default :foreground))
         (accent (or my/ui-accent fg)))
    (when (color-name-to-rgb bg)
      (setq my/palette-surface (if my/ui-dark (my/ui-blend bg fg 0.07) (my/ui-blend bg "#ffffff" 0.55))
            my/palette-border (my/ui-blend my/palette-surface fg (if my/ui-dark 0.25 0.2)))
      (set-face-attribute 'minibuffer-prompt nil :foreground accent :weight 'semi-bold)
      ;; The input row: an accent icon, a label in the UI font, the count quiet.
      (set-face-attribute 'my/palette-icon-face nil :foreground accent)
      (set-face-attribute 'my/palette-label-face nil :foreground fg :weight 'semi-bold
                          :family (face-attribute 'variable-pitch :family))
      (set-face-attribute 'my/palette-count-face nil :foreground my/ui-secondary
                          :family (face-attribute 'variable-pitch :family) :height 0.9)
      ;; Matched letters: one accent, not orderless's four colours.
      (with-eval-after-load 'orderless
        (dolist (face '(orderless-match-face-0 orderless-match-face-1
                        orderless-match-face-2 orderless-match-face-3))
          (set-face-attribute face nil :foreground accent :background 'unspecified
                              :weight 'semi-bold)))
      ;; Toasts are small: a note in the corner, not a dialog.
      (set-face-attribute 'my/toast-face nil :foreground fg :height 0.85)
      (set-face-attribute 'my/toast-icon-face nil :foreground accent :height 0.85)
      (when (facep 'vertico-current)
        (set-face-attribute 'vertico-current nil :inherit nil :extend t
                            :background (my/ui-blend my/palette-surface accent (if my/ui-dark 0.25 0.14))))
      ;; The notes beside a match (what a command does, a file's size) are
      ;; quiet secondary text, not italic colour louder than the match.
      (with-eval-after-load 'marginalia
        (set-face-attribute 'marginalia-documentation nil :inherit 'shadow :slant 'normal)
        (set-face-attribute 'marginalia-key nil :inherit 'shadow :foreground 'unspecified))
      (when (facep 'vertico-group-title)
        (set-face-attribute 'vertico-group-title nil :inherit nil :slant 'normal
                            :foreground my/ui-secondary :weight 'semi-bold :height 0.85))
      (when (facep 'vertico-group-separator)
        (set-face-attribute 'vertico-group-separator nil :inherit nil :slant 'normal
                            :foreground my/palette-border :strike-through my/palette-border))
      (with-eval-after-load 'which-key
        (set-face-attribute 'which-key-key-face nil :foreground accent :weight 'semi-bold)
        (set-face-attribute 'which-key-group-description-face nil
                            :foreground (or my/ui-crew fg) :weight 'normal)
        (set-face-attribute 'which-key-command-description-face nil :inherit 'default)
        (set-face-attribute 'which-key-separator-face nil :inherit 'shadow))
      (with-eval-after-load 'which-key-posframe
        (set-face-attribute 'which-key-posframe nil :background my/palette-surface :foreground fg)
        (set-face-attribute 'which-key-posframe-border nil :background my/palette-border))
      (with-eval-after-load 'transient-posframe
        (set-face-attribute 'transient-posframe nil :background my/palette-surface :foreground fg)
        (set-face-attribute 'transient-posframe-border nil :background my/palette-border))
      (setq mini-frame-internal-border-color my/palette-border)
      (when (and (boundp 'mini-frame-frame) (frame-live-p mini-frame-frame))
        (set-face-background 'child-frame-border my/palette-border mini-frame-frame)
        (set-face-background 'internal-border my/palette-border mini-frame-frame))
      ;; Floating frames keep the colours they were made with.
      (when (fboundp 'posframe-delete-all) (ignore-errors (posframe-delete-all))))))

;; Rounded corners and a drop shadow.  Emacs can't draw either on a frame, so
;; a small native module (site/frame-style, `make' there) sets them on the
;; palette's macOS window; it also lays a rounded field, with its own shadow,
;; over the input row.  Without the module the palette stays square.

(defvar my/palette-radius 14 "Corner radius of the palette, in pixels.")
(defvar my/palette-field-radius 10 "Corner radius of the input field, in pixels.")
(defvar my/palette-field-inset 8 "Pixels between the palette's edge and the input field.")

(defvar my/frame-style-module
  (expand-file-name "site/frame-style/frame-style-module.dylib" user-emacs-directory))

(defvar my/palette-style-enabled t
  "Nil keeps the palette square, without the module's corners and shadow.")

(defun my/palette-style-p ()
  "Non-nil when the palette can be rounded: macOS, with the module built."
  (and my/palette-style-enabled (eq window-system 'ns) module-file-suffix
       (or (featurep 'frame-style-module)
           (and (file-exists-p my/frame-style-module)
                (ignore-errors (module-load my/frame-style-module) t)))))

(defconst my/palette-title "my/palette"
  "Window title of the palette: how the module finds its macOS window.
It has no title bar, so the title shows nowhere.")

(defun my/palette-style (&optional frame)
  "Round FRAME (the palette by default), give it a shadow, and draw the
input field over its first row."
  (let ((frame (or frame (and (boundp 'mini-frame-frame) mini-frame-frame))))
    ;; Only while it sits inside its parent: mini-frame detaches the palette
    ;; when it hides, and a detached frame is a window of its own, which in
    ;; fullscreen lives on another Space.
    (when (and (frame-live-p frame) (frame-visible-p frame) (frame-parent frame)
               (my/palette-style-p) my/palette-surface)
      (unless (equal (frame-parameter frame 'title) my/palette-title)
        (set-frame-parameter frame 'title my/palette-title))
      (let* ((edges my/palette-title)
             (fg (face-attribute 'default :foreground))
             (inset my/palette-field-inset)
             (top (+ (frame-parameter frame 'internal-border-width) 4)))
        (ignore-errors
          (frame-style-round edges my/palette-radius my/palette-border 1)
          (frame-style-fields edges
                              (list (list inset top
                                          (- (frame-pixel-width frame) (* 2 inset))
                                          (- my/palette-row-height 6)
                                          my/palette-field-radius
                                          fg (if my/ui-dark 0.045 0.03)
                                          my/palette-border
                                          (if my/ui-dark 0.55 0.12)))))))))

(defvar my/palette--style-timer nil)

(defun my/palette--restyle (&rest _)
  "Restyle the palette once Emacs has drawn it at its new size: the shadow
follows the window's shape and must be worked out again."
  (when (my/palette-style-p)
    (when (timerp my/palette--style-timer) (cancel-timer my/palette--style-timer))
    (setq my/palette--style-timer (run-at-time 0 nil #'my/palette-style))))

(with-eval-after-load 'mini-frame
  (advice-add 'mini-frame--resize-mini-frame :after #'my/palette--restyle))
(add-hook 'minibuffer-setup-hook #'my/palette--restyle)

;; The agent chat's docked input gets the same field: Emacs's square band
;; behind the prompt is made invisible and the module draws a rounded, shadowed
;; field over its rows instead.  A thread whose input isn't docked keeps the band.

(defun my/frame-style-id (frame)
  "The name the module knows FRAME's macOS window by, or nil.
A frame's title changes with its buffer, so the window is tagged once, while
its title is known, and found by the tag after that."
  (or (frame-parameter frame 'my/style-id)
      (let ((id (format "my/frame-%s" (frame-parameter frame 'window-id))))
        (when (ignore-errors (frame-style-tag (frame-parameter frame 'name) id))
          (set-frame-parameter frame 'my/style-id id)
          id))))

(defvar-local my/agent-field--remap nil
  "Face remap that hides the band, and the background it was made for.")

(defun my/agent-field--band (buffer show)
  "Show BUFFER's square band, or hide it under the field when SHOW is nil."
  (with-current-buffer buffer
    (let ((bg (face-attribute 'default :background)))
      (when (and my/agent-field--remap
                 (or show (not (equal (cdr my/agent-field--remap) bg))))
        (face-remap-remove-relative (car my/agent-field--remap))
        (setq my/agent-field--remap nil))
      (unless (or show my/agent-field--remap)
        (setq my/agent-field--remap
              (cons (face-remap-add-relative 'my/agent-input-face :background bg) bg))))))

(defun my/agent-field--spec (input)
  "Where the field goes over the docked INPUT window: its band rows, from the
blank row above the prompt to the blank row above the hints."
  (with-current-buffer (window-buffer input)
    (when-let* (((overlayp my/agent-input-overlay))
                (start (overlay-start my/agent-input-overlay)))
      (let* ((inside (window-inside-pixel-edges input))
             (wstart (window-start input))
             (above (cdr (window-text-pixel-size input wstart start nil nil nil t)))
             (total (cdr (window-text-pixel-size input wstart (point-max) nil nil nil t)))
             (row (with-selected-window input (default-line-height)))
             (top (+ (nth 1 inside) above))
             (bottom (min (nth 3 inside) (+ (nth 1 inside) (- total row))))
             (fg (face-attribute 'default :foreground))
             (border (or my/palette-border
                         (my/ui-blend (face-attribute 'default :background) fg 0.2))))
        (when (> bottom (+ top row))
          (list (- (nth 0 inside) 6) top
                (+ (- (nth 2 inside) (nth 0 inside)) 12) (- bottom top)
                my/palette-field-radius
                fg (if my/ui-dark 0.075 0.05)
                border (if my/ui-dark 0.55 0.12)))))))

(defun my/agent-field-sync ()
  "Draw the field over every docked agent input, on every frame."
  (dolist (frame (frame-list))
    (unless (or (frame-parent frame) (not (frame-visible-p frame)))
      (let ((styled (and (my/palette-style-p) (my/frame-style-id frame)))
            (specs nil) (buffers nil))
        (dolist (window (window-list frame 'no-minibuffer))
          (when (and (my/agent-dock--input-window-p window)
                     (with-current-buffer (window-buffer window)
                       (derived-mode-p 'agent-shell-mode)))
            (when-let* ((spec (and styled (ignore-errors (my/agent-field--spec window)))))
              (push spec specs)
              (push (window-buffer window) buffers))))
        ;; Switched off after fields were drawn: take them away.
        (when (and (not styled) (featurep 'frame-style-module)
                   (frame-parameter frame 'my/style-id))
          (ignore-errors (frame-style-fields (frame-parameter frame 'my/style-id) nil)))
        (let ((drawn (and styled (ignore-errors (frame-style-fields styled specs)))))
          (dolist (window (window-list frame 'no-minibuffer))
            (when (with-current-buffer (window-buffer window) (derived-mode-p 'agent-shell-mode))
              (my/agent-field--band (window-buffer window)
                                    (not (and drawn (memq (window-buffer window) buffers)))))))))))

(defvar my/agent-field--timer nil)

(defun my/agent-field--schedule (&rest _)
  "Redraw the fields once Emacs has laid the windows out."
  (when (timerp my/agent-field--timer) (cancel-timer my/agent-field--timer))
  (setq my/agent-field--timer
        (run-at-time 0 nil (lambda () (with-local-quit (ignore-errors (my/agent-field-sync)))))))

(advice-add 'my/agent-dock-sync :after #'my/agent-field--schedule)
(add-hook 'window-size-change-functions #'my/agent-field--schedule)
(when (fboundp 'my/ui-theme-changed)
  (advice-add 'my/ui-theme-changed :after #'my/agent-field--schedule))

(defun my/palette--top (frame-height)
  (round (* my/palette-top frame-height)))

(defun my/palette--parameters ()
  "Frame parameters of the palette, for `mini-frame-show-parameters'."
  (let ((frame (or (frame-parent) (selected-frame))))
    `((left . 0.5)
      (top . ,(my/palette--top (frame-pixel-height frame)))
      (width . ,my/palette-width)
      (height . 1)
      ;; With rounded corners the border is drawn round them, by the window.
      (child-frame-border-width . ,(if (my/palette-style-p) 0 1))
      (title . ,my/palette-title)
      (left-fringe . ,my/palette-pad)
      (right-fringe . ,my/palette-pad)
      (background-color . ,my/palette-surface))))

(defun my/palette-poshandler (info)
  "Place a key menu where the palette opens."
  (cons (/ (- (plist-get info :parent-frame-width) (plist-get info :posframe-width)) 2)
        (my/palette--top (plist-get info :parent-frame-height))))

(defun my/palette--which-key-dimensions (&rest _)
  "Lines and columns which-key may use: the palette's width, most of the height."
  (cons (max 8 (round (* 0.6 (frame-height))))
        (- (round (* my/palette-width (frame-width)))
           (/ (* 2 my/palette-pad) (frame-char-width)))))

(defface my/palette-label-face nil "The label of the palette's input row.")
(defface my/palette-icon-face nil "The icon of the palette's input row.")
(defface my/palette-count-face nil "The number of matches, at the right of the input row.")

(defvar my/palette-row-height 44 "Pixels of the input row; the text sits centred in it.")

(defun my/palette--tall (pixels)
  "An invisible glyph PIXELS tall, so its line gets that height with the
text centred.  It must sit in an overlay string or the buffer text: inside
a display string Emacs ignores it."
  (propertize " " 'display `(space :width (1) :height (,pixels) :ascent 62)))

(defun my/palette--prompt (prompt)
  "How PROMPT is drawn in the palette: an icon and a plain label.
\"M-x \" becomes \"Command\", \"Find file: \" becomes \"Find file\"."
  (let* ((text (string-trim prompt))
         (ex (equal text ":"))
         (question (string-match-p "(y or n)\\|(yes or no)" text))
         (label (cond (ex ":")
                      ((equal text "M-x") "Command")
                      (t (string-trim-right (string-remove-suffix ":" text)))))
         (icon (if (fboundp 'nerd-icons-codicon)
                   (my/tab--propo (nerd-icons-codicon (cond (ex "nf-cod-terminal")
                                                            (question "nf-cod-question")
                                                            (t "nf-cod-search"))
                                                      :face 'my/palette-icon-face))
                 "")))
    (concat (my/palette--tall my/palette-row-height)
            icon (propertize " " 'display '(space :width (12)))
            (propertize label 'face 'my/palette-label-face)
            ;; ":" runs straight into what is typed, as in Vim.
            (if ex "" (propertize " " 'display '(space :width (14)))))))

(defun my/palette--setup ()
  "Restyle the prompt when it opens in the palette."
  (when (frame-parent)
    (setq-local line-spacing 0.25)
    ;; A thin caret: a block cursor filled the whole tall input row.
    (setq-local cursor-type '(bar . 2)
                evil-normal-state-cursor '(bar . 2)
                evil-insert-state-cursor '(bar . 2)
                evil-emacs-state-cursor '(bar . 2))
    ;; No arrows at the edge of a long row: it simply ends.
    (setq-local fringe-indicator-alist '((truncation nil nil) (continuation nil nil)))
    ;; The prompt's own text is hidden and the new row drawn before it.
    (let ((end (minibuffer-prompt-end))
          (inhibit-read-only t))
      (when (> end (point-min))
        (let ((row (my/palette--prompt (buffer-substring-no-properties (point-min) end)))
              (overlay (make-overlay (point-min) (point-min) nil t)))
          (put-text-property (point-min) end 'display "")
          (overlay-put overlay 'before-string row))))
    ;; The palette resizes when its text changes; a prompt that starts empty
    ;; (:) would keep the height it had before the row grew.
    (when (fboundp 'mini-frame--resize-mini-frame)
      (ignore-errors (mini-frame--resize-mini-frame (selected-frame))))))

(defun my/palette--quiet-binding (binding)
  "Marginalia writes a command's keys after it as \" (<motion-state> SPC f z)\".
Keep only the keys, quiet: \"SPC f z\"."
  (when binding
    (propertize (concat "   " (replace-regexp-in-string
                               "\\`[ (]+\\|)\\'\\|<[a-z-]+-state> " "" binding))
                'face 'shadow)))
(with-eval-after-load 'marginalia
  (advice-add 'marginalia-annotate-binding :filter-return #'my/palette--quiet-binding))

(defun my/palette--candidates (display lines)
  "In the palette, lay out the matches under the input row: the count at the
row's right edge, a hairline, the matches, and a little air at the bottom."
  (if (not (frame-parent))
      (funcall display lines)
    (let* ((count (propertize (if (> vertico--total 0)
                                  (format "%d" vertico--total)
                                "No matches")
                              'face 'my/palette-count-face))
           (count-px (string-pixel-width count))
           ;; A line holding only a newline in a tiny font, its background
           ;; extended across: a hairline under the input row.
           (divider (propertize "\n" 'face `(:background ,my/palette-border :extend t
                                                          :height 0.08))))
      (move-overlay vertico--candidates-ov (point-max) (point-max))
      (overlay-put vertico--candidates-ov 'before-string
                   (concat #(" " 0 1 (cursor t))
                           (propertize " " 'display `(space :align-to (- right (,(+ count-px 4)))))
                           count "\n"
                           ;; The rounded field already sets the input apart.
                           (when lines
                             (if (my/palette-style-p)
                                 (propertize "\n" 'face '(:height 0.35))
                               divider))
                           (apply #'concat lines)
                           (my/palette--tall 8)))
      (vertico--resize-window (length lines)))))

(add-hook 'minibuffer-setup-hook #'my/palette--setup)

(use-package posframe :defer t)

;; The count moves from before the prompt ("1/5842 M-x") to the right edge.
(setq vertico-count-format nil)
(with-eval-after-load 'vertico
  (advice-add 'vertico--display-candidates :around #'my/palette--candidates))

(use-package mini-frame
  :defer t
  :init
  (setq mini-frame-show-parameters #'my/palette--parameters
        mini-frame-resize t
        mini-frame-background-color-function (lambda (&rest _) my/palette-surface)))

(use-package which-key-posframe
  :defer t
  :init
  (setq which-key-show-prefix nil            ; no "Following SPC" header line
        which-key-separator "  "               ; "f  +find", not "f : +find"
        which-key-add-column-padding 4         ; air between the columns
        which-key-posframe-poshandler #'my/palette-poshandler
        which-key-posframe-border-width 1
        which-key-posframe-parameters `((left-fringe . ,my/palette-pad)
                                        (right-fringe . ,my/palette-pad)))
  :config
  (advice-add 'which-key-posframe--max-dimensions :override #'my/palette--which-key-dimensions)
  (advice-add 'which-key-posframe--show-buffer :around #'my/palette--which-key-fit))

(defun my/palette--which-key-fit (show dimensions)
  "Let the key menu take the height of its keys: which-key-posframe asked
for its maximum, which left the card twice as tall as its contents."
  (cl-letf* ((posframe-show (symbol-function 'posframe-show))
             ((symbol-function 'posframe-show)
              (lambda (buffer &rest arguments)
                (apply posframe-show buffer (plist-put arguments :height nil)))))
    (funcall show dimensions)))

(use-package transient-posframe
  :defer t
  :init
  (setq transient-posframe-poshandler #'my/palette-poshandler
        transient-posframe-border-width 1
        transient-posframe-parameters `((left-fringe . ,my/palette-pad)
                                        (right-fringe . ,my/palette-pad))))

;; Toasts.

(defvar my/toast-buffer " *my/toast*")
(defvar my/toast-pass nil "Non-nil lets a message through to the echo area.")
(defvar my/toast--showing nil)
(defvar my/toast-ignore '("\\`Mark set" "\\`Mark activated" "\\`Mark saved"
                          "\\`Auto-saving" "\\`Quit\\'"
                          ;; Said by the key menu each time it opens.
                          "\\`Truncate long lines \\(en\\|dis\\)abled"
                          ;; agent-shell, each time a thread starts.
                          "\\`Created .*/transcripts/")
  "Messages not worth a toast.  They still go to *Messages*.")

(defun my/toast-usable-p ()
  (and (not noninteractive) (display-graphic-p) (fboundp 'posframe-workable-p)
       (posframe-workable-p) (not executing-kbd-macro)))

(defvar my/toast-margin 12 "Pixels between a toast and the frame's edges.")
(defvar my/toast-columns 40 "Width a toast's text wraps at, in columns.")

(defun my/toast-poshandler (info)
  "The bottom-right corner, out of the way of the chat input in the middle."
  (cons (- (plist-get info :parent-frame-width) (plist-get info :posframe-width)
           my/toast-margin)
        (- (plist-get info :parent-frame-height) (plist-get info :posframe-height)
           my/toast-margin)))

(defvar my/toast--held-until 0
  "Until when a message or error toast stays: hints don't replace it before then.")
(defvar my/toast--hint-shown nil "Non-nil while the toast on screen is a hint.")

(defun my/toast-hide-hint ()
  "Take away the hint toast, leaving a message or error toast alone."
  (when (and my/toast--hint-shown (fboundp 'posframe-hide))
    (setq my/toast--hint-shown nil)
    (posframe-hide my/toast-buffer)))

(defun my/toast (text &optional kind)
  "Show TEXT for a few seconds.  KIND `error' marks it and holds it longer;
KIND `hint' (eldoc's note about the code at point) gives way to the others."
  (unless (or my/toast--showing
              (and (eq kind 'hint) (< (float-time) my/toast--held-until)))
    (let* ((my/toast--showing t)
           (error-p (eq kind 'error))
           (hint-p (eq kind 'hint))
           (timeout (cond (error-p 6) (hint-p 5) (t 3)))
           ;; Narrow, so it fits in the corner: long lines wrap.
           (lines (split-string (string-fill (string-trim text) my/toast-columns) "\n"))
           (lines (if (> (length lines) 4) (append (seq-take lines 4) '("…")) lines))
           (icon (if (fboundp 'nerd-icons-codicon)
                     (my/tab--propo (nerd-icons-codicon (cond (error-p "nf-cod-error")
                                                              (hint-p "nf-cod-symbol_method")
                                                              (t "nf-cod-info"))
                                                        :face (if error-p 'error 'my/toast-icon-face)))
                   ""))
           ;; The toast's size and colour go under any faces the text has
           ;; (eldoc colours a signature), not over them.
           (lines (mapcar (lambda (line)
                            (let ((line (copy-sequence line)))
                              (add-face-text-property 0 (length line) 'my/toast-face t line)
                              line))
                          lines))
           (indent (propertize " " 'display '(space :width (22))))
           ;; Short lines in a small font above and below give the card air.
           (air (propertize " \n" 'face '(:height 0.35)))
           (body (concat air
                         icon (propertize " " 'display '(space :align-to (22)))
                         (string-join lines (concat "\n" indent))
                         "\n" (propertize " " 'face '(:height 0.35)))))
      (setq my/toast--hint-shown hint-p)
      (unless hint-p (setq my/toast--held-until (+ (float-time) timeout)))
      (posframe-show my/toast-buffer
                     :string body
                     :poshandler #'my/toast-poshandler
                     :background-color my/palette-surface
                     :foreground-color (face-attribute 'default :foreground)
                     :internal-border-width 1
                     :internal-border-color (if error-p
                                                (face-attribute 'error :foreground)
                                              my/palette-border)
                     :left-fringe 10
                     :right-fringe 10
                     :max-width (+ my/toast-columns 4)
                     :lines-truncate t
                     :timeout timeout
                     :accept-focus nil))))

(defun my/toast-message (text)
  "For `set-message-functions': show TEXT as a toast instead of in the echo area."
  (cond ((or my/toast-pass (not (my/toast-usable-p)) (string-blank-p text)) nil)
        ((seq-some (lambda (re) (string-match-p re text)) my/toast-ignore) t)
        ;; The echo of a key sequence being typed ("SPC-", "SPC f (C-h for
        ;; help)"): which-key shows the keys already.
        ((key-valid-p (string-remove-suffix
                       "-" (string-trim (replace-regexp-in-string "(C-h for help)" "" text))))
         t)
        (t (ignore-errors (my/toast text)) t)))

(defun my/toast-error (data context caller)
  "For `command-error-function': errors as toasts.  Quitting, and errors
while a prompt is open, keep Emacs's own display."
  (if (or (memq (car data) '(quit minibuffer-quit))
          (active-minibuffer-window)
          (not (my/toast-usable-p)))
      (command-error-default-function data context caller)
    (let ((text (concat (or context "") (error-message-string data))))
      (let ((inhibit-message t)) (message "%s" text))  ; keep it in *Messages*
      (ignore-errors (my/toast text 'error)))))

;; Eldoc's hint about the code at point (a function's arguments, a variable's
;; doc) shows as a toast too, out of the way in the corner.  It changes as the
;; cursor moves, so it gives way to a message or error still on screen, and goes
;; away when the cursor reaches code with nothing to say.
(defun my/eldoc-toast (docs _interactive)
  "For `eldoc-display-functions': show DOCS as a hint toast."
  (when (my/toast-usable-p)
    (if (null docs)
        (my/toast-hide-hint)
      (ignore-errors
        (my/toast (mapconcat (lambda (doc) (string-trim (car doc))) docs "\n") 'hint)))))

(with-eval-after-load 'eldoc
  (setq-default eldoc-display-functions
                (cons #'my/eldoc-toast
                      (remq 'eldoc-display-in-echo-area
                            (default-value 'eldoc-display-functions)))))

;; Evil announced every state change ("-- INSERT --"), which would be a toast
;; each time; the mode line already shows the state.
(setq evil-echo-state nil)

(define-minor-mode my/palette-mode
  "Prompts and key menus in a floating palette, messages as toasts."
  :global t
  (if my/palette-mode
      (progn
        (my/palette-faces)
        (mini-frame-mode 1)
        (require 'which-key-posframe)
        (which-key-posframe-mode 1)
        (with-eval-after-load 'transient
          (when my/palette-mode
            (require 'transient-posframe)
            (transient-posframe-mode 1)))
        (setq set-message-functions '(set-minibuffer-message my/toast-message)
              command-error-function #'my/toast-error))
    (ignore-errors (mini-frame-mode -1))
    (when (featurep 'which-key-posframe) (which-key-posframe-mode -1))
    (when (featurep 'transient-posframe) (transient-posframe-mode -1))
    (setq set-message-functions '(set-minibuffer-message)
          command-error-function #'command-error-default-function)
    (when (fboundp 'posframe-hide) (posframe-hide my/toast-buffer))))

(unless noninteractive
  (add-hook 'emacs-startup-hook
            (lambda () (when (display-graphic-p) (my/palette-mode 1)))))

;;; Permission card ------------------------------------------------------------

;; When an agent asks for permission (to run a command, edit a file, fetch a
;; page), agent-shell writes a dialog into the conversation and scrolls down to
;; it.  With the input docked, the request shows instead as a card floating
;; just above the input field, in that thread's column, wherever the
;; conversation is scrolled to, tinted with the theme's warning colour so it
;; reads as waiting on you.  It stays until the request is answered.
;;   y  allow    !  always allow    n  reject (and stop the turn)    v  view diff
;; The keys answer from the input while the draft is empty; with something
;; typed they type as usual, and up in the conversation they keep their usual
;; meaning (n is the next search match there).  The conversation shows the
;; tool call itself, not a second copy of the request.
;; A thread whose input isn't docked keeps agent-shell's own behaviour.

(defvar my/permission-card-gap 8 "Pixels between the card and the input field.")
(defvar my/permission--shown (make-hash-table :test #'eq)
  "Thread buffer -> what its card last showed, to redraw only on change.")

(defun my/permission--pending (thread)
  "THREAD's unanswered permission requests, as (TOOL-CALL-ID . TOOL-CALL)."
  (with-current-buffer thread
    (when-let* ((state (ignore-errors (agent-shell--state))))
      (let (pending)
        (map-do (lambda (id tool-call)
                  (when (map-elt tool-call :permission-request-id)
                    (push (cons id tool-call) pending)))
                (map-elt state :tool-calls))
        (nreverse pending)))))

(defun my/permission--draft-empty-p ()
  (when-let* ((process (get-buffer-process (current-buffer))))
    (>= (marker-position (process-mark process)) (point-max))))

(defun my/permission--action (tool-call kind)
  (seq-find (lambda (action) (equal (map-elt action :kind) kind))
            (map-elt tool-call :permission-actions)))

(defun my/permission-answer (kind)
  "Answer the current thread's oldest permission request with KIND, or
`view' to open its diff.  Returns nil when there is nothing to answer."
  (when-let* (((derived-mode-p 'agent-shell-mode))
              (pending (car (my/permission--pending (current-buffer))))
              (state (agent-shell--state)))
    (let ((tool-call-id (car pending))
          (tool-call (cdr pending)))
      (if (eq kind 'view)
          (when (map-elt tool-call :diffs)
            (call-interactively
             (agent-shell--make-diff-viewing-function
              :diffs (map-elt tool-call :diffs)
              :actions (map-elt tool-call :permission-actions)
              :client (map-elt state :client)
              :request-id (map-elt tool-call :permission-request-id)
              :state state
              :tool-call-id tool-call-id))
            t)
        (when-let* ((action (my/permission--action tool-call kind)))
          (agent-shell--send-permission-response
           :client (map-elt state :client)
           :request-id (map-elt tool-call :permission-request-id)
           :option-id (map-elt action :option-id)
           :state state
           :tool-call-id tool-call-id
           :message-text (format "Selected: %s" (map-elt action :option)))
          ;; As agent-shell does: a rejected step stops the turn, so you can
          ;; say what to do instead.
          (when (equal kind "reject_once")
            (agent-shell-interrupt t))
          t)))))

(defvar-keymap my/permission-keys-mode-map)

(define-minor-mode my/permission-keys-mode
  "Keys that answer a pending permission request (see the card)."
  :keymap my/permission-keys-mode-map)

(defun my/permission--key (kind)
  "A command answering with KIND, or doing what the key does otherwise."
  (lambda ()
    (interactive)
    (unless (and (my/agent-dock--input-window-p (selected-window))
                 (my/permission--draft-empty-p)
                 (my/permission-answer kind))
      (let ((my/permission-keys-mode nil))
        (when-let* ((command (key-binding (this-command-keys-vector))))
          (call-interactively command))))))

(keymap-set my/permission-keys-mode-map "y" (my/permission--key "allow_once"))
(keymap-set my/permission-keys-mode-map "!" (my/permission--key "allow_always"))
(keymap-set my/permission-keys-mode-map "n" (my/permission--key "reject_once"))
(keymap-set my/permission-keys-mode-map "v" (my/permission--key 'view))
(with-eval-after-load 'evil
  (evil-make-overriding-map my/permission-keys-mode-map nil))

(defun my/permission--clean-title (tool-call width)
  "What TOOL-CALL wants to do, as at most four lines of WIDTH columns."
  (let* ((title (or (ignore-errors (agent-shell--permission-title :tool-call tool-call))
                    (map-elt tool-call :title) ""))
         ;; The title is markdown: drop the code fences around a command.
         (lines (seq-remove (lambda (line) (or (string-match-p "\\`\\s-*```" line)
                                               (string-blank-p line)))
                            (split-string (substring-no-properties title) "\n")))
         (lines (mapcar (lambda (line) (truncate-string-to-width line width nil nil "…"))
                        lines)))
    (if (> (length lines) 4) (append (seq-take lines 3) '("…")) lines)))

(defun my/permission--card-text (pending columns)
  (let* ((tool-call (cdr (car pending)))
         (warning (car (my/permission--colors)))
         (key (lambda (text) (propertize text 'face `(:foreground ,warning :weight bold))))
         (dim (lambda (text) (propertize text 'face 'shadow)))
         (icon (if (fboundp 'nerd-icons-codicon)
                   (my/tab--propo (nerd-icons-codicon "nf-cod-shield" :face 'warning))
                 "⚠"))
         (count (when (cdr pending) (format "1 of %d" (length pending))))
         (indent (propertize " " 'display '(space :width (26))))
         (air (propertize " \n" 'face '(:height 0.4)))
         (choices
          (delq nil
                (list (and (my/permission--action tool-call "allow_once")
                           (concat (funcall key "y") (funcall dim " allow")))
                      (and (my/permission--action tool-call "allow_always")
                           (concat (funcall key "!") (funcall dim " always allow")))
                      (and (my/permission--action tool-call "reject_once")
                           (concat (funcall key "n") (funcall dim " reject")))
                      (and (map-elt tool-call :diffs)
                           (concat (funcall key "v") (funcall dim " view diff")))))))
    (concat
     air
     icon (propertize " " 'display '(space :align-to (26)))
     (propertize "Permission needed" 'face '(:inherit warning :weight bold))
     (when count
       (concat (propertize " " 'display `(space :align-to (- right ,(+ 2 (length count)))))
               (funcall dim count)))
     "\n"
     (mapconcat (lambda (line) (concat indent (propertize line 'face 'default)))
                (my/permission--clean-title tool-call (- columns 6))
                "\n")
     "\n" air
     indent (string-join choices (funcall dim "     "))
     "\n" (propertize " " 'face '(:height 0.4)))))

(defun my/permission--colors ()
  "The card's (WARNING BACKGROUND BORDER): the palette's surface warmed with
the theme's warning colour, and a border in that colour."
  (let ((warning (or (face-attribute 'warning :foreground nil t) "#ecbe7b")))
    (list warning
          (my/ui-blend my/palette-surface warning (if my/ui-dark 0.13 0.10))
          (my/ui-blend my/palette-surface warning 0.75))))

(defun my/permission--card-buffer (thread)
  (format " *my/permission %s*" (buffer-name thread)))

(defun my/permission--hide (thread)
  (when (fboundp 'posframe-hide)
    (posframe-hide (my/permission--card-buffer thread)))
  (remhash thread my/permission--shown))

(defun my/permission-card-update (thread)
  "Show THREAD's card above its docked input, or take it away."
  (let* ((pending (and (buffer-live-p thread) (my/permission--pending thread)))
         (input (and pending my/agent-dock-input (my/agent-dock-input-window thread))))
    (when (buffer-live-p thread)
      (with-current-buffer thread
        (unless (eq (and pending t) my/permission-keys-mode)
          (my/permission-keys-mode (if pending 1 -1))
          (when (fboundp 'evil-normalize-keymaps) (evil-normalize-keymaps)))))
    (if (not (and input (window-live-p input)
                  (eq (window-frame input) (selected-frame))
                  (my/toast-usable-p) my/palette-surface))
        (my/permission--hide thread)
      (let* ((spec (ignore-errors (my/agent-field--spec input)))
             (inside (window-inside-pixel-edges input))
             (x (if spec (nth 0 spec) (nth 0 inside)))
             (top (if spec (nth 1 spec) (nth 1 inside)))
             (width (if spec (nth 2 spec) (- (nth 2 inside) (nth 0 inside))))
             (columns (max 20 (/ (- width 24) (frame-char-width))))
             (text (my/permission--card-text pending columns))
             (colors (my/permission--colors))
             (key (list text x top columns colors)))
        (unless (equal key (gethash thread my/permission--shown))
          (puthash thread key my/permission--shown)
          (let* ((title (format "my/permission-%s" (buffer-name thread)))
                 (styled (my/palette-style-p))
                 (frame
                  (posframe-show (my/permission--card-buffer thread)
                                 :string text
                                 :poshandler
                                 (lambda (info)
                                   (cons x (max 0 (- top (plist-get info :posframe-height)
                                                     my/permission-card-gap))))
                                 :width columns :min-width columns
                                 :background-color (nth 1 colors)
                                 :foreground-color (face-attribute 'default :foreground)
                                 :internal-border-width (if styled 0 1)
                                 :internal-border-color (nth 2 colors)
                                 :left-fringe 12 :right-fringe 12
                                 :lines-truncate t
                                 :override-parameters `((title . ,title))
                                 :accept-focus nil)))
            (when (and styled (frame-live-p frame))
              (ignore-errors (frame-style-round title my/palette-radius (nth 2 colors) 1.5)))))))))

(defun my/permission-refresh ()
  "Bring every thread's card in line with its requests and windows."
  (maphash (lambda (thread _) (unless (buffer-live-p thread) (my/permission--hide thread)))
           my/permission--shown)
  (dolist (buffer (buffer-list))
    (when (with-current-buffer buffer (derived-mode-p 'agent-shell-mode))
      (ignore-errors (my/permission-card-update buffer)))))

(defvar my/permission--timer nil)
(defun my/permission--refresh-soon (&rest _)
  (when (timerp my/permission--timer) (cancel-timer my/permission--timer))
  (setq my/permission--timer
        (run-at-time 0 nil (lambda () (with-local-quit (my/permission-refresh))))))

(defun my/permission--subscribe ()
  (dolist (event '(permission-request permission-response turn-complete))
    (agent-shell-subscribe-to :shell-buffer (current-buffer) :event event
                              :on-event #'my/permission--refresh-soon)))
(add-hook 'agent-shell-mode-hook #'my/permission--subscribe)
(add-hook 'kill-buffer-hook (lambda () (when (derived-mode-p 'agent-shell-mode)
                                         (my/permission--hide (current-buffer)))))

;; The card follows the input field: redraw it whenever the fields are.
(advice-add 'my/agent-field-sync :after #'my/permission--refresh-soon)
(add-hook 'window-selection-change-functions #'my/permission--refresh-soon)

;; agent-shell asks this before writing its dialog into the conversation; a
;; non-nil answer means the request is handled elsewhere, here by the card.
;; Threads without a docked input get the dialog as usual.
(defun my/permission--responder (permission)
  (let* ((tool-call (map-elt permission :tool-call))
         (thread (seq-find (lambda (buffer)
                             (with-current-buffer buffer
                               (and (derived-mode-p 'agent-shell-mode)
                                    (seq-some (lambda (entry) (equal (cdr entry) tool-call))
                                              (ignore-errors
                                                (map-elt (agent-shell--state) :tool-calls))))))
                           (buffer-list))))
    (when (and thread my/agent-dock-input (my/agent-dock-input-window thread))
      (my/permission--refresh-soon)
      t)))
(setq agent-shell-permission-responder-function #'my/permission--responder)

(defun my/permission--no-jump (jump &rest arguments)
  "Don't scroll a docked thread down to its permission dialog: the card
shows the request.  Asked for by its key, the jump still happens."
  (if (and (not (eq this-command 'agent-shell-jump-to-latest-permission-button-row))
           (derived-mode-p 'agent-shell-mode)
           my/agent-dock-input
           (my/agent-dock-input-window (current-buffer)))
      t
    (apply jump arguments)))
(with-eval-after-load 'agent-shell
  (advice-add 'agent-shell-jump-to-latest-permission-button-row :around #'my/permission--no-jump))

;;; Leader keys -----------------------------------------------------------------

(defun my/window (direction)
  (let ((command (intern (format "windmove-%s" direction))))
    (lambda () (interactive) (ignore-errors (funcall command)))))

(defun my/close-buffer ()
  "SPC q: hide an agent, close a utility window, otherwise kill the buffer.
In a tab that is about this buffer, the tab closes too and the one you were
on before comes back; a thread keeps running in the sidebar.  The last tab
stays.  It never quits Emacs: use :qa for that."
  (interactive)
  (let* ((buffer (current-buffer))
         (own-tab (and (cdr (funcall tab-bar-tabs-function))
                       (eq (my/tab--buffer (tab-bar--current-tab)) buffer)))
         (utility (or (derived-mode-p 'special-mode 'comint-mode 'eat-mode 'dired-mode)
                      (window-parameter nil 'quit-restore))))
    (cond ((and own-tab (derived-mode-p 'agent-shell-mode))
           (tab-bar-close-tab))
          ((and own-tab utility)
           (tab-bar-close-tab)
           (bury-buffer buffer))
          (own-tab
           ;; Only once the buffer is gone: saving it can be cancelled.
           (kill-current-buffer)
           (unless (buffer-live-p buffer) (tab-bar-close-tab)))
          ((derived-mode-p 'agent-shell-mode) (my/agent-toggle))
          (utility (quit-window))
          (t (kill-current-buffer)))))

(use-package general
  :config
  ;; Window movement: C-h/j/k/l, as in Neovim.  Help moves to SPC h.
  (general-define-key
   :states '(normal visual motion) :keymaps 'override
   "C-h" (my/window 'left) "C-j" (my/window 'down)
   "C-k" (my/window 'up)   "C-l" (my/window 'right))
  ;; Global normal-state keys.  Modes with their own meaning for a key keep it
  ;; (magit's `gr' still refreshes, for example).
  (general-define-key
   :states 'normal
   "C-n" #'my/threads-sidebar-toggle     ; where NvChad has nvim-tree
   "[p" #'my/harpoon-prev  "]p" #'my/harpoon-next   ; H / L move between tabs
   "-" #'dired-jump        "_" #'my/dired-project-root
   "gd" #'xref-find-definitions
   "gr" #'xref-find-references
   "gl" #'flymake-show-buffer-diagnostics
   "[d" #'flymake-goto-prev-error "]d" #'flymake-goto-next-error
   "[h" #'diff-hl-previous-hunk   "]h" #'diff-hl-next-hunk)
  ;; In dired `-' goes up a directory, as in oil.
  (general-define-key
   :states 'normal :keymaps 'dired-mode-map
   "-" #'dired-up-directory)
  ;; Leave an agent prompt without going to normal state first.
  (general-define-key
   :states 'insert :keymaps 'agent-shell-mode-map
   "C-h" (my/window 'left) "C-j" (my/window 'down)
   "C-k" (my/window 'up)   "C-l" (my/window 'right))
  ;; H / L: the tab on the left / right, everywhere, over each mode's own H
  ;; and L.  In EWW, back and forward move to [ and ] (see the Web section).
  (general-define-key
   :states '(normal motion) :keymaps 'override
   "H" #'tab-bar-switch-to-prev-tab
   "L" #'tab-bar-switch-to-next-tab)
  ;; <c-.> toggles the agent from any state.
  (general-define-key
   :states '(normal visual insert motion emacs) :keymaps 'override
   "C-." #'my/agent-toggle)

  (general-create-definer my/leader
    :states '(normal visual motion) :keymaps 'override :prefix "SPC")

  (my/leader
    "SPC" '(execute-extended-command :wk "M-x")
    "q" '(my/close-buffer :wk "close buffer")
    ";" '(my/toggle-terminal :wk "terminal")
    "/" '(my/comment-toggle :wk "comment")
    "h" '(:keymap help-map :wk "help")
    "w" '(my/welcome :wk "welcome screen")

    ;; Harpoon
    "s" '(my/leader-s :wk "pin file | sf files | sg grep")
    "e" '(my/harpoon-menu :wk "pinned files")
    "1" '((lambda () (interactive) (my/harpoon-go 1)) :wk "pin 1")
    "2" '((lambda () (interactive) (my/harpoon-go 2)) :wk "pin 2")
    "3" '((lambda () (interactive) (my/harpoon-go 3)) :wk "pin 3")
    "4" '((lambda () (interactive) (my/harpoon-go 4)) :wk "pin 4")
    "5" '((lambda () (interactive) (my/harpoon-go 5)) :wk "pin 5")
    "6" '((lambda () (interactive) (my/harpoon-go 6)) :wk "pin 6")
    "7" '((lambda () (interactive) (my/harpoon-go 7)) :wk "pin 7")
    "8" '((lambda () (interactive) (my/harpoon-go 8)) :wk "pin 8")
    "9" '((lambda () (interactive) (my/harpoon-go 9)) :wk "pin 9")

    ;; Find (NvChad Telescope keys)
    "f" '(:ignore t :wk "find")
    "fs" '(save-buffer :wk "save file")
    "ff" '(my/find-files :wk "files")
    "fw" '(consult-ripgrep :wk "grep")
    "fb" '(consult-buffer :wk "buffers")
    "fo" '(consult-recent-file :wk "recent files")
    "fz" '(consult-line :wk "lines in buffer")
    "fp" '(project-switch-project :wk "projects")
    "fm" '(eglot-format-buffer :wk "format")

    ;; Agents (sidekick keys)
    "a" '(:ignore t :wk "agents")
    "ac" '(my/agent-toggle :wk "toggle agent")
    "af" '(agent-shell :wk "focus agent")
    "aa" '(my/threads :wk "threads")
    "au" '(my/threads-goto-attention :wk "thread that wants attention")
    "al" '(my/threads-sidebar-toggle :wk "threads sidebar")
    "aj" '(my/threads-next :wk "next thread")
    "ak" '(my/threads-prev :wk "previous thread")
    "an" '(my/agent-new :wk "new session")
    "am" '(my/agent-select :wk "new thread, pick agent")
    "aM" '(my/agent-set-default :wk "pick default agent")
    "at" '(agent-shell-new-worktree-shell :wk "new worktree + session")
    "ar" '(agent-shell-resume-session :wk "resume session")
    "ab" '(agent-shell-send-current-file :wk "add current file")
    "as" '(agent-shell-send-dwim :wk "send selection")
    "ap" '(agent-shell-prompt-compose :wk "compose prompt")
    "aR" '(my/agent-review-branch :wk "review branch")
    "aH" '(my/agent-full-history :wk "load full history")
    "ao" '(agent-shell-open-transcript :wk "open transcript")
    "ah" '(agent-shell-help-menu :wk "agent menu")

    ;; OpenCode (opencode.nvim keys)
    "o" '(:ignore t :wk "new thread with")
    "oo" '(my/agent-start-opencode :wk "OpenCode")
    "oc" '(my/agent-start-claude :wk "Claude Code")
    "op" '(my/agent-start-pi :wk "Pi")
    "ox" '(my/agent-start-codex :wk "Codex")
    "oa" '(agent-shell-prompt-compose :wk "ask")
    "os" '(agent-shell-send-dwim :wk "send this")

    ;; Git (fugitive keys)
    "g" '(:ignore t :wk "git")
    "gs" '(magit-status :wk "status")
    "ga" '(my/git-add-file :wk "add file")
    "gA" '(my/git-add-all :wk "add all")
    "gc" '(my/git-commit :wk "commit")
    "gm" '(my/agent-smart-commit :wk "commit message (agent)")
    "gv" '(my/git-verify :wk "pre-commit")
    "gp" '(my/git-push :wk "push")
    "gd" '(magit-diff-unstaged :wk "diff")
    "gl" '(magit-log-current :wk "log")
    "gf" '(my/git-fetch :wk "fetch")
    "gF" '(magit-pull :wk "pull")
    "gS" '(magit-stash :wk "stash")
    "gb" '(:ignore t :wk "branch")
    "gbn" '(magit-branch-and-checkout :wk "new branch")
    "gbc" '(magit-checkout :wk "checkout")
    "gbl" '(magit-show-refs :wk "list branches")
    "gbb" '(magit-blame-addition :wk "blame")
    "lg" '(magit-status :wk "git status")

    ;; Code (lspsaga keys)
    "rn" '(eglot-rename :wk "rename")
    "c" '(:ignore t :wk "code")
    "ca" '(eglot-code-actions :wk "code action")
    "cd" '(xref-find-definitions-other-window :wk "definition in split")
    "co" '(consult-imenu :wk "outline")

    ;; Web
    "b" '(:ignore t :wk "web")
    "bb" '(my/web-open-rich :wk "browser (embedded WebKit)")
    "bt" '(my/web-open :wk "text browser (EWW)")
    "bx" '(my/web-open-external :wk "system browser")
    "bw" '(appine :wk "show the browser window")
    "bq" '(appine-kill :wk "close the browser")
    "bl" '(eww-list-buffers :wk "open text pages")

    ;; Tabs: one per track of work, the way tmux windows were used.
    "t" '(:ignore t :wk "tabs / toggles")
    "tm" '(tab-switch :wk "switch tab")
    "tn" '(tab-new :wk "new tab")
    "tc" '(tab-close :wk "close tab")
    "tr" '(tab-rename :wk "rename tab")
    "th" '(consult-theme :wk "themes")
    "tv" '(variable-pitch-mode :wk "proportional font")
    "tl" '(display-line-numbers-mode :wk "line numbers")))

;;; init.el ends here
