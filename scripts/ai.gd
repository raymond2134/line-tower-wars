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
	var lane: Simulation.LaneState = state.lanes[player.index]
	if lane == null:
		return []

	var actions: Array = []
	var ctx: Dictionary = {"budget": 0, "spent": 0, "used": {}}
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

	var target_towers: int = target_towers_for(difficulty, state.t)
	var built: int = mine.size() + actions.size()
	var guard: int = 0
	while built < target_towers and guard < 40:
		guard += 1
		var tower_type = null
		if build_pool.size() > 0:
			tower_type = build_pool[built % build_pool.size()]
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
	var tick_left: float = state.next_income_at - state.t
	var burst: bool = true if difficulty == "easy" else tick_left <= 4.0
	var call_cap: int = 4 if difficulty == "easy" else (10 if difficulty == "normal" else 25)
	var summon_share: float = min(0.7, max(0.25, (0.35 if difficulty == "easy" else 0.5) + (aggression - 1.0) * 0.4))

	var min_towers: int = 3 if difficulty == "easy" else (5 if difficulty == "normal" else 6)
	var defending: bool = mine.size() < min_towers

	if burst and not defending:
		var fallback_lane: int = match.target_lane_index(player_id)
		var fallback_player: Simulation.PlayerState = null
		if fallback_lane >= 0 and fallback_lane < state.players.size():
			fallback_player = state.players[fallback_lane]
		var fallback_id: String = fallback_player.id if fallback_player != null else ""
		var target_id: String = ""
		if difficulty == "hard":
			target_id = weakest_target(state.players, player_id, fallback_id)
		var gold: int = int(floor(float(player.gold - spent_build) * summon_share))
		var count: int = 0
		while count < call_cap:
			count += 1
			var monster_type: String = pick_monster(difficulty, player.monster_cards, gold, state.tick + count)
			if monster_type == "":
				break
			var action: Dictionary = {"kind": "summon", "monster_type": monster_type}
			if target_id != "":
				action["target"] = target_id
			actions.append(action)
			gold -= int(GameData.MONSTERS[monster_type]["cost"])

	if difficulty != "easy" and not defending and player.gold - spent_build > 120:
		for tower in mine:
			var max_level: int = GameData.player_max_level(player, "tower", tower.type)
			if tower.level >= max_level:
				continue
			var cost: int = GameData.tower_upgrade_cost(GameData.TOWERS[tower.type], tower.level + 1)
			if cost >= 0 and cost <= 60:
				actions.append({"kind": "upgrade", "tower_id": tower.id})
				break

	if difficulty != "easy" and not defending and player.gold - spent_build > 80:
		if player.monster_cards.size() > 0:
			var monster_type: String = str(player.monster_cards[0])
			var level: int = int(player.monster_levels.get(monster_type, 1))
			var max_level: int = GameData.player_max_level(player, "monster", monster_type)
			var cost: int = GameData.monster_upgrade_cost(monster_type, level + 1) if level < max_level else -1
			if cost >= 0 and cost <= 40:
				actions.append({"kind": "upgradeMonster", "monster_type": monster_type})

	return actions


static func target_towers_for(difficulty: String, elapsed: float) -> int:
	if difficulty == "easy":
		return 4
	if difficulty == "normal":
		return min(14, 5 + int(floor(elapsed / 60.0)))
	return min(20, 7 + int(floor(elapsed / 45.0)))


static func pick_monster(difficulty: String, deck: Array, gold: int, tick: int) -> String:
	var affordable: Array = []
	for type in deck:
		if int(GameData.MONSTERS[type]["cost"]) <= gold:
			affordable.append(type)
	if affordable.is_empty():
		return ""
	var sorted: Array = affordable.duplicate()
	Simulation._insertion_sort(sorted, func(a, b):
		return int(GameData.MONSTERS[a]["cost"]) < int(GameData.MONSTERS[b]["cost"])
	)
	if difficulty == "easy":
		return str(sorted[0])
	if difficulty == "normal":
		return str(sorted[min(sorted.size() - 1, tick % sorted.size())])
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


static func _try_build(match: Simulation, lane: Simulation.LaneState, player_id: String, actions: Array, ctx: Dictionary, primary: Array, fallback: Array, tower_type: String) -> bool:
	var cost: int = int(GameData.TOWERS[tower_type]["cost"])
	if int(ctx["budget"]) < cost:
		return false
	var cell = _take_cell(match, lane, player_id, ctx["used"], primary, fallback)
	if cell == null:
		return false
	var c: Vector2i = cell
	actions.append({"kind": "build", "tower_type": tower_type, "col": c.x, "row": c.y})
	ctx["used"][c.x * 100 + c.y] = true
	ctx["budget"] = int(ctx["budget"]) - cost
	ctx["spent"] = int(ctx["spent"]) + cost
	return true
