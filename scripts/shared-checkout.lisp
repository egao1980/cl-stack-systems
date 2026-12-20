;;;; Shared by publish-import.lisp and test-shared-checkout.lisp.
;;;;
;;;; Several imports pin one checkout: imports/cffi and imports/cffi-grovel
;;;; both pin cffi/cffi v0.24.1. Each image packs the whole checkout, and
;;;; the packager pushes the version tag into the repository of every name
;;;; the image provides. An import that provides a sibling import's name
;;;; therefore overwrites that sibling's tag: cffi-grovel published last and
;;;; ghcr.io/egao1980/cl-systems/cffi:0.24.1 held the cffi-grovel image
;;;; (cl-stack-systems#96).
;;;;
;;;; Rule for an import that shares its checkout with sibling imports:
;;;; - a sibling's name (or a slash secondary of it, cffi/c2ffi) is never
;;;;   provided: the sibling publishes it;
;;;; - the home import (named after the repository: cffi for cffi/cffi) also
;;;;   provides the checkout's other systems (cffi-toolchain, cffi-tests);
;;;; - any other import provides only its own system and its slash
;;;;   secondaries.
;;;; Same-tarball depends-on flattening uses the same list, so a dependency
;;;; on a sibling stays a dependency on the sibling's package.

(defun shared-checkout-strip-comment (line)
  (let ((pos (position #\# line)))
    (if pos (subseq line 0 pos) line)))

(defun shared-checkout-key (qlfile)
  "\"github owner/repo\" or \"git URL\" of QLFILE's first github/git entry,
   lowercased, without a trailing .git or slash; NIL when there is none."
  (with-open-file (in qlfile :direction :input :if-does-not-exist nil)
    (when in
      (loop for line = (read-line in nil nil)
            while line
            do (let* ((content (string-trim '(#\Space #\Tab #\Return)
                                            (shared-checkout-strip-comment line)))
                      (tokens (uiop:split-string content :separator '(#\Space #\Tab)))
                      (tokens (remove "" tokens :test #'string=))
                      (kind (and tokens (string-downcase (first tokens)))))
                 (when (and (member kind '("github" "git") :test #'string=)
                            (second tokens))
                   (let ((name (string-right-trim "/" (string-downcase (second tokens)))))
                     (when (and (> (length name) 4)
                                (string= ".git" (subseq name (- (length name) 4))))
                       (setf name (subseq name 0 (- (length name) 4))))
                     (return (format nil "~a ~a" kind name)))))))))

(defun shared-checkout-home-name (key)
  "Repository basename of checkout KEY: \"github cffi/cffi\" → \"cffi\"."
  (let ((slash (position #\/ key :from-end t))
        (space (position #\Space key)))
    (subseq key (1+ (or slash space)))))

(defun shared-checkout-same-repository-p (key other)
  "True when checkout keys KEY and OTHER name one repository, whoever owns it:
   fukamachi/clack and the egao1980/clack fork share their systems'
   names, so a fork pin is a sibling of the upstream pins (cl-stack-systems#196)."
  (and key other
       (string-equal (shared-checkout-home-name key)
                     (shared-checkout-home-name other))))

(defun import-directory-name (dir)
  (let ((name (first (last (pathname-directory (uiop:ensure-directory-pathname dir))))))
    (when (stringp name) name)))

(defun shared-checkout-siblings (qlfile)
  "Other import directories under QLFILE's imports/ parent whose first entry
   pins the same checkout. Second value: true when QLFILE's import is the home
   import of that checkout (named after the repository)."
  (let* ((dir (uiop:pathname-directory-pathname qlfile))
         (self (import-directory-name dir))
         (key (shared-checkout-key qlfile))
         (siblings '()))
    (when (and key self)
      (dolist (other (uiop:subdirectories (uiop:pathname-parent-directory-pathname dir)))
        (let ((name (import-directory-name other))
              (other-qlfile (merge-pathnames "qlfile" other)))
          (when (and name
                     (string/= name self)
                     (probe-file other-qlfile)
                     (shared-checkout-same-repository-p key (shared-checkout-key other-qlfile)))
            (push (string-downcase name) siblings)))))
    (values (sort siblings #'string<)
            (and key self (string-equal self (shared-checkout-home-name key))))))

(defun primary-name-of (name)
  (let* ((n (string-downcase (string name)))
         (slash (position #\/ n)))
    (if slash (subseq n 0 slash) n)))

(defun filter-shared-provides (names &key self siblings home-p)
  "NAMES restricted by the shared-checkout rule above. SELF is the list of this
   import's own names (import directory, ASDF system). Without SIBLINGS NAMES
   come back unchanged (lowercased)."
  (let ((names (mapcar (lambda (s) (string-downcase (string s))) names))
        (self (mapcar #'string-downcase self)))
    (if (null siblings)
        names
        (remove-if (lambda (n)
                     (let ((primary (primary-name-of n)))
                       (or (member primary siblings :test #'string=)
                           (and (not home-p)
                                (not (member primary self :test #'string=))))))
                   names))))
