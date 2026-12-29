#!/bin/bash
# Runs every case through the script, and through the app too once it is built.
# A case is a name and one or more samples played in order, one minute apart.
# The last output must match test/expected/<name>.txt.
cd "$(dirname "$0")/.." || exit 1
bin="build/Charger Watts.app/Contents/MacOS/ChargerWatts"
work=$(mktemp -d -t charger-watts-test) || exit 1
trap 'rm -rf "${work:?}"' EXIT
fails=0
gap=60

verdict() { # name, actual file
  if diff -u "test/expected/$1.txt" "$2"; then echo "PASS $3 $1"; else echo "FAIL $3 $1"; fails=$((fails + 1)); fi
}
play() { # gap in seconds, then samples: prints the last output
  local gap=$1 now=1000 f
  shift
  rm -f "$work/state"
  for f in "$@"; do
    CHARGER_WATTS_SAMPLE=$f CHARGER_WATTS_STATE=$work/state CHARGER_WATTS_NOW=$now ./charger-watts.30s.sh >"$work/out"
    now=$((now + gap))
  done
  sed '/^Refresh |/d' "$work/out" | sed '$d'
}
check() { # name, samples
  local name=$1
  shift
  play "$gap" "$@" >"$work/got"
  verdict "$name" "$work/got" script
  if [ -x "$bin" ]; then
    "$bin" --print --gap "$gap" "$@" >"$work/got"
    verdict "$name" "$work/got" app
  fi
}
at() { # sample, percent: a copy of the sample at that battery percent
  cp "test/samples/$1.plist" "$work/$1-$2.plist"
  plutil -replace 0.CurrentCapacity -integer "$2" "$work/$1-$2.plist"
  echo "$work/$1-$2.plist"
}

for f in test/samples/*.plist; do check "$(basename "$f" .plist)" "$f"; done

# The weak charger warning
w=made-weak-charger
check weak-drop-3 "$(at $w 50)" "$(at $w 49)" "$(at $w 48)" "$(at $w 47)"
check weak-drop-2 "$(at $w 50)" "$(at $w 49)" "$(at $w 48)"
# a low draw reading in between starts the count over
check weak-interrupted "$(at $w 50)" "$(at $w 48)" test/samples/made-full.plist "$(at $w 47)"
# unplugging starts the count over
check weak-replugged "$(at $w 50)" test/samples/made-unplugged.plist "$(at $w 47)"
# low draw never warns, however far the battery falls
check idle-drop "$(at made-not-charging 80)" "$(at made-not-charging 70)"

# the same drop across a long gap (sleep) does not warn
gap=600
check weak-after-sleep "$(at $w 50)" "$(at $w 47)"

# The built app is stripped of local symbols and its signature still holds
if [ -x "$bin" ]; then
  if syms=$(nm -U "$bin") && ! grep -q ' [a-z] ' <<<"$syms"; then
    echo "PASS app stripped"
  else
    echo "FAIL app stripped (local symbols left, or nm could not read it; see app/build.sh)"; fails=$((fails + 1))
  fi
  if codesign --verify --strict "build/Charger Watts.app"; then
    echo "PASS app signature"
  else
    echo "FAIL app signature"; fails=$((fails + 1))
  fi
fi

[ -x "$bin" ] || echo "SKIP app (run app/build.sh first)"
echo "$fails failed"
[ "$fails" -eq 0 ]
