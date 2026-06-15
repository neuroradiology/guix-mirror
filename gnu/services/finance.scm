;;; GNU Guix --- Functional package management for GNU
;;; Copyright © 2026 Nox <noximilien@riseup.net>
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

(define-module (gnu services finance)
  #:use-module (guix gexp)
  #:use-module (guix packages)
  #:autoload   (guix least-authority) (least-authority-wrapper)
  #:use-module (gnu services)
  #:use-module (gnu services shepherd)
  #:use-module (gnu services configuration)
  #:use-module (gnu system privilege)
  #:use-module (gnu system shadow)
  #:use-module (gnu build linux-container)
  #:use-module ((gnu system file-systems) #:select (file-system-mapping))
  #:use-module (gnu packages admin)
  #:use-module (gnu packages finance)
  #:export (bitcoind-configuration
            bitcoind-configuration-bitcoind-core
            bitcoind-configuration-data-directory
            bitcoind-service-type))

;;; Bitcoind


(define (uglify-field-name field-name)
  (let ((str (symbol->string field-name)))
    (apply string-append
           (string-split str #\-))))

(define (serialize-field field-name val)
  (format #t "~a=~a\n" (uglify-field-name field-name) val))

(define serialize-string serialize-field)
(define-maybe string)

(define serialize-integer serialize-field)
(define-maybe integer)

(define (serialize-boolean field-name val)
  (serialize-field
    (substring field-name 0 (1- (string-length field-name))) ; remove leading ?
    (if val "1" "0")))
(define-maybe boolean)

(define (serialize-rational field-name val)
  (serialize-field fieldname (exact->inexact val)))
(define-maybe rational)

(define (serialize-list-of-strings field-name val)
  (apply string-append (map (lambda (v) (serialize-string field-name v)) val)))
(define-maybe list-of-strings)

(define (address-type? v)
  (member v '(legacy p2sh-segwit bech32 bech32m)))
(define serialize-address-type serialize-field)
(define-maybe address-type)

(define (chain? v)
  (member v '(main test testnet4 signet regtest)))
(define serialize-chain serialize-field)
(define-maybe chain)

(define (log-category? v)
  (member v '(addrman bench blockstorage cmpctblock coindb estimatefee http
              i2p ipc kernel leveldb libevent mempool mempoolrej net
              privatebroadcast proxy prune qt rand reindex rpc scan
              selectcoins tor txpackages txreconciliation validation walletdb
              zmq)))
(define serialize-log-category serialize-field)

(define (log-categories? v) (or (boolean? v) (log-category? v)))
(define (serialize-log-categories field-name val)
  (if (boolean? val)
      (serialize-boolean field-name val)
      (apply string-append
             (map (lambda (v) (serialize-log-category field-name v)) val))))
(define-maybe log-categories)

(define %bitcoin-accounts
  (list (user-group
          (name "bitcoin")
          (system? #t))
        (user-account
          (name "bitcoin")
          (group "bitcoin")
          (system? #t)
          (comment "Bitcoin daemon user")
          (home-directory "/var/empty")
          (shell (file-append shadow "/sbin/nologin")))))

;; This configuration was pre-generated with the output of bitcoind -h piped
;; into the following awk script, then edited manually.
;;
;; /^  -/ {
;;     if (desc != "") {
;;      print desc "\")"; desc = "";
;;     }
;;     param = substr($0, 4);
;;     sub(/=.*/, "", param);
;;     print "(" param; printf " \"";
;;     next
;; }
;; /^       /{
;;     _desc = substr($0, 8);
;;     if (desc == "") {
;;      desc = _desc
;;     } else {
;;      desc = desc " " _desc
;;     }
;; }
;; END { print desc "\")" }
(define-configuration bitcoind-configuration
  (bitcoin-core
   (file-like bitcoin-core)
   "The Bitcoin Core package.")
  (data-directory ;; datadir is provided in the command-line
   (string "/var/lib/bitcoind")
   "Default data directory. This is where all blockchain data will be stored,
among additional things configurable here."
   empty-serializer)
  (assume-valid
   maybe-string  ; TODO: ensure it's a valid hash? how to check that in guile?
   "If this block is in the chain assume that it and its ancestors are valid
and potentially skip their script verification (0 to verify all,
default: 00000000000000000000ccebd6d74d9194d8dcdc1d177c478e094bfad51ba5ac,
testnet3: 000000007a61e4230b28ac5cb6b5e5a0130de37ac1faf2f8987d2fa6505b67f4,
testnet4: 0000000002368b1e4ee27e2e85676ae6f9f9e69579b29093e9a82c170bf7cf8a,
signet: 00000008414aab61092ef93f1aacc54cf9e9f16af29ddad493b908a01ff5c329)")
  (block-filter-index
   maybe-string  ; TODO: #f, #t or 'basic ?
   "Maintain an index of compact filters by block (default: 0, values:
basic). If <type> is not supplied or if <type> = 1, indexes for all known
types are enabled.")
  (block-reconstruction-extra-txn
   maybe-integer
   "Extra transactions to keep in memory for compact block
reconstructions (default: 100)")
  (blocks-dir
   maybe-string
   "Specify directory to hold blocks subdirectory for *.dat files (default:
data directory)")
  (blocks-only?
   maybe-boolean
   "Whether to reject transactions from network peers. Disables automatic
broadcast and rebroadcast of transactions, unless the source peer has the
'forcerelay' permission. RPC transactions are not affected. (default: )")
  (blocks-xor?
   maybe-boolean
   "Whether an XOR-key applies to @code{blocks-dir} *.dat files. The created
XOR-key will always be zeros for an existing @code{blocks-dir} or when
@code{blocks-xor} is #f, and random for a freshly initialized
@code{blocks-dir}.")
  (coinstats-index?
   maybe-boolean
   "Maintain @code{coinstats} index used by the @code{gettxoutsetinfo} RPC (default: #f)")
  (db-cache
   maybe-integer
   "Maximum database cache size in MiB (minimum 4, default: 1024). Make sure
you have enough RAM. In addition, unused memory allocated to the mempool is
shared with this cache (see @code{max-mempool}).")
  (debug-log-file
   maybe-string  ; TODO: string-or-boolean for -nodebuglogfile
   "Specify location of debug log file (default: debug.log). Relative paths
will be prefixed by a net-specific data directory location.")
  (load-block
   maybe-string
   "Imports blocks from external file on startup.")
  (max-mempool
   maybe-integer
   "Maximum transaction memory pool size in megabytes. (default: 300)")
  (mempool-expiry
   maybe-integer
   "Do not keep transactions in the mempool longer than <@code{n}> hours. (default: 336)")
  (par
   maybe-integer
   "Set the number of script verification threads (0 = auto, up to 15, minus n
= leave n cores free, default: 0)")
  (persist-mempool?
   maybe-boolean
   "Whether to save the mempool on shutdown and load on restart (default: 1)")
  (persist-mempool-v1?
   maybe-boolean
   "Whether a @code{mempool.dat} file created by @code{persist-mempool} or the
@code{save-mempool} RPC will be written in the legacy format (version 1) or
the current format (version 2). This temporary option will be removed in the
future. (default: 0)")
  (prune
   maybe-integer
   "Reduce storage requirements by enabling pruning (deleting) of old
blocks. This allows the @code{pruneblockchain} RPC to be called to delete
specific blocks and enables automatic pruning of old blocks if a target size
in MiB is provided. This mode is incompatible with @code{tx-index}. Warning:
Reverting this setting requires re-downloading the entire
blockchain. (default: 0 = disable pruning blocks, 1 = allow manual pruning via
RPC, >=550 = automatically prune block files to stay under the specified
target size in MiB)")
  (reindex?
   maybe-boolean
   "If enabled, wipe chain state and block index, and rebuild them from
blk*.dat files on disk. Also wipe and rebuild other optional indexes that are
active. If an @code{assumeutxo} snapshot was loaded, its chainstate will be
wiped as well. The snapshot can then be reloaded via RPC.")
  (reindex-chainstate?
   maybe-boolean
   "If enabled, wipe chain state only, and rebuild it from blk*.dat files on
disk. If an @code{assumeutxo} snapshot was loaded, its chainstate will be
wiped as well. The snapshot can then be reloaded via RPC.")
  (settings
   maybe-string  ; TODO: string-or-boolean
   "Specify path to dynamic settings data file. Can be disabled with
-nosettings. This file is written at runtime and not meant to be edited by
users. Relative paths will be prefixed by datadir location. (default:
settings.json)")
  (txindex?
   maybe-boolean
   "Maintain a full transaction index, used by the @code{getrawtransaction}
RPC call (default: 0)")
  (txo-spender-index?
   maybe-boolean
   "Maintain a transaction output spender index, used by the
@code{gettxspendingprevout} RPC call (default: 0)")
  (addnode
   maybe-list-of-strings
   "Add nodes to connect to and attempt to keep the connection open (see the
@code{addnode} RPC help for more info). Connections are limited to 8 at a time
and are counted separately from the @code{max-connections} limit.")
  (as-map?  ; TODO: string or boolean
   maybe-string
   "Specify ASN mapping used for bucketing of the peers. Relative paths will
be prefixed by the net-specific datadir location. If a bool arg is
given (-asmap or -asmap=1), the embedded mapping data in the binary will be
used.")
  (ban-time
   maybe-integer
   "Default duration (in seconds) of manually configured bans (default: 86400)")
  (bind
   maybe-string  ; TODO: ensure ip address?
   "Bind to given address and always listen on it (default: 0.0.0.0). Use
[host]:port notation for IPv6. Append =onion to tag any incoming connections
to that address and port as incoming Tor connections
(default: 127.0.0.1:8334=onion, testnet3: 127.0.0.1:18334=onion, testnet4:
127.0.0.1:48334=onion, signet: 127.0.0.1:38334=onion, regtest:
127.0.0.1:18445=onion)")
  (cjdns-reachable?
   maybe-boolean
   "If set, then this host is configured for CJDNS (connecting to
@code{fc00::/8} addresses would lead us to the CJDNS network, see
doc/cjdns.md) (default: #f)")
  (connect
   maybe-list-of-strings  ; TODO: or-boolean
   "Connect only to the specified node; -noconnect disables automatic
connections (the rules for this peer are the same as for -addnode). This
option can be specified multiple times to connect to multiple nodes.")
  (discover?
   maybe-boolean
   "Discover own IP addresses (default: #t, unless @code{externalip} or
@code{proxy} are provided.)")
  (dns?
   maybe-boolean
   "Allow DNS lookups for -addnode, -seednode and -connect (default: #t)")
  (dns-seed?
   maybe-boolean
   "Query for peer addresses via DNS lookup, if low on addresses (default: #t,
unless @code{connect} used or @code{max-connections} is 0)")
  (external-ip
   maybe-string  ; TODO: validate ip?
   "Specify your own public address")
  (fixed-seeds?
   maybe-boolean
   "Allow fixed seeds if DNS seeds don't provide peers (default: #t)")
  (force-dns-seed?
   maybe-boolean
   "Always query for peer addresses via DNS lookup (default: #f)")
  (i2p-accept-incoming?
   maybe-boolean
   "Whether to accept inbound I2P connections (default: #t). Ignored if
@code{i2p-sam} is not set. Listening for inbound I2P connections is done
through the SAM proxy, not by binding to a local address and port.")
  (i2p-sam
   maybe-string  ; TODO: validate ip?
   "I2P SAM proxy to reach I2P peers and accept I2P connections.")
  (listen?
   maybe-boolean
   "Accept connections from outside (default: #t if no @code{proxy},
@code{connect} or @code{max-connections} is 0.)")
  (listen-onion?
   maybe-boolean
   "Automatically create Tor onion service (default: #t)")
  (max-connections
   maybe-integer
   "Maintain at most @code{n} automatic connections to peers (default:
125). This limit does not apply to connections manually added via
@code{addnode} or the @code{addnode} RPC, which have a separate limit of 8. It
does not apply to short-lived private broadcast connections either, which have
a separate limit of 64.")
  (max-receive-buffer
   maybe-integer
   "Maximum per-connection receive buffer, @code{n}*1000 bytes (default: 5000)")
  (max-send-buffer
   maybe-integer
   "Maximum per-connection memory usage for the send buffer, @code{n}*1000
bytes (default: 1000)")
  (max-upload-target
   maybe-integer
   "Tries to keep outbound traffic under the given target per 24h. Limit does
not apply to peers with 'download' permission or blocks created within past
week. (default: 0, no limit)")
  (nat-pmp?
   #t
   "Use PCP or NAT-PMP to map the listening port (default: 1)")
  (network-active?
   "Enable all P2P network activity (default: #t). Can be changed by the
setnetworkactive RPC command")
  (onion
   maybe-string  ; TODO: string or boolean
   "Separate SOCKS5 proxy to reach peers via Tor onion services, set -noonion
to disable (default: -proxy). May be a local file path prefixed with
'unix:'.")
  (only-net
   maybe-list-of-strings  ; TODO: fix to (ipv4, ipv6, onion, i2p, cjdns)
   "Make automatic outbound connections only to specified networks. Inbound
and manual connections are not affected by this option.")
  (peer-block-filters?
   maybe-boolean
   "Serve compact block filters to peers per BIP 157 (default: 0)")
  (peer-bloom-filters?
   maybe-boolean
   "Support filtering of blocks and transaction with bloom filters (default: 0)")
  (port
   maybe-integer
   "Listen for connections on <port> (default: 8333, testnet3: 18333,
testnet4: 48333, signet: 38333, regtest: 18444). Not relevant for I2P (see
doc/i2p.md). Default onion listening port will be set to port+1.")
  (proxy
   maybe-string  ; TODO: string or boolean
   "Connect through SOCKS5 proxy, set -noproxy to disable. May be a local file
path prefixed with 'unix:' if the proxy supports it. Could end in =network to
set the proxy only for that network. The network can be any of ipv4, ipv6, tor
or cjdns. (default: disabled)")
  (proxy-randomize?
   maybe-boolean
   "Randomize credentials for every proxy connection. This enables Tor stream
isolation (default: #t)")
  (seednode
   maybe-list-of-strings
   "Connect to a node to retrieve peer addresses, and disconnect. This option
can be specified multiple times to connect to multiple nodes. During startup,
@code{seednodes} will be tried before DNS seeds.")
  (timeout
   maybe-integer
   "Specify socket connection timeout in milliseconds. If an initial attempt
to connect is unsuccessful after this amount of time, drop it (minimum: 1,
default: 5000)")
  (tor-control
   maybe-string  ; TODO: ip?
   "Tor control host and port to use if onion listening enabled (default:
127.0.0.1:9051). If no port is specified, the default port of 9051 will be
used.")
  (tor-password
   maybe-string
   "Tor control port password (default: empty)")
  (v2-transport?
   maybe-boolean
   "Support v2 transport (default: #t)")
  (whitebind
   maybe-list-of-strings  ; TODO: figure out?
   "Bind to the given address and add permission flags to the peers connecting
to it. Use [host]:port notation for IPv6. Allowed permissions:
bloomfilter (allow requesting BIP37 filtered blocks and transactions),
noban (do not ban for misbehavior; implies download), forcerelay (relay
transactions that are already in the mempool; implies relay), relay (relay
even in -blocksonly mode, and unlimited transaction announcements),
mempool (allow requesting BIP35 mempool contents), download (allow getheaders
during IBD, no disconnect after maxuploadtarget limit), addr (responses to
GETADDR avoid hitting the cache and contain random records with the most
up-to-date info). Specify multiple permissions separated by commas (default:
download,noban,mempool,relay). Can be specified multiple times.")
  (whitelist
   maybe-list-of-strings  ; TODO: figure out?
   "Add permission flags to the peers using the given IP
address (e.g. 1.2.3.4) or CIDR-notated network (e.g. 1.2.3.0/24). Uses the
same permissions as -whitebind. Additional flags \"in\" and \"out\" control
whether permissions apply to incoming connections and/or manual (default:
incoming only). Can be specified multiple times.")
  (address-type
   maybe-address-type
   "What type of addresses to use (default: @code{bech32})")
  (avoid-partial-spends?
   maybe-boolean
   "Group outputs by address, selecting many (possibly all) or none, instead
of selecting on a per-output basis. Privacy is improved as addresses are
mostly swept with fewer transactions and outputs are aggregated in clean
change addresses. It may result in higher fees due to less optimal coin
selection caused by this added limitation and possibly a larger-than-necessary
number of inputs being used. Always enabled for wallets with
@code{avoid_reuse} enabled, otherwise default: #f.")
  (change-type
   maybe-address-type
   "What type of change to use. Default is @code{legacy} when
@code{addresstype} is @code{legacy}, else it is an implementation detail.")
  (consolidate-fee-rate
   maybe-rational
   "The maximum @code{feerate} (in BTC/kvB) at which transaction building may
use more inputs than strictly necessary so that the wallet's UTXO pool can be
reduced (default: 0.0001).")
  (disable-wallet?
   maybe-boolean
   "Do not load the wallet and disable wallet RPC calls")
  (discard-fee
   maybe-rational
   "The fee rate (in BTC/kvB) that indicates your tolerance for discarding
change by adding it to the fee (default: 0.0001). Note: An output is discarded
if it is dust at this rate, but we will always discard up to the dust relay
fee and a discard fee above that is limited by the fee estimate for the
longest target")
  (fallback-fee
   maybe-rational
   "A fee rate (in BTC/kvB) that will be used when fee estimation has
insufficient data. 0 to entirely disable the @code{fallbackfee}
feature. (default: 0.00)")
  (keypool
   maybe-integer
   "Set key pool size to @code{n} (default: 1000). Warning: Smaller sizes may
increase the risk of losing funds when restoring from an old backup, if none
of the addresses in the original keypool have been used.")
  (max-aps-fee
   maybe-rational
   "Spend up to this amount in additional (absolute) fees (in BTC) if it
allows the use of partial spend avoidance (default: 0.00)")
  (min-tx-fee
   maybe-rational
   "Fee rates (in BTC/kvB) smaller than this are considered zero fee for
transaction creation (default: 0.00001)")
  (signer
   maybe-string
   "External signing tool, see doc/external-signer.md")
  (spend-zero-conf-change?
   maybe-boolean
   "Spend unconfirmed change when sending transactions (default: #t)")
  (tx-confirm-target
   maybe-integer
   "Include enough fee so transactions begin confirmation on average within n
blocks (default: 6)")
  (wallet
   maybe-string
   "Specify wallet path to load at startup. Can be used multiple times to load
multiple wallets. Path is to a directory containing wallet data and log
files. If the path is not absolute, it is interpreted relative to
@code{walletdir}. This only loads existing wallets and does not create new
ones. For backwards compatibility this also accepts names of existing
top-level data files in @code{walletdir}.")
  (wallet-broadcast?
   maybe-boolean
   "Make the wallet broadcast transactions (default: #t)")
  (wallet-dir
   maybe-string
   "Specify directory to hold wallets (default: @code{datadir/wallets} if it
exists, otherwise @code{datadir})")
  (wallet-notify
   maybe-string
   "Execute command when a wallet transaction changes. @code{%s} in cmd is
replaced by TxID, @code{%w} is replaced by wallet name, @code{%b} is replaced
by the hash of the block including the transaction (set to 'unconfirmed' if
the transaction is not included) and @code{%h} is replaced by the block
height (-1 if not included). @code{%w} is not currently implemented on
windows. On systems where @code{%w} is supported, it should NOT be quoted
because this would break shell escaping used to invoke the command.")
  (wallet-rbf?
   maybe-boolean
   "Send transactions with full-RBF opt-in enabled (RPC only, default: #t)")
  (zmq-pub-hash-block?
   maybe-boolean
   "Enable publish hash block in @code{address}")
  (zmq-pub-hash-block-hwm
   maybe-integer
   "Set publish hash block outbound message high water mark (default: 1000)")
  (zmq-pub-hash-tx?
   maybe-boolean
   "Enable publish hash transaction in @code{address}")
  (zmq-pub-hash-tx-hwm
   maybe-integer
   "Set publish hash transaction outbound message high water mark (default: 1000)")
  (zmq-pub-raw-block?
   maybe-boolean
   "Enable publish raw block in @code{address}")
  (zmq-pub-raw-block-hwm
   maybe-integer
   "Set publish raw block outbound message high water mark (default: 1000)")
  (zmq-pub-raw-tx?
   maybe-boolean
   "Enable publish raw transaction in @code{address}")
  (zmq-pub-raw-tx-hwm
   maybe-integer
   "Set publish raw transaction outbound message high water mark (default: 1000)")
  (zmq-pub-sequence?
   maybe-boolean
   "Enable publish hash block and tx sequence in @code{address}")
  (zmq-pub-sequence-hwm?
   maybe-boolean
   "Set publish hash sequence message high water mark (default: 1000)")
  (debug
   maybe-log-categories
   "Output debug and trace logging (default: #f). If value is #t, output all
debug logging. Otherwise, a list of valid values can be provided, of
@code{'(addrman bench blockstorage cmpctblock coindb estimatefee http i2p ipc
kernel leveldb libevent mempool mempoolrej net privatebroadcast proxy prune qt
rand reindex rpc scan selectcoins tor txpackages txreconciliation validation
walletdb zmq)}.")
  (log-ips?
   maybe-boolean
   "Include IP addresses in log output (default: #f)")
  (log-level-always?
   maybe-boolean
   "Always prepend a category and level (default: #f)")
  (log-source-locations?
   maybe-boolean
   "Prepend debug output with name of the originating source location (source
file, line number and function name) (default: #f)")
  (log-thread-names?
   maybe-boolean
   "Prepend debug output with name of the originating thread (default: #f)")
  (log-timestamps?
   maybe-boolean
   "Prepend debug output with timestamp (default: #t)")
  (max-tx-fee
   maybe-rational
   "Maximum total fees (in BTC) to use in a single wallet transaction; setting
this too low may abort large transactions (default: 0.10)")
  (print-to-console?
   maybe-boolean
   "Send trace/debug info to console (default: #t)")
  (shrink-debug-file?
   maybe-boolean
   "Shrink debug.log file on client startup (default: #t when debug is #f)")
  (ua-comment
   maybe-string
   "Append comment to the user agent string")
  (chain
   maybe-chain
   "Use the provided chain (default: @code{main}). Allowed values: main, test,
testnet4, signet, regtest.  Support for testnet3 (@code{test}) is deprecated
and will be removed in an upcoming release. Consider moving to @code{testnet4}
now.")
  (signet-challenge
   maybe-string
   "Blocks must satisfy the given script to be considered valid (only for
signet networks; defaults to the global default signet test network
challenge)")
  (signet-seed-node
   maybe-string  ; TODO: validate for host:port ?
   "Specify a seed node for the signet network, in the hostname[:port] format,
e.g. sig.net:1234 (may be used multiple times to specify multiple seed nodes;
defaults to the global default signet test network seed node(s))")
  (bytes-per-sigop
   maybe-integer
   "Equivalent bytes per sigop in transactions for relay and mining (default:
20)")
  (data-carrier?
   maybe-boolean
   "Relay and mine data carrier transactions (default: #t)")
  (data-carrier-size
   maybe-integer
   "Relay and mine transactions whose data-carrying raw @code{scriptPubKeys}
in aggregate are of this size or less, allowing multiple outputs (default:
100000)")
  (min-relay-tx-fee
   maybe-rational
   "Fees (in BTC/kvB) smaller than this are considered zero fee for relaying,
mining and transaction creation (default: 0.000001)")
  (permit-bare-multisig?
   maybe-boolean
   "Relay transactions creating non-P2SH multisig outputs (default: #t)")
  (private-broadcast?
   maybe-boolean
   "Broadcast transactions submitted via @code{sendrawtransaction} RPC using
short-lived connections through the Tor or I2P networks, without putting them
in the mempool first. Transactions submitted through the wallet are not
affected by this option (default: #f)")
  (whitelist-forcerelay?
   maybe-boolean
   "Add @code{forcerelay} permission to whitelisted peers with default
permissions. This will relay transactions even if the transactions were
already in the mempool. (default: #f)")
  (whitelist-relay?
   maybe-boolean
   "Add @code{relay} permission to whitelisted peers with default
permissions. This will accept relayed transactions even when not relaying
transactions (default: #t)")
  (block-min-tx-fee
   maybe-rational
   "Set lowest fee rate (in BTC/kvB) for transactions to be included in block
creation. (default: 0.00000001)")
  (block-reserved-weight
   maybe-integer
   "Reserve space for the fixed-size block header plus the largest coinbase
transaction the mining software may add to the block. Only affects mining RPC
clients, not IPC clients. (default: 8000).")
  (rest?
   maybe-boolean
   "Accept public REST requests (default: #f)")
  (rpc-allow-ip
   maybe-string  ; TODO: validate IPs ?
   "Allow JSON-RPC connections from specified source. Valid values for <ip>
are a single IP (e.g. 1.2.3.4), a
network/netmask (e.g. 1.2.3.4/255.255.255.0), a
network/CIDR (e.g. 1.2.3.4/24), all ipv4 (0.0.0.0/0), or all
ipv6 (::/0). RFC4193 is allowed only if -cjdnsreachable=0. This option can be
specified multiple times")
  (rpc-auth
   maybe-string  ; TODO: validate format
   "Username and HMAC-SHA-256 hashed password for JSON-RPC connections. The
field <userpw> comes in the format: <USERNAME>:<SALT>$<HASH>. A canonical
python script is included in share/rpcauth. The client then connects normally
using the rpcuser=<USERNAME>/rpcpassword=<PASSWORD> pair of arguments. This
option can be specified multiple times")
  (rpc-bind
   maybe-string
   "Bind to given address to listen for JSON-RPC connections. Do not expose
the RPC server to untrusted networks such as the public internet! This option
is ignored unless -rpcallowip is also passed. Port is optional and overrides
-rpcport. Use [host]:port notation for IPv6. This option can be specified
multiple times (default: 127.0.0.1 and ::1 i.e., localhost)")
  (rpc-cookie-file
   maybe-string
   "Location of the auth cookie. Relative paths will be prefixed by a
net-specific datadir location. (default: data directory)")
  (rpc-cookie-perms
   maybe-string  ; TODO: use '(owner group all) ?
   "Set permissions on the RPC auth cookie file so that it is readable by
[owner|group|all] (default: owner [via umask 0077])")
  (rpc-password
   maybe-string
   "Password for JSON-RPC connections")
  (rpc-port
   maybe-integer
   "Listen for JSON-RPC connections on <port> (default: 8332, testnet3: 18332,
testnet4: 48332, signet: 38332, regtest: 18443)")
  (rpc-threads
   maybe-integer
   "Set the number of threads to service RPC calls (default: 16)")
  (rpc-user
   maybe-string
   "Username for JSON-RPC connections")
  (rpc-whitelist
   maybe-string  ; TODO: serialize format
   "Set a whitelist to filter incoming RPC calls for a specific user. The
field <whitelist> comes in the format: <USERNAME>:<rpc 1>,<rpc 2>,...,<rpc
n>. If multiple whitelists are set for a given user, they are
set-intersected.")
  (rpc-whitelist-default
   "Sets default behavior for rpc whitelisting. When this is #t, rpc server
acts as if all rpc users are subject to empty-unless-otherwise-specified
whitelists. (default: #t)")
  (server?
   maybe-boolean
   "Accept command line and JSON-RPC commands. (default: #t)")
  (alert-notify
   maybe-string
   "Execute command when an alert is raised (%s in cmd is replaced by
message)")
  (block-notify
   maybe-string
   "Execute command when the best block changes (%s in cmd is replaced by
block hash)")
  (startup-notify
   maybe-string
   "Execute command on startup.")
  (shutdown-notify
   maybe-string
   "Execute command immediately before beginning shutdown. The need for
shutdown may be urgent, so be careful not to delay it long (if the command
doesn't require interaction with the server, consider having it fork into the
background)."))

(define (%bitcoind-activation config)
  (let ((data-dir (bitcoind-configuration-data-directory config)))
    #~(begin
        (use-modules (guix build utils))

        (define %user (getpw "bitcoin"))

        (mkdir-p "/run/bitcoind")
        (chown "/run/bitcoind" (passwd:uid %user) (passwd:gid %user))

        (mkdir-p #$data-dir)
        (chown #$data-dir (passwd:uid %user) (passwd:gid %user)))))

(define (bitcoind-shepherd-service config)
  (let* ((data-dir (bitcoind-configuration-data-directory config))
         (bitcoin.conf
          (mixed-text-file
           "bitcoin.conf"
           (serialize-configuration config bitcoind-configuration-fields))) 
         (bitcoind (least-authority-wrapper
                    (file-append
                     (bitcoind-configuration-bitcoin-core config) "/bin/bitcoind")
                    #:name "bitcoind"
                    #:mappings (list
                                (file-system-mapping
                                  (source data-dir)
                                  (target source)
                                  (writable? #t))
                                (file-system-mapping
                                  (source "/run/bitcoind")
                                  (target source)
                                  (writable? #t)))
                    #:namespaces (delq 'net %namespaces))))
    (list (shepherd-service
            (documentation "Bitcoin daemon")
            (provision '(bitcoind))
            (requirement '(networking))
            (start #~(make-forkexec-constructor
                      (list #$bitcoind
                            "-allowignoredconf=0"
                            "-pid=/run/bitcoind/bitcoind.pid"
                            "-conf=" #$bitcoin.conf
                            #$(string-append "-datadir=" data-directory)
                            "-rpccookieperms=group")
                      #:user "bitcoin"
                      #:group "bitcoin"))
            (stop #~(make-kill-destructor))))))

(define bitcoind-service-type
  (service-type
    (name 'bitcoind)
    (description "Run the Bitcoin daemon.")
    (extensions
     (list
      (service-extension profile-service-type
                         (compose list bitcoind-configuration-bitcoin-core))
      (service-extension activation-service-type
                         %bitcoind-activation)
      (service-extension shepherd-root-service-type
                         bitcoind-shepherd-service)
      (service-extension account-service-type
                         (const %bitcoin-accounts))))
    (default-value (bitcoind-configuration))))
