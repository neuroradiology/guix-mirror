;;; GNU Guix --- Functional package management for GNU
;;; Copyright © 2026 Yarl Baudig <yarl-baudig@mailoo.org>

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

(define-module (guix scripts pp-store)
  #:use-module (guix derivations)
  #:use-module (guix scripts)
  #:use-module (guix store)
  #:use-module (guix ui)

  #:use-module (ice-9 match)
  #:use-module (ice-9 pretty-print)
  #:use-module (ice-9 regex)
  #:use-module (ice-9 textual-ports)
  #:use-module (srfi srfi-1)
  #:use-module (srfi srfi-26)
  #:use-module (srfi srfi-37)
  #:export (guix-pp-store))

(define (show-help)
  (display (G_ "Usage: guix pp-store PATHS...
Pretty print store file.

Handles .drv, -builder and guile scripts.\n"))
  (show-bug-report-information))

(define %options
  (list (option '(#\h "help") #f #f
                (lambda args
                  (leave-on-EPIPE (show-help))
                  (exit 0)))
        (option '(#\V "version") #f #f
                (lambda args
                  (show-version-and-exit "guix pp-store")))))

(define-command (guix-pp-store . args)
  (synopsis "invoke the store pretty printer")

  (let* ((opts (parse-command-line args %options (list (list))
                                   #:build-options? #f))
         (paths (filter-map (match-lambda
                              (('argument . arg) arg)
                              (_ #f))
                            opts)))

    (when (null? paths)
      (leave-on-EPIPE (show-help))
      (exit 1))

    (define reg
      (make-regexp (string-append "#!" (%store-prefix) "/.*/bin/guile --no-auto-compile")))

    (define (pp-drv drv)
      (define (pp-field name vals)
        (format #t "~a:" name)
        (match vals
          (() (newline))
          ((v) (format #t " ~a~%" v))
          (l (format #t "~%+ ~a~%" (string-join l "\n+ ")))))
      (match drv
        (($ <derivation> outputs inputs sources
                         system builder args env-vars)
         (pp-field "Outputs" (match outputs
                               (((name . ($ <derivation-output> path _ _ _)) ..1)
                                (map (cute string-append <> ": " <>) name path))))

         (pp-field "Inputs" (append-map derivation-input-output-paths inputs))
         (pp-field "Sources" sources)
         (pp-field "System" (list system))
         (pp-field "builder" (list builder))
         (pp-field "Args" args)
         (pp-field "Env-Vars"
                   (map (match-lambda ((var . val) (string-append var "=" val)))
                        env-vars)))))

    (let loop ((paths paths))
      (match paths
        (() (exit 0))
        ((path . rest)
         (unless (and (direct-store-path? path) (file-exists? path))
           (warning (G_ "~a is not an existing direct store path, skipping...~%") path)
           (loop rest))

         (unless (eq? 'regular (stat:type (stat path)))
           (warning (G_ "~a is not a regular file, skipping...~%") path)
           (loop rest))

         (cond
          ((derivation-path? path)
           (pp-drv (read-derivation-from-file path)))

          ((string-suffix? "-builder" path)
           (pretty-print (call-with-input-file path read)))

          (else
           (with-input-from-file path
             (lambda ()
               (unless (and (regexp-exec reg (get-line (current-input-port)))
                            (string=? "!#" (get-line (current-input-port))))
                 (warning (G_ "~a pretty print unsupported, you may try to use your editor, skipping...~%") path)
                 (loop rest))

               (pretty-print (read))))))

         (unless (null? rest)
           (newline)
           (loop rest)))))))
