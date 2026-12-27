#!/usr/bin/env bash
# Ledger v3.8 · 本机 macOS 自动验收：编译 + 单测 + 启动 App + 截图（不签名、不改真机）
# 用法：bash Scripts/acceptance_sim.sh [模拟器名称，默认 iPhone 16 Pro]
set -euo pipefail
cd "$(dirname "$0")/.."
DEVICE="${1:-iPhone 16 Pro}"
DERIVED="$PWD/build/DerivedData"
OUT="$PWD/build/screenshots"
mkdir -p "$OUT"

if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "❌ 需要 macOS + Xcode 26+（Linux 请先跑 bash Scripts/check.sh）"; exit 1
fi

echo "== 1/4 静态体检 + Core 冒烟"
bash Scripts/check.sh

echo "== 2/4 模拟器编译"
xcodebuild build -project XiaoManLedger.xcodeproj -scheme XiaoManLedger -configuration Debug \
  -destination "platform=iOS Simulator,name=$DEVICE" -derivedDataPath "$DERIVED" CODE_SIGNING_ALLOWED=NO | tail -n 40

echo "== 3/4 单元测试（含 v3.8 Insights / Performance）"
xcodebuild test -project XiaoManLedger.xcodeproj -scheme XiaoManLedger \
  -destination "platform=iOS Simulator,name=$DEVICE" -derivedDataPath "$DERIVED" CODE_SIGNING_ALLOWED=NO | tail -n 80

echo "== 4/4 启动 App 并截图"
xcrun simctl boot "$DEVICE" 2>/dev/null || true
xcrun simctl bootstatus "$DEVICE" -b
APP=$(find "$DERIVED/Build/Products/Debug-iphonesimulator" -maxdepth 1 -name "*.app" | head -1)
xcrun simctl install "$DEVICE" "$APP"
xcrun simctl launch "$DEVICE" com.xiaoman.ledger || true
sleep 5
xcrun simctl io "$DEVICE" screenshot "$OUT/home.png"
echo "✅ 自动验收完成：截图 $OUT/home.png；手动页面验收见 Docs/v3.8功能与验收.md"
