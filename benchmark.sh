#!/bin/bash
# 构建并运行图阅性能基准（Release）。
# 用法：./benchmark.sh
set -euo pipefail
cd "$(dirname "$0")"

ARCH="$(uname -m)"
xcodebuild \
  -project TuYue.xcodeproj \
  -scheme TuYueBenchmarks \
  -configuration Release \
  -derivedDataPath build-bench \
  ARCHS="${ARCH}" \
  ONLY_ACTIVE_ARCH=YES \
  build

exec "build-bench/Build/Products/Release/TuYueBenchmarks"
