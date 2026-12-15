class_name GameData
extends RefCounted

## 全域遊戲設定與數值表。所有平衡調整集中喺呢度。

const TILE := 48.0
const COLS := 24
const ROWS := 4
const PATH_ROW := 2
const GRID_X := 64.0
const LANE_Y := [68.0, 292.0]
const SPAWN_X := 1216.0
const END_X := 64.0
const PATH_LEN := 1152.0

const BASE_HP := 20
const START_GOLD := 100
const WAVE_INCOME := 20
const PREP_TIME := 20.0
const MATCH_TIME := 720.0
const SELL_REFUND := 0.7
const MAX_SEND_PER_TYPE := 5
const MAX_TOWER_LEVEL := 3
const UPGRADE_DAMAGE_MULT := 1.6

## lane 0 = 玩家防線（上面，AI 嘅怪行呢度）
## lane 1 = 對手防線（下面，玩家嘅怪行呢度）
const LANE_PLAYER := 0
const LANE_AI := 1

const TOWERS := {
	"arrow": {
		"name": "箭塔",
		"cost": 50,
		"damage": 15.0,
		"rate": 1.3,
		"range": 165.0,
		"splash": 0.0,
		"slow": 0.0,
		"slow_dur": 0.0,
		"color": Color("#4cc9f0"),
		"desc": "平價單體輸出，前期主力。",
	},
	"cannon": {
		"name": "炮塔",
		"cost": 80,
		"damage": 30.0,
		"rate": 0.6,
		"range": 125.0,
		"splash": 58.0,
		"slow": 0.0,
		"slow_dur": 0.0,
		"color": Color("#f4a261"),
		"desc": "慢但範圍濺射，專清群兵。",
	},
	"frost": {
		"name": "冰塔",
		"cost": 70,
		"damage": 6.0,
		"rate": 1.0,
		"range": 120.0,
		"splash": 0.0,
		"slow": 0.30,
		"slow_dur": 2.0,
		"color": Color("#72efdd"),
		"desc": "傷害低但減速，幫其他塔爭時間。",
	},
}

const TOWER_ORDER := ["arrow", "cannon", "frost"]

const UNITS := {
	"runner": {
		"name": "快兵",
		"cost": 20,
		"hp": 40.0,
		"speed": 168.0,
		"bounty": 8,
		"leak": 1,
		"count": 1,
		"radius": 11.0,
		"color": Color("#8ee26b"),
		"desc": "又快又平，考對手塔嘅密度。",
	},
	"swarm": {
		"name": "群兵",
		"cost": 40,
		"hp": 18.0,
		"speed": 134.4,
		"bounty": 2,
		"leak": 1,
		"count": 5,
		"radius": 7.0,
		"color": Color("#ffe066"),
		"desc": "一次過五隻，淹沒單體塔。",
	},
	"brute": {
		"name": "重兵",
		"cost": 50,
		"hp": 160.0,
		"speed": 76.8,
		"bounty": 15,
		"leak": 3,
		"count": 1,
		"radius": 17.0,
		"color": Color("#ff8fa3"),
		"desc": "血厚行得慢，要集火先殺到。",
	},
	"siege": {
		"name": "攻城兵",
		"cost": 90,
		"hp": 300.0,
		"speed": 57.6,
		"bounty": 25,
		"leak": 5,
		"count": 1,
		"radius": 19.0,
		"color": Color("#c77dff"),
		"desc": "超貴超硬，漏一隻扣 5 基地血。",
	},
}

const UNIT_ORDER := ["runner", "swarm", "brute", "siege"]

const DIFFICULTY_ORDER := ["easy", "normal", "hard"]

const DIFFICULTIES := {
	"easy": {
		"name": "簡單",
		"tagline": "輕鬆試玩",
		"desc": "AI 收入較低、出兵較保守。",
		"ai_start_gold": 80,
		"ai_income": 16,
		"ai_send_ratio": 0.35,
	},
	"normal": {
		"name": "普通",
		"tagline": "標準對決",
		"desc": "AI 同你收入一樣，正常攻守。",
		"ai_start_gold": 100,
		"ai_income": 20,
		"ai_send_ratio": 0.45,
	},
	"hard": {
		"name": "困難",
		"tagline": "認真挑戰",
		"desc": "AI 起手較多錢、收入更高、更鍾意出兵。",
		"ai_start_gold": 120,
		"ai_income": 24,
		"ai_send_ratio": 0.55,
	},
}

## AI 起塔嘅欄位優先次序（由中間向兩邊分散，覆蓋成條防線）
const AI_COL_ORDER := [4, 9, 14, 19, 6, 11, 16, 21, 2, 7, 12, 17, 22, 0, 5, 10, 15, 20, 1, 3, 8, 13, 18, 23]
const AI_BUILD_PLAN := ["arrow", "cannon", "arrow", "frost", "cannon", "arrow", "cannon", "frost", "arrow", "cannon", "frost", "arrow"]


static func path_y(lane: int) -> float:
	return float(LANE_Y[lane]) + PATH_ROW * TILE + TILE * 0.5


static func cell_center(lane: int, col: int, row: int) -> Vector2:
	return Vector2(GRID_X + col * TILE + TILE * 0.5, float(LANE_Y[lane]) + row * TILE + TILE * 0.5)


static func lane_rect(lane: int) -> Rect2:
	return Rect2(GRID_X, float(LANE_Y[lane]), COLS * TILE, ROWS * TILE)


static func tower_damage(type_key: String, level: int) -> float:
	var base: float = float(TOWERS[type_key]["damage"])
	return base * pow(UPGRADE_DAMAGE_MULT, float(level - 1))


static func tower_slow(type_key: String, level: int) -> float:
	var base: float = float(TOWERS[type_key]["slow"])
	if base <= 0.0:
		return 0.0
	return min(0.6, base + 0.08 * float(level - 1))


static func tower_range(type_key: String) -> float:
	return float(TOWERS[type_key]["range"])


static func tower_upgrade_cost(type_key: String, current_level: int) -> int:
	var base: int = int(TOWERS[type_key]["cost"])
	return int(round(float(base) * 1.5 * float(current_level)))
