#!/usr/bin/env bash
# Core 纯逻辑冒烟：Linux / macOS 均可，直接用 swiftc 编译 Core/*.swift + 测试入口
set -euo pipefail
cd "$(dirname "$0")/.."
SWIFTC="${SWIFTC:-$(command -v swiftc || true)}"
if [[ -z "$SWIFTC" ]]; then echo "skip：未找到 swiftc"; exit 0; fi
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
"$SWIFTC" -swift-version 5 XiaoManLedger/Core/*.swift Scripts/CoreSmoke/main.swift -o "$TMP/core_smoke"
"$TMP/core_smoke"
