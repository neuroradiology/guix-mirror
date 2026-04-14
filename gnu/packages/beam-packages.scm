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

(define beam-base64url-1.0.1
  (hexpm-source "base64url" "base64url" "1.0.1"
                "0p4zf53v86zfpnk3flinjnk6cx9yndsv960386qaj0hsfgaavczr"))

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

(define beam-cache-tab-1.0.33
  (hexpm-source "cache_tab" "cache_tab" "1.0.33"
                "002rqgikbdnzfkzw4n2wi6k03155pcqf4j68w2mjmcjhn2g00n22"))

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

(define beam-eimp-1.0.26
  (hexpm-source "eimp" "eimp" "1.0.26"
                "0k04abnna5vqd0r248car4xkfjc83p5z0iqy4w7w9pxrfa2lwvfr"))

(define beam-elixir-sense-snapshot.e3ddc40
  (origin
    (method git-fetch)
    (uri (git-reference
          (url "https://github.com/elixir-lsp/elixir_sense.git")
          (commit "e3ddc403554050221a2fd19a10a896fa7525bc02")))
    (file-name (git-file-name "beam-elixir-sense" "snapshot.e3ddc40"))
    (sha256 (base32 "1hq3gs3x6v0ffc42p1av2g5a51amhi8yq3icp5d6q2vfwzmdrks6"))))

(define beam-epam-1.0.14
  (hexpm-source "epam" "epam" "1.0.14"
                "12frsirp8m0ajdb19xi1g86zghhgvld5cgw459n2m9w553kljd1g"))

(define beam-eredis-1.7.1
  (hexpm-source "eredis" "eredis" "1.7.1"
                "1h9wihjqs4fmgr5ihqpisf7k99h006dsf71lygp5zmgycv2m8avw"))

(define beam-erlex-0.2.7
  (hexpm-source "erlex" "erlex" "0.2.7"
                "1c7gcm9nhf7m3pq0776sav744ak1sph63shcpzvc6i58s5wmzn9y"))

(define beam-esip-1.0.59
  (hexpm-source "esip" "esip" "1.0.59"
                "1rpvsfm5y932wfra1mvkqhdabikmwqlh65bky52b3h4x6hy2xpqb"))

(define beam-ezlib-1.0.15
  (hexpm-source "ezlib" "ezlib" "1.0.15"
                "1arfjvipmfvz52szlsy6gn4s1x25spip6gljwv7za6jj29nbl56x"))

(define beam-fast-tls-1.1.25
  (hexpm-source "fast_tls" "fast_tls" "1.1.25"
                "08d894ckv6flwagngk5zwmgrwxz7nmrycsxap010wrqffjsq7qar"))

(define beam-fast-xml-1.1.57
  (hexpm-source "fast_xml" "fast_xml" "1.1.57"
                "0fcwj8yifwhr5m5maqa0ifwp7vad05d67ayxsmky9bxcmn84xhzf"))

(define beam-fast-yaml-1.0.39
  (hexpm-source "fast_yaml" "fast_yaml" "1.0.39"
                "13d7n1zjgvnkrxjk7riignqssrh952hs5x259vb6k4ibksmvkir4"))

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

(define beam-idna-6.1.1
  (hexpm-source "idna" "idna" "6.1.1"
                "1sjcjibl34sprpf1dgdmzfww24xlyy34lpj7mhcys4j4i6vnwdwj"))

(define beam-jason-1.4.4
  (hexpm-source "jason" "jason" "1.4.4"
                "0fqbr5n5z3cya8a7i9i1kb38wsi314sccnymjjgmk57hj6mhrsy5"))

(define beam-jiffy-1.1.2
  (hexpm-source "jiffy" "jiffy" "1.1.2"
                "10gkbi48in96bzkv7f2cqw9119krpd40whcsn0yd7fr0lx1bqqdv"))

(define beam-jose-1.11.10
  (hexpm-source "jose" "jose" "1.11.10"
                "0576jdjygby37qmzrs8cm5l6n622b0mi3z28j6r4s5xsz1px6v0d"))

(define beam-luerl-1.2.3
  (hexpm-source "luerl" "luerl" "1.2.3"
                "1v9svw2ki9dsaqazkgv23dj158pmx5g6lykqsb8q1lnpll69sjqv"))

(define beam-mime-2.0.6
  (hexpm-source "mime" "mime" "2.0.6"
                "0ghmkcyx3lcgzrjasf51k42d628fiqzn9hxai5rp8vdjlrim7569"))

(define beam-mime-2.0.7
  (hexpm-source "mime" "mime" "2.0.7"
                "1k8cx1qwgwshc3gx4hg2w9r9cvgb8pj6rdy5zwin1qcy7671hwb1"))

(define beam-mint-1.7.1
  (hexpm-source "mint" "mint" "1.7.1"
                "06r3kb9vkzpx8lgp6fjngaxz9hzidl8sw91hxvfh2hzjs2ja1szw"))

(define beam-mqtree-1.0.19
  (hexpm-source "mqtree" "mqtree" "1.0.19"
                "0g6fz25j942ryc6m6c6iyb9hvs22v3i5l2pq28l8i8a9biqna468"))

(define beam-nimble-options-1.1.1
  (hexpm-source "nimble_options" "nimble_options" "1.1.1"
                "0i0bcmpsc02ga2llakgcvnw734rqn2dzx0j8k2vc8hllr9q286w2"))

(define beam-nimble-parsec-1.2.3
  (hexpm-source "nimble_parsec" "nimble_parsec" "1.2.3"
                "1c3hnppmjkwnqrc9vvm72kpliav0mqyyk4cjp7vsqccikgiqkmy8"))

(define beam-nimble-pool-1.1.0
  (hexpm-source "nimble_pool" "nimble_pool" "1.1.0"
                "0fl1w156s4n0pa1vrrnsq2n97jga308hq8xdg8gvhz8r6imlwbmg"))

(define beam-p1-acme-1.0.28
  (hexpm-source "p1_acme" "p1_acme" "1.0.28"
                "08v4shjng4gdq6nffsvckhs9lcj5rcipbs5ghp95z79zvs36js6f"))

(define beam-p1-mysql-1.0.26
  (hexpm-source "p1_mysql" "p1_mysql" "1.0.26"
                "1v7xz81wqx2c6ndl9rd3kq0v125209cbz7alrywijiy5ya1q04za"))

(define beam-p1-oauth2-0.6.14
  (hexpm-source "p1_oauth2" "p1_oauth2" "0.6.14"
                "13xfk4flaqb3nsxirf3vmy3yv67n6s6xzil7bafjswj39r3srlqz"))

(define beam-p1-pgsql-1.1.35
  (hexpm-source "p1_pgsql" "p1_pgsql" "1.1.35"
                "1hjmw82f6k2dpchgdn2i0j0bvi7m6qihcnvrjq36c721di2995g9"))

(define beam-p1-utils-1.0.28
  (hexpm-source "p1_utils" "p1_utils" "1.0.28"
                "0cq0gwd4vy51j1qq2c6p1i6nv98agvfjdy0sd6bdj2m4qi5x96y4"))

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

(define beam-pkix-1.0.10
  (hexpm-source "pkix" "pkix" "1.0.10"
                "03jxmjirg98r1zq7b1f3mnwm8pb1iac2iaxi85615jwl63w688g0"))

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

(define beam-sqlite3-1.1.15
  (hexpm-source "sqlite3" "sqlite3" "1.1.15"
                "0mr8kpv8hf4yknx8vbmyakgasrhk64ldsbafvr4svhi26ghs82rw"))

(define beam-statistex-1.0.0
  (hexpm-source "statistex" "statistex" "1.0.0"
                "09vcm2sz2llv00cm7krkx3n5r8ra1b42zx9gfjs8l0imf3p8p7gz"))

(define beam-stream-data-1.1.3
  (hexpm-source "stream_data" "stream_data" "1.1.3"
                "0834lshp7vn7ayf86hzp8hpaawkncq2jj9sg3inf4jypfazb57l5"))

(define beam-stream-data-1.2.0
  (hexpm-source "stream_data" "stream_data" "1.2.0"
                "1vd9i4zvg4nwk0bf17yss4r4pcd58f4zdva38qqj0sa6wdp58p7b"))

(define beam-stringprep-1.0.33
  (hexpm-source "stringprep" "stringprep" "1.0.33"
                "1h4qvajlsfqfg61c9f0rjf3rmha8sahvqiivnc2zd1q8ql5v7y4n"))

(define beam-stun-1.2.21
  (hexpm-source "stun" "stun" "1.2.21"
                "1n8j3vf8g2aq7i271lcm5202vzvvif5vz9m9d8528nyhp7pyhzrx"))

(define beam-telemetry-1.3.0
  (hexpm-source "telemetry" "telemetry" "1.3.0"
                "1rkrbf3z7my9dsz9km7077anp6f0nyapmf5lyij3grnv364zq5bh"))

(define beam-typed-struct-0.3.0
  (hexpm-source "typed_struct" "typed_struct" "0.3.0"
                "0v8v3l8j7g3ran3f9gc2nc1mkj6kwfdr6kshm2cf3r0zlv1xa2y5"))

(define beam-unicode-util-compat-0.7.1
  (hexpm-source "unicode_util_compat" "unicode_util_compat" "0.7.1"
                "0hinn81kwkr3fvxb4vvp6qqnf19f23hd2jkl34v27bp39j2igadk"))

(define beam-websock-0.5.3
  (hexpm-source "websock" "websock" "0.5.3"
                "0lxlp1h18595nqczfg15iy34kw5xbbab3yk6ml9cf8mcgwyla1b1"))

(define beam-websock-adapter-0.5.8
  (hexpm-source "websock_adapter" "websock_adapter" "0.5.8"
                "10ip7zyvb5nb9qyl9vmw8npk3kk79qcssh2iyfsi48jmclc9lnri"))

(define beam-websock-adapter-0.5.9
  (hexpm-source "websock_adapter" "websock_adapter" "0.5.9"
                "023aszpalbq7zvk8fgcs1fzh7a3m1li734waynh1hg5dmp4xad2m"))

(define beam-xmpp-1.11.1
  (hexpm-source "xmpp" "xmpp" "1.11.1"
                "05ipgf53dnz5d7hfz0bvmv1lxs0c85737ni5ak0wxcsaj3gk7jd5"))

(define beam-yconf-1.0.21
  (hexpm-source "yconf" "yconf" "1.0.21"
                "0v093p002l0zw8v8g4f3l769fkr0ihv2xk39nj2mv1w6zpqsa965"))

(define cccc-separator 'end-of-beam-packages)


;;;
;;; BEAM inputs.
;;;

(define-beam-inputs lookup-beam-inputs
                    (ejabberd =>
                              (list beam-yconf-1.0.21
                                    beam-xmpp-1.11.1
                                    beam-unicode-util-compat-0.7.1
                                    beam-stun-1.2.21
                                    beam-stringprep-1.0.33
                                    beam-sqlite3-1.1.15
                                    beam-pkix-1.0.10
                                    beam-p1-utils-1.0.28
                                    beam-p1-pgsql-1.1.35
                                    beam-p1-oauth2-0.6.14
                                    beam-p1-mysql-1.0.26
                                    beam-p1-acme-1.0.28
                                    beam-mqtree-1.0.19
                                    beam-luerl-1.2.3
                                    beam-jose-1.11.10
                                    beam-jiffy-1.1.2
                                    beam-idna-6.1.1
                                    beam-fast-yaml-1.0.39
                                    beam-fast-xml-1.1.57
                                    beam-fast-tls-1.1.25
                                    beam-ezlib-1.0.15
                                    beam-esip-1.0.59
                                    beam-eredis-1.7.1
                                    beam-epam-1.0.14
                                    beam-eimp-1.0.26
                                    beam-cache-tab-1.0.33
                                    beam-base64url-1.0.1))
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
