extends SceneTree

## Headless 邏輯測試：godot --headless --path . --script res://tests/test_sim.gd

var failures: int = 0
var checks: int = 0

func _initialize() -> void:
	_test_initial_state()
	_test_build_rules()
	_test_maze_flow()
	_test_preview_build()
	_test_upgrade_and_sell()
	_test_send_rules()
	_test_income_ticks()
	_test_safe_wave()
	_test_armor_and_targeting()
	_test_cannon_splash()
	_test_frost_slow()
	_test_invisible_and_watcher()
	_test_ram_siege()
	_test_leak_and_base_win()
	_test_timeout_tiebreaks()
	_test_ai_policies()
	_test_determinism()
	_test_full_match_autoplay()
	print("")
	if failures == 0:
		print("ALL TESTS PASSED (%d checks)" % checks)
		quit(0)
	else:
		print("TESTS FAILED: %d failures / %d checks" % [failures, checks])
		quit(1)

func _check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		print("  FAIL: " + msg)

func _new_sim(diff: String = "normal", seed: int = 1) -> Simulation:
	var s := Simulation.new()
	s.new_game(diff, seed, "", false)
	return s

func _step_seconds(s: Simulation, seconds: float) -> void:
	var ticks: int = int(round(seconds * GameData.TICK_RATE))
	for _i in ticks:
		if s.game_over:
			return
		s.step()
		s.drain_events()

func _has_event(events: Array, type_name: String) -> bool:
	for e in events:
		if String(e.get("type", "")) == type_name:
			return true
	return false

func _count_events(events: Array, type_name: String) -> int:
	var n := 0
	for e in events:
		if String(e.get("type", "")) == type_name:
			n += 1
	return n

func _test_initial_state() -> void:
	print("initial state")
	var s := _new_sim()
	_check(GameData.COLS == 26 and GameData.ROWS == 6, "26x6 grid")
	_check(int(s.gold[0]) == GameData.START_GOLD and int(s.gold[1]) == GameData.START_GOLD, "start gold")
	_check(int(s.income[0]) == GameData.BASE_INCOME and int(s.income[1]) == GameData.BASE_INCOME, "base income")
	_check(int(s.base_hp[0]) == GameData.BASE_HP and int(s.base_hp[1]) == GameData.BASE_HP, "base hp")
	_check(s.towers[0].is_empty() and s.towers[1].is_empty(), "no towers")
	_check(s.creeps[0].is_empty() and s.creeps[1].is_empty(), "no creeps")
	_check(not s.game_over, "not game over")
	_check(s.lane_path_length(0) == 25 and s.lane_path_length(1) == 25, "initial path 25 cells")
	_check(is_equal_approx(s.next_income_left(), GameData.INCOME_TICK), "income countdown 20s")
	_check(is_equal_approx(s.next_safe_wave_left(), GameData.SAFE_WAVE_INTERVAL), "safe wave 45s")
	_check(GameData.template_cells("scatter").size() > 0, "scatter template exists")
	_check(GameData.template_cells("s_fold").size() > 0, "s_fold template exists")
	for cell in GameData.template_cells("s_fold"):
		var c: Vector2i = cell
		_check(not GameData.is_no_build(c.x, c.y), "s_fold cell not no_build %s" % str(c))
		break

func _test_build_rules() -> void:
	print("build rules")
	var s := _new_sim()
	_check(s.try_build_tower(0, -1, 0, "arrow") == "bounds", "negative col bounds")
	_check(s.try_build_tower(0, 26, 0, "arrow") == "bounds", "col too big bounds")
	_check(s.try_build_tower(0, 5, 6, "arrow") == "bounds", "row too big bounds")
	_check(s.try_build_tower(0, 5, 1, "nope") == "not_found", "unknown tower type")
	_check(s.try_build_tower(0, 0, 2, "arrow") == "no_build", "exit corridor no_build")
	_check(s.try_build_tower(0, 1, 3, "arrow") == "no_build", "left corridor no_build")
	_check(s.try_build_tower(0, 25, 2, "arrow") == "no_build", "entry corridor no_build")
	_check(s.try_build_tower(0, 24, 3, "arrow") == "no_build", "right corridor no_build")
	s.gold[0] = 39
	_check(s.try_build_tower(0, 5, 1, "arrow") == "gold", "insufficient gold")
	_check(int(s.gold[0]) == 39 and s.towers[0].is_empty(), "gold fail no side effects")
	s.gold[0] = 200
	_check(s.try_build_tower(0, 5, 1, "arrow") == "", "build arrow ok")
	_check(int(s.gold[0]) == 160, "arrow cost 40")
	_check(s.towers[0].size() == 1, "tower added")
	_check(int(s.towers_built[0]) == 1, "tower built stat")
	_check(s.occupied[0][s._idx(5, 1)], "cell occupied")
	_check(s.get_tower_at(0, 5, 1) != null, "get_tower_at works")
	_check(s.lane_path_length(0) == 25, "off-path tower leaves path 25")
	_check(s.try_build_tower(0, 5, 1, "arrow") == "occupied", "occupied cell rejected")
	_check(_has_event(s.drain_events(), "build"), "build event emitted")
	# creep in cell
	s.gold[0] = 1000
	var c: Simulation.Creep = s._spawn_creep(-1, 0, "grunt")
	c.x = 8.5
	c.y = 1.5
	c.speed = 0.0
	_check(s.try_build_tower(0, 8, 1, "arrow") == "creep", "creep cell rejected")
	# column wall with one gap lengthens path; closing gap would_block
	var w := _new_sim()
	w.gold[0] = 5000
	for row in [1, 2, 3, 4, 5]:
		_check(w.try_build_tower(0, 10, row, "arrow") == "", "wall cell %d build" % row)
	var long_len: int = w.lane_path_length(0)
	_check(long_len > 25, "vertical wall lengthens path (%d)" % long_len)
	_check(w.try_build_tower(0, 10, 0, "arrow") == "would_block", "closing last gap would_block")
	_check(w.lane_path_length(0) == long_len, "failed build leaves path unchanged")
	_check(not w.occupied[0][w._idx(10, 0)], "failed build leaves cell free")
	_check(int(w.gold[0]) == 5000 - 5 * 40, "failed build does not charge gold")
	# trapping creep
	var t := _new_sim()
	t.gold[0] = 5000
	var tc: Simulation.Creep = t._spawn_creep(-1, 0, "grunt")
	tc.x = 20.5
	tc.y = 0.5
	tc.speed = 0.0
	_check(t.try_build_tower(0, 19, 0, "arrow") == "", "trap setup left build")
	_check(t.try_build_tower(0, 21, 0, "arrow") == "", "trap setup right build")
	_check(t.try_build_tower(0, 20, 1, "arrow") == "would_block", "trapping creep rejected")
	_check(not t.occupied[0][t._idx(20, 1)], "trap cell still free")
	# game over guard
	t.game_over = true
	_check(t.try_build_tower(0, 5, 1, "arrow") == "game_over", "build blocked after game over")

func _test_maze_flow() -> void:
	print("maze flow")
	var s := _new_sim()
	s.gold[0] = 5000
	for row in [1, 2, 3, 4, 5]:
		s.try_build_tower(0, 5, row, "arrow")
	for tw in s.towers[0]:
		tw.cooldown = 1.0e9
	var path_len: int = s.lane_path_length(0)
	_check(path_len > 25, "maze path longer than straight")
	var c: Simulation.Creep = s._spawn_creep(-1, 0, "grunt")
	c.x = 25.5
	c.y = 2.5
	var guard := 0
	while int(s.base_hp[0]) == GameData.BASE_HP and guard < 3000:
		guard += 1
		s.step()
		s.drain_events()
	_check(int(s.base_hp[0]) == GameData.BASE_HP - 1, "creep navigates maze and leaks")
	_check(s.creeps[0].is_empty(), "leaked creep removed")
	_check(guard < 3000, "creep did not get stuck")
	# sell/free path
	var tw: Simulation.Tower = s.get_tower_at(0, 5, 1)
	s.try_sell_tower(tw.id)
	# still 4 wall rows block, path goes through row 1 now
	_check(s.lane_path_length(0) >= 25, "path still valid after selling one wall piece")
	for row in [2, 3, 4, 5]:
		var t2: Simulation.Tower = s.get_tower_at(0, 5, row)
		if t2 != null:
			s.try_sell_tower(t2.id)
	_check(s.lane_path_length(0) == 25, "path resets to 25 when wall gone")

func _test_preview_build() -> void:
	print("preview build")
	var s := _new_sim()
	s.gold[0] = 100
	var p: Dictionary = s.preview_build(0, 5, 1, "arrow")
	_check(bool(p["ok"]) and int(p["path_len"]) == 25, "preview ok path 25")
	_check(s.towers[0].is_empty() and int(s.gold[0]) == 100, "preview no side effects")
	_check(s.preview_build(0, 0, 2, "arrow")["reason"] == "no_build", "preview no_build")
	_check(s.preview_build(0, -1, 0, "arrow")["reason"] == "bounds", "preview bounds")
	s.gold[0] = 10
	_check(s.preview_build(0, 5, 1, "arrow")["reason"] == "gold", "preview gold")
	_check(bool(s.preview_build(0, 5, 1, "")["ok"]), "preview no type skips gold")
	s.gold[0] = 5000
	s.try_build_tower(0, 5, 1, "arrow")
	_check(s.preview_build(0, 5, 1, "arrow")["reason"] == "occupied", "preview occupied")
	for row in [1, 2, 3, 4, 5]:
		s.try_build_tower(0, 10, row, "arrow")
	_check(s.preview_build(0, 10, 0, "arrow")["reason"] == "would_block", "preview would_block")
	var c: Simulation.Creep = s._spawn_creep(-1, 0, "grunt")
	c.x = 7.5
	c.y = 1.5
	c.speed = 0.0
	_check(s.preview_build(0, 7, 1, "arrow")["reason"] == "creep", "preview creep")

func _test_upgrade_and_sell() -> void:
	print("upgrade and sell")
	var s := _new_sim()
	s.gold[0] = 1000
	_check(s.try_build_tower(0, 5, 1, "arrow") == "", "build arrow for upgrade")
	var tw: Simulation.Tower = s.get_tower_at(0, 5, 1)
	_check(tw != null and tw.level == 1, "level 1")
	_check(is_equal_approx(tw.max_hp, 160.0), "arrow hp 160")
	var id: int = tw.id
	_check(s.try_upgrade_tower(id) == "", "upgrade ok")
	_check(int(s.gold[0]) == 1000 - 40 - 72, "upgrade cost 72")
	_check(tw.level == 2, "level 2")
	_check(is_equal_approx(tw.max_hp, 240.0) and is_equal_approx(tw.hp, 240.0), "level 2 hp 240 full")
	_check(is_equal_approx(GameData.tower_damage("arrow", 2), 17.6), "level 2 damage x1.6")
	_check(is_equal_approx(GameData.tower_range("arrow", 2), 3.8), "level 2 range +0.3")
	_check(s.try_upgrade_tower(id) == "max_level", "max level guard")
	_check(s.try_sell_tower(id) == "sell_locked", "upgraded tower cannot be sold")
	_check(s.towers[0].size() == 1, "locked tower still there")
	# level up heals
	s.gold[0] = 500
	_check(s.try_build_tower(0, 7, 1, "arrow") == "", "build second arrow")
	var tw2: Simulation.Tower = s.get_tower_at(0, 7, 1)
	tw2.hp = 12.0
	_check(s.try_upgrade_tower(tw2.id) == "", "upgrade damaged tower")
	_check(is_equal_approx(tw2.hp, 240.0), "upgrade refills hp")
	# sell level 1 arrow at 50%
	s.gold[0] = 100
	_check(s.try_build_tower(0, 9, 1, "arrow") == "", "build cannon money holder")
	var tw3: Simulation.Tower = s.get_tower_at(0, 9, 1)
	var before: int = int(s.gold[0])
	_check(s.try_sell_tower(tw3.id) == "", "sell level 1 ok")
	_check(int(s.gold[0]) == before + 20, "sell refund 50% of arrow (20)")
	_check(s.get_tower_at(0, 9, 1) == null, "sold tower removed")
	_check(not s.occupied[0][s._idx(9, 1)], "sold cell freed")
	_check(s.try_sell_tower(99999) == "not_found", "sell missing not_found")
	# cannon refund rounding
	s.gold[0] = 200
	_check(s.try_build_tower(0, 11, 4, "cannon") == "", "build cannon")
	var cn: Simulation.Tower = s.get_tower_at(0, 11, 4)
	before = int(s.gold[0])
	s.try_sell_tower(cn.id)
	_check(int(s.gold[0]) == before + 37, "cannon refund floor(75*0.5)=37")

func _test_send_rules() -> void:
	print("send rules")
	var s := _new_sim()
	_check(s.try_send(0, "grunt") == "", "send grunt")
	_check(int(s.gold[0]) == 144, "grunt cost 6")
	_check(int(s.income[0]) == 13, "grunt +1 permanent income")
	_check(int(s.monsters_sent[0]) == 1, "sent stat")
	_check(s.creeps[1].size() == 1, "creep targets opponent lane")
	var c: Simulation.Creep = s.creeps[1][0]
	_check(c.owner_side == 0 and c.type_key == "grunt", "creep owner/type")
	_check(c.x > float(GameData.COLS), "creep spawns outside right portal")
	_check(absf(c.y - GameData.SPAWN_Y) <= 0.29, "spawn y jitter within lane")
	_check(_has_event(s.drain_events(), "send"), "send event")
	_check(s.try_send(0, "runner") == "", "send runner")
	_check(int(s.gold[0]) == 132 and int(s.income[0]) == 15, "runner cost12 +2")
	_check(s.try_send(0, "brute") == "", "send brute")
	_check(int(s.gold[0]) == 108 and int(s.income[0]) == 18, "brute cost24 +3")
	_check(s.try_send(0, "shade") == "", "send shade")
	_check(int(s.gold[0]) == 88 and int(s.income[0]) == 20, "shade cost20 +2")
	var shade: Simulation.Creep = s.creeps[1][s.creeps[1].size() - 1]
	_check(not shade.revealed, "shade starts unrevealed")
	_check(s.try_send(0, "ram") == "", "send ram")
	_check(int(s.gold[0]) == 43 and int(s.income[0]) == 24, "ram cost45 +4")
	_check(s.try_send(0, "dragon") == "not_found", "unknown unit not_found")
	s.gold[0] = 5
	_check(s.try_send(0, "grunt") == "gold", "insufficient gold send")
	_check(int(s.income[0]) == 24, "failed send keeps income")
	# AI side sends to lane 0
	s.gold[1] = 100
	_check(s.try_send(1, "grunt") == "", "AI side can send")
	_check(s.creeps[0].size() == 1 and s.creeps[0][0].owner_side == 1, "AI creep in lane 0")
	_check(int(s.income[1]) == 13 and int(s.gold[1]) == 94, "AI send economy")
	# game over guard
	s.game_over = true
	_check(s.try_send(0, "grunt") == "game_over", "send blocked after game over")

func _test_income_ticks() -> void:
	print("income ticks")
	var s := _new_sim()
	s.gold[0] = 100
	s.try_send(0, "grunt")
	_check(int(s.income[0]) == 13, "prepared income 13")
	s.drain_events()
	# advance to just before first income tick
	s.sim_time = GameData.INCOME_TICK - GameData.FIXED_DT
	s.step()
	var ev: Array = s.drain_events()
	_check(s.income_tick == 1, "first income tick")
	_check(int(s.gold[0]) == 94 + 13, "player income paid (13)")
	_check(int(s.gold[1]) == GameData.START_GOLD + GameData.BASE_INCOME, "AI income paid (12)")
	_check(int(s.total_income[0]) == 13 and int(s.total_income[1]) == 12, "total_income stats")
	_check(is_equal_approx(s.next_income_at, 40.0), "next tick at 40")
	_check(_count_events(ev, "income") == 2, "two income events")
	# next tick includes permanent income
	s.gold[0] = 200
	s.sim_time = 40.0 - GameData.FIXED_DT
	s.step()
	s.drain_events()
	_check(int(s.gold[0]) == 200 + 13, "second tick still pays 13")
	_check(int(s.income[0]) == 13, "income persists")
	_check(s.income_tick == 2, "second tick counted")
	_check(int(s.total_income[0]) == 26, "total income accumulates")

func _test_safe_wave() -> void:
	print("safe wave")
	var s := _new_sim()
	s.sim_time = GameData.SAFE_WAVE_INTERVAL - GameData.FIXED_DT
	s.step()
	var ev: Array = s.drain_events()
	_check(s.safe_wave_count == 1, "first safe wave at 45s")
	_check(_has_event(ev, "safe_wave"), "safe wave event")
	_check(s.creeps[0].size() == 2 and s.creeps[1].size() == 2, "2 grunts per lane")
	for lane in 2:
		for c in s.creeps[lane]:
			_check(c.owner_side == -1 and c.type_key == "grunt", "safe wave grunt owner -1")
			_check(is_equal_approx(c.bounty_scale, 0.5), "safe wave half bounty")
	_check(int(s.income[0]) == GameData.BASE_INCOME, "safe wave adds no income")
	_check(is_equal_approx(s.next_safe_wave_at, 90.0), "next safe wave at 90")
	# scaling at 180s (3 = 2 + floor(180/180))
	var s2 := _new_sim()
	s2.next_safe_wave_at = 180.0
	s2.sim_time = 180.0 - GameData.FIXED_DT
	s2.step()
	_check(s2.safe_wave_count == 1, "wave at 180 counted")
	_check(s2.creeps[0].size() == 3 and s2.creeps[1].size() == 3, "3 grunts per lane at 180s")
	# catch-up while loop
	var s3 := _new_sim()
	s3.sim_time = 90.0
	s3.step()
	_check(s3.safe_wave_count == 2, "while loop catches up safe waves")
	# safe wave bounty is half (2 gold per grunt)
	var s4 := _new_sim()
	s4.gold[0] = 500
	s4.try_build_tower(0, 5, 1, "arrow")
	var wv: Simulation.Creep = s4._spawn_creep(-1, 0, "grunt", 0.5)
	wv.x = 5.5
	wv.y = 2.5
	wv.speed = 0.0
	wv.hp = 1.0
	var g0: int = int(s4.gold[0])
	s4.step()
	_check(int(s4.gold[0]) == g0 + 2, "safe wave grunt bounty 2")
	_check(wv != null, "safe wave creep reference valid")

func _test_armor_and_targeting() -> void:
	print("armor and targeting")
	var s := _new_sim()
	s.gold[0] = 500
	s.try_build_tower(0, 5, 1, "arrow")
	var brute: Simulation.Creep = s._spawn_creep(-1, 0, "brute")
	brute.x = 5.5
	brute.y = 2.5
	brute.speed = 0.0
	s.step()
	var ev: Array = s.drain_events()
	_check(_has_event(ev, "shot"), "arrow fired")
	_check(is_equal_approx(brute.hp, 200.0 - (11.0 - 3.0)), "armor reduces 11 to 8")
	var tw: Simulation.Tower = s.towers[0][0]
	s._hit_creep(tw, brute, 2.0)
	_check(is_equal_approx(brute.hp, 200.0 - 8.0 - 1.0), "damage floors at 1")
	# first targeting picks creep closest to exit via flow field
	var s2 := _new_sim()
	s2.gold[0] = 500
	s2.try_build_tower(0, 5, 1, "arrow")
	var far: Simulation.Creep = s2._spawn_creep(-1, 0, "grunt")
	far.x = 7.5
	far.y = 2.5
	far.speed = 0.0
	var near: Simulation.Creep = s2._spawn_creep(-1, 0, "grunt")
	near.x = 4.5
	near.y = 2.4
	near.speed = 0.0
	s2.step()
	var ev2: Array = s2.drain_events()
	var shot_x := -1.0
	for e in ev2:
		if e["type"] == "shot":
			shot_x = float(e["x"])
	_check(is_equal_approx(shot_x, 4.5), "arrow targets first (closer to exit)")
	_check(is_equal_approx(far.hp, 45.0), "far creep untouched")
	_check(is_equal_approx(near.hp, 34.0), "near creep took 11")

func _test_cannon_splash() -> void:
	print("cannon splash")
	var s := _new_sim()
	s.gold[0] = 500
	s.try_build_tower(0, 5, 1, "cannon")
	var a: Simulation.Creep = s._spawn_creep(-1, 0, "grunt")
	a.x = 5.5
	a.y = 2.5
	a.speed = 0.0
	var b: Simulation.Creep = s._spawn_creep(-1, 0, "brute")
	b.x = 6.1
	b.y = 2.5
	b.speed = 0.0
	var c: Simulation.Creep = s._spawn_creep(-1, 0, "grunt")
	c.x = 8.0
	c.y = 2.5
	c.speed = 0.0
	var hidden: Simulation.Creep = s._spawn_creep(-1, 0, "shade")
	hidden.x = 5.7
	hidden.y = 2.5
	hidden.speed = 0.0
	s.step()
	var ev: Array = s.drain_events()
	var shots: Array = []
	for e in ev:
		if e["type"] == "shot":
			shots.append(e)
	_check(shots.size() == 1, "cannon fired once")
	if shots.size() == 1:
		_check(is_equal_approx(float(shots[0]["x"]), 5.5), "cluster target picked densest group")
	_check(is_equal_approx(a.hp, 45.0 - 30.0), "splash hits primary grunt 30")
	_check(is_equal_approx(b.hp, 200.0 - (30.0 - 3.0)), "splash hits brute with armor (27)")
	_check(is_equal_approx(c.hp, 45.0), "far grunt outside splash untouched")
	_check(is_equal_approx(hidden.hp, 70.0), "hidden shade immune to splash")
	_check(s.towers[0][0].cooldown > 0.0, "cannon cooldown set")

func _test_frost_slow() -> void:
	print("frost slow")
	var s := _new_sim()
	s.gold[0] = 500
	s.try_build_tower(0, 5, 1, "frost")
	var g: Simulation.Creep = s._spawn_creep(-1, 0, "grunt")
	g.x = 5.5
	g.y = 2.5
	s.step()
	s.drain_events()
	_check(is_equal_approx(g.hp, 45.0 - 6.0), "frost damage 6")
	_check(is_equal_approx(g.slow_pct, 0.4), "slow 40%")
	_check(g.slow_until > s.sim_time, "slow duration active")
	var x_before: float = g.x
	s.step()
	s.drain_events()
	var moved_slowed: float = x_before - g.x
	_check(absf(moved_slowed - 1.4 * 0.6 * GameData.FIXED_DT) < 0.002, "slowed movement speed 60%")
	_check(moved_slowed < 1.4 * GameData.FIXED_DT, "slowed slower than normal")
	# after slow expires speed returns (keep tower out of range by moving creep)
	g.slow_until = s.sim_time
	s.towers[0].clear()
	s.occupied[0][s._idx(5, 1)] = false
	s._recompute_flow(0)
	var x2: float = g.x
	s.step()
	s.drain_events()
	var moved_normal: float = x2 - g.x
	_check(absf(moved_normal - 1.4 * GameData.FIXED_DT) < 0.002, "normal speed after slow expires")

func _test_invisible_and_watcher() -> void:
	print("invisible and watcher")
	var s := _new_sim()
	s.gold[0] = 500
	s.try_build_tower(0, 5, 1, "arrow")
	var sh: Simulation.Creep = s._spawn_creep(-1, 0, "shade")
	sh.x = 5.5
	sh.y = 2.5
	sh.speed = 0.0
	_check(not sh.revealed, "shade hidden")
	_step_seconds(s, 2.0)
	_check(is_equal_approx(sh.hp, 70.0), "arrow cannot hit hidden shade")
	_check(int(s.kills[0]) == 0, "no kill on hidden shade")
	# watcher reveals within 3 tiles
	s.gold[0] = 500
	_check(s.try_build_tower(0, 5, 4, "watcher") == "", "build watcher")
	s.step()
	var ev: Array = s.drain_events()
	_check(sh.revealed, "watcher reveals shade")
	_check(sh.hp < 70.0, "revealed shade takes damage")
	_check(_has_event(ev, "shot"), "shot at revealed shade")
	# reveal is permanent after leaving range (same as line-TD reference)
	sh.x = 20.5
	sh.y = 4.5
	s.step()
	s.drain_events()
	_check(sh.revealed, "revealed stays revealed")
	# watcher detect radius: 3 tiles
	var s2 := _new_sim()
	s2.gold[0] = 500
	s2.try_build_tower(0, 5, 4, "watcher")
	var far_sh: Simulation.Creep = s2._spawn_creep(-1, 0, "shade")
	far_sh.x = 8.5
	far_sh.y = 2.5
	far_sh.speed = 0.0
	s2.step()
	s2.drain_events()
	_check(not far_sh.revealed, "shade outside 3 tiles not revealed")
	_check(is_equal_approx(far_sh.hp, 70.0), "watcher cannot hit unrevealed shade")

func _test_ram_siege() -> void:
	print("ram siege")
	var s := _new_sim()
	s.gold[0] = 500
	s.try_build_tower(0, 5, 1, "arrow")
	var ram: Simulation.Creep = s._spawn_creep(-1, 0, "ram")
	ram.x = 5.5
	ram.y = 2.5
	s.step()
	var ev: Array = s.drain_events()
	var tw: Simulation.Tower = s.get_tower_at(0, 5, 1)
	_check(tw != null, "tower exists")
	_check(tw != null and is_equal_approx(tw.hp, 160.0 - GameData.SIEGE_DAMAGE), "ram hits tower 15")
	_check(_has_event(ev, "siege_hit"), "siege_hit event")
	_check(is_equal_approx(ram.x, 5.5), "ram stops while attacking tower")
	_check(ram.target_tower_id == tw.id, "ram targets tower")
	_check(ram.hp < 320.0, "tower shoots ram")
	# about 11 seconds to destroy arrow tower (160 / 15)
	var destroyed := false
	for _i in 360:
		s.step()
		for e in s.drain_events():
			if e["type"] == "tower_destroyed":
				destroyed = true
	_check(s.towers[0].is_empty(), "ram destroyed tower")
	_check(not s.occupied[0][s._idx(5, 1)], "destroyed tower frees cell")
	_check(destroyed, "tower_destroyed event")
	_check(ram.alive, "ram survives arrow tower")
	var x0: float = ram.x
	_step_seconds(s, 1.0)
	_check(ram.x < x0, "ram resumes moving after tower destroyed")
	# can rebuild on freed cell once ram has moved off it
	_step_seconds(s, 1.0)
	s.gold[0] = 500
	_check(s.try_build_tower(0, 5, 1, "arrow") == "", "cell reusable after tower destroyed")
	# ram out of 1.5 range does not attack
	var s2 := _new_sim()
	s2.gold[0] = 500
	s2.try_build_tower(0, 5, 1, "arrow")
	var ram2: Simulation.Creep = s2._spawn_creep(-1, 0, "ram")
	ram2.x = 8.5
	ram2.y = 2.5
	ram2.speed = 0.0
	s2.step()
	s2.drain_events()
	var tw2: Simulation.Tower = s2.get_tower_at(0, 5, 1)
	_check(tw2 != null and is_equal_approx(tw2.hp, 160.0), "ram out of reach does not hit")

func _test_leak_and_base_win() -> void:
	print("leak and base win")
	var s := _new_sim()
	var c: Simulation.Creep = s._spawn_creep(-1, 0, "grunt")
	c.x = 0.05
	c.y = 2.5
	var guard := 0
	while int(s.base_hp[0]) == GameData.BASE_HP and guard < 120:
		guard += 1
		s.step()
	var ev: Array = s.drain_events()
	_check(int(s.base_hp[0]) == 59, "grunt leak costs 1 hp")
	_check(int(s.leaks_taken[0]) == 1, "leak stat")
	_check(not c.alive, "leaked creep marked dead")
	_check(s.creeps[0].is_empty(), "leaked creep removed from lane")
	_check(_has_event(ev, "leak"), "leak event")
	# ram leak 3
	var s2 := _new_sim()
	var ram: Simulation.Creep = s2._spawn_creep(-1, 0, "ram")
	ram.x = 0.05
	ram.y = 2.5
	guard = 0
	while int(s2.base_hp[0]) == GameData.BASE_HP and guard < 200:
		guard += 1
		s2.step()
	_check(int(s2.base_hp[0]) == GameData.BASE_HP - 3, "ram leak costs 3 hp")
	# player base destroyed -> AI wins
	var s3 := _new_sim()
	s3.base_hp[0] = 1
	var lc: Simulation.Creep = s3._spawn_creep(-1, 0, "grunt")
	lc.x = 0.05
	lc.y = 2.5
	guard = 0
	while not s3.game_over and guard < 120:
		guard += 1
		s3.step()
	var ev3: Array = s3.drain_events()
	_check(s3.game_over, "game over on base destruction")
	_check(s3.winner == 1, "AI wins when player base dies")
	_check(s3.win_reason == "base", "reason base")
	_check(_count_events(ev3, "game_over") == 1, "one game_over event")
	var t0: float = s3.sim_time
	s3.step()
	_check(is_equal_approx(s3.sim_time, t0), "step no-op after game over")
	_check(s3.try_build_tower(0, 5, 1, "arrow") == "game_over", "commands blocked after game over")
	# AI base destroyed -> player wins
	var s4 := _new_sim()
	s4.base_hp[1] = 1
	var lc2: Simulation.Creep = s4._spawn_creep(-1, 1, "grunt")
	lc2.x = 0.05
	lc2.y = 2.5
	guard = 0
	while not s4.game_over and guard < 120:
		guard += 1
		s4.step()
	_check(s4.game_over and s4.winner == 0, "player wins when AI base dies")
	# simultaneous base break uses kills tiebreak
	var s5 := _new_sim()
	s5.base_hp = [1, 1]
	s5.kills = [2, 1]
	for lane in 2:
		var lc3: Simulation.Creep = s5._spawn_creep(-1, lane, "grunt")
		lc3.x = 0.05
		lc3.y = 2.5
	guard = 0
	while not s5.game_over and guard < 120:
		guard += 1
		s5.step()
	_check(s5.game_over and s5.win_reason == "base", "simultaneous base end")
	_check(s5.winner == 0, "simultaneous base kills tiebreak -> player")

func _test_timeout_tiebreaks() -> void:
	print("timeout tiebreaks")
	var cases := [
		{"hp": [50, 40], "kills": [0, 0], "income": [12, 12], "winner": 0, "name": "hp higher wins P"},
		{"hp": [40, 50], "kills": [9, 0], "income": [99, 12], "winner": 1, "name": "hp higher wins AI"},
		{"hp": [50, 50], "kills": [3, 2], "income": [12, 12], "winner": 0, "name": "kills tiebreak P"},
		{"hp": [50, 50], "kills": [2, 3], "income": [99, 12], "winner": 1, "name": "kills tiebreak AI"},
		{"hp": [50, 50], "kills": [2, 2], "income": [13, 12], "winner": 0, "name": "income tiebreak P"},
		{"hp": [50, 50], "kills": [2, 2], "income": [12, 13], "winner": 1, "name": "income tiebreak AI"},
		{"hp": [50, 50], "kills": [2, 2], "income": [12, 12], "winner": -1, "name": "full tie draw"},
	]
	for c in cases:
		var s := _new_sim()
		s.sim_time = GameData.MATCH_TIME - GameData.FIXED_DT
		s.base_hp = [c["hp"][0], c["hp"][1]]
		s.kills = [c["kills"][0], c["kills"][1]]
		s.income = [c["income"][0], c["income"][1]]
		s.step()
		var ev: Array = s.drain_events()
		_check(s.game_over, "%s: game over" % c["name"])
		_check(s.win_reason == "timeout", "%s: reason timeout" % c["name"])
		_check(s.winner == int(c["winner"]), "%s: winner %d" % [c["name"], int(c["winner"])])
		_check(_has_event(ev, "game_over"), "%s: game_over event" % c["name"])
		_check(is_equal_approx(s.sim_time, GameData.MATCH_TIME), "%s: sim time 720" % c["name"])

func _test_ai_policies() -> void:
	print("ai policies")
	# easy: scatter, max 4 towers, no watcher, sends immediately
	var e := Simulation.new()
	e.new_game("easy", 7, "", true)
	_step_seconds(e, 5.0)
	var scatter: Array = GameData.template_cells("scatter")
	_check(e.towers[1].size() > 0 and e.towers[1].size() <= 4, "easy tower count <= 4")
	for tw in e.towers[1]:
		_check(scatter.has(Vector2i(tw.col, tw.row)), "easy tower on scatter template")
		_check(tw.type_key != "watcher", "easy never builds watcher")
		_check(tw.type_key != "cannon", "easy opening towers are arrows")
	_check(int(e.monsters_sent[1]) > 0, "easy sends early")
	var easy_types := {}
	var guard := 0
	while e.sim_time < 120.0 and not e.game_over and guard < 5000:
		guard += 1
		e.step()
		for ev in e.drain_events():
			if ev["type"] == "send" and int(ev["side"]) == 1:
				easy_types[String(ev["unit_type"])] = true
	_check(easy_types.has("grunt") and easy_types.size() == 1, "easy only sends grunts")
	_check(e.towers[1].size() <= 4, "easy stays at tower cap 4")

	# normal: natural opening, burst window, s_fold maze
	var n := Simulation.new()
	n.new_game("normal", 11, "", true)
	_step_seconds(n, 125.0)
	_check(n.towers[1].size() >= 4, "normal built opening towers")
	_check(int(n.monsters_sent[1]) > 0, "normal started sending by 125s")
	_check(n.creeps[0].size() > 0, "normal sent creeps into lane 0")
	var fold: Array = GameData.template_cells("s_fold")
	for tw in n.towers[1]:
		_check(fold.has(Vector2i(tw.col, tw.row)), "normal tower on s_fold template")
	_check(n.lane_path_length(1) > 25, "normal maze lengthens path")

	# normal: early watcher when income_tick >= 2 and budget allows
	var nw := Simulation.new()
	nw.new_game("normal", 3, "", true)
	_step_seconds(nw, 0.05)
	nw.gold[1] = 500
	nw.income_tick = 2
	_step_seconds(nw, 2.1)
	var watchers := 0
	for tw in nw.towers[1]:
		if tw.type_key == "watcher":
			watchers += 1
	_check(watchers == 1, "normal builds early watcher after income_tick 2")
	_check(nw.towers[1].size() == 5, "normal fills tower target with early watcher")
	_check(nw.lane_path_length(1) > 25, "normal watcher maze lengthens path")
	_step_seconds(nw, 2.0)
	watchers = 0
	for tw in nw.towers[1]:
		if tw.type_key == "watcher":
			watchers += 1
	_check(watchers == 1, "normal never builds duplicate watcher")

	# normal: early watcher when it sees an invisible creep
	var ni := Simulation.new()
	ni.new_game("normal", 3, "", true)
	_step_seconds(ni, 0.05)
	ni.gold[1] = 500
	var inv: Simulation.Creep = ni._spawn_creep(0, 1, "shade")
	inv.x = 24.5
	inv.y = 2.5
	_step_seconds(ni, 2.05)
	var saw_watcher := false
	for tw in ni.towers[1]:
		if tw.type_key == "watcher":
			saw_watcher = true
	_check(saw_watcher, "normal reacts to unseen shade with watcher")

	# normal: burst only inside window, runner pick after income 40
	var nb := Simulation.new()
	nb.new_game("normal", 9, "", true)
	_step_seconds(nb, 0.05)
	nb.gold[1] = 500
	_step_seconds(nb, 2.05)  # bot tick ~2.03 builds up to 5 towers incl watcher
	_check(nb.towers[1].size() >= 5, "normal reaches min towers with gold")
	# outside burst window (t ~ 4) - should not send
	var pre_sent: int = int(nb.monsters_sent[1])
	_step_seconds(nb, 4.0)
	_check(int(nb.monsters_sent[1]) == pre_sent, "normal waits for burst window")
	nb.income[1] = 20
	nb.gold[1] = 80
	var grunt_sent := 0
	var runner_sent := 0
	# step through t ~ 8..20 covering burst window 16..20
	guard = 0
	while nb.sim_time < 20.2 and not nb.game_over and guard < 1000:
		guard += 1
		nb.step()
		for ev in nb.drain_events():
			if ev["type"] == "send" and int(ev["side"]) == 1:
				if ev["unit_type"] == "grunt":
					grunt_sent += 1
				elif ev["unit_type"] == "runner":
					runner_sent += 1
	_check(grunt_sent > 3, "normal bursts grunts with income below 40 (%d)" % grunt_sent)
	_check(runner_sent == 0, "normal does not send runners below income 40")
	nb.income[1] = 50
	nb.gold[1] = 500
	grunt_sent = 0
	runner_sent = 0
	guard = 0
	while nb.sim_time < 40.2 and not nb.game_over and guard < 1200:
		guard += 1
		nb.step()
		for ev in nb.drain_events():
			if ev["type"] == "send" and int(ev["side"]) == 1:
				if ev["unit_type"] == "grunt":
					grunt_sent += 1
				elif ev["unit_type"] == "runner":
					runner_sent += 1
	_check(runner_sent > 5, "normal sends runners at income >= 40 (%d)" % runner_sent)

	# hard: controlled mid-game check of mixed units, watcher and template
	var h := Simulation.new()
	h.new_game("hard", 5, "", true)
	_step_seconds(h, 0.05)
	h.gold[1] = 3000
	h.income[1] = 35
	_step_seconds(h, 2.05)
	_check(h.towers[1].size() == 7, "hard fills opening target 7")
	var hard_types_seen := {}
	var tower_types := {}
	for tw in h.towers[1]:
		tower_types[tw.type_key] = int(tower_types.get(tw.type_key, 0)) + 1
		_check(fold.has(Vector2i(tw.col, tw.row)), "hard tower on s_fold template")
	_check(tower_types.has("watcher"), "hard builds watcher")
	_check(tower_types.has("cannon"), "hard builds cannon")
	_check(h.lane_path_length(1) > 25, "hard maze lengthens path")
	h.gold[1] = 3000
	guard = 0
	while h.sim_time < 19.5 and not h.game_over and guard < 1000:
		guard += 1
		h.step()
		for ev in h.drain_events():
			if ev["type"] == "send" and int(ev["side"]) == 1:
				hard_types_seen[String(ev["unit_type"])] = true
	_check(hard_types_seen.size() == 5, "hard sends all 5 unit types (%d)" % hard_types_seen.size())
	_check(int(h.monsters_sent[1]) >= 20, "hard sends a sizeable burst")
	# hard mirror sandbox 240s: never exceeds cap
	var hc := Simulation.new()
	hc.new_game("hard", 5, "", true)
	guard = 0
	while hc.sim_time < 240.0 and not hc.game_over and guard < 20000:
		guard += 1
		hc.step()
		if guard % 30 == 0:
			hc.drain_events()
	_check(not hc.game_over, "hard AI sandbox survives 240s")
	_check(hc.towers[1].size() <= 18, "hard respects 18 tower cap")

func _snapshot(s: Simulation) -> Dictionary:
	var tw_data: Array = [[], []]
	for side in 2:
		for tw in s.towers[side]:
			tw_data[side].append([tw.id, tw.type_key, tw.col, tw.row, tw.level, snappedf(tw.hp, 0.001)])
	var cr_data: Array = [[], []]
	for lane in 2:
		for c in s.creeps[lane]:
			cr_data[lane].append([c.id, c.owner_side, c.type_key, snappedf(c.x, 0.0001), snappedf(c.y, 0.0001), snappedf(c.hp, 0.001), c.alive, c.revealed])
	return {
		"t": snappedf(s.sim_time, 0.0001),
		"gold": s.gold.duplicate(),
		"income": s.income.duplicate(),
		"hp": s.base_hp.duplicate(),
		"kills": s.kills.duplicate(),
		"sent": s.monsters_sent.duplicate(),
		"leaks": s.leaks_taken.duplicate(),
		"total_income": s.total_income.duplicate(),
		"towers": tw_data,
		"creeps": cr_data,
		"path": [s.lane_path_length(0), s.lane_path_length(1)],
		"next_income": snappedf(s.next_income_at, 0.0001),
		"income_tick": s.income_tick,
		"safe_wave": s.safe_wave_count,
	}

func _test_determinism() -> void:
	print("determinism")
	var a := Simulation.new()
	a.new_game("normal", 42, "normal", true)
	var b := Simulation.new()
	b.new_game("normal", 42, "normal", true)
	var guard := 0
	while a.sim_time < 130.0 and not a.game_over and guard < 8000:
		guard += 1
		a.step()
		b.step()
		a.drain_events()
		b.drain_events()
	_check(not a.game_over, "determinism run alive at 130s")
	_check(int(a.towers[0].size()) > 0 and int(a.monsters_sent[0]) > 0, "determinism run has activity")
	var snap_a: Dictionary = _snapshot(a)
	var snap_b: Dictionary = _snapshot(b)
	_check(snap_a["t"] == snap_b["t"], "same sim time")
	_check(snap_a["gold"] == snap_b["gold"], "same gold")
	_check(snap_a["income"] == snap_b["income"], "same income")
	_check(snap_a["hp"] == snap_b["hp"], "same base hp")
	_check(snap_a["kills"] == snap_b["kills"], "same kills")
	_check(snap_a["towers"] == snap_b["towers"], "same towers")
	_check(snap_a["creeps"] == snap_b["creeps"], "same creeps")
	_check(snap_a["path"] == snap_b["path"], "same path lengths")
	# different seed still deterministic for its own seed
	var c := Simulation.new()
	c.new_game("normal", 42, "normal", true)
	var d := Simulation.new()
	d.new_game("normal", 42, "normal", true)
	for _i in 300:
		c.step()
		d.step()
	_check(_snapshot(c) == _snapshot(d), "event drain does not affect determinism")

func _test_full_match_autoplay() -> void:
	print("full match autoplay")
	var configs := [
		{"pb": "normal", "diff": "easy", "seed": 108, "expect_winner": 0, "expect_reason": "base"},
		{"pb": "normal", "diff": "normal", "seed": 108, "expect_winner": 0, "expect_reason": "base"},
		{"pb": "normal", "diff": "hard", "seed": 108, "expect_winner": 1, "expect_reason": "base"},
	]
	for cfg in configs:
		var s := Simulation.new()
		s.new_game(String(cfg["diff"]), int(cfg["seed"]), String(cfg["pb"]), true)
		var guard := 0
		while not s.game_over and guard < 25000:
			guard += 1
			s.step()
			if guard % 30 == 0:
				s.drain_events()
		_check(s.game_over, "%s match finished" % cfg["diff"])
		_check(s.sim_time <= GameData.MATCH_TIME + 0.001, "%s match within 12 min (%.1fs)" % [cfg["diff"], s.sim_time])
		_check(s.win_reason == String(cfg["expect_reason"]), "%s reason %s (got %s)" % [cfg["diff"], cfg["expect_reason"], s.win_reason])
		_check(s.winner == int(cfg["expect_winner"]), "%s expected winner %d (got %d)" % [cfg["diff"], int(cfg["expect_winner"]), s.winner])
		if String(cfg["diff"]) != "easy":
			_check(s.lane_path_length(1) > 25, "%s AI maze built (path %d)" % [cfg["diff"], s.lane_path_length(1)])
		else:
			_check(s.lane_path_length(1) >= 25, "%s easy path valid" % cfg["diff"])
		_check(int(s.total_income[0]) > 0 and int(s.total_income[1]) > 0, "%s income ticked" % cfg["diff"])
		_check(int(s.kills[0]) > 0 and int(s.kills[1]) > 0, "%s both sides killed" % cfg["diff"])
		_check(int(s.monsters_sent[1]) > 0, "%s AI sent monsters" % cfg["diff"])
		if String(cfg["diff"]) == "easy":
			_check(int(s.towers_built[1]) >= 3, "%s AI built towers" % cfg["diff"])
		else:
			_check(int(s.towers_built[1]) >= 4, "%s AI built towers" % cfg["diff"])
		print("    %s: %.1fs winner=%d reason=%s hp=%d/%d" % [
			cfg["diff"], s.sim_time, s.winner, s.win_reason,
			int(s.base_hp[0]), int(s.base_hp[1])
		])
