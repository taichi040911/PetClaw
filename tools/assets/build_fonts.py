#!/usr/bin/env python3
"""PetClaw に同梱するフォントを作る。

Web 版には OS のフォントが無いので、同梱しない文字は全部「豆腐」になる。
  本文      DotGothic16（OFL 1.1）…… 日本語は利用者の命名や AI の会話で何が来るか分からないので、削らずに全部入れる
  絵文字    Noto Color Emoji（OFL 1.1）…… 全部だと 10MB あるので、使う分とよく使う分だけに絞る
  記号      Noto Sans Symbols 2（OFL 1.1）…… 上の 2 つに無い記号だけ

使い方: python3 tools/assets/build_fonts.py <DotGothic16.ttf> <NotoColorEmoji.ttf> <NotoSansSymbols2.ttf>
"""
import os, re, subprocess, sys, glob
from fontTools.ttLib import TTFont

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "godot_project"))
OUT = os.path.join(ROOT, "assets", "fonts")

# 会話や投稿で AI・利用者が打ちそうな絵文字（コードに直書きが無くても入れておく）
COMMON = ("😀😃😄😁😆😅😂🤣😊😇🙂🙃😉😌😍🥰😘😗😙😚😋😛😝😜🤪🤨🧐🤓😎🥳😏😒😞😔😟😕🙁😣😖😫😩🥺😢😭😤😠😡🤯😳🥵🥶😱😨😰😥😓🤗🤔🤭🤫😶😐😑😬🙄😯😦😧😮😲🥱😴🤤😪😵"
          "🤐🥴🤢🤮🤧😷🤒🤕👻💀👽🤖😺😸😹😻😼😽🙀😿😾🐶🐱🐭🐹🐰🦊🐻🐼🐨🐯🦁🐮🐷🐸🐵🙈🙉🙊🐒🐔🐧🐦🐤🐣🐥🦆🦉🦇🐺🐗🐴🦄🐝🐛🦋🐌🐞🐜🐢🐍🦎🐙🦑🦀🐡🐠🐟🐬🐳🐋🦈🐊"
          "🌵🎄🌲🌳🌴🌱🌿☘🍀🍃🍂🍁🍄🌾💐🌷🌹🥀🌺🌸🌼🌻🌞🌝🌛🌜🌚🌕🌙🌎🌍🌏💫⭐🌟✨⚡☄💥🔥🌈☀🌤⛅☁🌧⛈🌩❄☃⛄💨💧💦☔🌊"
          "🍏🍎🍐🍊🍋🍌🍉🍇🍓🍒🍑🥭🍍🥝🍅🥑🥕🌽🍞🧀🥚🍳🥞🍗🍖🍔🍟🍕🍙🍚🍘🍥🍡🍧🍨🍦🍰🎂🍮🍭🍬🍫🍿🍩🍪🥛🍼🍵☕"
          "⚽🏀🏈⚾🎾🎯🎮🎲🎵🎶🎤🎧🎁🎈🎉🎊🏆🥇🥈🥉🏅❤🧡💛💚💙💜🖤🤍🤎💔❣💕💞💓💗💖💘💝💟👍👎👌✌🤞👋🤚✋👏🙌🙏💪👀👁💤💬💭🗯❗❓‼⁉💯✅❌⭕🔔🔕🎀🏠🚀⏰⏳🗝🔑🔒📷📖✏📝")


def used_characters() -> set[str]:
    """コードと画面の文字列に実際に出てくる文字を集める（コメントは除く）"""
    chars: set[str] = set()
    files = glob.glob(os.path.join(ROOT, "scripts", "**", "*.gd"), recursive=True) + glob.glob(os.path.join(ROOT, "scenes", "*.tscn"))
    for path in files:
        for line in open(path, encoding="utf-8"):
            if path.endswith(".gd") and line.lstrip().startswith("#"):
                continue
            for s in re.findall(r'"([^"\\]*(?:\\.[^"\\]*)*)"', line):
                chars.update(c for c in s if ord(c) > 0x7E)
    return chars


def subset(src: str, dst: str, chars: set[str], extra: list[str]) -> None:
    listing = dst + ".unicodes.txt"
    with open(listing, "w") as f:
        f.write("\n".join(f"U+{ord(c):04X}" for c in sorted(chars)))
    subprocess.run([sys.executable, "-m", "fontTools.subset", src, f"--unicodes-file={listing}", f"--output-file={dst}",
                    "--no-hinting", "--name-IDs=*", "--notdef-outline", *extra], check=True)
    os.remove(listing)


def main(body: str, emoji: str, symbols: str) -> None:
    os.makedirs(OUT, exist_ok=True)
    body_map, emoji_map, sym_map = (TTFont(p).getBestCmap() for p in (body, emoji, symbols))
    used = used_characters()
    # 絵文字として見せたい文字は、本文フォントに白黒の字形があっても色つきを使う対象にはしない（Godot は先頭のフォントを優先する）
    need_emoji = {c for c in (used | set(COMMON)) if ord(c) in emoji_map and ord(c) not in body_map}
    need_sym = {c for c in used if ord(c) not in body_map and ord(c) not in emoji_map and ord(c) in sym_map}
    missing = {c for c in used if ord(c) not in body_map and ord(c) not in emoji_map and ord(c) not in sym_map} - {"\ufe0f", "\u200d"}
    with open(body, "rb") as s, open(os.path.join(OUT, "DotGothic16-Regular.ttf"), "wb") as d:
        d.write(s.read())
    subset(emoji, os.path.join(OUT, "NotoColorEmoji-PetClaw.ttf"), need_emoji, ["--passthrough-tables"])
    if need_sym:
        subset(symbols, os.path.join(OUT, "NotoSansSymbols2-PetClaw.ttf"), need_sym, [])
    print(f"コードで使う文字 {len(used)} / 絵文字 {len(need_emoji)} / 記号 {len(need_sym)} / どのフォントにも無い {len(missing)} {''.join(sorted(missing))}")
    for f in sorted(os.listdir(OUT)):
        print(f"  {f}  {os.path.getsize(os.path.join(OUT, f)) / 1024:.0f} KB")


if __name__ == "__main__":
    main(*sys.argv[1:4])
