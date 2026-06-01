;;; GNU Guix --- Functional package management for GNU
;;; Copyright © 2026 Denis 'GNUtoo' Carikli <GNUtoo@cyberdimension.org>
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

(define-module (guix build-system kconfig)
  #:use-module (guix build-system gnu)
  #:use-module (guix build-system)
  #:use-module (guix gexp)
  #:use-module (guix monads)
  #:use-module (guix packages)
  #:use-module (guix search-paths)
  #:use-module (guix store)
  #:use-module (guix utils)
  #:export (kconfig-build-system))

(define %kconfig-build-system-modules
  ;; Build-side modules imported by default.
  `((guix build kconfig-build-system)
    ,@%default-gnu-imported-modules))

(define* (kconfig-build name inputs
                            #:key
                            source
                            (tests? #t)
                            (test-target #f)
                            (phases '%standard-phases)
                            (defconfig-make-target "defconfig")
                            (kbuild-defconfig #f)
                            (defconfig-config #f)
                            (outputs '("out"))
                            (make-flags #~'())
                            (search-paths '())
                            (system (%current-system))
                            (guile #f)
                            (imported-modules %kconfig-build-system-modules)
                            (modules '((guix build kconfig-build-system)
                                       (guix build utils))))
  "Build SOURCE using the Kconfig build system, and with INPUTS."
  (define builder
    (with-imported-modules imported-modules
      #~(begin
          (use-modules #$@(sexp->gexp modules))
          (kconfig-build #:name #$name
                             #:source #+source
                             #:system #$system
                             #:test-target #$test-target
                             #:tests? #$tests?
                             #:phases #$phases
                             #:defconfig-make-target #$defconfig-make-target
                             #:kbuild-defconfig #$kbuild-defconfig
                             #:defconfig-config #$defconfig-config
                             #:bootstrap-scripts '() ; Automatic bootstrap
                             #:make-flags #$make-flags
                             #:outputs #$(outputs->gexp outputs)
                             #:search-paths
                             '#$(sexp->gexp
                                 (map search-path-specification->sexp
                                      search-paths))
                             #:inputs #$(input-tuples->gexp inputs)))))

  (mlet %store-monad  ((guile (package->derivation (or guile (default-guile))
                                                   system #:graft? #f)))
    (gexp->derivation name builder
                      #:system system
                      #:guile-for-build guile)))

(define* (lower name
                #:key source inputs native-inputs outputs system target
                #:allow-other-keys
                #:rest arguments)
  "Return a bag for NAME."

  (define private-keywords
    '(#:target #:inputs #:native-inputs #:outputs))

  (and (not target) ;; TODO: support cross-compilation
       (bag
         (name name)
         (system system)
         (target target)
         (host-inputs
          `(,@(if source `(("source" ,source)) '())
            ,@inputs
            ;; Keep the standard inputs of 'gnu-build-system'
            ,@(standard-packages)))
         (outputs outputs)
         (build kconfig-build)
         (arguments (strip-keyword-arguments private-keywords arguments)))))

(define kconfig-build-system
  (build-system
    (name 'kconfig)
    (description
     "The Kconfig Build System—i.e., make menuconfig && make && make install")
    (lower lower)))
