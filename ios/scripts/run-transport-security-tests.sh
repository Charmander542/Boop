#!/usr/bin/env bash
# Compile the real ServerURLNormalization.swift (which http:// addresses get a
# warning) and CertificatePinPolicy.swift (self-signed certificate pinning)
# and run the checks.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
RUNNER="$ROOT/ios/scripts/test-transport-security.swift"
OUT="$(mktemp -t drome-transport.XXXXXX)"
trap 'rm -f "$OUT"' EXIT
SWIFTC="${SWIFTC:-$(command -v swiftc || true)}"
if [[ -z "$SWIFTC" ]]; then
  echo "swiftc not found" >&2
  exit 127
fi
"$SWIFTC" -parse-as-library \
  "$ROOT/ios/Drome/Core/Auth/ServerURLNormalization.swift" \
  "$ROOT/ios/Drome/Core/API/CertificatePinPolicy.swift" \
  "$RUNNER" -o "$OUT"
"$OUT"
