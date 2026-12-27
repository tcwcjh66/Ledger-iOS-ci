#!/usr/bin/env bash
# Ledger · 一键产出未签名 IPA（免费 Apple ID + Sideloadly / AltStore 自签用）
# 需要 macOS + Xcode 26+；Linux 上会在 xcodebuild 处明确报错退出。
# 用法：bash Scripts/build_unsigned_ipa.sh
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"

command -v xcodebuild >/dev/null 2>&1 || { echo "❌ 未找到 xcodebuild：请在 macOS + Xcode 26+ 上运行（Linux 仅支持 Scripts/check.sh 静态体检）"; exit 1; }

VERSION=$(grep -m1 'MARKETING_VERSION' XiaoManLedger.xcodeproj/project.pbxproj | sed -E 's/.*= ([^;]+);/\1/' | tr -d '[:space:]')
BUILD=$(grep -m1 'CURRENT_PROJECT_VERSION' XiaoManLedger.xcodeproj/project.pbxproj | sed -E 's/.*= ([^;]+);/\1/' | tr -d '[:space:]')
OUT_DIR="$PWD/build/Release-iphoneos"
IPA_DIR="$PWD/build/ipa"
IPA_NAME="Ledger-iOS-v${VERSION}-unsigned.ipa"

echo "==> 构建 Ledger v${VERSION} (${BUILD}) · Release · iphoneos · 无签名"
rm -rf "$OUT_DIR" "$IPA_DIR"
set -o pipefail
xcodebuild build \
  -project XiaoManLedger.xcodeproj \
  -scheme XiaoManLedger \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGN_IDENTITY="" \
  DEVELOPMENT_TEAM="" \
  CONFIGURATION_BUILD_DIR="$OUT_DIR" \
  | tail -n 60

APP="$OUT_DIR/XiaoManLedger.app"
[[ -d "$APP" ]] || APP="$OUT_DIR/Ledger.app"
[[ -d "$APP" ]] || { echo "❌ 未找到构建产物 .app（$OUT_DIR）"; exit 1; }

mkdir -p "$IPA_DIR/Payload"
cp -R "$APP" "$IPA_DIR/Payload/"
(cd "$IPA_DIR" && zip -qry "$ROOT/build/$IPA_NAME" Payload)

# 额外产出一份干净的 .app.zip，方便 TrollStore / 企业签名工具直接吃
(cd "$OUT_DIR" && zip -qry "$ROOT/build/Ledger-iOS-v${VERSION}.app.zip" "$(basename "$APP")")

echo "✅ 已生成：build/$IPA_NAME"
echo "✅ 已生成：build/Ledger-iOS-v${VERSION}.app.zip"
shasum -a 256 "build/$IPA_NAME" || true
