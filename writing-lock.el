;;; writing-lock.el --- Writing tool to keep your delete key unused  -*- lexical-binding: t; -*-
;; Copyright © 2026-27 C Reape

;; Author: C Reape
;; Assisted-by: GPT:GPT-6
;; URL: to add
;; Package-Version: 20261222.0
;; Version: 0.0.1
;; Keywords: writing

;;; Commentary:
;; A simple package that uses read-only mode to prevent you from editing while you type.
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; I'm horrible at writing stuff without using that darned Backspace key, which sometimes cramps how much I can get done in one session.
;; So I wrote this to fix that issue. When enabled, you cannot use any Evil-mode editing commands before the end of the buffer.
;; Right now, this just prevents you from using Evil-mode edit motions, though I fully intend to make it so that it works regardless of whether you use Evil or not.
;; Changelog:
;; Ver 0.0.1: confirmed working in Doom Emacs 31.1
;; To do:
;;; Add non-Evil compat
;;; Make it so you have a buffer local function so that you can modify the word count without customizing the mode itself
;;; Make it so that you can set a DEFAULT per buffer
;;; Code:
; define a custom group and setting so that you can customize the number of words
; TODO: make this custom a default
(defgroup writing-lock nil
  "Append-only writing protection."
  :group 'convenience)

(defcustom writing-lock-word-goal 500
  "Number of words required to unlock the buffer."
  :type 'integer
  :group 'writing-lock)

;;; Internal variables

(defvar-local writing-lock--active nil)
(defvar-local writing-lock--unlocked nil)
(defvar-local writing-lock--word-count 0)
(defvar-local writing-lock--original-read-only nil)

;; This function counts the words that are added.
;; It uses widen to show the whole buffer so that ALL words are counted.
(defun writing-lock--count-words ()
  "Count words throughout the buffer."
  (save-restriction
    (widen)
    (how-many "\\w+" (point-min) (point-max))))

;;; writing-lock--allow-append is the function that allows the text to be appended to

(defun writing-lock--allow-append (original &rest args)
  "Allow ORIGINAL insertion command only at the end of a locked buffer. ARGS is the text being inserted."
  (if (and writing-lock--active
           (not writing-lock--unlocked)
           (= (point) (point-max)))
      (let ((inhibit-read-only t))
        (apply original args))
    (apply original args)))

;; Only insertion commands receive permission to bypass read-only.
;; TODO add vanilla insert motions
(dolist (command '(self-insert-command
                   newline
                   newline-and-indent
                   electric-newline-and-maybe-indent
                   org-self-insert-command))
  (advice-add command :around #'writing-lock--allow-append))

;;; Updates the word count for the minibuffer lighter.

(defun writing-lock--after-change (&rest _)
  "Update word count after an insertion."
  (unless writing-lock--unlocked
    (setq writing-lock--word-count
          (writing-lock--count-words))

    (when (>= writing-lock--word-count
              writing-lock-word-goal)
      (writing-lock--unlock))))

;;; Unlocks the buffer after 'writing-word-count-goal is reached.

(defun writing-lock--unlock ()
  "Unlock the buffer after reaching the word goal."
  (setq writing-lock--unlocked t
        buffer-read-only writing-lock--original-read-only)

  (remove-hook 'after-change-functions
               #'writing-lock--after-change t)

  (force-mode-line-update))

;;; Adds a WC-mode style lighter to the mode line.
;;; Potential TODO: add customizability?

(defun writing-lock--lighter ()
  "Return the writing progress indicator."
  (format " WLock[%d/%d%s]"
          writing-lock--word-count
          writing-lock-word-goal
          (if writing-lock--unlocked
              " UNLOCKED"
            "")))

;;; The functions that handle the reset if writing-lock-mode is on when revert-buffer is ran

(defun writing-lock--reset ()
  "Reset the writing session."
  (remove-hook 'after-change-functions
               #'writing-lock--after-change t)

  (remove-hook 'before-revert-hook
               #'writing-lock--reset t)

  (remove-hook 'kill-buffer-hook
               #'writing-lock--reset t)

  (setq buffer-read-only writing-lock--original-read-only
        writing-lock--active nil
        writing-lock--unlocked nil
        writing-lock--word-count 0
        writing-lock-mode nil)

  (force-mode-line-update))

(defun writing-lock--start ()
  "Initialize a new writing session."
  (unless (and (integerp writing-lock-word-goal)
               (> writing-lock-word-goal 0))
    (user-error "Word goal must be a positive integer"))

  (widen)

  (setq writing-lock--original-read-only buffer-read-only
        writing-lock--active t
        writing-lock--unlocked nil
        writing-lock--word-count
        (writing-lock--count-words))

  (if (>= writing-lock--word-count
          writing-lock-word-goal)

      (setq writing-lock--unlocked t)

    ;; Make it so that what was written cannot be written over.
    ;; TODO: check to see if this actually works
    (setq buffer-read-only t)

    (add-hook 'after-change-functions
              #'writing-lock--after-change nil t))

  ;; Revert and killing end the session.
  (add-hook 'before-revert-hook
            #'writing-lock--reset nil t)

  (add-hook 'kill-buffer-hook
            #'writing-lock--reset nil t)

  ;; Start at the end of the buffer.
  (goto-char (point-max))

  (force-mode-line-update))

;;; Make a minor mode.
;;;###autoload
(define-minor-mode writing-lock-mode
  "Protect existing writing while allowing append-only insertion.

The session ends when the buffer is reverted or killed.
Reaching the word goal automatically unlocks the buffer."
  :init-value nil
  :lighter (:eval (writing-lock--lighter))

  (if writing-lock-mode
      (unless writing-lock--active
        (writing-lock--start))

    ;; Do not permit manual deactivation.
    (when writing-lock--active
      (setq writing-lock-mode t)
      (message
       "Writing Lock cannot be disabled; revert the buffer instead."))))

(provide 'writing-lock)

;;; writing-lock.el ends here
