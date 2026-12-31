extends SceneTree
## 繪圖快取（scripts/draw_cache.gd）同 battle_view 快取 key／LOD helper 單元測試。
## 執行：Godot --headless --path <project> -s res://tests/test_draw_cache.gd
## 註：headless 冇 GPU renderer，DrawCache auto 模式會自動停用；呢度用內部狀態直接測 request／finish／fallback 邏輯。

const DrawCache = preload("res://scripts/draw_cache.gd")
const BattleViewScript = preload("res://scripts/battle_view.gd")


class FakeMonster extends RefCounted:
	var type: String = "grunt"
	var id: int = 0


var _checks: int = 0
var _failures: Array = []


func _check(cond: bool, label: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(label)


func _initialize() -> void:
	print("== test_draw_cache ==")
	_test_setup_modes()
	_test_request_queue()
	_test_unpremultiply()
	_test_finish_and_fallback()
	_test_queue_cap()
	_test_sprite_helpers()
	_test_lane_key()
	_test_attach_headless()
	if _failures.is_empty():
		print("ALL TESTS PASSED (%d checks)" % _checks)
		quit(0)
	else:
		print("TESTS FAILED: %d failures / %d checks" % [_failures.size(), _checks])
		for f in _failures:
			print("  FAIL: " + str(f))
		quit(1)


func _force_on(dc) -> void:
	dc.setup(null, "auto")
	dc._enabled = true
	dc._state = "on"


func _test_setup_modes() -> void:
	var dc = DrawCache.new()
	dc.setup(null, "off")
	_check(not dc.is_on() and dc.state() == "off-arg", "mode off -> off-arg (%s)" % dc.state())
	dc.setup(null, "auto")
	var headless: bool = DisplayServer.get_name() == "headless"
	_check(dc.state() == ("off-headless" if headless else "off-nohost"), "auto without host (%s)" % dc.state())
	_check(not dc.is_on(), "auto without host is off")
	dc.setup(null, "on")
	_check(dc.state() == "off-nohost" and not dc.is_on(), "on without host -> off-nohost (%s)" % dc.state())
	var st: Dictionary = dc.stats()
	for k in ["baked", "failed", "dropped", "queued", "cached"]:
		_check(st.has(k) and int(st[k]) == 0, "stats key %s default 0" % k)
	_check(dc.get_tex("x") == null, "get_tex missing -> null")


func _test_request_queue() -> void:
	var dc = DrawCache.new()
	dc.setup(null, "off")
	dc.request("k", {"size": Vector2i(4, 4)})
	_check(int(dc.stats()["queued"]) == 0, "request ignored when disabled")
	_force_on(dc)
	dc.request("a", {"size": Vector2i(4, 4), "v": 1})
	dc.request("a", {"size": Vector2i(4, 4), "v": 2})
	_check(int(dc.stats()["queued"]) == 1, "same key queued once (%d)" % int(dc.stats()["queued"]))
	_check(int(dc._pending[0]["v"]) == 1, "first request payload kept")
	dc.request("b", {"size": Vector2i(4, 4)}, true)
	_check(int(dc.stats()["queued"]) == 2, "priority queued")
	_check(str(dc._pending[0]["key"]) == "b", "priority goes to front (%s)" % str(dc._pending[0]["key"]))
	dc.request("", {"size": Vector2i(4, 4)})
	_check(int(dc.stats()["queued"]) == 2, "empty key ignored")
	# pump 冇 SubViewport（測試環境）唔會 crash、唔會清 queue
	dc.pump(Callable())
	_check(not dc._busy and int(dc.stats()["queued"]) == 2, "pump without viewport is a no-op")
	# 同一 key 烘緊期間唔會再排
	dc._cur = {"key": "c"}
	dc._busy = true
	dc.request("c", {"size": Vector2i(4, 4)})
	_check(int(dc.stats()["queued"]) == 2, "key currently baking not queued again")


func _test_unpremultiply() -> void:
	# 透明 SubViewport 讀返嚟係預乘 alpha：rgb 已乘 a；還原 straight alpha 後普通 mix blend 先啱色。
	var p := Image.create_empty(2, 2, false, Image.FORMAT_RGBA8)
	p.set_pixel(0, 0, Color8(128, 64, 32, 128))   # 預乘：rgb = straight * 0.5
	p.set_pixel(1, 0, Color8(200, 100, 50, 255))  # 全不透明唔郁
	p.set_pixel(0, 1, Color8(0, 0, 0, 0))         # 全透明唔郁
	p.set_pixel(1, 1, Color8(255, 255, 255, 1))   # a=1，還原會 clamp 255
	var out: Image = DrawCache.unpremultiply_alpha(p)
	var c00: Color = out.get_pixel(0, 0)
	_check(absf(c00.r8 - 255) <= 1 and absf(c00.g8 - 128) <= 1 and absf(c00.b8 - 64) <= 1 and c00.a8 == 128, "premul half-alpha unpremultiplied (%s)" % c00)
	var c10: Color = out.get_pixel(1, 0)
	_check(c10.r8 == 200 and c10.g8 == 100 and c10.b8 == 50 and c10.a8 == 255, "opaque pixel untouched")
	var c01: Color = out.get_pixel(0, 1)
	_check(c01.a8 == 0, "transparent pixel untouched")
	var c11: Color = out.get_pixel(1, 1)
	_check(c11.r8 == 255 and c11.a8 == 1, "near-zero alpha clamps to 255")
	# 冇半透明 pixel（場地圖）原樣 return，唔使複製
	var opaque := Image.create_empty(2, 2, false, Image.FORMAT_RGBA8)
	opaque.fill(Color(0.2, 0.4, 0.6, 1.0))
	_check(DrawCache.unpremultiply_alpha(opaque) == opaque, "opaque image returned as-is")
	# 非 RGBA8 原樣 return
	var rgb := Image.create_empty(2, 2, false, Image.FORMAT_RGB8)
	_check(DrawCache.unpremultiply_alpha(rgb) == rgb, "non-RGBA8 returned as-is")
	# creep job 經 _finish_job 會自動還原；lane job 唔會（場地圖全不透明）
	var dc = DrawCache.new()
	_force_on(dc)
	dc._sheet = DrawCache.BakeSheet.new()
	dc._finish_job({"key": "m|grunt||0|0", "kind": "creep"}, p, Vector2i(2, 2))
	var tex: ImageTexture = dc.get_tex("m|grunt||0|0")
	var got: Color = tex.get_image().get_pixel(0, 0)
	_check(absf(got.r8 - 255) <= 1 and absf(got.g8 - 128) <= 1 and got.a8 == 128, "creep bake stores straight alpha (%s)" % got)
	dc._sheet.free()
	dc._sheet = null


func _test_finish_and_fallback() -> void:
	var dc = DrawCache.new()
	_force_on(dc)
	dc._sheet = DrawCache.BakeSheet.new()
	# 影像驗證
	_check(not dc._valid_image(null, Vector2i(4, 4)), "null image invalid")
	var empty := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	_check(not dc._valid_image(empty, Vector2i(4, 4)), "empty image invalid")
	var img := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 0, 0, 1))
	_check(dc._valid_image(img, Vector2i(4, 4)), "filled image valid")
	_check(not dc._valid_image(img, Vector2i(4, 5)), "size mismatch invalid")
	var clear := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	_check(not dc._valid_image(clear, Vector2i(4, 4)), "transparent image invalid")
	# 成功烘一張場地 texture
	dc._cur = {"key": "lane:0|p1|1"}
	dc._busy = true
	dc._finish_job({"key": "lane:0|p1|1"}, img, Vector2i(4, 4))
	_check(int(dc.stats()["baked"]) == 1 and int(dc.stats()["cached"]) == 1, "first bake stored")
	_check(dc.get_tex("lane:0|p1|1") != null, "texture available after bake")
	_check(not dc._busy and dc._cur.is_empty(), "busy/cur cleared after finish")
	# 新場地 key 存好之後，同線舊 key 掉走
	var img2 := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	img2.fill(Color(0, 1, 0, 1))
	dc._finish_job({"key": "lane:0|p1|2"}, img2, Vector2i(4, 4))
	_check(int(dc.stats()["baked"]) == 2, "second bake counted")
	_check(int(dc.stats()["cached"]) == 1, "superseded lane key purged (%d)" % int(dc.stats()["cached"]))
	_check(dc.get_tex("lane:0|p1|1") == null and dc.get_tex("lane:0|p1|2") != null, "new lane key kept")
	# 怪獸 sprite key 唔會被場地 purge 影響
	dc._finish_job({"key": "m|grunt||0|0"}, img, Vector2i(4, 4))
	dc._finish_job({"key": "lane:1|p2|0"}, img2, Vector2i(4, 4))
	_check(dc.get_tex("m|grunt||0|0") != null, "sprite key survives lane purge")
	_check(int(dc.stats()["cached"]) == 3, "cached = 1 sprite + 2 lanes (%d)" % int(dc.stats()["cached"]))
	# 過期 job 唔存入
	dc._finish_job({"key": "lane:0|p1|3", "stale": true}, img, Vector2i(4, 4))
	_check(int(dc.stats()["dropped"]) == 1 and dc.get_tex("lane:0|p1|3") == null, "stale job dropped")
	# 連續 3 次失敗 -> fallback 並清空
	dc._finish_job({"key": "lane:2|p3|0"}, null, Vector2i.ZERO)
	dc._finish_job({"key": "lane:2|p3|0"}, null, Vector2i.ZERO)
	_check(dc.is_on() and int(dc.stats()["failed"]) == 2, "two failures still enabled")
	dc._finish_job({"key": "lane:2|p3|0"}, null, Vector2i.ZERO)
	_check(not dc.is_on() and dc.state() == "fallback", "third failure -> fallback (%s)" % dc.state())
	_check(int(dc.stats()["cached"]) == 0, "fallback clears cache")
	# fallback 後 request 無效
	dc.request("lane:0|p1|9", {"size": Vector2i(4, 4)})
	_check(int(dc.stats()["queued"]) == 0, "request after fallback ignored")
	dc._sheet.free()
	dc._sheet = null


func _test_queue_cap() -> void:
	var dc = DrawCache.new()
	_force_on(dc)
	for i in range(100):
		dc.request("k%d" % i, {"size": Vector2i(4, 4)})
	_check(int(dc.stats()["queued"]) == DrawCache.MAX_PENDING, "queue capped at MAX_PENDING (%d)" % int(dc.stats()["queued"]))
	_check(not dc._pending_keys.has("k0"), "trimmed key removed from pending set")
	_check(dc._pending_keys.has("k%d" % (100 - DrawCache.MAX_PENDING)), "newest key still pending")
	# 排隊上限唔影響 priority 插隊
	dc2_queue_priority()


func dc2_queue_priority() -> void:
	var dc = DrawCache.new()
	_force_on(dc)
	for i in range(DrawCache.MAX_PENDING):
		dc.request("p%d" % i, {"size": Vector2i(4, 4)})
	dc.request("lane:0|p1|5", {"size": Vector2i(1920, 720)}, true)
	_check(str(dc._pending[0]["key"]) == "lane:0|p1|5", "priority once more at front")
	_check(int(dc.stats()["queued"]) == DrawCache.MAX_PENDING, "priority keeps queue cap")


func _test_sprite_helpers() -> void:
	var bv = BattleViewScript.new()
	# key 格式
	_check(bv.creep_sprite_key("grunt", Color("#ff5d68"), 0, 1) == "m|grunt||0|1", "grunt key")
	_check(bv.creep_sprite_key("brute", Color("#ff5d68"), 1, 0) == "m|brute|ff5d68|1|0", "brute key carries team")
	_check(bv.creep_sprite_key("grunt", Color("#00ff00"), 0, 1) == bv.creep_sprite_key("grunt", Color("#ff0000"), 0, 1), "non-brute ignores team")
	_check(bv.creep_sprite_key("brute", Color("#ff0000"), 0, 0) != bv.creep_sprite_key("brute", Color("#00ff00"), 0, 0), "brute differs by team")
	_check(bv.creep_sprite_key("grunt", Color.WHITE, 0, 0) != bv.creep_sprite_key("grunt", Color.WHITE, 1, 0), "key differs by flip")
	_check(bv.creep_sprite_key("grunt", Color.WHITE, 0, 0) != bv.creep_sprite_key("grunt", Color.WHITE, 0, 1), "key differs by pose")
	# flip 判斷
	_check(bv.creep_flip(Vector2(-1, 0)) == 1, "flip left")
	_check(bv.creep_flip(Vector2(1, 0)) == 0, "flip right")
	_check(bv.creep_flip(Vector2(-0.1, 1)) == 0, "flip mostly down")
	_check(bv.creep_flip(Vector2(-0.5, 0.5)) == 1, "flip diagonal left")
	_check(bv.creep_flip(Vector2(-0.149, 0)) == 0, "flip just above threshold stays right")
	_check(bv.creep_flip(Vector2(-0.2, 0)) == 1, "flip past threshold turns left")
	# 每種怪都有 anim speed 同合法 cell（偶數、夠大載晒成隻怪）
	var ok_cells: bool = true
	var ok_speed: bool = true
	for type_key in GameData.MONSTERS.keys():
		if not BattleViewScript.CREEP_ANIM_SPEED.has(type_key):
			ok_speed = false
			continue
		var s: float = float(BattleViewScript.CREEP_RADIUS.get(type_key, 12.0))
		var sz: int = int(bv.creep_sprite_cell(str(type_key)))
		if sz % 2 != 0 or float(sz) < s * 2.0 * BattleViewScript.CREEP_ART_HALF - 1e-6:
			ok_cells = false
	_check(ok_speed, "every monster type has CREEP_ANIM_SPEED")
	_check(ok_cells, "every sprite cell is even and fits 2.6x radius")
	_check(int(bv.creep_sprite_cell("grunt")) == 86, "grunt cell = 86 (%d)" % int(bv.creep_sprite_cell("grunt")))
	_check(int(bv.creep_sprite_cell("swarm")) == 48, "swarm cell = 48 (%d)" % int(bv.creep_sprite_cell("swarm")))
	# pose：由 _anim 同 id 決定、週期 2、每個 pose 隔 π/2
	var fm := FakeMonster.new()
	fm.type = "grunt"
	fm.id = 0
	bv._anim = 0.0
	_check(bv.creep_pose(fm) == 0, "pose at t=0 id=0")
	var q: float = BattleViewScript.CREEP_POSE_QUANTUM / float(BattleViewScript.CREEP_ANIM_SPEED["grunt"])
	bv._anim = q
	_check(bv.creep_pose(fm) == 1, "pose toggles after quarter cycle")
	bv._anim = q * 2.0
	_check(bv.creep_pose(fm) == 0, "pose period is 2")
	bv._anim = 0.0
	var fm3 := FakeMonster.new()
	fm3.type = "grunt"
	fm3.id = 3
	_check(bv.creep_pose(fm3) == 1, "id offsets pose phase")
	bv._anim = 0.0
	_check(bv.creep_pose(fm) == 0, "pose deterministic")


func _test_lane_key() -> void:
	var bv = BattleViewScript.new()
	var sim := Simulation.new()
	sim.start_match(1)
	sim.drain_events()
	bv._sim = sim
	var key0: String = bv.lane_static_key(0)
	_check(key0.begins_with("lane:0|%s|" % sim.state.lanes[0].owner), "lane key prefix (%s)" % key0)
	_check(key0 == bv.lane_static_key(0), "lane key stable")
	var key1: String = bv.lane_static_key(1)
	_check(key0 != key1, "different lanes differ")
	var tw := Simulation.TowerState.new()
	tw.id = 5
	tw.lane = 0
	tw.col = 3
	tw.row = 2
	sim.state.towers.append(tw)
	_check(bv.lane_static_key(0) != key0, "tower on lane 0 changes key")
	_check(bv.lane_static_key(1) == key1, "tower on lane 0 leaves lane 1 key")
	var key0b: String = bv.lane_static_key(0)
	tw.col = 4
	_check(bv.lane_static_key(0) != key0b, "tower column changes key")
	var key0c: String = bv.lane_static_key(0)
	tw.lane = 1
	_check(bv.lane_static_key(0) != key0c, "tower leaving lane changes key")
	var owner0: String = sim.state.lanes[0].owner
	sim.state.lanes[0].owner = "other"
	_check(bv.lane_static_key(0) != key0c, "owner change changes key")
	sim.state.lanes[0].owner = owner0


func _test_attach_headless() -> void:
	var bv = BattleViewScript.new()
	_check(bv.draw_cache_state() == "off", "state off before attach")
	_check(int(bv.draw_cache_stats().get("baked", 0)) == 0, "stats zero before attach")
	_check(bv._cache_tex("x") == null, "tex null before attach")
	bv.pump_draw_cache()
	var in_tree: bool = root != null and root.is_inside_tree()
	var auto_state: String = "off-headless"
	if DisplayServer.get_name() != "headless":
		auto_state = "on" if in_tree else "off-nohost"
	bv.attach_draw_cache(root, "auto")
	_check(bv.draw_cache_state() == auto_state, "attach auto state (%s, in_tree %s)" % [bv.draw_cache_state(), str(in_tree)])
	_check(bv._cache_tex("x") == null, "tex null after attach")
	bv.pump_draw_cache()
	_check(int(bv.draw_cache_stats().get("baked", 0)) == 0, "nothing baked in headless")
	var bv2 = BattleViewScript.new()
	bv2.attach_draw_cache(root, "off")
	_check(bv2.draw_cache_state() == "off-arg", "attach off state (%s)" % bv2.draw_cache_state())
	bv2.pump_draw_cache()
