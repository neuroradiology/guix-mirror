;;; GNU Guix --- Functional package management for GNU
;;; Copyright © 2013, 2025 Andreas Enge <andreas@enge.fr>
;;; Copyright © 2022 Andy Tai <atai@atai.org>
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

(define-module (gnu packages lesstif)
  #:use-module (guix build-system gnu)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module (guix git-download)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (gnu packages autotools)
  #:use-module (gnu packages c)
  #:use-module (gnu packages flex)
  #:use-module (gnu packages fontutils)
  #:use-module (gnu packages gcc)
  #:use-module (gnu packages image)
  #:use-module (gnu packages pkg-config)
  #:use-module (gnu packages xorg))

(define-public motif
  (package
    (name "motif")
    (version "2.5.2")
    (source
     (origin
       (method git-fetch)
       (uri (git-reference
             (url "https://github.com/thentenaar/motif")
             (commit (string-append "v" version))))
       (file-name (git-file-name name version))
       (sha256
        (base32 "028cah4ifc6miw5k8i6rzvrkbwfjq40n6lfyldnn40qwfsb61bb0"))))
    (build-system gnu-build-system)
    (arguments
     (list
      #:tests? #f ;The tests require an X server to run
      #:configure-flags #~'("--disable-demos")
      #:phases #~(modify-phases %standard-phases
          (replace 'bootstrap
            (lambda _
              (invoke "autoreconf" "-fi"))))))
    (inputs (list xorgproto))
    (propagated-inputs
      (list fontconfig
            freetype
            libpng
            libxcursor
            libxext
            libxft
            libxpm
            libxmu
            libxrandr
            libxrender
            libxt
            libx11
            xbitmaps))
    (native-inputs
      (list autoconf
            automake
            byacc
            flex
            gcc
            libtool
            pkg-config))
    (home-page "https://github.com/thentenaar/motif")
    (synopsis "Legendary toolkit for the X window system")
    (description
     "Motif is a standard graphical user interface, (as defined
by the IEEE 1295 specification), used on more than 200 hardware and software
platforms.  It provides application developers, end users, and system vendors
with a widely used environment for standardizing application presentation on a
wide range of platforms.")
    (license license:lgpl2.1+)))
