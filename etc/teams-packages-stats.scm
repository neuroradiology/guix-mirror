#!/bin/sh
# -*- mode: scheme; -*-
# Extra care is taken here to ensure this script can run in most environments,
# since it is invoked by 'git send-email'.
pre_inst_env_maybe=
command -v guix > /dev/null || pre_inst_env_maybe=./pre-inst-env
exec $pre_inst_env_maybe guix repl -- "$0" "$@"
!#

;;; GNU Guix --- Functional package management for GNU
;;; Copyright © 2024 Sharlatan Hellseher <sharlatanus@mgail.com>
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

;;; This file returns a manifest containing origins of all the packages.  The
;;; main purpose is to allow continuous integration services to keep upstream
;;; source code around.  It can also be passed to 'guix weather -m'.

;;; Commentary:

;; This code defines helpers for cascade packages refresh within team scopes.
;;
;; TODO:
;; - Implement manifests per team on some gradual criterias
;; - Add more controls via command-line options
;; - Improve the performance of dependents calculation, it takes about 30min
;; to provide a list for packages with python/pyproject build system
;; - Add save as JSON,CSV data formats for father analysis


;;; Code:

(use-modules (git)
             (gnu packages)
             (guix build-system)
             (guix diagnostics)
             (guix discovery)
             (guix gnupg)
             (guix graph)
             (guix hash)
             (guix monads)
             (guix packages)
             (guix profiles)
             (guix scripts graph)
             (guix scripts)
             (guix sets)
             (guix store)
             (guix ui)
             (guix upstream)
             (guix utils)
             (ice-9 format)
             (ice-9 match)
             (ice-9 rdelim)
             (ice-9 regex)
             (srfi srfi-1)
             (srfi srfi-26)
             (srfi srfi-34)
             (srfi srfi-35)
             (srfi srfi-37)
             (srfi srfi-71)
             (srfi srfi-9)
             (srfi srfi-9))

(define* (packages-by-team #:key (team "all"))
  "Return the list of packages for the TEAM by certain criteria or fail over
to all packages available."
  (cond
    ((string=? team "go")
     (fold-packages
      (lambda (package result)
        (if (or (eq? (build-system-name (package-build-system package))
                     (quote go))
                ;; XXX: Add other checks such Go is in inputs*.
                )
            (cons package result)
            result))
      (list)))
    ((string=? team "python")
     (fold-packages
      (lambda (package result)
        (if (or (eq? (build-system-name (package-build-system package))
                     (quote pyproject))
                (eq? (build-system-name (package-build-system package))
                     (quote python)))
            (cons package result)
            result))
      (list)))
    ((string=? team "ruby")
     (fold-packages
      (lambda (package result)
        (if (or (eq? (build-system-name (package-build-system package))
                     (quote ruby))
                ;; XXX: Add other checkes such Ruby is in inputs*.
                )
            (cons package result)
            result))
      (list)))
    ((string=? team "science")
     (fold-packages
      (lambda (package result)
        (let* ((package-location-check (false-if-exception (location-file (package-definition-location package))))
               (module-path (if (string? package-location-check) package-location-check "deprecated-package")))
          (if (or (string=? module-path "gnu/packages/algebra.scm")
                  (string=? module-path "gnu/packages/astronomy.scm")
                  (string=? module-path "gnu/packages/chemistry.scm")
                  (string=? module-path "gnu/packages/fortran-check.scm")
                  (string=? module-path "gnu/packages/fortran-xyz.scm")
                  (string=? module-path "gnu/packages/geo.scm")
                  (string=? module-path "gnu/packages/graph.scm")
                  (string=? module-path "gnu/packages/lean.scm")
                  (string=? module-path "gnu/packages/maths.scm")
                  (string=? module-path "gnu/packages/medical.scm")
                  (string=? module-path "gnu/packages/python-science.scm")
                  (string=? module-path "gnu/packages/sagemath.scm")
                  (string=? module-path "gnu/packages/statistics.scm"))
              (cons package result)
              result)))
      (list)))
    (else
     (fold-packages
      (lambda (package result)
        (if (package-superseded package)
            result
            (cons package result)))
      '()
      #:select? (const #true)))))

(define (dependents-count package)
  "Return the count of requiring rebuild packages when PACKAGE is updated."
  (with-error-handling ;; XXX: Taken from guix scripts refresh
    (with-store store
      (run-with-store store
        (mlet %store-monad ((edges
                             (node-back-edges %bag-node-type
                                              (package-closure (packages-by-team)))))
          (let* ((dependents
                  (node-transitive-edges (list package) edges)))
            (return (length dependents))))))))

(define* (stats team
                #:key (build-systems '())
                (check-dependents? #false)
                (check-deprecated? #false)
                (check-upstream-version? #false)
                (dependents-threshold-ratio 0.001)
                (inputs-threshold 0))
  "Return a detailed stats for the given TEAM packages which may help to make
a decision during cascade updates.

Parameters:
- build-system :: The optional list of build system names to select.

- check-dependents? :: Whether to query or not the dependents count, it might
take time for a long list of provided packages.

- check-deprecated? :: Whether to show or not the deprecated packages.

- check-upstream-version? :: Check for the latest available version on
upstream.

- dependents-threshold-ratio :: Print out only packages which dependent count
ration is bigger or equal given threshold. (dependents/all-packages * 100.0).

- inputs-threshold :: The minimum number of inputs which package needs to
have.

Returns:
- module-file-name
- build-system-name
- package-name
- package-guix-version
- package-upstream-version
- all-inputs-count
- dependents-count
- affect-ratio"
  (let ((team-packages (packages-by-team #:team team))
        (all-packages-count (length (packages-by-team))))
    (map (lambda (package)
           (let ((all-inputs-count
                  (+ (length (package-inputs package))
                     (length (package-native-inputs package))
                     (length (package-propagated-inputs package))))
                 (module-path
                  (false-if-exception
                   (location-file (package-definition-location package))))
                 (build-system-name
                  (build-system-name (package-build-system package))))
             (if (>= all-inputs-count inputs-threshold)
                 (let* ((dependents
                         (if check-dependents?
                             (dependents-count package)
                             "nil"))
                        (affect-ratio
                         (if check-dependents?
                             (* (/ dependents all-packages-count) 100.0)
                             "nil")))
                   (format #true "~{~a,~}~,5f~%"
                           (list (if (string? module-path)
                                     module-path
                                     "deprecated-package")
                                 build-system-name
                                 (package-name package)
                                 (package-version package)
                                 (if check-upstream-version? "TBA" "nil")
                                 all-inputs-count
                                 dependents)
                           affect-ratio)))))
         team-packages)))


(define* (dependents packages)
  "Return the list of dependents of all of PACKAGES up to distance MAX-DEPTH."
  ;; Using %BAG-NODE-TYPE is more accurate than using %PACKAGE-NODE-TYPE
  ;; because it includes implicit dependencies.
  (define (get-dependents packages edges)
    (let loop ((packages packages)
               (result '())
               (depth 0)
               (visited (setq)))
      (if (> depth 1)
          (values result visited)
          (match packages
            (()
             (values result visited))
            ((head . tail)
             (if (set-contains? visited head)
                 (loop tail result depth visited)
                 (let ((next (edges head)))
                   (call-with-values
                       (lambda ()
                         (loop next
                               (cons head result)
                               (+ depth 1)
                               (set-insert head visited)))
                     (lambda (result visited)
                       (loop tail result depth visited))))))))))

  (with-store store
    (run-with-store store
      (mlet %store-monad ((edges (node-back-edges %bag-node-type (all-packages))))
        (return (get-dependents packages edges))))))

(define (check-type obj)
  (cond
    ((derivation? obj) "guix-derivation")
    ((file-like? obj) "guix-file-like-object")
    ((gexp? obj) "guix-gexp")
    ((list? obj) "list")
    ((number? obj) "number")
    ((procedure? obj) "procedure")
    ((string? obj) "string")
    (else "Unknown type.")))


(define (main . args)
  (match args
    (("stats" . team-name)
     (let ((team-name (car team-name)))
       (format #true "~{~a~^,~}~%"
               (list "module_file_name"
                     "build_system_name"
                     "package_name"
                     "package_guix_version"
                     "package_upstream_version"
                     "all_inputs_count"
                     "dependents_count"
                     "affect_ratio"))
       (stats team-name #:check-dependents? #true)))
    (("dependents" . pkg-name)
     (let* ((pkg-name (car pkg-name))
            (packages (dependents (find-packages-by-name pkg-name))))
       (format #true "- [ ] ~a [/][%]~%~{  - [ ] ~a~%~}"
               pkg-name
               (sort (delete pkg-name (map package-name packages))
                     (lambda (p1 p2)
                       (string<? p1 p2))))))
    (anything
     (format (current-error-port)
             "Usage: etc/teams-packages-stats.scm <command> [<args>]

;; Commands:~
;;   stats <team-name>
;;     get a list of packages belonging to the given <team-name> with basic
;;     affect ratio, which may help to plan cascade packages refresh task.%
;;     header: 
;;      module_file_name,
;;      build_system_name,
;;      package_name,
;;      package_guix_version,
;;      package_upstream_version,
;;      all_inputs_count,
;;      dependents_count,
;;      affect_ratio
;;   dependents <package-name>
;;     get a list of packages where <package-name> is in a first level of dependencies.%"))))

(apply main (cdr (command-line)))
