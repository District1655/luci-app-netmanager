#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""更新日志裁剪（v1.8.25）。

规则：docs/CHANGELOG.md 固定只保留最近 N 版（默认 3 版），超出的历史版本
自动挪到 docs/CHANGELOG-archive.md（按版本倒序、按标题去重，可重复执行）。

调用位置：
    - 发版前本地：python tools/bump_version.py 1.9.0（内部会顺手跑一遍）
    - CI：build.yml 补完更新日志后自动跑一遍，有变化就提交（[skip ci]）
    - 手动：python tools/trim_changelog.py --keep 3

用法：
    python tools/trim_changelog.py            # 裁剪到 3 版
    python tools/trim_changelog.py --keep 5   # 临时改保留数量
    python tools/trim_changelog.py --dry-run  # 只看会挪哪些，不写文件
"""
import argparse
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CHANGELOG = ROOT / "docs/CHANGELOG.md"
ARCHIVE = ROOT / "docs/CHANGELOG-archive.md"

HEADING_RE = re.compile(r"^### v\d+\.\d+\.\d+.*$", re.M)
ARCHIVE_HEADER = """# 更新日志归档

> `docs/CHANGELOG.md` 只保留最近 3 个版本，这里存放被挤出的更早版本。
> 由 `tools/trim_changelog.py` 自动维护，按版本倒序排列，勿手工调整顺序。

"""


def split_sections(doc: str):
    """拆成 (头部, [版本段...])；版本段以 '### vX.Y.Z' 开头。"""
    matches = list(HEADING_RE.finditer(doc))
    if not matches:
        return doc.rstrip() + "\n", []
    header = doc[: matches[0].start()]
    sections = []
    for i, m in enumerate(matches):
        end = matches[i + 1].start() if i + 1 < len(matches) else len(doc)
        sections.append(doc[m.start():end].rstrip() + "\n")
    return header, sections


def heading_of(section: str) -> str:
    return section.split("\n", 1)[0].strip()


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--keep", type=int, default=3, help="保留最近几个版本（默认 3）")
    ap.add_argument("--dry-run", action="store_true", help="只打印不写文件")
    args = ap.parse_args()

    if args.keep < 1:
        print("✗ --keep 必须 >= 1")
        return 2
    if not CHANGELOG.is_file():
        print("✗ 找不到 docs/CHANGELOG.md")
        return 1

    doc = CHANGELOG.read_text(encoding="utf-8").replace("\r\n", "\n")
    header, sections = split_sections(doc)

    if len(sections) <= args.keep:
        print("无需裁剪：当前 %d 版，保留上限 %d" % (len(sections), args.keep))
        return 0

    keep_secs = sections[: args.keep]
    old_secs = sections[args.keep:]

    archive_doc = ""
    archive_header = ARCHIVE_HEADER
    archive_secs = []
    if ARCHIVE.is_file():
        archive_doc = ARCHIVE.read_text(encoding="utf-8").replace("\r\n", "\n")
        archive_header, archive_secs = split_sections(archive_doc)

    # archive 顶部始终是「最新被归档的」，把本次挤出的插到最前面，并按标题去重
    seen = {heading_of(s) for s in archive_secs}
    new_old = [s for s in old_secs if heading_of(s) not in seen]
    merged = new_old + [s for s in archive_secs if heading_of(s) not in {heading_of(x) for x in new_old}]

    if args.dry_run:
        print("将保留：%s" % "、".join(heading_of(s).replace("### ", "") for s in keep_secs))
        print("将归档：%s" % "、".join(heading_of(s).replace("### ", "") for s in new_old))
        return 0

    CHANGELOG.write_text(header.rstrip() + "\n\n" + "\n".join(keep_secs), encoding="utf-8", newline="\n")
    ARCHIVE.write_text(
        archive_header.rstrip() + "\n\n" + "\n".join(merged),
        encoding="utf-8",
        newline="\n",
    )
    print("✓ CHANGELOG 保留 %d 版；新归档 %d 版，归档文件共 %d 版"
          % (len(keep_secs), len(new_old), len(merged)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
