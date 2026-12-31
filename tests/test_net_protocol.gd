extends SceneTree
## Net protocol framing / JSON / rules_hash 單元測試。
## 執行：Godot --headless --path <project> -s res://tests/test_net_protocol.gd

const NetProtocol = preload("res://scripts/net/protocol.gd")

var _checks: int = 0
var _failures: Array = []


func _check(cond: bool, label: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(label)


func _initialize() -> void:
	print("== test_net_protocol ==")
	_test_framing()
	_test_framing_errors()
	_test_json()
	_test_int_of()
	_test_rules_hash()
	_test_caps()
	if _failures.is_empty():
		print("ALL TESTS PASSED (%d checks)" % _checks)
		quit(0)
	else:
		print("TESTS FAILED: %d failures / %d checks" % [_failures.size(), _checks])
		for f in _failures:
			print("  FAIL: " + str(f))
		quit(1)


func _test_framing() -> void:
	var payload := PackedByteArray([1, 2, 3, 250])
	var framed: PackedByteArray = NetProtocol.frame(NetProtocol.C_ACTION, payload)
	_check(framed.size() == 4 + 1 + payload.size(), "frame size")
	# length prefix little-endian = type + payload
	_check(framed[0] == 5 and framed[1] == 0 and framed[2] == 0 and framed[3] == 0, "length prefix")
	_check(framed[4] == NetProtocol.C_ACTION, "type byte")
	_check(framed[5] == 1 and framed[8] == 250, "payload bytes")
	var r: Dictionary = NetProtocol.unframe_packet(framed)
	_check(bool(r.get("ok", false)), "unframe ok")
	_check(int(r.get("type", -1)) == NetProtocol.C_ACTION, "unframe type")
	_check(r.get("payload", PackedByteArray()) == payload, "unframe payload")
	# empty payload
	var f2: PackedByteArray = NetProtocol.frame(NetProtocol.C_PING, PackedByteArray())
	_check(f2.size() == 5, "empty frame size")
	var r2: Dictionary = NetProtocol.unframe_packet(f2)
	_check(bool(r2.get("ok", false)) and r2["payload"].size() == 0, "empty payload roundtrip")


func _test_framing_errors() -> void:
	var short := NetProtocol.unframe_packet(PackedByteArray([1, 2]))
	_check(not bool(short.get("ok", true)) and str(short.get("error", "")) == "short", "short frame")
	# length 0 (type missing)
	var zero := PackedByteArray([0, 0, 0, 0])
	var r0 := NetProtocol.unframe_packet(zero)
	_check(not bool(r0.get("ok", true)), "zero length rejected")
	# length mismatch (declares 5 but only 2 following)
	var bad := PackedByteArray([5, 0, 0, 0, 1, 2])
	var r1 := NetProtocol.unframe_packet(bad)
	_check(not bool(r1.get("ok", true)) and str(r1.get("error", "")) == "lengthMismatch", "length mismatch")
	# too large control frame
	var huge_len: int = NetProtocol.MAX_CONTROL_PAYLOAD + 10
	var buf := StreamPeerBuffer.new()
	buf.big_endian = false
	buf.put_u8(huge_len & 0xFF)
	buf.put_u8((huge_len >> 8) & 0xFF)
	buf.put_u8((huge_len >> 16) & 0xFF)
	buf.put_u8((huge_len >> 24) & 0xFF)
	var payload := PackedByteArray()
	payload.resize(huge_len - 1)
	buf.put_data(payload)
	buf.put_u8(NetProtocol.C_PING)
	var r2 := NetProtocol.unframe_packet(buf.data_array)
	_check(not bool(r2.get("ok", true)) and str(r2.get("error", "")) == "tooLarge", "tooLarge control frame")


func _test_json() -> void:
	var obj := {"a": 1, "b": "hello", "c": [1, 2, 3], "d": {"x": true}}
	var enc: PackedByteArray = NetProtocol.encode_json(obj)
	var dec = NetProtocol.decode_json(enc)
	_check(dec is Dictionary, "json decode dict")
	_check(int(dec.get("a", 0)) == 1 and str(dec.get("b", "")) == "hello", "json values")
	_check(dec.get("c", []).size() == 3 and bool(dec.get("d", {}).get("x", false)), "json nested")
	# non-dict rejects
	_check(NetProtocol.decode_json("[1,2]".to_utf8_buffer()) == null, "json array rejected")
	_check(NetProtocol.decode_json("not json".to_utf8_buffer()) == null, "json garbage rejected")
	var empty_dec = NetProtocol.decode_json(PackedByteArray())
	_check(empty_dec is Dictionary and empty_dec.is_empty(), "json empty -> empty dict")


func _test_int_of() -> void:
	_check(NetProtocol.int_of(5, 0, 10) == 5, "int_of int")
	_check(NetProtocol.int_of(5.0, 0, 10) == 5, "int_of integral float")
	_check(NetProtocol.int_of(5.5, 0, 10) == NetProtocol.INVALID_INT, "int_of fraction rejected")
	_check(NetProtocol.int_of(11, 0, 10) == NetProtocol.INVALID_INT, "int_of high rejected")
	_check(NetProtocol.int_of(-1, 0, 10) == NetProtocol.INVALID_INT, "int_of low rejected")
	_check(NetProtocol.int_of(true, 0, 10) == NetProtocol.INVALID_INT, "int_of bool rejected")
	_check(NetProtocol.int_of("5", 0, 10) == NetProtocol.INVALID_INT, "int_of string rejected")
	_check(NetProtocol.int_of(null, 0, 10) == NetProtocol.INVALID_INT, "int_of null rejected")
	_check(NetProtocol.int_of(NAN, 0, 10) == NetProtocol.INVALID_INT, "int_of NaN rejected")
	_check(NetProtocol.int_of(INF, 0, 10) == NetProtocol.INVALID_INT, "int_of INF rejected")
	_check(NetProtocol.int_of(10, 0, 10) == 10, "int_of high bound inclusive")


func _test_rules_hash() -> void:
	var h1: String = NetProtocol.rules_hash()
	var h2: String = NetProtocol.rules_hash()
	_check(h1 == h2, "rules_hash deterministic")
	_check(h1.begins_with("sha256:") and h1.length() == 7 + 64, "rules_hash format")
	_check(NetProtocol.PROTOCOL_VER == 1, "protocol ver")
	_check(NetProtocol.type_name(NetProtocol.C_HELLO) == "C_HELLO", "type name")
	_check(NetProtocol.type_name(0x7F) == "0x7f", "unknown type name")
	_check(NetProtocol.payload_cap(NetProtocol.C_ACTION) == NetProtocol.MAX_ACTION_PAYLOAD, "action cap")
	_check(NetProtocol.payload_cap(NetProtocol.S_SNAPSHOT) == NetProtocol.MAX_SNAPSHOT_PAYLOAD, "snapshot cap")
	_check(NetProtocol.payload_cap(NetProtocol.S_MATCH_END) == NetProtocol.MAX_CONTROL_PAYLOAD, "control cap")


func _test_caps() -> void:
	_check(NetProtocol.MAX_CONTROL_PAYLOAD == 4096, "control cap value")
	_check(NetProtocol.MAX_ACTION_PAYLOAD == 256, "action cap value")
	_check(NetProtocol.MAX_SNAPSHOT_PAYLOAD == 65536, "snapshot cap value")
	_check(NetProtocol.MAX_EVENTS_PAYLOAD == 16384, "events cap value")
	# frame/unframe of max action payload
	var p := PackedByteArray()
	p.resize(NetProtocol.MAX_ACTION_PAYLOAD)
	var f: PackedByteArray = NetProtocol.frame(NetProtocol.C_ACTION, p)
	_check(f.size() == 5 + NetProtocol.MAX_ACTION_PAYLOAD, "max action frame")
	var r: Dictionary = NetProtocol.unframe_packet(f)
	_check(bool(r.get("ok", false)) and r["payload"].size() == NetProtocol.MAX_ACTION_PAYLOAD, "max action unframe")
