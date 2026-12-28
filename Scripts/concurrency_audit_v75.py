#!/usr/bin/env python3
"""Ledger v7.5 Swift 严格并发审计。

检查项：
1) 工程是否启用 SWIFT_STRICT_CONCURRENCY = complete；
2) 是否引入 @unchecked Sendable / nonisolated(unsafe) 等绕过并发检查的写法（出现即失败）；
3) 统计 @MainActor、Task.detached、DispatchQueue 等并发点，输出审计摘要；
4) 校验 v7.5 Core 引擎存在且纯值类型均声明 Sendable。
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DIRS = ["XiaoManLedger", "XiaoManWidgets", "WatchApp", "XiaoManTests", "XiaoManUITests"]
UNSAFE = re.compile(r"@unchecked\s+Sendable|nonisolated\(unsafe\)")


def swift_files():
    for base in DIRS:
        for dirpath, _, names in os.walk(os.path.join(ROOT, base)):
            for n in names:
                if n.endswith(".swift"):
                    yield os.path.join(dirpath, n)


def main():
    pbx = open(os.path.join(ROOT, "XiaoManLedger.xcodeproj", "project.pbxproj"), encoding="utf-8").read()
    strict_complete = pbx.count("SWIFT_STRICT_CONCURRENCY = complete;")
    print(f"SWIFT_STRICT_CONCURRENCY = complete 配置数：{strict_complete}")
    if strict_complete < 14:
        print("FAIL：至少 14 个 target 配置需要启用 complete 严格并发检查")
        return 1

    unsafe = []
    counts = {"MainActor": 0, "Task.detached": 0, "DispatchQueue": 0, "Sendable": 0, "Task {": 0}
    static_mutable = []
    for path in swift_files():
        rel = os.path.relpath(path, ROOT).replace("\\", "/")
        text = open(path, encoding="utf-8", errors="ignore").read()
        for i, line in enumerate(text.splitlines(), 1):
            if UNSAFE.search(line):
                unsafe.append(f"{rel}:{i}: {line.strip()[:120]}")
            if "@MainActor" in line:
                counts["MainActor"] += 1
            if "Task.detached" in line:
                counts["Task.detached"] += 1
            if "DispatchQueue" in line:
                counts["DispatchQueue"] += 1
            if "Sendable" in line:
                counts["Sendable"] += 1
            if "Task {" in line or "Task{" in line:
                counts["Task {"] += 1
            # 顶层存储型可变全局变量（含 = 且不是计算属性 / local）
            if re.match(r"^\s*(?:public\s+|internal\s+|private\s+|fileprivate\s+)?static\s+var\s+\w+", line) and "=" in line and "{" not in line:
                static_mutable.append(f"{rel}:{i}: {line.strip()[:120]}")

    print("并发原语统计：" + " · ".join(f"{k} {v}" for k, v in counts.items()))
    print(f"存储型 static var：{len(static_mutable)} 处")
    for item in static_mutable[:10]:
        print("  ·", item)

    core = os.path.join(ROOT, "XiaoManLedger", "Core", "V75Engineering.swift")
    if not os.path.exists(core):
        print("FAIL：缺少 v7.5 Core 引擎")
        return 1
    core_text = open(core, encoding="utf-8").read()
    for t in ["CompatibilityReportV75", "CoachReportV75", "BackupRotationPlanV75", "SyncCheckV75", "SystemActionV75", "A11yItemV75"]:
        if t not in core_text or not re.search(rf"struct\s+{t}\s*:[^\{{]*Sendable", core_text):
            print(f"FAIL：{t} 未声明 Sendable")
            return 1

    if unsafe:
        print("FAIL：发现绕过严格并发检查的写法：")
        for u in unsafe:
            print("  -", u)
        return 1

    print("Swift 严格并发审计通过：complete 已启用，0 处 @unchecked Sendable / nonisolated(unsafe)，v7.5 引擎值为 Sendable。")
    return 0


if __name__ == "__main__":
    sys.exit(main())