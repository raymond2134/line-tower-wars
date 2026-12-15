extends SceneTree

## Headless 邏輯測試：godot --headless --path . --script res://tests/test_sim.gd

var failures: int = 0
var checks: int = 0


func _initialize() -> void:
	_test_initial_state()
	_test_build_rules()
	_test_upgrade_and_sell()
	_test_send_rules()
	_test_leak_and_wave_end()
	_test_tower_kill_and_bounty()
	_test_cannon_splash()
	_test_frost_slow()
	_test_base_win()
	_test_timeout_tiebreaks()
	_test_ai_opens()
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


func _new_sim(diff: String = "normal") -> Simulation:
	var s := Simulation.new()
	s.new_game(diff)
	return s


func _clear_towers(s: Simulation, lane: int) -> void:
	for t in s.towers[lane]:
		s.occupied.erase(s._cell_key(lane, t.col, t.row))
	s.towers[lane] = []


func _clear_queued(s: Simulation, side: int) -> void:
	s.queued_sends[side] = {}


func _test_initial_state() -> void:
	print("initial state")
	var s := _new_sim("normal")
	_check(s.gold[0] == GameData.START_GOLD, "player start gold")
	_check(int(s.gold[1]) <= int(GameData.DIFFICULTIES["normal"]["ai_start_gold"]), "AI spends from start gold")
	_check(int(s.gold[1]) >= 0, "AI start gold non-negative")
	_check(s.ai_send_fund + s.ai_defense_fund == int(s.gold[1]), "AI funds track gold")
	_check(s.base_hp[0] == GameData.BASE_HP and s.base_hp[1] == GameData.BASE_HP, "base hp")
	_check(s.phase == "prep", "starts in prep")
	_check(is_equal_approx(s.prep_time_left, GameData.PREP_TIME), "prep timer")
	_check(is_equal_approx(s.match_time_left, GameData.MATCH_TIME), "match timer 12 min")
	_check(s.wave == 1, "wave 1")
	_check(not s.game_over, "not game over")
	var ev_kinds: Array = []
	for ev in s.events:
		ev_kinds.append(str(ev["kind"]))
	_check(ev_kinds.has("wave_start"), "wave_start event emitted")


func _test_build_rules() -> void:
	print("build rules")
	var s := _new_sim("normal")
	_check(s.try_build_tower(0, 5, 1, "arrow") == "", "build arrow on valid cell")
	_check(s.gold[0] == 50, "gold deducted for arrow")
	_check(s.get_tower_at(0, 5, 1) != null, "tower registered at cell")
	_check(s.try_build_tower(0, 5, 1, "arrow") != "", "cannot build on occupied cell")
	_check(s.try_build_tower(0, 5, 2, "arrow") != "", "cannot build on path row")
	_check(s.try_build_tower(1, 5, 1, "arrow") != "", "cannot build on opponent lane")
	_check(s.try_build_tower(0, -1, 1, "arrow") != "", "cannot build out of bounds col")
	_check(s.try_build_tower(0, 5, 4, "arrow") != "", "cannot build out of bounds row")
	_check(s.try_build_tower(0, 6, 1, "laser") != "", "invalid tower type rejected")
	_check(s.gold[0] == 50, "failed builds do not cost gold")
	_check(s.try_build_tower(0, 6, 1, "cannon") != "", "insufficient gold rejected")
	s.gold[0] = 1000
	_check(s.try_build_tower(0, 6, 1, "cannon") == "", "cannon build succeeds")
	_check(s.gold[0] == 920, "cannon costs 80")
	_check(s.try_build_tower(0, 0, 0, "frost") == "", "frost build on row 0 succeeds")
	_check(s.try_build_tower(0, 23, 3, "arrow") == "", "build on far corner succeeds")


func _test_upgrade_and_sell() -> void:
	print("upgrade and sell")
	var s := _new_sim("normal")
	s.gold[0] = 1000
	s.try_build_tower(0, 5, 1, "arrow")
	var t: Simulation.Tower = s.get_tower_at(0, 5, 1)
	_check(t != null and t.level == 1, "tower starts level 1")
	_check(is_equal_approx(GameData.tower_damage("arrow", 1), 15.0), "level 1 damage")
	_check(GameData.tower_upgrade_cost("arrow", 1) == 75, "upgrade cost lvl1->2")
	_check(s.try_upgrade_tower(t.id) == "", "upgrade to level 2")
	_check(t.level == 2 and s.gold[0] == 875, "level 2 and gold deducted")
	_check(is_equal_approx(GameData.tower_damage("arrow", 2), 15.0 * 1.6), "level 2 damage scaling")
	_check(GameData.tower_upgrade_cost("arrow", 2) == 150, "upgrade cost lvl2->3")
	_check(s.try_upgrade_tower(t.id) == "", "upgrade to level 3")
	_check(t.level == 3 and s.gold[0] == 725, "level 3 and gold deducted")
	_check(s.try_upgrade_tower(t.id) != "", "cannot upgrade past max level")
	_check(t.invested == 50 + 75 + 150, "invested tracks total spent")
	var expected_refund: int = int(round(float(t.invested) * 0.7))
	_check(s.tower_sell_value(t) == expected_refund, "sell value preview")
	_check(s.try_sell_tower(t.id) == "", "sell tower")
	_check(s.gold[0] == 725 + expected_refund, "sell refund added")
	_check(s.get_tower_at(0, 5, 1) == null, "cell freed after sell")
	_check(s.try_build_tower(0, 5, 1, "arrow") == "", "can rebuild on freed cell")
	_check(s.try_upgrade_tower(99999) != "", "upgrade missing tower rejected")
	_check(s.try_sell_tower(99999) != "", "sell missing tower rejected")


func _test_send_rules() -> void:
	print("send rules")
	var s := _new_sim("normal")
	_check(s.try_queue_send(Simulation.SIDE_PLAYER, "runner") == "", "queue runner in prep")
	_check(s.player_queued_count("runner") == 1, "queued count 1")
	_check(s.gold[0] == 80, "send cost deducted")
	for _i in range(4):
		s.try_queue_send(Simulation.SIDE_PLAYER, "runner")
	_check(s.player_queued_count("runner") == 5, "queued 5 runners")
	_check(s.try_queue_send(Simulation.SIDE_PLAYER, "runner") != "", "6th same-type send rejected")
	_check(s.gold[0] == 0, "gold spent on 5 runners")
	_check(s.try_queue_send(Simulation.SIDE_PLAYER, "swarm") != "", "cannot send without gold")
	s.gold[0] = 100
	_check(s.try_queue_send(Simulation.SIDE_PLAYER, "swarm") == "", "queue swarm allowed separately")
	_check(s.try_queue_send(Simulation.SIDE_PLAYER, "bogus") != "", "invalid unit rejected")
	s.start_combat_now()
	_check(s.phase == "combat", "start_combat_now enters combat")
	_check(s.try_queue_send(Simulation.SIDE_PLAYER, "runner") != "", "cannot send during combat")
	_check(s.player_queued_count("runner") == 0, "queue cleared on combat start")
	var runner_spawns: int = 0
	var swarm_spawns: int = 0
	for p in s.pending_spawns:
		if int(p["side"]) != Simulation.SIDE_PLAYER:
			continue
		if str(p["type_key"]) == "runner":
			runner_spawns += 1
		elif str(p["type_key"]) == "swarm":
			swarm_spawns += 1
	_check(runner_spawns == 5, "5 runner spawns pending for player")
	_check(swarm_spawns == 5, "1 swarm send -> 5 swarm spawns for player")
	_check(s.try_queue_send(Simulation.SIDE_AI, "runner") != "", "AI also blocked during combat")
	s.start_combat_now()
	_check(s.phase == "combat", "start_combat_now is a no-op in combat")


func _test_leak_and_wave_end() -> void:
	print("leak and wave end")
	var s := _new_sim("normal")
	_clear_towers(s, 1)
	_clear_queued(s, Simulation.SIDE_AI)
	s.gold[0] = 1000
	s.try_queue_send(Simulation.SIDE_PLAYER, "runner")
	s.start_combat_now()
	var start_gold: int = int(s.gold[0])
	var start_hp_ai: int = int(s.base_hp[1])
	var guard := 0
	while s.wave == 1 and guard < 30 * 30:
		s.tick(1.0 / 30.0)
		guard += 1
	_check(s.wave == 2, "wave advances after combat")
	_check(s.base_hp[1] == start_hp_ai - 1, "leaked runner deals 1 damage to AI base")
	_check(s.base_hp[0] == GameData.BASE_HP, "player base untouched")
	_check(s.gold[0] == start_gold + GameData.WAVE_INCOME, "wave income added (no kills, no bounty)")
	_check(s.phase == "prep", "back to prep after wave")
	_check(s.prep_time_left > 0.0, "prep timer reset")
	_check(is_equal_approx(s.prep_time_left, GameData.PREP_TIME), "prep timer full")


func _test_tower_kill_and_bounty() -> void:
	print("tower kill and bounty")
	var s := _new_sim("normal")
	s.gold[0] = 1000
	s.gold[1] = 1000
	_clear_queued(s, Simulation.SIDE_AI)
	s.try_build_tower(0, 17, 1, "arrow")
	s.try_build_tower(0, 19, 3, "arrow")
	_check(s.try_queue_send(Simulation.SIDE_AI, "runner") == "", "AI queues runner for tower test")
	s.start_combat_now()
	var start_gold: int = int(s.gold[0])
	var guard := 0
	while s.wave == 1 and guard < 30 * 30:
		s.tick(1.0 / 30.0)
		guard += 1
	_check(s.kills[0] == 1, "player towers killed the AI runner (kills=%d)" % int(s.kills[0]))
	_check(s.base_hp[0] == GameData.BASE_HP, "no leak")
	_check(s.gold[0] == start_gold + GameData.UNITS["runner"]["bounty"] + GameData.WAVE_INCOME, "bounty and income paid")
	# 單座箭塔都應該殺到一隻快兵
	var solo := _new_sim("normal")
	solo.gold[0] = 1000
	solo.gold[1] = 1000
	_clear_queued(solo, Simulation.SIDE_AI)
	solo.try_build_tower(0, 16, 1, "arrow")
	solo.try_queue_send(Simulation.SIDE_AI, "runner")
	solo.start_combat_now()
	guard = 0
	while solo.wave == 1 and guard < 30 * 30:
		solo.tick(1.0 / 30.0)
		guard += 1
	_check(solo.kills[0] == 1, "single arrow tower kills one runner")
	var saw_shot := false
	for ev in s.events:
		if str(ev["kind"]) == "shot" and str(ev["type"]) == "arrow":
			saw_shot = true
	_check(saw_shot, "shot event emitted")


func _test_cannon_splash() -> void:
	print("cannon splash")
	var s := _new_sim("normal")
	s.gold[0] = 1000
	s.gold[1] = 1000
	_clear_towers(s, 0)
	_clear_queued(s, Simulation.SIDE_AI)
	s.try_build_tower(0, 14, 1, "cannon")
	_check(s.try_queue_send(Simulation.SIDE_AI, "swarm") == "", "AI queues swarm for test")
	s.start_combat_now()
	var guard := 0
	while s.wave == 1 and guard < 30 * 30:
		s.tick(1.0 / 30.0)
		guard += 1
	_check(s.kills[0] >= 2, "cannon splash killed multiple swarms (kills=%d)" % int(s.kills[0]))
	var saw_splash := false
	for ev in s.events:
		if str(ev["kind"]) == "splash":
			saw_splash = true
	_check(saw_splash, "splash event emitted")


func _test_frost_slow() -> void:
	print("frost slow")
	var s := _new_sim("normal")
	s.gold[0] = 1000
	s.gold[1] = 1000
	_clear_towers(s, 0)
	_clear_queued(s, Simulation.SIDE_AI)
	s.try_build_tower(0, 15, 1, "frost")
	s.try_queue_send(Simulation.SIDE_AI, "brute")
	s.start_combat_now()
	var saw_slowed := false
	var guard := 0
	while s.wave == 1 and guard < 30 * 40:
		s.tick(1.0 / 30.0)
		guard += 1
		for c in s.creeps[0]:
			if c.alive and c.slow_until > s.sim_time - 0.001 and c.slow_mult < 1.0:
				saw_slowed = true
	_check(saw_slowed, "frost applied slow to creep")
	_check(is_equal_approx(GameData.tower_slow("frost", 1), 0.30), "frost lvl1 slow value")
	_check(is_equal_approx(GameData.tower_slow("frost", 3), 0.46), "frost lvl3 slow value")
	_check(GameData.tower_slow("arrow", 3) == 0.0, "non-frost slow is zero")


func _test_base_win() -> void:
	print("base win")
	var s := _new_sim("normal")
	_clear_towers(s, 1)
	_clear_queued(s, Simulation.SIDE_AI)
	s.base_hp[1] = 1
	s.gold[0] = 1000
	s.try_queue_send(Simulation.SIDE_PLAYER, "siege")
	s.start_combat_now()
	var guard := 0
	while not s.game_over and guard < 30 * 40:
		s.tick(1.0 / 30.0)
		guard += 1
	_check(s.game_over, "game ends when base reaches 0")
	_check(s.winner == Simulation.SIDE_PLAYER, "player wins when AI base destroyed")
	_check(s.win_reason == "base", "win reason is base")
	_check(s.base_hp[1] <= 0, "AI base hp <= 0")
	var s2 := _new_sim("normal")
	_clear_towers(s2, 0)
	_clear_queued(s2, Simulation.SIDE_AI)
	s2.base_hp[0] = 1
	s2.gold[1] = 1000
	s2.try_queue_send(Simulation.SIDE_AI, "siege")
	s2.start_combat_now()
	guard = 0
	while not s2.game_over and guard < 30 * 40:
		s2.tick(1.0 / 30.0)
		guard += 1
	_check(s2.game_over and s2.winner == Simulation.SIDE_AI, "AI wins when player base destroyed")
	_check(s2.win_reason == "base", "AI win reason is base")


func _test_timeout_tiebreaks() -> void:
	print("timeout tiebreaks")
	var s := _new_sim("normal")
	s.base_hp = [15, 12]
	s.match_time_left = 0.01
	s.tick(0.02)
	_check(s.game_over and s.winner == Simulation.SIDE_PLAYER, "timeout: higher base hp wins")
	_check(s.win_reason == "time", "timeout reason is time")

	var s2 := _new_sim("normal")
	s2.base_hp = [10, 10]
	s2.kills = [7, 3]
	s2.match_time_left = 0.01
	s2.tick(0.02)
	_check(s2.winner == Simulation.SIDE_PLAYER, "timeout tie: more kills wins")

	var s3 := _new_sim("normal")
	s3.base_hp = [10, 10]
	s3.kills = [4, 4]
	s3.match_time_left = 0.01
	s3.tick(0.02)
	_check(s3.winner == Simulation.GAME_OVER_DRAW, "timeout exact tie is draw")

	var s4 := _new_sim("normal")
	s4.base_hp = [10, 12]
	s4.kills = [99, 0]
	s4.match_time_left = 0.01
	s4.tick(0.02)
	_check(s4.winner == Simulation.SIDE_AI, "timeout: lower base hp loses even with more kills")

	var s5 := _new_sim("normal")
	s5.tick(0.02)
	_check(s5.match_time_left < GameData.MATCH_TIME, "match timer counts down")
	_check(GameData.MATCH_TIME == 720.0, "match length is 12 minutes")


func _test_ai_opens() -> void:
	print("AI opens")
	for diff in GameData.DIFFICULTY_ORDER:
		var s := _new_sim(diff)
		_check(s.towers[GameData.LANE_AI].size() >= 1, "AI has at least 1 tower at start on %s" % diff)
		var queued_total: int = 0
		for key in s.queued_sends[Simulation.SIDE_AI]:
			queued_total += int(s.queued_sends[Simulation.SIDE_AI][key])
		_check(queued_total >= 1, "AI has queued sends at start on %s" % diff)
		_check(int(s.gold[1]) >= 0, "AI gold non-negative on %s" % diff)
		for t in s.towers[GameData.LANE_AI]:
			_check(t.row != GameData.PATH_ROW, "AI never builds on path row (%s)" % diff)
			_check(t.col >= 0 and t.col < GameData.COLS, "AI build col in bounds (%s)" % diff)
		# AI should keep building over waves.
		var guard := 0
		while s.wave < 14 and guard < 30 * 600:
			s.tick(1.0 / 30.0)
			guard += 1
		_check(s.towers[GameData.LANE_AI].size() >= 3, "AI expands defense over waves on %s (towers=%d)" % [diff, s.towers[GameData.LANE_AI].size()])
		_check(int(s.gold[1]) >= 0, "AI gold stays non-negative on %s" % diff)
		_check(s.ai_send_fund + s.ai_defense_fund == int(s.gold[1]), "AI funds track gold on %s" % diff)


func _test_determinism() -> void:
	print("determinism")
	var a := _new_sim("hard")
	var b := _new_sim("hard")
	for s in [a, b]:
		s.gold[0] = 1000
		s.try_build_tower(0, 8, 1, "arrow")
		s.try_build_tower(0, 10, 3, "cannon")
		s.try_queue_send(Simulation.SIDE_PLAYER, "runner")
		s.try_queue_send(Simulation.SIDE_PLAYER, "swarm")
	var guard := 0
	while guard < 30 * 45 and not a.game_over and not b.game_over:
		a.tick(1.0 / 30.0)
		b.tick(1.0 / 30.0)
		guard += 1
	_check(a.gold == b.gold, "same gold after identical run")
	_check(a.base_hp == b.base_hp, "same base hp")
	_check(a.kills == b.kills, "same kills")
	_check(a.wave == b.wave, "same wave")
	_check(a.winner == b.winner, "same winner")
	_check(a.towers[0].size() == b.towers[0].size(), "same tower count")
	_check(a.sim_time == b.sim_time, "same sim time")


func _test_full_match_autoplay() -> void:
	print("full match autoplay")
	for diff in GameData.DIFFICULTY_ORDER:
		var s := _new_sim(diff)
		var ticks := 0
		var max_ticks: int = int(ceil(GameData.MATCH_TIME * 30.0)) + 30
		# 簡單 scripted 玩家：優先起塔，有錢再出兵。
		while not s.game_over and ticks < max_ticks:
			if s.phase == "prep":
				var built := true
				while built and int(s.gold[0]) >= 50:
					built = false
					if s.towers[0].size() < 8:
						for col in [3, 6, 9, 12, 15, 18, 21, 5, 8, 11]:
							var cell := Vector2i(int(col), 1 if int(col) % 2 == 1 else 3)
							if int(s.gold[0]) >= 50 and s.try_build_tower(0, cell.x, cell.y, "arrow") == "":
								built = true
								break
					if not built and int(s.gold[0]) >= 80 and s.towers[0].size() < 10:
						for col in [4, 10, 16]:
							var cell := Vector2i(int(col), 3)
							if s.try_build_tower(0, cell.x, cell.y, "cannon") == "":
								built = true
								break
				if int(s.towers[0].size()) >= 6 and int(s.gold[0]) >= 20:
					s.try_queue_send(Simulation.SIDE_PLAYER, "runner")
				if int(s.gold[0]) >= 90 and s.wave >= 4:
					s.try_queue_send(Simulation.SIDE_PLAYER, "siege")
			s.tick(1.0 / 30.0)
			ticks += 1
			if ticks % 900 == 0:
				for t in s.towers[0]:
					if int(s.gold[0]) >= GameData.tower_upgrade_cost(t.type_key, t.level) and t.level < GameData.MAX_TOWER_LEVEL:
						s.try_upgrade_tower(t.id)
						break
		_check(s.game_over, "match on %s reaches a conclusion" % diff)
		_check(s.match_time_left >= 0.0, "timer non-negative on %s" % diff)
		_check(s.winner == Simulation.SIDE_PLAYER or s.winner == Simulation.SIDE_AI or s.winner == Simulation.GAME_OVER_DRAW, "valid winner on %s" % diff)
		_check(ticks <= max_ticks, "match respects max 12 minutes on %s" % diff)
		print("  [%s] winner=%d reason=%s wave=%d time_left=%.1f hp=%s kills=%s towers=%d/%d" % [
			diff, int(s.winner), s.win_reason, int(s.wave), float(s.match_time_left),
			str(s.base_hp), str(s.kills), s.towers[0].size(), s.towers[1].size(),
		])
