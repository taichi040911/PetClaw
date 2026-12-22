## test_screens.gd — 本物のメイン画面を起動し、全部の画面を開いて閉じる確認
##
## 見ていること
##   1. 開いた画面が、画面いっぱいの大きさになっている（大きさ 0 だと何も見えず、何も押せない）
##   2. 「戻る」を本当に押すと閉じ、メイン画面が元どおり操作できる
##   3. ペットを指でなでると反応し、その間も下のボタンは押せる
##   4. ミニゲームの的がタップで取れる
##   5. ペット同士の会話の吹き出しが、読み終わる頃に自分で閉じる
##
## 実行: godot --headless --path godot_project res://tests/test_screens.tscn
## 画面も撮る: SHOT_DIR=/tmp/shots godot --path godot_project res://tests/test_screens.tscn（画面のある環境で）
extends Control

var _passed: int = 0
var _failed: int = 0
var _main: Control
var _shot_dir: String = ""


func _ready() -> void:
	_shot_dir = OS.get_environment("SHOT_DIR")
	# 毎回おなじ状態から始める（テストの保存先は user://）
	for f: String in ["last_login.txt", "login_streak.txt", "tutorial_done.flag"]:
		if FileAccess.file_exists("user://" + f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path("user://" + f))
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(_main)
	await _wait(1.0)
	await _shot("00_splash")
	await _run()
	print("\n画面の確認: %d 個 合格 / %d 個 不合格" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _run() -> void:
	# --- 起動直後（スプラッシュ → チュートリアル → 毎日のごほうび）
	await _wait_until(func() -> bool: return (_main.get_node("UIPanel") as Control).visible, 12.0)
	await _wait(4.0)
	await _shot("01_first_launch")
	_check("初回の説明が画面いっぱいに出る", _find(TutorialOverlay) != null and _fills(_find(TutorialOverlay) as Control))
	await _dismiss_startup(["Skip"])
	await _wait(1.0)
	await _shot("01b_daily")
	_check("説明のあとに毎日のごほうびが出る", _find_button(_main, ["Collect"]) != null)
	await _dismiss_startup(["Collect"])
	await _shot("02_main")
	_check("メインのボタンが押せる位置にある", _is_reachable(_main.get("feed_button")))

	# --- ペットをなでる
	var stroked: Array[float] = []
	var handler: PetTouchHandler = _main.get("_touch_handler")
	handler.pet_stroked.connect(func(q: float) -> void: stroked.append(q))
	var bridge: Node2D = handler.get("_wiggle_target")
	_check("なでる相手（ペットの表示）が分かっている", is_instance_valid(bridge))
	if is_instance_valid(bridge):
		await _drag(bridge.global_position + Vector2(-60, 0), Vector2(120, 0), 0.5)
		await _shot("03_stroke")
		_check("指でなでると反応する", not stroked.is_empty())
	_check("なでる仕組みがボタンをふさいでいない", _is_reachable(_main.get("feed_button")) and _is_reachable(_main.get("menu_button")))

	# --- メニュー
	await _tap(_main.get("menu_button"))
	await _wait(0.4)
	await _shot("04_menu")
	_check("メニューが開く", is_instance_valid(_main.get("_menu_overlay")))
	_main.call("_close_menu")
	await _wait(0.2)

	# --- 中身のある状態で画面を開くため、投稿と文化の記録を少し作っておく
	var gm: Node = GameManager.instance
	var texts: Array[String] = ["きょうは森で大きなどんぐりを見つけた-spark 🌰", "ごはんがおいしかった！ -glow 🍖", "Kuro と はじめて話した ♥"]
	for i: int in range(texts.size()):
		var post: PetBookPost = PetBookPost.new()
		post.post_id = 9000 + i
		post.author_pet_id = 1 + i % 2
		post.author_name = "ミミ" if i % 2 == 0 else "クロ"
		post.author_emotion = ["joy", "love", "calm"][i]
		post.content = texts[i]
		post.environment = "forest"
		post.suffixes_used.append("-spark")
		gm.pet_book.feed.append(post)
	gm.cultural_system.artifacts["test_art"] = {"type": 4, "name": "どんぐりまつり", "popularity": 0.6, "known_by_count": 2}

	# --- 開いて閉じる画面
	var screens: Array[Array] = [
		["05_settings", "_on_settings_pressed", SettingsScreen],
		["06_battle", "_on_battle_pressed", BattleScreen],
		["07_dictionary", "_on_dict_pressed", LanguageDictionaryScreen],
		["08_network", "_on_network_pressed", LanguageNetworkScreen],
		["09_culture", "_on_culture_pressed", CulturalDashboardScreen],
		["10_achievement", "_on_achievement_pressed", AchievementScreen],
		["11_pets", "_on_pets_pressed", PetListScreen],
		["12_environment", "_on_env_pressed", EnvironmentSelector],
		["13_talk_log", "_on_chat_pressed", ConversationLogViewer],
		["14_petbook", "_on_petbook_pressed", PetBookScreen],
	]
	for s: Array in screens:
		await _open_and_close(s[0], s[1], s[2])

	# --- ミニゲーム
	_main.call("_on_play_pressed")
	await _wait(1.6)
	var game: MiniGameScreen = _find(MiniGameScreen) as MiniGameScreen
	_check("ミニゲームが画面いっぱいに開く", game != null and _fills(game))
	if game:
		var targets: Array = game.get("_targets")
		_check("的が画面の中に出る", not targets.is_empty() and (targets[0]["position"] as Vector2).x > 40.0)
		if not targets.is_empty():
			var area: Control = game.get("_game_area")
			await _click(area.get_global_transform() * (targets[0]["position"] as Vector2))
		await _shot("15_minigame")
		_check("的をタップすると点が入る", int(game.get("_score")) >= 1)
		game.set("_game_timer", 0.05)
		await _wait(0.6)
		await _shot("16_minigame_result")
		game.queue_free()
		_main.call("_fade_in_main_ui")
		await _wait(0.5)

	# --- ペット同士の会話
	_main.call("_on_conversation_message", 1, "きょうは いい天気だね ☀ あそぼう!", {"emotion": "joy", "turn": 0})
	await _wait(0.6)
	await _shot("17_conversation")
	var bubble: ConversationBubble = _find(ConversationBubble) as ConversationBubble
	_check("会話の吹き出しが出る", bubble != null and _fills(bubble))
	_check("吹き出しが出ている間もボタンが押せる", _is_reachable(_main.get("feed_button")) and _is_reachable(_main.get("play_button")))
	await _wait(5.0)
	_check("会話の吹き出しは読み終わる頃に閉じる", _find(ConversationBubble) == null)
	_check("閉じたあとボタンが押せる", _is_reachable(_main.get("feed_button")))

	# --- バトル（開始 → 3 ラウンド → 結果 → 戻る）
	_main.call("_on_battle_pressed")
	await _wait(0.9)
	var battle: BattleScreen = _find(BattleScreen) as BattleScreen
	var start: Button = _find_button(battle, ["Start Battle"]) if battle else null
	_check("バトルの開始ボタンが押せる", start != null and not start.disabled)
	if start:
		await _tap(start)
		_check("バトルが始まる", bool(battle.get("_is_battling")))
		await _wait_until(func() -> bool: return not bool(battle.get("_is_battling")), 40.0)
		await _wait(0.5)
		await _shot("21_battle_result")
		_check("バトルが最後まで進み結果が出る", not bool(battle.get("_is_battling")) and (battle.get("_result_panel") as Control).visible)
		await _tap(_find_button(battle, ["Back"]))
		await _wait(0.6)
	_check("バトルから戻れる", _find(BattleScreen) == null)

	# --- 卵（タップ → 孵化 → 命名 → メイン画面）
	_main.call("_show_egg_hatch")
	await _wait(0.8)
	var egg: EggHatchScreen = _find(EggHatchScreen) as EggHatchScreen
	_check("卵の画面が画面いっぱいに開く", egg != null and _fills(egg))
	await _shot("18_egg")
	for i: int in range(30):
		if bool(egg.get("_is_hatching")) or bool(egg.get("_is_naming")):
			break
		await _click(get_viewport_rect().size * Vector2(0.5, 0.45))
		await _wait(0.15)
		if i == 5:
			await _shot("18b_egg_cracks")
	_check("卵をタップするとひびが入り、孵化が始まる", int(egg.get("_tap_count")) >= 5)
	await _wait_until(func() -> bool: return bool(egg.get("_is_naming")), 6.0)
	await _wait(0.8)
	_check("名前をつける画面に進む", bool(egg.get("_is_naming")))
	(egg.get("_name_input") as LineEdit).text = "ももたろう"
	await _shot("18c_naming")
	await _tap(egg.get("_confirm_button"))
	await _wait(2.2)
	await _shot("18d_after_hatch")
	_check("孵化のあとメイン画面に戻り、つけた名前が出る", _find(EggHatchScreen) == null and (_main.get("pet_name_label") as Label).text == "ももたろう")
	_check("孵化のあとボタンが押せる", _is_reachable(_main.get("feed_button")))

	# --- お別れ・ペットの情報
	for pair: Array in [["19_memorial", DeathMemorialScreen.new()], ["20_info", PetInfoPopup.new()]]:
		var c: Control = pair[1]
		if c is DeathMemorialScreen:
			(c as DeathMemorialScreen).setup("ミミ", 40.0, "natural causes")
		elif c is PetInfoPopup:
			(c as PetInfoPopup).setup(_main.get("current_pet"))
		_main.add_child(c)
		await _wait(1.2)
		_check("%s が画面いっぱいに開く" % c.get_script().get_global_name(), _fills(c))
		await _shot(pair[0])
		c.queue_free()
		await _wait(0.1)


# ========================================================
# 道具
# ========================================================

func _check(what: String, ok: bool) -> void:
	print("  [%s] %s" % ["PASS" if ok else "FAIL", what])
	if ok:
		_passed += 1
	else:
		_failed += 1


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _wait_until(cond: Callable, limit: float) -> void:
	var t: float = 0.0
	while not cond.call() and t < limit:
		await _wait(0.1)
		t += 0.1


func _shot(shot_name: String) -> void:
	if _shot_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_shot_dir, shot_name])


func _fills(c: Control) -> bool:
	return c.get_global_rect().size.is_equal_approx(get_viewport_rect().size)


func _find(type: Variant) -> Node:
	for child: Node in _main.get_children():
		if is_instance_of(child, type) and not child.is_queued_for_deletion():
			return child
	return null


func _find_button(root: Node, words: Array[String]) -> Button:
	for b: Node in root.find_children("*", "Button", true, false):
		for w: String in words:
			if w in (b as Button).text and (b as Button).is_visible_in_tree():
				return b as Button
	return null


## そのボタンの真ん中を押した時、ほかの物に邪魔されず届くか
func _is_reachable(b: Button) -> bool:
	if not is_instance_valid(b) or not b.is_visible_in_tree():
		return false
	var got: Array[bool] = [false]
	var cb: Callable = func() -> void: got[0] = true
	b.button_down.connect(cb)
	var was: bool = b.disabled
	b.disabled = false
	# 実際の処理は走らせず、押し始めだけ見る（離す位置を外にずらす）
	var center: Vector2 = b.get_global_rect().get_center()
	_push_button(center, true)
	_push_motion(Vector2(-50, -50), Vector2(-50, -50) - center, Vector2.ZERO)
	_push_button(Vector2(-50, -50), false)
	b.button_down.disconnect(cb)
	b.disabled = was
	return got[0]


func _push_button(pos: Vector2, pressed: bool) -> void:
	var e: InputEventMouseButton = InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	e.global_position = pos
	get_viewport().push_input(e, true)


func _push_motion(pos: Vector2, relative: Vector2, velocity: Vector2) -> void:
	var e: InputEventMouseMotion = InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	e.relative = relative
	e.velocity = velocity
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	get_viewport().push_input(e, true)


func _click(pos: Vector2) -> void:
	_push_button(pos, true)
	await get_tree().process_frame
	_push_button(pos, false)
	await get_tree().process_frame


func _tap(b: Button) -> void:
	await _click(b.get_global_rect().get_center())


func _drag(from: Vector2, by: Vector2, sec: float) -> void:
	_push_button(from, true)
	var steps: int = 15
	for i: int in range(1, steps + 1):
		await _wait(sec / steps)
		_push_motion(from + by * (float(i) / steps), by / steps, by / sec)
	_push_button(from + by, false)
	await get_tree().process_frame


func _dismiss_startup(words: Array[String]) -> void:
	for i: int in range(5):
		var b: Button = _find_button(_main, words)
		if not b:
			break
		await _tap(b)
		await _wait(0.7)


func _open_and_close(shot_name: String, method: String, type: Variant) -> void:
	_main.call(method)
	await _wait(0.9)
	var screen: Control = _find(type) as Control
	var label: String = method.trim_prefix("_on_").trim_suffix("_pressed")
	_check("%s が画面いっぱいに開く" % label, screen != null and _fills(screen))
	await _shot(shot_name)
	if not screen:
		return
	var back: Button = _find_button(screen, ["Back", "back", "←", "戻る", "<"])
	_check("%s に戻るボタンがある" % label, back != null)
	if back:
		await _tap(back)
		await _wait(0.6)
	_check("%s が戻るボタンで閉じる" % label, _find(type) == null and (_main.get_node("UIPanel") as Control).visible)
	if is_instance_valid(screen) and not screen.is_queued_for_deletion():
		screen.queue_free()
		_main.call("_fade_in_main_ui")
		await _wait(0.5)
