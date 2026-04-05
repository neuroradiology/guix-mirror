;;; GNU Guix --- Functional package management for GNU
;;; Copyright © 2026 Constantin Tarasov <tarcv@proton.me>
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

(define-module (gnu packages groovy-xyz)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix packages)
  #:use-module (guix git-download)
  #:use-module (guix utils)
  #:use-module (guix gexp)
  #:use-module (guix build-system ant)
  #:use-module (gnu packages)
  #:use-module (gnu packages groovy)
  #:use-module (gnu packages java))

(define-public setup-build-and-check-with-groovyc
  (lambda _
    '(lambda _
       (substitute* "build.xml"
         (("(<javac([^>]+))(/>|>(([^/]+(/[^j])?)*)</javac>)"
           _ prefix args _ body)
          (string-append
           "<taskdef name=\"groovyc\""
           " classname=\"org.codehaus.groovy.ant.Groovyc\""
           " classpathref=\"classpath\"/>"
           "<groovyc " args " fork=\"true\">"
           body
           "<javac debug=\"true\" " args ">"
           body
           "</javac></groovyc>"))))))

(define (extract-major-version version)
  (car (string-split version #\.)))
(define-public groovy-spock-core
  (package
    (name "groovy-spock-core")
    (version "2.3")
    (source
      (origin
        (method git-fetch)
        (uri (git-reference
               (url "https://github.com/spockframework/spock/")
               (commit (string-append "spock-" version))))
        (file-name (git-file-name name version))
        (sha256 (base32 "0xjd6r112nw73rajhyycpp31agwsdapayn3mnwg4pyg1aclprlff"))
        (modules '((guix build utils)))
        (patches (search-patches "groovy-spock-core-groovy-before-3.0.6.patch"
                                 "groovy-spock-core-no-h2.patch"))
        (snippet '(begin
                    (for-each delete-file
                      (find-files "." ".*\\.(a|class|exe|jar|so|zip)$"))))))
    (build-system ant-build-system)
    (native-inputs
     (list
      ant-junitlauncher
      groovy-ant
      groovy-test
      java-jetbrains-annotations
      java-asm-8
      java-byte-buddy-dep
      java-cglib
      java-junit-platform-testkit-5
      java-objenesis))
    (propagated-inputs
     (list
      groovy
      java-hamcrest-library
      java-junit-platform-engine-5))
    (arguments
      `(#:ant ,ant/java8 ; required for ant-junitlauncher
        #:jar-name "spock-core.jar"
        #:source-dir "spock-core/src/main"
        #:test-dir "spock-specs/src/test"
        #:phases
        (modify-phases %standard-phases
          (add-before 'build 'add-manifest-attributes
            ,(add-manifest-attributes
              `'(("Automatic-Module-Name" . "org.spockframework.core"))))
          (add-before 'build 'setup-build-and-check-with-groovyc
            ,(setup-build-and-check-with-groovyc))
          (add-after 'build 'build-resources
            (lambda _
              (let ((groovy-major-version
                     ,(extract-major-version
                       (package-version (this-package-input "groovy")))))
                (substitute* (find-files "spock-core/src/main/resources" ".*")
                  (("@version@")
                   (string-append
                    ,version "-groovy-" groovy-major-version ".0"))
                  (("@minGroovyVersion@")
                   (string-append groovy-major-version ".0.0"))
                  (("@maxGroovyVersion@")
                   (string-append groovy-major-version ".9.99"))))
              (copy-recursively "spock-core/src/main/resources" "build/classes")
              (invoke "ant"
                      (string-append
                       "-Dant.executor.class="
                       "org.apache.tools.ant.helper.IgnoreDependenciesExecutor")
                      "jar")))
          (add-before 'check 'configure-check
            ,(setup-check-with-junit-platform
              #:jvmargs ''("-Dorg.spockframework.mock.testType=all")))
          (add-before 'check 'remove-incompatible-tests
            (lambda _
              (delete-file ; depends on h2database
               (string-append "spock-specs/src/test/groovy/org/spockframework"
                              "/smoke/parameterization/SqlDataSource.groovy"))))
          (add-before 'check 'copy-tests
            (lambda _
              (copy-recursively "spock-specs/src/test-groovy-ge-3.0"
                                "spock-specs/src/test") ; for Groovy >= 3.0
              (copy-recursively "spock-specs/mock-integration/src/test"
                                "spock-specs/src/test")))
          (add-before 'install 'generate-pom.xml
            (generate-pom.xml
             "pom.xml"
             "org.spockframework" "spock-core"
             (string-append
              ,version "-groovy-"
              ,(extract-major-version
                (package-version (this-package-input "groovy")))
              ".0")
             #:dependencies
             '(("org.codehaus.groovy" "groovy"
                ,(package-version (this-package-input "groovy")))
               ("org.hamcrest" "hamcrest-library"
                ,(package-version (this-package-input "java-hamcrest-library")))
               ("org.junit.platform" "junit-platform-engine"
                ,(package-version
                  (this-package-input "java-junit-platform-engine"))))))
          (replace 'install
            (install-from-pom "pom.xml")))))
    (home-page "https://spockframework.org/")
    (synopsis
     "BDD-style testing and specification framework for Java and Groovy
 applications")
    (description "Spock is a testing and specification framework for Java and
 Groovy applications.
 Its goal is to have beautiful and highly expressive specification language.
 This is the core framework module - the only mandatory module.")
    (license license:asl2.0)))

(define-public groovy-spock-junit4
  (let ((base groovy-spock-core))
    (package
      (inherit base)
      (name "groovy-spock-junit4")
      (source
       (origin
         (inherit (package-source base))
         (patches '())))
      (native-inputs
       (list
        ant-junitlauncher
        groovy-ant
        groovy-test
        java-jetbrains-annotations
        java-junit-platform-testkit-5))
      (propagated-inputs (list java-junit groovy-spock-core))
      (arguments
       `(#:ant ,ant/java8 ; required for ant-junitlauncher
         #:jar-name "spock-junit4.jar"
         #:source-dir "spock-junit4/src/main"
         #:test-dir "spock-junit4/src/test"
         #:phases
         (modify-phases %standard-phases
           (add-before 'build 'add-manifest-attributes
             ,(add-manifest-attributes
               `'(("Automatic-Module-Name" . "org.spockframework.junit4"))))
          (add-before 'build 'setup-build-and-check-with-groovyc
            ,(setup-build-and-check-with-groovyc))
           (add-before 'build 'copy-resources
             (lambda _
               (copy-recursively "spock-junit4/src/main/resources"
                                 "build/classes")))
           (add-before 'check 'configure-check
             ,(setup-check-with-junit-platform))
           (add-before 'check 'copy-tests
             (lambda _
               ;; for Groovy <= 3.0
               (copy-recursively
                "spock-junit4/src/test-groovy-le-3.0"
                "spock-junit4/src/test")))
           (add-before 'install 'generate-pom.xml
             (generate-pom.xml
              "pom.xml"
              "org.spockframework"
              "spock-junit4"
              (string-append
               ,(package-version groovy-spock-core)
               "-groovy-"
               ,(extract-major-version
                 (package-version (car
                                   (assoc-ref
                                    (package-propagated-inputs base)
                                    "groovy"))))
               ".0")))
           (replace 'install
             (install-from-pom "pom.xml")))))
      (description "Spock is a testing and specification framework for Java and
 Groovy applications.
 Its goal is to have beautiful and highly expressive specification language.
 This package provides JUnit 4 support useful for migrating from Spock 1."))))
