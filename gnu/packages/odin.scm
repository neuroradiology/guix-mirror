;;; GNU Guix --- Functional package management for GNU
;;; Copyright © 2026 Nemin <bergengocia@protonmail.com>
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
  #:use-module (gnu packages)
  #:use-module (gnu packages autotools)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages llvm)
  #:use-module (guix build utils)
  #:use-module (guix build-system gnu)
  #:use-module (guix gexp)
  #:use-module (guix git-download)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (guix utils))

(define-public odin
  (package
    (name "odin")
    (version "dev-2026-02")
    (source
     (origin
       (method git-fetch)
       (uri (git-reference
              (url "https://github.com/odin-lang/Odin")
              (commit version)))
       (patches
        (append (search-patches "odin-no-which.patch")
                (search-patches "odin-system-raylib.patch")))
       (file-name (git-file-name name version))
       (sha256
        (base32 "0hdw6m67n9v8g1xp87c0hppd8slh5h5bb4sp6j22rkcpb4acf9af"))))
    (native-inputs (list automake autoconf))
    (propagated-inputs (list clang-21 lld-as-ld-wrapper))
    (inputs (list bash-minimal llvm-21))
    (build-system gnu-build-system)
    (arguments
     (list
      ;; We disable `make check`, but will later test the installation
      ;; manually. See phase `check-install.`
      #:tests? #f
      #:phases
      #~(modify-phases %standard-phases
          (delete 'configure)
          (add-before 'build 'set-env
            (lambda* (#:key inputs #:allow-other-keys)
              (let ((clang (search-input-file inputs "/bin/clang"))
                    (clang-pp (search-input-file inputs "/bin/clang++")))
                (setenv "CC" clang)
                (setenv "CXX" clang-pp))))
          (replace 'build
            (lambda _
              (invoke "make" "release-native")))
          (replace 'install
            (lambda _
              (let ((bin (in-vicinity #$output "bin"))
                    (share (in-vicinity #$output "share/odin")))
                ;; Install binary.
                (install-file "./odin" bin)
                (let ((llvm_config (in-vicinity #$llvm-21 "bin/llvm_config")))
                  (wrap-program (in-vicinity bin "odin")
                    ;; By default Odin searches for its standard library in
                    ;; the same folder as its installed. This environment
                    ;; variable ensures it instead looks for them in the
                    ;; appropriate folder.
                    `("ODIN_ROOT" ":" = (,share))
                    `("LLVM_CONFIG" ":" = (,llvm_config))))
                ;; Install libraries.
                (mkdir-p share)
                (for-each
                 (lambda (dir)
                   (copy-recursively dir (in-vicinity share dir)))
                 '("core" "base" "vendor" "shared")))))
          (add-after 'install 'compile-libraries
            (lambda _
              (let* ((share (in-vicinity #$output "share/odin"))
                     (vendor (in-vicinity share "vendor")))
                (for-each
                 (lambda (dir)
                   ;; Odin's standard vendored libraries come uncompiled, but
                   ;; have to be pre-compiled before they can be used. This
                   ;; phase does said pre-compilation.
                   (invoke "make" "-C" (format #f "~a/~a/src" vendor dir)))
                 '("cgltf" "stb" "miniaudio")))))
          (add-after 'compile-libraries 'check-install
            (lambda _
              (let ((odin-bin (in-vicinity #$output "bin/odin"))
                    (check-args
                     '("check"
                       "examples/all"
                       "-vet" "-vet-tabs"
                       "-strict-style"
                       "-vet-style"
                       "-warnings-as-errors"
                       "-disallow-do")))
                (for-each
                 (lambda (target)
                   (let* ((target-arg (string-append "-target:" target))
                          (extended-args (append check-args (list target-arg)))
                          (args-with-bin (cons* odin-bin extended-args)))
                     (apply invoke args-with-bin)))
                 '("linux_amd64"
                   "linux_i386"
                   "linux_arm32"
                   "linux_arm64"
                   "linux_riscv64"))))))))
    (home-page "https://odin-lang.org")
    (license license:zlib)
    (synopsis "Data-oriented programming language")
    (description "Odin is a general-purpose programming language with distinct typing
built for high performance, modern systems and data-oriented programming.")))

(define-public ols
  (let ((version "dev-2026-02")
        (short-commit "92b8c76"))
    (package
      (name "ols")
      (version version)
      (source
       (origin
         (method git-fetch)
         (uri
          (git-reference
            (url "https://github.com/DanielGavin/ols")
            (commit version)))
         (file-name (git-file-name name version))
         (modules '((guix build utils)))
         (snippet
          ;; We override version here to not rely on `git`.
          #~(substitute* "./build.sh"
              (("VERSION=.*")
               (format #f "VERSION=~a-~a" #$version #$short-commit))))
         (sha256
          (base32 "089mzls13lp0avz3wkx64badk1g3z9lfwf93gppmx8ll1cqiajnx"))))
      (inputs (list odin bash-minimal))
      (build-system gnu-build-system)
      (arguments
       (list
        #:phases
        #~(modify-phases %standard-phases
            (delete 'configure)
            (add-before 'build 'override-search-path
              (lambda _
                ;; OLS expects the "builtin" folder to be in the same directory
                ;; as itself. This tells it to look in `/share/ols` instead.
                (substitute* "./src/server/build.odin"
                  (("builtin_path := .*")
                   (format #f "builtin_path := \"~a\""
                           (in-vicinity #$output "share/ols"))))))
            (replace 'build
              (lambda _
                (invoke "./build.sh")
                (invoke "./odinfmt.sh")))
            ;; Checking is done after install so that the search path override
            ;; works.
            (delete 'check)
            (add-after 'install 'check
              (lambda* (#:key tests? #:allow-other-keys)
                (if tests?
                    (invoke "./build.sh" "test"))))
            (replace 'install
              (lambda _
                (let ((bin (in-vicinity #$output "bin"))
                      (share (in-vicinity #$output "share/ols")))
                  (install-file "./odinfmt" bin)
                  (mkdir-p share)
                  (copy-recursively "./builtin" share)
                  (install-file "./ols" bin)))))))
      (home-page "https://github.com/DanielGavin/ols")
      (license license:expat)
      (synopsis "Language server (LSP) for Odin")
      (description "OLS supports the following language server features:
@itemize
@item Completion,
@item Go to definition,
@item Semantic tokens,
@item Document symbols,
@item Rename,
@item References,
@item Signature help,
@item Hover.
@end itemize"))))
