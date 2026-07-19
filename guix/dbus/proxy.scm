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

(define-module (guix dbus proxy)
  #:use-module ((guix build syscalls) #:select (mkdtemp!))
  #:use-module (guix build utils)
  #:use-module (guix records)
  #:use-module (gnu build linux-container)
  #:use-module (gnu system file-systems)
  #:use-module (ice-9 format)
  #:use-module (ice-9 match)
  #:use-module (srfi srfi-1)
  #:export (;; Record types
            dbus-proxy-config
            dbus-proxy-config?
            dbus-proxy-config-talk-names
            dbus-proxy-config-own-names
            dbus-proxy-config-call-rules
            dbus-proxy-config-broadcast-rules
            dbus-proxy-config-see-names

            dbus-proxy-result
            dbus-proxy-result?
            dbus-proxy-result-socket-path
            dbus-proxy-result-pid
            dbus-proxy-result-sync-port

            make-dbus-session-proxy
            make-dbus-system-proxy
            make-dbus-a11y-proxy
            %default-session-bus-rules
            %a11y-proxy-rules))

;;; Commentary:
;;;
;;; This module provides D-Bus proxy functionality for sandboxed containers
;;; using xdg-dbus-proxy.  Each proxy runs in its own sidecar container for
;;; security isolation, because:
;;; - The proxy has direct access to the real D-Bus socket
;;; - If compromised, an unsandboxed proxy could bypass all filtering
;;;
;;; Code:

;;;
;;; Record types
;;;

(define-record-type* <dbus-proxy-config>
  dbus-proxy-config make-dbus-proxy-config
  dbus-proxy-config?
  (talk-names      dbus-proxy-config-talk-names
                   (default '()))
  (own-names       dbus-proxy-config-own-names
                   (default '()))
  (call-rules      dbus-proxy-config-call-rules
                   (default '()))
  (broadcast-rules dbus-proxy-config-broadcast-rules
                   (default '()))
  (see-names       dbus-proxy-config-see-names
                   (default '())))

(define-record-type* <dbus-proxy-result>
  dbus-proxy-result make-dbus-proxy-result
  dbus-proxy-result?
  (socket-path dbus-proxy-result-socket-path)
  (pid         dbus-proxy-result-pid)
  (sync-port   dbus-proxy-result-sync-port))

;;;
;;; Helper functions
;;;

(define (ensure-env name)
  "Return the value of environment variable NAME, or raise an error if unset."
  (or (getenv name)
      (error (format #f "missing environment variable: ~a" name))))

(define (parse-dbus-address address)
  "Parse a D-Bus address string and return the socket path.
Handles both 'unix:path=/path' and plain '/path' formats."
  (cond
   ((string-prefix? "unix:path=" address)
    (substring address 10))
   ((string-prefix? "unix:abstract=" address)
    ;; Abstract sockets are not supported for proxying.
    #f)
   ((string-prefix? "/" address)
    address)
   (else #f)))

(define (get-session-bus-address)
  "Return the session bus socket path."
  (let ((addr (or (getenv "DBUS_SESSION_BUS_ADDRESS")
                  (string-append (ensure-env "XDG_RUNTIME_DIR") "/bus"))))
    (or (parse-dbus-address addr)
        (error "cannot determine session bus socket path"))))

(define (get-system-bus-address)
  "Return the system bus socket path."
  "/var/run/dbus/system_bus_socket")

(define (get-a11y-bus-address)
  "Return the accessibility bus socket path.
First checks AT_SPI_BUS_ADDRESS, then falls back to standard path."
  (let ((addr (getenv "AT_SPI_BUS_ADDRESS")))
    (if addr
        (or (parse-dbus-address addr)
            (error "cannot parse AT_SPI_BUS_ADDRESS"))
        ;; The AT-SPI bus is typically a separate D-Bus daemon.
        ;; Without AT_SPI_BUS_ADDRESS, we'd need to query the session bus
        ;; via org.a11y.Bus.GetAddress, which requires a D-Bus client.
        ;; For now, return #f to indicate unavailable.
        #f)))

;; Default filtering rules for session bus - allow portal access.
(define %default-session-bus-rules
  '("--filter"
    "--call=org.freedesktop.portal.*=*"
    "--broadcast=org.freedesktop.portal.*=@/org/freedesktop/portal/*"))

;; Fixed filtering rules for accessibility bus.
;; These rules are NOT configurable - they match what AT-SPI requires.
(define %a11y-proxy-rules
  '("--filter"
    "--sloppy-names"
    ;; Broadcasts for event listener registration.
    "--broadcast=org.a11y.atspi.Registry.EventListenerRegistered=@/org/a11y/atspi/registry"
    "--broadcast=org.a11y.atspi.Registry.EventListenerDeregistered=@/org/a11y/atspi/registry"
    ;; Calls for accessibility tree registration.
    "--call=org.a11y.atspi.Registry=org.a11y.atspi.Socket.Embed@/org/a11y/atspi/accessible/root"
    "--call=org.a11y.atspi.Registry=org.a11y.atspi.Socket.Unembed@/org/a11y/atspi/accessible/root"
    "--call=org.a11y.atspi.Registry=org.a11y.atspi.Registry.GetRegisteredEvents@/org/a11y/atspi/registry"
    ;; Device event controller for keyboard/input.
    "--call=org.a11y.atspi.Registry=org.a11y.atspi.DeviceEventController.GetKeystrokeListeners@/org/a11y/atspi/registry/deviceeventcontroller"
    "--call=org.a11y.atspi.Registry=org.a11y.atspi.DeviceEventController.GetDeviceEventListeners@/org/a11y/atspi/registry/deviceeventcontroller"
    "--call=org.a11y.atspi.Registry=org.a11y.atspi.DeviceEventController.NotifyListenersSync@/org/a11y/atspi/registry/deviceeventcontroller"
    "--call=org.a11y.atspi.Registry=org.a11y.atspi.DeviceEventController.NotifyListenersAsync@/org/a11y/atspi/registry/deviceeventcontroller"))

(define (make-proxy-socket-dir)
  "Create and return the proxy socket directory path."
  (let ((dir (string-append (ensure-env "XDG_RUNTIME_DIR") "/.dbus-proxy")))
    (mkdir-p dir)
    (chmod dir #o700)
    dir))

(define (make-unique-socket-path prefix)
  (let* ((socket-dir (make-proxy-socket-dir))
         (template (string-append socket-dir "/" prefix "-XXXXXX"))
         (tmp-dir (mkdtemp! template)))
    (string-append tmp-dir "/socket")))

(define (proxy-message format-string . arguments)
  "Write a proxy status message, honoring GUIX_DBUS_PROXY_LOG when set."
  (let* ((log-file (getenv "GUIX_DBUS_PROXY_LOG"))
         (port (if log-file
                   (open-file log-file "a0")
                   (current-output-port))))
    (apply format port format-string arguments)
    (force-output port)
    (when log-file
      (close-port port))))

(define (write-proxy-args-to-fd fd source-socket dest-socket rules)
  "Write null-separated proxy arguments to file descriptor FD.
SOURCE-SOCKET is the real D-Bus socket, DEST-SOCKET is the proxy socket,
and RULES is a list of filtering rules."
  (define port (fdopen fd "w"))
  (define (write-null-terminated str)
    (display str port)
    (write-char #\nul port))
  ;; xdg-dbus-proxy expects: address dest [options...]
  (write-null-terminated (string-append "unix:path=" source-socket))
  (write-null-terminated dest-socket)
  (for-each write-null-terminated rules)
  (force-output port)
  ;; Don't close the port - we'll close the fd separately.
  port)

(define* (spawn-proxy-in-sidecar proxy-binary source-socket dest-socket rules
                                  #:key
                                  (store-items '())
                                  (namespaces '(user mnt ipc uts pid)))
  "Spawn xdg-dbus-proxy in an isolated sidecar container.

PROXY-BINARY is the path to xdg-dbus-proxy.
SOURCE-SOCKET is the real D-Bus socket path to connect to.
DEST-SOCKET is the proxy socket path to create.
RULES is a list of filtering rules for xdg-dbus-proxy.
STORE-ITEMS is the closure containing the proxy executable and its runtime
dependencies.
NAMESPACES controls which namespaces to isolate.  It must not contain 'net
because the proxy needs the host network.

Returns (values pid sync-port) where:
  PID is the container process ID
  SYNC-PORT must be kept open to maintain the proxy connection

The sidecar container:
- Shares the host network (required to reach the real D-Bus socket)
- Has an isolated mount namespace with minimal bind-mounts
- Has isolated user, pid, ipc, uts namespaces for security"
  ;; Pass the proxy configuration over this pipe.
  (define-values (args-read-port args-write-port)
    (match (pipe)
      ((read . write)
       (values read write))))

  ;; The proxy signals readiness over this pipe.
  (define-values (sync-read-port sync-write-port)
    (match (pipe)
      ((read . write)
       (values read write))))

  (let* ((socket-dir (dirname dest-socket))
         (source-dir (dirname source-socket))
         (args-read-fd (fileno args-read-port))
         (args-write-fd (fileno args-write-port))
         (sync-read-fd (fileno sync-read-port))
         (sync-write-fd (fileno sync-write-port))
         ;; Create temp directory for container root.
         (temp-dir (let ((template (string-append
                                    (or (getenv "TMPDIR") "/tmp")
                                    "/guix-dbus-proxy.XXXXXX")))
                     (mkdtemp! template)))
         (log-file (getenv "GUIX_DBUS_PROXY_LOG"))
         (log-port (and log-file (open-file log-file "a0"))))

    (proxy-message "dbus-proxy: spawning sidecar for ~a -> ~a~%"
                   source-socket dest-socket)

    ;; Build file system mappings for the sidecar container.
    (let* ((mappings
            (append
             (if (null? store-items)
                 (list
                  (file-system-mapping
                   (source (dirname proxy-binary))
                   (target (dirname proxy-binary))
                   (writable? #f)))
                 (map (lambda (item)
                        (file-system-mapping
                         (source item)
                         (target item)
                         (writable? #f)))
                      store-items))
             (list
              ;; Read-only: source D-Bus socket directory.
              (file-system-mapping
               (source source-dir)
               (target source-dir)
               (writable? #f))
              ;; Writable: proxy socket directory (proxy creates socket here).
              (file-system-mapping
               (source socket-dir)
               (target socket-dir)
               (writable? #t)))))
           (mounts (map file-system-mapping->bind-mount mappings)))

      ;; Write args to pipe before starting container.
      ;; This must be done after building mappings but before fork.
      (write-proxy-args-to-fd args-write-fd source-socket dest-socket rules)
      (close-port args-write-port)

      ;; Note: We do NOT include 'net in namespaces - proxy needs host network.
      (let ((pid (run-container
                  temp-dir
                  mounts
                  namespaces
                  1                       ; host-uids: map single uid
                  (lambda ()
                    ;; Note: args-write-port was closed before fork, so we don't close it.
                    ;; Close the read end of sync pipe (child only writes).
                    (close-port sync-read-port)
                    (when log-port
                      (dup2 (fileno log-port) 1)
                      (dup2 (fileno log-port) 2))
                    (execl proxy-binary proxy-binary
                           (string-append "--args=" (number->string args-read-fd))
                           (string-append "--fd=" (number->string sync-write-fd))))
                  #:guest-uid 0
                  #:guest-gid 0
                  #:loopback-network? #f  ; No network namespace
                  #:writable-root? #f)))

      (close-port args-read-port)
      (close-port sync-write-port)

      ;; Clean up temp directory (safe after run-container returns,
      ;; since child has completed pivot_root by then).
      (false-if-exception (rmdir temp-dir))

      (proxy-message "dbus-proxy: sidecar started with pid ~a~%" pid)

      ;; Wait for proxy to signal ready by writing to sync pipe.
      (let ((ready (read-char sync-read-port)))
        (if (eof-object? ready)
            (proxy-message
             "dbus-proxy: WARNING: proxy did not signal ready~%")
            (proxy-message "dbus-proxy: proxy signaled ready~%")))

      (when log-port
        (close-port log-port))
      (values pid sync-read-port)))))

(define* (make-dbus-session-proxy proxy-binary
                                   #:optional (config (dbus-proxy-config))
                                   #:key (store-items '()))
  "Create a D-Bus session bus proxy in a sidecar container.

PROXY-BINARY is the path to xdg-dbus-proxy executable.
CONFIG is a <dbus-proxy-config> record with filtering options.
STORE-ITEMS is the proxy's complete store closure.

Returns a <dbus-proxy-result> record containing:
  socket-path: the proxy socket to connect to
  pid: the proxy container process ID
  sync-port: must be kept open to maintain the proxy

By default, portal interfaces (org.freedesktop.portal.*) are allowed."
  (let* ((source-socket (get-session-bus-address))
         (dest-socket (make-unique-socket-path "session-bus-proxy"))
         ;; Build complete rule list: defaults and user rules.
         (rules (append
                 %default-session-bus-rules
                 (map (lambda (name)
                        (string-append "--talk=" name))
                      (dbus-proxy-config-talk-names config))
                 (map (lambda (name)
                        (string-append "--own=" name))
                      (dbus-proxy-config-own-names config))
                 (map (lambda (rule)
                        (string-append "--call=" rule))
                      (dbus-proxy-config-call-rules config))
                 (map (lambda (rule)
                        (string-append "--broadcast=" rule))
                      (dbus-proxy-config-broadcast-rules config))
                 (map (lambda (name)
                        (string-append "--see=" name))
                      (dbus-proxy-config-see-names config)))))

    (proxy-message "dbus-proxy: creating session bus proxy~%")
    (proxy-message "dbus-proxy: source=~a dest=~a~%"
                   source-socket dest-socket)

    (call-with-values
        (lambda ()
          (spawn-proxy-in-sidecar proxy-binary source-socket dest-socket rules
                                  #:store-items store-items))
      (lambda (pid sync-port)
        (dbus-proxy-result
         (socket-path dest-socket)
         (pid pid)
         (sync-port sync-port))))))

(define* (make-dbus-system-proxy proxy-binary
                                  #:optional (config (dbus-proxy-config))
                                  #:key (store-items '()))
  "Create a D-Bus system bus proxy in a sidecar container.

PROXY-BINARY is the path to xdg-dbus-proxy executable.
CONFIG is a <dbus-proxy-config> record with filtering options.
STORE-ITEMS is the proxy's complete store closure.

Returns a <dbus-proxy-result> record containing:
  socket-path: the proxy socket to connect to
  pid: the proxy container process ID
  sync-port: must be kept open to maintain the proxy

Unlike session bus, system bus has NO default permissions.
Only org.freedesktop.DBus (bus driver) is implicitly allowed
for the connection handshake."
  (let* ((source-socket (get-system-bus-address))
         (dest-socket (make-unique-socket-path "system-bus-proxy"))
         ;; System bus: only --filter, no default permissions.
         (rules (append
                 '("--filter")
                 (map (lambda (name)
                        (string-append "--talk=" name))
                      (dbus-proxy-config-talk-names config))
                 (map (lambda (name)
                        (string-append "--own=" name))
                      (dbus-proxy-config-own-names config))
                 (map (lambda (rule)
                        (string-append "--call=" rule))
                      (dbus-proxy-config-call-rules config))
                 (map (lambda (rule)
                        (string-append "--broadcast=" rule))
                      (dbus-proxy-config-broadcast-rules config)))))

    (proxy-message "dbus-proxy: creating system bus proxy~%")
    (proxy-message "dbus-proxy: source=~a dest=~a~%"
                   source-socket dest-socket)

    (call-with-values
        (lambda ()
          (spawn-proxy-in-sidecar proxy-binary source-socket dest-socket rules
                                  #:store-items store-items))
      (lambda (pid sync-port)
        (dbus-proxy-result
         (socket-path dest-socket)
         (pid pid)
         (sync-port sync-port))))))

(define* (make-dbus-a11y-proxy proxy-binary #:key (store-items '()))
  "Create an AT-SPI accessibility bus proxy in a sidecar container.

PROXY-BINARY is the path to xdg-dbus-proxy executable.
STORE-ITEMS is the proxy's complete store closure.

Returns a <dbus-proxy-result> record, or #f if the accessibility bus
is not available.

The filtering rules are NOT user-configurable."
  (let ((source-socket (get-a11y-bus-address)))
    (if source-socket
        (let* ((dest-socket (make-unique-socket-path "a11y-bus-proxy"))
               (rules %a11y-proxy-rules))

          (proxy-message "dbus-proxy: creating a11y bus proxy~%")
          (proxy-message "dbus-proxy: source=~a dest=~a~%"
                         source-socket dest-socket)

          (call-with-values
              (lambda ()
                (spawn-proxy-in-sidecar proxy-binary
                                        source-socket dest-socket rules
                                        #:store-items store-items))
            (lambda (pid sync-port)
              (dbus-proxy-result
               (socket-path dest-socket)
               (pid pid)
               (sync-port sync-port)))))
        ;; A11y bus not available.
        (begin
          (proxy-message
           "dbus-proxy: a11y bus not available (AT_SPI_BUS_ADDRESS not set)~%")
          #f))))

;;; proxy.scm ends here
