#!/usr/bin/env python3
"""Ledger v7.5 本地化迁移 2.0：旧硬编码中文 → String Catalog 批量迁移工具。

用法：
  python3 Scripts/localization_migrate_v75.py --report
  python3 Scripts/localization_migrate_v75.py --export Scripts/localization_queue_v75.json
  # 在 queue 中填写 en 字段后：
  python3 Scripts/localization_migrate_v75.py --merge Scripts/localization_queue_v75.json --write-baseline

迁移规则：
  - 只处理 baseline 中冻结、且尚未进入 Localizable.xcstrings 的旧 UI 中文文案；
  - 只接受非空英文翻译，拒收与中文原文相同的占位翻译；
  - --write-baseline 会从基线中移除已迁移条目，保持棘轮门禁只减不增。
"""
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CATALOG = os.path.join(ROOT, "XiaoManLedger", "Resources", "Localizable.xcstrings")
BASELINE = os.path.join(ROOT, "Scripts", "localization_baseline_v74.json")
sys.path.insert(0, os.path.join(ROOT, "Scripts"))
import localization_audit as audit  # noqa: E402

CJK = re.compile(r"[\u4e00-\u9fff]")


def current_missing():
    cat = audit.load_catalog()
    keys = audit.catalog_keys(cat)
    unique = set()
    for values in audit.scan_swift_literals(keys).values():
        unique |= values
    baseline_raw = json.load(open(BASELINE, encoding="utf-8"))
    baseline = set(baseline_raw.get("keys") or [])
    return sorted((unique & baseline) - keys), baseline_raw


def cmd_report():
    missing, baseline_raw = current_missing()
    print(f"待迁移旧硬编码文案：{len(missing)} 条（基线 {len(baseline_raw.get('keys') or [])} 条）")
    for s in missing[:15]:
        print("  ·", s)
    return 0


def cmd_export(path):
    missing, _ = current_missing()
    with open(path, "w", encoding="utf-8") as f:
        json.dump({"generatedBy": "localization_migrate_v75.py", "count": len(missing), "items": [{"zh": s, "en": ""} for s in missing]}, f, ensure_ascii=False, indent=2)
    print(f"已导出迁移队列：{path} · {len(missing)} 条，请在每条 en 中填写英文翻译后执行 --merge")
    return 0


def cmd_merge(path, write_baseline=False):
    data = json.load(open(path, encoding="utf-8"))
    items = data.get("items") or []
    cat = audit.load_catalog()
    ok, bad = 0, []
    for item in items:
        zh = (item.get("zh") or "").strip()
        en = (item.get("en") or "").strip()
        if not zh or not en or en == zh or not CJK.search(zh):
            bad.append(zh or "<empty>")
            continue
        cat["strings"][zh] = {"extractionState": "manual", "localizations": {"en": {"stringUnit": {"state": "translated", "value": en}}}}
        ok += 1
    with open(CATALOG, "w", encoding="utf-8") as f:
        json.dump(cat, f, ensure_ascii=False, indent=2)
        f.write("\n")
    if write_baseline and ok:
        _, raw = current_missing()
        migrated = {i.get("zh") for i in items if i.get("zh") and i.get("en") and i.get("en").strip() != i.get("zh")}
        raw["keys"] = sorted(set(raw.get("keys") or []) - migrated)
        with open(BASELINE, "w", encoding="utf-8") as f:
            json.dump(raw, f, ensure_ascii=False, indent=2)
            f.write("\n")
    print(f"迁移完成：写入 {ok} 条翻译；跳过 {len(bad)} 条（未填英文或与原文相同）")
    for b in bad[:10]:
        print("  skip:", b)
    return 0 if ok > 0 or not items else 1


def main():
    args = sys.argv[1:]
    if not args or "--report" in args:
        return cmd_report()
    if "--export" in args:
        idx = args.index("--export")
        return cmd_export(args[idx + 1] if idx + 1 < len(args) else os.path.join(ROOT, "Scripts", "localization_queue_v75.json"))
    if "--merge" in args:
        idx = args.index("--merge")
        if idx + 1 >= len(args):
            print("缺少 queue JSON 路径")
            return 1
        return cmd_merge(args[idx + 1], "--write-baseline" in args)
    print(__doc__)
    return 0


if __name__ == "__main__":
    sys.exit(main())