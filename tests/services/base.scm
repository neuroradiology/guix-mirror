;;; GNU Guix --- Functional package management for GNU
;;; Copyright © 2025 Ian Eure <ian@retrospec.tv>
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

(define-module (tests services base)
  #:use-module (guix diagnostics)
  #:use-module (guix channels)
  #:use-module (guix packages)
  #:use-module (gnu packages xorg)
  #:use-module (gnu bootloader)
  #:use-module (gnu bootloader grub)
  #:use-module (gnu services)
  #:use-module (gnu services base)
  #:use-module (gnu system)
  #:use-module (gnu system keyboard)
  #:use-module (gnu system file-systems)
  #:use-module ((srfi srfi-1) #:select (find))
  #:use-module (srfi srfi-64))

;;; Tests for the (gnu services base) module.

(define %os
  (operating-system
    (host-name "test")
    (bootloader
      (bootloader-configuration
        (bootloader grub-bootloader)
        (targets '("/dev/sdX"))))
    (file-systems
     (cons
      (file-system
        (device (file-system-label "my-root"))
        (mount-point "/")
        (type "ext4"))
      %base-file-systems))))

(define %channel
  (channel
    (inherit %default-guix-channel)
    (branch "next")))

(define next-channel-service
  (simple-service
   'guix-next-channel
   guix-service-type
   (guix-extension
     (channels
      (list %channel)))))



(test-begin "guix-service-type")

(let* ((%os' (operating-system
               (inherit %os)
               (services
                (cons
                 next-channel-service
                 (operating-system-user-services %os)))))
       (channels (guix-configuration-channels
                  (service-value
                   (fold-services
                    (operating-system-services %os')
                    #:target-type guix-service-type)))))
  (test-assert "channels may be extended"
    (memq %channel channels))

  (test-assert "default channels are still present"
    (memq %default-guix-channel channels)))

(test-end "guix-service-type")
