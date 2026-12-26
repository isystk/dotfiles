#!/usr/bin/env python3
"""台本とファクト台帳の文字列照合（補助検査）。

使い方: fact_check.py <台本.md または 本文.md> <出典メモ.md>
照合対象は、表の「ナレーション」「画面の文字」の行。表がなければ「## 本文」の節。
一致は意味の裏付けにならないため、結果を合否の根拠にしない。
"""
import re
import sys
import unicodedata

NUM = re.compile(r"\d+(?:\.\d+)?(?:年|月|日|万|億|兆|割|%|倍|件|人|円|ドル|位|分の\d+|分)*")
CELL_SEP = re.compile(r"(?<!\\)\|")  # エスケープされた \| は区切りにしない
TABLE_ROWS = ("| ナレーション", "| 画面の文字")


def numbers(text):
    """全角・半角と桁区切りの違いをそろえて、数字語の集合を返す。"""
    text = unicodedata.normalize("NFKC", text)
    text = re.sub(r"(?<=\d),(?=\d{3})", "", text)
    return set(NUM.findall(re.sub(r"[ \t]+", "", text)))


def target_lines(script):
    """照合対象の文章を返す。対象が見つからなければ None。"""
    rows = [line for line in script.splitlines() if line.startswith(TABLE_ROWS)]
    if rows:
        # 内容セルに生の | があっても、行末まで内容として扱う
        return [c for row in rows for c in CELL_SEP.split(row.rstrip().removesuffix("|"), maxsplit=2)[2:]]
    section = re.search(r"^## 本文[ \t]*$(.*?)(?=^## |\Z)", script, re.M | re.S)
    if not section:
        return None
    # 見出し（場面番号）と根拠の行は、読み上げる文章ではないので除く
    return [re.sub(r"F\d+", "", line) for line in section[1].splitlines()
            if not line.lstrip().startswith(("#", "根拠:", "根拠："))]


def check(script, notes):
    """照合結果を返す。照合対象が見つからなければ None。"""
    body = target_lines(script)
    if body is None:
        return None
    ledger = {}  # ID -> 台本で使う事実
    for line in notes.splitlines():
        cells = [c.strip() for c in CELL_SEP.split(line)]
        if len(cells) > 2 and re.fullmatch(r"F\d+", cells[1]):
            ledger[cells[1]] = cells[2]
    used = set(re.findall(r"F\d+", script))
    facts = numbers("\n".join(ledger.values()))
    return {
        "台帳にないID": sorted(used - ledger.keys()),
        "台本で使われていない台帳ID": sorted(ledger.keys() - used),
        "台帳の事実にない数字語": sorted(numbers("\n".join(body)) - facts),
    }


def main(argv):
    if len(argv) != 3:
        print(__doc__, file=sys.stderr)
        return 2
    with open(argv[1], encoding="utf-8") as s, open(argv[2], encoding="utf-8") as n:
        result = check(s.read(), n.read())
    if result is None:
        print("「| ナレーション」の行も「## 本文」の節もありません。台本の形式を確認してください。", file=sys.stderr)
        return 1
    for label, items in result.items():
        print(f"{label}: {items}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
