;;; find-func.el --- find the definition of the Emacs Lisp function near point

;; Copyright (C) 1997, 1999, 2001, 2002, 2003, 2004,
;;   2006 Free Software Foundation, Inc.

;; Author: Jens Petersen <petersen@kurims.kyoto-u.ac.jp>
;; Maintainer: petersen@kurims.kyoto-u.ac.jp
;; Keywords: emacs-lisp, functions, variables
;; Created: 97/07/25

;; This file is part of XEmacs.

;; XEmacs is free software; you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation; either version 2, or (at your option)
;; any later version.

;; XEmacs is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with XEmacs; see the file COPYING.  If not, write to the 
;; Free Software Foundation, Inc., 51 Franklin Street, Fifth Floor,
;; Boston, MA 02110-1301, USA.

;;; Synched up with: FSF 22.0.50

;;; Commentary:
;;
;; The funniest thing about this is that I can't imagine why a package
;; so obviously useful as this hasn't been written before!!
;; 
;; The default keybindings are the ones protected by autoload cookies at
;; the bottom of this file.  It does pretty much what you would expect,
;; putting the cursor at the definition of the function or variable at
;; point.
;;
;; In XEmacs the source filename of every dumped or loaded Lisp symbol
;; definition is now recorded in `load-history'.  So in XEmacs all
;; non-primitive functions and variables can be found in principle.  (I
;; say "in principle" since the system is not perfect.  For example
;; although it is unusual it can happen that say a variable and function
;; of the same name are defined in different files, which may lead to
;; incorrect results.)  Unfortunately in Emacs, only symbols loaded from
;; startup can be found.  

;; The file names of primitive functions in C is available in recent GNU and
;; XEmacs beta versions; GNU since some point in 2004, XEmacs since early
;; 2005.  XEmacs returns the file name from `symbol-file' in loadhist.el, as
;; with any other symbol.  GNU has a function `help-C-file-name' in
;; help-fns.el that they call instead.

;; The code started out from `describe-function', `describe-key'
;; ("help.el") and `fff-find-loaded-emacs-lisp-function' (Noah Friedman's
;; "fff.el").

;;; Problems:
;;
;; o `find-function-other-frame' is not quite right when the
;; function is in the current buffer.
;;

;;;; Code:

(require 'loadhist)
(require 'cl)

(eval-when (:compile-toplevel)
  (when (eq 'list (symbol-function 'values))
    (define-compiler-macro values (&rest args) `(list ,@args))))

;;; User variables:

(defgroup find-function nil
  "Finds the definition of the Emacs Lisp symbol near point."
;;   :prefix "find-function"
  :group 'lisp)

(defconst find-function-space-re "\\(?:\\s-\\|\n\\|;.*\n\\)+")

(defcustom find-function-regexp
  ;; Match things like (defun foo ...), (defmacro foo ...),
  ;; (define-skeleton foo ...), (define-generic-mode 'foo ...),
  ;;  (define-derived-mode foo ...), (define-minor-mode foo)
  (concat
   "^\\s-*(\\(def\\(ine-skeleton\\|ine-generic-mode\\|ine-derived-mode\\|\
ine\\(?:-global\\)?-minor-mode\\|ine-compilation-mode\\|un-cvs-mode\\|\
foo\\|[^cfgv]\\w+\\*?\\)\\|easy-mmode-define-[a-z-]+\\|easy-menu-define\\|\
menu-bar-make-toggle\\)"
   find-function-space-re
   "\\('\\|\(quote \\)?%s\\(\\s-\\|$\\|\(\\|\)\\)")
  "The regexp used by `find-function' to search for a function definition.
Note it must contain a `%s' at the place where `format'
should insert the function name.  The default value avoids `defconst',
`defgroup', `defvar', `defface'.

Please send improvements and fixes to the maintainer."
  :type 'regexp
  :group 'find-function)

(defcustom find-variable-regexp
  (concat
   "^\\s-*(\\(def[^fumag]\\(\\w\\|\\s_\\)+\\*?\\|\
easy-mmode-def\\(map\\|syntax\\)\\|easy-menu-define\\)"
   find-function-space-re
   "%s\\(\\s-\\|$\\)")
  "The regexp used by `find-variable' to search for a variable definition.
Note it must contain a `%s' at the place where `format'
should insert the variable name.  The default value
avoids `defun', `defmacro', `defalias', `defadvice', `defgroup', `defface'.

Please send improvements and fixes to the maintainer."
  :type 'regexp
  :group 'find-function)

(defcustom find-face-regexp
  (concat"^\\s-*(defface" find-function-space-re "%s\\(\\s-\\|$\\)")
  "The regexp used by `find-face' to search for a face definition.
Note it must contain a `%s' at the place where `format'
should insert the face name.

Please send improvements and fixes to the maintainer."
:type 'regexp
:group 'find-function
:version "22.1")

(defcustom find-function-struct-regexp
    (concat "^\\s-*(\\(defstruct\\)" find-function-space-re
            "(?%s\\(\\s-\\|$\\|\(\\|\)\\)")
  "The regexp used by `find-function' to search for a structure definition.

Note it must contain a `%s' at the place where XEmacs should insert the
structure name."
  :type 'regexp
  :group 'find-function)

(defvar find-function-regexp-alist
  '((nil . find-function-regexp)
    (defvar . find-variable-regexp)
    (defface . find-face-regexp)
    (defstruct . find-function-struct-regexp))
  "Alist mapping definition types into regexp variables.
Each regexp variable's value should actually be a format string
to be used to substitute the desired symbol name into the regexp.")
(put 'find-function-regexp-alist 'risky-local-variable t)

(defcustom find-function-source-path nil
  "The default list of directories where `find-function' searches.

If this variable is nil then `find-function' searches `load-path' by
default."
  :type '(repeat directory)
  :group 'find-function)

(defcustom find-function-recenter-line 1
  "The window line-number from which to start displaying a symbol definition.
A value of nil implies center the beginning of the definition.
See the function `center-to-window-line' for more information, and
`find-function' and `find-variable'."
  :type '(choice (const :tag "Center" nil)
		 integer)
  :group 'find-function)

(defcustom find-function-after-hook nil
  "Hook run after finding symbol definition.

See the functions `find-function' and `find-variable'."
  :group 'find-function)

;;; Functions:

(defun find-function-struct-function-p (symbol)
  "Return non-nil if SYMBOL names a function defined by `defstruct'.

This includes the constructor, the copy function, and the associated
predicate. If you would like to check for the slot accessor functions, see
`find-function-struct-accessor-p'.

The actual non-nil value returned is the symbol name of the structure type."
  (when (symbolp symbol)
    (let* ((symbol-name (symbol-name symbol)) (length (length symbol-name))
           struct-symbol)
      (cond
        ((and (not (mismatch "make-" symbol-name
                             :end2 (min (length "make-") length)))
              (setq struct-symbol
                    (intern-soft (subseq symbol-name (length "make-"))))
              (get struct-symbol 'cl-struct-slots))
         struct-symbol)
        ((and (not (mismatch "copy-" symbol-name
                             :end2 (min (length "copy-") length)))
              (setq struct-symbol
                    (intern-soft (subseq symbol-name (length "copy-"))))
              (get struct-symbol 'cl-struct-slots))
         struct-symbol)
        ((and (not (mismatch "-p" symbol-name
                             :start2 (max (- length (length "-p")) 0)))
              (setq struct-symbol
                    (intern-soft (subseq symbol-name 0 (- length
                                                          (length "-p")))))
              (get struct-symbol 'cl-struct-slots))
         struct-symbol)
        ((and (not (mismatch "p" symbol-name
                             :start2 (max (- length (length "p")) 0)))
              (setq struct-symbol
                    (intern-soft (subseq symbol-name 0 (- length
                                                          (length "p")))))
              (get struct-symbol 'cl-struct-slots))
         struct-symbol)))))

(defun find-function-struct-accessor-p (symbol)
  "Return non-nil if SYMBOL names a slot accessor defined by `defstruct'.

A slot accessor is a function usually named `NAME-SLOT' where NAME is the
name of the structure, and SLOT is an element within that structure
specified in the `defstruct' call.

The actual non-nil value returned is the symbol name of the structure
type.  A second, multiple value (see `values', `multiple-value-setq') is
the symbol name of the structure's slot."
  (when (symbolp symbol)
    (let* ((symbol-name (symbol-name symbol)) struct-symbol slot-symbol
           (position (position ?- symbol-name :from-end t)))
      (while position
        (if (and (setq struct-symbol (intern-soft
                                      (subseq symbol-name 0 position)))
                 (assq (setq slot-symbol 
                             (intern (subseq symbol-name
					     (+ position (length "-")))))
                       (get struct-symbol 'cl-struct-slots)))
            (setq position nil)
          (setq struct-symbol nil
                slot-symbol nil
                position (position ?- symbol-name :from-end t
                                   :end position))))
      (values struct-symbol slot-symbol))))

;; XEmacs omission: Emacs has find-library and supporting friends here.  We
;; have the equivalent in lib-complete.el in core. 

;; However, we don't have support for looking up C in core; that comes from
;; GNU and is here.

(defvar find-function-C-source-directory
  ;; XEmacs change ; check source-root too, which was available for a couple
  ;; of years in 21.5.
  (let (dir)
    (when (and (setq dir (or (and (boundp 'source-directory) 
				  (expand-file-name "src" source-directory))
			     (and (boundp 'source-root) 
				  (expand-file-name "src" source-root))))
	       (file-directory-p dir) (file-readable-p dir))
      dir))
  "Directory where the C source files of XEmacs can be found.
If nil, do not try to find the source code of functions and variables
defined in C.")

(defun find-function-C-source (fun-or-var file type)
  "Find the source location where SUBR-OR-VAR is defined in FILE.
TYPE should be nil to find a function, or `defvar' to find a variable."
  (unless find-function-C-source-directory
    (setq find-function-C-source-directory
	  (read-directory-name
           "XEmacs C source (normally `src/' under the repository): "
           nil nil t)))
  (setq file (expand-file-name file find-function-C-source-directory))
  (unless (file-readable-p file)
    (error 'file-error "Not a readable file" file))
  (unless type
    (setq fun-or-var (indirect-function fun-or-var)))
  (with-current-buffer (find-file-noselect file)
    (goto-char (point-min))
    (unless (re-search-forward
	     (if type
		 (concat "DEFVAR[A-Z_]*[ \t\n]*([ \t\n]*\""
			 (regexp-quote (symbol-name fun-or-var))
			 "\"")
	       (concat "DEFUN\\(_NORETURN\\|_MANY\\|_UNEVALLED"
		       "\\|_COMMAND_LOOP\\|\\)[ \t\n]*([ \t\n]*\""
		       (regexp-quote (subr-name
				      (if (consp fun-or-var)
					  ;; it can be a macro. 
					  (cdr-safe fun-or-var)
					fun-or-var)))
		       "\""))
	     nil t)
      (error 'search-failed "Cannot find symbol definition in source"
	     fun-or-var (or type 'function)))
    (cons (current-buffer) (match-beginning 0))))

;;;###autoload
(defun find-function-search-for-symbol (symbol type library)
  "Search for SYMBOL's definition of type TYPE in LIBRARY.
If TYPE is nil, look for a function definition.
Otherwise, TYPE specifies the kind of definition,
and it is interpreted via `find-function-regexp-alist'.
The search is done in the source for library LIBRARY."
  (if (null library)
      (error 'search-failed 
             "Don't know where symbol is defined" symbol))
  ;; We deviate significantly from Emacs here, due to our distinct
  ;; find-library implementations.
  (if (not (mismatch ".c" library :start2 (max (- (length library)
                                                  (length ".c")) 0)))
      (find-function-C-source symbol library type)
    (if (not (mismatch ".elc" library :start2 (max (- (length library)
                                                      (length ".elc")) 0)))
	(setq library (substring library 0 -1)))
    (let* ((path find-function-source-path)
	   (filename (if (file-exists-p library)
			 library
		       (or (locate-library (concat 
                                            (file-name-sans-extension library)
                                            ".el") t path)
			   (locate-library (file-name-sans-extension library)
                                           t path)))))
      (if (not filename)
          (apply #'error 'file-error
                 (cond
                   ((and filename (file-name-absolute-p filename))
                    `("No such file or directory" ,filename))
                   ((and library (file-name-absolute-p library))
                    `("No such file or directory" ,library))
                   (find-function-source-path
                    `("Cannot find in `find-function-source-path'" ,library))
                   (t `("Cannot find in `load-path'" ,library)))))
      (with-current-buffer (find-file-noselect filename)
	(save-match-data
	  (let* ((symbol-name (symbol-name symbol))
                 (regexp (symbol-value
                          (cdr (assq type find-function-regexp-alist))))
                 case-fold-search struct-symbol slot-symbol sexp)
	    (with-syntax-table emacs-lisp-mode-syntax-table
	      (goto-char (point-min))
              (labels
                  ((find-function-splice-regexp (regexp symbol-name)
                     (let ((search (search "%s" regexp)))
                       (if search
                           (concat (subseq regexp 0 search)
                                   (regexp-quote symbol-name)
                                   (subseq regexp (+ search (length "%s"))))
                         regexp))))
                (cond
                  ((re-search-forward
                    (find-function-splice-regexp regexp symbol-name) nil t)
                   (cons (current-buffer) (match-beginning 0)))
                  ((re-search-forward (concat "^([^ ]+" find-function-space-re
                                              "['(]" (regexp-quote symbol-name)
                                              "\\_>")
                                      nil t)
                   (cons (current-buffer) (match-beginning 0)))
                  ((and (not type)
                        (setq struct-symbol
                              (find-function-struct-function-p symbol))
                        (re-search-forward
                         (find-function-splice-regexp
                          find-function-struct-regexp
                          (symbol-name struct-symbol)) nil t))
                   (cons (current-buffer) (match-beginning 0)))
                  ((and (not type)
                        (multiple-value-setq (struct-symbol slot-symbol)
                          (find-function-struct-accessor-p symbol))
                        (re-search-forward (find-function-splice-regexp
                                            find-function-struct-regexp
                                            (symbol-name struct-symbol))
                                           nil t))
                   (goto-char (match-beginning 0))
                   (save-restriction
                     (narrow-to-region (1+ (point)) (1- (scan-sexps (point) 1)))
                     (goto-char (scan-sexps (point) 2)) ;; Past the defstruct,
                     ;; past the name.
                     ;; Find the slot.
                     (while (and (setq sexp (read (current-buffer)))
                                 (not (eq sexp slot-symbol))
                                 (not (eq (car-safe sexp) slot-symbol))))
                     (cons (current-buffer)
                           (if sexp
                               (scan-sexps (point) -1)
                             ;; Didn't find the slot, return the beginning
                             ;; of the (defstruct ..) sexp.
                             (match-beginning 0)))))
                  (t
                   (error 'search-failed
                          "Cannot find symbol definition in library"
                          symbol library)))))))))))

;;;###autoload
(defun find-function-noselect (function)
  "Return a pair (BUFFER . POINT) pointing to the definition of FUNCTION.

Finds the Emacs Lisp library containing the definition of FUNCTION
in a buffer and the point of the definition.  The buffer is
not selected.

If the file where FUNCTION is defined is not known, then it is
searched for in `find-function-source-path' if non nil, otherwise
in `load-path'."
  (unless function (error 'search-failed "You didn't specify a function"))
  (let ((def (symbol-function function)) aliases)
    (while (symbolp def)
      (or (eq def function)
	  (if aliases
	      (setq aliases (concat aliases
				    (format ", which is an alias for `%s'"
					    (symbol-name def))))
	    (setq aliases (format "`%s' an alias for `%s'"
				  function (symbol-name def)))))
      (setq function (symbol-function function)
	    def (symbol-function function)))
    (if aliases
	(message "%s" aliases))
    (let ((library
	   (cond ((eq (car-safe def) 'autoload)
		  (nth 1 def))
		 ((apply #'symbol-file function 
                         (if (function-allows-args 'symbol-file 2) '(defun))))
		 ;; XEmacs addition: function annotations
		 ((fboundp 'compiled-function-annotation)
		  (cond ((compiled-function-p def)
			 (file-name-sans-extension
			  (compiled-function-annotation def)))
			((eq 'macro (car-safe def))
			 (and (compiled-function-p (cdr def))
			      (file-name-sans-extension
			       (compiled-function-annotation (cdr def))))))))))
      (find-function-search-for-symbol function nil library))))

;; XEmacs change: these functions are defined in help.el
;(defalias 'function-at-point 'function-called-at-point)

(defun find-function-read (&optional type)
  "Read and return an interned symbol, defaulting to the one near point.

If TYPE is nil, insist on a symbol with a function definition.
Otherwise TYPE should be `defvar' or `defface'.
If TYPE is nil, defaults using `function-at-point',
otherwise uses `variable-at-point'."
  (let ((symb (funcall (if type
			   'variable-at-point
			 'function-at-point)))
	(predicate (cdr (assq type '((nil . fboundp) (defvar . boundp)
				     (defface . facep)))))
	(prompt (cdr (assq type '((nil . "function") (defvar . "variable")
				  (defface . "face")))))
	(enable-recursive-minibuffers t)
	val)
    (if (equal symb 0)
	(setq symb nil))
    (setq val (completing-read
	       (concat "Find "
		       prompt
		       (if symb
			   (format " (default %s)" symb))
		       ": ")
	       obarray predicate t nil))
    (list (if (equal val "")
	      symb
	    (intern val)))))

(defun find-function-do-it (symbol type switch-fn)
  "Find Emacs Lisp SYMBOL in a buffer and display it.
TYPE is nil to search for a function definition,
or else `defvar' or `defface'.

The variable `find-function-recenter-line' controls how
to recenter the display.  SWITCH-FN is the function to call
to display and select the buffer.
See also `find-function-after-hook'.

Set mark before moving, if the buffer already existed."
  (let* ((orig-point (point))
	 (orig-buffers (buffer-list))
	 (buffer-point (save-excursion
			 (find-definition-noselect symbol type)))
	 (new-buf (car buffer-point))
	 (new-point (cdr buffer-point)))
    (when buffer-point
      (when (memq new-buf orig-buffers)
	(push-mark orig-point))
      (funcall switch-fn new-buf)
      (goto-char new-point)
      (recenter find-function-recenter-line)
      (run-hooks 'find-function-after-hook))))

;;;###autoload
(defun find-function (function)
  "Find the definition of the FUNCTION near point.

Finds the Emacs Lisp library containing the definition of the function
near point (selected by `function-at-point') in a buffer and
places point before the definition.  Point is saved in the buffer if
it is one of the current buffers.

The library where FUNCTION is defined is searched for in
`find-function-source-path', if non nil, otherwise in `load-path'.
See also `find-function-recenter-line' and `find-function-after-hook'."
  (interactive (find-function-read))
  (find-function-do-it function nil 'switch-to-buffer))

;;;###autoload
(defun find-function-other-window (function)
  "Find the definition of the function near point in another window.

See `find-function' for more details."
  (interactive (find-function-read))
  (find-function-do-it function nil 'switch-to-buffer-other-window))

;;;###autoload
(defun find-function-other-frame (function)
  "Find the definition of the function near point in another frame.

See `find-function' for more details."
  (interactive (find-function-read))
  (find-function-do-it function nil 'switch-to-buffer-other-frame))

;;;###autoload
(defun find-variable-noselect (variable &optional file)
  "Return a pair `(BUFFER . POINT)' pointing to the definition of SYMBOL.

Finds the Emacs Lisp library containing the definition of SYMBOL
in a buffer and the point of the definition.  The buffer is
not selected.

The library where VARIABLE is defined is searched for in FILE or
`find-function-source-path', if non nil, otherwise in `load-path'."
  (if (not variable)
      (error "You didn't specify a variable"))
  (let ((library (or file (apply #'symbol-file variable 
                                 (if (function-allows-args 'symbol-file 2)
                                     '(defvar))))))
    (unless (and (null library) (built-in-variable-type variable))
      (error "%s is a primitive variable" variable))
    (find-function-search-for-symbol variable 'variable library)))

;;;###autoload
(defun find-variable (variable)
  "Find the definition of the VARIABLE near point.

Finds the Emacs Lisp library containing the definition of the variable
near point (selected by `variable-at-point') in a buffer and
places point before the definition.

Set mark before moving, if the buffer already existed.

The library where VARIABLE is defined is searched for in
`find-function-source-path', if non nil, otherwise in `load-path'.
See also `find-function-recenter-line' and `find-function-after-hook'."
  (interactive (find-function-read 'defvar))
  (find-function-do-it variable 'defvar 'switch-to-buffer))

;;;###autoload
(defun find-variable-other-window (variable)
  "Find, in another window, the definition of VARIABLE near point.

See `find-variable' for more details."
  (interactive (find-function-read 'defvar))
  (find-function-do-it variable 'defvar 'switch-to-buffer-other-window))

;;;###autoload
(defun find-variable-other-frame (variable)
  "Find, in annother frame, the definition of VARIABLE near point.

See `find-variable' for more details."
  (interactive (find-function-read 'defvar))
  (find-function-do-it variable 'defvar 'switch-to-buffer-other-frame))

;;;###autoload
(defun find-definition-noselect (symbol type &optional file)
  "Return a pair `(BUFFER . POINT)' pointing to the definition of SYMBOL.
TYPE says what type of definition: nil for a function,
`defvar' or `defface' for a variable or face.  This function
does not switch to the buffer or display it.

The library where SYMBOL is defined is searched for in FILE or
`find-function-source-path', if non nil, otherwise in `load-path'."
  (if (not symbol)
      (error "You didn't specify a symbol"))
  (if (null type)
      (find-function-noselect symbol)
    (let ((library (or file (apply #'symbol-file symbol 
                                   (if (function-allows-args 'symbol-file 2)
                                       (list type))))))
      (find-function-search-for-symbol symbol type library))))

;; RMS says: 
;; For symmetry, this should be called find-face; but some programs
;; assume that, if that name is defined, it means something else.
;;;###autoload
(defun find-face-definition (face)
  "Find the definition of FACE.  FACE defaults to the name near point.

Finds the Emacs Lisp library containing the definition of the face
near point (selected by `variable-at-point') in a buffer and
places point before the definition.

Set mark before moving, if the buffer already existed.

The library where FACE is defined is searched for in
`find-function-source-path', if non nil, otherwise in `load-path'.
See also `find-function-recenter-line' and `find-function-after-hook'."
  (interactive (find-function-read 'defface))
  (find-function-do-it face 'defface 'switch-to-buffer))

;;;###autoload
(defun find-function-on-key (key)
  "Find the function that KEY invokes.  KEY is a string.
Set mark before moving, if the buffer already existed."
  (interactive "kFind function on key: ")
  ;; XEmacs change: Avoid the complex menu code with key-or-menu-binding
  (let ((defn (key-or-menu-binding key))
	(key-desc (key-description key)))
    (if (or (null defn) (integerp defn))
        (message "%s is unbound" key-desc)
      (if (consp defn)
	  (message "%s runs %s" key-desc (prin1-to-string defn))
	(find-function-other-window defn)))))

;;;###autoload
(defun find-function-at-point ()
  "Find directly the function at point in the other window."
  (interactive)
  (let ((symb (function-at-point)))
    (when symb
      (find-function-other-window symb))))

;;;###autoload
(defun find-variable-at-point ()
  "Find directly the function at point in the other window."
  (interactive)
  (let ((symb (variable-at-point)))
    (when (and symb (not (equal symb 0)))
      (find-variable-other-window symb))))

;; XEmacs change: autoload instead of defining find-function-setup-keys
;; FIXME: We do not have a default keybinding for find-function
;; (define-key ctl-x-map "F" 'find-function) ; conflicts with `facemenu-keymap'
;;;###autoload(define-key ctl-x-4-map "F" 'find-function-other-window)
;;;###autoload(define-key ctl-x-5-map "F" 'find-function-other-frame)
;;;###autoload(define-key ctl-x-map "K" 'find-function-on-key)
;;;###autoload(define-key ctl-x-map "V" 'find-variable)
;;;###autoload(define-key ctl-x-4-map "V" 'find-variable-other-window)
;;;###autoload(define-key ctl-x-5-map "V" 'find-variable-other-frame)
;;;###autoload(define-key help-mode-map "F" 'find-function-at-point)
;;;###autoload(define-key help-mode-map "V" 'find-variable-at-point)

(provide 'find-func)

;; arch-tag: 43ecd81c-74dc-4d9a-8f63-a61e55670d64
;;; find-func.el ends here
