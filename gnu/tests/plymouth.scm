;;; GNU Guix --- Functional package management for GNU
;;; Copyright © 2025 Danny Milosavljevic <dannym@scratchpost.org>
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

(define-module (gnu tests plymouth)
  #:use-module (gnu packages linux)
  #:use-module (gnu packages ocr)
  #:use-module (gnu services)
  #:use-module (gnu services desktop)
  #:use-module (gnu services xorg)
  #:use-module (gnu system)
  #:use-module (gnu system vm)
  #:use-module (gnu tests)
  #:use-module (guix gexp)
  #:use-module (srfi srfi-26)
  #:export (%test-plymouth-quit))

;; An OS with GDM, which requires plymouth-quit.  Plymouth is started by
;; the initrd, so plymouthd is already running when GDM tries to start.
;; This test verifies that plymouth-quit successfully tells plymouthd to
;; quit, allowing GDM to start.
(define %plymouth-gdm-os
  (operating-system
    (inherit %simple-os)
    (services
     (modify-services %desktop-services
       (gdm-service-type config => (gdm-configuration
                                    (inherit config)
                                    (wayland? #f)))))))

(define (run-plymouth-quit-test)
  "Run tests to verify that GDM starts successfully when plymouthd is
running, thanks to the plymouth-quit service."

  (define os (marionette-operating-system
              %plymouth-gdm-os
              #:imported-modules '((gnu services herd))))

  (define vm
    (virtual-machine
     (operating-system os)
     (memory-size 1024)))

  (define test
    (with-imported-modules '((gnu build marionette))
      #~(begin
          (use-modules (gnu build marionette)
                       (srfi srfi-26)
                       (srfi srfi-64))

          (let ((marionette (make-marionette (list #$vm))))

            (test-runner-current (system-test-runner #$output))
            (test-begin "plymouth-quit")

            (test-assert "plymouth-quit service has run"
              (marionette-eval
               '(begin
                  (use-modules (gnu services herd))
                  (start-service 'plymouth-quit))
               marionette))

            (test-assert "plymouthd process is gone"
              (marionette-eval
               `(let loop ((i 10))
                  (cond ((not (zero? (system* ,#$(file-append procps "/bin/pgrep")
                                              "-x" "plymouthd")))
                         #t)
                        ((> i 0)
                         (sleep 1)
                         (loop (- i 1)))
                        (else #f)))
               marionette))

            (test-assert "gdm is running"
              (marionette-eval
               '(begin
                  (use-modules (gnu services herd))
                  (start-service 'xorg-server))
               marionette))

            (test-assert "gdm login screen is up"
              (wait-for-screen-text marionette
                                    (cut string-contains <> "Guix")
                                    #:ocr #$(file-append ocrad "/bin/ocrad")
                                    #:ocr-arguments '("--invert")
                                    #:timeout 120))

            (test-end)))))

  (gexp->derivation "plymouth-quit-test" test))

(define %test-plymouth-quit
  (system-test
   (name "plymouth-quit")
   (description "Test that GDM starts successfully when plymouthd is
running, by way of the plymouth-quit service.")
   (value (run-plymouth-quit-test))))
