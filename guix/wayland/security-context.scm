;;; GNU Guix --- Functional package management for GNU
;;; Copyright © 2025 Danny Milosavljevic <dannym@friendly-machines.com>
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

(define-module (guix wayland security-context)
  #:use-module (guix build utils)
  #:use-module (guix utils)
  #:use-module (ice-9 format)
  #:use-module (ice-9 match)
  #:use-module ((guix build syscalls) #:select (mkdtemp!))
  #:use-module (wayland-scm client)
  #:use-module (wayland-scm protocols wayland)
  #:use-module (wayland-scm protocols security-context-v1)
  #:export (make-wayland-security-context))

(define (ensure-env name)
  (or (getenv name)
      (error (format #f "missing environment variable: ~a" name))))

(define (absolute-path? path)
  (and (string? path)
       (not (string=? path ""))
       (char=? (string-ref path 0) #\/)))

(define (get-wayland-display-name)
  ;; Avoid wl_display_connect's env-based behavior so we don't consume a
  ;; one-shot WAYLAND_SOCKET fd and always use a deterministic socket path.
  (or (getenv "WAYLAND_DISPLAY") "wayland-0"))

(define (sanitize-wayland-display-name wayland-display)
  ;; Sanitize the display name.
  ;; Must start with "wayland-" and contain no slashes.
  (if (and (string-prefix? "wayland-" wayland-display)
           (not (string-index wayland-display #\/)))
      wayland-display
      "wayland-0"))

(define (get-wayland-socket-path runtime-dir wayland-display)
  ;; Connect directly to the socket path so we don't consume WAYLAND_SOCKET,
  ;; which may be a one-shot privileged fd intended for the app's first
  ;; connect.
  (if (absolute-path? wayland-display)
      wayland-display
      (string-append runtime-dir "/" wayland-display)))

(define (make-listener-socket socket-path)
  (let* ((sock (socket AF_UNIX SOCK_STREAM 0))
         (addr (make-socket-address AF_UNIX socket-path)))
    (bind sock addr)
    (listen sock 0)
    sock))

(define (registry-global->security-context-manager manager-set!)
  (lambda (_ obj name interface version)
    (when (string=? interface "wp_security_context_manager_v1")
      (manager-set!
       (wl-registry-bind obj
                         name
                         wp-security-context-manager-v1-interface
                         version)))))

(define* (make-wayland-security-context
          #:key sandbox-engine app-id instance-id)
  "Create a Wayland security context listener on the compositor and return
four values: SOCKET-PATH, SOCKET-RELATIVE-PATH, DISPLAY-NAME, CLOSE-PORT.

SOCKET-RELATIVE-PATH is the socket path relative to the private socket
directory for creating symlinks.
DISPLAY-NAME is the sanitized display name for WAYLAND_DISPLAY env var.
CLOSE-PORT must be kept open to keep the listener active."
  (define xdg-runtime-dir (ensure-env "XDG_RUNTIME_DIR"))
  (define wayland-display-raw (get-wayland-display-name))
  (define wayland-display (sanitize-wayland-display-name wayland-display-raw))
  (define wayland-socket (get-wayland-socket-path xdg-runtime-dir
                                                  wayland-display-raw))
  (define socket-dir (string-append xdg-runtime-dir "/.guix/wl"))

  (define manager #f)

  (mkdir-p socket-dir)
  (chmod socket-dir #o755)

  (define template (string-append socket-dir "/wayland-XXXXXX"))
  (define tmp-dir (mkdtemp! template))
  (define socket-path (string-append tmp-dir "/socket"))
  (define socket-relative-path
    (string-append (basename tmp-dir) "/socket"))

  (define display-name wayland-display)

  (define listen-port (make-listener-socket socket-path))
  (define-values (close-read close-write)
    (match (pipe O_CLOEXEC)
      ((read . write)
       (values read write))))
  (define listen-fd (fileno listen-port))
  (define close-fd (fileno close-read))
  (define wayland-conn
    (let* ((sock (socket AF_UNIX (logior SOCK_STREAM SOCK_CLOEXEC) 0))
           (addr (make-socket-address AF_UNIX wayland-socket)))
      (connect sock addr)
      sock))

  ;; Pass the existing fd so SOCK_CLOEXEC (set above) is preserved,
  ;; preventing child processes from inheriting this fd.
  (let* ((wl-display (wl-display-connect wayland-conn))
         (registry (wl-display-get-registry wl-display)))
    (wl-set-callback! wl-display WL-DISPLAY::ERROR
                      (lambda (_ proxy object-id code message)
                        (format (current-error-port)
                                "security-context: wl_display error: ~a (object-id ~a code ~a)\n"
                                message object-id code)
                        (force-output (current-error-port))))
    (wl-set-callback! registry WL-REGISTRY::GLOBAL
                      (registry-global->security-context-manager
                       (lambda (value)
                         (set! manager value))))
    (wl-display-roundtrip)

    (unless manager
      (error "wp_security_context_manager_v1 is not available"))

    (let ((context (wp-security-context-manager-v1-create-listener
                    manager
                    listen-fd
                    close-fd)))
      (when sandbox-engine
        (wp-security-context-v1-set-sandbox-engine context sandbox-engine))
      (when app-id
        (wp-security-context-v1-set-app-id context app-id))
      (when instance-id
        (wp-security-context-v1-set-instance-id context instance-id))
      (wp-security-context-v1-commit context)
      (wp-security-context-v1-destroy context)
      (wl-display-roundtrip))

    (wp-security-context-manager-v1-destroy manager))

  (close-port listen-port)
  (close-port close-read)
  ;; Keep CLOSE-WRITE open to tie
  ;; the security context lifetime to the container lifetime.

  (values socket-path socket-relative-path display-name close-write))
