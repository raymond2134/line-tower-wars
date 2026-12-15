class_name GameData
extends RefCounted
## 靜態遊戲資料：地圖常數、塔／兵／難度數值、AI 策略同文字。
## 呢個檔案係唯一數值來源（single source of truth），唔好喺其他檔硬編數值。

# ---------------------------------------------------------------------------
# 地圖／版面
# ---------------------------------------------------------------------------
const TILE := 40.0
const COLS := 26
const ROWS := 6
const GRID_X := 120.0
const GRID_W := float(COLS) * TILE
const GRID_H := float(ROWS) * TILE
const LANE_Y := [62.0, 322.0]
const LANE_HEADER_Y := [46.0, 306.0]

const SIDE_PLAYER := 0
const SIDE_AI := 1

const ENTRY_CELL := Vector2i(COLS - 1, 2)
const EXIT_CELL := Vector2i(0, 2)
const SPAWN_Y := 2.5
const EXIT_Y := 2.5

# ---------------------------------------------------------------------------
# 對局／經濟
# ---------------------------------------------------------------------------
const TICK_RATE := 30.0
const FIXED_DT := 1.0 / 30.0
const MATCH_TIME := 720.0
const INCOME_TICK := 20.0
const SAFE_WAVE_INTERVAL := 45.0
const START_GOLD := 150
const BASE_INCOME := 12
const BASE_HP := 60
const SELL_REFUND := 0.5
const MAX_TOWER_LEVEL := 2
const UPGRADE_DAMAGE_MULT := 1.6
const UPGRADE_HP_MULT := 1.5
const UPGRADE_RANGE_BONUS := 0.3

const SIEGE_RANGE := 1.5
const SIEGE_DAMAGE := 15.0
const SIEGE_INTERVAL := 1.0
const INF := 999999

# ---------------------------------------------------------------------------
# 防禦塔
# ---------------------------------------------------------------------------
const TOWER_ORDER := ["arrow", "cannon", "frost", "watcher"]
const TOWER_KEYS := ["Q", "W", "E", "R"]

const TOWERS := {
	"arrow": {
		"name": "箭塔",
		"short": "箭",
		"cost": 40,
		"hp": 160.0,
		"damage": 11.0,
		"interval": 0.70,
		"range": 3.5,
		"splash": 0.0,
		"slow_pct": 0.0,
		"slow_dur": 0.0,
		"detect": 0.0,
		"upgrade_cost": 72,
		"color": Color("#63b3ed"),
		"targeting": "first",
		"desc": "單體輸出，性價比最高，起迷宮主力。",
	},
	"cannon": {
		"name": "炮塔",
		"short": "炮",
		"cost": 75,
		"hp": 130.0,
		"damage": 30.0,
		"interval": 1.80,
		"range": 3.0,
		"splash": 1.2,
		"slow_pct": 0.0,
		"slow_dur": 0.0,
		"detect": 0.0,
		"upgrade_cost": 135,
		"color": Color("#f6a04d"),
		"targeting": "cluster",
		"desc": "濺射 1.2 格，自動揀最密嗰堆怪，清怪海。",
	},
	"frost": {
		"name": "冰塔",
		"short": "冰",
		"cost": 55,
		"hp": 110.0,
		"damage": 6.0,
		"interval": 1.00,
		"range": 2.8,
		"splash": 0.0,
		"slow_pct": 0.4,
		"slow_dur": 1.6,
		"detect": 0.0,
		"upgrade_cost": 99,
		"color": Color("#67e8f9"),
		"targeting": "first",
		"desc": "命中減速 40%，持續 1.6 秒，拖住高速怪。",
	},
	"watcher": {
		"name": "哨塔",
		"short": "哨",
		"cost": 50,
		"hp": 90.0,
		"damage": 6.0,
		"interval": 0.80,
		"range": 4.0,
		"splash": 0.0,
		"slow_pct": 0.0,
		"slow_dur": 0.0,
		"detect": 3.0,
		"upgrade_cost": 90,
		"color": Color("#b69cff"),
		"targeting": "first",
		"desc": "偵測 3 格內隱形怪（幽影），令佢哋現形同可以被瞄準。",
	},
}

# ---------------------------------------------------------------------------
# 怪物／出兵
# ---------------------------------------------------------------------------
const UNIT_ORDER := ["grunt", "runner", "brute", "shade", "ram"]
const UNIT_KEYS := ["1", "2", "3", "4", "5"]

const UNITS := {
	"grunt": {
		"name": "小兵",
		"short": "兵",
		"cost": 6,
		"income_gain": 1,
		"hp": 45.0,
		"armor": 0,
		"speed": 1.4,
		"bounty": 4,
		"leak": 1,
		"radius": 11.0,
		"color": Color("#7ddb6b"),
		"traits": [],
		"desc": "便宜、即刻加收入，早期滾經濟主力。",
	},
	"runner": {
		"name": "疾行",
		"short": "疾",
		"cost": 12,
		"income_gain": 2,
		"hp": 55.0,
		"armor": 0,
		"speed": 2.4,
		"bounty": 8,
		"leak": 1,
		"radius": 10.0,
		"color": Color("#ffd76a"),
		"traits": [],
		"desc": "高速，容易突破慢速／短射程防線。",
	},
	"brute": {
		"name": "重甲",
		"short": "重",
		"cost": 24,
		"income_gain": 3,
		"hp": 200.0,
		"armor": 3,
		"speed": 1.0,
		"bounty": 16,
		"leak": 2,
		"radius": 15.0,
		"color": Color("#d97757"),
		"traits": [],
		"desc": "厚血高甲（護甲 3），怕炮塔群傷同冰塔減速。",
	},
	"shade": {
		"name": "幽影",
		"short": "影",
		"cost": 20,
		"income_gain": 2,
		"hp": 70.0,
		"armor": 0,
		"speed": 1.8,
		"bounty": 13,
		"leak": 1,
		"radius": 11.0,
		"color": Color("#b69cff"),
		"traits": ["invisible"],
		"desc": "隱形；要喺哨塔 3 格偵測範圍內現形先被打得中。",
	},
	"ram": {
		"name": "破城",
		"short": "城",
		"cost": 45,
		"income_gain": 4,
		"hp": 320.0,
		"armor": 2,
		"speed": 0.9,
		"bounty": 30,
		"leak": 3,
		"radius": 17.0,
		"color": Color("#e5484d"),
		"traits": ["siege"],
		"desc": "行到塔 1.5 格內會停低拆塔（15 傷／秒），拆完繼續行。",
	},
}

# ---------------------------------------------------------------------------
# 難度／AI 策略
# ---------------------------------------------------------------------------
const DIFFICULTY_ORDER := ["easy", "normal", "hard"]
const DIFFICULTIES := {
	"easy": {
		"name": "簡單",
		"tagline": "散塔防線 · 即時出兵",
		"desc": "AI 沿路邊散塔，有錢就派小兵；唔起哨塔，怕幽影。",
	},
	"normal": {
		"name": "普通",
		"tagline": "S 形迷宮 · 結算前爆發",
		"desc": "AI 起 S 形折返牆拉長路線，收入結算前 4 秒先一口氣出兵。",
	},
	"hard": {
		"name": "困難",
		"tagline": "深迷宮 · 混合編隊",
		"desc": "AI 更快擴建迷宮，結算前 3 秒爆發，混用重甲、幽影同破城怪。",
	},
}

const BOT_POLICIES := {
	"easy": {
		"template": "scatter",
		"tower_target_base": 4,
		"tower_target_cap": 4,
		"tower_growth": 0.0,
		"tower_share": 0.45,
		"tower_share_early": 0.85,
		"early_time": 60.0,
		"min_towers": 3,
		"summon_share": 0.35,
		"burst_lead": 0.0,
		"use_watcher": false,
		"unit_mode": "grunt",
		"unit_cycle": ["grunt"],
		"call_cap": 8,
		"interval": 2.0,
		"build_plan": ["arrow", "arrow", "cannon", "arrow", "frost", "arrow", "arrow"],
	},
	"normal": {
		"template": "s_fold",
		"tower_target_base": 5,
		"tower_target_cap": 14,
		"tower_growth": 60.0,
		"tower_share": 0.50,
		"tower_share_early": 0.85,
		"early_time": 75.0,
		"min_towers": 5,
		"summon_share": 0.60,
		"burst_lead": 4.0,
		"use_watcher": true,
		"unit_mode": "runner_after_40",
		"unit_cycle": ["grunt", "grunt", "runner"],
		"call_cap": 60,
		"interval": 2.0,
		"build_plan": [
			"arrow", "arrow", "arrow", "frost", "watcher", "cannon", "arrow", "arrow",
			"cannon", "frost", "arrow", "cannon", "arrow", "frost", "arrow", "cannon",
		],
	},
	"hard": {
		"template": "s_fold",
		"tower_target_base": 7,
		"tower_target_cap": 18,
		"tower_growth": 45.0,
		"tower_share": 0.50,
		"tower_share_early": 0.85,
		"early_time": 75.0,
		"min_towers": 6,
		"summon_share": 0.65,
		"burst_lead": 3.0,
		"use_watcher": true,
		"unit_mode": "mixed",
		"unit_cycle": ["grunt", "runner", "grunt", "brute", "runner", "grunt", "shade", "runner", "grunt", "ram"],
		"call_cap": 100,
		"interval": 2.0,
		"build_plan": [
			"arrow", "arrow", "frost", "watcher", "cannon", "arrow", "arrow", "cannon",
			"frost", "arrow", "cannon", "arrow", "arrow", "cannon", "frost", "arrow",
			"cannon", "arrow", "cannon", "frost", "arrow", "arrow",
		],
	},
}

const ERROR_TEXT := {
	"bounds": "超出防線範圍",
	"no_build": "入口／出口走廊唔可以起塔",
	"occupied": "呢格已經有塔",
	"creep": "有怪經過，等一等再起",
	"gold": "金幣不足",
	"would_block": "無法封死路線",
	"max_level": "已達最高等級",
	"sell_locked": "升級過嘅塔唔可以賣",
	"not_found": "搵唔到目標",
	"game_over": "對局已經完結",
}

# ---------------------------------------------------------------------------
# 靜態輔助
# ---------------------------------------------------------------------------
static func cell_center_px(lane: int, col: int, row: int) -> Vector2:
	return Vector2(
		GRID_X + (float(col) + 0.5) * TILE,
		float(LANE_Y[lane]) + (float(row) + 0.5) * TILE
	)

static func lane_to_px(lane: int, x: float, y: float) -> Vector2:
	return Vector2(GRID_X + x * TILE, float(LANE_Y[lane]) + y * TILE)

static func grid_rect(lane: int) -> Rect2:
	return Rect2(GRID_X, float(LANE_Y[lane]), GRID_W, GRID_H)

static func lane_rect(lane: int) -> Rect2:
	return grid_rect(lane)

static func is_no_build(col: int, row: int) -> bool:
	if col < 0 or col >= COLS or row < 0 or row >= ROWS:
		return false
	return (col <= 1 or col >= COLS - 2) and (row == 2 or row == 3)

static func tower_damage(type_key: String, level: int) -> float:
	var base: float = float(TOWERS[type_key]["damage"])
	return base * pow(UPGRADE_DAMAGE_MULT, float(level - 1))

static func tower_max_hp(type_key: String, level: int) -> float:
	var base: float = float(TOWERS[type_key]["hp"])
	return round(base * pow(UPGRADE_HP_MULT, float(level - 1)))

static func tower_range(type_key: String, level: int) -> float:
	var base: float = float(TOWERS[type_key]["range"])
	return base + UPGRADE_RANGE_BONUS * float(level - 1)

static func tower_interval(type_key: String) -> float:
	return float(TOWERS[type_key]["interval"])

static func tower_splash(type_key: String) -> float:
	return float(TOWERS[type_key]["splash"])

static func tower_slow_pct(type_key: String) -> float:
	return float(TOWERS[type_key]["slow_pct"])

static func tower_slow_dur(type_key: String) -> float:
	return float(TOWERS[type_key]["slow_dur"])

static func tower_detect(type_key: String) -> float:
	return float(TOWERS[type_key]["detect"])

static func tower_upgrade_cost(type_key: String) -> int:
	return int(TOWERS[type_key]["upgrade_cost"])

static func tower_sell_value(type_key: String) -> int:
	return int(floor(float(TOWERS[type_key]["cost"]) * SELL_REFUND))

static func error_text(code: String) -> String:
	return String(ERROR_TEXT.get(code, code))

static func format_time(seconds: float) -> String:
	var total: int = int(floor(maxf(0.0, seconds)))
	return "%02d:%02d" % [total / 60, total % 60]

static func template_cells(template_key: String) -> Array:
	var cells: Array = []
	if template_key == "scatter":
		for col in range(3, COLS - 2, 3):
			cells.append(Vector2i(col, 1))
			cells.append(Vector2i(col, 4))
	elif template_key == "s_fold":
		var walls := [4, 8, 12, 16, 20]
		var gaps := [1, 4, 1, 4, 1]
		var row_order := [3, 2, 1, 4, 0, 5]
		for i in walls.size():
			var col: int = walls[i]
			var gap: int = gaps[i]
			for row in row_order:
				if row == gap:
					continue
				if is_no_build(col, row):
					continue
				cells.append(Vector2i(col, row))
	return cells

## 俾測試／模擬工具用：玩家都由 AI 策略操作。
static func bot_policy_for(difficulty_key: String) -> Dictionary:
	return BOT_POLICIES.get(difficulty_key, BOT_POLICIES["normal"])
