extends SceneTree
## AI 決策單元測試：GameAI（scripts/ai.gd）。
## 執行：Godot --headless --path <project> -s res://tests/test_ai.gd


var _checks: int = 0
var _failures: Array = []


func _initialize() -> void:
	print("== test_ai ==")
	_test_target_helpers()
	_test_pick_monster()
	_test_weakest_target()
	_test_guard_conditions()
	_test_normal_early_build()
	_test_defending_and_summons()
	_test_hard_targeting()
	_test_easy_rules()
	_test_watcher_special()
	_test_upgrade_branch()
	_test_take_cell()
	_test_determinism_and_apply()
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


func _test_pick_monster() -> void:
	var deck: Array = ["grunt", "runner", "brute", "shade"]
	_check(GameAI.pick_monster("easy", deck, 0, 0) == "", "no affordable monster -> empty")
	_check(GameAI.pick_monster("easy", deck, 5, 0) == "", "5 gold cannot afford grunt")
	_check(GameAI.pick_monster("easy", deck, 10, 0) == "grunt", "easy only grunt at 10 gold")
	_check(GameAI.pick_monster("easy", deck, 100, 3) == "grunt", "easy always cheapest")
	_check(GameAI.pick_monster("easy", [], 100, 0) == "", "empty deck -> empty")
	# sorted by cost: grunt6, runner12, shade20, brute24
	_check(GameAI.pick_monster("normal", deck, 25, 0) == "grunt", "normal tick0 -> sorted[0]")
	_check(GameAI.pick_monster("normal", deck, 25, 1) == "runner", "normal tick1 -> sorted[1]")
	_check(GameAI.pick_monster("normal", deck, 25, 2) == "shade", "normal tick2 -> sorted[2]")
	_check(GameAI.pick_monster("normal", deck, 25, 3) == "brute", "normal tick3 -> sorted[3]")
	_check(GameAI.pick_monster("normal", deck, 25, 4) == "grunt", "normal tick4 wraps")
	_check(GameAI.pick_monster("normal", deck, 13, 1) == "runner", "normal tick1 affordable [grunt,runner] -> runner")
	_check(GameAI.pick_monster("normal", deck, 13, 2) == "grunt", "normal tick2 affordable [grunt,runner] -> grunt")
	_check(GameAI.pick_monster("hard", deck, 25, 0) == "runner", "hard tick0 -> sorted[1]")
	_check(GameAI.pick_monster("hard", deck, 25, 2) == "brute", "hard tick2 -> sorted[3]")
	_check(GameAI.pick_monster("hard", deck, 25, 3) == "grunt", "hard tick3 wraps (4%4)")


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
	var actions: Array = GameAI.decide(s, "azure", "normal")
	_check(actions.size() == 2, "normal 150 gold builds 2 (got %d)" % actions.size())
	if actions.size() == 2:
		_check(actions[0].get("kind", "") == "build" and actions[0].get("tower_type", "") == "arrow", "normal 1st build arrow")
		_check(actions[0].get("col", -1) == 4 and actions[0].get("row", -1) == 0, "normal arrow at s_fold (4,0) (got %s)" % str(actions[0]))
		_check(actions[1].get("kind", "") == "build" and actions[1].get("tower_type", "") == "cannon", "normal 2nd build cannon")
		_check(actions[1].get("col", -1) == 4 and actions[1].get("row", -1) == 1, "normal cannon at s_fold (4,1) (got %s)" % str(actions[1]))
	# 套用後成功
	for a in actions:
		var r: Dictionary = s.apply_action("azure", a)
		_check(r.get("ok", false), "apply normal build ok: %s" % str(r))
	s.drain_events()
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
	s.state.next_income_at = s.state.t + 1.0
	s.state.tick = 0
	var a3: Array = GameAI.decide(s, "azure", "normal")
	_check(_count_kind(a3, "build") == 0, "target reached -> no more builds")
	_check(_count_kind(a3, "summon") > 0, "not defending + burst -> summons")
	_check(_count_kind(a3, "upgrade") == 0, "tower upgrade cost > 60 never chosen")
	_check(_count_kind(a3, "upgradeMonster") == 1, "gold 200 > 80 -> monster upgrade")
	var total_cost: int = 0
	for a in a3:
		if a.get("kind", "") == "summon":
			_check(not a.has("target"), "normal summon has no target key")
			_check(p.monster_cards.has(a.get("monster_type", "")), "normal summon type in deck")
			total_cost += int(GameData.MONSTERS[a["monster_type"]]["cost"])
	_check(total_cost <= 100, "normal summons within 50%% share (cost=%d)" % total_cost)
	# 套用：全部要成功（正常情況），睇吓有冇因為估錯金而失敗
	var fails: int = 0
	for a in a3:
		var r: Dictionary = s.apply_action("azure", a)
		if not r.get("ok", false):
			fails += 1
	_check(fails == 0, "all normal post-build actions succeed (fails=%d)" % fails)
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
	p2.tower_cards = ["vault", "vault", "vault", "vault", "vault", "vault"]
	p2.tower_cards = ["amplifier", "amplifier", "amplifier", "amplifier", "amplifier", "amplifier"]
	s2.state.next_income_at = s2.state.t + 1.0
	var a5: Array = GameAI.decide(s2, "azure", "normal")
	_check(_count_kind(a5, "summon") == 0 and _count_kind(a5, "upgradeMonster") == 0, "4 towers (<5) defending -> no summons/upgrade")


func _test_hard_targeting() -> void:
	var s := _new_sim(30)
	_setup_ai(s, 2, 1000)
	var ps: Array = s.state.players
	ps[0].hp = 50.0
	ps[1].hp = 50.0
	ps[2].hp = 60.0
	ps[3].hp = 10.0
	for i in range(6):
		_check(_place(s, 2, "arrow", 3 + i, 0), "place verdant arrow %d" % i)
	# gold 500 for summons etc. (place reset gold to 0)
	var p: Simulation.PlayerState = ps[2]
	p.gold = 500
	p.aggression = 1.0
	s.state.next_income_at = s.state.t + 1.0
	s.state.tick = 0
	var actions: Array = GameAI.decide(s, "verdant", "hard")
	var summons: int = _count_kind(actions, "summon")
	_check(summons > 0, "hard summons when not defending + burst")
	for a in actions:
		if a.get("kind", "") == "summon":
			_check(a.get("target", "") == "amber", "hard targets weakest (amber), got %s" % str(a.get("target", "")))
	_check(_count_kind(actions, "upgrade") == 0, "tower upgrade branch dead (cost>60)")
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


func _test_easy_rules() -> void:
	var s := _new_sim(40)
	var p := _setup_ai(s, 3, 1000)
	p.aggression = 1.0
	var actions: Array = GameAI.decide(s, "amber", "easy")
	_check(_count_kind(actions, "build") == 4, "easy builds 4 towers (got %d)" % actions.size())
	var expected_cells: Array = [Vector2i(2, 6), Vector2i(2, 8), Vector2i(5, 6), Vector2i(5, 8)]
	var expected_types: Array = ["arrow", "cannon", "frost", "watcher"]
	for i in range(mini(actions.size(), 4)):
		var a: Dictionary = actions[i]
		_check(a.get("kind", "") == "build", "easy action %d is build" % i)
		_check(a.get("tower_type", "") == expected_types[i], "easy build %d type %s (got %s)" % [i, expected_types[i], str(a.get("tower_type", ""))])
		_check(Vector2i(int(a.get("col", -1)), int(a.get("row", -1))) == expected_cells[i], "easy build %d scatter cell %s" % [i, str(expected_cells[i])])
	for a in actions:
		_check(s.apply_action("amber", a).get("ok", false), "apply easy build")
	s.drain_events()
	_check(_count_kind(actions, "summon") == 0, "easy defending (0<3) -> no summon")
	# 4 座塔之後 easy 唔防守、永遠 burst、只出最便宜、上限 4 隻、冇 target、唔升級
	p.gold = 1000
	s.state.next_income_at = s.state.t + 100.0
	s.state.tick = 0
	var a2: Array = GameAI.decide(s, "amber", "easy")
	_check(_count_kind(a2, "build") == 0, "easy target reached -> no build")
	_check(_count_kind(a2, "summon") == 4, "easy call cap 4 (got %d)" % _count_kind(a2, "summon"))
	_check(_count_kind(a2, "upgrade") == 0 and _count_kind(a2, "upgradeMonster") == 0, "easy never upgrades")
	var cost_sum: int = 0
	for a in a2:
		if a.get("kind", "") == "summon":
			_check(a.get("monster_type", "") == "grunt", "easy always cheapest grunt")
			_check(not a.has("target"), "easy summon has no target key")
			cost_sum += int(GameData.MONSTERS["grunt"]["cost"])
	_check(cost_sum == 24, "easy 4 grunts cost 24")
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
		_check(a1[0].get("col", -1) == 4 and a1[0].get("row", -1) == 0, "watcher at first template cell (4,0)")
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


func _test_upgrade_branch() -> void:
	# 確認冇任何塔嘅 Lv2 升級費 <= 60（tower upgrade 分支喺目前數值下永遠唔會觸發）
	var min_upgrade: int = 999999
	for id in GameData.TOWER_ORDER:
		min_upgrade = mini(min_upgrade, int(GameData.tower_upgrade_cost(GameData.TOWERS[id], 2)))
	_check(min_upgrade > 60, "min tower Lv2 upgrade cost %d > 60" % min_upgrade)

	var s := _new_sim(60)
	var p := _setup_ai(s, 1, 300)
	for i in range(5):
		_check(_place(s, 1, "arrow", 3 + i, 0), "place arrow %d" % i)
	p.gold = 300
	p.aggression = 1.0
	s.state.next_income_at = s.state.t + 100.0
	s.state.tick = 0
	var a1: Array = GameAI.decide(s, "azure", "normal")
	_check(a1.size() == 1, "only monster upgrade at gold 300 (got %s)" % str(a1))
	if a1.size() == 1:
		_check(a1[0].get("kind", "") == "upgradeMonster" and a1[0].get("monster_type", "") == "grunt", "upgradeMonster uses deck[0] grunt")
		var r: Dictionary = s.apply_action("azure", a1[0])
		_check(r.get("ok", false) and int(p.monster_levels["grunt"]) == 2, "grunt -> lv2")
	_check(p.gold == 300 - 9, "grunt lv2 cost 9 (gold=%d)" % p.gold)
	# Lv2 -> Lv3
	var a2: Array = GameAI.decide(s, "azure", "normal")
	_check(_count_kind(a2, "upgradeMonster") == 1, "still upgradeMonster at lv2")
	if _count_kind(a2, "upgradeMonster") == 1:
		_check(s.apply_action("azure", a2[0]).get("ok", false) and int(p.monster_levels["grunt"]) == 3, "grunt -> lv3")
	# 1★ max level 3 → 唔再升
	p.gold = 500
	var a3: Array = GameAI.decide(s, "azure", "normal")
	_check(a3.is_empty(), "1★ grunt at lv3 max -> no upgrade action (got %s)" % str(a3))
	# 金唔夠 80 就唔升
	var s2 := _new_sim(61)
	var p2 := _setup_ai(s2, 1, 300)
	for i in range(5):
		_check(_place(s2, 1, "arrow", 3 + i, 0), "place arrow %d" % i)
	p2.gold = 80
	s2.state.next_income_at = s2.state.t + 100.0
	var a4: Array = GameAI.decide(s2, "azure", "normal")
	_check(_count_kind(a4, "upgradeMonster") == 0, "gold 80 not > 80 -> no monster upgrade")
	# easy 唔升級（會招怪）
	var s3 := _new_sim(62)
	var p3 := _setup_ai(s3, 3, 500)
	for i in range(5):
		_check(_place(s3, 3, "arrow", 3 + i, 0), "place easy arrow %d" % i)
	p3.gold = 500
	s3.state.next_income_at = s3.state.t + 100.0
	var a5: Array = GameAI.decide(s3, "amber", "easy")
	_check(_count_kind(a5, "upgrade") == 0 and _count_kind(a5, "upgradeMonster") == 0, "easy never upgrades")
	_check(_count_kind(a5, "summon") == 4, "easy bursts regardless of tick_left")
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
