#!/usr/bin/env bash
# Ledger v3.8 · 无 Mac 也能跑的基础体检（plist / xcstrings / 工程文件 / Swift 语法 / Core 冒烟）
# 用法：bash Scripts/check.sh     需要 python3；Swift 部分需要 swiftc（Linux 装 Swift 6 工具链或 macOS Xcode）
set -euo pipefail
cd "$(dirname "$0")/.."

echo "== 1/4 检查 Info.plist 与 xcscheme =="
for f in Config/Info.plist Config/WidgetInfo.plist Config/ShareInfo.plist Config/WatchWidgetInfo.plist Config/XiaoManLedger.icloud.entitlements XiaoManLedger/Resources/PrivacyInfo.xcprivacy; do
  if python3 -c "import plistlib,sys; plistlib.load(open(sys.argv[1],'rb'))" "$f" 2>/dev/null; then
    echo "  ok  $f"
  else
    echo "  FAIL 无法解析 $f"; exit 1
  fi
done
python3 - <<'PY'
import plistlib
app = plistlib.load(open('Config/Info.plist', 'rb'))
assert app.get('NSSupportsLiveActivities') is True, '缺少 NSSupportsLiveActivities'
assert app.get('NSFaceIDUsageDescription'), '缺少 NSFaceIDUsageDescription'
assert app.get('NSPhotoLibraryAddUsageDescription'), '缺少 NSPhotoLibraryAddUsageDescription'
assert app.get('NSMicrophoneUsageDescription'), '缺少 NSMicrophoneUsageDescription（语音记账）'
assert app.get('NSSpeechRecognitionUsageDescription'), '缺少 NSSpeechRecognitionUsageDescription（语音记账）'
assert app.get('NSLocalNetworkUsageDescription'), '缺少 NSLocalNetworkUsageDescription（附近设备合并账本）'
assert '_ledger-merge._tcp' in (app.get('NSBonjourServices') or []), '缺少 NSBonjourServices _ledger-merge._tcp'
alt = app.get('CFBundleAlternateIcons') or {}
assert {'AppIconPeach', 'AppIconMatcha', 'AppIconMidnight'} <= set(alt.keys()), '缺少三套备选 App 图标声明'
ent = plistlib.load(open('Config/XiaoManLedger.icloud.entitlements', 'rb'))
assert 'CloudKit' in (ent.get('com.apple.developer.icloud-services') or []), 'iCloud entitlements 缺少 CloudKit'
assert 'iCloud.com.xiaoman.ledger' in (ent.get('com.apple.developer.icloud-container-identifiers') or []), 'iCloud entitlements 缺少容器标识'
print('  ok  Info.plist：灵动岛 + 面容 ID + 语音/语音识别 + 本地网络/Bonjour + 三套备选图标齐全')
share = plistlib.load(open('Config/ShareInfo.plist', 'rb'))
ext = share.get('NSExtension') or {}
assert ext.get('NSExtensionPointIdentifier') == 'com.apple.share-services', 'Share Extension 扩展点错误'
assert 'NSExtensionActivationSupportsImageWithMaxCount' in (ext.get('NSExtensionAttributes', {}).get('NSExtensionActivationRule') or {}), 'Share Extension 缺少图片激活规则'
print('  ok  iCloud entitlements（可选，默认不接入工程以保护免费 Apple ID 签名）')
assert (app.get('CFBundleLocalizations') or []) == ['zh-Hans', 'en'], 'Info.plist 需要声明中英本地化'
import json, os
cat = json.load(open('XiaoManLedger/Resources/Localizable.xcstrings', encoding='utf-8'))
assert cat.get('sourceLanguage') == 'zh-Hans' and len(cat.get('strings') or {}) >= 530, '英文 String Catalog 缺失或翻译条目过少'
en_ok = sum(1 for v in cat['strings'].values() if (v.get('localizations', {}).get('en', {}).get('stringUnit', {}).get('state') == 'translated'))
assert en_ok >= 530, f'英文已翻译条目不足：{en_ok}'
missing_en = [k for k, v in cat['strings'].items() if v.get('localizations', {}).get('en', {}).get('stringUnit', {}).get('state') != 'translated']
assert not missing_en, f'以下词条缺少英文翻译：{missing_en[:10]}'
print('  ok  Share Extension 配置（图片/文件分享入口）+ PrivacyInfo.xcprivacy 可解析')
print(f'  ok  本地化：zh-Hans + en · Localizable.xcstrings 已翻译 {en_ok} / {len(cat["strings"])} 条核心 UI 文案')
PY
python3 - <<'PY'
import glob, xml.dom.minidom
for f in glob.glob('XiaoManLedger.xcodeproj/**/*.xcscheme', recursive=True) + glob.glob('XiaoManLedger.xcodeproj/**/*.xcworkspacedata', recursive=True):
    xml.dom.minidom.parse(f)
    print('  ok ', f)
PY

echo "== 2/4 解析 project.pbxproj =="
python3 - <<'PY'
raw = open('XiaoManLedger.xcodeproj/project.pbxproj', encoding='utf-8').read()
assert raw.count('MARKETING_VERSION = 7.5.0;') == 14, f"v7.5.0 配置数量异常：{raw.count('MARKETING_VERSION = 7.5.0;')}"
assert raw.count('CURRENT_PROJECT_VERSION = 750;') == 14, f"build 750 配置数量异常：{raw.count('CURRENT_PROJECT_VERSION = 750;')}"
assert raw.count('SWIFT_STRICT_CONCURRENCY = complete;') == 14, f"严格并发配置数量异常：{raw.count('SWIFT_STRICT_CONCURRENCY = complete;')}"
for old in ['7.4.0', '7.3.0', '7.2.0', '7.1.0', '7.0.0', '6.0.0', '5.0.0', '4.0.0', '3.8.0', '3.7.0', '3.6.0', '3.4.0']:
    assert f'MARKETING_VERSION = {old};' not in raw, f'仍有旧版本号 {old} 未替换'
for old_build in ['740', '730', '720', '710', '700', '600', '500', '400', '380', '370', '360', '340']:
    assert f'CURRENT_PROJECT_VERSION = {old_build};' not in raw, f'仍有旧 build {old_build} 未替换'
print('  ok  project.pbxproj 版本号 v7.5.0 (750) · 14 个配置全部同步 · Swift 严格并发 complete')
try:
    from pbxproj import XcodeProject
except ImportError:
    print('  skip：未安装 pbxproj（pip install pbxproj 后可做对象引用完整性校验）')
else:
    p = XcodeProject.load('XiaoManLedger.xcodeproj/project.pbxproj')
    names = [t.name for t in p.objects.get_targets()]
    assert set(names) == {'XiaoManLedger', 'XiaoManWidgets', 'XiaoManTests', 'XiaoManShare', 'LedgerWatch', 'LedgerWatchWidgets', 'XiaoManUITests'}, names
    print('  ok  targets =', names, ' objects =', len(p.objects))
    assert raw.count('LedgerActivity.swift in Sources') == 4, 'LedgerActivity.swift 需同时加入 App / Widget 两个 target'
    assert 'LedgerWatch' in raw and 'WatchApp/LedgerWatch' in raw, 'Apple Watch watchOS target 未接入 Xcode 工程'
    assert 'Embed Watch Content' in raw and 'dstSubfolderSpec = 16;' in raw, 'Watch App 未通过 Embed Watch Content 嵌入主 App'
    assert 'Embed Watch Extensions' in raw and 'dstSubfolderSpec = 13;' in raw, 'Watch Widgets 未通过 Embed Watch Extensions 嵌入 LedgerWatch'
    assert 'LedgerWatchWidgets.appex' in raw and 'com.xiaoman.ledger.watchkitapp.widget' in raw and 'com.apple.product-type.app-extension' in raw, 'LedgerWatchWidgets 扩展 target 未接入'
    assert 'XiaoManUITests' in raw and 'com.apple.product-type.bundle.ui-testing' in raw, 'XCUITest UI 测试 target 未接入'
    assert 'XiaoManShare.appex' in raw and 'com.xiaoman.ledger.share' in raw, 'Share Extension 未嵌入 App target'
    assert 'CODE_SIGN_ENTITLEMENTS = Config/XiaoManLedger.icloud.entitlements;' not in raw, '默认不要接入 iCloud entitlement，避免破坏免费 Apple ID 侧载签名（见 Docs/iCloud同步.md）'
    print('  ok  v7.5.0 (750) 版本号 + Share/Widgets/Watch 已嵌入 App + LedgerWatch/Widgets/XCUITest target 已接入')
PY

echo "== 3/4 Swift 语法解析（swiftc -parse） =="
SWIFTC="${SWIFTC:-$(command -v swiftc || true)}"
if [[ -z "$SWIFTC" ]]; then
  echo "  skip：未找到 swiftc"
else
  "$SWIFTC" --version | head -1
  find . -name "*.swift" -not -path "./.build/*" -not -path "./Scripts/CoreBench/*" -not -path "./Scripts/CoreSmoke/*" -print0 | xargs -0 "$SWIFTC" -parse -swift-version 5
  "$SWIFTC" -parse -swift-version 5 Scripts/CoreSmoke/main.swift
  "$SWIFTC" -parse -swift-version 5 Scripts/CoreBench/main.swift
  echo "  ok  全部 Swift 文件语法解析通过"
fi

echo "== 4/4 Core 冒烟测试（可选：RUN_CORE_SMOKE=1 开启；CI 由 Xcode 单测全量覆盖） =="
if [[ "${RUN_CORE_SMOKE:-0}" == "1" ]]; then
  if [[ -n "${SWIFTC:-}" ]]; then
    SWIFTC="$SWIFTC" bash Scripts/core_smoke.sh
  else
    bash Scripts/core_smoke.sh
  fi
else
  echo "  skip：默认跳过独立 Core 链接冒烟（设置 RUN_CORE_SMOKE=1 可开启）"
fi

echo "ALL CHECKS PASSED"
