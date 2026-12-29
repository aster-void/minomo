# /// script
# requires-python = "==3.12.*"
# dependencies = ["sudachipy==0.6.10", "sudachidict_core==20250515"]
# ///
"""出典・yomi.tsv・extra.tsv から emoji.tsv を生成する。

    uv run --script build.py            sources/ に無い出典を取得し、emoji.tsv を書く
    uv run --script build.py --sample N 機械変換した「語<TAB>読み」を N 件、乱数の種を固定して表示する

検査に失敗したら、emoji.tsv を書かずに終了コード 1 で終わる。
"""

import collections
import hashlib
import json
import random
import re
import subprocess
import sys
import unicodedata
from pathlib import Path

from sudachipy import dictionary

HERE = Path(__file__).resolve().parent
RAW = "https://raw.githubusercontent.com"
CLDR = f"{RAW}/unicode-org/cldr-json/49.1.0/cldr-json"
EMOJIBASE = f"{RAW}/milesj/emojibase/eccb5b07e696cc06fc0903ceaf5f17e132a86461/packages/data"
# ファイル名: (URL, sha256)
SOURCES = {
    "emoji-test.txt": (
        "https://unicode.org/Public/18.0.0/emoji/emoji-test.txt",
        "8f3735cda1f92a779d78af67cf86066bb1f07143dc22f2ac29394d9bc57ab21a",
    ),
    "cldr-ja-annotations.json": (
        f"{CLDR}/cldr-annotations-full/annotations/ja/annotations.json",
        "e42dacabf2eee0aab36c168c995efeaf8add896f8940c5ee86a809d85c2816e7",
    ),
    "cldr-ja-annotationsDerived.json": (
        f"{CLDR}/cldr-annotations-derived-full/annotationsDerived/ja/annotations.json",
        "3d83cf7e4093f7fe77055dc21b1a3a65cd8f48a0249127552d58d3b058dbe4cd",
    ),
    "cldr-en-annotations.json": (
        f"{CLDR}/cldr-annotations-full/annotations/en/annotations.json",
        "6b6b6e0e5f211bc31cf3fa39f385d80dea6cd19ee19bbc6db9071fce3ae5d360",
    ),
    "cldr-en-annotationsDerived.json": (
        f"{CLDR}/cldr-annotations-derived-full/annotationsDerived/en/annotations.json",
        "7aad034f689cb6553f8d7366bfee8c4ea2818c7776907bc5118aab575223dea3",
    ),
    "mozc.tsv": (
        f"{RAW}/google/mozc/83e3c2bc7dd937cdfaeefc12dffce68a1e4a58bb/src/data/emoji/emoji_data.tsv",
        "cd469564e1cc4e5ec4dc4035cde38568e86da4528849ca7374c96bf628160572",
    ),
    "gemoji.json": (
        f"{RAW}/github/gemoji/fadaeaf1f1a9be82b321316a6c5502e43138b2f6/db/emoji.json",
        "b174ae2aeb321b52f64adb9ff412f966a7f338839d780784dd15dcad702c2dd6",
    ),
    "iamcal.json": (
        f"{RAW}/iamcal/emoji-data/e77759c296ed37beb0dbd63908b43d8619509c6d/emoji.json",
        "8736d721991e48c41c57acc46b65e5d32258a45e4bcdebcc6012f420f81e775d",
    ),
    "emojibase-joypixels.json": (
        f"{EMOJIBASE}/en/shortcodes/joypixels.raw.json",
        "108deabd65f1a227c3413dfd5ce43701d782f2eb2c2f2b568343597c3ed16212",
    ),
    "emojibase-emojibase.json": (
        f"{EMOJIBASE}/en/shortcodes/emojibase.raw.json",
        "fccd67717a212222b58256337447766cb741ae8a3c88da43d7ba41aaa33d0f2f",
    ),
    "emojilib.json": (
        f"{RAW}/muan/emojilib/b4da69426d5dc6e8c8c02c09b163ff3e7160b316/dist/emoji-en-US.json",
        "7974e9162e1505aa1b02d07a04e4eefa5c51864d6c32e477121c635201e2eca2",
    ),
}

HEADER = """\
# build.py が生成する。読みは extra.tsv と yomi.tsv で直す
# 絵文字<TAB>説明<TAB>読み<TAB>`\\` に続ける綴り<TAB>綴りの予測だけに使うキーワード
# 後ろの 3 列は空白区切りで、その絵文字を中心的に表すものから並べる。1 つの綴りは、1 つの絵文字だけに書く
# 肌の色を選んだ絵文字は含まない
"""
KANA = re.compile(r"[ぁ-ゖー]+")
KANJI = re.compile(r"[一-鿿々]")
VU = {"ゔぁ": "ば", "ゔぃ": "び", "ゔぇ": "べ", "ゔぉ": "ぼ", "ゔ": "ぶ"}


def fetch():
    for name, (url, sha) in SOURCES.items():
        path = HERE / "sources" / name
        if not path.exists():
            path.parent.mkdir(exist_ok=True)
            # uv の Python は、NixOS の CA 証明書を見つけられない
            subprocess.run(["curl", "-sfL", "-o", path, url], check=True)
        if hashlib.sha256(path.read_bytes()).hexdigest() != sha:
            sys.exit(f"sha256 が一致しない: {path}")


def load(name):
    return json.loads((HERE / "sources" / name).read_text())


def rows(path):
    for line in path.read_text().splitlines():
        if line and not line.startswith("# "):
            yield line.split("\t")


def bare(emoji):
    """出典ごとに U+FE0F の有無が違うので、照合には U+FE0F を除いた列を使う"""
    return emoji.replace("\ufe0f", "")


def hira(s):
    return "".join(chr(ord(c) - 0x60) if "ァ" <= c <= "ヶ" else c for c in s)


def emoji_list():
    """emoji-test.txt の順。(絵文字, 英語名)"""
    pattern = re.compile(r"[0-9A-F ]+?\s*; fully-qualified\s*# (\S+) E[\d.]+ (.*)")
    for line in (HERE / "sources/emoji-test.txt").read_text().splitlines():
        m = pattern.match(line)
        if m and "skin tone" not in m[2]:
            yield m[1], m[2]


def cldr(lang):
    table = {}
    for kind in ("annotations", "annotationsDerived"):
        for emoji, v in load(f"cldr-{lang}-{kind}.json")[kind]["annotations"].items():
            table[bare(emoji)] = v
    return table


class Yomi:
    """日本語の語 → ひらがなの読みの列"""

    def __init__(self):
        self.tokenizer = dictionary.Dictionary(dict="core").create()
        self.fixed = {}
        self.fixed_for = {}
        self.used = set()
        self.converted = {}
        for word, reading, *emojis in rows(HERE / "yomi.tsv"):
            if emojis:
                for e in emojis[0].split():
                    self.fixed_for[word, bare(e)] = reading.split()
            else:
                self.fixed[word] = reading.split()

    def __call__(self, word, emoji):
        word = unicodedata.normalize("NFKC", word).strip().replace("〜", "~")
        for table, key in ((self.fixed_for, (word, emoji)), (self.fixed, word)):
            if key in table:
                self.used.add(key)
                return table[key]
        if m := re.fullmatch(r"(\d+)(?::(00|30)|時(半|30分)?)", word):
            hour = "れい いち に さん よ ご ろく しち はち く じゅう じゅういち じゅうに".split()[int(m[1])] + "じ"
            alt = ["ななじ"] if m[1] == "7" else []
            if m[2] == "30" or m[3]:
                return [h + t for h in [hour, *alt] for t in ("はん", "さんじゅっぷん")]
            return [hour, *alt]
        if m := re.fullmatch(r"囲み数字: (.*)", word):
            return ["かこみすうじ"]
        if m := re.fullmatch(r"旗: (.*)", word):
            return [r + s for r in self(m[1], emoji) for s in ("", "のはた")]
        if m := re.fullmatch(r"(.*): 右向き", word):
            return ["みぎむきの" + r for r in self(m[1], emoji)]
        if m := re.fullmatch(r"(大人|女性|男性): (.*)", word):
            return [f"{hair}の{who}" for hair in self(m[2], emoji) for who in self(m[1], emoji)]
        if re.match(r"(家族|2人でキス|カップルとハート): ", word):
            return []  # Mozc の読み (「じょせいとおんなのこのかぞく」) を使う
        if m := re.fullmatch(r"(.*?)\s*\((.*)\)", word):
            return self(m[1], emoji) + self(m[2], emoji)
        plain = re.sub(r"[・、/ ]", "", word)
        if KANJI.search(plain):
            reading = hira("".join(
                m.surface() if KANA.fullmatch(hira(m.surface())) else m.reading_form()
                for m in self.tokenizer.tokenize(plain)))
            self.converted[word] = reading
        else:
            reading = hira(plain)
        return [reading]


def english(names):
    out = {}
    for name in names:
        s = unicodedata.normalize("NFKD", name.lower().replace("’", "'"))
        s = "".join(c for c in s if not unicodedata.combining(c)).replace("ß", "ss")
        s = re.sub(r"[_\s]+", "-", re.sub(r"[():,“”\"!?]", " ", s).strip())
        # :D のような顔文字と、日本語などの語は除く
        if re.fullmatch(r"[+-]?[a-z0-9][a-z0-9.&'’/+#-]*", s):
            out[s] = None
    return list(out)


def as_list(v):
    return [v] if isinstance(v, str) else v or []


def shortcodes_and_keywords():
    codes, words = collections.defaultdict(list), collections.defaultdict(list)
    from_hex = lambda h: bare("".join(chr(int(c, 16)) for c in h.split("-")))
    for g in load("gemoji.json"):
        codes[bare(g["emoji"])] += g["aliases"]
        words[bare(g["emoji"])] += g["tags"]
    for i in load("iamcal.json"):
        codes[from_hex(i["unified"])] += i["short_names"]
    for name in ("joypixels", "emojibase"):
        for h, v in load(f"emojibase-{name}.json").items():
            codes[from_hex(h)] += as_list(v)
    for e, v in cldr("en").items():
        words[e] += v.get("tts", []) + v.get("default", [])
    for e, v in load("emojilib.json").items():
        words[bare(e)] += v
    return codes, words


def split_names(rows):
    """[(shortcode と正式名, キーワード)] を、[(綴り, キーワード)] にする。

    同じ shortcode を持つ絵文字が複数あれば、並びの最も前にある絵文字だけの綴りにする。
    2 文字以下の shortcode は、ほとんどが国の符号 (`no`・`to`) で、ローマ字と区別できないので、ほかに無いときだけ綴りにする。
    """
    owner = {}
    for i, (codes, _) in enumerate(rows):
        for position, name in enumerate(codes):
            owner[name] = min(owner.get(name, (position, i)), (position, i))
    for i, (codes, words) in enumerate(rows):
        owned = [n for n in codes if owner[n][1] == i]
        # 英字で始まらない綴り (`+1`) は、予測を引けないので代表にしない
        names = sorted([n for n in owned if len(n) > 2] or owned, key=lambda n: not n[0].isalpha())
        yield names, [n for n in dict.fromkeys(codes + words) if n not in names and len(n) > 1]


def variants(reading):
    yield reading
    if "ゔ" in reading:
        for a, b in VU.items():
            reading = reading.replace(a, b)
        yield reading


def build():
    errors = []
    yomi, ja = Yomi(), cldr("ja")
    codes, words = shortcodes_and_keywords()
    mozc = {bare(r[1]): r[2].split() for r in rows(HERE / "sources/mozc.tsv") if len(r) == 7}
    emojis = list(emoji_list())
    known = {bare(e) for e, _ in emojis}

    extra = collections.defaultdict(list)
    for es, readings in rows(HERE / "extra.tsv"):
        for e in es.split():
            if bare(e) not in known:
                errors.append(f"extra.tsv: 一覧に無い絵文字 {e}")
            if bare(e) in extra:
                errors.append(f"extra.tsv: 重複した絵文字 {e}")
            extra[bare(e)] += readings.split()
    for e, readings in extra.items():
        for r in readings:
            if not KANA.fullmatch(r) or len(r) < 2:
                errors.append(f"extra.tsv: 読みが不正 {e} {r}")

    split = split_names([
        (english(codes[bare(e)] + [name]), english(words[bare(e)])) for e, name in emojis])
    table = []
    for (emoji, _), (names, keywords) in zip(emojis, split):
        key = bare(emoji)
        note = ja.get(key, {})
        title = (note.get("tts") or [""])[0]
        # 説明の読みを先頭に置く
        found = {}
        for item in (
            [r for w in note.get("tts", []) + note.get("default", []) for r in yomi(w, key)]
            + [r for w in mozc.get(key, []) if KANA.fullmatch(hira(w)) for r in yomi(w, key)]
            + extra.get(key, [])
            + (["こっき"] if title.startswith("旗: ") else [])
        ):
            for r in variants(item):
                if len(r) >= 2:
                    found[r] = None
        title = re.sub(r"^旗: (.*)", r"\1の旗", title)
        table.append((emoji, title, list(found), names, keywords))

    unused = (set(yomi.fixed) | set(yomi.fixed_for)) - yomi.used
    if unused:
        errors.append(f"yomi.tsv: 使われない語 {sorted(map(str, unused))}")
    return table, errors, yomi


def check(table):
    seen = set()
    for emoji, title, readings, names, keywords in table:
        if bare(emoji) in seen:
            yield f"重複した絵文字 {emoji}"
        seen.add(bare(emoji))
        if not title or "\t" in title:
            yield f"日本語の説明が不正 {emoji} {title!r}"
        if not readings:
            yield f"読みが無い {emoji}"
        if not names:
            yield f"綴りが無い {emoji}"
        for r in readings:
            if not KANA.fullmatch(r):
                yield f"ひらがなでない読み {emoji} {r}"
            if len(r) < 2:
                yield f"1 文字の読み {emoji} {r}"
        for column in (readings, names, keywords):
            if len(set(column)) != len(column):
                yield f"重複 {emoji} {column}"
        for e in names + keywords:
            if re.search(r"[A-Z_\s]|[^\x21-\x7e]", e):
                yield f"英語名が不正 {emoji} {e}"
    missing = {bare(e) for e, _ in emoji_list()} - seen
    if missing:
        yield f"欠けた絵文字 {missing}"


def main():
    fetch()
    table, errors, yomi = build()
    if sys.argv[1:2] == ["--sample"]:
        words = sorted(yomi.converted)
        for w in random.Random(1).sample(words, int(sys.argv[2])):
            print(w, yomi.converted[w], sep="\t")
        return
    errors += check(table)
    if errors:
        sys.exit("\n".join(errors))
    lines = ["\t".join([emoji, title, *map(" ".join, columns)]) for emoji, title, *columns in table]
    (HERE / "emoji.tsv").write_text(HEADER + "".join(f"{line}\n" for line in lines))


if __name__ == "__main__":
    main()
