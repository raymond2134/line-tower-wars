extends SceneTree
## AI 決策單元測試：GameAI（scripts/ai.gd）。
## 執行：Godot --headless --path <project> -s res://tests/test_ai.gd


var _checks: int = 0
var _failures: Array = []


func _initialize() -> void:
	print("== test_ai ==")
	_test_target_helpers()
	_test_tier_limits()
	_test_pick_monster()
	_test_weakest_target()
	_test_guard_conditions()
	_test_normal_early_build()
	_test_defending_and_summons()
	_test_summon_lock_gate()
	_test_hard_targeting()
	_test_hard_counters()
	_test_easy_rules()
	_test_watcher_special()
	_test_dynamic_placement_interference()
	_test_type_aware_placement()
	_test_upgrade_branch()
	_test_upgrade_budget_guard()
	_test_fast_income_cadence()
	_test_take_cell()
	_test_determinism_and_apply()
	_test_talent_identity()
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


func _approx(a: float, b: float, eps: float = 1e-6) -> bool:
	return absf(a - b) <= eps


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
func _new_sim(seed_value: int = 7) -> Simulation:
	var s := Simulation.new()
	s.start_match(seed_value, {"randomize_human_deck": true})
	return s


func _setup_ai(s: Simulation, player_index: int, gold: int = 150) -> Simulation.PlayerState:
	var p: Simulation.PlayerState = s.state.players[player_index]
	p.tower_cards = GameData.DEFAULT_TOWER_DECK.duplicate()
	p.monster_cards = GameData.DEFAULT_MONSTER_DECK.duplicate()
	p.monster_levels = {}
	for t in p.monster_cards:
		p.monster_levels[t] = 1
	p.tower_stars = {}
	for id in GameData.TOWER_ORDER:
		p.tower_stars[id] = 1
	p.monster_stars = {}
	for id in GameData.MONSTER_ORDER:
		p.monster_stars[id] = 1
	p.gold = gold
	p.aggression = 1.0
	return p


func _place(s: Simulation, player_index: int, tower_type: String, col: int, row: int) -> bool:
	var p: Simulation.PlayerState = s.state.players[player_index]
	if not p.tower_cards.has(tower_type):
		p.tower_cards.append(tower_type)
	p.gold = maxi(int(p.gold), 100000)
	var r: Dictionary = s.apply_action(p.id, {"kind": "build", "tower_type": tower_type, "col": col, "row": row})
	s.drain_events()
	if r.get("ok", false):
		p.gold = 0
	return bool(r.get("ok", false))


func _kinds(actions: Array) -> Array:
	var out: Array = []
	for a in actions:
		out.append(str(a.get("kind", "")))
	return out


func _count_kind(actions: Array, kind: String) -> int:
	var n: int = 0
	for a in actions:
		if str(a.get("kind", "")) == kind:
			n += 1
	return n


func _path_has_cell(path: Array, cell: Vector2i) -> bool:
	for c in path:
		if c == cell:
			return true
	return false


func _cell_near_path(path: Array, cell: Vector2i, range_f: float) -> bool:
	var r2: float = range_f * range_f + 1e-6
	for pcell in path:
		var pc: Vector2i = pcell
		var dx: int = cell.x - pc.x
		var dy: int = cell.y - pc.y
		if float(dx * dx + dy * dy) <= r2:
			return true
	return false


func _tower_effective_range(tower_type: String) -> float:
	var td: Dictionary = GameData.TOWERS[tower_type]
	var r: float = float(td.get("range", 0.0))
	if td.has("buff"):
		r = maxf(r, float(td["buff"].get("radius", 0.0)))
	return maxf(r, 2.0)


func _path_coverage(path: Array, cell: Vector2i, range_f: float) -> int:
	var r2: float = range_f * range_f + 1e-6
	var n: int = 0
	for pcell in path:
		var pc: Vector2i = pcell
		var dx: int = cell.x - pc.x
		var dy: int = cell.y - pc.y
		if float(dx * dx + dy * dy) <= r2:
			n += 1
	return n


func _fresh_plan_ctx(difficulty: String = "normal") -> Dictionary:
	return {"budget": 1000, "spent": 0, "used": {}, "difficulty": difficulty, "plan_ready": false}


# ---------------------------------------------------------------------------
# 純函數
# ---------------------------------------------------------------------------
func _test_target_helpers() -> void:
	_check(GameAI.target_towers_for("easy", 0.0) == 4, "easy target 4 at t=0")
	_check(GameAI.target_towers_for("easy", 9999.0) == 4, "easy target flat 4")
	_check(GameAI.target_towers_for("normal", 0.0) == 5, "normal 5 at t=0")
	_check(GameAI.target_towers_for("normal", 59.9) == 5, "normal 5 at 59.9")
	_check(GameAI.target_towers_for("normal", 60.0) == 6, "normal 6 at 60")
	_check(GameAI.target_towers_for("normal", 10000.0) == 14, "normal cap 14")
	_check(GameAI.target_towers_for("hard", 0.0) == 7, "hard 7 at t=0")
	_check(GameAI.target_towers_for("hard", 45.0) == 8, "hard 8 at 45")
	_check(GameAI.target_towers_for("hard", 10000.0) == 20, "hard cap 20")


func _test_tier_limits() -> void:
	_check(GameAI.allowed_tiers("easy", 1) == ["wood", "bronze"], "easy tick 1 wood+bronze")
	_check(GameAI.allowed_tiers("easy", 8) == ["wood", "bronze", "silver"], "easy tick 8 adds silver")
	_check(GameAI.allowed_tiers("normal", 0) == ["wood", "bronze", "silver", "gold"], "normal up to gold")
	_check(GameAI.allowed_tiers("normal", 500) == ["wood", "bronze", "silver", "gold"], "normal never diamond")
	_check(GameAI.allowed_tiers("hard", 0) == ["wood", "bronze", "silver", "gold", "diamond"], "hard all tiers")
	# 總價 = unit_cost × count
	_check(GameData.monster_unit_cost("grunt") == 5 and GameData.monster_count("grunt") == 10, "grunt 5×10")
	_check(GameData.monster_total_cost("grunt") == 50, "grunt total 50")
	_check(GameData.monster_count("swarm") == 12 and GameData.monster_total_cost("swarm") == 36, "swarm 3×12=36")
	_check(GameData.monster_total_cost("titan") == 160 and GameData.monster_count("titan") == 1, "titan 160×1")
	# easy 唔會出金／鑽
	_check(GameAI.pick_monster("easy", ["gargoyle"], 500, 1) == "", "easy excludes gold")
	_check(GameAI.pick_monster("easy", ["gargoyle"], 500, 8) == "", "easy tick 8 still no gold")
	_check(GameAI.pick_monster("easy", ["assassin"], 500, 0) == "", "easy excludes diamond")
	# normal 唔會出鑽；hard 可以
	_check(GameAI.pick_monster("normal", ["assassin", "grunt"], 500, 0) == "grunt", "normal excludes diamond")
	_check(GameAI.pick_monster("hard", ["assassin", "grunt"], 500, 0) == "assassin", "hard allows diamond")


func _test_pick_monster() -> void:
	# 總價：brute 16×3=48、runner 8×6=48、grunt 5×10=50、shade 15×4=60
	# 排序（同價按字母）：brute 48, runner 48, grunt 50, shade 60
	var deck: Array = ["grunt", "runner", "brute", "shade"]
	_check(GameAI.pick_monster("easy", deck, 0, 0) == "", "no affordable monster -> empty")
	_check(GameAI.pick_monster("easy", deck, 47, 0) == "", "47 gold cannot afford cheapest (48)")
	_check(GameAI.pick_monster("easy", deck, 48, 0) == "brute", "easy cheapest brute at 48 gold")
	_check(GameAI.pick_monster("easy", deck, 100, 3) == "brute", "easy always cheapest")
	_check(GameAI.pick_monster("easy", [], 100, 0) == "", "empty deck -> empty")
	_check(GameAI.pick_monster("normal", deck, 50, 0) == "brute", "normal tick0 -> sorted[0]")
	_check(GameAI.pick_monster("normal", deck, 50, 1) == "runner", "normal tick1 -> sorted[1]")
	_check(GameAI.pick_monster("normal", deck, 50, 2) == "grunt", "normal tick2 -> sorted[2]")
	_check(GameAI.pick_monster("normal", deck, 60, 3) == "shade", "normal tick3 -> sorted[3]")
	_check(GameAI.pick_monster("normal", deck, 60, 4) == "brute", "normal tick4 wraps")
	_check(GameAI.pick_monster("normal", deck, 48, 1) == "runner", "normal tick1 affordable [brute,runner] -> runner")
	_check(GameAI.pick_monster("normal", deck, 48, 2) == "brute", "normal tick2 affordable [brute,runner] -> brute")
	_check(GameAI.pick_monster("hard", deck, 60, 0) == "runner", "hard tick0 -> sorted[1]")
	_check(GameAI.pick_monster("hard", deck, 60, 2) == "shade", "hard tick2 -> sorted[3]")
	_check(GameAI.pick_monster("hard", deck, 60, 3) == "brute", "hard tick3 wraps")
	_check(GameAI.pick_monster("hard", deck, 60, 4) == "runner", "hard tick4 wraps")
	# 金唔夠買較貴嘅，只有平嘅可揀
	var cheap_deck: Array = ["grunt", "ram"]
	_check(GameAI.pick_monster("hard", cheap_deck, 60, 0) == "grunt", "hard only affordable grunt (ram 84)")
	_check(GameAI.pick_monster("normal", cheap_deck, 49, 0) == "", "49 gold cannot afford grunt 50")


func _test_weakest_target() -> void:
	var s := _new_sim(11)
	var ps: Array = s.state.players
	# index: 0 crimson, 1 azure, 2 verdant, 3 amber
	ps[0].hp = 50.0
	ps[1].hp = 60.0
	ps[2].hp = 20.0
	ps[3].hp = 10.0
	_check(GameAI.weakest_target(ps, "azure", "crimson") == "amber", "weakest ignores self")
	ps[3].alive = false
	_check(GameAI.weakest_target(ps, "azure", "crimson") == "verdant", "dead player skipped")
	# tie: verdant 20, crimson 20
	ps[0].hp = 20.0
	_check(GameAI.weakest_target(ps, "azure", "verdant") == "verdant", "tie -> fallback")
	_check(GameAI.weakest_target(ps, "azure", "crimson") == "crimson", "tie -> fallback crimson")
	_check(GameAI.weakest_target(ps, "azure", "amber") == "crimson", "tie fallback not in tied -> first tied")
	ps[0].alive = false
	ps[2].alive = false
	_check(GameAI.weakest_target(ps, "azure", "crimson") == "", "no other alive -> empty")
	# all alive again
	for p in ps:
		p.alive = true
		p.hp = 60.0
	ps[2].hp = 1.0
	_check(GameAI.weakest_target(ps, "verdant", "amber") == "amber", "tied lowest excluding self: fallback amber chosen")
	_check(GameAI.weakest_target(ps, "verdant", "verdant") == "crimson", "fallback not in tied -> first tied crimson")


func _test_guard_conditions() -> void:
	var s := _new_sim(12)
	_setup_ai(s, 1, 500)
	_check(GameAI.decide(s, "nobody", "normal").is_empty(), "unknown player -> []")
	s.state.players[1].alive = false
	_check(GameAI.decide(s, "azure", "normal").is_empty(), "dead player -> []")
	s.state.players[1].alive = true
	s.state.status = "ended"
	_check(GameAI.decide(s, "azure", "normal").is_empty(), "ended match -> []")


# ---------------------------------------------------------------------------
# 建築
# ---------------------------------------------------------------------------
func _test_normal_early_build() -> void:
	var s := _new_sim(7)
	var p := _setup_ai(s, 1, 150)
	var initial_len: int = s.path_length(1)
	var initial_path: Array = s.trace_path(1)
	var actions: Array = GameAI.decide(s, "azure", "normal")
	_check(actions.size() == 2, "normal 150 gold builds 2 (got %d)" % actions.size())
	if actions.size() == 2:
		_check(actions[0].get("kind", "") == "build" and actions[0].get("tower_type", "") == "arrow", "normal 1st build arrow")
		_check(actions[1].get("kind", "") == "build" and actions[1].get("tower_type", "") == "cannon", "normal 2nd build cannon")
		var c0 := Vector2i(int(actions[0].get("col", -1)), int(actions[0].get("row", -1)))
		var c1 := Vector2i(int(actions[1].get("col", -1)), int(actions[1].get("row", -1)))
		_check(c0 != c1, "normal two builds pick different cells")
		_check(_path_has_cell(initial_path, c0), "normal 1st tower placed on walking route (got %s)" % str(c0))
		_check(GameData.is_no_build(c0.x, c0.y) == false, "normal 1st tower buildable cell (got %s)" % str(c0))
		_check(s.can_place(s.state.lanes[1], "azure", c1.x, c1.y).get("ok", false), "normal 2nd tower cell legal (got %s)" % str(c1))
	# 套用後成功，而且路線被干預（拉長）
	var cur_path: Array = initial_path
	var near_ok: bool = true
	var on_path_count: int = 0
	for a in actions:
		var cell := Vector2i(int(a.get("col", -1)), int(a.get("row", -1)))
		if _path_has_cell(cur_path, cell):
			on_path_count += 1
		if not _cell_near_path(cur_path, cell, _tower_effective_range(str(a.get("tower_type", "")))):
			near_ok = false
		var r: Dictionary = s.apply_action("azure", a)
		_check(r.get("ok", false), "apply normal build ok: %s" % str(r))
		cur_path = s.trace_path(1)
	s.drain_events()
	_check(near_ok, "normal all early towers near walking route")
	_check(on_path_count >= 2, "normal early towers directly interfere with route (%d on path)" % on_path_count)
	_check(s.path_length(1) > initial_len, "normal builds lengthen monster route (%d -> %d)" % [initial_len, s.path_length(1)])
	_check(s.state.towers.size() == 2 and p.gold == 150 - 40 - 75, "normal spent 115 (gold=%d)" % p.gold)
	_check(_count_kind(actions, "summon") == 0 and _count_kind(actions, "upgrade") == 0, "normal t=0 no summons/upgrades")
	# 冇攻擊塔既有塔（全部支援塔）會用返原牌組
	var s2 := _new_sim(8)
	var p2 := _setup_ai(s2, 1, 150)
	p2.tower_cards = ["amplifier", "vault", "armorBreaker", "watcher", "arrow", "cannon"]
	var a2: Array = GameAI.decide(s2, "azure", "normal")
	_check(a2.size() >= 1 and a2[0].get("kind", "") == "build" and a2[0].get("tower_type", "") == "watcher", "support towers skipped -> attacking deck (got %s)" % str(a2))


func _test_defending_and_summons() -> void:
	var s := _new_sim(20)
	var p := _setup_ai(s, 1, 1000)
	s.state.next_income_at = s.state.t + 1.0
	var actions: Array = GameAI.decide(s, "azure", "normal")
	_check(_count_kind(actions, "build") == 5, "normal builds 5 at t=0 (got %d)" % actions.size())
	_check(_count_kind(actions, "summon") == 0, "defending -> no summons")
	_check(_count_kind(actions, "upgradeMonster") == 0, "defending -> no monster upgrade")
	for a in actions:
		_check(a.get("kind", "") == "build", "only builds while defending")
		if a.get("kind", "") == "build":
			var cp: Dictionary = s.can_place(s.state.lanes[1], "azure", int(a.get("col", -1)), int(a.get("row", -1)))
			_check(cp.get("ok", false), "planned cell buildable %s" % str(cp))
	for a in actions:
		_check(s.apply_action("azure", a).get("ok", false), "apply defending build")
	s.drain_events()
	_check(s.state.towers.size() == 5, "5 towers placed")
	# 起夠 5 座之後：burst + 招怪
	p.gold = 200
	p.aggression = 1.0
	s.state.t = GameData.SUMMON_LOCK
	s.state.next_income_at = s.state.t + 1.0
	s.state.tick = 0
	var a3: Array = GameAI.decide(s, "azure", "normal")
	_check(_count_kind(a3, "build") == 0, "target reached -> no more builds")
	_check(_count_kind(a3, "summon") == 2, "not defending + burst -> 2 summons (got %d)" % _count_kind(a3, "summon"))
	_check(_count_kind(a3, "upgrade") == 0, "tower upgrade cost > 60 never chosen")
	_check(_count_kind(a3, "upgradeMonster") == 1, "gold 200 > 80 -> monster upgrade")
	var total_cost: int = 0
	for a in a3:
		if a.get("kind", "") == "summon":
			_check(not a.has("target"), "normal summon has no target key")
			_check(p.monster_cards.has(a.get("monster_type", "")), "normal summon type in deck")
			total_cost += GameData.monster_total_cost(str(a["monster_type"]))
	_check(total_cost <= 100, "normal summons within 50%% share (cost=%d)" % total_cost)
	_check(total_cost == 98, "normal summons runner 48 + grunt 50 = 98 (cost=%d)" % total_cost)
	# 套用：全部要成功（正常情況），睇吓有冇因為估錯金而失敗
	var fails: int = 0
	for a in a3:
		var r: Dictionary = s.apply_action("azure", a)
		if not r.get("ok", false):
			fails += 1
	_check(fails == 0, "all normal post-build actions succeed (fails=%d)" % fails)
	_check(p.gold == 200 - 98 - 75, "gold after 2 summons + grunt lv2 (gold=%d)" % p.gold)
	# 冇 burst（仲差 10 秒）就唔招怪
	p.gold = 200
	s.state.next_income_at = s.state.t + 10.0
	var a4: Array = GameAI.decide(s, "azure", "normal")
	_check(_count_kind(a4, "summon") == 0, "not burst -> no summons")
	_check(_count_kind(a4, "upgradeMonster") == 1, "not burst still upgradeMonster if gold>80")
	# 只有 4 座塔（< 5）就算 burst 都唔招
	var s2 := _new_sim(21)
	var p2 := _setup_ai(s2, 1, 1000)
	for i in range(4):
		_check(_place(s2, 1, "arrow", 3 + i, 0), "place arrow %d" % i)
	p2.gold = 500
	p2.tower_cards = ["amplifier", "amplifier", "amplifier", "amplifier", "amplifier", "amplifier"]
	s2.state.next_income_at = s2.state.t + 1.0
	var a5: Array = GameAI.decide(s2, "azure", "normal")
	_check(_count_kind(a5, "summon") == 0 and _count_kind(a5, "upgradeMonster") == 0, "4 towers (<5) defending -> no summons/upgrade")


func _test_summon_lock_gate() -> void:
	# 開局 50 秒前 AI 唔派怪（但仍然可以升局內等級）
	var s := _new_sim(97)
	var p := _setup_ai(s, 1, 300)
	for i in range(5):
		_check(_place(s, 1, "arrow", 3 + i, 0), "place lock-test arrow %d" % i)
	p.gold = 300
	p.aggression = 1.0
	s.state.tick = 0
	s.state.next_income_at = s.state.t + 1.0
	var a0: Array = GameAI.decide(s, "azure", "normal")
	_check(_count_kind(a0, "summon") == 0, "AI no summon at t=0 (lock)")
	_check(_count_kind(a0, "upgradeMonster") == 1, "AI still upgrades monster during lock")
	# 49.9 秒：仲鎖住
	s.state.t = float(GameData.SUMMON_LOCK) - 0.1
	s.state.next_income_at = s.state.t + 1.0
	var a1: Array = GameAI.decide(s, "azure", "normal")
	_check(_count_kind(a1, "summon") == 0, "AI no summon at 49.9s")
	# 試 apply 一個 summon 都會俾 sim 拒絕
	var r_bad: Dictionary = s.apply_action("azure", {"kind": "summon", "monster_type": "grunt"})
	_check(not r_bad.get("ok", true) and r_bad.get("reason", "") == "summonLocked", "apply summon before 50s -> summonLocked")
	s.drain_events()
	# 剛好 50 秒：解鎖，AI 派怪兼全部 apply 成功
	s.state.t = float(GameData.SUMMON_LOCK)
	s.state.tick = 0
	s.state.next_income_at = s.state.t + 1.0
	var a2: Array = GameAI.decide(s, "azure", "normal")
	_check(_count_kind(a2, "summon") > 0, "AI summons at exactly 50s (got %s)" % str(_kinds(a2)))
	var fails: int = 0
	for a in a2:
		if not s.apply_action("azure", a).get("ok", false):
			fails += 1
	s.drain_events()
	_check(fails == 0, "AI post-unlock actions all apply (fails=%d)" % fails)
	# easy 同 hard 都一樣受 50 秒鎖限制
	var se := _new_sim(98)
	var pe := _setup_ai(se, 3, 500)
	for i in range(4):
		_check(_place(se, 3, "arrow", 3 + i, 0), "place easy lock-test arrow %d" % i)
	pe.gold = 500
	pe.aggression = 1.0
	se.state.next_income_at = se.state.t + 100.0
	_check(_count_kind(GameAI.decide(se, "amber", "easy"), "summon") == 0, "easy AI no summon at t=0")
	se.state.t = float(GameData.SUMMON_LOCK)
	se.state.next_income_at = se.state.t + 100.0
	_check(_count_kind(GameAI.decide(se, "amber", "easy"), "summon") > 0, "easy AI summons after 50s")
	var sh := _new_sim(99)
	var ph := _setup_ai(sh, 2, 500)
	for i in range(8):
		_check(_place(sh, 2, "arrow", 3 + i, 0), "place hard lock-test arrow %d" % i)
	ph.gold = 500
	ph.aggression = 1.0
	sh.state.next_income_at = sh.state.t + 1.0
	_check(_count_kind(GameAI.decide(sh, "verdant", "hard"), "summon") == 0, "hard AI no summon at t=0")
	sh.state.t = float(GameData.SUMMON_LOCK)
	sh.state.next_income_at = sh.state.t + 1.0
	_check(_count_kind(GameAI.decide(sh, "verdant", "hard"), "summon") > 0, "hard AI summons after 50s")
	# 加時（>= time_limit）AI 唔做任何操作：唔派怪、唔起塔、唔升級、唔拆塔、唔升怪
	sh.state.t = float(sh.state.time_limit) - 0.1
	sh.state.next_income_at = sh.state.t + 0.1
	_check(GameAI.decide(sh, "verdant", "hard").size() > 0, "hard AI acts just before regulation end")
	sh.state.t = float(sh.state.time_limit)
	sh.state.next_income_at = sh.state.t + 0.1
	var a_ot: Array = GameAI.decide(sh, "verdant", "hard")
	_check(a_ot.is_empty(), "AI takes no actions in overtime (got %s)" % str(_kinds(a_ot)))
	# 直接 apply 所有操作種類都會被 sim 拒絕：overtime
	var ot_type: String = str(ph.monster_cards[0])
	var ot_tower = null
	for tw in sh.state.towers:
		if tw.owner == "verdant":
			ot_tower = tw
			break
	_check(ot_tower != null, "hard AI has a tower before overtime")
	var ot_tid: int = int(ot_tower.id) if ot_tower != null else -1
	var ot_mlv: int = int(ph.monster_levels.get(ot_type, 1))
	var ot_gold: int = int(ph.gold)
	var ot_towers: int = sh.state.towers.size()
	var actions_ot: Array = [
		{"kind": "summon", "monster_type": ot_type},
		{"kind": "build", "tower_type": "arrow", "col": 20, "row": 0},
		{"kind": "upgrade", "tower_id": ot_tid},
		{"kind": "sell", "tower_id": ot_tid},
		{"kind": "upgradeMonster", "monster_type": ot_type},
	]
	for act in actions_ot:
		var r_ot: Dictionary = sh.apply_action("verdant", act)
		sh.drain_events()
		_check(not r_ot.get("ok", true) and r_ot.get("reason", "") == "overtime", "apply %s in overtime -> overtime (got %s)" % [str(act.get("kind", "")), str(r_ot)])
	_check(int(ph.gold) == ot_gold and sh.state.towers.size() == ot_towers and int(ph.monster_levels.get(ot_type, 1)) == ot_mlv, "overtime rejects leave AI state unchanged")


func _test_hard_targeting() -> void:
	var s := _new_sim(30)
	_setup_ai(s, 2, 1000)
	var ps: Array = s.state.players
	ps[0].hp = 50.0
	ps[1].hp = 50.0
	ps[2].hp = 60.0
	ps[3].hp = 10.0
	for i in range(8):
		_check(_place(s, 2, "arrow", 3 + i, 0), "place verdant arrow %d" % i)
	# gold 500 for summons etc. (place reset gold to 0)
	var p: Simulation.PlayerState = ps[2]
	p.gold = 500
	p.aggression = 1.0
	s.state.t = GameData.SUMMON_LOCK
	s.state.next_income_at = s.state.t + 1.0
	s.state.tick = 0
	var actions: Array = GameAI.decide(s, "verdant", "hard")
	var summons: int = _count_kind(actions, "summon")
	_check(summons > 0, "hard summons when not defending + burst")
	_check(summons == 4, "hard 230 summon gold -> 4 summons (got %d)" % summons)
	for a in actions:
		if a.get("kind", "") == "summon":
			_check(a.get("target", "") == "amber", "hard targets weakest (amber), got %s" % str(a.get("target", "")))
	# 招怪 230 + 怪升級 75 之後剩 195 > 120：用剩金比較升級性價比，箭塔 Lv1→3 贏過起新塔。
	_check(_count_kind(actions, "upgrade") == 1, "gold left 195 > 120 -> tower upgrade (got %s)" % str(actions))
	_check(_count_kind(actions, "upgradeMonster") == 1, "hard gold left > 80 -> monster upgrade")
	# 平手：用 fallback（下一個順時針存活玩家）
	ps[3].hp = 20.0
	ps[0].hp = 20.0
	ps[1].hp = 20.0
	# weakest among others = crimson/amber tied 20; fallback = next alive after verdant = amber
	p.gold = 500
	s.state.next_income_at = s.state.t + 1.0
	s.state.tick = 0
	var a2: Array = GameAI.decide(s, "verdant", "hard")
	for a in a2:
		if a.get("kind", "") == "summon":
			_check(a.get("target", "") == "amber", "hard tie -> fallback amber (got %s)" % str(a.get("target", "")))
	# 最弱已死：揀下一個
	ps[3].alive = false
	ps[0].hp = 20.0
	ps[1].hp = 30.0
	p.gold = 500
	s.state.next_income_at = s.state.t + 1.0
	s.state.tick = 0
	var a3: Array = GameAI.decide(s, "verdant", "hard")
	for a in a3:
		if a.get("kind", "") == "summon":
			_check(a.get("target", "") == "crimson", "hard skips dead amber -> crimson (got %s)" % str(a.get("target", "")))
	_check(_count_kind(a3, "summon") > 0, "hard still summons with one dead")


func _test_hard_counters() -> void:
	# 4 座砲塔（0 對空、4 範圍）作為目標
	var s := _new_sim(90)
	_setup_ai(s, 2, 0)
	for i in range(4):
		_check(_place(s, 3, "cannon", 3 + i, 0), "place amber cannon %d" % i)
	var amber: Simulation.PlayerState = s.state.players[3]
	var verdant: Simulation.PlayerState = s.state.players[2]
	verdant.monster_cards = ["grunt", "swarm", "bat", "ram", "splitter"]
	var ctx: Dictionary = {"target": amber, "state": s.state}
	_check(GameAI.target_anti_air_count(s.state, amber) == 0, "amber 4 cannons -> 0 anti-air")
	_check(GameAI.target_tower_count(s.state, amber) == 4, "amber 4 towers")
	_check(GameAI.target_aoe_count(s.state, amber) == 4, "amber 4 aoe towers")
	# 少對空 + even tick → 出飛行（bat）
	_check(GameAI.pick_monster("hard", verdant.monster_cards, 500, 0, ctx) == "bat", "no anti-air -> flying bat")
	# odd tick、4 塔 < 6 → 唔係拆塔；tick 3 %3=0 → fallback sorted[4]=splitter
	_check(GameAI.pick_monster("hard", verdant.monster_cards, 500, 3, ctx) == "splitter", "no counter tick 3 -> fallback splitter")
	# 目標多塔（6 座）→ odd tick 出拆塔（ram）
	var s_siege := _new_sim(91)
	_setup_ai(s_siege, 2, 0)
	for i in range(4):
		_check(_place(s_siege, 3, "cannon", 3 + i, 0), "siege target cannon %d" % i)
	_check(_place(s_siege, 3, "arrow", 3, 1), "siege target arrow 1")
	_check(_place(s_siege, 3, "arrow", 3, 2), "siege target arrow 2")
	var amber2: Simulation.PlayerState = s_siege.state.players[3]
	var verdant2: Simulation.PlayerState = s_siege.state.players[2]
	verdant2.monster_cards = ["grunt", "swarm", "bat", "ram", "splitter"]
	var ctx2: Dictionary = {"target": amber2, "state": s_siege.state}
	_check(GameAI.target_tower_count(s_siege.state, amber2) == 6, "siege target 6 towers")
	_check(GameAI.pick_monster("hard", verdant2.monster_cards, 500, 1, ctx2) == "ram", "6 towers -> siege ram")
	_check(GameAI.pick_monster("hard", verdant2.monster_cards, 500, 0, ctx2) == "grunt", "6 towers even tick no counter -> fallback grunt")
	# 多單體（4 箭塔、0 範圍）→ tick%3==2 出蟲群
	var s_swarm := _new_sim(92)
	_setup_ai(s_swarm, 2, 0)
	for i in range(4):
		_check(_place(s_swarm, 3, "arrow", 3 + i, 0), "place amber arrow %d" % i)
	var amber3: Simulation.PlayerState = s_swarm.state.players[3]
	var verdant3: Simulation.PlayerState = s_swarm.state.players[2]
	verdant3.monster_cards = ["grunt", "swarm", "ram", "splitter"]
	var ctx3: Dictionary = {"target": amber3, "state": s_swarm.state}
	_check(GameAI.target_aoe_count(s_swarm.state, amber3) == 0, "4 arrows -> 0 aoe")
	_check(GameAI.pick_monster("hard", verdant3.monster_cards, 500, 2, ctx3) == "swarm", "single-target defence -> swarm")
	# 冇蟲群卡就用分裂體
	var s_split := _new_sim(93)
	_setup_ai(s_split, 2, 0)
	for i in range(4):
		_check(_place(s_split, 3, "arrow", 3 + i, 0), "place amber arrow %d" % i)
	var verdant4: Simulation.PlayerState = s_split.state.players[2]
	verdant4.monster_cards = ["grunt", "splitter"]
	_check(GameAI.pick_monster("hard", verdant4.monster_cards, 500, 2, {"target": s_split.state.players[3], "state": s_split.state}) == "splitter", "no swarm card -> splitter")
	# 多範圍（4 砲塔）→ 唔會揀蟲群（並冇飛行卡）
	var s_aoe := _new_sim(94)
	_setup_ai(s_aoe, 2, 0)
	for i in range(4):
		_check(_place(s_aoe, 3, "cannon", 3 + i, 0), "place amber cannon %d" % i)
	var verdant5: Simulation.PlayerState = s_aoe.state.players[2]
	verdant5.monster_cards = ["grunt", "swarm", "ram", "splitter"]
	var ctx5: Dictionary = {"target": s_aoe.state.players[3], "state": s_aoe.state}
	_check(GameAI.pick_monster("hard", verdant5.monster_cards, 500, 2, ctx5) == "splitter", "aoe defence -> no swarm counter (fallback splitter)")


func _test_easy_rules() -> void:
	var s := _new_sim(40)
	var p := _setup_ai(s, 3, 1000)
	p.aggression = 1.0
	var initial_len: int = s.path_length(3)
	var actions: Array = GameAI.decide(s, "amber", "easy")
	_check(_count_kind(actions, "build") == 4, "easy builds 4 towers (got %d)" % actions.size())
	var expected_types: Array = ["arrow", "cannon", "frost", "watcher"]
	var seen_cells: Dictionary = {}
	var cur_path: Array = s.trace_path(3)
	var near_ok: bool = true
	for i in range(mini(actions.size(), 4)):
		var a: Dictionary = actions[i]
		_check(a.get("kind", "") == "build", "easy action %d is build" % i)
		_check(a.get("tower_type", "") == expected_types[i], "easy build %d type %s (got %s)" % [i, expected_types[i], str(a.get("tower_type", ""))])
		var cell := Vector2i(int(a.get("col", -1)), int(a.get("row", -1)))
		_check(not GameData.is_no_build(cell.x, cell.y), "easy build %d cell not no-build (got %s)" % [i, str(cell)])
		_check(not seen_cells.has(cell), "easy build %d cell unique (got %s)" % [i, str(cell)])
		seen_cells[cell] = true
		_check(s.can_place(s.state.lanes[3], "amber", cell.x, cell.y).get("ok", false), "easy build %d cell legal (got %s)" % [i, str(cell)])
		if not _cell_near_path(cur_path, cell, _tower_effective_range(str(a.get("tower_type", "")))):
			near_ok = false
		_check(s.apply_action("amber", a).get("ok", false), "apply easy build")
		cur_path = s.trace_path(3)
	s.drain_events()
	_check(near_ok, "easy towers near walking route")
	_check(s.path_length(3) > initial_len, "easy towers still interfere with route (%d -> %d)" % [initial_len, s.path_length(3)])
	_check(_count_kind(actions, "summon") == 0, "easy defending (0<3) -> no summon")
	# 4 座塔之後 easy 唔防守、永遠 burst、只出最便宜、上限 4 隻、冇 target、唔升級
	p.gold = 1000
	s.state.t = GameData.SUMMON_LOCK
	s.state.next_income_at = s.state.t + 100.0
	s.state.tick = 0
	var a2: Array = GameAI.decide(s, "amber", "easy")
	_check(_count_kind(a2, "build") == 0, "easy target reached -> no build")
	_check(_count_kind(a2, "summon") == 4, "easy call cap 4 (got %d)" % _count_kind(a2, "summon"))
	_check(_count_kind(a2, "upgrade") == 0 and _count_kind(a2, "upgradeMonster") == 0, "easy never upgrades")
	var cost_sum: int = 0
	for a in a2:
		if a.get("kind", "") == "summon":
			_check(a.get("monster_type", "") == "mossling", "easy always cheapest mossling (got %s)" % str(a.get("monster_type", "")))
			_check(not a.has("target"), "easy summon has no target key")
			cost_sum += GameData.monster_total_cost(str(a["monster_type"]))
	_check(cost_sum == 180, "easy 4 mossling cost 180 (got %d)" % cost_sum)
	# easy 唔會特別起 watcher（牌組冇 watcher 時）
	var s2 := _new_sim(41)
	var p2 := _setup_ai(s2, 3, 1000)
	p2.tower_cards = ["arrow", "cannon", "frost", "tesla", "venom", "sniper"]
	s2.state.tick = 5
	var a3: Array = GameAI.decide(s2, "amber", "easy")
	for a in a3:
		_check(a.get("tower_type", "") != "watcher", "easy no watcher special")
	_check(_count_kind(a3, "build") == 4, "easy builds 4")


func _test_watcher_special() -> void:
	var s := _new_sim(50)
	var p := _setup_ai(s, 1, 100)
	p.aggression = 1.0
	s.state.tick = 0
	var a0: Array = GameAI.decide(s, "azure", "normal")
	_check(a0.size() >= 1 and a0[0].get("tower_type", "") == "arrow", "tick 0 normal no watcher special")
	s.state.tick = 2
	var a1: Array = GameAI.decide(s, "azure", "normal")
	_check(a1.size() == 1, "watcher special only action with 100 gold (got %s)" % str(a1))
	if a1.size() == 1:
		_check(a1[0].get("kind", "") == "build" and a1[0].get("tower_type", "") == "watcher", "watcher built at tick>=2")
		var wc := Vector2i(int(a1[0].get("col", -1)), int(a1[0].get("row", -1)))
		_check(not GameData.is_no_build(wc.x, wc.y), "watcher cell buildable (got %s)" % str(wc))
		_check(s.can_place(s.state.lanes[1], "azure", wc.x, wc.y).get("ok", false), "watcher cell legal (got %s)" % str(wc))
		_check(_cell_near_path(s.trace_path(1), wc, float(GameData.TOWERS["watcher"]["range"])), "watcher near walking route (got %s)" % str(wc))
	# 冇 watcher 卡 → 唔會起
	var s2 := _new_sim(51)
	var p2 := _setup_ai(s2, 1, 300)
	p2.tower_cards = ["arrow", "cannon", "frost", "tesla", "venom", "sniper"]
	s2.state.tick = 5
	var a2: Array = GameAI.decide(s2, "azure", "normal")
	for a in a2:
		_check(a.get("tower_type", "") != "watcher", "no watcher in deck -> none")
	# 有隱形怪（lane 1）→ tick 0 都即刻起 watcher
	var s3 := _new_sim(52)
	var p3 := _setup_ai(s3, 1, 100)
	p3.aggression = 1.0
	s3.spawn_monster_at("amber", 1, "shade", 5.0, 7.5)
	var a3: Array = GameAI.decide(s3, "azure", "normal")
	_check(a3.size() >= 1 and a3[0].get("tower_type", "") == "watcher", "invisible on own lane -> watcher even at tick 0")
	# 已經有 watcher → 唔重複起
	var s4 := _new_sim(53)
	var p4 := _setup_ai(s4, 1, 300)
	_check(_place(s4, 1, "watcher", 4, 0), "place existing watcher")
	p4.gold = 300
	p4.aggression = 1.0
	s4.state.tick = 5
	var a4: Array = GameAI.decide(s4, "azure", "normal")
	var watchers: int = 0
	for a in a4:
		if a.get("tower_type", "") == "watcher":
			if int(a.get("col", -1)) == 4 and int(a.get("row", -1)) == 0:
				_check(false, "duplicate watcher at same cell")
			watchers += 1
	_check(_count_kind(a4, "build") > 0, "still builds other towers")
	# 只有 $100 預算但 50 已經用咗? watcher 起唔起都要睇 budget
	var s5 := _new_sim(54)
	var p5 := _setup_ai(s5, 1, 40)
	s5.state.tick = 5
	var a5: Array = GameAI.decide(s5, "azure", "normal")
	for a in a5:
		_check(a.get("tower_type", "") != "watcher", "budget 34 < 50 -> no watcher")


func _test_dynamic_placement_interference() -> void:
	var results: Dictionary = {}
	for diff in ["easy", "normal", "hard"]:
		var seed_value: int = 140
		if diff == "normal":
			seed_value = 150
		elif diff == "hard":
			seed_value = 160
		var s := _new_sim(seed_value)
		var idx: int = 1
		var p := _setup_ai(s, idx, 1000)
		p.aggression = 1.0
		s.state.tick = 0
		s.state.next_income_at = s.state.t + 100.0
		var initial_len: int = s.path_length(idx)
		var initial_path: Array = s.trace_path(idx)
		var actions: Array = GameAI.decide(s, p.id, diff)
		var builds: Array = []
		for a in actions:
			if a.get("kind", "") == "build":
				builds.append(a)
		_check(builds.size() >= 4, "%s builds >= 4 towers (got %d)" % [diff, builds.size()])
		var cur_path: Array = initial_path
		var seen: Dictionary = {}
		var near_ok: bool = true
		var legal_ok: bool = true
		var on_initial: int = 0
		var on_any: int = 0
		var last_len: int = initial_len
		var grew: bool = false
		for a in builds:
			var ttype: String = str(a.get("tower_type", ""))
			var cell := Vector2i(int(a.get("col", -1)), int(a.get("row", -1)))
			if not s.can_place(s.state.lanes[idx], p.id, cell.x, cell.y).get("ok", false):
				legal_ok = false
			if seen.has(cell):
				legal_ok = false
			seen[cell] = true
			if _path_has_cell(initial_path, cell):
				on_initial += 1
			if _path_has_cell(cur_path, cell):
				on_any += 1
			if not _cell_near_path(cur_path, cell, _tower_effective_range(ttype)):
				near_ok = false
			var r: Dictionary = s.apply_action(p.id, a)
			if not r.get("ok", false):
				legal_ok = false
			cur_path = s.trace_path(idx)
			var nl: int = s.path_length(idx)
			if nl > last_len:
				grew = true
			last_len = nl
		s.drain_events()
		_check(legal_ok, "%s dynamic builds legal and unique on route" % diff)
		_check(near_ok, "%s towers placed within range of walking route" % diff)
		_check(on_initial >= 1, "%s blocks initial route (on_initial=%d)" % [diff, on_initial])
		_check(on_any >= 1, "%s shows route-blocking behavior (on_any=%d)" % [diff, on_any])
		_check(grew and s.path_length(idx) > initial_len, "%s builds reroute monsters (%d -> %d)" % [diff, initial_len, s.path_length(idx)])
		results[diff] = s.path_length(idx)
	_check(int(results["normal"]) >= int(results["easy"]), "normal interferes at least as much as easy (%d vs %d)" % [int(results["normal"]), int(results["easy"])])
	_check(int(results["hard"]) >= int(results["easy"]), "hard interferes at least as much as easy (%d vs %d)" % [int(results["hard"]), int(results["easy"])])


func _test_type_aware_placement() -> void:
	# 每種塔有唔同選位取向，而唔係全部用同一條公式。
	var arrow_p: Dictionary = GameAI._placement_profile("arrow")
	var cannon_p: Dictionary = GameAI._placement_profile("cannon")
	var frost_p: Dictionary = GameAI._placement_profile("frost")
	var sniper_p: Dictionary = GameAI._placement_profile("sniper")
	var flame_p: Dictionary = GameAI._placement_profile("flame")
	var amp_p: Dictionary = GameAI._placement_profile("amplifier")
	var vault_p: Dictionary = GameAI._placement_profile("vault")
	_check(float(sniper_p["coverage"]) > float(arrow_p["coverage"]), "sniper values path coverage more than arrow")
	_check(float(sniper_p["wall"]) < float(arrow_p["wall"]), "sniper is not a wall builder")
	_check(float(sniper_p["on_path"]) < float(arrow_p["on_path"]), "sniper prefers backline over blocking route")
	_check(float(flame_p["coverage"]) > float(arrow_p["coverage"]), "short-range flame values dense coverage more")
	_check(float(flame_p["wall"]) < float(arrow_p["wall"]), "flame not used as wall")
	_check(float(cannon_p["coverage"]) > float(arrow_p["coverage"]) and float(cannon_p["wall"]) < float(arrow_p["wall"]), "cannon coverage-oriented, lighter wall")
	_check(float(frost_p["coverage"]) > float(arrow_p["coverage"]), "frost values coverage")
	_check(float(amp_p["adj"]) > float(arrow_p["adj"]), "amplifier prefers clustering with own towers")
	_check(float(vault_p["off_path"]) > float(arrow_p["off_path"]) and float(vault_p["wall"]) < float(arrow_p["wall"]), "vault wants safe backline")

	var s := _new_sim(170)
	var p := _setup_ai(s, 1, 1000)
	p.aggression = 1.0
	var lane: Simulation.LaneState = s.state.lanes[1]
	var path: Array = s.trace_path(1)
	var ctx: Dictionary = _fresh_plan_ctx()
	GameAI._ensure_plan_state(s, lane, p.id, ctx)
	var arrow_cell = GameAI._best_cell(ctx, "arrow")
	var sniper_cell = GameAI._best_cell(ctx, "sniper")
	var flame_cell = GameAI._best_cell(ctx, "flame")
	var vault_cell = GameAI._best_cell(ctx, "vault")
	_check(arrow_cell is Vector2i and _path_has_cell(path, arrow_cell), "arrow still blocks route on open lane (got %s)" % str(arrow_cell))
	_check(sniper_cell is Vector2i, "sniper has a candidate cell")
	if sniper_cell is Vector2i:
		_check(not _path_has_cell(path, sniper_cell), "sniper placed off the walking route (got %s)" % str(sniper_cell))
		_check(_cell_near_path(path, sniper_cell, float(GameData.TOWERS["sniper"]["range"])), "sniper still covers walking route")
		_check(s.can_place(lane, p.id, sniper_cell.x, sniper_cell.y).get("ok", false), "sniper cell legal (%s)" % str(sniper_cell))
	if arrow_cell is Vector2i and sniper_cell is Vector2i:
		_check(_path_coverage(path, sniper_cell, float(GameData.TOWERS["sniper"]["range"])) \
				> _path_coverage(path, arrow_cell, float(GameData.TOWERS["arrow"]["range"])), "sniper choice covers more route than arrow choice")
	_check(flame_cell is Vector2i and _path_has_cell(path, flame_cell), "flame still placed on route for dense coverage (got %s)" % str(flame_cell))
	_check(vault_cell is Vector2i and not _path_has_cell(path, vault_cell), "vault placed off route (got %s)" % str(vault_cell))
	if vault_cell is Vector2i:
		_check(s.can_place(lane, p.id, vault_cell.x, vault_cell.y).get("ok", false), "vault cell legal (%s)" % str(vault_cell))

	# 所有塔都有合法、貼近路線嘅選位。
	for id in GameData.TOWER_ORDER:
		var ctx_t: Dictionary = _fresh_plan_ctx()
		GameAI._ensure_plan_state(s, lane, p.id, ctx_t)
		var cell = GameAI._best_cell(ctx_t, id)
		_check(cell is Vector2i, "%s has candidate cell" % id)
		if cell is Vector2i:
			var c: Vector2i = cell
			_check(s.can_place(lane, p.id, c.x, c.y).get("ok", false), "%s candidate legal (%s)" % [id, str(c)])
			_check(_cell_near_path(path, c, _tower_effective_range(id)), "%s candidate near route (%s)" % [id, str(c)])

	# 增幅塔：場上已有塔時，揀貼近現有塔群嘅格（buff 半徑內）。
	var s2 := _new_sim(171)
	var p2 := _setup_ai(s2, 1, 1000)
	_check(_place(s2, 1, "arrow", 22, 5), "type-aware setup arrow A")
	_check(_place(s2, 1, "arrow", 22, 4), "type-aware setup arrow B")
	var lane2: Simulation.LaneState = s2.state.lanes[1]
	var ctx_amp: Dictionary = _fresh_plan_ctx()
	GameAI._ensure_plan_state(s2, lane2, p2.id, ctx_amp)
	var amp_cell = GameAI._best_cell(ctx_amp, "amplifier")
	_check(amp_cell is Vector2i, "amplifier has candidate cell near existing towers")
	if amp_cell is Vector2i:
		var ac: Vector2i = amp_cell
		var buff_r: float = float(GameData.TOWERS["amplifier"]["buff"]["radius"])
		var near_tower: bool = false
		for t in s2.state.towers:
			if t.owner == p2.id and float((ac.x - t.col) * (ac.x - t.col) + (ac.y - t.row) * (ac.y - t.row)) <= buff_r * buff_r + 1e-6:
				near_tower = true
		_check(near_tower, "amplifier cell within buff radius of own tower (%s)" % str(ac))
		_check(s2.can_place(lane2, p2.id, ac.x, ac.y).get("ok", false), "amplifier cell legal (%s)" % str(ac))


func _test_upgrade_budget_guard() -> void:
	# 回歸：招怪後實際剩金唔夠升級，就唔可以再排 upgradeMonster（之前會 apply 失敗）。
	var s := _new_sim(65)
	var p := _setup_ai(s, 1, 100)
	for i in range(5):
		_check(_place(s, 1, "arrow", 3 + i, 0), "budget guard arrow %d" % i)
	p.monster_cards = ["shield", "grunt", "runner", "mossling", "shade", "ram"]
	p.monster_levels = {}
	for m in p.monster_cards:
		p.monster_levels[m] = 1
	p.gold = 100
	p.aggression = 1.0
	s.state.t = GameData.SUMMON_LOCK
	s.state.tick = 0
	s.state.next_income_at = s.state.t + 1.0
	var actions: Array = GameAI.decide(s, "azure", "normal")
	_check(_count_kind(actions, "summon") == 1, "budget guard: summons runner (48) (got %s)" % str(actions))
	_check(_count_kind(actions, "upgradeMonster") == 0, "budget guard: no unaffordable shield upgrade (cost 84 > remaining 52)")
	var all_ok: bool = true
	for a in actions:
		if not s.apply_action("azure", a).get("ok", false):
			all_ok = false
	s.drain_events()
	_check(all_ok, "budget guard: every queued action applies successfully")
	_check(p.gold == 52, "budget guard: gold 100 - 48 = 52 (got %d)" % p.gold)
	# 招完怪仍然夠錢（剩 102 > 80 且 >= 75）就會照升級。
	var s2 := _new_sim(66)
	var p2 := _setup_ai(s2, 1, 200)
	for i in range(5):
		_check(_place(s2, 1, "arrow", 3 + i, 0), "budget afford arrow %d" % i)
	p2.monster_cards = ["grunt", "runner", "mossling", "shield", "shade", "ram"]
	p2.monster_levels = {}
	for m in p2.monster_cards:
		p2.monster_levels[m] = 1
	p2.gold = 200
	p2.aggression = 1.0
	s2.state.t = GameData.SUMMON_LOCK
	s2.state.tick = 0
	s2.state.next_income_at = s2.state.t + 1.0
	var a2: Array = GameAI.decide(s2, "azure", "normal")
	var ok2: bool = true
	for a in a2:
		if not s2.apply_action("azure", a).get("ok", false):
			ok2 = false
	s2.drain_events()
	_check(ok2, "budget guard: affordable upgrade still applies (%s)" % str(a2))
	_check(_count_kind(a2, "upgradeMonster") == 1, "budget guard: affordable grunt upgrade queued")
	_check(int(p2.monster_levels["grunt"]) == 2, "budget guard: grunt upgraded to lv2")


func _test_upgrade_branch() -> void:
	# 確認冇任何塔嘅 Lv2 升級費 <= 60（tower upgrade 分支喺目前數值下永遠唔會觸發）
	var min_upgrade: int = 999999
	for id in GameData.TOWER_ORDER:
		min_upgrade = mini(min_upgrade, int(GameData.tower_upgrade_cost(GameData.TOWERS[id], 2)))
	_check(min_upgrade > 60, "min tower Lv2 upgrade cost %d > 60" % min_upgrade)
	_check(GameData.monster_upgrade_cost("grunt", 2) == 75, "grunt Lv2 upgrade = 50×1.5 = 75")
	_check(GameData.monster_upgrade_cost("grunt", 3) == 110, "grunt Lv3 upgrade = 50×2.2 = 110")

	var s := _new_sim(60)
	var p := _setup_ai(s, 1, 300)
	for i in range(5):
		_check(_place(s, 1, "arrow", 3 + i, 0), "place arrow %d" % i)
	p.gold = 300
	p.aggression = 1.0
	s.state.next_income_at = s.state.t + 100.0
	s.state.tick = 0
	var a1: Array = GameAI.decide(s, "azure", "normal")
	# 怪升級先排（75），剩 225 > 120 → 塔升級（箭塔 Lv1→3 性價比贏過起新塔）排後面。
	_check(a1.size() == 2, "monster upgrade + tower upgrade at gold 300 (got %s)" % str(a1))
	if a1.size() == 2:
		_check(a1[0].get("kind", "") == "upgradeMonster" and a1[0].get("monster_type", "") == "grunt", "upgradeMonster uses deck[0] grunt")
		_check(a1[1].get("kind", "") == "upgrade", "second action is tower upgrade")
		var ok1: bool = true
		for a in a1:
			if not s.apply_action("azure", a).get("ok", false):
				ok1 = false
		s.drain_events()
		_check(ok1, "both upgrade actions apply")
		_check(int(p.monster_levels["grunt"]) == 2, "grunt -> lv2")
		_check(s.state.towers[0].level == 2, "first arrow -> lv2 (got %d)" % s.state.towers[0].level)
	_check(p.gold == 300 - 75 - 72, "grunt lv2 75 + arrow lv2 72 (gold=%d)" % p.gold)
	# Lv2 -> Lv3（110）；扣完剩 43，唔夠 120 → 唔會再排塔升級
	var a2: Array = GameAI.decide(s, "azure", "normal")
	_check(a2.size() == 1 and _count_kind(a2, "upgradeMonster") == 1, "gold 153 -> only grunt Lv3 upgrade (got %s)" % str(a2))
	if a2.size() == 1:
		_check(s.apply_action("azure", a2[0]).get("ok", false) and int(p.monster_levels["grunt"]) == 3, "grunt -> lv3")
	_check(p.gold == 300 - 75 - 72 - 110, "gold 153 - 110 = 43 (gold=%d)" % p.gold)
	# 1★ grunt 已到 Lv3 max；塔升級揀 Lv2→3（性價比最高）
	p.gold = 500
	var a3: Array = GameAI.decide(s, "azure", "normal")
	_check(_count_kind(a3, "upgradeMonster") == 0, "1★ grunt at lv3 max -> no monster upgrade")
	_check(a3.size() == 1 and _count_kind(a3, "upgrade") == 1 and int(a3[0].get("tower_id", 0)) == s.state.towers[0].id, "lv2 arrow -> lv3 upgrade chosen (got %s)" % str(a3))
	if a3.size() == 1:
		_check(s.apply_action("azure", a3[0]).get("ok", false) and s.state.towers[0].level == 3, "arrow lv2 -> lv3")
	_check(p.gold == 500 - 104, "arrow Lv3 upgrade = 40×2.6 = 104 (gold=%d)" % p.gold)
	# 其餘 Lv1 箭塔逐個升到 Lv3（1★ max）：每次 decide 只排一步
	p.gold = 2000
	for i in range(8):
		var ai: Array = GameAI.decide(s, "azure", "normal")
		if ai.is_empty():
			break
		for a in ai:
			_check(s.apply_action("azure", a).get("ok", false), "apply upgrade %d: %s" % [i, str(a)])
		s.drain_events()
	var all_max: bool = true
	for t in s.state.towers:
		if t.level != 3:
			all_max = false
	_check(all_max, "all 1★ arrows reach Lv3 max")
	_check(p.gold == 2000 - 4 * (72 + 104), "4 more arrows Lv1→3 cost 176 each (gold=%d)" % p.gold)
	var a3b: Array = GameAI.decide(s, "azure", "normal")
	_check(a3b.is_empty(), "all towers + grunt at 1★ max -> no upgrade action (got %s)" % str(a3b))
	# 金唔夠 80 就唔升
	var s2 := _new_sim(61)
	var p2 := _setup_ai(s2, 1, 300)
	for i in range(5):
		_check(_place(s2, 1, "arrow", 3 + i, 0), "place arrow %d" % i)
	p2.gold = 80
	s2.state.next_income_at = s2.state.t + 100.0
	var a4: Array = GameAI.decide(s2, "azure", "normal")
	_check(a4.is_empty(), "gold 80 not > 80 / 120 -> no upgrade (got %s)" % str(a4))
	# 怪已 max、金 100（夠付 72 但唔夠 120）→ 塔升級都唔排
	p2.monster_levels["grunt"] = 3
	p2.gold = 100
	var a4b: Array = GameAI.decide(s2, "azure", "normal")
	_check(a4b.is_empty(), "gold 100 <= 120 gate -> no tower upgrade (got %s)" % str(a4b))
	# easy 唔升級（會招怪）
	var s3 := _new_sim(62)
	var p3 := _setup_ai(s3, 3, 500)
	for i in range(5):
		_check(_place(s3, 3, "arrow", 3 + i, 0), "place easy arrow %d" % i)
	p3.gold = 500
	s3.state.t = GameData.SUMMON_LOCK
	s3.state.next_income_at = s3.state.t + 100.0
	var a5: Array = GameAI.decide(s3, "amber", "easy")
	_check(_count_kind(a5, "upgrade") == 0 and _count_kind(a5, "upgradeMonster") == 0, "easy never upgrades")
	_check(_count_kind(a5, "summon") == 3, "easy bursts regardless of tick_left (175 gold -> 3 mossling, got %d)" % _count_kind(a5, "summon"))
	# 防守中（4 座 < 5）唔升級、唔招怪，只起塔
	var s4 := _new_sim(63)
	var p4 := _setup_ai(s4, 1, 300)
	for i in range(4):
		_check(_place(s4, 1, "arrow", 3 + i, 0), "place 4 arrows %d" % i)
	p4.gold = 300
	s4.state.next_income_at = s4.state.t + 100.0
	var a6: Array = GameAI.decide(s4, "azure", "normal")
	_check(_count_kind(a6, "summon") == 0 and _count_kind(a6, "upgrade") == 0 and _count_kind(a6, "upgradeMonster") == 0, "4 towers defending -> only builds")
	_check(_count_kind(a6, "build") == 1, "builds 5th tower (got %s)" % str(a6))


func _test_fast_income_cadence() -> void:
	var s := _new_sim(95)
	var p := _setup_ai(s, 1, 300)
	for i in range(5):
		_check(_place(s, 1, "arrow", 3 + i, 0), "place fast-income arrow %d" % i)
	p.gold = 300
	p.aggression = 1.0
	s.state.t = GameData.SUMMON_LOCK
	s.state.tick = 0
	s.state.fast_income = false
	s.state.next_income_at = s.state.t + 3.0
	var a1: Array = GameAI.decide(s, "azure", "normal")
	_check(_count_kind(a1, "summon") > 0, "normal 3s to income -> burst summons")
	p.gold = 300
	s.state.fast_income = true
	s.state.next_income_at = s.state.t + 3.0
	var a2: Array = GameAI.decide(s, "azure", "normal")
	_check(_count_kind(a2, "summon") == 0, "fast income window 2.5s -> 3s not burst")
	s.state.next_income_at = s.state.t + 2.0
	var a3: Array = GameAI.decide(s, "azure", "normal")
	_check(_count_kind(a3, "summon") > 0, "fast income 2s to income -> burst")
	# easy 永遠 burst（唔受 fast_income 影響）
	var s2 := _new_sim(96)
	var p2 := _setup_ai(s2, 3, 500)
	for i in range(4):
		_check(_place(s2, 3, "arrow", 3 + i, 0), "place easy arrow %d" % i)
	p2.gold = 500
	s2.state.t = GameData.SUMMON_LOCK
	s2.state.fast_income = true
	s2.state.next_income_at = s2.state.t + 100.0
	var a4: Array = GameAI.decide(s2, "amber", "easy")
	_check(_count_kind(a4, "summon") > 0, "easy always bursts even with fast income")


func _test_take_cell() -> void:
	var s := _new_sim(70)
	var lane: Simulation.LaneState = s.state.lanes[1]
	var primary: Array = [Vector2i(1, 6)]
	var fallback: Array = GameData.comb_teeth_cells()
	var c = GameAI._take_cell(s, lane, "azure", {}, primary, fallback)
	_check(c is Vector2i and c == Vector2i(3, 0), "no-build primary skipped -> comb_teeth (3,0) (got %s)" % str(c))
	var used: Dictionary = {3 * 100 + 0: true}
	c = GameAI._take_cell(s, lane, "azure", used, primary, fallback)
	_check(c is Vector2i and c == Vector2i(3, 1), "used cell skipped -> next comb cell (3,1) (got %s)" % str(c))
	var all_used: Dictionary = {1 * 100 + 6: true}
	for cell in fallback:
		all_used[cell.x * 100 + cell.y] = true
	c = GameAI._take_cell(s, lane, "azure", all_used, primary, fallback)
	_check(c == null, "all used -> null")
	# occupied cell 都會跳過
	_check(_place(s, 1, "arrow", 4, 0), "place arrow at (4,0)")
	c = GameAI._take_cell(s, lane, "azure", {}, [Vector2i(4, 0), Vector2i(4, 1)], fallback)
	_check(c == Vector2i(4, 1), "occupied primary skipped -> (4,1) (got %s)" % str(c))


func _test_determinism_and_apply() -> void:
	var s := _new_sim(80)
	var p := _setup_ai(s, 2, 300)
	p.aggression = 1.2
	s.state.tick = 3
	s.state.next_income_at = s.state.t + 1.0
	var a1: Array = GameAI.decide(s, "verdant", "hard")
	var a2: Array = GameAI.decide(s, "verdant", "hard")
	_check(a1 == a2, "decide is deterministic")
	_check(a1.size() > 0, "hard decision non-empty")
	var ok_count: int = 0
	for a in a1:
		if s.apply_action("verdant", a).get("ok", false):
			ok_count += 1
	s.drain_events()
	_check(ok_count > 0, "hard actions applied (ok=%d / %d)" % [ok_count, a1.size()])
	# 行 2 秒唔會出錯
	for _i in range(60):
		s.step()
	_check(s.state.t > 1.9, "steps advance time")
	# 每個難度喺多個 seed 都跑到
	var applied_ok: int = 0
	for seed_value in [101, 202, 303]:
		for idx in [1, 2, 3]:
			var sd := _new_sim(seed_value)
			var pd := _setup_ai(sd, idx, 300)
			var diff: String = str(sd.state.players[idx].difficulty)
			var acts: Array = GameAI.decide(sd, pd.id, diff)
			for a in acts:
				if sd.apply_action(pd.id, a).get("ok", false):
					applied_ok += 1
			sd.drain_events()
	_check(applied_ok > 0, "multi-seed decisions apply (ok=%d)" % applied_ok)
	for seed_value in [101, 202, 303]:
		var sd := _new_sim(seed_value)
		for idx in [1, 2, 3]:
			var pd: Simulation.PlayerState = sd.state.players[idx]
			_check(pd.difficulty == str(GameData.AI_PLAN[idx]), "seat %d difficulty %s (got %s)" % [idx, str(GameData.AI_PLAN[idx]), pd.difficulty])
		var human: Simulation.PlayerState = sd.state.players[0]
		_check(human.is_ai == false and human.difficulty == "", "seat 0 is human (no difficulty)")


func _test_talent_identity() -> void:
	# AI 三席永遠 identity（即使人類帶天賦入局）；AI 決策同無天賦局一致。
	var spent: Dictionary = {
		"tower": {"small": [3, 2], "strong": [2, 3], "core": "break", "mastery": 10},
		"monster": {"small": [0, 0], "strong": [0, 0], "core": "", "mastery": 0},
		"gold": {"small": [0, 0], "strong": [0, 0], "core": "", "mastery": 0},
	}
	var s_plain := Simulation.new()
	s_plain.start_match(77, {"randomize_human_deck": true})
	var s_tal := Simulation.new()
	s_tal.start_match(77, {"randomize_human_deck": true, "talents": spent})
	for idx in [1, 2, 3]:
		var pa: Simulation.PlayerState = s_tal.state.players[idx]
		_check(pa.talent_mods == GameData.identity_talent_mods(), "AI seat %d identity mods with talents option" % idx)
		_check(pa.gold == 150, "AI seat %d start gold 150 (got %d)" % [idx, pa.gold])
	var ph: Simulation.PlayerState = s_tal.state.players[0]
	_check(ph.gold == 150, "human start gold 150 (tower route only)")
	_check(_approx(GameData.tower_damage_of(ph, "arrow", 1), 11.0 * 1.16 * 1.30, 1e-6), "human arrow damage gets talents")
	_check(_approx(GameData.tower_damage_of(s_tal.state.players[1], "arrow", 1), 11.0, 1e-9), "AI arrow damage stays 11")
	# 同一 seed、同一 AI 設定 → 決策一致（有天賦 vs 無天賦）
	s_plain.drain_events()
	s_tal.drain_events()
	for idx in [1, 2, 3]:
		var plain := _setup_ai(s_plain, idx, 300)
		var tal := _setup_ai(s_tal, idx, 300)
		s_plain.state.tick = 3
		s_tal.state.tick = 3
		s_plain.state.next_income_at = s_plain.state.t + 1.0
		s_tal.state.next_income_at = s_tal.state.t + 1.0
		var diff: String = str(tal.difficulty)
		var a_plain: Array = GameAI.decide(s_plain, plain.id, diff)
		var a_tal: Array = GameAI.decide(s_tal, tal.id, diff)
		_check(a_plain == a_tal, "AI seat %d decide same with/without human talents" % idx)
		_check(a_tal.size() > 0, "AI seat %d decision non-empty" % idx)
	# AI 升級費唔受人類天賦影響：grunt Lv2 75
	s_tal.state.players[1].gold = 1000
	s_tal.state.players[1].monster_cards.append("grunt")
	s_tal.state.players[1].monster_levels["grunt"] = 1
	_check(s_tal.apply_action(s_tal.state.players[1].id, {"kind": "upgradeMonster", "monster_type": "grunt"}).get("ok", false), "AI upgrade ok")
	s_tal.drain_events()
	_check(s_tal.state.players[1].gold == 925, "AI grunt upgrade costs 75 (gold=%d)" % s_tal.state.players[1].gold)
