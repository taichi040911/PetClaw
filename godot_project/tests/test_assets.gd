## test_assets.gd — 同梱素材（フォント・効果音・曲）がそろっていて、本当に使われる状態かの確認
##
## 実行: godot --headless --path godot_project res://tests/test_assets.tscn
extends Node

const TEXT_DIRS: Array[String] = ["res://scripts", "res://scenes"]
## 見た目を変えるだけの文字。単独の字形は要らない
const IGNORABLE: Array[int] = [0xFE0F, 0x200D]

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	await get_tree().process_frame
	_test_font()
	_test_sfx()
	_test_bgm()
	_test_licenses()
	print("\n素材の確認: %d 個 合格 / %d 個 不合格" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _check(what: String, ok: bool) -> void:
	print("  [%s] %s" % ["PASS" if ok else "FAIL", what])
	if ok:
		_passed += 1
	else:
		_failed += 1


func _test_font() -> void:
	print("── フォント ──")
	var font: Font = ThemeDB.get_project_theme().default_font if ThemeDB.get_project_theme() else ThemeDB.fallback_font
	_check("プロジェクトの既定フォントが pixel_font になっている", font != null and font.resource_path == "res://assets/fonts/pixel_font.tres")
	var chars: Dictionary = {}
	for dir: String in TEXT_DIRS:
		_collect_chars(dir, chars)
	# 利用者が付けそうな名前（ひらがな・カタカナ・よくある漢字）
	for c: String in "ももたろうミミクロそら桜花子太郎一二三大福豆助小春紅葉":
		chars[c.unicode_at(0)] = "名前"
	var missing: PackedStringArray = PackedStringArray()
	for code: int in chars:
		if code in IGNORABLE:
			continue
		if not font.has_char(code):
			missing.append("%s (U+%X, %s)" % [String.chr(code), code, chars[code]])
	_check("画面に出る文字 %d 種類が、全部同梱フォントで表示できる" % chars.size(), missing.is_empty())
	for m: String in missing:
		print("      足りない: ", m, " → tools/assets/build_fonts.py で作り直す")


## 文字列の中の、英数字以外の文字を集める（コメントは画面に出ないので除く）
func _collect_chars(dir: String, into: Dictionary) -> void:
	for sub: String in DirAccess.get_directories_at(dir):
		_collect_chars(dir.path_join(sub), into)
	var quoted: RegEx = RegEx.create_from_string("\"((?:[^\"\\\\]|\\\\.)*)\"")
	for f: String in DirAccess.get_files_at(dir):
		if not (f.ends_with(".gd") or f.ends_with(".tscn")):
			continue
		for line: String in FileAccess.get_file_as_string(dir.path_join(f)).split("\n"):
			if f.ends_with(".gd") and line.strip_edges().begins_with("#"):
				continue
			for m: RegExMatch in quoted.search_all(line):
				var text: String = m.get_string(1)
				for i: int in range(text.length()):
					var code: int = text.unicode_at(i)
					if code > 0x7E:
						into[code] = f


func _test_sfx() -> void:
	print("── 効果音 ──")
	var sfx: SfxManager = SfxManager.new()
	add_child(sfx)
	for key: String in SfxManager.SfxType:
		var type: int = SfxManager.SfxType[key]
		var spec: Array = SfxManager.SAMPLES.get(type, [])
		var streams: Array = sfx.get("_streams").get(type, [])
		var ok: bool = not spec.is_empty() and streams.size() == int(spec[1])
		for s: AudioStream in streams:
			ok = ok and s.get_length() > 0.03 and s.get_length() < 3.0
		_check("%s: %d 本そろっていて長さも妥当" % [key, streams.size()], ok)
	sfx.queue_free()


func _test_bgm() -> void:
	print("── 曲 ──")
	for key: String in AmbientBGM.TRACKS:
		var s: AudioStream = load(AmbientBGM.TRACKS[key]) as AudioStream
		_check("%s: 読み込めて 30 秒以上ある（%.0f 秒）" % [key, s.get_length() if s else 0.0], s != null and s.get_length() > 30.0)
	var bgm: AmbientBGM = AmbientBGM.new()
	add_child(bgm)
	bgm.set("_current_mood", "sadness")
	_check("悲しい時は静かな曲になる", bgm.pick_track() == "night")
	bgm.queue_free()
	for path: String in AudioManager.BGM_PATHS.values() + AudioManager.SE_PATHS.values():
		_check("AudioManager の参照先がある: %s" % path.get_file(), ResourceLoader.exists(path))


func _test_licenses() -> void:
	print("── 規約 ──")
	for f: String in ["OFL-DotGothic16.txt", "OFL-NotoColorEmoji.txt", "OFL-NotoSansSymbols2.txt"]:
		_check("%s がある" % f, FileAccess.file_exists("res://assets/fonts/" + f))
	_check("出どころの一覧がある", FileAccess.file_exists("res://assets/THIRD_PARTY_ASSETS.md"))
