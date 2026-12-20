extends SceneTree

## Headless UI 流程測試（v0.3 line-td 玩法）：
## 主選單 → 揀選牌組 → 對戰（起塔／升級／賣塔／派怪／升級怪／熱圖／格線／暫停／說明／切賽道）
## → 淘汰結算／觀戰／再嚟一場 → 卡牌收藏（開箱／升星）。全部經 _gui_input／_unhandled_key_input。

var failures: int = 0
var checks: int = 0
const TEST_PROFILE := "user://test_ui_profile.json"


func _remove_profile() -> void:
	# 原子存檔會留 .tmp／.bak；全部清走，否則下一次 run 會由 .bak 回復舊狀態。
	for p in [TEST_PROFILE, TEST_PROFILE + ".tmp", TEST_PROFILE + ".bak"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		print("  FAIL: " + msg)


func _initialize() -> void:
	_run()


func _click(main, pos: Vector2, button: int = MOUSE_BUTTON_LEFT) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = pos
	ev.global_position = pos
	ev.button_index = button
	ev.pressed = true
	main._gui_input(ev)
	var rel := InputEventMouseButton.new()
	rel.position = pos
	rel.global_position = pos
	rel.button_index = button
	rel.pressed = false
	main._gui_input(rel)


func _mb(main, pos: Vector2, button: int, pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = pos
	ev.global_position = pos
	ev.button_index = button
	ev.pressed = pressed
	main._gui_input(ev)


func _motion(main, pos: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	ev.global_position = pos
	main._gui_input(ev)


func _key(main, keycode: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = true
	main._unhandled_key_input(ev)


func _center(rect: Rect2) -> Vector2:
	return rect.position + rect.size * 0.5


func _cell_pos(main, col: int, row: int) -> Vector2:
	return Vector2(GameData.LANE_X + (float(col) + 0.5) * float(GameData.TILE) - float(main.camera_x), GameData.LANE_Y + (float(row) + 0.5) * float(GameData.TILE))


func _find_cell(sim, lane: int, actor_id: String, start_col: int = 4) -> Vector2i:
	for col in range(start_col, GameData.COLS - 2):
		for row in range(3, GameData.ROWS):
			var res: Dictionary = sim.can_place(sim.state.lanes[lane], actor_id, col, row)
			if bool(res.get("ok", false)):
				return Vector2i(col, row)
	return Vector2i(-1, -1)


func _free_cell(sim, lane: int, start_col: int = 4) -> Vector2i:
	for col in range(start_col, GameData.COLS - 2):
		for row in range(GameData.ROWS):
			if sim.state.lanes[lane].blocked[GameData.grid_idx(col, row)] == 0:
				return Vector2i(col, row)
	return Vector2i(-1, -1)


func _run() -> void:
	_remove_profile()
	var main = load("res://scripts/main.gd").new()
	main.profile_path = TEST_PROFILE
	main.fixed_seed = 424242
	main.chest_rng = Mulberry32.new(1)
	get_root().add_child(main)
	await process_frame

	# --- 主選單 ---
	_check(main.screen == main.SCREEN_MENU, "初始喺主選單")
	_check(main.overlay == "", "主選單冇 overlay")
	_check(main.sim == null, "主選單未有 sim")
	_check(main.meta != null and main.meta.chests() == 0, "新 profile：0 寶箱")
	_check(main.sfx != null and main.sfx.available == false, "headless 音效安全停用")
	_check(main.motes.size() == 40, "背景光點初始化")
	_check(main.font != null, "字型已載入")

	# 主選單說明
	_click(main, _center(main._menu_help_rect()))
	_check(main.overlay == "help", "主選單開說明")
	_key(main, KEY_ESCAPE)
	_check(main.overlay == "", "Esc 關說明")
	_click(main, _center(main._menu_help_rect()))
	_click(main, _center(main._help_close_rect()))
	_check(main.overlay == "", "撳閂埋關說明")

	# 靜音持久化
	_check(main.meta.muted == false, "預設有聲")
	_key(main, KEY_M)
	_check(main.meta.muted == true and main.sfx.muted == true, "M 靜音同步 meta/sfx")
	_check(FileAccess.file_exists(TEST_PROFILE), "profile 已寫入")
	var reloaded = GameMeta.new(TEST_PROFILE)
	_check(reloaded.muted == true, "靜音已寫入 profile")
	_key(main, KEY_M)
	_check(main.meta.muted == false, "再按 M 開聲")

	# --- 揀選牌組 ---
	_click(main, _center(main._menu_play_rect()))
	_check(main.screen == main.SCREEN_DECK, "開始對戰 → 揀選牌組畫面")
	_check(main.deck_towers.size() == 6 and main.deck_monsters.size() == 6, "預設牌組 6+6")
	# 移除一張塔 → 未齊 → 撳確認唔開波
	var first_tid: String = str(main.deck_towers[0])
	_click(main, _center(main._deck_chosen_tower_rect(0)))
	_check(main.deck_towers.size() == 5, "撳已選塔移出牌組")
	_click(main, _center(main._deck_confirm_rect()))
	_check(main.screen == main.SCREEN_DECK and main.sim == null, "未齊 6+6 唔開波")
	_check(main.toast_text != "", "有提示 toast")
	# 由左邊卡池加返
	var pool_idx: int = GameData.TOWER_ORDER.find(first_tid)
	_click(main, _center(main._deck_tower_rect(pool_idx)))
	_check(main.deck_towers.size() == 6, "撳卡池加返入牌組")
	# 已滿 6 張再撳其他塔 → 失敗
	var other_tid: String = ""
	for tid in GameData.TOWER_ORDER:
		if not main.deck_towers.has(tid):
			other_tid = str(tid)
			break
	if other_tid != "":
		_click(main, _center(main._deck_tower_rect(GameData.TOWER_ORDER.find(other_tid))))
		_check(main.deck_towers.size() == 6 and not main.deck_towers.has(other_tid), "滿 6 張唔可以再加")
	# 怪獸都由左邊加／移
	var first_mid: String = str(main.deck_monsters[0])
	_click(main, _center(main._deck_chosen_monster_rect(0)))
	_check(main.deck_monsters.size() == 5, "移出怪獸")
	_click(main, _center(main._deck_monster_rect(GameData.MONSTER_ORDER.find(first_mid))))
	_check(main.deck_monsters.size() == 6, "加返怪獸")
	# Esc 返主選單
	_key(main, KEY_ESCAPE)
	_check(main.screen == main.SCREEN_MENU, "Esc 由牌組返主選單")
	# Enter 入牌組，Enter 確認開波
	_key(main, KEY_ENTER)
	_check(main.screen == main.SCREEN_DECK, "Enter 入牌組")
	_key(main, KEY_ENTER)
	_check(main.screen == main.SCREEN_BATTLE, "Enter 確認 → 對戰")
	_check(main.sim != null, "sim 已建立")
	_check(main.overlay == "", "對戰冇 overlay")
	_check(main.active_lane == main.my_lane and main.my_lane == 0, "預設睇自己賽道 0")
	_check(main.tutorial_active == true and main.tutorial_step == 0, "第一次開局有教學 banner")
	var sim = main.sim
	_check(sim.state.players.size() == 4, "四營玩家")
	_check(str(sim.state.players[0].id) == "crimson", "玩家座位 crimson")
	_check(str(sim.state.players[1].difficulty) == "normal", "AI 座位 1 普通")
	_check(str(sim.state.players[2].difficulty) == "hard", "AI 座位 2 困難")
	_check(str(sim.state.players[3].difficulty) == "easy", "AI 座位 3 簡單")
	_check(main.log_lines.size() >= 2, "開局有戰報")
	await process_frame
	await process_frame

	# --- 教學 banner：唔阻 sim，撳下一步 ---
	var t0: float = float(main.sim.state.t)
	main._process(0.5)
	_check(float(main.sim.state.t) > t0, "教學期間 sim 照行")
	# 教學 banner 範圍內撳擊唔會起塔
	_click(main, _center(main._tutorial_banner_rect()))
	_check(main.selected_build == "", "撳 banner 唔會揀卡")
	_click(main, _center(main._tutorial_next_rect()))
	_check(main.tutorial_step == 1, "教學下一步 → 2")
	_click(main, _center(main._tutorial_next_rect()))
	_check(main.tutorial_step == 2, "教學下一步 → 3")
	_click(main, _center(main._tutorial_next_rect()))
	_check(main.tutorial_active == false, "教學完成")
	_check(main.meta.tutorial_seen == true, "記錄已睇教學")
	_check(GameMeta.new(TEST_PROFILE).tutorial_seen == true, "教學狀態持久化")
	await process_frame

	# --- 起塔：鍵 Q 揀第一張塔卡，撳合法格 ---
	var human = main.sim.find_player("crimson")
	_check(human != null and human.alive, "玩家存在且生存")
	var gold0: int = int(human.gold)
	_key(main, KEY_Q)
	_check(main.selected_build == str(human.tower_cards[0]), "Q 揀第一張塔卡")
	_check(main.selected_tower_id == -1, "揀塔卡會清塔選取")
	# 對面賽道撳格 → 提示要返自己賽道，唔會起塔
	_click(main, _center(main._faction_rect(1)))
	_check(main.active_lane == 1, "撳頭像切去賽道 1")
	var cell_other: Vector2i = _free_cell(main.sim, 1, 4)
	var enemy_towers0: int = _tower_count(main.sim, 1)
	_click(main, _cell_pos(main, cell_other.x, cell_other.y))
	_check(_tower_count(main.sim, 1) == enemy_towers0, "對手賽道唔可以起塔")
	_check(main.toast_text != "", "有提示")
	# 切返賽道 0（小地圖）
	_click(main, _center(main.battle_view.minimap_cell_rect(main._minimap_rect(), 0)))
	_check(main.active_lane == 0, "撳小地圖切返賽道 0")
	var cell0: Vector2i = _find_cell(main.sim, 0, "crimson")
	_check(cell0.x >= 0, "搵到合法起塔格")
	if cell0.x >= 0:
		_click(main, _cell_pos(main, cell0.x, cell0.y))
		_check(_tower_count(main.sim, 0) == 1, "撳格起到第一座塔")
		_check(int(human.gold) < gold0, "起塔扣金")
		_check(main.selected_build == str(human.tower_cards[0]), "起完塔保持揀卡方便連起")
		var tw = main._tower_at(0, cell0.x, cell0.y)
		_check(tw != null and tw.type == str(human.tower_cards[0]), "格上有正確塔")
		# 同格再撳 → 揀塔唔會重複起
		_click(main, _cell_pos(main, cell0.x, cell0.y))
		_check(main.selected_tower_id == tw.id, "撳已有塔會揀佢")
		_check(_tower_count(main.sim, 0) == 1, "唔會重複起塔")
		# 右掣取消
		_click(main, _cell_pos(main, cell0.x, cell0.y), MOUSE_BUTTON_RIGHT)
		_check(main.selected_tower_id == -1, "右掣取消選取")

	# --- 升級（U）＋賣塔（X） ---
	human.gold = 500
	if cell0.x >= 0:
		_click(main, _cell_pos(main, cell0.x, cell0.y))
		var tw = main._tower_at(0, cell0.x, cell0.y)
		_check(main.selected_tower_id == tw.id, "左鍵揀自己座塔")
		_key(main, KEY_U)
		_check(tw.level == 2, "U 升級到 Lv2")
		_check(main.selected_tower_id == tw.id, "升級後保持選取")
		# 升級過唔賣得
		_key(main, KEY_X)
		_check(_tower_count(main.sim, 0) == 1, "Lv2 塔賣唔到")
		# 再起一座 Lv1 賣
		_key(main, KEY_Q)
		var cell1: Vector2i = _find_cell(main.sim, 0, "crimson", cell0.x + 1)
		human.gold = 500
		if cell1.x >= 0:
			_click(main, _cell_pos(main, cell1.x, cell1.y))
			_check(_tower_count(main.sim, 0) == 2, "起到第二座塔")
			var tw1 = main._tower_at(0, cell1.x, cell1.y)
			if tw1 != null:
				_click(main, _cell_pos(main, cell1.x, cell1.y))
				var g_before: int = int(human.gold)
				_key(main, KEY_X)
				_check(_tower_count(main.sim, 0) == 1, "X 賣走 Lv1 塔")
				_check(int(human.gold) > g_before, "賣塔有退金")
				_check(main.selected_tower_id == -1, "賣完清選取")
				_check(_log_has(main, "賣咗"), "戰報有賣塔")
		# 撳升級掣（滑鼠）
		_click(main, _cell_pos(main, cell0.x, cell0.y))
		human.gold = 500
		var lv_before: int = tw.level
		_click(main, _center(main._upgrade_rect()))
		_check(tw.level == lv_before + 1, "撳升級掣升級")
		# 選對手塔（如果 AI 起到）唔可以升級
		# 取消選取：Esc 一次清選取（唔會暫停）
		_key(main, KEY_ESCAPE)
		_check(main.selected_tower_id == -1 and main.overlay == "", "Esc 清選取但唔暫停")

	# --- 鏡頭：右／中鍵拖曳、邊緣捲動、選塔自動跟隨 ---
	main.camera_x = 0.0
	_check(main._clamp_camera(-50.0) == 0.0 and main._clamp_camera(9999.0) == GameData.SCROLL_MAX, "鏡頭範圍 0..272")
	_check(main._cell_at(Vector2(1650.0, 200.0)) == Vector3i(-1, -1, -1), "畫面外座標唔算格")
	_mb(main, Vector2(800.0, 400.0), MOUSE_BUTTON_RIGHT, true)
	_motion(main, Vector2(680.0, 400.0))
	_check(absf(main.camera_x - 120.0) < 0.01, "右鍵向左拖 120px → 鏡頭右移 120")
	_check(main.overlay == "" and main.selected_tower_id == -1, "拖曳唔會開暫停")
	_mb(main, Vector2(680.0, 400.0), MOUSE_BUTTON_RIGHT, false)
	_check(main.overlay == "" and main.selected_tower_id == -1, "拖完放開唔會當右鍵取消")
	_mb(main, Vector2(400.0, 400.0), MOUSE_BUTTON_MIDDLE, true)
	_motion(main, Vector2(500.0, 400.0))
	_check(absf(main.camera_x - 20.0) < 0.01, "中鍵向右拖 100px → 鏡頭左移 100")
	_mb(main, Vector2(500.0, 400.0), MOUSE_BUTTON_MIDDLE, false)
	main.camera_x = 100.0
	_motion(main, Vector2(float(GameData.VIEW_W) - 5.0, 300.0))
	main._update_camera(0.1)
	_check(main.camera_x > 100.0, "滑鼠去到右邊緣自動向右捲")
	main.camera_x = 100.0
	_motion(main, Vector2(5.0, 300.0))
	main._update_camera(0.1)
	_check(main.camera_x < 100.0, "滑鼠去到左邊緣自動向左捲")
	main.camera_x = 100.0
	_motion(main, Vector2(800.0, 400.0))
	main._update_camera(0.1)
	_check(absf(main.camera_x - 100.0) < 0.01, "畫面中間唔會自動捲")
	# 選中畫面外嘅塔 → 鏡頭自動捲過去
	human.gold = 500
	var far_cell: Vector2i = Vector2i(-1, -1)
	for row in range(0, GameData.ROWS):
		var r: Dictionary = main.sim.can_place(main.sim.state.lanes[0], "crimson", 23, row)
		if bool(r.get("ok", false)):
			far_cell = Vector2i(23, row)
			break
	_check(far_cell.x == 23, "最右欄搵到合法格")
	if far_cell.x == 23:
		_check(main._human_action({"kind": "build", "tower_type": str(human.tower_cards[0]), "col": 23, "row": far_cell.y}), "最右欄起到塔")
		var far_tw = main._tower_at(0, 23, far_cell.y)
		main.camera_x = 0.0
		main._select_tower(int(far_tw.id))
		_check(main.camera_x > 0.0, "選中畫面外塔會自動捲鏡頭")
		var sx: float = 23.5 * float(GameData.TILE) - main.camera_x
		_check(sx >= 0.0 and sx <= float(GameData.VIEW_W), "選中塔喺畫面內")
		_check(main.selected_tower_id == int(far_tw.id), "選中塔 id 正確")
		_key(main, KEY_ESCAPE)
	main.camera_x = 0.0
	_motion(main, Vector2(800.0, 400.0))

	# --- 50 秒鎖：開局撳 1 唔會派怪，有提示 ---
	main.sim.state.t = 0.0
	human.gold = 500
	var mtype: String = str(human.monster_cards[0])
	_key(main, KEY_1)
	_check(_monster_count(main.sim, "crimson") == 0, "開局 50 秒前撳 1 唔派怪")
	_check(main.toast_text.contains("50 秒"), "未解鎖有 toast 提示（%s）" % main.toast_text)
	# 解鎖後先繼續測派怪
	main.sim.state.t = float(GameData.SUMMON_LOCK)
	main.sim.state.next_income_at = float(main.sim.state.t) + 9999.0
	main.sim.state.next_base_wave_at = 9999.0
	main.summon_unlock_notified = true
	# --- 派怪（鍵 1）＋升級怪（撳 +） ---
	human.gold = 500
	var mcount: int = GameData.monster_count(mtype)
	var mtotal: int = GameData.monster_total_cost(mtype)
	var income0: int = int(main.sim.income_per_tick(human))
	var monsters0: int = _monster_count(main.sim, "crimson")
	_key(main, KEY_1)
	_check(_monster_count(main.sim, "crimson") == monsters0 + mcount, "鍵 1 一次派 N 隻怪（%d 隻）" % mcount)
	_check(int(main.sim.income_per_tick(human)) > income0, "派怪增加收入")
	var target_lane: int = int(main.sim.target_lane_index("crimson"))
	_check(target_lane == 1, "派怪目標係順時針下一個（1）")
	var lv0: int = int(human.monster_levels.get(mtype, 1))
	human.gold = 500
	_click(main, _center(main._monster_plus_rect(0)))
	_check(int(human.monster_levels.get(mtype, 1)) == lv0 + 1, "撳 + 升級怪獸")
	# 撳怪獸卡身 → 派怪
	monsters0 = _monster_count(main.sim, "crimson")
	human.gold = 500
	_click(main, _center(main._monster_card_rect(0)))
	_check(_monster_count(main.sim, "crimson") == monsters0 + mcount, "撳怪獸卡派怪")
	# 撳塔卡揀卡
	_click(main, _center(main._tower_card_rect(1)))
	_check(main.selected_build == str(human.tower_cards[1]), "撳塔卡揀卡")
	_key(main, KEY_ESCAPE)

	# --- 熱圖／格線／暫停／說明 ---
	_key(main, KEY_F3)
	_check(main.show_heat == true, "F3 開熱圖")
	_key(main, KEY_F3)
	_check(main.show_heat == false, "F3 關熱圖")
	_key(main, KEY_G)
	_check(main.show_grid == true, "G 開格線")
	_key(main, KEY_G)
	_key(main, KEY_SPACE)
	_check(main.overlay == "pause", "Space 暫停")
	var t_pause: float = float(main.sim.state.t)
	main._process(0.5)
	_check(float(main.sim.state.t) == t_pause, "暫停期間 sim 唔行")
	# 暫停 → 說明 → 返回暫停 → 繼續
	_click(main, _center(main._pause_help_rect()))
	_check(main.overlay == "help" and main.help_from_pause, "暫停開說明")
	_click(main, _center(main._help_close_rect()))
	_check(main.overlay == "pause", "關說明返暫停")
	_click(main, _center(main._pause_resume_rect()))
	_check(main.overlay == "", "撳繼續解除暫停")
	main._process(0.5)
	_check(float(main.sim.state.t) > t_pause, "繼續後 sim 再行")
	_key(main, KEY_H)
	_check(main.overlay == "help", "H 開說明")
	_key(main, KEY_H)
	_check(main.overlay == "", "H 關說明")
	await process_frame

	# --- 教學自動推進（起塔／派怪） ---
	main.tutorial_active = true
	main.tutorial_step = 0
	human.gold = 500
	_key(main, KEY_Q)
	var cell2: Vector2i = _find_cell(main.sim, 0, "crimson", 12)
	if cell2.x >= 0:
		_click(main, _cell_pos(main, cell2.x, cell2.y))
		_check(main.tutorial_step == 1, "起塔自動推進教學到 step 1")
	_key(main, KEY_1)
	_check(main.tutorial_step == 2, "派怪自動推進教學到 step 2")
	_click(main, _center(main._tutorial_skip_rect()))
	_check(main.tutorial_active == false, "略過教學")
	# 錯誤操作提示（唔夠金）
	human.gold = 0
	_key(main, KEY_W)
	var cell3: Vector2i = _find_cell(main.sim, 0, "crimson", 16)
	if cell3.x >= 0:
		main.selected_build = str(human.tower_cards[0])
		var towers_before: int = _tower_count(main.sim, 0)
		_click(main, _cell_pos(main, cell3.x, cell3.y))
		_check(_tower_count(main.sim, 0) == towers_before, "唔夠金起唔到塔")
		_check(main.toast_text != "", "唔夠金有 toast")
	main.selected_build = ""
	await process_frame

	# --- 被淘汰 → 結算 → 觀戰 ---
	human.hp = 0.0
	human.alive = false
	main._process(1.0 / 30.0)
	_check(main.overlay == "result", "玩家淘汰彈結算")
	_check(main.last_result_title == "你被淘汰", "結算標題：你被淘汰")
	_check(main.last_result_rank >= 2, "淘汰名次 >= 2")
	_check(main.result_awarded == true, "結算發寶箱一次")
	_check(main.meta.chests() == 1, "寶箱 +1")
	_check(main.last_result_chest == 1, "結算顯示寶箱 +1")
	var t_res: float = float(main.sim.state.t)
	main._process(0.5)
	_check(float(main.sim.state.t) == t_res, "結算 overlay 期間 sim 唔行")
	await process_frame
	await process_frame
	# 觀戰
	if main._result_watch_available():
		_click(main, _center(main._result_watch_rect()))
		_check(main.overlay == "" and main.watching == true, "撳觀戰入觀戰模式")
		main._process(1.0)
		_check(float(main.sim.state.t) > t_res, "觀戰期間 sim 行")
		_check(main.overlay == "" or main.overlay == "result", "觀戰唔會再彈淘汰結算")
	else:
		_check(false, "觀戰掣應該可用（sim 仲 running）")
	# 觀戰到結束 → 結算（唔會重複發寶箱）
	main.sim.state.status = "ended"
	main.sim.state.winner = "azure"
	main._process(1.0 / 30.0)
	_check(main.overlay == "result", "打完彈最終結算")
	_check(main.last_result_chest == 0, "唔會重複發寶箱")
	_check(main.meta.chests() == 1, "寶箱數不變")
	_check(main.last_result_title.begins_with("對戰結束"), "已淘汰但打完：對戰結束（%s）" % main.last_result_title)
	_check(main.last_result_rows.size() == 4, "結算排名表有 4 隊")
	var human_row_ok: bool = false
	for row_i in main.last_result_rows:
		_check(row_i.has("rank") and row_i.has("hp") and row_i.has("eliminated_at") and row_i.has("killed_bounty") and row_i.has("alive"), "排名表欄位齊全")
		if str(row_i.get("player", "")) == "crimson" and not bool(row_i.get("alive", true)):
			human_row_ok = true
			_check(int(row_i.get("rank", 0)) == 4, "淘汰玩家排第 4")
	_check(human_row_ok, "排名表有我哋淘汰行")
	# 再嚟一場（Enter）
	_key(main, KEY_ENTER)
	_check(main.screen == main.SCREEN_BATTLE and main.overlay == "", "Enter 再嚟一場")
	_check(main.tutorial_active == false, "第二場唔再彈教學")
	_check(main.meta.chests() == 1, "重開唔影響寶箱")
	_check(main.sim.state.status == "running", "新一場 running")
	# 暫停 → 重開
	_key(main, KEY_SPACE)
	_click(main, _center(main._pause_restart_rect()))
	_check(main.overlay == "" and main.sim.state.status == "running", "暫停撳重新開始")
	# 暫停 → 返主選單
	_key(main, KEY_SPACE)
	_click(main, _center(main._pause_menu_rect()))
	_check(main.screen == main.SCREEN_MENU and main.sim == null, "暫停撳返主選單")

	# --- 卡牌收藏：開箱／升星 ---
	_key(main, KEY_C)
	_check(main.screen == main.SCREEN_COLLECTION, "C 入卡牌收藏")
	await process_frame
	await process_frame
	_click(main, _center(main._collection_open_rect()))
	_check(main.collection_reveal.size() == 3, "開箱抽 3 張")
	_check(str(main.collection_reveal[0].get("card_id", "")) == "mossling", "寶箱第 1 張 mossling（木）")
	_check(str(main.collection_reveal[1].get("card_id", "")) == "arrow", "寶箱第 2 張 arrow")
	_check(str(main.collection_reveal[2].get("card_id", "")) == "grunt", "寶箱第 3 張 grunt")
	_check(main.meta.get_copies("mossling") == 1 and main.meta.get_copies("arrow") == 1 and main.meta.get_copies("grunt") == 1, "開箱每張 +1 複製")
	_check(main.meta.chests() == 0, "開箱扣寶箱")
	_check(main.toast_text != "", "開箱有 toast")
	await process_frame
	# 五階篩選
	_click(main, _center(main._collection_filter_rect(1)))
	_check(main.collection_filter == "tower" and main._collection_filtered_ids().size() == 12, "收藏篩選：塔 12 張")
	_click(main, _center(main._collection_filter_rect(2)))
	_check(main.collection_filter == "wood" and main._collection_filtered_ids().size() == 4, "收藏篩選：木 4 張")
	for fid in main._collection_filtered_ids():
		_check(GameData.monster_tier(str(fid)) == "wood", "木篩選只出木怪")
	_click(main, _center(main._collection_filter_rect(6)))
	_check(main.collection_filter == "diamond" and main._collection_filtered_ids().size() == 4, "收藏篩選：鑽 4 張")
	_click(main, _center(main._collection_filter_rect(0)))
	_check(main.collection_filter == "all" and main._collection_filtered_ids().size() == 32, "收藏篩選：全部 32 張")
	await process_frame
	# 冇寶箱再開 → 失敗提示
	_click(main, _center(main._collection_open_rect()))
	_check(main.meta.chests() == 0, "冇寶箱唔會負數")
	# 升星：俾夠複製
	var cid: String = str(GameData.ALL_CARD_IDS[0])
	main.meta.card_entry(cid)["copies"] = 10
	var idx: int = GameData.ALL_CARD_IDS.find(cid)
	_click(main, _center(main._collection_star_rect(idx)))
	_check(main.meta.get_stars(cid) == 2, "複製夠升 2★")
	_check(main.meta.get_copies(cid) == 0, "升星扣複製")
	_check(main.toast_text != "", "升星有 toast")
	# 未夠複製再撳 → 唔升
	_click(main, _center(main._collection_star_rect(idx)))
	_check(main.meta.get_stars(cid) == 2, "複製唔夠唔會升星")
	# 滿星
	var cid2: String = str(GameData.ALL_CARD_IDS[GameData.ALL_CARD_IDS.size() - 1])
	main.meta.card_entry(cid2)["stars"] = 3
	_click(main, _center(main._collection_star_rect(GameData.ALL_CARD_IDS.find(cid2))))
	_check(main.meta.get_stars(cid2) == 3, "已滿星撳星掣唔變")
	await process_frame
	# --- 卡牌詳情彈窗 ---
	# 所有卡牌資料輔助齊全
	for any_id in GameData.ALL_CARD_IDS:
		var aid: String = str(any_id)
		var atiles: Array = main._card_detail_stat_tiles(aid)
		var asub: String = main._card_detail_subtitle(aid)
		_check(atiles.size() == 6, "詳情屬性格 6 格：" + aid)
		_check(main._card_detail_trait_lines(aid).size() >= 1, "詳情有特性行：" + aid)
		_check(asub != "", "詳情有副標題：" + aid)
		_check(main._card_detail_badge(aid) != "", "詳情有徽章：" + aid)
		_check(main._card_detail_desc(aid) != "", "詳情有描述：" + aid)
		var hot_tile: Dictionary = atiles[0]
		_check(bool(hot_tile.get("hot", false)), "詳情首格突出局內 Lv1 金額：" + aid)
		if GameData.TOWERS.has(aid):
			var tcost: int = int(GameData.TOWERS[aid]["cost"])
			_check(str(hot_tile.get("label", "")) == "局內1級造塔", "塔詳情首格標籤係局內1級造塔：" + aid)
			_check(str(hot_tile.get("value", "")) == "%d 金" % tcost, "塔詳情首格金額 = 局內 Lv1 造塔費 %d：" % tcost + aid)
			_check(asub.contains("局內 Lv1 造塔 %d 金" % tcost), "塔副標題有局內 Lv1 造塔金額：" + aid)
		else:
			var mcost: int = GameData.monster_total_cost(aid)
			_check(str(hot_tile.get("label", "")) == "局內1級放怪", "怪詳情首格標籤係局內1級放怪：" + aid)
			_check(str(hot_tile.get("value", "")) == "%d 金" % mcost, "怪詳情首格金額 = 局內 Lv1 放怪總額 %d：" % mcost + aid)
			_check(asub.contains("局內 Lv1 放怪") and asub.contains("%d 金" % mcost), "怪副標題有局內 Lv1 放怪金額：" + aid)
	# 彈窗尺寸經過收細
	var detail_r: Rect2 = main._collection_detail_rect()
	_check(detail_r.size.x <= 470.0 and detail_r.size.y <= 640.0, "詳情彈窗已收細 (%dx%d)" % [int(detail_r.size.x), int(detail_r.size.y)])
	_check(detail_r.position.x > 0.0 and detail_r.position.y > 0.0 and detail_r.end.x < float(GameData.CANVAS_W) and detail_r.end.y < float(GameData.CANVAS_H), "詳情彈窗置中喺畫面內")
	# 撳卡片本體開詳情（cid 係塔、2★、複製 0）
	var cidx: int = GameData.ALL_CARD_IDS.find(cid)
	_click(main, _center(main._collection_card_rect(cidx)))
	_check(main.overlay == "card_detail" and main.collection_selected == cid, "撳卡片開詳情彈窗")
	_check(main._card_detail_kind(cid) == "tower", "塔詳情類型正確")
	await process_frame
	# 視窗內非按鈕位置唔會閂
	_click(main, Vector2(main._collection_detail_rect().position.x + 30.0, main._collection_detail_rect().position.y + 300.0))
	_check(main.overlay == "card_detail", "撳視窗空白位唔會閂")
	# 複製不足：撳升星掣唔升
	main.meta.card_entry(cid)["copies"] = 0
	_click(main, _center(main._card_detail_star_rect()))
	_check(main.meta.get_stars(cid) == 2 and main.overlay == "card_detail", "詳情內複製不足唔會升星")
	# 複製夠：視窗內升星掣升到 3★
	var need3: int = main.meta.next_star_cost(cid)
	_check(need3 > 0, "2★→3★ 有消耗")
	main.meta.card_entry(cid)["copies"] = need3
	_click(main, _center(main._card_detail_star_rect()))
	_check(main.meta.get_stars(cid) == 3 and main.meta.get_copies(cid) == 0, "詳情內升星掣升 3★ 並扣複製")
	# 已滿星再撳唔變
	_click(main, _center(main._card_detail_star_rect()))
	_check(main.meta.get_stars(cid) == 3, "詳情內已滿星唔再升")
	# 關閉掣
	_click(main, _center(main._card_detail_close_rect()))
	_check(main.overlay == "" and main.collection_selected == "", "詳情關閉掣閂窗")
	# 鍵盤：U 升星、←／→ 切換、Esc 閂
	var kid: String = str(GameData.ALL_CARD_IDS[1])
	var kidx: int = GameData.ALL_CARD_IDS.find(kid)
	main.meta.card_entry(kid)["stars"] = 1
	main.meta.card_entry(kid)["copies"] = main.meta.next_star_cost(kid)
	_click(main, _center(main._collection_card_rect(kidx)))
	_check(main.overlay == "card_detail" and main.collection_selected == kid, "第二張卡開詳情")
	_key(main, KEY_U)
	_check(main.meta.get_stars(kid) == 2, "詳情按 U 升星")
	var sel_before: String = main.collection_selected
	_key(main, KEY_RIGHT)
	_check(main.collection_selected != sel_before and main.overlay == "card_detail", "詳情按 → 切換下一張")
	_key(main, KEY_LEFT)
	_check(main.collection_selected == sel_before, "詳情按 ← 切返上一張")
	_key(main, KEY_ESCAPE)
	_check(main.overlay == "" and main.collection_selected == "", "詳情按 Esc 閂窗")
	# 撳背景閂窗
	_click(main, _center(main._collection_card_rect(kidx)))
	_check(main.overlay == "card_detail", "再開詳情")
	_click(main, Vector2(80.0, 400.0))
	_check(main.overlay == "" and main.collection_selected == "", "撳背景閂詳情")
	# 還原 cid 星數，等後面持久化檢查維持 2★
	main.meta.card_entry(cid)["stars"] = 2
	await process_frame
	# 返回主選單（Esc）＋ 主選單 C 再入
	_key(main, KEY_ESCAPE)
	_check(main.screen == main.SCREEN_MENU, "Esc 由收藏返主選單")
	main.meta.add_chests(2)
	main.meta.save_profile()
	main.queue_free()
	await process_frame

	# --- 新實例：profile 持久化（教學已睇、靜音、牌組、星數、寶箱） ---
	var main2 = load("res://scripts/main.gd").new()
	main2.profile_path = TEST_PROFILE
	main2.fixed_seed = 424242
	main2.chest_rng = Mulberry32.new(1)
	get_root().add_child(main2)
	await process_frame
	_check(main2.meta.tutorial_seen == true, "重開仍記得已睇教學")
	_check(main2.meta.get_stars(cid) == 2, "重開保留星數")
	_check(main2.meta.chests() == 2, "重開保留寶箱")
	_check(main2.meta.get_deck().get("tower_cards", []).size() == 6, "重開保留牌組")
	# 第二次實例開波冇教學 banner
	_click(main2, _center(main2._menu_play_rect()))
	_click(main2, _center(main2._deck_confirm_rect()))
	_check(main2.screen == main2.SCREEN_BATTLE and main2.tutorial_active == false, "已睇教學唔再彈 banner")
	# 撳說明掣／靜音掣（對戰中）
	_click(main2, _center(main2._help_btn_rect()))
	_check(main2.overlay == "help", "對戰撳說明掣開說明")
	_click(main2, _center(main2._help_close_rect()))
	_check(main2.overlay == "", "閂埋說明返對戰")
	var muted_before: bool = main2.meta.muted
	_click(main2, _center(main2._mute_btn_rect()))
	_check(main2.meta.muted != muted_before and main2.sfx.muted == main2.meta.muted, "對戰撳靜音掣同步")
	_click(main2, _center(main2._mute_btn_rect()))
	# 撳重開掣
	var t_old: float = float(main2.sim.state.t)
	_click(main2, _center(main2._restart_btn_rect()))
	_check(main2.screen == main2.SCREEN_BATTLE and main2.overlay == "", "對戰撳重開掣重開")
	_check(float(main2.sim.state.t) < t_old + 0.5, "重開 sim 時間歸零")
	main2.queue_free()
	await process_frame

	_remove_profile()
	if failures == 0:
		print("UI SMOKE PASSED (%d checks)" % checks)
		quit(0)
	else:
		print("UI SMOKE FAILED: %d / %d checks failed" % [failures, checks])
		quit(1)


func _tower_count(sim, lane: int) -> int:
	var n: int = 0
	for tw in sim.state.towers:
		if tw.lane == lane:
			n += 1
	return n


func _monster_count(sim, owner_id: String) -> int:
	var n: int = 0
	for m in sim.state.monsters:
		if m.alive and m.owner == owner_id:
			n += 1
	return n


func _log_has(main, needle: String) -> bool:
	for line in main.log_lines:
		if str(line.get("text", "")).find(needle) >= 0:
			return true
	return false
