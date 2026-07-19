;;; GNU Guix --- Functional package management for GNU
;;; Copyright © 2017, 2021, 2023 Ludovic Courtès <ludo@gnu.org>
;;; Copyright © 2021 muradm <mail@muradm.net>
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

(define-module (gnu tests desktop)
  #:use-module (gnu tests)
  #:use-module (gnu packages)
  #:use-module (gnu packages base)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages bootstrap)
  #:use-module (gnu packages disk)
  #:use-module (gnu packages freedesktop)
  #:use-module (gnu packages shells)
  #:use-module (gnu packages linux)
  #:use-module (gnu packages ocr)
  #:use-module (gnu packages package-management)
  #:use-module (gnu packages virtualization)
  #:use-module (gnu packages wm)
  #:use-module (gnu services)
  #:use-module (gnu services base)
  #:use-module (gnu services dbus)
  #:use-module (gnu services desktop)
  #:use-module (gnu system)
  #:use-module (gnu system vm)
  #:use-module (guix gexp)
  #:use-module (guix packages)
  #:use-module (guix profiles)
  #:use-module (guix store)
  #:use-module (guix utils)
  #:use-module (srfi srfi-1)
  #:use-module (gnu packages glib)
  #:export (%test-elogind
            %test-minimal-desktop
            %test-wayland-security-context
            %test-dbus-session-proxy))


;;;
;;; Helper to get current guix without authentication.
;;;

(define (current-guix-unauthenticated)
  "Return a package for the current Guix without channel authentication.
This is needed for tests that need to use development features."
  (let ((guix (current-guix)))
    (package
      (inherit guix)
      (arguments
       (substitute-keyword-arguments (package-arguments guix)
         ((#:authenticate? _ #t) #f))))))

(define %container-test-bootstrap-bash
  (bootstrap-executable "bash" (%current-system)))

(define %interactive-test-kernel-arguments
  ;; Kernel printk is an asynchronous second writer to the tty1 stream that
  ;; these tests treat as a serialized OCR protocol.  Allow only emergency,
  ;; alert, and critical kernel messages to interrupt it.
  (cons "loglevel=3" %default-kernel-arguments))

(define %xdg-dbus-proxy-test-manifest
  ;; The guest lowers the xdg-dbus-proxy package before launching a
  ;; container.  Include the package's build-side closure and source so that
  ;; lowering remains offline.
  (concatenate-manifests
   (list
    (map-manifest-entries
     (lambda (entry)
       (manifest-entry
         (inherit entry)
         (item (with-parameters ((%graft? #f))
                 (manifest-entry-item entry)))))
     (concatenate-manifests
      (list (packages->manifest (list xdg-dbus-proxy))
            (package->development-manifest xdg-dbus-proxy))))
    (manifest
     (list
      (manifest-entry
        (name "xdg-dbus-proxy-source")
        (version (package-version xdg-dbus-proxy))
        (item
         (let ((source (package-source xdg-dbus-proxy))
               (file (origin-actual-file-name
                      (package-source xdg-dbus-proxy))))
           (computed-file
            "xdg-dbus-proxy-source"
            #~(begin
                (mkdir #$output)
                (mkdir (in-vicinity #$output "src"))
                (symlink #$source
                         (in-vicinity #$output
                                      (string-append "src/" #$file)))))))))))))

(define %xdg-dbus-proxy-test-profile
  (profile
   (name "xdg-dbus-proxy-test-dependencies")
   (content %xdg-dbus-proxy-test-manifest)
   (hooks '())
   (locales? #f)))


;;;
;;; Elogind.
;;;

(define (run-elogind-test vm)
  (define test
    (with-imported-modules '((gnu build marionette)
                             (guix build syscalls))
      #~(begin
          (use-modules (gnu build marionette)
                       (guix build syscalls)
                       (srfi srfi-64))

          (define marionette
            (make-marionette '(#$vm)))

          (test-runner-current (system-test-runner #$output))
          (test-begin "elogind")

          ;; Log in as root on tty1, and check what 'loginctl' returns.
          (test-equal "login on tty1"
            '(("c1" "0" "root" "seat0" "tty1" "active" "no" "-") ;session
              ("seat0")                                          ;seat
              ("0" "root" "no" "active"))                        ;user

            (begin
              ;; Wait for tty1.
              (marionette-eval
               '(begin
                  (use-modules (gnu services herd))
                  (start-service 'term-tty1)
                  (start-service 'elogind))
               marionette)
              (marionette-control "sendkey ctrl-alt-f1" marionette)

              ;; Now we can type.
              (marionette-type "root\n" marionette)
              (marionette-type "loginctl list-users --no-legend > users\n"
                               marionette)
              (marionette-type "loginctl list-seats --no-legend > seats\n"
                               marionette)
              (marionette-type "loginctl list-sessions --no-legend > sessions\n"
                               marionette)


              ;; Read the three files.
              (marionette-eval '(use-modules (rnrs io ports)) marionette)
              (let ((guest-file (lambda (file)
                                  (string-tokenize
                                   (wait-for-file file marionette
                                                  #:read 'get-string-all)))))
                (list (guest-file "/root/sessions")
                      (guest-file "/root/seats")
                      (guest-file "/root/users")))))

          (test-assert "screendump"
            (begin
              (let ((capture (string-append #$output "/tty1.ppm")))
                (marionette-control
                 (string-append "screendump " capture) marionette)
                (file-exists? capture))))

          (test-end))))

  (gexp->derivation "elogind" test))

(define %test-elogind
  (system-test
   (name "elogind")
   (description
    "Test whether we can log in when elogind is enabled, and whether
'loginctl' reports accurate user, session, and seat information.")
   (value
    (let ((os (marionette-operating-system
               (simple-operating-system
                (service elogind-service-type)
                (service polkit-service-type)
                (service dbus-root-service-type))
               #:imported-modules '((gnu services herd)
                                    (guix combinators)))))
      (run-elogind-test (virtual-machine os))))))


;;;
;;; Seatd/greetd based minimal desktop
;;;

(define %minimal-services
  (append
   (modify-services %base-services
     ;; greetd-service-type provides "greetd" PAM service
     (delete login-service-type)
     ;; and can be used in place of mingetty-service-type
     (delete mingetty-service-type))
   (list
    (service seatd-service-type)
    (service greetd-service-type
             (greetd-configuration
              (greeter-supplementary-groups '("input" "video"))
              (terminals
               (list
                ;; we can make any terminal active by default
                (greetd-terminal-configuration (terminal-vt "1") (terminal-switch #t))
                ;; we can make environment without XDG_RUNTIME_DIR set
                ;; even provide our own environment variables
                (greetd-terminal-configuration
                 (terminal-vt "2")
                 (default-session-command
                   (greetd-agreety-session
                    (command
                     (greetd-user-session
                      (extra-env '(("MY_VAR" . "1")))
                      (xdg-env? #f))))))
                ;; we can use different shell instead of default bash
                (greetd-terminal-configuration
                 (terminal-vt "3")
                 (default-session-command
                   (greetd-agreety-session
                    (command
                     (greetd-user-session
                      (command (file-append zsh "/bin/zsh"))
                      (command-args '("-l"))
                      (extra-env '(("MY_VAR" . "1")))
                      (xdg-env? #f))))))
                ;; we can use any other executable command as greeter
                (greetd-terminal-configuration
                 (terminal-vt "4")
                 (default-session-command (program-file "my-noop-greeter" #~(exit))))
                (greetd-terminal-configuration (terminal-vt "5"))
                (greetd-terminal-configuration (terminal-vt "6"))))))
    ;; mingetty-service-type can be used in parallel
    ;; if needed to do so, do not (delete login-service-type)
    ;; as illustrated above
    #| (service mingetty-service-type (mingetty-configuration (tty "tty8"))) |#)))

(define-syntax-rule (minimal-operating-system user-services ...)
  "Return an operating system that includes USER-SERVICES in addition to
minimal %BASE-SERVICES."
  (operating-system (inherit %simple-os)
                    (services (cons* user-services ... %minimal-services))))

(define (run-minimal-desktop-test os vm)
  (define test
    (with-imported-modules '((gnu build marionette)
                             (guix build syscalls))
      #~(begin
          (use-modules (gnu build marionette)
                       (guix build syscalls)
                       (srfi srfi-1)
                       (srfi srfi-64)
                       (ice-9 pretty-print))

          (define marionette
            (make-marionette #$vm))

          (define (file-get-all-strings fname)
            (marionette-eval '(use-modules (rnrs io ports)) marionette)
            (wait-for-file fname marionette #:read 'get-string-all))

          (define (wait-for-unix-socket-m socket)
            (wait-for-unix-socket socket marionette))

          (mkdir #$output)
          (chdir #$output)

          (test-runner-current (system-test-runner #$output))
          (test-begin "minimal-desktop")

          (test-assert "seatd is ready"
            (wait-for-unix-socket-m "/run/seatd.sock"))

          (test-equal "login user on tty1"
            "alice\n"
            (begin
              ;; Wait for tty1.
              (marionette-eval
               '(begin
                  (use-modules (gnu services herd))
                  (start-service 'term-tty1))
               marionette)
              (marionette-control "sendkey ctrl-alt-f1" marionette)

              ;; login as root change alice password and exit
              ;; then login as alice
              (for-each
               (lambda (cmd) (marionette-type cmd marionette) (sleep 1))
               (list
                "root\n"
                "passwd alice\n"
                "alice\n"
                "alice\n"
                "exit\n"
                "alice\n"
                "alice\n"
                "id -un > logged-in\n"))

              (file-get-all-strings "/home/alice/logged-in")))

          (test-equal "validate user environment"
            '("SEATD_SOCK=/run/seatd.sock"
              "XDG_RUNTIME_DIR=/run/user/1000"
              "XDG_SEAT=seat0"
              "XDG_VTNR=1")

            (begin
              (marionette-type "env > env\n" marionette)
              (sleep 1)

              (define user-env (string-tokenize
                                (file-get-all-strings "/home/alice/env")))

              (define (expected-var var)
                (any (lambda (s) (string-contains var s))
                     '("SEATD_SOCK"
                       "XDG_RUNTIME_DIR"
                       "XDG_SEAT"
                       "XDG_VTNR")))

              (sort (filter expected-var user-env) string<?)))

          (test-assert "validate SEATD_SOCK"
            (begin
              (marionette-type "env > env\n" marionette)
              (sleep 1)

              (define (sock-var? var)
                (any (lambda (s) (string-contains var s))
                     '("SEATD_SOCK")))

              (define (sock-var-sock var)
                (car (cdr (string-split var #\=))))

              (let*
                  ((out (file-get-all-strings "/home/alice/env"))
                   (out (string-tokenize out))
                   (out (filter sock-var? out))
                   (socks (map sock-var-sock out))
                   (socks (map wait-for-unix-socket-m socks)))
                (and (= 1 (length socks)) (every identity socks)))))

          (test-equal "seatd.sock ownership"
            '("root" "seat")
            `(,(marionette-eval
                '(passwd:name (getpwuid (stat:uid (stat "/run/seatd.sock"))))
                marionette)
              ,(marionette-eval
                '(group:name (getgrgid (stat:gid (stat "/run/seatd.sock"))))
                marionette)))

          (test-assert "greetd is ready"
            (begin
              (marionette-type "ps -C greetd -o pid,args --no-headers > ps-greetd\n"
                               marionette)
              (sleep 1)

              (define (greetd-daemon? cmd)
                (string-contains cmd "config"))

              (define (greetd-cmd-to-pid cmd)
                (car (string-split cmd #\space)))

              (define (greetd-pid-to-sock pid)
                (string-append "/run/greetd-" pid ".sock"))

              (let* ((out (file-get-all-strings "/home/alice/ps-greetd"))
                     (out (string-split out #\newline))
                     (out (map string-trim-both out))
                     (out (filter greetd-daemon? out))
                     (pids (map greetd-cmd-to-pid out))
                     (socks (map greetd-pid-to-sock pids))
                     (socks (map wait-for-unix-socket-m socks)))
                (every identity socks))))

          ;; a bit weak, but tests everything at once actually
          (test-equal "check /run/user/<uid> mounted and writable"
            "alice\n"
            (begin
              (marionette-type "echo alice > /run/user/1000/test\n" marionette)
              (file-get-all-strings "/run/user/1000/test")))

          (test-equal "check greeter user has correct groups"
            "greeter input video\n"
            (begin
              (marionette-type "id -Gn greeter > /run/user/1000/greeter-groups\n"
                               marionette)
              (file-get-all-strings "/run/user/1000/greeter-groups")))

          (test-assert "screendump"
            (begin
              (marionette-control (string-append "screendump " #$output
                                                 "/tty1.ppm")
                                  marionette)
              (file-exists? "tty1.ppm")))

          (test-end))))

  (gexp->derivation "minimal-desktop" test))

(define %test-minimal-desktop
  (system-test
   (name "minimal-desktop")
   (description
    "Test whether we can log in when seatd and greetd is enabled")
   (value
    (let* ((os (marionette-operating-system
                (minimal-operating-system)
                #:imported-modules '((gnu services herd)
                                     (guix combinators))))
           (vm (virtual-machine os)))
      (run-minimal-desktop-test (virtualized-operating-system os '())
                                #~(list #$vm))))))


;;;
;;; Wayland security context integration.
;;;

(define (wayland-security-context-story-program
         current-guix shell-profile sway-config)
  (program-file
   "wayland-security-context-story"
   #~(begin
       (use-modules (ice-9 match)
                    (ice-9 rdelim)
                    (rnrs io ports)
                    (srfi srfi-13))

       (define result-file
         "/home/alice/wayland-security-context-results")
       (define result-file.tmp
         (string-append result-file ".tmp"))
       (define log-directory "/home/alice/system-test-logs")
       (define sway-log (string-append log-directory "/sway.log"))
       (define current-step "initialization")
       (define wayland-info
         #$(file-append wayland-utils "/bin/wayland-info"))

       (define (write-result result)
         (call-with-output-file result-file.tmp
           (lambda (port)
             (write result port)
             (newline port)))
         (rename-file result-file.tmp result-file))

       (define (exec-command command)
         (match command
           ((program . _)
            (apply execl program command))))

       (define (wait-for-child pid)
         (match (waitpid pid)
           ((_ . status)
            status)))

       (define (dump-logs)
         (format #t "~%===== ~a =====~%" sway-log)
         (if (file-exists? sway-log)
             (call-with-input-file sway-log
               (lambda (port)
                 (let ((contents (get-bytevector-all port)))
                   (unless (eof-object? contents)
                     (put-bytevector (current-output-port)
                                     contents)))))
             (format #t "(missing)~%"))
         (force-output))

       (define (dump-logs/safely)
         (catch #t
           dump-logs
           (lambda (key . args)
             (format #t "WAYLAND LOG DUMP FAIL: ~s ~s~%" key args)
             (force-output))))

       (define (spawn/logged command log-file)
         (match (primitive-fork)
           (0
            (catch #t
              (lambda ()
                (let ((log (open-file log-file "a0"))
                      (null (open-file "/dev/null" "r0")))
                  (dup2 (fileno null) 0)
                  (dup2 (fileno log) 1)
                  (dup2 (fileno log) 2)
                  (exec-command command)))
              (lambda _
                (primitive-exit 127))))
           (pid pid)))

       (define (run/capture command)
         (match (pipe)
           ((input . output)
            (match (primitive-fork)
              (0
               (catch #t
                 (lambda ()
                   (close-port input)
                   (dup2 (fileno output) 1)
                   (dup2 (fileno output) 2)
                   (close-port output)
                   (exec-command command))
                 (lambda _
                   (primitive-exit 127))))
              (pid
               (close-port output)
               (let loop ((chunks '()))
                 (let ((line (read-line input 'concat)))
                   (if (eof-object? line)
                       (begin
                         (close-port input)
                         (values (wait-for-child pid)
                                 (string-concatenate-reverse chunks)))
                       (begin
                         (display line)
                         (force-output)
                         (loop (cons line chunks)))))))))))

       (define (step number name thunk)
         (set! current-step name)
         (format #t "WAYLAND ~a ~a RUNNING~%" number name)
         (force-output)
         (if (thunk)
             (begin
               (format #t "WAYLAND ~a ~a PASS~%" number name)
               (force-output)
               #t)
             (throw 'system-test-step-failed number name)))

       (define (wait-for-socket path)
         (let loop ()
           (let ((port (socket PF_UNIX SOCK_STREAM 0)))
             (catch 'system-error
               (lambda ()
                 (connect port AF_UNIX path)
                 (close-port port)
                 #t)
               (lambda _
                 (close-port port)
                 (usleep 100000)
                 (loop))))))

       (catch #t
         (lambda ()
           (mkdir log-directory)
           (setenv "XDG_RUNTIME_DIR" "/run/user/1000")
           (setenv "WAYLAND_DISPLAY" "wayland-1")
           (setenv "WLR_BACKENDS" "headless")
           (setenv "WLR_LIBINPUT_NO_DEVICES" "1")
           (setenv "WLR_HEADLESS_OUTPUTS" "1")
           (setenv "GUILE_AUTO_COMPILE" "0")

           (step 1 "alice-identity"
                 (lambda ()
                   (call-with-values
                       (lambda ()
                         (run/capture
                          (list #$(file-append coreutils "/bin/id"))))
                     (lambda (status output)
                       (and (zero? status)
                            (string-contains output "uid=1000")
                            (string-contains output "users"))))))

           (step 2 "runtime-directory"
                 (lambda ()
                   (let ((witness "/run/user/1000/system-test-witness"))
                     (call-with-output-file witness
                       (lambda (port)
                         (display "alice\n" port)))
                     (let ((content
                            (call-with-input-file witness get-string-all)))
                       (delete-file witness)
                       (string=? content "alice\n")))))

           (step 3 "start-sway"
                 (lambda ()
                   (> (spawn/logged
                       (list #$(file-append sway "/bin/sway")
                             "-c" #$sway-config)
                       sway-log)
                      0)))

           (step 4 "wayland-socket-ready"
                 (lambda ()
                   (wait-for-socket "/run/user/1000/wayland-1")))

           (step 5 "host-security-context"
                 (lambda ()
                   (call-with-values
                       (lambda ()
                         (run/capture (list wayland-info)))
                     (lambda (status output)
                       (and (zero? status)
                            (string-contains
                             output
                             "wp_security_context_manager_v1"))))))

           (step 6 "container-security-context"
                 (lambda ()
                   (call-with-values
                       (lambda ()
                         (run/capture
                          (list
                           #$(file-append current-guix "/bin/guix")
                           "shell" "-C" "--bootstrap"
                           "--no-substitutes"
                           "--capability=wayland"
                           (string-append "--profile=" #$shell-profile)
                           "--" wayland-info)))
                     (lambda (status output)
                       (and (zero? status)
                            (not
                             (string-contains
                              output
                              "wp_security_context_manager_v1")))))))

           (write-result 'pass)
           (format #t "WAYLAND STORY PASS~%")
           (force-output)
           #t)
         (lambda (key . args)
           (format #t "WAYLAND STORY FAIL at ~a: ~s ~s~%"
                   current-step key args)
           (dump-logs/safely)
           (write-result `(fail ,current-step ,key ,@args))
           (exit 1))))))

(define (run-wayland-security-context-test
         os vm test-program runtime-image)
  (define test
    (with-imported-modules '((gnu build marionette)
                             (guix build syscalls))
      #~(begin
          (use-modules (ice-9 match)
                       (gnu build marionette)
                       (guix build syscalls)
                       (srfi srfi-13)
                       (srfi srfi-64))

          (mkdir #$output)
          (chdir #$output)
          (false-if-exception (delete-file #$runtime-image))
          (setenv "GUIX_VM_IMAGE" #$runtime-image)

          (test-runner-current (system-test-runner #$output))
          (test-begin "wayland-security-context")

          (define (grave)
            (when (file-exists? #$runtime-image)
              (extract-ext4-image-paths
               #$runtime-image
               '("/var/log" "/home/alice")
               (string-append #$output "/guest-state")
               #:qemu-img
               #$(file-append qemu-minimal "/bin/qemu-img")
               #:parted #$(file-append parted "/sbin/parted")
               #:dd #$(file-append coreutils "/bin/dd")
               #:debugfs #$(file-append e2fsprogs "/sbin/debugfs")
               #:fakeroot #$(file-append fakeroot "/bin/fakeroot"))))

          (test-assert "complete Wayland security context story"
            (call-with-marionette-system-test
             #$vm
             (lambda (marionette)
               (define (file-get-all-strings fname)
                 (marionette-eval
                  '(use-modules (rnrs io ports))
                  marionette)
                 (wait-for-file fname marionette
                                #:timeout #f
                                #:read 'get-string-all))

               (define (host-step number name thunk)
                 (format #t "WAYLAND HOST STEP ~a ~a BEGIN~%" number name)
                 (force-output)
                 (let ((result (thunk)))
                   (format #t "WAYLAND HOST STEP ~a ~a ~a~%"
                           number name (if result "PASS" "FAIL"))
                   (force-output)
                   result))

               (define (last-screen-line text)
                 (let loop ((lines (string-split text #\newline))
                            (last-line #f))
                   (match lines
                     (()
                      last-line)
                     ((line . rest)
                      (loop rest
                            (if (string-null? line)
                                last-line
                                line))))))

               (define (wait-for-console fragment)
                 (format #t "WAYLAND CONSOLE WAIT ~s~%" fragment)
                 (force-output)
                 (let ((last-read #f))
                   (let ((result
                          (wait-for-screen-text
                           marionette
                           (lambda (text)
                             (let ((line (last-screen-line text)))
                               (unless (equal? line last-read)
                                 (format #t "WAYLAND CONSOLE READ ~s~%" line)
                                 (force-output)
                                 (set! last-read line))
                               (and line
                                    (string-contains line fragment))))
                           #:ocr #$(file-append ocrad "/bin/ocrad")
                           #:ocr-arguments '("--invert" "--scale=3")
                           #:timeout #f)))
                     (format #t "WAYLAND CONSOLE SEEN ~s~%" fragment)
                     (force-output)
                     result)))

               (define (type-after fragment input)
                 (wait-for-console fragment)
                 (marionette-type input marionette))

               (and
                (host-step
                 1 "marionette-and-seatd-ready"
                 (lambda ()
                   (wait-for-unix-socket "/run/seatd.sock" marionette
                                         #:timeout #f)))
                (host-step
                 2 "start-tty1"
                 (lambda ()
                   (marionette-eval
                    '(begin
                       (use-modules (gnu services herd))
                       (start-service 'term-tty1))
                    marionette)))
                (host-step
                 3 "select-tty1"
                 (lambda ()
                   (marionette-control "sendkey ctrl-alt-f1" marionette)))
                (host-step
                 4 "enter-login-sequence"
                 (lambda ()
                   (type-after "login:" "root\n")
                   (type-after "root@komputilo" "passwd alice\n")
                   (type-after "New password" "alice\n")
                   (type-after "new password:" "alice\n")
                   (type-after "root@komputilo" "exit\n")
                   (type-after "login:" "alice\n")
                   (type-after "Password:" "alice\n")
                   (type-after "alice@komputilo"
                               "id -un > /home/alice/logged-in\n")
                   #t))
                (host-step
                 5 "login-confirmed"
                 (lambda ()
                   (string=?
                    (file-get-all-strings "/home/alice/logged-in")
                    "alice\n")))
                (host-step
                 6 "launch-wayland-story"
                 (lambda ()
                   (marionette-type
                    (string-append #$test-program "\n")
                    marionette)))
                (host-step
                 7 "wayland-story-result"
                 (lambda ()
                   (eq?
                    'pass
                    (call-with-input-string
                        (file-get-all-strings
                         "/home/alice/wayland-security-context-results")
                      read))))))
             #:timeout 900
             #:output #$output
             #:on-failure grave))

          (test-end))))

  (gexp->derivation "wayland-security-context" test))

(define %wayland-test-profile
  (profile
   (content (packages->manifest (list wayland-utils)))
   (hooks %default-profile-hooks)
   (locales? #t)))

(define %test-wayland-security-context
  (system-test
   (name "wayland-security-context")
   (description
    "Test Wayland security context integration for guix shell containers.")
   (value
    (let* ((current-guix (current-guix-unauthenticated))
           (sway-config
            (plain-file "sway-system-test.conf"
                        "xwayland disable\noutput * scale 1\n"))
           (test-program
            (wayland-security-context-story-program
             current-guix
             %wayland-test-profile
             sway-config))
           (runtime-image
            "/tmp/wayland-security-context-runtime.qcow2")
           (os (marionette-operating-system
                (operating-system
                  (inherit
                   (operating-system-with-gc-roots
                    (minimal-operating-system)
                    (list current-guix
                          %wayland-test-profile
                          %container-test-bootstrap-bash
                          (raw-derivation-file
                           %container-test-bootstrap-bash)
                          sway-config
                          test-program)))
                  (kernel-arguments %interactive-test-kernel-arguments)
                  (packages (append (list sway bash)
                                    (operating-system-packages %simple-os))))
                #:imported-modules '((gnu services herd)
                                     (guix combinators))))
           (vm (virtual-machine
                (operating-system os)
                (volatile? #f)
                (memory-size 512))))
      (run-wayland-security-context-test
       (virtualized-operating-system os '())
       #~(list #$vm)
       test-program
       runtime-image)))))


;;;
;;; D-Bus session proxy integration.
;;;

(define (dbus-session-proxy-test-program current-guix shell-profile)
  (program-file
   "dbus-session-proxy-test"
   #~(begin
       (use-modules (ice-9 match)
                    (ice-9 rdelim)
                    (rnrs io ports)
                    (srfi srfi-13))

       (define result-file "/home/alice/dbus-session-proxy-results")
       (define result-file.tmp
         (string-append result-file ".tmp"))
       (define log-directory "/home/alice/system-test-logs")
       (define bus-log (string-append log-directory "/dbus-daemon.log"))
       (define service-log (string-append log-directory "/dbus-hello.log"))
       (define proxy-log (string-append log-directory "/xdg-dbus-proxy.log"))
       (define current-step "initialization")

       (define (write-result result)
         (call-with-output-file result-file.tmp
           (lambda (port)
             (write result port)
             (newline port)))
         (rename-file result-file.tmp result-file))

       (define (exec-command command)
         (match command
           ((program . _)
            (apply execl program command))))

       (define (wait-for-child pid)
         (match (waitpid pid)
           ((_ . status)
            status)))

       (define (dump-logs)
         (for-each
          (lambda (file)
            (format #t "~%===== ~a =====~%" file)
            (if (file-exists? file)
                (call-with-input-file file
                  (lambda (port)
                    (let ((contents (get-bytevector-all port)))
                      (unless (eof-object? contents)
                        (put-bytevector (current-output-port)
                                        contents)))))
                (format #t "(missing)~%")))
          (list bus-log service-log proxy-log))
         (force-output))

       (define (dump-logs/safely)
         (catch #t
           dump-logs
           (lambda (key . args)
             (format #t "DBUS LOG DUMP FAIL: ~s ~s~%" key args)
             (force-output))))

       (define (spawn/logged command log-file)
         (match (primitive-fork)
           (0
            (catch #t
              (lambda ()
                (let ((log (open-file log-file "a0"))
                      (null (open-file "/dev/null" "r0")))
                  (dup2 (fileno null) 0)
                  (dup2 (fileno log) 1)
                  (dup2 (fileno log) 2)
                  (exec-command command)))
              (lambda _
                (primitive-exit 127))))
           (pid pid)))

       (define (run/capture command)
         (match (pipe)
           ((input . output)
            (match (primitive-fork)
              (0
               (catch #t
                 (lambda ()
                   (close-port input)
                   (dup2 (fileno output) 1)
                   (dup2 (fileno output) 2)
                   (close-port output)
                   (exec-command command))
                 (lambda _
                   (primitive-exit 127))))
              (pid
               (close-port output)
               (let loop ((chunks '()))
                 (let ((line (read-line input 'concat)))
                   (if (eof-object? line)
                       (begin
                         (close-port input)
                         (values (wait-for-child pid)
                                 (string-concatenate-reverse chunks)))
                       (begin
                         (display line)
                         (force-output)
                         (loop (cons line chunks)))))))))))

       (define (run/silent command)
         (match (primitive-fork)
           (0
            (catch #t
              (lambda ()
                (let ((null (open-file "/dev/null" "w0")))
                  (dup2 (fileno null) 1)
                  (dup2 (fileno null) 2)
                  (exec-command command)))
              (lambda _
                (primitive-exit 127))))
           (pid
            (wait-for-child pid))))

       (define (step number name thunk)
         (set! current-step name)
         (format #t "DBUS ~a ~a RUNNING~%" number name)
         (force-output)
         (if (thunk)
             (begin
               (format #t "DBUS ~a ~a PASS~%" number name)
               (force-output)
               #t)
             (throw 'system-test-step-failed number name)))

       (define (wait-for-bus path)
         (let loop ()
           (let ((port (socket PF_UNIX SOCK_STREAM 0)))
             (catch 'system-error
               (lambda ()
                 (connect port AF_UNIX path)
                 (close-port port)
                 #t)
               (lambda _
                 (close-port port)
                 (usleep 100000)
                 (loop))))))

       (define test-service-call
         (list #$(file-append dbus "/bin/dbus-send")
               "--session" "--print-reply"
               "--reply-timeout=3600000"
               "--dest=org.gnu.guix.Test"
               "/org/gnu/guix/Test"
               "org.gnu.guix.Test.Ping"))

       (define (wait-for-test-service)
         (let loop ()
           (if (zero? (run/silent test-service-call))
               #t
               (begin
                 (usleep 100000)
                 (loop)))))

       (define (container-command options command)
         (append
          (list #$(file-append current-guix "/bin/guix")
                "shell" "-C" "--bootstrap" "--no-grafts")
          options
          (list "--capability=dbus-session"
                (string-append "--profile=" #$shell-profile)
                "--")
          command))

       (define list-names-call
         (list #$(file-append dbus "/bin/dbus-send")
               "--session" "--print-reply"
               "--reply-timeout=3600000"
               "--dest=org.freedesktop.DBus"
               "/org/freedesktop/DBus"
               "org.freedesktop.DBus.ListNames"))

       (catch #t
         (lambda ()
           (mkdir log-directory)
           (setenv "DBUS_SESSION_BUS_ADDRESS"
                   "unix:path=/run/user/1000/bus")
           (setenv "GUIX_DBUS_PROXY_LOG" proxy-log)

           (step 1 "start-session-bus"
                 (lambda ()
                   (> (spawn/logged
                       (list #$(file-append dbus "/bin/dbus-daemon")
                             "--session" "--nofork"
                             "--address=unix:path=/run/user/1000/bus")
                       bus-log)
                      0)))

           (step 2 "session-bus-ready"
                 (lambda ()
                   (wait-for-bus "/run/user/1000/bus")))

           (step 3 "start-hello-service"
                 (lambda ()
                   (> (spawn/logged
                       (list #$(file-append dbus "/bin/dbus-test-tool")
                             "echo" "--session"
                             "--name=org.gnu.guix.Test")
                       service-log)
                      0)))

           (step 4 "hello-service-ready"
                 wait-for-test-service)

           (step 5 "direct-ping"
                 (lambda ()
                   (call-with-values
                       (lambda () (run/capture test-service-call))
                     (lambda (status output)
                       (and (zero? status)
                            (string-contains output "method return"))))))

           (step 6 "proxy-connectivity"
                 (lambda ()
                   (call-with-values
                       (lambda ()
                         (run/capture
                          (container-command '()
                                             list-names-call)))
                     (lambda (status output)
                       (and (zero? status)
                            (string-contains
                             output "org.freedesktop.DBus"))))))

           (step 7 "default-policy-denied"
                 (lambda ()
                   (call-with-values
                       (lambda ()
                         (run/capture
                          (container-command '()
                                             test-service-call)))
                     (lambda (status output)
                       (and (not (zero? status))
                            (string-contains
                             output
                             "org.freedesktop.DBus.Error.ServiceUnknown"))))))

           (step 8 "explicit-policy-ping"
                 (lambda ()
                   (call-with-values
                       (lambda ()
                         (run/capture
                          (container-command
                           '("--dbus-session-talk=org.gnu.guix.Test")
                           test-service-call)))
                     (lambda (status output)
                       (and (zero? status)
                            (string-contains output "method return"))))))

           (write-result 'pass)
           (format #t "DBUS STORY PASS~%")
           (force-output)
           #t)
         (lambda (key . args)
           (format #t "DBUS STORY FAIL at ~a: ~s ~s~%"
                   current-step key args)
           (dump-logs/safely)
           (write-result `(fail ,current-step ,key ,@args))
           (exit 1))))))

(define (run-dbus-session-proxy-test os vm test-program runtime-image)
  (define test
    (with-imported-modules '((gnu build marionette)
                             (guix build syscalls))
      #~(begin
          (use-modules (ice-9 match)
                       (gnu build marionette)
                       (guix build syscalls)
                       (srfi srfi-13)
                       (srfi srfi-64))

          (mkdir #$output)
          (chdir #$output)
          (false-if-exception (delete-file #$runtime-image))
          (setenv "GUIX_VM_IMAGE" #$runtime-image)

          (test-runner-current (system-test-runner #$output))
          (test-begin "dbus-session-proxy")

          (define (grave)
            (when (file-exists? #$runtime-image)
              (extract-ext4-image-paths
               #$runtime-image
               '("/var/log" "/home/alice")
               (string-append #$output "/guest-state")
               #:qemu-img
               #$(file-append qemu-minimal "/bin/qemu-img")
               #:parted #$(file-append parted "/sbin/parted")
               #:dd #$(file-append coreutils "/bin/dd")
               #:debugfs #$(file-append e2fsprogs "/sbin/debugfs")
               #:fakeroot #$(file-append fakeroot "/bin/fakeroot"))))

          (test-assert "complete D-Bus session proxy story"
            (call-with-marionette-system-test
             #$vm
             (lambda (marionette)
               (define (file-get-all-strings fname)
                 (marionette-eval
                  '(use-modules (rnrs io ports))
                  marionette)
                 (wait-for-file fname marionette
                                #:timeout #f
                                #:read 'get-string-all))

               (define (host-step number name thunk)
                 (format #t "DBUS HOST STEP ~a ~a BEGIN~%" number name)
                 (force-output)
                 (let ((result (thunk)))
                   (format #t "DBUS HOST STEP ~a ~a ~a~%"
                           number name (if result "PASS" "FAIL"))
                   (force-output)
                   result))

               (define (last-screen-line text)
                 (let loop ((lines (string-split text #\newline))
                            (last-line #f))
                   (match lines
                     (()
                      last-line)
                     ((line . rest)
                      (loop rest
                            (if (string-null? line)
                                last-line
                                line))))))

               (define (wait-for-console fragment)
                 (format #t "DBUS CONSOLE WAIT ~s~%" fragment)
                 (force-output)
                 (let ((last-read #f))
                   (let ((result
                          (wait-for-screen-text
                           marionette
                           (lambda (text)
                             (let ((line (last-screen-line text)))
                               (unless (equal? line last-read)
                                 (format #t "DBUS CONSOLE READ ~s~%" line)
                                 (force-output)
                                 (set! last-read line))
                               (and line
                                    (string-contains line fragment))))
                           #:ocr #$(file-append ocrad "/bin/ocrad")
                           #:ocr-arguments '("--invert" "--scale=3")
                           #:timeout #f)))
                     (format #t "DBUS CONSOLE SEEN ~s~%" fragment)
                     (force-output)
                     result)))

               (define (type-after fragment input)
                 (wait-for-console fragment)
                 (marionette-type input marionette))

               (and
                (host-step
                 1 "marionette-and-seatd-ready"
                 (lambda ()
                   (wait-for-unix-socket "/run/seatd.sock" marionette
                                         #:timeout #f)))
                (host-step
                 2 "xdg-dbus-proxy-present"
                 (lambda ()
                   (marionette-eval
                    '(file-exists?
                      #$(file-append xdg-dbus-proxy
                                     "/bin/xdg-dbus-proxy"))
                    marionette)))
                (host-step
                 3 "start-tty1"
                 (lambda ()
                   (marionette-eval
                    '(begin
                       (use-modules (gnu services herd))
                       (start-service 'term-tty1))
                    marionette)))
                (host-step
                 4 "select-tty1"
                 (lambda ()
                   (marionette-control "sendkey ctrl-alt-f1" marionette)))
                (host-step
                 5 "enter-login-sequence"
                 (lambda ()
                   (type-after "login:" "root\n")
                   (type-after "root@komputilo" "passwd alice\n")
                   (type-after "New password" "alice\n")
                   (type-after "new password:" "alice\n")
                   (type-after "root@komputilo" "exit\n")
                   (type-after "login:" "alice\n")
                   (type-after "Password:" "alice\n")
                   (type-after "alice@komputilo"
                               "id -un > /home/alice/logged-in\n")
                   #t))
                (host-step
                 6 "login-confirmed"
                 (lambda ()
                   (string=?
                    (file-get-all-strings "/home/alice/logged-in")
                    "alice\n")))
                (host-step
                 7 "launch-dbus-story"
                 (lambda ()
                   (marionette-type
                    (string-append #$test-program "\n")
                    marionette)))
                (host-step
                 8 "dbus-story-result"
                 (lambda ()
                   (eq?
                    'pass
                    (call-with-input-string
                        (file-get-all-strings
                         "/home/alice/dbus-session-proxy-results")
                      read))))))
             #:timeout 900
             #:output #$output
             #:on-failure grave))

          (test-end))))

  (gexp->derivation "dbus-session-proxy" test))

(define %dbus-test-profile
  (profile
   (content (packages->manifest (list dbus)))
   (hooks %default-profile-hooks)
   (locales? #t)))

(define %test-dbus-session-proxy
  (system-test
   (name "dbus-session-proxy")
   (description
    "Test D-Bus session proxy integration for guix shell containers.")
   (value
    (let* ((current-guix (current-guix-unauthenticated))
           (runtime-image
            "/tmp/dbus-session-proxy-runtime.qcow2")
           (test-program
            (dbus-session-proxy-test-program
             current-guix %dbus-test-profile))
           (os (marionette-operating-system
                (operating-system
                  (inherit
                   (operating-system-with-gc-roots
                    (minimal-operating-system
                     (service dbus-root-service-type))
                    (list current-guix
                          %dbus-test-profile
                          %xdg-dbus-proxy-test-profile
                          %container-test-bootstrap-bash
                          (raw-derivation-file
                           %container-test-bootstrap-bash)
                          test-program)))
                  (kernel-arguments %interactive-test-kernel-arguments)
                  (packages
                   (append (list dbus xdg-dbus-proxy)
                           (operating-system-packages %simple-os))))
                #:imported-modules '((gnu services herd)
                                     (guix combinators))))
           (vm (virtual-machine
                (operating-system os)
                (volatile? #f)
                (memory-size 1024))))
      (run-dbus-session-proxy-test
       (virtualized-operating-system os '())
       #~(list #$vm)
       test-program
       runtime-image)))))
