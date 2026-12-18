extends Control
## 《Lane Tower Wars》v0.3（line-td 玩法）：四營環形攻防。
## 流程：主選單 → 揀選牌組 → 對戰（可切換睇 4 條賽道）→ 結算／觀戰 → 卡牌收藏開箱升星。
## 純 UI：規則全部經 Simulation.apply_action 同 Simulation.step；設定／存檔經 GameMeta。

const SfxScript := preload("res://scripts/sfx.gd")
const BattleViewScript := preload("res://scripts/battle_view.gd")

const VERSION := "v0.3.0"

const SCREEN_MENU := 0
const SCREEN_DECK := 1
const SCREEN_BATTLE := 2
const SCREEN_COLLECTION := 3

const HUMAN_INDEX := 0
const MAX_LOG_LINES := 7

const HELP_TEXTS := [
	"目標：四營環形對戰。守住自己條紅色賽道（生命 60）；派怪去打順時針下一個仲生存嘅對手。最後生還就贏。",
	"金幣同收入：每 20 秒結算收入（基本 12＋你派怪累積嘅收入＋金庫塔加成）；擊殺怪獸有賞金。",
	"起塔（Q–Y）：撳 Q–Y 揀牌組入面 6 張塔卡，再喺自己賽道空格左鍵起塔。塔會佔住格仔，令怪要繞路——路徑越長，你越多時間打。",
	"升級／賣塔：左鍵揀自己座塔。U 升級（Lv2、Lv3；3★ 卡解鎖 Lv4），X 賣塔（只可以賣未升級嘅塔，退一半金）。",
	"派怪（1–6）：派對應怪獸去打順時針下一個對手，同時永久增加每 20 秒收入。怪漏入對方基地會扣對方生命；怪獸卡中央「＋」可以用金幣升局內等級。",
	"怪獸特性：隱形（要哨塔反隱）、破城（拆路徑旁嘅塔）、護盾、治療、自爆、狂戰、光環、分裂、免疫減速。",
	"其他按鍵：F3 路徑熱圖、G 格線、Space／Esc 暫停、H 說明、M 靜音、右鍵取消選取；撳頂部頭像或者小地圖切換睇四條賽道。",
	"卡牌收藏：每場完結送寶箱 ×1。去「卡牌收藏」開箱儲複製數，夠數就可以升星（2★ 要 10 張、3★ 要 20 張）；每星數值 ×1.15／×1.3，並解鎖更高局內等級。",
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
var _sell_pending: Dictionary = {}
var _shot_seq: int = 1

# 牌組畫面
var deck_towers: Array = []
var deck_monsters: Array = []

# 收藏畫面
var collection_reveal: Array = []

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
	_sell_pending = {}
	_shot_seq = 1
	effects.clear()
	particles.clear()
	floaters.clear()
	log_lines.clear()
	toast_text = ""
	toast_timer = 0.0
	tutorial_step = 0
	tutorial_active = not meta.tutorial_seen
	_add_log("守住自己條紅線，派怪去打其他三營。最後生還就贏！", GameData.COL_TEXT)
	_add_log("Q–Y 起塔 · 1–6 派怪 · F3 熱圖 · Space 暫停", GameData.COL_MUTED)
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


func _player_rank(human) -> int:
	if sim == null or human == null:
		return 4
	var total: int = sim.state.players.size()
	if not human.alive:
		var alive_count: int = 0
		for p in sim.state.players:
			if p != null and p.alive:
				alive_count += 1
		return clampi(alive_count + 1, 1, total)
	var better: int = 0
	for p in sim.state.players:
		if p == null or p.id == human.id or not p.alive:
			continue
		if p.hp > human.hp + 0.0001:
			better += 1
		elif absf(p.hp - human.hp) <= 0.0001 and p.income > human.income:
			better += 1
		elif absf(p.hp - human.hp) <= 0.0001 and p.income == human.income and p.index < human.index:
			better += 1
	return 1 + better


func _show_result(ended: bool) -> void:
	if sim == null:
		return
	var human = _human()
	var winner = sim.state.winner
	var won: bool = ended and winner != null and str(winner) == _human_id()
	var draw_game: bool = ended and (winner == null or str(winner) == "")
	var title: String = "你被淘汰"
	if won:
		title = "你嬴咗！"
	elif draw_game:
		title = "平局"
	elif ended:
		title = "對戰結束"
	elif human != null and human.alive:
		title = "對戰結束"
	var rank: int = _player_rank(human)
	if won:
		rank = 1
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
	_human_action({"kind": "summon", "monster_type": monster_type})


func _upgrade_monster(monster_type: String) -> void:
	if not _can_act_human():
		_toast("你已被淘汰，得個睇字", GameData.COL_MUTED)
		return
	_human_action({"kind": "upgradeMonster", "monster_type": monster_type})


func _set_active_lane(index: int) -> void:
	if index < 0 or index > 3:
		return
	active_lane = index
	selected_tower_id = -1
	hover_cell = _cell_at(hover_pos)
	sfx.play("click")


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
			"leak":
				_ev_leak(ev)
			"kill":
				_ev_kill(ev)
			"shot":
				_ev_shot(ev)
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
	var team: Color = GameData.faction_color(pid)
	var pos: Vector2 = _portal_pos()
	_add_ring(lane, pos, team, 26.0, 0.45, 2.4)
	_add_particles(lane, pos, team.lightened(0.15), 7, 60.0)
	if pid == _human_id():
		sfx.play("send")
		_add_log("你派咗 %s 去打 %s 營" % [mname, GameData.faction_name(victim)], team.lightened(0.25))
	elif victim == _human_id():
		sfx.play("enemy_leak")
		_add_log("%s 派咗 %s 嚟打你！" % [GameData.faction_name(pid), mname], GameData.COL_WARN)
	elif lane == active_lane:
		_add_log("%s → %s：%s" % [GameData.faction_name(pid), GameData.faction_name(victim), mname], GameData.COL_MUTED)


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
		_add_log("收入結算：+%d 金" % amount, GameData.COL_GOLD)
	else:
		_add_particles(lane, pos, GameData.COL_GOLD, 5, 50.0)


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
	if w == null or str(w) == "":
		_add_log("對戰結束：平局", GameData.COL_TEXT)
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
	queue_redraw()


# ---------------------------------------------------------------------------
# 輸入
# ---------------------------------------------------------------------------
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		hover_pos = event.position
		hover_cell = _cell_at(hover_pos)
		return
	if event is InputEventMouseButton:
		hover_pos = event.position
		hover_cell = _cell_at(hover_pos)
		if not event.pressed:
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			_on_click(hover_pos)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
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
	if pos.x < float(GameData.LANE_X) or pos.x >= float(GameData.LANE_X + GameData.LANE_W):
		return Vector3i(-1, -1, -1)
	if pos.y < float(GameData.LANE_Y) or pos.y >= float(GameData.LANE_Y + GameData.LANE_H):
		return Vector3i(-1, -1, -1)
	var col: int = int((pos.x - float(GameData.LANE_X)) / float(GameData.TILE))
	var row: int = int((pos.y - float(GameData.LANE_Y)) / float(GameData.TILE))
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
	if _collection_open_rect().has_point(pos):
		_open_chest()
		return
	for i in range(GameData.ALL_CARD_IDS.size()):
		if _collection_star_rect(i).has_point(pos):
			_try_star_up(str(GameData.ALL_CARD_IDS[i]))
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
		if battle_view.minimap_cell_rect(mr, i).has_point(pos):
			_set_active_lane(i)
			return
	if _lane_rect().has_point(pos):
		var col: int = int((pos.x - float(GameData.LANE_X)) / float(GameData.TILE))
		var row: int = int((pos.y - float(GameData.LANE_Y)) / float(GameData.TILE))
		if col < 0 or col >= GameData.COLS or row < 0 or row >= GameData.ROWS:
			return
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
	return Rect2(GameData.LANE_X, GameData.LANE_Y, GameData.LANE_W, GameData.LANE_H)


func _menu_play_rect() -> Rect2:
	return Rect2(640, 400, 320, 62)


func _menu_collection_rect() -> Rect2:
	return Rect2(640, 474, 320, 52)


func _menu_help_rect() -> Rect2:
	return Rect2(640, 538, 320, 52)


func _menu_mute_rect() -> Rect2:
	return Rect2(640, 602, 320, 52)


func _deck_tower_rect(i: int) -> Rect2:
	return Rect2(50.0 + float(i % 4) * 122.0, 158.0 + float(i / 4) * 160.0, 112.0, 150.0)


func _deck_monster_rect(i: int) -> Rect2:
	return Rect2(1072.0 + float(i % 4) * 122.0, 158.0 + float(i / 4) * 160.0, 112.0, 150.0)


func _deck_chosen_tower_rect(i: int) -> Rect2:
	return Rect2(556.0, 206.0 + float(i) * 35.0, 238.0, 30.0)


func _deck_chosen_monster_rect(i: int) -> Rect2:
	return Rect2(806.0, 206.0 + float(i) * 35.0, 238.0, 30.0)


func _deck_confirm_rect() -> Rect2:
	return Rect2(690, 722, 230, 48)


func _deck_back_rect() -> Rect2:
	return Rect2(540, 722, 130, 48)


func _faction_rect(i: int) -> Rect2:
	return Rect2(10.0 + float(i) * 148.0, 6.0, 142.0, 44.0)


func _tower_card_rect(i: int) -> Rect2:
	return Rect2(800.0 + float(i) * 58.0, 746.0, 54.0, 140.0)


func _monster_card_rect(i: int) -> Rect2:
	return Rect2(1157.0 + float(i) * 71.0, 746.0, 68.0, 140.0)


func _monster_plus_rect(i: int) -> Rect2:
	var r: Rect2 = _monster_card_rect(i)
	return Rect2(r.position.x + 36.0, r.position.y + 106.0, 28.0, 24.0)


func _upgrade_rect() -> Rect2:
	return Rect2(590, 796, 188, 24)


func _sell_rect() -> Rect2:
	return Rect2(590, 824, 92, 24)


func _help_btn_rect() -> Rect2:
	return Rect2(590, 856, 60, 26)


func _mute_btn_rect() -> Rect2:
	return Rect2(654, 856, 60, 26)


func _restart_btn_rect() -> Rect2:
	return Rect2(718, 856, 60, 26)


func _minimap_rect() -> Rect2:
	return Rect2(336, 758, 234, 130)


func _tutorial_banner_rect() -> Rect2:
	return Rect2(488, 66, 624, 70)


func _tutorial_next_rect() -> Rect2:
	return Rect2(916, 85, 92, 32)


func _tutorial_skip_rect() -> Rect2:
	return Rect2(1014, 85, 86, 32)


func _help_close_rect() -> Rect2:
	return Rect2(700, 772, 200, 46)


func _pause_resume_rect() -> Rect2:
	return Rect2(660, 330, 280, 50)


func _pause_help_rect() -> Rect2:
	return Rect2(660, 392, 280, 50)


func _pause_restart_rect() -> Rect2:
	return Rect2(660, 454, 280, 50)


func _pause_menu_rect() -> Rect2:
	return Rect2(660, 516, 280, 50)


func _result_rematch_rect() -> Rect2:
	return Rect2(530, 548, 170, 48)


func _result_watch_rect() -> Rect2:
	return Rect2(715, 548, 170, 48)


func _result_menu_rect() -> Rect2:
	return Rect2(900, 548, 170, 48)


func _collection_open_rect() -> Rect2:
	return Rect2(420, 14, 190, 44)


func _collection_back_rect() -> Rect2:
	return Rect2(1430, 14, 130, 44)


func _collection_card_rect(i: int) -> Rect2:
	return Rect2(71.0 + float(i % 8) * 184.0, 90.0 + float(i / 8) * 194.0, 170.0, 180.0)


func _collection_star_rect(i: int) -> Rect2:
	var r: Rect2 = _collection_card_rect(i)
	return Rect2(r.position.x + 16.0, r.position.y + 146.0, 138.0, 26.0)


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
	_text_center_at("四營環形攻防 · 起塔守線 · 派怪破城", 800, 224, 20, GameData.COL_MUTED)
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
	_panel(rect, fill, team if selected else GameData.COL_BORDER, 2.4 if selected else 1.2)
	if selected:
		draw_rect(Rect2(rect.position.x + 2, rect.position.y + 2, rect.size.x - 4, 4), team)
	battle_view.draw_icon(self, Rect2(rect.position.x + 14, rect.position.y + 14, rect.size.x - 28, 64), kind, card_id, level, team, anim_time)
	var cx: float = rect.position.x + rect.size.x * 0.5
	if kind == "tower":
		var def: Dictionary = GameData.TOWERS[card_id]
		_text_center(_fit_text(str(def["name"]), rect.size.x - 12, 14), cx, rect.position.y + 98, 14, GameData.COL_TEXT)
		_text_center(GameData.stars_text(meta.get_stars(card_id)), cx, rect.position.y + 117, 12, GameData.COL_GOLD)
		_text_center("%d 金" % int(def["cost"]), cx, rect.position.y + 136, 12, GameData.COL_GOLD)
	else:
		var def2: Dictionary = GameData.MONSTERS[card_id]
		_text_center(_fit_text(str(def2["name"]), rect.size.x - 12, 14), cx, rect.position.y + 98, 14, GameData.COL_TEXT)
		_text_center(GameData.stars_text(meta.get_stars(card_id)), cx, rect.position.y + 117, 12, GameData.COL_GOLD)
		_text_center("%d 金 · +%d 收" % [int(def2["cost"]), int(def2["income_gain"])], cx, rect.position.y + 136, 11, GameData.COL_GOOD)


func _draw_deck_slot(rect: Rect2, kind: String, card_id: String, key_label: String) -> void:
	var hovered: bool = rect.has_point(hover_pos)
	if card_id == "":
		draw_rect(rect, Color("#0f1626"))
		draw_rect(rect, GameData.COL_BORDER, false, 1.0)
		_text_center_in("－ 空 －", rect, rect.position.y + 20, 12, GameData.COL_MUTED)
		return
	var def: Dictionary = GameData.TOWERS[card_id] if kind == "tower" else GameData.MONSTERS[card_id]
	var fill: Color = GameData.COL_PANEL_HI if hovered else GameData.COL_PANEL_LIGHT
	draw_rect(rect, fill)
	draw_rect(rect, GameData.COL_BORDER, false, 1.0)
	var kc := Rect2(rect.position.x + 4, rect.position.y + 5, 20, 20)
	draw_rect(kc, GameData.COL_PANEL_HI)
	_text_center_in(key_label, kc, kc.position.y + 15, 12, GameData.COL_GOLD)
	_text(_fit_text(str(def["name"]), 92, 13), rect.position.x + 30, rect.position.y + 20, 13, GameData.COL_TEXT)
	_text(GameData.stars_text(meta.get_stars(card_id)), rect.position.x + 128, rect.position.y + 20, 11, GameData.COL_GOLD)
	_text_right("%d 金" % int(def["cost"]), rect.position.x + rect.size.x - 8, rect.position.y + 20, 12, GameData.COL_MUTED)


func _draw_deck() -> void:
	_text_center_at("揀選牌組", 800, 58, 32, GameData.COL_GOLD)
	_text_center_at("揀 6 座塔 + 6 隻怪獸；Q–Y 對應塔卡順序，1–6 對應怪獸卡順序", 800, 88, 14, GameData.COL_MUTED)
	_text("塔（Q–Y）", 50, 140, 16, GameData.COL_GOLD)
	_text("怪獸（1–6）", 1072, 140, 16, GameData.COL_GOLD)
	for i in range(GameData.TOWER_ORDER.size()):
		var tid: String = str(GameData.TOWER_ORDER[i])
		var tr: Rect2 = _deck_tower_rect(i)
		_draw_deck_card(tr, "tower", tid, deck_towers.has(tid), tr.has_point(hover_pos), meta.get_stars(tid))
	for i in range(GameData.MONSTER_ORDER.size()):
		var mid: String = str(GameData.MONSTER_ORDER[i])
		var mr: Rect2 = _deck_monster_rect(i)
		_draw_deck_card(mr, "monster", mid, deck_monsters.has(mid), mr.has_point(hover_pos), 1)
	var panel := Rect2(544, 158, 508, 392)
	_panel(panel, GameData.COL_PANEL, GameData.COL_BORDER)
	_text_center_in("你嘅出戰牌組", panel, 182, 16, GameData.COL_TEXT)
	_text("塔", 560, 200, 11, GameData.COL_MUTED)
	_text("怪獸", 810, 200, 11, GameData.COL_MUTED)
	for i in range(GameData.DECK_SIZE):
		var tid2: String = str(deck_towers[i]) if i < deck_towers.size() else ""
		_draw_deck_slot(_deck_chosen_tower_rect(i), "tower", tid2, str(GameData.BUILD_KEY_LABELS[i]))
		var mid2: String = str(deck_monsters[i]) if i < deck_monsters.size() else ""
		_draw_deck_slot(_deck_chosen_monster_rect(i), "monster", mid2, str(GameData.SUMMON_KEY_LABELS[i]))
	var ready: bool = deck_towers.size() == GameData.DECK_SIZE and deck_monsters.size() == GameData.DECK_SIZE
	var count_col: Color = GameData.COL_GOOD if ready else GameData.COL_WARN
	_text_center_in("塔 %d／6　·　怪獸 %d／6" % [deck_towers.size(), deck_monsters.size()], panel, 446, 15, count_col)
	_text_center_in("點左邊卡牌加入／移除；點已選列都可以移除", panel, 476, 12, GameData.COL_MUTED)
	_text_center_in("星級同收藏同步：星越高，局內數值同最高等級越高", panel, 500, 12, GameData.COL_MUTED)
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
		"effects": _fx_for_lane(effects, lane),
		"particles": _fx_for_lane(particles, lane),
		"floaters": _fx_for_lane(floaters, lane),
	}
	battle_view.draw_world(self, sim, anim_time, st)
	_draw_side_strips()
	_draw_topbar()
	_draw_bottom_bar()
	if tutorial_active:
		_draw_tutorial()


func _draw_topbar() -> void:
	draw_rect(Rect2(0, 0, 1600, 56), GameData.COL_PANEL)
	draw_rect(Rect2(0, 55, 1600, 1), GameData.COL_BORDER)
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
	var ex: float = rect.position.x + 22.0
	var ey: float = rect.position.y + 22.0
	draw_circle(Vector2(ex, ey), 15.0, Color("#0b1020"))
	draw_circle(Vector2(ex, ey), 12.5, col if alive else Color("#4a5165"))
	_text_center_at(str(f["name"]), ex, ey + 5.0, 13, Color("#0b1020") if alive else Color("#1a1f2c"))
	var name_txt: String = str(f["name"])
	if i == HUMAN_INDEX:
		name_txt += "（你）"
	_text(name_txt, rect.position.x + 44.0, rect.position.y + 20.0, 14, GameData.COL_TEXT if alive else GameData.COL_MUTED)
	var sub: String = ""
	var sub_col: Color = GameData.COL_MUTED
	if p == null or not alive:
		sub = "已淘汰"
		sub_col = GameData.COL_BAD
	elif i == HUMAN_INDEX:
		sub = "HP %d · 金 %d" % [int(ceil(p.hp)), p.gold]
	else:
		var diff_lab: String = str(GameData.DIFFICULTY_LABELS.get(str(p.difficulty), ""))
		sub = "%s · HP %d" % [diff_lab, int(ceil(p.hp))]
	_text(sub, rect.position.x + 44.0, rect.position.y + 37.0, 11, sub_col)
	draw_rect(rect, col if active else GameData.COL_BORDER, false, 2.5 if active else 1.0)
	if active:
		draw_rect(Rect2(rect.position.x + 4, rect.position.y + rect.size.y - 4, rect.size.x - 8, 3), col)
	if p != null and not alive:
		draw_rect(rect, Color(0.0, 0.0, 0.0, 0.32))


func _draw_resources() -> void:
	var p = _human()
	if p == null:
		return
	draw_line(Vector2(606, 10), Vector2(606, 46), GameData.COL_BORDER, 1.0)
	draw_circle(Vector2(630, 28), 8.0, Color("#8a6a25"))
	draw_circle(Vector2(630, 28), 6.5, GameData.COL_GOLD)
	_text("金 %d" % int(p.gold), 644, 35, 18, GameData.COL_GOLD)
	_text("收入 +%d／20s" % int(sim.income_per_tick(p)), 726, 34, 14, GameData.COL_GOOD)
	_text("生命 %d／%d" % [int(ceil(p.hp)), int(GameData.START_HP)], 872, 34, 15, GameData.COL_HP)
	var next_in: float = maxf(0.0, float(sim.state.next_income_at) - float(sim.state.t))
	var txt_col: Color = GameData.COL_TEXT
	if next_in <= 3.0:
		var pulse: float = 0.5 + 0.5 * sin(anim_time * 10.0)
		txt_col = GameData.COL_HP.lerp(Color("#fff1f2"), pulse * 0.55)
	_text("下次收入 %.1fs" % next_in, 1010, 29, 14, txt_col)
	var bar := Rect2(1010, 37, 170, 6)
	draw_rect(bar, Color("#0b1020"))
	var frac: float = clampf(1.0 - next_in / float(GameData.INCOME_TICK), 0.0, 1.0)
	draw_rect(Rect2(bar.position.x, bar.position.y, bar.size.x * frac, bar.size.y), txt_col if next_in <= 3.0 else GameData.COL_GOLD)
	draw_rect(bar, GameData.COL_BORDER, false, 1.0)
	var time_s: float = float(sim.state.t)
	var tstr: String = "%02d:%02d" % [int(time_s) / 60, int(time_s) % 60]
	_text_right("用時 %s" % tstr, 1588, 34, 14, GameData.COL_MUTED)
	if watching:
		_text_right("觀戰中", 1588, 17, 11, GameData.COL_WARN)


func _draw_side_strips() -> void:
	var lane_i: int = clampi(active_lane, 0, 3)
	var owner_id: String = str(sim.state.lanes[lane_i].owner)
	var p = sim.state.players[lane_i]
	var col: Color = GameData.faction_color(owner_id)
	# 左邊：賽道資訊
	draw_rect(Rect2(0, 56, 176, 672), Color("#0d1424"))
	draw_rect(Rect2(175, 56, 1, 672), GameData.COL_BORDER)
	draw_circle(Vector2(88, 130), 42.0, Color("#0b1020"))
	draw_circle(Vector2(88, 130), 38.0, col.darkened(0.15) if p != null and p.alive else Color("#4a5165"))
	_text_center_at(str(GameData.FACTIONS[lane_i]["name"]), 88, 143, 34, Color("#0b1020"))
	_text_center_at("%s 營" % GameData.faction_name(owner_id), 88, 198, 16, col.lightened(0.2))
	var sub: String = "你嘅賽道" if lane_i == my_lane else "對手賽道"
	if p != null and not p.alive:
		sub = "已淘汰"
	_text_center_at(sub, 88, 218, 12, GameData.COL_MUTED)
	draw_line(Vector2(16, 236), Vector2(160, 236), GameData.COL_BORDER, 1.0)
	var plen: int = sim.path_length(lane_i)
	var plen_txt: String = "封死" if plen >= GameData.INF / 2 else "%d 格" % plen
	_text_center_at("路線長度", 88, 262, 12, GameData.COL_MUTED)
	_text_center_at(plen_txt, 88, 284, 17, GameData.COL_TEXT)
	var mcount: int = 0
	for m in sim.state.monsters:
		if m.alive and m.lane == lane_i:
			mcount += 1
	_text_center_at("場上怪獸", 88, 318, 12, GameData.COL_MUTED)
	_text_center_at("%d" % mcount, 88, 340, 17, GameData.COL_TEXT)
	var tcount: int = 0
	for tw in sim.state.towers:
		if tw.lane == lane_i:
			tcount += 1
	_text_center_at("防守塔", 88, 374, 12, GameData.COL_MUTED)
	_text_center_at("%d" % tcount, 88, 396, 17, GameData.COL_TEXT)
	var tgt: int = sim.target_lane_index(owner_id)
	var tgt_name: String = "?"
	if tgt >= 0 and tgt < sim.state.players.size():
		tgt_name = GameData.faction_name(str(sim.state.players[tgt].id))
	_text_center_at("派怪目標", 88, 430, 12, GameData.COL_MUTED)
	_text_center_at("%s 營" % tgt_name, 88, 452, 15, GameData.COL_WARN)
	var tip: String = ""
	if lane_i == my_lane:
		if selected_build != "":
			tip = "左鍵點空格起 %s" % str(GameData.TOWERS.get(selected_build, {}).get("name", ""))
		elif selected_tower_id >= 0:
			tip = "U 升級 · X 賣塔"
		else:
			tip = "Q–Y 揀塔再起；左鍵揀塔"
	else:
		tip = "睇緊對手賽道，撳上面頭像返自己"
	var tl: Array = _wrap_text(tip, 144.0, 12)
	var ty: float = 502.0
	for ln in tl:
		_text_center_at(str(ln), 88, ty, 12, GameData.COL_MUTED)
		ty += 18.0
	# 右邊：快捷鍵
	draw_rect(Rect2(1424, 56, 176, 672), Color("#0d1424"))
	draw_rect(Rect2(1424, 56, 1, 672), GameData.COL_BORDER)
	_text("快捷鍵", 1438, 92, 14, GameData.COL_GOLD)
	var keys := [
		["Q–Y", "揀塔／起塔"],
		["1–6", "派怪"],
		["U", "升級選中塔"],
		["X", "賣塔"],
		["F3", "路徑熱圖"],
		["G", "格線"],
		["Space", "暫停"],
		["H", "玩法說明"],
		["M", "音效開關"],
		["右鍵", "取消選取"],
	]
	for i in range(keys.size()):
		var ky: float = 124.0 + float(i) * 30.0
		_text(str(keys[i][0]), 1438, ky, 12, GameData.COL_GOLD)
		_text_right(str(keys[i][1]), 1588, ky, 12, GameData.COL_MUTED)
	var sy: float = 452.0
	_text("熱圖 F3：%s" % ("開" if show_heat else "關"), 1438, sy, 12, GameData.COL_GOOD if show_heat else GameData.COL_MUTED)
	_text("格線 G：%s" % ("開" if show_grid else "關"), 1438, sy + 20.0, 12, GameData.COL_GOOD if show_grid else GameData.COL_MUTED)


func _draw_bottom_bar() -> void:
	draw_rect(Rect2(0, 728, 1600, 172), GameData.COL_PANEL)
	draw_rect(Rect2(0, 728, 1600, 1), GameData.COL_BORDER)
	_draw_log_panel()
	_draw_minimap_panel()
	_draw_inspect_panel()
	_draw_tower_cards()
	_draw_monster_cards()


func _draw_log_panel() -> void:
	var rect := Rect2(8, 734, 314, 160)
	_panel(rect, GameData.COL_PANEL, GameData.COL_BORDER)
	_text("戰報", rect.position.x + 8, rect.position.y + 17, 12, GameData.COL_MUTED)
	var n: int = log_lines.size()
	var base_y: float = 875.0
	for i in range(n):
		var line: Dictionary = log_lines[i]
		var y: float = base_y - float(n - 1 - i) * 17.0
		var col: Color = line.get("color", GameData.COL_TEXT)
		_text(_fit_text(str(line.get("text", "")), 298.0, 12), rect.position.x + 8, y, 12, col)


func _draw_minimap_panel() -> void:
	var rect := Rect2(328, 734, 250, 160)
	_panel(rect, GameData.COL_PANEL, GameData.COL_BORDER)
	_text("戰場（撳切換）", rect.position.x + 8, rect.position.y + 17, 12, GameData.COL_MUTED)
	battle_view.draw_minimap(self, sim, _minimap_rect(), active_lane, anim_time)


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
	var rect := Rect2(584, 734, 200, 160)
	_panel(rect, GameData.COL_PANEL, GameData.COL_BORDER)
	_text("資訊", rect.position.x + 8, rect.position.y + 15, 11, GameData.COL_MUTED)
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
			lines.append("傷害 %s · 射程 %s 格" % [_fmt_num(dmg), _fmt_num(sim.tower_range(tw))])
		else:
			lines.append("支援塔（不攻擊）")
		var tip: Array = GameData.tower_tip(tw.type, GameData.player_card_star(sim.find_player(tw.owner), "tower", tw.type))
		if tip.size() > 3:
			lines.append(str(tip[3]))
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
	_text(_fit_text(title, 184.0, 13), rect.position.x + 8, rect.position.y + 30, 13, title_col)
	for i in range(mini(2, lines.size())):
		_text(_fit_text(str(lines[i]), 184.0, 11), rect.position.x + 8, rect.position.y + 42 + i * 12, 11, GameData.COL_MUTED)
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
	_button(up_rect, up_label, up_col, up_enabled, 12)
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
	_button(sell_rect, sell_label, sell_col, sell_enabled, 11)
	_button(_help_btn_rect(), "說明", Color("#3a4358"), true, 11)
	var mute_lab: String = "靜音" if not meta.muted else "開聲"
	_button(_mute_btn_rect(), mute_lab, Color("#3a4358"), true, 11)
	_button(_restart_btn_rect(), "重開", Color("#3a4358"), true, 11)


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
		_panel(rect, fill, GameData.COL_GOLD if sel else GameData.COL_BORDER, 2.4 if sel else 1.2)
		var kb := Rect2(rect.position.x + 3, rect.position.y + 3, 16, 16)
		draw_rect(kb, GameData.COL_PANEL_HI)
		draw_rect(kb, GameData.COL_BORDER, false, 1.0)
		_text_center_in(str(GameData.BUILD_KEY_LABELS[i]), kb, kb.position.y + 12, 10, GameData.COL_GOLD)
		battle_view.draw_icon(self, Rect2(rect.position.x + 5, rect.position.y + 20, 44, 42), "tower", ttype, 1, team, anim_time)
		var cx: float = rect.position.x + rect.size.x * 0.5
		_text_center(_fit_text(str(def.get("name", "")), 50.0, 10), cx, rect.position.y + 76, 10, GameData.COL_TEXT if afford else GameData.COL_MUTED)
		_text_center(GameData.stars_text(star), cx, rect.position.y + 91, 9, GameData.COL_GOLD)
		_text_center("%d 金" % cost, cx, rect.position.y + 108, 11, GameData.COL_GOLD if afford else GameData.COL_BAD)


func _draw_monster_cards() -> void:
	var p = _human()
	if p == null:
		return
	var human_alive: bool = p.alive and str(sim.state.status) == "running"
	var team: Color = GameData.faction_color(_human_id())
	for i in range(p.monster_cards.size()):
		var mtype: String = str(p.monster_cards[i])
		var rect: Rect2 = _monster_card_rect(i)
		var def: Dictionary = GameData.MONSTERS.get(mtype, {})
		var cost: int = int(def.get("cost", 0))
		var afford: bool = human_alive and p.gold >= cost
		var hovered: bool = human_alive and rect.has_point(hover_pos)
		var fill: Color = GameData.COL_PANEL_LIGHT if hovered else GameData.COL_PANEL
		if not afford:
			fill = fill.darkened(0.25)
		_panel(rect, fill, GameData.COL_BORDER)
		var kb := Rect2(rect.position.x + 4, rect.position.y + 4, 15, 15)
		draw_rect(kb, GameData.COL_PANEL_HI)
		draw_rect(kb, GameData.COL_BORDER, false, 1.0)
		_text_center_in(str(GameData.SUMMON_KEY_LABELS[i]), kb, kb.position.y + 11.5, 10, GameData.COL_GOLD)
		_text_center(_fit_text(str(def.get("name", "")), 44.0, 10), rect.position.x + 45, rect.position.y + 15, 10, GameData.COL_TEXT)
		var lv: int = int(p.monster_levels.get(mtype, 1))
		battle_view.draw_icon(self, Rect2(rect.position.x + 8, rect.position.y + 22, 52, 44), "monster", mtype, lv, team, anim_time)
		var cx: float = rect.position.x + 34
		_text_center("%d 金" % cost, cx, rect.position.y + 82, 11, GameData.COL_GOLD if afford else GameData.COL_BAD)
		_text_center("收入 +%d" % int(def.get("income_gain", 0)), cx, rect.position.y + 95, 9, GameData.COL_GOOD)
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
		_text_center_in("+" if lv < max_lv else "滿", plus, plus.position.y + 16, 13, GameData.COL_TEXT if up_afford else GameData.COL_MUTED)
		_text("Lv%d" % lv, rect.position.x + 5, rect.position.y + 124, 10, GameData.COL_TEXT)


func _draw_tutorial() -> void:
	var texts := [
		"教學 1／3：撳 Q–Y 揀一張塔卡，再喺你條紅色賽道嘅空格左鍵起塔。",
		"教學 2／3：撳 1–6 派一隻怪，佢會自動行去順時針下一個對手營地，同時增加你嘅收入。",
		"教學 3／3：左鍵揀塔可以用 U 升級、X 賣塔；F3 睇路徑熱圖，Space 暫停。準備好就撳「開始」！",
	]
	var idx: int = clampi(tutorial_step, 0, 2)
	var rect: Rect2 = _tutorial_banner_rect()
	_panel(rect, Color(0.06, 0.09, 0.16, 0.94), GameData.COL_GOLD, 1.5)
	var lines: Array = _wrap_text(str(texts[idx]), 408.0, 13)
	var y: float = rect.position.y + 24.0
	for ln in lines:
		_text(str(ln), rect.position.x + 14.0, y, 13, GameData.COL_TEXT)
		y += 18.0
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
	for i in range(GameData.ALL_CARD_IDS.size()):
		var cid: String = str(GameData.ALL_CARD_IDS[i])
		var kind: String = "tower" if i < GameData.TOWER_ORDER.size() else "monster"
		_draw_collection_card(i, kind, cid)
	_draw_collection_reveal()


func _draw_collection_card(i: int, kind: String, card_id: String) -> void:
	var rect: Rect2 = _collection_card_rect(i)
	var def: Dictionary = GameData.TOWERS[card_id] if kind == "tower" else GameData.MONSTERS[card_id]
	var stars: int = meta.get_stars(card_id)
	var copies: int = meta.get_copies(card_id)
	var accent: Color = Color("#4c8fd6") if kind == "tower" else Color("#d977a8")
	var hovered: bool = rect.has_point(hover_pos)
	_panel(rect, GameData.COL_PANEL_LIGHT if hovered else GameData.COL_PANEL, GameData.COL_BORDER)
	draw_rect(Rect2(rect.position.x + 2, rect.position.y + 2, rect.size.x - 4, 4), accent)
	draw_rect(Rect2(rect.position.x + 2, rect.position.y + 6, rect.size.x - 4, 1), _tint(accent, 0.35))
	battle_view.draw_icon(self, Rect2(rect.position.x + 45, rect.position.y + 10, 80, 70), kind, card_id, maxi(1, stars), accent.lightened(0.25), anim_time)
	var cx: float = rect.position.x + 85
	_text_center(_fit_text(str(def["name"]), 150.0, 15), cx, rect.position.y + 100, 15, GameData.COL_TEXT)
	_text_center(GameData.stars_text(stars), cx, rect.position.y + 118, 14, GameData.COL_GOLD)
	var next_cost: int = meta.next_star_cost(card_id)
	if next_cost < 0:
		_text_center("已滿星 · 解鎖局內 Lv4", cx, rect.position.y + 134, 10, GameData.COL_GOOD)
	else:
		_text_center("複製 %d／%d" % [copies, next_cost], cx, rect.position.y + 134, 11, GameData.COL_MUTED)
	var srect: Rect2 = _collection_star_rect(i)
	if next_cost < 0:
		_button(srect, "已滿星", Color("#3a4358"), false, 12)
	elif copies >= next_cost:
		_button(srect, "升星（%d 複製）" % next_cost, Color("#8a6a25"), true, 12)
	else:
		_button(srect, "仲差 %d 張" % (next_cost - copies), Color("#3a4358"), false, 12)


func _draw_collection_reveal() -> void:
	var panel := Rect2(71, 680, 1458, 190)
	_panel(panel, GameData.COL_PANEL, GameData.COL_BORDER)
	if collection_reveal.is_empty():
		_text("點樣升星？", panel.position.x + 18, panel.position.y + 30, 16, GameData.COL_GOLD)
		var hint: String = "完成對戰（被淘汰或者打到最後）都會送寶箱 ×1。開箱會抽 3 張未滿 3★ 嘅卡，每張 +1 複製；複製數儲夠就可以升星：2★ 要 10 張、3★ 要 20 張。升星後數值 ×1.15／×1.3，局內最高等級由 Lv3 提升到 Lv4。\n提示：每場對戰前可以喺「揀選牌組」換走未升星嘅卡；星級越高，開局越有力。"
		var lines: Array = _wrap_text(hint, 1410.0, 15)
		var y: float = panel.position.y + 62
		for ln in lines:
			_text(str(ln), panel.position.x + 18, y, 15, Color("#cfd8ea"))
			y += 24.0
		return
	_text("開箱結果 ×%d 張" % collection_reveal.size(), panel.position.x + 18, panel.position.y + 30, 16, GameData.COL_GOLD)
	for j in range(collection_reveal.size()):
		var item: Dictionary = collection_reveal[j]
		var cid: String = str(item.get("card_id", ""))
		var is_tower: bool = GameData.TOWER_ORDER.has(cid)
		var def: Dictionary = GameData.TOWERS[cid] if is_tower else GameData.MONSTERS[cid]
		var ix: float = panel.position.x + 18.0 + float(j) * 474.0
		var irect := Rect2(ix, panel.position.y + 42.0, 458.0, 134.0)
		_panel(irect, GameData.COL_PANEL_LIGHT, GameData.COL_BORDER)
		var accent: Color = Color("#4c8fd6") if is_tower else Color("#d977a8")
		var kind_s: String = "tower" if is_tower else "monster"
		var stars: int = int(item.get("stars", 1))
		battle_view.draw_icon(self, Rect2(irect.position.x + 12, irect.position.y + 24, 84, 84), kind_s, cid, maxi(1, stars), accent.lightened(0.25), anim_time)
		_text("＋%s" % str(def["name"]), irect.position.x + 108, irect.position.y + 40, 20, GameData.COL_TEXT)
		_text("複製 +1　而家 %d 張　%s" % [int(item.get("copies", 0)), GameData.stars_text(stars)], irect.position.x + 108, irect.position.y + 70, 14, GameData.COL_GOLD)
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
		_text(note, irect.position.x + 108, irect.position.y + 100, 14, note_col)
		var tip_line: String = ""
		if is_tower:
			var tip: Array = GameData.tower_tip(cid, stars)
			tip_line = str(tip[1]) if tip.size() > 1 else ""
		else:
			tip_line = "收入 +%d · 賞金 %d · 漏怪 −%d" % [int(def["income_gain"]), int(def["bounty"]), int(def["leak_damage"])]
		_text(_fit_text(tip_line, 330.0, 12), irect.position.x + 108, irect.position.y + 122, 12, GameData.COL_MUTED)


# ---------------------------------------------------------------------------
# Overlays
# ---------------------------------------------------------------------------
func _draw_help_overlay() -> void:
	draw_rect(Rect2(0, 0, 1600, 900), Color(0.02, 0.03, 0.07, 0.72))
	var rect := Rect2(380, 60, 840, 780)
	_panel(rect, GameData.COL_PANEL, GameData.COL_BORDER, 2.0)
	_text_center_at("玩法說明", 800, 108, 28, GameData.COL_TEXT)
	var y: float = 140.0
	for para in HELP_TEXTS:
		var lines: Array = _wrap_text(str(para), 760.0, 15)
		for ln in lines:
			_text(str(ln), 420, y, 15, Color("#cfd8ea"))
			y += 23.0
		y += 9.0
	_button(_help_close_rect(), "閂埋（Esc）", Color("#2d4a7a"), true, 16)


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
	var rect := Rect2(480, 240, 640, 390)
	_panel(rect, GameData.COL_PANEL, GameData.COL_BORDER, 2.0)
	var tcol: Color = GameData.COL_GOLD if last_result_won else GameData.COL_TEXT
	if not last_result_won and not last_result_draw:
		tcol = GameData.COL_BAD
	_text_center_at(last_result_title, 800, 312, 38, tcol)
	var human = _human()
	if sim != null and human != null:
		var time_s: float = float(sim.state.t)
		var tstr: String = "%02d:%02d" % [int(time_s) / 60, int(time_s) % 60]
		_text_center_at("用時 %s · 名次 第 %d 名（共 4 營）" % [tstr, last_result_rank], 800, 372, 19, GameData.COL_TEXT)
		_text_center_at("剩餘生命 %d · 收入 +%d／20s · 金幣 %d" % [int(ceil(human.hp)), int(sim.income_per_tick(human)), int(human.gold)], 800, 404, 17, GameData.COL_MUTED)
		if last_result_chest > 0:
			_text_center_at("寶箱 +%d（去「卡牌收藏」開箱）" % last_result_chest, 800, 452, 18, GameData.COL_GOLD)
		else:
			_text_center_at("今場寶箱已經發放", 800, 452, 15, GameData.COL_MUTED)
		if _result_watch_available():
			_text_center_at("你已被淘汰，可以留低觀戰到最後。", 800, 490, 14, GameData.COL_MUTED)
		elif sim.state.winner != null and str(sim.state.winner) != "":
			_text_center_at("勝出：%s 營" % GameData.faction_name(str(sim.state.winner)), 800, 490, 15, GameData.COL_MUTED)
	_button(_result_rematch_rect(), "再嚟一場", Color("#2f7d4f"), true, 17)
	if _result_watch_available():
		_button(_result_watch_rect(), "觀戰", Color("#2d4a7a"), true, 17)
	_button(_result_menu_rect(), "主選單", Color("#5a2f3a"), true, 17)
