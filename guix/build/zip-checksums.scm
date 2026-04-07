;;; GNU Guix --- Functional package management for GNU
;;; Copyright © 2026 Danny Milosavljevic <dannym@friendly-machines.com>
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

(define-module (guix build zip-checksums)
  #:use-module (guix crc32)
  #:use-module (guix zip)
  #:use-module ((guix build utils)
                #:select (find-files make-file-writable))
  #:use-module (rnrs bytevectors)
  #:use-module (rnrs io ports)
  #:use-module (srfi srfi-1)
  #:use-module (ice-9 match)
  #:export (update-zip-checksums
            graft-zip-checksums))

;;; Commentary:
;;;
;;; This module repairs CRC-32 checksums in ZIP files (including JAR and JMOD
;;; files) after grafting.  When store references within uncompressed ZIP
;;; entries are replaced by the grafter, the CRC-32 values stored in the
;;; local file headers, trailing data descriptors, and central directory
;;; become invalid.  This module walks the ZIP structure and recomputes those
;;; CRC-32 values, including the ZIP64 metadata needed to locate them.
;;;
;;; Only STORED (uncompressed) entries are updated, since compressed entries
;;; cannot contain visible store references and thus are not affected by
;;; grafting.
;;;
;;; JMOD files (used by OpenJDK 9+) are also handled: they consist of a
;;; 4-byte "JM" header followed by regular ZIP data.  The base offset is
;;; computed automatically from the EOCD record.
;;;
;;; The ZIP layout parsing lives in (guix zip); this module uses it to compute
;;; and write back the updated CRC values for the affected entries.
;;;
;;; Code:

(define (write-u32-at port offset value)
  "Write VALUE as a little-endian 32-bit unsigned integer at OFFSET in PORT."
  (set-port-position! port offset)
  (let ((bv (make-bytevector 4)))
    (bytevector-u32-set! bv 0 value (endianness little))
    (put-bytevector port bv)))

(define (update-entry-checksum port entry)
  (set-port-position! port (zip-entry-data-position entry))
  (let ((crc (port-crc32 port (zip-entry-compressed-size entry))))
    (unless (zip-entry-has-data-descriptor? entry)
      (write-u32-at port (zip-entry-local-crc-position entry) crc))
    (when (zip-entry-data-descriptor-crc-position entry)
      (write-u32-at port
                    (zip-entry-data-descriptor-crc-position entry)
                    crc))
    (write-u32-at port
                  (zip-entry-central-directory-crc-position entry)
                  crc)))

(define (update-zip-checksums file)
  "Recompute and update the CRC-32 checksums of all STORED entries in the
ZIP file at FILE.  CRCs are updated in the local file header or trailing data
descriptor, as applicable, and in the central directory.  ZIP64 central
directory metadata is handled.

This handles JMOD files transparently: the base offset between on-disk
positions and ZIP-internal offsets is computed by @code{(guix zip)} from the
EOCD record."
  (let ((port (open file O_RDWR)))
    (dynamic-wind
      (lambda ()
        #t)
      (lambda ()
        (fold-entries (lambda (entry result)
                        ;; Grafting rewrites raw archive bytes.  Only STORED
                        ;; entries expose their payload verbatim, so only they
                        ;; can be modified by grafting and need CRC updates.
                        ;; Skip encrypted entries.  Their CRC covers the
                        ;; decrypted payload, which this fixup cannot
                        ;; reconstruct from on-disk encrypted bytes.
                        (when (and (zip-entry-stored? entry)
                                   (not (zip-entry-encrypted? entry)))
                          (update-entry-checksum port entry))
                        result)
                      #t
                      port))
      (lambda ()
        (close-port port)))))

(define (find-zip-files directories)
  "Return the list of ZIP files (including JAR and JMOD) found under
DIRECTORIES."
  (append-map (lambda (directory)
                (if (file-exists? directory)
                    (filter zip-file?
                            (find-files directory (lambda _ #t)))
                    '()))
              directories))

(define* (graft-zip-checksums old-outputs new-outputs mapping
                              #:key (changed-files #f)
                              (log-port (current-error-port)))
  "Update CRC-32 checksums in ZIP files found in NEW-OUTPUTS after grafting.
When CHANGED-FILES is a list of paths, only those files are considered.  When it
is @code{#f}---for instance because the list would be too large---all ZIP files
under NEW-OUTPUTS are scanned instead.

This procedure is meant to be used as a \"grafting hook\" by
@code{(guix build graft)}."
  (let ((files (if changed-files
                   (filter zip-file? changed-files)
                   (find-zip-files (match new-outputs
                                     (((names . directories) ...)
                                      directories))))))
    (for-each (lambda (file)
                (catch #t
                  (lambda ()
                    (format log-port
                            "updating ZIP checksums in '~a'~%" file)
                    (make-file-writable file)
                    (update-zip-checksums file))
                  (lambda (key . args)
                    (format log-port
                            "warning: failed to update ZIP checksums \
in '~a': ~a ~a~%"
                            file key args))))
              files)))

;;; zip-checksums.scm ends here
