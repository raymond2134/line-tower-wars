extends SceneTree

## Headless UI 流程測試：會真正載入主場景、行 _process、觸發 _draw、模擬撳掣。

var failures: int = 0
var checks: int = 0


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


func _key(main, keycode: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.pressed = true
	main._unhandled_key_input(ev)


func _center(r: Rect2) -> Vector2:
	return r.position + r.size * 0.5


func _run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	print("ui smoke")
	_check(main.screen == 0, "starts on menu")
	_check(main.font != null, "font loaded")
	_check(main.sim == null, "no sim on menu")

	# Menu: choose hard and start.
	_click(main, _center(main._menu_diff_rect(2)))
	_check(main.difficulty_key == "hard", "difficulty card selects hard")
	await process_frame
	_click(main, _center(main._menu_start_rect()))
	_check(main.screen == 1, "start button enters battle")
	_check(main.sim != null and main.sim.difficulty_key == "hard", "hard simulation started")
	var sim = main.sim
	await process_frame

	# Build an arrow tower through the real UI flow.
	_click(main, _center(main._tower_card_rects()[0]))
	_check(main.selected_build == "arrow", "tower card selects arrow")
	await process_frame
	var cell_col := 5
	var cell_row := 1
	var cell_pos := GameData.cell_center(0, cell_col, cell_row)
	_click(main, cell_pos)
	_check(sim.get_tower_at(0, cell_col, cell_row) != null, "clicking grid builds tower")
	_check(int(sim.gold[0]) == 50, "gold after building arrow")
	_check(main.selected_build == "arrow", "build mode stays active")

	# Path row and enemy lane clicks should be rejected.
	_click(main, GameData.cell_center(0, 6, 2))
	_check(sim.get_tower_at(0, 6, 2) == null, "path row rejected")
	_click(main, GameData.cell_center(1, 5, 1))
	_check(sim.towers[1].size() >= 1, "AI lane not built by player")
	await process_frame

	# Send a runner.
	_click(main, _center(main._send_card_rects()[0]))
	_check(sim.player_queued_count("runner") == 1, "send card queues runner")
	_check(int(sim.gold[0]) == 30, "gold after sending runner")

	# Select tower, upgrade (after granting gold), sell.
	main.selected_build = ""
	_click(main, cell_pos)
	_check(main.selected_tower_id >= 0, "clicking tower selects it")
	var tower = sim.get_tower_at(0, cell_col, cell_row)
	sim.gold[0] = 500
	await process_frame
	_click(main, _center(main._upgrade_btn_rect()))
	_check(tower.level == 2, "upgrade button upgrades tower")
	_check(int(sim.gold[0]) == 425, "gold after upgrade")
	await process_frame
	_click(main, _center(main._sell_btn_rect()))
	_check(sim.get_tower_at(0, cell_col, cell_row) == null, "sell button removes tower")
	_check(main.selected_tower_id == -1, "selection cleared after sell")
	await process_frame

	# Speed + ready + advance until wave 2, exercising draw paths.
	_click(main, _center(main._speed_btn_rect()))
	_check(main.speed_index == 1, "speed cycles")
	_click(main, _center(main._ready_btn_rect()))
	_check(sim.phase == "combat", "ready button starts combat")
	for i in range(400):
		main._process(0.05)
		if i % 10 == 0:
			await process_frame
	_check(sim.wave >= 2, "combat resolves and advances wave (wave=%d)" % sim.wave)
	# Select an AI tower to inspect.
	var ai_tower_pos: Vector2 = sim.towers[1][0].center()
	_click(main, ai_tower_pos)
	_check(main.selected_tower_id == sim.towers[1][0].id, "AI tower can be selected")
	await process_frame
	_check(main.selected_tower_id >= 0, "AI tower info still selected")
	_click(main, Vector2(640, 20), MOUSE_BUTTON_RIGHT)
	_check(main.selected_tower_id == -1, "right click clears selection")

	# Pause overlay flow.
	_click(main, _center(main._pause_btn_rect()))
	_check(main.paused, "pause button pauses")
	await process_frame
	_click(main, _center(main._pause_resume_rect()))
	_check(not main.paused, "resume button resumes")
	_key(main, KEY_ESCAPE)
	_check(main.paused, "Esc pauses")
	await process_frame
	_click(main, _center(main._pause_menu_rect()))
	_check(main.screen == 0 and main.sim == null, "pause menu returns to menu")
	await process_frame

	# Enter key starts a game from menu.
	_key(main, KEY_ENTER)
	_check(main.screen == 1 and main.sim != null, "Enter starts game from menu")
	sim = main.sim
	await process_frame
	_key(main, KEY_SPACE)
	_check(sim.phase == "combat", "Space starts combat")
	# Force game over and check result overlay buttons.
	sim.base_hp[1] = 0
	sim.tick(1.0 / 30.0)
	main._process(0.02)
	_check(sim.game_over, "forced base destruction ends game")
	await process_frame
	_check(main.screen == 1 and sim.game_over, "result overlay shown")
	_click(main, _center(main._result_rematch_rect()))
	_check(main.sim != null and not main.sim.game_over and main.screen == 1, "rematch starts fresh game")
	sim = main.sim
	await process_frame
	sim.base_hp[1] = 0
	sim.tick(1.0 / 30.0)
	main._process(0.02)
	await process_frame
	_click(main, _center(main._result_menu_rect()))
	_check(main.screen == 0 and main.sim == null, "result menu button returns to menu")
	await process_frame

	# Exercise menu quit handler is not tested (would exit).

	print("")
	if failures == 0:
		print("UI SMOKE PASSED (%d checks)" % checks)
		quit(0)
	else:
		print("UI SMOKE FAILED: %d failures / %d checks" % [failures, checks])
		quit(1)
