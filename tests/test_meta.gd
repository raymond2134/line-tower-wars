extends SceneTree
## 局外成長（GameMeta v3）單元測試：存檔、碎片解鎖／升星／萬能碎片、寶箱、牌組、預設。
## 執行：Godot --headless --path <project> -s res://tests/test_meta.gd


var _checks: int = 0
var _failures: Array = []
var _files: Array = []


func _initialize() -> void:
	print("== test_meta ==")
	_test_initial_inventory()
	_test_normalize_inventory()
	_test_normalize_deck()
	_test_save_load_roundtrip()
	_test_presets()
	_test_corrupted_and_bad_files()
	_test_chests_and_star_up()
	_test_chest_pool_and_open()
	_test_monster_tiers_and_migration()
	_test_deck_setter()
	_test_settings_and_match_options()
	_test_nested_dir_save()
	_test_atomic_save()
	_test_atomic_save_failures()
	for f in _files:
		for candidate in [f, f + ".tmp", f + ".bak"]:
			if FileAccess.file_exists(candidate):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(candidate))
	if _failures.is_empty():
		print("ALL TESTS PASSED (%d checks)" % _checks)
		quit(0)
	else:
		print("TESTS FAILED: %d failures / %d checks" % [_failures.size(), _checks])
		for f in _failures:
			print("  FAIL: " + str(f))
		quit(1)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(msg)


var _path_counter: int = 0

func _temp_path(tag: String) -> String:
	_path_counter += 1
	var p: String = "user://test_meta_%s_%d.json" % [tag, _path_counter]
	_files.append(p)
	for candidate in [p, p + ".tmp", p + ".bak"]:
		if FileAccess.file_exists(candidate):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(candidate))
	return p


func _write_text(path: String, text: String) -> void:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _read_text(path: String) -> String:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	var t: String = f.get_as_text()
	f.close()
	return t


# ---------------------------------------------------------------------------
func _test_initial_inventory() -> void:
	var inv: Dictionary = GameMeta.create_initial_inventory()
	_check(inv.get("version", 0) == 3, "initial version 3")
	_check(int(inv.get("chests", -1)) == 0, "initial chests 0")
	var cards: Dictionary = inv.get("cards", {})
	_check(cards.size() == GameData.ALL_CARD_IDS.size(), "initial cards count 32 (got %d)" % cards.size())
	var unlocked_count: int = 0
	for id in GameData.ALL_CARD_IDS:
		var e: Dictionary = cards.get(id, {})
		_check(e.size() == 3 and e.get("stars", 0) == 1 and e.get("shards", -1) == 0, "initial card %s 1★/0" % id)
		var expect_unlocked: bool = GameData.STARTER_CARD_IDS.has(id)
		_check(bool(e.get("unlocked", false)) == expect_unlocked, "initial unlocked %s == starter" % id)
		if bool(e.get("unlocked", false)):
			unlocked_count += 1
	_check(unlocked_count == 12, "initial 12 unlocked cards (got %d)" % unlocked_count)
	var universal: Dictionary = inv.get("universal_shards", {})
	_check(universal.size() == 5, "initial universal has 5 tiers")
	for tier in GameData.UNIVERSAL_TIERS:
		_check(int(universal.get(tier, -1)) == 0, "initial universal %s 0" % tier)
	# 新檔（唔存在）
	var p: String = _temp_path("fresh")
	var m := GameMeta.new(p)
	_check(m.is_unlocked("arrow") and m.get_stars("arrow") == 1 and m.get_shards("arrow") == 0, "fresh starter unlocked 1★/0")
	_check(not m.is_unlocked("sniper") and not m.is_unlocked("titan"), "fresh non-starter locked")
	_check(m.get_stars("titan") == 1 and m.get_shards("titan") == 0, "fresh locked card defaults 1★/0")
	_check(m.get_universal("wood") == 0, "fresh universal 0")
	_check(m.chests() == 0, "fresh chests 0")
	_check(m.tutorial_seen == false and m.muted == false, "fresh flags false")
	_check(m.get_deck()["tower_cards"] == GameData.DEFAULT_TOWER_DECK, "fresh tower deck default")
	_check(m.get_deck()["monster_cards"] == GameData.DEFAULT_MONSTER_DECK, "fresh monster deck default")
	_check(not FileAccess.file_exists(p), "fresh load doesn't create file")


func _test_normalize_inventory() -> void:
	_check(GameMeta.normalize_inventory(null) == GameMeta.create_initial_inventory(), "null -> initial")
	_check(GameMeta.normalize_inventory("oops") == GameMeta.create_initial_inventory(), "string -> initial")
	_check(GameMeta.normalize_inventory([1, 2]) == GameMeta.create_initial_inventory(), "array -> initial")
	var raw: Dictionary = {
		"version": 3,
		"cards": {
			"arrow": {"unlocked": true, "stars": 0, "shards": -5},
			"cannon": {"unlocked": true, "stars": 99, "shards": 3.9},
			"frost": {"unlocked": true, "stars": "2", "shards": "7"},
			"tesla": {"unlocked": true, "stars": "abc", "shards": null},
			"sniper": "bad-entry",
			"twin": {"unlocked": true, "stars": 2.0, "shards": 11.0},
			"titan": {"unlocked": false, "stars": 4, "shards": 2},
			"grunt": {"unlocked": true, "stars": 5, "shards": 6},
		},
		"universal_shards": {"wood": 2.9, "bronze": -3, "silver": "4", "gold": "x", "diamond": 1},
		"chests": -3,
	}
	var out: Dictionary = GameMeta.normalize_inventory(raw)
	var cards: Dictionary = out["cards"]
	_check(cards["arrow"]["unlocked"] == true and cards["arrow"]["stars"] == 1 and cards["arrow"]["shards"] == 0, "stars 0/shards -5 clamped")
	_check(cards["cannon"]["stars"] == 5 and cards["cannon"]["shards"] == 0, "stars 99 -> 5, 5★ shards moved to universal")
	_check(cards["frost"]["stars"] == 2 and cards["frost"]["shards"] == 7, "numeric strings parsed")
	_check(cards["tesla"]["stars"] == 1 and cards["tesla"]["shards"] == 0, "bad strings -> defaults")
	_check(cards["sniper"]["unlocked"] == false and cards["sniper"]["stars"] == 1 and cards["sniper"]["shards"] == 0, "non-dict entry -> base default (v3 locked)")
	_check(cards["twin"]["stars"] == 2 and cards["twin"]["shards"] == 11, "float values floored")
	_check(cards["titan"]["unlocked"] == false and cards["titan"]["stars"] == 1 and cards["titan"]["shards"] == 2, "locked card keeps shards, stars forced 1")
	_check(cards["grunt"]["stars"] == 5 and cards["grunt"]["shards"] == 0, "5★ grunt shards cleared")
	_check(cards["arrow"].size() == 3, "entry normalized to exactly unlocked/stars/shards")
	_check(int(out["chests"]) == 0, "negative chests clamped 0")
	_check(cards.size() == GameData.ALL_CARD_IDS.size(), "unknown ids not added")
	# cannon 係銀階：raw silver "4" + 5★ 轉移 3 = 7；grunt 木階：raw wood 2 + 6 = 8
	var universal: Dictionary = out["universal_shards"]
	_check(int(universal["wood"]) == 8, "5★ grunt +6 -> wood universal 8 (got %d)" % int(universal["wood"]))
	_check(int(universal["bronze"]) == 0, "negative universal clamped 0")
	_check(int(universal["silver"]) == 7, "5★ cannon +3 -> silver universal 7 (got %d)" % int(universal["silver"]))
	_check(int(universal["gold"]) == 0, "bad universal string -> 0")
	_check(int(universal["diamond"]) == 1, "universal diamond 1")
	_check(out["version"] == 3, "normalized version 3")
	var out2: Dictionary = GameMeta.normalize_inventory({"chests": 4.8})
	_check(int(out2["chests"]) == 4, "chests 4.8 -> 4")
	_check(out2["cards"]["grunt"]["unlocked"] == true and out2["cards"]["grunt"]["stars"] == 1, "missing cards default (starter unlocked)")
	_check(out2["cards"]["sniper"]["unlocked"] == false, "missing non-starter stays locked")
	var out3: Dictionary = GameMeta.normalize_inventory({"cards": {"zzz": {"stars": 3}}, "chests": "5"})
	_check(int(out3["chests"]) == 5, "chest numeric string")
	_check(not out3["cards"].has("zzz"), "unknown card dropped")


func _test_normalize_deck() -> void:
	var fallback: Dictionary = {"tower_cards": GameData.DEFAULT_TOWER_DECK.duplicate(), "monster_cards": GameData.DEFAULT_MONSTER_DECK.duplicate()}
	_check(GameMeta.normalize_deck(null) == fallback, "null deck -> default")
	_check(GameMeta.normalize_deck(5) == fallback, "non-dict deck -> default")
	var towers: Array = ["arrow", "cannon", "frost", "tesla", "venom", "sniper"]
	var monsters: Array = ["grunt", "runner", "brute", "ram", "shield", "healer"]
	var ok: Dictionary = GameMeta.normalize_deck({"tower_cards": towers, "monster_cards": monsters})
	_check(ok["tower_cards"] == towers and ok["monster_cards"] == monsters, "valid custom deck kept in order")
	ok["tower_cards"].append("vault")
	ok["monster_cards"][0] = "healer"
	_check(towers.size() == 6 and towers[0] == "arrow" and monsters[0] == "grunt", "returned arrays are copies")
	# 太短
	_check(GameMeta.normalize_deck({"tower_cards": towers.slice(0, 5), "monster_cards": monsters}) == fallback, "short tower deck -> fallback")
	# 重複 → 過濾後得 5 張 → fallback
	var dup: Array = ["arrow", "arrow", "cannon", "frost", "tesla", "venom"]
	_check(GameMeta.normalize_deck({"tower_cards": dup, "monster_cards": monsters}) == fallback, "duplicate id -> fallback")
	# 未知 id
	var unk: Array = ["arrow", "cannon", "frost", "tesla", "venom", "dragon"]
	_check(GameMeta.normalize_deck({"tower_cards": unk, "monster_cards": monsters}) == fallback, "unknown tower -> fallback")
	# 怪物放錯欄
	var mixed: Array = ["grunt", "runner", "brute", "ram", "shield", "arrow"]
	_check(GameMeta.normalize_deck({"tower_cards": towers, "monster_cards": mixed}) == fallback, "tower id in monster deck -> fallback")
	# 7 張
	_check(GameMeta.normalize_deck({"tower_cards": towers + ["watcher"], "monster_cards": monsters}) == fallback, "7 towers -> fallback")
	# 非字串 element
	var weird: Array = ["arrow", "cannon", "frost", "tesla", "venom", 7]
	_check(GameMeta.normalize_deck({"tower_cards": weird, "monster_cards": monsters}) == fallback, "non-string element -> fallback")
	# 有 inventory 時要已解鎖
	var inv: Dictionary = GameMeta.create_initial_inventory()
	var locked_towers: Array = ["arrow", "cannon", "frost", "tesla", "venom", "sniper"]
	_check(GameMeta.normalize_deck({"tower_cards": locked_towers, "monster_cards": monsters}, inv) == fallback, "locked tower filtered -> fallback when inv given")
	inv["cards"]["sniper"]["unlocked"] = true
	inv["cards"]["brute"]["unlocked"] = true
	inv["cards"]["healer"]["unlocked"] = true
	var ok2: Dictionary = GameMeta.normalize_deck({"tower_cards": locked_towers, "monster_cards": monsters}, inv)
	_check(ok2["tower_cards"] == locked_towers and ok2["monster_cards"] == monsters, "unlocked cards pass normalize_deck with inv")


func _test_save_load_roundtrip() -> void:
	var p: String = _temp_path("roundtrip")
	var m := GameMeta.new(p)
	var towers: Array = ["venom", "tesla", "watcher", "frost", "cannon", "arrow"]
	var monsters: Array = ["ram", "shade", "shield", "mossling", "runner", "grunt"]
	_check(m.set_deck(towers, monsters), "set valid starter deck")
	m.inventory["cards"]["arrow"]["stars"] = 2
	m.inventory["cards"]["arrow"]["shards"] = 4
	m.inventory["cards"]["grunt"]["stars"] = 3
	m.inventory["cards"]["titan"]["unlocked"] = true
	m.inventory["cards"]["titan"]["stars"] = 2
	m.inventory["cards"]["titan"]["shards"] = 5
	m.inventory["universal_shards"]["wood"] = 3
	m.add_chests(2)
	m.save_preset(1, towers, monsters)
	m.set_tutorial_seen(true)
	m.set_muted(true)
	m.save_profile()
	_check(FileAccess.file_exists(p), "profile file written")
	var parsed: Dictionary = JSON.parse_string(_read_text(p))
	_check(int(parsed.get("version", 0)) == 3, "saved version 3")
	_check(int(parsed["inventory"].get("version", 0)) == 3, "saved inventory version 3")
	_check(parsed.has("inventory") and parsed.has("deck") and parsed.has("presets"), "saved keys")
	var m2 := GameMeta.new(p)
	_check(m2.is_unlocked("arrow") and m2.get_stars("arrow") == 2 and m2.get_shards("arrow") == 4, "roundtrip arrow 2★/4")
	_check(m2.get_stars("grunt") == 3, "roundtrip grunt 3★")
	_check(m2.is_unlocked("titan") and m2.get_stars("titan") == 2 and m2.get_shards("titan") == 5, "roundtrip unlocked titan 2★/5")
	_check(m2.get_universal("wood") == 3, "roundtrip universal wood 3")
	_check(m2.chests() == 2, "roundtrip chests 2")
	_check(m2.tutorial_seen == true and m2.muted == true, "roundtrip flags")
	_check(m2.get_deck() == {"tower_cards": towers, "monster_cards": monsters}, "roundtrip custom deck")
	_check(m2.get_stars("tesla") == 1 and m2.get_shards("tesla") == 0 and m2.is_unlocked("tesla"), "untouched cards stay default")
	_check(m2.get_preset(1, "single") != null and m2.get_preset(1, "single")["tower_cards"] == towers, "roundtrip preset slot 1")
	# 改返回嘅 deck 唔會影響 meta
	var d: Dictionary = m2.get_deck()
	d["tower_cards"].append("vault")
	d["tower_cards"][0] = "vault"
	_check(m2.get_deck()["tower_cards"] == towers, "get_deck returns copies")


func _test_presets() -> void:
	var p: String = _temp_path("presets")
	var m := GameMeta.new(p)
	_check(m.get_presets("single") == [null, null, null], "fresh single presets empty")
	_check(m.get_presets("double") == [null, null, null], "fresh double presets empty")
	_check(m.get_preset(0) == null and m.get_preset(5) == null, "fresh preset null / out of range null")
	var towers: Array = ["arrow", "cannon", "frost", "watcher", "tesla", "venom"]
	var towers2: Array = ["venom", "tesla", "watcher", "frost", "cannon", "arrow"]
	var monsters: Array = ["grunt", "runner", "mossling", "shield", "shade", "ram"]
	_check(m.save_preset(0, towers, monsters), "save preset slot 0")
	var slot = m.get_preset(0)
	_check(slot != null and slot["tower_cards"] == towers and slot["monster_cards"] == monsters, "preset slot 0 content")
	_check(slot.has("saved_at") and int(slot["saved_at"]) > 0, "preset has saved_at")
	slot["tower_cards"].append("vault")
	_check(m.get_preset(0)["tower_cards"] == towers, "get_preset returns copy")
	_check(m.save_preset(0, towers2, monsters), "overwrite preset slot 0")
	_check(m.get_preset(0)["tower_cards"] == towers2, "preset overwritten")
	_check(not m.save_preset(3, towers, monsters), "slot 3 rejected")
	_check(not m.save_preset(-1, towers, monsters), "slot -1 rejected")
	_check(not m.save_preset(1, towers, monsters, "double"), "double mode save rejected")
	_check(not m.save_preset(1, ["arrow"], monsters), "short preset deck rejected")
	var locked: Array = ["arrow", "cannon", "frost", "tesla", "venom", "sniper"]
	_check(not m.save_preset(1, locked, monsters), "locked card preset rejected")
	m.inventory["cards"]["sniper"]["unlocked"] = true
	_check(m.save_preset(2, locked, monsters), "unlocked card preset accepted")
	_check(m.get_presets("single").size() == 3 and m.get_presets("single")[1] == null, "preset list slots")
	# 持久化
	var m2 := GameMeta.new(p)
	_check(m2.get_preset(0)["tower_cards"] == towers2 and m2.get_preset(2)["tower_cards"] == locked, "presets persisted")
	_check(m2.clear_preset(0), "clear preset 0")
	_check(m2.get_preset(0) == null, "cleared preset null")
	_check(m2.clear_preset(0), "clear empty preset returns true")
	_check(not m2.clear_preset(3), "clear invalid index false")
	_check(not m2.clear_preset(1, "double"), "clear double mode false")
	var m3 := GameMeta.new(p)
	_check(m3.get_preset(0) == null and m3.get_preset(2) != null, "clear persisted")
	_check(m3.get_presets("double") == [null, null, null], "double presets stay empty")


func _test_corrupted_and_bad_files() -> void:
	var p: String = _temp_path("corrupt")
	_write_text(p, "{ this is not json")
	var m := GameMeta.new(p)
	_check(m.get_stars("arrow") == 1 and m.chests() == 0, "corrupt json -> defaults")
	_check(m.get_deck()["tower_cards"] == GameData.DEFAULT_TOWER_DECK, "corrupt json deck default")
	_write_text(p, "[1, 2, 3]")
	m = GameMeta.new(p)
	_check(m.get_stars("arrow") == 1, "json array -> defaults")
	# 舊版（冇 version）= legacy：列出嘅卡 unlocked=true、未列出都 unlocked=true；stars 夾 5
	_write_text(p, "{\"inventory\": {\"cards\": {\"arrow\": {\"stars\": 99}}, \"chests\": \"7\"}, \"deck\": {\"tower_cards\": [\"arrow\"], \"monster_cards\": []}, \"tutorial_seen\": true, \"extra\": 123}")
	m = GameMeta.new(p)
	_check(m.get_stars("arrow") == 5, "partial legacy inventory clamped stars 5")
	_check(m.chests() == 7, "partial inventory chests string parsed")
	_check(m.get_deck()["tower_cards"] == GameData.DEFAULT_TOWER_DECK, "bad deck in file -> default")
	_check(m.tutorial_seen == true and m.muted == false, "flags from partial file")
	_check(m.is_unlocked("titan") and m.get_stars("titan") == 1, "legacy partial file unlocks all cards")
	m.save_profile()
	var parsed: Dictionary = JSON.parse_string(_read_text(p))
	_check(not parsed.has("extra"), "unknown keys dropped on save")
	_check(int(parsed.get("version", 0)) == 3, "resaved version 3")
	# 寫入唔到（目錄路徑）唔會 crash
	var m2 := GameMeta.new("user://test_meta_dir_that_is_a_dir/profile.json")
	m2.save_profile()
	_check(true, "save to unwritable path doesn't crash")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_meta_dir_that_is_a_dir/profile.json"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_meta_dir_that_is_a_dir"))


func _test_chests_and_star_up() -> void:
	var p: String = _temp_path("chests")
	var m := GameMeta.new(p)
	_check(GameData.star_shard_cost("arrow", 2) == 10, "arrow 1->2★ cost 10")
	_check(GameData.star_shard_cost("arrow", 3) == 20, "arrow 2->3★ cost 20")
	_check(GameData.star_shard_cost("arrow", 4) == 30, "arrow 3->4★ cost 30")
	_check(GameData.star_shard_cost("arrow", 5) == 40, "arrow 4->5★ cost 40")
	_check(not m.can_star_up("arrow"), "no shards -> cannot star up")
	_check(m.star_up("arrow") == false, "star_up fails with 0 shards")
	_check(m.get_stars("arrow") == 1, "stars unchanged after failed star_up")
	m.inventory["cards"]["arrow"]["shards"] = 9
	_check(not m.can_star_up("arrow"), "9 shards not enough")
	m.inventory["cards"]["arrow"]["shards"] = 10
	_check(m.can_star_up("arrow"), "10 shards can star up")
	var pay: Dictionary = m.split_payment("arrow", 10)
	_check(int(pay["original"]) == 10 and int(pay["universal"]) == 0 and pay["tier"] == "wood" and pay["can_pay"] == true and int(pay["short"]) == 0, "split_payment all original")
	_check(m.star_up("arrow") == true, "star_up 1->2 succeeds")
	_check(m.get_stars("arrow") == 2 and m.get_shards("arrow") == 0, "2★ with 0 shards left")
	m.inventory["cards"]["arrow"]["shards"] = 25
	_check(m.star_up("arrow") == true, "star_up 2->3 succeeds")
	_check(m.get_stars("arrow") == 3 and m.get_shards("arrow") == 5, "3★ with 5 shards left")
	m.inventory["cards"]["arrow"]["shards"] = 30
	_check(m.star_up("arrow") == true, "star_up 3->4 succeeds")
	_check(m.get_stars("arrow") == 4 and m.get_shards("arrow") == 0, "4★ with 0 shards")
	m.inventory["cards"]["arrow"]["shards"] = 45
	_check(m.star_up("arrow") == true, "star_up 4->5 succeeds")
	_check(m.get_stars("arrow") == 5 and m.get_shards("arrow") == 0, "5★ shards 0")
	_check(m.get_universal("wood") == 5, "5★ leftover 5 shards -> wood universal 5 (got %d)" % m.get_universal("wood"))
	_check(not m.can_star_up("arrow"), "5★ cannot star up")
	m.inventory["cards"]["arrow"]["shards"] = 100
	_check(m.star_up("arrow") == false, "5★ star_up false even with shards")
	_check(m.get_shards("arrow") == 100, "shards untouched when star_up refused")
	# 寫檔驗證（最後一次成功 star_up 時 arrow 5★/0、universal 5；之後直接改 shards=100 冇 save）
	var m2 := GameMeta.new(p)
	_check(m2.get_stars("arrow") == 5 and m2.get_shards("arrow") == 0 and m2.get_universal("wood") == 5, "star_up persisted (stars=%d shards=%d univ=%d)" % [m2.get_stars("arrow"), m2.get_shards("arrow"), m2.get_universal("wood")])
	# 混合支付：原始先、萬能補尾
	m2.inventory["cards"]["grunt"]["shards"] = 4
	m2.inventory["universal_shards"]["wood"] = 6
	var pay2: Dictionary = m2.split_payment("grunt", 10)
	_check(int(pay2["original"]) == 4 and int(pay2["universal"]) == 6 and pay2["can_pay"] == true and int(pay2["short"]) == 0, "split_payment 4 original + 6 universal")
	_check(m2.can_star_up("grunt"), "mixed payment can_star_up")
	_check(m2.star_up("grunt") == true, "mixed payment star_up")
	_check(m2.get_stars("grunt") == 2 and m2.get_shards("grunt") == 0 and m2.get_universal("wood") == 0, "mixed payment consumed both")
	# 原始優先：原始夠就唔用萬能
	m2.inventory["cards"]["mossling"]["shards"] = 12
	m2.inventory["universal_shards"]["wood"] = 5
	var pay3: Dictionary = m2.split_payment("mossling", 10)
	_check(int(pay3["original"]) == 10 and int(pay3["universal"]) == 0, "split_payment prefers original")
	_check(m2.star_up("mossling") == true and m2.get_shards("mossling") == 2 and m2.get_universal("wood") == 5, "original first leaves universal untouched")
	# 唔夠：short 報告差幾多
	m2.inventory["cards"]["runner"]["shards"] = 3
	m2.inventory["universal_shards"]["wood"] = 2
	var pay4: Dictionary = m2.split_payment("runner", 10)
	_check(int(pay4["original"]) == 3 and int(pay4["universal"]) == 2 and pay4["can_pay"] == false and int(pay4["short"]) == 5, "split_payment short 5")
	_check(not m2.can_star_up("runner") and m2.star_up("runner") == false, "insufficient mixed cannot star up")
	# 未解鎖卡唔可以升星（就算碎片夠）
	m2.inventory["cards"]["titan"]["shards"] = 100
	m2.inventory["universal_shards"]["diamond"] = 100
	_check(not m2.can_star_up("titan") and m2.star_up("titan") == false, "locked card cannot star up")
	# 解鎖：原始碎片 only
	_check(GameData.card_unlock_cost("titan") == 2, "titan unlock cost 2 diamond shards")
	m2.inventory["cards"]["dragon"]["shards"] = 1
	m2.inventory["universal_shards"]["diamond"] = 100
	_check(not m2.can_unlock("dragon") and m2.unlock_card("dragon") == false, "1 shard + 100 universal cannot unlock (universal unusable)")
	m2.inventory["cards"]["dragon"]["shards"] = 3
	_check(m2.can_unlock("dragon"), "3 diamond shards can unlock dragon (cost 2)")
	_check(m2.unlock_card("dragon") == true, "unlock dragon succeeds")
	_check(m2.is_unlocked("dragon") and m2.get_stars("dragon") == 1 and m2.get_shards("dragon") == 1, "unlocked dragon 1★ with 1 shard left")
	_check(m2.get_universal("diamond") == 100, "unlock doesn't touch universal")
	_check(not m2.can_unlock("dragon") and m2.unlock_card("dragon") == false, "already unlocked cannot unlock again")
	_check(not m2.can_unlock("grunt") and m2.unlock_card("grunt") == false, "unlocked card unlock false")
	# 5★ 時用萬能補尾
	m2.inventory["cards"]["mossling"]["stars"] = 4
	m2.inventory["cards"]["mossling"]["shards"] = 3
	m2.inventory["universal_shards"]["wood"] = 37
	var pay5: Dictionary = m2.split_payment("mossling", 40)
	_check(int(pay5["original"]) == 3 and int(pay5["universal"]) == 37 and pay5["can_pay"] == true, "5★ split 3 original + 37 universal")
	_check(m2.star_up("mossling") == true, "5★ star_up with universal")
	_check(m2.get_stars("mossling") == 5 and m2.get_shards("mossling") == 0 and m2.get_universal("wood") == 0, "5★ consumes both, no leftover")
	# 持久化 + chests
	var m3 := GameMeta.new(p)
	_check(m3.is_unlocked("dragon") and m3.get_shards("dragon") == 1, "unlock persisted")
	_check(m3.get_stars("mossling") == 5 and m3.get_stars("grunt") == 2 and m3.get_stars("runner") == 1, "star ups persisted")
	m3.add_chests(3)
	_check(m3.chests() == 3, "add_chests 3")
	m3.add_chests(2.9)
	_check(m3.chests() == 5, "add_chests floors 2.9 -> +2")
	m3.add_chests(-10)
	_check(m3.chests() == 0, "add_chests clamps at 0")
	_check(m3.award_chest() == GameData.CHESTS_PER_MATCH, "award_chest returns new total")
	var m4 := GameMeta.new(p)
	_check(m4.chests() == GameData.CHESTS_PER_MATCH, "award_chest saved")
	# card_entry 未知卡
	_check(m4.get_stars("unknown_card") == 1 and m4.get_shards("unknown_card") == 0 and not m4.is_unlocked("unknown_card"), "unknown card defaults")
	_check(not m4.can_unlock("unknown_card") and not m4.can_star_up("unknown_card"), "unknown card cannot unlock/star up")
	_check(m4.card_entry("unknown_card").get("stars", 0) == 1, "card_entry creates entry")


func _test_chest_pool_and_open() -> void:
	var p: String = _temp_path("open")
	var m := GameMeta.new(p)
	_check(m.open_chest(Mulberry32.new(1)).is_empty(), "open with 0 chests -> []")
	_check(m.chests() == 0, "open with 0 chests doesn't go negative")
	_check(m.chest_pool().size() == GameData.ALL_CARD_IDS.size(), "fresh pool = all 32")
	# 滿星卡仍喺 pool（改為轉萬能）
	m.inventory["cards"]["arrow"]["stars"] = 5
	var pool: Array = m.chest_pool()
	_check(pool.size() == GameData.ALL_CARD_IDS.size() and pool.has("arrow"), "pool includes 5★ card")
	# 重設做初始，用 Mulberry32(1) 開箱
	m.inventory = GameMeta.create_initial_inventory()
	m.inventory["chests"] = 2
	var reveals: Array = m.open_chest(Mulberry32.new(1))
	_check(reveals.size() == GameData.CARDS_PER_CHEST, "chest reveals 3 cards")
	_check(m.chests() == 1, "chest count decremented")
	_check(reveals[0]["card_id"] == "mossling", "rng(1) reveal 0 mossling (got %s)" % str(reveals[0].get("card_id", "")))
	_check(reveals[1]["card_id"] == "arrow", "rng(1) reveal 1 arrow (got %s)" % str(reveals[1].get("card_id", "")))
	_check(reveals[2]["card_id"] == "grunt", "rng(1) reveal 2 grunt (got %s)" % str(reveals[2].get("card_id", "")))
	_check(reveals[0]["kind"] == "shard" and int(reveals[0]["amount"]) == 1 and int(reveals[0]["after"]) == 1 and int(reveals[0]["stars"]) == 1, "reveal 0 payload shard/1/after 1/stars 1")
	_check(reveals[0]["tier"] == "wood", "reveal 0 tier wood")
	_check(m.get_shards("mossling") == 1 and m.get_shards("arrow") == 1 and m.get_shards("grunt") == 1, "shards added to inventory")
	_check(m.get_shards("cannon") == 0, "undrawn cards unchanged")
	# 再開：累積碎片
	m.inventory["cards"]["grunt"]["shards"] = 9
	var r2: Array = m.open_chest(Mulberry32.new(1))
	_check(m.get_shards("mossling") == 2 and m.get_shards("arrow") == 2, "second chest increments again")
	_check(m.get_shards("grunt") == 10 and m.get_stars("grunt") == 1, "shards reach 10 (no auto star-up)")
	_check(m.can_star_up("grunt"), "grunt ready to star up manually")
	_check(m.chests() == 0, "chests now 0")
	_check(m.open_chest(Mulberry32.new(1)).is_empty(), "empty again -> []")
	# 開箱結果有存檔
	var m2 := GameMeta.new(p)
	_check(m2.get_shards("mossling") == 2 and m2.get_shards("grunt") == 10, "open_chest persisted")
	# 滿星轉萬能：三個抽中卡都 5★ → 全部轉木階萬能
	var m3 := GameMeta.new(_temp_path("open3"))
	for id in ["mossling", "arrow", "grunt"]:
		m3.inventory["cards"][id]["stars"] = 5
		m3.inventory["cards"][id]["shards"] = 0
	m3.inventory["chests"] = 1
	var r3: Array = m3.open_chest(Mulberry32.new(1))
	_check(r3.size() == 3, "5★ chest still reveals 3")
	_check(r3[0]["card_id"] == "mossling" and r3[0]["kind"] == "universal" and int(r3[0]["amount"]) == 1 and int(r3[0]["after_universal"]) == 1, "5★ mossling -> universal +1")
	_check(r3[1]["card_id"] == "arrow" and r3[1]["kind"] == "universal", "5★ arrow -> universal")
	_check(r3[2]["card_id"] == "grunt" and r3[2]["kind"] == "universal", "5★ grunt -> universal")
	_check(m3.get_shards("mossling") == 0 and m3.get_shards("arrow") == 0 and m3.get_shards("grunt") == 0, "5★ cards gain no shards")
	_check(m3.get_universal("wood") == 3, "3 universal wood from 3 5★ draws (got %d)" % m3.get_universal("wood"))
	_check(m3.chests() == 0, "5★ chest decremented")
	# 混合：mossling 5★、arrow/grunt 未滿 → 1 萬能 + 2 碎片
	var m4 := GameMeta.new(_temp_path("open4"))
	m4.inventory["cards"]["mossling"]["stars"] = 5
	m4.inventory["chests"] = 1
	var r4: Array = m4.open_chest(Mulberry32.new(1))
	_check(r4[0]["kind"] == "universal" and r4[1]["kind"] == "shard" and r4[2]["kind"] == "shard", "mixed 5★/normal reveals")
	_check(m4.get_universal("wood") == 1 and m4.get_shards("arrow") == 1 and m4.get_shards("grunt") == 1, "mixed universal + shards")


func _test_deck_setter() -> void:
	var p: String = _temp_path("deck")
	var m := GameMeta.new(p)
	var starter_towers: Array = GameData.DEFAULT_TOWER_DECK.duplicate()
	var starter_monsters: Array = GameData.DEFAULT_MONSTER_DECK.duplicate()
	var towers: Array = ["venom", "tesla", "watcher", "frost", "cannon", "arrow"]
	var monsters: Array = ["ram", "shade", "shield", "mossling", "runner", "grunt"]
	_check(m.set_deck(towers, monsters) == true, "reordered starter deck accepted")
	_check(m.get_deck()["tower_cards"] == towers, "deck stored")
	var m2 := GameMeta.new(p)
	_check(m2.get_deck()["monster_cards"] == monsters, "deck saved")
	_check(m2.set_deck(["arrow"], monsters) == false, "short deck rejected")
	_check(m2.get_deck()["tower_cards"] == towers, "rejected deck doesn't change stored")
	_check(m2.set_deck(["arrow", "arrow", "cannon", "frost", "tesla", "venom"], monsters) == false, "duplicate rejected")
	_check(m2.set_deck(["arrow", "cannon", "frost", "tesla", "venom", "nope"], monsters) == false, "unknown rejected")
	_check(m2.set_deck(towers, ["grunt", "runner", "brute", "ram", "shield", 3]) == false, "non-string rejected")
	_check(m2.get_deck() == {"tower_cards": towers, "monster_cards": monsters}, "deck intact after rejections")
	# 未解鎖卡唔准入牌組
	var locked_towers: Array = ["arrow", "cannon", "frost", "watcher", "tesla", "sniper"]
	_check(m2.set_deck(locked_towers, starter_monsters) == false, "locked tower rejected")
	var locked_monsters: Array = ["grunt", "runner", "mossling", "shield", "shade", "healer"]
	_check(m2.set_deck(starter_towers, locked_monsters) == false, "locked monster rejected")
	m2.inventory["cards"]["sniper"]["unlocked"] = true
	m2.inventory["cards"]["healer"]["unlocked"] = true
	_check(m2.set_deck(locked_towers, locked_monsters) == true, "unlocked cards accepted in deck")
	_check(m2.get_deck()["tower_cards"] == locked_towers and m2.get_deck()["monster_cards"] == locked_monsters, "new deck stored")


func _test_settings_and_match_options() -> void:
	var p: String = _temp_path("opts")
	var m := GameMeta.new(p)
	m.set_tutorial_seen(true)
	_check(GameMeta.new(p).tutorial_seen == true, "tutorial_seen saved")
	m.set_muted(true)
	_check(GameMeta.new(p).muted == true, "muted saved")
	m.set_muted(false)
	_check(GameMeta.new(p).muted == false, "muted false saved")
	# 設兩張星級
	m.inventory["cards"]["arrow"]["stars"] = 3
	m.inventory["cards"]["grunt"]["stars"] = 2
	var opts: Dictionary = m.new_match_options()
	_check(opts.has("deck") and opts.has("tower_stars") and opts.has("monster_stars"), "match options keys")
	_check(opts["deck"]["tower_cards"] == GameData.DEFAULT_TOWER_DECK, "options deck towers")
	_check(opts["deck"]["monster_cards"] == GameData.DEFAULT_MONSTER_DECK, "options deck monsters")
	_check(opts["tower_stars"].size() == GameData.TOWER_ORDER.size(), "tower_stars has all 12")
	_check(opts["monster_stars"].size() == GameData.MONSTER_ORDER.size(), "monster_stars has all 20")
	_check(opts["tower_stars"]["arrow"] == 3 and opts["tower_stars"]["cannon"] == 1, "tower stars values")
	_check(opts["monster_stars"]["grunt"] == 2 and opts["monster_stars"]["runner"] == 1, "monster stars values")
	# 可以用嚟開局
	var s := Simulation.new()
	s.start_match(1, opts)
	_check(int(s.state.players[0].tower_stars["arrow"]) == 3, "match options feed Simulation")
	_check(s.state.players[0].tower_cards == GameData.DEFAULT_TOWER_DECK, "options deck fed to Simulation")
	opts["tower_stars"]["arrow"] = 1
	opts["deck"]["tower_cards"].append("vault")
	_check(m.get_stars("arrow") == 3 and m.get_deck()["tower_cards"].size() == 6, "match options are copies")


func _test_nested_dir_save() -> void:
	var dir: String = "user://test_meta_nested_%d" % Time.get_ticks_usec()
	var p: String = dir + "/sub/profile.json"
	_files.append(p)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir))
	var m := GameMeta.new(p)
	m.add_chests(1)
	m.save_profile()
	_check(FileAccess.file_exists(p), "nested dir created and file saved")
	var m2 := GameMeta.new(p)
	_check(m2.chests() == 1, "nested file reloaded")
	for candidate in [p, p + ".tmp", p + ".bak"]:
		if FileAccess.file_exists(candidate):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(candidate))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(p.get_base_dir()))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir))


func _test_monster_tiers_and_migration() -> void:
	# 五級權重（寶箱）：木 45／銅 27／銀 16／金 9／鑽 3；塔固定 25
	_check(GameData.chest_weight("grunt") == 45 and GameData.chest_weight("swarm") == 45, "wood weight 45")
	_check(GameData.chest_weight("bat") == 27 and GameData.chest_weight("shade") == 27, "bronze weight 27")
	_check(GameData.chest_weight("bomber") == 16 and GameData.chest_weight("ram") == 16, "silver weight 16")
	_check(GameData.chest_weight("splitter") == 9 and GameData.chest_weight("warlord") == 9, "gold weight 9")
	_check(GameData.chest_weight("assassin") == 3 and GameData.chest_weight("titan") == 3, "diamond weight 3")
	_check(GameData.chest_weight("arrow") == 25 and GameData.chest_weight("vault") == 25, "tower weight 25")
	var total_weight: int = 0
	for id in GameData.ALL_CARD_IDS:
		total_weight += GameData.chest_weight(id)
	_check(total_weight == 700, "full pool weight 700 (towers 300 + monsters 400) (got %d)" % total_weight)
	_check(GameMeta.pick_weighted(GameData.ALL_CARD_IDS, 0.0) == "arrow", "pick_weighted r=0 -> first arrow")
	_check(GameMeta.pick_weighted(GameData.ALL_CARD_IDS, 0.1) == "frost", "pick_weighted r=0.1 -> 3rd tower frost")
	_check(GameMeta.pick_weighted(GameData.ALL_CARD_IDS, 0.999) == "titan", "pick_weighted r=0.999 -> last titan")
	_check(GameMeta.pick_weighted(["grunt", "titan"], 0.9) == "grunt", "weighted grunt 45 vs titan 3 (r=0.9)")
	_check(GameMeta.pick_weighted(["grunt", "titan"], 0.95) == "titan", "weighted titan past grunt 45/48")
	# 升星碎片成本＝step × (target−1)：木／銅 10,20,30,40；銀 8,16,24,32；金 6,12,18,24；鑽 4,8,12,16
	for id in ["swarm", "grunt", "runner", "mossling", "bat", "shield", "shade", "brute"]:
		_check(GameData.star_shard_cost(id, 2) == 10 and GameData.star_shard_cost(id, 3) == 20 and GameData.star_shard_cost(id, 4) == 30 and GameData.star_shard_cost(id, 5) == 40, "%s wood/bronze 10/20/30/40" % id)
	for id in ["bomber", "berserker", "healer", "ram"]:
		_check(GameData.star_shard_cost(id, 2) == 8 and GameData.star_shard_cost(id, 3) == 16 and GameData.star_shard_cost(id, 4) == 24 and GameData.star_shard_cost(id, 5) == 32, "%s silver 8/16/24/32" % id)
	for id in ["splitter", "gargoyle", "colossus", "warlord"]:
		_check(GameData.star_shard_cost(id, 2) == 6 and GameData.star_shard_cost(id, 3) == 12 and GameData.star_shard_cost(id, 4) == 18 and GameData.star_shard_cost(id, 5) == 24, "%s gold 6/12/18/24" % id)
	for id in ["assassin", "immortal", "dragon", "titan"]:
		_check(GameData.star_shard_cost(id, 2) == 4 and GameData.star_shard_cost(id, 3) == 8 and GameData.star_shard_cost(id, 4) == 12 and GameData.star_shard_cost(id, 5) == 16, "%s diamond 4/8/12/16" % id)
	_check(GameData.star_shard_cost("arrow", 2) == 10 and GameData.star_shard_cost("arrow", 5) == 40, "wood tower 10/40")
	_check(GameData.star_shard_cost("twin", 2) == 6 and GameData.star_shard_cost("twin", 5) == 24, "gold tower 6/24")
	_check(GameData.star_shard_cost("amplifier", 2) == 4 and GameData.star_shard_cost("amplifier", 5) == 16, "diamond tower 4/16")
	_check(GameData.star_shard_cost("grunt", 1) == -1 and GameData.star_shard_cost("grunt", 6) == -1 and GameData.star_shard_cost("nope", 2) == -1, "invalid target/card -> -1")
	# 怪獸升星流程（銀：8/16/24/32）
	var pm := GameMeta.new(_temp_path("monster_star"))
	pm.inventory["cards"]["bomber"]["unlocked"] = true
	pm.inventory["cards"]["bomber"]["shards"] = 7
	_check(not pm.can_star_up("bomber"), "bomber 7 shards not enough")
	pm.inventory["cards"]["bomber"]["shards"] = 8
	_check(pm.star_up("bomber") == true and pm.get_stars("bomber") == 2 and pm.get_shards("bomber") == 0, "bomber 1->2★ at 8 shards")
	pm.inventory["cards"]["bomber"]["shards"] = 16
	_check(pm.star_up("bomber") == true and pm.get_stars("bomber") == 3 and pm.get_shards("bomber") == 0, "bomber 2->3★ at 16 shards")
	pm.inventory["cards"]["bomber"]["shards"] = 24
	_check(pm.star_up("bomber") == true and pm.get_stars("bomber") == 4 and pm.get_shards("bomber") == 0, "bomber 3->4★ at 24 shards")
	pm.inventory["cards"]["bomber"]["shards"] = 32
	_check(pm.star_up("bomber") == true and pm.get_stars("bomber") == 5 and pm.get_shards("bomber") == 0, "bomber 4->5★ at 32 shards")
	_check(not pm.can_star_up("bomber"), "bomber 5★ max")
	# 木怪 10/20/30/40
	pm.inventory["cards"]["mossling"]["shards"] = 10
	_check(pm.star_up("mossling") == true and pm.get_stars("mossling") == 2, "mossling 1->2★ at 10")
	pm.inventory["cards"]["mossling"]["shards"] = 20
	_check(pm.star_up("mossling") == true and pm.get_stars("mossling") == 3, "mossling 2->3★ at 20")
	pm.inventory["cards"]["mossling"]["shards"] = 30
	_check(pm.star_up("mossling") == true and pm.get_stars("mossling") == 4, "mossling 3->4★ at 30")
	pm.inventory["cards"]["mossling"]["shards"] = 40
	_check(pm.star_up("mossling") == true and pm.get_stars("mossling") == 5, "mossling 4->5★ at 40")
	# 舊 v1 存檔遷移：legacy 全部解鎖、copies → shards、5★ copies 轉萬能、寫返 version 3
	var p: String = _temp_path("migrate_v1")
	var old_cards: Dictionary = {
		"arrow": {"stars": 2, "copies": 3},
		"grunt": {"stars": 3, "copies": 7},
		"shade": {"stars": 2, "copies": 5},
		"healer": {"stars": 2, "copies": 1},
		"splitter": {"stars": 3, "copies": 0},
		"colossus": {"stars": 5, "copies": 3},
	}
	var old_monsters: Array = ["grunt", "runner", "brute", "ram", "shield", "healer"]
	var old_profile: Dictionary = {
		"version": 1,
		"inventory": {"version": 1, "cards": old_cards, "chests": 2},
		"deck": {"tower_cards": GameData.DEFAULT_TOWER_DECK.duplicate(), "monster_cards": old_monsters},
		"tutorial_seen": true,
		"muted": false,
	}
	_write_text(p, JSON.stringify(old_profile))
	var mm := GameMeta.new(p)
	_check(mm.is_unlocked("grunt") and mm.get_stars("grunt") == 3 and mm.get_shards("grunt") == 7, "migrate: old grunt 3★/7 shards")
	_check(mm.is_unlocked("shade") and mm.get_stars("shade") == 2 and mm.get_shards("shade") == 5, "migrate: old shade 2★/5 shards")
	_check(mm.is_unlocked("healer") and mm.get_stars("healer") == 2 and mm.get_shards("healer") == 1, "migrate: old healer 2★/1")
	_check(mm.is_unlocked("splitter") and mm.get_stars("splitter") == 3 and mm.get_shards("splitter") == 0, "migrate: old splitter 3★")
	_check(mm.is_unlocked("arrow") and mm.get_stars("arrow") == 2 and mm.get_shards("arrow") == 3, "migrate: tower 2★/3 shards")
	_check(mm.get_stars("colossus") == 5 and mm.get_shards("colossus") == 0 and mm.get_universal("gold") == 3, "migrate: 5★ colossus copies -> gold universal 3")
	_check(mm.is_unlocked("runner") and mm.get_stars("runner") == 1 and mm.get_shards("runner") == 0, "migrate: unlisted old card 1★/0")
	_check(mm.chests() == 2 and mm.tutorial_seen == true, "migrate: chests + flags kept")
	var new_ids: Array = ["swarm", "mossling", "bat", "gargoyle", "assassin", "immortal", "dragon", "titan"]
	for id in new_ids:
		_check(mm.is_unlocked(id) and mm.get_stars(id) == 1 and mm.get_shards(id) == 0, "migrate: legacy unlocks %s 1★/0" % id)
	_check(mm.inventory["cards"].size() == GameData.ALL_CARD_IDS.size(), "migrate: inventory has all 32 cards")
	_check(mm.get_deck()["monster_cards"] == old_monsters, "migrate: old 6-monster deck kept")
	# 新怪可以放入牌組
	_check(mm.set_deck(GameData.DEFAULT_TOWER_DECK, ["swarm", "mossling", "bat", "gargoyle", "assassin", "titan"]) == true, "new monsters accepted in deck")
	# 寫返檔案係 version 3、全部卡齊
	mm.save_profile()
	var saved: Dictionary = JSON.parse_string(_read_text(p))
	_check(int(saved.get("version", 0)) == 3, "migrated save writes version 3")
	_check(int(saved["inventory"].get("version", 0)) == 3, "migrated inventory version 3")
	_check(saved["inventory"]["cards"].size() == 32, "migrated save has 32 cards")
	_check(int(saved["inventory"]["cards"]["grunt"]["stars"]) == 3 and int(saved["inventory"]["cards"]["grunt"]["shards"]) == 7 and saved["inventory"]["cards"]["grunt"]["unlocked"] == true, "migrated save keeps grunt")
	_check(int(saved["inventory"]["cards"]["titan"]["stars"]) == 1 and saved["inventory"]["cards"]["titan"]["unlocked"] == true, "migrated save adds titan 1★ unlocked")
	_check(int(saved["inventory"]["universal_shards"]["gold"]) == 3, "migrated save keeps gold universal 3")
	# 再次載入冇變
	var mm2 := GameMeta.new(p)
	_check(mm2.get_stars("grunt") == 3 and mm2.get_shards("grunt") == 7 and mm2.get_stars("titan") == 1, "migrated profile reloads")
	_check(mm2.get_deck()["monster_cards"] == ["swarm", "mossling", "bat", "gargoyle", "assassin", "titan"], "migrated new deck reloads")


func _test_atomic_save() -> void:
	var p: String = _temp_path("atomic")
	var m := GameMeta.new(p)
	m.add_chests(1)
	_check(m.save_profile() == true, "atomic: first save returns true")
	_check(FileAccess.file_exists(p), "atomic: primary exists after first save")
	_check(not FileAccess.file_exists(p + ".bak"), "atomic: first save creates no backup")
	_check(not FileAccess.file_exists(p + ".tmp"), "atomic: no leftover .tmp after first save")
	var first_text: String = _read_text(p)
	m.add_chests(2)
	_check(m.save_profile() == true, "atomic: second save returns true")
	_check(not FileAccess.file_exists(p + ".tmp"), "atomic: no leftover .tmp after second save")
	_check(FileAccess.file_exists(p + ".bak"), "atomic: second save rotates previous primary to .bak")
	_check(_read_text(p + ".bak") == first_text, "atomic: .bak holds previous profile content")
	var cur: Dictionary = JSON.parse_string(_read_text(p))
	_check(int(cur["inventory"]["chests"]) == 3, "atomic: primary holds new chests 3")
	_check(GameMeta.new(p + ".bak").chests() == 1, "atomic: .bak parses as previous profile")
	m.add_chests(1)
	_check(m.save_profile() == true, "atomic: third save returns true")
	var bak2: Dictionary = JSON.parse_string(_read_text(p + ".bak"))
	_check(int(bak2["inventory"]["chests"]) == 3, "atomic: third save rotates .bak to chests 3")
	_check(GameMeta.new(p).chests() == 4, "atomic: reload primary chests 4")
	# 主檔壞咗／唔係 dict／唔見 → 用 .bak
	_write_text(p, "{ broken")
	var rec := GameMeta.new(p)
	_check(rec.chests() == 3, "atomic: corrupt primary falls back to .bak (got %d)" % rec.chests())
	_write_text(p, "[1, 2]")
	_check(GameMeta.new(p).chests() == 3, "atomic: non-dict primary falls back to .bak")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	_check(GameMeta.new(p).chests() == 3, "atomic: missing primary loads .bak")
	# 主檔同 .bak 都壞 → 預設值
	_write_text(p, "not json")
	_write_text(p + ".bak", "also not json")
	var rec3 := GameMeta.new(p)
	_check(rec3.chests() == 0 and rec3.get_stars("arrow") == 1, "atomic: corrupt primary + backup -> defaults")
	# 主檔正常但 .bak 壞：只用主檔，唔受影響
	_write_text(p, first_text)
	_write_text(p + ".bak", "bad backup")
	_check(GameMeta.new(p).chests() == 1, "atomic: valid primary ignores corrupt .bak")


func _test_atomic_save_failures() -> void:
	# 1) .tmp 開唔到（俾個目錄佔住）→ 失敗、主檔不變、冇新 .bak
	var p: String = _temp_path("atomic_fail")
	var m := GameMeta.new(p)
	m.add_chests(2)
	_check(m.save_profile() == true, "atomic fail: baseline save")
	var original: String = _read_text(p)
	var tmp_dir: String = p + ".tmp"
	var tmp_abs: String = ProjectSettings.globalize_path(tmp_dir)
	DirAccess.make_dir_recursive_absolute(tmp_abs)
	_write_text(tmp_dir + "/blocker", "x")
	m.add_chests(5)
	_check(m.save_profile() == false, "atomic fail: returns false when .tmp can't be opened")
	_check(_read_text(p) == original, "atomic fail: primary unchanged after temp open failure")
	_check(not FileAccess.file_exists(p + ".bak"), "atomic fail: no backup created on temp failure")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_dir + "/blocker"))
	DirAccess.remove_absolute(tmp_abs)
	# 2) rename 去主檔失敗（主檔路徑係一個非空目錄）→ 清走 .tmp、回 false、目錄不變
	var pd: String = _temp_path("atomic_dir_primary")
	var pd_abs: String = ProjectSettings.globalize_path(pd)
	DirAccess.make_dir_recursive_absolute(pd_abs)
	_write_text(pd + "/child", "keep")
	var md := GameMeta.new(pd)
	md.add_chests(1)
	_check(md.save_profile() == false, "atomic fail: returns false when primary target is a directory")
	_check(not FileAccess.file_exists(pd + ".tmp"), "atomic fail: .tmp removed after rename failure")
	_check(FileAccess.file_exists(pd + "/child"), "atomic fail: directory at primary path untouched")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(pd + "/child"))
	DirAccess.remove_absolute(pd_abs)
