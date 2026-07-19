;;; GNU Guix --- Functional package management for GNU
;;; Copyright © 2016-2022, 2024 Ludovic Courtès <ludo@gnu.org>
;;; Copyright © 2018 Chris Marusich <cmmarusich@gmail.com>
;;; Copyright © 2022, 2023 Maxim Cournoyer <maxim@guixotic.coop>
;;; Copyright © 2023 Bruno Victal <mirai@makinata.eu>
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

(define-module (gnu build marionette)
  #:use-module (srfi srfi-1)
  #:use-module (srfi srfi-9)
  #:use-module (srfi srfi-13)
  #:use-module (srfi srfi-26)
  #:use-module (srfi srfi-64)
  #:use-module (srfi srfi-71)
  #:use-module (rnrs io ports)
  #:use-module (ice-9 ftw)
  #:use-module (ice-9 match)
  #:use-module (ice-9 popen)
  #:use-module (ice-9 ports)
  #:use-module (ice-9 regex)
  #:export (marionette?
            marionette-pid
            make-marionette
            marionette-eval
            wait-for-file
            wait-for-tcp-port
            wait-for-unix-socket
            marionette-control
            wait-for-screen-text
            %default-ocrad-arguments
            %qwerty-us-keystrokes
            marionette-type
            call-with-marionette-system-test
            extract-ext4-image-paths

            system-test-runner
            qemu-command))

;;; Commentary:
;;;
;;; Instrumentation tools for QEMU virtual machines (VMs).  A "marionette" is
;;; essentially a VM (a QEMU instance) with its monitor connected to a
;;; Unix-domain socket, and with a REPL inside the guest listening on a
;;; virtual console, which is itself connected to the host via a Unix-domain
;;; socket--these are the marionette's strings, connecting it to the almighty
;;; puppeteer.
;;;
;;; Code:

(define-record-type <marionette>
  (marionette command pid monitor repl)
  marionette?
  (command    marionette-command)                 ;list of strings
  (pid        marionette-pid)                     ;integer
  (monitor    marionette-monitor)                 ;port
  (repl       %marionette-repl))                  ;promise of a port

(define-syntax-rule (marionette-repl marionette)
  (force (%marionette-repl marionette)))

(define (deadline-after seconds)
  (+ (get-internal-real-time)
     (* seconds internal-time-units-per-second)))

(define (current-wall-time)
  (match (gettimeofday)
    ((seconds . _)
     seconds)))

(define (deadline-remaining deadline)
  (and deadline
       (max 0
            (ceiling
             (/ (- deadline (get-internal-real-time))
                internal-time-units-per-second)))))

(define (wait-for-port port deadline)
  "Wait until PORT is readable, but no later than DEADLINE.
Return false when DEADLINE expires.  A false DEADLINE waits indefinitely."
  (if deadline
      (let ((remaining (deadline-remaining deadline)))
        (and (> remaining 0)
             (match (select (list port) '() (list port)
                            remaining)
               (((_) () ()) #t)
               (_ #f))))
      #t))

(define (throw-system-test-timeout stage)
  (throw 'marionette-system-test-timeout stage))

(define* (wait-for-monitor-prompt port
                                  #:key
                                  (quiet? #t)
                                  deadline)
  "Read from PORT until we have seen all of QEMU's monitor prompt.  When
QUIET? is false, the monitor's output is written to the current output port.
When DEADLINE is true, raise 'marionette-system-test-timeout if it expires."
  (define full-prompt
    (string->list "(qemu) "))

  (let loop ((prompt full-prompt)
             (matches '())
             (prefix  '()))
    (match prompt
      (()
       ;; It's useful to set QUIET? so we don't display the echo of our own
       ;; commands.
       (unless quiet?
         (for-each (lambda (line)
                     (format #t "qemu monitor: ~a~%" line))
                   (string-tokenize (list->string (reverse prefix))
                                    (char-set-complement (char-set #\newline))))))
      ((chr rest ...)
       (unless (or (char-ready? port)
                   (wait-for-port port deadline))
         (throw-system-test-timeout "QEMU monitor prompt"))
       (let ((read (read-char port)))
         (cond ((eqv? read chr)
                (loop rest (cons read matches) prefix))
               ((eof-object? read)
                (error "EOF while waiting for QEMU monitor prompt"
                       (list->string (reverse prefix))))
               (else
                (loop full-prompt
                      '()
                      (cons read (append matches prefix))))))))))

(define* (make-marionette command
                          #:key
                          (socket-directory "/tmp")
                          (timeout 20)
                          deadline)
  "Return a QEMU marionette--i.e., a virtual machine with open connections to the
QEMU monitor and to the guest's backdoor REPL.  A false TIMEOUT waits
indefinitely for the monitor and REPL connections.  When DEADLINE is true, it
is an absolute internal-time deadline shared by all startup operations and
takes precedence over TIMEOUT."
  (define (file->sockaddr file)
    (make-socket-address AF_UNIX
                         (string-append socket-directory "/" file)))

  (define extra-options
    (list "-nographic"
          "-monitor" (string-append "unix:" socket-directory "/monitor")
          "-chardev" (string-append "socket,id=repl,path="
                                    socket-directory "/repl")
          "-chardev" (string-append "socket,id=qga,server=on,wait=off,path="
                                    socket-directory "/qemu-ga")

          ;; See
          ;; <http://www.linux-kvm.org/page/VMchannel_Requirements#Invocation>.
          "-device" "virtio-serial"
          "-device" "virtserialport,chardev=repl,name=org.gnu.guix.port.0"
          "-device" "virtserialport,chardev=qga,name=org.qemu.guest_agent.0"))

  (define (accept* port)
    (cond (deadline
           (if (wait-for-port port deadline)
               (accept port)
               (throw-system-test-timeout "QEMU socket connection")))
          (timeout
           (match (select (list port) '() (list port) timeout)
             (((port) () ())
              (accept port))
             (_
              (error "timeout in 'accept'" port))))
          (else
           (accept port))))

  (let ((monitor (socket AF_UNIX SOCK_STREAM 0))
        (repl    (socket AF_UNIX SOCK_STREAM 0))
        (pid #f)
        (monitor-conn #f)
        (repl-conn #f))
    (bind monitor (file->sockaddr "monitor"))
    (listen monitor 1)
    (bind repl (file->sockaddr "repl"))
    (listen repl 1)

    (catch #t
      (lambda ()
        (match (primitive-fork)
          (0
           (catch #t
             (lambda ()
               (close monitor)
               (close repl)
               (match command
                 ((program . args)
                  (apply execl program program
                         (append args extra-options)))))
             (lambda (key . args)
               (print-exception (current-error-port)
                                (stack-ref (make-stack #t) 1)
                                key args)
               (primitive-exit 1))))
          (child
           (set! pid child)
           (format #t "QEMU runs as PID ~a~%" pid)

           (match (accept* monitor)
             ((connection . _)
              (set! monitor-conn connection)
              (display "connected to QEMU's monitor\n")
              (close-port monitor)
              (wait-for-monitor-prompt monitor-conn #:deadline deadline)
              (display "read QEMU monitor prompt\n")

              (match (accept* repl)
                ((connection . _)
                 (set! repl-conn connection)
                 (display "connected to guest REPL\n")
                 (close-port repl)
                 (marionette
                  (append command extra-options)
                  pid
                  monitor-conn

                  ;; QEMU connects this socket before the guest has written
                  ;; 'ready'.  Leave that read to the supervised test worker.
                  (delay
                    (match (read repl-conn)
                      ('ready
                       (display "marionette is ready\n")
                       repl-conn)))))))))))
      (lambda (key . args)
        (for-each (lambda (port)
                    (when port
                      (false-if-exception (close-port port))))
                  (list monitor repl monitor-conn repl-conn))
        (when pid
          (false-if-exception (kill pid SIGKILL))
          (false-if-exception (waitpid pid)))
        (apply throw key args)))))

(define (marionette-eval exp marionette)
  "Evaluate EXP in MARIONETTE's backdoor REPL.  Return the result."
  (match marionette
    (($ <marionette> command pid monitor (= force repl))
     (write exp repl)
     (newline repl)
     (with-exception-handler
         (lambda (exn)
           (simple-format
            (current-error-port)
            "error reading marionette response: ~A
  remaining response: ~A\n"
            exn
            (get-line repl))
           (raise-exception exn))
       (lambda ()
         (read repl))
       #:unwind? #t))))

(define* (wait-for-file file marionette
                        #:key (timeout 10) (read 'read))
  "Wait until FILE exists in MARIONETTE; READ its content and return it.  If
FILE has not shown up after TIMEOUT seconds, raise an error."
  (match (marionette-eval
          `(let loop ((i ,timeout))
             (cond ((file-exists? ,file)
                    (cons 'success
                          (let ((content
                                 (call-with-input-file ,file ,read)))
                            (if (eof-object? content)
                                ;; #<eof> can't be read, so convert to the
                                ;; empty string
                                ""
                                content))))
                   ((or (not i) (> i 0))
                    (sleep 1)
                    (loop (and i (- i 1))))
                   (else
                    'failure)))
          marionette)
    (('success . result)
     result)
    ('failure
     (error "file didn't show up" file))))

(define* (wait-for-tcp-port port marionette
                            #:key
                            (timeout 20)
                            (peek? #f)
                            (address `(make-socket-address AF_INET
                                                           INADDR_LOOPBACK
                                                           ,port)))
  "Wait for up to TIMEOUT seconds for PORT to accept connections in
MARIONETTE.  ADDRESS must be an expression that returns a socket address,
typically a call to 'make-socket-address'.  When PEEK? is true, attempt to
read a byte from the socket upon connection; retry if that gives the
end-of-file object.

Raise an error on failure."
  ;; Note: The 'connect' loop has to run within the guest because, when we
  ;; forward ports to the host, connecting to the host never raises
  ;; ECONNREFUSED.
  (match (marionette-eval
          `(let* ((address ,address))
             (define (open-socket)
               (socket (sockaddr:fam address) SOCK_STREAM 0))

             (let loop ((sock (open-socket))
                        (i 0))
               (catch 'system-error
                 (lambda ()
                   (connect sock address)
                   (when ,peek?
                     (let ((byte ((@ (ice-9 binary-ports) lookahead-u8)
                                  sock)))
                       (when (eof-object? byte)
                         (close-port sock)
                         (throw 'system-error
                                "wait-for-tcp-port" "~A"
                                (list (strerror ECONNRESET))
                                (list ECONNRESET)))))
                   (close-port sock)
                   'success)
                 (lambda args
                   (if (or (not ,timeout) (< i ,timeout))
                       (begin
                         (sleep 1)
                         (loop (if (port-closed? sock)
                                   (open-socket)
                                   sock)
                               (+ 1 i)))
                       (list 'failure address))))))
          marionette)
    ('success #t)
    (('failure address)
     (error "nobody's listening on port"
            (list (inet-ntop (sockaddr:fam address) (sockaddr:addr address))
                  (sockaddr:port address))))))

(define* (wait-for-unix-socket file-name marionette
                                #:key (timeout 20))
  "Wait for up to TIMEOUT seconds for FILE-NAME, a Unix domain socket, to
accept connections in MARIONETTE.  Raise an error on failure."
  (match (marionette-eval
          `(begin
             (let ((sock (socket PF_UNIX SOCK_STREAM 0)))
               (let loop ((i 0))
                 (catch 'system-error
                   (lambda ()
                     (connect sock AF_UNIX ,file-name)
                     (close-port sock)
                     'success)
                   (lambda args
                     (if (or (not ,timeout) (< i ,timeout))
                         (begin
                           (sleep 1)
                           (loop (+ 1 i)))
                         'failure))))))
          marionette)
    ('success #t)
    ('failure
     (error "nobody's listening on unix domain socket" file-name))))

(define* (marionette-control command marionette #:key deadline)
  "Run COMMAND in the QEMU monitor of MARIONETTE.  COMMAND is a string such as
\"sendkey ctrl-alt-f1\" or \"screendump foo.ppm\"
(info \"(QEMU) QEMU Monitor\").  When DEADLINE is true, do not wait for the
monitor prompt beyond that absolute internal-time deadline."
  (match marionette
    (($ <marionette> _ _ monitor)
     (display command monitor)
     (newline monitor)
     ;; The "quit" command terminates QEMU immediately, with no output.
     (unless (string=? command "quit")
       (wait-for-monitor-prompt monitor #:deadline deadline)))))

(define %default-ocrad-arguments
  '("--invert" "--scale=10"))

(define* (invoke-ocrad-ocr image #:key (ocrad "ocrad")
                           (ocr-arguments %default-ocrad-arguments))
  "Invoke the OCRAD command on image, and return the recognized text."
  (let* ((command (string-join `(,ocrad ,@ocr-arguments ,image)))
         (pipe (open-input-pipe command))
         (text (get-string-all pipe)))
    (unless (zero? (close-pipe pipe))
      (error "'ocrad' failed" ocrad))
    text))

(define* (invoke-tesseract-ocr image #:key (tesseract "tesseract")
                               (ocr-arguments '()))
  "Invoke the TESSERACT command on IMAGE, and return the recognized text."
  (let* ((output-basename (tmpnam))
         (output-basename* (string-append output-basename ".txt"))
         (arguments (cons* image output-basename ocr-arguments)))
    (dynamic-wind
      (const #t)
      (lambda ()
        (let ((exit-val (status:exit-val
                         (apply system* tesseract arguments))))
          (unless (zero? exit-val)
            (error "'tesseract' failed" tesseract))
          (call-with-input-file output-basename* get-string-all)))
      (lambda ()
        (false-if-exception (delete-file output-basename))
        (false-if-exception (delete-file output-basename*))))))

(define* (marionette-screen-text marionette #:key (ocr "ocrad")
                                 ocr-arguments)
  "Take a screenshot of MARIONETTE, perform optical character
recognition (OCR), and return the text read from the screen as a string, along
the screen dump image used.  Do this by invoking OCR, which should be the file
name of GNU Ocrad's@command{ocrad} or Tesseract OCR's @command{tesseract}
command.  The screen dump image returned as the second value should be deleted
if it is not needed."
  (define image (string-append (tmpnam) ".ppm"))
  ;; Use the QEMU Monitor to save an image of the screen to the host.
  (marionette-control (string-append "screendump " image) marionette)
  ;; Process it via the OCR.
  (cond
   ((string-contains ocr "ocrad")
    (values (invoke-ocrad-ocr image
                              #:ocrad ocr
                              #:ocr-arguments
                              (or ocr-arguments %default-ocrad-arguments))
            image))
   ((string-contains ocr "tesseract")
    (values (invoke-tesseract-ocr image
                                  #:tesseract ocr
                                  #:ocr-arguments (or ocr-arguments '()))
            image))
   (else (error "unsupported ocr command"))))

(define* (wait-for-screen-text marionette predicate
                               #:key
                               (ocr "ocrad")
                               ocr-arguments
                               (timeout 30)
                               pre-action
                               post-action)
  "Wait until the screen text on MARIONETTE matches PREDICATE.  When TIMEOUT is
true, raise an error if it is exceeded.  The error contains the recognized
text along the preserved file name of the screen dump, which is relative to
the current working directory.  If PRE-ACTION is provided, it should be a
thunk to call before each OCR attempt.  Likewise for POST-ACTION, except it
runs at the end of a successful OCR."
  (define start
    (current-wall-time))

  (define end
    (and timeout (+ start timeout)))

  (let loop ((last-text #f)
             (last-screendump #f))
    (if (and end
             (> (current-wall-time)
                end))
        (let ((screendump-backup (string-drop last-screendump 5)))
          ;; Move the file from /tmp/fileXXXXXX.pmm to the current working
          ;; directory, so that it is preserved in the test derivation output.
          (copy-file last-screendump screendump-backup)
          (delete-file last-screendump)
          (error "'wait-for-screen-text' timeout"
                 'ocr-text: last-text
                 'screendump: screendump-backup))
        (let* ((_ (and (procedure? pre-action) (pre-action)))
               (text screendump
                     (marionette-screen-text marionette
                                             #:ocr ocr
                                             #:ocr-arguments ocr-arguments))
               (_ (and (procedure? post-action) (post-action)))
               (result (predicate text)))
          (cond (result
                 (delete-file screendump)
                 result)
                (else
                 (sleep 1)
                 (loop text screendump)))))))

(define %qwerty-us-keystrokes
  ;; Maps "special" characters to their keystrokes.    FIXME _ | &
  '((#\newline . "ret")
    (#\space . "spc")
    (#\- . "minus")
    (#\+ . "shift-equal")
    (#\* . "shift-8")
    (#\= . "equal")
    (#\? . "shift-slash")
    (#\[ . "bracket_left")
    (#\] . "bracket_right")
    (#\{ . "shift-bracket_left")
    (#\} . "shift-bracket_right")
    (#\( . "shift-9")
    (#\) . "shift-0")
    (#\/ . "slash")
    (#\< . "shift-comma")
    (#\> . "shift-dot")
    (#\. . "dot")
    (#\, . "comma")
    (#\: . "shift-semicolon")
    (#\; . "semicolon")
    (#\' . "apostrophe")
    (#\! . "shift-1")
    (#\" . "shift-apostrophe")
    (#\` . "grave_accent")
    (#\bs . "backspace")
    (#\tab . "tab")))

(define (character->keystroke chr keystrokes)
  "Return the keystroke for CHR according to the keyboard layout defined by
KEYSTROKES."
  (if (char-set-contains? char-set:upper-case chr)
      (string-append "shift-" (string (char-downcase chr)))
      (or (assoc-ref keystrokes chr)
          (string chr))))

(define* (string->keystroke-commands str
                                     #:optional
                                     (keystrokes
                                      %qwerty-us-keystrokes))
  "Return a list of QEMU monitor commands to send the keystrokes corresponding
to STR.  KEYSTROKES is an alist specifying a mapping from characters to
keystrokes."
  (string-fold-right (lambda (chr result)
                       (cons (string-append
                              "sendkey "
                              (character->keystroke chr keystrokes))
                             result))
                     '()
                     str))

(define* (marionette-type str marionette
                          #:key (keystrokes %qwerty-us-keystrokes))
  "Type STR on MARIONETTE's keyboard, using the KEYSTROKES alist to map characters
to actual keystrokes."
  (for-each (cut marionette-control <> marionette)
            (string->keystroke-commands str keystrokes)))


;;;
;;; Test helper.
;;;

(define* (call-with-marionette-system-test command proc
                                            #:key
                                            (timeout 600)
                                            (diagnostic-timeout 300)
                                            output
                                            (screendump "last-screen.ppm")
                                            (on-failure (const #t)))
  "Start COMMAND as a marionette and call PROC with it.

TIMEOUT is one deadline for VM startup and the complete test story; a false
value disables it.  DIAGNOSTIC-TIMEOUT bounds post-mortem collection after a
failure.  Save the final display in SCREENDUMP under OUTPUT.  ON-FAILURE is
called after QEMU has stopped, including when TIMEOUT expires.

The Guix daemon starts a sandboxed derivation as PID 1 in a fresh PID
namespace (see 'nix/libstore/build.cc').  Linux protects a namespace's PID 1
from signals whose disposition is the default action, so an alarm with
SIGALRM's default terminating action cannot enforce this deadline.  Keep the
builder as a supervisor instead: PROC runs in a non-PID-1 worker while the
builder retains QEMU's PID and monitor connection.  Thus the builder can kill
a wedged worker, capture the display, stop QEMU, and collect diagnostics."
  (define marionette #f)
  (define test-deadline
    (and timeout (deadline-after timeout)))

  (define (bounded-deadline deadline seconds)
    (let ((candidate (deadline-after seconds)))
      (if deadline
          (min deadline candidate)
          candidate)))

  (define (terminate-process-group pid)
    ;; SETPGID is done in both parent and child to avoid a race between the
    ;; child starting work and the parent assigning its process group.  Per
    ;; kill(2), a negative PID addresses the corresponding process group.
    (false-if-exception (kill (- pid)
                              SIGKILL))
    (false-if-exception (kill pid SIGKILL))
    (false-if-exception (waitpid pid)))

  (define (run-in-child stage thunk deadline timeout-handler)
    "Run THUNK in a non-PID-1 process group and return its boolean result."
    (match (pipe)
      ((input . output-port)
       ;; SRFI-64 keeps a separate buffered log port.  Flush every output port
       ;; so a worker or diagnostic child cannot replay PID 1's buffered test
       ;; header when it exits.
       (flush-all-ports)
       (match (primitive-fork)
         (0
          (false-if-exception (setpgid 0 0))
          (close-port input)
          (let ((result
                 (catch #t
                   (lambda ()
                     (if (thunk) 'success 'failure))
                   (lambda (key . args)
                     (print-exception (current-error-port)
                                      (stack-ref (make-stack #t) 1)
                                      key args)
                     (force-output (current-error-port))
                     'failure))))
            (write result output-port)
            (newline output-port)
            (force-output output-port)
            (close-port output-port)
            (primitive-exit 0)))
         (pid
          (false-if-exception (setpgid pid pid))
          (close-port output-port)
          (if (wait-for-port input deadline)
              (let ((result (read input)))
                (close-port input)
                (false-if-exception (waitpid pid))
                (eq? result 'success))
              (begin
                (close-port input)
                (terminate-process-group pid)
                (timeout-handler stage))))))))

  (define (run-test-worker)
    (run-in-child
     "complete test story"
     (lambda ()
       (dynamic-wind
         (const #t)
         (lambda () (proc marionette))
         (lambda ()
           ;; When PROC returns or raises, its REPL request has completed and
           ;; the connection is synchronized.  Flush the guest file systems
           ;; before PID 1 stops QEMU, so post-mortem image extraction sees
           ;; the result and daemon logs.  A worker killed at the overall
           ;; deadline cannot safely use the possibly wedged guest REPL.
           (marionette-eval '(sync)
                            marionette))))
     test-deadline
     throw-system-test-timeout))

  (define (run-diagnostic stage thunk deadline)
    (run-in-child
     stage thunk deadline
     (lambda (stage)
       (format (current-error-port)
               "timed out while collecting system-test diagnostic: ~a~%"
               stage)
       #f)))

  (define (take-screendump deadline)
    (when (and marionette output screendump)
      (marionette-control
       (string-append "screendump " output "/" screendump)
       marionette
       #:deadline deadline))
    #t)

  (define (wait-for-qemu deadline)
    (let loop ()
      (match (waitpid (marionette-pid marionette)
                      WNOHANG)
        ((0 . _)
         (if (or (not deadline)
                 (> (deadline-remaining deadline) 0))
             (begin
               (usleep 100000)
               (loop))
             #f))
        ((_ . _)
         #t))))

  (define (stop-marionette deadline)
    (when marionette
      (false-if-exception (marionette-control "quit" marionette))
      (let ((stopped? (false-if-exception (wait-for-qemu deadline))))
        (unless stopped?
          (false-if-exception (kill (marionette-pid marionette)
                                    SIGKILL))
          (false-if-exception (waitpid (marionette-pid marionette))))
        (set! marionette #f)
        stopped?)))

  (define (run-callback callback)
    (catch #t
      callback
      (lambda (key . args)
        (format (current-error-port)
                "error while collecting system-test diagnostics: ~s ~s~%"
                key args))))

  (define (collect-failure-diagnostics)
    (let ((deadline (and diagnostic-timeout
                         (deadline-after diagnostic-timeout))))
      (when marionette
        ;; The post-mortem deadline is 300 seconds by default.  Give the
        ;; screendump and QEMU shutdown at most 10 seconds each, leaving the
        ;; remainder for extracting the guest's persistent image.
        (run-diagnostic
         "QEMU screendump"
         (lambda ()
           (take-screendump
            (bounded-deadline deadline 10)))
         (bounded-deadline deadline 10))
        (unless (stop-marionette (bounded-deadline deadline 10))
          (format (current-error-port)
                  "QEMU did not stop cleanly; killed it~%")))
      (run-diagnostic "post-mortem extraction"
                      (lambda () (run-callback on-failure))
                      deadline)))

  (catch #t
    (lambda ()
      (set! marionette
            (make-marionette command
                             #:timeout #f
                             #:deadline test-deadline))
      (let ((result (run-test-worker)))
        (if result
            (begin
              (take-screendump test-deadline)
              (unless (stop-marionette test-deadline)
                (throw-system-test-timeout "stopping QEMU"))
              #t)
            (begin
              (collect-failure-diagnostics)
              #f))))
    (lambda (key . args)
      (if (eq? key 'marionette-system-test-timeout)
          (format (current-error-port)
                  "marionette system test timed out after ~a seconds (~a)~%"
                  timeout
                  (match args
                    (() "unknown stage")
                    ((stage . _)
                     stage)))
          (print-exception (current-error-port)
                           (stack-ref (make-stack #t) 1)
                           key args))
      (collect-failure-diagnostics)
      #f)))

(define* (extract-ext4-image-paths image paths output
                                   #:key qemu-img parted dd debugfs fakeroot)
  "Extract PATHS from the first ext4 partition in qcow2 IMAGE into OUTPUT.

IMAGE is expected to be the writable copy-on-write image produced by a
non-volatile <virtual-machine>.  QEMU-IMG, PARTED, DD, DEBUGFS, and FAKEROOT
name the host tools used for post-mortem extraction.  FAKEROOT lets DEBUGFS
restore root-owned guest files when the system-test builder is unprivileged.
This procedure is best effort: missing guest paths are reported by debugfs
while remaining paths are still attempted."
  (define temporary-directory
    (or (getenv "TMPDIR") "/tmp"))
  (define raw-image
    (string-append temporary-directory "/marionette-post-mortem.raw"))
  (define root-image
    (string-append temporary-directory
                   "/marionette-post-mortem-root.ext4"))

  (define (mkdir-p* directory)
    (unless (file-exists? directory)
      (mkdir-p* (dirname directory))
      (mkdir directory)))

  (define (command-output program . arguments)
    (let* ((port (apply open-pipe* OPEN_READ program arguments))
           (output (get-string-all port))
           (status (close-pipe port)))
      (unless (zero? status)
        (error "command failed" program arguments status))
      output))

  (define (byte-count field)
    (string->number
     (if (string-suffix? "B" field)
         (string-drop-right field 1)
         field)))

  (define (make-readable directory)
    ;; DEBUGFS preserves guest modes such as 0640.  The unprivileged builder
    ;; owns the extracted files in reality even when FAKEROOT records guest
    ;; ownership, so make the failed derivation output inspectable before the
    ;; daemon exposes it to the developer.
    (file-system-fold
     (const #t)
     (lambda (file stat result)                  ;leaf
       (unless (eq? 'symlink (stat:type stat))
         (chmod file (logior #o444 (stat:perms stat))))
       result)
     (lambda (directory stat result)             ;down
       (chmod directory (logior #o555 (stat:perms stat)))
       result)
     (lambda (_directory _stat result)           ;up
       result)
     (lambda (_file _stat result)                ;skip
       result)
     (lambda (file stat errno result)            ;error
       (format (current-error-port)
               "failed to make diagnostic path readable: ~a: ~a~%"
               file (strerror errno))
       result)
     #t
     directory
     lstat))

  (false-if-exception (delete-file raw-image))
  (false-if-exception (delete-file root-image))
  (mkdir-p* output)

  (unless (zero? (system* qemu-img "convert" "-f" "qcow2" "-O" "raw"
                          image raw-image))
    (error "failed to convert VM image" image))

  (let* ((table (command-output parted "-m" "-s" raw-image
                                "unit" "B" "print"))
         (partition
          (find (lambda (line)
                  (string-prefix? "1:" line))
                (string-tokenize table
                                 (char-set-complement
                                  (char-set #\newline)))))
         (fields (and partition (string-split partition #\:)))
         (start (and fields (byte-count (list-ref fields 1))))
         (end (and fields (byte-count (list-ref fields 2))))
         (size (and start end (+ 1 (- end start)))))
    (unless size
      (error "failed to find first VM image partition" image table))
    (unless
        (zero?
         (system* dd
                  (string-append "if=" raw-image)
                  (string-append "of=" root-image)
                  "bs=4M"
                  (string-append "skip=" (number->string start))
                  (string-append "count=" (number->string size))
                  "iflag=skip_bytes,count_bytes"
                  "status=none"))
      (error "failed to extract VM root partition" image)))

  (for-each
   (lambda (path)
     (let ((target (string-append output "/" (basename path))))
       (mkdir-p* target)
       (apply system*
              (append
               (if fakeroot (list fakeroot) '())
               (list debugfs "-R"
                     (string-append "rdump " path " " target)
                     root-image)))))
   paths)

  (make-readable output)
  (false-if-exception (delete-file raw-image))
  (false-if-exception (delete-file root-image))
  #t)

(define* (system-test-runner #:optional log-directory)
  "Return a SRFI-64 test runner that calls 'exit' upon 'test-end'.  When
LOG-DIRECTORY is specified, create log file within it."
  (let ((runner  (test-runner-simple)))
    ;; Log to a file under LOG-DIRECTORY.
    (test-runner-on-group-begin! runner
      (let ((on-begin (test-runner-on-group-begin runner)))
        (lambda (runner suite-name count)
          (when log-directory
            (catch 'system-error
              (lambda ()
                (mkdir log-directory))
              (lambda args
                (unless (= (system-error-errno args) EEXIST)
                  (apply throw args))))
            (set! test-log-to-file
                  (string-append log-directory "/" suite-name ".log")))
          (on-begin runner suite-name count))))

    ;; The default behavior on 'test-end' is to only write a line if the test
    ;; failed.  Arrange to also write a line on success.
    (test-runner-on-test-end! runner
      (let ((on-end (test-runner-on-test-end runner)))
        (lambda (runner)
          (let* ((kind      (test-result-ref runner 'result-kind))
                 (results   (test-result-alist runner))
                 (test-name (assq-ref results 'test-name)))
            (unless (memq kind '(fail xpass))
              (format (current-output-port) "~a: ~a~%"
                      (string-upcase (symbol->string kind))
                      test-name)))

          (on-end runner))))

    ;; On 'test-end', display test results and exit with zero if and only if
    ;; there were no test failures.
    (test-runner-on-final! runner
      (lambda (runner)
        (let ((success? (= (test-runner-fail-count runner) 0)))
          (test-on-final-simple runner)

          (when (not success?)
            (let* ((log-port (test-runner-aux-value runner))
                   (log-file (port-filename log-port)))
              (format (current-error-port)
                      "\nTests failed, dumping log file '~a'.\n\n"
                      log-file)

              ;; At this point LOG-PORT is not closed yet; flush it.
              (force-output log-port)

              ;; Brute force to avoid dependency on (guix build utils) for
              ;; 'dump-port'.
              (let ((content (call-with-input-file log-file
                               get-bytevector-all)))
                (put-bytevector (current-error-port) content))))

          (exit success?))))
    runner))

(define* (qemu-command #:optional (system %host-type))
  "Return the default name of the QEMU command for SYSTEM."
  (let ((cpu (substring system 0
                        (string-index system #\-))))
    (string-append "qemu-system-"
                   (cond
                    ((string-match "^i[3456]86$" cpu) "i386")
                    ((string-match "armhf" cpu) "arm")
                    (else cpu)))))

;;; marionette.scm ends here
