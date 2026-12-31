extends RefCounted
## Slice 1 線上協議：封包 framing、message type、JSON control helper。
## 規格見 docs/online-architecture.md §5.4 / 附錄 A。
## 注意：呢個檔案唔用 class_name（避免 headless 未 import 時 global class cache 未更新）；
## 其他 script 用 `const NetProtocol = preload("res://scripts/net/protocol.gd")`。

const PROTOCOL_VER := 1

# --- Client → Server ---
const C_HELLO := 0x01
const C_READY := 0x02
const C_ACTION := 0x10
const C_CANCEL_ACTION := 0x11
const C_PING := 0x20
const C_LEAVE := 0x21
const C_ACK_SNAPSHOT := 0x22
const C_RESYNC_REQUEST := 0x30

# --- Server → Client ---
const S_HELLO_OK := 0x81
const S_ERROR := 0x82
const S_MATCH_START := 0x83
const S_SNAPSHOT := 0x84
const S_EVENTS := 0x85
const S_ACTION_RESULT := 0x86
const S_SEAT_STATE := 0x87
const S_MATCH_END := 0x88
const S_REWARD := 0x89
const S_AI_TAKEOVER := 0x8A
const S_SERVER_SHUTDOWN := 0x8B
const S_PONG := 0xA0

const MAX_CONTROL_PAYLOAD := 4096
const MAX_HELLO_PAYLOAD := 4096
const MAX_ACTION_PAYLOAD := 256
const MAX_SNAPSHOT_PAYLOAD := 65536
const MAX_EVENTS_PAYLOAD := 16384
const MAX_FRAME_BYTES := 4 + 1 + MAX_SNAPSHOT_PAYLOAD

const TYPE_NAMES := {
	C_HELLO: "C_HELLO", C_READY: "C_READY", C_ACTION: "C_ACTION",
	C_CANCEL_ACTION: "C_CANCEL_ACTION", C_PING: "C_PING", C_LEAVE: "C_LEAVE",
	C_ACK_SNAPSHOT: "C_ACK_SNAPSHOT", C_RESYNC_REQUEST: "C_RESYNC_REQUEST",
	S_HELLO_OK: "S_HELLO_OK", S_ERROR: "S_ERROR", S_MATCH_START: "S_MATCH_START",
	S_SNAPSHOT: "S_SNAPSHOT", S_EVENTS: "S_EVENTS", S_ACTION_RESULT: "S_ACTION_RESULT",
	S_SEAT_STATE: "S_SEAT_STATE", S_MATCH_END: "S_MATCH_END", S_REWARD: "S_REWARD",
	S_AI_TAKEOVER: "S_AI_TAKEOVER", S_SERVER_SHUTDOWN: "S_SERVER_SHUTDOWN", S_PONG: "S_PONG",
}


static func payload_cap(msg_type: int) -> int:
	match msg_type:
		C_ACTION:
			return MAX_ACTION_PAYLOAD
		C_HELLO:
			return MAX_HELLO_PAYLOAD
		S_SNAPSHOT:
			return MAX_SNAPSHOT_PAYLOAD
		S_EVENTS:
			return MAX_EVENTS_PAYLOAD
		_:
			return MAX_CONTROL_PAYLOAD


static func type_name(msg_type: int) -> String:
	return str(TYPE_NAMES.get(msg_type, "0x%02x" % msg_type))


## 封包：uint32 length_le（type+payload bytes）| uint8 type | payload。
static func frame(msg_type: int, payload: PackedByteArray) -> PackedByteArray:
	var length: int = 1 + payload.size()
	var buf := StreamPeerBuffer.new()
	buf.big_endian = false
	buf.put_u32(length)
	buf.put_u8(msg_type)
	if payload.size() > 0:
		buf.put_data(payload)
	return buf.data_array


## 反封包：回 {ok, type, payload, error}。一個 ENet packet 必須剛好一個 frame。
static func unframe_packet(data: PackedByteArray) -> Dictionary:
	if data.size() < 5:
		return {"ok": false, "error": "short"}
	var length: int = data.decode_u32(0)
	if length < 1:
		return {"ok": false, "error": "badLength"}
	if data.size() != 4 + length:
		return {"ok": false, "error": "lengthMismatch"}
	var msg_type: int = int(data[4])
	if length - 1 > payload_cap(msg_type):
		return {"ok": false, "error": "tooLarge"}
	var payload := PackedByteArray()
	if length > 1:
		payload = data.slice(5, 4 + length)
	return {"ok": true, "type": msg_type, "payload": payload}


static func encode_json(obj) -> PackedByteArray:
	return JSON.stringify(obj).to_utf8_buffer()


## 失敗（非 JSON object）回 null。
static func decode_json(payload: PackedByteArray):
	if payload.size() == 0:
		return {}
	var parser := JSON.new()
	if parser.parse(payload.get_string_from_utf8()) != OK:
		return null
	var parsed = parser.data
	if parsed is Dictionary:
		return parsed
	return null


const INVALID_INT := -2147483647


static func int_of(value, lo: int, hi: int) -> int:
	# JSON 數字會變 float：只接受真正整數值；bool 唔接受。
	if value is int:
		if value < lo or value > hi:
			return INVALID_INT
		return int(value)
	if value is float:
		if is_nan(value) or is_inf(value):
			return INVALID_INT
		if value != floor(value):
			return INVALID_INT
		if value < float(lo) or value > float(hi):
			return INVALID_INT
		return int(value)
	return INVALID_INT


static var _rules_cache: String = ""


## 兩邊要一致嘅規則指紋（Slice 1 未有 backend 簽 token；用嚟擋版本唔夾嘅 client）。
static func rules_hash() -> String:
	if _rules_cache != "":
		return _rules_cache
	var payload: Dictionary = {
		"protocol_ver": PROTOCOL_VER,
		"tower_ids": GameData.TOWER_ORDER,
		"monster_ids": GameData.MONSTER_ORDER,
		"constants": [
			GameData.START_GOLD, GameData.BASE_INCOME, GameData.INCOME_TICK,
			GameData.INCOME_TICK_FAST, GameData.INCOME_FAST_AT, GameData.START_HP,
			GameData.MATCH_TIME_LIMIT, GameData.OVERTIME_DURATION, GameData.SUMMON_LOCK, GameData.DECK_SIZE,
			GameData.MAX_STARS, GameData.MAX_LEVEL, GameData.SELL_REFUND,
			GameData.BASE_WAVE_INTERVAL, GameData.BASE_WAVE_FIRST, GameData.BASE_WAVE_COUNT,
			GameData.BASE_WAVE_HP_START, GameData.BASE_WAVE_HP_GROWTH,
			GameData.BASE_WAVE_ARMOR_EVERY, GameData.BASE_WAVE_SPEED_GROWTH,
			GameData.BASE_WAVE_SPEED_CAP, GameData.BASE_WAVE_LEAK_EVERY,
			GameData.BASE_WAVE_LEAK_CAP_BONUS, GameData.BASE_WAVE_BOUNTY_SCALE,
			GameData.BASE_WAVE_BOUNTY_GROWTH,
			GameData.AI_INTERVAL, GameData.TICK_RATE,
		],
		"base_wave_specials": GameData.BASE_WAVE_SPECIALS,
		"factions": GameData.FACTIONS.map(func(f): return str(f.get("id", ""))),
	}
	var canonical: String = JSON.stringify(payload)
	_rules_cache = "sha256:" + canonical.sha256_text()
	return _rules_cache
