extends Control

## Lane Tower Wars — 單人 prototype 主畫面（自訂繪圖 + 輸入）

const SCREEN_MENU := 0
const SCREEN_BATTLE := 1
const SIM_TICK := 1.0 / 30.0
const SPEEDS := [1.0, 2.0, 3.0]

const PANEL_RECT := Rect2(24, 496, 1232, 216)

const COL_BG := Color("#0b1020")
const COL_PANEL := Color("#141c30")
const COL_PANEL_LIGHT := Color("#1e2b4a")
const COL_BORDER := Color("#2c3b5e")
const COL_TEXT := Color("#e8edf7")
const COL_MUTED := Color("#8a97b3")
const COL_GOLD := Color("#ffd166")
const COL_PLAYER := Color("#4cc9f0")
const COL_AI := Color("#ff6b81")
const COL_GREEN := Color("#7ee787")
const COL_RED := Color("#ff6b6b")

var font: Font = null
var screen: int = SCREEN_MENU
var sim: Simulation = null
var difficulty_key: String = "normal"

var selected_build: String = ""
var selected_tower_id: int = -1
var hover_pos: Vector2 = Vector2.ZERO
var hover_cell: Vector3i = Vector3i(-1, -1, -1)
var hover_button: String = ""

var paused: bool = false
var speed_index: int = 0
var sim_accum: float = 0.0

var effects: Array = []
var floaters: Array = []
var shake_time: float = 0.0
var message: String = ""
var message_timer: float = 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	font = load("res://assets/fonts/NotoSansTC.ttf")
	if font == null:
		font = ThemeDB.fallback_font
	set_process(true)
	set_process_unhandled_key_input(true)


func _process(delta: float) -> void:
	hover_pos = get_local_mouse_position()
	_update_hover_cell()

	if screen == SCREEN_BATTLE and sim != null and not paused:
		if not sim.game_over:
			sim_accum += delta * float(SPEEDS[speed_index])
			var steps := 0
			while sim_accum >= SIM_TICK and steps < 24:
				sim_accum -= SIM_TICK
				sim.tick(SIM_TICK)
				steps += 1
				if sim.game_over:
					break
			if sim_accum > SIM_TICK * 4.0:
				sim_accum = 0.0
			_drain_sim_events()
		elif not sim.events.is_empty():
			_drain_sim_events()

	if not paused:
		_update_effects(delta)

	if message_timer > 0.0:
		message_timer -= delta
		if message_timer <= 0.0:
			message = ""
			message_timer = 0.0

	queue_redraw()


# ---------------------------------------------------------------------------
# 遊戲流程
# ---------------------------------------------------------------------------

func _start_game(diff_key: String) -> void:
	difficulty_key = diff_key
	sim = Simulation.new()
	sim.new_game(diff_key)
	screen = SCREEN_BATTLE
	selected_build = ""
	selected_tower_id = -1
	paused = false
	speed_index = 0
	sim_accum = 0.0
	effects.clear()
	floaters.clear()
	message = ""
	message_timer = 0.0
	shake_time = 0.0
	_drain_sim_events()


func _flash(msg: String) -> void:
	message = msg
	message_timer = 2.6


func _drain_sim_events() -> void:
	if sim == null:
		return
	for ev in sim.events:
		match str(ev["kind"]):
			"shot":
				var tdef: Dictionary = GameData.TOWERS[str(ev["type"])]
				effects.append({
					"kind": "shot",
					"tower_type": str(ev["type"]),
					"from": ev["from"],
					"to": ev["to"],
					"t": 0.0,
					"dur": 0.16,
					"color": tdef["color"],
				})
			"splash":
				effects.append({
					"kind": "ring",
					"pos": ev["pos"],
					"radius": float(ev["radius"]),
					"t": 0.0,
					"dur": 0.28,
					"color": ev["color"],
				})
			"frost":
				effects.append({
					"kind": "ring",
					"pos": ev["pos"],
					"radius": float(ev["radius"]),
					"t": 0.0,
					"dur": 0.24,
					"color": ev["color"],
				})
			"kill":
				var kpos: Vector2 = ev["pos"]
				var side: int = int(ev["side"])
				if side == Simulation.SIDE_PLAYER:
					_add_floater("+%d" % int(ev["bounty"]), kpos + Vector2(0, -18), COL_GOLD, 15, 0.8)
				else:
					_add_floater("+%d" % int(ev["bounty"]), kpos + Vector2(0, -18), Color("#ffb3b3"), 12, 0.7)
				effects.append({
					"kind": "ring",
					"pos": kpos,
					"radius": 18.0,
					"t": 0.0,
					"dur": 0.2,
					"color": GameData.UNITS[str(ev["type"])]["color"],
				})
			"leak":
				var lside: int = int(ev["side"])
				var amt: int = int(ev["amount"])
				if lside == Simulation.SIDE_PLAYER:
					_add_floater("我方基地 -%d" % amt, Vector2(110, GameData.path_y(0) - 24), COL_RED, 17, 1.3)
					shake_time = 0.4
				else:
					_add_floater("對手基地 -%d" % amt, Vector2(110, GameData.path_y(1) - 24), COL_GREEN, 17, 1.3)
			"build":
				if int(ev["side"]) == Simulation.SIDE_PLAYER:
					effects.append({
						"kind": "ring",
						"pos": ev["pos"],
						"radius": 26.0,
						"t": 0.0,
						"dur": 0.22,
						"color": GameData.TOWERS[str(ev["type"])]["color"],
					})
			"upgrade":
				if int(ev["side"]) == Simulation.SIDE_PLAYER:
					_add_floater("升級 Lv.%d" % int(ev["level"]), ev["pos"] + Vector2(0, -30), COL_GOLD, 14, 0.9)
			"sell":
				if int(ev["side"]) == Simulation.SIDE_PLAYER:
					_add_floater("+%d 金" % int(ev["refund"]), ev["pos"] + Vector2(0, -24), COL_GOLD, 14, 0.9)
			"wave_start":
				_flash("第 %d 波 — 準備階段（撳「開戰」或等 20 秒）" % int(ev["wave"]))
			"wave_end":
				_flash("第 %d 波完結！收入 +%d" % [int(ev["wave"]), int(ev["income"])])
			"combat_start":
				_flash("戰鬥開始！")
			"game_over":
				selected_build = ""
				selected_tower_id = -1
				paused = false
	sim.events.clear()


func _add_floater(text: String, pos: Vector2, color: Color, size: int = 15, dur: float = 0.9) -> void:
	floaters.append({"text": text, "pos": pos, "color": color, "t": 0.0, "dur": dur, "size": size})


func _update_effects(delta: float) -> void:
	if not effects.is_empty():
		var ne: Array = []
		for e in effects:
			e["t"] = float(e["t"]) + delta
			if float(e["t"]) < float(e["dur"]):
				ne.append(e)
		effects = ne
	if not floaters.is_empty():
		var nf: Array = []
		for f in floaters:
			f["t"] = float(f["t"]) + delta
			if float(f["t"]) < float(f["dur"]):
				nf.append(f)
		floaters = nf
	if shake_time > 0.0:
		shake_time = max(0.0, shake_time - delta)


# ---------------------------------------------------------------------------
# 輸入
# ---------------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_handle_click(mb.position)
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				if screen == SCREEN_BATTLE and sim != null and not paused and not sim.game_over:
					selected_build = ""
					selected_tower_id = -1


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke := event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if screen == SCREEN_BATTLE and sim != null:
		if ke.keycode == KEY_ESCAPE:
			if sim.game_over:
				screen = SCREEN_MENU
				sim = null
			elif paused:
				paused = false
			elif selected_build != "" or selected_tower_id >= 0:
				selected_build = ""
				selected_tower_id = -1
			else:
				paused = true
			get_viewport().set_input_as_handled()
		elif ke.keycode == KEY_SPACE:
			if not paused and not sim.game_over and sim.phase == "prep":
				sim.start_combat_now()
				_drain_sim_events()
				get_viewport().set_input_as_handled()
	elif screen == SCREEN_MENU:
		if ke.keycode == KEY_ENTER or ke.keycode == KEY_KP_ENTER:
			_start_game(difficulty_key)
			get_viewport().set_input_as_handled()


func _handle_click(pos: Vector2) -> void:
	if screen == SCREEN_MENU:
		for i in range(GameData.DIFFICULTY_ORDER.size()):
			if _menu_diff_rect(i).has_point(pos):
				difficulty_key = str(GameData.DIFFICULTY_ORDER[i])
				return
		if _menu_start_rect().has_point(pos):
			_start_game(difficulty_key)
		elif _menu_quit_rect().has_point(pos):
			get_tree().quit()
		return

	if sim == null:
		return

	if sim.game_over:
		if _result_rematch_rect().has_point(pos):
			_start_game(difficulty_key)
		elif _result_menu_rect().has_point(pos):
			screen = SCREEN_MENU
			sim = null
		return

	if paused:
		if _pause_resume_rect().has_point(pos):
			paused = false
		elif _pause_restart_rect().has_point(pos):
			_start_game(difficulty_key)
		elif _pause_menu_rect().has_point(pos):
			paused = false
			screen = SCREEN_MENU
			sim = null
		return

	var cards := _tower_card_rects()
	for i in range(cards.size()):
		if (cards[i] as Rect2).has_point(pos):
			var key: String = str(GameData.TOWER_ORDER[i])
			if selected_build == key:
				selected_build = ""
			else:
				selected_build = key
				selected_tower_id = -1
			return

	var scards := _send_card_rects()
	for i in range(scards.size()):
		if (scards[i] as Rect2).has_point(pos):
			var ukey: String = str(GameData.UNIT_ORDER[i])
			var err := sim.try_queue_send(Simulation.SIDE_PLAYER, ukey)
			if err != "":
				_flash(err)
			_drain_sim_events()
			return

	if selected_tower_id >= 0:
		var st := sim.get_tower(selected_tower_id)
		if st != null and st.alive and st.lane == GameData.LANE_PLAYER:
			if _upgrade_btn_rect().has_point(pos):
				var err := sim.try_upgrade_tower(selected_tower_id)
				if err != "":
					_flash(err)
				_drain_sim_events()
				return
			if _sell_btn_rect().has_point(pos):
				var err := sim.try_sell_tower(selected_tower_id)
				if err != "":
					_flash(err)
				selected_tower_id = -1
				_drain_sim_events()
				return

	if _ready_btn_rect().has_point(pos):
		if sim.phase == "prep":
			sim.start_combat_now()
			_drain_sim_events()
		else:
			_flash("戰鬥進行中，等啲怪清完先")
		return
	if _speed_btn_rect().has_point(pos):
		speed_index = (speed_index + 1) % SPEEDS.size()
		return
	if _pause_btn_rect().has_point(pos):
		paused = true
		return
	if _menu_btn_rect().has_point(pos):
		screen = SCREEN_MENU
		sim = null
		selected_build = ""
		selected_tower_id = -1
		return

	var cell := _cell_at(pos)
	if cell.x >= 0:
		_handle_grid_click(cell)


func _handle_grid_click(cell: Vector3i) -> void:
	if sim == null:
		return
	var lane := cell.x
	var col := cell.y
	var row := cell.z
	if lane == GameData.LANE_PLAYER:
		var existing := sim.get_tower_at(lane, col, row)
		if selected_build != "":
			if existing != null:
				selected_tower_id = existing.id
				selected_build = ""
				return
			if row == GameData.PATH_ROW:
				_flash("行軍路線唔可以起塔")
				return
			var err := sim.try_build_tower(lane, col, row, selected_build)
			if err != "":
				_flash(err)
			_drain_sim_events()
			return
		if existing != null:
			if selected_tower_id == existing.id:
				selected_tower_id = -1
			else:
				selected_tower_id = existing.id
		else:
			selected_tower_id = -1
	else:
		if selected_build != "":
			_flash("只可以喺自己防線（上面）起塔")
			return
		var at := sim.get_tower_at(lane, col, row)
		if at != null:
			selected_tower_id = at.id
		else:
			selected_tower_id = -1


func _cell_at(pos: Vector2) -> Vector3i:
	for lane in [0, 1]:
		var r := GameData.lane_rect(lane)
		if r.has_point(pos):
			var col := int(floor((pos.x - r.position.x) / GameData.TILE))
			var row := int(floor((pos.y - r.position.y) / GameData.TILE))
			if col >= 0 and col < GameData.COLS and row >= 0 and row < GameData.ROWS:
				return Vector3i(lane, col, row)
	return Vector3i(-1, -1, -1)


func _update_hover_cell() -> void:
	hover_cell = Vector3i(-1, -1, -1)
	if screen != SCREEN_BATTLE or sim == null or paused or sim.game_over:
		return
	hover_cell = _cell_at(hover_pos)


# ---------------------------------------------------------------------------
# 版面 rects
# ---------------------------------------------------------------------------

func _menu_diff_rect(i: int) -> Rect2:
	return Rect2(166.0 + float(i) * 324.0, 248.0, 300.0, 176.0)


func _menu_start_rect() -> Rect2:
	return Rect2(500.0, 448.0, 280.0, 56.0)


func _menu_quit_rect() -> Rect2:
	return Rect2(1124.0, 672.0, 132.0, 34.0)


func _tower_card_rects() -> Array:
	var out: Array = []
	for i in range(GameData.TOWER_ORDER.size()):
		out.append(Rect2(36.0 + float(i) * 137.0, 524.0, 129.0, 84.0))
	return out


func _send_card_rects() -> Array:
	var out: Array = []
	for i in range(GameData.UNIT_ORDER.size()):
		out.append(Rect2(456.0 + float(i) * 107.0, 524.0, 101.0, 84.0))
	return out


func _info_card_rect() -> Rect2:
	return Rect2(904.0, 524.0, 340.0, 84.0)


func _upgrade_btn_rect() -> Rect2:
	return Rect2(912.0, 568.0, 162.0, 34.0)


func _sell_btn_rect() -> Rect2:
	return Rect2(1080.0, 568.0, 156.0, 34.0)


func _ready_btn_rect() -> Rect2:
	return Rect2(904.0, 620.0, 112.0, 42.0)


func _speed_btn_rect() -> Rect2:
	return Rect2(1022.0, 620.0, 64.0, 42.0)


func _pause_btn_rect() -> Rect2:
	return Rect2(1092.0, 620.0, 64.0, 42.0)


func _menu_btn_rect() -> Rect2:
	return Rect2(1162.0, 620.0, 74.0, 42.0)


func _pause_resume_rect() -> Rect2:
	return Rect2(490.0, 320.0, 300.0, 46.0)


func _pause_restart_rect() -> Rect2:
	return Rect2(490.0, 378.0, 300.0, 46.0)


func _pause_menu_rect() -> Rect2:
	return Rect2(490.0, 436.0, 300.0, 46.0)


func _result_rematch_rect() -> Rect2:
	return Rect2(410.0, 500.0, 220.0, 50.0)


func _result_menu_rect() -> Rect2:
	return Rect2(650.0, 500.0, 220.0, 50.0)


# ---------------------------------------------------------------------------
# 畫圖：工具
# ---------------------------------------------------------------------------

func _text(s: String, x: float, baseline_y: float, size: int, color: Color) -> void:
	draw_string(font, Vector2(x, baseline_y), s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, color)


func _text_center_at(s: String, cx: float, baseline_y: float, size: int, color: Color) -> void:
	var w: float = font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x
	draw_string(font, Vector2(cx - w * 0.5, baseline_y), s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, color)


func _text_center_in(s: String, rect: Rect2, baseline_y: float, size: int, color: Color) -> void:
	draw_string(font, Vector2(rect.position.x, baseline_y), s, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, size, color)


func _draw_button(rect: Rect2, label: String, base: Color, hovered: bool, enabled: bool = true, text_size: int = 16, text_color: Color = Color.WHITE) -> void:
	var fill := base
	if not enabled:
		fill = Color(base.r * 0.45, base.g * 0.45, base.b * 0.45, 1.0)
	elif hovered:
		fill = base.lightened(0.18)
	draw_rect(rect, fill)
	var border_col: Color = fill.lightened(0.35) if enabled else COL_BORDER
	draw_rect(rect, border_col, false, 2.0 if (hovered and enabled) else 1.5)
	var ty: float = rect.position.y + rect.size.y * 0.5 + float(text_size) * 0.36
	_text_center_in(label, rect, ty, text_size, text_color if enabled else COL_MUTED)


# ---------------------------------------------------------------------------
# 畫圖：主 _draw
# ---------------------------------------------------------------------------

func _draw() -> void:
	if font == null:
		return
	if screen == SCREEN_MENU:
		_draw_menu()
	else:
		_draw_battle()


func _draw_menu() -> void:
	draw_rect(Rect2(0, 0, 1280, 720), COL_BG)
	draw_circle(Vector2(170, 140), 190.0, Color(0.25, 0.55, 1.0, 0.06))
	draw_circle(Vector2(1120, 560), 230.0, Color(1.0, 0.3, 0.5, 0.05))

	for y in [44.0, 688.0]:
		draw_line(Vector2(0, y), Vector2(1280, y), Color(0.3, 0.45, 0.75, 0.12), 2.0)
		for x in range(40, 1280, 80):
			draw_colored_polygon(PackedVector2Array([
				Vector2(float(x), y),
				Vector2(float(x) + 14.0, y - 8.0),
				Vector2(float(x) + 14.0, y + 8.0),
			]), Color(0.3, 0.45, 0.75, 0.08))

	_text_center_at("LANE TOWER WARS", 640, 144, 54, COL_GOLD)
	_text_center_at("奇幻塔防對決 · 上下雙線 · 純技術", 640, 186, 18, COL_MUTED)

	for i in range(GameData.DIFFICULTY_ORDER.size()):
		var key: String = str(GameData.DIFFICULTY_ORDER[i])
		var d: Dictionary = GameData.DIFFICULTIES[key]
		var r := _menu_diff_rect(i)
		var selected: bool = difficulty_key == key
		var hovered: bool = r.has_point(hover_pos)
		var bg: Color = COL_PANEL_LIGHT if selected else COL_PANEL
		if hovered:
			bg = bg.lightened(0.06)
		draw_rect(r, bg)
		var border: Color = COL_GOLD if selected else (COL_BORDER.lightened(0.2) if hovered else COL_BORDER)
		draw_rect(r, border, false, 3.0 if selected else 1.5)
		var cx: float = r.position.x + r.size.x * 0.5
		if selected:
			_text_center_at("已選擇", cx, r.position.y + 18, 11, COL_GOLD)
		_text_center_at(str(d["name"]), cx, r.position.y + 48, 26, COL_GOLD if selected else COL_TEXT)
		_text_center_at(str(d["tagline"]), cx, r.position.y + 72, 14, COL_MUTED)
		_text_center_at(str(d["desc"]), cx, r.position.y + 104, 13, COL_TEXT)
		_text_center_at("AI 起手 %d 金 · 收入 +%d/波" % [int(d["ai_start_gold"]), int(d["ai_income"])], cx, r.position.y + 134, 12, COL_MUTED)
		_text_center_at("出兵分配 %d%% · 防守 %d%%" % [int(round(float(d["ai_send_ratio"]) * 100.0)), int(round((1.0 - float(d["ai_send_ratio"])) * 100.0))], cx, r.position.y + 156, 12, COL_MUTED)

	var sr := _menu_start_rect()
	_draw_button(sr, "開始遊戲", Color("#2f6f4f"), sr.has_point(hover_pos), true, 22, Color("#f4ffe9"))

	var hp := Rect2(210, 528, 860, 156)
	draw_rect(hp, Color(0.07, 0.1, 0.18, 0.92))
	draw_rect(hp, COL_BORDER, false, 1.5)
	_text("玩法", 228, 550, 14, COL_GOLD)
	var help_lines: Array = [
		"• 你守住上面防線，對手 AI 守住下面防線；怪行到最左邊基地就會扣血。",
		"• 準備階段（20 秒）：揀塔卡再撳自己格仔起塔；揀兵卡出兵打對手基地。",
		"• 戰鬥階段：塔會自動攻擊。撳自己嘅塔可以升級（最高 3 級）或賣塔（退 70%）。",
		"• 對手基地血量跌到 0 就贏；12 分鐘時間到就比基地血量，再比擊殺數。",
		"• 快捷鍵：Space 開始戰鬥、Esc 暫停／取消選取。冇解鎖、冇數值成長 — 純技術對決。",
	]
	var hy := 576.0
	for line in help_lines:
		_text(str(line), 228, hy, 13, COL_TEXT)
		hy += 25.0

	var qr := _menu_quit_rect()
	_draw_button(qr, "離開遊戲", Color("#3c3548"), qr.has_point(hover_pos), true, 13)


func _draw_battle() -> void:
	draw_rect(Rect2(0, 0, 1280, 720), COL_BG)
	draw_circle(Vector2(160, 190), 150.0, Color(0.2, 0.6, 1.0, 0.045))
	draw_circle(Vector2(1120, 410), 170.0, Color(1.0, 0.3, 0.4, 0.045))
	if sim == null:
		return

	_draw_lane(0)
	_draw_lane(1)
	_draw_effects()
	_draw_floaters()
	_draw_hud()
	_draw_bottom_panel()
	_draw_flash()

	if shake_time > 0.0:
		draw_rect(Rect2(0, 0, 1280, 720), Color(1.0, 0.2, 0.2, 0.35 * shake_time), false, 8.0)

	if paused and not sim.game_over:
		_draw_pause_overlay()
	if sim.game_over:
		_draw_result_overlay()


func _draw_lane(lane: int) -> void:
	var rect := GameData.lane_rect(lane)
	var ly: float = float(GameData.LANE_Y[lane])
	draw_rect(rect, Color("#0f1628"))

	for row in range(GameData.ROWS):
		for col in range(GameData.COLS):
			if row == GameData.PATH_ROW:
				continue
			var cr := Rect2(GameData.GRID_X + float(col) * GameData.TILE, ly + float(row) * GameData.TILE, GameData.TILE, GameData.TILE)
			var shade := Color("#17233d") if (col + row) % 2 == 0 else Color("#1a2846")
			if lane == GameData.LANE_AI:
				shade = shade.lerp(Color("#331e36"), 0.38)
			if hover_cell == Vector3i(lane, col, row):
				shade = shade.lightened(0.12)
			var inner := cr.grow(-2.0)
			draw_rect(inner, shade)
			draw_rect(inner, Color(0.25, 0.35, 0.55, 0.22), false, 1.0)

	var path_rect := Rect2(rect.position.x, ly + float(GameData.PATH_ROW) * GameData.TILE, rect.size.x, GameData.TILE)
	draw_rect(path_rect, Color("#2a3552") if lane == 0 else Color("#2d2a45"))
	draw_line(Vector2(path_rect.position.x, path_rect.position.y), Vector2(path_rect.end.x, path_rect.position.y), Color(0.5, 0.6, 0.8, 0.25), 1.0)
	draw_line(Vector2(path_rect.position.x, path_rect.end.y), Vector2(path_rect.end.x, path_rect.end.y), Color(0.5, 0.6, 0.8, 0.25), 1.0)

	var cy := GameData.path_y(lane)
	for i in range(1, GameData.COLS, 2):
		var cx: float = GameData.GRID_X + float(i) * GameData.TILE + GameData.TILE * 0.5
		draw_colored_polygon(PackedVector2Array([
			Vector2(cx - 7.0, cy),
			Vector2(cx + 5.0, cy - 7.0),
			Vector2(cx + 5.0, cy + 7.0),
		]), Color(0.7, 0.8, 1.0, 0.14))

	# 起塔範圍預覽
	if lane == GameData.LANE_PLAYER and selected_build != "" and hover_cell.x == GameData.LANE_PLAYER:
		var hc: int = hover_cell.y
		var hr: int = hover_cell.z
		if hr != GameData.PATH_ROW and sim.get_tower_at(lane, hc, hr) == null:
			var center := GameData.cell_center(lane, hc, hr)
			var rng: float = GameData.tower_range(selected_build)
			draw_circle(center, rng, Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.08))
			draw_arc(center, rng, 0, TAU, 48, Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.55), 1.5, true)
			var cr2 := Rect2(GameData.GRID_X + float(hc) * GameData.TILE, ly + float(hr) * GameData.TILE, GameData.TILE, GameData.TILE).grow(-2.0)
			draw_rect(cr2, Color(COL_GREEN.r, COL_GREEN.g, COL_GREEN.b, 0.85), false, 2.5)

	if selected_tower_id >= 0:
		var st := sim.get_tower(selected_tower_id)
		if st != null and st.alive:
			var sc := st.center()
			var srange: float = GameData.tower_range(st.type_key)
			draw_circle(sc, srange, Color(1, 1, 1, 0.05))
			draw_arc(sc, srange, 0, TAU, 48, Color(1, 1, 1, 0.35), 1.5, true)

	_draw_base(lane)
	_draw_portal(lane)

	var label := "我方防線（攔截對手怪）" if lane == 0 else "對手防線（你送嘅怪行呢度）"
	var lcol := Color(COL_PLAYER.r, COL_PLAYER.g, COL_PLAYER.b, 0.9) if lane == 0 else Color(COL_AI.r, COL_AI.g, COL_AI.b, 0.9)
	var lw: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12).x
	var lx: float = rect.position.x + 8.0
	var ly2: float = ly + 6.0
	draw_rect(Rect2(lx - 4.0, ly2 - 2.0, lw + 8.0, 18.0), Color(0.05, 0.07, 0.13, 0.75))
	_text(label, lx, ly2 + 12.0, 12, lcol)

	for t in sim.towers[lane]:
		if t.alive:
			_draw_tower(t, t.id == selected_tower_id)
	for c in sim.creeps[lane]:
		if c.alive:
			_draw_creep(c)

	draw_rect(rect, COL_BORDER, false, 2.0)


func _draw_base(lane: int) -> void:
	var y: float = GameData.path_y(lane)
	var cx := 32.0
	var col: Color = COL_PLAYER if lane == 0 else COL_AI
	draw_circle(Vector2(cx, y + 20.0), 26.0, Color(0, 0, 0, 0.3))
	draw_rect(Rect2(cx - 20.0, y - 12.0, 40.0, 36.0), Color("#343e5c"))
	draw_rect(Rect2(cx - 20.0, y - 12.0, 40.0, 36.0), col, false, 2.0)
	draw_rect(Rect2(cx - 24.0, y - 26.0, 12.0, 16.0), Color("#414d70"))
	draw_rect(Rect2(cx + 12.0, y - 26.0, 12.0, 16.0), Color("#414d70"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(cx - 26.0, y - 26.0), Vector2(cx - 10.0, y - 26.0), Vector2(cx - 18.0, y - 38.0),
	]), col)
	draw_colored_polygon(PackedVector2Array([
		Vector2(cx + 10.0, y - 26.0), Vector2(cx + 26.0, y - 26.0), Vector2(cx + 18.0, y - 38.0),
	]), col)
	draw_rect(Rect2(cx - 6.0, y + 8.0, 12.0, 16.0), Color("#101627"))
	draw_circle(Vector2(cx, y + 2.0), 7.0, col)
	draw_circle(Vector2(cx, y + 2.0), 3.0, Color(1, 1, 1, 0.85))
	var hp: int = int(sim.base_hp[lane]) if sim != null else 0
	var ratio: float = clamp(float(hp) / float(GameData.BASE_HP), 0.0, 1.0)
	draw_rect(Rect2(cx - 22.0, y + 30.0, 44.0, 6.0), Color("#0a0f1c"))
	draw_rect(Rect2(cx - 22.0, y + 30.0, 44.0 * ratio, 6.0), col)


func _draw_portal(lane: int) -> void:
	var p := Vector2(GameData.SPAWN_X, GameData.path_y(lane))
	var col: Color = COL_AI if lane == 0 else COL_PLAYER
	draw_circle(p, 22.0, Color(col.r, col.g, col.b, 0.12))
	draw_arc(p, 20.0, 0, TAU, 28, col, 2.5, true)
	draw_arc(p, 13.0, 0, TAU, 24, Color(col.r, col.g, col.b, 0.5), 1.5, true)
	draw_circle(p, 5.0, col)


func _draw_tower(t, selected: bool) -> void:
	var c: Vector2 = t.center()
	var tdef: Dictionary = GameData.TOWERS[t.type_key]
	var col: Color = tdef["color"]
	var to_path: float = sign(GameData.path_y(t.lane) - c.y)
	if to_path == 0.0:
		to_path = 1.0

	draw_circle(c + Vector2(0, 6), 21.0, Color(0, 0, 0, 0.28))
	draw_circle(c, 19.0, Color("#2a3146"))
	draw_arc(c, 19.0, 0, TAU, 24, Color(col.r, col.g, col.b, 0.85), 2.0, true)

	match str(t.type_key):
		"arrow":
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(0, -14), c + Vector2(11, 6), c + Vector2(0, 12), c + Vector2(-11, 6),
			]), col)
			draw_line(c + Vector2(0, -8), c + Vector2(0, 10), Color(1, 1, 1, 0.7), 2.0)
		"cannon":
			draw_line(c, c + Vector2(0, to_path * 20.0), Color("#1d2335"), 7.0)
			draw_line(c, c + Vector2(0, to_path * 18.0), col, 4.0)
			draw_circle(c, 10.0, Color("#3b3f55"))
			draw_circle(c, 8.0, col)
			draw_circle(c, 3.5, Color("#151a29"))
		"frost":
			var pts := PackedVector2Array()
			for i in range(6):
				var ang: float = float(i) * TAU / 6.0 - PI / 6.0
				pts.append(c + Vector2(cos(ang), sin(ang)) * 13.0)
			draw_colored_polygon(pts, Color(col.r, col.g, col.b, 0.9))
			draw_line(c + Vector2(-8, 0), c + Vector2(8, 0), Color(1, 1, 1, 0.85), 2.0)
			draw_line(c + Vector2(0, -8), c + Vector2(0, 8), Color(1, 1, 1, 0.85), 2.0)
			draw_line(c + Vector2(-5.5, -5.5), c + Vector2(5.5, 5.5), Color(1, 1, 1, 0.55), 1.5)
			draw_line(c + Vector2(5.5, -5.5), c + Vector2(-5.5, 5.5), Color(1, 1, 1, 0.55), 1.5)

	for i in range(t.level):
		var px: float = c.x + (float(i) - float(t.level - 1) * 0.5) * 10.0
		draw_circle(Vector2(px, c.y - 26.0), 3.0, COL_GOLD)
		draw_arc(Vector2(px, c.y - 26.0), 3.0, 0, TAU, 12, Color("#5a4210"), 1.0, true)

	if selected:
		draw_arc(c, 24.0, 0, TAU, 28, Color.WHITE, 2.0, true)


func _draw_creep(c) -> void:
	var p: Vector2 = c.pos()
	var r: float = c.radius
	var base_col: Color = GameData.UNITS[c.type_key]["color"]
	var side_tint: Color = Color("#ff7b7b") if c.owner == 1 else Color("#7ff0c0")
	var col: Color = base_col.lerp(side_tint, 0.45)

	draw_circle(p + Vector2(0, r * 0.55), r * 0.9, Color(0, 0, 0, 0.25))

	match str(c.type_key):
		"swarm":
			draw_colored_polygon(PackedVector2Array([
				p + Vector2(-r - 1.0, 0), p + Vector2(r, -r), p + Vector2(r, r),
			]), col)
			draw_arc(p + Vector2(1, 0), r * 0.85, 0, TAU, 12, Color("#1a1a22"), 1.5, true)
		"brute":
			draw_circle(p, r, col)
			draw_arc(p, r, 0, TAU, 20, Color("#2a1720"), 2.5, true)
			draw_colored_polygon(PackedVector2Array([
				p + Vector2(0, -r * 0.55), p + Vector2(r * 0.55, 0),
				p + Vector2(0, r * 0.55), p + Vector2(-r * 0.55, 0),
			]), Color(0.15, 0.1, 0.16, 0.55))
		"siege":
			var pts := PackedVector2Array()
			for i in range(6):
				var ang: float = float(i) * TAU / 6.0
				pts.append(p + Vector2(cos(ang), sin(ang)) * r)
			draw_colored_polygon(pts, col.darkened(0.25))
			draw_arc(p, r, 0, TAU, 20, Color(col.r, col.g, col.b, 0.9), 2.0, true)
			draw_circle(p, r * 0.55, col)
			draw_circle(p, r * 0.25, Color("#151126"))
		_:
			draw_circle(p, r, col)
			draw_arc(p, r, 0, TAU, 16, Color("#172018"), 2.0, true)
			draw_circle(p + Vector2(-r * 0.35, -r * 0.15), r * 0.22, Color(1, 1, 1, 0.8))

	if sim.sim_time < c.slow_until:
		draw_arc(p, r + 3.0, 0, TAU, 20, Color("#9bf6ff"), 2.0, true)

	var ratio: float = clamp(c.hp / max(1.0, c.max_hp), 0.0, 1.0)
	var w: float = max(14.0, r * 2.0 + 2.0)
	var bar := Rect2(p.x - w * 0.5, p.y - r - 10.0, w, 4.5)
	draw_rect(bar.grow(1.0), Color(0.03, 0.05, 0.09, 0.85))
	var hp_col: Color = COL_GREEN if ratio > 0.5 else (COL_GOLD if ratio > 0.25 else COL_RED)
	draw_rect(Rect2(bar.position.x, bar.position.y, w * ratio, bar.size.y), hp_col)


func _draw_effects() -> void:
	for e in effects:
		var k: float = clamp(float(e["t"]) / max(0.001, float(e["dur"])), 0.0, 1.0)
		var alpha: float = 1.0 - k
		if str(e["kind"]) == "shot":
			var from: Vector2 = e["from"]
			var to: Vector2 = e["to"]
			var col: Color = e["color"]
			var ppos := from.lerp(to, k)
			draw_line(from, ppos, Color(col.r, col.g, col.b, 0.35 * alpha), 2.0, true)
			match str(e["tower_type"]):
				"cannon":
					draw_circle(ppos, 6.0, Color(col.r, col.g, col.b, alpha))
					draw_circle(ppos, 3.0, Color(1, 1, 1, alpha))
				"frost":
					draw_circle(ppos, 4.5, Color(0.7, 1.0, 1.0, alpha))
				_:
					var dir: Vector2 = (to - from).normalized()
					draw_line(ppos - dir * 7.0, ppos + dir * 2.0, Color(1, 1, 1, alpha), 2.5, true)
		elif str(e["kind"]) == "ring":
			var pos: Vector2 = e["pos"]
			var rad: float = float(e["radius"]) * (0.4 + 0.6 * k)
			var col2: Color = e["color"]
			draw_arc(pos, rad, 0, TAU, 24, Color(col2.r, col2.g, col2.b, alpha), 2.0, true)
			draw_circle(pos, rad * 0.45, Color(col2.r, col2.g, col2.b, 0.18 * alpha))


func _draw_floaters() -> void:
	for f in floaters:
		var k: float = clamp(float(f["t"]) / max(0.001, float(f["dur"])), 0.0, 1.0)
		var alpha: float = 1.0 - k * k
		var pos: Vector2 = f["pos"] + Vector2(0, -28.0 * k)
		var col: Color = f["color"]
		var size: int = int(f["size"])
		var txt: String = str(f["text"])
		var w: float = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x
		draw_string(font, Vector2(pos.x - w * 0.5 + 1.0, pos.y + 1.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, Color(0, 0, 0, 0.7 * alpha))
		draw_string(font, Vector2(pos.x - w * 0.5, pos.y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, Color(col.r, col.g, col.b, alpha))


func _draw_hud() -> void:
	draw_rect(Rect2(0, 0, 1280, 60), Color("#0d1426"))
	draw_rect(Rect2(0, 58, 1280, 2), COL_BORDER)

	draw_circle(Vector2(34, 30), 9.0, COL_GOLD)
	draw_circle(Vector2(34, 30), 5.5, Color("#b8860b"))
	_text("金幣 %d" % int(sim.gold[0]), 50, 36, 19, COL_GOLD)

	_text("我方基地", 172, 24, 12, COL_MUTED)
	_text("%d / %d" % [int(sim.base_hp[0]), GameData.BASE_HP], 172, 46, 19, COL_PLAYER)
	_text("對手基地", 300, 24, 12, COL_MUTED)
	_text("%d / %d" % [int(sim.base_hp[1]), GameData.BASE_HP], 300, 46, 19, COL_AI)

	var center_title := ""
	if sim.phase == "prep":
		center_title = "第 %d 波 · 準備 %ds" % [sim.wave, int(ceil(max(0.0, sim.prep_time_left)))]
	else:
		center_title = "第 %d 波 · 戰鬥中" % sim.wave
	_text_center_at(center_title, 640, 36, 21, COL_TEXT)

	var total_sec: int = int(ceil(max(0.0, sim.match_time_left)))
	var mm: int = int(total_sec / 60)
	var ss: int = int(total_sec % 60)
	var tcol: Color = COL_TEXT if sim.match_time_left > 60.0 else COL_RED
	_text("剩餘 %d:%02d" % [mm, ss], 1020, 36, 20, tcol)
	var diff_name: String = str(GameData.DIFFICULTIES[difficulty_key]["name"])
	_text("難度：%s" % diff_name, 1160, 36, 15, COL_MUTED)


func _draw_bottom_panel() -> void:
	draw_rect(PANEL_RECT, Color("#111a2e"))
	draw_rect(PANEL_RECT, COL_BORDER, false, 2.0)
	_text("起塔（揀卡 → 撳自己防線空格）", 36, 516, 13, COL_MUTED)
	_text("出兵（只限準備階段）", 456, 516, 13, COL_MUTED)

	var cards := _tower_card_rects()
	for i in range(GameData.TOWER_ORDER.size()):
		var key: String = str(GameData.TOWER_ORDER[i])
		var tdef: Dictionary = GameData.TOWERS[key]
		var r: Rect2 = cards[i]
		var selected: bool = selected_build == key
		var hovered: bool = r.has_point(hover_pos) and not paused
		var can_afford: bool = int(sim.gold[0]) >= int(tdef["cost"])
		var bg: Color = COL_PANEL_LIGHT if selected else Color("#18233c")
		if hovered:
			bg = bg.lightened(0.08)
		draw_rect(r, bg)
		var border: Color = COL_GOLD if selected else (COL_BORDER.lightened(0.25) if hovered else COL_BORDER)
		draw_rect(r, border, false, 2.5 if selected else 1.5)
		var col: Color = tdef["color"]
		draw_circle(r.position + Vector2(16, 18), 7.0, col)
		_text(str(tdef["name"]), r.position.x + 28, r.position.y + 23, 16, COL_TEXT if can_afford else COL_MUTED)
		_text("%d 金" % int(tdef["cost"]), r.position.x + 10, r.position.y + 46, 14, COL_GOLD if can_afford else COL_RED)
		var stat_txt := ""
		match key:
			"arrow":
				stat_txt = "單體 · 快"
			"cannon":
				stat_txt = "濺射 · 慢"
			"frost":
				stat_txt = "減速 · 低傷"
		_text(stat_txt, r.position.x + 10, r.position.y + 66, 12, COL_MUTED)

	var scards := _send_card_rects()
	for i in range(GameData.UNIT_ORDER.size()):
		var key: String = str(GameData.UNIT_ORDER[i])
		var udef: Dictionary = GameData.UNITS[key]
		var r: Rect2 = scards[i]
		var hovered: bool = r.has_point(hover_pos) and not paused
		var queued: int = sim.player_queued_count(key)
		var is_prep: bool = sim.phase == "prep"
		var can_buy: bool = is_prep and int(sim.gold[0]) >= int(udef["cost"]) and queued < GameData.MAX_SEND_PER_TYPE
		var bg: Color = Color("#1b2f33") if is_prep else Color("#18202e")
		if hovered:
			bg = bg.lightened(0.08)
		draw_rect(r, bg)
		var border: Color = COL_BORDER
		if queued > 0:
			border = COL_GREEN
		if hovered:
			border = border.lightened(0.25)
		draw_rect(r, border, false, 2.0 if queued > 0 else 1.5)
		var col: Color = udef["color"]
		draw_circle(r.position + Vector2(15, 17), 5.0, col)
		_text(str(udef["name"]), r.position.x + 25, r.position.y + 23, 14, COL_TEXT if can_buy else COL_MUTED)
		_text("%d 金" % int(udef["cost"]), r.position.x + 9, r.position.y + 44, 13, COL_GOLD if can_buy else COL_MUTED)
		_text("漏 %d" % int(udef["leak"]), r.position.x + 9, r.position.y + 62, 11, COL_MUTED)
		var qtxt := "%d/%d" % [queued, GameData.MAX_SEND_PER_TYPE]
		_text(qtxt, r.position.x + 60, r.position.y + 62, 11, COL_GREEN if queued > 0 else COL_MUTED)
		if not is_prep:
			draw_rect(r, Color(0.03, 0.05, 0.09, 0.45))

	# 右邊：選中塔資料 + 控制
	var info_rect := _info_card_rect()
	draw_rect(info_rect, Color("#18233c"))
	draw_rect(info_rect, COL_BORDER, false, 1.5)
	var tower = null
	if selected_tower_id >= 0:
		tower = sim.get_tower(selected_tower_id)
	if tower != null and tower.alive:
		var tdef: Dictionary = GameData.TOWERS[tower.type_key]
		var tcol: Color = tdef["color"]
		var owner_label := "我方" if tower.lane == GameData.LANE_PLAYER else "對手"
		_text("%s%s  Lv.%d" % [owner_label, str(tdef["name"]), tower.level], info_rect.position.x + 10, info_rect.position.y + 22, 16, tcol)
		var dmg_txt := "傷害 %.0f" % GameData.tower_damage(tower.type_key, tower.level)
		if tower.type_key == "frost":
			dmg_txt += " · 減速 %d%%" % int(round(GameData.tower_slow(tower.type_key, tower.level) * 100.0))
		elif tower.type_key == "cannon":
			dmg_txt += " · 濺射 %.0f" % float(tdef["splash"])
		else:
			dmg_txt += " · 攻速 %.1f/s" % float(tdef["rate"])
		_text(dmg_txt, info_rect.position.x + 10, info_rect.position.y + 42, 12, COL_TEXT)
		if tower.lane == GameData.LANE_PLAYER:
			var up_rect := _upgrade_btn_rect()
			var sell_rect := _sell_btn_rect()
			var maxed: bool = tower.level >= GameData.MAX_TOWER_LEVEL
			var up_cost: int = 0
			if not maxed:
				up_cost = GameData.tower_upgrade_cost(tower.type_key, tower.level)
			var can_up: bool = (not maxed) and int(sim.gold[0]) >= up_cost
			var up_label := "已滿級" if maxed else "升級 %d 金" % up_cost
			_draw_button(up_rect, up_label, Color("#255e8a"), up_rect.has_point(hover_pos), can_up, 13)
			var refund: int = sim.tower_sell_value(tower)
			_draw_button(sell_rect, "賣塔 +%d" % refund, Color("#6b3548"), sell_rect.has_point(hover_pos), true, 13)
		else:
			_text("對手嘅塔（只可查看）", info_rect.position.x + 10, info_rect.position.y + 66, 12, COL_MUTED)
	else:
		_text("操作提示", info_rect.position.x + 10, info_rect.position.y + 20, 14, COL_MUTED)
		_text("揀塔卡 → 撳自己防線空格起塔", info_rect.position.x + 10, info_rect.position.y + 40, 12, COL_TEXT)
		_text("撳自己座塔 → 升級／賣塔（退 70%）", info_rect.position.x + 10, info_rect.position.y + 57, 12, COL_TEXT)
		_text("揀兵卡 → 準備階段出兵", info_rect.position.x + 10, info_rect.position.y + 74, 12, COL_TEXT)

	var ready_rect := _ready_btn_rect()
	var speed_rect := _speed_btn_rect()
	var pause_rect := _pause_btn_rect()
	var menu_rect := _menu_btn_rect()
	var is_prep: bool = sim.phase == "prep"
	_draw_button(ready_rect, "開戰" if is_prep else "戰鬥中", Color("#2c7a4b") if is_prep else Color("#39435a"), ready_rect.has_point(hover_pos), true, 14)
	_draw_button(speed_rect, "%dx" % int(SPEEDS[speed_index]), Color("#3c4f7a"), speed_rect.has_point(hover_pos), true, 14)
	_draw_button(pause_rect, "暫停", Color("#3c4f7a"), pause_rect.has_point(hover_pos), true, 14)
	_draw_button(menu_rect, "選單", Color("#3c4f7a"), menu_rect.has_point(hover_pos), true, 14)
	_text("Space 開戰 · Esc 暫停 · 右鍵取消", 904, 684, 11, COL_MUTED)

	# 下方提示區
	var hover_desc := ""
	for i in range(cards.size()):
		if (cards[i] as Rect2).has_point(hover_pos):
			hover_desc = str(GameData.TOWERS[str(GameData.TOWER_ORDER[i])]["desc"])
	for i in range(scards.size()):
		if (scards[i] as Rect2).has_point(hover_pos):
			hover_desc = str(GameData.UNITS[str(GameData.UNIT_ORDER[i])]["desc"])

	if hover_desc != "":
		_text("說明：" + hover_desc, 36, 638, 13, COL_TEXT)
	else:
		_text("提示：塔只可以起喺自己防線（上面）；行軍路線唔可以起塔。", 36, 634, 12, COL_MUTED)
		_text("賣塔退還 70% 總投資。塔最高 3 級，每級傷害 ×1.6。", 36, 654, 12, COL_MUTED)
		_text("金幣收入：擊殺賞金 + 每波完結 +%d。" % GameData.WAVE_INCOME, 36, 674, 12, COL_MUTED)

	if sim.phase == "prep":
		_text("對手下一波出兵預告：", 456, 634, 13, COL_AI)
		var prev_txt := ""
		for key in GameData.UNIT_ORDER:
			var n: int = int(sim.queued_sends[Simulation.SIDE_AI].get(key, 0))
			if n > 0:
				if prev_txt != "":
					prev_txt += "、"
				prev_txt += "%s×%d" % [str(GameData.UNITS[key]["name"]), n]
		if prev_txt == "":
			prev_txt = "暫時未見動靜"
		_text(prev_txt, 456, 656, 13, COL_TEXT)
		_text("（AI 會按你嘅防守調整之後嘅出兵）", 456, 678, 11, COL_MUTED)
	else:
		var incoming: int = sim.total_creeps_in_lane(GameData.LANE_PLAYER)
		var outgoing: int = sim.total_creeps_in_lane(GameData.LANE_AI)
		_text("戰鬥中：我方防線有 %d 隻怪" % incoming, 456, 634, 13, COL_TEXT)
		_text("你送緊去對手基地：%d 隻" % outgoing, 456, 656, 13, COL_MUTED)
		_text("清完晒之後會結算收入，再入下一波準備。", 456, 678, 11, COL_MUTED)


func _draw_flash() -> void:
	if message_timer <= 0.0 or message == "":
		return
	var w: float = font.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16).x
	var x: float = 640.0 - w * 0.5
	var y: float = 88.0
	draw_rect(Rect2(x - 16.0, y - 22.0, w + 32.0, 34.0), Color(0.04, 0.07, 0.12, 0.9))
	draw_rect(Rect2(x - 16.0, y - 22.0, w + 32.0, 34.0), Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.55), false, 1.0)
	draw_string(font, Vector2(x, y + 3.0), message, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16, COL_GOLD)


func _draw_pause_overlay() -> void:
	draw_rect(Rect2(0, 0, 1280, 720), Color(0.02, 0.03, 0.06, 0.66))
	var panel := Rect2(440, 230, 400, 260)
	draw_rect(panel, Color("#111a2e"))
	draw_rect(panel, COL_BORDER, false, 2.0)
	_text_center_at("暫停", 640, 292, 32, COL_TEXT)
	var rr := _pause_resume_rect()
	var rs := _pause_restart_rect()
	var rm := _pause_menu_rect()
	_draw_button(rr, "繼續遊戲", Color("#2c7a4b"), rr.has_point(hover_pos), true, 17)
	_draw_button(rs, "重新開始", Color("#3c4f7a"), rs.has_point(hover_pos), true, 17)
	_draw_button(rm, "返回主選單", Color("#5a3c4f"), rm.has_point(hover_pos), true, 17)


func _draw_result_overlay() -> void:
	draw_rect(Rect2(0, 0, 1280, 720), Color(0.02, 0.03, 0.06, 0.72))
	var panel := Rect2(360, 150, 560, 430)
	draw_rect(panel, Color("#111a2e"))
	var accent: Color = COL_GOLD
	var title := "平手"
	if sim.winner == Simulation.SIDE_PLAYER:
		accent = COL_GOLD
		title = "勝利！"
	elif sim.winner == Simulation.SIDE_AI:
		accent = COL_RED
		title = "戰敗…"

	var reason_txt := ""
	if sim.win_reason == "base":
		if sim.winner == Simulation.SIDE_PLAYER:
			reason_txt = "對手基地已摧毀"
		elif sim.winner == Simulation.SIDE_AI:
			reason_txt = "我方基地已失守"
		else:
			reason_txt = "雙方基地同時失守"
	else:
		if sim.winner == Simulation.SIDE_PLAYER:
			reason_txt = "12 分鐘時間到：我方基地血量較高（或擊殺數較多）"
		elif sim.winner == Simulation.SIDE_AI:
			reason_txt = "12 分鐘時間到：對手基地血量較高（或擊殺數較多）"
		else:
			reason_txt = "12 分鐘時間到：基地血量同擊殺數都一樣"

	draw_rect(panel, accent, false, 2.0)
	_text_center_at(title, 640, 224, 42, accent)
	_text_center_at(reason_txt, 640, 266, 15, COL_TEXT)

	var used_sec: int = int(round(GameData.MATCH_TIME - sim.match_time_left))
	var mm: int = int(used_sec / 60)
	var ss: int = int(used_sec % 60)
	var lines: Array = [
		"用時：%d:%02d    波數：第 %d 波" % [mm, ss, sim.wave],
		"我方基地：%d / %d    對手基地：%d / %d" % [int(sim.base_hp[0]), GameData.BASE_HP, int(sim.base_hp[1]), GameData.BASE_HP],
		"擊殺數：我方 %d    對手 %d" % [int(sim.kills[0]), int(sim.kills[1])],
		"難度：%s" % str(GameData.DIFFICULTIES[difficulty_key]["name"]),
	]
	var y := 318.0
	for line in lines:
		_text_center_at(str(line), 640, y, 16, COL_TEXT)
		y += 30.0

	var rr := _result_rematch_rect()
	var rm := _result_menu_rect()
	_draw_button(rr, "再嚟一局", Color("#2c7a4b"), rr.has_point(hover_pos), true, 18)
	_draw_button(rm, "返回主選單", Color("#3c4f7a"), rm.has_point(hover_pos), true, 18)
