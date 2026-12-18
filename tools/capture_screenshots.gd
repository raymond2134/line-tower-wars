extends SceneTree

## 用真 renderer（GL Compatibility）行主場景流程，將 1600×900 截圖寫入 screenshots/。
## 需要真實顯示器或虛擬顯示器；喺 headless 模式下 viewport 冇像素，截唔到圖。
## 用法：godot --path . --rendering-driver opengl3 --audio-driver Dummy \
##           --resolution 1600x900 --script res://tools/capture_screenshots.gd
## 或者直接行 tools/capture_screenshots.sh（可配 xvfb-run -s "-screen 0 1600x900x24"）。

const SETTINGS := "user://shot_profile.json"


func _initialize() -> void:
	_run()


func _shot_dir() -> String:
	var dir: String = ProjectSettings.globalize_path("res://screenshots")
	if not dir.ends_with("/"):
		dir += "/"
	DirAccess.make_dir_recursive_absolute(dir)
	return dir


func _frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _capture(path: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = get_root().get_texture().get_image()
	var err: int = img.save_png(path)
	print("saved %s %dx%d err=%d" % [path, img.get_width(), img.get_height(), err])


func _click(main, pos: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.position = pos
	ev.global_position = pos
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	main._gui_input(ev)


func _motion(main, pos: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	ev.global_position = pos
	main._gui_input(ev)


func _center(rect: Rect2) -> Vector2:
	return rect.position + rect.size * 0.5


func _cell_pos(col: int, row: int) -> Vector2:
	return Vector2(GameData.LANE_X + (float(col) + 0.5) * float(GameData.TILE), GameData.LANE_Y + (float(row) + 0.5) * float(GameData.TILE))


func _stats(main) -> String:
	var sim = main.sim
	var tk: Dictionary = {}
	for tw in sim.state.towers:
		var key: String = "%s@L%d" % [tw.type, tw.lane]
		tk[key] = int(tk.get(key, 0)) + 1
	var mk: Dictionary = {}
	for m in sim.state.monsters:
		if m.alive:
			mk["%s@L%d" % [m.type, m.lane]] = int(mk.get("%s@L%d" % [m.type, m.lane], 0)) + 1
	var hp: Array = []
	for p in sim.state.players:
		hp.append(int(ceil(p.hp)))
	return "t=%.1f hp=%s towers=%s monsters=%s fx=%d fl=%d pa=%d" % [
		float(sim.state.t), str(hp), str(tk), str(mk), main.effects.size(), main.floaters.size(), main.particles.size()]


func _step_until(main, t_end: float, max_steps: int = 6000) -> int:
	var guard: int = 0
	while float(main.sim.state.t) < t_end and str(main.sim.state.status) == "running" and guard < max_steps:
		main._process(1.0 / 30.0)
		guard += 1
	return guard


func _try_build(main, ttype: String, col: int, row: int) -> bool:
	var human = main._human()
	if human == null:
		return false
	var res: Dictionary = main.sim.can_place(main.sim.state.lanes[0], human.id, col, row)
	if not bool(res.get("ok", false)):
		return false
	return main._human_action({"kind": "build", "tower_type": ttype, "col": col, "row": row})


func _human_ok(main) -> bool:
	var h = main._human()
	return h != null and h.alive


func _run() -> void:
	var shot_dir: String = _shot_dir()
	if FileAccess.file_exists(SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	var main = load("res://scripts/main.gd").new()
	main.profile_path = SETTINGS
	main.fixed_seed = 20261218
	main.chest_rng = Mulberry32.new(1)
	get_root().add_child(main)
	await _frames(12)

	# 01 主選單
	print("menu screen=", main.screen, " overlay=", main.overlay)
	await _capture(shot_dir + "01_menu.png")

	# 02 揀選牌組
	_click(main, _center(main._menu_play_rect()))
	await _frames(2)
	_motion(main, _center(main._deck_tower_rect(2)))
	await _frames(2)
	print("deck screen=", main.screen)
	await _capture(shot_dir + "02_deck.png")

	# 03 對戰 + 教學 banner
	_click(main, _center(main._deck_confirm_rect()))
	await _frames(3)
	print("battle screen=", main.screen, " tutorial=", main.tutorial_active)
	await _capture(shot_dir + "03_battle_tutorial.png")
	main._tutorial_finish()
	await _frames(1)

	# --- 展示用戰場：玩家起齊牌組嘅塔（部分 Lv2／Lv3）＋派多種怪；AI 都有金起塔 ---
	var sim = main.sim
	var human = main._human()
	human.gold = 6000
	var spots := [
		[4, 3, 0], [4, 9, 0], [7, 5, 1], [7, 10, 1], [10, 3, 2], [10, 9, 2],
		[13, 5, 3], [13, 10, 3], [16, 3, 4], [16, 9, 4], [19, 5, 5], [19, 10, 5],
		[22, 3, 0], [22, 9, 1],
	]
	for sp in spots:
		_try_build(main, str(human.tower_cards[int(sp[2])]), int(sp[0]), int(sp[1]))
	var upgraded: int = 0
	for col in range(4, 23):
		for row in range(GameData.ROWS):
			var tw = main._tower_at(0, col, row)
			if tw != null and tw.owner == human.id and upgraded < 6:
				human.gold = 6000
				if main._human_action({"kind": "upgrade", "tower_id": tw.id}):
					upgraded += 1
					if upgraded % 2 == 0:
						main._human_action({"kind": "upgrade", "tower_id": tw.id})
	for i in range(1, 4):
		sim.state.players[i].gold = 2500
	_step_until(main, 10.0)
	human.gold = 6000
	for mt in human.monster_cards:
		main._human_action({"kind": "summon", "monster_type": str(mt)})
		main._human_action({"kind": "summon", "monster_type": str(mt)})
	for i in range(1, 4):
		var ap = sim.state.players[i]
		ap.gold = 3000
		for j in range(3):
			main.sim.apply_action(ap.id, {"kind": "summon", "monster_type": str(ap.monster_cards[j])})
	main._process_events(main.sim.drain_events())
	_step_until(main, 14.5)
	human.gold = 187
	print("showcase ", _stats(main))
	await _frames(2)
	await _capture(shot_dir + "04_battle_showcase.png")

	# 05 揀中一座 Lv2+ 嘅塔 → 射程圈
	var best = null
	for tw in main.sim.state.towers:
		if tw.owner == human.id and tw.lane == 0 and tw.level >= 2:
			best = tw
			break
	if best != null:
		main._select_tower(int(best.id))
		_motion(main, _cell_pos(int(best.col), int(best.row)))
		await _frames(2)
		print("selected tower ", best.type, " lv", best.level)
		await _capture(shot_dir + "05_tower_selected.png")

	# 06 起塔預覽（合法格＋路徑差）
	main._select_build(str(human.tower_cards[0]))
	_motion(main, _cell_pos(6, 6))
	await _frames(2)
	print("build preview hover=", main.hover_cell)
	await _capture(shot_dir + "06_build_preview.png")

	# 07 路徑熱圖
	main.selected_build = ""
	main.show_heat = true
	await _frames(2)
	await _capture(shot_dir + "07_heatmap.png")
	main.show_heat = false

	# 08 說明 overlay
	main._open_help(false)
	await _frames(2)
	await _capture(shot_dir + "08_help.png")
	main._close_help()

	# 09 暫停 overlay
	main.overlay = "pause"
	await _frames(2)
	await _capture(shot_dir + "09_pause.png")
	main.overlay = ""
	await _frames(1)

	# 10 睇其他賽道（AI 起塔＋怪）
	main._set_active_lane(1)
	_step_until(main, float(main.sim.state.t) + 2.5)
	await _frames(2)
	print("lane 1 ", _stats(main))
	await _capture(shot_dir + "10_lane_other.png")
	main._set_active_lane(0)

	# 11 真實打完一場（玩家唔操作）→ 結算
	var guard: int = 0
	while main.overlay != "result" and str(main.sim.state.status) == "running" and guard < 40000:
		main._process(1.0 / 30.0)
		guard += 1
	if main.overlay != "result":
		# 玩家唔操作時 AI 容易僵持：強制結束，並將仲生存嘅對手設為淘汰，令結算畫面一致。
		for p in main.sim.state.players:
			if p.id != main._human_id():
				p.alive = false
				p.hp = 0.0
		if _human_ok(main):
			main.sim.state.status = "ended"
			main.sim.state.winner = main._human_id()
		main._check_match_end()
	print("result title=", main.last_result_title, " rank=", main.last_result_rank, " overlay=", main.overlay, " ", _stats(main))
	await _frames(3)
	await _capture(shot_dir + "11_result.png")

	# 12 勝利結算（展示用：直接設定結束狀態）
	main._start_match()
	await _frames(1)
	if main._human() != null:
		main._human().alive = true
		main._human().hp = maxf(24.0, float(main._human().hp))
		for p in main.sim.state.players:
			if p.id != main._human_id():
				p.alive = false
				p.hp = 0.0
		main.sim.state.status = "ended"
		main.sim.state.winner = main._human_id()
		main._show_result(true)
	await _frames(3)
	print("win result title=", main.last_result_title, " rank=", main.last_result_rank)
	await _capture(shot_dir + "12_result_win.png")

	# 13/14 卡牌收藏：先展示複製／升星，再開箱
	main._back_to_menu()
	await _frames(1)
	main.meta.card_entry("arrow")["copies"] = 10
	main.meta.card_entry("grunt")["copies"] = 7
	main.meta.card_entry("cannon")["stars"] = 2
	main.meta.card_entry("frost")["stars"] = 3
	main.meta.inventory["chests"] = max(1, main.meta.chests())
	main.meta.save_profile()
	main._open_collection()
	await _frames(3)
	await _capture(shot_dir + "13_collection.png")
	_click(main, _center(main._collection_open_rect()))
	await _frames(3)
	print("collection reveal=", main.collection_reveal.size(), " chests=", main.meta.chests())
	await _capture(shot_dir + "14_collection_chest.png")

	main.queue_free()
	await process_frame
	if FileAccess.file_exists(SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	quit(0)
