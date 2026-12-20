extends SceneTree
## 局外成長（GameMeta）單元測試：存檔、收藏、升星、寶箱、牌組。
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
	_check(inv.get("version", 0) == 2, "initial version 2")
	_check(int(inv.get("chests", -1)) == 0, "initial chests 0")
	var cards: Dictionary = inv.get("cards", {})
	_check(cards.size() == GameData.ALL_CARD_IDS.size(), "initial cards count 32 (got %d)" % cards.size())
	for id in GameData.ALL_CARD_IDS:
		var e: Dictionary = cards.get(id, {})
		_check(e.get("stars", 0) == 1 and e.get("copies", -1) == 0, "initial card %s 1★/0" % id)
	# 新檔（唔存在）
	var p: String = _temp_path("fresh")
	var m := GameMeta.new(p)
	_check(m.get_stars("arrow") == 1 and m.get_copies("arrow") == 0, "fresh profile card defaults")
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
		"cards": {
			"arrow": {"stars": 0, "copies": -5},
			"cannon": {"stars": 99, "copies": 3.9},
			"frost": {"stars": "2", "copies": "7"},
			"tesla": {"stars": "abc", "copies": null},
			"venom": "bad-entry",
			"sniper": {"stars": 2.0, "copies": 11.0},
		},
		"chests": -3,
	}
	var out: Dictionary = GameMeta.normalize_inventory(raw)
	var cards: Dictionary = out["cards"]
	_check(cards["arrow"]["stars"] == 1 and cards["arrow"]["copies"] == 0, "stars 0/copies -5 clamped")
	_check(cards["cannon"]["stars"] == 3 and cards["cannon"]["copies"] == 3, "stars 99 -> 3, copies 3.9 -> 3")
	_check(cards["frost"]["stars"] == 2 and cards["frost"]["copies"] == 7, "numeric strings parsed")
	_check(cards["tesla"]["stars"] == 1 and cards["tesla"]["copies"] == 0, "bad strings -> defaults")
	_check(cards["venom"]["stars"] == 1 and cards["venom"]["copies"] == 0, "non-dict entry -> default")
	_check(cards["sniper"]["stars"] == 2 and cards["sniper"]["copies"] == 11, "float values floored")
	_check(cards["arrow"].size() == 2, "entry normalized to exactly stars/copies")
	_check(int(out["chests"]) == 0, "negative chests clamped 0")
	_check(cards.size() == GameData.ALL_CARD_IDS.size(), "unknown ids not added")
	var out2: Dictionary = GameMeta.normalize_inventory({"chests": 4.8})
	_check(int(out2["chests"]) == 4, "chests 4.8 -> 4")
	_check(out2["cards"]["grunt"]["stars"] == 1, "missing cards default")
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


func _test_save_load_roundtrip() -> void:
	var p: String = _temp_path("roundtrip")
	var m := GameMeta.new(p)
	var towers: Array = ["arrow", "cannon", "frost", "tesla", "venom", "sniper"]
	var monsters: Array = ["grunt", "runner", "brute", "ram", "shield", "healer"]
	_check(m.set_deck(towers, monsters), "set valid deck")
	m.inventory["cards"]["arrow"]["stars"] = 2
	m.inventory["cards"]["arrow"]["copies"] = 4
	m.inventory["cards"]["grunt"]["stars"] = 3
	m.add_chests(2)
	m.set_tutorial_seen(true)
	m.set_muted(true)
	m.save_profile()
	_check(FileAccess.file_exists(p), "profile file written")
	var parsed: Dictionary = JSON.parse_string(_read_text(p))
	_check(int(parsed.get("version", 0)) == 2, "saved version 2")
	_check(parsed.has("inventory") and parsed.has("deck"), "saved inventory+deck keys")
	var m2 := GameMeta.new(p)
	_check(m2.get_stars("arrow") == 2 and m2.get_copies("arrow") == 4, "roundtrip arrow 2★/4")
	_check(m2.get_stars("grunt") == 3, "roundtrip grunt 3★")
	_check(m2.chests() == 2, "roundtrip chests 2")
	_check(m2.tutorial_seen == true and m2.muted == true, "roundtrip flags")
	_check(m2.get_deck() == {"tower_cards": towers, "monster_cards": monsters}, "roundtrip custom deck")
	_check(m2.get_stars("tesla") == 1 and m2.get_copies("tesla") == 0, "untouched cards stay default")
	# 改返回嘅 deck 唔會影響 meta
	var d: Dictionary = m2.get_deck()
	d["tower_cards"].append("vault")
	d["tower_cards"][0] = "vault"
	_check(m2.get_deck()["tower_cards"] == towers, "get_deck returns copies")


func _test_corrupted_and_bad_files() -> void:
	var p: String = _temp_path("corrupt")
	_write_text(p, "{ this is not json")
	var m := GameMeta.new(p)
	_check(m.get_stars("arrow") == 1 and m.chests() == 0, "corrupt json -> defaults")
	_check(m.get_deck()["tower_cards"] == GameData.DEFAULT_TOWER_DECK, "corrupt json deck default")
	_write_text(p, "[1, 2, 3]")
	m = GameMeta.new(p)
	_check(m.get_stars("arrow") == 1, "json array -> defaults")
	_write_text(p, "{\"inventory\": {\"cards\": {\"arrow\": {\"stars\": 99}}, \"chests\": \"7\"}, \"deck\": {\"tower_cards\": [\"arrow\"], \"monster_cards\": []}, \"tutorial_seen\": true, \"extra\": 123}")
	m = GameMeta.new(p)
	_check(m.get_stars("arrow") == 3, "partial inventory clamped stars 3")
	_check(m.chests() == 7, "partial inventory chests string parsed")
	_check(m.get_deck()["tower_cards"] == GameData.DEFAULT_TOWER_DECK, "bad deck in file -> default")
	_check(m.tutorial_seen == true and m.muted == false, "flags from partial file")
	m.save_profile()
	var parsed: Dictionary = JSON.parse_string(_read_text(p))
	_check(not parsed.has("extra"), "unknown keys dropped on save")
	# 寫入唔到（目錄路徑）唔會 crash
	var m2 := GameMeta.new("user://test_meta_dir_that_is_a_dir/profile.json")
	m2.save_profile()
	_check(true, "save to unwritable path doesn't crash")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_meta_dir_that_is_a_dir/profile.json"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_meta_dir_that_is_a_dir"))


func _test_chests_and_star_up() -> void:
	var p: String = _temp_path("chests")
	var m := GameMeta.new(p)
	_check(m.next_star_cost("arrow") == 10, "1★ next star cost 10")
	_check(not m.can_star_up("arrow"), "no copies -> cannot star up")
	_check(m.star_up("arrow") == false, "star_up fails with 0 copies")
	_check(m.get_stars("arrow") == 1, "stars unchanged after failed star_up")
	m.inventory["cards"]["arrow"]["copies"] = 9
	_check(not m.can_star_up("arrow"), "9 copies not enough")
	m.inventory["cards"]["arrow"]["copies"] = 10
	_check(m.can_star_up("arrow"), "10 copies can star up")
	_check(m.star_up("arrow") == true, "star_up 1->2 succeeds")
	_check(m.get_stars("arrow") == 2 and m.get_copies("arrow") == 0, "2★ with 0 copies left")
	_check(m.next_star_cost("arrow") == 20, "2★ next star cost 20")
	m.inventory["cards"]["arrow"]["copies"] = 25
	_check(m.star_up("arrow") == true, "star_up 2->3 succeeds")
	_check(m.get_stars("arrow") == 3 and m.get_copies("arrow") == 5, "3★ with 5 copies left")
	_check(m.next_star_cost("arrow") == -1, "3★ no next star")
	_check(not m.can_star_up("arrow"), "3★ cannot star up")
	m.inventory["cards"]["arrow"]["copies"] = 100
	_check(m.star_up("arrow") == false, "3★ star_up false even with copies")
	_check(m.get_copies("arrow") == 100, "copies untouched at max star")
	# 寫檔驗證（最後一次成功 star_up 時 copies=5；之後直接改 copies=100 冇 save）
	var m2 := GameMeta.new(p)
	_check(m2.get_stars("arrow") == 3 and m2.get_copies("arrow") == 5, "star_up persisted (stars=%d copies=%d)" % [m2.get_stars("arrow"), m2.get_copies("arrow")])
	# chests
	m2.add_chests(3)
	_check(m2.chests() == 3, "add_chests 3")
	m2.add_chests(2.9)
	_check(m2.chests() == 5, "add_chests floors 2.9 -> +2")
	m2.add_chests(-10)
	_check(m2.chests() == 0, "add_chests clamps at 0")
	_check(m2.award_chest() == GameData.CHESTS_PER_MATCH, "award_chest returns new total")
	var m3 := GameMeta.new(p)
	_check(m3.chests() == GameData.CHESTS_PER_MATCH, "award_chest saved")
	# card_entry 未知卡
	_check(m3.get_stars("unknown_card") == 1 and m3.get_copies("unknown_card") == 0, "unknown card defaults")
	_check(m3.card_entry("unknown_card").get("stars", 0) == 1, "card_entry creates entry")


func _test_chest_pool_and_open() -> void:
	var p: String = _temp_path("open")
	var m := GameMeta.new(p)
	_check(m.open_chest(Mulberry32.new(1)).is_empty(), "open with 0 chests -> []")
	_check(m.chests() == 0, "open with 0 chests doesn't go negative")
	_check(m.chest_pool().size() == GameData.ALL_CARD_IDS.size(), "fresh pool = all 32")
	# 將全部卡設 3★ 之前：先試 pool 排除 3★
	m.inventory["cards"]["arrow"]["stars"] = 3
	var pool: Array = m.chest_pool()
	_check(pool.size() == GameData.ALL_CARD_IDS.size() - 1 and not pool.has("arrow"), "pool excludes 3★ card")
	for id in GameData.ALL_CARD_IDS:
		m.inventory["cards"][id]["stars"] = 3
	_check(m.chest_pool().size() == GameData.ALL_CARD_IDS.size(), "all 3★ -> full pool fallback")
	# 重設做初始，用 Mulberry32(1) 開箱
	m.inventory = GameMeta.create_initial_inventory()
	m.inventory["chests"] = 2
	var reveals: Array = m.open_chest(Mulberry32.new(1))
	_check(reveals.size() == GameData.CARDS_PER_CHEST, "chest reveals 3 cards")
	_check(m.chests() == 1, "chest count decremented")
	_check(reveals[0]["card_id"] == "mossling", "rng(1) reveal 0 mossling (got %s)" % str(reveals[0].get("card_id", "")))
	_check(reveals[1]["card_id"] == "arrow", "rng(1) reveal 1 arrow (got %s)" % str(reveals[1].get("card_id", "")))
	_check(reveals[2]["card_id"] == "grunt", "rng(1) reveal 2 grunt (got %s)" % str(reveals[2].get("card_id", "")))
	_check(reveals[0]["copies"] == 1 and reveals[0]["stars"] == 1, "reveal 0 payload copies 1 stars 1")
	_check(m.get_copies("mossling") == 1 and m.get_copies("arrow") == 1 and m.get_copies("grunt") == 1, "copies added to inventory")
	_check(m.get_copies("cannon") == 0, "undrawn cards unchanged")
	# 再開：累積 copies
	m.inventory["cards"]["grunt"]["copies"] = 9
	var r2: Array = m.open_chest(Mulberry32.new(1))
	_check(m.get_copies("mossling") == 2 and m.get_copies("arrow") == 2, "second chest increments again")
	_check(m.get_copies("grunt") == 10 and m.get_stars("grunt") == 1, "copies reach 10 (no auto star-up)")
	_check(m.can_star_up("grunt"), "grunt ready to star up manually")
	_check(m.chests() == 0, "chests now 0")
	_check(m.open_chest(Mulberry32.new(1)).is_empty(), "empty again -> []")
	# 開箱結果有存檔
	var m2 := GameMeta.new(p)
	_check(m2.get_copies("mossling") == 2 and m2.get_copies("grunt") == 10, "open_chest persisted")
	# 3★ 卡唔會喺寶箱出現：除 shade 外全部 3★，pool = [shade]，開箱一定出 shade 並自動封頂
	var m3 := GameMeta.new(_temp_path("open3"))
	for id in GameData.ALL_CARD_IDS:
		m3.inventory["cards"][id]["stars"] = 3
	m3.inventory["cards"]["shade"]["stars"] = 1
	m3.inventory["cards"]["shade"]["copies"] = 0
	m3.inventory["chests"] = 1
	var r3: Array = m3.open_chest(Mulberry32.new(99))
	_check(r3.size() == 3, "pool of 1 still reveals 3")
	for e in r3:
		_check(e["card_id"] == "shade", "only under-max card drawn")
	_check(m3.get_copies("shade") == 3, "shade copies 3")


func _test_deck_setter() -> void:
	var p: String = _temp_path("deck")
	var m := GameMeta.new(p)
	var towers: Array = ["arrow", "cannon", "frost", "tesla", "venom", "sniper"]
	var monsters: Array = ["grunt", "runner", "brute", "ram", "shield", "healer"]
	_check(m.set_deck(towers, monsters) == true, "valid deck accepted")
	_check(m.get_deck()["tower_cards"] == towers, "deck stored")
	var m2 := GameMeta.new(p)
	_check(m2.get_deck()["monster_cards"] == monsters, "deck saved")
	_check(m2.set_deck(["arrow"], monsters) == false, "short deck rejected")
	_check(m2.get_deck()["tower_cards"] == towers, "rejected deck doesn't change stored")
	_check(m2.set_deck(["arrow", "arrow", "cannon", "frost", "tesla", "venom"], monsters) == false, "duplicate rejected")
	_check(m2.set_deck(["arrow", "cannon", "frost", "tesla", "venom", "nope"], monsters) == false, "unknown rejected")
	_check(m2.set_deck(towers, ["grunt", "runner", "brute", "ram", "shield", 3]) == false, "non-string rejected")
	_check(m2.get_deck() == {"tower_cards": towers, "monster_cards": monsters}, "deck intact after rejections")
	# 允許重排同一批卡
	var towers2: Array = ["sniper", "venom", "tesla", "frost", "cannon", "arrow"]
	_check(m2.set_deck(towers2, monsters) == true, "reordered deck accepted")
	_check(m2.get_deck()["tower_cards"] == towers2, "reordered deck stored")


func _test_settings_and_match_options() -> void:
	var p: String = _temp_path("opts")
	var m := GameMeta.new(p)
	m.set_tutorial_seen(true)
	_check(GameMeta.new(p).tutorial_seen == true, "tutorial_seen saved")
	m.set_muted(true)
	_check(GameMeta.new(p).muted == true, "muted saved")
	m.set_muted(false)
	_check(GameMeta.new(p).muted == false, "muted false saved")
	# 設兩張 3★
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
	# 升星複製數：木／銅 10,20；銀 8,16；金 6,12；鑽 4,8；塔沿用 10,20
	for id in ["swarm", "grunt", "runner", "mossling", "bat", "shield", "shade", "brute"]:
		_check(GameData.star_copy_cost(id, 2) == 10 and GameData.star_copy_cost(id, 3) == 20, "%s wood/bronze copy 10/20" % id)
	for id in ["bomber", "berserker", "healer", "ram"]:
		_check(GameData.star_copy_cost(id, 2) == 8 and GameData.star_copy_cost(id, 3) == 16, "%s silver copy 8/16" % id)
	for id in ["splitter", "gargoyle", "colossus", "warlord"]:
		_check(GameData.star_copy_cost(id, 2) == 6 and GameData.star_copy_cost(id, 3) == 12, "%s gold copy 6/12" % id)
	for id in ["assassin", "immortal", "dragon", "titan"]:
		_check(GameData.star_copy_cost(id, 2) == 4 and GameData.star_copy_cost(id, 3) == 8, "%s diamond copy 4/8" % id)
	_check(GameData.star_copy_cost("arrow", 2) == 10 and GameData.star_copy_cost("twin", 3) == 20, "tower copy 10/20")
	_check(GameData.star_copy_cost("grunt", 1) == -1 and GameData.star_copy_cost("grunt", 4) == -1, "invalid target star -> -1")
	# 怪獸升星流程（銀：8/16）
	var pm := GameMeta.new(_temp_path("monster_star"))
	_check(pm.next_star_cost("bomber") == 8, "bomber 1★ next cost 8")
	pm.inventory["cards"]["bomber"]["copies"] = 7
	_check(not pm.can_star_up("bomber"), "bomber 7 copies not enough")
	pm.inventory["cards"]["bomber"]["copies"] = 8
	_check(pm.star_up("bomber") == true and pm.get_stars("bomber") == 2 and pm.get_copies("bomber") == 0, "bomber 1->2★ at 8 copies")
	_check(pm.next_star_cost("bomber") == 16, "bomber 2★ next cost 16")
	pm.inventory["cards"]["bomber"]["copies"] = 16
	_check(pm.star_up("bomber") == true and pm.get_stars("bomber") == 3 and pm.get_copies("bomber") == 0, "bomber 2->3★ at 16 copies")
	_check(pm.next_star_cost("bomber") == -1, "bomber 3★ max")
	# 木怪 10/20
	pm.inventory["cards"]["mossling"]["copies"] = 9
	_check(not pm.can_star_up("mossling"), "mossling 9 copies not enough")
	pm.inventory["cards"]["mossling"]["copies"] = 10
	_check(pm.star_up("mossling") == true and pm.get_stars("mossling") == 2, "mossling 1->2★ at 10")
	pm.inventory["cards"]["mossling"]["copies"] = 20
	_check(pm.star_up("mossling") == true and pm.get_stars("mossling") == 3, "mossling 2->3★ at 20")
	# 舊 v1 存檔遷移：舊 12 怪保留星級／複製，新 8 怪由 1★ 開始，寫返 version 2
	var p: String = _temp_path("migrate_v1")
	var old_cards: Dictionary = {
		"arrow": {"stars": 2, "copies": 3},
		"grunt": {"stars": 3, "copies": 7},
		"shade": {"stars": 2, "copies": 5},
		"healer": {"stars": 2, "copies": 1},
		"splitter": {"stars": 3, "copies": 0},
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
	_check(mm.get_stars("grunt") == 3 and mm.get_copies("grunt") == 7, "migrate: old grunt keeps 3★/7")
	_check(mm.get_stars("shade") == 2 and mm.get_copies("shade") == 5, "migrate: old shade keeps 2★/5")
	_check(mm.get_stars("healer") == 2 and mm.get_copies("healer") == 1, "migrate: old healer keeps 2★/1")
	_check(mm.get_stars("splitter") == 3 and mm.get_copies("splitter") == 0, "migrate: old splitter keeps 3★")
	_check(mm.get_stars("arrow") == 2 and mm.get_copies("arrow") == 3, "migrate: tower keeps 2★/3")
	_check(mm.get_stars("runner") == 1 and mm.get_copies("runner") == 0, "migrate: unlisted old card defaults 1★")
	_check(mm.chests() == 2 and mm.tutorial_seen == true, "migrate: chests + flags kept")
	var new_ids: Array = ["swarm", "mossling", "bat", "gargoyle", "assassin", "immortal", "dragon", "titan"]
	for id in new_ids:
		_check(mm.get_stars(id) == 1 and mm.get_copies(id) == 0, "migrate: new monster %s starts 1★/0" % id)
	_check(mm.inventory["cards"].size() == GameData.ALL_CARD_IDS.size(), "migrate: inventory has all 32 cards")
	_check(mm.get_deck()["monster_cards"] == old_monsters, "migrate: old 6-monster deck kept")
	# 新怪可以放入牌組
	_check(mm.set_deck(GameData.DEFAULT_TOWER_DECK, ["swarm", "mossling", "bat", "gargoyle", "assassin", "titan"]) == true, "new monsters accepted in deck")
	# 寫返檔案係 version 2、全部卡齊
	mm.save_profile()
	var saved: Dictionary = JSON.parse_string(_read_text(p))
	_check(int(saved.get("version", 0)) == 2, "migrated save writes version 2")
	_check(saved["inventory"]["cards"].size() == 32, "migrated save has 32 cards")
	_check(int(saved["inventory"]["cards"]["grunt"]["stars"]) == 3 and int(saved["inventory"]["cards"]["grunt"]["copies"]) == 7, "migrated save keeps grunt")
	_check(int(saved["inventory"]["cards"]["titan"]["stars"]) == 1, "migrated save adds titan 1★")
	# 再次載入冇變
	var mm2 := GameMeta.new(p)
	_check(mm2.get_stars("grunt") == 3 and mm2.get_copies("grunt") == 7 and mm2.get_stars("titan") == 1, "migrated profile reloads")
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
