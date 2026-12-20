class_name GameMeta
extends RefCounted
## 局外成長：卡牌收藏（星級／複製）、寶箱、牌組、教學／音效設定。
## 對應 line-td 嘅 game/cards/inventory.ts + engine/save.ts，但存成單一 user://profile.json。

const PROFILE_VERSION := 2
const DEFAULT_PATH := "user://profile.json"

var path: String = DEFAULT_PATH
var inventory: Dictionary = {}
var deck: Dictionary = {}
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
		cards[id] = {"stars": 1, "copies": 0}
	return {"version": PROFILE_VERSION, "cards": cards, "chests": 0}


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
	var cards_raw = data.get("cards", null)
	if cards_raw is Dictionary:
		for id in GameData.ALL_CARD_IDS:
			var entry = cards_raw.get(id, null)
			if not (entry is Dictionary):
				continue
			var stars: float = _to_float(entry.get("stars", 1), 1.0)
			var copies: float = _to_float(entry.get("copies", 0), 0.0)
			base["cards"][id] = {
				"stars": min(GameData.MAX_STARS, max(1, int(floor(stars)))),
				"copies": max(0, int(floor(copies))),
			}
	var chests: float = _to_float(data.get("chests", 0), 0.0)
	base["chests"] = max(0, int(floor(chests)))
	return base


static func normalize_deck(raw) -> Dictionary:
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
				towers.append(id)
	if data.get("monster_cards", null) is Array:
		for id in data["monster_cards"]:
			if id is String and GameData.MONSTER_ORDER.has(id) and not monsters.has(id):
				monsters.append(id)
	if towers.size() != GameData.DECK_SIZE or monsters.size() != GameData.DECK_SIZE:
		return fallback
	return {"tower_cards": towers, "monster_cards": monsters}


# ---------------------------------------------------------------------------
# 存檔（原子寫入：temp → backup → rename；主檔壞／唔見就讀 .bak）
# ---------------------------------------------------------------------------
func backup_path() -> String:
	return path + ".bak"


func temp_path() -> String:
	return path + ".tmp"


func _apply_profile(data: Dictionary) -> void:
	inventory = normalize_inventory(data.get("inventory", null))
	deck = normalize_deck(data.get("deck", null))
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
		inventory["cards"][card_id] = {"stars": 1, "copies": 0}
	return inventory["cards"][card_id]


func get_stars(card_id: String) -> int:
	return int(card_entry(card_id).get("stars", 1))


func get_copies(card_id: String) -> int:
	return int(card_entry(card_id).get("copies", 0))


func chests() -> int:
	return int(inventory.get("chests", 0))


func add_chests(count: int) -> void:
	inventory["chests"] = max(0, chests() + int(floor(float(count))))


func award_chest() -> int:
	add_chests(GameData.CHESTS_PER_MATCH)
	save_profile()
	return chests()


## 下一星所需複製數；已滿 3★ 回 -1。
func next_star_cost(card_id: String) -> int:
	var stars: int = get_stars(card_id)
	if stars >= GameData.MAX_STARS:
		return -1
	return GameData.star_copy_cost(card_id, stars + 1)


func can_star_up(card_id: String) -> bool:
	var cost: int = next_star_cost(card_id)
	return cost >= 0 and get_copies(card_id) >= cost


func star_up(card_id: String) -> bool:
	if not can_star_up(card_id):
		return false
	var entry: Dictionary = card_entry(card_id)
	entry["copies"] = int(entry["copies"]) - next_star_cost(card_id)
	entry["stars"] = int(entry["stars"]) + 1
	save_profile()
	return true


## 寶箱只會抽未滿 3★ 嘅卡；全部滿星就退回全卡池。
func chest_pool() -> Array:
	var under_max: Array = []
	for id in GameData.ALL_CARD_IDS:
		if get_stars(id) < GameData.MAX_STARS:
			under_max.append(id)
	if under_max.size() > 0:
		return under_max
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


## 開一個寶箱：扣 1 箱，抽 CARD_RULES.cardsPerChest 張並加複製數。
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
		entry["copies"] = int(entry.get("copies", 0)) + 1
		reveals.append({"card_id": card_id, "copies": int(entry["copies"]), "stars": int(entry["stars"])})
	save_profile()
	return reveals


# ---------------------------------------------------------------------------
# 牌組
# ---------------------------------------------------------------------------
func get_deck() -> Dictionary:
	return {"tower_cards": deck["tower_cards"].duplicate(), "monster_cards": deck["monster_cards"].duplicate()}


func set_deck(tower_cards: Array, monster_cards: Array) -> bool:
	var normalized: Dictionary = normalize_deck({"tower_cards": tower_cards, "monster_cards": monster_cards})
	if normalized["tower_cards"] != tower_cards or normalized["monster_cards"] != monster_cards:
		return false
	if tower_cards.size() != GameData.DECK_SIZE or monster_cards.size() != GameData.DECK_SIZE:
		return false
	deck = normalized
	save_profile()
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
