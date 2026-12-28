#!/usr/bin/env python3
"""Ledger v7.5 工程健康报告：大文件拆分清单、模块规模与编译提速建议。

退出码：任何 v7.5 新文件超过 800 行、或缺失关键文件时返回 1。
"""
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SCAN = ["XiaoManLedger", "XiaoManWidgets", "WatchApp", "XiaoManTests", "XiaoManUITests"]
BUDGET = 800


def main():
    rows = []
    for base in SCAN:
        for dirpath, _, names in os.walk(os.path.join(ROOT, base)):
            for n in names:
                if not n.endswith(".swift"):
                    continue
                path = os.path.join(dirpath, n)
                lines = sum(1 for _ in open(path, encoding="utf-8", errors="ignore"))
                rows.append((lines, os.path.relpath(path, ROOT).replace("\\", "/")))
    rows.sort(reverse=True)
    total_files = len(rows)
    total_lines = sum(r[0] for r in rows)
    print(f"Swift 文件：{total_files} 个 · 总行数：{total_lines}")
    print("Top 12 大文件（后续按 Core / Store / Feature 边界继续拆分）：")
    for lines, rel in rows[:12]:
        flag = "  ← 重点拆分" if lines >= 1000 else ""
        print(f"  {lines:5d}  {rel}{flag}")

    v75_files = [r for r in rows if "/V75/" in r[1] or r[1].endswith("V75Engineering.swift") or r[1].endswith("V75RegressionTests.swift") or r[1].endswith("concurrency_audit_v75.py")]
    v75_swift = [r for r in rows if "V75" in r[1]]
    print("v7.5 新增模块：")
    for lines, rel in sorted(v75_swift):
        print(f"  {lines:5d}  {rel}")
        if lines > BUDGET:
            print(f"FAIL：{rel} 超过 {BUDGET} 行，v7.5 新模块必须拆分")
            return 1

    for must in [
        "XiaoManLedger/Core/V75Engineering.swift",
        "XiaoManLedger/Features/Hub/V75/V75StudioView.swift",
        "XiaoManLedger/Features/Hub/V75/V75FeatureViews.swift",
        "XiaoManLedger/Features/Hub/V75/V75SystemViews.swift",
        "XiaoManWidgets/LedgerV75Widgets.swift",
        "XiaoManTests/V75RegressionTests.swift",
    ]:
        if not os.path.exists(os.path.join(ROOT, must)):
            print("FAIL 缺少", must)
            return 1

    print("工程健康检查通过：v7.5 新模块全部 ≤ 800 行且按 Core / Feature / Test 拆分。")
    return 0


if __name__ == "__main__":
    sys.exit(main())