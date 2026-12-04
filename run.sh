#!/bin/bash
# 构建并启动图阅（Debug）。
# 用法：./run.sh
set -euo pipefail
cd "$(dirname "$0")"

ARCH="$(uname -m)"
xcodebuild \
  -project TuYue.xcodeproj \
  -scheme TuYue \
  -configuration Debug \
  -derivedDataPath build \
  -destination "platform=macOS,arch=${ARCH}" \
  ARCHS="${ARCH}" \
  ONLY_ACTIVE_ARCH=YES \
  build

open "build/Build/Products/Debug/TuYue.app"
