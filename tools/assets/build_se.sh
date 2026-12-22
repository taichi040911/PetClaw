#!/usr/bin/env bash
# CC0 の効果音を PetClaw 用にそろえる（前後の無音を切る・音量をそろえる・モノラル 44.1kHz の OGG）
# 使い方: tools/assets/build_se.sh <GameAssets/Audio の場所>
set -euo pipefail
SRC="$1"; OUT="$(cd "$(dirname "$0")/../.." && pwd)/godot_project/assets/audio/se"; mkdir -p "$OUT"
O="$SRC/opengameart/2026-12-23/sfx"; K="$SRC/Kenney"
# conv <元> <名前> <ねらいの最大音量 dBFS>
conv() {
  local peak gain
  peak=$(ffmpeg -hide_banner -i "$1" -af "aformat=channel_layouts=mono,volumedetect" -f null - 2>&1 | sed -n 's/.*max_volume: \(-\{0,1\}[0-9.]*\) dB.*/\1/p')
  gain=$(awk -v p="$peak" -v t="$3" 'BEGIN{printf "%.2f", t-p}')
  ffmpeg -v error -y -i "$1" -map 0:a -map_metadata -1 -af "aformat=channel_layouts=mono,volume=${gain}dB,silenceremove=start_periods=1:start_threshold=-50dB,areverse,silenceremove=start_periods=1:start_threshold=-50dB,afade=t=in:d=0.004,areverse" -ar 44100 -c:a libvorbis -q:a 4 "$OUT/$2.ogg"
}
conv "$K/interface-sounds/Audio/pluck_001.ogg" tap_1 -9
conv "$K/interface-sounds/Audio/pluck_002.ogg" tap_2 -9
for i in 1 2 3 4; do conv "$O/80-cc0-creature-sfx/eat_0$i.ogg" "feed_$i" -5; done
conv "$O/80-cc0-creature-sfx/cute_01.ogg" pet_1 -6
conv "$O/80-cc0-creature-sfx/cute_02.ogg" pet_2 -6
conv "$O/80-cc0-creature-sfx/cute_08.ogg" pet_3 -6
conv "$O/80-cc0-creature-sfx/cute_04.ogg" play_1 -6
conv "$O/80-cc0-creature-sfx/cute_05.ogg" play_2 -6
conv "$O/80-cc0-creature-sfx/cute_09.ogg" play_3 -6
for i in 0 1 2; do conv "$K/impact-sounds/Audio/impactWood_light_00$i.ogg" "egg_tap_$((i+1))" -5; done
for i in 1 2 3; do conv "$O/75-cc0-breaking-falling-hit-sfx/bfh1_wood_breaking_0$i.ogg" "egg_crack_$i" -5; done
conv "$K/music-jingles/Audio/Pizzicato jingles/jingles_PIZZI02.ogg" hatch_1 -4
conv "$K/music-jingles/Audio/Steel jingles/jingles_STEEL02.ogg" evolve_1 -4
conv "$K/music-jingles/Audio/Pizzicato jingles/jingles_PIZZI15.ogg" level_up_1 -4
conv "$K/music-jingles/Audio/Pizzicato jingles/jingles_PIZZI07.ogg" sad_1 -8
conv "$O/80-cc0-creature-sfx/cute_07.ogg" happy_1 -6
conv "$O/80-cc0-creature-sfx/cute_06.ogg" happy_2 -6
conv "$O/bell-dingschimes/bell_ding3.wav" death_1 -10
conv "$K/interface-sounds/Audio/drop_002.ogg" ui_open_1 -10
conv "$K/interface-sounds/Audio/drop_003.ogg" ui_close_1 -10
ls -la "$OUT" | awk 'NR>3{s+=$5; n++} END{printf "効果音 %d 個 合計 %.0f KB\n", n, s/1024}'
