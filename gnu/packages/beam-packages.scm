;;; GNU Guix --- Functional package management for GNU
;;; Copyright © 2025, 2026 Igorj Gorjaĉev <igor@goryachev.org>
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

(define-module (gnu packages beam-packages)
  #:use-module (guix gexp)
  #:use-module (guix packages)
  #:use-module (guix download)
  #:use-module (guix git-download)
  #:use-module (guix build-system mix)
  #:use-module (guix build-system rebar)
  #:use-module (gnu packages beam-sources)
  #:export (lookup-beam-inputs))

;;;
;;; This file is managed by ‘guix import’.  Do NOT add definitions manually.
;;;
;;; BEAM libraries fetched from hex.pm and other sources.
;;;

(define aaaa-separator 'begin-of-beam-packages)

(define beam-benchee-1.3.1
  (hexpm-source "benchee" "benchee" "1.3.1"
                "0vf53jng8sr6j2il3gariy3n446p4zzcp3ls634920qxx9c4q8kn"))

(define beam-briefly-0.5.1
  (hexpm-source "briefly" "briefly" "0.5.1"
                "0myb2nyl2h0l2mgnvkb8zili9g64jc4j0c9cv7hb9dyq5allls5x"))

(define beam-bunt-1.0.0
  (hexpm-source "bunt" "bunt" "1.0.0"
                "1ddnkg6w3iqzb8z18b7sr7jlmmbn9rf77w4nh1mzmxm512m8cpyw"))

(define beam-burrito-1.5.0
  (hexpm-source "burrito" "burrito" "1.5.0"
                "1yp5f7cicp2zfj8lplkgpwdd8k0bvw1kxnj85f3379zzggdanq9q"))

(define beam-castore-1.0.12
  (hexpm-source "castore" "castore" "1.0.12"
                "0962c2cnb7l7am2n9wn18xxvbwbvp6alx6s4r6h5n1c645mjijix"))

(define beam-credo-1.7.15
  (hexpm-source "credo" "credo" "1.7.15"
                "01snbhibz43say73689847drb0qvi2q1w7lzha0p9sizx92qc7i9"))

(define beam-deep-merge-1.0.0
  (hexpm-source "deep_merge" "deep_merge" "1.0.0"
                "0c2li2a3hxcc05nwvy4kpsal0315yk900kxyybld972b15gqww6f"))

(define beam-deps-nix-2.4.0
  (hexpm-source "deps_nix" "deps_nix" "2.4.0"
                "039pfblzjckapp6q04rfqbk57mv42dgn20d3smzn5n0nnxwkz58g"))

(define beam-dialyxir-1.4.5
  (hexpm-source "dialyxir" "dialyxir" "1.4.5"
                "1hrmbpmvk9bb3wyfx43n63ws1sjwvyi4ychbbkdm1iq7h6xhiyxh"))

(define beam-elixir-sense-snapshot.e3ddc40
  (origin
    (method git-fetch)
    (uri (git-reference
          (url "https://github.com/elixir-lsp/elixir_sense.git")
          (commit "e3ddc403554050221a2fd19a10a896fa7525bc02")))
    (file-name (git-file-name "beam-elixir-sense" "snapshot.e3ddc40"))
    (sha256 (base32 "1hq3gs3x6v0ffc42p1av2g5a51amhi8yq3icp5d6q2vfwzmdrks6"))))

(define beam-erlex-0.2.7
  (hexpm-source "erlex" "erlex" "0.2.7"
                "1c7gcm9nhf7m3pq0776sav744ak1sph63shcpzvc6i58s5wmzn9y"))

(define beam-file-system-1.1.1
  (hexpm-source "file_system" "file_system" "1.1.1"
                "0pbsz3w7hsvlyzwa0qp203hhga9ss39sk9whn3psw9p5vybzy5bs"))

(define beam-finch-0.20.0
  (hexpm-source "finch" "finch" "0.20.0"
                "1qifkgx4a876pqqf8qqvkbd8k3ivj0y0jdm9rfzsllfhfhd16n16"))

(define beam-gen-lsp-0.11.3
  (hexpm-source "gen_lsp" "gen_lsp" "0.11.3"
                "1jqrs1gli3z5hi4sa3f9m5dphdv80rlxy3rss48n7ifb0r5xwx56"))

(define beam-hpax-1.0.3
  (hexpm-source "hpax" "hpax" "1.0.3"
                "0jpkgn2abg0pr1anw7p9v3dkbbwlx243b92brv11hncdz8f6xawf"))

(define beam-jason-1.4.4
  (hexpm-source "jason" "jason" "1.4.4"
                "0fqbr5n5z3cya8a7i9i1kb38wsi314sccnymjjgmk57hj6mhrsy5"))

(define beam-mime-2.0.6
  (hexpm-source "mime" "mime" "2.0.6"
                "0ghmkcyx3lcgzrjasf51k42d628fiqzn9hxai5rp8vdjlrim7569"))

(define beam-mime-2.0.7
  (hexpm-source "mime" "mime" "2.0.7"
                "1k8cx1qwgwshc3gx4hg2w9r9cvgb8pj6rdy5zwin1qcy7671hwb1"))

(define beam-mint-1.7.1
  (hexpm-source "mint" "mint" "1.7.1"
                "06r3kb9vkzpx8lgp6fjngaxz9hzidl8sw91hxvfh2hzjs2ja1szw"))

(define beam-nimble-options-1.1.1
  (hexpm-source "nimble_options" "nimble_options" "1.1.1"
                "0i0bcmpsc02ga2llakgcvnw734rqn2dzx0j8k2vc8hllr9q286w2"))

(define beam-nimble-parsec-1.2.3
  (hexpm-source "nimble_parsec" "nimble_parsec" "1.2.3"
                "1c3hnppmjkwnqrc9vvm72kpliav0mqyyk4cjp7vsqccikgiqkmy8"))

(define beam-nimble-pool-1.1.0
  (hexpm-source "nimble_pool" "nimble_pool" "1.1.0"
                "0fl1w156s4n0pa1vrrnsq2n97jga308hq8xdg8gvhz8r6imlwbmg"))

(define beam-patch-0.15.0
  (hexpm-source "patch" "patch" "0.15.0"
                "13g5fzxp7svpfzi6xmafdp3183bhaxzjzkminbv943mkaydxznp8"))

(define beam-path-glob-0.2.0
  (hexpm-source "path_glob" "path_glob" "0.2.0"
                "1g3y5spczs5l9d2qkmph2m7zc581j4yik5cz30d9l5jk8p5r89dy"))

(define beam-phoenix-1.7.21
  (hexpm-source "phoenix" "phoenix" "1.7.21"
                "1j8bvmdhkj0ynsqvsx30pc574b18y85jhz9a67nnz9fbhr7wwv9k"))

(define beam-phoenix-1.8.3
  (hexpm-source "phoenix" "phoenix" "1.8.3"
                "1v6ah1yg44w64kk0dnrqahg2yiizrh55knckprw5n59frjary5in"))

(define beam-phoenix-html-4.2.1
  (hexpm-source "phoenix_html" "phoenix_html" "4.2.1"
                "0lz04g7h49x9rg4k3l6zz29va84fxy62m3xfb7cmswg21880iwfg"))

(define beam-phoenix-html-4.3.0
  (hexpm-source "phoenix_html" "phoenix_html" "4.3.0"
                "1bcp0kri8fh6ygs6js3ppja9sxmy3fc6m94iyxsz1c5sg052kaiy"))

(define beam-phoenix-live-view-1.0.9
  (hexpm-source "phoenix_live_view" "phoenix_live_view" "1.0.9"
                "1rd21g221fdk0qa5azmhqh58si944zrhiq882vh40hslr17b1k0x"))

(define beam-phoenix-live-view-1.1.19
  (hexpm-source "phoenix_live_view" "phoenix_live_view" "1.1.19"
                "0cjx8p2chd63mbqljsccckjrrnvnzsfx02hz8ddjlmi1ddykbbfm"))

(define beam-phoenix-pubsub-2.1.3
  (hexpm-source "phoenix_pubsub" "phoenix_pubsub" "2.1.3"
                "00p5dvizhawhqbia2cakdn4whaxsm2adq3lzfn3b137xvk0np85v"))

(define beam-phoenix-pubsub-2.2.0
  (hexpm-source "phoenix_pubsub" "phoenix_pubsub" "2.2.0"
                "15iyzxh99b061jlcn506brva1fvkvs7ndnfgcfgh6dkipyji7hxd"))

(define beam-phoenix-template-1.0.4
  (hexpm-source "phoenix_template" "phoenix_template" "1.0.4"
                "01j28jf0q1h5pk9ndf7s6jx9m489jyf24byabjpkyxf6wpq8231c"))

(define beam-plug-1.17.0
  (hexpm-source "plug" "plug" "1.17.0"
                "1g76n5asy8vzg2wdcncxhdj10h6g3zhvgl11b85a0s9acm320sgn"))

(define beam-plug-1.19.1
  (hexpm-source "plug" "plug" "1.19.1"
                "0qhya5lf32rbadzdsl9n0s0742rhz6m64s4i8q0x7mgnm0bh02jn"))

(define beam-plug-crypto-2.1.0
  (hexpm-source "plug_crypto" "plug_crypto" "2.1.0"
                "1yn44iw4688lbqwzap2wp55hxrhs8b28n0r61z7gif1hn2j1c4hk"))

(define beam-plug-crypto-2.1.1
  (hexpm-source "plug_crypto" "plug_crypto" "2.1.1"
                "0z1424zcywdg47wsbvhmdbrngbz4lzhzsbv1jza8n774zzkbqw34"))

(define beam-quokka-2.12.1
  (hexpm-source "quokka" "quokka" "2.12.1"
                "1bka2vl8pzgmldbk7hwm91g18vlzpzvd496ifzir0pk2i638pczm"))

(define beam-refactorex-0.1.52
  (hexpm-source "refactorex" "refactorex" "0.1.52"
                "1l4l1j836i08qrwi4ysh9l01vmk704w47r6kssalc7yd79ngw9s9"))

(define beam-req-0.5.15
  (hexpm-source "req" "req" "0.5.15"
                "0lqcxyr5wzml8p0bnn0bqx936scigr2qb5zd7j4nfm6nz8sklld6"))

(define beam-schematic-0.2.1
  (hexpm-source "schematic" "schematic" "0.2.1"
                "1cdkf6jn9ljwc5s10lgwkmyq1fyq7wkd871071hh0f0yj9jms98b"))

(define beam-sourceror-1.10.1
  (hexpm-source "sourceror" "sourceror" "1.10.1"
                "12551dvqmvi46qwsxs031q749jzj9s45ppr07qgcsr9qv5wk13r8"))

(define beam-spitfire-0.3.10
  (hexpm-source "spitfire" "spitfire" "0.3.10"
                "0rwjpk1c32lia7jkvvbs434vm5dm3z8d570rfsf28ra1xdvmyska"))

(define beam-statistex-1.0.0
  (hexpm-source "statistex" "statistex" "1.0.0"
                "09vcm2sz2llv00cm7krkx3n5r8ra1b42zx9gfjs8l0imf3p8p7gz"))

(define beam-stream-data-1.1.3
  (hexpm-source "stream_data" "stream_data" "1.1.3"
                "0834lshp7vn7ayf86hzp8hpaawkncq2jj9sg3inf4jypfazb57l5"))

(define beam-stream-data-1.2.0
  (hexpm-source "stream_data" "stream_data" "1.2.0"
                "1vd9i4zvg4nwk0bf17yss4r4pcd58f4zdva38qqj0sa6wdp58p7b"))

(define beam-telemetry-1.3.0
  (hexpm-source "telemetry" "telemetry" "1.3.0"
                "1rkrbf3z7my9dsz9km7077anp6f0nyapmf5lyij3grnv364zq5bh"))

(define beam-typed-struct-0.3.0
  (hexpm-source "typed_struct" "typed_struct" "0.3.0"
                "0v8v3l8j7g3ran3f9gc2nc1mkj6kwfdr6kshm2cf3r0zlv1xa2y5"))

(define beam-websock-0.5.3
  (hexpm-source "websock" "websock" "0.5.3"
                "0lxlp1h18595nqczfg15iy34kw5xbbab3yk6ml9cf8mcgwyla1b1"))

(define beam-websock-adapter-0.5.8
  (hexpm-source "websock_adapter" "websock_adapter" "0.5.8"
                "10ip7zyvb5nb9qyl9vmw8npk3kk79qcssh2iyfsi48jmclc9lnri"))

(define beam-websock-adapter-0.5.9
  (hexpm-source "websock_adapter" "websock_adapter" "0.5.9"
                "023aszpalbq7zvk8fgcs1fzh7a3m1li734waynh1hg5dmp4xad2m"))

(define cccc-separator 'end-of-beam-packages)


;;;
;;; BEAM inputs.
;;;

(define-beam-inputs lookup-beam-inputs
                    (expert =>
                            (list beam-briefly-0.5.1
                                  beam-bunt-1.0.0
                                  beam-burrito-1.5.0
                                  beam-credo-1.7.15
                                  beam-deps-nix-2.4.0
                                  beam-dialyxir-1.4.5
                                  beam-elixir-sense-snapshot.e3ddc40
                                  beam-erlex-0.2.7
                                  beam-file-system-1.1.1
                                  beam-finch-0.20.0
                                  beam-gen-lsp-0.11.3
                                  beam-hpax-1.0.3
                                  beam-jason-1.4.4
                                  beam-mime-2.0.7
                                  beam-mint-1.7.1
                                  beam-nimble-options-1.1.1
                                  beam-nimble-parsec-1.2.3
                                  beam-nimble-pool-1.1.0
                                  beam-patch-0.15.0
                                  beam-path-glob-0.2.0
                                  beam-phoenix-1.8.3
                                  beam-phoenix-html-4.3.0
                                  beam-phoenix-live-view-1.1.19
                                  beam-phoenix-pubsub-2.2.0
                                  beam-phoenix-template-1.0.4
                                  beam-plug-1.19.1
                                  beam-plug-crypto-2.1.1
                                  beam-quokka-2.12.1
                                  beam-refactorex-0.1.52
                                  beam-req-0.5.15
                                  beam-schematic-0.2.1
                                  beam-sourceror-1.10.1
                                  beam-spitfire-0.3.10
                                  beam-telemetry-1.3.0
                                  beam-typed-struct-0.3.0
                                  beam-websock-0.5.3
                                  beam-websock-adapter-0.5.9))
                    (expert-engine =>
                                   (list beam-briefly-0.5.1
                                         beam-bunt-1.0.0
                                         beam-castore-1.0.12
                                         beam-credo-1.7.15
                                         beam-deps-nix-2.4.0
                                         beam-dialyxir-1.4.5
                                         beam-elixir-sense-snapshot.e3ddc40
                                         beam-erlex-0.2.7
                                         beam-file-system-1.1.1
                                         beam-gen-lsp-0.11.3
                                         beam-hpax-1.0.3
                                         beam-jason-1.4.4
                                         beam-mime-2.0.6
                                         beam-mint-1.7.1
                                         beam-nimble-options-1.1.1
                                         beam-nimble-parsec-1.2.3
                                         beam-patch-0.15.0
                                         beam-path-glob-0.2.0
                                         beam-phoenix-1.7.21
                                         beam-phoenix-html-4.2.1
                                         beam-phoenix-live-view-1.0.9
                                         beam-phoenix-pubsub-2.1.3
                                         beam-phoenix-template-1.0.4
                                         beam-plug-1.17.0
                                         beam-plug-crypto-2.1.0
                                         beam-quokka-2.12.1
                                         beam-refactorex-0.1.52
                                         beam-schematic-0.2.1
                                         beam-sourceror-1.10.1
                                         beam-spitfire-0.3.10
                                         beam-stream-data-1.2.0
                                         beam-telemetry-1.3.0
                                         beam-typed-struct-0.3.0
                                         beam-websock-0.5.3
                                         beam-websock-adapter-0.5.8))
                    (expert-forge =>
                                  (list beam-benchee-1.3.1
                                        beam-briefly-0.5.1
                                        beam-bunt-1.0.0
                                        beam-credo-1.7.15
                                        beam-deep-merge-1.0.0
                                        beam-deps-nix-2.4.0
                                        beam-dialyxir-1.4.5
                                        beam-erlex-0.2.7
                                        beam-file-system-1.1.1
                                        beam-gen-lsp-0.11.3
                                        beam-hpax-1.0.3
                                        beam-jason-1.4.4
                                        beam-mint-1.7.1
                                        beam-nimble-options-1.1.1
                                        beam-patch-0.15.0
                                        beam-quokka-2.12.1
                                        beam-schematic-0.2.1
                                        beam-sourceror-1.10.1
                                        beam-spitfire-0.3.10
                                        beam-statistex-1.0.0
                                        beam-stream-data-1.1.3
                                        beam-telemetry-1.3.0
                                        beam-typed-struct-0.3.0)))
