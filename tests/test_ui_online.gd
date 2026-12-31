extends SceneTree

## Slice 1 端到端測試：真 GameServer（127.0.0.1）＋ main.gd client 自動連線、
## 入對局、送 build action、server 裁決、完場結算、結算後 server 關閉保留結果、
## 返回主選單、重連失敗提示。

const MainScript := preload("res://scripts/main.gd")
const GameServerScript := preload("res://server/game_server.gd")
const NetClientScript := preload("res://scripts/net/net_client.gd")
const TEST_PROFILE := "user://test_ui_online_profile.json"
const PORT_A := 24310
const PORT_B := 24311

var failures: int = 0
var checks: int = 0


func _remove_profile() -> void:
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


func _key(main, keycode: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = true
	main._unhandled_key_input(ev)


func _center(rect: Rect2) -> Vector2:
	return rect.position + rect.size * 0.5


func _wait_until(cond: Callable, timeout_sec: float) -> bool:
	var deadline: int = Time.get_ticks_msec() + int(timeout_sec * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if bool(cond.call()):
			return true
		await process_frame
	return bool(cond.call())


func _find_cell(sim, lane: int, actor_id: String, start_col: int = 4) -> Vector2i:
	for col in range(start_col, GameData.COLS - 2):
		for row in range(3, GameData.ROWS):
			var res: Dictionary = sim.can_place(sim.state.lanes[lane], actor_id, col, row)
			if bool(res.get("ok", false)):
				return Vector2i(col, row)
	return Vector2i(-1, -1)


func _tower_at_human(main, col: int, row: int, ttype: String) -> bool:
	var hid: String = main._human_id()
	for tw in main.sim.state.towers:
		if tw != null and str(tw.owner) == hid and tw.col == col and tw.row == row and str(tw.type) == ttype:
			return true
	return false


func _start_server(srv, cfg: Dictionary) -> bool:
	srv.stop()
	var err: int = srv.start(cfg)
	return err == OK


func _run() -> void:
	_remove_profile()
	var srv = GameServerScript.new()
	srv.name = "TestServer"
	get_root().add_child(srv)
	var main = MainScript.new()
	main.name = "TestMain"
	main.profile_path = TEST_PROFILE
	main.fixed_seed = 12345
	main.chest_rng = Mulberry32.new(1)
	get_root().add_child(main)
	await process_frame
	await process_frame

	# --- 主選單 UI：連線掣／提示 ---
	var orect: Rect2 = main._menu_online_rect()
	_check(orect.size.x > 0.0 and orect.size.y > 0.0 and orect.position.x > 0.0, "主選單有連線測試掣")
	_check(main._menu_hint().contains("O 連線"), "主選單提示有 O 連線")
	_check(main._online_menu_status() == "", "未連線時冇連線狀態字")
	var silver0: int = main.meta.silver
	var gems0: int = main.meta.gems
	var chests0: int = main.meta.chests()

	# --- Round A：server 唔自動熄機 ---
	_check(_start_server(srv, {
		"bind": "127.0.0.1", "port": PORT_A, "humans": 1, "max_clients": 4,
		"time_limit": 2.5, "overtime": 0.0, "ready_timeout": 3.0, "snapshot_hz": 15.0,
		"exit_on_end": false, "exit_delay": 0.0, "seed": 5,
	}), "server A 啟動成功")
	main._start_online_connect("127.0.0.1", PORT_A)
	_check(main.online and main.net_client != null, "client 開始連線（online=true）")
	_check(main._online_menu_status().contains("連線") or main._online_menu_status().contains("已連線"), "連線狀態字顯示")
	var entered: bool = await _wait_until(func() -> bool:
		return main.screen == MainScript.SCREEN_BATTLE and main.online_in_battle and main.sim != null and str(main.sim.state.status) == "running", 8.0)
	_check(entered, "自動入對局（screen=BATTLE，sim running）")
	if not entered:
		await _finish(srv, main)
		return
	_check(main.net_client != null and main.net_client.state == NetClientScript.STATE_PLAYING, "NetClient 狀態 PLAYING")
	_check(main.my_lane == 0 and main.net_client.seat == 0, "client 分配到座位 0")
	_check(main.overlay == "" and main.active_lane == main.my_lane, "入對局冇 overlay、active_lane=自己賽道")
	_check(main.online_result_mode and not main.online_result_ended and not main.online_ai_takeover, "online 狀態旗標正確")
	var human = main._human()
	_check(human != null and not bool(human.is_ai) and bool(human.alive), "human player 存在、非 AI、生存")
	_check(main.sim.state.players.size() == 4, "4 個營（1 human + 3 AI）")
	_check(main._can_act_human(), "對局中 _can_act_human() 為 true")
	_check(absf(float(main.sim.state.time_limit) - 2.5) < 0.01, "snapshot 帶 server time_limit=2.5")
	_check(absf(float(main.sim.state.overtime)) < 0.01, "snapshot 帶 server overtime=0")

	# 暫停鍵 online 唔會暫停
	_key(main, KEY_SPACE)
	_check(main.overlay == "" and main.toast_text.contains("唔可以暫停"), "online 按 Space 唔暫停，只出提示")

	# 送 build action → server 裁決 → snapshot 見到座塔
	var ttype: String = str(human.tower_cards[0]) if human.tower_cards.size() > 0 else str(GameData.DEFAULT_TOWER_DECK[0])
	var cell: Vector2i = _find_cell(main.sim, main.my_lane, main._human_id())
	_check(cell.x >= 0, "搵到可建塔格")
	var build_action: Dictionary = {"kind": "build", "tower_type": ttype, "col": cell.x, "row": cell.y}
	var sent: bool = main._human_action(build_action)
	_check(sent, "送出 build action 成功")
	var built: bool = await _wait_until(func() -> bool:
		return _tower_at_human(main, cell.x, cell.y, ttype), 3.0)
	_check(built, "server 裁決後 snapshot 出現自己座塔（%s @ %d,%d）" % [ttype, cell.x, cell.y])

	# 同格再建 → server 拒絕 → action result 錯誤提示
	var rejected_before: int = srv.rejected_log.size()
	main._human_action(build_action)
	var rejected: bool = await _wait_until(func() -> bool:
		return srv.rejected_log.size() > rejected_before, 3.0)
	_check(rejected, "server 記錄拒絕重複建塔")
	await process_frame
	_check(main.toast_text != "", "被拒 action 有 toast 提示")

	# 等完場 → 結算
	var ended: bool = await _wait_until(func() -> bool:
		return main.overlay == "result" and main.online_result_ended, 8.0)
	_check(ended, "time_limit 到 → 顯示結算")
	if ended:
		_check(str(main.sim.state.status) != "running", "sim status 已結束")
		_check(main.last_result_rows.size() == 4, "結算有 4 行名次")
		_check(main.last_result_title != "" and main.last_result_rank >= 1 and main.last_result_rank <= 4, "結算有名次／標題")
		_check(main.last_result_silver == 0 and main.last_result_chest == 0 and main.last_result_xp == 0, "online 冇聯賽獎勵（銀幣／寶箱／XP=0）")
	_check(main.meta.silver == silver0 and main.meta.gems == gems0 and main.meta.chests() == chests0, "online 唔改 profile 銀幣／寶石／寶箱")
	_check(main.net_client != null and main.net_client.state == NetClientScript.STATE_ENDED, "server 未完結連線：client 狀態 ENDED")

	# 結算畫面撳「主選單」→ 返回並清 session
	if main.overlay == "result":
		_click(main, _center(main._result_menu_rect()))
		await process_frame
	_check(main.screen == MainScript.SCREEN_MENU, "結算撳主選單返回 MENU")
	_check(main.net_client == null and not main.online and not main.online_result_mode, "返回主選單清走 online session")

	# 重連已結束 server → match_full 錯誤提示
	main._start_online_connect("127.0.0.1", PORT_A)
	var failed: bool = await _wait_until(func() -> bool:
		return main.net_client == null and not main.online, 5.0)
	_check(failed, "重連已開始 server 失敗並清 session")
	_check(main.screen == MainScript.SCREEN_MENU, "失敗後留喺 MENU")
	_check(main.toast_text.contains("對局已滿"), "重連失敗提示「對局已滿／已開始」（實際：%s）" % main.toast_text)

	# --- Round B：完場後 server 關閉連線 → 結算畫面保留 ---
	# （server 喺 tree 內 exit_on_end=true 會 quit 埋 test process，所以手動 stop() 模擬關 server。）
	_check(_start_server(srv, {
		"bind": "127.0.0.1", "port": PORT_B, "humans": 1, "max_clients": 4,
		"time_limit": 2.0, "overtime": 0.0, "ready_timeout": 3.0, "snapshot_hz": 15.0,
		"exit_on_end": false, "exit_delay": 0.0, "seed": 6,
	}), "server B 啟動成功")
	await process_frame
	main._start_online_connect("127.0.0.1", PORT_B)
	var entered2: bool = await _wait_until(func() -> bool:
		return main.screen == MainScript.SCREEN_BATTLE and main.online_in_battle and main.sim != null and str(main.sim.state.status) == "running", 8.0)
	_check(entered2, "Round B 入對局")
	var ended2: bool = await _wait_until(func() -> bool:
		return main.overlay == "result" and main.online_result_ended, 8.0)
	_check(ended2, "Round B 完場顯示結算")
	srv.stop()
	var result_after_close: bool = await _wait_until(func() -> bool:
		return main.net_client == null and main.overlay == "result" and main.online_result_ended, 5.0)
	_check(result_after_close, "server 關閉後 client 保持結算畫面（net_client=null, overlay=result）")
	_check(main.online_result_mode and not main.online, "關 server 後 online_result_mode=true、online=false")
	_check(main.screen == MainScript.SCREEN_BATTLE and main.sim != null and str(main.sim.state.status) != "running", "結算期間留在 BATTLE、sim 已完場")
	_check(main.last_result_silver == 0 and main.last_result_rows.size() == 4, "關 server 後結算資料仍在")
	_check(main.meta.silver == silver0 and main.meta.gems == gems0 and main.meta.chests() == chests0, "Round B 唔改 profile")
	if main.overlay == "result":
		_click(main, _center(main._result_menu_rect()))
		await process_frame
	_check(main.screen == MainScript.SCREEN_MENU and not main.online_result_mode and main.net_client == null, "關 server 後照樣可撳主選單返回")
	_check(main._online_menu_status() == "", "返回後冇連線狀態字")

	await _finish(srv, main)


func _finish(srv, main) -> void:
	srv.stop()
	if main != null:
		main._online_close_session()
		main.queue_free()
	if srv != null:
		srv.queue_free()
	await process_frame
	_remove_profile()
	if failures == 0:
		print("UI ONLINE TEST PASSED (%d checks)" % checks)
		quit(0)
	else:
		print("UI ONLINE TEST FAILED (%d failures / %d checks)" % [failures, checks])
		quit(1)
