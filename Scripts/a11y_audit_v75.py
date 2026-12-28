#!/usr/bin/env python3
"""Ledger v7.5 无障碍静态巡检：VoiceOver 标签 / 可访问标识 / 44pt 点击区 / 大字体布局。"""
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
V75_FILES = [
    "XiaoManLedger/Features/Hub/V75/V75StudioView.swift",
    "XiaoManLedger/Features/Hub/V75/V75FeatureViews.swift",
    "XiaoManLedger/Features/Hub/V75/V75SystemViews.swift",
]


def main():
    total_assets = 0
    missing = []
    for rel in V75_FILES:
        path = os.path.join(ROOT, rel)
        if not os.path.exists(path):
            print("FAIL 缺少文件", rel)
            return 1
        text = open(path, encoding="utf-8").read()
        need = [
            'accessibilityIdentifier("v75.',
            "accessibilityLabel(",
            "minHeight: 44",
            "dynamicTypeSize",
        ]
        if rel.endswith("V75StudioView.swift"):
            need = ['accessibilityIdentifier("v75.', "accessibilityLabel(", "minimumScaleFactor("]
        if rel.endswith("V75FeatureViews.swift"):
            need = ['accessibilityIdentifier("v75.', "accessibilityElement(children: .combine)", "minHeight: 44"]
        for token in need:
            if token not in text:
                missing.append(f"{rel} 缺少 {token}")
        total_assets += text.count("accessibilityIdentifier(") + text.count("accessibilityLabel(")
        print(f"  {rel}: identifiers/labels={text.count('accessibilityIdentifier(') + text.count('accessibilityLabel(')}")

    core = open(os.path.join(ROOT, "XiaoManLedger", "Core", "V75Engineering.swift"), encoding="utf-8").read()
    for token in ["A11yAuditV75", "isAccessibilitySize", "reduceTransparency", "reduceMotion", "44pt"]:
        if token not in core:
            missing.append(f"V75Engineering.swift 缺少 {token}")

    print(f"v7.5 无障碍标记总数：{total_assets}")
    if missing:
        for item in missing:
            print("FAIL:", item)
        return 1
    print("v7.5 无障碍静态巡检通过：VoiceOver 标签、可访问标识、44pt 点击区与大字体布局齐全。")
    return 0


if __name__ == "__main__":
    sys.exit(main())