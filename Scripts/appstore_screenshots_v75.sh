#!/usr/bin/env bash
# Ledger v7.5 App Store / TestFlight 截图脚本（需 macOS + Xcode 27 + iOS 27 模拟器）
# 用法：bash Scripts/appstore_screenshots_v75.sh [模拟器名称，默认 iPhone 17 Pro Max]
# 产物：build/appstore-screenshots/*.png（6.9 英寸竖屏 1320×2868 或当前模拟器原生分辨率）
set -euo pipefail
cd "$(dirname "$0")/.."

SIM_NAME="${1:-iPhone 17 Pro Max}"
OUT="build/appstore-screenshots"
DERIVED="build/ScreenshotDerivedData"
BUNDLE_ID="com.xiaoman.ledger"

mkdir -p "$OUT"
SIM_UDID=$(xcrun simctl list devices available --json | python3 -c '
import json, sys
name = sys.argv[1]
data = json.load(sys.stdin)
hits = []
for runtime, devices in data.get("devices", {}).items():
    if "iOS-27" not in runtime:
        continue
    for dev in devices:
        if dev.get("isAvailable", True) and dev.get("name") == name:
            hits.append((runtime, dev["udid"], dev["name"]))
if not hits:
    for runtime, devices in data.get("devices", {}).items():
        if "iOS-27" not in runtime:
            continue
        for dev in devices:
            if dev.get("isAvailable", True) and dev.get("name", "").startswith("iPhone"):
                hits.append((runtime, dev["udid"], dev["name"]))
if not hits:
    sys.exit("未找到 iOS 27 iPhone 模拟器")
print(f"{hits[0][1]}|{hits[0][2]}|{hits[0][0]}")
' "$SIM_NAME")
UDID="${SIM_UDID%%|*}"; REST="${SIM_UDID#*|}"; DEVICE_NAME="${REST%%|*}"; RUNTIME="${REST#*|}"
echo "==> 使用模拟器：$DEVICE_NAME · $RUNTIME · $UDID"

xcrun simctl boot "$UDID" >/dev/null 2>&1 || true
xcrun simctl bootstatus "$UDID" -b

xcodebuild build \
  -project XiaoManLedger.xcodeproj \
  -scheme XiaoManLedger \
  -configuration Debug \
  -destination "platform=iOS Simulator,id=$UDID" \
  -derivedDataPath "$DERIVED" \
  CODE_SIGNING_ALLOWED=NO | tail -n 30

APP="$DERIVED/Build/Products/Debug-iphonesimulator/XiaoManLedger.app"
test -d "$APP"
xcrun simctl uninstall "$UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true
xcrun simctl install "$UDID" "$APP"
xcrun simctl spawn "$UDID" defaults write "$BUNDLE_ID" xm.didOnboarding -bool YES
xcrun simctl status_bar "$UDID" override --time "9:41" --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4 >/dev/null 2>&1 || true

shoot() {
  local name="$1"; local route="$2"
  xcrun simctl terminate "$UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true
  SIMCTL_CHILD_LEDGER_SMOKE_ROUTE="xiaoman://$route" xcrun simctl launch "$UDID" "$BUNDLE_ID" -xm.didOnboarding YES >/dev/null
  sleep 3
  xcrun simctl io "$UDID" screenshot "$OUT/${name}.png" >/dev/null
  echo "  shot $OUT/${name}.png"
}

# 截图分镜：首页 / 记账 / 统计 / 现金流日历 / 工程收官 7.5 / 本地 AI 周报 / 备份轮换 / 同步自检
shoot "01-home" "home"
shoot "02-add" "add"
shoot "03-stats" "stats"
shoot "04-cashflow" "cashflow"
shoot "05-v75-studio" "v75"
shoot "06-v75-coach" "v75coach"
shoot "07-v75-backup" "v75backup"
shoot "08-v75-sync" "v75sync"

xcrun simctl terminate "$UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true
xcrun simctl status_bar "$UDID" clear >/dev/null 2>&1 || true
echo "✅ 截图完成：$OUT"
ls -lh "$OUT"