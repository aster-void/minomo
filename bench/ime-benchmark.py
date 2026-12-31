#!/usr/bin/env python3
"""ime-benchmark-system の問題を変換し、公開されているほかの IME の結果と同じ判定で採点して、Markdown の表にする。

    git clone https://github.com/Capitata-dev/ime-benchmark-system <clone>
    nix develop -c bench/ime-benchmark.py <clone>

英文と、空白で区切って打つ英単語混在の問題は、変換の対象外なので測らない。
"""

import json
import subprocess
import sys
from pathlib import Path

SETS = {
    "c3_jaA": "日本語 A",
    "c3_jaB": "日本語 B",
    "c3_jaC": "日本語 C",
    "c3_jactx": "文脈",
    "c3_jaslip": "打ち間違い",
    "c3_postsja": "投稿",
    "ajimee": "AJIMEE",
    "mozc": "Mozc",
    "c3_mixArun": "英混 A",
    "c3_mixBrun": "英混 B",
    "c3_mixCrun": "英混 C",
    "c3_mixsliprun": "英混 打ち間違い",
    "c3_postsmixrun": "英混 投稿",
}
ROOT = Path(__file__).resolve().parent.parent
CONFIG = ROOT / "bench/config.toml"


def convert(rows):
    # 左文脈は 1 行で渡す
    lines = "".join(f"{row.get('context', '')}\t{row['keys']}\n" for row in rows)
    run = subprocess.run(
        [ROOT / "dev.sh", "--convert", "--config", CONFIG],
        input=lines,
        stdout=subprocess.PIPE,
        text=True,
        check=True,
    )
    texts = run.stdout.split("\n")[:-1]
    if len(texts) != len(rows):
        sys.exit(f"{len(rows)} 行を変換した結果が {len(texts)} 行ある")
    return texts


def published(bench, clone):
    """(IME, 問題) ごとの、既定の設定で測った最新の結果"""
    outputs = {}
    for run in sorted((clone / "results").glob("*-real")):
        meta = json.loads((run / "meta.json").read_text())
        if meta.get("changed") or int(meta.get("commit_wait_ms") or 0):
            continue
        for (system, name), texts in bench.load_outputs(run).items():
            outputs[system.removeprefix("real."), name] = texts
    return outputs


def cell(bench, problem, texts, labels):
    if texts is None:
        return "-"
    rows = problem["rows"]
    score = bench.score_posts if problem["kind"] in bench.POST_KINDS else bench.score_sentences
    s, _ = score(rows, texts, labels)
    if s.get("missing"):
        return "-"
    pending = f" ?{s['pending']}" if s["pending"] else ""
    return f"{100 * s['fair'] / s['n']:.1f} ({100 * s['exact'] / s['n']:.1f}){pending}"


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    clone = Path(sys.argv[1])
    sys.path.insert(0, str(clone / "tools"))
    import bench

    sets, labels = bench.load_sets("dev"), bench.load_labels("dev")
    outputs = published(bench, clone)
    texts = iter(convert([row for name in SETS for row in sets[name]["rows"]]))
    for name in SETS:
        outputs["Minomo", name] = {(row["source"], row["id"]): next(texts) for row in sets[name]["rows"]}

    print("正解 % (完全一致 %)。?n は、判定の済んでいない n 件を不正解に数えている\n")
    print("|", " | ".join(["IME", *SETS.values()]), "|")
    print("|", " | ".join(["---"] * (len(SETS) + 1)), "|")
    systems = sorted({system for system, name in outputs if name in SETS}, key=lambda s: (s != "Minomo", s))
    for system in systems:
        cells = [cell(bench, sets[name], outputs.get((system, name)), labels) for name in SETS]
        print("|", " | ".join([system, *cells]), "|")


main()
