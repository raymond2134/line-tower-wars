extends SceneTree
## 無畫面測試：RNG、棋盤、建造／升級／賣塔、收入、召喚、移動、破城、
## 戰鬥、全部塔同怪獸特性、基礎波、漏怪傳送、淘汰、時間上限排名、確定性、AI 全自動對局。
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
	_test_summon_lock()
	_test_movement_leak_siege()
	_test_monster_spawn_spacing()
	_test_leak_cycle()
	_test_invisible_visibility()
	_test_combat_basics()
	_test_targeting_aoe_specials()
	_test_balance_rework()
	_test_shot_fx_events()
	_test_monster_abilities()
	_test_elimination()
	_test_base_wave()
	_test_base_wave_growth()
	_test_base_wave_specials()
	_test_base_wave_calibration()
	_test_time_limit_ranking()
	_test_overtime()
	_test_determinism()
	_test_full_ai_match()
	_test_talent_mods_formulas()
	_test_talent_sim_combat()
	_test_talent_sim_costs()
	_test_talent_sim_income()
	_test_talent_sim_monsters()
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


func _hypot(a: float, b: float) -> float:
	return sqrt(a * a + b * b)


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


func _monsters_of(s: Simulation, type: String) -> Array:
	var out: Array = []
	for m in s.state.monsters:
		if m.type == type:
			out.append(m)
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
	_check(GameData.COLS == 26 and GameData.ROWS == 10 and GameData.TILE == 72.0, "lane 26x10 tile 72")
	_check(GameData.CANVAS_W == 1600.0 and GameData.CANVAS_H == 900.0, "canvas 1600x900")
	_check(GameData.LANE_X == 0.0 and GameData.LANE_Y == 44.0, "lane origin 0,44")
	_check(GameData.LANE_W == 1872.0 and GameData.LANE_H == 720.0, "lane size 1872x720")
	_check(GameData.VIEW_W == 1600.0 and GameData.VIEW_H == 720.0, "viewport 1600x720")
	_check(GameData.SCROLL_MAX == 272.0 and GameData.TOP_H == 44.0 and GameData.BOTTOM_H == 136.0, "scroll 272 / top 44 / bottom 136")
	_check(GameData.ENTRY == Vector2i(0, 5) and GameData.EXIT == Vector2i(25, 5), "entry (0,5) exit (25,5)")
	_check(GameData.START_HP == 100 and GameData.START_GOLD == 150 and GameData.BASE_INCOME == 12, "start hp 100 gold 150 income 12")
	_check(GameData.MATCH_TIME_LIMIT == 900.0 and GameData.OVERTIME_DURATION == 60.0 and GameData.INCOME_FAST_AT == 600.0, "15 min limit + 60s overtime / fast income at 600")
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
		_check(_approx(p.hp, 100.0), "start hp %d" % i)
		_check(p.income == 12, "start income %d" % i)
		_check(p.alive and p.eliminated_at < 0.0 and p.killed_bounty == 0, "alive/clean fields %d" % i)
		_check(p.aggression >= 0.8 - 1e-9 and p.aggression <= 1.2 + 1e-9, "aggression range %d" % i)
		_check(p.tower_cards.size() == 6 and p.monster_cards.size() == 6, "deck size %d" % i)
		_check(p.tower_stars.size() == 12 and p.monster_stars.size() == 20, "stars map 12 towers / 20 monsters %d" % i)
	_check(st.players[0].tower_cards == GameData.DEFAULT_TOWER_DECK, "human default tower deck")
	_check(st.players[0].monster_cards == GameData.DEFAULT_MONSTER_DECK, "human default monster deck")
	_check(st.players[0].monster_cards == ["grunt", "runner", "mossling", "shield", "shade", "ram"], "default monster deck contents")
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
		_check(lane.dist[GameData.grid_idx(GameData.ENTRY.x, GameData.ENTRY.y)] == 25, "start path length 25")
		_check(lane.dist[GameData.grid_idx(GameData.EXIT.x, GameData.EXIT.y)] == 0, "exit dist 0")
	_check(st.next_income_at == 20.0 and st.next_base_wave_at == 10.0, "timers 20 / 10")
	_check(not st.fast_income, "fast income off at start")
	_check(st.status == "running" and st.winner == null and st.rank.is_empty() and st.end_reason == "", "status running")
	var path: Array = s.trace_path(0)
	_check(path.size() == 26, "trace_path straight size 26 (got %d)" % path.size())
	if path.size() == 26:
		_check(path[0] == Vector2i(0, 5) and path[25] == Vector2i(25, 5), "trace_path endpoints")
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
	var r: Dictionary = s.apply_action("crimson", {"kind": "build", "tower_type": "arrow", "col": 5, "row": 5})
	_check(r.get("ok", false), "build arrow ok")
	_check(p.gold == 110, "build deducted 40 gold (gold=%d)" % p.gold)
	_check(st.towers.size() == 1, "tower exists")
	var tower = st.towers[0]
	_check(tower.type == "arrow" and tower.level == 1 and tower.owner == "crimson" and tower.lane == 0, "tower fields")
	_check(_approx(tower.hp, 160.0) and _approx(tower.max_hp, 160.0), "tower hp 160")
	_check(tower.col == 5 and tower.row == 5, "tower pos")
	_check(s.is_blocked(st.lanes[0], 5, 5), "lane blocked")
	_check(s.path_length(0) == 27, "detour path length 27 (got %d)" % s.path_length(0))
	var path: Array = s.trace_path(0)
	_check(path.size() == 28, "detour trace size 28 (got %d)" % path.size())
	_check(not path.has(Vector2i(5, 5)), "trace avoids tower cell")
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
	r = s.apply_action("crimson", {"kind": "build", "tower_type": "arrow", "col": 5, "row": 5})
	_check(not r.get("ok", true) and r.get("reason", "") == "occupied", "occupied reason")
	_check(p.gold == 110, "occupied no gold change")
	# 每個玩家只可以喺自己 lane 起塔（apply_action 用自己嘅 lane）
	var azure = st.players[1]
	azure.tower_cards.append("arrow")
	r = s.apply_action("azure", {"kind": "build", "tower_type": "arrow", "col": 6, "row": 5})
	_check(r.get("ok", false), "azure builds on own lane 1")
	_check(_tower(s, 1, 6, 5) != null, "azure tower on lane 1")
	_check(st.lanes[0].dist[GameData.grid_idx(6, 5)] != GameData.INF, "azure tower didn't block lane 0")
	# 禁建區（入口／出口兩格內，上下各一行）
	for cell in [Vector2i(0, 5), Vector2i(1, 5), Vector2i(1, 4), Vector2i(1, 6), Vector2i(24, 6), Vector2i(25, 5), Vector2i(24, 4)]:
		r = s.apply_action("crimson", {"kind": "build", "tower_type": "arrow", "col": cell.x, "row": cell.y})
		_check(r.get("reason", "") == "noBuildZone", "noBuildZone %s" % str(cell))
	# 越界
	r = s.apply_action("crimson", {"kind": "build", "tower_type": "arrow", "col": -1, "row": 5})
	_check(r.get("reason", "") == "outOfBounds", "outOfBounds col")
	r = s.apply_action("crimson", {"kind": "build", "tower_type": "arrow", "col": 5, "row": 10})
	_check(r.get("reason", "") == "outOfBounds", "outOfBounds row")
	# 唔喺牌組
	p.tower_cards.erase("sniper")
	p.gold = 1000
	r = s.apply_action("crimson", {"kind": "build", "tower_type": "sniper", "col": 6, "row": 4})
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
	# 封路：填滿成列留 row 5，再補 row 5 → wouldBlock
	var s2 := _new_sim(4)
	var p2 = s2.state.players[0]
	p2.gold = 10000
	var wall_ok := true
	for row in range(GameData.ROWS):
		if row == 5:
			continue
		if not _build(s2, 0, "arrow", 5, row).get("ok", false):
			wall_ok = false
	_check(wall_ok, "wall cells build ok")
	_check(s2.path_length(0) == 25, "wall with gap still passable straight (len=%d)" % s2.path_length(0))
	_check(s2.state.towers.size() == 9, "9 wall towers")
	r = s2.apply_action("crimson", {"kind": "build", "tower_type": "arrow", "col": 5, "row": 5})
	_check(r.get("reason", "") == "wouldBlock", "wouldBlock reason (got %s)" % str(r.get("reason", "")))
	_check(s2.path_length(0) == 25 and s2.state.towers.size() == 9, "wouldBlock unchanged")
	_check(p2.gold == 10000 - 9 * 40, "wouldBlock no gold charged (gold=%d)" % p2.gold)
	# can_place 直接查
	var cp: Dictionary = s2.can_place(s2.state.lanes[0], "crimson", 5, 5)
	_check(not cp.get("ok", true) and cp.get("reason", "") == "wouldBlock", "can_place wouldBlock")
	cp = s2.can_place(s2.state.lanes[0], "crimson", 5, 6)
	_check(not cp.get("ok", true) and cp.get("reason", "") == "occupied", "can_place occupied")
	cp = s2.can_place(s2.state.lanes[1], "crimson", 5, 5)
	_check(not cp.get("ok", true) and cp.get("reason", "") == "notOwner", "can_place notOwner")
	cp = s2.can_place(s2.state.lanes[0], "crimson", 1, 4)
	_check(not cp.get("ok", true) and cp.get("reason", "") == "noBuildZone", "can_place noBuildZone near entry")
	cp = s2.can_place(s2.state.lanes[0], "crimson", 24, 4)
	_check(not cp.get("ok", true) and cp.get("reason", "") == "noBuildZone", "can_place noBuildZone near exit")
	cp = s2.can_place(s2.state.lanes[0], "crimson", 26, 0)
	_check(not cp.get("ok", true) and cp.get("reason", "") == "outOfBounds", "can_place outOfBounds")
	cp = s2.can_place(s2.state.lanes[0], "crimson", 2, 0)
	_check(cp.get("ok", false), "can_place (2,0) ok")
	cp = s2.can_place(s2.state.lanes[0], "crimson", 0, 0)
	_check(cp.get("ok", false), "can_place (0,0) outside the no-build strip ok")
	cp = s2.can_place(s2.state.lanes[0], "crimson", 25, 0)
	_check(cp.get("ok", false), "can_place (25,0) corner ok")
	# 每條 lane 互相獨立
	var s3 := _new_sim(5)
	_build(s3, 0, "arrow", 10, 5)
	_check(s3.path_length(0) == 27, "lane 0 blocked")
	_check(s3.path_length(1) == 25 and s3.path_length(2) == 25 and s3.path_length(3) == 25, "other lanes unaffected")


# ---------------------------------------------------------------------------
func _test_upgrade_and_sell() -> void:
	var s := _new_sim(10)
	var p = s.state.players[0]
	_build(s, 0, "arrow", 5, 5)
	_check(p.gold == 150 - 40, "build deducted 40 (gold=%d)" % p.gold)
	var tower = _tower(s, 0, 5, 5)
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
	_build(s2, 0, "arrow", 5, 5)
	var t3 = _tower(s2, 0, 5, 5)
	s2.state.players[0].gold = 10
	r = s2.apply_action("crimson", {"kind": "upgrade", "tower_id": t3.id})
	_check(r.get("reason", "") == "gold" and t3.level == 1, "upgrade gold reason")
	_check(s2.state.players[0].gold == 10, "failed upgrade no gold change")
	# 3★ 可以升到 Lv4
	var s3 := _new_sim(12, {"tower_stars": {"arrow": 3}})
	var p3 = s3.state.players[0]
	_build(s3, 0, "arrow", 5, 5)
	var t4 = _tower(s3, 0, 5, 5)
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
	_build(s5, 0, "cannon", 5, 5)
	var t5 = _tower(s5, 0, 5, 5)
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
	_check(inc.size() > 0 and int(inc[0].get("amount", 0)) == 12 and inc[0].get("player", "") == "crimson" and not bool(inc[0].get("fast", true)), "income event payload")
	_advance(s, 20.0)
	_check(p.gold == 174, "second income at 40s (got %d)" % p.gold)
	_check(s.state.tick == 2, "tick 2 after 40s")
	# 死咗唔收錢
	s.state.players[1].alive = false
	s.state.players[1].hp = 0.0
	events = _advance(s, 20.0)
	inc = _events_named(events, "income")
	_check(inc.size() == 3, "dead player gets no income (got %d events)" % inc.size())
	var dead_income := false
	for e in inc:
		if e.get("player", "") == "azure":
			dead_income = true
	_check(not dead_income, "azure absent from income events")
	# 金庫塔
	var s2 := _new_sim(21)
	var p2 = s2.state.players[0]
	p2.tower_cards.append("vault")
	p2.gold = 1000
	_check(s2.apply_action("crimson", {"kind": "build", "tower_type": "vault", "col": 5, "row": 5}).get("ok", false), "build vault")
	s2.drain_events()
	_check(p2.gold == 925, "vault cost 75")
	_check(s2.vault_income_bonus(p2) == 5, "vault bonus 5")
	_check(s2.income_per_tick(p2) == 17, "income per tick 17")
	var vt = _tower(s2, 0, 5, 5)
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
	_build(s3, 0, "vault", 5, 5)
	_build(s3, 0, "vault", 5, 6)
	_check(s3.vault_income_bonus(s3.state.players[0]) == 10, "two vaults +10")
	# 金庫只幫自己主人（喺自己 lane）
	var s3b := _new_sim(23)
	_build(s3b, 1, "vault", 5, 5)
	_check(s3b.vault_income_bonus(s3b.state.players[0]) == 0, "other's vault doesn't help")
	_check(s3b.vault_income_bonus(s3b.state.players[1]) == 5, "owner gets vault bonus")
	# 召喚加收入（一次過加，唔係每隻計）
	var s4 := _new_sim(24)
	var p4 = s4.state.players[0]
	s4.state.t = GameData.SUMMON_LOCK
	s4.state.next_income_at = 70.0
	s4.state.next_base_wave_at = 9999.0
	_check(s4.apply_action("crimson", {"kind": "summon", "monster_type": "grunt"}).get("ok", false), "summon grunt ok")
	_check(p4.income == 16, "summon grunt income +4 once (got %d)" % p4.income)
	_check(p4.gold == 100, "grunt total cost 50 (gold=%d)" % p4.gold)
	_advance(s4, 20.1)
	_check(p4.gold == 150 - 50 + 16, "income includes monster income (got %d)" % p4.gold)
	# 10 分鐘後加速收入：20 秒 → 10 秒，金額不變
	var s5 := _new_sim(25)
	s5.state.t = 599.99
	s5.state.next_income_at = 600.0
	s5.state.next_base_wave_at = 9999.0
	events = _step_once(s5)
	_check(s5.income_interval_at(599.0) == 20.0 and s5.income_interval_at(600.0) == 10.0, "income interval 20 -> 10 at 600s")
	_check(s5.state.fast_income, "fast_income flag set at 600s")
	_check(_events_named(events, "incomeFast").size() == 1, "incomeFast event emitted")
	_check(s5.state.next_income_at == 610.0, "next income at 610 (got %.2f)" % s5.state.next_income_at)
	_check(s5.next_income_interval() == 10.0, "next_income_interval 10")
	_check(s5.state.players[0].gold == 162, "income at 600 pays 12 (got %d)" % s5.state.players[0].gold)
	inc = _events_named(events, "income")
	_check(inc.size() == 4 and bool(inc[0].get("fast", false)) and int(inc[0].get("amount", 0)) == 12, "600s income event marked fast, same amount")
	_advance(s5, 10.0)
	_check(s5.state.tick == 2, "second fast tick after 10s (tick=%d)" % s5.state.tick)
	_check(s5.state.players[0].gold == 174, "fast tick pays 12 again (gold=%d)" % s5.state.players[0].gold)


# ---------------------------------------------------------------------------
func _test_summon() -> void:
	var s := _new_sim(30)
	var p = s.state.players[0]
	s.state.t = GameData.SUMMON_LOCK
	s.state.next_income_at = 9999.0
	s.state.next_base_wave_at = 9999.0
	var r: Dictionary = s.apply_action("crimson", {"kind": "summon", "monster_type": "grunt"})
	var events: Array = s.drain_events()
	_check(r.get("ok", false), "summon default ok")
	_check(p.gold == 100, "summon grunt total cost 5x10=50 (gold=%d)" % p.gold)
	_check(p.income == 16, "summon grunt income +4 once")
	_check(s.state.monsters.size() == 10, "grunt spawns 10 monsters (got %d)" % s.state.monsters.size())
	var grunts := _monsters_of(s, "grunt")
	_check(grunts.size() == 10, "10 grunt monsters")
	var spawn_ok := true
	var stagger_ok := true
	for i in range(grunts.size()):
		var m = grunts[i]
		if m.owner != "crimson" or m.lane != 1:
			spawn_ok = false
		if m.x < 0.5 - 1e-9 or m.x > 0.7 + 1e-9:
			spawn_ok = false
		if m.y < 5.2 - 1e-9 or m.y > 5.8 + 1e-9:
			spawn_ok = false
		if not _approx(m.hp, 40.0) or not _approx(m.max_hp, 40.0) or not m.alive or not m.revealed:
			spawn_ok = false
		if not _approx(m.spawn_delay, float(i) * GameData.monster_spawn_stagger("grunt", 1)):
			stagger_ok = false
	_check(spawn_ok, "grunt spawns on target lane entry with hp 40 and entry pos")
	_check(stagger_ok, "grunts staggered within batch by visual diameter")
	_check(s.state.monsters[0].lane == 1 and s.state.monsters[0].owner == "crimson", "default target next clockwise (azure)")
	var ev_s: Array = _events_named(events, "summoned")
	_check(ev_s.size() == 1 and ev_s[0].get("victim", "") == "azure" and ev_s[0].get("monster_type", "") == "grunt" and ev_s[0].get("player", "") == "crimson" and int(ev_s[0].get("count", 0)) == 10 and int(ev_s[0].get("cost", 0)) == 50, "summoned event payload")
	# 錯開出場：0.1 秒後只有第 1 隻郁咗
	var first_x: float = grunts[0].x
	var last_x: float = grunts[9].x
	_advance(s, 0.1)
	_check(grunts[0].x > first_x + 0.1, "first grunt starts moving immediately")
	_check(_approx(grunts[9].x, last_x), "last grunt still waiting (delay %.2f)" % grunts[9].spawn_delay)
	var expect_last: float = 9.0 * GameData.monster_spawn_stagger("grunt", 1) - 0.1
	_check(_approx(grunts[9].spawn_delay, expect_last, 2.0 * GameData.FIXED_DT), "last grunt delay counting down (%.3f expect %.3f)" % [grunts[9].spawn_delay, expect_last])
	# 指定目標
	r = s.apply_action("crimson", {"kind": "summon", "monster_type": "runner", "target": "verdant"})
	var ev2: Array = s.drain_events()
	_check(r.get("ok", false), "summon explicit target ok")
	_check(p.gold == 100 - 48 and p.income == 20, "runner cost 8x6=48 income +4 (gold=%d income=%d)" % [p.gold, p.income])
	var runners := _monsters_of(s, "runner")
	_check(runners.size() == 6, "runner spawns 6 (got %d)" % runners.size())
	var runner_ok := true
	for i in range(runners.size()):
		var m = runners[i]
		if m.lane != 2 or m.owner != "crimson" or not _approx(m.hp, 45.0):
			runner_ok = false
		if not _approx(m.spawn_delay, float(i) * GameData.monster_spawn_stagger("runner", 1)):
			runner_ok = false
	_check(runner_ok, "runners on verdant lane hp 45 staggered within batch")
	_check(ev2.size() > 0 and _events_named(ev2, "summoned")[0].get("victim", "") == "verdant", "explicit target event victim")
	# 目標已死
	s.state.players[2].alive = false
	s.state.players[1].alive = false
	r = s.apply_action("crimson", {"kind": "summon", "monster_type": "grunt", "target": "verdant"})
	_check(r.get("reason", "") == "noTarget", "dead target noTarget")
	_check(p.gold == 52, "failed summon no gold change")
	# 預設目標跳過已死玩家（azure、verdant 死 → amber）
	r = s.apply_action("crimson", {"kind": "summon", "monster_type": "grunt"})
	var ev3: Array = s.drain_events()
	_check(r.get("ok", false) and p.gold == 2, "default target skips dead ok (gold=%d)" % p.gold)
	_check(_events_named(ev3, "summoned")[0].get("victim", "") == "amber", "default target skipped dead -> amber")
	var amber_grunts := 0
	for m in s.state.monsters:
		if m.type == "grunt" and m.lane == 3 and m.owner == "crimson":
			amber_grunts += 1
	_check(amber_grunts == 10, "10 new grunts on amber lane 3 (got %d)" % amber_grunts)
	# 全部對手死晒 → nextIndex(from)（照參考實作）
	s.state.players[3].alive = false
	_check(s.target_lane_index("crimson") == 1, "all others dead -> nextIndex")
	p.gold = 100
	var before_n: int = s.state.monsters.size()
	r = s.apply_action("crimson", {"kind": "summon", "monster_type": "grunt"})
	s.drain_events()
	_check(r.get("ok", false) and s.state.monsters.size() == before_n + 10, "summon into dead next lane when alone")
	var solo_on_lane1 := 0
	for i in range(before_n, s.state.monsters.size()):
		if s.state.monsters[i].lane == 1:
			solo_on_lane1 += 1
	_check(solo_on_lane1 == 10, "all 10 spawn on lane 1")
	# 唔喺牌組
	r = s.apply_action("crimson", {"kind": "summon", "monster_type": "colossus"})
	_check(r.get("reason", "") == "notInDeck", "summon notInDeck")
	# 金唔夠
	p.gold = 49
	r = s.apply_action("crimson", {"kind": "summon", "monster_type": "grunt"})
	_check(r.get("reason", "") == "gold", "summon gold reason")
	# target 自己合法
	p.gold = 100
	var before_self: int = s.state.monsters.size()
	r = s.apply_action("crimson", {"kind": "summon", "monster_type": "grunt", "target": "crimson"})
	s.drain_events()
	_check(r.get("ok", false) and s.state.monsters.size() == before_self + 10, "summon target self allowed")
	var self_on_lane0 := 0
	for i in range(before_self, s.state.monsters.size()):
		if s.state.monsters[i].lane == 0:
			self_on_lane0 += 1
	_check(self_on_lane0 == 10, "self-target grunts on lane 0")
	# 已淘汰玩家唔可以出手
	r = s.apply_action("azure", {"kind": "summon", "monster_type": "grunt"})
	_check(not r.get("ok", true), "dead player action rejected")
	# 未知 action
	r = s.apply_action("crimson", {"kind": "nope"})
	_check(not r.get("ok", true), "unknown action kind rejected")
	# 怪獸升級：升級費 = 總價 × 1.5 / 2.2 / 3.0
	var s2 := _new_sim(31)
	var p2 = s2.state.players[0]
	s2.state.t = GameData.SUMMON_LOCK
	s2.state.next_income_at = 9999.0
	s2.state.next_base_wave_at = 9999.0
	var r2: Dictionary = s2.apply_action("crimson", {"kind": "upgradeMonster", "monster_type": "grunt"})
	var ev4: Array = s2.drain_events()
	_check(r2.get("ok", false), "upgradeMonster ok")
	_check(int(p2.monster_levels["grunt"]) == 2, "monster level 2")
	_check(p2.gold == 150 - 75, "grunt lv2 cost round(50*1.5)=75 (gold=%d)" % p2.gold)
	var up_ev: Array = _events_named(ev4, "monsterUpgraded")
	_check(up_ev.size() == 1 and up_ev[0].get("monster_type", "") == "grunt" and int(up_ev[0].get("level", 0)) == 2, "monsterUpgraded event")
	r2 = s2.apply_action("crimson", {"kind": "summon", "monster_type": "grunt"})
	s2.drain_events()
	_check(r2.get("ok", false) and p2.gold == 25, "summon lv2 grunt cost 50 (gold=%d)" % p2.gold)
	var lv2_grunts := _monsters_of(s2, "grunt")
	_check(lv2_grunts.size() == 10 and int(lv2_grunts[0].level) == 2, "spawn uses monster level 2")
	_check(_approx(lv2_grunts[0].max_hp, round(40.0 * 1.35)), "lv2 grunt hp 54 (got %.0f)" % lv2_grunts[0].max_hp)
	_check(_approx(lv2_grunts[0].hp, round(40.0 * 1.35)), "lv2 grunt current hp")
	_check(_approx(lv2_grunts[0].max_shield, 0.0), "grunt no shield")
	p2.gold = 1000
	r2 = s2.apply_action("crimson", {"kind": "upgradeMonster", "monster_type": "grunt"})
	_check(r2.get("ok", false) and int(p2.monster_levels["grunt"]) == 3, "monster level 3")
	_check(p2.gold == 1000 - 110, "grunt lv3 cost round(50*2.2)=110 (gold=%d)" % p2.gold)
	r2 = s2.apply_action("crimson", {"kind": "upgradeMonster", "monster_type": "grunt"})
	_check(r2.get("reason", "") == "maxLevel", "1★ monster max level 3")
	r2 = s2.apply_action("crimson", {"kind": "upgradeMonster", "monster_type": "colossus"})
	_check(r2.get("reason", "") == "notInDeck", "upgradeMonster notInDeck")
	p2.gold = 0
	r2 = s2.apply_action("crimson", {"kind": "upgradeMonster", "monster_type": "grunt"})
	_check(r2.get("reason", "") == "maxLevel", "maxLevel checked before gold")
	# 3★ 怪獸可以升到 Lv4，升級費 ×3.0
	var s3 := _new_sim(32, {"monster_stars": {"grunt": 3}})
	var p3 = s3.state.players[0]
	s3.state.t = GameData.SUMMON_LOCK
	s3.state.next_income_at = 9999.0
	s3.state.next_base_wave_at = 9999.0
	p3.gold = 10000
	for lv in [2, 3, 4]:
		r2 = s3.apply_action("crimson", {"kind": "upgradeMonster", "monster_type": "grunt"})
		_check(r2.get("ok", false) and int(p3.monster_levels["grunt"]) == lv, "3★ monster upgrade lv%d" % lv)
	_check(p3.gold == 10000 - 75 - 110 - 150, "3★ grunt upgrade costs 75/110/150 (gold=%d)" % p3.gold)
	r2 = s3.apply_action("crimson", {"kind": "upgradeMonster", "monster_type": "grunt"})
	_check(r2.get("reason", "") == "maxLevel", "3★ monster max level 4")
	r2 = s3.apply_action("crimson", {"kind": "summon", "monster_type": "grunt"})
	s3.drain_events()
	var m4s := _monsters_of(s3, "grunt")
	_check(m4s.size() == 10 and int(m4s[0].level) == 4, "summon lv4 grunts")
	_check(_approx(m4s[0].max_hp, round(40.0 * 2.2 * 1.3)), "lv4 3★ grunt hp 114 (got %.0f)" % m4s[0].max_hp)
	_check(_approx(GameData.monster_speed_of("grunt", 4), 1.4 * 1.15, 1e-9), "lv4 speed x1.15")
	_check(_approx(GameData.monster_armor_of("brute", 3), 4.0 + 2.0, 1e-9), "lv3 brute armor 4+2")
	# 卡牌規則 helper
	_check(GameData.monster_unit_cost("grunt") == 5 and GameData.monster_count("grunt") == 10 and GameData.monster_total_cost("grunt") == 50, "grunt 5x10=50")
	_check(GameData.monster_total_cost("runner") == 48 and GameData.monster_total_cost("swarm") == 36 and GameData.monster_total_cost("titan") == 160, "runner/swarm/titan total costs")
	_check(GameData.monster_tier("grunt") == "wood" and GameData.monster_tier("bat") == "bronze" and GameData.monster_tier("ram") == "silver" and GameData.monster_tier("gargoyle") == "gold" and GameData.monster_tier("titan") == "diamond", "monster tiers")
	_check(GameData.star_shard_cost("grunt", 2) == 10 and GameData.star_shard_cost("grunt", 5) == 40, "wood star shards 10..40")
	_check(GameData.star_shard_cost("shield", 2) == 10 and GameData.star_shard_cost("ram", 2) == 8 and GameData.star_shard_cost("ram", 5) == 32, "bronze/silver star shards")
	_check(GameData.star_shard_cost("gargoyle", 2) == 6 and GameData.star_shard_cost("gargoyle", 5) == 24, "gold star shards 6..24")
	_check(GameData.star_shard_cost("titan", 2) == 4 and GameData.star_shard_cost("titan", 5) == 16, "diamond star shards 4..16")
	_check(GameData.star_shard_cost("arrow", 2) == 10 and GameData.star_shard_cost("arrow", 5) == 40, "tower star shards 10..40")
	_check(GameData.star_shard_cost("grunt", 1) == -1 and GameData.star_shard_cost("grunt", 6) == -1, "star shard invalid target -> -1")
	_check(GameData.chest_weight("grunt") == 45 and GameData.chest_weight("shield") == 27 and GameData.chest_weight("ram") == 16 and GameData.chest_weight("gargoyle") == 9 and GameData.chest_weight("titan") == 3, "tier chest weights 45/27/16/9/3")
	_check(GameData.chest_weight("arrow") == 25, "tower chest weight 25")
	_check(GameData.tier_name("wood") == "木" and GameData.tier_name("diamond") == "鑽", "tier names")


# ---------------------------------------------------------------------------
func _test_summon_lock() -> void:
	var s := _new_sim(33)
	var p = s.state.players[0]
	_check(_approx(s.summon_lock_remaining(), float(GameData.SUMMON_LOCK)), "summon lock remaining 50 at t=0 (got %.2f)" % s.summon_lock_remaining())
	# 0 秒：唔可以派怪，任何嘢都冇變
	var r: Dictionary = s.apply_action("crimson", {"kind": "summon", "monster_type": "grunt"})
	_check(not r.get("ok", true) and r.get("reason", "") == "summonLocked", "summon rejected before 50s (reason=%s)" % str(r.get("reason", "")))
	_check(p.gold == 150 and p.income == 12 and s.state.monsters.is_empty(), "locked summon no gold/income/monster change")
	_check(s.state.tick == 0, "locked summon does not advance tick")
	# 49.9 秒仲未解鎖
	s.state.t = float(GameData.SUMMON_LOCK) - 0.1
	_check(_approx(s.summon_lock_remaining(), 0.1, 1e-6), "summon lock remaining 0.1 at 49.9s")
	r = s.apply_action("crimson", {"kind": "summon", "monster_type": "grunt"})
	_check(r.get("reason", "") == "summonLocked", "summon rejected at 49.9s")
	_check(p.gold == 150 and s.state.monsters.is_empty(), "rejected at 49.9s leaves state unchanged")
	# 升級唔受鎖限制
	var r_up: Dictionary = s.apply_action("crimson", {"kind": "upgradeMonster", "monster_type": "grunt"})
	_check(r_up.get("ok", false) and int(p.monster_levels["grunt"]) == 2, "upgradeMonster allowed before 50s")
	# 剛好 50 秒：解鎖
	s.state.t = float(GameData.SUMMON_LOCK)
	_check(_approx(s.summon_lock_remaining(), 0.0), "summon lock remaining 0 at 50s")
	r = s.apply_action("crimson", {"kind": "summon", "monster_type": "grunt"})
	s.drain_events()
	_check(r.get("ok", false), "summon allowed at exactly 50s (reason=%s)" % str(r.get("reason", "")))
	_check(p.gold == 150 - 75 - 50 and s.state.monsters.size() == 10, "summon at 50s charges 50 and spawns 10 (gold=%d)" % p.gold)
	# 用 step 由 49.9 行到 50 秒都會解鎖
	var s2 := _new_sim(34)
	s2.state.t = float(GameData.SUMMON_LOCK) - 0.05
	s2.state.next_income_at = 9999.0
	s2.state.next_base_wave_at = 9999.0
	_advance(s2, 0.1)
	_check(s2.state.t >= float(GameData.SUMMON_LOCK), "step crosses 50s (t=%.2f)" % s2.state.t)
	_check(s2.apply_action("crimson", {"kind": "summon", "monster_type": "grunt"}).get("ok", false), "summon ok after stepping past 50s")
	s2.drain_events()
	_check(_approx(s2.summon_lock_remaining(), 0.0), "lock remaining stays 0 after 50s")


# ---------------------------------------------------------------------------
func _test_movement_leak_siege() -> void:
	# 移動：沿路場行
	var s := _new_sim(40)
	var m = s.spawn_monster_at("crimson", 0, "grunt", 0.5, 5.5)
	s.drain_events()
	_advance(s, 1.0)
	_check(_approx(m.x, 0.5 + 1.4, 0.01), "grunt moves 1.4 tiles/s (x=%.3f)" % m.x)
	_check(_approx(m.y, 5.5, 0.01), "grunt stays row 5")
	_check(m.lane == 0 and m.alive, "grunt alive on lane 0")
	# 漏怪：扣血，怪獸唔消失，傳送去下一個未陣亡玩家入口（保留狀態）
	var s2 := _new_sim(41)
	s2.state.players[0].hp = 60.0
	var leak_m = s2.spawn_monster_at("amber", 0, "grunt", 25.0, 5.5)
	s2.drain_events()
	var events: Array = _advance(s2, 0.4)
	var leaks: Array = _events_named(events, "leak")
	_check(_approx(s2.state.players[0].hp, 59.0), "leak -1 hp (got %.2f)" % s2.state.players[0].hp)
	_check(leaks.size() == 1, "leak event (got %d)" % leaks.size())
	if leaks.size() == 1:
		_check(leaks[0].get("victim", "") == "crimson" and int(leaks[0].get("damage", 0)) == 1 and leaks[0].get("monster_type", "") == "grunt" and leaks[0].get("owner", "") == "amber" and int(leaks[0].get("lane", -1)) == 0, "leak event payload")
	_check(leak_m.alive, "leaked monster stays alive")
	_check(s2.state.monsters.size() == 1, "leaked monster not removed")
	_check(leak_m.lane == 1, "leaked monster teleported to next alive lane 1 (got %d)" % leak_m.lane)
	_check(leak_m.x >= 0.5 - 1e-9 and leak_m.x <= 0.8 + 1e-9, "teleport x in entry range (%.3f)" % leak_m.x)
	_check(leak_m.y >= 5.15 - 1e-9 and leak_m.y <= 5.85 + 1e-9, "teleport y in entry range (%.3f)" % leak_m.y)
	var tps: Array = _events_named(events, "teleport")
	_check(tps.size() == 1, "teleport event")
	if tps.size() == 1:
		_check(int(tps[0].get("monster_id", -1)) == leak_m.id and tps[0].get("monster_type", "") == "grunt" and tps[0].get("owner", "") == "amber" and int(tps[0].get("from_lane", -1)) == 0 and int(tps[0].get("to_lane", -1)) == 1 and int(tps[0].get("damage", -1)) == 1 and tps[0].get("victim", "") == "crimson", "teleport event payload")
	# 重甲漏怪扣 2
	var s3 := _new_sim(42)
	s3.state.players[0].hp = 20.0
	var brute_leak = s3.spawn_monster_at("amber", 0, "brute", 25.0, 5.5)
	s3.drain_events()
	_advance(s3, 0.7)
	_check(_approx(s3.state.players[0].hp, 18.0), "brute leak -2 hp (hp=%.2f)" % s3.state.players[0].hp)
	_check(brute_leak.alive and brute_leak.lane == 1, "brute teleported to lane 1 alive")
	# 傳送保留 HP／護盾／等級／星級／限時效果／隱身／主人
	var s3b := _new_sim(43)
	s3b.state.players[0].hp = 60.0
	var shade = s3b.spawn_monster_at("amber", 0, "shade", 25.0, 5.5, {"level": 2, "star": 2})
	shade.hp = 30.0
	shade.shield = 7.0
	shade.max_shield = 10.0
	shade.shield_cooldown = 99.0
	shade.slow_until = 5.0
	shade.slow_pct = 0.4
	s3b.drain_events()
	events = _advance(s3b, 0.5)
	_check(shade.alive and shade.lane == 1, "shade teleported alive to lane 1 (lane=%d)" % shade.lane)
	_check(_approx(shade.hp, 30.0) and _approx(shade.shield, 7.0) and _approx(shade.max_shield, 10.0), "teleport keeps hp/shield")
	_check(int(shade.level) == 2 and int(shade.star) == 2, "teleport keeps level/star")
	_check(_approx(shade.slow_until, 5.0) and _approx(shade.slow_pct, 0.4), "teleport keeps timed effects")
	_check(shade.owner == "amber" and not shade.revealed, "teleport keeps owner and invisibility")
	_check(_approx(s3b.state.players[0].hp, 59.0), "shade leak still -1 hp")
	# 陣亡玩家賽道出口：唔扣血，照傳送去下一個生還者
	var s3c := _new_sim(44)
	s3c.state.players[0].alive = false
	s3c.state.players[0].hp = 0.0
	var dead_lane_m = s3c.spawn_monster_at("amber", 0, "grunt", 25.0, 5.5)
	s3c.drain_events()
	events = _advance(s3c, 0.4)
	_check(_events_named(events, "leak").is_empty(), "dead lane exit emits no leak")
	tps = _events_named(events, "teleport")
	_check(tps.size() == 1, "dead lane exit teleports (got %d)" % tps.size())
	if tps.size() == 1:
		_check(int(tps[0].get("from_lane", -1)) == 0 and int(tps[0].get("to_lane", -1)) == 1 and int(tps[0].get("damage", -1)) == 0 and tps[0].get("victim", "") == "crimson", "dead lane teleport payload")
	_check(dead_lane_m.alive and dead_lane_m.lane == 1, "dead-lane monster lands lane 1")
	_check(_approx(s3c.state.players[1].hp, 100.0) and _approx(s3c.state.players[3].hp, 100.0), "nobody damaged on dead lane exit")
	# 破城：行到塔附近就停低拆塔
	var s4 := _new_sim(45)
	_build(s4, 0, "arrow", 5, 5)
	var tower = _tower(s4, 0, 5, 5)
	var ram = s4.spawn_monster_at("azure", 0, "ram", 4.6, 5.5)
	s4.drain_events()
	s4.step()
	s4.drain_events()
	_check(_approx(tower.hp, 145.0), "ram hits tower for 15 (hp=%.1f)" % tower.hp)
	_check(_approx(ram.x, 4.6), "ram stops to siege (x=%.4f)" % ram.x)
	_check(ram.target_tower_id == tower.id, "ram target tower id")
	_check(_approx(ram.attack_cooldown, 1.0), "ram attack cooldown 1.0")
	# 行遠少少就唔打
	var s5 := _new_sim(46)
	_build(s5, 0, "arrow", 5, 5)
	var t5 = _tower(s5, 0, 5, 5)
	var ram5 = s5.spawn_monster_at("azure", 0, "ram", 3.0, 5.5)
	s5.step()
	s5.drain_events()
	_check(_approx(t5.hp, 160.0), "ram out of reach no damage")
	_check(ram5.x > 3.0, "ram moves when no tower in reach")
	_check(ram5.target_tower_id == -1, "ram no target out of reach")
	# 拆爆塔
	tower.hp = 10.0
	events = _advance(s4, 1.2)
	_check(_tower(s4, 0, 5, 5) == null, "ram destroys tower")
	_check(_events_named(events, "towerDestroyed").size() == 1, "towerDestroyed event by ram")
	_check(not s4.is_blocked(s4.state.lanes[0], 5, 5), "ram freed cell")
	_check(s4.path_length(0) == 25, "path back to 25")
	_check(ram.target_tower_id == -1, "ram clears target after destroy")
	# 破城只打自己 lane 嘅塔
	var s6 := _new_sim(47)
	_build(s6, 1, "arrow", 5, 5)
	var t6 = _tower(s6, 1, 5, 5)
	var ram6 = s6.spawn_monster_at("azure", 0, "ram", 4.6, 5.5)
	s6.step()
	s6.drain_events()
	_check(_approx(t6.hp, 160.0), "ram ignores other lane tower")
	_check(ram6.x > 4.6, "ram on empty lane keeps moving")
	# 移動揀最短路線（繞過塔）
	var s7 := _new_sim(48)
	_build(s7, 0, "arrow", 5, 5)
	var m7 = s7.spawn_monster_at("crimson", 0, "grunt", 4.5, 5.5)
	s7.drain_events()
	_advance(s7, 1.5)
	_check(m7.alive and absf(m7.y - 5.5) > 0.2, "grunt detours around tower (x=%.2f y=%.2f)" % [m7.x, m7.y])


func _test_monster_spawn_spacing() -> void:
	# 繪圖半徑：正值、大怪大過細怪。
	var all_radii_ok := true
	for type in GameData.MONSTERS.keys():
		if float(GameData.MONSTER_RADIUS.get(type, 0.0)) <= 0.0:
			all_radii_ok = false
	_check(all_radii_ok, "every monster type has a positive draw radius")
	_check(GameData.MONSTER_RADIUS["titan"] > GameData.MONSTER_RADIUS["grunt"], "titan bigger than grunt")
	_check(GameData.MONSTER_RADIUS["grunt"] > GameData.MONSTER_RADIUS["swarm"], "grunt bigger than swarm")

	# 出怪間隔：保證同款怪之間距離 >= 視覺直徑（× 少少餘量）。
	var stagger_all_ok := true
	for type in GameData.MONSTERS.keys():
		if GameData.monster_spawn_stagger(type, 1) <= 0.0:
			stagger_all_ok = false
	_check(stagger_all_ok, "every monster type has a positive spawn stagger")
	var grunt_stagger: float = GameData.monster_spawn_stagger("grunt", 1)
	var swarm_stagger: float = GameData.monster_spawn_stagger("swarm", 1)
	_check(grunt_stagger > swarm_stagger, "bigger/slower grunt staggers more than swarm")
	var gap_tiles: float = grunt_stagger * GameData.monster_speed_of("grunt", 1)
	var need_tiles: float = 2.0 * float(GameData.MONSTER_RADIUS["grunt"]) / GameData.TILE
	_check(gap_tiles >= need_tiles, "grunt spawn gap covers visual diameter (%.3f >= %.3f tiles)" % [gap_tiles, need_tiles])
	_check(_approx(GameData.monster_spawn_stagger("grunt", 1), grunt_stagger), "stagger deterministic")
	# 最快怪都唔會低過最短間隔。
	var min_stagger: float = INF
	for type in GameData.MONSTERS.keys():
		min_stagger = minf(min_stagger, GameData.monster_spawn_stagger(type, 1))
	_check(min_stagger >= GameData.MONSTER_SPAWN_STAGGER_MIN - 1e-9, "stagger never below min (%.3f)" % min_stagger)

	# 同款怪連出：到齊之後保持唔重疊（距離 >= 直徑）。
	var s1 := _new_sim(101)
	for i in range(5):
		var m = s1.spawn_monster_at("crimson", 0, "grunt", 0.5, 5.5)
		m.spawn_delay = float(i) * grunt_stagger
	for _i in range(90):
		s1._update_movement(GameData.FIXED_DT)
	var min_d: float = INF
	for a in range(s1.state.monsters.size()):
		for b in range(a + 1, s1.state.monsters.size()):
			var pa = s1.state.monsters[a]
			var pb = s1.state.monsters[b]
			min_d = minf(min_d, _hypot(pa.x - pb.x, pa.y - pb.y))
	_check(min_d >= need_tiles - 1e-3, "staggered grunts stay visually separated (min=%.3f need=%.3f)" % [min_d, need_tiles])

	# 冇體積阻塞：快怪可以超越慢怪，唔會卡住。
	var s2 := _new_sim(102)
	var slow = s2.spawn_monster_at("crimson", 0, "brute", 3.0, 5.5)
	var fast = s2.spawn_monster_at("crimson", 0, "runner", 2.0, 5.5)
	var overtook := false
	for _i in range(90):
		s2._update_movement(GameData.FIXED_DT)
		if fast.x > slow.x:
			overtook = true
	_check(overtook, "faster runner can pass slower brute (no body blocking)")

	# 攻城怪停低拆塔：後面隻怪唔會排隊，可以照行。
	var s3 := _new_sim(103)
	_build(s3, 0, "arrow", 5, 4)
	var t3 = _tower(s3, 0, 5, 4)
	t3.hp = 100000.0
	var ram = s3.spawn_monster_at("crimson", 0, "ram", 4.5, 5.5)
	var follower = s3.spawn_monster_at("crimson", 0, "grunt", 3.2, 5.5)
	for _i in range(60):
		s3._update_movement(GameData.FIXED_DT)
	_check(_approx(ram.x, 4.5, 1e-5), "siege ram stays put while tower in reach (x=%.4f)" % ram.x)
	_check(follower.x > 4.5, "follower walks past sieging ram (x=%.2f)" % follower.x)

	# 暈眩怪停低：後面隻怪唔會排隊。
	var s4 := _new_sim(104)
	var front = s4.spawn_monster_at("crimson", 0, "grunt", 3.0, 5.5)
	front.stun_until = 5.0
	var back = s4.spawn_monster_at("crimson", 0, "grunt", 2.0, 5.5)
	for _i in range(90):
		s4._update_movement(GameData.FIXED_DT)
	_check(_approx(front.x, 3.0, 1e-5), "stunned front stays put (x=%.4f)" % front.x)
	_check(back.x > 3.5, "monster behind stunned front keeps walking (x=%.2f)" % back.x)

	# 入口一次過多隻：唔會互相推開／卡住，各自照行。
	var s5 := _new_sim(105)
	var entry = s5.spawn_monster_at("crimson", 0, "grunt", 0.5, 5.5)
	var entry2 = s5.spawn_monster_at("crimson", 0, "grunt", 0.5, 5.5)
	for _i in range(30):
		s5._update_movement(GameData.FIXED_DT)
	_check(entry.x > 0.9 and entry2.x > 0.9, "entry monsters advance freely without queueing")

	# 漏怪唔排隊：10 隻同一 tick 漏入同一條賽道，全部即刻喺入口出現兼即刻郁。
	var s6 := _new_sim(106)
	var grunt_gap: float = GameData.monster_spawn_stagger("grunt", 1)
	var leakers: Array = []
	for _i in range(10):
		leakers.append(s6.spawn_monster_at("amber", 0, "grunt", 25.0, 5.5))
	s6.drain_events()
	for _i in range(12):
		s6._update_movement(GameData.FIXED_DT)
	var leaker_lane_ok := true
	for m in leakers:
		if m.lane != 1:
			leaker_lane_ok = false
	_check(leaker_lane_ok, "10 same-tick leakers all land on lane 1")
	var leak_delay_ok := true
	var entry_xs: Array = []
	for m in leakers:
		if not _approx(m.spawn_delay, 0.0):
			leak_delay_ok = false
		entry_xs.append(m.x)
	_check(leak_delay_ok, "same-tick leakers teleport immediately (all delays 0)")
	for _i in range(3):
		s6._update_movement(GameData.FIXED_DT)
	var all_moved := true
	for i in range(leakers.size()):
		if leakers[i].x <= float(entry_xs[i]) + 1e-6:
			all_moved = false
	_check(all_moved, "all leakers move out of entry immediately without waiting")

	# 連續兩次召喚同一條賽道：兩批各自按同樣節奏同時進行，唔會第二批排喺第一批後面。
	var s7 := _new_sim(107)
	s7.state.t = float(GameData.SUMMON_LOCK)
	s7.state.next_income_at = 9999.0
	s7.state.next_base_wave_at = 9999.0
	s7.state.players[0].gold = 1000
	s7.apply_action("crimson", {"kind": "summon", "monster_type": "grunt"})
	s7.apply_action("crimson", {"kind": "summon", "monster_type": "grunt"})
	var batch_delays: Array = []
	for m in _monsters_of(s7, "grunt"):
		batch_delays.append(m.spawn_delay)
	batch_delays.sort()
	_check(batch_delays.size() == 20, "two summons spawn 20 monsters (got %d)" % batch_delays.size())
	var parallel_ok := true
	for i in range(10):
		var expect_delay: float = float(i) * grunt_gap
		if not _approx(float(batch_delays[i * 2]), expect_delay):
			parallel_ok = false
		if not _approx(float(batch_delays[i * 2 + 1]), expect_delay):
			parallel_ok = false
	_check(parallel_ok, "two back-to-back summons stagger in parallel (max delay %.3f, not chained)" % (grunt_gap * 9.0))
	_check(_approx(float(batch_delays[19]), 9.0 * grunt_gap), "second batch starts at 0 delay, not after first batch")
	# 過咗半個 stagger：兩批嘅第一隻都已經郁，後面嘅都仲等緊。
	_advance(s7, grunt_gap * 0.5)
	var first_moved := 0
	for m in _monsters_of(s7, "grunt"):
		if float(m.spawn_delay) <= 0.0:
			first_moved += 1
	_check(first_moved == 2, "both batches' first grunts move together (got %d)" % first_moved)

	# 基礎波仍然錯開出場；召喚唔受基礎波入口閘影響，照自己節奏同時開始。
	var s8 := _new_sim(108)
	s8.state.t = float(GameData.SUMMON_LOCK)
	s8.state.next_income_at = 9999.0
	s8.state.next_base_wave_at = s8.state.t
	s8.state.players[0].gold = 1000
	var wave_stats: Dictionary = GameData.base_wave_stats(GameData.base_wave_number(s8.state.t))
	s8._update_base_wave()
	var wave_ids: Dictionary = {}
	for m in s8.state.monsters:
		if m.owner == "crimson" and m.lane == 1 and m.type == "grunt":
			wave_ids[m.id] = true
	s8.state.next_base_wave_at = 9999.0
	s8.apply_action("crimson", {"kind": "summon", "monster_type": "grunt"})
	var wave_delays: Array = []
	var summon_delays: Array = []
	for m in s8.state.monsters:
		if m.owner == "crimson" and m.lane == 1 and m.type == "grunt":
			if wave_ids.has(m.id):
				wave_delays.append(m.spawn_delay)
			else:
				summon_delays.append(m.spawn_delay)
	wave_delays.sort()
	summon_delays.sort()
	var need_gap: float = minf(grunt_gap, GameData.monster_spawn_stagger("grunt", 1, float(wave_stats["speed_mult"])))
	var wave_min_sep: float = INF
	for i in range(1, wave_delays.size()):
		wave_min_sep = minf(wave_min_sep, wave_delays[i] - wave_delays[i - 1])
	var summon_stagger_ok := true
	for i in range(summon_delays.size()):
		if not _approx(float(summon_delays[i]), float(i) * grunt_gap):
			summon_stagger_ok = false
	_check(summon_delays.size() == 10 and summon_stagger_ok, "summon keeps its own stagger alongside base wave")
	_check(_approx(float(summon_delays[0]), 0.0), "summon ignores base wave's entry gate")
	_check(wave_min_sep >= need_gap - 1e-4, "base wave keeps its own entry spacing (min sep %.3f >= %.3f)" % [wave_min_sep, need_gap])


# ---------------------------------------------------------------------------
func _test_combat_basics() -> void:
	# 箭塔傷害、擊殺、賞金
	var s := _new_sim(50)
	_build(s, 0, "arrow", 5, 5)
	var tower = _tower(s, 0, 5, 5)
	var g = s.spawn_monster_at("azure", 0, "grunt", 6.0, 5.5)
	s.drain_events()
	var p = s.state.players[0]
	var gold_before: int = p.gold
	var events: Array = _step_once(s)
	_check(_approx(g.hp, 29.0), "arrow deals 11 to grunt (hp=%.2f)" % g.hp)
	_check(_approx(tower.cooldown, 0.7, 1e-6), "arrow cooldown 0.7")
	var shots: Array = _events_named(events, "shot")
	_check(shots.size() == 1 and shots[0].get("tower_type", "") == "arrow" and int(shots[0].get("tower_id", -1)) == tower.id, "shot event arrow")
	if shots.size() == 1:
		_check(_approx(float(shots[0]["x"]), g.x, 1e-9) and _approx(float(shots[0]["y"]), g.y, 1e-9), "shot event target pos")
		_check(int(shots[0].get("lane", -1)) == 0 and int(shots[0].get("col", -1)) == 5 and int(shots[0].get("row", -1)) == 5, "shot event tower pos")
	# 一擊即殺 + 賞金（g2 行前啲，所以係「最前」目標）
	var g2 = s.spawn_monster_at("azure", 0, "grunt", 7.0, 5.5)
	g2.hp = 5.0
	s.drain_events()
	tower.cooldown = 0.0
	events = _step_once(s)
	_check(not g2.alive, "arrow kills low hp grunt")
	_check(p.gold == gold_before + 3, "kill bounty +3 (gold=%d)" % p.gold)
	_check(p.killed_bounty == 3, "killed_bounty accumulates (got %d)" % p.killed_bounty)
	var kills: Array = _events_named(events, "kill")
	_check(kills.size() == 1, "one kill event")
	if kills.size() == 1:
		_check(kills[0].get("defender", "") == "crimson" and int(kills[0].get("bounty", 0)) == 3 and kills[0].get("monster_type", "") == "grunt" and kills[0].get("owner", "") == "azure" and int(kills[0].get("lane", -1)) == 0, "kill event payload")
	# 防護：重甲 4 → 11-4=7
	var s2 := _new_sim(51)
	_build(s2, 0, "arrow", 5, 5)
	var brute = s2.spawn_monster_at("azure", 0, "brute", 6.0, 5.5)
	s2.drain_events()
	s2.step()
	s2.drain_events()
	_check(_approx(brute.hp, 193.0), "brute armor 4: 11-4=7 (hp=%.2f)" % brute.hp)
	# 護甲最少打 1 + 免疫減速
	var s3 := _new_sim(52)
	_build(s3, 0, "frost", 5, 5)
	var col = s3.spawn_monster_at("azure", 0, "colossus", 6.0, 5.5)
	s3.drain_events()
	s3.step()
	s3.drain_events()
	_check(_approx(col.hp, 539.0), "min damage 1 vs high armor (hp=%.2f)" % col.hp)
	_check(col.slow_until == 0.0 and col.slow_pct == 0.0, "unslowable not slowed")
	# 範圍外唔射
	var s4 := _new_sim(53)
	_build(s4, 0, "arrow", 5, 5)
	var far = s4.spawn_monster_at("azure", 0, "colossus", 10.0, 5.5)
	s4.drain_events()
	events = _step_once(s4)
	_check(_events_named(events, "shot").is_empty(), "no shot out of range")
	_check(_approx(far.hp, 540.0), "far monster untouched")
	# 死咗嘅 lane 主人，座塔唔會射
	var s5 := _new_sim(54)
	_build(s5, 0, "arrow", 5, 5)
	var m5 = s5.spawn_monster_at("crimson", 0, "grunt", 6.0, 5.5)
	s5.state.players[0].alive = false
	s5.drain_events()
	s5._reveal_targets()
	s5._update_combat(GameData.FIXED_DT)
	events = s5.drain_events()
	_check(_events_named(events, "shot").is_empty() and _approx(m5.hp, 40.0), "dead lane owner tower doesn't fire")
	# 塔被打爆之後唔再射
	var s6 := _new_sim(55)
	_build(s6, 0, "arrow", 5, 5)
	var t6 = _tower(s6, 0, 5, 5)
	t6.hp = 1.0
	var g6 = s6.spawn_monster_at("azure", 0, "bomber", 5.0, 5.5)
	g6.hp = 1.0
	s6.drain_events()
	events = _advance(s6, 0.1)
	_check(_tower(s6, 0, 5, 5) == null, "bomb kills tower after arrow shot kills bomber? tower gone")
	# 箭塔射程 3.5 邊界：3.3 打得中、3.75 打唔中
	var s7 := _new_sim(56)
	_build(s7, 0, "arrow", 5, 5)
	var in_r = s7.spawn_monster_at("azure", 0, "grunt", 8.8, 5.5)   # 起步 3.3
	var out_r = s7.spawn_monster_at("azure", 0, "grunt", 9.2, 5.5)  # 起步 3.7 → 行一步 3.747
	s7.drain_events()
	s7.step()
	s7.drain_events()
	_check(_approx(in_r.hp, 29.0), "target at 3.35 in range (hp=%.1f)" % in_r.hp)
	_check(_approx(out_r.hp, 40.0), "target at 3.75 out of range (hp=%.1f)" % out_r.hp)


# ---------------------------------------------------------------------------
func _test_targeting_aoe_specials() -> void:
	# 狙擊塔揀最高 HP
	var s := _new_sim(60)
	_build(s, 0, "sniper", 5, 5)
	var a = s.spawn_monster_at("azure", 0, "grunt", 6.2, 5.5)
	var b = s.spawn_monster_at("azure", 0, "grunt", 7.5, 5.5)
	b.hp = 70.0
	b.max_hp = 70.0
	s.drain_events()
	s.step()
	s.drain_events()
	_check(_approx(b.hp, 15.0), "sniper picks strongest 70→15 (got %.1f)" % b.hp)
	_check(_approx(a.hp, 40.0), "sniper leaves weaker untouched (got %.1f)" % a.hp)
	# 箭塔揀最接近出口
	var s2 := _new_sim(61)
	_build(s2, 0, "arrow", 5, 5)
	var near = s2.spawn_monster_at("azure", 0, "grunt", 6.0, 5.5)
	var far2 = s2.spawn_monster_at("azure", 0, "grunt", 8.0, 5.5)
	s2.drain_events()
	s2.step()
	s2.drain_events()
	_check(_approx(far2.hp, 29.0) and _approx(near.hp, 40.0), "arrow targets one furthest along path (far=%.1f near=%.1f)" % [far2.hp, near.hp])
	# 雙管塔打 2 個目標
	var s3 := _new_sim(62)
	_build(s3, 0, "twin", 5, 5)
	var t_a = s3.spawn_monster_at("azure", 0, "grunt", 6.0, 5.5)
	var t_b = s3.spawn_monster_at("azure", 0, "grunt", 7.0, 5.5)
	var t_c = s3.spawn_monster_at("azure", 0, "grunt", 7.8, 5.5)
	s3.drain_events()
	s3.step()
	s3.drain_events()
	_check(_approx(t_b.hp, 31.0) and _approx(t_c.hp, 31.0), "twin hits 2 front targets for 9 (%.1f, %.1f)" % [t_b.hp, t_c.hp])
	_check(_approx(t_a.hp, 40.0), "twin leaves rear target alone (hp=%.1f)" % t_a.hp)
	# 砲塔濺射優先打最前（first）
	var s4 := _new_sim(63)
	_build(s4, 0, "cannon", 5, 5)
	var c1 = s4.spawn_monster_at("azure", 0, "grunt", 7.2, 5.5)
	var c2 = s4.spawn_monster_at("azure", 0, "grunt", 7.5, 5.5)
	var c3 = s4.spawn_monster_at("azure", 0, "grunt", 7.8, 5.5)
	var c4 = s4.spawn_monster_at("azure", 0, "grunt", 3.0, 5.5)
	s4.drain_events()
	s4.step()
	s4.drain_events()
	_check(_approx(c1.hp, 10.0) and _approx(c2.hp, 10.0) and _approx(c3.hp, 10.0), "cannon splash hits cluster (%.1f, %.1f, %.1f)" % [c1.hp, c2.hp, c3.hp])
	_check(_approx(c4.hp, 40.0), "cannon splash doesn't hit far (hp=%.1f)" % c4.hp)
	# 砲塔唔再揀最密嗰堆：最前單隻 vs 後面 3 隻密堆 → 打最前
	var s4b := _new_sim(631)
	_build(s4b, 0, "cannon", 5, 5)
	var lone = s4b.spawn_monster_at("azure", 0, "grunt", 7.8, 5.5, {"hp_mult": 0.25})
	var d1 = s4b.spawn_monster_at("azure", 0, "grunt", 6.0, 5.3)
	var d2 = s4b.spawn_monster_at("azure", 0, "grunt", 6.0, 5.5)
	var d3 = s4b.spawn_monster_at("azure", 0, "grunt", 6.0, 5.7)
	s4b.drain_events()
	s4b.step()
	s4b.drain_events()
	_check(not lone.alive, "cannon first targets front lone monster")
	_check(_approx(d1.hp, 40.0) and _approx(d2.hp, 40.0) and _approx(d3.hp, 40.0), "cannon first ignores dense rear cluster (%.1f, %.1f, %.1f)" % [d1.hp, d2.hp, d3.hp])
	# 火焰塔範圍脈衝
	var s5 := _new_sim(64)
	_build(s5, 0, "flame", 5, 5)
	var f1 = s5.spawn_monster_at("azure", 0, "grunt", 6.5, 5.5)
	var f2 = s5.spawn_monster_at("azure", 0, "grunt", 6.8, 5.5)
	var f3 = s5.spawn_monster_at("azure", 0, "grunt", 3.0, 5.5)
	s5.drain_events()
	var ev5: Array = _step_once(s5)
	_check(_approx(f1.hp, 36.0) and _approx(f2.hp, 36.0), "flame aoe hits all in range (%.1f, %.1f)" % [f1.hp, f2.hp])
	_check(_approx(f3.hp, 40.0), "flame doesn't hit out of range (hp=%.1f)" % f3.hp)
	_check(_events_named(ev5, "shot").size() == 2, "flame emits 2 shots")
	_check(_approx(_tower(s5, 0, 5, 5).cooldown, 0.6, 1e-6), "flame cooldown 0.6")
	# 毒塔：直接傷害扣甲，毒傷無視護甲
	var s6 := _new_sim(65)
	_build(s6, 0, "venom", 2, 5)
	var brute = s6.spawn_monster_at("azure", 0, "brute", 4.0, 5.5)
	s6.drain_events()
	_advance(s6, 1.0)
	_check(absf(brute.hp - (200.0 - 1.0 - 29.0 * (5.0 / 30.0))) < 0.05, "venom direct 1 + poison ignores armor (hp=%.4f)" % brute.hp)
	_check(brute.poison_until > s6.state.t and _approx(brute.poison_dps, 5.0), "poison applied dps 5")
	# 冰塔減速
	var s7 := _new_sim(66)
	_build(s7, 0, "frost", 2, 5)
	var runner = s7.spawn_monster_at("azure", 0, "runner", 4.0, 5.5)
	s7.drain_events()
	s7.step()
	s7.drain_events()
	_check(_approx(runner.x, 4.0 + 2.6 / 30.0, 1e-5), "runner moves full speed before slow (x=%.5f)" % runner.x)
	_check(_approx(runner.hp, 39.0), "frost deals 6")
	_check(_approx(runner.slow_pct, 0.3) and runner.slow_until > s7.state.t, "slow applied 30%")
	s7.step()
	s7.drain_events()
	_check(_approx(runner.x, 4.0 + 2.6 / 30.0 + 2.6 * 0.7 / 30.0, 1e-5), "runner slowed to 70%% speed (x=%.5f)" % runner.x)
	_check(_approx(runner.hp, 39.0), "frost cooldown prevents double hit")
	# 電塔連鎖 2 跳，不減傷
	var s8 := _new_sim(67)
	_build(s8, 0, "tesla", 5, 5)
	var e1 = s8.spawn_monster_at("azure", 0, "grunt", 6.6, 5.5)
	var e2 = s8.spawn_monster_at("azure", 0, "grunt", 7.1, 5.5)
	var e3 = s8.spawn_monster_at("azure", 0, "grunt", 7.6, 5.5)
	var e4 = s8.spawn_monster_at("azure", 0, "grunt", 8.1, 5.5)
	s8.drain_events()
	var ev8: Array = _step_once(s8)
	_check(_approx(e4.hp, 24.0, 1e-3), "tesla primary 16 (hp=%.4f)" % e4.hp)
	_check(_approx(e3.hp, 24.0, 1e-3), "tesla chain hop 1 = 16 (hp=%.4f)" % e3.hp)
	_check(_approx(e2.hp, 24.0, 1e-3), "tesla chain hop 2 = 16 (hp=%.4f)" % e2.hp)
	_check(_approx(e1.hp, 40.0, 1e-3), "tesla chain stops after 2 hops (hp=%.4f)" % e1.hp)
	_check(_events_named(ev8, "shot").size() == 3, "tesla 3 shots")
	_check(_approx(_tower(s8, 0, 5, 5).cooldown, 1.1, 1e-6), "tesla cooldown 1.1")
	# 增幅塔：攻速 +20%，唔疊加，自己唔攻擊
	var s9 := _new_sim(68)
	_build(s9, 0, "arrow", 5, 5)
	var arrow = _tower(s9, 0, 5, 5)
	_check(_approx(s9._effective_interval(arrow), 0.7), "no amp interval 0.7")
	_build(s9, 0, "amplifier", 7, 5)
	_check(_approx(s9._effective_interval(arrow), 0.56), "amp lv1 interval 0.56 (got %.4f)" % s9._effective_interval(arrow))
	var amp = _tower(s9, 0, 7, 5)
	s9.state.players[0].gold = 1000
	_check(s9.apply_action("crimson", {"kind": "upgrade", "tower_id": amp.id}).get("ok", false), "upgrade amp")
	s9.drain_events()
	_check(_approx(s9._effective_interval(arrow), 0.7 * 0.75), "amp lv2 interval 0.525 (got %.4f)" % s9._effective_interval(arrow))
	_build(s9, 0, "amplifier", 6, 6)
	_check(_approx(s9._effective_interval(arrow), 0.7 * 0.75), "amp doesn't stack")
	var s9b := _new_sim(69)
	_build(s9b, 0, "amplifier", 5, 5)
	var dummy = s9b.spawn_monster_at("azure", 0, "grunt", 6.0, 5.5)
	s9b.drain_events()
	var ev9: Array = _step_once(s9b)
	_check(_events_named(ev9, "shot").is_empty(), "amplifier doesn't fire")
	_check(_approx(dummy.hp, 40.0), "amplifier does no damage")
	# 哨塔反隱
	var s10 := _new_sim(70)
	_build(s10, 0, "arrow", 5, 5)
	var shade = s10.spawn_monster_at("azure", 0, "shade", 7.5, 5.5)
	s10.drain_events()
	var ev10: Array = _step_once(s10)
	_check(not shade.revealed, "shade hidden without watcher")
	_check(_approx(shade.hp, 70.0), "arrow can't hit hidden shade (hp=%.1f)" % shade.hp)
	_check(_events_named(ev10, "shot").is_empty(), "no shot on hidden")
	var s11 := _new_sim(71)
	_build(s11, 0, "watcher", 6, 5)
	_build(s11, 0, "arrow", 5, 6)
	var shade2 = s11.spawn_monster_at("azure", 0, "shade", 7.5, 5.5)
	s11.drain_events()
	ev10 = _step_once(s11)
	_check(shade2.revealed, "watcher reveals shade within its range")
	_check(_approx(shade2.hp, 70.0 - 6.0 - 11.0), "watcher + arrow hit revealed shade (hp=%.1f)" % shade2.hp)
	_check(_events_named(ev10, "shot").size() == 2, "two shots at revealed shade")
	var s12 := _new_sim(72)
	_build(s12, 0, "watcher", 2, 6)
	var shade3 = s12.spawn_monster_at("azure", 0, "shade", 7.5, 5.5)
	s12.drain_events()
	ev10 = _step_once(s12)
	_check(not shade3.revealed and _approx(shade3.hp, 70.0), "shade hidden outside detection")
	_check(_events_named(ev10, "shot").is_empty(), "out-of-detection shade not hit")
	# 破甲塔：周圍護甲 -4，自己唔攻擊
	var s13 := _new_sim(73)
	_build(s13, 0, "armorBreaker", 4, 5)
	_build(s13, 0, "arrow", 5, 5)
	var brute2 = s13.spawn_monster_at("azure", 0, "brute", 5.0, 5.5)
	s13.drain_events()
	var ev13: Array = _step_once(s13)
	_check(_approx(brute2.hp, 189.0), "armorBreaker shreds armor 4→0: 11 dmg (hp=%.1f)" % brute2.hp)
	_check(_events_named(ev13, "shot").size() == 1, "only arrow fires, breaker doesn't")
	# 破甲塔 lv2：-5 護甲，半徑 3.3
	var breaker = _tower(s13, 0, 4, 5)
	s13.state.players[0].gold = 1000
	_check(s13.apply_action("crimson", {"kind": "upgrade", "tower_id": breaker.id}).get("ok", false), "upgrade breaker")
	s13.drain_events()
	var col2 = s13.spawn_monster_at("azure", 0, "colossus", 6.0, 5.5)
	_check(_approx(s13._effective_armor(col2), 0.0), "lv2 breaker removes colossus armor 5 (got %.1f)" % s13._effective_armor(col2))
	var far_col = s13.spawn_monster_at("azure", 0, "colossus", 15.0, 5.5)
	_check(_approx(s13._effective_armor(far_col), 5.0), "breaker out of radius leaves armor")
	# 金庫／增幅／破甲都係 0 傷害塔
	var s14 := _new_sim(74)
	_build(s14, 0, "vault", 5, 5)
	var m14 = s14.spawn_monster_at("azure", 0, "grunt", 6.0, 5.5)
	s14.drain_events()
	ev10 = _step_once(s14)
	_check(_events_named(ev10, "shot").is_empty() and _approx(m14.hp, 40.0), "vault doesn't attack")
	# 對空標籤
	for t in ["arrow", "frost", "watcher", "tesla", "sniper", "twin"]:
		_check(GameData.is_anti_air(t), "%s can hit air" % t)
	for t in ["cannon", "flame", "venom", "amplifier", "armorBreaker", "vault"]:
		_check(not GameData.is_anti_air(t), "%s is not anti-air" % t)
	_check(bool(GameData.TOWERS["armorBreaker"].get("ground_only", false)), "armorBreaker ground_only")
	# 對空塔打飛行怪
	var s15 := _new_sim(75)
	_build(s15, 0, "arrow", 5, 5)
	var bat = s15.spawn_monster_at("azure", 0, "bat", 6.0, 5.5)
	s15.drain_events()
	ev10 = _step_once(s15)
	_check(_approx(bat.hp, 44.0), "arrow hits flying bat for 11 (hp=%.1f)" % bat.hp)
	_check(_events_named(ev10, "shot").size() == 1, "arrow fires at bat")
	# 只打地面嘅塔打唔到飛行怪
	var ground_only := ["cannon", "flame", "venom"]
	for gi in range(ground_only.size()):
		var sg := _new_sim(76 + gi)
		_build(sg, 0, ground_only[gi], 5, 5)
		var bg = sg.spawn_monster_at("azure", 0, "bat", 6.0, 5.5)
		sg.drain_events()
		var evg: Array = _step_once(sg)
		_check(_approx(bg.hp, 55.0) and _events_named(evg, "shot").is_empty(), "%s cannot hit flying bat" % ground_only[gi])
	# 冰塔可以減速飛行怪
	var s16 := _new_sim(80)
	_build(s16, 0, "frost", 5, 5)
	var bat2 = s16.spawn_monster_at("azure", 0, "bat", 6.0, 5.5)
	s16.drain_events()
	s16.step()
	s16.drain_events()
	_check(_approx(bat2.hp, 49.0), "frost hits flying bat for 6 (hp=%.1f)" % bat2.hp)
	_check(_approx(bat2.slow_pct, 0.3) and bat2.slow_until > s16.state.t, "frost slows flying bat")
	s16.step()
	s16.drain_events()
	_check(_approx(bat2.x, 6.0 + 1.8 / 30.0 + 1.8 * 0.7 / 30.0, 1e-4), "slowed bat flies at 70%% speed (x=%.4f)" % bat2.x)
	# 破甲塔唔影響飛行怪護甲
	var s17 := _new_sim(81)
	_build(s17, 0, "armorBreaker", 4, 5)
	_build(s17, 0, "arrow", 5, 5)
	var garg = s17.spawn_monster_at("azure", 0, "gargoyle", 5.0, 5.5)
	s17.drain_events()
	ev10 = _step_once(s17)
	_check(_approx(s17._effective_armor(garg), 4.0), "armorBreaker doesn't shred flying gargoyle (got %.1f)" % s17._effective_armor(garg))
	_check(_approx(garg.hp, 273.0), "arrow 11-4=7 vs gargoyle (hp=%.1f)" % garg.hp)
	_check(_events_named(ev10, "shot").size() == 1, "breaker doesn't fire at gargoyle")


# ---------------------------------------------------------------------------
func _test_shot_fx_events() -> void:
	# SHOT_FX 覆蓋所有會攻擊嘅塔，欄位齊全；未知塔款回落 default
	var attack_towers: Array = []
	for key in GameData.TOWERS.keys():
		var def: Dictionary = GameData.TOWERS[key]
		if float(def.get("damage", 0.0)) > 0.0 and float(def.get("interval", 0.0)) > 0.0:
			attack_towers.append(str(key))
			_check(GameData.SHOT_FX.has(str(key)), "SHOT_FX has %s" % str(key))
			var fx: Dictionary = GameData.shot_fx(str(key))
			for field in ["dur", "tf", "impact", "r_max", "muzzle", "color", "core", "muzzle_dur"]:
				_check(fx.has(field), "%s SHOT_FX has %s" % [str(key), field])
			_check(float(fx.get("dur", 0.0)) > 0.0 and float(fx.get("tf", 0.0)) > 0.0 and float(fx.get("tf", 0.0)) < 1.0, "%s shot tf in (0,1)" % str(key))
			_check(float(fx.get("impact", 0.0)) > 0.0 and float(GameData.shot_hit_delay(str(key))) > 0.0, "%s impact+hit delay positive" % str(key))
			_check(fx.has("muzzle_dur") and float(fx["muzzle_dur"]) > 0.0, "%s muzzle flash duration" % str(key))
	_check(attack_towers.size() >= 9, "attack tower set non-trivial (%d)" % attack_towers.size())
	_check(GameData.shot_fx("not_a_tower") == GameData.SHOT_FX["default"], "unknown tower falls back to default")
	_check(GameData.shot_fx("amplifier") == GameData.SHOT_FX["default"], "support tower falls back to default")

	# 箭塔 shot 事件帶 cast/target 欄位；hit_until 延後到投射物抵達（Q2）
	var s := _new_sim(90)
	_build(s, 0, "arrow", 5, 5)
	var g = s.spawn_monster_at("azure", 0, "grunt", 6.0, 5.5)
	s.drain_events()
	var ev: Array = _step_once(s)
	var shots: Array = _events_named(ev, "shot")
	_check(shots.size() == 1, "arrow shot emitted")
	if shots.size() == 1:
		var a: Dictionary = shots[0]
		_check(int(a.get("cast_id", 0)) >= 1, "arrow cast_id assigned")
		_check(int(a.get("order", -1)) == 0 and int(a.get("cast_size", -1)) == 1, "arrow order 0 / cast_size 1")
		_check(int(a.get("target_id", -1)) == g.id, "arrow target_id matches monster")
		_check(_approx(float(a.get("target_r", -1.0)), float(GameData.MONSTER_RADIUS["grunt"])), "arrow target_r grunt")
		_check(bool(a.get("target_flying", true)) == false, "arrow target_flying false for grunt")
		_check(_approx(g.hit_until, s.state.t + GameData.shot_hit_delay("arrow") + 0.10, 1e-4), "arrow hit_until delayed to impact (%.4f)" % g.hit_until)
		_check(g.hit_until > s.state.t + 0.10, "arrow hit flash waits for projectile")
	var sb := _new_sim(95)
	_build(sb, 0, "arrow", 5, 5)
	var bat = sb.spawn_monster_at("azure", 0, "bat", 6.5, 5.5)
	sb.drain_events()
	var evb: Array = _step_once(sb)
	var bat_shots: Array = _events_named(evb, "shot")
	_check(bat_shots.size() == 1 and bool(bat_shots[0].get("target_flying", false)), "flying target flagged")
	if bat_shots.size() == 1:
		_check(int(bat_shots[0].get("target_id", -1)) == bat.id, "bat target_id")
		_check(_approx(float(bat_shots[0].get("target_r", -1.0)), float(GameData.MONSTER_RADIUS["bat"])), "bat target_r")

	# 雙管：一次 volley 共用 cast_id，order 0/1，cast_size 2
	var s2 := _new_sim(91)
	_build(s2, 0, "twin", 5, 5)
	var t_a = s2.spawn_monster_at("azure", 0, "grunt", 6.0, 5.5)
	var t_b = s2.spawn_monster_at("azure", 0, "grunt", 7.0, 5.5)
	s2.drain_events()
	var ev2: Array = _step_once(s2)
	var tw_shots: Array = _events_named(ev2, "shot")
	_check(tw_shots.size() == 2, "twin emits 2 shots")
	if tw_shots.size() == 2:
		_check(int(tw_shots[0]["cast_id"]) == int(tw_shots[1]["cast_id"]) and int(tw_shots[0]["cast_id"]) >= 1, "twin shares cast_id")
		_check(int(tw_shots[0]["order"]) == 0 and int(tw_shots[1]["order"]) == 1, "twin orders 0,1")
		_check(int(tw_shots[0]["cast_size"]) == 2 and int(tw_shots[1]["cast_size"]) == 2, "twin cast_size 2")
		_check(int(tw_shots[0]["target_id"]) != int(tw_shots[1]["target_id"]), "twin targets differ")
		_check(_approx(t_a.hit_until, s2.state.t + GameData.shot_hit_delay("twin") + 0.10, 1e-4) and _approx(t_b.hit_until, t_a.hit_until, 1e-6), "twin both hit_until delayed")

	# 火焰：一次脈衝共用 cast_id，order 0..N-1，cast_size N，逐目標 stagger
	var s3 := _new_sim(92)
	_build(s3, 0, "flame", 5, 5)
	var f1 = s3.spawn_monster_at("azure", 0, "grunt", 6.2, 5.5)
	var f2 = s3.spawn_monster_at("azure", 0, "grunt", 6.6, 5.5)
	var f3 = s3.spawn_monster_at("azure", 0, "grunt", 7.0, 5.5)
	s3.drain_events()
	var ev3: Array = _step_once(s3)
	var fl_shots: Array = _events_named(ev3, "shot")
	_check(fl_shots.size() == 3, "flame emits 3 shots")
	if fl_shots.size() == 3:
		var cid: int = int(fl_shots[0]["cast_id"])
		var orders: Array = []
		var ids: Array = []
		var f_delay: float = GameData.shot_hit_delay("flame")
		var f_stagger: float = float(GameData.shot_fx("flame")["stagger"])
		var mon_by_id: Dictionary = {f1.id: f1, f2.id: f2, f3.id: f3}
		var hit_ok: bool = true
		for sh in fl_shots:
			_check(int(sh["cast_id"]) == cid and cid >= 1, "flame shares cast_id")
			_check(int(sh["cast_size"]) == 3, "flame cast_size 3")
			orders.append(int(sh["order"]))
			ids.append(int(sh["target_id"]))
			var target = mon_by_id.get(int(sh["target_id"]), null)
			var expected: float = s3.state.t + f_delay + f_stagger * float(mini(int(sh["order"]), 3)) + 0.10
			if target == null or not _approx(target.hit_until, expected, 1e-4):
				hit_ok = false
		orders.sort()
		ids.sort()
		_check(orders == [0, 1, 2], "flame orders 0,1,2 (%s)" % str(orders))
		_check(ids == [f1.id, f2.id, f3.id], "flame distinct target ids")
		_check(hit_ok, "flame hit_until per-target staggered")

	# 電塔連鎖：一條 cast，order = hop，逐跳 hit_until
	var s4 := _new_sim(93)
	_build(s4, 0, "tesla", 5, 5)
	var e1 = s4.spawn_monster_at("azure", 0, "grunt", 6.2, 5.5)
	var e2 = s4.spawn_monster_at("azure", 0, "grunt", 7.2, 5.5)
	var e3 = s4.spawn_monster_at("azure", 0, "grunt", 8.2, 5.5)
	s4.drain_events()
	var ev4: Array = _step_once(s4)
	var te_shots: Array = _events_named(ev4, "shot")
	_check(te_shots.size() == 3, "tesla emits 3 shots")
	if te_shots.size() == 3:
		var tcid: int = int(te_shots[0]["cast_id"])
		var hop_delay: float = GameData.shot_hit_delay("tesla")
		var mon_by_id2: Dictionary = {e1.id: e1, e2.id: e2, e3.id: e3}
		var hops_ok: bool = true
		for i in range(3):
			var sh: Dictionary = te_shots[i]
			_check(int(sh["cast_id"]) == tcid and tcid >= 1, "tesla shares cast_id")
			_check(int(sh["order"]) == i and int(sh["cast_size"]) == 3, "tesla hop %d order/cast_size" % i)
			var target = mon_by_id2.get(int(sh["target_id"]), null)
			var expected: float = s4.state.t + hop_delay * float(i + 1) + 0.10
			if target == null or not _approx(target.hit_until, expected, 1e-4):
				hops_ok = false
		_check(hops_ok, "tesla hit_until increases per hop")
		_check(int(te_shots[0]["target_id"]) == e3.id, "tesla primary is farthest (e3)")

	# aim_target 跟 sim targeting 規則（箭塔揀最接近出口），無目標／無 lane 回 null
	var s5 := _new_sim(94)
	_build(s5, 0, "arrow", 5, 5)
	var tw5 = _tower(s5, 0, 5, 5)
	_check(s5.aim_target(tw5) == null, "aim_target null when no monsters")
	var near5 = s5.spawn_monster_at("azure", 0, "grunt", 6.0, 5.5)
	var far5 = s5.spawn_monster_at("azure", 0, "grunt", 8.0, 5.5)
	_check(s5.aim_target(tw5) == far5, "aim_target follows arrow farthest-along rule")
	s5.state.players[0].alive = false
	_check(s5.aim_target(tw5) == null, "aim_target null when lane owner dead")
	_check(s5.aim_target(null) == null, "aim_target null for null tower")


# ---------------------------------------------------------------------------
func _test_monster_abilities() -> void:
	# 盾衛
	var s := _new_sim(82)
	var sh = s.spawn_monster_at("azure", 0, "shield", 1.0, 5.5)
	_check(_approx(sh.max_shield, 35.0) and _approx(sh.shield, 35.0), "shield starts 35")
	s._apply_raw_damage(sh, 30.0)
	_check(_approx(sh.shield, 5.0) and _approx(sh.hp, 150.0), "shield absorbs 30")
	_check(_approx(sh.shield_cooldown, 5.0), "shield cooldown 5 when damaged")
	s._apply_raw_damage(sh, 15.0)
	_check(_approx(sh.shield, 0.0) and _approx(sh.hp, 140.0), "overflow goes to hp (hp=%.1f)" % sh.hp)
	for _i in range(5):
		s._update_monster_abilities(1.0)
	_check(_approx(sh.shield, 0.0), "shield not yet restored at 5s")
	s._update_monster_abilities(1.0)
	_check(_approx(sh.shield, 35.0), "shield restored after cooldown")
	var sh2 = s.spawn_monster_at("azure", 0, "shield", 1.0, 5.5, {"star": 2, "level": 3})
	_check(_approx(sh2.max_shield, round(35.0 * 1.15)), "2★ shield 40")
	_check(_approx(sh2.max_hp, round(150.0 * 1.75 * 1.15)), "lv3 2★ shield hp 302 (got %.0f)" % sh2.max_hp)
	_check(_approx(GameData.monster_armor_of("shield", 3), 3.0, 1e-9), "lv3 shield armor 1+2")
	# 僧侶
	var s2 := _new_sim(83)
	var healer = s2.spawn_monster_at("azure", 2, "healer", 2.0, 5.5)
	var ally = s2.spawn_monster_at("azure", 2, "grunt", 3.0, 5.5)
	var far_ally = s2.spawn_monster_at("azure", 2, "grunt", 5.0, 5.5)
	ally.hp = 20.0
	far_ally.hp = 20.0
	s2._update_monster_abilities(0.1)
	_check(_approx(ally.hp, 35.0), "healer heals nearby ally +15 (hp=%.1f)" % ally.hp)
	_check(_approx(far_ally.hp, 20.0), "healer doesn't heal out of radius")
	_check(_approx(healer.heal_cooldown, 2.0), "healer cooldown 2s")
	s2._update_monster_abilities(1.0)
	_check(_approx(ally.hp, 35.0), "healer no heal during cooldown")
	s2._update_monster_abilities(1.0)
	_check(_approx(ally.hp, 40.0), "healer heals again after 2s, capped at max hp 40 (hp=%.1f)" % ally.hp)
	ally.hp = 35.0
	healer.heal_cooldown = 0.0
	s2._update_monster_abilities(0.1)
	_check(_approx(ally.hp, 40.0), "heal 35+15 capped at 40 (hp=%.1f)" % ally.hp)
	# 自爆兵
	var s3 := _new_sim(84)
	_build(s3, 0, "arrow", 5, 5)
	_build(s3, 0, "arrow", 9, 5)
	var near_t = _tower(s3, 0, 5, 5)
	var far_t = _tower(s3, 0, 9, 5)
	var bomber = s3.spawn_monster_at("azure", 0, "bomber", 5.0, 5.5)
	s3.drain_events()
	s3._apply_raw_damage(bomber, 999.0)
	var ev: Array = s3.drain_events()
	_check(not bomber.alive, "bomber dies")
	_check(_approx(near_t.hp, 120.0), "bomb damages tower within 1.5 (hp=%.1f)" % near_t.hp)
	_check(_approx(far_t.hp, 160.0), "bomb misses far tower")
	_check(_tower(s3, 0, 5, 5) == near_t, "tower survives 40 dmg")
	near_t.hp = 30.0
	var bomber2 = s3.spawn_monster_at("azure", 0, "bomber", 5.0, 5.5)
	s3._apply_raw_damage(bomber2, 999.0)
	ev = s3.drain_events()
	_check(_tower(s3, 0, 5, 5) == null, "bomb destroys damaged tower")
	_check(not s3.is_blocked(s3.state.lanes[0], 5, 5), "bomb frees cell")
	_check(_events_named(ev, "towerDestroyed").size() == 1, "bomb towerDestroyed event")
	_check(_events_named(ev, "kill").size() == 1, "bomb kill event")
	_check(s3.state.players[0].gold == 150 - 80 + 14 + 14, "bomber bounty 14 paid twice (gold=%d)" % s3.state.players[0].gold)
	# 分裂體（Lv1 基礎 2 隻；Lv3 3 隻；Lv5 2 步 + 2 跑）
	var s4 := _new_sim(85)
	var splitter = s4.spawn_monster_at("azure", 0, "splitter", 5.0, 5.5, {"level": 1, "star": 1})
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
		_check(_approx(kids[0].y, 5.5 - 0.11, 1e-6) and _approx(kids[1].y, 5.5 + 0.11, 1e-6), "children y offsets ±0.11")
		_check(int(kids[0].level) == 1 and int(kids[1].level) == 1 and int(kids[0].star) == 1 and int(kids[1].star) == 1, "children lv1 1★")
		_check(_approx(kids[0].max_hp, 40.0), "children base hp 40")
		_check(_approx(kids[0].bounty_scale, 0.0), "children no bounty")
		_check(kids[0].owner == splitter.owner and kids[0].lane == 0, "children inherit owner/lane")
	# Lv3 分裂 3 隻步兵
	var s4b := _new_sim(851)
	var split3 = s4b.spawn_monster_at("azure", 0, "splitter", 5.0, 5.5, {"level": 3, "star": 3})
	s4b.drain_events()
	s4b._apply_raw_damage(split3, 99999.0)
	var kids3: Array = []
	for m in s4b.state.monsters:
		if m.alive:
			kids3.append(m)
	_check(kids3.size() == 3, "lv3 splitter spawns 3 grunts (got %d)" % kids3.size())
	# Lv5 分裂 2 步兵 + 2 跑手
	var s4c := _new_sim(852)
	var split5 = s4c.spawn_monster_at("azure", 0, "splitter", 5.0, 5.5, {"level": 5, "star": 5})
	s4c.drain_events()
	s4c._apply_raw_damage(split5, 99999.0)
	var kids5: Array = []
	for m in s4c.state.monsters:
		if m.alive:
			kids5.append(m)
	_check(kids5.size() == 4, "lv5 splitter spawns 4 children (got %d)" % kids5.size())
	if kids5.size() == 4:
		_check(kids5[0].type == "grunt" and kids5[1].type == "grunt" and kids5[2].type == "runner" and kids5[3].type == "runner", "lv5 splitter 2 grunts + 2 runners")
	# 狂戰士
	var s5 := _new_sim(86)
	var berserker = s5.spawn_monster_at("azure", 0, "berserker", 2.5, 5.5)
	berserker.hp = 91.0
	s5._update_movement(GameData.FIXED_DT)
	_check(_approx(berserker.x, 2.5 + 1.1 / 30.0, 1e-5), "berserker normal speed above half (x=%.5f)" % berserker.x)
	berserker.x = 2.5
	berserker.y = 5.5
	berserker.hp = 90.0
	s5._update_movement(GameData.FIXED_DT)
	_check(_approx(berserker.x, 2.5 + 1.1 * 1.5 / 30.0, 1e-5), "berserker +50%% speed at half hp (x=%.5f)" % berserker.x)
	# 領主光環
	var s6 := _new_sim(87)
	var lord = s6.spawn_monster_at("azure", 0, "warlord", 3.0, 5.5)
	var buffed = s6.spawn_monster_at("azure", 0, "grunt", 4.0, 5.5)
	var far_g = s6.spawn_monster_at("azure", 0, "grunt", 6.5, 5.5)
	s6._update_movement(GameData.FIXED_DT)
	_check(_approx(buffed.x, 4.0 + 1.4 * 1.15 / 30.0, 1e-5), "warlord aura +15%% speed (x=%.5f)" % buffed.x)
	_check(_approx(lord.x, 3.0 + 0.9 / 30.0, 1e-5), "warlord doesn't buff itself (x=%.5f)" % lord.x)
	_check(_approx(far_g.x, 6.5 + 1.4 / 30.0, 1e-5), "no aura outside radius (x=%.5f)" % far_g.x)
	# 光環唔跨 lane
	var s6b := _new_sim(88)
	s6b.spawn_monster_at("azure", 0, "warlord", 3.0, 5.5)
	var other_lane = s6b.spawn_monster_at("azure", 1, "grunt", 3.0, 5.5)
	s6b._update_movement(GameData.FIXED_DT)
	_check(_approx(other_lane.x, 3.0 + 1.4 / 30.0, 1e-5), "aura doesn't cross lanes")
	# 木苔怪／不朽者：秒回血
	var s7 := _new_sim(89)
	var moss = s7.spawn_monster_at("azure", 0, "mossling", 2.0, 5.5)
	_check(_approx(moss.max_hp, 75.0) and _approx(moss.max_shield, 0.0), "mossling hp 75")
	moss.hp = 40.0
	s7._update_monster_abilities(1.0)
	_check(_approx(moss.hp, 43.0), "mossling regen 3/s (hp=%.1f)" % moss.hp)
	s7._update_monster_abilities(2.0)
	_check(_approx(moss.hp, 49.0), "mossling regen 6 over 2s (hp=%.1f)" % moss.hp)
	moss.hp = 74.0
	s7._update_monster_abilities(1.0)
	_check(_approx(moss.hp, 75.0), "mossling regen capped at max hp")
	var immortal = s7.spawn_monster_at("azure", 0, "immortal", 4.0, 5.5)
	_check(_approx(immortal.max_hp, 850.0), "immortal hp 850")
	immortal.hp = 100.0
	s7._update_monster_abilities(1.0)
	_check(_approx(immortal.hp, 125.0), "immortal regen 25/s (hp=%.1f)" % immortal.hp)
	# 暗影刺客：隱身 + 高速
	var s8 := _new_sim(90)
	var assassin = s8.spawn_monster_at("azure", 0, "assassin", 1.0, 5.5)
	s8._update_movement(GameData.FIXED_DT)
	_check(not assassin.revealed, "assassin turns invisible")
	_check(_approx(assassin.x, 1.0 + 3.0 / 30.0, 1e-5), "assassin speed 3.0 (x=%.5f)" % assassin.x)
	_check(GameData.is_flying("assassin") == false and _approx(assassin.max_hp, 260.0), "assassin ground hp 260")
	# 哨塔照到暗影刺客
	var s8b := _new_sim(91)
	_build(s8b, 0, "watcher", 5, 5)
	s8b.drain_events()
	var assassin2 = s8b.spawn_monster_at("azure", 0, "assassin", 6.0, 5.5)
	s8b._update_movement(GameData.FIXED_DT)
	_check(not assassin2.revealed, "assassin hidden after moving")
	s8b._reveal_targets()
	_check(assassin2.revealed, "watcher reveals assassin")
	# 泰坦：拆塔 40 傷、半徑 2.0
	var s9 := _new_sim(92)
	_build(s9, 0, "arrow", 5, 5)
	var arrow_t = _tower(s9, 0, 5, 5)
	var titan = s9.spawn_monster_at("azure", 0, "titan", 4.0, 5.5)
	s9.drain_events()
	s9.step()
	s9.drain_events()
	_check(_approx(arrow_t.hp, 120.0), "titan sieges tower for 40 (hp=%.1f)" % arrow_t.hp)
	_check(_approx(titan.x, 4.0), "titan stops to siege (x=%.4f)" % titan.x)
	_check(_approx(titan.attack_cooldown, 1.0), "titan attack cooldown 1.0")
	_check(titan.target_tower_id == arrow_t.id, "titan target tower")
	_check(_approx(titan.hp, 1400.0 - 4.0), "arrow 11-7=4 vs titan (hp=%.1f)" % titan.hp)
	_check(not GameData.is_flying("titan"), "titan is ground")
	# 火龍：飛行 + 免疫減速
	var s10 := _new_sim(93)
	_build(s10, 0, "frost", 5, 5)
	var dragon = s10.spawn_monster_at("azure", 0, "dragon", 8.0, 5.5)
	s10.drain_events()
	s10.step()
	s10.drain_events()
	_check(_approx(dragon.hp, 1099.0), "frost min damage 1 vs dragon armor 6 (hp=%.1f)" % dragon.hp)
	_check(dragon.slow_until == 0.0 and dragon.slow_pct == 0.0, "dragon unslowable")
	_check(_approx(dragon.y, 5.5, 1e-5), "dragon flies straight")
	_check(GameData.is_flying("dragon") and GameData.is_flying("gargoyle") and GameData.is_flying("bat"), "flying traits")
	_check(not GameData.is_flying("grunt") and not GameData.is_flying("titan"), "non-flying monsters")
	# 飛行：直線飛去出口，無視迷宮
	var s11 := _new_sim(94)
	var bat3 = s11.spawn_monster_at("azure", 0, "bat", 5.0, 8.5)
	s11.drain_events()
	_advance(s11, 1.0)
	var fly_len: float = sqrt(20.5 * 20.5 + 3.0 * 3.0)
	_check(_approx(bat3.x, 5.0 + 20.5 / fly_len * 1.8, 0.01), "flying bat diagonal x (got %.3f)" % bat3.x)
	_check(_approx(bat3.y, 8.5 - 3.0 / fly_len * 1.8, 0.01), "flying bat diagonal y (got %.3f)" % bat3.y)
	var s11b := _new_sim(95)
	_build(s11b, 0, "vault", 5, 5)
	_check(s11b.is_blocked(s11b.state.lanes[0], 5, 5) and s11b.path_length(0) == 27, "vault blocks cell for ground")
	var bat4 = s11b.spawn_monster_at("azure", 0, "bat", 5.0, 5.5)
	s11b.drain_events()
	_advance(s11b, 1.0)
	_check(_approx(bat4.x, 5.0 + 1.8, 0.01) and _approx(bat4.y, 5.5, 1e-5), "flying bat passes over blocked cell (x=%.3f)" % bat4.x)
	# 飛行漏怪照樣扣血傳送
	var s11c := _new_sim(96)
	var bat5 = s11c.spawn_monster_at("amber", 0, "bat", 25.4, 5.5)
	s11c.drain_events()
	var ev11: Array = _advance(s11c, 0.5)
	_check(_approx(s11c.state.players[0].hp, 99.0), "flying leak -1 hp (hp=%.1f)" % s11c.state.players[0].hp)
	_check(bat5.alive and bat5.lane == 1, "flying monster teleports after leak")
	_check(_events_named(ev11, "leak").size() == 1, "flying leak event")



# ---------------------------------------------------------------------------
func _test_leak_cycle() -> void:
	# 漏過嘅賽道可以重複：owner amber(3) 嘅怪喺 lane 2 漏完 → 0 → 1 → 2 → 0 ……
	# 主人條賽道依然要跳過（有其他非主人生還賽道時）。
	# players: 0 crimson, 1 azure, 2 verdant, 3 amber
	var s := _new_sim(300)
	var m = s.spawn_monster_at("amber", 2, "grunt", 25.0, 5.5)
	s.drain_events()
	var ev: Array = _advance(s, 0.4)
	var tps: Array = _events_named(ev, "teleport")
	_check(tps.size() == 1, "owner-lane skip teleport (got %d)" % tps.size())
	if tps.size() == 1:
		_check(int(tps[0].get("from_lane", -1)) == 2 and int(tps[0].get("to_lane", -1)) == 0, "leak skips owner lane 3 and wraps to lane 0")
	_check(m.alive and m.lane == 0, "monster alive on lane 0")
	_check(_approx(s.state.players[2].hp, 99.0), "first leak hit verdant")
	_check(_approx(s.state.players[3].hp, 100.0), "owner hp untouched")
	# lane 0 → 1 → 2（重複）→ 0（重複）
	var expect := [1, 2, 0, 1]
	for i in range(expect.size()):
		m.x = 25.0
		m.y = 5.5
		s.drain_events()
		ev = _advance(s, 0.4)
		tps = _events_named(ev, "teleport")
		var got: int = int(tps[0].get("to_lane", -1)) if tps.size() == 1 else -1
		_check(tps.size() == 1 and got == expect[i], "leak cycle step %d -> lane %d (got %d)" % [i, expect[i], got])
		_check(m.alive and m.lane == expect[i], "monster alive on lane %d" % expect[i])
		_check(_events_named(ev, "leakEnd").is_empty(), "no leakEnd while players alive (step %d)" % i)
		_check(_approx(s.state.players[3].hp, 100.0), "owner never damaged in cycle (step %d)" % i)
	_check(_approx(s.state.players[0].hp, 98.0), "crimson hit twice after full cycle")
	_check(_approx(s.state.players[1].hp, 99.0), "azure hit once after full cycle")
	_check(_approx(s.state.players[2].hp, 98.0), "verdant hit twice after full cycle")
	# 下一個係主人：owner azure(1) 嘅怪喺 lane 0 漏完 → skip lane 1 → 去 lane 2
	var s1 := _new_sim(305)
	var m1 = s1.spawn_monster_at("azure", 0, "grunt", 25.0, 5.5)
	s1.drain_events()
	_advance(s1, 0.4)
	_check(m1.alive and m1.lane == 2, "leak skips owner lane on the way (lane=%d)" % m1.lane)
	_check(_approx(s1.state.players[1].hp, 100.0), "azure owner untouched")
	# 二人局（0 crimson 主人 + 1 azure 生還）：漏到 azure lane 之後喺 azure lane 循環，唔返主人場
	var s2 := _new_sim(302)
	s2.state.players[2].alive = false
	s2.state.players[2].hp = 0.0
	s2.state.players[3].alive = false
	s2.state.players[3].hp = 0.0
	var m2 = s2.spawn_monster_at("crimson", 0, "grunt", 25.0, 5.5)
	s2.drain_events()
	ev = _advance(s2, 0.4)
	_check(m2.alive and m2.lane == 1, "two-player: leak goes to other alive lane 1")
	_check(_approx(s2.state.players[0].hp, 99.0), "two-player: owner hit on own lane")
	m2.x = 25.0
	m2.y = 5.5
	s2.drain_events()
	ev = _advance(s2, 0.4)
	tps = _events_named(ev, "teleport")
	_check(tps.size() == 1 and int(tps[0].get("to_lane", -1)) == 1, "two-player: leak loops on azure lane 1 (not owner)")
	_check(m2.alive and m2.lane == 1, "two-player: monster keeps cycling lane 1")
	_check(_approx(s2.state.players[1].hp, 99.0), "two-player: azure hit again")
	_check(_approx(s2.state.players[0].hp, 99.0), "two-player: owner not hit again")
	_check(_events_named(ev, "leakEnd").is_empty(), "two-player: monster never vanishes while azure lives")
	# 紅方出怪、對手得藍(1)同綠(2)（橙 3 已死）：紅怪 0→1→2→1→2…，永遠跳過紅 0
	var s2b := _new_sim(307)
	s2b.state.players[3].alive = false
	s2b.state.players[3].hp = 0.0
	var mr = s2b.spawn_monster_at("crimson", 0, "grunt", 25.0, 5.5)
	s2b.drain_events()
	s2b._leave_lane(mr)
	mr.lane = 1
	s2b._leave_lane(mr)
	mr.lane = 2
	s2b._leave_lane(mr)
	mr.lane = 1
	s2b._leave_lane(mr)
	var tps_r: Array = _events_named(s2b.drain_events(), "teleport")
	var seq_r: Array = []
	for tp in tps_r:
		seq_r.append([int(tp.get("from_lane", -1)), int(tp.get("to_lane", -1))])
	_check(seq_r == [[0, 1], [1, 2], [2, 1], [1, 2]], "red monster skips red: 0->1->2->1->2 (got %s)" % str(seq_r))
	_check(mr.alive and mr.lane == 2, "red monster alive on lane 2")
	var red_to_owner := false
	for st in seq_r:
		if int(st[1]) == 0:
			red_to_owner = true
	_check(not red_to_owner, "three-player: red monster never teleports back to red lane")
	# 藍方嘅怪：藍(1)→綠(2)→紅(0)→綠(2)→紅(0)…（跳過藍自己）
	var mb = s2b.spawn_monster_at("azure", 1, "grunt", 25.0, 5.5)
	s2b.drain_events()
	s2b._leave_lane(mb)
	mb.lane = 2
	s2b._leave_lane(mb)
	mb.lane = 0
	s2b._leave_lane(mb)
	var tps_b: Array = _events_named(s2b.drain_events(), "teleport")
	var seq_b: Array = []
	for tp in tps_b:
		seq_b.append([int(tp.get("from_lane", -1)), int(tp.get("to_lane", -1))])
	_check(seq_b == [[1, 2], [2, 0], [0, 2]], "blue monster skips blue: 1->2->0->2 (got %s)" % str(seq_b))
	var blue_to_owner := false
	for st in seq_b:
		if int(st[1]) == 1:
			blue_to_owner = true
	_check(not blue_to_owner, "three-player: blue monster never teleports back to blue lane")
	# 綠死亡後剩紅(0)+藍(1)：紅怪→藍並喺藍循環；藍怪→紅並喺紅循環（各自跳過主人）
	var s2c := _new_sim(308)
	s2c.state.players[2].alive = false
	s2c.state.players[2].hp = 0.0
	s2c.state.players[3].alive = false
	s2c.state.players[3].hp = 0.0
	# 場上兩隻怪：紅怪喺死咗嘅綠 lane 2，藍怪都喺綠 lane 2
	var mr2 = s2c.spawn_monster_at("crimson", 2, "grunt", 25.0, 5.5)
	var mb2 = s2c.spawn_monster_at("azure", 2, "grunt", 25.0, 5.5)
	s2c.drain_events()
	s2c._leave_lane(mr2)
	s2c._leave_lane(mb2)
	_check(mr2.alive and mr2.lane == 1, "green dead: red monster at green lane moves to blue lane")
	_check(mb2.alive and mb2.lane == 0, "green dead: blue monster at green lane moves to red lane")
	var ev2c: Array = s2c.drain_events()
	_check(_events_named(ev2c, "leakEnd").is_empty(), "green dead: both monsters survive")
	# 再漏：紅怪喺藍漏 → 藍循環；藍怪喺紅漏 → 紅循環
	s2c._leave_lane(mr2)
	s2c._leave_lane(mb2)
	var tps2c: Array = _events_named(s2c.drain_events(), "teleport")
	_check(tps2c.size() == 2 and int(tps2c[0].get("to_lane", -1)) == 1 and int(tps2c[1].get("to_lane", -1)) == 0, "green dead: red loops blue, blue loops red")
	_check(mr2.lane == 1 and mb2.lane == 0, "green dead: monsters stay on opponent lanes")
	# 紅怪喺紅 lane 0 漏 → 去藍 1（唔留喺主人場）；藍怪喺藍 lane 1 漏 → 去紅 0
	mr2.lane = 0
	mb2.lane = 1
	s2c._leave_lane(mr2)
	s2c._leave_lane(mb2)
	var tps2d: Array = _events_named(s2c.drain_events(), "teleport")
	_check(tps2d.size() == 2 and int(tps2d[0].get("to_lane", -1)) == 1 and int(tps2d[1].get("to_lane", -1)) == 0, "green dead: owner-lane leak crosses to opponent")
	# 只剩主人（crimson lane 0）生還：怪喺主人 lane 漏 → 主人 lane 循環；怪喺死 lane 漏 → 傳去主人 lane
	var s3 := _new_sim(303)
	s3.state.players[1].alive = false
	s3.state.players[1].hp = 0.0
	s3.state.players[2].alive = false
	s3.state.players[2].hp = 0.0
	s3.state.players[3].alive = false
	s3.state.players[3].hp = 0.0
	var m3 = s3.spawn_monster_at("crimson", 0, "grunt", 25.0, 5.5)
	s3.drain_events()
	s3._leave_lane(m3)
	ev = s3.drain_events()
	tps = _events_named(ev, "teleport")
	_check(tps.size() == 1 and int(tps[0].get("from_lane", -1)) == 0 and int(tps[0].get("to_lane", -1)) == 0, "owner-only: monster loops on owner lane 0")
	_check(m3.alive and m3.lane == 0 and _events_named(ev, "leakEnd").is_empty(), "owner-only: monster survives and keeps cycling")
	_check(_approx(s3.state.players[0].hp, 99.0), "owner-only: owner took leak damage")
	var m3b = s3.spawn_monster_at("crimson", 2, "grunt", 25.0, 5.5)
	s3.drain_events()
	s3._leave_lane(m3b)
	ev = s3.drain_events()
	tps = _events_named(ev, "teleport")
	_check(tps.size() == 1 and int(tps[0].get("from_lane", -1)) == 2 and int(tps[0].get("to_lane", -1)) == 0, "owner-only: dead-lane leak goes to owner lane 0")
	_check(m3b.alive and m3b.lane == 0, "owner-only: dead-lane monster alive on owner lane")
	# 主人已死、只剩 azure lane 1：怪喺 lane 1 漏 → lane 1 循環；怪喺死 lane 0 漏 → 去 lane 1
	var s4 := _new_sim(304)
	s4.state.players[0].alive = false
	s4.state.players[0].hp = 0.0
	s4.state.players[2].alive = false
	s4.state.players[2].hp = 0.0
	s4.state.players[3].alive = false
	s4.state.players[3].hp = 0.0
	var m4 = s4.spawn_monster_at("crimson", 1, "grunt", 25.0, 5.5)
	s4.drain_events()
	s4._leave_lane(m4)
	ev = s4.drain_events()
	tps = _events_named(ev, "teleport")
	_check(tps.size() == 1 and int(tps[0].get("to_lane", -1)) == 1 and m4.alive, "dead owner: monster loops on survivor lane 1")
	_check(_approx(s4.state.players[1].hp, 99.0), "dead owner: azure takes the leak")
	var m4b = s4.spawn_monster_at("crimson", 0, "grunt", 25.0, 5.5)
	s4.drain_events()
	s4._leave_lane(m4b)
	ev = s4.drain_events()
	tps = _events_named(ev, "teleport")
	_check(tps.size() == 1 and int(tps[0].get("from_lane", -1)) == 0 and int(tps[0].get("to_lane", -1)) == 1, "dead owner: dead-lane leak joins survivor lane 1")
	# 全部玩家都死晒 → 隻怪先會消失（leakEnd）
	var s5 := _new_sim(306)
	for p in s5.state.players:
		p.alive = false
		p.hp = 0.0
	var m5 = s5.spawn_monster_at("crimson", 0, "grunt", 25.0, 5.5)
	s5.drain_events()
	s5._leave_lane(m5)
	var ev5: Array = s5.drain_events()
	var ends: Array = _events_named(ev5, "leakEnd")
	_check(ends.size() == 1 and not m5.alive, "all players dead -> leakEnd and monster vanishes")


# ---------------------------------------------------------------------------
func _test_invisible_visibility() -> void:
	var s := _new_sim(310)
	var shade = s.spawn_monster_at("crimson", 0, "shade", 3.5, 5.5)
	_check(s.is_visible_to(shade, "crimson"), "owner sees own invisible monster")
	_check(not s.is_visible_to(shade, "azure"), "opponent without detection cannot see invisible")
	_check(not s.is_visible_to(shade, "amber"), "second opponent cannot see invisible")
	_check(not s.is_visible_to(shade, ""), "unknown viewer sees nothing invisible")
	var grunt = s.spawn_monster_at("crimson", 0, "grunt", 3.5, 5.5)
	_check(s.is_visible_to(grunt, "azure") and s.is_visible_to(grunt, ""), "normal monster visible to all")
	shade.marked_until = s.state.t + 5.0
	_check(s.is_visible_to(shade, "azure"), "marked invisible visible to all")
	shade.marked_until = 0.0
	shade.alive = false
	_check(not s.is_visible_to(shade, "crimson"), "dead monster not visible")
	# 對手自己嘅哨塔（lane 1）覆蓋到先見到
	var s2 := _new_sim(311)
	var sh2 = s2.spawn_monster_at("crimson", 1, "shade", 3.5, 5.4)
	_check(not s2.is_visible_to(sh2, "azure"), "azure without watcher cannot see")
	_build(s2, 1, "watcher", 3, 5)
	_check(_tower(s2, 1, 3, 5) != null, "azure watcher built")
	_check(s2.is_visible_to(sh2, "azure"), "viewer's own watcher detects invisible in range")
	_check(s2.is_visible_to(sh2, "crimson"), "owner still sees own shade")
	_check(not s2.is_visible_to(sh2, "amber"), "third party without detection cannot see")
	sh2.x = -1.0
	_check(not s2.is_visible_to(sh2, "azure"), "invisible outside watcher range not visible")
	# 哨塔喺第條 lane 唔幫手反隱
	var s3 := _new_sim(312)
	var sh3 = s3.spawn_monster_at("crimson", 0, "shade", 3.5, 5.4)
	_build(s3, 1, "watcher", 3, 5)
	_check(not s3.is_visible_to(sh3, "azure"), "watcher on other lane does not detect")
	# 敵方哨塔令 sim revealed=true 都唔等於第三方見到
	var s4 := _new_sim(313)
	var sh4 = s4.spawn_monster_at("crimson", 0, "shade", 3.5, 5.4)
	_build(s4, 0, "watcher", 3, 5)
	for _i in range(6):
		s4.step()
	s4.drain_events()
	_check(sh4.revealed, "crimson watcher sets revealed flag")
	_check(s4.is_visible_to(sh4, "crimson"), "crimson sees own shade")
	_check(not s4.is_visible_to(sh4, "amber"), "sim revealed flag does not grant third-party visibility")
	# 刺客 Lv3 detect_mult 0.5：哨塔射程 4 → 2
	var s5 := _new_sim(314)
	var a1 = s5.spawn_monster_at("crimson", 1, "assassin", 1.8, 5.4)
	_build(s5, 1, "watcher", 3, 5)
	_check(s5.is_visible_to(a1, "azure"), "lv1 assassin detected at dist ~1.7 within radius 4")
	var s6 := _new_sim(315)
	var a3 = s6.spawn_monster_at("crimson", 1, "assassin", 1.0, 5.4, {"level": 3})
	_build(s6, 1, "watcher", 3, 5)
	_check(not s6.is_visible_to(a3, "azure"), "lv3 assassin halves detection radius (2.0) so dist ~2.5 hidden")
	a3.x = 1.6
	_check(s6.is_visible_to(a3, "azure"), "lv3 assassin visible within halved radius (dist ~1.9)")


# ---------------------------------------------------------------------------
func _test_elimination() -> void:
	var s := _new_sim(100)
	var st = s.state
	var lane1_monster = s.spawn_monster_at("crimson", 1, "grunt", 3.0, 5.5)
	_build(s, 1, "arrow", 5, 5)
	_check(_tower(s, 1, 5, 5) != null, "azure tower built")
	st.players[1].hp = 0.0
	var events: Array = _step_once(s)
	_check(not st.players[1].alive, "hp 0 eliminates player")
	var el: Array = _events_named(events, "eliminated")
	_check(el.size() == 1 and el[0].get("player", "") == "azure", "eliminated event")
	_check(st.players[1].eliminated_at > 0.0, "eliminated_at recorded")
	var tc: Array = _events_named(events, "towersCleared")
	_check(tc.size() == 1 and tc[0].get("player", "") == "azure" and int(tc[0].get("count", 0)) == 1, "towersCleared event count 1")
	_check(st.towers.is_empty(), "elimination clears ALL towers on lane")
	_check(not s.is_blocked(st.lanes[1], 5, 5), "dead lane unblocked")
	_check(s.path_length(1) == 25, "dead lane path reset to 25")
	_check(lane1_monster.alive and lane1_monster.lane == 1, "eliminated lane monsters remain walking")
	_check(st.status == "running" and st.winner == null, "still running with 3 alive")
	# 死咗嘅 lane 冇塔打怪
	var hp_before: float = lane1_monster.hp
	events = _step_once(s)
	_check(_events_named(events, "shot").is_empty(), "dead lane no shots")
	_check(_approx(lane1_monster.hp, hp_before), "dead-lane monster not attacked (hp=%.1f)" % lane1_monster.hp)
	_check(lane1_monster.alive, "dead-lane monster keeps walking")
	# 死 lane 出口唔扣血，傳送去下一個生還者
	var s2 := _new_sim(101)
	s2.state.players[1].alive = false
	s2.state.players[1].hp = 0.0
	s2.state.players[1].eliminated_at = 0.0
	var dead_m = s2.spawn_monster_at("crimson", 1, "grunt", 25.0, 5.5)
	s2.drain_events()
	events = _advance(s2, 0.4)
	_check(_events_named(events, "leak").is_empty(), "dead lane exit emits no leak event")
	var tps: Array = _events_named(events, "teleport")
	_check(tps.size() == 1, "dead lane exit teleports (got %d)" % tps.size())
	if tps.size() == 1:
		_check(int(tps[0].get("from_lane", -1)) == 1 and int(tps[0].get("to_lane", -1)) == 2 and int(tps[0].get("damage", -1)) == 0 and tps[0].get("victim", "") == "azure", "dead lane teleport payload")
	_check(dead_m.alive and dead_m.lane == 2, "dead-lane monster lands lane 2")
	_check(_approx(s2.state.players[0].hp, 100.0) and _approx(s2.state.players[2].hp, 100.0) and _approx(s2.state.players[3].hp, 100.0), "dead lane exit damages nobody")
	# 被動淘汰：漏怪漏到 0
	var s5 := _new_sim(102)
	s5.state.players[1].hp = 1.0
	var leak_m = s5.spawn_monster_at("amber", 1, "grunt", 25.0, 5.5)
	s5.drain_events()
	events = _advance(s5, 0.6)
	_check(not s5.state.players[1].alive, "leak to 0 eliminates azure")
	_check(s5.state.players[1].eliminated_at > 0.0, "leak elimination time recorded")
	_check(s5.state.status == "running" and s5.state.winner == null, "game continues with 3")
	var leaks: Array = _events_named(events, "leak")
	_check(leaks.size() == 1 and leaks[0].get("victim", "") == "azure" and int(leaks[0].get("damage", 0)) == 1, "azure took 1 leak damage")
	_check(leak_m.alive and leak_m.lane == 2, "leaked monster teleported past dead azure to lane 2")
	_check(_approx(s5.state.players[1].hp, 0.0), "eliminated hp clamped 0")
	var azure_gold: int = s5.state.players[1].gold
	_advance(s5, 20.0)
	_check(s5.state.players[1].gold == azure_gold, "eliminated player gets no more income")
	# 最後一個生還者 → 即時結束 + 清怪
	var s7 := _new_sim(103)
	var stray = s7.spawn_monster_at("azure", 0, "grunt", 3.0, 5.5)
	s7.state.players[1].hp = 0.0
	s7.state.players[2].hp = 0.0
	s7.state.players[3].hp = 0.0
	var ev7: Array = _step_once(s7)
	_check(s7.state.status == "ended" and s7.state.winner == "crimson", "only surviving player wins (winner=%s)" % str(s7.state.winner))
	_check(s7.state.end_reason == "lastStanding", "end reason lastStanding")
	_check(s7.state.monsters.is_empty() and not stray.alive, "monsters cleared on lastStanding")
	var me7: Array = _events_named(ev7, "matchEnd")
	_check(me7.size() == 1 and me7[0].get("reason", "") == "lastStanding" and me7[0].get("winner", "") == "crimson", "matchEnd lastStanding payload")
	_check(s7.state.rank.size() == 4 and s7.state.rank[0].get("player", "") == "crimson" and s7.state.rank[0].get("alive", false), "rank recorded with survivor first")
	var t_after7: float = s7.state.t
	s7.step()
	_check(s7.state.t == t_after7, "step no-op after ended")
	# 全部淘汰
	var s8 := _new_sim(104)
	for i in range(4):
		s8.state.players[i].hp = 0.0
	var ev8: Array = _step_once(s8)
	_check(s8.state.status == "ended" and s8.state.end_reason == "allEliminated", "all hp 0 ends allEliminated")
	_check(s8.state.winner == "crimson", "all eliminated tie-break by index -> crimson (got %s)" % str(s8.state.winner))
	var me8: Array = _events_named(ev8, "matchEnd")
	_check(me8.size() == 1 and me8[0].get("reason", "") == "allEliminated", "matchEnd allEliminated payload")
	_check(s8.state.rank.size() == 4 and s8.state.rank[0].get("alive", true) == false, "all eliminated rank entries marked not alive")


# ---------------------------------------------------------------------------
func _test_base_wave() -> void:
	# 第一波 10 秒：每條活人賽道 10 隻 grunt 畀下一個順時針玩家
	var s := _new_sim(110)
	_advance(s, 9.5)
	_check(s.state.monsters.is_empty(), "no base wave before 10s")
	var events: Array = []
	while s.state.monsters.is_empty():
		events.append_array(_step_once(s))
	_check(s.state.monsters.size() == 40, "base wave at 10s: 10 grunts x 4 lanes (got %d)" % s.state.monsters.size())
	# 錯開出場：每條 lane 10 隻，按 grunt 視覺直徑錯開
	var base_stagger: float = GameData.monster_spawn_stagger("grunt", 1)
	var delays: Array = []
	for m in s.state.monsters:
		delays.append(m.spawn_delay)
	delays.sort()
	var stagger_ok := delays.size() == 40
	if stagger_ok:
		for k in range(40):
			var idx: int = k / 4
			var expected: float = 0.0 if idx == 0 else float(idx) * base_stagger - GameData.FIXED_DT
			if not _approx(float(delays[k]), expected, 1e-6):
				stagger_ok = false
	_check(stagger_ok, "base wave stagger %.3fs x 9 per lane, decremented same tick (got %s)" % [base_stagger, str(delays)])
	var per_lane := [0, 0, 0, 0]
	var owners := {}
	var types_ok := true
	var hp_ok := true
	var bounty_ok := true
	for m in s.state.monsters:
		per_lane[m.lane] += 1
		owners[m.lane] = m.owner
		if m.type != "grunt":
			types_ok = false
		if not _approx(m.max_hp, 16.0) or not _approx(m.hp, 16.0):
			hp_ok = false
		if not _approx(m.bounty_scale, 0.5):
			bounty_ok = false
		if m.armor_bonus != 0 or not _approx(m.speed_mult, 1.0) or m.leak_bonus != 0:
			hp_ok = false
	_check(types_ok, "base wave monsters are grunts")
	_check(hp_ok, "wave 1 base grunt hp 16, armor 0, speed x1.0, leak +0")
	_check(bounty_ok, "wave 1 base grunt bounty scale 0.5")
	_check(per_lane == [10, 10, 10, 10], "10 per lane (got %s)" % str(per_lane))
	_check(owners.get(0, "") == "amber" and owners.get(1, "") == "crimson" and owners.get(2, "") == "azure" and owners.get(3, "") == "verdant", "base wave owner is upstream player (got %s)" % str(owners))
	var bw: Array = _events_named(events, "baseWave")
	_check(bw.size() == 4, "4 baseWave events (got %d)" % bw.size())
	if bw.size() == 4:
		_check(bw[0].get("from", "") == "crimson" and int(bw[0].get("lane", -1)) == 1 and int(bw[0].get("count", 0)) == 10, "baseWave event from/lane/count")
		_check(int(bw[0].get("wave", 0)) == 1 and _approx(float(bw[0].get("hp_mult", 0.0)), 0.4) and int(bw[0].get("armor_bonus", -1)) == 0 and _approx(float(bw[0].get("speed_mult", 0.0)), 1.0) and int(bw[0].get("leak_bonus", -1)) == 0 and _approx(float(bw[0].get("bounty_scale", 0.0)), 0.5), "baseWave event wave 1 stats")
	_check(_approx(s.state.next_base_wave_at, 40.0), "next base wave at 40 (got %.1f)" % s.state.next_base_wave_at)
	# 基礎波賞金減半：3 × 0.5 = 1.5 → round 2
	var defender_before: int = s.state.players[1].gold
	var target_m = null
	for m in s.state.monsters:
		if m.lane == 1:
			target_m = m
			break
	s._apply_raw_damage(target_m, 999.0)
	_check(s.state.players[1].gold == defender_before + 2, "base wave kill bounty round(3*0.5)=2 (gold=%d)" % s.state.players[1].gold)
	_check(s.state.players[1].killed_bounty == 2, "base wave kill adds to killed_bounty")
	# 死咗嘅玩家冇基礎波
	var s2 := _new_sim(111)
	s2.state.players[3].alive = false
	_advance(s2, 10.5)
	_check(s2.state.monsters.size() == 30, "dead lane gets no base wave (got %d)" % s2.state.monsters.size())
	var dead_lane_count := 0
	for m in s2.state.monsters:
		if m.lane == 3:
			dead_lane_count += 1
	_check(dead_lane_count == 0, "no monster on dead lane")
	# 180 秒 = 第 6 波：HP 0.4×1.1^5、護甲 +1、移速 ×1.05
	var s3 := _new_sim(112)
	s3.state.t = 179.9
	s3.state.next_base_wave_at = 180.0
	s3.state.next_income_at = 9999.0
	var ev3: Array = _advance(s3, 0.2)
	_check(s3.state.monsters.size() == 40, "base wave at 180s spawns 40 (got %d)" % s3.state.monsters.size())
	var w6: Dictionary = GameData.base_wave_stats(6)
	var hp6: float = round(40.0 * float(w6["hp_mult"]))
	var w6_ok := true
	for m in s3.state.monsters:
		if not _approx(m.max_hp, hp6) or not _approx(m.hp, hp6):
			w6_ok = false
		if m.armor_bonus != 1 or not _approx(m.speed_mult, 1.05) or m.leak_bonus != 0:
			w6_ok = false
	_check(w6_ok, "wave 6 at 180s: hp %.0f, armor +1, speed x1.05" % hp6)
	var bw6: Array = _events_named(ev3, "baseWave")
	_check(bw6.size() == 4 and int(bw6[0].get("wave", 0)) == 6 and int(bw6[0].get("armor_bonus", 0)) == 1, "180s baseWave event is wave 6 with armor bonus")
	# 第二波喺 40 秒；第一波已漏怪傳送，仍然存在
	var s4 := _new_sim(113)
	_advance(s4, 40.5)
	_check(s4.state.monsters.size() == 80, "second base wave at 40s: 80 monsters alive (got %d)" % s4.state.monsters.size())
	for i in range(4):
		_check(_approx(s4.state.players[i].hp, 90.0), "first base wave leaked 10 grunts -> -10 hp player %d (hp=%.1f)" % [i, s4.state.players[i].hp])
	_check(_approx(s4.state.next_base_wave_at, 70.0), "next base wave at 70 (got %.1f)" % s4.state.next_base_wave_at)


# ---------------------------------------------------------------------------
func _test_base_wave_growth() -> void:
	# 波數對應時間：10s 第 1 波、每 30 秒一波
	_check(GameData.base_wave_number(0.0) == 0 and GameData.base_wave_number(9.999) == 0, "base wave number 0 before 10s")
	_check(GameData.base_wave_number(10.0) == 1 and GameData.base_wave_number(39.999) == 1, "wave 1 from 10s to <40s")
	_check(GameData.base_wave_number(40.0) == 2 and GameData.base_wave_number(70.0) == 3, "wave 2 at 40s, wave 3 at 70s")
	_check(GameData.base_wave_number(880.0) == 30 and GameData.base_wave_number(900.0) == 30, "wave 30 at 880s / 15min")
	# 頭三波：3 座基礎箭塔可清（數值）
	var w1: Dictionary = GameData.base_wave_stats(1)
	var w2: Dictionary = GameData.base_wave_stats(2)
	var w3: Dictionary = GameData.base_wave_stats(3)
	_check(_approx(float(w1["hp_mult"]), 0.4) and round(40.0 * float(w1["hp_mult"])) == 16.0, "wave 1 hp mult 0.4 -> grunt 16 hp")
	_check(_approx(float(w2["hp_mult"]), 0.44) and round(40.0 * float(w2["hp_mult"])) == 18.0, "wave 2 hp mult 0.44 -> grunt 18 hp")
	_check(_approx(float(w3["hp_mult"]), 0.484) and round(40.0 * float(w3["hp_mult"])) == 19.0, "wave 3 hp mult 0.484 -> grunt 19 hp")
	_check(_approx(float(w1["speed_mult"]), 1.0) and _approx(float(w2["speed_mult"]), 1.01) and _approx(float(w3["speed_mult"]), 1.02), "wave 1-3 speed x1.00/1.01/1.02")
	_check(int(w1["armor_bonus"]) == 0 and int(w2["armor_bonus"]) == 0 and int(w3["armor_bonus"]) == 0, "wave 1-3 no armor bonus")
	_check(int(w1["leak_bonus"]) == 0 and int(w2["leak_bonus"]) == 0 and int(w3["leak_bonus"]) == 0, "wave 1-3 no leak bonus")
	_check(_approx(float(w1["bounty_scale"]), 0.5) and _approx(float(w2["bounty_scale"]), 0.52) and _approx(float(w3["bounty_scale"]), 0.5408), "wave 1-3 bounty scale 0.5/0.52/0.5408")
	# 成長曲線：HP ×1.10／波
	_check(_approx(float(GameData.base_wave_stats(4)["hp_mult"]), 0.4 * pow(1.10, 3.0), 1e-9), "wave 4 hp mult continues x1.10/wave")
	_check(_approx(float(GameData.base_wave_stats(11)["hp_mult"]), 0.4 * pow(1.10, 10.0), 1e-9), "wave 11 hp mult x1.10^10")
	# 護甲每 4 波 +1（第 4 波開始）
	_check(int(GameData.base_wave_stats(3)["armor_bonus"]) == 0 and int(GameData.base_wave_stats(4)["armor_bonus"]) == 1, "armor +1 at wave 4")
	_check(int(GameData.base_wave_stats(8)["armor_bonus"]) == 2 and int(GameData.base_wave_stats(12)["armor_bonus"]) == 3, "armor +1 every 4 waves")
	_check(int(GameData.base_wave_stats(30)["armor_bonus"]) == 7, "wave 30 armor +7")
	# 移速每波 +1%，上限 ×1.4
	_check(_approx(float(GameData.base_wave_stats(30)["speed_mult"]), 1.29, 1e-9), "wave 30 speed x1.29")
	_check(_approx(float(GameData.base_wave_stats(41)["speed_mult"]), 1.4, 1e-9) and _approx(float(GameData.base_wave_stats(80)["speed_mult"]), 1.4, 1e-9), "speed capped x1.4 at wave 41+")
	# 漏怪傷害每 10 波 +1，上限 +2
	_check(int(GameData.base_wave_stats(10)["leak_bonus"]) == 0 and int(GameData.base_wave_stats(11)["leak_bonus"]) == 1, "leak +1 from wave 11")
	_check(int(GameData.base_wave_stats(20)["leak_bonus"]) == 1 and int(GameData.base_wave_stats(21)["leak_bonus"]) == 2, "leak +2 from wave 21")
	_check(int(GameData.base_wave_stats(31)["leak_bonus"]) == 2 and int(GameData.base_wave_stats(90)["leak_bonus"]) == 2, "leak bonus capped +2")
	# 賞金每波 +4%
	_check(_approx(float(GameData.base_wave_stats(30)["bounty_scale"]), 0.5 * pow(1.04, 29.0), 1e-9), "wave 30 bounty scale 0.5x1.04^29")
	_check(GameData.base_wave_stats(0)["wave"] == 1, "wave index clamps to >= 1")
	# 實際生成：第 2 波 40 秒 HP 18、移速 ×1.01；第 3 波 70 秒 HP 19
	var s := _new_sim(114)
	s.state.next_income_at = 9999.0
	_advance(s, 40.05)
	var hp16 := 0
	var hp18 := 0
	var w2_ok := true
	for m in s.state.monsters:
		if _approx(m.max_hp, 16.0):
			hp16 += 1
		elif _approx(m.max_hp, 18.0):
			hp18 += 1
			if not _approx(m.speed_mult, 1.01) or not _approx(m.bounty_scale, 0.52):
				w2_ok = false
	_check(hp16 == 40 and hp18 == 40, "at 40s: 40 wave1 (16 hp) + 40 wave2 (18 hp) (got %d/%d)" % [hp16, hp18])
	_check(w2_ok, "wave 2 spawned with speed x1.01 and bounty scale 0.52")
	_advance(s, 30.0)
	var hp19 := 0
	var w3_ok := true
	for m in s.state.monsters:
		if _approx(m.max_hp, 19.0):
			hp19 += 1
			if not _approx(m.speed_mult, 1.02) or not _approx(m.bounty_scale, 0.5408):
				w3_ok = false
	_check(hp19 == 40, "at 70s: 40 wave3 (19 hp) (got %d)" % hp19)
	_check(w3_ok, "wave 3 spawned with speed x1.02 and bounty scale 0.5408")
	# 漏怪傷害加成：第 11 波 grunt 漏 1 + 1 = 2
	var s2 := _new_sim(115)
	s2.state.next_income_at = 9999.0
	s2.state.next_base_wave_at = 9999.0
	var p0 = s2.state.players[0]
	p0.hp = 100.0
	var w11: Dictionary = GameData.base_wave_stats(11)
	var m11 = s2.spawn_monster_at("amber", 0, "grunt", 25.4, 5.5, {
		"bounty_scale": w11["bounty_scale"], "hp_mult": w11["hp_mult"], "armor_bonus": w11["armor_bonus"],
		"speed_mult": w11["speed_mult"], "leak_bonus": w11["leak_bonus"],
	})
	s2.drain_events()
	_advance(s2, 2.0)
	_check(_approx(p0.hp, 98.0), "wave 11 grunt leaks 1+1=2 damage (hp=%.1f)" % p0.hp)


# ---------------------------------------------------------------------------
func _test_base_wave_specials() -> void:
	# 全場 30 波；指定波先有特殊怪／BOSS
	_check(GameData.base_wave_total() == 30, "base wave total 30 in 15min match")
	for w in [0, 1, 4, 6, 9, 11, 31]:
		_check(GameData.base_wave_special(w).is_empty() and not GameData.base_wave_is_boss(w), "wave %d has no special/boss" % w)
	var sp5: Dictionary = GameData.base_wave_special(5)
	var sp10: Dictionary = GameData.base_wave_special(10)
	var sp15: Dictionary = GameData.base_wave_special(15)
	var sp20: Dictionary = GameData.base_wave_special(20)
	var sp25: Dictionary = GameData.base_wave_special(25)
	var sp30: Dictionary = GameData.base_wave_special(30)
	_check(str(sp5.get("label", "")) == "精英" and not bool(sp5.get("boss", true)) and sp5.get("units", []) == [{"type": "shield", "count": 2}], "wave 5 elite shield x2")
	_check(str(sp10.get("label", "")) == "BOSS" and bool(sp10.get("boss", false)) and sp10.get("units", []) == [{"type": "colossus", "count": 1}], "wave 10 boss colossus x1")
	_check(str(sp15.get("label", "")) == "精英" and not bool(sp15.get("boss", true)) and sp15.get("units", []) == [{"type": "gargoyle", "count": 2}], "wave 15 elite gargoyle x2")
	_check(str(sp20.get("label", "")) == "BOSS" and bool(sp20.get("boss", false)) and sp20.get("units", []) == [{"type": "titan", "count": 1}], "wave 20 boss titan x1")
	_check(str(sp25.get("label", "")) == "精英" and not bool(sp25.get("boss", true)) and sp25.get("units", []) == [{"type": "immortal", "count": 2}], "wave 25 elite immortal x2")
	_check(str(sp30.get("label", "")) == "BOSS" and bool(sp30.get("boss", false)) and sp30.get("units", []) == [{"type": "dragon", "count": 1}], "wave 30 boss dragon x1")
	for wk in GameData.BASE_WAVE_SPECIALS.keys():
		var sp: Dictionary = GameData.base_wave_special(int(wk))
		_check(int(wk) >= 1 and int(wk) <= GameData.base_wave_total(), "special wave %s within match" % str(wk))
		_check(str(sp.get("label", "")) != "" and not sp.get("units", []).is_empty(), "special wave %s has label and units" % str(wk))
		for u in sp.get("units", []):
			_check(GameData.MONSTERS.has(str(u.get("type", ""))) and int(u.get("count", 0)) > 0, "special wave %s unit valid (%s)" % [str(wk), str(u)])

	# 實際生成：第 5／10／15／20／25／30 波每條生還賽道加派特殊怪，跟同一波基礎波成長倍率
	var cases := [
		{"wave": 5, "time": 130.0, "seed": 120, "label": "精英", "boss": false, "type": "shield", "count": 2},
		{"wave": 10, "time": 280.0, "seed": 121, "label": "BOSS", "boss": true, "type": "colossus", "count": 1},
		{"wave": 15, "time": 430.0, "seed": 122, "label": "精英", "boss": false, "type": "gargoyle", "count": 2},
		{"wave": 20, "time": 580.0, "seed": 123, "label": "BOSS", "boss": true, "type": "titan", "count": 1},
		{"wave": 25, "time": 730.0, "seed": 124, "label": "精英", "boss": false, "type": "immortal", "count": 2},
		{"wave": 30, "time": 880.0, "seed": 125, "label": "BOSS", "boss": true, "type": "dragon", "count": 1},
	]
	for c in cases:
		var wave: int = int(c["wave"])
		var stype: String = str(c["type"])
		var per_lane_special: int = int(c["count"])
		var s := _new_sim(int(c["seed"]))
		s.state.t = float(c["time"]) - 0.1
		s.state.next_base_wave_at = float(c["time"])
		s.state.next_income_at = 9999.0
		var evs: Array = _advance(s, 0.2)
		var expected_total: int = 4 * (GameData.BASE_WAVE_COUNT + per_lane_special)
		_check(s.state.monsters.size() == expected_total, "wave %d spawns %d monsters (got %d)" % [wave, expected_total, s.state.monsters.size()])
		var stats: Dictionary = GameData.base_wave_stats(wave)
		var expect_hp: float = round(float(GameData.MONSTERS[stype]["hp"]) * float(stats["hp_mult"]))
		var grunts := 0
		var specials_found := 0
		var stats_ok := true
		var queue_grunt_max: float = -1.0
		var queue_special_min: float = 9999.0
		for m in s.state.monsters:
			if m.type == "grunt":
				grunts += 1
			elif m.type == stype:
				specials_found += 1
				if not _approx(m.max_hp, expect_hp) or int(m.armor_bonus) != int(stats["armor_bonus"]) or not _approx(m.speed_mult, float(stats["speed_mult"])) or int(m.leak_bonus) != int(stats["leak_bonus"]) or not _approx(m.bounty_scale, float(stats["bounty_scale"])):
					stats_ok = false
			if m.lane == 1 and m.owner == "crimson":
				if m.type == "grunt":
					queue_grunt_max = maxf(queue_grunt_max, float(m.spawn_delay))
				elif m.type == stype:
					queue_special_min = minf(queue_special_min, float(m.spawn_delay))
		_check(grunts == 40 and specials_found == 4 * per_lane_special, "wave %d: 40 grunts + %d x %s (got %d grunts / %d special)" % [wave, 4 * per_lane_special, stype, grunts, specials_found])
		_check(stats_ok, "wave %d %s uses base wave stats (hp %.0f, armor +%d, speed x%.2f, bounty %.3f)" % [wave, stype, expect_hp, int(stats["armor_bonus"]), float(stats["speed_mult"]), float(stats["bounty_scale"])])
		_check(queue_special_min > queue_grunt_max, "wave %d %s queued behind grunts (grunt max %.2f < special min %.2f)" % [wave, stype, queue_grunt_max, queue_special_min])
		var bw: Array = _events_named(evs, "baseWave")
		var ev_ok: bool = bw.size() == 4
		if ev_ok:
			var e0: Dictionary = bw[0]
			var sp_list: Array = e0.get("specials", [])
			ev_ok = int(e0.get("wave", 0)) == wave and int(e0.get("grunt_count", 0)) == GameData.BASE_WAVE_COUNT and int(e0.get("count", 0)) == GameData.BASE_WAVE_COUNT + per_lane_special and str(e0.get("special_label", "")) == str(c["label"]) and bool(e0.get("boss", false)) == bool(c["boss"]) and sp_list.size() == 1 and str(sp_list[0].get("type", "")) == stype and int(sp_list[0].get("count", 0)) == per_lane_special
		_check(ev_ok, "wave %d baseWave event carries special/boss fields" % wave)

	# 第 30 波古龍：出怪後 10 秒仍飛唔到出口（全速直飛約 25.9 秒，仲要排喺 10 隻小兵後面）
	var sg := _new_sim(128)
	sg.state.t = 879.8
	sg.state.next_base_wave_at = 880.0
	sg.state.next_income_at = 9999.0
	_advance(sg, 0.4)
	var dragon30 = null
	for m in sg.state.monsters:
		if m.type == "dragon" and m.lane == 1:
			dragon30 = m
			break
	var d_delay: float = dragon30.spawn_delay if dragon30 != null else -1.0
	var d_speed: float = dragon30.speed_mult if dragon30 != null else 0.0
	_check(dragon30 != null and d_delay > 3.0 and _approx(d_speed, 1.29), "wave 30 dragon queued behind grunts (delay %.2f, speed x%.2f)" % [d_delay, d_speed])
	_advance(sg, 9.5)
	var d_x: float = dragon30.x if dragon30 != null else -1.0
	var d_lane: int = dragon30.lane if dragon30 != null else -1
	_check(dragon30 != null and d_lane == 1 and d_x < 12.0, "wave 30 dragon cannot reach exit in 10s (x=%.2f)" % d_x)

	# 死咗嘅營地唔會有特殊怪
	var sd := _new_sim(126)
	sd.state.players[3].alive = false
	sd.state.t = 129.9
	sd.state.next_base_wave_at = 130.0
	sd.state.next_income_at = 9999.0
	_advance(sd, 0.2)
	var dead_lane_special := 0
	for m in sd.state.monsters:
		if m.lane == 3:
			dead_lane_special += 1
	_check(sd.state.monsters.size() == 36 and dead_lane_special == 0, "dead lane gets no wave-5 specials (3 lanes x12 = 36, got %d / lane3 %d)" % [sd.state.monsters.size(), dead_lane_special])

	# 天賦「潮湧」加 1 隻小兵，特殊怪照加喺後面
	var st := _new_sim(127, {"talents": _tal_route("monster", "tide", 0)})
	st.state.t = 129.9
	st.state.next_base_wave_at = 130.0
	st.state.next_income_at = 9999.0
	var ev_t: Array = _advance(st, 0.2)
	var crimson_ev: Dictionary = {}
	for e in _events_named(ev_t, "baseWave"):
		if str(e.get("from", "")) == "crimson":
			crimson_ev = e
			break
	_check(int(crimson_ev.get("grunt_count", 0)) == 11 and int(crimson_ev.get("count", 0)) == 13 and st.state.monsters.size() == 49, "tide wave 5: crimson 11 grunts + 2 shields, total 49 (got count %d / total %d)" % [int(crimson_ev.get("count", 0)), st.state.monsters.size()])


# ---------------------------------------------------------------------------
func _test_base_wave_calibration() -> void:
	# 頭三波基礎怪：3 座未升級基礎箭塔（每座 40 金）可以 0 漏怪清晒
	var s := _new_sim(123, {"randomize_human_deck": true})
	var p = s.state.players[0]
	p.tower_cards = ["arrow"]
	for cell in [[5, 4], [9, 4], [13, 4]]:
		p.gold = 1000
		var r: Dictionary = s.apply_action(p.id, {"kind": "build", "tower_type": "arrow", "col": cell[0], "row": cell[1]})
		_check(r.get("ok", false), "calibration build arrow at (%d,%d)" % [cell[0], cell[1]])
	s.drain_events()
	p.gold = 0
	s.state.next_base_wave_at = 9999.0
	s.state.next_income_at = 9999.0
	var leaks := 0
	for wave in [1, 2, 3]:
		var stats: Dictionary = GameData.base_wave_stats(wave)
		for i in range(10):
			s.spawn_monster("amber", 0, "grunt", {
				"bounty_scale": stats["bounty_scale"], "level": 1, "star": 1,
				"hp_mult": stats["hp_mult"], "armor_bonus": stats["armor_bonus"],
				"speed_mult": stats["speed_mult"], "leak_bonus": stats["leak_bonus"],
				"spawn_delay": float(i) * 0.08,
			})
		var t0: float = s.state.t
		var guard := 0
		var alive_on_lane := 10
		while s.state.t - t0 < 25.0 and alive_on_lane > 0:
			s.step()
			guard += 1
			for ev in s.drain_events():
				if str(ev.get("event", "")) == "leak" and str(ev.get("victim", "")) == "crimson":
					leaks += 1
			alive_on_lane = 0
			for m in s.state.monsters:
				if m.alive and m.lane == 0 and m.owner == "amber":
					alive_on_lane += 1
		_check(alive_on_lane == 0, "calibration wave %d cleared by 3 arrows within 25s (clear %.2fs)" % [wave, s.state.t - t0])
		_check(leaks == 0, "calibration wave %d has 0 leaks on 3 arrows (leaks=%d)" % [wave, leaks])
	_check(_approx(p.hp, 100.0), "calibration 3 arrows keep player at full hp (hp=%.1f)" % p.hp)


# ---------------------------------------------------------------------------
func _test_time_limit_ranking() -> void:
	# 排名：生還者 HP 高→低，平手比累積擊殺賞金；淘汰者排後面（越遲淘汰越前）
	var s := _new_sim(120)
	s.state.players[0].hp = 50.0
	s.state.players[0].killed_bounty = 10
	s.state.players[1].hp = 50.0
	s.state.players[1].killed_bounty = 20
	s.state.players[2].hp = 30.0
	s.state.players[2].killed_bounty = 99
	s.state.players[3].hp = 50.0
	s.state.players[3].killed_bounty = 20
	var rk: Array = s._compute_ranking()
	_check(rk.size() == 4, "ranking has 4 entries")
	_check(rk[0]["player"] == "azure" and rk[1]["player"] == "amber" and rk[2]["player"] == "crimson" and rk[3]["player"] == "verdant", "ranking hp desc, bounty tie-break, index tie-break")
	_check(rk[0]["rank"] == 1 and rk[1]["rank"] == 1 and rk[2]["rank"] == 3 and rk[3]["rank"] == 4, "competition ranks for ties (got %d/%d/%d/%d)" % [rk[0]["rank"], rk[1]["rank"], rk[2]["rank"], rk[3]["rank"]])
	_check(rk[0]["hp"] == 50 and rk[0]["alive"] == true and int(rk[0]["killed_bounty"]) == 20 and rk[0]["is_ai"] == true and rk[0]["difficulty"] == "normal", "rank entry fields")
	# 淘汰者按淘汰時間（越遲越前）
	var s2 := _new_sim(121)
	for i in range(4):
		s2.state.players[i].alive = false
		s2.state.players[i].hp = 0.0
	s2.state.players[0].eliminated_at = 300.0
	s2.state.players[1].eliminated_at = 100.0
	s2.state.players[2].eliminated_at = 200.0
	s2.state.players[3].eliminated_at = 150.0
	rk = s2._compute_ranking()
	_check(rk[0]["player"] == "crimson" and rk[1]["player"] == "verdant" and rk[2]["player"] == "amber" and rk[3]["player"] == "azure", "eliminated ordered by later elimination first")
	_check(rk[0]["alive"] == false and _approx(float(rk[0]["eliminated_at"]), 300.0) and rk[0]["rank"] == 1 and rk[3]["rank"] == 4, "eliminated entry fields")
	# 生還者永遠排喺淘汰者前面
	var s3 := _new_sim(122)
	s3.state.players[0].hp = 10.0
	s3.state.players[1].hp = 60.0
	s3.state.players[2].alive = false
	s3.state.players[2].hp = 0.0
	s3.state.players[2].eliminated_at = 500.0
	s3.state.players[3].alive = false
	s3.state.players[3].hp = 0.0
	s3.state.players[3].eliminated_at = 600.0
	rk = s3._compute_ranking()
	_check(rk[0]["player"] == "azure" and rk[1]["player"] == "crimson" and rk[2]["player"] == "amber" and rk[3]["player"] == "verdant", "survivors rank ahead of eliminated")
	# 15 分鐘時間到（overtime 0）
	var s5 := _new_sim(123, {"overtime": 0.0})
	s5.state.t = 899.99
	s5.state.next_income_at = 9999.0
	s5.state.next_base_wave_at = 9999.0
	s5.state.players[0].hp = 50.0
	s5.state.players[1].hp = 70.0
	s5.state.players[1].killed_bounty = 5
	s5.state.players[2].hp = 70.0
	s5.state.players[2].killed_bounty = 10
	s5.state.players[3].alive = false
	s5.state.players[3].hp = 0.0
	s5.state.players[3].eliminated_at = 100.0
	var events: Array = _advance(s5, 0.1)
	_check(s5.state.status == "ended" and s5.state.end_reason == "time", "time limit ends match")
	_check(_approx(s5.state.ended_at, 900.0, 0.05), "ended at ~900s (got %.3f)" % s5.state.ended_at)
	_check(s5.state.winner == "verdant", "time ranking winner verdant (got %s)" % str(s5.state.winner))
	rk = s5.state.rank
	_check(rk.size() == 4 and rk[0]["player"] == "verdant" and rk[1]["player"] == "azure" and rk[2]["player"] == "crimson" and rk[3]["player"] == "amber", "time ranking: hp desc / bounty / eliminated last")
	_check(rk[3]["alive"] == false and _approx(float(rk[3]["eliminated_at"]), 100.0), "eliminated entry preserved")
	var me: Array = _events_named(events, "matchEnd")
	_check(me.size() == 1 and me[0].get("reason", "") == "time" and me[0].get("winner", "") == "verdant" and me[0].get("rank", []).size() == 4, "matchEnd time payload")
	_check(_approx(float(me[0].get("time", 0.0)), s5.state.ended_at), "matchEnd time matches ended_at")
	# 已淘汰玩家唔會再收到收入；到達 900 秒就結束
	var s6 := _new_sim(124)
	s6.state.t = 599.99
	s6.state.next_income_at = 600.0
	s6.state.next_base_wave_at = 9999.0
	_advance(s6, 0.1)
	_check(s6.state.fast_income and _approx(s6.state.next_income_at, 610.0), "fast income from 600s")
	_check(GameData.INCOME_TICK == 20.0 and GameData.INCOME_TICK_FAST == 10.0, "income tick constants 20/10")


# ---------------------------------------------------------------------------
func _test_overtime() -> void:
	# 正規 15:00 後加時 1 分鐘：唔可以派怪、唔再出基礎波，現有怪繼續行，16:00 先完場。
	var s := _new_sim(320)
	_check(_approx(s.state.overtime, 60.0), "default overtime 60s")
	_check(_approx(s.match_end_time(), 960.0), "match_end_time = 900 + 60")
	_check(not s.is_overtime(), "not overtime at start")
	_check(_approx(s.overtime_remaining(), 960.0), "overtime_remaining at start")

	var s_custom := _new_sim(321, {"overtime": 15.0})
	_check(_approx(s_custom.state.overtime, 15.0) and _approx(s_custom.match_end_time(), 915.0), "custom overtime option")
	var s_bad := _new_sim(322, {"overtime": -5.0})
	_check(_approx(s_bad.state.overtime, 60.0), "negative overtime falls back to default")

	# 加時前先起一座塔，用嚟測試加時期間升級／拆除都會被拒
	s.state.players[0].gold = 100000
	var pre_build: Dictionary = _build(s, 0, "arrow", 3, 5)
	_check(bool(pre_build.get("ok", false)), "can build before overtime")

	# 由 899.9 過橋去 900.1：狀態仍然 running，進入加時
	s.state.t = 899.9
	s.state.next_income_at = 9999.0
	# 下一個基礎波喺 900.05（已過正規時間）→ 必須被抑制
	s.state.next_base_wave_at = 900.05
	s.state.players[0].gold = 100000
	s.state.players[1].gold = 100000
	s.state.players[0].hp = 55.0
	s.state.players[1].hp = 75.0
	s.state.players[2].hp = 40.0
	_advance(s, 0.2)
	_check(s.state.status == "running", "still running at 900.1 (status=%s)" % s.state.status)
	_check(s.is_overtime(), "is_overtime at 900.1")
	_check(_approx(s.overtime_remaining(), 59.9, 0.05), "overtime_remaining ~59.9 (got %.3f)" % s.overtime_remaining())
	_check(s.state.monsters.is_empty(), "no base wave spawned after regulation (n=%d)" % s.state.monsters.size())
	_check(s.state.next_base_wave_at > 1.0e20, "base wave schedule stopped in overtime")

	# 加時派怪被拒：overtime，唔會扣錢／加怪
	var mtype: String = str(s.state.players[0].monster_cards[0])
	var before_gold: int = int(s.state.players[0].gold)
	var res: Dictionary = s.apply_action(s.state.players[0].id, {"kind": "summon", "monster_type": mtype})
	s.drain_events()
	_check(not bool(res.get("ok", false)) and str(res.get("reason", "")) == "overtime", "summon rejected in overtime (got %s)" % str(res))
	_check(s.state.monsters.is_empty() and int(s.state.players[0].gold) == before_gold, "rejected summon spawns nothing / costs nothing")

	# 加時：起塔、升級、拆除、升怪全部被拒（overtime），唔會改動資金／塔／等級
	var p0 = s.state.players[0]
	var tower = _tower(s, 0, 3, 5)
	_check(tower != null, "pre-built tower exists in overtime")
	var gold0: int = int(p0.gold)
	var towers0: int = s.state.towers.size()
	var level0: int = int(tower.level) if tower != null else 0
	var tid: int = int(tower.id) if tower != null else -1
	var mm: String = str(p0.monster_cards[0])
	var mlv0: int = int(p0.monster_levels.get(mm, 1))
	var r_build: Dictionary = s.apply_action(p0.id, {"kind": "build", "tower_type": "arrow", "col": 4, "row": 5})
	var r_up: Dictionary = s.apply_action(p0.id, {"kind": "upgrade", "tower_id": tid})
	var r_sell: Dictionary = s.apply_action(p0.id, {"kind": "sell", "tower_id": tid})
	var r_um: Dictionary = s.apply_action(p0.id, {"kind": "upgradeMonster", "monster_type": mm})
	s.drain_events()
	for pair in [["build", r_build], ["upgrade", r_up], ["sell", r_sell], ["upgradeMonster", r_um]]:
		_check(not bool(pair[1].get("ok", false)) and str(pair[1].get("reason", "")) == "overtime", "%s rejected in overtime (got %s)" % [pair[0], str(pair[1])])
	_check(s.state.towers.size() == towers0 and int(p0.gold) == gold0, "rejected actions leave towers/gold unchanged")
	_check(tower != null and int(tower.level) == level0 and int(p0.monster_levels.get(mm, 1)) == mlv0, "rejected upgrade/sell/upgradeMonster leave levels unchanged")

	# 加時期間場上怪獸繼續行
	var spawned = s.spawn_monster("crimson", 1, "grunt", {"queue_at_entry": false})
	var mx0: float = float(spawned.x)
	_advance(s, 1.0)
	_check(spawned.alive and float(spawned.x) > mx0, "existing monster keeps moving in overtime (%.3f -> %.3f)" % [mx0, float(spawned.x)])
	_check(s.state.status == "running" and s.state.monsters.size() >= 1, "monster alive and match running at 901.1")

	# 去到 960 先完場，按生命排名
	var s2 := _new_sim(323)
	s2.state.t = 959.9
	s2.state.next_income_at = 9999.0
	s2.state.next_base_wave_at = 9999.0
	s2.state.players[0].hp = 55.0
	s2.state.players[1].hp = 75.0
	s2.state.players[2].hp = 40.0
	s2.state.players[3].hp = 60.0
	var events: Array = _advance(s2, 0.2)
	_check(s2.state.status == "ended" and s2.state.end_reason == "time", "overtime ends match at 960")
	_check(_approx(s2.state.ended_at, 960.0, 0.05), "ended at ~960s (got %.3f)" % s2.state.ended_at)
	_check(s2.state.winner == "azure", "overtime time ranking winner azure (got %s)" % str(s2.state.winner))
	var me: Array = _events_named(events, "matchEnd")
	_check(me.size() == 1 and me[0].get("reason", "") == "time", "matchEnd time event after overtime")

	# overtime 0 = 舊行為：正規時間到即完場
	var s3 := _new_sim(324, {"overtime": 0.0})
	s3.state.t = 899.9
	s3.state.next_income_at = 9999.0
	s3.state.next_base_wave_at = 9999.0
	_advance(s3, 0.2)
	_check(s3.state.status == "ended" and s3.state.end_reason == "time", "overtime 0 ends at regulation time")
	_check(_approx(s3.state.ended_at, 900.0, 0.05), "overtime 0 ended at ~900s (got %.3f)" % s3.state.ended_at)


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
	var a: Array = _run_scripted(555, 180.0)
	var b: Array = _run_scripted(555, 180.0)
	_check(a.size() == b.size() and a.size() > 2, "snapshot count (%d)" % a.size())
	_check(a == b, "same seed + same actions -> identical snapshots")
	var c: Array = _run_scripted(556, 180.0)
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
	var ticks: int = 0
	var max_ticks: int = int((GameData.MATCH_TIME_LIMIT + GameData.OVERTIME_DURATION) * GameData.TICK_RATE) + 60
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
						# 修好 upgradeMonster budget guard 之後，所有 AI action 都應該成功
						action_failures += 1
						if action_failures <= 10:
							print("    AI action failed: %s %s -> %s" % [p.id, str(action), str(r)])
			for e in s.drain_events():
				var name2: String = str(e.get("event", ""))
				event_counts[name2] = int(event_counts.get(name2, 0)) + 1
	var elapsed_ms: int = Time.get_ticks_msec() - started_ms
	_check(action_failures == 0, "all AI actions succeed (%d failures)" % action_failures)
	_check(s.state.status == "ended", "full AI match ends within regulation + overtime (t=%.1f, status=%s)" % [s.state.t, s.state.status])
	_check(s.state.t <= GameData.MATCH_TIME_LIMIT + GameData.OVERTIME_DURATION + 0.1, "match never exceeds regulation + overtime (t=%.2f)" % s.state.t)
	_check(s.state.rank.size() == 4, "final ranking has 4 entries")
	var winner = s.state.winner
	_check(winner == null or str(winner) in ["crimson", "azure", "verdant", "amber"], "winner valid: %s" % str(winner))
	if winner != null:
		var wp = s.find_player(str(winner))
		_check(wp != null, "winner is a real player")
		_check(s.state.rank.size() > 0 and str(s.state.rank[0]["player"]) == str(winner), "winner is rank 1")
	for required in ["income", "towerBuilt", "summoned", "kill", "leak", "baseWave", "teleport", "towersCleared", "eliminated", "matchEnd"]:
		_check(int(event_counts.get(required, 0)) > 0, "event %s occurred (%d)" % [required, int(event_counts.get(required, 0))])
	print("    full AI match: t=%.1fs winner=%s reason=%s ticks=%d wall=%dms action_failures=%d events=%s" % [s.state.t, str(s.state.winner), s.state.end_reason, ticks, elapsed_ms, action_failures, str(event_counts)])


# ---------------------------------------------------------------------------
# 局外天賦（test_sim）
# ---------------------------------------------------------------------------
func _tal_empty_tree() -> Dictionary:
	return {"small": [0, 0], "strong": [0, 0], "core": "", "mastery": 0}


func _tal_spent(tree: String, small: Array, strong: Array, core: String = "", mastery: int = 0) -> Dictionary:
	var out := {"tower": _tal_empty_tree(), "monster": _tal_empty_tree(), "gold": _tal_empty_tree()}
	out[tree] = {
		"small": [int(small[0]), int(small[1])],
		"strong": [int(strong[0]), int(strong[1])],
		"core": core, "mastery": mastery,
	}
	return out


func _tal_route(tree: String, core: String = "", mastery: int = 0) -> Dictionary:
	if tree == "gold":
		return _tal_spent(tree, [4, 1], [3, 2], core, mastery)
	return _tal_spent(tree, [3, 2], [2, 3], core, mastery)


## 起塔並設定金幣（唔自動補錢），回傳 apply_action 結果。
func _tal_build(s: Simulation, player_index: int, tower_type: String, col: int, row: int, gold: int = 100000) -> Dictionary:
	var p = s.state.players[player_index]
	if not p.tower_cards.has(tower_type):
		p.tower_cards.append(tower_type)
	p.gold = gold
	var r: Dictionary = s.apply_action(p.id, {"kind": "build", "tower_type": tower_type, "col": col, "row": row})
	s.drain_events()
	return r


func _run_base_wave(s: Simulation) -> Array:
	var events: Array = []
	var guard: int = 0
	while s.state.monsters.is_empty() and guard < 600:
		events.append_array(_step_once(s))
		guard += 1
	return events


func _test_talent_mods_formulas() -> void:
	var ident: Dictionary = GameData.talent_mods({})
	_check(ident.size() == 18, "talent_mods identity has 18 keys (got %d)" % ident.size())
	_check(ident == GameData.identity_talent_mods(), "identity_talent_mods == talent_mods({})")
	_check(_approx(float(ident["tower_hp_mult"]), 1.0) and _approx(float(ident["tower_damage_mult"]), 1.0), "identity tower hp/dmg 1.0")
	_check(_approx(float(ident["tower_interval_mult"]), 1.0) and _approx(float(ident["tower_build_mult"]), 1.0) and _approx(float(ident["tower_upgrade_mult"]), 1.0), "identity tower interval/build/upgrade 1.0")
	_check(_approx(float(ident["monster_hp_mult"]), 1.0) and _approx(float(ident["monster_speed_mult"]), 1.0) and _approx(float(ident["monster_armor_bonus"]), 0.0) and _approx(float(ident["monster_upgrade_mult"]), 1.0), "identity monster mods")
	_check(int(ident["base_wave_count"]) == 10 and _approx(float(ident["base_wave_hp_mult"]), 1.0) and int(ident["base_wave_leak_bonus"]) == 0, "identity base wave")
	_check(int(ident["start_gold_bonus"]) == 0 and int(ident["income_bonus"]) == 0 and _approx(float(ident["bounty_mult"]), 1.0) and int(ident["vault_bonus"]) == 0 and _approx(float(ident["vault_cost_mult"]), 1.0), "identity gold mods")
	_check(ident["core"] == {"tower": "", "monster": "", "gold": ""}, "identity cores empty")

	# --- 塔類：小強滿（無核心）---
	var t_base: Dictionary = GameData.talent_mods(_tal_route("tower"))
	_check(_approx(float(t_base["tower_hp_mult"]), 1.21, 1e-9), "tower small+strong hp 1.21 (got %.4f)" % float(t_base["tower_hp_mult"]))
	_check(_approx(float(t_base["tower_damage_mult"]), 1.16, 1e-9), "tower small+strong dmg 1.16 (got %.4f)" % float(t_base["tower_damage_mult"]))
	_check(str(t_base["core"]["tower"]) == "" and _approx(float(t_base["tower_interval_mult"]), 1.0) and _approx(float(t_base["tower_build_mult"]), 1.0) and _approx(float(t_base["tower_upgrade_mult"]), 1.0), "tower no core -> interval/build/upgrade 1.0")

	# 破陣 m0/5/10
	var br0: Dictionary = GameData.talent_mods(_tal_route("tower", "break", 0))
	var br5: Dictionary = GameData.talent_mods(_tal_route("tower", "break", 5))
	var br10: Dictionary = GameData.talent_mods(_tal_route("tower", "break", 10))
	_check(str(br0["core"]["tower"]) == "break" and _approx(float(br0["tower_damage_mult"]), 1.16 * 1.15, 1e-9), "break m0 dmg 1.16x1.15 (got %.4f)" % float(br0["tower_damage_mult"]))
	_check(_approx(float(br5["tower_damage_mult"]), 1.16 * 1.225, 1e-9), "break m5 dmg 1.16x1.225 (got %.4f)" % float(br5["tower_damage_mult"]))
	_check(_approx(float(br10["tower_damage_mult"]), 1.16 * 1.30, 1e-9), "break m10 dmg 1.16x1.30 (got %.4f)" % float(br10["tower_damage_mult"]))
	_check(_approx(float(br10["tower_hp_mult"]), 1.21, 1e-9), "break leaves tower hp 1.21")

	# 疾風 m0/5/10
	var sw0: Dictionary = GameData.talent_mods(_tal_route("tower", "swift", 0))
	var sw5: Dictionary = GameData.talent_mods(_tal_route("tower", "swift", 5))
	var sw10: Dictionary = GameData.talent_mods(_tal_route("tower", "swift", 10))
	_check(str(sw0["core"]["tower"]) == "swift" and _approx(float(sw0["tower_interval_mult"]), 0.85, 1e-9), "swift m0 interval 0.85 (got %.4f)" % float(sw0["tower_interval_mult"]))
	_check(_approx(float(sw5["tower_interval_mult"]), 0.82, 1e-9), "swift m5 interval 0.82 (got %.4f)" % float(sw5["tower_interval_mult"]))
	_check(_approx(float(sw10["tower_interval_mult"]), 0.79, 1e-9), "swift m10 interval 0.79 (got %.4f)" % float(sw10["tower_interval_mult"]))
	_check(_approx(float(sw10["tower_damage_mult"]), 1.16, 1e-9), "swift leaves tower dmg 1.16")

	# 巧築 m0/5/10
	var ar0: Dictionary = GameData.talent_mods(_tal_route("tower", "artisan", 0))
	var ar5: Dictionary = GameData.talent_mods(_tal_route("tower", "artisan", 5))
	var ar10: Dictionary = GameData.talent_mods(_tal_route("tower", "artisan", 10))
	_check(str(ar0["core"]["tower"]) == "artisan" and _approx(float(ar0["tower_build_mult"]), 0.85, 1e-9) and _approx(float(ar0["tower_upgrade_mult"]), 0.80, 1e-9), "artisan m0 build 0.85 / upgrade 0.80 (got %.3f/%.3f)" % [float(ar0["tower_build_mult"]), float(ar0["tower_upgrade_mult"])])
	_check(_approx(float(ar5["tower_build_mult"]), 0.825, 1e-9) and _approx(float(ar5["tower_upgrade_mult"]), 0.725, 1e-9), "artisan m5 build 0.825 / upgrade 0.725")
	_check(_approx(float(ar10["tower_build_mult"]), 0.80, 1e-9) and _approx(float(ar10["tower_upgrade_mult"]), 0.65, 1e-9), "artisan m10 build 0.80 / upgrade 0.65 (got %.3f/%.3f)" % [float(ar10["tower_build_mult"]), float(ar10["tower_upgrade_mult"])])

	# --- 怪類 ---
	var m_base: Dictionary = GameData.talent_mods(_tal_route("monster"))
	_check(_approx(float(m_base["monster_hp_mult"]), 1.21, 1e-9) and _approx(float(m_base["monster_speed_mult"]), 1.16, 1e-9), "monster small+strong hp 1.21 / speed 1.16 (got %.3f/%.3f)" % [float(m_base["monster_hp_mult"]), float(m_base["monster_speed_mult"])])
	_check(_approx(float(m_base["monster_armor_bonus"]), 0.0) and _approx(float(m_base["monster_upgrade_mult"]), 1.0) and int(m_base["base_wave_count"]) == 10 and _approx(float(m_base["base_wave_hp_mult"]), 1.0) and int(m_base["base_wave_leak_bonus"]) == 0, "monster no core -> identity extras")
	# 獸王 m0/5/10
	var be0: Dictionary = GameData.talent_mods(_tal_route("monster", "beast", 0))
	var be5: Dictionary = GameData.talent_mods(_tal_route("monster", "beast", 5))
	var be10: Dictionary = GameData.talent_mods(_tal_route("monster", "beast", 10))
	_check(str(be0["core"]["monster"]) == "beast" and _approx(float(be0["monster_hp_mult"]), 1.41, 1e-9) and _approx(float(be0["monster_armor_bonus"]), 1.0), "beast m0 hp 1.41 armor 1 (got %.3f)" % float(be0["monster_hp_mult"]))
	_check(_approx(float(be5["monster_hp_mult"]), 1.51, 1e-9), "beast m5 hp 1.51 (got %.3f)" % float(be5["monster_hp_mult"]))
	_check(_approx(float(be10["monster_hp_mult"]), 1.61, 1e-9) and _approx(float(be10["monster_armor_bonus"]), 1.0), "beast m10 hp 1.61 armor 1 (got %.3f)" % float(be10["monster_hp_mult"]))
	# 督軍 m0/5/10
	var wl0: Dictionary = GameData.talent_mods(_tal_route("monster", "warlord", 0))
	var wl5: Dictionary = GameData.talent_mods(_tal_route("monster", "warlord", 5))
	var wl10: Dictionary = GameData.talent_mods(_tal_route("monster", "warlord", 10))
	_check(str(wl0["core"]["monster"]) == "warlord" and _approx(float(wl0["monster_speed_mult"]), 1.28, 1e-9) and _approx(float(wl0["monster_upgrade_mult"]), 0.75, 1e-9), "warlord m0 speed 1.28 upgrade 0.75 (got %.3f)" % float(wl0["monster_speed_mult"]))
	_check(_approx(float(wl5["monster_speed_mult"]), 1.33, 1e-9), "warlord m5 speed 1.33 (got %.3f)" % float(wl5["monster_speed_mult"]))
	_check(_approx(float(wl10["monster_speed_mult"]), 1.38, 1e-9) and _approx(float(wl10["monster_hp_mult"]), 1.21, 1e-9), "warlord m10 speed 1.38 hp 1.21 (got %.3f)" % float(wl10["monster_speed_mult"]))
	# 潮湧 m0/5/10
	var ti0: Dictionary = GameData.talent_mods(_tal_route("monster", "tide", 0))
	var ti5: Dictionary = GameData.talent_mods(_tal_route("monster", "tide", 5))
	var ti10: Dictionary = GameData.talent_mods(_tal_route("monster", "tide", 10))
	_check(str(ti0["core"]["monster"]) == "tide" and int(ti0["base_wave_count"]) == 11 and _approx(float(ti0["base_wave_hp_mult"]), 1.10, 1e-9) and int(ti0["base_wave_leak_bonus"]) == 1, "tide m0 count 11 hp 1.10 leak 1")
	_check(int(ti5["base_wave_count"]) == 11 and _approx(float(ti5["base_wave_hp_mult"]), 1.15, 1e-9) and int(ti5["base_wave_leak_bonus"]) == 1, "tide m5 count 11 hp 1.15 leak 1")
	_check(int(ti10["base_wave_count"]) == 11 and _approx(float(ti10["base_wave_hp_mult"]), 1.20, 1e-9) and int(ti10["base_wave_leak_bonus"]) == 1, "tide m10 count 11 hp 1.20 leak 1 (got %.3f)" % float(ti10["base_wave_hp_mult"]))

	# --- 金幣 ---
	var g_base: Dictionary = GameData.talent_mods(_tal_route("gold"))
	_check(int(g_base["start_gold_bonus"]) == 30 and int(g_base["income_bonus"]) == 5, "gold small+strong start +30 income +5 (got %d/%d)" % [int(g_base["start_gold_bonus"]), int(g_base["income_bonus"])])
	_check(_approx(float(g_base["bounty_mult"]), 1.0) and int(g_base["vault_bonus"]) == 0 and _approx(float(g_base["vault_cost_mult"]), 1.0), "gold no core -> bounty/vault identity")
	# 稅收 m0/4/5/10
	var tx0: Dictionary = GameData.talent_mods(_tal_route("gold", "tax", 0))
	var tx4: Dictionary = GameData.talent_mods(_tal_route("gold", "tax", 4))
	var tx5: Dictionary = GameData.talent_mods(_tal_route("gold", "tax", 5))
	var tx10: Dictionary = GameData.talent_mods(_tal_route("gold", "tax", 10))
	_check(str(tx0["core"]["gold"]) == "tax" and int(tx0["income_bonus"]) == 7 and int(tx0["vault_bonus"]) == 0, "tax m0 income 5+2=7 vault_bonus 0 (got %d/%d)" % [int(tx0["income_bonus"]), int(tx0["vault_bonus"])])
	_check(int(tx4["vault_bonus"]) == 0 and int(tx4["income_bonus"]) == 7, "tax m4 vault_bonus 0")
	_check(int(tx5["vault_bonus"]) == 1 and int(tx5["income_bonus"]) == 7, "tax m5 vault_bonus 1 (got %d)" % int(tx5["vault_bonus"]))
	_check(int(tx10["vault_bonus"]) == 2 and int(tx10["income_bonus"]) == 7, "tax m10 vault_bonus 2 income 7 (got %d/%d)" % [int(tx10["vault_bonus"]), int(tx10["income_bonus"])])
	_check(int(tx10["start_gold_bonus"]) == 30 and _approx(float(tx10["vault_cost_mult"]), 1.0), "tax keeps start 30 vault cost 1.0")
	# 賞金 m0/5/10
	var bn0: Dictionary = GameData.talent_mods(_tal_route("gold", "bounty", 0))
	var bn5: Dictionary = GameData.talent_mods(_tal_route("gold", "bounty", 5))
	var bn10: Dictionary = GameData.talent_mods(_tal_route("gold", "bounty", 10))
	_check(str(bn0["core"]["gold"]) == "bounty" and _approx(float(bn0["bounty_mult"]), 1.30, 1e-9), "bounty m0 1.30 (got %.3f)" % float(bn0["bounty_mult"]))
	_check(_approx(float(bn5["bounty_mult"]), 1.40, 1e-9), "bounty m5 1.40 (got %.3f)" % float(bn5["bounty_mult"]))
	_check(_approx(float(bn10["bounty_mult"]), 1.50, 1e-9), "bounty m10 1.50 (got %.3f)" % float(bn10["bounty_mult"]))
	# 金庫 m0/5/10
	var vl0: Dictionary = GameData.talent_mods(_tal_route("gold", "vault", 0))
	var vl5: Dictionary = GameData.talent_mods(_tal_route("gold", "vault", 5))
	var vl10: Dictionary = GameData.talent_mods(_tal_route("gold", "vault", 10))
	_check(str(vl0["core"]["gold"]) == "vault" and int(vl0["vault_bonus"]) == 3 and _approx(float(vl0["vault_cost_mult"]), 0.80, 1e-9), "vault m0 bonus 3 cost 0.80 (got %.3f)" % float(vl0["vault_cost_mult"]))
	_check(int(vl5["vault_bonus"]) == 3 and _approx(float(vl5["vault_cost_mult"]), 0.75, 1e-9), "vault m5 bonus 3 cost 0.75")
	_check(int(vl10["vault_bonus"]) == 3 and _approx(float(vl10["vault_cost_mult"]), 0.70, 1e-9), "vault m10 bonus 3 cost 0.70 (got %.3f)" % float(vl10["vault_cost_mult"]))
	_check(int(vl10["income_bonus"]) == 5, "vault keeps income +5")

	# --- clamp／前置／隔離 ---
	var over: Dictionary = _tal_route("tower", "swift", 99)
	var over_m: Dictionary = GameData.talent_mods(over)
	_check(_approx(float(over_m["tower_interval_mult"]), 0.79, 1e-9), "swift mastery 99 clamps to 10 -> 0.79 (got %.4f)" % float(over_m["tower_interval_mult"]))
	_check(float(over_m["tower_interval_mult"]) >= 0.50 - 1e-9, "swift interval floor >= 0.50")
	var over_ar: Dictionary = GameData.talent_mods(_tal_route("tower", "artisan", 99))
	_check(_approx(float(over_ar["tower_build_mult"]), 0.80, 1e-9) and _approx(float(over_ar["tower_upgrade_mult"]), 0.65, 1e-9), "artisan mastery 99 clamps to 10")
	_check(float(over_ar["tower_build_mult"]) >= 0.50 - 1e-9 and float(over_ar["tower_upgrade_mult"]) >= 0.50 - 1e-9, "artisan cost floors >= 0.50")
	var neg: Dictionary = GameData.talent_mods(_tal_route("tower", "swift", -3))
	_check(_approx(float(neg["tower_interval_mult"]), 0.85, 1e-9), "swift mastery -3 clamps to 0 -> 0.85 (got %.4f)" % float(neg["tower_interval_mult"]))
	# strong 前置未滿 → strong 歸 0
	var link: Dictionary = GameData.talent_mods(_tal_spent("tower", [2, 0], [2, 0]))
	_check(_approx(float(link["tower_hp_mult"]), 1.06, 1e-9) and _approx(float(link["tower_damage_mult"]), 1.0, 1e-9), "strong zeroed when small link not max (hp 1.06, got %.3f)" % float(link["tower_hp_mult"]))
	# 無小強前置 → 核心清空
	var no_pre: Dictionary = GameData.talent_mods({"tower": {"small": [0, 0], "strong": [0, 0], "core": "break", "mastery": 10}})
	_check(str(no_pre["core"]["tower"]) == "" and _approx(float(no_pre["tower_damage_mult"]), 1.0), "core cleared without small/strong prereq")
	# 非法核心 id → 清空
	var bad_core: Dictionary = GameData.talent_mods(_tal_spent("tower", [3, 2], [2, 3], "beast", 5))
	_check(str(bad_core["core"]["tower"]) == "" and _approx(float(bad_core["tower_damage_mult"]), 1.16, 1e-9), "cross-tree core id rejected")
	# 跨版隔離：只點塔版 → 怪／金 identity
	_check(_approx(float(br10["monster_hp_mult"]), 1.0) and _approx(float(br10["monster_speed_mult"]), 1.0) and int(br10["start_gold_bonus"]) == 0 and int(br10["income_bonus"]) == 0 and _approx(float(br10["bounty_mult"]), 1.0) and int(br10["vault_bonus"]) == 0, "tower talents isolated from monster/gold")
	# 只點金版 → 塔／怪 identity
	_check(_approx(float(vl10["tower_hp_mult"]), 1.0) and _approx(float(vl10["tower_damage_mult"]), 1.0) and _approx(float(vl10["monster_hp_mult"]), 1.0) and _approx(float(vl10["monster_speed_mult"]), 1.0), "gold talents isolated from tower/monster")


func _test_talent_sim_combat() -> void:
	var spent_break10: Dictionary = _tal_route("tower", "break", 10)
	var s := _new_sim(301, {"talents": spent_break10})
	var p = s.state.players[0]
	_check(p.talent_mods == GameData.talent_mods(spent_break10), "human seat gets snapshot talent mods")
	for i in range(1, 4):
		_check(s.state.players[i].talent_mods == GameData.identity_talent_mods(), "AI seat %d identity mods" % i)
	# snapshot 隔離：對局開始後改 options 唔影響
	var opts: Dictionary = {"talents": _tal_route("tower", "break", 10)}
	var s0 := _new_sim(302, opts)
	var snap_before: Dictionary = s0.state.players[0].talent_mods.duplicate(true)
	opts["talents"]["tower"]["core"] = "swift"
	opts["talents"]["tower"]["mastery"] = 0
	_check(s0.state.players[0].talent_mods == snap_before, "snapshot isolated from later option mutation")
	_check(str(s0.state.players[0].talent_mods["core"]["tower"]) == "break", "snapshot core stays break")

	# 箭塔 Lv1 傷害：破陣精研 10 → 11×1.16×1.30 = 16.588；m0 → 14.674；只小強 → 12.76；AI → 11
	_tal_build(s, 0, "arrow", 5, 5, 1000)
	var arrow = _tower(s, 0, 5, 5)
	_check(arrow != null, "talent arrow built")
	if arrow != null:
		_check(_approx(s.tower_damage(arrow), 16.588, 1e-6), "arrow Lv1 dmg break m10 = 16.588 (got %.4f)" % s.tower_damage(arrow))
	_check(_approx(GameData.tower_damage_of(p, "arrow", 1), 16.588, 1e-6), "tower_damage_of break m10 = 16.588")
	_tal_build(s, 1, "arrow", 5, 5, 1000)
	var ai_arrow = _tower(s, 1, 5, 5)
	_check(ai_arrow != null and _approx(s.tower_damage(ai_arrow), 11.0, 1e-9), "AI arrow dmg 11 (got %.4f)" % (s.tower_damage(ai_arrow) if ai_arrow != null else -1.0))
	var s_m0 := _new_sim(303, {"talents": _tal_route("tower", "break", 0)})
	_check(_approx(GameData.tower_damage_of(s_m0.state.players[0], "arrow", 1), 14.674, 1e-6), "arrow dmg break m0 = 14.674 (got %.4f)" % GameData.tower_damage_of(s_m0.state.players[0], "arrow", 1))
	var s_small := _new_sim(304, {"talents": _tal_route("tower")})
	_check(_approx(GameData.tower_damage_of(s_small.state.players[0], "arrow", 1), 12.76, 1e-6), "arrow dmg small+strong only = 12.76 (got %.4f)" % GameData.tower_damage_of(s_small.state.players[0], "arrow", 1))
	# range 不變
	_check(_approx(GameData.tower_range_of("arrow", 1), 3.5), "tower_range_of arrow Lv1 unchanged 3.5")
	_check(_approx(GameData.tower_range_of("arrow", 5), 4.7), "tower_range_of arrow Lv5 unchanged 4.7")
	if arrow != null:
		_check(_approx(s.tower_range(arrow), 3.5), "tower_range arrow unchanged 3.5 (got %.3f)" % s.tower_range(arrow))

	# 箭塔 HP 小強滿：160 × 1.21 = 193.6 → 194
	var s_hp := _new_sim(305, {"talents": _tal_route("tower")})
	var p_hp = s_hp.state.players[0]
	_check(_approx(GameData.tower_max_hp_of(p_hp, "arrow", 1), 194.0), "arrow max hp small+strong full = 194 (got %.1f)" % GameData.tower_max_hp_of(p_hp, "arrow", 1))
	_tal_build(s_hp, 0, "arrow", 5, 5, 1000)
	var a_hp = _tower(s_hp, 0, 5, 5)
	_check(a_hp != null and _approx(a_hp.hp, 194.0) and _approx(a_hp.max_hp, 194.0), "built arrow hp/max_hp 194")
	_check(_approx(GameData.tower_max_hp_of(s_hp.state.players[1], "arrow", 1), 160.0), "AI arrow max hp unchanged 160")

	# 疾風 m10／m0 interval：0.7 × 0.79 = 0.553／0.7 × 0.85 = 0.595
	var s_sw10 := _new_sim(306, {"talents": _tal_route("tower", "swift", 10)})
	_tal_build(s_sw10, 0, "arrow", 5, 5, 1000)
	var sw10 = _tower(s_sw10, 0, 5, 5)
	_check(sw10 != null and _approx(s_sw10._effective_interval(sw10), 0.553, 1e-9), "swift m10 arrow interval 0.553 (got %.4f)" % (s_sw10._effective_interval(sw10) if sw10 != null else -1.0))
	# 增幅塔 Lv1 +20% 攻速疊乘：0.7 × 0.8 × 0.79 = 0.4424
	_tal_build(s_sw10, 0, "amplifier", 5, 6, 1000)
	_check(sw10 != null and _approx(s_sw10._effective_interval(sw10), 0.4424, 1e-9), "swift m10 + amp Lv1 interval 0.4424 (got %.4f)" % (s_sw10._effective_interval(sw10) if sw10 != null else -1.0))
	var s_sw0 := _new_sim(307, {"talents": _tal_route("tower", "swift", 0)})
	_tal_build(s_sw0, 0, "arrow", 5, 5, 1000)
	var sw0 = _tower(s_sw0, 0, 5, 5)
	_check(sw0 != null and _approx(s_sw0._effective_interval(sw0), 0.595, 1e-9), "swift m0 arrow interval 0.595 (got %.4f)" % (s_sw0._effective_interval(sw0) if sw0 != null else -1.0))
	_tal_build(s_sw0, 0, "amplifier", 5, 6, 1000)
	_check(sw0 != null and _approx(s_sw0._effective_interval(sw0), 0.476, 1e-9), "swift m0 + amp Lv1 interval 0.476 (got %.4f)" % (s_sw0._effective_interval(sw0) if sw0 != null else -1.0))


func _test_talent_sim_costs() -> void:
	# 巧築 m10：造箭塔 32、升級 47；m0：34／58
	var s := _new_sim(310, {"talents": _tal_route("tower", "artisan", 10)})
	var p = s.state.players[0]
	p.tower_cards.append("arrow")
	p.gold = 500
	var r: Dictionary = s.apply_action("crimson", {"kind": "build", "tower_type": "arrow", "col": 5, "row": 5})
	s.drain_events()
	_check(r.get("ok", false) and p.gold == 500 - 32, "artisan m10 arrow build 32 (gold=%d)" % p.gold)
	var arrow = _tower(s, 0, 5, 5)
	p.gold = 500
	r = s.apply_action("crimson", {"kind": "upgrade", "tower_id": arrow.id})
	s.drain_events()
	_check(r.get("ok", false) and p.gold == 500 - 47, "artisan m10 arrow upgrade 47 (gold=%d)" % p.gold)
	var s0 := _new_sim(311, {"talents": _tal_route("tower", "artisan", 0)})
	var p0 = s0.state.players[0]
	p0.tower_cards.append("arrow")
	p0.gold = 500
	s0.apply_action("crimson", {"kind": "build", "tower_type": "arrow", "col": 5, "row": 5})
	s0.drain_events()
	_check(p0.gold == 500 - 34, "artisan m0 arrow build 34 (gold=%d)" % p0.gold)
	var a0 = _tower(s0, 0, 5, 5)
	p0.gold = 500
	s0.apply_action("crimson", {"kind": "upgrade", "tower_id": a0.id})
	s0.drain_events()
	_check(p0.gold == 500 - 58, "artisan m0 arrow upgrade 58 (gold=%d)" % p0.gold)

	# 金庫造價 vault m0 60／m10 53；升級 m0 108／m10 95
	var sv0 := _new_sim(312, {"talents": _tal_route("gold", "vault", 0)})
	var pv0 = sv0.state.players[0]
	pv0.tower_cards.append("vault")
	pv0.gold = 1000
	sv0.apply_action("crimson", {"kind": "build", "tower_type": "vault", "col": 5, "row": 5})
	sv0.drain_events()
	_check(pv0.gold == 1000 - 60, "vault m0 build 60 (gold=%d)" % pv0.gold)
	var v0 = _tower(sv0, 0, 5, 5)
	pv0.gold = 1000
	sv0.apply_action("crimson", {"kind": "upgrade", "tower_id": v0.id})
	sv0.drain_events()
	_check(pv0.gold == 1000 - 108, "vault m0 upgrade round(135x0.80)=108 (gold=%d)" % pv0.gold)
	var sv10 := _new_sim(313, {"talents": _tal_route("gold", "vault", 10)})
	var pv10 = sv10.state.players[0]
	pv10.tower_cards.append("vault")
	pv10.gold = 1000
	sv10.apply_action("crimson", {"kind": "build", "tower_type": "vault", "col": 5, "row": 5})
	sv10.drain_events()
	_check(pv10.gold == 1000 - 53, "vault m10 build round(52.5)=53 (gold=%d)" % pv10.gold)
	var v10 = _tower(sv10, 0, 5, 5)
	pv10.gold = 1000
	sv10.apply_action("crimson", {"kind": "upgrade", "tower_id": v10.id})
	sv10.drain_events()
	_check(pv10.gold == 1000 - 95, "vault m10 upgrade round(94.5)=95 (gold=%d)" % pv10.gold)

	# 疊乘：巧築 m0 + 金庫 m0 → 造 vault round(75×0.85×0.80)=51；升 round(135×0.80×0.80)=86
	var spent_both: Dictionary = _tal_route("tower", "artisan", 0)
	spent_both["gold"] = _tal_spent("gold", [4, 1], [3, 2], "vault", 0)["gold"]
	var sb := _new_sim(314, {"talents": spent_both})
	var pb = sb.state.players[0]
	pb.tower_cards.append("vault")
	pb.gold = 1000
	sb.apply_action("crimson", {"kind": "build", "tower_type": "vault", "col": 5, "row": 5})
	sb.drain_events()
	_check(pb.gold == 1000 - 51, "artisan x vault build 51 (gold=%d)" % pb.gold)
	var vb = _tower(sb, 0, 5, 5)
	pb.gold = 1000
	sb.apply_action("crimson", {"kind": "upgrade", "tower_id": vb.id})
	sb.drain_events()
	_check(pb.gold == 1000 - 86, "artisan x vault upgrade 86 (gold=%d)" % pb.gold)

	# 督軍滿：grunt 升級費 ×0.75：raw 75 → round(56.25) = 56
	var sw := _new_sim(315, {"talents": _tal_route("monster", "warlord", 10)})
	var pw = sw.state.players[0]
	pw.gold = 1000
	var ur: Dictionary = sw.apply_action("crimson", {"kind": "upgradeMonster", "monster_type": "grunt"})
	sw.drain_events()
	_check(ur.get("ok", false) and pw.gold == 1000 - 56, "warlord m10 grunt upgrade 56 (gold=%d)" % pw.gold)
	_check(int(pw.monster_levels.get("grunt", 0)) == 2, "warlord grunt now Lv2")
	# AI 升級費不變 75
	var pa = sw.state.players[1]
	if not pa.monster_cards.has("grunt"):
		pa.monster_cards.append("grunt")
	pa.monster_levels["grunt"] = 1
	pa.gold = 1000
	sw.apply_action(pa.id, {"kind": "upgradeMonster", "monster_type": "grunt"})
	sw.drain_events()
	_check(pa.gold == 1000 - 75, "AI grunt upgrade unchanged 75 (gold=%d)" % pa.gold)
	# 無天賦 human 升級費 75
	var sn := _new_sim(316)
	var pn = sn.state.players[0]
	pn.gold = 1000
	sn.apply_action("crimson", {"kind": "upgradeMonster", "monster_type": "grunt"})
	sn.drain_events()
	_check(pn.gold == 1000 - 75, "no-talent grunt upgrade 75 (gold=%d)" % pn.gold)


func _test_talent_sim_income() -> void:
	# 開局資金：金小強滿 150+12+18=180；AI 150
	var s_open := _new_sim(320, {"talents": _tal_route("gold")})
	_check(s_open.state.players[0].gold == 180, "start gold 180 with gold small+strong (got %d)" % s_open.state.players[0].gold)
	for i in range(1, 4):
		_check(s_open.state.players[i].gold == 150, "AI seat %d start gold 150 (got %d)" % [i, s_open.state.players[i].gold])
	# 稅收 m0：無金庫 12+5+2=19；有 Lv1 金庫 vault bonus 5 → 24
	var s := _new_sim(321, {"talents": _tal_route("gold", "tax", 0)})
	var p = s.state.players[0]
	_check(s.vault_income_bonus(p) == 0, "tax m0 no vault -> vault bonus 0")
	_check(s.income_per_tick(p) == 19, "tax m0 income per tick 19 (got %d)" % s.income_per_tick(p))
	p.tower_cards.append("vault")
	p.gold = 500
	s.apply_action("crimson", {"kind": "build", "tower_type": "vault", "col": 5, "row": 5})
	s.drain_events()
	_check(s.vault_income_bonus(p) == 5, "tax m0 vault bonus 5 (got %d)" % s.vault_income_bonus(p))
	_check(s.income_per_tick(p) == 24, "tax m0 with vault income per tick 24 (got %d)" % s.income_per_tick(p))
	# 收入結算事件用天賦後金額：第一次收入 +24
	p.gold = 0
	s.state.next_base_wave_at = 9999.0
	var events: Array = _advance(s, 20.5)
	var inc: Array = _events_named(events, "income")
	_check(p.gold == 24, "tax m0 vault income paid 24 (got %d)" % p.gold)
	_check(inc.size() == 4 and int(inc[0].get("amount", 0)) == 24 and str(inc[0].get("player", "")) == "crimson", "income event amount 24 for crimson")
	# 稅收 m10：vault_bonus floor(10/5)=2 → 每座 Lv1 金庫 5+2=7；income_per_tick = 12+7+7 = 26
	var s10 := _new_sim(322, {"talents": _tal_route("gold", "tax", 10)})
	var p10 = s10.state.players[0]
	p10.tower_cards.append("vault")
	p10.gold = 500
	s10.apply_action("crimson", {"kind": "build", "tower_type": "vault", "col": 5, "row": 5})
	s10.drain_events()
	_check(s10.vault_income_bonus(p10) == 7, "tax m10 vault bonus 5+2=7 (got %d)" % s10.vault_income_bonus(p10))
	_check(s10.income_per_tick(p10) == 26, "tax m10 income per tick 26 (got %d)" % s10.income_per_tick(p10))
	p10.gold = 500
	s10.apply_action("crimson", {"kind": "build", "tower_type": "vault", "col": 5, "row": 6})
	s10.drain_events()
	_check(s10.vault_income_bonus(p10) == 14, "tax m10 two vaults 7 each = 14 (got %d)" % s10.vault_income_bonus(p10))
	# 金庫核心 m0：vault_bonus 3 → 每座 Lv1 5+3=8；income_per_tick = 12+8+5 = 25
	var sv := _new_sim(323, {"talents": _tal_route("gold", "vault", 0)})
	var pv = sv.state.players[0]
	pv.tower_cards.append("vault")
	pv.gold = 500
	sv.apply_action("crimson", {"kind": "build", "tower_type": "vault", "col": 5, "row": 5})
	sv.drain_events()
	_check(sv.vault_income_bonus(pv) == 8, "vault core m0 vault bonus 5+3=8 (got %d)" % sv.vault_income_bonus(pv))
	_check(sv.income_per_tick(pv) == 25, "vault core m0 income per tick 25 (got %d)" % sv.income_per_tick(pv))
	# 金庫結算（vault 滿）：每座 5+3=8（精研只減造價，唔加結算）
	var sv10 := _new_sim(324, {"talents": _tal_route("gold", "vault", 10)})
	var pv10 = sv10.state.players[0]
	pv10.tower_cards.append("vault")
	pv10.gold = 500
	sv10.apply_action("crimson", {"kind": "build", "tower_type": "vault", "col": 5, "row": 5})
	sv10.drain_events()
	_check(sv10.vault_income_bonus(pv10) == 8, "vault core m10 vault bonus stays 8 (got %d)" % sv10.vault_income_bonus(pv10))


func _test_talent_sim_monsters() -> void:
	# --- 獸王 ---
	var sb := _new_sim(330, {"talents": _tal_route("monster", "beast", 10)})
	var mb = sb.spawn_monster_at("crimson", 0, "grunt", 5, 5)
	_check(_approx(mb.max_hp, 64.0) and _approx(mb.hp, 64.0), "beast m10 spawned grunt hp 40x1.61=64.4->64 (got %.1f)" % mb.max_hp)
	_check(int(mb.armor_bonus) == 1, "beast m10 armor +1 (got %d)" % mb.armor_bonus)
	var mai = sb.spawn_monster_at("azure", 0, "grunt", 5, 5)
	_check(_approx(mai.max_hp, 40.0) and int(mai.armor_bonus) == 0, "AI grunt unaffected hp 40 armor 0")
	var sb0 := _new_sim(331, {"talents": _tal_route("monster", "beast", 0)})
	_check(_approx(sb0.spawn_monster_at("crimson", 0, "grunt", 5, 5).max_hp, 56.0), "beast m0 grunt hp 40x1.41=56.4->56")
	# 獸王基礎波：crimson 波 grunt 16×1.61=25.76→26、armor +1；AI 賽道 16／armor 0
	var swave := _new_sim(334, {"talents": _tal_route("monster", "beast", 10)})
	_run_base_wave(swave)
	var beast_crimson: Array = []
	var beast_others: Array = []
	for m in swave.state.monsters:
		if m.owner == "crimson":
			beast_crimson.append(m)
		else:
			beast_others.append(m)
	_check(beast_crimson.size() == 10, "beast base wave crimson 10 grunts (got %d)" % beast_crimson.size())
	if beast_crimson.size() > 0:
		_check(_approx(beast_crimson[0].max_hp, 26.0), "beast base wave grunt hp 26 (got %.1f)" % beast_crimson[0].max_hp)
		_check(int(beast_crimson[0].armor_bonus) == 1, "beast base wave grunt armor +1 (got %d)" % beast_crimson[0].armor_bonus)
		_check(int(beast_crimson[0].leak_bonus) == 0 and _approx(beast_crimson[0].speed_mult, 1.16, 1e-9), "beast base wave leak 0 speed x1.16 (small+strong) (got %.3f)" % beast_crimson[0].speed_mult)
	_check(beast_others.size() == 30, "beast base wave other lanes 30 grunts (got %d)" % beast_others.size())
	if beast_others.size() > 0:
		_check(_approx(beast_others[0].max_hp, 16.0) and int(beast_others[0].armor_bonus) == 0, "beast other lanes base grunt 16 armor 0")

	# --- 督軍 ---
	var sw := _new_sim(332, {"talents": _tal_route("monster", "warlord", 10)})
	var mw = sw.spawn_monster_at("crimson", 0, "grunt", 5, 5)
	_check(_approx(mw.speed_mult, 1.38, 1e-9), "warlord m10 speed 1.38 (got %.3f)" % mw.speed_mult)
	var mw_ai = sw.spawn_monster_at("azure", 0, "grunt", 5, 5)
	_check(_approx(mw_ai.speed_mult, 1.0, 1e-9), "AI grunt speed 1.0")
	var sw0 := _new_sim(333, {"talents": _tal_route("monster", "warlord", 0)})
	_check(_approx(sw0.spawn_monster_at("crimson", 0, "grunt", 5, 5).speed_mult, 1.28, 1e-9), "warlord m0 speed 1.28")

	# --- 潮湧 ---
	var stide := _new_sim(335, {"talents": _tal_route("monster", "tide", 10)})
	var ev_t: Array = _run_base_wave(stide)
	_check(stide.state.monsters.size() == 41, "tide m10 base wave 41 monsters (got %d)" % stide.state.monsters.size())
	var tide_m: Array = []
	var tide_others: Array = []
	for m in stide.state.monsters:
		if m.owner == "crimson":
			tide_m.append(m)
		else:
			tide_others.append(m)
	_check(tide_m.size() == 11, "tide m10 crimson 11 grunts (got %d)" % tide_m.size())
	_check(tide_others.size() == 30, "tide m10 other lanes 30 grunts (got %d)" % tide_others.size())
	if tide_m.size() > 0:
		_check(_approx(tide_m[0].max_hp, 23.0), "tide m10 base grunt hp 16x1.21x1.20=23.232->23 (got %.1f)" % tide_m[0].max_hp)
		_check(int(tide_m[0].leak_bonus) == 1, "tide m10 base grunt leak +1 (got %d)" % tide_m[0].leak_bonus)
		_check(_approx(tide_m[0].speed_mult, 1.16, 1e-9) and int(tide_m[0].armor_bonus) == 0, "tide m10 base grunt speed x1.16 (small+strong) armor 0 (got %.3f)" % tide_m[0].speed_mult)
	if tide_others.size() > 0:
		_check(_approx(tide_others[0].max_hp, 16.0) and int(tide_others[0].leak_bonus) == 0, "tide m10 AI lanes unchanged hp 16 leak 0")
	var bw: Array = _events_named(ev_t, "baseWave")
	_check(bw.size() == 4, "tide m10 4 baseWave events (got %d)" % bw.size())
	var crimson_ev: Dictionary = {}
	for e in bw:
		if str(e.get("from", "")) == "crimson":
			crimson_ev = e
			break
	_check(int(crimson_ev.get("count", 0)) == 11, "tide baseWave event count 11 (got %d)" % int(crimson_ev.get("count", 0)))
	_check(_approx(float(crimson_ev.get("hp_mult", 0.0)), 0.48, 1e-9), "tide baseWave event hp_mult 0.4x1.2=0.48 (got %.3f)" % float(crimson_ev.get("hp_mult", 0.0)))
	_check(int(crimson_ev.get("leak_bonus", -1)) == 1, "tide baseWave event leak_bonus 1")
	for e in bw:
		if str(e.get("from", "")) != "crimson":
			_check(int(e.get("count", 0)) == 10 and _approx(float(e.get("hp_mult", 0.0)), 0.4, 1e-9) and int(e.get("leak_bonus", -1)) == 0, "AI baseWave event unchanged (%s)" % str(e.get("from", "")))
	var stide0 := _new_sim(336, {"talents": _tal_route("monster", "tide", 0)})
	_run_base_wave(stide0)
	var t0m: Array = []
	for m in stide0.state.monsters:
		if m.owner == "crimson":
			t0m.append(m)
	_check(t0m.size() == 11, "tide m0 crimson 11 grunts (got %d)" % t0m.size())
	if t0m.size() > 0:
		_check(_approx(t0m[0].max_hp, 21.0), "tide m0 base grunt hp 16x1.21x1.10=21.296->21 (got %.1f)" % t0m[0].max_hp)

	# --- 賞金 ---
	var sn := _new_sim(340)
	var pn = sn.state.players[0]
	var mn = sn.spawn_monster_at("amber", 0, "grunt", 5, 5)
	var g0: int = pn.gold
	sn._kill_monster(mn)
	sn.drain_events()
	_check(pn.gold == g0 + 3, "no-talent kill bounty 3 (got +%d)" % (pn.gold - g0))
	var sb0b := _new_sim(341, {"talents": _tal_route("gold", "bounty", 0)})
	var pb0 = sb0b.state.players[0]
	var mb0 = sb0b.spawn_monster_at("amber", 0, "grunt", 5, 5)
	var gb0: int = pb0.gold
	sb0b._kill_monster(mb0)
	var ev_b0: Array = sb0b.drain_events()
	_check(pb0.gold == gb0 + 4, "bounty m0 kill round(3x1.30)=4 (got +%d)" % (pb0.gold - gb0))
	var kev0: Array = _events_named(ev_b0, "kill")
	_check(kev0.size() == 1 and int(kev0[0].get("bounty", 0)) == 4, "bounty m0 kill event bounty 4")
	var sb10b := _new_sim(342, {"talents": _tal_route("gold", "bounty", 10)})
	var pb10 = sb10b.state.players[0]
	var mb10 = sb10b.spawn_monster_at("amber", 0, "grunt", 5, 5)
	var gb10: int = pb10.gold
	sb10b._kill_monster(mb10)
	sb10b.drain_events()
	_check(pb10.gold == gb10 + 5, "bounty m10 kill round(3x1.50)=5 (got +%d)" % (pb10.gold - gb10))
	# 防守方係 AI → 唔加賞金
	var sai := _new_sim(343, {"talents": _tal_route("gold", "bounty", 10)})
	var ai_def = sai.state.players[1]
	var mai2 = sai.spawn_monster_at("verdant", 1, "grunt", 5, 5)
	var gai: int = ai_def.gold
	sai._kill_monster(mai2)
	sai.drain_events()
	_check(ai_def.gold == gai + 3, "AI defender gets no bounty bonus (got +%d)" % (ai_def.gold - gai))
	# 基礎波賞金：賞金滿 ×1.50（wave1 bounty_scale 0.5 → 2 → round(2×1.5)=3）
	var swb := _new_sim(344, {"talents": _tal_route("gold", "bounty", 10)})
	var pwb = swb.state.players[0]
	_run_base_wave(swb)
	var lane0_m = null
	for m in swb.state.monsters:
		if m.lane == 0:
			lane0_m = m
			break
	_check(lane0_m != null, "wave monster on lane 0 for crimson to kill")
	if lane0_m != null:
		var gwb: int = pwb.gold
		swb._apply_raw_damage(lane0_m, 999.0)
		swb.drain_events()
		_check(pwb.gold == gwb + 3, "bounty m10 base wave kill round(2x1.5)=3 (got +%d)" % (pwb.gold - gwb))


# ---------------------------------------------------------------------------
# 平衡表改動：cannon first、watcher 反隱＝射程、frost 基礎減速 30%／
# Lv3 範圍 1 格攻擊／Lv5 減速 +20%、tesla Lv3/Lv5 遞增連鎖、
# venom Lv3 累毒、Lv5 毒王（攻速 0.3＋死亡傳播）。
# ---------------------------------------------------------------------------
func _upgrade_to(s: Simulation, tower, target_level: int) -> void:
	s.state.players[0].gold = 100000
	while tower.level < target_level:
		var r: Dictionary = s.apply_action("crimson", {"kind": "upgrade", "tower_id": tower.id})
		if not r.get("ok", false):
			break
		s.drain_events()


func _test_balance_rework() -> void:
	# 哨塔反隱範圍＝射程：Lv1 4.0 見唔到 4.5 格，升 Lv3 射程 4.6 見到
	var sw := _new_sim(510)
	_build(sw, 0, "watcher", 6, 5)
	var wshade = sw.spawn_monster_at("azure", 0, "shade", 2.0, 5.5)
	_check(not sw.is_visible_to(wshade, "crimson"), "watcher lv1 range 4.0 hides shade at 4.5")
	_upgrade_to(sw, _tower(sw, 0, 6, 5), 3)
	_check(_approx(sw.tower_range(_tower(sw, 0, 6, 5)), 4.6), "watcher lv3 range 4.6")
	_check(sw.is_visible_to(wshade, "crimson"), "watcher lv3 reveals shade at 4.5 (range = detection)")

	# 冰塔基礎減速 30%；Lv3 每次攻擊變範圍 1 格（周圍同樣受傷及減速）
	var sf := _new_sim(511)
	_build(sf, 0, "frost", 2, 5)
	var ft = _tower(sf, 0, 2, 5)
	_upgrade_to(sf, ft, 3)
	var fp = sf.spawn_monster_at("azure", 0, "grunt", 4.6, 5.5, {"hp_mult": 10.0})
	var fs = sf.spawn_monster_at("azure", 0, "grunt", 4.0, 6.0, {"hp_mult": 10.0})
	var ff = sf.spawn_monster_at("azure", 0, "grunt", 3.0, 5.5, {"hp_mult": 10.0})
	sf.drain_events()
	sf.step()
	sf.drain_events()
	var f3_dmg: float = 6.0 * 2.3
	_check(_approx(fp.hp, 400.0 - f3_dmg, 1e-3), "frost lv3 primary takes 13.8 (hp=%.3f)" % fp.hp)
	_check(_approx(fs.hp, 400.0 - f3_dmg, 1e-3), "frost lv3 aoe 1 tile hits neighbour 0.78 away (hp=%.3f)" % fs.hp)
	_check(_approx(fp.slow_pct, 0.3) and _approx(fp.slow_until, sf.state.t + 1.6) and _approx(fp.stun_until, 0.0), "frost lv3 primary slowed 30%% no freeze")
	_check(_approx(fs.slow_pct, 0.3) and _approx(fs.slow_until, sf.state.t + 1.6) and _approx(fs.stun_until, 0.0), "frost lv3 aoe neighbour slowed 30%%")
	_check(_approx(ff.hp, 400.0) and _approx(ff.slow_until, 0.0), "frost lv3 aoe radius 1.0 spares enemy 1.6 away")
	# 冰塔 Lv5：減速 +20%（合共 50%），保留範圍 1 格
	var sf5 := _new_sim(5150, {"tower_stars": {"frost": 5}})
	_build(sf5, 0, "frost", 2, 5)
	var ft5 = _tower(sf5, 0, 2, 5)
	_upgrade_to(sf5, ft5, 5)
	var fp5 = sf5.spawn_monster_at("azure", 0, "grunt", 4.6, 5.5, {"hp_mult": 10.0})
	var fs5 = sf5.spawn_monster_at("azure", 0, "grunt", 4.0, 6.0, {"hp_mult": 10.0})
	var ff5 = sf5.spawn_monster_at("azure", 0, "grunt", 3.0, 5.5, {"hp_mult": 10.0})
	sf5.drain_events()
	sf5.step()
	sf5.drain_events()
	var f5_dmg: float = 6.0 * 1.6 * 3.7
	_check(_approx(fp5.hp, 400.0 - f5_dmg, 1e-3) and _approx(fs5.hp, 400.0 - f5_dmg, 1e-3), "frost lv5 aoe hits primary + neighbour for 35.52")
	_check(_approx(fp5.slow_pct, 0.5) and _approx(fs5.slow_pct, 0.5), "frost lv5 slow 30%%+20%%=50%% (%.3f)" % fp5.slow_pct)
	_check(_approx(fp5.slow_until, sf5.state.t + 1.6) and _approx(fp5.stun_until, 0.0), "frost lv5 slow 1.6s no freeze")
	_check(_approx(ff5.hp, 400.0) and _approx(ff5.slow_until, 0.0), "frost lv5 aoe radius 1.0 spares enemy 1.6 away")

	# 電塔 Lv3：連鎖 4（共 5 跳），每跳 +10%
	var st3 := _new_sim(512)
	_build(st3, 0, "tesla", 5, 5)
	var tt3 = _tower(st3, 0, 5, 5)
	_upgrade_to(st3, tt3, 3)
	var tm: Array = []
	for tx in [8.3, 7.8, 7.3, 6.8, 6.3, 5.8]:
		tm.append(st3.spawn_monster_at("azure", 0, "grunt", tx, 5.5, {"hp_mult": 10.0}))
	st3.drain_events()
	var ev_t3: Array = _step_once(st3)
	var t3_dmg: float = 16.0 * 2.3
	_check(_approx(tm[0].hp, 400.0 - t3_dmg, 1e-3), "tesla lv3 primary 36.8 (hp=%.4f)" % tm[0].hp)
	_check(_approx(tm[1].hp, 400.0 - t3_dmg * 1.1, 1e-3), "tesla lv3 hop 1 +10%% (hp=%.4f)" % tm[1].hp)
	_check(_approx(tm[2].hp, 400.0 - t3_dmg * 1.2, 1e-3), "tesla lv3 hop 2 +20%% (hp=%.4f)" % tm[2].hp)
	_check(_approx(tm[3].hp, 400.0 - t3_dmg * 1.3, 1e-3), "tesla lv3 hop 3 +30%% (hp=%.4f)" % tm[3].hp)
	_check(_approx(tm[4].hp, 400.0 - t3_dmg * 1.4, 1e-3), "tesla lv3 hop 4 +40%% (hp=%.4f)" % tm[4].hp)
	_check(_approx(tm[5].hp, 400.0), "tesla lv3 chain 4 leaves 6th untouched")
	_check(_events_named(ev_t3, "shot").size() == 5, "tesla lv3 emits 5 shots")
	# 電塔 Lv3 單體：剩餘 4 連鎖每跳 +15%（併成一發）
	var st3s := _new_sim(513)
	_build(st3s, 0, "tesla", 5, 5)
	_upgrade_to(st3s, _tower(st3s, 0, 5, 5), 3)
	var tsolo = st3s.spawn_monster_at("azure", 0, "grunt", 7.0, 5.5, {"hp_mult": 10.0})
	st3s.drain_events()
	var ev_t3s: Array = _step_once(st3s)
	_check(_approx(tsolo.hp, 400.0 - t3_dmg * 1.6, 1e-3), "tesla lv3 single target 36.8*(1+0.15*4)=58.88 (hp=%.4f)" % tsolo.hp)
	_check(_events_named(ev_t3s, "shot").size() == 1, "tesla lv3 single target merges into 1 shot")

	# 電塔 Lv5：連鎖 6（共 7 跳），每跳 +15%，重複 A,B,C,A,B,C,A
	var st5 := _new_sim(514, {"tower_stars": {"tesla": 5}})
	_build(st5, 0, "tesla", 5, 5)
	var tt5 = _tower(st5, 0, 5, 5)
	_upgrade_to(st5, tt5, 5)
	var a5 = st5.spawn_monster_at("azure", 0, "grunt", 7.8, 5.5, {"hp_mult": 30.0})
	var b5 = st5.spawn_monster_at("azure", 0, "grunt", 7.3, 5.5, {"hp_mult": 30.0})
	var c5 = st5.spawn_monster_at("azure", 0, "grunt", 6.8, 5.5, {"hp_mult": 30.0})
	st5.drain_events()
	var ev_t5: Array = _step_once(st5)
	var t5_dmg: float = 16.0 * 1.6 * 3.7
	var a5_exp: float = t5_dmg * (1.0 + 0.15 * 0.0) + t5_dmg * (1.0 + 0.15 * 3.0) + t5_dmg * (1.0 + 0.15 * 6.0)
	var b5_exp: float = t5_dmg * (1.0 + 0.15 * 1.0) + t5_dmg * (1.0 + 0.15 * 4.0)
	var c5_exp: float = t5_dmg * (1.0 + 0.15 * 2.0) + t5_dmg * (1.0 + 0.15 * 5.0)
	_check(_approx(a5.hp, 1200.0 - a5_exp, 1e-2), "tesla lv5 repeat A hops 0/3/6 (hp=%.3f)" % a5.hp)
	_check(_approx(b5.hp, 1200.0 - b5_exp, 1e-2), "tesla lv5 repeat B hops 1/4 (hp=%.3f)" % b5.hp)
	_check(_approx(c5.hp, 1200.0 - c5_exp, 1e-2), "tesla lv5 repeat C hops 2/5 (hp=%.3f)" % c5.hp)
	var t5_shots: Array = _events_named(ev_t5, "shot")
	_check(t5_shots.size() == 7, "tesla lv5 emits 7 shots (%d)" % t5_shots.size())
	if t5_shots.size() == 7:
		var t5_ids: Array = []
		for sh in t5_shots:
			t5_ids.append(int(sh["target_id"]))
		_check(t5_ids == [a5.id, b5.id, c5.id, a5.id, b5.id, c5.id, a5.id], "tesla lv5 hop order A,B,C,A,B,C,A (%s)" % str(t5_ids))
		_check(int(t5_shots[0]["cast_size"]) == 7, "tesla lv5 cast_size 7")
	# 電塔 Lv5 單體：6 剩餘連鎖每跳 +25%
	var st5s := _new_sim(518, {"tower_stars": {"tesla": 5}})
	_build(st5s, 0, "tesla", 5, 5)
	_upgrade_to(st5s, _tower(st5s, 0, 5, 5), 5)
	var t5solo = st5s.spawn_monster_at("azure", 0, "grunt", 7.0, 5.5, {"hp_mult": 30.0})
	st5s.drain_events()
	var ev_t5s: Array = _step_once(st5s)
	_check(_approx(t5solo.hp, 1200.0 - t5_dmg * 2.5, 1e-2), "tesla lv5 single target 94.72*(1+0.25*6)=236.8 (hp=%.3f)" % t5solo.hp)
	_check(_events_named(ev_t5s, "shot").size() == 1, "tesla lv5 single target merges into 1 shot")

	# 毒塔 Lv3：累毒（可疊加、獨立計時）＋攻速 +30%
	var sv3 := _new_sim(516)
	_build(sv3, 0, "venom", 2, 5)
	var vt3 = _tower(sv3, 0, 2, 5)
	_upgrade_to(sv3, vt3, 3)
	_check(_approx(sv3._effective_interval(vt3), 0.7), "venom lv3 interval 0.7 (got %.4f)" % sv3._effective_interval(vt3))
	var vb3 = sv3.spawn_monster_at("azure", 0, "brute", 4.0, 5.5, {"hp_mult": 10.0})
	sv3.drain_events()
	sv3.step()
	sv3.drain_events()
	_check(vb3.poison_stacks.size() == 1, "venom lv3 first hit adds 1 stack")
	_advance(sv3, 1.0)
	_check(vb3.poison_stacks.size() == 2, "venom lv3 stacks twice in 1s (%d)" % vb3.poison_stacks.size())
	_check(_approx(vb3.poison_dps, 23.0, 1e-3), "venom lv3 2 stacks sum 23 dps (got %.3f)" % vb3.poison_dps)
	if vb3.poison_stacks.size() == 2:
		var u0: float = float(vb3.poison_stacks[0]["until"])
		var u1: float = float(vb3.poison_stacks[1]["until"])
		_check(_approx(u1 - u0, 0.7, 0.05), "venom lv3 stacks tick independently (dt=%.3f)" % (u1 - u0))

	# 毒塔 Lv5：毒王（基礎攻速 0.3）＋累毒＋死亡傳播（無毒霧、無破甲）
	var sv5 := _new_sim(517, {"tower_stars": {"venom": 5}})
	_build(sv5, 0, "venom", 2, 5)
	var vt5 = _tower(sv5, 0, 2, 5)
	_upgrade_to(sv5, vt5, 5)
	_check(_approx(sv5._effective_interval(vt5), 0.21), "venom lv5 interval 0.3*0.7=0.21 (got %.4f)" % sv5._effective_interval(vt5))
	var vb = sv5.spawn_monster_at("azure", 0, "brute", 5.5, 5.5, {"hp_mult": 10.0})
	var va = sv5.spawn_monster_at("azure", 0, "brute", 4.5, 5.5, {"hp_mult": 10.0})
	sv5.drain_events()
	sv5.step()
	sv5.drain_events()
	_check(vb.poison_stacks.size() == 1 and _approx(vb.poison_dps, 18.5, 1e-3), "venom lv5 body poison 18.5 dps (%.3f)" % vb.poison_dps)
	_check(vb.poison_stacks.size() == 1 and bool(vb.poison_stacks[0].get("spread", false)), "venom lv5 stack carries spread flag")
	_check(va.poison_stacks.is_empty(), "venom lv5 has no plague mist on neighbour (%d)" % va.poison_stacks.size())
	_check(_approx(vb.poison_armor_shred, 0.0) and _approx(sv5._effective_armor(vb), 4.0), "venom lv5 no armor shred (armor %.2f)" % sv5._effective_armor(vb))
	_advance(sv5, 0.5)
	_check(vb.poison_stacks.size() == 3 and _approx(vb.poison_dps, 55.5, 1e-3), "venom lv5 body stacks 3 → 55.5 dps (%d, %.3f)" % [vb.poison_stacks.size(), vb.poison_dps])
	_check(va.poison_stacks.is_empty(), "venom lv5 neighbour stays unpoisoned while brute lives")
	if vb.poison_stacks.size() == 3:
		var su0: float = float(vb.poison_stacks[0]["until"])
		var su2: float = float(vb.poison_stacks[2]["until"])
		_check(_approx(su2 - su0, 0.42, 0.06), "venom lv5 stacks independent timers (dt=%.3f)" % (su2 - su0))
	var spread_until: Array = []
	for st in vb.poison_stacks:
		if _approx(float(st.get("dps", 0.0)), 18.5, 1e-3):
			spread_until.append(float(st.get("until", 0.0)))
	sv5._apply_raw_damage(vb, 99999.0)
	sv5.drain_events()
	_check(not vb.alive, "venom lv5 brute dies")
	var spread_count: int = 0
	for st in va.poison_stacks:
		if _approx(float(st.get("dps", 0.0)), 18.5, 1e-3) and bool(st.get("spread", false)):
			spread_count += 1
	_check(spread_count == 3, "venom lv5 death spreads 3 poison stacks to next target (%d)" % spread_count)
	_check(_approx(va.poison_dps, 55.5, 1e-3), "venom lv5 spread carries 55.5 dps total to neighbour (%.3f)" % va.poison_dps)
	var until_ok: bool = spread_until.size() == 3
	if until_ok:
		for i in range(3):
			var found: bool = false
			for st in va.poison_stacks:
				if _approx(float(st.get("dps", 0.0)), 18.5, 1e-3) and _approx(float(st.get("until", 0.0)), float(spread_until[i]), 1e-3):
					found = true
			if not found:
				until_ok = false
	_check(until_ok, "venom lv5 spread keeps remaining duration")
