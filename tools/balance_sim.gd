extends SceneTree

## 多 seed headless 平衡量度工具：四位 AI 打完整對局，統計勝率、節奏、經濟、路徑、
## AI 決策延遲同異常，用嚟做平衡／效能驗收。
##
## 用法：
##   godot --headless --path . -s res://tools/balance_sim.gd -- [options]
## 選項：
##   --seeds=N            打幾多局（預設 5）
##   --start-seed=N       第一個 seed（預設 1000，之後 +1）
##   --seats=a,b,c,d      四個座位嘅 AI 難度：easy / normal / hard
##                        （預設 normal,normal,hard,easy；座位 0 當人類用指定難度代打）
##   --human-deck=random  座位 0 卡組：random（預設）或 default
##   --csv=PATH           每局寫一行 CSV（路徑可用絕對路徑或 user://）
##   --quiet              唔逐局 print 進度
##   --strict             平衡警告都當失敗（exit 1）
##   --help               顯示用法
##
## 結構性結果（任何一項失敗即 exit 1）：
##   - 每局都要喺時限內正常結束
##   - AI 所有 action 都要 apply 成功（0 失敗）
##   - 冇 tick cap 中斷
## 平衡警告（預設只提示，--strict 先會令 exit 1）：
##   - 時限到（time）局數比例、冇人出局比例、單一座位壟斷勝率、
##     難度順序倒掛、平均首次出局時間過短、AI 平均延遲過高。

const DEFAULT_SEEDS: int = 5
const DEFAULT_START_SEED: int = 1000
const DEFAULT_SEATS: String = "normal,normal,hard,easy"
const VALID_DIFFS := ["easy", "normal", "hard"]

# 警告門檻（見 README「平衡量度」）
const WARN_TIME_LIMIT_SHARE: float = 0.5
const WARN_NO_ELIM_SHARE: float = 0.3
const WARN_SEAT_WIN_SHARE: float = 0.65
const WARN_FIRST_ELIM_FAST: float = 120.0
const WARN_WINNER_HP_HIGH: float = 60.0
const WARN_DIFF_INVERSION_MARGIN: float = 0.08
const WARN_AVG_DECIDE_MS: float = 5.0
const WARN_P95_DECIDE_MS: float = 15.0
const WARN_MAX_DECIDE_MS: float = 50.0

const SEAT_FIELDS := [
	"diff", "alive", "hp", "rank", "eliminated_at", "income", "kills", "bounty",
	"leaks", "leak_damage", "towers_built", "towers_upgraded", "towers_destroyed",
	"towers_cleared", "towers_end", "summon_cards", "summon_units", "summon_cost",
	"monster_upgrades", "path_avg", "path_max", "path_end", "tower_deck", "monster_deck",
]


func _initialize() -> void:
	var code: int = _run()
	quit(code)


func _usage() -> void:
	print("Usage: godot --headless --path . -s res://tools/balance_sim.gd -- [options]")
	print("  --seeds=N           number of matches (default %d)" % DEFAULT_SEEDS)
	print("  --start-seed=N      first seed (default %d)" % DEFAULT_START_SEED)
	print("  --seats=a,b,c,d     AI difficulty per seat: easy|normal|hard (default %s)" % DEFAULT_SEATS)
	print("  --human-deck=MODE   seat 0 deck: random|default (default random)")
	print("  --csv=PATH          write one CSV row per match")
	print("  --quiet             suppress per-match progress lines")
	print("  --strict            exit 1 on balance/latency warnings too")
	print("  --help              show this help")


func _parse_args(args: PackedStringArray) -> Dictionary:
	var cfg: Dictionary = {
		"seeds": DEFAULT_SEEDS,
		"start_seed": DEFAULT_START_SEED,
		"seats": DEFAULT_SEATS,
		"human_deck": "random",
		"csv": "",
		"quiet": false,
		"strict": false,
		"help": false,
		"error": "",
	}
	var i: int = 0
	while i < args.size():
		var raw: String = str(args[i])
		if raw == "--help" or raw == "-h":
			cfg["help"] = true
			i += 1
			continue
		if raw == "--quiet":
			cfg["quiet"] = true
			i += 1
			continue
		if raw == "--strict":
			cfg["strict"] = true
			i += 1
			continue
		var key: String = raw
		var value: String = ""
		if raw.begins_with("--") and raw.contains("="):
			var eq: int = raw.find("=")
			key = raw.substr(0, eq)
			value = raw.substr(eq + 1)
		elif raw.begins_with("--") and i + 1 < args.size():
			key = raw
			value = str(args[i + 1])
			i += 1
		else:
			cfg["error"] = "unknown argument: %s" % raw
			return cfg
		match key:
			"--seeds":
				if not value.is_valid_int():
					cfg["error"] = "--seeds must be an integer"
					return cfg
				cfg["seeds"] = max(1, int(value))
			"--start-seed":
				if not value.is_valid_int():
					cfg["error"] = "--start-seed must be an integer"
					return cfg
				cfg["start_seed"] = int(value)
			"--seats":
				cfg["seats"] = value
			"--human-deck":
				if value != "random" and value != "default":
					cfg["error"] = "--human-deck must be random or default"
					return cfg
				cfg["human_deck"] = value
			"--csv":
				cfg["csv"] = value
			_:
				cfg["error"] = "unknown option: %s" % key
				return cfg
		i += 1
	if str(cfg["csv"]) == "" and args.has("--csv"):
		cfg["error"] = "--csv needs a path"
		return cfg
	var seat_parts: PackedStringArray = str(cfg["seats"]).split(",", true)
	if seat_parts.size() != 4:
		cfg["error"] = "--seats needs exactly 4 comma-separated difficulties"
		return cfg
	var seats: Array = []
	for part in seat_parts:
		var d: String = str(part).strip_edges()
		if not VALID_DIFFS.has(d):
			cfg["error"] = "invalid difficulty in --seats: %s" % d
			return cfg
		seats.append(d)
	cfg["seat_list"] = seats
	return cfg


func _run() -> int:
	var cfg: Dictionary = _parse_args(OS.get_cmdline_user_args())
	if str(cfg.get("error", "")) != "":
		printerr("balance_sim: %s" % str(cfg["error"]))
		_usage()
		return 2
	if bool(cfg["help"]):
		_usage()
		return 0

	var seeds: int = int(cfg["seeds"])
	var start_seed: int = int(cfg["start_seed"])
	var seats: Array = cfg["seat_list"]
	var human_deck: String = str(cfg["human_deck"])
	var quiet: bool = bool(cfg["quiet"])

	print("== Balance simulation ==")
	print("seeds: %d (%d..%d) | seats: %s | human deck: %s | time limit: %.0fs" % [
		seeds, start_seed, start_seed + seeds - 1, _seat_desc(seats), human_deck, GameData.MATCH_TIME_LIMIT,
	])

	var seat_aggs: Array = [_new_agg(), _new_agg(), _new_agg(), _new_agg()]
	var diff_aggs: Dictionary = {}
	for d in VALID_DIFFS:
		diff_aggs[d] = _new_agg()
	var durations: Array = []
	var end_reason_counts: Dictionary = {}
	var alive_ends: Array = []
	var first_elims: Array = []
	var winner_gaps: Array = []
	var winner_hps: Array = []
	var no_elim_matches: int = 0
	var matches: Array = []
	var decide_ms_all: Array = []
	var decide_calls_total: int = 0
	var decide_ms_total: float = 0.0
	var decide_max_all: float = 0.0
	var decide_by_diff: Dictionary = {}
	var decide_by_seat: Array = []
	for d in VALID_DIFFS:
		decide_by_diff[d] = {"calls": 0, "ms": 0.0, "max": 0.0}
	for i in range(4):
		decide_by_seat.append({"calls": 0, "ms": 0.0, "max": 0.0})
	var action_failures: int = 0
	var upgrade_monster_failures: int = 0
	var failure_details: Array = []
	var event_totals: Dictionary = {}
	var tower_mix: Dictionary = {}
	var hit_tick_cap: int = 0
	var matches_not_ended: int = 0
	var over_time_limit: int = 0
	var started_ms: int = Time.get_ticks_msec()

	for m_idx in range(seeds):
		var seed_value: int = start_seed + m_idx
		var m: Dictionary = _run_match(seed_value, seats, human_deck)
		matches.append(m)
		if not quiet:
			print("  [%d/%d] seed=%d t=%.1fs reason=%s winner=%s alive=%d fails=%d decide avg=%.2fms max=%.2fms" % [
				m_idx + 1, seeds, seed_value, float(m["duration"]), str(m["end_reason"]),
				str(m["winner_faction"]), int(m["alive_end"]), int(m["action_failures"]),
				float(m["decide_avg_ms"]), float(m["decide_max_ms"]),
			])

		durations.append(float(m["duration"]))
		var er: String = str(m["end_reason"])
		end_reason_counts[er] = int(end_reason_counts.get(er, 0)) + 1
		alive_ends.append(int(m["alive_end"]))
		if not bool(m["ended"]):
			matches_not_ended += 1
		if bool(m["hit_tick_cap"]):
			hit_tick_cap += 1
		if bool(m["over_limit"]):
			over_time_limit += 1
		if int(m["eliminated_count"]) == 0:
			no_elim_matches += 1
		if float(m["first_elim"]) >= 0.0:
			first_elims.append(float(m["first_elim"]))
		if int(m["alive_end"]) >= 2:
			winner_gaps.append(float(m["winner_hp_gap"]))
		if int(m["winner_seat"]) >= 0:
			winner_hps.append(float(m["winner_hp"]))
		action_failures += int(m["action_failures"])
		upgrade_monster_failures += int(m["upgrade_monster_failures"])
		for fd in m["failure_details"]:
			if failure_details.size() < 10:
				failure_details.append(fd)

		for key in m["event_totals"].keys():
			event_totals[key] = int(event_totals.get(key, 0)) + int(m["event_totals"][key])
		for key in m["tower_mix"].keys():
			tower_mix[key] = int(tower_mix.get(key, 0)) + int(m["tower_mix"][key])

		decide_calls_total += int(m["decide_calls"])
		decide_ms_total += float(m["decide_calls_ms"])
		decide_max_all = maxf(decide_max_all, float(m["decide_max_ms"]))
		for v in m["decide_ms_list"]:
			decide_ms_all.append(float(v))
		for d in VALID_DIFFS:
			var src: Dictionary = m["decide_by_diff"][d]
			var dst: Dictionary = decide_by_diff[d]
			dst["calls"] = int(dst["calls"]) + int(src["calls"])
			dst["ms"] = float(dst["ms"]) + float(src["ms"])
			dst["max"] = maxf(float(dst["max"]), float(src["max"]))
		for i in range(4):
			var src_s: Dictionary = m["decide_by_seat"][i]
			var dst_s: Dictionary = decide_by_seat[i]
			dst_s["calls"] = int(dst_s["calls"]) + int(src_s["calls"])
			dst_s["ms"] = float(dst_s["ms"]) + float(src_s["ms"])
			dst_s["max"] = maxf(float(dst_s["max"]), float(src_s["max"]))

		var winner_idx: int = int(m["winner_seat"])
		for i in range(4):
			var ps: Dictionary = m["players"][i]
			_accumulate(seat_aggs[i], ps, i == winner_idx, bool(ps["alive"]))
			_accumulate(diff_aggs[str(seats[i])], ps, i == winner_idx, bool(ps["alive"]))

	var wall_ms: int = Time.get_ticks_msec() - started_ms
	var p95_ms: float = _percentile(decide_ms_all, 0.95)
	var avg_ms: float = decide_ms_total / float(max(1, decide_calls_total))

	print("")
	print("== Matches ==")
	print("matches: %d | total wall: %.1fs | duration avg %.1fs (min %.1fs, median %.1fs, max %.1fs)" % [
		seeds, float(wall_ms) / 1000.0, _avg(durations),
		_min_f(durations), _percentile(durations, 0.5), _max_f(durations),
	])
	var reason_parts: Array = []
	for key in ["lastStanding", "time", "allEliminated"]:
		var c: int = int(end_reason_counts.get(key, 0))
		reason_parts.append("%s %d (%.1f%%)" % [key, c, 100.0 * float(c) / float(max(1, seeds))])
	print("finish reasons: %s" % ", ".join(reason_parts))
	print("alive at end avg %.2f | no-elimination matches %d (%.1f%%) | first elimination avg %s" % [
		_avg(alive_ends), no_elim_matches, 100.0 * float(no_elim_matches) / float(max(1, seeds)),
		_opt_sec(_avg(first_elims)) if first_elims.size() > 0 else "-",
	])
	print("winner final HP avg %.1f | multi-survivor HP lead avg %s" % [
		_avg(winner_hps),
		("%.1f" % _avg(winner_gaps)) if winner_gaps.size() > 0 else "-",
	])

	print("")
	print("== Seats ==")
	print("  %-9s %-8s %-6s %5s %7s %7s %7s %7s %8s" % [
		"seat", "faction", "diff", "wins", "win%", "surv%", "avgHP", "avgRank", "elimT",
	])
	print("  %s" % "-".repeat(78))
	for i in range(4):
		var a: Dictionary = seat_aggs[i]
		print("  %-9s %-8s %-6s %5d %6.1f%% %6.1f%% %7.1f %8.2f %8s" % [
			"%d (P%d)" % [i, i + 1], str(GameData.FACTIONS[i]["id"]), str(seats[i]),
			int(a["wins"]), _pct(a["wins"], a["matches"]), _pct(a["survives"], a["matches"]),
			_avg_div(a["hp_sum"], a["matches"]), _avg_div(a["rank_sum"], a["matches"]),
			_opt_sec(_avg_elim_time(a)),
		])

	print("")
	print("== Economy / defense ==")
	print("  %-9s %8s %6s %8s %6s %5s %6s %8s %5s %9s %9s %7s %6s %8s %8s" % [
		"seat", "income", "leaks", "leakDmg", "built", "upg", "dest", "cleared", "end",
		"sumCards", "sumGold", "units", "kills", "avgPath", "endPath",
	])
	print("  %s" % "-".repeat(127))
	for i in range(4):
		var a: Dictionary = seat_aggs[i]
		var n: float = float(max(1, int(a["matches"])))
		print("  %-9s %8.1f %6.1f %8.1f %6.1f %5.1f %6.1f %8.1f %5.1f %9.1f %9.1f %7.1f %6.1f %8.1f %8.1f" % [
			"%d (P%d)" % [i, i + 1],
			float(a["income_sum"]) / n, float(a["leaks_sum"]) / n, float(a["leak_damage_sum"]) / n,
			float(a["towers_built_sum"]) / n, float(a["towers_upgraded_sum"]) / n,
			float(a["towers_destroyed_sum"]) / n, float(a["towers_cleared_sum"]) / n,
			float(a["towers_end_sum"]) / n, float(a["summon_cards_sum"]) / n,
			float(a["summon_cost_sum"]) / n, float(a["summon_units_sum"]) / n,
			float(a["kills_sum"]) / n, _agg_avg_path(a), _avg_div(a["path_end_sum"], a["path_end_count"]),
		])

	print("")
	print("== Difficulty ==")
	print("  %-7s %5s %5s %7s %7s %7s %8s %6s %6s %7s %8s %7s %8s" % [
		"diff", "seats", "wins", "win%", "surv%", "avgHP", "income", "leaks", "built", "upg",
		"sumGold", "kills", "avgPath",
	])
	print("  %s" % "-".repeat(103))
	for d in VALID_DIFFS:
		var a: Dictionary = diff_aggs[d]
		if int(a["matches"]) == 0:
			continue
		var n: float = float(int(a["matches"]))
		print("  %-7s %5d %5d %6.1f%% %6.1f%% %7.1f %8.1f %6.1f %6.1f %7.1f %8.1f %7.1f %8.1f" % [
			str(d), int(a["matches"]), int(a["wins"]), _pct(a["wins"], a["matches"]),
			_pct(a["survives"], a["matches"]), _avg_div(a["hp_sum"], a["matches"]),
			float(a["income_sum"]) / n, float(a["leaks_sum"]) / n,
			float(a["towers_built_sum"]) / n, float(a["towers_upgraded_sum"]) / n,
			float(a["summon_cost_sum"]) / n, float(a["kills_sum"]) / n,
			_agg_avg_path(a),
		])

	print("")
	print("== AI decide latency ==")
	print("calls %d | avg %.2fms | p95 %.2fms | max %.2fms | total %.2fs" % [
		decide_calls_total, avg_ms, p95_ms, decide_max_all, decide_ms_total / 1000.0,
	])
	var lat_parts: Array = []
	for d in VALID_DIFFS:
		var src: Dictionary = decide_by_diff[d]
		if int(src["calls"]) == 0:
			continue
		lat_parts.append("%s %.2fms (n=%d, max %.2fms)" % [
			d, float(src["ms"]) / float(int(src["calls"])), int(src["calls"]), float(src["max"]),
		])
	if lat_parts.size() > 0:
		print("  by diff: %s" % " | ".join(lat_parts))

	print("== AI actions / events ==")
	print("action failures: %d (upgradeMonster: %d)" % [action_failures, upgrade_monster_failures])
	for fd in failure_details:
		print("  FAIL: %s" % str(fd))
	var mix_parts: Array = []
	var mix_keys: Array = tower_mix.keys()
	mix_keys.sort()
	for k in mix_keys:
		mix_parts.append("%s %d" % [str(k), int(tower_mix[k])])
	print("towers built by type: %s" % (", ".join(mix_parts) if mix_parts.size() > 0 else "-"))
	var ev_keys: Array = event_totals.keys()
	ev_keys.sort()
	var ev_parts: Array = []
	for k in ev_keys:
		ev_parts.append("%s=%d" % [str(k), int(event_totals[k])])
	print("events: %s" % ", ".join(ev_parts))

	# ------------------------------------------------------------------
	# 警告 / 驗收
	# ------------------------------------------------------------------
	var warnings: Array = []
	if matches_not_ended > 0:
		warnings.append("[structure] %d match(es) did not end" % matches_not_ended)
	if hit_tick_cap > 0:
		warnings.append("[structure] %d match(es) hit the tick cap" % hit_tick_cap)
	if over_time_limit > 0:
		warnings.append("[structure] %d match(es) exceeded the time limit" % over_time_limit)
	if action_failures > 0:
		warnings.append("[structure] %d AI action(s) failed" % action_failures)

	var time_share: float = float(int(end_reason_counts.get("time", 0))) / float(max(1, seeds))
	var no_elim_share: float = float(no_elim_matches) / float(max(1, seeds))
	if time_share >= WARN_TIME_LIMIT_SHARE:
		warnings.append("[stalemate] time-limit finishes %.1f%% >= %.0f%%" % [
			time_share * 100.0, WARN_TIME_LIMIT_SHARE * 100.0,
		])
	if no_elim_share >= WARN_NO_ELIM_SHARE:
		warnings.append("[stalemate] no-elimination matches %.1f%% >= %.0f%%" % [
			no_elim_share * 100.0, WARN_NO_ELIM_SHARE * 100.0,
		])
	for i in range(4):
		var a: Dictionary = seat_aggs[i]
		var share: float = float(int(a["wins"])) / float(max(1, int(a["matches"])))
		if int(a["matches"]) > 0 and share >= WARN_SEAT_WIN_SHARE:
			warnings.append("[snowball] seat %d (%s, %s) win rate %.1f%% >= %.0f%%" % [
				i, str(GameData.FACTIONS[i]["id"]), str(seats[i]), share * 100.0, WARN_SEAT_WIN_SHARE * 100.0,
			])
	if first_elims.size() > 0 and _avg(first_elims) <= WARN_FIRST_ELIM_FAST:
		warnings.append("[snowball] avg first elimination %.1fs <= %.0fs" % [
			_avg(first_elims), WARN_FIRST_ELIM_FAST,
		])
	if winner_hps.size() > 0 and _avg(winner_hps) >= WARN_WINNER_HP_HIGH:
		warnings.append("[snowball] avg winner final HP %.1f >= %.0f" % [
			_avg(winner_hps), WARN_WINNER_HP_HIGH,
		])
	var d_easy: Dictionary = diff_aggs["easy"]
	var d_normal: Dictionary = diff_aggs["normal"]
	var d_hard: Dictionary = diff_aggs["hard"]
	if int(d_easy["matches"]) > 0 and int(d_normal["matches"]) > 0 and int(d_hard["matches"]) > 0:
		var r_easy: float = float(int(d_easy["wins"])) / float(int(d_easy["matches"]))
		var r_normal: float = float(int(d_normal["wins"])) / float(int(d_normal["matches"]))
		var r_hard: float = float(int(d_hard["wins"])) / float(int(d_hard["matches"]))
		if r_easy > r_normal + WARN_DIFF_INVERSION_MARGIN:
			warnings.append("[difficulty] easy win rate %.1f%% > normal %.1f%% by > %.0f pts" % [
				r_easy * 100.0, r_normal * 100.0, WARN_DIFF_INVERSION_MARGIN * 100.0,
			])
		if r_normal > r_hard + WARN_DIFF_INVERSION_MARGIN:
			warnings.append("[difficulty] normal win rate %.1f%% > hard %.1f%% by > %.0f pts" % [
				r_normal * 100.0, r_hard * 100.0, WARN_DIFF_INVERSION_MARGIN * 100.0,
			])
	if avg_ms >= WARN_AVG_DECIDE_MS:
		warnings.append("[latency] AI decide avg %.2fms >= %.1fms" % [avg_ms, WARN_AVG_DECIDE_MS])
	if p95_ms >= WARN_P95_DECIDE_MS:
		warnings.append("[latency] AI decide p95 %.2fms >= %.1fms" % [p95_ms, WARN_P95_DECIDE_MS])
	if decide_max_all >= WARN_MAX_DECIDE_MS:
		warnings.append("[latency] AI decide max %.2fms >= %.1fms" % [decide_max_all, WARN_MAX_DECIDE_MS])

	print("")
	if warnings.size() == 0:
		print("Warnings: none")
	else:
		print("Warnings (%d):" % warnings.size())
		for w in warnings:
			print("  - %s" % str(w))

	var csv_path: String = str(cfg["csv"])
	var csv_ok: bool = true
	if csv_path != "":
		csv_ok = _write_csv(csv_path, matches)
		if not csv_ok:
			warnings.append("[io] could not write CSV: %s" % csv_path)

	var strict: bool = bool(cfg["strict"])
	var structural_fail: bool = matches_not_ended > 0 or hit_tick_cap > 0 or over_time_limit > 0 or action_failures > 0
	var failed: bool = structural_fail or not csv_ok or (strict and warnings.size() > 0)
	if failed:
		print("RESULT: FAIL (structural=%s, warnings=%d, strict=%s)" % [
			str(structural_fail), warnings.size(), str(strict),
		])
		return 1
	print("RESULT: PASS (structural checks OK, warnings=%d, strict=%s)" % [warnings.size(), str(strict)])
	return 0


func _run_match(seed_value: int, seats: Array, human_deck: String) -> Dictionary:
	var s := Simulation.new()
	s.start_match(seed_value, {"randomize_human_deck": human_deck == "random"})
	s.drain_events()

	var by_id: Dictionary = {}
	var pstats: Array = []
	for i in range(4):
		var p: Simulation.PlayerState = s.state.players[i]
		by_id[p.id] = i
		pstats.append({
			"index": i,
			"faction": p.id,
			"diff": str(seats[i]),
			"alive": true,
			"hp": float(p.hp),
			"rank": 4,
			"eliminated_at": -1.0,
			"income": 0.0,
			"kills": 0,
			"bounty": 0.0,
			"leaks": 0,
			"leak_damage": 0.0,
			"towers_built": 0,
			"towers_upgraded": 0,
			"towers_destroyed": 0,
			"towers_cleared": 0,
			"towers_end": 0,
			"summon_cards": 0,
			"summon_units": 0,
			"summon_cost": 0,
			"monster_upgrades": 0,
			"path_sum": 0.0,
			"path_samples": 0,
			"path_max": 0,
			"path_end": 0,
			"last_path": 0,
			"tower_deck": "|".join(p.tower_cards),
			"monster_deck": "|".join(p.monster_cards),
		})

	var info: Dictionary = {
		"event_totals": {},
		"tower_mix": {},
	}
	var decide_ms_list: Array = []
	var decide_by_diff: Dictionary = {}
	for d in VALID_DIFFS:
		decide_by_diff[d] = {"calls": 0, "ms": 0.0, "max": 0.0}
	var decide_by_seat: Array = []
	for i in range(4):
		decide_by_seat.append({"calls": 0, "ms": 0.0, "max": 0.0})
	var local_failures: int = 0
	var local_upgrade_failures: int = 0
	var failure_details: Array = []

	var ai_timer: float = 0.0
	var ticks: int = 0
	var max_ticks: int = int((GameData.MATCH_TIME_LIMIT + GameData.OVERTIME_DURATION) * GameData.TICK_RATE) + 60
	var hit_tick_cap: bool = false

	while s.state.status == "running" and ticks < max_ticks:
		s.step()
		ticks += 1
		_sample_paths(s, pstats)
		_drain(s, by_id, pstats, info)
		if s.state.status != "running":
			break
		ai_timer += GameData.FIXED_DT
		if ai_timer >= GameData.AI_INTERVAL:
			ai_timer -= GameData.AI_INTERVAL
			for i in range(4):
				var p: Simulation.PlayerState = s.state.players[i]
				if not p.alive:
					continue
				var diff: String = str(seats[i])
				var t0: int = Time.get_ticks_usec()
				var actions: Array = GameAI.decide(s, p.id, diff)
				var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
				decide_ms_list.append(elapsed_ms)
				_record_latency(decide_by_diff[diff], elapsed_ms)
				_record_latency(decide_by_seat[i], elapsed_ms)
				for action in actions:
					var r: Dictionary = s.apply_action(p.id, action)
					if not bool(r.get("ok", false)):
						local_failures += 1
						var kind: String = str(action.get("kind", ""))
						if kind == "upgradeMonster":
							local_upgrade_failures += 1
						if failure_details.size() < 10:
							failure_details.append("seed=%d %s (%s) %s -> %s" % [
								seed_value, p.id, diff, str(action), str(r),
							])
			_drain(s, by_id, pstats, info)
	if s.state.status == "running":
		hit_tick_cap = true
	_drain(s, by_id, pstats, info)

	# 終局狀態（ranking 由 simulation 計好）
	var rank_by_index: Dictionary = {}
	for entry in s.state.rank:
		rank_by_index[int(entry["index"])] = entry
	var winner_id: String = str(s.state.winner) if s.state.winner != null else ""
	var winner_seat: int = int(by_id.get(winner_id, -1))
	var alive_end: int = 0
	var eliminated_count: int = 0
	var first_elim: float = -1.0
	var ended: bool = s.state.status == "ended"
	var duration: float = float(s.state.t)
	var over_limit: bool = duration > GameData.MATCH_TIME_LIMIT + GameData.OVERTIME_DURATION + 0.1

	for i in range(4):
		var p: Simulation.PlayerState = s.state.players[i]
		var ps: Dictionary = pstats[i]
		ps["alive"] = bool(p.alive)
		ps["hp"] = float(p.hp)
		ps["eliminated_at"] = float(p.eliminated_at) if not p.alive else -1.0
		if rank_by_index.has(i):
			var entry: Dictionary = rank_by_index[i]
			ps["rank"] = int(entry["rank"])
			ps["alive"] = bool(entry["alive"])
			ps["hp"] = float(entry["hp"])
			ps["eliminated_at"] = float(entry["eliminated_at"])
		if bool(p.alive):
			alive_end += 1
		else:
			eliminated_count += 1
			var at: float = float(ps["eliminated_at"])
			if at >= 0.0 and (first_elim < 0.0 or at < first_elim):
				first_elim = at
		ps["path_end"] = int(ps["last_path"])
		var end_towers: int = 0
		for t in s.state.towers:
			if t.owner == p.id:
				end_towers += 1
		ps["towers_end"] = end_towers

	# winner / runner-up final HP。只有 ≥2 人存活（通常係時限到）先計 lead；
	# lastStanding 時敗者 HP 一律 0，計 lead 冇意義。
	var winner_hp: float = 0.0
	var runner_up_hp: float = 0.0
	var alive_hps: Array = []
	for i in range(4):
		if bool(pstats[i]["alive"]):
			alive_hps.append(float(pstats[i]["hp"]))
	alive_hps.sort()
	alive_hps.reverse()
	if winner_seat >= 0:
		winner_hp = float(pstats[winner_seat]["hp"])
		for i in range(4):
			if i != winner_seat and bool(pstats[i]["alive"]):
				runner_up_hp = float(pstats[i]["hp"])
				break
	var winner_gap: float = winner_hp - runner_up_hp if winner_seat >= 0 and alive_end >= 2 else 0.0
	var hp_spread_alive: float = 0.0
	if alive_hps.size() >= 2:
		hp_spread_alive = float(alive_hps[0]) - float(alive_hps[alive_hps.size() - 1])

	return {
		"seed": seed_value,
		"duration": duration,
		"ended": ended,
		"end_reason": str(s.state.end_reason),
		"over_limit": over_limit,
		"hit_tick_cap": hit_tick_cap,
		"winner": winner_id,
		"winner_faction": winner_id if winner_id != "" else "-",
		"winner_seat": winner_seat,
		"winner_diff": str(seats[winner_seat]) if winner_seat >= 0 else "",
		"alive_end": alive_end,
		"eliminated_count": eliminated_count,
		"first_elim": first_elim,
		"winner_hp": winner_hp,
		"runner_up_hp": runner_up_hp,
		"winner_hp_gap": winner_gap,
		"hp_spread_alive": hp_spread_alive,
		"players": pstats,
		"action_failures": local_failures,
		"upgrade_monster_failures": local_upgrade_failures,
		"failure_details": failure_details,
		"event_totals": info["event_totals"],
		"tower_mix": info["tower_mix"],
		"decide_calls": decide_ms_list.size(),
		"decide_calls_ms": _sum_f(decide_ms_list),
		"decide_ms_list": decide_ms_list,
		"decide_avg_ms": _avg(decide_ms_list),
		"decide_p95_ms": _percentile(decide_ms_list, 0.95),
		"decide_max_ms": _max_f(decide_ms_list),
		"decide_by_diff": decide_by_diff,
		"decide_by_seat": decide_by_seat,
	}


func _sample_paths(s: Simulation, pstats: Array) -> void:
	for i in range(4):
		if not s.state.players[i].alive:
			continue
		var length: int = s.path_length(i)
		if length <= 0 or length >= GameData.INF:
			continue
		var ps: Dictionary = pstats[i]
		ps["path_sum"] = float(ps["path_sum"]) + float(length)
		ps["path_samples"] = int(ps["path_samples"]) + 1
		if length > int(ps["path_max"]):
			ps["path_max"] = length
		ps["last_path"] = length


func _drain(s: Simulation, by_id: Dictionary, pstats: Array, info: Dictionary) -> void:
	for e in s.drain_events():
		_apply_event(e, by_id, pstats, info)


func _apply_event(e: Dictionary, by_id: Dictionary, pstats: Array, info: Dictionary) -> void:
	var ev: String = str(e.get("event", ""))
	var totals: Dictionary = info["event_totals"]
	totals[ev] = int(totals.get(ev, 0)) + 1
	match ev:
		"income":
			var idx: int = int(by_id.get(str(e.get("player", "")), -1))
			if idx >= 0:
				pstats[idx]["income"] = float(pstats[idx]["income"]) + float(e.get("amount", 0))
		"towerBuilt":
			var idx2: int = int(by_id.get(str(e.get("player", "")), -1))
			if idx2 >= 0:
				pstats[idx2]["towers_built"] = int(pstats[idx2]["towers_built"]) + 1
			var tt: String = str(e.get("tower_type", "?"))
			var mix: Dictionary = info["tower_mix"]
			mix[tt] = int(mix.get(tt, 0)) + 1
		"towerUpgraded":
			var idx3: int = int(by_id.get(str(e.get("player", "")), -1))
			if idx3 >= 0:
				pstats[idx3]["towers_upgraded"] = int(pstats[idx3]["towers_upgraded"]) + 1
		"towerDestroyed":
			var idx4: int = int(by_id.get(str(e.get("player", "")), -1))
			if idx4 >= 0:
				pstats[idx4]["towers_destroyed"] = int(pstats[idx4]["towers_destroyed"]) + 1
		"towersCleared":
			var idx5: int = int(by_id.get(str(e.get("player", "")), -1))
			if idx5 >= 0:
				pstats[idx5]["towers_cleared"] = int(pstats[idx5]["towers_cleared"]) + int(e.get("count", 0))
		"summoned":
			var idx6: int = int(by_id.get(str(e.get("player", "")), -1))
			if idx6 >= 0:
				pstats[idx6]["summon_cards"] = int(pstats[idx6]["summon_cards"]) + 1
				pstats[idx6]["summon_units"] = int(pstats[idx6]["summon_units"]) + int(e.get("count", 0))
				pstats[idx6]["summon_cost"] = int(pstats[idx6]["summon_cost"]) + int(e.get("cost", 0))
		"monsterUpgraded":
			var idx7: int = int(by_id.get(str(e.get("player", "")), -1))
			if idx7 >= 0:
				pstats[idx7]["monster_upgrades"] = int(pstats[idx7]["monster_upgrades"]) + 1
		"kill":
			var idx8: int = int(by_id.get(str(e.get("defender", "")), -1))
			if idx8 >= 0:
				pstats[idx8]["kills"] = int(pstats[idx8]["kills"]) + 1
				pstats[idx8]["bounty"] = float(pstats[idx8]["bounty"]) + float(e.get("bounty", 0))
		"leak":
			var idx9: int = int(by_id.get(str(e.get("victim", "")), -1))
			if idx9 >= 0:
				pstats[idx9]["leaks"] = int(pstats[idx9]["leaks"]) + 1
				pstats[idx9]["leak_damage"] = float(pstats[idx9]["leak_damage"]) + float(e.get("damage", 0))


func _record_latency(entry: Dictionary, ms: float) -> void:
	entry["calls"] = int(entry["calls"]) + 1
	entry["ms"] = float(entry["ms"]) + ms
	if ms > float(entry["max"]):
		entry["max"] = ms


func _new_agg() -> Dictionary:
	return {
		"matches": 0, "wins": 0, "survives": 0, "eliminated": 0,
		"hp_sum": 0.0, "rank_sum": 0.0, "elim_time_sum": 0.0,
		"income_sum": 0.0, "kills_sum": 0.0, "bounty_sum": 0.0,
		"leaks_sum": 0.0, "leak_damage_sum": 0.0,
		"towers_built_sum": 0.0, "towers_upgraded_sum": 0.0,
		"towers_destroyed_sum": 0.0, "towers_cleared_sum": 0.0, "towers_end_sum": 0.0,
		"summon_cards_sum": 0.0, "summon_units_sum": 0.0, "summon_cost_sum": 0.0,
		"monster_upgrades_sum": 0.0,
		"path_sum": 0.0, "path_samples": 0, "path_max_sum": 0.0, "path_end_sum": 0.0,
		"path_end_count": 0,
	}


func _accumulate(agg: Dictionary, ps: Dictionary, won: bool, survived: bool) -> void:
	agg["matches"] = int(agg["matches"]) + 1
	if won:
		agg["wins"] = int(agg["wins"]) + 1
	if survived:
		agg["survives"] = int(agg["survives"]) + 1
	else:
		agg["eliminated"] = int(agg["eliminated"]) + 1
		var at: float = float(ps["eliminated_at"])
		if at >= 0.0:
			agg["elim_time_sum"] = float(agg["elim_time_sum"]) + at
	agg["hp_sum"] = float(agg["hp_sum"]) + float(ps["hp"])
	agg["rank_sum"] = float(agg["rank_sum"]) + float(ps["rank"])
	agg["income_sum"] = float(agg["income_sum"]) + float(ps["income"])
	agg["kills_sum"] = float(agg["kills_sum"]) + float(ps["kills"])
	agg["bounty_sum"] = float(agg["bounty_sum"]) + float(ps["bounty"])
	agg["leaks_sum"] = float(agg["leaks_sum"]) + float(ps["leaks"])
	agg["leak_damage_sum"] = float(agg["leak_damage_sum"]) + float(ps["leak_damage"])
	agg["towers_built_sum"] = float(agg["towers_built_sum"]) + float(ps["towers_built"])
	agg["towers_upgraded_sum"] = float(agg["towers_upgraded_sum"]) + float(ps["towers_upgraded"])
	agg["towers_destroyed_sum"] = float(agg["towers_destroyed_sum"]) + float(ps["towers_destroyed"])
	agg["towers_cleared_sum"] = float(agg["towers_cleared_sum"]) + float(ps["towers_cleared"])
	agg["towers_end_sum"] = float(agg["towers_end_sum"]) + float(ps["towers_end"])
	agg["summon_cards_sum"] = float(agg["summon_cards_sum"]) + float(ps["summon_cards"])
	agg["summon_units_sum"] = float(agg["summon_units_sum"]) + float(ps["summon_units"])
	agg["summon_cost_sum"] = float(agg["summon_cost_sum"]) + float(ps["summon_cost"])
	agg["monster_upgrades_sum"] = float(agg["monster_upgrades_sum"]) + float(ps["monster_upgrades"])
	agg["path_sum"] = float(agg["path_sum"]) + float(ps["path_sum"])
	agg["path_samples"] = int(agg["path_samples"]) + int(ps["path_samples"])
	agg["path_max_sum"] = float(agg["path_max_sum"]) + float(ps["path_max"])
	if int(ps["path_samples"]) > 0:
		agg["path_end_sum"] = float(agg["path_end_sum"]) + float(ps["path_end"])
		agg["path_end_count"] = int(agg["path_end_count"]) + 1


# ---------------------------------------------------------------------------
# CSV
# ---------------------------------------------------------------------------
func _csv_header() -> String:
	var cols: Array = [
		"seed", "duration_s", "end_reason", "winner_seat", "winner_faction", "winner_diff",
		"alive_end", "first_elim_s", "winner_hp", "runner_up_hp", "winner_hp_gap",
		"hp_spread_alive", "decide_calls", "decide_avg_ms", "decide_p95_ms", "decide_max_ms",
		"action_failures",
	]
	for i in range(4):
		for f in SEAT_FIELDS:
			cols.append("s%d_%s" % [i, f])
	return ",".join(cols)


func _csv_row(m: Dictionary) -> String:
	var cols: Array = []
	cols.append(str(int(m["seed"])))
	cols.append("%.3f" % float(m["duration"]))
	cols.append(_csv_field(str(m["end_reason"])))
	cols.append(str(int(m["winner_seat"])))
	cols.append(_csv_field(str(m["winner_faction"])))
	cols.append(_csv_field(str(m["winner_diff"])))
	cols.append(str(int(m["alive_end"])))
	cols.append("%.3f" % float(m["first_elim"]))
	cols.append("%.2f" % float(m["winner_hp"]))
	cols.append("%.2f" % float(m["runner_up_hp"]))
	cols.append("%.2f" % float(m["winner_hp_gap"]))
	cols.append("%.2f" % float(m["hp_spread_alive"]))
	cols.append(str(int(m["decide_calls"])))
	cols.append("%.4f" % float(m["decide_avg_ms"]))
	cols.append("%.4f" % float(m["decide_p95_ms"]))
	cols.append("%.4f" % float(m["decide_max_ms"]))
	cols.append(str(int(m["action_failures"])))
	for i in range(4):
		var ps: Dictionary = m["players"][i]
		for f in SEAT_FIELDS:
			if f == "path_avg":
				cols.append("%.3f" % _ps_path_avg(ps))
				continue
			var v = ps[f]
			if f == "diff" or f == "tower_deck" or f == "monster_deck":
				cols.append(_csv_field(str(v)))
			elif f == "alive":
				cols.append("1" if bool(v) else "0")
			else:
				cols.append(str(v))
	return ",".join(cols)


func _csv_field(value: String) -> String:
	if value.contains(",") or value.contains("\"") or value.contains("\n"):
		return "\"%s\"" % value.replace("\"", "\"\"")
	return value


func _write_csv(csv_path: String, matches: Array) -> bool:
	var global_path: String = ProjectSettings.globalize_path(csv_path)
	var base_dir: String = global_path.get_base_dir()
	if base_dir != "":
		DirAccess.make_dir_recursive_absolute(base_dir)
	var file: FileAccess = FileAccess.open(csv_path, FileAccess.WRITE)
	if file == null:
		printerr("balance_sim: cannot write CSV: %s (err %d)" % [csv_path, FileAccess.get_open_error()])
		return false
	file.store_line(_csv_header())
	for m in matches:
		file.store_line(_csv_row(m))
	file.close()
	print("CSV written: %s (%d rows)" % [csv_path, matches.size()])
	return true


# ---------------------------------------------------------------------------
# 小工具
# ---------------------------------------------------------------------------
func _seat_desc(seats: Array) -> String:
	var parts: Array = []
	for i in range(4):
		parts.append("%s=%s" % [str(GameData.FACTIONS[i]["id"]), str(seats[i])])
	return ", ".join(parts)


func _ps_path_avg(ps: Dictionary) -> float:
	var n: int = int(ps["path_samples"])
	return float(ps["path_sum"]) / float(n) if n > 0 else 0.0


func _agg_avg_path(agg: Dictionary) -> float:
	var n: int = int(agg["path_samples"])
	return float(agg["path_sum"]) / float(n) if n > 0 else 0.0


func _avg_elim_time(agg: Dictionary) -> float:
	var n: int = int(agg["eliminated"])
	return float(agg["elim_time_sum"]) / float(n) if n > 0 else -1.0


func _avg(values: Array) -> float:
	if values.is_empty():
		return 0.0
	var total: float = 0.0
	for v in values:
		total += float(v)
	return total / float(values.size())


func _sum_f(values: Array) -> float:
	var total: float = 0.0
	for v in values:
		total += float(v)
	return total


func _min_f(values: Array) -> float:
	if values.is_empty():
		return 0.0
	var best: float = float(values[0])
	for v in values:
		best = minf(best, float(v))
	return best


func _max_f(values: Array) -> float:
	if values.is_empty():
		return 0.0
	var best: float = float(values[0])
	for v in values:
		best = maxf(best, float(v))
	return best


func _percentile(values: Array, p: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted: Array = values.duplicate()
	sorted.sort()
	var raw: int = int(ceil(p * float(sorted.size()))) - 1
	var idx: int = int(clampf(float(raw), 0.0, float(sorted.size() - 1)))
	return float(sorted[idx])


func _avg_div(total, count) -> float:
	var c: int = int(count)
	return float(total) / float(c) if c > 0 else 0.0


func _pct(part, whole) -> float:
	var w: int = int(whole)
	return 100.0 * float(part) / float(w) if w > 0 else 0.0


func _opt_sec(seconds: float) -> String:
	if seconds < 0.0:
		return "-"
	return "%.1fs" % seconds
