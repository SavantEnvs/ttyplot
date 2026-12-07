#!/usr/bin/env bash
#
# mayhem/test.sh — known-answer screen tests for ttyplot (run on mayhem/bin/ttyplot-test, built by
# mayhem/build.sh with upstream's normal flags).
#
# Upstream's own check (recordings/record.sh) drives ttyplot in a pty with sleeps and diffs pyte-rendered
# screens; it needs a pip venv and real time. This is the offline, deterministic form of the same idea:
# each case in mayhem/tests/cases.txt pipes a fixed number stream into ttyplot (FAKETIME freezes the
# clock, LINES/COLUMNS fix the window), renders the terminal output with pyte, and diffs the final screen
# against mayhem/tests/expected/<case>.txt — axes, scale labels, plotted bars, the braille/block glyphs and
# the last/min/max/avg legend must all match.
#   UPDATE_GOLDEN=1 bash mayhem/test.sh   rewrites the expected screens.
set -uo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${MAYHEM_JOBS:=$(nproc)}"
cd "$SRC"

emit_ctrf() {
  local tool="$1" passed="$2" failed="$3" skipped="${4:-0}" pending="${5:-0}" other="${6:-0}"
  local tests=$(( passed + failed + skipped + pending + other ))
  cat > "${CTRF_REPORT:-$SRC/ctrf-report.json}" <<JSON
{
  "results": {
    "tool": { "name": "$tool" },
    "summary": {
      "tests": $tests,
      "passed": $passed,
      "failed": $failed,
      "pending": $pending,
      "skipped": $skipped,
      "other": $other
    }
  }
}
JSON
  printf 'CTRF {"results":{"tool":{"name":"%s"},"summary":{"tests":%d,"passed":%d,"failed":%d,"pending":%d,"skipped":%d,"other":%d}}}\n' \
    "$tool" "$tests" "$passed" "$failed" "$pending" "$skipped" "$other"
  [ "$failed" -eq 0 ]
}

bin="$SRC/mayhem/bin/ttyplot-test"
dir="$SRC/mayhem/tests"
if [ ! -x "$bin" ]; then
  echo "missing $bin — run mayhem/build.sh first" >&2
  emit_ctrf ttyplot-screens 0 1
  exit 1
fi
work=$(mktemp -d "${TMPDIR:-/tmp}/ttyplot-test.XXXXXX")
trap 'rm -rf "$work"' EXIT

passed=0 failed=0
while IFS='|' read -r name cols lines locale opts input; do
  case "$name" in ''|'#'*) continue ;; esac
  # shellcheck disable=SC2086,SC2059  # opts are word-split on purpose; input is a printf format
  printf "$input" | env TERM=xterm FAKETIME=1 LC_ALL="$locale" COLUMNS="$cols" LINES="$lines" \
      timeout 20 "$bin" $opts > "$work/$name.raw" 2> "$work/$name.err"
  rc=$?
  python3 "$dir/render_screen.py" "$cols" "$lines" < "$work/$name.raw" > "$work/$name.txt"
  if [ "${UPDATE_GOLDEN:-0}" = 1 ]; then
    mkdir -p "$dir/expected"; cp "$work/$name.txt" "$dir/expected/$name.txt"
  fi
  if [ "$rc" -eq 0 ] && diff -u "$dir/expected/$name.txt" "$work/$name.txt"; then
    echo "PASS $name"; passed=$((passed + 1))
  else
    echo "FAIL $name (exit $rc)"; cat "$work/$name.err"; failed=$((failed + 1))
  fi
done < "$dir/cases.txt"

emit_ctrf ttyplot-screens "$passed" "$failed"
