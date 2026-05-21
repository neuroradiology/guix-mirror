;;; GNU Guix --- Functional package management for GNU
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
(define-module (gnu packages scx)
  #:use-module (guix packages)
  #:use-module (guix build-system cargo)
  #:use-module ((guix licenses)
                #:prefix license:)
  #:use-module (gnu packages compression)
  #:use-module (gnu packages elf)
  #:use-module (gnu packages pkg-config)
  #:use-module (gnu packages linux)
  #:use-module (gnu packages llvm)
  #:use-module (gnu packages rust-crates)
  #:use-module (guix download))

(define (scx-inputs name)
  (cons*
   ;; Note: clang < 16 loses high 32 bits of 64 bit enums when
   ;; compiling BPF
   clang-21
   libbpf
   elfutils
   zlib
   `(,zstd "lib")
   bpftool
   pkg-config
   (cargo-inputs name)))

(define-public scx-lavd
  (package
    (name "scx-lavd")
    (version "1.1.1")
    (source
     (origin
       (method url-fetch)
       (uri (crate-uri "scx_lavd" version))
       (file-name (string-append name "-" version ".tar.gz"))
       (sha256
        (base32 "00ayxxwx93qgfk249v780w2vc166br16jpsknc56cjjwamyz437p"))))
    (build-system cargo-build-system)
    (arguments
     (list
      #:install-source? #f))
    (inputs (scx-inputs 'scx-lavd))
    (home-page "https://github.com/sched-ext/scx")
    (synopsis
     "Latency-criticality Aware Virtual Deadline (LAVD) scheduler based on sched_ext, which is a Linux kernel feature which enables implementing kernel thread schedulers in BPF and dynamically loading them.")
    (description
"This package provides a Latency-criticality Aware Virtual Deadline (LAVD)
scheduler based on sched_ext, which is a Linux kernel feature which enables
implementing kernel thread schedulers in BPF and dynamically loading them.")
    (license license:gpl2)))

(define-public scx-beerland
  (package
    (name "scx-beerland")
    (version "1.1.1")
    (source
     (origin
       (method url-fetch)
       (uri (crate-uri "scx_beerland" version))
       (file-name (string-append name "-" version ".tar.gz"))
       (sha256
        (base32 "0zk7nd2lncv44sms12lrsf34qb6pm0g6sphiyvzkmlwmcf9lj1ac"))))
    (build-system cargo-build-system)
    (arguments
     (list
      #:install-source? #f))
    (inputs (scx-inputs 'scx-beerland))
    (home-page "https://github.com/sched-ext/scx")
    (synopsis
     "Scheduler designed to prioritize locality and scalability.")
    (description
     "This package provides Scheduler designed to prioritize locality and scalability.")
    (license license:gpl2)))

(define-public scx-bpfland
  (package
    (name "scx-bpfland")
    (version "1.1.1")
    (source
     (origin
       (method url-fetch)
       (uri (crate-uri "scx_bpfland" version))
       (file-name (string-append name "-" version ".tar.gz"))
       (sha256
        (base32 "10b20i94fnkiwwd3nasjpabb7chbq6g4hy5vda336bmrprw7qgn2"))))
    (build-system cargo-build-system)
    (inputs (scx-inputs 'scx-bpfland))
    (home-page "https://github.com/sched-ext/scx")
    (synopsis
     "Vruntime-based sched_ext scheduler that prioritizes interactive workloads.")
    (description
     "This package provides a vruntime-based sched_ext scheduler that prioritizes
interactive workloads.")
    (license license:gpl2)))

(define-public scx-cosmos
  (package
    (name "scx-cosmos")
    (version "1.1.2")
    (source
     (origin
       (method url-fetch)
       (uri (crate-uri "scx_cosmos" version))
       (file-name (string-append name "-" version ".tar.gz"))
       (sha256
        (base32 "0bdqshkx40apdniq6s8a6kfzyy9vyydpb5bivqlf6jicdncbfg4a"))))
    (build-system cargo-build-system)
    (inputs (scx-inputs 'scx-cosmos))
    (home-page "https://github.com/sched-ext/scx")
    (synopsis
     "Lightweight scheduler optimized for preserving task-to-CPU locality")
    (description
     "This package provides Lightweight scheduler optimized for preserving task-to-CPU locality.")
    (license license:gpl2)))

(define-public scx-flash
  (package
    (name "scx-flash")
    (version "1.1.1")
    (source
     (origin
       (method url-fetch)
       (uri (crate-uri "scx_flash" version))
       (file-name (string-append name "-" version ".tar.gz"))
       (sha256
        (base32 "1pwzpdivhrargn4bcnk3wd1aqgh6ylbq4a3hsl4znydmfp4xf0nz"))))
    (build-system cargo-build-system)
    (arguments
     (list
      #:install-source? #f))
    (inputs (scx-inputs 'scx-flash))
    (home-page "https://github.com/sched-ext/scx")
    (synopsis
     "scheduler designed for multimedia and real-time audio processing workloads.")
    (description
     "This package provides a scheduler designed for multimedia and real-time audio
processing workloads.")
    (license license:gpl2)))
