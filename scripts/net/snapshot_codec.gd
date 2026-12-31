extends RefCounted
## Slice 1 snapshot／events 二進位編解碼（little-endian，附錄 A 嘅實作版）。
## 所有 decode 都做長度／數量上限檢查；格式唔啱回 {}（唔會 crash）。

const VERSION := 3
const MAX_STR := 512
const MAX_RANKS := 8
const MAX_PLAYERS := 8
const MAX_TOWERS := 512
const MAX_MONSTERS := 2048
const MAX_VALUE_DEPTH := 8


class Writer extends RefCounted:
	var buf: PackedByteArray = PackedByteArray()
	var length: int = 0

	func _init() -> void:
		buf.resize(256)

	func _grow(n: int) -> int:
		var o: int = length
		if o + n > buf.size():
			var new_size: int = maxi(buf.size() * 2, o + n + 256)
			buf.resize(new_size)
		length = o + n
		return o

	func u8(v: int) -> void:
		var o: int = _grow(1)
		buf[o] = clampi(v, 0, 255)

	func u16(v: int) -> void:
		var o: int = _grow(2)
		buf.encode_u16(o, clampi(v, 0, 65535))

	func u32(v: int) -> void:
		var o: int = _grow(4)
		buf.encode_u32(o, int(v) & 0xFFFFFFFF)

	func i32(v: int) -> void:
		var o: int = _grow(4)
		buf.encode_s32(o, clampi(v, -2147483648, 2147483647))

	func f32(v: float) -> void:
		var o: int = _grow(4)
		buf.encode_float(o, v)

	func boolean(v: bool) -> void:
		u8(1 if v else 0)

	func text(s: String) -> void:
		var b: PackedByteArray = s.to_utf8_buffer()
		if b.size() > 65535:
			b = b.slice(0, 65535)
		u16(b.size())
		if b.size() > 0:
			var o: int = _grow(b.size())
			for i in range(b.size()):
				buf[o + i] = b[i]

	func value(v, depth: int = 0) -> void:
		if depth > MAX_VALUE_DEPTH:
			u8(0)
			return
		if v == null:
			u8(0)
		elif v is bool:
			u8(2 if v else 1)
		elif v is int:
			u8(3)
			i32(v)
		elif v is float:
			u8(4)
			f32(v)
		elif v is String or v is StringName:
			u8(5)
			text(str(v))
		elif v is Array or v is PackedStringArray or v is PackedInt32Array or v is PackedFloat32Array:
			u8(6)
			var arr: Array = Array(v)
			u16(mini(arr.size(), 4096))
			for i in range(mini(arr.size(), 4096)):
				value(arr[i], depth + 1)
		elif v is Dictionary:
			u8(7)
			var keys: Array = v.keys()
			u16(mini(keys.size(), 1024))
			for i in range(mini(keys.size(), 1024)):
				text(str(keys[i]))
				value(v[keys[i]], depth + 1)
		else:
			u8(0)

	func data() -> PackedByteArray:
		return buf.slice(0, length)


class Reader extends RefCounted:
	var buf: PackedByteArray
	var pos: int = 0
	var ok: bool = true

	func _init(p_buf: PackedByteArray) -> void:
		buf = p_buf

	func _need(n: int) -> bool:
		if not ok:
			return false
		if n < 0 or pos + n > buf.size():
			ok = false
			return false
		return true

	func u8() -> int:
		if not _need(1):
			return 0
		var v: int = buf[pos]
		pos += 1
		return v

	func u16() -> int:
		if not _need(2):
			return 0
		var v: int = buf.decode_u16(pos)
		pos += 2
		return v

	func u32() -> int:
		if not _need(4):
			return 0
		var v: int = buf.decode_u32(pos)
		pos += 4
		return v

	func i32() -> int:
		if not _need(4):
			return 0
		var v: int = buf.decode_s32(pos)
		pos += 4
		return v

	func f32() -> float:
		if not _need(4):
			return 0.0
		var v: float = buf.decode_float(pos)
		pos += 4
		return v

	func boolean() -> bool:
		return u8() != 0

	func text() -> String:
		var n: int = u16()
		if n > MAX_STR:
			ok = false
			return ""
		if not _need(n):
			return ""
		var s: String = buf.slice(pos, pos + n).get_string_from_utf8()
		pos += n
		return s

	func value(depth: int = 0):
		if depth > MAX_VALUE_DEPTH:
			ok = false
			return null
		var tag: int = u8()
		if not ok:
			return null
		match tag:
			0:
				return null
			1:
				return false
			2:
				return true
			3:
				return i32()
			4:
				return f32()
			5:
				return text()
			6:
				var n: int = u16()
				if n > 4096:
					ok = false
					return []
				var arr: Array = []
				for i in range(n):
					arr.append(value(depth + 1))
				return arr
			7:
				var n2: int = u16()
				if n2 > 1024:
					ok = false
					return {}
				var d: Dictionary = {}
				for i in range(n2):
					var k: String = text()
					d[k] = value(depth + 1)
				return d
			_:
				ok = false
				return null


static func encode_snapshot(s: Dictionary) -> PackedByteArray:
	var w := Writer.new()
	w.u8(VERSION)
	w.u32(int(s.get("tick", 0)))
	w.i32(int(s.get("income_tick", 0)))
	w.f32(float(s.get("t", 0.0)))
	w.f32(float(s.get("next_income_at", 0.0)))
	w.f32(float(s.get("next_base_wave_at", 0.0)))
	w.boolean(bool(s.get("fast_income", false)))
	w.text(str(s.get("status", "running")))
	w.f32(float(s.get("time_limit", GameData.MATCH_TIME_LIMIT)))
	w.f32(float(s.get("overtime", GameData.OVERTIME_DURATION)))
	w.text(str(s.get("winner", "")))
	w.text(str(s.get("end_reason", "")))
	w.f32(float(s.get("ended_at", 0.0)))
	w.text(str(s.get("viewer", "")))

	var ranks: Array = s.get("rank", [])
	w.u16(ranks.size())
	for e in ranks:
		if not (e is Dictionary):
			e = {}
		w.text(str(e.get("player", "")))
		w.u8(int(e.get("index", 0)))
		w.u8(int(e.get("rank", 0)))
		w.i32(int(e.get("hp", 0)))
		w.boolean(bool(e.get("alive", false)))
		w.f32(float(e.get("eliminated_at", -1.0)))
		w.i32(int(e.get("killed_bounty", 0)))

	var players: Array = s.get("players", [])
	w.u8(mini(players.size(), MAX_PLAYERS))
	for i in range(mini(players.size(), MAX_PLAYERS)):
		var p = players[i]
		if not (p is Dictionary):
			p = {}
		w.text(str(p.get("id", "")))
		w.u8(int(p.get("index", i)))
		w.boolean(bool(p.get("is_ai", false)))
		w.f32(float(p.get("hp", 0.0)))
		w.boolean(bool(p.get("alive", false)))
		w.i32(int(p.get("killed_bounty", 0)))
		w.f32(float(p.get("eliminated_at", -1.0)))
		w.f32(float(p.get("aggression", 1.0)))
		var has_private: bool = p.has("gold")
		w.boolean(has_private)
		if has_private:
			w.i32(int(p.get("gold", 0)))
			w.i32(int(p.get("income", 0)))
			w.value(p.get("monster_levels", {}))
			w.value(p.get("tower_cards", []))
			w.value(p.get("monster_cards", []))
			w.value(p.get("tower_stars", {}))
			w.value(p.get("monster_stars", {}))
			w.value(p.get("talent_mods", {}))

	var towers: Array = s.get("towers", [])
	w.u16(mini(towers.size(), MAX_TOWERS))
	for i in range(mini(towers.size(), MAX_TOWERS)):
		var tw = towers[i]
		if not (tw is Dictionary):
			tw = {}
		w.u32(int(tw.get("id", 0)))
		w.text(str(tw.get("type", "")))
		w.u8(int(tw.get("level", 1)))
		w.text(str(tw.get("owner", "")))
		w.u8(int(tw.get("lane", 0)))
		w.u8(int(tw.get("col", 0)))
		w.u8(int(tw.get("row", 0)))
		w.f32(float(tw.get("hp", 0.0)))
		w.f32(float(tw.get("max_hp", 0.0)))
		w.f32(float(tw.get("cooldown", 0.0)))
		w.i32(int(tw.get("shots", 0)))

	var monsters: Array = s.get("monsters", [])
	w.u16(mini(monsters.size(), MAX_MONSTERS))
	for i in range(mini(monsters.size(), MAX_MONSTERS)):
		var m = monsters[i]
		if not (m is Dictionary):
			m = {}
		w.u32(int(m.get("id", 0)))
		w.text(str(m.get("type", "")))
		w.text(str(m.get("owner", "")))
		w.u8(int(m.get("lane", 0)))
		w.f32(float(m.get("x", 0.0)))
		w.f32(float(m.get("y", 0.0)))
		w.f32(float(m.get("hp", 0.0)))
		w.f32(float(m.get("max_hp", 0.0)))
		w.u8(int(m.get("level", 1)))
		w.u8(int(m.get("star", 1)))
		w.f32(float(m.get("slow_until", 0.0)))
		w.f32(float(m.get("slow_pct", 0.0)))
		w.boolean(bool(m.get("revealed", true)))
		w.f32(float(m.get("bounty_scale", 1.0)))
		w.f32(float(m.get("attack_cooldown", 0.0)))
		w.i32(int(m.get("target_tower_id", -1)))
		w.boolean(bool(m.get("alive", true)))
		w.f32(float(m.get("shield", 0.0)))
		w.f32(float(m.get("max_shield", 0.0)))
		w.f32(float(m.get("shield_cooldown", 0.0)))
		w.f32(float(m.get("heal_cooldown", 0.0)))
		w.f32(float(m.get("poison_until", 0.0)))
		w.f32(float(m.get("poison_dps", 0.0)))
		w.f32(float(m.get("spawn_delay", 0.0)))
		w.i32(int(m.get("armor_bonus", 0)))
		w.f32(float(m.get("speed_mult", 1.0)))
		w.i32(int(m.get("leak_bonus", 0)))
		w.f32(float(m.get("stun_until", 0.0)))
		w.f32(float(m.get("marked_until", 0.0)))
		w.f32(float(m.get("marked_vuln", 0.0)))
		w.f32(float(m.get("shred_until", 0.0)))
		w.f32(float(m.get("shred_flat", 0.0)))
		w.f32(float(m.get("poison_armor_shred", 0.0)))
		w.boolean(bool(m.get("burn_explode", false)))
		w.boolean(bool(m.get("last_stand_used", false)))
		w.boolean(bool(m.get("revive_used", false)))
		w.f32(float(m.get("invuln_until", 0.0)))
		w.boolean(bool(m.get("ability_used", false)))
		w.f32(float(m.get("breath_cd", 0.0)))
		w.boolean(bool(m.get("hidden_prev", false)))
		w.f32(float(m.get("hit_until", 0.0)))
		w.value(m.get("poison_stacks", []))
	return w.data()


static func decode_snapshot(bytes: PackedByteArray) -> Dictionary:
	var r := Reader.new(bytes)
	var ver: int = r.u8()
	if not r.ok or ver != VERSION:
		return {}
	var out: Dictionary = {}
	out["v"] = VERSION
	out["tick"] = r.u32()
	out["income_tick"] = r.i32()
	out["t"] = r.f32()
	out["next_income_at"] = r.f32()
	out["next_base_wave_at"] = r.f32()
	out["fast_income"] = r.boolean()
	out["status"] = r.text()
	out["time_limit"] = r.f32()
	out["overtime"] = r.f32()
	out["winner"] = r.text()
	out["end_reason"] = r.text()
	out["ended_at"] = r.f32()
	out["viewer"] = r.text()

	var rank_count: int = r.u16()
	if rank_count > MAX_RANKS:
		return {}
	var ranks: Array = []
	for i in range(rank_count):
		ranks.append({
			"player": r.text(), "index": r.u8(), "rank": r.u8(),
			"hp": r.i32(), "alive": r.boolean(),
			"eliminated_at": r.f32(), "killed_bounty": r.i32(),
		})
	out["rank"] = ranks

	var player_count: int = r.u8()
	if player_count > MAX_PLAYERS:
		return {}
	var players: Array = []
	for i in range(player_count):
		var p: Dictionary = {}
		p["id"] = r.text()
		p["index"] = r.u8()
		p["is_ai"] = r.boolean()
		p["hp"] = r.f32()
		p["alive"] = r.boolean()
		p["killed_bounty"] = r.i32()
		p["eliminated_at"] = r.f32()
		p["aggression"] = r.f32()
		var has_private: bool = r.boolean()
		if has_private:
			p["gold"] = r.i32()
			p["income"] = r.i32()
			p["monster_levels"] = r.value()
			p["tower_cards"] = r.value()
			p["monster_cards"] = r.value()
			p["tower_stars"] = r.value()
			p["monster_stars"] = r.value()
			p["talent_mods"] = r.value()
		players.append(p)
	out["players"] = players

	var tower_count: int = r.u16()
	if tower_count > MAX_TOWERS:
		return {}
	var towers: Array = []
	for i in range(tower_count):
		towers.append({
			"id": r.u32(), "type": r.text(), "level": r.u8(), "owner": r.text(),
			"lane": r.u8(), "col": r.u8(), "row": r.u8(),
			"hp": r.f32(), "max_hp": r.f32(), "cooldown": r.f32(), "shots": r.i32(),
		})
	out["towers"] = towers

	var monster_count: int = r.u16()
	if monster_count > MAX_MONSTERS:
		return {}
	var monsters: Array = []
	for i in range(monster_count):
		var m: Dictionary = {}
		m["id"] = r.u32()
		m["type"] = r.text()
		m["owner"] = r.text()
		m["lane"] = r.u8()
		m["x"] = r.f32()
		m["y"] = r.f32()
		m["hp"] = r.f32()
		m["max_hp"] = r.f32()
		m["level"] = r.u8()
		m["star"] = r.u8()
		m["slow_until"] = r.f32()
		m["slow_pct"] = r.f32()
		m["revealed"] = r.boolean()
		m["bounty_scale"] = r.f32()
		m["attack_cooldown"] = r.f32()
		m["target_tower_id"] = r.i32()
		m["alive"] = r.boolean()
		m["shield"] = r.f32()
		m["max_shield"] = r.f32()
		m["shield_cooldown"] = r.f32()
		m["heal_cooldown"] = r.f32()
		m["poison_until"] = r.f32()
		m["poison_dps"] = r.f32()
		m["spawn_delay"] = r.f32()
		m["armor_bonus"] = r.i32()
		m["speed_mult"] = r.f32()
		m["leak_bonus"] = r.i32()
		m["stun_until"] = r.f32()
		m["marked_until"] = r.f32()
		m["marked_vuln"] = r.f32()
		m["shred_until"] = r.f32()
		m["shred_flat"] = r.f32()
		m["poison_armor_shred"] = r.f32()
		m["burn_explode"] = r.boolean()
		m["last_stand_used"] = r.boolean()
		m["revive_used"] = r.boolean()
		m["invuln_until"] = r.f32()
		m["ability_used"] = r.boolean()
		m["breath_cd"] = r.f32()
		m["hidden_prev"] = r.boolean()
		m["hit_until"] = r.f32()
		var ps = r.value()
		m["poison_stacks"] = ps if ps is Array else []
		monsters.append(m)
	out["monsters"] = monsters

	if not r.ok or r.pos != bytes.size():
		return {}
	return out


static func encode_events(events: Array, tick: int) -> PackedByteArray:
	var w := Writer.new()
	w.u8(VERSION)
	w.u32(tick)
	w.value(events)
	return w.data()


static func decode_events(bytes: PackedByteArray) -> Dictionary:
	var r := Reader.new(bytes)
	var ver: int = r.u8()
	if not r.ok or ver != VERSION:
		return {}
	var tick: int = r.u32()
	var evs = r.value()
	if not r.ok or r.pos != bytes.size() or not (evs is Array):
		return {}
	return {"tick": tick, "events": evs}
