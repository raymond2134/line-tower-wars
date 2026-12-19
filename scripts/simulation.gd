class_name Simulation
extends RefCounted
## line-td 玩法核心（Godot 版）。對應 line-td 嘅 match.ts + game/systems/* + board/*。
## 純資料模擬，唔碰任何 UI／繪圖；同一 seed 同一動作次序 = 同一結果。

class TowerState extends RefCounted:
	var id: int = 0
	var type: String = ""
	var level: int = 1
	var owner: String = ""
	var lane: int = 0
	var col: int = 0
	var row: int = 0
	var hp: float = 0.0
	var max_hp: float = 0.0
	var cooldown: float = 0.0

class MonsterState extends RefCounted:
	var id: int = 0
	var type: String = ""
	var owner: String = ""
	var lane: int = 0
	var x: float = 0.0
	var y: float = 0.0
	var hp: float = 0.0
	var max_hp: float = 0.0
	var level: int = 1
	var star: int = 1
	var slow_until: float = 0.0
	var slow_pct: float = 0.0
	var revealed: bool = true
	var bounty_scale: float = 1.0
	var attack_cooldown: float = 0.0
	var target_tower_id: int = -1
	var alive: bool = true
	var shield: float = 0.0
	var max_shield: float = 0.0
	var shield_cooldown: float = 0.0
	var heal_cooldown: float = 0.0
	var poison_until: float = 0.0
	var poison_dps: float = 0.0
	var spawn_delay: float = 0.0
	var armor_bonus: int = 0
	var speed_mult: float = 1.0
	var leak_bonus: int = 0

class PlayerState extends RefCounted:
	var id: String = ""
	var index: int = 0
	var is_ai: bool = false
	var difficulty: String = ""
	var aggression: float = 1.0
	var gold: int = 0
	var hp: float = 0.0
	var income: int = 0
	var alive: bool = true
	var killed_bounty: int = 0
	var eliminated_at: float = -1.0
	var tower_cards: Array = []
	var monster_cards: Array = []
	var tower_stars: Dictionary = {}
	var monster_stars: Dictionary = {}
	var monster_levels: Dictionary = {}

class LaneState extends RefCounted:
	var index: int = 0
	var owner: String = ""
	var blocked: PackedByteArray = PackedByteArray()
	var dist: PackedInt32Array = PackedInt32Array()
	var dirty: bool = true

class MatchState extends RefCounted:
	var t: float = 0.0
	var tick: int = 0
	var next_income_at: float = 0.0
	var next_base_wave_at: float = 0.0
	var fast_income: bool = false
	var players: Array = []
	var lanes: Array = []
	var towers: Array = []
	var monsters: Array = []
	var incoming: Array = [0, 0, 0, 0]
	var status: String = "running"
	var winner = null
	var end_reason: String = ""
	var ended_at: float = 0.0
	var rank: Array = []

var state: MatchState = MatchState.new()
var rng: Mulberry32 = Mulberry32.new(1)
var seq: int = 1
var _events: Array = []


# ---------------------------------------------------------------------------
# 建立對局
# ---------------------------------------------------------------------------
func start_match(seed_value: int, options: Dictionary = {}) -> void:
	rng = Mulberry32.new(seed_value)
	_events = []
	seq = 1

	var base: Array = []
	for i in range(GameData.FACTIONS.size()):
		var personal := Mulberry32.new((seed_value ^ (i * 0x9e3779b9)) & 0xFFFFFFFF)
		base.append(0.8 + personal.next_float() * 0.4)
	var offset: int = ((seed_value % base.size()) + base.size()) % base.size()

	var players: Array = []
	var deck_opt: Dictionary = {}
	if options.get("deck", null) != null and options["deck"] is Dictionary:
		deck_opt = options["deck"]
	var tower_star_opt: Dictionary = {}
	if options.get("tower_stars", null) != null and options["tower_stars"] is Dictionary:
		tower_star_opt = options["tower_stars"]
	var monster_star_opt: Dictionary = {}
	if options.get("monster_stars", null) != null and options["monster_stars"] is Dictionary:
		monster_star_opt = options["monster_stars"]

	for index in range(GameData.FACTIONS.size()):
		var faction: Dictionary = GameData.FACTIONS[index]
		var is_ai: bool = index != 0
		var tower_cards: Array = []
		var monster_cards: Array = []
		var random_deck: bool = is_ai or bool(options.get("randomize_human_deck", false))
		if not random_deck:
			tower_cards = _copy_array(deck_opt.get("tower_cards", GameData.DEFAULT_TOWER_DECK))
			monster_cards = _copy_array(deck_opt.get("monster_cards", GameData.DEFAULT_MONSTER_DECK))
		else:
			var deck_rng := Mulberry32.new((seed_value ^ ((index + 1) * 0x85ebca6b)) & 0xFFFFFFFF)
			tower_cards = _shuffled_pick(GameData.TOWER_ORDER, GameData.DECK_SIZE, deck_rng)
			monster_cards = _shuffled_pick(GameData.MONSTER_ORDER, GameData.DECK_SIZE, deck_rng)

		var monster_levels: Dictionary = {}
		for t in monster_cards:
			monster_levels[t] = 1

		var p := PlayerState.new()
		p.id = faction["id"]
		p.index = index
		p.is_ai = is_ai
		p.difficulty = str(GameData.AI_PLAN[index]) if is_ai else ""
		p.aggression = float(base[(index + offset) % base.size()])
		p.gold = GameData.START_GOLD
		p.hp = float(GameData.START_HP)
		p.income = GameData.BASE_INCOME
		p.alive = true
		p.tower_cards = tower_cards
		p.monster_cards = monster_cards
		p.monster_levels = monster_levels
		p.tower_stars = _full_stars(GameData.TOWER_ORDER, {} if is_ai else tower_star_opt)
		p.monster_stars = _full_stars(GameData.MONSTER_ORDER, {} if is_ai else monster_star_opt)
		players.append(p)

	state = MatchState.new()
	state.t = 0.0
	state.tick = 0
	state.next_income_at = GameData.INCOME_TICK
	state.next_base_wave_at = GameData.BASE_WAVE_FIRST
	state.fast_income = false
	state.players = players
	state.towers = []
	state.monsters = []
	state.incoming = [0, 0, 0, 0]
	state.status = "running"
	state.winner = null
	state.end_reason = ""
	state.ended_at = 0.0
	state.rank = []

	var lanes: Array = []
	for index in range(GameData.FACTIONS.size()):
		var lane := LaneState.new()
		lane.index = index
		lane.owner = GameData.FACTIONS[index]["id"]
		lane.blocked = PackedByteArray()
		lane.blocked.resize(GameData.CELL_COUNT)
		lane.dist = PackedInt32Array()
		lane.dist.resize(GameData.CELL_COUNT)
		lane.dirty = true
		lanes.append(lane)
	state.lanes = lanes
	for lane in state.lanes:
		_recompute_lane(lane)


func _copy_array(value) -> Array:
	var out: Array = []
	if value is Array:
		for v in value:
			out.append(v)
	return out


func _full_stars(ids: Array, overrides: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for id in ids:
		out[id] = int(overrides.get(id, 1))
	return out


func _shuffled_pick(items: Array, count: int, gen: Mulberry32) -> Array:
	var pool: Array = _copy_array(items)
	for i in range(pool.size() - 1, 0, -1):
		var j: int = int(floor(gen.next_float() * float(i + 1)))
		var tmp = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	return pool.slice(0, count)


# ---------------------------------------------------------------------------
# 步進
# ---------------------------------------------------------------------------
func step(dt: float = GameData.FIXED_DT) -> void:
	if state.status != "running":
		return
	state.t += dt
	if not state.fast_income and state.t >= GameData.INCOME_FAST_AT - 1e-6:
		state.fast_income = true
		_emit({"event": "incomeFast"})
	_update_income()
	_update_base_wave()
	_update_movement(dt)
	_update_combat(dt)
	_update_elimination()
	_update_time_limit()


func drain_events() -> Array:
	var out: Array = _events
	_events = []
	return out


func _emit(event: Dictionary) -> void:
	_events.append(event)


# ---------------------------------------------------------------------------
# 棋盤：BFS 距離場、放置檢查
# ---------------------------------------------------------------------------
func _compute_distances(blocked: PackedByteArray, out: PackedInt32Array, extra_blocked: int = -1) -> void:
	out.fill(GameData.INF)
	var start: int = GameData.grid_idx(GameData.EXIT.x, GameData.EXIT.y)
	if blocked[start] == 1:
		return
	out[start] = 0
	var queue: PackedInt32Array = PackedInt32Array()
	queue.resize(GameData.CELL_COUNT)
	var head: int = 0
	var tail: int = 0
	queue[tail] = start
	tail += 1
	while head < tail:
		var cur: int = queue[head]
		head += 1
		var col: int = cur % GameData.COLS
		var row: int = (cur - col) / GameData.COLS
		var next: int = out[cur] + 1
		for k in range(4):
			var c: int = col + (-1 if k == 0 else (1 if k == 1 else 0))
			var r: int = row + (-1 if k == 2 else (1 if k == 3 else 0))
			if c < 0 or c >= GameData.COLS or r < 0 or r >= GameData.ROWS:
				continue
			var ni: int = r * GameData.COLS + c
			if ni == extra_blocked:
				continue
			if blocked[ni] == 1:
				continue
			if out[ni] <= next:
				continue
			out[ni] = next
			queue[tail] = ni
			tail += 1


func _recompute_lane(lane: LaneState) -> void:
	_compute_distances(lane.blocked, lane.dist)
	lane.dirty = false


func _set_block(lane: LaneState, col: int, row: int, on: bool) -> void:
	if not GameData.in_bounds(col, row):
		return
	lane.blocked[GameData.grid_idx(col, row)] = 1 if on else 0
	lane.dirty = true


func is_blocked(lane: LaneState, col: int, row: int) -> bool:
	if not GameData.in_bounds(col, row):
		return false
	return lane.blocked[GameData.grid_idx(col, row)] == 1


func can_place(lane: LaneState, actor_id: String, col: int, row: int) -> Dictionary:
	if not GameData.in_bounds(col, row):
		return {"ok": false, "reason": "outOfBounds"}
	if lane.owner != actor_id:
		return {"ok": false, "reason": "notOwner"}
	if GameData.is_no_build(col, row):
		return {"ok": false, "reason": "noBuildZone"}
	var i: int = GameData.grid_idx(col, row)
	if lane.blocked[i] == 1:
		return {"ok": false, "reason": "occupied"}
	var probe := PackedInt32Array()
	probe.resize(GameData.CELL_COUNT)
	_compute_distances(lane.blocked, probe, i)
	if probe[GameData.grid_idx(GameData.ENTRY.x, GameData.ENTRY.y)] == GameData.INF:
		return {"ok": false, "reason": "wouldBlock"}
	return {"ok": true}


## 用嚟畫路徑：由入口沿距離場行去出口，回傳 Array[Vector2i]。
func trace_path(lane_index: int) -> Array:
	if lane_index < 0 or lane_index >= state.lanes.size():
		return []
	var lane: LaneState = state.lanes[lane_index]
	var path: Array = []
	var col: int = GameData.ENTRY.x
	var row: int = GameData.ENTRY.y
	if lane.dist[GameData.grid_idx(col, row)] == GameData.INF:
		return path
	path.append(Vector2i(col, row))
	var guard: int = 0
	while guard < GameData.CELL_COUNT:
		guard += 1
		var current: int = lane.dist[GameData.grid_idx(col, row)]
		if current == 0:
			break
		var best_col: int = -1
		var best_row: int = -1
		var best_dist: int = current
		for k in range(4):
			var c: int = col + (-1 if k == 0 else (1 if k == 1 else 0))
			var r: int = row + (-1 if k == 2 else (1 if k == 3 else 0))
			if c < 0 or c >= GameData.COLS or r < 0 or r >= GameData.ROWS:
				continue
			var d: int = lane.dist[GameData.grid_idx(c, r)]
			if d < best_dist:
				best_dist = d
				best_col = c
				best_row = r
		if best_col < 0:
			break
		col = best_col
		row = best_row
		path.append(Vector2i(col, row))
	return path


func path_length(lane_index: int) -> int:
	if lane_index < 0 or lane_index >= state.lanes.size():
		return GameData.INF
	var lane: LaneState = state.lanes[lane_index]
	return lane.dist[GameData.grid_idx(GameData.ENTRY.x, GameData.ENTRY.y)]


# ---------------------------------------------------------------------------
# 玩家／收入 helper
# ---------------------------------------------------------------------------
func find_player(player_id: String) -> PlayerState:
	for p in state.players:
		if p.id == player_id:
			return p
	return null


func _player_by_index(index: int) -> PlayerState:
	if index < 0 or index >= state.players.size():
		return null
	return state.players[index]


func vault_income_bonus(player: PlayerState) -> int:
	var bonus: int = 0
	for tower in state.towers:
		if tower.owner != player.id:
			continue
		var def: Dictionary = GameData.TOWERS[tower.type]
		if not def.has("income_bonus"):
			continue
		var lane_owner: PlayerState = _player_by_index(tower.lane)
		if lane_owner == null or not lane_owner.alive:
			continue
		bonus += int(def["income_bonus"]) + (tower.level - 1) * 2
	return bonus


func income_per_tick(player: PlayerState) -> int:
	return player.income + vault_income_bonus(player)


func target_lane_index(from_id: String) -> int:
	var from_index: int = 0
	var from_player: PlayerState = find_player(from_id)
	if from_player != null:
		from_index = from_player.index
	var index: int = GameData.next_index(from_index)
	var count: int = state.players.size()
	for _step in range(count):
		var p: PlayerState = state.players[index]
		if p != null and p.alive and p.index != from_index:
			return index
		index = GameData.next_index(index)
	return GameData.next_index(from_index)


## 順時針下一個未陣亡玩家（唔計自己）；冇就回 -1。
func next_alive_index_after(index: int) -> int:
	var count: int = state.players.size()
	var idx: int = GameData.next_index(index)
	for _i in range(max(0, count - 1)):
		var p: PlayerState = state.players[idx]
		if p != null and p.alive and p.index != index:
			return idx
		idx = GameData.next_index(idx)
	return -1


func income_interval_at(t: float) -> float:
	if t >= GameData.INCOME_FAST_AT - 1e-6:
		return GameData.INCOME_TICK_FAST
	return GameData.INCOME_TICK


func next_income_interval() -> float:
	return income_interval_at(state.next_income_at)


# ---------------------------------------------------------------------------
# 動作（UI 同 AI 唯一入口）
# ---------------------------------------------------------------------------
func apply_action(player_id: String, action: Dictionary) -> Dictionary:
	var player: PlayerState = find_player(player_id)
	if player == null or not player.alive:
		return {"ok": false, "reason": "notFound"}
	var kind: String = str(action.get("kind", ""))
	match kind:
		"build":
			return _action_build(player, action)
		"upgrade":
			return _action_upgrade(player, action)
		"sell":
			return _action_sell(player, action)
		"summon":
			return _action_summon(player, action)
		"upgradeMonster":
			return _action_upgrade_monster(player, action)
	return {"ok": false, "reason": "notFound"}


func _fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}


func _action_build(player: PlayerState, action: Dictionary) -> Dictionary:
	var tower_type: String = str(action.get("tower_type", ""))
	if not player.tower_cards.has(tower_type):
		return _fail("notInDeck")
	if not GameData.TOWERS.has(tower_type):
		return _fail("notFound")
	var def: Dictionary = GameData.TOWERS[tower_type]
	var lane: LaneState = state.lanes[player.index]
	var col: int = int(action.get("col", -1))
	var row: int = int(action.get("row", -1))
	var placement: Dictionary = can_place(lane, player.id, col, row)
	if not bool(placement.get("ok", false)):
		return _fail(str(placement.get("reason", "outOfBounds")))
	if player.gold < int(def["cost"]):
		return _fail("gold")

	player.gold -= int(def["cost"])
	_set_block(lane, col, row, true)
	_recompute_lane(lane)

	var max_hp: float = GameData.tower_max_hp_of(player, tower_type, 1)
	var tower := TowerState.new()
	tower.id = seq
	seq += 1
	tower.type = tower_type
	tower.level = 1
	tower.owner = player.id
	tower.lane = player.index
	tower.col = col
	tower.row = row
	tower.hp = max_hp
	tower.max_hp = max_hp
	tower.cooldown = 0.0
	state.towers.append(tower)
	_emit({
		"event": "towerBuilt", "player": player.id, "tower_type": tower_type,
		"col": col, "row": row,
	})
	return {"ok": true}


func _find_tower(tower_id: int) -> TowerState:
	for tower in state.towers:
		if tower.id == tower_id:
			return tower
	return null


func _action_upgrade(player: PlayerState, action: Dictionary) -> Dictionary:
	var tower: TowerState = _find_tower(int(action.get("tower_id", -1)))
	if tower == null or tower.owner != player.id:
		return _fail("notFound")
	var max_level: int = GameData.player_max_level(player, "tower", tower.type)
	if tower.level >= max_level:
		return _fail("maxLevel")
	var def: Dictionary = GameData.TOWERS[tower.type]
	var cost: int = GameData.tower_upgrade_cost(def, tower.level + 1)
	if cost < 0:
		return _fail("maxLevel")
	if player.gold < cost:
		return _fail("gold")

	player.gold -= cost
	tower.level += 1
	tower.max_hp = GameData.tower_max_hp_of(player, tower.type, tower.level)
	tower.hp = tower.max_hp
	_emit({
		"event": "towerUpgraded", "player": player.id, "tower_id": tower.id,
		"tower_type": tower.type, "lane": tower.lane, "col": tower.col, "row": tower.row,
	})
	return {"ok": true}


func _action_sell(player: PlayerState, action: Dictionary) -> Dictionary:
	var tower: TowerState = _find_tower(int(action.get("tower_id", -1)))
	if tower == null or tower.owner != player.id:
		return _fail("notFound")
	if tower.level > 1:
		return _fail("sellLocked")
	var lane: LaneState = state.lanes[tower.lane]
	if lane == null:
		return _fail("notFound")

	var index: int = state.towers.find(tower)
	if index >= 0:
		state.towers.remove_at(index)
	_set_block(lane, tower.col, tower.row, false)
	_recompute_lane(lane)
	player.gold += int(floor(float(GameData.TOWERS[tower.type]["cost"]) * GameData.SELL_REFUND))
	_emit({
		"event": "towerDestroyed", "player": player.id, "col": tower.col, "row": tower.row,
	})
	return {"ok": true}


func summon_lock_remaining() -> float:
	return maxf(0.0, float(GameData.SUMMON_LOCK) - float(state.t))


func _action_summon(player: PlayerState, action: Dictionary) -> Dictionary:
	if state.t < float(GameData.SUMMON_LOCK) - 1e-6:
		return _fail("summonLocked")
	var monster_type: String = str(action.get("monster_type", ""))
	if not player.monster_cards.has(monster_type):
		return _fail("notInDeck")
	if not GameData.MONSTERS.has(monster_type):
		return _fail("notFound")
	var def: Dictionary = GameData.MONSTERS[monster_type]
	var count: int = GameData.monster_count(monster_type)
	var total_cost: int = GameData.monster_total_cost(monster_type)
	if player.gold < total_cost:
		return _fail("gold")

	var lane_index: int = -1
	var target_id = action.get("target", null)
	if target_id != null and str(target_id) != "":
		var victim: PlayerState = find_player(str(target_id))
		if victim == null or not victim.alive:
			return _fail("noTarget")
		lane_index = victim.index
	else:
		lane_index = target_lane_index(player.id)

	var lane_player: PlayerState = _player_by_index(lane_index)
	if lane_player == null:
		return _fail("noTarget")

	player.gold -= total_cost
	player.income += int(def["income_gain"])
	for i in range(count):
		spawn_monster(player.id, lane_index, monster_type, {
			"spawn_delay": float(i) * GameData.SUMMON_STAGGER,
		})
	_emit({
		"event": "summoned", "player": player.id, "victim": lane_player.id,
		"monster_type": monster_type, "count": count, "cost": total_cost,
	})
	return {"ok": true}


func _action_upgrade_monster(player: PlayerState, action: Dictionary) -> Dictionary:
	var monster_type: String = str(action.get("monster_type", ""))
	if not player.monster_cards.has(monster_type):
		return _fail("notInDeck")
	var current: int = int(player.monster_levels.get(monster_type, 1))
	var max_level: int = GameData.player_max_level(player, "monster", monster_type)
	if current >= max_level:
		return _fail("maxLevel")
	var cost: int = GameData.monster_upgrade_cost(monster_type, current + 1)
	if cost < 0:
		return _fail("maxLevel")
	if player.gold < cost:
		return _fail("gold")

	player.gold -= cost
	player.monster_levels[monster_type] = current + 1
	_emit({
		"event": "monsterUpgraded", "player": player.id, "monster_type": monster_type,
		"level": current + 1,
	})
	return {"ok": true}


# ---------------------------------------------------------------------------
# 生成怪獸
# ---------------------------------------------------------------------------
func spawn_monster_at(owner_id: String, lane_index: int, type: String, x: float, y: float, options: Dictionary = {}) -> MonsterState:
	var def: Dictionary = GameData.MONSTERS[type]
	var owner_player: PlayerState = find_player(owner_id)
	var default_star: int = 1
	var default_level: int = 1
	if owner_player != null:
		default_star = int(owner_player.monster_stars.get(type, 1))
		default_level = int(owner_player.monster_levels.get(type, 1))
	var star: int = int(options.get("star", default_star))
	var level: int = int(options.get("level", default_level))
	var hp_mult: float = float(options.get("hp_mult", 1.0))
	var max_hp: float = round(float(def["hp"]) * float(GameData.monster_level_mod(level)["hp"]) * GameData.star_stat_multiplier(star) * hp_mult)
	var max_shield: float = 0.0
	if def.has("shield"):
		max_shield = round(float(def["shield"]["amount"]) * GameData.star_stat_multiplier(star))

	var m := MonsterState.new()
	m.id = seq
	seq += 1
	m.type = type
	m.owner = owner_id
	m.lane = lane_index
	m.x = clampf(x, 0.0, float(GameData.COLS - 1))
	m.y = clampf(y, 0.0, float(GameData.ROWS - 1))
	m.hp = max_hp
	m.max_hp = max_hp
	m.level = level
	m.star = star
	m.slow_until = 0.0
	m.slow_pct = 0.0
	m.revealed = true
	m.bounty_scale = float(options.get("bounty_scale", 1.0))
	m.attack_cooldown = 0.0
	m.alive = true
	m.shield = max_shield
	m.max_shield = max_shield
	m.shield_cooldown = 0.0
	m.heal_cooldown = 0.0
	m.poison_until = 0.0
	m.poison_dps = 0.0
	m.spawn_delay = max(0.0, float(options.get("spawn_delay", 0.0)))
	m.armor_bonus = int(options.get("armor_bonus", 0))
	m.speed_mult = max(0.01, float(options.get("speed_mult", 1.0)))
	m.leak_bonus = max(0, int(options.get("leak_bonus", 0)))
	state.monsters.append(m)
	return m


func spawn_monster(owner_id: String, lane_index: int, type: String, options: Dictionary = {}) -> MonsterState:
	var x: float = min(float(GameData.COLS - 1), float(GameData.ENTRY.x) + 0.5 + rng.next_float() * 0.2)
	var y: float = max(0.0, min(float(GameData.ROWS - 1), float(GameData.ENTRY.y) + 0.5 + rng.range_float(-0.3, 0.3)))
	return spawn_monster_at(owner_id, lane_index, type, x, y, options)


# ---------------------------------------------------------------------------
# 系統：收入
# ---------------------------------------------------------------------------
func _update_income() -> void:
	var guard: int = 0
	while state.t >= state.next_income_at and guard < 10000:
		guard += 1
		state.tick += 1
		var tick_time: float = state.next_income_at
		var interval: float = income_interval_at(tick_time)
		state.next_income_at = tick_time + interval
		var fast: bool = interval < GameData.INCOME_TICK - 1e-6
		for player in state.players:
			if not player.alive:
				continue
			var amount: int = income_per_tick(player)
			player.gold += amount
			_emit({"event": "income", "player": player.id, "amount": amount, "fast": fast})


# ---------------------------------------------------------------------------
# 系統：基礎波（每 30 秒、每賽道 10 隻；屬性跟波數成長曲線）
# ---------------------------------------------------------------------------
func _update_base_wave() -> void:
	var guard: int = 0
	while state.t >= state.next_base_wave_at and guard < 1000:
		guard += 1
		var wave_time: float = state.next_base_wave_at
		state.next_base_wave_at = wave_time + GameData.BASE_WAVE_INTERVAL
		var wave: int = max(1, GameData.base_wave_number(wave_time))
		var stats: Dictionary = GameData.base_wave_stats(wave)
		for lane in state.lanes:
			var owner: PlayerState = _player_by_index(lane.index)
			if owner == null or not owner.alive:
				continue
			var target: int = next_alive_index_after(owner.index)
			if target < 0:
				continue
			for i in range(GameData.BASE_WAVE_COUNT):
				spawn_monster(owner.id, target, "grunt", {
					"bounty_scale": float(stats["bounty_scale"]),
					"level": 1, "star": 1, "hp_mult": float(stats["hp_mult"]),
					"armor_bonus": int(stats["armor_bonus"]),
					"speed_mult": float(stats["speed_mult"]),
					"leak_bonus": int(stats["leak_bonus"]),
					"spawn_delay": float(i) * 0.08,
				})
			_emit({
				"event": "baseWave", "from": owner.id, "lane": target,
				"count": GameData.BASE_WAVE_COUNT, "wave": wave,
				"hp_mult": float(stats["hp_mult"]),
				"armor_bonus": int(stats["armor_bonus"]),
				"speed_mult": float(stats["speed_mult"]),
				"leak_bonus": int(stats["leak_bonus"]),
				"bounty_scale": float(stats["bounty_scale"]),
			})


# ---------------------------------------------------------------------------
# 系統：移動、破城、特性
# ---------------------------------------------------------------------------
func _tower_in_reach(monster: MonsterState, radius: float) -> TowerState:
	for tower in state.towers:
		if tower.lane != monster.lane:
			continue
		if _hypot(tower.col + 0.5 - monster.x, tower.row + 0.5 - monster.y) > radius:
			continue
		return tower
	return null


func _aura_boost(monster: MonsterState) -> float:
	var pct: float = 0.0
	for other in state.monsters:
		if other == monster or not other.alive or other.lane != monster.lane:
			continue
		if other.spawn_delay > 0.0:
			continue
		var aura = GameData.MONSTERS[other.type].get("aura", null)
		if aura == null:
			continue
		if _hypot(other.x - monster.x, other.y - monster.y) <= float(aura["radius"]):
			pct = max(pct, float(aura["speed_pct"]))
	return pct


func _update_monster_abilities(dt: float) -> void:
	for monster in state.monsters:
		if not monster.alive or monster.spawn_delay > 0.0:
			continue
		var def: Dictionary = GameData.MONSTERS[monster.type]

		if def.has("regen"):
			var regen: Dictionary = def["regen"]
			if monster.hp > 0.0:
				monster.hp = min(monster.max_hp, monster.hp + float(regen["hp_per_sec"]) * dt)

		if def.has("shield"):
			if monster.shield_cooldown > 0.0:
				monster.shield_cooldown = max(0.0, monster.shield_cooldown - dt)
			elif monster.shield < monster.max_shield:
				monster.shield = monster.max_shield
				monster.shield_cooldown = 0.0

		if def.has("heal"):
			var heal: Dictionary = def["heal"]
			monster.heal_cooldown -= dt
			if monster.heal_cooldown <= 0.0:
				monster.heal_cooldown = float(heal["interval"])
				for other in state.monsters:
					if other == monster or not other.alive or other.lane != monster.lane:
						continue
					if other.spawn_delay > 0.0:
						continue
					if _hypot(other.x - monster.x, other.y - monster.y) > float(heal["radius"]):
						continue
					if other.hp >= other.max_hp:
						continue
					other.hp = min(other.max_hp, other.hp + float(heal["amount"]))


## 怪獸到達賽道出口：活人賽道扣血，然後傳送去順時針下一個未陣亡賽道入口；
## 狀態（HP／護盾／等級／星級／限時效果）全部保留。
func _leave_lane(monster: MonsterState) -> void:
	var def: Dictionary = GameData.MONSTERS[monster.type]
	var from_lane: int = monster.lane
	var victim: PlayerState = _player_by_index(from_lane)
	var damage: int = 0
	if victim != null and victim.alive:
		damage = int(def["leak_damage"]) + monster.leak_bonus
		victim.hp = max(0.0, victim.hp - float(damage))
		_emit({
			"event": "leak", "victim": victim.id, "damage": damage,
			"monster_type": monster.type, "owner": monster.owner, "lane": from_lane,
		})
	var next_lane: int = next_alive_index_after(from_lane)
	if next_lane < 0:
		monster.alive = false
		return
	monster.lane = next_lane
	monster.x = clampf(float(GameData.ENTRY.x) + 0.5 + rng.next_float() * 0.3, 0.0, float(GameData.COLS - 1))
	monster.y = clampf(float(GameData.ENTRY.y) + 0.5 + rng.range_float(-0.35, 0.35), 0.0, float(GameData.ROWS - 1))
	monster.target_tower_id = -1
	monster.attack_cooldown = 0.0
	monster.spawn_delay = 0.0
	_emit({
		"event": "teleport", "monster_id": monster.id, "monster_type": monster.type,
		"owner": monster.owner, "from_lane": from_lane, "to_lane": next_lane,
		"damage": damage, "victim": victim.id if victim != null else "",
	})


func _update_movement(dt: float) -> void:
	_update_monster_abilities(dt)

	for monster in state.monsters:
		if not monster.alive:
			continue
		if monster.spawn_delay > 0.0:
			monster.spawn_delay = max(0.0, monster.spawn_delay - dt)
			continue
		var def: Dictionary = GameData.MONSTERS[monster.type]
		var traits: Array = def["traits"]
		if traits.has("invisible"):
			monster.revealed = false

		var lane: LaneState = state.lanes[monster.lane]
		if lane == null:
			continue

		if monster.x >= GameData.EXIT.x + 0.5:
			_leave_lane(monster)
			continue

		if traits.has("siege") and not traits.has("flying"):
			if monster.attack_cooldown > 0.0:
				monster.attack_cooldown = max(0.0, monster.attack_cooldown - dt)
			var siege: Dictionary = def["siege"]
			var tower: TowerState = _tower_in_reach(monster, float(siege["radius"]))
			if tower != null:
				monster.target_tower_id = tower.id
				if monster.attack_cooldown <= 0.0:
					monster.attack_cooldown = float(siege.get("interval", GameData.SIEGE_INTERVAL))
					tower.hp -= float(siege["damage"])
					if tower.hp <= 0.0:
						remove_tower(tower)
				continue
			monster.target_tower_id = -1

		var slowed: bool = state.t < monster.slow_until and not traits.has("unslowable")
		var speed: float = GameData.monster_speed_of(monster.type, monster.level) * monster.speed_mult * (1.0 - monster.slow_pct if slowed else 1.0)

		if def.has("berserk") and monster.hp <= monster.max_hp * float(def["berserk"]["hp_pct"]):
			speed *= 1.0 + float(def["berserk"]["speed_pct"])
		speed *= 1.0 + _aura_boost(monster)

		if traits.has("flying"):
			var fly_x: float = float(GameData.EXIT.x) + 0.5
			var fly_y: float = float(GameData.ENTRY.y) + 0.5
			var fdx: float = fly_x - monster.x
			var fdy: float = fly_y - monster.y
			var flen: float = _hypot(fdx, fdy)
			if flen > 1e-6:
				var fstep: float = min(flen, speed * dt)
				monster.x += (fdx / flen) * fstep
				monster.y += (fdy / flen) * fstep
			continue

		var col: int = clampi(int(floor(monster.x)), 0, GameData.COLS - 1)
		var row: int = clampi(int(floor(monster.y)), 0, GameData.ROWS - 1)
		var here: int = lane.dist[row * GameData.COLS + col]

		var best: int = here
		var target_x: float = col + 0.5
		var target_y: float = row + 0.5
		for k in range(4):
			var c: int = col + (-1 if k == 0 else (1 if k == 1 else 0))
			var r: int = row + (-1 if k == 2 else (1 if k == 3 else 0))
			if c < 0 or c >= GameData.COLS or r < 0 or r >= GameData.ROWS:
				continue
			var d: int = lane.dist[r * GameData.COLS + c]
			if d < best:
				best = d
				target_x = c + 0.5
				target_y = r + 0.5

		if best == GameData.INF and here == GameData.INF:
			target_x = monster.x + 1.0
			target_y = monster.y

		var dx: float = target_x - monster.x
		var dy: float = target_y - monster.y
		var length: float = _hypot(dx, dy)
		if length < 1e-6:
			continue

		var step: float = speed * dt
		monster.x += (dx / length) * step
		monster.y += (dy / length) * step

	var alive_list: Array = []
	for monster in state.monsters:
		if monster.alive:
			alive_list.append(monster)
	state.monsters = alive_list


# ---------------------------------------------------------------------------
# 系統：戰鬥
# ---------------------------------------------------------------------------
func tower_damage(tower: TowerState) -> float:
	return GameData.tower_damage_of(find_player(tower.owner), tower.type, tower.level)


func tower_range(tower: TowerState) -> float:
	return GameData.tower_range_of(tower.type, tower.level)


func _is_hidden(monster: MonsterState) -> bool:
	return (not monster.revealed) and GameData.MONSTERS[monster.type]["traits"].has("invisible")


func _dist_field_of(monster: MonsterState) -> int:
	if GameData.is_flying(monster.type):
		return int(max(0.0, (float(GameData.EXIT.x) + 0.5 - monster.x) * 100.0))
	var lane: LaneState = state.lanes[monster.lane]
	if lane == null:
		return GameData.INF
	var col: int = clampi(int(floor(monster.x)), 0, GameData.COLS - 1)
	var row: int = clampi(int(floor(monster.y)), 0, GameData.ROWS - 1)
	return lane.dist[row * GameData.COLS + col]


func _reveal_targets() -> void:
	for tower in state.towers:
		var def: Dictionary = GameData.TOWERS[tower.type]
		if not def.has("detection"):
			continue
		var lane_owner: PlayerState = _player_by_index(tower.lane)
		if lane_owner == null or not lane_owner.alive:
			continue
		var cx: float = tower.col + 0.5
		var cy: float = tower.row + 0.5
		for monster in state.monsters:
			if not monster.alive or monster.lane != tower.lane or monster.revealed:
				continue
			if _hypot(monster.x - cx, monster.y - cy) <= float(def["detection"]):
				monster.revealed = true


func _effective_armor(monster: MonsterState) -> float:
	var armor: float = GameData.monster_armor_of(monster.type, monster.level) + float(monster.armor_bonus)
	if GameData.is_flying(monster.type):
		return armor
	var shred: float = 0.0
	for tower in state.towers:
		if tower.lane != monster.lane:
			continue
		var def: Dictionary = GameData.TOWERS[tower.type]
		if not def.has("shred"):
			continue
		var lane_owner: PlayerState = _player_by_index(tower.lane)
		if lane_owner == null or not lane_owner.alive:
			continue
		var radius: float = float(def["shred"]["radius"]) + float(GameData.tower_level_mod(tower.level)["range"])
		var dist: float = _hypot(tower.col + 0.5 - monster.x, tower.row + 0.5 - monster.y)
		if dist <= radius:
			shred = max(shred, float(def["shred"]["armor"]) + (tower.level - 1))
	return max(0.0, armor - shred)


func _apply_raw_damage(monster: MonsterState, amount: float) -> void:
	if not monster.alive or amount <= 0.0:
		return
	var left: float = amount
	if monster.shield > 0.0:
		var absorbed: float = min(monster.shield, left)
		monster.shield -= absorbed
		left -= absorbed
		var def: Dictionary = GameData.MONSTERS[monster.type]
		if def.has("shield") and monster.shield < monster.max_shield:
			monster.shield_cooldown = float(def["shield"]["interval"])
		if left <= 0.0:
			return
	monster.hp -= left
	if monster.hp <= 0.0:
		_kill_monster(monster)


func _kill_monster(monster: MonsterState) -> void:
	if not monster.alive:
		return
	monster.alive = false
	var def: Dictionary = GameData.MONSTERS[monster.type]
	var defender: PlayerState = _player_by_index(monster.lane)

	if defender != null:
		var bounty: int = 0
		if monster.bounty_scale > 0.0:
			bounty = max(1, int(round(float(def["bounty"]) * monster.bounty_scale)))
		defender.gold += bounty
		defender.killed_bounty += bounty
		_emit({
			"event": "kill", "defender": defender.id, "bounty": bounty,
			"lane": monster.lane, "x": monster.x, "y": monster.y,
			"monster_type": monster.type, "owner": monster.owner,
		})

	if def.has("bomb"):
		var bomb: Dictionary = def["bomb"]
		var hit_list: Array = []
		for tower in state.towers:
			if tower.lane == monster.lane and _hypot(tower.col + 0.5 - monster.x, tower.row + 0.5 - monster.y) <= float(bomb["radius"]):
				hit_list.append(tower)
		for tower in hit_list:
			tower.hp -= float(bomb["damage"])
			if tower.hp <= 0.0:
				remove_tower(tower)

	if def.has("split"):
		var split: Dictionary = def["split"]
		var count: int = int(split["count"])
		for i in range(count):
			var offset: float = (i - (count - 1) / 2.0) * 0.22 if count > 1 else 0.0
			spawn_monster_at(monster.owner, monster.lane, str(split["type"]), monster.x, monster.y + offset, {
				"bounty_scale": 0.0, "level": 1, "star": 1,
			})


func _hit(monster: MonsterState, damage: float) -> void:
	if not monster.alive:
		return
	var armor: float = _effective_armor(monster)
	var applied: float = max(1.0, damage - armor)
	_apply_raw_damage(monster, applied)


func _effective_interval(tower: TowerState) -> float:
	var def: Dictionary = GameData.TOWERS[tower.type]
	var pct: float = 0.0
	for other in state.towers:
		if other.id == tower.id or other.lane != tower.lane:
			continue
		var other_def: Dictionary = GameData.TOWERS[other.type]
		if not other_def.has("buff"):
			continue
		var radius: float = float(other_def["buff"]["radius"]) + float(GameData.tower_level_mod(other.level)["range"])
		var dist: float = _hypot(other.col - tower.col, other.row - tower.row)
		if dist <= radius:
			pct = max(pct, float(other_def["buff"]["interval_pct"]) + 0.05 * (other.level - 1))
	return max(0.05, float(def["interval"]) * (1.0 - min(0.6, pct)))


func _visible_targets_in_range(tower: TowerState, attack_range: float) -> Array:
	var tx: float = tower.col + 0.5
	var ty: float = tower.row + 0.5
	var anti_air: bool = GameData.is_anti_air(tower.type)
	var out: Array = []
	for monster in state.monsters:
		if not monster.alive or monster.lane != tower.lane:
			continue
		if monster.spawn_delay > 0.0:
			continue
		if _is_hidden(monster):
			continue
		if GameData.is_flying(monster.type) and not anti_air:
			continue
		if _hypot(monster.x - tx, monster.y - ty) > attack_range:
			continue
		out.append(monster)
	return out


static func _hypot(a: float, b: float) -> float:
	return sqrt(a * a + b * b)


static func _insertion_sort(arr: Array, cmp: Callable) -> void:
	for i in range(1, arr.size()):
		var key = arr[i]
		var j: int = i - 1
		while j >= 0 and cmp.call(key, arr[j]):
			arr[j + 1] = arr[j]
			j -= 1
		arr[j + 1] = key


func _pick_targets(tower: TowerState, attack_range: float) -> Array:
	var def: Dictionary = GameData.TOWERS[tower.type]
	var candidates: Array = _visible_targets_in_range(tower, attack_range)
	if candidates.is_empty():
		return []

	if bool(def.get("aoe", false)):
		return candidates

	if str(def.get("targeting", "first")) == "strongest":
		var count: int = max(1, int(def.get("targets", 1)))
		var sorted: Array = candidates.duplicate()
		_insertion_sort(sorted, func(a, b):
			if a.hp != b.hp:
				return a.hp > b.hp
			return _dist_field_of(a) < _dist_field_of(b)
		)
		return sorted.slice(0, count)

	if str(def.get("targeting", "first")) == "cluster":
		var radius: float = float(def.get("splash", 1.0))
		var best: MonsterState = candidates[0]
		var best_score: int = -1
		for c in candidates:
			var score: int = 0
			for other in candidates:
				if _hypot(other.x - c.x, other.y - c.y) <= radius:
					score += 1
			if score > best_score or (score == best_score and _dist_field_of(c) < _dist_field_of(best)):
				best = c
				best_score = score
		return [best]

	var sorted_first: Array = candidates.duplicate()
	_insertion_sort(sorted_first, func(a, b):
		return _dist_field_of(a) < _dist_field_of(b)
	)
	var count_first: int = max(1, int(def.get("targets", 1)))
	return sorted_first.slice(0, count_first)


func _update_combat(dt: float) -> void:
	_reveal_targets()

	# 毒傷：每幀 dps*dt，無視護甲但先扣護盾。
	var pi: int = 0
	while pi < state.monsters.size():
		var pm: MonsterState = state.monsters[pi]
		pi += 1
		if not pm.alive:
			continue
		if state.t < pm.poison_until and pm.poison_dps > 0.0:
			_apply_raw_damage(pm, pm.poison_dps * dt)

	var ti: int = 0
	while ti < state.towers.size():
		var tower: TowerState = state.towers[ti]
		ti += 1
		var def: Dictionary = GameData.TOWERS[tower.type]
		if float(def["damage"]) <= 0.0 or float(def["interval"]) <= 0.0:
			continue

		tower.cooldown -= dt
		if tower.cooldown > 0.0:
			continue
		var lane_owner: PlayerState = _player_by_index(tower.lane)
		if lane_owner == null or not lane_owner.alive:
			continue

		var attack_range: float = tower_range(tower)
		var targets: Array = _pick_targets(tower, attack_range)
		if targets.is_empty():
			continue

		tower.cooldown = _effective_interval(tower)
		var damage: float = tower_damage(tower)

		if bool(def.get("aoe", false)):
			for target in targets:
				_emit_shot(tower, target)
				_hit(target, damage)
			continue

		# 連鎖閃電
		if def.has("chain") and int(def["chain"]) > 0:
			var chain_aa: bool = GameData.is_anti_air(tower.type)
			var hit_ids: Dictionary = {}
			var current: MonsterState = targets[0]
			var jump_damage: float = damage
			var hop: int = 0
			while hop <= int(def["chain"]) and current != null:
				hit_ids[current.id] = true
				_emit_shot(tower, current)
				_hit(current, jump_damage)
				jump_damage *= GameData.CHAIN_FALLOFF

				var next: MonsterState = null
				var best_dist: float = INF
				for m in state.monsters:
					if not m.alive or hit_ids.has(m.id) or m.lane != tower.lane or _is_hidden(m):
						continue
					if m.spawn_delay > 0.0:
						continue
					if GameData.is_flying(m.type) and not chain_aa:
						continue
					var d: float = _hypot(m.x - current.x, m.y - current.y)
					if d <= GameData.CHAIN_JUMP_RANGE and d < best_dist:
						best_dist = d
						next = m
				current = next
				hop += 1
			continue

		var splash_aa: bool = GameData.is_anti_air(tower.type)
		for target in targets:
			_emit_shot(tower, target)
			_hit(target, damage)

			if def.has("splash") and float(def["splash"]) > 0.0:
				var si: int = 0
				while si < state.monsters.size():
					var other: MonsterState = state.monsters[si]
					si += 1
					if other == target or not other.alive or other.lane != tower.lane:
						continue
					if other.spawn_delay > 0.0:
						continue
					if _is_hidden(other):
						continue
					if GameData.is_flying(other.type) and not splash_aa:
						continue
					if _hypot(other.x - target.x, other.y - target.y) > float(def["splash"]):
						continue
					_hit(other, damage)

			if def.has("slow") and target.alive and not GameData.MONSTERS[target.type]["traits"].has("unslowable"):
				target.slow_until = state.t + float(def["slow"]["duration"])
				target.slow_pct = float(def["slow"]["pct"])

			if def.has("poison") and target.alive:
				target.poison_until = state.t + float(def["poison"]["duration"])
				target.poison_dps = max(target.poison_dps, float(def["poison"]["dps"]) * float(GameData.tower_level_mod(tower.level)["damage"]))


func _emit_shot(tower: TowerState, target: MonsterState) -> void:
	_emit({
		"event": "shot", "tower_id": tower.id, "lane": tower.lane,
		"tower_type": tower.type, "col": tower.col, "row": tower.row,
		"x": target.x, "y": target.y,
	})


func remove_tower(tower: TowerState) -> void:
	var index: int = state.towers.find(tower)
	if index < 0:
		return
	state.towers.remove_at(index)
	var lane: LaneState = state.lanes[tower.lane]
	if lane != null:
		_set_block(lane, tower.col, tower.row, false)
		_recompute_lane(lane)
	_emit({
		"event": "towerDestroyed", "player": tower.owner, "col": tower.col, "row": tower.row,
	})


# ---------------------------------------------------------------------------
# 系統：淘汰
# ---------------------------------------------------------------------------
func _eliminate_player(player: PlayerState) -> void:
	if not player.alive:
		return
	player.alive = false
	player.hp = 0.0
	player.eliminated_at = state.t
	var cleared: int = 0
	var i: int = state.towers.size() - 1
	while i >= 0:
		var tower: TowerState = state.towers[i]
		if tower.lane == player.index:
			state.towers.remove_at(i)
			cleared += 1
		i -= 1
	var lane: LaneState = state.lanes[player.index]
	if lane != null:
		lane.blocked.fill(0)
		lane.dirty = true
		_recompute_lane(lane)
	_emit({"event": "towersCleared", "player": player.id, "count": cleared})
	_emit({"event": "eliminated", "player": player.id, "at": state.t})


func _compute_ranking() -> Array:
	var survivors: Array = []
	var eliminated: Array = []
	for player in state.players:
		if player.alive:
			survivors.append(player)
		else:
			eliminated.append(player)
	_insertion_sort(survivors, func(a, b):
		if a.hp != b.hp:
			return a.hp > b.hp
		if a.killed_bounty != b.killed_bounty:
			return a.killed_bounty > b.killed_bounty
		return a.index < b.index
	)
	_insertion_sort(eliminated, func(a, b):
		if a.eliminated_at != b.eliminated_at:
			return a.eliminated_at > b.eliminated_at
		return a.index < b.index
	)
	var ordered: Array = []
	ordered.append_array(survivors)
	ordered.append_array(eliminated)
	var out: Array = []
	var last_rank: int = 0
	for i in range(ordered.size()):
		var p: PlayerState = ordered[i]
		var rank: int = i + 1
		if i > 0:
			var prev: PlayerState = ordered[i - 1]
			var tied: bool = false
			if p.alive and prev.alive:
				tied = p.hp == prev.hp and p.killed_bounty == prev.killed_bounty
			elif not p.alive and not prev.alive:
				tied = p.eliminated_at == prev.eliminated_at
			if tied:
				rank = last_rank
		last_rank = rank
		out.append({
			"player": p.id, "index": p.index, "rank": rank,
			"hp": round(max(0.0, p.hp)), "alive": p.alive,
			"eliminated_at": p.eliminated_at if not p.alive else -1.0,
			"killed_bounty": p.killed_bounty,
			"is_ai": p.is_ai, "difficulty": p.difficulty,
		})
	return out


func _finish_match(reason: String) -> void:
	if state.status != "running":
		return
	state.status = "ended"
	state.end_reason = reason
	state.ended_at = state.t
	state.rank = _compute_ranking()
	state.winner = str(state.rank[0]["player"]) if state.rank.size() > 0 else null
	for monster in state.monsters:
		monster.alive = false
	state.monsters = []
	_emit({
		"event": "matchEnd", "winner": state.winner, "reason": reason,
		"rank": state.rank, "time": state.t,
	})


func _update_elimination() -> void:
	if state.status != "running":
		return

	for player in state.players:
		if player.alive and player.hp <= 0.0:
			_eliminate_player(player)

	var alive: Array = []
	for player in state.players:
		if player.alive:
			alive.append(player)
	if alive.size() > 1:
		return

	if alive.size() == 1:
		_finish_match("lastStanding")
	else:
		_finish_match("allEliminated")


func _update_time_limit() -> void:
	if state.status != "running":
		return
	if state.t >= GameData.MATCH_TIME_LIMIT - 1e-6:
		_finish_match("time")
