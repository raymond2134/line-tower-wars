extends Control
## 《Lane Tower Wars》v0.4（line-td 玩法）：四營環形攻防。
## 流程：主選單 → 揀選牌組 → 對戰（26×10 大場地、鏡頭左右移動、五階怪獸）→ 排名結算／觀戰 → 卡牌收藏開箱升星。
## 純 UI：規則全部經 Simulation.apply_action 同 Simulation.step；設定／存檔經 GameMeta。

const SfxScript := preload("res://scripts/sfx.gd")
const BattleViewScript := preload("res://scripts/battle_view.gd")

const VERSION := "v0.6.0"

const SCREEN_MENU := 0
const SCREEN_DECK := 1
const SCREEN_BATTLE := 2
const SCREEN_COLLECTION := 3

const HUMAN_INDEX := 0
const MAX_LOG_LINES := 6

const CAMERA_SPEED := 900.0
const CAMERA_EDGE_SPEED := 620.0
const CAMERA_DRAG_THRESHOLD := 6.0
const CAMERA_PAN_MARGIN := 90.0

const COLLECTION_FILTERS := [
	["all", "全部"], ["tower", "塔"], ["wood", "木"], ["bronze", "銅"],
	["silver", "銀"], ["gold", "金"], ["diamond", "鑽"],
]

const HELP_TEXTS := [
	"目標：四營環形對戰。你守紅色賽道（生命 100），派怪去打順時針下一個仲生存嘅營地。最長 15 分鐘：時間到按剩餘生命排名（同血就比擊殺賞金）；最後生還即刻勝出；生命歸零就淘汰。",
	"金幣同收入：開局 150 金。每 20 秒結算收入（基本 12＋你派怪累積嘅收入＋金庫塔加成）；10:00 之後改為每 10 秒結算，每次金額不變（等於 ×2）。擊殺怪獸有賞金。",
	"場地同鏡頭：賽道係 26×10 大格。右鍵或中鍵拖曳可以左右移動鏡頭；滑鼠移到畫面左右邊緣會自動捲動；A／D 或 ←／→ 移動（按住 Shift 快啲）；撳小地圖可以切換賽道同跳去該位置。",
	"基礎波：每 30 秒（開局 10 秒後第一波）每個生存營地會免費派 10 隻基礎怪去打順時針下一個營地。基礎怪屬性按波數成長：每波 HP ×1.10（第 1 波基礎 grunt 16 HP）、每 4 波 +1 護甲、每波移速 +1%（上限 ×1.4）、每 10 波漏怪傷害 +1（上限 +2）、賞金每波 +4%（基礎 50%）；頭三波調整到 3 座未升級基礎箭塔就守得住。基礎波冇收入。",
	"起塔（Q–Y）：撳 Q–Y 揀牌組入面 6 張塔卡，再喺自己賽道空格左鍵起塔。塔會佔格令怪繞路。標記「空」= 可對空（打到飛行怪）；「地」= 只打地面；支援塔冇攻擊。",
	"升級／賣塔：左鍵揀自己座塔。U 升級（Lv2、Lv3，3★ 解鎖 Lv4），X 賣塔（只可賣未升級塔，退一半金）。",
	"派怪（1–6）：開局 50 秒後先解鎖（卡牌會顯示倒數；升局內等級唔受限）。每張怪獸卡寫明「每次 N 隻 × 單價 ＝ 總價」；撳一下派出全部 N 隻（每 0.18 秒一隻）去打順時針下一個營，收入只加一次。卡片「＋」用金幣升局內等級（費用 = 總價 × 1.5／2.2／3.0）。",
	"怪獸五階（木–銅–銀–金–鑽）：越高階越貴越強，寶箱權重 45／27／16／9／3。特性包括隱形（要哨塔反隱）、飛行（只有對空塔打得到）、回血、破城拆塔、護盾、治療、自爆、狂戰、光環、分裂、免疫減速、泰坦等。",
	"漏怪同淘汰：怪到出口會扣營地生命（睇卡牌 leak 數值），但唔會消失——會傳送去下一個生存營地入口，保留血量、護盾、等級、星級等狀態。生命歸零：清走你賽道上所有塔（冇退款），你唔可以再起塔／派怪；你條賽道仲有怪行，但到達出口唔會再扣你血，會直接傳去下一個生存營地。只剩一個營生還即刻完場。",
	"其他按鍵：F3 路徑熱圖、G 格線、Space／Esc 暫停、H 說明、M 靜音、右鍵（唔拖動）取消選取；撳頂部頭像或小地圖切換賽道。",
	"卡牌收藏：每場完結送寶箱 ×1。開箱抽 3 張未滿 3★ 卡（怪獸按階權重、塔每張 25），每張 +1 複製。升星所需複製：木／銅 10、20；銀 8、16；金 6、12；鑽 4、8；塔 10、20。每星數值 ×1.15／×1.3，3★ 解鎖 Lv4。",
	"對手：藍 普通、綠 困難、橙 簡單，座位固定（同 line-td 一樣）。",
]

# 可注入（測試用）
var profile_path: String = GameMeta.DEFAULT_PATH
var fixed_seed: int = -1
var chest_rng = null

# 系統
var font: Font = null
var battle_view: BattleView = null
var meta: GameMeta = null
var sfx = null

# 畫面狀態
var screen: int = SCREEN_MENU
var overlay: String = ""
var help_from_pause: bool = false

# 對戰狀態
var sim: Simulation = null
var active_lane: int = 0
var my_lane: int = HUMAN_INDEX
var selected_build: String = ""
var selected_tower_id: int = -1
var hover_pos: Vector2 = Vector2(-999, -999)
var hover_cell: Vector3i = Vector3i(-1, -1, -1)
var show_heat: bool = false
var show_grid: bool = false
var sim_accum: float = 0.0
var ai_timer: float = 0.0
var watching: bool = false
var result_awarded: bool = false
var last_result_title: String = ""
var last_result_rank: int = 0
var last_result_chest: int = 0
var last_result_won: bool = false
var last_result_draw: bool = false
var last_result_reason: String = ""
var last_result_rows: Array = []
var log_lines: Array = []
var effects: Array = []
var particles: Array = []
var floaters: Array = []
var anim_time: float = 0.0
var toast_text: String = ""
var toast_color: Color = Color("#e8edf7")
var toast_timer: float = 0.0
var tutorial_active: bool = false
var tutorial_step: int = 0
var summon_unlock_notified: bool = false
var _sell_pending: Dictionary = {}
var _shot_seq: int = 1

# 鏡頭（水平捲動；只顯示 VIEW_W × VIEW_H 嘅世界）
var camera_x: float = 0.0
var _drag_button: int = 0
var _drag_active: bool = false
var _drag_moved: bool = false
var _drag_start_pos: Vector2 = Vector2.ZERO
var _drag_start_cam: float = 0.0

# 牌組畫面
var deck_towers: Array = []
var deck_monsters: Array = []

# 收藏畫面
var collection_reveal: Array = []
var collection_filter: String = "all"
var collection_selected: String = ""

# 背景光點
var motes: Array = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	font = load("res://assets/fonts/NotoSansTC.ttf")
	if font == null:
		font = ThemeDB.fallback_font
	battle_view = BattleViewScript.new()
	meta = GameMeta.new(profile_path)
	if chest_rng == null:
		chest_rng = Mulberry32.new(int(Time.get_ticks_usec() % 900000) + 7)
	sfx = SfxScript.new()
	add_child(sfx)
	sfx.set_muted(meta.muted)
	_init_motes()
	set_process(true)
	set_process_unhandled_key_input(true)


func _init_motes() -> void:
	motes.clear()
	for i in range(40):
		motes.append({
			"x": float((i * 211 + 40) % 1600),
			"y": float((i * 127 + 60) % 900),
			"speed": 5.0 + float(i % 5) * 3.0,
			"r": 1.0 + float(i % 3) * 0.7,
			"phase": float(i) * 0.7,
		})


# ---------------------------------------------------------------------------
# 小工具
# ---------------------------------------------------------------------------
func _human_id() -> String:
	return str(GameData.FACTIONS[HUMAN_INDEX]["id"])


func _human():
	if sim == null:
		return null
	return sim.find_player(_human_id())


func _tint(col: Color, alpha: float) -> Color:
	return Color(col.r, col.g, col.b, alpha)


func _fmt_num(value: float) -> String:
	if is_equal_approx(value, round(value)):
		return str(int(round(value)))
	return String.num(value, 2)


func _add_log(text: String, color: Color = Color("#e8edf7")) -> void:
	log_lines.append({"text": text, "color": color})
	while log_lines.size() > MAX_LOG_LINES:
		log_lines.pop_front()


func _toast(text: String, color: Color = Color("#e8edf7")) -> void:
	toast_text = text
	toast_color = color
	toast_timer = 2.4


func _text(s: String, x: float, baseline_y: float, size: int, color: Color) -> void:
	draw_string(font, Vector2(x, baseline_y), s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, color)


func _text_w(s: String, size: int) -> float:
	return font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x


func _text_center(s: String, cx: float, baseline_y: float, size: int, color: Color) -> void:
	var w: float = _text_w(s, size)
	draw_string(font, Vector2(cx - w * 0.5, baseline_y), s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, color)


func _text_center_at(s: String, cx: float, baseline_y: float, size: int, color: Color) -> void:
	_text_center(s, cx, baseline_y, size, color)


func _text_center_in(s: String, rect: Rect2, baseline_y: float, size: int, color: Color) -> void:
	_text_center(s, rect.position.x + rect.size.x * 0.5, baseline_y, size, color)


func _text_right(s: String, right_x: float, baseline_y: float, size: int, color: Color) -> void:
	var w: float = _text_w(s, size)
	draw_string(font, Vector2(right_x - w, baseline_y), s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, color)


func _fit_text(s: String, max_w: float, size: int) -> String:
	if _text_w(s, size) <= max_w:
		return s
	var out: String = s
	while out.length() > 1 and _text_w(out + "…", size) > max_w:
		out = out.substr(0, out.length() - 1)
	return out + "…"


func _wrap_text(s: String, max_width: float, size: int) -> Array:
	var lines: Array = []
	var cur: String = ""
	for i in range(s.length()):
		var ch: String = s.substr(i, 1)
		if ch == "\n":
			lines.append(cur)
			cur = ""
			continue
		var test: String = cur + ch
		if font.get_string_size(test, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x > max_width and cur != "":
			lines.append(cur)
			cur = ch
		else:
			cur = test
	if cur != "":
		lines.append(cur)
	if lines.is_empty():
		lines.append("")
	return lines


func _panel(rect: Rect2, fill: Color, border: Color, border_w: float = 1.5) -> void:
	draw_rect(rect, fill)
	if border_w > 0.0:
		draw_rect(rect, border, false, border_w)


func _button(rect: Rect2, label: String, base: Color, enabled: bool = true, size: int = 16) -> void:
	var hovered: bool = enabled and rect.has_point(hover_pos)
	var bg: Color = Color("#222a3a")
	if enabled:
		bg = base.lightened(0.14) if hovered else base
	draw_rect(rect, bg)
	draw_rect(rect, Color(1, 1, 1, 0.16) if enabled else Color(1, 1, 1, 0.05), false, 1.5)
	var baseline: float = rect.position.y + rect.size.y * 0.5 + float(size) * 0.36
	_text_center_in(label, rect, baseline, size, GameData.COL_TEXT if enabled else GameData.COL_MUTED)


func _card_name(card_id: String) -> String:
	if GameData.TOWERS.has(card_id):
		return str(GameData.TOWERS[card_id]["name"])
	if GameData.MONSTERS.has(card_id):
		return str(GameData.MONSTERS[card_id]["name"])
	return card_id


func _base_pos() -> Vector2:
	return battle_view.lane_px(float(GameData.EXIT.x) + 0.5, float(GameData.EXIT.y) + 0.5)


func _portal_pos() -> Vector2:
	return battle_view.lane_px(float(GameData.ENTRY.x) + 0.5, float(GameData.ENTRY.y) + 0.5)


# ---------------------------------------------------------------------------
# 流程
# ---------------------------------------------------------------------------
func _open_help(from_pause: bool) -> void:
	help_from_pause = from_pause
	overlay = "help"


func _close_help() -> void:
	sfx.play("click")
	overlay = "pause" if help_from_pause else ""
	help_from_pause = false


func _toggle_mute() -> void:
	meta.set_muted(not meta.muted)
	sfx.set_muted(meta.muted)
	if not meta.muted:
		sfx.play("click")
	var lab: String = "開" if not meta.muted else "關"
	_toast("音效：%s" % lab, GameData.COL_MUTED)


func _open_deck() -> void:
	var d: Dictionary = meta.get_deck()
	deck_towers = []
	for tid in d.get("tower_cards", []):
		deck_towers.append(str(tid))
	deck_monsters = []
	for mid in d.get("monster_cards", []):
		deck_monsters.append(str(mid))
	screen = SCREEN_DECK
	overlay = ""


func _open_collection() -> void:
	screen = SCREEN_COLLECTION
	overlay = ""
	collection_selected = ""
	collection_reveal = []


func _back_to_menu() -> void:
	screen = SCREEN_MENU
	overlay = ""
	sim = null
	watching = false
	tutorial_active = false
	help_from_pause = false
	selected_build = ""
	selected_tower_id = -1
	show_heat = false
	show_grid = false
	camera_x = 0.0
	_drag_active = false
	_drag_button = 0
	_drag_moved = false
	last_result_rows.clear()
	last_result_reason = ""
	effects.clear()
	particles.clear()
	floaters.clear()
	log_lines.clear()
	toast_timer = 0.0
	toast_text = ""


func _toggle_deck_card(kind: String, card_id: String) -> void:
	var arr: Array = deck_towers if kind == "tower" else deck_monsters
	if arr.has(card_id):
		arr.erase(card_id)
		sfx.play("click")
		return
	if arr.size() >= GameData.DECK_SIZE:
		_toast("最多揀 %d 張，先移除一張" % GameData.DECK_SIZE, GameData.COL_WARN)
		sfx.play("error")
		return
	arr.append(card_id)
	sfx.play("click")


func _confirm_deck() -> void:
	if deck_towers.size() != GameData.DECK_SIZE or deck_monsters.size() != GameData.DECK_SIZE:
		_toast("要揀齊 6 座塔 + 6 隻怪獸先開得波", GameData.COL_WARN)
		sfx.play("error")
		return
	if not meta.set_deck(deck_towers, deck_monsters):
		_toast("牌組唔合法，請再揀過", GameData.COL_BAD)
		sfx.play("error")
		return
	sfx.play("click")
	_start_match()


func _start_match() -> void:
	sim = Simulation.new()
	var seed_val: int = fixed_seed if fixed_seed >= 0 else (int(Time.get_ticks_usec() / 1000) % 1000000 + 1)
	sim.start_match(seed_val, meta.new_match_options())
	screen = SCREEN_BATTLE
	overlay = ""
	help_from_pause = false
	active_lane = my_lane
	selected_build = ""
	selected_tower_id = -1
	hover_cell = Vector3i(-1, -1, -1)
	show_heat = false
	show_grid = false
	sim_accum = 0.0
	ai_timer = 0.0
	watching = false
	result_awarded = false
	last_result_title = ""
	last_result_rank = 0
	last_result_chest = 0
	last_result_won = false
	last_result_draw = false
	last_result_reason = ""
	last_result_rows.clear()
	camera_x = 0.0
	_drag_active = false
	_drag_button = 0
	_drag_moved = false
	_sell_pending = {}
	_shot_seq = 1
	effects.clear()
	particles.clear()
	floaters.clear()
	log_lines.clear()
	toast_text = ""
	toast_timer = 0.0
	tutorial_step = 0
	summon_unlock_notified = false
	tutorial_active = not meta.tutorial_seen
	_add_log("守住紅色賽道（生命 100），派怪打順時針下一個營。15 分鐘後按生命排名！", GameData.COL_TEXT)
	_add_log("Q–Y 起塔 · 1–6 派怪（50 秒解鎖） · A／D 拖曳移鏡頭 · Space 暫停", GameData.COL_MUTED)
	_run_ai()
	var early: Array = sim.drain_events()
	if not early.is_empty():
		_process_events(early)


func _run_ai() -> void:
	if sim == null or str(sim.state.status) != "running":
		return
	for i in range(1, sim.state.players.size()):
		var p = sim.state.players[i]
		if p == null or not p.alive:
			continue
		var diff: String = "normal"
		if i < GameData.AI_PLAN.size() and GameData.AI_PLAN[i] != null:
			diff = str(GameData.AI_PLAN[i])
		var acts: Array = GameAI.decide(sim, p.id, diff)
		for a in acts:
			if a is Dictionary:
				sim.apply_action(p.id, a)


func _human_action(action: Dictionary) -> bool:
	if sim == null or str(sim.state.status) != "running" or overlay != "":
		return false
	var p = _human()
	if p == null or not p.alive:
		return false
	var res: Dictionary = sim.apply_action(_human_id(), action)
	var evs: Array = sim.drain_events()
	_process_events(evs)
	if not bool(res.get("ok", false)):
		_toast(GameData.action_message(str(res.get("reason", ""))), GameData.COL_BAD)
		sfx.play("error")
		return false
	if tutorial_active:
		var k: String = str(action.get("kind", ""))
		if tutorial_step == 0 and k == "build":
			tutorial_step = 1
		elif tutorial_step == 1 and k == "summon":
			tutorial_step = 2
	return true


func _can_act_human() -> bool:
	if sim == null or str(sim.state.status) != "running" or overlay != "":
		return false
	var p = _human()
	return p != null and p.alive


func _tutorial_advance() -> void:
	if not tutorial_active:
		return
	sfx.play("click")
	if tutorial_step < 2:
		tutorial_step += 1
	else:
		_tutorial_finish()


func _tutorial_finish() -> void:
	if not tutorial_active:
		return
	tutorial_active = false
	tutorial_step = 0
	meta.set_tutorial_seen(true)


func _watch_match() -> void:
	if not _result_watch_available():
		return
	watching = true
	overlay = ""
	selected_build = ""
	selected_tower_id = -1
	_add_log("觀戰中：睇住其他三營決戰…", GameData.COL_MUTED)


func _result_watch_available() -> bool:
	return sim != null and str(sim.state.status) == "running"


func _fmt_time(sec: float) -> String:
	var s: int = maxi(0, int(floor(sec)))
	return "%02d:%02d" % [s / 60, s % 60]


func _survivor_before(a, b) -> bool:
	if absf(a.hp - b.hp) > 0.0001:
		return a.hp > b.hp
	if a.killed_bounty != b.killed_bounty:
		return a.killed_bounty > b.killed_bounty
	return a.index < b.index


func _eliminated_before(a, b) -> bool:
	if absf(a.eliminated_at - b.eliminated_at) > 0.0001:
		return a.eliminated_at > b.eliminated_at
	return a.index < b.index


func _rank_tie(a, b) -> bool:
	if a.alive != b.alive:
		return false
	if a.alive:
		return absf(a.hp - b.hp) <= 0.0001 and a.killed_bounty == b.killed_bounty
	return absf(a.eliminated_at - b.eliminated_at) <= 0.0001


## 對戰進行中（自己已被淘汰、其他營仲打緊）用嘅即時排名。
func _live_ranking() -> Array:
	var rows: Array = []
	if sim == null:
		return rows
	var survivors: Array = []
	var eliminated: Array = []
	for p in sim.state.players:
		if p == null:
			continue
		if p.alive:
			survivors.append(p)
		else:
			eliminated.append(p)
	for i in range(1, survivors.size()):
		var cur = survivors[i]
		var j: int = i - 1
		while j >= 0 and _survivor_before(cur, survivors[j]):
			survivors[j + 1] = survivors[j]
			j -= 1
		survivors[j + 1] = cur
	for i in range(1, eliminated.size()):
		var cur2 = eliminated[i]
		var j2: int = i - 1
		while j2 >= 0 and _eliminated_before(cur2, eliminated[j2]):
			eliminated[j2 + 1] = eliminated[j2]
			j2 -= 1
		eliminated[j2 + 1] = cur2
	var ordered: Array = []
	ordered.append_array(survivors)
	ordered.append_array(eliminated)
	var prev = null
	var prev_rank: int = 0
	for i in range(ordered.size()):
		var p2 = ordered[i]
		var rank_v: int = i + 1
		if i > 0 and prev != null and _rank_tie(p2, prev):
			rank_v = prev_rank
		rows.append({
			"player": p2.id, "index": p2.index, "rank": rank_v,
			"hp": int(round(p2.hp)), "alive": p2.alive,
			"eliminated_at": -1.0 if p2.alive else float(p2.eliminated_at),
			"killed_bounty": int(p2.killed_bounty), "is_ai": bool(p2.is_ai),
			"difficulty": str(p2.difficulty),
		})
		prev = p2
		prev_rank = rank_v
	return rows


func _player_rank(human) -> int:
	if sim == null or human == null:
		return 4
	if str(sim.state.status) != "running" and sim.state.rank.size() > 0:
		for e in sim.state.rank:
			if str(e.get("player", "")) == str(human.id):
				return int(e.get("rank", 4))
	var rows: Array = _live_ranking()
	for e in rows:
		if str(e.get("player", "")) == str(human.id):
			return int(e.get("rank", 4))
	return 4


func _show_result(ended: bool) -> void:
	if sim == null:
		return
	var human = _human()
	var human_id: String = _human_id()
	var rows: Array = []
	if ended and sim.state.rank.size() > 0:
		rows = sim.state.rank.duplicate(true)
	else:
		rows = _live_ranking()
	var rank: int = 4
	for e in rows:
		if str(e.get("player", "")) == human_id:
			rank = int(e.get("rank", 4))
			break
	var winner = sim.state.winner
	var won: bool = ended and winner != null and str(winner) == human_id
	var draw_game: bool = ended and (winner == null or str(winner) == "")
	var title: String = "你被淘汰"
	if won:
		title = "你嬴咗！"
	elif draw_game:
		title = "平局"
	elif ended:
		title = "對戰結束 · 第 %d 名" % rank
	elif human != null and human.alive:
		title = "對戰結束"
	if not result_awarded:
		result_awarded = true
		meta.award_chest()
		last_result_chest = GameData.CHESTS_PER_MATCH
	else:
		last_result_chest = 0
	last_result_title = title
	last_result_rank = rank
	last_result_won = won
	last_result_draw = draw_game
	last_result_rows = rows
	last_result_reason = str(sim.state.end_reason) if ended else ""
	overlay = "result"
	selected_build = ""
	selected_tower_id = -1
	tutorial_active = false
	if won:
		sfx.play("victory")
	elif draw_game:
		sfx.play("draw")
	else:
		sfx.play("defeat")


func _check_match_end() -> void:
	if sim == null or overlay == "result":
		return
	var human = _human()
	var ended: bool = str(sim.state.status) != "running"
	var human_out: bool = human == null or not human.alive
	if ended:
		_show_result(true)
	elif human_out and not watching:
		_show_result(false)


# ---------------------------------------------------------------------------
# 動作
# ---------------------------------------------------------------------------
func _select_build(tower_type: String) -> void:
	if selected_build == tower_type:
		selected_build = ""
	else:
		selected_build = tower_type
		selected_tower_id = -1
	sfx.play("click")


func _select_tower(tower_id: int) -> void:
	selected_build = ""
	selected_tower_id = tower_id
	# 如果座塔喺畫面外，將鏡頭捲過去
	var tw = _sim_tower_by_id(tower_id)
	if tw != null and tw.lane == active_lane:
		var sx: float = (float(tw.col) + 0.5) * float(GameData.TILE) - camera_x
		if sx < CAMERA_PAN_MARGIN or sx > float(GameData.VIEW_W) - CAMERA_PAN_MARGIN:
			camera_x = _clamp_camera((float(tw.col) + 0.5) * float(GameData.TILE) - float(GameData.VIEW_W) * 0.5)
	sfx.play("click")


func _selected_tower():
	if sim == null or selected_tower_id < 0:
		return null
	for tw in sim.state.towers:
		if tw.id == selected_tower_id:
			return tw
	selected_tower_id = -1
	return null


func _sim_tower_by_id(tower_id: int):
	if sim == null:
		return null
	for tw in sim.state.towers:
		if tw.id == tower_id:
			return tw
	return null


func _tower_at(lane_i: int, col: int, row: int):
	if sim == null:
		return null
	for tw in sim.state.towers:
		if tw.lane == lane_i and tw.col == col and tw.row == row:
			return tw
	return null


func _upgrade_selected() -> void:
	if not _can_act_human():
		_toast("你已被淘汰，得個睇字", GameData.COL_MUTED)
		return
	var tw = _selected_tower()
	if tw == null:
		_toast("先左鍵揀一座塔", GameData.COL_WARN)
		sfx.play("error")
		return
	if tw.owner != _human_id():
		_toast("唔可以升級對手嘅塔", GameData.COL_WARN)
		sfx.play("error")
		return
	_human_action({"kind": "upgrade", "tower_id": tw.id})


func _sell_selected() -> void:
	if not _can_act_human():
		_toast("你已被淘汰，得個睇字", GameData.COL_MUTED)
		return
	var tw = _selected_tower()
	if tw == null:
		_toast("先左鍵揀一座塔", GameData.COL_WARN)
		sfx.play("error")
		return
	if tw.owner != _human_id():
		_toast("唔可以賣對手嘅塔", GameData.COL_WARN)
		sfx.play("error")
		return
	var def: Dictionary = GameData.TOWERS.get(tw.type, {})
	var refund: int = int(floor(float(def.get("cost", 0)) * GameData.SELL_REFUND))
	_sell_pending = {
		"key": "%s:%d:%d" % [tw.owner, tw.col, tw.row],
		"refund": refund,
		"type_name": str(def.get("name", "塔")),
	}
	var ok: bool = _human_action({"kind": "sell", "tower_id": tw.id})
	_sell_pending = {}
	if ok:
		selected_tower_id = -1


func _summon(monster_type: String) -> void:
	if not _can_act_human():
		_toast("你已被淘汰，得個睇字", GameData.COL_MUTED)
		return
	if sim.state.t < float(GameData.SUMMON_LOCK) - 1e-6:
		_toast("開局 50 秒後先可以派怪（仲有 %.1fs）" % sim.summon_lock_remaining(), GameData.COL_WARN)
		sfx.play("error")
		return
	_human_action({"kind": "summon", "monster_type": monster_type})


func _upgrade_monster(monster_type: String) -> void:
	if not _can_act_human():
		_toast("你已被淘汰，得個睇字", GameData.COL_MUTED)
		return
	_human_action({"kind": "upgradeMonster", "monster_type": monster_type})


func _set_active_lane(index: int, keep_camera: bool = false) -> void:
	if index < 0 or index > 3:
		return
	var changed: bool = index != active_lane
	active_lane = index
	selected_tower_id = -1
	if not keep_camera and changed:
		camera_x = 0.0
	hover_cell = _cell_at(hover_pos)
	sfx.play("click")


func _clamp_camera(x: float) -> float:
	return clampf(x, 0.0, float(GameData.SCROLL_MAX))


func _camera_for_col(col: int) -> float:
	return _clamp_camera((float(col) + 0.5) * float(GameData.TILE) - float(GameData.VIEW_W) * 0.5)


func _update_camera(delta: float) -> void:
	if screen != SCREEN_BATTLE or overlay != "" or sim == null:
		return
	if _drag_active:
		return
	var dir: float = 0.0
	for k in GameData.CAMERA_LEFT_KEYS:
		if Input.is_key_pressed(k):
			dir -= 1.0
			break
	for k in GameData.CAMERA_RIGHT_KEYS:
		if Input.is_key_pressed(k):
			dir += 1.0
			break
	if dir != 0.0:
		var spd: float = CAMERA_SPEED * (2.0 if Input.is_key_pressed(KEY_SHIFT) else 1.0)
		camera_x = _clamp_camera(camera_x + dir * spd * delta)
		return
	if hover_pos.x >= 0.0 and hover_pos.x <= float(GameData.CANVAS_W) and hover_pos.y >= float(GameData.LANE_Y) and hover_pos.y <= float(GameData.LANE_Y + GameData.LANE_H):
		if hover_pos.x <= float(GameData.EDGE_SCROLL_MARGIN):
			camera_x = _clamp_camera(camera_x - CAMERA_EDGE_SPEED * delta)
		elif hover_pos.x >= float(GameData.VIEW_W) - float(GameData.EDGE_SCROLL_MARGIN):
			camera_x = _clamp_camera(camera_x + CAMERA_EDGE_SPEED * delta)


# ---------------------------------------------------------------------------
# 特效產生
# ---------------------------------------------------------------------------
func _add_ring(lane: int, pos: Vector2, color: Color, radius: float = 26.0, dur: float = 0.45, width: float = 2.5) -> void:
	effects.append({"kind": "ring", "lane": lane, "pos": pos, "color": color, "radius": radius, "dur": dur, "width": width, "t": 0.0})


func _add_shot(lane: int, tower_type: String, from: Vector2, to: Vector2) -> void:
	var durs := {
		"arrow": 0.16, "cannon": 0.3, "frost": 0.2, "watcher": 0.22, "tesla": 0.2,
		"sniper": 0.18, "flame": 0.3, "venom": 0.32, "twin": 0.16,
	}
	var cols := {
		"arrow": "#ffd166", "cannon": "#f6a04d", "frost": "#a5f3fc", "watcher": "#c4b5fd",
		"tesla": "#ffe066", "sniper": "#ff9f6e", "flame": "#ff7a3d", "venom": "#8ee36b", "twin": "#f9a8d4",
	}
	effects.append({
		"kind": "shot", "lane": lane, "tower_type": tower_type, "from": from, "to": to,
		"color": Color(str(cols.get(tower_type, "#ffd166"))),
		"dur": float(durs.get(tower_type, 0.2)), "t": 0.0, "seed": _shot_seq,
	})
	_shot_seq += 1


func _add_particles(lane: int, pos: Vector2, color: Color, count: int = 6, speed: float = 70.0) -> void:
	for i in range(count):
		_shot_seq += 1
		var ang: float = TAU * float(i) / float(maxi(1, count)) + float(_shot_seq) * 0.37
		var sp: float = speed * (0.55 + 0.45 * float((i * 37) % 10) / 10.0)
		particles.append({
			"lane": lane, "pos": pos, "vel": Vector2(cos(ang), sin(ang)) * sp,
			"color": color, "size": 2.5 + float(i % 3) * 0.8,
			"dur": 0.45 + float(i % 4) * 0.06, "t": 0.0,
		})


func _add_floater(lane: int, pos: Vector2, text: String, color: Color, size: int = 14) -> void:
	if floaters.size() > 48:
		floaters.pop_front()
	floaters.append({"lane": lane, "pos": pos, "text": text, "color": color, "size": size, "dur": 1.0, "t": 0.0})


func _add_portal_fx(lane: int, pos: Vector2, color: Color) -> void:
	effects.append({"kind": "portal", "lane": lane, "pos": pos, "color": color, "dur": 0.6, "t": 0.0})
	_add_particles(lane, pos, color.lightened(0.25), 6, 55.0)


func _update_fx(delta: float) -> void:
	var i: int = effects.size() - 1
	while i >= 0:
		effects[i]["t"] = float(effects[i].get("t", 0.0)) + delta
		if float(effects[i]["t"]) >= float(effects[i].get("dur", 0.3)):
			effects.remove_at(i)
		i -= 1
	i = particles.size() - 1
	while i >= 0:
		particles[i]["t"] = float(particles[i].get("t", 0.0)) + delta
		if float(particles[i]["t"]) >= float(particles[i].get("dur", 0.5)):
			particles.remove_at(i)
		i -= 1
	i = floaters.size() - 1
	while i >= 0:
		floaters[i]["t"] = float(floaters[i].get("t", 0.0)) + delta
		if float(floaters[i]["t"]) >= float(floaters[i].get("dur", 1.0)):
			floaters.remove_at(i)
		i -= 1


func _fx_for_lane(list: Array, lane: int) -> Array:
	var out: Array = []
	for e in list:
		if int(e.get("lane", lane)) == lane:
			out.append(e)
	return out


# ---------------------------------------------------------------------------
# 事件 → 畫面／音效／戰報
# ---------------------------------------------------------------------------
func _process_events(events: Array) -> void:
	for ev in events:
		if not (ev is Dictionary):
			continue
		var kind: String = str(ev.get("event", ""))
		match kind:
			"towerBuilt":
				_ev_tower_built(ev)
			"towerUpgraded":
				_ev_tower_upgraded(ev)
			"towerDestroyed":
				_ev_tower_destroyed(ev)
			"summoned":
				_ev_summoned(ev)
			"monsterUpgraded":
				_ev_monster_upgraded(ev)
			"income":
				_ev_income(ev)
			"incomeFast":
				_ev_income_fast()
			"baseWave":
				_ev_base_wave(ev)
			"leak":
				_ev_leak(ev)
			"teleport":
				_ev_teleport(ev)
			"kill":
				_ev_kill(ev)
			"shot":
				_ev_shot(ev)
			"towersCleared":
				_ev_towers_cleared(ev)
			"eliminated":
				_ev_eliminated(ev)
			"matchEnd":
				_ev_match_end(ev)


func _ev_tower_built(ev: Dictionary) -> void:
	var pid: String = str(ev.get("player", ""))
	var lane: int = GameData.faction_index(pid)
	var ttype: String = str(ev.get("tower_type", ""))
	var pos: Vector2 = battle_view.cell_px(int(ev.get("col", 0)), int(ev.get("row", 0))) + Vector2(0, 6)
	var team: Color = GameData.faction_color(pid)
	_add_ring(lane, pos, team, 30.0, 0.45, 2.6)
	_add_particles(lane, pos, team.lightened(0.2), 8, 65.0)
	if pid == _human_id():
		var def: Dictionary = GameData.TOWERS.get(ttype, {})
		sfx.play("build")
		_add_log("你起咗 %s（-%d 金）" % [str(def.get("name", ttype)), int(def.get("cost", 0))], team.lightened(0.25))


func _ev_tower_upgraded(ev: Dictionary) -> void:
	var pid: String = str(ev.get("player", ""))
	var lane: int = int(ev.get("lane", GameData.faction_index(pid)))
	var ttype: String = str(ev.get("tower_type", ""))
	var pos: Vector2 = battle_view.cell_px(int(ev.get("col", 0)), int(ev.get("row", 0))) + Vector2(0, 4)
	var tw = _sim_tower_by_id(int(ev.get("tower_id", -1)))
	var lv: int = int(tw.level) if tw != null else 2
	_add_ring(lane, pos, GameData.COL_GOLD, 34.0, 0.5, 2.4)
	_add_particles(lane, pos, GameData.COL_GOLD, 7, 60.0)
	_add_floater(lane, pos + Vector2(0, -22), "Lv.%d" % lv, GameData.COL_GOLD, 13)
	if pid == _human_id():
		var def: Dictionary = GameData.TOWERS.get(ttype, {})
		sfx.play("upgrade")
		_add_log("你將 %s 升到 Lv.%d" % [str(def.get("name", ttype)), lv], GameData.COL_GOLD)


func _ev_tower_destroyed(ev: Dictionary) -> void:
	var pid: String = str(ev.get("player", ""))
	var lane: int = GameData.faction_index(pid)
	var col: int = int(ev.get("col", 0))
	var row: int = int(ev.get("row", 0))
	var pos: Vector2 = battle_view.cell_px(col, row)
	var team: Color = GameData.faction_color(pid)
	var key: String = "%s:%d:%d" % [pid, col, row]
	if not _sell_pending.is_empty() and str(_sell_pending.get("key", "")) == key:
		var refund: int = int(_sell_pending.get("refund", 0))
		var tname: String = str(_sell_pending.get("type_name", "塔"))
		_add_floater(lane, pos + Vector2(0, -18), "+%d" % refund, GameData.COL_GOLD, 15)
		_add_ring(lane, pos, GameData.COL_GOLD, 24.0, 0.35, 2.0)
		_add_particles(lane, pos, team, 5, 55.0)
		if pid == _human_id():
			sfx.play("sell")
			_add_log("你賣咗 %s（+%d 金）" % [tname, refund], GameData.COL_GOLD)
		return
	_add_ring(lane, pos, Color("#ff6b6b"), 34.0, 0.55, 2.6)
	_add_particles(lane, pos, Color("#9aa4b8"), 10, 85.0)
	_add_floater(lane, pos + Vector2(0, -18), "拆塔！", Color("#ff8a8a"), 14)
	if pid == _human_id():
		sfx.play("tower_down")
		_add_log("你座塔俾人拆咗！", GameData.COL_BAD)


func _ev_summoned(ev: Dictionary) -> void:
	var pid: String = str(ev.get("player", ""))
	var victim: String = str(ev.get("victim", ""))
	var lane: int = GameData.faction_index(victim)
	var mtype: String = str(ev.get("monster_type", ""))
	var mname: String = str(GameData.MONSTERS.get(mtype, {}).get("name", mtype))
	var count: int = int(ev.get("count", GameData.monster_count(mtype)))
	var cost: int = int(ev.get("cost", GameData.monster_total_cost(mtype)))
	var team: Color = GameData.faction_color(pid)
	var pos: Vector2 = _portal_pos()
	_add_ring(lane, pos, team, 26.0, 0.45, 2.4)
	_add_particles(lane, pos, team.lightened(0.15), 7, 60.0)
	if pid == _human_id():
		sfx.play("send")
		_add_log("你派咗 %s ×%d（-%d 金）去打 %s 營" % [mname, count, cost, GameData.faction_name(victim)], team.lightened(0.25))
	elif victim == _human_id():
		sfx.play("enemy_leak")
		_add_log("%s 派咗 %s ×%d 嚟打你！" % [GameData.faction_name(pid), mname, count], GameData.COL_WARN)
	elif lane == active_lane:
		_add_log("%s → %s：%s ×%d" % [GameData.faction_name(pid), GameData.faction_name(victim), mname, count], GameData.COL_MUTED)


func _ev_monster_upgraded(ev: Dictionary) -> void:
	var pid: String = str(ev.get("player", ""))
	if pid != _human_id():
		return
	var mtype: String = str(ev.get("monster_type", ""))
	var mname: String = str(GameData.MONSTERS.get(mtype, {}).get("name", mtype))
	sfx.play("monster_upgrade")
	_add_log("你將 %s 升到 Lv.%d" % [mname, int(ev.get("level", 1))], GameData.COL_GOLD)


func _ev_income(ev: Dictionary) -> void:
	var pid: String = str(ev.get("player", ""))
	var lane: int = GameData.faction_index(pid)
	var amount: int = int(ev.get("amount", 0))
	if amount <= 0:
		return
	var pos: Vector2 = _base_pos()
	_add_floater(lane, pos + Vector2(0, -20), "+%d 金" % amount, GameData.COL_GOLD, 16)
	_add_ring(lane, pos, GameData.COL_GOLD, 40.0, 0.6, 2.4)
	if pid == _human_id():
		sfx.play("income")
		if bool(ev.get("fast", false)):
			_add_log("收入結算（10 秒加速）：+%d 金" % amount, GameData.COL_GOLD)
		else:
			_add_log("收入結算：+%d 金" % amount, GameData.COL_GOLD)
	else:
		_add_particles(lane, pos, GameData.COL_GOLD, 5, 50.0)


func _ev_income_fast() -> void:
	_toast("10:00！收入加速：每 10 秒結算一次（×2）", GameData.COL_GOLD)
	_add_log("10:00 收入加速：每 20 秒變每 10 秒結算", GameData.COL_GOLD)
	sfx.play("income")


func _ev_base_wave(ev: Dictionary) -> void:
	var from_id: String = str(ev.get("from", ""))
	var lane: int = int(ev.get("lane", 0))
	var count: int = int(ev.get("count", GameData.BASE_WAVE_COUNT))
	var wave: int = int(ev.get("wave", 1))
	var hp_mult: float = float(ev.get("hp_mult", 1.0))
	var stats_txt: Array = ["HP ×%.2f" % hp_mult]
	var armor_bonus: int = int(ev.get("armor_bonus", 0))
	if armor_bonus > 0:
		stats_txt.append("護甲 +%d" % armor_bonus)
	var speed_mult: float = float(ev.get("speed_mult", 1.0))
	if speed_mult > 1.001:
		stats_txt.append("移速 ×%.2f" % speed_mult)
	var leak_bonus: int = int(ev.get("leak_bonus", 0))
	if leak_bonus > 0:
		stats_txt.append("漏怪 +%d" % leak_bonus)
	var stats_join: String = "、".join(stats_txt)
	var target_id: String = ""
	if lane >= 0 and lane < sim.state.players.size() and sim.state.players[lane] != null:
		target_id = str(sim.state.players[lane].id)
	var pos: Vector2 = _portal_pos()
	_add_ring(lane, pos, Color("#b7c4dc"), 22.0, 0.4, 1.8)
	if from_id == _human_id():
		_add_log("你嘅基礎波（第 %d 波）出發：%d 隻去打 %s 營（%s）" % [wave, count, GameData.faction_name(target_id), stats_join], GameData.COL_MUTED)
	elif lane == active_lane:
		_add_log("%s 基礎波（第 %d 波）：%d 隻（%s）" % [GameData.faction_name(from_id), wave, count, stats_join], GameData.COL_MUTED)


func _ev_teleport(ev: Dictionary) -> void:
	var from_lane: int = int(ev.get("from_lane", 0))
	var to_lane: int = int(ev.get("to_lane", 0))
	var mtype: String = str(ev.get("monster_type", ""))
	var mname: String = str(GameData.MONSTERS.get(mtype, {}).get("name", mtype))
	var team: Color = GameData.faction_color(str(ev.get("owner", "")))
	_add_portal_fx(from_lane, _base_pos(), team.lightened(0.35))
	_add_portal_fx(to_lane, _portal_pos(), team.lightened(0.1))
	_add_floater(to_lane, _portal_pos() + Vector2(0, -26), "傳送！", team.lightened(0.3), 13)
	if from_lane == active_lane:
		_add_log("%s 漏出出口 → 傳送去 %s 營入口" % [mname, GameData.faction_name(str(sim.state.players[to_lane].id) if to_lane >= 0 and to_lane < sim.state.players.size() and sim.state.players[to_lane] != null else "")], GameData.COL_WARN)


func _ev_towers_cleared(ev: Dictionary) -> void:
	var pid: String = str(ev.get("player", ""))
	var count: int = int(ev.get("count", 0))
	if count <= 0:
		return
	var lane: int = GameData.faction_index(pid)
	var pos: Vector2 = _base_pos()
	_add_ring(lane, pos, GameData.COL_BAD, 62.0, 0.9, 3.0)
	if pid == _human_id():
		_add_log("你賽道上 %d 座塔全部被清除！" % count, GameData.COL_BAD)
		sfx.play("tower_down")
	elif lane == active_lane:
		_add_log("%s 營 %d 座塔已清除" % [GameData.faction_name(pid), count], GameData.COL_MUTED)


func _ev_leak(ev: Dictionary) -> void:
	var victim: String = str(ev.get("victim", ""))
	var lane: int = GameData.faction_index(victim)
	var dmg: int = int(ev.get("damage", 0))
	var pos: Vector2 = _base_pos()
	_add_floater(lane, pos + Vector2(0, -22), "-%d 生命" % dmg, GameData.COL_BAD, 17)
	_add_ring(lane, pos, GameData.COL_HP, 46.0, 0.55, 3.0)
	_add_particles(lane, pos, GameData.COL_HP, 8, 80.0)
	if victim == _human_id():
		sfx.play("leak")
		_add_log("漏怪！你扣咗 %d 生命" % dmg, GameData.COL_BAD)
	elif lane == active_lane:
		_add_log("%s 漏怪（-%d 生命）" % [GameData.faction_name(victim), dmg], GameData.COL_MUTED)


func _ev_kill(ev: Dictionary) -> void:
	var defender: String = str(ev.get("defender", ""))
	var owner_id: String = str(ev.get("owner", ""))
	var lane: int = int(ev.get("lane", 0))
	var mtype: String = str(ev.get("monster_type", ""))
	var mdef: Dictionary = GameData.MONSTERS.get(mtype, {})
	var mname: String = str(mdef.get("name", "怪"))
	var mcol: Color = mdef.get("color", Color("#e8edf7"))
	var pos: Vector2 = battle_view.lane_px(float(ev.get("x", 0.0)), float(ev.get("y", 0.0)))
	var bounty: int = int(ev.get("bounty", 0))
	if bounty > 0:
		_add_floater(lane, pos + Vector2(0, -14), "+%d" % bounty, GameData.COL_GOLD, 12)
	_add_particles(lane, pos, mcol, 5, 65.0)
	if defender == _human_id():
		sfx.play("kill")
	if owner_id == _human_id():
		if defender == _human_id():
			_add_log("你隻 %s 死咗" % mname, GameData.COL_WARN)
		else:
			_add_log("你隻 %s 俾 %s 打死咗" % [mname, GameData.faction_name(defender)], GameData.COL_MUTED)


func _ev_shot(ev: Dictionary) -> void:
	var lane: int = int(ev.get("lane", 0))
	var ttype: String = str(ev.get("tower_type", "arrow"))
	var from: Vector2 = battle_view.cell_px(int(ev.get("col", 0)), int(ev.get("row", 0))) + Vector2(0, -20)
	var to: Vector2 = battle_view.lane_px(float(ev.get("x", 0.0)), float(ev.get("y", 0.0))) + Vector2(0, -8)
	_add_shot(lane, ttype, from, to)
	if lane == active_lane:
		sfx.play("shot_%s" % ttype)


func _ev_eliminated(ev: Dictionary) -> void:
	var pid: String = str(ev.get("player", ""))
	var lane: int = GameData.faction_index(pid)
	var pos: Vector2 = _base_pos()
	_add_ring(lane, pos, GameData.COL_BAD, 54.0, 0.8, 3.2)
	_add_particles(lane, pos, GameData.faction_color(pid), 14, 110.0)
	if pid == _human_id():
		_add_log("你已被淘汰！", GameData.COL_BAD)
	else:
		_add_log("%s 已被淘汰！" % GameData.faction_name(pid), GameData.COL_GOOD)
		sfx.play("tower_down")


func _ev_match_end(ev: Dictionary) -> void:
	var w = ev.get("winner", null)
	var reason: String = str(ev.get("reason", ""))
	var why: String = ""
	match reason:
		"time":
			why = "時間到"
		"lastStanding":
			why = "最後生還"
		"allEliminated":
			why = "全員淘汰"
	if w == null or str(w) == "":
		_add_log("對戰結束：平局", GameData.COL_TEXT)
	elif why != "":
		_add_log("對戰結束（%s）：%s 勝出" % [why, GameData.faction_name(str(w))], GameData.COL_GOLD)
	else:
		_add_log("對戰結束：%s 勝出" % GameData.faction_name(str(w)), GameData.COL_GOLD)


# ---------------------------------------------------------------------------
# _process
# ---------------------------------------------------------------------------
func _process(delta: float) -> void:
	anim_time += delta
	for m in motes:
		m["x"] = fmod(float(m["x"]) + float(m["speed"]) * delta, 1600.0)
		m["y"] = float(m["y"]) - float(m["speed"]) * 0.4 * delta
		if float(m["y"]) < -12.0:
			m["y"] = 912.0
	if toast_timer > 0.0:
		toast_timer = maxf(0.0, toast_timer - delta)
	_update_fx(delta)
	_update_camera(delta)
	if screen == SCREEN_BATTLE and sim != null:
		var paused: bool = overlay == "pause" or overlay == "help" or overlay == "result"
		if not paused and str(sim.state.status) == "running":
			sim_accum += delta
			var steps: int = 0
			while sim_accum >= GameData.FIXED_DT and steps < 30:
				sim.step(GameData.FIXED_DT)
				sim_accum -= GameData.FIXED_DT
				steps += 1
				if str(sim.state.status) != "running":
					break
				ai_timer += GameData.FIXED_DT
				if ai_timer >= GameData.AI_INTERVAL:
					ai_timer -= GameData.AI_INTERVAL
					_run_ai()
			if sim_accum > 0.25:
				sim_accum = 0.25
			if steps > 0:
				var evs: Array = sim.drain_events()
				if not evs.is_empty():
					_process_events(evs)
		if not paused:
			_check_match_end()
		if not summon_unlock_notified and str(sim.state.status) == "running" and float(sim.state.t) >= float(GameData.SUMMON_LOCK) - 1e-6:
			summon_unlock_notified = true
			_toast("50 秒到！派怪已解鎖（撳 1–6）", GameData.COL_GOOD)
			_add_log("派怪解鎖：而家可以撳 1–6 派怪", GameData.COL_GOOD)
			sfx.play("income")
	queue_redraw()


# ---------------------------------------------------------------------------
# 輸入
# ---------------------------------------------------------------------------
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		hover_pos = event.position
		hover_cell = _cell_at(hover_pos)
		if _drag_active:
			var dx: float = event.position.x - _drag_start_pos.x
			if absf(dx) >= CAMERA_DRAG_THRESHOLD:
				_drag_moved = true
			if _drag_moved:
				camera_x = _clamp_camera(_drag_start_cam - dx)
				hover_cell = _cell_at(hover_pos)
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		hover_pos = event.position
		hover_cell = _cell_at(hover_pos)
		if not mb.pressed and _drag_active and mb.button_index == _drag_button:
			var was_moved: bool = _drag_moved
			var btn: int = _drag_button
			_drag_active = false
			_drag_button = 0
			_drag_moved = false
			if btn == MOUSE_BUTTON_RIGHT and not was_moved and screen == SCREEN_BATTLE and overlay == "":
				_on_right_click(hover_pos)
			return
		if not mb.pressed:
			return
		if screen == SCREEN_BATTLE and overlay == "" and sim != null and (mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE):
			_drag_active = true
			_drag_button = mb.button_index
			_drag_moved = false
			_drag_start_pos = hover_pos
			_drag_start_cam = camera_x
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_on_click(hover_pos)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_on_right_click(hover_pos)


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ek := event as InputEventKey
	if not ek.pressed:
		return
	var key: int = ek.keycode
	if key == 0:
		key = ek.physical_keycode
	_handle_key(key, ek.echo)


func _handle_key(key: int, _echo: bool = false) -> void:
	if key == KEY_M:
		_toggle_mute()
		return
	if overlay != "":
		_handle_overlay_key(key)
		return
	match screen:
		SCREEN_MENU:
			_handle_menu_key(key)
		SCREEN_DECK:
			_handle_deck_key(key)
		SCREEN_BATTLE:
			_handle_battle_key(key)
		SCREEN_COLLECTION:
			_handle_collection_key(key)


func _handle_overlay_key(key: int) -> void:
	match overlay:
		"help":
			if key == KEY_ESCAPE or key == KEY_H:
				_close_help()
		"pause":
			if key == KEY_ESCAPE or key == KEY_SPACE:
				sfx.play("click")
				overlay = ""
			elif key == KEY_H:
				_open_help(true)
		"result":
			if key == KEY_ENTER or key == KEY_KP_ENTER:
				sfx.play("click")
				_start_match()
			elif key == KEY_ESCAPE:
				sfx.play("click")
				_back_to_menu()
		"card_detail":
			if key == KEY_ESCAPE or key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
				_close_card_detail()
			elif key == KEY_U:
				if collection_selected != "":
					_try_star_up(collection_selected)
			elif key == KEY_LEFT or key == KEY_A or key == KEY_RIGHT or key == KEY_D:
				var ids: Array = _collection_filtered_ids()
				var idx: int = ids.find(collection_selected)
				if idx >= 0 and ids.size() > 1:
					var step: int = -1 if key == KEY_LEFT or key == KEY_A else 1
					idx = (idx + step + ids.size()) % ids.size()
					collection_selected = str(ids[idx])
					sfx.play("click")


func _handle_menu_key(key: int) -> void:
	if key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
		sfx.play("click")
		_open_deck()
	elif key == KEY_C:
		sfx.play("click")
		_open_collection()
	elif key == KEY_H:
		sfx.play("click")
		_open_help(false)


func _handle_deck_key(key: int) -> void:
	if key == KEY_ENTER or key == KEY_KP_ENTER:
		_confirm_deck()
	elif key == KEY_ESCAPE:
		sfx.play("click")
		screen = SCREEN_MENU


func _handle_collection_key(key: int) -> void:
	if key == KEY_SPACE or key == KEY_ENTER or key == KEY_KP_ENTER:
		_open_chest()
	elif key == KEY_ESCAPE:
		sfx.play("click")
		screen = SCREEN_MENU


func _handle_battle_key(key: int) -> void:
	if sim == null:
		return
	for i in range(GameData.BUILD_KEYCODES.size()):
		if key == GameData.BUILD_KEYCODES[i]:
			if _can_act_human():
				var p = _human()
				if i < p.tower_cards.size():
					_select_build(str(p.tower_cards[i]))
			return
	for i in range(GameData.SUMMON_KEYCODES.size()):
		if key == GameData.SUMMON_KEYCODES[i] or key == (KEY_KP_1 + i):
			if _can_act_human():
				var p2 = _human()
				if i < p2.monster_cards.size():
					_summon(str(p2.monster_cards[i]))
			return
	if key == KEY_U:
		_upgrade_selected()
		return
	if key == KEY_X:
		_sell_selected()
		return
	if key == KEY_F3:
		show_heat = not show_heat
		sfx.play("click")
		return
	if key == KEY_G:
		show_grid = not show_grid
		sfx.play("click")
		return
	if key == KEY_H:
		sfx.play("click")
		_open_help(false)
		return
	if key == KEY_SPACE:
		sfx.play("click")
		overlay = "pause"
		return
	if key == KEY_ESCAPE:
		if selected_build != "" or selected_tower_id >= 0:
			selected_build = ""
			selected_tower_id = -1
			sfx.play("click")
		else:
			sfx.play("click")
			overlay = "pause"
		return


func _cell_at(pos: Vector2) -> Vector3i:
	if pos.x < 0.0 or pos.x >= float(GameData.VIEW_W):
		return Vector3i(-1, -1, -1)
	if pos.y < float(GameData.LANE_Y) or pos.y >= float(GameData.LANE_Y + GameData.LANE_H):
		return Vector3i(-1, -1, -1)
	var wx: float = pos.x + camera_x - float(GameData.LANE_X)
	var col: int = int(floor(wx / float(GameData.TILE)))
	var row: int = int(floor((pos.y - float(GameData.LANE_Y)) / float(GameData.TILE)))
	if col < 0 or col >= GameData.COLS or row < 0 or row >= GameData.ROWS:
		return Vector3i(-1, -1, -1)
	return Vector3i(active_lane, col, row)


func _on_click(pos: Vector2) -> void:
	if overlay != "":
		_click_overlay(pos)
		return
	match screen:
		SCREEN_MENU:
			_click_menu(pos)
		SCREEN_DECK:
			_click_deck(pos)
		SCREEN_BATTLE:
			_click_battle(pos)
		SCREEN_COLLECTION:
			_click_collection(pos)


func _on_right_click(_pos: Vector2) -> void:
	if screen == SCREEN_BATTLE and overlay == "" and sim != null:
		if selected_build != "" or selected_tower_id >= 0:
			selected_build = ""
			selected_tower_id = -1
			sfx.play("click")


func _click_overlay(pos: Vector2) -> void:
	match overlay:
		"help":
			if _help_close_rect().has_point(pos):
				_close_help()
		"pause":
			if _pause_resume_rect().has_point(pos):
				sfx.play("click")
				overlay = ""
			elif _pause_help_rect().has_point(pos):
				sfx.play("click")
				_open_help(true)
			elif _pause_restart_rect().has_point(pos):
				sfx.play("click")
				_start_match()
			elif _pause_menu_rect().has_point(pos):
				sfx.play("click")
				_back_to_menu()
		"result":
			if _result_rematch_rect().has_point(pos):
				sfx.play("click")
				_start_match()
			elif _result_watch_rect().has_point(pos) and _result_watch_available():
				sfx.play("click")
				_watch_match()
			elif _result_menu_rect().has_point(pos):
				sfx.play("click")
				_back_to_menu()
		"card_detail":
			if _card_detail_close_rect().has_point(pos):
				_close_card_detail()
			elif _card_detail_star_rect().has_point(pos):
				if collection_selected != "":
					_try_star_up(collection_selected)
			elif not _collection_detail_rect().has_point(pos):
				_close_card_detail()


func _click_menu(pos: Vector2) -> void:
	if _menu_play_rect().has_point(pos):
		sfx.play("click")
		_open_deck()
	elif _menu_collection_rect().has_point(pos):
		sfx.play("click")
		_open_collection()
	elif _menu_help_rect().has_point(pos):
		sfx.play("click")
		_open_help(false)
	elif _menu_mute_rect().has_point(pos):
		_toggle_mute()


func _click_deck(pos: Vector2) -> void:
	if _deck_back_rect().has_point(pos):
		sfx.play("click")
		screen = SCREEN_MENU
		return
	if _deck_confirm_rect().has_point(pos):
		_confirm_deck()
		return
	for i in range(GameData.TOWER_ORDER.size()):
		if _deck_tower_rect(i).has_point(pos):
			_toggle_deck_card("tower", str(GameData.TOWER_ORDER[i]))
			return
	for i in range(GameData.MONSTER_ORDER.size()):
		if _deck_monster_rect(i).has_point(pos):
			_toggle_deck_card("monster", str(GameData.MONSTER_ORDER[i]))
			return
	for i in range(GameData.DECK_SIZE):
		if _deck_chosen_tower_rect(i).has_point(pos):
			if i < deck_towers.size():
				deck_towers.remove_at(i)
				sfx.play("click")
			return
		if _deck_chosen_monster_rect(i).has_point(pos):
			if i < deck_monsters.size():
				deck_monsters.remove_at(i)
				sfx.play("click")
			return


func _click_collection(pos: Vector2) -> void:
	if _collection_back_rect().has_point(pos):
		sfx.play("click")
		screen = SCREEN_MENU
		return
	for k in range(COLLECTION_FILTERS.size()):
		if _collection_filter_rect(k).has_point(pos):
			collection_filter = str(COLLECTION_FILTERS[k][0])
			sfx.play("click")
			return
	if _collection_open_rect().has_point(pos):
		_open_chest()
		return
	var ids: Array = _collection_filtered_ids()
	for i in range(ids.size()):
		if _collection_star_rect(i).has_point(pos):
			_try_star_up(str(ids[i]))
			return
		if _collection_card_rect(i).has_point(pos):
			_open_card_detail(str(ids[i]))
			return


func _open_chest() -> void:
	if meta.chests() <= 0:
		_toast("冇寶箱喇！去打返場就有", GameData.COL_WARN)
		sfx.play("error")
		return
	var reveals: Array = meta.open_chest(chest_rng)
	if reveals.is_empty():
		_toast("開箱失敗", GameData.COL_BAD)
		sfx.play("error")
		return
	collection_reveal = reveals
	sfx.play("chest")
	_toast("開咗 1 個寶箱：+%d 張卡" % reveals.size(), GameData.COL_GOLD)


func _open_card_detail(card_id: String) -> void:
	if not GameData.TOWERS.has(card_id) and not GameData.MONSTERS.has(card_id):
		return
	collection_selected = card_id
	overlay = "card_detail"
	sfx.play("click")


func _close_card_detail() -> void:
	sfx.play("click")
	overlay = ""
	collection_selected = ""


func _try_star_up(card_id: String) -> void:
	var cost: int = meta.next_star_cost(card_id)
	var name_s: String = _card_name(card_id)
	if cost < 0:
		_toast("%s 已經滿星" % name_s, GameData.COL_MUTED)
		sfx.play("error")
		return
	if not meta.can_star_up(card_id):
		_toast("複製數不足：%s 仲差 %d 張" % [name_s, cost - meta.get_copies(card_id)], GameData.COL_WARN)
		sfx.play("error")
		return
	if meta.star_up(card_id):
		var stars: int = meta.get_stars(card_id)
		sfx.play("star_up")
		_toast("%s 升到 %s！局內最高 Lv%d" % [name_s, GameData.stars_text(stars), GameData.max_level_for_star(stars)], GameData.COL_GOLD)
		for item in collection_reveal:
			if str(item.get("card_id", "")) == card_id:
				item["copies"] = meta.get_copies(card_id)
				item["stars"] = stars


func _click_battle(pos: Vector2) -> void:
	if sim == null:
		return
	if tutorial_active:
		if _tutorial_next_rect().has_point(pos):
			_tutorial_advance()
			return
		if _tutorial_skip_rect().has_point(pos):
			sfx.play("click")
			_tutorial_finish()
			return
	for i in range(4):
		if _faction_rect(i).has_point(pos):
			_set_active_lane(i)
			return
	var p = _human()
	if p != null and p.alive and str(sim.state.status) == "running":
		for i in range(p.tower_cards.size()):
			if _tower_card_rect(i).has_point(pos):
				_select_build(str(p.tower_cards[i]))
				return
		for i in range(p.monster_cards.size()):
			if _monster_plus_rect(i).has_point(pos):
				_upgrade_monster(str(p.monster_cards[i]))
				return
			if _monster_card_rect(i).has_point(pos):
				_summon(str(p.monster_cards[i]))
				return
	if _upgrade_rect().has_point(pos):
		_upgrade_selected()
		return
	if _sell_rect().has_point(pos):
		_sell_selected()
		return
	if _help_btn_rect().has_point(pos):
		sfx.play("click")
		_open_help(false)
		return
	if _mute_btn_rect().has_point(pos):
		_toggle_mute()
		return
	if _restart_btn_rect().has_point(pos):
		sfx.play("click")
		_start_match()
		return
	var mr: Rect2 = _minimap_rect()
	for i in range(4):
		var cr: Rect2 = battle_view.minimap_cell_rect(mr, i)
		if cr.has_point(pos):
			var fx: float = clampf((pos.x - cr.position.x) / maxf(1.0, cr.size.x), 0.0, 1.0)
			_set_active_lane(i, true)
			camera_x = _clamp_camera(fx * float(GameData.LANE_W) - float(GameData.VIEW_W) * 0.5)
			hover_cell = _cell_at(hover_pos)
			return
	var cell: Vector3i = _cell_at(pos)
	if cell.x >= 0:
		var col: int = cell.y
		var row: int = cell.z
		if selected_build != "":
			if active_lane == my_lane:
				var existing = _tower_at(active_lane, col, row)
				if existing != null:
					_select_tower(int(existing.id))
					return
				_human_action({"kind": "build", "tower_type": selected_build, "col": col, "row": row})
				return
			_toast("要返自己賽道先可以起塔", GameData.COL_WARN)
			sfx.play("error")
			return
		var tw = _tower_at(active_lane, col, row)
		if tw != null:
			_select_tower(int(tw.id))
		else:
			selected_tower_id = -1


# ---------------------------------------------------------------------------
# Layout 矩形
# ---------------------------------------------------------------------------
func _lane_rect() -> Rect2:
	return Rect2(0.0, float(GameData.LANE_Y), float(GameData.VIEW_W), float(GameData.VIEW_H))


func _menu_play_rect() -> Rect2:
	return Rect2(640, 400, 320, 62)


func _menu_collection_rect() -> Rect2:
	return Rect2(640, 474, 320, 52)


func _menu_help_rect() -> Rect2:
	return Rect2(640, 538, 320, 52)


func _menu_mute_rect() -> Rect2:
	return Rect2(640, 602, 320, 52)


func _deck_tower_rect(i: int) -> Rect2:
	return Rect2(24.0 + float(i % 4) * 108.0, 152.0 + float(i / 4) * 122.0, 100.0, 116.0)


func _deck_monster_rect(i: int) -> Rect2:
	return Rect2(792.0 + float(i % 5) * 150.0, 148.0 + float(i / 5) * 140.0, 140.0, 132.0)


func _deck_chosen_tower_rect(i: int) -> Rect2:
	return Rect2(472.0, 196.0 + float(i) * 30.0, 252.0, 27.0)


func _deck_chosen_monster_rect(i: int) -> Rect2:
	return Rect2(472.0, 402.0 + float(i) * 30.0, 252.0, 27.0)


func _deck_confirm_rect() -> Rect2:
	return Rect2(690, 722, 230, 48)


func _deck_back_rect() -> Rect2:
	return Rect2(540, 722, 130, 48)


func _faction_rect(i: int) -> Rect2:
	return Rect2(6.0 + float(i) * 132.0, 4.0, 126.0, 36.0)


func _tower_card_rect(i: int) -> Rect2:
	return Rect2(788.0 + float(i) * 59.0, 768.0, 55.0, 128.0)


func _monster_card_rect(i: int) -> Rect2:
	return Rect2(1146.0 + float(i) * 75.0, 768.0, 72.0, 128.0)


func _monster_plus_rect(i: int) -> Rect2:
	var r: Rect2 = _monster_card_rect(i)
	return Rect2(r.position.x + 42.0, r.position.y + 100.0, 26.0, 22.0)


func _upgrade_rect() -> Rect2:
	return Rect2(590, 830, 188, 23)


func _sell_rect() -> Rect2:
	return Rect2(590, 856, 92, 23)


func _help_btn_rect() -> Rect2:
	return Rect2(686, 856, 28, 23)


func _mute_btn_rect() -> Rect2:
	return Rect2(716, 856, 28, 23)


func _restart_btn_rect() -> Rect2:
	return Rect2(746, 856, 34, 23)


func _minimap_rect() -> Rect2:
	return Rect2(336, 789, 234, 98)


func _tutorial_banner_rect() -> Rect2:
	return Rect2(488, 52, 624, 70)


func _tutorial_next_rect() -> Rect2:
	return Rect2(916, 71, 92, 32)


func _tutorial_skip_rect() -> Rect2:
	return Rect2(1014, 71, 86, 32)


func _help_close_rect() -> Rect2:
	return Rect2(700, 806, 200, 42)


func _pause_resume_rect() -> Rect2:
	return Rect2(660, 330, 280, 50)


func _pause_help_rect() -> Rect2:
	return Rect2(660, 392, 280, 50)


func _pause_restart_rect() -> Rect2:
	return Rect2(660, 454, 280, 50)


func _pause_menu_rect() -> Rect2:
	return Rect2(660, 516, 280, 50)


func _result_rematch_rect() -> Rect2:
	return Rect2(530, 600, 170, 48)


func _result_watch_rect() -> Rect2:
	return Rect2(715, 600, 170, 48)


func _result_menu_rect() -> Rect2:
	return Rect2(900, 600, 170, 48)


func _collection_open_rect() -> Rect2:
	return Rect2(420, 14, 190, 44)


func _collection_back_rect() -> Rect2:
	return Rect2(1430, 14, 130, 44)


func _collection_filter_rect(k: int) -> Rect2:
	return Rect2(71.0 + float(k) * 84.0, 64.0, 78.0, 26.0)


func _collection_filtered_ids() -> Array:
	var out: Array = []
	match collection_filter:
		"tower":
			for tid in GameData.TOWER_ORDER:
				out.append(str(tid))
		"all":
			out = GameData.ALL_CARD_IDS.duplicate()
		_:
			for mid in GameData.MONSTER_ORDER:
				if GameData.monster_tier(str(mid)) == collection_filter:
					out.append(str(mid))
	return out


func _collection_cols(n: int) -> int:
	if n > 16:
		return 8
	if n > 8:
		return 6
	if n > 4:
		return 5
	return maxi(1, n)


func _collection_card_rect(i: int) -> Rect2:
	var n: int = _collection_filtered_ids().size()
	var cols: int = _collection_cols(n)
	var card_w: float = 170.0
	var card_h: float = 132.0
	var gap_x: float = 6.0
	var gap_y: float = 8.0
	var total_w: float = float(cols) * card_w + float(cols - 1) * gap_x
	var x0: float = (float(GameData.CANVAS_W) - total_w) * 0.5
	var rows_n: int = int(ceil(float(maxi(1, n)) / float(cols)))
	var total_h: float = float(rows_n) * card_h + float(rows_n - 1) * gap_y
	var y0: float = 104.0 + maxf(0.0, (552.0 - total_h) * 0.5)
	if n <= 0:
		return Rect2(x0, y0, card_w, card_h)
	return Rect2(x0 + float(i % cols) * (card_w + gap_x), y0 + float(i / cols) * (card_h + gap_y), card_w, card_h)


func _collection_star_rect(i: int) -> Rect2:
	var r: Rect2 = _collection_card_rect(i)
	return Rect2(r.position.x + 10.0, r.position.y + 98.0, r.size.x - 20.0, 26.0)


func _collection_detail_rect() -> Rect2:
	return Rect2((float(GameData.CANVAS_W) - 464.0) * 0.5, (float(GameData.CANVAS_H) - 620.0) * 0.5, 464.0, 620.0)


func _card_detail_close_rect() -> Rect2:
	var r: Rect2 = _collection_detail_rect()
	return Rect2(r.position.x + r.size.x - 40.0, r.position.y + 9.0, 26.0, 26.0)


func _card_detail_star_rect() -> Rect2:
	var r: Rect2 = _collection_detail_rect()
	return Rect2(r.position.x + 20.0, r.position.y + 540.0, r.size.x - 40.0, 32.0)


# ---------------------------------------------------------------------------
# _draw
# ---------------------------------------------------------------------------
func _draw() -> void:
	draw_rect(Rect2(0, 0, float(GameData.CANVAS_W), float(GameData.CANVAS_H)), GameData.COL_BG)
	_draw_motes()
	match screen:
		SCREEN_MENU:
			_draw_menu()
		SCREEN_DECK:
			_draw_deck()
		SCREEN_BATTLE:
			_draw_battle()
		SCREEN_COLLECTION:
			_draw_collection()
	if overlay == "help":
		_draw_help_overlay()
	elif overlay == "pause":
		_draw_pause_overlay()
	elif overlay == "result":
		_draw_result_overlay()
	elif overlay == "card_detail":
		_draw_card_detail()
	_draw_toast()


func _draw_motes() -> void:
	for m in motes:
		var alpha: float = 0.055 + 0.035 * sin(anim_time * 0.8 + float(m["phase"]))
		draw_circle(Vector2(float(m["x"]), float(m["y"])), float(m["r"]), Color(0.65, 0.8, 1.0, alpha))


func _draw_toast() -> void:
	if toast_timer <= 0.0 or toast_text == "":
		return
	var alpha: float = clampf(toast_timer / 0.35, 0.0, 1.0)
	var size: int = 15
	var w: float = minf(1100.0, _text_w(toast_text, size) + 36.0)
	var y: float = 690.0 if screen == SCREEN_BATTLE else 18.0
	var rect := Rect2(800.0 - w * 0.5, y, w, 34.0)
	draw_rect(rect, Color(0.04, 0.06, 0.1, 0.92 * alpha))
	draw_rect(rect, _tint(toast_color, 0.7 * alpha), false, 1.5)
	_text_center_in(toast_text, rect, y + 22.0, size, _tint(toast_color, alpha))


# ---------------------------------------------------------------------------
# 主選單
# ---------------------------------------------------------------------------
func _draw_menu() -> void:
	draw_circle(Vector2(140, 800), 300.0, Color(1.0, 0.36, 0.41, 0.05))
	draw_circle(Vector2(1460, 800), 300.0, Color(0.3, 0.79, 0.94, 0.05))
	draw_circle(Vector2(140, 80), 260.0, Color(0.37, 0.84, 0.54, 0.04))
	draw_circle(Vector2(1460, 80), 260.0, Color(1.0, 0.7, 0.28, 0.04))
	_text_center_at("LANE TOWER WARS", 800, 176, 66, GameData.COL_GOLD)
	_text_center_at("四營環形攻防 · 26×10 大場地 · 五階怪獸 · 15 分鐘", 800, 224, 20, GameData.COL_MUTED)
	for i in range(4):
		var f: Dictionary = GameData.FACTIONS[i]
		var cx: float = 800.0 - 3.0 * 56.0 + float(i) * 112.0
		draw_circle(Vector2(cx, 292), 30.0, Color("#0b1020"))
		draw_circle(Vector2(cx, 292), 26.0, Color(f["color"]))
		_text_center_at(str(f["name"]), cx, 302, 24, Color("#0b1020"))
		var sub: String = "你"
		if i > 0:
			var plan = GameData.AI_PLAN[i]
			var lab: String = ""
			if plan != null:
				lab = str(GameData.DIFFICULTY_LABELS.get(str(plan), ""))
			sub = "AI · " + lab
		_text_center_at(sub, cx, 348, 13, GameData.COL_MUTED)
	_button(_menu_play_rect(), "開始對戰", Color("#2f7d4f"), true, 24)
	_button(_menu_collection_rect(), "卡牌收藏 · 寶箱 ×%d" % meta.chests(), Color("#2d4a7a"), true, 18)
	_button(_menu_help_rect(), "玩法說明", Color("#3a4358"), true, 18)
	var mute_lab: String = "開" if not meta.muted else "關"
	_button(_menu_mute_rect(), "音效：%s" % mute_lab, Color("#3a4358"), true, 18)
	_text_center_at("%s · line-td 玩法 · 1600×900" % VERSION, 800, 880, 13, GameData.COL_MUTED)
	_text("Enter／Space 開始　C 收藏　H 說明　M 靜音", 24, 880, 13, GameData.COL_MUTED)


# ---------------------------------------------------------------------------
# 揀選牌組
# ---------------------------------------------------------------------------
func _draw_deck_card(rect: Rect2, kind: String, card_id: String, selected: bool, hovered: bool, level: int) -> void:
	var team: Color = GameData.faction_color(_human_id())
	var fill: Color = GameData.COL_PANEL_LIGHT if hovered else GameData.COL_PANEL
	if selected:
		fill = GameData.COL_PANEL_HI
	var border_col: Color = team if selected else GameData.COL_BORDER
	if kind == "tower":
		var def: Dictionary = GameData.TOWERS[card_id]
		_panel(rect, fill, border_col, 2.2 if selected else 1.2)
		if selected:
			draw_rect(Rect2(rect.position.x + 2, rect.position.y + 2, rect.size.x - 4, 3), team)
		var anti_air: bool = GameData.is_anti_air(card_id)
		var has_dmg: bool = float(def.get("damage", 0.0)) > 0.0 or bool(def.get("ground_only", false))
		if anti_air or has_dmg:
			var tag := Rect2(rect.position.x + 82, rect.position.y + 4, 14, 14)
			var tag_bg: Color = Color("#1e3a5f") if anti_air else Color("#3a2a1e")
			var tag_fg: Color = Color("#7dd3fc") if anti_air else Color("#f6a04d")
			draw_rect(tag, tag_bg)
			draw_rect(tag, tag_fg.darkened(0.35), false, 1.0)
			_text_center_in("空" if anti_air else "地", tag, tag.position.y + 11, 9, tag_fg)
		battle_view.draw_icon(self, Rect2(rect.position.x + 20, rect.position.y + 6, 60, 44), "tower", card_id, level, team, anim_time)
		var cx: float = rect.position.x + rect.size.x * 0.5
		_text_center(_fit_text(str(def["name"]), 92.0, 12), cx, rect.position.y + 66, 12, GameData.COL_TEXT)
		_text_center(GameData.stars_text(meta.get_stars(card_id)), cx, rect.position.y + 80, 10, GameData.COL_GOLD)
		_text_center("%d 金" % int(def["cost"]), cx, rect.position.y + 94, 11, GameData.COL_GOLD)
		var tag_txt: String = "支援塔"
		var tag_col: Color = GameData.COL_MUTED
		if anti_air:
			tag_txt = "可對空"
			tag_col = Color("#7dd3fc")
		elif has_dmg:
			tag_txt = "只打地面"
			tag_col = Color("#f6a04d")
		_text_center(tag_txt, cx, rect.position.y + 109, 9, tag_col)
	else:
		var tier: String = GameData.monster_tier(card_id)
		var tcol: Color = GameData.tier_color(tier)
		fill = fill.lerp(tcol, 0.08)
		_panel(rect, fill, team if selected else tcol, 2.2 if selected else 1.4)
		if selected:
			draw_rect(Rect2(rect.position.x + 2, rect.position.y + 2, rect.size.x - 4, 3), team)
		var cnt: int = GameData.monster_count(card_id)
		var cb := Rect2(rect.position.x + 110, rect.position.y + 4, 26, 16)
		draw_rect(cb, tcol.darkened(0.55))
		draw_rect(cb, tcol.darkened(0.25), false, 1.0)
		_text_center_in("×%d" % cnt, cb, cb.position.y + 12, 10, tcol.lightened(0.3))
		battle_view.draw_icon(self, Rect2(rect.position.x + 8, rect.position.y + 10, 52, 52), "monster", card_id, level, team, anim_time)
		var tx: float = rect.position.x + 64.0
		_text(_fit_text(str(GameData.MONSTERS[card_id]["name"]), 70.0, 13), tx, rect.position.y + 28, 13, GameData.COL_TEXT)
		_text(GameData.stars_text(meta.get_stars(card_id)), tx, rect.position.y + 46, 11, GameData.COL_GOLD)
		_text("%d 金" % GameData.monster_total_cost(card_id), tx, rect.position.y + 64, 12, GameData.COL_GOLD)
		_text("收入 +%d" % int(GameData.MONSTERS[card_id].get("income_gain", 0)), tx, rect.position.y + 78, 10, GameData.COL_GOOD)
		_text("%d 金 ×%d" % [GameData.monster_unit_cost(card_id), cnt], tx, rect.position.y + 94, 10, GameData.COL_MUTED)
		_text("%s階" % GameData.tier_name(tier), rect.position.x + 8, rect.position.y + 116, 10, tcol)
		if GameData.is_flying(card_id):
			_text_right("飛行", rect.position.x + rect.size.x - 8, rect.position.y + 116, 10, Color("#7dd3fc"))


func _draw_deck_slot(rect: Rect2, kind: String, card_id: String, key_label: String) -> void:
	var hovered: bool = rect.has_point(hover_pos)
	if card_id == "":
		draw_rect(rect, Color("#0f1626"))
		draw_rect(rect, GameData.COL_BORDER, false, 1.0)
		_text_center_in("－ 空 －", rect, rect.position.y + 19, 11, GameData.COL_MUTED)
		return
	var def: Dictionary = GameData.TOWERS[card_id] if kind == "tower" else GameData.MONSTERS[card_id]
	var fill: Color = GameData.COL_PANEL_HI if hovered else GameData.COL_PANEL_LIGHT
	draw_rect(rect, fill)
	draw_rect(rect, GameData.COL_BORDER, false, 1.0)
	var kc := Rect2(rect.position.x + 4, rect.position.y + 3, 20, 21)
	draw_rect(kc, GameData.COL_PANEL_HI)
	_text_center_in(key_label, kc, kc.position.y + 15, 11, GameData.COL_GOLD)
	_text(_fit_text(str(def["name"]), 116.0, 12), rect.position.x + 30, rect.position.y + 19, 12, GameData.COL_TEXT)
	_text(GameData.stars_text(meta.get_stars(card_id)), rect.position.x + 150, rect.position.y + 19, 10, GameData.COL_GOLD)
	var cost_txt: String = "%d 金" % (int(def["cost"]) if kind == "tower" else GameData.monster_total_cost(card_id))
	_text_right(cost_txt, rect.position.x + rect.size.x - 8, rect.position.y + 19, 11, GameData.COL_MUTED)


func _draw_deck() -> void:
	_text_center_at("揀選牌組", 800, 58, 32, GameData.COL_GOLD)
	_text_center_at("揀 6 座塔 + 6 隻怪獸（20 隻五階怪可選）；Q–Y 對應塔卡，1–6 對應怪獸卡", 800, 88, 14, GameData.COL_MUTED)
	_text("塔（Q–Y · 12 張）", 24, 140, 15, GameData.COL_GOLD)
	_text("怪獸（1–6 · 20 張）", 792, 140, 15, GameData.COL_GOLD)
	for i in range(GameData.TOWER_ORDER.size()):
		var tid: String = str(GameData.TOWER_ORDER[i])
		var tr: Rect2 = _deck_tower_rect(i)
		_draw_deck_card(tr, "tower", tid, deck_towers.has(tid), tr.has_point(hover_pos), meta.get_stars(tid))
	for i in range(GameData.MONSTER_ORDER.size()):
		var mid: String = str(GameData.MONSTER_ORDER[i])
		var mr: Rect2 = _deck_monster_rect(i)
		_draw_deck_card(mr, "monster", mid, deck_monsters.has(mid), mr.has_point(hover_pos), 1)
	var lx: float = 24.0
	var ly: float = 530.0
	_text("塔卡標記：", lx, ly, 11, GameData.COL_MUTED)
	_text("右上「空」＝可對空（打得到飛行怪）", lx, ly + 18.0, 11, Color("#7dd3fc"))
	_text("右上「地」＝只打地面（打唔到飛行怪）；無標記＝支援塔", lx, ly + 34.0, 11, Color("#f6a04d"))
	_text("怪獸卡：×N 係一次派出隻數，卡上金價＝總價（單隻 × N）", lx, ly + 54.0, 11, GameData.COL_MUTED)
	_text("每種怪獸每次派出只結算一次收入；星級同收藏同步", lx, ly + 70.0, 11, GameData.COL_MUTED)
	_text("五階：木・銅・銀・金・鑽（邊框顏色），鑽階最貴最強", lx, ly + 86.0, 11, GameData.COL_MUTED)
	var panel := Rect2(460, 148, 276, 558)
	_panel(panel, GameData.COL_PANEL, GameData.COL_BORDER)
	_text_center_in("你嘅出戰牌組", panel, 174, 15, GameData.COL_TEXT)
	_text("塔", 474, 192, 11, GameData.COL_MUTED)
	_text("怪獸", 474, 396, 11, GameData.COL_MUTED)
	for i in range(GameData.DECK_SIZE):
		var tid2: String = str(deck_towers[i]) if i < deck_towers.size() else ""
		_draw_deck_slot(_deck_chosen_tower_rect(i), "tower", tid2, str(GameData.BUILD_KEY_LABELS[i]))
		var mid2: String = str(deck_monsters[i]) if i < deck_monsters.size() else ""
		_draw_deck_slot(_deck_chosen_monster_rect(i), "monster", mid2, str(GameData.SUMMON_KEY_LABELS[i]))
	var ready: bool = deck_towers.size() == GameData.DECK_SIZE and deck_monsters.size() == GameData.DECK_SIZE
	var count_col: Color = GameData.COL_GOOD if ready else GameData.COL_WARN
	_text_center_in("塔 %d／6　·　怪獸 %d／6" % [deck_towers.size(), deck_monsters.size()], panel, 606, 15, count_col)
	_text_center_in("點左邊卡牌加入／移除；點已選列都可以移除", panel, 630, 11, GameData.COL_MUTED)
	_text_center_in("星級同收藏同步：星越高，局內數值同最高等級越高", panel, 650, 11, GameData.COL_MUTED)
	_text_center_in("怪獸卡總價＝單隻金價 × 隻數", panel, 670, 11, GameData.COL_MUTED)
	_button(_deck_confirm_rect(), "開始對戰（Enter）", Color("#2f7d4f"), ready, 17)
	_button(_deck_back_rect(), "返回（Esc）", Color("#3a4358"), true, 14)


# ---------------------------------------------------------------------------
# 對戰
# ---------------------------------------------------------------------------
func _draw_battle() -> void:
	if sim == null:
		return
	draw_rect(Rect2(0, 0, 1600, 900), Color("#080d1a"))
	var lane: int = clampi(active_lane, 0, 3)
	var st := {
		"active_lane": lane,
		"my_lane": my_lane,
		"selected_tower_id": selected_tower_id,
		"selected_build": selected_build,
		"hover_cell": hover_cell,
		"show_heat": show_heat,
		"show_grid": show_grid,
		"camera_x": camera_x,
		"effects": _fx_for_lane(effects, lane),
		"particles": _fx_for_lane(particles, lane),
		"floaters": _fx_for_lane(floaters, lane),
	}
	battle_view.draw_world(self, sim, anim_time, st)
	_draw_topbar()
	_draw_bottom_bar()
	if tutorial_active:
		_draw_tutorial()


func _draw_topbar() -> void:
	draw_rect(Rect2(0, 0, float(GameData.CANVAS_W), float(GameData.TOP_H)), GameData.COL_PANEL)
	draw_rect(Rect2(0, float(GameData.TOP_H) - 1.0, float(GameData.CANVAS_W), 1.0), GameData.COL_BORDER)
	for i in range(4):
		_draw_faction_tab(i)
	_draw_resources()


func _draw_faction_tab(i: int) -> void:
	var rect: Rect2 = _faction_rect(i)
	var f: Dictionary = GameData.FACTIONS[i]
	var col: Color = f["color"]
	var dark: Color = f["dark"]
	var p = null
	if sim != null and i < sim.state.players.size():
		p = sim.state.players[i]
	var alive: bool = p != null and p.alive
	var hovered: bool = rect.has_point(hover_pos)
	var active: bool = active_lane == i
	var fill: Color = dark.darkened(0.35)
	if active:
		fill = dark.darkened(0.1)
	if hovered:
		fill = fill.lightened(0.12)
	draw_rect(rect, fill)
	var ex: float = rect.position.x + 18.0
	var ey: float = rect.position.y + 18.0
	draw_circle(Vector2(ex, ey), 13.0, Color("#0b1020"))
	draw_circle(Vector2(ex, ey), 10.5, col if alive else Color("#4a5165"))
	_text_center_at(str(f["name"]), ex, ey + 4.0, 11, Color("#0b1020") if alive else Color("#1a1f2c"))
	var name_txt: String = str(f["name"])
	if i == HUMAN_INDEX:
		name_txt += "（你）"
	_text(_fit_text(name_txt, 86.0, 12), rect.position.x + 34.0, rect.position.y + 14.0, 12, GameData.COL_TEXT if alive else GameData.COL_MUTED)
	var sub: String = ""
	var sub_col: Color = GameData.COL_MUTED
	if p == null or not alive:
		sub = "已淘汰"
		sub_col = GameData.COL_BAD
	elif i == HUMAN_INDEX:
		sub = "HP %d · 金 %d" % [int(ceil(p.hp)), int(p.gold)]
	else:
		var diff_lab: String = str(GameData.DIFFICULTY_LABELS.get(str(p.difficulty), ""))
		sub = "%s · HP %d" % [diff_lab, int(ceil(p.hp))]
	_text(_fit_text(sub, 88.0, 10), rect.position.x + 34.0, rect.position.y + 29.0, 10, sub_col)
	draw_rect(rect, col if active else GameData.COL_BORDER, false, 2.0 if active else 1.0)
	if active:
		draw_rect(Rect2(rect.position.x + 4, rect.position.y + rect.size.y - 3, rect.size.x - 8, 2), col)
	if p != null and not alive:
		draw_rect(rect, Color(0.0, 0.0, 0.0, 0.32))


func _draw_resources() -> void:
	var p = _human()
	if p == null:
		return
	draw_line(Vector2(544, 7), Vector2(544, 37), GameData.COL_BORDER, 1.0)
	draw_circle(Vector2(556, 22), 7.0, Color("#8a6a25"))
	draw_circle(Vector2(556, 22), 5.5, GameData.COL_GOLD)
	_text("金 %d" % int(p.gold), 568, 28, 17, GameData.COL_GOLD)
	var interval: float = sim.next_income_interval()
	_text("收入 +%d／%ds" % [int(sim.income_per_tick(p)), int(interval)], 652, 27, 12, GameData.COL_GOOD)
	if bool(sim.state.fast_income):
		var pill := Rect2(766, 11, 34, 22)
		draw_rect(pill, GameData.COL_GOLD)
		_text_center_in("×2", pill, pill.position.y + 16, 13, Color("#1a1408"))
	_text("生命 %d／%d" % [int(ceil(p.hp)), int(GameData.START_HP)], 812, 27, 13, GameData.COL_HP)
	var t_now: float = float(sim.state.t)
	var next_in: float = maxf(0.0, float(sim.state.next_income_at) - t_now)
	var txt_col: Color = GameData.COL_TEXT
	if next_in <= 3.0:
		var pulse: float = 0.5 + 0.5 * sin(anim_time * 10.0)
		txt_col = GameData.COL_HP.lerp(Color("#fff1f2"), pulse * 0.55)
	_text("下次收入 %.1fs" % next_in, 916, 17, 11, txt_col)
	var bar := Rect2(916, 23, 150, 6)
	draw_rect(bar, Color("#0b1020"))
	var frac: float = clampf(1.0 - next_in / maxf(1.0, interval), 0.0, 1.0)
	draw_rect(Rect2(bar.position.x, bar.position.y, bar.size.x * frac, bar.size.y), txt_col if next_in <= 3.0 else GameData.COL_GOLD)
	draw_rect(bar, GameData.COL_BORDER, false, 1.0)
	var next_wave: float = maxf(0.0, float(sim.state.next_base_wave_at) - t_now)
	var wave_interval: float = float(GameData.BASE_WAVE_INTERVAL)
	if t_now < float(GameData.BASE_WAVE_FIRST) - 0.01:
		wave_interval = float(GameData.BASE_WAVE_FIRST)
	var next_wave_no: int = GameData.base_wave_number(t_now) + 1
	_text("第%d波 %.1fs" % [next_wave_no, next_wave], 1082, 17, 11, GameData.COL_MUTED)
	var wbar := Rect2(1082, 23, 96, 5)
	draw_rect(wbar, Color("#0b1020"))
	var wfrac: float = clampf(1.0 - next_wave / maxf(1.0, wave_interval), 0.0, 1.0)
	draw_rect(Rect2(wbar.position.x, wbar.position.y, wbar.size.x * wfrac, wbar.size.y), Color("#b7c4dc"))
	draw_rect(wbar, GameData.COL_BORDER, false, 1.0)
	var remain: float = maxf(0.0, float(GameData.MATCH_TIME_LIMIT) - t_now)
	var ccol: Color = GameData.COL_TEXT
	if remain <= float(GameData.TIME_WARN_AT):
		var pulse2: float = 0.5 + 0.5 * sin(anim_time * 8.0)
		ccol = GameData.COL_HP.lerp(Color("#fff1f2"), pulse2 * 0.5)
	_text_right("剩餘 %s" % _fmt_time(remain), 1434, 29, 18, ccol)
	_text_right("用時 %s" % _fmt_time(t_now), 1590, 28, 12, GameData.COL_MUTED)
	if watching:
		_text_right("觀戰中", 1590, 14, 10, GameData.COL_WARN)


func _draw_bottom_bar() -> void:
	draw_rect(Rect2(0, 764, 1600, 136), GameData.COL_PANEL)
	draw_rect(Rect2(0, 764, 1600, 1), GameData.COL_BORDER)
	_draw_log_panel()
	_draw_minimap_panel()
	_draw_inspect_panel()
	_draw_tower_cards()
	_draw_monster_cards()


func _draw_log_panel() -> void:
	var rect := Rect2(8, 770, 314, 124)
	_panel(rect, GameData.COL_PANEL, GameData.COL_BORDER)
	_text("戰報", rect.position.x + 8, rect.position.y + 15, 11, GameData.COL_MUTED)
	var n: int = log_lines.size()
	var base_y: float = 885.0
	for i in range(n):
		var line: Dictionary = log_lines[i]
		var y: float = base_y - float(n - 1 - i) * 15.0
		var col: Color = line.get("color", GameData.COL_TEXT)
		_text(_fit_text(str(line.get("text", "")), 298.0, 11), rect.position.x + 8, y, 11, col)


func _draw_minimap_panel() -> void:
	var rect := Rect2(328, 770, 250, 124)
	_panel(rect, GameData.COL_PANEL, GameData.COL_BORDER)
	_text("戰場（撳切換／跳位）", rect.position.x + 8, rect.position.y + 15, 11, GameData.COL_MUTED)
	battle_view.draw_minimap(self, sim, _minimap_rect(), active_lane, anim_time, camera_x)


func _hover_card_info() -> Dictionary:
	if sim == null or screen != SCREEN_BATTLE:
		return {}
	var p = _human()
	if p == null:
		return {}
	for i in range(p.tower_cards.size()):
		if _tower_card_rect(i).has_point(hover_pos):
			return {"kind": "tower", "id": str(p.tower_cards[i])}
	for i in range(p.monster_cards.size()):
		if _monster_card_rect(i).has_point(hover_pos):
			return {"kind": "monster", "id": str(p.monster_cards[i])}
	return {}


func _draw_inspect_panel() -> void:
	var rect := Rect2(584, 770, 200, 124)
	_panel(rect, GameData.COL_PANEL, GameData.COL_BORDER)
	_text("資訊", rect.position.x + 8, rect.position.y + 14, 10, GameData.COL_MUTED)
	var tw = _selected_tower()
	var title: String = "揀卡牌或塔睇資料"
	var title_col: Color = GameData.COL_MUTED
	var lines: Array = []
	var human = _human()
	if tw != null:
		var def: Dictionary = GameData.TOWERS.get(tw.type, {})
		var owner_name: String = "你" if tw.owner == _human_id() else GameData.faction_name(tw.owner)
		title = "%s Lv.%d · %s" % [str(def.get("name", tw.type)), int(tw.level), owner_name]
		title_col = GameData.faction_color(tw.owner).lightened(0.2)
		lines.append("生命 %d/%d" % [int(ceil(tw.hp)), int(tw.max_hp)])
		var dmg: float = sim.tower_damage(tw)
		if dmg > 0.0:
			var aa: String = "可對空" if GameData.is_anti_air(tw.type) else "只打地面"
			lines.append("傷害 %s · 射程 %s 格 · %s" % [_fmt_num(dmg), _fmt_num(sim.tower_range(tw)), aa])
		else:
			lines.append("支援塔（不攻擊）")
		var tip: Array = GameData.tower_tip(tw.type, GameData.player_card_star(sim.find_player(tw.owner), "tower", tw.type))
		if tip.size() > 4:
			lines.append(str(tip[4]))
	elif human != null:
		var hc: Dictionary = _hover_card_info()
		if not hc.is_empty():
			var cid: String = str(hc["id"])
			title_col = GameData.COL_TEXT
			if str(hc["kind"]) == "tower":
				title = _card_name(cid)
				var tlines: Array = GameData.tower_tip(cid, meta.get_stars(cid))
				for j in range(1, tlines.size()):
					lines.append(str(tlines[j]))
			else:
				title = _card_name(cid)
				var lv: int = int(human.monster_levels.get(cid, 1))
				var max_lv: int = GameData.player_max_level(human, "monster", cid)
				var up_cost: int = GameData.monster_upgrade_cost(cid, lv + 1)
				var mlines: Array = GameData.monster_tip(cid, lv, max_lv, meta.get_stars(cid), up_cost)
				for j in range(1, mlines.size()):
					lines.append(str(mlines[j]))
	_text(_fit_text(title, 184.0, 12), rect.position.x + 8, rect.position.y + 27, 12, title_col)
	for i in range(mini(2, lines.size())):
		_text(_fit_text(str(lines[i]), 184.0, 10), rect.position.x + 8, rect.position.y + 39 + i * 11, 10, GameData.COL_MUTED)
	# 升級掣
	var up_rect: Rect2 = _upgrade_rect()
	var up_label: String = "升級（U）"
	var up_col: Color = Color("#2f7d4f")
	var up_enabled: bool = false
	if tw != null and tw.owner == _human_id() and human != null:
		var max_lv: int = GameData.player_max_level(human, "tower", tw.type)
		if tw.level >= max_lv:
			up_label = "已達最高等級 Lv.%d" % tw.level
			up_col = Color("#3a4358")
		else:
			var uc: int = GameData.tower_upgrade_cost(GameData.TOWERS[tw.type], tw.level + 1)
			up_enabled = human.alive and human.gold >= uc
			up_label = "升級 Lv.%d（%d 金）" % [tw.level + 1, uc]
			if not up_enabled:
				up_col = Color("#3a4358")
	elif tw != null:
		up_label = "對手嘅塔"
		up_col = Color("#3a4358")
	else:
		up_col = Color("#3a4358")
	_button(up_rect, up_label, up_col, up_enabled, 11)
	# 賣塔掣
	var sell_rect: Rect2 = _sell_rect()
	var sell_label: String = "賣塔（X）"
	var sell_col: Color = Color("#5a2f3a")
	var sell_enabled: bool = false
	if tw != null and tw.owner == _human_id() and human != null:
		if tw.level > 1:
			sell_label = "升級過唔賣得"
			sell_col = Color("#3a4358")
		else:
			sell_enabled = human.alive
			var refund: int = int(floor(float(GameData.TOWERS[tw.type]["cost"]) * GameData.SELL_REFUND))
			sell_label = "賣 +%d" % refund
	elif tw != null:
		sell_label = "對手嘅塔"
		sell_col = Color("#3a4358")
	else:
		sell_col = Color("#3a4358")
	_button(sell_rect, sell_label, sell_col, sell_enabled, 10)
	_button(_help_btn_rect(), "說明", Color("#3a4358"), true, 10)
	var mute_lab: String = "靜音" if not meta.muted else "開聲"
	_button(_mute_btn_rect(), mute_lab, Color("#3a4358"), true, 10)
	_button(_restart_btn_rect(), "重開", Color("#3a4358"), true, 10)


func _draw_tower_cards() -> void:
	var p = _human()
	if p == null:
		return
	var human_alive: bool = p.alive and str(sim.state.status) == "running"
	var team: Color = GameData.faction_color(_human_id())
	for i in range(p.tower_cards.size()):
		var ttype: String = str(p.tower_cards[i])
		var rect: Rect2 = _tower_card_rect(i)
		var def: Dictionary = GameData.TOWERS.get(ttype, {})
		var cost: int = int(def.get("cost", 0))
		var star: int = GameData.player_card_star(p, "tower", ttype)
		var afford: bool = human_alive and p.gold >= cost
		var sel: bool = selected_build == ttype
		var hovered: bool = human_alive and rect.has_point(hover_pos)
		var fill: Color = GameData.COL_PANEL_HI if sel else (GameData.COL_PANEL_LIGHT if hovered else GameData.COL_PANEL)
		if not afford:
			fill = fill.darkened(0.25)
		_panel(rect, fill, GameData.COL_GOLD if sel else GameData.COL_BORDER, 2.2 if sel else 1.2)
		var kb := Rect2(rect.position.x + 3, rect.position.y + 3, 16, 16)
		draw_rect(kb, GameData.COL_PANEL_HI)
		draw_rect(kb, GameData.COL_BORDER, false, 1.0)
		_text_center_in(str(GameData.BUILD_KEY_LABELS[i]), kb, kb.position.y + 12, 9, GameData.COL_GOLD)
		var anti_air: bool = GameData.is_anti_air(ttype)
		var has_dmg: bool = float(def.get("damage", 0.0)) > 0.0 or bool(def.get("ground_only", false))
		if anti_air or has_dmg:
			var tag := Rect2(rect.position.x + 38, rect.position.y + 3, 14, 14)
			var tag_bg: Color = Color("#1e3a5f") if anti_air else Color("#3a2a1e")
			var tag_fg: Color = Color("#7dd3fc") if anti_air else Color("#f6a04d")
			draw_rect(tag, tag_bg)
			draw_rect(tag, tag_fg.darkened(0.35), false, 1.0)
			_text_center_in("空" if anti_air else "地", tag, tag.position.y + 11, 9, tag_fg)
		battle_view.draw_icon(self, Rect2(rect.position.x + 4, rect.position.y + 21, 47, 40), "tower", ttype, 1, team, anim_time)
		var cx: float = rect.position.x + rect.size.x * 0.5
		_text_center(_fit_text(str(def.get("name", "")), 50.0, 10), cx, rect.position.y + 75, 10, GameData.COL_TEXT if afford else GameData.COL_MUTED)
		_text_center(GameData.stars_text(star), cx, rect.position.y + 88, 9, GameData.COL_GOLD)
		_text_center("%d 金" % cost, cx, rect.position.y + 104, 11, GameData.COL_GOLD if afford else GameData.COL_BAD)


func _draw_monster_cards() -> void:
	var p = _human()
	if p == null:
		return
	var human_alive: bool = p.alive and str(sim.state.status) == "running"
	var lock_left: float = sim.summon_lock_remaining()
	var locked: bool = human_alive and lock_left > 1e-6
	var team: Color = GameData.faction_color(_human_id())
	for i in range(p.monster_cards.size()):
		var mtype: String = str(p.monster_cards[i])
		var rect: Rect2 = _monster_card_rect(i)
		var def: Dictionary = GameData.MONSTERS.get(mtype, {})
		var total: int = GameData.monster_total_cost(mtype)
		var cnt: int = GameData.monster_count(mtype)
		var tier: String = GameData.monster_tier(mtype)
		var tcol: Color = GameData.tier_color(tier)
		var afford: bool = human_alive and not locked and p.gold >= total
		var hovered: bool = human_alive and not locked and rect.has_point(hover_pos)
		var fill: Color = GameData.COL_PANEL_LIGHT if hovered else GameData.COL_PANEL
		fill = fill.lerp(tcol, 0.08)
		if not afford:
			fill = fill.darkened(0.28)
		_panel(rect, fill, tcol if afford else tcol.darkened(0.35), 1.6)
		var kb := Rect2(rect.position.x + 3, rect.position.y + 3, 15, 15)
		draw_rect(kb, GameData.COL_PANEL_HI)
		draw_rect(kb, GameData.COL_BORDER, false, 1.0)
		_text_center_in(str(GameData.SUMMON_KEY_LABELS[i]), kb, kb.position.y + 11.5, 9, GameData.COL_GOLD)
		var cb := Rect2(rect.position.x + 41, rect.position.y + 3, 28, 15)
		draw_rect(cb, tcol.darkened(0.55))
		draw_rect(cb, tcol.darkened(0.25), false, 1.0)
		_text_center_in("×%d" % cnt, cb, cb.position.y + 11.5, 10, tcol.lightened(0.3))
		var cx: float = rect.position.x + 36
		_text_center(_fit_text(str(def.get("name", "")), 64.0, 10), cx, rect.position.y + 30, 10, GameData.COL_TEXT)
		var lv: int = int(p.monster_levels.get(mtype, 1))
		battle_view.draw_icon(self, Rect2(rect.position.x + 10, rect.position.y + 34, 52, 36), "monster", mtype, lv, team, anim_time)
		if locked:
			draw_rect(rect, Color(0.02, 0.03, 0.07, 0.35))
			var lock_band := Rect2(rect.position.x + 7, rect.position.y + 35, 58, 31)
			draw_rect(lock_band, Color(0.02, 0.03, 0.07, 0.88))
			draw_rect(lock_band, Color(GameData.COL_WARN, 0.7), false, 1.0)
			_text_center("未解鎖", cx, rect.position.y + 48, 11, GameData.COL_WARN)
			_text_center("%.0fs 後" % ceil(lock_left), cx, rect.position.y + 62, 10, GameData.COL_TEXT)
		_text_center("%d 金" % total, cx, rect.position.y + 82, 11, GameData.COL_GOLD if afford else GameData.COL_BAD)
		_text_center("收入 +%d" % int(def.get("income_gain", 0)), cx, rect.position.y + 94, 9, GameData.COL_GOOD if not locked else GameData.COL_MUTED)
		var max_lv: int = GameData.player_max_level(p, "monster", mtype)
		var plus: Rect2 = _monster_plus_rect(i)
		var up_cost: int = GameData.monster_upgrade_cost(mtype, lv + 1)
		var can_up: bool = human_alive and lv < max_lv
		var up_afford: bool = can_up and p.gold >= up_cost
		var pfill: Color = Color("#323a4c")
		if human_alive and lv < max_lv:
			pfill = Color("#2f7d4f") if up_afford else Color("#3a3f4d")
		if can_up and plus.has_point(hover_pos):
			pfill = pfill.lightened(0.15)
		draw_rect(plus, pfill)
		draw_rect(plus, GameData.COL_BORDER, false, 1.0)
		_text_center_in("+" if lv < max_lv else "滿", plus, plus.position.y + 15, 12, GameData.COL_TEXT if up_afford else GameData.COL_MUTED)
		_text("Lv%d" % lv, rect.position.x + 5, rect.position.y + 116, 10, GameData.COL_TEXT)


func _draw_tutorial() -> void:
	var texts := [
		"教學 1／3：撳 Q–Y 揀一張塔卡，再喺你條紅色賽道嘅空格左鍵起塔。A／D、拖曳或者掂邊緣可以左右移動鏡頭。",
		"教學 2／3：開局 50 秒後撳 1–6 派怪（每次出卡牌寫明嘅隻數），佢哋會行去順時針下一個營地，同時增加收入。",
		"教學 3／3：左鍵揀塔可以用 U 升級、X 賣塔；F3 熱圖，Space 暫停。準備好就撳「開始」！",
	]
	var idx: int = clampi(tutorial_step, 0, 2)
	var rect: Rect2 = _tutorial_banner_rect()
	_panel(rect, Color(0.06, 0.09, 0.16, 0.94), GameData.COL_GOLD, 1.5)
	var lines: Array = _wrap_text(str(texts[idx]), 404.0, 12)
	var y: float = rect.position.y + 24.0
	for ln in lines:
		_text(str(ln), rect.position.x + 14.0, y, 12, GameData.COL_TEXT)
		y += 17.0
	var label: String = "開始" if idx >= 2 else "下一步"
	_button(_tutorial_next_rect(), label, Color("#2f7d4f"), true, 13)
	_button(_tutorial_skip_rect(), "略過", Color("#3a4358"), true, 12)


# ---------------------------------------------------------------------------
# 收藏
# ---------------------------------------------------------------------------
func _draw_collection() -> void:
	draw_rect(Rect2(0, 0, 1600, 900), GameData.COL_BG)
	_draw_motes()
	_text("卡牌收藏", 71, 48, 28, GameData.COL_GOLD)
	_text("寶箱 ×%d" % meta.chests(), 300, 46, 18, GameData.COL_TEXT)
	_button(_collection_open_rect(), "開寶箱（Space）", Color("#8a6a25"), meta.chests() > 0, 15)
	_button(_collection_back_rect(), "返回（Esc）", Color("#3a4358"), true, 14)
	_text("篩選", 18, 82, 11, GameData.COL_MUTED)
	for k in range(COLLECTION_FILTERS.size()):
		var fid: String = str(COLLECTION_FILTERS[k][0])
		var flab: String = str(COLLECTION_FILTERS[k][1])
		var fr: Rect2 = _collection_filter_rect(k)
		var active: bool = collection_filter == fid
		_button(fr, flab, Color("#2d4a7a") if active else Color("#3a4358"), true, 12)
		if active:
			draw_rect(fr, GameData.COL_GOLD, false, 2.0)
	var ids: Array = _collection_filtered_ids()
	_text("共 %d 張 · 塔 12（Q–Y）· 怪獸 20（木／銅／銀／金／鑽 各 4）· 寶箱權重 木45 銅27 銀16 金9 鑽3" % ids.size(), 686, 82, 11, GameData.COL_MUTED)
	for i in range(ids.size()):
		var cid: String = str(ids[i])
		var kind: String = "tower" if GameData.TOWERS.has(cid) else "monster"
		_draw_collection_card(i, kind, cid)
	_draw_collection_reveal()


func _draw_collection_card(i: int, kind: String, card_id: String) -> void:
	var rect: Rect2 = _collection_card_rect(i)
	var def: Dictionary = GameData.TOWERS[card_id] if kind == "tower" else GameData.MONSTERS[card_id]
	var stars: int = meta.get_stars(card_id)
	var copies: int = meta.get_copies(card_id)
	var accent: Color = Color("#4c8fd6")
	if kind == "monster":
		accent = GameData.tier_color(GameData.card_tier(card_id))
	var hovered: bool = rect.has_point(hover_pos)
	_panel(rect, GameData.COL_PANEL_LIGHT if hovered else GameData.COL_PANEL, accent.darkened(0.25) if kind == "monster" else GameData.COL_BORDER, 1.4)
	draw_rect(Rect2(rect.position.x + 2, rect.position.y + 2, rect.size.x - 4, 4), accent)
	draw_rect(Rect2(rect.position.x + 2, rect.position.y + 6, rect.size.x - 4, 1), _tint(accent, 0.35))
	battle_view.draw_icon(self, Rect2(rect.position.x + 10, rect.position.y + 12, 56, 54), kind, card_id, maxi(1, stars), accent.lightened(0.25), anim_time)
	var tx: float = rect.position.x + 72.0
	_text(_fit_text(str(def["name"]), 92.0, 13), tx, rect.position.y + 28, 13, GameData.COL_TEXT)
	_text(GameData.stars_text(stars), tx, rect.position.y + 46, 11, GameData.COL_GOLD)
	if kind == "tower":
		var tag_txt: String = "支援塔"
		if GameData.is_anti_air(card_id):
			tag_txt = "可對空"
		elif float(def.get("damage", 0.0)) > 0.0 or bool(def.get("ground_only", false)):
			tag_txt = "只打地面"
		_text(_fit_text("%d 金 · %s" % [int(def["cost"]), tag_txt], 92.0, 10), tx, rect.position.y + 62, 10, GameData.COL_MUTED)
	else:
		var tcol: Color = GameData.tier_color(GameData.monster_tier(card_id))
		_text(_fit_text("%s階 · 收入 +%d" % [GameData.tier_name(GameData.monster_tier(card_id)), int(def.get("income_gain", 0))], 92.0, 10), tx, rect.position.y + 62, 10, tcol)
		var u_txt: String = "×%d 隻" % GameData.monster_count(card_id)
		if GameData.is_flying(card_id):
			u_txt += " · 飛行"
		_text(u_txt, rect.position.x + 10, rect.position.y + 82, 10, Color("#7dd3fc") if GameData.is_flying(card_id) else GameData.COL_MUTED)
	var next_cost: int = meta.next_star_cost(card_id)
	if next_cost < 0:
		_text(_fit_text("已滿星 · 解鎖 Lv4", 92.0, 10), tx, rect.position.y + 78, 10, GameData.COL_GOOD)
	elif copies >= next_cost:
		_text(_fit_text("複製 %d／%d 可升星" % [copies, next_cost], 92.0, 10), tx, rect.position.y + 78, 10, GameData.COL_GOLD)
	else:
		_text(_fit_text("複製 %d／%d" % [copies, next_cost], 92.0, 10), tx, rect.position.y + 78, 10, GameData.COL_MUTED)
	var srect: Rect2 = _collection_star_rect(i)
	if next_cost < 0:
		_button(srect, "已滿星", Color("#3a4358"), false, 11)
	elif copies >= next_cost:
		_button(srect, "升星（%d 複製）" % next_cost, Color("#8a6a25"), true, 11)
	else:
		_button(srect, "仲差 %d 張" % (next_cost - copies), Color("#3a4358"), false, 11)


func _draw_collection_reveal() -> void:
	var panel := Rect2(71, 668, 1458, 220)
	_panel(panel, GameData.COL_PANEL, GameData.COL_BORDER)
	if collection_reveal.is_empty():
		_text("點樣升星？", panel.position.x + 18, panel.position.y + 30, 16, GameData.COL_GOLD)
		var hint: String = "完成對戰（被淘汰或者打到最後）都會送寶箱 ×1。開箱會抽 3 張未滿 3★ 嘅卡（按階級權重：木 45／銅 27／銀 16／金 9／鑽 3；塔每張 25），每張 +1 複製。複製數儲夠就可以升星：木／銅階要 10、20 張；銀階 8、16；金階 6、12；鑽階 4、8；塔 10、20。升星後數值 ×1.15／×1.3，3★ 解鎖局內 Lv4。\n提示：每場對戰前可以喺「揀選牌組」換走未升星嘅卡；星級越高，開局越有力。"
		var lines: Array = _wrap_text(hint, 1410.0, 14)
		var y: float = panel.position.y + 62
		for ln in lines:
			_text(str(ln), panel.position.x + 18, y, 14, Color("#cfd8ea"))
			y += 23.0
		return
	_text("開箱結果 ×%d 張" % collection_reveal.size(), panel.position.x + 18, panel.position.y + 30, 16, GameData.COL_GOLD)
	for j in range(collection_reveal.size()):
		var item: Dictionary = collection_reveal[j]
		var cid: String = str(item.get("card_id", ""))
		var is_tower: bool = GameData.TOWER_ORDER.has(cid)
		var def: Dictionary = GameData.TOWERS[cid] if is_tower else GameData.MONSTERS[cid]
		var ix: float = panel.position.x + 18.0 + float(j) * 474.0
		var irect := Rect2(ix, panel.position.y + 42.0, 458.0, 160.0)
		var accent: Color = Color("#4c8fd6")
		if not is_tower:
			accent = GameData.tier_color(GameData.monster_tier(cid))
		_panel(irect, GameData.COL_PANEL_LIGHT, accent.darkened(0.2), 1.6)
		draw_rect(Rect2(irect.position.x + 2, irect.position.y + 2, irect.size.x - 4, 4), accent)
		var kind_s: String = "tower" if is_tower else "monster"
		var stars: int = int(item.get("stars", 1))
		battle_view.draw_icon(self, Rect2(irect.position.x + 12, irect.position.y + 26, 84, 84), kind_s, cid, maxi(1, stars), accent.lightened(0.25), anim_time)
		var name_s: String = "＋%s" % str(def["name"])
		_text(name_s, irect.position.x + 108, irect.position.y + 38, 19, GameData.COL_TEXT)
		var name_w: float = _text_w(name_s, 19)
		var tag_s: String = "塔" if is_tower else "%s階" % GameData.tier_name(GameData.monster_tier(cid))
		_text(tag_s, irect.position.x + 108 + name_w + 8, irect.position.y + 38, 13, accent.lightened(0.25))
		_text("複製 +1　而家 %d 張　%s" % [int(item.get("copies", 0)), GameData.stars_text(stars)], irect.position.x + 108, irect.position.y + 66, 13, GameData.COL_GOLD)
		var can_up: bool = meta.can_star_up(cid)
		var note: String = ""
		var note_col: Color = GameData.COL_MUTED
		if stars >= GameData.MAX_STARS:
			note = "已滿星"
		elif can_up:
			note = "可以升星！撳上面張卡嘅升星掣"
			note_col = GameData.COL_GOOD
		else:
			note = "儲夠 %d 張可以升星" % meta.next_star_cost(cid)
		_text(_fit_text(note, 338.0, 13), irect.position.x + 108, irect.position.y + 90, 13, note_col)
		var tip_line: String = ""
		var tip_line2: String = ""
		if is_tower:
			var tip: Array = GameData.tower_tip(cid, stars)
			tip_line = str(tip[1]) if tip.size() > 1 else ""
			tip_line2 = str(tip[2]) if tip.size() > 2 else ""
		else:
			tip_line = "每次 %d 隻 × %d 金（共 %d）· 收入 +%d" % [GameData.monster_count(cid), GameData.monster_unit_cost(cid), GameData.monster_total_cost(cid), int(def.get("income_gain", 0))]
			tip_line2 = "賞金 %d · 漏怪 −%d · 升級 %d 金" % [int(def.get("bounty", 0)), int(def.get("leak_damage", 0)), GameData.monster_upgrade_cost(cid, 2)]
		_text(_fit_text(tip_line, 338.0, 11), irect.position.x + 108, irect.position.y + 118, 11, GameData.COL_MUTED)
		_text(_fit_text(tip_line2, 338.0, 11), irect.position.x + 108, irect.position.y + 138, 11, GameData.COL_MUTED)


# ---------------------------------------------------------------------------
# 收藏卡牌詳情（局外卡片庫彈出視窗）
# ---------------------------------------------------------------------------
func _card_detail_kind(card_id: String) -> String:
	return "tower" if GameData.TOWERS.has(card_id) else "monster"


func _card_detail_accent(card_id: String) -> Color:
	if GameData.TOWERS.has(card_id):
		return Color("#4c8fd6")
	return GameData.tier_color(GameData.monster_tier(card_id))


func _card_detail_badge(card_id: String) -> String:
	if GameData.TOWERS.has(card_id):
		return "防禦塔"
	return "%s階怪獸" % GameData.tier_name(GameData.monster_tier(card_id))


func _card_detail_subtitle(card_id: String) -> String:
	if GameData.TOWERS.has(card_id):
		var td: Dictionary = GameData.TOWERS[card_id]
		var tag: String = "支援塔"
		if GameData.is_anti_air(card_id):
			tag = "可對空"
		elif float(td.get("damage", 0.0)) > 0.0 or bool(td.get("ground_only", false)):
			tag = "只打地面"
		return "局內 Lv1 造塔 %d 金 · %s" % [int(td["cost"]), tag]
	var cnt: int = GameData.monster_count(card_id)
	var unit: int = GameData.monster_unit_cost(card_id)
	var total: int = GameData.monster_total_cost(card_id)
	var md: Dictionary = GameData.MONSTERS[card_id]
	var income: int = int(md.get("income_gain", 0))
	if cnt > 1:
		return "局內 Lv1 放怪 %d 隻 × %d 金（共 %d 金）· 收入 +%d" % [cnt, unit, total, income]
	return "局內 Lv1 放怪 %d 金 · 收入 +%d" % [total, income]


func _card_detail_stat_tiles(card_id: String) -> Array:
	var out: Array = []
	if GameData.TOWERS.has(card_id):
		var td: Dictionary = GameData.TOWERS[card_id]
		var dmg: float = float(td.get("damage", 0.0))
		var iv: float = float(td.get("interval", 0.0))
		var rng: float = float(td.get("range", 0.0))
		var aa: String = "可對空"
		if not GameData.is_anti_air(card_id):
			aa = "只打地面" if dmg > 0.0 or bool(td.get("ground_only", false)) else "支援塔"
		out.append({"label": "局內1級造塔", "value": "%d 金" % int(td["cost"]), "color": GameData.COL_GOLD, "hot": true})
		out.append({"label": "生命", "value": _fmt_num(float(td["hp"])), "color": GameData.COL_TEXT})
		out.append({"label": "傷害", "value": ("%s ／擊" % _fmt_num(dmg)) if dmg > 0.0 else "—", "color": GameData.COL_TEXT})
		out.append({"label": "攻擊間隔", "value": ("%s 秒" % _fmt_num(iv)) if iv > 0.0 else "—", "color": GameData.COL_TEXT})
		out.append({"label": "射程", "value": ("%s 格" % _fmt_num(rng)) if rng > 0.0 else "—", "color": GameData.COL_TEXT})
		out.append({"label": "對空", "value": aa, "color": Color("#7dd3fc") if aa == "可對空" else GameData.COL_MUTED})
	else:
		var md: Dictionary = GameData.MONSTERS[card_id]
		out.append({"label": "局內1級放怪", "value": "%d 金" % GameData.monster_total_cost(card_id), "color": GameData.COL_GOLD, "hot": true})
		out.append({"label": "生命", "value": _fmt_num(float(md["hp"])), "color": GameData.COL_TEXT})
		out.append({"label": "護甲", "value": _fmt_num(float(md["armor"])), "color": GameData.COL_TEXT})
		out.append({"label": "移速", "value": "%s 格／s" % _fmt_num(float(md["speed"])), "color": GameData.COL_TEXT})
		out.append({"label": "擊殺賞金", "value": "%d 金" % int(md["bounty"]), "color": GameData.COL_GOLD})
		out.append({"label": "漏怪傷害", "value": "−%d" % int(md["leak_damage"]), "color": GameData.COL_WARN})
	return out


func _card_detail_trait_lines(card_id: String) -> Array:
	var out: Array = []
	if GameData.TOWERS.has(card_id):
		var tip: Array = GameData.tower_tip(card_id, meta.get_stars(card_id))
		if tip.size() > 3 and str(tip[3]) != "":
			out.append(str(tip[3]))
		if out.is_empty():
			out.append("單體攻擊")
	else:
		var md: Dictionary = GameData.MONSTERS[card_id]
		for trait_id in (md.get("traits", []) as Array):
			var tid: String = str(trait_id)
			if GameData.TRAIT_TEXT.has(tid):
				out.append(str(GameData.TRAIT_TEXT[tid]))
		if out.is_empty():
			out.append("冇特殊特性：普通行路怪，靠數量同速度")
	return out


func _card_detail_desc(card_id: String) -> String:
	if GameData.TOWERS.has(card_id):
		return str(GameData.TOWERS[card_id].get("desc", ""))
	return str(GameData.MONSTERS[card_id].get("desc", ""))


func _draw_ellipse(center: Vector2, rx: float, ry: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(28):
		var a: float = TAU * float(i) / 28.0
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, color)


func _draw_section_title(label: String, x: float, baseline_y: float, accent: Color, line_end_x: float) -> void:
	draw_rect(Rect2(x, baseline_y - 11.0, 4.0, 13.0), accent)
	_text(label, x + 10.0, baseline_y, 13, GameData.COL_GOLD)
	var lx: float = x + 10.0 + _text_w(label, 13) + 10.0
	if line_end_x > lx + 4.0:
		draw_rect(Rect2(lx, baseline_y - 5.0, line_end_x - lx, 1.0), Color(accent, 0.22))


func _draw_card_detail() -> void:
	var card_id: String = collection_selected
	if card_id == "" or (not GameData.TOWERS.has(card_id) and not GameData.MONSTERS.has(card_id)):
		return
	var modal: Rect2 = _collection_detail_rect()
	var kind: String = _card_detail_kind(card_id)
	var def: Dictionary = GameData.TOWERS[card_id] if kind == "tower" else GameData.MONSTERS[card_id]
	var accent: Color = _card_detail_accent(card_id)
	var art_col: Color = def.get("color", accent)
	var stars: int = meta.get_stars(card_id)
	var copies: int = meta.get_copies(card_id)
	var next_cost: int = meta.next_star_cost(card_id)
	var mx: float = modal.position.x
	var my: float = modal.position.y
	var mw: float = modal.size.x
	var inner_x: float = mx + 20.0
	var inner_w: float = mw - 40.0

	# 背景變暗 + 視窗外框光暈／陰影
	draw_rect(Rect2(0, 0, float(GameData.CANVAS_W), float(GameData.CANVAS_H)), Color(0.015, 0.025, 0.06, 0.8))
	draw_rect(modal.grow(14.0), Color(0.0, 0.0, 0.0, 0.22))
	draw_rect(modal.grow(8.0), Color(accent, 0.07))
	draw_rect(modal.grow(4.0), Color(accent, 0.13))
	_panel(modal, GameData.COL_PANEL, accent.darkened(0.05), 1.8)
	draw_rect(Rect2(mx, my, mw, 4.0), accent)
	draw_rect(Rect2(mx + 2.0, my + 4.0, mw - 4.0, 50.0), Color(accent, 0.075))
	draw_rect(Rect2(mx + 2.0, my + 54.0, mw - 4.0, 1.0), Color(accent, 0.38))
	# 四角裝飾線
	var mark_c: Color = Color(accent, 0.65)
	var ml: float = 10.0
	draw_line(Vector2(mx + 1.5, my + 1.5), Vector2(mx + 1.5 + ml, my + 1.5), mark_c, 2.0)
	draw_line(Vector2(mx + 1.5, my + 1.5), Vector2(mx + 1.5, my + 1.5 + ml), mark_c, 2.0)
	draw_line(Vector2(mx + mw - 1.5, my + modal.size.y - 1.5), Vector2(mx + mw - 1.5 - ml, my + modal.size.y - 1.5), mark_c, 2.0)
	draw_line(Vector2(mx + mw - 1.5, my + modal.size.y - 1.5), Vector2(mx + mw - 1.5, my + modal.size.y - 1.5 - ml), mark_c, 2.0)

	# 標題列：類型徽章、名稱、星級、副標題、關閉
	var badge_txt: String = _card_detail_badge(card_id)
	var badge_w: float = maxf(50.0, _text_w(badge_txt, 10) + 14.0)
	var badge := Rect2(inner_x, my + 11.0, badge_w, 18.0)
	draw_rect(badge, Color(accent, 0.2))
	draw_rect(badge, Color(accent, 0.75), false, 1.0)
	_text_center_in(badge_txt, badge, badge.position.y + 12.5, 10, accent.lightened(0.42))
	var name_x: float = inner_x + badge_w + 9.0
	var name_max_w: float = (mx + mw - 44.0 - float(GameData.MAX_STARS) * 16.0 - 6.0) - name_x
	_text(_fit_text(str(def["name"]), name_max_w, 21), name_x, my + 30.0, 21, GameData.COL_TEXT)
	for i in range(GameData.MAX_STARS):
		var on: bool = i < stars
		var sx: float = mx + mw - 44.0 - float(GameData.MAX_STARS - i) * 16.0
		_text("★", sx, my + 30.0, 14, GameData.COL_GOLD if on else Color("#33415d"))
	_text(_fit_text(_card_detail_subtitle(card_id), inner_w - 4.0, 11), inner_x, my + 46.0, 11, accent.lightened(0.3))
	_button(_card_detail_close_rect(), "×", Color("#3a4358"), true, 16)

	# 上方置中視覺圖：舞台、格紋、聚光、地板、icon
	var art := Rect2(inner_x, my + 60.0, inner_w, 150.0)
	draw_rect(art, Color("#080f1d"))
	draw_rect(Rect2(art.position.x, art.position.y, art.size.x, art.size.y * 0.58), Color(art_col, 0.075))
	var grid_c: Color = Color(accent, 0.055)
	var gx: float = art.position.x + 20.0
	while gx < art.end.x:
		draw_line(Vector2(gx, art.position.y + 1.0), Vector2(gx, art.end.y - 1.0), grid_c, 1.0)
		gx += 20.0
	var gy: float = art.position.y + 18.0
	while gy < art.end.y:
		draw_line(Vector2(art.position.x + 1.0, gy), Vector2(art.end.x - 1.0, gy), grid_c, 1.0)
		gy += 18.0
	draw_rect(art, Color(accent, 0.42), false, 1.1)
	var bl: float = 11.0
	var bc: Color = Color(accent, 0.9)
	draw_line(art.position, art.position + Vector2(bl, 0.0), bc, 2.0)
	draw_line(art.position, art.position + Vector2(0.0, bl), bc, 2.0)
	draw_line(Vector2(art.end.x, art.position.y), Vector2(art.end.x - bl, art.position.y), bc, 2.0)
	draw_line(Vector2(art.end.x, art.position.y), Vector2(art.end.x, art.position.y + bl), bc, 2.0)
	draw_line(Vector2(art.position.x, art.end.y), Vector2(art.position.x + bl, art.end.y), bc, 2.0)
	draw_line(Vector2(art.position.x, art.end.y), Vector2(art.position.x, art.end.y - bl), bc, 2.0)
	draw_line(art.end, art.end - Vector2(bl, 0.0), bc, 2.0)
	draw_line(art.end, art.end - Vector2(0.0, bl), bc, 2.0)
	var cx: float = art.position.x + art.size.x * 0.5
	var cy: float = art.position.y + 68.0
	for i in range(16):
		var ang: float = TAU * float(i) / 16.0 + anim_time * 0.1
		var dir := Vector2(cos(ang), sin(ang))
		draw_line(Vector2(cx, cy) + dir * 34.0, Vector2(cx, cy) + dir * 94.0, Color(art_col, 0.06), 2.0)
	draw_circle(Vector2(cx, cy), 74.0, Color(art_col, 0.045))
	draw_circle(Vector2(cx, cy), 53.0, Color(art_col, 0.065))
	draw_circle(Vector2(cx, cy), 34.0, Color(art_col, 0.085))
	draw_arc(Vector2(cx, cy), 62.0, 0.0, TAU, 48, Color(accent, 0.12), 1.0)
	var floor_y: float = art.position.y + 134.0
	_draw_ellipse(Vector2(cx, floor_y), 80.0, 12.0, Color(0.0, 0.0, 0.0, 0.45))
	_draw_ellipse(Vector2(cx, floor_y), 62.0, 8.0, Color(art_col, 0.14))
	if kind == "tower":
		battle_view.draw_icon(self, Rect2(cx - 66.0, art.position.y - 7.0, 132.0, 158.0), "tower", card_id, maxi(1, stars), accent.lightened(0.25), anim_time)
	else:
		var bob: float = sin(anim_time * 2.0) * 2.2
		battle_view.draw_icon(self, Rect2(cx - 63.0, art.position.y + 9.0 + bob, 126.0, 126.0), "monster", card_id, maxi(1, stars), accent.lightened(0.25), anim_time)

	# 屬性：2 行 × 3 格（首格突出顯示局內 Lv1 造塔／放怪金額）
	_draw_section_title("屬性", inner_x, my + 228.0, accent, mx + mw - 20.0)
	var tiles: Array = _card_detail_stat_tiles(card_id)
	var tile_w: float = (inner_w - 16.0) / 3.0
	for k in range(tiles.size()):
		var tcol: int = k % 3
		var trow: int = int(k / 3)
		var tr := Rect2(inner_x + float(tcol) * (tile_w + 8.0), my + 236.0 + float(trow) * 46.0, tile_w, 38.0)
		var tile: Dictionary = tiles[k]
		var hot: bool = bool(tile.get("hot", false))
		if hot:
			draw_rect(tr, Color("#0e1729").lerp(accent, 0.16))
			draw_rect(Rect2(tr.position.x, tr.position.y, 3.0, tr.size.y), Color("#f0c45a"))
			draw_rect(tr, Color(accent, 0.62), false, 1.0)
		else:
			draw_rect(tr, Color("#0d1626"))
			draw_rect(Rect2(tr.position.x, tr.position.y, tr.size.x, 1.0), Color(accent, 0.16))
			draw_rect(tr, Color(accent, 0.2), false, 1.0)
		_text(str(tile["label"]), tr.position.x + 10.0, tr.position.y + 13.5, 9, Color("#93a4c4") if not hot else accent.lightened(0.45))
		_text(_fit_text(str(tile["value"]), tile_w - 18.0, 14), tr.position.x + 10.0, tr.position.y + 30.0, 14, tile.get("color", GameData.COL_TEXT))

	# 特性：被動機制 + 描述
	_draw_section_title("特性", inner_x, my + 340.0, accent, mx + mw - 20.0)
	var line_y: float = my + 356.0
	for line in _card_detail_trait_lines(card_id):
		draw_rect(Rect2(inner_x + 1.0, line_y - 7.0, 5.0, 5.0), accent)
		_text(_fit_text(str(line), inner_w - 14.0, 12), inner_x + 13.0, line_y, 12, Color("#d7e0f2"))
		line_y += 15.0
	var desc: String = _card_detail_desc(card_id)
	if desc != "":
		var desc_lines: Array = _wrap_text(desc, inner_w - 4.0, 11)
		if desc_lines.size() > 2:
			desc_lines = desc_lines.slice(0, 2)
			desc_lines[1] = _fit_text(str(desc_lines[1]) + "…", inner_w - 4.0, 11)
		for dl in desc_lines:
			_text(_fit_text(str(dl), inner_w - 4.0, 11), inner_x, line_y + 1.5, 11, Color("#8fa0bf"))
			line_y += 13.0

	# 近底部：星級軌、複製進度、升星掣
	draw_rect(Rect2(inner_x, my + 414.0, inner_w, 1.0), Color(accent, 0.24))
	_draw_section_title("卡片進度與升星", inner_x, my + 432.0, accent, mx + mw - 20.0)
	var seg_c2: int = GameData.star_copy_cost(card_id, 2)
	var seg_c3: int = GameData.star_copy_cost(card_id, 3)
	var node_xs: Array = [inner_x + 66.0, inner_x + inner_w * 0.5, inner_x + inner_w - 66.0]
	var node_y: float = my + 454.0
	draw_line(Vector2(float(node_xs[0]), node_y), Vector2(float(node_xs[1]), node_y), GameData.COL_GOLD if stars >= 2 else Color("#2c3b5e"), 3.0)
	draw_line(Vector2(float(node_xs[1]), node_y), Vector2(float(node_xs[2]), node_y), GameData.COL_GOLD if stars >= 3 else Color("#2c3b5e"), 3.0)
	var node_labels: Array = ["1★ 起始", "2★ 需 %d 複製" % seg_c2, "3★ 需 %d 複製" % seg_c3]
	for i in range(3):
		var nx: float = float(node_xs[i])
		var achieved: bool = stars >= i + 1
		var is_next: bool = stars == i
		draw_circle(Vector2(nx, node_y), 14.0, Color("#5c461c") if achieved else Color("#0e182c"))
		draw_arc(Vector2(nx, node_y), 14.0, 0.0, TAU, 28, GameData.COL_GOLD if achieved else (accent if is_next else Color("#2c3b5e")), 2.2)
		_text_center("★", nx, node_y + 5.0, 13, GameData.COL_GOLD if achieved else (accent.lightened(0.2) if is_next else Color("#4a5a78")))
		_text_center(str(node_labels[i]), nx, node_y + 23.0, 10, GameData.COL_GOLD if achieved else (GameData.COL_TEXT if is_next else GameData.COL_MUTED))

	var pct: float = 1.0 if next_cost < 0 else clampf(float(copies) / float(maxi(1, next_cost)), 0.0, 1.0)
	var prog_txt: String = ""
	var prog_col: Color = GameData.COL_TEXT
	if next_cost < 0:
		prog_txt = "已滿星 3★（最高）"
		prog_col = GameData.COL_GOLD
	elif copies >= next_cost:
		prog_txt = "複製 %d／%d 張 · 可以升星！" % [copies, next_cost]
		prog_col = GameData.COL_GOOD
	else:
		prog_txt = "複製 %d／%d 張（仲差 %d）" % [copies, next_cost, next_cost - copies]
	_text("卡片複製進度", inner_x, my + 500.0, 10, GameData.COL_MUTED)
	_text_right(prog_txt, inner_x + inner_w, my + 500.0, 10, prog_col)
	var bar := Rect2(inner_x, my + 505.0, inner_w, 11.0)
	draw_rect(bar, Color("#0b1324"))
	if pct > 0.0:
		var fill_w: float = maxf(4.0, bar.size.x * pct)
		var fill_col: Color = GameData.COL_GOLD if copies >= next_cost or next_cost < 0 else accent
		draw_rect(Rect2(bar.position, Vector2(fill_w, bar.size.y)), fill_col.darkened(0.08))
		draw_rect(Rect2(bar.position, Vector2(fill_w, 3.0)), Color(1, 1, 1, 0.16))
	draw_rect(bar, Color(accent, 0.55), false, 1.0)
	var eff: String = "升星加成：%s ×1.15／×1.30 · 3★ 解鎖局內 Lv4" % ("傷害與生命" if kind == "tower" else "生命")
	_text(_fit_text(eff, inner_w, 10), inner_x, my + 534.0, 10, Color("#9fb0cc"))
	var can_up: bool = meta.can_star_up(card_id)
	var up_label: String = "複製不足（仲差 %d 張）" % (maxi(0, next_cost) - copies)
	if next_cost < 0:
		up_label = "已滿星（最高 3★）"
	elif can_up:
		up_label = "升星到 %d★（消耗 %d 複製）" % [stars + 1, next_cost]
	_button(_card_detail_star_rect(), up_label, Color("#8a6a25"), can_up, 14)
	var hint: String = "←／→ 切換卡牌 · U 升星 · Esc 閂埋　｜　複製由寶箱抽到（每次對戰送 1 箱）"
	_text_center(_fit_text(hint, inner_w, 10), mx + mw * 0.5, my + 595.0, 10, GameData.COL_MUTED)


# ---------------------------------------------------------------------------
# Overlays
# ---------------------------------------------------------------------------
func _draw_help_overlay() -> void:
	draw_rect(Rect2(0, 0, 1600, 900), Color(0.02, 0.03, 0.07, 0.72))
	var rect := Rect2(380, 36, 840, 828)
	_panel(rect, GameData.COL_PANEL, GameData.COL_BORDER, 2.0)
	_text_center_at("玩法說明", 800, 82, 28, GameData.COL_TEXT)
	var y: float = 112.0
	for para in HELP_TEXTS:
		var lines: Array = _wrap_text(str(para), 780.0, 13)
		for ln in lines:
			_text(str(ln), 410, y, 13, Color("#cfd8ea"))
			y += 19.0
		y += 5.0
	_button(_help_close_rect(), "閂埋（Esc）", Color("#2d4a7a"), true, 15)


func _draw_pause_overlay() -> void:
	draw_rect(Rect2(0, 0, 1600, 900), Color(0.02, 0.03, 0.07, 0.65))
	var rect := Rect2(560, 220, 480, 420)
	_panel(rect, GameData.COL_PANEL, GameData.COL_BORDER, 2.0)
	_text_center_at("暫停", 800, 290, 32, GameData.COL_TEXT)
	_button(_pause_resume_rect(), "繼續（Space／Esc）", Color("#2d4a7a"), true, 16)
	_button(_pause_help_rect(), "玩法說明（H）", Color("#2d4a7a"), true, 16)
	_button(_pause_restart_rect(), "重新開始", Color("#2f7d4f"), true, 16)
	_button(_pause_menu_rect(), "返主選單", Color("#5a2f3a"), true, 16)


func _draw_result_overlay() -> void:
	draw_rect(Rect2(0, 0, 1600, 900), Color(0.02, 0.03, 0.07, 0.7))
	var rect := Rect2(440, 170, 720, 540)
	_panel(rect, GameData.COL_PANEL, GameData.COL_BORDER, 2.0)
	var tcol: Color = GameData.COL_GOLD if last_result_won else GameData.COL_TEXT
	if not last_result_won and not last_result_draw:
		tcol = GameData.COL_BAD
	_text_center_at(last_result_title, 800, 228, 34, tcol)
	var sub: String = ""
	match last_result_reason:
		"time":
			sub = "時間到（15:00）· 按剩餘生命排名"
		"lastStanding":
			sub = "最後生還者勝出"
		"allEliminated":
			sub = "全部淘汰"
		_:
			sub = "你已被淘汰 · 可以留低觀戰"
	_text_center_at(sub, 800, 260, 14, GameData.COL_MUTED)
	# 排名表
	var head_y: float = 296.0
	_text_center_at("名次", 482, head_y, 12, GameData.COL_MUTED)
	_text("營", 548, head_y, 12, GameData.COL_MUTED)
	_text_right("剩餘生命", 800, head_y, 12, GameData.COL_MUTED)
	_text_right("擊殺賞金", 920, head_y, 12, GameData.COL_MUTED)
	_text_right("淘汰時間", 1120, head_y, 12, GameData.COL_MUTED)
	var human_id: String = _human_id()
	var human_row: Dictionary = {}
	for i in range(4):
		var row_rect := Rect2(460, 306.0 + float(i) * 38.0, 680.0, 34.0)
		if i < last_result_rows.size():
			var e: Dictionary = last_result_rows[i]
			var pid: String = str(e.get("player", ""))
			var is_me: bool = pid == human_id
			if is_me:
				human_row = e
			var fill: Color = GameData.COL_PANEL_LIGHT if i % 2 == 0 else Color("#111a2c")
			if is_me:
				fill = GameData.faction_color(human_id).darkened(0.62)
			draw_rect(row_rect, fill)
			if is_me:
				draw_rect(row_rect, GameData.faction_color(human_id).darkened(0.2), false, 1.2)
			var ty: float = row_rect.position.y + 23.0
			var rk: int = int(e.get("rank", i + 1))
			_text_center_at("%d" % rk, 482, ty, 15, GameData.COL_GOLD if rk == 1 else GameData.COL_TEXT)
			var fname: String = "%s（你）" % GameData.faction_name(pid) if is_me else GameData.faction_name(pid)
			_text(_fit_text(fname, 190.0, 14), 548, ty, 14, GameData.faction_color(pid).lightened(0.15))
			var hp_val: int = int(e.get("hp", 0))
			_text_right("%d" % hp_val, 800, ty, 14, GameData.COL_TEXT if bool(e.get("alive", false)) else GameData.COL_MUTED)
			var kb: int = int(e.get("killed_bounty", 0))
			_text_right("+%d" % kb, 920, ty, 14, GameData.COL_GOLD if kb > 0 else GameData.COL_MUTED)
			if bool(e.get("alive", false)):
				_text_right("存活", 1120, ty, 13, GameData.COL_GOOD)
			else:
				_text_right(_fmt_time(float(e.get("eliminated_at", 0.0))), 1120, ty, 13, GameData.COL_MUTED)
		else:
			_text_center_at("-", 482, row_rect.position.y + 23.0, 14, GameData.COL_MUTED)
	if not human_row.is_empty():
		_text_center_at("你：第 %d 名 · 剩餘生命 %d · 擊殺賞金 +%d" % [int(human_row.get("rank", last_result_rank)), int(human_row.get("hp", 0)), int(human_row.get("killed_bounty", 0))], 800, 492, 15, GameData.COL_TEXT)
	if last_result_chest > 0:
		_text_center_at("寶箱 +%d（去「卡牌收藏」開箱）" % last_result_chest, 800, 520, 16, GameData.COL_GOLD)
	else:
		_text_center_at("今場寶箱已經發放", 800, 520, 14, GameData.COL_MUTED)
	if _result_watch_available():
		_text_center_at("你已被淘汰，可以留低觀戰到最後。", 800, 548, 13, GameData.COL_MUTED)
	elif sim != null and sim.state.winner != null and str(sim.state.winner) != "":
		_text_center_at("勝出：%s 營" % GameData.faction_name(str(sim.state.winner)), 800, 548, 14, GameData.COL_MUTED)
	_button(_result_rematch_rect(), "再嚟一場", Color("#2f7d4f"), true, 17)
	if _result_watch_available():
		_button(_result_watch_rect(), "觀戰", Color("#2d4a7a"), true, 17)
	_button(_result_menu_rect(), "主選單", Color("#5a2f3a"), true, 17)
