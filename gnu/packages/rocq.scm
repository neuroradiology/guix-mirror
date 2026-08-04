;;; GNU Guix --- Functional package management for GNU
;;; Copyright © 2018-2021 Julien Lepiller <julien@lepiller.eu>
;;; Copyright © 2018, 2019 Tobias Geerinckx-Rice <me@tobias.gr>
;;; Copyright © 2019 Dan Frumin <dfrumin@cs.ru.nl>
;;; Copyright © 2020 Brett Gilio <brettg@gnu.org>
;;; Copyright © 2020 Björn Höfling <bjoern.hoefling@bjoernhoefling.de>
;;; Copyright © 2020 raingloom <raingloom@riseup.net>
;;; Copyright © 2020 Robin Green <greenrd@greenrd.org>
;;; Copyright © 2021 Xinglu Chen <public@yoctocell.xyz>
;;; Copyright © 2021 Simon Tournier <zimon.toutoune@gmail.com>
;;; Copyright © 2022 Garek Dyszel <garekdyszel@disroot.org>
;;; Copyright © 2024 Foundation Devices, Inc. <hello@foundation.xyz>
;;; Copyright © 2024 Zheng Junjie <873216071@qq.com>
;;; Copyright © 2026 Dan Rostovtsev <dan@rostovtsev.org>
;;; Copyright © 2026 Jason Conroy <jconroy@tscripta.net>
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

(define-module (gnu packages rocq)
  #:use-module (gnu packages base)
  #:use-module (gnu packages gawk)
  #:use-module (gnu packages gtk)
  #:use-module (gnu packages multiprecision)
  #:use-module (gnu packages ocaml)
  #:use-module (guix build-system dune)
  #:use-module (guix gexp)
  #:use-module (guix git-download)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages))

(define (rocq-arguments opam-package-name)
  ;; Dune parallel build is not reproducible (in rocq and camlp-streams,
  ;; at least).
  ;; First observed in Rocq in 2019 by bmwiedemann at OpenSUSE.
  ;; - https://github.com/rocq-prover/rocq/issues/11229
  ;; Was escalated to a specific package by Rocq team in 2023.
  ;; - https://github.com/ocaml/camlp-streams/issues/9
  ;; Was escalated to Dune by Xavier Leroy in 2023.
  ;; - https://github.com/ocaml/dune/issues/9152
  ;; AFAIK, no patches addressing this in any project circa 2026.
  (list #:package opam-package-name
        #:build-flags ''("-j1")
        ;; The tests must be serial as well for reproducible builds.
        #:test-flags ''("-j1")))

(define-public rocq-runtime
  (package
    (name "rocq-runtime") ;see rocq-runtime.opam in rocq's git
    (version "9.2.0")
    (source
     (origin
       (method git-fetch)
       ;; Use github uri as recommended by "Contributing" docs.
       ;; Signed by Nicolas Tabareau (GPG: 5F6E82ADF36B53F6)
       (uri (git-reference
             (url "https://github.com/rocq-prover/rocq")
             (commit (string-append "V" version))))
       (file-name (git-file-name name version))
       (sha256
        (base32 "1rxq2cfqlbp8vzygmk6cwszbsn5l2vka0syhrafrnpn2rpyivya9"))))
    (build-system dune-build-system)
    (arguments
     (rocq-arguments "rocq-runtime"))
    (propagated-inputs (list ocaml-zarith camlzip ocaml-yojson))
    (inputs (list gmp))
    (native-inputs (list ocaml-ounit2 which))
    (native-search-paths
     (list
       (search-path-specification
         (variable "ROCQLIB")
         (separator #f)
         (files (list "lib/ocaml/site-lib/coq")))
       (search-path-specification
         (variable "ROCQRUNTIMELIB")
         (files (list "lib/ocaml/site-lib/rocq-runtime")))
       (search-path-specification
         (variable "ROCQPATH")
         (files (list "lib/ocaml/site-lib/coq/user-contrib")))))
    (home-page "https://rocq-prover.org/")
    (synopsis "Core Binaries and Tools for the Rocq Prover")
    (description
     "Rocq is an interactive theorem prover, or proof assistant.  It provides
a formal language to write mathematical definitions, executable algorithms
and theorems together with an environment for semi-interactive development
of machine-checked proofs.

This package includes the Rocq Prover core binaries, plugins, and tools, but
not the language's standard library implementation.")
    ;; The source code is distributed under lgpl2.1.
    ;; Some of the documentation is distributed under opl1.0+.
    (license (list license:lgpl2.1 license:opl1.0+))))

(define-public rocq-core
  (package
    (inherit rocq-runtime)
    (name "rocq-core") ;see rocq-core.opam in rocq's git
    (arguments
     (append (rocq-arguments "rocq-core")
             (list #:phases
                   ;; this is the only package in rocq that /needs/ a "dunestrap"
                   #~(modify-phases %standard-phases
                       (add-before 'build 'make-dunestrap
                         (lambda _
                           (invoke "make" "DUNEOPT=-j1" "COQ_SPLIT=1"
                                   "dunestrap")))))))
    (propagated-inputs (modify-inputs (package-propagated-inputs rocq-runtime)
                         (append rocq-runtime)))
    (synopsis "Standard library modules for Rocq Prover")
    (description
     "Rocq is an interactive theorem prover, or proof assistant.  It provides
 a formal language to write mathematical definitions, executable algorithms
and theorems together with an environment for semi-interactive development
of machine-checked proofs.

This package includes the Rocq standard library some other core language
libraries.")))

; The Rocq project refers to the pacakge as the "RocqIDE server," but has not
; yet changed the name of the opam package.
; https://rocq-prover.org/install
(define-public rocqide-server
  (package
    (inherit rocq-runtime)
    (name "rocqide-server") ;see coqide-server.opam in rocq's git
    (propagated-inputs (modify-inputs (package-propagated-inputs rocq-runtime)
                         (append rocq-runtime)))
    (arguments
     (rocq-arguments "coqide-server"))
    (synopsis "Rocq's XML protocol server")
    (description
     "Rocq is an interactive theorem prover, or proof assistant.  It provides
 a formal language to write mathematical definitions, executable algorithms
and theorems together with an environment for semi-interactive development
of machine-checked proofs.

This package provides the @code{coqidetop} language server, an implementation of
Rocq's XML protocol which allows clients, such as RocqIDE, to interact with
the Rocq Prover in a structured way.")))

(define-public rocqide
  (package
    (inherit rocq-runtime)
    (name "rocqide") ;see rocqide.opam in rocq's git
    (propagated-inputs (modify-inputs (package-propagated-inputs
                                       rocqide-server)
                         (append rocqide-server ocaml-lablgtk3-sourceview3)))
    (arguments
     (rocq-arguments "rocqide"))
    (synopsis "Rocq's IDE")
    (description
     "Rocq is an interactive theorem prover, or proof assistant.  It provides
 a formal language to write mathematical definitions, executable algorithms
and theorems together with an environment for semi-interactive development
of machine-checked proofs.

This package provides the RocqIDE, a graphical user interface for the
development of interactive proofs.")))

(define-public rocq-stdlib
  (package
    (name "rocq-stdlib")
    (version "9.2.0")
    (source
     (origin
       (method git-fetch)
       (uri (git-reference
              (url "https://github.com/rocq-prover/stdlib")
              (commit (string-append "V" version))))
       (file-name (git-file-name name version))
       (sha256
        (base32 "1qqyqj9c4jfjyxw3ji1bhf6d97klcdzzpa8xsj0pwf0hfpqmh8y9"))))
    (build-system dune-build-system)
    (arguments
     (rocq-arguments "rocq-stdlib"))
    (propagated-inputs
     (list rocq-core rocq-runtime))
    (home-page "https://rocq-prover.org/")
    (synopsis "Standard library of the Rocq Prover")
    (description
     "This package includes the Rocq Standard Library, that is to say, the set
of modules usually bound to the @code{Stdlib.*} namespace.")
    (license license:lgpl2.1)))

(define-public rocq-stdpp
  (package
    (name "rocq-stdpp")
    (version "1.13.0")
    (source
     (origin
       (method git-fetch)
       (uri (git-reference
              (url "https://gitlab.mpi-sws.org/iris/stdpp")
              (commit (string-append "stdpp-" version))))
       (file-name (git-file-name name version))
       (sha256
        (base32 "0b6xc5hhnc3gnyqsfjl87g5in92nz0ndyf1l1iwb1c5b6q3jhgwj"))))
    (build-system dune-build-system)
    (arguments
      (rocq-arguments "rocq-stdpp"))
    (propagated-inputs
     (list rocq-runtime rocq-core rocq-stdlib))
    (home-page "https://gitlab.mpi-sws.org/iris/stdpp")
    (synopsis "An extended \"Standard Library\" for Rocq")
    (description "The key features of this library are as follows: @itemize
@item It provides a great number of definitions and lemmas for common data
structures such as lists, finite maps, finite sets, and finite multisets.
@item It uses type classes for common notations (like @math{\\emptyset},
@math{\\cup}, and Haskell-style monad notations) so that these can be
overloaded for different data structures.  @item It uses type classes to keep
track of common properties of types, like it having decidable equality or
being countable or finite.  @item Most data structures are represented in
canonical ways so that Leibniz equality can be used as much as possible (for
example, for maps we have @math{m1 = m2} iff @math{\\forall i.\\; m1 !! i = m2
!! i}). On top of that, the library provides setoid instances for most types
and operations.  @item It provides various tactics for common tasks, like an
ssreflect inspired @code{done} tactic for finishing trivial goals, a simple
breadth-first solver @code{naive_solver}, an equality simplifier
@code{simplify_eq}, a solver @code{solve_proper} for proving compatibility of
functions with respect to relations, and a solver @code{set_solver} for goals
involving set operations.  @item It is entirely dependency- and axiom-free.
@end itemize")
    (license license:bsd-3)))

(define-public rocq-iris
  (package
    (name "rocq-iris")
    (version "4.5.0")
    (source
     (origin
       (method git-fetch)
       (uri (git-reference
              (url "https://gitlab.mpi-sws.org/iris/iris")
              (commit (string-append "iris-" version))))
       (file-name (git-file-name name version))
       (sha256
        (base32 "0148phvavkf6p0xg2g6882p6cs2lg56xja0wq50bpb39dpwshsm0"))))
    (build-system dune-build-system)
    (arguments
      (rocq-arguments "rocq-iris"))
    (propagated-inputs
     (list rocq-runtime rocq-core rocq-stdlib rocq-stdpp))
    (home-page "https://iris-project.org/")
    (synopsis
     "A Higher-Order Concurrent Separation Logic Framework with support for interactive proofs")
    (description
     "Iris is a framework for reasoning about the safety of concurrent programs using
concurrent separation logic.  It can be used to develop a program logic, for
defining logical relations, and for reasoning about type systems, among other
applications.  This package includes the base logic, Iris Proof Mode (IPM) /
@code{MoSeL}, and a general language-independent program logic; see
rocq-iris-heap-lang for an instantiation of the program logic to a particular
programming language.")
    (license license:bsd-3)))
