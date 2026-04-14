;;; GNU Guix --- Functional package management for GNU
;;; Copyright © 2025, 2026 Igorj Gorjaĉev <igor@goryachev.org>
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

(define-module (guix scripts import beam)
  #:use-module (guix ui)
  #:use-module (guix utils)
  #:use-module (guix read-print)
  #:use-module (guix scripts)
  #:use-module (guix import beam)
  #:use-module (guix import hexpm)
  #:use-module (guix scripts import)
  #:use-module (srfi srfi-1)
  #:use-module (srfi srfi-37)
  #:use-module (srfi srfi-71)
  #:use-module (ice-9 match)
  #:export (guix-import-beam))


;;;
;;; Command-line options.
;;;

(define %default-options
  '())

(define (show-help)
  (display (G_ "Usage: guix import beam PACKAGE-NAME
Import package dependencies from its 'mix.lock' or 'rebar.lock' files or
from hex.pm package manager.\n"))
  (display (G_ "
  -h, --help             display this help and exit"))
  (display (G_ "
  -V, --version          display version information and exit"))
  (newline)
  (display (G_ "
  -f, --lockfile=FILE    import dependencies from FILE, a 'mix.lock' \
or 'rebar.lock' file"))
  (newline)
  (display (G_ "
  -r, --recursive        import packages recursively (use with hex.pm)"))
  (display (G_ "
  -m, --beam-inputs      use beam-inputs for input field (use with hex.pm)"))
  (newline)
  (show-bug-report-information))

(define %options
  ;; Specification of the command-line options.
  (cons* (option '(#\h "help") #f #f
                 (lambda args
                   (show-help)
                   (exit 0)))
         (option '(#\V "version") #f #f
                 (lambda args
                   (show-version-and-exit "guix import beam")))
         (option '(#\f "lockfile") #f #t
                 (lambda (opt name arg result)
                   (if (file-exists? arg)
                       (alist-cons 'lockfile arg result)
                       (leave (G_ "file '~a' does not exist~%") arg))))
         (option '(#\r "recursive") #f #f
                 (lambda (opt name arg result)
                   (alist-cons 'recursive #t result)))
         (option '(#\m "beam-inputs") #f #f
                 (lambda (opt name arg result)
                   (alist-cons 'beam-inputs #t result)))
         %standard-import-options))


;;;
;;; Entry point.
;;;

(define (guix-import-beam . args)
  (define (lockfile->type lockfile)
    (cond
     ((string-suffix? "mix.lock" lockfile) 'mix)
     ((string-suffix? "rebar.lock" lockfile) 'rebar)))
  (define (lockfile->expressions lockfile-type)
    (match lockfile-type
      ('mix mix-lock->expressions)
      ('rebar rebar-lock->expressions)
      (else (error "file must be 'mix.lock' or 'rebar.lock'"))))
  (define (parse-options)
    ;; Return the alist of option values.
    (parse-command-line args %options (list %default-options)
                        #:build-options? #f))
  (let* ((opts (parse-options))
         (lockfile (assoc-ref opts 'lockfile))
         (file-to-insert (assoc-ref opts 'file-to-insert))
         (args (filter-map (match-lambda
                             (('argument . value)
                              value)
                             (_ #f))
                           (reverse opts))))
    (match args
      ((spec)
       (define-values (name version)
         (package-name->name+version spec))
       (if lockfile
         (let* ((lockfile-type (lockfile->type lockfile))
                (source-expressions
                 _
                 ((lockfile->expressions lockfile-type) lockfile name)))
           (when file-to-insert
             (let* ((source-expressions
                     beam-inputs-entry
                     ((lockfile->expressions lockfile-type) lockfile name))
                    (term (first beam-inputs-entry))
                    (beam-inputs
                     `(define-beam-inputs lookup-beam-inputs
                        ,@(sort
                           (cons beam-inputs-entry
                                 (extract-beam-inputs
                                  file-to-insert #:exclude term))
                           (lambda (a b)
                             (string< (symbol->string (first a))
                                      (symbol->string (first b)))))))
                    (_
                     (and=> (find-beam-inputs-location file-to-insert)
                            delete-expression))
                    (port (open-file file-to-insert "a")))
               (pretty-print-with-comments port beam-inputs)
               (newline port)
               (close-port port)))
           source-expressions)
         (if (assoc-ref opts 'recursive)
             ;; Recursive import
             (map (match-lambda
                    ((and ('package ('name name) . rest) pkg)
                     `(define-public ,(string->symbol name)
                        ,pkg))
                    (_ #f))
                  (hexpm-recursive-import name version))
             ;; Single import
             (let* ((beam-inputs (assoc-ref opts 'beam-inputs))
                    (sexp (hexpm->guix-package name #:version version
                                               #:beam-inputs? beam-inputs)))
               (unless sexp
                 (leave (G_ "failed to download meta-data for package '~a'~%")
                        spec))
               sexp))))
      (()
       (leave (G_ "too few arguments~%")))
      ((many ...)
       (leave (G_ "too many arguments~%"))))))
