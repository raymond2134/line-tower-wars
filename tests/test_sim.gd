extends SceneTree
## 無畫面測試：RNG、棋盤、建造／升級／賣塔、收入、召喚、移動、破城、
## 戰鬥、全部塔同怪獸特性、保底波、淘汰、確定性、AI 全自動對局。
## 行法：Godot --headless --path . -s res://tests/test_sim.gd

var failures: int = 0
var checks: int = 0


func _initialize() -> void:
	print("== test_sim ==")
	_test_rng()
	_test_initial_state()
	_test_board_and_build()
	_test_upgrade_and_sell()
	_test_income_and_vault()
	_test_summon()
	_test_movement_leak_siege()
	_test_combat_basics()
	_test_targeting_aoe_specials()
	_test_monster_abilities()
	_test_elimination()
	_test_safe_wave()
	_test_determinism()
	_test_full_ai_match()
	print("")
	if failures == 0:
		print("ALL TESTS PASSED (%d checks)" % checks)
		quit(0)
	else:
		print("TESTS FAILED: %d failures / %d checks" % [failures, checks])
		quit(1)


# ---------------------------------------------------------------------------
# harness helpers
# ---------------------------------------------------------------------------
func _check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		print("  FAIL: " + msg)


func _approx(a: float, b: float, eps: float = 1e-6) -> bool:
	return absf(a - b) <= eps


func _new_sim(seed_value: int = 1, options: Dictionary = {}) -> Simulation:
	var s := Simulation.new()
	s.start_match(seed_value, options)
	s.drain_events()
	return s


func _build(s: Simulation, player_index: int, tower_type: String, col: int, row: int) -> Dictionary:
	var player = s.state.players[player_index]
	if not player.tower_cards.has(tower_type):
		player.tower_cards.append(tower_type)
	if GameData.TOWERS.has(tower_type) and int(player.gold) < int(GameData.TOWERS[tower_type]["cost"]):
		player.gold = 100000
	var result: Dictionary = s.apply_action(player.id, {"kind": "build", "tower_type": tower_type, "col": col, "row": row})
	s.drain_events()
	return result


func _tower(s: Simulation, lane: int, col: int, row: int):
	for tower in s.state.towers:
		if tower.lane == lane and tower.col == col and tower.row == row:
			return tower
	return null


func _advance(s: Simulation, seconds: float) -> Array:
	var events: Array = []
	var ticks: int = int(round(seconds * GameData.TICK_RATE))
	for _i in range(ticks):
		if s.state.status != "running":
			break
		s.step()
		events.append_array(s.drain_events())
	return events


func _step_once(s: Simulation) -> Array:
	s.step()
	return s.drain_events()


func _events_named(events: Array, name: String) -> Array:
	var out: Array = []
	for e in events:
		if str(e.get("event", "")) == name:
			out.append(e)
	return out


# ---------------------------------------------------------------------------
func _test_rng() -> void:
	var r := Mulberry32.new(1)
	_check(_approx(r.next_float(), 0.6270739405881613, 1e-12), "mulberry32 seed 1 #1")
	_check(_approx(r.next_float(), 0.002735721180215478, 1e-12), "mulberry32 seed 1 #2")
	_check(_approx(r.next_float(), 0.5274470399599522, 1e-12), "mulberry32 seed 1 #3")
	var r42 := Mulberry32.new(42)
	_check(_approx(r42.next_float(), 0.6011037519201636, 1e-12), "mulberry32 seed 42 #1")
	_check(_approx(r42.next_float(), 0.44829055899754167, 1e-12), "mulberry32 seed 42 #2")
	_check(_approx(r42.next_float(), 0.8524657934904099, 1e-12), "mulberry32 seed 42 #3")
	var r0 := Mulberry32.new(0)
	_check(_approx(r0.next_float(), 0.26642920868471265, 1e-12), "mulberry32 seed 0 #1")
	_check(_approx(r0.next_float(), 0.0003297457005828619, 1e-12), "mulberry32 seed 0 #2")
	_check(_approx(r0.next_float(), 0.2232720274478197, 1e-12), "mulberry32 seed 0 #3")
	var ri := Mulberry32.new(1)
	ri.next_float()
	_check(ri.next_int(10) == 0, "next_int(10) uses next float")
	var ri2 := Mulberry32.new(1)
	_check(ri2.next_int(10) == 6, "next_int(10) seed 1 first = 6")
	_check(ri2.next_int(1) == 0, "next_int(1) always 0")
	var rr := Mulberry32.new(1)
	_check(_approx(rr.range_float(0.8, 1.2), 0.8 + 0.4 * 0.6270739405881613, 1e-12), "range_float(0.8,1.2)")
	_check(not _approx(Mulberry32.new(1).next_float(), Mulberry32.new(2).next_float()), "different seeds differ")
	# 負數 seed 唔會爆
	var rn := Mulberry32.new(-7)
	var nv: float = rn.next_float()
	_check(nv >= 0.0 and nv < 1.0, "negative seed still in [0,1)")


# ---------------------------------------------------------------------------
func _test_initial_state() -> void:
	var s := _new_sim(7)
	var st = s.state
	_check(GameData.COLS == 26 and GameData.ROWS == 14 and GameData.TILE == 48.0, "lane 26x14 tile 48")
	_check(GameData.CANVAS_W == 1600.0 and GameData.CANVAS_H == 900.0, "canvas 1600x900")
	_check(GameData.LANE_X == 176.0 and GameData.LANE_Y == 56.0, "lane origin 176,56")
	_check(GameData.LANE_W == 1248.0 and GameData.LANE_H == 672.0, "lane size 1248x672")
	_check(st.players.size() == 4, "4 players")
	var ids := ["crimson", "azure", "verdant", "amber"]
	var diffs := ["", "normal", "hard", "easy"]
	for i in range(4):
		var p = st.players[i]
		_check(p.id == ids[i], "player id %d" % i)
		_check(p.index == i, "player index %d" % i)
		_check(p.is_ai == (i != 0), "is_ai %d" % i)
		_check(p.difficulty == diffs[i], "difficulty %d (got '%s')" % [i, p.difficulty])
		_check(p.gold == 150, "start gold %d" % i)
		_check(_approx(p.hp, 60.0), "start hp %d" % i)
		_check(p.income == 12, "start income %d" % i)
		_check(p.alive, "alive %d" % i)
		_check(p.aggression >= 0.8 - 1e-9 and p.aggression <= 1.2 + 1e-9, "aggression range %d" % i)
		_check(p.tower_cards.size() == 6 and p.monster_cards.size() == 6, "deck size %d" % i)
		_check(p.tower_stars.size() == 12 and p.monster_stars.size() == 12, "stars map size %d" % i)
	_check(st.players[0].tower_cards == GameData.DEFAULT_TOWER_DECK, "human default tower deck")
	_check(st.players[0].monster_cards == GameData.DEFAULT_MONSTER_DECK, "human default monster deck")
	for i in range(1, 4):
		var p = st.players[i]
		var seen := {}
		for id in p.tower_cards:
			_check(GameData.TOWER_ORDER.has(id) and not seen.has(id), "ai tower card valid %d" % i)
			seen[id] = true
		seen.clear()
		for id in p.monster_cards:
			_check(GameData.MONSTER_ORDER.has(id) and not seen.has(id), "ai monster card valid %d" % i)
			seen[id] = true
		for id in p.monster_cards:
			_check(int(p.monster_levels.get(id, 0)) == 1, "ai monster level 1")
	for id in GameData.TOWER_ORDER:
		_check(int(st.players[0].tower_stars[id]) == 1, "tower star 1: " + id)
	for id in GameData.MONSTER_ORDER:
		_check(int(st.players[0].monster_stars[id]) == 1, "monster star 1: " + id)
	_check(st.lanes.size() == 4, "4 lanes")
	for lane in st.lanes:
		_check(lane.dist[GameData.grid_idx(0, 7)] == 25, "start path length 25")
		_check(lane.dist[GameData.grid_idx(25, 7)] == 0, "exit dist 0")
	_check(st.next_income_at == 20.0 and st.next_safe_wave_at == 45.0, "timers 20 / 45")
	_check(st.status == "running" and st.winner == null, "status running")
	var path: Array = s.trace_path(0)
	_check(path.size() == 26, "trace_path straight size 26 (got %d)" % path.size())
	if path.size() == 26:
		_check(path[0] == Vector2i(0, 7) and path[25] == Vector2i(25, 7), "trace_path endpoints")
	# 4 條 lane 初始一樣
	for li in range(1, 4):
		_check(s.trace_path(li) == path, "lane %d same initial path" % li)
	# 同 seed 同 set 局（包括 aggression 同 AI 牌組）
	var s2 := _new_sim(7)
	var same := true
	for i in range(4):
		if s2.state.players[i].aggression != st.players[i].aggression \
				or s2.state.players[i].tower_cards != st.players[i].tower_cards \
				or s2.state.players[i].monster_cards != st.players[i].monster_cards:
			same = false
	_check(same, "same seed same setup")
	# 唔同 seed 有唔同 set 局
	var s3 := _new_sim(8)
	var any_diff := false
	for i in range(4):
		if s3.state.players[i].tower_cards != st.players[i].tower_cards \
				or s3.state.players[i].aggression != st.players[i].aggression:
			any_diff = true
	_check(any_diff, "different seed differs")
	# 自訂牌組 + 星級經 options 傳入
	var s4 := _new_sim(9, {
		"deck": {"tower_cards": ["sniper", "flame", "amplifier", "armorBreaker", "vault", "twin"], "monster_cards": ["healer", "bomber", "berserker", "colossus", "warlord", "splitter"]},
		"tower_stars": {"sniper": 3},
		"monster_stars": {"healer": 2},
	})
	_check(s4.state.players[0].tower_cards[0] == "sniper", "options deck applied")
	_check(int(s4.state.players[0].tower_stars["sniper"]) == 3, "options tower stars applied")
	_check(int(s4.state.players[0].monster_stars["healer"]) == 2, "options monster stars applied")
	_check(int(s4.state.players[0].monster_levels.get("colossus", 0)) == 1, "monster levels built from custom deck")
	_check(not s4.state.players[0].monster_levels.has("grunt"), "old deck level removed")


# ---------------------------------------------------------------------------
func _test_board_and_build() -> void:
	var s := _new_sim(3)
	var st = s.state
	var p = st.players[0]
	var r: Dictionary = s.apply_action("crimson", {"kind": "build", "tower_type": "arrow", "col": 5, "row": 7})
	_check(r.get("ok", false), "build arrow ok")
	_check(p.gold == 110, "build deducted 40 gold (gold=%d)" % p.gold)
	_check(st.towers.size() == 1, "tower exists")
	var tower = st.towers[0]
	_check(tower.type == "arrow" and tower.level == 1 and tower.owner == "crimson" and tower.lane == 0, "tower fields")
	_check(_approx(tower.hp, 160.0) and _approx(tower.max_hp, 160.0), "tower hp 160")
	_check(tower.col == 5 and tower.row == 7, "tower pos")
	_check(s.is_blocked(st.lanes[0], 5, 7), "lane blocked")
	_check(s.path_length(0) == 27, "detour path length 27 (got %d)" % s.path_length(0))
	var path: Array = s.trace_path(0)
	_check(path.size() == 28, "detour trace size 28 (got %d)" % path.size())
	_check(not path.has(Vector2i(5, 7)), "trace avoids tower cell")
	var contiguous := true
	for i in range(1, path.size()):
		var a: Vector2i = path[i - 1]
		var b: Vector2i = path[i]
		if absi(a.x - b.x) + absi(a.y - b.y) != 1:
			contiguous = false
	_check(contiguous, "trace steps are 4-neighbour")
	var events: Array = s.drain_events()
	_check(_events_named(events, "towerBuilt").size() == 1, "towerBuilt event")
	# 重複格
	r = s.apply_action("crimson", {"kind": "build", "tower_type": "arrow", "col": 5, "row": 7})
	_check(not r.get("ok", true) and r.get("reason", "") == "occupied", "occupied reason")
	_check(p.gold == 110, "occupied no gold change")
	# 每個玩家只可以喺自己 lane 起塔（apply_action 用自己嘅 lane）
	var azure = st.players[1]
	azure.tower_cards.append("arrow")
	r = s.apply_action("azure", {"kind": "build", "tower_type": "arrow", "col": 6, "row": 7})
	_check(r.get("ok", false), "azure builds on own lane 1")
	_check(_tower(s, 1, 6, 7) != null, "azure tower on lane 1")
	_check(st.lanes[0].dist[GameData.grid_idx(6, 7)] != GameData.INF, "azure tower didn't block lane 0")
	# 禁建區
	for cell in [Vector2i(0, 7), Vector2i(1, 7), Vector2i(1, 6), Vector2i(24, 8), Vector2i(25, 7), Vector2i(24, 6)]:
		r = s.apply_action("crimson", {"kind": "build", "tower_type": "arrow", "col": cell.x, "row": cell.y})
		_check(r.get("reason", "") == "noBuildZone", "noBuildZone %s" % str(cell))
	# 越界
	r = s.apply_action("crimson", {"kind": "build", "tower_type": "arrow", "col": -1, "row": 7})
	_check(r.get("reason", "") == "outOfBounds", "outOfBounds col")
	r = s.apply_action("crimson", {"kind": "build", "tower_type": "arrow", "col": 5, "row": 14})
	_check(r.get("reason", "") == "outOfBounds", "outOfBounds row")
	# 唔喺牌組
	p.tower_cards.erase("sniper")
	p.gold = 1000
	r = s.apply_action("crimson", {"kind": "build", "tower_type": "sniper", "col": 6, "row": 6})
	_check(r.get("reason", "") == "notInDeck", "notInDeck reason")
	_check(p.gold == 1000, "notInDeck no gold change")
	# 金唔夠
	p.gold = 39
	r = s.apply_action("crimson", {"kind": "build", "tower_type": "arrow", "col": 6, "row": 6})
	_check(r.get("reason", "") == "gold", "gold reason build")
	_check(p.gold == 39, "failed build keeps gold")
	# 未知類型
	p.gold = 100
	p.tower_cards.append("nonexistent")
	r = s.apply_action("crimson", {"kind": "build", "tower_type": "nonexistent", "col": 6, "row": 6})
	_check(not r.get("ok", true), "unknown tower rejected")
	# 封路：填滿成列留 row 7，再補 row 7 → wouldBlock
	var s2 := _new_sim(4)
	var p2 = s2.state.players[0]
	p2.gold = 10000
	var wall_ok := true
	for row in range(GameData.ROWS):
		if row == 7:
			continue
		if not _build(s2, 0, "arrow", 5, row).get("ok", false):
			wall_ok = false
	_check(wall_ok, "wall cells build ok")
	_check(s2.path_length(0) == 25, "wall with gap still passable straight (len=%d)" % s2.path_length(0))
	_check(s2.state.towers.size() == 13, "13 wall towers")
	r = s2.apply_action("crimson", {"kind": "build", "tower_type": "arrow", "col": 5, "row": 7})
	_check(r.get("reason", "") == "wouldBlock", "wouldBlock reason (got %s)" % str(r.get("reason", "")))
	_check(s2.path_length(0) == 25 and s2.state.towers.size() == 13, "wouldBlock unchanged")
	_check(p2.gold == 10000 - 13 * 40, "wouldBlock no gold charged (gold=%d)" % p2.gold)
	# can_place 直接查
	var cp: Dictionary = s2.can_place(s2.state.lanes[0], "crimson", 5, 7)
	_check(not cp.get("ok", true) and cp.get("reason", "") == "wouldBlock", "can_place wouldBlock")
	cp = s2.can_place(s2.state.lanes[0], "crimson", 5, 6)
	_check(not cp.get("ok", true) and cp.get("reason", "") == "occupied", "can_place occupied")
	cp = s2.can_place(s2.state.lanes[1], "crimson", 5, 5)
	_check(not cp.get("ok", true) and cp.get("reason", "") == "notOwner", "can_place notOwner")
	cp = s2.can_place(s2.state.lanes[0], "crimson", 1, 6)
	_check(not cp.get("ok", true) and cp.get("reason", "") == "noBuildZone", "can_place noBuildZone near entry")
	cp = s2.can_place(s2.state.lanes[0], "crimson", 24, 8)
	_check(not cp.get("ok", true) and cp.get("reason", "") == "noBuildZone", "can_place noBuildZone near exit")
	cp = s2.can_place(s2.state.lanes[0], "crimson", 26, 0)
	_check(not cp.get("ok", true) and cp.get("reason", "") == "outOfBounds", "can_place outOfBounds")
	cp = s2.can_place(s2.state.lanes[0], "crimson", 2, 0)
	_check(cp.get("ok", false), "can_place corner (2,0) ok")
	cp = s2.can_place(s2.state.lanes[0], "crimson", 0, 0)
	_check(cp.get("ok", false), "can_place (0,0) outside the no-build strip ok")
	# 每條 lane 互相獨立
	var s3 := _new_sim(5)
	_build(s3, 0, "arrow", 10, 7)
	_check(s3.path_length(0) == 27, "lane 0 blocked")
	_check(s3.path_length(1) == 25 and s3.path_length(2) == 25 and s3.path_length(3) == 25, "other lanes unaffected")


# ---------------------------------------------------------------------------
func _test_upgrade_and_sell() -> void:
	var s := _new_sim(10)
	var p = s.state.players[0]
	_build(s, 0, "arrow", 5, 7)
	_check(p.gold == 150 - 40, "build deducted 40 (gold=%d)" % p.gold)
	var tower = _tower(s, 0, 5, 7)
	p.gold = 1000
	var r: Dictionary = s.apply_action("crimson", {"kind": "upgrade", "tower_id": tower.id})
	_check(r.get("ok", false), "upgrade lv2 ok")
	_check(tower.level == 2, "tower level 2")
	_check(p.gold == 1000 - 72, "upgrade lv2 cost 72 (gold=%d)" % p.gold)
	_check(_approx(tower.max_hp, 240.0) and _approx(tower.hp, 240.0), "lv2 hp 240")
	r = s.apply_action("crimson", {"kind": "upgrade", "tower_id": tower.id})
	_check(r.get("ok", false) and tower.level == 3, "upgrade lv3 ok")
	_check(p.gold == 1000 - 72 - 104, "upgrade lv3 cost 104")
	_check(_approx(tower.max_hp, 320.0), "lv3 hp 320")
	_check(_approx(s.tower_damage(tower), 11.0 * 2.3), "lv3 damage")
	r = s.apply_action("crimson", {"kind": "upgrade", "tower_id": tower.id})
	_check(r.get("reason", "") == "maxLevel", "1★ max level 3")
	# 升級過唔賣得
	r = s.apply_action("crimson", {"kind": "sell", "tower_id": tower.id})
	_check(r.get("reason", "") == "sellLocked", "sellLocked after upgrade")
	# lv1 可以賣，退 floor(cost*0.5)
	_build(s, 0, "cannon", 8, 7)
	p.gold = 500
	var t2 = _tower(s, 0, 8, 7)
	r = s.apply_action("crimson", {"kind": "sell", "tower_id": t2.id})
	var ev: Array = s.drain_events()
	_check(r.get("ok", false), "sell lv1 ok")
	_check(p.gold == 500 + 37, "sell refund floor(75*0.5)=37 (gold=%d)" % p.gold)
	_check(_tower(s, 0, 8, 7) == null, "sold tower removed")
	_check(not s.is_blocked(s.state.lanes[0], 8, 7), "sold cell unblocked")
	_check(_events_named(ev, "towerDestroyed").size() == 1, "towerDestroyed event on sell")
	_check(s.path_length(0) == 27, "path keeps detour from remaining arrow")
	r = s.apply_action("crimson", {"kind": "sell", "tower_id": 99999})
	_check(r.get("reason", "") == "notFound", "sell unknown tower")
	r = s.apply_action("azure", {"kind": "sell", "tower_id": tower.id})
	_check(r.get("reason", "") == "notFound", "sell other's tower notFound")
	r = s.apply_action("crimson", {"kind": "upgrade", "tower_id": 99999})
	_check(r.get("reason", "") == "notFound", "upgrade unknown tower")
	r = s.apply_action("azure", {"kind": "upgrade", "tower_id": tower.id})
	_check(r.get("reason", "") == "notFound", "upgrade other's tower")
	# 金唔夠升級
	var s2 := _new_sim(11)
	_build(s2, 0, "arrow", 5, 7)
	var t3 = _tower(s2, 0, 5, 7)
	s2.state.players[0].gold = 10
	r = s2.apply_action("crimson", {"kind": "upgrade", "tower_id": t3.id})
	_check(r.get("reason", "") == "gold" and t3.level == 1, "upgrade gold reason")
	_check(s2.state.players[0].gold == 10, "failed upgrade no gold change")
	# 3★ 可以升到 Lv4
	var s3 := _new_sim(12, {"tower_stars": {"arrow": 3}})
	var p3 = s3.state.players[0]
	_build(s3, 0, "arrow", 5, 7)
	var t4 = _tower(s3, 0, 5, 7)
	_check(_approx(t4.max_hp, round(160.0 * 1.3)), "3★ lv1 hp 208")
	p3.gold = 10000
	for lv in [2, 3, 4]:
		r = s3.apply_action("crimson", {"kind": "upgrade", "tower_id": t4.id})
		_check(r.get("ok", false) and t4.level == lv, "3★ upgrade to lv%d" % lv)
	_check(p3.gold == 10000 - 72 - 104 - 136, "3★ upgrade costs 72/104/136 (gold=%d)" % p3.gold)
	r = s3.apply_action("crimson", {"kind": "upgrade", "tower_id": t4.id})
	_check(r.get("reason", "") == "maxLevel", "3★ max level 4")
	_check(_approx(s3.tower_damage(t4), 11.0 * 3.0 * 1.3), "3★ lv4 damage 42.9")
	_check(_approx(t4.max_hp, round(160.0 * 2.5 * 1.3)), "3★ lv4 hp 520")
	# 2★
	var s5 := _new_sim(14, {"tower_stars": {"cannon": 2}})
	_build(s5, 0, "cannon", 5, 7)
	var t5 = _tower(s5, 0, 5, 7)
	_check(_approx(t5.max_hp, round(130.0 * 1.15)), "2★ cannon hp 150")
	_check(_approx(s5.tower_damage(t5), 30.0 * 1.15), "2★ cannon damage 34.5")
	_check(_approx(s5.tower_range(t5), 3.0), "lv1 range base")
	# 升級後塔血回滿
	t5.hp = 5.0
	s5.state.players[0].gold = 1000
	r = s5.apply_action("crimson", {"kind": "upgrade", "tower_id": t5.id})
	_check(r.get("ok", false) and _approx(t5.hp, t5.max_hp), "upgrade refills hp")
	_check(_approx(s5.tower_range(t5), 3.3), "lv2 range +0.3")
	var ev5: Array = s5.drain_events()
	_check(_events_named(ev5, "towerUpgraded").size() == 1 and _events_named(ev5, "towerUpgraded")[0].get("tower_id", -1) == t5.id, "towerUpgraded event")


# ---------------------------------------------------------------------------
func _test_income_and_vault() -> void:
	var s := _new_sim(20)
	var p = s.state.players[0]
	var events: Array = _advance(s, 19.0)
	_check(p.gold == 150, "no income before 20s")
	_check(s.state.tick == 0, "tick 0 before 20s")
	events = _advance(s, 1.1)
	_check(p.gold == 162, "income +12 at 20s (got %d)" % p.gold)
	_check(s.state.tick == 1, "tick 1 after 20s")
	var inc: Array = _events_named(events, "income")
	_check(inc.size() == 4, "income event per alive player (got %d)" % inc.size())
	_check(inc.size() > 0 and int(inc[0].get("amount", 0)) == 12 and inc[0].get("player", "") == "crimson", "income event payload")
	_advance(s, 20.0)
	_check(p.gold == 174, "second income at 40s (got %d)" % p.gold)
	_check(s.state.tick == 2, "tick 2 after 40s")
	# 死咗唔收錢
	s.state.players[1].alive = false
	s.state.players[1].hp = 0.0
	s.state.status = "running"
	events = _advance(s, 20.0)
	inc = _events_named(events, "income")
	_check(inc.size() == 3, "dead player gets no income (got %d events)" % inc.size())
	# 金庫塔
	var s2 := _new_sim(21)
	var p2 = s2.state.players[0]
	p2.tower_cards.append("vault")
	p2.gold = 1000
	_check(s2.apply_action("crimson", {"kind": "build", "tower_type": "vault", "col": 5, "row": 7}).get("ok", false), "build vault")
	s2.drain_events()
	_check(p2.gold == 925, "vault cost 75")
	_check(s2.vault_income_bonus(p2) == 5, "vault bonus 5")
	_check(s2.income_per_tick(p2) == 17, "income per tick 17")
	var vt = _tower(s2, 0, 5, 7)
	p2.gold = 1000
	_check(s2.apply_action("crimson", {"kind": "upgrade", "tower_id": vt.id}).get("ok", false), "upgrade vault")
	s2.drain_events()
	_check(s2.vault_income_bonus(p2) == 7, "vault lv2 bonus 7 (got %d)" % s2.vault_income_bonus(p2))
	_check(s2.income_per_tick(p2) == 19, "income per tick 19")
	# 收入結算包埋金庫
	p2.gold = 0
	_advance(s2, 20.5)
	_check(p2.gold == 19, "vault income paid at tick (got %d)" % p2.gold)
	# 賽道主人死咗 → 金庫唔計
	p2.alive = false
	_check(s2.vault_income_bonus(p2) == 0, "dead lane owner no vault bonus")
	# 多座金庫疊加
	var s3 := _new_sim(22)
	_build(s3, 0, "vault", 5, 7)
	_build(s3, 0, "vault", 5, 8)
	_check(s3.vault_income_bonus(s3.state.players[0]) == 10, "two vaults +10")
	# 金庫只幫自己主人（喺自己 lane）
	var s3b := _new_sim(23)
	_build(s3b, 1, "vault", 5, 7)
	_check(s3b.vault_income_bonus(s3b.state.players[0]) == 0, "other's vault doesn't help")
	_check(s3b.vault_income_bonus(s3b.state.players[1]) == 5, "owner gets vault bonus")
	# 召喚加收入
	var s4 := _new_sim(24)
	var p4 = s4.state.players[0]
	_check(s4.apply_action("crimson", {"kind": "summon", "monster_type": "grunt"}).get("ok", false), "summon grunt ok")
	_check(p4.income == 13, "summon grunt income +1")
	_advance(s4, 20.1)
	_check(p4.gold == 150 - 6 + 13, "income includes monster income (got %d)" % p4.gold)


# ---------------------------------------------------------------------------
func _test_summon() -> void:
	var s := _new_sim(30)
	var p = s.state.players[0]
	var r: Dictionary = s.apply_action("crimson", {"kind": "summon", "monster_type": "grunt"})
	var events: Array = s.drain_events()
	_check(r.get("ok", false), "summon default ok")
	_check(p.gold == 144, "summon cost 6")
	_check(p.income == 13, "summon income +1")
	_check(s.state.monsters.size() == 1, "monster spawned")
	var m = s.state.monsters[0]
	_check(m.type == "grunt" and m.owner == "crimson" and m.lane == 1, "default target next clockwise (azure)")
	_check(m.x >= 0.5 and m.x <= 0.7, "spawn x in range (%.3f)" % m.x)
	_check(m.y >= 7.2 - 1e-9 and m.y <= 7.8 + 1e-9, "spawn y in range (%.3f)" % m.y)
	_check(_approx(m.hp, 45.0) and m.alive and m.revealed, "grunt hp/alive")
	var ev_s: Array = _events_named(events, "summoned")
	_check(ev_s.size() == 1 and ev_s[0].get("victim", "") == "azure" and ev_s[0].get("monster_type", "") == "grunt" and ev_s[0].get("player", "") == "crimson", "summoned event")
	# 指定目標
	r = s.apply_action("crimson", {"kind": "summon", "monster_type": "runner", "target": "verdant"})
	var ev2: Array = s.drain_events()
	_check(r.get("ok", false) and s.state.monsters[1].lane == 2, "summon explicit target verdant")
	_check(s.state.monsters[1].type == "runner", "runner spawned")
	_check(p.gold == 144 - 12 and p.income == 15, "runner cost 12 income +2")
	_check(_events_named(ev2, "summoned")[0].get("victim", "") == "verdant", "explicit target event victim")
	# 目標已死
	s.state.players[2].alive = false
	s.state.players[1].alive = false
	r = s.apply_action("crimson", {"kind": "summon", "monster_type": "grunt", "target": "verdant"})
	_check(r.get("reason", "") == "noTarget", "dead target noTarget")
	_check(p.gold == 132, "failed summon no gold change")
	# 預設目標跳過已死玩家（azure、verdant 死 → amber）
	r = s.apply_action("crimson", {"kind": "summon", "monster_type": "grunt"})
	s.drain_events()
	_check(r.get("ok", false) and s.state.monsters[2].lane == 3, "default target skips dead -> amber")
	# 全部對手死晒 → nextIndex(from)（照參考實作）
	s.state.players[3].alive = false
	_check(s.target_lane_index("crimson") == 1, "all others dead -> nextIndex")
	r = s.apply_action("crimson", {"kind": "summon", "monster_type": "grunt"})
	s.drain_events()
	_check(r.get("ok", false) and s.state.monsters[3].lane == 1, "summon into dead next lane when alone")
	# 唔喺牌組
	r = s.apply_action("crimson", {"kind": "summon", "monster_type": "colossus"})
	_check(r.get("reason", "") == "notInDeck", "summon notInDeck")
	# 金唔夠
	p.gold = 5
	r = s.apply_action("crimson", {"kind": "summon", "monster_type": "grunt"})
	_check(r.get("reason", "") == "gold", "summon gold reason")
	# target 自己合法
	p.gold = 100
	r = s.apply_action("crimson", {"kind": "summon", "monster_type": "grunt", "target": "crimson"})
	s.drain_events()
	_check(r.get("ok", false) and s.state.monsters[4].lane == 0, "summon target self allowed")
	# 已淘汰玩家唔可以出手
	r = s.apply_action("azure", {"kind": "summon", "monster_type": "grunt"})
	_check(not r.get("ok", true), "dead player action rejected")
	# 未知 action
	r = s.apply_action("crimson", {"kind": "nope"})
	_check(not r.get("ok", true), "unknown action kind rejected")
	# 怪獸升級
	var s2 := _new_sim(31)
	var p2 = s2.state.players[0]
	var r2: Dictionary = s2.apply_action("crimson", {"kind": "upgradeMonster", "monster_type": "grunt"})
	var ev3: Array = s2.drain_events()
	_check(r2.get("ok", false), "upgradeMonster ok")
	_check(int(p2.monster_levels["grunt"]) == 2, "monster level 2")
	_check(p2.gold == 150 - 9, "grunt lv2 cost 9")
	var up_ev: Array = _events_named(ev3, "monsterUpgraded")
	_check(up_ev.size() == 1 and up_ev[0].get("monster_type", "") == "grunt" and int(up_ev[0].get("level", 0)) == 2, "monsterUpgraded event")
	r2 = s2.apply_action("crimson", {"kind": "summon", "monster_type": "grunt"})
	s2.drain_events()
	_check(r2.get("ok", false) and int(s2.state.monsters[0].level) == 2, "spawn uses monster level 2")
	_check(_approx(s2.state.monsters[0].max_hp, round(45.0 * 1.35)), "lv2 grunt hp 61")
	_check(_approx(s2.state.monsters[0].hp, round(45.0 * 1.35)), "lv2 grunt current hp")
	_check(_approx(s2.state.monsters[0].max_shield, 0.0), "grunt no shield")
	p2.gold = 1000
	r2 = s2.apply_action("crimson", {"kind": "upgradeMonster", "monster_type": "grunt"})
	_check(r2.get("ok", false) and int(p2.monster_levels["grunt"]) == 3, "monster level 3")
	_check(p2.gold == 1000 - round(6 * 2.2), "grunt lv3 cost 13")
	r2 = s2.apply_action("crimson", {"kind": "upgradeMonster", "monster_type": "grunt"})
	_check(r2.get("reason", "") == "maxLevel", "1★ monster max level 3")
	r2 = s2.apply_action("crimson", {"kind": "upgradeMonster", "monster_type": "colossus"})
	_check(r2.get("reason", "") == "notInDeck", "upgradeMonster notInDeck")
	p2.gold = 0
	r2 = s2.apply_action("crimson", {"kind": "upgradeMonster", "monster_type": "grunt"})
	_check(r2.get("ok", true) == false, "upgradeMonster capped before gold check")
	# 3★ 怪獸可以升到 Lv4
	var s3 := _new_sim(32, {"monster_stars": {"grunt": 3}})
	var p3 = s3.state.players[0]
	p3.gold = 10000
	for lv in [2, 3, 4]:
		r2 = s3.apply_action("crimson", {"kind": "upgradeMonster", "monster_type": "grunt"})
		_check(r2.get("ok", false) and int(p3.monster_levels["grunt"]) == lv, "3★ monster upgrade lv%d" % lv)
	_check(p3.gold == 10000 - 9 - 13 - 18, "3★ grunt upgrade costs 9/13/18 (gold=%d)" % p3.gold)
	r2 = s3.apply_action("crimson", {"kind": "upgradeMonster", "monster_type": "grunt"})
	_check(r2.get("reason", "") == "maxLevel", "3★ monster max level 4")
	r2 = s3.apply_action("crimson", {"kind": "summon", "monster_type": "grunt"})
	s3.drain_events()
	var m4 = s3.state.monsters[0]
	_check(_approx(m4.max_hp, round(45.0 * 2.2 * 1.3)), "lv4 3★ grunt hp 129")
	_check(_approx(GameData.monster_speed_of("grunt", 4), 1.4 * 1.15, 1e-9), "lv4 speed x1.15")
	_check(_approx(GameData.monster_armor_of("brute", 3), 3.0 + 2.0, 1e-9), "lv3 armor +2")


# ---------------------------------------------------------------------------
func _test_movement_leak_siege() -> void:
	# 移動：沿路場行
	var s := _new_sim(40)
	var m = s.spawn_monster_at("crimson", 0, "grunt", 0.5, 7.5)
	s.drain_events()
	_advance(s, 1.0)
	_check(_approx(m.x, 0.5 + 1.4, 0.01), "grunt moves 1.4 tiles/s (x=%.3f)" % m.x)
	_check(_approx(m.y, 7.5, 0.01), "grunt stays row 7")
	_check(m.lane == 0 and m.alive, "grunt alive on lane 0")
	# 漏怪扣血（生成位置夾喺 x<=25，要行到 x>=25.5 先算漏）
	var s2 := _new_sim(41)
	s2.state.players[0].hp = 60.0
	var runner_leak = s2.spawn_monster_at("azure", 0, "runner", 25.4, 7.5)
	_check(_approx(runner_leak.x, 25.0), "spawn x clamped to 25.0 (got %.2f)" % runner_leak.x)
	s2.drain_events()
	var events: Array = _advance(s2, 0.5)
	var leaks: Array = _events_named(events, "leak")
	_check(_approx(s2.state.players[0].hp, 59.0), "leak -1 hp (got %.2f)" % s2.state.players[0].hp)
	_check(leaks.size() == 1, "leak event (got %d)" % leaks.size())
	if leaks.size() == 1:
		_check(leaks[0].get("victim", "") == "crimson" and int(leaks[0].get("damage", 0)) == 1, "leak event payload")
	_check(s2.state.monsters.is_empty(), "leaked monster removed")
	# 重甲漏怪扣 2
	var s3 := _new_sim(42)
	s3.state.players[0].hp = 20.0
	s3.spawn_monster_at("azure", 0, "brute", 25.4, 7.5)
	s3.drain_events()
	_advance(s3, 0.7)
	_check(_approx(s3.state.players[0].hp, 18.0), "brute leak -2 hp (hp=%.2f)" % s3.state.players[0].hp)
	# 破城：行到塔附近就停低拆塔
	var s4 := _new_sim(43)
	_build(s4, 0, "arrow", 5, 7)
	var tower = _tower(s4, 0, 5, 7)
	var ram = s4.spawn_monster_at("azure", 0, "ram", 4.6, 7.5)
	s4.drain_events()
	s4.step()
	s4.drain_events()
	_check(_approx(tower.hp, 145.0), "ram hits tower for 15 (hp=%.1f)" % tower.hp)
	_check(_approx(ram.x, 4.6), "ram stops to siege (x=%.4f)" % ram.x)
	_check(ram.target_tower_id == tower.id, "ram target tower id")
	_check(_approx(ram.attack_cooldown, 1.0), "ram attack cooldown 1.0")
	# 行遠少少就唔打
	var s5 := _new_sim(44)
	_build(s5, 0, "arrow", 5, 7)
	var t5 = _tower(s5, 0, 5, 7)
	var ram5 = s5.spawn_monster_at("azure", 0, "ram", 3.0, 7.5)
	s5.step()
	s5.drain_events()
	_check(_approx(t5.hp, 160.0), "ram out of reach no damage")
	_check(ram5.x > 3.0, "ram moves when no tower in reach")
	_check(ram5.target_tower_id == -1, "ram no target out of reach")
	# 拆爆塔
	tower.hp = 10.0
	events = _advance(s4, 1.2)
	_check(_tower(s4, 0, 5, 7) == null, "ram destroys tower")
	_check(_events_named(events, "towerDestroyed").size() == 1, "towerDestroyed event by ram")
	_check(not s4.is_blocked(s4.state.lanes[0], 5, 7), "ram freed cell")
	_check(s4.path_length(0) == 25, "path back to 25")
	_check(ram.target_tower_id == -1, "ram clears target after destroy")
	# 破城只打自己 lane 嘅塔
	var s6 := _new_sim(45)
	_build(s6, 1, "arrow", 5, 7)
	var t6 = _tower(s6, 1, 5, 7)
	var ram6 = s6.spawn_monster_at("azure", 0, "ram", 4.6, 7.5)
	s6.step()
	s6.drain_events()
	_check(_approx(t6.hp, 160.0), "ram ignores other lane tower")
	_check(ram6.x > 4.6, "ram on empty lane keeps moving")
	# 移動揀最短路線（繞過塔）
	var s7 := _new_sim(46)
	_build(s7, 0, "arrow", 5, 7)
	var m7 = s7.spawn_monster_at("crimson", 0, "grunt", 4.5, 7.5)
	s7.drain_events()
	_advance(s7, 1.5)
	# 4.5 格係塔左邊：要向上或下繞，y 應該離開 7.5
	_check(m7.alive and absf(m7.y - 7.5) > 0.2, "grunt detours around tower (x=%.2f y=%.2f)" % [m7.x, m7.y])


# ---------------------------------------------------------------------------
func _test_combat_basics() -> void:
	# 箭塔傷害、擊殺、賞金
	var s := _new_sim(50)
	_build(s, 0, "arrow", 5, 7)
	var tower = _tower(s, 0, 5, 7)
	var g = s.spawn_monster_at("azure", 0, "grunt", 6.0, 7.5)
	s.drain_events()
	var p = s.state.players[0]
	var gold_before: int = p.gold
	var events: Array = _step_once(s)
	_check(_approx(g.hp, 34.0), "arrow deals 11 to grunt (hp=%.2f)" % g.hp)
	_check(_approx(tower.cooldown, 0.7, 1e-6), "arrow cooldown 0.7")
	var shots: Array = _events_named(events, "shot")
	_check(shots.size() == 1 and shots[0].get("tower_type", "") == "arrow" and int(shots[0].get("tower_id", -1)) == tower.id, "shot event arrow")
	if shots.size() == 1:
		_check(_approx(float(shots[0]["x"]), g.x, 1e-9) and _approx(float(shots[0]["y"]), g.y, 1e-9), "shot event target pos")
		_check(int(shots[0].get("lane", -1)) == 0 and int(shots[0].get("col", -1)) == 5 and int(shots[0].get("row", -1)) == 7, "shot event tower pos")
	# 一擊即殺 + 賞金（g2 行前啲，所以係「最前」目標）
	var g2 = s.spawn_monster_at("azure", 0, "grunt", 7.0, 7.5)
	g2.hp = 5.0
	s.drain_events()
	tower.cooldown = 0.0
	events = _step_once(s)
	_check(not g2.alive, "arrow kills low hp grunt")
	_check(p.gold == gold_before + 4, "kill bounty +4 (gold=%d)" % p.gold)
	var kills: Array = _events_named(events, "kill")
	_check(kills.size() == 1, "one kill event")
	if kills.size() == 1:
		_check(kills[0].get("defender", "") == "crimson" and int(kills[0].get("bounty", 0)) == 4 and kills[0].get("monster_type", "") == "grunt" and kills[0].get("owner", "") == "azure" and int(kills[0].get("lane", -1)) == 0, "kill event payload")
	# 防護：重甲 3 → 11-3=8
	var s2 := _new_sim(51)
	_build(s2, 0, "arrow", 5, 7)
	var brute = s2.spawn_monster_at("azure", 0, "brute", 6.0, 7.5)
	s2.drain_events()
	s2.step()
	s2.drain_events()
	_check(_approx(brute.hp, 192.0), "brute armor 3: 11-3=8 (hp=%.2f)" % brute.hp)
	# 護甲最少打 1 + 免疫減速
	var s3 := _new_sim(52)
	_build(s3, 0, "frost", 5, 7)
	var col = s3.spawn_monster_at("azure", 0, "colossus", 6.0, 7.5)
	s3.drain_events()
	s3.step()
	s3.drain_events()
	_check(_approx(col.hp, 519.0), "min damage 1 vs high armor (hp=%.2f)" % col.hp)
	_check(col.slow_until == 0.0 and col.slow_pct == 0.0, "unslowable not slowed")
	# 範圍外唔射
	var s4 := _new_sim(53)
	_build(s4, 0, "arrow", 5, 7)
	var far = s4.spawn_monster_at("azure", 0, "colossus", 10.0, 7.5)
	s4.drain_events()
	events = _step_once(s4)
	_check(_events_named(events, "shot").is_empty(), "no shot out of range")
	_check(_approx(far.hp, 520.0), "far monster untouched")
	# 死咗嘅 lane 主人，座塔唔會射
	var s5 := _new_sim(54)
	_build(s5, 0, "arrow", 5, 7)
	var m5 = s5.spawn_monster_at("crimson", 0, "grunt", 6.0, 7.5)
	s5.state.players[0].alive = false
	s5.drain_events()
	s5._reveal_targets()
	s5._update_combat(GameData.FIXED_DT)
	events = s5.drain_events()
	_check(_events_named(events, "shot").is_empty() and _approx(m5.hp, 45.0), "dead lane owner tower doesn't fire")
	# 塔被打爆之後唔再射
	var s6 := _new_sim(55)
	_build(s6, 0, "arrow", 5, 7)
	var t6 = _tower(s6, 0, 5, 7)
	t6.hp = 1.0
	var g6 = s6.spawn_monster_at("azure", 0, "bomber", 5.0, 7.5)
	g6.hp = 1.0
	s6.drain_events()
	events = _advance(s6, 0.1)
	_check(_tower(s6, 0, 5, 7) == null, "bomb kills tower after arrow shot kills bomber? tower gone")
	# 箭塔射程 3.5 邊界：3.4 打得中、3.6 打唔中
	var s7 := _new_sim(56)
	_build(s7, 0, "arrow", 5, 7)
	var in_r = s7.spawn_monster_at("azure", 0, "grunt", 8.8, 7.5)   # 中心距離 3.3
	var out_r = s7.spawn_monster_at("azure", 0, "grunt", 9.2, 7.5)  # 開始 3.7 → 行一步 3.65
	s7.drain_events()
	s7.step()
	s7.drain_events()
	_check(_approx(in_r.hp, 34.0), "target at 3.3 in range (hp=%.1f)" % in_r.hp)
	_check(_approx(out_r.hp, 45.0), "target at 3.65 out of range (hp=%.1f)" % out_r.hp)


# ---------------------------------------------------------------------------
func _test_targeting_aoe_specials() -> void:
	# 狙擊塔揀最高 HP
	var s := _new_sim(60)
	_build(s, 0, "sniper", 5, 7)
	var a = s.spawn_monster_at("azure", 0, "grunt", 6.2, 7.5)
	var b = s.spawn_monster_at("azure", 0, "grunt", 7.5, 7.5)
	b.hp = 70.0
	b.max_hp = 70.0
	s.drain_events()
	s.step()
	s.drain_events()
	_check(_approx(b.hp, 15.0), "sniper picks strongest 70→15 (got %.1f)" % b.hp)
	_check(_approx(a.hp, 45.0), "sniper leaves weaker untouched (got %.1f)" % a.hp)
	# 箭塔揀最接近出口
	var s2 := _new_sim(61)
	_build(s2, 0, "arrow", 5, 7)
	var near = s2.spawn_monster_at("azure", 0, "grunt", 6.0, 7.5)
	var far2 = s2.spawn_monster_at("azure", 0, "grunt", 8.0, 7.5)
	s2.drain_events()
	s2.step()
	s2.drain_events()
	_check(_approx(far2.hp, 34.0) and _approx(near.hp, 45.0), "arrow targets one furthest along path (far=%.1f near=%.1f)" % [far2.hp, near.hp])
	# 雙管塔打 2 個目標
	var s3 := _new_sim(62)
	_build(s3, 0, "twin", 5, 7)
	var t_a = s3.spawn_monster_at("azure", 0, "grunt", 6.0, 7.5)
	var t_b = s3.spawn_monster_at("azure", 0, "grunt", 7.0, 7.5)
	var t_c = s3.spawn_monster_at("azure", 0, "grunt", 7.8, 7.5)
	s3.drain_events()
	s3.step()
	s3.drain_events()
	_check(_approx(t_b.hp, 36.0) and _approx(t_c.hp, 36.0), "twin hits 2 front targets for 9 (%.1f, %.1f)" % [t_b.hp, t_c.hp])
	_check(_approx(t_a.hp, 45.0), "twin leaves rear target alone (hp=%.1f)" % t_a.hp)
	# 砲塔濺射揀最密嗰堆
	var s4 := _new_sim(63)
	_build(s4, 0, "cannon", 5, 7)
	var c1 = s4.spawn_monster_at("azure", 0, "grunt", 7.2, 7.5)
	var c2 = s4.spawn_monster_at("azure", 0, "grunt", 7.5, 7.5)
	var c3 = s4.spawn_monster_at("azure", 0, "grunt", 7.8, 7.5)
	var c4 = s4.spawn_monster_at("azure", 0, "grunt", 3.0, 7.5)
	s4.drain_events()
	s4.step()
	s4.drain_events()
	_check(_approx(c1.hp, 15.0) and _approx(c2.hp, 15.0) and _approx(c3.hp, 15.0), "cannon splash hits cluster (%.1f, %.1f, %.1f)" % [c1.hp, c2.hp, c3.hp])
	_check(_approx(c4.hp, 45.0), "cannon splash doesn't hit far (hp=%.1f)" % c4.hp)
	# 火焰塔範圍脈衝
	var s5 := _new_sim(64)
	_build(s5, 0, "flame", 5, 7)
	var f1 = s5.spawn_monster_at("azure", 0, "grunt", 6.5, 7.5)
	var f2 = s5.spawn_monster_at("azure", 0, "grunt", 6.8, 7.5)
	var f3 = s5.spawn_monster_at("azure", 0, "grunt", 3.0, 7.5)
	s5.drain_events()
	var ev5: Array = _step_once(s5)
	_check(_approx(f1.hp, 41.0) and _approx(f2.hp, 41.0), "flame aoe hits all in range (%.1f, %.1f)" % [f1.hp, f2.hp])
	_check(_approx(f3.hp, 45.0), "flame doesn't hit out of range (hp=%.1f)" % f3.hp)
	_check(_events_named(ev5, "shot").size() == 2, "flame emits 2 shots")
	_check(_approx(_tower(s5, 0, 5, 7).cooldown, 0.6, 1e-6), "flame cooldown 0.6")
	# 毒塔：直接傷害扣甲，毒傷無視護甲
	var s6 := _new_sim(65)
	_build(s6, 0, "venom", 2, 7)
	var brute = s6.spawn_monster_at("azure", 0, "brute", 4.0, 7.5)
	s6.drain_events()
	_advance(s6, 1.0)
	_check(absf(brute.hp - (200.0 - 2.0 - 29.0 * (5.0 / 30.0))) < 0.05, "venom direct 2 + poison ignores armor (hp=%.4f)" % brute.hp)
	_check(brute.poison_until > s6.state.t and _approx(brute.poison_dps, 5.0), "poison applied dps 5")
	# 冰塔減速
	var s7 := _new_sim(66)
	_build(s7, 0, "frost", 2, 7)
	var runner = s7.spawn_monster_at("azure", 0, "runner", 4.0, 7.5)
	s7.drain_events()
	s7.step()
	s7.drain_events()
	_check(_approx(runner.x, 4.0 + 2.4 / 30.0, 1e-5), "runner moves full speed before slow (x=%.5f)" % runner.x)
	_check(_approx(runner.hp, 49.0), "frost deals 6")
	_check(_approx(runner.slow_pct, 0.4) and runner.slow_until > s7.state.t, "slow applied 40%")
	s7.step()
	s7.drain_events()
	_check(_approx(runner.x, 4.0 + 2.4 / 30.0 + 2.4 * 0.6 / 30.0, 1e-5), "runner slowed to 60%% speed (x=%.5f)" % runner.x)
	_check(_approx(runner.hp, 49.0), "frost cooldown prevents double hit")
	# 電塔連鎖 2 跳，每跳 ×0.6
	var s8 := _new_sim(67)
	_build(s8, 0, "tesla", 5, 7)
	var e1 = s8.spawn_monster_at("azure", 0, "grunt", 6.6, 7.5)
	var e2 = s8.spawn_monster_at("azure", 0, "grunt", 7.1, 7.5)
	var e3 = s8.spawn_monster_at("azure", 0, "grunt", 7.6, 7.5)
	var e4 = s8.spawn_monster_at("azure", 0, "grunt", 8.1, 7.5)
	s8.drain_events()
	var ev8: Array = _step_once(s8)
	_check(_approx(e4.hp, 29.0, 1e-4), "tesla primary 16 (hp=%.4f)" % e4.hp)
	_check(_approx(e3.hp, 35.4, 1e-4), "tesla chain hop 1 = 9.6 (hp=%.4f)" % e3.hp)
	_check(_approx(e2.hp, 39.24, 1e-4), "tesla chain hop 2 = 5.76 (hp=%.4f)" % e2.hp)
	_check(_approx(e1.hp, 45.0, 1e-4), "tesla chain stops after 2 hops (hp=%.4f)" % e1.hp)
	_check(_events_named(ev8, "shot").size() == 3, "tesla 3 shots")
	_check(_approx(_tower(s8, 0, 5, 7).cooldown, 1.1, 1e-6), "tesla cooldown 1.1")
	# 增幅塔：攻速 +20%，唔疊加，自己唔攻擊
	var s9 := _new_sim(68)
	_build(s9, 0, "arrow", 5, 7)
	var arrow = _tower(s9, 0, 5, 7)
	_check(_approx(s9._effective_interval(arrow), 0.7), "no amp interval 0.7")
	_build(s9, 0, "amplifier", 7, 7)
	_check(_approx(s9._effective_interval(arrow), 0.56), "amp lv1 interval 0.56 (got %.4f)" % s9._effective_interval(arrow))
	var amp = _tower(s9, 0, 7, 7)
	s9.state.players[0].gold = 1000
	_check(s9.apply_action("crimson", {"kind": "upgrade", "tower_id": amp.id}).get("ok", false), "upgrade amp")
	s9.drain_events()
	_check(_approx(s9._effective_interval(arrow), 0.7 * 0.75), "amp lv2 interval 0.525 (got %.4f)" % s9._effective_interval(arrow))
	_build(s9, 0, "amplifier", 6, 7)
	_check(_approx(s9._effective_interval(arrow), 0.7 * 0.75), "amp doesn't stack")
	var s9b := _new_sim(69)
	_build(s9b, 0, "amplifier", 5, 7)
	var dummy = s9b.spawn_monster_at("azure", 0, "grunt", 6.0, 7.5)
	s9b.drain_events()
	var ev9: Array = _step_once(s9b)
	_check(_events_named(ev9, "shot").is_empty(), "amplifier doesn't fire")
	_check(_approx(dummy.hp, 45.0), "amplifier does no damage")
	# 哨塔反隱
	var s10 := _new_sim(70)
	_build(s10, 0, "arrow", 5, 7)
	var shade = s10.spawn_monster_at("azure", 0, "shade", 7.5, 7.5)
	s10.drain_events()
	var ev10: Array = _step_once(s10)
	_check(not shade.revealed, "shade hidden without watcher")
	_check(_approx(shade.hp, 70.0), "arrow can't hit hidden shade (hp=%.1f)" % shade.hp)
	_check(_events_named(ev10, "shot").is_empty(), "no shot on hidden")
	var s11 := _new_sim(71)
	_build(s11, 0, "watcher", 6, 7)
	_build(s11, 0, "arrow", 5, 6)
	var shade2 = s11.spawn_monster_at("azure", 0, "shade", 7.5, 7.5)
	s11.drain_events()
	ev10 = _step_once(s11)
	_check(shade2.revealed, "watcher reveals shade in 3 tiles")
	_check(_approx(shade2.hp, 70.0 - 6.0 - 11.0), "watcher + arrow hit revealed shade (hp=%.1f)" % shade2.hp)
	_check(_events_named(ev10, "shot").size() == 2, "two shots at revealed shade")
	var s12 := _new_sim(72)
	_build(s12, 0, "watcher", 2, 6)
	var shade3 = s12.spawn_monster_at("azure", 0, "shade", 7.5, 7.5)
	s12.drain_events()
	ev10 = _step_once(s12)
	_check(not shade3.revealed and _approx(shade3.hp, 70.0), "shade hidden outside detection")
	_check(_events_named(ev10, "shot").is_empty(), "out-of-detection shade not hit")
	# 破甲塔：周圍護甲 -4，自己唔攻擊
	var s13 := _new_sim(73)
	_build(s13, 0, "armorBreaker", 4, 7)
	_build(s13, 0, "arrow", 5, 7)
	var brute2 = s13.spawn_monster_at("azure", 0, "brute", 5.0, 7.5)
	s13.drain_events()
	var ev13: Array = _step_once(s13)
	_check(_approx(brute2.hp, 189.0), "armorBreaker shreds armor 3→0: 11 dmg (hp=%.1f)" % brute2.hp)
	_check(_events_named(ev13, "shot").size() == 1, "only arrow fires, breaker doesn't")
	# 破甲塔 lv2：-5 護甲，半徑 3.3
	var breaker = _tower(s13, 0, 4, 7)
	s13.state.players[0].gold = 1000
	_check(s13.apply_action("crimson", {"kind": "upgrade", "tower_id": breaker.id}).get("ok", false), "upgrade breaker")
	s13.drain_events()
	var col2 = s13.spawn_monster_at("azure", 0, "colossus", 6.0, 7.5)
	# 箭塔本身都喺 (5,7) → colossus 中心距離 (5.5,7.5)-(6.0,7.5)=0.5 喺範圍
	_check(_approx(s13._effective_armor(col2), 0.0), "lv2 breaker removes colossus armor 5 (got %.1f)" % s13._effective_armor(col2))
	var far_col = s13.spawn_monster_at("azure", 0, "colossus", 15.0, 7.5)
	_check(_approx(s13._effective_armor(far_col), 5.0), "breaker out of radius leaves armor")
	# 金庫／增幅／破甲都係 0 傷害塔
	var s14 := _new_sim(74)
	_build(s14, 0, "vault", 5, 7)
	var m14 = s14.spawn_monster_at("azure", 0, "grunt", 6.0, 7.5)
	s14.drain_events()
	ev10 = _step_once(s14)
	_check(_events_named(ev10, "shot").is_empty() and _approx(m14.hp, 45.0), "vault doesn't attack")


# ---------------------------------------------------------------------------
func _test_monster_abilities() -> void:
	# 盾衛
	var s := _new_sim(80)
	var sh = s.spawn_monster_at("azure", 0, "shield", 1.0, 7.5)
	_check(_approx(sh.max_shield, 40.0) and _approx(sh.shield, 40.0), "shield starts 40")
	s._apply_raw_damage(sh, 30.0)
	_check(_approx(sh.shield, 10.0) and _approx(sh.hp, 160.0), "shield absorbs 30")
	_check(_approx(sh.shield_cooldown, 5.0), "shield cooldown 5 when damaged")
	s._apply_raw_damage(sh, 15.0)
	_check(_approx(sh.shield, 0.0) and _approx(sh.hp, 155.0), "overflow goes to hp (hp=%.1f)" % sh.hp)
	for _i in range(5):
		s._update_monster_abilities(1.0)
	_check(_approx(sh.shield, 0.0), "shield not yet restored at 5s")
	s._update_monster_abilities(1.0)
	_check(_approx(sh.shield, 40.0), "shield restored after cooldown")
	var sh2 = s.spawn_monster_at("azure", 0, "shield", 1.0, 7.5, {"star": 2, "level": 3})
	_check(_approx(sh2.max_shield, round(40.0 * 1.15)), "2★ shield 46")
	_check(_approx(sh2.max_hp, round(160.0 * 1.75 * 1.15)), "lv3 2★ shield hp 322 (got %.0f)" % sh2.max_hp)
	_check(_approx(GameData.monster_armor_of("shield", 3), 3.0, 1e-9), "lv3 shield armor 1+2")
	# 僧侶
	var s2 := _new_sim(81)
	var healer = s2.spawn_monster_at("azure", 2, "healer", 2.0, 7.5)
	var ally = s2.spawn_monster_at("azure", 2, "grunt", 3.0, 7.5)
	var far_ally = s2.spawn_monster_at("azure", 2, "grunt", 5.0, 7.5)
	ally.hp = 20.0
	far_ally.hp = 20.0
	s2._update_monster_abilities(0.1)
	_check(_approx(ally.hp, 35.0), "healer heals nearby ally +15 (hp=%.1f)" % ally.hp)
	_check(_approx(far_ally.hp, 20.0), "healer doesn't heal out of radius")
	_check(_approx(healer.heal_cooldown, 2.0), "healer cooldown 2s")
	s2._update_monster_abilities(1.0)
	_check(_approx(ally.hp, 35.0), "healer no heal during cooldown")
	s2._update_monster_abilities(1.0)
	_check(_approx(ally.hp, 45.0), "healer heals again after 2s, capped at max hp (hp=%.1f)" % ally.hp)
	ally.hp = 35.0
	healer.heal_cooldown = 0.0
	s2._update_monster_abilities(0.1)
	_check(_approx(ally.hp, 45.0), "heal 35+15 capped at 45 (hp=%.1f)" % ally.hp)
	# 自爆兵
	var s3 := _new_sim(82)
	_build(s3, 0, "arrow", 5, 7)
	_build(s3, 0, "arrow", 9, 7)
	var near_t = _tower(s3, 0, 5, 7)
	var far_t = _tower(s3, 0, 9, 7)
	var bomber = s3.spawn_monster_at("azure", 0, "bomber", 5.0, 7.5)
	s3.drain_events()
	s3._apply_raw_damage(bomber, 999.0)
	var ev: Array = s3.drain_events()
	_check(not bomber.alive, "bomber dies")
	_check(_approx(near_t.hp, 120.0), "bomb damages tower within 1.5 (hp=%.1f)" % near_t.hp)
	_check(_approx(far_t.hp, 160.0), "bomb misses far tower")
	_check(_tower(s3, 0, 5, 7) == near_t, "tower survives 40 dmg")
	near_t.hp = 30.0
	var bomber2 = s3.spawn_monster_at("azure", 0, "bomber", 5.0, 7.5)
	s3._apply_raw_damage(bomber2, 999.0)
	ev = s3.drain_events()
	_check(_tower(s3, 0, 5, 7) == null, "bomb destroys damaged tower")
	_check(not s3.is_blocked(s3.state.lanes[0], 5, 7), "bomb frees cell")
	_check(_events_named(ev, "towerDestroyed").size() == 1, "bomb towerDestroyed event")
	_check(_events_named(ev, "kill").size() == 1, "bomb kill event")
	_check(s3.state.players[0].gold == 150 - 80 + 18 + 18, "bomber bounty paid twice (gold=%d)" % s3.state.players[0].gold)
	# 分裂體
	var s4 := _new_sim(83)
	var splitter = s4.spawn_monster_at("azure", 0, "splitter", 5.0, 7.5, {"level": 3, "star": 3})
	s4.drain_events()
	s4._apply_raw_damage(splitter, 9999.0)
	_check(not splitter.alive, "splitter dies")
	_check(s4.state.monsters.size() == 3, "splitter spawns 2 children (got %d)" % s4.state.monsters.size())
	var kids: Array = []
	for m in s4.state.monsters:
		if m.alive:
			kids.append(m)
	_check(kids.size() == 2, "two children alive")
	if kids.size() == 2:
		_check(kids[0].type == "grunt" and kids[1].type == "grunt", "children are grunts")
		_check(_approx(kids[0].x, 5.0) and _approx(kids[1].x, 5.0), "children at parent x")
		_check(_approx(kids[0].y, 7.5 - 0.11, 1e-6) and _approx(kids[1].y, 7.5 + 0.11, 1e-6), "children y offsets ±0.11")
		_check(int(kids[0].level) == 1 and int(kids[1].level) == 1 and int(kids[0].star) == 1 and int(kids[1].star) == 1, "children lv1 1★")
		_check(_approx(kids[0].max_hp, 45.0), "children base hp 45")
		_check(_approx(kids[0].bounty_scale, 0.5), "children bounty 0.5x")
		_check(kids[0].owner == splitter.owner and kids[0].lane == 0, "children inherit owner/lane")
	# 狂戰士
	var s5 := _new_sim(84)
	var berserker = s5.spawn_monster_at("azure", 0, "berserker", 2.5, 7.5)
	berserker.hp = 91.0
	s5._update_movement(GameData.FIXED_DT)
	_check(_approx(berserker.x, 2.5 + 1.1 / 30.0, 1e-5), "berserker normal speed above half (x=%.5f)" % berserker.x)
	berserker.x = 2.5
	berserker.y = 7.5
	berserker.hp = 90.0
	s5._update_movement(GameData.FIXED_DT)
	_check(_approx(berserker.x, 2.5 + 1.1 * 1.5 / 30.0, 1e-5), "berserker +50%% speed at half hp (x=%.5f)" % berserker.x)
	# 領主光環
	var s6 := _new_sim(85)
	var lord = s6.spawn_monster_at("azure", 0, "warlord", 3.0, 7.5)
	var buffed = s6.spawn_monster_at("azure", 0, "grunt", 3.5, 7.5)
	var far_g = s6.spawn_monster_at("azure", 0, "grunt", 6.5, 7.5)
	s6._update_movement(GameData.FIXED_DT)
	_check(_approx(buffed.x, 3.5 + 1.4 * 1.15 / 30.0, 1e-5), "warlord aura +15%% speed (x=%.5f)" % buffed.x)
	_check(_approx(lord.x, 3.0 + 0.9 / 30.0, 1e-5), "warlord doesn't buff itself (x=%.5f)" % lord.x)
	_check(_approx(far_g.x, 6.5 + 1.4 / 30.0, 1e-5), "no aura outside radius (x=%.5f)" % far_g.x)
	# 光環唔跨 lane
	var s6b := _new_sim(86)
	s6b.spawn_monster_at("azure", 0, "warlord", 3.0, 7.5)
	var other_lane = s6b.spawn_monster_at("azure", 1, "grunt", 3.0, 7.5)
	s6b._update_movement(GameData.FIXED_DT)
	_check(_approx(other_lane.x, 3.0 + 1.4 / 30.0, 1e-5), "aura doesn't cross lanes")


# ---------------------------------------------------------------------------
func _test_elimination() -> void:
	var s := _new_sim(90)
	var st = s.state
	var lane1_monster = s.spawn_monster_at("crimson", 1, "grunt", 3.0, 7.5)
	st.players[1].hp = 0.0
	var events: Array = _step_once(s)
	_check(not st.players[1].alive, "hp 0 eliminates player")
	var el: Array = _events_named(events, "eliminated")
	_check(el.size() == 1 and el[0].get("player", "") == "azure", "eliminated event")
	_check(not lane1_monster.alive, "eliminated player's lane monsters flagged dead")
	_check(st.status == "running" and st.winner == null, "still running with 3 alive")
	# 全部死晒：唯一最高 HP
	st.players[0].hp = -5.0
	st.players[1].hp = -3.0
	st.players[2].hp = -1.0
	st.players[3].hp = 0.0
	events = _step_once(s)
	_check(st.status == "ended" and st.winner == "amber", "sole highest hp wins (winner=%s)" % str(st.winner))
	var me: Array = _events_named(events, "matchEnd")
	_check(me.size() == 1 and me[0].get("winner", "") == "amber", "matchEnd event")
	var t_after: float = st.t
	s.step()
	_check(st.t == t_after, "step no-op after ended")
	# HP 平手 → 比收入
	var s2 := _new_sim(91)
	for i in range(4):
		s2.state.players[i].hp = 0.0
	s2.state.players[2].income = 20
	s2._update_elimination()
	_check(s2.state.status == "ended" and s2.state.winner == "verdant", "tie-break: higher income wins (winner=%s)" % str(s2.state.winner))
	# 完全平手 → null
	var s3 := _new_sim(92)
	for i in range(4):
		s3.state.players[i].hp = 0.0
	s3._update_elimination()
	_check(s3.state.status == "ended" and s3.state.winner == null, "full tie -> winner null")
	# 被動淘汰：漏怪漏到 0
	var s5 := _new_sim(94)
	s5.state.players[1].hp = 1.0
	s5.spawn_monster_at("amber", 1, "grunt", 25.4, 7.5)
	s5.drain_events()
	_advance(s5, 0.6)
	_check(not s5.state.players[1].alive, "leak to 0 eliminates azure")
	_check(s5.state.status == "running" and s5.state.winner == null, "game continues with 3")
	# 之後 azure 唔再收收入
	var azure_gold: int = s5.state.players[1].gold
	_advance(s5, 20.0)
	_check(s5.state.players[1].gold == azure_gold, "eliminated player gets no more income")
	# 淘汰者嘅塔唔再攻擊（lane 1 塔）
	var s6 := _new_sim(95)
	_build(s6, 1, "arrow", 5, 7)
	s6.state.players[1].hp = 0.0
	_step_once(s6)
	_check(not s6.state.players[1].alive, "azure eliminated first")
	var m6 = s6.spawn_monster_at("crimson", 1, "grunt", 6.0, 7.5)
	s6.drain_events()
	var ev6: Array = _step_once(s6)
	_check(_events_named(ev6, "shot").is_empty() and _approx(m6.hp, 45.0), "eliminated player tower doesn't fire")
	# 三個淘汰者，最後一個贏
	var s7 := _new_sim(96)
	s7.state.players[1].hp = 0.0
	s7.state.players[2].hp = 0.0
	s7.state.players[3].hp = 0.0
	s7._update_elimination()
	_check(s7.state.status == "ended" and s7.state.winner == "crimson", "only surviving player wins")


# ---------------------------------------------------------------------------
func _test_safe_wave() -> void:
	var s := _new_sim(100)
	_advance(s, 44.5)
	_check(s.state.monsters.is_empty(), "no safe wave before 45s")
	var events: Array = _advance(s, 0.8)
	_check(s.state.monsters.size() == 8, "safe wave: 2 grunts per lane x4 (got %d)" % s.state.monsters.size())
	var per_lane := [0, 0, 0, 0]
	var owners := {}
	for m in s.state.monsters:
		per_lane[m.lane] += 1
		owners[m.lane] = m.owner
		_check(m.type == "grunt" and _approx(m.bounty_scale, 0.5), "safe wave grunt bounty 0.5")
		_check(_approx(m.max_hp, 45.0), "safe wave grunt hp 45")
		_check(m.owner != "crimson" or m.lane == 1, "green? crimson owns lane 1 upstream?")
	_check(per_lane == [2, 2, 2, 2], "2 per lane")
	_check(owners.get(0, "") == "amber" and owners.get(1, "") == "crimson" and owners.get(2, "") == "azure" and owners.get(3, "") == "verdant", "safe wave owner is upstream player (got %s)" % str(owners))
	_check(s.state.next_safe_wave_at == 90.0, "next safe wave at 90")
	# 死咗嘅玩家冇保底波
	var s2 := _new_sim(101)
	s2.state.players[3].alive = false
	_advance(s2, 45.3)
	_check(s2.state.monsters.size() == 6, "dead lane gets no safe wave (got %d)" % s2.state.monsters.size())
	for m in s2.state.monsters:
		_check(m.lane != 3, "no monster on dead lane")
	# 隨時間增強：t >= 180 → 3 隻
	var s3 := _new_sim(102)
	s3.state.t = 179.9
	s3.state.next_safe_wave_at = 180.0
	_advance(s3, 0.2)
	var count3 := 0
	for m in s3.state.monsters:
		if m.lane == 0:
			count3 += 1
	_check(s3.state.monsters.size() == 12, "safe wave at 180s: 3 per lane (got %d)" % s3.state.monsters.size())
	_check(count3 == 3, "lane 0 has 3")
	# 第二次保底波喺 90 秒（t >= 90 → 2 隻）；45 秒嗰波已行到出口漏晒
	var s4 := _new_sim(103)
	_advance(s4, 90.2)
	var c4 := 0
	for m in s4.state.monsters:
		if m.lane == 0:
			c4 += 1
	_check(c4 == 2, "second safe wave at 90s -> 2 fresh per lane (got %d)" % c4)
	for i in range(4):
		_check(_approx(s4.state.players[i].hp, 58.0), "first safe wave leaked: -2 hp player %d (hp=%.1f)" % [i, s4.state.players[i].hp])


# ---------------------------------------------------------------------------
func _snapshot(s: Simulation) -> Array:
	var out: Array = []
	var st = s.state
	out.append(snappedf(st.t, 0.0001))
	out.append(st.tick)
	out.append(st.status)
	out.append(str(st.winner))
	for p in st.players:
		out.append("%s|%d|%.4f|%d|%s" % [p.id, p.gold, p.hp, p.income, str(p.alive)])
	for t in st.towers:
		out.append("T%d|%s|%d|%.4f|%.4f|%.4f|%d|%d" % [t.id, t.type, t.level, t.hp, t.max_hp, t.cooldown, t.col, t.row])
	for m in st.monsters:
		out.append("M%d|%s|%d|%.5f|%.5f|%.5f|%.3f|%s" % [m.id, m.type, m.lane, m.x, m.y, m.hp, m.shield, str(m.alive)])
	return out


func _run_scripted(seed_value: int, seconds: float) -> Array:
	var s := _new_sim(seed_value, {"randomize_human_deck": true})
	var snaps: Array = []
	var total_ticks: int = int(round(seconds * GameData.TICK_RATE))
	var ai_timer: float = 0.0
	for i in range(total_ticks):
		if s.state.status != "running":
			break
		s.step()
		s.drain_events()
		ai_timer += GameData.FIXED_DT
		if ai_timer >= 1.0:
			ai_timer = 0.0
			for pi in range(4):
				var p = s.state.players[pi]
				if not p.alive:
					continue
				var diff: String = p.difficulty if p.difficulty != "" else "normal"
				for action in GameAI.decide(s, p.id, diff):
					s.apply_action(p.id, action)
			s.drain_events()
		if i % 150 == 0:
			snaps.append(_snapshot(s))
	snaps.append(_snapshot(s))
	return snaps


func _test_determinism() -> void:
	var a: Array = _run_scripted(555, 240.0)
	var b: Array = _run_scripted(555, 240.0)
	_check(a.size() == b.size() and a.size() > 2, "snapshot count (%d)" % a.size())
	_check(a == b, "same seed + same actions -> identical snapshots")
	var c: Array = _run_scripted(556, 240.0)
	_check(a != c, "different seed -> different run")
	# 中途 snapshot 應該見到有動作發生（塔、怪）
	var joined: String = "\n".join(a)
	_check(joined.contains("T"), "scripted run built towers")
	_check(joined.contains("M"), "scripted run spawned monsters")


# ---------------------------------------------------------------------------
func _test_full_ai_match() -> void:
	var s := _new_sim(12345)
	var ai_timer: float = 0.0
	var event_counts: Dictionary = {}
	var action_failures: int = 0
	var upgrade_gold_failures: int = 0
	var ticks: int = 0
	var max_ticks: int = 30 * 1800  # 30 分鐘上限
	var started_ms: int = Time.get_ticks_msec()
	while s.state.status == "running" and ticks < max_ticks:
		s.step()
		ticks += 1
		for e in s.drain_events():
			var name: String = str(e.get("event", ""))
			event_counts[name] = int(event_counts.get(name, 0)) + 1
		ai_timer += GameData.FIXED_DT
		if ai_timer >= GameData.AI_INTERVAL:
			ai_timer = 0.0
			for i in range(4):
				var p = s.state.players[i]
				if not p.alive:
					continue
				var diff: String = p.difficulty if p.difficulty != "" else "normal"
				for action in GameAI.decide(s, p.id, diff):
					var r: Dictionary = s.apply_action(p.id, action)
					if not r.get("ok", false):
						# 參考版 AI 一樣會 append 未必夠錢嘅 upgradeMonster；其余 action 一定要成功
						if str(action.get("kind", "")) == "upgradeMonster":
							upgrade_gold_failures += 1
						else:
							action_failures += 1
							if action_failures <= 10:
								print("    AI action failed: %s %s -> %s" % [p.id, str(action), str(r)])
			for e in s.drain_events():
				var name2: String = str(e.get("event", ""))
				event_counts[name2] = int(event_counts.get(name2, 0)) + 1
	var elapsed_ms: int = Time.get_ticks_msec() - started_ms
	_check(action_failures == 0, "all AI build/summon actions succeed (%d failures)" % action_failures)
	_check(s.state.status == "ended", "full AI match ends within 30min (t=%.1f, status=%s)" % [s.state.t, s.state.status])
	var winner = s.state.winner
	_check(winner == null or str(winner) in ["crimson", "azure", "verdant", "amber"], "winner valid: %s" % str(winner))
	if winner != null:
		var wp = s.find_player(str(winner))
		_check(wp != null and wp.alive, "winner alive")
	for required in ["income", "towerBuilt", "summoned", "kill", "leak", "matchEnd"]:
		_check(int(event_counts.get(required, 0)) > 0, "event %s occurred (%d)" % [required, int(event_counts.get(required, 0))])
	print("    full AI match: t=%.1fs winner=%s ticks=%d wall=%dms upgrades_skipped=%d events=%s" % [s.state.t, str(s.state.winner), ticks, elapsed_ms, upgrade_gold_failures, str(event_counts)])
