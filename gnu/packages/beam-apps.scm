;;; GNU Guix --- Functional package management for GNU
;;; Copyright © 2025, 2026 Igorj Gorjaĉev <igor@goryachev.org>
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

(define-module (gnu packages beam-apps)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix gexp)
  #:use-module (guix packages)
  #:use-module (guix download)
  #:use-module (guix git-download)
  #:use-module (guix build-system mix)
  #:use-module (guix build-system rebar))

(define-public expert
  (package
    (name "expert")
    (version "0.1.0")
    (source
     (origin
       (method git-fetch)
       (uri (git-reference
              (url "https://github.com/elixir-lang/expert")
              (commit (string-append "v" version))))
       (file-name (git-file-name name version))
       (sha256
        (base32
         "1qjrgzir8c1v3li4i1awijdc1d9bhs5nvam39w6n3myl92ysix5g"))))
    (build-system mix-build-system)
    (arguments
     (list
      #:tests? #f ; require running epmd
      #:vendorize? #t
      #:phases
      #~(modify-phases %standard-phases
          (add-after 'unpack-vendorize 'fixes
            (lambda _
              (substitute* "apps/expert/lib/expert/release.ex"
                (("\"deps\",") ""))))
          (add-before 'build 'prepare
            (lambda _
              (chdir "apps/expert")
              (setenv "MIX_HOME" (getcwd))))
          (replace 'build
            (lambda _
              (setenv "MIX_ENV" "prod")
              (invoke "mix" "compile")
              (invoke "mix" "release" "plain")))
          (replace 'install
            (lambda* (#:key inputs outputs #:allow-other-keys)
              (let* ((out (assoc-ref outputs "out"))
                     (rel "_build/prod/rel/plain")
                     (plain (string-append rel "/bin/plain"))
                     (sexpert (string-append rel "/bin/start_expert"))
                     (real ".expert-real"))
                (substitute* sexpert (("plain") real))
                (rename-file plain (string-append rel "/bin/" real))
                (rename-file sexpert (string-append rel "/bin/expert"))
                (copy-recursively rel out)
                (for-each
                 delete-file-recursively
                 (find-files
                  out (file-name-predicate "\\.bat$") #:directories? #t))))))))
    (inputs (append (beam-inputs 'expert)
                    (beam-inputs 'expert-engine)
                    (beam-inputs 'expert-forge)))
    (home-page "https://expert-lsp.org/")
    (synopsis "Official Elixir Language Server Protocol implementation")
    (description
     "Expert is the official language server implementation for the Elixir
programming language.")
    (license license:asl2.0)))
