{
  description = "build-standalone — portable tarballs for bougie components (PHP, MariaDB, …), built in a Nix sandbox";

  inputs = {
    # FlakeHub mirror of nixpkgs. The 0.1.x series tracks nixos-unstable;
    # any 0.1.* version is a snapshot of the unstable channel. Using
    # FlakeHub instead of `github:NixOS/nixpkgs` lets the flakehub-cache
    # action in CI dedupe nixpkgs downloads against Determinate's binary
    # cache rather than pulling raw tarballs from GitHub on every run.
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.1.*.tar.gz";
    # Standard schemas + the `mkChildren` / `derivationsInventory` helpers.
    # Used to teach `nix flake show` how to render our custom outputs
    # (phpVariants, bundledDeps, toolchain, sysroot).
    flake-schemas.url = "https://flakehub.com/f/DeterminateSystems/flake-schemas/*.tar.gz";
  };

  outputs = { self, nixpkgs, flake-schemas }:
    let
      linuxSystems  = [ "x86_64-linux" ];
      darwinSystems = [ "aarch64-darwin" ];
      systems = linuxSystems ++ darwinSystems;
      forEach = f: builtins.listToAttrs
        (map (system: { name = system; value = f system; }) systems);
      isDarwin = system: builtins.elem system darwinSystems;

      # Underscore-separated key for use in attribute paths. PHP version
      # keys in sources.phpVersions are dotted ("8.4"); the Nix CLI parses
      # dots as attribute path separators, so flake outputs use "8_4".
      minorKey = pkgs: phpKey: pkgs.lib.replaceStrings [ "." ] [ "_" ] phpKey;

      # Read an env var, fall back to the supplied default. `--impure` is
      # required to actually pick up the env; without it, getEnv returns
      # "" and the defaults apply (so plain `nix build .#release-bundle`
      # still produces a working tree pointing at the public hosts).
      envOr = name: default:
        let e = builtins.getEnv name;
        in if e != "" then e else default;
      indexHost      = envOr "INDEX_HOST"      "index.bougie.tools";
      blobHost       = envOr "BLOB_HOST"       "blobs.bougie.tools";
      publishVersion = envOr "PUBLISH_VERSION" "00000000T000000Z";
      gitCommit      = envOr "GIT_COMMIT"      "unknown";
      gitRef         = envOr "GIT_REF"         "unknown";

      # Per-system build context: toolchain, bundled deps, every PHP
      # variant, and the cross-variant index. Materialized once per
      # system; consumed by `packages`, `phpVariants`, `bundledDeps`,
      # `toolchain`, `sysroot`, and `devShells` below.
      # contextForLeg builds a context for one (system, libc) build leg.
      # `system` is the real Nix system (selects the runner + nixpkgs
      # stdenv); `libc` distinguishes legs that share a system — today
      # x86_64-linux carries both a "gnu" leg (CentOS-7 glibc-2.17 sysroot)
      # and a "musl" leg (nixpkgs pkgsMusl, dynamically linked against
      # system musl, like python-build-standalone's post-20250311 builds).
      # `contextFor system` keeps the original system->ctx shape (so
      # `forEach contextFor` is unchanged); the musl leg is built explicitly.
      contextForLeg = { system, libc }:
        let
          # All legs build with glibc-hosted nixpkgs (host tools are cached
          # and run on the build host). musl-ness comes from the toolchain
          # targeting a musl sysroot, NOT from a musl stdenv — building the
          # whole musl toolchain/tooling from source would be hours of
          # uncached compilation.
          pkgs = import nixpkgs { inherit system; };
          sources = import ./shared/sources.nix;
          nixpkgsRev = nixpkgs.rev or "dirty";
          darwin = isDarwin system;
          musl = libc == "musl";

          # Toolchain wiring. The glibc Linux leg uses a clang wrapper
          # against an old CentOS 7 / glibc 2.17 sysroot (the
          # python-build-standalone trick). Darwin uses a thin wrapper
          # around nixpkgs's clang + MACOSX_DEPLOYMENT_TARGET=11.0. The musl
          # leg uses the same glibc-hosted clang but re-pointed at nixpkgs's
          # `pkgsMusl.musl` as a sysroot (toolchain-musl.nix) — dynamically
          # linked, like python-build-standalone's post-20250311 builds.
          sysroot = if (darwin || musl) then null else pkgs.callPackage ./shared/sysroot.nix {};
          toolchain =
            if darwin
            then pkgs.callPackage ./shared/toolchain-darwin.nix {
              clang = pkgs.clang;
              llvmPackages = pkgs.llvmPackages;
            }
            else if musl
            then pkgs.callPackage ./shared/toolchain-musl.nix {
              # glibc-hosted clang-18 (cached, same as the gnu leg) targeting
              # musl; musl libc/headers/crt come from pkgsMusl.musl, and the
              # C++ runtime (libstdc++) from pkgsMusl's gcc — both cached.
              muslOut = pkgs.pkgsMusl.musl;
              muslDev = pkgs.pkgsMusl.musl.dev;
              cxxGcc = pkgs.pkgsMusl.stdenv.cc.cc;
              cxxGccLib = pkgs.pkgsMusl.stdenv.cc.cc.lib;
            }
            else pkgs.callPackage ./shared/clang-toolchain.nix { inherit sysroot; };

          # mkDep is the derivation factory used by every per-dep wrapper.
          # Branches internally on darwin/musl to pick the toolchain pkg
          # list, sysroot export, and post-build install_name hook.
          mkDep = pkgs.callPackage ./shared/mkDep.nix { inherit sources toolchain; pbsMusl = musl; };

          # Every bundled C-lib derivation, keyed by short name. Built
          # once and shared across all PHP variants. Wrappers live in
          # shared/ and dispatch to platform-specific build-*.sh
          # scripts via mkDep's pathExists fallback (mkDep-darwin tries
          # build-<name>-darwin.sh first, falls through to build-<name>.sh).
          # ImageMagick delegates (libtiff, lcms2, openjpeg, libde265,
          # libheif) sit alongside the existing image libs and are only
          # actually consumed by the imagick PECL extension — but they
          # ship in the interpreter tarball alongside everything else.
          # libiconv and gettext are Darwin-only (apple-sdk strips legacy
          # headers; Apple's libc has no libintl).
          deps = rec {
            zlib          = pkgs.callPackage ./shared/zlib.nix          { inherit mkDep; };
            openssl       = pkgs.callPackage ./shared/openssl.nix       { inherit mkDep zlib; };
            libxml2       = pkgs.callPackage ./shared/libxml2.nix       { inherit mkDep zlib; };
            libxslt       = pkgs.callPackage ./shared/libxslt.nix       { inherit mkDep libxml2 zlib; };
            sqlite        = pkgs.callPackage ./shared/sqlite.nix        { inherit mkDep; };
            oniguruma     = pkgs.callPackage ./shared/oniguruma.nix     { inherit mkDep; };
            libsodium     = pkgs.callPackage ./shared/libsodium.nix     { inherit mkDep; };
            bzip2         = pkgs.callPackage ./shared/bzip2.nix         { inherit mkDep; };
            libpng        = pkgs.callPackage ./shared/libpng.nix        { inherit mkDep zlib; };
            libjpeg-turbo = pkgs.callPackage ./shared/libjpeg-turbo.nix { inherit mkDep; };
            libwebp       = pkgs.callPackage ./shared/libwebp.nix       { inherit mkDep; };
            freetype      = pkgs.callPackage ./shared/freetype.nix      { inherit mkDep zlib bzip2; };
            nghttp2       = pkgs.callPackage ./shared/nghttp2.nix       { inherit mkDep; };
            libzip        = pkgs.callPackage ./shared/libzip.nix        { inherit mkDep zlib bzip2 openssl; };
            icu           = pkgs.callPackage ./shared/icu.nix           { inherit mkDep; };
            libcurl       = pkgs.callPackage ./shared/libcurl.nix       { inherit mkDep openssl zlib nghttp2; };
            ncurses       = pkgs.callPackage ./shared/ncurses.nix       { inherit mkDep; };
            libedit       = pkgs.callPackage ./shared/libedit.nix       { inherit mkDep ncurses; };
            libpq         = pkgs.callPackage ./shared/libpq.nix         { inherit mkDep openssl zlib; };
            libtiff       = pkgs.callPackage ./shared/libtiff.nix       { inherit mkDep zlib libjpeg-turbo; };
            lcms2         = pkgs.callPackage ./shared/lcms2.nix         { inherit mkDep; };
            openjpeg      = pkgs.callPackage ./shared/openjpeg.nix      { inherit mkDep zlib libpng libtiff lcms2; };
            libde265      = pkgs.callPackage ./shared/libde265.nix      { inherit mkDep; };
            libheif       = pkgs.callPackage ./shared/libheif.nix       { inherit mkDep libde265 libjpeg-turbo libpng; };
            # AVIF for ext/gd: libavif over libaom (encode + decode).
            libaom        = pkgs.callPackage ./shared/libaom.nix        { inherit mkDep; };
            libavif       = pkgs.callPackage ./shared/libavif.nix       { inherit mkDep libaom; };
            # OpenLDAP client libraries, behind ext/ldap.
            openldap      = pkgs.callPackage ./shared/openldap.nix      { inherit mkDep openssl; };
            # Backs the `yaml` PECL extension.
            libyaml       = pkgs.callPackage ./shared/libyaml.nix       { inherit mkDep; };
            # util-linux's libuuid, behind the `uuid` PECL extension.
            libuuid       = pkgs.callPackage ./shared/libuuid.nix       { inherit mkDep; };
            imagemagick   = pkgs.callPackage ./shared/imagemagick.nix   {
              inherit mkDep zlib bzip2 libpng libjpeg-turbo libwebp freetype libxml2
                      libtiff lcms2 openjpeg libheif libde265;
            };
            libgmp        = pkgs.callPackage ./shared/libgmp.nix        { inherit mkDep; };
            # ReactPHP event-loop backends. libevent backs the `event`
            # extension (ExtEventLoop), libuv backs `uv` (ExtUvLoop). The
            # third backend, `ev` (ExtEvLoop), vendors libev inside its own
            # PECL source and so needs no entry here.
            libevent      = pkgs.callPackage ./shared/libevent.nix      { inherit mkDep openssl; };
            libuv         = pkgs.callPackage ./shared/libuv.nix         { inherit mkDep; };
            # Backs the `memcached` PECL extension.
            libmemcached  = pkgs.callPackage ./shared/libmemcached.nix  { inherit mkDep; };
            # rabbitmq-c, behind the `amqp` extension (RabbitMQ client).
            librabbitmq   = pkgs.callPackage ./shared/librabbitmq.nix   { inherit mkDep openssl; };
            # Compression backends for the redis extension
            # (Redis::COMPRESSION_ZSTD / COMPRESSION_LZ4).
            zstd          = pkgs.callPackage ./shared/zstd.nix          { inherit mkDep; };
            lz4           = pkgs.callPackage ./shared/lz4.nix           { inherit mkDep; };
            # libssh2 backs the `ssh2` PECL extension.
            libssh2       = pkgs.callPackage ./shared/libssh2.nix       { inherit mkDep openssl zlib; };
            # NSPR + NSS underpin mkcert's certutil shipment; not linked
            # by anything in the PHP build itself. Kept in the common
            # `rec` block so both Linux and Darwin can pick them up
            # (mkcert's bundle ships on both).
            nspr          = pkgs.callPackage ./shared/nspr.nix          { inherit mkDep; };
            nss           = pkgs.callPackage ./shared/nss.nix           { inherit mkDep nspr sqlite zlib; };
          } // pkgs.lib.optionalAttrs (!darwin) {
            # libxcrypt (provides libcrypt.so.1). Linux-only: macOS's libc
            # has its own crypt() implementation and consumers there use
            # the system libcrypt.dylib. Built only when a downstream
            # component (mariadb today) actually links it.
            libxcrypt = pkgs.callPackage ./shared/libxcrypt.nix { inherit mkDep; };
          } // pkgs.lib.optionalAttrs darwin (
            # GNU libintl (gettext) for ext/gettext: Apple's libc has no
            # gettext family, unlike glibc and musl.
            let libiconv = pkgs.callPackage ./shared/libiconv.nix { inherit mkDep; }; in {
              inherit libiconv;
              gettext = pkgs.callPackage ./shared/gettext.nix { inherit mkDep libiconv; };
            }
          ) // (
            # vips stack. Wrapped in its own `let` because these attrs
            # need forward references between each other (glib uses
            # libffi / pcre2; libvips uses glib + expat) and the `rec`
            # block above is already closed.
            #
            # On Darwin, glib needs two extra inputs that don't apply on
            # Linux: bundled libiconv (apple-sdk strips its headers) and
            # darwin.libresolv (nixpkgs's apple-sdk_14 omits the legacy
            # BIND headers <arpa/nameser.h>, which glib's gio needs for
            # its DNS resolver). See build-glib.sh for the wiring.
            let
              libffi  = pkgs.callPackage ./shared/libffi.nix  { inherit mkDep; };
              pcre2   = pkgs.callPackage ./shared/pcre2.nix   { inherit mkDep; };
              expat   = pkgs.callPackage ./shared/expat.nix   { inherit mkDep; };
              glib    = pkgs.callPackage ./shared/glib.nix    ({
                inherit mkDep sources libffi pcre2;
                zlib = deps.zlib;
              } // pkgs.lib.optionalAttrs darwin {
                libiconv = pkgs.callPackage ./shared/libiconv.nix { inherit mkDep; };
                libresolv = pkgs.darwin.libresolv;
              });
              libvips = pkgs.callPackage ./shared/libvips.nix {
                inherit mkDep glib expat;
                inherit (deps) libpng libjpeg-turbo libwebp libtiff libheif lcms2
                                libxml2 zlib;
              };
            in {
              inherit libffi pcre2 expat glib libvips;
            }
          );

          # Parallel list form for derivations that take a positional
          # bundled-dep list (tree.nix, tarball-extension.nix). attrValues
          # is alphabetical, and the per-store-path tarballs below use the
          # same fold, so the lists stay parallel by construction.
          sharedDeps = builtins.attrValues deps;

          # Per-store-path tarballs for every bundled C-lib dep. Keyed by
          # the same short name as `deps`; each value is a derivation
          # producing <storeName>.tar.zst + <storeName>.sha256.
          #
          # Hoisted to top-level so both mkPhpVariant (for PHP + per-ext
          # closure manifests) and the tool tarballs (mariadb, redis,
          # mkcert, erlang) reference the SAME derivations. Each Nix
          # derivation is content-addressed by its inputs, so a tool's
          # closure entry for openssl resolves to the same .sha256 the
          # PHP extension closure walker emits — they dedupe at the blob
          # layer when index.nix runs.
          storePathTarballs = builtins.mapAttrs
            (_: dep: pkgs.callPackage ./shared/tarball-store-path.nix { inherit dep; pbsMusl = musl; })
            deps;

          # Build one complete PHP variant from a phpVersions key.
          # Bundled C deps are shared; only the PHP and per-extension
          # derivations differ between variants.
          # Per-extension series resolver for the common case: an
          # <ext>Versions map with exactly one entry.
          pickOnly = attrs:
            let names = builtins.attrNames attrs; in
            assert builtins.length names == 1; attrs.${builtins.head names};

          # Series for extension `ext` on PHP minor `phpKey`: the
          # sources.extensionMatrix row when the extension has one (its
          # per-minor key, else `default`), otherwise the map's only entry.
          pickFor = phpKey: ext:
            let
              attrs = sources."${ext}Versions";
              row   = sources.extensionMatrix.${ext} or null;
            in
              if row == null then pickOnly attrs
              else attrs.${row.${phpKey} or row.default};

          # `flavor` is "nts" (default) or "zts". Threaded through every
          # downstream derivation so each PHP variant + its per-ext tarballs
          # carry a self-consistent flavor token (manifest tag, section row,
          # extension dir). Debug variants are still future work
          # (DISTRIBUTION.md §Object-kinds).
          mkPhpVariant = phpKey: flavor:
            let
              phpSpec      = sources.phpVersions.${phpKey};
              xdebugSpec   = pickFor phpKey "xdebug";
              imagickSpec  = pickFor phpKey "imagick";
              redisSpec    = pickFor phpKey "redis";
              memcachedSpec = pickFor phpKey "memcached";
              vipsSpec     = pickFor phpKey "vips";
              igbinarySpec = pickFor phpKey "igbinary";
              msgpackSpec  = pickFor phpKey "msgpack";
              apcuSpec     = pickFor phpKey "apcu";
              pcovSpec     = pickFor phpKey "pcov";
              spxSpec      = pickFor phpKey "spx";
              protobufSpec = pickFor phpKey "protobuf";
              evSpec       = pickFor phpKey "ev";
              eventSpec    = pickFor phpKey "event";
              uvSpec       = pickFor phpKey "uv";
              amqpSpec     = pickFor phpKey "amqp";
              excimerSpec  = pickFor phpKey "excimer";
              opentelemetrySpec = pickFor phpKey "opentelemetry";
              zstdSpec     = pickFor phpKey "zstd";
              lz4Spec      = pickFor phpKey "lz4";
              lzfSpec      = pickFor phpKey "lzf";
              snappySpec   = pickFor phpKey "snappy";
              parallelSpec = pickFor phpKey "parallel";
              ssh2Spec     = pickFor phpKey "ssh2";
              mongodbSpec  = pickFor phpKey "mongodb";
              yamlSpec     = pickFor phpKey "yaml";
              xhprofSpec   = pickFor phpKey "xhprof";
              dsSpec       = pickFor phpKey "ds";
              uuidSpec     = pickFor phpKey "uuid";
              mailparseSpec = pickFor phpKey "mailparse";
              brotliSpec   = pickFor phpKey "brotli";

              # PECL extensions with no release that builds against this
              # PHP minor, plus the thread-safe-only ones on a non-zts
              # flavor; dropped from both `tree` and `extensions`.
              peclUnavailable = (sources.extensionUnavailable.${phpKey} or [ ])
                ++ (if flavor == "zts" then [ ] else sources.ztsOnlyExtensions);

              php = pkgs.callPackage ./php/php.nix ({
                inherit mkDep phpSpec flavor;
                pbsMusl = musl;
                inherit (deps)
                  zlib openssl libxml2 libxslt sqlite oniguruma libsodium bzip2
                  libpng libjpeg-turbo libwebp freetype libaom libavif
                  nghttp2 libzip icu libcurl ncurses libedit libpq libgmp libffi
                  openldap;
              } // pkgs.lib.optionalAttrs darwin { inherit (deps) libiconv gettext; });

              xdebug = pkgs.callPackage ./php/xdebug.nix {
                inherit mkDep php xdebugSpec;
              };
              imagick = pkgs.callPackage ./php/imagick.nix {
                inherit mkDep php imagickSpec;
                inherit (deps) imagemagick;
              };
              redis = pkgs.callPackage ./php/redis.nix {
                inherit mkDep php redisSpec;
                inherit (deps) zstd lz4;
              };
              memcached = pkgs.callPackage ./php/memcached.nix {
                inherit mkDep php memcachedSpec;
                inherit (deps) libmemcached zlib;
              };
              vips = pkgs.callPackage ./php/vips.nix {
                inherit mkDep php vipsSpec;
                inherit (deps) libvips glib;
              };
              igbinary = pkgs.callPackage ./php/igbinary.nix {
                inherit mkDep php igbinarySpec;
              };
              msgpack = pkgs.callPackage ./php/msgpack.nix {
                inherit mkDep php msgpackSpec;
              };
              apcu = pkgs.callPackage ./php/apcu.nix {
                inherit mkDep php apcuSpec;
              };
              pcov = pkgs.callPackage ./php/pcov.nix {
                inherit mkDep php pcovSpec;
              };
              spx = pkgs.callPackage ./php/spx.nix {
                inherit mkDep php spxSpec;
                inherit (deps) zlib;
              };
              protobuf = pkgs.callPackage ./php/protobuf.nix {
                inherit mkDep php protobufSpec;
              };
              # ReactPHP event-loop backends: ev (ExtEvLoop), event
              # (ExtEventLoop), uv (ExtUvLoop). ev vendors libev in its own
              # PECL source, so it takes no bundled C-lib input.
              ev = pkgs.callPackage ./php/ev.nix {
                inherit mkDep php evSpec;
              };
              event = pkgs.callPackage ./php/event.nix {
                inherit mkDep php eventSpec;
                inherit (deps) libevent openssl;
              };
              uv = pkgs.callPackage ./php/uv.nix {
                inherit mkDep php uvSpec;
                inherit (deps) libuv;
              };
              amqp = pkgs.callPackage ./php/amqp.nix {
                inherit mkDep php amqpSpec;
                inherit (deps) librabbitmq;
              };
              # Observability: excimer (sampling profiler) and opentelemetry
              # (zend_observer bridge). Neither takes a bundled C-lib input.
              excimer = pkgs.callPackage ./php/excimer.nix {
                inherit mkDep php excimerSpec;
              };
              # Userland threads; zts flavor only (sources.ztsOnlyExtensions).
              parallel = pkgs.callPackage ./php/parallel.nix {
                inherit mkDep php parallelSpec;
              };
              opentelemetry = pkgs.callPackage ./php/opentelemetry.nix {
                inherit mkDep php opentelemetrySpec;
              };
              # Compression: each vendors its library, so no bundled C-lib.
              zstd = pkgs.callPackage ./php/zstd.nix {
                inherit mkDep php zstdSpec;
              };
              lz4 = pkgs.callPackage ./php/lz4.nix {
                inherit mkDep php lz4Spec;
              };
              lzf = pkgs.callPackage ./php/lzf.nix {
                inherit mkDep php lzfSpec;
              };
              snappy = pkgs.callPackage ./php/snappy.nix {
                inherit mkDep php snappySpec;
              };
              ssh2 = pkgs.callPackage ./php/ssh2.nix {
                inherit mkDep php ssh2Spec;
                inherit (deps) libssh2;
              };
              mongodb = pkgs.callPackage ./php/mongodb.nix {
                inherit mkDep php mongodbSpec;
                inherit (deps) openssl zlib zstd;
              };
              yaml = pkgs.callPackage ./php/yaml.nix {
                inherit mkDep php yamlSpec;
                inherit (deps) libyaml;
              };
              uuid = pkgs.callPackage ./php/uuid.nix {
                inherit mkDep php uuidSpec;
                inherit (deps) libuuid;
              };
              # No bundled C-lib: brotli vendors libbrotli; xhprof, ds and
              # mailparse need nothing beyond PHP.
              xhprof = pkgs.callPackage ./php/xhprof.nix {
                inherit mkDep php xhprofSpec;
              };
              ds = pkgs.callPackage ./php/ds.nix {
                inherit mkDep php dsSpec;
              };
              mailparse = pkgs.callPackage ./php/mailparse.nix {
                inherit mkDep php mailparseSpec;
              };
              brotli = pkgs.callPackage ./php/brotli.nix {
                inherit mkDep php brotliSpec;
              };
              tree = pkgs.callPackage ./shared/tree.nix {
                bundledDeps = sharedDeps;
                # tree still carries every .so — PECL extensions and PHP's
                # own shared exts. tarball-extension.nix walks tree to find
                # each .so (already finalized with $ORIGIN RPATHs), and
                # closure.nix walks tree to record per-.so transitive store
                # paths. The pruning to the Debian-faithful interpreter
                # shape happens in tarball.nix at staging time (coreExtensions
                # = [] drops every .so before the tarball is emitted).
                # A PECL extension listed in sources.extensionUnavailable for
                # this minor is never forced, so it never tries (and fails)
                # to build against an interpreter it does not support.
                # The list order feeds the tree derivation, so keep it stable.
                interpreterDeps = [ php ] ++ map (e: e.drv) (builtins.filter
                  (e: !(builtins.elem e.name peclUnavailable)) [
                    { name = "xdebug";        drv = xdebug; }
                    { name = "imagick";       drv = imagick; }
                    { name = "vips";          drv = vips; }
                    { name = "redis";         drv = redis; }
                    { name = "igbinary";      drv = igbinary; }
                    { name = "msgpack";       drv = msgpack; }
                    { name = "apcu";          drv = apcu; }
                    { name = "pcov";          drv = pcov; }
                    { name = "spx";           drv = spx; }
                    { name = "ev";            drv = ev; }
                    { name = "event";         drv = event; }
                    { name = "uv";            drv = uv; }
                    { name = "excimer";       drv = excimer; }
                    { name = "opentelemetry"; drv = opentelemetry; }
                    { name = "protobuf";      drv = protobuf; }
                    { name = "memcached";     drv = memcached; }
                    { name = "zstd";          drv = zstd; }
                    { name = "lz4";           drv = lz4; }
                    { name = "lzf";           drv = lzf; }
                    { name = "snappy";        drv = snappy; }
                    { name = "amqp";          drv = amqp; }
                    { name = "parallel";      drv = parallel; }
                    { name = "ssh2";          drv = ssh2; }
                    { name = "mongodb";       drv = mongodb; }
                    { name = "yaml";          drv = yaml; }
                    { name = "xhprof";        drv = xhprof; }
                    { name = "ds";            drv = ds; }
                    { name = "uuid";          drv = uuid; }
                    { name = "mailparse";     drv = mailparse; }
                    { name = "brotli";        drv = brotli; }
                  ]);
                inherit toolchain;
                pbsMusl = musl;
                phpVersion = phpSpec.version;
              };
              # Debian-aligned interpreter tarball: ships zero .so files.
              # The Debian-faithful static
              # set (openssl, sodium, session, filter, pcntl, zlib, libxml,
              # plus PHP's unconditional core) is linked directly into
              # bin/php by configure flag flips in build-php.sh — none of
              # those produce a .so. Everything else built shared by PHP
              # is pruned from lib/extensions/ at tarball time and ships
              # exclusively via per-ext tarballs.
              coreExtensions = [ ];
              # Phase B core C-libs: only zlib + openssl + libxml2 + libsodium
              # remain in the interpreter tarball's store/ tree because
              # bin/php's static linkage of openssl/sodium/libxml-wrapper/zlib
              # is the entire interpreter-tarball DT_NEEDED surface. libedit
              # / ncurses moved out alongside readline.so (now a per-ext);
              # every other bundled dep travels with whichever per-ext or
              # per-store-path tarball references it. libiconv stays on
              # Darwin because Apple's libc lacks a usable iconv and the
              # bundled GNU libiconv is still required during PHP init.
              coreDepNames = [
                "zlib" "openssl" "libxml2" "libsodium"
              ] ++ pkgs.lib.optional darwin "libiconv";
              tarball = pkgs.callPackage ./php/tarball.nix {
                inherit tree sources nixpkgsRev phpSpec xdebugSpec
                        coreExtensions coreDepNames deps flavor;
                pbsMusl = musl;
                phpVersion = phpSpec.version;
              };

              # Phase 3: closure map. Walks the finalized tree and records
              # each ELF's transitive store-path closure. Read-only against
              # tree, so it doesn't invalidate any already-built derivation.
              closures = pkgs.callPackage ./shared/closure.nix {
                inherit tree;
                storeManifestFile = tree.passthru.storeManifestFile;
              };

              # Shared args for every per-extension tarball. Keeps the per-
              # extension definitions below to just (extDrv, extName,
              # extVersion, confFragment).
              #
              # extVersion is phpSpec.version for bundled extensions —
              # PHP's bundled exts version-track PHP itself (e.g.
              # ext/pgsql/php_pgsql.h ties PHP_PGSQL_VERSION to
              # PHP_VERSION). PECL exts (xdebug, imagick) have their own
              # version field.
              extArgs = {
                inherit tree closures flavor;
                pbsMusl = musl;
                phpMinor = phpKey;
                bundledDeps = sharedDeps;
                storePathTarballs = builtins.attrValues storePathTarballs;
                phpVersion = phpSpec.version;
              };
              mkExt = args: pkgs.callPackage ./php/tarball-extension.nix (extArgs // args);

              # Helper for trivial built-in extensions: the .so is
              # produced by PHP's own configure (--enable-X=shared /
              # --with-X=shared) and lives in the interpreter tree
              # already; this just packages it as a separately addressable
              # artifact. extDrv = php so closure resolution walks against
              # PHP's $out. confFragment auto-loads — safe for regular
              # `extension=` modules.
              mkBuiltinExt = extName: mkExt {
                extDrv = php;
                inherit extName;
                extVersion = phpSpec.version;
                confFragment = "extension=${extName}";
              };

              # Per-extension tarballs. After the Debian-aligned split,
              # everything outside the core set ships only via these per-ext
              # tarballs (the interpreter tarball drops the corresponding
              # .so + conf.d fragment in tarball.nix).
              #
              #   xdebug: confFragment=null because xdebug is a
              #     zend_extension and must NOT be auto-loaded; users opt
              #     in explicitly at runtime.
              #   imagick / vips: PECL exts built via phpize, with heavy
              #     C-lib closures (imagemagick + delegates; libvips + glib).
              #   redis: PECL ext with the zstd + lz4 compressors.
              #   built-ins (everything else): produced by PHP's own
              #     configure --enable-X=shared / --with-X=shared and live
              #     in tree; each is packaged separately with its closure
              #     recorded. Auto-loaded via a 20-X.ini conf.d fragment.
              #     The 20-/30-/40- conf.d ordering between e.g.
              #     pdo_mysql.ini and pdo.ini is benign — PHP reorders
              #     MINIT to honor ZEND_MOD_REQUIRED("pdo") regardless
              #     of conf.d order.
              extensions = removeAttrs ({
                xdebug      = mkExt { extDrv = xdebug;   extName = "xdebug";   extVersion = xdebugSpec.version;   confFragment = null; zendExtension = true; };
                imagick     = mkExt { extDrv = imagick;  extName = "imagick";  extVersion = imagickSpec.version;  confFragment = "extension=imagick"; };
                redis       = mkExt { extDrv = redis;    extName = "redis";    extVersion = redisSpec.version;    confFragment = "extension=redis"; };
                # memcached: PECL ext over bundled libmemcached. Its session
                # handler references ext/session, which is static in bin/php,
                # so the default 20- prefix is fine (unlike msgpack below).
                memcached   = mkExt { extDrv = memcached; extName = "memcached"; extVersion = memcachedSpec.version; confFragment = "extension=memcached"; };
                vips        = mkExt { extDrv = vips;     extName = "vips";     extVersion = vipsSpec.version;     confFragment = "extension=vips"; };
                igbinary    = mkExt { extDrv = igbinary; extName = "igbinary"; extVersion = igbinarySpec.version; confFragment = "extension=igbinary"; };
                # confPrefix=40: msgpack 3.0.0's session-serializer integration
                # references ps_globals (compiled in unconditionally because PHP's
                # main/php_config.h sets HAVE_PHP_SESSION=1). dlopen would fail with
                # "undefined symbol: ps_globals" if msgpack.so loaded before
                # session.so. The core ships session at 20-session.ini, so msgpack's
                # auto-loader has to land at a later prefix.
                msgpack     = mkExt { extDrv = msgpack;  extName = "msgpack";  extVersion = msgpackSpec.version;  confFragment = "extension=msgpack"; confPrefix = "40"; };
                apcu        = mkExt { extDrv = apcu;     extName = "apcu";     extVersion = apcuSpec.version;     confFragment = "extension=apcu"; };
                # pcov ships without an auto-loader conf.d fragment (confFragment=null,
                # mirroring xdebug): coverage is a per-run opt-in, not always-on
                # instrumentation, so the user enables it via -dextension=pcov in CI.
                # pcov exports a regular module surface — it's NOT a
                # zend_extension despite hooking opcodes for coverage. PHP
                # rejects `zend_extension=pcov.so` with "doesn't appear to
                # be a valid Zend extension", so don't tag it like xdebug.
                pcov        = mkExt { extDrv = pcov;     extName = "pcov";     extVersion = pcovSpec.version;     confFragment = null; };
                # spx ships a default conf.d that loads the extension and turns its
                # HTTP flame-graph web UI on for loopback only. SPX's UI is gated
                # behind three directives that are all off/empty under SPX's own
                # defaults (http_enabled / http_key / http_ip_whitelist) — with them
                # unset SPX silently passes every request through and there's no UI.
                # The fixed dev key `spx` is safe enough behind the 127.0.0.1
                # whitelist; open http://127.0.0.1:<port>/?SPX_KEY=spx&SPX_UI_URI=/.
                # spx is a regular `extension=` module (STANDARD_MODULE_HEADER), NOT a
                # zend_extension — so it must NOT set zendExtension (PHP would reject
                # `zend_extension=spx.so`). No spx.http_ui_assets_dir line: the web-UI
                # assets (shipped via extraPayload below at share/php-spx/assets/web-ui)
                # are auto-located relative to spx.so at runtime by
                # spx-relocate-assets.patch, so no absolute path is baked here.
                spx         = mkExt {
                  extDrv = spx; extName = "spx"; extVersion = spxSpec.version;
                  confFragment = ''
                    extension=spx
                    spx.http_enabled=1
                    spx.http_key=spx
                    spx.http_ip_whitelist=127.0.0.1
                  '';
                  extraPayload = { from = "${spx}/pbs-assets/web-ui"; to = "share/php-spx/assets/web-ui"; };
                };
                # ReactPHP event-loop backends. React\EventLoop\Factory picks
                # the first available of ExtUvLoop (uv) → ExtEvLoop (ev) →
                # ExtEventLoop (event) → StreamSelectLoop, so installing any
                # one of them is what lifts a ReactPHP app off
                # stream_select()'s FD_SETSIZE ceiling onto epoll/kqueue.
                #
                # confPrefix=40 on ev and event: both compile ext/sockets
                # integration (ev under `#if HAVE_SOCKETS`, event under
                # --enable-event-sockets, each on by default) and reference
                # `socket_ce` — a data symbol exported by sockets.so. PHP
                # dlopens with RTLD_LAZY|RTLD_GLOBAL and RTLD_LAZY defers only
                # *function* relocations, so a data symbol binds eagerly and
                # the .so fails to load unless sockets.so came first. The core
                # ships sockets at 20-sockets.ini, so these have to land at a
                # later prefix — the same reason msgpack sits at 40. It also
                # means ev and event are only usable alongside the sockets
                # per-ext tarball; the manifest has no cross-extension
                # requires field to express that, so bougie's install list has
                # to pair them.
                ev          = mkExt { extDrv = ev;      extName = "ev";      extVersion = evSpec.version;      confFragment = "extension=ev";    confPrefix = "40"; };
                event       = mkExt { extDrv = event;   extName = "event";   extVersion = eventSpec.version;   confFragment = "extension=event"; confPrefix = "40"; };
                # uv needs no such ordering: upstream declares socket_ce weak
                # and resolves it with DL_FETCH_SYMBOL at MINIT, so uv.so
                # dlopens standalone. Default 20- prefix applies.
                uv          = mkExt { extDrv = uv;      extName = "uv";      extVersion = uvSpec.version;      confFragment = "extension=uv"; };
                # RabbitMQ client. MINIT registers the AMQP* classes and INI
                # entries and opens no connection, so it auto-loads at the
                # default 20- prefix.
                amqp        = mkExt { extDrv = amqp;    extName = "amqp";    extVersion = amqpSpec.version;    confFragment = "extension=amqp"; };
                # Observability pair. Both are regular `extension=` modules
                # (STANDARD_MODULE_HEADER + ZEND_GET_MODULE), NOT
                # zend_extensions — so neither sets zendExtension, same as spx
                # and pcov. Neither has a bundled C-lib, so both manifests
                # carry an empty closure.
                #
                # They differ on auto-load, and the reason is what each does at
                # MINIT:
                #
                #   excimer registers constants and the Excimer* classes and
                #     nothing else — it is completely inert until userland
                #     constructs an ExcimerProfiler. Auto-loading costs nothing
                #     and is required for the feature detection that Sentry's
                #     profiler and friends do (`class_exists('ExcimerProfiler')`),
                #     which silently disables profiling if the classes are
                #     missing. So it gets the normal 20- fragment.
                excimer     = mkExt { extDrv = excimer; extName = "excimer"; extVersion = excimerSpec.version; confFragment = "extension=excimer"; };
                # parallel is inert until userland constructs a
                # parallel\Runtime, so it auto-loads like excimer. Present on
                # the zts flavor only — peclUnavailable removes it elsewhere.
                parallel    = mkExt { extDrv = parallel; extName = "parallel"; extVersion = parallelSpec.version; confFragment = "extension=parallel"; };
                #
                #   opentelemetry also auto-loads, but at prefix 50 rather than
                #     the default 20. It does call zend_observer_fcall_register()
                #     at MINIT unconditionally (otel_observer.c), so loading it
                #     switches PHP's observer path on process-wide — but that
                #     cost is not the failure mode worth optimizing against.
                #     Nobody has this extension by accident: it arrives because
                #     someone asked for it, and the userland open-telemetry/*
                #     packages degrade to a silent no-op when it isn't loaded,
                #     which is a much worse thing to debug than the overhead.
                #
                #     The 50- prefix is load-bearing, not cosmetic.
                #     check_conflicts() scans the live `module_registry` at MINIT
                #     for the names in `opentelemetry.conflicts` and stands the
                #     extension down when it finds one — the supported way to sit
                #     beside a vendor APM (a Tideways or New Relic .so added
                #     through `bougie ext add`, say). A module that has not
                #     registered yet is invisible to that scan, so opentelemetry
                #     has to come last: after the 20- core bucket and after the
                #     40- pair above. The INI defaults to empty, so the check is
                #     inert until someone configures it.
                opentelemetry = mkExt { extDrv = opentelemetry; extName = "opentelemetry"; extVersion = opentelemetrySpec.version; confFragment = "extension=opentelemetry"; confPrefix = "50"; };
                # ssh2 registers its functions and the ssh2.* stream wrappers
                # at MINIT and opens nothing until ssh2_connect(); inert, so it
                # auto-loads at the default 20- prefix like excimer. Closure:
                # libssh2 (+ openssl, zlib through libssh2's own RPATH).
                ssh2        = mkExt { extDrv = ssh2;    extName = "ssh2";    extVersion = ssh2Spec.version;    confFragment = "extension=ssh2"; };
                # mongodb registers the MongoDB\Driver and MongoDB\BSON classes at
                # MINIT and opens no connection until a Manager is used; inert,
                # so it auto-loads at the default 20- prefix. Closure: openssl,
                # zlib, libzstd (libmongoc etc. are compiled in).
                mongodb     = mkExt { extDrv = mongodb; extName = "mongodb"; extVersion = mongodbSpec.version; confFragment = "extension=mongodb"; };
                # yaml, uuid, ds, mailparse and brotli only register functions,
                # classes, INI entries or stream wrappers at MINIT; inert until
                # called, so all auto-load at the default 20- prefix. Closures:
                # libyaml (yaml), libuuid (uuid), none for the rest (brotli
                # vendors libbrotli).
                yaml        = mkExt { extDrv = yaml;      extName = "yaml";      extVersion = yamlSpec.version;      confFragment = "extension=yaml"; };
                uuid        = mkExt { extDrv = uuid;      extName = "uuid";      extVersion = uuidSpec.version;      confFragment = "extension=uuid"; };
                ds          = mkExt { extDrv = ds;        extName = "ds";        extVersion = dsSpec.version;        confFragment = "extension=ds"; };
                mailparse   = mkExt { extDrv = mailparse; extName = "mailparse"; extVersion = mailparseSpec.version; confFragment = "extension=mailparse"; };
                brotli      = mkExt { extDrv = brotli;    extName = "brotli";    extVersion = brotliSpec.version;    confFragment = "extension=brotli"; };
                # xhprof ships without an auto-loader (confFragment=null, like
                # pcov): its MINIT registers a zend_observer and replaces
                # zend_execute_internal and zend_compile_file, which taxes
                # every call whether or not profiling is enabled. Opt in per run with
                # -dextension=xhprof. A regular `extension=` module, not a
                # zend_extension.
                xhprof      = mkExt { extDrv = xhprof;    extName = "xhprof";    extVersion = xhprofSpec.version;    confFragment = null; };
                mbstring    = mkBuiltinExt "mbstring";
                intl        = mkBuiltinExt "intl";
                curl        = mkBuiltinExt "curl";
                gd          = mkBuiltinExt "gd";
                bz2         = mkBuiltinExt "bz2";
                zip         = mkBuiltinExt "zip";
                mysqli      = mkBuiltinExt "mysqli";
                pdo_mysql   = mkBuiltinExt "pdo_mysql";
                sqlite3     = mkBuiltinExt "sqlite3";
                pdo_sqlite  = mkBuiltinExt "pdo_sqlite";
                pgsql       = mkBuiltinExt "pgsql";
                pdo_pgsql   = mkBuiltinExt "pdo_pgsql";
                exif        = mkBuiltinExt "exif";
                bcmath      = mkBuiltinExt "bcmath";
                calendar    = mkBuiltinExt "calendar";
                ftp         = mkBuiltinExt "ftp";
                # pcntl moved from =shared to static in build-php.sh
                # (Phase A — matches Debian's php8.2-cli static set), so
                # no pcntl.so is produced. It's part of bin/php directly.
                shmop       = mkBuiltinExt "shmop";
                sockets     = mkBuiltinExt "sockets";
                sysvmsg     = mkBuiltinExt "sysvmsg";
                sysvsem     = mkBuiltinExt "sysvsem";
                sysvshm     = mkBuiltinExt "sysvshm";
                soap        = mkBuiltinExt "soap";
                gmp         = mkBuiltinExt "gmp";
                xsl         = mkBuiltinExt "xsl";
                # The remainder of Debian's `apt install php8.2-cli`
                # transitive closure. build-php.sh
                # already passes --enable-<X>=shared for every name below
                # (see lines 104–134), so the .so files exist in the
                # pre-prune tree; before v0.2.1 the flake just didn't
                # package them, leaving bougie's BASELINE_EXTENSIONS list
                # pointing at sections the index didn't publish.
                # XML family — Debian's php-xml package, but in bougie's
                # baseline because composer itself needs phar/xml at
                # runtime and Magento + every modern framework requires
                # dom/simplexml/xmlreader/xmlwriter.
                ctype       = mkBuiltinExt "ctype";
                dom         = mkBuiltinExt "dom";
                fileinfo    = mkBuiltinExt "fileinfo";
                iconv       = mkBuiltinExt "iconv";
                pdo         = mkBuiltinExt "pdo";
                phar        = mkBuiltinExt "phar";
                posix       = mkBuiltinExt "posix";
                simplexml   = mkBuiltinExt "simplexml";
                tokenizer   = mkBuiltinExt "tokenizer";
                xml         = mkBuiltinExt "xml";
                xmlreader   = mkBuiltinExt "xmlreader";
                xmlwriter   = mkBuiltinExt "xmlwriter";
                # Phase A additions: configure now builds these shared so
                # they ship only via per-ext tarballs. mysqlnd is a shared
                # dep of mysqli + pdo_mysql; bougie fetches it implicitly
                # when either of those is requested. Readline replaces
                # PHP's previously-static ext/readline (libedit-backed).
                ffi         = mkBuiltinExt "ffi";
                readline    = mkBuiltinExt "readline";
                mysqlnd     = mkBuiltinExt "mysqlnd";
                # protobuf: see sources.extensionUnavailable for the
                # minors that do not get a live build.
                protobuf = mkExt { extDrv = protobuf; extName = "protobuf"; extVersion = protobufSpec.version; confFragment = "extension=protobuf"; };
                # Compression: zstd / lz4 / lzf / snappy. Auto-load at 20-: MINIT only
                # registers functions and stream filters, and installing one
                # is the opt-in. cache-backend-redis feature-detects on
                # function_exists() when compression_lib is unset, so a
                # withheld fragment would leave it on gzip.
                zstd = mkExt { extDrv = zstd; extName = "zstd"; extVersion = zstdSpec.version; confFragment = "extension=zstd"; };
                lz4  = mkExt { extDrv = lz4;  extName = "lz4";  extVersion = lz4Spec.version;  confFragment = "extension=lz4"; };
                lzf  = mkExt { extDrv = lzf;  extName = "lzf";  extVersion = lzfSpec.version;  confFragment = "extension=lzf"; };
                snappy = mkExt { extDrv = snappy; extName = "snappy"; extVersion = snappySpec.version; confFragment = "extension=snappy"; };
                # gettext: glibc and musl implement the gettext family in
                # libc; Darwin links the bundled GNU libintl (deps.gettext).
                gettext = mkBuiltinExt "gettext";
                # ldap: ext/ldap over the bundled OpenLDAP client libs.
                ldap = mkBuiltinExt "ldap";
              } // pkgs.lib.optionalAttrs (pkgs.lib.versionOlder phpKey "8.5") {
                # opcache: --enable-opcache produces opcache.so on 8.1–8.4.
                # PHP 8.5 made opcache always-static (built into bin/php);
                # there's no opcache.so to package, so the per-ext tarball
                # is unavailable from that branch on. bougie's default-install
                # list must skip opcache for 8.5+ (it's already loaded).
                #
                # confFragment uses `zend_extension=` not `extension=` —
                # opcache registers as a Zend extension and PHP rejects
                # `extension=opcache` with "is not a valid Zend extension".
                # zendExtension=true tags the manifest entry so bougie's
                # ext loader knows to emit the right .ini directive.
                opcache = mkExt {
                  extDrv = php;
                  extName = "opcache";
                  extVersion = phpSpec.version;
                  confFragment = "zend_extension=opcache";
                  zendExtension = true;
                };
              }) peclUnavailable;

              # Release aggregate: collects every artifact for this PHP
              # variant into a single $out directory, ready for upload.
              # CI can `nix build .#phpVariants.<system>.<minor>.release`
              # and rsync the result.
              release = pkgs.stdenvNoCC.mkDerivation {
                pname = "pbs-release";
                version = phpSpec.version;
                dontUnpack = true;
                dontConfigure = true;
                dontBuild = true;
                dontFixup = true;
                nativeBuildInputs = [ pkgs.coreutils ];
                # chmod -R u+w after each cp -a because /nix/store sources
                # are 0444 and subsequent copies into the same $out
                # directory would fail otherwise.
                installPhase = ''
                  mkdir -p "$out"
                  cp -a ${tarball}/. "$out/" && chmod -R u+w "$out"
                  ${pkgs.lib.concatMapStringsSep "\n"
                    (e: ''cp -a ${e}/. "$out/" && chmod -R u+w "$out"'')
                    (builtins.attrValues extensions)}
                  ${pkgs.lib.concatMapStringsSep "\n"
                    (spt: ''cp -a ${spt}/. "$out/" && chmod -R u+w "$out"'')
                    (builtins.attrValues storePathTarballs)}
                  echo "release artifacts:"
                  ls -la "$out"
                '';
              };
            in {
              # xdebug and imagick are intermediate build derivations
              # consumed by `tree` and `extensions.{xdebug,imagick}`;
              # they're not exposed as flake outputs because nothing
              # downstream wants the unpackaged .so on its own.
              inherit php tree tarball closures release
                      extensions storePathTarballs;
            };

          # Fan out over every PHP minor × flavor (nts/zts). Inner key is
          # the underscored minor (Nix CLI parses dots as attribute path
          # separators), with the flavor suffixed for non-NTS variants
          # — so `8_5` stays NTS (no breaking move) and `8_5_zts` is the
          # new ZTS sibling. Future debug variants slot in as another
          # entry in `flavors` below.
          flavors = [ "nts" "zts" ];
          flavorSuffix = flavor: if flavor == "nts" then "" else "_${flavor}";
          variants = builtins.listToAttrs (pkgs.lib.flatten (map
            (phpKey: map (flavor: {
              name = "${minorKey pkgs phpKey}${flavorSuffix flavor}";
              value = mkPhpVariant phpKey flavor;
            }) flavors)
            (builtins.attrNames sources.phpVersions)));

          # ---- MariaDB server bundle ----
          # One build per system (no version fan-out yet — only one
          # mariadb pin in sources.nix). Reuses the same bundled deps
          # the PHP build pulls in (zlib + openssl + ncurses) so a
          # consumer that already has those store/<X>/ directories from
          # PHP doesn't pay for them twice.
          mariadbSpec = sources.mariadb;
          # libxcrypt is Linux-only (Darwin has crypt() in libc); add it to
          # the bundle only when building for Linux. The mariadb derivation
          # below mirrors the conditional so its deps list lines up.
          mariadbBundledDepNames =
            [ "zlib" "openssl" "ncurses" "libedit" "pcre2" ]
            ++ pkgs.lib.optional (!darwin) "libxcrypt";
          mariadbBundledDeps = map (n: deps.${n}) mariadbBundledDepNames;
          mariadb = pkgs.callPackage ./tools/mariadb/mariadb.nix ({
            inherit mkDep mariadbSpec;
            libfmtSpec = sources.mariadb-libfmt;
            inherit (deps) zlib openssl ncurses libedit pcre2;
          } // pkgs.lib.optionalAttrs (!darwin) {
            inherit (deps) libxcrypt;
          });
          mariadbTree = pkgs.callPackage ./shared/tree.nix {
            bundledDeps = mariadbBundledDeps;
            interpreterDeps = [ mariadb ];
            inherit toolchain;
            phpVersion = mariadbSpec.version;
          };
          mariadbTarball = pkgs.callPackage ./tools/mariadb/tarball.nix {
            tree = mariadbTree;
            inherit sources nixpkgsRev;
            mariadbVersion = mariadbSpec.version;
            bundledDeps = mariadbBundledDeps;
            storePathTarballs = builtins.attrValues storePathTarballs;
          };
          # Store-path tarballs for mariadb's closure libs. Same shared
          # derivations PHP variants use — content-addressed dedup at
          # the blob layer takes care of the cross-reference. We pull
          # the subset matching mariadbBundledDepNames into the
          # release dir so shared/index.nix picks them up alongside
          # the mariadb tarball + manifest.
          mariadbStorePathTarballs =
            map (n: storePathTarballs.${n}) mariadbBundledDepNames;
          # Release aggregate for mariadb. Same flat-dir shape as the
          # per-PHP-minor release derivation so shared/index.nix walks
          # both kinds with the same loop.
          mariadbRelease = pkgs.stdenvNoCC.mkDerivation {
            pname = "pbs-release-mariadb";
            version = mariadbSpec.version;
            dontUnpack = true;
            dontConfigure = true;
            dontBuild = true;
            dontFixup = true;
            nativeBuildInputs = [ pkgs.coreutils ];
            installPhase = ''
              mkdir -p "$out"
              cp -a ${mariadbTarball}/. "$out/" && chmod -R u+w "$out"
              ${pkgs.lib.concatMapStringsSep "\n" (spt: ''
                cp -a ${spt}/. "$out/" && chmod -R u+w "$out"
              '') mariadbStorePathTarballs}
            '';
          };

          # ---- MySQL server bundles (8.0 + 8.4) ----
          # Oracle MySQL, built from source like the mariadb stanza above but
          # fanned out over sources.mysqlVersions into two independently-
          # versioned tool tarballs (8.0 + 8.4) that coexist under a single
          # sections/tool/mysql section (distinct per-version tags). Reuses
          # bundled deps the PHP/mariadb builds already pull in — zlib +
          # openssl + ncurses + libedit — so a consumer that already has those
          # store/<X>/ dirs from PHP doesn't pay for them twice; everything
          # else MySQL needs is vendored under its own source tree and
          # static-linked. (libedit: MySQL's bundled copy won't compile under
          # clang 18, so we link PBS's via WITH_EDITLINE=system — see
          # tools/mysql/build-mysql.sh.)
          mysqlBundledDepNames = [ "zlib" "openssl" "ncurses" "libedit" ];
          mysqlBundledDeps = map (n: deps.${n}) mysqlBundledDepNames;
          mysqlStorePathTarballs =
            map (n: storePathTarballs.${n}) mysqlBundledDepNames;
          # mkMysql: one (versionKey -> spec) pair -> the finalized-tree
          # tarball plus the release flat-dir aggregate that feeds the index.
          # The two entries differ only in src/version; the recipe (deps,
          # tree, tarball, release) is identical, so map it over the version
          # attrset rather than duplicating the mariadb-style stanza twice.
          mkMysql = _key: spec:
            let
              mysql = pkgs.callPackage ./tools/mysql/mysql.nix {
                inherit mkDep;
                mysqlSpec = spec;
                inherit (deps) zlib openssl ncurses libedit;
              };
              mysqlTree = pkgs.callPackage ./shared/tree.nix {
                bundledDeps = mysqlBundledDeps;
                interpreterDeps = [ mysql ];
                inherit toolchain;
                phpVersion = spec.version;
              };
              mysqlTarball = pkgs.callPackage ./tools/mysql/tarball.nix {
                tree = mysqlTree;
                inherit sources nixpkgsRev;
                mysqlVersion = spec.version;
                bundledDeps = mysqlBundledDeps;
                storePathTarballs = builtins.attrValues storePathTarballs;
              };
              mysqlRelease = pkgs.stdenvNoCC.mkDerivation {
                pname = "pbs-release-mysql-${spec.version}";
                version = spec.version;
                dontUnpack = true;
                dontConfigure = true;
                dontBuild = true;
                dontFixup = true;
                nativeBuildInputs = [ pkgs.coreutils ];
                installPhase = ''
                  mkdir -p "$out"
                  cp -a ${mysqlTarball}/. "$out/" && chmod -R u+w "$out"
                  ${pkgs.lib.concatMapStringsSep "\n" (spt: ''
                    cp -a ${spt}/. "$out/" && chmod -R u+w "$out"
                  '') mysqlStorePathTarballs}
                '';
              };
            in { inherit mysql mysqlTree mysqlTarball mysqlRelease; };
          # Keyed by minor ("8.0" / "8.4"), matching sources.mysqlVersions.
          mysqlVariants = builtins.mapAttrs mkMysql sources.mysqlVersions;

          # ---- Redis server bundle ----
          # Parallel to the mariadb stanza above. Redis only needs OpenSSL
          # as a directly-linked external C library (everything else under
          # deps/ is vendored and static-linked by the Makefile); we also
          # bundle zlib because our openssl is built with --with-zlib and
          # carries a DT_NEEDED libz.so.1.
          #
          # `redisServerSpec` is sources.redis (flat attrset). Distinct
          # from `redisSpec` inside mkPhpVariant, which is the phpredis
          # PECL extension's version pin from sources.redisVersions.
          redisServerSpec = sources.redis;
          redisServerBundledDepNames = [ "zlib" "openssl" ];
          redisServerBundledDeps = map (n: deps.${n}) redisServerBundledDepNames;
          redisServer = pkgs.callPackage ./tools/redis/redis.nix {
            inherit mkDep;
            redisSpec = redisServerSpec;
            inherit (deps) openssl;
          };
          redisServerTree = pkgs.callPackage ./shared/tree.nix {
            bundledDeps = redisServerBundledDeps;
            interpreterDeps = [ redisServer ];
            inherit toolchain;
            phpVersion = redisServerSpec.version;
          };
          redisServerTarball = pkgs.callPackage ./tools/redis/tarball.nix {
            tree = redisServerTree;
            inherit sources nixpkgsRev;
            redisVersion = redisServerSpec.version;
            bundledDeps = redisServerBundledDeps;
            storePathTarballs = builtins.attrValues storePathTarballs;
          };
          redisServerStorePathTarballs =
            map (n: storePathTarballs.${n}) redisServerBundledDepNames;
          redisServerRelease = pkgs.stdenvNoCC.mkDerivation {
            pname = "pbs-release-redis";
            version = redisServerSpec.version;
            dontUnpack = true;
            dontConfigure = true;
            dontBuild = true;
            dontFixup = true;
            nativeBuildInputs = [ pkgs.coreutils ];
            installPhase = ''
              mkdir -p "$out"
              cp -a ${redisServerTarball}/. "$out/" && chmod -R u+w "$out"
              ${pkgs.lib.concatMapStringsSep "\n" (spt: ''
                cp -a ${spt}/. "$out/" && chmod -R u+w "$out"
              '') redisServerStorePathTarballs}
            '';
          };

          # ---- Erlang/OTP tool bundle ----
          # Standalone Erlang VM, built from source via mkDep + finalize
          # (the same shape redis and mariadb use). Built dynamically
          # linked against PBS's bundled openssl + zlib + ncurses; the
          # crypto NIF carries a DT_NEEDED libcrypto.so resolved through
          # finalize's $ORIGIN-relative store/<openssl>/lib RPATH.
          #
          # Published as a top-level tool tarball AND consumed by
          # tools/rabbitmq/ (next stanza when RabbitMQ lands) as an
          # injected install/erlang/ — the JDK-for-OpenSearch analogue.
          #
          # `erlangSpec` is sources.erlang.
          erlangSpec = sources.erlang;
          erlangBundledDepNames = [ "zlib" "openssl" "ncurses" ];
          erlangBundledDeps = map (n: deps.${n}) erlangBundledDepNames;
          erlang = pkgs.callPackage ./tools/erlang/erlang.nix {
            inherit mkDep erlangSpec;
            inherit (deps) openssl zlib ncurses;
          };
          erlangTree = pkgs.callPackage ./shared/tree.nix {
            bundledDeps = erlangBundledDeps;
            interpreterDeps = [ erlang ];
            inherit toolchain;
            phpVersion = erlangSpec.version;
          };
          erlangTarball = pkgs.callPackage ./tools/erlang/tarball.nix {
            tree = erlangTree;
            inherit sources nixpkgsRev;
            erlangVersion = erlangSpec.version;
            bundledDeps = erlangBundledDeps;
            storePathTarballs = builtins.attrValues storePathTarballs;
          };
          erlangStorePathTarballs =
            map (n: storePathTarballs.${n}) erlangBundledDepNames;
          erlangRelease = pkgs.stdenvNoCC.mkDerivation {
            pname = "pbs-release-erlang";
            version = erlangSpec.version;
            dontUnpack = true;
            dontConfigure = true;
            dontBuild = true;
            dontFixup = true;
            nativeBuildInputs = [ pkgs.coreutils ];
            installPhase = ''
              mkdir -p "$out"
              cp -a ${erlangTarball}/. "$out/" && chmod -R u+w "$out"
              ${pkgs.lib.concatMapStringsSep "\n" (spt: ''
                cp -a ${spt}/. "$out/" && chmod -R u+w "$out"
              '') erlangStorePathTarballs}
            '';
          };

          # ---- mkcert tool bundle ----
          # mkcert binary + the NSS toolchain (certutil + libnss/libnspr)
          # bundled together so `mkcert -install` can manipulate Firefox's
          # cert9.db without an external NSS install. Parallel structure
          # to mariadb but reuses pkgs.buildGoModule for the mkcert binary
          # itself and shares the NSPR/NSS bundled deps.
          mkcert = pkgs.callPackage ./tools/mkcert/mkcert.nix { inherit sources; };
          mkcertSpec = sources.mkcert;
          # NSS itself drags in sqlite (cert9.db backend) and zlib (used
          # by signtool's JAR-signing path); they're already built for
          # PHP so we bundle the same store paths under store/<name>/
          # rather than duplicating.
          mkcertBundledDepNames = [ "nspr" "nss" "sqlite" "zlib" ];
          mkcertBundledDeps = map (n: deps.${n}) mkcertBundledDepNames;
          # NSS's binaries land at install/bin/ via a thin wrapper that
          # exposes ONLY $out/bin/ — passing NSS itself as an
          # interpreterDep would also drop its lib/ into install/lib/,
          # duplicating what bundledDeps put under store/<nss-name>/.
          nssBinaries = pkgs.callPackage ./tools/mkcert/nss-binaries.nix {
            inherit (deps) nss;
          };
          mkcertTree = pkgs.callPackage ./shared/tree.nix {
            bundledDeps = mkcertBundledDeps;
            interpreterDeps = [ mkcert nssBinaries ];
            inherit toolchain;
            phpVersion = mkcertSpec.version;
          };
          mkcertTarball = pkgs.callPackage ./tools/mkcert/tarball.nix {
            tree = mkcertTree;
            inherit sources nixpkgsRev;
            mkcertVersion = mkcertSpec.version;
            bundledDeps = mkcertBundledDeps;
            storePathTarballs = builtins.attrValues storePathTarballs;
          };
          mkcertStorePathTarballs =
            map (n: storePathTarballs.${n}) mkcertBundledDepNames;
          # Release flat-dir aggregate — same shape mariadb uses so
          # shared/index.nix walks both kinds with the same loop.
          mkcertRelease = pkgs.stdenvNoCC.mkDerivation {
            pname = "pbs-release-mkcert";
            version = mkcertSpec.version;
            dontUnpack = true;
            dontConfigure = true;
            dontBuild = true;
            dontFixup = true;
            nativeBuildInputs = [ pkgs.coreutils ];
            installPhase = ''
              mkdir -p "$out"
              cp -a ${mkcertTarball}/. "$out/" && chmod -R u+w "$out"
              ${pkgs.lib.concatMapStringsSep "\n" (spt: ''
                cp -a ${spt}/. "$out/" && chmod -R u+w "$out"
              '') mkcertStorePathTarballs}
            '';
          };

          # ---- JDK tool bundle (Eclipse Temurin) ----
          # First tool repackaged from an upstream prebuilt binary rather
          # than built from source. Bypasses shared/tree.nix entirely:
          # finalize-{linux,darwin}.sh would wipe Temurin's existing
          # internal RPATHs (libjli → server/libjvm, bin/java → ../lib)
          # and replace them with empty $ORIGIN-relative ones against an
          # empty PBS_SONAME_STORE, bricking the JDK. See tools/jdk/jdk.nix
          # for the rationale.
          #
          # `system` here is the Nix system string (x86_64-linux /
          # aarch64-darwin); the jdk.nix picks the matching per-platform
          # tarball pin from sources.jdk.platforms.<system>.
          jdkSpec = sources.jdk;
          jdk = pkgs.callPackage ./tools/jdk/jdk.nix {
            inherit jdkSpec;
            target = system;
          };
          jdkTarball = pkgs.callPackage ./tools/jdk/tarball.nix {
            inherit jdk sources nixpkgsRev;
            jdkVersion = jdkSpec.version;
          };
          jdkRelease = pkgs.stdenvNoCC.mkDerivation {
            pname = "pbs-release-jdk";
            version = jdkSpec.version;
            dontUnpack = true;
            dontConfigure = true;
            dontBuild = true;
            dontFixup = true;
            nativeBuildInputs = [ pkgs.coreutils ];
            installPhase = ''
              mkdir -p "$out"
              cp -a ${jdkTarball}/. "$out/" && chmod -R u+w "$out"
            '';
          };

          # ---- Mailpit tool bundle ----
          # Repackages upstream's prebuilt static Go binary (one
          # executable, no shared-lib deps, no glibc floor) into the
          # standard install/ tarball shape. Same prebuilt-download shape
          # as the JDK: no `-tree`, bypasses shared/tree.nix + finalize
          # entirely (see tools/mailpit/mailpit.nix). `system` picks the
          # matching per-platform pin from sources.mailpit.platforms.<system>.
          mailpitSpec = sources.mailpit;
          mailpit = pkgs.callPackage ./tools/mailpit/mailpit.nix {
            inherit mailpitSpec;
            target = system;
          };
          mailpitTarball = pkgs.callPackage ./tools/mailpit/tarball.nix {
            inherit mailpit sources nixpkgsRev;
            mailpitVersion = mailpitSpec.version;
          };
          mailpitRelease = pkgs.stdenvNoCC.mkDerivation {
            pname = "pbs-release-mailpit";
            version = mailpitSpec.version;
            dontUnpack = true;
            dontConfigure = true;
            dontBuild = true;
            dontFixup = true;
            nativeBuildInputs = [ pkgs.coreutils ];
            installPhase = ''
              mkdir -p "$out"
              cp -a ${mailpitTarball}/. "$out/" && chmod -R u+w "$out"
            '';
          };

          # ---- OpenSearch tool bundle ----
          # Symmetric across both platforms: a single platform-agnostic
          # `min` (core-only) tarball (sources.opensearch), our
          # standalone Temurin (tools/jdk/) wired in at install/jdk/,
          # and a default plugin set (analysis-icu, analysis-phonetic)
          # pre-fetched and installed into install/plugins/<name>/.
          # Fanned out over sources.opensearchVersions (2.x + 3.x) like
          # mysqlVariants: one bundle per major line, all under one
          # sections/tool/opensearch section (distinct per-version tags).
          # See shared/sources.nix `opensearchVersions` for why we use the
          # Linux min tarball on both platforms (OpenSearch min is
          # 100% platform-agnostic JVM bytecode).
          #
          # `pluginSpecs` is a list of { name, spec } pairs — the
          # `name` becomes the install/plugins/<name>/ directory; the
          # `spec` is the line's `plugins.<name>` entry with
          # url+sha512+version. To add a default plugin, add it to every
          # line's `plugins` in sources.nix.
          #
          # `jdk` is no longer threaded in: after the tool-closure
          # split (UNBUNDLE_PLAN.md) the JDK ships as its own tool
          # tarball, and the client materializes the install/jdk
          # symlink at install time.
          mkOpensearch = _key: opensearchSpec:
            let
              opensearch = pkgs.callPackage ./tools/opensearch/opensearch.nix {
                inherit opensearchSpec;
                pluginSpecs = pkgs.lib.mapAttrsToList
                  (name: spec: { inherit name spec; })
                  opensearchSpec.plugins;
              };
              opensearchTarball = pkgs.callPackage ./tools/opensearch/tarball.nix {
                inherit opensearch jdkTarball sources nixpkgsRev;
                opensearchVersion = opensearchSpec.version;
              };
              opensearchRelease = pkgs.stdenvNoCC.mkDerivation {
                pname = "pbs-release-opensearch-${opensearchSpec.version}";
                version = opensearchSpec.version;
                dontUnpack = true;
                dontConfigure = true;
                dontBuild = true;
                dontFixup = true;
                nativeBuildInputs = [ pkgs.coreutils ];
                installPhase = ''
                  mkdir -p "$out"
                  cp -a ${opensearchTarball}/. "$out/" && chmod -R u+w "$out"
                '';
              };
            in { inherit opensearch opensearchTarball opensearchRelease; };
          # Keyed by major ("2" / "3"), matching sources.opensearchVersions.
          opensearchVariants = builtins.mapAttrs mkOpensearch sources.opensearchVersions;

          # ---- RabbitMQ tool bundle ----
          # Repackages upstream's generic-unix (pure Erlang bytecode) and
          # injects our standalone Erlang (tools/erlang/) under
          # install/erlang/. Same prebuilt-repackage shape as OpenSearch.
          # No `-tree` output: rabbitmq.nix bypasses shared/tree.nix
          # entirely (no native code outside the injected Erlang, which
          # has already been finalized).
          rabbitmqSpec = sources.rabbitmq;
          # After the tool-closure split (UNBUNDLE_PLAN.md) erlang
          # rides as its own tool tarball, so rabbitmq.nix no longer
          # consumes erlangTree directly. The tarball.nix declares
          # the dependency via requires_tools[].
          rabbitmq = pkgs.callPackage ./tools/rabbitmq/rabbitmq.nix {
            inherit rabbitmqSpec;
          };
          rabbitmqTarball = pkgs.callPackage ./tools/rabbitmq/tarball.nix {
            inherit rabbitmq erlangTarball sources nixpkgsRev;
            rabbitmqVersion = rabbitmqSpec.version;
          };
          rabbitmqRelease = pkgs.stdenvNoCC.mkDerivation {
            pname = "pbs-release-rabbitmq";
            version = rabbitmqSpec.version;
            dontUnpack = true;
            dontConfigure = true;
            dontBuild = true;
            dontFixup = true;
            nativeBuildInputs = [ pkgs.coreutils ];
            installPhase = ''
              mkdir -p "$out"
              cp -a ${rabbitmqTarball}/. "$out/" && chmod -R u+w "$out"
            '';
          };

          # Cross-variant index. Walks every release, parses per-extension
          # + interpreter manifests, reads .sha256 sidecars, and emits a
          # single index.json. Deduplication of store-path entries across
          # variants is enforced inside index.nix (collision = build error).
          # The musl leg ships PHP + per-extension tarballs only. The
          # service/tool bundles (mariadb, redis, erlang, …) aren't ported
          # to musl yet (and have no musl CI matrix rows), so they're
          # excluded from the musl index; the glibc + darwin legs keep them.
          #
          # The tool half is keyed by sources.nix attr and must name exactly
          # what shared/published-tools.nix lists: the freeze/lint scripts
          # read that file to decide which bumps need a frozen entry, so a
          # tool published here but missing there would be dropped from the
          # index unfrozen on its next bump (rabbitmq 4.2.6, 2026-11-29).
          publishedTools = import ./shared/published-tools.nix;
          flatToolReleases = {
            mariadb = mariadbRelease;
            redis = redisServerRelease;
            erlang = erlangRelease;
            mkcert = mkcertRelease;
            jdk = jdkRelease;
            rabbitmq = rabbitmqRelease;
            mailpit = mailpitRelease;
          };
          toolVersionMapReleases = {
            mysql = map (v: v.mysqlRelease) (builtins.attrValues mysqlVariants);
            opensearch = map (v: v.opensearchRelease) (builtins.attrValues opensearchVariants);
          };
          sameNames = attrs: list:
            builtins.attrNames attrs == builtins.sort builtins.lessThan list;
          toolReleases =
            assert pkgs.lib.assertMsg (sameNames flatToolReleases publishedTools.flat)
              "flake.nix flatToolReleases (${toString (builtins.attrNames flatToolReleases)}) and shared/published-tools.nix flat (${toString publishedTools.flat}) disagree";
            assert pkgs.lib.assertMsg (sameNames toolVersionMapReleases publishedTools.versionMaps)
              "flake.nix toolVersionMapReleases (${toString (builtins.attrNames toolVersionMapReleases)}) and shared/published-tools.nix versionMaps (${toString publishedTools.versionMaps}) disagree";
            map (n: flatToolReleases.${n}) publishedTools.flat
            ++ builtins.concatMap (n: toolVersionMapReleases.${n}) publishedTools.versionMaps;
          allReleases =
            (map (v: v.release) (builtins.attrValues variants))
            ++ pkgs.lib.optionals (!musl) toolReleases;
          frozenFiles =
            let allFiles = pkgs.lib.filesystem.listFilesRecursive ./frozen;
            in builtins.filter
                 (f: pkgs.lib.hasSuffix ".json" (builtins.baseNameOf f))
                 allFiles;
          # Hosts and source-revision metadata are env-driven so CI can
          # override per environment. URL substitution happens at index-
          # generation time, so the host is part of the bundle's identity
          # — rebuild if it changes. PUBLISH_VERSION names the immutable
          # per-publish snapshot (DISTRIBUTION.md §Snapshot-consistency).
          # GIT_COMMIT / GIT_REF surface in index.json `source` for audit.
          index = pkgs.callPackage ./shared/index.nix {
            releases = allReleases;
            yanksFile = ./yanks.json;
            inherit frozenFiles indexHost blobHost publishVersion gitCommit gitRef;
          };

          latestVariant = variants.${minorKey pkgs sources.latestPhp};
        in {
          inherit pkgs sources darwin sysroot toolchain deps variants index latestVariant
                  mariadb mariadbTree mariadbTarball mariadbRelease
                  mysqlVariants
                  redisServer redisServerTree redisServerTarball redisServerRelease
                  erlang erlangTree erlangTarball erlangRelease
                  mkcert mkcertTree mkcertTarball mkcertRelease
                  jdk jdkTarball jdkRelease
                  opensearchVariants
                  rabbitmq rabbitmqTarball rabbitmqRelease
                  mailpit mailpitTarball mailpitRelease;
        };

      # The native legs, keyed by real Nix system (gnu on linux, darwin on
      # mac). `forEach contextFor` is unchanged from before the musl split.
      contextFor = system:
        contextForLeg { inherit system; libc = if isDarwin system then "darwin" else "gnu"; };

      # The musl leg: a second context on the x86_64-linux system, built
      # with pkgsMusl. Exposed under the custom flake outputs
      # (phpVariants/bundledDeps/toolchain) at the leg key below, and as
      # `packages.x86_64-linux.release-bundle-musl`, so the reserved
      # `packages.<system>` schema stays keyed by real Nix systems.
      muslLegKey = "x86_64-linux-musl";
      ctxMusl = contextForLeg { system = "x86_64-linux"; libc = "musl"; };

      ctx = forEach contextFor;
    in
    {
      # Schemas: re-export the standard ones from flake-schemas, plus four
      # custom schemas teaching `nix flake show` how to render our
      # non-standard outputs.
      schemas = flake-schemas.schemas // {
        phpVariants = {
          version = 1;
          doc = ''
            The `phpVariants` flake output groups per-PHP-minor build
            artifacts (interpreter, xdebug, imagick, merged tree, tarball,
            closures, extensions, store-path tarballs, release aggregate)
            keyed as `<system>.<minor>` (e.g. `8_5`). Build a single
            artifact with e.g. `nix build .#phpVariants.x86_64-linux.8_5.tarball`.
          '';
          inventory = output:
            flake-schemas.lib.mkChildren (
              builtins.mapAttrs (system: byMinor: {
                forSystems = [ system ];
                children = builtins.mapAttrs (minor: variant: {
                  forSystems = [ system ];
                  what = "PHP ${minor} build artifacts";
                  children = builtins.mapAttrs (k: v:
                    if v.type or null == "derivation" then {
                      forSystems = [ system ];
                      what = "PHP build artifact";
                      shortDescription = v.meta.description or "";
                      derivationAttrPath = [ ];
                    } else {
                      forSystems = [ system ];
                      children = builtins.mapAttrs (_k2: v2: {
                        forSystems = [ system ];
                        what = "PHP build artifact";
                        shortDescription = v2.meta.description or "";
                        derivationAttrPath = [ ];
                      }) v;
                    }
                  ) variant;
                }) byMinor;
              }) output
            );
        };

        bundledDeps = {
          version = 1;
          doc = ''
            The `bundledDeps` flake output exposes each individual C-library
            dependency built into a relocatable prefix (zlib, openssl,
            libxml2, ICU, libzip, oniguruma, freetype, etc.). All variants
            share the same dep set; this output makes them addressable for
            debugging and incremental rebuilds.
          '';
          inventory = flake-schemas.lib.derivationsInventory "bundled C library" false;
        };

        toolchain = {
          version = 1;
          doc = ''
            The `toolchain` output is the clang wrapper used to build every
            derivation in this flake. On Linux it targets the CentOS 7 /
            glibc 2.17 sysroot for manylinux-style portability; on Darwin
            it wraps nixpkgs's clang with MACOSX_DEPLOYMENT_TARGET=11.0.
          '';
          inventory = output:
            flake-schemas.lib.mkChildren (
              builtins.mapAttrs (system: drv: {
                forSystems = [ system ];
                what = "compiler toolchain";
                shortDescription = drv.meta.description or "clang wrapper";
                derivationAttrPath = [ ];
              }) output
            );
        };

        sysroot = {
          version = 1;
          doc = ''
            The `sysroot` output is the CentOS 7 / glibc 2.17 sysroot used
            for Linux builds (manylinux-style portability). Linux only.
          '';
          inventory = output:
            flake-schemas.lib.mkChildren (
              builtins.mapAttrs (system: drv: {
                forSystems = [ system ];
                what = "Linux sysroot";
                shortDescription = drv.meta.description or "CentOS 7 sysroot";
                derivationAttrPath = [ ];
              }) output
            );
        };
      };

      # Top-level user-facing artifacts. Per-variant outputs live under
      # `phpVariants.<system>.<minor>`; per-dep outputs live under
      # `bundledDeps.<system>`. `release-bundle` and `index` are aliases
      # for the same derivation — index.nix lays out the full publishable
      # tree, and release-bundle is just a more discoverable name for it.
      packages = forEach (system:
        let c = ctx.${system}; in {
          default = c.latestVariant.tarball;
          inherit (c) index;
          release-bundle = c.index;
          # MariaDB outputs at the top level: the bare derivation, the
          # finalized install tree, the redistributable tarball + its
          # manifest, and the release-flat-dir aggregate that feeds the
          # index. Per-variant PHP outputs live under phpVariants.<system>.
          mariadb         = c.mariadb;
          mariadb-tree    = c.mariadbTree;
          mariadb-tarball = c.mariadbTarball;
          mariadb-release = c.mariadbRelease;
          # MySQL outputs: same quartet as MariaDB, but per version line
          # (8.0 / 8.4). Underscore (not dot) in the attr name — the Nix CLI
          # treats `.` as an attribute-path separator (as for `8_5_zts`).
          mysql-8_0         = c.mysqlVariants."8.0".mysql;
          mysql-8_0-tree    = c.mysqlVariants."8.0".mysqlTree;
          mysql-8_0-tarball = c.mysqlVariants."8.0".mysqlTarball;
          mysql-8_0-release = c.mysqlVariants."8.0".mysqlRelease;
          mysql-8_4         = c.mysqlVariants."8.4".mysql;
          mysql-8_4-tree    = c.mysqlVariants."8.4".mysqlTree;
          mysql-8_4-tarball = c.mysqlVariants."8.4".mysqlTarball;
          mysql-8_4-release = c.mysqlVariants."8.4".mysqlRelease;
          # Redis outputs at the top level. Same shape as the MariaDB
          # quartet — bare derivation, finalized tree, redistributable
          # tarball, release-flat-dir aggregate.
          redis           = c.redisServer;
          redis-tree      = c.redisServerTree;
          redis-tarball   = c.redisServerTarball;
          redis-release   = c.redisServerRelease;
          # Erlang/OTP — built from source, same shape as redis/mariadb.
          erlang          = c.erlang;
          erlang-tree     = c.erlangTree;
          erlang-tarball  = c.erlangTarball;
          erlang-release  = c.erlangRelease;
          # mkcert + the full distribution bundle (mkcert binary,
          # certutil, signtool, with NSPR/NSS bundled under store/).
          mkcert          = c.mkcert;
          mkcert-tree     = c.mkcertTree;
          mkcert-tarball  = c.mkcertTarball;
          mkcert-release  = c.mkcertRelease;
          # JDK (Eclipse Temurin) — standalone tool, available on both
          # linux and darwin. No `-tree` output: jdk.nix bypasses
          # shared/tree.nix entirely (see tools/jdk/jdk.nix for why).
          jdk             = c.jdk;
          jdk-tarball     = c.jdkTarball;
          jdk-release     = c.jdkRelease;
          # OpenSearch — available on both platforms, using different
          # upstream tarballs (see shared/sources.nix `opensearchVersions` for
          # the per-platform rationale). On darwin the install tree
          # bundles our pbs-jdk under install/jdk/.
          opensearch-2         = c.opensearchVariants."2".opensearch;
          opensearch-2-tarball = c.opensearchVariants."2".opensearchTarball;
          opensearch-2-release = c.opensearchVariants."2".opensearchRelease;
          opensearch-3         = c.opensearchVariants."3".opensearch;
          opensearch-3-tarball = c.opensearchVariants."3".opensearchTarball;
          opensearch-3-release = c.opensearchVariants."3".opensearchRelease;
          # RabbitMQ — repackaged generic-unix tarball with our Erlang
          # injected under install/erlang/. Available on both linux and
          # darwin (single source tarball; pure Erlang bytecode).
          rabbitmq           = c.rabbitmq;
          rabbitmq-tarball   = c.rabbitmqTarball;
          rabbitmq-release   = c.rabbitmqRelease;
          # Mailpit — standalone prebuilt static Go binary (SMTP test
          # server + web UI). No `-tree`: mailpit.nix bypasses
          # shared/tree.nix like the JDK (see tools/mailpit/mailpit.nix).
          mailpit            = c.mailpit;
          mailpit-tarball    = c.mailpitTarball;
          mailpit-release    = c.mailpitRelease;
        } // nixpkgs.lib.optionalAttrs (system == "x86_64-linux") {
          # The musl leg's publishable tree. CI builds this on the same
          # ubuntu runner as the gnu leg, and merge-publish-tree unions it
          # in (like the darwin leg). Kept under x86_64-linux so the
          # reserved packages.<system> schema stays valid-system-keyed.
          release-bundle-musl = ctxMusl.index;
        });

      # Custom outputs (flake-schemas, not the reserved packages.<system>)
      # can use the musl leg key directly, so musl variants/deps/toolchain
      # are addressable as e.g. `.#bundledDeps.x86_64-linux-musl.zlib`.
      phpVariants  = forEach (system: ctx.${system}.variants) // { ${muslLegKey} = ctxMusl.variants; };
      bundledDeps  = forEach (system: ctx.${system}.deps)      // { ${muslLegKey} = ctxMusl.deps; };
      toolchain    = forEach (system: ctx.${system}.toolchain) // { ${muslLegKey} = ctxMusl.toolchain; };

      # Linux-only — Darwin uses the system SDK, no sysroot derivation.
      sysroot = builtins.listToAttrs
        (map (system: { name = system; value = ctx.${system}.sysroot; }) linuxSystems);

      # Runnable scripts that mirror every nontrivial CI step. Each app
      # wraps the corresponding scripts/*.sh file with an explicit
      # runtimeInputs closure so `nix run .#<name>` works identically to
      # the CI step — same code, same dependency closure, no host-tool
      # leakage.
      apps = forEach (system:
        let
          pkgs = ctx.${system}.pkgs;
          mkApp = name: deps: script:
            let drv = pkgs.writeShellApplication {
              inherit name;
              runtimeInputs = deps;
              text = builtins.readFile script;
            };
            in { type = "app"; program = "${drv}/bin/${name}"; };
        in {
          smoke-test-tarball = mkApp "smoke-test-tarball"
            (with pkgs; [ gnutar zstd coreutils findutils gnused gawk ])
            ./scripts/smoke-test-tarball.sh;
          merge-publish-tree = mkApp "merge-publish-tree"
            (with pkgs; [ coreutils rsync jq findutils ])
            ./scripts/merge-publish-tree.sh;
          validate-publish-tree = mkApp "validate-publish-tree"
            (with pkgs; [ coreutils python3 curl jq gawk findutils ])
            ./scripts/validate-publish-tree.sh;
          sign-publish-index = mkApp "sign-publish-index"
            (with pkgs; [ cosign coreutils ])
            ./scripts/sign-publish-index.sh;
          rsync-publish-tree = mkApp "rsync-publish-tree"
            (with pkgs; [ rsync openssh coreutils jq ])
            ./scripts/rsync-publish-tree.sh;
          freeze-publish-entries = mkApp "freeze-publish-entries"
            (with pkgs; [ bash coreutils curl jq findutils ])
            ./scripts/freeze-publish-entries.sh;
          lint-frozen-coverage = mkApp "lint-frozen-coverage"
            (with pkgs; [ bash coreutils git nix jq ])
            ./scripts/lint-frozen-coverage.sh;
          auto-freeze-superseded = mkApp "auto-freeze-superseded"
            (with pkgs; [ bash coreutils git nix jq ])
            ./scripts/auto-freeze-superseded.sh;
          list-publish-tags = mkApp "list-publish-tags"
            (with pkgs; [ coreutils curl jq ])
            ./scripts/list-publish-tags.sh;
          check-index-drops = mkApp "check-index-drops"
            (with pkgs; [ coreutils gnugrep gnused jq ])
            ./scripts/check-index-drops.sh;
        });

      # Hacking shell. Same toolchain as the derivations consume, but
      # interactive — useful for iterating on a build script before it
      # works inside a derivation.
      devShells = forEach (system:
        let
          c = ctx.${system};
          pkgs = c.pkgs;
          toolchainPkgs = if c.darwin
            then import ./shared/toolchain-pkgs-darwin.nix { inherit pkgs; toolchain = c.toolchain; }
            else import ./shared/toolchain.nix             { inherit pkgs; toolchain = c.toolchain; };
        in {
          default = (pkgs.mkShell.override { stdenv = pkgs.stdenvNoCC; }) {
            packages = toolchainPkgs;
            shellHook = ''
              unset PKG_CONFIG_PATH LIBRARY_PATH CPATH C_INCLUDE_PATH \
                    CPLUS_INCLUDE_PATH LD_LIBRARY_PATH ACLOCAL_PATH \
                    CMAKE_PREFIX_PATH NIX_LDFLAGS NIX_CFLAGS_COMPILE
              export PBS_TOOLCHAIN="${c.toolchain}"
              ${if c.darwin then "" else ''export PBS_SYSROOT="${c.sysroot}"''}
              export PBS_NIXPKGS_REV="${nixpkgs.rev or "dirty"}"
            '';
          };
        });
    };
}
