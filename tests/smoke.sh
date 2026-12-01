#!/bin/sh
# Run inside a distro container against /php (mounted, read-only).
# POSIX sh on purpose — Alpine's /bin/sh is busybox ash, not bash.
#
# Exits 0 on success, non-zero on the first failed gate. Each gate prints a
# one-line PASS/FAIL so the orchestrator's logs make the failure obvious.

set -eu

PHP=/php/bin/php

emit() { printf '[smoke] %s\n' "$*"; }
die()  { printf '[smoke] FAIL: %s\n' "$*" >&2; exit 1; }

# 0. Distro fingerprint — useful in failure logs.
emit "uname: $(uname -srm)"
if [ -r /etc/os-release ]; then
    # shellcheck disable=SC1091
    . /etc/os-release
    emit "distro: ${PRETTY_NAME:-${NAME:-unknown}}"
fi
# ldd --version's first line carries the libc flavour and version.
if command -v ldd >/dev/null 2>&1; then
    emit "ldd: $(ldd --version 2>&1 | head -n1)"
fi

# 1. The interpreter must exist. This is the single biggest reason the
#    tarball can fail on a host (NixOS, musl distros).
if [ ! -e /lib64/ld-linux-x86-64.so.2 ]; then
    die "/lib64/ld-linux-x86-64.so.2 missing — host has no glibc loader at the expected path"
fi

# 2. php -v must succeed.
emit "php -v"
"$PHP" -v || die "php -v failed"

# 2b. Running a script file must shut down cleanly. `php -v` skips the
#     request lifecycle and so doesn't exercise zend_deactivate /
#     zend_ini_deactivate; only a real script invocation does. A regression
#     in the extension_dir relocation patch (or anything else that mutates
#     INI at MINIT) shows up here as exit 139 on an otherwise trivial run.
emit "request shutdown clean"
script=$(mktemp /tmp/php-smoke-XXXX.php)
printf '<?php echo "ok\\n";\n' > "$script"
out=$("$PHP" "$script" 2>&1); rc=$?
rm -f "$script"
[ "$rc" -eq 0 ] || die "php script.php exited rc=$rc (139 = zend_ini_deactivate segfault); output: $out"
[ "$out" = "ok" ] || die "php script.php produced unexpected output: $out"

# 3. php -m must list the Debian-faithful static set that the bare
#    interpreter ships with. The interpreter tarball contains ZERO .so
#    files — every loadable
#    extension travels via its own per-ext tarball. The set below is the
#    intersection of modules statically linked into bin/php across every
#    supported PHP minor (8.1–8.6); 8.2+ also has random, and PHP 8.5+
#    statically builds opcache + ships lexbor/uri. Those version-specific
#    members are not asserted here.
emit "php -m"
modules=$("$PHP" -m) || die "php -m failed"
printf '%s\n' "$modules"
for ext in Core date filter hash json libxml openssl pcntl pcre \
           Reflection session sodium SPL standard zlib; do
    printf '%s\n' "$modules" | grep -qx "$ext" || \
        printf '%s\n' "$modules" | grep -qix "$ext" || \
        die "expected static module '$ext' not loaded"
done
# Forbidden: nothing that was moved to per-ext should appear in the bare
# interpreter's `php -m`. If something does, a configure flag flip got
# reverted upstream.
for ext in ctype dom fileinfo iconv mbstring intl curl gd PDO Phar \
           posix readline SimpleXML tokenizer xml xmlreader xmlwriter \
           mysqli mysqlnd sqlite3 ffi; do
    if printf '%s\n' "$modules" | grep -qx "$ext"; then
        die "ext '$ext' is in the bare interpreter — should ship as per-ext only"
    fi
done

# 4. xdebug must dlopen and report its version. This is the central use
#    case the project exists for — static-php-cli can't do this.
#
#    Phase 3: xdebug ships as a separate per-extension tarball, not inside
#    the interpreter tarball. The smoke test accepts both layouts:
#      (a) xdebug.so present in extension_dir → loaded, version verified.
#      (b) xdebug.so absent (interpreter-only smoke run) → gate skipped with
#          a notice. The per-extension tarball smoke test covers (b) separately.
#
#    XDEBUG_SO can be set by the caller to an explicit path for layout (b)
#    test scenarios, e.g. XDEBUG_SO=/xdebug-ext/lib/extensions/.../xdebug.so
emit "xdebug load"
ext_dir=$("$PHP" -r 'echo ini_get("extension_dir");' 2>/dev/null)
_xdebug_so="${XDEBUG_SO:-$ext_dir/xdebug.so}"
if [ -f "$_xdebug_so" ]; then
    out=$("$PHP" -dzend_extension="$_xdebug_so" \
                  -r 'echo "xdebug=", phpversion("xdebug"), "\n";') \
        || die "xdebug load failed"
    printf '%s\n' "$out"
    case "$out" in xdebug=*) : ;; *) die "xdebug did not report a version: $out" ;; esac
else
    emit "NOTICE: xdebug.so not found at $_xdebug_so — interpreter-only smoke run, skipping xdebug dlopen gate"
    emit "NOTICE: run with XDEBUG_SO=<path> or extract the per-extension tarball alongside /php to test xdebug"
fi

# 4c. imagick must dlopen + version-check when the per-ext tarball has
#     been installed. After the Debian-aligned split (REFACTOR_DEBIAN_
#     ALIGNED.md), imagick.so is NEVER in the interpreter tarball — it
#     ships only via its per-ext tarball. The gate skips with a NOTICE
#     when imagick.so is absent (interpreter-only smoke run); set
#     IMAGICK_SO=<path> for explicit testing of the per-ext layout.
emit "imagick load"
_imagick_so="${IMAGICK_SO:-$ext_dir/imagick.so}"
if [ -f "$_imagick_so" ]; then
    out=$("$PHP" -dextension="$_imagick_so" \
                  -r 'echo "imagick=", phpversion("imagick"), "\n";') \
        || die "imagick load failed"
    printf '%s\n' "$out"
    case "$out" in imagick=*) : ;; *) die "imagick did not report a version: $out" ;; esac
else
    emit "NOTICE: imagick.so not found at $_imagick_so — skipping imagick dlopen gate (per-ext tarball not extracted)"
fi

# 4c'. redis is built with the zstd + lz4 compressors. Under -n (hermetic),
#      each is round-tripped through _compress / _uncompress, which needs
#      no server and exercises the bundled libzstd / liblz4 at runtime.
#      Skips with a NOTICE when redis.so is absent; set REDIS_SO to test an
#      explicit path.
emit "redis load"
_redis_so="${REDIS_SO:-$ext_dir/redis.so}"
if [ -f "$_redis_so" ]; then
    out=$("$PHP" -n -dextension="$_redis_so" -r '
        $r = new Redis();
        $ok = true;
        foreach ([Redis::COMPRESSION_ZSTD, Redis::COMPRESSION_LZ4] as $c) {
            $r->setOption(Redis::OPT_COMPRESSION, $c);
            $ok = $ok && $r->_uncompress($r->_compress(str_repeat("x", 4096))) === str_repeat("x", 4096);
        }
        echo $ok ? "redis=ok\n" : "redis=roundtrip-failed\n";') \
        || die "redis load failed"
    printf '%s\n' "$out"
    [ "$out" = "redis=ok" ] || die "redis zstd/lz4 round-trip failed: $out"
else
    emit "NOTICE: redis.so not found at $_redis_so — skipping redis gate (per-ext tarball not extracted)"
fi

# 4d. spx (php-spx profiler) must dlopen + version-check when its per-ext
#     tarball has been installed. Like imagick, spx.so is NEVER in the
#     interpreter tarball — it ships only via its per-ext tarball. spx is a
#     regular `extension=` module (NOT a zend_extension), so it loads via
#     -dextension, not -dzend_extension. The gate skips with a NOTICE when
#     spx.so is absent; set SPX_SO=<path> for explicit per-ext layout testing.
emit "spx load"
_spx_so="${SPX_SO:-$ext_dir/spx.so}"
if [ -f "$_spx_so" ]; then
    out=$("$PHP" -dextension="$_spx_so" \
                  -r 'echo "spx=", phpversion("spx"), "\n";') \
        || die "spx load failed"
    printf '%s\n' "$out"
    case "$out" in spx=*) : ;; *) die "spx did not report a version: $out" ;; esac

    # Web-UI relocation: when the per-ext tarball is extracted with its
    # share/php-spx/assets/web-ui tree adjacent to the .so, spx must default
    # spx.http_ui_assets_dir to those bundled assets with NO php.ini change —
    # resolved relative to the .so itself (dladdr), so the HTTP flame-graph UI
    # works wherever the tarball was unpacked. Gated on the assets actually
    # being present (the bare $ext_dir/spx.so layout has none → NOTICE).
    _spx_assets="$(CDPATH= cd -- "$(dirname "$_spx_so")/../../../share/php-spx/assets/web-ui" 2>/dev/null && pwd)"
    if [ -n "$_spx_assets" ] && [ -f "$_spx_assets/index.html" ]; then
        ui=$("$PHP" -dextension="$_spx_so" \
                     -r 'echo ini_get("spx.http_ui_assets_dir");') \
            || die "spx web-ui assets-dir query failed"
        [ "$ui" = "$_spx_assets" ] \
            || die "spx.http_ui_assets_dir did not relocate to the bundled assets: got '$ui', want '$_spx_assets'"
        [ -f "$ui/index.html" ] \
            || die "spx web-ui index.html missing under relocated assets dir $ui"
        emit "spx web-ui assets relocate OK ($ui)"
    else
        emit "NOTICE: spx web-ui assets not adjacent to $_spx_so — skipping web-ui relocation gate"
    fi
else
    emit "NOTICE: spx.so not found at $_spx_so — skipping spx dlopen gate (per-ext tarball not extracted)"
fi

# 4e. ReactPHP event-loop backends. Three per-ext tarballs stand behind
#     React\EventLoop's non-default loops: uv → ExtUvLoop, ev → ExtEvLoop,
#     event → ExtEventLoop. Each gate skips with a NOTICE when its .so
#     isn't extracted alongside /php; set UV_SO / EV_SO / EVENT_SO to test
#     an explicit path.
#
#     ev.so and event.so both reference `socket_ce`, a *data* symbol
#     exported by sockets.so, and PHP dlopens with RTLD_LAZY|RTLD_GLOBAL —
#     which defers function relocations but binds data ones eagerly. So
#     those two load only with sockets.so already loaded, which is why
#     their conf.d fragments ship at prefix 40 (after 20-sockets.ini).
#     These gates pin that contract: sockets is loaded explicitly, and
#     each extension is asserted to publish the symbol ReactPHP's Factory
#     probes for when it picks a loop.
emit "reactphp event-loop backends"
_sockets_so="${SOCKETS_SO:-$ext_dir/sockets.so}"

# Every probe below runs under -n. These three DO ship auto-loading conf.d
# fragments, so without -n the fragment loads the extension first and the
# explicit -dextension= is a "Module already loaded" warning that lands in
# $out. -n also makes each gate hermetic: it proves the .so loads given
# exactly its stated prerequisites and nothing else, which is what makes
# the sockets pairing above a real assertion rather than an artifact of
# conf.d ordering. extension_dir still resolves — the relocation patch
# computes it from /proc/self/exe at startup, not from php.ini — and the
# paths passed here are absolute regardless.

# uv needs no such pairing — upstream declares socket_ce weak and fills it
# with DL_FETCH_SYMBOL at MINIT, so uv.so must load entirely on its own.
# Loading it bare here is the assertion.
_uv_so="${UV_SO:-$ext_dir/uv.so}"
if [ -f "$_uv_so" ]; then
    out=$("$PHP" -n -dextension="$_uv_so" \
                  -r 'echo function_exists("uv_loop_new") ? "uv=ok\n" : "uv=missing\n";') \
        || die "uv load failed"
    printf '%s\n' "$out"
    [ "$out" = "uv=ok" ] || die "uv did not register uv_loop_new(): $out"
else
    emit "NOTICE: uv.so not found at $_uv_so — skipping ExtUvLoop gate"
fi

_ev_so="${EV_SO:-$ext_dir/ev.so}"
if [ -f "$_ev_so" ] && [ -f "$_sockets_so" ]; then
    out=$("$PHP" -n -dextension="$_sockets_so" -dextension="$_ev_so" \
                  -r 'echo class_exists("EvLoop") ? "ev=ok\n" : "ev=missing\n";') \
        || die "ev load failed (sockets.so must load first — see the note above)"
    printf '%s\n' "$out"
    [ "$out" = "ev=ok" ] || die "ev did not register the EvLoop class: $out"
elif [ -f "$_ev_so" ]; then
    emit "NOTICE: sockets.so not found at $_sockets_so — skipping ExtEvLoop gate (ev.so cannot load without it)"
else
    emit "NOTICE: ev.so not found at $_ev_so — skipping ExtEvLoop gate"
fi

_event_so="${EVENT_SO:-$ext_dir/event.so}"
if [ -f "$_event_so" ] && [ -f "$_sockets_so" ]; then
    out=$("$PHP" -n -dextension="$_sockets_so" -dextension="$_event_so" \
                  -r 'echo class_exists("EventBase") ? "event=ok\n" : "event=missing\n";') \
        || die "event load failed (sockets.so must load first — see the note above)"
    printf '%s\n' "$out"
    [ "$out" = "event=ok" ] || die "event did not register the EventBase class: $out"
elif [ -f "$_event_so" ]; then
    emit "NOTICE: sockets.so not found at $_sockets_so — skipping ExtEventLoop gate (event.so cannot load without it)"
else
    emit "NOTICE: event.so not found at $_event_so — skipping ExtEventLoop gate"
fi

# 4i. amqp (RabbitMQ client, bundled librabbitmq). `--ri amqp` prints
#     the extension's MINFO, which calls librabbitmq's amqp_version() —
#     with RTLD_LAZY that is the call that proves the librabbitmq store
#     path resolves through amqp.so's RPATH, not just that amqp.so
#     dlopened. No broker is contacted. Runs under -n for the same reason
#     as the event-loop gates above.
emit "amqp"
_amqp_so="${AMQP_SO:-$ext_dir/amqp.so}"
if [ -f "$_amqp_so" ]; then
    out=$("$PHP" -n -dextension="$_amqp_so" --ri amqp) || die "amqp load failed"
    printf '%s\n' "$out" | grep -i 'version'
    printf '%s\n' "$out" | grep -q '^librabbitmq version => [0-9]' \
        || die "amqp did not report a librabbitmq version: $out"
else
    emit "NOTICE: amqp.so not found at $_amqp_so — skipping amqp gate"
fi

# 4f. Observability pair: excimer (sampling profiler) and opentelemetry
#     (zend_observer bridge). Both are regular `extension=` modules with no
#     bundled C-lib, so a bare -dextension= load is the whole contract.
#     Each gate skips with a NOTICE when its .so isn't extracted alongside
#     /php; set EXCIMER_SO / OPENTELEMETRY_SO for an explicit path.
#
#     -n for the same reason as 4e: both ship auto-loading conf.d
#     fragments, so without it the explicit -dextension= double-loads.
#     opentelemetry's fragment is 50- rather than 20- so that its
#     check_conflicts() scan of the module registry can actually see the
#     other extensions; the ordering assertion for that is gate 4g.
emit "observability extensions"

_excimer_so="${EXCIMER_SO:-$ext_dir/excimer.so}"
if [ -f "$_excimer_so" ]; then
    # ExcimerProfiler must exist: profiling backends feature-detect on the
    # class and silently disable themselves when it is missing.
    out=$("$PHP" -n -dextension="$_excimer_so" \
                  -r 'echo class_exists("ExcimerProfiler") ? "excimer=ok\n" : "excimer=missing\n";') \
        || die "excimer load failed"
    printf '%s\n' "$out"
    [ "$out" = "excimer=ok" ] || die "excimer did not register ExcimerProfiler: $out"
else
    emit "NOTICE: excimer.so not found at $_excimer_so — skipping excimer gate"
fi

# parallel only exists for thread-safe PHP, so this gate skips on every NTS
# tarball. Loading is not enough of a contract here: run a closure on a
# second thread and read its result back through the Future.
_parallel_so="${PARALLEL_SO:-$ext_dir/parallel.so}"
if [ -f "$_parallel_so" ]; then
    out=$("$PHP" -n -dextension="$_parallel_so" \
                  -r '$f = (new parallel\Runtime())->run(function (int $n) { return $n * 2; }, [21]); echo "parallel=", $f->value(), "\n";') \
        || die "parallel load failed"
    printf '%s\n' "$out"
    [ "$out" = "parallel=42" ] || die "parallel did not run a task on a thread: $out"
else
    emit "NOTICE: parallel.so not found at $_parallel_so — skipping parallel gate"
fi

_otel_so="${OPENTELEMETRY_SO:-$ext_dir/opentelemetry.so}"
if [ -f "$_otel_so" ]; then
    # The hook() function is the entire userland surface — the
    # open-telemetry/* packages call it to register auto-instrumentation,
    # and without it they degrade to manual instrumentation only.
    out=$("$PHP" -n -dextension="$_otel_so" \
                  -r 'echo function_exists("OpenTelemetry\\Instrumentation\\hook") ? "otel=ok\n" : "otel=missing\n";') \
        || die "opentelemetry load failed"
    printf '%s\n' "$out"
    [ "$out" = "otel=ok" ] || die "opentelemetry did not register hook(): $out"
else
    emit "NOTICE: opentelemetry.so not found at $_otel_so — skipping opentelemetry gate"
fi

# 4f2. Compression: zstd / lz4 / lzf / snappy. Each vendors its compressor
#      (snappy's is C++, with libstdc++ linked statically), so a
#      bare -dextension= load plus a round-trip is the whole contract. The
#      function names are the ones cache-backend-redis (Magento's redis
#      cache and session backend) probes with function_exists(); lzf
#      decompresses with lzf_decompress, not *_uncompress. Each gate skips
#      with a NOTICE when its .so isn't present; set ZSTD_SO / LZ4_SO /
#      LZF_SO / SNAPPY_SO / BROTLI_SO for an explicit path. brotli
#      also vendors its library (libbrotli, C).
emit "compression extensions"

for _c in zstd:zstd_compress:zstd_uncompress \
          lz4:lz4_compress:lz4_uncompress \
          lzf:lzf_compress:lzf_decompress \
          snappy:snappy_compress:snappy_uncompress \
          brotli:brotli_compress:brotli_uncompress; do
    _name=${_c%%:*}
    _fns=${_c#*:}
    _comp=${_fns%%:*}
    _decomp=${_fns#*:}
    # POSIX sh has no ${!var}; $_var comes from the fixed list above.
    _var="$(printf '%s' "$_name" | tr '[:lower:]' '[:upper:]')_SO"
    eval "_so=\${$_var:-}"
    [ -n "$_so" ] || _so="$ext_dir/$_name.so"
    if [ -f "$_so" ]; then
        out=$("$PHP" -n -dextension="$_so" -r '
                  [, $name, $comp, $decomp] = $argv;
                  $d = str_repeat("magento cache entry ", 4096);
                  echo $decomp($comp($d)) === $d ? "$name=ok\n" : "$name=mismatch\n";
              ' "$_name" "$_comp" "$_decomp") \
            || die "$_name load failed"
        printf '%s\n' "$out"
        [ "$out" = "$_name=ok" ] || die "$_name round-trip failed: $out"
    else
        emit "NOTICE: $_name.so not found at $_so — skipping $_name gate"
    fi
done

# 4h. ssh2 (libssh2 bindings) must dlopen and register its stream
#     wrappers. A bare load proves the libssh2 -> openssl/zlib RPATH chain
#     resolves; the ssh2.sftp wrapper is what most consumers actually use.
#     -n for the same double-load reason as 4e. Set SSH2_SO to override.
emit "ssh2 extension"
_ssh2_so="${SSH2_SO:-$ext_dir/ssh2.so}"
if [ -f "$_ssh2_so" ]; then
    out=$("$PHP" -n -dextension="$_ssh2_so" \
                  -r 'echo function_exists("ssh2_connect") && in_array("ssh2.sftp", stream_get_wrappers(), true) ? "ssh2=ok\n" : "ssh2=missing\n";') \
        || die "ssh2 load failed"
    printf '%s\n' "$out"
    [ "$out" = "ssh2=ok" ] || die "ssh2 did not register ssh2_connect / ssh2.sftp://: $out"
else
    emit "NOTICE: ssh2.so not found at $_ssh2_so — skipping ssh2 gate"
fi

# 4i. mongodb must dlopen and encode BSON. A bare load proves the
#     openssl / zlib / libzstd RPATH chain resolves; the BSON round-trip
#     exercises the compiled-in libbson. -n for the same double-load
#     reason as 4e. Set MONGODB_SO to override.
emit "mongodb extension"
_mongodb_so="${MONGODB_SO:-$ext_dir/mongodb.so}"
if [ -f "$_mongodb_so" ]; then
    out=$("$PHP" -n -dextension="$_mongodb_so" \
                  -r 'echo MongoDB\BSON\Document::fromJSON("{\"a\":1}")->get("a") === 1 && class_exists("MongoDB\Driver\Manager") ? "mongodb=ok\n" : "mongodb=broken\n";') \
        || die "mongodb load failed"
    printf '%s\n' "$out"
    [ "$out" = "mongodb=ok" ] || die "mongodb BSON round-trip failed: $out"
else
    emit "NOTICE: mongodb.so not found at $_mongodb_so — skipping mongodb gate"
fi

# 4j. yaml / uuid / ds / mailparse / xhprof: each must dlopen and do one
#     real operation, which for yaml and uuid exercises the bundled libyaml
#     and libuuid through the RPATH chain. Each skips with a NOTICE when its
#     .so isn't present; set YAML_SO / UUID_SO / DS_SO / MAILPARSE_SO /
#     XHPROF_SO for an explicit path.
emit "yaml / uuid / ds / mailparse / xhprof extensions"
for _name in yaml uuid ds mailparse xhprof; do
    _var="$(printf '%s' "$_name" | tr '[:lower:]' '[:upper:]')_SO"
    eval "_so=\${$_var:-}"
    [ -n "$_so" ] || _so="$ext_dir/$_name.so"
    if [ ! -f "$_so" ]; then
        emit "NOTICE: $_name.so not found at $_so — skipping $_name gate"
        continue
    fi
    case "$_name" in
        yaml)      _code='echo yaml_parse(yaml_emit(["a" => [1, 2]])) === ["a" => [1, 2]] ? "ok" : "broken";' ;;
        uuid)      _code='$u = uuid_create(UUID_TYPE_RANDOM); echo uuid_is_valid($u) && uuid_type($u) === UUID_TYPE_RANDOM ? "ok" : "broken";' ;;
        ds)        _code='$v = new Ds\Vector([3, 1, 2]); $v->sort(); echo $v->toArray() === [1, 2, 3] ? "ok" : "broken";' ;;
        mailparse) _code='$m = mailparse_msg_create(); mailparse_msg_parse($m, "Subject: hi\r\nContent-Type: text/plain\r\n\r\nbody\r\n"); $d = mailparse_msg_get_part_data($m); echo ($d["headers"]["subject"] ?? null) === "hi" ? "ok" : "broken";' ;;
        xhprof)    _code='xhprof_enable(); strlen("x"); $p = xhprof_disable(); echo is_array($p) && $p !== [] ? "ok" : "broken";' ;;
    esac
    out=$("$PHP" -n -dextension="$_so" -r "$_code") || die "$_name load failed"
    printf '%s=%s\n' "$_name" "$out"
    [ "$out" = "ok" ] || die "$_name check failed: $out"
done

# 4k. Built-in extensions with newly bundled libraries: gd's AVIF codec
#     (libavif + libaom), ldap (OpenLDAP client libs, TLS via the bundled
#     openssl) and gettext (libc on Linux, bundled GNU libintl on macOS).
#     AVIF is a full encode/decode round trip: a gd.so whose libavif lost
#     its codec still reports "AVIF Support" but fails to encode. ldap
#     needs no server: ldap_connect() only parses the URI, and
#     LDAP_OPT_X_TLS_PACKAGE answers only when libldap has TLS compiled in.
emit "gd AVIF / ldap / gettext"
if [ -f "$ext_dir/gd.so" ]; then
    out=$("$PHP" -n -dextension="$ext_dir/gd.so" -r '
              $im = imagecreatetruecolor(16, 16);
              imagefill($im, 0, 0, imagecolorallocate($im, 200, 30, 30));
              ob_start(); imageavif($im, null, 60, 10); $avif = ob_get_clean();
              $back = $avif === "" ? false : imagecreatefromstring($avif);
              echo $back && imagesx($back) === 16 ? "ok" : "broken";') \
        || die "gd AVIF check failed to run"
    printf 'gd-avif=%s\n' "$out"
    [ "$out" = "ok" ] || die "gd AVIF round-trip failed: $out"
else
    emit "NOTICE: gd.so not found — skipping AVIF gate"
fi
if [ -f "$ext_dir/ldap.so" ]; then
    out=$("$PHP" -n -dextension="$ext_dir/ldap.so" -r '
              $c = ldap_connect("ldaps://ldap.invalid:636");
              echo $c !== false && ldap_get_option($c, LDAP_OPT_X_TLS_PACKAGE, $pkg) && $pkg === "OpenSSL" ? "ok" : "broken";') \
        || die "ldap load failed"
    printf 'ldap=%s\n' "$out"
    [ "$out" = "ok" ] || die "ldap check failed: $out"
else
    emit "NOTICE: ldap.so not found — skipping ldap gate"
fi
if [ -f "$ext_dir/gettext.so" ]; then
    out=$("$PHP" -n -dextension="$ext_dir/gettext.so" -r '
              textdomain("smoke");
              echo textdomain(null) === "smoke" && _("untranslated") === "untranslated" ? "ok" : "broken";') \
        || die "gettext load failed"
    printf 'gettext=%s\n' "$out"
    [ "$out" = "ok" ] || die "gettext check failed: $out"
else
    emit "NOTICE: gettext.so not found — skipping gettext gate"
fi

# 4g. conf.d load order: opentelemetry must come last.
#     PHP parses conf.d in filename order, and opentelemetry's
#     check_conflicts() inspects the live module registry at MINIT — it can
#     only see extensions that already registered. That is why its fragment
#     ships as 50-opentelemetry.ini rather than the default 20-. Anything
#     sorting after it would be invisible to the conflicts check, so this
#     gate fails if a later fragment ever appears. Only meaningful once
#     per-ext tarballs have actually been extracted over /php.
if [ -f /php/etc/php/conf.d/50-opentelemetry.ini ]; then
    emit "conf.d order: opentelemetry loads last"
    last=$(ls /php/etc/php/conf.d/ | sort | tail -n1)
    [ "$last" = "50-opentelemetry.ini" ] || \
        die "50-opentelemetry.ini must sort last in conf.d so check_conflicts() sees every other module; '$last' sorts after it"
    emit "conf.d order OK (last = $last)"
fi

# 4h. memcached: links bundled libmemcached (C++, static libstdc++ on
#     Linux), so a bare load proves that store path resolves. The session
#     handler is asserted too, since it is the main reason anyone
#     installs it: the memcached.sess_* INI entries only exist under
#     --enable-memcached-session.
#     -n for the same reason as 4e. Set MEMCACHED_SO for an explicit path.
emit "memcached extension"
_memcached_so="${MEMCACHED_SO:-$ext_dir/memcached.so}"
if [ -f "$_memcached_so" ]; then
    out=$("$PHP" -n -dextension="$_memcached_so" \
                  -r '$h = (new ReflectionExtension("memcached"))->getINIEntries();
                      echo class_exists("Memcached") && array_key_exists("memcached.sess_prefix", $h) ? "memcached=ok\n" : "memcached=missing\n";') \
        || die "memcached load failed"
    printf '%s\n' "$out"
    [ "$out" = "memcached=ok" ] || die "memcached did not register Memcached + its session handler: $out"
else
    emit "NOTICE: memcached.so not found at $_memcached_so — skipping memcached gate"
fi

# 4b. opcache (zend_extension): on PHP 8.5+ it's built statically into
#     bin/php and registers automatically. On 8.1–8.4 opcache.so ships
#     only as a per-ext tarball, so the bare interpreter has no opcache
#     loaded. Detect the layout: if opcache.so is present in extension_dir
#     (per-ext extracted alongside /php), load it explicitly via
#     -dzend_extension and verify. If absent, skip if-and-only-if PHP < 8.5;
#     fail if 8.5+ (where opcache is supposed to be static).
emit "opcache load"
php_major_minor=$("$PHP" -r 'echo PHP_MAJOR_VERSION, ".", PHP_MINOR_VERSION;')
ext_dir=$("$PHP" -r 'echo ini_get("extension_dir");' 2>/dev/null)
_opcache_so="${OPCACHE_SO:-$ext_dir/opcache.so}"
if [ -f "$_opcache_so" ]; then
    out=$("$PHP" -dzend_extension="$_opcache_so" \
                  -r 'echo extension_loaded("Zend OPcache") ? "opcache=ok\n" : "opcache=missing\n";') \
        || die "opcache load failed"
elif [ "$php_major_minor" = "8.5" ] || [ "$php_major_minor" \> "8.5" ]; then
    # 8.5+: opcache is static-built; should be loaded without any -d flag.
    out=$("$PHP" -r 'echo extension_loaded("Zend OPcache") ? "opcache=ok\n" : "opcache=missing\n";') \
        || die "opcache load failed"
else
    emit "NOTICE: opcache.so not found at $_opcache_so on PHP $php_major_minor — skipping (per-ext tarball not extracted)"
    out="opcache=ok"
fi
printf '%s\n' "$out"
case "$out" in opcache=ok) : ;; *) die "opcache did not register: $out" ;; esac

# 5. libxml is built static into bin/php — exercise the bundled libxml2
#    store path through PHP's procedural libxml_* functions (no dom.so
#    needed; dom is a per-ext now and not loaded by default). If dom.so
#    is extracted alongside /php, additionally verify a DOMDocument
#    roundtrip; otherwise the static probe is sufficient.
emit "libxml (static)"
out=$("$PHP" -r '
    libxml_use_internal_errors(true);
    libxml_clear_errors();
    if (libxml_use_internal_errors() !== true) { echo "fail-flag\n"; exit; }
    if (libxml_get_errors() !== []) { echo "fail-clear\n"; exit; }
    echo "ok\n";
') || die "libxml static probe failed"
printf '%s\n' "$out"
[ "$out" = "ok" ] || die "libxml static probe got '$out'"

_dom_so="${DOM_SO:-$ext_dir/dom.so}"
if [ -f "$_dom_so" ]; then
    emit "dom + libxml2 roundtrip (per-ext extracted)"
    out=$("$PHP" -dextension="$_dom_so" -r '
        $d = new DOMDocument();
        $d->loadXML("<r><n>hi</n></r>");
        $xp = new DOMXPath($d);
        echo $xp->query("/r/n")->item(0)->textContent, "\n";
    ') || die "dom roundtrip failed"
    printf '%s\n' "$out"
    [ "$out" = "hi" ] || die "dom roundtrip got '$out', expected 'hi'"
fi

# 6. openssl must complete a real handshake-equivalent op (not just load).
emit "openssl + hash"
out=$("$PHP" -r 'echo bin2hex(openssl_random_pseudo_bytes(8)), " ",
    hash("sha256", "abc"), "\n";') || die "openssl op failed"
printf '%s\n' "$out"

# 6b. sodium (libsodium) keypair + signature roundtrip — exercises the
#     bundled libsodium and confirms ext/sodium loads correctly.
emit "sodium signature roundtrip"
out=$("$PHP" -r '
    $kp = sodium_crypto_sign_keypair();
    $sig = sodium_crypto_sign_detached("msg",
        sodium_crypto_sign_secretkey($kp));
    echo sodium_crypto_sign_verify_detached($sig, "msg",
        sodium_crypto_sign_publickey($kp)) ? "ok\n" : "fail\n";
') || die "sodium op failed"
printf '%s\n' "$out"
[ "$out" = "ok" ] || die "sodium roundtrip did not verify: $out"

# 7. Relocation: extension_dir is computed from /proc/self/exe at runtime,
#    so it should track wherever bin/php currently lives. The mount point
#    is /php here.
emit "relocation: extension_dir tracks /proc/self/exe"
ext_dir=$("$PHP" -r 'echo ini_get("extension_dir");') \
    || die "ini_get(extension_dir) failed"
emit "extension_dir=$ext_dir"
case "$ext_dir" in
    /php/lib/extensions/*) : ;;
    *) die "extension_dir=$ext_dir did not resolve under /php" ;;
esac

# 8. V2 store layout: bundled C-library deps live under store/ not lib/.
#    Confirm store/ exists and has at least the openssl and zlib dirs.
emit "store layout: store/ contains content-addressed dep dirs"
[ -d /php/store ] || die "store/ directory missing (V2 layout)"
[ -d /php/store/openssl-3.5.6-wxm1p9wc ] || \
    ls /php/store/ | grep -q '^openssl-' || \
    die "no openssl store path found under store/"
[ -d /php/store/zlib-1.3.1-xr8a5w5j ] || \
    ls /php/store/ | grep -q '^zlib-' || \
    die "no zlib store path found under store/"
emit "store/ contains $(ls /php/store/ | wc -l) dep dirs"

emit "ALL GATES PASSED"
