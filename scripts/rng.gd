class_name Mulberry32
extends RefCounted
## 同 line-td 一樣嘅確定性 RNG（mulberry32），方便對照模擬結果。

var state: int = 0


func _init(seed_value: int = 1) -> void:
	state = seed_value & 0xFFFFFFFF


func next_float() -> float:
	state = (state + 0x6D2B79F5) & 0xFFFFFFFF
	var t: int = state
	t = _imul(t ^ (t >> 15), t | 1)
	t = (t ^ (t + _imul(t ^ (t >> 7), t | 61))) & 0xFFFFFFFF
	return float((t ^ (t >> 14)) & 0xFFFFFFFF) / 4294967296.0


func range_float(lo: float, hi: float) -> float:
	return lo + (hi - lo) * next_float()


func next_int(max_exclusive: int) -> int:
	if max_exclusive <= 0:
		return 0
	return int(floor(next_float() * float(max_exclusive)))


## JS Math.imul 嘅精確 32-bit 有號乘法（低 32 bit 同上）。
static func _imul(a: int, b: int) -> int:
	var a_lo: int = a & 0xFFFF
	var a_hi: int = (a >> 16) & 0xFFFF
	var b_lo: int = b & 0xFFFF
	var b_hi: int = (b >> 16) & 0xFFFF
	var lo: int = (a_lo * b_lo) & 0xFFFFFFFF
	var mid: int = ((a_lo * b_hi) + (a_hi * b_lo)) & 0xFFFFFFFF
	return (lo + ((mid << 16) & 0xFFFFFFFF)) & 0xFFFFFFFF
