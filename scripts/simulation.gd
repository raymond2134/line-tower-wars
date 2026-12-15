class_name Simulation
extends RefCounted

## 純邏輯模擬（唔依賴 Godot 畫面）。
## 固定 30Hz tick、固定 RNG seed、指令式操作，方便日後做 PvP / 重播。

const SIDE_PLAYER := 0
const SIDE_AI := 1

const GAME_OVER_NONE := -2
const GAME_OVER_DRAW := -1

class Tower:
	var id: int = 0
	var lane: int = 0
	var owner: int = 0
	var col: int = 0
	var row: int = 0
	var type_key: String = ""
	var level: int = 1
	var cooldown: float = 0.0
	var invested: int = 0
	var alive: bool = true

	func center() -> Vector2:
		return GameData.cell_center(lane, col, row)

class Creep:
	var id: int = 0
	var lane: int = 0
	var owner: int = 0
	var type_key: String = ""
	var hp: float = 0.0
	var max_hp: float = 0.0
	var speed: float = 0.0
	var bounty: int = 0
	var leak: int = 0
	var progress: float = 0.0
	var slow_mult: float = 1.0
	var slow_until: float = 0.0
	var radius: float = 12.0
	var alive: bool = true

	func pos() -> Vector2:
		var yoff: float = float((id % 5) - 2) * 7.0
		return Vector2(GameData.SPAWN_X - progress, GameData.path_y(lane) + yoff)

var difficulty_key: String = "normal"
var difficulty: Dictionary = {}
var rng := RandomNumberGenerator.new()

var gold: Array = [0, 0]
var base_hp: Array = [0, 0]
var kills: Array = [0, 0]
var wave: int = 1
var phase: String = "prep"
var prep_time_left: float = 0.0
var combat_elapsed: float = 0.0
var match_time_left: float = 0.0
var game_over: bool = false
var winner: int = GAME_OVER_NONE
var win_reason: String = ""

var sim_time: float = 0.0
var towers: Array = [[], []]
var creeps: Array = [[], []]
var pending_spawns: Array = []
var queued_sends: Array = [{}, {}]
var occupied: Dictionary = {}
var events: Array = []
var next_tower_id: int = 1
var next_creep_id: int = 1
var ai_plan_index: int = 0
var ai_send_fund: int = 0
var ai_defense_fund: int = 0


func new_game(diff_key: String) -> void:
	difficulty_key = diff_key if GameData.DIFFICULTIES.has(diff_key) else "normal"
	difficulty = GameData.DIFFICULTIES[difficulty_key]
	rng.seed = 20261215

	gold = [GameData.START_GOLD, int(difficulty["ai_start_gold"])]
	base_hp = [GameData.BASE_HP, GameData.BASE_HP]
	kills = [0, 0]
	wave = 1
	phase = "prep"
	prep_time_left = GameData.PREP_TIME
	combat_elapsed = 0.0
	match_time_left = GameData.MATCH_TIME
	game_over = false
	winner = GAME_OVER_NONE
	win_reason = ""
	sim_time = 0.0
	towers = [[], []]
	creeps = [[], []]
	pending_spawns = []
	queued_sends = [{}, {}]
	occupied = {}
	events = []
	next_tower_id = 1
	next_creep_id = 1
	ai_plan_index = 0
	ai_send_fund = 0
	ai_defense_fund = 0

	_ai_prepare()
	events.append({"kind": "wave_start", "wave": wave})


func tick(dt: float) -> void:
	if game_over:
		return
	sim_time += dt
	match_time_left -= dt
	if match_time_left <= 0.0:
		match_time_left = 0.0
		_timeout_finish()
		return

	if phase == "prep":
		prep_time_left -= dt
		if prep_time_left <= 0.0:
			prep_time_left = 0.0
			_start_combat()
	elif phase == "combat":
		combat_elapsed += dt

	_spawn_pending(dt)
	_update_creeps(dt)
	_update_towers(dt)
	_cleanup_creeps()

	if base_hp[0] <= 0 or base_hp[1] <= 0:
		_base_finish()
		return

	if phase == "combat":
		if pending_spawns.is_empty() and _total_creeps() == 0:
			_end_combat()


# ---------------------------------------------------------------------------
# 玩家操作 API
# ---------------------------------------------------------------------------

func try_build_tower(lane: int, col: int, row: int, type_key: String) -> String:
	if game_over:
		return "遊戲已結束"
	if lane != GameData.LANE_PLAYER:
		return "只可以喺自己防線起塔"
	if not GameData.TOWERS.has(type_key):
		return "無效塔種"
	if col < 0 or col >= GameData.COLS or row < 0 or row >= GameData.ROWS:
		return "無效格仔"
	if row == GameData.PATH_ROW:
		return "行軍路線唔可以起塔"
	if occupied.has(_cell_key(lane, col, row)):
		return "呢格已經有塔"
	var cost: int = int(GameData.TOWERS[type_key]["cost"])
	if int(gold[SIDE_PLAYER]) < cost:
		return "金幣不足"
	gold[SIDE_PLAYER] = int(gold[SIDE_PLAYER]) - cost
	var t := _make_tower(lane, col, row, type_key, 1)
	events.append({"kind": "build", "side": SIDE_PLAYER, "pos": t.center(), "type": type_key})
	return ""


func try_upgrade_tower(tower_id: int) -> String:
	if game_over:
		return "遊戲已結束"
	var t := get_tower(tower_id)
	if t == null or not t.alive:
		return "搵唔到呢座塔"
	if t.lane != GameData.LANE_PLAYER:
		return "唔可以升級對手嘅塔"
	if t.level >= GameData.MAX_TOWER_LEVEL:
		return "已經係最高級"
	var cost: int = GameData.tower_upgrade_cost(t.type_key, t.level)
	if int(gold[SIDE_PLAYER]) < cost:
		return "金幣不足"
	gold[SIDE_PLAYER] = int(gold[SIDE_PLAYER]) - cost
	t.level += 1
	t.invested += cost
	events.append({"kind": "upgrade", "side": SIDE_PLAYER, "pos": t.center(), "type": t.type_key, "level": t.level})
	return ""


func try_sell_tower(tower_id: int) -> String:
	if game_over:
		return "遊戲已結束"
	var t := get_tower(tower_id)
	if t == null or not t.alive:
		return "搵唔到呢座塔"
	if t.lane != GameData.LANE_PLAYER:
		return "唔可以賣對手嘅塔"
	var refund: int = int(round(float(t.invested) * GameData.SELL_REFUND))
	t.alive = false
	occupied.erase(_cell_key(t.lane, t.col, t.row))
	var arr: Array = towers[t.lane]
	var idx := arr.find(t)
	if idx >= 0:
		arr.remove_at(idx)
	gold[SIDE_PLAYER] = int(gold[SIDE_PLAYER]) + refund
	events.append({"kind": "sell", "side": SIDE_PLAYER, "pos": t.center(), "refund": refund})
	return ""


func try_queue_send(side: int, type_key: String) -> String:
	if game_over:
		return "遊戲已結束"
	if phase != "prep":
		return "只可以喺準備階段出兵"
	if not GameData.UNITS.has(type_key):
		return "無效兵種"
	var current: int = int(queued_sends[side].get(type_key, 0))
	if current >= GameData.MAX_SEND_PER_TYPE:
		return "呢種兵今輪已達上限"
	var cost: int = int(GameData.UNITS[type_key]["cost"])
	if int(gold[side]) < cost:
		return "金幣不足"
	gold[side] = int(gold[side]) - cost
	queued_sends[side][type_key] = current + 1
	events.append({"kind": "queue_send", "side": side, "unit": type_key})
	return ""


func start_combat_now() -> void:
	if game_over or phase != "prep":
		return
	_start_combat()


func get_tower(tower_id: int) -> Tower:
	for lane in [0, 1]:
		for t in towers[lane]:
			if t.id == tower_id:
				return t
	return null


func get_tower_at(lane: int, col: int, row: int) -> Tower:
	var key := _cell_key(lane, col, row)
	if not occupied.has(key):
		return null
	var t: Tower = occupied[key]
	if t == null or not t.alive:
		return null
	return t


func tower_sell_value(t: Tower) -> int:
	return int(round(float(t.invested) * GameData.SELL_REFUND))


func total_creeps_in_lane(lane: int) -> int:
	var n := 0
	for c in creeps[lane]:
		if c.alive:
			n += 1
	return n


func player_queued_count(type_key: String) -> int:
	return int(queued_sends[SIDE_PLAYER].get(type_key, 0))


# ---------------------------------------------------------------------------
# 內部流程
# ---------------------------------------------------------------------------

func _cell_key(lane: int, col: int, row: int) -> int:
	return lane * 10000 + row * 100 + col


func _make_tower(lane: int, col: int, row: int, type_key: String, level: int) -> Tower:
	var t := Tower.new()
	t.id = next_tower_id
	next_tower_id += 1
	t.lane = lane
	t.owner = lane
	t.col = col
	t.row = row
	t.type_key = type_key
	t.level = level
	t.invested = int(GameData.TOWERS[type_key]["cost"])
	towers[lane].append(t)
	occupied[_cell_key(lane, col, row)] = t
	return t


func _start_combat() -> void:
	phase = "combat"
	prep_time_left = 0.0
	combat_elapsed = 0.0
	pending_spawns = []
	var lane_delays: Array = [0.0, 0.0]
	for side in [SIDE_PLAYER, SIDE_AI]:
		var lane: int = 1 - side
		for key in GameData.UNIT_ORDER:
			var num: int = int(queued_sends[side].get(key, 0))
			if num <= 0:
				continue
			var def: Dictionary = GameData.UNITS[key]
			var count: int = int(def["count"])
			for _n in range(num):
				for _i in range(count):
					pending_spawns.append({
						"lane": lane,
						"side": side,
						"type_key": key,
						"delay": float(lane_delays[lane]),
					})
					lane_delays[lane] = float(lane_delays[lane]) + (0.10 if count > 1 else 0.0)
				lane_delays[lane] = float(lane_delays[lane]) + 0.15
	queued_sends[SIDE_PLAYER] = {}
	queued_sends[SIDE_AI] = {}
	events.append({"kind": "combat_start", "wave": wave})


func _spawn_pending(dt: float) -> void:
	if pending_spawns.is_empty():
		return
	var remaining: Array = []
	for s in pending_spawns:
		s["delay"] = float(s["delay"]) - dt
		if float(s["delay"]) <= 0.0:
			_spawn_creep(int(s["lane"]), int(s["side"]), str(s["type_key"]))
		else:
			remaining.append(s)
	pending_spawns = remaining


func _spawn_creep(lane: int, side: int, type_key: String) -> void:
	var def: Dictionary = GameData.UNITS[type_key]
	var c := Creep.new()
	c.id = next_creep_id
	next_creep_id += 1
	c.lane = lane
	c.owner = side
	c.type_key = type_key
	c.hp = float(def["hp"])
	c.max_hp = float(def["hp"])
	c.speed = float(def["speed"])
	c.bounty = int(def["bounty"])
	c.leak = int(def["leak"])
	c.radius = float(def["radius"])
	c.progress = 0.0
	creeps[lane].append(c)
	events.append({"kind": "spawn", "pos": c.pos(), "type": type_key, "side": side, "lane": lane})


func _update_creeps(dt: float) -> void:
	for lane in [0, 1]:
		for c in creeps[lane]:
			if not c.alive:
				continue
			var mult := 1.0
			if sim_time < c.slow_until:
				mult = c.slow_mult
			c.progress += c.speed * mult * dt
			if c.progress >= GameData.PATH_LEN:
				c.alive = false
				var target_side: int = lane
				base_hp[target_side] = int(base_hp[target_side]) - c.leak
				events.append({
					"kind": "leak",
					"side": target_side,
					"pos": Vector2(GameData.END_X, GameData.path_y(lane)),
					"amount": c.leak,
					"type": c.type_key,
				})


func _update_towers(dt: float) -> void:
	for lane in [0, 1]:
		for t in towers[lane]:
			if not t.alive:
				continue
			if t.cooldown > 0.0:
				t.cooldown = max(0.0, t.cooldown - dt)
				if t.cooldown > 0.0:
					continue
			var target := _find_target(t)
			if target == null:
				continue
			_fire_tower(t, target)
			var rate: float = float(GameData.TOWERS[t.type_key]["rate"])
			t.cooldown = 1.0 / max(0.01, rate)


func _find_target(t: Tower) -> Creep:
	var best: Creep = null
	var rng_range: float = GameData.tower_range(t.type_key)
	var center := t.center()
	for c in creeps[t.lane]:
		if not c.alive:
			continue
		if c.pos().distance_to(center) <= rng_range:
			if best == null or c.progress > best.progress:
				best = c
	return best


func _fire_tower(t: Tower, target: Creep) -> void:
	var type_key: String = t.type_key
	var tdef: Dictionary = GameData.TOWERS[type_key]
	var dmg: float = GameData.tower_damage(type_key, t.level)
	var from := t.center()
	var target_pos := target.pos()
	events.append({"kind": "shot", "type": type_key, "from": from, "to": target_pos, "level": t.level})
	match type_key:
		"cannon":
			var splash: float = float(tdef["splash"])
			events.append({"kind": "splash", "pos": target_pos, "radius": splash, "color": tdef["color"]})
			for c in creeps[t.lane]:
				if c.alive and c.pos().distance_to(target_pos) <= splash:
					_damage_creep(c, dmg, t.lane)
		"frost":
			var slow_amt: float = GameData.tower_slow(type_key, t.level)
			var slow_dur: float = float(tdef["slow_dur"])
			var new_mult: float = 1.0 - slow_amt
			if sim_time < target.slow_until:
				target.slow_mult = min(target.slow_mult, new_mult)
			else:
				target.slow_mult = new_mult
			target.slow_until = max(target.slow_until, sim_time + slow_dur)
			events.append({"kind": "frost", "pos": target_pos, "radius": 22.0, "color": tdef["color"]})
			_damage_creep(target, dmg, t.lane)
		_:
			_damage_creep(target, dmg, t.lane)


func _damage_creep(c: Creep, dmg: float, defender_side: int) -> void:
	if not c.alive:
		return
	c.hp -= dmg
	if c.hp <= 0.0:
		c.hp = 0.0
		c.alive = false
		var gain: int = c.bounty
		gold[defender_side] = int(gold[defender_side]) + gain
		kills[defender_side] = int(kills[defender_side]) + 1
		events.append({
			"kind": "kill",
			"pos": c.pos(),
			"side": defender_side,
			"bounty": gain,
			"type": c.type_key,
		})


func _cleanup_creeps() -> void:
	for lane in [0, 1]:
		var alive_list: Array = []
		for c in creeps[lane]:
			if c.alive:
				alive_list.append(c)
		creeps[lane] = alive_list


func _total_creeps() -> int:
	return total_creeps_in_lane(0) + total_creeps_in_lane(1)


func _end_combat() -> void:
	gold[SIDE_PLAYER] = int(gold[SIDE_PLAYER]) + GameData.WAVE_INCOME
	gold[SIDE_AI] = int(gold[SIDE_AI]) + int(difficulty["ai_income"])
	events.append({"kind": "wave_end", "wave": wave, "income": GameData.WAVE_INCOME})
	wave += 1
	phase = "prep"
	prep_time_left = GameData.PREP_TIME
	combat_elapsed = 0.0
	queued_sends = [{}, {}]
	_ai_prepare()
	events.append({"kind": "wave_start", "wave": wave})


func _base_finish() -> void:
	if game_over:
		return
	game_over = true
	if base_hp[0] <= 0 and base_hp[1] <= 0:
		winner = GAME_OVER_DRAW
	elif base_hp[0] <= 0:
		winner = SIDE_AI
	else:
		winner = SIDE_PLAYER
	win_reason = "base"
	events.append({"kind": "game_over", "winner": winner, "reason": win_reason})


func _timeout_finish() -> void:
	if game_over:
		return
	game_over = true
	if int(base_hp[0]) > int(base_hp[1]):
		winner = SIDE_PLAYER
	elif int(base_hp[1]) > int(base_hp[0]):
		winner = SIDE_AI
	elif int(kills[0]) > int(kills[1]):
		winner = SIDE_PLAYER
	elif int(kills[1]) > int(kills[0]):
		winner = SIDE_AI
	else:
		winner = GAME_OVER_DRAW
	win_reason = "time"
	events.append({"kind": "game_over", "winner": winner, "reason": win_reason})


# ---------------------------------------------------------------------------
# AI
# ---------------------------------------------------------------------------

## AI 將手上金幣（起手金、每波收入、擊殺賞金）按難度比例拆成兩個虛擬基金：
## 出兵基金同防守基金。咁樣 AI 唔會因為逐隻兵扣錢而永遠儲唔夠起塔，
## 同時防守基金亦會自動滾存，夠錢就起塔或升級。
func _ai_sync_funds() -> void:
	var tracked: int = ai_send_fund + ai_defense_fund
	var extra: int = int(gold[SIDE_AI]) - tracked
	if extra <= 0:
		return
	var ratio: float = float(difficulty["ai_send_ratio"])
	var to_send: int = int(floor(float(extra) * ratio))
	ai_send_fund += to_send
	ai_defense_fund += extra - to_send


func _ai_prepare() -> void:
	if game_over:
		return
	_ai_sync_funds()
	_ai_buy_defense()
	_ai_buy_sends()


func _ai_buy_sends() -> void:
	var budget: int = min(ai_send_fund, int(gold[SIDE_AI]))
	var weights := _ai_unit_weights()
	var spent := 0
	var guard := 0
	while guard < 80:
		guard += 1
		var options: Array = []
		var total_weight := 0.0
		for key in GameData.UNIT_ORDER:
			if not weights.has(key):
				continue
			var w: float = float(weights[key])
			if w <= 0.0:
				continue
			if int(queued_sends[SIDE_AI].get(key, 0)) >= GameData.MAX_SEND_PER_TYPE:
				continue
			var cost: int = int(GameData.UNITS[key]["cost"])
			if spent + cost > budget:
				continue
			if int(gold[SIDE_AI]) < cost:
				continue
			options.append([key, w, cost])
			total_weight += w
		if options.is_empty():
			break
		var r: float = rng.randf() * total_weight
		var pick_key: String = str(options[0][0])
		var pick_cost: int = int(options[0][2])
		for o in options:
			r -= float(o[1])
			if r <= 0.0:
				pick_key = str(o[0])
				pick_cost = int(o[2])
				break
		var err := try_queue_send(SIDE_AI, pick_key)
		if err != "":
			break
		spent += pick_cost
	ai_send_fund = max(0, ai_send_fund - spent)


func _ai_unit_weights() -> Dictionary:
	var w := {
		"runner": 1.0 if wave <= 2 else 0.7,
		"swarm": 0.35 if wave <= 2 else 0.8,
		"brute": 0.0 if wave <= 1 else (0.5 if wave <= 3 else 0.9),
		"siege": 0.0 if wave <= 3 else (0.5 if wave <= 6 else 0.9),
	}
	if difficulty_key == "hard":
		w["brute"] = float(w["brute"]) * 1.3
		w["siege"] = float(w["siege"]) * 1.5
		w["runner"] = float(w["runner"]) * 0.85
	elif difficulty_key == "easy":
		w["runner"] = float(w["runner"]) + 0.5
		w["brute"] = float(w["brute"]) * 0.6
		w["siege"] = float(w["siege"]) * 0.5
	return w


func _ai_buy_defense() -> void:
	var budget: int = min(ai_defense_fund, int(gold[SIDE_AI]))
	var spent := 0
	var guard := 0
	while guard < 100:
		guard += 1
		var remaining: int = budget - spent
		var ai_towers: Array = towers[GameData.LANE_AI]
		var desired_count: int = min(12, 2 + int(wave / 2))
		var free_cells: Array = _ai_free_cells()
		var build_type := _ai_next_build_type(remaining)
		var build_cost := 999999
		if build_type != "":
			build_cost = int(GameData.TOWERS[build_type]["cost"])
		var can_build: bool = build_type != "" and not free_cells.is_empty() and build_cost <= remaining

		var best_tower: Tower = null
		var best_cost := 999999
		for t in ai_towers:
			if not t.alive or t.level >= GameData.MAX_TOWER_LEVEL:
				continue
			var cost: int = GameData.tower_upgrade_cost(t.type_key, t.level)
			if cost > remaining:
				continue
			if best_tower == null or cost < best_cost or (cost == best_cost and t.level < best_tower.level):
				best_tower = t
				best_cost = cost
		var can_upgrade: bool = best_tower != null

		if not can_build and not can_upgrade:
			break

		var choose_build := false
		if can_build:
			if not can_upgrade:
				choose_build = true
			elif ai_towers.size() < desired_count:
				choose_build = true
			elif build_cost <= best_cost and rng.randf() < 0.35:
				choose_build = true

		if choose_build:
			var cell: Vector2i = free_cells[0]
			gold[SIDE_AI] = int(gold[SIDE_AI]) - build_cost
			spent += build_cost
			var t := _make_tower(GameData.LANE_AI, cell.x, cell.y, build_type, 1)
			ai_plan_index += 1
			events.append({"kind": "build", "side": SIDE_AI, "pos": t.center(), "type": build_type})
		else:
			gold[SIDE_AI] = int(gold[SIDE_AI]) - best_cost
			spent += best_cost
			best_tower.level += 1
			best_tower.invested += best_cost
			events.append({
				"kind": "upgrade",
				"side": SIDE_AI,
				"pos": best_tower.center(),
				"type": best_tower.type_key,
				"level": best_tower.level,
			})
	ai_defense_fund = max(0, ai_defense_fund - spent)


func _ai_next_build_type(available: int) -> String:
	var plan: Array = GameData.AI_BUILD_PLAN
	var key: String = str(plan[ai_plan_index % plan.size()])
	if available >= int(GameData.TOWERS[key]["cost"]):
		return key
	if available >= int(GameData.TOWERS["arrow"]["cost"]):
		return "arrow"
	return ""


func _ai_free_cells() -> Array:
	var out: Array = []
	# 第一輪：每條分散嘅欄起一座，上下行梅花間竹
	for i in range(GameData.AI_COL_ORDER.size()):
		var col: int = int(GameData.AI_COL_ORDER[i])
		var row: int = 1 if i % 2 == 0 else 3
		if not occupied.has(_cell_key(GameData.LANE_AI, col, row)):
			out.append(Vector2i(col, row))
	# 第二輪：同欄另一行
	for i in range(GameData.AI_COL_ORDER.size()):
		var col: int = int(GameData.AI_COL_ORDER[i])
		var row: int = 3 if i % 2 == 0 else 1
		if not occupied.has(_cell_key(GameData.LANE_AI, col, row)):
			out.append(Vector2i(col, row))
	# 第三輪：最外行
	for col in GameData.AI_COL_ORDER:
		if not occupied.has(_cell_key(GameData.LANE_AI, int(col), 0)):
			out.append(Vector2i(int(col), 0))
	return out
