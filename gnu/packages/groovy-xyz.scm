;;; GNU Guix --- Functional package management for GNU
;;; Copyright © 2026 Constantin Tarasov <tarcv@proton.me>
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

(define-module (gnu packages groovy-xyz)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (guix git-download)
  #:use-module (guix utils)
  #:use-module (guix gexp)
  #:use-module (guix build-system ant)
  #:use-module (gnu packages)
  #:use-module (gnu packages groovy)
  #:use-module (gnu packages java))

(define-public setup-build-and-check-with-groovyc
  (lambda _
    '(lambda _
       (substitute* "build.xml"
         (("(<javac([^>]+))(/>|>(([^/]+(/[^j])?)*)</javac>)"
           _ prefix args _ body)
          (string-append
           "<taskdef name=\"groovyc\""
           " classname=\"org.codehaus.groovy.ant.Groovyc\""
           " classpathref=\"classpath\"/>"
           "<groovyc " args " fork=\"true\">"
           body
           "<javac debug=\"true\" " args ">"
           body
           "</javac></groovyc>"))))))
