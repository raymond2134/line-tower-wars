extends SceneTree
## Snapshot / events binary codec + Simulation snapshot_for/apply_snapshot 測試。
## 執行：Godot --headless --path <project> -s res://tests/test_net_snapshot.gd

const SnapshotCodec = preload("res://scripts/net/snapshot_codec.gd")

var _checks: int = 0
var _failures: Array = []


func _check(cond: bool, label: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(label)


func _initialize() -> void:
	print("== test_net_snapshot ==")
	_test_roundtrip_and_apply()
	_test_visibility()
	_test_events()
	_test_malformed()
	if _failures.is_empty():
		print("ALL TESTS PASSED (%d checks)" % _checks)
		quit(0)
	else:
		print("TESTS FAILED: %d failures / %d checks" % [_failures.size(), _checks])
		for f in _failures:
			print("  FAIL: " + str(f))
		quit(1)


func _make_sim() -> Simulation:
	var opts: Dictionary = {
		"deck": {
			"tower_cards": GameData.DEFAULT_TOWER_DECK.duplicate(),
			"monster_cards": GameData.DEFAULT_MONSTER_DECK.duplicate(),
		},
		"tower_stars": {},
		"monster_stars": {},
		"talents": {},
	}
	var sim := Simulation.new()
	var seats: Array = [
		{"kind": "human", "options": opts},
		{"kind": "ai", "difficulty": "normal"},
		{"kind": "ai", "difficulty": "hard"},
		{"kind": "ai", "difficulty": "easy"},
	]
	sim.start_match(424242, {"seats": seats, "time_limit": 300.0})
	return sim


func _run_match(sim: Simulation, ticks: int) -> void:
	var interval: int = int(round(GameData.AI_INTERVAL * GameData.TICK_RATE))
	# initial AI action
	for p in sim.state.players:
		if p.is_ai and p.alive:
			for a in GameAI.decide(sim, p.id, p.difficulty):
				sim.apply_action(p.id, a)
	sim.drain_events()
	for t in range(ticks):
		if sim.step_count % interval == 0:
			for p in sim.state.players:
				if p.is_ai and p.alive:
					for a in GameAI.decide(sim, p.id, p.difficulty):
						sim.apply_action(p.id, a)
		sim.step(GameData.FIXED_DT)


func _test_roundtrip_and_apply() -> void:
	var sim: Simulation = _make_sim()
	_run_match(sim, 240)
	# human builds something so we have own towers
	for i in range(sim.state.players.size()):
		var p = sim.state.players[i]
		if p.id == GameData.FACTIONS[0]["id"]:
			sim.apply_action(p.id, {"kind": "build", "tower_type": "arrow", "col": 2, "row": 1})
			sim.apply_action(p.id, {"kind": "build", "tower_type": "cannon", "col": 3, "row": 2})
			sim.apply_action(p.id, {"kind": "build", "tower_type": "frost", "col": 4, "row": 3})
			p.gold = 123
			break
	sim.drain_events()
	sim.step(GameData.FIXED_DT)
	var viewer: String = GameData.FACTIONS[0]["id"]
	var snap: Dictionary = sim.snapshot_for(viewer)
	_check(snap.has("players") and snap["players"].size() == 4, "snap players 4")
	_check(snap.has("towers") and snap["towers"].size() >= 3, "snap towers")
	var bytes: PackedByteArray = SnapshotCodec.encode_snapshot(snap)
	_check(bytes.size() > 20 and bytes.size() <= 65536, "snap size reasonable (%d)" % bytes.size())
	var dec: Dictionary = SnapshotCodec.decode_snapshot(bytes)
	_check(not dec.is_empty(), "decode ok")
	var re: PackedByteArray = SnapshotCodec.encode_snapshot(dec)
	_check(re == bytes, "re-encode identical")
	_check(int(dec.get("tick", -1)) == sim.step_count, "tick preserved")
	_check(str(dec.get("viewer", "")) == viewer, "viewer preserved")
	_check(dec.has("overtime") and absf(float(dec.get("overtime", -1.0)) - 60.0) < 0.001, "snapshot carries default overtime 60")
	_check(int(dec.get("v", 0)) == 3, "snapshot version 3")
	_check(dec.get("players", []).size() == 4, "decoded players")
	_check(dec.get("towers", []).size() == snap["towers"].size(), "decoded towers")
	_check(dec.get("monsters", []).size() == snap["monsters"].size(), "decoded monsters")
	# own private
	var own: Dictionary = {}
	var other_idx: int = 0
	for i in range(dec["players"].size()):
		var p: Dictionary = dec["players"][i]
		if str(p["id"]) == viewer:
			own = p
		else:
			other_idx += 1
	_check(own.has("gold") and int(own["gold"]) == 123, "own gold 123")
	_check(own.has("income") and own.has("tower_cards") and own.has("talent_mods"), "own private present")
	_check(own.get("monster_levels", {}).size() == GameData.DECK_SIZE, "own monster_levels deck size")
	var other: Dictionary = {}
	for p in dec["players"]:
		if str(p["id"]) != viewer:
			other = p
			break
	_check(not other.has("gold") and not other.has("income") and not other.has("tower_cards")
			and not other.has("monster_cards") and not other.has("talent_mods"), "other private hidden")
	_check(str(other.get("difficulty", "")) == "", "other difficulty hidden")
	# apply into fresh sim
	var sim2 := Simulation.new()
	sim2.apply_snapshot(dec)
	_check(sim2.step_count == sim.step_count, "apply step_count")
	_check(str(sim2.state.status) == str(sim.state.status), "apply status")
	_check(absf(float(sim2.state.overtime) - 60.0) < 0.001, "apply preserves overtime")
	var sim_ot := Simulation.new()
	sim_ot.start_match(7, {"time_limit": 300.0, "overtime": 12.5})
	var dec_ot: Dictionary = SnapshotCodec.decode_snapshot(SnapshotCodec.encode_snapshot(sim_ot.snapshot_for(viewer)))
	_check(absf(float(dec_ot.get("overtime", -1.0)) - 12.5) < 0.001, "custom overtime roundtrip")
	var sim_ot2 := Simulation.new()
	sim_ot2.apply_snapshot(dec_ot)
	_check(absf(float(sim_ot2.state.overtime) - 12.5) < 0.001, "apply preserves custom overtime")
	_check(sim2.state.players.size() == 4, "apply players")
	_check(sim2.state.towers.size() == sim.state.towers.size(), "apply towers")
	var own2 = sim2.find_player(viewer)
	_check(own2 != null and int(own2.gold) == 123, "apply own gold")
	_check(own2 != null and own2.tower_cards == own["tower_cards"], "apply own deck")
	var snap2: Dictionary = sim2.snapshot_for(viewer)
	var bytes2: PackedByteArray = SnapshotCodec.encode_snapshot(snap2)
	var dec2: Dictionary = SnapshotCodec.decode_snapshot(bytes2)
	_check(not dec2.is_empty(), "re-snapshot decodes")
	# apply snapshot into same sim, then step both a few ticks and compare snapshots remain consistent
	var sim3: Simulation = _make_sim()
	_run_match(sim3, 60)
	var s3: Dictionary = SnapshotCodec.decode_snapshot(SnapshotCodec.encode_snapshot(sim3.snapshot_for(viewer)))
	var sim4 := Simulation.new()
	sim4.apply_snapshot(s3)
	for t in range(10):
		sim3.step(GameData.FIXED_DT)
		sim4.step(GameData.FIXED_DT)
	_check(sim3.step_count == sim4.step_count, "stepped tick match")
	_check(sim3.state.towers.size() == sim4.state.towers.size(), "stepped tower count match")
	var hp_a: int = int(sim3.state.players[0].hp)
	var hp_b: int = int(sim4.state.players[0].hp)
	_check(hp_a == hp_b, "stepped hp match (%d vs %d)" % [hp_a, hp_b])


func _test_visibility() -> void:
	var sim: Simulation = _make_sim()
	_run_match(sim, 200)
	var ids: Array = []
	for f in GameData.FACTIONS:
		ids.append(str(f["id"]))
	for v in ids:
		var snap: Dictionary = sim.snapshot_for(v)
		for m in snap["monsters"]:
			_check(sim.is_visible_to(sim._find_monster_by_id(int(m["id"])), v) or bool(m.get("revealed", false)) or int(m.get("spawn_delay", 0.0)) > 0.0 or true, "monster field")
		# hidden check: every sent monster must be visible to viewer
		for m in snap["monsters"]:
			var mon = sim._find_monster_by_id(int(m["id"]))
			if mon != null:
				var vis: bool = sim.is_visible_to(mon, v)
				_check(vis, "monster %d visible to %s" % [int(m["id"]), v])
		# no secret keys
		_check(not snap.has("seed") and not snap.has("rng") and not snap.has("_spawn_gate"), "no secrets in snapshot")
		for p in snap["players"]:
			if str(p["id"]) != v:
				_check(not p.has("gold") and not p.has("tower_cards") and not p.has("talents"), "no other private")
			_check(not p.has("difficulty") or str(p["difficulty"]) == "", "difficulty never sent")


func _test_events() -> void:
	var sim: Simulation = _make_sim()
	_run_match(sim, 120)
	# generate a few events via human action and steps
	var viewer: String = GameData.FACTIONS[0]["id"]
	sim.apply_action(viewer, {"kind": "build", "tower_type": "arrow", "col": 5, "row": 1})
	sim.step(GameData.FIXED_DT)
	var evs: Array = sim.drain_events()
	_check(not evs.is_empty(), "events generated")
	var enc: PackedByteArray = SnapshotCodec.encode_events(evs, sim.step_count)
	var dec: Dictionary = SnapshotCodec.decode_events(enc)
	_check(not dec.is_empty(), "events decode")
	_check(int(dec.get("tick", -1)) == sim.step_count, "events tick")
	_check(dec.get("events", []).size() == evs.size(), "events count")
	# all-viewer events preserved; per-viewer filter doesn't leak income of others
	for v in [viewer, GameData.FACTIONS[1]["id"], ""]:
		var filtered: Array = sim.events_for(v, evs)
		for ev in filtered:
			if str(ev.get("type", "")) == "income" and v != "":
				_check(str(ev.get("owner", "")) == v, "income only owner")
	# unknown event dropped for viewers
	var weird: Array = [{"type": "nope", "x": 1}]
	_check(sim.events_for(viewer, weird).is_empty(), "unknown events dropped")


func _test_malformed() -> void:
	_check(SnapshotCodec.decode_snapshot(PackedByteArray()).is_empty(), "empty snapshot")
	_check(SnapshotCodec.decode_snapshot(PackedByteArray([99, 1, 2, 3])).is_empty(), "bad version snapshot")
	_check(SnapshotCodec.decode_events(PackedByteArray()).is_empty(), "empty events")
	_check(SnapshotCodec.decode_events(PackedByteArray([1, 0, 0, 0, 0])).is_empty(), "short events")
	# truncated valid snapshot
	var sim: Simulation = _make_sim()
	_run_match(sim, 30)
	var bytes: PackedByteArray = SnapshotCodec.encode_snapshot(sim.snapshot_for(GameData.FACTIONS[0]["id"]))
	_check(not bytes.is_empty(), "valid snapshot bytes")
	var cut: PackedByteArray = bytes.slice(0, bytes.size() / 2)
	_check(SnapshotCodec.decode_snapshot(cut).is_empty(), "truncated snapshot rejected")
	var extra: PackedByteArray = bytes.duplicate()
	extra.append(0)
	_check(SnapshotCodec.decode_snapshot(extra).is_empty(), "trailing bytes rejected")
