extends RefCounted
## Slice 1 直連 client：ENet ↔ NetProtocol ↔ 業務 queue。
## 唔用 signal；main.gd／test 每 frame 叫 poll()，再讀 queue。

const NetProtocol = preload("res://scripts/net/protocol.gd")
const SnapshotCodec = preload("res://scripts/net/snapshot_codec.gd")
const EnetEndpoint = preload("res://scripts/net/enet_endpoint.gd")

const STATE_IDLE := "idle"
const STATE_CONNECTING := "connecting"
const STATE_HANDSHAKING := "handshaking"
const STATE_LOBBY := "lobby"
const STATE_PLAYING := "playing"
const STATE_ENDED := "ended"
const STATE_CLOSED := "closed"

const CONNECT_TIMEOUT_MS := 8000
const HELLO_TIMEOUT_MS := 8000
const SNAPSHOT_STALE_MS := 2000
const PING_INTERVAL_MS := 1000

var state: String = STATE_IDLE
var endpoint = null
var host: String = ""
var port: int = 0
var options: Dictionary = {}
var client_version: String = ""
var match_id: String = ""
var join_token: String = ""

var seat: int = -1
var player_id: String = ""
var hello_ok: Dictionary = {}
var match_start: Dictionary = {}
var match_end: Dictionary = {}
var server_shutdown: Dictionary = {}
var last_error: String = ""
var error_code: String = ""
var rtt_ms: int = -1

var snapshots: Array = []
var latest_snapshot: Dictionary = {}
var events_queue: Array = []
var action_results: Array = []
var seat_states: Array = []
var errors_queue: Array = []
var snapshots_received: int = 0
var events_received: int = 0
var resync_count: int = 0
## 內檢用：最近一個 snapshot payload 大細（bytes）同累計收到嘅 snapshot bytes。
var last_snapshot_bytes: int = 0
var snapshot_bytes_received: int = 0
var _resync_pending: bool = false

var _seq: int = 0
var _hello_sent: bool = false
var _deadline_ms: int = 0
var _last_snapshot_ms: int = 0
var _last_ping_ms: int = 0
var _ping_sent_ms: int = -1


func connect_to(p_host: String, p_port: int, p_options: Dictionary = {}, p_version: String = "") -> int:
	close()
	endpoint = EnetEndpoint.new()
	host = p_host
	port = p_port
	options = p_options.duplicate(true) if p_options is Dictionary else {}
	client_version = p_version
	seat = -1
	player_id = ""
	hello_ok = {}
	match_start = {}
	match_end = {}
	server_shutdown = {}
	last_error = ""
	error_code = ""
	rtt_ms = -1
	snapshots = []
	latest_snapshot = {}
	events_queue = []
	action_results = []
	seat_states = []
	errors_queue = []
	snapshots_received = 0
	events_received = 0
	resync_count = 0
	last_snapshot_bytes = 0
	snapshot_bytes_received = 0
	_resync_pending = false
	_seq = 0
	_hello_sent = false
	_ping_sent_ms = -1
	var err: int = endpoint.connect_to(p_host, p_port)
	if err != OK:
		state = STATE_CLOSED
		last_error = "connect_failed"
		error_code = "connect_failed"
		return err
	state = STATE_CONNECTING
	_deadline_ms = Time.get_ticks_msec() + CONNECT_TIMEOUT_MS
	return OK


## 距離對上一個 snapshot 幾耐（ms）；未收到過回傳 -1。
func snapshot_age_ms() -> int:
	if _last_snapshot_ms <= 0:
		return -1
	return Time.get_ticks_msec() - _last_snapshot_ms


func close() -> void:
	if endpoint != null:
		endpoint.close()
	endpoint = null
	if state != STATE_IDLE and state != STATE_CLOSED:
		state = STATE_CLOSED


func poll() -> void:
	if endpoint == null or state == STATE_IDLE or state == STATE_CLOSED:
		return
	var now: int = Time.get_ticks_msec()
	var events: Array = endpoint.poll()
	# 先收 packet 再處理 disconnect：server 送完 S_ERROR 之後即刻 disconnect，
	# 要俾 client 睇到個錯誤碼（rules_mismatch / match_full 等）。
	for pkt in endpoint.receive():
		_handle_packet(pkt, now)
		if endpoint == null or state == STATE_CLOSED:
			return
	for ev in events:
		if ev.get("kind", "") == "disconnected":
			_on_transport_lost("disconnected")
			return
	var st: int = endpoint.status()
	if state == STATE_CONNECTING:
		if st == MultiplayerPeer.CONNECTION_CONNECTED:
			if not _hello_sent:
				_send_hello()
		elif st == MultiplayerPeer.CONNECTION_DISCONNECTED:
			_fail("connect_failed", "connect_failed")
			return
		if now > _deadline_ms:
			_fail("connect_timeout", "connect_timeout")
			return
	elif state == STATE_HANDSHAKING:
		if st == MultiplayerPeer.CONNECTION_DISCONNECTED:
			_fail("disconnected", "disconnected")
			return
		if now > _deadline_ms:
			_fail("hello_timeout", "hello_timeout")
			return
	else:
		if st == MultiplayerPeer.CONNECTION_DISCONNECTED:
			_on_transport_lost("disconnected")
			return

	if state == STATE_PLAYING or state == STATE_LOBBY:
		if now - _last_ping_ms >= PING_INTERVAL_MS:
			_last_ping_ms = now
			_ping_sent_ms = now
			endpoint.send(1, NetProtocol.C_PING, NetProtocol.encode_json({"client_time_ms": now}), false)
		if state == STATE_PLAYING and snapshots_received > 0:
			if not _resync_pending and now - _last_snapshot_ms > SNAPSHOT_STALE_MS:
				request_resync()


func _send_hello() -> void:
	_hello_sent = true
	state = STATE_HANDSHAKING
	_deadline_ms = Time.get_ticks_msec() + HELLO_TIMEOUT_MS
	var hello: Dictionary = {
		"protocol_ver": NetProtocol.PROTOCOL_VER,
		"match_id": match_id,
		"join_token": join_token,
		"rules_hash": NetProtocol.rules_hash(),
		"client_version": client_version,
		"options": options,
	}
	endpoint.send(1, NetProtocol.C_HELLO, NetProtocol.encode_json(hello), true)


func _handle_packet(pkt: Dictionary, now: int) -> void:
	var msg_type: int = int(pkt.get("type", -1))
	var payload: PackedByteArray = pkt.get("payload", PackedByteArray())
	match msg_type:
		NetProtocol.S_HELLO_OK:
			var obj = NetProtocol.decode_json(payload)
			if not (obj is Dictionary):
				return
			var s: int = NetProtocol.int_of(obj.get("seat", -1), 0, 3)
			var fid: String = str(obj.get("faction_id", ""))
			if s == NetProtocol.INVALID_INT or str(GameData.FACTIONS[s]["id"]) != fid:
				_fail("bad_hello_ok", "bad_hello_ok")
				return
			seat = s
			player_id = fid
			hello_ok = obj
			state = STATE_LOBBY
		NetProtocol.S_ERROR:
			var obj2 = NetProtocol.decode_json(payload)
			if not (obj2 is Dictionary):
				obj2 = {}
			var code: String = str(obj2.get("code", "error"))
			last_error = str(obj2.get("message", code))
			error_code = code
			errors_queue.append(obj2)
			if code in ["bad_token", "expired_token", "rules_mismatch", "version_mismatch",
					"match_full", "replaced", "protocol_error", "bad_hello"]:
				state = STATE_CLOSED
				if endpoint != null:
					endpoint.close()
		NetProtocol.S_MATCH_START:
			var obj3 = NetProtocol.decode_json(payload)
			if obj3 is Dictionary:
				match_start = obj3
				if state == STATE_LOBBY:
					state = STATE_PLAYING
					_last_snapshot_ms = now
		NetProtocol.S_SNAPSHOT:
			var snap: Dictionary = SnapshotCodec.decode_snapshot(payload)
			if snap.is_empty():
				return
			if player_id != "" and str(snap.get("viewer", "")) != player_id:
				return
			if not latest_snapshot.is_empty() and int(snap.get("tick", 0)) < int(latest_snapshot.get("tick", 0)):
				return
			latest_snapshot = snap
			snapshots.append(snap)
			snapshots_received += 1
			last_snapshot_bytes = payload.size()
			snapshot_bytes_received += payload.size()
			_last_snapshot_ms = now
			_resync_pending = false
			if state == STATE_LOBBY:
				state = STATE_PLAYING
		NetProtocol.S_EVENTS:
			var batch: Dictionary = SnapshotCodec.decode_events(payload)
			if batch.is_empty():
				return
			events_queue.append(batch)
			events_received += int(batch.get("events", []).size())
		NetProtocol.S_ACTION_RESULT:
			var obj4 = NetProtocol.decode_json(payload)
			if obj4 is Dictionary:
				action_results.append(obj4)
		NetProtocol.S_SEAT_STATE:
			var obj5 = NetProtocol.decode_json(payload)
			if obj5 is Dictionary:
				seat_states.append(obj5)
		NetProtocol.S_AI_TAKEOVER:
			var obj6 = NetProtocol.decode_json(payload)
			if obj6 is Dictionary:
				seat_states.append(obj6)
		NetProtocol.S_MATCH_END:
			var obj7 = NetProtocol.decode_json(payload)
			if obj7 is Dictionary:
				match_end = obj7
				state = STATE_ENDED
		NetProtocol.S_SERVER_SHUTDOWN:
			var obj8 = NetProtocol.decode_json(payload)
			if obj8 is Dictionary:
				server_shutdown = obj8
				last_error = str(obj8.get("reason", "server_shutdown"))
				error_code = "server_shutdown"
		NetProtocol.S_PONG:
			var obj9 = NetProtocol.decode_json(payload)
			if obj9 is Dictionary:
				var t = obj9.get("client_time_ms", null)
				if t is int or t is float:
					rtt_ms = maxi(0, now - int(t))
				if _ping_sent_ms >= 0:
					_ping_sent_ms = -1
		_:
			pass


func _fail(code: String, message: String) -> void:
	last_error = message
	error_code = code
	state = STATE_CLOSED
	if endpoint != null:
		endpoint.close()
		endpoint = null


func _on_transport_lost(code: String) -> void:
	last_error = code
	if error_code == "":
		error_code = code
	state = STATE_CLOSED
	if endpoint != null:
		endpoint.close()
		endpoint = null


func send_ready() -> bool:
	if state != STATE_LOBBY or endpoint == null:
		return false
	return endpoint.send(1, NetProtocol.C_READY, NetProtocol.encode_json({}), true) == OK


## 回 seq；-1 表示未連線／未開局／payload 太大。
func send_action(action: Dictionary) -> int:
	if state != STATE_PLAYING or endpoint == null:
		return -1
	var payload_action: Dictionary = action.duplicate(true)
	_seq += 1
	payload_action["seq"] = _seq
	var bytes: PackedByteArray = NetProtocol.encode_json(payload_action)
	if bytes.size() > NetProtocol.MAX_ACTION_PAYLOAD:
		return -1
	var err: int = endpoint.send(1, NetProtocol.C_ACTION, bytes, true)
	if err != OK:
		return -1
	return _seq


func request_resync() -> void:
	if state != STATE_PLAYING or endpoint == null or _resync_pending:
		return
	if endpoint.send(1, NetProtocol.C_RESYNC_REQUEST, NetProtocol.encode_json({}), true) == OK:
		_resync_pending = true
		resync_count += 1


func send_leave(reason: String = "leave") -> void:
	if endpoint != null and state != STATE_CLOSED and state != STATE_IDLE:
		endpoint.send(1, NetProtocol.C_LEAVE, NetProtocol.encode_json({"reason": reason}), true)


func drain_snapshots() -> Array:
	var out: Array = snapshots
	snapshots = []
	return out


func drain_events() -> Array:
	var out: Array = events_queue
	events_queue = []
	return out


func drain_action_results() -> Array:
	var out: Array = action_results
	action_results = []
	return out


func drain_seat_states() -> Array:
	var out: Array = seat_states
	seat_states = []
	return out


func drain_errors() -> Array:
	var out: Array = errors_queue
	errors_queue = []
	return out
