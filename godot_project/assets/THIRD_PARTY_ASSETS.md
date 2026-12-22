# 同梱している外部素材（出どころと規約）

2026-12-23 に追加。すべて商用利用でき、購入も契約もしていません。
原本と取得記録（URL・sha256・取得日）は Mac の `~/GameAssets/Audio/opengameart/2026-12-23/` と `~/GameAssets/Audio/Kenney/` にあります。

## フォント（`assets/fonts/`・SIL Open Font License 1.1）

OFL は「フォント単体で売らない」「規約の文を一緒に配る」が条件です。ゲームに入れて売るのは問題ありません。規約の文は同じフォルダの `OFL-*.txt` です。

| ファイル | 元 | 使いみち | 加工 |
|---|---|---|---|
| `DotGothic16-Regular.ttf` | DotGothic16（The DotGothic16 Project Authors / Fontworks Inc.）https://github.com/fontworks-fonts/DotGothic16 | 本文（かな・漢字・英数） | なし |
| `NotoColorEmoji-PetClaw.ttf` | Noto Color Emoji（Google）https://github.com/googlefonts/noto-emoji | 絵文字 | 使う絵文字だけに絞った（10.2 MB → 0.9 MB） |
| `NotoSansSymbols2-PetClaw.ttf` | Noto Sans Symbols 2（The Noto Project Authors）https://github.com/notofonts/symbols | 上の2つに無い記号 | 使う記号だけに絞った |

作り直すとき: `python3 tools/assets/build_fonts.py <DotGothic16.ttf> <NotoColorEmoji.ttf> <NotoSansSymbols2.ttf>`
（コードや画面に新しい絵文字を足したら作り直す。足りないと `tests/test_assets.tscn` が落ちて知らせます）

## 効果音（`assets/audio/se/`・CC0 1.0）

CC0 は表記の義務がありませんが、感謝の表記としてクレジットに載せるのがおすすめです。

| ファイル | 元の音 | 作者 | 配布ページ |
|---|---|---|---|
| `tap_1, tap_2` | pluck_001, pluck_002 | Kenney | https://kenney.nl/assets/interface-sounds |
| `ui_open_1, ui_close_1` | drop_002, drop_003 | Kenney | https://kenney.nl/assets/interface-sounds |
| `egg_tap_1〜3` | impactWood_light_000〜002 | Kenney | https://kenney.nl/assets/impact-sounds |
| `hatch_1, level_up_1, sad_1` | jingles_PIZZI02, PIZZI15, PIZZI07 | Kenney | https://kenney.nl/assets/music-jingles |
| `evolve_1` | jingles_STEEL02 | Kenney | https://kenney.nl/assets/music-jingles |
| `feed_1〜4` | eat_01〜04 | rubberduck | https://opengameart.org/content/80-cc0-creature-sfx |
| `pet_1〜3, play_1〜3, happy_1〜2` | cute_01, 02, 08 / 04, 05, 09 / 07, 06 | rubberduck | https://opengameart.org/content/80-cc0-creature-sfx |
| `egg_crack_1〜3` | bfh1_wood_breaking_01〜03 | rubberduck | https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx |
| `death_1` | bell_ding3 | PWL | https://opengameart.org/content/bell-dingschimes |

加工: モノラル 44.1 kHz の OGG に変換、前後の無音を切り、音量をそろえた（`tools/assets/build_se.sh`）。

## 曲（`assets/audio/bgm/`・CC0 1.0）

| ファイル | 元の曲 | 作者 | 配布ページ | 流れる場面 |
|---|---|---|---|---|
| `main_theme.mp3` | Cozy Puzzle In-Game 2 | MintoDog | https://opengameart.org/content/cozy-puzzle-in-game-2 | 昼 |
| `petbook_theme.mp3` | Cozy Puzzle Stage Select | MintoDog | https://opengameart.org/content/cozy-puzzle-stage-select | ペットがうれしい時・わくわくしている時 |
| `night_ambient.mp3` | Happy Lullaby (song17) | cynicmusic | https://opengameart.org/content/happy-lullaby-song17 | 夜、または悲しい・こわい時 |
| `evolution_fanfare.mp3` | Cozy Puzzle Clear (Jingle) | MintoDog | https://opengameart.org/content/cozy-puzzle-jingle-result | 予備（AudioManager から参照。まだ鳴る場面は無い） |
