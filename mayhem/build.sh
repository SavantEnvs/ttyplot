#!/usr/bin/env bash
#
# mayhem/build.sh — build ttyplot's fuzz targets and its test binary into mayhem/bin/.
#
# ttyplot is a single file (ttyplot.c) linked against ncursesw; its untrusted input is the
# number stream on stdin. The fuzz targets are the REAL program, compiled with afl-clang-fast
# (so Mayhem gets edge coverage) plus ASan+UBSan, with stdin as the input:
#   bin/ttyplot-fuzz      ttyplot's own main()        (targets ttyplot-stdin/-small/-rate/-braille/-block,
#                                                      which differ only in options/env, see Mayhemfiles)
#   bin/ttyplot-cli-fuzz  ttyplot's main() called by mayhem/argv_from_stdin.c, which takes the options
#                         from the first stdin line (target ttyplot-cli)
#   bin/ttyplot-test      a normal (-O2, no sanitizer) build for mayhem/test.sh
# All three link mayhem/eof_exit.c (-Wl,--wrap=select,--wrap=read,--wrap=gettimeofday): it plays the
# user pressing Ctrl-C once stdin hits EOF, feeds stdin one line per read() like a live producer, and
# gives a fixed 1 s clock step per gettimeofday() so rate mode (-r) gets a deterministic dt > 0.
# Without the select wrap ttyplot waits forever for a keypress at EOF (see that file).
# Re-runnable and offline: only apt's libncurses-dev is needed.
set -euo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH

: "${SANITIZER_FLAGS=-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer}"
: "${DEBUG_FLAGS:=-g -gdwarf-3}"
: "${CC:=clang}"
: "${MAYHEM_JOBS:=$(nproc)}"
: "${COVERAGE_FLAGS=}"
: "${AFL_CC_BIN:=afl-clang-fast}"
export SANITIZER_FLAGS DEBUG_FLAGS CC MAYHEM_JOBS COVERAGE_FLAGS

cd "$SRC"
out="$SRC/mayhem/bin"
mkdir -p "$out"

version=$(sed -n 's/^VERSION *= *//p' Makefile)
ncurses_cflags=$(pkg-config --cflags ncursesw)
ncurses_libs=$(pkg-config --libs ncursesw)
common=(-DVERSION_STR="\"$version\"" $ncurses_cflags)
wrap=(-Wl,--wrap=select,--wrap=read,--wrap=gettimeofday)

fuzzcc() { AFL_QUIET=1 "$AFL_CC_BIN" $SANITIZER_FLAGS $DEBUG_FLAGS "$@"; }

# 1) Fuzz targets: the project itself + the shim, instrumented and sanitized.
fuzzcc "${common[@]}" ttyplot.c mayhem/eof_exit.c mayhem/lsan_off.c "${wrap[@]}" \
    $ncurses_libs -lm -o "$out/ttyplot-fuzz"

fuzzcc "${common[@]}" -Dmain=ttyplot_main -c ttyplot.c -o "$out/ttyplot-cli.o"
fuzzcc mayhem/argv_from_stdin.c "$out/ttyplot-cli.o" mayhem/eof_exit.c mayhem/lsan_off.c "${wrap[@]}" \
    $ncurses_libs -lm -o "$out/ttyplot-cli-fuzz"
rm -f "$out/ttyplot-cli.o"

# 2) Test binary: upstream's normal flags (Makefile: -Wall -Wextra, ncursesw, -lm), no sanitizers.
"$CC" -O2 -Wall -Wextra $COVERAGE_FLAGS "${common[@]}" ttyplot.c mayhem/eof_exit.c "${wrap[@]}" \
    $ncurses_libs -lm $COVERAGE_FLAGS -o "$out/ttyplot-test"

echo "built: $(ls "$out")"
