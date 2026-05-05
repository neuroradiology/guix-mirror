;;; GNU Guix --- Functional package management for GNU
;;; Copyright © 2026 Giacomo Leidi <therewasa@fishinthecalculator.me>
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

(define-module (gnu tests search)
  #:use-module (gnu)
  #:use-module (gnu services)
  #:use-module (gnu services search)
  #:use-module (gnu services networking)
  #:use-module (gnu system)
  #:use-module (gnu system vm)
  #:use-module (gnu tests)
  #:use-module (guix gexp))

(define test-configuration
  (meilisearch-configuration
    (log-file "/var/log/meilisearch.log")
    (http-address "localhost:8989")
    (shepherd-requirement
     (append '(networking)
             %default-meilisearch-shepherd-requirement))))

(define %meilisearch-os
  (simple-operating-system
   (service dhcpcd-service-type)
;;    (service dbus-root-service-type)
;;    (service polkit-service-type)
;;    (service elogind-service-type)
;;    (service iptables-service-type)
;;    (service rootless-podman-service-type
;;             (rootless-podman-configuration
;;               (containers-storage
;;                (mixed-text-file "storage.conf"
;;                 "[storage]
;; driver = \"vfs\""))))
;;    (service service-type
;;             (configuration
;;              (runtime 'podman)
;;              (verbose? #t)))
   (service meilisearch-service-type
            test-configuration)))

(define (run-meilisearch-test)
  (define os
    (marionette-operating-system
     (operating-system-with-gc-roots
      %meilisearch-os
      (list))
     #:imported-modules '((gnu build dbus-service)
                          (gnu services herd)
                          (guix combinators))))

  (define vm
    (virtual-machine
     (operating-system os)
     (volatile? #f)
     (memory-size 1024)
     (disk-image-size (* 2000 (expt 2 20)))
     (port-forwardings '())))

  (define test
    (with-imported-modules '((gnu build dbus-service)
                             (gnu build marionette))
      #~(begin
          (use-modules (srfi srfi-1) (srfi srfi-11) (srfi srfi-64)
                       (gnu build dbus-service)
                       (gnu build marionette))

          (define marionette
            ;; Relax timeout to accommodate older systems and
            ;; allow for pulling the image.
            (make-marionette (list #$vm) #:timeout 60))

          (test-runner-current (system-test-runner #$output))
          (test-begin "meilisearch")

          (marionette-eval
           '(begin
              (use-modules (gnu services herd))
              (wait-for-service 'user-processes #:timeout 60))
           marionette)

          (test-assert "meilisearch running"
            (marionette-eval
             '(begin
                (use-modules (gnu services herd))
                (wait-for-service 'meilisearch #:timeout 80))
             marionette))

          (test-assert "meilisearch listening"
            ;; Wait until meilisearch is actually listening.
            (wait-for-tcp-port 8989 marionette #:timeout 30))

          (test-equal "meilisearch health"
            "{\"status\":\"Meilisearch is running\"}"
            (let ((a (marionette-eval
                      '(begin
                         (use-modules (web client))
                         (define-values (response out)
                           (http-get "http://localhost:8989/health"))
                         (display out))
                      marionette)))
              (pk 'a a)
              #f))

          (test-end))))

  (gexp->derivation "meilisearch-test" test))

(define %test-meilisearch
  (system-test
   (name "meilisearch")
   (description "Test Meilisearch.")
   (value (run-meilisearch-test))))
