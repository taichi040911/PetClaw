## AudioManager — ファイルベース・サウンド管理（予備システム）
## BGM・SE・環境音の再生を統合管理
## 実際のオーディオファイルがなくてもクラッシュしない（silent fallback）
##
## 注意: 現在のPetClawではこのシステムは使用されていません。
## 実際の音声再生は SfxManager.gd（同梱した CC0 の効果音）と
## AmbientBGM.gd（同梱した CC0 の曲）が担当しています。
## 参照先は assets/audio の実在するファイルに合わせてあります。
class_name AudioManager
extends Node

# === Audio Players ===
var bgm_player: AudioStreamPlayer
var se_player: AudioStreamPlayer
var ambient_player: AudioStreamPlayer

# === Settings ===
var bgm_volume: float = 0.7
var se_volume: float = 0.8
var ambient_volume: float = 0.5
var is_muted: bool = false

# === BGM Tracks (パスが存在しない場合は無音) ===
const BGM_PATHS: Dictionary = {
	"main": "res://assets/audio/bgm/main_theme.mp3",
	"petbook": "res://assets/audio/bgm/petbook_theme.mp3",
	"evolution": "res://assets/audio/bgm/evolution_fanfare.mp3",
	"night": "res://assets/audio/bgm/night_ambient.mp3",
}

# === SE (効果音) ===
const SE_PATHS: Dictionary = {
	"feed": "res://assets/audio/se/feed_1.ogg",
	"pet": "res://assets/audio/se/pet_1.ogg",
	"play": "res://assets/audio/se/play_1.ogg",
	"hatch": "res://assets/audio/se/hatch_1.ogg",
	"evolve": "res://assets/audio/se/evolve_1.ogg",
	"death": "res://assets/audio/se/death_1.ogg",
	"notification": "res://assets/audio/se/level_up_1.ogg",
	"tap": "res://assets/audio/se/tap_1.ogg",
}


func _ready() -> void:
	bgm_player = AudioStreamPlayer.new()
	bgm_player.bus = "Music"
	add_child(bgm_player)

	se_player = AudioStreamPlayer.new()
	se_player.bus = "SFX"
	add_child(se_player)

	ambient_player = AudioStreamPlayer.new()
	ambient_player.bus = "Ambient"
	add_child(ambient_player)


func play_bgm(track_name: String) -> void:
	if is_muted:
		return

	var path: String = BGM_PATHS.get(track_name, "")
	if path.is_empty() or not ResourceLoader.exists(path):
		return

	var stream: AudioStream = load(path)
	if stream:
		bgm_player.stream = stream
		bgm_player.volume_db = linear_to_db(bgm_volume)
		bgm_player.play()


func play_se(se_name: String) -> void:
	if is_muted:
		return

	var path: String = SE_PATHS.get(se_name, "")
	if path.is_empty() or not ResourceLoader.exists(path):
		return

	var stream: AudioStream = load(path)
	if stream:
		se_player.stream = stream
		se_player.volume_db = linear_to_db(se_volume)
		se_player.play()


func stop_bgm() -> void:
	bgm_player.stop()


func set_muted(muted: bool) -> void:
	is_muted = muted
	if muted:
		bgm_player.stop()
		ambient_player.stop()
