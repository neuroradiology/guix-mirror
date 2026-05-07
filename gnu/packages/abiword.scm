;;; GNU Guix --- Functional package management for GNU
;;; Copyright © 2014 Marek Benc <merkur32@gmail.com>
;;; Copyright © 2016, 2018 Efraim Flashner <efraim@flashner.co.il>
;;; Copyright © 2017, 2023 Ricardo Wurmus <rekado@elephly.net>
;;; Copyright © 2017 Leo Famulari <leo@famulari.name>
;;; Copyright © 2018, 2020-2021 Tobias Geerinckx-Rice <me@tobias.gr>
;;; Copyright © 2020 Oleg Pykhalov <go.wigust@gmail.com>
;;; Copyright © 2024 Artyom V. Poptsov <poptsov.artyom@gmail.com>
;;; Copyright © 2026 Anderson Torres <anderson.torres.8519@gmail.com>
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

(define-module (gnu packages abiword)
  #:use-module (gnu packages aspell)
  #:use-module (gnu packages autogen)
  #:use-module (gnu packages autotools)
  #:use-module (gnu packages base)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages boost)
  #:use-module (gnu packages compression)
  #:use-module (gnu packages enchant)
  #:use-module (gnu packages fontutils)
  #:use-module (gnu packages fribidi)
  #:use-module (gnu packages glib)
  #:use-module (gnu packages gnome)
  #:use-module (gnu packages gnupg)
  #:use-module (gnu packages gtk)
  #:use-module (gnu packages image)
  #:use-module (gnu packages libreoffice)
  #:use-module (gnu packages language)
  #:use-module (gnu packages ots)
  #:use-module (gnu packages perl)
  #:use-module (gnu packages pkg-config)
  #:use-module (gnu packages popt)
  #:use-module (gnu packages python)
  #:use-module (gnu packages readline)
  #:use-module (gnu packages xml)
  #:use-module (gnu packages xorg)
  #:use-module (gnu packages)
  #:use-module (guix build-system glib-or-gtk)
  #:use-module (guix build-system gnu)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module (guix git-download)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (guix utils))

(define-public abiword
  (package
    (name "abiword")
    (version "3.0.8")
    (source
     (origin
       (method git-fetch)
       (uri (git-reference
              (url "https://gitlab.gnome.org/World/AbiWord/")
              (commit (string-append "release-" version))))
       (file-name (git-file-name name version))
       (sha256
        (base32
         "1337vrgzn1c1qfclmm9yblvbhrvhf2zd9hs6a4jk8p622y5qfcsf"))
       (patches
        (search-patches "abiword-explictly-cast-bools.patch"))))
    (build-system glib-or-gtk-build-system)
    (arguments
     (list
      ;; INFO: Tests are failing:
      ;;
      ;;   Gtk-CRITICAL **: gtk_settings_get_for_screen: assertion
      ;;   'GDK_IS_SCREEN (screen)' failed GLib-GObject-CRITICAL **:
      ;;   g_object_get_qdata: assertion 'G_IS_OBJECT (object)' failed
      ;;
      ;; Manually starting the X server before the test phase did not help.
      #:tests? #f
      #:configure-flags
      #~(list "--enable-clipart"
              "--enable-emacs-keybindings"
              "--enable-introspection"
              "--enable-spell"
              "--enable-templates"
              "--enable-vi-keybindings"
              ;; Status of plugin implementation:
              ;; - rsvg is disabled, since Abiword supports it directly, and
              ;;   its BS is broken.
              ;; - wmf requires libwmf, removed from Guix at
              ;;   d17e085a59534a333cb8db028579fd0e6ec7f89b because of the huge
              ;;   CVE count and abandonment; see
              ;;   <https://lists.gnu.org/archive/html/guix-devel/2017-05/msg00478.html>
              ;; - gda requires libgda, removed from Guix at
              ;;   7f638c8ea137086424d98d98e42b09f904f6e203 because it does not
              ;;   build.
              ;; - mathview requires libmathview, archived since 2019-02-14:
              ;;   https://github.com/khaledhosny/libmathview
              ;; - TODO: psion has unsolved dependencies.
              (string-append
               "--enable-plugins="
               (string-join
                (list
                 "aiksaurus"
                 "applix"
                 "babelfish"
                 "bmp"
                 "clarisworks"
                 "collab"
                 "command"
                 "docbook"
                 "eml"
                 "epub"
                 "freetranslation"
                 "garble"
                 "gdict"
                 "gimp"
                 "goffice"
                 "google"
                 "grammar"
                 "hancom"
                 "hrtext"
                 "iscii"
                 "kword"
                 "latex"
                 "loadbindings"
                 "mht"
                 "mif"
                 "mswrite"
                 "opendocument"
                 "openwriter"
                 "openxml"
                 "opml"
                 "ots"
                 "paint"
                 "passepartout"
                 "pdb"
                 "pdf"
                 "presentation"
                 "s5"
                 "sdw"
                 "t602"
                 "urldict"
                 "wikipedia"
                 "wordperfect"
                 "wml"
                 "wpg"
                 "xslfo")))
              (string-append "--with-gir-dir="
                             #$output "/share/gir-1.0")
              (string-append "--with-typelib-dir="
                             #$output "/lib/girepository-1.0"))
      #:make-flags
      #~(list "gtk_update_icon_cache=true")
      #:phases
      #~(modify-phases %standard-phases
          (add-before 'bootstrap 'patch-shebang-autogen-common
            (lambda _
              (patch-shebang "autogen-common.sh"))))))
    (inputs
     (list aiksaurus
           aspell
           boost
           enchant-1.6                  ; grammar and spell require version <2
           fontconfig
           fribidi
           goffice
           gtk+
           libgcrypt
           libchamplain
           libglade
           libgsf
           libjpeg-turbo
           link-grammar
           libpng
           (librsvg-for-system)
           libwpd
           libwpg
           libxft
           libxml2
           libxslt
           ots
           popt
           readline
           telepathy-glib
           wv
           zlib))
    (native-inputs
     (list `(,glib "bin")
           autoconf
           autoconf-archive
           autogen
           automake
           bash-minimal
           findutils
           grep
           intltool
           libtool
           perl
           pkg-config
           python-wrapper
           sed
           gobject-introspection))
    (home-page "https://gitlab.gnome.org/World/AbiWord/")
    (synopsis "Word processing program")

    ;; HACKERS: The comment below is here so that it shows up early in the
    ;; .pot file.

    ;; TRANSLATORS: Dear translator, We would like to inform you that package
    ;; descriptions may occasionally include Texinfo markup.  Texinfo markup
    ;; looks like "@code{rm -rf}", "@emph{important}", etc.  When translating,
    ;; please leave markup as is.
    (description "AbiWord is a word processing program.  It is rapidly
becoming a state of the art word processor, with lots of features useful for
your daily work, personal needs, or for just some good old typing fun.")
    (license license:gpl2+)))

(define-public aiksaurus
  (let ((commit "c897e56c757df065463d50322b2590dfec0af067")
        (revision "1"))
    (package
      (name "aiksaurus")
      (version (git-version "1.2.2" revision commit))
      (source
       (origin
         (method git-fetch)
         (uri (git-reference
                (url "https://github.com/AbiWord/aiksaurus")
                (commit commit)))
         (file-name (git-file-name name version))
         (sha256
          (base32 "0minl5vk8jf6jpkfgvg177kpax9n58qlyq0wjhjwnjshpssrb27a"))
         (patches
          (search-patches "aiksaurus-1.2.1-format-security.patch"
                          "aiksaurus-1.2.1-gcc44.patch"))))
      (build-system glib-or-gtk-build-system)
      (arguments
       (list
        #:configure-flags
        #~(list "CXXFLAGS=-std=c++14")))
      (native-inputs
       (list autoconf
             automake
             intltool
             libtool
             pkg-config))
      (inputs
       (list gtk+))
      (home-page "https://github.com/AbiWord/aiksaurus")
      (synopsis "Thesaurus library")
      (description
       "Aiksaurus is a set of libraries and applications which provide a
thesaurus (currently English only, based on Guttenburg's Moby thesaurus) using
native GUI on several platforms")
      (license license:gpl2+))))

(define-public wv
  (package
    (name "wv")
    (version "1.2.9")
    (source
     (origin
       (method git-fetch)
       (uri (git-reference
              (url "https://github.com/AbiWord/wv")
              (commit (downstream-package-name "wv-" version))))
       (file-name (git-file-name name version))
       (sha256
        (base32 "1w480mwiizv5ly6d49gwpb5liibpd87hyyg12n85mk24rpybxh65"))))
    (build-system gnu-build-system)
    (inputs
     (list glib
           libgsf
           libjpeg-turbo
           libpng
           zlib))
    (native-inputs
     (list autoconf
           automake
           libtool
           `(,glib "bin")
           pkg-config))
    (home-page "https://github.com/AbiWord/wv")
    (synopsis "Microsoft Word conversion library and utilities")
    (description
     "wv converts files written by Word 2000, 97, 95, and 6 (known internally
as Word 9, 8, 7, and 6) to HTML or LaTeX.  Word 2 documents can still be
converted to plain text but will lack formatting.

Other programs can use wv as a library to convert Word documents to other
formats.  AbiWord uses it as its Word importer, and KWord uses concepts and
code from wv in theirs.")
    (license license:gpl2+)))
