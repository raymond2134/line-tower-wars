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


func _approx(a: float, b: float, eps: float = 1e-6) -> bool:
	return absf(a - b) <= eps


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

	# 頂欄排版：下次收入緊接收入；波數條喺右上角用時下面。
	var inc_timer: Rect2 = main._income_timer_rect()
	var wave_panel: Rect2 = main._wave_panel_rect()
	_check(inc_timer.position.x >= 740.0 and inc_timer.end.x <= 910.0, "下次收入倒數喺收入後面、生命之前")
	_check(wave_panel.position.x >= 1434.0 and wave_panel.end.x <= 1590.01, "波數條靠右對齊頂欄右邊")
	_check(wave_panel.position.y >= GameData.TOP_H and wave_panel.end.y <= 90.0, "波數條喺頂欄下方右上角")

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

	# --- 屬性表 ---
	_check(main._menu_table_rect().position.y > main._menu_mute_rect().end.y, "屬性表掣喺音效掣下面")
	_click(main, _center(main._menu_table_rect()))
	_check(main.screen == main.SCREEN_TABLE and main.overlay == "", "主選單撳屬性表開啟")
	_check(main.table_tab == 0 and main.table_sel_tower == 0, "屬性表預設塔分頁、第一行")
	main.queue_redraw()
	await process_frame
	_click(main, _center(main._table_tab_rect(1)))
	_check(main.table_tab == 1, "撳怪獸 tab 切換")
	_click(main, _center(main._table_row_rect(1, 3)))
	_check(main.table_sel_monster == 3, "撳怪獸第 4 行選取")
	_key(main, KEY_UP)
	_check(main.table_sel_monster == 2, "↑ 上移一行")
	_key(main, KEY_DOWN)
	_key(main, KEY_DOWN)
	_check(main.table_sel_monster == 4, "↓ 下移一行")
	main.queue_redraw()
	await process_frame
	_key(main, KEY_1)
	_check(main.table_tab == 0, "數字 1 切返防禦塔")
	_click(main, _center(main._table_row_rect(0, 5)))
	_check(main.table_sel_tower == 5, "撳塔第 6 行選取")
	main.table_sel_tower = 0
	_key(main, KEY_UP)
	_check(main.table_sel_tower == GameData.TOWER_ORDER.size() - 1, "↑ 由第一行循環去最後一行")
	_key(main, KEY_TAB)
	_check(main.table_tab == 1, "Tab 切去怪獸")
	_key(main, KEY_TAB)
	_check(main.table_tab == 0, "Tab 再切返塔")
	main.queue_redraw()
	await process_frame
	_click(main, _center(main._table_back_rect()))
	_check(main.screen == main.SCREEN_MENU, "屬性表撳返回主選單")
	_key(main, KEY_T)
	_check(main.screen == main.SCREEN_TABLE, "主選單按 T 開屬性表")
	_key(main, KEY_ESCAPE)
	_check(main.screen == main.SCREEN_MENU, "屬性表按 Esc 返主選單")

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

	# --- 牌組 preset：儲存／使用中／載入／覆寫確認／清除確認／鍵盤／未解鎖／損壞 ---
	_check(main.deck_presets.size() == 3 and main.deck_presets[0] == null and main.deck_presets[1] == null and main.deck_presets[2] == null, "牌組預設初始 3 格全空")
	_check(str(main._preset_slot_state(0)["state"]) == "empty", "空格狀態 empty")
	_check(main._preset_save_ready(), "6+6 齊可以儲存")
	var saved_towers: Array = main.deck_towers.duplicate()
	var saved_monsters: Array = main.deck_monsters.duplicate()
	_click(main, _center(main._deck_preset_save_rect(0)))
	_check(main.meta.get_preset(0) != null and main.deck_presets[0] != null, "撳儲存寫入預設 1")
	_check(str(main._preset_slot_state(0)["state"]) == "active", "同而家牌組一樣 → 使用中")
	_click(main, _center(main._deck_preset_load_rect(0)))
	_check(main.deck_towers == saved_towers and main.deck_monsters == saved_monsters and main.toast_text.contains("已經係"), "載入使用中預設只提示唔改牌組")
	_click(main, _center(main._deck_preset_overwrite_rect(0)))
	_check(main.overlay == "" and main.toast_text.contains("唔使覆寫"), "使用中預設唔會開覆寫確認")
	# 改牌組 → 預設變 saved；未齊 6+6 唔可以儲存／覆寫
	_click(main, _center(main._deck_chosen_tower_rect(0)))
	_check(main.deck_towers.size() == 5, "移走一張塔（牌組 5 張）")
	_check(str(main._preset_slot_state(0)["state"]) == "saved", "牌組同預設唔同 → saved")
	_click(main, _center(main._deck_preset_save_rect(2)))
	_check(main.meta.get_preset(2) == null and main.toast_text.contains("揀齊"), "未齊 6+6 唔可以儲存")
	_click(main, _center(main._deck_preset_overwrite_rect(0)))
	_check(main.overlay == "" and main.toast_text.contains("揀齊"), "未齊 6+6 唔開覆寫確認")
	_click(main, _center(main._deck_preset_load_rect(0)))
	_check(main.deck_towers == saved_towers and main.deck_monsters == saved_monsters, "載入預設 1 還原 6+6")
	_check(str(main._preset_slot_state(0)["state"]) == "active", "載入後變使用中")
	# 改次序（內容唔同）→ 覆寫：取消唔改、確定覆寫
	var moved: String = str(main.deck_towers[0])
	_click(main, _center(main._deck_chosen_tower_rect(0)))
	_click(main, _center(main._deck_tower_rect(GameData.TOWER_ORDER.find(moved))))
	_check(main.deck_towers.size() == 6 and str(main.deck_towers[5]) == moved, "改牌組次序（內容唔同）")
	_check(str(main._preset_slot_state(0)["state"]) == "saved", "次序唔同視為唔同牌組")
	_click(main, _center(main._deck_preset_overwrite_rect(0)))
	_check(main.overlay == "deck_preset_confirm" and main.preset_confirm_action == "overwrite", "撳覆寫開確認小窗")
	_click(main, _center(main._deck_preset_confirm_cancel_rect()))
	_check(main.overlay == "" and main.preset_confirm_action == "" and main.meta.get_preset(0) != null and str(main.meta.get_preset(0)["tower_cards"][0]) == str(saved_towers[0]), "覆寫取消唔改預設")
	_click(main, _center(main._deck_preset_overwrite_rect(0)))
	_click(main, _center(main._deck_preset_confirm_ok_rect()))
	_check(main.overlay == "" and main.meta.get_preset(0) != null and str(main.meta.get_preset(0)["tower_cards"][5]) == moved, "覆寫確定寫入新次序")
	_check(str(main._preset_slot_state(0)["state"]) == "active", "覆寫後變使用中")
	# 清除確認：Esc 取消、確定清除
	_click(main, _center(main._deck_preset_clear_rect(0)))
	_check(main.overlay == "deck_preset_confirm" and main.preset_confirm_action == "clear", "撳清除開確認小窗")
	_key(main, KEY_ESCAPE)
	_check(main.overlay == "" and main.preset_confirm_action == "" and main.meta.get_preset(0) != null, "Esc 取消清除")
	_click(main, _center(main._deck_preset_clear_rect(0)))
	_click(main, _center(main._deck_preset_confirm_ok_rect()))
	_check(main.overlay == "" and main.meta.get_preset(0) == null and main.deck_presets[0] == null, "確定清除預設 1")
	# 再儲存、改牌組、鍵盤 1 載入；鍵盤 2 空位提示
	_click(main, _center(main._deck_preset_save_rect(0)))
	_check(main.meta.get_preset(0) != null and str(main._preset_slot_state(0)["state"]) == "active", "再儲存預設 1")
	var preset_towers: Array = main.deck_towers.duplicate()
	var preset_monsters: Array = main.deck_monsters.duplicate()
	_click(main, _center(main._deck_chosen_monster_rect(0)))
	_check(main.deck_monsters.size() == 5, "移走一隻怪（牌組 6+5）")
	_check(str(main._preset_slot_state(0)["state"]) == "saved", "6+5 同預設唔同 → saved")
	_key(main, KEY_1)
	_check(main.deck_towers == preset_towers and main.deck_monsters == preset_monsters, "鍵 1 載入預設 1 還原 6+6")
	_key(main, KEY_2)
	_check(main.toast_text.contains("空"), "鍵 2 空預設有提示")
	# 預設 3：含未解鎖卡 → locked；殘缺 → corrupt；可清除
	main.meta.presets["single"][2] = {
		"tower_cards": ["sniper", "arrow", "cannon", "frost", "watcher", "tesla"],
		"monster_cards": preset_monsters.duplicate(),
		"saved_at": 1,
	}
	main.deck_presets = main.meta.get_presets("single")
	_check(str(main._preset_slot_state(2)["state"]) == "locked", "含未解鎖卡嘅預設 state locked")
	_click(main, _center(main._deck_preset_load_rect(2)))
	_check(main.toast_text.contains("未解鎖") and main.deck_towers == preset_towers, "未解鎖預設唔載入")
	main.meta.presets["single"][2] = {"tower_cards": ["arrow"], "monster_cards": [], "saved_at": 1}
	main.deck_presets = main.meta.get_presets("single")
	_check(str(main._preset_slot_state(2)["state"]) == "corrupt", "殘缺預設 state corrupt")
	_click(main, _center(main._deck_preset_load_rect(2)))
	_check(main.toast_text.contains("損壞") and main.deck_towers == preset_towers, "損壞預設唔載入")
	_click(main, _center(main._deck_preset_clear_rect(2)))
	_click(main, _center(main._deck_preset_confirm_ok_rect()))
	_check(main.meta.get_preset(2) == null and main.deck_presets[2] == null, "損壞預設可以清除")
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
		# 撳塔上「升級」圓圈（滑鼠）
		_click(main, _cell_pos(main, cell0.x, cell0.y))
		human.gold = 500
		var acts: Array = main._tower_action_buttons()
		_check(acts.size() == 2, "揀自己座塔彈出兩個選項圓圈（%d）" % acts.size())
		var up_act: Dictionary = {}
		var sell_act: Dictionary = {}
		for a in acts:
			if str(a["kind"]) == "upgrade":
				up_act = a
			elif str(a["kind"]) == "sell":
				sell_act = a
		_check(not up_act.is_empty() and not sell_act.is_empty(), "有升級同拆除兩個選項")
		if not up_act.is_empty() and not sell_act.is_empty():
			_check(Vector2(up_act["center"]).x < Vector2(sell_act["center"]).x, "左邊升級、右邊拆除")
			_check(Vector2(up_act["center"]).distance_to(_cell_pos(main, cell0.x, cell0.y)) < 70.0, "圓圈貼近座塔")
		var lv_before: int = tw.level
		if not up_act.is_empty():
			_click(main, Vector2(up_act["center"]))
		_check(tw.level == lv_before + 1, "撳升級圓圈升級")
		# Lv3 滿級（1★）：兩個圓圈都變灰
		acts = main._tower_action_buttons()
		var all_disabled := acts.size() == 2
		for a in acts:
			if bool(a["enabled"]):
				all_disabled = false
		_check(all_disabled, "滿級／已升級：圓圈選項變灰")
		# 撳拆除圓圈賣 Lv1 塔
		_key(main, KEY_Q)
		var cell2: Vector2i = _find_cell(main.sim, 0, "crimson", cell1.x + 1 if cell1.x >= 0 else cell0.x + 1)
		human.gold = 500
		if cell2.x >= 0:
			_click(main, _cell_pos(main, cell2.x, cell2.y))
			var tw2 = main._tower_at(0, cell2.x, cell2.y)
			if tw2 != null:
				_click(main, _cell_pos(main, cell2.x, cell2.y))
				var g_b2: int = int(human.gold)
				var sell_btn: Dictionary = {}
				for a in main._tower_action_buttons():
					if str(a["kind"]) == "sell":
						sell_btn = a
				_check(not sell_btn.is_empty() and bool(sell_btn["enabled"]), "Lv1 塔拆除圓圈可用")
				if not sell_btn.is_empty():
					_click(main, Vector2(sell_btn["center"]))
				_check(main._tower_at(0, cell2.x, cell2.y) == null, "撳拆除圓圈賣走 Lv1 塔")
				_check(int(human.gold) > g_b2, "拆除有退金")
				_check(main.selected_tower_id == -1, "拆除後清選取")
		# 取消選取：Esc 一次清選取（唔會暫停）
		_click(main, _cell_pos(main, cell0.x, cell0.y))
		_check(main.selected_tower_id == tw.id, "再撳塔重新揀返")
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
	# 自己派嘅怪被殺：唔再喺戰鬥紀錄通報（擊殺特效／賞金照舊）。
	var logs_before: int = main.log_lines.size()
	main._process_events([
		{"event": "kill", "defender": "crimson", "owner": "crimson", "lane": 0, "monster_type": "grunt", "x": 1.0, "y": 5.0, "bounty": 0},
		{"event": "kill", "defender": "azure", "owner": "crimson", "lane": 0, "monster_type": "brute", "x": 1.0, "y": 5.0, "bounty": 0},
	])
	_check(main.log_lines.size() == logs_before and not _log_has(main, "死咗"), "自己派嘅怪被殺唔加戰鬥紀錄通知")
	# 撳場上怪獸 → 打開屬性面板（唔再靠滑鼠停留）
	_click(main, _center(main._faction_rect(target_lane)))
	_check(main.active_lane == target_lane, "切去有怪嗰條賽道")
	main.camera_x = 0.0
	main.sim.state.t = float(GameData.SUMMON_LOCK) + 30.0
	main.sim.state.next_income_at = main.sim.state.t + 9999.0
	main.sim.state.next_base_wave_at = 9999.0
	var pick_m = null
	for m in main.sim.state.monsters:
		if not m.alive or m.lane != target_lane or m.spawn_delay > 0.0:
			continue
		if not main.sim.is_visible_to(m, main._human_id()):
			continue
		var sx: float = main.battle_view.lane_px(m.x, m.y).x - main.camera_x
		if sx >= 0.0 and sx <= float(GameData.VIEW_W):
			pick_m = m
			break
	_check(pick_m != null, "賽道上有可撳嘅怪")
	if pick_m != null:
		var mp: Vector2 = main.battle_view.lane_px(pick_m.x, pick_m.y) - Vector2(main.camera_x, 0.0)
		_motion(main, mp)
		_check(main._selected_monster() == null, "單純滑鼠停留唔會開場上怪獸面板")
		_click(main, mp)
		_check(main.selected_monster_id == int(pick_m.id), "撳場上怪獸會揀中佢")
		_check(main._selected_monster() == pick_m, "揀中嘅怪可以攞嚟開屬性面板")
		_check(main._monster_panel_lines(pick_m, 320.0).size() >= 5, "怪獸屬性面板有內容（HP／護甲／速度／賞金／特性）")
		_click(main, mp)
		_check(main._selected_monster() == null and main.selected_monster_id == -1, "再撳同一隻怪會收返面板")
		_click(main, mp)
		_key(main, KEY_ESCAPE)
		_check(main.selected_monster_id == -1, "Esc 收起怪獸面板但唔暫停")
		_check(main.overlay == "", "Esc 收面板唔會開暫停")
	# 對手嘅隱形怪：撳唔到（唔喺場上顯示）
	var shade = main.sim.spawn_monster_at("azure", target_lane, "shade", 20.0, 2.0)
	shade.spawn_delay = 0.0
	var sh_pos: Vector2 = main.battle_view.lane_px(shade.x, shade.y) - Vector2(main.camera_x, 0.0)
	_check(main._monster_at(sh_pos) == null, "對手隱形怪喺場上撳唔到")
	shade.marked_until = float(main.sim.state.t) + 5.0
	_check(main._monster_at(sh_pos) == shade, "被標記嘅隱形怪就撳得到")
	shade.marked_until = 0.0
	shade.alive = false
	# 滑鼠停留右下角放怪卡 → 完整屬性面板資料
	_motion(main, _center(main._monster_card_rect(0)))
	var hc: Dictionary = main._hover_card_info()
	_check(str(hc.get("kind", "")) == "monster", "滑鼠停留怪獸卡認到係怪獸卡")
	if str(hc.get("kind", "")) == "monster":
		var cid0: String = str(hc["id"])
		var lv0c: int = int(human.monster_levels.get(cid0, 1))
		var clines: Array = main._monster_card_panel_lines(cid0, lv0c, main.meta.get_stars(cid0), 320.0)
		var has_lv: bool = false
		var has_trait: bool = (GameData.MONSTERS[cid0].get("traits", []) as Array).is_empty()
		for ln in clines:
			var txt: String = str(ln.get("t", ""))
			if txt.find("Lv3：") >= 0 or txt.find("Lv5") >= 0:
				has_lv = true
			for tr in GameData.MONSTERS[cid0].get("traits", []):
				if GameData.TRAIT_TEXT.has(tr) and txt.find(str(GameData.TRAIT_TEXT[tr])) >= 0:
					has_trait = true
		_check(has_lv, "怪獸卡面板有 Lv3／Lv5 效果")
		_check(has_trait, "怪獸卡面板有特性說明")
		_check(clines.size() >= 5, "怪獸卡面板有完整屬性")
	_motion(main, Vector2(800.0, 60.0))
	_check(main._hover_card_info().is_empty(), "滑鼠離開怪獸卡就冇卡片面板")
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
	_click(main, _center(main._faction_rect(0)))
	_check(main.active_lane == 0, "切返自己賽道 0")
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

	# --- 卡牌收藏：開箱／篩選／快速篩選／升星確認／混合支付／萬用轉化 ---
	_key(main, KEY_C)
	_check(main.screen == main.SCREEN_COLLECTION, "C 入卡牌收藏")
	_check(main.collection_filter == "all" and main.overlay == "", "入收藏預設全部 filter")
	await process_frame
	await process_frame
	# 先切去「塔」filter，開箱後應重設為「全部」
	_click(main, _center(main._collection_filter_rect(1)))
	_check(main.collection_filter == "tower", "切去塔 filter")
	_click(main, _center(main._collection_open_rect()))
	_check(main.collection_reveal.size() == 3, "開箱抽 3 張")
	_check(str(main.collection_reveal[0].get("card_id", "")) == "mossling", "寶箱第 1 張 mossling（木）")
	_check(str(main.collection_reveal[1].get("card_id", "")) == "arrow", "寶箱第 2 張 arrow")
	_check(str(main.collection_reveal[2].get("card_id", "")) == "grunt", "寶箱第 3 張 grunt")
	for rv in main.collection_reveal:
		_check(str(rv.get("kind", "")) == "shard" and int(rv.get("amount", 0)) == 1 and int(rv.get("after", -1)) == 1, "開箱派 1 份原始碎片（after=1）")
	_check(main.meta.get_shards("mossling") == 1 and main.meta.get_shards("arrow") == 1 and main.meta.get_shards("grunt") == 1, "開箱每張原始碎片 +1")
	_check(main.meta.chests() == 0, "開箱扣寶箱")
	_check(main.collection_filter == "all", "開箱後 filter 重設為全部")
	_check(main.toast_text.contains("碎片"), "開箱有 toast")
	await process_frame
	# 揭示緊：規則掣位置被揭示列佔住 → 撳落去開詳情而唔係規則窗
	_click(main, _center(main._collection_rules_rect()))
	_check(main.overlay == "card_detail" and main.collection_selected == "grunt", "揭示緊撳揭示列開詳情（唔會開規則窗）")
	_key(main, KEY_ESCAPE)
	_check(main.overlay == "" and main.collection_selected == "", "閂詳情返收藏")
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
	# 冇寶箱再開 → 失敗提示、唔影響 filter
	_click(main, _center(main._collection_open_rect()))
	_check(main.meta.chests() == 0, "冇寶箱唔會負數")
	_check(main.collection_filter == "all", "冇寶箱開箱失敗唔影響 filter")

	# 快速篩選 chips：可解鎖／可升星
	var sniper_cost: int = GameData.card_unlock_cost("sniper")
	main.meta.card_entry("sniper")["shards"] = sniper_cost
	main.meta.card_entry("arrow")["shards"] = GameData.star_shard_cost("arrow", 2)
	var counts0: Dictionary = main._collection_counts()
	_check(int(counts0["unlocked"]) == 12 and int(counts0["unlockable"]) == 1 and int(counts0["ready"]) == 1, "計數：已解鎖 12／可解鎖 1／可升星 1")
	_click(main, _center(main._collection_unlockable_rect()))
	_check(main.collection_filter == "unlockable" and main._collection_filtered_ids() == ["sniper"], "可解鎖 chip 篩選")
	_click(main, _center(main._collection_unlockable_rect()))
	_check(main.collection_filter == "all", "再撳可解鎖 chip 取消篩選")
	_click(main, _center(main._collection_ready_rect()))
	_check(main.collection_filter == "ready" and main._collection_filtered_ids() == ["arrow"], "可升星 chip 篩選")
	_click(main, _center(main._collection_ready_rect()))
	_check(main.collection_filter == "all", "再撳可升星 chip 取消篩選")

	# grid 升星掣：開確認窗（取消／×／Esc／確定）
	var cid: String = str(GameData.ALL_CARD_IDS[0])
	var idx: int = GameData.ALL_CARD_IDS.find(cid)
	_check(cid == "arrow" and main.meta.get_stars(cid) == 1, "arrow 仲係 1★")
	var need2: int = GameData.star_shard_cost(cid, 2)
	_check(need2 == 10, "木階 2★ 成本 10")
	_click(main, _center(main._collection_star_rect(idx)))
	_check(main.star_confirm_card_id == cid and main.meta.get_stars(cid) == 1 and main.meta.get_shards(cid) == 10, "撳升星開確認窗，未即刻升")
	_click(main, _center(main._confirm_cancel_rect()))
	_check(main.star_confirm_card_id == "" and main.meta.get_stars(cid) == 1 and main.meta.get_shards(cid) == 10, "取消確認唔升唔扣碎片")
	_click(main, _center(main._collection_star_rect(idx)))
	_click(main, _center(main._confirm_close_rect()))
	_check(main.star_confirm_card_id == "" and main.meta.get_stars(cid) == 1, "× 關閉確認窗唔升")
	_click(main, _center(main._collection_star_rect(idx)))
	_key(main, KEY_ESCAPE)
	_check(main.star_confirm_card_id == "" and main.meta.get_stars(cid) == 1 and main.overlay == "", "Esc 取消確認窗")
	_click(main, _center(main._collection_star_rect(idx)))
	_click(main, _center(main._confirm_ok_rect()))
	_check(main.star_confirm_card_id == "" and main.meta.get_stars(cid) == 2 and main.meta.get_shards(cid) == 0, "確認 OK 升 2★ 並扣原始碎片")
	_check(main.toast_text.contains("2★"), "升星有 toast")
	# 唔夠碎片再撳 → 唔開確認窗
	_click(main, _center(main._collection_star_rect(idx)))
	_check(main.star_confirm_card_id == "" and main.meta.get_stars(cid) == 2, "碎片唔夠唔開確認窗")
	_check(main.toast_text.contains("碎片不足"), "碎片唔夠有提示")

	# 混合支付：原始先、萬用補尾（4★→5★）
	var gidx: int = GameData.ALL_CARD_IDS.find("grunt")
	var grunt_cost: int = GameData.star_shard_cost("grunt", 5)
	_check(GameData.card_tier("grunt") == "wood" and grunt_cost == 40, "grunt 木階 5★ 成本 40")
	main.meta.card_entry("grunt")["stars"] = 4
	main.meta.card_entry("grunt")["shards"] = 35
	main.meta.inventory["universal_shards"]["wood"] = 5
	var pay_mix: Dictionary = main.meta.split_payment("grunt", grunt_cost)
	_check(int(pay_mix["original"]) == 35 and int(pay_mix["universal"]) == 5 and bool(pay_mix["can_pay"]), "混合支付：原始 35＋萬用 5")
	_click(main, _center(main._collection_star_rect(gidx)))
	_check(main.star_confirm_card_id == "grunt" and main.meta.get_stars("grunt") == 4, "4★→5★ 開確認窗")
	_click(main, _center(main._confirm_ok_rect()))
	_check(main.meta.get_stars("grunt") == 5 and main.meta.get_shards("grunt") == 0 and main.meta.get_universal("wood") == 0, "5★ 扣原始＋萬用")
	_check(main.toast_text.contains("5★") and main.toast_text.contains("Lv5"), "5★ toast 提 Lv5")
	_click(main, _center(main._collection_star_rect(gidx)))
	_check(main.star_confirm_card_id == "" and main.meta.get_stars("grunt") == 5, "已滿星唔再升")
	_check(main.toast_text.contains("滿星"), "已滿星有提示")

	# 5★ 多出碎片轉同階萬用（1:1）
	var midx: int = GameData.ALL_CARD_IDS.find("mossling")
	main.meta.card_entry("mossling")["stars"] = 4
	main.meta.card_entry("mossling")["shards"] = 45
	main.meta.inventory["universal_shards"]["wood"] = 0
	_click(main, _center(main._collection_star_rect(midx)))
	_click(main, _center(main._confirm_ok_rect()))
	_check(main.meta.get_stars("mossling") == 5 and main.meta.get_shards("mossling") == 0 and main.meta.get_universal("wood") == 5, "5★ 多出 5 碎片轉木萬用")
	_check(main.toast_text.contains("萬能"), "5★ 轉化有 toast")

	# 揭示列清除＋規則窗
	_check(not main.collection_reveal.is_empty(), "揭示列仲喺度")
	_click(main, _center(main._collection_reveal_clear_rect()))
	_check(main.collection_reveal.is_empty(), "撳清除收埋揭示列")
	_click(main, _center(main._collection_rules_rect()))
	_check(main.overlay == "collection_rules", "撳規則開規則窗")
	await process_frame
	_click(main, _center(main._rules_panel_rect()))
	_check(main.overlay == "collection_rules", "撳規則窗空白位唔會閂")
	_key(main, KEY_ESCAPE)
	_check(main.overlay == "", "Esc 閂規則窗")
	_click(main, _center(main._collection_rules_rect()))
	_click(main, _center(main._rules_close_rect()))
	_check(main.overlay == "", "規則窗 × 閂")
	_click(main, _center(main._collection_rules_rect()))
	_click(main, _center(main._rules_done_rect()))
	_check(main.overlay == "", "規則窗「明白」閂")
	_click(main, _center(main._collection_rules_rect()))
	_click(main, Vector2(80.0, 400.0))
	_check(main.overlay == "", "撳規則窗外背景閂")

	# 未解鎖詳情＋解鎖確認窗
	var sidx: int = GameData.ALL_CARD_IDS.find("sniper")
	_check(main.collection_filter == "all", "而家 filter 全部")
	_click(main, _center(main._collection_card_rect(sidx)))
	_check(main.overlay == "card_detail" and main.collection_selected == "sniper", "撳未解鎖卡開詳情")
	_check(not main.meta.is_unlocked("sniper") and main.meta.get_stars("sniper") == 1, "未解鎖詳情顯示當 1★")
	_click(main, _center(main._card_detail_unlock_rect()))
	_check(main.unlock_confirm_card_id == "sniper" and not main.meta.is_unlocked("sniper"), "撳解鎖開確認窗")
	await process_frame
	_key(main, KEY_ESCAPE)
	_check(main.unlock_confirm_card_id == "" and main.overlay == "card_detail" and not main.meta.is_unlocked("sniper"), "Esc 取消解鎖確認，返詳情")
	_click(main, _center(main._card_detail_unlock_rect()))
	_click(main, _center(main._confirm_cancel_rect()))
	_check(main.unlock_confirm_card_id == "" and main.overlay == "card_detail" and not main.meta.is_unlocked("sniper"), "取消掣唔解鎖")
	_click(main, _center(main._card_detail_unlock_rect()))
	_click(main, _center(main._confirm_ok_rect()))
	_check(main.meta.is_unlocked("sniper") and main.meta.get_stars("sniper") == 1 and main.meta.get_shards("sniper") == 0, "確認解鎖：1★、扣原始碎片")
	_check(main.overlay == "card_detail" and main.collection_selected == "sniper", "解鎖後返詳情")
	_check(main.toast_text.contains("解鎖"), "解鎖有 toast")
	# 解鎖後碎片不足：詳情升星掣唔開確認
	_click(main, _center(main._card_detail_star_rect()))
	_check(main.star_confirm_card_id == "" and main.meta.get_stars("sniper") == 1, "解鎖後碎片不足唔開升星確認")
	# 金階 2★ 成本 6；詳情內確認升星（Enter）
	_check(GameData.star_shard_cost("sniper", 2) == 6, "金階 2★ 成本 6")
	main.meta.card_entry("sniper")["shards"] = 6
	_click(main, _center(main._card_detail_star_rect()))
	_check(main.star_confirm_card_id == "sniper" and main.meta.get_stars("sniper") == 1, "詳情內撳升星開確認窗")
	_key(main, KEY_ENTER)
	_check(main.star_confirm_card_id == "" and main.meta.get_stars("sniper") == 2 and main.overlay == "card_detail", "Enter 確認升星返詳情")
	_click(main, _center(main._card_detail_close_rect()))
	_check(main.overlay == "" and main.collection_selected == "", "詳情關閉掣閂窗")
	# 完全未夠碎片嘅未解鎖卡：撳詳情解鎖掣只提示
	_click(main, _center(main._collection_card_rect(GameData.ALL_CARD_IDS.find("titan"))))
	_check(main.overlay == "card_detail" and main.collection_selected == "titan", "開 titan 未解鎖詳情")
	_click(main, _center(main._card_detail_unlock_rect()))
	_check(main.unlock_confirm_card_id == "" and main.toast_text.contains("仲差") and not main.meta.is_unlocked("titan"), "碎片唔夠唔開解鎖確認")
	_click(main, _center(main._card_detail_close_rect()))
	_check(main.overlay == "", "閂 titan 詳情")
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
	# 撳卡片本體開詳情（cid 係塔、2★、碎片 0）
	var cidx: int = GameData.ALL_CARD_IDS.find(cid)
	_click(main, _center(main._collection_card_rect(cidx)))
	_check(main.overlay == "card_detail" and main.collection_selected == cid, "撳卡片開詳情彈窗")
	_check(main._card_detail_kind(cid) == "tower", "塔詳情類型正確")
	await process_frame
	# 視窗內非按鈕位置唔會閂
	_click(main, Vector2(main._collection_detail_rect().position.x + 30.0, main._collection_detail_rect().position.y + 300.0))
	_check(main.overlay == "card_detail", "撳視窗空白位唔會閂")
	# 碎片不足：撳升星掣唔開確認、唔升
	main.meta.card_entry(cid)["shards"] = 0
	_click(main, _center(main._card_detail_star_rect()))
	_check(main.star_confirm_card_id == "" and main.meta.get_stars(cid) == 2 and main.overlay == "card_detail", "詳情內碎片不足唔會開升星確認")
	# 碎片夠：視窗內升星掣開確認 → 確定升 3★（局內 Lv4）
	var need3: int = GameData.star_shard_cost(cid, 3)
	_check(need3 == 20, "木階 2★→3★ 成本 20")
	main.meta.card_entry(cid)["shards"] = need3
	_click(main, _center(main._card_detail_star_rect()))
	_check(main.star_confirm_card_id == cid and main.meta.get_stars(cid) == 2, "詳情內撳升星開確認窗")
	_click(main, _center(main._confirm_ok_rect()))
	_check(main.meta.get_stars(cid) == 3 and main.meta.get_shards(cid) == 0 and main.overlay == "card_detail", "詳情內確認升 3★ 並扣碎片")
	_check(main.toast_text.contains("Lv4"), "3★ toast 提局內 Lv4")
	# 3★ 但碎片唔夠再撳：唔升唔開確認
	_click(main, _center(main._card_detail_star_rect()))
	_check(main.star_confirm_card_id == "" and main.meta.get_stars(cid) == 3, "詳情內碎片不足唔再升")
	# 5★ 滿星：撳升星掣唔會再開確認
	main.meta.card_entry(cid)["stars"] = 5
	_click(main, _center(main._card_detail_star_rect()))
	_check(main.star_confirm_card_id == "" and main.meta.get_stars(cid) == 5, "詳情內已滿星唔再升")
	main.meta.card_entry(cid)["stars"] = 3
	# 關閉掣
	_click(main, _center(main._card_detail_close_rect()))
	_check(main.overlay == "" and main.collection_selected == "", "詳情關閉掣閂窗")
	# 鍵盤：U 開升星確認、Esc 先取消確認、Enter 確定、←／→ 切換、Esc 閂詳情
	var kid: String = str(GameData.ALL_CARD_IDS[1])
	var kidx: int = GameData.ALL_CARD_IDS.find(kid)
	_check(kid == "cannon", "第二張卡 cannon")
	main.meta.card_entry(kid)["stars"] = 1
	main.meta.card_entry(kid)["shards"] = GameData.star_shard_cost(kid, 2)
	_click(main, _center(main._collection_card_rect(kidx)))
	_check(main.overlay == "card_detail" and main.collection_selected == kid, "第二張卡開詳情")
	_key(main, KEY_U)
	_check(main.star_confirm_card_id == kid and main.meta.get_stars(kid) == 1, "詳情按 U 開升星確認")
	_key(main, KEY_ESCAPE)
	_check(main.star_confirm_card_id == "" and main.overlay == "card_detail" and main.meta.get_stars(kid) == 1, "Esc 先取消確認保留詳情")
	_key(main, KEY_U)
	_key(main, KEY_ENTER)
	_check(main.star_confirm_card_id == "" and main.meta.get_stars(kid) == 2 and main.meta.get_shards(kid) == 0, "詳情 U 確認後升 2★")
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
	# 空篩選狀態＋一撳重設
	_check(int(main._collection_counts()["ready"]) == 0 and int(main._collection_counts()["unlockable"]) == 0, "而家冇可升星／可解鎖卡")
	_click(main, _center(main._collection_ready_rect()))
	_check(main.collection_filter == "all", "可升星 0 種：撳 chip 唔會切 filter")
	main.collection_filter = "ready"
	_check(main._collection_filtered_ids().is_empty(), "可升星 filter 空")
	_click(main, _center(main._collection_empty_cta_rect()))
	_check(main.collection_filter == "all", "空狀態 CTA 重設返全部")
	# Space 開箱（揭示後 filter 重設全部）
	main.meta.add_chests(1)
	_click(main, _center(main._collection_filter_rect(2)))
	_check(main.collection_filter == "wood", "切去木 filter")
	_key(main, KEY_SPACE)
	_check(main.collection_reveal.size() == 3 and main.meta.chests() == 0, "Space 開箱抽 3 張")
	_check(main.collection_filter == "all", "Space 開箱後 filter 重設全部")
	await process_frame
	_click(main, _center(main._collection_reveal_clear_rect()))
	_check(main.collection_reveal.is_empty(), "清除揭示列")
	# 還原 cid 星數，等後面持久化檢查維持 2★
	main.meta.card_entry(cid)["stars"] = 2
	main.meta.card_entry(cid)["shards"] = 0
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
	_check(main2.meta.is_unlocked("sniper") and main2.meta.get_stars("sniper") == 2, "重開保留解鎖／升星")
	_check(main2.meta.get_stars("grunt") == 5 and main2.meta.get_universal("wood") == 5, "重開保留 5★／萬用碎片")
	# 第二次實例開波冇教學 banner；牌組預設亦持久化
	_click(main2, _center(main2._menu_play_rect()))
	_check(main2.deck_presets.size() == 3 and main2.deck_presets[0] != null and main2.deck_presets[1] == null and main2.deck_presets[2] == null, "重開保留預設 1、其他格空")
	_check(str(main2._preset_slot_state(0)["state"]) == "saved", "重開後預設 1 同而家牌組唔同 → saved")
	_click(main2, _center(main2._deck_preset_load_rect(0)))
	_check(main2.deck_towers == preset_towers and main2.deck_monsters == preset_monsters, "重開後載入預設 1 還原 6+6")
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
	# 攻擊特效：飛行＋命中段有時長；擊殺有衝擊環＋更多粒子
	main2.effects.clear()
	main2.particles.clear()
	main2._add_shot(0, "cannon", Vector2(100, 100), Vector2(220, 140))
	_check(main2.effects.size() == 1 and float(main2.effects[0]["dur"]) >= 0.40 and float(main2.effects[0]["dur"]) <= 0.60, "砲彈特效有時長")
	# shot 特效上限 64，滿咗移除最舊 shot，非 shot 特效保留
	main2.effects.clear()
	main2._add_ring(0, Vector2(10, 10), Color.WHITE)
	for _si in range(70):
		main2._add_shot(0, "arrow", Vector2(100, 100), Vector2(120, 100))
	_check(main2._shot_effect_count() == main2.MAX_SHOT_EFFECTS and main2.effects.size() == 65, "shot effects capped at 64 (got %d)" % main2._shot_effect_count())
	_check(str(main2.effects[0].get("kind", "")) == "ring", "shot cap keeps non-shot effects")
	# 追蹤：投射物飛行中跟住目標；目標中途死亡 → missed 並凍結位置
	main2.effects.clear()
	var tm = main2.sim.spawn_monster_at("azure", 0, "grunt", 6.0, 5.5)
	main2.sim.drain_events()
	main2._add_shot(0, "arrow", Vector2(100, 100), Vector2(120, 100), {"target_id": tm.id, "target_r": float(GameData.MONSTER_RADIUS["grunt"])})
	var se: Dictionary = main2.effects[0]
	main2._update_fx(0.01)
	_check(se["to"] == main2._fx_monster_center(tm), "shot tracks target center while flying")
	var frozen_to: Vector2 = se["to"]
	tm.alive = false
	main2._update_fx(0.01)
	_check(bool(se["missed"]) and _approx(float(se["miss_t"]), float(se["t"]), 1e-6), "shot marked missed when target dies")
	_check(se["to"] == frozen_to, "missed shot freezes at last tracked position")
	# 命中時刻：tesla 逐跳、flame 逐目標 stagger
	_check(_approx(main2._shot_hit_time({"tower_type": "tesla", "order": 2}), 3.0 * float(GameData.shot_fx("tesla")["hop_delay"]), 1e-6), "tesla hit time per hop")
	_check(_approx(main2._shot_hit_time({"tower_type": "flame", "order": 5}), float(GameData.shot_fx("flame")["dur"]) * float(GameData.shot_fx("flame")["tf"]) + 3.0 * float(GameData.shot_fx("flame")["stagger"]), 1e-6), "flame hit time caps stagger at 3")
	_check(_approx(main2._shot_hit_time({"tower_type": "arrow", "order": 0}), float(GameData.shot_fx("arrow")["dur"]) * float(GameData.shot_fx("arrow")["tf"]), 1e-6), "arrow hit time = dur*tf")
	main2.effects.clear()
	main2.particles.clear()
	main2._ev_kill({"defender": main2._human_id(), "lane": 0, "monster_type": "grunt", "x": 10.0, "y": 5.0, "bounty": 3})
	var has_kill_ring: bool = false
	for ef in main2.effects:
		if str(ef.get("kind", "")) == "ring":
			has_kill_ring = true
	_check(has_kill_ring, "擊殺有衝擊環")
	_check(main2.particles.size() >= 12, "擊殺有更多粒子")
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
