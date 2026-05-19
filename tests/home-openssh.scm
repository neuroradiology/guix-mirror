;;; GNU Guix --- Functional package management for GNU
;;; Copyright © 2026 Sam Morris <scmorris.dev@gmail.com>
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

(define-module (tests home-openssh)
  #:use-module (gnu home services ssh)
  #:use-module (srfi srfi-64))

;;; Tests for the (gnu home services ssh) module.

(define serialize-openssh-host
  (@@ (gnu home services ssh) serialize-openssh-host))

(test-begin "home-openssh")

(test-equal "extra-content lines are indented within Host block"
  "Host example\n  UserKnownHostsFile /dev/null\n"
  (serialize-openssh-host
   (openssh-host
    (name "example")
    (extra-content "UserKnownHostsFile /dev/null\n"))))

(test-equal "multi-line extra-content is fully indented"
  "Host example\n  Foo bar\n  Baz qux\n"
  (serialize-openssh-host
   (openssh-host
    (name "example")
    (extra-content "Foo bar\nBaz qux\n"))))

(test-equal "unset fields produce no output"
  "Host example\n"
  ;; Regression: unset maybe-symbol fields (e.g. control-master) must not
  ;; appear as "ControlMaster %unset-marker%" in the output.
  (serialize-openssh-host
   (openssh-host
    (name "example"))))

(test-equal "control-master field is serialized when set"
  "Host example\n  ControlMaster auto\n"
  (serialize-openssh-host
   (openssh-host
    (name "example")
    (control-master 'auto))))

(test-end)
