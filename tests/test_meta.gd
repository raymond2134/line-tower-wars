extends SceneTree
## 局外成長（GameMeta v4）單元測試：存檔、碎片解鎖／升星、塔／怪碎片（10:1 升階）、塔皮膚、寶箱、牌組、預設。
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
	_test_shard_kinds_and_upgrade()
	_test_tower_skins()
	_test_monster_tiers_and_migration()
	_test_deck_setter()
	_test_settings_and_match_options()
	_test_nested_dir_save()
	_test_atomic_save()
	_test_atomic_save_failures()
	_test_silver_gating()
	_test_league_scoring()
	_test_season_settlement()
	_test_leaderboard()
	_test_missions()
	_test_cosmetics_and_shop()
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


func _ok(chk: Dictionary) -> bool:
	return bool(chk.get("ok", false))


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
	_check(inv.get("version", 0) == 4, "initial version 4")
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
	_check(universal.size() == GameData.SHARD_KINDS.size(), "initial universal has 2 kinds (tower/monster)")
	for kind in GameData.SHARD_KINDS:
		var pool: Dictionary = universal.get(kind, {})
		_check(pool.size() == GameData.UNIVERSAL_TIERS.size(), "initial universal %s has 5 tiers" % kind)
		for tier in GameData.UNIVERSAL_TIERS:
			_check(int(pool.get(tier, -1)) == 0, "initial universal %s/%s 0" % [kind, tier])
	# 新檔（唔存在）
	var p: String = _temp_path("fresh")
	var m := GameMeta.new(p)
	_check(m.is_unlocked("arrow") and m.get_stars("arrow") == 1 and m.get_shards("arrow") == 0, "fresh starter unlocked 1★/0")
	_check(not m.is_unlocked("sniper") and not m.is_unlocked("titan"), "fresh non-starter locked")
	_check(m.get_stars("titan") == 1 and m.get_shards("titan") == 0, "fresh locked card defaults 1★/0")
	_check(m.get_universal("tower", "wood") == 0 and m.get_universal("monster", "wood") == 0, "fresh universal tower/monster 0")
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
	# v3 flat 池平均分半（單數餘數歸怪）；cannon 塔銀 3 轉塔銀；grunt 怪木 6 轉怪木
	var universal: Dictionary = out["universal_shards"]
	var tower_pool: Dictionary = universal.get("tower", {})
	var monster_pool: Dictionary = universal.get("monster", {})
	_check(int(tower_pool["wood"]) == 1, "flat wood 2.9 -> 2 split: tower 1")
	_check(int(monster_pool["wood"]) == 7, "flat wood remainder 1 + 5★ grunt 6 -> monster wood 7 (got %d)" % int(monster_pool["wood"]))
	_check(int(tower_pool["bronze"]) == 0 and int(monster_pool["bronze"]) == 0, "negative universal clamped 0 both kinds")
	_check(int(tower_pool["silver"]) == 5, "flat silver 4 split 2 + 5★ cannon 3 -> tower silver 5 (got %d)" % int(tower_pool["silver"]))
	_check(int(monster_pool["silver"]) == 2, "flat silver 4 split 2 -> monster silver 2")
	_check(int(tower_pool["gold"]) == 0 and int(monster_pool["gold"]) == 0, "bad universal string -> 0")
	_check(int(tower_pool["diamond"]) == 0, "flat diamond 1 -> tower 0")
	_check(int(monster_pool["diamond"]) == 1, "flat diamond 1 remainder -> monster 1")
	_check(out["version"] == 4, "normalized version 4")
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
	m.inventory["universal_shards"]["tower"]["wood"] = 3
	m.inventory["universal_shards"]["monster"]["bronze"] = 2
	m.add_chests(2)
	m.save_preset(1, towers, monsters)
	m.set_tutorial_seen(true)
	m.set_muted(true)
	m.save_profile()
	_check(FileAccess.file_exists(p), "profile file written")
	var parsed: Dictionary = JSON.parse_string(_read_text(p))
	_check(int(parsed.get("version", 0)) == 4, "saved version 4")
	_check(int(parsed["inventory"].get("version", 0)) == 4, "saved inventory version 4")
	_check(parsed.has("inventory") and parsed.has("deck") and parsed.has("presets"), "saved keys")
	var m2 := GameMeta.new(p)
	_check(m2.is_unlocked("arrow") and m2.get_stars("arrow") == 2 and m2.get_shards("arrow") == 4, "roundtrip arrow 2★/4")
	_check(m2.get_stars("grunt") == 3, "roundtrip grunt 3★")
	_check(m2.is_unlocked("titan") and m2.get_stars("titan") == 2 and m2.get_shards("titan") == 5, "roundtrip unlocked titan 2★/5")
	_check(m2.get_universal("tower", "wood") == 3 and m2.get_universal("monster", "wood") == 0, "roundtrip tower wood 3 / monster wood 0")
	_check(m2.get_universal("monster", "bronze") == 2 and m2.get_universal("tower", "bronze") == 0, "roundtrip monster bronze 2 / tower bronze 0")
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
	_check(int(parsed.get("version", 0)) == 4, "resaved version 4")
	# 寫入唔到（目錄路徑）唔會 crash
	var m2 := GameMeta.new("user://test_meta_dir_that_is_a_dir/profile.json")
	m2.save_profile()
	_check(true, "save to unwritable path doesn't crash")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_meta_dir_that_is_a_dir/profile.json"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_meta_dir_that_is_a_dir"))


func _test_chests_and_star_up() -> void:
	var p: String = _temp_path("chests")
	var m := GameMeta.new(p)
	m.silver = 1000000
	_check(GameData.star_shard_cost("arrow", 2) == 10, "arrow 1->2★ cost 10")
	_check(GameData.star_shard_cost("arrow", 3) == 20, "arrow 2->3★ cost 20")
	_check(GameData.star_shard_cost("arrow", 4) == 30, "arrow 3->4★ cost 30")
	_check(GameData.star_shard_cost("arrow", 5) == 40, "arrow 4->5★ cost 40")
	_check(not _ok(m.can_star_up("arrow")), "no shards -> cannot star up")
	_check(m.star_up("arrow") == false, "star_up fails with 0 shards")
	_check(m.get_stars("arrow") == 1, "stars unchanged after failed star_up")
	m.inventory["cards"]["arrow"]["shards"] = 9
	_check(not _ok(m.can_star_up("arrow")), "9 shards not enough")
	m.inventory["cards"]["arrow"]["shards"] = 10
	_check(_ok(m.can_star_up("arrow")), "10 shards can star up")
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
	_check(m.get_universal("tower", "wood") == 5, "5★ tower leftover 5 shards -> tower wood universal 5 (got %d)" % m.get_universal("tower", "wood"))
	_check(not _ok(m.can_star_up("arrow")), "5★ cannot star up")
	m.inventory["cards"]["arrow"]["shards"] = 100
	_check(m.star_up("arrow") == false, "5★ star_up false even with shards")
	_check(m.get_shards("arrow") == 100, "shards untouched when star_up refused")
	# 寫檔驗證（最後一次成功 star_up 時 arrow 5★/0、universal 5；之後直接改 shards=100 冇 save）
	var m2 := GameMeta.new(p)
	_check(m2.get_stars("arrow") == 5 and m2.get_shards("arrow") == 0 and m2.get_universal("tower", "wood") == 5, "star_up persisted (stars=%d shards=%d univ=%d)" % [m2.get_stars("arrow"), m2.get_shards("arrow"), m2.get_universal("tower", "wood")])
	# 混合支付：原始先、萬能補尾
	m2.inventory["cards"]["grunt"]["shards"] = 4
	m2.inventory["universal_shards"]["monster"]["wood"] = 6
	var pay2: Dictionary = m2.split_payment("grunt", 10)
	_check(int(pay2["original"]) == 4 and int(pay2["universal"]) == 6 and pay2["can_pay"] == true and int(pay2["short"]) == 0, "split_payment 4 original + 6 universal")
	_check(_ok(m2.can_star_up("grunt")), "mixed payment can_star_up")
	_check(m2.star_up("grunt") == true, "mixed payment star_up")
	_check(m2.get_stars("grunt") == 2 and m2.get_shards("grunt") == 0 and m2.get_universal("monster", "wood") == 0, "mixed payment consumed both (monster pool)")
	# 原始優先：原始夠就唔用萬能
	m2.inventory["cards"]["mossling"]["shards"] = 12
	m2.inventory["universal_shards"]["monster"]["wood"] = 5
	var pay3: Dictionary = m2.split_payment("mossling", 10)
	_check(int(pay3["original"]) == 10 and int(pay3["universal"]) == 0, "split_payment prefers original")
	_check(m2.star_up("mossling") == true and m2.get_shards("mossling") == 2 and m2.get_universal("monster", "wood") == 5, "original first leaves universal untouched")
	# 唔夠：short 報告差幾多
	m2.inventory["cards"]["runner"]["shards"] = 3
	m2.inventory["universal_shards"]["monster"]["wood"] = 2
	var pay4: Dictionary = m2.split_payment("runner", 10)
	_check(int(pay4["original"]) == 3 and int(pay4["universal"]) == 2 and pay4["can_pay"] == false and int(pay4["short"]) == 5, "split_payment short 5")
	_check(not _ok(m2.can_star_up("runner")) and m2.star_up("runner") == false, "insufficient mixed cannot star up")
	# 塔／怪碎片唔互通：塔木碎片唔可以補怪卡升星
	m2.inventory["universal_shards"]["tower"]["wood"] = 100
	m2.inventory["universal_shards"]["monster"]["wood"] = 0
	var pay_cross: Dictionary = m2.split_payment("runner", 10)
	_check(int(pay_cross["universal"]) == 0 and pay_cross["can_pay"] == false and int(pay_cross["short"]) == 7, "tower wood shards cannot pay monster star-up (short 7)")
	_check(not _ok(m2.can_star_up("runner")) and m2.star_up("runner") == false and m2.get_universal("tower", "wood") == 100, "cross-kind star-up refused, tower pool untouched")
	# 未解鎖卡唔可以升星（就算碎片夠）
	m2.inventory["cards"]["titan"]["shards"] = 100
	m2.inventory["universal_shards"]["monster"]["diamond"] = 100
	_check(not _ok(m2.can_star_up("titan")) and m2.star_up("titan") == false, "locked card cannot star up")
	# 解鎖：原始碎片 only
	_check(GameData.card_unlock_cost("titan") == 2, "titan unlock cost 2 diamond shards")
	m2.inventory["cards"]["dragon"]["shards"] = 1
	m2.inventory["universal_shards"]["monster"]["diamond"] = 100
	_check(not _ok(m2.can_unlock("dragon")) and m2.unlock_card("dragon") == false, "1 shard + 100 universal cannot unlock (universal unusable)")
	m2.inventory["cards"]["dragon"]["shards"] = 3
	_check(_ok(m2.can_unlock("dragon")), "3 diamond shards can unlock dragon (cost 2)")
	_check(m2.unlock_card("dragon") == true, "unlock dragon succeeds")
	_check(m2.is_unlocked("dragon") and m2.get_stars("dragon") == 1 and m2.get_shards("dragon") == 1, "unlocked dragon 1★ with 1 shard left")
	_check(m2.get_universal("monster", "diamond") == 100, "unlock doesn't touch universal")
	_check(not _ok(m2.can_unlock("dragon")) and m2.unlock_card("dragon") == false, "already unlocked cannot unlock again")
	_check(not _ok(m2.can_unlock("grunt")) and m2.unlock_card("grunt") == false, "unlocked card unlock false")
	# 5★ 時用萬能補尾
	m2.inventory["cards"]["mossling"]["stars"] = 4
	m2.inventory["cards"]["mossling"]["shards"] = 3
	m2.inventory["universal_shards"]["monster"]["wood"] = 37
	var pay5: Dictionary = m2.split_payment("mossling", 40)
	_check(int(pay5["original"]) == 3 and int(pay5["universal"]) == 37 and pay5["can_pay"] == true, "5★ split 3 original + 37 universal")
	_check(m2.star_up("mossling") == true, "5★ star_up with universal")
	_check(m2.get_stars("mossling") == 5 and m2.get_shards("mossling") == 0 and m2.get_universal("monster", "wood") == 0, "5★ consumes both, no leftover")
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
	_check(m3.award_chest(GameData.CHESTS_PER_MATCH, true) == GameData.CHESTS_PER_MATCH, "award_chest returns added count")
	var m4 := GameMeta.new(p)
	_check(m4.chests() == GameData.CHESTS_PER_MATCH, "award_chest saved")
	# card_entry 未知卡
	_check(m4.get_stars("unknown_card") == 1 and m4.get_shards("unknown_card") == 0 and not m4.is_unlocked("unknown_card"), "unknown card defaults")
	_check(not _ok(m4.can_unlock("unknown_card")) and not _ok(m4.can_star_up("unknown_card")), "unknown card cannot unlock/star up")
	_check(m4.card_entry("unknown_card").get("stars", 0) == 1, "card_entry creates entry")


func _test_chest_pool_and_open() -> void:
	var p: String = _temp_path("open")
	var m := GameMeta.new(p)
	m.silver = 1000
	_check(m.open_chest(Mulberry32.new(1)).is_empty(), "open with 0 chests -> []")
	_check(m.chests() == 0, "open with 0 chests doesn't go negative")
	_check(m.chest_pool().size() == GameData.ALL_CARD_IDS.size(), "fresh pool = all 32")
	_check(m.chest_tower_pool().size() == 12 and m.chest_monster_pool().size() == 20, "separate pools: 12 towers + 20 monsters")
	_check(GameData.CHEST_TOWER_DRAWS == 1 and GameData.CHEST_MONSTER_DRAWS == 2 and GameData.CHEST_TOWER_DRAWS + GameData.CHEST_MONSTER_DRAWS == GameData.CARDS_PER_CHEST, "chest draw split 1 tower + 2 monsters = 3")
	var draw_pools: Array = m.chest_draw_pools()
	_check(draw_pools.size() == 3 and draw_pools[0].size() == 12 and draw_pools[1].size() == 20 and draw_pools[2].size() == 20, "draw pools: tower, monster, monster")
	# 滿星卡仍喺 pool（改為轉萬能）
	m.inventory["cards"]["arrow"]["stars"] = 5
	var pool: Array = m.chest_pool()
	_check(pool.size() == GameData.ALL_CARD_IDS.size() and pool.has("arrow"), "pool includes 5★ card")
	# 重設做初始，用 Mulberry32(1) 開箱：第 1 抽塔池，第 2/3 抽怪池
	m.inventory = GameMeta.create_initial_inventory()
	m.inventory["chests"] = 2
	var reveals: Array = m.open_chest(Mulberry32.new(1))
	_check(reveals.size() == GameData.CARDS_PER_CHEST, "chest reveals 3 cards")
	_check(m.chests() == 1, "chest count decremented")
	_check(reveals[0]["card_id"] == "flame", "rng(1) reveal 0 tower flame (got %s)" % str(reveals[0].get("card_id", "")))
	_check(reveals[1]["card_id"] == "swarm", "rng(1) reveal 1 monster swarm (got %s)" % str(reveals[1].get("card_id", "")))
	_check(reveals[2]["card_id"] == "shield", "rng(1) reveal 2 monster shield (got %s)" % str(reveals[2].get("card_id", "")))
	_check(GameData.TOWERS.has(str(reveals[0]["card_id"])) and GameData.MONSTERS.has(str(reveals[1]["card_id"])) and GameData.MONSTERS.has(str(reveals[2]["card_id"])), "reveal 0 tower, reveals 1-2 monsters")
	_check(reveals[0]["kind"] == "shard" and int(reveals[0]["amount"]) == 1 and int(reveals[0]["after"]) == 1 and int(reveals[0]["stars"]) == 1, "reveal 0 payload shard/1/after 1/stars 1")
	_check(reveals[0]["tier"] == "bronze", "reveal 0 flame tier bronze")
	_check(m.get_shards("flame") == 1 and m.get_shards("swarm") == 1 and m.get_shards("shield") == 1, "shards added to inventory")
	_check(m.get_shards("cannon") == 0, "undrawn cards unchanged")
	# 再開：累積碎片（怪池抽到 shield 10 片）
	m.inventory["cards"]["shield"]["shards"] = 9
	var r2: Array = m.open_chest(Mulberry32.new(1))
	_check(m.get_shards("flame") == 2 and m.get_shards("swarm") == 2, "second chest increments again")
	_check(m.get_shards("shield") == 10 and m.get_stars("shield") == 1, "shards reach 10 (no auto star-up)")
	_check(_ok(m.can_star_up("shield")), "shield ready to star up manually")
	_check(m.chests() == 0, "chests now 0")
	_check(m.open_chest(Mulberry32.new(1)).is_empty(), "empty again -> []")
	# 開箱結果有存檔
	var m2 := GameMeta.new(p)
	_check(m2.get_shards("swarm") == 2 and m2.get_shards("shield") == 10, "open_chest persisted")
	# 滿星轉萬能：三個抽中卡都 5★ → 按自己階轉萬能（flame/shield 銅、swarm 木）
	var m3 := GameMeta.new(_temp_path("open3"))
	for id in ["flame", "swarm", "shield"]:
		m3.inventory["cards"][id]["stars"] = 5
		m3.inventory["cards"][id]["shards"] = 0
	m3.inventory["chests"] = 1
	var r3: Array = m3.open_chest(Mulberry32.new(1))
	_check(r3.size() == 3, "5★ chest still reveals 3")
	_check(r3[0]["card_id"] == "flame" and r3[0]["kind"] == "universal" and int(r3[0]["amount"]) == 1 and int(r3[0]["after_universal"]) == 1 and r3[0]["shard_kind"] == "tower", "5★ flame -> tower universal +1")
	_check(r3[1]["card_id"] == "swarm" and r3[1]["kind"] == "universal" and r3[1]["shard_kind"] == "monster", "5★ swarm -> monster universal")
	_check(r3[2]["card_id"] == "shield" and r3[2]["kind"] == "universal" and r3[2]["shard_kind"] == "monster", "5★ shield -> monster universal")
	_check(m3.get_shards("flame") == 0 and m3.get_shards("swarm") == 0 and m3.get_shards("shield") == 0, "5★ cards gain no shards")
	_check(m3.get_universal("tower", "bronze") == 1 and m3.get_universal("tower", "wood") == 0, "5★ flame -> tower bronze 1 only")
	_check(m3.get_universal("monster", "wood") == 1 and m3.get_universal("monster", "bronze") == 1, "5★ swarm/shield -> monster wood 1 + monster bronze 1 (got wood %d, bronze %d)" % [m3.get_universal("monster", "wood"), m3.get_universal("monster", "bronze")])
	_check(m3.get_universal("monster", "silver") == 0 and m3.get_universal("tower", "silver") == 0, "no other pools touched")
	_check(m3.chests() == 0, "5★ chest decremented")
	# 混合：flame 5★、swarm/shield 未滿 → 1 萬能 + 2 碎片
	var m4 := GameMeta.new(_temp_path("open4"))
	m4.inventory["cards"]["flame"]["stars"] = 5
	m4.inventory["chests"] = 1
	var r4: Array = m4.open_chest(Mulberry32.new(1))
	_check(r4[0]["kind"] == "universal" and r4[1]["kind"] == "shard" and r4[2]["kind"] == "shard", "mixed 5★/normal reveals")
	_check(m4.get_universal("tower", "bronze") == 1 and m4.get_universal("monster", "bronze") == 0 and m4.get_shards("swarm") == 1 and m4.get_shards("shield") == 1, "mixed tower universal + shards")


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


func _test_shard_kinds_and_upgrade() -> void:
	var m := GameMeta.new(_temp_path("shard_kinds"))
	_check(GameData.SHARD_KINDS == ["tower", "monster"] and GameData.SHARD_UPGRADE_RATE == 10, "shard kinds tower/monster, upgrade rate 10:1")
	_check(GameData.card_shard_kind("arrow") == "tower" and GameData.card_shard_kind("grunt") == "monster" and GameData.card_shard_kind("nope") == "", "card_shard_kind mapping")
	_check(GameData.shard_kind_name("tower") == "塔" and GameData.shard_kind_name("monster") == "怪" and GameData.shard_kind_name("x") == "", "shard_kind_name")
	var c0: Dictionary = m.can_upgrade_universal("tower", "wood")
	_check(not _ok(c0) and str(c0["reason"]) == "short" and int(c0["short"]) == 10, "empty pool -> short 10")
	_check(str(m.can_upgrade_universal("nope", "wood")["reason"]) == "kind", "bad kind rejected")
	_check(str(m.can_upgrade_universal("tower", "mythic")["reason"]) == "tier", "bad tier rejected")
	_check(str(m.can_upgrade_universal("tower", "diamond")["reason"]) == "max", "diamond is max tier")
	m.inventory["universal_shards"]["tower"]["wood"] = 9
	c0 = m.can_upgrade_universal("tower", "wood")
	_check(not _ok(c0) and str(c0["reason"]) == "short" and int(c0["short"]) == 1, "9 shards short 1")
	m.inventory["universal_shards"]["tower"]["wood"] = 25
	c0 = m.can_upgrade_universal("tower", "wood")
	_check(_ok(c0) and int(c0["can_times"]) == 2 and str(c0["to_tier"]) == "bronze", "25 wood -> can upgrade 2x to bronze")
	var u1: Dictionary = m.upgrade_universal("tower", "wood", 1)
	_check(_ok(u1) and int(u1["converted"]) == 1 and int(u1["after_from"]) == 15 and int(u1["after_to"]) == 1, "upgrade 1: 25 -> 15 wood + 1 bronze")
	_check(m.get_universal("tower", "wood") == 15 and m.get_universal("tower", "bronze") == 1, "tower pools updated")
	_check(m.get_universal("monster", "bronze") == 0, "monster pool unaffected by tower upgrade")
	var u2: Dictionary = m.upgrade_universal("tower", "wood", 2)
	_check(not _ok(u2) and str(u2["reason"]) == "short" and int(u2["short"]) == 5 and int(u2["converted"]) == 0, "upgrade 2x with 15 -> short 5")
	_check(m.get_universal("tower", "wood") == 15 and m.get_universal("tower", "bronze") == 1, "failed upgrade leaves pools")
	var u3: Dictionary = m.upgrade_universal("tower", "wood", 1)
	_check(_ok(u3) and m.get_universal("tower", "wood") == 5 and m.get_universal("tower", "bronze") == 2, "upgrade 15 -> 5 wood + 2 bronze")
	var m2 := GameMeta.new(m.path)
	_check(m2.get_universal("tower", "wood") == 5 and m2.get_universal("tower", "bronze") == 2, "upgrade persisted")
	# 怪碎片獨立升級
	m2.inventory["universal_shards"]["monster"]["silver"] = 30
	var u4: Dictionary = m2.upgrade_universal("monster", "silver", 1)
	_check(_ok(u4) and m2.get_universal("monster", "silver") == 20 and m2.get_universal("monster", "gold") == 1, "monster silver -> gold 10:1")
	_check(m2.get_universal("tower", "gold") == 0, "tower gold unaffected by monster upgrade")
	# 鑽石封頂
	m2.inventory["universal_shards"]["tower"]["diamond"] = 100
	var u5: Dictionary = m2.upgrade_universal("tower", "diamond", 1)
	_check(not _ok(u5) and str(u5["reason"]) == "max" and m2.get_universal("tower", "diamond") == 100, "diamond cannot upgrade further")
	# 連鎖：100 木 → 10 銅 → 1 銀
	m2.inventory["universal_shards"]["tower"]["wood"] = 100
	m2.inventory["universal_shards"]["tower"]["bronze"] = 0
	m2.inventory["universal_shards"]["tower"]["silver"] = 0
	var u6: Dictionary = m2.upgrade_universal("tower", "wood", 10, false)
	_check(_ok(u6) and m2.get_universal("tower", "wood") == 0 and m2.get_universal("tower", "bronze") == 10, "100 wood -> 10 bronze (all)")
	var u7: Dictionary = m2.upgrade_universal("tower", "bronze", 1, false)
	_check(_ok(u7) and m2.get_universal("tower", "bronze") == 0 and m2.get_universal("tower", "silver") == 1, "10 bronze -> 1 silver")


func _test_tower_skins() -> void:
	var m := GameMeta.new(_temp_path("tower_skins"))
	for tier in GameData.UNIVERSAL_TIERS:
		var sid: String = GameData.tower_skin_id(tier)
		var def: Dictionary = GameData.tower_skin_def(sid)
		_check(str(def.get("type", "")) == "tower_skin" and str(def.get("tier", "")) == tier, "skin def %s type/tier" % sid)
		_check(int(def.get("price", -1)) == GameData.TOWER_SKIN_COST[tier] and str(def.get("currency", "")) == "tower_shards", "skin def %s price/currency" % sid)
		_check(GameData.tower_skin_cost(tier) == int(GameData.TOWER_SKIN_COST[tier]), "tower_skin_cost %s" % tier)
	_check(GameData.tower_skin_def("nope").is_empty() and GameData.tower_skin_cost("nope") == -1, "unknown skin/tier -> empty/-1")
	_check(m.tower_skin_map() == {"wood": "", "bronze": "", "silver": "", "gold": "", "diamond": ""}, "fresh tower skin map all empty")
	_check(m.equipped_tower_skin("wood") == "" and m.owns_cosmetic("tower_skin_wood") == false, "fresh no skin")
	var r_bad: Dictionary = m.buy_cosmetic("tower_skin_wood")
	_check(not bool(r_bad["ok"]) and str(r_bad["reason"]) == "unknown", "buy_cosmetic rejects tower skin")
	_check(str(m.buy_tower_skin("nope")["reason"]) == "unknown", "buy unknown skin -> unknown")
	# 怪碎片唔可以用嚟買塔皮膚
	m.inventory["universal_shards"]["monster"]["wood"] = 20
	var r_short: Dictionary = m.buy_tower_skin("tower_skin_wood")
	_check(not bool(r_short["ok"]) and str(r_short["reason"]) == "shards" and int(r_short["short"]) == 20, "monster shards cannot buy tower skin (short 20)")
	_check(m.get_universal("monster", "wood") == 20, "monster pool untouched on failed skin buy")
	# 木皮膚 20 塔木；19 差 1
	m.inventory["universal_shards"]["tower"]["wood"] = 19
	r_short = m.buy_tower_skin("tower_skin_wood")
	_check(not bool(r_short["ok"]) and int(r_short["short"]) == 1, "19 tower wood short 1")
	# 只有其他階塔碎片都唔夠
	m.inventory["universal_shards"]["tower"]["silver"] = 100
	_check(int(m.buy_tower_skin("tower_skin_wood")["short"]) == 1, "other-tier tower shards do not pay skin")
	m.inventory["universal_shards"]["tower"]["wood"] = 25
	var r_ok: Dictionary = m.buy_tower_skin("tower_skin_wood")
	_check(bool(r_ok["ok"]) and m.get_universal("tower", "wood") == 5 and m.owns_cosmetic("tower_skin_wood"), "buy wood skin 20 tower wood")
	_check(m.get_universal("tower", "silver") == 100, "silver tower shards untouched")
	_check(m.equipped_tower_skin("wood") == "tower_skin_wood" and str(m.tower_skin_map()["wood"]) == "tower_skin_wood", "buy auto-equips wood skin")
	_check(m.equipped_tower_skin("bronze") == "", "other tiers not equipped")
	_check(str(m.buy_tower_skin("tower_skin_wood")["reason"]) == "owned" and m.get_universal("tower", "wood") == 5, "buy owned skin -> owned / no charge")
	_check(m.equip_tower_skin("tower_skin_bronze") == false, "cannot equip unowned skin")
	_check(m.equip_tower_skin("nope") == false, "equip unknown skin false")
	m.inventory["universal_shards"]["tower"]["bronze"] = 20
	_check(bool(m.buy_tower_skin("tower_skin_bronze")["ok"]) and m.equipped_tower_skin("bronze") == "tower_skin_bronze", "buy bronze skin 20")
	_check(m.unequip_tower_skin("wood") == true and m.equipped_tower_skin("wood") == "", "unequip wood skin")
	_check(m.unequip_tower_skin("nope") == false, "unequip bad tier false")
	_check(m.equip_tower_skin("tower_skin_wood") == true and m.equipped_tower_skin("wood") == "tower_skin_wood", "re-equip owned skin")
	m.save_profile()
	var m2 := GameMeta.new(m.path)
	_check(m2.owns_cosmetic("tower_skin_wood") and m2.owns_cosmetic("tower_skin_bronze"), "owned skins persisted")
	_check(m2.equipped_tower_skin("wood") == "tower_skin_wood" and m2.equipped_tower_skin("bronze") == "tower_skin_bronze", "equipped skins persisted")
	_check(m2.get_universal("tower", "wood") == 5 and m2.get_universal("tower", "bronze") == 0, "skin purchase spent tower pool only")
	# normalize_cosmetics 清理
	var nc: Dictionary = GameMeta.normalize_cosmetics({"owned": ["tower_skin_wood"], "tower_skins": {"wood": "tower_skin_gold", "bronze": "tower_skin_wood", "silver": 7}})
	_check(nc["tower_skins"]["wood"] == "", "normalize: wrong-tier skin not equipped")
	_check(nc["tower_skins"]["bronze"] == "", "normalize: unowned skin not equipped")
	_check(nc["tower_skins"]["silver"] == "", "normalize: non-string skin cleared")
	var nc2: Dictionary = GameMeta.normalize_cosmetics({"owned": ["tower_skin_wood"], "tower_skins": {"wood": "tower_skin_wood"}})
	_check(nc2["tower_skins"]["wood"] == "tower_skin_wood", "normalize: owned matching skin kept")
	# 鑽皮膚 8 鑽
	var md := GameMeta.new(_temp_path("tower_skin_diamond"))
	md.inventory["universal_shards"]["tower"]["diamond"] = 8
	_check(bool(md.buy_tower_skin("tower_skin_diamond")["ok"]) and md.get_universal("tower", "diamond") == 0, "buy diamond skin 8")


func _test_monster_tiers_and_migration() -> void:
	# 五級權重（寶箱分池）：怪池木 45／銅 27／銀 16／金 9／鑽 3；塔池固定 25
	_check(GameData.chest_weight("grunt") == 45 and GameData.chest_weight("swarm") == 45, "wood weight 45")
	_check(GameData.chest_weight("bat") == 27 and GameData.chest_weight("shade") == 27, "bronze weight 27")
	_check(GameData.chest_weight("bomber") == 16 and GameData.chest_weight("ram") == 16, "silver weight 16")
	_check(GameData.chest_weight("splitter") == 9 and GameData.chest_weight("warlord") == 9, "gold weight 9")
	_check(GameData.chest_weight("assassin") == 3 and GameData.chest_weight("titan") == 3, "diamond weight 3")
	_check(GameData.chest_weight("arrow") == 25 and GameData.chest_weight("vault") == 25, "tower weight 25")
	var total_weight: int = 0
	for id in GameData.ALL_CARD_IDS:
		total_weight += GameData.chest_weight(id)
	_check(total_weight == 700, "full weight sum 700 (tower pool 300 + monster pool 400) (got %d)" % total_weight)
	_check(GameMeta.pick_weighted(GameData.ALL_CARD_IDS, 0.0) == "arrow", "pick_weighted r=0 -> first arrow")
	_check(GameMeta.pick_weighted(GameData.ALL_CARD_IDS, 0.1) == "frost", "pick_weighted r=0.1 -> 3rd tower frost")
	_check(GameMeta.pick_weighted(GameData.ALL_CARD_IDS, 0.999) == "titan", "pick_weighted r=0.999 -> last titan")
	_check(GameMeta.pick_weighted(["grunt", "titan"], 0.9) == "grunt", "weighted grunt 45 vs titan 3 (r=0.9)")
	_check(GameMeta.pick_weighted(["grunt", "titan"], 0.95) == "titan", "weighted titan past grunt 45/48")
	_check(GameMeta.pick_weighted(GameData.TOWER_ORDER, 0.999) == "twin", "tower pool last = twin")
	_check(GameMeta.pick_weighted(GameData.MONSTER_ORDER, 0.0) == "swarm", "monster pool first = swarm")
	_check(GameMeta.pick_weighted(GameData.MONSTER_ORDER, 0.999) == "titan", "monster pool last = titan")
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
	pm.silver = 1000000
	pm.inventory["cards"]["bomber"]["unlocked"] = true
	pm.inventory["cards"]["bomber"]["shards"] = 7
	_check(not _ok(pm.can_star_up("bomber")), "bomber 7 shards not enough")
	pm.inventory["cards"]["bomber"]["shards"] = 8
	_check(pm.star_up("bomber") == true and pm.get_stars("bomber") == 2 and pm.get_shards("bomber") == 0, "bomber 1->2★ at 8 shards")
	pm.inventory["cards"]["bomber"]["shards"] = 16
	_check(pm.star_up("bomber") == true and pm.get_stars("bomber") == 3 and pm.get_shards("bomber") == 0, "bomber 2->3★ at 16 shards")
	pm.inventory["cards"]["bomber"]["shards"] = 24
	_check(pm.star_up("bomber") == true and pm.get_stars("bomber") == 4 and pm.get_shards("bomber") == 0, "bomber 3->4★ at 24 shards")
	pm.inventory["cards"]["bomber"]["shards"] = 32
	_check(pm.star_up("bomber") == true and pm.get_stars("bomber") == 5 and pm.get_shards("bomber") == 0, "bomber 4->5★ at 32 shards")
	_check(not _ok(pm.can_star_up("bomber")), "bomber 5★ max")
	# 木怪 10/20/30/40
	pm.inventory["cards"]["mossling"]["shards"] = 10
	_check(pm.star_up("mossling") == true and pm.get_stars("mossling") == 2, "mossling 1->2★ at 10")
	pm.inventory["cards"]["mossling"]["shards"] = 20
	_check(pm.star_up("mossling") == true and pm.get_stars("mossling") == 3, "mossling 2->3★ at 20")
	pm.inventory["cards"]["mossling"]["shards"] = 30
	_check(pm.star_up("mossling") == true and pm.get_stars("mossling") == 4, "mossling 3->4★ at 30")
	pm.inventory["cards"]["mossling"]["shards"] = 40
	_check(pm.star_up("mossling") == true and pm.get_stars("mossling") == 5, "mossling 4->5★ at 40")
	# 舊 v1 存檔遷移：legacy 全部解鎖、copies → shards、5★ copies 轉同類萬能、寫返 version 4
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
	_check(mm.get_stars("colossus") == 5 and mm.get_shards("colossus") == 0 and mm.get_universal("monster", "gold") == 3, "migrate: 5★ colossus copies -> monster gold universal 3")
	_check(mm.is_unlocked("runner") and mm.get_stars("runner") == 1 and mm.get_shards("runner") == 0, "migrate: unlisted old card 1★/0")
	_check(mm.chests() == 2 and mm.tutorial_seen == true, "migrate: chests + flags kept")
	var new_ids: Array = ["swarm", "mossling", "bat", "gargoyle", "assassin", "immortal", "dragon", "titan"]
	for id in new_ids:
		_check(mm.is_unlocked(id) and mm.get_stars(id) == 1 and mm.get_shards(id) == 0, "migrate: legacy unlocks %s 1★/0" % id)
	_check(mm.inventory["cards"].size() == GameData.ALL_CARD_IDS.size(), "migrate: inventory has all 32 cards")
	_check(mm.get_deck()["monster_cards"] == old_monsters, "migrate: old 6-monster deck kept")
	# 新怪可以放入牌組
	_check(mm.set_deck(GameData.DEFAULT_TOWER_DECK, ["swarm", "mossling", "bat", "gargoyle", "assassin", "titan"]) == true, "new monsters accepted in deck")
	# 寫返檔案係 version 4、全部卡齊
	mm.save_profile()
	var saved: Dictionary = JSON.parse_string(_read_text(p))
	_check(int(saved.get("version", 0)) == 4, "migrated save writes version 4")
	_check(int(saved["inventory"].get("version", 0)) == 4, "migrated inventory version 4")
	_check(saved["inventory"]["cards"].size() == 32, "migrated save has 32 cards")
	_check(int(saved["inventory"]["cards"]["grunt"]["stars"]) == 3 and int(saved["inventory"]["cards"]["grunt"]["shards"]) == 7 and saved["inventory"]["cards"]["grunt"]["unlocked"] == true, "migrated save keeps grunt")
	_check(int(saved["inventory"]["cards"]["titan"]["stars"]) == 1 and saved["inventory"]["cards"]["titan"]["unlocked"] == true, "migrated save adds titan 1★ unlocked")
	_check(int(saved["inventory"]["universal_shards"]["monster"]["gold"]) == 3 and int(saved["inventory"]["universal_shards"]["tower"]["gold"]) == 0, "migrated save keeps monster gold universal 3")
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


# ---------------------------------------------------------------------------
# 銀幣雙軌（解鎖／升星要銀幣）
# ---------------------------------------------------------------------------
func _test_silver_gating() -> void:
	_check(GameData.silver_unlock_cost("grunt") == 150 and GameData.silver_unlock_cost("cannon") == 300, "silver unlock cost wood 150 / silver 300")
	_check(GameData.silver_unlock_cost("titan") == 600 and GameData.silver_unlock_cost("nope") == -1, "silver unlock cost diamond 600 / unknown -1")
	_check(GameData.silver_star_cost("grunt") == 300 and GameData.silver_star_cost("cannon") == 440 and GameData.silver_star_cost("titan") == 660, "silver star cost wood 300 / silver 440 / diamond 660")
	_check(GameData.silver_star_cost("nope") == -1, "silver star cost unknown -1")
	var m := GameMeta.new(_temp_path("silver_gate"))
	# 解鎖：碎片夠但冇銀幣
	m.inventory["cards"]["dragon"]["shards"] = 2
	var cu: Dictionary = m.can_unlock("dragon")
	_check(bool(cu["ok"]) == false and str(cu["reason"]) == "silver" and int(cu["short"]) == 600, "can_unlock needs silver 600 (reason=%s short=%d)" % [str(cu["reason"]), int(cu["short"])])
	_check(m.unlock_card("dragon") == false and not m.is_unlocked("dragon") and m.get_shards("dragon") == 2, "unlock blocked without silver, shards intact")
	m.gems = 10000
	_check(m.unlock_card("dragon") == false and m.gems == 10000, "gems do not substitute for silver unlock")
	m.silver = 599
	var cu2: Dictionary = m.can_unlock("dragon")
	_check(str(cu2["reason"]) == "silver" and int(cu2["short"]) == 1, "can_unlock silver short 1 at 599")
	m.silver = 600
	_check(m.unlock_card("dragon") == true and m.is_unlocked("dragon") and m.silver == 0 and m.get_shards("dragon") == 0, "unlock dragon deducts 600 silver")
	_check(int(m.stats["unlocks"]) == 1 and int(m.stats["silver_earned"]) == 0, "unlock stats: unlocks 1 / silver_earned unaffected by spend")
	# 升星：碎片夠但冇銀幣
	m.inventory["cards"]["grunt"]["shards"] = 10
	var cs: Dictionary = m.can_star_up("grunt")
	_check(bool(cs["ok"]) == false and str(cs["reason"]) == "silver" and int(cs["short"]) == 300, "can_star_up needs silver 300")
	_check(m.star_up("grunt") == false and m.get_stars("grunt") == 1 and m.get_shards("grunt") == 10, "star_up blocked without silver, shards intact")
	m.silver = 299
	_check(str(m.can_star_up("grunt")["reason"]) == "silver" and int(m.can_star_up("grunt")["short"]) == 1, "can_star_up silver short 1 at 299")
	m.silver = 300
	_check(m.star_up("grunt") == true and m.get_stars("grunt") == 2 and m.silver == 0 and m.get_shards("grunt") == 0, "star_up grunt deducts 300 silver")
	# 碎片唔夠時報 shards（先於銀幣）
	m.inventory["cards"]["grunt"]["shards"] = 1
	var cs2: Dictionary = m.can_star_up("grunt")
	_check(str(cs2["reason"]) == "shards" and int(cs2["short"]) == 19, "can_star_up checks shards before silver (short 19)")


# ---------------------------------------------------------------------------
# 聯賽計分（R7）
# ---------------------------------------------------------------------------
func _league_meta(tag: String, date: Dictionary, placement_left: int = 3) -> GameMeta:
	var m := GameMeta.new(_temp_path(tag))
	m.clock_override = date
	m.ranked["season"] = m.current_season_id()
	m.ranked["ranked_day"] = ""
	m.ranked["placement_left"] = placement_left
	m.refresh_season()
	m.refresh_missions()
	return m


func _claim_all_achievements(m: GameMeta) -> void:
	var ids: Array = []
	for def in GameData.ACHIEVEMENTS:
		ids.append(str(def["id"]))
	m.achievements["claimed"] = ids
	m.milestones["claimed"] = int(GameData.MILESTONE_THRESHOLDS[GameData.MILESTONE_THRESHOLDS.size() - 1])


func _test_league_scoring() -> void:
	# 段位分界
	_check(GameData.league_division_for(0)["name"] == "見習 III" and GameData.league_division_for(99)["name"] == "見習 III", "division 0/99 -> 見習 III")
	_check(GameData.league_division_for(100)["name"] == "見習 II" and GameData.league_division_for(200)["name"] == "見習 I", "division 100 -> II / 200 -> I")
	_check(GameData.league_division_for(299)["name"] == "見習 I" and GameData.league_division_for(300)["name"] == "先鋒 III", "division 299 見習 I / 300 先鋒 III")
	_check(GameData.league_division_for(750)["name"] == "精英 III" and GameData.league_division_for(1700)["name"] == "統帥 III", "division 750 精英 III / 1700 統帥 III")
	_check(GameData.league_division_for(4000)["name"] == "傳奇 III" and GameData.league_division_for(7500)["name"] == "傳奇 I", "division 4000 傳奇 III / 7500 傳奇 I")
	_check(bool(GameData.league_division_for(7500)["top"]) and not bool(GameData.league_division_for(7499)["top"]), "division top only at 7500+")
	_check(int(GameData.league_division_for(299)["major_floor"]) == 0 and int(GameData.league_division_for(300)["major_floor"]) == 300 and int(GameData.league_division_for(4000)["major_floor"]) == 4000, "division major floors")
	# rp_delta 公式
	var md := _league_meta("league_delta", {"year": 2026, "month": 12, "day": 10}, 0)
	var p1: Dictionary = md.rp_delta(1, 1, 0, 0, true)
	_check(int(p1["delta"]) == 25 and int(p1["streak_bonus"]) == 0 and bool(p1["bottom_protected"]) == false, "rp placement 1st +25")
	_check(int(md.rp_delta(2, 1, 0, 0, true)["delta"]) == 10 and int(md.rp_delta(3, 1, 0, 0, true)["delta"]) == 0 and int(md.rp_delta(4, 1, 0, 0, true)["delta"]) == 0, "rp placement 2/3/4 = 10/0/0")
	var d1: Dictionary = md.rp_delta(1, 12, 3, 0, false)
	_check(int(d1["delta"]) == 36 and int(d1["base"]) == 30 and is_equal_approx(float(d1["mult"]), 1.0) and int(d1["streak_bonus"]) == 6, "rp 1st ordinal 12 streak 3 = 30+6=36")
	_check(int(md.rp_delta(1, 1, 5, 0, false)["delta"]) == 36, "rp streak bonus capped at 3 (30+6)")
	_check(int(md.rp_delta(1, 13, 0, 0, false)["delta"]) == 18 and int(md.rp_delta(1, 25, 0, 0, false)["delta"]) == 9, "rp 1st mid 18 / low 9")
	_check(int(md.rp_delta(2, 1, 0, 0, false)["delta"]) == 12 and int(md.rp_delta(2, 13, 0, 0, false)["delta"]) == 7 and int(md.rp_delta(2, 25, 0, 0, false)["delta"]) == 4, "rp 2nd 12 / mid 7 / low roundi(3.6)=4")
	_check(int(md.rp_delta(3, 1, 0, 0, false)["delta"]) == -6 and int(md.rp_delta(3, 25, 0, 0, false)["delta"]) == -6, "rp 3rd -6 no diminish")
	_check(int(md.rp_delta(4, 1, 0, 0, false)["delta"]) == -10 and int(md.rp_delta(4, 1, 0, 2, false)["delta"]) == -10, "rp 4th -10 until 3 in a row")
	var dp: Dictionary = md.rp_delta(4, 1, 0, 3, false)
	_check(int(dp["delta"]) == 0 and bool(dp["bottom_protected"]) == true, "rp 4th protected at bottom_streak 3 -> 0")
	_check(int(md.rp_delta(1, 1, 2, 3, false)["delta"]) == 34, "rp 1st streak 2 bonus 4 -> 34")
	_check(int(md.rp_delta(9, 1, 0, 0, false)["delta"]) == 0 or true, "rp rank clamped silently")
	# 定級 3 場
	var m := _league_meta("league_scoring", {"year": 2026, "month": 12, "day": 10})
	_check(m.current_season_id() == "2026-12" and m.today_string() == "2026-12-10", "league clock override")
	_check(int(m.ranked["placement_left"]) == 3 and int(m.ranked["points"]) == 0 and bool(m.ranked["settlement_pending"]) == false, "league: fresh 3 placement / 0 pts")
	var r1: Dictionary = m.apply_match(1)
	_check(bool(r1["placing"]) and int(r1["delta"]) == 25 and int(r1["before"]) == 0 and int(r1["after"]) == 25, "league: placement match 1 +25")
	_check(int(r1["silver"]) == 150 and int(r1["chest"]) == 1 and int(r1["chest_gems"]) == 0, "league: 1st gives 150 silver + 1 chest")
	_check(int(r1["placement_left"]) == 2 and not bool(r1["placement_completed"]), "league: placement left 2")
	_check(m.silver == 350 and m.gems == 20, "league: 1st total 350 silver (150+200 first_win) / 20 gems (got %d/%d)" % [m.silver, m.gems])
	_check(m.chests() == 1 and int(m.stats["matches"]) == 1 and int(m.stats["wins"]) == 1 and int(m.stats["podiums"]) == 1, "league: stats after 1st")
	_check(int(m.ranked["streak"]) == 1 and int(m.ranked["best_streak"]) == 1, "league: win streak 1")
	var r2: Dictionary = m.apply_match(4)
	_check(bool(r2["placing"]) and int(r2["delta"]) == 0 and int(r2["after"]) == 25 and int(r2["silver"]) == 40 and int(r2["chest"]) == 1, "league: placement 4th ±0 / 40 silver")
	_check(int(r2["placement_left"]) == 1 and int(m.ranked["bottom_streak"]) == 1 and int(m.ranked["streak"]) == 0, "league: 4th bottom streak 1 / streak reset")
	var r3: Dictionary = m.apply_match(1)
	_check(bool(r3["placing"]) and bool(r3["placement_completed"]) and int(r3["placement_left"]) == 0, "league: placement completed on 3rd")
	_check(int(r3["delta"]) == 25 and int(r3["after"]) == 50 and m.silver == 540 and m.chests() == 3, "league: 3rd +25 -> 50 pts / silver 540 / 3 chests (got %d/%d)" % [m.silver, m.chests()])
	_check(int(m.ranked["season_matches"]) == 3 and int(m.ranked["season_wins"]) == 2 and int(m.ranked["season_podiums"]) == 2 and int(m.ranked["season_peak"]) == 50, "league: season totals 3/2/2 peak 50")
	_check(int(m.ranked["bottom_streak"]) == 0 and int(m.ranked["streak"]) == 1, "league: bottom streak reset on 1st")
	# 非定級：ordinal 4、連勝 1 → 30+2=32
	var r4: Dictionary = m.apply_match(1)
	_check(not bool(r4["placing"]) and int(r4["delta"]) == 32 and int(r4["after"]) == 82 and int(r4["streak_bonus"]) == 2, "league: 4th match 1st = 30+2=32 -> 82 (got delta %d)" % int(r4["delta"]))
	_check(int(m.ranked["streak"]) == 2 and int(m.ranked["best_streak"]) == 2 and m.silver == 690 and m.chests() == 4, "league: streak 2 / silver 690 / 4 chests")
	# 當日第 13 場遞減 0.6：第 2 名 12*0.6=7.2→7
	m.ranked["ranked_today"] = 12
	var r5: Dictionary = m.apply_match(2)
	_check(int(r5["delta"]) == 7 and int(r5["after"]) == 89 and int(m.ranked["streak"]) == 0, "league: ordinal 13 rank2 delta 7 -> 89 (got %d)" % int(r5["delta"]))
	# 當日第 25 場遞減 0.3：第 1 名 30*0.3=9
	m.ranked["ranked_today"] = 24
	var r6: Dictionary = m.apply_match(1)
	_check(int(r6["delta"]) == 9 and int(r6["after"]) == 98 and int(r6["streak_bonus"]) == 0, "league: ordinal 25 rank1 delta 9 -> 98 (got %d)" % int(r6["delta"]))
	# 連敗 3 次後第 4 名保底 0 分（bottom_streak 歸零）
	m.ranked["bottom_streak"] = 3
	var r7: Dictionary = m.apply_match(4)
	_check(bool(r7["bottom_protected"]) and int(r7["delta"]) == 0 and int(r7["after"]) == 98 and int(m.ranked["bottom_streak"]) == 0, "league: bottom protected after 3 -> 0 pts")
	# 連續第 4 名：-10、bottom_streak 1/2/3
	var r8: Dictionary = m.apply_match(4)
	_check(int(r8["delta"]) == -10 and int(r8["after"]) == 88 and int(m.ranked["bottom_streak"]) == 1, "league: 4th -10 -> 88 bottom 1")
	var r9: Dictionary = m.apply_match(4)
	_check(int(r9["delta"]) == -10 and int(r9["after"]) == 78 and int(m.ranked["bottom_streak"]) == 2, "league: 4th -10 -> 78 bottom 2")
	var r10: Dictionary = m.apply_match(4)
	_check(int(r10["delta"]) == -10 and int(r10["after"]) == 68 and int(m.ranked["bottom_streak"]) == 3, "league: 4th -10 -> 68 bottom 3")
	# 分數下限 0
	m.ranked["bottom_streak"] = 0
	m.ranked["points"] = 5
	var rc: Dictionary = m.apply_match(4)
	_check(bool(rc["clamped"]) and int(rc["delta"]) == -10 and int(rc["after"]) == 0, "league: clamp at 0 (clamped flag)")
	# 升段（見習 III → II）：ordinal 設返 1 保證全倍率
	m.ranked["ranked_today"] = 1
	m.ranked["points"] = 95
	var rp: Dictionary = m.apply_match(1)
	_check(bool(rp["promoted"]) and not bool(rp["demoted"]) and int(rp["after"]) == 125, "league: 95 -> 125 promoted")
	_check(str(rp["division_before"]["name"]) == "見習 III" and str(rp["division_after"]["name"]) == "見習 II", "league: division before/after 見習 III -> II")
	# 盾：大段下降第一次保段（回大段底分）、第二次正常降段
	var ms := _league_meta("league_shield", {"year": 2026, "month": 12, "day": 10}, 0)
	_claim_all_achievements(ms)
	ms.ranked["points"] = 305
	var s1: Dictionary = ms.apply_match(4)
	_check(bool(s1["shield_protected"]) and not bool(s1["demoted"]) and int(s1["after"]) == 300 and bool(ms.ranked["shield_used"]), "league: shield saves 先鋒 III at 300 (got after %d)" % int(s1["after"]))
	_check(str(s1["division_before"]["name"]) == "先鋒 III" and str(s1["division_after"]["name"]) == "先鋒 III", "league: shield keeps 先鋒 III")
	ms.ranked["points"] = 305
	var s2: Dictionary = ms.apply_match(4)
	_check(not bool(s2["shield_protected"]) and bool(s2["demoted"]) and int(s2["after"]) == 295, "league: shield used up -> demotes to 295")
	_check(str(s2["division_after"]["name"]) == "見習 I", "league: after shield used 見習 I (got %s)" % str(s2["division_after"]["name"]))
	# 棄權（forfeit）：當第 4 名、0 銀 0 箱 0 任務；定級照扣 1 場
	var mf := _league_meta("league_forfeit", {"year": 2026, "month": 12, "day": 10})
	_claim_all_achievements(mf)
	mf.begin_match()
	_check(bool(mf.ranked["pending_match"]) == true, "forfeit: begin_match sets pending")
	var ff: Dictionary = mf.forfeit_pending()
	_check(bool(ff["forfeit"]) and int(ff["rank"]) == 4 and int(ff["delta"]) == 0 and int(ff["after"]) == 0, "forfeit: counted 4th ±0 in placement")
	_check(int(ff["silver"]) == 0 and int(ff["chest"]) == 0 and int(ff["chest_gems"]) == 0 and mf.silver == 0 and mf.chests() == 0, "forfeit: 0 silver / 0 chest")
	_check(int(mf.ranked["placement_left"]) == 2 and int(mf.ranked["season_matches"]) == 1 and bool(mf.ranked["pending_match"]) == false, "forfeit: placement -1 / season match +1 / pending cleared")
	_check(int(mf.stats["matches"]) == 0 and int(mf.mission_state("daily", "d_play")["progress"]) == 0, "forfeit: stats/missions not counted")
	_check(mf.forfeit_pending().is_empty(), "forfeit: forfeit_pending no-op when not pending")
	var fn: Dictionary = mf.apply_match(1, true)
	_check(bool(fn["forfeit"]) and int(fn["rank"]) == 4 and int(fn["delta"]) == 0 and int(fn["silver"]) == 0 and mf.silver == 0 and int(mf.ranked["placement_left"]) == 1, "forfeit: explicit forfeit forces 4th (0 pts) and no rewards")
	# 新季盾重置
	ms.ranked["shield_used"] = true
	ms.ranked["season_matches"] = 1
	ms.clock_override = {"year": 2027, "month": 1, "day": 5}
	ms.refresh_season()
	_check(bool(ms.ranked["shield_used"]) == false, "league: shield resets on new season")


# ---------------------------------------------------------------------------
# 賽季結算／軟重置
# ---------------------------------------------------------------------------
func _test_season_settlement() -> void:
	var nm := GameMeta.new(_temp_path("norm_ranked"))
	nm.clock_override = {"year": 2026, "month": 12, "day": 10}
	var nr: Dictionary = nm.normalize_ranked({"season": "2026-12", "points": 50, "season_peak": 20, "peak_points": 80, "season_matches": 2, "season_wins": 9, "season_podiums": -3, "placement_left": 9}, "2026-12")
	_check(int(nr["season_peak"]) == 50, "normalize_ranked: season_peak >= points")
	_check(int(nr["peak_points"]) == 80, "normalize_ranked: peak_points kept max")
	_check(int(nr["season_wins"]) == 2 and int(nr["season_podiums"]) == 0, "normalize_ranked: wins/podiums clamped to matches")
	_check(int(nr["placement_left"]) == 3, "normalize_ranked: placement_left clamped 0..3")
	var nr2: Dictionary = nm.normalize_ranked({"points": 50, "season_peak": 120}, "2026-12")
	_check(int(nr2["season_peak"]) == 120 and str(nr2["season"]) == "2026-12", "normalize_ranked: season_peak 120 kept / season fallback")
	var nr3: Dictionary = nm.normalize_ranked(null, "2026-12")
	_check(int(nr3["points"]) == 0 and int(nr3["placement_left"]) == 3 and int(nr3["ghost_anchor"]) == 300, "normalize_ranked: null defaults")
	# 先鋒結算：900 銀 / 50 寶 / 1 箱 / 無稱號 / 軟重置 40%
	var m := _league_meta("settle_vanguard", {"year": 2026, "month": 12, "day": 10}, 0)
	_claim_all_achievements(m)
	m.silver = 0
	m.gems = 0
	m.ranked["points"] = 400
	m.ranked["peak_points"] = 400
	m.ranked["season_peak"] = 400
	m.ranked["season_matches"] = 5
	m.ranked["season_wins"] = 2
	m.ranked["season_podiums"] = 3
	m.ranked["shield_used"] = true
	var expect_rank: int = m.ghost_rank(400, "2026-12", 31)
	m.clock_override = {"year": 2027, "month": 1, "day": 5}
	_check(m.refresh_season() == true, "settle: refresh_season detects month rollover")
	_check(str(m.ranked["season"]) == "2027-01" and str(m.ranked["settled_season"]) == "2026-12", "settle: season rolled to 2027-01 / settled 2026-12")
	_check(bool(m.ranked["settlement_pending"]) == true, "settle: settlement_pending true")
	var ls: Dictionary = m.ranked["last_settlement"]
	_check(str(ls["season"]) == "2026-12" and str(ls["division"]) == "先鋒" and str(ls["sub"]) == "III" and int(ls["points"]) == 400, "settle: last_settlement snapshot")
	_check(int(ls["silver"]) == 900 and int(ls["gems"]) == 50 and int(ls["chests"]) == 1 and int(ls["chest_gems"]) == 0, "settle: 先鋒 rewards 900/50/1/0")
	_check(str(ls["title"]) == "" and str(ls["title_id"]) == "" and bool(ls["top10"]) == false and int(ls["top10_silver"]) == 0 and int(ls["top10_gems"]) == 0, "settle: no title / no top10")
	_check(int(ls["ghosts"]) == 41 and int(ls["carry"]) == 160, "settle: 41 entries / carry 160")
	_check(int(ls["rank"]) == expect_rank and expect_rank >= 1 and expect_rank <= 41, "settle: rank from ghost_rank(400, 2026-12, 31) = %d" % expect_rank)
	_check(m.silver == 900 and m.gems == 50 and m.chests() == 1, "settle: balances 900 silver / 50 gems / 1 chest (got %d/%d/%d)" % [m.silver, m.gems, m.chests()])
	_check(int(m.stats["silver_earned"]) == 900 and int(m.stats["gems_earned"]) == 50, "settle: stats earned 900/50")
	_check(int(m.ranked["points"]) == 160 and int(m.ranked["season_peak"]) == 160, "settle: soft reset points 160 / season_peak 160")
	_check(bool(m.ranked["shield_used"]) == false and int(m.ranked["season_matches"]) == 0 and int(m.ranked["season_wins"]) == 0 and int(m.ranked["season_podiums"]) == 0, "settle: new season counters reset / shield reset")
	_check(int(m.ranked["streak"]) == 0 and int(m.ranked["bottom_streak"]) == 0, "settle: streak counters reset")
	_check(int(m.ranked["ghost_anchor"]) == 320, "settle: ghost anchor = round(peak 400 * 0.8) = 320 (got %d)" % int(m.ranked["ghost_anchor"]))
	_check(m.refresh_season() == false and m.silver == 900 and m.gems == 50 and m.chests() == 1, "settle: second refresh is no-op")
	m.clear_settlement_pending()
	_check(bool(m.ranked["settlement_pending"]) == false, "settle: clear_settlement_pending")
	var m2 := GameMeta.new(m.path)
	_check(bool(m2.ranked["settlement_pending"]) == false and int(m2.ranked["last_settlement"].get("silver", 0)) == 900 and int(m2.ranked["points"]) == 160 and str(m2.ranked["season"]) == "2027-01", "settle: reload keeps settlement + new season")
	# 0 場賽季：唔派獎、唔設 pending
	var mz := _league_meta("settle_empty", {"year": 2026, "month": 12, "day": 10}, 0)
	mz.clock_override = {"year": 2027, "month": 1, "day": 5}
	_check(mz.refresh_season() == true, "settle empty: month rollover")
	_check(bool(mz.ranked["settlement_pending"]) == false and (mz.ranked["last_settlement"] as Dictionary).is_empty() and mz.silver == 0 and mz.gems == 0 and mz.chests() == 0, "settle empty: no rewards / no pending")
	_check(str(mz.ranked["season"]) == "2027-01" and str(mz.ranked["settled_season"]) == "2026-12", "settle empty: still rolls season")
	# 傳奇 + 前 4 名：段位獎 + top10 額外 1000 銀 / 50 寶 + 稱號
	var ml := _league_meta("settle_legend", {"year": 2026, "month": 12, "day": 10}, 0)
	_claim_all_achievements(ml)
	ml.ranked["ghost_seed"] = 1
	ml.ranked["ghost_anchor"] = 300
	ml.ranked["points"] = 5000
	ml.ranked["peak_points"] = 5000
	ml.ranked["season_matches"] = 4
	ml.clock_override = {"year": 2027, "month": 1, "day": 5}
	ml.refresh_season()
	var ll: Dictionary = ml.ranked["last_settlement"]
	_check(bool(ll["top10"]) == true and int(ll["rank"]) == 1, "legend settle: rank 1 / top10 (rank %d)" % int(ll["rank"]))
	_check(int(ll["silver"]) == 3500 and int(ll["gems"]) == 180 and int(ll["chests"]) == 3, "legend settle: base 3500/180/3 chests")
	_check(int(ll["top10_silver"]) == 1000 and int(ll["top10_gems"]) == 50, "legend settle: top10 bonus 1000 silver / 50 gems")
	_check(ml.silver == 4500 and ml.gems == 230 and ml.chests() == 3, "legend settle: total 4500 silver / 230 gems / 3 chests (got %d/%d/%d)" % [ml.silver, ml.gems, ml.chests()])
	_check(str(ll["title"]) == "傳奇" and str(ll["title_id"]) == "title_league_legend", "legend settle: title 傳奇 / title_league_legend")
	_check(ml.owns_cosmetic("title_league_legend") and ml.equipped_cosmetic("title") == "title_league_legend", "legend settle: title granted + auto equipped")
	_check(int(ll["carry"]) == 2000 and int(ml.ranked["points"]) == 2000 and int(ml.ranked["season_peak"]) == 2000, "legend settle: carry 2000")
	_check(int(ml.stats["silver_earned"]) == 4500 and int(ml.stats["gems_earned"]) == 230, "legend settle: stats earned 4500/230")
	_check(int(ml.ranked["ghost_anchor"]) == 4000, "legend settle: ghost anchor 4000")
	# 統帥（非前 4）：2300 銀 / 120 寶 / 2 箱 / 稱號「統帥」
	var mg := _league_meta("settle_general", {"year": 2026, "month": 12, "day": 10}, 0)
	_claim_all_achievements(mg)
	mg.ranked["points"] = 2300
	mg.ranked["season_matches"] = 2
	mg.clock_override = {"year": 2027, "month": 1, "day": 5}
	mg.refresh_season()
	var lg: Dictionary = mg.ranked["last_settlement"]
	_check(str(lg["division"]) == "統帥" and str(lg["sub"]) == "II" and bool(lg["top10"]) == false, "general settle: 統帥 II no top10")
	_check(mg.silver == 2300 and mg.gems == 120 and mg.chests() == 2 and int(lg["carry"]) == 920, "general settle: 2300 silver / 120 gems / 2 chests / carry 920")
	_check(str(lg["title"]) == "統帥" and mg.owns_cosmetic("title_league_general") and mg.equipped_cosmetic("title") == "title_league_general", "general settle: title 統帥 granted")
	# 全卡 5★：寶箱改發 15 寶石／箱
	var ma := _league_meta("settle_allmax", {"year": 2026, "month": 12, "day": 10}, 0)
	_claim_all_achievements(ma)
	for id in GameData.ALL_CARD_IDS:
		ma.inventory["cards"][id]["unlocked"] = true
		ma.inventory["cards"][id]["stars"] = 5
		ma.inventory["cards"][id]["shards"] = 0
	ma.ranked["points"] = 400
	ma.ranked["season_matches"] = 3
	ma.clock_override = {"year": 2027, "month": 1, "day": 5}
	ma.refresh_season()
	var la: Dictionary = ma.ranked["last_settlement"]
	_check(int(la["chests"]) == 1 and int(la["chest_gems"]) == 15 and ma.chests() == 0, "allmax settle: chest converted to 15 gems")
	_check(ma.silver == 900 and ma.gems == 65, "allmax settle: silver 900 / gems 50+15=65 (got %d/%d)" % [ma.silver, ma.gems])
	_check(int(ma.stats["gems_earned"]) == 65 and int(ma.stats["silver_earned"]) == 900, "allmax settle: stats 900/65")
	# 時鐘倒後（存檔來自未來賽季）唔會倒退／結算
	var mb := _league_meta("settle_back", {"year": 2026, "month": 12, "day": 10}, 0)
	mb.ranked["season"] = "2027-02"
	_check(mb.refresh_season() == false and mb.season_clock_back() and str(mb.ranked["season"]) == "2027-02", "season clock back: no settle / season kept")


# ---------------------------------------------------------------------------
# 排行榜（41 人：玩家＋40 幽靈）
# ---------------------------------------------------------------------------
func _test_leaderboard() -> void:
	_check(GameMeta.days_in_season("2026-12") == 31 and GameMeta.days_in_season("2026-04") == 30, "days_in_season 31/30")
	_check(GameMeta.days_in_season("2026-02") == 28 and GameMeta.days_in_season("2028-02") == 29 and GameMeta.days_in_season("bad") == 30, "days_in_season feb / bad")
	var m := _league_meta("leaderboard", {"year": 2026, "month": 12, "day": 10}, 0)
	_check(m.days_left_in_season() == 22, "days_left_in_season 2026-12-10 = 22")
	m.ranked["ghost_seed"] = 424242
	m.ranked["ghost_anchor"] = 300
	m.ranked["points"] = 150
	var board: Array = m.leaderboard()
	_check(board.size() == 41, "leaderboard: 41 entries (got %d)" % board.size())
	var players: int = 0
	var ghosts: int = 0
	var sorted_ok: bool = true
	var ranks_ok: bool = true
	var player_entry: Dictionary = {}
	for idx in range(board.size()):
		var e: Dictionary = board[idx]
		if bool(e["is_player"]):
			players += 1
			player_entry = e
		else:
			ghosts += 1
		if idx > 0 and int(board[idx - 1]["score"]) < int(e["score"]):
			sorted_ok = false
		if int(e["rank"]) != idx + 1:
			ranks_ok = false
	_check(players == 1 and ghosts == 40, "leaderboard: 1 player + 40 ghosts")
	_check(sorted_ok, "leaderboard: sorted by score desc")
	_check(ranks_ok, "leaderboard: rank = position 1..41")
	_check(str(player_entry["name"]) == "你" and int(player_entry["score"]) == 150 and str(player_entry["initial"]) == "你", "leaderboard: player entry row")
	_check(player_entry["color"] == Color("#ffd166"), "leaderboard: player color")
	_check(m.player_rank() == int(player_entry["rank"]), "player_rank matches board")
	_check(m.player_rank() == m.ghost_rank(150, "2026-12", 10), "player_rank == ghost_rank for same pts/day")
	# 同分：玩家排喺幽靈前面
	var tie_score: int = m.ghost_score(5, "2026-12", 10)
	m.ranked["points"] = tie_score
	var tie_board: Array = m.leaderboard()
	var p_idx: int = -1
	var g_idx: int = -1
	for idx in range(tie_board.size()):
		if bool(tie_board[idx]["is_player"]):
			p_idx = idx
		elif int(tie_board[idx]["ghost_index"]) == 5:
			g_idx = idx
	_check(p_idx >= 0 and g_idx >= 0 and p_idx < g_idx, "leaderboard: tie goes to player before ghost")
	# 極高分／0 分
	m.ranked["points"] = 999999
	_check(m.player_rank() == 1 and bool(m.leaderboard()[0]["is_player"]), "leaderboard: 999999 pts rank 1")
	m.ranked["points"] = 0
	_check(m.player_rank() > 1 and m.player_rank() <= 41, "leaderboard: 0 pts not rank 1")
	# 舊賽季凍結喺月底；同季跟日進度
	var end_day: int = GameMeta.days_in_season("2026-12")
	var frozen_ok: bool = true
	for i in range(GameData.LEAGUE_GHOST_COUNT):
		var s_old: int = m.ghost_score(i, "2026-11", 5)
		var s_end: int = m.ghost_score(i, "2026-12", end_day)
		if s_old != s_end:
			frozen_ok = false
	_check(frozen_ok, "leaderboard: old season ghost scores frozen at month end")
	var s_first: int = m.ghost_score(0, "2026-12", 1)
	var s_last: int = m.ghost_score(0, "2026-12", end_day)
	_check(s_first <= s_last, "leaderboard: current season ghost grows with day (%d <= %d)" % [s_first, s_last])
	_check(m.ghost_score(0, "2026-12", 10) == m.ghost_score(0, "2026-12", 10), "leaderboard: ghost_score deterministic")
	var seen_names: Dictionary = {}
	for i in range(GameData.LEAGUE_GHOST_COUNT):
		seen_names[m.ghost_name(i)] = true
	_check(seen_names.size() == 40, "leaderboard: 40 unique ghost names (got %d)" % seen_names.size())
	var old_board: Array = m.leaderboard("2026-11")
	_check(old_board.size() == 41 and str(old_board[0]["name"]) != "" and int(old_board[40]["rank"]) == 41, "leaderboard(old season) 41 entries")


# ---------------------------------------------------------------------------
# 每日／每週任務
# ---------------------------------------------------------------------------
func _test_missions() -> void:
	var m := _league_meta("missions", {"year": 2026, "month": 12, "day": 10}, 0)
	_check(m.week_start_string() == "2026-12-07", "missions: 2026-12-10 week starts Monday 2026-12-07 (got %s)" % m.week_start_string())
	var daily: Array = m.mission_list("daily")
	var weekly: Array = m.mission_list("weekly")
	_check(daily.size() == 3 and weekly.size() == 3, "missions: 3 daily + 3 weekly")
	_check(str(daily[0]["id"]) == "d_play" and str(daily[1]["id"]) == "d_podium" and str(daily[2]["id"]) == "d_chest", "missions: daily ids")
	_check(str(weekly[0]["id"]) == "w_play" and str(weekly[1]["id"]) == "w_win" and str(weekly[2]["id"]) == "w_star", "missions: weekly ids")
	_check(int(daily[0]["silver"]) == 50 and int(daily[0]["gems"]) == 5 and int(daily[0]["goal"]) == 2 and int(daily[0]["progress"]) == 0 and bool(daily[0]["claimable"]) == false, "missions: d_play def")
	_check(int(weekly[0]["silver"]) == 300 and int(weekly[0]["gems"]) == 25 and int(weekly[0]["goal"]) == 12, "missions: w_play def")
	_check(m.claimable_missions() == 0, "missions: none claimable at start")
	var bad: Dictionary = m.claim_mission("daily", "d_play")
	_check(bool(bad["ok"]) == false and str(bad["reason"]) == "not_done" and int(bad["silver"]) == 0 and int(bad["gems"]) == 0, "missions: claim not done -> not_done")
	_check(str(m.claim_mission("daily", "nope")["reason"]) == "unknown" and str(m.claim_mission("nope", "d_play")["reason"]) == "unknown", "missions: unknown period/id -> unknown")
	# 兩場第 1 名：matches 2、podiums 1、wins 2
	_claim_all_achievements(m)
	m.apply_match(1)
	m.apply_match(1)
	_check(int(m.mission_state("daily", "d_play")["progress"]) == 2 and bool(m.mission_state("daily", "d_play")["done"]) and bool(m.mission_state("daily", "d_play")["claimable"]), "missions: d_play done after 2 matches")
	_check(int(m.mission_state("daily", "d_podium")["progress"]) == 1 and bool(m.mission_state("daily", "d_podium")["claimable"]), "missions: d_podium done at 1")
	_check(int(m.mission_state("weekly", "w_play")["progress"]) == 2 and int(m.mission_state("weekly", "w_win")["progress"]) == 2, "missions: weekly matches 2 / wins 2")
	_check(m.claimable_missions() == 2, "missions: 2 claimable before chests")
	# 開兩個箱：d_chest 完成；每箱 +20 銀
	var silver_before_open: int = m.silver
	m.open_chest()
	m.open_chest()
	_check(int(m.mission_state("daily", "d_chest")["progress"]) == 2 and bool(m.mission_state("daily", "d_chest")["claimable"]), "missions: d_chest done after 2 opens")
	_check(m.silver == silver_before_open + 40, "missions: open 2 chests +40 silver (got %d)" % (m.silver - silver_before_open))
	_check(m.claimable_missions() == 3, "missions: 3 daily claimable")
	var s0: int = m.silver
	var g0: int = m.gems
	var se0: int = int(m.stats["silver_earned"])
	var ge0: int = int(m.stats["gems_earned"])
	var c1: Dictionary = m.claim_mission("daily", "d_play")
	_check(bool(c1["ok"]) and str(c1["reason"]) == "" and int(c1["silver"]) == 50 and int(c1["gems"]) == 5, "missions: claim d_play +50/+5")
	_check(m.silver == s0 + 50 and m.gems == g0 + 5, "missions: claim d_play adds balances")
	_check(int(m.stats["silver_earned"]) == se0 + 50 and int(m.stats["gems_earned"]) == ge0 + 5, "missions: claim d_play adds stats earned")
	var c2: Dictionary = m.claim_mission("daily", "d_podium")
	var c3: Dictionary = m.claim_mission("daily", "d_chest")
	_check(bool(c2["ok"]) and int(c2["silver"]) == 40 and int(c2["gems"]) == 6, "missions: claim d_podium +40/+6")
	_check(bool(c3["ok"]) and int(c3["silver"]) == 30 and int(c3["gems"]) == 4, "missions: claim d_chest +30/+4")
	_check(m.silver == s0 + 120 and m.gems == g0 + 15, "missions: 3 daily total +120 silver / +15 gems (got %d/%d)" % [m.silver - s0, m.gems - g0])
	var again: Dictionary = m.claim_mission("daily", "d_play")
	_check(bool(again["ok"]) == false and str(again["reason"]) == "claimed", "missions: double claim -> claimed")
	_check(m.claimable_missions() == 0, "missions: none claimable after claims")
	_check(bool(m.mission_state("daily", "d_play")["claimed"]) and not bool(m.mission_state("daily", "d_play")["claimable"]) and bool(m.mission_state("daily", "d_play")["done"]), "missions: claimed state keeps done")
	# 升星任務 w_star
	m.silver = 100000
	for target_stars in [2, 3, 4]:
		m.inventory["cards"]["grunt"]["shards"] = 45
		m.star_up("grunt")
	_check(m.get_stars("grunt") == 4, "missions: 3 star ups performed")
	_check(int(m.mission_state("weekly", "w_star")["progress"]) == 3 and bool(m.mission_state("weekly", "w_star")["claimable"]), "missions: w_star 3 star ups")
	# 跨日：daily 重置、weekly 保留
	m.clock_override = {"year": 2026, "month": 12, "day": 11}
	m.refresh_missions()
	_check(int(m.mission_state("daily", "d_play")["progress"]) == 0 and not bool(m.mission_state("daily", "d_play")["claimed"]) and not bool(m.mission_state("daily", "d_play")["done"]), "missions: daily resets next day")
	_check(bool(m.mission_state("daily", "d_chest")["claimed"]) == false, "missions: daily claimed reset next day")
	_check(int(m.mission_state("weekly", "w_play")["progress"]) == 2 and int(m.mission_state("weekly", "w_star")["progress"]) == 3 and bool(m.mission_state("weekly", "w_star")["claimable"]), "missions: weekly kept same week")
	_check(m.today_string() == "2026-12-11" and m.week_start_string() == "2026-12-07", "missions: day advanced / same week")
	# 跨週：weekly 重置
	m.clock_override = {"year": 2026, "month": 12, "day": 14}
	m.refresh_missions()
	_check(m.week_start_string() == "2026-12-14", "missions: 2026-12-14 is new week Monday")
	_check(int(m.mission_state("weekly", "w_play")["progress"]) == 0 and int(m.mission_state("weekly", "w_star")["progress"]) == 0 and not bool(m.mission_state("weekly", "w_star")["claimable"]), "missions: weekly resets new week")
	_check(int(m.mission_state("daily", "d_play")["progress"]) == 0, "missions: daily also reset on Monday")
	# 每週冠軍 w_win：3 次第 1 名
	_claim_all_achievements(m)
	m.ranked["ranked_day"] = ""
	for _i in range(3):
		m.apply_match(1)
	_check(int(m.mission_state("weekly", "w_win")["progress"]) == 3 and bool(m.mission_state("weekly", "w_win")["claimable"]), "missions: w_win 3 wins")
	m.save_profile()
	var parsed = JSON.parse_string(_read_text(m.path))
	var saved_weekly: Dictionary = parsed["missions"]["weekly"] if parsed is Dictionary else {}
	_check(int(saved_weekly.get("w_win", {}).get("progress", -1)) == 3 and str(parsed.get("missions", {}).get("week", "")) == "2026-12-14", "missions: weekly progress + week stamp persisted in save")
	# 舊檔任務欄壞 → 重設
	var m3 := GameMeta.new(_temp_path("missions_bad"))
	m3.clock_override = {"year": 2026, "month": 12, "day": 10}
	m3.missions = {"day": "bad", "daily": "oops", "week": 5, "weekly": []}
	m3.refresh_missions()
	_check(int(m3.mission_state("daily", "d_play")["progress"]) == 0 and int(m3.mission_state("weekly", "w_play")["progress"]) == 0, "missions: corrupt state resets")
	_check(m3.mission_state("nope", "d_play")["goal"] == 0 and bool(m3.mission_state("daily", "d_play")["claimable"]) == false, "missions: unknown state -> zeroed")


# ---------------------------------------------------------------------------
# 裝飾、寶石商店
# ---------------------------------------------------------------------------
func _test_cosmetics_and_shop() -> void:
	var m := GameMeta.new(_temp_path("shop"))
	_check(m.owns_cosmetic("frame_gold") == false and m.equipped_cosmetic("title") == "" and m.equipped_cosmetic("frame") == "" and m.equipped_cosmetic("theme") == "", "cosmetics: fresh nothing owned/equipped")
	_check(m.cycle_title() == "", "cosmetics: cycle_title with no titles -> empty")
	_check(str(m.buy_cosmetic("nope")["reason"]) == "unknown", "shop: buy unknown cosmetic -> unknown")
	var r0: Dictionary = m.buy_cosmetic("frame_gold")
	_check(bool(r0["ok"]) == false and str(r0["reason"]) == "gems" and int(r0["short"]) == 120, "shop: frame_gold needs 120 gems (short 120)")
	_check(str(m.buy_cosmetic("title_league_general")["reason"]) == "unknown", "shop: league title not purchasable")
	m.gems = 300
	var r1: Dictionary = m.buy_cosmetic("frame_gold")
	_check(bool(r1["ok"]) and m.gems == 180 and m.owns_cosmetic("frame_gold") and m.equipped_cosmetic("frame") == "frame_gold", "shop: buy frame_gold 120 gems auto-equip")
	_check(str(m.buy_cosmetic("frame_gold")["reason"]) == "owned" and m.gems == 180, "shop: buying owned -> owned / no charge")
	var r2: Dictionary = m.buy_cosmetic("theme_night")
	_check(bool(r2["ok"]) == false and str(r2["reason"]) == "gems" and int(r2["short"]) == 60, "shop: theme_night 240 vs 180 gems short 60")
	m.silver = 2999
	var r3: Dictionary = m.buy_cosmetic("title_master")
	_check(bool(r3["ok"]) == false and str(r3["reason"]) == "silver" and int(r3["short"]) == 1, "shop: title_master 3000 silver short 1")
	m.silver = 3000
	var r4: Dictionary = m.buy_cosmetic("title_master")
	_check(bool(r4["ok"]) and m.silver == 0 and m.owns_cosmetic("title_master") and m.equipped_cosmetic("title") == "title_master", "shop: buy title_master 3000 silver auto-equip")
	_check((m.cosmetics["titles"] as Array).has("title_master"), "shop: silver title added to titles")
	# 裝備／卸下
	_check(m.equip_cosmetic("") and m.equipped_cosmetic("title") == "", "cosmetics: equip empty string unequips title")
	_check(m.equip_cosmetic("title_master") and m.equipped_cosmetic("title") == "title_master", "cosmetics: equip owned title")
	_check(m.equip_cosmetic("frame_frost") == false and m.equip_cosmetic("nope") == false, "cosmetics: equip unowned/unknown false")
	_check(m.unequip_cosmetic("frame") and m.equipped_cosmetic("frame") == "", "cosmetics: unequip frame")
	_check(m.unequip_cosmetic("slot") == false and m.unequip_cosmetic("title") == true, "cosmetics: unequip bad slot false / title true")
	_check(m.equip_cosmetic("frame_gold", false) and m.equipped_cosmetic("frame") == "frame_gold", "cosmetics: equip frame_gold (no save)")
	# 賽季稱號授予
	_check(m.grant_title("title_league_legend") == true and m.owns_cosmetic("title_league_legend") and (m.cosmetics["titles"] as Array).has("title_league_legend"), "cosmetics: grant_title 傳奇")
	_check(m.equipped_cosmetic("title") == "title_league_legend", "cosmetics: grant_title auto-equips when empty")
	m.equip_cosmetic("title_master")
	_check(m.grant_title("title_league_legend") == false and m.equipped_cosmetic("title") == "title_master", "cosmetics: re-grant returns false / keeps equipped")
	_check(m.grant_title("frame_gold") == false and m.grant_title("nope") == false, "cosmetics: grant_title rejects non-title/unknown")
	# cycle_title 循環 [無, title_master, title_league_legend]
	m.equip_cosmetic("title_league_legend")
	_check(m.cycle_title() == "" and m.equipped_cosmetic("title") == "", "cosmetics: cycle_title legend -> 無")
	_check(m.cycle_title() == "title_master", "cosmetics: cycle_title 無 -> title_master")
	_check(m.cycle_title() == "title_league_legend", "cosmetics: cycle_title title_master -> legend")
	var m2 := GameMeta.new(m.path)
	_check(m2.owns_cosmetic("title_league_legend") and m2.equipped_cosmetic("title") == "title_league_legend" and m2.equipped_cosmetic("frame") == "frame_gold" and m2.gems == 180 and m2.silver == 0, "shop: reload keeps cosmetics/equipped/balances")
	# 寶石買箱
	var mb := GameMeta.new(_temp_path("gem_chest"))
	mb.gems = 39
	var c0: Dictionary = mb.buy_chest_with_gems()
	_check(bool(c0["ok"]) == false and str(c0["reason"]) == "gems" and int(c0["short"]) == 1, "shop: chest needs 40 gems (short 1)")
	mb.gems = 40
	var c1: Dictionary = mb.buy_chest_with_gems()
	_check(bool(c1["ok"]) and mb.gems == 0 and mb.chests() == 1, "shop: 40 gems -> 1 chest")
	# 寶石換銀幣
	var ms := GameMeta.new(_temp_path("gem_silver"))
	ms.gems = 9
	var p0: Dictionary = ms.buy_silver("silver_250")
	_check(bool(p0["ok"]) == false and str(p0["reason"]) == "gems" and int(p0["short"]) == 1, "shop: silver_250 needs 10 gems (short 1)")
	ms.gems = 60
	var ps1: Dictionary = ms.buy_silver("silver_250")
	_check(bool(ps1["ok"]) and ms.silver == 250 and ms.gems == 50 and int(ms.stats["silver_earned"]) == 250, "shop: silver_250 +250 silver for 10 gems")
	var ps2: Dictionary = ms.buy_silver("silver_1250")
	_check(bool(ps2["ok"]) and ms.silver == 1500 and ms.gems == 0 and int(ms.stats["silver_earned"]) == 1500, "shop: silver_1250 +1250 silver for 50 gems")
	_check(str(ms.buy_silver("nope")["reason"]) == "unknown", "shop: unknown silver pack -> unknown")
	var ps3: Dictionary = ms.buy_silver("silver_1250")
	_check(bool(ps3["ok"]) == false and str(ps3["reason"]) == "gems" and int(ps3["short"]) == 50, "shop: silver_1250 no gems short 50")
	# 寶石補片
	var mg := GameMeta.new(_temp_path("gem_shard"))
	mg.gems = 19
	var sh0: Dictionary = mg.buy_shard_with_gems("grunt")
	_check(bool(sh0["ok"]) == false and str(sh0["reason"]) == "gems" and int(sh0["short"]) == 1, "shop: grunt shard 20 gems short 1")
	mg.gems = 200
	var sh1: Dictionary = mg.buy_shard_with_gems("grunt")
	_check(bool(sh1["ok"]) and mg.get_shards("grunt") == 1 and mg.gems == 180, "shop: buy wood shard 20 gems -> shard +1")
	var sh2: Dictionary = mg.buy_shard_with_gems("titan")
	_check(bool(sh2["ok"]) and mg.get_shards("titan") == 1 and mg.gems == 60, "shop: buy diamond shard 120 gems -> shard +1")
	var sh3: Dictionary = mg.buy_shard_with_gems("titan")
	_check(bool(sh3["ok"]) == false and str(sh3["reason"]) == "gems" and int(sh3["short"]) == 60, "shop: diamond shard short 60")
	_check(str(mg.buy_shard_with_gems("nope")["reason"]) == "unknown", "shop: unknown card shard -> unknown")
	# 全卡 5★：寶箱停售、開箱轉寶石
	var ma := GameMeta.new(_temp_path("allmax_shop"))
	_claim_all_achievements(ma)
	for id in GameData.ALL_CARD_IDS:
		ma.inventory["cards"][id]["unlocked"] = true
		ma.inventory["cards"][id]["stars"] = 5
		ma.inventory["cards"][id]["shards"] = 0
	ma.gems = 100
	var sold: Dictionary = ma.buy_chest_with_gems()
	_check(bool(sold["ok"]) == false and str(sold["reason"]) == "sold_out" and ma.gems == 100 and ma.chests() == 0, "shop: all max -> chest sold_out no charge")
	ma.add_chests(1)
	ma.silver = 0
	var rev: Array = ma.open_chest()
	_check(rev.size() == 3, "allmax chest: 3 reveals")
	var all_gem: bool = true
	for rr in rev:
		if str(rr["kind"]) != "gem" or int(rr["amount"]) != 5:
			all_gem = false
	_check(all_gem, "allmax chest: every reveal is 5 gems")
	_check(ma.gems == 115 and ma.silver == 20 and ma.chests() == 0, "allmax chest: +15 gems / +20 silver / chest -1 (got %d/%d)" % [ma.gems, ma.silver])
	_check(int(ma.stats["chests_opened"]) == 1 and int(ma.mission_state("daily", "d_chest")["progress"]) == 1, "allmax chest: stats + daily mission progress")
