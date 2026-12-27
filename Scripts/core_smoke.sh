#!/usr/bin/env bash
# Core 纯逻辑冒烟：Linux / macOS 均可，直接用 swiftc 编译 Core/*.swift + 测试入口
set -euo pipefail
cd "$(dirname "$0")/.."
SWIFTC="${SWIFTC:-$(command -v swiftc || true)}"
if [[ -z "$SWIFTC" ]]; then echo "skip：未找到 swiftc"; exit 0; fi
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
# Core 目录里 InvoiceV7 / OfflineFamilyShareV4 / PrivacyVaultV7 / ReportPackV5 依赖 iOS UIKit，
# macOS 命令行 swiftc 无 UIKit，因此冒烟只编译纯 Foundation Core 文件；这些 UIKit 文件由 Xcode iOS 构建覆盖。
CORE_FILES=()
while IFS= read -r f; do
  CORE_FILES+=("$f")
done < <(grep -L '^import UIKit' XiaoManLedger/Core/*.swift)
"$SWIFTC" -swift-version 5 "${CORE_FILES[@]}" Scripts/CoreSmoke/main.swift -o "$TMP/core_smoke"
"$TMP/core_smoke"
