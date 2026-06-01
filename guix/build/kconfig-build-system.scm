;;; GNU Guix --- Functional package management for GNU
;;; Copyright © 2026 Denis 'GNUtoo' Carikli <GNUtoo@cyberdimension.org>
;;;
;;; This file is part of GNU Guix.
;;;
;;; GNU Guix is free software; you can redistribute it and/or modify it
;;; under the terms of the GNU General Public License as published by
;;; the Free Software Foundation; either version 3 of the License, or (at
;;; your option) any later version.
;;;
;;; GNU Guix is distributed in the hope that it will be useful, but
;;; WITHOUT ANY WARRANTY; without even the implied warranty of
;;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;;; GNU General Public License for more details.
;;;
;;; You should have received a copy of the GNU General Public License
;;; along with GNU Guix.  If not, see <http://www.gnu.org/licenses/>.

(define-module (guix build kconfig-build-system)
  #:use-module ((guix build gnu-build-system) #:prefix gnu:)
  #:use-module (guix build utils)
  #:use-module (ice-9 match)
  #:use-module (ice-9 ftw)
  #:use-module (ice-9 format)
  #:use-module (ice-9 textual-ports)
  #:use-module (srfi srfi-1)
  #:use-module (srfi srfi-26)
  #:export (%standard-phases
            kconfig-build))

(define (startswith str value)
  (if (>= (string-length str) (string-length value))
      (string=? (substring str 0 (string-length value)) value)
      #f))

(define (config-is-set key line)
  (startswith line (string-append "CONFIG_" key "=")))

(define (config-is-not-set key line)
  (string=? line (string-append "# CONFIG_" key "is not set")))

(define* (configure #:key inputs outputs
                    defconfig-make-target
                    kbuild-defconfig
                    defconfig-config
                    (make-flags '())
                    #:allow-other-keys)

  (if kbuild-defconfig
      (apply invoke "make"
             defconfig-make-target
             (string-append "KBUILD_DEFCONFIG=" kbuild-defconfig)
             make-flags)
      (apply invoke "make"
             defconfig-make-target
             make-flags))

  (define (fixup args)
    (define lines
      (string-split (call-with-input-file ".config" get-string-all) #\newline))

    (define (set-line-all line kv)
      (for-each
       (lambda (keyvalue)
         (define key (car keyvalue))
         (define value (cdr keyvalue))
         (set! line
               (if (or (config-is-set key line)
                       (config-is-not-set key line))
                   ;; From Documentation/kbuild/kbuild.rst in Linux source code:
                   ;;
                   ;;     Every config option must have a type. There are only
                   ;;     two basic types: tristate and string; the other
                   ;;     types are based on these two. The type definition
                   ;;     optionally accepts an input prompt, so these two
                   ;;     examples are equivalent
                   (cond
                    ((eq? value 'n)
                     (string-append "# CONFIG_" key " is not set"))
                    ((eq? value 'y)
                     (string-append "CONFIG_" key "=y"))
                    ((eq? value 'm)
                     (string-append "CONFIG_" key "=m"))
                    ((string? value)
                     (string-append "CONFIG_" key "=\"" value "\""))
                    (else
                     (format (current-error-port)
                             "Warning: Unrecognized '~a' Kconfig type.~%" value)
                     #f))
                   line)))
       kv)
      line)

    (define (setall kv)
      (fold
       (lambda (new-line old)
         (if (null? new-line)
             (list old new-line)
             (append old (list (set-line-all new-line kv)))))
       '()
       lines))

    (setall args))

  (if (file-exists? ".config.old")
      (delete-file ".config.old"))

  (cond ((not defconfig-config)
         (format (current-error-port)
                 "Error: Missing defconfig-config kconfig-build-system argument.~%")
         #f)
        ((not (file-exists? ".config"))
         (format (current-error-port)
                 "Error: Missing .config: its generation probably failed.~%")
         #f)
        (else
         ((lambda _
            ;; This implements the ability to override the default (chosen)
            ;; configuration. The following package definition will unset
            ;; CONFIG_LP_CBFS and CONFIG_LP_LIBC:
            ;; (package [...]
            ;;   (arguments (list #:defconfig-config #~'(("LP_CBFS" . n)
            ;;                                           ("LP_LIBC" . n)))))
            (call-with-output-file ".config.old"
              (lambda (port)
                (display
                 (string-join
                  (fixup defconfig-config)
                  (format #f "~a" #\newline))
                 port)))
            (delete-file ".config")
            (rename-file ".config.old" ".config")
            ;; Cleanup configuration after its modification.
            (if kbuild-defconfig
                (apply invoke "make"
                       "olddefconfig"
                       (string-append "KBUILD_DEFCONFIG=" kbuild-defconfig)
                       make-flags)
                (apply invoke "make"
                       "olddefconfig"
                       make-flags))
            #t)))))

(define %standard-phases
  (modify-phases gnu:%standard-phases
    (delete 'bootstrap) ; The bootstrap is done automatically
    (replace 'configure configure)))

(define* (kconfig-build #:key inputs (phases %standard-phases)
                        build-backend
                        #:allow-other-keys #:rest args)
  "Build the given Kconfig package, applying all of PHASES in order."
  (apply gnu:gnu-build #:inputs inputs #:phases phases args))

;;; kconfig-build-system.scm ends here
