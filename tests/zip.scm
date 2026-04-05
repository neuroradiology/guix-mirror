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

(define-module (test-zip)
  #:use-module (guix crc32)
  #:use-module (guix zip)
  #:use-module (guix build zip-checksums)
  #:use-module ((guix build utils)
                #:select (call-with-temporary-output-file))
  #:use-module (guix gexp)
  #:use-module (guix store)
  #:use-module (guix tests)
  #:use-module (guix monads)
  #:use-module (guix derivations)
  #:use-module (guix packages)
  #:use-module (gnu packages compression)
  #:use-module (gnu packages guile)
  #:use-module (gnu packages java)
  #:use-module (srfi srfi-64)
  #:use-module (rnrs bytevectors)
  #:use-module (rnrs io ports))

(test-begin "zip")


;;;
;;; Host-side unit tests for edge cases that real tools cannot produce.
;;;

(test-assert "zip-file? recognizes ZIP and JMOD headers"
  (and (call-with-temporary-output-file
        (lambda (file port)
          (put-bytevector port #vu8(#x50 #x4b #x03 #x04))
          (close-port port)
          (zip-file? file)))
       (call-with-temporary-output-file
        (lambda (file port)
          (put-bytevector port
                          #vu8(#x4a #x4d #x01 #x00 #x50 #x4b #x03 #x04))
          (close-port port)
          (zip-file? file)))))

;; This edge case cannot be produced with real tools: an unsigned data
;; descriptor whose CRC value happens to equal the optional descriptor
;; signature 0x08074b50.  The disambiguation logic must validate sizes,
;; not just pattern-match on the signature.
(test-equal "data-descriptor-crc-offset, CRC equals descriptor signature"
  0
  (let* ((compressed-size   12)
         (uncompressed-size 12)
         (descriptor        (make-bytevector 16 0)))
    (bytevector-u32-set! descriptor 0  #x08074b50
                         (endianness little))
    (bytevector-u32-set! descriptor 4  compressed-size
                         (endianness little))
    (bytevector-u32-set! descriptor 8  uncompressed-size
                         (endianness little))
    (bytevector-u32-set! descriptor 12 #x02014b50
                         (endianness little))
    (call-with-port (open-bytevector-input-port descriptor)
      (lambda (port)
        (data-descriptor-crc-offset port 0
                                    compressed-size
                                    uncompressed-size)))))

;; ZIP64 archives require >4 GB files or >65535 entries, so creating one
;; with real tools in a test is impractical.  This unit test constructs a
;; minimal ZIP64 archive to verify the ZIP64 EOCD / locator / extra-field
;; code path.
(test-assert "update-zip-checksums, ZIP64 metadata"
  (let* ((entry-name  "test.txt")
         (entry-data  (string->utf8 "hello world!"))
         (name-bv     (string->utf8 entry-name))
         (name-len    (bytevector-length name-bv))
         (data-len    (bytevector-length entry-data))
         (orig-crc    (bytevector-crc32 entry-data))
         (zip64-extra-len 28)
         (local-size  (+ 30 name-len))
         (cd-start    (+ local-size data-len))
         (cd-size     (+ 46 name-len zip64-extra-len))
         (zip64-eocd-start (+ cd-start cd-size))
         (locator-start (+ zip64-eocd-start 56))
         (eocd-start  (+ locator-start 20))
         (total       (+ eocd-start 22))
         (zip64-extra-start (+ cd-start 46 name-len))
         (bv          (make-bytevector total 0)))

    ;; Local file header.
    (bytevector-u32-set! bv 0  #x04034b50 (endianness little))
    (bytevector-u16-set! bv 4  45 (endianness little))
    (bytevector-u32-set! bv 14 orig-crc (endianness little))
    (bytevector-u32-set! bv 18 data-len (endianness little))
    (bytevector-u32-set! bv 22 data-len (endianness little))
    (bytevector-u16-set! bv 26 name-len (endianness little))
    (bytevector-copy! name-bv 0 bv 30 name-len)
    (bytevector-copy! entry-data 0 bv local-size data-len)

    ;; Central directory entry with ZIP64 sentinels and extra field.
    (bytevector-u32-set! bv cd-start       #x02014b50 (endianness little))
    (bytevector-u16-set! bv (+ cd-start 4) 45 (endianness little))
    (bytevector-u16-set! bv (+ cd-start 6) 45 (endianness little))
    (bytevector-u32-set! bv (+ cd-start 16) orig-crc (endianness little))
    (bytevector-u32-set! bv (+ cd-start 20) #xffffffff (endianness little))
    (bytevector-u32-set! bv (+ cd-start 24) #xffffffff (endianness little))
    (bytevector-u16-set! bv (+ cd-start 28) name-len (endianness little))
    (bytevector-u16-set! bv (+ cd-start 30) zip64-extra-len
                         (endianness little))
    (bytevector-u32-set! bv (+ cd-start 42) #xffffffff (endianness little))
    (bytevector-copy! name-bv 0 bv (+ cd-start 46) name-len)
    (bytevector-u16-set! bv zip64-extra-start #x0001 (endianness little))
    (bytevector-u16-set! bv (+ zip64-extra-start 2) 24 (endianness little))
    (bytevector-u64-set! bv (+ zip64-extra-start 4)  data-len
                         (endianness little))
    (bytevector-u64-set! bv (+ zip64-extra-start 12) data-len
                         (endianness little))
    (bytevector-u64-set! bv (+ zip64-extra-start 20) 0 (endianness little))

    ;; ZIP64 end of central directory record.
    (bytevector-u32-set! bv zip64-eocd-start #x06064b50
                         (endianness little))
    (bytevector-u64-set! bv (+ zip64-eocd-start 4) 44 (endianness little))
    (bytevector-u16-set! bv (+ zip64-eocd-start 12) 45 (endianness little))
    (bytevector-u16-set! bv (+ zip64-eocd-start 14) 45 (endianness little))
    (bytevector-u64-set! bv (+ zip64-eocd-start 24) 1 (endianness little))
    (bytevector-u64-set! bv (+ zip64-eocd-start 32) 1 (endianness little))
    (bytevector-u64-set! bv (+ zip64-eocd-start 40) cd-size
                         (endianness little))
    (bytevector-u64-set! bv (+ zip64-eocd-start 48) cd-start
                         (endianness little))

    ;; ZIP64 locator.
    (bytevector-u32-set! bv locator-start       #x07064b50
                         (endianness little))
    (bytevector-u64-set! bv (+ locator-start 8) zip64-eocd-start
                         (endianness little))
    (bytevector-u32-set! bv (+ locator-start 16) 1 (endianness little))

    ;; EOCD with ZIP64 sentinels.
    (bytevector-u32-set! bv eocd-start       #x06054b50
                         (endianness little))
    (bytevector-u16-set! bv (+ eocd-start 8)  #xffff (endianness little))
    (bytevector-u16-set! bv (+ eocd-start 10) #xffff (endianness little))
    (bytevector-u32-set! bv (+ eocd-start 12) #xffffffff
                         (endianness little))
    (bytevector-u32-set! bv (+ eocd-start 16) #xffffffff
                         (endianness little))

    (call-with-temporary-output-file
     (lambda (file port)
       (put-bytevector port bv)
       (close-port port)
       (let ((mutated (string->utf8 "HELLO")))
         (let ((p (open file O_RDWR)))
           (set-port-position! p local-size)
           (put-bytevector p mutated)
           (close-port p)))
       (update-zip-checksums file)
       (let* ((new-data    (string->utf8 "HELLO world!"))
              (expected    (bytevector-crc32 new-data))
              (result      (call-with-input-file file get-bytevector-all))
              (local-crc   (bytevector-u32-ref result 14
                                               (endianness little)))
              (cd-crc      (bytevector-u32-ref result (+ cd-start 16)
                                               (endianness little))))
         (and (= local-crc expected)
              (= cd-crc expected)
              (not (= local-crc orig-crc))))))))


;;;
;;; End-to-end tests using real tools as an independent oracle.
;;;
;;; Real tools (zip, unzip) create real archives; after simulated grafting,
;;; unzip(1) validates that the repaired CRCs are correct.
;;;

(define %store
  (open-connection-for-tests))

;; Like tests/grafts.scm, keep one shared store connection and select the
;; Guile used by package grafting for the whole file.  The generic
;; 'test-assertm' from (guix tests) is unsuitable here because its fresh
;; 'open-connection-for-tests' call sets '%guile-for-build' to the bootstrap
;; Guile, whereas these derivation tests must exercise the default-Guile path
;; that loads '(guix zip)' and its bytestructures dependency.
(%guile-for-build
 (package-derivation %store (default-guile) (%current-system)))

(define-syntax-rule (test-assertm name exp)
  (test-assert name
    (run-with-store %store exp
                    #:guile-for-build (%guile-for-build))))

(unless (network-reachable?) (test-skip 7))

(test-assertm "update-zip-checksums, zip(1) STORED entry validated by unzip"
  ;; Create a STORED archive with zip(1), simulate grafting by replacing a
  ;; store-hash-shaped byte sequence, fix up CRCs, then let unzip(1) validate
  ;; the result.  If update-zip-checksums got any CRC wrong, unzip -t fails.
  (let* ((exp (with-imported-modules '((guix build utils)
                                        (guix crc32)
                                        (guix zip)
                                        (guix build zip-checksums))
               (with-extensions (list guile-bytestructures)
                 #~(begin
                     (use-modules (guix build utils)
                                  (guix build zip-checksums)
                                  (rnrs bytevectors)
                                  (rnrs io ports))

                     (define %zip-command
                       (string-append #$zip "/bin/zip"))
                     (define %unzip-command
                       (string-append #$unzip "/bin/unzip"))

                     ;; Create a file with a fake store reference.
                     (mkdir-p "content")
                     (call-with-output-file "content/refs.txt"
                       (lambda (port)
                         (format port "/gnu/store/~a-old-pkg/bin/hello~%"
                                 (make-string 32 #\a))))

                     ;; Create a STORED ZIP archive using zip(1).
                     (invoke %zip-command "-0" "test.zip" "content/refs.txt")

                     ;; Simulate grafting: replace the 32-byte hash in the
                     ;; raw archive, just as the grafter would.
                     (let* ((bv  (call-with-input-file "test.zip"
                                   get-bytevector-all))
                            (old (string->utf8 (make-string 32 #\a)))
                            (new (string->utf8 (make-string 32 #\b)))
                            (len (bytevector-length old)))
                       (let scan ((pos 0))
                         (when (<= (+ pos len) (bytevector-length bv))
                           (let try ((i 0))
                             (cond
                              ((= i len)
                               (bytevector-copy! new 0 bv pos len)
                               (scan (+ pos len)))
                              ((= (bytevector-u8-ref bv (+ pos i))
                                  (bytevector-u8-ref old i))
                               (try (+ i 1)))
                              (else
                               (scan (+ pos 1)))))))
                       (call-with-output-file "test.zip"
                         (lambda (port)
                           (put-bytevector port bv))))

                     ;; Fix up CRCs.
                     (update-zip-checksums "test.zip")

                     ;; Validate: unzip -t checks every CRC.
                     (invoke %unzip-command "-t" "test.zip")

                     ;; Also extract and verify the grafted content.
                     (invoke %unzip-command "-o" "test.zip" "-d" "out")
                     (let ((text (call-with-input-file
                                     "out/content/refs.txt"
                                   get-string-all)))
                       (unless (string-contains text (make-string 32 #\b))
                         (error "grafted hash not found after extraction")))

                     (call-with-output-file #$output
                       (lambda (p) (display #t p))))))))
    (mlet* %store-monad ((drv (gexp->derivation "zip-stored" exp))
                         (x   (built-derivations (list drv))))
      (return #t))))

(test-assertm "update-zip-checksums, mixed stored and deflated entries"
  ;; Verify that deflated entries are left untouched while stored entries
  ;; get their CRCs repaired.
  (let* ((exp (with-imported-modules '((guix build utils)
                                        (guix crc32)
                                        (guix zip)
                                        (guix build zip-checksums))
               (with-extensions (list guile-bytestructures)
                 #~(begin
                     (use-modules (guix build utils)
                                  (guix build zip-checksums)
                                  (rnrs bytevectors)
                                  (rnrs io ports))

                     (define %zip-command
                       (string-append #$zip "/bin/zip"))
                     (define %unzip-command
                       (string-append #$unzip "/bin/unzip"))

                     (mkdir-p "content")

                     ;; A file that will be DEFLATED (no store reference).
                     (call-with-output-file "content/compressed.txt"
                       (lambda (port)
                         (display "this entry is compressed\n" port)))

                     ;; A file that will be STORED, containing a store ref.
                     (call-with-output-file "content/stored.txt"
                       (lambda (port)
                         (format port "/gnu/store/~a-old/lib/libfoo.so~%"
                                 (make-string 32 #\c))))

                     ;; Add compressed entry first (default deflate).
                     (invoke %zip-command "test.zip" "content/compressed.txt")
                     ;; Add stored entry.
                     (invoke %zip-command "-0" "test.zip" "content/stored.txt")

                     ;; Simulate grafting.
                     (let* ((bv  (call-with-input-file "test.zip"
                                   get-bytevector-all))
                            (old (string->utf8 (make-string 32 #\c)))
                            (new (string->utf8 (make-string 32 #\d)))
                            (len (bytevector-length old)))
                       (let scan ((pos 0))
                         (when (<= (+ pos len) (bytevector-length bv))
                           (let try ((i 0))
                             (cond
                              ((= i len)
                               (bytevector-copy! new 0 bv pos len)
                               (scan (+ pos len)))
                              ((= (bytevector-u8-ref bv (+ pos i))
                                  (bytevector-u8-ref old i))
                               (try (+ i 1)))
                              (else
                               (scan (+ pos 1)))))))
                       (call-with-output-file "test.zip"
                         (lambda (port)
                           (put-bytevector port bv))))

                     (update-zip-checksums "test.zip")

                     ;; Both entries must pass CRC validation.
                     (invoke %unzip-command "-t" "test.zip")

                     ;; Extract and verify.
                     (invoke %unzip-command "-o" "test.zip" "-d" "out")
                     (let ((text (call-with-input-file
                                     "out/content/stored.txt"
                                   get-string-all)))
                       (unless (string-contains text (make-string 32 #\d))
                         (error "grafted hash not found")))
                     (let ((text (call-with-input-file
                                     "out/content/compressed.txt"
                                   get-string-all)))
                       (unless (string-contains text "compressed")
                         (error "compressed entry corrupted")))

                     (call-with-output-file #$output
                       (lambda (p) (display #t p))))))))
    (mlet* %store-monad ((drv (gexp->derivation "zip-mixed" exp))
                         (x   (built-derivations (list drv))))
      (return #t))))

(test-assertm "update-zip-checksums, encrypted STORED entry is skipped"
  ;; Encrypted entries must not have their CRC recomputed: the stored CRC
  ;; covers the decrypted payload, which cannot be reconstructed from the
  ;; encrypted on-disk bytes.
  (let* ((exp (with-imported-modules '((guix build utils)
                                        (guix crc32)
                                        (guix zip)
                                        (guix build zip-checksums))
               (with-extensions (list guile-bytestructures)
                 #~(begin
                     (use-modules (guix build utils)
                                  (guix build zip-checksums)
                                  (guix zip)
                                  (srfi srfi-1)
                                  (rnrs bytevectors)
                                  (rnrs io ports))

                     (define %zip-command
                       (string-append #$zip "/bin/zip"))

                     (mkdir-p "content")
                     (call-with-output-file "content/secret.txt"
                       (lambda (port)
                         (format port "/gnu/store/~a-pkg/share/data~%"
                                 (make-string 32 #\e))))

                     ;; Create an encrypted STORED archive.
                     (invoke %zip-command "-0" "-e" "-P" "test-password"
                             "encrypted.zip" "content/secret.txt")

                     ;; Record the original CRCs.
                     (define original-bytes
                       (call-with-input-file "encrypted.zip"
                         get-bytevector-all))

                     (define original-crcs
                       (call-with-input-file "encrypted.zip"
                         (lambda (port)
                           (fold-entries
                            (lambda (entry result)
                              (cons
                               (list
                                (zip-entry-encrypted? entry)
                                (bytevector-u32-ref
                                 original-bytes
                                 (zip-entry-local-crc-position entry)
                                 (endianness little))
                                (bytevector-u32-ref
                                 original-bytes
                                 (zip-entry-central-directory-crc-position
                                  entry)
                                 (endianness little)))
                               result))
                            '()
                            port))))

                     ;; Mutate encrypted on-disk bytes directly.  Do not scan
                     ;; for plaintext: the payload is encrypted and should not
                     ;; contain the original store reference verbatim.
                     (let* ((entries
                             (call-with-input-file "encrypted.zip"
                               (lambda (port)
                                 (fold-entries cons '() port))))
                            (entry (car entries))
                            (bv  (call-with-input-file "encrypted.zip"
                                   get-bytevector-all))
                            (pos (zip-entry-data-position entry)))
                       (unless (and (pair? entries)
                                    (zip-entry-encrypted? entry))
                         (error "expected encrypted entry"))
                       (bytevector-u8-set! bv pos
                                           (logxor #xff
                                                   (bytevector-u8-ref bv pos)))
                       (call-with-output-file "encrypted.zip"
                         (lambda (port)
                           (put-bytevector port bv))))

                     ;; Fix up CRCs — should skip encrypted entries.
                     (update-zip-checksums "encrypted.zip")

                     ;; Verify CRCs are unchanged.
                     (let ((after-bytes
                            (call-with-input-file "encrypted.zip"
                              get-bytevector-all)))
                       (define after-crcs
                         (call-with-input-file "encrypted.zip"
                           (lambda (port)
                             (fold-entries
                              (lambda (entry result)
                                (cons
                                 (list
                                  (zip-entry-encrypted? entry)
                                  (bytevector-u32-ref
                                   after-bytes
                                   (zip-entry-local-crc-position entry)
                                   (endianness little))
                                  (bytevector-u32-ref
                                   after-bytes
                                   (zip-entry-central-directory-crc-position
                                    entry)
                                   (endianness little)))
                                 result))
                              '()
                              port))))

                       ;; Every entry must be encrypted and have unchanged
                       ;; CRCs.
                       (unless (and (pair? original-crcs)
                                    (equal? original-crcs after-crcs)
                                    (every (lambda (e) (car e))
                                           original-crcs))
                         (error "encrypted CRCs were modified"
                                original-crcs after-crcs)))

                     (call-with-output-file #$output
                       (lambda (p) (display #t p))))))))
    (mlet* %store-monad ((drv (gexp->derivation "zip-encrypted" exp))
                         (x   (built-derivations (list drv))))
      (return #t))))

(test-assertm "update-zip-checksums, JMOD base offset validated by unzip"
  ;; JMOD files are a 4-byte "JM\\1\\0" prefix followed by a regular ZIP
  ;; archive whose internal offsets are relative to the ZIP payload, not the
  ;; file start.  Verify that update-zip-checksums handles the base-offset
  ;; recovery correctly by creating such a prefixed archive, grafting it,
  ;; fixing CRCs, stripping the prefix, and letting unzip(1) validate.
  (let* ((exp (with-imported-modules '((guix build utils)
                                        (guix crc32)
                                        (guix zip)
                                        (guix build zip-checksums))
               (with-extensions (list guile-bytestructures)
                 #~(begin
                     (use-modules (guix build utils)
                                  (guix build zip-checksums)
                                  (guix zip)
                                  (rnrs bytevectors)
                                  (rnrs io ports))

                     (define %zip-command
                       (string-append #$zip "/bin/zip"))
                     (define %unzip-command
                       (string-append #$unzip "/bin/unzip"))

                     ;; Create a file with a store reference.
                     (mkdir-p "content")
                     (call-with-output-file "content/config.txt"
                       (lambda (port)
                         (format port "/gnu/store/~a-jdk/conf/net~%"
                                 (make-string 32 #\a))))

                     ;; Create a STORED ZIP with zip(1).
                     (invoke %zip-command "-0" "inner.zip" "content/config.txt")

                     ;; Prepend the JMOD magic to make a JMOD-like file.
                     ;; This is exactly how real JMOD files work: the ZIP
                     ;; offsets remain relative to the ZIP payload start.
                     (let* ((zip-bv (call-with-input-file "inner.zip"
                                      get-bytevector-all))
                            (jmod-bv (make-bytevector
                                      (+ 4 (bytevector-length zip-bv)))))
                       (bytevector-u8-set! jmod-bv 0 #x4a)
                       (bytevector-u8-set! jmod-bv 1 #x4d)
                       (bytevector-u8-set! jmod-bv 2 #x01)
                       (bytevector-u8-set! jmod-bv 3 #x00)
                       (bytevector-copy! zip-bv 0 jmod-bv 4
                                         (bytevector-length zip-bv))
                       (call-with-output-file "test.jmod"
                         (lambda (port)
                           (put-bytevector port jmod-bv))))

                     ;; Verify zip-file? recognizes it.
                     (unless (zip-file? "test.jmod")
                       (error "zip-file? does not recognize JMOD"))

                     ;; Verify fold-entries can parse it.
                     (let ((entries
                            (call-with-input-file "test.jmod"
                              (lambda (port)
                                (fold-entries cons '() port)))))
                       (unless (= (length entries) 1)
                         (error "expected 1 entry" (length entries))))

                     ;; Simulate grafting.
                     (let* ((bv  (call-with-input-file "test.jmod"
                                   get-bytevector-all))
                            (old (string->utf8 (make-string 32 #\a)))
                            (new (string->utf8 (make-string 32 #\b)))
                            (len (bytevector-length old)))
                       (let scan ((pos 0))
                         (when (<= (+ pos len) (bytevector-length bv))
                           (let try ((i 0))
                             (cond
                              ((= i len)
                               (bytevector-copy! new 0 bv pos len)
                               (scan (+ pos len)))
                              ((= (bytevector-u8-ref bv (+ pos i))
                                  (bytevector-u8-ref old i))
                               (try (+ i 1)))
                              (else
                               (scan (+ pos 1)))))))
                       (call-with-output-file "test.jmod"
                         (lambda (port)
                           (put-bytevector port bv))))

                     ;; Fix up CRCs.
                     (update-zip-checksums "test.jmod")

                     ;; Validate: strip the 4-byte JMOD prefix and let
                     ;; unzip(1) verify the CRCs of the underlying ZIP.
                     (let* ((jmod-bv (call-with-input-file "test.jmod"
                                       get-bytevector-all))
                            (zip-len (- (bytevector-length jmod-bv) 4))
                            (zip-bv  (make-bytevector zip-len)))
                       (bytevector-copy! jmod-bv 4 zip-bv 0 zip-len)
                       (call-with-output-file "stripped.zip"
                         (lambda (port)
                           (put-bytevector port zip-bv))))
                     (invoke %unzip-command "-t" "stripped.zip")

                     ;; Extract and verify the grafted content.
                     (invoke %unzip-command "-o" "stripped.zip" "-d" "out")
                     (let ((text (call-with-input-file
                                     "out/content/config.txt"
                                   get-string-all)))
                       (unless (string-contains text (make-string 32 #\b))
                         (error "grafted hash not found")))

                     (call-with-output-file #$output
                       (lambda (p) (display #t p))))))))
    (mlet* %store-monad ((drv (gexp->derivation "zip-jmod" exp))
                         (x   (built-derivations (list drv))))
      (return #t))))

(test-assertm "update-zip-checksums, data descriptor CRC is updated"
  ;; When bit 3 of the general-purpose flag is set, the CRC lives in a
  ;; trailing data descriptor, not the local header.  Verify that
  ;; update-zip-checksums writes the CRC to the descriptor (and central
  ;; directory) while leaving the local header CRC at zero.
  ;; We use zip(1) piped through stdout to force streaming mode, which
  ;; produces data descriptors.
  (let* ((exp (with-imported-modules '((guix build utils)
                                        (guix crc32)
                                        (guix zip)
                                        (guix build zip-checksums))
               (with-extensions (list guile-bytestructures)
                 #~(begin
                     (use-modules (guix build utils)
                                  (guix build zip-checksums)
                                  (guix zip)
                                  (rnrs bytevectors)
                                  (rnrs io ports))

                     (use-modules (ice-9 popen))

                     (define %zip-command
                       (string-append #$zip "/bin/zip"))

                     ;; zip(1) uses data descriptors when the output is
                     ;; not seekable.  Writing to stdout ("-" as archive
                     ;; name) triggers this.  See zipup.c:use_descriptors.
                     (mkdir-p "content")
                     (call-with-output-file "content/refs.txt"
                       (lambda (port)
                         (format port "/gnu/store/~a-old/share/data~%"
                                 (make-string 32 #\a))))
                     (let ((pipe (open-pipe* OPEN_READ
                                             %zip-command "-0" "-"
                                             "content/refs.txt")))
                       (call-with-output-file "test.zip"
                         (lambda (out)
                           (let loop ()
                             (let ((bv (get-bytevector-some pipe)))
                               (unless (eof-object? bv)
                                 (put-bytevector out bv)
                                 (loop))))))
                       (unless (zero? (status:exit-val (close-pipe pipe)))
                         (error "zip failed")))

                     ;; Verify the entry has a data descriptor.
                     (let ((entries
                            (call-with-input-file "test.zip"
                              (lambda (port)
                                (fold-entries cons '() port)))))
                       (unless (and (pair? entries)
                                    (zip-entry-has-data-descriptor?
                                     (car entries)))
                         (error "zip did not produce data descriptors")))

                     ;; Simulate grafting.
                     (let* ((bv  (call-with-input-file "test.zip"
                                   get-bytevector-all))
                            (old (string->utf8 (make-string 32 #\a)))
                            (new (string->utf8 (make-string 32 #\b)))
                            (len (bytevector-length old)))
                       (let scan ((pos 0))
                         (when (<= (+ pos len) (bytevector-length bv))
                           (let try ((i 0))
                             (cond
                              ((= i len)
                               (bytevector-copy! new 0 bv pos len)
                               (scan (+ pos len)))
                              ((= (bytevector-u8-ref bv (+ pos i))
                                  (bytevector-u8-ref old i))
                               (try (+ i 1)))
                              (else
                               (scan (+ pos 1)))))))
                       (call-with-output-file "test.zip"
                         (lambda (port)
                           (put-bytevector port bv))))

                     (update-zip-checksums "test.zip")

                     ;; Verify: the data descriptor CRC must be updated,
                     ;; the local header CRC must remain zero (bit 3 set),
                     ;; and the central directory CRC must be updated.
                     (let ((entries
                            (call-with-input-file "test.zip"
                              (lambda (port)
                                (fold-entries cons '() port)))))
                       (let* ((entry (car entries))
                              (bv (call-with-input-file "test.zip"
                                    get-bytevector-all))
                              (local-crc
                               (bytevector-u32-ref
                                bv (zip-entry-local-crc-position entry)
                                (endianness little)))
                              (dd-crc
                               (bytevector-u32-ref
                                bv
                                (zip-entry-data-descriptor-crc-position entry)
                                (endianness little)))
                              (cd-crc
                               (bytevector-u32-ref
                                bv
                                (zip-entry-central-directory-crc-position
                                 entry)
                                (endianness little))))
                         (unless (and (zero? local-crc)
                                      (= dd-crc cd-crc)
                                      (not (zero? dd-crc)))
                           (error "data descriptor CRC not updated correctly"
                                  local-crc dd-crc cd-crc))))

                     (call-with-output-file #$output
                       (lambda (p) (display #t p))))))))
    (mlet* %store-monad ((drv (gexp->derivation "zip-datadesc" exp))
                         (x   (built-derivations (list drv))))
      (return #t))))

(test-assertm "update-zip-checksums, jar(1) archive validated by jar"
  ;; Create a JAR with jar(1), simulate grafting a stored resource,
  ;; fix up CRCs, then let jar(1) validate the result.
  (let* ((exp (with-imported-modules '((guix build utils)
                                        (guix crc32)
                                        (guix zip)
                                        (guix build zip-checksums))
               (with-extensions (list guile-bytestructures)
                 #~(begin
                     (use-modules (guix build utils)
                                  (guix build zip-checksums)
                                  (rnrs bytevectors)
                                  (rnrs io ports))

                     (define %jar-command
                       (string-append #$openjdk:jdk "/bin/jar"))

                     ;; Create a resource file with a store reference.
                     (call-with-output-file "config.properties"
                       (lambda (port)
                         (format port "path=/gnu/store/~a-dep/share/lib~%"
                                 (make-string 32 #\a))))

                     ;; Create a JAR with no compression (stored).
                     (invoke %jar-command "c0f" "test.jar" "config.properties")

                     ;; Simulate grafting.
                     (let* ((bv  (call-with-input-file "test.jar"
                                   get-bytevector-all))
                            (old (string->utf8 (make-string 32 #\a)))
                            (new (string->utf8 (make-string 32 #\b)))
                            (len (bytevector-length old)))
                       (let scan ((pos 0))
                         (when (<= (+ pos len) (bytevector-length bv))
                           (let try ((i 0))
                             (cond
                              ((= i len)
                               (bytevector-copy! new 0 bv pos len)
                               (scan (+ pos len)))
                              ((= (bytevector-u8-ref bv (+ pos i))
                                  (bytevector-u8-ref old i))
                               (try (+ i 1)))
                              (else
                               (scan (+ pos 1)))))))
                       (call-with-output-file "test.jar"
                         (lambda (port)
                           (put-bytevector port bv))))

                     ;; Fix up CRCs.
                     (update-zip-checksums "test.jar")

                     ;; Validate with jar: listing or extracting a corrupt
                     ;; JAR fails.  (unzip -t is not used here because it
                     ;; chokes on JAR-specific extra-field entries.)
                     (invoke %jar-command "tf" "test.jar")

                     ;; Extract and verify grafted content.
                     (invoke %jar-command "xf" "test.jar" "config.properties")
                     (let ((text (call-with-input-file "config.properties"
                                   get-string-all)))
                       (unless (string-contains text (make-string 32 #\b))
                         (error "grafted hash not found in JAR entry")))

                     (call-with-output-file #$output
                       (lambda (p) (display #t p))))))))
    (mlet* %store-monad ((drv (gexp->derivation "zip-jar" exp))
                         (x   (built-derivations (list drv))))
      (return #t))))

(test-assertm "update-zip-checksums, jmod(1) archive validated by jmod"
  ;; Create a JMOD with jmod(1), then repack it the way Guix does.
  ;;
  ;; OpenJDK's 'jmod create' always uses DEFLATED compression (it calls
  ;; ZipOutputStream.setLevel, not setMethod).  However, the Guix openjdk
  ;; package repacks every JMOD for reproducibility: it unpacks with
  ;; unzip(1), resets timestamps, repacks with 'zip -0' (STORED), and
  ;; prepends the 4-byte "JM\1\0" magic.  See gnu/packages/java.scm.
  ;;
  ;; This test reproduces that exact pipeline, then simulates grafting,
  ;; fixes CRCs, and validates with both jmod(1) and unzip(1).  This is
  ;; the structure that actually gets grafted in production.
  (let* ((exp (with-imported-modules '((guix build utils)
                                        (guix crc32)
                                        (guix zip)
                                        (guix build zip-checksums))
               (with-extensions (list guile-bytestructures)
                 #~(begin
                     (use-modules (guix build utils)
                                  (guix build zip-checksums)
                                  (guix zip)
                                  (rnrs bytevectors)
                                  (rnrs io ports))

                     (define %javac-command
                       (string-append #$openjdk:jdk "/bin/javac"))
                     (define %jmod-command
                       (string-append #$openjdk:jdk "/bin/jmod"))
                     (define %zip-command
                       (string-append #$zip "/bin/zip"))
                     (define %unzip-command
                       (string-append #$unzip "/bin/unzip"))

                     ;; Step 1: Create a JMOD with jmod(1).
                     (call-with-output-file "module-info.java"
                       (lambda (port)
                         (display "module test.module {}\n" port)))
                     (mkdir-p "classes")
                     (invoke %javac-command "-d" "classes" "module-info.java")

                     (mkdir-p "conf")
                     (call-with-output-file "conf/settings.cfg"
                       (lambda (port)
                         (format port "prefix=/gnu/store/~a-jdk21~%"
                                 (make-string 32 #\a))))

                     (invoke %jmod-command "create"
                             "--class-path" "classes"
                             "--config" "conf"
                             "original.jmod")

                     ;; Step 2: Repack exactly as Guix does in the JMOD path of
                     ;; gnu/packages/java.scm.  Keep this helper in sync with
                     ;; that code so order- and metadata-sensitive archive
                     ;; details do not silently drift between production and
                     ;; this regression test.
                     (define (repack-archive archive)
                       (let* ((archive (canonicalize-path archive))
                              (dir (canonicalize-path
                                    (mkdtemp "zip-archive.XXXXXX"))))
                         (call-with-input-file archive
                           (lambda (in)
                             (call-with-output-file (string-append dir "/archive.zip")
                               (lambda (out)
                                 (put-bytevector out (get-bytevector-all in))))))
                         (with-directory-excursion dir
                           (invoke %unzip-command "-q" "archive.zip")
                           (delete-file "archive.zip")
                           ;; Copied from the local 'reset-file-timestamp'
                           ;; helper in gnu/packages/java.scm's JMOD repack
                           ;; pipeline.
                           (let ((reset-file-timestamp
                                  (lambda (file)
                                    (let ((s (lstat file)))
                                      (unless (eq? (stat:type s) 'symlink)
                                        (utime file 0 0 0 0))))))
                             (for-each reset-file-timestamp
                                       (find-files dir #:directories? #t))))
                         (with-directory-excursion dir
                           (let ((files (find-files "." #:directories? #t)))
                             (apply invoke %zip-command "-0" "-X" archive files)))))

                     (define (repack-jmod input output)
                       (let ((header #vu8(#x4a #x4d #x01 #x00)))
                         (call-with-input-file input
                           (lambda (port)
                             (let ((magic (get-bytevector-n port
                                                            (bytevector-length header))))
                               (unless (equal? magic header)
                                 (error "invalid JMOD header" magic))
                               (call-with-output-file "repacked.zip"
                                 (lambda (out)
                                   (put-bytevector out (get-bytevector-all port)))))))
                         (repack-archive "repacked.zip")
                         (let ((zip-bv (call-with-input-file "repacked.zip"
                                         get-bytevector-all)))
                           (call-with-output-file output
                             (lambda (port)
                               (put-bytevector port header)
                               (put-bytevector port zip-bv))))))

                     (repack-jmod "original.jmod" "test.jmod")

                     ;; Verify zip-file? recognizes it and entries are
                     ;; STORED (as they are in production Guix JMODs).
                     (unless (zip-file? "test.jmod")
                       (error "zip-file? does not recognize JMOD"))
                     (call-with-input-file "test.jmod"
                       (lambda (port)
                         (fold-entries
                          (lambda (entry result)
                            (unless (zip-entry-stored? entry)
                              (error "expected STORED entry"
                                     (utf8->string
                                      (zip-entry-name entry))))
                            result)
                          #t port)))

                     ;; Step 3: Simulate grafting.
                     (let* ((bv  (call-with-input-file "test.jmod"
                                   get-bytevector-all))
                            (old (string->utf8 (make-string 32 #\a)))
                            (new (string->utf8 (make-string 32 #\b)))
                            (len (bytevector-length old)))
                       (let scan ((pos 0))
                         (when (<= (+ pos len) (bytevector-length bv))
                           (let try ((i 0))
                             (cond
                              ((= i len)
                               (bytevector-copy! new 0 bv pos len)
                               (scan (+ pos len)))
                              ((= (bytevector-u8-ref bv (+ pos i))
                                  (bytevector-u8-ref old i))
                               (try (+ i 1)))
                              (else
                               (scan (+ pos 1)))))))
                       (call-with-output-file "test.jmod"
                         (lambda (port)
                           (put-bytevector port bv))))

                     ;; Step 4: Fix up CRCs.
                     (update-zip-checksums "test.jmod")

                     ;; Step 5: Validate with jmod(1) and unzip(1).  Keep the
                     ;; repack logic above identical to gnu/packages/java.scm;
                     ;; inspect content through the stripped ZIP so this test
                     ;; continues to exercise the production JMOD archive shape
                     ;; rather than a normalized test-only variant.
                     (invoke %jmod-command "list" "test.jmod")

                     ;; Validate by stripping the JMOD prefix and
                     ;; running unzip -t on the underlying ZIP.
                     (let* ((jmod-bv (call-with-input-file "test.jmod"
                                       get-bytevector-all))
                            (zip-len (- (bytevector-length jmod-bv) 4))
                            (zip-bv  (make-bytevector zip-len)))
                       (bytevector-copy! jmod-bv 4 zip-bv 0 zip-len)
                       (call-with-output-file "stripped.zip"
                         (lambda (port)
                           (put-bytevector port zip-bv))))
                     (invoke %unzip-command "-t" "stripped.zip")

                     ;; Verify grafted content.
                     (mkdir-p "extracted")
                     (invoke %unzip-command "-q" "stripped.zip"
                             "conf/settings.cfg" "-d" "extracted")
                     (let ((text (call-with-input-file
                                     "extracted/conf/settings.cfg"
                                   get-string-all)))
                       (unless (string-contains text (make-string 32 #\b))
                         (error "grafted hash not found in JMOD entry")))

                     (call-with-output-file #$output
                       (lambda (p) (display #t p))))))))
    (mlet* %store-monad ((drv (gexp->derivation "zip-jmod-real" exp))
                         (x   (built-derivations (list drv))))
      (return #t))))

(test-end "zip")
