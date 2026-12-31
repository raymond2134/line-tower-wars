class_name GameAI
extends RefCounted
## line-td AI（game/ai/ai.ts 嘅 GDScript 版）。
## 純決策：只讀 match.state，唔用隨機；回傳一批 action 由呼叫方逐個 apply_action()。
## 座位難度：藍 normal、綠 hard、橙 easy（見 GameData.AI_PLAN）。


static func decide(match: Simulation, player_id: String, difficulty: String) -> Array:
	var state: Simulation.MatchState = match.state
	var player: Simulation.PlayerState = null
	for p in state.players:
		if p.id == player_id:
			player = p
			break
	if player == null or not player.alive or state.status != "running":
		return []
	# 加時（正規時間完結後）所有操作都停：AI 唔起塔、唔升級、唔拆塔、唔派怪、唔升怪。
	if state.t >= float(state.time_limit) - 1e-6:
		return []
	var lane: Simulation.LaneState = state.lanes[player.index]
	if lane == null:
		return []

	var actions: Array = []
	var ctx: Dictionary = {"budget": 0, "spent": 0, "used": {}, "difficulty": difficulty, "plan_ready": false}
	for tower in state.towers:
		if tower.owner == player_id:
			ctx["used"][tower.col * 100 + tower.row] = true

	var mine: Array = []
	for tower in state.towers:
		if tower.owner == player_id:
			mine.append(tower)

	var aggression: float = player.aggression
	var early_phase: bool = state.t < 75.0
	var base_defense: float = 0.45 if difficulty == "easy" else 0.5
	var tower_share: float = 0.85 if early_phase else min(0.9, max(0.2, base_defense * (1.3 - aggression * 0.5)))
	ctx["budget"] = int(floor(float(player.gold) * tower_share))

	var primary: Array = GameData.template_for(difficulty)
	var fallback: Array = GameData.comb_teeth_cells()

	var tower_deck: Array = player.tower_cards
	var attacking_deck: Array = []
	for id in tower_deck:
		if float(GameData.TOWERS[id]["damage"]) > 0.0:
			attacking_deck.append(id)
	var build_pool: Array = attacking_deck if attacking_deck.size() > 0 else tower_deck

	var has_watcher: bool = false
	for tower in mine:
		if tower.type == "watcher":
			has_watcher = true
			break
	var sees_invisible: bool = false
	for monster in state.monsters:
		if monster.lane != player.index:
			continue
		var traits: Array = GameData.MONSTERS[monster.type]["traits"]
		if traits.has("invisible"):
			sees_invisible = true
			break

	if difficulty != "easy" and not has_watcher and tower_deck.has("watcher") \
			and (sees_invisible or state.tick >= 2) \
			and int(ctx["budget"]) >= int(GameData.TOWERS["watcher"]["cost"]):
		_try_build(match, lane, player_id, actions, ctx, primary, fallback, "watcher")

	var min_towers: int = 3 if difficulty == "easy" else (5 if difficulty == "normal" else 6)
	var defending: bool = mine.size() < min_towers

	var target_towers: int = target_towers_for(difficulty, state.t)
	var built: int = mine.size() + actions.size()
	var planned_levels: Dictionary = {}
	ctx["levels"] = planned_levels
	var guard: int = 0
	while built < target_towers and guard < 40:
		guard += 1
		var tower_type = null
		if build_pool.size() > 0:
			tower_type = build_pool[built % build_pool.size()]
		# 塔唔夠數（defending）時優先起塔；夠數之後同起新塔比較性價比，
		# 升級更抵就升級（tall 同 wide 兩條路都行得通）。
		if difficulty != "easy" and not defending:
			var up: Dictionary = best_upgrade(player, mine, planned_levels, int(ctx["budget"]), "" if tower_type == null else str(tower_type))
			if not up.is_empty():
				var up_cost: int = int(up["cost"])
				actions.append({"kind": "upgrade", "tower_id": int(up["tower_id"])})
				planned_levels[int(up["tower_id"])] = int(up["level"]) + 1
				ctx["budget"] = int(ctx["budget"]) - up_cost
				ctx["spent"] = int(ctx["spent"]) + up_cost
				continue
		if tower_type != null and _try_build(match, lane, player_id, actions, ctx, primary, fallback, str(tower_type)):
			built += 1
			continue
		var built_fallback: bool = false
		var cheap_list: Array = build_pool.duplicate()
		Simulation._insertion_sort(cheap_list, func(a, b):
			return int(GameData.TOWERS[a]["cost"]) < int(GameData.TOWERS[b]["cost"])
		)
		for cheap in cheap_list:
			if _try_build(match, lane, player_id, actions, ctx, primary, fallback, str(cheap)):
				built += 1
				built_fallback = true
				break
		if built_fallback:
			continue
		break

	var spent_build: int = int(ctx["spent"])
	## 實際仲剩幾多金（扣埋今次已排隊嘅起塔費），所有升級／招怪都要用佢做上限，
	## 避免排咗一個 apply_action 會失敗嘅 action。
	var remaining_gold: int = player.gold - spent_build
	var tick_left: float = state.next_income_at - state.t
	var burst_window: float = 2.5 if state.fast_income else 4.0
	var burst: bool = true if difficulty == "easy" else tick_left <= burst_window
	var call_cap: int = 4 if difficulty == "easy" else (10 if difficulty == "normal" else 25)
	var summon_share: float = min(0.7, max(0.25, (0.35 if difficulty == "easy" else 0.5) + (aggression - 1.0) * 0.4))

	var summon_unlocked: bool = state.t >= float(GameData.SUMMON_LOCK) - 1e-6

	if burst and not defending and summon_unlocked:
		var fallback_lane: int = match.target_lane_index(player_id)
		var fallback_player: Simulation.PlayerState = null
		if fallback_lane >= 0 and fallback_lane < state.players.size():
			fallback_player = state.players[fallback_lane]
		var fallback_id: String = fallback_player.id if fallback_player != null else ""
		var target_id: String = ""
		if difficulty == "hard":
			target_id = weakest_target(state.players, player_id, fallback_id)
		var target_player: Simulation.PlayerState = null
		if target_id != "":
			for p in state.players:
				if p.id == target_id:
					target_player = p
					break
		var gold: int = int(floor(float(remaining_gold) * summon_share))
		var summon_spent: int = 0
		var count: int = 0
		while count < call_cap:
			count += 1
			var ctx_pick: Dictionary = {"target": target_player, "state": state}
			var monster_type: String = pick_monster(difficulty, player.monster_cards, gold, state.tick + count, ctx_pick)
			if monster_type == "":
				break
			var action: Dictionary = {"kind": "summon", "monster_type": monster_type}
			if target_id != "":
				action["target"] = target_id
			actions.append(action)
			var summon_cost: int = GameData.monster_total_cost(monster_type)
			gold -= summon_cost
			summon_spent += summon_cost
		remaining_gold -= summon_spent

	if difficulty != "easy" and not defending and remaining_gold > 80:
		if player.monster_cards.size() > 0:
			var monster_type: String = str(player.monster_cards[0])
			var level: int = int(player.monster_levels.get(monster_type, 1))
			var max_level: int = GameData.player_max_level(player, "monster", monster_type)
			var cost: int = GameData.monster_upgrade_cost(monster_type, level + 1) if level < max_level else -1
			if cost >= 0 and cost <= 120 and cost <= remaining_gold:
				actions.append({"kind": "upgradeMonster", "monster_type": monster_type})
				remaining_gold -= cost

	if difficulty != "easy" and not defending and remaining_gold > 120:
		# 起塔 loop 冇行（已去到目標塔數）時，用剩金比較「升級定起下一座新塔」。
		var next_type: String = ""
		if build_pool.size() > 0:
			next_type = str(build_pool[built % build_pool.size()])
		var up: Dictionary = best_upgrade(player, mine, planned_levels, remaining_gold, next_type)
		if not up.is_empty():
			actions.append({"kind": "upgrade", "tower_id": int(up["tower_id"])})
			remaining_gold -= int(up["cost"])

	return actions


## 下一個「解鎖點」等級：Lv3（特殊效果）／max_level（3–4★ 係 3／4，5★ 係 5）。
static func upgrade_breakpoint(level: int, max_level: int) -> int:
	if level >= max_level:
		return 0
	if level < 3:
		return mini(3, max_level)
	return max_level


## 估算一座塔喺指定等級嘅進攻價值（畀 AI 比較升級性價比；只用 GameData 數值，唔用隨機）。
## 近似的有效輸出 = 傷害 ÷ 間隔 × 命中數 × 射程倍率（射程以 3 格為 1.0），另加毒／燃燒。
## 支援塔（冇直接輸出）回傳 0，唔會成為升級候選。
static func tower_power(owner, type: String, level: int) -> float:
	var def: Dictionary = GameData.TOWERS.get(type, {})
	if def.is_empty():
		return 0.0
	var base_dmg: float = float(def.get("damage", 0.0))
	if base_dmg <= 0.0:
		return 0.0
	var eff: Dictionary = GameData.level_effect(type, level)
	var range_mult: float = GameData.tower_range_of(type, level) / 3.0
	var power: float = float(GameData.tower_max_hp_of(owner, type, level)) * 0.01
	var dmg: float = GameData.tower_damage_of(owner, type, level)
	var interval: float = float(eff.get("interval", def.get("interval", 1.0))) * float(eff.get("interval_mult", 1.0))
	interval = maxf(0.05, interval)
	var hits: float = 1.0
	var targets: int = int(eff.get("targets", def.get("targets", 1)))
	if targets > 1:
		hits = float(targets)
	elif def.has("splash") and float(def.get("splash", 0.0)) > 0.0:
		hits = 1.0 + 0.5 * float(def["splash"])
	elif bool(def.get("aoe", false)):
		hits = 3.0
	elif def.has("chain") and int(def.get("chain", 0)) > 0:
		var chain_count: int = int(eff.get("chain", def["chain"]))
		var chain_gain: float = float(eff.get("chain_gain", 0.0))
		hits = 1.0 + float(chain_count) + chain_gain * float(chain_count) * float(chain_count + 1) * 0.5
	if float(eff.get("aoe_radius", 0.0)) > 0.0:
		hits = maxf(hits, 2.5)
	power += dmg / interval * hits * range_mult
	if def.has("poison"):
		var pdps: float = float(def["poison"]["dps"]) * float(GameData.tower_level_mod(level)["damage"])
		var stacks: float = 1.0
		if bool(eff.get("poison_stack", false)):
			stacks = maxf(1.0, float(def["poison"]["duration"]) / interval)
		power += pdps * stacks * range_mult
	if eff.has("burn_dps"):
		power += float(eff["burn_dps"]) * range_mult
	return power


static func _ai_build_cost(player, tower_type: String) -> int:
	var def: Dictionary = GameData.TOWERS.get(tower_type, {})
	if def.is_empty():
		return 0
	var tm: Dictionary = player.talent_mods if player != null and player.talent_mods is Dictionary else {}
	return max(1, int(round(float(def["cost"]) * float(tm.get("tower_build_mult", 1.0)) * (float(tm.get("vault_cost_mult", 1.0)) if tower_type == "vault" else 1.0))))


static func _ai_upgrade_cost(player, tower_type: String, target_level: int) -> int:
	var def: Dictionary = GameData.TOWERS.get(tower_type, {})
	if def.is_empty():
		return -1
	var raw: int = GameData.tower_upgrade_cost(def, target_level)
	if raw < 0:
		return -1
	var tm: Dictionary = player.talent_mods if player != null and player.talent_mods is Dictionary else {}
	return max(1, int(round(float(raw) * float(tm.get("tower_upgrade_mult", 1.0)) * (float(tm.get("vault_cost_mult", 1.0)) if tower_type == "vault" else 1.0))))


## 喺 mine 入面揀最抵嘅塔升級（每次只排一步）。
## 性價比 = 升到下一個解鎖點（Lv3／max_level）嘅價值增幅 ÷ 累計升級費；
## 要唔差過「起下一座新塔（next_tower_type）嘅價值 ÷ 造價」先會揀，等 tall／wide 都有得揀。
## planned_levels：tower_id → 今次 decide 已計劃升到嘅等級（避免重複排同一級）。
static func best_upgrade(player, mine: Array, planned_levels: Dictionary, gold: int, next_tower_type: String) -> Dictionary:
	var new_eff: float = 0.0
	if next_tower_type != "" and GameData.TOWERS.has(next_tower_type):
		var new_cost: int = _ai_build_cost(player, next_tower_type)
		if new_cost > 0:
			new_eff = tower_power(player, next_tower_type, 1) / float(new_cost)
	var best: Dictionary = {}
	for tower in mine:
		var type: String = str(tower.type)
		if not GameData.TOWERS.has(type):
			continue
		var level: int = int(planned_levels.get(tower.id, tower.level))
		var max_level: int = GameData.player_max_level(player, "tower", type)
		if level >= max_level:
			continue
		var goal: int = upgrade_breakpoint(level, max_level)
		if goal <= level:
			continue
		var first_cost: int = _ai_upgrade_cost(player, type, level + 1)
		if first_cost < 0 or first_cost > gold:
			continue
		var total_cost: int = 0
		var ok_cost: bool = true
		for l in range(level + 1, goal + 1):
			var step: int = _ai_upgrade_cost(player, type, l)
			if step < 0:
				ok_cost = false
				break
			total_cost += step
		if not ok_cost or total_cost <= 0:
			continue
		var gain: float = tower_power(player, type, goal) - tower_power(player, type, level)
		if gain <= 0.0:
			continue
		var eff: float = gain / float(total_cost)
		if eff + 1e-9 < new_eff:
			continue
		if best.is_empty() or eff > float(best["eff"]) + 1e-12:
			best = {"tower_id": tower.id, "tower_type": type, "level": level, "goal": goal, "cost": first_cost, "eff": eff}
	return best


static func target_towers_for(difficulty: String, elapsed: float) -> int:
	if difficulty == "easy":
		return 4
	if difficulty == "normal":
		return min(14, 5 + int(floor(elapsed / 60.0)))
	return min(20, 7 + int(floor(elapsed / 45.0)))


## 每個難度可用嘅怪獸級別；easy 偶爾（每 8 次）放行一隻銀。
static func allowed_tiers(difficulty: String, tick: int) -> Array:
	if difficulty == "easy":
		var tiers: Array = ["wood", "bronze"]
		if tick % 8 == 0:
			tiers.append("silver")
		return tiers
	if difficulty == "normal":
		return ["wood", "bronze", "silver", "gold"]
	return ["wood", "bronze", "silver", "gold", "diamond"]


static func target_tower_count(state: Simulation.MatchState, target: Simulation.PlayerState) -> int:
	var n: int = 0
	for tower in state.towers:
		if tower.lane == target.index:
			n += 1
	return n


static func target_anti_air_count(state: Simulation.MatchState, target: Simulation.PlayerState) -> int:
	var n: int = 0
	for tower in state.towers:
		if tower.lane == target.index and GameData.is_anti_air(tower.type):
			n += 1
	return n


static func _first_with_trait(sorted: Array, trait_id: String) -> String:
	for type_id in sorted:
		if (GameData.MONSTERS[type_id]["traits"] as Array).has(trait_id):
			return str(type_id)
	return ""


## 目標賽道有幾多座範圍／多目標塔（砲塔濺射、火焰脈衝、電塔連鎖、雙管塔）。
static func target_aoe_count(state: Simulation.MatchState, target: Simulation.PlayerState) -> int:
	var n: int = 0
	for tower in state.towers:
		if tower.lane != target.index:
			continue
		var def: Dictionary = GameData.TOWERS.get(tower.type, {})
		if def.has("splash") or bool(def.get("aoe", false)) or int(def.get("targets", 1)) > 1 \
				or int(def.get("chain", 0)) > 0:
			n += 1
	return n


## 困難 AI 針對目標防線：少對空 → 出飛行；多塔 → 出拆塔；多單體 → 出蟲群／分裂。
static func _hard_counter_pick(sorted: Array, target: Simulation.PlayerState, state: Simulation.MatchState, tick: int) -> String:
	if target == null:
		return ""
	if tick % 2 == 0 and target_anti_air_count(state, target) == 0:
		var flyer: String = _first_with_trait(sorted, "flying")
		if flyer != "":
			return flyer
	if tick % 2 == 1 and target_tower_count(state, target) >= 6:
		var breaker: String = _first_with_trait(sorted, "siege")
		if breaker != "":
			return breaker
	if tick % 3 == 2:
		var towers: int = target_tower_count(state, target)
		if towers >= 4 and target_aoe_count(state, target) * 2 <= towers:
			for type_id in ["swarm", "splitter"]:
				if sorted.has(type_id):
					return str(type_id)
	return ""


static func pick_monster(difficulty: String, deck: Array, gold: int, tick: int, ctx: Dictionary = {}) -> String:
	var tiers: Array = allowed_tiers(difficulty, tick)
	var affordable: Array = []
	for type in deck:
		if not GameData.MONSTERS.has(type):
			continue
		if not tiers.has(GameData.monster_tier(type)):
			continue
		if GameData.monster_total_cost(type) <= gold:
			affordable.append(type)
	if affordable.is_empty():
		return ""
	var sorted: Array = affordable.duplicate()
	Simulation._insertion_sort(sorted, func(a, b):
		var ca: int = GameData.monster_total_cost(a)
		var cb: int = GameData.monster_total_cost(b)
		if ca != cb:
			return ca < cb
		return str(a) < str(b)
	)
	if difficulty == "easy":
		return str(sorted[0])
	if difficulty == "normal":
		return str(sorted[min(sorted.size() - 1, tick % sorted.size())])
	var special_target = ctx.get("target", null)
	var special_state = ctx.get("state", null)
	if special_target != null and special_state != null:
		var counter: String = _hard_counter_pick(sorted, special_target, special_state, tick)
		if counter != "":
			return counter
	return str(sorted[min(sorted.size() - 1, (tick + 1) % sorted.size())])


static func weakest_target(players: Array, self_id: String, fallback: String) -> String:
	var min_hp: float = INF
	for player in players:
		if player.id == self_id or not player.alive:
			continue
		if player.hp < min_hp:
			min_hp = player.hp
	if min_hp == INF:
		return ""
	var tied: Array = []
	for player in players:
		if player.alive and player.id != self_id and player.hp == min_hp:
			tied.append(player)
	if tied.size() == 1:
		return tied[0].id
	for player in tied:
		if player.id == fallback:
			return(player.id)
	return tied[0].id


static func _take_cell(match: Simulation, lane: Simulation.LaneState, player_id: String, used: Dictionary, primary: Array, fallback: Array):
	for list in [primary, fallback]:
		for cell in list:
			var c: Vector2i = cell
			if used.has(c.x * 100 + c.y):
				continue
			var placement: Dictionary = match.can_place(lane, player_id, c.x, c.y)
			if not bool(placement.get("ok", false)):
				continue
			return c
	return null


static func _try_build(match: Simulation, lane: Simulation.LaneState, player_id: String, actions: Array, ctx: Dictionary, _primary: Array, _fallback: Array, tower_type: String) -> bool:
	var cost: int = int(GameData.TOWERS[tower_type]["cost"])
	if int(ctx["budget"]) < cost:
		return false
	_ensure_plan_state(match, lane, player_id, ctx)
	var cell = _best_cell(ctx, tower_type)
	if cell == null:
		return false
	var c: Vector2i = cell
	actions.append({"kind": "build", "tower_type": tower_type, "col": c.x, "row": c.y})
	ctx["used"][c.x * 100 + c.y] = true
	_plan_build(ctx, tower_type, c)
	ctx["budget"] = int(ctx["budget"]) - cost
	ctx["spent"] = int(ctx["spent"]) + cost
	return true


# ---------------------------------------------------------------------------
# 動態選位：貼近怪行走路線，同時用建塔干預路線（拉長／繞路）
# ---------------------------------------------------------------------------
static func _ensure_plan_state(match: Simulation, lane: Simulation.LaneState, player_id: String, ctx: Dictionary) -> void:
	if bool(ctx.get("plan_ready", false)):
		return
	var blocked: PackedByteArray = lane.blocked.duplicate()
	var dist: PackedInt32Array = _ai_distances(blocked)
	ctx["blocked"] = blocked
	ctx["dist"] = dist
	ctx["path"] = _ai_trace(dist)
	ctx["path_len"] = int(dist[GameData.grid_idx(GameData.ENTRY.x, GameData.ENTRY.y)])
	ctx["path_set"] = _path_set(ctx["path"])
	var towers: Array = []
	for tower in match.state.towers:
		if tower.owner == player_id:
			towers.append({"type": tower.type, "col": tower.col, "row": tower.row})
	ctx["towers"] = towers
	ctx["plan_ready"] = true


static func _plan_build(ctx: Dictionary, tower_type: String, c: Vector2i) -> void:
	var blocked: PackedByteArray = ctx["blocked"]
	var idx: int = GameData.grid_idx(c.x, c.y)
	blocked[idx] = 1
	ctx["blocked"] = blocked
	var dist: PackedInt32Array = _ai_distances(blocked)
	ctx["dist"] = dist
	var path: Array = _ai_trace(dist)
	ctx["path"] = path
	ctx["path_len"] = int(dist[GameData.grid_idx(GameData.ENTRY.x, GameData.ENTRY.y)])
	ctx["path_set"] = _path_set(path)
	var towers: Array = ctx["towers"]
	towers.append({"type": tower_type, "col": c.x, "row": c.y})
	ctx["towers"] = towers


static func _path_set(path: Array) -> Dictionary:
	var out: Dictionary = {}
	for cell in path:
		var c: Vector2i = cell
		out[GameData.grid_idx(c.x, c.y)] = true
	return out


static func _ai_distances(blocked: PackedByteArray, extra_blocked: int = -1) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(GameData.CELL_COUNT)
	out.fill(GameData.INF)
	var start: int = GameData.grid_idx(GameData.EXIT.x, GameData.EXIT.y)
	if blocked[start] == 1 or start == extra_blocked:
		return out
	out[start] = 0
	var queue := PackedInt32Array()
	queue.resize(GameData.CELL_COUNT)
	var head: int = 0
	var tail: int = 1
	queue[0] = start
	while head < tail:
		var cur: int = queue[head]
		head += 1
		var col: int = cur % GameData.COLS
		var row: int = (cur - col) / GameData.COLS
		var nd: int = out[cur] + 1
		if col > 0:
			var ni: int = cur - 1
			if ni != extra_blocked and blocked[ni] == 0 and nd < out[ni]:
				out[ni] = nd
				queue[tail] = ni
				tail += 1
		if col < GameData.COLS - 1:
			var ni: int = cur + 1
			if ni != extra_blocked and blocked[ni] == 0 and nd < out[ni]:
				out[ni] = nd
				queue[tail] = ni
				tail += 1
		if row > 0:
			var ni: int = cur - GameData.COLS
			if ni != extra_blocked and blocked[ni] == 0 and nd < out[ni]:
				out[ni] = nd
				queue[tail] = ni
				tail += 1
		if row < GameData.ROWS - 1:
			var ni: int = cur + GameData.COLS
			if ni != extra_blocked and blocked[ni] == 0 and nd < out[ni]:
				out[ni] = nd
				queue[tail] = ni
				tail += 1
	return out


## 同 Simulation.trace_path 一樣：由入口沿遞減距離行去出口（方向次序一致）。
static func _ai_trace(dist: PackedInt32Array) -> Array:
	var path: Array = []
	var start_idx: int = GameData.grid_idx(GameData.ENTRY.x, GameData.ENTRY.y)
	if dist[start_idx] == GameData.INF:
		return path
	var col: int = GameData.ENTRY.x
	var row: int = GameData.ENTRY.y
	path.append(Vector2i(col, row))
	var guard: int = 0
	while guard < GameData.CELL_COUNT:
		guard += 1
		var current: int = dist[GameData.grid_idx(col, row)]
		if current == 0:
			break
		var found: bool = false
		for d in GameData.DIRS:
			var dir: Vector2i = d
			var c: int = col + dir.x
			var r: int = row + dir.y
			if c < 0 or c >= GameData.COLS or r < 0 or r >= GameData.ROWS:
				continue
			if dist[GameData.grid_idx(c, r)] < current:
				col = c
				row = r
				path.append(Vector2i(col, row))
				found = true
				break
		if not found:
			break
	return path


static func _placement_weights(difficulty: String) -> Array:
	# [每格繞路長度加分, 直接封路加分, 相鄰己方塔加分, 垂直路線的相鄰塔（城牆延伸）加分]
	if difficulty == "easy":
		return [1.5, 0.6, 0.15, 0.7]
	if difficulty == "normal":
		return [4.0, 1.2, 0.35, 2.4]
	return [7.0, 2.0, 0.5, 4.2]


## 每種塔嘅選位取向（乘落難度權重／覆蓋分）：
## coverage 射程覆蓋路線格數權重、detour 繞路權重、on_path 直接封路權重、
## off_path 遠離路線（後排安全）加分、adj 相鄰己方塔權重、wall 城牆延伸權重。
static func _placement_profile(tower_type: String) -> Dictionary:
	match tower_type:
		"arrow":
			# 便宜主力：貼路、築牆、干預路線
			return {"coverage": 1.0, "detour": 1.0, "on_path": 1.0, "off_path": 0.0, "adj": 1.0, "wall": 1.15}
		"cannon":
			# 濺射慢炮：擺覆蓋最多格／彎位，但仍會封路築牆
			return {"coverage": 1.25, "detour": 0.95, "on_path": 1.0, "off_path": 0.15, "adj": 0.9, "wall": 0.85}
		"frost":
			# 減速：覆蓋多格，略微靠後
			return {"coverage": 1.15, "detour": 1.0, "on_path": 1.0, "off_path": 0.2, "adj": 1.0, "wall": 0.85}
		"watcher":
			# 反隱：需要覆蓋長路線，但唔係築牆主力
			return {"coverage": 1.0, "detour": 0.8, "on_path": 0.8, "off_path": 0.3, "adj": 0.8, "wall": 0.7}
		"tesla":
			# 連鎖：彎位／密集路徑
			return {"coverage": 1.2, "detour": 1.0, "on_path": 0.95, "off_path": 0.2, "adj": 0.9, "wall": 0.8}
		"venom":
			# 毒傷：覆蓋多格，可貼路
			return {"coverage": 1.1, "detour": 1.0, "on_path": 1.0, "off_path": 0.0, "adj": 1.0, "wall": 0.95}
		"sniper":
			# 超遠射程：擺後排唔擋路，用射程覆蓋長直線／多彎段
			return {"coverage": 1.35, "detour": 0.0, "on_path": 0.0, "off_path": 3.5, "adj": 0.8, "wall": 0.25}
		"flame":
			# 短射程範圍：要貼近最多路徑格（彎位／繞路中心）
			return {"coverage": 1.35, "detour": 0.8, "on_path": 0.8, "off_path": 0.4, "adj": 0.8, "wall": 0.55}
		"amplifier":
			# 增幅：貼住現有攻擊塔，其次覆蓋路線，唔築牆
			return {"coverage": 1.0, "detour": 0.4, "on_path": 0.4, "off_path": 0.4, "adj": 1.5, "wall": 0.3}
		"armorBreaker":
			# 破甲：覆蓋地面路徑，貼住塔群
			return {"coverage": 1.25, "detour": 0.8, "on_path": 0.7, "off_path": 0.5, "adj": 1.2, "wall": 0.5}
		"vault":
			# 金庫：後排安全位，唔築牆
			return {"coverage": 0.5, "detour": 0.0, "on_path": 0.0, "off_path": 2.0, "adj": 1.0, "wall": 0.2}
		"twin":
			# 雙管：射速快，覆蓋多格
			return {"coverage": 1.2, "detour": 1.0, "on_path": 0.95, "off_path": 0.2, "adj": 0.9, "wall": 0.8}
	return {"coverage": 1.0, "detour": 1.0, "on_path": 1.0, "off_path": 0.0, "adj": 1.0, "wall": 1.0}


static func _best_cell(ctx: Dictionary, tower_type: String):
	var blocked: PackedByteArray = ctx["blocked"]
	var path: Array = ctx["path"]
	var path_set: Dictionary = ctx["path_set"]
	var old_len: int = int(ctx["path_len"])
	var used: Dictionary = ctx["used"]
	var towers: Array = ctx["towers"]
	var weights: Array = _placement_weights(str(ctx.get("difficulty", "normal")))
	var detour_w: float = float(weights[0])
	var on_path_w: float = float(weights[1])
	var adj_w: float = float(weights[2])
	var wall_w: float = float(weights[3])
	var td: Dictionary = GameData.TOWERS[tower_type]
	var profile: Dictionary = _placement_profile(tower_type)
	var cov_w: float = float(profile["coverage"])
	var detour_mul: float = float(profile["detour"])
	var on_path_mul: float = float(profile["on_path"])
	var off_path_bonus: float = float(profile["off_path"])
	var adj_mul: float = float(profile["adj"])
	var wall_mul: float = float(profile["wall"])
	var is_amp: bool = tower_type == "amplifier"
	var range_f: float = float(td.get("range", 0.0))
	if is_amp and td.has("buff"):
		range_f = float(td["buff"].get("radius", range_f))
	if range_f <= 0.0:
		range_f = 2.0
	var r2: float = range_f * range_f
	var entry_idx: int = GameData.grid_idx(GameData.ENTRY.x, GameData.ENTRY.y)
	var best = null
	var best_score: float = -INF
	for col in range(GameData.COLS):
		for row in range(GameData.ROWS):
			if GameData.is_no_build(col, row):
				continue
			var idx: int = GameData.grid_idx(col, row)
			if blocked[idx] == 1 or used.has(col * 100 + row):
				continue
			var c := Vector2i(col, row)
			var on_path: bool = path_set.has(idx)
			var path_horiz: bool = false
			if on_path:
				if col > 0 and path_set.has(GameData.grid_idx(col - 1, row)):
					path_horiz = true
				if col < GameData.COLS - 1 and path_set.has(GameData.grid_idx(col + 1, row)):
					path_horiz = true
			var detour: int = 0
			var eval_path: Array = path
			if on_path:
				var nd: PackedInt32Array = _ai_distances(blocked, idx)
				if nd[entry_idx] == GameData.INF:
					continue
				detour = int(nd[entry_idx]) - old_len
				eval_path = _ai_trace(nd)
			var coverage: int = 0
			for pcell in eval_path:
				var pc: Vector2i = pcell
				var dx: int = col - pc.x
				var dy: int = row - pc.y
				if float(dx * dx + dy * dy) <= r2:
					coverage += 1
			var buff_count: int = 0
			var adj: int = 0
			var wall_adj: int = 0
			for t in towers:
				var td_col: int = int(t["col"])
				var td_row: int = int(t["row"])
				var adx: int = absi(col - td_col)
				var ady: int = absi(row - td_row)
				if adx + ady == 1:
					if on_path and ((path_horiz and adx == 0) or ((not path_horiz) and ady == 0)):
						wall_adj += 1
					else:
						adj += 1
				if is_amp and float(adx * adx + ady * ady) <= r2:
					buff_count += 1
			var score: float = 0.0
			if is_amp:
				if buff_count == 0 and coverage == 0 and wall_adj == 0:
					continue
				score = float(buff_count) * 4.0 + float(coverage) * 0.35 * cov_w \
						+ float(detour) * detour_w * 0.5 * detour_mul
			else:
				if coverage == 0:
					continue
				score = float(coverage) * cov_w + float(detour) * detour_w * detour_mul
			if on_path:
				score += on_path_w * on_path_mul
			elif off_path_bonus > 0.0:
				score += off_path_bonus
			score += float(adj) * adj_w * adj_mul + float(wall_adj) * wall_w * wall_mul
			if score > best_score + 1e-6:
				best_score = score
				best = c
	return best
