#!/usr/bin/env bash
# v3.7 性能基准：1 万笔流水核心路径（Linux / macOS）
set -euo pipefail
cd "$(dirname "$0")/.."
SWIFTC="${SWIFTC:-$(command -v swiftc || true)}"
if [[ -z "$SWIFTC" ]]; then echo "skip：未找到 swiftc"; exit 0; fi
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
"$SWIFTC" -O -swift-version 5 XiaoManLedger/Core/*.swift Scripts/CoreBench/main.swift -o "$TMP/core_bench"
"$TMP/core_bench"
