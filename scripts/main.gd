extends Control
## 《Lane Tower Wars》v0.2 畫面／輸入／音效整合。
## 玩法邏輯全部喺 Simulation；呢度只負責渲染、輸入、UI 狀態同設定持久化。

const SCREEN_MENU := 0
const SCREEN_BATTLE := 1
const SIM_TICK := 1.0 / 30.0
const SPEEDS := [1.0, 2.0, 3.0]
const VERSION := "v0.2.0"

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
const COL_ORANGE := Color("#f6a04d")
const COL_PURPLE := Color("#b69cff")

const SfxScript := preload("res://scripts/sfx.gd")

var font: Font = null
var screen: int = SCREEN_MENU
var sim: Simulation = null
var difficulty_key: String = "normal"
var selected_build: String = ""
var selected_tower_id: int = -1
var hover_pos: Vector2 = Vector2(-999, -999)
var hover_cell: Vector3i = Vector3i(-1, -1, -1)
var overlay: String = ""
var tutorial_step: int = 0
var help_from_pause: bool = false
var speed_index: int = 0
var sim_accum: float = 0.0

var effects: Array = []
var floaters: Array = []
var particles: Array = []
var log_lines: Array = []
var motes: Array = []
var toast_text: String = ""
var toast_color: Color = Color.WHITE
var toast_timer: float = 0.0
var shake_time: float = 0.0
var flash_time: float = 0.0
var anim_time: float = 0.0

var settings_path: String = "user://settings.cfg"
var muted: bool = false
var tutorial_seen: bool = false
var sfx = null

const LOG_MAX := 5


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	font = load("res://assets/fonts/NotoSansTC.ttf")
	_load_settings()
	sfx = SfxScript.new()
	add_child(sfx)
	sfx.set_muted(muted)
	_init_motes()
	set_process(true)
	set_process_unhandled_key_input(true)


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	var err: int = cfg.load(settings_path)
	if err == OK:
		muted = bool(cfg.get_value("audio", "muted", false))
		tutorial_seen = bool(cfg.get_value("progress", "tutorial_seen", false))


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "muted", muted)
	cfg.set_value("progress", "tutorial_seen", tutorial_seen)
	cfg.save(settings_path)


func _init_motes() -> void:
	motes.clear()
	for i in range(36):
		motes.append({
			"x": float((i * 173 + 40) % 1280),
			"y": float((i * 97 + 60) % 720),
			"speed": 5.0 + float(i % 5) * 3.0,
			"r": 1.0 + float(i % 3) * 0.7,
			"phase": float(i) * 0.7,
		})


# ---------------------------------------------------------------------------
# 主循環
# ---------------------------------------------------------------------------
func _process(delta: float) -> void:
	anim_time += delta
	for m in motes:
		m["x"] = fmod(float(m["x"]) + float(m["speed"]) * delta, 1280.0)
	if toast_timer > 0.0:
		toast_timer = maxf(0.0, toast_timer - delta)
	if shake_time > 0.0:
		shake_time = maxf(0.0, shake_time - delta)
	if flash_time > 0.0:
		flash_time = maxf(0.0, flash_time - delta)
	_update_effects(delta)

	if screen == SCREEN_BATTLE and sim != null and not sim.game_over and overlay == "":
		sim_accum += delta * float(SPEEDS[speed_index])
		var steps: int = 0
		while sim_accum >= SIM_TICK and steps < 30:
			sim.step(SIM_TICK)
			sim_accum -= SIM_TICK
			steps += 1
			if sim.game_over:
				break
		if sim_accum > 0.25:
			sim_accum = 0.25
		if steps > 0:
			_process_events(sim.drain_events())
	queue_redraw()


func _update_effects(delta: float) -> void:
	var kept: Array = []
	for e in effects:
		e["t"] = float(e["t"]) + delta
		if float(e["t"]) < float(e["dur"]):
			kept.append(e)
	effects = kept
	var kept_f: Array = []
	for f in floaters:
		f["t"] = float(f["t"]) + delta
		if float(f["t"]) < float(f["dur"]):
			kept_f.append(f)
	floaters = kept_f
	var kept_p: Array = []
	for p in particles:
		p["t"] = float(p["t"]) + delta
		if float(p["t"]) < float(p["dur"]):
			var pos: Vector2 = p["pos"]
			var vel: Vector2 = p["vel"]
			pos += vel * delta
			vel.y += 140.0 * delta
			p["pos"] = pos
			p["vel"] = vel
			kept_p.append(p)
	particles = kept_p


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
			_on_right_click()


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
	if screen == SCREEN_MENU:
		if key == KEY_ENTER or key == KEY_KP_ENTER:
			sfx.play("click")
			_start_new_game()
		elif key == KEY_H:
			sfx.play("click")
			_open_help(false)
		elif key == KEY_1:
			_select_difficulty("easy")
		elif key == KEY_2:
			_select_difficulty("normal")
		elif key == KEY_3:
			_select_difficulty("hard")
		return
	if sim == null:
		return
	if sim.game_over:
		if key == KEY_ENTER or key == KEY_KP_ENTER:
			sfx.play("click")
			_start_new_game()
		elif key == KEY_ESCAPE:
			sfx.play("click")
			_back_to_menu()
		return
	if key == KEY_Q:
		_select_build("arrow")
	elif key == KEY_W:
		_select_build("cannon")
	elif key == KEY_E:
		_select_build("frost")
	elif key == KEY_R:
		_select_build("watcher")
	elif key >= KEY_1 and key <= KEY_5:
		_try_send(str(GameData.UNIT_ORDER[key - KEY_1]))
	elif key >= KEY_KP_1 and key <= KEY_KP_5:
		_try_send(str(GameData.UNIT_ORDER[key - KEY_KP_1]))
	elif key == KEY_U:
		_upgrade_selected()
	elif key == KEY_X:
		_sell_selected()
	elif key == KEY_SPACE:
		sfx.play("click")
		_open_overlay("pause")
	elif key == KEY_TAB:
		_cycle_speed()
	elif key == KEY_H:
		sfx.play("click")
		_open_help(false)
	elif key == KEY_ESCAPE:
		if selected_build != "" or selected_tower_id >= 0:
			selected_build = ""
			selected_tower_id = -1
			sfx.play("click")
		else:
			sfx.play("click")
			_open_overlay("pause")


func _handle_overlay_key(key: int) -> void:
	if overlay == "tutorial":
		if key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
			_tutorial_advance()
		elif key == KEY_ESCAPE:
			_finish_tutorial()
	elif overlay == "help":
		if key == KEY_ESCAPE or key == KEY_H:
			sfx.play("click")
			_close_help()
	elif overlay == "pause":
		if key == KEY_ESCAPE or key == KEY_SPACE:
			sfx.play("click")
			overlay = ""
		elif key == KEY_H:
			sfx.play("click")
			_open_help(true)


func _cell_at(pos: Vector2) -> Vector3i:
	if pos.x < GameData.GRID_X or pos.x >= GameData.GRID_X + GameData.GRID_W:
		return Vector3i(-1, -1, -1)
	var col: int = int((pos.x - GameData.GRID_X) / GameData.TILE)
	for lane in range(2):
		var y0: float = float(GameData.LANE_Y[lane])
		if pos.y >= y0 and pos.y < y0 + GameData.GRID_H:
			var row: int = int((pos.y - y0) / GameData.TILE)
			if col >= 0 and col < GameData.COLS and row >= 0 and row < GameData.ROWS:
				return Vector3i(lane, col, row)
	return Vector3i(-1, -1, -1)


func _on_click(pos: Vector2) -> void:
	if overlay != "":
		_click_overlay(pos)
		return
	if screen == SCREEN_MENU:
		_click_menu(pos)
		return
	if sim == null:
		return
	if sim.game_over:
		if _result_rematch_rect().has_point(pos):
			sfx.play("click")
			_start_new_game()
		elif _result_menu_rect().has_point(pos):
			sfx.play("click")
			_back_to_menu()
		return

	if _speed_btn_rect().has_point(pos):
		_cycle_speed()
		return
	if _pause_btn_rect().has_point(pos):
		sfx.play("click")
		_open_overlay("pause")
		return
	if _help_btn_rect().has_point(pos):
		sfx.play("click")
		_open_help(false)
		return
	if _mute_btn_rect().has_point(pos):
		_toggle_mute()
		return
	if _menu_btn_rect().has_point(pos):
		sfx.play("click")
		_back_to_menu()
		return

	var cards: Array = _tower_card_rects()
	for i in range(cards.size()):
		if (cards[i] as Rect2).has_point(pos):
			_select_build(str(GameData.TOWER_ORDER[i]))
			return
	var sends: Array = _send_card_rects()
	for i in range(sends.size()):
		if (sends[i] as Rect2).has_point(pos):
			_try_send(str(GameData.UNIT_ORDER[i]))
			return

	var tw = _selected_tower()
	if tw != null and tw.side == GameData.SIDE_PLAYER:
		if _upgrade_btn_rect().has_point(pos):
			_upgrade_selected()
			return
		if _sell_btn_rect().has_point(pos):
			_sell_selected()
			return

	var cell: Vector3i = _cell_at(pos)
	if cell.x < 0:
		return
	if selected_build != "" and cell.x == GameData.SIDE_PLAYER:
		var existing = sim.get_tower_at(GameData.SIDE_PLAYER, cell.y, cell.z)
		if existing != null:
			_select_tower(existing.id)
			return
		var err: String = sim.try_build_tower(GameData.SIDE_PLAYER, cell.y, cell.z, selected_build)
		if err == "":
			_process_events(sim.drain_events())
		else:
			_toast(GameData.error_text(err), COL_RED)
			sfx.play("error")
		return
	var tw2 = sim.get_tower_at(cell.x, cell.y, cell.z)
	if tw2 != null:
		_select_tower(tw2.id)
	else:
		selected_tower_id = -1


func _on_right_click() -> void:
	if overlay != "":
		return
	if screen == SCREEN_BATTLE and sim != null and not sim.game_over:
		if selected_build != "":
			selected_build = ""
			sfx.play("click")
		elif selected_tower_id >= 0:
			selected_tower_id = -1
			sfx.play("click")


func _click_menu(pos: Vector2) -> void:
	for i in range(GameData.DIFFICULTY_ORDER.size()):
		if _menu_diff_rect(i).has_point(pos):
			_select_difficulty(str(GameData.DIFFICULTY_ORDER[i]))
			return
	if _menu_start_rect().has_point(pos):
		sfx.play("click")
		_start_new_game()
	elif _menu_help_rect().has_point(pos):
		sfx.play("click")
		_open_help(false)
	elif _menu_mute_rect().has_point(pos):
		_toggle_mute()
	elif _menu_quit_rect().has_point(pos):
		get_tree().quit()


func _click_overlay(pos: Vector2) -> void:
	if overlay == "tutorial":
		if _tutorial_next_rect().has_point(pos):
			_tutorial_advance()
		elif _tutorial_skip_rect().has_point(pos):
			_finish_tutorial()
	elif overlay == "help":
		if _help_close_rect().has_point(pos):
			sfx.play("click")
			_close_help()
	elif overlay == "pause":
		if _pause_resume_rect().has_point(pos):
			sfx.play("click")
			overlay = ""
		elif _pause_help_rect().has_point(pos):
			sfx.play("click")
			_open_help(true)
		elif _pause_restart_rect().has_point(pos):
			sfx.play("click")
			_start_new_game()
		elif _pause_menu_rect().has_point(pos):
			sfx.play("click")
			_back_to_menu()


# ---------------------------------------------------------------------------
# 遊戲流程／操作
# ---------------------------------------------------------------------------
func _select_difficulty(key: String) -> void:
	if GameData.DIFFICULTIES.has(key):
		difficulty_key = key
		sfx.play("click")


func _start_new_game() -> void:
	sim = Simulation.new()
	var seed_val: int = int(Time.get_ticks_usec() % 900000) + 1
	sim.new_game(difficulty_key, seed_val, "", true)
	screen = SCREEN_BATTLE
	selected_build = ""
	selected_tower_id = -1
	overlay = ""
	help_from_pause = false
	speed_index = 0
	sim_accum = 0.0
	effects.clear()
	floaters.clear()
	particles.clear()
	log_lines.clear()
	toast_text = ""
	toast_timer = 0.0
	shake_time = 0.0
	flash_time = 0.0
	tutorial_step = 0
	_add_log("守住上面防線，先爆對手基地就贏。", COL_PLAYER)
	if not tutorial_seen:
		overlay = "tutorial"


func _back_to_menu() -> void:
	screen = SCREEN_MENU
	sim = null
	selected_build = ""
	selected_tower_id = -1
	overlay = ""
	help_from_pause = false
	effects.clear()
	floaters.clear()
	particles.clear()
	log_lines.clear()
	toast_text = ""
	toast_timer = 0.0
	shake_time = 0.0
	flash_time = 0.0


func _open_overlay(name: String) -> void:
	overlay = name
	help_from_pause = false


func _open_help(from_pause: bool) -> void:
	help_from_pause = from_pause
	overlay = "help"


func _close_help() -> void:
	if help_from_pause:
		overlay = "pause"
	else:
		overlay = ""
	help_from_pause = false


func _tutorial_advance() -> void:
	sfx.play("click")
	tutorial_step += 1
	if tutorial_step >= 3:
		_finish_tutorial()


func _finish_tutorial() -> void:
	sfx.play("click")
	tutorial_seen = true
	tutorial_step = 0
	overlay = ""
	_save_settings()


func _toggle_mute() -> void:
	muted = not muted
	if sfx != null:
		sfx.set_muted(muted)
	_save_settings()
	if not muted and sfx != null:
		sfx.play("click")
	_toast("音效：%s" % ("開" if not muted else "關"), COL_MUTED)


func _cycle_speed() -> void:
	speed_index = (speed_index + 1) % SPEEDS.size()
	sfx.play("click")


func _select_build(key: String) -> void:
	selected_tower_id = -1
	if selected_build == key:
		selected_build = ""
	else:
		selected_build = key
	sfx.play("click")


func _select_tower(id: int) -> void:
	selected_tower_id = id
	selected_build = ""
	sfx.play("click")


func _selected_tower():
	if sim == null or selected_tower_id < 0:
		return null
	var tw = sim.get_tower(selected_tower_id)
	if tw == null:
		selected_tower_id = -1
	return tw


func _try_send(unit_key: String) -> void:
	if sim == null or sim.game_over or overlay != "":
		return
	var err: String = sim.try_send(GameData.SIDE_PLAYER, unit_key)
	if err == "":
		_process_events(sim.drain_events())
	else:
		_toast(GameData.error_text(err), COL_RED)
		sfx.play("error")


func _upgrade_selected() -> void:
	var tw = _selected_tower()
	if tw == null or tw.side != GameData.SIDE_PLAYER:
		return
	var err: String = sim.try_upgrade_tower(tw.id, GameData.SIDE_PLAYER)
	if err == "":
		_process_events(sim.drain_events())
	else:
		_toast(GameData.error_text(err), COL_RED)
		sfx.play("error")


func _sell_selected() -> void:
	var tw = _selected_tower()
	if tw == null or tw.side != GameData.SIDE_PLAYER:
		return
	var err: String = sim.try_sell_tower(tw.id, GameData.SIDE_PLAYER)
	if err == "":
		_process_events(sim.drain_events())
		selected_tower_id = -1
	else:
		_toast(GameData.error_text(err), COL_RED)
		sfx.play("error")


# ---------------------------------------------------------------------------
# 事件 → 視覺／音效／戰報
# ---------------------------------------------------------------------------
func _process_events(evs: Array) -> void:
	for ev in evs:
		var etype: String = str(ev.get("type", ""))
		match etype:
			"income":
				var side: int = int(ev["side"])
				var amount: int = int(ev["amount"])
				if side == GameData.SIDE_PLAYER:
					_add_floater(_base_px(0) + Vector2(0, -46), "+%d 金" % amount, COL_GOLD, 13)
					_add_ring(_base_px(0), 28.0, COL_GOLD, 0.45)
					sfx.play("income")
					_add_log("收入結算：+%d 金" % amount, COL_GOLD)
			"safe_wave":
				var count: int = int(ev["count"])
				sfx.play("safe_wave")
				for lane in range(2):
					_add_ring(_portal_px(lane), 34.0, COL_GOLD, 0.55)
				_add_log("保底波：每條線 +%d 隻幼怪（賞金減半）" % count, COL_GOLD)
			"build":
				var side: int = int(ev["side"])
				var pos: Vector2 = GameData.cell_center_px(side, int(ev["col"]), int(ev["row"]))
				var tcol: Color = GameData.TOWERS[str(ev["tower_type"])]["color"]
				_add_ring(pos, 30.0, tcol, 0.4)
				_spawn_particles(pos, tcol, 8)
				if side == GameData.SIDE_PLAYER:
					sfx.play("build")
					_add_log("起咗 %s" % str(GameData.TOWERS[str(ev["tower_type"])]["name"]), COL_TEXT)
			"upgrade":
				var side: int = int(ev["side"])
				var pos2: Vector2 = GameData.cell_center_px(side, int(ev["col"]), int(ev["row"]))
				_add_ring(pos2, 34.0, COL_GOLD, 0.55)
				_add_floater(pos2 + Vector2(0, -22), "Lv.%d" % int(ev["level"]), COL_GOLD, 13)
				_spawn_particles(pos2, COL_GOLD, 10)
				if side == GameData.SIDE_PLAYER:
					sfx.play("upgrade")
					_add_log("%s 升到 Lv.%d" % [str(GameData.TOWERS[str(ev["tower_type"])]["name"]), int(ev["level"])], COL_GOLD)
			"sell":
				var side: int = int(ev["side"])
				var pos3: Vector2 = GameData.cell_center_px(side, int(ev["col"]), int(ev["row"]))
				_add_ring(pos3, 26.0, COL_MUTED, 0.35)
				_add_floater(pos3 + Vector2(0, -18), "+%d 金" % int(ev["refund"]), COL_GOLD, 13)
				if side == GameData.SIDE_PLAYER:
					sfx.play("sell")
					_add_log("賣咗 %s，退 +%d 金" % [str(GameData.TOWERS[str(ev["tower_type"])]["name"]), int(ev["refund"])], COL_MUTED)
			"send":
				var side: int = int(ev["side"])
				var lane: int = int(ev["lane"])
				var ucol: Color = GameData.UNITS[str(ev["unit_type"])]["color"]
				_add_ring(_portal_px(lane), 24.0, ucol, 0.35)
				if side == GameData.SIDE_PLAYER:
					sfx.play("send")
					_add_log("派出 %s（收入 +%d）" % [str(GameData.UNITS[str(ev["unit_type"])]["name"]), int(ev["income_gain"])], COL_PLAYER)
			"shot":
				var lane2: int = int(ev["lane"])
				var from: Vector2 = GameData.lane_to_px(lane2, float(ev["from_x"]), float(ev["from_y"]))
				var to: Vector2 = GameData.lane_to_px(lane2, float(ev["x"]), float(ev["y"]))
				var ttype: String = str(ev["tower_type"])
				var scol: Color = GameData.TOWERS[ttype]["color"]
				var dur: float = 0.28 if ttype == "cannon" else 0.12
				effects.append({
					"kind": "shot", "t": 0.0, "dur": dur,
					"from": from, "to": to, "color": scol, "tower_type": ttype,
				})
				if int(ev["side"]) == GameData.SIDE_PLAYER:
					match ttype:
						"arrow": sfx.play("shot_arrow")
						"cannon": sfx.play("shot_cannon")
						"frost": sfx.play("shot_frost")
						"watcher": sfx.play("shot_watcher")
			"kill":
				var lane3: int = int(ev["lane"])
				var kpos: Vector2 = GameData.lane_to_px(lane3, float(ev["x"]), float(ev["y"]))
				var kcol: Color = GameData.UNITS[str(ev["unit_type"])]["color"]
				_add_ring(kpos, 16.0, kcol, 0.3)
				_spawn_particles(kpos, kcol, 6)
				_add_floater(kpos + Vector2(0, -12), "+%d" % int(ev["bounty"]), COL_GOLD, 11)
				if int(ev["side"]) == GameData.SIDE_PLAYER:
					sfx.play("kill")
			"leak":
				var lane4: int = int(ev["lane"])
				var lpos: Vector2 = GameData.lane_to_px(lane4, 0.0, float(ev["y"]))
				var dmg: int = int(ev["damage"])
				_add_ring(lpos, 34.0, COL_RED, 0.5)
				_add_floater(lpos + Vector2(0, -30), "-%d HP" % dmg, COL_RED, 14)
				if lane4 == GameData.SIDE_PLAYER:
					shake_time = 0.4
					flash_time = 0.32
					sfx.play("leak")
					_add_log("漏怪！我方基地 -%d HP" % dmg, COL_RED)
				else:
					sfx.play("enemy_leak")
					_add_log("對手漏怪：對手基地 -%d HP" % dmg, COL_GREEN)
			"siege_hit":
				var side4: int = int(ev["lane"])
				var hitpos: Vector2 = GameData.cell_center_px(side4, int(ev["col"]), int(ev["row"]))
				_add_ring(hitpos, 18.0, COL_ORANGE, 0.25)
				_spawn_particles(hitpos, COL_ORANGE, 3)
				if side4 == GameData.SIDE_PLAYER:
					sfx.play("siege")
			"tower_destroyed":
				var side5: int = int(ev["side"])
				var dpos: Vector2 = GameData.cell_center_px(side5, int(ev["col"]), int(ev["row"]))
				_add_ring(dpos, 44.0, COL_RED, 0.55)
				_spawn_particles(dpos, COL_ORANGE, 16)
				_add_floater(dpos + Vector2(0, -20), "被拆！", COL_RED, 14)
				if int(ev["tower_id"]) == selected_tower_id:
					selected_tower_id = -1
				sfx.play("tower_down")
				var tname: String = str(GameData.TOWERS[str(ev["tower_type"])]["name"])
				if side5 == GameData.SIDE_PLAYER:
					shake_time = maxf(shake_time, 0.35)
					_add_log("我方 %s 被拆！" % tname, COL_RED)
				else:
					_add_log("對手 %s 被拆！" % tname, COL_GREEN)
			"game_over":
				selected_build = ""
				var winner: int = int(ev["winner"])
				if winner == Simulation.SIDE_PLAYER:
					sfx.play("victory")
					_add_log("勝利！對手基地已摧毀。", COL_GOLD)
				elif winner == Simulation.SIDE_AI:
					sfx.play("defeat")
					_add_log("戰敗…我方基地已失守。", COL_RED)
				else:
					sfx.play("draw")
					_add_log("平手。", COL_GOLD)


func _add_ring(pos: Vector2, radius: float, color: Color, dur: float) -> void:
	effects.append({"kind": "ring", "t": 0.0, "dur": dur, "pos": pos, "radius": radius, "color": color})


func _add_floater(pos: Vector2, text: String, color: Color, size: int) -> void:
	floaters.append({"pos": pos, "text": text, "color": color, "size": size, "t": 0.0, "dur": 0.9})


func _spawn_particles(pos: Vector2, color: Color, count: int) -> void:
	var cap: int = 220
	if particles.size() + count > cap:
		return
	for i in range(count):
		var ang: float = float(i) * TAU / float(maxi(1, count)) + float(particles.size() % 7) * 0.3
		var spd: float = 35.0 + float((i * 13 + particles.size()) % 45)
		particles.append({
			"pos": pos,
			"vel": Vector2(cos(ang), sin(ang)) * spd,
			"color": color,
			"size": 2.0 + float(i % 3),
			"t": 0.0,
			"dur": 0.45 + float(i % 4) * 0.08,
		})


func _add_log(text: String, color: Color) -> void:
	log_lines.insert(0, {"text": text, "color": color})
	while log_lines.size() > LOG_MAX:
		log_lines.pop_back()


func _toast(text: String, color: Color) -> void:
	toast_text = text
	toast_color = color
	toast_timer = 2.0


func _portal_px(lane: int) -> Vector2:
	return GameData.lane_to_px(lane, float(GameData.COLS) + 0.35, float(GameData.SPAWN_Y))


func _base_px(lane: int) -> Vector2:
	return Vector2(62.0, float(GameData.LANE_Y[lane]) + float(GameData.SPAWN_Y) * GameData.TILE)


# ---------------------------------------------------------------------------
# 矩形 helper（亦俾 UI 測試用）
# ---------------------------------------------------------------------------
func _menu_diff_rect(i: int) -> Rect2:
	return Rect2(120.0 + float(i) * 360.0, 180.0, 320.0, 200.0)


func _menu_start_rect() -> Rect2:
	return Rect2(470.0, 410.0, 340.0, 54.0)


func _menu_help_rect() -> Rect2:
	return Rect2(470.0, 478.0, 164.0, 38.0)


func _menu_mute_rect() -> Rect2:
	return Rect2(646.0, 478.0, 164.0, 38.0)


func _menu_quit_rect() -> Rect2:
	return Rect2(1080.0, 664.0, 160.0, 36.0)


func _speed_btn_rect() -> Rect2:
	return Rect2(956.0, 6.0, 54.0, 32.0)


func _pause_btn_rect() -> Rect2:
	return Rect2(1012.0, 6.0, 54.0, 32.0)


func _help_btn_rect() -> Rect2:
	return Rect2(1068.0, 6.0, 54.0, 32.0)


func _mute_btn_rect() -> Rect2:
	return Rect2(1124.0, 6.0, 54.0, 32.0)


func _menu_btn_rect() -> Rect2:
	return Rect2(1180.0, 6.0, 88.0, 32.0)


func _tower_card_rects() -> Array:
	var out: Array = []
	for i in range(GameData.TOWER_ORDER.size()):
		out.append(Rect2(10.0 + float(i) * 104.0, 576.0, 100.0, 126.0))
	return out


func _send_card_rects() -> Array:
	var out: Array = []
	for i in range(GameData.UNIT_ORDER.size()):
		out.append(Rect2(432.0 + float(i) * 92.0, 576.0, 88.0, 126.0))
	return out


func _info_card_rect() -> Rect2:
	return Rect2(896.0, 574.0, 374.0, 130.0)


func _upgrade_btn_rect() -> Rect2:
	return Rect2(906.0, 664.0, 172.0, 32.0)


func _sell_btn_rect() -> Rect2:
	return Rect2(1088.0, 664.0, 172.0, 32.0)


func _tutorial_next_rect() -> Rect2:
	return Rect2(760.0, 438.0, 170.0, 40.0)


func _tutorial_skip_rect() -> Rect2:
	return Rect2(350.0, 438.0, 130.0, 40.0)


func _help_close_rect() -> Rect2:
	return Rect2(540.0, 606.0, 200.0, 40.0)


func _pause_resume_rect() -> Rect2:
	return Rect2(480.0, 290.0, 320.0, 44.0)


func _pause_help_rect() -> Rect2:
	return Rect2(480.0, 342.0, 320.0, 44.0)


func _pause_restart_rect() -> Rect2:
	return Rect2(480.0, 394.0, 320.0, 44.0)


func _pause_menu_rect() -> Rect2:
	return Rect2(480.0, 446.0, 320.0, 44.0)


func _result_rematch_rect() -> Rect2:
	return Rect2(390.0, 540.0, 240.0, 46.0)


func _result_menu_rect() -> Rect2:
	return Rect2(650.0, 540.0, 240.0, 46.0)


# ---------------------------------------------------------------------------
# 繪圖 helper
# ---------------------------------------------------------------------------
func _text(s: String, x: float, baseline_y: float, size: int, color: Color) -> void:
	draw_string(font, Vector2(x, baseline_y), s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, color)


func _text_center_at(s: String, cx: float, baseline_y: float, size: int, color: Color) -> void:
	var w: float = font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x
	draw_string(font, Vector2(cx - w * 0.5, baseline_y), s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, color)


func _text_center_in(s: String, rect: Rect2, baseline_y: float, size: int, color: Color) -> void:
	var cx: float = rect.position.x + rect.size.x * 0.5
	_text_center_at(s, cx, baseline_y, size, color)


func _text_right(s: String, right_x: float, baseline_y: float, size: int, color: Color) -> void:
	var w: float = font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x
	draw_string(font, Vector2(right_x - w, baseline_y), s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, color)


func _draw_button(rect: Rect2, label: String, base: Color, hovered: bool, enabled: bool = true, text_size: int = 16, text_color: Color = Color.WHITE) -> void:
	var bg: Color = base if enabled else Color("#2a3040")
	if hovered and enabled:
		bg = bg.lightened(0.12)
	draw_rect(rect, bg)
	draw_rect(rect, Color(1, 1, 1, 0.12) if enabled else Color(1, 1, 1, 0.05), false, 1.5)
	var baseline: float = rect.position.y + rect.size.y * 0.5 + float(text_size) * 0.36
	_text_center_in(label, rect, baseline, text_size, text_color if enabled else COL_MUTED)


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


func _draw_motes() -> void:
	for m in motes:
		var alpha: float = 0.055 + 0.035 * sin(anim_time * 0.8 + float(m["phase"]))
		draw_circle(Vector2(float(m["x"]), float(m["y"])), float(m["r"]), Color(0.65, 0.8, 1.0, alpha))


# ---------------------------------------------------------------------------
# 主 _draw
# ---------------------------------------------------------------------------
func _draw() -> void:
	draw_rect(Rect2(0, 0, 1280, 720), COL_BG)
	_draw_motes()
	if screen == SCREEN_MENU:
		_draw_menu()
		if overlay == "help":
			_draw_help_overlay()
		return
	_draw_battle()


# ---------------------------------------------------------------------------
# Menu
# ---------------------------------------------------------------------------
func _draw_menu() -> void:
	draw_circle(Vector2(180, 600), 260.0, Color(0.2, 0.55, 1.0, 0.05))
	draw_circle(Vector2(1120, 160), 230.0, Color(1.0, 0.35, 0.45, 0.05))
	draw_line(Vector2(280, 158), Vector2(1000, 158), Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.25), 1.0)

	_text_center_at("LANE TOWER WARS", 640, 104, 48, COL_GOLD)
	_text_center_at("奇幻迷宮塔防 · 上下雙線 · 12 分鐘純技術對決", 640, 140, 16, COL_MUTED)

	for i in range(GameData.DIFFICULTY_ORDER.size()):
		var key: String = str(GameData.DIFFICULTY_ORDER[i])
		var d: Dictionary = GameData.DIFFICULTIES[key]
		var r: Rect2 = _menu_diff_rect(i)
		var selected: bool = difficulty_key == key
		var hovered: bool = r.has_point(hover_pos)
		var bg: Color = COL_PANEL_LIGHT if selected else COL_PANEL
		if hovered:
			bg = bg.lightened(0.06)
		draw_rect(r, bg)
		var border: Color = COL_GOLD if selected else (COL_BORDER.lightened(0.25) if hovered else COL_BORDER)
		draw_rect(r, border, false, 3.0 if selected else 1.5)
		var cx: float = r.position.x + r.size.x * 0.5
		if selected:
			_text_center_at("已選擇", cx, r.position.y + 22, 11, COL_GOLD)
		_text_center_at(str(d["name"]), cx, r.position.y + 56, 26, COL_GOLD if selected else COL_TEXT)
		_text_center_at(str(d["tagline"]), cx, r.position.y + 82, 13, COL_MUTED)
		var lines: Array = _wrap_text(str(d["desc"]), 286.0, 11)
		var ly: float = r.position.y + 106.0
		for j in range(mini(3, lines.size())):
			_text_center_at(str(lines[j]), cx, ly, 11, COL_TEXT)
			ly += 16.0
		_text_center_at(_diff_policy_summary(key), cx, r.position.y + 178, 10, COL_MUTED)

	var sr: Rect2 = _menu_start_rect()
	_draw_button(sr, "開始遊戲（Enter）", Color("#2f6f4f"), sr.has_point(hover_pos), true, 20, Color("#f4ffe9"))
	var hr: Rect2 = _menu_help_rect()
	_draw_button(hr, "操作／規則 (H)", Color("#3c4f7a"), hr.has_point(hover_pos), true, 13)
	var mr: Rect2 = _menu_mute_rect()
	_draw_button(mr, "音效：%s (M)" % ("開" if not muted else "關"), Color("#3c4f7a"), mr.has_point(hover_pos), true, 13)

	var hp := Rect2(150, 536, 980, 104)
	draw_rect(hp, Color(0.07, 0.1, 0.18, 0.92))
	draw_rect(hp, COL_BORDER, false, 1.5)
	_text("玩法速覽", 168, 556, 12, COL_GOLD)
	var quick: Array = [
		"• 連續即時：怪由右邊傳送門行去左邊基地；起塔拉長路線，塔越多時間輸出。",
		"• 起塔：Q/W/E/R 揀塔卡 → 撳上面防線空格；唔可以封死路線。U 升級、X 賣塔（只限未升級）。",
		"• 出兵：1–5 隨時派怪打對手；每次永久加收入，每 20 秒結算；每 45 秒雙方保底波。",
		"• 先爆對手基地贏；12 分鐘到比 HP → 擊殺 → 收入。冇解鎖、冇數值成長 — 純技術。",
	]
	var qy: float = 577.0
	for line in quick:
		_text(str(line), 168, qy, 11, COL_TEXT)
		qy += 17.0

	var qr: Rect2 = _menu_quit_rect()
	_draw_button(qr, "離開遊戲", Color("#3c3548"), qr.has_point(hover_pos), true, 13)
	_text(VERSION + " · 參考 line-TD 規則重製", 20, 706, 10, COL_MUTED)


func _diff_policy_summary(key: String) -> String:
	match key:
		"easy":
			return "AI：散塔 4 · 唔用哨塔 · 隨時派小兵"
		"normal":
			return "AI：S 迷宮 14 塔 · 結算前 4 秒爆發"
		"hard":
			return "AI：深迷宮 18 塔 · 混合兵種 · 爆發前 3 秒"
	return ""


# ---------------------------------------------------------------------------
# Battle
# ---------------------------------------------------------------------------
func _draw_battle() -> void:
	draw_circle(Vector2(160, 190), 150.0, Color(0.2, 0.6, 1.0, 0.04))
	draw_circle(Vector2(1120, 410), 170.0, Color(1.0, 0.3, 0.4, 0.04))
	if sim == null:
		return

	_draw_lane(0)
	_draw_lane(1)
	_draw_effects()
	_draw_particles()
	_draw_floaters()
	_draw_hud()
	_draw_lane_headers()
	_draw_bottom_panel()

	if flash_time > 0.0:
		draw_rect(Rect2(0, 0, 1280, 720), Color(1.0, 0.15, 0.2, 0.22 * flash_time))
	if shake_time > 0.0:
		draw_rect(Rect2(0, 0, 1280, 720), Color(1.0, 0.2, 0.2, 0.45 * shake_time), false, 8.0)

	if overlay == "" and not sim.game_over:
		_draw_tooltip()
	_draw_toast()

	if overlay == "tutorial":
		_draw_tutorial_overlay()
	elif overlay == "help":
		_draw_help_overlay()
	elif overlay == "pause" and not sim.game_over:
		_draw_pause_overlay()
	if sim.game_over:
		_draw_result_overlay()


func _draw_lane(lane: int) -> void:
	var ly: float = float(GameData.LANE_Y[lane])
	var grid_rect: Rect2 = GameData.grid_rect(lane)
	draw_rect(Rect2(0, ly, 1280, GameData.GRID_H), Color("#0f1628"))

	for row in range(GameData.ROWS):
		for col in range(GameData.COLS):
			var cr := Rect2(GameData.GRID_X + float(col) * GameData.TILE, ly + float(row) * GameData.TILE, GameData.TILE, GameData.TILE)
			var shade: Color
			if (col + row) % 2 == 0:
				shade = Color("#17233d") if lane == 0 else Color("#251f38")
			else:
				shade = Color("#1a2846") if lane == 0 else Color("#2a2340")
			if GameData.is_no_build(col, row):
				shade = Color("#311f2b") if lane == 0 else Color("#33202e")
			var inner: Rect2 = cr.grow(-1.5)
			draw_rect(inner, shade)
			draw_rect(inner, Color(0.3, 0.4, 0.6, 0.15), false, 1.0)
			if GameData.is_no_build(col, row):
				draw_line(cr.position + Vector2(7, 7), cr.end - Vector2(7, 7), Color(1, 0.35, 0.4, 0.12), 1.0)
				draw_line(Vector2(cr.end.x - 7, cr.position.y + 7), Vector2(cr.position.x + 7, cr.end.y - 7), Color(1, 0.35, 0.4, 0.12), 1.0)

	_draw_flow_arrows(lane)

	var hover_here: bool = hover_cell.x == lane and hover_cell.y >= 0 and hover_cell.z >= 0
	if hover_here:
		var hcr := Rect2(GameData.GRID_X + float(hover_cell.y) * GameData.TILE, ly + float(hover_cell.z) * GameData.TILE, GameData.TILE, GameData.TILE).grow(-1.5)
		draw_rect(hcr, Color(1, 1, 1, 0.07))
		draw_rect(hcr, Color(1, 1, 1, 0.3), false, 1.2)

	# 起塔預覽
	if lane == GameData.SIDE_PLAYER and selected_build != "" and hover_here:
		var hc: int = hover_cell.y
		var hr: int = hover_cell.z
		var pre: Dictionary = sim.preview_build(GameData.SIDE_PLAYER, hc, hr, selected_build)
		var ok: bool = bool(pre.get("ok", false))
		var center: Vector2 = GameData.cell_center_px(GameData.SIDE_PLAYER, hc, hr)
		var rng_px: float = GameData.tower_range(selected_build, 1) * GameData.TILE
		var pcol: Color = COL_GREEN if ok else COL_RED
		draw_circle(center, rng_px, Color(pcol.r, pcol.g, pcol.b, 0.06))
		draw_arc(center, rng_px, 0, TAU, 48, Color(pcol.r, pcol.g, pcol.b, 0.5), 1.5, true)
		var pcr := Rect2(GameData.GRID_X + float(hc) * GameData.TILE, ly + float(hr) * GameData.TILE, GameData.TILE, GameData.TILE).grow(-2.0)
		draw_rect(pcr, Color(pcol.r, pcol.g, pcol.b, 0.28))
		draw_rect(pcr, pcol, false, 2.5)
		if ok and int(pre.get("path_len", 0)) > 0:
			var label: String = "%d 格" % int(pre["path_len"])
			var lw: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10).x
			var lpos := Vector2(center.x - lw * 0.5, center.y - 24.0)
			draw_rect(Rect2(lpos.x - 4, lpos.y - 11, lw + 8, 15), Color(0.04, 0.06, 0.1, 0.82))
			draw_string(font, lpos, label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10, COL_GREEN)

	# 選中塔射程
	if selected_tower_id >= 0:
		var st = sim.get_tower(selected_tower_id)
		if st != null and st.side == lane:
			var sc: Vector2 = GameData.cell_center_px(st.side, st.col, st.row)
			var srange: float = GameData.tower_range(st.type_key, st.level) * GameData.TILE
			draw_circle(sc, srange, Color(1, 1, 1, 0.045))
			draw_arc(sc, srange, 0, TAU, 48, Color(1, 1, 1, 0.38), 1.5, true)
			if st.type_key == "watcher":
				var dr: float = GameData.tower_detect(st.type_key) * GameData.TILE
				draw_arc(sc, dr, 0, TAU, 48, Color(COL_PURPLE.r, COL_PURPLE.g, COL_PURPLE.b, 0.45), 1.2, true)

	_draw_base(lane)
	_draw_portal(lane)

	for tw in sim.towers[lane]:
		_draw_tower(tw)
	for c in sim.creeps[lane]:
		if c.alive:
			_draw_creep(lane, c)

	draw_rect(grid_rect, COL_BORDER, false, 1.5)


func _draw_flow_arrows(lane: int) -> void:
	var dist: Array = sim.flow_dists[lane]
	if dist.is_empty():
		return
	var ly: float = float(GameData.LANE_Y[lane])
	var acol: Color = COL_PLAYER if lane == 0 else COL_AI
	var alpha: float = 0.20 if lane == 0 else 0.15
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for row in range(GameData.ROWS):
		for col in range(GameData.COLS):
			var idx: int = row * GameData.COLS + col
			if bool(sim.occupied[lane][idx]):
				continue
			var d: int = int(dist[idx])
			if d >= GameData.INF:
				continue
			var best := Vector2i(-99, -99)
			var best_d: int = d
			for dd in dirs:
				var nc: int = col + dd.x
				var nr: int = row + dd.y
				if nc < 0 or nc >= GameData.COLS or nr < 0 or nr >= GameData.ROWS:
					continue
				var nd: int = int(dist[nr * GameData.COLS + nc])
				if nd < best_d:
					best_d = nd
					best = dd
			if best.x == -99:
				continue
			var c := Vector2(GameData.GRID_X + (float(col) + 0.5) * GameData.TILE, ly + (float(row) + 0.5) * GameData.TILE)
			var dir := Vector2(float(best.x), float(best.y))
			var perp := Vector2(-dir.y, dir.x)
			var tip: Vector2 = c + dir * 7.0
			var b1: Vector2 = c - dir * 2.0 + perp * 4.0
			var b2: Vector2 = c - dir * 2.0 - perp * 4.0
			draw_colored_polygon(PackedVector2Array([tip, b1, b2]), Color(acol.r, acol.g, acol.b, alpha))


func _draw_base(lane: int) -> void:
	var p: Vector2 = _base_px(lane)
	var col: Color = COL_PLAYER if lane == 0 else COL_AI
	var hp: int = int(sim.base_hp[lane])
	var ratio: float = clampf(float(hp) / float(GameData.BASE_HP), 0.0, 1.0)
	var pulse: float = 0.5 + 0.5 * sin(anim_time * 4.0 + float(lane))
	draw_circle(p, 40.0, Color(col.r, col.g, col.b, 0.06 + 0.05 * pulse))
	draw_circle(p + Vector2(0, 26), 24.0, Color(0, 0, 0, 0.3))
	# 城堡主體
	draw_rect(Rect2(p.x - 21, p.y - 10, 42, 34), Color("#343e5c"))
	draw_rect(Rect2(p.x - 21, p.y - 10, 42, 34), col, false, 2.0)
	# 城垛
	for k in range(3):
		var bx: float = p.x - 21.0 + float(k) * 16.0
		draw_rect(Rect2(bx, p.y - 19, 10, 9), Color("#414d70"))
	# 塔樓
	draw_rect(Rect2(p.x - 27, p.y - 28, 11, 18), Color("#414d70"))
	draw_rect(Rect2(p.x + 16, p.y - 28, 11, 18), Color("#414d70"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(p.x - 29, p.y - 28), Vector2(p.x - 14, p.y - 28), Vector2(p.x - 21.5, p.y - 40),
	]), col)
	draw_colored_polygon(PackedVector2Array([
		Vector2(p.x + 14, p.y - 28), Vector2(p.x + 29, p.y - 28), Vector2(p.x + 21.5, p.y - 40),
	]), col)
	# 大門
	draw_rect(Rect2(p.x - 6, p.y + 6, 12, 18), Color("#101627"))
	# 能量核心
	draw_circle(Vector2(p.x, p.y - 1), 6.0 + pulse, col)
	draw_circle(Vector2(p.x, p.y - 1), 2.6, Color(1, 1, 1, 0.85))
	# HP 條
	draw_rect(Rect2(p.x - 27, p.y + 42, 54, 7), Color("#080d18"))
	var hpc: Color = COL_GREEN if ratio > 0.5 else (COL_GOLD if ratio > 0.25 else COL_RED)
	draw_rect(Rect2(p.x - 27, p.y + 42, 54.0 * ratio, 7), hpc)
	draw_rect(Rect2(p.x - 27, p.y + 42, 54, 7), Color(1, 1, 1, 0.18), false, 1.0)


func _draw_portal(lane: int) -> void:
	var p: Vector2 = _portal_px(lane)
	var col: Color = COL_AI if lane == 0 else COL_PLAYER
	var pulse: float = 0.5 + 0.5 * sin(anim_time * 3.0 + float(lane) * 1.7)
	draw_circle(p, 27.0 + pulse * 2.0, Color(col.r, col.g, col.b, 0.08))
	draw_arc(p, 22.0, 0, TAU, 30, Color(col.r, col.g, col.b, 0.85), 2.5, true)
	draw_arc(p, 15.0, anim_time * 1.6, anim_time * 1.6 + PI * 1.3, 20, Color(col.r, col.g, col.b, 0.65), 2.0, true)
	draw_arc(p, 9.0, -anim_time * 2.1, -anim_time * 2.1 + PI * 1.2, 16, Color(1, 1, 1, 0.45), 1.5, true)
	draw_circle(p, 4.0 + pulse, Color(col.r, col.g, col.b, 0.9))


func _draw_tower(tw) -> void:
	var c: Vector2 = GameData.cell_center_px(tw.side, tw.col, tw.row)
	var tdef: Dictionary = GameData.TOWERS[tw.type_key]
	var col: Color = tdef["color"]
	var selected: bool = tw.id == selected_tower_id

	draw_circle(c + Vector2(0, 7), 19.0, Color(0, 0, 0, 0.3))
	draw_circle(c, 17.0, Color("#2a3146"))
	draw_arc(c, 17.0, 0, TAU, 24, Color(col.r, col.g, col.b, 0.85), 2.0, true)

	match str(tw.type_key):
		"arrow":
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(0, -15), c + Vector2(10, 4), c + Vector2(0, 12), c + Vector2(-10, 4),
			]), col)
			draw_line(c + Vector2(0, -9), c + Vector2(0, 10), Color(1, 1, 1, 0.75), 2.0)
			draw_line(c + Vector2(-6, -1), c + Vector2(0, -9), Color(1, 1, 1, 0.55), 1.5)
			draw_line(c + Vector2(6, -1), c + Vector2(0, -9), Color(1, 1, 1, 0.55), 1.5)
		"cannon":
			draw_line(c + Vector2(2, 0), c + Vector2(-22, 0), Color("#1d2335"), 8.0)
			draw_line(c + Vector2(2, 0), c + Vector2(-20, 0), col, 5.0)
			draw_circle(c + Vector2(-21, 0), 4.5, Color("#1d2335"))
			draw_circle(c, 9.5, Color("#3b3f55"))
			draw_circle(c, 7.5, col)
			draw_circle(c, 3.0, Color("#151a29"))
		"frost":
			var pts := PackedVector2Array()
			for i in range(6):
				var ang: float = float(i) * TAU / 6.0 - PI / 6.0
				pts.append(c + Vector2(cos(ang), sin(ang)) * 13.0)
			draw_colored_polygon(pts, Color(col.r, col.g, col.b, 0.92))
			draw_line(c + Vector2(-8, 0), c + Vector2(8, 0), Color(1, 1, 1, 0.85), 2.0)
			draw_line(c + Vector2(0, -8), c + Vector2(0, 8), Color(1, 1, 1, 0.85), 2.0)
			draw_line(c + Vector2(-5.5, -5.5), c + Vector2(5.5, 5.5), Color(1, 1, 1, 0.55), 1.5)
			draw_line(c + Vector2(5.5, -5.5), c + Vector2(-5.5, 5.5), Color(1, 1, 1, 0.55), 1.5)
		"watcher":
			# 眼睛形哨塔
			var eye := PackedVector2Array([
				c + Vector2(-13, 0), c + Vector2(0, -8), c + Vector2(13, 0), c + Vector2(0, 8),
			])
			draw_colored_polygon(eye, Color(col.r, col.g, col.b, 0.9))
			draw_circle(c, 5.0, Color("#151a29"))
			draw_circle(c, 3.0, col.lightened(0.25))
			draw_line(c + Vector2(0, -8), c + Vector2(0, -17), Color(col.r, col.g, col.b, 0.9), 2.0)
			draw_circle(c + Vector2(0, -18), 2.5, col.lightened(0.3))

	if tw.level >= 2:
		draw_arc(c, 20.5, 0, TAU, 28, COL_GOLD, 1.5, true)
	for i in range(tw.level):
		var px: float = c.x + (float(i) - float(tw.level - 1) * 0.5) * 10.0
		draw_circle(Vector2(px, c.y - 25.0), 2.8, COL_GOLD)
		draw_arc(Vector2(px, c.y - 25.0), 2.8, 0, TAU, 12, Color("#5a4210"), 1.0, true)

	var hp_ratio: float = clampf(float(tw.hp) / maxf(1.0, float(tw.max_hp)), 0.0, 1.0)
	if hp_ratio < 0.999:
		var bar := Rect2(c.x - 16, c.y - 20.0, 32, 4)
		draw_rect(bar.grow(1.0), Color(0.03, 0.05, 0.09, 0.85))
		draw_rect(Rect2(bar.position.x, bar.position.y, 32.0 * hp_ratio, 4), COL_ORANGE if hp_ratio > 0.35 else COL_RED)

	if selected:
		draw_arc(c, 22.0, 0, TAU, 28, COL_GOLD, 2.5, true)


func _draw_creep(lane: int, c) -> void:
	var p: Vector2 = GameData.lane_to_px(lane, c.x, c.y)
	var def: Dictionary = GameData.UNITS[c.type_key]
	var r: float = float(def["radius"])
	var traits: Array = def["traits"]
	var hidden: bool = traits.has("invisible") and not c.revealed
	var base_col: Color = def["color"]
	var tint: Color = Color(0.5, 0.9, 1.0) if c.owner_side == 0 else (Color(1.0, 0.48, 0.5) if c.owner_side == 1 else Color(0.8, 0.85, 0.95))
	var col: Color = base_col.lerp(tint, 0.22)

	if hidden:
		var shimmer: float = 0.5 + 0.5 * sin(anim_time * 5.0 + float(c.id))
		draw_arc(p, r * 0.85, 0, TAU, 16, Color(0.75, 0.65, 1.0, 0.10 + 0.10 * shimmer), 1.5, true)
		draw_circle(p, 2.0, Color(0.8, 0.7, 1.0, 0.16))
		return

	draw_circle(p + Vector2(0, r * 0.55), r * 0.9, Color(0, 0, 0, 0.25))

	match str(c.type_key):
		"grunt":
			draw_circle(p, r, col)
			draw_colored_polygon(PackedVector2Array([p + Vector2(-r * 0.7, -r * 0.6), p + Vector2(-r * 0.2, -r * 1.25), p + Vector2(-r * 0.05, -r * 0.7)]), col.darkened(0.15))
			draw_colored_polygon(PackedVector2Array([p + Vector2(r * 0.7, -r * 0.6), p + Vector2(r * 0.2, -r * 1.25), p + Vector2(r * 0.05, -r * 0.7)]), col.darkened(0.15))
			draw_arc(p, r, 0, TAU, 16, Color("#172018"), 2.0, true)
			draw_circle(p + Vector2(-r * 0.38, -r * 0.12), r * 0.2, Color(1, 1, 1, 0.85))
			draw_circle(p + Vector2(r * 0.12, -r * 0.12), r * 0.2, Color(1, 1, 1, 0.85))
		"runner":
			draw_colored_polygon(PackedVector2Array([
				p + Vector2(-r * 1.3, 0), p + Vector2(r * 0.75, -r * 0.8), p + Vector2(r * 0.4, 0), p + Vector2(r * 0.75, r * 0.8),
			]), col)
			draw_line(p + Vector2(r * 0.8, -r * 0.3), p + Vector2(r * 1.5, -r * 0.3), Color(col.r, col.g, col.b, 0.35), 2.0)
			draw_line(p + Vector2(r * 0.8, r * 0.3), p + Vector2(r * 1.5, r * 0.3), Color(col.r, col.g, col.b, 0.35), 2.0)
			draw_circle(p + Vector2(-r * 0.35, -r * 0.15), r * 0.16, Color(1, 1, 1, 0.9))
		"brute":
			var pts := PackedVector2Array()
			for i in range(6):
				var ang: float = float(i) * TAU / 6.0 + PI / 6.0
				pts.append(p + Vector2(cos(ang), sin(ang)) * r)
			draw_colored_polygon(pts, col)
			draw_arc(p, r, 0, TAU, 20, Color("#2a1720"), 2.5, true)
			draw_colored_polygon(PackedVector2Array([
				p + Vector2(0, -r * 0.55), p + Vector2(r * 0.55, 0), p + Vector2(0, r * 0.55), p + Vector2(-r * 0.55, 0),
			]), Color(0.15, 0.1, 0.16, 0.55))
			draw_circle(p + Vector2(-r * 0.3, -r * 0.1), r * 0.16, Color(1, 1, 1, 0.8))
		"shade":
			var body := PackedVector2Array([
				p + Vector2(-r * 0.85, r * 0.2), p + Vector2(-r * 0.6, -r * 0.85), p + Vector2(0, -r * 1.1),
				p + Vector2(r * 0.65, -r * 0.7), p + Vector2(r * 0.85, r * 0.2), p + Vector2(r * 0.4, r * 0.9),
				p + Vector2(0, r * 0.55), p + Vector2(-r * 0.45, r * 0.95),
			])
			draw_colored_polygon(body, Color(col.r, col.g, col.b, 0.82))
			draw_arc(p, r * 0.95, 0, TAU, 18, Color(0.85, 0.78, 1.0, 0.5), 1.5, true)
			draw_circle(p + Vector2(-r * 0.3, -r * 0.2), r * 0.17, Color(1, 1, 1, 0.9))
			draw_circle(p + Vector2(r * 0.18, -r * 0.2), r * 0.17, Color(1, 1, 1, 0.9))
			draw_line(p + Vector2(r * 0.55, -r * 1.25), p + Vector2(r * 0.55, -r * 0.75), COL_GOLD, 1.5)
			draw_line(p + Vector2(r * 0.3, -r * 1.0), p + Vector2(r * 0.8, -r * 1.0), COL_GOLD, 1.5)
		"ram":
			var hull := PackedVector2Array([
				p + Vector2(-r * 0.85, -r * 0.65), p + Vector2(r * 0.55, -r * 0.8), p + Vector2(r * 0.9, 0),
				p + Vector2(r * 0.55, r * 0.8), p + Vector2(-r * 0.85, r * 0.65),
			])
			draw_colored_polygon(hull, col.darkened(0.22))
			draw_arc(p, r * 0.92, 0, TAU, 20, Color(col.r, col.g, col.b, 0.9), 2.0, true)
			draw_line(p + Vector2(r * 0.35, 0), p + Vector2(-r * 1.35, 0), Color("#8a5a36"), 6.0)
			draw_colored_polygon(PackedVector2Array([
				p + Vector2(-r * 1.55, 0), p + Vector2(-r * 1.0, -r * 0.32), p + Vector2(-r * 1.0, r * 0.32),
			]), COL_ORANGE)
			draw_circle(p + Vector2(-r * 0.15, -r * 0.45), r * 0.25, Color("#1d2335"))
			draw_circle(p + Vector2(-r * 0.15, r * 0.45), r * 0.25, Color("#1d2335"))
			draw_circle(p + Vector2(r * 0.3, 0), r * 0.18, Color(1, 1, 1, 0.75))
		_:
			draw_circle(p, r, col)
			draw_arc(p, r, 0, TAU, 16, Color("#172018"), 2.0, true)

	if sim.sim_time < c.slow_until:
		draw_arc(p, r + 3.0, 0, TAU, 20, Color("#9bf6ff"), 2.0, true)

	# 破城怪拆塔連線
	if traits.has("siege") and c.target_tower_id >= 0:
		var target = sim.get_tower(c.target_tower_id)
		if target != null:
			var tp: Vector2 = GameData.cell_center_px(target.side, target.col, target.row)
			draw_line(p, tp, Color(1.0, 0.4, 0.3, 0.35), 2.0, true)

	var ratio: float = clampf(float(c.hp) / maxf(1.0, float(c.max_hp)), 0.0, 1.0)
	var w: float = maxf(15.0, r * 2.0 + 2.0)
	var bar := Rect2(p.x - w * 0.5, p.y - r - 10.0, w, 4.5)
	draw_rect(bar.grow(1.0), Color(0.03, 0.05, 0.09, 0.85))
	var hp_col: Color = COL_GREEN if ratio > 0.5 else (COL_GOLD if ratio > 0.25 else COL_RED)
	draw_rect(Rect2(bar.position.x, bar.position.y, w * ratio, bar.size.y), hp_col)


func _draw_effects() -> void:
	for e in effects:
		var k: float = clampf(float(e["t"]) / maxf(0.001, float(e["dur"])), 0.0, 1.0)
		var alpha: float = 1.0 - k
		if str(e["kind"]) == "shot":
			var from: Vector2 = e["from"]
			var to: Vector2 = e["to"]
			var col: Color = e["color"]
			var ppos: Vector2 = from.lerp(to, k)
			draw_line(from, ppos, Color(col.r, col.g, col.b, 0.35 * alpha), 2.0, true)
			match str(e["tower_type"]):
				"cannon":
					draw_circle(ppos, 6.0, Color(col.r, col.g, col.b, alpha))
					draw_circle(ppos, 3.0, Color(1, 1, 1, alpha))
				"frost":
					draw_circle(ppos, 4.5, Color(0.7, 1.0, 1.0, alpha))
				"watcher":
					draw_circle(ppos, 3.0, Color(col.r, col.g, col.b, alpha * 0.8))
				_:
					var dir: Vector2 = (to - from).normalized()
					draw_line(ppos - dir * 7.0, ppos + dir * 2.0, Color(1, 1, 1, alpha), 2.5, true)
		elif str(e["kind"]) == "ring":
			var pos: Vector2 = e["pos"]
			var rad: float = float(e["radius"]) * (0.4 + 0.6 * k)
			var col2: Color = e["color"]
			draw_arc(pos, rad, 0, TAU, 24, Color(col2.r, col2.g, col2.b, alpha), 2.0, true)
			draw_circle(pos, rad * 0.45, Color(col2.r, col2.g, col2.b, 0.16 * alpha))


func _draw_particles() -> void:
	for p in particles:
		var k: float = clampf(float(p["t"]) / maxf(0.001, float(p["dur"])), 0.0, 1.0)
		var col: Color = p["color"]
		draw_circle(p["pos"], float(p["size"]) * (1.0 - k * 0.6), Color(col.r, col.g, col.b, 1.0 - k))


func _draw_floaters() -> void:
	for f in floaters:
		var k: float = clampf(float(f["t"]) / maxf(0.001, float(f["dur"])), 0.0, 1.0)
		var alpha: float = 1.0 - k * k
		var pos: Vector2 = f["pos"] + Vector2(0, -28.0 * k)
		var col: Color = f["color"]
		var size: int = int(f["size"])
		var txt: String = str(f["text"])
		var w: float = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x
		draw_string(font, Vector2(pos.x - w * 0.5 + 1.0, pos.y + 1.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, Color(0, 0, 0, 0.7 * alpha))
		draw_string(font, Vector2(pos.x - w * 0.5, pos.y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, Color(col.r, col.g, col.b, alpha))


func _draw_hud() -> void:
	draw_rect(Rect2(0, 0, 1280, 44), Color("#0d1426"))
	draw_line(Vector2(0, 44), Vector2(1280, 44), COL_BORDER, 2.0)

	_text("LANE TOWER WARS", 12, 27, 12, COL_GOLD)
	draw_circle(Vector2(128, 22), 7.0, COL_GOLD)
	draw_circle(Vector2(128, 22), 4.0, Color("#b8860b"))
	_text("金 %d" % int(sim.gold[0]), 140, 27, 14, COL_GOLD)
	_text("收入 +%d · 下筆 %ds" % [int(sim.income[0]), int(ceil(sim.next_income_left()))], 218, 27, 11, COL_TEXT)
	_text("我方 %d/%d" % [int(sim.base_hp[0]), GameData.BASE_HP], 346, 27, 11, COL_PLAYER)
	_text("對手 %d/%d" % [int(sim.base_hp[1]), GameData.BASE_HP], 426, 27, 11, COL_AI)
	_text("擊殺 %d : %d" % [int(sim.kills[0]), int(sim.kills[1])], 506, 27, 11, COL_TEXT)
	_text("保底 %ds" % int(ceil(sim.next_safe_wave_left())), 594, 27, 11, COL_MUTED)
	var left: float = sim.match_time_left()
	var tcol: Color = COL_TEXT if left > 60.0 else COL_RED
	_text("剩 %s" % GameData.format_time(left), 668, 29, 18, tcol)
	var diff_name: String = str(GameData.DIFFICULTIES[difficulty_key]["name"])
	_text("難度 %s" % diff_name, 772, 27, 11, COL_MUTED)
	_text("路線 %d 格" % sim.lane_path_length(GameData.SIDE_PLAYER), 846, 27, 10, COL_MUTED)

	var sr: Rect2 = _speed_btn_rect()
	var pr: Rect2 = _pause_btn_rect()
	var hr: Rect2 = _help_btn_rect()
	var mr: Rect2 = _mute_btn_rect()
	var mnr: Rect2 = _menu_btn_rect()
	_draw_button(sr, "%dx" % int(SPEEDS[speed_index]), Color("#3c4f7a"), sr.has_point(hover_pos) and overlay == "", true, 12)
	_draw_button(pr, "暫停", Color("#3c4f7a"), pr.has_point(hover_pos) and overlay == "", true, 12)
	_draw_button(hr, "說明", Color("#3c4f7a"), hr.has_point(hover_pos) and overlay == "", true, 12)
	_draw_button(mr, "開聲" if muted else "靜音", Color("#3c4f7a"), mr.has_point(hover_pos) and overlay == "", true, 12)
	_draw_button(mnr, "選單", Color("#4a3550"), mnr.has_point(hover_pos) and overlay == "", true, 12)


func _draw_lane_headers() -> void:
	for lane in range(2):
		var y: float = float(GameData.LANE_HEADER_Y[lane])
		draw_rect(Rect2(0, y, 1280, 16), Color("#0b1222"))
		draw_line(Vector2(0, y + 16), Vector2(1280, y + 16), Color(COL_BORDER.r, COL_BORDER.g, COL_BORDER.b, 0.6), 1.0)
		var col: Color = COL_PLAYER if lane == 0 else COL_AI
		var label: String = "我方防線（攔截對手怪）" if lane == 0 else "對手防線（你派嘅怪）"
		_text(label, 124, y + 12, 11, col)
		var path_len: int = sim.lane_path_length(lane)
		var count: int = sim.total_creeps_in_lane(lane)
		_text_right("路線 %d 格 · 場上 %d 隻" % [path_len, count], 1270, y + 12, 10, COL_MUTED)


func _single_tower_short(key: String) -> String:
	match key:
		"arrow": return "單體快射"
		"cannon": return "濺射 1.2 格"
		"frost": return "減速 40%"
		"watcher": return "反隱 3 格"
	return ""


func _tower_stat_line2(key: String) -> String:
	match key:
		"frost": return "減速 40% / 1.6s"
		"watcher": return "偵測 3.0 格"
		"cannon": return "間隔 1.80s"
		_: return "間隔 0.70s"


func _single_unit_short(key: String) -> String:
	match key:
		"grunt": return "基礎"
		"runner": return "高速"
		"brute": return "甲 3 · 厚血"
		"shade": return "隱形"
		"ram": return "拆塔"
	return ""


func _draw_bottom_panel() -> void:
	draw_rect(Rect2(0, 566, 1280, 154), Color("#111a2e"))
	draw_line(Vector2(0, 566), Vector2(1280, 566), COL_BORDER, 2.0)

	var cards: Array = _tower_card_rects()
	for i in range(GameData.TOWER_ORDER.size()):
		var key: String = str(GameData.TOWER_ORDER[i])
		var tdef: Dictionary = GameData.TOWERS[key]
		var r: Rect2 = cards[i]
		var selected: bool = selected_build == key
		var hovered: bool = r.has_point(hover_pos) and overlay == ""
		var can_afford: bool = int(sim.gold[0]) >= int(tdef["cost"])
		var bg: Color = COL_PANEL_LIGHT if selected else Color("#18233c")
		if hovered:
			bg = bg.lightened(0.08)
		draw_rect(r, bg)
		var border: Color = COL_GOLD if selected else (COL_BORDER.lightened(0.3) if hovered else COL_BORDER)
		draw_rect(r, border, false, 2.5 if selected else 1.5)
		var col: Color = tdef["color"]
		draw_circle(r.position + Vector2(15, 17), 6.0, col)
		_text(str(tdef["name"]), r.position.x + 26, r.position.y + 22, 13, COL_TEXT if can_afford else COL_MUTED)
		_text("[%s]" % str(GameData.TOWER_KEYS[i]), r.position.x + 74, r.position.y + 22, 9, COL_MUTED)
		_text("%d 金" % int(tdef["cost"]), r.position.x + 9, r.position.y + 41, 12, COL_GOLD if can_afford else COL_RED)
		_text(_single_tower_short(key), r.position.x + 9, r.position.y + 58, 10, COL_MUTED)
		_text("傷 %.0f · 射 %.1f" % [GameData.tower_damage(key, 1), GameData.tower_range(key, 1)], r.position.x + 9, r.position.y + 75, 9, COL_TEXT)
		_text(_tower_stat_line2(key), r.position.x + 9, r.position.y + 90, 9, COL_MUTED)
		_text("HP %.0f · 升 %d" % [GameData.tower_max_hp(key, 1), GameData.tower_upgrade_cost(key)], r.position.x + 9, r.position.y + 106, 9, COL_MUTED)

	var sends: Array = _send_card_rects()
	for i in range(GameData.UNIT_ORDER.size()):
		var key2: String = str(GameData.UNIT_ORDER[i])
		var udef: Dictionary = GameData.UNITS[key2]
		var r2: Rect2 = sends[i]
		var hovered2: bool = r2.has_point(hover_pos) and overlay == ""
		var can_buy: bool = int(sim.gold[0]) >= int(udef["cost"])
		var bg2: Color = Color("#1b2f33")
		if hovered2:
			bg2 = bg2.lightened(0.09)
		draw_rect(r2, bg2)
		var border2: Color = COL_BORDER.lightened(0.3) if hovered2 else COL_BORDER
		draw_rect(r2, border2, false, 1.5)
		var ucol: Color = udef["color"]
		draw_circle(r2.position + Vector2(14, 16), 5.0, ucol)
		_text(str(udef["name"]), r2.position.x + 24, r2.position.y + 21, 12, COL_TEXT if can_buy else COL_MUTED)
		_text("[%s]" % str(GameData.UNIT_KEYS[i]), r2.position.x + 67, r2.position.y + 21, 9, COL_MUTED)
		_text("%d 金" % int(udef["cost"]), r2.position.x + 8, r2.position.y + 39, 11, COL_GOLD if can_buy else COL_RED)
		_text("收入 +%d" % int(udef["income_gain"]), r2.position.x + 8, r2.position.y + 56, 9, COL_GREEN)
		_text("漏 %d · 賞 %d" % [int(udef["leak"]), int(udef["bounty"])], r2.position.x + 8, r2.position.y + 72, 9, COL_MUTED)
		_text(_single_unit_short(key2), r2.position.x + 8, r2.position.y + 89, 9, COL_TEXT)
		_text("HP %d" % int(udef["hp"]), r2.position.x + 8, r2.position.y + 106, 9, COL_MUTED)

	# 右邊資訊／戰報
	var info: Rect2 = _info_card_rect()
	draw_rect(info, Color("#18233c"))
	draw_rect(info, COL_BORDER, false, 1.5)
	var tw = _selected_tower()
	if tw != null:
		var tdef2: Dictionary = GameData.TOWERS[tw.type_key]
		var tcol: Color = tdef2["color"]
		var owner_label: String = "我方" if tw.side == GameData.SIDE_PLAYER else "對手"
		_text("%s %s  Lv.%d" % [owner_label, str(tdef2["name"]), int(tw.level)], info.position.x + 12, info.position.y + 22, 15, tcol)
		var ratio: float = clampf(float(tw.hp) / maxf(1.0, float(tw.max_hp)), 0.0, 1.0)
		draw_rect(Rect2(info.position.x + 12, info.position.y + 30, 210, 7), Color("#080d18"))
		var hpc: Color = COL_GREEN if ratio > 0.5 else (COL_GOLD if ratio > 0.25 else COL_RED)
		draw_rect(Rect2(info.position.x + 12, info.position.y + 30, 210.0 * ratio, 7), hpc)
		_text("HP %d/%d" % [int(ceil(tw.hp)), int(tw.max_hp)], info.position.x + 232, info.position.y + 37, 10, COL_TEXT)
		_text("傷害 %.1f · 射程 %.1f · 間隔 %.2fs · 擊殺 %d" % [
			GameData.tower_damage(tw.type_key, tw.level),
			GameData.tower_range(tw.type_key, tw.level),
			GameData.tower_interval(tw.type_key),
			int(tw.kills),
		], info.position.x + 12, info.position.y + 55, 10, COL_TEXT)
		_text(str(tdef2["desc"]), info.position.x + 12, info.position.y + 72, 9, COL_MUTED)
		if tw.side == GameData.SIDE_PLAYER:
			var maxed: bool = tw.level >= GameData.MAX_TOWER_LEVEL
			var up_cost: int = GameData.tower_upgrade_cost(tw.type_key)
			var can_up: bool = (not maxed) and int(sim.gold[0]) >= up_cost
			var up_label: String = "已滿級" if maxed else "升級 %d 金 (U)" % up_cost
			var ur: Rect2 = _upgrade_btn_rect()
			_draw_button(ur, up_label, Color("#255e8a"), ur.has_point(hover_pos), can_up, 12)
			var sr2: Rect2 = _sell_btn_rect()
			if tw.level > 1:
				_draw_button(sr2, "升級後不可賣", Color("#6b3548"), false, false, 11)
			else:
				var refund: int = GameData.tower_sell_value(tw.type_key)
				_draw_button(sr2, "賣塔 +%d (X)" % refund, Color("#6b3548"), sr2.has_point(hover_pos), true, 12)
		else:
			_text("對手嘅塔（只可查看，用哨塔反隱）", info.position.x + 12, info.position.y + 110, 10, COL_MUTED)
	else:
		_text("戰報", info.position.x + 12, info.position.y + 22, 12, COL_GOLD)
		if log_lines.is_empty():
			_text("暫時未有戰報。", info.position.x + 12, info.position.y + 44, 10, COL_MUTED)
		else:
			for i in range(mini(4, log_lines.size())):
				var entry: Dictionary = log_lines[i]
				var tx: String = str(entry["text"])
				if tx.length() > 32:
					tx = tx.substr(0, 31) + "…"
				var ecol: Color = entry["color"]
				draw_circle(Vector2(info.position.x + 16, info.position.y + 40.0 + float(i) * 19.0), 2.5, ecol)
				_text(tx, info.position.x + 24, info.position.y + 44.0 + float(i) * 19.0, 10, ecol)
		_text("撳塔睇詳情 · U 升級 · X 賣塔", info.position.x + 12, info.position.y + 120, 9, COL_MUTED)

	_text("Q/W/E/R 揀塔 · 1–5 出兵 · U 升級 · X 賣塔 · 右鍵取消 · Space 暫停 · Tab 速度", 12, 716, 10, COL_MUTED)


func _draw_tooltip() -> void:
	var lines: Array = _tooltip_lines()
	if lines.is_empty():
		return
	var size: int = 11
	var max_w: float = 0.0
	for ln in lines:
		max_w = maxf(max_w, font.get_string_size(str(ln), HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x)
	var w: float = max_w + 22.0
	var h: float = 12.0 + float(lines.size()) * 17.0
	var x: float = hover_pos.x + 16.0
	if x + w > 1272.0:
		x = hover_pos.x - w - 16.0
	x = clampf(x, 8.0, 1272.0 - w)
	var y: float = hover_pos.y + 20.0
	if y + h > 708.0:
		y = hover_pos.y - h - 12.0
	y = clampf(y, 50.0, 708.0 - h)
	draw_rect(Rect2(x, y, w, h), Color(0.05, 0.07, 0.13, 0.96))
	draw_rect(Rect2(x, y, w, h), Color(COL_GOLD.r, COL_GOLD.g, COL_GOLD.b, 0.45), false, 1.0)
	var ly: float = y + 17.0
	for i in range(lines.size()):
		var col: Color = COL_GOLD if i == 0 else COL_TEXT
		_text(str(lines[i]), x + 11.0, ly, size, col)
		ly += 17.0


func _tooltip_lines() -> Array:
	if screen != SCREEN_BATTLE or sim == null or overlay != "" or sim.game_over:
		return []
	var cards: Array = _tower_card_rects()
	for i in range(cards.size()):
		if (cards[i] as Rect2).has_point(hover_pos):
			var key: String = str(GameData.TOWER_ORDER[i])
			var tdef: Dictionary = GameData.TOWERS[key]
			var special: String = ""
			if key == "cannon":
				special = "濺射 %.1f 格 · 自動揀最密怪堆" % float(tdef["splash"])
			elif key == "frost":
				special = "減速 %d%% · 持續 %.1fs" % [int(round(float(tdef["slow_pct"]) * 100.0)), float(tdef["slow_dur"])]
			elif key == "watcher":
				special = "偵測 %.1f 格內隱形怪（現形後永久可見）" % float(tdef["detect"])
			else:
				special = "單體目標 · 優先最接近基地嘅怪"
			return [
				"%s（%d 金 · %s）" % [str(tdef["name"]), int(tdef["cost"]), str(tdef["short"])],
				str(tdef["desc"]),
				"傷害 %.1f · 間隔 %.2fs · 射程 %.1f 格 · HP %.0f" % [float(tdef["damage"]), float(tdef["interval"]), float(tdef["range"]), float(tdef["hp"])],
				special,
				"升級 %d 金 → 傷害 ×1.6、射程 +0.3、HP ×1.5" % int(tdef["upgrade_cost"]),
			]
	var sends: Array = _send_card_rects()
	for i in range(sends.size()):
		if (sends[i] as Rect2).has_point(hover_pos):
			var key2: String = str(GameData.UNIT_ORDER[i])
			var udef: Dictionary = GameData.UNITS[key2]
			return [
				"%s（%d 金）" % [str(udef["name"]), int(udef["cost"])],
				str(udef["desc"]),
				"HP %.0f · 護甲 %d · 速度 %.1f · 漏怪 %d" % [float(udef["hp"]), int(udef["armor"]), float(udef["speed"]), int(udef["leak"])],
				"賞金 %d · 永久收入 +%d" % [int(udef["bounty"]), int(udef["income_gain"])],
			]
	if selected_build != "" and hover_cell.x == GameData.SIDE_PLAYER and hover_cell.y >= 0:
		var pre: Dictionary = sim.preview_build(GameData.SIDE_PLAYER, hover_cell.y, hover_cell.z, selected_build)
		var tname: String = str(GameData.TOWERS[selected_build]["name"])
		var cost: int = int(GameData.TOWERS[selected_build]["cost"])
		if bool(pre.get("ok", false)):
			var cur_len: int = sim.lane_path_length(GameData.SIDE_PLAYER)
			var new_len: int = int(pre.get("path_len", cur_len))
			if new_len > cur_len:
				return ["起%s（%d 金）" % [tname, cost], "路線 %d → %d 格（+%d）" % [cur_len, new_len, new_len - cur_len], "撳左鍵確認 · 右鍵取消"]
			return ["起%s（%d 金）" % [tname, cost], "路線長度不變（%d 格）；可以用嚟加火力" % cur_len, "撳左鍵確認 · 右鍵取消"]
		return ["起%s（%d 金）" % [tname, cost], GameData.error_text(str(pre.get("reason", "bounds"))), "右鍵取消起塔模式"]
	if hover_cell.x >= 0:
		var tw = sim.get_tower_at(hover_cell.x, hover_cell.y, hover_cell.z)
		if tw == null:
			return []

		var tdef2: Dictionary = GameData.TOWERS[tw.type_key]
		var owner_label: String = "我方" if tw.side == GameData.SIDE_PLAYER else "對手"
		return [
			"%s %s Lv.%d（HP %d/%d）" % [owner_label, str(tdef2["name"]), int(tw.level), int(ceil(tw.hp)), int(tw.max_hp)],
			str(tdef2["desc"]),
			"傷害 %.1f · 射程 %.1f · 擊殺 %d" % [GameData.tower_damage(tw.type_key, tw.level), GameData.tower_range(tw.type_key, tw.level), int(tw.kills)],
		]
	return []


func _draw_toast() -> void:
	if toast_timer <= 0.0 or toast_text == "":
		return
	var alpha: float = clampf(toast_timer / 0.4, 0.0, 1.0)
	var w: float = font.get_string_size(toast_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15).x
	var x: float = 640.0 - w * 0.5
	var y: float = 84.0
	draw_rect(Rect2(x - 16.0, y - 24.0, w + 32.0, 36.0), Color(0.04, 0.07, 0.12, 0.92 * alpha))
	draw_rect(Rect2(x - 16.0, y - 24.0, w + 32.0, 36.0), Color(toast_color.r, toast_color.g, toast_color.b, 0.6 * alpha), false, 1.0)
	draw_string(font, Vector2(x, y + 2.0), toast_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15, Color(toast_color.r, toast_color.g, toast_color.b, alpha))


# ---------------------------------------------------------------------------
# Overlays
# ---------------------------------------------------------------------------
func _draw_tutorial_overlay() -> void:
	draw_rect(Rect2(0, 0, 1280, 720), Color(0.02, 0.03, 0.06, 0.74))
	var panel := Rect2(320, 180, 640, 320)
	draw_rect(panel, Color("#111a2e"))
	draw_rect(panel, COL_GOLD, false, 2.0)
	_text_center_at("新手教學  %d / 3" % (tutorial_step + 1), 640, 218, 13, COL_GOLD)
	var title: String = ""
	var lines: Array = []
	match tutorial_step:
		0:
			title = "守住你嘅防線"
			lines = [
				"怪會由右邊傳送門出現，沿住路線行去左邊你嘅基地。",
				"怪行到基地就會扣你基地 HP；HP 變 0 就輸。",
				"上面嗰條係你嘅防線；下面嗰條係對手 AI 嘅防線。",
			]
		1:
			title = "起塔拉長迷宮"
			lines = [
				"撳 Q/W/E/R 揀塔卡，再撳上面防線嘅空格起塔。",
				"路線唔可以完全封死；路線越長，怪行得越耐。",
				"揀住自己座塔可以升級（U）或賣塔（X，只限未升級）。",
			]
		_:
			title = "出兵滾收入"
			lines = [
				"撳 1–5 派怪去打對手防線；每次出兵永久增加收入。",
				"每 20 秒結算收入；每 45 秒雙方各有一次保底波。",
				"先爆對手基地就贏！12 分鐘到會比 HP → 擊殺 → 收入。",
			]
	_text_center_at(title, 640, 262, 24, COL_TEXT)
	var ly: float = 304.0
	for line in lines:
		_text_center_at(str(line), 640, ly, 13, COL_TEXT)
		ly += 28.0
	var skip_r: Rect2 = _tutorial_skip_rect()
	var next_r: Rect2 = _tutorial_next_rect()
	_draw_button(skip_r, "略過", Color("#3c4f7a"), skip_r.has_point(hover_pos), true, 14)
	var next_label: String = "開始遊戲" if tutorial_step >= 2 else "下一步"
	_draw_button(next_r, next_label, Color("#2f6f4f"), next_r.has_point(hover_pos), true, 15)
	_text_center_at("Enter 下一步 · Esc 略過", 640, 502, 10, COL_MUTED)


func _draw_help_overlay() -> void:
	draw_rect(Rect2(0, 0, 1280, 720), Color(0.02, 0.03, 0.06, 0.78))
	var panel := Rect2(150, 60, 980, 600)
	draw_rect(panel, Color("#111a2e"))
	draw_rect(panel, COL_BORDER, false, 2.0)
	_text_center_at("說明 / 操作", 640, 98, 24, COL_GOLD)

	var x1: float = 180.0
	var x2: float = 640.0
	_text("目標", x1, 138, 13, COL_GOLD)
	var left1: Array = [
		"• 守上面防線；怪行到左邊基地就扣血。",
		"• 先爆對手基地贏；12 分鐘到比 HP、擊殺、收入。",
		"• 冇解鎖、冇永久數值，每局純技術。",
	]
	var y: float = 158.0
	for line in left1:
		_text(str(line), x1, y, 11, COL_TEXT)
		y += 18.0
	_text("迷宮同塔", x1, y + 16.0, 13, COL_GOLD)
	y += 36.0
	var left2: Array = [
		"• 塔只可起自己防線格仔；入口出口走廊唔可以起。",
		"• 唔可以完全封死路線（最少留一條路）。",
		"• 迷宮越長，塔輸出時間越多。",
		"• 箭塔單體／炮塔濺射／冰塔減速／哨塔反隱 3 格。",
		"• 每塔升 1 次：傷害×1.6、射程+0.3、HP×1.5。",
		"• 賣塔退 50%，只限未升級（Lv.1）。",
	]
	for line in left2:
		_text(str(line), x1, y, 11, COL_TEXT)
		y += 18.0
	_text("出兵同經濟", x1, y + 16.0, 13, COL_GOLD)
	y += 36.0
	var left3: Array = [
		"• 1–5 隨時派怪打對手防線，每次永久加收入。",
		"• 每 20 秒結算收入；擊殺怪有賞金。",
		"• 每 45 秒保底波：雙方各一批小怪（賞金減半）。",
		"• 幽影隱形要哨塔照；破城怪停低拆塔 15 傷／秒。",
	]
	for line in left3:
		_text(str(line), x1, y, 11, COL_TEXT)
		y += 18.0

	_text("5 種怪", x2, 138, 13, COL_GOLD)
	var right1: Array = [
		"小兵 6 金｜收入+1｜漏1｜HP45",
		"疾行 12 金｜收入+2｜漏1｜高速",
		"重甲 24 金｜收入+3｜漏2｜HP200 甲3",
		"幽影 20 金｜收入+2｜漏1｜隱形",
		"破城 45 金｜收入+4｜漏3｜HP320 拆塔",
	]
	var yr: float = 158.0
	for line in right1:
		_text(str(line), x2, yr, 11, COL_TEXT)
		yr += 18.0
	_text("操作", x2, yr + 16.0, 13, COL_GOLD)
	yr += 36.0
	var right2: Array = [
		"Q/W/E/R：揀塔卡（再按或右鍵取消）",
		"左鍵：起塔／揀塔／撳掣",
		"1–5：出兵（按住可連發）",
		"U：升級選中塔　X：賣塔",
		"Space：暫停　Tab：切換 1x/2x/3x",
		"H：說明　M：靜音　Esc：取消／暫停",
	]
	for line in right2:
		_text(str(line), x2, yr, 11, COL_TEXT)
		yr += 18.0
	_text("難度", x2, yr + 16.0, 13, COL_GOLD)
	yr += 36.0
	var right3: Array = [
		"簡單：散塔、唔反隱，適合熟習操作。",
		"普通：S 形迷宮、結算前 4 秒爆發。",
		"困難：更快擴建、混合兵種（重甲／幽影／破城）。",
	]
	for line in right3:
		_text(str(line), x2, yr, 11, COL_TEXT)
		yr += 18.0
	_text("小提示", x2, yr + 16.0, 13, COL_GOLD)
	yr += 36.0
	_text("• 撳塔卡再撳格仔可以連續起塔；右鍵取消。", x2, yr, 11, COL_MUTED)
	_text("• 起塔預覽會顯示路線長度變化，紅色代表唔起得。", x2, yr + 18.0, 11, COL_MUTED)

	var cr: Rect2 = _help_close_rect()
	_draw_button(cr, "明白（Esc）", Color("#3c4f7a"), cr.has_point(hover_pos), true, 14)


func _draw_pause_overlay() -> void:
	draw_rect(Rect2(0, 0, 1280, 720), Color(0.02, 0.03, 0.06, 0.68))
	var panel := Rect2(440, 190, 400, 330)
	draw_rect(panel, Color("#111a2e"))
	draw_rect(panel, COL_BORDER, false, 2.0)
	_text_center_at("暫停", 640, 250, 28, COL_TEXT)
	_text_center_at("對局已暫停", 640, 274, 11, COL_MUTED)
	var rr: Rect2 = _pause_resume_rect()
	var rh: Rect2 = _pause_help_rect()
	var rs: Rect2 = _pause_restart_rect()
	var rm: Rect2 = _pause_menu_rect()
	_draw_button(rr, "繼續遊戲", Color("#2c7a4b"), rr.has_point(hover_pos), true, 16)
	_draw_button(rh, "操作說明", Color("#3c4f7a"), rh.has_point(hover_pos), true, 16)
	_draw_button(rs, "重新開始", Color("#3c4f7a"), rs.has_point(hover_pos), true, 16)
	_draw_button(rm, "返回主選單", Color("#5a3c4f"), rm.has_point(hover_pos), true, 16)
	_text_center_at("Esc／Space 繼續", 640, 510, 10, COL_MUTED)


func _timeout_detail() -> String:
	if int(sim.base_hp[0]) != int(sim.base_hp[1]):
		return "基地血量"
	if int(sim.kills[0]) != int(sim.kills[1]):
		return "擊殺數"
	if int(sim.income[0]) != int(sim.income[1]):
		return "收入"
	return ""


func _draw_result_overlay() -> void:
	draw_rect(Rect2(0, 0, 1280, 720), Color(0.02, 0.03, 0.06, 0.74))
	var panel := Rect2(350, 110, 580, 520)
	draw_rect(panel, Color("#111a2e"))
	var accent: Color = COL_GOLD
	var title: String = "平手"
	if sim.winner == Simulation.SIDE_PLAYER:
		accent = COL_GOLD
		title = "勝利！"
	elif sim.winner == Simulation.SIDE_AI:
		accent = COL_RED
		title = "戰敗…"
	draw_rect(panel, accent, false, 2.5)
	_text_center_at(title, 640, 180, 40, accent)

	var reason_txt: String = ""
	if sim.win_reason == "base":
		if sim.winner == Simulation.SIDE_PLAYER:
			reason_txt = "對手基地已摧毀！"
		elif sim.winner == Simulation.SIDE_AI:
			reason_txt = "我方基地已失守…"
		else:
			reason_txt = "雙方基地同時失守"
	else:
		var detail: String = _timeout_detail()
		if sim.winner == Simulation.SIDE_PLAYER:
			reason_txt = "12 分鐘到：我方%s較高" % detail
		elif sim.winner == Simulation.SIDE_AI:
			reason_txt = "12 分鐘到：對手%s較高" % detail
		else:
			reason_txt = "12 分鐘到：雙方完全平手"
	_text_center_at(reason_txt, 640, 214, 13, COL_TEXT)
	draw_line(Vector2(390, 230), Vector2(890, 230), Color(COL_BORDER.r, COL_BORDER.g, COL_BORDER.b, 0.7), 1.0)

	var lines: Array = [
		"難度：%s　　用時：%s" % [str(GameData.DIFFICULTIES[difficulty_key]["name"]), GameData.format_time(sim.sim_time)],
		"我方基地：%d / %d　　對手基地：%d / %d" % [int(sim.base_hp[0]), GameData.BASE_HP, int(sim.base_hp[1]), GameData.BASE_HP],
		"擊殺：我 %d　對手 %d　　漏怪：我 %d　對手 %d" % [int(sim.kills[0]), int(sim.kills[1]), int(sim.leaks_taken[0]), int(sim.leaks_taken[1])],
		"出兵：我 %d　對手 %d　　總收入：我 %d　對手 %d" % [int(sim.monsters_sent[0]), int(sim.monsters_sent[1]), int(sim.total_income[0]), int(sim.total_income[1])],
		"起塔：我 %d　對手 %d　　每 20 秒收入：我 %d　對手 %d" % [int(sim.towers_built[0]), int(sim.towers_built[1]), int(sim.income[0]), int(sim.income[1])],
		"路線長度：我 %d 格　對手 %d 格" % [sim.lane_path_length(0), sim.lane_path_length(1)],
	]
	var y: float = 264.0
	for line in lines:
		_text_center_at(str(line), 640, y, 13, COL_TEXT)
		y += 29.0

	var rr: Rect2 = _result_rematch_rect()
	var rm: Rect2 = _result_menu_rect()
	_draw_button(rr, "再嚟一局", Color("#2c7a4b"), rr.has_point(hover_pos), true, 17)
	_draw_button(rm, "返回主選單", Color("#3c4f7a"), rm.has_point(hover_pos), true, 17)
	_text_center_at("Enter 再嚟一局 · Esc 返回主選單", 640, 608, 10, COL_MUTED)
