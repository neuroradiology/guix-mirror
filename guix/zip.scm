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

(define-module (guix zip)
  #:use-module ((guix build utils)
                #:select (file-header-match))
  #:use-module (bytestructures guile)
  #:use-module (rnrs bytevectors)
  #:use-module (rnrs io ports)
  #:use-module (srfi srfi-1)
  #:use-module (srfi srfi-9)
  #:use-module (srfi srfi-11)
  #:use-module (ice-9 match)
  #:export (zip-file?
            fold-entries
            data-descriptor-crc-offset

            zip-entry?
            zip-entry-name
            zip-entry-local-header-position
            zip-entry-central-directory-position
            zip-entry-compression-method
            zip-entry-general-purpose-bit-flag
            zip-entry-compressed-size
            zip-entry-uncompressed-size
            zip-entry-data-position
            zip-entry-local-crc-position
            zip-entry-data-descriptor-crc-position
            zip-entry-central-directory-crc-position
            zip-entry-stored?
            zip-entry-encrypted?
            zip-entry-has-data-descriptor?))

;;; Commentary:
;;;
;;; ZIP parsing helpers shared by higher-level code such as graft fixups.
;;; Records are described declaratively and read from ports using
;;; 'guile-bytestructures'.
;;;
;;; References:
;;;
;;;   <https://pkware.cachefly.net/webdocs/casestudies/APPNOTE.TXT>
;;;     Official ZIP format specification from PKWARE.  The record layouts
;;;     used here correspond most directly to APPNOTE sections 4.3.7
;;;     (local file header), 4.3.9 (data descriptor), 4.3.12
;;;     (central directory header), 4.3.14 through 4.3.16 (ZIP64
;;;     end-of-central-directory records), and 4.5.3 (ZIP64 extended
;;;     information extra field).
;;;
;;;   <https://users.cs.jmu.edu/buchhofp/forensics/formats/pkzip.html>
;;;     Compact field tables for the common PKZIP headers.  This is not the
;;;     normative source, but it is a convenient cross-check when matching the
;;;     fixed-size prefixes below against the larger APPNOTE text.
;;;
;;;   <https://openjdk.org/jeps/261>
;;;   <https://docs.oracle.com/en/java/javase/11/tools/jmod.html>
;;;     Background for JMOD archives.  These documents describe what JMOD
;;;     files are used for, but they do not define a separate binary header
;;;     layout.  Guix therefore treats the OpenJDK files it encounters as a
;;;     4-byte "JM\1\0" prefix followed by an ordinary ZIP archive.
;;;
;;;     The JMOD offset convention was checked against the OpenJDK
;;;     sources packaged in Guix as:
;;;       openjdk9   (9.181)
;;;         jdk/src/jdk.jlink/share/classes/jdk/tools/jmod/JmodOutputStream.java
;;;         jdk/src/java.base/share/classes/java/util/zip/ZipOutputStream.java
;;;         jdk/src/java.base/share/classes/java/util/zip/ZipFile.java
;;;         jdk/src/java.base/share/classes/jdk/internal/jmod/JmodFile.java
;;;       openjdk21  (21.0.2)
;;;         src/jdk.jlink/share/classes/jdk/tools/jmod/JmodOutputStream.java
;;;         src/java.base/share/classes/java/util/zip/ZipOutputStream.java
;;;         src/java.base/share/classes/java/util/zip/ZipFile.java
;;;         src/java.base/share/classes/jdk/internal/jmod/JmodFile.java
;;;
;;;     The behavior Guix relies on is the same in both releases:
;;;       - 'JmodOutputStream' writes the 4-byte JMOD magic prefix and then
;;;         uses an ordinary 'ZipOutputStream' for the ZIP payload;
;;;       - 'ZipOutputStream' records entry offsets from its internal 'written'
;;;         counter, so the stored ZIP offsets are relative to the start of
;;;         the ZIP payload, not to byte 0 of the whole JMOD file;
;;;       - 'ZipFile' reconstructs the prefix length as
;;;         'locpos = cenpos - end.cenoff' and adds it back when seeking local
;;;         headers;
;;;       - 'JmodFile' validates the 4-byte magic and then delegates archive
;;;         reading to 'ZipFile'.
;;;
;;;     The 'base-offset' logic below mirrors that same OpenJDK behavior for
;;;     both EOCD and ZIP64 metadata.
;;;
;;; This code handles regular ZIP archives, prefixed archives such as JMOD,
;;; ZIP64 metadata, and signed or unsigned data descriptors.  For prefixed
;;; archives, the base offset between on-disk positions and ZIP-internal
;;; offsets is recovered from the EOCD metadata.
;;;
;;; The APPNOTE tables usually describe a record together with its trailing
;;; variable-length payload.  The 'define-pack' records below intentionally
;;; stop at the fixed-size prefix: file names, comments, extensible sectors,
;;; and extra-field payloads are read separately from the lengths carried by
;;; that prefix.
;;;
;;; Code:

(define-syntax define-pack
  (syntax-rules ()
    ((_ descriptor predicate reader (field accessor type) ...)
     (begin
       (define descriptor
         (bs:struct #t (list (list 'field type) ...)))

       (define (predicate obj)
         (and (bytevector? obj)
              (= (bytevector-length obj)
                 (bytestructure-descriptor-size descriptor))))

       (define (reader port)
         (let* ((size (bytestructure-descriptor-size descriptor))
                (bv   (get-bytevector-n port size)))
           (match bv
             ((? eof-object?)
              #f)
             ((? bytevector? bv)
              (if (= (bytevector-length bv) size)
                  bv
                  (error "truncated ZIP record" 'reader))))))

       (define (accessor obj)
         (bytestructure-ref/dynamic (make-bytestructure obj 0 descriptor)
                                    'field))
       ...))))

(define-record-type <zip-entry>
  (make-zip-entry name
                  local-header-position
                  central-directory-position
                  compression-method
                  general-purpose-bit-flag
                  compressed-size
                  uncompressed-size
                  data-position
                  local-crc-position
                  data-descriptor-crc-position
                  central-directory-crc-position)
  zip-entry?
  (name                            zip-entry-name)
  (local-header-position           zip-entry-local-header-position)
  (central-directory-position      zip-entry-central-directory-position)
  (compression-method              zip-entry-compression-method)
  (general-purpose-bit-flag        zip-entry-general-purpose-bit-flag)
  (compressed-size                 zip-entry-compressed-size)
  (uncompressed-size               zip-entry-uncompressed-size)
  (data-position                   zip-entry-data-position)
  (local-crc-position              zip-entry-local-crc-position)
  (data-descriptor-crc-position    zip-entry-data-descriptor-crc-position)
  (central-directory-crc-position  zip-entry-central-directory-crc-position))

(define %local-file-header-signature   #x04034b50)
(define %central-directory-signature   #x02014b50)
(define %data-descriptor-signature     #x08074b50)
(define %archive-extra-data-signature  #x08064b50)
(define %zip64-eocd-signature          #x06064b50)
(define %zip64-locator-signature       #x07064b50)
(define %zip64-extra-field-id          #x0001)
(define %eocd-signature                #x06054b50)
(define %zip64-sentinel-u16            #xffff)
(define %zip64-sentinel-u32            #xffffffff)
(define %stored-compression-method     0)
(define %encrypted-entry-mask          #x1)
(define %data-descriptor-mask          #x8)

(define %zip-magic-bytes
  #vu8(#x50 #x4b #x03 #x04))

;; See the JMOD references in the module commentary above.  In practice the
;; OpenJDK archives Guix needs to patch start with this 4-byte prefix followed
;; immediately by a normal ZIP local file header, and all recorded ZIP offsets
;; remain relative to the start of the ZIP payload rather than to byte 0 of the
;; whole file.  'zip-file?' therefore accepts that prefixed variant in addition
;; to ordinary ZIP files.
(define %jmod-magic-bytes
  #vu8(#x4a #x4d #x01 #x00 #x50 #x4b #x03 #x04))

(define zip-file?
  (let ((zip-header?  (file-header-match %zip-magic-bytes))
        (jmod-header? (file-header-match %jmod-magic-bytes)))
    (lambda (file)
      "Return #t if FILE is a ZIP file (including JAR, JMOD, etc.)."
      (or (zip-header? file)
          (jmod-header? file)))))

;; APPNOTE 4.3.7 and the JMU PKZIP table describe the local file header as a
;; fixed 30-byte prefix followed by the variable-length file name and extra
;; field.  Only the prefix belongs in this record description; the trailing
;; payload is read later using the stored lengths.
(define-pack <local-file-header> local-file-header? read-local-file-header
  (signature           local-file-header-signature           uint32le)
  (version-needed      local-file-header-version-needed      uint16le)
  (flags               local-file-header-flags               uint16le)
  (compression-method  local-file-header-compression-method  uint16le)
  (modification-time   local-file-header-modification-time   uint16le)
  (modification-date   local-file-header-modification-date   uint16le)
  (crc32               local-file-header-crc32               uint32le)
  (compressed-size     local-file-header-compressed-size     uint32le)
  (uncompressed-size   local-file-header-uncompressed-size   uint32le)
  (file-name-length    local-file-header-file-name-length    uint16le)
  (extra-field-length  local-file-header-extra-field-length  uint16le))

;; APPNOTE 4.3.12 uses the same pattern for the central directory header: a
;; fixed-size prefix followed by the file name, extra field, and file comment.
;; This record therefore stops before those variable-length tails and leaves
;; them to the higher-level entry walker.
(define-pack <central-directory-file-header>
  central-directory-file-header?
  read-central-directory-file-header
  (signature                   central-directory-file-header-signature
                               uint32le)
  (version-made-by             central-directory-file-header-version-made-by
                               uint16le)
  (version-needed              central-directory-file-header-version-needed
                               uint16le)
  (flags                       central-directory-file-header-flags
                               uint16le)
  (compression-method          central-directory-file-header-compression-method
                               uint16le)
  (modification-time           central-directory-file-header-modification-time
                               uint16le)
  (modification-date           central-directory-file-header-modification-date
                               uint16le)
  (crc32                       central-directory-file-header-crc32
                               uint32le)
  (compressed-size             central-directory-file-header-compressed-size
                               uint32le)
  (uncompressed-size           central-directory-file-header-uncompressed-size
                               uint32le)
  (file-name-length            central-directory-file-header-file-name-length
                               uint16le)
  (extra-field-length          central-directory-file-header-extra-field-length
                               uint16le)
  (file-comment-length         central-directory-file-header-file-comment-length
                               uint16le)
  (disk-number-start           central-directory-file-header-disk-number-start
                               uint16le)
  (internal-file-attributes
   central-directory-file-header-internal-file-attributes
   uint16le)
  (external-file-attributes
   central-directory-file-header-external-file-attributes
   uint32le)
  (local-header-offset         central-directory-file-header-local-header-offset
                               uint32le))

;; APPNOTE 4.3.16 ends with a variable-length archive comment.  As above, this
;; record models only the fixed 22-byte prefix; 'find-eocd' uses the stored
;; comment length to validate that a candidate record actually reaches the end
;; of the file instead of merely looking like an EOCD inside the comment text.
(define-pack <end-of-central-directory> end-of-central-directory?
  read-end-of-central-directory
  (signature                 end-of-central-directory-signature
                             uint32le)
  (disk-number               end-of-central-directory-disk-number
                             uint16le)
  (central-directory-disk
   end-of-central-directory-central-directory-disk
   uint16le)
  (disk-entry-count          end-of-central-directory-disk-entry-count
                             uint16le)
  (entry-count               end-of-central-directory-entry-count
                             uint16le)
  (central-directory-size    end-of-central-directory-central-directory-size
                             uint32le)
  (central-directory-offset  end-of-central-directory-central-directory-offset
                             uint32le)
  (comment-length            end-of-central-directory-comment-length
                             uint16le))

;; APPNOTE 4.3.15 defines a fixed 20-byte locator.  Unlike the JMU page, the
;; APPNOTE is explicit that the stored offset is relative to the starting disk.
;; Guix keeps that raw value here and applies the prefixed-archive correction
;; later, once the matching ZIP64 EOCD has been found and validated.
(define-pack <zip64-end-of-central-directory-locator>
  zip64-end-of-central-directory-locator?
  read-zip64-end-of-central-directory-locator
  (signature               zip64-end-of-central-directory-locator-signature
                           uint32le)
  (zip64-eocd-disk-number
   zip64-end-of-central-directory-locator-zip64-eocd-disk-number
   uint32le)
  (zip64-eocd-offset
   zip64-end-of-central-directory-locator-zip64-eocd-offset
   uint64le)
  (disk-count              zip64-end-of-central-directory-locator-disk-count
                           uint32le))

;; APPNOTE 4.3.14 defines a fixed prefix plus a trailing "zip64 extensible data
;; sector".  This record intentionally models only the fixed Version 1 prefix.
;; Guix only needs the fields up to 'central-directory-offset' in order to
;; locate entries; the variable tail is validated indirectly through the
;; 'record-size' field in 'valid-zip64-eocd?' rather than being parsed into a
;; separate structure.
(define-pack <zip64-end-of-central-directory>
  zip64-end-of-central-directory?
  read-zip64-end-of-central-directory
  (signature                 zip64-end-of-central-directory-signature
                             uint32le)
  (record-size               zip64-end-of-central-directory-record-size
                             uint64le)
  (version-made-by           zip64-end-of-central-directory-version-made-by
                             uint16le)
  (version-needed            zip64-end-of-central-directory-version-needed
                             uint16le)
  (disk-number               zip64-end-of-central-directory-disk-number
                             uint32le)
  (central-directory-disk
   zip64-end-of-central-directory-central-directory-disk
   uint32le)
  (disk-entry-count          zip64-end-of-central-directory-disk-entry-count
                             uint64le)
  (entry-count               zip64-end-of-central-directory-entry-count
                             uint64le)
  (central-directory-size    zip64-end-of-central-directory-central-directory-size
                             uint64le)
  (central-directory-offset  zip64-end-of-central-directory-central-directory-offset
                             uint64le))

;; APPNOTE 4.5.3 makes the ZIP64 extra field conditional: the payload contains
;; only the values whose corresponding 16-bit or 32-bit header fields carry the
;; ZIP64 sentinel.  That means there is no single fixed record layout for the
;; payload itself.  We model only the common 4-byte header here and decode the
;; payload manually in 'read-zip64-extra-field-values'.
(define-pack <extra-field-header> extra-field-header? read-extra-field-header
  (identifier  extra-field-header-identifier uint16le)
  (size        extra-field-header-size       uint16le))

;; APPNOTE 4.3.9 describes one logical data-descriptor record, but in practice
;; readers must accept four fixed-size layouts:
;;   - 32-bit sizes, without the optional signature;
;;   - 32-bit sizes, with the commonly-used 0x08074b50 signature;
;;   - ZIP64 sizes, again both without and with that signature.
;;
;; The specification recommends accepting both signed and unsigned forms.  It
;; does not provide a unique discriminant when the signature is absent, and the
;; unsigned 32-bit layout can collide with the signed one if the CRC itself is
;; 0x08074b50.  Guix therefore models the four candidate prefixes separately
;; and lets 'data-descriptor-crc-offset' choose the one that matches the known
;; sizes and lands cleanly on the next ZIP record.
(define-pack <data-descriptor-32> data-descriptor-32? read-data-descriptor-32
  (crc32               data-descriptor-32-crc32               uint32le)
  (compressed-size     data-descriptor-32-compressed-size     uint32le)
  (uncompressed-size   data-descriptor-32-uncompressed-size   uint32le))

(define-pack <signed-data-descriptor-32>
  signed-data-descriptor-32?
  read-signed-data-descriptor-32
  (signature           signed-data-descriptor-32-signature
                       uint32le)
  (crc32               signed-data-descriptor-32-crc32
                       uint32le)
  (compressed-size     signed-data-descriptor-32-compressed-size
                       uint32le)
  (uncompressed-size   signed-data-descriptor-32-uncompressed-size
                       uint32le))

(define-pack <data-descriptor-64> data-descriptor-64? read-data-descriptor-64
  (crc32               data-descriptor-64-crc32               uint32le)
  (compressed-size     data-descriptor-64-compressed-size     uint64le)
  (uncompressed-size   data-descriptor-64-uncompressed-size   uint64le))

(define-pack <signed-data-descriptor-64>
  signed-data-descriptor-64?
  read-signed-data-descriptor-64
  (signature           signed-data-descriptor-64-signature
                       uint32le)
  (crc32               signed-data-descriptor-64-crc32
                       uint32le)
  (compressed-size     signed-data-descriptor-64-compressed-size
                       uint64le)
  (uncompressed-size   signed-data-descriptor-64-uncompressed-size
                       uint64le))

(define %local-file-header-size
  (bytestructure-descriptor-size <local-file-header>))

(define %central-directory-file-header-size
  (bytestructure-descriptor-size <central-directory-file-header>))

(define %end-of-central-directory-size
  (bytestructure-descriptor-size <end-of-central-directory>))

(define %zip64-end-of-central-directory-locator-size
  (bytestructure-descriptor-size <zip64-end-of-central-directory-locator>))

(define %zip64-end-of-central-directory-size
  (bytestructure-descriptor-size <zip64-end-of-central-directory>))

(define %extra-field-header-size
  (bytestructure-descriptor-size <extra-field-header>))

(define %data-descriptor-32-size
  (bytestructure-descriptor-size <data-descriptor-32>))

(define %signed-data-descriptor-32-size
  (bytestructure-descriptor-size <signed-data-descriptor-32>))

(define %data-descriptor-64-size
  (bytestructure-descriptor-size <data-descriptor-64>))

(define %signed-data-descriptor-64-size
  (bytestructure-descriptor-size <signed-data-descriptor-64>))

(define (pack-offsetof descriptor field)
  (let ((unwrapper (bytestructure-descriptor-unwrapper descriptor)))
    (let-values (((bytevector offset field-descriptor)
                  (unwrapper #f #vu8() 0 field)))
      offset)))

(define (get-bytevector-at port offset count)
  (set-port-position! port offset)
  (let ((bv (get-bytevector-n port count)))
    (and (bytevector? bv)
         (= (bytevector-length bv) count)
         bv)))

(define (read-u16-at port offset)
  (let ((bv (get-bytevector-at port offset 2)))
    (and bv
         (bytevector-u16-ref bv 0 (endianness little)))))

(define (read-u32-at port offset)
  (let ((bv (get-bytevector-at port offset 4)))
    (and bv
         (bytevector-u32-ref bv 0 (endianness little)))))

(define (read-pack-at reader port offset)
  (set-port-position! port offset)
  (reader port))

(define (false-if-exception thunk)
  (catch #t thunk
    (lambda args
      #f)))

(define (port-size port)
  (let ((position (port-position port)))
    (let ((size (seek port 0 SEEK_END)))
      (seek port position SEEK_SET)
      size)))

(define (zip-entry-stored? entry)
  (= (zip-entry-compression-method entry) %stored-compression-method))

(define (zip-entry-encrypted? entry)
  (not (zero? (logand (zip-entry-general-purpose-bit-flag entry)
                      %encrypted-entry-mask))))

(define (zip-entry-has-data-descriptor? entry)
  (not (zero? (logand (zip-entry-general-purpose-bit-flag entry)
                      %data-descriptor-mask))))

(define (zip-record-start? port offset)
  "Return true if OFFSET points to the start of a known ZIP record."
  (catch #t
    (lambda ()
      (let ((signature (read-u32-at port offset)))
        (and signature
             (or (= signature %local-file-header-signature)
                 (= signature %central-directory-signature)
                 (= signature %archive-extra-data-signature)
                 (= signature %eocd-signature)
                 (= signature %zip64-eocd-signature)))))
    (lambda args
      #f)))

(define (data-descriptor-crc-offset port descriptor-position
                                    compressed-size uncompressed-size)
  "Return the offset of the CRC field within the data descriptor at
DESCRIPTOR-POSITION."
  (let* ((unsigned-32
         (and (<= compressed-size %zip64-sentinel-u32)
               (<= uncompressed-size %zip64-sentinel-u32)
               (let ((descriptor (false-if-exception
                                  (lambda ()
                                    (read-pack-at read-data-descriptor-32
                                                  port descriptor-position)))))
                 (and descriptor
                      (= (data-descriptor-32-compressed-size descriptor)
                         compressed-size)
                      (= (data-descriptor-32-uncompressed-size descriptor)
                         uncompressed-size)
                      (list (+ descriptor-position
                               (pack-offsetof <data-descriptor-32> 'crc32))
                            (+ descriptor-position
                               %data-descriptor-32-size))))))
         (signed-32
         (and (<= compressed-size %zip64-sentinel-u32)
               (<= uncompressed-size %zip64-sentinel-u32)
               (let ((descriptor (false-if-exception
                                  (lambda ()
                                    (read-pack-at read-signed-data-descriptor-32
                                                  port descriptor-position)))))
                 (and descriptor
                      (= (signed-data-descriptor-32-signature descriptor)
                         %data-descriptor-signature)
                      (= (signed-data-descriptor-32-compressed-size descriptor)
                         compressed-size)
                      (= (signed-data-descriptor-32-uncompressed-size descriptor)
                         uncompressed-size)
                      (list (+ descriptor-position
                               (pack-offsetof <signed-data-descriptor-32>
                                              'crc32))
                            (+ descriptor-position
                               %signed-data-descriptor-32-size))))))
         (unsigned-64
          (let ((descriptor (false-if-exception
                             (lambda ()
                               (read-pack-at read-data-descriptor-64
                                             port descriptor-position)))))
            (and descriptor
                 (= (data-descriptor-64-compressed-size descriptor)
                    compressed-size)
                 (= (data-descriptor-64-uncompressed-size descriptor)
                    uncompressed-size)
                 (list (+ descriptor-position
                          (pack-offsetof <data-descriptor-64> 'crc32))
                       (+ descriptor-position
                          %data-descriptor-64-size)))))
         (signed-64
          (let ((descriptor (false-if-exception
                             (lambda ()
                               (read-pack-at read-signed-data-descriptor-64
                                             port descriptor-position)))))
            (and descriptor
                 (= (signed-data-descriptor-64-signature descriptor)
                    %data-descriptor-signature)
                 (= (signed-data-descriptor-64-compressed-size descriptor)
                    compressed-size)
                 (= (signed-data-descriptor-64-uncompressed-size descriptor)
                    uncompressed-size)
                 (list (+ descriptor-position
                          (pack-offsetof <signed-data-descriptor-64> 'crc32))
                       (+ descriptor-position
                          %signed-data-descriptor-64-size)))))
         (candidates (delete-duplicates
                      (filter-map identity
                                  (list unsigned-32
                                        signed-32
                                        unsigned-64
                                        signed-64))
                      equal?)))
    (match candidates
      (((crc-offset end-position))
       crc-offset)
      (_
       (let ((candidates (filter (match-lambda
                                   ((_ end-position)
                                    (zip-record-start? port end-position)))
                                 candidates)))
         (match candidates
           (((crc-offset end-position))
            crc-offset)
           (()
            (error "unrecognized ZIP data descriptor layout"))
           (_
            (error "ambiguous ZIP data descriptor layout"))))))))

(define (valid-zip64-eocd? port offset locator-offset)
  (let ((record (read-pack-at read-zip64-end-of-central-directory
                              port offset)))
    (and record
         (<= 0 offset)
         (<= (+ offset %zip64-end-of-central-directory-size) locator-offset)
         (= (zip64-end-of-central-directory-signature record)
            %zip64-eocd-signature)
         (= (+ offset 12
               (zip64-end-of-central-directory-record-size record))
            locator-offset))))

(define (find-zip64-eocd port locator-offset hint)
  ;; Some prefixed archives record ZIP-relative offsets in the locator,
  ;; so fall back to a size-validated backward scan when the hint does
  ;; not match the on-disk position.  This is the ZIP64 analogue of the
  ;; base-offset recovery that OpenJDK's 'ZipFile' does for prefixed JMOD
  ;; archives.
  (or (and (valid-zip64-eocd? port hint locator-offset)
           hint)
      (let loop ((offset (- locator-offset %zip64-end-of-central-directory-size)))
        (and (>= offset 0)
             (if (valid-zip64-eocd? port offset locator-offset)
                 offset
                 (loop (- offset 1)))))))

(define (read-central-directory-metadata port eocd-offset)
  "Return the central directory size, offset, entry count, and base offset."
  (let ((eocd (read-pack-at read-end-of-central-directory port eocd-offset)))
    (unless eocd
      (error "ZIP EOCD not found"))
    (let ((central-directory-size
           (end-of-central-directory-central-directory-size eocd))
          (central-directory-offset
           (end-of-central-directory-central-directory-offset eocd))
          (entry-count
           (end-of-central-directory-entry-count eocd)))
      (if (or (= central-directory-size %zip64-sentinel-u32)
              (= central-directory-offset %zip64-sentinel-u32)
              (= entry-count %zip64-sentinel-u16))
          (let* ((locator-offset (- eocd-offset
                                    %zip64-end-of-central-directory-locator-size))
                 (locator (read-pack-at
                           read-zip64-end-of-central-directory-locator
                           port locator-offset)))
            (unless (and locator
                         (= (zip64-end-of-central-directory-locator-signature
                             locator)
                            %zip64-locator-signature))
              (error "ZIP64 EOCD locator not found"))
            (let* ((zip64-eocd-hint
                    (zip64-end-of-central-directory-locator-zip64-eocd-offset
                     locator))
                   (zip64-eocd-offset
                    (find-zip64-eocd port locator-offset zip64-eocd-hint))
                   (record
                    (and zip64-eocd-offset
                         (read-pack-at read-zip64-end-of-central-directory
                                       port zip64-eocd-offset))))
              (unless record
                (error "ZIP64 EOCD record not found"))
              (values (zip64-end-of-central-directory-central-directory-size
                       record)
                      (zip64-end-of-central-directory-central-directory-offset
                       record)
                      (zip64-end-of-central-directory-entry-count record)
                      (- zip64-eocd-offset zip64-eocd-hint))))
          ;; The base offset accounts for any prefix before the ZIP data
          ;; (for instance JMOD files have a 4-byte prefix).  This mirrors
          ;; OpenJDK's 'ZipFile' logic, which derives the same correction from
          ;; the distance between the on-disk central directory and the
          ;; ZIP-relative offset stored in the EOCD.
          (values central-directory-size
                  central-directory-offset
                  entry-count
                  (- eocd-offset
                     central-directory-size
                     central-directory-offset))))))

(define (read-zip64-extra-field-values port extra-field-position extra-field-length
                                       compressed-size uncompressed-size
                                       local-header-offset)
  "Resolve ZIP64 sentinel values using the central directory extra field."
  (if (and (not (= compressed-size %zip64-sentinel-u32))
           (not (= uncompressed-size %zip64-sentinel-u32))
           (not (= local-header-offset %zip64-sentinel-u32)))
      (values compressed-size uncompressed-size local-header-offset)
      (let ((extra (get-bytevector-at port extra-field-position
                                      extra-field-length)))
        (unless extra
          (error "truncated ZIP extra field"))
        (let loop ((offset 0))
          (if (> (+ offset %extra-field-header-size)
                 (bytevector-length extra))
              (error "ZIP64 extra field not found")
              (let* ((field-id
                      (bytestructure-ref/dynamic
                       (make-bytestructure extra offset <extra-field-header>)
                       'identifier))
                     (field-size
                      (bytestructure-ref/dynamic
                       (make-bytestructure extra offset <extra-field-header>)
                       'size))
                     (field-data-offset (+ offset %extra-field-header-size))
                     (field-end (+ field-data-offset field-size)))
                (when (> field-end (bytevector-length extra))
                  (error "truncated ZIP extra field"))
                (if (= field-id %zip64-extra-field-id)
                    (let ((cursor field-data-offset)
                          (resolved-compressed-size compressed-size)
                          (resolved-uncompressed-size uncompressed-size)
                          (resolved-local-header-offset local-header-offset))
                      (when (= resolved-uncompressed-size
                               %zip64-sentinel-u32)
                        (when (> (+ cursor 8) field-end)
                          (error "truncated ZIP64 extra field"))
                        (set! resolved-uncompressed-size
                              (bytevector-u64-ref extra cursor
                                                  (endianness little)))
                        (set! cursor (+ cursor 8)))
                      (when (= resolved-compressed-size
                               %zip64-sentinel-u32)
                        (when (> (+ cursor 8) field-end)
                          (error "truncated ZIP64 extra field"))
                        (set! resolved-compressed-size
                              (bytevector-u64-ref extra cursor
                                                  (endianness little)))
                        (set! cursor (+ cursor 8)))
                      (when (= resolved-local-header-offset
                               %zip64-sentinel-u32)
                        (when (> (+ cursor 8) field-end)
                          (error "truncated ZIP64 extra field"))
                        (set! resolved-local-header-offset
                              (bytevector-u64-ref extra cursor
                                                  (endianness little))))
                      (values resolved-compressed-size
                              resolved-uncompressed-size
                              resolved-local-header-offset))
                    (loop field-end))))))))

(define (find-eocd port file-size)
  "Search backward from the end of PORT for the End of Central Directory
record.  Return its file offset, or #f if not found."
  (let ((min-offset (max 0 (- file-size
                              (+ %end-of-central-directory-size 65535)))))
    (let loop ((offset (- file-size %end-of-central-directory-size)))
      (and (>= offset min-offset)
           (let ((record (read-pack-at read-end-of-central-directory
                                       port offset)))
             (if (and record
                      (= (end-of-central-directory-signature record)
                         %eocd-signature)
                      (= (+ offset %end-of-central-directory-size
                            (end-of-central-directory-comment-length record))
                         file-size))
                 offset
                 (loop (- offset 1))))))))

(define (fold-entries proc seed port)
  "Fold PROC over the entries found in PORT.

PORT may contain a regular ZIP archive or a prefixed archive such as JMOD.
ZIP64 metadata and signed or unsigned data descriptors are handled
transparently."
  (let* ((file-size    (port-size port))
         (eocd-offset  (find-eocd port file-size)))
    (if (not eocd-offset)
        seed
        (let-values (((central-directory-size
                       central-directory-offset
                       entry-count
                       base-offset)
                      (read-central-directory-metadata port eocd-offset)))
          (let loop ((index 0)
                     (result seed)
                     (position (+ central-directory-offset base-offset)))
            (if (>= index entry-count)
                result
                (let ((header (read-pack-at read-central-directory-file-header
                                            port position)))
                  (if (or (not header)
                          (not (= (central-directory-file-header-signature
                                   header)
                                  %central-directory-signature)))
                      result
                      (let* ((file-name-length
                              (central-directory-file-header-file-name-length
                               header))
                             (extra-field-length
                              (central-directory-file-header-extra-field-length
                               header))
                             (file-comment-length
                              (central-directory-file-header-file-comment-length
                               header))
                             (flags
                              (central-directory-file-header-flags header))
                             (compression-method
                              (central-directory-file-header-compression-method
                               header))
                             (name-position
                              (+ position %central-directory-file-header-size))
                             (name
                              (get-bytevector-at port name-position
                                                 file-name-length))
                             (extra-field-position
                              (+ name-position file-name-length))
                             (compressed-size*
                              (central-directory-file-header-compressed-size
                               header))
                             (uncompressed-size*
                              (central-directory-file-header-uncompressed-size
                               header))
                             (local-header-offset*
                              (central-directory-file-header-local-header-offset
                               header)))
                        (let-values (((compressed-size
                                       uncompressed-size
                                       local-header-offset)
                                      (read-zip64-extra-field-values
                                       port extra-field-position
                                       extra-field-length
                                       compressed-size*
                                       uncompressed-size*
                                       local-header-offset*)))
                          (let* ((local-header-position
                                  (+ local-header-offset base-offset))
                                 (local-header
                                  (read-pack-at read-local-file-header
                                                port local-header-position))
                                 (local-file-name-length
                                  (local-file-header-file-name-length
                                   local-header))
                                 (local-extra-field-length
                                  (local-file-header-extra-field-length
                                   local-header))
                                 (data-position
                                  (+ local-header-position
                                     %local-file-header-size
                                     local-file-name-length
                                     local-extra-field-length))
                                 (entry
                                  (make-zip-entry
                                   name
                                   local-header-position
                                   position
                                   compression-method
                                   flags
                                   compressed-size
                                   uncompressed-size
                                   data-position
                                   (+ local-header-position
                                      (pack-offsetof <local-file-header>
                                                     'crc32))
                                   (and (not (zero? (logand flags
                                                           %data-descriptor-mask)))
                                        (data-descriptor-crc-offset
                                         port
                                         (+ data-position compressed-size)
                                         compressed-size
                                         uncompressed-size))
                                   (+ position
                                      (pack-offsetof
                                       <central-directory-file-header>
                                       'crc32)))))
                            (loop (+ index 1)
                                  (proc entry result)
                                  (+ extra-field-position
                                     extra-field-length
                                     file-comment-length)))))))))))))

;;; zip.scm ends here
