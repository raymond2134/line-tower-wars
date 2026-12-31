extends Node
## Slice 1 權威 dedicated server：ENet ↔ 驗證 → Simulation → per-viewer snapshot/events。
## 生命週期：waiting（等 HELLO/READY，timeout 轉 AI）→ running → ended。
## 唔用 class_name；用 preload。

const NetProtocol = preload("res://scripts/net/protocol.gd")
const SnapshotCodec = preload("res://scripts/net/snapshot_codec.gd")
const EnetEndpoint = preload("res://scripts/net/enet_endpoint.gd")
const ServerConfig = preload("res://server/server_config.gd")
const PerfLog = preload("res://scripts/perf_log.gd")

# 內檢 CSV（每 sim tick 一行；見 docs/perf-log.md）
const PERF_COLUMNS := [
	"tick", "t", "gap_ms", "wall_ms", "ai_ms", "step_ms", "snap_ms", "snap_n",
	"snap_bytes", "snap_bytes_max", "snap_reliable", "ev_n", "viewers", "monsters",
	"towers", "alive_players", "accum_ms", "snaps_sent", "snaps_dropped", "mem_mb",
]
const PERF_SUMMARY := [
	{"col": "gap_ms", "budget": 50.0},
	{"col": "wall_ms", "budget": 33.34},
	{"col": "step_ms", "budget": 16.67},
	{"col": "snap_ms", "budget": 16.67},
	{"col": "ai_ms", "budget": 8.0},
]

const SEAT_COUNT := 4
const MAX_ACTIONS_PER_SEC := 15
const MAX_BAD_FRAMES := 10
const MAX_STEPS_PER_ADVANCE := 5
const SNAPSHOT_UNRELIABLE_MAX := 1200
const DISCONNECT_GRACE_MS := 150

var config: Dictionary = {}
var endpoint = null
var sim: Simulation = null
var phase: String = "stopped"   # stopped / waiting / running / ended
var match_finished: bool = false
var shutdown_done: bool = false
var tick_count: int = 0
var snapshots_sent: int = 0
var snapshots_dropped: int = 0
var events_sent_batches: int = 0
var action_log: Array = []
var rejected_log: Array = []
var error_log: Array = []

var _seats: Array = []
var _connections: Dictionary = {}   # peer_id -> record
var _accum: float = 0.0
var _next_ai_tick: int = 0
var _ready_deadline_ms: int = 0
var _end_deadline_ms: int = 0
var _pending_events: Array = []
var _disconnect_queue: Array = []
var _snapshot_every: int = 3
var _seed_used: int = 0

var _perf = null
var _perf_wanted: bool = false
var _perf_dir: String = ""
var _perf_last_wall_ms: int = 0
var _perf_ai_usec: int = 0
var _perf_step_usec: int = 0
var _perf_snap_usec: int = 0
var _perf_snap_n: int = 0
var _perf_snap_bytes: int = 0
var _perf_snap_bytes_max: int = 0
var _perf_snap_reliable: int = 0
var _perf_ev_n: int = 0


func start(cfg: Dictionary = {}) -> int:
	stop()
	config = ServerConfig.DEFAULTS.duplicate(true)
	if cfg is Dictionary:
		for key in cfg.keys():
			config[key] = cfg[key]
	_seats = _build_seats()
	_connections = {}
	action_log = []
	rejected_log = []
	error_log = []
	tick_count = 0
	snapshots_sent = 0
	snapshots_dropped = 0
	events_sent_batches = 0
	match_finished = false
	shutdown_done = false
	sim = null
	_accum = 0.0
	_pending_events = []
	_disconnect_queue = []

	var hz: float = float(config.get("snapshot_hz", 10.0))
	if not is_finite(hz) or hz <= 0.0:
		hz = 10.0
	_snapshot_every = maxi(1, int(round(GameData.TICK_RATE / hz)))
	var pl_mode: String = str(config.get("perf_log", "auto")).strip_edges().to_lower()
	_perf_wanted = (pl_mode in ["on", "1", "true", "yes"]) or (pl_mode == "auto" and OS.is_debug_build() and not _is_test_run())
	_perf_dir = str(config.get("perf_log_dir", ""))
	_perf_reset_tick()

	endpoint = EnetEndpoint.new()
	var bind_ip: String = str(config.get("bind", "127.0.0.1"))
	var port: int = int(config.get("port", 7777))
	var max_clients: int = int(config.get("max_clients", 8))
	var err: int = endpoint.host(port, max_clients, bind_ip)
	if err != OK:
		push_error("[server] cannot listen on %s:%d (err %d)" % [bind_ip, port, err])
		endpoint = null
		phase = "stopped"
		return err
	phase = "waiting"
	var now: int = Time.get_ticks_msec()
	var rt: float = float(config.get("ready_timeout", 15.0))
	if not is_finite(rt) or rt < 0.0:
		rt = 15.0
	_ready_deadline_ms = now + int(round(rt * 1000.0))
	print("[server] listening %s:%d humans=%d max_clients=%d time_limit=%ss overtime=%ss ready_timeout=%ss" % [
		bind_ip, port, int(config.get("humans", 1)), max_clients, str(config.get("time_limit", 900.0)), str(config.get("overtime", 60.0)), str(rt)])
	if int(config.get("humans", 1)) <= 0:
		_begin_match()
	return OK


func stop() -> void:
	_perf_close({"end_reason": "stop"})
	if endpoint != null:
		endpoint.close()
	endpoint = null
	phase = "stopped"
	sim = null
	_connections = {}
	_pending_events = []
	_disconnect_queue = []
	_accum = 0.0


func _is_test_run() -> bool:
	for a in OS.get_cmdline_args():
		var s: String = str(a)
		if s == "-s" or s == "--script" or s.begins_with("res://tests/") or s.contains("res://tests/"):
			return true
	return false


# ---------------------------------------------------------------------------
# 內檢 CSV（見 docs/perf-log.md）
# ---------------------------------------------------------------------------
func _perf_open() -> void:
	_perf_close({})
	if not _perf_wanted or sim == null:
		return
	var pl = PerfLog.new()
	var path: String = PerfLog.make_path("server", _perf_dir)
	var meta: Dictionary = {
		"role": "server",
		"app": "Lane Tower Wars",
		"godot": str(Engine.get_version_info().get("string", "")),
		"pid": OS.get_process_id(),
		"seed": _seed_used,
		"time_limit": float(sim.state.time_limit),
		"overtime": float(sim.state.overtime),
		"snapshot_hz": float(GameData.TICK_RATE / float(_snapshot_every)),
		"tick_rate": GameData.TICK_RATE,
		"humans": int(config.get("humans", 1)),
		"seats": str(_seat_kinds_summary()),
		"started_at": Time.get_datetime_string_from_system(false, true),
	}
	if not pl.open(path, PERF_COLUMNS, meta, PERF_SUMMARY):
		return
	_perf = pl
	_perf_last_wall_ms = Time.get_ticks_msec()
	print("[perf] server log: %s" % path)


func _perf_close(extra: Dictionary = {}) -> void:
	if _perf == null:
		return
	_perf.close(extra)
	_perf = null
	_perf_reset_tick()


func _perf_reset_tick() -> void:
	_perf_ai_usec = 0
	_perf_step_usec = 0
	_perf_snap_usec = 0
	_perf_snap_n = 0
	_perf_snap_bytes = 0
	_perf_snap_bytes_max = 0
	_perf_snap_reliable = 0
	_perf_ev_n = 0


func _perf_emit_tick(t_tick_usec: int, tick: int) -> void:
	if _perf == null or sim == null:
		return
	var now_ms: int = Time.get_ticks_msec()
	var gap_ms: float = float(now_ms - _perf_last_wall_ms)
	_perf_last_wall_ms = now_ms
	var wall_ms: float = float(Time.get_ticks_usec() - t_tick_usec) / 1000.0
	var monsters: int = 0
	for m in sim.state.monsters:
		if m != null and m.alive:
			monsters += 1
	var alive_players: int = 0
	for p in sim.state.players:
		if p != null and p.alive:
			alive_players += 1
	_perf.row([
		tick, float(sim.state.t), gap_ms, wall_ms,
		float(_perf_ai_usec) / 1000.0, float(_perf_step_usec) / 1000.0,
		float(_perf_snap_usec) / 1000.0, _perf_snap_n, _perf_snap_bytes,
		_perf_snap_bytes_max, _perf_snap_reliable, _perf_ev_n,
		_viewers().size(), monsters, sim.state.towers.size(), alive_players,
		_accum * 1000.0, snapshots_sent, snapshots_dropped,
		float(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1048576.0,
	])


func _build_seats() -> Array:
	var humans: int = clampi(int(config.get("humans", 1)), 0, SEAT_COUNT)
	var seats: Array = []
	for i in range(SEAT_COUNT):
		var faction_id: String = str(GameData.FACTIONS[i]["id"])
		if i < humans:
			seats.append({
				"index": i, "faction_id": faction_id, "kind": "human",
				"peer_id": -1, "ready": false, "connected": false,
				"options": {}, "difficulty": "", "ai_takeover": false,
				"player_id": faction_id,
			})
		else:
			var diff: String = "normal"
			if i < GameData.AI_PLAN.size() and GameData.AI_PLAN[i] != null:
				diff = str(GameData.AI_PLAN[i])
			if not GameData.DIFFICULTY_LABELS.has(diff):
				diff = "normal"
			seats.append({
				"index": i, "faction_id": faction_id, "kind": "ai",
				"peer_id": -1, "ready": true, "connected": false,
				"options": {}, "difficulty": diff, "ai_takeover": false,
				"player_id": faction_id,
			})
	return seats


# ---------------------------------------------------------------------------
# Frame / timer driver
# ---------------------------------------------------------------------------
func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	if endpoint == null:
		return
	var now: int = Time.get_ticks_msec()
	poll_network(now)
	if phase == "waiting":
		_maybe_start_match(now)
		return
	if phase == "running":
		_accum = minf(_accum + delta, GameData.FIXED_DT * float(MAX_STEPS_PER_ADVANCE))
		var steps: int = 0
		while _accum >= GameData.FIXED_DT and phase == "running" and steps < MAX_STEPS_PER_ADVANCE:
			_accum -= GameData.FIXED_DT
			steps += 1
			step_tick()
	elif phase == "ended":
		if not shutdown_done and bool(config.get("exit_on_end", true)) and now >= _end_deadline_ms:
			_shutdown_process()


func _shutdown_process() -> void:
	shutdown_done = true
	_perf_close({"end_reason": "shutdown"})
	var exit_delay: float = float(config.get("exit_delay", 2.0))
	print("[server] exiting after match end (delay %ss)" % str(exit_delay))
	if endpoint != null:
		endpoint.close()
		endpoint = null
	if is_inside_tree():
		get_tree().quit(0)


func poll_network(now: int = -1) -> void:
	if now < 0:
		now = Time.get_ticks_msec()
	if endpoint == null:
		return
	var events: Array = endpoint.poll()
	var disconnects: Array = []
	for ev in events:
		var kind: String = str(ev.get("kind", ""))
		var id: int = int(ev.get("id", 0))
		if kind == "connected":
			_ensure_conn(id, now)
		elif kind == "disconnected":
			disconnects.append(id)
	for pkt in endpoint.receive():
		_handle_packet(pkt, now)
	for id in disconnects:
		_on_peer_disconnected(id, now)
	_flush_delayed_disconnects(now)
	if endpoint != null and phase == "waiting":
		_maybe_start_match(now)


func _flush_delayed_disconnects(now: int) -> void:
	if _disconnect_queue.is_empty() or endpoint == null:
		return
	var still: Array = []
	for item in _disconnect_queue:
		if now >= int(item["at_ms"]):
			endpoint.disconnect_peer(int(item["peer_id"]))
		else:
			still.append(item)
	_disconnect_queue = still


func _ensure_conn(peer_id: int, now: int) -> Dictionary:
	if _connections.has(peer_id):
		return _connections[peer_id]
	var rec: Dictionary = {
		"peer_id": peer_id, "hello": false, "ready": false, "seat_index": -1,
		"options": {}, "connected_at_ms": now, "last_recv_ms": now,
		"last_action_seq": 0, "action_times": [], "bad_frames": 0,
		"left": false, "disconnect_sent": false, "client_version": "",
	}
	_connections[peer_id] = rec
	return rec


func _handle_packet(pkt: Dictionary, now: int) -> void:
	if endpoint == null:
		return
	var from_id: int = int(pkt.get("from", 0))
	var rec: Dictionary = _ensure_conn(from_id, now)
	rec["last_recv_ms"] = now
	if int(pkt.get("type", -1)) < 0:
		rec["bad_frames"] = int(rec["bad_frames"]) + 1
		if int(rec["bad_frames"]) >= MAX_BAD_FRAMES:
			_disconnect_rec(rec, "bad_frames")
		return
	var msg_type: int = int(pkt["type"])
	var payload: PackedByteArray = pkt.get("payload", PackedByteArray())
	match msg_type:
		NetProtocol.C_HELLO:
			_handle_hello(rec, payload)
		NetProtocol.C_READY:
			_handle_ready(rec)
		NetProtocol.C_ACTION:
			_handle_action(rec, payload)
		NetProtocol.C_CANCEL_ACTION:
			pass
		NetProtocol.C_PING:
			_handle_ping(rec, payload)
		NetProtocol.C_ACK_SNAPSHOT:
			pass
		NetProtocol.C_RESYNC_REQUEST:
			if sim != null and int(rec["seat_index"]) >= 0:
				var seat: Dictionary = _seats[int(rec["seat_index"])]
				_send_snapshot_to(rec["peer_id"], str(seat["player_id"]), true)
		NetProtocol.C_LEAVE:
			_handle_leave(rec, payload)
		_:
			pass


# ---------------------------------------------------------------------------
# Handshake / seats
# ---------------------------------------------------------------------------
func _handle_hello(rec: Dictionary, payload: PackedByteArray) -> void:
	var obj = NetProtocol.decode_json(payload)
	if not (obj is Dictionary):
		_send_error_and_disconnect(rec, "bad_hello", "invalid HELLO JSON")
		return
	var ver: int = NetProtocol.int_of(obj.get("protocol_ver", null), -2147483648, 2147483647)
	if ver != NetProtocol.PROTOCOL_VER:
		_send_error_and_disconnect(rec, "version_mismatch",
				"protocol_ver mismatch (server %d)" % NetProtocol.PROTOCOL_VER)
		return
	var rh = obj.get("rules_hash", "")
	if rh is String and str(rh) != "" and str(rh) != NetProtocol.rules_hash():
		_send_error_and_disconnect(rec, "rules_mismatch", "rules_hash mismatch")
		return
	var want_match: String = str(config.get("match_id", ""))
	if want_match != "" and str(obj.get("match_id", "")) != want_match:
		_send_error_and_disconnect(rec, "bad_token", "match_id mismatch")
		return
	var want_token: String = str(config.get("join_token", ""))
	if want_token != "" and str(obj.get("join_token", "")) != want_token:
		_send_error_and_disconnect(rec, "bad_token", "bad join token")
		return
	rec["client_version"] = str(obj.get("client_version", ""))
	if int(rec["seat_index"]) >= 0:
		# 重複 HELLO：覆回同一個 seat。
		_send_hello_ok(rec)
		return
	if phase != "waiting":
		_send_error_and_disconnect(rec, "match_full", "match already started")
		return
	var seat: Dictionary = {}
	for s in _seats:
		if str(s["kind"]) == "human" and int(s["peer_id"]) < 0 and not bool(s["ai_takeover"]) and not bool(s["ready"]):
			seat = s
			break
	if seat.is_empty():
		_send_error_and_disconnect(rec, "match_full", "no free human seat")
		return
	seat["peer_id"] = int(rec["peer_id"])
	seat["connected"] = true
	seat["ready"] = false
	seat["options"] = _sanitize_client_options(obj.get("options", {}))
	rec["seat_index"] = int(seat["index"])
	rec["hello"] = true
	rec["ready"] = false
	rec["options"] = seat["options"]
	print("[server] peer %d HELLO -> seat %d (%s)" % [int(rec["peer_id"]), int(seat["index"]), str(seat["faction_id"])])
	_send_hello_ok(rec)


func _handle_ready(rec: Dictionary) -> void:
	if not bool(rec["hello"]) or int(rec["seat_index"]) < 0:
		return
	if phase != "waiting":
		return
	rec["ready"] = true
	var seat: Dictionary = _seats[int(rec["seat_index"])]
	if str(seat["kind"]) == "human" and not bool(seat["ai_takeover"]):
		seat["ready"] = true
		print("[server] peer %d READY (seat %d)" % [int(rec["peer_id"]), int(seat["index"])])
		_broadcast_seat_state(seat)
	_maybe_start_match(Time.get_ticks_msec())


func _send_hello_ok(rec: Dictionary) -> void:
	var seat: Dictionary = _seats[int(rec["seat_index"])]
	var body: Dictionary = {
		"seat": int(seat["index"]),
		"faction_id": str(seat["faction_id"]),
		"roster": _roster(),
		"sim_tick": sim.step_count if sim != null else 0,
		"server_t": sim.state.t if sim != null else 0.0,
		"last_action_seq": int(rec["last_action_seq"]),
		"rules_hash": NetProtocol.rules_hash(),
		"reconnect": false,
	}
	_send_json(int(rec["peer_id"]), NetProtocol.S_HELLO_OK, body, true)


func _roster() -> Array:
	var out: Array = []
	for s in _seats:
		var connected: bool = int(s["peer_id"]) >= 0
		var is_ai: bool = str(s["kind"]) == "ai" or bool(s["ai_takeover"])
		out.append({
			"seat": int(s["index"]),
			"faction_id": str(s["faction_id"]),
			"is_ai": is_ai,
			"connected": connected,
			"ai_takeover": bool(s["ai_takeover"]),
			"display_name": "AI" if is_ai else "玩家",
		})
	return out


func _maybe_start_match(now: int) -> void:
	if phase != "waiting":
		return
	var humans: int = clampi(int(config.get("humans", 1)), 0, SEAT_COUNT)
	var all_ready: bool = true
	for i in range(humans):
		var seat: Dictionary = _seats[i]
		if bool(seat["ai_takeover"]):
			continue
		if int(seat["peer_id"]) < 0 or not bool(seat["ready"]):
			all_ready = false
	var timed_out: bool = now >= _ready_deadline_ms
	if not all_ready and not timed_out:
		return
	if timed_out and not all_ready:
		for i in range(humans):
			var seat2: Dictionary = _seats[i]
			if int(seat2["peer_id"]) >= 0 and bool(seat2["ready"]):
				continue
			if bool(seat2["ai_takeover"]):
				continue
			seat2["ai_takeover"] = true
			seat2["difficulty"] = "normal"
			seat2["connected"] = int(seat2["peer_id"]) >= 0
			seat2["ready"] = false
			print("[server] ready timeout -> seat %d becomes AI" % int(seat2["index"]))
			_broadcast_seat_state(seat2)
	_begin_match()


func _sanitize_client_options(raw) -> Dictionary:
	var out: Dictionary = {
		"deck": {
			"tower_cards": _copy_array(GameData.DEFAULT_TOWER_DECK),
			"monster_cards": _copy_array(GameData.DEFAULT_MONSTER_DECK),
		},
		"tower_stars": {},
		"monster_stars": {},
		"talents": {},
	}
	if not (raw is Dictionary):
		return out
	var raw_deck = raw.get("deck", null)
	if raw_deck is Dictionary:
		var tc: Array = _sanitize_deck(raw_deck.get("tower_cards", null), GameData.TOWER_ORDER, GameData.DEFAULT_TOWER_DECK)
		var mc: Array = _sanitize_deck(raw_deck.get("monster_cards", null), GameData.MONSTER_ORDER, GameData.DEFAULT_MONSTER_DECK)
		out["deck"] = {"tower_cards": tc, "monster_cards": mc}
	out["tower_stars"] = _sanitize_stars(raw.get("tower_stars", null), GameData.TOWER_ORDER)
	out["monster_stars"] = _sanitize_stars(raw.get("monster_stars", null), GameData.MONSTER_ORDER)
	var raw_talents = raw.get("talents", null)
	if raw_talents is Dictionary:
		var t: Dictionary = {}
		for tree in GameData.TALENT_TREES:
			t[str(tree)] = GameData.sanitize_tree_spent(raw_talents.get(tree, {}), str(tree))
		out["talents"] = t
	return out


func _sanitize_deck(raw, order: Array, fallback: Array) -> Array:
	if not (raw is Array):
		return _copy_array(fallback)
	var out: Array = []
	for item in raw:
		if not (item is String):
			return _copy_array(fallback)
		var id: String = str(item)
		if not order.has(id) or out.has(id) or out.size() >= GameData.DECK_SIZE:
			return _copy_array(fallback)
		out.append(id)
	if out.size() != GameData.DECK_SIZE:
		return _copy_array(fallback)
	return out


func _sanitize_stars(raw, order: Array) -> Dictionary:
	var out: Dictionary = {}
	if not (raw is Dictionary):
		return out
	for key in raw.keys():
		var id: String = str(key)
		if not order.has(id):
			continue
		var v: int = NetProtocol.int_of(raw[key], 1, GameData.MAX_STARS)
		if v != NetProtocol.INVALID_INT:
			out[id] = v
	return out


func _copy_array(value) -> Array:
	var out: Array = []
	if value is Array:
		for v in value:
			out.append(v)
	return out


func _ai_takeover(seat: Dictionary, broadcast: bool, connected_override: bool = false) -> void:
	if bool(seat["ai_takeover"]):
		return
	seat["ai_takeover"] = true
	seat["difficulty"] = "normal"
	seat["ready"] = false
	if sim != null:
		var p = sim.find_player(str(seat["player_id"]))
		if p != null:
			p.is_ai = true
			p.difficulty = "normal"
	if broadcast:
		seat["connected"] = connected_override
		_broadcast_seat_state(seat)


func _broadcast_seat_state(seat: Dictionary) -> void:
	var body: Dictionary = {
		"seat": int(seat["index"]),
		"faction_id": str(seat["faction_id"]),
		"connected": int(seat["peer_id"]) >= 0 and bool(seat["connected"]),
		"ai_takeover": bool(seat["ai_takeover"]),
	}
	if bool(seat["ai_takeover"]):
		body["difficulty"] = str(seat["difficulty"]) if str(seat["difficulty"]) != "" else "normal"
		body["persona"] = "AI"
	for rec in _connections.values():
		if int(rec["seat_index"]) >= 0:
			_send_json(int(rec["peer_id"]), NetProtocol.S_SEAT_STATE, body, true)


# ---------------------------------------------------------------------------
# Match lifecycle
# ---------------------------------------------------------------------------
func _begin_match() -> void:
	if phase != "waiting":
		return
	var seats_opt: Array = []
	for i in range(SEAT_COUNT):
		var seat: Dictionary = _seats[i]
		if str(seat["kind"]) == "human" and not bool(seat["ai_takeover"]) and bool(seat["ready"]) and int(seat["peer_id"]) >= 0:
			seats_opt.append({"kind": "human", "options": seat["options"]})
		else:
			var diff: String = str(seat["difficulty"])
			if diff == "" or not GameData.DIFFICULTY_LABELS.has(diff):
				diff = "normal"
			seats_opt.append({"kind": "ai", "difficulty": diff})
	var seed_val: int = int(config.get("seed", -1))
	if seed_val < 0:
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		seed_val = (int(rng.randi()) & 0x3FFFFFFF) + 1
	_seed_used = seed_val
	sim = Simulation.new()
	sim.start_match(seed_val, {
		"seats": seats_opt,
		"time_limit": float(config.get("time_limit", 900.0)),
		"overtime": float(config.get("overtime", 60.0)),
	})
	phase = "running"
	_accum = 0.0
	_pending_events = []
	tick_count = 0
	_next_ai_tick = 0
	_perf_open()
	var ai_interval_ticks: int = maxi(1, int(round(GameData.AI_INTERVAL * GameData.TICK_RATE)))

	# 開局 AI 即時決策（同離線 _run_ai 一致），之後每 60 ticks 一次。
	_run_ai()
	_next_ai_tick = ai_interval_ticks
	_pending_events.append_array(sim.drain_events())

	var start_body: Dictionary = {
		"start_at_server_t": 0.0,
		"time_limit": float(sim.state.time_limit),
		"overtime": float(sim.state.overtime),
		"snapshot_hz": float(GameData.TICK_RATE / float(_snapshot_every)),
	}
	for rec in _connections.values():
		if int(rec["seat_index"]) >= 0:
			_send_json(int(rec["peer_id"]), NetProtocol.S_MATCH_START, start_body, true)
	for v in _viewers():
		_send_snapshot_to(v["peer_id"], v["player_id"], true)
	if not _pending_events.is_empty():
		var early: Array = _pending_events
		_pending_events = []
		for v in _viewers():
			_send_events_to(v["peer_id"], v["player_id"], early, sim.step_count)
	print("[server] match start seats=%s time_limit=%s overtime=%s" % [str(_seat_kinds_summary()), str(sim.state.time_limit), str(sim.state.overtime)])
	_perf_reset_tick()
	_perf_last_wall_ms = Time.get_ticks_msec()


func _seat_kinds_summary() -> Array:
	var out: Array = []
	for i in range(SEAT_COUNT):
		var s: Dictionary = _seats[i]
		if str(s["kind"]) == "human" and not bool(s["ai_takeover"]):
			out.append("H")
		else:
			out.append("A:" + str(s["difficulty"]))
	return out


func _viewers() -> Array:
	var out: Array = []
	for rec in _connections.values():
		var si: int = int(rec["seat_index"])
		if si < 0 or si >= _seats.size():
			continue
		out.append({
			"peer_id": int(rec["peer_id"]),
			"seat": si,
			"player_id": str(_seats[si]["player_id"]),
		})
	return out


func _run_ai() -> void:
	if sim == null:
		return
	for p in sim.state.players:
		if p == null or not p.is_ai or not p.alive:
			continue
		var diff: String = str(p.difficulty)
		if diff == "" or not GameData.DIFFICULTY_LABELS.has(diff):
			diff = "normal"
		var acts: Array = GameAI.decide(sim, p.id, diff)
		for a in acts:
			if not (a is Dictionary):
				continue
			var res: Dictionary = sim.apply_action(p.id, a)
			if bool(res.get("ok", false)):
				action_log.append({
					"tick": sim.step_count, "seat": p.index, "action": a.duplicate(true),
					"source": "ai",
				})


func step_tick() -> void:
	if phase != "running" or sim == null:
		return
	if str(sim.state.status) != "running":
		_finish_match_server(sim.drain_events(), sim.step_count)
		return
	var perf_tick_t0: int = Time.get_ticks_usec()
	var ai_interval_ticks: int = maxi(1, int(round(GameData.AI_INTERVAL * GameData.TICK_RATE)))
	if sim.step_count >= _next_ai_tick:
		var perf_ai_t0: int = Time.get_ticks_usec()
		_run_ai()
		_perf_ai_usec += Time.get_ticks_usec() - perf_ai_t0
		_next_ai_tick += ai_interval_ticks
	var perf_step_t0: int = Time.get_ticks_usec()
	sim.step(GameData.FIXED_DT)
	_perf_step_usec += Time.get_ticks_usec() - perf_step_t0
	tick_count += 1
	var tick: int = sim.step_count
	var evs: Array = _pending_events
	_pending_events = []
	evs.append_array(sim.drain_events())
	_perf_ev_n += evs.size()

	if str(sim.state.status) != "running":
		_finish_match_server(evs, tick)
		return
	if tick % _snapshot_every == 0:
		for v in _viewers():
			_send_snapshot_to(v["peer_id"], v["player_id"], false)
	if not evs.is_empty():
		for v in _viewers():
			_send_events_to(v["peer_id"], v["player_id"], evs, tick)
	if _perf != null:
		_perf_emit_tick(perf_tick_t0, tick)
	_perf_reset_tick()


func _finish_match_server(evs: Array, tick: int) -> void:
	if phase != "running" or sim == null:
		return
	phase = "ended"
	match_finished = true
	_pending_events = []
	var ranks: Array = []
	for e in sim.state.rank:
		ranks.append({
			"seat": int(e.get("index", 0)),
			"rank": int(e.get("rank", 0)),
			"alive": bool(e.get("alive", false)),
			"hp": int(e.get("hp", 0)),
		})
	var winner_seat: int = -1
	if sim.state.winner != null:
		var wp = sim.find_player(str(sim.state.winner))
		if wp != null:
			winner_seat = wp.index
	var end_body: Dictionary = {
		"reason": str(sim.state.end_reason),
		"ended_at": float(sim.state.ended_at),
		"ranks": ranks,
		"winner_seat": winner_seat,
		"sim_tick": tick,
	}
	for v in _viewers():
		_send_snapshot_to(v["peer_id"], v["player_id"], true)
		if not evs.is_empty():
			_send_events_to(v["peer_id"], v["player_id"], evs, tick)
		_send_json(v["peer_id"], NetProtocol.S_MATCH_END, end_body, true)
	var delay: float = float(config.get("exit_delay", 2.0))
	if not is_finite(delay) or delay < 0.0:
		delay = 2.0
	_end_deadline_ms = Time.get_ticks_msec() + int(round(delay * 1000.0))
	print("[server] match end reason=%s winner_seat=%d tick=%d" % [str(sim.state.end_reason), winner_seat, tick])
	_perf_close({
		"end_reason": str(sim.state.end_reason),
		"winner_seat": winner_seat,
		"end_tick": tick,
		"ended_at": float(sim.state.ended_at),
	})


# ---------------------------------------------------------------------------
# Snapshots / events
# ---------------------------------------------------------------------------
func _send_snapshot_to(peer_id: int, player_id: String, reliable: bool) -> void:
	if endpoint == null or sim == null:
		return
	var perf_t0: int = Time.get_ticks_usec() if _perf != null else 0
	var snap: Dictionary = sim.snapshot_for(player_id)
	var bytes: PackedByteArray = SnapshotCodec.encode_snapshot(snap)
	if _perf != null:
		_perf_snap_usec += Time.get_ticks_usec() - perf_t0
		_perf_snap_bytes += bytes.size()
		if bytes.size() > _perf_snap_bytes_max:
			_perf_snap_bytes_max = bytes.size()
	if bytes.size() > NetProtocol.MAX_SNAPSHOT_PAYLOAD:
		snapshots_dropped += 1
		return
	# 大過 MTU 嘅 snapshot 用 reliable，避免 ENet unreliable 丟包／警告；細嘅照用 unreliable。
	var mode_reliable: bool = reliable or bytes.size() > SNAPSHOT_UNRELIABLE_MAX
	if endpoint.send(peer_id, NetProtocol.S_SNAPSHOT, bytes, mode_reliable) == OK:
		snapshots_sent += 1
		if _perf != null:
			_perf_snap_n += 1
			if mode_reliable:
				_perf_snap_reliable += 1


func _send_events_to(peer_id: int, player_id: String, events: Array, tick: int) -> void:
	if endpoint == null or sim == null:
		return
	var filtered: Array = sim.events_for(player_id, events)
	if filtered.is_empty():
		return
	_send_events_chunked(peer_id, filtered, tick)


func _send_events_chunked(peer_id: int, events: Array, tick: int) -> void:
	var bytes: PackedByteArray = SnapshotCodec.encode_events(events, tick)
	if bytes.size() <= NetProtocol.MAX_EVENTS_PAYLOAD:
		if endpoint.send(peer_id, NetProtocol.S_EVENTS, bytes, true) == OK:
			events_sent_batches += 1
		return
	if events.size() <= 1:
		return
	var mid: int = events.size() / 2
	_send_events_chunked(peer_id, events.slice(0, mid), tick)
	_send_events_chunked(peer_id, events.slice(mid), tick)


# ---------------------------------------------------------------------------
# Client messages
# ---------------------------------------------------------------------------
func _send_json(peer_id: int, msg_type: int, obj, reliable: bool = true) -> void:
	if endpoint == null:
		return
	endpoint.send(peer_id, msg_type, NetProtocol.encode_json(obj), reliable)


func _send_error(rec: Dictionary, code: String, message: String) -> void:
	_send_json(int(rec["peer_id"]), NetProtocol.S_ERROR, {"code": code, "message": message}, true)
	error_log.append({"peer": int(rec["peer_id"]), "code": code})


func _send_error_and_disconnect(rec: Dictionary, code: String, message: String) -> void:
	if bool(rec["disconnect_sent"]):
		return
	rec["disconnect_sent"] = true
	_send_error(rec, code, message)
	# 延遲少少先 disconnect，確保 client 收到 S_ERROR（可靠）之後先見到斷線。
	_disconnect_queue.append({"peer_id": int(rec["peer_id"]), "at_ms": Time.get_ticks_msec() + DISCONNECT_GRACE_MS})


func _disconnect_rec(rec: Dictionary, reason: String) -> void:
	if bool(rec.get("disconnect_sent", false)):
		return
	rec["disconnect_sent"] = true
	if endpoint != null:
		endpoint.disconnect_peer(int(rec["peer_id"]))


func _handle_ping(rec: Dictionary, payload: PackedByteArray) -> void:
	var obj = NetProtocol.decode_json(payload)
	var ct = 0
	if obj is Dictionary:
		var raw = obj.get("client_time_ms", 0)
		if raw is int or raw is float:
			ct = int(raw)
	_send_json(int(rec["peer_id"]), NetProtocol.S_PONG, {
		"client_time_ms": ct,
		"server_time_ms": Time.get_ticks_msec(),
	}, false)


func _handle_leave(rec: Dictionary, payload: PackedByteArray) -> void:
	var peer_id: int = int(rec["peer_id"])
	var si: int = int(rec["seat_index"])
	if si >= 0:
		var seat: Dictionary = _seats[si]
		if phase == "waiting":
			seat["peer_id"] = -1
			seat["ready"] = false
			seat["connected"] = false
			seat["options"] = {}
		elif phase == "running":
			if not bool(seat["ai_takeover"]):
				seat["peer_id"] = -1
				seat["connected"] = false
				_ai_takeover(seat, true, false)
			else:
				seat["peer_id"] = -1
				seat["connected"] = false
				_broadcast_seat_state(seat)
	rec["seat_index"] = -1
	rec["left"] = true
	_connections.erase(peer_id)
	if endpoint != null:
		endpoint.disconnect_peer(peer_id)


func _on_peer_disconnected(peer_id: int, now: int) -> void:
	if not _connections.has(peer_id):
		return
	var rec: Dictionary = _connections[peer_id]
	_connections.erase(peer_id)
	if bool(rec.get("left", false)):
		return
	var si: int = int(rec["seat_index"])
	if si < 0:
		return
	var seat: Dictionary = _seats[si]
	if phase == "waiting":
		if int(seat["peer_id"]) == peer_id:
			seat["peer_id"] = -1
			seat["ready"] = false
			seat["connected"] = false
			seat["options"] = {}
			_broadcast_seat_state(seat)
	elif phase == "running":
		if bool(seat["ai_takeover"]):
			if int(seat["peer_id"]) == peer_id:
				seat["peer_id"] = -1
				seat["connected"] = false
				_broadcast_seat_state(seat)
		else:
			seat["peer_id"] = -1
			seat["connected"] = false
			print("[server] seat %d disconnected -> AI takeover" % si)
			_ai_takeover(seat, true, false)


func _handle_action(rec: Dictionary, payload: PackedByteArray) -> void:
	var obj = NetProtocol.decode_json(payload)
	if not (obj is Dictionary):
		_send_action_result(rec, 0, false, "badSchema")
		return
	var seq_v = obj.get("seq", null)
	var seq: int = NetProtocol.int_of(seq_v, 1, 2147483647)
	if seq == NetProtocol.INVALID_INT:
		_send_action_result(rec, 0, false, "badSchema")
		return
	if phase != "running" or sim == null:
		_send_action_result(rec, seq, false, "notRunning")
		return
	if not bool(rec["hello"]) or int(rec["seat_index"]) < 0:
		_send_action_result(rec, seq, false, "notRunning")
		return
	var seat: Dictionary = _seats[int(rec["seat_index"])]
	if bool(seat["ai_takeover"]):
		_send_action_result(rec, seq, false, "notRunning")
		return
	if seq <= int(rec["last_action_seq"]):
		_send_action_result(rec, seq, false, "stale")
		return
	rec["last_action_seq"] = seq
	var now: int = Time.get_ticks_msec()
	var times: Array = rec["action_times"]
	var kept: Array = []
	for t in times:
		if now - int(t) < 1000:
			kept.append(int(t))
	kept.append(now)
	rec["action_times"] = kept
	if kept.size() > MAX_ACTIONS_PER_SEC:
		_reject(rec, seq, "rate_limited", null)
		_send_action_result(rec, seq, false, "rate_limited")
		return
	var parsed: Dictionary = _validate_action(obj, seq)
	if not bool(parsed.get("ok", false)):
		_reject(rec, seq, str(parsed.get("reason", "badSchema")), null)
		_send_action_result(rec, seq, false, str(parsed.get("reason", "badSchema")))
		return
	var action: Dictionary = parsed["action"]
	var res: Dictionary = sim.apply_action(str(seat["player_id"]), action)
	_pending_events.append_array(sim.drain_events())
	if bool(res.get("ok", false)):
		action_log.append({
			"tick": sim.step_count, "seat": int(seat["index"]), "seq": seq,
			"action": action.duplicate(true), "source": "human",
		})
		_send_action_result(rec, seq, true, "")
	else:
		var reason: String = str(res.get("reason", "notFound"))
		_reject(rec, seq, reason, action)
		_send_action_result(rec, seq, false, reason)


func _reject(rec: Dictionary, seq: int, reason: String, action) -> void:
	rejected_log.append({
		"peer": int(rec["peer_id"]), "seat": int(rec["seat_index"]), "seq": seq,
		"reason": reason, "action": action,
	})


func _send_action_result(rec: Dictionary, seq: int, ok: bool, reason: String) -> void:
	var own_gold: int = 0
	var own_income: int = 0
	var si: int = int(rec["seat_index"])
	if sim != null and si >= 0 and si < _seats.size():
		var p = sim.find_player(str(_seats[si]["player_id"]))
		if p != null:
			own_gold = int(p.gold)
			own_income = int(p.income)
	_send_json(int(rec["peer_id"]), NetProtocol.S_ACTION_RESULT, {
		"seq": seq, "ok": ok, "reason": reason,
		"sim_tick": sim.step_count if sim != null else 0,
		"own_gold": own_gold, "own_income": own_income,
	}, true)


func _validate_action(obj: Dictionary, seq: int) -> Dictionary:
	var kind_v = obj.get("kind", null)
	if not (kind_v is String):
		return {"ok": false, "reason": "badSchema"}
	var kind: String = str(kind_v)
	if not GameData.ACTIONS.has(kind):
		return {"ok": false, "reason": "badSchema"}
	var allowed: Array = ["seq", "kind"]
	match kind:
		"build":
			allowed.append_array(["tower_type", "col", "row"])
		"upgrade", "sell":
			allowed.append("tower_id")
		"summon":
			allowed.append_array(["monster_type", "target"])
		"upgradeMonster":
			allowed.append("monster_type")
		_:
			return {"ok": false, "reason": "badSchema"}
	for key in obj.keys():
		if not (key is String) or not allowed.has(str(key)):
			return {"ok": false, "reason": "badSchema"}

	var action: Dictionary = {"kind": kind}
	match kind:
		"build":
			var tt = obj.get("tower_type", null)
			if not (tt is String) or not GameData.TOWERS.has(str(tt)):
				return {"ok": false, "reason": "badSchema"}
			var col: int = NetProtocol.int_of(obj.get("col", null), 0, GameData.COLS - 1)
			var row: int = NetProtocol.int_of(obj.get("row", null), 0, GameData.ROWS - 1)
			if col == NetProtocol.INVALID_INT or row == NetProtocol.INVALID_INT:
				return {"ok": false, "reason": "badSchema"}
			action["tower_type"] = str(tt)
			action["col"] = col
			action["row"] = row
		"upgrade", "sell":
			var tid: int = NetProtocol.int_of(obj.get("tower_id", null), 1, 2147483647)
			if tid == NetProtocol.INVALID_INT:
				return {"ok": false, "reason": "badSchema"}
			action["tower_id"] = tid
		"summon":
			var mt = obj.get("monster_type", null)
			if not (mt is String) or not GameData.MONSTERS.has(str(mt)):
				return {"ok": false, "reason": "badSchema"}
			action["monster_type"] = str(mt)
			if obj.has("target") and obj["target"] != null:
				var target = obj["target"]
				if not (target is String):
					return {"ok": false, "reason": "badSchema"}
				var ts: String = str(target)
				if ts != "":
					var known: bool = false
					for f in GameData.FACTIONS:
						if str(f["id"]) == ts:
							known = true
							break
					if not known:
						return {"ok": false, "reason": "badSchema"}
					action["target"] = ts
		"upgradeMonster":
			var mt2 = obj.get("monster_type", null)
			if not (mt2 is String) or not GameData.MONSTERS.has(str(mt2)):
				return {"ok": false, "reason": "badSchema"}
			action["monster_type"] = str(mt2)
	return {"ok": true, "action": action}
