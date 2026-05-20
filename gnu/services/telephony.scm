;;; GNU Guix --- Functional package management for GNU
;;; Copyright © 2017 nee  <nee-git@hidamari.blue>
;;; Copyright © 2021, 2022 Maxim Cournoyer <maxim@guixotic.coop>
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

(define-module (gnu services telephony)
  #:use-module ((gnu build jami-service) #:select (account-fingerprint?))
  #:use-module ((gnu services) #:hide (delete))
  #:use-module (gnu services configuration)
  #:use-module (gnu services shepherd)
  #:use-module (gnu system shadow)
  #:use-module (gnu packages admin)
  #:use-module (gnu packages nss)
  #:use-module (gnu packages glib)
  #:use-module (gnu packages guile-xyz)
  #:use-module (gnu packages jami)
  #:use-module (gnu packages telephony)
  #:use-module (guix deprecation)
  #:use-module (guix records)
  #:use-module (guix modules)
  #:use-module (guix packages)
  #:use-module (guix gexp)
  #:autoload   (guix least-authority) (least-authority-wrapper)
  #:autoload   (gnu system file-systems) (file-system-mapping)
  #:autoload   (gnu build linux-container) (%namespaces)
  #:use-module (srfi srfi-1)
  #:use-module (srfi srfi-2)
  #:use-module (srfi srfi-26)
  #:use-module (srfi srfi-171)
  #:use-module (ice-9 format)
  #:use-module (ice-9 match)
  #:export (jami-account
            jami-account-archive
            jami-account-allowed-contacts
            jami-account-moderators
            jami-account-rendezvous-point?
            jami-account-discovery?
            jami-account-bootstrap-uri
            jami-account-name-server-uri

            jami-configuration
            jami-configuration-libjami
            jami-configuration-dbus
            jami-configuration-enable-logging?
            jami-configuration-debug?
            jami-configuration-auto-answer?
            jami-configuration-accounts

            jami-service-type

            mumble-server-configuration
            make-mumble-server-configuration
            mumble-server-configuration?
            mumble-server-configuration-package
            mumble-server-configuration-user
            mumble-server-configuration-group
            mumble-server-configuration-port
            mumble-server-configuration-welcome-text
            mumble-server-configuration-server-password
            mumble-server-configuration-max-users
            mumble-server-configuration-max-user-bandwidth
            mumble-server-configuration-database-file
            mumble-server-configuration-log-file
            mumble-server-configuration-pid-file
            mumble-server-configuration-autoban-attempts
            mumble-server-configuration-autoban-timeframe
            mumble-server-configuration-autoban-time
            mumble-server-configuration-opus-threshold
            mumble-server-configuration-channel-nesting-limit
            mumble-server-configuration-channelname-regex
            mumble-server-configuration-username-regex
            mumble-server-configuration-text-message-length
            mumble-server-configuration-image-message-length
            mumble-server-configuration-cert-required?
            mumble-server-configuration-remember-channel?
            mumble-server-configuration-allow-html?
            mumble-server-configuration-allow-ping?
            mumble-server-configuration-bonjour?
            mumble-server-configuration-send-version?
            mumble-server-configuration-log-days
            mumble-server-configuration-obfuscate-ips?
            mumble-server-configuration-ssl-cert
            mumble-server-configuration-ssl-key
            mumble-server-configuration-ssl-dh-params
            mumble-server-configuration-ssl-ciphers
            mumble-server-configuration-public-registration
            mumble-server-configuration-file

            mumble-server-public-registration-configuration
            make-mumble-server-public-registration-configuration
            mumble-server-public-registration-configuration?
            mumble-server-public-registration-configuration-name
            mumble-server-public-registration-configuration-url
            mumble-server-public-registration-configuration-password
            mumble-server-public-registration-configuration-hostname

            mumble-server-service-type

            turnserver-lt-cred-mech
            turnserver-lt-cred-mech?
            turnserver-lt-cred-mech-user

            turnserver-auth-secret
            turnserver-auth-secret?
            turnserver-auth-secret-static-auth-secret

            turnserver-configuration
            turnserver-configuration?
            turnserver-configuration-coturn
            turnserver-configuration-user
            turnserver-configuration-group
            turnserver-configuration-listening-device
            turnserver-configuration-listening-port
            turnserver-configuration-tls-listening-port
            turnserver-configuration-alt-listening-port
            turnserver-configuration-alt-tls-listening-port
            turnserver-configuration-tcp-proxy-port
            turnserver-configuration-listening-ip
            turnserver-configuration-aux-server
            turnserver-configuration-udp-self-balance
            turnserver-configuration-relay-device
            turnserver-configuration-relay-ip
            turnserver-configuration-external-ip
            turnserver-configuration-relay-threads
            turnserver-configuration-cpus
            turnserver-configuration-min-port
            turnserver-configuration-max-port
            turnserver-configuration-sock-buf-size
            turnserver-configuration-verbose
            turnserver-configuration-fingerprint
            turnserver-configuration-prometheus
            turnserver-configuration-prometheus-username-labels
            turnserver-configuration-prometheus-port
            turnserver-configuration-server-name
            turnserver-configuration-oauth
            turnserver-configuration-userdb
            turnserver-configuration-psql-userdb
            turnserver-configuration-mysql-userdb
            turnserver-configuration-secret-key-file
            turnserver-configuration-mongo-userdb
            turnserver-configuration-redis-userdb
            turnserver-configuration-redis-statsdb
            turnserver-configuration-realm
            turnserver-configuration-check-origin-consistency
            turnserver-configuration-user-quota
            turnserver-configuration-total-quota
            turnserver-configuration-max-bps
            turnserver-configuration-bps-capacity
            turnserver-configuration-no-udp
            turnserver-configuration-no-tcp
            turnserver-configuration-no-tls
            turnserver-configuration-no-dtls
            turnserver-configuration-no-udp-relay
            turnserver-configuration-no-tcp-relay
            turnserver-configuration-stale-nonce
            turnserver-configuration-max-allocate-lifetime
            turnserver-configuration-channel-lifetime
            turnserver-configuration-permission-lifetime
            turnserver-configuration-cert
            turnserver-configuration-pkey
            turnserver-configuration-raw-public-keys
            turnserver-configuration-pkey-pwd
            turnserver-configuration-cipher-list
            turnserver-configuration-CA-file
            turnserver-configuration-ec-curve-name
            turnserver-configuration-dh566
            turnserver-configuration-dh1066
            turnserver-configuration-dh-file
            turnserver-configuration-no-stdout-log
            turnserver-configuration-log-file
            turnserver-configuration-syslog-facility
            turnserver-configuration-simple-log
            turnserver-configuration-new-log-timestamp
            turnserver-configuration-new-log-timestamp-format
            turnserver-configuration-log-binding
            turnserver-configuration-alternate-server
            turnserver-configuration-tls-alternate-server
            turnserver-configuration-stun-only
            turnserver-configuration-no-software-attribute
            turnserver-configuration-no-stun
            turnserver-configuration-rest-api-separator
            turnserver-configuration-allow-loopback-peers
            turnserver-configuration-no-multicast-peers
            turnserver-configuration-max-allocate-timeout
            turnserver-configuration-denied-peer-ip
            turnserver-configuration-allowed-peer-ip
            turnserver-configuration-pidfile
            turnserver-configuration-secure-stun
            turnserver-configuration-mobility
            turnserver-configuration-allocation-default-address-family
            turnserver-configuration-cli
            turnserver-configuration-cli-ip
            turnserver-configuration-cli-port
            turnserver-configuration-cli-password
            turnserver-configuration-web-admin
            turnserver-configuration-web-admin-ip
            turnserver-configuration-web-admin-port
            turnserver-configuration-web-admin-listen-on-workers
            turnserver-configuration-acme-redirect
            turnserver-configuration-server-relay
            turnserver-configuration-cli-max-output-sessions
            turnserver-configuration-rfc5780
            turnserver-configuration-stun-backward-compatibility
            turnserver-configuration-respond-http-unsupported
            turnserver-configuration-include-reason-string

            coturn-service-type))

(define (port? x)
  (and (number? x)
       (and (>= x 0) (<= x 65535))))

(define list-of-ports?
  (list-of port?))

(define-maybe number)
(define-maybe port)
(define-maybe list-of-ports)


;;;
;;; Jami daemon.
;;;

;;; XXX: Passing a computed-file object as the account is used for tests.
(define (string-or-computed-file? val)
  (or (string? val)
      (computed-file? val)))

(define account-fingerprint-list?
  (list-of account-fingerprint?))

(define-maybe list-of-strings)

(define-maybe/no-serialization account-fingerprint-list)

(define-maybe boolean)

(define-maybe string)

;;; The following serializers are used to derive an account details alist from
;;; a <jami-account> record.
(define (serialize-list-of-strings _ val)
  (string-join val ";"))

(define (serialize-boolean _ val)
  (format #f "~:[false~;true~]" val))

(define (serialize-string _ val)
  val)

;;; Note: Serialization is used to produce an account details alist that can
;;; be passed to the SET-ACCOUNT-DETAILS procedure.  Fields that do not map to
;;; a Jami account 'detail' should have their serialization disabled via the
;;; 'empty-serializer' procedure.
(define-configuration jami-account
  (archive
   (string-or-computed-file)
   "The account archive (backup) file name of the account.  This is used to
provision the account when the service starts.  The account archive should
@emph{not} be encrypted.  It is highly recommended to make it readable only to
the @samp{root} user (i.e., not in the store), to guard against leaking the
secret key material of the Jami account it contains."
   empty-serializer)
  (allowed-contacts
   maybe-account-fingerprint-list
   "The list of allowed contacts for the account, entered as their 40
characters long fingerprint.  Messages or calls from accounts not in that list
will be rejected.  When unspecified, the configuration of the account archive
is used as-is with respect to contacts and public inbound calls/messaging
allowance, which typically defaults to allow any contact to communicate with
the account."
   empty-serializer)
  (moderators
   maybe-account-fingerprint-list
   "The list of contacts that should have moderation privileges (to ban, mute,
etc. other users) in rendezvous conferences, entered as their 40 characters
long fingerprint.  When unspecified, the configuration of the account archive
is used as-is with respect to moderation, which typically defaults to allow
anyone to moderate."
   empty-serializer)
  ;; The serializable fields below are to be set with set-account-details.
  (rendezvous-point?
   maybe-boolean
   "Whether the account should operate in the rendezvous mode.  In this mode,
all the incoming audio/video calls are mixed into a conference.  When left
unspecified, the value from the account archive prevails.")
  (peer-discovery?
   maybe-boolean
   "Whether peer discovery should be enabled.  Peer discovery is used to
discover other OpenDHT nodes on the local network, which can be useful to
maintain communication between devices on such network even when the
connection to the the Internet has been lost.  When left unspecified, the
value from the account archive prevails.")
  (bootstrap-hostnames
   maybe-list-of-strings
   "A list of hostnames or IPs pointing to OpenDHT nodes, that should be used
to initially join the OpenDHT network.  When left unspecified, the value from
the account archive prevails.")
  (name-server-uri
   maybe-string
   "The URI of the name server to use, that can be used to retrieve the
account fingerprint for a registered username."))

(define (jami-account->alist jami-account-object)
  "Serialize the JAMI-ACCOUNT object as an alist suitable to be passed to
SET-ACCOUNT-DETAILS."
  (define (field-name->account-detail name)
    (match name
      ('rendezvous-point? "Account.rendezVous")
      ('peer-discovery? "Account.peerDiscovery")
      ('bootstrap-hostnames "Account.hostname")
      ('name-server-uri "RingNS.uri")))

  (define jami-account-transducer
    (compose (tremove empty-serializer?)
             (tfilter-maybe-value jami-account-object)
             (tmap (lambda (field)
                     (let* ((name (field-name->account-detail
                                   (configuration-field-name field)))
                            (value ((configuration-field-serializer field)
                                    name ((configuration-field-getter field)
                                          jami-account-object))))
                       (cons name value))))))

  (list-transduce jami-account-transducer rcons jami-account-fields))

(define jami-account-list?
  (list-of jami-account?))

(define-maybe/no-serialization jami-account-list)

(define-configuration/no-serialization jami-configuration
  (libjami
   (file-like libjami)
   "The Jami daemon package to use.")
  (dbus
   (file-like dbus-for-jami)
   "The D-Bus package to use to start the required D-Bus session.")
  (nss-certs
   (file-like nss-certs)
   "The nss-certs package to use to provide TLS certificates.")
  (enable-logging?
   (boolean #t)
   "Whether to enable logging to @file{/var/log/jami.log}.")
  (debug?
   (boolean #f)
   "Whether to enable debug level messages.")
  (auto-answer?
   (boolean #f)
   "Whether to force automatic answer to incoming calls.")
  (accounts
   maybe-jami-account-list
   "A list of Jami accounts to be (re-)provisioned every time the Jami daemon
service starts.  When providing this field, the account directories under
@file{/var/lib/jami/} are recreated every time the service starts, ensuring a
consistent state."))

(define %jami-accounts
  (list (user-group (name "jami") (system? #t))
        (user-account
         (name "jami")
         (group "jami")
         (system? #t)
         (comment "Jami daemon user")
         (home-directory "/var/lib/jami"))))

(define (jami-configuration->command-line-arguments config)
  "Derive the command line arguments to used to launch the Jami daemon from
CONFIG, a <jami-configuration> object."
  (define (wrapper libjami)
    (least-authority-wrapper
     ;; XXX: 'gexp-input' is needed as the outer layer so that
     ;; 'references-file' picks the right output of LIBJAMI.
     (gexp-input (file-append (gexp-input libjami "bin") "/libexec/jamid")
                 "bin")
     #:mappings
     (list (file-system-mapping
             (source "/var/lib/jami")
             (target source)
             (writable? #t))
           (file-system-mapping
             (source "/var/log/jami.log")
             (target source)
             (writable? #t))
           (file-system-mapping
             (source "/var/run/jami")
             (target source)
             (writable? #t))
           ;; Expose TLS certificates for GnuTLS.
           (file-system-mapping
             (source (file-append nss-certs "/etc/ssl/certs"))
             (target "/etc/ssl/certs")))
     #:preserved-environment-variables
     '("DBUS_SESSION_BUS_ADDRESS" "SSL_CERT_DIR")
     #:user "jami"
     #:group "jami"
     #:namespaces (fold delq %namespaces '(net user))))

  (match-record config <jami-configuration>
                (libjami dbus debug? auto-answer?)
    `(,(wrapper libjami)
      "--persistent"                    ;stay alive after client quits
      "--console"                       ;ensure output goes to stdout/stderr
      ,@(if debug?
            (list "--debug")
            '())
      ,@(if auto-answer?
            (list "--auto-answer")
            '()))))

(define (jami-dbus-session-activation config)
  "Create a directory to hold the Jami D-Bus session socket."
  (with-imported-modules (source-module-closure '((gnu build activation)))
    #~(begin
        (use-modules (gnu build activation))
        (let ((user (getpwnam "jami")))
          (mkdir-p/perms "/var/run/jami" user #o700)
          ;; Customize the D-Bus policy to allow 'root' to access other users'
          ;; session bus.  Also modify the location of the written PID file,
          ;; from the default '/var/run/dbus/pid' location.  This file is only
          ;; honored by the 'dbus-for-jami' package variant.
          (call-with-output-file "/var/run/jami/session-local.conf"
            (lambda (port)
              (format port "\
<busconfig>
  <pidfile>/var/run/jami/pid</pidfile>
  <policy context=\"mandatory\">
    <allow user=\"root\"/>
  </policy>
</busconfig>~%")))))))

(define (jami-shepherd-services config)
  "Return a <shepherd-service> running the Jami daemon."
  (let* ((libjami (jami-configuration-libjami config))
         (nss-certs (jami-configuration-nss-certs config))
         (dbus (jami-configuration-dbus config))
         (dbus-daemon (least-authority-wrapper
                       (file-append dbus "/bin/dbus-daemon")
                       #:name "dbus-daemon"
                       #:user "jami"
                       #:group "jami"
                       #:preserved-environment-variables
                       '("XDG_DATA_DIRS")
                       #:mappings
                       (list (file-system-mapping
                              (source "/dev/log") ;for syslog
                              (target source))
                             (file-system-mapping
                              (source "/var/run/jami")
                              (target source)
                              (writable? #t))
                             (file-system-mapping
                              (source (gexp-input libjami "bin"))
                              (target source)))
                       ;; 'dbus-daemon' wants to look up users in /etc/passwd
                       ;; so run it in the global user namespace.
                       #:namespaces
                       (fold delq %namespaces '(net user))))
         (enable-logging? (jami-configuration-enable-logging? config))
         (accounts (jami-configuration-accounts config))
         (declarative-mode? (maybe-value-set? accounts)))

    (with-extensions (list guile-packrat ;used by guile-ac-d-bus
                           guile-ac-d-bus
                           ;; Fibers is needed to provide the non-blocking
                           ;; variant of the 'sleep' procedure.
                           guile-fibers)
      (with-imported-modules (source-module-closure
                              '((gnu build dbus-service)
                                (gnu build jami-service)
                                (gnu system file-systems)))

        (define list-accounts-action
          (shepherd-action
           (name 'list-accounts)
           (documentation "List the available Jami accounts.  Return the account
details alists keyed by their account username.")
           (procedure
            #~(lambda _
                ;; Print the accounts summary or long listing, according to
                ;; user-provided option.
                (let* ((usernames (get-usernames))
                       (accounts (map-in-order username->account usernames)))
                  (match accounts
                    (()                 ;empty list
                     (format #t "There is no Jami account available.~%"))
                    ((one two ...)
                     (format #t "The following Jami accounts are available:~%")
                     (for-each
                      (lambda (account)
                        (define fingerprint (assoc-ref account
                                                       "Account.username"))
                        (define human-friendly-name
                          (or (assoc-ref account
                                         "Account.registeredName")
                              (assoc-ref account
                                         "Account.displayName")
                              (assoc-ref account
                                         "Account.alias")))
                        (define disabled?
                          (and=> (assoc-ref account "Account.enable")
                                 (cut string=? "false" <>)))

                        (format #t "  - ~a~@[ (~a)~] ~:[~;[disabled]~]~%"
                                fingerprint human-friendly-name disabled?))
                      accounts)
                     (display "\n")))
                  ;; Return the account-details-list alist.
                  (map cons usernames accounts))))))

        (define list-account-details-action
          (shepherd-action
           (name 'list-account-details)
           (documentation "Display the account details of the available Jami
accounts in the @code{recutils} format.  Return the account details alists
keyed by their account username.")
           (procedure
            #~(lambda _
                (let* ((usernames (get-usernames))
                       (accounts (map-in-order username->account usernames)))
                  (for-each (lambda (account)
                              (display (account-details->recutil account))
                              (display "\n\n"))
                            accounts)
                  (map cons usernames accounts))))))

        (define list-contacts-action
          (shepherd-action
           (name 'list-contacts)
           (documentation "Display the contacts for each Jami account.  Return
an alist containing the contacts keyed by the account usernames.")
           (procedure
            #~(lambda _
                (let* ((usernames (get-usernames))
                       (contacts (map-in-order username->contacts usernames)))
                  (for-each (lambda (username contacts)
                              (format #t "Contacts for account ~a:~%"
                                      username)
                              (format #t "~{  - ~a~%~}~%" contacts))
                            usernames contacts)
                  (map cons usernames contacts))))))

        (define list-moderators-action
          (shepherd-action
           (name 'list-moderators)
           (documentation "Display the moderators for each Jami account.  Return
an alist containing the moderators keyed by the account usernames.")
           (procedure
            #~(lambda _
                (let* ((usernames (get-usernames))
                       (moderators (map-in-order username->moderators
                                                 usernames)))
                  (for-each
                   (lambda (username moderators)
                     (if (username->all-moderators? username)
                         (format #t "Anyone can moderate for account ~a~%"
                                 username)
                         (begin
                           (format #t "Moderators for account ~a:~%" username)
                           (format #t "~{  - ~a~%~}~%" moderators))))
                   usernames moderators)
                  (map cons usernames moderators))))))

        (define add-moderator-action
          (shepherd-action
           (name 'add-moderator)
           (documentation "Add a moderator for a given Jami account.  The
MODERATOR contact must be given as its 40 characters fingerprint, while the
Jami account can be provided as its registered USERNAME or fingerprint.

@example
herd add-moderator jami 1dbcb0f5f37324228235564b79f2b9737e9a008f username
@end example

Return the moderators for the account known by USERNAME.")
           (procedure
            #~(lambda (_ moderator username)
                (set-all-moderators #f username)
                (add-contact moderator username)
                (set-moderator moderator #t username)
                (username->moderators username)))))

        (define ban-contact-action
          (shepherd-action
           (name 'ban-contact)
           (documentation "Ban a contact for a given or all Jami accounts, and
clear their moderator flag.  The CONTACT must be given as its 40 characters
fingerprint, while the Jami account can be provided as its registered USERNAME
or fingerprint, or omitted.  When the account is omitted, CONTACT is banned
from all accounts.

@example
herd ban-contact jami 1dbcb0f5f37324228235564b79f2b9737e9a008f [username]
@end example")
           (procedure
            #~(lambda* (_ contact #:optional username)
                (let ((usernames (or (and=> username list)
                                     (get-usernames))))
                  (for-each (lambda (username)
                              (set-moderator contact #f username)
                              (remove-contact contact username #:ban? #t))
                            usernames))))))

        (define list-banned-contacts-action
          (shepherd-action
           (name 'list-banned-contacts)
           (documentation "List the banned contacts for each accounts.  Return
an alist of the banned contacts, keyed by the account usernames.")
           (procedure
            #~(lambda _
                (define banned-contacts
                  (let ((usernames (get-usernames)))
                    (map cons usernames
                         (map-in-order (lambda (x)
                                         (receive (_ banned)
                                             (username->contacts x)
                                           banned))
                                       usernames))))

                (for-each (match-lambda
                            ((username . banned)
                             (unless (null? banned)
                               (format #t "Banned contacts for account ~a:~%"
                                       username)
                               (format #t "~{  - ~a~%~}~%" banned))))
                          banned-contacts)
                banned-contacts))))

        (define enable-account-action
          (shepherd-action
           (name 'enable-account)
           (documentation "Enable an account.  It takes USERNAME as an argument,
either a registered username or the fingerprint of the account.")
           (procedure
            #~(lambda (_ username)
                (enable-account username)))))

        (define disable-account-action
          (shepherd-action
           (name 'disable-account)
           (documentation "Disable an account.  It takes USERNAME as an
argument, either a registered username or the fingerprint of the account.")
           (procedure
            #~(lambda (_ username)
                (disable-account username)))))

        (list (shepherd-service
               (documentation "Run a D-Bus session for the Jami daemon.")
               (provision '(jami-dbus-session))
               (modules `((gnu build dbus-service)
                          (gnu build jami-service)
                          (gnu system file-systems)
                          ,@%default-modules))
               ;; The requirement on dbus-system is to ensure other required
               ;; activation for D-Bus, such as a /etc/machine-id file.
               (requirement '(user-processes dbus-system syslogd))
               (start
                #~(lambda ()
                    (define pid
                      (fork+exec-command
                       (list #$dbus-daemon "--session"
                             "--address=unix:path=/var/run/jami/bus"
                             "--syslog-only")
                       #:environment-variables
                       ;; This is so that the cx.ring.Ring service D-Bus
                       ;; definition is found by dbus-daemon.
                       (list (string-append "XDG_DATA_DIRS="
                                            #$libjami:bin "/share"))))

                    ;; The PID file contains the "wrong" PID (the one in the
                    ;; separate PID namespace) so ignore it and return the
                    ;; value returned by 'fork+exec-command'.
                    (and (read-pid-file "/var/run/jami/pid")
                         pid)))
               (stop #~(make-kill-destructor)))

              (shepherd-service
               (documentation "Run the Jami daemon.")
               (provision '(jami))
               (actions (list list-accounts-action
                              list-account-details-action
                              list-contacts-action
                              list-moderators-action
                              add-moderator-action
                              ban-contact-action
                              list-banned-contacts-action
                              enable-account-action
                              disable-account-action))
               (requirement '(user-processes jami-dbus-session))
               (modules `((ice-9 format)
                          (ice-9 ftw)
                          (ice-9 match)
                          (ice-9 receive)
                          (srfi srfi-1)
                          (srfi srfi-26)
                          (gnu build dbus-service)
                          (gnu build jami-service)
                          (gnu system file-systems)
                          ,@%default-modules))
               (start
                #~(lambda args
                    (define (delete-file-recursively/safe file)
                      ;; Ensure we're not deleting things outside of
                      ;; /var/lib/jami.  This prevents a possible attack in case
                      ;; the daemon is compromised and an attacker gains write
                      ;; access to /var/lib/jami.
                      (let ((parent-directory (dirname file)))
                        (if (eq? 'symlink (stat:type (stat parent-directory)))
                            (error "abnormality detected; unexpected symlink found at"
                                   parent-directory)
                            (delete-file-recursively file))))

                    (when #$declarative-mode?
                      ;; Clear the Jami configuration and accounts, to enforce the
                      ;; declared state.
                      (catch #t
                        (lambda ()
                          (for-each (cut delete-file-recursively/safe <>)
                                    '("/var/lib/jami/.cache/jami"
                                      "/var/lib/jami/.config/jami"
                                      "/var/lib/jami/.local/share/jami"
                                      "/var/lib/jami/accounts")))
                        (lambda args
                          #t))
                      ;; Copy the Jami account archives from somewhere readable
                      ;; by root to a place only the jami user can read.
                      (let* ((accounts-dir "/var/lib/jami/accounts/")
                             (pwd (getpwnam "jami"))
                             (user (passwd:uid pwd))
                             (group (passwd:gid pwd)))
                        (mkdir-p accounts-dir)
                        (chown accounts-dir user group)
                        (for-each (lambda (f)
                                    (let ((dest (string-append accounts-dir
                                                               (basename f))))
                                      (copy-file f dest)
                                      (chown dest user group)))
                                  '#$(and declarative-mode?
                                          (map jami-account-archive accounts)))))

                    ;; Start the daemon.
                    (define daemon-pid
                      (fork+exec-command
                       (list #$@(jami-configuration->command-line-arguments
                                 config))
                       #:environment-variables
                       (list (string-append "DBUS_SESSION_BUS_ADDRESS="
                                            "unix:path=/var/run/jami/bus")
                             ;; Expose TLS certificates for OpenSSL.
                             "SSL_CERT_DIR=/etc/ssl/certs")
                       #:log-file #$(and enable-logging? "/var/log/jami.log")))

                    (setenv "DBUS_SESSION_BUS_ADDRESS"
                            "unix:path=/var/run/jami/bus")

                    ;; Wait until the service name has been acquired by D-Bus.
                    (with-retries 20 1 (jami-service-available?))

                    (when #$declarative-mode?
                      ;; Provision the accounts via the D-Bus API of the daemon.
                      (let* ((jami-account-archives
                              (map (cut string-append
                                        "/var/lib/jami/accounts/" <>)
                                   (scandir "/var/lib/jami/accounts/"
                                            (negate
                                             (cut member <> '("." ".."))))))
                             (usernames (map-in-order add-account
                                                      jami-account-archives)))

                        (define (archive-name->username archive)
                          (list-ref
                           usernames
                           (list-index (lambda (f)
                                         (string-suffix? (basename archive) f))
                                       jami-account-archives)))

                        (for-each
                         (lambda (archive allowed-contacts moderators
                                          account-details)
                           (let ((username (archive-name->username
                                            archive)))
                             (when (not (eq? '#$%unset-value allowed-contacts))
                               ;; Reject calls from unknown contacts.
                               (set-account-details
                                '(("DHT.PublicInCalls" . "false")) username)
                               ;; Remove all contacts.
                               (for-each (cut remove-contact <> username)
                                         (username->contacts username))
                               ;; Add allowed ones.
                               (for-each (cut add-contact <> username)
                                         allowed-contacts))
                             (when (not (eq? '#$%unset-value moderators))
                               ;; Disable the 'AllModerators' property.
                               (set-all-moderators #f username)
                               ;; Remove all moderators.
                               (for-each (cut set-moderator <> #f username)
                                         (username->moderators username))
                               ;; Add declared moderators.
                               (for-each (cut set-moderator <> #t username)
                                         moderators))
                             ;; Set the various account parameters.
                             (set-account-details account-details username)))
                         '#$(and declarative-mode?
                                 (map-in-order (cut jami-account-archive <>)
                                               accounts))
                         '#$(and declarative-mode?
                                 (map-in-order
                                  (cut jami-account-allowed-contacts <>)
                                  accounts))
                         '#$(and declarative-mode?
                                 (map-in-order (cut jami-account-moderators <>)
                                               accounts))
                         '#$(and declarative-mode?
                                 (map-in-order jami-account->alist accounts)))))

                    ;; Finally, return the PID of the daemon process.
                    daemon-pid))
               ;; XXX: jamid takes some time to terminate, and GNU Shepherd
               ;; doesn't block when calling waitpid (see:
               ;; https://issues.guix.gnu.org/57922).  Using SIGKILL instead
               ;; of SIGTERM works around that.
               (stop #~(make-kill-destructor SIGKILL))))))))

(define jami-service-type
  (service-type
   (name 'jami)
   (default-value (jami-configuration))
   (extensions
    (list (service-extension shepherd-root-service-type
                             jami-shepherd-services)
          (service-extension account-service-type
                             (const %jami-accounts))
          (service-extension activation-service-type
                             jami-dbus-session-activation)))
   (description "Run the Jami daemon (@command{jamid}).  This service is
geared toward the use case of hosting Jami rendezvous points over a headless
server.  If you use Jami on your local machine, you may prefer to setup a user
Shepherd service for it instead; this way, the daemon will be shared via your
normal user D-Bus session bus.")))


;;;
;;; Mumble server.
;;;

;; https://github.com/mumble-voip/mumble/blob/master/scripts/murmur.ini

(define-record-type* <mumble-server-configuration> mumble-server-configuration
  make-mumble-server-configuration
  mumble-server-configuration?
  (package               mumble-server-configuration-package ;file-like
                         (default mumble))
  (user                  mumble-server-configuration-user
                         (default "mumble-server"))
  (group                 mumble-server-configuration-group
                         (default "mumble-server"))
  (port                  mumble-server-configuration-port
                         (default 64738))
  (welcome-text          mumble-server-configuration-welcome-text
                         (default ""))
  (server-password       mumble-server-configuration-server-password
                         (default ""))
  (max-users             mumble-server-configuration-max-users
                         (default 100))
  (max-user-bandwidth    mumble-server-configuration-max-user-bandwidth
                         (default #f))
  (database-file         mumble-server-configuration-database-file
                         (default "/var/lib/mumble-server/db.sqlite"))
  (log-file              mumble-server-configuration-log-file
                         (default "/var/log/mumble-server/mumble-server.log"))
  (pid-file              mumble-server-configuration-pid-file
                         (default "/var/run/mumble-server/mumble-server.pid"))
  (autoban-attempts      mumble-server-configuration-autoban-attempts
                         (default 10))
  (autoban-timeframe     mumble-server-configuration-autoban-timeframe
                         (default 120))
  (autoban-time          mumble-server-configuration-autoban-time
                         (default 300))
  (opus-threshold        mumble-server-configuration-opus-threshold
                         (default 100)) ; integer percent
  (channel-nesting-limit mumble-server-configuration-channel-nesting-limit
                         (default 10))
  (channelname-regex     mumble-server-configuration-channelname-regex
                         (default #f))
  (username-regex        mumble-server-configuration-username-regex
                         (default #f))
  (text-message-length   mumble-server-configuration-text-message-length
                         (default 5000))
  (image-message-length  mumble-server-configuration-image-message-length
                         (default (* 128 1024))) ; 128 Kilobytes
  (cert-required?         mumble-server-configuration-cert-required?
                          (default #f))
  (remember-channel?     mumble-server-configuration-remember-channel?
                         (default #f))
  (allow-html?           mumble-server-configuration-allow-html?
                         (default #f))
  (allow-ping?           mumble-server-configuration-allow-ping?
                         (default #f))
  (bonjour?              mumble-server-configuration-bonjour?
                         (default #f))
  (send-version?         mumble-server-configuration-send-version?
                         (default #f))
  (log-days              mumble-server-configuration-log-days
                         (default 31))
  (obfuscate-ips?        mumble-server-obfuscate-ips?
                         (default #t))
  (ssl-cert              mumble-server-configuration-ssl-cert
                         (default #f))
  (ssl-key               mumble-server-configuration-ssl-key
                         (default #f))
  (ssl-dh-params         mumble-server-configuration-ssl-dh-params
                         (default #f))
  (ssl-ciphers           mumble-server-configuration-ssl-ciphers
                         (default #f))
  (public-registration   mumble-server-configuration-public-registration
                         (default #f))  ; <mumble-server-public-registration-configuration>
  (file                  mumble-server-configuration-file
                         (default #f)))

(define-record-type* <mumble-server-public-registration-configuration>
  mumble-server-public-registration-configuration
  make-mumble-server-public-registration-configuration
  mumble-server-public-registration-configuration?
  (name         mumble-server-public-registration-configuration-name)
  (password     mumble-server-public-registration-configuration-password)
  (url          mumble-server-public-registration-configuration-url)
  (hostname     mumble-server-public-registration-configuration-hostname
                (default #f)))

(define (flatten . lst)
  "Return a list that recursively concatenates all sub-lists of LST."
  (define (flatten1 head out)
    (if (list? head)
        (fold-right flatten1 out head)
        (cons head out)))
  (fold-right flatten1 '() lst))

(define (default-mumble-server-config config)
  (match-record
   config
   <mumble-server-configuration>
   (user port welcome-text server-password max-users max-user-bandwidth
    database-file log-file pid-file autoban-attempts autoban-timeframe
    autoban-time opus-threshold channel-nesting-limit channelname-regex
    username-regex text-message-length image-message-length cert-required?
    remember-channel? allow-html? allow-ping? bonjour? send-version?
    log-days obfuscate-ips? ssl-cert ssl-key ssl-dh-params ssl-ciphers
    public-registration)
   (apply mixed-text-file "mumble-server.ini"
          (flatten
           "welcometext=" welcome-text "\n"
           "port=" (number->string port) "\n"
           (if server-password (list "serverpassword=" server-password "\n") '())
           (if max-user-bandwidth (list "bandwidth="
                                        (number->string max-user-bandwidth) "\n")
               '())
           "users=" (number->string max-users) "\n"
           "uname=" user "\n"
           "database=" database-file "\n"
           "logfile=" log-file "\n"
           "pidfile=" pid-file "\n"
           (if autoban-attempts (list "autobanAttempts=" (number->string autoban-attempts) "\n") '())
           (if autoban-timeframe (list "autobanTimeframe=" (number->string autoban-timeframe) "\n") '())
           (if autoban-time (list "autobanTime=" (number->string autoban-time) "\n") '())
           (if opus-threshold (list "opusthreshold=" (number->string opus-threshold) "\n") '())
           (if channel-nesting-limit (list "channelnestinglimit=" (number->string channel-nesting-limit) "\n") '())
           (if channelname-regex (list "channelname=" channelname-regex "\n") '())
           (if username-regex (list "username=" username-regex "\n") '())
           (if text-message-length (list "textmessagelength=" (number->string text-message-length) "\n") '())
           (if image-message-length (list "imagemessagelength=" (number->string image-message-length) "\n") '())
           (if log-days (list "logdays=" (number->string log-days) "\n") '())
           "obfuscate=" (if obfuscate-ips? "true" "false") "\n"
           "certrequired=" (if cert-required? "true" "false") "\n"
           "rememberchannel=" (if remember-channel? "true" "false") "\n"
           "allowhtml=" (if allow-html? "true" "false") "\n"
           "allowping=" (if allow-ping? "true" "false") "\n"
           "bonjour=" (if bonjour? "true" "false") "\n"
           "sendversion=" (if send-version? "true" "false") "\n"
           (cond ((and ssl-cert ssl-key)
                  (list
                   "sslCert=" ssl-cert "\n"
                   "sslKey=" ssl-key "\n"))
                 ((or ssl-cert ssl-key)
                  (error "ssl-cert and ssl-key must both be set"
                         ssl-cert ssl-key))
                 (else '()))
           (if ssl-dh-params (list "sslDHParams=" ssl-dh-params) '())
           (if ssl-ciphers (list "sslCiphers=" ssl-ciphers) '())

           (match public-registration
             (#f '())
             (($ <mumble-server-public-registration-configuration>
                 name password url hostname)
              (if (and (or (not server-password) (string-null? server-password))
                       allow-ping?)
                  (list
                   "registerName=" name "\n"
                   "registerPassword=" password "\n"
                   "registerUrl=" url "\n"
                   (if hostname
                       (string-append "registerHostname=" hostname "\n")
                       ""))
                  (error "To publicly register your mumble-server server your server must be publicy visible
and users must be able to join without a password. To fix this set:
(allow-ping? #t)
(server-password \"\")
Or set public-registration to #f"))))))))

(define (mumble-server-activation config)
  #~(begin
      (use-modules (guix build utils))
      (let* ((log-dir (dirname #$(mumble-server-configuration-log-file config)))
             (pid-dir (dirname #$(mumble-server-configuration-pid-file config)))
             (db-dir (dirname #$(mumble-server-configuration-database-file config)))
             (user (getpwnam #$(mumble-server-configuration-user config)))
             (init-dir
              (lambda (name dir)
                (format #t "creating mumble-server ~a directory '~a'\n" name dir)
                (mkdir-p dir)
                (chown dir (passwd:uid user) (passwd:gid user))
                (chmod dir #o700)))
             (ini #$(or (mumble-server-configuration-file config)
                        (default-mumble-server-config config))))
        (init-dir "log" log-dir)
        (init-dir "pid" pid-dir)
        (init-dir "database" db-dir)

        (format #t "mumble-server: use config file: ~a~%\n" ini)
        (format #t "mumble-server: to set the SuperUser password run:
    `~a -ini ~a -readsupw`\n"
                #$(file-append (mumble-server-configuration-package config)
                               "/bin/mumble-server") ini)
        #t)))

(define mumble-server-accounts
  (match-lambda
    (($ <mumble-server-configuration> _ user group)
     (list
      (user-group
       (name group)
       (system? #t))
      (user-account
       (name user)
       (group group)
       (system? #t)
       (comment "Mumble server daemon")
       (home-directory "/var/empty")
       (shell (file-append shadow "/sbin/nologin")))))))

(define (mumble-server-shepherd-service config)
  (list (shepherd-service
         (provision '(mumble-server))
         (documentation "Run the Mumble server.")
         (requirement '(user-processes networking))
         (start #~(make-forkexec-constructor
                   '(#$(file-append (mumble-server-configuration-package config)
                                    "/bin/mumble-server")
                     "-ini"
                     #$(or (mumble-server-configuration-file config)
                           (default-mumble-server-config config)))
                   #:pid-file #$(mumble-server-configuration-pid-file config)))
         (stop #~(make-kill-destructor)))))

(define mumble-server-service-type
  (service-type (name 'mumble-server)
                (description
                 "Run the Mumble voice-over-IP (VoIP) server.")
                (extensions
                 (list (service-extension shepherd-root-service-type
                                          mumble-server-shepherd-service)
                       (service-extension activation-service-type
                                          mumble-server-activation)
                       (service-extension account-service-type
                                          mumble-server-accounts)))
                (default-value (mumble-server-configuration))))

(define-deprecated/public-alias
  murmur-configuration
  mumble-server-configuration)
(define-deprecated/public-alias
  make-murmur-configuration
  make-mumble-server-configuration)
(define-deprecated/public-alias
  murmur-configuration?
  mumble-server-configuration?)
(define-deprecated/public-alias
  murmur-configuration-package
  mumble-server-configuration-package)
(define-deprecated/public-alias
  murmur-configuration-user
  mumble-server-configuration-user)
(define-deprecated/public-alias
  murmur-configuration-group
  mumble-server-configuration-group)
(define-deprecated/public-alias
  murmur-configuration-port
  mumble-server-configuration-port)
(define-deprecated/public-alias
  murmur-configuration-welcome-text
  mumble-server-configuration-welcome-text)
(define-deprecated/public-alias
  murmur-configuration-server-password
  mumble-server-configuration-server-password)
(define-deprecated/public-alias
  murmur-configuration-max-users
  mumble-server-configuration-max-users)
(define-deprecated/public-alias
  murmur-configuration-max-user-bandwidth
  mumble-server-configuration-max-user-bandwidth)
(define-deprecated/public-alias
  murmur-configuration-database-file
  mumble-server-configuration-database-file)
(define-deprecated/public-alias
  murmur-configuration-log-file
  mumble-server-configuration-log-file)
(define-deprecated/public-alias
  murmur-configuration-pid-file
  mumble-server-configuration-pid-file)
(define-deprecated/public-alias
  murmur-configuration-autoban-attempts
  mumble-server-configuration-autoban-attempts)
(define-deprecated/public-alias
  murmur-configuration-autoban-timeframe
  mumble-server-configuration-autoban-timeframe)
(define-deprecated/public-alias
  murmur-configuration-autoban-time
  mumble-server-configuration-autoban-time)
(define-deprecated/public-alias
  murmur-configuration-opus-threshold
  mumble-server-configuration-opus-threshold)
(define-deprecated/public-alias
  murmur-configuration-channel-nesting-limit
  mumble-server-configuration-channel-nesting-limit)
(define-deprecated/public-alias
  murmur-configuration-channelname-regex
  mumble-server-configuration-channelname-regex)
(define-deprecated/public-alias
  murmur-configuration-username-regex
  mumble-server-configuration-username-regex)
(define-deprecated/public-alias
  murmur-configuration-text-message-length
  mumble-server-configuration-text-message-length)
(define-deprecated/public-alias
  murmur-configuration-image-message-length
  mumble-server-configuration-image-message-length)
(define-deprecated/public-alias
  murmur-configuration-cert-required?
  mumble-server-configuration-cert-required?)
(define-deprecated/public-alias
  murmur-configuration-remember-channel?
  mumble-server-configuration-remember-channel?)
(define-deprecated/public-alias
  murmur-configuration-allow-html?
  mumble-server-configuration-allow-html?)
(define-deprecated/public-alias
  murmur-configuration-allow-ping?
  mumble-server-configuration-allow-ping?)
(define-deprecated/public-alias
  murmur-configuration-bonjour?
  mumble-server-configuration-bonjour?)
(define-deprecated/public-alias
  murmur-configuration-send-version?
  mumble-server-configuration-send-version?)
(define-deprecated/public-alias
  murmur-configuration-log-days
  mumble-server-configuration-log-days)
(define-deprecated/public-alias
  murmur-configuration-obfuscate-ips?
  mumble-server-configuration-obfuscate-ips?)
(define-deprecated/public-alias
  murmur-configuration-ssl-cert
  mumble-server-configuration-ssl-cert)
(define-deprecated/public-alias
  murmur-configuration-ssl-key
  mumble-server-configuration-ssl-key)
(define-deprecated/public-alias
  murmur-configuration-ssl-dh-params
  mumble-server-configuration-ssl-dh-params)
(define-deprecated/public-alias
  murmur-configuration-ssl-ciphers
  mumble-server-configuration-ssl-ciphers)
(define-deprecated/public-alias
  murmur-configuration-public-registration
  mumble-server-configuration-public-registration)
(define-deprecated/public-alias
  murmur-configuration-file
  mumble-server-configuration-file)

(define-deprecated/public-alias
  murmur-public-registration-configuration
  mumble-server-public-registration-configuration)
(define-deprecated/public-alias
  make-murmur-public-registration-configuration
  make-mumble-server-public-registration-configuration)
(define-deprecated/public-alias
  murmur-public-registration-configuration?
  mumble-server-public-registration-configuration?)
(define-deprecated/public-alias
  murmur-public-registration-configuration-name
  mumble-server-public-registration-configuration-name)
(define-deprecated/public-alias
  murmur-public-registration-configuration-url
  mumble-server-public-registration-configuration-url)
(define-deprecated/public-alias
  murmur-public-registration-configuration-password
  mumble-server-public-registration-configuration-password)
(define-deprecated/public-alias
  murmur-public-registration-configuration-hostname
  mumble-server-public-registration-configuration-hostname)

(define-deprecated/public-alias
  murmur-service-type
  mumble-server-service-type)


;;;
;;; Coturn server.
;;;

;; https://github.com/coturn/coturn/blob/master/examples/etc/turnserver.conf

(define (strip-trailing-?-character field-name)
  "Drop rightmost '?' character"
  (let ((str (symbol->string field-name)))
    (if (string-suffix? "?" str)
        (string->symbol (string-drop-right str 1))
        field-name)))

(define (serialize-field field-name val)
  (format #f "~a=~a~%" field-name val))

(define serialize-string serialize-field)

(define (serialize-list-of-strings field-name val)
  (apply string-append (map (lambda (v) (serialize-string field-name v)) val)))

(define (serialize-boolean field-name val)
  (serialize-field (strip-trailing-?-character field-name)
                   (if val "true" "false")))

(define serialize-number serialize-field)
(define serialize-port serialize-number)

(define-configuration turnserver-lt-cred-mech
  (user
   maybe-list-of-strings
   "Static user accounts."))

(define-configuration turnserver-auth-secret
  (static-auth-secret
   maybe-string
   "Static authentication secret value for TURN REST API only.

If not set, then the turn server will try to use the \"dynamic\" value in the
turn_secret table in the user database (if present).  The database-stored
value can be changed on-the-fly by a separate program, so this is why that
mode is considered \"dynamic\"."))

(define (auth-mech? val)
  (or (eq? 'no-auth)
      (turnserver-lt-cred-mech? val)
      (turnserver-auth-secret? val)))

(define (serialize-auth-mech _ val)
  (match val
    ('no-auth "no-auth\n")
    ((? turnserver-lt-cred-mech? val)
     #~(string-append
        "lt-cred-mech\n"
        #$(serialize-configuration val turnserver-lt-cred-mech-fields)))
    ((? turnserver-auth-secret? val)
     #~(string-append
        "use-auth-secret\n"
        #$(serialize-configuration val turnserver-auth-secret-fields)))))

(define-configuration turnserver-configuration
  (coturn
   (file-like coturn)
   "The @code{coturn} package to use."
   (serializer empty-serializer))

  (user
   (string "turnserver")
   "User name to run the process.

After the initialization, the turnserver process will attempt to change the
current user ID to that user."
   (serializer empty-serializer))

  (group
   (string "turnserver")
   "Group name to run the process.

After the initialization, the turnserver process will attempt to change the
current group ID to that group."
   (serializer empty-serializer))

  (authentication
   (auth-mech 'no-auth)
   "Authentification mechanism that will be used by the TURN server. Default
is @code{no-auth}, allowing anonymous access.")

  (verbose maybe-boolean "Verbose mode.")

  (listening-device
   maybe-string
   "Listener interface device (optional, Linux only).  NOT RECOMMENDED.")

  (listening-port
   maybe-port
   "TURN listener port for UDP and TCP. Default is 3478.

TLS and DTLS sessions can connect to the \"plain\" TCP and UDP port(s), too -
if allowed by configuration.")

  (tls-listening-port
   maybe-port
   "TURN listener port for TLS. Default is 5349.

Plain TCP and UDP sessions can connect to the TLS & DTLS port(s), too - if
allowed by configuration.  The TURN server \"automatically\" recognizes the
type of traffic.  Actually, two listening endpoints (the \"plain\" one and the
\"tls\" one) are equivalent in terms of functionality; but Coturn keeps both
endpoints to satisfy the RFC 5766 specification.")

  (alt-listening-port
   maybe-port
   "Alternative listening port for UDP and TCP listeners; default (or zero)
value means \"listening port plus one\".

This is needed for RFC 5780 support (STUN extension specification, NAT
behavior discovery).  The TURN Server supports RFC 5780 only if it is started
with more than one listening IP address of the same family (IPv4 or IPv6).
RFC 5780 is supported only by UDP protocol, other protocols are listening to
that endpoint only for \"symmetry\".")

  (alt-tls-listening-port
   maybe-port
   "Alternative listening port for TLS and DTLS protocols.  Default (or zero)
value means \"TLS listening port plus one\".")

  (tcp-proxy-port
   maybe-port
   "Some network setups will require using a TCP reverse proxy in front of the
STUN server.  If the proxy port option is set a single listener is started on
the given port that accepts connections using the
@url{https://www.haproxy.org/download/1.8/doc/proxy-protocol.txt,haproxy proxy
protocol v2.}")

  (listening-ip
   maybe-list-of-strings
   "Listener IP addresses of relay server.  If no IP is specified, then all
IPv4 system IPs will be used for listening.")

  (aux-server
   maybe-list-of-strings
   "Auxiliary STUN/TURN server listening endpoint.

Auxiliary servers have almost full TURN and STUN functionality.  They do not
have alternative ports, do not support STUN RFC 5780 functionality (CHANGE
REQUEST), and never return an ALTERNATIVE-SERVER reply.

Valid formats are @code{\"1.2.3.4:5555\"} for IPv4 and @code{\"[1:2::3:4]:5555\"} for
IPv6.")

  (udp-self-balance
   maybe-boolean
   "Automatically balance UDP traffic over auxiliary servers (if configured).
The load balancing is using the ALTERNATE-SERVER mechanism.  The TURN client
must support 300 ALTERNATE-SERVER response for this
functionality (recommended for older Linuxes only).")

  (relay-device
   maybe-string
   "Relay interface device for relay sockets (optional, Linux only).  NOT
RECOMMENDED.")

  (relay-ip
   maybe-list-of-strings
   "Relay address (the local IP address that will be used to relay the packets
to the peer).

The same IP(s) can be used as both listening IP(s) and relay IP(s).  If no
relay IP(s) specified, then the turnserver will apply the default policy: it
will decide itself which relay addresses to be used, and it will always be
using the client socket IP address as the relay IP address of the TURN
session (if the requested relay address family is the same as the family of
the client socket).")

  (external-ip
   maybe-list-of-strings
   "TURN Server public/private address mapping, if the server is behind NAT.

In that situation, that IP will be reported as relay IP address of all
allocations.  This scenario works only in a simple case when one single relay
address is be used, and no RFC5780 functionality is required.  That single
relay address must be mapped by NAT to the external IP.  The
@code{external-ip} value, if not empty, is returned in XOR-RELAYED-ADDRESS
field.  For that external IP, NAT must forward ports directly (relayed port
12345 must be always mapped to the same external port 12345).

In the more complex case, when more than one IP address is involved, that
option must be used several times, with each entry of the form @var{public-ip}
or @var{private-ip}, to map all involved addresses.  RFC5780 NAT discovery
STUN functionality will work correctly, if the addresses are mapped properly,
even when the TURN server itself is behind a NAT.

By default, this value is empty, and no address mapping is used.")

  (relay-threads
   maybe-number
   "Number of relay threads to handle the established connections (in addition
to authentication thread and the listener thread).  If explicitly set to 0 the
application runs the relay process in a single thread, in the same thread with
the listener process (the authentication thread will still be a separate
thread).

If this parameter is not set, then a default OS-dependent thread pattern
algorithm will be employed.

In the older systems (Linux kernel before 3.9), the number of UDP threads is
always one thread per network listening endpoint - including the auxiliary
endpoints - unless 0 (zero) or 1 (one) value is set.")

  (cpus
   maybe-number
   "Override system CPU count detection. Defaults to auto-detection.

Useful in virtualized/containerized environments where the system reports the
host CPU count instead of the allocated container CPUs.  This affects the
default number of relay threads when @code{relay-threads} is not explicitly
specified.")

  (min-port
   maybe-port
   "Lower bound of the UDP relay endpoints. The default value is 49152.")

  (max-port
   maybe-port
   "Upper bound of the UDP relay endpoints. The default value is 65535.")

  (sock-buf-size
   maybe-number
   "Socket buffer size (in bytes). The default value is 2097152, or 2MiB.")

  (fingerprint
   maybe-boolean
   "Use fingerprints in TURN messages.

By default the fingerprints are off.")

  ;; TODO: break into separate sub-configuration
  (prometheus
   maybe-boolean
   "Enable Prometheus exporter.

If enabled, @code{turnserver} will expose an endpoint with statistics in the
Prometheus format. This endpoint is listening on a different port to not
conflict with other configurations.  You can simply run the TURN server and
access the @samp{/metrics} endpoint on the @code{prometheus-port} port.")

  (prometheus-username-labels?
   maybe-boolean
   "Enable labeling Prometheus traffic metrics with client usernames.

Labeling with client usernames is disabled by default, because this may cause
memory leaks when using authentication with ephemeral usernames (for example,
when using the TURN REST API).")

  (prometheus-port
   maybe-port
   "Prometheus listener port. The default value is 9641.")

  (server-name
   maybe-string
   "Server name used for the OAuth authentication purposes.  The default value
is the realm name.")

  (oauth?
   maybe-boolean
   "Allow OAuth authentication.")

  (userdb
   (string "/var/db/turndb")
   "SQLite database file name. The default value is @code{/var/db/turndb}.")

  (psql-userdb
   maybe-string
   "PostgreSQL database connection string, in the case that you are using
PostgreSQL as the user database.

This database can be used for the long-term credential mechanism and it can
store the secret value for the secret-based timed authentication mechanism
used with TURN REST API.")

  (mysql-userdb
   maybe-string
   "MySQL database connection string in the case that you are using MySQL as
the user database.

This database can be used for the long-term credential mechanism and it can
store the secret value for the secret-based timed authentication mechanism
used with TURN REST API.")

  (secret-key-file
   maybe-string
   "If you want to use an encrypted password in the MySQL connection string,
then set the MySQL password encryption secret key file with this option.")

  (mongo-userdb
   maybe-string
   "MongoDB database connection string in the case that you are using MongoDB
as the user database.

This database can be used for the long-term credential mechanism and it can
store the secret value for the secret-based timed authentication mechanism
used with TURN REST API.")

  (redis-userdb
   maybe-string
   "Redis database connection string in the case that you are using Redis as
the user database.

This database can be used for the long-term credential mechanism and it can
store the secret value for the secret-based timed authentication mechanism
used with TURN REST API.")

  (redis-statsdb
   maybe-string
   "Redis status and statistics database connection string, if used (defaults
to empty, meaning no Redis statistics database is used).

This database keeps allocations status information, and it can be also used
for publishing and delivering traffic and allocation event notifications.")

  (realm
   maybe-string
   "The default realm to be used for the users when no explicit origin/realm
relationship is found in the database, or if the TURN server is not using any
database (just the commands-line settings and the userdb file).

A realm must be used with long-term credentials mechanism or with the TURN
REST API.  If this value is not specified, the host domain is used as its
default value.  If the domain name string is empty, or set to \"(None)\", then
it is initialized as an empty string.")

  (check-origin-consistency?
   maybe-boolean
   "If @samp{ORIGIN} was initially used by the session, enforce that all
requests must have the same main @samp{ORIGIN} attribute value across the
session.")

  (user-quota
   maybe-number
   "Per-user allocation quota.  The default value is 0 (no quota, unlimited
number of sessions per user).")

  (total-quota
   maybe-number
   "Total allocation quota.  The default value is 0 (no quota).")

  (max-bps
   maybe-number
   "Max bytes-per-second bandwidth a TURN session is allowed to handle (input
and output network streams are treated separately).

Anything above that limit will be dropped or temporarily suppressed (within
the available buffer limits).")

  (bps-capacity
   maybe-number
   "Maximum server capacity.  Total bytes-per-second bandwidth the TURN server
is allowed to allocate for the sessions, combined (input and output network
streams are treated separately).")

  (no-udp?
   maybe-boolean
   "Disable UDP listener.")

  (no-tcp?
   maybe-boolean
   "Disable TCP listener.")

  (no-tls?
   maybe-boolean
   "Disable TLS listener.")

  (no-dtls?
   maybe-boolean
   "Disable DTLS listener.")

  (no-udp-relay?
   maybe-boolean
   "Disable UDP relay endpoints.")

  (no-tcp-relay?
   maybe-boolean
   "Disable TCP relay endpoints.")

  (stale-nonce
   maybe-number
   "The client nonce lifetime, in seconds.  After that delay, the client will
get a 438 error and will have to re-authenticate itself.

The default value is 600 seconds (10 minutes).  0 is unlimited lifetime.")

  (max-allocate-lifetime
   maybe-number
   "Maximum allocation time before it has to be refreshed, in seconds.

The default value is 3600 seconds (1 hour).")

  (channel-lifetime
   maybe-number
   "The channel's lifetime, in seconds. This should only be changed for
development purposes.

Default value is 600 seconds (10 minutes).")

  (permission-lifetime
   maybe-number
   "The permission lifetime, in seconds. This should only be changed for
development purposes.

Default value is 300 seconds (5 minutes).")

  (cert
   maybe-string
   "Certificate file name, in PEM file format.")

  (pkey
   maybe-string
   "Private key file nam, in PEM file format.")

  (raw-public-keys
   maybe-boolean
   "Raw public keys support.")

  (pkey-pwd
   maybe-string
   "Private key file password, if it is in encoded format.")

  (cipher-list
   maybe-string
   "Allowed OpenSSL cipher list for TLS/DTLS connections.  The default value
is @code{\"DEFAULT\"}.")

  (CA-file
   maybe-string
   "CA file name in OpenSSL format.  This option forces the TURN server to
verify the client SSL certificates.

By default, this is not set: There is no default value, and the client
certificate is not checked.")

  (ec-curve-name
   maybe-string
   "The curve name for the elliptic curve cipher. By default, an optimal curve
will be automatically selected.")

  (dh566?
   maybe-boolean
   "Use a 566 bits predefined DH TLS key.  The default size of the key is 2066
bits.")

  (dh1066?
   maybe-boolean
   "Use a 1066 bits predefined DH TLS key.  The default size of the key is
2066 bits.")

  (dh-file
   maybe-string
   "Custom DH TLS key, stored in PEM format.  When specified, fields
@code{dh566?} and @code{dh1066?} are ignored.")

  (no-stdout-log?
   maybe-boolean
   "Prevent logging messages to stdout.

By default, all log messages go to both stdout and to the configured log
file.")

  (log-file
   (string "syslog")
   "Log file name, defaults to syslog.

The special values @code{stdout} and @code{syslog} will send all logs to the
standard output and the system log, respectively.")

  (syslog-facility
   maybe-string
   "Set syslog facility for syslog messages.  Default values is ''.")

  (simple-log?
   maybe-boolean
   "This flag means that no log file rollover will be used, and the log file
name will be constructed as-is, without PID and date appendage.  This option
can be used, for example, together with the logrotate tool.")

  (new-log-timestamp
   maybe-boolean
   "Enable full ISO-8601 timestamp in all logs.")

  (new-log-timestamp-format
   maybe-string
   "Set timestamp format (in strftime(1) format).  Depends on
new-log-timestamp to be enabled.")

  (log-binding?
   maybe-boolean
   "Enable binding logging and UDP endpoint logs in verbose log mode. Disabled
by default to avoid DoS attacks.")

  (alternate-server
   maybe-list-of-strings
   "\"Redirection\" mode.

The value of this option will be the address of the alternate server for UDP &
TCP service in the form of @code{<ip>[:<port>]}.  The server will send this
value in the attribute ALTERNATE-SERVER, with error 300, on ALLOCATE request,
to the client.  Client will receive only values with the same address family
as the client network endpoint address family.

See RFC 5389 and RFC 5766 for the description of ALTERNATE-SERVER
functionality.  The client must use the obtained value for subsequent TURN
communications.

If more than one alternate-server option is provided, then the functionality
can be more accurately described as \"load-balancing\" than a mere
\"redirection\".  If the port number is omitted, then the default port number
3478 for the UDP/TCP protocols will be used.

Multiple alternate servers can be set.  They will be used in the round-robin
manner.  All servers in the pool are considered of equal weight and the load
will be distributed equally.  A alternate TURN server address can be used more
than one time with the alternate-server option, so this can emulate
\"weighting\" of the servers.")

  (tls-alternate-server
   maybe-string
   "Alternative server for TLS & DTLS services in form of @code{<ip>:<port>}.
If the port number is omitted, then the default port number 5349 for the
TLS/DTLS protocols will be used.

See the previous option for the functionality description.")

  (stun-only?
   maybe-boolean
   "Suppress TURN functionality, only STUN requests will be processed. Run as
STUN server only, all TURN requests will be ignored.")

  (no-software-attribute?
   maybe-boolean
   "Hide software version.

Revealing the specific software version of the agent through the SOFTWARE
attribute might allow them to become more vulnerable to attacks against
software that is known to contain security holes.")

  (no-stun?
   maybe-boolean
   "Suppress STUN functionality, only TURN requests will be processed.  Run as
TURN server only, all STUN requests will be ignored.")

  (rest-api-separator
   maybe-string
   "Timestamp/username separator symbol (character) in TURN REST API.  The
default value is ':'.")

  (allow-loopback-peers?
   maybe-boolean
   "Allow peers on the loopback addresses (127.x.x.x and ::1).

This is an extra security measure.  Allow it only for testing in a development
environment!  In production, it adds a possible security vulnerability, so for
security reasons it's not allowed with an empty cli-password.")

  (no-multicast-peers?
   maybe-boolean
   "Disallow peers on well-known broadcast addresses (224.0.0.0 and above, and
FFXX:*).  This is an extra security measure.")

  (max-allocate-timeout
   maybe-number
   "Maximum time, in seconds, allowed for full allocation establishment.
Default is 60 seconds.")

  (denied-peer-ip
   maybe-list-of-strings
   "Ban specific IP addresses or ranges of IP addresses.

This can be used when you do not want users of the TURN server to be able to
access machines reachable by the TURN server, but would otherwise be
unreachable from the internet (e.g.  when the turn server is sitting behind a
NAT)")

  (allowed-peer-ip
   maybe-list-of-strings
   "Allow specific IP addresses or ranges of IP addresses.

If an IP address is specified as both allowed and denied, then the IP address
is considered to be allowed.  This is useful when you wish to ban a range of
IP addresses, except for a few specific IPs within that range.")

  (pidfile
   maybe-string
   "File name to store the pid of the process.  Default is /var/run/turnserver.pid.")

  (secure-stun?
   maybe-boolean
   "Require authentication of the STUN Binding request.  By default, the
clients are allowed anonymous access to the STUN Binding functionality.")

  (mobility?
   maybe-boolean
   "Mobility with ICE (MICE) specification support.")

  (allocation-default-address-family
   maybe-string
   "TURN server allocates address family according TURN client requested
address family.

If address family not requested explicitly by the client, then it falls back
to this default.  The standard RFC explicitly define that this default must be
IPv4, so use other option values with care!  Possible values: \"ipv4\" or
\"ipv6\" or \"keep\" \"keep\" sets the allocation default address family
according to the TURN client allocation request connection address family.")

  ;; TODO: break into separate sub-configuration
  (cli
   maybe-boolean
   "CLI support. Enabled by default.")

  (cli-ip
   maybe-string
   "Local system IP address to be used for CLI server endpoint.  Default value
is 127.0.0.1.")

  (cli-port
   maybe-number
   "CLI server port.  Default is 5766.")

  (cli-password
   maybe-string
   "CLI access password.  Default is empty (no password).

For the security reasons, it is recommended that you use the encrypted form of
the password (see the -P flag in the @command{turnadmin} utility).")

  ;; TODO: break into separate sub-configuration
  (web-admin
   maybe-boolean
   "Web-admin support on https.  Disabled by default.

If it is enabled it also enables a http a simple static banner page with a
small reminder that the admin page is available only on https.  Not supported
if no-tls option used")

  (web-admin-ip
   maybe-string
   "Local system IP address to be used for Web-admin server endpoint.  Default
value is 127.0.0.1.")

  (web-admin-port
   maybe-port
   "Web-admin server port.  Default is 8080.")

  (web-admin-listen-on-workers?
   maybe-boolean
   "Web-admin server listen on STUN/TURN worker threads.

By default it is disabled for security reasons!  (Not recommended in any
production environment!)")

  (acme-redirect
   maybe-string
   "Redirect ACME, i.e.  HTTP GET requests matching
'^/.well-known/acme-challenge/(.*)' to '<URL>$1'.

Default is '', i.e.  no special handling for such requests.")

  (server-relay?
   maybe-boolean
   "Server relay.  NON-STANDARD AND DANGEROUS OPTION.

Only for those applications when you want to run server applications on the
relay endpoints.  This option eliminates the IP permissions check on the
packets incoming to the relay endpoints.")

  (cli-max-output-sessions
   maybe-number
   "Maximum number of output sessions in ps CLI command.  The default value is
256.")

  (rfc5780
   maybe-boolean
   "RFC5780 (NAT behavior discovery). This option is disabled by default.

Originally, if there are more than one listener address from the same address
family, then by default the NAT behavior discovery feature enabled.  This
option disables the original behavior, because the NAT behavior discovery adds
extra attributes to response, and this increase the possibility of an
amplification attack.  Strongly encouraged to keep this option off to decrease
gain factor in STUN binding responses.")

  (stun-backward-compatibility
   maybe-boolean
   "Enable handling old STUN Binding requests and disable MAPPED-ADDRESS
attribute in binding response (use only the XOR-MAPPED-ADDRESS).

It's strongly encouraged to keep this option off to decrease gain factor in
STUN binding responses.")

  (respond-http-unsupported?
   maybe-boolean
   "Return an HTTP/S response when an HTTP/S connection is made to a TCP port
otherwise only supporting STUN/TURN.

This may be useful for debugging and diagnosing connection problems.  A \"400
Not supported\" response is currently returned.")

  (include-reason-string?
   maybe-boolean
   "Include descriptive reason strings in STUN/TURN error responses.

By default, only the standard reason phrase for the error code is sent (e.g.
\"Unauthorized\", \"Forbidden\").  Enabling this option adds detailed error
descriptions (e.g.  \"User name is too long\", \"Wrong Transport Field\")
which may aid debugging but can also expose internal server information.
Disabled by default."))

(define (turnserver-account config)
  (list (user-group
          (name (turnserver-configuration-group config))
          (system? #t))
        (user-account
          (name (turnserver-configuration-user config))
          (group (turnserver-configuration-group config))
          (system? #t)
          (comment "Coturn daemon user")
          (home-directory "/var/empty"))))

(define (coturn-activation config)
  (let ((db-filename (turnserver-configuration-userdb config))
        (turnadmin
         (file-append
          (turnserver-configuration-coturn config) "/bin/turnadmin")))
    (with-imported-modules '((guix build utils))
      #~(begin
          (use-modules (guix build utils))
          (unless (file-exists? #$db-filename)
            (mkdir-p (dirname #$db-filename))
            ;; This will list the admins of the TURN server, which is a no-op,
            ;; except it also creates the empty database schema (which we need
            ;; to start the least-authority-wrapper).
            (invoke #$turnadmin "-b" #$db-filename "-l"))))))

(define (coturn-shepherd-service config)
  (let* ((turnserver.conf
          (mixed-text-file
           "turnserver.conf"
           (serialize-configuration config turnserver-configuration-fields)))
         (turnserver
          (least-authority-wrapper
           (file-append (turnserver-configuration-coturn config) "/bin/turnserver")
           #:name "turnserver"
           #:user #$(turnserver-configuration-user config)
           #:group #$(turnserver-configuration-group config)
           #:mappings (list
                       (file-system-mapping
                         (source (turnserver-configuration-userdb config))
                         (target source))
                       (file-system-mapping
                         (source (file-append nss-certs "/etc/ssl/certs"))
                         (target "/etc/ssl/certs"))
                       (file-system-mapping
                         (source turnserver.conf)
                         (target source)))
           #:namespaces (delq 'net %namespaces))))
    (list
     (shepherd-service
       (provision '(coturn turnserver))
       (requirement '(networking syslogd user-processes))
       (start #~(make-forkexec-constructor
                 (list #$turnserver "-c" #$turnserver.conf)))
       (stop #~(make-kill-destructor))))))

(define coturn-service-type
  (service-type
    (name 'coturn)
    (default-value (turnserver-configuration))
    (extensions
     (list (service-extension shepherd-root-service-type
                              coturn-shepherd-service)
           (service-extension activation-service-type coturn-activation)
           (service-extension profile-service-type
                              (compose list turnserver-configuration-coturn))
           (service-extension account-service-type turnserver-account)))
    (description "Run the Coturn daemon (@command{turnserver}), an
implementation of a TURN and STUN Server.  The TURN Server is a VoIP media
traffic NAT traversal server and gateway.")))

(define (generate-turnserver-documentation)
  (generate-documentation
   `((turnserver-configuration
      ,turnserver-configuration-fields))
   'turnserver-configuration))

;; Local Variables:
;; eval: (put 'with-retries 'scheme-indent-function 2)
;; End:
