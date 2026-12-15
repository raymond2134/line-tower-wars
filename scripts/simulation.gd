class_name Simulation
extends RefCounted
## 純邏輯模擬：30Hz 固定 tick、固定 seed、確定性、唔依賴任何畫面／節點。
## 規則：迷宮式 flow-field 尋路、永久收入出兵、20 秒收入結算、45 秒保底波、
## 隱形／哨塔、破城拆塔、12 分鐘超時 tiebreak。

const SIDE_PLAYER := GameData.SIDE_PLAYER
const SIDE_AI := GameData.SIDE_AI
const GAME_OVER_NONE := -2
const GAME_OVER_DRAW := -1
const LEAK_X := -0.25
const EXIT_TARGET_X := -0.45

class Tower:
	var id: int = 0
	var side: int = 0
	var type_key: String = ""
	var col: int = 0
	var row: int = 0
	var level: int = 1
	var hp: float = 1.0
	var max_hp: float = 1.0
	var cooldown: float = 0.0
	var kills: int = 0

	func center() -> Vector2:
		return Vector2(float(col) + 0.5, float(row) + 0.5)

class Creep:
	var id: int = 0
	## 派怪方；-1 代表系統保底波。
	var owner_side: int = -1
	## 目標防守方（同時係所在賽道）。
	var lane: int = 0
	var type_key: String = ""
	var hp: float = 1.0
	var max_hp: float = 1.0
	var x: float = 0.0
	var y: float = 0.0
	var speed: float = 1.0
	var armor: int = 0
	var bounty_scale: float = 1.0
	var leak: int = 1
	var slow_until: float = 0.0
	var slow_pct: float = 0.0
	var revealed: bool = true
	var attack_cooldown: float = 0.0
	var target_tower_id: int = -1
	var alive: bool = true

# ---------------------------------------------------------------------------
# 狀態
# ---------------------------------------------------------------------------
var difficulty_key: String = "normal"
var difficulty: Dictionary = {}
var rng := RandomNumberGenerator.new()

var sim_time: float = 0.0
var next_income_at: float = GameData.INCOME_TICK
var income_tick: int = 0
var next_safe_wave_at: float = GameData.SAFE_WAVE_INTERVAL
var safe_wave_count: int = 0

var gold: Array = [GameData.START_GOLD, GameData.START_GOLD]
var income: Array = [GameData.BASE_INCOME, GameData.BASE_INCOME]
var base_hp: Array = [GameData.BASE_HP, GameData.BASE_HP]
var kills: Array = [0, 0]
var total_income: Array = [0, 0]
var monsters_sent: Array = [0, 0]
var towers_built: Array = [0, 0]
var leaks_taken: Array = [0, 0]

var towers: Array = [[], []]
## creeps[lane]：目標係該賽道嘅怪（lane 0 = 打玩家，lane 1 = 打 AI）。
var creeps: Array = [[], []]
var occupied: Array = []
var flow_dists: Array = [[], []]
var events: Array = []

var game_over: bool = false
var winner: int = GAME_OVER_NONE
var win_reason: String = ""

var ai_enabled: bool = true
var player_bot: String = ""

var _next_tower_id: int = 1
var _next_creep_id: int = 1
var _bot_timers: Array = [0.0, 0.0]
var _bot_cycle_index: Array = [0, 0]

# ---------------------------------------------------------------------------
# 開局
# ---------------------------------------------------------------------------
func _init() -> void:
	new_game("normal", 1)

func new_game(p_difficulty_key: String = "normal", p_seed: int = 1, p_player_bot: String = "", p_ai_enabled: bool = true) -> void:
	difficulty_key = p_difficulty_key if GameData.DIFFICULTIES.has(p_difficulty_key) else "normal"
	difficulty = GameData.DIFFICULTIES[difficulty_key]
	rng.seed = p_seed
	sim_time = 0.0
	next_income_at = GameData.INCOME_TICK
	income_tick = 0
	next_safe_wave_at = GameData.SAFE_WAVE_INTERVAL
	safe_wave_count = 0
	gold = [GameData.START_GOLD, GameData.START_GOLD]
	income = [GameData.BASE_INCOME, GameData.BASE_INCOME]
	base_hp = [GameData.BASE_HP, GameData.BASE_HP]
	kills = [0, 0]
	total_income = [0, 0]
	monsters_sent = [0, 0]
	towers_built = [0, 0]
	leaks_taken = [0, 0]
	towers = [[], []]
	creeps = [[], []]
	events = []
	occupied = [_blank_cells(), _blank_cells()]
	flow_dists = [[], []]
	game_over = false
	winner = GAME_OVER_NONE
	win_reason = ""
	ai_enabled = p_ai_enabled
	player_bot = p_player_bot
	_next_tower_id = 1
	_next_creep_id = 1
	_bot_timers = [0.0, 0.0]
	_bot_cycle_index = [0, 0]
	_recompute_flow(SIDE_PLAYER)
	_recompute_flow(SIDE_AI)

func _blank_cells() -> Array:
	var arr: Array = []
	arr.resize(GameData.COLS * GameData.ROWS)
	arr.fill(false)
	return arr

# ---------------------------------------------------------------------------
# 主循環
# ---------------------------------------------------------------------------
func step(dt: float = GameData.FIXED_DT) -> void:
	if game_over:
		return
	sim_time += dt
	_process_income()
	_process_safe_wave()
	_process_bots(dt)
	_reveal_invisibles()
	_update_movement(dt)
	if game_over:
		return
	_update_combat(dt)
	_check_end()

func drain_events() -> Array:
	var out: Array = events
	events = []
	return out

func next_income_left() -> float:
	return maxf(0.0, next_income_at - sim_time)

func next_safe_wave_left() -> float:
	return maxf(0.0, next_safe_wave_at - sim_time)

func match_time_left() -> float:
	return maxf(0.0, GameData.MATCH_TIME - sim_time)

# ---------------------------------------------------------------------------
# 收入／保底波
# ---------------------------------------------------------------------------
func _process_income() -> void:
	var guard := 0
	while sim_time >= next_income_at and guard < 100:
		guard += 1
		income_tick += 1
		next_income_at += GameData.INCOME_TICK
		for side in 2:
			if base_hp[side] <= 0:
				continue
			var amount: int = int(income[side])
			gold[side] = int(gold[side]) + amount
			total_income[side] = int(total_income[side]) + amount
			events.append({
				"type": "income",
				"side": side,
				"amount": amount,
				"tick": income_tick,
			})

func _process_safe_wave() -> void:
	var guard := 0
	while sim_time >= next_safe_wave_at and guard < 100:
		guard += 1
		safe_wave_count += 1
		next_safe_wave_at += GameData.SAFE_WAVE_INTERVAL
		var count: int = 2 + int(floor(sim_time / 180.0))
		for lane in 2:
			if base_hp[lane] <= 0:
				continue
			for _i in count:
				_spawn_creep(-1, lane, "grunt", 0.5)
		events.append({
			"type": "safe_wave",
			"count": count,
			"wave": safe_wave_count,
		})

# ---------------------------------------------------------------------------
# Flow field／迷宮
# ---------------------------------------------------------------------------
func _idx(col: int, row: int) -> int:
	return row * GameData.COLS + col

func _in_bounds(col: int, row: int) -> bool:
	return col >= 0 and col < GameData.COLS and row >= 0 and row < GameData.ROWS

func _cell_blocked(lane: int, col: int, row: int) -> bool:
	if not _in_bounds(col, row):
		return true
	return bool(occupied[lane][_idx(col, row)])

func _recompute_flow(lane: int) -> void:
	var total: int = GameData.COLS * GameData.ROWS
	var dist: Array = []
	dist.resize(total)
	dist.fill(GameData.INF)
	var occ: Array = occupied[lane]
	var exit_idx: int = _idx(GameData.EXIT_CELL.x, GameData.EXIT_CELL.y)
	if not bool(occ[exit_idx]):
		dist[exit_idx] = 0
		var queue: Array = [GameData.EXIT_CELL]
		var head := 0
		while head < queue.size():
			var cell: Vector2i = queue[head]
			head += 1
			var d: int = int(dist[_idx(cell.x, cell.y)])
			var dirs := [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]
			for dv in dirs:
				var nx: int = cell.x + dv.x
				var ny: int = cell.y + dv.y
				if not _in_bounds(nx, ny):
					continue
				var ni: int = _idx(nx, ny)
				if bool(occ[ni]):
					continue
				if int(dist[ni]) == GameData.INF:
					dist[ni] = d + 1
					queue.append(Vector2i(nx, ny))
	flow_dists[lane] = dist

func lane_path_length(lane: int) -> int:
	if lane < 0 or lane > 1:
		return 0
	var dist: Array = flow_dists[lane]
	if dist.is_empty():
		return 0
	var entry_d: int = int(dist[_idx(GameData.ENTRY_CELL.x, GameData.ENTRY_CELL.y)])
	if entry_d >= GameData.INF:
		return 0
	return entry_d

func _creep_cell(c: Creep) -> Vector2i:
	return Vector2i(
		clampi(int(floor(c.x)), 0, GameData.COLS - 1),
		clampi(int(floor(c.y)), 0, GameData.ROWS - 1)
	)

func _creep_in_cell(lane: int, col: int, row: int) -> bool:
	for c in creeps[lane]:
		if not c.alive:
			continue
		if floor(c.x) == float(col) and floor(c.y) == float(row):
			return true
	return false

## 臨時封住一格，計新路線長度；若封死入口或困住場上任何怪，回傳 -1。
func _path_len_if_blocked(lane: int, col: int, row: int) -> int:
	var idx: int = _idx(col, row)
	if bool(occupied[lane][idx]):
		return -1
	occupied[lane][idx] = true
	_recompute_flow(lane)
	var dist: Array = flow_dists[lane]
	var entry_d: int = int(dist[_idx(GameData.ENTRY_CELL.x, GameData.ENTRY_CELL.y)])
	var ok: bool = entry_d < GameData.INF
	if ok:
		for c in creeps[lane]:
			if not c.alive:
				continue
			var cc: Vector2i = _creep_cell(c)
			if int(dist[_idx(cc.x, cc.y)]) >= GameData.INF:
				ok = false
				break
	occupied[lane][idx] = false
	_recompute_flow(lane)
	if not ok:
		return -1
	return entry_d

func preview_build(lane: int, col: int, row: int, type_key: String = "") -> Dictionary:
	if game_over:
		return {"ok": false, "reason": "game_over", "path_len": 0}
	if lane < 0 or lane > 1:
		return {"ok": false, "reason": "bounds", "path_len": 0}
	if not _in_bounds(col, row) or not _in_bounds(GameData.ENTRY_CELL.x, GameData.ENTRY_CELL.y):
		return {"ok": false, "reason": "bounds", "path_len": 0}
	if GameData.is_no_build(col, row):
		return {"ok": false, "reason": "no_build", "path_len": 0}
	if bool(occupied[lane][_idx(col, row)]):
		return {"ok": false, "reason": "occupied", "path_len": 0}
	if _creep_in_cell(lane, col, row):
		return {"ok": false, "reason": "creep", "path_len": 0}
	if type_key != "":
		if not GameData.TOWERS.has(type_key):
			return {"ok": false, "reason": "not_found", "path_len": 0}
		if int(gold[lane]) < int(GameData.TOWERS[type_key]["cost"]):
			return {"ok": false, "reason": "gold", "path_len": 0}
	var new_len: int = _path_len_if_blocked(lane, col, row)
	if new_len < 0:
		return {"ok": false, "reason": "would_block", "path_len": 0}
	return {"ok": true, "reason": "", "path_len": new_len}

# ---------------------------------------------------------------------------
# 玩家／AI 共用指令 API（lane == side）
# ---------------------------------------------------------------------------
func try_build_tower(lane: int, col: int, row: int, type_key: String) -> String:
	if game_over:
		return "game_over"
	if lane < 0 or lane > 1:
		return "bounds"
	if not _in_bounds(col, row):
		return "bounds"
	if not GameData.TOWERS.has(type_key):
		return "not_found"
	if GameData.is_no_build(col, row):
		return "no_build"
	if bool(occupied[lane][_idx(col, row)]):
		return "occupied"
	if _creep_in_cell(lane, col, row):
		return "creep"
	var cost: int = int(GameData.TOWERS[type_key]["cost"])
	if int(gold[lane]) < cost:
		return "gold"
	var new_len: int = _path_len_if_blocked(lane, col, row)
	if new_len < 0:
		return "would_block"

	gold[lane] = int(gold[lane]) - cost
	occupied[lane][_idx(col, row)] = true
	_recompute_flow(lane)

	var t := Tower.new()
	t.id = _next_tower_id
	_next_tower_id += 1
	t.side = lane
	t.type_key = type_key
	t.col = col
	t.row = row
	t.level = 1
	t.max_hp = GameData.tower_max_hp(type_key, 1)
	t.hp = t.max_hp
	t.cooldown = 0.0
	towers[lane].append(t)
	towers_built[lane] = int(towers_built[lane]) + 1
	events.append({
		"type": "build",
		"side": lane,
		"tower_id": t.id,
		"tower_type": type_key,
		"col": col,
		"row": row,
	})
	return ""

func try_upgrade_tower(tower_id: int, side: int = SIDE_PLAYER) -> String:
	if game_over:
		return "game_over"
	var tw: Tower = _find_tower_on_side(tower_id, side)
	if tw == null:
		return "not_found"
	if tw.level >= GameData.MAX_TOWER_LEVEL:
		return "max_level"
	var cost: int = GameData.tower_upgrade_cost(tw.type_key)
	if int(gold[side]) < cost:
		return "gold"
	gold[side] = int(gold[side]) - cost
	tw.level += 1
	tw.max_hp = GameData.tower_max_hp(tw.type_key, tw.level)
	tw.hp = tw.max_hp
	events.append({
		"type": "upgrade",
		"side": side,
		"tower_id": tw.id,
		"tower_type": tw.type_key,
		"col": tw.col,
		"row": tw.row,
		"level": tw.level,
	})
	return ""

func try_sell_tower(tower_id: int, side: int = SIDE_PLAYER) -> String:
	if game_over:
		return "game_over"
	var tw: Tower = _find_tower_on_side(tower_id, side)
	if tw == null:
		return "not_found"
	if tw.level > 1:
		return "sell_locked"
	var refund: int = GameData.tower_sell_value(tw.type_key)
	var arr: Array = towers[side]
	arr.erase(tw)
	occupied[side][_idx(tw.col, tw.row)] = false
	_recompute_flow(side)
	gold[side] = int(gold[side]) + refund
	events.append({
		"type": "sell",
		"side": side,
		"tower_id": tw.id,
		"tower_type": tw.type_key,
		"col": tw.col,
		"row": tw.row,
		"refund": refund,
	})
	return ""

func try_send(side: int, unit_key: String) -> String:
	if game_over:
		return "game_over"
	if side < 0 or side > 1 or not GameData.UNITS.has(unit_key):
		return "not_found"
	var cost: int = int(GameData.UNITS[unit_key]["cost"])
	if int(gold[side]) < cost:
		return "gold"
	gold[side] = int(gold[side]) - cost
	var gain: int = int(GameData.UNITS[unit_key]["income_gain"])
	income[side] = int(income[side]) + gain
	monsters_sent[side] = int(monsters_sent[side]) + 1
	var lane: int = 1 - side
	var c := _spawn_creep(side, lane, unit_key, 1.0)
	events.append({
		"type": "send",
		"side": side,
		"lane": lane,
		"unit_type": unit_key,
		"income_gain": gain,
		"creep_id": c.id,
	})
	return ""

func _spawn_creep(owner_side: int, lane: int, type_key: String, bounty_scale: float = 1.0) -> Creep:
	var def: Dictionary = GameData.UNITS[type_key]
	var c := Creep.new()
	c.id = _next_creep_id
	_next_creep_id += 1
	c.owner_side = owner_side
	c.lane = lane
	c.type_key = type_key
	c.max_hp = float(def["hp"])
	c.hp = c.max_hp
	var near_count := 0
	for other in creeps[lane]:
		if other.alive and other.x > float(GameData.COLS) - 0.5:
			near_count += 1
	c.x = float(GameData.COLS) + 0.6 + float(near_count % 8) * 0.18
	c.y = GameData.SPAWN_Y + rng.randf_range(-0.28, 0.28)
	c.speed = float(def["speed"])
	c.armor = int(def["armor"])
	c.bounty_scale = bounty_scale
	c.leak = int(def["leak"])
	c.alive = true
	var traits: Array = def["traits"]
	if traits.has("invisible"):
		c.revealed = false
	else:
		c.revealed = true
	creeps[lane].append(c)
	return c

func _find_tower_on_side(tower_id: int, side: int) -> Tower:
	if side < 0 or side > 1:
		return null
	for tw in towers[side]:
		if tw.id == tower_id:
			return tw
	return null

func get_tower(tower_id: int) -> Tower:
	for side in 2:
		var tw: Tower = _find_tower_on_side(tower_id, side)
		if tw != null:
			return tw
	return null

func get_tower_at(lane: int, col: int, row: int) -> Tower:
	if lane < 0 or lane > 1 or not _in_bounds(col, row):
		return null
	for tw in towers[lane]:
		if tw.col == col and tw.row == row:
			return tw
	return null

func total_creeps_in_lane(lane: int) -> int:
	if lane < 0 or lane > 1:
		return 0
	var count := 0
	for c in creeps[lane]:
		if c.alive:
			count += 1
	return count

func tower_sell_value(tw: Tower) -> int:
	return GameData.tower_sell_value(tw.type_key)

func tower_upgrade_cost(tw: Tower) -> int:
	return GameData.tower_upgrade_cost(tw.type_key)

func tower_detect_radius(tw: Tower) -> float:
	return GameData.tower_detect(tw.type_key)

# ---------------------------------------------------------------------------
# 隱形／移動
# ---------------------------------------------------------------------------
func _reveal_invisibles() -> void:
	# 同 line-TD 參考一致：一旦被哨塔照到就永久現形，唔會行出範圍又再隱形。
	for side in 2:
		for tw in towers[side]:
			var det: float = GameData.tower_detect(tw.type_key)
			if det <= 0.0:
				continue
			var tc: Vector2 = tw.center()
			for c in creeps[side]:
				if not c.alive or not _is_invisible(c):
					continue
				if Vector2(c.x, c.y).distance_to(tc) <= det:
					c.revealed = true

func _is_invisible(c: Creep) -> bool:
	var traits: Array = GameData.UNITS[c.type_key]["traits"]
	return traits.has("invisible")

func _is_hidden(c: Creep) -> bool:
	return _is_invisible(c) and not c.revealed

func _is_siege(c: Creep) -> bool:
	var traits: Array = GameData.UNITS[c.type_key]["traits"]
	return traits.has("siege")

func _tower_in_reach(lane: int, c: Creep) -> Tower:
	var best: Tower = null
	var best_d := 1.0e9
	var p := Vector2(c.x, c.y)
	for tw in towers[lane]:
		var d: float = p.distance_to(tw.center())
		if d <= GameData.SIEGE_RANGE and d < best_d:
			best_d = d
			best = tw
	return best

func _destroy_tower(tw: Tower) -> void:
	var side: int = tw.side
	towers[side].erase(tw)
	occupied[side][_idx(tw.col, tw.row)] = false
	_recompute_flow(side)
	events.append({
		"type": "tower_destroyed",
		"side": side,
		"tower_id": tw.id,
		"tower_type": tw.type_key,
		"col": tw.col,
		"row": tw.row,
	})

func _next_move_target(lane: int, c: Creep) -> Vector2:
	var dist: Array = flow_dists[lane]
	var cx: int = clampi(int(floor(c.x)), 0, GameData.COLS - 1)
	var cy: int = clampi(int(floor(c.y)), 0, GameData.ROWS - 1)
	var cur_idx: int = _idx(cx, cy)
	var cur_d: int = int(dist[cur_idx])
	if cur_d == 0:
		return Vector2(EXIT_TARGET_X, GameData.EXIT_Y)
	var best_d: int = cur_d
	var best_cell := Vector2i(-1, -1)
	var dirs := [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]
	for dv in dirs:
		var nx: int = cx + dv.x
		var ny: int = cy + dv.y
		if not _in_bounds(nx, ny):
			continue
		var nd: int = int(dist[_idx(nx, ny)])
		if nd < best_d:
			best_d = nd
			best_cell = Vector2i(nx, ny)
	if best_cell.x >= 0:
		return Vector2(float(best_cell.x) + 0.5, float(best_cell.y) + 0.5)
	if cur_d >= GameData.INF:
		# 理論上唔會發生（起塔時已禁止困住任何怪），安全後備：向左行。
		return Vector2(c.x - 1.0, c.y)
	if c.x >= float(GameData.COLS):
		return Vector2(float(GameData.COLS) - 0.5, c.y)
	# 已經喺格中心但未有更低距離鄰格：向左鬆一格，避免原地震。
	return Vector2(float(cx) - 0.5, float(cy) + 0.5)

func _leak_creep(lane: int, c: Creep) -> void:
	c.alive = false
	if base_hp[lane] <= 0:
		return
	base_hp[lane] = maxi(0, int(base_hp[lane]) - c.leak)
	leaks_taken[lane] = int(leaks_taken[lane]) + c.leak
	events.append({
		"type": "leak",
		"lane": lane,
		"unit_type": c.type_key,
		"damage": c.leak,
		"x": 0.0,
		"y": c.y,
	})

func _update_movement(dt: float) -> void:
	for lane in 2:
		var alive_list: Array = []
		for c in creeps[lane]:
			if not c.alive:
				continue
			if _is_siege(c):
				if c.attack_cooldown > 0.0:
					c.attack_cooldown = maxf(0.0, c.attack_cooldown - dt)
				var tw: Tower = _tower_in_reach(lane, c)
				if tw != null:
					c.target_tower_id = tw.id
					if c.attack_cooldown <= 0.0:
						c.attack_cooldown = GameData.SIEGE_INTERVAL
						tw.hp -= GameData.SIEGE_DAMAGE
						events.append({
							"type": "siege_hit",
							"lane": lane,
							"tower_id": tw.id,
							"col": tw.col,
							"row": tw.row,
							"damage": GameData.SIEGE_DAMAGE,
						})
						if tw.hp <= 0.0:
							_destroy_tower(tw)
					alive_list.append(c)
					continue
				else:
					c.target_tower_id = -1
			var sp: float = c.speed
			if sim_time < c.slow_until:
				sp *= (1.0 - c.slow_pct)
			var target: Vector2 = _next_move_target(lane, c)
			var pos := Vector2(c.x, c.y)
			var delta: Vector2 = target - pos
			var length: float = delta.length()
			if length > 0.0001:
				var step_len: float = sp * dt
				if step_len >= length:
					c.x = target.x
					c.y = target.y
				else:
					c.x += delta.x / length * step_len
					c.y += delta.y / length * step_len
			c.y = clampf(c.y, 0.15, float(GameData.ROWS) - 0.15)
			if c.x <= LEAK_X:
				_leak_creep(lane, c)
				continue
			alive_list.append(c)
		creeps[lane] = alive_list

# ---------------------------------------------------------------------------
# 戰鬥
# ---------------------------------------------------------------------------
func _dist_field_at(lane: int, c: Creep) -> int:
	var cell: Vector2i = _creep_cell(c)
	var dist: Array = flow_dists[lane]
	if dist.is_empty():
		return GameData.INF
	return int(dist[_idx(cell.x, cell.y)])

func _update_combat(dt: float) -> void:
	for side in 2:
		if base_hp[side] <= 0:
			continue
		for tw in towers[side]:
			tw.cooldown -= dt
			if tw.cooldown > 0.0:
				continue
			var target: Creep = _pick_target(side, tw)
			if target == null:
				continue
			tw.cooldown = GameData.tower_interval(tw.type_key)
			var origin: Vector2 = tw.center()
			events.append({
				"type": "shot",
				"side": side,
				"lane": side,
				"tower_id": tw.id,
				"tower_type": tw.type_key,
				"from_x": origin.x,
				"from_y": origin.y,
				"x": target.x,
				"y": target.y,
			})
			var dmg: float = GameData.tower_damage(tw.type_key, tw.level)
			var target_pos := Vector2(target.x, target.y)
			_hit_creep(tw, target, dmg)
			var splash: float = GameData.tower_splash(tw.type_key)
			if splash > 0.0:
				var others: Array = []
				for other in creeps[side]:
					if other == target or not other.alive:
						continue
					if _is_hidden(other):
						continue
					if Vector2(other.x, other.y).distance_to(target_pos) <= splash:
						others.append(other)
				for other in others:
					_hit_creep(tw, other, dmg)
			var slow_pct: float = GameData.tower_slow_pct(tw.type_key)
			if slow_pct > 0.0 and target.alive:
				target.slow_pct = slow_pct
				target.slow_until = sim_time + GameData.tower_slow_dur(tw.type_key)

func _pick_target(side: int, tw: Tower) -> Creep:
	var range_tiles: float = GameData.tower_range(tw.type_key, tw.level)
	var tc: Vector2 = tw.center()
	var candidates: Array = []
	for c in creeps[side]:
		if not c.alive:
			continue
		if _is_hidden(c):
			continue
		if Vector2(c.x, c.y).distance_to(tc) > range_tiles:
			continue
		candidates.append(c)
	if candidates.is_empty():
		return null
	var targeting: String = String(GameData.TOWERS[tw.type_key]["targeting"])
	if targeting == "cluster":
		var splash: float = GameData.tower_splash(tw.type_key)
		var best: Creep = null
		var best_score := -1
		var best_dist := GameData.INF
		for cand in candidates:
			var cp := Vector2(cand.x, cand.y)
			var score := 0
			for other in candidates:
				if Vector2(other.x, other.y).distance_to(cp) <= splash:
					score += 1
			var cd: int = _dist_field_at(side, cand)
			if score > best_score or (score == best_score and cd < best_dist):
				best_score = score
				best_dist = cd
				best = cand
		return best
	var chosen: Creep = null
	var best_d: int = GameData.INF
	for c in candidates:
		var d: int = _dist_field_at(side, c)
		if d < best_d or (d == best_d and (chosen == null or c.id < chosen.id)):
			best_d = d
			chosen = c
	return chosen

func _hit_creep(tw: Tower, c: Creep, raw_damage: float) -> void:
	if not c.alive:
		return
	var dealt: float = maxf(1.0, raw_damage - float(c.armor))
	c.hp -= dealt
	if c.hp > 0.0:
		return
	c.alive = false
	var base_bounty: int = int(GameData.UNITS[c.type_key]["bounty"])
	var bounty: int = maxi(1, int(round(float(base_bounty) * c.bounty_scale)))
	gold[tw.side] = int(gold[tw.side]) + bounty
	kills[tw.side] = int(kills[tw.side]) + 1
	tw.kills += 1
	events.append({
		"type": "kill",
		"side": tw.side,
		"lane": c.lane,
		"unit_type": c.type_key,
		"x": c.x,
		"y": c.y,
		"bounty": bounty,
		"tower_id": tw.id,
	})

# ---------------------------------------------------------------------------
# 勝負
# ---------------------------------------------------------------------------
func _check_end() -> void:
	if game_over:
		return
	if int(base_hp[0]) <= 0 or int(base_hp[1]) <= 0:
		if int(base_hp[0]) <= 0 and int(base_hp[1]) > 0:
			_finish(SIDE_AI, "base")
		elif int(base_hp[1]) <= 0 and int(base_hp[0]) > 0:
			_finish(SIDE_PLAYER, "base")
		else:
			if int(kills[0]) > int(kills[1]):
				_finish(SIDE_PLAYER, "base")
			elif int(kills[1]) > int(kills[0]):
				_finish(SIDE_AI, "base")
			else:
				_finish(GAME_OVER_DRAW, "base")
		return
	if sim_time >= GameData.MATCH_TIME - 0.0001:
		_finish_timeout()

func _finish_timeout() -> void:
	if int(base_hp[0]) != int(base_hp[1]):
		_finish(SIDE_PLAYER if int(base_hp[0]) > int(base_hp[1]) else SIDE_AI, "timeout")
		return
	if int(kills[0]) != int(kills[1]):
		_finish(SIDE_PLAYER if int(kills[0]) > int(kills[1]) else SIDE_AI, "timeout")
		return
	if int(income[0]) != int(income[1]):
		_finish(SIDE_PLAYER if int(income[0]) > int(income[1]) else SIDE_AI, "timeout")
		return
	_finish(GAME_OVER_DRAW, "timeout")

func _finish(win: int, reason: String) -> void:
	if game_over:
		return
	game_over = true
	winner = win
	win_reason = reason
	events.append({
		"type": "game_over",
		"winner": win,
		"reason": reason,
	})

# ---------------------------------------------------------------------------
# AI／自動對局 bot
# ---------------------------------------------------------------------------
func _process_bots(dt: float) -> void:
	if player_bot != "":
		_bot_tick(SIDE_PLAYER, player_bot, dt)
	if ai_enabled:
		_bot_tick(SIDE_AI, difficulty_key, dt)

func _bot_tick(side: int, policy_key: String, dt: float) -> void:
	_bot_timers[side] = float(_bot_timers[side]) - dt
	if float(_bot_timers[side]) > 0.0:
		return
	var policy: Dictionary = GameData.bot_policy_for(policy_key)
	_bot_timers[side] = float(_bot_timers[side]) + float(policy["interval"])
	_bot_act(side, policy)

func _bot_act(side: int, policy: Dictionary) -> void:
	if game_over or int(base_hp[side]) <= 0:
		return
	var elapsed: float = sim_time
	var mine: Array = towers[side]
	var target_count: int = int(policy["tower_target_base"])
	var growth: float = float(policy["tower_growth"])
	if growth > 0.0:
		target_count = mini(
			int(policy["tower_target_cap"]),
			target_count + int(floor(elapsed / growth))
		)
	else:
		target_count = mini(int(policy["tower_target_cap"]), target_count)

	var share: float = float(policy["tower_share"])
	if elapsed < float(policy["early_time"]) or mine.size() < int(policy["min_towers"]):
		share = float(policy["tower_share_early"])
	var tower_budget: int = int(floor(float(gold[side]) * share))

	var template: Array = GameData.template_cells(String(policy["template"]))
	var tried: Array = []

	# 非簡單 AI 會好早補一座哨塔反隱（收入結算 2 次後，或者見到幽影）。
	var has_watcher := false
	for tw in mine:
		if tw.type_key == "watcher":
			has_watcher = true
			break
	if bool(policy["use_watcher"]) and not has_watcher and (income_tick >= 2 or _bot_sees_invisible(side)):
		var wcost: int = int(GameData.TOWERS["watcher"]["cost"])
		if wcost <= tower_budget:
			var wcell: Vector2i = _bot_pick_cell(side, template, tried)
			if wcell.x >= 0:
				tried.append(wcell)
				if try_build_tower(side, wcell.x, wcell.y, "watcher") == "":
					tower_budget -= wcost

	var attempts := 0
	while mine.size() < target_count and attempts < 14:
		attempts += 1
		var type_key: String = _bot_next_tower_type(side, policy, mine)
		var cost: int = int(GameData.TOWERS[type_key]["cost"])
		if cost > tower_budget:
			if type_key != "arrow" and int(GameData.TOWERS["arrow"]["cost"]) <= tower_budget:
				type_key = "arrow"
				cost = int(GameData.TOWERS["arrow"]["cost"])
			else:
				break
		var cell: Vector2i = _bot_pick_cell(side, template, tried)
		if cell.x < 0:
			break
		tried.append(cell)
		var err: String = try_build_tower(side, cell.x, cell.y, type_key)
		if err == "":
			tower_budget -= cost
			continue
		if err == "creep" or err == "would_block":
			continue
		if err == "gold":
			break
		continue

	if bool(policy.get("upgrade", false)) and tower_budget > 0:
		var up_attempts := 0
		while tower_budget > 0 and up_attempts < 4:
			up_attempts += 1
			var best_tw: Tower = null
			var best_cost := GameData.INF
			for tw in mine:
				if tw.level >= GameData.MAX_TOWER_LEVEL:
					continue
				var uc: int = GameData.tower_upgrade_cost(tw.type_key)
				if uc > tower_budget or uc > int(gold[side]):
					continue
				if uc < best_cost:
					best_cost = uc
					best_tw = tw
			if best_tw == null:
				break
			var uerr: String = try_upgrade_tower(best_tw.id, side)
			if uerr != "":
				break
			tower_budget -= best_cost

	var tick_left: float = next_income_at - sim_time
	var burst_lead: float = float(policy["burst_lead"])
	var should_send: bool = burst_lead <= 0.0 or tick_left <= burst_lead
	var defending: bool = mine.size() < int(policy["min_towers"])
	if not should_send or defending:
		return
	var summon_budget: int = int(floor(float(gold[side]) * float(policy["summon_share"])))
	var cap: int = int(policy["call_cap"])
	var sent := 0
	while sent < cap and summon_budget > 0:
		var unit_key: String = _bot_pick_unit(side, policy)
		var cost: int = int(GameData.UNITS[unit_key]["cost"])
		if cost > summon_budget or cost > int(gold[side]):
			if unit_key != "grunt":
				var gcost: int = int(GameData.UNITS["grunt"]["cost"])
				if gcost <= summon_budget and gcost <= int(gold[side]):
					unit_key = "grunt"
					cost = gcost
				else:
					break
			else:
				break
		var serr: String = try_send(side, unit_key)
		if serr != "":
			break
		summon_budget -= cost
		sent += 1

func _bot_next_tower_type(side: int, policy: Dictionary, mine: Array) -> String:
	var plan: Array = policy["build_plan"]
	var index: int = mini(mine.size(), plan.size() - 1)
	var type_key: String = String(plan[index])
	var has_watcher := false
	for tw in mine:
		if tw.type_key == "watcher":
			has_watcher = true
			break
	if type_key == "watcher":
		if not bool(policy["use_watcher"]) or has_watcher:
			type_key = "arrow"
	return type_key

func _bot_sees_invisible(side: int) -> bool:
	for c in creeps[side]:
		if c.alive and _is_invisible(c):
			return true
	return false

func _bot_pick_cell(side: int, template: Array, tried: Array) -> Vector2i:
	for cell in template:
		var c: Vector2i = cell
		if tried.has(c):
			continue
		if not _in_bounds(c.x, c.y):
			continue
		if GameData.is_no_build(c.x, c.y):
			continue
		if bool(occupied[side][_idx(c.x, c.y)]):
			continue
		return c
	return Vector2i(-1, -1)

func _bot_pick_unit(side: int, policy: Dictionary) -> String:
	var mode: String = String(policy["unit_mode"])
	if mode == "grunt":
		return "grunt"
	if mode == "runner_after_40":
		if int(income[side]) >= 40:
			return "runner"
		return "grunt"
	# mixed
	if int(income[side]) < 30:
		return "grunt"
	var cycle: Array = policy["unit_cycle"]
	var idx: int = int(_bot_cycle_index[side])
	_bot_cycle_index[side] = idx + 1
	return String(cycle[idx % cycle.size()])
