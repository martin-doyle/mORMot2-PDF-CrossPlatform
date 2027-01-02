#!/usr/bin/env bash
#
# Run the test suite and the console demos with libharfbuzz-subset genuinely
# out of reach, to exercise the fallback that embeds the whole face.
#
# Why this is a script and not a test case: mormot.lib.harfbuzz loads the
# library and registers FontSubsetter in its initialization section, which
# runs before any test code exists. A test can observe the outcome but cannot
# choose it. TestSubsetFallbackWithoutSubsetter only simulates the state by
# clearing FontSubsetter; the loader itself is reached only by starting the
# process with the library missing, which is what this script arranges.
#
# How it hides the library: the loader calls dlopen("libharfbuzz-subset.so.0"),
# and dlopen searches LD_LIBRARY_PATH *in addition to* the system cache - so
# pointing LD_LIBRARY_PATH somewhere harmless does NOT hide anything. The file
# itself has to disappear. This script therefore enters an unprivileged mount
# namespace (unshare) and bind-mounts an empty file over each
# libharfbuzz-subset.so*, which is invisible to the rest of the system and
# undone when the process exits. Nothing is deleted, moved or installed.
#
# Linux only. On macOS the loader falls back to absolute Homebrew and
# /usr/local paths, so hiding the library would mean moving the real file -
# not worth the risk. See docs/ROADMAP.md.
#
# Usage:   tests/no_hbsubset.sh
# Exit:    0 = the fallback behaved, 1 = something to look at, 2 = cannot test
#
set -u

die() { echo "error: $*" >&2; exit 2; }

case "$(uname -s)" in
  Linux) ;;
  *) die "Linux only - see the note above (this is $(uname -s))" ;;
esac

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# FPC names the target folder after CPU and OS, e.g. aarch64-linux
RUNNER="$(ls "$ROOT"/tests/bin/*-linux/test_runner 2>/dev/null | head -1)"
[ -x "$RUNNER" ] || die "no tests/bin/*-linux/test_runner - build it first"

# ---------------------------------------------------------------------------
# Stage 2: runs inside the mount namespace, with the library masked
# ---------------------------------------------------------------------------
if [ "${NO_HBSUBSET_INNER:-}" = 1 ]; then
  masked=0
  empty="$(mktemp)"
  hidden=""
  trap 'rm -f "$empty"; [ -n "$hidden" ] && rmdir "$hidden"' EXIT
  # the names are symlinks to one file: mask each real file once, or a later
  # mount lands on the empty file itself, which then cannot be removed
  seen=" "
  for so in $NO_HBSUBSET_LIBS; do
    real="$(readlink -f "$so")"
    case "$seen" in *" $real "*) continue ;; esac
    seen="$seen$real "
    if mount --bind "$empty" "$real" 2>/dev/null; then
      masked=$((masked + 1))
    fi
  done
  if [ "$masked" = 0 ]; then
    echo "MASK-FAILED"
    exit 3
  fi
  echo "== masked $masked libharfbuzz-subset file(s) inside the namespace"
  # the golden files hold subset faces, so without the subsetter every case
  # would differ: hide this machine's baseline too, the golden suites skip
  golden="$(dirname "$RUNNER")/golden"
  if [ -d "$golden" ]; then
    hidden="$(mktemp -d)" && mount --bind "$hidden" "$golden" 2>/dev/null || {
      echo "GOLDEN-MASK-FAILED"
      exit 3
    }
    echo "== golden baseline hidden inside the namespace (whole faces embedded)"
  fi
  echo
  echo "== test_runner WITHOUT libharfbuzz-subset"
  "$RUNNER" 2>&1
  exit $?
fi

# ---------------------------------------------------------------------------
# Stage 1: find the library, take a reference run, then re-enter masked
# ---------------------------------------------------------------------------
# the summary line of a green run with at least one assertion
GREEN='Total assertions failed for all test suits:  0 / [1-9]'

subset_count() {
  sed -nE 's/.*Total failed: [0-9]+ \/ ([0-9,]+) - Pdf subset tests.*/\1/p' | head -1 | tr -d ,
}

# the folders dlopen searches: LD_LIBRARY_PATH, the ld.so cache (which also
# holds the folders of /etc/ld.so.conf.d), then the usual system ones
LDCONFIG="$(command -v ldconfig || echo /sbin/ldconfig)"
cache="$("$LDCONFIG" -p 2>/dev/null)" || die "cannot read the ld.so cache ($LDCONFIG -p)"
cache_dirs="$(printf '%s' "$cache" |
  sed -nE 's#.*libharfbuzz-subset[^=]*=> (.*)/[^/]*$#\1#p' | sort -u)"
case "${LD_LIBRARY_PATH:-}$cache_dirs" in
  *" "*) die "a library folder with a space in its name - not supported here" ;;
esac
libs=""
for d in $(printf '%s' "${LD_LIBRARY_PATH:-}" | tr ':;' '  ') $cache_dirs \
         /usr/local/lib /usr/local/lib64 \
         /usr/lib/x86_64-linux-gnu /usr/lib/aarch64-linux-gnu /usr/lib64 \
         /usr/lib /lib/x86_64-linux-gnu /lib; do
  [ -d "$d" ] || continue
  for so in "$d"/libharfbuzz-subset.so*; do
    [ -e "$so" ] && libs="${libs:+$libs }$so"
  done
done

if [ -z "$libs" ]; then
  echo "libharfbuzz-subset is not installed on this machine (none in LD_LIBRARY_PATH,"
  echo "the ld.so cache, /usr/local/lib or the system library folders)."
  echo "That is the very state this script creates, so just run the suite:"
  echo
  out="$("$RUNNER" 2>&1)"
  rc=$?
  echo "$out" | tail -3
  echo
  n="$(printf '%s' "$out" | subset_count)"
  if [ "$rc" != 0 ] || ! printf '%s' "$out" | grep -q "$GREEN" ||
     [ "${n:-0}" -le 0 ]; then
    echo "RESULT: FAIL - the suite is not green without the library (exit $rc)"
    exit 1
  fi
  echo "RESULT: the suite is green, the fallback holds. To test the other"
  echo "direction, install the library and run this script again."
  exit 0
fi
echo "== found: $libs"
echo

echo "== test_runner WITH libharfbuzz-subset (reference)"
ref="$("$RUNNER" 2>&1)"
ref_rc=$?
ref_n="$(printf '%s' "$ref" | subset_count)"
ref_green=$(printf '%s' "$ref" | grep -c "$GREEN" || true)
echo "   subset suite assertions: ${ref_n:-?}"
[ "$ref_rc" = 0 ] && [ "$ref_green" = 1 ] ||
  die "the suite is not green even WITH the library (exit $ref_rc) - fix that first"
# without the count the masked run cannot be told from an unmasked one
[ "${ref_n:-0}" -gt 0 ] || die "no 'Pdf subset tests' count in the runner output - update subset_count"
echo

command -v unshare >/dev/null 2>&1 || die "unshare not found (package util-linux)"

# the masked run writes its PDFs (tagged_unicode_*.pdf) next to the runner,
# with whole faces embedded: keep those of the reference run, and put them
# back however this script ends
runner_dir="$(dirname "$RUNNER")"
keep="$(mktemp -d)" || die "cannot create a temporary folder"
kept=0
restore_pdfs() {
  # only a complete backup goes back: a partial one could hold a cut file
  if [ "$kept" = 1 ] && ls "$keep"/*.pdf >/dev/null 2>&1; then
    cp -p "$keep"/*.pdf "$runner_dir"/ || {
      echo "error: could not put the PDFs back - they are kept in $keep" >&2
      return
    }
  fi
  rm -rf "$keep"
}
trap restore_pdfs EXIT
trap 'exit 130' INT TERM
if ls "$runner_dir"/*.pdf >/dev/null 2>&1; then
  cp -p "$runner_dir"/*.pdf "$keep"/ || die "cannot keep the PDFs of the reference run"
fi
kept=1

export NO_HBSUBSET_INNER=1
export NO_HBSUBSET_LIBS="$libs"
out="$(unshare --mount --map-root-user "$0" 2>&1)"
rc=$?
unset NO_HBSUBSET_INNER NO_HBSUBSET_LIBS


if printf '%s' "$out" | grep -qx MASK-FAILED; then
  die "could not bind-mount over the library inside the namespace.
  Your kernel may not allow unprivileged user namespaces. Check with:
    sysctl kernel.unprivileged_userns_clone
  Then either enable it, or run this script with sudo."
fi
if printf '%s' "$out" | grep -qx GOLDEN-MASK-FAILED; then
  die "could not hide the golden baseline inside the namespace: without the
  subsetter every golden case would differ. Move $(dirname "$RUNNER")/golden
  aside and run this script again."
fi
if [ "$rc" != 0 ] && [ -z "$out" ]; then
  die "unshare failed (exit $rc) - unprivileged user namespaces may be disabled"
fi

echo "$out" | head -2
echo "$out" | tail -3
out_n="$(printf '%s' "$out" | subset_count)"
green=$(printf '%s' "$out" | grep -c "$GREEN" || true)
echo
echo "   subset suite assertions: ${out_n:-?}  (reference: ${ref_n:-?})"

status=0
if [ "$rc" != 0 ] || [ "$green" != 1 ]; then
  echo "   RESULT: FAIL - the suite did not come out green without the library (exit $rc)"
  status=1
elif [ "${out_n:-0}" -le 0 ]; then
  echo "   RESULT: FAIL - no 'Pdf subset tests' count in the masked run"
  status=1
elif [ "$out_n" -ge "$ref_n" ]; then
  echo "   RESULT: FAIL - the subset tests still ran in full, so the loader"
  echo "           reached libharfbuzz-subset anyway"
  status=1
else
  echo "   suite green, and the subset tests stood down as they should"
fi

echo
if [ "$status" = 0 ]; then
  echo "RESULT: the fallback holds."
  echo
  echo "To see the size difference, run a demo with the library masked the same"
  echo "way - without the subsetter the whole face is embedded, so the PDFs grow"
  echo "a lot (chinese_demo is the clearest case, a CJK face being large):"
  echo
  mounts=""
  reals=" "
  for so in $libs; do
    real="$(readlink -f "$so")"
    case "$reals" in *" $real "*) continue ;; esac
    reals="$reals$real "
    mounts="${mounts}mount --bind /dev/null $real && "
  done
  echo "  unshare --mount --map-root-user sh -c \\"
  echo "    '${mounts}exec <your-demo-binary>'"
  echo
  echo "Still untested: a HarfBuzz OLDER than 2.9, which loads but lacks"
  echo "hb_subset_or_fail. That needs an old distribution, e.g. Debian 11."
else
  echo "RESULT: see the FAIL line above."
fi
exit "$status"
