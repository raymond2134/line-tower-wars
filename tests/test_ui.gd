extends SceneTree

## Headless UI 流程測試：載入 main.gd，模擬滑鼠／鍵盤操作，覆蓋 menu、教學、
## 起塔、升級、賣塔、出兵、速度、暫停、說明、結算、重開同設定持久化。

var failures: int = 0
var checks: int = 0
const TEST_SETTINGS := "user://test_ui_settings.cfg"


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


func _run() -> void:
	if FileAccess.file_exists(TEST_SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	var main = load("res://scripts/main.gd").new()
	main.settings_path = TEST_SETTINGS
	get_root().add_child(main)
	await process_frame

	# --- Menu 初始狀態 ---
	_check(main.screen == 0, "初始喺主選單")
	_check(main.difficulty_key == "normal", "預設難度 normal")
	_check(main.overlay == "", "主選單冇 overlay")
	_check(main.sfx != null, "sfx 節點存在")
	_check(main.sfx.available == false, "headless 下音效安全停用")
	_check(main.motes.size() == 36, "背景光點初始化")

	# --- 難度選擇：滑鼠 + 鍵盤 ---
	_click(main, _center(main._menu_diff_rect(0)))
	_check(main.difficulty_key == "easy", "撳難度卡 0 → easy")
	_key(main, KEY_2)
	_check(main.difficulty_key == "normal", "鍵 2 → normal")
	_key(main, KEY_3)
	_check(main.difficulty_key == "hard", "鍵 3 → hard")
	_click(main, _center(main._menu_diff_rect(1)))
	_check(main.difficulty_key == "normal", "撳難度卡 1 → normal")

	# --- 主選單說明 ---
	_click(main, _center(main._menu_help_rect()))
	_check(main.overlay == "help", "主選單開說明")
	await process_frame
	_key(main, KEY_ESCAPE)
	_check(main.overlay == "", "Esc 關說明")
	_click(main, _center(main._menu_help_rect()))
	_click(main, _center(main._help_close_rect()))
	_check(main.overlay == "", "撳關閉掣關說明")

	# --- 靜音設定持久化 ---
	_check(main.muted == false, "預設有聲")
	_key(main, KEY_M)
	_check(main.muted == true, "M 靜音")
	_check(main.sfx.muted == true, "sfx 同步靜音")
	var cfg := ConfigFile.new()
	_check(cfg.load(TEST_SETTINGS) == OK, "設定檔已寫入")
	_check(bool(cfg.get_value("audio", "muted", false)) == true, "設定檔記錄 muted")
	_key(main, KEY_M)
	_check(main.muted == false, "再按 M 開聲")

	# --- 開始遊戲 → 新手教學 ---
	_click(main, _center(main._menu_start_rect()))
	_check(main.screen == 1, "開始遊戲入 battle")
	_check(main.sim != null, "sim 已建立")
	_check(main.overlay == "tutorial", "第一次開局彈教學")
	_check(main.tutorial_step == 0, "教學第 1 頁")
	await process_frame
	var t0: float = main.sim.sim_time
	main._process(0.5)
	_check(main.sim.sim_time == t0, "教學 overlay 期間 sim 唔行")
	_click(main, _center(main._tutorial_next_rect()))
	_check(main.tutorial_step == 1, "教學下一步 → 第 2 頁")
	_click(main, _center(main._tutorial_next_rect()))
	_check(main.tutorial_step == 2, "教學下一步 → 第 3 頁")
	_click(main, _center(main._tutorial_next_rect()))
	_check(main.overlay == "", "教學完結")
	_check(main.tutorial_seen == true, "記錄已睇教學")
	_check(cfg.load(TEST_SETTINGS) == OK and bool(cfg.get_value("progress", "tutorial_seen", false)), "教學狀態持久化")
	await process_frame

	# --- _process 行 sim ---
	main._process(0.5)
	_check(main.sim.sim_time > 0.4, "battle 時 _process 推進 sim")

	# --- 起塔 ---
	main.sim.gold[0] = 500
	_key(main, KEY_Q)
	_check(main.selected_build == "arrow", "Q 揀箭塔")
	var build_cell := Vector2i(4, 1)
	_motion(main, GameData.cell_center_px(0, build_cell.x, build_cell.y))
	await process_frame
	_check(main._tooltip_lines().size() >= 2, "起塔預覽格有 tooltip")
	_click(main, GameData.cell_center_px(0, build_cell.x, build_cell.y))
	_check(main.sim.towers[0].size() == 1, "撳格仔起到箭塔")
	_check(main.sim.towers[0][0].type_key == "arrow", "起嘅係箭塔")
	_check(main.selected_build == "arrow", "起完保持起塔模式（可連續起）")
	_check(main.sim.gold[0] == 460, "起塔扣 40 金")

	# 唔起得嘅格 → toast
	var tow_before: int = main.sim.towers[0].size()
	_click(main, GameData.cell_center_px(0, GameData.COLS - 1, 2))
	_check(main.sim.towers[0].size() == tow_before, "入口走廊唔可以起塔")
	_check(main.toast_timer > 0.0, "起塔失敗顯示 toast")

	# 右鍵取消起塔模式
	_click(main, Vector2(640, 500), MOUSE_BUTTON_RIGHT)
	_check(main.selected_build == "", "右鍵取消起塔模式")

	# --- 揀塔 / 升級 / 唔可賣已升級塔 ---
	_click(main, GameData.cell_center_px(0, build_cell.x, build_cell.y))
	_check(main.selected_tower_id == main.sim.towers[0][0].id, "撳塔揀中佢")
	var tw = main._selected_tower()
	_check(tw != null, "_selected_tower 回傳塔")
	var gold_before_up: int = int(main.sim.gold[0])
	_key(main, KEY_U)
	_check(tw.level == 2, "U 升級到 Lv.2")
	_check(int(main.sim.gold[0]) == gold_before_up - 72, "升級扣 72 金")
	_key(main, KEY_U)
	_check(tw.level == 2 and main.toast_timer > 0.0, "滿級再升 → toast 錯誤")
	_key(main, KEY_X)
	_check(main.sim.towers[0].size() == 1 and main.toast_timer > 0.0, "Lv.2 塔唔可以賣")
	await process_frame

	# --- 起第二座 Lv.1 塔再賣 ---
	_key(main, KEY_W)
	_check(main.selected_build == "cannon", "W 揀炮塔")
	_check(main.selected_tower_id == -1, "揀塔卡會清塔選擇")
	# 用炮塔太貴，改用箭塔
	_key(main, KEY_Q)
	_click(main, GameData.cell_center_px(0, 4, 4))
	_check(main.sim.towers[0].size() == 2, "起到第二座塔")
	_click(main, GameData.cell_center_px(0, 4, 4))
	_key(main, KEY_Q)
	_click(main, Vector2(640, 500), MOUSE_BUTTON_RIGHT)
	_click(main, GameData.cell_center_px(0, 4, 4))
	_check(main.selected_tower_id == main.sim.towers[0][1].id, "揀中第二座塔")
	var gold_before_sell: int = int(main.sim.gold[0])
	_key(main, KEY_X)
	_check(main.sim.towers[0].size() == 1, "X 賣走 Lv.1 塔")
	_check(main.selected_tower_id == -1, "賣塔後清選擇")
	_check(int(main.sim.gold[0]) == gold_before_sell + 20, "賣塔退 50%（+20）")
	_check(main.sim.get_tower_at(0, 4, 4) == null, "賣走格仔變空")

	# --- 出兵 ---
	main.sim.gold[0] = 500
	var income0: int = int(main.sim.income[0])
	var sent0: int = int(main.sim.monsters_sent[0])
	_key(main, KEY_1)
	_check(int(main.sim.monsters_sent[0]) == sent0 + 1, "鍵 1 派出小兵")
	_check(int(main.sim.income[0]) == income0 + 1, "出兵永久 +1 收入")
	_check(main.sim.total_creeps_in_lane(1) >= 1, "怪出現喺對手防線")
	_click(main, _center(main._send_card_rects()[1]))
	_check(int(main.sim.monsters_sent[0]) == sent0 + 2, "撳出兵卡派疾行兵")
	_check(int(main.sim.income[0]) == income0 + 3, "疾行兵 +2 收入")
	await process_frame
	main.sim.gold[0] = 0
	_key(main, KEY_5)
	_check(int(main.sim.monsters_sent[0]) == sent0 + 2, "唔夠金唔出兵")
	_check(main.toast_timer > 0.0, "唔夠金有 toast")
	main.sim.gold[0] = 500

	# --- 速度 ---
	_check(main.speed_index == 0, "初始 1x")
	_click(main, _center(main._speed_btn_rect()))
	_check(main.speed_index == 1, "撳速度掣 → 2x")
	_key(main, KEY_TAB)
	_check(main.speed_index == 2, "Tab → 3x")
	_key(main, KEY_TAB)
	_check(main.speed_index == 0, "Tab 循環返 1x")

	# --- 暫停 ---
	_key(main, KEY_SPACE)
	_check(main.overlay == "pause", "Space 暫停")
	await process_frame
	var t_pause: float = main.sim.sim_time
	main._process(0.5)
	_check(main.sim.sim_time == t_pause, "暫停時 sim 停行")
	_click(main, _center(main._pause_help_rect()))
	_check(main.overlay == "help" and main.help_from_pause, "暫停中開說明")
	await process_frame
	_key(main, KEY_ESCAPE)
	_check(main.overlay == "pause", "關說明返暫停")
	_click(main, _center(main._pause_resume_rect()))
	_check(main.overlay == "", "繼續遊戲")
	_key(main, KEY_ESCAPE)
	_check(main.overlay == "pause", "冇選嘢時 Esc 暫停")
	_key(main, KEY_ESCAPE)
	_check(main.overlay == "", "再 Esc 繼續")

	# --- 暫停 → 重新開始 ---
	_key(main, KEY_SPACE)
	_click(main, _center(main._pause_restart_rect()))
	_check(main.overlay == "", "重新開始後冇 overlay")
	_check(main.sim.sim_time < 0.5, "重新開始 sim 時間重置")
	_check(main.sim.towers[0].is_empty(), "重新開始清空塔")
	_check(main.tutorial_seen and main.overlay != "tutorial", "睇過教學唔再彈")

	# --- Hover / tooltip ---
	_motion(main, _center(main._tower_card_rects()[0]))
	_check(main.hover_cell.x == -1, "撳底部卡片唔會命中格仔")
	var tip: Array = main._tooltip_lines()
	_check(tip.size() >= 3, "hover 塔卡有 tooltip")
	_motion(main, GameData.cell_center_px(0, 5, 2))
	_check(main.hover_cell == Vector3i(0, 5, 2), "hover 格仔座標正確")

	# --- 結算畫面 ---
	main.sim.gold[0] = 500
	_key(main, KEY_Q)
	_click(main, GameData.cell_center_px(0, 5, 1))
	_click(main, Vector2(640, 500), MOUSE_BUTTON_RIGHT)
	main.sim.game_over = true
	main.sim.winner = Simulation.SIDE_PLAYER
	main.sim.win_reason = "base"
	await process_frame
	_click(main, _center(main._result_menu_rect()))
	_check(main.screen == 0 and main.sim == null, "結算撳返回主選單")
	_check(main.overlay == "", "返主選單清 overlay")

	# --- 再由選單開局 → 結算 → 再嚟一局 ---
	main.settings_path = TEST_SETTINGS
	_click(main, _center(main._menu_diff_rect(2)))
	_check(main.difficulty_key == "hard", "揀困難")
	_click(main, _center(main._menu_start_rect()))
	_check(main.screen == 1 and main.difficulty_key == "hard", "困難開局")
	_check(main.overlay == "", "已睇教學直接開波")
	main.sim.game_over = true
	main.sim.winner = Simulation.SIDE_AI
	main.sim.win_reason = "timeout"
	await process_frame
	_click(main, _center(main._result_rematch_rect()))
	_check(main.screen == 1 and main.sim != null and not main.sim.game_over, "再嚟一局重開")
	_check(main.difficulty_key == "hard", "重賽保持難度")

	# 結算鍵盤：Esc 返主選單
	main.sim.game_over = true
	main.sim.winner = Simulation.GAME_OVER_DRAW
	main.sim.win_reason = "timeout"
	await process_frame
	_key(main, KEY_ESCAPE)
	_check(main.screen == 0, "結算 Esc 返主選單")

	# --- 暫停選單 → 返回主選單 ---
	_click(main, _center(main._menu_start_rect()))
	_key(main, KEY_SPACE)
	_click(main, _center(main._pause_menu_rect()))
	_check(main.screen == 0 and main.sim == null, "暫停返回主選單")

	# --- 純 helper ---
	_check(main._diff_policy_summary("normal").length() > 0, "難度摘要文字")
	_check(main._wrap_text("測試文字測試文字測試文字", 40.0, 12).size() > 1, "文字自動換行")
	main.sim = Simulation.new()
	main.sim.new_game("normal", 7, "", true)
	main.sim.base_hp[0] = 30
	main.sim.base_hp[1] = 20
	_check(main._timeout_detail() == "基地血量", "和局比較：基地血量")
	main.sim.base_hp[1] = 30
	main.sim.kills[0] = 5
	main.sim.kills[1] = 2
	_check(main._timeout_detail() == "擊殺數", "和局比較：擊殺數")
	main.sim.kills[1] = 5
	main.sim.income[0] = 20
	main.sim.income[1] = 10
	_check(main._timeout_detail() == "收入", "和局比較：收入")
	main.sim.income[1] = 20
	_check(main._timeout_detail() == "", "完全平手")

	# --- 靜音持久化：重新載入 ---
	main.muted = true
	main._save_settings()
	var main2 = load("res://scripts/main.gd").new()
	main2.settings_path = TEST_SETTINGS
	get_root().add_child(main2)
	await process_frame
	_check(main2.muted == true, "新實例載入 muted 設定")
	_check(main2.tutorial_seen == true, "新實例載入教學設定")
	main2.queue_free()

	main.queue_free()
	await process_frame
	if FileAccess.file_exists(TEST_SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))

	if failures == 0:
		print("UI SMOKE PASSED (%d checks)" % checks)
		quit(0)
	else:
		print("UI SMOKE FAILED (%d/%d checks failed)" % [failures, checks])
		quit(1)
