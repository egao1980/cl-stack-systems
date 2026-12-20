;;;; sbcl --script scripts/test-shared-checkout.lisp
;;;; Runs against this repository's imports/ (cl-stack-systems#96).
(require :asdf)
(load (merge-pathnames "shared-checkout.lisp" *load-pathname*))

(defun check (label got expected)
  (unless (equal got expected)
    (error "~a: got ~s expected ~s" label got expected))
  (format t "ok ~a~%" label))

(defparameter *imports*
  (merge-pathnames "../imports/" (uiop:pathname-directory-pathname *load-pathname*)))

(defun qlfile (name)
  (merge-pathnames (format nil "~a/qlfile" name) *imports*))

(defun provides-for (name discovered)
  (multiple-value-bind (siblings home-p) (shared-checkout-siblings (qlfile name))
    (filter-shared-provides discovered :self (list name) :siblings siblings :home-p home-p)))

(defparameter *cffi-checkout*
  '("cffi-examples" "cffi-grovel" "cffi-libffi" "cffi-tests" "cffi-toolchain"
    "cffi-uffi-compat" "cffi" "cffi/c2ffi" "cffi/c2ffi-generator"))

;; cffi/cffi or the egao1980/cffi fork: the key is the repo, whoever owns it
(check "key" (shared-checkout-key (qlfile "cffi-grovel")) (shared-checkout-key (qlfile "cffi")))
(check "key names a cffi repo"
       (let ((key (shared-checkout-key (qlfile "cffi"))))
         (and (member key '("github cffi/cffi" "github egao1980/cffi") :test #'string=) t))
       t)
(check "home name" (shared-checkout-home-name "git https://example.org/x/Foo") "Foo")
(multiple-value-bind (siblings home-p) (shared-checkout-siblings (qlfile "cffi"))
  (check "cffi siblings" siblings '("cffi-grovel"))
  (check "cffi is home" home-p t))
(multiple-value-bind (siblings home-p) (shared-checkout-siblings (qlfile "cffi-grovel"))
  (check "cffi-grovel siblings" siblings '("cffi"))
  (check "cffi-grovel not home" home-p nil))
(check "alexandria alone" (nth-value 0 (shared-checkout-siblings (qlfile "alexandria"))) nil)

;; A fork pin is a sibling of the upstream pins (#196): the clack-handler-hunchentoot
;; import pins egao1980/clack, clack and clack-socket pin fukamachi/clack.
(check "same repository across owners"
       (shared-checkout-same-repository-p "github fukamachi/clack" "github egao1980/clack")
       t)
(check "different repositories"
       (shared-checkout-same-repository-p "github fukamachi/clack" "github fukamachi/lack")
       nil)
(multiple-value-bind (siblings home-p) (shared-checkout-siblings (qlfile "clack-handler-hunchentoot"))
  (check "clack-handler-hunchentoot siblings" siblings '("clack" "clack-socket"))
  (check "clack-handler-hunchentoot not home" home-p nil))
(check "clack-handler-hunchentoot provides only itself"
       (provides-for "clack-handler-hunchentoot"
                     '("clack" "clack-socket" "clack-handler-hunchentoot" "clack-handler-toot"
                       "clack-test" "t-clack-handler-hunchentoot"))
       '("clack-handler-hunchentoot"))

(check "cffi keeps the checkout but not cffi-grovel"
       (provides-for "cffi" *cffi-checkout*)
       '("cffi-examples" "cffi-libffi" "cffi-tests" "cffi-toolchain"
         "cffi-uffi-compat" "cffi" "cffi/c2ffi" "cffi/c2ffi-generator"))
(check "cffi-grovel provides only itself"
       (provides-for "cffi-grovel" *cffi-checkout*)
       '("cffi-grovel"))
(check "non-shared unchanged"
       (provides-for "alexandria" '("alexandria" "alexandria/tests"))
       '("alexandria" "alexandria/tests"))

;;; Every import that shares a checkout: no two imports provide one name.
(let ((groups (make-hash-table :test #'equal)))
  (dolist (dir (uiop:subdirectories *imports*))
    (let ((name (import-directory-name dir)))
      (when (probe-file (qlfile name))
        (push name (gethash (shared-checkout-home-name (shared-checkout-key (qlfile name))) groups)))))
  (maphash (lambda (key names)
             (when (rest names)
               ;; Pretend the checkout holds every import's system plus an orphan.
               (let* ((discovered (cons "orphan-system" (mapcar #'string-downcase names)))
                      (homes (remove-if-not
                              (lambda (n) (nth-value 1 (shared-checkout-siblings (qlfile n))))
                              names))
                      (owners (make-hash-table :test #'equal)))
                 (check (format nil "~a has one home" key) (length homes) 1)
                 (dolist (n names)
                   (dolist (p (provides-for n discovered))
                     (when (gethash p owners)
                       (error "~a: ~a provided by ~a and ~a" key p (gethash p owners) n))
                     (setf (gethash p owners) n)))
                 (check (format nil "~a: each import owns its name" key)
                        (every (lambda (n) (equal (gethash (string-downcase n) owners) n)) names)
                        t))))
           groups))
