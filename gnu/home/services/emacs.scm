;;; GNU Guix --- Functional package management for GNU
;;; Copyright © 2025, 2026 firefly707 <firejet707@gmail.com>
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

(define-module (gnu home services emacs)
  #:use-module (gnu home services)
  #:use-module (gnu home services shepherd)
  #:use-module (gnu services)
  #:use-module (gnu services configuration)
  #:autoload   (gnu packages emacs) (emacs)
  #:use-module (guix gexp)
  #:use-module (guix modules)
  #:use-module (guix profiles)
  #:use-module (guix records)
  #:use-module (guix search-paths)
  #:use-module (srfi srfi-1)
  #:use-module (srfi srfi-26)
  #:use-module (ice-9 match)
  #:use-module (ice-9 string-fun)

  #:export (home-emacs-server-configuration
            home-emacs-server-service-type))

(define-record-type* <home-emacs-server-configuration>
  home-emacs-server-configuration make-home-emacs-server-configuration
  home-emacs-server-configuration?
  (emacs home-emacs-server-emacs
         (default emacs)
         (documentation "@code{Emacs} package to use.  This package is
 also provided to the home profile."))
  (packages home-emacs-server-packages
            (default (manifest '()))
            (documentation "\
A @code{manifest} of plugins for the server.  This will be made into a
@code{profile} that the server sources, and not added to the user profile."))
  (args home-emacs-server-args
        (default '())
        (documentation "A list of extra arguments to pass to the
 @code{emacs} server on startup."))
  (server-name home-emacs-server-server-name
               (default 'server)
               (documentation "\
The name of the emacs server to startup, to be connected to through
@code{emacsclient --socket-name=SERVER-NAME}.  By default, it
can be connected to without specifying the socket.  The name of the
Shepherd service will be @code{emacs-} followed by this."))
  (load-files home-emacs-server-load-files
              (default '())
              (documentation "\
A list of files to load into the server at startup.  Your init
 file will still be loaded.  These files will  be compiled
 before loading."))
  (environment home-emacs-server-environment
               (default '())
               (documentation "A list of environment variables to add to the environment.

Each entry can be one of the following forms:
@itemize
@item @code{(name #f)}
Unsets environment variable @code{name}.
@item @code{(name value)}
Sets @code{name} to @code{value}.
@item @code{(name value separator)}
Prepends @code{value} to the environment variable @code{name}, separated by @code{separator}.
@end itemize
All values must be strings.")))

(define (profile->env profile)
  #~'(#$@(map
          (match-lambda
            ((name value separator)
             #~(#$name #$(file-append profile "/" value) #$separator)))
          (delete-duplicates
           (concatenate
            (map
             (match-lambda
               (($ <search-path-specification> variable files separator)
                (map
                 (cut list variable <> separator)
                 files)))
             (manifest-search-paths (profile-content profile))))))))

(define (apply-environment environment base)
  #~(let ((replace-var
           (lambda (name env proc)
             (let* ((var-prefix (string-append name "="))
                    (pred (cut string-prefix? var-prefix <>))
                    (oldval (and=> (find pred env)
                                   (cut string-drop <>
                                        (string-length var-prefix))))
                    (new (proc oldval))
                    (env-without (filter (negate pred) env)))
               (if new
                   (cons (string-append name "=" new)
                         env-without)
                   env-without)))))
      (fold
       (compose (match-lambda
                  (((name value separator) . env)
                   (replace-var name env
                                (lambda (current)
                                  (if (and current separator)
                                      (string-append
                                       value separator current)
                                      value))))
                  (((name value) . env)
                   (replace-var name env (const value))))
                cons)
       #$base
       #$environment)))

(define build-modules
  '((guix build emacs-utils)))

(define (make-load-dir service-name build-modules
                       emacs-profile load-files emacs-exe)
  (computed-file
   (string-append service-name "-load")
   (with-imported-modules (source-module-closure build-modules)
     #~(begin
         (use-modules (ice-9 match)
                      (srfi srfi-1)
                      (srfi srfi-26)
                      #$@build-modules)
         (mkdir #$output)
         (chdir #$output)
         (environ
          #$(apply-environment
             #~(cons `("EMACSNATIVELOADPATH" ,#$output ":")
                     ;; emacs-compile-directory uses the second item for where
                     ;; to place native compiled files: place output there.
                     #$(profile->env emacs-profile))
             #~(environ)))
         (for-each
          (lambda (file)
            (copy-file file (string-append #$output "/" (basename file) ".el")))
          (list #+@load-files))
         (parameterize ((%emacs #+emacs-exe))
           (emacs-compile-directory #$output))))))

(define (emacs-server-shepherd-service config)
  (match-record config <home-emacs-server-configuration>
                (emacs packages args server-name load-files environment)
    (let* ((service-name (string-append
                          "emacs-"
                          (symbol->string server-name)))
           (emacs-exe (file-append
                       emacs
                       "/bin/emacs"))
           (emacs-profile (profile
                            (name (string-append service-name "-profile"))
                            (content (manifest
                                      (cons
                                       (package->manifest-entry emacs)
                                       (manifest-entries packages))))))
           (load-dir (make-load-dir service-name build-modules
                                    emacs-profile load-files emacs-exe)))
      (list
       (shepherd-service
         (provision (list (string->symbol service-name)))
         (modules '((shepherd support)
                    (ice-9 ftw)
                    (ice-9 match)
                    (srfi srfi-1)
                    (srfi srfi-26)))
         (start
          #~(let* ((subdirs (filter-map
                             (lambda (file)
                               (let ((abs-path (string-append #$load-dir "/" file)))
                                 (and (not (or (equal? file ".")
                                               (equal? file "..")))
                                      (eq? 'directory (stat:type (stat abs-path #f)))
                                      abs-path)))
                             (scandir #$load-dir)))
                   (files (map
                           (compose (lambda (file)
                                      ;; .eln files need to be explicitly loaded with full path
                                      (or (find
                                           file-exists?
                                           (map
                                            (cut string-append
                                                 <> "/" file ".eln")
                                            subdirs))
                                          (string-append #$load-dir "/" file)))
                                    basename)
                           (list #$@load-files))))
              (lambda _
                (fork+exec-command
                 (list #$emacs-exe
                       #$(string-append
                          "--fg-daemon="
                          (symbol->string server-name))
                       "--eval"
                       (format #f "~y"
                        `(mapc
                          (lambda (f) (load f))
                          ',files))
                       #$@args)
                 #:environment-variables
                 #$(apply-environment
                    #~(append #$(profile->env emacs-profile)
                              (list #$@(map
                                        (match-lambda
                                          ((? list? l) #~(list #$@l))
                                          (v v))
                                        environment)))
                    #~(default-environment-variables))
                 #:log-file
                 (string-append
                  %user-log-dir
                  #$(string-append "/"
                                   service-name
                                   ".log"))))))
         (stop #~(make-kill-destructor)))))))

(define home-emacs-server-service-type
  (service-type
   (name 'emacs-server)
   (extensions
    (list
     (service-extension home-profile-service-type
                        (compose list
                                 home-emacs-server-emacs))
     (service-extension home-shepherd-service-type
                        emacs-server-shepherd-service)))
   (default-value (home-emacs-server-configuration))
   (description "Run @code{emacs} as a daemon on user login, and provide emacs in
 the home profile.")))
