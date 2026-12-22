## test_save_reload.gd — 保存して読み直した時に、育てた結果が残っているかの確認
##
## 本物の保存ファイル（user://petclaw_save.json）を使うので、始める前に退避し、終わったら元に戻す
## 実行: godot --headless --path godot_project res://tests/test_save_reload.tscn
extends Node

const SAVE: String = "user://petclaw_save.json"

var _passed: int = 0
var _failed: int = 0


func _ready() -> void:
	await get_tree().process_frame
	var backup: String = FileAccess.get_file_as_string(SAVE) if FileAccess.file_exists(SAVE) else ""
	_run()
	if backup.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	else:
		var f: FileAccess = FileAccess.open(SAVE, FileAccess.WRITE)
		f.store_string(backup)
		f.close()
	print("\n保存と読み直しの確認: %d 個 合格 / %d 個 不合格" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _run() -> void:
	var gm: Node = GameManager.instance
	var ids: Array = gm.pets.keys()
	var pet: PetEntity = gm.pets[ids[0]]
	pet.pet_name = "ももたろう"
	pet.age = 12.5
	pet.evolution_stage = 3
	pet.current_environment = "sea"
	pet.stats.hunger = 0.42
	pet.personality["brave"] = 0.91
	pet.add_memory({"type": "care", "note": "はじめてのごはん"})
	var memories: int = pet.memories.size()
	gm.biological_memory.consolidate_memory(pet.pet_id, {"type": "care"}, "joy", 0.6)
	var post: PetBookPost = PetBookPost.new()
	post.content = "はじめての投稿 🐾"
	post.author_pet_id = pet.pet_id
	post.suffixes_used.append("-spark")
	post.memory_references.append(3)
	gm.pet_book.feed.append(post)
	var posts: int = gm.pet_book.feed.size()
	gm.life_death.death_accumulator[pet.pet_id] = 0.25

	gm.save_game()
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	_check("保存ファイルが JSON として読める", saved is Dictionary)
	_check("寿命の記録が保存されている", saved is Dictionary and saved.get("life_death") is Dictionary)

	# アプリを開き直した時と同じ手順
	var pid: int = pet.pet_id
	gm.pets.clear()
	gm._load_game_data()
	_check("ペットが同じ数だけ戻る", gm.pets.size() == ids.size())
	var back: PetEntity = gm.pets.get(pid)
	_check("名前が戻る", back != null and back.pet_name == "ももたろう")
	if back == null:
		return
	_check("年齢が戻る", is_equal_approx(back.age, 12.5))
	_check("進化の段階が戻る", back.evolution_stage == 3)
	_check("いる場所が戻る", back.current_environment == "sea")
	_check("おなかの減り具合が戻る", absf(back.stats.hunger - 0.42) < 0.01)
	_check("性格が戻る", absf(float(back.personality["brave"]) - 0.91) < 0.01)
	_check("思い出が戻る", back.memories.size() == memories)
	_check("PetBook の投稿が戻る", gm.pet_book.feed.size() == posts)
	var last: PetBookPost = gm.pet_book.feed[gm.pet_book.feed.size() - 1] if not gm.pet_book.feed.is_empty() else null
	_check("投稿の中身も戻る", last != null and last.content == "はじめての投稿 🐾" and last.suffixes_used == (["-spark"] as Array[String]) and last.memory_references == ([3] as Array[int]))
	_check("寿命の進み具合が戻る", absf(float(gm.life_death.death_accumulator.get(pid, 0.0)) - 0.25) < 0.01)


func _check(what: String, ok: bool) -> void:
	print("  [%s] %s" % ["PASS" if ok else "FAIL", what])
	if ok:
		_passed += 1
	else:
		_failed += 1
