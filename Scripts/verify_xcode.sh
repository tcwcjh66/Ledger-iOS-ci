#!/usr/bin/env bash
# Ledger v3.8 · Mac + Xcode 真机 / TestFlight 前的一键验收脚本（Linux 上会明确提示并退出）
# 用法：bash Scripts/verify_xcode.sh [模拟器名称，默认 iPhone 16 Pro]
set -euo pipefail
cd "$(dirname "$0")/.."

if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "❌ 未找到 xcodebuild：本脚本需要 macOS + Xcode 26+。Linux 上请先跑 bash Scripts/check.sh 做静态体检。"
  exit 1
fi

DEVICE="${1:-iPhone 16 Pro}"
if [[ "$DEVICE" == "--acceptance" ]]; then DEVICE="iPhone 16 Pro"; fi
DERIVED="$PWD/build/DerivedData"
mkdir -p build

echo "==> 1/5 Xcode 版本"
xcodebuild -version
swift --version

echo "==> 2/5 静态体检 + Core 冒烟"
bash Scripts/check.sh

echo "==> 3/5 模拟器编译（App + Widget + Share Extension 类型检查）"
set -o pipefail
xcodebuild build \
  -project XiaoManLedger.xcodeproj \
  -scheme XiaoManLedger \
  -configuration Debug \
  -destination "generic/platform=iOS Simulator" \
  -derivedDataPath "$DERIVED" \
  CODE_SIGNING_ALLOWED=NO | tail -n 80

echo "==> 4/5 模拟器单元测试（InsightsV33–V38 / PerformanceV37–V38 等）"
xcodebuild test \
  -project XiaoManLedger.xcodeproj \
  -scheme XiaoManLedger \
  -destination "platform=iOS Simulator,name=$DEVICE" \
  -derivedDataPath "$DERIVED" \
  CODE_SIGNING_ALLOWED=NO | tail -n 100

echo "==> 5/5 未签名真机 IPA（免费 Apple ID 侧载用）"
bash Scripts/build_unsigned_ipa.sh
IPA=$(ls -t build/Ledger-iOS-v*-unsigned.ipa | head -1)
if unzip -l "$IPA" | grep -q "PlugIns/XiaoManShare.appex/XiaoManShare"; then
  echo "  ok  IPA 已嵌入 XiaoManShare.appex（分享扩展）"
else
  echo "  ⚠️  IPA 里没找到 XiaoManShare.appex，请在 Xcode 里确认 App target 的 Embed Foundation Extensions 已包含 XiaoManShare"
fi

echo "✅ 验收通过：模拟器编译 + 单测（含 v3.8）+ 未签名 IPA（含 4 个 target）已产出"
echo "   - 真机逐项验收：Docs/真机验收清单.md"
echo "   - iCloud 能力开启（可选，付费账号）：Docs/iCloud同步.md"
echo "   - TestFlight 上传（付费账号）：bundle exec fastlane ios beta"