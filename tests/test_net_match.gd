extends SceneTree
## Slice 1 端到端：真 ENet localhost GameServer + NetClient（1 人 + 3 AI）。
## 覆蓋：連線→HELLO→READY→開局→build/upgrade/sell/summon/upgradeMonster→
## action 驗證（stale/badSchema/rate limit）→事件過濾→AI 接管→結算 ranks。
## 執行：Godot --headless --path <project> -s res://tests/test_net_match.gd

const GameServer = preload("res://server/game_server.gd")
const NetClient = preload("res://scripts/net/net_client.gd")
const NetProtocol = preload("res://scripts/net/protocol.gd")
const SnapshotCodec = preload("res://scripts/net/snapshot_codec.gd")
const EnetEndpoint = preload("res://scripts/net/enet_endpoint.gd")

var _checks: int = 0
var _failures: Array = []
var _next_port: int = 24210


func _check(cond: bool, label: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(label)


func _initialize() -> void:
	_run()


func _run() -> void:
	print("== test_net_match ==")
	await _test_full_flow()
	await _test_match_full_and_rules()
	await _test_disconnect_takeover()
	await _test_ready_timeout()
	_test_option_sanitize()
	if _failures.is_empty():
		print("ALL TESTS PASSED (%d checks)" % _checks)
		quit(0)
	else:
		print("TESTS FAILED: %d failures / %d checks" % [_failures.size(), _checks])
		for f in _failures:
			print("  FAIL: " + str(f))
		quit(1)


func _default_options() -> Dictionary:
	return {
		"deck": {
			"tower_cards": GameData.DEFAULT_TOWER_DECK.duplicate(),
			"monster_cards": GameData.DEFAULT_MONSTER_DECK.duplicate(),
		},
		"tower_stars": {"arrow": 2},
		"monster_stars": {"grunt": 2},
		"talents": {},
	}


func _start_server(extra: Dictionary = {}) -> Node:
	for attempt in range(20):
		var port: int = _next_port
		_next_port += 1
		var cfg: Dictionary = {
			"bind": "127.0.0.1", "port": port, "humans": 1, "max_clients": 4,
			"time_limit": 57.0, "overtime": 0.0, "ready_timeout": 3.0, "snapshot_hz": 5.0,
			"exit_on_end": false, "exit_delay": 0.0, "seed": 777,
		}
		for k in extra.keys():
			cfg[k] = extra[k]
		var srv = GameServer.new()
		if srv.start(cfg) == OK:
			srv.set_meta("test_port", port)
			return srv
		srv.free()
	return null


func _pump(srv, client, frames: int = 1, delta: float = 1.0 / 30.0) -> void:
	for i in range(frames):
		if srv != null:
			srv.advance(delta)
		if client != null:
			client.poll()
		await process_frame


func _wait_states(srv, client, states: Array, max_frames: int = 600) -> bool:
	for i in range(max_frames):
		if states.has(client.state):
			return true
		if client.state == "closed":
			return false
		await _pump(srv, client, 1)
	return false


func _wait_result(srv, client, seq: int, max_frames: int = 180) -> Dictionary:
	for i in range(max_frames):
		for r in client.drain_action_results():
			if int(r.get("seq", -1)) == seq:
				return r
		await _pump(srv, client, 1)
	for r in client.drain_action_results():
		if int(r.get("seq", -1)) == seq:
			return r
	return {}


func _raw_action(srv, client, obj: Dictionary, max_frames: int = 120) -> Array:
	client.drain_action_results()
	client.endpoint.send(1, NetProtocol.C_ACTION, NetProtocol.encode_json(obj), true)
	for i in range(max_frames):
		await _pump(srv, client, 1)
		var rs: Array = client.drain_action_results()
		if not rs.is_empty():
			return rs
	return []


func _fast_forward(srv, client, target_tick: int, ticks_per_frame: int = 15, collect_events: bool = true) -> Dictionary:
	var stats: Dictionary = {"max_snap_bytes": 0, "max_snap_tick": -1, "snap_count": 0, "events": []}
	var guard: int = 0
	while srv.phase == "running" and srv.sim.step_count < target_tick and guard < 2000:
		guard += 1
		var n: int = 0
		while n < ticks_per_frame and srv.phase == "running" and srv.sim.step_count < target_tick:
			srv.step_tick()
			n += 1
		srv.poll_network()
		if client != null:
			client.poll()
			for s in client.drain_snapshots():
				stats["snap_count"] = int(stats["snap_count"]) + 1
				var tk: int = int(s.get("tick", -1))
				if tk > int(stats["max_snap_tick"]):
					stats["max_snap_tick"] = tk
				if tk % 60 == 0 or srv.phase != "running":
					var b: PackedByteArray = SnapshotCodec.encode_snapshot(s)
					if b.size() > int(stats["max_snap_bytes"]):
						stats["max_snap_bytes"] = b.size()
			for batch in client.drain_events():
				if collect_events:
					stats["events"].append_array(batch.get("events", []))
			client.drain_action_results()
			client.drain_seat_states()
		await process_frame
	return stats


func _test_full_flow() -> void:
	print("-- full flow --")
	var srv = _start_server()
	_check(srv != null, "server started")
	if srv == null:
		return
	var port: int = int(srv.get_meta("test_port"))
	_check(srv.phase == "waiting", "server waiting")
	var client = NetClient.new()
	var opts: Dictionary = _default_options()
	var err: int = client.connect_to("127.0.0.1", port, opts, "test-0.14")
	_check(err == OK, "client connect_to OK")
	var got_lobby: bool = await _wait_states(srv, client, ["lobby", "closed"], 600)
	_check(got_lobby and client.state == "lobby", "reached lobby (%s/%s)" % [client.state, client.error_code])
	if client.state != "lobby":
		print("  state=%s err=%s msg=%s" % [client.state, client.error_code, client.last_error])
		srv.stop(); srv.free(); client.close()
		return
	_check(client.seat == 0, "seat 0")
	_check(client.player_id == "crimson", "player_id crimson")
	_check(str(client.hello_ok.get("rules_hash", "")) == NetProtocol.rules_hash(), "hello rules_hash")
	var roster: Array = client.hello_ok.get("roster", [])
	_check(roster.size() == 4, "roster 4")
	if roster.size() == 4:
		_check(int(roster[0]["seat"]) == 0 and not bool(roster[0]["is_ai"]) and bool(roster[0]["connected"]), "roster[0] human connected")
		var ai_count: int = 0
		for i in range(1, 4):
			if bool(roster[i]["is_ai"]) and bool(roster[i]["connected"]) == false:
				ai_count += 1
		_check(ai_count == 3, "roster 3 AI")
		for r in roster:
			_check(not r.has("difficulty") and not r.has("deck"), "roster no secrets")
	var seat_opts: Dictionary = srv._seats[0]["options"]
	_check(seat_opts.get("deck", {}).get("tower_cards", []) == GameData.DEFAULT_TOWER_DECK, "server seat deck preserved")
	_check(int(seat_opts.get("tower_stars", {}).get("arrow", 0)) == 2, "server tower_stars preserved")
	_check(int(seat_opts.get("monster_stars", {}).get("grunt", 0)) == 2, "server monster_stars preserved")

	_check(client.send_ready(), "send_ready")
	var got_playing: bool = await _wait_states(srv, client, ["playing", "closed"], 600)
	_check(got_playing and client.state == "playing", "reached playing (%s/%s)" % [client.state, client.error_code])
	if client.state != "playing":
		srv.stop(); srv.free(); client.close()
		return
	# 等第一個 snapshot
	for i in range(120):
		if client.snapshots_received > 0:
			break
		await _pump(srv, client, 1)
	_check(client.snapshots_received >= 1, "initial snapshot received")
	_check(is_equal_approx(float(client.match_start.get("time_limit", 0.0)), 57.0), "match_start time_limit")
	_check(is_equal_approx(float(client.match_start.get("overtime", -1.0)), 0.0), "match_start overtime")
	_check(is_equal_approx(float(client.match_start.get("snapshot_hz", 0.0)), 5.0), "match_start snapshot_hz")
	var snap0: Dictionary = client.latest_snapshot
	_check(str(snap0.get("viewer", "")) == "crimson", "snapshot viewer crimson")
	_check(snap0.get("players", []).size() == 4, "snapshot 4 players")
	_check(snap0.get("monsters", []).size() == 0, "snapshot initial no monsters")
	var own_towers0: int = 0
	for tw0 in snap0.get("towers", []):
		if str(tw0.get("owner", "")) == "crimson":
			own_towers0 += 1
	_check(own_towers0 == 0, "snapshot initial no own towers")
	var own0: Dictionary = {}
	for p in snap0.get("players", []):
		if str(p["id"]) == "crimson":
			own0 = p
	_check(int(own0.get("gold", -1)) == GameData.START_GOLD, "snapshot own gold start")
	_check(own0.has("income") and own0.has("tower_cards") and own0.has("monster_levels"), "snapshot own private")
	var srv_players: Array = srv.sim.state.players
	var all_ai: bool = true
	for i in range(1, 4):
		if not srv_players[i].is_ai:
			all_ai = false
	_check(all_ai and not srv_players[0].is_ai, "sim seats 1 human + 3 AI")
	_check(str(srv_players[0].difficulty) == "", "human difficulty empty")

	# --- build ---
	var lane0 = srv.sim.state.lanes[0]
	var bcol: int = -1
	var brow: int = -1
	for c in range(GameData.COLS):
		for r in range(GameData.ROWS):
			if bool(srv.sim.can_place(lane0, "crimson", c, r).get("ok", false)):
				bcol = c; brow = r
				break
		if bcol >= 0:
			break
	_check(bcol >= 0, "found buildable cell")
	var seq_build: int = client.send_action({"kind": "build", "tower_type": "arrow", "col": bcol, "row": brow})
	_check(seq_build > 0, "send build")
	var res_build: Dictionary = await _wait_result(srv, client, seq_build)
	_check(bool(res_build.get("ok", false)), "build ok (%s)" % str(res_build.get("reason", "")))
	_check(int(res_build.get("own_gold", 999)) < GameData.START_GOLD, "build result own_gold")
	_check(int(res_build.get("own_income", 0)) > 0 and int(res_build.get("sim_tick", -1)) >= 0, "build result income/tick")
	var tower_id: int = -1
	for tw in srv.sim.state.towers:
		if tw.owner == "crimson" and tw.col == bcol and tw.row == brow:
			tower_id = tw.id
	_check(tower_id > 0, "server sim has tower")
	# tower 出現在 snapshot（下一個 snapshot tick）
	for i in range(120):
		var snaps: Array = client.drain_snapshots()
		var found: bool = false
		for s in snaps:
			for tw2 in s.get("towers", []):
				if int(tw2.get("id", -1)) == tower_id:
					found = true
		if found:
			break
		await _pump(srv, client, 1)

	# --- stale seq ---
	var stale_obj: Dictionary = {"seq": seq_build, "kind": "build", "tower_type": "arrow", "col": bcol, "row": brow}
	var stale_rs: Array = await _raw_action(srv, client, stale_obj)
	_check(stale_rs.size() == 1 and not bool(stale_rs[0].get("ok", true)) and str(stale_rs[0].get("reason", "")) == "stale", "duplicate seq -> stale")

	# --- bad schema ---
	var bad_rs: Array = await _raw_action(srv, client, {"seq": 900, "kind": "build", "tower_type": "bogus", "col": 0, "row": 0})
	_check(bad_rs.size() == 1 and str(bad_rs[0].get("reason", "")) == "badSchema", "bad tower_type -> badSchema")
	var bad_rs2: Array = await _raw_action(srv, client, {"seq": 901, "kind": "sell", "tower_id": 1, "extra": 1})
	_check(bad_rs2.size() == 1 and str(bad_rs2[0].get("reason", "")) == "badSchema", "unknown key -> badSchema")
	var bad_rs3: Array = await _raw_action(srv, client, {"seq": 902, "kind": "build", "tower_type": "arrow", "col": 999, "row": 0.5})
	_check(bad_rs3.size() == 1 and str(bad_rs3[0].get("reason", "")) == "badSchema", "bad col/row -> badSchema")
	client._seq = 902   # 模擬 client seq 追到 server last_action_seq

	# --- rate limit ---
	client.drain_action_results()
	for i in range(20):
		client.endpoint.send(1, NetProtocol.C_ACTION, NetProtocol.encode_json({"seq": 1000 + i, "kind": "upgrade", "tower_id": 999999}), true)
	var saw_rate: bool = false
	for i in range(180):
		await _pump(srv, client, 1)
		for r in client.drain_action_results():
			if str(r.get("reason", "")) == "rate_limited":
				saw_rate = true
		if saw_rate:
			break
	_check(saw_rate, "rate limit triggered")
	client._seq = 1019  # 20 個 raw seq 用咗 1000..1019

	# --- upgrade ---
	# rate window 用 wall-clock：等真 1.1 秒
	await create_timer(1.1).timeout
	await _pump(srv, client, 1)
	client.drain_action_results()
	var seq_up: int = client.send_action({"kind": "upgrade", "tower_id": tower_id})
	var res_up: Dictionary = await _wait_result(srv, client, seq_up)
	_check(bool(res_up.get("ok", false)), "upgrade ok (%s)" % str(res_up.get("reason", "")))
	# sell upgraded tower -> sellLocked
	var seq_sell: int = client.send_action({"kind": "sell", "tower_id": tower_id})
	var res_sell: Dictionary = await _wait_result(srv, client, seq_sell)
	_check(not bool(res_sell.get("ok", true)) and str(res_sell.get("reason", "")) == "sellLocked", "sell upgraded -> sellLocked")

	# --- summon before 50s lock ---
	var summon_type: String = str(srv.sim.find_player("crimson").monster_cards[0])
	var seq_sum0: int = client.send_action({"kind": "summon", "monster_type": summon_type})
	var res_sum0: Dictionary = await _wait_result(srv, client, seq_sum0)
	_check(not bool(res_sum0.get("ok", true)) and str(res_sum0.get("reason", "")) == "summonLocked", "summon locked before 50s")

	# --- summon after unlock (fast-forward) ---
	var ff1: Dictionary = await _fast_forward(srv, client, int(GameData.SUMMON_LOCK * GameData.TICK_RATE) + 40)
	_check(float(srv.sim.state.t) >= float(GameData.SUMMON_LOCK), "time passed 50s (%.1f)" % float(srv.sim.state.t))
	_check(int(ff1["snap_count"]) > 0 and int(ff1["max_snap_bytes"]) > 0 and int(ff1["max_snap_bytes"]) <= NetProtocol.MAX_SNAPSHOT_PAYLOAD, "snapshot sizes within cap (max %d)" % int(ff1["max_snap_bytes"]))
	var gold_before: int = int(srv.sim.find_player("crimson").gold)
	var sum_cost: int = GameData.monster_total_cost(summon_type)
	_check(gold_before > 0, "human has gold at 50s (%d, summon cost %d)" % [gold_before, sum_cost])
	var seq_sum: int = client.send_action({"kind": "summon", "monster_type": summon_type, "target": "verdant"})
	var res_sum: Dictionary = await _wait_result(srv, client, seq_sum)
	_check(bool(res_sum.get("ok", false)), "summon ok (%s)" % str(res_sum.get("reason", "")))
	var lane2_has: bool = false
	for m in srv.sim.state.monsters:
		if m.owner == "crimson" and m.lane == 2 and m.alive:
			lane2_has = true
	_check(lane2_has, "summoned monster on target lane 2")
	# upgradeMonster（等多陣累積金）
	var ff3: Dictionary = await _fast_forward(srv, client, int(55.5 * GameData.TICK_RATE))
	# 測試方便：直接加金去驗證 upgradeMonster（真實對局要等收入）
	srv.sim.find_player("crimson").gold += 200
	var g_before_um: int = int(srv.sim.find_player("crimson").gold)
	var um_cost: int = GameData.monster_upgrade_cost(summon_type, 2)
	var seq_um: int = client.send_action({"kind": "upgradeMonster", "monster_type": summon_type})
	var res_um: Dictionary = await _wait_result(srv, client, seq_um)
	_check(bool(res_um.get("ok", false)), "upgradeMonster ok (%s, gold=%d cost=%d)" % [str(res_um.get("reason", "")), g_before_um, um_cost])
	# spell out-of-deck type (valid card, not in human deck)
	var not_in_deck: String = ""
	for id in GameData.MONSTER_ORDER:
		if not srv.sim.find_player("crimson").monster_cards.has(id):
			not_in_deck = str(id)
			break
	var seq_um2: int = client.send_action({"kind": "upgradeMonster", "monster_type": not_in_deck})
	var res_um2: Dictionary = await _wait_result(srv, client, seq_um2)
	_check(not bool(res_um2.get("ok", true)) and str(res_um2.get("reason", "")) == "notInDeck", "upgradeMonster notInDeck")

	# --- run to end ---
	var ff2: Dictionary = await _fast_forward(srv, client, 100000, 20)
	_check(srv.phase == "ended" and srv.match_finished, "server ended (%s)" % srv.phase)
	# client 收尾
	for i in range(120):
		if client.state == "ended" and not client.match_end.is_empty():
			break
		client.poll()
		await process_frame
	_check(client.state == "ended", "client ended (%s)" % client.state)
	_check(not client.match_end.is_empty(), "client match_end received")
	if not client.match_end.is_empty():
		var ranks: Array = client.match_end.get("ranks", [])
		_check(ranks.size() == 4, "match_end ranks 4")
		var rank_sum: int = 0
		for r in ranks:
			rank_sum += int(r.get("rank", 0))
			_check(int(r.get("seat", -1)) >= 0 and int(r.get("seat", 99)) < 4, "rank seat valid")
		_check(rank_sum == 10, "ranks 1..4 sum 10 (%d)" % rank_sum)
		_check(int(client.match_end.get("winner_seat", -99)) >= -1 and int(client.match_end.get("winner_seat", 99)) < 4, "winner_seat valid")
		_check(int(client.match_end.get("ended_at", -1)) > 0, "ended_at set")
		_check(str(client.match_end.get("reason", "")) != "", "end reason set")
	var final_snap: Dictionary = client.latest_snapshot
	_check(str(final_snap.get("status", "")) == "ended", "final snapshot ended")
	_check(final_snap.get("rank", []).size() == 4, "final snapshot rank 4")
	_check(int(final_snap.get("tick", -1)) == srv.sim.step_count, "final snapshot tick == sim tick (%d/%d)" % [int(final_snap.get("tick", -1)), srv.sim.step_count])
	# events 過濾：所有 income event 都係自己
	var all_events: Array = ff1.get("events", []) + ff3.get("events", []) + ff2.get("events", [])
	var leaked_income: bool = false
	var saw_match_end_ev: bool = false
	var saw_summon_ev: bool = false
	for ev in all_events:
		var kind: String = str(ev.get("event", ""))
		if kind == "income" and str(ev.get("player", "")) != "crimson":
			leaked_income = true
		if kind == "matchEnd":
			saw_match_end_ev = true
		if kind == "summoned" and str(ev.get("player", "")) == "crimson":
			saw_summon_ev = true
	_check(not leaked_income, "no other player's income events")
	_check(saw_summon_ev, "summoned event received")
	_check(saw_match_end_ev, "matchEnd event received")
	_check(srv.snapshots_dropped == 0, "no snapshots dropped (%d)" % srv.snapshots_dropped)
	_check(srv.action_log.size() > 0, "server action_log populated")
	_check(srv.rejected_log.size() >= 4, "server rejected_log populated (%d)" % srv.rejected_log.size())
	# 完場後 action 被拒 notRunning
	var after_rs: Array = await _raw_action(srv, client, {"seq": 99999, "kind": "build", "tower_type": "arrow", "col": bcol, "row": brow})
	_check(after_rs.size() == 1 and str(after_rs[0].get("reason", "")) == "notRunning", "action after end -> notRunning")
	client.close()
	srv.stop()
	srv.free()


func _test_match_full_and_rules() -> void:
	print("-- match_full / rules_mismatch --")
	# humans=0：自動開局，client 連入應收 match_full
	var srv = _start_server({"humans": 0, "time_limit": 10.0})
	_check(srv != null and srv.phase == "running", "humans=0 auto starts")
	if srv == null:
		return
	var port: int = int(srv.get_meta("test_port"))
	var c1 = NetClient.new()
	c1.connect_to("127.0.0.1", port, {}, "test")
	for i in range(180):
		await _pump(srv, c1, 1)
		if c1.state == "closed":
			break
	_check(c1.state == "closed" and c1.error_code == "match_full", "late client match_full (%s/%s)" % [c1.state, c1.error_code])
	c1.close()
	# rules_mismatch 用 raw ENetEndpoint
	var raw = EnetEndpoint.new()
	raw.connect_to("127.0.0.1", port)
	var connected: bool = false
	for i in range(120):
		srv.poll_network()
		raw.poll()
		if raw.status() == MultiplayerPeer.CONNECTION_CONNECTED:
			connected = true
			break
		await process_frame
	_check(connected, "raw endpoint connected")
	if connected:
		raw.send(1, NetProtocol.C_HELLO, NetProtocol.encode_json({
			"protocol_ver": NetProtocol.PROTOCOL_VER, "match_id": "", "join_token": "",
			"rules_hash": "sha256:deadbeef", "client_version": "test", "options": {},
		}), true)
		var got_code: String = ""
		for i in range(180):
			srv.poll_network()
			raw.poll()
			for pkt in raw.receive():
				if int(pkt.get("type", -1)) == NetProtocol.S_ERROR:
					var obj = NetProtocol.decode_json(pkt.get("payload", PackedByteArray()))
					if obj is Dictionary:
						got_code = str(obj.get("code", ""))
			if got_code != "":
				break
			await process_frame
		_check(got_code == "rules_mismatch", "raw rules_mismatch (%s)" % got_code)
	raw.close()
	srv.stop()
	srv.free()


func _test_disconnect_takeover() -> void:
	print("-- disconnect -> AI takeover --")
	var srv = _start_server({"time_limit": 2.5, "ready_timeout": 5.0})
	_check(srv != null, "takeover server started")
	if srv == null:
		return
	var port: int = int(srv.get_meta("test_port"))
	var client = NetClient.new()
	client.connect_to("127.0.0.1", port, _default_options(), "test")
	var ok_lobby: bool = await _wait_states(srv, client, ["lobby", "closed"], 600)
	_check(ok_lobby and client.state == "lobby", "takeover lobby")
	if client.state != "lobby":
		srv.stop(); srv.free(); client.close()
		return
	client.send_ready()
	var ok_play: bool = await _wait_states(srv, client, ["playing", "closed"], 600)
	_check(ok_play and client.state == "playing", "takeover playing")
	await _pump(srv, client, 5)
	# 直接斷 transport（唔係 C_LEAVE）
	client.endpoint.close()
	client.close()
	var taken: bool = false
	for i in range(240):
		await _pump(srv, null, 1)
		if bool(srv._seats[0]["ai_takeover"]):
			taken = true
			break
	_check(taken, "seat 0 AI takeover after disconnect")
	_check(srv.sim.find_player("crimson") != null and srv.sim.find_player("crimson").is_ai, "sim player is_ai after takeover")
	_check(srv._connections.is_empty(), "connection record removed")
	# 冇人都要行到完場
	for i in range(300):
		if srv.phase == "ended":
			break
		await _pump(srv, null, 1)
	_check(srv.phase == "ended" and srv.match_finished, "AI-only match reaches end")
	srv.stop()
	srv.free()


func _test_ready_timeout() -> void:
	print("-- ready timeout -> AI --")
	var srv = _start_server({"ready_timeout": 0.2, "time_limit": 1.0})
	_check(srv != null and srv.phase == "waiting", "timeout server waiting")
	if srv == null:
		return
	await create_timer(0.3).timeout
	await _pump(srv, null, 1)
	_check(srv.phase == "running", "started after ready timeout (%s)" % srv.phase)
	_check(bool(srv._seats[0]["ai_takeover"]), "seat 0 became AI")
	_check(srv.sim != null and srv.sim.find_player("crimson").is_ai, "sim human seat is AI")
	for i in range(200):
		if srv.phase == "ended":
			break
		await _pump(srv, null, 1)
	_check(srv.phase == "ended", "timeout match ended")
	srv.stop()
	srv.free()


func _test_option_sanitize() -> void:
	var srv = GameServer.new()
	var out: Dictionary = srv._sanitize_client_options({
		"deck": {"tower_cards": ["bogus", "arrow"], "monster_cards": ["nope"]},
		"tower_stars": {"arrow": 99, "bogus": 2, "cannon": 3},
		"monster_stars": {"grunt": 2.5},
		"talents": {"tower": {"small": [99, 99]}, "bogus_tree": {"x": 1}},
	})
	_check(out["deck"]["tower_cards"] == GameData.DEFAULT_TOWER_DECK, "invalid deck -> default")
	_check(out["deck"]["monster_cards"] == GameData.DEFAULT_MONSTER_DECK, "invalid monster deck -> default")
	_check(not out["tower_stars"].has("arrow") and not out["tower_stars"].has("bogus"), "bad stars dropped")
	_check(int(out["tower_stars"].get("cannon", 0)) == 3, "valid star kept")
	_check(not out["monster_stars"].has("grunt"), "non-integer star dropped")
	_check(out["talents"].has("tower") and out["talents"].has("monster") and out["talents"].has("gold") and not out["talents"].has("bogus_tree"), "talents sanitized trees")
	# non-dict raw
	var out2: Dictionary = srv._sanitize_client_options("garbage")
	_check(out2["deck"]["tower_cards"] == GameData.DEFAULT_TOWER_DECK and out2["talents"].is_empty(), "non-dict options -> defaults")
	srv.free()
