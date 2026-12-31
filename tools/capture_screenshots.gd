extends SceneTree

## 用真 renderer（GL Compatibility）行主場景流程，將 1600×900 截圖寫入 screenshots/。
## 需要真實顯示器或虛擬顯示器；喺 headless 模式下 viewport 冇像素，截唔到圖。
## 用法：godot --path . --rendering-driver opengl3 --audio-driver Dummy \
##           --resolution 1600x900 --script res://tools/capture_screenshots.gd
## 或者直接行 tools/capture_screenshots.sh（可配 xvfb-run -s "-screen 0 1600x900x24"）。

const SETTINGS := "user://shot_profile.json"
var _main = null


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
	# overlay fade 120ms：開 overlay 後要等動畫完（≥10 frame）先截圖，否則會影到半透明。
	if n >= 2 and _main != null:
		var guard: int = 0
		while guard < 40 and _main._overlay_fade() < 1.0:
			await process_frame
			guard += 1


func _capture(path: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = get_root().get_texture().get_image()
	var err: int = img.save_png(path)
	print("saved %s %dx%d err=%d" % [path, img.get_width(), img.get_height(), err])
	# 每次影完清走 hover，免得殘留到下一張相（要 hover 嘅相會喺 _capture 前自己 _motion）
	if _main != null:
		_main.hover_pos = Vector2(-1, -1)
		_main.queue_redraw()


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


func _cell_pos(main, col: int, row: int) -> Vector2:
	return Vector2(GameData.LANE_X + (float(col) + 0.5) * float(GameData.TILE) - float(main.camera_x), GameData.LANE_Y + (float(row) + 0.5) * float(GameData.TILE))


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


func _remove_profile() -> void:
	for p in [SETTINGS, SETTINGS + ".tmp", SETTINGS + ".bak"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


## 收藏展示用存檔狀態：起手 12 張已解鎖＋唔同星數／碎片進度，覆蓋 ready／max／unlockable／locked 四種狀態。
func _setup_showcase_profile(main) -> void:
	var overrides: Dictionary = {
		# 已解鎖 12 張（起手牌組）
		"arrow": {"unlocked": true, "stars": 1, "shards": 10},    # 木 · 1★ · 10／10 → 可升 2★
		"cannon": {"unlocked": true, "stars": 2, "shards": 4},    # 銀 · 2★ · 4／16
		"frost": {"unlocked": true, "stars": 3, "shards": 12},    # 銅 · 3★ · 12／30（Lv4 已解）
		"watcher": {"unlocked": true, "stars": 1, "shards": 2},
		"tesla": {"unlocked": true, "stars": 1, "shards": 0},
		"venom": {"unlocked": true, "stars": 4, "shards": 35},    # 銅 · 4★ · 35＋萬能 5 → 可升 5★（混合支付）
		"grunt": {"unlocked": true, "stars": 2, "shards": 5},
		"runner": {"unlocked": true, "stars": 3, "shards": 8},
		"mossling": {"unlocked": true, "stars": 5, "shards": 0},  # 木 · 5★ 滿星（重複碎片轉萬能）
		"shield": {"unlocked": true, "stars": 4, "shards": 38},   # 銅 · 4★ · 38＋萬能 2 → 可升 5★（混合支付）
		"shade": {"unlocked": true, "stars": 1, "shards": 0},
		"ram": {"unlocked": true, "stars": 1, "shards": 3},
		# 未解鎖（有碎片進度）
		"sniper": {"unlocked": false, "stars": 1, "shards": 3},   # 金 · 解鎖成本 3 → 可解鎖
		"bat": {"unlocked": false, "stars": 1, "shards": 4},      # 銅 · 差 1
		"flame": {"unlocked": false, "stars": 1, "shards": 2},    # 銅 · 差 3
		"titan": {"unlocked": false, "stars": 1, "shards": 1},    # 鑽 · 差 1
	}
	for cid in GameData.ALL_CARD_IDS:
		var id: String = str(cid)
		var entry: Dictionary = main.meta.card_entry(id)
		var ov: Dictionary = overrides.get(id, {})
		entry["unlocked"] = bool(ov.get("unlocked", GameData.STARTER_CARD_IDS.has(id)))
		entry["stars"] = int(ov.get("stars", 1))
		entry["shards"] = int(ov.get("shards", 0))
	main.meta.inventory["universal_shards"] = {"wood": 2, "bronze": 5, "silver": 1, "gold": 0, "diamond": 0}
	main.meta.inventory["chests"] = 2


func _run() -> void:
	var shot_dir: String = _shot_dir()
	_remove_profile()
	var main = load("res://scripts/main.gd").new()
	_main = main
	main.profile_path = SETTINGS
	main.fixed_seed = 20261218
	main.chest_rng = Mulberry32.new(1)
	get_root().add_child(main)
	await _frames(12)

	# 01 主選單（重影：天賦入口「天賦　Lv 12 · 可用 3 點」＝已花 9 點：塔小 5＋塔強 4）
	main.meta.talent = GameMeta.create_initial_talent()
	main.meta.talent["xp"] = GameData.xp_for_level(12)
	main.meta.talent["spent"]["tower"] = {"small": [3, 2], "strong": [2, 2], "core": "", "mastery": 0}
	main.meta.save_profile()
	await _frames(2)
	print("menu screen=", main.screen, " overlay=", main.overlay, " talent=", main._talent_menu_label())
	await _capture(shot_dir + "01_menu.png")
	# 之後嘅展示流程用返新檔天賦（Lv1、1 點、0 已花；唔影響戰場數值）
	main.meta.talent = GameMeta.create_initial_talent()
	main.meta.save_profile()
	await _frames(1)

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
		[5, 0, 0], [5, 1, 0], [5, 2, 1], [5, 3, 1], [5, 4, 2],
		[9, 5, 2], [9, 6, 3], [9, 7, 3], [9, 8, 4], [9, 9, 4],
		[13, 0, 0], [13, 1, 1], [13, 2, 1], [13, 3, 2], [13, 4, 2],
		[17, 5, 3], [17, 6, 4], [17, 7, 4], [17, 8, 5], [17, 9, 5],
		[21, 0, 0], [21, 1, 0], [21, 2, 1], [21, 3, 2], [21, 4, 3],
	]
	for sp in spots:
		_try_build(main, str(human.tower_cards[int(sp[2])]), int(sp[0]), int(sp[1]))
	var upgraded: int = 0
	for col in range(4, 24):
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
	# 過咗 50 秒派怪鎖先展示派怪
	_step_until(main, 50.5)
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
		_motion(main, _cell_pos(main, int(best.col), int(best.row)))
		await _frames(2)
		print("selected tower ", best.type, " lv", best.level)
		await _capture(shot_dir + "05_tower_selected.png")

	# 06 起塔預覽（合法格＋路徑差）
	main._select_build(str(human.tower_cards[0]))
	main.camera_x = 0.0
	_motion(main, _cell_pos(main, 6, 5))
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

	# 15 新 8 種怪獸美術（直接放上玩家賽道；x 揀牆柱之間嘅空位）
	main.camera_x = 0.0
	main._set_active_lane(0)
	main.selected_build = ""
	main.hover_pos = Vector2(-9999, -9999)
	var new_species: Array = ["swarm", "mossling", "bat", "gargoyle", "assassin", "immortal", "dragon", "titan"]
	var news_x: Array = [2.5, 6.5, 8.5, 10.5, 12.5, 14.5, 16.5, 20.5]
	for idx in range(new_species.size()):
		main.sim.spawn_monster_at(human.id, 0, str(new_species[idx]), float(news_x[idx]), 5.5, {})
	await _frames(2)
	print("new monsters ", _stats(main))
	await _capture(shot_dir + "15_new_monsters.png")

	# 16 鏡頭向右捲到最尾
	main.camera_x = float(GameData.SCROLL_MAX)
	await _frames(2)
	await _capture(shot_dir + "16_camera_scrolled.png")
	main.camera_x = 0.0
	await _frames(1)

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

	# 13–24 卡牌收藏：碎片／解鎖／升星／萬能／確認窗／規則／篩選／開箱
	main._back_to_menu()
	await _frames(1)
	_setup_showcase_profile(main)
	main.meta.save_profile()
	main._open_collection()
	await _frames(3)
	print("collection counts=", main._collection_counts())
	var all_ids: Array = main._collection_filtered_ids()
	_motion(main, _center(main._collection_card_rect(all_ids.find("arrow"))))
	await _frames(2)
	await _capture(shot_dir + "13_collection.png")

	# 18 卡牌詳情：塔（箭塔 1★，碎片 10／10 可升 2★）
	_click(main, _center(main._collection_card_rect(all_ids.find("arrow"))))
	await _frames(5)
	print("detail tower=", main.collection_selected, " overlay=", main.overlay, " stars=", main.meta.get_stars("arrow"), " shards=", main.meta.get_shards("arrow"))
	await _capture(shot_dir + "18_collection_detail_tower.png")

	# 20 升星確認窗（箭塔 1★→2★：舊→新綠色高亮、原始碎片消耗）
	_click(main, _center(main._card_detail_star_rect()))
	await _frames(3)
	print("star confirm=", main.star_confirm_card_id, " overlay=", main.overlay)
	await _capture(shot_dir + "20_star_confirm.png")
	_click(main, _center(main._confirm_cancel_rect()))
	await _frames(2)
	print("star cancel -> confirm=", main.star_confirm_card_id, " overlay=", main.overlay, " stars=", main.meta.get_stars("arrow"))
	_click(main, _center(main._card_detail_close_rect()))
	await _frames(1)

	# 24 升星確認窗（混合支付：盾衛 4★→5★，原始 38＋萬能 2，Lv5 新效果）
	_click(main, _center(main._collection_card_rect(all_ids.find("shield"))))
	await _frames(5)
	print("detail shield=", main.collection_selected, " overlay=", main.overlay)
	_click(main, _center(main._card_detail_star_rect()))
	await _frames(3)
	var shield_cost: int = GameData.star_shard_cost("shield", 5)
	print("star confirm mixed=", main.star_confirm_card_id, " overlay=", main.overlay, " cost=", shield_cost, " split=", main.meta.split_payment("shield", shield_cost))
	await _capture(shot_dir + "24_star_confirm_mixed.png")
	_click(main, _center(main._confirm_cancel_rect()))
	await _frames(2)
	_click(main, _center(main._card_detail_close_rect()))
	await _frames(1)

	# 19 卡牌詳情：未解鎖怪獸（攻城泰坦，灰色 1★ 基礎屬性＋解鎖進度 1／2）
	var titan_idx: int = all_ids.find("titan")
	_click(main, _center(main._collection_card_rect(titan_idx)))
	await _frames(5)
	print("detail monster=", main.collection_selected, " overlay=", main.overlay, " locked=", not main.meta.is_unlocked("titan"), " shards=", main.meta.get_shards("titan"))
	await _capture(shot_dir + "19_collection_detail_monster.png")
	_click(main, _center(main._card_detail_close_rect()))
	await _frames(1)

	# 21 解鎖確認窗（狙擊塔 3／3 碎片可解鎖）
	var sniper_idx: int = all_ids.find("sniper")
	_click(main, _center(main._collection_card_rect(sniper_idx)))
	await _frames(5)
	print("detail sniper=", main.collection_selected, " overlay=", main.overlay)
	_click(main, _center(main._card_detail_unlock_rect()))
	await _frames(3)
	print("unlock confirm=", main.unlock_confirm_card_id, " overlay=", main.overlay)
	await _capture(shot_dir + "21_unlock_confirm.png")
	_click(main, _center(main._confirm_cancel_rect()))
	await _frames(2)
	print("unlock cancel -> confirm=", main.unlock_confirm_card_id, " overlay=", main.overlay, " unlocked=", main.meta.is_unlocked("sniper"))
	_click(main, _center(main._card_detail_close_rect()))
	await _frames(1)

	# 22 收藏規則／寶箱機率
	_click(main, _center(main._collection_rules_rect()))
	await _frames(3)
	print("rules overlay=", main.overlay)
	await _capture(shot_dir + "22_collection_rules.png")
	_click(main, _center(main._rules_done_rect()))
	await _frames(1)

	# 17 收藏分級篩選（鑽）
	_click(main, _center(main._collection_filter_rect(6)))
	await _frames(2)
	print("collection filter=", main.collection_filter, " ids=", main._collection_filtered_ids())
	await _capture(shot_dir + "17_collection_filter.png")
	_click(main, _center(main._collection_filter_rect(0)))
	await _frames(1)

	# 23 可升星 quick filter（箭塔／毒塔／盾衛）
	_click(main, _center(main._collection_ready_rect()))
	await _frames(2)
	print("collection ready filter=", main.collection_filter, " ids=", main._collection_filtered_ids())
	await _capture(shot_dir + "23_collection_filter_ready.png")
	_click(main, _center(main._collection_ready_rect()))
	await _frames(1)
	print("collection ready toggle off=", main.collection_filter)

	# 14 開箱 reveal（filter 重設「全部」；5★ 滿星怪中獎轉萬能碎片）
	_click(main, _center(main._collection_open_rect()))
	await _frames(3)
	print("collection reveal=", main.collection_reveal, " chests=", main.meta.chests(), " filter=", main.collection_filter)
	await _capture(shot_dir + "14_collection_chest.png")
	_click(main, _center(main._collection_reveal_clear_rect()))
	await _frames(1)

	# 25/26 牌組預設（3 格：使用中／已存／空；覆寫確認窗）
	main._back_to_menu()
	await _frames(1)
	main.meta.set_deck(GameData.DEFAULT_TOWER_DECK, GameData.DEFAULT_MONSTER_DECK)
	var alt_towers: Array = GameData.DEFAULT_TOWER_DECK.duplicate()
	var moved: String = str(alt_towers.pop_front())
	alt_towers.append(moved)
	print("preset save0=", main.meta.save_preset(0, GameData.DEFAULT_TOWER_DECK, GameData.DEFAULT_MONSTER_DECK), " save1=", main.meta.save_preset(1, alt_towers, GameData.DEFAULT_MONSTER_DECK))
	main._open_deck()
	await _frames(3)
	print("deck preset states=", [main._preset_slot_state(0)["state"], main._preset_slot_state(1)["state"], main._preset_slot_state(2)["state"]])
	_motion(main, _center(main._deck_preset_load_rect(1)))
	await _frames(2)
	await _capture(shot_dir + "25_deck_presets.png")
	_click(main, _center(main._deck_preset_overwrite_rect(1)))
	await _frames(3)
	print("deck preset confirm overlay=", main.overlay, " action=", main.preset_confirm_action, " index=", main.preset_confirm_index)
	await _capture(shot_dir + "26_deck_preset_confirm.png")
	_click(main, _center(main._deck_preset_confirm_cancel_rect()))
	await _frames(1)
	print("deck preset cancel overlay=", main.overlay)

	# --- 新系統展示：任務／聯賽／商店／寶石確認／賽季結算／棄權確認 ---
	main._back_to_menu()
	await _frames(1)
	main.meta.silver = 1280
	main.meta.gems = 180
	main.meta.ranked["points"] = 420
	main.meta.ranked["peak_points"] = 520
	main.meta.ranked["season_matches"] = 9
	main.meta.ranked["season_wins"] = 4
	main.meta.ranked["season_podiums"] = 6
	main.meta.ranked["placement_left"] = 0
	main.meta.refresh_missions()
	var show_progress: Array = [["daily", "d_play", 2], ["daily", "d_podium", 1], ["daily", "d_chest", 1], ["weekly", "w_win", 3], ["weekly", "w_play", 5], ["weekly", "w_star", 1]]
	for item in show_progress:
		main.meta.missions[str(item[0])][str(item[1])]["progress"] = int(item[2])
	main.meta.claim_mission("daily", "d_play")
	main.meta.claim_mission("weekly", "w_play")
	main._open_missions()
	await _frames(3)
	print("missions tab=", main.missions_tab)
	await _capture(shot_dir + "27_missions_daily.png")
	_click(main, _center(main._missions_tab_rect("weekly")))
	await _frames(2)
	await _capture(shot_dir + "28_missions_weekly.png")
	main._close_missions()
	await _frames(1)

	# 29 聯賽頁
	main._open_league()
	await _frames(3)
	print("league scroll=", main.league_scroll, " rank=", main.meta.player_rank(), " points=", main.meta.ranked.get("points", 0), " days_left=", main.meta.days_left_in_season())
	await _capture(shot_dir + "29_league.png")
	main._close_league()
	await _frames(1)

	# 30 商店
	main._open_shop()
	main.shop_index = 4
	await _frames(3)
	_motion(main, _center(main._shop_buy_rect(4)))
	await _frames(2)
	await _capture(shot_dir + "30_shop.png")

	# 31 寶石確認（金環 120 寶石）
	main.shop_index = 0
	main._shop_click_item(0)
	await _frames(3)
	print("gem confirm=", main.overlay, " kind=", main.gem_confirm_kind, " arg=", main.gem_confirm_arg)
	await _capture(shot_dir + "31_gem_confirm.png")
	main._cancel_gem_confirm()
	await _frames(1)

	# 32 銀幣稱號確認（塔主 3,000 銀幣）
	main.meta.silver = 3400
	main.shop_index = 4
	main._shop_click_item(4)
	await _frames(3)
	await _capture(shot_dir + "32_title_confirm.png")
	main._cancel_gem_confirm()
	await _frames(1)
	main._close_shop()
	await _frames(1)

	# 33 賽季結算：上季 11 月（精英）→ 12 月自動結算
	main.meta.ranked["season"] = "2026-11"
	main.meta.ranked["settled_season"] = ""
	main.meta.ranked["points"] = 1250
	main.meta.ranked["peak_points"] = 1400
	main.meta.ranked["season_peak"] = 1400
	main.meta.ranked["season_matches"] = 18
	main.meta.ranked["season_wins"] = 8
	main.meta.ranked["season_podiums"] = 11
	main.meta.ranked["placement_left"] = 0
	main._back_to_menu()
	await _frames(3)
	print("season settle overlay=", main.overlay, " last=", main.meta.ranked.get("last_settlement", {}))
	await _capture(shot_dir + "33_season_settle.png")
	main._close_season_settle()
	await _frames(1)

	# 34 棄權確認（對戰中撳重開）
	main._start_match()
	await _frames(2)
	main._open_forfeit_confirm("restart")
	await _frames(2)
	print("forfeit overlay=", main.overlay, " action=", main.forfeit_confirm_action)
	await _capture(shot_dir + "34_forfeit_confirm.png")
	main._cancel_forfeit_confirm()
	await _frames(1)

	# --- 局外天賦展示（35–39，docs/design/talent/design-pack.md §5.7）---
	main._back_to_menu()
	await _frames(1)
	_motion(main, Vector2(10, 10))

	# 35 新檔 Lv1、1 點、全鎖（小可點）
	main.meta.talent = GameMeta.create_initial_talent()
	main.meta.save_profile()
	main._open_talents()
	await _frames(3)
	print("talents lv1 label=", main._talent_menu_label(), " level=", main._talent_level_text(), " xp=", main._talent_xp_progress_text(), " avail=", main.meta.talent_available(), " used=", main.meta.talent_points_used())
	await _capture(shot_dir + "35_talents_lv1.png")
	main.overlay = ""
	await _frames(1)

	# 36 Build A：塔破陣 20＋怪小強 10（Lv30、已用 30、可用 0）
	main.meta.talent = GameMeta.create_initial_talent()
	main.meta.talent["xp"] = GameData.XP_TOTAL_CAP
	main.meta.talent["spent"]["tower"] = {"small": [3, 2], "strong": [2, 3], "core": "break", "mastery": 0}
	main.meta.talent["spent"]["monster"] = {"small": [3, 2], "strong": [2, 3], "core": "", "mastery": 0}
	main.meta.save_profile()
	main._open_talents()
	await _frames(3)
	print("talents build A label=", main._talent_menu_label(), " used=", main.meta.talent_points_used(), " avail=", main.meta.talent_available(), " summary=", main.meta.talent_short_summary())
	await _capture(shot_dir + "36_talents_build_a.png")
	main.overlay = ""
	await _frames(1)

	# 37 Build C：金賞金＋精研 10（10 粒金 pip；hover 精研卡顯示全句）
	main.meta.talent = GameMeta.create_initial_talent()
	main.meta.talent["xp"] = GameData.XP_TOTAL_CAP
	main.meta.talent["spent"]["gold"] = {"small": [4, 1], "strong": [3, 2], "core": "bounty", "mastery": 10}
	main.meta.save_profile()
	main._open_talents()
	await _frames(2)
	_motion(main, _center(main._talent_mastery_rect(2)))
	await _frames(3)
	print("talents build C label=", main._talent_menu_label(), " used=", main.meta.talent_points_used(), " avail=", main.meta.talent_available(), " summary=", main.meta.talent_short_summary(), " status=", main._talent_col_status_text("gold"), " hover=", main._talent_hover_text())
	await _capture(shot_dir + "37_talents_build_c_mastery.png")
	main.overlay = ""
	_motion(main, Vector2(10, 10))
	await _frames(1)

	# 38 結算：Lv12（645 歷練）贏第 1 名 +120 → Lv13（天賦點 +1）
	main.meta.talent = GameMeta.create_initial_talent()
	main.meta.talent["xp"] = GameData.xp_for_level(12)
	main.meta.talent["spent"]["tower"] = {"small": [3, 2], "strong": [2, 2], "core": "", "mastery": 0}
	main.meta.save_profile()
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
	print("result xp overlay=", main.overlay, " rank=", main.last_result_rank, " xp=", main.last_result_xp, " match=", main.last_result_xp_match, " lvl=", main.last_result_level_before, "->", main.last_result_level_after, " gained=", main.last_result_levels_gained, " suffix=[", main._result_xp_suffix(), "][", main._result_levelup_suffix(), "]")
	await _capture(shot_dir + "38_result_xp.png")

	# 39 暫停頁底部「已啟用天賦：…」一行（Build A）
	main._back_to_menu()
	await _frames(1)
	main.meta.talent = GameMeta.create_initial_talent()
	main.meta.talent["xp"] = GameData.XP_TOTAL_CAP
	main.meta.talent["spent"]["tower"] = {"small": [3, 2], "strong": [2, 3], "core": "break", "mastery": 0}
	main.meta.talent["spent"]["monster"] = {"small": [3, 2], "strong": [2, 3], "core": "", "mastery": 0}
	main.meta.save_profile()
	main._start_match()
	await _frames(2)
	main.overlay = "pause"
	await _frames(2)
	print("pause talents summary=[", main._pause_talent_summary(), "] fit=", main._fit_text(main._pause_talent_summary(), 440.0, 13))
	await _capture(shot_dir + "39_pause_talents.png")
	main.overlay = ""
	await _frames(1)

	# --- 新增截圖 40–46（docs/design/meta-ui/design-pack.md §5.9）---
	main._back_to_menu()
	await _frames(1)
	_motion(main, Vector2(10, 10))

	# 40 主選單：3 類 badge（寶箱 ×2、任務可領 1、天賦可用 3）
	main.meta.talent = GameMeta.create_initial_talent()
	main.meta.talent["xp"] = GameData.xp_for_level(12)
	main.meta.talent["spent"]["tower"] = {"small": [3, 2], "strong": [2, 2], "core": "", "mastery": 0}
	main.meta.missions = main.meta.normalize_missions(null)
	main.meta.missions["daily"]["d_play"]["progress"] = 2
	main.meta.inventory["chests"] = 2
	main.meta.save_profile()
	await _frames(2)
	print("40 menu badges=", main._menu_badges())
	await _capture(shot_dir + "40_menu_badges.png")

	# 41 主選單開玩法說明
	_click(main, _center(main._menu_help_rect()))
	await _frames(3)
	print("41 help overlay=", main.overlay)
	await _capture(shot_dir + "41_help_from_menu.png")
	main._close_help()
	await _frames(1)

	# 42 meta toast（領取任務後）
	main._open_missions()
	await _frames(2)
	main._missions_claim_slot(0)
	await _frames(1)
	print("42 toast=[", main.toast_text, "] timer=", main.toast_timer)
	main._close_missions()
	await _frames(2)
	await _capture(shot_dir + "42_toast_meta.png")
	main.toast_timer = 0.0
	await _frames(1)

	# 43 收藏空篩選（可升星 0 種）
	main._open_collection()
	await _frames(2)
	# 清走碎片，令「可升星」篩選一定冇結果
	for cid in GameData.ALL_CARD_IDS:
		main.meta.card_entry(str(cid))["shards"] = 0
	main.meta.inventory["universal_shards"] = {"tower": {}, "monster": {}}
	main.collection_filter = main.READY_FILTER
	await _frames(2)
	print("43 empty filter=", main.collection_filter, " ids=", main._collection_filtered_ids().size())
	await _capture(shot_dir + "43_collection_empty_filter.png")
	main.collection_filter = "all"
	await _frames(1)
	main._back_to_menu()
	await _frames(1)

	# 44 收藏：hover 未解鎖卡（bat 差 1 碎片）
	_setup_showcase_profile(main)
	main.meta.save_profile()
	main._open_collection()
	await _frames(2)
	main.collection_filter = "all"
	var ids44: Array = main._collection_filtered_ids()
	_motion(main, _center(main._collection_card_rect(ids44.find("bat"))))
	await _frames(2)
	print("44 locked hover bat card_state=", main._card_state("bat"))
	await _capture(shot_dir + "44_collection_locked_hover.png")
	main._back_to_menu()
	await _frames(1)
	_motion(main, Vector2(10, 10))

	# 45 寶石不足時 gem confirm（gold OK disabled）
	main.meta.gems = 0
	main._open_shop()
	await _frames(2)
	main.shop_index = 0
	# 直接開 confirm（正常點擊寶石不足會用 toast 擋住，唔會開 confirm）
	main._open_gem_confirm("chest", "chest")
	await _frames(3)
	print("45 confirm overlay=", main.overlay, " kind=", main.gem_confirm_kind, " affordable=", main._gem_confirm_affordable())
	await _capture(shot_dir + "45_confirm_disabled.png")
	main._cancel_gem_confirm()
	await _frames(1)
	main._close_shop()
	await _frames(1)

	# 46 收藏頁 theme_night 淺色 wash
	if not main.meta.owns_cosmetic("theme_night"):
		main.meta.cosmetics["owned"].append("theme_night")
	main.meta.equip_cosmetic("theme_night")
	main._open_collection()
	await _frames(2)
	print("46 theme=", main.meta.equipped_cosmetic("theme"))
	await _capture(shot_dir + "46_collection_theme_night.png")
	main.meta.unequip_cosmetic("theme")

	# 47 商店：已裝備（金環）＋寶箱已售罄（全部卡 5★）
	if not main.meta.owns_cosmetic("frame_gold"):
		main.meta.cosmetics["owned"].append("frame_gold")
	main.meta.equip_cosmetic("frame_gold")
	for cid47 in GameData.ALL_CARD_IDS:
		var e47: Dictionary = main.meta.card_entry(str(cid47))
		e47["unlocked"] = true
		e47["stars"] = GameData.MAX_STARS
	main.meta.gems = 180
	main._open_shop()
	main.shop_index = 0
	await _frames(3)
	print("47 shop equipped=", main.meta.equipped_cosmetic("frame"), " cards_max=", main.meta.all_cards_max())
	await _capture(shot_dir + "47_shop_equipped_soldout.png")
	main._close_shop()

	main.queue_free()
	await process_frame
	_remove_profile()
	quit(0)
