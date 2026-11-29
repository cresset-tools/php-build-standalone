# php-build-standalone — repo state

A PBS-shaped PHP distribution: relocatable, dynamically-linked PHP with
`$ORIGIN`-based RPATHs and bundled C-lib deps. The interpreter tarball
itself is **Debian-aligned** (mirrors `dpkg -L php8.x-cli`); everything
outside the core ships as a separately-addressable per-extension `.tar.zst`
plus per-store-path tarballs for shared bundled C-libs. The companion CLI
([`bougie`](https://github.com/cresset-tools/bougie), `~/bougie`) consumes
the published index.

This document is the LLM helper's orientation: what's here, where it lives,
and the workflows that actually get used. For end-user docs see `README.md`;
for the distribution wire format see `DISTRIBUTION.md`.

## What ships today

- **PHP 8.1 / 8.2 / 8.3 / 8.4 / 8.5 / 8.6** (patch pins in
  `shared/sources.nix`), each as both **NTS and
  ZTS** flavors (ZTS was added on `feat/zts-build`, commit `d218cd9`).
  CLI + FPM SAPIs.
- **Targets:** `x86_64-unknown-linux-gnu` (glibc 2.17 floor, manylinux2014
  baseline via CentOS 7 sysroot + clang 18), `x86_64-unknown-linux-musl`
  (musl 1.2.5 via nixpkgs `pkgsMusl`, dynamically linked against system musl —
  runs on Alpine; PHP + extensions only, no service/tool bundles — added 0.2.5),
  and `aarch64-apple-darwin` (macOS 11+). No aarch64-linux yet.
  **`x86_64-pc-windows-msvc` carries tool bundles only** (no PHP: bougie
  gets Windows PHP from windows.php.net). The `windowsLeg` in `flake.nix`
  builds it on the x86_64-linux runner by repacking official upstream
  Windows zips at pinned hashes (`platforms."x86_64-windows"` in
  `sources.nix`); nothing is compiled for Windows. Manifests record
  `libc = { family = "msvc"; min = "10.0"; }`. Today: mailpit. Each tool
  is added as bougie's Windows supervisor learns to run it (bougie's
  `WINDOWS_SERVICES_PLAN.md`), and each needs a check in the
  `smoke-windows-tools` CI job, which runs it on a Windows runner.
- **Per-ext tarballs:** xdebug, imagick, redis, memcached, vips *(Linux only)*,
  igbinary, msgpack, apcu, pcov, spx, ev, event, uv, amqp, excimer,
  opentelemetry, zstd, lz4, lzf, snappy, parallel *(ZTS only)*,
  ssh2 *(bundled libssh2)*, plus every
  shared extension PHP's configure produces (curl, gd, intl, mbstring, mysqli,
  pdo_mysql, pdo, pgsql, pdo_pgsql, sqlite3, pdo_sqlite, bz2, zip, soap,
  exif, bcmath, calendar, ftp, shmop, sockets, sysv{msg,sem,shm}, gmp, xsl,
  ctype, dom, fileinfo, iconv, phar, posix, simplexml, tokenizer, xml,
  xmlreader, xmlwriter, mbstring, opcache *(.so on 8.1–8.4; static into
  bin/php on 8.5+)*, gettext *(Linux only)*). Not every PECL extension
  builds on every minor — `extensionUnavailable` in `shared/sources.nix`
  is the list (most of them on 8.6, protobuf on 8.1).
- **Observability:** `excimer` (Wikimedia's low-overhead sampling
  profiler — the production-safe complement to xdebug/pcov/spx) and
  `opentelemetry` (the `zend_observer` bridge the `open-telemetry/*`
  Composer packages hook into for auto-instrumentation). Neither takes a
  bundled C-lib; both manifests carry an empty closure. Both auto-load,
  `excimer` at the usual 20- and `opentelemetry` at 50- — see the prefix
  trap below for why that number matters.
- **ReactPHP event loops:** `ev` / `event` / `uv` are the three backends
  [reactphp.org/event-loop](https://reactphp.org/event-loop/) documents as
  current (`ExtEvLoop` / `ExtEventLoop` / `ExtUvLoop`); without one, ReactPHP
  falls back to `StreamSelectLoop` and its `FD_SETSIZE` ceiling. `ev` vendors
  libev in-tree; `event` and `uv` brought in two new bundled C-libs,
  `shared/libevent.nix` and `shared/libuv.nix`. See the socket_ce trap below.
- **Tools** (separate kinds, served under `sections/tool/<name>`):
  `tools/mariadb`, `tools/mysql` (Oracle MySQL Community Server, 8.0 + 8.4,
  Linux + Darwin), `tools/redis` (server), `tools/mkcert` (with NSS).
- **Distribution layer:** two-tier index (root → per-target sections),
  content-addressed blob paths (`blobs/<sha256[0:2]>/<sha256>`),
  `{INDEX_BASE}` / `{BLOB_BASE}` placeholders, cosign keyless OIDC
  signature on `index.json`, yank surface (`yanks.json`), frozen-artifact
  splice (`frozen/*.json`), reproducibility audit. Public hosts:
  `index.bougie.tools` and `blobs.bougie.tools`.
- **CI:** `.github/workflows/build.yml` builds the matrix per-leg
  (Linux + Darwin), assembles `release-bundle-{linux,musl,darwin,windows}`
  artifacts (the windows bundle is smoke-tested on `windows-latest`),
  and on `v*` tag runs `publish` which merges, validates, signs, uploads
  `publish-tree`, and rsyncs to the cresset-tools/infra origin (CAX11 +
  Cloud Volume).

## Repo layout (skim)

```
flake.nix                 fans phpVersions × {nts,zts} × {linux,darwin} into
                          phpVariants.<system>.<minor>[_zts].{php, tree,
                          tarball, extensions.<name>, storePathTarballs.<dep>,
                          release}. Defines coreExtensions=[] and
                          coreDepNames (zlib, openssl, libxml2, libsodium,
                          +libiconv on Darwin) — the Debian-aligned set
                          kept in the interpreter tarball.

shared/                   component-agnostic build infra (toolchain, sysroot,
                          mkDep, finalize, generic tarballs, bundled C-libs).
  sources.nix             per-dep {url, sha256, version} pins + phpVersions
                          + <ext>Versions + latestPhp.
  sysroot.nix             CentOS 7 RPM sysroot (Linux glibc 2.17 floor).
  clang-toolchain.nix     wrapped clang-18 + lld → sysroot.
  toolchain-darwin.nix    nixpkgs clang wrapper, MACOSX_DEPLOYMENT_TARGET=11.0.
  mkDep.nix               derivation factory with autotools template +
                          declarative knobs (configureFlags, auditLibs,
                          postInstallCleanup…) and a deps-list dispatcher.
  <dep>.nix               per-dep mkDep call; either pure autotools template
                          or dispatches to a per-dep build-<dep>.sh.
  tree.nix                merges per-dep $outs into one install/ root, runs
                          finalize.
  finalize-{linux,darwin}.sh + finalize-common.sh
                          strip → patchelf/install_name_tool → per-binary
                          RPATHs → .pc/.la detoxify → text-file /nix/store
                          scrub → audit gates A–E.
  closure.nix             walks the finalized tree, emits closures.json
                          (per-.so transitive store-path closure).
  tarball-store-path.nix  per-store-path .tar.zst + .sha256.
  index.nix               cross-leg index.json + per-target sections.
                          Takes yanksFile + frozenFiles. {INDEX_BASE} /
                          {BLOB_BASE} placeholders. THIS IS THE INDEX
                          GENERATOR (not php/index.nix).
  update/                 per-package version-bump scripts driven by
                          scripts/update.py.

php/                      PHP interpreter + PECL/builtin extension tarballs.
  patches/                NNNN-name@LO-HI.patch — range-suffixed, auto-
                          dispatched by prepare-php.sh.
  build-php.sh            configures + builds PHP. Carries the Debian-
                          aligned static-vs-shared flag flips. Emits no
                          conf.d fragments — per-ext tarballs do that.
  tarball.nix             interpreter .tar.zst + JSON metadata. Prunes
                          every .so + every non-core store/<dep>/ to the
                          Debian-aligned core set at staging.
  tarball-extension.nix   per-extension .tar.zst + manifest declaring the
                          extension's bundled C-lib closure.
  <ext>.nix + build-<ext>.sh
                          per-PECL-ext mkDep wrapper, built via the shipped
                          phpize against the relocated PHP.

tools/                    Standalone tool bundles. Each subdir builds a
                          relocatable .tar.zst that index.nix serves under
                          sections/tool/<name>. mysql/ fans out over two
                          server lines (8.0 + 8.4) that coexist in one
                          sections/tool/mysql section, like a two-minor PHP.
  mariadb/ mysql/ redis/ mkcert/

frozen/                   one JSON file per artifact that should remain
                          installable after the live matrix drops it (EOL'd
                          PHP minors, superseded patches). The index
                          generator splices these into the section
                          accumulators at generation time.

scripts/
  merge-publish-tree.sh   unions Linux + Darwin release-bundles into one
                          publish tree (deep-merges index.json roots).
  validate-publish-tree.sh
                          walks root → section → manifest → blob hash chain.
  sign-publish-index.sh   cosign keyless signature on index.json (Sigstore
                          bundle output).
  rsync-publish-tree.sh   three-pass push to origin: blobs first (additive),
                          then index_tree/ to /srv/index-versions/<VERSION>/,
                          then atomic symlink flip of /srv/index.
  freeze-publish-entries.sh / auto-freeze-superseded.sh
                          captures index artifacts into frozen/*.json.
  lint-frozen-coverage.sh runs in CI on every PR; fails if a patch bump
                          lacks a frozen entry covering the superseded tag.
  update-lib.sh / update-php-version.sh
                          version-bump helpers consumed by update/.

tests/
  distros.txt + run-matrix.sh + smoke.sh
                          14-distro container smoke matrix. PHP_TARBALL=path
                          overrides the default lookup.

yanks.json                yank declarations (tag → reason); consumed by
                          shared/index.nix at index generation.
```

## Workflows that actually matter

### Building locally

```sh
nix build .#phpVariants.x86_64-linux.8_5.tarball       # NTS interpreter
nix build .#phpVariants.x86_64-linux.8_5_zts.tarball   # ZTS interpreter
nix build .#phpVariants.x86_64-linux.8_5.extensions.xdebug
nix build .#release-bundle                              # full per-leg tree
```

Underscore (not dot) in the attribute path — `8_5_zts`, not `8.5-zts` —
because the Nix CLI treats `.` as an attribute-path separator.

### Adding a new extension

1. Decide: PECL (own source pin) or built-in (PHP's own configure
   produces the `.so`).
2. **Built-in:** add a `mkBuiltinExt "<name>"` line to `flake.nix`
   under the `extensions` attrset. The PHP build already passes
   `--enable-<name>=shared`; the flake just needs to package the
   already-produced `.so` as a per-ext tarball.
3. **PECL:** add `<extName>` and `<extName>Spec` entries to
   `shared/sources.nix`; create `php/<extName>.nix` calling `mkDep` with
   `deps=[php (+ any bundled C-libs)]` and `build-<extName>.sh`;
   wire into the `extensions` attrset with `mkExt {...}`.
4. Update `tests/smoke.sh` if the extension belongs in the smoke set.
5. **Always build before pushing.** A new extension or tool must build
   successfully locally before you push — never push an unbuilt one.
   `nix build .#phpVariants.x86_64-linux.8_5.extensions.<name>` for an
   extension (sweep the relevant PHP minors / variants); for a tool build
   its `tools/<name>` attribute. Pushing CI-first to find out it doesn't
   compile is not acceptable.

### Bumping a version

Driven by `scripts/update.py [--package <pkg>] [--dry-run]`, which runs
the per-package scripts under `shared/update/<pkg>.sh` and is the **sole
writer** of `shared/sources.nix` — the scripts only emit
`{version,url,sha256}` JSON on stdout (`sha512` instead for the pins that
carry one, rabbitmq and opensearch; `$PBS_HASH_ALGO` says which). The path
under `shared/update/` is the attr path, to any depth
(`opensearchVersions/2/plugins/analysis-icu.sh`). **Every pin in
`sources.nix` has a script**: a new pin needs one in the same commit.
PECL extensions are one line (`pbs_pecl_update <name> '<series regex>'`).
Assign the hash before emitting (`sha=$(pbs_prefetch_hash "$url")`) — a
failed `$(...)` inlined as an argument does not trip `set -e`. (There is no `.#update` flake
app; `.github/workflows/update-sources.yml` calls the script directly.)
The PHP bump helper is `scripts/update-php-version.sh`; the C-lib bump
helper is `scripts/update-lib.sh`. Commit messages follow Conventional
Commits (release-please drives versioning).

The orchestrator refuses two kinds of bump: one that moves a pin
*backwards* (`is_regression` — a version we already shipped is frozen as
superseded, so re-pinning it makes the index builder reject the whole
tree), and one that moves a stable pin onto a *prerelease*
(`is_prerelease`). It refuses only the offending entry, so the rest of
the week's bumps still land in the PR; `update-sources.yml` then fails
the run after the PR exists, so a refusal is red rather than a log line.
If upstream really did change scheme, edit `sources.nix` by hand.

Prerelease -> final is allowed, and a pin that is already a prerelease is
left to move freely — `sources.igbinaryVersions."3.2"` is deliberately an
RC (see the comment there), and the rule is not meant to fight it.

That "sole writer" rule is why a pin some *other* file needs still lives
in `sources.nix`: `sources.mariadb-libfmt` is the fmt archive MariaDB's
own `cmake/libfmt.cmake` wants to download at build time, and it sits
there so `shared/update/mariadb-libfmt.sh` can move it in step with a
MariaDB bump. `tools/mariadb/build-mariadb.sh` asserts the two agree.

When a PHP minor's patch version moves, the previously-shipped patch's
tag is superseded — `auto-freeze-superseded.sh` captures the old
artifact's section_entry + manifest into `frozen/php-<minor>.json`, so
the old patch stays installable. CI's `lint-frozen-coverage` job
catches missed freezes.

### Adding a new PHP minor

The matrix is driven by `phpVersions` in `shared/sources.nix`. Add an
entry there; the flake fans out NTS + ZTS variants automatically.
Patches in `php/patches/` are range-suffixed (`@81-99`, `@84-99`,
etc.) — extend ranges only if the new minor needs different handling.

The rest of the checklist, none of which the flake does for you:

- Add the minor's rows to the `build-tarball` matrix (glibc, Darwin,
  musl × NTS, ZTS) and to the `distro-matrix` list in
  `.github/workflows/build.yml`.
- Add `shared/update/phpVersions/<minor>.sh` so the weekly bump tracks it.
- Build the tree with `--keep-going` and see which PECL extensions
  compile. A new minor usually removes internal APIs the pinned releases
  still use. For each failure, in order of preference: point the minor at
  a newer series through `extensionMatrix` in `shared/sources.nix` (leaves
  the other minors' artifacts byte-identical), or list the extension in
  `extensionUnavailable` until upstream releases. Check the existing
  minors' `release` derivation paths are unchanged afterwards.
- `latestPhp` is a separate, deliberate bump.

### Patches against PHP source

`prepare-php.sh` dispatches `php/patches/NNNN-name@LO-HI.patch` based
on the current PHP version. Naming convention is enforced — drop a
patch file in, the dispatcher picks it up. Overlapping ranges within a
group (same `NNNN`) fail loudly.

`php/patches/` is an input to every PHP derivation, so adding a file
there changes the hash of every minor on every platform. A fix that only
one platform/minor needs can instead be applied from a pre-configure
snippet selected in `php/php.nix`: `build-php-pre-configure-darwin-86.sh`
applies `php/patches-darwin/scanner-globals-tls.patch` for Darwin ZTS on
8.6+ and leaves every other derivation untouched.

The relocation glue is the header-only `main/pbs_relocate.h`, dropped
in by `prepare-php.sh`; patches call into it to resolve `$prefix` from
`/proc/self/exe` at runtime.

### Smoke testing a tarball locally

```sh
nix run .#smoke-test-tarball                # builds + extracts + probes
PHP_TARBALL=result/php-*.tar.zst nix run .#smoke-test-tarball
```

The full multi-distro matrix is `tests/run-matrix.sh` (Docker required).

## Architecture: content-addressed store

Every bundled C library lives at

```
<install>/store/<name>-<version>-<hash>/
```

where `<hash>` is the Nix derivation hash — a deterministic function of
source tarball SHA256, toolchain identity, configure flags, patch set, and
`SOURCE_DATE_EPOCH`. The derivation hash is promoted from internal-only to
a public id; the bougie CLI uses it as the dedup key.

Every extension `.so` carries an RPATH pointing at the specific store
paths for its build-time deps. Extensions live three levels deep under
`<install>/`, so extension RPATHs use `$ORIGIN/../../../store/<name>-<ver>-<hash>/lib`;
`bin/php` itself uses `$ORIGIN/../store/<name>-<ver>-<hash>/lib`:

```
<install>/lib/extensions/no-debug-non-zts-20240924/
  curl.so      RPATH = $ORIGIN/../../../store/libcurl-8.5.0-9d2e1b/lib
                     : $ORIGIN/../../../store/openssl-3.5.6-a7c4f8/lib
                     : $ORIGIN/../../../store/zlib-1.3.2-50f2c4/lib
                     : $ORIGIN/../../../store/nghttp2-1.59.0-aa7301/lib
```

When two extensions agree on a `(name, version, hash)` triple they resolve
to the same on-disk path, ld.so loads the file once and shares it across
both. When they disagree they get isolated copies via different store
paths. Sharing happens when build inputs agree; isolation happens
automatically when they diverge. This is the property Python wheels can't
get — per-wheel hashing is a collision-avoidance suffix, not a content
address — and the reason every extension build *must* go through this
repo's flake to keep the dedup contract.

### What the hash covers

Inputs to the derivation hash, in stability order:

1. **Source identity** — upstream tarball URL + SHA256 (`shared/sources.nix`).
2. **Patch set** — every patch applied, by file content.
3. **Toolchain** — clang 18 + lld + CentOS 7 sysroot on Linux; nixpkgs
   clang + macOS SDK on Darwin.
4. **Configure flags** — exact arguments to `configure` / `cmake` / `meson`.
5. **Build environment** — `SOURCE_DATE_EPOCH`, `LC_ALL=C`, locale-stable
   sort, deterministic file ownership (via `setup-env.sh` + toolchain wrapper).
6. **C ABI choices** — target triple, libc symbol floor (GLIBC_2.17),
   `-fPIC`, `-fvisibility=hidden`.

Nix already encodes 1–4 in the derivation hash; 5–6 land via build infra.
Reproducibility is a *correctness* property — the dedup contract relies on
two consecutive builds of the same derivation producing byte-identical
output. The reproducible-index CI job is the gate for this.

## Architecture: closure-coherence model

Every extension's tarball ships with a JSON manifest declaring its full
transitive store-path closure:

```json
{
  "name": "curl",
  "version": "8.5.0-php8.4",
  "abi": {"php": "8.4", "zend_module_api_no": "20240924", "ts": false, "debug": false},
  "platform": {"os": "linux", "arch": "x86_64", "libc": "glibc", "libc_min": "2.17"},
  "extension": {
    "path": "lib/extensions/no-debug-non-zts-20240924/curl.so",
    "sha256": "..."
  },
  "closure": [
    {"name": "libcurl", "version": "8.5.0", "hash": "9d2e1b", "sha256": "...", "url": "..."},
    {"name": "openssl", "version": "3.5.6", "hash": "a7c4f8", "sha256": "...", "url": "..."},
    {"name": "zlib", "version": "1.3.2", "hash": "50f2c4", "sha256": "...", "url": "..."},
    {"name": "nghttp2", "version": "1.59.0", "hash": "aa7301", "sha256": "...", "url": "..."}
  ]
}
```

Each `closure` entry is a separately-downloadable per-store-path tarball
(`shared/tarball-store-path.nix`). The CLI's install flow walks the closure,
fetches only the store paths it doesn't already have locally, and skips
anything content-identical. There is no interpreter-extension lockstep
coupling: an extension built against a different interpreter's libssl can
coexist with the current interpreter as long as the right store path is
fetched.

## Architecture: build authority

The hash agreement that makes dedup work is reproducible build
infrastructure, not a spec. Three layers, each lower-friction than the last:

1. **Canonical recipe = this repo's Nix flake.** `nix build .#phpVariants.…`
   produces artifacts whose closure references the same store paths as the
   official interpreter build. Anyone with Nix gets dedup for free.
2. **An official Docker image** wraps the flake for authors who don't want
   to learn Nix (still TODO — not built yet).
3. **Hosted runner time** for extension authors with zero local setup
   (still TODO — would consume PRs with extension source + manifest and
   publish through the canonical flake).

Extensions built outside this pipeline still load and work; they just get
private store paths and forfeit dedup. "Use the official path" is the path
of least resistance, not a fence.

## Architecture: libssl pinning

Process-global C-library state is the wheels-style hazard: two copies of
the same C lib mean two connection pools, two signal-handler sets, two
PRNG instances. For PHP's actual extension set, only **libssl** has
dangerous global state (PRNG, CA cache, session cache, FIPS init).

Position: **libssl is pinned to the canonical interpreter closure** and
never duplicated across the official channel. Extensions requiring a
divergent libssl must bundle privately and accept the wheels-regression.
Every other bundled C lib (libcurl, libxml2, ICU, libzip, libpng, sqlite,
…) has per-instance-isolated state safe enough that version divergence is
acceptable.

## Architecture: interpreter tarball anatomy

Mirrors Debian Bookworm's `dpkg -L php8.x-cli` literally. Anything Debian
builds with `--enable-X` (no `=shared`) is statically linked into
`bin/php`; anything Debian ships as a `.so` (the `php8.x-common` /
`-opcache` / `-readline` set) and anything PECL ships out-of-band travels
as a per-ext tarball instead.

- `bin/php`, `bin/php-fpm`, `bin/phar`, `bin/phpize`, `bin/php-config` —
  SAPI + build-system binaries.
- `lib/extensions/<api>/` — **empty by default.** `coreExtensions=[]` in
  `flake.nix:266` prunes every `.so` in `tarball.nix` at staging.
  The `.so`s are still produced at build time (the per-ext tarballs need
  them) but they don't ship in the interpreter tarball.
- `etc/php/conf.d/` — pruned to empty alongside the `.so`s; per-ext
  tarballs emit their own conf.d fragments at consumer-install time.
- `etc/php/php.ini`, `etc/php/php-fpm.conf` — relocatable defaults per the
  `pbs_relocate.h` patches.
- `store/` — closure for the core set only: zlib, openssl, libxml2,
  libsodium (+ libiconv on Darwin). Optional bundled deps (ICU, libcurl
  + nghttp2, libpq, oniguruma, sqlite, the gd/imagemagick image-delegate
  stack, glib + libvips, etc.) ship as per-store-path tarballs that bougie
  fetches on demand. `coreDepNames` at `flake.nix:276` controls the
  filter.

Audit gates in `finalize-linux.sh` / `finalize-darwin.sh` walk the **full
pre-prune tree**, so RPATHs validate end-to-end at build time. Shipped
binaries keep their `$ORIGIN/../store/<storeName>/lib` RPATHs pointing at
optional store paths even when those store paths aren't in the interpreter
tarball — they resolve once the consumer also installs the matching
per-store-path tarball.

## Stale traps to avoid

- **Index generator is `shared/index.nix`**, not `php/index.nix`. Older
  comments may still point at the latter — that file no longer exists.
- **Strip MUST run before patchelf.** Reversing the order silently
  corrupts version-symbol resolution and produces "no version
  information available" warnings. The order is enforced in
  `finalize-linux.sh`; don't reorganize it.
- **opcache split varies by PHP minor.** On 8.5+ opcache is statically
  built into `bin/php`; on 8.1–8.4 it ships as a `.so` per-ext tarball.
  The flake's `mkBuiltinExt` table reflects this — don't blindly add
  `opcache` for every minor.
- **The interpreter tarball ships zero `.so` files.** Anything that
  expects `bin/php -m` to list xdebug, redis, intl, etc. on the bare
  tarball is wrong by design — those install via per-ext tarballs.
- **`pcntl` is static on Debian-aligned builds.** No `pcntl.so` is
  produced; it's compiled into `bin/php`. The flake's `extensions`
  attrset reflects this (no `pcntl = mkBuiltinExt …`).
- **A tag is not content-stable across publishes.** Tags encode the
  component version, not the dep closure, so a publish that moves only a
  bundled C lib republishes the same tag with different bytes. Re-running
  a freeze against a newer index than it was captured from therefore
  aborts with `FAIL: diverged frozen entry` — that's the guard working,
  not corruption; the existing entry still resolves, so leave it. See
  DISTRIBUTION.md §Tag-identity-is-not-content-identity.
- **`<name>Versions` in sources.nix is not automatically an extension.**
  `mysqlVersions` is a *tool* map: flake.nix fans it into tool bundles
  under `sections/tool/mysql`, so its tags are `mysql-<ver>-<target>-default`
  and freeze into `frozen/mysql.json`, not `<name>-<ver>+php*` under
  `frozen/php-<minor>.json`. The two map shapes are structurally
  identical, so `lint-frozen-coverage.sh` and `auto-freeze-superseded.sh`
  carry an explicit `TOOL_VERSION_MAPS` list — add to it when a new
  versioned tool map appears.
- **`ev` and `event` cannot load without `sockets`.** Both compile their
  ext/sockets integration by default (`ev` under `#if HAVE_SOCKETS`, which
  `main/php_config.h` defines even for `--enable-sockets=shared`; `event`
  under `--enable-event-sockets`) and reference `socket_ce` — a *data*
  symbol exported by `sockets.so`. PHP dlopens extensions with
  `RTLD_LAZY|RTLD_GLOBAL`, and `RTLD_LAZY` defers only *function*
  relocations, so a data reference binds eagerly: bare `ev.so` fails with
  `undefined symbol: socket_ce`. Hence `confPrefix = "40"` on both (they
  load after the core's `20-sockets.ini`) — the same fix msgpack needed
  against session. `uv` is exempt: upstream declares `socket_ce` weak and
  fills it via `DL_FETCH_SYMBOL` at MINIT. The manifest schema has no
  cross-extension `requires` field, so nothing at the index layer enforces
  the pairing — bougie's install list has to carry it.
- **`opentelemetry` loads at 50, and the prefix is load-bearing.**
  `check_conflicts()` scans the live `module_registry` at MINIT for the
  names in `opentelemetry.conflicts` and stands the extension down if it
  finds one — the supported way to sit beside a vendor APM. A module that
  has not registered yet is invisible to that scan, so opentelemetry has
  to load after everything else: after the 20- core bucket and after the
  40- pair (`ev`, `event`, `msgpack`). Moving it back to 20 would silently
  break the conflicts feature rather than fail loudly. The INI defaults to
  empty, so the check is inert until configured.
- **Check what an extension does at MINIT before giving it a fragment.**
  `excimer` at 20- is free — its MINIT registers constants and classes and
  nothing else, and profiling backends feature-detect on
  `class_exists('ExcimerProfiler')`, so *withholding* the fragment is what
  would look broken. `opentelemetry` genuinely costs something (a
  process-wide `zend_observer_fcall_register()`), and it still auto-loads,
  because a silent no-op in the userland `open-telemetry/*` packages is
  worse to debug than the overhead. The rule is not "cheap MINIT gets a
  fragment" — it is that `confFragment = null` is for things nobody wants
  on by default (`xdebug`, `pcov`: debugging and coverage), not for things
  that merely cost something.
- **`event` is the only PECL ext whose build runs `bin/php`.** Its
  configure regenerates `php8/php_event.stub.php`, which fires PHP's
  `gen_stub.php` rule. The PHP dep isn't finalized at that point (RPATHs
  are written at tree time), so `php/event.nix` passes `PBS_PHP_LDPATH`
  from `php.passthru.transitiveBundledDeps` and `build-event.sh` scopes it
  onto the `make` steps. mkDep's own `PBS_DEPS_LDPATH` is not enough —
  it only covers that derivation's direct deps. Linux only: on Darwin
  `PBS_PHP_LDPATH` is unset (exporting `DYLD_LIBRARY_PATH` across a `make`
  is the hazard mkDep already documents) and `make` runs unwrapped, since
  dyld resolves bin/php's deps through absolute install_names anyway.

## Out of scope here (lives in bougie)

The bougie CLI repo at `~/bougie` carries the consumer side:
`bougie php install`, `bougie ext add/remove`, `bougie sync`,
`bougie services` (mariadb / redis / opensearch / rabbitmq tenants),
`bougie start` (recipe runner), and the index/manifest verification
pipeline. The server and services spec docs (`SERVER.md`, `SERVICES.md`)
now live in `~/bougie` alongside the Rust implementation in
`~/bougie/src/`. The CLI surface itself is documented in `~/bougie`.

## Open questions (active)

- **musl variant.** *Shipped in 0.2.5* (`x86_64-unknown-linux-musl`).
  Dynamic-against-system-musl (not static — keeps `dlopen`/extensions),
  matching python-build-standalone's `20250311` switch. Built with the
  glibc clang-18 re-pointed at nixpkgs `pkgsMusl.musl` as a sysroot
  (`shared/toolchain-musl.nix`); `-D__MUSL__` activates PHP's musl guards
  (TSRM drops initial-exec TLS — required for ZTS extension `dlopen`).
  Remaining: `aarch64-unknown-linux-musl`, and the service/tool bundles on
  musl (currently excluded from the musl index).
- **ABI tagging.** PHP has no manylinux-equivalent ABI policy. The
  `target_triple` field in manifests is currently `<arch>-<vendor>-<os>-<libc>`
  (e.g. `x86_64-unknown-linux-gnu`), but a proper PEP-513-equivalent
  with minimum glibc version per artifact is still a future spec.
- **Cosign trust root rotation.** The publish flow uses cosign keyless
  via GitHub OIDC; the CLI side's pinned-public-key story is still TBD.
- **aarch64-linux.** Not built today. The toolchain layer would need
  a second sysroot but is otherwise structurally identical to x86_64.

## Inspecting RPATHs

```sh
# Linux
readelf -d binary | grep -E 'RPATH|RUNPATH'
ldd binary
LD_DEBUG=libs binary 2>&1 | head -100
patchelf --print-rpath binary
scanelf -r -R /opt/php-bundle

# Darwin
otool -l binary | grep -A2 LC_RPATH
otool -L binary
```

## Acknowledgments

Architecturally indebted to
[`python-build-standalone`](https://github.com/astral-sh/python-build-standalone)
(design substrate — relative-RPATH, flat consumer dependency surface,
JSON metadata, source-patch relocation) and
[`static-php-cli`](https://github.com/crazywhalecc/static-php-cli)
(per-dep configure/make recipes, inverted from static to shared linking).
