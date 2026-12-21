# Changelog

## [0.2.27](https://github.com/cresset-tools/php-build-standalone/compare/v0.2.26...v0.2.27) (2026-12-21)


### Features

* **php-runtime:** amqp, apcu and lzf on PHP 8.6 ([23a6f92](https://github.com/cresset-tools/php-build-standalone/commit/23a6f921fc278e7a25dcfa913d7a0cc8a992bcef))

## [0.2.26](https://github.com/cresset-tools/php-build-standalone/compare/v0.2.25...v0.2.26) (2026-12-18)


### Features

* **ext:** add yaml, uuid, ds, mailparse, brotli, xhprof, ldap and gd AVIF ([69001a8](https://github.com/cresset-tools/php-build-standalone/commit/69001a872e4d8be88494a63985e0702473e3cd86))
* **php-runtime:** audit the glibc 2.17 symbol floor in finalize ([dc98bad](https://github.com/cresset-tools/php-build-standalone/commit/dc98bad5d06a765ed7d726ef24b16264a17ebbbf))
* **php-runtime:** PHP 8.2.37, 8.3.38, 8.4.29, 8.5.14 and 8.6.1 ([1e0c9e3](https://github.com/cresset-tools/php-build-standalone/commit/1e0c9e3ff21dd5431a99ffc315a908e9bf393a3e))


### Bug Fixes

* **bougie:** locked installs fetch the pinned manifest, not the live tag ([2e395a5](https://github.com/cresset-tools/php-build-standalone/commit/2e395a5307c85de55218330c208e618fec62fe0c))
* **php-runtime:** freeze every published tool on a bump ([3ec1ad2](https://github.com/cresset-tools/php-build-standalone/commit/3ec1ad2ef9bd16f14f04578516666ee531409ac6))
* **php-runtime:** serve rabbitmq 4.2.6 and erlang 27.3.4.11 again ([56a0828](https://github.com/cresset-tools/php-build-standalone/commit/56a08282d4b51e18859f2d7fc6b045ffd0574fc3))


### Performance

* **php-runtime:** build Linux with LLVM 22 for PHP 8.5's tail-call VM ([771f298](https://github.com/cresset-tools/php-build-standalone/commit/771f298d0e7faeaa0069f5d1df6b841d7cd39ba3))


### CI

* **php-runtime:** fail a PR that would drop a tag the live index serves ([a903753](https://github.com/cresset-tools/php-build-standalone/commit/a903753e5c90d5fac97123872b6b5112e6025273))

## [0.2.25](https://github.com/cresset-tools/php-build-standalone/compare/v0.2.24...v0.2.25) (2026-12-01)


### Features

* **ext:** add the mongodb extension ([159c2db](https://github.com/cresset-tools/php-build-standalone/commit/159c2db356a3c71c9025d3d210c57c6f7f93d2ed))


### Dependencies

* bump pinned upstreams via scripts/update.py ([#157](https://github.com/cresset-tools/php-build-standalone/issues/157)) ([5f98a57](https://github.com/cresset-tools/php-build-standalone/commit/5f98a571c3a55e6da8095215787f8047cbc74667))

## [0.2.24](https://github.com/cresset-tools/php-build-standalone/compare/v0.2.23...v0.2.24) (2026-11-29)


### Features

* **bougie:** install extensions a manifest lists under requires ([07dd7d8](https://github.com/cresset-tools/php-build-standalone/commit/07dd7d8446cc889d09b0d218b77f231290d2ba30))
* **ext:** add memcached, with bundled libmemcached ([f8ab5a0](https://github.com/cresset-tools/php-build-standalone/commit/f8ab5a025dd149e172d6a9a5cf90ec4061ae7ee5))
* **ext:** add the ssh2 extension ([7e19926](https://github.com/cresset-tools/php-build-standalone/commit/7e1992601ad9638c5d293c4d975757396b308de2))
* **php-runtime:** add the amqp extension, with bundled librabbitmq ([9148403](https://github.com/cresset-tools/php-build-standalone/commit/9148403c18904a4bba3c1f29a7ec2e7717961f51))
* **php-runtime:** add the parallel extension for ZTS builds ([#137](https://github.com/cresset-tools/php-build-standalone/issues/137)) ([63035cc](https://github.com/cresset-tools/php-build-standalone/commit/63035ccdd999c95fd1960a732004776c657ab76f))
* **php-runtime:** build OpenSearch 3.10.1 alongside 2.19.5 ([d590037](https://github.com/cresset-tools/php-build-standalone/commit/d5900377f154530d82fc2e6c4ec71cffebf2f1e7))
* **php-runtime:** build phpredis with zstd and lz4 compression ([a835677](https://github.com/cresset-tools/php-build-standalone/commit/a83567782183fc475d3e3ac4f54471510dc7513b))
* **php-runtime:** ship the snappy extension ([fbaeff7](https://github.com/cresset-tools/php-build-standalone/commit/fbaeff7d55afa0b3d003a9cf61f445042535af69))
* **php-runtime:** ship zstd, lz4 and lzf extensions ([b12dfb8](https://github.com/cresset-tools/php-build-standalone/commit/b12dfb8dea2dc93fdd499482fc3d3c3be1b0f628))


### Bug Fixes

* **php-runtime:** keep the Mac mini runners off Magic Nix Cache's default ports ([3446e1e](https://github.com/cresset-tools/php-build-standalone/commit/3446e1e95f25b36f69050835e09a8d98c18963b1))

## [0.2.23](https://github.com/cresset-tools/php-build-standalone/compare/v0.2.22...v0.2.23) (2026-11-24)


### Bug Fixes

* **php-runtime:** build NSS with the toolchain's C++ compiler ([55c26d0](https://github.com/cresset-tools/php-build-standalone/commit/55c26d0a21a7530f0870da177b81c3a7a85b3619))
* **php-runtime:** isolate Magic Nix Cache per Mac mini runner ([f174481](https://github.com/cresset-tools/php-build-standalone/commit/f1744811ed7207dc790602b5feecc9b5c87dc56c))
* **php-runtime:** log the Mac mini in to FlakeHub per job ([c1572d2](https://github.com/cresset-tools/php-build-standalone/commit/c1572d2f9185586a147c80c976775630c6ef50d0))


### Dependencies

* bump pinned upstreams via scripts/update.py ([#130](https://github.com/cresset-tools/php-build-standalone/issues/130)) ([c0cb208](https://github.com/cresset-tools/php-build-standalone/commit/c0cb2082294eb492c98a5eb080bc46777edbeb87))
* bump pinned upstreams via scripts/update.py ([#140](https://github.com/cresset-tools/php-build-standalone/issues/140)) ([b356439](https://github.com/cresset-tools/php-build-standalone/commit/b3564399c6e782563919e4163c4f34219af19150))

## [0.2.22](https://github.com/cresset-tools/php-build-standalone/compare/v0.2.21...v0.2.22) (2026-11-19)


### Features

* **php-runtime:** add PHP 8.6 ([f9ed0e4](https://github.com/cresset-tools/php-build-standalone/commit/f9ed0e4540cebe62e1ca9bde89524c4bd189060c))


### Bug Fixes

* **php-runtime:** link PHP 8.6 ZTS on Darwin ([eb8e430](https://github.com/cresset-tools/php-build-standalone/commit/eb8e4309b2d333083cf8d3b796dbb8cc21bb71ce))
* **php-runtime:** use FlakeHub Cache on the Mac mini too ([00b8579](https://github.com/cresset-tools/php-build-standalone/commit/00b8579824773a65f71894b4c1b36484fa11966c))


### Dependencies

* bump pinned upstreams via scripts/update.py ([#127](https://github.com/cresset-tools/php-build-standalone/issues/127)) ([ce12e34](https://github.com/cresset-tools/php-build-standalone/commit/ce12e34ee25d1557c31fb4d6af2159418acc6374))


### CI

* **php-runtime:** build the darwin legs on the Mac mini ([96a5510](https://github.com/cresset-tools/php-build-standalone/commit/96a5510c7a1fb38f40b8008fd6d19fd381d66308))

## [0.2.21](https://github.com/cresset-tools/php-build-standalone/compare/v0.2.20...v0.2.21) (2026-11-09)


### Bug Fixes

* **php-runtime:** make freeze baseline work in the monorepo and jj workspaces ([6a1fe18](https://github.com/cresset-tools/php-build-standalone/commit/6a1fe18fa38d4f5f1df5ec3b02df96fd5fec0eae))


### Dependencies

* bump pinned upstreams (automated weekly) ([#126](https://github.com/cresset-tools/php-build-standalone/issues/126)) ([97faaad](https://github.com/cresset-tools/php-build-standalone/commit/97faaad6ab9c2f016c8a5d5867067d414402013f))

## [0.2.20](https://github.com/cresset-tools/php-build-standalone/compare/v0.2.19...v0.2.20) (2026-10-21)


### Bug Fixes

* **php-runtime:** bump PHP to 8.2.35 / 8.3.36 / 8.4.27 / 8.5.12 (security) ([3903d90](https://github.com/cresset-tools/php-build-standalone/commit/3903d902aa4e4405952bcffc3430664e2f743664))

## [0.2.19](https://github.com/cresset-tools/php-build-standalone/compare/v0.2.18...v0.2.19) (2026-10-21)


### Bug Fixes

* **deps:** bump MariaDB's vendored libfmt pin automatically ([#116](https://github.com/cresset-tools/php-build-standalone/issues/116)) ([f9452f8](https://github.com/cresset-tools/php-build-standalone/commit/f9452f82b1235b21b2fb8fb4a1598864877c93f1))
* **deps:** refuse weekly bumps that walk a pin backwards ([#121](https://github.com/cresset-tools/php-build-standalone/issues/121)) ([ab6e900](https://github.com/cresset-tools/php-build-standalone/commit/ab6e900184969ecb0c57320e9d035ee10bdb2dd9))
* **ext:** auto-load opentelemetry, at a prefix its conflicts check can use ([e53e909](https://github.com/cresset-tools/php-build-standalone/commit/e53e909402b49b084f7282ab2ace53b97830889e))


### Dependencies

* bump pinned upstreams (automated weekly) ([#111](https://github.com/cresset-tools/php-build-standalone/issues/111)) ([f5f10d1](https://github.com/cresset-tools/php-build-standalone/commit/f5f10d1f793de29e5bf1509515a056c1d4e02b95))
* bump pinned upstreams via scripts/update.py ([#118](https://github.com/cresset-tools/php-build-standalone/issues/118)) ([611b012](https://github.com/cresset-tools/php-build-standalone/commit/611b01217b10631760adb73ef5656651dcaf1ba8))
* bump pinned upstreams via scripts/update.py ([#120](https://github.com/cresset-tools/php-build-standalone/issues/120)) ([f0dbc6f](https://github.com/cresset-tools/php-build-standalone/commit/f0dbc6f5859ba7ee04e0071884122969f7e88792))

## [0.2.18](https://github.com/cresset-tools/php-build-standalone/compare/v0.2.17...v0.2.18) (2026-09-04)


### Features

* **ext:** add the observability pair — excimer and opentelemetry ([13fe6cb](https://github.com/cresset-tools/php-build-standalone/commit/13fe6cb4f75d531b22674ddd1cda372829bdf544))


### Bug Fixes

* **ext:** unbreak the opentelemetry build on Darwin ([#113](https://github.com/cresset-tools/php-build-standalone/issues/113)) ([4a7a2a8](https://github.com/cresset-tools/php-build-standalone/commit/4a7a2a83459d948a562726565f1219a64b5789e0))

## [0.2.17](https://github.com/cresset-tools/php-build-standalone/compare/v0.2.16...v0.2.17) (2026-08-26)


### Features

* **ext:** add the ReactPHP event-loop backends — ev, event and uv ([3ca8130](https://github.com/cresset-tools/php-build-standalone/commit/3ca81301df740503fbda40fce0c4211dcd81dea7))


### Dependencies

* bump pinned upstreams via scripts/update.py ([#107](https://github.com/cresset-tools/php-build-standalone/issues/107)) ([5acfa12](https://github.com/cresset-tools/php-build-standalone/commit/5acfa120ec908770cadec5c4a04ddf6908d952ca))

## [0.2.16](https://github.com/cresset-tools/php-build-standalone/compare/v0.2.15...v0.2.16) (2026-08-18)


### Dependencies

* bump pinned upstreams (automated weekly) ([#104](https://github.com/cresset-tools/php-build-standalone/issues/104)) ([5745d66](https://github.com/cresset-tools/php-build-standalone/commit/5745d66ad745c9f36aac7bb3a4fcb65a300f368d))

## [0.2.15](https://github.com/cresset-tools/php-build-standalone/compare/v0.2.14...v0.2.15) (2026-08-08)


### Features

* **sync:** phase 10 — run against the canonical store, one copy per host ([31e9995](https://github.com/cresset-tools/php-build-standalone/commit/31e99955d38a23b902fd1c0de1044338bf83b500))


### Dependencies

* bump pinned upstreams via scripts/update.py ([#102](https://github.com/cresset-tools/php-build-standalone/issues/102)) ([e9a2218](https://github.com/cresset-tools/php-build-standalone/commit/e9a2218c95b843767414c8cf938ba05f4c2b867d))
* bump pinned upstreams via scripts/update.py ([#99](https://github.com/cresset-tools/php-build-standalone/issues/99)) ([5f6fbd7](https://github.com/cresset-tools/php-build-standalone/commit/5f6fbd7647261110447c5873d8f7a5b96460e068))

## [0.2.14](https://github.com/cresset-tools/php-build-standalone/compare/v0.2.13...v0.2.14) (2026-07-08)


### Features

* **tools:** add MySQL 8.0 and 8.4 server bundles ([#96](https://github.com/cresset-tools/php-build-standalone/issues/96)) ([2c78d99](https://github.com/cresset-tools/php-build-standalone/commit/2c78d99250690d7a8ccc671949e5ecf05dfe0a45))


### Dependencies

* bump pinned upstreams (automated weekly) ([#95](https://github.com/cresset-tools/php-build-standalone/issues/95)) ([ffde799](https://github.com/cresset-tools/php-build-standalone/commit/ffde7990cc72f4e54d5e19cb01c3f2c6d4c6019c))


### CI

* allow failing the darwin matrix over to GitHub-hosted macOS via a repo variable ([#93](https://github.com/cresset-tools/php-build-standalone/issues/93)) ([fa852fa](https://github.com/cresset-tools/php-build-standalone/commit/fa852fa6df18e5fd02843d28354376b4311859a7))

## [0.2.13](https://github.com/cresset-tools/php-build-standalone/compare/v0.2.12...v0.2.13) (2026-07-02)


### Features

* **ext:** ship a default spx ini enabling the web UI on 127.0.0.1 ([#91](https://github.com/cresset-tools/php-build-standalone/issues/91)) ([cf86beb](https://github.com/cresset-tools/php-build-standalone/commit/cf86beb1370aea0f0d1206ea5ac1ea1c04957265))

## [0.2.12](https://github.com/cresset-tools/php-build-standalone/compare/v0.2.11...v0.2.12) (2026-07-01)


### Features

* **ext:** ship the spx web UI and auto-resolve it with no php.ini ([#89](https://github.com/cresset-tools/php-build-standalone/issues/89)) ([0da8861](https://github.com/cresset-tools/php-build-standalone/commit/0da88614df6fbd8b52945b6fd4f384e6812ec1c2))

## [0.2.11](https://github.com/cresset-tools/php-build-standalone/compare/v0.2.10...v0.2.11) (2026-06-30)


### Features

* **ext:** add php-spx profiler extension ([#84](https://github.com/cresset-tools/php-build-standalone/issues/84)) ([2a15bda](https://github.com/cresset-tools/php-build-standalone/commit/2a15bda95d86e7416580041e44f8606b7daa8db1))


### Dependencies

* bump pinned upstreams via scripts/update.py ([#83](https://github.com/cresset-tools/php-build-standalone/issues/83)) ([db55389](https://github.com/cresset-tools/php-build-standalone/commit/db553895e026476c0f70f6e292f9835a13cdec8d))

## [0.2.10](https://github.com/cresset-tools/php-build-standalone/compare/v0.2.9...v0.2.10) (2026-06-21)


### Features

* **tools:** add mailpit SMTP test server bundle ([#80](https://github.com/cresset-tools/php-build-standalone/issues/80)) ([a78eed4](https://github.com/cresset-tools/php-build-standalone/commit/a78eed42124c4aad1268b668bc29e8840b2e695b))

## [0.2.9](https://github.com/cresset-tools/php-build-standalone/compare/v0.2.8...v0.2.9) (2026-06-18)


### Dependencies

* bump pinned upstreams via scripts/update.py ([#78](https://github.com/cresset-tools/php-build-standalone/issues/78)) ([e1f190f](https://github.com/cresset-tools/php-build-standalone/commit/e1f190fe79eb5aebbfe282a258f8c31db6128807))

## [0.2.8](https://github.com/cresset-tools/php-build-standalone/compare/v0.2.7...v0.2.8) (2026-06-12)


### Features

* **ext:** ship protobuf 5.35.1, freeze 4.33.6 (release 2) ([#76](https://github.com/cresset-tools/php-build-standalone/issues/76)) ([1841592](https://github.com/cresset-tools/php-build-standalone/commit/184159287f24c483ed2fe050264ec3fb32fcc5ef))

## [0.2.7](https://github.com/cresset-tools/php-build-standalone/compare/v0.2.6...v0.2.7) (2026-06-12)


### Features

* **ext:** add protobuf native PECL extension ([#75](https://github.com/cresset-tools/php-build-standalone/issues/75)) ([e0ea871](https://github.com/cresset-tools/php-build-standalone/commit/e0ea8713520e26e2dd107ebbe0fb868f341f76a6))


### Bug Fixes

* **freeze:** hash served manifest bytes byte-exactly ([#71](https://github.com/cresset-tools/php-build-standalone/issues/71)) ([f24ef66](https://github.com/cresset-tools/php-build-standalone/commit/f24ef667ef6433d148dee223fed3e97859da400c))


### Dependencies

* bump pinned upstreams (automated weekly) ([#73](https://github.com/cresset-tools/php-build-standalone/issues/73)) ([0320420](https://github.com/cresset-tools/php-build-standalone/commit/03204208bef3dbec9e000902d9f2bf4b49a0dac8))

## [0.2.6](https://github.com/cresset-tools/php-build-standalone/compare/v0.2.5...v0.2.6) (2026-06-04)


### Bug Fixes

* **build:** capture php -m before grep in load-audit (pipefail SIGPIPE race) ([#69](https://github.com/cresset-tools/php-build-standalone/issues/69)) ([7a3487d](https://github.com/cresset-tools/php-build-standalone/commit/7a3487d606671062e443522056b35d9b1664fa2b))
* **musl:** enable gettext (musl implements it in libc) ([#67](https://github.com/cresset-tools/php-build-standalone/issues/67)) ([79bb380](https://github.com/cresset-tools/php-build-standalone/commit/79bb3805f59f72506a7816b2c54a8076788625f0))

## [0.2.5](https://github.com/cresset-tools/php-build-standalone/compare/v0.2.4...v0.2.5) (2026-06-03)


### Features

* add x86_64-unknown-linux-musl target (PHP + extensions) ([#64](https://github.com/cresset-tools/php-build-standalone/issues/64)) ([4cedd45](https://github.com/cresset-tools/php-build-standalone/commit/4cedd45bec29b3c1cc6230363cde38db09b1bf7e))

## [0.2.4](https://github.com/cresset-tools/php-build-standalone/compare/v0.2.3...v0.2.4) (2026-06-03)


### Bug Fixes

* **jdk:** emit blob.size in the tool manifest ([914026e](https://github.com/cresset-tools/php-build-standalone/commit/914026e737f5d0fdb6c0c0b47b87e4a8e2bc6997))
* **jdk:** emit blob.size in the tool manifest ([ac093cc](https://github.com/cresset-tools/php-build-standalone/commit/ac093ccbfc4871daa9ce77228c6afbe02c1d07ae))

## [0.2.3](https://github.com/cresset-tools/php-build-standalone/compare/v0.2.2...v0.2.3) (2026-05-29)


### Bug Fixes

* **freeze:** hash served manifest bytes with trailing newline ([2a0fbc9](https://github.com/cresset-tools/php-build-standalone/commit/2a0fbc9178c86cab9b9725616ebb157bcc769979))
* **freeze:** hash served manifest bytes with trailing newline ([b34eb34](https://github.com/cresset-tools/php-build-standalone/commit/b34eb34bbb6e8974e44a4e8b84c8bd425229a9c2))
* **redis:** auto-adapt to upstream dropping -lstdc++ in 8.8.0 ([3a9fad4](https://github.com/cresset-tools/php-build-standalone/commit/3a9fad49de6efac1f1b60ac7e33c73a0bb0ea966))
* **redis:** auto-adapt to upstream dropping -lstdc++ in 8.8.0 ([36ca3f2](https://github.com/cresset-tools/php-build-standalone/commit/36ca3f2ac643769716116dc45f259e975053cce4))


### Dependencies

* bump pinned upstreams via scripts/update.py ([bc22391](https://github.com/cresset-tools/php-build-standalone/commit/bc22391000c6857a7e97515951d5488da750dfbe))


### CI

* fix FlakeHub OIDC + rename deprecated app-id input ([9c2f88c](https://github.com/cresset-tools/php-build-standalone/commit/9c2f88c690e2536ddfa259f339f6c65d136810d6))
* grant id-token write to update-sources and rename app-id input ([23f17c2](https://github.com/cresset-tools/php-build-standalone/commit/23f17c255dc502a1577ff861df42a781730d0538))

## [0.2.2](https://github.com/cresset-tools/php-build-standalone/compare/v0.2.1...v0.2.2) (2026-05-22)


### Features

* **php:** build ZTS variant alongside NTS for every PHP minor ([b885668](https://github.com/cresset-tools/php-build-standalone/commit/b885668990e1af233cdb6c6a7916f14112689fab))
* **php:** build ZTS variant alongside NTS for every PHP minor ([d218cd9](https://github.com/cresset-tools/php-build-standalone/commit/d218cd9cc3b972aea6e761e0e14c5ca02c554a9f))


### Dependencies

* bump pinned upstreams via scripts/update.py ([c71707d](https://github.com/cresset-tools/php-build-standalone/commit/c71707d53041517c8ae8f6210a53a979013e9d00))

## [0.2.1](https://github.com/cresset-tools/php-build-standalone/compare/v0.2.0...v0.2.1) (2026-05-16)


### Features

* **php:** publish php-common+xml extensions and fix store-path RPATHs ([eb8c4a0](https://github.com/cresset-tools/php-build-standalone/commit/eb8c4a082bc6f63e51d82cf4438b74a7c785dbfb))
* **php:** publish php-common+xml extensions and fix store-path RPATHs ([0bc65ab](https://github.com/cresset-tools/php-build-standalone/commit/0bc65ab1bb739f3f195eeab6b194a1f4fca45718))

## [0.2.0](https://github.com/cresset-tools/php-build-standalone/compare/v0.1.20...v0.2.0) (2026-05-16)


### ⚠ BREAKING CHANGES

* **tools:** tool tarball binaries now require their closure libs to be installed in a sibling store/ directory and (for opensearch/rabbitmq) their requires_tools[] entries to be resolved. Clients from before bougie grows closure-walking + requires_tools support (UNBUNDLE_PLAN.md phases 0–2) cannot install these artifacts. Old self-bundled tool tarballs from prior publishes remain reachable under their original /versions/<V>/ snapshots.
* **php:** consumers who unpacked the interpreter tarball directly and expected opcache/readline/pdo/etc. to be loaded must now fetch the matching per-ext tarballs. The bougie default-install policy (separate repo) reproduces apt install php8.2-cli on top of the bare interpreter.
* **cli:** rename `bougie services up`/`down` → top-level `bougie up`/`down`
* **server:** retire `server add/remove`; document --config-required `server run`

### Features

* **tools:** split bundled C-libs and embedded runtimes out of tool tarballs ([708a948](https://github.com/cresset-tools/php-build-standalone/commit/708a948a9eb3c87f3a536ab8b70fe71f8bb62907))


### Bug Fixes

* **php:** drop pcntl from extensions attrset (now static, no .so) ([ca9ff56](https://github.com/cresset-tools/php-build-standalone/commit/ca9ff56f841b2aa4a844c1ba64ab63de8cbaa7bb))
* **php:** re-enable --with-ffi=shared, side-step glibc 2.17 string-inline macros ([0d84f38](https://github.com/cresset-tools/php-build-standalone/commit/0d84f3822c85cb71d6e3505d8322e0c8db44010b))


### Refactoring

* **php:** ship Debian-faithful interpreter tarball (Phase A+B) ([50eadc7](https://github.com/cresset-tools/php-build-standalone/commit/50eadc7071cac1e7a42f43455c5a1d05378d7e22))


### Documentation

* **cli:** rename `bougie services up`/`down` → top-level `bougie up`/`down` ([692de47](https://github.com/cresset-tools/php-build-standalone/commit/692de47b89d17da665c4c8a67b4a0b9071c4c97b))
* **server:** retire `server add/remove`; document --config-required `server run` ([e2c07e4](https://github.com/cresset-tools/php-build-standalone/commit/e2c07e4f9a0d0c198104e75c07e5c4e85d549c30))

## [0.1.20](https://github.com/cresset-tools/php-build-standalone/compare/v0.1.19...v0.1.20) (2026-05-15)


### Features

* **php:** add xsl extension via bundled libxslt 1.1.43 ([1622efd](https://github.com/cresset-tools/php-build-standalone/commit/1622efddb5a5a4bdb7b9a27aaf740e6963a3dd66))
* **php:** add xsl extension via bundled libxslt 1.1.43 ([2941894](https://github.com/cresset-tools/php-build-standalone/commit/29418946f982795ceac482750df59dccf8446365))

## [0.1.19](https://github.com/cresset-tools/php-build-standalone/compare/v0.1.18...v0.1.19) (2026-05-14)


### Bug Fixes

* **validate-index:** skip per-bundle blob HEAD for frozen artifacts ([d9c17e5](https://github.com/cresset-tools/php-build-standalone/commit/d9c17e591b17b4de3c4eb23dbbe070fe8a3070e5))
* **validate-index:** skip per-bundle blob HEAD for frozen artifacts ([dc37037](https://github.com/cresset-tools/php-build-standalone/commit/dc3703790121df6ef94f87da6888d078df24fc1b))

## [0.1.18](https://github.com/cresset-tools/php-build-standalone/compare/v0.1.17...v0.1.18) (2026-05-14)


### Bug Fixes

* **index:** emit frozen section entries only for targets the leg built ([62dc57e](https://github.com/cresset-tools/php-build-standalone/commit/62dc57e070fdbb995bd0a8535dbba51a70c7a9af))
* **index:** emit frozen section entries only for targets the leg built ([0875de8](https://github.com/cresset-tools/php-build-standalone/commit/0875de87c4daa3e5f5d69cbf6fdd15d27ab54f6e))

## [0.1.17](https://github.com/cresset-tools/php-build-standalone/compare/v0.1.16...v0.1.17) (2026-05-14)


### Features

* add erlang and rabbitmq tool bundles ([6699681](https://github.com/cresset-tools/php-build-standalone/commit/6699681b3139add575dd98995e7606ca389074bc))
* add erlang/otp tool bundle ([7b7ccda](https://github.com/cresset-tools/php-build-standalone/commit/7b7ccda2031f3ff0b35490fce1c9d3f8de50bdd9))
* add rabbitmq tool bundle ([f5089b2](https://github.com/cresset-tools/php-build-standalone/commit/f5089b220269bc5dce8e32d0e9effcba78691477))


### CI

* add dedicated build jobs for erlang and rabbitmq ([49783e2](https://github.com/cresset-tools/php-build-standalone/commit/49783e2aa8345fb787df2a7ef451f65fd44d688f))
* drop rabbitmq build job — pure repackage, no compile ([71fbfaf](https://github.com/cresset-tools/php-build-standalone/commit/71fbfafd220786d5783668df3eb8c13af9ab3834))

## [0.1.16](https://github.com/cresset-tools/php-build-standalone/compare/v0.1.15...v0.1.16) (2026-05-14)


### Features

* add jdk and opensearch tool bundles ([62f026b](https://github.com/cresset-tools/php-build-standalone/commit/62f026b88686c407eea8560db22510a1a3e07341))
* add jdk and opensearch tool bundles ([00aad87](https://github.com/cresset-tools/php-build-standalone/commit/00aad87ccb16e07c92406c5b24cea432a680901a))


### CI

* add dependabot for github-actions ([52d13db](https://github.com/cresset-tools/php-build-standalone/commit/52d13db4fc24cd37961f2e2d7347c92ee6fec5c4))
* add dependabot for github-actions ([d35b617](https://github.com/cresset-tools/php-build-standalone/commit/d35b617eabef3884d3f7b561f7826aca9cdcb50e))
* add release-please for automated releases ([531a258](https://github.com/cresset-tools/php-build-standalone/commit/531a25818feda50d0f64273974ab10bef3d4d485))
* add release-please for automated releases ([da7761a](https://github.com/cresset-tools/php-build-standalone/commit/da7761ab8e8201482bb7795f50debbce9ba2fc00))
* authenticate bot workflows via GitHub App ([f48dc22](https://github.com/cresset-tools/php-build-standalone/commit/f48dc22b999db28b2a568fd99eff45f4470d7c53))
* authenticate bot workflows via GitHub App ([0b2b36e](https://github.com/cresset-tools/php-build-standalone/commit/0b2b36e436e1617867846f6ec78969d6e22de55f))
