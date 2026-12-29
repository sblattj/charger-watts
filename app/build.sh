#!/bin/bash
# Builds "build/Charger Watts.app" with the Command Line Tools. No Xcode needed.
set -euo pipefail
cd "$(dirname "$0")/.."
app="build/Charger Watts.app"
mkdir -p "$app/Contents/MacOS"
cp app/Info.plist "$app/Contents/Info.plist"
swiftc -O -target "$(uname -m)-apple-macos13.0" app/Core.swift app/main.swift \
  -o "$app/Contents/MacOS/ChargerWatts"
# Nothing needs the local symbols at run time. Strip before signing:
# changing the file afterwards would break the signature.
strip -x "$app/Contents/MacOS/ChargerWatts"
# An ad-hoc signature: no account or certificate, it only lets the app run on this Mac.
codesign --force --sign - "$app"
echo "Built $app"
