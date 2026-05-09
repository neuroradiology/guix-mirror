;;; Copyright © 2026 Yappaholic <sav.boyar@gmail.com>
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

(define-module (gnu packages odin)
  #:use-module (guix packages)
  #:use-module (guix git-download)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module (guix utils)
  #:use-module (guix build utils)
  #:use-module (guix build-system gnu)
  #:use-module ((guix licenses)
                #:prefix license:)
  #:use-module (gnu packages)
  #:use-module (gnu packages llvm)
  #:use-module (gnu packages base)
  #:export (odin)
  #:export (ols))

;; OLS needs to share the same version as Odin
(define package:version
  "2026.05")

(define package:commit
  (string-append "dev-"
                 (string-replace-substring package:version "." "-")))

(define odin
  (package
    (name "odin")
    (version package:version)
    (source
     (origin
       (method git-fetch)
       (uri (git-reference
             (url "https://github.com/odin-lang/Odin.git")
             (commit package:commit)))
       (file-name (git-file-name name version))
       (patches
        (append (search-patches "odin-raylib-system.patch")))
       (sha256
        (base32 "13ma2bfv56y0g59gf6kykawizq5n7wa5p7lz33ir2if59f2p41qc"))))
    (build-system gnu-build-system)
    (arguments
     (list
      #:phases
      #~(modify-phases %standard-phases
          (delete 'configure)
          (add-before 'build 'replace-version
            (lambda* _
              (substitute* "build_odin.sh"
                (("GIT_DATE=.*\n")
                 (string-append "GIT_DATE=" #$version "\n")))))
          (replace 'build
            (lambda* _
              (invoke "bash" "build_odin.sh" "release")))
          (delete 'check)
          (add-after 'install 'install-vendor
            (lambda* (#:key outputs #:allow-other-keys)
              (let* ((out (assoc-ref outputs "out"))
                     (share (string-append out "/share"))
                     (vendor (string-append share "/vendor"))
                     (core (string-append share "/core"))
                     (base (string-append share "/base")))
                (mkdir-p vendor)
                (mkdir-p core)
                (mkdir-p base)
                (copy-recursively "vendor" vendor)
                (copy-recursively "core" core)
                (copy-recursively "base" base))))
          (replace 'install
            (lambda* (#:key outputs inputs #:allow-other-keys)
              (let* ((out (assoc-ref outputs "out"))
                     (bin (string-append out "/bin"))
                     (share (string-append out "/share")))
                (install-file "odin" bin)
                (wrap-program (string-append bin "/odin")
                  ;; Path for odin libraries
                  `("ODIN_ROOT" "" =
                    (,share))
                  ;; Necessary since odin runtime depends on "clang" command
                  `("PATH" ":" prefix
                    (,(string-append (assoc-ref inputs "clang-toolchain")
                                     "/bin"))))))))))
    (native-inputs (list clang-toolchain-21))
    (inputs (list which))
    (native-search-paths
     (list (search-path-specification
            (variable "ODIN_ROOT")
            (files (list "share")))))
    (synopsis "The Data-Oriented Language for Sane Software Development")
    (description
     "Odin is a general-purpose programming language with
      distinct typing, built for high performance, modern systems,
      and built-in data-oriented data types. The Odin Programming Language,
      the C alternative for the joy of programming.")
    (license license:zlib)
    (home-page "https://github.com/odin-lang/Odin.git")))

(define ols
  (package
    (name "ols")
    (version package:version)
    (source
     (origin
       (method git-fetch)
       (uri (git-reference
             (url "https://github.com/DanielGavin/ols.git")
             (commit package:commit)))
       (file-name (git-file-name name version))
       (sha256
        (base32 "0knsrxpb6p0pfffmm0p1jrjzjcl6h214j53l5bj68p5gmg4ibm7n"))))
    (inputs (list odin))
    (build-system gnu-build-system)
    (arguments
     (list
      #:phases
      #~(modify-phases %standard-phases
          (delete 'configure)
          (delete 'check)
          ;; Replace VERSION in "build.sh" as it calls git
          (add-before 'build 'replace-version
            (lambda* _
              (substitute* "build.sh"
                (("dev-.*)")
                 (string-append "dev-" #$version)))))
          (replace 'build
            (lambda* _
              (invoke "bash" "build.sh")
              (invoke "bash" "odinfmt.sh")))
          (replace 'install
            (lambda* (#:key outputs #:allow-other-keys)
              (let* ((out (assoc-ref outputs "out"))
                     (share (string-append out "/share"))
                     (builtin (string-append share "/builtin"))
                     (bin (string-append out "/bin")))
                (mkdir-p builtin)
                (copy-recursively "builtin" builtin)
                (install-file "ols" bin)
                (wrap-program (string-append bin "/ols")
                  ;; Allows to get info on builtin odin types
                  `("OLS_BUILTIN_PROVIDER" =
                    (,builtin)))
                (install-file "odinfmt" bin)))))))
    (license license:expat)
    (synopsis "Language server for Odin")
    (description "This package provides language server for Odin.")
    (home-page "https://github.com/DanielGavin/ols.git")))
