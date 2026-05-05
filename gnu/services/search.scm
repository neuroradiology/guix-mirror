;;; GNU Guix --- Functional package management for GNU
;;; Copyright © 2026 Giacomo Leidi <therewasa@fishinthecalculator.me>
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

(define-module (gnu services search)
  #:use-module (gnu packages admin)
  #:use-module (gnu packages search)
  #:use-module (gnu services)
  #:use-module (gnu services configuration)
  #:use-module (gnu services shepherd)
  #:use-module (gnu system shadow)
  #:use-module (guix gexp)
  #:use-module (guix packages)
  #:use-module (guix records)
  #:use-module (ice-9 match)
  #:use-module (srfi srfi-1)
  #:export (%default-meilisearch-shepherd-requirement

            meilisearch-configuration->shepherd-service
            meilisearch-accounts
            meilisearch-activation

            meilisearch-configuration
            meilisearch-configuration?
            meilisearch-configuration-fields
            meilisearch-configuration-meilisearch
            meilisearch-configuration-http-address
            meilisearch-configuration-shepherd-requirement
            meilisearch-configuration-log-file
            meilisearch-configuration-dump-directory
            meilisearch-configuration-database-path
            meilisearch-configuration-extra-variables
            meilisearch-configuration->shepherd-service
            meilisearch-service-type))

(define %default-meilisearch-shepherd-requirement
  '(user-processes))

(define-maybe/no-serialization string)

(define-configuration/no-serialization meilisearch-configuration
  (meilisearch
   (package meilisearch)
   "The package to use to run the service.")
  (http-address
   (string "localhost:7700")
   "Sets the HTTP address and port Meilisearch will use.")
  (shepherd-requirement
   (list %default-meilisearch-shepherd-requirement)
   "A list of Shepherd services that will be waited for before starting
Meilisearch.")
  (user
   (string "meilisearch")
   "The user name under whose authority Meilisearch commands will be run.")
  (group
   (string "meilisearch")
   "The group name under whose authority Meilisearch commands will be run.")
  (log-file
   (maybe-string)
   "The file where meilisearch will write its logs.")
  (master-key
   (maybe-string)
   "The file name of the secrets containing the instance's master key,
automatically protecting all routes except GET /health.  This means you will
need a valid API key to access all other endpoints.")
  (dump-directory
   (string "/var/lib/meilisearch/dumps")
   "Sets the directory where Meilisearch will create dump files.")
  (database-path
   (string "/var/lib/meilisearch/data.ms")
   "The directory used by meilisearch database to store state.")
  (extra-variables
   (list '())
   "A list of pairs representing any extra environment variable that should be
set inside the Shepherd process evironment.  Refer to the
@uref{upstream
https://www.meilisearch.com/docs/learn/configuration/instance_options}
documentation for more details."))

(define (meilisearch-accounts config)
  (list (user-group
          (name (meilisearch-configuration-group config))
          (system? #t))
        (user-account
         (name (meilisearch-configuration-user config))
         (comment "meilisearch's Service Account")
         (group (meilisearch-configuration-group config))
         (system? #t)
         (home-directory "/var/empty")
         (shell (file-append shadow "/sbin/nologin")))))

(define (meilisearch-secrets config)
  (define maybe-master-key (meilisearch-configuration-master-key config))
  (if (maybe-value-set? maybe-master-key)
      (list maybe-master-key)
      '()))

(define meilisearch-secrets-variables
  '("MEILI_MASTER_KEY"))

(define (meilisearch-secrets-specs config)
  (zip meilisearch-secrets-variables (meilisearch-secrets config)))

(define (meilisearch-activation config)
  "Return an activation gexp for Meilisearch."
  (let ((user (meilisearch-configuration-user config))
        (group (meilisearch-configuration-group config))
        (dump-directory (meilisearch-configuration-dump-directory config))
        (database-path
         (meilisearch-configuration-database-path config)))
    #~(begin
        (use-modules (guix build utils))
        (let* ((database-path #$database-path)
               (dump-directory #$dump-directory)
               (user (getpwnam #$user))
               (group (getgrnam #$group))
               (uid (passwd:uid user))
               (gid (group:gid group)))
          ;; Setup dump-directorys
          (map (lambda (dir)
                 (mkdir-p dir)
                 (chown dir uid gid))
               (list dump-directory database-path))))))

(define (meilisearch-configuration->shepherd-service config)
  (match-record config <meilisearch-configuration>
                (dump-directory database-path extra-variables group user
                 meilisearch log-file shepherd-requirement http-address)
    (let ((entrypoint (file-append meilisearch "/bin/meilisearch")))
      (list
       (shepherd-service
         (provision '(meilisearch))
         (documentation "Search engine service")
         (requirement `(user-processes ,@shepherd-requirement))
         (start #~(make-forkexec-constructor
                   (list #$entrypoint "--db-path" #$database-path
                         "--dump-dir" #$dump-directory
                         "--http-addr" #$http-address)
                   #:user #$user
                   #:group #$group
                   #:environment-variables
                   (list
                    #$@(map (match-lambda
                               ((name . value)
                                #~(string-append #$name "=" #$value)))
                            (append extra-variables
                                    (meilisearch-secrets-specs config))))
                   #:log-file #$log-file))
         (stop #~(make-kill-destructor)))))))

(define meilisearch-service-type
  (service-type (name 'meilisearch)
                (extensions
                 (list
                  (service-extension account-service-type
                                     meilisearch-accounts)
                  (service-extension shepherd-root-service-type
                                     meilisearch-configuration->shepherd-service)
                  (service-extension activation-service-type
                                     meilisearch-activation)))
                (description
                 "This service runs a meilisearch, a search engine, as a \
Shepherd service.")))
