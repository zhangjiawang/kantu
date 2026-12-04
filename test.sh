#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
xcodebuild test \
  -project TuYue.xcodeproj \
  -scheme TuYue \
  -derivedDataPath ./build \
  -destination 'platform=macOS,arch=arm64' \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=YES "$@"
