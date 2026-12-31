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
	var shots: int = 0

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
	var poison_stacks: Array = []
	var spawn_delay: float = 0.0
	var armor_bonus: int = 0
	var speed_mult: float = 1.0
	var leak_bonus: int = 0
	var stun_until: float = 0.0
	var marked_until: float = 0.0
	var marked_vuln: float = 0.0
	var shred_until: float = 0.0
	var shred_flat: float = 0.0
	var poison_armor_shred: float = 0.0
	var burn_explode: bool = false
	var last_stand_used: bool = false
	var revive_used: bool = false
	var invuln_until: float = 0.0
	var ability_used: bool = false
	var breath_cd: float = 0.0
	var hidden_prev: bool = false
	var hit_until: float = 0.0  # 最後一次被塔命中嘅時間（畀 UI 畫受擊閃白）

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
	var talent_mods: Dictionary = {}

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
	var time_limit: float = GameData.MATCH_TIME_LIMIT
	var overtime: float = GameData.OVERTIME_DURATION
	var winner = null
	var end_reason: String = ""
	var ended_at: float = 0.0
	var rank: Array = []

var state: MatchState = MatchState.new()
var rng: Mulberry32 = Mulberry32.new(1)
var seq: int = 1
# 已執行嘅模擬步數（每次成功 step +1；權威伺服器用嚟對齊 snapshot／action）。
var step_count: int = 0
var _cast_seq: int = 1
var _events: Array = []
# 有光環嘅怪（warlord）；每 tick 重建一次，_aura_buffs 只需掃呢啲 source。
var _aura_sources: Array = []
# 入口出場閘：lane_index → 下一個可出場嘅絕對時間（state.t 基準）。只用喺基礎波；
# 玩家召喚每批自己錯開，漏怪傳送就即刻出場。
var _spawn_gate: Dictionary = {}


# ---------------------------------------------------------------------------
# 建立對局
# ---------------------------------------------------------------------------
func start_match(seed_value: int, options: Dictionary = {}) -> void:
	rng = Mulberry32.new(seed_value)
	_events = []
	seq = 1
	_cast_seq = 1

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
	var talent_opt: Dictionary = {}
	if options.get("talents", null) != null and options["talents"] is Dictionary:
		talent_opt = options["talents"]
	var randomize_human: bool = bool(options.get("randomize_human_deck", false))

	# 座位設定（Slice 1 權威模式）：options["seats"] 可以係 Array 或者
	# {index: cfg} Dictionary。每個 cfg：{kind:"human"|"ai", difficulty, options:{deck, tower_stars, monster_stars, talents, randomize_human_deck}}。
	# 冇提供就維持舊行為：座位 0 係人，1..3 係 AI。
	var seats_opt: Array = []
	var seats_raw = options.get("seats", null)
	if seats_raw is Array:
		seats_opt = seats_raw
	elif seats_raw is Dictionary:
		for key in seats_raw:
			var idx_key: int = clampi(int(key), 0, GameData.FACTIONS.size() - 1)
			while seats_opt.size() <= idx_key:
				seats_opt.append(null)
			seats_opt[idx_key] = seats_raw[key]

	for index in range(GameData.FACTIONS.size()):
		var faction: Dictionary = GameData.FACTIONS[index]
		var seat_cfg: Dictionary = {}
		if index < seats_opt.size() and seats_opt[index] is Dictionary:
			seat_cfg = seats_opt[index]
		var seat_opts: Dictionary = {}
		if seat_cfg.get("options", null) is Dictionary:
			seat_opts = seat_cfg["options"]
		var is_ai: bool = index != 0
		if seat_cfg.has("kind"):
			is_ai = str(seat_cfg["kind"]) != "human"
		elif seat_cfg.has("is_ai"):
			is_ai = bool(seat_cfg["is_ai"])

		var seat_deck_opt: Dictionary = deck_opt
		var seat_tower_star_opt: Dictionary = tower_star_opt
		var seat_monster_star_opt: Dictionary = monster_star_opt
		var seat_talent_opt: Dictionary = talent_opt
		var seat_randomize: bool = randomize_human
		if not is_ai:
			if seat_opts.get("deck", null) is Dictionary:
				seat_deck_opt = seat_opts["deck"]
			if seat_opts.get("tower_stars", null) is Dictionary:
				seat_tower_star_opt = seat_opts["tower_stars"]
			if seat_opts.get("monster_stars", null) is Dictionary:
				seat_monster_star_opt = seat_opts["monster_stars"]
			if seat_opts.get("talents", null) is Dictionary:
				seat_talent_opt = seat_opts["talents"]
			if seat_opts.has("randomize_human_deck"):
				seat_randomize = bool(seat_opts["randomize_human_deck"])

		var difficulty: String = ""
		if is_ai:
			difficulty = str(seat_cfg.get("difficulty", ""))
			if difficulty == "":
				var plan = GameData.AI_PLAN[index] if index < GameData.AI_PLAN.size() else null
				difficulty = str(plan) if plan != null else "normal"
			if not GameData.DIFFICULTY_LABELS.has(difficulty):
				difficulty = "normal"

		var tower_cards: Array = []
		var monster_cards: Array = []
		var random_deck: bool = is_ai or seat_randomize
		if not random_deck:
			tower_cards = _copy_array(seat_deck_opt.get("tower_cards", GameData.DEFAULT_TOWER_DECK))
			monster_cards = _copy_array(seat_deck_opt.get("monster_cards", GameData.DEFAULT_MONSTER_DECK))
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
		p.difficulty = difficulty if is_ai else ""
		p.aggression = float(base[(index + offset) % base.size()])
		p.talent_mods = GameData.identity_talent_mods() if is_ai else GameData.talent_mods(seat_talent_opt)
		p.gold = GameData.START_GOLD + int(p.talent_mods.get("start_gold_bonus", 0))
		p.hp = float(GameData.START_HP)
		p.income = GameData.BASE_INCOME
		p.alive = true
		p.tower_cards = tower_cards
		p.monster_cards = monster_cards
		p.monster_levels = monster_levels
		p.tower_stars = _full_stars(GameData.TOWER_ORDER, {} if is_ai else seat_tower_star_opt)
		p.monster_stars = _full_stars(GameData.MONSTER_ORDER, {} if is_ai else seat_monster_star_opt)
		players.append(p)

	state = MatchState.new()
	_aura_sources.clear()
	_spawn_gate.clear()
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
	var time_limit_opt = options.get("time_limit", null)
	if time_limit_opt != null:
		state.time_limit = float(time_limit_opt)
	else:
		state.time_limit = float(GameData.MATCH_TIME_LIMIT)
	if state.time_limit <= 0.0:
		state.time_limit = float(GameData.MATCH_TIME_LIMIT)
	var overtime_opt = options.get("overtime", null)
	if overtime_opt != null:
		state.overtime = float(overtime_opt)
	else:
		state.overtime = float(GameData.OVERTIME_DURATION)
	if not is_finite(state.overtime) or state.overtime < 0.0:
		state.overtime = float(GameData.OVERTIME_DURATION)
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
	step_count += 1
	state.t += dt
	if not state.fast_income and state.t >= GameData.INCOME_FAST_AT - 1e-6:
		state.fast_income = true
		_emit({"event": "incomeFast"})
	_update_income()
	_update_base_wave()
	_refresh_aura_sources()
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
	var tm: Dictionary = player.talent_mods if player.talent_mods is Dictionary else {}
	var vault_bonus: int = int(tm.get("vault_bonus", 0))
	for tower in state.towers:
		if tower.owner != player.id:
			continue
		var def: Dictionary = GameData.TOWERS[tower.type]
		if not def.has("income_bonus"):
			continue
		var lane_owner: PlayerState = _player_by_index(tower.lane)
		if lane_owner == null or not lane_owner.alive:
			continue
		bonus += int(def["income_bonus"]) + (tower.level - 1) * 2 + vault_bonus
		# vault Lv3／Lv5 複利：每 N 次收入結算額外金（state.tick 已先 +1）。
		var eff: Dictionary = GameData.level_effect(tower.type, tower.level)
		var every: int = int(eff.get("compound_every", 0))
		if every > 0 and state.tick % every == 0:
			bonus += int(eff.get("compound_bonus", 0))
	return bonus


func income_per_tick(player: PlayerState) -> int:
	var tm: Dictionary = player.talent_mods if player.talent_mods is Dictionary else {}
	return player.income + vault_income_bonus(player) + int(tm.get("income_bonus", 0))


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
	# 加時：所有場上操作（起塔、升級、拆除、派怪、升怪）一律禁止。
	if is_overtime() and kind in ["build", "upgrade", "sell", "summon", "upgradeMonster"]:
		return _fail("overtime")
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
	var tm: Dictionary = player.talent_mods if player.talent_mods is Dictionary else {}
	var build_cost: int = max(1, int(round(float(def["cost"]) * float(tm.get("tower_build_mult", 1.0)) * (float(tm.get("vault_cost_mult", 1.0)) if tower_type == "vault" else 1.0))))
	if player.gold < build_cost:
		return _fail("gold")

	player.gold -= build_cost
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
	var raw_cost: int = GameData.tower_upgrade_cost(def, tower.level + 1)
	if raw_cost < 0:
		return _fail("maxLevel")
	var tm: Dictionary = player.talent_mods if player.talent_mods is Dictionary else {}
	var cost: int = max(1, int(round(float(raw_cost) * float(tm.get("tower_upgrade_mult", 1.0)) * (float(tm.get("vault_cost_mult", 1.0)) if tower.type == "vault" else 1.0))))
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


## 正規時間到咗（加時期間，或加時為 0 時即係完場）。
func is_overtime() -> bool:
	return state.t >= state.time_limit - 1e-6


## 全場結束時間（正規 + 加時）。
func match_end_time() -> float:
	return state.time_limit + maxf(0.0, state.overtime)


func overtime_remaining() -> float:
	return maxf(0.0, match_end_time() - float(state.t))


func _action_summon(player: PlayerState, action: Dictionary) -> Dictionary:
	if state.t < float(GameData.SUMMON_LOCK) - 1e-6:
		return _fail("summonLocked")
	if is_overtime():
		return _fail("overtime")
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
	# 每批怪自己按 stagger 錯開；唔經入口閘，所以連續派多批會各自同時進行。
	var level: int = int(player.monster_levels.get(monster_type, 1))
	var stagger: float = GameData.monster_spawn_stagger(monster_type, level)
	for i in range(count):
		spawn_monster(player.id, lane_index, monster_type, {
			"spawn_delay": float(i) * stagger,
			"queue_at_entry": false,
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
	var raw_cost: int = GameData.monster_upgrade_cost(monster_type, current + 1)
	if raw_cost < 0:
		return _fail("maxLevel")
	var tm: Dictionary = player.talent_mods if player.talent_mods is Dictionary else {}
	var cost: int = max(1, int(round(float(raw_cost) * float(tm.get("monster_upgrade_mult", 1.0)))))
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
	var speed_mult: float = float(options.get("speed_mult", 1.0))
	var armor_bonus: int = int(options.get("armor_bonus", 0))
	if owner_player != null and not owner_player.is_ai:
		var tm: Dictionary = owner_player.talent_mods if owner_player.talent_mods is Dictionary else {}
		hp_mult *= float(tm.get("monster_hp_mult", 1.0))
		speed_mult *= float(tm.get("monster_speed_mult", 1.0))
		armor_bonus += int(tm.get("monster_armor_bonus", 0.0))
	var eff: Dictionary = GameData.level_effect(type, level)
	var max_hp: float = round(float(def["hp"]) * float(GameData.monster_level_mod(level)["hp"]) * GameData.star_stat_multiplier(star) * GameData.level_stat_mult(type, level) * hp_mult)
	var max_shield: float = 0.0
	if eff.has("shield_amount"):
		max_shield = round(float(eff["shield_amount"]) * GameData.star_stat_multiplier(star))
	elif def.has("shield"):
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
	m.poison_stacks = []
	m.spawn_delay = max(0.0, float(options.get("spawn_delay", 0.0)))
	m.armor_bonus = armor_bonus
	m.speed_mult = max(0.01, speed_mult)
	m.leak_bonus = max(0, int(options.get("leak_bonus", 0)))
	m.stun_until = 0.0
	m.marked_until = 0.0
	m.marked_vuln = 0.0
	m.shred_until = 0.0
	m.shred_flat = 0.0
	m.poison_armor_shred = 0.0
	m.burn_explode = false
	m.last_stand_used = false
	m.revive_used = false
	m.invuln_until = 0.0
	m.ability_used = false
	m.breath_cd = 0.0
	m.hidden_prev = false
	m.hit_until = 0.0
	state.monsters.append(m)
	if GameData.MONSTERS[type].has("aura"):
		_aura_sources.append(m)
	return m


func spawn_monster(owner_id: String, lane_index: int, type: String, options: Dictionary = {}) -> MonsterState:
	var x: float = min(float(GameData.COLS - 1), float(GameData.ENTRY.x) + 0.5 + rng.next_float() * 0.2)
	var y: float = max(0.0, min(float(GameData.ROWS - 1), float(GameData.ENTRY.y) + 0.5 + rng.range_float(-0.3, 0.3)))
	var m: MonsterState = spawn_monster_at(owner_id, lane_index, type, x, y, options)
	if bool(options.get("queue_at_entry", true)):
		_queue_at_entry(m, lane_index, float(options.get("spawn_delay", 0.0)))
	return m


## 入口閘（只用喺基礎波）；召喚設 queue_at_entry=false，唔會排喺其他批次後面。
## 分裂／召喚物喺死亡位置出現，唔經呢度。
func _spawn_gap_for(m: MonsterState) -> float:
	var eff: Dictionary = GameData.level_effect(m.type, m.level)
	return GameData.monster_spawn_stagger(m.type, m.level, m.speed_mult * float(eff.get("speed_mult", 1.0)))


func _queue_at_entry(m: MonsterState, lane_index: int, requested_delay: float = 0.0) -> void:
	var slot: float = state.t + maxf(0.0, requested_delay)
	var gate: float = float(_spawn_gate.get(lane_index, -1.0e9))
	if gate > slot:
		slot = gate
	m.spawn_delay = maxf(0.0, slot - state.t)
	_spawn_gate[lane_index] = slot + _spawn_gap_for(m)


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
# 系統：基礎波（每 30 秒、每賽道 10 隻＋指定波特殊怪／BOSS；屬性跟波數成長曲線）
# ---------------------------------------------------------------------------
func _update_base_wave() -> void:
	var guard: int = 0
	while state.t >= state.next_base_wave_at and guard < 1000:
		guard += 1
		var wave_time: float = state.next_base_wave_at
		# 正規時間完結後唔再出基礎波；加時只等現有怪獸行完。
		if wave_time >= state.time_limit - 1e-6:
			state.next_base_wave_at = 1.0e30
			break
		state.next_base_wave_at = wave_time + GameData.BASE_WAVE_INTERVAL
		var wave: int = max(1, GameData.base_wave_number(wave_time))
		var stats: Dictionary = GameData.base_wave_stats(wave)
		var special: Dictionary = GameData.base_wave_special(wave)
		var special_units: Array = []
		if special.get("units", []) is Array:
			special_units = special.get("units", [])
		for lane in state.lanes:
			var owner: PlayerState = _player_by_index(lane.index)
			if owner == null or not owner.alive:
				continue
			var target: int = next_alive_index_after(owner.index)
			if target < 0:
				continue
			var wave_count: int = GameData.BASE_WAVE_COUNT
			var wave_hp_mult: float = float(stats["hp_mult"])
			var wave_leak_bonus: int = int(stats["leak_bonus"])
			var tm: Dictionary = owner.talent_mods if owner.talent_mods is Dictionary else {}
			if not owner.is_ai:
				wave_count = int(tm.get("base_wave_count", GameData.BASE_WAVE_COUNT))
				wave_hp_mult = float(stats["hp_mult"]) * float(tm.get("base_wave_hp_mult", 1.0))
				wave_leak_bonus = int(stats["leak_bonus"]) + int(tm.get("base_wave_leak_bonus", 0))
			var stagger: float = GameData.monster_spawn_stagger("grunt", 1)
			for i in range(wave_count):
				spawn_monster(owner.id, target, "grunt", {
					"bounty_scale": float(stats["bounty_scale"]),
					"level": 1, "star": 1, "hp_mult": wave_hp_mult,
					"armor_bonus": int(stats["armor_bonus"]),
					"speed_mult": float(stats["speed_mult"]),
					"leak_bonus": wave_leak_bonus,
					"spawn_delay": float(i) * stagger,
				})
			# 指定波特殊怪／BOSS：排喺小兵後面（spawn_delay 0 經入口閘自動接住隊尾）。
			var extra_count: int = 0
			var specials: Array = []
			for su in special_units:
				if not (su is Dictionary):
					continue
				var stype: String = str(su.get("type", ""))
				var scount: int = max(0, int(su.get("count", 0)))
				if scount <= 0 or not GameData.MONSTERS.has(stype):
					continue
				for _j in range(scount):
					spawn_monster(owner.id, target, stype, {
						"bounty_scale": float(stats["bounty_scale"]),
						"level": 1, "star": 1, "hp_mult": wave_hp_mult,
						"armor_bonus": int(stats["armor_bonus"]),
						"speed_mult": float(stats["speed_mult"]),
						"leak_bonus": wave_leak_bonus,
						"spawn_delay": 0.0,
					})
					extra_count += 1
				specials.append({"type": stype, "count": scount})
			_emit({
				"event": "baseWave", "from": owner.id, "lane": target,
				"count": wave_count + extra_count, "grunt_count": wave_count, "wave": wave,
				"specials": specials,
				"special_label": str(special.get("label", "")),
				"boss": bool(special.get("boss", false)),
				"hp_mult": wave_hp_mult,
				"armor_bonus": int(stats["armor_bonus"]),
				"speed_mult": float(stats["speed_mult"]),
				"leak_bonus": wave_leak_bonus,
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


## 收集附近友軍領主光環：回傳 {speed, regen, armor}（全部取最高，唔疊加）。
func _refresh_aura_sources() -> void:
	_aura_sources.clear()
	for m in state.monsters:
		if m.alive and GameData.MONSTERS[m.type].has("aura"):
			_aura_sources.append(m)


func _aura_buffs(monster: MonsterState) -> Dictionary:
	var speed_pct: float = 0.0
	var regen: float = 0.0
	var armor: float = 0.0
	for other in _aura_sources:
		if other == monster or not other.alive or other.lane != monster.lane:
			continue
		if other.spawn_delay > 0.0:
			continue
		var def: Dictionary = GameData.MONSTERS[other.type]
		var aura = def.get("aura", null)
		if aura == null:
			continue
		var eff: Dictionary = GameData.level_effect(other.type, other.level)
		var radius: float = float(eff.get("aura_radius", aura["radius"]))
		if _hypot(other.x - monster.x, other.y - monster.y) > radius:
			continue
		speed_pct = max(speed_pct, float(eff.get("aura_speed_pct", aura["speed_pct"])))
		regen = max(regen, float(eff.get("aura_regen", 0.0)))
		armor = max(armor, float(eff.get("aura_armor", 0.0)))
	return {"speed": speed_pct, "regen": regen, "armor": armor}


func _aura_boost(monster: MonsterState) -> float:
	return float(_aura_buffs(monster)["speed"])


func _shield_interval(type: String, level: int) -> float:
	var def: Dictionary = GameData.MONSTERS[type]
	var eff: Dictionary = GameData.level_effect(type, level)
	if eff.has("shield_interval"):
		return float(eff["shield_interval"])
	if def.has("shield"):
		return float(def["shield"]["interval"])
	return 0.0


func _update_monster_abilities(dt: float) -> void:
	for monster in state.monsters:
		if not monster.alive or monster.spawn_delay > 0.0:
			continue
		var def: Dictionary = GameData.MONSTERS[monster.type]
		var eff: Dictionary = GameData.level_effect(monster.type, monster.level)

		# 回血：mossling／immortal base，colossus Lv5／mossling Lv5 override。
		var regen_rate: float = 0.0
		if def.has("regen"):
			regen_rate = float(def["regen"]["hp_per_sec"])
		if eff.has("regen_override"):
			regen_rate = float(eff["regen_override"])
		if regen_rate > 0.0 and monster.hp > 0.0:
			monster.hp = min(monster.max_hp, monster.hp + regen_rate * dt)

		# 隱身回血（shade Lv5）：上一幀未被揭示先回。
		if eff.has("hidden_regen") and monster.hidden_prev and monster.hp > 0.0:
			monster.hp = min(monster.max_hp, monster.hp + float(eff["hidden_regen"]) * dt)

		# 領主光環回血（warlord Lv3／Lv5）。
		var buffs: Dictionary = _aura_buffs(monster)
		var aura_regen: float = float(buffs["regen"])
		if aura_regen > 0.0 and monster.hp > 0.0:
			monster.hp = min(monster.max_hp, monster.hp + aura_regen * dt)

		# 護盾（base 或 mossling／shield 效果賦予）。
		if monster.max_shield > 0.0:
			if monster.shield_cooldown > 0.0:
				monster.shield_cooldown = max(0.0, monster.shield_cooldown - dt)
			elif monster.shield < monster.max_shield:
				monster.shield = monster.max_shield
				monster.shield_cooldown = 0.0

		if def.has("heal"):
			var heal: Dictionary = def["heal"]
			var heal_radius: float = float(eff.get("heal_radius", heal["radius"]))
			var heal_amount: float = float(eff.get("heal_amount", heal["amount"]))
			var heal_interval: float = float(eff.get("heal_interval", heal["interval"]))
			var cleanse: bool = bool(eff.get("cleanse", false))
			monster.heal_cooldown -= dt
			if monster.heal_cooldown <= 0.0:
				monster.heal_cooldown = heal_interval
				for other in state.monsters:
					if other == monster or not other.alive or other.lane != monster.lane:
						continue
					if other.spawn_delay > 0.0:
						continue
					if _hypot(other.x - monster.x, other.y - monster.y) > heal_radius:
						continue
					if other.hp < other.max_hp:
						other.hp = min(other.max_hp, other.hp + heal_amount)
					if cleanse:
						_clear_poison(other)


## 怪獸到達賽道出口：活人賽道扣血，然後傳送去順時針下一條生還、亦唔係佢主人嘅
## 賽道入口；狀態（HP／護盾／等級／星級／限時效果）全部保留。已經漏過嘅賽道可以
## 重複漏：例如紅方出怪、對手得藍同綠 → 藍→綠→藍→綠…（永遠跳過紅）。
## 全部玩家都死晒先會消失（leakEnd）；得返主人自己生還就留喺主人賽道。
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
			"monster_id": monster.id, "hidden": is_hidden_monster(monster),
		})
	var next_lane: int = _next_leak_lane(monster, from_lane)
	if next_lane < 0:
		monster.alive = false
		_emit({
			"event": "leakEnd", "monster_id": monster.id, "monster_type": monster.type,
			"owner": monster.owner, "lane": from_lane, "damage": damage,
			"victim": victim.id if victim != null else "",
			"hidden": is_hidden_monster(monster),
		})
		return
	monster.lane = next_lane
	monster.x = clampf(float(GameData.ENTRY.x) + 0.5 + rng.next_float() * 0.3, 0.0, float(GameData.COLS - 1))
	monster.y = clampf(float(GameData.ENTRY.y) + 0.5 + rng.range_float(-0.35, 0.35), 0.0, float(GameData.ROWS - 1))
	monster.target_tower_id = -1
	monster.attack_cooldown = 0.0
	# 漏怪唔排隊：一漏就即刻喺下一條賽道入口出現，就算一秒內累積十幾隻都一樣。
	monster.spawn_delay = 0.0
	_emit({
		"event": "teleport", "monster_id": monster.id, "monster_type": monster.type,
		"owner": monster.owner, "from_lane": from_lane, "to_lane": next_lane,
		"damage": damage, "victim": victim.id if victim != null else "",
		"hidden": is_hidden_monster(monster),
	})


## 漏怪下一條賽道：由當前出口順時針掃一圈（最後先返到當前賽道本身），揀第一條
## 生還而又唔係怪獸主人嘅賽道 —— 死咗嘅賽道同主人自己條賽道一律跳過，已漏過嘅
## 賽道可以再漏。例：紅怪、藍綠生還 → 藍→綠→藍…；綠死後剩紅藍 → 紅怪去藍、
## 藍怪去紅，各自喺對方場地循環。冇任何非主人生還賽道（得返主人自己）→ 主人
## 賽道；全部玩家都死晒先回 -1（隻怪消失）。
func _next_leak_lane(monster: MonsterState, from_lane: int) -> int:
	var count: int = state.players.size()
	if count <= 0:
		return -1
	var owner_player: PlayerState = find_player(monster.owner)
	var owner_idx: int = owner_player.index if owner_player != null else -1
	var idx: int = GameData.next_index(from_lane)
	for _i in range(count):
		if idx != owner_idx:
			var p: PlayerState = state.players[idx]
			if p != null and p.alive:
				return idx
		idx = GameData.next_index(idx)
	# 行勻都冇非主人生還賽道：得返主人自己（或主人已死）。
	if owner_idx >= 0 and owner_idx < count:
		var op: PlayerState = state.players[owner_idx]
		if op != null and op.alive:
			return owner_idx
	return -1


## 由 viewer_id 嘅角度睇，呢隻怪可唔可以見到（場上＋地圖）：
## - 唔係隱形怪 → 見到；被標記（易傷）→ 見到
## - 自己放出嘅隱形怪 → 見到
## - viewer 自己嘅反隱塔（哨塔）覆蓋範圍內 → 見到
## - 其他情況（對手嘅隱形怪、自己冇反隱）→ 唔見到
func is_visible_to(monster: MonsterState, viewer_id: String, ignore_alive: bool = false) -> bool:
	if monster == null or (not ignore_alive and not monster.alive):
		return false
	var def: Dictionary = GameData.MONSTERS.get(monster.type, {})
	if not (def.get("traits", []) as Array).has("invisible"):
		return true
	if state.t < monster.marked_until:
		return true
	if viewer_id != "" and monster.owner == viewer_id:
		return true
	if viewer_id == "":
		return false
	for tower in state.towers:
		if tower.owner != viewer_id or tower.lane != monster.lane:
			continue
		var tdef: Dictionary = GameData.TOWERS[tower.type]
		if not bool(tdef.get("reveals", false)):
			continue
		# 反隱範圍＝哨塔射程（跟住局內等級／射程加成）；刺客等 detect_mult 再縮半徑。
		var meff: Dictionary = GameData.level_effect(monster.type, monster.level)
		var detection: float = tower_range(tower) * float(meff.get("detect_mult", 1.0))
		if _hypot(monster.x - (float(tower.col) + 0.5), monster.y - (float(tower.row) + 0.5)) <= detection:
			return true
	return false


## 呢隻怪喺事件發出嗰刻係咪「隱形且未被標記」（用嚟過濾事件：唔係所有 viewer 都見到）。
func is_hidden_monster(monster: MonsterState) -> bool:
	if monster == null:
		return false
	var def: Dictionary = GameData.MONSTERS.get(monster.type, {})
	if not (def.get("traits", []) as Array).has("invisible"):
		return false
	return state.t >= monster.marked_until


func _find_monster_by_id(monster_id: int):
	for m in state.monsters:
		if m.id == monster_id:
			return m
	return null


## 事件對 viewer_id 可唔可見（規則見 docs/online-architecture.md §5.6）。
## `_events_for_viewer` 會逐個事件用呢個 helper 判斷。
func _event_monster_visible(monster_id: int, viewer_id: String, hidden: bool, owner: String, exempt: Array = []) -> bool:
	if exempt.has(viewer_id):
		return true
	if not hidden:
		return true
	if viewer_id == "":
		return false
	if owner != "" and viewer_id == owner:
		return true
	var m = _find_monster_by_id(monster_id)
	if m == null:
		return false
	return is_visible_to(m, viewer_id, true)


func _towers_in_radius(center: Vector2, radius: float, lane: int, exclude_id: int = -1) -> Array:
	var out: Array = []
	for tower in state.towers:
		if tower.id == exclude_id or tower.lane != lane:
			continue
		if _hypot(tower.col + 0.5 - center.x, tower.row + 0.5 - center.y) <= radius:
			out.append(tower)
	return out


func _breath_strike(monster: MonsterState, damage: float) -> void:
	var lane_index: int = monster.lane
	for tower in state.towers.duplicate():
		if tower.lane != lane_index:
			continue
		tower.hp -= damage
		if tower.hp <= 0.0:
			remove_tower(tower)
	_emit({
		"event": "breath", "monster_id": monster.id, "monster_type": monster.type,
		"lane": lane_index, "damage": damage,
		"owner": monster.owner, "hidden": is_hidden_monster(monster),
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
		var eff: Dictionary = GameData.level_effect(monster.type, monster.level)
		# hidden_prev = 上一幀（reveal 之前）係咪未被揭示。
		monster.hidden_prev = _is_hidden(monster)
		if traits.has("invisible"):
			monster.revealed = false

		var lane: LaneState = state.lanes[monster.lane]
		if lane == null:
			continue

		if monster.x >= GameData.EXIT.x + 0.5:
			_leave_lane(monster)
			continue

		var stunned: bool = state.t < monster.stun_until

		if traits.has("siege") and not traits.has("flying"):
			if monster.attack_cooldown > 0.0:
				monster.attack_cooldown = max(0.0, monster.attack_cooldown - dt)
			var siege: Dictionary = def["siege"]
			var tower: TowerState = _tower_in_reach(monster, float(siege["radius"]))
			if tower != null:
				monster.target_tower_id = tower.id
				if monster.attack_cooldown <= 0.0 and not stunned:
					var interval: float = float(siege.get("interval", GameData.SIEGE_INTERVAL))
					if eff.has("siege_interval_mult"):
						interval *= float(eff["siege_interval_mult"])
					if eff.has("siege_interval_low_hp_mult") and monster.hp <= monster.max_hp * 0.5:
						interval *= float(eff["siege_interval_low_hp_mult"])
					monster.attack_cooldown = max(0.05, interval)
					var siege_damage: float = float(siege["damage"])
					tower.hp -= siege_damage
					var splash_pct: float = float(eff.get("splash_pct", 0.0))
					if splash_pct > 0.0 and float(eff.get("splash_radius", 0.0)) > 0.0:
						var others: Array = _towers_in_radius(
							Vector2(tower.col + 0.5, tower.row + 0.5),
							float(eff["splash_radius"]), tower.lane, tower.id
						)
						for other in others:
							other.hp -= siege_damage * splash_pct
							if other.hp <= 0.0:
								remove_tower(other)
					if tower.hp <= 0.0:
						remove_tower(tower)
				continue
			monster.target_tower_id = -1

		var slow_resist: float = clampf(float(eff.get("slow_resist", 0.0)), 0.0, 1.0)
		var in_tail: bool = monster.x >= float(GameData.COLS - 8)
		var tail_slow_immune: bool = in_tail and bool(eff.get("tail_slow_immune", false))
		var slowed: bool = state.t < monster.slow_until and not traits.has("unslowable") and not tail_slow_immune
		var slow_factor: float = 1.0
		if slowed:
			slow_factor = 1.0 - clampf(monster.slow_pct * (1.0 - slow_resist), 0.0, 1.0)
		var speed: float = GameData.monster_speed_of(monster.type, monster.level) * monster.speed_mult * slow_factor
		if eff.has("speed_mult"):
			speed *= float(eff["speed_mult"])
		if in_tail and eff.has("tail_speed_mult"):
			speed *= float(eff["tail_speed_mult"])
		if monster.hidden_prev and eff.has("hidden_speed_pct"):
			speed *= 1.0 + float(eff["hidden_speed_pct"])

		if def.has("berserk") and monster.hp <= monster.max_hp * float(def["berserk"]["hp_pct"]):
			speed *= 1.0 + float(def["berserk"]["speed_pct"])
		speed *= 1.0 + float(_aura_buffs(monster)["speed"])
		if stunned:
			speed = 0.0

		if traits.has("flying"):
			# 古龍龍息：飛到 x >= 13 首次；Lv5 之後每 5 秒再噴。
			if eff.has("breath_damage"):
				var breath_interval: float = float(eff.get("breath_interval", 0.0))
				if not monster.ability_used and monster.x >= 13.0:
					monster.ability_used = true
					_breath_strike(monster, float(eff["breath_damage"]))
					if breath_interval > 0.0:
						monster.breath_cd = state.t + breath_interval
				elif monster.ability_used and float(eff.get("breath_repeat_damage", 0.0)) > 0.0 and state.t >= monster.breath_cd:
					_breath_strike(monster, float(eff["breath_repeat_damage"]))
					monster.breath_cd = state.t + breath_interval
			var fly_x: float = float(GameData.EXIT.x) + 0.5
			var fly_y: float = float(GameData.ENTRY.y) + 0.5
			var fdx: float = fly_x - monster.x
			var fdy: float = fly_y - monster.y
			var flen: float = _hypot(fdx, fdy)
			if flen > 1e-6 and speed > 0.0:
				var fstep: float = min(flen, speed * dt)
				monster.x += (fdx / flen) * fstep
				monster.y += (fdy / flen) * fstep
			continue

		if speed <= 0.0:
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
	var base: float = GameData.tower_range_of(tower.type, tower.level)
	var def: Dictionary = GameData.TOWERS[tower.type]
	if def.has("buff"):
		var eff: Dictionary = GameData.level_effect(tower.type, tower.level)
		base += float(eff.get("range_bonus", 0.0))
	return base


func _is_hidden(monster: MonsterState) -> bool:
	if state.t < monster.marked_until:
		return false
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
		if not bool(def.get("reveals", false)):
			continue
		var lane_owner: PlayerState = _player_by_index(tower.lane)
		if lane_owner == null or not lane_owner.alive:
			continue
		var cx: float = tower.col + 0.5
		var cy: float = tower.row + 0.5
		var base_detection: float = tower_range(tower)
		for monster in state.monsters:
			if not monster.alive or monster.lane != tower.lane or monster.revealed:
				continue
			var eff: Dictionary = GameData.level_effect(monster.type, monster.level)
			var detection: float = base_detection * float(eff.get("detect_mult", 1.0))
			if _hypot(monster.x - cx, monster.y - cy) <= detection:
				monster.revealed = true


func _effective_armor(monster: MonsterState) -> float:
	var eff: Dictionary = GameData.level_effect(monster.type, monster.level)
	var armor: float = GameData.monster_armor_of(monster.type, monster.level) + float(monster.armor_bonus)
	armor += float(eff.get("armor_bonus", 0.0))
	armor += float(_aura_buffs(monster)["armor"])
	if GameData.is_flying(monster.type):
		return armor
	var shred: float = 0.0
	var floor_val: float = 0.0
	for tower in state.towers:
		if tower.lane != monster.lane:
			continue
		var def: Dictionary = GameData.TOWERS[tower.type]
		if not def.has("shred"):
			continue
		var lane_owner: PlayerState = _player_by_index(tower.lane)
		if lane_owner == null or not lane_owner.alive:
			continue
		var teff: Dictionary = GameData.level_effect(tower.type, tower.level)
		var radius: float = float(def["shred"]["radius"]) + float(GameData.tower_level_mod(tower.level)["range"]) + float(teff.get("range_bonus", 0.0))
		var dist: float = _hypot(tower.col + 0.5 - monster.x, tower.row + 0.5 - monster.y)
		if dist <= radius:
			shred = max(shred, float(def["shred"]["armor"]) + float(teff.get("shred_bonus", 0.0)) + (tower.level - 1))
			floor_val = min(floor_val, float(teff.get("armor_floor", 0.0)))
	if state.t < monster.shred_until:
		shred += monster.shred_flat
	if state.t < monster.poison_until:
		shred += monster.poison_armor_shred
	var mult: float = float(eff.get("shred_mult", 1.0))
	if mult <= 0.0:
		return armor
	shred *= mult
	if shred <= 0.0:
		return armor
	return max(floor_val, armor - shred)


func _apply_raw_damage(monster: MonsterState, amount: float) -> void:
	if not monster.alive or amount <= 0.0:
		return
	if state.t < monster.invuln_until:
		return
	var eff: Dictionary = GameData.level_effect(monster.type, monster.level)
	if eff.has("damage_cap"):
		amount = min(amount, float(eff["damage_cap"]))
	var berserk_reduce: float = float(eff.get("berserk_reduce", 0.0))
	if berserk_reduce > 0.0 and monster.hp <= monster.max_hp * 0.5:
		amount *= 1.0 - berserk_reduce
	if amount <= 0.0:
		return
	if monster.shield > 0.0:
		var absorbed: float = min(monster.shield, amount)
		monster.shield -= absorbed
		amount -= absorbed
		if monster.shield < monster.max_shield:
			monster.shield_cooldown = _shield_interval(monster.type, monster.level)
		if monster.shield <= 0.0:
			if eff.has("shield_break_damage"):
				var hit_towers: Array = _towers_in_radius(
					Vector2(monster.x, monster.y),
					float(eff.get("shield_break_radius", 0.0)), monster.lane
				)
				for tower in hit_towers:
					tower.hp -= float(eff["shield_break_damage"])
					if tower.hp <= 0.0:
						remove_tower(tower)
		if amount <= 0.0:
			return
	monster.hp -= amount
	if monster.hp > 0.0:
		return
	if eff.has("last_stand_pct") and not monster.last_stand_used:
		monster.last_stand_used = true
		var pct: float = float(eff["last_stand_pct"])
		monster.hp = max(1.0, round(monster.max_hp * pct)) if pct > 0.0 else 1.0
		return
	if eff.has("revive_pct") and not monster.revive_used:
		monster.revive_used = true
		monster.hp = max(1.0, round(monster.max_hp * float(eff["revive_pct"])))
		_clear_poison(monster)
		if eff.has("revive_invuln"):
			monster.invuln_until = state.t + float(eff["revive_invuln"])
		return
	_kill_monster(monster)


func _kill_monster(monster: MonsterState, depth: int = 0) -> void:
	if not monster.alive:
		return
	monster.alive = false
	var def: Dictionary = GameData.MONSTERS[monster.type]
	var eff: Dictionary = GameData.level_effect(monster.type, monster.level)
	var defender: PlayerState = _player_by_index(monster.lane)

	if defender != null:
		var bounty: int = 0
		if monster.bounty_scale > 0.0:
			bounty = max(1, int(round(float(def["bounty"]) * monster.bounty_scale)))
		if not defender.is_ai and bounty > 0:
			var dtm: Dictionary = defender.talent_mods if defender.talent_mods is Dictionary else {}
			bounty = max(1, int(round(float(bounty) * float(dtm.get("bounty_mult", 1.0)))))
		defender.gold += bounty
		defender.killed_bounty += bounty
		_emit({
			"event": "kill", "defender": defender.id, "bounty": bounty,
			"lane": monster.lane, "x": monster.x, "y": monster.y,
			"monster_type": monster.type, "owner": monster.owner,
			"monster_id": monster.id, "hidden": is_hidden_monster(monster),
		})

	# 火焰塔 Lv5 爆燃：燃燒中死亡 → 對 1.5 格內地面敵人爆炸（aoe）。
	if _has_active_burn(monster):
		var feff: Dictionary = GameData.level_effect("flame", 5)
		var explode_damage: float = float(feff.get("burn_explode_damage", 20.0))
		var explode_radius: float = float(feff.get("burn_explode_radius", 1.5))
		var explode_targets: Array = []
		for other in state.monsters:
			if other == monster or not other.alive or other.lane != monster.lane:
				continue
			if other.spawn_delay > 0.0 or GameData.is_flying(other.type):
				continue
			if _hypot(other.x - monster.x, other.y - monster.y) <= explode_radius:
				explode_targets.append(other)
		_emit({
			"event": "explode", "monster_id": monster.id, "x": monster.x, "y": monster.y,
			"lane": monster.lane, "radius": explode_radius,
			"owner": monster.owner, "hidden": is_hidden_monster(monster),
		})
		for other in explode_targets:
			_hit(other, explode_damage, true)

	# 毒塔 Lv5 毒王：死亡時把剩餘毒（未過期）傳播到同賽道下一個目標
	# （最前嘅活著地面怪）；傳播出去嘅毒保留剩餘時間，亦可以再傳落去。
	var venom_stacks: Array = []
	for pst in monster.poison_stacks:
		if not (pst is Dictionary):
			continue
		if not bool(pst.get("spread", false)):
			continue
		if state.t >= float(pst.get("until", 0.0)):
			continue
		venom_stacks.append(pst)
	if not venom_stacks.is_empty():
		var next_target: MonsterState = null
		var best_dist: int = GameData.INF
		for other in state.monsters:
			if other == monster or not other.alive or other.lane != monster.lane:
				continue
			if other.spawn_delay > 0.0 or GameData.is_flying(other.type):
				continue
			var d: int = _dist_field_of(other)
			if d < best_dist:
				best_dist = d
				next_target = other
		if next_target != null:
			for pst in venom_stacks:
				var remain: float = float(pst.get("until", 0.0)) - state.t
				if remain > 0.0:
					_apply_poison(next_target, float(pst.get("dps", 0.0)), remain,
						float(pst.get("shred", 0.0)), true, false, true)

	if def.has("bomb"):
		var bomb: Dictionary = def["bomb"]
		var radius: float = float(eff.get("bomb_radius", bomb["radius"]))
		var damage: float = float(eff.get("bomb_damage", bomb["damage"]))
		for tower in _towers_in_radius(Vector2(monster.x, monster.y), radius, monster.lane):
			tower.hp -= damage
			if tower.hp <= 0.0:
				remove_tower(tower)
		if bool(eff.get("chain_bomber", false)) and depth <= 0:
			var chain_radius: float = float(eff.get("chain_radius", 0.0))
			var chain_targets: Array = []
			for other in state.monsters:
				if other == monster or not other.alive or other.lane != monster.lane:
					continue
				if other.type != monster.type or other.spawn_delay > 0.0:
					continue
				if _hypot(other.x - monster.x, other.y - monster.y) <= chain_radius:
					chain_targets.append(other)
			for other in chain_targets:
				_kill_monster(other, depth + 1)

	if eff.has("split_units"):
		var units: Array = eff["split_units"]
		var total: int = 0
		for u in units:
			total += int(u["count"])
		var idx: int = 0
		for u in units:
			for i in range(int(u["count"])):
				var offset: float = (idx - (total - 1) / 2.0) * 0.22 if total > 1 else 0.0
				spawn_monster_at(monster.owner, monster.lane, str(u["type"]), monster.x, monster.y + offset, {
					"bounty_scale": 0.0, "level": 1, "star": 1,
				})
				idx += 1
	elif def.has("split"):
		var split: Dictionary = def["split"]
		var count: int = int(split["count"])
		for i in range(count):
			var offset: float = (i - (count - 1) / 2.0) * 0.22 if count > 1 else 0.0
			spawn_monster_at(monster.owner, monster.lane, str(split["type"]), monster.x, monster.y + offset, {
				"bounty_scale": 0.0, "level": 1, "star": 1,
			})


func _hit(monster: MonsterState, damage: float, is_aoe: bool = false, ignore_armor: bool = false, hit_delay: float = 0.0) -> void:
	if not monster.alive:
		return
	# hit_until 係純視覺欄位：命中瞬間起 0.10 秒受擊閃白。hit_delay 令閃白跟投射物
	# 抵達時間（Q2），唔影響傷害結算（傷害仍然係發射同一 tick 扣）。
	monster.hit_until = max(monster.hit_until, state.t + hit_delay + 0.10)
	if state.t < monster.marked_until:
		damage *= 1.0 + monster.marked_vuln
	if is_aoe:
		var eff: Dictionary = GameData.level_effect(monster.type, monster.level)
		var aoe_resist: float = float(eff.get("aoe_resist", 0.0))
		if aoe_resist > 0.0:
			damage *= 1.0 - aoe_resist
	var applied: float = damage
	if not ignore_armor:
		applied = max(1.0, damage - _effective_armor(monster))
	_apply_raw_damage(monster, applied)


## 增幅塔對 tower 嘅加成：回傳 {range: 光環半徑加成（只對增幅塔自己）, interval_pct: 攻速加成}。
func _amplifier_bonus_for(tower: TowerState) -> Dictionary:
	var pct: float = 0.0
	for other in state.towers:
		if other.id == tower.id or other.lane != tower.lane:
			continue
		var other_def: Dictionary = GameData.TOWERS[other.type]
		if not other_def.has("buff"):
			continue
		var eff: Dictionary = GameData.level_effect(other.type, other.level)
		var radius: float = float(other_def["buff"]["radius"]) + float(GameData.tower_level_mod(other.level)["range"]) + float(eff.get("range_bonus", 0.0))
		var dist: float = _hypot(other.col - tower.col, other.row - tower.row)
		if dist > radius:
			continue
		var bonus: float = float(other_def["buff"]["interval_pct"]) + 0.05 * (other.level - 1)
		if eff.has("group_bonus_pct"):
			var count: int = 0
			for t2 in state.towers:
				if t2.id == other.id or t2.lane != other.lane:
					continue
				if _hypot(t2.col - other.col, t2.row - other.row) <= radius:
					count += 1
			if count >= int(eff.get("group_min", 3)):
				bonus += float(eff["group_bonus_pct"])
		pct = max(pct, bonus)
	return {"interval_pct": pct}


func _effective_interval(tower: TowerState) -> float:
	var def: Dictionary = GameData.TOWERS[tower.type]
	var pct: float = float(_amplifier_bonus_for(tower)["interval_pct"])
	var owner: PlayerState = find_player(tower.owner)
	var mult: float = 1.0
	if owner != null and owner.talent_mods is Dictionary:
		mult = float(owner.talent_mods.get("tower_interval_mult", 1.0))
	var eff: Dictionary = GameData.level_effect(tower.type, tower.level)
	var base: float = float(eff.get("interval", def["interval"])) * float(eff.get("interval_mult", 1.0))
	return max(0.05, base * (1.0 - min(0.6, pct)) * mult)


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
	var eff: Dictionary = GameData.level_effect(tower.type, tower.level)
	var candidates: Array = _visible_targets_in_range(tower, attack_range)
	if candidates.is_empty():
		return []

	if bool(def.get("aoe", false)):
		return candidates

	if str(def.get("targeting", "first")) == "strongest":
		var count: int = max(1, int(eff.get("targets", def.get("targets", 1))))
		var sorted: Array = candidates.duplicate()
		_insertion_sort(sorted, func(a, b):
			if a.hp != b.hp:
				return a.hp > b.hp
			return _dist_field_of(a) < _dist_field_of(b)
		)
		return sorted.slice(0, count)

	var sorted_first: Array = candidates.duplicate()
	_insertion_sort(sorted_first, func(a, b):
		return _dist_field_of(a) < _dist_field_of(b)
	)
	var count_first: int = max(1, int(eff.get("targets", def.get("targets", 1))))
	return sorted_first.slice(0, count_first)


func _apply_slow(monster: MonsterState, pct: float, duration: float) -> void:
	if GameData.MONSTERS[monster.type]["traits"].has("unslowable"):
		return
	if state.t < monster.slow_until:
		monster.slow_pct = max(monster.slow_pct, pct)
		monster.slow_until = max(monster.slow_until, state.t + duration)
	else:
		monster.slow_pct = pct
		monster.slow_until = state.t + duration


func _apply_mark(monster: MonsterState, time: float, vuln: float) -> void:
	if state.t < monster.marked_until:
		monster.marked_vuln = max(monster.marked_vuln, vuln)
		monster.marked_until = max(monster.marked_until, state.t + time)
	else:
		monster.marked_vuln = vuln
		monster.marked_until = state.t + time


func _poison_entry(dps: float, until: float, shred: float, burn: bool, spread: bool, merge: bool) -> Dictionary:
	# key 次序固定（snapshot re-encode 要 byte-identical）。
	return {
		"dps": dps, "until": until, "shred": shred,
		"burn": burn, "spread": spread, "merge": merge,
	}


func _prune_poison(monster: MonsterState, at_time: float = -1.0) -> void:
	var now: float = state.t if at_time < 0.0 else at_time
	var kept: Array = []
	for st in monster.poison_stacks:
		if st is Dictionary and now < float(st.get("until", 0.0)):
			kept.append(st)
	monster.poison_stacks = kept


## 由 poison_stacks 重算 UI／舊 snapshot／舊測試用嘅彙總欄位。
## poison_until＝最遲到期時間；poison_dps＝所有生效層總和；poison_armor_shred＝最大破甲。
func _sync_poison(monster: MonsterState, at_time: float = -1.0) -> void:
	_prune_poison(monster, at_time)
	var total_dps: float = 0.0
	var max_until: float = 0.0
	var max_shred: float = 0.0
	var any_burn: bool = false
	for st in monster.poison_stacks:
		total_dps += float(st.get("dps", 0.0))
		max_until = max(max_until, float(st.get("until", 0.0)))
		max_shred = max(max_shred, float(st.get("shred", 0.0)))
		if bool(st.get("burn", false)):
			any_burn = true
	monster.poison_dps = total_dps
	monster.poison_until = max_until if total_dps > 0.0 else 0.0
	monster.poison_armor_shred = max_shred
	if not any_burn:
		monster.burn_explode = false


func _has_active_burn(monster: MonsterState) -> bool:
	for st in monster.poison_stacks:
		if st is Dictionary and bool(st.get("burn", false)) and state.t < float(st.get("until", 0.0)):
			return true
	# 舊 snapshot／外部直接設欄位嘅 fallback
	return monster.poison_stacks.is_empty() and monster.burn_explode and state.t < monster.poison_until


func _clear_poison(monster: MonsterState) -> void:
	monster.poison_stacks = []
	monster.poison_until = 0.0
	monster.poison_dps = 0.0
	monster.poison_armor_shred = 0.0
	monster.burn_explode = false


func _apply_poison(monster: MonsterState, dps: float, time: float, shred: float = 0.0,
		stack: bool = false, burn: bool = false, spread: bool = false) -> void:
	if dps <= 0.0 or time <= 0.0:
		return
	_prune_poison(monster)
	var until: float = state.t + time
	if stack:
		# 累毒：每次獨立一層，獨立計時，可無限疊加。
		monster.poison_stacks.append(_poison_entry(dps, until, shred, burn, spread, false))
	else:
		# 舊式：同類（毒／燃燒分開）取最高 dps、最遲到期、最高破甲。
		var merged: bool = false
		for st in monster.poison_stacks:
			if not bool(st.get("merge", false)) or bool(st.get("burn", false)) != burn:
				continue
			st["dps"] = max(float(st.get("dps", 0.0)), dps)
			st["until"] = max(float(st.get("until", 0.0)), until)
			if shred > 0.0:
				st["shred"] = max(float(st.get("shred", 0.0)), shred)
			merged = true
			break
		if not merged:
			monster.poison_stacks.append(_poison_entry(dps, until, shred, burn, spread, true))
	_sync_poison(monster)


func _update_combat(dt: float) -> void:
	_reveal_targets()

	# DoT（毒／燃燒）：每幀 dps*dt，無視護甲但會經 cap／減傷／護盾。
	var pi: int = 0
	while pi < state.monsters.size():
		var pm: MonsterState = state.monsters[pi]
		pi += 1
		if not pm.alive:
			continue
		_sync_poison(pm)
		if pm.poison_dps > 0.0:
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

		var eff: Dictionary = GameData.level_effect(tower.type, tower.level)
		var attack_range: float = tower_range(tower)
		var targets: Array = _pick_targets(tower, attack_range)
		if targets.is_empty():
			continue

		tower.cooldown = _effective_interval(tower)
		var damage: float = tower_damage(tower)

		if bool(def.get("aoe", false)):
			var cast_id: int = _new_cast_id()
			var cast_size: int = targets.size()
			var flame_delay: float = GameData.shot_hit_delay(tower.type)
			var flame_stagger: float = float(GameData.shot_fx(tower.type).get("stagger", 0.0))
			var aoe_i: int = 0
			for target in targets:
				_emit_shot(tower, target, cast_id, aoe_i, cast_size)
				_hit(target, damage, true, false, flame_delay + flame_stagger * float(mini(aoe_i, 3)))
				if eff.has("burn_dps"):
					_apply_poison(target, float(eff["burn_dps"]), float(eff.get("burn_time", 0.0)), 0.0, false, true, false)
					if bool(eff.get("burn_explode", false)):
						target.burn_explode = true
				aoe_i += 1
			continue

		# 連鎖閃電（不減傷；Lv3/Lv5 每跳遞增；Lv5 可重複彈跳；單體時剩餘連鎖併入同一擊）
		if def.has("chain") and int(def["chain"]) > 0:
			var chain_aa: bool = GameData.is_anti_air(tower.type)
			var chain_count: int = int(eff.get("chain", def["chain"]))
			var chain_gain: float = float(eff.get("chain_gain", 0.0))
			var single_gain: float = float(eff.get("chain_single_gain", 0.0))
			var chain_repeat: bool = bool(eff.get("chain_repeat", false))
			var hit_ids: Dictionary = {}
			var current: MonsterState = targets[0]
			var hop: int = 0
			# 先收集唯一目標嘅鏈（每次揀最近、未打過嘅目標）。
			var unique: Array = []
			while hop <= chain_count and current != null:
				unique.append(current)
				hit_ids[current.id] = true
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
			var tesla_cast: int = _new_cast_id()
			var tesla_hop_delay: float = GameData.shot_hit_delay(tower.type)
			if unique.size() <= 1 and single_gain > 0.0:
				# 單體目標：每個剩餘連鎖 +single_gain 傷害（併成一下）。
				var only_target: MonsterState = unique[0]
				var single_damage: float = damage * (1.0 + single_gain * float(chain_count))
				_emit_shot(tower, only_target, tesla_cast, 0, 1)
				_hit(only_target, single_damage, false, false, tesla_hop_delay)
				continue
			var seq: Array = unique.duplicate()
			if chain_repeat and unique.size() >= 2:
				var si: int = 0
				while seq.size() < chain_count + 1:
					seq.append(unique[si % unique.size()])
					si += 1
			var shot_total: int = 0
			for seq_m in seq:
				var seq_target: MonsterState = seq_m
				if seq_target.alive:
					shot_total += 1
			var emitted: int = 0
			for hi in range(seq.size()):
				var hop_target: MonsterState = seq[hi]
				if not hop_target.alive:
					continue
				_emit_shot(tower, hop_target, tesla_cast, emitted, shot_total)
				emitted += 1
				# 第 0 跳 = 100%；之後每跳 +chain_gain。
				var hop_damage: float = damage * (1.0 + chain_gain * float(hi))
				_hit(hop_target, hop_damage, false, false, tesla_hop_delay * float(hi + 1))
			continue

		var has_splash: bool = def.has("splash") and float(def["splash"]) > 0.0
		var ignore_armor: bool = bool(eff.get("ignore_armor", false))
		var focus_count: int = int(eff.get("targets", def.get("targets", 1)))
		var hit_targets: Array = targets.duplicate()
		if bool(eff.get("focus", false)) and hit_targets.size() < focus_count:
			while hit_targets.size() < focus_count:
				hit_targets.append(hit_targets[0])

		var splash_aa: bool = GameData.is_anti_air(tower.type)
		var volley_cast: int = _new_cast_id()
		var volley_size: int = hit_targets.size()
		var volley_delay: float = GameData.shot_hit_delay(tower.type)
		var volley_i: int = 0
		for target in hit_targets:
			if not target.alive:
				volley_i += 1
				continue
			var tx: float = target.x
			var ty: float = target.y
			_emit_shot(tower, target, volley_cast, volley_i, volley_size)
			volley_i += 1
			_hit(target, damage, has_splash, ignore_armor, volley_delay)

			if has_splash:
				var others: Array = state.monsters.duplicate()
				for other in others:
					if other == target or not other.alive or other.lane != tower.lane:
						continue
					if other.spawn_delay > 0.0:
						continue
					if _is_hidden(other):
						continue
					if GameData.is_flying(other.type) and not splash_aa:
						continue
					if _hypot(other.x - tx, other.y - ty) > float(def["splash"]):
						continue
					_hit(other, damage, true, false, volley_delay)
					if eff.has("slow_pct") and other.alive and not GameData.is_flying(other.type):
						_apply_slow(other, float(eff["slow_pct"]), float(eff.get("slow_time", 1.0)))

			# 砲塔 Lv3／Lv5：爆風減速（地面），Lv5 主目標破甲。
			if has_splash and eff.has("slow_pct"):
				if target.alive and not GameData.is_flying(target.type):
					_apply_slow(target, float(eff["slow_pct"]), float(eff.get("slow_time", 1.0)))
					if eff.has("shred_flat"):
						target.shred_until = max(target.shred_until, state.t + float(eff.get("shred_time", 2.0)))
						target.shred_flat = max(target.shred_flat, float(eff["shred_flat"]))

			# 冰塔減速（Lv5 減速效果 +20%，用 eff.slow_pct 覆蓋基礎值）
			var has_frost_slow: bool = def.has("slow")
			var frost_slow_pct: float = float(eff.get("slow_pct", float(def["slow"]["pct"]) if has_frost_slow else 0.0))
			if has_frost_slow and target.alive:
				_apply_slow(target, frost_slow_pct, float(def["slow"]["duration"]))

			# 冰塔 Lv3／Lv5：所有攻擊變成範圍 1 格（目標周圍敵人同樣受傷及減速）
			if has_frost_slow and eff.has("aoe_radius"):
				var frost_radius: float = float(eff["aoe_radius"])
				var frost_duration: float = float(def["slow"]["duration"])
				for other in state.monsters.duplicate():
					if other == target or not other.alive or other.lane != tower.lane or other.spawn_delay > 0.0:
						continue
					if _is_hidden(other):
						continue
					if _hypot(other.x - tx, other.y - ty) > frost_radius:
						continue
					_hit(other, damage, true, false, volley_delay)
					if other.alive:
						_apply_slow(other, frost_slow_pct, frost_duration)

			# 哨塔／狙擊 Lv5 標記（Lv5 哨塔擴散到目標周圍）
			if eff.has("mark_time"):
				_apply_mark(target, float(eff["mark_time"]), float(eff.get("mark_vuln", 0.0)))
				if eff.has("mark_radius"):
					var mark_radius: float = float(eff["mark_radius"])
					for other in state.monsters.duplicate():
						if other == target or not other.alive or other.lane != tower.lane or other.spawn_delay > 0.0:
							continue
						if _hypot(other.x - tx, other.y - ty) <= mark_radius:
							_apply_mark(other, float(eff["mark_time"]), float(eff.get("mark_vuln", 0.0)))

			# 毒塔本體中毒（Lv3 累毒可無限疊加；Lv5 毒王死亡傳播）
			if def.has("poison") and target.alive:
				var pdps: float = float(def["poison"]["dps"]) * float(GameData.tower_level_mod(tower.level)["damage"])
				_apply_poison(target, pdps, float(def["poison"]["duration"]), float(eff.get("poison_armor_shred", 0.0)),
					bool(eff.get("poison_stack", false)), false, bool(eff.get("poison_spread", false)))


func _new_cast_id() -> int:
	var id: int = _cast_seq
	_cast_seq += 1
	return id


## 發射 shot 事件。額外欄位（cast_id／order／cast_size／target_id／target_r／
## target_flying）純粹畀 UI 分組同追蹤，唔影響模擬結果。
func _emit_shot(tower: TowerState, target: MonsterState, cast_id: int = -1, order: int = 0, cast_size: int = 1) -> void:
	_emit({
		"event": "shot", "tower_id": tower.id, "tower_owner": tower.owner, "lane": tower.lane,
		"tower_type": tower.type, "col": tower.col, "row": tower.row,
		"x": target.x, "y": target.y,
		"cast_id": cast_id, "order": order, "cast_size": cast_size,
		"target_id": target.id,
		"target_r": float(GameData.MONSTER_RADIUS.get(target.type, 12.0)),
		"target_flying": GameData.is_flying(target.type),
		"target_type": target.type, "target_owner": target.owner,
		"hidden": is_hidden_monster(target),
	})


## 瞄準目標（純查詢；畀 battle_view 炮管指向跟 sim targeting 規則）。
func aim_target(tower: TowerState):
	if tower == null or not GameData.TOWERS.has(tower.type):
		return null
	var lane_owner: PlayerState = _player_by_index(tower.lane)
	if lane_owner == null or not lane_owner.alive:
		return null
	var targets: Array = _pick_targets(tower, tower_range(tower))
	if targets.is_empty():
		return null
	return targets[0]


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
	if state.t >= match_end_time() - 1e-6:
		_finish_match("time")


# ---------------------------------------------------------------------------
# 網絡：快照／事件過濾（Slice 1 權威伺服器）
# ---------------------------------------------------------------------------

## 事件對 viewer 可唔可見（規則見 docs/online-architecture.md §5.6）。
## server 會為每個已連線人類 viewer 呼叫一次；未知事件一律唔送。
func events_for(viewer_id: String, events: Array) -> Array:
	var out: Array = []
	for ev in events:
		if not (ev is Dictionary):
			continue
		if _event_visible_to(ev, viewer_id):
			out.append(ev)
	return out


func _event_visible_to(ev: Dictionary, viewer_id: String) -> bool:
	if viewer_id == "":
		return true
	var kind: String = str(ev.get("event", ""))
	match kind:
		"incomeFast":
			return true
		"income", "monsterUpgraded":
			return str(ev.get("player", "")) == viewer_id
		"baseWave", "eliminated", "matchEnd", "towersCleared", "summoned", \
				"towerBuilt", "towerUpgraded", "towerDestroyed":
			return true
		"leak", "leakEnd":
			var victim: String = str(ev.get("victim", ""))
			return _event_monster_visible(int(ev.get("monster_id", -1)), viewer_id,
					bool(ev.get("hidden", false)), str(ev.get("owner", "")), [victim])
		"teleport", "breath", "explode":
			return _event_monster_visible(int(ev.get("monster_id", -1)), viewer_id,
					bool(ev.get("hidden", false)), str(ev.get("owner", "")), [])
		"shot":
			if str(ev.get("tower_owner", "")) == viewer_id:
				return true
			return _event_monster_visible(int(ev.get("target_id", -1)), viewer_id,
					bool(ev.get("hidden", false)), str(ev.get("target_owner", "")), [])
		"kill":
			var defender: String = str(ev.get("defender", ""))
			return _event_monster_visible(int(ev.get("monster_id", -1)), viewer_id,
					bool(ev.get("hidden", false)), str(ev.get("owner", "")), [defender])
		_:
			return false


## 產生俾 viewer_id 睇嘅快照（Dictionary；由 SnapshotCodec 編碼）。
## 規則：所有塔公開；怪獸只包 viewer 見到嘅；金／收入／怪獸等級／牌組／星級／
## 天賦只包自己；永唔包 seed／rng／incoming／AI 難度／對手牌組。
func _snapshot_poison_stacks(monster: MonsterState) -> Array:
	var out: Array = []
	for st in monster.poison_stacks:
		if not (st is Dictionary):
			continue
		out.append(_poison_entry(
			float(st.get("dps", 0.0)), float(st.get("until", 0.0)), float(st.get("shred", 0.0)),
			bool(st.get("burn", false)), bool(st.get("spread", false)), bool(st.get("merge", false))))
	return out


func snapshot_for(viewer_id: String) -> Dictionary:
	var players_out: Array = []
	for p in state.players:
		var is_self: bool = p.id == viewer_id
		var row: Dictionary = {
			"id": p.id, "index": p.index, "is_ai": p.is_ai,
			"hp": p.hp, "alive": p.alive,
			"killed_bounty": p.killed_bounty, "eliminated_at": p.eliminated_at,
			"aggression": 1.0 if not is_self else p.aggression,
		}
		if is_self:
			row["gold"] = p.gold
			row["income"] = p.income
			row["monster_levels"] = p.monster_levels.duplicate(true)
			row["tower_cards"] = p.tower_cards.duplicate()
			row["monster_cards"] = p.monster_cards.duplicate()
			row["tower_stars"] = p.tower_stars.duplicate(true)
			row["monster_stars"] = p.monster_stars.duplicate(true)
			row["talent_mods"] = p.talent_mods.duplicate(true)
		players_out.append(row)

	var towers_out: Array = []
	for tw in state.towers:
		towers_out.append({
			"id": tw.id, "type": tw.type, "level": tw.level, "owner": tw.owner,
			"lane": tw.lane, "col": tw.col, "row": tw.row,
			"hp": tw.hp, "max_hp": tw.max_hp, "cooldown": tw.cooldown, "shots": tw.shots,
		})

	var monsters_out: Array = []
	for m in state.monsters:
		if not m.alive:
			continue
		if not is_visible_to(m, viewer_id):
			continue
		var row: Dictionary = {"id": m.id, "type": m.type, "owner": m.owner, "lane": m.lane,
			"x": m.x, "y": m.y, "hp": m.hp, "max_hp": m.max_hp, "level": m.level, "star": m.star,
			"slow_until": m.slow_until, "slow_pct": m.slow_pct, "revealed": m.revealed,
			"bounty_scale": m.bounty_scale, "attack_cooldown": m.attack_cooldown,
			"target_tower_id": m.target_tower_id, "alive": true,
			"shield": m.shield, "max_shield": m.max_shield,
			"shield_cooldown": m.shield_cooldown, "heal_cooldown": m.heal_cooldown,
			"poison_until": m.poison_until, "poison_dps": m.poison_dps,
			"poison_stacks": _snapshot_poison_stacks(m),
			"spawn_delay": m.spawn_delay, "armor_bonus": m.armor_bonus,
			"speed_mult": m.speed_mult, "leak_bonus": m.leak_bonus,
			"stun_until": m.stun_until, "marked_until": m.marked_until,
			"marked_vuln": m.marked_vuln, "shred_until": m.shred_until,
			"shred_flat": m.shred_flat, "poison_armor_shred": m.poison_armor_shred,
			"burn_explode": m.burn_explode, "last_stand_used": m.last_stand_used,
			"revive_used": m.revive_used, "invuln_until": m.invuln_until,
			"ability_used": m.ability_used, "breath_cd": m.breath_cd,
			"hidden_prev": m.hidden_prev, "hit_until": m.hit_until,
		}
		monsters_out.append(row)

	var rank_out: Array = []
	for e in state.rank:
		rank_out.append({
			"player": str(e.get("player", "")), "index": int(e.get("index", 0)),
			"rank": int(e.get("rank", 0)), "hp": int(e.get("hp", 0)),
			"alive": bool(e.get("alive", false)),
			"eliminated_at": float(e.get("eliminated_at", -1.0)),
			"killed_bounty": int(e.get("killed_bounty", 0)),
		})

	return {
		"v": 3,
		"viewer": viewer_id,
		"tick": step_count,
		"income_tick": state.tick,
		"t": state.t,
		"next_income_at": state.next_income_at,
		"next_base_wave_at": state.next_base_wave_at,
		"fast_income": state.fast_income,
		"status": state.status,
		"time_limit": state.time_limit,
		"overtime": state.overtime,
		"winner": str(state.winner) if state.winner != null else "",
		"end_reason": state.end_reason,
		"ended_at": state.ended_at,
		"rank": rank_out,
		"players": players_out,
		"towers": towers_out,
		"monsters": monsters_out,
	}


## 將快照還原成 client 用嘅唯讀狀態（唔會 step／跑 AI；純粹畀 UI／預測查詢）。
## 會重建所有 lane 嘅 blocked 同距離場（由 towers 推導）。
func apply_snapshot(snap: Dictionary) -> void:
	if snap == null or not (snap is Dictionary):
		return
	var new_state := MatchState.new()
	new_state.t = float(snap.get("t", 0.0))
	new_state.tick = int(snap.get("income_tick", 0))
	new_state.next_income_at = float(snap.get("next_income_at", 0.0))
	new_state.next_base_wave_at = float(snap.get("next_base_wave_at", 0.0))
	new_state.fast_income = bool(snap.get("fast_income", false))
	new_state.status = str(snap.get("status", "running"))
	new_state.time_limit = float(snap.get("time_limit", GameData.MATCH_TIME_LIMIT))
	if new_state.time_limit <= 0.0:
		new_state.time_limit = float(GameData.MATCH_TIME_LIMIT)
	new_state.overtime = float(snap.get("overtime", GameData.OVERTIME_DURATION))
	if not is_finite(new_state.overtime) or new_state.overtime < 0.0:
		new_state.overtime = float(GameData.OVERTIME_DURATION)
	var winner_s: String = str(snap.get("winner", ""))
	new_state.winner = winner_s if winner_s != "" else null
	new_state.end_reason = str(snap.get("end_reason", ""))
	new_state.ended_at = float(snap.get("ended_at", 0.0))
	new_state.rank = []
	for e in snap.get("rank", []):
		if e is Dictionary:
			new_state.rank.append({
				"player": str(e.get("player", "")), "index": int(e.get("index", 0)),
				"rank": int(e.get("rank", 0)), "hp": int(e.get("hp", 0)),
				"alive": bool(e.get("alive", false)),
				"eliminated_at": float(e.get("eliminated_at", -1.0)),
				"killed_bounty": int(e.get("killed_bounty", 0)),
				"is_ai": false, "difficulty": "",
			})

	var players: Array = []
	for prow in snap.get("players", []):
		if not (prow is Dictionary):
			continue
		var p := PlayerState.new()
		p.id = str(prow.get("id", ""))
		p.index = int(prow.get("index", players.size()))
		p.is_ai = bool(prow.get("is_ai", false))
		p.difficulty = ""
		p.aggression = float(prow.get("aggression", 1.0))
		p.hp = float(prow.get("hp", 0.0))
		p.alive = bool(prow.get("alive", false))
		p.killed_bounty = int(prow.get("killed_bounty", 0))
		p.eliminated_at = float(prow.get("eliminated_at", -1.0))
		p.gold = int(prow.get("gold", 0))
		p.income = int(prow.get("income", 0))
		var ml = prow.get("monster_levels", {})
		p.monster_levels = ml.duplicate(true) if ml is Dictionary else {}
		var tc = prow.get("tower_cards", [])
		p.tower_cards = tc.duplicate() if tc is Array else []
		var mc = prow.get("monster_cards", [])
		p.monster_cards = mc.duplicate() if mc is Array else []
		var ts = prow.get("tower_stars", {})
		p.tower_stars = ts.duplicate(true) if ts is Dictionary else {}
		var ms = prow.get("monster_stars", {})
		p.monster_stars = ms.duplicate(true) if ms is Dictionary else {}
		var tm = prow.get("talent_mods", {})
		p.talent_mods = tm.duplicate(true) if tm is Dictionary else {}
		players.append(p)
	new_state.players = players
	# 補齊 4 個座位（萬一快照唔完整）。
	while new_state.players.size() < GameData.FACTIONS.size():
		var idx: int = new_state.players.size()
		var p2 := PlayerState.new()
		p2.id = str(GameData.FACTIONS[idx]["id"])
		p2.index = idx
		p2.alive = false
		new_state.players.append(p2)

	new_state.towers = []
	for trow in snap.get("towers", []):
		if not (trow is Dictionary):
			continue
		var tw := TowerState.new()
		tw.id = int(trow.get("id", 0))
		tw.type = str(trow.get("type", ""))
		tw.level = int(trow.get("level", 1))
		tw.owner = str(trow.get("owner", ""))
		tw.lane = int(trow.get("lane", 0))
		tw.col = int(trow.get("col", 0))
		tw.row = int(trow.get("row", 0))
		tw.hp = float(trow.get("hp", 0.0))
		tw.max_hp = float(trow.get("max_hp", 0.0))
		tw.cooldown = float(trow.get("cooldown", 0.0))
		tw.shots = int(trow.get("shots", 0))
		new_state.towers.append(tw)

	new_state.monsters = []
	for mrow in snap.get("monsters", []):
		if not (mrow is Dictionary):
			continue
		var m := MonsterState.new()
		m.id = int(mrow.get("id", 0))
		m.type = str(mrow.get("type", ""))
		m.owner = str(mrow.get("owner", ""))
		m.lane = int(mrow.get("lane", 0))
		m.x = float(mrow.get("x", 0.0))
		m.y = float(mrow.get("y", 0.0))
		m.hp = float(mrow.get("hp", 0.0))
		m.max_hp = float(mrow.get("max_hp", 0.0))
		m.level = int(mrow.get("level", 1))
		m.star = int(mrow.get("star", 1))
		m.slow_until = float(mrow.get("slow_until", 0.0))
		m.slow_pct = float(mrow.get("slow_pct", 0.0))
		m.revealed = bool(mrow.get("revealed", true))
		m.bounty_scale = float(mrow.get("bounty_scale", 1.0))
		m.attack_cooldown = float(mrow.get("attack_cooldown", 0.0))
		m.target_tower_id = int(mrow.get("target_tower_id", -1))
		m.alive = bool(mrow.get("alive", true))
		m.shield = float(mrow.get("shield", 0.0))
		m.max_shield = float(mrow.get("max_shield", 0.0))
		m.shield_cooldown = float(mrow.get("shield_cooldown", 0.0))
		m.heal_cooldown = float(mrow.get("heal_cooldown", 0.0))
		m.poison_until = float(mrow.get("poison_until", 0.0))
		m.poison_dps = float(mrow.get("poison_dps", 0.0))
		m.poison_stacks = []
		var stk_raw = mrow.get("poison_stacks", [])
		if stk_raw is Array:
			for st_row in stk_raw:
				if not (st_row is Dictionary):
					continue
				m.poison_stacks.append(_poison_entry(
					float(st_row.get("dps", 0.0)), float(st_row.get("until", 0.0)), float(st_row.get("shred", 0.0)),
					bool(st_row.get("burn", false)), bool(st_row.get("spread", false)), bool(st_row.get("merge", false))))
		m.spawn_delay = float(mrow.get("spawn_delay", 0.0))
		m.armor_bonus = int(mrow.get("armor_bonus", 0))
		m.speed_mult = float(mrow.get("speed_mult", 1.0))
		m.leak_bonus = int(mrow.get("leak_bonus", 0))
		m.stun_until = float(mrow.get("stun_until", 0.0))
		m.marked_until = float(mrow.get("marked_until", 0.0))
		m.marked_vuln = float(mrow.get("marked_vuln", 0.0))
		m.shred_until = float(mrow.get("shred_until", 0.0))
		m.shred_flat = float(mrow.get("shred_flat", 0.0))
		m.poison_armor_shred = float(mrow.get("poison_armor_shred", 0.0))
		m.burn_explode = bool(mrow.get("burn_explode", false))
		if m.poison_stacks.is_empty() and new_state.t < m.poison_until and m.poison_dps > 0.0:
			# 舊 snapshot（冇 poison_stacks）→ 遷移成單層合併毒。
			m.poison_stacks.append(_poison_entry(
				m.poison_dps, m.poison_until, m.poison_armor_shred, m.burn_explode, false, true))
		_sync_poison(m, new_state.t)
		m.last_stand_used = bool(mrow.get("last_stand_used", false))
		m.revive_used = bool(mrow.get("revive_used", false))
		m.invuln_until = float(mrow.get("invuln_until", 0.0))
		m.ability_used = bool(mrow.get("ability_used", false))
		m.breath_cd = float(mrow.get("breath_cd", 0.0))
		m.hidden_prev = bool(mrow.get("hidden_prev", false))
		m.hit_until = float(mrow.get("hit_until", 0.0))
		new_state.monsters.append(m)

	new_state.incoming = [0, 0, 0, 0]
	var lanes: Array = []
	for index in range(GameData.FACTIONS.size()):
		var lane := LaneState.new()
		lane.index = index
		lane.owner = str(GameData.FACTIONS[index]["id"])
		lane.blocked = PackedByteArray()
		lane.blocked.resize(GameData.CELL_COUNT)
		lane.dist = PackedInt32Array()
		lane.dist.resize(GameData.CELL_COUNT)
		lane.dirty = true
		lanes.append(lane)
	new_state.lanes = lanes
	for tw in new_state.towers:
		if tw.lane >= 0 and tw.lane < lanes.size():
			_set_block(lanes[tw.lane], tw.col, tw.row, true)
	for lane in lanes:
		_recompute_lane(lane)

	state = new_state
	step_count = int(snap.get("tick", step_count))
	_aura_sources.clear()
	_refresh_aura_sources()
