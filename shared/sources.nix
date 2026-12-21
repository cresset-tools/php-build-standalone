# Source-tarball manifest. Each entry becomes a fixed-output derivation
# in flake.nix via pkgs.fetchurl, so the sha256 is the load-bearing
# integrity check (Nix verifies it; mismatch fails the build).
#
# Replaces php-unix/downloads.yml — Nix is the only consumer, so YAML
# adds no value over a Nix attrset. backup_url support can be re-added
# via fetchurl's `urls` list if/when an upstream goes flaky.
#
# Structure:
#   - Flat attrs (zlib, openssl, …) are bundled-dep sources shared across
#     all PHP versions — fetched once and reused by every variant.
#   - phpVersions describes PHP itself only (version + tarball + sha256),
#     keyed by major.minor (e.g. "8.5").
#   - <ext>Versions (xdebugVersions, imagickVersions, redisVersions,
#     vipsVersions, …) are independent maps keyed by series tag. Most
#     have a single entry that every PHP minor pairs with; the resolver in
#     flake.nix takes it directly. An extension with a second series is
#     listed in extensionMatrix, which selects a series per PHP minor.
#   - extensionUnavailable lists the PECL extensions a PHP minor has no
#     live build of.
#   - latestPhp is the key used for the `default` flake output.

{
  zlib = {
    url = "https://github.com/madler/zlib/releases/download/v1.4/zlib-1.4.tar.gz";
    sha256 = "02dd159783677a749c04adbdd02b55b8a2bcc7e054f51b76b549199a916ad584";
    version = "1.4";
  };

  # OpenSSL 3.5.x is the current LTS line (supported through 2030). PBS
  # tracks 3.5.6; same pin and sha256 here.
  openssl = {
    url = "https://github.com/openssl/openssl/releases/download/openssl-3.5.9/openssl-3.5.9.tar.gz";
    sha256 = "603f5602e2eef00d77fbd429d34dcd5822bb301757a1bc9cdb24c670f1eb859a";
    version = "3.5.9";
  };

  # libxml2 — foundational for dom/xml/xmlreader/xmlwriter/simplexml
  # extensions. Use the 2.13.x stable line. PHP 8.4 requires >= 2.9.4.
  libxml2 = {
    url = "https://download.gnome.org/sources/libxml2/2.13/libxml2-2.13.9.tar.xz";
    sha256 = "a2c9ae7b770da34860050c309f903221c67830c86e4a7e760692b803df95143a";
    version = "2.13.9";
  };

  # libxslt — XSLT 1.0 processor; required by PHP's xsl extension (used by
  # Magento and other CMSes that render XML via XSLT). Built against our
  # bundled libxml2; libgcrypt (EXSLT crypto module) and libxslt's Python
  # bindings are explicitly disabled — see build-libxslt.sh.
  #
  # Pinned to 1.1.43 deliberately: 1.1.45 raised its libxml2 floor to
  # 2.15.1, which we don't yet ship (we're on 2.13.9). 1.1.43's floor is
  # 2.6.27 — clears our 2.13.9 trivially. Bump in lockstep with libxml2.
  libxslt = {
    url = "https://download.gnome.org/sources/libxslt/1.1/libxslt-1.1.43.tar.xz";
    sha256 = "5a3d6b383ca5afc235b171118e90f5ff6aa27e9fea3303065231a6d403f0183a";
    version = "1.1.43";
  };

  # sqlite — for pdo_sqlite. The autoconf tarball name encodes the version
  # numerically (3470200 = 3.47.2), see build-sqlite.sh.
  sqlite = {
    url = "https://www.sqlite.org/2026/sqlite-autoconf-3540100.tar.gz";
    sha256 = "926ef8d3eab93fbf6e06011901273eec076b25594a4e1cdadd50c987f4f6d64e";
    version = "3.54.1";
  };

  # oniguruma — regex engine for mbstring. NOTE: the tarball extracts
  # to onig-<ver>/ not oniguruma-<ver>/; build-oniguruma.sh handles that.
  oniguruma = {
    url = "https://github.com/kkos/oniguruma/releases/download/v6.9.10/onig-6.9.10.tar.gz";
    sha256 = "2a5cfc5ae259e4e97f86b68dfffc152cdaffe94e2060b770cb827238d769fc05";
    version = "6.9.10";
  };

  # libsodium — modern crypto for the sodium extension.
  libsodium = {
    url = "https://download.libsodium.org/libsodium/releases/libsodium-1.0.22.tar.gz";
    sha256 = "adbdd8f16149e81ac6078a03aca6fc03b592b89ef7b5ed83841c086191be3349";
    version = "1.0.22";
  };

  # bzip2 — for phar. Hand-rolled Makefile (not autotools); has separate
  # static / shared make targets, see build-bzip2.sh.
  bzip2 = {
    url = "https://sourceware.org/pub/bzip2/bzip2-1.0.8.tar.gz";
    sha256 = "ab5a03176ee106d3f0fa90e381da478ddae405918153cca248e682cd0c4a2269";
    version = "1.0.8";
  };

  # libpng — for gd extension. Depends on zlib.
  libpng = {
    url = "https://download.sourceforge.net/libpng/libpng-1.6.59.tar.gz";
    sha256 = "86a3e4b501f7f50e392c4e456ea158893e9a595b1c63eb88c7bb9f6cf8772dad";
    version = "1.6.59";
  };

  # libjpeg-turbo — for gd extension. cmake-based; SIMD disabled (would
  # need NASM in the toolchain). PHP gd uses the traditional libjpeg API,
  # not the TurboJPEG one — we drop libturbojpeg.so to keep the tarball
  # lean and avoid /nix/store-leak in tjbench's RPATH.
  libjpeg-turbo = {
    url = "https://github.com/libjpeg-turbo/libjpeg-turbo/releases/download/3.2.1/libjpeg-turbo-3.2.1.tar.gz";
    sha256 = "c27ad72a68da151177929aa969ae773a2da5ac2af9ce946079314fdac8cece7f";
    version = "3.2.1";
  };

  # libwebp — for gd extension. Internal libsharpyuv.so also gets built
  # (since libwebp 1.3.0); finalize.sh treats it like any other .so.
  libwebp = {
    url = "https://storage.googleapis.com/downloads.webmproject.org/releases/webp/libwebp-1.6.0.tar.gz";
    sha256 = "e4ab7009bf0629fd11982d4c2aa83964cf244cffba7347ecd39019a9e38c4564";
    version = "1.6.0";
  };

  # FreeType — for gd's TTF rendering (imagettftext et al). Depends on
  # zlib + bzip2 for compressed font tables. We disable libpng/harfbuzz/
  # brotli to keep the dep graph tractable for v1.
  freetype = {
    url = "https://download.savannah.gnu.org/releases/freetype/freetype-2.15.0.tar.xz";
    sha256 = "93cd47eb719c325107f2d3cf087d06299e944c3b48a40b55537302304dea1dd5";
    version = "2.15.0";
  };

  # nghttp2 — HTTP/2 protocol library; libcurl uses it for HTTP/2 support.
  # We build with --enable-lib-only to skip the C++ apps (nghttp/nghttpd/
  # h2load) that pull in libev/libxml2/jansson/jemalloc.
  nghttp2 = {
    url = "https://github.com/nghttp2/nghttp2/releases/download/v1.71.0/nghttp2-1.71.0.tar.gz";
    sha256 = "0cdd35ecec77919b4b7b245f87fe8d2216e3d62da854eb0838c594ff058042fc";
    version = "1.71.0";
  };

  # libzip — for the zip extension. cmake-based; uses zlib + bzip2 +
  # openssl (the latter for AES-encrypted entries). Skips lzma/zstd
  # which we don't bundle.
  libzip = {
    url = "https://github.com/nih-at/libzip/releases/download/v1.12.1/libzip-1.12.1.tar.gz";
    sha256 = "3b66fe92cbc768d8d4d16e1427bfb7399e15d9c2795c2fc482e7b30a6332a422";
    version = "1.12.1";
  };

  # ICU — for the intl extension. First C++ dep. We static-link libstdc++
  # into libicu*.so (build-icu.sh adds -static-libstdc++) so the tarball
  # has no runtime libstdc++ dependency on consumer machines, AND so ICU's
  # build-time icupkg tool can run without LD_LIBRARY_PATH gymnastics.
  # Tarball extracts to icu/ rather than icu-<ver>/; build script renames.
  icu = {
    url = "https://github.com/unicode-org/icu/releases/download/release-77-1/icu4c-77_1-src.tgz";
    sha256 = "588e431f77327c39031ffbb8843c0e3bc122c211374485fa87dc5f3faff24061";
    version = "77.1";
  };

  # libcurl — for the curl extension. Wired with OpenSSL (TLS), nghttp2
  # (HTTP/2), and zlib (compression). All other optional protocols/codecs
  # are explicitly disabled so configure doesn't auto-detect host system
  # libs.
  libcurl = {
    url = "https://curl.se/download/curl-8.23.0.tar.gz";
    sha256 = "e3de77cfa6367083c776a26647fc9f633b538c06c3baa73d931a252ac8f72b49";
    version = "8.23.0";
  };

  # ncurses — terminfo/terminal-capability library; needed by libedit as its
  # terminfo backend. We bundle it so the tarball works on minimal containers
  # that lack a system ncurses (Alpine musl, Ubuntu minimal, etc.).
  ncurses = {
    url = "https://ftp.gnu.org/gnu/ncurses/ncurses-6.6.tar.gz";
    sha256 = "355b4cbbed880b0381a04c46617b7656e362585d52e9cf84a67e2009b749ff11";
    version = "6.6";
  };

  # libiconv — character set conversion library. Bundled on Darwin only:
  # glibc provides iconv as part of libc, so the Linux build doesn't need
  # this dep. Apple's macOS ships libiconv.2.dylib as a system library
  # but its headers live in the SDK and aren't visible inside the Nix
  # sandbox; PHP's configure does a literal `test -r $prefix/include/iconv.h`
  # which fails. Bundling resolves both halves: configure finds the header
  # and the resulting PHP links against our /nix-store-built libiconv,
  # which finalize then relocates to @rpath like every other dep.
  libiconv = {
    url = "https://ftp.gnu.org/pub/gnu/libiconv/libiconv-1.19.tar.gz";
    sha256 = "88dd96a8c0464eca144fc791ae60cd31cd8ee78321e67397e25fc095c4a19aa6";
    version = "1.19";
  };

  # libpq — PostgreSQL client library, for the pgsql + pdo_pgsql extensions.
  # Built from the full PostgreSQL source tarball but only the client subtree
  # (src/common, src/port, src/interfaces/libpq, src/bin/pg_config, src/include)
  # is compiled and installed — see build-libpq.sh. Wired against our bundled
  # OpenSSL so libpq supports TLS connections (sslmode=require et al).
  libpq = {
    url = "https://ftp.postgresql.org/pub/source/v19.0/postgresql-19.0.tar.bz2";
    sha256 = "a89fd70efbad6a08c7dbed8d4872e3af30170d9e5ca9dc7906523be95b4e692d";
    version = "19.0";
  };

  # libtiff — TIFF reader/writer, an ImageMagick delegate. Depends on zlib
  # (DEFLATE) + libjpeg-turbo (JPEG-in-TIFF). lzma/zstd backends are off
  # to match the rest of the bundle. Pulled in by ImageMagick's --with-tiff.
  libtiff = {
    url = "https://download.osgeo.org/libtiff/tiff-4.7.2.tar.gz";
    sha256 = "672bd7d10aee4606171afb864f3570b83340f6a33e2c186dc0512f7145ffdf6a";
    version = "4.7.2";
  };

  # lcms2 — Little CMS color-management library. ImageMagick uses it for
  # ICC-profile-aware color conversion (--with-lcms). Self-contained, no
  # external deps.
  lcms2 = {
    url = "https://github.com/mm2/Little-CMS/releases/download/lcms2.20/lcms2-2.20.tar.gz";
    sha256 = "18ff5504fa9cc8a2b1f3591180d90ead16c8a2ea78e530523b46eab70e1ca6b9";
    version = "2.20";
  };

  # openjpeg — JPEG 2000 (.jp2) codec, ImageMagick delegate. Cmake-based.
  # The github archive extracts to openjpeg-<ver>/.
  openjpeg = {
    url = "https://github.com/uclouvain/openjpeg/archive/refs/tags/v2.5.4.tar.gz";
    sha256 = "a695fbe19c0165f295a8531b1e4e855cd94d0875d2f88ec4b61080677e27188a";
    version = "2.5.4";
  };

  # libde265 — HEVC/H.265 decoder, used as the decoder backend for libheif.
  # We don't bundle x265 (the encoder); imagick's typical use is HEIC read,
  # not write, and skipping x265 keeps the dep tree small + sidesteps the
  # GPL-licensed encoder.
  libde265 = {
    url = "https://github.com/strukturag/libde265/releases/download/v1.1.3/libde265-1.1.3.tar.gz";
    sha256 = "554228bd17788c99a7e63b37ab5634722190e6e2bf60c1dcb01cef328e133905";
    version = "1.1.3";
  };

  # libheif — HEIF/HEIC container library; ImageMagick delegate (--with-heic).
  # Cmake-based. Decode-only configuration — depends on libde265 only;
  # libaom / x265 / dav1d / kvazaar / svt-av1 encoders are all disabled.
  libheif = {
    url = "https://github.com/strukturag/libheif/releases/download/v1.23.7/libheif-1.23.7.tar.gz";
    sha256 = "f7483e818503ea6224c8863e4a56ac02c7089021a98472c811c12aa19faf2475";
    version = "1.23.7";
  };

  # libaom — AV1 reference codec (encoder + decoder), libavif's codec.
  # Cmake-based; nasm for the x86 SIMD kernels.
  libaom = {
    url = "https://storage.googleapis.com/aom-releases/libaom-3.15.3.tar.gz";
    sha256 = "12c01dc731ed7b5a999e28120b45bf58a002ba3435a4ba2cfbc1e084a27c9c04";
    version = "3.15.3";
  };

  # libavif — AVIF container library behind ext/gd's --with-avif
  # (imageavif / imagecreatefromavif). Cmake-based; libaom is its only
  # codec. The GitHub tag archive extracts to libavif-<ver>/.
  libavif = {
    url = "https://github.com/AOMediaCodec/libavif/archive/refs/tags/v1.4.2.tar.gz";
    sha256 = "2b645287340ba5a631d268b551dc2d72bd73ac33335962dd36dcdb6d8366921d";
    version = "1.4.2";
  };

  # GNU gettext — Darwin only, for its libintl (ext/gettext). glibc and
  # musl implement gettext in libc, so the Linux legs never build it.
  gettext = {
    url = "https://ftp.gnu.org/gnu/gettext/gettext-1.0.tar.xz";
    sha256 = "71132a3fb71e68245b8f2ac4e9e97137d3e5c02f415636eb508ae607bc01add7";
    version = "1.0";
  };

  # OpenLDAP — client libraries (libldap, liblber) for ext/ldap. TLS via
  # the bundled openssl; no slapd, no SASL.
  openldap = {
    url = "https://www.openldap.org/software/download/OpenLDAP/openldap-release/openldap-2.6.16.tgz";
    sha256 = "8d8452bc3f56aa7a392c62dd377733f83d1314eed6c52fe44028439a3bb4df18";
    version = "2.6.16";
  };

  # libyaml — YAML parser/emitter behind the yaml PECL extension.
  libyaml = {
    url = "https://github.com/yaml/libyaml/releases/download/0.2.7/yaml-0.2.7.tar.gz";
    sha256 = "0c39256b8be0fc689f5c7bfdea1bc9f3fb1fd648468fd3cc6fd375e09ffb6f13";
    version = "0.2.7";
  };

  # libuuid — from util-linux; only libuuid is built. Behind the uuid
  # PECL extension.
  libuuid = {
    url = "https://www.kernel.org/pub/linux/utils/util-linux/v2.42/util-linux-2.42.4.tar.xz";
    sha256 = "fbd62a100ab7bb8746ba0661255c3c48185b1e9021507c624da01fbc696330ec";
    version = "2.42.4";
  };

  # ImageMagick — image manipulation library. The C library ImageMagick (7.x
  # MagickWand API) is consumed by the imagick PECL extension. Wired against
  # our bundled image-format delegates: png/jpeg/webp/freetype/xml/zlib/bzip2
  # (already shared), plus tiff/lcms2/openjp2/heif (added alongside this).
  # Heavy delegates explicitly disabled: rsvg, ghostscript, raw, openexr,
  # djvu, jbig, lzma, fftw, fpx, fontconfig, x11, perl, c++ bindings.
  # Tarball extracts to ImageMagick-<version>/ (Pascal-cased), not
  # imagemagick-<version>/.
  imagemagick = {
    url = "https://github.com/ImageMagick/ImageMagick/archive/refs/tags/7.1.2-36.tar.gz";
    sha256 = "5ba807e38a6bcb7c3c96a166485e270c5017aaa6b166f0440dc4b2badf6e6167";
    version = "7.1.2-36";
  };

  # libffi — closures / FFI runtime. Required transitively by glib (GObject
  # closures invoke C callbacks via libffi); also pulled in by libvips. We
  # build it from upstream rather than relying on a system copy so the musl
  # / old-glibc Linux portability story stays intact.
  libffi = {
    url = "https://github.com/libffi/libffi/releases/download/v3.8.2/libffi-3.8.2.tar.gz";
    sha256 = "a699fda2b090c4b46cb79cf60c4dacfce480eb05742c0de66acf3af174a47f92";
    version = "3.8.2";
  };

  # PCRE2 — Perl-compatible regex engine. Required by glib (GRegex);
  # glib 2.74+ removed the ability to use a bundled PCRE copy. Built with
  # 8-bit code units (the configure default; matches every distro packaging).
  pcre2 = {
    url = "https://github.com/PCRE2Project/pcre2/releases/download/pcre2-10.49/pcre2-10.49.tar.gz";
    sha256 = "929f0b20e62879252a15886b06c89f1edef61a363cbd5826fb041080a5e557ae";
    version = "10.49";
  };

  # proxy-libintl — Darwin-only stub for the gettext intl API. macOS's
  # libc doesn't provide dgettext/bindtextdomain/etc.; glib 2.82's meson
  # depends on `intl` independently of NLS and falls back to the
  # proxy-libintl meson subproject. The wrap file uses wrap-git, which
  # needs network + git access neither of which is available inside the
  # Nix sandbox. We pre-populate subprojects/proxy-libintl/ from this
  # tarball in build-glib.sh.
  proxy-libintl = {
    url = "https://github.com/frida/proxy-libintl/archive/refs/tags/0.5.tar.gz";
    sha256 = "f7a1cbd7579baaf575c66f9d99fb6295e9b0684a28b095967cfda17857595303";
    version = "0.5";
  };

  # GLib — the GLib/GObject/GIO foundation. Required by libvips (libvips's
  # core types are GObject classes; image I/O goes through GIO streams).
  # First meson-based dep we ship; build-glib.sh handles the meson/ninja
  # invocation. We disable everything optional we can: no docs, no tests,
  # no introspection, no Tracing/Sysprof, NLS off (gettext at runtime is
  # only used for message translations which we don't ship), no man pages.
  glib = {
    url = "https://download.gnome.org/sources/glib/2.82/glib-2.82.5.tar.xz";
    sha256 = "05c2031f9bdf6b5aba7a06ca84f0b4aced28b19bf1b50c6ab25cc675277cbc3f";
    version = "2.82.5";
  };

  # expat — small streaming XML parser. Required by libvips unconditionally
  # (libvips uses expat's SAX API for parsing ICC profile descriptions and
  # libheif's nclx metadata). We already bundle libxml2 but libvips's
  # configure does not accept it as an alternative. Trivially-built
  # autotools dep, no transitive deps.
  expat = {
    url = "https://github.com/libexpat/libexpat/releases/download/R_2_11_0/expat-2.11.0.tar.xz";
    sha256 = "61e7614b602201c28a189dafee78f5bceaee192bbde46a930752ff09cf5542fa";
    version = "2.11.0";
  };

  # libvips — image processing library; consumed by the vips PECL extension
  # for fast, low-memory image manipulation. meson-based. Built minimal:
  # only the image format delegates we already bundle (libpng, libjpeg,
  # libwebp, libtiff, libheif, lcms2). All other optional deps are
  # disabled to keep the dep graph tractable: fft, orc, librsvg, openexr,
  # poppler, openslide, libimagequant, libexif, magick (we don't link to
  # ImageMagick from libvips even though we bundle it elsewhere), pdfium,
  # cgif, matio, niftiio, nifticlib, fontconfig, pangocairo.
  libvips = {
    url = "https://github.com/libvips/libvips/releases/download/v8.19.0/vips-8.19.0.tar.xz";
    sha256 = "a2eb91459bd12bbe25c5a76e186efb410f56291bec4b8939a40f80228c153464";
    version = "8.19.0";
  };

  # libgmp — GNU Multiple Precision arithmetic library. PHP's ext/gmp wraps
  # libgmp for arbitrary-precision integer/rational/float math; used by
  # JWT RSA/EC libraries, password hashers that compute modular exponents
  # in userland, and crypto/blockchain code. Pure autotools build, no
  # transitive deps.
  libgmp = {
    url = "https://gmplib.org/download/gmp/gmp-6.3.0.tar.xz";
    sha256 = "a3c2b80201b89e68616f4ad30bc66aee4927c3ce50e33929ca819d5c43538898";
    version = "6.3.0";
  };

  # libedit — BSD editline library; provides line editing and history for
  # PHP's ext/readline (php -a interactive shell). We use libedit rather
  # than GNU readline because readline is GPL-licensed and redistributing
  # a PHP binary linked against it would impose GPL terms on the combined
  # work. Distros (Debian, Homebrew) make the same call.
  libedit = {
    url = "https://thrysoee.dk/editline/libedit-20260512-3.1.tar.gz";
    sha256 = "432d5e7ea8b0116dd39f2eca7bc11d0eed77faa6b77ea526ace89907c23ea4a0";
    version = "20260512-3.1";
  };

  # libevent — event-notification library (epoll on Linux, kqueue on
  # Darwin). Consumed by the `event` PECL extension, which backs
  # ReactPHP's ExtEventLoop. Built as the modular library set
  # (libevent_core / _extra / _openssl / _pthreads) plus the deprecated
  # all-in-one libevent.so that rides along; the extension links
  # event_core + event_extra + event_openssl. openssl is wired in so
  # EventSslContext / EventBufferEvent::sslSocket() resolve against the
  # bundled TLS stack rather than a host copy.
  #
  # 2.1.13-stable (released 2026-07-01) is the current stable line; the
  # preceding 2.1.12-stable dates from 2020. The tarball extracts to
  # libevent-<version>-stable/, not libevent-<version>/ — shared/libevent.nix
  # carries the srcSubdir override. Our `version` deliberately drops the
  # `-stable` suffix: storeName is <name>-<version>-<hash> and consumers
  # split it on the last two dashes, so a dash inside the version confuses
  # the field split.
  libevent = {
    url = "https://github.com/libevent/libevent/releases/download/release-2.1.13-stable/libevent-2.1.13-stable.tar.gz";
    sha256 = "f7e9383b8c0baa81b687e5b5eecc01beefaf1b19b64151d95ed61647fe7a315c";
    version = "2.1.13";
  };

  # libuv — cross-platform asynchronous I/O library (the event loop
  # underneath Node.js). Consumed by the `uv` PECL extension, which backs
  # ReactPHP's ExtUvLoop. cmake-based, so it goes through build-libuv.sh
  # rather than mkDep's autotools template — the dist tarball ships
  # CMakeLists.txt + autogen.sh but no pre-generated configure. It also
  # extracts to libuv-v<version>/ (leading `v`), which the build script
  # accounts for.
  libuv = {
    url = "https://dist.libuv.org/dist/v1.53.0/libuv-v1.53.0.tar.gz";
    sha256 = "cb0d6dd2128d5a95bd242c6cc982a24fe608fa93da57b6b4ec763b0018c53e64";
    version = "1.53.0";
  };

  # libmemcached — the awesomized/libmemcached-awesome fork, the maintained
  # continuation of libmemcached (the original stopped at 1.0.18 in 2014).
  # Consumed by the `memcached` PECL extension. cmake-based and C++, so it
  # goes through build-libmemcached.sh with static libstdc++ on Linux, like
  # ICU. No GitHub release assets — the tag archive is the source, and it
  # extracts to libmemcached-<version>/.
  libmemcached = {
    url = "https://github.com/awesomized/libmemcached/archive/refs/tags/1.2.0.tar.gz";
    sha256 = "c42a29e9898ae2827b83d81e9a58ae9fa2889d9e72da79886920ba2d7e67df08";
    version = "1.2.0";
  };

  # librabbitmq — rabbitmq-c, the AMQP 0-9-1 client library. Consumed by
  # the `amqp` PECL extension. cmake-only upstream, so it goes through
  # build-librabbitmq.sh. There are no release assets; the URL is the
  # GitHub tag archive, which extracts to rabbitmq-c-<version>/. Built
  # against bundled openssl for AMQPS.
  librabbitmq = {
    url = "https://github.com/alanxz/rabbitmq-c/archive/refs/tags/v0.18.1.tar.gz";
    sha256 = "0779bd4f00175ff2f722f9dc43b542bea3bc606ed079e7099fa8a18627c2ddc9";
    version = "0.18.1";
  };

  # zstd — Zstandard compression library. Consumed only by the redis PECL
  # extension (--enable-redis-zstd, Redis::COMPRESSION_ZSTD), which links
  # libzstd and finds it through pkg-config. Plain-Makefile build of lib/
  # only (no CLI) — see build-zstd.sh.
  zstd = {
    url = "https://github.com/facebook/zstd/releases/download/v1.6.0/zstd-1.6.0.tar.gz";
    sha256 = "2ba599ae2a257976278e7e71e998433a387bfd18aa7b78678229fd5d84f5e9b8";
    version = "1.6.0";
  };

  # lz4 — LZ4 compression library. Consumed only by the redis PECL extension
  # (--enable-redis-lz4, Redis::COMPRESSION_LZ4). Plain-Makefile build of
  # lib/ only (no CLI) — see build-lz4.sh.
  lz4 = {
    url = "https://github.com/lz4/lz4/releases/download/v1.11.1/lz4-1.11.1.tar.gz";
    sha256 = "683fed08a844ad012196381e40badf80c0bbe4962959761416d41c9e67d77ec7";
    version = "1.11.1";
  };

  # libssh2 — client-side SSH2 protocol library. Consumed by the `ssh2`
  # PECL extension. Built against the bundled openssl (crypto backend) and
  # zlib (transport compression) — see shared/libssh2.nix.
  libssh2 = {
    url = "https://github.com/libssh2/libssh2/releases/download/libssh2-1.11.1/libssh2-1.11.1.tar.gz";
    sha256 = "d9ec76cbe34db98eec3539fe2c899d26b0c837cb3eb466a56b0f109cabf658f7";
    version = "1.11.1";
  };

  # PHP version matrix. Each entry is a PHP major.minor pinned to a specific
  # patch release. PHP entries describe PHP and only PHP — extension series
  # pairings live in the per-extension <ext>Versions maps below and are
  # resolved by flake.nix.
  #
  # Patch-version pins are deliberate: 8.1.30 / 8.2.20 / 8.3.8 were the first
  # releases to compile against libxml2 2.13 (the fix never made it into
  # earlier patches). We track the latest stable in each line and pin above
  # that floor so simplexml/dom/xml extensions build cleanly.
  phpVersions = {
    "8.1" = {
      version = "8.1.34";
      url = "https://www.php.net/distributions/php-8.1.34.tar.xz";
      sha256 = "ffa9e0982e82eeaea848f57687b425ed173aa278fe563001310ae2638db5c251";
    };
    "8.2" = {
      version = "8.2.37";
      url = "https://www.php.net/distributions/php-8.2.37.tar.xz";
      sha256 = "aa378de49f461ec66f17e9f6ed6df755452744680fad67275df60e70b40c4263";
    };
    "8.3" = {
      version = "8.3.38";
      url = "https://www.php.net/distributions/php-8.3.38.tar.xz";
      sha256 = "c66ae4a604629c44af9a702a60961053cbc989c3b1796c5d8f525a5a8f0ea415";
    };
    "8.4" = {
      version = "8.4.29";
      url = "https://www.php.net/distributions/php-8.4.29.tar.xz";
      sha256 = "f9b561a9990affaf48d0bec376a6b8c15c3324db0eac178b2a90a31bd285db47";
    };
    "8.5" = {
      version = "8.5.14";
      url = "https://www.php.net/distributions/php-8.5.14.tar.xz";
      sha256 = "1aa2b57cb65747377cb76c54c21780b6fb5b1906af431f8e2812e5ab3435e17e";
    };
    "8.6" = {
      version = "8.6.1";
      url = "https://www.php.net/distributions/php-8.6.1.tar.xz";
      sha256 = "0f10e14e6ba8727db99623ec63f71db63f7057bb64553b6da5b6332673cb95dd";
    };
  };

  # xdebug version matrix. Keyed by series tag; extensionMatrix below picks
  # the series per PHP minor.
  #
  # 3.5.x covers PHP 8.1 through 8.5 (3.4.x's configure refuses any PHP >=
  # 8.5.0, and 3.5.x's refuses >= 8.6.0). 3.6 is the first line that accepts
  # PHP 8.6, and it drops 8.1, so the two series coexist. 3.6 is pinned on
  # a prerelease: an alpha xdebug on 8.6 beats none. Its update script
  # (shared/update/xdebugVersions/3.6.sh) follows later 3.6 prereleases while
  # the pin is on one, then only finals once it reaches the first stable
  # 3.6.x.
  #
  # This is the headline use case for the entire project: dynamic-linked
  # PHP that can dlopen xdebug for development workflows. Building xdebug
  # via our shipped phpize also serves as an end-to-end cross-check of
  # the relocation patches (scripts/phpize.in / php-config.in).
  xdebugVersions = {
    "3.5" = {
      version = "3.5.3";
      url = "https://xdebug.org/files/xdebug-3.5.3.tgz";
      sha256 = "f073de91bea046106abf4d6071c963ea71e58571df6ce58948ceca89d121cb2d";
    };
    "3.6" = {
      version = "3.6.0alpha1";
      url = "https://xdebug.org/files/xdebug-3.6.0alpha1.tgz";
      sha256 = "5f464dfbba2f2aec384f9a10cb42cbfb2b3c07274b70491c46080b707271fcde";
    };
  };

  # imagick PECL extension version matrix. Keyed by series tag, parallel to
  # xdebugVersions. 3.8.x is the first stable line that compiles cleanly
  # against PHP 8.4/8.5 — older 3.7.x has known break-points on those
  # PHP versions. Single entry covers PHP 8.1 through 8.5.
  imagickVersions = {
    "3.8" = {
      version = "3.8.1";
      url = "https://pecl.php.net/get/imagick-3.8.1.tgz";
      sha256 = "3a3587c0a524c17d0dad9673a160b90cd776e836838474e173b549ed864352ee";
    };
  };

  # phpredis (the `redis` PECL extension) version matrix. 6.3.x covers PHP
  # 8.0 through 8.5. Built with the zstd + lz4 compressors (bundled `zstd` /
  # `lz4` deps above). The igbinary/msgpack serializers and lzf stay off —
  # see php/redis.nix for why igbinary would break older bougie releases.
  redisVersions = {
    "6.3" = {
      version = "6.3.0";
      url = "https://pecl.php.net/get/redis-6.3.0.tgz";
      sha256 = "0d5141f634bd1db6c1ddcda053d25ecf2c4fc1c395430d534fd3f8d51dd7f0b5";
    };
  };
  # memcached PECL extension (php-memcached). libmemcached bindings: the
  # Memcached class plus a `memcached` session.save_handler. Needs bundled
  # libmemcached and zlib. 3.4.0 declares <min>7.0.0 with no ceiling.
  # Built with session + JSON support only — see php/build-memcached.sh for
  # why the igbinary / msgpack serializers stay off.
  memcachedVersions = {
    "3.4" = {
      version = "3.4.0";
      url = "https://pecl.php.net/get/memcached-3.4.0.tgz";
      sha256 = "c163434eb0da97c8f45c7ad41d979d381f8b81c49402b1b90b063987fb37972e";
    };
  };
  # vips PECL extension version matrix. Keyed by series tag, parallel to
  # imagickVersions. 1.0.13 is the current stable line; covers PHP 8.x.
  vipsVersions = {
    "1.0" = {
      version = "1.0.13";
      url = "https://pecl.php.net/get/vips-1.0.13.tgz";
      sha256 = "4e655843e5ee8150c927c10853dfa0d2a3b924bc2453ed8fb5e5a2a90e686f8f";
    };
  };

  # igbinary PECL extension. Fast binary serializer, an order of magnitude
  # smaller and faster than serialize() / json_encode() for round-tripping
  # PHP values. Commonly used as a serializer backend for Redis (phpredis)
  # and Memcached. No external C-library — pure C built via phpize.
  #
  # 3.2.17RC1 is the newest release PECL has, and it is pinned deliberately
  # despite the RC suffix — PECL's own <s> tag marks it `stable`.
  #
  # It is also load-bearing: 3.2.16 predates PHP's removal of
  # `ext/standard/php_smart_string.h` (replaced by Zend/zend_smart_string.h).
  # Measured 2026-10-14: 3.2.16 still builds against 8.4 but dies on 8.5 with
  # `fatal error: 'ext/standard/php_smart_string.h' file not found`, so the RC
  # cannot be dropped until upstream ships 3.2.17 final. (The note here used
  # to say 8.4 failed as well; it does not.)
  #
  # shared/update/igbinaryVersions/3.2.sh will take 3.2.17 the moment it
  # exists: pbs_pick_latest lets a pin that is on a prerelease move to a later
  # prerelease or the final, and update.py allows prerelease -> final. Once on
  # a final it takes only finals.
  igbinaryVersions = {
    "3.2" = {
      version = "3.2.17RC1";
      url = "https://pecl.php.net/get/igbinary-3.2.17RC1.tgz";
      sha256 = "91da821443db125282a6aea039f24588dd28ff5d71e8187f6ecc41165bceafbc";
    };
  };

  # msgpack PECL extension. MessagePack codec — alternative compact serializer.
  # Like igbinary, an opt-in serializer backend for Redis/Memcached. 3.0.0 is
  # the first stable release supporting PHP 8.4+. No external C-library — the
  # MessagePack format implementation is vendored in the PECL source.
  msgpackVersions = {
    "3.0" = {
      version = "3.0.1";
      url = "https://pecl.php.net/get/msgpack-3.0.1.tgz";
      sha256 = "e30be355ab79aaea4568692fbd6073fd7c7f50ea8d3cf12edce40fc0c921d868";
    };
  };

  # protobuf PECL extension. Native C implementation of Google Protocol
  # Buffers for PHP — the fast path for google/protobuf and grpc/grpc PHP
  # codegen, an order of magnitude faster than the pure-PHP fallback. No
  # external C-library — the upb runtime is vendored in the PECL source and
  # compiled in-tree via phpize.
  #
  # The 5.x line raised its `package.xml` floor to `<min>8.2.0`, so protobuf
  # is gated out of the live 8.1 matrix (see flake.nix — `phpKey != "8.1"`).
  # The prior 4.33.6 series (last to declare `<min>8.1.0`) was published live
  # across the full 8.1–8.5 matrix in an earlier release and is now retained
  # as frozen artifacts (frozen/php-<minor>.json), so 8.1 keeps a usable
  # protobuf and 8.2–8.5 can still install 4.33.6 alongside live 5.35.1.
  protobufVersions = {
    "5.35" = {
      version = "5.35.1";
      url = "https://pecl.php.net/get/protobuf-5.35.1.tgz";
      sha256 = "7ab8cd62e8b78ff9f48462ff9e3e30fd8c2d8bb5ab760d51049b38fa0b8c559e";
    };
  };

  # pcov PECL extension. Code-coverage driver for PHPUnit / Pest, an order
  # of magnitude faster than xdebug's coverage mode and the standard pick
  # when xdebug's other features (step debugging, var dumps, tracing) aren't
  # also wanted. No external C-library — built via phpize. 1.0.x covers PHP
  # 7.1 through 8.5.
  pcovVersions = {
    "1.0" = {
      version = "1.0.12";
      url = "https://pecl.php.net/get/pcov-1.0.12.tgz";
      sha256 = "23255c8c9335a9636ccb743f5302436a97a582a0bbde9869485be911bbc15da8";
    };
  };

  # php-spx profiler extension. Sampling/tracing profiler with a built-in
  # flame-graph web UI; the profiling complement to xdebug (step debugging)
  # and pcov (coverage). No PECL release — source is the GitHub tag archive,
  # which extracts into php-spx-<version>/. Needs zlib.h to build, but the
  # resulting spx.so resolves its gz* symbols against the interpreter's libz
  # at dlopen rather than linking its own (see php/spx.nix). 0.4.x's
  # composer.json declares `php >=5.4.0 <8.6.0` and
  # support-zts, so a single entry covers the whole 8.1–8.5 × {nts,zts}
  # matrix. The per-ext tarball ships spx.so AND the HTTP flame-graph web-UI
  # assets (at share/php-spx/assets/web-ui); php/spx-relocate-assets.patch
  # makes spx default spx.http_ui_assets_dir to them at MINIT, resolved
  # relative to the .so, so the UI works with no php.ini changes.
  spxVersions = {
    "0.4" = {
      version = "0.4.22";
      url = "https://github.com/NoiseByNorthwest/php-spx/archive/refs/tags/v0.4.22.tar.gz";
      sha256 = "6f89addd100d3d71168c094612eb8e1c06fd8062da6ee4d9df5b31bdfc4de160";
    };
  };

  # APCu PECL extension. Userspace shared-memory cache; the standard backend
  # for Symfony's `cache.app`, Laravel's array-cache-with-process-persistence,
  # Composer's class-loader cache, and many other libraries. No external
  # C-library — POSIX shm/mmap only. 5.1.x covers PHP 7.0 through 8.5;
  # 5.2.0 (2026-12) is the first release that builds on 8.6, and
  # extensionMatrix gives it to 8.6 only.
  apcuVersions = {
    "5.2" = {
      version = "5.2.0";
      url = "https://pecl.php.net/get/apcu-5.2.0.tgz";
      sha256 = "3ee4330c8405c30f2befa8af0824d634cd8a08abf0393f999a56d2e44069281b";
    };
    "5.1" = {
      version = "5.1.28";
      url = "https://pecl.php.net/get/apcu-5.1.28.tgz";
      sha256 = "ca9c1820810a168786f8048a4c3f8c9e3fd941407ad1553259fb2e30b5f057bf";
    };
  };

  # --- Observability -------------------------------------------------
  #
  # The profiling/tracing set, alongside xdebug (step debugging), pcov
  # (coverage) and spx (flame-graph profiling). Neither of these needs a
  # bundled C-library: excimer's timer backend is POSIX timers / kqueue
  # from libc, and opentelemetry's config.m4 is upstream's skeleton with
  # every dependency probe still commented out.

  # excimer PECL extension. Low-overhead sampling profiler from Wikimedia —
  # the production complement to xdebug and spx, which are both too heavy to
  # leave on under load. Sentry's PHP profiler and Laravel Nightwatch drive
  # it. 1.2.x declares <min>7.1.0</min> with no ceiling.
  #
  # Links librt (timer_create) + libpthread on Linux and takes the kqueue
  # path on Darwin — both system libraries, so the manifest closure stays
  # empty. Building against the CentOS 7 sysroot is load-bearing here in a
  # way it usually isn't: config.m4 probes for `gettid` (glibc 2.30+) and
  # `pthread_attr_setsigmask_np` (glibc 2.32+), neither of which exists at
  # our 2.17 floor, so both probes fail and excimer compiles its portable
  # fallbacks — which is exactly what we want to ship.
  excimerVersions = {
    "1.2" = {
      version = "1.2.6";
      url = "https://pecl.php.net/get/excimer-1.2.6.tgz";
      sha256 = "7b5fe1f68f2b1a62bd0394d4bf165eafe6b7ceb3fc20ab885e733d356db0d034";
    };
  };

  # parallel PECL extension. Userland threads: parallel\Runtime, Future,
  # Channel and Events. Requires a thread-safe interpreter — config.m4
  # aborts on NTS — so it is built for the zts flavor only (see
  # ztsOnlyExtensions below). No external C-library; pthreads come from
  # libc. 1.2.x declares <min>8.0.0</min>. 1.2.16 is the first release
  # that runs on PHP 8.6; earlier ones build there and then segfault.
  parallelVersions = {
    "1.2" = {
      version = "1.2.16";
      url = "https://pecl.php.net/get/parallel-1.2.16.tgz";
      sha256 = "c4bde596cd26f72bef0701b4b52678d9c6aced30163eddccb405d1c8dc1674eb";
    };
  };

  # opentelemetry PECL extension. Registers zend_observer fcall handlers so
  # the userland open-telemetry/* Composer packages can auto-instrument
  # function calls without patching application code. Without it those
  # packages still work but only for manual instrumentation.
  #
  # No external C-library: upstream's config.m4 is the `pecl generate`
  # skeleton with every PKG_CHECK_MODULES / PHP_CHECK_LIBRARY block left
  # commented out, and PHP_NEW_EXTENSION names only opentelemetry.c and
  # otel_observer.c. It does compile with `-Wall -Wextra -Werror`, which
  # our clang 22 has to clear — see php/build-opentelemetry.sh.
  #
  # 1.2.x declares <min>7.1.0</min> with no ceiling. Note this ships only
  # the observer API; OTLP export happens in userland, over HTTP+protobuf
  # (we ship ext-protobuf) rather than gRPC (we do not ship ext-grpc).
  opentelemetryVersions = {
    "1.2" = {
      version = "1.2.1";
      url = "https://pecl.php.net/get/opentelemetry-1.2.1.tgz";
      sha256 = "de8315ed3299536f327360a37f03618ab8684c02fbf8dfd8f489c025d88a6498";
    };
    "1.5" = {
      version = "1.5.0";
      url = "https://pecl.php.net/get/opentelemetry-1.5.0.tgz";
      sha256 = "796676e071b2c6502c4dbdacccd1a2b29e12bf81d5d514b7ba85ce37de232073";
    };
  };

  # --- ReactPHP event-loop backends -----------------------------------
  #
  # ReactPHP picks its EventLoop implementation at runtime from whichever
  # of these is loaded, falling back to the pure-PHP StreamSelectLoop
  # (stream_select(), capped at FD_SETSIZE descriptors). The three
  # extensions below are the ones reactphp.org/event-loop documents as
  # current — ExtEventLoop (event), ExtEvLoop (ev), ExtUvLoop (uv). The
  # deprecated ExtLibeventLoop / ExtLibevLoop backends are PHP 5-only and
  # are deliberately not packaged.
  #
  # An app only ever needs one of them — Factory takes the first it finds,
  # so the other two would be dead weight in the process. They're packaged
  # as three independent per-ext tarballs rather than a bundle for exactly
  # that reason.

  # ev PECL extension. libev bindings; ReactPHP's ExtEvLoop. libev itself
  # is vendored inside the PECL source (ev-<v>/libev/) and compiled in-tree,
  # so unlike `event` and `uv` this one needs no bundled C-library of its
  # own. 1.2.x declares <min>8.0.0 and covers the whole 8.1–8.5 matrix.
  #
  # ev.so resolves `socket_ce` from ext/sockets at dlopen — see php/ev.nix.
  evVersions = {
    "1.2" = {
      version = "1.2.3";
      url = "https://pecl.php.net/get/ev-1.2.3.tgz";
      sha256 = "5ea937d3b81c24fd76a6772c2b202a13bc561a4348743a011bd1a7a39eb9fdba";
    };
    "1.3" = {
      version = "1.3.1";
      url = "https://pecl.php.net/get/ev-1.3.1.tgz";
      sha256 = "19447cadd7dc9f180995556c3bbc40000b186f599d5b974bc9a9c36a5df381e9";
    };
  };

  # event PECL extension. libevent bindings; ReactPHP's ExtEventLoop. The
  # richest of the three — beyond the loop it exposes libevent's DNS, HTTP
  # and listener APIs, plus OpenSSL-backed buffer events. Needs bundled
  # libevent (event_core + event_extra + event_openssl) and openssl.
  # 3.1.x declares <min>5.4.0 and covers 8.1–8.5.
  #
  # event.so resolves `socket_ce` from ext/sockets at dlopen — see
  # php/event.nix.
  eventVersions = {
    "3.1" = {
      version = "3.1.6";
      url = "https://pecl.php.net/get/event-3.1.6.tgz";
      sha256 = "5b74554c6370aae8c284c8110fe27e071d3f663953c3eb762ffc429b0a3c83a2";
    };
  };

  # uv PECL extension. libuv bindings; ReactPHP's ExtUvLoop. Needs bundled
  # libuv, which it locates via pkg-config.
  #
  # 0.3.0 is the newest release upstream (amphp/ext-uv) has published — PECL
  # still flags the whole line `beta`, and the tag predates PHP 8.4. We ship
  # it anyway because it is the only ExtUvLoop backend there is, and it does
  # still compile clean across 8.1–8.5 × {nts,zts} — hence no uv entries in
  # php/patches. Re-check that when a new minor lands; upstream last pushed
  # in December 2023.
  #
  # Unlike ev and event, uv weak-links `socket_ce` and resolves it via
  # DL_FETCH_SYMBOL at MINIT, so uv.so dlopens with or without ext/sockets.
  uvVersions = {
    "0.3" = {
      version = "0.3.1";
      url = "https://pecl.php.net/get/uv-0.3.1.tgz";
      sha256 = "1b18d961543f76eebae300893987b3f198874d9f039cf472ac6257f85a28db77";
    };
    "0.3.1" = {
      version = "0.3.1";
      url = "https://pecl.php.net/get/uv-0.3.1.tgz";
      sha256 = "1b18d961543f76eebae300893987b3f198874d9f039cf472ac6257f85a28db77";
    };
  };

  # --- Compression ----------------------------------------------------
  #
  # zstd / lz4 / lzf expose <name>_compress() and friends, which is the
  # surface colinmollenhour/cache-backend-redis (Magento's redis cache and
  # session backend) calls when `compression_lib` names one of them. With
  # compression_lib unset it picks the first one loaded, in the order
  # snappy > lz4 > zstd > lzf, and gzip otherwise; entries carry a per-lib
  # prefix, so old gzip entries stay readable after the switch, but entries
  # written while an extension was loaded are unreadable once it is
  # removed. Each source tarball
  # vendors its library and compiles it in-tree, so none of the three takes
  # a bundled C-library and every manifest closure is empty.
  #
  # Unrelated to phpredis's own Redis::OPT_COMPRESSION, which needs redis.so
  # rebuilt against the libraries; that is a separate change.
  #
  # shared/update/<ext>Versions/<series>.sh bumps each one weekly. The
  # series keys are the major line ("0", "1"), not a minor: these are 0.x
  # packages whose routine releases bump the minor, so a minor-keyed series
  # would never move.

  # zstd extension (kjdev/php-ext-zstd). Vendors libzstd 1.5.7. Also on
  # PECL, but pinned from the GitHub release asset (byte-identical) like
  # lz4 and snappy, so all three update the same way.
  zstdVersions = {
    "0" = {
      version = "0.19.1";
      url = "https://github.com/kjdev/php-ext-zstd/releases/download/0.19.1/zstd-0.19.1.tgz";
      sha256 = "b280d9e9c146586648b0d4c14720220b9e1aaa1a3083a31ab1665784c90601d0";
    };
  };

  # lz4 extension (kjdev/php-ext-lz4). Not on PECL; the tarball is the
  # one attached to the upstream GitHub release. Vendors liblz4 1.10.0.
  lz4Versions = {
    "0" = {
      version = "0.8.2";
      url = "https://github.com/kjdev/php-ext-lz4/releases/download/0.8.2/lz4-0.8.2.tgz";
      sha256 = "940e2e57e76f997d4f00ec1fb8034f14ff3a785458dfeb6d5e4e491194c3c780";
    };
  };

  # snappy extension (kjdev/php-ext-snappy). Not on PECL; the tarball is
  # the one attached to the upstream GitHub release. Vendors Google's
  # snappy 1.2.1, which is C++ — see php/build-snappy.sh for how the C++
  # runtime is kept out of the closure. cache-backend-redis prefers it
  # over every other library when compression_lib is unset.
  snappyVersions = {
    "0" = {
      version = "0.2.3";
      url = "https://github.com/kjdev/php-ext-snappy/releases/download/0.2.3/snappy-0.2.3.tgz";
      sha256 = "c6a96362dde37cdc601987fe1191dd962f4d98eb2fbc2ab678aa888415459ccc";
    };
  };

  # lzf PECL extension. Vendors liblzf. The PECL package name is
  # upper-case, and so are the tarball name and the directory it unpacks
  # to (LZF-<version>/); the lower-case URL 404s. 1.7.1 (2026-12) is the
  # first release that builds on 8.6 (php_stream_filter_ops gained seek).
  lzfVersions = {
    "1" = {
      version = "1.7.1";
      url = "https://pecl.php.net/get/LZF-1.7.1.tgz";
      sha256 = "ec84ffdf47c19f334452e7c420a8e316ca9d93a31c489d1f4ba6953c331a4f4e";
    };
  };

  # amqp PECL extension. librabbitmq bindings — the RabbitMQ client
  # Magento's queue framework and Symfony Messenger's amqp transport use.
  # Needs bundled librabbitmq, which it locates via pkg-config. 2.x
  # declares <min>7.4.0. 2.2.0 does not build on 8.6 (XtOffsetOf); 2.3.0
  # (2026-12) does, and extensionMatrix gives it to 8.6 only.
  amqpVersions = {
    "2.3" = {
      version = "2.3.0";
      url = "https://pecl.php.net/get/amqp-2.3.0.tgz";
      sha256 = "05120c822763743d5f2d527d9a57e6d570f00004f21872afc052d098ed0b621a";
    };
    "2.2" = {
      version = "2.2.0";
      url = "https://pecl.php.net/get/amqp-2.2.0.tgz";
      sha256 = "5ae624bd785e299523f6132c204bd562cc73066dd33a10a12aa96389f55a4de7";
    };
  };

  # ssh2 PECL extension. libssh2 bindings: ssh2_connect / ssh2_exec /
  # ssh2_scp_*, and the ssh2.sftp:// / ssh2.shell:// stream wrappers —
  # what Magento's SFTP export/import adapters and phpseclib-free deploy
  # tooling reach for. Needs bundled libssh2 (>= 1.9.0; on >= 1.11.0 it
  # also enables ssh2_send_signal()). 1.6.x declares <min>8.0.0 with no
  # ceiling.
  ssh2Versions = {
    "1.6" = {
      version = "1.6.1";
      url = "https://pecl.php.net/get/ssh2-1.6.1.tgz";
      sha256 = "2212d8266df54654b282ca681ee9b82f312a776e801b667b288d80f3541741ed";
    };
  };

  # mongodb PECL extension — the official MongoDB driver (MongoDB\Driver,
  # MongoDB\BSON), which the mongodb/mongodb library wraps. Vendors
  # libmongoc / libbson / libmongocrypt; links the bundled openssl, zlib
  # and libzstd. 2.x declares <min>8.1.0</min>.
  mongodbVersions = {
    "2.5" = {
      version = "2.5.9";
      url = "https://pecl.php.net/get/mongodb-2.5.9.tgz";
      sha256 = "9ecf4f6005e1adbb0e5c59c55ff2e9c8347983060aac472043ee3b8570e816f3";
    };
  };

  # Per-PHP-minor series selection for the <ext>Versions maps above. An
  # extension listed here has more than one series entry; `default` names
  # the series every PHP minor gets unless it has its own key. Extensions
  # not listed have exactly one series, which every minor uses.
  #
  # The 8.6 rows exist because the default pins predate 8.6 and fail to
  # compile against it. They are scoped to 8.6 rather than bumped for
  # every minor so that adding 8.6 leaves the 8.1–8.5 artifacts untouched;
  # fold a row back into a single series when the default pin catches up.
  # yaml PECL extension. libyaml bindings (yaml_parse / yaml_emit).
  # 2.x declares <min>7.1.0</min> with no ceiling.
  yamlVersions = {
    "2" = {
      version = "2.3.0";
      url = "https://pecl.php.net/get/yaml-2.3.0.tgz";
      sha256 = "bc8404807a3a4dc896b310af21a7f8063aa238424ff77f27eb6ffa88b5874b8a";
    };
  };

  # xhprof PECL extension. Function-level profiler; the extension lives
  # in extension/ inside the tarball. 2.x declares <min>7.0.0</min>.
  xhprofVersions = {
    "2" = {
      version = "2.3.10";
      url = "https://pecl.php.net/get/xhprof-2.3.10.tgz";
      sha256 = "251aee99c2726ebc6126e1ff0bb2db6e2d5fd22056aa335e84db9f1055d59d95";
    };
  };

  # ds PECL extension (php-ds). Held on the 1.x API: 2.0 removed Vector,
  # Deque, Stack, Queue and PriorityQueue, which is what php-ds/php-ds
  # and its users target. 1.8 declares <min>8.2.0</min>, so 8.1 has no
  # build (extensionUnavailable).
  dsVersions = {
    "1" = {
      version = "1.8.0";
      url = "https://pecl.php.net/get/ds-1.8.0.tgz";
      sha256 = "19abac84376399017590e11c08297e6784e332ec7eb26665a55f8818333d73c0";
    };
  };

  # uuid PECL extension. util-linux libuuid bindings (uuid_create etc.);
  # links the bundled libuuid. 1.x declares <min>7.0.0</min>.
  uuidVersions = {
    "1" = {
      version = "1.3.0";
      url = "https://pecl.php.net/get/uuid-1.3.0.tgz";
      sha256 = "b7af055e2c409622f8c5e6242d1c526c00e011a93c39b10ca28040b908da3f37";
    };
  };

  # mailparse PECL extension. MIME message parsing. 3.x declares
  # <min>7.3.0</min>. No external C library.
  mailparseVersions = {
    "3" = {
      version = "3.2.1";
      url = "https://pecl.php.net/get/mailparse-3.2.1.tgz";
      sha256 = "a9f092ae84f32f15149a09a9a278bb20d3794cbfb57893eab4933814d7ab2fd5";
    };
  };

  # brotli PECL extension (kjdev/php-ext-brotli). Vendors libbrotli.
  # Tracks the whole 0.x line like snappy: upstream bumps the minor for
  # routine releases.
  brotliVersions = {
    "0" = {
      version = "0.21.1";
      url = "https://pecl.php.net/get/brotli-0.21.1.tgz";
      sha256 = "33574094e39a433ede3570ba6fcf15d356fc3489abbda396f8cdac472338e1ce";
    };
  };

  extensionMatrix = {
    apcu          = { default = "5.1"; "8.6" = "5.2"; };
    amqp          = { default = "2.2"; "8.6" = "2.3"; };
    xdebug        = { default = "3.5";   "8.6" = "3.6"; };
    opentelemetry = { default = "1.2";   "8.6" = "1.5"; };
    ev            = { default = "1.2";   "8.6" = "1.3"; };
    uv            = { default = "0.3";   "8.6" = "0.3.1"; };
  };

  # PECL extensions that have no live build on a PHP minor, because no
  # release compiles against it. flake.nix drops them from that minor's
  # tree and extension set, so they are absent from its index section.
  #
  # 8.1: protobuf 5.x dropped PHP 8.1 (package.xml <min>8.2.0). 8.1 keeps
  # the prior 4.33.6 build via its frozen artifact (frozen/php-8.1.json),
  # spliced into the 8.1 section at index-generation time. ds 1.8
  # declares <min>8.2.0</min> and never had an 8.1 build here.
  #
  # 8.6: removed the XtOffsetOf / zval_dtor / INI_* / WRONG_PARAM_COUNT /
  # EMPTY_SWITCH_DEFAULT_CASE aliases (UPGRADING.INTERNALS), and none of
  # these had a compatible release when 8.6 was added (2026-11). Most have
  # the fix merged upstream and unreleased; pcov and vips have none.
  # amqp, apcu and lzf came off the list in 2026-12 (amqp 2.3.0, apcu
  # 5.2.0, lzf 1.7.1). protobuf 5.37.1 still calls zval_dtor; redis
  # 6.4.0 builds but is only an RC so far. Remove
  # a name once a release builds — via extensionMatrix if the new release
  # should not also move the older minors.
  extensionUnavailable = {
    "8.1" = [ "protobuf" "ds" ];
    "8.6" = [
      "excimer" "igbinary" "imagick" "memcached" "msgpack"
      "pcov" "protobuf" "redis" "spx" "vips"
      # Added 2026-12: ds 1.8.0 (and 2.0.0) still call XtOffsetOf; yaml
      # 2.3.0 calls zval_dtor (parse.c, yaml.c).
      "ds" "yaml"
    ];
  };

  # PECL extensions that only exist for thread-safe PHP. flake.nix drops
  # them from every non-zts variant's tree and extension set, the same way
  # extensionUnavailable drops an extension from a minor.
  ztsOnlyExtensions = [ "parallel" ];

  # The key into phpVersions that `default` and the unqualified CLI output
  # should resolve to. Bump this when a new stable PHP is promoted.
  latestPhp = "8.5";

  # libxcrypt — the libcrypt.so.1 ABI was spun out of glibc in 2.39; this
  # is the reference implementation distros now ship as a separate package.
  # We bundle it (rather than rely on the consumer's libxcrypt being
  # installed) for the same reason we bundle openssl: avoid runtime
  # surprises on minimal containers and distros that strip libxcrypt.
  # MariaDB's auth plugins use crypt() for password hashing.
  libxcrypt = {
    url = "https://github.com/besser82/libxcrypt/releases/download/v4.5.2/libxcrypt-4.5.2.tar.xz";
    sha256 = "71513a31c01a428bccd5367a32fd95f115d6dac50fb5b60c779d5c7942aec071";
    version = "4.5.2";
  };

  # MariaDB server. 11.4 is the current LTS line (supported through May 2029).
  # Built dynamically against bundled openssl / zlib / ncurses / pcre2 with
  # $ORIGIN-relative RPATHs so the install tree is relocatable. The same
  # bundled-dep set the PHP build uses is reused — no new shared/<dep>.nix
  # files are needed for MariaDB itself.
  mariadb = {
    url = "https://archive.mariadb.org/mariadb-11.4.14/source/mariadb-11.4.14.tar.gz";
    sha256 = "5295025835da449871518606f50c1134047df978e43939e4553737dd078e1261";
    version = "11.4.14";
  };

  # libfmt, as MariaDB wants it — not a PBS dependency in its own right.
  # MariaDB's cmake/libfmt.cmake fetches this archive with a file(DOWNLOAD)
  # at build time, which the Nix sandbox forbids, so build-mariadb.sh
  # pre-stages it under the version-keyed filename cmake looks for. The pin
  # therefore has to track whatever the MariaDB tarball above asks for; when
  # it doesn't, cmake ignores the staged file and falls back to the network,
  # where the build dies on DNS. MariaDB 11.4.13 moved 12.1.0 -> 12.2.0 and
  # did exactly that.
  #
  # It lives here rather than beside the derivation so the bump can be
  # automated: scripts/update.py is the sole writer of sources.nix and
  # update scripts only emit data, so a pin the orchestrator cannot see is
  # a pin nothing can move. shared/update/mariadb-libfmt.sh reads the
  # version out of the matching release's cmake/libfmt.cmake, and
  # build-mariadb.sh asserts the two agree before building.
  mariadb-libfmt = {
    url = "https://github.com/fmtlib/fmt/releases/download/12.2.0/fmt-12.2.0.zip";
    sha256 = "a2f4a8d51178f954e4c339007f77edd76ba0cb2e36f87a48e5a5403d9be5878f";
    version = "12.2.0";
  };

  # Oracle MySQL Community Server. Unlike the single-entry tool pins above,
  # MySQL ships as TWO server lines — 8.0 (the previous LTS, EOL ~Apr 2026)
  # and 8.4 (the current LTS) — so this is a version map keyed by minor,
  # fanned out by flake.nix's `mkMysql` into two `tools/mysql` tarballs that
  # coexist in one `sections/tool/mysql` section (distinct tags per version).
  #
  # Built from source through the flake (like mariadb/redis) so it links
  # PBS's pinned openssl + zlib + ncurses via $ORIGIN RPATHs and joins the
  # content-addressed store. Everything else MySQL needs (icu, zstd, lz4,
  # protobuf, libedit, boost, tirpc, rapidjson) is vendored under the source
  # tree's boost/ + extra/ and static-linked — no new shared/<dep>.nix files.
  #
  # License: GPLv2 with the FLOSS/OpenSSL linking exception — redistribution
  # as a tool tarball linking our OpenSSL is clean (same footing as the
  # GPLv2 mariadb pin above).
  #
  # Tarball choice: Boost is bundled in the source tarball only since MySQL
  # 8.3, so 8.0 uses the `mysql-boost-<ver>` variant (carries boost/ at the
  # tree top) while 8.4 uses the plain tarball (boost lives under
  # extra/boost/, found by cmake/boost.cmake automatically). build-mysql.sh
  # auto-detects a top-level boost/ and only then passes -DWITH_BOOST.
  #
  # 8.0.46 currently lives under /Downloads; it moves to /archives once a
  # later (non-existent — 8.0 is EOL) patch supersedes it. If that URL ever
  # 404s, swap the host to cdn.mysql.com/archives/mysql-8.0/ — the sha256
  # is unchanged.
  mysqlVersions = {
    "8.0" = {
      url = "https://cdn.mysql.com/Downloads/MySQL-8.0/mysql-boost-8.0.46.tar.gz";
      sha256 = "dff4332ee7f8f37fc0516c66763600a22a81c8192c743c477b6484206e314f2f";
      version = "8.0.46";
    };
    "8.4" = {
      url = "https://cdn.mysql.com/archives/mysql-8.4/mysql-8.4.13.tar.gz";
      sha256 = "f6ddc7f7fb6462bab8b533b13c06af3fff57fa9ca12259b81ab13cd9930b9d58";
      version = "8.4.13";
    };
  };

  # Redis server. 8.x is the current stable line and is tri-licensed
  # (RSALv2 / SSPLv1 / AGPLv3) — bougie's use case is local dev, where the
  # AGPLv3 leg covers redistribution-as-a-tool cleanly. 7.2 and prior were
  # BSD-3; we don't pin those because every active release line has known
  # CVEs and the modules/clients PHP code depends on are 8.x-shaped.
  #
  # Built from the upstream Makefile (no autotools/cmake — redis ships its
  # own build system) with BUILD_TLS=yes against bundled openssl, MALLOC=
  # jemalloc (the upstream default; vendored under deps/jemalloc), and
  # USE_SYSTEMD=no. Linenoise + hiredis + lua + jemalloc are all vendored
  # under deps/; the only external library is OpenSSL. No new
  # shared/<dep>.nix files needed beyond what the PHP build already pulls
  # in.
  redis = {
    url = "https://github.com/redis/redis/archive/refs/tags/8.12.0.tar.gz";
    sha256 = "07e2477372566acf587e32c1abc8af088ad901fb2c725388ec9a5bef29c47319";
    version = "8.12.0";
  };

  # Erlang/OTP. Built from source — there's no Temurin-equivalent prebuilt
  # for Erlang that we'd trust to be relocatable across our libc floor, so
  # we take the source tarball and pass it through mkDep + finalize the
  # same way the C-library deps (and redis/mariadb) go through.
  #
  # 27.3.4.11 is the latest patch on the 27.x line as of 2026-05-14;
  # 27.x is the current OTP LTS-ish line and satisfies RabbitMQ 4.0.x's
  # supported-Erlang matrix (which accepts 26.x or 27.x). When bumping
  # OTP, re-check the RabbitMQ "Which Erlang for which RabbitMQ" matrix
  # before moving — RabbitMQ pins narrowly.
  #
  # External link deps surface through build-erlang.sh's configure flags:
  #   --with-ssl=$PBS_DEP_OPENSSL     crypto NIF links our bundled OpenSSL
  #   (zlib is auto-detected; we expose it via PBS_DEP_ZLIB)
  # All GUI bits (--without-{wx,debugger,observer,et}) and --without-javac
  # are disabled — we want a CLI/server VM, not the wxWidgets developer
  # tooling. JIT support, SMP, kernel-poll all stay enabled (defaults).
  #
  # Upstream tarball extracts to otp_src_<version>/ rather than
  # erlang-<version>/; build-erlang.sh handles that.
  erlang = {
    url = "https://github.com/erlang/otp/releases/download/OTP-27.3.4.20/otp_src_27.3.4.20.tar.gz";
    sha256 = "9717de6c0b7ca569770e09c70aa3d36b88a53d509bacfa8688927fbfd119e7ff";
    version = "27.3.4.20";
  };

  # RabbitMQ. Repackaged from upstream's `generic-unix` release tarball
  # — pure Erlang bytecode (`.beam` / `.ez`) plus shell-script launchers,
  # no native code outside what comes from our injected Erlang. Same
  # OpenSearch-min playbook: one platform-agnostic source tarball serves
  # both linux and darwin, and the only host-specific artifact is the
  # bundled VM we inject under install/erlang/.
  #
  # Elixir is NOT a runtime dependency: RabbitMQ's CLI tools and several
  # of its plugins are written in Elixir, but the generic-unix tarball
  # ships pre-compiled `.beam` files plus the Elixir standard library's
  # `.beam` files inside each escript ZIP archive — Elixir's runtime is
  # just the Erlang VM running compiled Elixir bytecode. So the
  # tools/rabbitmq tree only needs to inject our standalone Erlang
  # (tools/erlang/), exactly like tools/opensearch injects tools/jdk.
  #
  # 4.2.6 is the latest stable patch on the 4.2 minor as of 2026-05-14.
  # RabbitMQ 4.x supports OTP 26.x and 27.x; we ship OTP 27 LTS. Bumping
  # RabbitMQ across a major requires re-checking the "Which Erlang for
  # which RabbitMQ" compatibility matrix at rabbitmq.com/docs/which-erlang.
  #
  # Upstream publishes a sha256 sidecar as well; we use sha512 here for
  # consistency with how tools/opensearch pins upstream's sha512.
  rabbitmq = {
    url = "https://github.com/rabbitmq/rabbitmq-server/releases/download/v4.2.9/rabbitmq-server-generic-unix-4.2.9.tar.xz";
    sha512 = "490b76161a35d50ef747ad5c117b37ef6b72da0a443d693c17f4628091057d50720046b9d4e24206431c8bb06b34af8f12ce7142fc1b910a212bc7b89f3e52a1";
    version = "4.2.9";
  };

  # NSPR — Netscape Portable Runtime. Standalone build (it's a foundation
  # library for NSS, exposing threads/IO/memory primitives). Autoconf
  # build, behaves; only present here because NSS needs it. v4.36 is
  # the most recent stable as of early 2026; bumps should track NSS's
  # `coreconf/coreconf.dep` floor.
  nspr = {
    url = "https://archive.mozilla.org/pub/nspr/releases/v4.41/src/nspr-4.41.tar.gz";
    sha256 = "c562b8ddfe93704b7dc077be013f01448fdc6c124b1821c0f10471a71cb2e9e6";
    version = "4.41";
  };

  # NSS — Network Security Services. Mozilla's TLS/crypto/cert-DB
  # library. PBS ships it solely so the mkcert bundle can call
  # `certutil` (NSS's CLI tool) to install the local-dev CA into
  # Firefox's per-profile cert9.db without manual import. Custom
  # gmake-based build; depends on NSPR. NSS releases track Firefox;
  # any modern tag works for certutil's purposes.
  nss = {
    url = "https://archive.mozilla.org/pub/security/nss/releases/NSS_3_134_RTM/src/nss-3.134.tar.gz";
    sha256 = "bb3b300b457f44da9a9486917c3b33bbc5935ae3cdf60aa759a6880889439c50";
    version = "3.134";
  };

  # mkcert — FiloSottile's local-CA generator. Pure-Go static binary;
  # at runtime invokes `certutil` (shipped alongside it via the NSS
  # build above) as a subprocess to manipulate Firefox's NSS cert
  # store. Not linked against libnss — the dep is a PATH/exec one.
  mkcert = {
    url = "https://github.com/FiloSottile/mkcert/archive/refs/tags/v1.4.4.tar.gz";
    sha256 = "32bd5519581bf0b03f53e5b22721692b99f39ab5b161dc27532c51eafa512ca9";
    version = "1.4.4";
  };

  # Eclipse Temurin JDK 21 (LTS). First entry that's published only as a
  # prebuilt binary — we don't build OpenJDK from source. Temurin Linux x64
  # is built on CentOS 7 (glibc 2.17), the same floor our manylinux-style
  # sysroot targets; macOS aarch64 builds target Big Sur (matches our
  # MACOSX_DEPLOYMENT_TARGET=11.0). Per-platform tarballs live under
  # `platforms.<system>`; flake.nix picks the entry for the current system.
  #
  # The 21.0.x line is the current LTS; 21.0.11+10 is the latest patch as
  # of 2026-05-14. Bump in lockstep with whatever OpenSearch's required
  # JDK is — OpenSearch 2.19 needs JDK 21.
  jdk = {
    version = "21.0.11+10";
    platforms = {
      "x86_64-linux" = {
        url = "https://github.com/adoptium/temurin21-binaries/releases/download/jdk-21.0.11%2B10/OpenJDK21U-jdk_x64_linux_hotspot_21.0.11_10.tar.gz";
        sha256 = "4b2220e232a97997b436ca6ab15cbf70171ecff52958a46159dfa5a8c44ca4de";
      };
      "aarch64-darwin" = {
        url = "https://github.com/adoptium/temurin21-binaries/releases/download/jdk-21.0.11%2B10/OpenJDK21U-jdk_aarch64_mac_hotspot_21.0.11_10.tar.gz";
        sha256 = "6ebcf221c9b41507b14c098e93c6ead6440b8d9bd154f8ec666c4c73abbdb201";
      };
    };
  };

  # Mailpit — axllent/mailpit, a single static Go SMTP test server + web
  # UI for local development. Like the JDK, published only as a prebuilt
  # binary (we don't compile it): the official linux builds are
  # CGO_ENABLED=0 static executables, so there is no glibc floor. The
  # release archive holds just `mailpit` + LICENSE + README at the root.
  # Per-platform assets live under `platforms.<system>`; flake.nix picks
  # the entry for the current system. Pinned in lockstep with the bougie
  # services catalog's mailpit version.
  mailpit = {
    version = "1.30.2";
    platforms = {
      "x86_64-linux" = {
        url = "https://github.com/axllent/mailpit/releases/download/v1.30.2/mailpit-linux-amd64.tar.gz";
        sha256 = "63b113aa9748adf7091b649ebe02693f99a459000cbe415faa6679f4b39f82cf";
      };
      "aarch64-darwin" = {
        url = "https://github.com/axllent/mailpit/releases/download/v1.30.2/mailpit-darwin-arm64.tar.gz";
        sha256 = "05b92a4b804c34b0f6e665a482a1141be64256f500ecf23a204c2084a27a248b";
      };
    };
  };

  # OpenSearch, one entry per major line, keyed by major ("2", "3") and
  # built side by side like mysqlVersions: flake.nix fans this out into
  # opensearchVariants, all published under one sections/tool/opensearch
  # section. 2.19.5 is the 2.x LTS patch pinned 2026-05-14; 3.10.1 is the
  # current 3.x (2026-11-24) — Mage-OS 4.0 is tested against OpenSearch 3
  # (mage-os/github-actions supported-version). Both need JDK 21+.
  #
  # Each line is a single platform-agnostic source: upstream's stable
  # **min** (core-only) release tarball. opensearch.nix wires our standalone Temurin
  # (tools/jdk/) in at install/jdk/ on both linux and darwin — the
  # bundled-JDK shape is identical across platforms.
  #
  # Why a single URL works for both platforms: OpenSearch min is 100%
  # platform-agnostic JVM bytecode (audited 2026-05-14). bin/ contains
  # only Bourne-shell launchers, zero ELF/Mach-O binaries ship outside
  # jdk/, and none of the 127 JAR files carry embedded native libs
  # (.so / .dylib / .jnilib). The OpenSearch core itself has no
  # platform-specific bits; upstream's per-platform tarballs only differ
  # in which JDK they bundle, and we always supply our own JDK. Picking
  # the Linux x64 release URL is arbitrary — same JARs ship to darwin.
  #
  # The releases/core/ path is stable + immutable (vs the snapshots/core/
  # path which moves forward when newer builds land). We don't have to
  # depend on a "-latest" alias.
  #
  # Users who want plugins (security, observability, alerting, sql, …)
  # install them with `opensearch-plugin install <name>` from the
  # OpenSearch plugin index. This matches bougie's dev-focused scope.
  #
  # OpenSearch publishes sha512 sidecars but not sha256 — we use sha512
  # here (fetchurl accepts either).
  #
  # `plugins`: the OpenSearch plugins shipped by default in the tarball.
  # The Nix sandbox has no network access, so we can't run
  # `opensearch-plugin install` at build time — instead we pre-fetch
  # the plugin ZIPs as fixed-output derivations and extract them into
  # install/plugins/<name>/ in tools/opensearch/opensearch.nix.
  #
  # The plugin version MUST match the OpenSearch version exactly —
  # OpenSearch refuses to load a plugin whose `opensearch.version` in
  # its plugin-descriptor.properties doesn't match the running core.
  # Bumping a line's version requires bumping its plugin versions in
  # lockstep.
  #
  # Plugin selection criteria: pick plugins that
  #   (1) are useful to a meaningful fraction of dev users,
  #   (2) are pure-JVM (plus their JAR-internal native libs, if any —
  #       these load lazily via JNI's classpath fallback, so still
  #       cross-platform),
  #   (3) don't require external configuration to start safely.
  #
  # analysis-icu: Lucene's ICU integration. Provides Unicode-aware
  #   tokenizers, normalizers, folders, collation. Standard pick for
  #   any non-English text search. Pure JVM (Lucene ICU is bytecode-
  #   only at runtime; the ICU C library isn't called).
  # analysis-phonetic: Soundex / Metaphone / Caverphone / etc.
  #   Common for name search ("find users named 'Smith' OR 'Smyth'").
  #   Pure JVM.
  opensearchVersions = {
    "2" = {
      url = "https://artifacts.opensearch.org/releases/core/opensearch/2.19.8/opensearch-min-2.19.8-linux-x64.tar.gz";
      sha512 = "7e86a194c4b3c50c39cf0aded261516e30ee610124496d8c110feafe12b4fdacc702d8fb39ce90d082c5fecdcb98e3b0906a4d93731adc2e5b605ae1a2685e7b";
      version = "2.19.8";
      plugins = {
        analysis-icu = {
          url = "https://artifacts.opensearch.org/releases/plugins/analysis-icu/2.19.8/analysis-icu-2.19.8.zip";
          sha512 = "7562cd29b74345abe559fb39ca9949d187c7f8d5f9999f49c7ff53dc59d6b963475ca7e2ae605c0c413c9e045309bdb574fdef522c4dfe8daf23a034dc0f9c1e";
          version = "2.19.8";
        };
        analysis-phonetic = {
          url = "https://artifacts.opensearch.org/releases/plugins/analysis-phonetic/2.19.8/analysis-phonetic-2.19.8.zip";
          sha512 = "7e04b4e522c9c7b59e0402f511a4746b329254e851d75047c4d5857fc91a995654198525488bd9c8d7249eff6500d4dffcb1bf5b5c9635d075c4bd489945cbca";
          version = "2.19.8";
        };
      };
    };
    "3" = {
      url = "https://artifacts.opensearch.org/releases/core/opensearch/3.10.1/opensearch-min-3.10.1-linux-x64.tar.gz";
      sha512 = "c9d0864196d1f88f13c9aa57629ee01da3c5f5204d6fde6ba6028ca5b1846fa3bbe9c8c671836bec6d73e0d1080454cb72383e3f8106156e5da5bf7578175105";
      version = "3.10.1";
      plugins = {
        analysis-icu = {
          url = "https://artifacts.opensearch.org/releases/plugins/analysis-icu/3.10.1/analysis-icu-3.10.1.zip";
          sha512 = "7075264902514584b70e2d60efc00193972d93554b6d057b56ee5d4709ff561a62f0382ddb62f59d2c81fcaedd3f8b18539b1c841656628c9d6ca7ecdbf98160";
          version = "3.10.1";
        };
        analysis-phonetic = {
          url = "https://artifacts.opensearch.org/releases/plugins/analysis-phonetic/3.10.1/analysis-phonetic-3.10.1.zip";
          sha512 = "01d2d739ecf0353a4a0ad671fa04507633e157957b25d4a39b020c6db5e9a9d2886d9b87678d308c68f9860389ebfdf34784a7fc6c010164c51637e58e1426d5";
          version = "3.10.1";
        };
      };
    };
  };
}
