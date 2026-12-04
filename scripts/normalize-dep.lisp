;;;; Shared by publish-import.lisp and test-normalize-dep.lisp.
;;;;
;;;; OCI depends-on is install metadata for every consumer OS and Lisp, so a
;;;; (:feature EXPR DEP) is judged against a stock build, not the publish
;;;; host's *features*. EXPR is evaluated in three values:
;;;;   - platform/impl/arch/stock features (:windows, :sbcl, :x86-64,
;;;;     :sb-thread, ...) are UNKNOWN: true on some consumer, false on another;
;;;;   - any other feature is an opt-in flag (:usocket-iolib, :woo-no-ssl,
;;;;     :dexador-no-ssl) and is FALSE in a default build;
;;;;   - :not / :and / :or combine these as Kleene logic.
;;;; DEP is kept unless EXPR is FALSE. So (:feature :windows "winhttp") and
;;;; (:feature (:not :sbcl) "x") stay (some consumer loads them, as in the
;;;; cl-repository packager, which keeps every feature dep), (:feature (:not
;;;; :woo-no-ssl) "cl+ssl") stays (on unless the user opts out,
;;;; cl-stack-systems#100), and (:feature :usocket-iolib "iolib") goes.
;;;; Impl contribs never on ghcr.io/egao1980/cl-systems (iolib,
;;;; sb-bsd-sockets, ...) are dropped by name afterwards.

(defparameter *platform-features*
  '(;; operating systems
    :windows :win32 :win64 :mswindows :os-windows :unix :os-unix :linux :darwin
    :macos :macosx :os-macosx :bsd :freebsd :openbsd :netbsd :dragonfly :sunos
    :solaris :android :ios :haiku :hpux :aix :cygwin :mingw :posix
    ;; implementations
    :sbcl :ecl :ccl :clozure :clozure-common-lisp :openmcl :abcl :clisp :allegro
    :cormanlisp :lispworks :lispworks5 :lispworks6 :lispworks7 :lispworks8
    :cmu :cmucl :scl :mcl :mocl :genera :mezzano :clasp :mkcl :gcl :xcl :lispworks-64bit
    ;; architectures and word size
    :x86 :x86-64 :x86_64 :amd64 :i386 :i686 :arm :arm64 :aarch64 :armv7 :ppc :ppc64
    :powerpc :riscv :riscv64 :sparc :sparc64 :mips :loongarch64 :32-bit :64-bit
    :little-endian :big-endian :x8664-target :x8632-target :arm-target
    ;; stock implementation capabilities
    :sb-thread :sb-unicode :sb-package-locks :sb-doc :sb-ldb :sb-core-compression
    :sb-futex :sb-safepoint :sb-dynamic-core :sb-eval :sb-source-locations
    :thread-support :threads :unicode :ieee-floating-point :package-local-nicknames
    :ansi-cl :common-lisp :cltl2 :asdf :asdf2 :asdf3 :asdf3.1 :asdf3.2 :asdf3.3
    :uiop :gencgc :os-provides-dlopen :os-provides-dlerror
    :linkage-table :ffi :dlopen))

(defparameter *non-oci-deps*
  '("iolib" "sb-bsd-sockets" "sb-posix" "sb-rotate-byte" "sb-introspect" "sb-cltl2"))

(defun feature-default-value (expr)
  "Value of feature expression EXPR in a default build on some consumer:
:TRUE, :FALSE or :UNKNOWN (depends on the consumer's platform or Lisp)."
  (flet ((invert (v) (case v (:true :false) (:false :true) (t :unknown))))
    (cond
      ((and (consp expr) (member (first expr) '(:not :and :or) :test #'string-equal))
       (let ((args (mapcar #'feature-default-value (rest expr))))
         (cond
           ((string-equal (first expr) :not) (invert (first args)))
           ((string-equal (first expr) :and)
            (cond ((member :false args) :false)
                  ((every (lambda (v) (eq v :true)) args) :true)
                  (t :unknown)))
           (t
            (cond ((member :true args) :true)
                  ((every (lambda (v) (eq v :false)) args) :false)
                  (t :unknown))))))
      ((and (symbolp expr) expr (member expr *platform-features* :test #'string-equal))
       :unknown)
      (t :false))))

(defun feature-expr-default-p (expr)
  "True unless EXPR is false in every default build (an opt-in flag)."
  (not (eq (feature-default-value expr) :false)))

(defun drop-non-oci (normalized)
  (let ((name (if (consp normalized) (car normalized) normalized)))
    (when (and name (not (member name *non-oci-deps* :test #'string-equal)))
      normalized)))

(defun normalize-dep* (dep)
  (drop-non-oci
   (cond
     ((null dep) nil)
     ((stringp dep) (string-downcase dep))
     ((and (symbolp dep) (not (null dep)))
      (string-downcase (symbol-name dep)))
     ((and (consp dep) (eq (first dep) :version) (>= (length dep) 3))
      (let ((name (normalize-dep* (second dep))))
        (when name
          (if (consp name)
              name
              (cons name (string (third dep)))))))
     ((and (consp dep) (eq (first dep) :feature) (>= (length dep) 3))
      (when (feature-expr-default-p (second dep))
        (normalize-dep* (third dep))))
     ((and (consp dep) (eq (first dep) :require))
      nil)
     ((consp dep)
      (normalize-dep* (or (find-if #'stringp dep)
                          (find-if (lambda (x) (and (symbolp x) x (not (keywordp x)))) dep)
                          (third dep)
                          (second dep))))
     (t nil))))
