## MainScene — メイン画面のUI制御とペット表示の統合
## GameManager（AutoLoad）が全サブシステムを管理し、
## このスクリプトはUI操作とペット表示の橋渡しを行う
## ゲームループ: 卵孵化 → 育成 → 進化 → AtoA会話 → PetBook
class_name MainScene
extends Control

# === UI References ===
@onready var emotion_label: Label = $UIPanel/VBox/EmotionLabel
@onready var stage_label: Label = $UIPanel/VBox/StageLabel
@onready var hunger_bar: ProgressBar = $UIPanel/VBox/StatsBar/HungerBar
@onready var health_bar: ProgressBar = $UIPanel/VBox/StatsBar/HealthBar
@onready var energy_bar: ProgressBar = $UIPanel/VBox/StatsBar2/EnergyBar
@onready var affection_bar: ProgressBar = $UIPanel/VBox/StatsBar2/AffectionBar
@onready var pet_name_label: Label = $UIPanel/VBox/TopRow/PetNameLabel
@onready var clock_label: Label = $UIPanel/VBox/TopRow/ClockLabel
@onready var feed_button: Button = $UIPanel/VBox/ActionButtons/FeedButton
@onready var pet_button: Button = $UIPanel/VBox/ActionButtons/PetButton
@onready var play_button: Button = $UIPanel/VBox/ActionButtons/PlayButton
@onready var chat_button: Button = $UIPanel/VBox/ActionButtons/ChatButton
@onready var petbook_button: Button = $UIPanel/VBox/ActionButtons/PetBookButton
@onready var condition_label: Label = $UIPanel/VBox/ConditionLabel
@onready var env_button: Button = $UIPanel/VBox/NavButtons/EnvButton
@onready var pets_button: Button = $UIPanel/VBox/NavButtons/PetsButton
@onready var mute_button: Button = $UIPanel/VBox/NavButtons/MuteButton
@onready var dict_button: Button = $UIPanel/VBox/NavButtons/DictButton
@onready var settings_button: Button = $UIPanel/VBox/NavButtons/SettingsButton
@onready var save_indicator: Label = $UIPanel/VBox/NavButtons/SaveIndicator
var battle_button: Button  # Created programmatically in NavButtons
var network_button: Button  # Created programmatically in NavButtons
var achievement_button: Button  # Created programmatically in NavButtons
var culture_button: Button  # Created programmatically in NavButtons
var menu_button: Button  # "More" menu button
var _menu_overlay: Control  # Full-screen menu overlay

# === Pet Reference ===
# NOTE: Use Node types instead of class_names to avoid WASM script-chain loading crash
var current_pet: Node  # PetEntity
var pet_display_node: Node2D

# === Screen Navigation ===
var petbook_screen: Node  # PetBookScreen
var _petbook_scene: PackedScene  # loaded lazily to avoid WASM preload crash

# === Game State ===
var _is_first_launch: bool = false
var _evolution_screen: Node  # EvolutionChoiceScreen
var _conversation_bubble: Node  # ConversationBubble
var _sfx: Node  # SfxManager
var _day_night: Node  # DayNightCycle
var _bgm: Node  # AmbientBGM
var _notifications: Node  # CareNotification
var _touch_handler: Node  # PetTouchHandler
var _personality_badge: Node  # PersonalityBadge

# === UI Theme Colors ===
const UI_BG: Color = Color(0.08, 0.10, 0.18)
const UI_PANEL_BG: Color = Color(0.12, 0.14, 0.22, 0.95)
const UI_ACCENT: Color = Color(0.4, 0.75, 0.95)
const UI_FEED_COLOR: Color = Color(0.35, 0.8, 0.45)
const UI_PET_COLOR: Color = Color(0.9, 0.5, 0.65)
const UI_PLAY_COLOR: Color = Color(0.95, 0.75, 0.2)
const UI_BOOK_COLOR: Color = Color(0.5, 0.6, 0.9)

const EMOTION_COLORS: Dictionary = {
	"joy": Color(1.0, 0.92, 0.3),
	"love": Color(1.0, 0.5, 0.6),
	"excitement": Color(1.0, 0.7, 0.15),
	"sadness": Color(0.5, 0.6, 0.85),
	"fear": Color(0.65, 0.5, 0.8),
	"neutral": Color(0.7, 0.75, 0.8),
}

const EMOTION_ICONS: Dictionary = {
	"joy": "☀",
	"love": "♥",
	"excitement": "⚡",
	"sadness": "💧",
	"fear": "👁",
	"neutral": "—",
}

# Save indicator pet messages (per emotion)
const SAVE_MESSAGES: Dictionary = {
	"joy": ["Happy diary time~", "What a great day!", "Saved with a smile!"],
	"love": ["Saving warm memories...", "So cozy right now...", "Feeling loved <3"],
	"excitement": ["Can't stop! Saving!", "Adventure log updated!", "What's next!?"],
	"sadness": ["Quietly saving...", "A melancholy entry...", "Remembering today..."],
	"fear": ["S-saving... nervously", "Is it safe here...?", "Gotta write this down..."],
	"neutral": ["Thinking about food...", "Writing today's diary", "...zzZ (don't wake me)"],
}


func _ready() -> void:
	# PetBookシーンを遅延読み込み（preloadはWASMでクラッシュする）
	_petbook_scene = load("res://scenes/pet_book_screen.tscn")
	# SFXマネージャー初期化
	_sfx = SfxManager.new()
	add_child(_sfx)

	# 昼夜サイクル初期化
	_day_night = DayNightCycle.new()
	add_child(_day_night)
	_day_night.setup($Background, $PetArea)

	# BGM初期化（開始はスプラッシュ後に遅延）
	_bgm = AmbientBGM.new()
	add_child(_bgm)

	# ケア通知初期化
	_notifications = CareNotification.new()
	add_child(_notifications)

	# タッチ/ドラッグなでなでハンドラー
	_touch_handler = PetTouchHandler.new()
	_touch_handler.pet_stroked.connect(_on_pet_stroked)
	add_child(_touch_handler)

	# 性格バッジ（EmotionLabelの下に挿入）
	_personality_badge = PersonalityBadge.new()
	var vbox: VBoxContainer = $UIPanel/VBox
	var emotion_idx: int = emotion_label.get_index()
	vbox.add_child(_personality_badge)
	vbox.move_child(_personality_badge, emotion_idx + 1)

	# UIスタイリング
	_apply_ui_theme()

	# ボタン接続
	feed_button.pressed.connect(_on_feed_pressed)
	pet_button.pressed.connect(_on_pet_pressed)
	play_button.pressed.connect(_on_play_pressed)
	chat_button.pressed.connect(_on_battle_pressed)  # Chat→Battle（コアループ優先）
	petbook_button.pressed.connect(_on_petbook_pressed)
	env_button.pressed.connect(_on_env_pressed)
	pets_button.pressed.connect(_on_pets_pressed)
	mute_button.pressed.connect(_on_mute_pressed)
	dict_button.pressed.connect(_on_dict_pressed)
	settings_button.pressed.connect(_on_settings_pressed)
	# Battle button (programmatic, inserted before SaveIndicator in NavButtons)
	# NavButtons Row 2 — programmatic buttons (非表示、Menu経由でアクセス)
	var nav_buttons_2: HBoxContainer = HBoxContainer.new()
	nav_buttons_2.name = "NavButtons2"
	nav_buttons_2.visible = false
	var vbox_ref: VBoxContainer = $UIPanel/VBox
	vbox_ref.add_child(nav_buttons_2)

	battle_button = Button.new()
	battle_button.text = "Battle"
	nav_buttons_2.add_child(battle_button)
	battle_button.pressed.connect(_on_battle_pressed)

	network_button = Button.new()
	network_button.text = "Net"
	nav_buttons_2.add_child(network_button)
	network_button.pressed.connect(_on_network_pressed)

	achievement_button = Button.new()
	achievement_button.text = "Trophy"
	nav_buttons_2.add_child(achievement_button)
	achievement_button.pressed.connect(_on_achievement_pressed)

	culture_button = Button.new()
	culture_button.text = "Culture"
	nav_buttons_2.add_child(culture_button)
	culture_button.pressed.connect(_on_culture_pressed)
	pet_name_label.gui_input.connect(_on_pet_name_tapped)
	pet_name_label.mouse_filter = Control.MOUSE_FILTER_STOP

	# スプラッシュスクリーン
	$PetArea.visible = false
	$UIPanel.visible = false
	var splash: SplashScreen = SplashScreen.new()
	add_child(splash)
	await splash.splash_finished
	$PetArea.visible = true
	$UIPanel.visible = true

	# 曲（BGM）は、今までどおり Sound ボタンで入れるまで鳴らさない。
	# 効果音は最初から鳴らす（卵をさわった瞬間に音で返すため。KB98 Phase 3「最初の10秒」）
	_is_muted = true

	# 背景の星パーティクル追加
	_add_ambient_stars()

	# GameManager の初期化完了を待つ
	await get_tree().process_frame
	await get_tree().process_frame

	# セーブデータの有無で初回起動を判定
	if GameManager.instance and GameManager.instance.pets.size() == 0:
		_is_first_launch = true
		_show_egg_hatch()
	else:
		_setup_pet_display()

	# 初回チュートリアル判定
	if not FileAccess.file_exists("user://tutorial_done.flag"):
		_show_tutorial()

	# GameManager シグナル接続
	_connect_game_signals()


var _warning_pulse_time: float = 0.0
var _action_cooldowns: Dictionary = {}  # action_name → time_remaining
const ACTION_COOLDOWN: float = 2.0
var _pet_sleeping: bool = false
var _wake_cooldown: float = 0.0
var _sleep_label: Label
var _is_muted: bool = false
var _auto_save_timer: float = 0.0
const AUTO_SAVE_INTERVAL: float = 300.0  # 5分

func _process(delta: float) -> void:
	_warning_pulse_time += delta
	_update_cooldowns(delta)
	_wake_cooldown = maxf(0.0, _wake_cooldown - delta)
	_update_sleep_state()
	_update_auto_save(delta)
	if current_pet and current_pet.is_alive:
		_update_ui()
		_update_status_warnings()
		_update_condition_label()


func _connect_game_signals() -> void:
	if not GameManager.instance:
		return

	# 進化可能シグナル
	if GameManager.instance.evolution_mechanics:
		if GameManager.instance.evolution_mechanics.has_signal("evolution_available"):
			GameManager.instance.evolution_mechanics.evolution_available.connect(
				_on_evolution_available
			)

	# AtoA 会話シグナル
	if GameManager.instance.a2a_system:
		if GameManager.instance.a2a_system.has_signal("conversation_message"):
			GameManager.instance.a2a_system.conversation_message.connect(
				_on_conversation_message
			)
		if GameManager.instance.a2a_system.has_signal("conversation_ended"):
			GameManager.instance.a2a_system.conversation_ended.connect(
				_on_conversation_ended
			)

	# 言語進化通知（メイン画面でもライブ表示）
	if GameManager.instance.original_language:
		if GameManager.instance.original_language.has_signal("word_invented"):
			GameManager.instance.original_language.word_invented.connect(_on_word_invented)
		if GameManager.instance.original_language.has_signal("language_stage_advanced"):
			GameManager.instance.original_language.language_stage_advanced.connect(_on_language_stage_up)
	if GameManager.language_evolution:
		if GameManager.language_evolution.has_signal("suffix_created"):
			GameManager.language_evolution.suffix_created.connect(_on_suffix_created)

	# 関係性変化シグナル（R79で追加）
	if GameManager.instance.a2a_system:
		if GameManager.instance.a2a_system.has_signal("relationship_changed"):
			GameManager.instance.a2a_system.relationship_changed.connect(
				_on_relationship_changed
			)

	# 単語教示シグナル（R85で追加）
	if GameManager.instance.a2a_system:
		if GameManager.instance.a2a_system.has_signal("word_taught"):
			GameManager.instance.a2a_system.word_taught.connect(
				_on_word_taught
			)

	# 死亡シグナル
	if GameManager.instance.life_death:
		if GameManager.instance.life_death.has_signal("pet_died"):
			GameManager.instance.life_death.pet_died.connect(_on_pet_died)

	# 実績アンロック通知（R113で追加）
	if GameManager.instance.get("achievement_system"):
		var ach_sys: Node = GameManager.instance.achievement_system
		if ach_sys.has_signal("achievement_unlocked"):
			ach_sys.achievement_unlocked.connect(_on_achievement_unlocked)


# === 初回起動: 卵孵化 ===

func _show_egg_hatch() -> void:
	# メインUIを隠す
	$PetArea.visible = false
	$UIPanel.visible = false

	var hatch_screen: EggHatchScreen = EggHatchScreen.new()
	hatch_screen.hatch_completed.connect(_on_hatch_completed)
	add_child(hatch_screen)


func _on_hatch_completed(pet: PetEntity) -> void:
	current_pet = pet
	_is_first_launch = false

	# PetDisplay にペットを配置
	$PetArea.visible = true
	$UIPanel.visible = true

	pet_display_node = $PetArea/SubViewport/PetDisplay
	var pet_node: Node = pet_display_node.get_node_or_null("PetEntity")
	if pet_node is PetEntity:
		# 既存の PetEntity にデータをコピー
		pet_node.pet_name = pet.pet_name
		pet_node.pet_id = pet.pet_id
		pet_node.stats = pet.stats
		pet_node.personality = pet.personality
		pet_node.emotions = pet.emotions
		current_pet = pet_node

		if GameManager.instance:
			GameManager.instance.register_pet(current_pet)

	pet_name_label.text = current_pet.pet_name

	# タッチハンドラーにVisualBridgeのwiggle参照を設定
	_setup_touch_wiggle()

	# 性格バッジ更新
	if _personality_badge:
		_personality_badge.set_pet(current_pet)

	# シグナル接続
	if not current_pet.emotion_changed.is_connected(_on_emotion_changed):
		current_pet.emotion_changed.connect(_on_emotion_changed)
	if not current_pet.stat_changed.is_connected(_on_stat_changed):
		current_pet.stat_changed.connect(_on_stat_changed)

	# 孵化画面を削除（子ノードから探す）
	for child: Node in get_children():
		if child is EggHatchScreen:
			child.queue_free()


# === ペット表示セットアップ ===

func _setup_pet_display() -> void:
	pet_display_node = $PetArea/SubViewport/PetDisplay
	if not pet_display_node:
		push_warning("PetDisplay node not found")
		return

	var pet_node: Node = pet_display_node.get_node_or_null("PetEntity")
	if pet_node is PetEntity:
		current_pet = pet_node
		# セーブデータからペット情報をコピー
		if GameManager.instance and GameManager.instance.pets.size() > 0:
			var first_id: int = GameManager.instance.pets.keys()[0]
			var saved_pet: PetEntity = GameManager.instance.pets[first_id]
			current_pet.pet_name = saved_pet.pet_name
			current_pet.pet_id = saved_pet.pet_id
			current_pet.stats = saved_pet.stats
			current_pet.personality = saved_pet.personality
			current_pet.emotions = saved_pet.emotions
			current_pet.evolution_stage = saved_pet.evolution_stage
			current_pet.age = saved_pet.age
			current_pet.is_alive = saved_pet.is_alive

	if current_pet:
		# 名前が未設定なら命名ダイアログ表示（命名後にデイリーログイン）
		if current_pet.pet_name == "Unnamed" or current_pet.pet_name == "":
			_show_naming_dialog()
		else:
			_check_daily_login()
		pet_name_label.text = current_pet.pet_name
		if GameManager.instance:
			GameManager.instance.register_pet(current_pet)
		current_pet.emotion_changed.connect(_on_emotion_changed)
		current_pet.stat_changed.connect(_on_stat_changed)
		_setup_touch_wiggle()
		if _personality_badge:
			_personality_badge.set_pet(current_pet)


func _add_ambient_stars() -> void:
	var viewport: SubViewport = $PetArea/SubViewport
	if not viewport:
		return
	# 星を散りばめる（奥行き感）
	for i: int in 30:
		var star: Label = Label.new()
		star.text = "."
		star.add_theme_font_size_override("font_size", randi_range(8, 20))
		var brightness: float = randf_range(0.15, 0.45)
		star.add_theme_color_override("font_color", Color(brightness, brightness, brightness + 0.1, randf_range(0.3, 0.8)))
		star.position = Vector2(randf_range(10, 710), randf_range(10, 1040))
		star.mouse_filter = Control.MOUSE_FILTER_IGNORE
		star.z_index = -10
		viewport.add_child(star)
		# ゆっくり明滅
		var tween: Tween = viewport.create_tween()
		tween.set_loops()
		var delay: float = randf_range(0.0, 3.0)
		tween.tween_interval(delay)
		tween.tween_property(star, "modulate:a", randf_range(0.2, 0.5), randf_range(1.5, 4.0))
		tween.tween_property(star, "modulate:a", randf_range(0.6, 1.0), randf_range(1.5, 4.0))


func _check_daily_login() -> void:
	var today: String = Time.get_date_string_from_system()
	var last_login: String = ""
	if FileAccess.file_exists("user://last_login.txt"):
		var f: FileAccess = FileAccess.open("user://last_login.txt", FileAccess.READ)
		last_login = f.get_as_text().strip_edges()
		f.close()
	if last_login == today:
		return  # 今日は既にログイン済み
	# ログインボーナス付与
	var f: FileAccess = FileAccess.open("user://last_login.txt", FileAccess.WRITE)
	f.store_string(today)
	f.close()
	# ログインストリーク計算
	var streak: int = 1
	if FileAccess.file_exists("user://login_streak.txt"):
		var sf: FileAccess = FileAccess.open("user://login_streak.txt", FileAccess.READ)
		streak = sf.get_as_text().strip_edges().to_int() + 1
		sf.close()
	var sf2: FileAccess = FileAccess.open("user://login_streak.txt", FileAccess.WRITE)
	sf2.store_string(str(streak))
	sf2.close()
	# ボーナス表示
	_show_daily_bonus(streak)


func _show_daily_bonus(streak: int) -> void:
	# 初回は、はじめの説明が終わってから出す（重ねると両方読めない）
	while not FileAccess.file_exists("user://tutorial_done.flag"):
		await get_tree().create_timer(0.3).timeout
	var overlay: Control = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg: ColorRect = ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.0, 0.0, 0.0, 0.6)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(bg)

	var panel: VBoxContainer = VBoxContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.anchor_left = 0.1
	panel.anchor_right = 0.9
	panel.anchor_top = 0.25
	panel.anchor_bottom = 0.55
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.add_theme_constant_override("separation", 10)
	overlay.add_child(panel)

	var title: Label = Label.new()
	title.text = "Daily Login!"
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(0.95, 0.85, 0.3))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(title)

	var streak_label: Label = Label.new()
	streak_label.text = "Day %d Streak" % streak
	streak_label.add_theme_font_size_override("font_size", 18)
	streak_label.add_theme_color_override("font_color", Color(0.8, 0.9, 1.0))
	streak_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(streak_label)

	var bonus_text: String = "+EVO %d%%" % (2 + streak)
	var bonus_label: Label = Label.new()
	bonus_label.text = bonus_text
	bonus_label.add_theme_font_size_override("font_size", 20)
	bonus_label.add_theme_color_override("font_color", Color(0.4, 0.9, 0.5))
	bonus_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(bonus_label)

	var ok_btn: Button = Button.new()
	ok_btn.text = "Collect!"
	ok_btn.custom_minimum_size = Vector2(0, 44)
	var btn_style: StyleBoxFlat = StyleBoxFlat.new()
	btn_style.bg_color = Color(0.85, 0.65, 0.2)
	btn_style.corner_radius_top_left = 10
	btn_style.corner_radius_top_right = 10
	btn_style.corner_radius_bottom_left = 10
	btn_style.corner_radius_bottom_right = 10
	ok_btn.add_theme_stylebox_override("normal", btn_style)
	ok_btn.add_theme_color_override("font_color", Color.WHITE)
	ok_btn.add_theme_font_size_override("font_size", 16)
	panel.add_child(ok_btn)

	add_child(overlay)
	ok_btn.pressed.connect(func() -> void:
		# ボーナス適用
		if current_pet:
			var bonus: float = (2.0 + float(streak)) / 100.0
			current_pet.stats.evolution_readiness = minf(1.0, current_pet.stats.evolution_readiness + bonus)
			_spawn_floating_text(bonus_text, Color(0.4, 0.9, 0.5))
		overlay.queue_free()
	)


func _show_naming_dialog() -> void:
	var overlay: Control = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg: ColorRect = ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.0, 0.0, 0.0, 0.7)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(bg)

	var panel: VBoxContainer = VBoxContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.anchor_left = 0.1
	panel.anchor_right = 0.9
	panel.anchor_top = 0.3
	panel.anchor_bottom = 0.5
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.add_theme_constant_override("separation", 12)
	overlay.add_child(panel)

	var title: Label = Label.new()
	title.text = "Name your pet"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.95, 0.85, 0.4))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(title)

	var input: LineEdit = LineEdit.new()
	input.placeholder_text = "Enter a name..."
	input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	input.custom_minimum_size = Vector2(0, 44)
	input.add_theme_font_size_override("font_size", 18)
	panel.add_child(input)

	var confirm_btn: Button = Button.new()
	confirm_btn.text = "OK"
	confirm_btn.custom_minimum_size = Vector2(0, 44)
	var btn_style: StyleBoxFlat = StyleBoxFlat.new()
	btn_style.bg_color = Color(0.35, 0.7, 0.45)
	btn_style.corner_radius_top_left = 10
	btn_style.corner_radius_top_right = 10
	btn_style.corner_radius_bottom_left = 10
	btn_style.corner_radius_bottom_right = 10
	confirm_btn.add_theme_stylebox_override("normal", btn_style)
	confirm_btn.add_theme_color_override("font_color", Color.WHITE)
	confirm_btn.add_theme_font_size_override("font_size", 16)
	panel.add_child(confirm_btn)

	add_child(overlay)

	var fallback_names: Array[String] = ["Mimi", "Kuro", "Pochi", "Hana", "Sora", "Tama", "Luna"]
	confirm_btn.pressed.connect(func() -> void:
		var chosen: String = input.text.strip_edges()
		if chosen == "":
			chosen = fallback_names[randi() % fallback_names.size()]
		current_pet.pet_name = chosen
		pet_name_label.text = chosen
		if GameManager.instance:
			GameManager.instance.save_game()
		overlay.queue_free()
		_check_daily_login()
	)
	input.text_submitted.connect(func(_t: String) -> void:
		confirm_btn.pressed.emit()
	)


func _update_ui() -> void:
	if not current_pet:
		return

	# スタッツバーの更新（スムーズ補間）
	hunger_bar.value = lerpf(hunger_bar.value, current_pet.stats.hunger * 100.0, 0.1)
	health_bar.value = lerpf(health_bar.value, current_pet.stats.health * 100.0, 0.1)
	energy_bar.value = lerpf(energy_bar.value, current_pet.stats.energy * 100.0, 0.1)
	affection_bar.value = lerpf(affection_bar.value, current_pet.stats.affection * 100.0, 0.1)

	# 空腹バーの色変化（低いと赤に）
	var hunger_ratio: float = current_pet.stats.hunger
	if hunger_ratio < 0.3:
		hunger_bar.modulate = Color(1.0, 0.4, 0.4).lerp(Color.WHITE, hunger_ratio / 0.3)
	else:
		hunger_bar.modulate = Color.WHITE

	# エネルギーバーの色変化（低いと暗く）
	var energy_ratio: float = current_pet.stats.energy
	if energy_ratio < 0.2:
		energy_bar.modulate = Color(0.6, 0.5, 0.3).lerp(Color.WHITE, energy_ratio / 0.2)
	else:
		energy_bar.modulate = Color.WHITE

	# ステージ・年齢表示（非表示ラベルも内部更新は継続）
	_update_stage_display()

	# BGMのムード更新
	var dominant_emotion: String = _get_dominant_emotion()
	if _bgm:
		_bgm.set_mood(dominant_emotion)

	# 感情表示（非表示のemotion_labelも更新）
	var emotion_icon: String = EMOTION_ICONS.get(dominant_emotion, "—")
	var emotion_color: Color = EMOTION_COLORS.get(dominant_emotion, Color.WHITE)
	emotion_label.text = "%s %s" % [emotion_icon, dominant_emotion.capitalize()]
	emotion_label.add_theme_color_override("font_color", emotion_color)

	# 統合ステータスライン（clock_labelを再利用）
	var stage_idx: int = clampi(current_pet.evolution_stage, 0, 5)
	var stage_name: String = STAGE_NAMES[stage_idx]
	var condition: String = ""
	if current_pet.stats.has_method("get_overall_condition"):
		condition = current_pet.stats.get_overall_condition()
	var mood_text: String = dominant_emotion.capitalize()
	var evo_pct: int = int(current_pet.stats.evolution_readiness * 100.0)
	clock_label.text = "%s | %s | EVO %d%%" % [mood_text, stage_name, evo_pct]
	clock_label.add_theme_color_override("font_color", emotion_color.lerp(Color(0.6, 0.65, 0.75), 0.5))


func _update_status_warnings() -> void:
	if not current_pet:
		return

	var hunger: float = current_pet.stats.hunger
	var health: float = current_pet.stats.health

	# 空腹警告 — アイコンがパルスする
	var hunger_icon: Label = $UIPanel/VBox/StatsBar/HungerIcon
	if hunger < 0.25:
		var pulse: float = (sin(_warning_pulse_time * 4.0) + 1.0) * 0.5
		hunger_icon.modulate = Color(1.0, 0.3 + pulse * 0.4, 0.3 + pulse * 0.2)
		hunger_icon.add_theme_font_size_override("font_size", int(18 + pulse * 4))
	else:
		hunger_icon.modulate = Color.WHITE
		hunger_icon.add_theme_font_size_override("font_size", 18)

	# 体力警告 — ハートアイコンがパルス
	var health_icon: Label = $UIPanel/VBox/StatsBar/HealthIcon
	if health < 0.3:
		var pulse: float = (sin(_warning_pulse_time * 5.0) + 1.0) * 0.5
		health_icon.modulate = Color(1.0, 0.2 + pulse * 0.3, 0.2 + pulse * 0.3)
		health_icon.add_theme_font_size_override("font_size", int(18 + pulse * 5))
	else:
		health_icon.modulate = Color.WHITE
		health_icon.add_theme_font_size_override("font_size", 18)

	# 背景色のムード反映 — 昼夜ベースカラーに感情色をブレンド
	var base_bg: Color = _day_night.get_bg_color() if _day_night else UI_BG
	var dominant: String = _get_dominant_emotion()
	var mood_offset: Color = Color.BLACK
	match dominant:
		"joy":
			mood_offset = Color(0.04, 0.04, -0.02)
		"love":
			mood_offset = Color(0.04, -0.02, 0.0)
		"sadness":
			mood_offset = Color(-0.02, 0.0, 0.04)
		"fear":
			mood_offset = Color(0.02, -0.02, 0.02)
		"excitement":
			mood_offset = Color(0.04, 0.02, -0.04)
	# DayNightCycle handles the main bg lerp; we just nudge it slightly
	if _day_night and _day_night._bg_node:
		var target: Color = Color(
			clampf(base_bg.r + mood_offset.r, 0.0, 0.2),
			clampf(base_bg.g + mood_offset.g, 0.0, 0.2),
			clampf(base_bg.b + mood_offset.b, 0.0, 0.25),
		)
		_day_night._bg_node.color = _day_night._bg_node.color.lerp(target, 0.01)


func _get_dominant_emotion() -> String:
	if not current_pet:
		return "neutral"

	var max_intensity: float = 0.0
	var dominant: String = "neutral"

	for emotion_name: String in current_pet.emotions:
		var intensity: float = current_pet.emotions[emotion_name]
		if intensity > max_intensity:
			max_intensity = intensity
			dominant = emotion_name

	if max_intensity < 0.1:
		return "neutral"
	return dominant


# === Care Actions ===

func _on_feed_pressed() -> void:
	if not current_pet or not current_pet.is_alive:
		return
	if not _try_action("feed"):
		return
	_animate_button(feed_button)
	if _sfx:
		_sfx.play(SfxManager.SfxType.FEED)
	if _pet_sleeping:
		_wake_pet()
	_spawn_floating_text("🍖 +Feed!", UI_FEED_COLOR)
	_screen_shake(2.0, 0.1)
	current_pet.stats.evolution_readiness = minf(1.0, current_pet.stats.evolution_readiness + 0.02)
	# 給餌アニメーション
	var feed_anim: FeedingAnimation = FeedingAnimation.new()
	add_child(feed_anim)
	feed_anim.play_feed(Vector2(360, 500), current_pet.stats.hunger)
	if GameManager.instance and GameManager.instance.care_system:
		GameManager.instance.care_system.perform_action(current_pet, "feed")
	else:
		current_pet.stats.modify("hunger", 0.2)
		if GameManager.instance and GameManager.instance.emotion_system:
			GameManager.instance.emotion_system.stimulate(
				current_pet, "joy", 0.3, "manual_feed"
			)


func _on_pet_pressed() -> void:
	if not current_pet or not current_pet.is_alive:
		return
	if not _try_action("pet"):
		return
	_animate_button(pet_button)
	if _sfx:
		_sfx.play(SfxManager.SfxType.PET)
	if _pet_sleeping:
		_wake_pet()
	_spawn_floating_text("♥ +Love!", UI_PET_COLOR)
	current_pet.stats.evolution_readiness = minf(1.0, current_pet.stats.evolution_readiness + 0.01)
	if GameManager.instance and GameManager.instance.care_system:
		GameManager.instance.care_system.perform_action(current_pet, "pet")
	else:
		current_pet.stats.modify("affection", 0.15)
		if GameManager.instance and GameManager.instance.emotion_system:
			GameManager.instance.emotion_system.stimulate(
				current_pet, "love", 0.4, "manual_pet"
			)


func _on_play_pressed() -> void:
	if not current_pet or not current_pet.is_alive:
		return
	if not _try_action("play"):
		return
	_animate_button(play_button)
	if _sfx:
		_sfx.play(SfxManager.SfxType.PLAY)
	if _pet_sleeping:
		_wake_pet()

	# ミニゲーム起動
	var mini_game: MiniGameScreen = MiniGameScreen.new()
	mini_game.game_finished.connect(func(score: int, max_score: int) -> void:
		_on_mini_game_finished(score, max_score)
		_fade_in_main_ui()
	)
	await _fade_out_main_ui()
	add_child(mini_game)


func _on_mini_game_finished(score: int, max_score: int) -> void:
	if not current_pet:
		return
	# スコアに応じた報酬
	var ratio: float = float(score) / maxf(float(max_score), 1.0)
	var mood_boost: float = ratio * 0.3
	var excitement: float = ratio * 0.5

	current_pet.stats.modify("energy", -0.1)
	current_pet.stats.modify("mood", mood_boost)

	if GameManager.instance and GameManager.instance.care_system:
		GameManager.instance.care_system.perform_action(current_pet, "play")

	if GameManager.instance and GameManager.instance.emotion_system:
		GameManager.instance.emotion_system.stimulate(
			current_pet, "excitement", excitement, "manual_play"
		)
		if ratio >= 0.8:
			GameManager.instance.emotion_system.stimulate(
				current_pet, "joy", 0.3, "manual_play"
			)

	# 進化readiness上昇
	var evo_boost: float = ratio * 0.05
	current_pet.stats.evolution_readiness = minf(1.0, current_pet.stats.evolution_readiness + evo_boost)

	# フィードバック
	if ratio >= 0.8:
		_spawn_floating_text("⭐ Great! +EVO!", EMOTION_COLORS.get("joy", Color.WHITE))
	elif ratio >= 0.5:
		_spawn_floating_text("⚡ +Fun!", UI_PLAY_COLOR)
	else:
		_spawn_floating_text("Good try!", Color(0.6, 0.65, 0.7))


# === Signal Handlers ===

func _on_emotion_changed(emotion: String, intensity: float) -> void:
	var icon: String = EMOTION_ICONS.get(emotion, "—")
	var color: Color = EMOTION_COLORS.get(emotion, Color.WHITE)
	emotion_label.text = "%s %s (%.0f%%)" % [icon, emotion.capitalize(), intensity * 100.0]
	emotion_label.add_theme_color_override("font_color", color)

	# 感情強度に応じたフォントサイズ（弱→小、強→大）
	var font_size: int = 18
	if intensity >= 0.8:
		font_size = 26
	elif intensity >= 0.5:
		font_size = 22
	emotion_label.add_theme_font_size_override("font_size", font_size)

	# 感情変化時にラベルをパルスさせる
	if intensity > 0.4:
		var tween: Tween = create_tween()
		tween.tween_property(emotion_label, "scale", Vector2(1.1, 1.1), 0.1)
		tween.tween_property(emotion_label, "scale", Vector2(1.0, 1.0), 0.15)


func _on_stat_changed(stat_name: String, _old_value: float, new_value: float) -> void:
	match stat_name:
		"hunger":
			hunger_bar.value = new_value * 100.0
		"health":
			health_bar.value = new_value * 100.0
		"energy":
			energy_bar.value = new_value * 100.0
		"affection":
			affection_bar.value = new_value * 100.0


# === Evolution UI ===

func _on_evolution_available(pet_id: int, choices: Array) -> void:
	if _evolution_screen:
		return

	_evolution_screen = EvolutionChoiceScreen.new()
	_evolution_screen.evolution_chosen.connect(_on_evolution_chosen)
	_evolution_screen.evolution_cancelled.connect(_on_evolution_cancelled)
	add_child(_evolution_screen)

	var typed_choices: Array[Dictionary] = []
	for c: Variant in choices:
		if c is Dictionary:
			typed_choices.append(c)
	_evolution_screen.show_choices(pet_id, typed_choices)


func _on_evolution_chosen(pet_id: int, form_id: String) -> void:
	_evolution_screen = null
	if _sfx:
		_sfx.play(SfxManager.SfxType.EVOLVE)

	if GameManager.instance and GameManager.instance.evolution_mechanics:
		GameManager.instance.evolution_mechanics.execute_evolution(pet_id, form_id)

	# VFX
	if GameManager.instance and GameManager.instance.visual_fx:
		GameManager.instance.visual_fx.play_effect("evolution", {
			"pet_id": pet_id,
		})

	# イベント会話トリガー: 進化
	if GameManager.instance and GameManager.instance.a2a_system:
		var evolved_name: String = "Pet"
		if GameManager.instance.pets.has(pet_id):
			evolved_name = GameManager.instance.pets[pet_id].pet_name
		GameManager.instance.a2a_system.trigger_event_conversation(
			"evolution", {"pet_name": evolved_name})


func _on_evolution_cancelled() -> void:
	_evolution_screen = null


# === AtoA Conversation Display ===

func _on_conversation_message(pet_id: int, message: String, metadata: Dictionary) -> void:
	if not _conversation_bubble:
		_conversation_bubble = ConversationBubble.new()
		_conversation_bubble.conversation_display_finished.connect(
			func() -> void: _conversation_bubble = null
		)
		add_child(_conversation_bubble)

	# メッセージを吹き出しに追加
	var pet_name: String = "Pet"
	if GameManager.instance and GameManager.instance.pets.has(pet_id):
		pet_name = GameManager.instance.pets[pet_id].pet_name

	var turn_num: int = metadata.get("turn", metadata.get("turn_index", 0))
	var is_left: bool = turn_num % 2 == 0
	var display_name: String = pet_name
	if metadata.get("is_template", false):
		display_name += " [T]"

	# show_conversation は Array[Dictionary] を受け取る。型の無い配列を渡すと実行時エラーになり、何も出ない
	var shown: Array[Dictionary] = [{
		"pet_name": display_name,
		"text": message,
		"emotion": metadata.get("emotion", "neutral"),
		"is_left": is_left,
	}]
	_conversation_bubble.show_conversation(shown)


func _on_conversation_ended(participants: Array, summary: String) -> void:
	# 会話終了時のサマリー通知
	_show_language_toast("🗣️ %s" % summary, Color(0.5, 0.7, 0.9))

	# イベント会話トリガー: マイルストーン（10会話ごと）
	if GameManager.instance and GameManager.instance.a2a_system:
		var total: int = GameManager.instance.a2a_system.daily_conversation_count
		if total > 0 and total % 10 == 0:
			GameManager.instance.a2a_system.trigger_event_conversation(
				"milestone", {"count": total})


# === Language Evolution Notifications ===

func _on_word_invented(word_data: Dictionary) -> void:
	var ai_term: String = word_data.get("ai_term", "???")
	var human_word: String = word_data.get("human_word", "???")
	_show_language_toast("✨ New word: %s = '%s'" % [ai_term, human_word], Color(0.7, 0.6, 1.0))

	# イベント会話トリガー: 新語発明
	if GameManager.instance and GameManager.instance.a2a_system:
		GameManager.instance.a2a_system.trigger_event_conversation("first_word")


func _on_language_stage_up(new_stage: int, stage_name: String) -> void:
	_show_language_toast("🎉 Language Stage %d: %s!" % [new_stage + 1, stage_name], Color(1.0, 0.85, 0.3))


func _on_suffix_created(suffix: String, _context: String, _reason: String) -> void:
	_show_language_toast("🔤 New suffix: %s" % suffix, Color(0.5, 0.8, 0.5))


func _on_relationship_changed(pet1_id: int, pet2_id: int, new_type: String) -> void:
	## R79: 関係性変化時のトースト通知
	var name1: String = "Pet"
	var name2: String = "Pet"
	if GameManager.instance:
		if GameManager.instance.pets.has(pet1_id):
			name1 = GameManager.instance.pets[pet1_id].pet_name
		if GameManager.instance.pets.has(pet2_id):
			name2 = GameManager.instance.pets[pet2_id].pet_name

	var rel_icons: Dictionary = {
		"strangers": "👤", "acquaintances": "🤝", "friends": "💚",
		"close_friends": "💛", "rivals": "⚔", "best_friends": "💎",
	}
	var icon: String = rel_icons.get(new_type, "🤝")
	_show_language_toast(
		"%s %s & %s are now %s!" % [icon, name1, name2, new_type.replace("_", " ")],
		Color(0.7, 0.8, 0.6),
	)


func _on_word_taught(speaker_id: int, listener_id: int, words: Array[String]) -> void:
	## R85: 単語教示時のトースト通知
	var speaker_name: String = "Pet"
	var listener_name: String = "Pet"
	if GameManager.instance:
		if GameManager.instance.pets.has(speaker_id):
			speaker_name = GameManager.instance.pets[speaker_id].pet_name
		if GameManager.instance.pets.has(listener_id):
			listener_name = GameManager.instance.pets[listener_id].pet_name

	var words_str: String = ", ".join(words.map(func(w: String) -> String: return "'%s'" % w))
	_show_language_toast(
		"📚 %s taught %s: %s" % [speaker_name, listener_name, words_str],
		Color(0.6, 0.8, 0.5),
	)


func _show_language_toast(text: String, color: Color) -> void:
	var toast: Label = Label.new()
	toast.text = text
	toast.add_theme_font_size_override("font_size", 13)
	toast.add_theme_color_override("font_color", color)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.set_anchors_preset(PRESET_TOP_WIDE)
	toast.offset_top = 8
	toast.offset_left = 16
	toast.offset_right = -16
	toast.modulate.a = 0.0
	add_child(toast)

	# フェードイン → 表示 → フェードアウト → 削除
	var tween: Tween = create_tween()
	tween.tween_property(toast, "modulate:a", 1.0, 0.3)
	tween.tween_interval(2.5)
	tween.tween_property(toast, "modulate:a", 0.0, 0.5)
	tween.tween_callback(toast.queue_free)


# === Pet Death ===

func _on_pet_died(pet_id: int) -> void:
	if current_pet and current_pet.pet_id == pet_id:
		feed_button.disabled = true
		pet_button.disabled = true
		play_button.disabled = true

		# 追悼画面を表示
		var memorial: DeathMemorialScreen = DeathMemorialScreen.new()
		memorial.setup(
			current_pet.pet_name,
			current_pet.age,
			"natural causes"
		)
		memorial.new_egg_requested.connect(func() -> void:
			# ボタンを再有効化して卵孵化画面へ
			feed_button.disabled = false
			pet_button.disabled = false
			play_button.disabled = false
			_show_egg_hatch()
		)
		memorial.back_to_main.connect(func() -> void:
			# 他のペットがいればそちらに切り替え
			var found_pet: bool = false
			if GameManager.instance:
				for pid: int in GameManager.instance.pets:
					var p: Node = GameManager.instance.pets[pid]
					if p.is_alive and pid != pet_id:
						current_pet = p
						pet_name_label.text = current_pet.pet_name
						feed_button.disabled = false
						pet_button.disabled = false
						play_button.disabled = false
						found_pet = true
						break
			if not found_pet:
				emotion_label.text = "No pets remaining..."
			_fade_in_main_ui()
		)
		await _fade_out_main_ui()
		add_child(memorial)


# === Screen Navigation ===

# === Tutorial ===

func _show_tutorial() -> void:
	# 卵孵化後にチュートリアルを表示
	await get_tree().create_timer(1.0).timeout

	var tutorial: TutorialOverlay = TutorialOverlay.new()
	tutorial.tutorial_completed.connect(func() -> void:
		# チュートリアル完了フラグを保存
		var file: FileAccess = FileAccess.open("user://tutorial_done.flag", FileAccess.WRITE)
		if file:
			file.store_string("done")
			file.close()
	)
	add_child(tutorial)


# === Settings Screen ===

# === Language Dictionary Screen ===

func _on_dict_pressed() -> void:
	_animate_button(dict_button)
	if _sfx:
		_sfx.play(SfxManager.SfxType.UI_OPEN)
	var dict_screen: LanguageDictionaryScreen = LanguageDictionaryScreen.new()
	dict_screen.back_requested.connect(func() -> void:
		dict_screen.queue_free()
		_fade_in_main_ui()
	)
	await _fade_out_main_ui()
	add_child(dict_screen)


func _on_network_pressed() -> void:
	_animate_button(network_button)
	if _sfx:
		_sfx.play(SfxManager.SfxType.UI_OPEN)
	var net_screen: LanguageNetworkScreen = LanguageNetworkScreen.new()
	net_screen.back_requested.connect(func() -> void:
		net_screen.queue_free()
		_fade_in_main_ui()
	)
	await _fade_out_main_ui()
	add_child(net_screen)


func _on_settings_pressed() -> void:
	_animate_button(settings_button)
	if _sfx:
		_sfx.play(SfxManager.SfxType.UI_OPEN)
	var settings: SettingsScreen = SettingsScreen.new()
	settings.back_requested.connect(func() -> void:
		settings.queue_free()
		_fade_in_main_ui()
	)
	await _fade_out_main_ui()
	add_child(settings)


# === Battle Screen ===

func _on_battle_pressed() -> void:
	_animate_button(battle_button)
	if _sfx:
		_sfx.play(SfxManager.SfxType.UI_OPEN)
	var battle_screen: BattleScreen = BattleScreen.new()
	battle_screen.back_requested.connect(func() -> void:
		battle_screen.queue_free()
		_fade_in_main_ui()
	)
	await _fade_out_main_ui()
	add_child(battle_screen)


# === Cultural Dashboard Screen ===

func _on_culture_pressed() -> void:
	_animate_button(culture_button)
	if _sfx:
		_sfx.play(SfxManager.SfxType.UI_OPEN)
	var culture_screen: CulturalDashboardScreen = CulturalDashboardScreen.new()
	culture_screen.back_requested.connect(func() -> void:
		culture_screen.queue_free()
		_fade_in_main_ui()
	)
	await _fade_out_main_ui()
	add_child(culture_screen)


# === Achievement Screen ===

func _on_achievement_pressed() -> void:
	_animate_button(achievement_button)
	if _sfx:
		_sfx.play(SfxManager.SfxType.UI_OPEN)
	var ach_screen: AchievementScreen = AchievementScreen.new()
	ach_screen.back_requested.connect(func() -> void:
		ach_screen.queue_free()
		_fade_in_main_ui()
	)
	await _fade_out_main_ui()
	add_child(ach_screen)


func _on_achievement_unlocked(achievement_id: String, title: String) -> void:
	## R113: 実績アンロック時のトースト通知
	_show_language_toast("Achievement: %s" % title, Color(1.0, 0.85, 0.3))


# === Pet List Screen ===

func _on_pets_pressed() -> void:
	_animate_button(pets_button)
	if _sfx:
		_sfx.play(SfxManager.SfxType.UI_OPEN)
	var pet_list: PetListScreen = PetListScreen.new()
	pet_list.back_requested.connect(func() -> void:
		pet_list.queue_free()
		_fade_in_main_ui()
	)
	pet_list.pet_selected.connect(func(selected_pet_id: int) -> void:
		if GameManager.instance and GameManager.instance.pets.has(selected_pet_id):
			current_pet = GameManager.instance.pets[selected_pet_id]
			pet_name_label.text = current_pet.pet_name
		pet_list.queue_free()
		_fade_in_main_ui()
	)
	await _fade_out_main_ui()
	add_child(pet_list)


func _on_env_pressed() -> void:
	_animate_button(env_button)
	if _sfx:
		_sfx.play(SfxManager.SfxType.UI_OPEN)
	var env_sel: EnvironmentSelector = EnvironmentSelector.new()
	env_sel.back_requested.connect(func() -> void:
		env_sel.queue_free()
		_fade_in_main_ui()
	)
	env_sel.environment_changed.connect(func(env_name: String) -> void:
		if current_pet:
			current_pet.current_environment = env_name
		# 背景色を環境に合わせて変更
		var env_colors: Dictionary = {
			"forest": Color(0.06, 0.12, 0.06),
			"sea": Color(0.05, 0.08, 0.16),
			"city": Color(0.10, 0.09, 0.08),
			"ruins": Color(0.09, 0.06, 0.12),
			"sky": Color(0.08, 0.12, 0.18),
		}
		var bg: ColorRect = $Background
		var target_color: Color = env_colors.get(env_name, UI_BG)
		var tween: Tween = create_tween()
		tween.tween_property(bg, "color", target_color, 0.5)
	)
	await _fade_out_main_ui()
	add_child(env_sel)


func _on_chat_pressed() -> void:
	_animate_button(chat_button)
	if _sfx:
		_sfx.play(SfxManager.SfxType.UI_OPEN)
	var chat_viewer: ConversationLogViewer = ConversationLogViewer.new()
	chat_viewer.back_requested.connect(func() -> void:
		chat_viewer.queue_free()
		_fade_in_main_ui()
	)
	await _fade_out_main_ui()
	add_child(chat_viewer)


func _on_petbook_pressed() -> void:
	if petbook_screen:
		return
	_animate_button(petbook_button)
	if _sfx:
		_sfx.play(SfxManager.SfxType.UI_OPEN)

	petbook_screen = _petbook_scene.instantiate() as PetBookScreen
	petbook_screen.back_requested.connect(_on_petbook_back)
	await _fade_out_main_ui()
	add_child(petbook_screen)


func _on_petbook_back() -> void:
	if petbook_screen:
		petbook_screen.queue_free()
		petbook_screen = null

	_fade_in_main_ui()


# ========================================================
# UI Theme & Styling
# ========================================================

func _apply_ui_theme() -> void:
	# 背景
	var bg: ColorRect = $Background
	bg.color = UI_BG

	# --- Minimal UI: ペットが主役、UIは空気 ---
	# 不要な要素を非表示（ノードは維持 — 内部更新は継続）
	stage_label.visible = false
	emotion_label.visible = false
	condition_label.visible = false
	clock_label.visible = false
	$UIPanel/VBox/StatsBar.visible = true
	$UIPanel/VBox/StatsBar2.visible = true
	$UIPanel/VBox/NavButtons.visible = false
	if _personality_badge:
		_personality_badge.visible = false

	# パネルスタイル — 薄く、邪魔にならない
	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.08, 0.10, 0.18, 0.92)
	panel_style.corner_radius_top_left = 20
	panel_style.corner_radius_top_right = 20
	panel_style.content_margin_left = 20
	panel_style.content_margin_right = 20
	panel_style.content_margin_top = 10
	panel_style.content_margin_bottom = 8
	$UIPanel.add_theme_stylebox_override("panel", panel_style)

	# ペット名 — 大きく、左寄せ
	pet_name_label.add_theme_font_size_override("font_size", 24)
	pet_name_label.add_theme_color_override("font_color", Color(0.95, 0.95, 1.0))
	pet_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	# ステータスライン（stage_labelを再利用 — 見える位置に戻す）
	# TopRowの中にstage_label的な情報を表示するため、clock_labelを再利用
	clock_label.visible = true
	clock_label.add_theme_font_size_override("font_size", 13)
	clock_label.add_theme_color_override("font_color", Color(0.6, 0.65, 0.75))
	clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	# アクションボタン — 3つ + Menu
	pet_button.visible = false
	petbook_button.visible = false
	_style_action_button(feed_button, UI_FEED_COLOR, "🍖 Feed")
	_style_action_button(play_button, UI_PLAY_COLOR, "⚽ Play")
	# Chat → Battle に差し替え（コアループ: Feed→Play→Battle）
	_style_action_button(chat_button, Color(0.8, 0.5, 0.4), "⚔ Battle")

	# Menu ボタンを ActionButtons に追加
	if not menu_button:
		menu_button = Button.new()
		menu_button.custom_minimum_size = Vector2(80, 44)
		$UIPanel/VBox/ActionButtons.add_child(menu_button)
		menu_button.pressed.connect(_on_menu_pressed)
	_style_action_button(menu_button, Color(0.45, 0.45, 0.55), "Menu")

	# NavButtons Row 2 も非表示
	var nav2: Node = $UIPanel/VBox.find_child("NavButtons2", false)
	if nav2:
		nav2.visible = false

	# 非表示ボタンのスタイルは不要だがクラッシュ防止
	_style_progress_bar(hunger_bar, Color(0.35, 0.8, 0.45))
	_style_progress_bar(health_bar, Color(0.9, 0.35, 0.35))
	_style_progress_bar(energy_bar, Color(0.95, 0.75, 0.2))
	_style_progress_bar(affection_bar, Color(0.85, 0.45, 0.65))


func _style_action_button(btn: Button, color: Color, label_text: String) -> void:
	btn.text = label_text

	var normal_style: StyleBoxFlat = StyleBoxFlat.new()
	normal_style.bg_color = color.darkened(0.3)
	normal_style.corner_radius_top_left = 12
	normal_style.corner_radius_top_right = 12
	normal_style.corner_radius_bottom_left = 12
	normal_style.corner_radius_bottom_right = 12
	normal_style.content_margin_left = 8
	normal_style.content_margin_right = 8
	normal_style.content_margin_top = 8
	normal_style.content_margin_bottom = 8
	btn.add_theme_stylebox_override("normal", normal_style)

	var hover_style: StyleBoxFlat = normal_style.duplicate()
	hover_style.bg_color = color.darkened(0.1)
	btn.add_theme_stylebox_override("hover", hover_style)

	var pressed_style: StyleBoxFlat = normal_style.duplicate()
	pressed_style.bg_color = color
	btn.add_theme_stylebox_override("pressed", pressed_style)

	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_font_size_override("font_size", 16)


func _style_nav_button(btn: Button, label_text: String) -> void:
	btn.text = label_text

	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.2, 0.22, 0.32)
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	btn.add_theme_stylebox_override("normal", style)

	var hover_style: StyleBoxFlat = style.duplicate()
	hover_style.bg_color = Color(0.3, 0.32, 0.42)
	btn.add_theme_stylebox_override("hover", hover_style)

	btn.add_theme_color_override("font_color", Color(0.7, 0.75, 0.85))
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_font_size_override("font_size", 14)


func _style_progress_bar(bar: ProgressBar, fill_color: Color) -> void:
	var bg_style: StyleBoxFlat = StyleBoxFlat.new()
	bg_style.bg_color = Color(0.15, 0.17, 0.25)
	bg_style.corner_radius_top_left = 6
	bg_style.corner_radius_top_right = 6
	bg_style.corner_radius_bottom_left = 6
	bg_style.corner_radius_bottom_right = 6
	bar.add_theme_stylebox_override("background", bg_style)

	var fill_style: StyleBoxFlat = StyleBoxFlat.new()
	fill_style.bg_color = fill_color
	fill_style.corner_radius_top_left = 6
	fill_style.corner_radius_top_right = 6
	fill_style.corner_radius_bottom_left = 6
	fill_style.corner_radius_bottom_right = 6
	bar.add_theme_stylebox_override("fill", fill_style)


# ========================================================
# Stage & Age Display
# ========================================================

const STAGE_ICONS: Array = ["🥚", "🐣", "🐥", "🐾", "🐺", "👑"]
const STAGE_NAMES: Array = ["Egg", "Baby", "Child", "Teen", "Adult", "Elder"]

func _update_stage_display() -> void:
	if not current_pet or not stage_label:
		return
	var stage: int = clampi(current_pet.evolution_stage, 0, 5)
	var icon: String = STAGE_ICONS[stage]
	var name: String = STAGE_NAMES[stage]

	# 年齢表示
	var age_text: String = ""
	if current_pet.age < 1.0:
		age_text = "%dm" % int(current_pet.age * 60.0)
	else:
		age_text = "%.1fh" % current_pet.age

	stage_label.text = "%s %s · %s" % [icon, name, age_text]

	# ステージに応じた色
	var stage_colors: Array = [
		Color(0.6, 0.6, 0.7),    # Egg - gray
		Color(0.8, 0.8, 0.5),    # Baby - yellow
		Color(0.5, 0.8, 0.5),    # Child - green
		Color(0.5, 0.6, 0.9),    # Teen - blue
		Color(0.8, 0.5, 0.7),    # Adult - purple
		Color(0.9, 0.75, 0.3),   # Elder - gold
	]
	stage_label.add_theme_color_override("font_color", stage_colors[stage])
	stage_label.add_theme_font_size_override("font_size", 13)


# ========================================================
# Action Cooldowns
# ========================================================

func _try_action(action_name: String) -> bool:
	if _action_cooldowns.has(action_name) and _action_cooldowns[action_name] > 0.0:
		return false
	_action_cooldowns[action_name] = ACTION_COOLDOWN
	return true


func _update_cooldowns(delta: float) -> void:
	for key: String in _action_cooldowns:
		_action_cooldowns[key] = maxf(0.0, _action_cooldowns[key] - delta)


# ========================================================
# Sleep State
# ========================================================

func _update_sleep_state() -> void:
	# 操作で起こされた場合は _wake_cooldown 中は再入眠しない
	if _wake_cooldown > 0.0:
		return
	var should_sleep: bool = _day_night != null and _day_night.is_sleepy_time()
	if should_sleep != _pet_sleeping:
		_pet_sleeping = should_sleep
		if _pet_sleeping:
			_show_sleep_indicator()
		else:
			_hide_sleep_indicator()


func _wake_pet() -> void:
	if not _pet_sleeping:
		return
	_pet_sleeping = false
	_wake_cooldown = 60.0  # 60秒間は再入眠しない
	_hide_sleep_indicator()
	_spawn_floating_text("*yawn* ...!", Color(0.8, 0.8, 0.6))


func _show_sleep_indicator() -> void:
	if _sleep_label:
		return
	_sleep_label = Label.new()
	_sleep_label.text = "Z z z . . ."
	_sleep_label.add_theme_font_size_override("font_size", 28)
	_sleep_label.add_theme_color_override("font_color", Color(0.5, 0.55, 0.8, 0.7))
	_sleep_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sleep_label.set_anchors_preset(PRESET_CENTER_TOP)
	_sleep_label.offset_top = 50
	_sleep_label.offset_left = -80
	_sleep_label.offset_right = 80
	_sleep_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_sleep_label)
	# フェードイン
	_sleep_label.modulate.a = 0.0
	var tween: Tween = create_tween()
	tween.tween_property(_sleep_label, "modulate:a", 1.0, 0.5)


func _hide_sleep_indicator() -> void:
	if not _sleep_label:
		return
	var label: Label = _sleep_label
	_sleep_label = null
	var tween: Tween = create_tween()
	tween.tween_property(label, "modulate:a", 0.0, 0.3)
	tween.tween_callback(label.queue_free)


# ========================================================
# Floating Feedback Text
# ========================================================

func _spawn_floating_text(text: String, color: Color) -> void:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.set_anchors_preset(PRESET_CENTER)
	label.offset_left = -100
	label.offset_right = 100
	label.offset_top = -80
	label.offset_bottom = -50
	# ランダムな横方向オフセット
	label.offset_left += randf_range(-40, 40)
	label.offset_right += randf_range(-40, 40)
	label.z_index = 50
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)

	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "offset_top", label.offset_top - 80, 0.8).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "offset_bottom", label.offset_bottom - 80, 0.8).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 0.8).set_delay(0.3)
	tween.chain().tween_callback(label.queue_free)


# ========================================================
# Button Animation
# ========================================================

func _animate_button(btn: Button) -> void:
	var tween: Tween = create_tween()
	tween.tween_property(btn, "scale", Vector2(0.9, 0.9), 0.05)
	tween.tween_property(btn, "scale", Vector2(1.05, 1.05), 0.1).set_trans(Tween.TRANS_BACK)
	tween.tween_property(btn, "scale", Vector2(1.0, 1.0), 0.1)


# ========================================================
# Screen Shake
# ========================================================

func _screen_shake(intensity: float = 4.0, duration: float = 0.15) -> void:
	var pet_area: SubViewportContainer = $PetArea
	if not pet_area:
		return
	var original_pos: Vector2 = Vector2.ZERO
	var tween: Tween = create_tween()
	for i: int in range(4):
		var offset: Vector2 = Vector2(
			randf_range(-intensity, intensity),
			randf_range(-intensity, intensity)
		)
		tween.tween_property(pet_area, "position", pet_area.position + offset, duration / 8.0)
		tween.tween_property(pet_area, "position", pet_area.position, duration / 8.0)


# ========================================================
# Touch/Drag Petting
# ========================================================

func _setup_touch_wiggle() -> void:
	if not _touch_handler or not pet_display_node:
		return
	var visual_bridge: Node2D = pet_display_node.get_node_or_null("PetEntity/VisualBridge")
	_touch_handler.setup(Vector2(360, 400), visual_bridge)


func _on_pet_stroked(stroke_quality: float) -> void:
	if not current_pet or not current_pet.is_alive:
		return
	if _pet_sleeping:
		_wake_pet()

	# SFX
	if _sfx:
		_sfx.play(SfxManager.SfxType.PET)

	# 品質に応じたステータス反映
	var affection_boost: float = stroke_quality * 0.08  # 最大+0.08
	var love_boost: float = stroke_quality * 0.15       # 最大+0.15

	current_pet.stats.modify("affection", affection_boost)

	if GameManager.instance and GameManager.instance.emotion_system:
		GameManager.instance.emotion_system.stimulate(
			current_pet, "love", love_boost, "stroke_pet"
		)
	elif GameManager.instance and GameManager.instance.care_system:
		GameManager.instance.care_system.perform_action(current_pet, "pet")

	# フィードバックテキスト
	if stroke_quality > 0.8:
		_spawn_floating_text("💕 Love it!", Color(1.0, 0.5, 0.65))
	elif stroke_quality > 0.5:
		_spawn_floating_text("♥ Nice pet!", UI_PET_COLOR)
	else:
		_spawn_floating_text("♥", Color(1.0, 0.7, 0.8, 0.7))


# ========================================================
# Condition Label (Round 36)
# ========================================================

const CONDITION_CONFIG: Dictionary = {
	"excellent": {"text": "✨ Excellent", "color": Color(0.4, 0.9, 0.5)},
	"good": {"text": "😊 Good", "color": Color(0.5, 0.8, 0.4)},
	"fair": {"text": "😐 Fair", "color": Color(0.8, 0.75, 0.3)},
	"poor": {"text": "😟 Poor", "color": Color(0.9, 0.5, 0.3)},
	"critical": {"text": "🚨 Critical!", "color": Color(0.9, 0.3, 0.3)},
}

func _update_condition_label() -> void:
	if not current_pet or not condition_label:
		return
	var condition: String = current_pet.stats.get_overall_condition()
	var config: Dictionary = CONDITION_CONFIG.get(condition, CONDITION_CONFIG["fair"])
	condition_label.text = config["text"]
	condition_label.add_theme_color_override("font_color", config["color"])
	condition_label.add_theme_font_size_override("font_size", 12)
	condition_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


# ========================================================
# Clock Display (Round 45)
# ========================================================

func _update_clock() -> void:
	if not clock_label:
		return
	var dt: Dictionary = Time.get_datetime_dict_from_system()
	var hour: int = dt.get("hour", 0)
	var minute: int = dt.get("minute", 0)

	# 昼夜アイコン
	var time_icon: String = "☀" if hour >= 6 and hour < 18 else "🌙"
	clock_label.text = "%s %02d:%02d" % [time_icon, hour, minute]
	clock_label.add_theme_font_size_override("font_size", 12)

	# 夜は暗い色
	if hour >= 20 or hour < 6:
		clock_label.add_theme_color_override("font_color", Color(0.5, 0.5, 0.7))
	else:
		clock_label.add_theme_color_override("font_color", Color(0.7, 0.7, 0.8))


# ========================================================
# Mute Toggle (Round 38)
# ========================================================

func _on_mute_pressed() -> void:
	_is_muted = not _is_muted
	_animate_button(mute_button)

	if _is_muted:
		mute_button.text = "🔇"
		AudioServer.set_bus_mute(0, true)
		if _bgm:
			_bgm.stop()
	else:
		mute_button.text = "🔊"
		AudioServer.set_bus_mute(0, false)
		if _bgm:
			_bgm.start()

	# ミュートボタンのスタイル更新
	_style_mute_button()


func _style_mute_button() -> void:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	if _is_muted:
		style.bg_color = Color(0.35, 0.2, 0.2)
	else:
		style.bg_color = Color(0.2, 0.22, 0.32)
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	mute_button.add_theme_stylebox_override("normal", style)
	mute_button.add_theme_font_size_override("font_size", 16)


# ========================================================
# Menu Overlay — 全サブ機能をここに集約
# ========================================================

func _on_menu_pressed() -> void:
	if _sfx:
		_sfx.play(SfxManager.SfxType.TAP)
	if _menu_overlay:
		_close_menu()
	else:
		_open_menu()


func _open_menu() -> void:
	_menu_overlay = Control.new()
	_menu_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)

	# 半透明背景
	var bg_rect: ColorRect = ColorRect.new()
	bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg_rect.color = Color(0.0, 0.0, 0.0, 0.7)
	_menu_overlay.add_child(bg_rect)

	# 背景タップで閉じる
	bg_rect.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed:
			_close_menu()
	)
	bg_rect.mouse_filter = Control.MOUSE_FILTER_STOP

	# メニューパネル
	var panel: PanelContainer = PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.anchor_left = 0.08
	panel.anchor_right = 0.92
	panel.anchor_top = 0.2
	panel.anchor_bottom = 0.8
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.1, 0.12, 0.2, 0.95)
	panel_style.corner_radius_top_left = 16
	panel_style.corner_radius_top_right = 16
	panel_style.corner_radius_bottom_left = 16
	panel_style.corner_radius_bottom_right = 16
	panel_style.content_margin_left = 16
	panel_style.content_margin_right = 16
	panel_style.content_margin_top = 16
	panel_style.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel", panel_style)
	_menu_overlay.add_child(panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	# タイトル
	var title: Label = Label.new()
	title.text = "Menu"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.9, 0.9, 1.0))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	# ステータスサマリー
	if current_pet:
		var stats_line: Label = Label.new()
		var h: int = int(current_pet.stats.hunger * 100)
		var hp: int = int(current_pet.stats.health * 100)
		var en: int = int(current_pet.stats.energy * 100)
		var af: int = int(current_pet.stats.affection * 100)
		stats_line.text = "Food %d%%  Life %d%%  Energy %d%%  Bond %d%%" % [h, hp, en, af]
		stats_line.add_theme_font_size_override("font_size", 12)
		stats_line.add_theme_color_override("font_color", Color(0.5, 0.6, 0.7))
		stats_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stats_line.autowrap_mode = TextServer.AUTOWRAP_WORD
		vbox.add_child(stats_line)

	# ボタングリッド
	var grid: GridContainer = GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	vbox.add_child(grid)

	# メニュー項目定義
	var items: Array[Dictionary] = [
		{"label": "💬 Talk", "color": Color(0.4, 0.65, 0.85), "action": "_on_chat_pressed"},
		{"label": "🤚 Pet", "color": UI_PET_COLOR, "action": "_on_pet_pressed_menu"},
		{"label": "📱 Book", "color": UI_BOOK_COLOR, "action": "_on_petbook_pressed"},
		{"label": "🐾 Pets", "color": Color(0.5, 0.7, 0.5), "action": "_on_pets_pressed"},
		{"label": "📖 Dict", "color": Color(0.5, 0.6, 0.8), "action": "_on_dict_pressed"},
		{"label": "🏆 Trophy", "color": Color(0.85, 0.75, 0.3), "action": "_on_achievement_pressed"},
		{"label": "🎉 Culture", "color": Color(0.7, 0.5, 0.8), "action": "_on_culture_pressed"},
		{"label": "🤝 Network", "color": Color(0.4, 0.7, 0.7), "action": "_on_network_pressed"},
		{"label": "🔊 Sound", "color": Color(0.5, 0.55, 0.65), "action": "_on_mute_pressed"},
		{"label": "🌍 Env", "color": Color(0.4, 0.6, 0.5), "action": "_on_env_pressed"},
		{"label": "⚙ Settings", "color": Color(0.5, 0.5, 0.6), "action": "_on_settings_pressed"},
		{"label": "Close", "color": Color(0.4, 0.4, 0.45), "action": "_close_menu_action"},
	]

	for item: Dictionary in items:
		var btn: Button = Button.new()
		btn.text = item["label"]
		btn.custom_minimum_size = Vector2(0, 48)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var btn_style: StyleBoxFlat = StyleBoxFlat.new()
		btn_style.bg_color = item["color"].darkened(0.35)
		btn_style.corner_radius_top_left = 10
		btn_style.corner_radius_top_right = 10
		btn_style.corner_radius_bottom_left = 10
		btn_style.corner_radius_bottom_right = 10
		btn.add_theme_stylebox_override("normal", btn_style)
		var hover: StyleBoxFlat = btn_style.duplicate()
		hover.bg_color = item["color"].darkened(0.15)
		btn.add_theme_stylebox_override("hover", hover)
		btn.add_theme_color_override("font_color", Color.WHITE)
		btn.add_theme_font_size_override("font_size", 15)
		var action_name: String = item["action"]
		btn.pressed.connect(func() -> void: _menu_action(action_name))
		grid.add_child(btn)

	add_child(_menu_overlay)


func _menu_action(action_name: String) -> void:
	_close_menu()
	match action_name:
		"_on_chat_pressed":
			_on_chat_pressed()
		"_on_pet_pressed_menu":
			_on_pet_pressed()
		"_on_petbook_pressed":
			_on_petbook_pressed()
		"_on_pets_pressed":
			_on_pets_pressed()
		"_on_dict_pressed":
			_on_dict_pressed()
		"_on_battle_pressed":
			_on_battle_pressed()
		"_on_achievement_pressed":
			_on_achievement_pressed()
		"_on_culture_pressed":
			_on_culture_pressed()
		"_on_network_pressed":
			_on_network_pressed()
		"_on_mute_pressed":
			_on_mute_pressed()
		"_on_env_pressed":
			_on_env_pressed()
		"_on_settings_pressed":
			_on_settings_pressed()
		"_close_menu_action":
			pass  # Already closed above


func _close_menu() -> void:
	if _menu_overlay:
		_menu_overlay.queue_free()
		_menu_overlay = null


# ========================================================
# Pet Info Popup (Round 39)
# ========================================================

func _on_pet_name_tapped(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and current_pet:
		if _sfx:
			_sfx.play(SfxManager.SfxType.TAP)
		var popup: PetInfoPopup = PetInfoPopup.new()
		popup.setup(current_pet)
		add_child(popup)


# ========================================================
# Auto-Save (Round 37)
# ========================================================

func _update_auto_save(delta: float) -> void:
	_auto_save_timer += delta
	if _auto_save_timer >= AUTO_SAVE_INTERVAL:
		_auto_save_timer = 0.0
		_perform_auto_save()


func _perform_auto_save() -> void:
	if GameManager.instance:
		GameManager.instance.save_game()
		_show_save_indicator()


func _show_save_indicator() -> void:
	if not save_indicator:
		return

	# 感情に応じたペットの一言を表示（シムシティ4方式）
	var emotion: String = _get_dominant_emotion()
	var messages: Array = SAVE_MESSAGES.get(emotion, SAVE_MESSAGES["neutral"])
	var msg: String = messages[randi() % messages.size()]
	var emotion_color: Color = EMOTION_COLORS.get(emotion, Color(0.7, 0.75, 0.8))

	save_indicator.text = "💾 %s" % msg
	save_indicator.add_theme_font_size_override("font_size", 13)
	save_indicator.add_theme_color_override("font_color", emotion_color.lightened(0.3))
	save_indicator.modulate.a = 1.0

	var tween: Tween = create_tween()
	tween.tween_interval(2.5)
	tween.tween_property(save_indicator, "modulate:a", 0.0, 0.8)
	tween.tween_callback(func() -> void: save_indicator.text = "")


# ========================================================
# Screen Transitions
# ========================================================

func _fade_out_main_ui() -> void:
	var tween: Tween = create_tween().set_parallel(true)
	tween.tween_property($PetArea, "modulate:a", 0.0, 0.2)
	tween.tween_property($UIPanel, "modulate:a", 0.0, 0.2)
	await tween.finished
	$PetArea.visible = false
	$UIPanel.visible = false
	$PetArea.modulate.a = 1.0
	$UIPanel.modulate.a = 1.0


func _fade_in_main_ui() -> void:
	$PetArea.visible = true
	$UIPanel.visible = true
	$PetArea.modulate.a = 0.0
	$UIPanel.modulate.a = 0.0
	var tween: Tween = create_tween().set_parallel(true)
	tween.tween_property($PetArea, "modulate:a", 1.0, 0.25)
	tween.tween_property($UIPanel, "modulate:a", 1.0, 0.25)
