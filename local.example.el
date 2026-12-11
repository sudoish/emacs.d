;;; local.el --- settings for this machine only -*- lexical-binding: t; -*-

;; Copy this file to local.el and edit it.  local.el is not in the repo, and
;; init.el loads it before anything else, so these `setq's win over its defaults.

;; The agent new threads start with: 'opencode (the default), 'claude-code,
;; 'codex or 'pi.  Its command must be installed (see INSTALL.md).
;; (setq my/default-agent 'claude-code)

;; The project the threads sidebar falls back to when the current buffer has
;; none: where your OpenCode crew lives, if you use one.
;; (setq my/threads-home (expand-file-name "~/dev/my-crew-home/"))

;; The prompt SPC a R sends to review a branch.  The default is
;; prompts/review-branch.md in this repo.
;; (setq my/review-branch-template "~/my-prompts/review-branch.md")

;; Fonts.  The defaults are JetBrainsMono Nerd Font at 15pt and Avenir Next;
;; the icons in the sidebar and toasts need a Nerd Font.
;; (setq my/font "JetBrainsMono Nerd Font"
;;       my/font-height 140
;;       my/prose-font "Avenir Next")

;;; local.el ends here
