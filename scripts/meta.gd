class_name GameMeta
extends RefCounted
## 局外成長：卡牌收藏（解鎖／星級／碎片／塔萬能碎片／怪萬能碎片）、銀幣／寶石、里程碑、成就、
## 寶箱、聯賽、每日／每週任務、裝飾、牌組、預設、教學／音效設定。
## 對應 line-td 嘅 game/cards/inventory.ts + engine/save.ts，存成單一 user://profile.json（v5）。
## 規格：docs/design/economy-ranked/design-pack.md、design-pack-ranked.md、design-pack-selected.md、
## docs/design/talent/design-pack.md（v5：局外天賦）

const PROFILE_VERSION := 5
const INVENTORY_VERSION := 4
const DEFAULT_PATH := "user://profile.json"

var path: String = DEFAULT_PATH
var inventory: Dictionary = {}
var deck: Dictionary = {}
var presets: Dictionary = {}
var tutorial_seen: bool = false
var muted: bool = false
var silver: int = 0
var gems: int = 0
var stats: Dictionary = {}
var milestones: Dictionary = {}
var achievements: Dictionary = {}
var cosmetics: Dictionary = {}
var ranked: Dictionary = {}
var missions: Dictionary = {}
## 局外天賦：{"xp": int, "spent": {tree: {small, strong, core, mastery}}}。
var talent: Dictionary = {}
## 載入舊檔（v1–v3）並完成遷移時設 true（用嚟決定要唔要即刻原子寫入）。
var migrated_from_legacy: bool = false
## 測試用：唔為 null 時取代系統日期（{year, month, day}）；正常遊玩設 null。
var clock_override = null


func _init(profile_path: String = DEFAULT_PATH) -> void:
	path = profile_path
	load_profile()


# ---------------------------------------------------------------------------
# 初始值／正規化
# ---------------------------------------------------------------------------
static func _empty_universal_pool() -> Dictionary:
	var pool: Dictionary = {}
	for tier in GameData.UNIVERSAL_TIERS:
		pool[tier] = 0
	return pool


## 萬能碎片分兩種（tower／monster），每種各有五階，互不通用。
static func _empty_universal_pools() -> Dictionary:
	var out: Dictionary = {}
	for kind in GameData.SHARD_KINDS:
		out[kind] = _empty_universal_pool()
	return out


static func create_initial_inventory() -> Dictionary:
	var cards: Dictionary = {}
	for id in GameData.ALL_CARD_IDS:
		cards[id] = {
			"unlocked": GameData.STARTER_CARD_IDS.has(id),
			"stars": 1,
			"shards": 0,
		}
	return {
		"version": INVENTORY_VERSION,
		"cards": cards,
		"chests": 0,
		"universal_shards": _empty_universal_pools(),
	}


static func create_initial_stats() -> Dictionary:
	return {
		"matches": 0, "wins": 0, "podiums": 0, "chests_opened": 0,
		"silver_earned": 0, "gems_earned": 0, "star_ups": 0, "unlocks": 0,
	}


static func _empty_tower_skins() -> Dictionary:
	var out: Dictionary = {}
	for tier in GameData.UNIVERSAL_TIERS:
		out[tier] = ""
	return out


static func create_initial_cosmetics() -> Dictionary:
	return {
		"titles": [], "owned": [],
		"equipped": {"title": "", "frame": "", "theme": ""},
		"tower_skins": _empty_tower_skins(),
	}


static func create_initial_ranked(season: String = "", seed_value: int = 0) -> Dictionary:
	return {
		"season": season, "points": 0, "peak_points": 0, "season_peak": 0,
		"placement_left": GameData.LEAGUE_PLACEMENT_MATCHES,
		"season_matches": 0, "season_wins": 0, "season_podiums": 0,
		"streak": 0, "best_streak": 0, "bottom_streak": 0, "shield_used": false,
		"ranked_day": "", "ranked_today": 0,
		"ghost_seed": seed_value, "ghost_anchor": 300,
		"pending_match": false, "settled_season": "",
		"settlement_pending": false, "last_settlement": {},
	}


static func create_initial_spent() -> Dictionary:
	return {
		"tower": {"small": [0, 0], "strong": [0, 0], "core": "", "mastery": 0},
		"monster": {"small": [0, 0], "strong": [0, 0], "core": "", "mastery": 0},
		"gold": {"small": [0, 0], "strong": [0, 0], "core": "", "mastery": 0},
	}


static func create_initial_talent() -> Dictionary:
	return {"xp": 0, "spent": create_initial_spent()}


static func normalize_talent(raw) -> Dictionary:
	if not (raw is Dictionary):
		return create_initial_talent()
	var data: Dictionary = raw
	var xp: int = clampi(_to_int(data.get("xp", 0), 0), 0, GameData.XP_TOTAL_CAP)
	var out: Dictionary = create_initial_spent()
	var raw_spent = data.get("spent", {})
	if raw_spent is Dictionary:
		for tree in GameData.TALENT_TREES:
			out[tree] = GameData.sanitize_tree_spent(raw_spent.get(tree, {}), tree)
	if GameData.talent_points_spent(out) > GameData.level_from_xp(xp):
		out = create_initial_spent()
	return {"xp": xp, "spent": out}


static func xp_need(level: int) -> int:
	return GameData.xp_need(level)


static func xp_for_level(level: int) -> int:
	return GameData.xp_for_level(level)


static func level_from_xp(xp: int) -> int:
	return GameData.level_from_xp(xp)


static func _empty_mission_period(period: String) -> Dictionary:
	var out: Dictionary = {}
	for m in GameData.MISSIONS.get(period, []):
		out[str(m["id"])] = {"progress": 0, "claimed": false}
	return out


static func _to_float(value, fallback: float) -> float:
	if value is int or value is float or value is bool:
		var f: float = float(value)
		return f if is_finite(f) else fallback
	if value is String and (value as String).is_valid_float():
		return (value as String).to_float()
	return fallback


static func _to_int(value, fallback: int = 0) -> int:
	return int(floor(_to_float(value, float(fallback))))


static func normalize_inventory(raw) -> Dictionary:
	var base: Dictionary = create_initial_inventory()
	if not (raw is Dictionary):
		return base
	var data: Dictionary = raw
	var raw_version: int = int(floor(_to_float(data.get("version", 2), 2.0)))
	# 卡牌 entry 結構（unlocked／shards）由 v3 起；v1／v2 舊檔全部當已解鎖。
	var legacy: bool = raw_version < 3
	var cards_raw = data.get("cards", null)
	var universal: Dictionary = _empty_universal_pools()
	var universal_raw = data.get("universal_shards", null)
	if universal_raw is Dictionary and (universal_raw.get("tower", null) is Dictionary or universal_raw.get("monster", null) is Dictionary):
		for kind in GameData.SHARD_KINDS:
			var pool_raw = universal_raw.get(kind, null)
			if pool_raw is Dictionary:
				for tier in GameData.UNIVERSAL_TIERS:
					var value: float = _to_float(pool_raw.get(tier, 0), 0.0)
					universal[kind][tier] = max(0, int(floor(value)))
	else:
		# v3 或更舊：單一 flat 池（塔怪共用）。平均分半，單數餘數歸怪碎片。
		for tier in GameData.UNIVERSAL_TIERS:
			var value: float = 0.0
			if universal_raw is Dictionary:
				value = _to_float(universal_raw.get(tier, 0), 0.0)
			var total: int = max(0, int(floor(value)))
			var tower_part: int = int(floor(float(total) / 2.0))
			universal[GameData.SHARD_KIND_TOWER][tier] = tower_part
			universal[GameData.SHARD_KIND_MONSTER][tier] = total - tower_part
	if cards_raw is Dictionary:
		for id in GameData.ALL_CARD_IDS:
			var entry = cards_raw.get(id, null)
			if not (entry is Dictionary):
				if legacy:
					base["cards"][id]["unlocked"] = true
				continue
			var has_v3: bool = entry.has("unlocked") or entry.has("shards")
			var unlocked: bool = false
			if has_v3:
				unlocked = entry.get("unlocked", false) == true
			elif legacy:
				unlocked = true
			else:
				unlocked = bool(base["cards"][id]["unlocked"])
			var stars: float = _to_float(entry.get("stars", 1), 1.0)
			var shards: float
			if entry.has("shards"):
				shards = _to_float(entry.get("shards", 0), 0.0)
			else:
				shards = _to_float(entry.get("copies", 0), 0.0)
			var star_count: int = clampi(int(floor(stars)), 1, GameData.MAX_STARS)
			var shard_count: int = max(0, int(floor(shards)))
			if not unlocked:
				star_count = 1
			base["cards"][id] = {
				"unlocked": unlocked,
				"stars": star_count,
				"shards": shard_count,
			}
	# 5★ 唔應該再有原始碎片；異常值 1:1 轉去同階、同類（塔／怪）萬能碎片。
	for id in GameData.ALL_CARD_IDS:
		var card: Dictionary = base["cards"][id]
		if int(card["stars"]) >= GameData.MAX_STARS and int(card["shards"]) > 0:
			var tier: String = GameData.card_tier(id)
			var kind: String = GameData.card_shard_kind(id)
			if kind != "" and universal[kind].has(tier):
				universal[kind][tier] = int(universal[kind][tier]) + int(card["shards"])
			card["shards"] = 0
	var chests: float = _to_float(data.get("chests", 0), 0.0)
	base["chests"] = max(0, int(floor(chests)))
	base["universal_shards"] = universal
	base["version"] = INVENTORY_VERSION
	return base


static func _inv_unlocked(inv, card_id: String) -> bool:
	if not (inv is Dictionary):
		return true
	var cards = (inv as Dictionary).get("cards", null)
	if not (cards is Dictionary):
		return true
	var entry = (cards as Dictionary).get(card_id, null)
	if not (entry is Dictionary):
		return false
	return bool((entry as Dictionary).get("unlocked", false))


static func normalize_deck(raw, inv = null) -> Dictionary:
	var fallback: Dictionary = {
		"tower_cards": GameData.DEFAULT_TOWER_DECK.duplicate(),
		"monster_cards": GameData.DEFAULT_MONSTER_DECK.duplicate(),
	}
	if not (raw is Dictionary):
		return fallback
	var data: Dictionary = raw
	var towers: Array = []
	var monsters: Array = []
	if data.get("tower_cards", null) is Array:
		for id in data["tower_cards"]:
			if id is String and GameData.TOWER_ORDER.has(id) and not towers.has(id):
				if inv == null or _inv_unlocked(inv, id):
					towers.append(id)
	if data.get("monster_cards", null) is Array:
		for id in data["monster_cards"]:
			if id is String and GameData.MONSTER_ORDER.has(id) and not monsters.has(id):
				if inv == null or _inv_unlocked(inv, id):
					monsters.append(id)
	if towers.size() != GameData.DECK_SIZE or monsters.size() != GameData.DECK_SIZE:
		return fallback
	return {"tower_cards": towers, "monster_cards": monsters}


static func create_default_presets() -> Dictionary:
	return {"single": [null, null, null], "double": [null, null, null]}


static func normalize_preset_slot(raw):
	if not (raw is Dictionary):
		return null
	var data: Dictionary = raw
	var towers: Array = []
	if data.get("tower_cards", null) is Array:
		for item in data["tower_cards"]:
			if item is String:
				towers.append(item)
	var monsters: Array = []
	if data.get("monster_cards", null) is Array:
		for item in data["monster_cards"]:
			if item is String:
				monsters.append(item)
	var saved_at: float = _to_float(data.get("saved_at", 0), 0.0)
	return {
		"tower_cards": towers,
		"monster_cards": monsters,
		"saved_at": max(0, int(floor(saved_at))),
	}


static func normalize_presets(raw) -> Dictionary:
	var base: Dictionary = create_default_presets()
	if not (raw is Dictionary):
		return base
	var data: Dictionary = raw
	for mode in ["single", "double"]:
		var src = data.get(mode, null)
		if not (src is Array):
			continue
		var slots: Array = []
		for i in range(3):
			slots.append(normalize_preset_slot(src[i]) if i < src.size() else null)
		base[mode] = slots
	return base


static func normalize_stats(raw) -> Dictionary:
	var base: Dictionary = create_initial_stats()
	if not (raw is Dictionary):
		return base
	for key in base.keys():
		base[key] = max(0, _to_int(raw.get(key, 0), 0))
	return base


static func normalize_milestones(raw) -> Dictionary:
	var claimed: int = 0
	if raw is Dictionary:
		var c: int = max(0, _to_int(raw.get("claimed", 0), 0))
		for th in GameData.MILESTONE_THRESHOLDS:
			if c >= int(th):
				claimed = int(th)
	return {"claimed": claimed}


static func normalize_achievements(raw) -> Dictionary:
	var known: Array = []
	for def in GameData.ACHIEVEMENTS:
		known.append(str(def["id"]))
	var claimed: Array = []
	if raw is Dictionary and raw.get("claimed", null) is Array:
		for id in raw["claimed"]:
			if id is String and known.has(id) and not claimed.has(id):
				claimed.append(id)
	return {"claimed": claimed}


static func normalize_cosmetics(raw) -> Dictionary:
	var base: Dictionary = create_initial_cosmetics()
	if not (raw is Dictionary):
		return base
	var data: Dictionary = raw
	var owned: Array = []
	if data.get("owned", null) is Array:
		for id in data["owned"]:
			if id is String and GameData.COSMETICS.has(id) and not owned.has(id):
				owned.append(id)
	var titles: Array = []
	if data.get("titles", null) is Array:
		for id in data["titles"]:
			if id is String and GameData.COSMETICS.has(id) and str(GameData.COSMETICS[id].get("type", "")) == "title" and not titles.has(id):
				titles.append(id)
				if not owned.has(id):
					owned.append(id)
	var eq_raw = data.get("equipped", null)
	var equipped: Dictionary = {"title": "", "frame": "", "theme": ""}
	for slot in ["title", "frame", "theme"]:
		var id: String = ""
		if eq_raw is Dictionary:
			var v = eq_raw.get(slot, "")
			if v is String:
				id = v
		if id == "":
			continue
		if slot == "title":
			if titles.has(id):
				equipped["title"] = id
		elif owned.has(id) and str(GameData.COSMETICS.get(id, {}).get("type", "")) == slot:
			equipped[slot] = id
	var skins: Dictionary = _empty_tower_skins()
	var skins_raw = data.get("tower_skins", null)
	if skins_raw is Dictionary:
		for tier in GameData.UNIVERSAL_TIERS:
			var sid = skins_raw.get(tier, "")
			if not (sid is String) or sid == "":
				continue
			var def: Dictionary = GameData.COSMETICS.get(sid, {})
			if owned.has(sid) and str(def.get("type", "")) == "tower_skin" and str(def.get("tier", "")) == tier:
				skins[tier] = sid
	base["owned"] = owned
	base["titles"] = titles
	base["equipped"] = equipped
	base["tower_skins"] = skins
	return base


func normalize_ranked(raw, season: String) -> Dictionary:
	var base: Dictionary = create_initial_ranked(season, 0)
	if not (raw is Dictionary):
		base["ghost_seed"] = _new_ghost_seed()
		return base
	var d: Dictionary = raw
	var saved_season: String = str(d.get("season", "")) if d.get("season", null) is String else ""
	base["season"] = saved_season if saved_season != "" else season
	base["points"] = max(0, _to_int(d.get("points", 0), 0))
	base["peak_points"] = max(int(base["points"]), _to_int(d.get("peak_points", 0), 0))
	base["season_peak"] = max(int(base["points"]), _to_int(d.get("season_peak", 0), 0))
	base["placement_left"] = clampi(_to_int(d.get("placement_left", GameData.LEAGUE_PLACEMENT_MATCHES), GameData.LEAGUE_PLACEMENT_MATCHES), 0, GameData.LEAGUE_PLACEMENT_MATCHES)
	base["season_matches"] = max(0, _to_int(d.get("season_matches", 0), 0))
	base["season_wins"] = clampi(_to_int(d.get("season_wins", 0), 0), 0, int(base["season_matches"]))
	base["season_podiums"] = clampi(_to_int(d.get("season_podiums", 0), 0), 0, int(base["season_matches"]))
	base["streak"] = max(0, _to_int(d.get("streak", 0), 0))
	base["best_streak"] = max(int(base["streak"]), _to_int(d.get("best_streak", 0), 0))
	base["bottom_streak"] = max(0, _to_int(d.get("bottom_streak", 0), 0))
	base["shield_used"] = d.get("shield_used", false) == true
	base["ranked_day"] = str(d.get("ranked_day", "")) if d.get("ranked_day", null) is String else ""
	base["ranked_today"] = max(0, _to_int(d.get("ranked_today", 0), 0))
	base["ghost_seed"] = _to_int(d.get("ghost_seed", 0), 0)
	base["ghost_anchor"] = max(0, _to_int(d.get("ghost_anchor", 300), 300))
	base["pending_match"] = d.get("pending_match", false) == true
	base["settled_season"] = str(d.get("settled_season", "")) if d.get("settled_season", null) is String else ""
	base["settlement_pending"] = d.get("settlement_pending", false) == true
	var ls = d.get("last_settlement", null)
	base["last_settlement"] = ls.duplicate(true) if ls is Dictionary else {}
	return base


static func _normalize_mission_period(period: String, raw) -> Dictionary:
	var out: Dictionary = _empty_mission_period(period)
	if not (raw is Dictionary):
		return out
	for m in GameData.MISSIONS.get(period, []):
		var id: String = str(m["id"])
		var entry = raw.get(id, null)
		if entry is Dictionary:
			out[id] = {
				"progress": clampi(_to_int(entry.get("progress", 0), 0), 0, int(m["goal"])),
				"claimed": entry.get("claimed", false) == true,
			}
	return out


# ---------------------------------------------------------------------------
# 日期（本地時間；測試可設 clock_override）
# ---------------------------------------------------------------------------
func _now_date_dict() -> Dictionary:
	if clock_override is Dictionary:
		return clock_override
	var d: Dictionary = Time.get_date_dict_from_system()
	return {"year": int(d.get("year", 2026)), "month": int(d.get("month", 1)), "day": int(d.get("day", 1))}


func current_season_id() -> String:
	var d: Dictionary = _now_date_dict()
	return "%04d-%02d" % [int(d["year"]), int(d["month"])]


func today_string() -> String:
	var d: Dictionary = _now_date_dict()
	return "%04d-%02d-%02d" % [int(d["year"]), int(d["month"]), int(d["day"])]


func week_start_string() -> String:
	var d: Dictionary = _now_date_dict()
	var y: int = int(d["year"])
	var m: int = int(d["month"])
	var day: int = int(d["day"])
	var unix: int = int(Time.get_unix_time_from_datetime_dict({
		"year": y, "month": m, "day": day, "hour": 12, "minute": 0, "second": 0,
	}))
	var unix_day: int = int(floor(float(unix) / 86400.0))
	var weekday: int = posmod(unix_day + 4, 7)  # 0=Sunday, 1=Monday, ...（1970-01-01 係星期四）
	var back: int = (weekday + 6) % 7
	return Time.get_date_string_from_unix_time(unix - back * 86400)


static func days_in_month(year: int, month: int) -> int:
	var days := [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
	if month < 1 or month > 12:
		return 30
	if month == 2 and ((year % 4 == 0 and year % 100 != 0) or year % 400 == 0):
		return 29
	return int(days[month - 1])


static func days_in_season(season: String) -> int:
	var parts: PackedStringArray = season.split("-")
	if parts.size() != 2:
		return 30
	if not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return 30
	return days_in_month(int(parts[0]), int(parts[1]))


func days_left_in_season() -> int:
	var d: Dictionary = _now_date_dict()
	var total: int = days_in_month(int(d["year"]), int(d["month"]))
	return max(1, total - int(d["day"]) + 1)


func season_clock_back() -> bool:
	return str(ranked.get("season", "")) > current_season_id()


func normalize_missions(raw) -> Dictionary:
	var day: String = today_string()
	var week: String = week_start_string()
	var out: Dictionary = {
		"day": day, "daily": _empty_mission_period("daily"),
		"week": week, "weekly": _empty_mission_period("weekly"),
	}
	if not (raw is Dictionary):
		return out
	var data: Dictionary = raw
	if str(data.get("day", "")) == day and data.get("daily", null) is Dictionary:
		out["daily"] = _normalize_mission_period("daily", data["daily"])
	if str(data.get("week", "")) == week and data.get("weekly", null) is Dictionary:
		out["weekly"] = _normalize_mission_period("weekly", data["weekly"])
	return out


# ---------------------------------------------------------------------------
# 存檔（原子寫入：temp → backup → rename；主檔壞／唔見就讀 .bak）
# ---------------------------------------------------------------------------
func backup_path() -> String:
	return path + ".bak"


func temp_path() -> String:
	return path + ".tmp"


func _reset_defaults() -> void:
	inventory = create_initial_inventory()
	deck = normalize_deck(null)
	presets = create_default_presets()
	tutorial_seen = false
	muted = false
	silver = 0
	gems = 0
	stats = create_initial_stats()
	milestones = {"claimed": 0}
	achievements = {"claimed": []}
	cosmetics = create_initial_cosmetics()
	ranked = create_initial_ranked(current_season_id(), _new_ghost_seed())
	missions = normalize_missions(null)
	talent = create_initial_talent()
	migrated_from_legacy = false


func _apply_profile(data: Dictionary) -> void:
	inventory = normalize_inventory(data.get("inventory", null))
	deck = normalize_deck(data.get("deck", null), inventory)
	presets = normalize_presets(data.get("presets", null))
	tutorial_seen = data.get("tutorial_seen", false) == true
	muted = data.get("muted", false) == true
	migrated_from_legacy = false
	var raw_version: int = int(floor(_to_float(data.get("version", 3), 3.0)))
	if raw_version >= PROFILE_VERSION:
		silver = max(0, _to_int(data.get("silver", 0), 0))
		gems = max(0, _to_int(data.get("gems", 0), 0))
		stats = normalize_stats(data.get("stats", null))
		milestones = normalize_milestones(data.get("milestones", null))
		achievements = normalize_achievements(data.get("achievements", null))
		cosmetics = normalize_cosmetics(data.get("cosmetics", null))
		ranked = normalize_ranked(data.get("ranked", null), current_season_id())
		missions = normalize_missions(data.get("missions", null))
		talent = normalize_talent(data.get("talent", {}))
	elif raw_version == 4:
		# v4 舊檔：舊欄位照讀，天賦由 Lv1 開始（唔 backfill XP）。
		silver = max(0, _to_int(data.get("silver", 0), 0))
		gems = max(0, _to_int(data.get("gems", 0), 0))
		stats = normalize_stats(data.get("stats", null))
		milestones = normalize_milestones(data.get("milestones", null))
		achievements = normalize_achievements(data.get("achievements", null))
		cosmetics = normalize_cosmetics(data.get("cosmetics", null))
		ranked = normalize_ranked(data.get("ranked", null), current_season_id())
		missions = normalize_missions(data.get("missions", null))
		talent = create_initial_talent()
		migrated_from_legacy = true
	else:
		_migrate_v3_to_v4()
		# 清走 _migrate_v3_to_v4() 內 _check_milestones 可能派嘅 XP。
		talent = create_initial_talent()
	if int(ranked.get("ghost_seed", 0)) == 0:
		ranked["ghost_seed"] = _new_ghost_seed()


## v1／v2 → v3 normalizer 之後嘅舊檔：送 3,000 銀幣＋追溯里程碑＋4 項狀態成就；聯賽全新。
## 逐個未領里程碑派銀幣＋寶石；其餘計數（首勝／首星／場數／精英）由 0 起。
func _migrate_v3_to_v4() -> void:
	migrated_from_legacy = true
	silver = GameData.LEGACY_GIFT_SILVER
	gems = 0
	stats = create_initial_stats()
	milestones = {"claimed": 0}
	achievements = {"claimed": []}
	cosmetics = create_initial_cosmetics()
	ranked = create_initial_ranked(current_season_id(), _new_ghost_seed())
	missions = normalize_missions(null)
	_check_milestones()
	_check_achievements()


func _load_from(candidate: String) -> bool:
	if not FileAccess.file_exists(candidate):
		return false
	var file: FileAccess = FileAccess.open(candidate, FileAccess.READ)
	if file == null:
		return false
	var text: String = file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(text) != OK:
		return false
	var parsed = json.data
	if not (parsed is Dictionary):
		return false
	_apply_profile(parsed)
	return true


func load_profile() -> void:
	_reset_defaults()
	migrated_from_legacy = false
	# 主檔唔存在／讀唔到／JSON 壞咗 → 試 .bak；再唔得就維持預設值。
	if _load_from(path):
		pass
	elif _load_from(backup_path()):
		pass
	if migrated_from_legacy:
		# 遷移後即刻原子寫入（舊檔自動轉 .bak）。
		save_profile()


## 回傳 true 表示新檔已經成功成為主檔；失敗時主檔（如有）維持不變。
func save_profile() -> bool:
	var tmp_path: String = temp_path()
	var bak_path: String = backup_path()
	var global_path: String = ProjectSettings.globalize_path(path)
	var global_tmp: String = ProjectSettings.globalize_path(tmp_path)
	var global_bak: String = ProjectSettings.globalize_path(bak_path)
	var base_dir: String = path.get_base_dir()
	if base_dir != "" and base_dir != "user:/":
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(base_dir))
	var data: Dictionary = {
		"version": PROFILE_VERSION,
		"inventory": inventory,
		"deck": deck,
		"presets": presets,
		"tutorial_seen": tutorial_seen,
		"muted": muted,
		"silver": silver,
		"gems": gems,
		"stats": stats,
		"milestones": milestones,
		"achievements": achievements,
		"cosmetics": cosmetics,
		"ranked": ranked,
		"missions": missions,
		"talent": talent,
	}
	# 1) 先寫完整內容去 .tmp（未掂過主檔）
	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.flush()
	var write_err: int = file.get_error()
	file.close()
	if write_err != OK:
		DirAccess.remove_absolute(global_tmp)
		return false
	# 2) 現有主檔轉做 .bak（舊 .bak 先移走）
	var had_primary: bool = FileAccess.file_exists(path)
	if had_primary:
		if FileAccess.file_exists(bak_path):
			DirAccess.remove_absolute(global_bak)
		if DirAccess.rename_absolute(global_path, global_bak) != OK:
			DirAccess.remove_absolute(global_tmp)
			return false
	# 3) .tmp 改名成為新主檔
	if DirAccess.rename_absolute(global_tmp, global_path) != OK:
		if had_primary and FileAccess.file_exists(bak_path):
			DirAccess.rename_absolute(global_bak, global_path)
		DirAccess.remove_absolute(global_tmp)
		return false
	return true


# ---------------------------------------------------------------------------
# 通貨（銀幣／寶石）＋統計
# ---------------------------------------------------------------------------
func get_silver() -> int:
	return silver


func get_gems() -> int:
	return gems


func add_silver(amount: int) -> void:
	if amount == 0:
		return
	silver = max(0, silver + amount)
	if amount > 0:
		stats["silver_earned"] = int(stats.get("silver_earned", 0)) + amount


func add_gems(amount: int) -> void:
	if amount == 0:
		return
	gems = max(0, gems + amount)
	if amount > 0:
		stats["gems_earned"] = int(stats.get("gems_earned", 0)) + amount


# ---------------------------------------------------------------------------
# 卡牌收藏
# ---------------------------------------------------------------------------
func card_entry(card_id: String) -> Dictionary:
	if not inventory["cards"].has(card_id):
		inventory["cards"][card_id] = {
			"unlocked": GameData.STARTER_CARD_IDS.has(card_id),
			"stars": 1,
			"shards": 0,
		}
	return inventory["cards"][card_id]


func is_unlocked(card_id: String) -> bool:
	if not GameData.ALL_CARD_IDS.has(card_id):
		return false
	return bool(card_entry(card_id).get("unlocked", false))


func get_stars(card_id: String) -> int:
	return int(card_entry(card_id).get("stars", 1))


func get_shards(card_id: String) -> int:
	return int(card_entry(card_id).get("shards", 0))


## 萬能碎片：kind = "tower"（塔）或 "monster"（怪），兩池完全唔互通。
func get_universal(kind: String, tier_id: String) -> int:
	var universal = inventory.get("universal_shards", null)
	if not (universal is Dictionary):
		return 0
	var pool = universal.get(kind, null)
	if not (pool is Dictionary):
		return 0
	return int(pool.get(tier_id, 0))


func _set_universal(kind: String, tier_id: String, value: int) -> void:
	if not (inventory.get("universal_shards", null) is Dictionary):
		inventory["universal_shards"] = _empty_universal_pools()
	var universal: Dictionary = inventory["universal_shards"]
	if not (universal.get(kind, null) is Dictionary):
		universal[kind] = _empty_universal_pool()
	universal[kind][tier_id] = max(0, value)


## 碎片升級檢查（同類碎片 10 低階 → 1 高一階；鑽石唔可以再升）。
## 回 {ok, reason: ""|"kind"|"tier"|"max"|"short", from_tier, to_tier, have, need, short, can_times}
func can_upgrade_universal(kind: String, from_tier: String) -> Dictionary:
	var out: Dictionary = {
		"ok": false, "reason": "", "from_tier": from_tier, "to_tier": "",
		"have": 0, "need": GameData.SHARD_UPGRADE_RATE, "short": 0, "can_times": 0,
	}
	if not GameData.SHARD_KINDS.has(kind):
		out["reason"] = "kind"
		return out
	var idx: int = GameData.UNIVERSAL_TIERS.find(from_tier)
	if idx < 0:
		out["reason"] = "tier"
		return out
	var have: int = get_universal(kind, from_tier)
	out["have"] = have
	out["can_times"] = int(floor(float(have) / float(GameData.SHARD_UPGRADE_RATE)))
	if idx >= GameData.UNIVERSAL_TIERS.size() - 1:
		out["reason"] = "max"
		return out
	var to_tier: String = str(GameData.UNIVERSAL_TIERS[idx + 1])
	out["to_tier"] = to_tier
	if have < GameData.SHARD_UPGRADE_RATE:
		out["reason"] = "short"
		out["short"] = GameData.SHARD_UPGRADE_RATE - have
		return out
	out["ok"] = true
	return out


## 同類碎片 10:1 升級（times 次）；成功會扣低階、加高階並儲存。
## 回 {ok, reason, converted, from_tier, to_tier, have, short, after_from, after_to}
func upgrade_universal(kind: String, from_tier: String, times: int = 1, do_save: bool = true) -> Dictionary:
	var check: Dictionary = can_upgrade_universal(kind, from_tier)
	var out: Dictionary = {
		"ok": false, "reason": str(check.get("reason", "")), "converted": 0,
		"from_tier": from_tier, "to_tier": str(check.get("to_tier", "")),
		"have": int(check.get("have", 0)), "short": 0,
		"after_from": get_universal(kind, from_tier) if GameData.SHARD_KINDS.has(kind) else 0,
		"after_to": 0,
	}
	var n: int = max(1, int(times))
	if not bool(check.get("ok", false)):
		if str(out["reason"]) == "short" and n > 1:
			out["short"] = GameData.SHARD_UPGRADE_RATE * n - int(out["have"])
		else:
			out["short"] = int(check.get("short", 0))
		return out
	var cost: int = GameData.SHARD_UPGRADE_RATE * n
	if int(check["have"]) < cost:
		out["reason"] = "short"
		out["short"] = cost - int(check["have"])
		return out
	var to_tier: String = str(check["to_tier"])
	var have: int = get_universal(kind, from_tier)
	_set_universal(kind, from_tier, have - cost)
	var to_have: int = get_universal(kind, to_tier) + n
	_set_universal(kind, to_tier, to_have)
	out["ok"] = true
	out["reason"] = ""
	out["converted"] = n
	out["short"] = 0
	out["after_from"] = get_universal(kind, from_tier)
	out["after_to"] = to_have
	if do_save:
		save_profile()
	return out


func unlocked_count() -> int:
	var n: int = 0
	for id in GameData.ALL_CARD_IDS:
		if is_unlocked(id):
			n += 1
	return n


func _any_card_max() -> bool:
	for id in GameData.ALL_CARD_IDS:
		if is_unlocked(id) and get_stars(id) >= GameData.MAX_STARS:
			return true
	return false


func all_cards_max() -> bool:
	for id in GameData.ALL_CARD_IDS:
		if not is_unlocked(id) or get_stars(id) < GameData.MAX_STARS:
			return false
	return true


## S = 已解鎖卡數 + Σ max(0, stars − 1)（新檔起始 12；全 32 5★ = 160）。
func cards_progress_s() -> int:
	var s: int = 0
	for id in GameData.ALL_CARD_IDS:
		if is_unlocked(id):
			s += 1 + max(0, get_stars(id) - 1)
	return s


func chests() -> int:
	return int(inventory.get("chests", 0))


func add_chests(count: int) -> void:
	inventory["chests"] = max(0, chests() + int(floor(float(count))))


## 派箱：全 32 5★ 時自動轉 15 寶石／箱。回傳實際加入收藏嘅箱數（全部轉寶石＝0）。
## 唔會自己 save（由 caller 一次過 save）。
func award_chest(count: int = 1, do_save: bool = false) -> int:
	var n: int = max(0, int(floor(float(count))))
	if n <= 0:
		return 0
	var added: int = 0
	if all_cards_max():
		add_gems(GameData.GEM_CHEST_ALLMAX_REFUND * n)
		added = 0
	else:
		add_chests(n)
		added = n
	if do_save:
		save_profile()
	return added


## 解鎖檢查：先碎片、再銀幣。回傳 {ok, reason: ""|"shards"|"silver", short}。
func can_unlock(card_id: String) -> Dictionary:
	if not GameData.ALL_CARD_IDS.has(card_id) or is_unlocked(card_id):
		return {"ok": false, "reason": "", "short": 0}
	var cost: int = GameData.card_unlock_cost(card_id)
	if cost < 0:
		return {"ok": false, "reason": "", "short": 0}
	var shard_short: int = max(0, cost - get_shards(card_id))
	if shard_short > 0:
		return {"ok": false, "reason": "shards", "short": shard_short}
	var silver_cost: int = GameData.silver_unlock_cost(card_id)
	var silver_short: int = max(0, silver_cost - silver)
	if silver_short > 0:
		return {"ok": false, "reason": "silver", "short": silver_short}
	return {"ok": true, "reason": "", "short": 0}


func unlock_card(card_id: String) -> bool:
	if not bool(can_unlock(card_id).get("ok", false)):
		return false
	var cost: int = GameData.card_unlock_cost(card_id)
	var silver_cost: int = GameData.silver_unlock_cost(card_id)
	var entry: Dictionary = card_entry(card_id)
	entry["shards"] = get_shards(card_id) - cost
	entry["unlocked"] = true
	entry["stars"] = 1
	silver = max(0, silver - silver_cost)
	stats["unlocks"] = int(stats.get("unlocks", 0)) + 1
	_check_progress()
	save_profile()
	return true


## 混合支付計算：原始碎片先，同階、同類萬能補尾（塔卡用塔萬能，怪卡用怪萬能）。
func split_payment(card_id: String, cost: int) -> Dictionary:
	var tier_id: String = GameData.card_tier(card_id)
	var kind: String = GameData.card_shard_kind(card_id)
	var original: int = get_shards(card_id)
	var universal: int = get_universal(kind, tier_id)
	var use_original: int = min(original, max(0, cost))
	var need: int = max(0, cost - use_original)
	var use_universal: int = min(universal, need)
	return {
		"original": use_original,
		"universal": use_universal,
		"tier": tier_id,
		"kind": kind,
		"can_pay": use_original + use_universal == cost,
		"short": max(0, cost - use_original - use_universal),
	}


## 升星檢查：先碎片（原始＋萬用）、再銀幣。回傳 {ok, reason, short}。
func can_star_up(card_id: String) -> Dictionary:
	if not GameData.ALL_CARD_IDS.has(card_id) or not is_unlocked(card_id):
		return {"ok": false, "reason": "", "short": 0}
	var stars: int = get_stars(card_id)
	if stars >= GameData.MAX_STARS:
		return {"ok": false, "reason": "", "short": 0}
	var cost: int = GameData.star_shard_cost(card_id, stars + 1)
	if cost < 0:
		return {"ok": false, "reason": "", "short": 0}
	var payment: Dictionary = split_payment(card_id, cost)
	if not bool(payment.get("can_pay", false)):
		return {"ok": false, "reason": "shards", "short": int(payment.get("short", 0))}
	var silver_cost: int = GameData.silver_star_cost(card_id)
	var silver_short: int = max(0, silver_cost - silver)
	if silver_short > 0:
		return {"ok": false, "reason": "silver", "short": silver_short}
	return {"ok": true, "reason": "", "short": 0}


func star_up(card_id: String) -> bool:
	if not bool(can_star_up(card_id).get("ok", false)):
		return false
	var entry: Dictionary = card_entry(card_id)
	var stars: int = get_stars(card_id)
	var cost: int = GameData.star_shard_cost(card_id, stars + 1)
	var silver_cost: int = GameData.silver_star_cost(card_id)
	var payment: Dictionary = split_payment(card_id, cost)
	if not bool(payment.get("can_pay", false)):
		return false
	var tier_id: String = GameData.card_tier(card_id)
	var kind: String = GameData.card_shard_kind(card_id)
	entry["shards"] = get_shards(card_id) - int(payment["original"])
	_set_universal(kind, tier_id, get_universal(kind, tier_id) - int(payment["universal"]))
	silver = max(0, silver - silver_cost)
	entry["stars"] = stars + 1
	if int(entry["stars"]) >= GameData.MAX_STARS:
		var leftover: int = get_shards(card_id)
		if leftover > 0:
			_set_universal(kind, tier_id, get_universal(kind, tier_id) + leftover)
			entry["shards"] = 0
	stats["star_ups"] = int(stats.get("star_ups", 0)) + 1
	_mission_add("star_ups", 1)
	_check_progress()
	save_profile()
	return true


## 寶石補片／其他來源加碎片：5★ 卡 1:1 轉同階、同類萬能碎片（塔卡→塔萬能、怪卡→怪萬能）。唔 save。
func add_shards(card_id: String, count: int = 1) -> void:
	if not GameData.ALL_CARD_IDS.has(card_id) or count <= 0:
		return
	var tier_id: String = GameData.card_tier(card_id)
	var kind: String = GameData.card_shard_kind(card_id)
	if get_stars(card_id) >= GameData.MAX_STARS:
		_set_universal(kind, tier_id, get_universal(kind, tier_id) + count)
	else:
		var entry: Dictionary = card_entry(card_id)
		entry["shards"] = get_shards(card_id) + count


## 里程碑（S 門檻）＋成就檢查；自動派獎。回傳今次新增嘅 {silver, gems, xp}。
func _check_progress() -> Dictionary:
	var s0: int = silver
	var g0: int = gems
	var x0: int = int(talent.get("xp", 0))
	_check_milestones()
	_check_achievements()
	return {"silver": silver - s0, "gems": gems - g0, "xp": int(talent.get("xp", 0)) - x0}


func _check_milestones() -> Dictionary:
	var s: int = cards_progress_s()
	var before_claimed: int = int(milestones.get("claimed", 0))
	var claimed: int = before_claimed
	var s_add: int = 0
	var g_add: int = 0
	var new_count: int = 0
	for i in range(GameData.MILESTONE_THRESHOLDS.size()):
		var th: int = int(GameData.MILESTONE_THRESHOLDS[i])
		if th > claimed and s >= th:
			s_add += int(GameData.MILESTONE_SILVER[i])
			g_add += int(GameData.MILESTONE_GEMS[i])
			new_count += 1
			claimed = th
	if claimed != before_claimed:
		milestones["claimed"] = claimed
		silver += s_add
		gems += g_add
		stats["silver_earned"] = int(stats.get("silver_earned", 0)) + s_add
		stats["gems_earned"] = int(stats.get("gems_earned", 0)) + g_add
		var xp_gain: int = _add_xp_raw(GameData.XP_MILESTONE * new_count)
		return {"silver": s_add, "gems": g_add, "xp": xp_gain}
	return {"silver": 0, "gems": 0, "xp": 0}


func _achievement_condition(id: String) -> bool:
	match id:
		"first_win":
			return int(stats.get("wins", 0)) >= 1
		"first_star":
			return int(stats.get("star_ups", 0)) >= 1
		"first_5star":
			return _any_card_max()
		"unlock_4":
			return unlocked_count() >= 16
		"unlock_32":
			return unlocked_count() >= GameData.ALL_CARD_IDS.size()
		"matches_50":
			return int(stats.get("matches", 0)) >= 50
		"matches_200":
			return int(stats.get("matches", 0)) >= 200
		"league_elite":
			return int(GameData.league_division_for(int(ranked.get("peak_points", 0)))["major_index"]) >= 2
		"all_5star":
			return all_cards_max()
	return false


func _check_achievements() -> Array:
	var gained: Array = []
	var claimed: Array = achievements.get("claimed", [])
	for def in GameData.ACHIEVEMENTS:
		var id: String = str(def["id"])
		if claimed.has(id):
			continue
		if not _achievement_condition(id):
			continue
		claimed.append(id)
		var s_add: int = int(def["silver"])
		var g_add: int = int(def["gems"])
		silver += s_add
		gems += g_add
		stats["silver_earned"] = int(stats.get("silver_earned", 0)) + s_add
		stats["gems_earned"] = int(stats.get("gems_earned", 0)) + g_add
		gained.append(id)
	achievements["claimed"] = claimed
	return gained


## 寶箱分池：塔池 12 張、怪池 20 張；滿星卡照留喺池，抽中轉同階萬能碎片。
func chest_tower_pool() -> Array:
	return GameData.TOWER_ORDER.duplicate()


func chest_monster_pool() -> Array:
	return GameData.MONSTER_ORDER.duplicate()


## 合併池（全 32 張，方便檢視／舊測試）；實際開箱用上面兩個池分開抽。
func chest_pool() -> Array:
	return chest_tower_pool() + chest_monster_pool()


## 每次開箱 3 抽用邊個池：先塔池 1 抽，再怪池 2 抽。
func chest_draw_pools() -> Array:
	var pools: Array = []
	for _i in range(GameData.CHEST_TOWER_DRAWS):
		pools.append(chest_tower_pool())
	for _i in range(GameData.CHEST_MONSTER_DRAWS):
		pools.append(chest_monster_pool())
	return pools


## 按權重（怪池跟級別 45/27/16/9/3，塔池固定 25）喺 pool 揀一張。
static func pick_weighted(pool: Array, r: float) -> String:
	var total: int = 0
	for id in pool:
		total += GameData.chest_weight(id)
	if total <= 0:
		return str(pool[0]) if pool.size() > 0 else ""
	var target: float = clampf(r, 0.0, 0.999999) * float(total)
	var acc: int = 0
	for id in pool:
		acc += GameData.chest_weight(id)
		if target < float(acc):
			return str(id)
	return str(pool[pool.size() - 1])


## 開一個寶箱：扣 1 箱，分池抽 CARDS_PER_CHEST 張（塔池 1＋怪池 2）；
## 滿 5★ 轉同階萬能碎片；全 32 5★ 時每抽 +5 寶石；每次 +20 銀幣；計任務同統計。
## rng 可以係 Mulberry32（有 next_float()）；傳 null 就用 randf()。
func open_chest(rng = null) -> Array:
	if chests() <= 0:
		return []
	inventory["chests"] = chests() - 1
	var maxed: bool = all_cards_max()
	var reveals: Array = []
	var draw_pools: Array = chest_draw_pools()
	for i in range(GameData.CARDS_PER_CHEST):
		if maxed:
			gems += GameData.GEM_OPEN_CHEST_ALLMAX
			stats["gems_earned"] = int(stats.get("gems_earned", 0)) + GameData.GEM_OPEN_CHEST_ALLMAX
			reveals.append({
				"card_id": "", "kind": "gem", "amount": GameData.GEM_OPEN_CHEST_ALLMAX,
				"tier": "", "stars": 0, "after_gems": gems,
			})
			continue
		var pool: Array = draw_pools[i] if i < draw_pools.size() else chest_pool()
		var r: float = rng.next_float() if rng != null else randf()
		var card_id: String = pick_weighted(pool, r)
		var entry: Dictionary = card_entry(card_id)
		var tier_id: String = GameData.card_tier(card_id)
		var shard_kind: String = GameData.card_shard_kind(card_id)
		if get_stars(card_id) >= GameData.MAX_STARS:
			_set_universal(shard_kind, tier_id, get_universal(shard_kind, tier_id) + 1)
			reveals.append({
				"card_id": card_id, "kind": "universal", "amount": 1, "tier": tier_id,
				"shard_kind": shard_kind,
				"stars": get_stars(card_id), "after_universal": get_universal(shard_kind, tier_id),
			})
		else:
			entry["shards"] = get_shards(card_id) + 1
			reveals.append({
				"card_id": card_id, "kind": "shard", "amount": 1, "tier": tier_id,
				"shard_kind": shard_kind,
				"stars": get_stars(card_id), "after": get_shards(card_id),
			})
	silver += GameData.SILVER_OPEN_CHEST
	stats["silver_earned"] = int(stats.get("silver_earned", 0)) + GameData.SILVER_OPEN_CHEST
	stats["chests_opened"] = int(stats.get("chests_opened", 0)) + 1
	_mission_add("chests_opened", 1)
	_add_xp_raw(GameData.XP_OPEN_CHEST)
	_check_progress()
	save_profile()
	return reveals


# ---------------------------------------------------------------------------
# 每日／每週任務（C5-C）
# ---------------------------------------------------------------------------
func refresh_missions() -> void:
	missions = normalize_missions(missions)


func _mission_add(stat: String, n: int) -> void:
	if n <= 0:
		return
	refresh_missions()
	for period in ["daily", "weekly"]:
		if not (missions.get(period, null) is Dictionary):
			continue
		for m in GameData.MISSIONS.get(period, []):
			if str(m.get("stat", "")) != stat:
				continue
			var id: String = str(m["id"])
			var entry = missions[period].get(id, null)
			if not (entry is Dictionary):
				continue
			entry["progress"] = clampi(int(entry.get("progress", 0)) + n, 0, int(m["goal"]))


func mission_state(period: String, id: String) -> Dictionary:
	refresh_missions()
	var def: Dictionary = GameData.mission_def(period, id)
	var entry = (missions.get(period, {}) as Dictionary).get(id, null) if missions.get(period, null) is Dictionary else null
	if def.is_empty() or not (entry is Dictionary):
		return {"progress": 0, "goal": 0, "claimed": false, "done": false, "claimable": false}
	var prog: int = clampi(int(entry.get("progress", 0)), 0, int(def["goal"]))
	var claimed: bool = bool(entry.get("claimed", false))
	return {
		"progress": prog, "goal": int(def["goal"]), "claimed": claimed,
		"done": prog >= int(def["goal"]), "claimable": prog >= int(def["goal"]) and not claimed,
	}


func mission_list(period: String) -> Array:
	refresh_missions()
	var out: Array = []
	for m in GameData.MISSIONS.get(period, []):
		var st: Dictionary = mission_state(period, str(m["id"]))
		out.append({
			"id": str(m["id"]), "name": str(m["name"]), "desc": str(m["desc"]),
			"stat": str(m["stat"]), "goal": int(m["goal"]),
			"silver": int(m["silver"]), "gems": int(m["gems"]),
			"progress": int(st["progress"]), "claimed": bool(st["claimed"]),
			"done": bool(st["done"]), "claimable": bool(st["claimable"]),
		})
	return out


## 手動領取；成功回 {ok:true, reason:"", silver, gems, xp}；否則 {ok:false, reason:"unknown"|"claimed"|"not_done", ..., xp:0}。
func claim_mission(period: String, id: String) -> Dictionary:
	refresh_missions()
	var def: Dictionary = GameData.mission_def(period, id)
	if def.is_empty() or not (missions.get(period, null) is Dictionary):
		return {"ok": false, "reason": "unknown", "silver": 0, "gems": 0, "xp": 0}
	var entry = missions[period].get(id, null)
	if not (entry is Dictionary):
		return {"ok": false, "reason": "unknown", "silver": 0, "gems": 0, "xp": 0}
	if bool(entry.get("claimed", false)):
		return {"ok": false, "reason": "claimed", "silver": 0, "gems": 0, "xp": 0}
	if int(entry.get("progress", 0)) < int(def["goal"]):
		return {"ok": false, "reason": "not_done", "silver": 0, "gems": 0, "xp": 0}
	var s_add: int = int(def["silver"])
	var g_add: int = int(def["gems"])
	entry["claimed"] = true
	silver += s_add
	gems += g_add
	stats["silver_earned"] = int(stats.get("silver_earned", 0)) + s_add
	stats["gems_earned"] = int(stats.get("gems_earned", 0)) + g_add
	var xp_gain: int = _add_xp_raw(int(GameData.XP_MISSION.get(period, 0)))
	_check_progress()
	save_profile()
	return {"ok": true, "reason": "", "silver": s_add, "gems": g_add, "xp": xp_gain}


func claimable_missions() -> int:
	refresh_missions()
	var n: int = 0
	for period in ["daily", "weekly"]:
		for m in GameData.MISSIONS.get(period, []):
			if bool(mission_state(period, str(m["id"])).get("claimable", false)):
				n += 1
	return n


# ---------------------------------------------------------------------------
# 裝飾（C6-C）
# ---------------------------------------------------------------------------
func owns_cosmetic(item_id: String) -> bool:
	return (cosmetics.get("owned", []) as Array).has(item_id)


func equipped_cosmetic(slot: String) -> String:
	var eq = cosmetics.get("equipped", null)
	if not (eq is Dictionary):
		return ""
	return str(eq.get(slot, ""))


func _add_owned_cosmetic(item_id: String) -> void:
	if not GameData.COSMETICS.has(item_id):
		return
	if not cosmetics.has("owned") or not (cosmetics["owned"] is Array):
		cosmetics["owned"] = []
	if not (cosmetics["owned"] as Array).has(item_id):
		(cosmetics["owned"] as Array).append(item_id)
	if str(GameData.COSMETICS[item_id].get("type", "")) == "title":
		if not cosmetics.has("titles") or not (cosmetics["titles"] is Array):
			cosmetics["titles"] = []
		if not (cosmetics["titles"] as Array).has(item_id):
			(cosmetics["titles"] as Array).append(item_id)


func _ensure_equipped_slots() -> void:
	if not cosmetics.has("equipped") or not (cosmetics["equipped"] is Dictionary):
		cosmetics["equipped"] = {"title": "", "frame": "", "theme": ""}
	for slot in ["title", "frame", "theme"]:
		if not cosmetics["equipped"].has(slot):
			cosmetics["equipped"][slot] = ""
	if not cosmetics.has("tower_skins") or not (cosmetics["tower_skins"] is Dictionary):
		cosmetics["tower_skins"] = _empty_tower_skins()
	for tier in GameData.UNIVERSAL_TIERS:
		if not cosmetics["tower_skins"].has(tier):
			cosmetics["tower_skins"][tier] = ""


## 某階而家裝備緊嘅塔皮膚 id（""＝無皮膚／原版外觀）。
func equipped_tower_skin(tier_id: String) -> String:
	var skins = cosmetics.get("tower_skins", null)
	if not (skins is Dictionary):
		return ""
	var v = skins.get(tier_id, "")
	return v if v is String else ""


## 五階塔皮膚裝備表副本：{wood: id, bronze: id, ...}。
func tower_skin_map() -> Dictionary:
	var out: Dictionary = _empty_tower_skins()
	var skins = cosmetics.get("tower_skins", null)
	if skins is Dictionary:
		for tier in GameData.UNIVERSAL_TIERS:
			var v = skins.get(tier, "")
			if v is String:
				out[tier] = v
	return out


## 用同階塔萬能碎片買塔皮膚（只收塔碎片；怪碎片唔可以用）。成功自動裝備。
## 回 {ok, reason: ""|"unknown"|"owned"|"shards", short}。
func buy_tower_skin(skin_id: String) -> Dictionary:
	var def: Dictionary = GameData.tower_skin_def(skin_id)
	if def.is_empty():
		return {"ok": false, "reason": "unknown", "short": 0}
	if owns_cosmetic(skin_id):
		return {"ok": false, "reason": "owned", "short": 0}
	var tier_id: String = str(def.get("tier", ""))
	var price: int = int(def.get("price", -1))
	if not GameData.UNIVERSAL_TIERS.has(tier_id) or price < 0:
		return {"ok": false, "reason": "unknown", "short": 0}
	var have: int = get_universal(GameData.SHARD_KIND_TOWER, tier_id)
	if have < price:
		return {"ok": false, "reason": "shards", "short": price - have}
	_set_universal(GameData.SHARD_KIND_TOWER, tier_id, have - price)
	_add_owned_cosmetic(skin_id)
	_ensure_equipped_slots()
	cosmetics["tower_skins"][tier_id] = skin_id
	save_profile()
	return {"ok": true, "reason": "", "short": 0}


func equip_tower_skin(skin_id: String, do_save: bool = true) -> bool:
	var def: Dictionary = GameData.tower_skin_def(skin_id)
	if def.is_empty() or not owns_cosmetic(skin_id):
		return false
	var tier_id: String = str(def.get("tier", ""))
	if not GameData.UNIVERSAL_TIERS.has(tier_id):
		return false
	_ensure_equipped_slots()
	cosmetics["tower_skins"][tier_id] = skin_id
	if do_save:
		save_profile()
	return true


func unequip_tower_skin(tier_id: String, do_save: bool = true) -> bool:
	if not GameData.UNIVERSAL_TIERS.has(tier_id):
		return false
	_ensure_equipped_slots()
	cosmetics["tower_skins"][tier_id] = ""
	if do_save:
		save_profile()
	return true


## 購買裝飾（寶石或銀幣）；成功自動裝備。回 {ok, reason:""|"unknown"|"owned"|"gems"|"silver", short}。
func buy_cosmetic(item_id: String) -> Dictionary:
	if not GameData.COSMETICS.has(item_id):
		return {"ok": false, "reason": "unknown", "short": 0}
	var def: Dictionary = GameData.COSMETICS[item_id]
	if str(def.get("type", "")) == "tower_skin":
		# 塔皮膚要用塔碎片買（buy_tower_skin），唔收寶石／銀幣。
		return {"ok": false, "reason": "unknown", "short": 0}
	var price: int = int(def.get("price", -1))
	if price < 0:
		return {"ok": false, "reason": "unknown", "short": 0}
	if owns_cosmetic(item_id):
		return {"ok": false, "reason": "owned", "short": 0}
	var currency: String = str(def.get("currency", ""))
	if currency == "gems":
		if gems < price:
			return {"ok": false, "reason": "gems", "short": price - gems}
		gems -= price
	elif currency == "silver":
		if silver < price:
			return {"ok": false, "reason": "silver", "short": price - silver}
		silver -= price
	else:
		return {"ok": false, "reason": "unknown", "short": 0}
	_add_owned_cosmetic(item_id)
	_ensure_equipped_slots()
	var type: String = str(def.get("type", ""))
	if ["title", "frame", "theme"].has(type):
		cosmetics["equipped"][type] = item_id
	save_profile()
	return {"ok": true, "reason": "", "short": 0}


func equip_cosmetic(item_id: String, do_save: bool = true) -> bool:
	if item_id == "":
		# 向後兼容設計文件：空字串＝卸下稱號（主選單 pill）。
		_ensure_equipped_slots()
		cosmetics["equipped"]["title"] = ""
		if do_save:
			save_profile()
		return true
	if not GameData.COSMETICS.has(item_id) or not owns_cosmetic(item_id):
		return false
	var type: String = str(GameData.COSMETICS[item_id].get("type", ""))
	if not ["title", "frame", "theme"].has(type):
		return false
	_ensure_equipped_slots()
	cosmetics["equipped"][type] = item_id
	if do_save:
		save_profile()
	return true


func unequip_cosmetic(slot: String) -> bool:
	if not ["title", "frame", "theme"].has(slot):
		return false
	_ensure_equipped_slots()
	cosmetics["equipped"][slot] = ""
	save_profile()
	return true


## 聯賽賽季獎稱號：自動入 owned／titles；若目前冇稱號就自動裝備。唔 save。
func grant_title(item_id: String) -> bool:
	if not GameData.COSMETICS.has(item_id):
		return false
	if str(GameData.COSMETICS[item_id].get("type", "")) != "title":
		return false
	var was_owned: bool = owns_cosmetic(item_id)
	_add_owned_cosmetic(item_id)
	_ensure_equipped_slots()
	if not was_owned and str(cosmetics["equipped"].get("title", "")) == "":
		cosmetics["equipped"]["title"] = item_id
	return not was_owned


## 循環已擁有稱號：[無] + titles；回傳新裝備 id（"" = 無稱號）。
func cycle_title() -> String:
	var list: Array = [""]
	var titles = cosmetics.get("titles", [])
	if titles is Array:
		for t in titles:
			if t is String:
				list.append(t)
	var cur: String = equipped_cosmetic("title")
	var idx: int = list.find(cur)
	var nxt: String = str(list[(idx + 1) % list.size()]) if list.size() > 0 else ""
	_ensure_equipped_slots()
	cosmetics["equipped"]["title"] = nxt
	save_profile()
	return nxt


# ---------------------------------------------------------------------------
# 商店消耗（寶石）
# ---------------------------------------------------------------------------
func buy_chest_with_gems() -> Dictionary:
	if all_cards_max():
		return {"ok": false, "reason": "sold_out", "short": 0}
	if gems < GameData.GEM_CHEST_PRICE:
		return {"ok": false, "reason": "gems", "short": GameData.GEM_CHEST_PRICE - gems}
	gems -= GameData.GEM_CHEST_PRICE
	add_chests(1)
	save_profile()
	return {"ok": true, "reason": "", "short": 0}


func buy_silver(pack_id: String) -> Dictionary:
	var pack: Dictionary = {}
	for p in GameData.GEM_SILVER_PACKS:
		if str(p.get("id", "")) == pack_id:
			pack = p
			break
	if pack.is_empty():
		return {"ok": false, "reason": "unknown", "short": 0}
	var price: int = int(pack["gems"])
	if gems < price:
		return {"ok": false, "reason": "gems", "short": price - gems}
	gems -= price
	add_silver(int(pack["silver"]))
	save_profile()
	return {"ok": true, "reason": "", "short": 0}


func buy_shard_with_gems(card_id: String) -> Dictionary:
	var price: int = GameData.gem_shard_price(card_id)
	if price < 0:
		return {"ok": false, "reason": "unknown", "short": 0}
	if gems < price:
		return {"ok": false, "reason": "gems", "short": price - gems}
	gems -= price
	add_shards(card_id, 1)
	save_profile()
	return {"ok": true, "reason": "", "short": 0}


# ---------------------------------------------------------------------------
# 聯賽（B1–B8；R7／R8）
# ---------------------------------------------------------------------------
static func _new_ghost_seed() -> int:
	var s: int = int(randi() & 0x7fffffff)
	return s if s != 0 else 1


## 開季／換季檢查。回傳 true 表示今次有換季。
func refresh_season() -> bool:
	refresh_missions()
	var cur: String = current_season_id()
	var season: String = str(ranked.get("season", ""))
	if season == cur or season > cur:
		return false
	if season != "" and str(ranked.get("settled_season", "")) != season:
		settle_season(season)
		ranked["settled_season"] = season
	ranked["season"] = cur
	ranked["shield_used"] = false
	ranked["ghost_seed"] = _new_ghost_seed()
	ranked["ghost_anchor"] = max(300, roundi(float(int(ranked.get("peak_points", 0))) * 0.8))
	ranked["season_matches"] = 0
	ranked["season_wins"] = 0
	ranked["season_podiums"] = 0
	ranked["streak"] = 0
	ranked["bottom_streak"] = 0
	ranked["season_peak"] = int(ranked.get("points", 0))
	return true


## 結算指定賽季（自動派獎、軟重置、設 settlement_pending）。回傳 last_settlement（0 場＝{}）。
func settle_season(season: String) -> Dictionary:
	if int(ranked.get("season_matches", 0)) <= 0:
		return {}
	var pts: int = int(ranked.get("points", 0))
	var div: Dictionary = GameData.league_division_for(pts)
	var day: int = days_in_season(season)
	var rank: int = ghost_rank(pts, season, day)
	var major: String = str(div["major"])
	var top10: bool = major == "傳奇" and rank <= GameData.LEAGUE_TOP10_NAMES
	var rewards: Dictionary = GameData.SEASON_REWARDS.get(major, GameData.SEASON_REWARDS["見習"])
	var base_silver: int = int(rewards["silver"])
	var base_gems: int = int(rewards["gems"])
	var chests_add: int = int(rewards["chests"])
	var title: String = str(rewards.get("title", ""))
	var title_id: String = str(rewards.get("title_id", ""))
	var top10_silver: int = GameData.LEAGUE_TOP10_SILVER if top10 else 0
	var top10_gems: int = GameData.LEAGUE_TOP10_GEMS if top10 else 0
	var silver_add: int = base_silver + top10_silver
	var gems_add: int = base_gems + top10_gems
	silver += silver_add
	stats["silver_earned"] = int(stats.get("silver_earned", 0)) + silver_add
	gems += gems_add
	stats["gems_earned"] = int(stats.get("gems_earned", 0)) + gems_add
	var chests_gems: int = 0
	if chests_add > 0:
		if all_cards_max():
			chests_gems = GameData.GEM_CHEST_ALLMAX_REFUND * chests_add
			gems += chests_gems
			stats["gems_earned"] = int(stats.get("gems_earned", 0)) + chests_gems
		else:
			add_chests(chests_add)
	if title_id != "":
		grant_title(title_id)
	var carry: int = floori(float(pts) * GameData.LEAGUE_SOFT_RESET)
	ranked["points"] = carry
	ranked["shield_used"] = false
	ranked["last_settlement"] = {
		"season": season,
		"division": major,
		"sub": str(div["sub"]),
		"points": pts,
		"rank": rank,
		"ghosts": 1 + GameData.LEAGUE_GHOST_COUNT,
		"silver": base_silver,
		"gems": base_gems,
		"chests": chests_add,
		"chest_gems": chests_gems,
		"title": title,
		"title_id": title_id,
		"top10": top10,
		"top10_silver": top10_silver,
		"top10_gems": top10_gems,
		"carry": carry,
	}
	ranked["settlement_pending"] = true
	return (ranked["last_settlement"] as Dictionary).duplicate(true)


func clear_settlement_pending() -> void:
	ranked["settlement_pending"] = false
	save_profile()


func _ghost_factor(r: float) -> float:
	if r < 0.20:
		return lerpf(0.40, 0.70, r / 0.20)
	if r < 0.50:
		return lerpf(0.70, 1.00, (r - 0.20) / 0.30)
	if r < 0.80:
		return lerpf(1.00, 1.30, (r - 0.50) / 0.30)
	if r < 0.95:
		return lerpf(1.30, 1.60, (r - 0.80) / 0.15)
	return lerpf(1.60, 2.20, (r - 0.95) / 0.05)


## 幽靈 i 喺賽季第 day 日嘅分數（決定性；同季用進度、舊季凍結月底）。
func ghost_score(i: int, season: String, day: int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(ranked.get("ghost_seed", 1)) + i * 7919
	var factor: float = _ghost_factor(rng.randf())
	var target: int = roundi(float(int(ranked.get("ghost_anchor", 300))) * factor)
	var t: float = 1.0
	if season == str(ranked.get("season", "")):
		t = clampf(float(day) / float(max(1, days_in_season(season))), 0.0, 1.0)
	return roundi(float(target) * t)


func ghost_suffix_index(i: int) -> int:
	var p: int = i % GameData.GHOST_PREFIXES.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(ranked.get("ghost_seed", 1)) + p * 7919
	rng.randf()  # 同 ghost_score 嘅 factor 抽對齊
	var s0: int = rng.randi_range(0, GameData.GHOST_SUFFIXES.size() - 1)
	if i < GameData.GHOST_PREFIXES.size():
		return s0
	return (s0 + 3) % GameData.GHOST_SUFFIXES.size()


func ghost_name(i: int) -> String:
	var p: int = i % GameData.GHOST_PREFIXES.size()
	return str(GameData.GHOST_PREFIXES[p]) + str(GameData.GHOST_SUFFIXES[ghost_suffix_index(i)])


func ghost_avatar_color(i: int) -> Color:
	var p: int = i % GameData.GHOST_PREFIXES.size()
	return Color.from_hsv(float(absi(hash(GameData.GHOST_PREFIXES[p])) % 360) / 360.0, 0.45, 0.55)


func ghost_rank(points: int, season: String, day: int) -> int:
	var better: int = 0
	for i in range(GameData.LEAGUE_GHOST_COUNT):
		if ghost_score(i, season, day) > points:
			better += 1
	return 1 + better


## 41 人榜（玩家＋40 幽靈）；分數高→低，同分玩家先，其餘按幽靈 index。
func leaderboard(season: String = "", day: int = -1) -> Array:
	var cur_season: String = str(ranked.get("season", ""))
	if season == "":
		season = cur_season
	if day < 0:
		var d: Dictionary = _now_date_dict()
		day = int(d["day"])
		if season != cur_season:
			day = days_in_season(season)
	var pts: int = int(ranked.get("points", 0))
	var entries: Array = []
	entries.append({
		"is_player": true, "name": "你", "score": pts, "ghost_index": -1,
		"color": Color("#ffd166"), "initial": "你",
	})
	for i in range(GameData.LEAGUE_GHOST_COUNT):
		var s: int = ghost_score(i, season, day)
		var nm: String = ghost_name(i)
		entries.append({
			"is_player": false, "name": nm, "score": s, "ghost_index": i,
			"color": ghost_avatar_color(i), "initial": nm.substr(0, 1),
		})
	entries.sort_custom(func(a, b):
		if int(a["score"]) != int(b["score"]):
			return int(a["score"]) > int(b["score"])
		if bool(a["is_player"]) != bool(b["is_player"]):
			return bool(a["is_player"])
		return int(a["ghost_index"]) < int(b["ghost_index"])
	)
	for idx in range(entries.size()):
		entries[idx]["rank"] = idx + 1
	return entries


func player_rank(season: String = "", day: int = -1) -> int:
	for e in leaderboard(season, day):
		if bool(e["is_player"]):
			return int(e["rank"])
	return 1 + GameData.LEAGUE_GHOST_COUNT


## 計分（R7）。回 {delta, base, mult, streak_bonus, bottom_protected}。
func rp_delta(rank: int, today_ordinal: int, streak_before: int, bottom_before: int, placing: bool) -> Dictionary:
	var r: int = clampi(rank, 1, 4)
	if placing:
		var d0: int = int(GameData.LEAGUE_PLACEMENT.get(r, 0))
		return {"delta": d0, "base": d0, "mult": 1.0, "streak_bonus": 0, "bottom_protected": false}
	var base: int = int(GameData.LEAGUE_BASE.get(r, 0))
	if base < 0 and r == 4 and bottom_before >= GameData.LEAGUE_BOTTOM_PROTECT_AFTER:
		return {"delta": 0, "base": 0, "mult": 1.0, "streak_bonus": 0, "bottom_protected": true}
	var mult: float = 1.0
	if base > 0:
		if today_ordinal <= GameData.LEAGUE_DIMINISH_FULL:
			mult = 1.0
		elif today_ordinal <= GameData.LEAGUE_DIMINISH_MID:
			mult = GameData.LEAGUE_DIMINISH_MID_MULT
		else:
			mult = GameData.LEAGUE_DIMINISH_LOW_MULT
	var bonus: int = 0
	if r == 1:
		bonus = GameData.LEAGUE_STREAK_PER * min(streak_before, GameData.LEAGUE_STREAK_CAP)
	return {"delta": roundi(float(base) * mult) + bonus, "base": base, "mult": mult, "streak_bonus": bonus, "bottom_protected": false}


func begin_match() -> void:
	refresh_season()
	ranked["pending_match"] = true
	save_profile()


## 就算中途離開／關窗：當第 4 名，0 銀幣 0 箱（定級就消耗 1 場 ±0）。
func forfeit_pending() -> Dictionary:
	if not bool(ranked.get("pending_match", false)):
		return {}
	return apply_match(4, true)


## 套用一場對局結果（R7 七步）。回傳結算 overlay 需要嘅全部資料。
func apply_match(rank: int, forfeit: bool = false) -> Dictionary:
	refresh_season()
	var r: int = 4 if forfeit else clampi(rank, 1, 4)
	var level_before: int = talent_points_total()
	var xp_before: int = int(talent.get("xp", 0))
	var xp_match: int = 0
	var today: String = today_string()
	if str(ranked.get("ranked_day", "")) != today:
		ranked["ranked_day"] = today
		ranked["ranked_today"] = 0
	var ordinal: int = int(ranked.get("ranked_today", 0)) + 1
	var before_pts: int = int(ranked.get("points", 0))
	var before_div: Dictionary = GameData.league_division_for(before_pts)
	var placing: bool = int(ranked.get("placement_left", 0)) > 0
	var bottom_before: int = int(ranked.get("bottom_streak", 0))
	var streak_before: int = int(ranked.get("streak", 0))
	var calc: Dictionary = rp_delta(r, ordinal, streak_before, bottom_before, placing)
	var delta: int = int(calc["delta"])
	var raw_pts: int = before_pts + delta
	var clamped: bool = raw_pts < 0
	var new_pts: int = clampi(raw_pts, 0, 999999)
	var new_div: Dictionary = GameData.league_division_for(new_pts)
	var shield_protected: bool = false
	if int(new_div["major_index"]) < int(before_div["major_index"]) and not bool(ranked.get("shield_used", false)):
		new_pts = int(before_div["major_floor"])
		ranked["shield_used"] = true
		shield_protected = true
		new_div = GameData.league_division_for(new_pts)
	ranked["points"] = new_pts
	var promoted: bool = int(new_div["index"]) > int(before_div["index"])
	var demoted: bool = int(new_div["index"]) < int(before_div["index"])
	if placing:
		ranked["placement_left"] = max(0, int(ranked.get("placement_left", 0)) - 1)
	var placement_completed: bool = placing and int(ranked.get("placement_left", 0)) == 0
	if r == 1:
		ranked["streak"] = streak_before + 1
		ranked["best_streak"] = max(int(ranked.get("best_streak", 0)), int(ranked["streak"]))
	else:
		ranked["streak"] = 0
	if bool(calc["bottom_protected"]):
		ranked["bottom_streak"] = 0
	elif r == 4:
		ranked["bottom_streak"] = bottom_before + 1
	else:
		ranked["bottom_streak"] = 0
	ranked["ranked_today"] = ordinal
	ranked["season_matches"] = int(ranked.get("season_matches", 0)) + 1
	if r == 1:
		ranked["season_wins"] = int(ranked.get("season_wins", 0)) + 1
	if r <= 3:
		ranked["season_podiums"] = int(ranked.get("season_podiums", 0)) + 1
	ranked["peak_points"] = max(int(ranked.get("peak_points", 0)), new_pts)
	ranked["season_peak"] = max(int(ranked.get("season_peak", 0)), new_pts)
	ranked["pending_match"] = false
	var rank_silver: int = 0
	var chest_gems: int = 0
	var chest_added: int = 0
	if not forfeit:
		xp_match = int(GameData.XP_MATCH_BY_RANK.get(r, 0))
		_add_xp_raw(xp_match)
		rank_silver = int(GameData.RANK_SILVER.get(r, 0))
		silver += rank_silver
		stats["silver_earned"] = int(stats.get("silver_earned", 0)) + rank_silver
		if all_cards_max():
			chest_gems = GameData.GEM_CHEST_ALLMAX_REFUND
			gems += chest_gems
			stats["gems_earned"] = int(stats.get("gems_earned", 0)) + chest_gems
		else:
			add_chests(1)
			chest_added = 1
		stats["matches"] = int(stats.get("matches", 0)) + 1
		if r == 1:
			stats["wins"] = int(stats.get("wins", 0)) + 1
		if r <= 3:
			stats["podiums"] = int(stats.get("podiums", 0)) + 1
		_mission_add("matches", 1)
		if r <= 3:
			_mission_add("podiums", 1)
		if r == 1:
			_mission_add("wins", 1)
	_check_progress()
	var xp_gained: int = 0 if forfeit else int(talent.get("xp", 0)) - xp_before
	var level_after: int = level_before if forfeit else talent_points_total()
	var levels_gained: int = 0 if forfeit else max(0, level_after - level_before)
	save_profile()
	return {
		"rank": r, "forfeit": forfeit,
		"silver": rank_silver, "chest": chest_added, "chest_gems": chest_gems,
		"delta": delta, "before": before_pts, "after": new_pts,
		"placing": placing, "placement_completed": placement_completed,
		"placement_left": int(ranked.get("placement_left", 0)),
		"streak_bonus": int(calc["streak_bonus"]),
		"bottom_protected": bool(calc["bottom_protected"]),
		"shield_protected": shield_protected, "clamped": clamped,
		"promoted": promoted, "demoted": demoted,
		"division_before": before_div, "division_after": new_div,
		"xp_match": xp_match, "xp": xp_gained,
		"level_before": level_before, "level_after": level_after,
		"levels_gained": levels_gained, "points_gained": levels_gained,
	}


# ---------------------------------------------------------------------------
# 牌組＋預設
# ---------------------------------------------------------------------------
func get_deck() -> Dictionary:
	return {"tower_cards": deck["tower_cards"].duplicate(), "monster_cards": deck["monster_cards"].duplicate()}


static func _valid_card_list(cards: Array, pool: Array, size: int) -> bool:
	if cards.size() != size:
		return false
	var seen: Array = []
	for id in cards:
		if not (id is String) or not pool.has(id) or seen.has(id):
			return false
		seen.append(id)
	return true


func _valid_deck_lists(tower_cards: Array, monster_cards: Array) -> bool:
	if not _valid_card_list(tower_cards, GameData.TOWER_ORDER, GameData.DECK_SIZE):
		return false
	if not _valid_card_list(monster_cards, GameData.MONSTER_ORDER, GameData.DECK_SIZE):
		return false
	for id in tower_cards:
		if not is_unlocked(id):
			return false
	for id in monster_cards:
		if not is_unlocked(id):
			return false
	return true


func set_deck(tower_cards: Array, monster_cards: Array) -> bool:
	if not _valid_deck_lists(tower_cards, monster_cards):
		return false
	deck = {
		"tower_cards": tower_cards.duplicate(),
		"monster_cards": monster_cards.duplicate(),
	}
	save_profile()
	return true


func get_presets(mode: String = "single") -> Array:
	var src = presets.get(mode, [null, null, null])
	var out: Array = []
	for i in range(3):
		var slot = src[i] if i < src.size() else null
		out.append(slot.duplicate(true) if slot is Dictionary else null)
	return out


func get_preset(index: int, mode: String = "single") -> Variant:
	if index < 0 or index >= 3:
		return null
	var src = presets.get(mode, [null, null, null])
	if index >= src.size():
		return null
	var slot = src[index]
	if slot is Dictionary:
		return slot.duplicate(true)
	return null


func save_preset(index: int, tower_cards: Array, monster_cards: Array, mode: String = "single") -> bool:
	if mode != "single":
		return false
	if index < 0 or index >= 3:
		return false
	if not _valid_deck_lists(tower_cards, monster_cards):
		return false
	if not presets.has(mode) or not (presets[mode] is Array):
		presets[mode] = [null, null, null]
	var previous = presets[mode][index]
	presets[mode][index] = {
		"tower_cards": tower_cards.duplicate(),
		"monster_cards": monster_cards.duplicate(),
		"saved_at": int(Time.get_unix_time_from_system()),
	}
	if not save_profile():
		presets[mode][index] = previous
		return false
	return true


func clear_preset(index: int, mode: String = "single") -> bool:
	if mode != "single":
		return false
	if index < 0 or index >= 3:
		return false
	if not presets.has(mode) or not (presets[mode] is Array):
		presets[mode] = [null, null, null]
	var previous = presets[mode][index]
	if previous == null:
		return true
	presets[mode][index] = null
	if not save_profile():
		presets[mode][index] = previous
		return false
	return true


func set_tutorial_seen(value: bool) -> void:
	tutorial_seen = value
	save_profile()


func set_muted(value: bool) -> void:
	muted = value
	save_profile()


# ---------------------------------------------------------------------------
# 局外天賦（docs/design/talent/design-pack.md v2）
# ---------------------------------------------------------------------------
## 依 node_id 搵節點定義；唔存在回空 dict。
static func _talent_node_def(node_id: String) -> Dictionary:
	if not GameData.TALENT_NODE_INDEX.has(node_id):
		return {}
	var info: Dictionary = GameData.TALENT_NODE_INDEX[node_id]
	var nodes: Dictionary = GameData.TALENT_NODES[str(info["tree"])]
	match str(info["tier"]):
		"small", "strong":
			return nodes[str(info["tier"])][int(info["idx"])]
		"core":
			return nodes["cores"][int(info["idx"])]
		"mastery":
			return nodes["mastery"]
	return {}


## 加 XP（clamp 封頂），回實際加咗幾多；唔 save。
func _add_xp_raw(amount: int) -> int:
	if amount <= 0:
		return 0
	var cur: int = int(talent.get("xp", 0))
	var next: int = clampi(cur + amount, 0, GameData.XP_TOTAL_CAP)
	talent["xp"] = next
	return next - cur


## 加 XP 後跑 _check_progress()（里程碑等）；回實際加咗幾多。
func add_xp(amount: int) -> int:
	var gained: int = _add_xp_raw(amount)
	_check_progress()
	return gained


func talent_points_total() -> int:
	return GameData.level_from_xp(int(talent.get("xp", 0)))


func talent_points_used() -> int:
	return GameData.talent_points_spent(talent.get("spent", {}))


func talent_available() -> int:
	return max(0, talent_points_total() - talent_points_used())


func talent_core_state(tree: String, core_id: String) -> String:
	if not GameData.TALENT_TREE_NAMES.has(tree):
		return "unknown"
	var found: bool = false
	for c in GameData.TALENT_NODES[tree]["cores"]:
		if str(c["id"]) == core_id:
			found = true
			break
	if not found:
		return "unknown"
	var t: Dictionary = GameData._read_tree_spent(talent.get("spent", {}), tree)
	var chosen_core: String = str(t["core"])
	if chosen_core == core_id:
		return "chosen"
	if chosen_core != "":
		return "locked_core"
	var small_sum: int = int(t["small"][0]) + int(t["small"][1])
	var strong_sum: int = int(t["strong"][0]) + int(t["strong"][1])
	if small_sum < int(GameData.TALENT_TIER_POINTS["small"]) or strong_sum < int(GameData.TALENT_TIER_POINTS["strong"]):
		return "locked_prereq"
	if talent_available() < GameData.TALENT_CORE_COST:
		return "points"
	return "available"


## 回 {ok, reason, id, tier, tree, cost}；reason：unknown／maxRank／coreChosen／locked／points／ok。
func talent_can_buy(node_id: String) -> Dictionary:
	var out: Dictionary = {"ok": false, "reason": "unknown", "id": node_id, "tier": "", "tree": "", "cost": 0}
	if not GameData.TALENT_NODE_INDEX.has(node_id):
		return out
	var info: Dictionary = GameData.TALENT_NODE_INDEX[node_id]
	var tree: String = str(info["tree"])
	var tier: String = str(info["tier"])
	var node: Dictionary = _talent_node_def(node_id)
	if node.is_empty():
		return out
	var cost: int = int(node.get("cost", 1))
	out["tier"] = tier
	out["tree"] = tree
	out["cost"] = cost
	var t: Dictionary = GameData._read_tree_spent(talent.get("spent", {}), tree)
	var avail: int = talent_available()
	match tier:
		"small":
			if int(t["small"][int(info["idx"])]) >= int(node["max_rank"]):
				out["reason"] = "maxRank"
				return out
			if avail < cost:
				out["reason"] = "points"
				return out
		"strong":
			if int(t["strong"][int(info["idx"])]) >= int(node["max_rank"]):
				out["reason"] = "maxRank"
				return out
			var link: int = int(node.get("link", int(info["idx"])))
			var link_node: Dictionary = GameData.TALENT_NODES[tree]["small"][link]
			if int(t["small"][link]) < int(link_node["max_rank"]):
				out["reason"] = "locked"
				return out
			if avail < cost:
				out["reason"] = "points"
				return out
		"core":
			if str(t["core"]) == node_id:
				out["reason"] = "maxRank"
				return out
			if str(t["core"]) != "":
				out["reason"] = "coreChosen"
				return out
			var small_sum: int = int(t["small"][0]) + int(t["small"][1])
			var strong_sum: int = int(t["strong"][0]) + int(t["strong"][1])
			if small_sum < int(GameData.TALENT_TIER_POINTS["small"]) or strong_sum < int(GameData.TALENT_TIER_POINTS["strong"]):
				out["reason"] = "locked"
				return out
			if avail < cost:
				out["reason"] = "points"
				return out
		"mastery":
			if str(t["core"]) == "":
				out["reason"] = "locked"
				return out
			if int(t["mastery"]) >= int(node["max_rank"]):
				out["reason"] = "maxRank"
				return out
			if avail < cost:
				out["reason"] = "points"
				return out
	out["ok"] = true
	out["reason"] = "ok"
	return out


## 成功：small／strong rank+1；core core=id；mastery m+1；save_profile()；回加 rank。
func talent_buy(node_id: String) -> Dictionary:
	var chk: Dictionary = talent_can_buy(node_id)
	if not bool(chk["ok"]):
		return chk
	var info: Dictionary = GameData.TALENT_NODE_INDEX[node_id]
	var tree: String = str(info["tree"])
	var tier: String = str(info["tier"])
	if not (talent.get("spent", null) is Dictionary):
		talent["spent"] = create_initial_spent()
	var spent: Dictionary = talent["spent"]
	var st: Dictionary = GameData.sanitize_tree_spent(spent.get(tree, {}), tree)
	var rank: int = 1
	match tier:
		"small", "strong":
			var i: int = int(info["idx"])
			var arr: Array = st[tier]
			arr[i] = int(arr[i]) + 1
			rank = int(arr[i])
		"core":
			st["core"] = node_id
			rank = 1
		"mastery":
			st["mastery"] = int(st["mastery"]) + 1
			rank = int(st["mastery"])
	spent[tree] = st
	save_profile()
	var out: Dictionary = chk.duplicate()
	out["reason"] = "ok"
	out["rank"] = rank
	return out


## 免費重置 spent、保留 xp；used == 0 回 {ok:false, refunded:0}。
func talent_reset() -> Dictionary:
	var used: int = talent_points_used()
	if used <= 0:
		return {"ok": false, "refunded": 0}
	var xp: int = int(talent.get("xp", 0))
	talent = {"xp": xp, "spent": create_initial_spent()}
	save_profile()
	return {"ok": true, "refunded": used}


func talent_state() -> Dictionary:
	var t: Dictionary = normalize_talent(talent)
	return t.duplicate(true)


func talent_tree_state(tree: String) -> Dictionary:
	if not GameData.TALENT_TREE_NAMES.has(tree):
		return {"used": 0, "available": talent_available(), "core": "", "core_state": {}, "small_sum": 0, "strong_sum": 0}
	var t: Dictionary = GameData._read_tree_spent(talent.get("spent", {}), tree)
	var small_sum: int = int(t["small"][0]) + int(t["small"][1])
	var strong_sum: int = int(t["strong"][0]) + int(t["strong"][1])
	var core: String = str(t["core"])
	var used: int = small_sum + strong_sum + int(t["mastery"])
	if core != "":
		used += GameData.TALENT_CORE_COST
	var core_state: Dictionary = {}
	for c in GameData.TALENT_NODES[tree]["cores"]:
		var cid: String = str(c["id"])
		core_state[cid] = talent_core_state(tree, cid)
	return {
		"used": used, "available": talent_available(), "core": core,
		"core_state": core_state, "small_sum": small_sum, "strong_sum": strong_sum,
	}


func talent_snapshot() -> Dictionary:
	var spent = talent.get("spent", null)
	if not (spent is Dictionary):
		return create_initial_spent()
	return (spent as Dictionary).duplicate(true)


## 例：「塔：破陣＋精研 4｜怪：小 5・強 5｜金：—」；完全冇點 →「—」。
func talent_short_summary() -> String:
	var spent: Dictionary = talent.get("spent", {}) if talent.get("spent", null) is Dictionary else {}
	var parts: Array = []
	var any_spent: bool = false
	for tree in GameData.TALENT_TREES:
		var t: Dictionary = GameData._read_tree_spent(spent, tree)
		var small_sum: int = int(t["small"][0]) + int(t["small"][1])
		var strong_sum: int = int(t["strong"][0]) + int(t["strong"][1])
		var core: String = str(t["core"])
		var mastery: int = int(t["mastery"])
		var prefix: String = str(GameData.TALENT_TREE_SHORT[tree])
		if core != "":
			any_spent = true
			var cname: String = core
			for c in GameData.TALENT_NODES[tree]["cores"]:
				if str(c["id"]) == core:
					cname = str(c["name"])
					break
			var s: String = prefix + "：" + cname
			if mastery > 0:
				s += "＋精研 " + str(mastery)
			parts.append(s)
		elif small_sum + strong_sum > 0:
			any_spent = true
			parts.append(prefix + "：小 " + str(small_sum) + "・強 " + str(strong_sum))
		else:
			parts.append(prefix + "：—")
	if not any_spent:
		return "—"
	return "｜".join(parts)


# ---------------------------------------------------------------------------
# 開局選項（對應 save.ts newMatchOptionsFromSave）
# ---------------------------------------------------------------------------
func new_match_options() -> Dictionary:
	var tower_stars: Dictionary = {}
	var monster_stars: Dictionary = {}
	for id in GameData.TOWER_ORDER:
		tower_stars[id] = get_stars(id)
	for id in GameData.MONSTER_ORDER:
		monster_stars[id] = get_stars(id)
	return {
		"deck": get_deck(),
		"tower_stars": tower_stars,
		"monster_stars": monster_stars,
		"talents": talent_snapshot(),
	}
