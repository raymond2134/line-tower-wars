class_name GameMeta
extends RefCounted
## 局外成長：卡牌收藏（解鎖／星級／碎片／萬能碎片）、寶箱、牌組、預設、教學／音效設定。
## 對應 line-td 嘅 game/cards/inventory.ts + engine/save.ts，存成單一 user://profile.json（v3）。

const PROFILE_VERSION := 3
const DEFAULT_PATH := "user://profile.json"

var path: String = DEFAULT_PATH
var inventory: Dictionary = {}
var deck: Dictionary = {}
var presets: Dictionary = {}
var tutorial_seen: bool = false
var muted: bool = false


func _init(profile_path: String = DEFAULT_PATH) -> void:
	path = profile_path
	load_profile()


# ---------------------------------------------------------------------------
# 初始值／正規化
# ---------------------------------------------------------------------------
static func create_initial_inventory() -> Dictionary:
	var cards: Dictionary = {}
	for id in GameData.ALL_CARD_IDS:
		cards[id] = {
			"unlocked": GameData.STARTER_CARD_IDS.has(id),
			"stars": 1,
			"shards": 0,
		}
	var universal: Dictionary = {}
	for tier in GameData.UNIVERSAL_TIERS:
		universal[tier] = 0
	return {
		"version": PROFILE_VERSION,
		"cards": cards,
		"chests": 0,
		"universal_shards": universal,
	}


static func _to_float(value, fallback: float) -> float:
	if value is int or value is float or value is bool:
		var f: float = float(value)
		return f if is_finite(f) else fallback
	if value is String and (value as String).is_valid_float():
		return (value as String).to_float()
	return fallback


static func normalize_inventory(raw) -> Dictionary:
	var base: Dictionary = create_initial_inventory()
	if not (raw is Dictionary):
		return base
	var data: Dictionary = raw
	var raw_version: int = int(floor(_to_float(data.get("version", 2), 2.0)))
	var legacy: bool = raw_version < PROFILE_VERSION
	var cards_raw = data.get("cards", null)
	var universal: Dictionary = {}
	var universal_raw = data.get("universal_shards", null)
	for tier in GameData.UNIVERSAL_TIERS:
		var value: float = 0.0
		if universal_raw is Dictionary:
			value = _to_float(universal_raw.get(tier, 0), 0.0)
		universal[tier] = max(0, int(floor(value)))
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
	# 5★ 唔應該再有原始碎片；異常值 1:1 轉去同階萬能碎片。
	for id in GameData.ALL_CARD_IDS:
		var card: Dictionary = base["cards"][id]
		if int(card["stars"]) >= GameData.MAX_STARS and int(card["shards"]) > 0:
			var tier: String = GameData.card_tier(id)
			if universal.has(tier):
				universal[tier] = int(universal[tier]) + int(card["shards"])
			card["shards"] = 0
	var chests: float = _to_float(data.get("chests", 0), 0.0)
	base["chests"] = max(0, int(floor(chests)))
	base["universal_shards"] = universal
	base["version"] = PROFILE_VERSION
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


# ---------------------------------------------------------------------------
# 存檔（原子寫入：temp → backup → rename；主檔壞／唔見就讀 .bak）
# ---------------------------------------------------------------------------
func backup_path() -> String:
	return path + ".bak"


func temp_path() -> String:
	return path + ".tmp"


func _apply_profile(data: Dictionary) -> void:
	inventory = normalize_inventory(data.get("inventory", null))
	deck = normalize_deck(data.get("deck", null), inventory)
	presets = normalize_presets(data.get("presets", null))
	tutorial_seen = data.get("tutorial_seen", false) == true
	muted = data.get("muted", false) == true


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
	inventory = create_initial_inventory()
	deck = normalize_deck(null)
	presets = create_default_presets()
	tutorial_seen = false
	muted = false
	# 主檔唔存在／讀唔到／JSON 壞咗 → 試 .bak；再唔得就維持預設值。
	if _load_from(path):
		return
	_load_from(backup_path())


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


func get_universal(tier_id: String) -> int:
	var universal: Dictionary = inventory.get("universal_shards", {})
	return int(universal.get(tier_id, 0))


func _set_universal(tier_id: String, value: int) -> void:
	if not inventory.has("universal_shards"):
		inventory["universal_shards"] = {}
	inventory["universal_shards"][tier_id] = max(0, value)


func chests() -> int:
	return int(inventory.get("chests", 0))


func add_chests(count: int) -> void:
	inventory["chests"] = max(0, chests() + int(floor(float(count))))


func award_chest() -> int:
	add_chests(GameData.CHESTS_PER_MATCH)
	save_profile()
	return chests()


func can_unlock(card_id: String) -> bool:
	if not GameData.ALL_CARD_IDS.has(card_id) or is_unlocked(card_id):
		return false
	var cost: int = GameData.card_unlock_cost(card_id)
	return cost >= 0 and get_shards(card_id) >= cost


func unlock_card(card_id: String) -> bool:
	if not can_unlock(card_id):
		return false
	var cost: int = GameData.card_unlock_cost(card_id)
	var entry: Dictionary = card_entry(card_id)
	entry["shards"] = get_shards(card_id) - cost
	entry["unlocked"] = true
	entry["stars"] = 1
	save_profile()
	return true


## 混合支付計算：原始碎片先，萬能補尾。
func split_payment(card_id: String, cost: int) -> Dictionary:
	var tier_id: String = GameData.card_tier(card_id)
	var original: int = get_shards(card_id)
	var universal: int = get_universal(tier_id)
	var use_original: int = min(original, max(0, cost))
	var need: int = max(0, cost - use_original)
	var use_universal: int = min(universal, need)
	return {
		"original": use_original,
		"universal": use_universal,
		"tier": tier_id,
		"can_pay": use_original + use_universal == cost,
		"short": max(0, cost - use_original - use_universal),
	}


func can_star_up(card_id: String) -> bool:
	if not GameData.ALL_CARD_IDS.has(card_id) or not is_unlocked(card_id):
		return false
	var stars: int = get_stars(card_id)
	if stars >= GameData.MAX_STARS:
		return false
	var cost: int = GameData.star_shard_cost(card_id, stars + 1)
	if cost < 0:
		return false
	return bool(split_payment(card_id, cost).get("can_pay", false))


func star_up(card_id: String) -> bool:
	if not can_star_up(card_id):
		return false
	var entry: Dictionary = card_entry(card_id)
	var stars: int = get_stars(card_id)
	var cost: int = GameData.star_shard_cost(card_id, stars + 1)
	var payment: Dictionary = split_payment(card_id, cost)
	if not bool(payment.get("can_pay", false)):
		return false
	var tier_id: String = GameData.card_tier(card_id)
	entry["shards"] = get_shards(card_id) - int(payment["original"])
	_set_universal(tier_id, get_universal(tier_id) - int(payment["universal"]))
	entry["stars"] = stars + 1
	if int(entry["stars"]) >= GameData.MAX_STARS:
		var leftover: int = get_shards(card_id)
		if leftover > 0:
			_set_universal(tier_id, get_universal(tier_id) + leftover)
			entry["shards"] = 0
	save_profile()
	return true


## 寶箱池＝全 32 張（滿星卡再中會轉同階萬能碎片）。
func chest_pool() -> Array:
	return GameData.ALL_CARD_IDS.duplicate()


## 按權重（怪獸跟級別 45/27/16/9/3，塔固定 25）喺 pool 揀一張。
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


## 開一個寶箱：扣 1 箱，抽 CARDS_PER_CHEST 張；滿 5★ 轉同階萬能碎片。
## rng 可以係 Mulberry32（有 next_float()）；傳 null 就用 randf()。
func open_chest(rng = null) -> Array:
	if chests() <= 0:
		return []
	inventory["chests"] = chests() - 1
	var reveals: Array = []
	for _i in range(GameData.CARDS_PER_CHEST):
		var pool: Array = chest_pool()
		var r: float = rng.next_float() if rng != null else randf()
		var card_id: String = pick_weighted(pool, r)
		var entry: Dictionary = card_entry(card_id)
		var tier_id: String = GameData.card_tier(card_id)
		if get_stars(card_id) >= GameData.MAX_STARS:
			_set_universal(tier_id, get_universal(tier_id) + 1)
			reveals.append({
				"card_id": card_id,
				"kind": "universal",
				"amount": 1,
				"tier": tier_id,
				"stars": get_stars(card_id),
				"after_universal": get_universal(tier_id),
			})
		else:
			entry["shards"] = get_shards(card_id) + 1
			reveals.append({
				"card_id": card_id,
				"kind": "shard",
				"amount": 1,
				"tier": tier_id,
				"stars": get_stars(card_id),
				"after": get_shards(card_id),
			})
	save_profile()
	return reveals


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
	}
