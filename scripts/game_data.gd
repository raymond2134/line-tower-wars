class_name GameData
extends RefCounted
## 靜態遊戲資料：地圖／版面常數、經濟、陣營、12 塔、20 怪（五級）、卡牌／星級規則、
## AI 模板同文字。呢個檔案係唯一數值來源（single source of truth）。

# ---------------------------------------------------------------------------
# 版面（1600×900；頂欄 44、底欄 136、賽道 26×10×72px；世界 1872 闊可水平捲 272px）
# ---------------------------------------------------------------------------
const CANVAS_W := 1600.0
const CANVAS_H := 900.0
const TOP_H := 44.0
const BOTTOM_H := 136.0
const TILE := 72.0
const COLS := 26
const ROWS := 10
const LANE_W := 1872.0
const LANE_H := 720.0
const LANE_X := 0.0
const LANE_Y := 44.0
const VIEW_W := 1600.0
const VIEW_H := 720.0
const SCROLL_MAX := 272.0
const EDGE_SCROLL_MARGIN := 24.0

const ENTRY := Vector2i(0, 5)
const EXIT := Vector2i(25, 5)
const INF := 0xffff
const CELL_COUNT := COLS * ROWS
const DIRS := [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]

# ---------------------------------------------------------------------------
# 怪物繪圖半徑（像素，同 BattleView 繪圖半徑一致；只影響外觀，冇碰撞體積）。
# 基礎波按視覺直徑／移速錯開出場；召喚每批各自同時進行，漏怪傳送即刻出場。
# ---------------------------------------------------------------------------
const MONSTER_RADIUS := {
	"swarm": 9.0, "grunt": 16.5, "runner": 15.0, "mossling": 15.0, "bat": 14.0,
	"shield": 21.0, "shade": 19.5, "brute": 24.0, "bomber": 16.5, "berserker": 21.0,
	"healer": 18.0, "ram": 28.5, "splitter": 19.5, "gargoyle": 22.0,
	"colossus": 30.0, "warlord": 25.5, "assassin": 15.5, "immortal": 24.0,
	"dragon": 27.0, "titan": 32.0,
}
const MONSTER_SPAWN_GAP_MULT := 1.15
const MONSTER_SPAWN_STAGGER_MIN := 0.18

# ---------------------------------------------------------------------------
# 投射物視覺表（方向 B）：sim／main／view 共用。純視覺；唔影響傷害時序。
# dur＝特效總時長（秒）；tf＝飛行佔 dur 比例；impact＝命中段長（秒）；
# muzzle＝炮口相對格中心；out＝沿瞄準方向推出距離；side＝雙管左右偏移；
# hop_delay＝電弧每跳延遲（秒）；stagger＝火舌每目標延遲；arc＝[係數, 最小, 最大]；
# muzzle_dur＝炮口閃光長度（秒）。
# ---------------------------------------------------------------------------
const SHOT_FX := {
	"arrow": {
		"dur": 0.24, "tf": 0.50, "impact": 0.12, "r_max": 16.0,
		"muzzle": Vector2(0, -22), "out": 12.0, "muzzle_dur": 0.05,
		"color": Color("#ffd166"), "core": Color("#fff3c8"),
	},
	"twin": {
		"dur": 0.22, "tf": 0.55, "impact": 0.10, "r_max": 15.0,
		"muzzle": Vector2(0, -12), "out": 31.0, "side": 7.5, "muzzle_dur": 0.04,
		"color": Color("#7fc4f0"), "core": Color("#e6f5fd"),
	},
	"frost": {
		"dur": 0.26, "tf": 0.50, "impact": 0.13, "r_max": 22.0,
		"muzzle": Vector2(0, -30), "out": 6.0, "muzzle_dur": 0.05,
		"color": Color("#9bd7f5"), "core": Color("#e6f5fd"),
	},
	"watcher": {
		"dur": 0.30, "tf": 0.48, "impact": 0.16, "r_max": 20.0,
		"muzzle": Vector2(0, -33), "out": 10.0, "muzzle_dur": 0.05,
		"color": Color("#a48cec"), "core": Color("#efe6ff"),
	},
	"tesla": {
		"dur": 0.34, "tf": 0.30, "impact": 0.20, "r_max": 20.0,
		"muzzle": Vector2(0, -37), "out": 8.0, "muzzle_dur": 0.05,
		"hop_delay": 0.035,
		"color": Color("#ffd166"), "core": Color("#fff6d6"),
	},
	"sniper": {
		"dur": 0.28, "tf": 0.22, "impact": 0.218, "r_max": 28.0,
		"muzzle": Vector2(0, -39), "out": 48.0, "muzzle_dur": 0.06,
		"color": Color("#ff7d87"), "core": Color("#ffe6ea"),
	},
	"cannon": {
		"dur": 0.42, "tf": 0.45, "impact": 0.231, "r_max": 36.0,
		"muzzle": Vector2(0, -12), "out": 32.0, "muzzle_dur": 0.07,
		"arc": [0.12, 10.0, 34.0],
		"shell": Color("#5a4a66"),
		"color": Color("#ff9a4d"), "core": Color("#ffe0a3"),
	},
	"venom": {
		"dur": 0.40, "tf": 0.45, "impact": 0.22, "r_max": 22.0,
		"muzzle": Vector2(0, -3), "out": 33.0, "muzzle_dur": 0.06,
		"arc": [0.16, 12.0, 44.0],
		"color": Color("#8ad86a"), "core": Color("#e6f7d8"),
	},
	"flame": {
		"dur": 0.34, "tf": 0.40, "impact": 0.16, "r_max": 14.0,
		"muzzle": Vector2(0, -24), "out": 12.0, "muzzle_dur": 0.05,
		"stagger": 0.015,
		"color": Color("#ffb866"), "core": Color("#ffe9b0"),
	},
	"default": {
		"dur": 0.22, "tf": 0.50, "impact": 0.14, "r_max": 18.0,
		"muzzle": Vector2(0, -20), "out": 12.0, "muzzle_dur": 0.05,
		"color": Color("#ffd166"), "core": Color("#ffffff"),
	},
}

# ---------------------------------------------------------------------------
# 對局／經濟
# ---------------------------------------------------------------------------
const TICK_RATE := 30.0
const FIXED_DT := 1.0 / 30.0
const START_GOLD := 150
const BASE_INCOME := 12
const INCOME_TICK := 20.0
const INCOME_TICK_FAST := 10.0
const INCOME_FAST_AT := 600.0
const START_HP := 100
const MATCH_TIME_LIMIT := 900.0
## 正規時間完結後嘅加時（秒）。加時期間所有操作（派怪、起塔、升級、拆除、升怪）停止，亦唔再出基礎波，現有怪獸繼續行。
const OVERTIME_DURATION := 60.0
const TIME_WARN_AT := 60.0
const SELL_REFUND := 0.5
const BASE_WAVE_INTERVAL := 30.0
const BASE_WAVE_FIRST := 10.0
const BASE_WAVE_COUNT := 10
const BASE_WAVE_HP_START := 0.4
const BASE_WAVE_HP_GROWTH := 1.10
const BASE_WAVE_ARMOR_EVERY := 4
const BASE_WAVE_SPEED_GROWTH := 0.01
const BASE_WAVE_SPEED_CAP := 1.4
const BASE_WAVE_LEAK_EVERY := 10
const BASE_WAVE_LEAK_CAP_BONUS := 2
const BASE_WAVE_BOUNTY_SCALE := 0.5
const BASE_WAVE_BOUNTY_GROWTH := 1.04
## 指定波數每條賽道額外加派嘅特殊怪／BOSS（套用同一波基礎波成長倍率）。
## key = 第幾波；units = 該波每條賽道額外隻數。改呢張表即可改指定波數。
const BASE_WAVE_SPECIALS := {
	5: {"label": "精英", "boss": false, "units": [{"type": "shield", "count": 2}]},
	10: {"label": "BOSS", "boss": true, "units": [{"type": "colossus", "count": 1}]},
	15: {"label": "精英", "boss": false, "units": [{"type": "gargoyle", "count": 2}]},
	20: {"label": "BOSS", "boss": true, "units": [{"type": "titan", "count": 1}]},
	25: {"label": "精英", "boss": false, "units": [{"type": "immortal", "count": 2}]},
	30: {"label": "BOSS", "boss": true, "units": [{"type": "dragon", "count": 1}]},
}
const SUMMON_LOCK := 50.0
const SUMMON_STAGGER := 0.18
const AI_INTERVAL := 2.0
const SIEGE_INTERVAL := 1.0
const CHAIN_JUMP_RANGE := 2.2

const ACTIONS := ["build", "upgrade", "sell", "summon", "upgradeMonster"]

# ---------------------------------------------------------------------------
# 陣營（環形攻擊順序：紅 → 藍 → 綠 → 橙 → 紅）
# ---------------------------------------------------------------------------
const FACTIONS := [
	{"id": "crimson", "index": 0, "name": "紅", "name_en": "Crimson", "color": Color("#ff6b78"), "dark": Color("#b23a4a")},
	{"id": "azure", "index": 1, "name": "藍", "name_en": "Azure", "color": Color("#3fa9e0"), "dark": Color("#1f6a9c")},
	{"id": "verdant", "index": 2, "name": "綠", "name_en": "Verdant", "color": Color("#3fbf7f"), "dark": Color("#237a52")},
	{"id": "amber", "index": 3, "name": "橙", "name_en": "Amber", "color": Color("#ff9f43"), "dark": Color("#b0651f")},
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
const MAX_STARS := 5
const MAX_LEVEL := 5
const LEVEL4_STAR := 3
const LEVEL5_STAR := 5
const STAR_STAT_MULTIPLIER := {1: 1.0, 2: 1.15, 3: 1.3, 4: 1.45, 5: 1.6}
const UNIVERSAL_TIERS := ["wood", "bronze", "silver", "gold", "diamond"]
## 碎片分兩類：塔碎片同怪碎片完全唔互通（各自有木／銅／銀／金／鑽五階）。
const SHARD_KIND_TOWER := "tower"
const SHARD_KIND_MONSTER := "monster"
const SHARD_KINDS := ["tower", "monster"]
## 多餘碎片升級：同類碎片 10 張低階 → 1 張高一階（木→銅→銀→金→鑽）。
const SHARD_UPGRADE_RATE := 10
## 塔皮膚：每階一款，用同階塔碎片買（只限塔碎片）。
const TOWER_SKIN_COST := {"wood": 20, "bronze": 20, "silver": 16, "gold": 12, "diamond": 8}
const CHESTS_PER_MATCH := 1
const CARDS_PER_CHEST := 3
## 寶箱分池抽：每箱 3 抽＝塔池 1 抽＋怪池 2 抽，兩池互不影響。
const CHEST_TOWER_DRAWS := 1
const CHEST_MONSTER_DRAWS := 2
## 池內權重：塔池每張固定 25（12 張均等），怪池用 TIERS[tier]["weight"]（45/27/16/9/3）。
const CHEST_TOWER_WEIGHT := 25
const BASE_MAX_LEVEL := 3
const GENERIC_LEVEL_STAT_BONUS := {3: 1.1, 5: 1.2}
# ---------------------------------------------------------------------------
# 怪獸五級（木／銅／銀／金／鑽）
# ---------------------------------------------------------------------------
const TIER_ORDER := ["wood", "bronze", "silver", "gold", "diamond"]
const TIERS := {
	"wood": {
		"name": "木", "name_en": "Wood", "color": Color("#3fbf7f"),
		"weight": 45, "unlock_cost": 5, "star_shards_step": 10,
	},
	"bronze": {
		"name": "銅", "name_en": "Bronze", "color": Color("#ff9f43"),
		"weight": 27, "unlock_cost": 5, "star_shards_step": 10,
	},
	"silver": {
		"name": "銀", "name_en": "Silver", "color": Color("#9bd7f5"),
		"weight": 16, "unlock_cost": 4, "star_shards_step": 8,
	},
	"gold": {
		"name": "金", "name_en": "Gold", "color": Color("#ffd166"),
		"weight": 9, "unlock_cost": 3, "star_shards_step": 6,
	},
	"diamond": {
		"name": "鑽", "name_en": "Diamond", "color": Color("#c3b2f2"),
		"weight": 3, "unlock_cost": 2, "star_shards_step": 4,
	},
}

const DEFAULT_TOWER_DECK := ["arrow", "cannon", "frost", "watcher", "tesla", "venom"]
const DEFAULT_MONSTER_DECK := ["grunt", "runner", "mossling", "shield", "shade", "ram"]
const STARTER_CARD_IDS := DEFAULT_TOWER_DECK + DEFAULT_MONSTER_DECK

# ---------------------------------------------------------------------------
# 帳號經濟：銀幣、寶石、聯賽、任務、裝飾（design-pack-selected.md）
# ---------------------------------------------------------------------------
const SILVER_U := {"wood": 150, "bronze": 200, "silver": 300, "gold": 450, "diamond": 600}
const SILVER_STAR := {"wood": 300, "bronze": 360, "silver": 440, "gold": 540, "diamond": 660}
const SILVER_COST_SCALE := 1.0
const SILVER_OPEN_CHEST := 20
const RANK_SILVER := {1: 150, 2: 100, 3: 60, 4: 40}
const LEGACY_GIFT_SILVER := 3000
const GEM_CHEST_PRICE := 40
const GEM_CHEST_ALLMAX_REFUND := 15
const GEM_OPEN_CHEST_ALLMAX := 5
const GEM_SHARD_PRICE := {"wood": 20, "bronze": 25, "silver": 40, "gold": 70, "diamond": 120}
const GEM_SILVER_PACKS := [{"id": "silver_250", "silver": 250, "gems": 10}, {"id": "silver_1250", "silver": 1250, "gems": 50}]

const MILESTONE_THRESHOLDS := [20, 40, 60, 80, 100, 120, 140, 160]
const MILESTONE_SILVER := [300, 400, 500, 600, 700, 800, 900, 1000]
const MILESTONE_GEMS := [15, 20, 30, 45, 60, 80, 100, 100]

const ACHIEVEMENTS := [
	{"id": "first_win", "name": "初勝", "desc": "首次第 1 名", "silver": 200, "gems": 20},
	{"id": "first_star", "name": "初次升星", "desc": "首次升星", "silver": 0, "gems": 15},
	{"id": "first_5star", "name": "首張 5★", "desc": "任何卡到 5★", "silver": 300, "gems": 30},
	{"id": "unlock_4", "name": "新面孔", "desc": "解鎖至 16 張", "silver": 0, "gems": 25},
	{"id": "unlock_32", "name": "全員到齊", "desc": "32 張全解鎖", "silver": 500, "gems": 60},
	{"id": "matches_50", "name": "50 場", "desc": "完成 50 場對局", "silver": 400, "gems": 40},
	{"id": "matches_200", "name": "200 場", "desc": "完成 200 場對局", "silver": 600, "gems": 60},
	{"id": "league_elite", "name": "精英", "desc": "首次到精英段位", "silver": 0, "gems": 50},
	{"id": "all_5star", "name": "全員 5★", "desc": "32 張全 5★", "silver": 1000, "gems": 100},
]
const ACHIEVEMENT_STATUS_IDS := ["first_5star", "unlock_4", "unlock_32", "all_5star"]

const LEAGUE_BASE := {1: 30, 2: 12, 3: -6, 4: -10}
const LEAGUE_PLACEMENT := {1: 25, 2: 10, 3: 0, 4: 0}
const LEAGUE_PLACEMENT_MATCHES := 3
const LEAGUE_STREAK_PER := 2
const LEAGUE_STREAK_CAP := 3
const LEAGUE_DIMINISH_FULL := 12
const LEAGUE_DIMINISH_MID := 24
const LEAGUE_DIMINISH_MID_MULT := 0.6
const LEAGUE_DIMINISH_LOW_MULT := 0.3
const LEAGUE_SOFT_RESET := 0.4
const LEAGUE_BOTTOM_PROTECT_AFTER := 3
const LEAGUE_GHOST_COUNT := 40
const LEAGUE_TOP10_NAMES := 4
const LEAGUE_TOP10_SILVER := 1000
const LEAGUE_TOP10_GEMS := 50
const LEAGUE_MAJORS := ["見習", "先鋒", "精英", "統帥", "傳奇"]
const LEAGUE_MAJOR_COLORS := {
	"見習": Color("#a3b18a"),
	"先鋒": Color("#c98b5a"),
	"精英": Color("#c7d2e0"),
	"統帥": Color("#ffd166"),
	"傳奇": Color("#8be9fd"),
}
const LEAGUE_MAJOR_FLOORS := [0, 300, 750, 1700, 4000]
const LEAGUE_SUB_FLOORS := [
	[0, 100, 200],
	[300, 450, 600],
	[750, 1050, 1350],
	[1700, 2300, 3000],
	[4000, 5500, 7500],
]
const LEAGUE_SUB_NAMES := ["III", "II", "I"]
const SEASON_REWARDS := {
	"見習": {"silver": 500, "gems": 30, "chests": 1, "title": "", "title_id": ""},
	"先鋒": {"silver": 900, "gems": 50, "chests": 1, "title": "", "title_id": ""},
	"精英": {"silver": 1500, "gems": 80, "chests": 2, "title": "", "title_id": ""},
	"統帥": {"silver": 2300, "gems": 120, "chests": 2, "title": "統帥", "title_id": "title_league_general"},
	"傳奇": {"silver": 3500, "gems": 180, "chests": 3, "title": "傳奇", "title_id": "title_league_legend"},
}
const GHOST_PREFIXES := [
	"赤羽", "灰石", "夜鷹", "鐵砧", "霜牙", "青磚", "白浪", "金穗", "墨松", "紅纓",
	"雲豹", "石橋", "火鈴", "寒鴉", "風箏", "砂丘", "竹影", "雷紋", "霧港", "星塵",
]
const GHOST_SUFFIXES := ["守衛", "弓手", "工匠", "旅人", "哨兵", "船長"]

# ---------------------------------------------------------------------------
# 局外天賦（docs/design/talent/design-pack.md v2）
# 三版：塔類／怪類／金幣；每版 小 5＋強 5＋核心 10（3 選 1）＋精研 10。
# ---------------------------------------------------------------------------
const TALENT_LEVEL_CAP := 30
const TALENT_TREES := ["tower", "monster", "gold"]
const TALENT_TREE_NAMES := {"tower": "塔類", "monster": "怪類", "gold": "金幣"}
const TALENT_TREE_SHORT := {"tower": "塔", "monster": "怪", "gold": "金"}
const TALENT_TREE_ACCENT := {"tower": Color("#86cdf5"), "monster": Color("#ff9f43"), "gold": Color("#ffd166")}
const TALENT_CORE_COST := 10
const TALENT_MASTERY_MAX_RANK := 10
const TALENT_TIER_POINTS := {"small": 5, "strong": 5}
const TALENT_NODES := {
	"tower": {
		"small": [
			{"id": "t_s_hp", "name": "堅壁", "max_rank": 3, "cost": 1, "desc": "全塔 HP +3%／級"},
			{"id": "t_s_dmg", "name": "鋒刃", "max_rank": 2, "cost": 1, "desc": "全塔傷害 +2%／級"},
		],
		"strong": [
			{"id": "t_k_hp", "name": "鐵壁", "max_rank": 2, "cost": 1, "link": 0, "desc": "全塔 HP +6%／級", "link_name": "堅壁"},
			{"id": "t_k_dmg", "name": "重刃", "max_rank": 3, "cost": 1, "link": 1, "desc": "全塔傷害 +4%／級", "link_name": "鋒刃"},
		],
		"cores": [
			{"id": "break", "name": "破陣", "max_rank": 1, "cost": 10, "desc": "全塔傷害 +15%", "mastery_desc": "每級 破陣傷害再 +1.5%（10 級合計 +15%）"},
			{"id": "swift", "name": "疾風", "max_rank": 1, "cost": 10, "desc": "塔攻擊間隔 ×0.85", "mastery_desc": "每級 攻擊間隔再 −0.6%（10 級合計 −6%）"},
			{"id": "artisan", "name": "巧築", "max_rank": 1, "cost": 10, "desc": "起塔 −15%、升級 −20%", "mastery_desc": "每級 起塔 −0.5%、升級 −1.5%（10 級 −5%／−15%）"},
		],
		"mastery": {"id": "t_mastery", "name": "核心精研", "max_rank": 10, "cost": 1, "desc": "強化已選核心"},
	},
	"monster": {
		"small": [
			{"id": "m_s_hp", "name": "強軀", "max_rank": 3, "cost": 1, "desc": "你嘅怪 HP +3%／級"},
			{"id": "m_s_spd", "name": "快足", "max_rank": 2, "cost": 1, "desc": "你嘅怪移速 +2%／級"},
		],
		"strong": [
			{"id": "m_k_hp", "name": "厚骨", "max_rank": 2, "cost": 1, "link": 0, "desc": "你嘅怪 HP +6%／級", "link_name": "強軀"},
			{"id": "m_k_spd", "name": "迅足", "max_rank": 3, "cost": 1, "link": 1, "desc": "你嘅怪移速 +4%／級", "link_name": "快足"},
		],
		"cores": [
			{"id": "beast", "name": "獸王", "max_rank": 1, "cost": 10, "desc": "你嘅怪 HP +20%、護甲 +1", "mastery_desc": "每級 怪 HP 再 +2%（10 級合計 +20%）"},
			{"id": "warlord", "name": "督軍", "max_rank": 1, "cost": 10, "desc": "怪移速 +12%、升級費 ×0.75", "mastery_desc": "每級 怪移速再 +1%（10 級合計 +10%）"},
			{"id": "tide", "name": "潮湧", "max_rank": 1, "cost": 10, "desc": "基礎波 11 隻、HP +10%、漏怪 +1", "mastery_desc": "每級 基礎波 HP 再 +1%（10 級合計 +10%）"},
		],
		"mastery": {"id": "m_mastery", "name": "核心精研", "max_rank": 10, "cost": 1, "desc": "強化已選核心"},
	},
	"gold": {
		"small": [
			{"id": "g_s_start", "name": "起步", "max_rank": 4, "cost": 1, "desc": "開局資金 +3／級"},
			{"id": "g_s_income", "name": "精算", "max_rank": 1, "cost": 1, "desc": "每 tick 收入 +1／級"},
		],
		"strong": [
			{"id": "g_k_start", "name": "厚蓄", "max_rank": 3, "cost": 1, "link": 0, "desc": "開局資金 +6／級", "link_name": "起步"},
			{"id": "g_k_income", "name": "善算", "max_rank": 2, "cost": 1, "link": 1, "desc": "每 tick 收入 +2／級", "link_name": "精算"},
		],
		"cores": [
			{"id": "tax", "name": "稅收", "max_rank": 1, "cost": 10, "desc": "每 tick 收入 +2", "mastery_desc": "每 5 級 每座金庫結算 +1（10 級合計 +2）"},
			{"id": "bounty", "name": "賞金", "max_rank": 1, "cost": 10, "desc": "擊殺賞金 +30%", "mastery_desc": "每級 賞金再 +2%（10 級合計 +20%）"},
			{"id": "vault", "name": "金庫", "max_rank": 1, "cost": 10, "desc": "每座金庫 +3、造價／升級 −20%", "mastery_desc": "每級 金庫造價／升級再 −1%（10 級合計 −10%）"},
		],
		"mastery": {"id": "g_mastery", "name": "核心精研", "max_rank": 10, "cost": 1, "desc": "強化已選核心"},
	},
}
const TALENT_NODE_INDEX := {
	"t_s_hp": {"tree": "tower", "tier": "small", "idx": 0},
	"t_s_dmg": {"tree": "tower", "tier": "small", "idx": 1},
	"t_k_hp": {"tree": "tower", "tier": "strong", "idx": 0},
	"t_k_dmg": {"tree": "tower", "tier": "strong", "idx": 1},
	"break": {"tree": "tower", "tier": "core", "idx": 0},
	"swift": {"tree": "tower", "tier": "core", "idx": 1},
	"artisan": {"tree": "tower", "tier": "core", "idx": 2},
	"t_mastery": {"tree": "tower", "tier": "mastery", "idx": 0},
	"m_s_hp": {"tree": "monster", "tier": "small", "idx": 0},
	"m_s_spd": {"tree": "monster", "tier": "small", "idx": 1},
	"m_k_hp": {"tree": "monster", "tier": "strong", "idx": 0},
	"m_k_spd": {"tree": "monster", "tier": "strong", "idx": 1},
	"beast": {"tree": "monster", "tier": "core", "idx": 0},
	"warlord": {"tree": "monster", "tier": "core", "idx": 1},
	"tide": {"tree": "monster", "tier": "core", "idx": 2},
	"m_mastery": {"tree": "monster", "tier": "mastery", "idx": 0},
	"g_s_start": {"tree": "gold", "tier": "small", "idx": 0},
	"g_s_income": {"tree": "gold", "tier": "small", "idx": 1},
	"g_k_start": {"tree": "gold", "tier": "strong", "idx": 0},
	"g_k_income": {"tree": "gold", "tier": "strong", "idx": 1},
	"tax": {"tree": "gold", "tier": "core", "idx": 0},
	"bounty": {"tree": "gold", "tier": "core", "idx": 1},
	"vault": {"tree": "gold", "tier": "core", "idx": 2},
	"g_mastery": {"tree": "gold", "tier": "mastery", "idx": 0},
}
const XP_TOTAL_CAP := 4680
const XP_MATCH_BY_RANK := {1: 120, 2: 90, 3: 70, 4: 50}
const XP_OPEN_CHEST := 10
const XP_MISSION := {"daily": 25, "weekly": 75}
const XP_MILESTONE := 50

const COSMETICS := {
	"frame_gold": {"type": "frame", "name": "金環", "price": 120, "currency": "gems", "desc": "頭像框 · 聯賽榜你嘅頭像外環"},
	"frame_frost": {"type": "frame", "name": "霜環", "price": 180, "currency": "gems", "desc": "頭像框 · 聯賽榜你嘅頭像外環"},
	"theme_night": {"type": "theme", "name": "夜幕", "price": 240, "currency": "gems", "desc": "收藏底色 · 收藏頁背景"},
	"theme_dawn": {"type": "theme", "name": "晨曦", "price": 260, "currency": "gems", "desc": "收藏底色 · 收藏頁背景"},
	"title_master": {"type": "title", "name": "塔主", "price": 3000, "currency": "silver", "desc": "稱號 · 主選單顯示"},
	"title_veteran": {"type": "title", "name": "百戰", "price": 5000, "currency": "silver", "desc": "稱號 · 主選單顯示"},
	"title_league_general": {"type": "title", "name": "統帥", "price": -1, "currency": "", "desc": "聯賽統帥段位賽季獎"},
	"title_league_legend": {"type": "title", "name": "傳奇", "price": -1, "currency": "", "desc": "聯賽傳奇段位賽季獎"},
	"tower_skin_wood": {"type": "tower_skin", "tier": "wood", "name": "木紋", "price": 20, "currency": "tower_shards", "desc": "木階塔皮膚 · 木階塔專用"},
	"tower_skin_bronze": {"type": "tower_skin", "tier": "bronze", "name": "銅鑄", "price": 20, "currency": "tower_shards", "desc": "銅階塔皮膚 · 銅階塔專用"},
	"tower_skin_silver": {"type": "tower_skin", "tier": "silver", "name": "銀輝", "price": 16, "currency": "tower_shards", "desc": "銀階塔皮膚 · 銀階塔專用"},
	"tower_skin_gold": {"type": "tower_skin", "tier": "gold", "name": "金冠", "price": 12, "currency": "tower_shards", "desc": "金階塔皮膚 · 金階塔專用"},
	"tower_skin_diamond": {"type": "tower_skin", "tier": "diamond", "name": "鑽稜", "price": 8, "currency": "tower_shards", "desc": "鑽階塔皮膚 · 鑽階塔專用"},
}
const SHOP_LAYOUT := [
	["frame_gold", "frame_frost", "theme_night"],
	["theme_dawn", "title_master", "title_veteran"],
	["chest", "silver_250", "silver_1250"],
]
const SHOP_DISPLAY := {
	"chest": {"type": "chest", "name": "寶箱 ×1", "price": GEM_CHEST_PRICE, "currency": "gems", "desc": "塔 1 抽＋怪 2 抽＋銀幣 20"},
	"silver_250": {"type": "silver", "name": "銀幣 250", "price": 10, "currency": "gems", "desc": "1 寶石＝25 銀幣", "silver": 250},
	"silver_1250": {"type": "silver", "name": "銀幣 1,250", "price": 50, "currency": "gems", "desc": "1 寶石＝25 銀幣", "silver": 1250},
}

const MISSIONS := {
	"daily": [
		{"id": "d_play", "name": "熱身", "stat": "matches", "goal": 2, "silver": 50, "gems": 5, "desc": "完成 2 場對局（棄權唔計）"},
		{"id": "d_podium", "name": "上頒獎台", "stat": "podiums", "goal": 1, "silver": 40, "gems": 6, "desc": "任一對局入頭 3 名"},
		{"id": "d_chest", "name": "開箱手氣", "stat": "chests_opened", "goal": 2, "silver": 30, "gems": 4, "desc": "打開 2 個寶箱"},
	],
	"weekly": [
		{"id": "w_play", "name": "每週活躍", "stat": "matches", "goal": 12, "silver": 300, "gems": 25, "desc": "本週完成 12 場對局（棄權唔計）"},
		{"id": "w_win", "name": "每週冠軍", "stat": "wins", "goal": 3, "silver": 250, "gems": 20, "desc": "本週第 1 名 3 次"},
		{"id": "w_star", "name": "穩步成長", "stat": "star_ups", "goal": 3, "silver": 150, "gems": 15, "desc": "本週升星 3 次"},
	],
}

const TOWER_ORDER := [
	"arrow", "cannon", "frost", "watcher", "tesla", "venom",
	"sniper", "flame", "amplifier", "armorBreaker", "vault", "twin",
]
const MONSTER_ORDER := [
	"swarm", "grunt", "runner", "mossling",
	"bat", "shield", "shade", "brute",
	"bomber", "berserker", "healer", "ram",
	"splitter", "gargoyle", "colossus", "warlord",
	"assassin", "immortal", "dragon", "titan",
]
const ALL_CARD_IDS := TOWER_ORDER + MONSTER_ORDER

const TOWER_UPGRADE_COST_MULT := {2: 1.8, 3: 2.6, 4: 3.4, 5: 4.2}
const TOWER_LEVEL_MODS := {
	1: {"damage": 1.0, "hp": 1.0, "range": 0.0},
	2: {"damage": 1.6, "hp": 1.5, "range": 0.3},
	3: {"damage": 2.3, "hp": 2.0, "range": 0.6},
	4: {"damage": 3.0, "hp": 2.5, "range": 0.9},
	5: {"damage": 3.7, "hp": 3.0, "range": 1.2},
}
const MONSTER_UPGRADE_COST_MULT := {2: 1.5, 3: 2.2, 4: 3.0, 5: 3.9}
const MONSTER_LEVEL_MODS := {
	1: {"hp": 1.0, "armor": 0, "speed": 1.0},
	2: {"hp": 1.35, "armor": 1, "speed": 1.05},
	3: {"hp": 1.75, "armor": 2, "speed": 1.10},
	4: {"hp": 2.2, "armor": 3, "speed": 1.15},
	5: {"hp": 2.7, "armor": 4, "speed": 1.20},
}

# ---------------------------------------------------------------------------
# 防禦塔（12 種）；anti_air = 可鎖定飛行怪；冇 anti_air 嘅攻擊塔只打地面
# ---------------------------------------------------------------------------
const TOWERS := {
	"arrow": {
		"name": "箭塔", "short": "箭", "tier": "wood", "cost": 40, "hp": 160.0, "damage": 11.0,
		"interval": 0.7, "range": 3.5, "targeting": "first", "anti_air": true,
		"color": Color("#6fcfae"),
		"desc": "單體輸出，性價比最高，起迷宮主力；可對空。",
	},
	"cannon": {
		"name": "砲塔", "short": "砲", "tier": "silver", "cost": 75, "hp": 130.0, "damage": 30.0,
		"interval": 1.8, "range": 3.0, "splash": 1.2, "targeting": "first",
		"anti_air": false, "color": Color("#ff9a4d"),
		"desc": "濺射 1.2 格，優先打最前（first），清怪海；只打地面。",
	},
	"frost": {
		"name": "冰塔", "short": "冰", "tier": "bronze", "cost": 55, "hp": 110.0, "damage": 6.0,
		"interval": 1.0, "range": 2.8, "slow": {"pct": 0.3, "duration": 1.6},
		"targeting": "first", "anti_air": true, "color": Color("#86cdf5"),
		"desc": "命中減速 30%，持續 1.6 秒，拖住高速怪；可對空。",
	},
	"watcher": {
		"name": "哨塔", "short": "哨", "tier": "bronze", "cost": 50, "hp": 90.0, "damage": 6.0,
		"interval": 0.8, "range": 4.0, "reveals": true, "targeting": "first",
		"anti_air": true, "color": Color("#a48cec"),
		"desc": "反隱範圍等於射程；可對空。只有佢可以照出幽影／暗影刺客。",
	},
	"tesla": {
		"name": "電塔", "short": "電", "tier": "silver", "cost": 85, "hp": 120.0, "damage": 16.0,
		"interval": 1.1, "range": 3.2, "chain": 2, "targeting": "first",
		"anti_air": true, "color": Color("#ffd166"),
		"desc": "連鎖閃電跳 2 個額外目標，不減傷；可對空。",
	},
	"venom": {
		"name": "毒塔", "short": "毒", "tier": "bronze", "cost": 60, "hp": 100.0, "damage": 5.0,
		"interval": 1.0, "range": 3.0, "poison": {"dps": 5.0, "duration": 3.0},
		"targeting": "first", "anti_air": false, "color": Color("#8ad86a"),
		"desc": "中毒 5/秒持續 3 秒，無視護甲；只打地面。",
	},
	"sniper": {
		"name": "狙擊塔", "short": "狙", "tier": "gold", "cost": 90, "hp": 100.0, "damage": 55.0,
		"interval": 2.2, "range": 5.5, "targeting": "strongest", "anti_air": true,
		"color": Color("#ff7d87"),
		"desc": "超遠射程，優先打最高 HP 目標；可對空。",
	},
	"flame": {
		"name": "火焰塔", "short": "焰", "tier": "bronze", "cost": 70, "hp": 120.0, "damage": 4.0,
		"interval": 0.6, "range": 2.2, "aoe": true, "targeting": "all",
		"anti_air": false, "color": Color("#ff9a4d"),
		"desc": "範圍脈衝，同時燒範圍內全部地面敵人。",
	},
	"amplifier": {
		"name": "增幅塔", "short": "增", "tier": "diamond", "cost": 75, "hp": 110.0, "damage": 0.0,
		"interval": 0.0, "range": 2.5, "buff": {"interval_pct": 0.2, "radius": 2.5},
		"targeting": "first", "color": Color("#a48cec"),
		"desc": "周圍塔攻速 +20%，唔疊加（對所有塔有效）。",
	},
	"armorBreaker": {
		"name": "破甲塔", "short": "破", "tier": "silver", "cost": 70, "hp": 110.0, "damage": 0.0,
		"interval": 0.0, "range": 3.0, "shred": {"armor": 4.0, "radius": 3.0},
		"targeting": "first", "ground_only": true, "color": Color("#ffb38a"),
		"desc": "周圍地面敵人護甲 −4，唔疊加；唔影響飛行怪。",
	},
	"vault": {
		"name": "金庫塔", "short": "金", "tier": "gold", "cost": 75, "hp": 120.0, "damage": 0.0,
		"interval": 0.0, "range": 0.0, "income_bonus": 5, "targeting": "first",
		"color": Color("#ffd166"),
		"desc": "每次收入結算額外 +5 資，升級再 +2。",
	},
	"twin": {
		"name": "雙管塔", "short": "雙", "tier": "gold", "cost": 90, "hp": 130.0, "damage": 9.0,
		"interval": 0.6, "range": 3.2, "targets": 2, "targeting": "first",
		"anti_air": true, "color": Color("#86cdf5"),
		"desc": "同時攻擊 2 個目標，射速快；可對空。",
	},
}

# ---------------------------------------------------------------------------
# 怪獸（20 種，五級）
# unit_cost × count = 每次派出總價；income_gain 為「每次派出」永久加嘅收入。
# ---------------------------------------------------------------------------
const MONSTERS := {
	# ---- 木 Wood ----
	"swarm": {
		"name": "蟲群", "short": "蟲", "tier": "wood", "unit_cost": 3, "count": 12,
		"income_gain": 3, "hp": 22.0, "armor": 0.0, "speed": 1.7, "bounty": 2,
		"leak_damage": 1, "traits": [], "color": Color("#a8e6cf"),
		"desc": "數量最多、最便宜；清唔切就係血漏。",
	},
	"grunt": {
		"name": "小兵", "short": "兵", "tier": "wood", "unit_cost": 5, "count": 10,
		"income_gain": 4, "hp": 40.0, "armor": 0.0, "speed": 1.4, "bounty": 3,
		"leak_damage": 1, "traits": [], "color": Color("#8ccf68"),
		"desc": "標準基礎怪模板（基礎波用）。",
	},
	"runner": {
		"name": "疾行", "short": "行", "tier": "wood", "unit_cost": 8, "count": 6,
		"income_gain": 4, "hp": 45.0, "armor": 0.0, "speed": 2.6, "bounty": 5,
		"leak_damage": 1, "traits": [], "color": Color("#ff9a4d"),
		"desc": "移速高但血防偏少。",
	},
	"mossling": {
		"name": "苔蘚怪", "short": "苔", "tier": "wood", "unit_cost": 9, "count": 5,
		"income_gain": 4, "hp": 75.0, "armor": 1.0, "speed": 1.0, "bounty": 6,
		"leak_damage": 1, "traits": ["regen"], "regen": {"hp_per_sec": 3.0},
		"color": Color("#7fd3b4"),
		"desc": "每秒回血 3；木階嘅「打唔死」入門版。",
	},
	# ---- 銅 Bronze ----
	"bat": {
		"name": "飛蝠", "short": "蝠", "tier": "bronze", "unit_cost": 13, "count": 4,
		"income_gain": 5, "hp": 55.0, "armor": 0.0, "speed": 1.8, "bounty": 9,
		"leak_damage": 1, "traits": ["flying"], "color": Color("#a48cec"),
		"desc": "飛行：直線飛越，只有對空塔打得到。",
	},
	"shield": {
		"name": "盾衛", "short": "盾", "tier": "bronze", "unit_cost": 14, "count": 4,
		"income_gain": 5, "hp": 150.0, "armor": 1.0, "speed": 1.2, "bounty": 10,
		"leak_damage": 1, "traits": ["shield"], "shield": {"amount": 35.0, "interval": 5.0},
		"color": Color("#9bd7f5"),
		"desc": "護盾每 5 秒回 35。",
	},
	"shade": {
		"name": "幽影", "short": "影", "tier": "bronze", "unit_cost": 15, "count": 4,
		"income_gain": 5, "hp": 70.0, "armor": 0.0, "speed": 1.9, "bounty": 11,
		"leak_damage": 1, "traits": ["invisible"], "color": Color("#a892d8"),
		"desc": "隱身：哨塔 3 格內先照到。",
	},
	"brute": {
		"name": "重甲", "short": "甲", "tier": "bronze", "unit_cost": 16, "count": 3,
		"income_gain": 4, "hp": 200.0, "armor": 4.0, "speed": 0.9, "bounty": 11,
		"leak_damage": 2, "traits": [], "color": Color("#c3b2f2"),
		"desc": "高防、移速偏低；前期箭塔打唔入。",
	},
	# ---- 銀 Silver ----
	"bomber": {
		"name": "自爆兵", "short": "爆", "tier": "silver", "unit_cost": 20, "count": 4,
		"income_gain": 7, "hp": 80.0, "armor": 0.0, "speed": 1.6, "bounty": 14,
		"leak_damage": 2, "traits": ["bomb"], "bomb": {"damage": 40.0, "radius": 1.5},
		"color": Color("#ff9fb0"),
		"desc": "死亡時炸周圍塔 40（半徑 1.5 格）。",
	},
	"berserker": {
		"name": "狂戰士", "short": "狂", "tier": "silver", "unit_cost": 25, "count": 3,
		"income_gain": 7, "hp": 180.0, "armor": 1.0, "speed": 1.1, "bounty": 17,
		"leak_damage": 2, "traits": ["berserk"], "berserk": {"hp_pct": 0.5, "speed_pct": 0.5},
		"color": Color("#ffb38a"),
		"desc": "半血以下加速 50%。",
	},
	"healer": {
		"name": "僧侶", "short": "僧", "tier": "silver", "unit_cost": 26, "count": 3,
		"income_gain": 7, "hp": 95.0, "armor": 0.0, "speed": 1.3, "bounty": 18,
		"leak_damage": 1, "traits": ["heal"], "heal": {"amount": 15.0, "interval": 2.0, "radius": 2.0},
		"color": Color("#ff9fb0"),
		"desc": "每 2 秒治療周圍同伴 15（半徑 2 格）。",
	},
	"ram": {
		"name": "破城", "short": "城", "tier": "silver", "unit_cost": 28, "count": 3,
		"income_gain": 7, "hp": 320.0, "armor": 2.0, "speed": 0.9, "bounty": 20,
		"leak_damage": 2, "traits": ["siege"], "siege": {"damage": 15.0, "radius": 1.5, "interval": 1.0},
		"color": Color("#ffd166"),
		"desc": "拆塔：每秒傷附近塔 15（半徑 1.5 格）。",
	},
	# ---- 金 Gold ----
	"splitter": {
		"name": "分裂體", "short": "裂", "tier": "gold", "unit_cost": 32, "count": 3,
		"income_gain": 9, "hp": 150.0, "armor": 0.0, "speed": 1.2, "bounty": 22,
		"leak_damage": 2, "traits": ["split"], "split": {"type": "grunt", "count": 2},
		"color": Color("#8ad86a"),
		"desc": "死亡時分裂成 2 隻小兵（無賞金）。",
	},
	"gargoyle": {
		"name": "石像鬼", "short": "鬼", "tier": "gold", "unit_cost": 45, "count": 2,
		"income_gain": 8, "hp": 280.0, "armor": 4.0, "speed": 1.4, "bounty": 30,
		"leak_damage": 2, "traits": ["flying"], "color": Color("#b9c6dc"),
		"desc": "飛行＋高防；考對空火力。",
	},
	"colossus": {
		"name": "巨像", "short": "巨", "tier": "gold", "unit_cost": 50, "count": 2,
		"income_gain": 9, "hp": 540.0, "armor": 5.0, "speed": 0.7, "bounty": 35,
		"leak_damage": 3, "traits": ["unslowable"], "color": Color("#b9c6dc"),
		"desc": "免疫減速；高血高甲低速。",
	},
	"warlord": {
		"name": "領主", "short": "主", "tier": "gold", "unit_cost": 55, "count": 2,
		"income_gain": 10, "hp": 430.0, "armor": 3.0, "speed": 0.9, "bounty": 38,
		"leak_damage": 3, "traits": ["aura"], "aura": {"speed_pct": 0.15, "radius": 2.5},
		"color": Color("#ffd166"),
		"desc": "光環：周圍怪獸加速 15%（半徑 2.5 格）。",
	},
	# ---- 鑽 Diamond ----
	"assassin": {
		"name": "暗影刺客", "short": "刺", "tier": "diamond", "unit_cost": 70, "count": 2,
		"income_gain": 13, "hp": 260.0, "armor": 0.0, "speed": 3.0, "bounty": 45,
		"leak_damage": 2, "traits": ["invisible"], "color": Color("#8a86a8"),
		"desc": "隱身＋高速低血防；哨塔一鬆就穿過。",
	},
	"immortal": {
		"name": "不朽者", "short": "朽", "tier": "diamond", "unit_cost": 130, "count": 1,
		"income_gain": 12, "hp": 850.0, "armor": 4.0, "speed": 1.0, "bounty": 62,
		"leak_damage": 4, "traits": ["regen"], "regen": {"hp_per_sec": 25.0},
		"color": Color("#dcd0ff"),
		"desc": "每秒回血 25；要用爆發一次打死。",
	},
	"dragon": {
		"name": "古龍", "short": "龍", "tier": "diamond", "unit_cost": 150, "count": 1,
		"income_gain": 14, "hp": 1100.0, "armor": 6.0, "speed": 0.75, "bounty": 70,
		"leak_damage": 4, "traits": ["flying", "unslowable"], "color": Color("#ffb38a"),
		"desc": "飛行＋免疫減速；要對空高 DPS／破甲。",
	},
	"titan": {
		"name": "攻城泰坦", "short": "泰", "tier": "diamond", "unit_cost": 160, "count": 1,
		"income_gain": 15, "hp": 1400.0, "armor": 7.0, "speed": 0.55, "bounty": 80,
		"leak_damage": 5, "traits": ["siege"], "siege": {"damage": 40.0, "radius": 2.0, "interval": 1.0},
		"color": Color("#ffd166"),
		"desc": "拆塔 40／秒（半徑 2 格）＋高防低速；隻身拆晒成條防線。",
	},
}

const TRAIT_TEXT := {
	"flying": "飛行：直線飛越，只有對空塔打得到",
	"regen": "每秒回血：慢慢回復 HP",
	"invisible": "隱身：只有哨塔 3 格內先會現形",
	"siege": "拆塔：經過塔附近時會攻擊塔",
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
	"gold": "資金不足",
	"noTarget": "冇合法目標",
	"notFound": "搵唔到目標",
	"maxLevel": "已達最高等級",
	"sellLocked": "升級過嘅塔唔可以賣",
	"notInDeck": "呢張卡唔喺你今局嘅牌組入面",
	"summonLocked": "開局 50 秒後先可以派怪",
	"overtime": "加時階段無法再派怪、起塔、升級或拆除",
	"notRunning": "對局未開始或者已經完結",
	"stale": "舊嘅操作序號",
	"rate_limited": "操作太頻密",
	"badSchema": "操作格式錯誤",
	"ai_takeover": "你已經被 AI 接管",
}

# 快捷鍵（display label + Godot keycode）
const BUILD_KEY_LABELS := ["Q", "W", "E", "R", "T", "Y"]
const SUMMON_KEY_LABELS := ["1", "2", "3", "4", "5", "6"]
const BUILD_KEYCODES := [KEY_Q, KEY_W, KEY_E, KEY_R, KEY_T, KEY_Y]
const SUMMON_KEYCODES := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6]
const CAMERA_LEFT_KEYS := [KEY_A, KEY_LEFT]
const CAMERA_RIGHT_KEYS := [KEY_D, KEY_RIGHT]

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
const COL_TIER_NEUTRAL := Color("#8a97b3")

# ---------------------------------------------------------------------------
# Lv3／Lv5 特殊效果（Lv5 取代 Lv3；Lv4 只加數值）
# ---------------------------------------------------------------------------
const LEVEL_EFFECTS := {
	# ---- 塔 ----
	"arrow": {
		"lvl3": {"targets": 2, "text": "雙箭：每次同時攻擊 2 個目標。"},
		"lvl5": {"targets": 3, "text": "三連箭：每次同時攻擊 3 個目標。"},
	},
	"cannon": {
		"lvl3": {"slow_pct": 0.30, "slow_time": 1.0, "text": "震盪爆風：爆風令地面敵人減速 30%，持續 1 秒。"},
		"lvl5": {"slow_pct": 0.40, "slow_time": 1.2, "shred_flat": 3.0, "shred_time": 2.0, "text": "破甲爆風：爆風減速 40%／1.2 秒，並令目標護甲 −3，持續 2 秒。"},
	},
	"frost": {
		"lvl3": {"aoe_radius": 1.0, "text": "冰封：所有攻擊變成範圍 1 格，目標周圍 1 格內敵人同樣受傷及減速。"},
		"lvl5": {"aoe_radius": 1.0, "slow_pct": 0.5, "text": "極寒冰封：所有攻擊變成範圍 1 格；減速效果 +20%（合共 50%）。"},
	},
	"watcher": {
		"lvl3": {"mark_time": 1.5, "mark_vuln": 0.10, "text": "標記：命中標記目標 1.5 秒，令其保持可見並受傷 +10%。"},
		"lvl5": {"mark_time": 2.5, "mark_vuln": 0.20, "mark_radius": 2.0, "text": "鷹眼：標記 2.5 秒、受傷 +20%，並擴散至目標 2 格內所有敵人。"},
	},
	"tesla": {
		"lvl3": {"chain": 4, "chain_gain": 0.10, "chain_single_gain": 0.15, "text": "麻痺電弧：連鎖 +2（共 4 跳），每下一個連鎖目標傷害 +10%；只打單一目標時，每個剩餘連鎖再 +15% 傷害。"},
		"lvl5": {"chain": 6, "chain_gain": 0.15, "chain_single_gain": 0.25, "chain_repeat": true, "text": "雷暴：連鎖 +4（共 6 跳），每下一個連鎖目標傷害 +15%，可重複彈跳同一批目標；只打單一目標時，每個剩餘連鎖再 +25% 傷害。"},
	},
	"venom": {
		"lvl3": {"poison_stack": true, "interval_mult": 0.7, "text": "累毒：毒可無限疊加，每層獨立計時，攻速 +30%。"},
		"lvl5": {"poison_stack": true, "interval_mult": 0.7, "interval": 0.3, "poison_spread": true, "text": "毒王＋累毒：基礎攻速改為 0.3 秒（累毒 +30%）；毒可無限疊加，每層獨立計時；怪獸死亡後把剩餘毒傳播到下一個目標。"},
	},
	"sniper": {
		"lvl3": {"ignore_armor": true, "text": "穿甲彈：攻擊無視目標護甲。"},
		"lvl5": {"ignore_armor": true, "mark_time": 2.0, "mark_vuln": 0.25, "text": "死亡標記：無視護甲，並標記目標 2 秒，令其受到所有傷害 +25%。"},
	},
	"flame": {
		"lvl3": {"burn_dps": 3.0, "burn_time": 2.0, "text": "點燃：命中附加燃燒 3／秒，持續 2 秒。"},
		"lvl5": {"burn_dps": 4.0, "burn_time": 3.0, "burn_explode": true, "burn_explode_damage": 20.0, "burn_explode_radius": 1.5, "text": "爆燃：燃燒 4／秒持續 3 秒；燃燒中死亡會爆炸，對 1.5 格內地面敵人造成 20 傷害。"},
	},
	"amplifier": {
		"lvl3": {"range_bonus": 0.5, "text": "共鳴：光環半徑 +0.5 格。"},
		"lvl5": {"range_bonus": 1.0, "group_bonus_pct": 0.10, "group_min": 3, "text": "共振：光環半徑 +1 格；光環內有 3 座或以上其他塔時，攻速加成額外 +10%。"},
	},
	"armorBreaker": {
		"lvl3": {"armor_floor": -6.0, "text": "破甲深化：領域內地面敵人護甲可降至 −6（負甲即增傷）。"},
		"lvl5": {"range_bonus": 1.0, "shred_bonus": 2.0, "armor_floor": -10.0, "text": "護甲崩解：光環半徑 +1 格、破甲 +2，護甲下限降至 −10。"},
	},
	"vault": {
		"lvl3": {"compound_every": 5, "compound_bonus": 8, "text": "複利：每 5 次收入結算額外 +8 資。"},
		"lvl5": {"compound_every": 3, "compound_bonus": 12, "text": "金庫網絡：每 3 次收入結算額外 +12 資。"},
	},
	"twin": {
		"lvl3": {"focus": true, "text": "集中射擊：少過 2 個目標時，兩管集中打同一目標（傷害 ×2）。"},
		"lvl5": {"targets": 3, "focus": true, "text": "三管齊發：同時攻擊 3 個目標；少過 3 個時剩餘管數集火同一目標。"},
	},
	# ---- 怪獸 ----
	"swarm": {
		"lvl3": {"aoe_resist": 0.5, "text": "散兵：受到濺射／範圍傷害減半。"},
		"lvl5": {"aoe_resist": 0.75, "speed_mult": 1.15, "text": "蟻甲：範圍傷害減至 25%，移速 +15%。"},
	},
	"grunt": {
		"lvl3": {"last_stand_pct": 0.0, "text": "悍勇：首次致命傷保留 1 HP。"},
		"lvl5": {"last_stand_pct": 0.25, "text": "不屈：首次致命傷保留 25% 最大生命。"},
	},
	"runner": {
		"lvl3": {"slow_resist": 0.5, "text": "滑步：減速抗性 50%。"},
		"lvl5": {"slow_resist": 1.0, "text": "殘影：免疫減速（凍結除外）。"},
	},
	"mossling": {
		"lvl3": {"shield_amount": 20.0, "shield_interval": 8.0, "text": "苔膜：獲得 20 點護盾，每 8 秒再生。"},
		"lvl5": {"shield_amount": 45.0, "shield_interval": 5.0, "regen_override": 6.0, "text": "巨苔：護盾 45、每 5 秒再生，回血提升至 6／秒。"},
	},
	"bat": {
		"lvl3": {"tail_speed_mult": 1.4, "text": "俯衝：最後 8 格移速 ×1.4。"},
		"lvl5": {"tail_speed_mult": 1.8, "tail_slow_immune": true, "text": "夜襲：最後 8 格移速 ×1.8，並免疫減速。"},
	},
	"shield": {
		"lvl3": {"shield_break_damage": 25.0, "shield_break_radius": 1.5, "text": "破盾反震：護盾破裂時對 1.5 格內防禦塔造成 25 傷害。"},
		"lvl5": {"shield_amount": 70.0, "shield_interval": 4.0, "shield_break_damage": 45.0, "shield_break_radius": 2.0, "text": "厚盾反震：護盾 70、每 4 秒再生；破裂時對 2 格內防禦塔造成 45 傷害。"},
	},
	"shade": {
		"lvl3": {"hidden_speed_pct": 0.25, "text": "暗步：未被揭示時移速 +25%。"},
		"lvl5": {"hidden_speed_pct": 0.50, "hidden_regen": 5.0, "text": "夜行：未被揭示時移速 +50%，每秒回 5 生命。"},
	},
	"brute": {
		"lvl3": {"shred_mult": 0.5, "text": "重甲板：受到破甲效果減半。"},
		"lvl5": {"shred_mult": 0.0, "armor_bonus": 2.0, "text": "鋼甲：免疫破甲，護甲 +2。"},
	},
	"bomber": {
		"lvl3": {"chain_bomber": true, "chain_radius": 2.0, "text": "連環引信：死亡爆炸引爆 2 格內其他自爆兵（只連鎖一層）。"},
		"lvl5": {"bomb_radius": 2.2, "bomb_damage": 60.0, "chain_bomber": true, "chain_radius": 3.0, "text": "大爆炸：爆炸半徑 2.2、傷害 60；連環引爆半徑 3 格。"},
	},
	"berserker": {
		"lvl3": {"berserk_reduce": 0.20, "text": "血怒：狂暴時（生命 ≤ 50%）受到傷害 −20%。"},
		"lvl5": {"berserk_reduce": 0.35, "last_stand_pct": 0.0, "text": "狂戰不死：狂暴時減傷 35%；首次致命傷保留 1 HP。"},
	},
	"healer": {
		"lvl3": {"cleanse": true, "text": "淨化：治療同時清除目標中毒／燃燒。"},
		"lvl5": {"cleanse": true, "heal_radius": 3.0, "heal_amount": 25.0, "heal_interval": 1.6, "text": "群療：治療半徑 3 格、治療 25、每 1.6 秒一次，並清除中毒。"},
	},
	"ram": {
		"lvl3": {"splash_pct": 0.5, "splash_radius": 1.5, "text": "震裂：攻城攻擊對目標塔 1.5 格內其他塔濺射 50% 傷害。"},
		"lvl5": {"splash_pct": 1.0, "splash_radius": 2.0, "siege_interval_mult": 0.8, "text": "連環破城：濺射半徑 2 格、100% 傷害；攻城間隔縮短至 0.8 秒。"},
	},
	"splitter": {
		"lvl3": {"split_units": [{"type": "grunt", "count": 3}], "text": "分裂：死亡分裂 3 隻步兵。"},
		"lvl5": {"split_units": [{"type": "grunt", "count": 2}, {"type": "runner", "count": 2}], "text": "裂變：死亡分裂 2 隻步兵及 2 隻跑手。"},
	},
	"gargoyle": {
		"lvl3": {"tail_speed_mult": 1.4, "text": "俯衝：最後 8 格移速 ×1.4。"},
		"lvl5": {"tail_speed_mult": 1.8, "damage_cap": 80.0, "text": "石像皮膚：最後 8 格移速 ×1.8；單次傷害上限 80。"},
	},
	"colossus": {
		"lvl3": {"damage_cap": 120.0, "text": "屹立：單次傷害上限 120。"},
		"lvl5": {"damage_cap": 100.0, "regen_override": 15.0, "text": "泰坦之軀：單次傷害上限 100，每秒回 15 生命。"},
	},
	"warlord": {
		"lvl3": {"aura_regen": 6.0, "text": "戰旗：光環內友軍每秒回 6 生命。"},
		"lvl5": {"aura_speed_pct": 0.25, "aura_radius": 3.5, "aura_armor": 2.0, "aura_regen": 6.0, "text": "衝鋒號：光環加速 25%、半徑 3.5 格，友軍護甲 +2，並每秒回 6 生命。"},
	},
	"assassin": {
		"lvl3": {"detect_mult": 0.5, "text": "潛行大師：反隱偵測半徑對其減半。"},
		"lvl5": {"detect_mult": 0.25, "hidden_speed_pct": 0.25, "text": "暗影穿梭：被偵測半徑降至 25%；未被揭示時移速 +25%。"},
	},
	"immortal": {
		"lvl3": {"revive_pct": 0.30, "text": "不朽之軀：首次死亡原地復活，回復 30% 生命。"},
		"lvl5": {"revive_pct": 0.50, "revive_invuln": 1.0, "text": "永生：首次死亡原地復活 50% 生命，並無敵 1 秒。"},
	},
	"dragon": {
		"lvl3": {"breath_damage": 35.0, "text": "龍息：飛到第 13 格時，對同一賽道所有塔造成 35 傷害一次。"},
		"lvl5": {"breath_damage": 70.0, "breath_repeat_damage": 20.0, "breath_interval": 5.0, "text": "滅世龍息：首次對同賽道所有塔造成 70 傷害，之後每 5 秒再造成 20 傷害。"},
	},
	"titan": {
		"lvl3": {"splash_pct": 0.5, "splash_radius": 1.5, "text": "震地：攻城攻擊對目標塔 1.5 格內其他塔濺射 50% 傷害。"},
		"lvl5": {"splash_pct": 1.0, "splash_radius": 2.5, "siege_interval_low_hp_mult": 0.6, "text": "泰坦之怒：濺射半徑 2.5 格、100% 傷害；生命 ≤ 50% 時攻城間隔縮短 40%。"},
	},
}


# ---------------------------------------------------------------------------
# 數值 helper（弱型別玩家，避開對 Simulation 內部類別嘅循環依賴）
# ---------------------------------------------------------------------------
static func star_stat_multiplier(star: int) -> float:
	return float(STAR_STAT_MULTIPLIER.get(clampi(star, 1, MAX_STARS), 1.0))


static func max_level_for_star(star: int) -> int:
	if star >= LEVEL5_STAR:
		return MAX_LEVEL
	if star >= LEVEL4_STAR:
		return 4
	return BASE_MAX_LEVEL


static func level_effect(card_id: String, level: int) -> Dictionary:
	if level >= 5:
		return LEVEL_EFFECTS.get(card_id, {}).get("lvl5", {})
	if level >= 3:
		return LEVEL_EFFECTS.get(card_id, {}).get("lvl3", {})
	return {}


static func level_stat_mult(card_id: String, level: int) -> float:
	if not level_effect(card_id, level).is_empty():
		return 1.0
	return float(GENERIC_LEVEL_STAT_BONUS.get(level, 1.0))


static func tower_level_mod(level: int) -> Dictionary:
	return TOWER_LEVEL_MODS.get(level, TOWER_LEVEL_MODS[1])


static func monster_level_mod(level: int) -> Dictionary:
	return MONSTER_LEVEL_MODS.get(level, MONSTER_LEVEL_MODS[1])


static func tower_upgrade_cost(def: Dictionary, target_level: int) -> int:
	if not TOWER_UPGRADE_COST_MULT.has(target_level):
		return -1
	return int(round(float(def["cost"]) * float(TOWER_UPGRADE_COST_MULT[target_level])))


## 同款怪連續出場嘅時間間隔（秒）：保證兩隻之間有足夠距離，外觀唔會疊埋一堆。
## 距離 = 間隔 × 移速；取視覺直徑（2 × 半徑）再乘少少餘量，最少 0.18 秒。
## speed_mult：實際移速倍率（基礎波、關卡效果）；移速越快，所需間隔越短。
static func monster_spawn_stagger(type: String, level: int = 1, speed_mult: float = 1.0) -> float:
	var speed: float = max(0.1, monster_speed_of(type, level) * max(0.01, speed_mult))
	var diameter_tiles: float = 2.0 * float(MONSTER_RADIUS.get(type, 12.0)) / TILE
	return max(MONSTER_SPAWN_STAGGER_MIN, diameter_tiles / speed * MONSTER_SPAWN_GAP_MULT)


static func monster_unit_cost(type: String) -> int:
	var def: Dictionary = MONSTERS.get(type, {})
	if def.is_empty():
		return 0
	return int(def["unit_cost"])


static func monster_count(type: String) -> int:
	var def: Dictionary = MONSTERS.get(type, {})
	if def.is_empty():
		return 0
	return max(1, int(def.get("count", 1)))


static func monster_total_cost(type: String) -> int:
	return monster_unit_cost(type) * monster_count(type)


static func monster_upgrade_cost(type: String, target_level: int) -> int:
	if not MONSTER_UPGRADE_COST_MULT.has(target_level):
		return -1
	var def: Dictionary = MONSTERS.get(type, {})
	if def.is_empty():
		return -1
	return int(round(float(monster_total_cost(type)) * float(MONSTER_UPGRADE_COST_MULT[target_level])))


static func monster_tier(type: String) -> String:
	var def: Dictionary = MONSTERS.get(type, {})
	return str(def.get("tier", "wood"))


static func tier_def(tier_id: String) -> Dictionary:
	return TIERS.get(tier_id, TIERS["wood"])


static func tier_name(tier_id: String) -> String:
	return str(tier_def(tier_id).get("name", "木"))


static func tier_color(tier_id: String) -> Color:
	return tier_def(tier_id).get("color", COL_TIER_NEUTRAL)


static func card_tier(card_id: String) -> String:
	if TOWERS.has(card_id):
		return str(TOWERS[card_id].get("tier", "wood"))
	if MONSTERS.has(card_id):
		return monster_tier(card_id)
	return ""


static func card_shard_tier(card_id: String) -> String:
	return card_tier(card_id)


## 卡牌碎片種類："tower"（塔碎片）／"monster"（怪碎片）；未知 id 回 ""。
static func card_shard_kind(card_id: String) -> String:
	if TOWERS.has(card_id):
		return SHARD_KIND_TOWER
	if MONSTERS.has(card_id):
		return SHARD_KIND_MONSTER
	return ""


static func shard_kind_name(kind: String) -> String:
	if kind == SHARD_KIND_TOWER:
		return "塔"
	if kind == SHARD_KIND_MONSTER:
		return "怪"
	return ""


static func tower_skin_id(tier_id: String) -> String:
	return "tower_skin_%s" % tier_id


static func tower_skin_def(skin_id: String) -> Dictionary:
	if COSMETICS.has(skin_id) and str(COSMETICS[skin_id].get("type", "")) == "tower_skin":
		return COSMETICS[skin_id]
	return {}


static func tower_skin_cost(tier_id: String) -> int:
	return int(TOWER_SKIN_COST.get(tier_id, -1))


static func card_kind_color(card_id: String) -> Color:
	if TOWERS.has(card_id):
		return Color("#4c8fd6")
	return tier_color(card_tier(card_id))


static func card_unlock_cost(card_id: String) -> int:
	if not ALL_CARD_IDS.has(card_id):
		return -1
	return int(tier_def(card_tier(card_id)).get("unlock_cost", 5))


static func star_shard_cost(card_id: String, target_star: int) -> int:
	if target_star <= 1 or target_star > MAX_STARS or not ALL_CARD_IDS.has(card_id):
		return -1
	var step: int = int(tier_def(card_tier(card_id)).get("star_shards_step", 10))
	return step * (target_star - 1)


static func chest_weight(card_id: String) -> int:
	if MONSTERS.has(card_id):
		return int(tier_def(monster_tier(card_id)).get("weight", 1))
	if TOWERS.has(card_id):
		return CHEST_TOWER_WEIGHT
	return 0


static func is_flying(type: String) -> bool:
	var def: Dictionary = MONSTERS.get(type, {})
	return (def.get("traits", []) as Array).has("flying")


## 投射物視覺參數；未知塔款回落 default。
static func shot_fx(tower_type: String) -> Dictionary:
	var fx = SHOT_FX.get(tower_type, null)
	if fx is Dictionary:
		return fx
	return SHOT_FX["default"]


## 投射物飛行秒數（命中時刻）。tesla 用單跳延遲；flame 用脈衝飛行。
static func shot_hit_delay(tower_type: String) -> float:
	var fx: Dictionary = shot_fx(tower_type)
	if fx.has("hop_delay"):
		return float(fx["hop_delay"])
	return float(fx["dur"]) * float(fx["tf"])


static func is_anti_air(tower_type: String) -> bool:
	var def: Dictionary = TOWERS.get(tower_type, {})
	return bool(def.get("anti_air", false))


static func base_wave_number(elapsed: float) -> int:
	if elapsed < BASE_WAVE_FIRST - 1e-6:
		return 0
	return int(floor((elapsed - BASE_WAVE_FIRST) / BASE_WAVE_INTERVAL + 1e-6)) + 1


## 基礎波成長曲線（每波）：
## HP ×1.10／波（第 1 波基礎 grunt 16 HP）、每 4 波 +1 護甲、
## 移速每波 +1%（上限 ×1.4）、每 10 波漏怪傷害 +1（上限 +2）、賞金每波 +4%。
static func base_wave_stats(wave: int) -> Dictionary:
	var w: int = max(1, wave)
	return {
		"wave": w,
		"hp_mult": BASE_WAVE_HP_START * pow(BASE_WAVE_HP_GROWTH, float(w - 1)),
		"armor_bonus": int(floor(float(w) / float(BASE_WAVE_ARMOR_EVERY))),
		"speed_mult": min(BASE_WAVE_SPEED_CAP, 1.0 + BASE_WAVE_SPEED_GROWTH * float(w - 1)),
		"leak_bonus": min(BASE_WAVE_LEAK_CAP_BONUS, int(floor(float(w - 1) / float(BASE_WAVE_LEAK_EVERY)))),
		"bounty_scale": BASE_WAVE_BOUNTY_SCALE * pow(BASE_WAVE_BOUNTY_GROWTH, float(w - 1)),
	}


## 15 分鐘標準對局嘅基礎波總數（首波 10 秒、每 30 秒一波 → 30 波）。
static func base_wave_total() -> int:
	return base_wave_number(MATCH_TIME_LIMIT)


## 指定波數嘅特殊怪設定；冇設定回傳空字典。
static func base_wave_special(wave: int) -> Dictionary:
	return BASE_WAVE_SPECIALS.get(max(1, wave), {})


static func base_wave_is_boss(wave: int) -> bool:
	return bool(base_wave_special(wave).get("boss", false))


# ---------------------------------------------------------------------------
# 局外天賦 helper
# ---------------------------------------------------------------------------
static func xp_need(level: int) -> int:
	if level < 1 or level >= TALENT_LEVEL_CAP:
		return 0
	var k: int = level - 1
	return 25 + 5 * k + int((k * k) / 4)


static func xp_for_level(level: int) -> int:
	if level <= 1:
		return 0
	var cap: int = min(level, TALENT_LEVEL_CAP)
	var total: int = 0
	for l in range(1, cap):
		total += xp_need(l)
	return total


static func level_from_xp(xp: int) -> int:
	var v: int = max(0, xp)
	var lvl: int = 1
	while lvl < TALENT_LEVEL_CAP and v >= xp_for_level(lvl + 1):
		lvl += 1
	return lvl


static func _talent_to_int(v) -> int:
	if v is bool:
		return 1 if v else 0
	if v is int or v is float:
		return int(v)
	if v is String and v.is_valid_int():
		return int(v)
	return 0


static func sanitize_tree_spent(raw_tree, tree: String) -> Dictionary:
	var nodes: Dictionary = TALENT_NODES[tree]
	var out := {"small": [0, 0], "strong": [0, 0], "core": "", "mastery": 0}
	var raw: Dictionary = raw_tree if raw_tree is Dictionary else {}
	var small_nodes: Array = nodes["small"]
	var strong_nodes: Array = nodes["strong"]
	var small_raw = raw.get("small", [])
	for i in range(2):
		var r: int = 0
		if small_raw is Array and i < small_raw.size():
			r = clamp(_talent_to_int(small_raw[i]), 0, int(small_nodes[i]["max_rank"]))
		out["small"][i] = r
	var strong_raw = raw.get("strong", [])
	for i in range(2):
		var r2: int = 0
		if strong_raw is Array and i < strong_raw.size():
			r2 = clamp(_talent_to_int(strong_raw[i]), 0, int(strong_nodes[i]["max_rank"]))
		var link: int = int(strong_nodes[i].get("link", i))
		if int(out["small"][link]) < int(small_nodes[link]["max_rank"]):
			r2 = 0
		out["strong"][i] = r2
	var core_id: String = ""
	var raw_core = raw.get("core", "")
	if raw_core is String:
		core_id = raw_core
	var valid_core: bool = false
	for c in nodes["cores"]:
		if str(c["id"]) == core_id:
			valid_core = true
			break
	if not valid_core:
		core_id = ""
	var small_sum: int = int(out["small"][0]) + int(out["small"][1])
	var strong_sum: int = int(out["strong"][0]) + int(out["strong"][1])
	if small_sum < int(TALENT_TIER_POINTS["small"]) or strong_sum < int(TALENT_TIER_POINTS["strong"]):
		core_id = ""
	if core_id == "":
		out["core"] = ""
		out["mastery"] = 0
	else:
		out["core"] = core_id
		out["mastery"] = clamp(_talent_to_int(raw.get("mastery", 0)), 0, TALENT_MASTERY_MAX_RANK)
	return out


static func _read_tree_spent(spent, tree: String) -> Dictionary:
	var src: Dictionary = spent if spent is Dictionary else {}
	return sanitize_tree_spent(src.get(tree, {}), tree)


static func talent_points_spent(spent: Dictionary) -> int:
	var src: Dictionary = spent if spent is Dictionary else {}
	var total: int = 0
	for tree in TALENT_TREES:
		var t: Dictionary = _read_tree_spent(src, tree)
		total += int(t["small"][0]) + int(t["small"][1])
		total += int(t["strong"][0]) + int(t["strong"][1])
		if str(t["core"]) != "":
			total += TALENT_CORE_COST
		total += int(t["mastery"])
	return total


static func talent_mods(spent: Dictionary) -> Dictionary:
	var src: Dictionary = spent if spent is Dictionary else {}

	# tower：t_s_hp 0, t_s_dmg 1；t_k_hp 0 (link 0), t_k_dmg 1 (link 1)
	var t: Dictionary = _read_tree_spent(src, "tower")
	var ts0: int = int(t["small"][0])
	var ts1: int = int(t["small"][1])
	var tk0: int = int(t["strong"][0])
	var tk1: int = int(t["strong"][1])
	var t_core: String = str(t["core"])
	var t_mastery: int = int(t["mastery"])
	var t_hp: float = 1.0 + 0.03 * ts0 + 0.06 * tk0
	var t_dmg: float = 1.0 + 0.02 * ts1 + 0.04 * tk1
	var t_interval: float = 1.0
	var t_build: float = 1.0
	var t_upgrade: float = 1.0
	if t_core == "break":
		t_dmg *= 1.0 + 0.15 + 0.015 * t_mastery
	elif t_core == "swift":
		t_interval = max(0.50, 1.0 - 0.15 - 0.006 * t_mastery)
	elif t_core == "artisan":
		t_build = max(0.50, 1.0 - 0.15 - 0.005 * t_mastery)
		t_upgrade = max(0.50, 1.0 - 0.20 - 0.015 * t_mastery)

	# monster：m_s_hp 0, m_s_spd 1；m_k_hp 0, m_k_spd 1
	var mn: Dictionary = _read_tree_spent(src, "monster")
	var ms0: int = int(mn["small"][0])
	var ms1: int = int(mn["small"][1])
	var mk0: int = int(mn["strong"][0])
	var mk1: int = int(mn["strong"][1])
	var m_core: String = str(mn["core"])
	var m_mastery: int = int(mn["mastery"])
	var m_hp: float = 1.0 + 0.03 * ms0 + 0.06 * mk0
	var m_spd: float = 1.0 + 0.02 * ms1 + 0.04 * mk1
	var m_armor: float = 0.0
	var m_upgrade: float = 1.0
	var wave_count: int = BASE_WAVE_COUNT
	var wave_hp: float = 1.0
	var wave_leak: int = 0
	if m_core == "beast":
		m_hp += 0.20 + 0.02 * m_mastery
		m_armor = 1.0
	elif m_core == "warlord":
		m_spd += 0.12 + 0.01 * m_mastery
		m_upgrade = 0.75
	elif m_core == "tide":
		wave_count = BASE_WAVE_COUNT + 1
		wave_hp = 1.10 + 0.01 * m_mastery
		wave_leak = 1

	# gold：g_s_start 0, g_s_income 1；g_k_start 0, g_k_income 1
	var g: Dictionary = _read_tree_spent(src, "gold")
	var gs0: int = int(g["small"][0])
	var gs1: int = int(g["small"][1])
	var gk0: int = int(g["strong"][0])
	var gk1: int = int(g["strong"][1])
	var g_core: String = str(g["core"])
	var g_mastery: int = int(g["mastery"])
	var start_gold: int = 3 * gs0 + 6 * gk0
	var income: int = 1 * gs1 + 2 * gk1
	var bounty_mult: float = 1.0
	var vault_bonus: int = 0
	var vault_cost: float = 1.0
	if g_core == "tax":
		income += 2
		vault_bonus += int(floor(float(g_mastery) / 5.0))
	elif g_core == "bounty":
		bounty_mult = 1.30 + 0.02 * g_mastery
	elif g_core == "vault":
		vault_bonus += 3
		vault_cost = max(0.50, 1.0 - 0.20 - 0.01 * g_mastery)

	return {
		"tower_hp_mult": t_hp, "tower_damage_mult": t_dmg, "tower_interval_mult": t_interval,
		"tower_build_mult": t_build, "tower_upgrade_mult": t_upgrade,
		"monster_hp_mult": m_hp, "monster_speed_mult": m_spd, "monster_armor_bonus": m_armor,
		"monster_upgrade_mult": m_upgrade,
		"base_wave_count": wave_count, "base_wave_hp_mult": wave_hp, "base_wave_leak_bonus": wave_leak,
		"start_gold_bonus": start_gold, "income_bonus": income, "bounty_mult": bounty_mult,
		"vault_bonus": vault_bonus, "vault_cost_mult": vault_cost,
		"core": {"tower": t_core, "monster": m_core, "gold": g_core},
	}


static func identity_talent_mods() -> Dictionary:
	return talent_mods({})


static func _owner_talent_mult(owner, key: String) -> float:
	if owner == null:
		return 1.0
	var tm = null
	if owner is Dictionary:
		tm = owner.get("talent_mods", null)
	elif "talent_mods" in owner:
		tm = owner.talent_mods
	if tm is Dictionary and tm.has(key):
		return float(tm[key])
	return 1.0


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
	return base * float(tower_level_mod(level)["damage"]) * star_stat_multiplier(player_card_star(owner, "tower", type)) * level_stat_mult(type, level) * _owner_talent_mult(owner, "tower_damage_mult")


static func tower_range_of(type: String, level: int) -> float:
	return float(TOWERS[type]["range"]) + float(tower_level_mod(level)["range"])


static func tower_max_hp_of(owner, type: String, level: int) -> float:
	return round(float(TOWERS[type]["hp"]) * float(tower_level_mod(level)["hp"]) * star_stat_multiplier(player_card_star(owner, "tower", type)) * level_stat_mult(type, level) * _owner_talent_mult(owner, "tower_hp_mult"))


static func monster_max_hp_of(owner, type: String, level: int) -> float:
	return round(float(MONSTERS[type]["hp"]) * float(monster_level_mod(level)["hp"]) * star_stat_multiplier(player_card_star(owner, "monster", type)) * level_stat_mult(type, level) * _owner_talent_mult(owner, "monster_hp_mult"))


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
		cells.append(Vector2i(col, 4))
		cells.append(Vector2i(col, 6))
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
		var rows: Array = [0, 1, 2, 3] if i % 2 == 0 else [ROWS - 1, ROWS - 2, ROWS - 3, ROWS - 4]
		for row in rows:
			cells.append(Vector2i(col, int(row)))
		i += 1
		col += 3
	return cells


static func zigzag_cells() -> Array:
	var cells: Array = []
	var rows := [3, 6]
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


static func tower_trait_lines(type: String) -> Array:
	var def: Dictionary = TOWERS.get(type, {})
	if def.is_empty():
		return []
	var special: Array = []
	if def.has("splash"):
		special.append("濺射 %s 格" % _num(float(def["splash"])))
	if def.has("slow"):
		var slow: Dictionary = def["slow"]
		special.append("減速 %d%% · %ss" % [int(round(float(slow["pct"]) * 100.0)), _num(float(slow["duration"]))])
	if bool(def.get("reveals", false)):
		special.append("反隱 %s 格（＝射程）" % _num(float(def["range"])))
	if def.has("chain"):
		special.append("連鎖 %d 個目標（不減傷）" % int(def["chain"]))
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
		special.append("周圍地面敵人護甲 −%s" % _num(float(def["shred"]["armor"])))
	if def.has("income_bonus"):
		special.append("每次結算 +%d 資" % int(def["income_bonus"]))
	if str(def.get("targeting", "")) == "strongest":
		special.append("優先攻擊最高 HP 目標")
	if special.is_empty():
		special.append("單體攻擊，優先打最接近出口嘅怪")
	return special


static func tower_tip(type: String, star: int = 1) -> Array:
	var def: Dictionary = TOWERS[type]
	var lines: Array = []
	lines.append("%s · %d 資" % [def["name"], int(def["cost"])])
	if float(def.get("damage", 0.0)) > 0.0:
		lines.append("傷害 %s ／ %ss · 射程 %s 格" % [
			_num(float(def["damage"])), _num(float(def["interval"])), _num(float(def["range"])),
		])
	else:
		lines.append("不攻擊")
	if float(def.get("damage", 0.0)) > 0.0:
		if bool(def.get("anti_air", false)):
			lines.append("可對空（打得到飛行怪）")
		else:
			lines.append("只打地面（打唔到飛行怪）")
	elif bool(def.get("ground_only", false)):
		lines.append("只影響地面怪（唔影響飛行怪）")
	lines.append("%s · 局內最高 Lv%d" % [stars_text(star), max_level_for_star(star)])
	lines.append(" · ".join(tower_trait_lines(type)))
	var lv3: Dictionary = level_effect(type, 3)
	if not lv3.is_empty():
		lines.append("Lv3 %s" % str(lv3.get("text", "")))
		if level_effect(type, 5).is_empty():
			lines.append("Lv5 強化：數值 ×1.2")
	var lv5: Dictionary = level_effect(type, 5)
	if not lv5.is_empty():
		lines.append("Lv5（5★）%s" % str(lv5.get("text", "")))
	return lines


static func monster_tip(type: String, level: int, max_level: int, star: int, upgrade_cost: int) -> Array:
	var def: Dictionary = MONSTERS[type]
	var tier_id: String = monster_tier(type)
	var unit_cost: int = int(def["unit_cost"])
	var count: int = monster_count(type)
	var lines: Array = []
	lines.append("%s · %s階 · %s" % [def["name"], tier_name(tier_id), stars_text(star)])
	lines.append("每次派出：%d 隻 × %d 資 ＝ %d 資" % [count, unit_cost, unit_cost * count])
	lines.append("收入 +%d（每次派出）" % int(def["income_gain"]))
	lines.append("每隻：%s HP · 速度 %s 格／s · 裝甲 %s" % [
		_num(float(def["hp"])), _num(float(def["speed"])), _num(float(def["armor"])),
	])
	lines.append("擊殺賞金 %d／隻 · 漏怪 −%d 生命" % [int(def["bounty"]), int(def["leak_damage"])])
	if level < max_level and upgrade_cost >= 0:
		lines.append("局內 Lv%d／%d · 升級 %d 資（點中央「＋」）" % [level, max_level, upgrade_cost])
	else:
		lines.append("局內 Lv%d／%d（已滿級）" % [level, max_level])
	for trait_id in def["traits"]:
		if TRAIT_TEXT.has(trait_id):
			lines.append(str(TRAIT_TEXT[trait_id]))
	var lv3: Dictionary = level_effect(type, 3)
	if not lv3.is_empty():
		lines.append("Lv3 %s" % str(lv3.get("text", "")))
		if level_effect(type, 5).is_empty():
			lines.append("Lv5 強化：數值 ×1.2")
	var lv5: Dictionary = level_effect(type, 5)
	if not lv5.is_empty():
		lines.append("Lv5（5★）%s" % str(lv5.get("text", "")))
	return lines


static func _num(value: float) -> String:
	if is_equal_approx(value, round(value)):
		return str(int(round(value)))
	return String.num(value, 2)


# ---------------------------------------------------------------------------
# 帳號經濟 helper
# ---------------------------------------------------------------------------
static func _silver_round(base: float) -> int:
	return int(round(base * SILVER_COST_SCALE / 10.0) * 10)


static func silver_unlock_cost(card_id: String) -> int:
	if not ALL_CARD_IDS.has(card_id):
		return -1
	return _silver_round(float(SILVER_U.get(card_tier(card_id), 150)))


static func silver_star_cost(card_id: String) -> int:
	if not ALL_CARD_IDS.has(card_id):
		return -1
	return _silver_round(float(SILVER_STAR.get(card_tier(card_id), 300)))


static func gem_shard_price(card_id: String) -> int:
	if not ALL_CARD_IDS.has(card_id):
		return -1
	return int(GEM_SHARD_PRICE.get(card_tier(card_id), 20))


static func cosmetic_def(item_id: String) -> Dictionary:
	if SHOP_DISPLAY.has(item_id):
		return SHOP_DISPLAY[item_id]
	if COSMETICS.has(item_id):
		return COSMETICS[item_id]
	return {}


static func cosmetic_name(item_id: String) -> String:
	if item_id == "":
		return ""
	return str(cosmetic_def(item_id).get("name", ""))


static func league_division_name(index: int) -> String:
	var i: int = clampi(index, 0, LEAGUE_MAJORS.size() * 3 - 1)
	return "%s %s" % [LEAGUE_MAJORS[i / 3], LEAGUE_SUB_NAMES[i % 3]]


## 由聯賽分導出段位（唔另存）。回傳 major_index／sub_index／floor／ceil／next_at 等。
static func league_division_for(points: int) -> Dictionary:
	var p: int = max(0, points)
	var major_index: int = 0
	for i in range(LEAGUE_MAJORS.size()):
		if p >= int(LEAGUE_MAJOR_FLOORS[i]):
			major_index = i
	var floors: Array = LEAGUE_SUB_FLOORS[major_index]
	var sub_index: int = 0
	for s in range(3):
		if p >= int(floors[s]):
			sub_index = s
	var floor_v: int = int(floors[sub_index])
	var last_major: int = LEAGUE_MAJORS.size() - 1
	var top: bool = major_index == last_major and sub_index == 2
	var ceil_v: int = -1
	if not top:
		if sub_index < 2:
			ceil_v = int(floors[sub_index + 1]) - 1
		else:
			ceil_v = int(LEAGUE_MAJOR_FLOORS[major_index + 1]) - 1
	var index: int = major_index * 3 + sub_index
	var next_name: String = ""
	var next_at: int = -1
	if not top:
		next_at = ceil_v + 1
		next_name = league_division_name(index + 1)
	return {
		"index": index,
		"major_index": major_index,
		"sub_index": sub_index,
		"major": str(LEAGUE_MAJORS[major_index]),
		"sub": str(LEAGUE_SUB_NAMES[sub_index]),
		"name": "%s %s" % [LEAGUE_MAJORS[major_index], LEAGUE_SUB_NAMES[sub_index]],
		"floor": floor_v,
		"ceil": ceil_v,
		"major_floor": int(LEAGUE_MAJOR_FLOORS[major_index]),
		"color": LEAGUE_MAJOR_COLORS.get(LEAGUE_MAJORS[major_index], COL_TIER_NEUTRAL),
		"next_at": next_at,
		"next_name": next_name,
		"top": top,
	}


static func mission_def(period: String, id: String) -> Dictionary:
	var list: Array = MISSIONS.get(period, [])
	for m in list:
		if str(m.get("id", "")) == id:
			return m
	return {}
