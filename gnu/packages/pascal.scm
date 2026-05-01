;;; GNU Guix --- Functional package management for GNU
;;; Copyright © 2017 David Hashe <david.hashe@dhashe.com>
;;; Copyright © 2017 Kei Kebreau <address@hidden>
;;; Copyright © 2020 Eric Bavier <bavier@posteo.net>
;;; Copyright © 2021 Maxim Cournoyer <maxim@guixotic.coop>
;;; Copyright © 2022 Ricardo Wurmus <rekado@elephly.net>
;;; Copyright © 2023 Efraim Flashner <efraim@flashner.co.il>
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

(define-module (gnu packages pascal)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (guix download)
  #:use-module (guix git-download)
  #:use-module (guix gexp)
  #:use-module (guix utils)
  #:use-module (guix build-system gnu)
  #:use-module (guix build-system trivial)
  #:use-module (gnu packages)
  #:use-module (gnu packages base)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages bootstrap)
  #:use-module (gnu packages compression)
  #:use-module (gnu packages cross-base)
  #:use-module (gnu packages gcc)
  #:use-module (gnu packages glib)
  #:use-module (gnu packages gtk)
  #:use-module (gnu packages ncurses)
  #:use-module (gnu packages perl)
  #:use-module (gnu packages pkg-config)
  #:use-module (gnu packages qt)
  #:use-module (gnu packages xml)
  #:use-module (gnu packages xorg)
  #:use-module (srfi srfi-1)
  #:use-module (ice-9 match))

(define-public tp2cc
  (package
    (name "tp2cc")
    (version "2.3.24")
    (source (origin
              (method git-fetch)
              (uri (git-reference
                     (url "https://github.com/daym/tp2cc.git")
                     (commit (string-append "v" version))))
              (file-name (git-file-name name version))
              (sha256
               (base32
                "1ahmaimgxbz5pcv9q3x2clps3jr81qj0ivbjlmhgqiwcb75xxvkz"))))
    (build-system gnu-build-system)
    (arguments
     (list #:test-target "check"
           #:make-flags
           #~(let ((cc #$(cond
                           ((target-x86-64?)
                            "i686-linux-gnu-gcc")
                           (else
                            (cc-for-target))))
                    (cxx #$(cond
                            ((target-x86-64?)
                             "i686-linux-gnu-g++")
                            (else
                             (cxx-for-target))))
                    (san (string-append
                          "-fsanitize=address,undefined"
                          " -fno-omit-frame-pointer"
                          " -fno-sanitize-recover=address,undefined")))
               (list (string-append "CC=" cc)
                     (string-append "CXX=" cxx)
                     (string-append "CFLAGS="
                                    "-std=gnu11 -O2 -g -Wall -Wextra -Wpedantic "
                                    san)
                     (string-append "CXXFLAGS="
                                    "-std=c++20 -O2 -g -Wall -Wextra -Wpedantic "
                                    "-Wno-unused-parameter "
                                    san)
                     ;; Sanitizer requires that (for example on powerpc-linux).
                     "LDLIBS=-latomic"
                     (string-append "PREFIX=" (assoc-ref %outputs "out"))))
           #:phases
           #~(modify-phases %standard-phases
               (add-before 'build 'fail-on-ub
                 (lambda _
                   (setenv "ASAN_OPTIONS"
                           "detect_leaks=0:halt_on_error=1:abort_on_error=1:print_stacktrace=1")
                   (setenv "UBSAN_OPTIONS"
                           "halt_on_error=1:print_stacktrace=1")))
               (replace 'configure
                 (lambda* (#:key inputs #:allow-other-keys)
                   (substitute* '("include/tp2cc_rt/prelude.h"
                                  "tests/test_runtime.cc")
                     (("/bin/sh")
                      (string-append (assoc-ref inputs "bash-minimal")
                                     "/bin/sh"))))))))
    (inputs
     (list bash-minimal))
    (native-inputs
     (cond ((target-x86-64?)
            (list (cross-gcc-toolchain "i686-linux-gnu")))
           (else
            '())))
    (synopsis "1998-Turbo Pascal to C++ compiler")
    (description "This package provides a Pascal compiler for 1998-era
Turbo Pascal, written in C++.")
    (home-page "https://github.com/daym/tp2cc/")
    (license license:expat)))

(define %fpc-version "3.2.2")
(define %fpc-release-date "2021/05/19")

;; FPC's CPU identifier, used in `-d<cpu>', target-triple directory
;; names, and macro defines.  Call inside a gexp via `#$' (or a
;; quasiquote via `,') so the cond evaluates at package-lowering time,
;; when %current-system is bound.
(define (fpc-cpu-name)
  (cond ((target-x86-32?)  "i386")
        ((target-x86-64?)  "x86_64")
        ((target-aarch64?) "aarch64")
        ((target-ppc32?)   "powerpc")
        ((target-ppc64le?) "powerpc64")
        ((target-arm32?)   "arm")
        (else (error "FPC: unsupported target CPU"))))

;; The compiler binary FPC names after the CPU (`ppc386', `ppcppc',
;; `ppcx64', ...).  compiler_cycle writes this into compiler/ in the
;; build tree; `make install' drops it under lib/fpc/<ver>/, and we
;; symlink it into bin/.
(define (fpc-native-ppc)
  (string-append
   "ppc"
   (cond ((target-x86-32?)  "386")
         ((target-x86-64?)  "x64")
         ((target-aarch64?) "a64")
         ((target-ppc32?)   "ppc")
         ((target-ppc64le?) "ppc64")
         ((target-arm32?)   "arm")
         (else (error "FPC: unsupported target CPU")))))

;; <cpu>-<os> as FPC writes it, used in unit directories
;; (rtl/units/<triple>), intermediate bin/<triple>/, and stamp
;; filenames (build-stamp.<triple>).
(define (fpc-target-triple)
  (string-append (fpc-cpu-name)
                 "-linux"))

(define %fpc-linux-cross-targets
  '(("i386"      "linux" "i686-linux-gnu-"        "binutils-i686"    "i386"      "386")
    ("x86_64"    "linux" "x86_64-linux-gnu-"      "binutils-x86_64"  "x86_64"    "x64")
    ("aarch64"   "linux" "aarch64-linux-gnu-"     "binutils-aarch64" "aarch64"   "a64")
    ("arm"       "linux" "arm-linux-gnueabihf-"   "binutils-arm"     "arm"       "arm")
    ("powerpc"   "linux" "powerpc-linux-gnu-"     "binutils-ppc"     "powerpc"   "ppc")
    ("powerpc64" "linux" "powerpc64le-linux-gnu-" "binutils-ppc64le" "powerpc64" "ppc64")))

(define (fpc-cross-target-output target)
  (list-ref target 4))

(define (fpc-cross-target cpu os prefix label output suffix)
  (list cpu os prefix label output suffix))

(define (fpc-cross-target/no-binutils cpu os output suffix)
  (fpc-cross-target cpu os "" #f output suffix))

(define (fpc-cross-target-outputs targets)
  (delete-duplicates (map fpc-cross-target-output targets)))

(define (fpc-retarget-cross-target target os)
  (match target
    ((cpu _ prefix label output suffix)
     (list cpu os prefix label output suffix))))

(define (fpc-linux-os-cross-targets os cpus)
  (map (lambda (target) (fpc-retarget-cross-target target os))
       (filter (lambda (target)
                 (member (fpc-cross-target-output target) cpus))
               %fpc-linux-cross-targets)))

(define (scheme-object->string obj)
  (call-with-output-string
    (lambda (port)
      (write obj port))))

;;; The tp2cc-built fpc-2.6.0 stage1 is restricted to CPUs that this
;;; bootstrap path can translate and build directly.  On x86_64 hosts it
;;; intentionally starts as the 32-bit sibling compiler, ppc386; fpc-3.0.0
;;; performs the later ppc386 -> ppcx64 transition.  These helpers name
;;; the stage1 compiler and target triple.

(define (fpc-stage1-cpu-name)
  (cond ((target-x86?)
         "i386")
        ((target-ppc32?)
         "powerpc")
        ((target-arm32?)
         "arm")
        (else
         (error "FPC stage1: unsupported host CPU"))))

(define (fpc-stage1-ppc)
  (string-append
   "ppc"
   (cond ((target-x86?)
          "386")
         ((target-ppc32?)
          "ppc")
         ((target-arm32?)
          "arm")
         (else
          (error "FPC stage1: unsupported host CPU")))))

(define (fpc-stage1-target-triple)
  (string-append (fpc-stage1-cpu-name)
                 "-linux"))

;; CPU-specific subset of fpc-2.6.0's `def_system_macro' calls in
;; compiler/options.pas: the i386, powerpc, and arm blocks plus matching
;; endian defines, default cputype/fputype strings, and the
;; `{$if defined(x86) or defined(arm)}' INTERNAL_BACKTRACE /
;; pocall_register REGCALL macros.  The ARM entry builds the stage1
;; compiler as ARMEL/EABI; fpc-2.6.0's EABI path then selects FPUSOFT
;; unless a different FPU is explicitly requested.  CPU-independent macros
;; stay at the call site.
(define (fpc-stage1-cpu-defines)
  (cond ((target-x86?)
         '("-dI386"
           "-dCPU86" "-dCPU87" "-dCPU386"
           "-dCPUI386" "-dCPU32"
           "-dFPC_HAS_TYPE_EXTENDED"
           "-dFPC_HAS_RESOURCES"
           "-dINTERNAL_BACKTRACE" "-dREGCALL"
           "-dCPUPENTIUM" "-dFPUX87"
           "-dENDIAN_LITTLE" "-dFPC_LITTLE_ENDIAN"))
        ((target-ppc32?)
         '("-dPOWERPC"
           "-dCPUPOWERPC" "-dCPUPOWERPC32" "-dCPU32"
           "-dFPC_INCLUDE_SOFTWARE_INT64_TO_DOUBLE"
           "-dFPC_CURRENCY_IS_INT64" "-dFPC_COMP_IS_INT64"
           "-dCPUPPC604" "-dFPUSTANDARD"
           "-dENDIAN_BIG" "-dFPC_BIG_ENDIAN"))
        ((target-arm32?)
         ;; Build the compiler source in the ARMEL personality so its target
         ;; info defaults to EABI.  `FPC_ABI_EABI' and `FPUSOFT' mirror what
         ;; fpc-2.6.0 defines after processing -CaEABI with no explicit -Cf.
         '("-dARM" "-dCPU32"
           "-dCPUARM" "-dCPUARMEL" "-dFPC_ARMEL" "-dFPC_ABI_EABI"
           "-dFPC_INCLUDE_SOFTWARE_INT64_TO_DOUBLE"
           "-dFPC_CURRENCY_IS_INT64" "-dFPC_COMP_IS_INT64"
           "-dCPUARMV3" "-dFPUSOFT"
           "-dENDIAN_LITTLE" "-dFPC_LITTLE_ENDIAN"))
        (else
         (error "fpc-stage1-cpu-defines: unsupported host CPU"))))


;; FPC bootstrap entry point.  tp2cc translates fpc-2.6.0's own
;; Pascal source to C++; that C++ binary (stage1) is just complete
;; enough to recompile the Pascal source against fpc's own RTL,
;; producing the first FPC compiler for `fpc-stage1-cpu-name'.  On
;; x86_64 this is intentionally ppc386, not ppcx64; fpc-3.0.0 performs
;; that cross-CPU transition.  Everything downstream (fpc-3.0.0,
;; fpc-3.2.2) bootstraps from this.
;;
;; fpc-2.6.0 is the earliest version whose RTL accepts VER2_6+ (its own
;; version) and whose compiler understands constref, {$modeswitch}, and
;; the "deprecated 'reason'" hint directive used by later RTLs.  It is
;; chosen for source-language compatibility; Makefile and linker-script
;; bootstrap bugs are handled in the stages where they are exercised.
(define-public fpc-2.6.0
  (package
    (name "fpc")
    (version "2.6.0")
    (source (origin
              (method url-fetch)
              (uri (string-append
                    "mirror://sourceforge/freepascal/Source/"
                    version "/fpc-" version ".source.tar.gz"))
              (sha256
               (base32
                "13sbgkm08ykrfj7mma56plfbja4cm1qsn8ismisngs3cplcf3zxi"))
              (patches
               (search-patches "fpc-2.6.0-aoptobj-tpaiprop-create-drop-reintroduce.patch"
                               "fpc-2.6.0-avoid-packed-aggregate-access.patch"
                               "fpc-2.6.0-crefs-trefitem-getcopy-drop-reintroduce.patch"
                               "fpc-2.6.0-drop-charset-usage.patch"
                               "fpc-2.6.0-drop-heapstatus-debug-reporting.patch"
                               "fpc-2.6.0-dynamic-spill-temp-array.patch"
                               "fpc-2.6.0-node-getcopy-self-var-arg.patch"
                               "fpc-2.6.0-parser-local-verbosity-carrier.patch"
                               "fpc-2.6.0-replace-array-of-const-calls-with-string-concat.patch"
                               "fpc-2.6.0-resolve-compilerwidechar-size.patch"
                               "fpc-2.6.0-use-compiler-inline-ids-for-typedfile.patch"
                               "fpc-2.6.0-use-cutils-align.patch"
                               "fpc-2.6.0-use-first-char-address-for-byte-buffer.patch"
                               "fpc-2.6.0-use-local-allfilesmask.patch"
                               "fpc-2.6.0-use-pchar-subtraction-for-objdump-symbol-name.patch"
                               "fpc-2.6.0-use-runtime-sizeof-for-pointer-width-conditionals.patch"
                               "fpc-2.6.0-use-system-paramstr.patch"))))
    (build-system gnu-build-system)
    (arguments
     (list #:tests? #f
           #:modules '((ice-9 match)
                       (ice-9 rdelim)
                       (guix build gnu-build-system)
                       (guix build utils))
           #:make-flags
           #~(list (string-append "CPU_TARGET=" #$(fpc-stage1-cpu-name))
                   "OS_TARGET=linux"
                   "BINUTILSPREFIX=")
           #:phases
           #~(modify-phases %standard-phases
               (add-after 'unpack 'clean-bootstrap-artifacts
                 (lambda _
                   (for-each delete-file (find-files "." "\\.s$"))
                   (for-each delete-file (find-files "." "\\.a$"))
                   (for-each delete-file (find-files "." "\\.o$"))
                   (for-each delete-file (find-files "." "\\.ppu$"))))
               (add-after 'unpack 'patch-release-date
                 (lambda _
                   (substitute* "compiler/version.pas"
                     (("\\{\\$I %DATE%\\}")
                      "'unknown'"))))
               (add-after 'unpack 'make-samplecfg-dummy
                 (lambda _
                   ;; samplecfg invokes fpcmkcfg to create fpc.cfg.  The
                   ;; upstream script doesn't do error checking--so the build
                   ;; would continue after that invocation failed since the
                   ;; commawnd is missing (since it doesn't get built were
                   ;; since it depends on fcl-base, fcl-process and on a
                   ;; template library--seems excessive).
                   ;; But that config file is not required for bootstrapping
                   ;; anyway, so just make it not fail here.
                   (substitute* "compiler/utils/samplecfg"
                     (("^HOSTOS=.*$" line)
                      (string-append "exit 0\n" line)))))
               (delete 'configure)
               (add-before 'build 'bootstrap-compiler
                 (lambda* (#:key inputs native-inputs make-flags #:allow-other-keys)
                   (let* ((source-dir (getcwd))
                          (stage0-dir "bootstrap")
                          (stage1-dir (string-append source-dir "/" stage0-dir "/stage1"))
                          (all-native (or native-inputs inputs))
                          (tp2cc (string-append (assoc-ref all-native "tp2cc")
                                                "/bin/tp2cc"))
                          (runtime-libdir (string-append (assoc-ref all-native "tp2cc")
                                                         "/lib"))
                          (msg-file (string-append source-dir "/compiler/msg/errore.msg"))
                          (cxx #$(cond
                                   ((target-x86-64?)
                                    "i686-linux-gnu-g++")
                                   (else
                                    (cxx-for-target))))
                          (san "-fsanitize=address,undefined -fno-omit-frame-pointer")
                          (cxxflags
                           (string-append
                            "-O0 -g"
                            ;; Build the translated stage1 as a
                            ;; position-independent executable so ASan can
                            ;; reserve its shadow mapping instead of
                            ;; colliding with a fixed compiler image.
                            " -Wno-narrowing -std=gnu++20 -fPIE"
                                          " -I" (assoc-ref all-native "tp2cc")
                                          "/include " san))
                          (compiler-dir-flags
                           (append
                            (list (string-append "-Fu" source-dir "/compiler")
                                  (string-append "-Fi" source-dir "/compiler")
                                  (string-append "-Fu" source-dir "/compiler/"
                                                 #$(fpc-stage1-cpu-name))
                                  (string-append "-Fi" source-dir "/compiler/"
                                                 #$(fpc-stage1-cpu-name)))
                            ;; x86 has a shared compiler/x86 subdir
                            ;; (i386, x86_64); powerpc has compiler/ppcgen
                            ;; (powerpc).
                            (let ((shared #$(cond ((target-x86?)
                                                   "x86")
                                                  ((target-ppc32?)
                                                   "ppcgen")
                                                  (else #f))))
                              (if (and shared
                                       (file-exists?
                                        (string-append source-dir
                                                       "/compiler/" shared)))
                                  (list (string-append "-Fu" source-dir
                                                       "/compiler/" shared)
                                        (string-append "-Fi" source-dir
                                                       "/compiler/" shared))
                                  '()))
                            (list (string-append "-Fu" source-dir "/compiler/systems")
                                  (string-append "-Fi" source-dir "/compiler/systems")))))
                     (setenv "ASAN_OPTIONS"
                             "malloc_context_size=5:quarantine_size_mb=16:halt_on_error=1:abort_on_error=1:print_stacktrace=1:detect_leaks=0")
                     (setenv "UBSAN_OPTIONS"
                             "halt_on_error=1:print_stacktrace=1")
                     (let* ((xtc (assoc-ref all-native "cross-gcc-toolchain"))
                            (wrap-dir (string-append source-dir "/.nativebin"))
                            (binutils-dir
                             (if xtc
                                 wrap-dir
                                 (dirname (search-input-file all-native "/bin/as")))))
                       (when xtc
                         (mkdir-p wrap-dir)
                         (for-each
                          (lambda (tool)
                            (match (find-files
                                    (string-append xtc "/bin")
                                    (string-append "-gnu-" tool "$"))
                              ((prefixed)
                               (symlink prefixed
                                        (string-append wrap-dir "/" tool)))))
                          '("as" "ld" "ar" "ranlib")))
                       (setenv "PATH" (string-append binutils-dir ":"
                                                     (getenv "PATH"))))
                     (mkdir-p stage1-dir)
                     ;; Define every conditional-compile macro fpc-2.6.0's
                     ;; option parser auto-defines for the host CPU /
                     ;; linux build.  fpc would add these at runtime via
                     ;; `def_system_macro' (compiler/options.pas)
                     ;;
                     ;; Sources (compiler/options.pas):
                     ;;   - target shortname and extradefines: TargetOptions
                     ;;   - endian/abi/feature/cpu/fpu macros: same procedure
                     ;;   - global VER*, FPC_*, FPC_HAS_TYPE_*,
                     ;;     FPC_HAS_FEATURE_*: read_arguments
                     ;;   - FPC_LINK_STATIC default: top of file
                     ;;
                     ;; -dNoDbgDwarf forces the dwarf debug-info
                     ;; backend off (it would use array-of-const parsing
                     ;; tp2cc doesn't yet handle).
                     (apply invoke tp2cc "emit-all"
                            (append
                             (list "-m" ; create Makefile
                                   "-dFPC"
                                   "-dEXTERN_MSG"
                                   "-dVER2" "-dVER2_6" "-dVER2_6_0"
                                   "-dLINUX" "-dUNIX" "-dHASUNIX"
                                   "-dPARAOUTFILE"
                                   "-dRESSTRSECTIONS"
                                   "-dFPC_HASFIXED64BITVARIANT"
                                   "-dFPC_HASINTERNALOLEVARIANT2VARIANTCAST"
                                   "-dFPC_HAS_VARSETS"
                                   "-dFPC_HAS_VALGRINDBOOL"
                                   "-dFPC_HAS_STR_CURRENCY"
                                   "-dFPC_REAL2REAL_FIXED"
                                   "-dFPC_STRTOCHARARRAYPROC"
                                   "-dFPC_STRTOSHORTSTRINGPROC"
                                   "-dFPC_OBJFPC_EXTENDED_IF"
                                   "-dFPC_HAS_OPERATOR_ENUMERATOR"
                                   "-dFPC_HAS_CONSTREF"
                                   "-dFPC_STATICRIPFIXED"
                                   "-dFPC_HAS_UNICODESTRING"
                                   "-dFPC_RTTI_PACKSET1"
                                   "-dFPC_HAS_CEXTENDED"
                                   "-dFPC_HAS_INTERNAL_SAR"
                                   "-dFPC_HAS_MEMBAR"
                                   "-dFPC_SETBASE_USED"
                                   "-dSTR_CONCAT_PROCS"
                                   "-dFPC_HAS_FEATURE_SUPPORT"
                                   "-dFPC_HAS_TYPE_DOUBLE"
                                   "-dFPC_HAS_TYPE_SINGLE"
                                   "-dFPC_LINK_STATIC"
                                   "-dFPC_HAS_FEATURE_HEAP"
                                   "-dFPC_HAS_FEATURE_INITFINAL"
                                   "-dFPC_HAS_FEATURE_RTTI"
                                   "-dFPC_HAS_FEATURE_CLASSES"
                                   "-dFPC_HAS_FEATURE_EXCEPTIONS"
                                   "-dFPC_HAS_FEATURE_EXITCODE"
                                   "-dFPC_HAS_FEATURE_ANSISTRINGS"
                                   "-dFPC_HAS_FEATURE_WIDESTRINGS"
                                   "-dFPC_HAS_FEATURE_TEXTIO"
                                   "-dFPC_HAS_FEATURE_CONSOLEIO"
                                   "-dFPC_HAS_FEATURE_FILEIO"
                                   "-dFPC_HAS_FEATURE_RANDOM"
                                   "-dFPC_HAS_FEATURE_VARIANTS"
                                   "-dFPC_HAS_FEATURE_OBJECTS"
                                   "-dFPC_HAS_FEATURE_DYNARRAYS"
                                   "-dFPC_HAS_FEATURE_THREADING"
                                   "-dFPC_HAS_FEATURE_COMMANDARGS"
                                   "-dFPC_HAS_FEATURE_PROCESSES"
                                   "-dFPC_HAS_FEATURE_STACKCHECK"
                                   ;"-dFPC_HAS_FEATURE_DYNLIBS"
                                   "-dFPC_WIDESTRING_EQUAL_UNICODESTRING"
                                   "-dNoDbgDwarf"
                                   "-dNOTARGETAMIGA" "-dNOTARGETBEOS"
                                   "-dNOTARGETFREEBSD" "-dNOTARGETGO32V1"
                                   "-dNOTARGETGO32V2" "-dNOTARGETOS2"
                                   "-dNOTARGETPALMOS" "-dNOTARGETQNX"
                                   "-dNOTARGETSUNOS" "-dNOTARGETWIN32"
                                   "-dNOTARGETNETBSD" "-dNOTARGETOPENBSD"
                                   "-dNOTARGETDARWIN" "-dNOTARGETNETWARE"
                                   "-dNOTARGETEMX")
                             '#$(fpc-stage1-cpu-defines)
                             ;; x86 CPUs get inline rol/ror, bsf/bsr,
                             ;; and abs_long support.
                             '#$(cond ((target-x86?)
                                       '("-dFPC_HAS_INTERNAL_ROX"
                                         "-dFPC_HAS_INTERNAL_BSX"
                                         "-dFPC_HAS_INTERNAL_ABS_LONG"))
                                      ((target-arm32?)
                                       '("-dFPC_HAS_INTERNAL_ROX"))
                                      ((target-ppc32?)
                                       '("-dFPC_HAS_INTERNAL_ROX"
                                         "-dFPC_HAS_INTERNAL_ABS_LONG"))
                                      (else '()))
                             compiler-dir-flags
                             (list (string-append "-Fi" source-dir "/rtl/inc")
                                   (string-append "-Fi" source-dir "/rtl/"
                                                  #$(fpc-stage1-cpu-name))
                                   (string-append "-Fi" source-dir "/rtl/linux")
                                   (string-append "-Fi" source-dir "/rtl/linux/"
                                                  #$(fpc-stage1-cpu-name))
                                   (string-append "-Fi" source-dir "/rtl/unix")
                                   (string-append "-Fi" source-dir "/rtl/objpas")
                                   (string-append "-Fi" source-dir
                                                  "/rtl/objpas/sysutils")
                                   (string-append source-dir "/compiler/pp.pas")
                                   stage1-dir)))
                     (call-with-output-file
                         (string-append stage1-dir "/fpc.cfg")
                       (lambda (port)
                         (format port "\
; generated during the Guix bootstrap of FPC 2.6.0
-d~a
-dEXTERN_MSG
~a\
-Sg
-Fi~a/rtl/inc
-Fi~a/rtl/~a
-Fi~a/rtl/linux
-Fi~a/rtl/linux/~a
-Fi~a/rtl/unix
-Fi~a/rtl/objpas
-Fi~a/rtl/objpas/sysutils
-Fu~a/rtl/inc
-Fu~a/rtl/linux
-Fu~a/rtl/~a
-Fu~a/rtl/linux/~a
-Fu~a/rtl/unix
-Fu~a/rtl/objpas"
                                 (string-upcase #$(fpc-stage1-cpu-name))
                                 #$(if (target-arm32?)
                                       "-CaEABI\n"
                                       "")
                                 source-dir
                                 source-dir #$(fpc-stage1-cpu-name)
                                 source-dir
                                 source-dir #$(fpc-stage1-cpu-name)
                                 source-dir
                                 source-dir
                                 source-dir
                                 source-dir
                                 source-dir
                                 source-dir #$(fpc-stage1-cpu-name)
                                 source-dir #$(fpc-stage1-cpu-name)
                                 source-dir
                                 source-dir)))
                     (copy-file msg-file (string-append stage1-dir "/errore.msg"))
                     (with-directory-excursion stage1-dir
                       (invoke "make"
                               (string-append "CXX=" cxx)
                               (string-append "CXXFLAGS=" cxxflags)
                               (string-append "LDFLAGS=-pie " san
                                              " -L" runtime-libdir)
                               "LDLIBS=-ltp2cc_rt -lm -latomic" ; atomic for ASAN
                               "-j" (number->string (parallel-job-count))))
                     (setenv "PPC_CONFIG_PATH" stage1-dir)
                     (setenv "FPCDIR" source-dir)
                     ;; FPC 2.6.0 only uses internal sysinit units for
                     ;; i386-linux/i386-win32 (compiler/systems.pas:
                     ;; systems_internal_sysinit).  Its Linux RTL makefile
                     ;; likewise defines SYSINIT_UNITS only for ARCH=i386;
                     ;; x86_64 is commented out, and arm/powerpc do not get
                     ;; these units.  On x86_64 Guix hosts this stage1 is still
                     ;; an i386 compiler, so it follows the i386 path.
                     ;;
                     ;; Build the sysinit unit as an RTL unit, like upstream
                     ;; does, then let normal program compilation load that PPU
                     ;; when pmodules.pas injects it late.  Do not use -Fa for
                     ;; this: -Fa is an autoload-unit option and would add
                     ;; si_prc early, before the compiler adds it again for
                     ;; system_i386_linux.
                     (when #$(target-x86?)
                       (let ((sysinit-unit "si_prc"))
                         (let ((sysinit-dir
                                (string-append source-dir
                                               "/stage1-sysinit-units")))
                           (mkdir-p sysinit-dir)
                           (invoke (string-append stage1-dir "/pp")
                                   "-B" "-a" "-s"
                                   (string-append "-FE" sysinit-dir)
                                   (string-append "-FU" sysinit-dir)
                                   (string-append source-dir "/rtl/linux/"
                                                  sysinit-unit ".pp"))
                           (with-directory-excursion sysinit-dir
                             (invoke "sh" "ppas.sh")))))
                     ;; fpc-2.6.0's compiler_cycle invokes $DATA2INC to
                     ;; regenerate codepage tables, etc.  Build it now,
                     ;; using stage1 against its own cfg.  At this point we
                     ;; only have RTL source paths, not installed startup
                     ;; objects.  Build it in a scratch directory: non-sysinit
                     ;; targets link with the local prt0.o, while i386 also
                     ;; gets the prebuilt si_prc unit on -Fu so the compiler's
                     ;; late internal-sysinit injection can load the PPU.
                     (let* ((data2inc-out
                             (string-append source-dir "/utils/data2inc")))
                       (mkdir-p "stage1-data2inc")
                       (with-directory-excursion "stage1-data2inc"
                         (apply invoke "as"
                                (append (if #$(string=? (fpc-stage1-cpu-name)
                                                        "i386")
                                            '("--32")
                                            '())
                                        (list "-o" "prt0.o"
                                              (string-append "../rtl/linux/"
                                                             #$(fpc-stage1-cpu-name)
                                                             "/prt0.as"))))
                         (apply invoke (string-append stage1-dir "/pp")
                                (append
                                 (list "-a" "-s" "-FE." "-FU.")
                                 (if #$(target-x86?)
                                     (list (string-append
                                            "-Fu" source-dir
                                            "/stage1-sysinit-units"))
                                     '())
                                 (list "../utils/data2inc.pp")))
                         ;; This generates "data2inc".
                         (invoke "sh" "ppas.sh")
                         (copy-file "data2inc" data2inc-out))
                       (setenv "DATA2INC" data2inc-out))
                     ;; compiler_cycle adds -n to its recursive FPC command
                     ;; lines, so stage1 ignores fpc.cfg there.  Keep FPC's
                     ;; supported arm-linux target layout, but force ARMEL/EABI
                     ;; so the generated RTL uses EABI syscalls and not FPA.
                     (let ((arm32? #$(target-arm32?)))
                       (apply invoke "make"
                              (append
                               (list (string-append "FPC=" stage1-dir "/pp"))
                               (if arm32?
                                   (list "OPT=-CaEABI -dFPC_ARMEL -dCPUARMEL"
                                         "LOCALOPT=-CaEABI -dFPC_ARMEL -dCPUARMEL"
                                         "RTLOPT=-CaEABI -dFPC_ARMEL -dCPUARMEL")
                                   '())
                               (list "compiler_cycle"
                                     "NOWPOCYCLE=1")
                               make-flags))))))
               (replace 'build
                 (lambda* (#:key make-flags #:allow-other-keys)
                   (match (find-files
                           "compiler"
                           "^ppc(386|x64|a64|arm|ppc|ppc64|8086|m68k|sparc|sparc64|mips|mipsel|avr|jvm)$")
                     ((fpc)
                      (let* ((fpc-arg (string-append "FPC=" (getcwd)
                                                     "/" fpc))
                             ;; utils/fpcm invokes the compiler with `-n`, so
                             ;; it ignores fpc.cfg.  Keep these utility builds
                             ;; in the same ARMEL mode as the RTL.
                             (flags (append
                                     (if #$(target-arm32?)
                                         '("OPT=-CaEABI -dFPC_ARMEL -dCPUARMEL"
                                           "LOCALOPT=-CaEABI -dFPC_ARMEL -dCPUARMEL"
                                           "RTLOPT=-CaEABI -dFPC_ARMEL -dCPUARMEL")
                                         '())
                                     make-flags)))
                        (apply invoke "make" "-C" "compiler/utils" "all"
                               fpc-arg flags)
                        (apply invoke "make" "-C" "utils/fpcm" "all"
                               "RELEASE=1" fpc-arg flags))))))
               (replace 'install
                 (lambda* (#:key outputs make-flags #:allow-other-keys)
                   (let ((out (assoc-ref outputs "out")))
                     (match (find-files
                             "compiler"
                             "^ppc(386|x64|a64|arm|ppc|ppc64|8086|m68k|sparc|sparc64|mips|mipsel|avr|jvm)$")
                       ((fpc)
                        (let* ((fpc-abs (string-append (getcwd)
                                                       "/" fpc))
                               (name (basename fpc))
                               (extra
                                (list (string-append "FPC=" fpc-abs)
                                      (string-append "INSTALL_PREFIX="
                                                     out)))
                               ;; `make install` can recurse through the same
                               ;; utility makefiles, so keep the forced ARMEL
                               ;; mode here too.
                               (flags (append
                                       extra
                                       (if #$(target-arm32?)
                                           '("OPT=-CaEABI -dFPC_ARMEL -dCPUARMEL"
                                             "LOCALOPT=-CaEABI -dFPC_ARMEL -dCPUARMEL"
                                             "RTLOPT=-CaEABI -dFPC_ARMEL -dCPUARMEL")
                                           '())
                                       make-flags)))
                          (apply invoke "make" "installbase"
                                 flags)
                          (apply invoke "make" "-C" "compiler/utils"
                                 "install"
                                 flags)
                          (apply invoke "make" "-C" "utils/fpcm" "install"
                                 "RELEASE=1" flags)
                          (match (find-files (string-append out "/lib/fpc")
                                             "^[0-9]" #:directories? #t)
                            ((verdir)
                             (symlink (string-append verdir "/" name)
                                      (string-append out "/bin/" name))
                             (let ((cfg-dir (string-append out "/lib/fpc/etc")))
                               (mkdir-p cfg-dir)
                               (invoke (string-append verdir "/samplecfg")
                                       verdir
                                       cfg-dir))
                             (let ((cfg (string-append out "/lib/fpc/etc/fpc.cfg")))
                               ;; The sample fpc.cfg does not exist here:
                               ;; samplecfg needs fpcmkcfg to generate it,
                               ;; and fpcmkcfg depends on FCL packages that
                               ;; this bootstrap compiler deliberately does
                               ;; not build.  The block is still here in case
                               ;; we need to reinstate it later.
                               (when (and #$(target-arm32?)
                                          (file-exists? cfg))
                                 (let ((tmp (string-append (getcwd)
                                                           "/fpc.cfg.samplecfg")))
                                   (copy-file cfg tmp)
                                   (call-with-output-file cfg
                                     (lambda (port)
                                       (display "# default ARM ABI for Guix armhf\n-CaEABI\n\n"
                                                port)
                                       (display (call-with-input-file tmp read-string)
                                                port)))))))))))))))))
    (native-inputs
     `(("tp2cc" ,tp2cc)
       ,@(cond ((target-x86-64?)
                `(("cross-gcc-toolchain"
                   ,(cross-gcc-toolchain "i686-linux-gnu"))))
               (else
                '()))))
    (supported-systems '("armhf-linux"
                         "i686-linux" "x86_64-linux"
                         "powerpc-linux"))
    (synopsis "Free Pascal bootstrap entry point")
    (description "This package provides the FreePascal compiler that
bootstraps from tp2cc and serves as the entry point of the FPC bootstrap
chain.  Everything downstream (fpc-3.0.0, fpc-3.2.2) bootstraps from
this.")
    (home-page "https://www.freepascal.org/")
    (license license:gpl2+)))

;; fpc-3.0.0's VER gate accepts VER2_4 or later--fpc-2.6.0 is enough.
(define-public fpc-3.0.0
  (package
    (inherit fpc-2.6.0)
    (name "fpc")
    (version "3.0.0")
    (source (origin
              (method url-fetch)
              (uri (string-append
                    "mirror://sourceforge/freepascal/Source/"
                    version "/fpc-" version ".source.tar.gz"))
              (sha256
               (base32
                "1pg29gjc6gi820pc8idjb24nmy9mqi12kg73rwdh3f7srri4hda6"))
              (patches
               (search-patches
                "fpc-3.0.0-ncgcal-constructor-self-temp.patch"))))
    (native-inputs
     (list fpc-2.6.0))
    (arguments
     (substitute-keyword-arguments arguments
       ((#:make-flags _)
        #~(list (string-append "CPU_TARGET=" #$(fpc-cpu-name))
                "OS_TARGET=linux"
                "BINUTILSPREFIX="))
       ((#:phases phases)
        #~(modify-phases #$phases
            (replace 'bootstrap-compiler
              (lambda* (#:key inputs make-flags #:allow-other-keys)
                (let* ((fpc-in (assoc-ref inputs "fpc"))
                       (ppc (match (find-files
                                    (string-append fpc-in "/bin")
                                    "^ppc")
                              ((bin)
                               bin)))
                       (bootstrap-rtl
                        (match (find-files
                                (string-append fpc-in "/lib/fpc")
                                "^strings\\.ppu$")
                          ((strings)
                           (dirname strings)))))
                  (apply invoke ppc
                         (append
                          (if #$(target-arm32?)
                              '("-CfSOFT" "-dFPUSOFT")
                              '())
                          (list (string-append "-Fu" bootstrap-rtl)
                                "-FEutils/"
                                "utils/data2inc.pp")))
                  (setenv "DATA2INC"
                          (string-append (getcwd)
                                         "/utils/data2inc"))
                  ;; This is now the 32-bit-sibling -> native transition
                  ;; stage on x86_64: fpc-2.6.0 provides ppc386, and this
                  ;; compiler_cycle must produce ppcx64.  The generated
                  ;; compiler/Makefile clears FPC in that cross-CPU branch,
                  ;; which makes recursive make search for a non-existent
                  ;; bootstrap compiler instead of using our explicit ppc386.
                  (substitute* "compiler/Makefile"
                    (("^cycle: override FPC=\n")
                     "")
                    (("^override FPC=\n")
                     ""))
                  ;; fpc-3.0.0 still has the old x86_64 linker-script bug:
                  ;; after setting the executable base to 0x0400000, it emits
                  ;; another `. = 0 + SIZEOF_HEADERS;' line and clobbers the
                  ;; base below Linux's mmap_min_addr.
                  (substitute* "compiler/systems/t_linux.pas"
                    (("^      add\\('  \\. = 0 \\+  SIZEOF_HEADERS;'\\);\n")
                     ""))
                  ;; fpc-3.0.0 compiler/Makefile.fpc runs an extra WPO cycle
                  ;; unless NOWPOCYCLE is set.  That tags the freshly built RTL
                  ;; PPUs with compiler/pp2.wpo, but this intermediate package
                  ;; later compiles fpcmake directly without that feedback file.
                  ;; Skip WPO here; we need a consistent bootstrap compiler, not
                  ;; an optimized one.
                  (apply invoke "make"
                         (append
                          (list (string-append "FPC=" ppc))
                          (if #$(target-arm32?)
                              '("OPT=-CfSOFT -dFPUSOFT"
                                "LOCALOPT=-CfSOFT -dFPUSOFT"
                                "RTLOPT=-CfSOFT -dFPUSOFT")
                              '())
                          (list "compiler_cycle"
                                "NOWPOCYCLE=1")
                          make-flags)))))
            ;; fpc-3.x's utils/fpcm make target builds fpmake via the
            ;; fpmkunit package, which drags in a build-order graph we do
            ;; not need for this intermediate compiler.  Build only the
            ;; fpcmake program directly below: fpc-3.2.2 needs it, but
            ;; compiler_cycle already produced ppc<target> and RTL, and
            ;; compiler/utils is enough to emit the fpc driver.
            (replace 'build
              (lambda _
                (let ((fpc (string-append (getcwd)
                                          "/compiler/"
                                          #$(fpc-native-ppc))))
                  (invoke "make" "-C" "compiler/utils" "all"
                          (string-append "FPC=" fpc))
                  ;; fpc-3's utils/fpcm builds via fpmake, which
                  ;; pulls in the fpmkunit package and its own
                  ;; build-order graph.  For the intermediate
                  ;; stage we only need fpcmake.pp -- it uses just
                  ;; getopts and sysutils (both in RTL) and its local
                  ;; fpcm* units -- so compile it directly and
                  ;; drop fpmake out of the picture.
                  (with-directory-excursion "utils/fpcm"
                    (apply invoke fpc
                           (append
                            (list "-Ur" "-Xs" "-O2" "-n"
                                  (string-append "-Fu../../rtl/units/"
                                                 #$(fpc-target-triple))
                                  "-FE."
                                  (string-append "-d" #$(fpc-cpu-name))
                                  "-dRELEASE")
                            ;; This direct compile uses -n, so it cannot
                            ;; inherit the ARM soft-float mode from fpc.cfg.
                            ;; Keep it ABI-compatible with the RTL that
                            ;; bootstrap-compiler just built.
                            (if #$(target-arm32?)
                                '("-CfSOFT" "-dFPUSOFT")
                                '())
                            (list "fpcmake.pp")))
                    ;; Top-level Makefile.fpc normally points FPCMAKE at
                    ;; utils/fpcm/fpcmake when cross-compiling, otherwise at
                    ;; utils/fpcm/bin/$(SOURCESUFFIX)/fpcmake.  Keep the
                    ;; latter path populated too, so recursive make targets
                    ;; that use the native-source suffix can find the directly
                    ;; built fpcmake.
                    (mkdir-p (string-append "bin/" #$(fpc-target-triple)))
                    (copy-file "fpcmake"
                               (string-append "bin/" #$(fpc-target-triple)
                                              "/fpcmake")))
                  ;; installbase -> buildbase -> $(BUILDSTAMP) would
                  ;; otherwise trigger another compiler_cycle run
                  ;; that rm's the compiler before trying to use it.
                  ;; The bootstrap-compiler phase already produced
                  ;; every artefact installbase needs; satisfy the
                  ;; stamp dependency manually.
                  (invoke "touch"
                          (string-append "base.build-stamp."
                                         #$(fpc-target-triple))
                          (string-append "build-stamp."
                                         #$(fpc-target-triple))))))
            (replace 'install
              (lambda* (#:key outputs #:allow-other-keys)
                (let ((out (assoc-ref outputs "out"))
                      (fpc (string-append (getcwd)
                                          "/compiler/"
                                          #$(fpc-native-ppc))))
                  ;; SNAPSHOT=1 flips INSTALLTARGET from `distinstall`
                  ;; to `install` (Makefile.fpc:120-130); the
                  ;; simpler `install` target still invokes fpcmake
                  ;; to regenerate Makefiles.  Point FPCMAKE at our
                  ;; directly-built fpcmake from the build phase.
                  (invoke "make" "installbase" "SNAPSHOT=1"
                          (string-append "FPC=" fpc)
                          (string-append "FPCMAKE="
                                         (getcwd)
                                         "/utils/fpcm/fpcmake")
                          (string-append "INSTALL_PREFIX=" out))
                  (invoke "make" "-C" "compiler/utils" "install"
                          (string-append "FPC=" fpc)
                          (string-append "INSTALL_PREFIX=" out))
                  ;; Also install our directly-built fpcmake.
                  ;; fpc-3.2.2's build phase invokes $out/bin/fpcmake
                  ;; before `make build`.
                  (install-file "utils/fpcm/fpcmake"
                                (string-append out "/bin"))
                  (match (find-files (string-append out "/lib/fpc")
                                     "^[0-9]" #:directories? #t)
                    ((verdir)
                     (symlink (string-append verdir "/"
                                             #$(fpc-native-ppc))
                              (string-append out "/bin/"
                                             #$(fpc-native-ppc)))
                     (let ((cfg-dir (string-append out "/lib/fpc/etc")))
                       (mkdir-p cfg-dir)
                       (invoke (string-append verdir "/samplecfg")
                               verdir
                               cfg-dir)))))))))))
    (synopsis "Free Pascal bootstrap stepping-stone toward fpc 3.2")))

;;; FIXME: Bootstrap properly; these are prebuilt binaries.
(define fpc-bootstrap-aarch64
  (origin
    (method url-fetch)
    (uri (string-append "mirror://sourceforge/freepascal/Linux/"
                        %fpc-version "/fpc-" %fpc-version ".aarch64-linux.tar"))
    (sha256
     (base32
      "0lalar6qk04acb2j8p6654hlz0yj6zdab046zi82zf5mnvwp155k"))))

(define fpc-bootstrap-powerpc64le
  (origin
    (method url-fetch)
    (uri (string-append "mirror://sourceforge/freepascal/Linux/"
                        %fpc-version "/fpc-" %fpc-version ".powerpc64le-linux.tar"))
    (sha256
     (base32
      "12p3lmi1vn7agpw4pipp6ra8r85319sjcvbzh7z6kangmry7vic3"))))

(define fpc-bootstrap-aarch64-pkg
  (package
    (name "fpc-binary-aarch64")
    (version %fpc-version)
    (source fpc-bootstrap-aarch64)
    (build-system trivial-build-system)
    (supported-systems '("aarch64-linux"))
    (native-inputs (list tar gzip))
    (arguments
     (list
      #:modules '((guix build utils))
      #:builder
      #~(begin
          (use-modules (guix build utils))
          (let ((out #$output)
                (src #$(package-source this-package)))
            (setenv "PATH"
                    (string-append
                     #$(this-package-native-input "tar") "/bin:"
                     #$(this-package-native-input "gzip") "/bin"))
            (mkdir-p out)
            (with-directory-excursion out
              ;; Outer tar contains a single `fpc-<ver>.aarch64-linux/'
              ;; directory with three nested archives.
              (invoke "tar" "xf" src)
              (with-directory-excursion
                  (string-append "fpc-" #$version ".aarch64-linux")
                ;; base.tar.gz and utils-fpcm.tar.gz are *members* of
                ;; binary.tar; this call extracts them as files.
                (invoke "tar" "xf" "binary.aarch64-linux.tar"
                        "base.aarch64-linux.tar.gz"
                        "utils-fpcm.aarch64-linux.tar.gz")
                ;; Now unpack them into $out itself (parent of cwd).
                (invoke "tar" "xf" "base.aarch64-linux.tar.gz" "-C" "..")
                (invoke "tar" "xf" "utils-fpcm.aarch64-linux.tar.gz"
                        "-C" ".."))
              (delete-file-recursively
               (string-append "fpc-" #$version ".aarch64-linux")))
            ;; The fpc driver locates ppc<cpu> via PATH; symlink it so
            ;; the layout matches a source-built FPC install.
            (symlink (string-append out "/lib/fpc/" #$version "/ppca64")
                     (string-append out "/bin/ppca64"))))))
    (home-page "https://www.freepascal.org")
    (synopsis "FPC 3.2.2 prebuilt binary distribution (aarch64)")
    (description "Upstream-built FPC 3.2.2 binary for aarch64.  Used
as the native-input seed for fpc-3.2.2 on aarch64, where the
FPC bootstrap chain starts at fpc-2.6.0 and cannot run.")
    (license license:gpl2+)))

(define fpc-bootstrap-powerpc64le-pkg
  (package
    (name "fpc-binary-powerpc64le")
    (version %fpc-version)
    (source fpc-bootstrap-powerpc64le)
    (build-system trivial-build-system)
    (supported-systems '("powerpc64le-linux"))
    (native-inputs (list tar gzip))
    (arguments
     (list
      #:modules '((guix build utils))
      #:builder
      #~(begin
          (use-modules (guix build utils))
          (let ((out #$output)
                (src #$(package-source this-package)))
            (setenv "PATH"
                    (string-append
                     #$(this-package-native-input "tar") "/bin:"
                     #$(this-package-native-input "gzip") "/bin"))
            (mkdir-p out)
            (with-directory-excursion out
              ;; Outer tar contains a single `fpc-<ver>.powerpc64-linux/'
              ;; directory with three nested archives.
              (invoke "tar" "xf" src)
              (with-directory-excursion
                  (string-append "fpc-" #$version ".powerpc64-linux")
                ;; base.tar.gz and utils-fpcm.tar.gz are *members* of
                ;; binary.tar; this call extracts them as files.
                (invoke "tar" "xf" "binary.powerpc64-linux.tar"
                        "base.powerpc64-linux.tar.gz"
                        "utils-fpcm.powerpc64-linux.tar.gz")
                ;; Now unpack them into $out itself (parent of cwd).
                (invoke "tar" "xf" "base.powerpc64-linux.tar.gz" "-C" "..")
                (invoke "tar" "xf" "utils-fpcm.powerpc64-linux.tar.gz"
                        "-C" ".."))
              (delete-file-recursively
               (string-append "fpc-" #$version ".powerpc64-linux")))
            ;; The fpc driver locates ppc<cpu> via PATH; symlink it so
            ;; the layout matches a source-built FPC install.
            (symlink (string-append out "/lib/fpc/" #$version "/ppcppc64")
                     (string-append out "/bin/ppcppc64"))))))
    (home-page "https://www.freepascal.org")
    (synopsis "FPC 3.2.2 prebuilt binary distribution (powerpc64le)")
    (description "Upstream-built FPC 3.2.2 binary for powerpc64le.  Used
as the native-input seed for fpc-3.2.2 on powerpc64le, where the
FPC bootstrap chain starts at fpc-2.6.0 and cannot run.")
    (license license:gpl2+)))

;; fpc-3.2.2's VER gate accepts VER3_0+, so fpc-3.0.0 is enough on the
;; arches the FPC bootstrap chain reaches; on aarch64 and powerpc64le
;; we fall back to the prebuilt-binary wrappers above.  This is the end
;; of the bootstrap chain and a full-feature package, so the build/install
;; phases need doc/man handling, glibc-path patching, full `make build',
;; and an ld-wrapper -- the minimal compiler-only phases inherited from
;; fpc-3.0.0 are not enough.
(define-public fpc-3.2.2
  (package
    (name "fpc")
    (version "3.2.2")
    (source (origin
              (method url-fetch)
              (uri (string-append "mirror://sourceforge/freepascal/Source/"
                                  version "/fpcbuild-" version ".tar.gz"))
              (file-name (string-append name "-" version ".tar.gz"))
              (sha256
               (base32
                "07qna2pvlpa7j0i2wdixjxpizdvffv51nbr1waczk0xv8cq9kvw5"))
              (patches (search-patches "fpc-reproducibility.patch"
                                       "fpc-glibc-2.34-compat.patch"
                                       "fpc-3.2.2-i386-soft-fpux80-bestrealrec.patch"
                                       "fpc-3.2.2-arm-soft-fpux80-system.patch"
                                       "fpc-3.2.2-unix-exepath-fpcdir.patch"
                                       "fpc-3.2.2-fpc-prefer-cross-native-os.patch"))
              (modules '((guix build utils)))
              (snippet
               '(begin
                  (rename-file "install/doc" "install-doc")
                  (rename-file "install/man" "install-man")
                  ;; Contains executables--some of them created by
                  ;; closed-source compilers.
                  (delete-file-recursively "install")
                  (mkdir-p "install")
                  (rename-file "install-doc" "install/doc")
                  (rename-file "install-man" "install/man")
                  (delete-file "fpcsrc/tests/utils/dosbox/exitcode.exe")))))
    (build-system gnu-build-system)
;; i686/x86_64/powerpc/armhf are reached by the FPC bootstrap chain
;; starting at fpc-2.6.0 (tp2cc translates the 2.6.0 compiler from
;; portable C++); aarch64 and powerpc64le bootstrap from the
;; prebuilt-binary wrappers defined above.
    (supported-systems '("i686-linux" "x86_64-linux"
                         "powerpc-linux" "powerpc64le-linux"
                         "armhf-linux"
                         "aarch64-linux"))
    ;; The native compiler goes in "out".  Each per-CPU cross layout
    ;; lives in its own ~280-300 MB output so users install only what
    ;; they need.
    ;; Install a per-CPU output into a profile to cross-compile: the
    ;; profile's symlink farm puts its /bin/ppcross<cpu> on PATH so
    ;; the native `fpc' driver can findexe it; the exec'd cross
    ;; compiler then finds its own RTL via the ExePath-FPCDIR patch
    ;; (see fpc-3.2.2-unix-exepath-fpcdir.patch).  All six per-CPU
    ;; outputs are always declared; the host CPU's output gets a
    ;; redundant native-to-native cross layout, which is harmless.
    (outputs '("out" "i386" "x86_64" "aarch64" "arm" "powerpc" "powerpc64"))
    (inputs
     (list expat glibc ncurses zlib))
    (native-inputs
     ;; "fpc" uses the FPC bootstrap chain on every arch reachable
     ;; from fpc-2.6.0 through fpc-3.0.0 (i686, x86_64, powerpc,
     ;; armhf).  On aarch64 and powerpc64le we fall back to the
     ;; upstream prebuilt-binary tarballs wrapped above.
     ;;
     ;; Plus one cross-binutils input per per-CPU output so we can assemble
     ;; and link RTL for every target Guix builds here.  FPC's own codegen is
     ;; multi-target; we only need the target's `as' and `ld'.  The host CPU's
     ;; entry can be redundant, but keeping the table uniform simplifies the
     ;; cross-install loop.  `#:implicit-cross-inputs? #f' (below) stops
     ;; gnu-build-system from dragging cross-gcc/cross-libc in -- FPC doesn't
     ;; use them.
     `(("fpc" ,(match (or (%current-target-system)
                          (%current-system))
                 ("aarch64-linux" fpc-bootstrap-aarch64-pkg)
                 ("powerpc64le-linux" fpc-bootstrap-powerpc64le-pkg)
                 (_ fpc-3.0.0)))
       ("binutils-i686"    ,(cross-binutils "i686-linux-gnu"))
       ("binutils-x86_64"  ,(cross-binutils "x86_64-linux-gnu"))
       ("binutils-aarch64" ,(cross-binutils "aarch64-linux-gnu"))
       ("binutils-arm"     ,(cross-binutils "arm-linux-gnueabihf"))
       ("binutils-ppc"     ,(cross-binutils "powerpc-linux-gnu"))
       ("binutils-ppc64le" ,(cross-binutils "powerpc64le-linux-gnu"))))
    (arguments
     `(#:tests? #f ; no tests available
       #:implicit-cross-inputs? #f
       ;; The per-CPU outputs include .o/.ppu files for CPUs other than the
       ;; build host.  The host's `strip' warns "Unable to recognise the
       ;; format of the input file" for each foreign object.  They are
       ;; FPC-compiler artefacts, not ELF from the host toolchain, so skip
       ;; stripping altogether.
       #:strip-binaries? #f
       #:modules ((ice-9 match)
                  (ice-9 textual-ports)
                  (srfi srfi-1)
                  (guix build gnu-build-system)
                  (guix build utils))
       #:phases
       (let ((arch ,(fpc-cpu-name))
             ;; (fpc-CPU-name OS-name binutils-prefix input-label output-name ppc-suffix)
             ;; ppc-suffix matches what FPC uses internally to name the
             ;; compiler binary (ppcross<suffix>), see compiler/utils/fpc.pp.
             (cross-targets ',%fpc-linux-cross-targets))
         (modify-phases %standard-phases
           (add-after 'patch-source-shebangs 'patch-inline-shebangs
             (lambda _
               (substitute* "fpcsrc/compiler/cscript.pas"
                 (("#!/bin/sh") (string-append "#!" (which "sh"))))))
           (add-before 'build 'patch-release-date
             (lambda _                  ; reproducibility
               (substitute* (list "fpcdocs/prog.tex"
                                  "fpcsrc/packages/amunits/examples/sortdemo.pas"
                                  "fpcsrc/packages/libogcfpc/src/ogc/libversion.inc"
                                  "fpcsrc/utils/fpcres/fpcjres.pas"
                                  "fpcsrc/utils/fpcres/fpcres.pas"
                                  "fpcsrc/utils/fpcm/fpcmmain.pp"
                                  "fpcsrc/utils/fpcreslipo/fpcreslipo.pp"
                                  "fpcsrc/compiler/version.pas")
                 (("\\{\\$I(NCLUDE)? %DATE%\\}")
                  (format #f "'~a'" ,%fpc-release-date)))))
           (replace 'configure
             (lambda* (#:key inputs outputs #:allow-other-keys)
               (substitute* "fpcsrc/compiler/systems/t_linux.pas"
                 ;; Point to the current glibc dynamic linker.
                 (("/lib/ld-linux.so.2")
                  (search-input-file inputs ,(glibc-dynamic-linker)))
                 (("/lib64/ld-linux-x86-64.so.2")
                  (search-input-file inputs ,(glibc-dynamic-linker)))
                 (("/lib/ld.so.1")
                  (search-input-file inputs ,(glibc-dynamic-linker)))
                 (("/lib64/ld64.so.[12]")
                  (search-input-file inputs ,(glibc-dynamic-linker)))
                 (("/lib/ld-linux(-armhf)?.so.3")
                  (search-input-file inputs ,(glibc-dynamic-linker)))
                 (("/lib/ld-linux-aarch64.so.1")
                  (search-input-file inputs ,(glibc-dynamic-linker)))
                 ;; Add glibc to ld's search path.
                 (("if \\(isdll\\) then")
                  (string-append
                   "Add('SEARCH_DIR(\""
                   (assoc-ref inputs "libc") "/lib"
                   "\")');\n"
                   "if (isdll) then")))
               (substitute* "fpcsrc/compiler/options.pas"
                 (("exepath\\+'../etc/'")
                  (string-append "'" (assoc-ref outputs "out") "/etc'")))
               (substitute* '("fpcsrc/Makefile.fpc" "fpcsrc/Makefile")
                 ;; Keep the options needed to bootstrap fpcmake separate
                 ;; from BUILDOPTS.  fpcmake regenerates fpcsrc/Makefile
                 ;; from Makefile.fpc during the build, and crossinstall
                 ;; also uses BUILDOPTS for the final target RTL/packages,
                 ;; where ARM-only flags such as -CfSOFT are invalid for
                 ;; targets like i386.
                 (("BUILDOPTS=FPC=\\$\\(PPNEW\\) FPCFPMAKE=\\$\\(FPCFPMAKENEW\\) RELEASE=1 'OPT=\\$\\(OPTNEW\\)'")
                  (string-append
                   "BUILDOPTS=FPC=$(PPNEW) FPCFPMAKE=$(FPCFPMAKENEW) RELEASE=1 'OPT=$(OPTNEW)'\n"
                   "FPCMBOOTSTRAPOPT=$(OPTNEW)\n"
                   "FPCMBOOTSTRAPOPTS=FPC=$(PPNEW) FPCFPMAKE=$(FPCFPMAKENEW) RELEASE=1 'OPT=$(FPCMBOOTSTRAPOPT)'"))
                 (("\\$\\(MAKE\\) -C utils/fpcm bootstrap \\$\\(BUILDOPTS\\)")
                  "$(MAKE) -C utils/fpcm bootstrap $(FPCMBOOTSTRAPOPTS)"))))
           (replace 'build
             (lambda* (#:key inputs make-flags #:allow-other-keys)
              (let* ((fpc-bin (string-append (assoc-ref inputs "fpc")
                                             "/bin"))
                     (fpc (string-append fpc-bin "/fpc"))
                     (fpcmake (string-append fpc-bin "/fpcmake"))
                     (glibc-lib (string-append (assoc-ref inputs "glibc")
                                               "/lib"))
                     ;; Extract OS_TARGET from make-flags so fpcmake can
                     ;; regenerate Makefiles for a requested native build
                     ;; triple.  The base package defaults to linux; the
                     ;; fpc-os-variant packages keep "out" Linux-hosted and
                     ;; vary the cross-install target rows plus fpc.cfg's
                     ;; default -T<os>.
                      (os (or (any (lambda (flag)
                                     (and (string-prefix? "OS_TARGET="
                                                          flag)
                                          (substring flag 10)))
                                   make-flags)
                              "linux"))
                      ;; fpc-3.0.0, the bootstrap compiler on armhf, can only
                      ;; load its soft-float RTL, so cycle level 1 must compile
                      ;; through -CfSOFT/-dFPUSOFT.  The compiler we are
                      ;; building is fpc-3.2.2, though, and it must be compiled
                      ;; with FPC_ARMHF so its Linux/ARM target is EABIHF and
                      ;; defaults to VFP instead of the obsolete FPA opcodes.
                     (flags (append
                             (if ,(target-arm32?)
                                 (list "OPT=-dFPC_ARMHF"
                                       "LOCALOPTLEVEL1=-CfSOFT -dFPUSOFT"
                                       "RTLOPTLEVEL1=-CfSOFT -dFPUSOFT"
                                       (string-append "FPCMAKEOPT=-Fl"
                                                      glibc-lib)
                                       (string-append "COMPILER_LIBRARYDIR="
                                                      glibc-lib))
                                 '())
                             make-flags)))
                 (setenv "PATH" (string-append fpc-bin ":" (getenv "PATH")))
                 (setenv "FPC" fpc)
                 (invoke fpcmake (string-append "-T" arch "-" os))
                 ;; The release makefiles compile RTL with -n, so ARM
                 ;; cannot inherit the soft-float mode from fpc.cfg.
                 (apply invoke "make" "build" "NOGDB=1" flags))))
           (replace 'install
             (lambda* (#:key inputs outputs make-flags #:allow-other-keys)
               (let* ((out (assoc-ref outputs "out"))
                      (glibc-lib (string-append (assoc-ref inputs "glibc")
                                                "/lib"))
                      (suffix ,(cond
                                 ((target-aarch64?) "a64")
                                 ((target-arm32?) "arm")
                                 ((target-x86-32?) "386")
                                 ((target-ppc32?) "ppc")
                                 ((target-ppc64le?) "ppc64")
                                 ((target-x86-64?) "x64")
                                 (else "")))
                      (ppc (string-append "ppc" suffix))
                      (flags (append
                              (if ,(target-arm32?)
                                  (list "OPT=-dFPC_ARMHF"
                                        "LOCALOPTLEVEL1=-CfSOFT -dFPUSOFT"
                                        "RTLOPTLEVEL1=-CfSOFT -dFPUSOFT"
                                        (string-append "FPCMAKEOPT=-Fl"
                                                       glibc-lib)
                                        (string-append "COMPILER_LIBRARYDIR="
                                                       glibc-lib))
                                  '())
                              make-flags)))
                 (apply invoke "make" "install" "NOGDB=1"
                        (string-append "INSTALL_PREFIX=" out)
                        flags)
                 ;; Remove files that fail RUNPATH validation.
                 ;; TODO: Fix it instead.
                 (let ((pas2js (string-append out "/lib/libpas2jslib.so")))
                   (when (file-exists? pas2js) (delete-file pas2js)))
                 ;; Symlink the ppc[arch] binary so `fpc' finds it.
                 (symlink (string-append out "/lib/fpc/" ,version "/" ppc)
                          (string-append out "/bin/" ppc))
                 ;; Install the example configuration file.
                 ;; fpc.cfg's -Fu entries reference <out>/lib/fpc/<ver>/
                 ;; (via $FPCVERSION), which is correct for the native
                 ;; target.  Cross targets are not named in fpc.cfg;
                 ;; they are reached because the native `fpc' driver
                 ;; findexe's ppcross<cpu> from PATH, where a profile's
                 ;; symlink farm makes each loaded per-CPU output's
                 ;; /bin/ppcross<cpu> visible.  The exec'd cross
                 ;; compiler then locates its own RTL via
                 ;; fpc-3.2.2-unix-exepath-fpcdir.patch.
                 (mkdir-p (string-append out "/etc"))
                 (invoke
                   (string-append out "/lib/fpc/" ,version "/samplecfg")
                   (string-append out "/lib/fpc/" ,version)
                   (string-append out "/etc")))))
           ;; Build and install the RTL, ppcross<cpu>, and fpmkinst metadata
           ;; for each per-CPU output, including the intentionally redundant
           ;; native-to-native output.
           ;; FPC's install layout keeps target files under
           ;; lib/fpc/<ver>/{ppcross<cpu>, units/<cpu>-<os>/,
           ;; fpmkinst/<cpu>-<os>/}.  Each per-CPU output also
           ;; symlinks /bin/ppcross<cpu> -> /lib/fpc/<ver>/ppcross<cpu>
           ;; so a profile that loads the output places ppcross<cpu>
           ;; on PATH for the native `fpc' driver to findexe.  Inside
           ;; the exec'd cross compiler, /proc/self/exe resolves
           ;; through profile symlinks to this output's store path,
           ;; and the ExePath-FPCDIR patch points FpcDir at
           ;; <per-cpu-out>/lib/fpc/<ver>/, where the
           ;; units/<cpu>-<os>/rtl/ tree lives.
           (add-after 'install 'install-cross-targets
             (lambda* (#:key inputs outputs make-flags #:allow-other-keys)
               (let* ((out (assoc-ref outputs "out"))
                      (fpcmake (string-append out "/bin/fpcmake"))
                      ;; OS variants can replace the whole target-row
                      ;; list without touching the shared base package.
                      (cross-targets
                       (or (and=> (getenv "FPC_VARIANT_CROSS_TARGETS")
                                  (lambda (s)
                                    (call-with-input-string s read)))
                           cross-targets)))
                 (for-each
                  (match-lambda
                    ((cpu os prefix label output-name ppc-suffix)
                     (let* ((triple (string-append cpu "-" os))
                            (cross-out (assoc-ref outputs output-name))
                            (binutils-bin
                             (and label
                                  (string-append
                                   (assoc-ref inputs label)
                                   "/bin")))
                            (x86-target?
                             (member cpu '("i386" "x86_64")))
                            (x86-soft-x80?
                             (and x86-target?
                                  (not (member arch
                                               '("i386" "x86_64")))))
                            (x86-soft-x80-flag
                             (if x86-soft-x80?
                                 "-dFPC_SOFT_FPUX80"
                                 ""))
                            ;; On ARM hosts, the native bootstrap cycle and
                            ;; fpcmake bootstrap must stay soft-float.
                            (arm-soft-float-bootstrap-flags
                             (if ,(target-arm32?)
                                 (list
                                  "FPCMBOOTSTRAPOPT=-CfSOFT -dFPUSOFT"
                                  "LOCALOPTLEVEL1=-CfSOFT -dFPUSOFT"
                                  "RTLOPTLEVEL1=-CfSOFT -dFPUSOFT"
                                  (string-append
                                   "LOCALOPTLEVEL2=-CfSOFT -dFPUSOFT"
                                   (if x86-soft-x80?
                                       (string-append
                                        " " x86-soft-x80-flag
                                        " -dFPC_SOFT_FPUX80_IN_SYSTEM")
                                       ""))
                                  (string-append
                                   "RTLOPTLEVEL2=-CfSOFT -dFPUSOFT"
                                   (if x86-soft-x80?
                                       (string-append
                                        " " x86-soft-x80-flag)
                                       "")))
                                 '()))
                            ;; For x86 cross compilers on hosts without native
                            ;; 80-bit Extended, add soft-x80 to the compiler
                            ;; build only.  RTLOPT must not get it.
                            (x86-soft-x80-compiler-flags
                             (if (and (not ,(target-arm32?))
                                      x86-soft-x80?)
                                 (list (string-append "LOCALOPTLEVEL2="
                                                      x86-soft-x80-flag))
                                 '()))
                            (armhf-target-flags
                             (if (and (string=? cpu "arm")
                                      (string=? os "linux"))
                                 '("OPT=-dFPC_ARMHF"
                                   "CROSSOPT=-CaEABIHF -CfVFPV3_D16")
                                 '())))
                       ;; Skip CPUs not declared as outputs by this package
                       ;; variant.  fpc-os-variant derives its outputs from
                       ;; the variant's target rows, so an omitted row returns
                       ;; #f here instead of breaking with INSTALL_PREFIX=#f.
                       (when cross-out
                       (when binutils-bin
                         (setenv "PATH" (string-append binutils-bin ":"
                                                       (getenv "PATH"))))
                       ;; The Makefiles in the source tree were
                       ;; fpcmake-generated for the native target
                       ;; only.  Re-run fpcmake so the generated
                       ;; Makefile supports BOTH the native triple
                       ;; (which `make crossinstall' needs for its
                       ;; internal CROSSCYCLEBOOTSTRAP=1 native-RTL
                       ;; rebuild) AND the current cross target.
                       ;; fpcmake takes a single comma-separated list
                       ;; after -T; repeating -T just overwrites it.
                       (invoke fpcmake "-r"
                               (string-append "-T" ,(fpc-target-triple)
                                              "," triple))
                       ;; When CPU_SOURCE == CPU_TARGET, fpc's
                       ;; Makefile short-circuits the cross branch of
                       ;; compiler_cycle: the main build phase already
                       ;; produced compiler/ppc<suffix>, not
                       ;; compiler/ppcross<suffix>.  `make crossinstall'
                       ;; nevertheless insists on installing
                       ;; ppcross<suffix>.  Pre-copy it so the install
                       ;; step can find the file.  Doing it before
                       ;; crossinstall (rather than renaming the
                       ;; installed tree afterwards) lets the Makefile
                       ;; drive its own install layout uniformly.
                       (let ((ppc (string-append (getcwd)
                                                 "/fpcsrc/compiler/ppc"
                                                 ppc-suffix))
                             (ppcross (string-append
                                       (getcwd)
                                       "/fpcsrc/compiler/ppcross"
                                       ppc-suffix)))
                         (when (and (file-exists? ppc)
                                    (not (file-exists? ppcross)))
                           (copy-file ppc ppcross)))
                       ;; Bypass fpcbuild's top-level Makefile: its
                       ;; `crossinstall' target runs `installbase' at
                       ;; the top level, which for OS_TARGET in
                       ;; {win64, wince, msdos} unconditionally copies
                       ;; Windows-native helper .exe tools from
                       ;; `install/crossbin*/' -- directories that
                       ;; only exist in FPC's Windows release pipeline
                       ;; and are missing from the source tarball.
                       ;; fpcsrc/Makefile's `crossinstall' is just
                       ;; `make install CROSSINSTALL=1' and installs
                       ;; the Pascal artefacts uniformly for any OS.
                       (apply invoke "make" "-C" "fpcsrc" "crossinstall"
                              "NOGDB=1"
                              (string-append "CPU_TARGET=" cpu)
                              (string-append "OS_TARGET=" os)
                              (string-append "BINUTILSPREFIX=" prefix)
                              (string-append "INSTALL_PREFIX=" cross-out)
                              (append
                               arm-soft-float-bootstrap-flags
                               x86-soft-x80-compiler-flags
                               ;; The arm-linux cross output is Guix's
                               ;; armhf target.  The binutils prefix selects
                               ;; tools only; FPC itself must be built with
                               ;; ARMHF target info and must compile target
                               ;; RTL/packages with EABIHF plus a VFP FPU.
                               armhf-target-flags))
                       ;; libpas2jslib.so fails guix's RUNPATH check
                       ;; (same problem as in the main install phase).
                       ;; Drop it from the per-arch output too.
                       (let ((pas2js (string-append cross-out
                                                    "/lib/libpas2jslib.so")))
                         (when (file-exists? pas2js)
                           (delete-file pas2js)))
                       ;; Put the cross compiler on PATH.  fpc driver
                       ;; calls `findexe("ppcross<suffix>")' (see
                       ;; fpc.pp:254) and only finds it through PATH --
                       ;; without this symlink it falls through to
                       ;; ppc<suffix> and fails with "ppc<cpu> can't be
                       ;; executed".
                       (let ((bin (string-append cross-out "/bin"))
                             (ppcross (string-append "ppcross"
                                                     ppc-suffix)))
                         (mkdir-p bin)
                         (symlink (string-append cross-out "/lib/fpc/"
                                                 ,version "/" ppcross)
                                  (string-append bin "/" ppcross)))))))
                  cross-targets))))
           ;; Tell the compiler which binutils prefix to use per target,
           ;; so that a user who has also installed the corresponding
           ;; cross-binutils package (e.g. arm-linux-gnueabihf-binutils)
           ;; gets the right `as' and `ld' without extra flags.
           (add-after 'install-cross-targets 'configure-cross-binutils
             (lambda* (#:key outputs #:allow-other-keys)
               (let* ((out (assoc-ref outputs "out"))
                      (cfg (string-append out "/etc/fpc.cfg"))
                      (port (open-file cfg "a"))
                      (cross-targets
                       (or (and=> (getenv "FPC_VARIANT_CROSS_TARGETS")
                                  (lambda (s)
                                    (call-with-input-string s read)))
                           cross-targets)))
                 (format port "~%~%")
                 (format port "# --- Cross-binutils prefixes -----~%")
                 (format port "# Install the matching cross-binutils~%")
                 (format port "# package into the same profile, e.g.~%")
                 (format port "#   guix install arm-linux-gnueabihf-binutils~%")
                 (for-each
                  (match-lambda
                    ((cpu _ prefix label . _)
                     ;; Skip the host CPU: its native binutils
                     ;; (`ld', `as', ...) are already on the user's
                     ;; PATH via gcc-toolchain under their unprefixed
                     ;; names.  Emitting `-XP<host-prefix>-' would
                     ;; make fpc look for `<host-prefix>-ld' instead,
                     ;; which is only provided by a separately
                     ;; installed cross-binutils package.  Cross CPUs
                     ;; still get a prefix so `fpc -P<cpu>' routes to
                     ;; the matching cross-binutils when present.
                     (unless (or (string=? cpu arch)
                                 (not label))
                       (let ((macro (string-append "CPU"
                                                   (string-upcase cpu))))
                         (format port "#IFDEF ~a~%" macro)
                         (format port "-XP~a~%" prefix)
                         (format port "#ENDIF~%")))))
                  cross-targets)
                 (close-port port))))
           (add-after 'install-cross-targets 'wrap
             (lambda* (#:key inputs outputs #:allow-other-keys)
               (let* ((out (assoc-ref outputs "out"))
                      (fpc (string-append out "/bin/fpc"))
                      (ld (assoc-ref inputs "ld-wrapper"))
                      (glibc (assoc-ref inputs "glibc")))
                 (wrap-program fpc
                   `("PATH" ":" prefix (,(string-append ld "/bin")))
                   `("LIBRARY_PATH" ":" prefix
                     (,(string-append glibc "/lib")))))))))))
    (home-page "https://www.freepascal.org")
    (synopsis "Free Pascal Compiler")
    (description
     "This package provides Free Pascal, a professional Object Pascal
compiler.  It supports the Turbo Pascal 7.0, Delphi, and Mac Pascal
dialects.

The native compiler (for the build system's CPU) lives in the default
@code{out} output.  Cross targets ship in separate outputs -- install
e.g. @code{fpc:x86_64} alongside @code{fpc:out} to cross-compile Pascal
source to x86_64-linux with @code{fpc -Px86_64}.  The matching
cross-binutils must be installed separately --
@code{binutils-cross-i686-linux-gnu}, @code{binutils-cross-x86_64-linux-gnu},
@code{binutils-cross-aarch64-linux-gnu},
@code{binutils-cross-arm-linux-gnueabihf},
@code{binutils-cross-powerpc-linux-gnu}, or
@code{binutils-cross-powerpc64le-linux-gnu}; @file{fpc.cfg} already knows
the prefixes.")
    (license license:gpl2+)))

(define-public fpc fpc-3.2.2)

;; Build a variant of `fpc' that targets OS instead of linux.  Rebuilds
;; the RTL with OS_TARGET=OS and prepends `-T<os>' to etc/fpc.cfg so that
;; the fpc driver (itself a Linux binary) defaults to OS before any
;; $fpctarget-dependent search paths are expanded.
;;
;; The default CPU set is the base fpc output set (i386, x86_64, aarch64,
;; arm, powerpc, powerpc64), since those are the CPUs for which we build
;; cross RTL in the base package.  OS variants with smaller or different
;; support override this with explicit cross-target rows, chosen from
;; fpc-3.2.2's OS x CPU matrix in the fpcbuild source tree
;; (fpcbuild-3.2.2/fpcsrc/utils/fpcm/fpcmmain.pp:115-160).
(define (fpc-os-cpus _os)
  '("i386" "x86_64" "aarch64" "arm" "powerpc" "powerpc64"))

(define* (fpc-os-variant os #:key cpus cross-targets native-inputs-extra)
  ;; An fpc-os-variant's "out" contains a Linux-hosted fpc driver,
  ;; fpcmake, and native compiler inherited from the base package; only
  ;; its fpc.cfg default target is changed below.
  ;;
  ;; The per-target-CPU outputs contain ppcross<cpu> cross-compilers
  ;; and RTL targeting <cpu>-<os>.
  ;; A profile built with fpc-<os>:out plus a per-target-CPU output thus
  ;; provides a Linux-native toolchain defaulting to OS_TARGET=<os> (via
  ;; the -T<os> line prepended to fpc.cfg by `set-default-target-os').
  (let* ((variant-cross-targets
          (or cross-targets
              (fpc-linux-os-cross-targets os (or cpus (fpc-os-cpus os)))))
         (variant-outputs
          (or cpus
              (fpc-cross-target-outputs variant-cross-targets))))
    (package
      (inherit fpc)
      (name (string-append "fpc-" os))
      (outputs (cons "out" variant-outputs))
      (native-inputs
       (append (package-native-inputs fpc)
               (or native-inputs-extra '())))
      (arguments
       (substitute-keyword-arguments arguments
         ((#:modules mods '())
          `((ice-9 textual-ports)
            ,@mods))
         ((#:phases phases)
          #~(modify-phases #$phases
              ;; Tell the shared cross-install logic which exact
              ;; target rows this OS variant wants, so odd targets can
              ;; stay isolated here instead of changing the base fpc
              ;; package.
              (add-before 'install-cross-targets 'set-fpc-variant-cross-targets
                (lambda _
                  (setenv "FPC_VARIANT_CROSS_TARGETS"
                          #$(scheme-object->string variant-cross-targets))))
              (add-after 'wrap 'set-default-target-os
                (lambda* (#:key outputs #:allow-other-keys)
                  ;; Prepend -T<os> to fpc.cfg: FPC substitutes
                  ;; $fpctarget in -Fu/-Fl/-FD lines at parse time using
                  ;; whatever -T/-P state is current when each line is
                  ;; read.  Appending -T<os> at the end leaves the
                  ;; earlier -Fu entries baked with the Linux default
                  ;; ($fpctarget = <host>-linux), so a compile aimed at
                  ;; <os> still tries to load RTL from units/<host>-linux/.
                  (let* ((cfg (string-append (assoc-ref outputs "out")
                                             "/etc/fpc.cfg"))
                         (prefix (format #f
                                         "# default target OS for fpc-~a~%-T~a~%~%"
                                         #$os #$os))
                         (existing (call-with-input-file cfg get-string-all)))
                    (call-with-output-file cfg
                      (lambda (port)
                        (display prefix port)
                        (display existing port)))))))))))))

(define-public fpc-android
  (fpc-os-variant "android"
                  #:cross-targets
                  (list (fpc-cross-target "i386" "android" "i686-linux-android-" "binutils-android-i686" "i386" "386")
                        (fpc-cross-target "x86_64" "android" "x86_64-linux-android-" "binutils-android-x86_64" "x86_64" "x64")
                        (fpc-cross-target "aarch64" "android" "aarch64-linux-android-" "binutils-android-aarch64" "aarch64" "a64")
                        (fpc-cross-target "arm" "android" "arm-linux-androideabi-" "binutils-android-arm" "arm" "arm"))
                  #:native-inputs-extra
                  `(("binutils-android-arm"
                     ,(cross-binutils "arm-linux-androideabi"))
                    ("binutils-android-aarch64"
                     ,(cross-binutils "aarch64-linux-android"))
                    ("binutils-android-i686"
                     ,(cross-binutils "i686-linux-android"))
                    ("binutils-android-x86_64"
                     ,(cross-binutils "x86_64-linux-android")))))

(define-public fpc-go32v2
  (fpc-os-variant "go32v2"
                  #:cross-targets
                  (list (fpc-cross-target "i386" "go32v2" "i686-linux-gnu-" "binutils-i686" "i386" "386"))))

(define-public fpc-win64
  (fpc-os-variant "win64"
                  #:cross-targets
                  (list (fpc-cross-target "x86_64" "win64" "x86_64-linux-gnu-" "binutils-x86_64" "x86_64" "x64"))))

(define-public p2c
  (package
    (name "p2c")
    (version "2.02")
    (source (origin
              (method url-fetch)
              (uri (string-append "http://users.fred.net/tds/lab/p2c/p2c-"
                                  version ".zip"))
              (sha256
               (base32
                "17q6s0vbz298pks80bxf4r6gm8kwbrml1q3vfs6g6yj75sqj58xs"))))
    (build-system gnu-build-system)
    (arguments
     (list
      #:make-flags
      #~(list (string-append "CC=" #$(cc-for-target))
              "CFLAGS=-Wno-implicit-function-declaration"
              (string-append "HOMEDIR=" #$output "/lib/p2c")
              (string-append "INCDIR=" #$output "/include/p2c")
              (string-append "BINDIR=" #$output "/bin")
              (string-append "LIBDIR=" #$output "/lib")
              (string-append "MANDIR=" #$output "/share/man/man1")
              "MANFILE=p2c.man.inst")
      #:test-target "test"
      #:phases
      #~(modify-phases %standard-phases
          (delete 'configure)
          (add-before 'build 'mkdir
            (lambda _
              (mkdir-p (string-append #$output "/share/man"))
              (mkdir-p (string-append #$output "/lib"))
              (mkdir-p (string-append #$output "/bin"))
              (mkdir-p (string-append #$output "/include"))))
          (add-before 'build 'chdir
            (lambda _ (chdir "src"))))))
    (native-inputs
     (list perl unzip which))
    (synopsis "Convert Pascal programs to C programs")
    (description "This package provides @command{p2c}, a program to convert
Pascal source code to C source code, and @command{p2cc}, a compiler for
Pascal programs.")
    (home-page "http://users.fred.net/tds/lab/p2c/")
    (license license:gpl2+)))

(define-public lazarus
  (package
    (name "lazarus")
    (version "4.6")
    (source (origin
              (method git-fetch)
              (uri (git-reference
                    (url
                     "https://gitlab.com/freepascal.org/lazarus/lazarus.git")
                    (commit (string-append "lazarus_"
                                           (string-join (string-split version
                                                                      #\.)
                                                        "_")))))
              (file-name (string-append name "-" version "-checkout"))
              (sha256
               (base32
                "1mkimvd5hiwlsxpjwqnhd7lwb0x2icnf9ks09wza7j5xaq7xjswy"))))
    (build-system gnu-build-system)
    (arguments
     (list #:tests? #f ;No tests exist
           #:make-flags #~(list (string-append "INSTALL_PREFIX="
                                               #$output)
                                "LCL_PLATFORM=qt6")
           #:phases
           #~(modify-phases %standard-phases
               (delete 'configure)
               ;; lcl/interfaces/qt6/cbindings/ ships the C++ source of
               ;; libQt6Pas -- the Qt6 C-ABI bridge that LCL's qt6
               ;; widgetset calls into.  Build it with qmake6 and stage
               ;; the library so the IDE finds it at runtime.
               (add-before 'build 'build-qt6pas
                 (lambda _
                   (with-directory-excursion "lcl/interfaces/qt6/cbindings"
                     (invoke "qmake6" "Qt6Pas.pro"
                             (string-append "PREFIX=" #$output))
                     (invoke "make" "-j"
                             (number->string (parallel-job-count))))))
               (replace 'build
                 (lambda* (#:key inputs make-flags #:allow-other-keys)
                   (let* ((qt6pas-build
                           (string-append (getcwd)
                                          "/lcl/interfaces/qt6/cbindings"))
                          (qt6pas-runtime
                           (string-append #$output "/lib"))
                          (input-libs
                           (map (lambda (x)
                                  (string-append (assoc-ref inputs x) "/lib"))
                                '("qtbase" "libx11")))
                          ;; Link against the build tree so the linker
                          ;; resolves libQt6Pas now; bake the final
                          ;; $out/lib into RUNPATH so the installed
                          ;; binary finds it at runtime.
                          (fpc-args
                           (append (map (lambda (d)
                                          (string-append "-Fl" d))
                                        (cons qt6pas-build input-libs))
                                   (map (lambda (d)
                                          (string-append "-k-rpath=" d))
                                        (cons qt6pas-runtime input-libs)))))
                     (setenv "LAZARUS_LIBPATHS"
                             (string-join fpc-args " "))
                     (setenv "MAKEFLAGS"
                             (string-append "LHELP_OPT="
                                            (string-join fpc-args "\\ "))))
                   (apply invoke "make" "bigide" make-flags)))
               (add-after 'install 'wrap-qt
                 (lambda* (#:key inputs #:allow-other-keys)
                   ;; Qt6 apps load their platform plugins
                   ;; (libqxcb.so, libqwayland.so, ...) from
                   ;; QT_PLUGIN_PATH; each qt input has its plugins
                   ;; under lib/qt6/plugins/.  Wrap lazarus-ide so the
                   ;; wayland/xcb platform plugins are found at runtime.
                   (let ((plugin-path
                          (string-join
                           (map (lambda (i)
                                  (string-append (assoc-ref inputs i)
                                                 "/lib/qt6/plugins"))
                                '("qtbase" "qtsvg" "qtwayland"))
                           ":")))
                     (for-each
                      (lambda (prog)
                        (wrap-program (string-append #$output "/bin/" prog)
                          `("QT_PLUGIN_PATH" ":" prefix (,plugin-path))))
                      '("lazarus-ide" "startlazarus")))))
               (add-after 'install 'install-qt6pas
                 (lambda _
                   ;; qmake's `make install' tries to copy libQt6Pas.so
                   ;; into Qt's install prefix (read-only store path);
                   ;; place it under $out/lib/ instead.
                   (let ((src "lcl/interfaces/qt6/cbindings")
                         (dst (string-append #$output "/lib")))
                     (mkdir-p dst)
                     (for-each
                      (lambda (f)
                        (let ((sf (string-append src "/" f))
                              (df (string-append dst "/" f)))
                          (if (eq? 'symlink (stat:type (lstat sf)))
                              (symlink (readlink sf) df)
                              (copy-file sf df))))
                      '("libQt6Pas.so"
                        "libQt6Pas.so.6"
                        "libQt6Pas.so.6.2"
                        "libQt6Pas.so.6.2.10"))))))))
    (native-inputs (list fpc pkg-config qtbase qttools))
    (inputs (list qtbase qtsvg qtwayland libx11))
    (synopsis "Integrated development environment for Pascal")
    (description "This package provides an integrated development environment
for Pascal.")
    (home-page "https://www.lazarus-ide.org/")
    ;; Some Android stuff is under asl2.0. Some artwork is under CC-BY-SA-3
    ;; or CC-BY-SA-4.
    ;; Some components are under MIT expat.
    ;; The Freetype components are under Freetype license.
    ;; A lot of components are under LGPL-2+.
    ;; synedit and turbopower_ipro are under MPL-1.1
    ;; PascalScript is under a zlib-like license.
    (license (list license:gpl2+ license:lgpl2.0+))))
