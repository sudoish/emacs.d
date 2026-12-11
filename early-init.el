;;; early-init.el --- runs before the first frame is drawn -*- lexical-binding: t; -*-

;; Fewer garbage collections during startup and while agents stream output.
(setq gc-cons-threshold (* 64 1024 1024)
      read-process-output-max (* 4 1024 1024))

;; Emacs 31.1's bundled native compiler works out the macOS version from the
;; Darwin version and gets "18.0" on macOS 27, which clang rejects.  Telling it
;; the real version fixes native compilation.  It's the default target anyway,
;; so programs started from Emacs build as they would from a terminal.
(when (and (eq system-type 'darwin) (not (getenv "MACOSX_DEPLOYMENT_TARGET")))
  (setenv "MACOSX_DEPLOYMENT_TARGET"
          (string-trim (shell-command-to-string "sw_vers -productVersion"))))

;; Emacs 31 warns at every start about older packages that lack a
;; lexical-binding cookie (evil-commentary).  Nothing to act on.
(setq warning-suppress-log-types '((files missing-lexbind-cookie)))

;; A clean frame from the first paint: no toolbar, no scroll bars, dark titlebar.
(push '(tool-bar-lines . 0) default-frame-alist)
(push '(vertical-scroll-bars) default-frame-alist)
(push '(ns-transparent-titlebar . t) default-frame-alist)
(push '(ns-appearance . dark) default-frame-alist)
(push '(width . 190) default-frame-alist)
(push '(height . 56) default-frame-alist)

;; No echo area under the windows: frames have no minibuffer of their own, and
;; Emacs keeps it in a separate frame, made transparent and out of sight from the
;; start (see "No echo area" in init.el).  Only in the macOS app: a terminal
;; frame needs its echo area.  To get it back in the app too, delete this form.
(when (eq initial-window-system 'ns)
  (push '(minibuffer . nil) default-frame-alist)
  (setq minibuffer-frame-alist
        '((alpha . 0) (left . -2000) (top . -2000) (width . 1) (height . 1)
          (undecorated . t))))

(setq inhibit-startup-screen t
      frame-inhibit-implied-resize t
      frame-resize-pixelwise t)

;;; early-init.el ends here
