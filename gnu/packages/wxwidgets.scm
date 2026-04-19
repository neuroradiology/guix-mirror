;;; GNU Guix --- Functional package management for GNU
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

(define-module (gnu packages wxwidgets)
  #:use-module (gnu packages toolkits)
  #:use-module (guix deprecation))

(define-deprecated/public-alias wxsvg
  (@ (gnu packages toolkits) wxsvg))

(define-deprecated/public-alias wxwidgets
  (@ (gnu packages toolkits) wxwidgets))

(define-deprecated/public-alias wxwidgets-3.0
  (@ (gnu packages toolkits) wxwidgets-3.0))

(define-deprecated/public-alias wxwidgets-gtk2
  (@ (gnu packages toolkits) wxwidgets-gtk2))

(define-deprecated/public-alias wxwidgets-sans-egl
  (@ (gnu packages toolkits) wxwidgets-sans-egl))

(define-deprecated/public-alias perl-alien-wxwidgets
  (@ (gnu packages toolkits) perl-alien-wxwidgets))

(define-deprecated/public-alias python-wxpython
  (@ (gnu packages toolkits) python-wxpython))
