#!/usr/bin/env python3
"""Ledger 本地化巡检：
1) 校验 Localizable.xcstrings 中每条词条都有英文翻译；
2) 扫描 Swift 源码中的直接 UI 中文文案（Text / Button / Label / HubHeader / 标题 / 占位符等），
   报告尚未进入 String Catalog 的候选（信息性报告，不阻塞旧页面）。

用法：python3 Scripts/localization_audit.py [--limit 30] [--list]
退出码：String Catalog 有缺翻译时返回 1；其余情况返回 0。
"""
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CATALOG = os.path.join(ROOT, "XiaoManLedger", "Resources", "Localizable.xcstrings")
SCAN_DIRS = [
    os.path.join(ROOT, "XiaoManLedger"),
    os.path.join(ROOT, "WatchApp"),
]
CJK = re.compile(r"[\u4e00-\u9fff]")
UI_CALL = re.compile(
    r'\b(?:Text|Button|Label|HubHeader|GlassPrimaryButton|GlassSecondaryButton|SectionHeader|CandyButton|'
    r'navigationTitle|Toggle|alert|confirmationDialog|accessibilityLabel)\s*\(\s*"((?:[^"\\\n]|\\.)*)"'
)
NAMED_ARG = re.compile(
    r'\b(?:title|subtitle|placeholder|emptyText|hint|message|confirmTitle|buttonTitle)\s*:\s*"((?:[^"\\\n]|\\.)*)"'
)


def load_catalog():
    with open(CATALOG, encoding="utf-8") as f:
        return json.load(f)


def catalog_keys(cat):
    return set((cat.get("strings") or {}).keys())


def check_translations(cat):
    strings = cat.get("strings") or {}
    missing = []
    for key, value in strings.items():
        en = (((value.get("localizations") or {}).get("en") or {}).get("stringUnit") or {}).get("value")
        if not en or not en.strip():
            missing.append(key)
    return len(strings), missing


def scan_swift_literals(keys):
    missing_by_file = {}
    for base in SCAN_DIRS:
        for dirpath, _, filenames in os.walk(base):
            for name in filenames:
                if not name.endswith(".swift"):
                    continue
                path = os.path.join(dirpath, name)
                rel = os.path.relpath(path, ROOT).replace("\\", "/")
                found = set()
                with open(path, encoding="utf-8", errors="ignore") as f:
                    for line in f:
                        stripped = line.lstrip()
                        if stripped.startswith("//") or stripped.startswith("*"):
                            continue
                        for pattern in (UI_CALL, NAMED_ARG):
                            for m in pattern.finditer(line):
                                s = m.group(1)
                                if not CJK.search(s) or "\\(" in s or len(s) > 80:
                                    continue
                                if s not in keys:
                                    found.add(s)
                if found:
                    missing_by_file[rel] = found
    return missing_by_file


def main():
    limit = 30
    if "--limit" in sys.argv:
        idx = sys.argv.index("--limit")
        if idx + 1 < len(sys.argv):
            limit = int(sys.argv[idx + 1])

    cat = load_catalog()
    total, missing = check_translations(cat)
    print(f"String Catalog: {total} 条词条，英文已翻译 {total - len(missing)} / {total}")
    if missing:
        print("缺少英文翻译：")
        for key in missing[:limit]:
            print("  -", key)
        return 1

    keys = catalog_keys(cat)
    missing_by_file = scan_swift_literals(keys)
    unique = set()
    for values in missing_by_file.values():
        unique |= values
    print(f"Swift 直接 UI 中文文案巡检：{len(unique)} 条尚未收录到 String Catalog（旧页面历史硬编码，可继续分批迁移）")
    top_files = sorted(missing_by_file.items(), key=lambda kv: (-len(kv[1]), kv[0]))[:10]
    for rel, values in top_files:
        print(f"  {len(values):3d}  {rel}")
    if unique and "--list" in sys.argv:
        for s in sorted(unique)[:limit]:
            print("   ·", s)
    print("Localization audit completed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())