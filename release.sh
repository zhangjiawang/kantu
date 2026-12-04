#!/usr/bin/env bash
# 构建「看图」Release 并生成独立分发用的 DMG / ZIP / SHA256SUMS。
# 有开发者证书时：
#   DEVELOPER_ID_APPLICATION="Developer ID Application: ..." \
#   NOTARY_PROFILE="notary-profile" ./release.sh
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="看图"
PROJECT="TuYue.xcodeproj"
SCHEME="TuYue"
BUILD_DIR="build-release"
DIST_DIR="dist"
APP_PATH="$BUILD_DIR/Build/Products/Release/$APP_NAME.app"
ENTITLEMENTS="TuYue/TuYue.entitlements"
IDENTITY="${DEVELOPER_ID_APPLICATION:-}"
NOTARY_PROFILE="${NOTARY_PROFILE:-}"

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" TuYue/Info.plist)
BUILD=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" TuYue/Info.plist)
DMG="$DIST_DIR/$APP_NAME-$VERSION.dmg"
ZIP="$DIST_DIR/$APP_NAME-$VERSION.zip"

echo "==> 构建 $APP_NAME $VERSION ($BUILD)，arm64 + x86_64"
xcodebuild \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration Release \
  -derivedDataPath "$BUILD_DIR" \
  -destination 'generic/platform=macOS' \
  ARCHS="arm64 x86_64" \
  ONLY_ACTIVE_ARCH=NO \
  CODE_SIGN_IDENTITY="-" \
  build

if [[ ! -d "$APP_PATH" ]]; then
  echo "找不到构建产物：$APP_PATH" >&2
  exit 1
fi

if [[ -n "$IDENTITY" ]]; then
  echo "==> Developer ID 签名"
  if ! security find-identity -v -p codesigning | grep -Fq "$IDENTITY"; then
    echo "找不到签名身份：$IDENTITY" >&2
    exit 1
  fi
  codesign --force --deep --options runtime \
    --entitlements "$ENTITLEMENTS" \
    --sign "$IDENTITY" "$APP_PATH"
else
  echo "==> 未提供 DEVELOPER_ID_APPLICATION，保留 ad-hoc 签名"
fi

codesign --verify --deep --strict --verbose=2 "$APP_PATH"
codesign -d --entitlements :- "$APP_PATH" 2>/dev/null | grep -q "com.apple.security.app-sandbox"

if [[ -n "$NOTARY_PROFILE" ]]; then
  if [[ -z "$IDENTITY" ]]; then
    echo "公证需要 DEVELOPER_ID_APPLICATION；已跳过。" >&2
  else
    echo "==> 公证"
    TMP_ZIP="$DIST_DIR/notarize-$VERSION.zip"
    mkdir -p "$DIST_DIR"
    ditto -c -k --keepParent "$APP_PATH" "$TMP_ZIP"
    xcrun notarytool submit "$TMP_ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
    rm -f "$TMP_ZIP"
    xcrun stapler staple "$APP_PATH"
    xcrun stapler validate "$APP_PATH"
  fi
else
  echo "==> 未提供 NOTARY_PROFILE，跳过公证（外部分发前建议配置）"
fi

echo "==> 生成 ZIP 和 DMG"
rm -rf "$DIST_DIR"
mkdir -p "$DIST_DIR/staging"
ditto "$APP_PATH" "$DIST_DIR/staging/$APP_NAME.app"
ln -s /Applications "$DIST_DIR/staging/Applications"
ditto -c -k --sequesterRsrc --keepParent "$APP_PATH" "$ZIP"
hdiutil create \
  -volname "$APP_NAME" \
  -srcfolder "$DIST_DIR/staging" \
  -ov -format UDZO \
  "$DMG" >/dev/null
rm -rf "$DIST_DIR/staging"

(
  cd "$DIST_DIR"
  shasum -a 256 "$(basename "$DMG")" "$(basename "$ZIP")" > SHA256SUMS
)

echo
echo "完成："
ls -lh "$DMG" "$ZIP" "$DIST_DIR/SHA256SUMS"
if [[ -z "$IDENTITY" || -z "$NOTARY_PROFILE" ]]; then
  echo
  echo "注意：当前产物为 ad-hoc / 未公证版本，Gatekeeper 可能阻止直接双击。"
  echo "正式发布请配置 DEVELOPER_ID_APPLICATION 和 NOTARY_PROFILE 后重新运行。"
fi
