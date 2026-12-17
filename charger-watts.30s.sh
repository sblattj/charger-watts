#!/bin/bash
# <xbar.title>Charger Watts</xbar.title>
# <xbar.version>v0.1.0</xbar.version>
# <xbar.author>sblattj</xbar.author>
# <xbar.author.github>sblattj</xbar.author.github>
# <xbar.desc>Shows the watts of the connected charger, the agreed volts and amps, and the live draw.</xbar.desc>
# <xbar.dependencies>bash</xbar.dependencies>
# <xbar.abouturl>https://github.com/sblattj/charger-watts</xbar.abouturl>
# <swiftbar.hideRunInTerminal>true</swiftbar.hideRunInTerminal>
# <swiftbar.refreshOnOpen>true</swiftbar.refreshOnOpen>
#
# Uses only tools that ship with macOS (ioreg, plutil). No sudo, no network.
# Tests set CHARGER_WATTS_SAMPLE (a saved plist), CHARGER_WATTS_STATE (a file)
# and CHARGER_WATTS_NOW (seconds). Normal use needs none of them.

# Warning rule, see "The weak charger warning" in README.md.
NEAR_LIMIT_PERCENT=80 # "near its limit" = live draw is at least this much of the rating
DROP_POINTS=3         # battery points lost while near the limit before we warn
MAX_GAP_SECONDS=300   # a longer gap between readings (sleep) starts over

tmp=$(/usr/bin/mktemp -t charger-watts) || { echo "AC?"; exit 0; }
trap '/bin/rm -f "$tmp"' EXIT

if [ -n "$CHARGER_WATTS_SAMPLE" ]; then
  /bin/cat "$CHARGER_WATTS_SAMPLE" >"$tmp"
else
  /usr/sbin/ioreg -rad1 -c AppleSmartBattery >"$tmp" 2>/dev/null
fi

# key PATH: prints the value, or nothing when the key is missing
key() {
  local v
  v=$(/usr/bin/plutil -extract "0.$1" raw -o - "$tmp" 2>/dev/null) && printf '%s' "$v"
}
# num PATH: the value only if it is a whole number above zero
num() {
  local v
  v=$(key "$1")
  case "$v" in '' | *[!0-9]*) ;; *) [ "$v" -gt 0 ] && printf '%s' "$v" ;; esac
}
footer() {
  echo "---"
  echo "Refresh | refresh=true"
}

connected=$(key ExternalConnected)
if [ -z "$connected" ]; then
  echo "AC"
  echo "---"
  echo "No battery in this Mac, so macOS has no charger data"
  footer
  exit 0
fi

# Battery percent. Apple silicon reports percent with MaxCapacity 100, Intel
# reports mAh in both, so the same division works for the two.
cur=$(num CurrentCapacity)
max=$(num MaxCapacity)
pct=""
[ -n "$max" ] && pct=$((${cur:-0} * 100 / max))
at=""
[ -n "$pct" ] && at=", ${pct}%"

state_dir=${SWIFTBAR_PLUGIN_CACHE_PATH:-$TMPDIR}
state=${CHARGER_WATTS_STATE:-${state_dir:+${state_dir%/}/charger-watts.state}}

if [ "$connected" != "true" ]; then
  [ -n "$state" ] && /bin/rm -f "$state"
  echo "batt"
  echo "---"
  echo "No charger connected"
  echo "Battery: on battery${at}"
  footer
  exit 0
fi

watts=$(num AdapterDetails.Watts)
mv=$(num AdapterDetails.AdapterVoltage)
ma=$(num AdapterDetails.Current)
draw=$(num PowerTelemetryData.SystemPowerIn)
name=$(key AdapterDetails.Name | /usr/bin/tr -d '|\n')

# The watts printed in the charger's own name, like "140W USB-C Power Adapter"
label=""
[[ "$name" =~ ^([0-9]+)W ]] && label=${BASH_REMATCH[1]}

# Weak charger: the battery went down while the charger was near its limit the
# whole time. State is "highest percent in this run" and the last reading time.
weak=""
if [ -n "$state" ]; then
  now=${CHARGER_WATTS_NOW:-$(/bin/date +%s)}
  if [ -n "$watts" ] && [ -n "$draw" ] && [ -n "$pct" ] &&
    [ "$draw" -ge $((watts * 10 * NEAR_LIMIT_PERCENT)) ]; then
    top=$pct
    if [ -f "$state" ]; then
      read -r old_top old_time <"$state"
      case "$old_top$old_time" in
        '' | *[!0-9]*) ;;
        *) [ -n "$old_time" ] && [ $((now - old_time)) -le "$MAX_GAP_SECONDS" ] &&
          [ "$old_top" -gt "$top" ] && top=$old_top ;;
      esac
    fi
    [ $((top - pct)) -ge "$DROP_POINTS" ] && weak=1
    echo "$top $now" >"$state" 2>/dev/null
  else
    /bin/rm -f "$state"
  fi
fi

title="AC"
[ -n "$watts" ] && title="${watts}W"
[ -n "$weak" ] && title="⚠ $title"
echo "$title"
echo "---"
if [ -n "$weak" ]; then
  echo "⚠ Charger can't keep up: battery fell from ${top}% to ${pct}%"
fi
[ -n "$name" ] && echo "Charger: $name"
if [ -z "$watts" ]; then
  echo "Rated: not reported"
elif [ -n "$label" ] && [ "$watts" -lt $((label * 9 / 10)) ]; then
  echo "Rated: $watts W (charger says $label W; cable, port or Mac may limit it)"
else
  echo "Rated: $watts W"
fi
if [ -n "$mv" ] && [ -n "$ma" ]; then
  v=$(((mv + 50) / 100))
  a=$(((ma + 5) / 10))
  printf 'Agreed: %d.%d V x %d.%02d A\n' $((v / 10)) $((v % 10)) $((a / 100)) $((a % 100))
else
  echo "Agreed: not reported"
fi
if [ -n "$draw" ]; then
  d=$(((draw + 50) / 100))
  printf 'Live draw: %d.%d W\n' $((d / 10)) $((d % 10))
else
  echo "Live draw: not reported"
fi
if [ "$(key FullyCharged)" = "true" ]; then
  echo "Battery: full${at}"
elif [ "$(key IsCharging)" = "true" ]; then
  echo "Battery: charging${at}"
else
  echo "Battery: not charging${at}"
fi
footer
