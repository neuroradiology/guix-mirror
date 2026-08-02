;;; GNU Guix --- Functional package management for GNU
;;; Copyright © 2026 Alex Korzh <alex@korzh.me>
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

(define-module (gnu tests smartd)
  #:use-module (gnu tests)
  #:use-module (gnu system)
  #:use-module (gnu system vm)
  #:use-module (gnu services)
  #:use-module (gnu services linux)
  #:use-module (guix gexp)
  #:export (%test-smartd))

(define %smartd-os
  (simple-operating-system
   (service smartd-service-type
            (smartd-configuration
             ;; The virtual disks of the test machine do not implement
             ;; S.M.A.R.T., so keep smartd running even though it has nothing
             ;; to monitor.
             (extra-options '("--quit" "never"))))))

(define (run-smartd-test)
  "Run tests in %smartd-os, which has smartd running."
  (define os
    (marionette-operating-system
     %smartd-os
     #:imported-modules '((gnu services herd))))

  (define vm
    (virtual-machine os))

  (define test
    (with-imported-modules '((gnu build marionette))
      #~(begin
          (use-modules (srfi srfi-64)
                       (gnu build marionette))

          (define marionette
            (make-marionette (list #$vm)))

          (test-runner-current (system-test-runner #$output))
          (test-begin "smartd")

          (test-assert "service starts"
            (marionette-eval
             '(begin
                (use-modules (gnu services herd))
                (start-service 'smartd))
             marionette))

          ;; Since smartd finds no device to monitor here, wait before checking
          ;; that it did not exit right after startup.
          (test-assert "smartd is alive"
            (marionette-eval
             '(begin
                (use-modules (gnu services herd)
                             (srfi srfi-1))

                (sleep 2)
                (live-service-running
                 (find (lambda (live)
                         (memq 'smartd (live-service-provision live)))
                       (current-services))))
             marionette))

          (test-end))))

  (gexp->derivation "smartd-test" test))

(define %test-smartd
  (system-test
   (name "smartd")
   (description "Test that smartd is running.")
   (value (run-smartd-test))))
