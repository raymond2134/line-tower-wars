class_name GameData
extends RefCounted
## 靜態遊戲資料：地圖／版面常數、經濟、陣營、12 塔、12 怪、卡牌／星級規則、
## AI 模板同文字。呢個檔案係唯一數值來源（single source of truth）。

# ---------------------------------------------------------------------------
# 版面（1600×900，跟 line-td 比例：頂欄 56、底欄 172、賽道 26×14×48px）
# ---------------------------------------------------------------------------
const CANVAS_W := 1600.0
const CANVAS_H := 900.0
const TOP_H := 56.0
const BOTTOM_H := 172.0
const TILE := 48.0
const COLS := 26
const ROWS := 14
const LANE_W := 1248.0
const LANE_H := 672.0
const LANE_X := 176.0
const LANE_Y := 56.0

const ENTRY := Vector2i(0, 7)
const EXIT := Vector2i(25, 7)
const INF := 0xffff
const CELL_COUNT := COLS * ROWS
const DIRS := [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]

# ---------------------------------------------------------------------------
# 對局／經濟
# ---------------------------------------------------------------------------
const TICK_RATE := 30.0
const FIXED_DT := 1.0 / 30.0
const START_GOLD := 150
const BASE_INCOME := 12
const INCOME_TICK := 20.0
const START_HP := 60
const SELL_REFUND := 0.5
const SAFE_WAVE_INTERVAL := 45.0
const AI_INTERVAL := 2.0
const SIEGE_RANGE := 1.5
const SIEGE_DAMAGE := 15.0
const SIEGE_INTERVAL := 1.0
const CHAIN_JUMP_RANGE := 2.2
const CHAIN_FALLOFF := 0.6

const ACTIONS := ["build", "upgrade", "sell", "summon", "upgradeMonster"]

# ---------------------------------------------------------------------------
# 陣營（環形攻擊順序：紅 → 藍 → 綠 → 橙 → 紅）
# ---------------------------------------------------------------------------
const FACTIONS := [
	{"id": "crimson", "index": 0, "name": "紅", "name_en": "Crimson", "color": Color("#ff5d68"), "dark": Color("#7a1f2b")},
	{"id": "azure", "index": 1, "name": "藍", "name_en": "Azure", "color": Color("#4cc9f0"), "dark": Color("#174b66")},
	{"id": "verdant", "index": 2, "name": "綠", "name_en": "Verdant", "color": Color("#5fd68a"), "dark": Color("#1b5537")},
	{"id": "amber", "index": 3, "name": "橙", "name_en": "Amber", "color": Color("#ffb347"), "dark": Color("#6b4214")},
]
const AI_PLAN := [null, "normal", "hard", "easy"]

const DIFFICULTY_LABELS := {
	"easy": "簡單",
	"normal": "普通",
	"hard": "困難",
}

# ---------------------------------------------------------------------------
# 卡牌規則
# ---------------------------------------------------------------------------
const DECK_SIZE := 6
const MAX_STARS := 3
const STAR_COPY_COST := {2: 10, 3: 20}
const STAR_STAT_MULTIPLIER := {1: 1.0, 2: 1.15, 3: 1.3}
const CHESTS_PER_MATCH := 1
const CARDS_PER_CHEST := 3
const BASE_MAX_LEVEL := 3
const FULL_STAR_MAX_LEVEL := 4

const DEFAULT_TOWER_DECK := ["arrow", "cannon", "frost", "watcher", "tesla", "venom"]
const DEFAULT_MONSTER_DECK := ["grunt", "runner", "brute", "shade", "ram", "shield"]

const TOWER_ORDER := [
	"arrow", "cannon", "frost", "watcher", "tesla", "venom",
	"sniper", "flame", "amplifier", "armorBreaker", "vault", "twin",
]
const MONSTER_ORDER := [
	"grunt", "runner", "brute", "shade", "ram", "shield",
	"healer", "bomber", "berserker", "colossus", "warlord", "splitter",
]
const ALL_CARD_IDS := TOWER_ORDER + MONSTER_ORDER

const TOWER_UPGRADE_COST_MULT := {2: 1.8, 3: 2.6, 4: 3.4}
const TOWER_LEVEL_MODS := {
	1: {"damage": 1.0, "hp": 1.0, "range": 0.0},
	2: {"damage": 1.6, "hp": 1.5, "range": 0.3},
	3: {"damage": 2.3, "hp": 2.0, "range": 0.6},
	4: {"damage": 3.0, "hp": 2.5, "range": 0.9},
}
const MONSTER_UPGRADE_COST_MULT := {2: 1.5, 3: 2.2, 4: 3.0}
const MONSTER_LEVEL_MODS := {
	1: {"hp": 1.0, "armor": 0, "speed": 1.0},
	2: {"hp": 1.35, "armor": 1, "speed": 1.05},
	3: {"hp": 1.75, "armor": 2, "speed": 1.10},
	4: {"hp": 2.2, "armor": 3, "speed": 1.15},
}

# ---------------------------------------------------------------------------
# 防禦塔（12 種）
# ---------------------------------------------------------------------------
const TOWERS := {
	"arrow": {
		"name": "箭塔", "short": "箭", "cost": 40, "hp": 160.0, "damage": 11.0,
		"interval": 0.7, "range": 3.5, "targeting": "first", "color": Color("#63b3ed"),
		"desc": "單體輸出，性價比最高，起迷宮主力。",
	},
	"cannon": {
		"name": "砲塔", "short": "砲", "cost": 75, "hp": 130.0, "damage": 30.0,
		"interval": 1.8, "range": 3.0, "splash": 1.2, "targeting": "cluster",
		"color": Color("#f6a04d"), "desc": "濺射 1.2 格，自動揀最密嗰堆怪，清怪海。",
	},
	"frost": {
		"name": "冰塔", "short": "冰", "cost": 55, "hp": 110.0, "damage": 6.0,
		"interval": 1.0, "range": 2.8, "slow": {"pct": 0.4, "duration": 1.6},
		"targeting": "first", "color": Color("#67e8f9"), "desc": "命中減速 40%，持續 1.6 秒，拖住高速怪。",
	},
	"watcher": {
		"name": "哨塔", "short": "哨", "cost": 50, "hp": 90.0, "damage": 6.0,
		"interval": 0.8, "range": 4.0, "detection": 3.0, "targeting": "first",
		"color": Color("#b69cff"), "desc": "反隱 3 格；只有佢可以照出幽影。",
	},
	"tesla": {
		"name": "電塔", "short": "電", "cost": 85, "hp": 120.0, "damage": 16.0,
		"interval": 1.1, "range": 3.2, "chain": 2, "targeting": "first",
		"color": Color("#ffe066"), "desc": "連鎖閃電跳 2 個額外目標，每跳遞減 40%。",
	},
	"venom": {
		"name": "毒塔", "short": "毒", "cost": 60, "hp": 100.0, "damage": 5.0,
		"interval": 1.0, "range": 3.0, "poison": {"dps": 5.0, "duration": 3.0},
		"targeting": "first", "color": Color("#86efac"), "desc": "中毒 5/秒持續 3 秒，無視護甲。",
	},
	"sniper": {
		"name": "狙擊塔", "short": "狙", "cost": 90, "hp": 100.0, "damage": 55.0,
		"interval": 2.2, "range": 5.5, "targeting": "strongest",
		"color": Color("#ff8a80"), "desc": "超遠射程，優先打最高 HP 目標。",
	},
	"flame": {
		"name": "火焰塔", "short": "焰", "cost": 70, "hp": 120.0, "damage": 4.0,
		"interval": 0.6, "range": 2.2, "aoe": true, "targeting": "all",
		"color": Color("#ff7a45"), "desc": "範圍脈衝，同時燒範圍內全部敵人。",
	},
	"amplifier": {
		"name": "增幅塔", "short": "增", "cost": 75, "hp": 110.0, "damage": 0.0,
		"interval": 0.0, "range": 2.5, "buff": {"interval_pct": 0.2, "radius": 2.5},
		"targeting": "first", "color": Color("#c084fc"), "desc": "周圍塔攻速 +20%，唔疊加。",
	},
	"armorBreaker": {
		"name": "破甲塔", "short": "破", "cost": 70, "hp": 110.0, "damage": 0.0,
		"interval": 0.0, "range": 3.0, "shred": {"armor": 4.0, "radius": 3.0},
		"targeting": "first", "color": Color("#fb923c"), "desc": "周圍敵人護甲 −4，唔疊加。",
	},
	"vault": {
		"name": "金庫塔", "short": "金", "cost": 75, "hp": 120.0, "damage": 0.0,
		"interval": 0.0, "range": 0.0, "income_bonus": 5, "targeting": "first",
		"color": Color("#ffd166"), "desc": "每次收入結算額外 +5 金，升級再 +2。",
	},
	"twin": {
		"name": "雙管塔", "short": "雙", "cost": 90, "hp": 130.0, "damage": 9.0,
		"interval": 0.6, "range": 3.2, "targets": 2, "targeting": "first",
		"color": Color("#7dd3fc"), "desc": "同時攻擊 2 個目標，射速快。",
	},
}

# ---------------------------------------------------------------------------
# 怪獸（12 種）
# ---------------------------------------------------------------------------
const MONSTERS := {
	"grunt": {
		"name": "小兵", "short": "兵", "cost": 6, "income_gain": 1, "hp": 45.0,
		"armor": 0.0, "speed": 1.4, "bounty": 4, "leak_damage": 1, "traits": [],
		"color": Color("#8fd16a"), "desc": "便宜量產，收入 +1。",
	},
	"runner": {
		"name": "疾行", "short": "行", "cost": 12, "income_gain": 2, "hp": 55.0,
		"armor": 0.0, "speed": 2.4, "bounty": 8, "leak_damage": 1, "traits": [],
		"color": Color("#fbbf24"), "desc": "跑得最快，搶漏怪。",
	},
	"brute": {
		"name": "重甲", "short": "甲", "cost": 24, "income_gain": 3, "hp": 200.0,
		"armor": 3.0, "speed": 1.0, "bounty": 16, "leak_damage": 2, "traits": [],
		"color": Color("#a78bfa"), "desc": "厚血高甲，漏怪扣 2。",
	},
	"shade": {
		"name": "幽影", "short": "影", "cost": 20, "income_gain": 2, "hp": 70.0,
		"armor": 0.0, "speed": 1.8, "bounty": 13, "leak_damage": 1,
		"traits": ["invisible"], "color": Color("#94a3b8"), "desc": "隱形，只有哨塔照到。",
	},
	"ram": {
		"name": "破城", "short": "城", "cost": 45, "income_gain": 4, "hp": 320.0,
		"armor": 2.0, "speed": 0.9, "bounty": 30, "leak_damage": 3,
		"traits": ["siege"], "color": Color("#e07a5f"), "desc": "拆路徑旁嘅塔，漏怪扣 3。",
	},
	"shield": {
		"name": "盾衛", "short": "盾", "cost": 30, "income_gain": 3, "hp": 160.0,
		"armor": 1.0, "speed": 1.2, "bounty": 20, "leak_damage": 2,
		"traits": ["shield"], "shield": {"amount": 40.0, "interval": 5.0},
		"color": Color("#38bdf8"), "desc": "護盾每 5 秒回復。",
	},
	"healer": {
		"name": "僧侶", "short": "僧", "cost": 35, "income_gain": 3, "hp": 90.0,
		"armor": 0.0, "speed": 1.3, "bounty": 22, "leak_damage": 2,
		"traits": ["heal"], "heal": {"amount": 15.0, "interval": 2.0, "radius": 2.0},
		"color": Color("#fef08a"), "desc": "每 2 秒治療周圍同伴 15。",
	},
	"bomber": {
		"name": "自爆兵", "short": "爆", "cost": 26, "income_gain": 3, "hp": 80.0,
		"armor": 0.0, "speed": 1.6, "bounty": 18, "leak_damage": 2,
		"traits": ["bomb"], "bomb": {"damage": 40.0, "radius": 1.5},
		"color": Color("#f87171"), "desc": "死亡時炸傷周圍嘅塔。",
	},
	"berserker": {
		"name": "狂戰士", "short": "狂", "cost": 40, "income_gain": 4, "hp": 180.0,
		"armor": 1.0, "speed": 1.1, "bounty": 28, "leak_damage": 2,
		"traits": ["berserk"], "berserk": {"hp_pct": 0.5, "speed_pct": 0.5},
		"color": Color("#fb7185"), "desc": "半血以下加速 50%。",
	},
	"colossus": {
		"name": "巨像", "short": "像", "cost": 60, "income_gain": 5, "hp": 520.0,
		"armor": 5.0, "speed": 0.7, "bounty": 45, "leak_damage": 4,
		"traits": ["unslowable"], "color": Color("#cbd5e1"), "desc": "免疫減速，超高血甲。",
	},
	"warlord": {
		"name": "領主", "short": "主", "cost": 70, "income_gain": 6, "hp": 420.0,
		"armor": 3.0, "speed": 0.9, "bounty": 55, "leak_damage": 4,
		"traits": ["aura"], "aura": {"speed_pct": 0.15, "radius": 2.5},
		"color": Color("#f59e0b"), "desc": "周圍怪獸加速 15%。",
	},
	"splitter": {
		"name": "分裂體", "short": "裂", "cost": 32, "income_gain": 3, "hp": 140.0,
		"armor": 0.0, "speed": 1.2, "bounty": 22, "leak_damage": 2,
		"traits": ["split"], "split": {"type": "grunt", "count": 2},
		"color": Color("#4ade80"), "desc": "死亡時分裂成 2 隻小兵。",
	},
}

const TRAIT_TEXT := {
	"invisible": "隱形：只有哨塔 3 格內先會現形",
	"siege": "破城：會拆路徑旁嘅塔",
	"shield": "護盾：每 5 秒回復護盾",
	"heal": "治療：每 2 秒治療周圍同伴",
	"bomb": "自爆：死亡時炸傷周圍嘅塔",
	"berserk": "狂戰：半血以下加速",
	"unslowable": "免疫減速",
	"aura": "光環：周圍怪獸加速",
	"split": "分裂：死亡時分裂成小兵",
}

const ACTION_MESSAGES := {
	"outOfBounds": "超出賽道範圍",
	"noBuildZone": "入口／出口禁建區",
	"occupied": "呢格已經有塔",
	"notOwner": "唔可以喺對手嘅賽道起塔",
	"wouldBlock": "無法封死路線",
	"gold": "金幣不足",
	"noTarget": "冇合法目標",
	"notFound": "搵唔到目標",
	"maxLevel": "已達最高等級",
	"sellLocked": "升級過嘅塔唔可以賣",
	"notInDeck": "呢張卡唔喺你今局嘅牌組入面",
}

# 快捷鍵（display label + Godot keycode）
const BUILD_KEY_LABELS := ["Q", "W", "E", "R", "T", "Y"]
const SUMMON_KEY_LABELS := ["1", "2", "3", "4", "5", "6"]
const BUILD_KEYCODES := [KEY_Q, KEY_W, KEY_E, KEY_R, KEY_T, KEY_Y]
const SUMMON_KEYCODES := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6]

# ---------------------------------------------------------------------------
# 版面色
# ---------------------------------------------------------------------------
const COL_BG := Color("#0b1020")
const COL_PANEL := Color("#131b2e")
const COL_PANEL_LIGHT := Color("#1c2942")
const COL_PANEL_HI := Color("#26375a")
const COL_BORDER := Color("#2c3b5e")
const COL_TEXT := Color("#e8edf7")
const COL_MUTED := Color("#8a97b3")
const COL_GOLD := Color("#ffd166")
const COL_HP := Color("#ff5d68")
const COL_GOOD := Color("#7ee787")
const COL_BAD := Color("#ff6b6b")
const COL_WARN := Color("#f6a04d")


# ---------------------------------------------------------------------------
# 數值 helper（弱型別玩家，避開對 Simulation 內部類別嘅循環依賴）
# ---------------------------------------------------------------------------
static func star_stat_multiplier(star: int) -> float:
	return float(STAR_STAT_MULTIPLIER.get(clampi(star, 1, 3), 1.0))


static func max_level_for_star(star: int) -> int:
	return FULL_STAR_MAX_LEVEL if star >= MAX_STARS else BASE_MAX_LEVEL


static func tower_level_mod(level: int) -> Dictionary:
	return TOWER_LEVEL_MODS.get(level, TOWER_LEVEL_MODS[1])


static func monster_level_mod(level: int) -> Dictionary:
	return MONSTER_LEVEL_MODS.get(level, MONSTER_LEVEL_MODS[1])


static func tower_upgrade_cost(def: Dictionary, target_level: int) -> int:
	if not TOWER_UPGRADE_COST_MULT.has(target_level):
		return -1
	return int(round(float(def["cost"]) * float(TOWER_UPGRADE_COST_MULT[target_level])))


static func monster_upgrade_cost(type: String, target_level: int) -> int:
	if not MONSTER_UPGRADE_COST_MULT.has(target_level):
		return -1
	var def: Dictionary = MONSTERS.get(type, {})
	if def.is_empty():
		return -1
	return int(round(float(def["cost"]) * float(MONSTER_UPGRADE_COST_MULT[target_level])))


static func player_card_star(owner, kind: String, type: String) -> int:
	if owner == null:
		return 1
	var stars: Dictionary = owner.tower_stars if kind == "tower" else owner.monster_stars
	return int(stars.get(type, 1))


static func player_max_level(owner, kind: String, type: String) -> int:
	return max_level_for_star(player_card_star(owner, kind, type))


static func tower_damage_of(owner, type: String, level: int) -> float:
	var def: Dictionary = TOWERS[type]
	var base: float = float(def["damage"])
	if base <= 0.0:
		return 0.0
	return base * float(tower_level_mod(level)["damage"]) * star_stat_multiplier(player_card_star(owner, "tower", type))


static func tower_range_of(type: String, level: int) -> float:
	return float(TOWERS[type]["range"]) + float(tower_level_mod(level)["range"])


static func tower_max_hp_of(owner, type: String, level: int) -> float:
	return round(float(TOWERS[type]["hp"]) * float(tower_level_mod(level)["hp"]) * star_stat_multiplier(player_card_star(owner, "tower", type)))


static func monster_max_hp_of(owner, type: String, level: int) -> float:
	return round(float(MONSTERS[type]["hp"]) * float(monster_level_mod(level)["hp"]) * star_stat_multiplier(player_card_star(owner, "monster", type)))


static func monster_armor_of(type: String, level: int) -> float:
	return float(MONSTERS[type]["armor"]) + float(monster_level_mod(level)["armor"])


static func monster_speed_of(type: String, level: int) -> float:
	return float(MONSTERS[type]["speed"]) * float(monster_level_mod(level)["speed"])


static func faction_index(id: String) -> int:
	for f in FACTIONS:
		if f["id"] == id:
			return int(f["index"])
	return 0


static func faction_name(id: String) -> String:
	for f in FACTIONS:
		if f["id"] == id:
			return str(f["name"])
	return "?"


static func faction_color(id: String) -> Color:
	for f in FACTIONS:
		if f["id"] == id:
			return f["color"]
	return Color.WHITE


static func next_index(index: int) -> int:
	return (index + 1) % FACTIONS.size()


# ---------------------------------------------------------------------------
# 棋盤 helper
# ---------------------------------------------------------------------------
static func grid_idx(col: int, row: int) -> int:
	return row * COLS + col


static func in_bounds(col: int, row: int) -> bool:
	return col >= 0 and col < COLS and row >= 0 and row < ROWS


static func is_no_build(col: int, row: int) -> bool:
	return (col < 2 or col > COLS - 3) and absi(row - ENTRY.y) <= 1


# ---------------------------------------------------------------------------
# AI 模板
# ---------------------------------------------------------------------------
static func template_for(difficulty: String) -> Array:
	if difficulty == "easy":
		return scatter_cells()
	if difficulty == "normal":
		return s_fold_cells()
	return zigzag_cells()


static func scatter_cells() -> Array:
	var cells: Array = []
	var col: int = 2
	while col < COLS - 2:
		cells.append(Vector2i(col, 6))
		cells.append(Vector2i(col, 8))
		col += 3
	return cells


static func s_fold_cells() -> Array:
	var cells: Array = []
	var walls := [4, 8, 12, 16, 20]
	for i in range(walls.size()):
		var col: int = walls[i]
		var gap: int = 2 if i % 2 == 0 else ROWS - 3
		for row in range(ROWS):
			if row == gap:
				continue
			cells.append(Vector2i(col, row))
	return cells


static func comb_teeth_cells() -> Array:
	var cells: Array = []
	var i: int = 0
	var col: int = 3
	while col < COLS - 3:
		var rows: Array = [0, 1, 2, 3, 4] if i % 2 == 0 else [ROWS - 1, ROWS - 2, ROWS - 3, ROWS - 4, ROWS - 5]
		for row in rows:
			cells.append(Vector2i(col, int(row)))
		i += 1
		col += 3
	return cells


static func zigzag_cells() -> Array:
	var cells: Array = []
	var rows := [4, 9]
	for i in range(rows.size()):
		var row: int = rows[i]
		var gap: int = 3 if i == 0 else COLS - 4
		var cols: Array = []
		for col in range(2, COLS - 2):
			cols.append(col)
		if i == 0:
			cols.reverse()
		for col in cols:
			if int(col) == gap:
				continue
			cells.append(Vector2i(int(col), row))
	return cells


static func template_cells(template_name: String) -> Array:
	match template_name:
		"scatter":
			return scatter_cells()
		"s_fold":
			return s_fold_cells()
		"comb_teeth":
			return comb_teeth_cells()
		"zigzag":
			return zigzag_cells()
	return []


# ---------------------------------------------------------------------------
# 文字
# ---------------------------------------------------------------------------
static func stars_text(star: int) -> String:
	return "★".repeat(clampi(star, 1, MAX_STARS))


static func action_message(reason: String) -> String:
	return str(ACTION_MESSAGES.get(reason, "操作失敗"))


static func tower_tip(type: String, star: int = 1) -> Array:
	var def: Dictionary = TOWERS[type]
	var lines: Array = []
	lines.append("%s · %d 金" % [def["name"], int(def["cost"])])
	if float(def.get("damage", 0.0)) > 0.0:
		lines.append("傷害 %s ／ %ss · 射程 %s 格" % [
			_num(float(def["damage"])), _num(float(def["interval"])), _num(float(def["range"])),
		])
	else:
		lines.append("不攻擊")
	lines.append("%s · 局內最高 Lv%d" % [stars_text(star), max_level_for_star(star)])
	var special: Array = []
	if def.has("splash"):
		special.append("濺射 %s 格" % _num(float(def["splash"])))
	if def.has("slow"):
		var slow: Dictionary = def["slow"]
		special.append("減速 %d%% · %ss" % [int(round(float(slow["pct"]) * 100.0)), _num(float(slow["duration"]))])
	if def.has("detection"):
		special.append("反隱 %s 格" % _num(float(def["detection"])))
	if def.has("chain"):
		special.append("連鎖 %d 個目標" % int(def["chain"]))
	if def.has("poison"):
		var poison: Dictionary = def["poison"]
		special.append("中毒 %s/秒 · %ss" % [_num(float(poison["dps"])), _num(float(poison["duration"]))])
	if bool(def.get("aoe", false)):
		special.append("範圍傷害")
	if def.has("targets"):
		special.append("同時攻擊 %d 個目標" % int(def["targets"]))
	if def.has("buff"):
		special.append("周圍塔攻速 +%d%%" % int(round(float(def["buff"]["interval_pct"]) * 100.0)))
	if def.has("shred"):
		special.append("周圍敵人護甲 −%s" % _num(float(def["shred"]["armor"])))
	if def.has("income_bonus"):
		special.append("每次結算 +%d 金" % int(def["income_bonus"]))
	if str(def.get("targeting", "")) == "strongest":
		special.append("優先攻擊最高 HP 目標")
	if special.is_empty():
		special.append("單體攻擊，優先打最接近出口嘅怪")
	lines.append(" · ".join(special))
	return lines


static func monster_tip(type: String, level: int, max_level: int, star: int, upgrade_cost: int) -> Array:
	var def: Dictionary = MONSTERS[type]
	var lines: Array = []
	lines.append("%s · 造價 %d 金 · %s" % [def["name"], int(def["cost"]), stars_text(star)])
	lines.append("收入 +%d（每 20 秒結算）" % int(def["income_gain"]))
	lines.append("%s HP · 速度 %s 格／s · 裝甲 %s" % [
		_num(float(def["hp"])), _num(float(def["speed"])), _num(float(def["armor"])),
	])
	lines.append("擊殺賞金 %d · 漏怪 −%d 生命" % [int(def["bounty"]), int(def["leak_damage"])])
	if level < max_level and upgrade_cost >= 0:
		lines.append("局內 Lv%d／%d · 升級 %d 金（點中央「＋」）" % [level, max_level, upgrade_cost])
	else:
		lines.append("局內 Lv%d／%d（已滿級）" % [level, max_level])
	for trait_id in def["traits"]:
		if TRAIT_TEXT.has(trait_id):
			lines.append(str(TRAIT_TEXT[trait_id]))
	return lines


static func _num(value: float) -> String:
	if is_equal_approx(value, round(value)):
		return str(int(round(value)))
	return String.num(value, 2)
