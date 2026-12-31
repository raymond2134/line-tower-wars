class_name BattleView
extends RefCounted
## 新玩法（Line Tower Wars 式 4 營環形對戰）嘅場地繪圖。
## 美術沿用本 project 自己嘅 3/4 視角手繪／程序風格：
## 箭塔用 Blender sprite，其餘 11 種塔同 12 種怪獸用程序繪圖。

# B-01「柔光黏土玩具 Soft-Clay Toy」局內色盤
const COL_OUTLINE := Color("#4a3a52")
const COL_OUTLINE2 := Color("#6a5670")
const COL_GOLD := Color("#ffd166")
const COL_TEXT := Color("#e8edf7")
const CLAY_BOARD_LIGHT := Color("#fdf4e4")
const CLAY_BOARD_DARK := Color("#f5e2c4")
const CLAY_GROUT := Color("#e6c9a6")
const CLAY_TABLE := Color("#efd7b6")
const CLAY_TABLE_DEEP := Color("#e6c9a6")
const CLAY_CARD := Color("#fffaf0")
const CLAY_CREAM := Color("#fff3da")
const CLAY_CREAM2 := Color("#fff1d6")
const CLAY_PLAT := Color("#f6e5ca")
const CLAY_PLAT_DARK := Color("#d9bd98")
const CLAY_SHADOW := Color("#b98d68")
const CLAY_ROAD := Color("#cfa57e")
const CLAY_ROAD_MID := Color("#f6e2c6")
const CLAY_ROUTE := Color("#ff7d87")
const CLAY_ROSE := Color("#ff8a94")
const CLAY_MINT := Color("#a8e6cf")
const CLAY_PEACH := Color("#ffb38a")
const CLAY_SKY := Color("#9bd7f5")
const CLAY_LAV := Color("#c3b2f2")
const CLAY_BUTTER := Color("#ffe08a")
const CLAY_ORANGE := Color("#ffb866")
const CLAY_DARK := Color("#43334e")
const CLAY_DARK2 := Color("#6a4c7a")
const CLAY_EYE := Color("#3f3148")
const CLAY_WARN := Color("#e0525f")
const CLAY_GOOD := Color("#2f9e6a")
const CLAY_GOLDY := Color("#d98a2b")
const CLAY_HP_FULL := Color("#7ee787")
const CLAY_HP_LOW := Color("#ff6b78")
const CLAY_PINK := Color("#ffd9e0")
const CLAY_LEAF := Color("#a6e07a")
const CLAY_FOOT := Color("#7fc25e")
const SPRITE_DIR := "res://assets/sprites/"
const GRUNT_SPRITE_FPS := 9.0
const GRUNT_SCALE := 0.19
const GRUNT_ANCHOR := Vector2(116.4, 186.7)
const TOWER_SPRITE_SCALE := 0.25
const TOWER_SPRITE_ANCHOR := Vector2(107.9, 190.3)
const CREEP_RADIUS := GameData.MONSTER_RADIUS
# 繪圖快取（v1.1.2）：靜態場地＋怪獸 sprite 烘做 texture，見 scripts/draw_cache.gd
const DrawCacheScript := preload("res://scripts/draw_cache.gd")
# 每種怪嘅主導動畫角速度（rad/s；對應 art 入面 _mon_walk 嘅 speed）。烘 sprite 時每個 pose 隔 π/2。
const CREEP_ANIM_SPEED := {
	"swarm": 14.0, "grunt": 8.0, "runner": 12.0, "mossling": 4.0, "bat": 11.0,
	"shield": 7.0, "shade": 4.0, "brute": 5.0, "bomber": 14.0, "berserker": 8.0,
	"healer": 5.0, "ram": 6.0, "splitter": 6.0, "gargoyle": 5.0, "colossus": 4.0,
	"warlord": 6.0, "assassin": 11.0, "immortal": 3.0, "dragon": 5.0, "titan": 3.2,
}
const CREEP_POSE_QUANTUM := PI * 0.5
const CREEP_ART_HALF := 2.6          # sprite 半邊 = 半徑 × 2.6（art 最遠約 1.7s + 描邊）
const SPRITE_LOD_ON := 18            # 畫面上可見怪獸 ≥ 18：改用 2-pose sprite（LOD）
const SPRITE_LOD_OFF := 10           # 跌到 < 10 先轉返全程序動畫（遲滯）
const SPRITE_PRE_ON := 6             # 可見怪獸 ≥ 6 就開始預烘 sprite，等 LOD 開嗰陣已經 ready
const CULL_MARGIN := 100.0           # 鏡頭外 culling 邊界（px）
# 凸粒積木塔（iter3）：固定 BASE + 可旋轉 TURRET，art 40×44 放喺 72×72 格嘅 (16,8)。
# 尺寸／樞軸都係 _draw_tower_art 嘅 local 座標（local = (格內 px - 36) / 1.5）。
const BRICK_TYPES := ["arrow", "cannon", "frost", "watcher", "tesla", "venom"]
const BRICK_ART_RECT := Rect2(-13.3333, -18.6667, 26.6667, 29.3333)
const BRICK_PIVOT_Y := {"arrow": -2.3333, "cannon": -2.3333, "frost": -1.6667, "watcher": -1.6667, "tesla": -2.3333, "venom": -1.6667}
const BRICK_TURRET_TILT := 1.2217305  # ±70°：炮塔只圍頸環左右擺，唔會轉到反地心

var _canvas: CanvasItem = null
var _sim: Simulation = null
var _anim: float = 0.0
var _font: Font = null
var _tex_cache: Dictionary = {}
var _base_xform: Transform2D = Transform2D.IDENTITY
var _cur_xform: Transform2D = Transform2D.IDENTITY
var _viewer_id: String = ""
var _tower_skins: Dictionary = {}
var _cache = null
var _bake_cb: Callable
var _cam: float = 0.0
var _sprite_lod: bool = false
var _sprite_requested: Dictionary = {}
var _items: Array = []
var _item_less_cb: Callable


## 開／關繪圖快取。host = 主 Control（SubViewport 會掛喺佢下面）；mode = "auto"／"on"／"off"。
func attach_draw_cache(host: Node, mode: String = "auto") -> void:
	_cache = DrawCacheScript.new()
	_cache.setup(host, mode)
	_bake_cb = Callable(self, "_cache_bake")


func pump_draw_cache() -> void:
	if _cache != null and _cache.is_on():
		_cache.pump(_bake_cb)


func draw_cache_state() -> String:
	if _cache == null:
		return "off"
	return _cache.state()


func draw_cache_stats() -> Dictionary:
	if _cache == null:
		return {"baked": 0, "failed": 0, "dropped": 0, "queued": 0, "cached": 0}
	return _cache.stats()


func _cache_tex(key: String) -> Texture2D:
	if _cache == null or not _cache.is_on():
		return null
	return _cache.get_tex(key)


## 喺目前 transform 之上再套一層 local transform（例如塔／基地美術放大）。
func _push_xform(local: Transform2D) -> void:
	_cur_xform = _cur_xform * local
	_canvas.draw_set_transform(_cur_xform.origin, _cur_xform.get_rotation(), _cur_xform.get_scale())


func _pop_xform() -> void:
	_cur_xform = _base_xform
	_canvas.draw_set_transform(_base_xform.origin, _base_xform.get_rotation(), _base_xform.get_scale())


# ---------------------------------------------------------------------------
# 對外入口
# ---------------------------------------------------------------------------
func draw_world(canvas: CanvasItem, sim: Simulation, anim_time: float, st: Dictionary) -> void:
	_canvas = canvas
	_sim = sim
	_anim = anim_time
	_viewer_id = str(st.get("viewer_id", ""))
	var skins = st.get("tower_skins", {})
	_tower_skins = skins if skins is Dictionary else {}
	# 鏡頭 snap 到整數 pixel：快取 texture 可以 1:1 對齊（唔會因小數位移變模糊）
	var cam: float = roundf(clampf(float(st.get("camera_x", 0.0)), 0.0, float(GameData.SCROLL_MAX)))
	_cam = cam
	_base_xform = Transform2D(0.0, Vector2.ONE, 0.0, Vector2(-cam, 0.0))
	_cur_xform = _base_xform
	canvas.draw_set_transform(_base_xform.origin, 0.0, Vector2.ONE)
	if _font == null:
		_font = _load_font()
	var lane_i: int = int(st.get("active_lane", 0))
	var lane: Simulation.LaneState = sim.state.lanes[lane_i]
	var team: Color = GameData.faction_color(lane.owner)
	var lane_rect := Rect2(GameData.LANE_X, GameData.LANE_Y, GameData.LANE_W, GameData.LANE_H)
	var show_heat: bool = bool(st.get("show_heat", false))
	var show_grid: bool = bool(st.get("show_grid", false))
	var lane_tex: Texture2D = null
	if _cache != null and _cache.is_on() and not show_heat and not show_grid:
		lane_tex = _cache.get_tex(lane_static_key(lane_i))
		if lane_tex == null:
			_request_lane_bake(lane_i)
	if lane_tex != null:
		# 快取模式：一張 texture 取代成個靜態場地（背景＋格仔＋路線＋基地主體）
		canvas.draw_texture_rect(lane_tex, lane_rect, false, Color.WHITE)
		_draw_flow_dots(lane)
		_draw_base_live(lane_i)
	else:
		canvas.draw_rect(lane_rect, CLAY_TABLE_DEEP)
		_draw_backdrop(lane_i, team)
		_draw_tiles(lane, team)
		if show_heat:
			_draw_heat(lane)
		if show_grid:
			_draw_grid()
		_draw_flow(lane, team)
		_draw_base(lane_i)
	_draw_portal(lane_i)
	_draw_hover_hint(lane_i, st)
	_draw_build_preview(lane_i, st)
	_draw_selected_range(lane_i, st)
	_draw_items(lane_i, st)
	_draw_effects(st.get("effects", []))
	_draw_particles(st.get("particles", []))
	_draw_bars(lane_i)
	_draw_floaters(st.get("floaters", []))
	canvas.draw_rect(lane_rect, _a(COL_OUTLINE, 0.9), false, 3.0)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_base_xform = Transform2D.IDENTITY
	_cur_xform = Transform2D.IDENTITY
	_canvas = null
	_sim = null
	_viewer_id = ""
	_tower_skins = {}


# ---------------------------------------------------------------------------
# 繪圖快取：靜態場地／怪獸 sprite 烘圖
# ---------------------------------------------------------------------------
## 靜態場地 texture key：lane i + owner（主堡徽／旗色）+ 該線塔簽名（決定 lane.dist／路線）。
func lane_static_key(lane_i: int) -> String:
	return "lane:%d|%s|%d" % [lane_i, _sim.state.lanes[lane_i].owner, _lane_tower_sig(lane_i)]


func _lane_tower_sig(lane_i: int) -> int:
	var sig: int = 0
	for tw in _sim.state.towers:
		if tw.lane == lane_i:
			sig = (sig * 131 + tw.id * 17 + tw.col * 7 + tw.row * 3) & 0x3fffffff
	return sig


func _request_lane_bake(lane_i: int) -> void:
	if _cache == null or not _cache.is_on():
		return
	var key: String = lane_static_key(lane_i)
	_cache.request(key, {
		"kind": "lane",
		"lane": lane_i,
		"key": key,
		"sim": _sim,
		"size": Vector2i(GameData.LANE_W, GameData.LANE_H),
	}, true)


func _cache_bake(sheet: CanvasItem, job: Dictionary) -> void:
	match str(job.get("kind", "")):
		"lane":
			_bake_lane_into(sheet, job)
		"creep":
			_bake_creep_into(sheet, job)


func _bake_save() -> Array:
	return [_sim, _canvas, _base_xform, _cur_xform, _anim, _viewer_id]


func _bake_restore(saved: Array) -> void:
	_sim = saved[0]
	_canvas = saved[1]
	_base_xform = saved[2]
	_cur_xform = saved[3]
	_anim = saved[4]
	_viewer_id = saved[5]


func _bake_lane_into(sheet: CanvasItem, job: Dictionary) -> void:
	var lane_i: int = int(job.get("lane", 0))
	var sim: Simulation = job.get("sim")
	if sim == null or not is_instance_valid(sim):
		job["stale"] = true
		return
	var saved: Array = _bake_save()
	_sim = sim
	_canvas = sheet
	# 過期保護：用烘圖呢一刻嘅狀態重計 key（起塔／拆塔／換 owner 會令舊 key 失效）
	if lane_static_key(lane_i) != str(job.get("key", "")):
		job["stale"] = true
		_bake_restore(saved)
		return
	if _font == null:
		_font = _load_font()
	var lane: Simulation.LaneState = sim.state.lanes[lane_i]
	var team: Color = GameData.faction_color(lane.owner)
	_base_xform = Transform2D(0.0, Vector2.ONE, 0.0, Vector2(-float(GameData.LANE_X), -float(GameData.LANE_Y)))
	_cur_xform = _base_xform
	sheet.draw_set_transform(_base_xform.origin, 0.0, Vector2.ONE)
	_draw_backdrop(lane_i, team)
	_draw_tiles(lane, team)
	_draw_flow(lane, team, false)
	_draw_base_static(lane_i)
	sheet.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_bake_restore(saved)


func _bake_creep_into(sheet: CanvasItem, job: Dictionary) -> void:
	var type_key: String = str(job.get("type", "grunt"))
	var def: Dictionary = GameData.MONSTERS.get(type_key, {})
	if def.is_empty():
		job["stale"] = true
		return
	var s: float = float(CREEP_RADIUS.get(type_key, 12.0))
	var col: Color = Color(def["color"])
	var team: Color = Color(str(job.get("team_hex", "#ffffff")))
	var flip: float = -1.0 if int(job.get("flip", 0)) == 1 else 1.0
	var half: float = float(job.get("half", 1.0))
	var saved: Array = _bake_save()
	_sim = null
	_canvas = sheet
	_anim = float(job.get("t", 0.0))
	_base_xform = Transform2D(0.0, Vector2.ONE, 0.0, Vector2(half, half))
	_cur_xform = _base_xform
	sheet.draw_set_transform(_base_xform.origin, 0.0, Vector2.ONE)
	_draw_creep_art(type_key, s, col, team, 0, flip, Vector2.ZERO)
	sheet.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_bake_restore(saved)


## 怪獸 sprite key："m|<type>|<team（只限 brute）>|<flip 0/1>|<pose 0/1>"。
func creep_sprite_key(type_key: String, team: Color, flip_i: int, pose: int) -> String:
	var t: String = team.to_html(false) if type_key == "brute" else ""
	return "m|%s|%s|%d|%d" % [type_key, t, flip_i, pose]


func creep_sprite_cell(type_key: String) -> int:
	var s: float = float(CREEP_RADIUS.get(type_key, 12.0))
	var sz: int = int(ceilf(s * CREEP_ART_HALF * 2.0))
	if sz % 2 == 1:
		sz += 1
	return sz


func creep_flip(dir: Vector2) -> int:
	return 1 if dir.x < -0.15 else 0


func creep_pose(m) -> int:
	var sp: float = float(CREEP_ANIM_SPEED.get(m.type, 8.0))
	return int(floor(_anim * sp / CREEP_POSE_QUANTUM + float(m.id) * 0.37)) & 1


func _request_creep_sprites(type_key: String, team: Color, flip_i: int) -> void:
	if _cache == null or not _cache.is_on():
		return
	if GameData.MONSTERS.get(type_key, {}).is_empty():
		return
	var sz: int = creep_sprite_cell(type_key)
	var sp: float = float(CREEP_ANIM_SPEED.get(type_key, 8.0))
	var team_hex: String = ("#" + team.to_html(false)) if type_key == "brute" else "#ffffff"
	for pose in range(2):
		var key: String = creep_sprite_key(type_key, team, flip_i, pose)
		if _sprite_requested.has(key) or _cache.get_tex(key) != null:
			continue
		_sprite_requested[key] = true
		_cache.request(key, {
			"kind": "creep",
			"type": type_key,
			"team_hex": team_hex,
			"flip": flip_i,
			"t": float(pose) * CREEP_POSE_QUANTUM / sp,
			"half": float(sz) * 0.5,
			"size": Vector2i(sz, sz),
		})


func _draw_creep_sprite(tex: Texture2D, bp: Vector2) -> void:
	var side: float = float(tex.get_width())
	_canvas.draw_texture(tex, Vector2(roundf(bp.x - side * 0.5), roundf(bp.y - side * 0.5)), Color.WHITE)


## 卡牌 icon：kind = "tower" / "monster"。skin_id = 已裝備嘅塔皮膚（只對 tower 有效）。
func draw_icon(canvas: CanvasItem, rect: Rect2, kind: String, type_key: String, level: int = 1, team: Color = Color("#ff5d68"), anim_time: float = 0.0, skin_id: String = "") -> void:
	_canvas = canvas
	_sim = null
	_anim = anim_time
	_base_xform = Transform2D.IDENTITY
	if _font == null:
		_font = _load_font()
	if kind == "tower":
		var def: Dictionary = GameData.TOWERS.get(type_key, {})
		# 塔美術而家喺 _draw_tower_art 入面放大 TILE/48 倍，所以 icon 基准相應縮細。
		# 凸粒積木塔 art 本身只有 40×44（舊塔約 58×72 local），所以用另一組基準放大返。
		var s: float
		var origin_a: Vector2
		if BRICK_TYPES.has(type_key):
			s = minf(rect.size.x / 66.4, rect.size.y / 84.7)
			origin_a = rect.position + rect.size * 0.5 + Vector2(0, 3.0 * s)
		else:
			s = minf(rect.size.x / 87.0, rect.size.y / 111.0)
			origin_a = rect.position + rect.size * 0.5 + Vector2(0, 6.0 * s)
		_base_xform = Transform2D(0.0, Vector2(s, s), 0.0, origin_a)
		_cur_xform = _base_xform
		canvas.draw_set_transform(origin_a, 0.0, Vector2(s, s))
		_draw_tower_art(Vector2.ZERO, type_key, level, -PI * 0.5, 0.0, 1.0, team, false, skin_id)
	else:
		var def2: Dictionary = GameData.MONSTERS.get(type_key, {})
		var col: Color = Color(def2.get("color", "#e8edf7"))
		var k: float = minf(rect.size.x / 36.0, rect.size.y / 36.0)
		var origin_b: Vector2 = rect.position + rect.size * 0.5 + Vector2(0, 5.0 * k)
		_base_xform = Transform2D(0.0, Vector2(k, k), 0.0, origin_b)
		_cur_xform = _base_xform
		canvas.draw_set_transform(origin_b, 0.0, Vector2(k, k))
		_fill_ellipse(Vector2(0, 11.0), 13.0, 4.0, _a(CLAY_SHADOW, 0.4))
		_draw_creep_body(type_key, 12.0, col, team, 7, Vector2(1.0, -0.6), Vector2.ZERO, false)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_base_xform = Transform2D.IDENTITY
	_cur_xform = Transform2D.IDENTITY
	_canvas = null


func minimap_cell_rect(rect: Rect2, index: int) -> Rect2:
	var gap: float = 4.0
	var w: float = (rect.size.x - gap) * 0.5
	var h: float = (rect.size.y - gap) * 0.5
	return Rect2(rect.position.x + float(index % 2) * (w + gap), rect.position.y + float(index / 2) * (h + gap), w, h)


func draw_minimap(canvas: CanvasItem, sim: Simulation, rect: Rect2, active_lane: int, anim_time: float = 0.0, camera_x: float = 0.0, viewer_id: String = "") -> void:
	_canvas = canvas
	_sim = sim
	_anim = anim_time
	_viewer_id = viewer_id
	_base_xform = Transform2D.IDENTITY
	if _font == null:
		_font = _load_font()
	for i in range(4):
		var cr: Rect2 = minimap_cell_rect(rect, i)
		var lane: Simulation.LaneState = sim.state.lanes[i]
		var team: Color = GameData.faction_color(lane.owner)
		var player: Simulation.PlayerState = sim.find_player(lane.owner)
		_fill_rrect(cr, 6.0, _a(COL_OUTLINE, 0.9))
		var inner: Rect2 = cr.grow(-1.4)
		_fill_rrect(inner, 5.0, Color("#fdf4e4"))
		var cw: float = inner.size.x / float(GameData.COLS)
		var ch: float = inner.size.y / float(GameData.ROWS)
		for row in range(GameData.ROWS):
			for col in range(GameData.COLS):
				if lane.blocked[GameData.grid_idx(col, row)] == 1:
					canvas.draw_rect(Rect2(inner.position.x + col * cw, inner.position.y + row * ch, ceilf(cw), ceilf(ch)), _a(CLAY_LAV, 0.7))
		var pts: PackedVector2Array = _path_points(lane)
		if pts.size() >= 2:
			var mp := PackedVector2Array()
			for p in _path_ortho(pts):
				var fx: float = (p.x - GameData.LANE_X) / float(GameData.LANE_W)
				var fy: float = (p.y - GameData.LANE_Y) / float(GameData.LANE_H)
				mp.append(inner.position + Vector2(fx * inner.size.x, fy * inner.size.y))
			canvas.draw_polyline(mp, CLAY_ROUTE, 3.0, true)
		for tw in sim.state.towers:
			if tw.lane != i:
				continue
			var tp := Vector2(inner.position.x + (float(tw.col) + 0.5) * cw, inner.position.y + (float(tw.row) + 0.5) * ch)
			_fill_rrect(Rect2(tp - Vector2(2.0, 2.0), Vector2(4.0, 4.0)), 1.5, Color("#a48cec"))
		for m in sim.state.monsters:
			if not m.alive or m.lane != i:
				continue
			if not sim.is_visible_to(m, viewer_id):
				continue
			var mp2 := Vector2(inner.position.x + m.x * cw, inner.position.y + m.y * ch)
			canvas.draw_circle(mp2, 1.8, Color("#237a52"))
		var bp := Vector2(inner.position.x + (float(GameData.EXIT.x) + 0.5) * cw, inner.position.y + (float(GameData.EXIT.y) + 0.5) * ch)
		_fill_rrect(Rect2(bp - Vector2(3.4, 3.4), Vector2(6.8, 6.8)), 1.6, Color("#ff6b78"))
		var pp := Vector2(inner.position.x + (float(GameData.ENTRY.x) + 0.5) * cw, inner.position.y + (float(GameData.ENTRY.y) + 0.5) * ch)
		canvas.draw_circle(pp, 2.8, CLAY_ORANGE)
		canvas.draw_circle(pp, 1.2, CLAY_CARD)
		if i == active_lane and (float(GameData.LANE_W) > float(GameData.VIEW_W)):
			var fx0: float = clampf(camera_x / float(GameData.LANE_W), 0.0, 1.0)
			var fx1: float = clampf((camera_x + float(GameData.VIEW_W)) / float(GameData.LANE_W), 0.0, 1.0)
			var vf := Rect2(inner.position.x + fx0 * inner.size.x, inner.position.y, maxf(2.0, (fx1 - fx0) * inner.size.x), inner.size.y)
			canvas.draw_rect(vf, Color(1, 1, 1, 0.55), true)
			canvas.draw_rect(vf, _a(COL_OUTLINE, 0.9), false, 1.6)
		if player != null and not player.alive:
			_fill_rrect(inner, 5.0, Color(0.98, 0.95, 0.90, 0.72))
			canvas.draw_line(inner.position + Vector2(8, 6), inner.end - Vector2(8, 6), Color("#e0525f"), 2.4)
			canvas.draw_line(Vector2(inner.end.x - 8, inner.position.y + 6), Vector2(inner.position.x + 8, inner.end.y - 6), Color("#e0525f"), 2.4)
		if i == active_lane:
			_stroke_rrect(cr.grow(0.5), 6.5, COL_OUTLINE, 2.6)
		else:
			_stroke_rrect(cr, 6.0, Color("#e0c39c"), 1.4)
	_canvas = null
	_sim = null
	_viewer_id = ""


# ---------------------------------------------------------------------------
# 座標 / 基本繪圖工具
# ---------------------------------------------------------------------------
func cell_px(col: int, row: int) -> Vector2:
	return Vector2(GameData.LANE_X + (float(col) + 0.5) * GameData.TILE, GameData.LANE_Y + (float(row) + 0.5) * GameData.TILE)


func lane_px(x: float, y: float) -> Vector2:
	return Vector2(GameData.LANE_X + x * GameData.TILE, GameData.LANE_Y + y * GameData.TILE)


func px_to_cell(pos: Vector2) -> Vector2i:
	var col: int = int(floor((pos.x - GameData.LANE_X) / float(GameData.TILE)))
	var row: int = int(floor((pos.y - GameData.LANE_Y) / float(GameData.TILE)))
	if col < 0 or col >= GameData.COLS or row < 0 or row >= GameData.ROWS:
		return Vector2i(-1, -1)
	return Vector2i(col, row)


func _load_font() -> Font:
	if ResourceLoader.exists("res://assets/fonts/NotoSansTC.ttf"):
		var res = load("res://assets/fonts/NotoSansTC.ttf")
		if res is Font:
			return res
	return ThemeDB.fallback_font


func _sprite_tex(file_name: String) -> Texture2D:
	if _tex_cache.has(file_name):
		return _tex_cache[file_name]
	var path: String = SPRITE_DIR + file_name
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		var res = load(path)
		if res is Texture2D:
			tex = res
	_tex_cache[file_name] = tex
	return tex


func _a(col: Color, alpha: float) -> Color:
	return Color(col.r, col.g, col.b, alpha)


func _line(a: Vector2, b: Vector2, col: Color, w: float = 2.0) -> void:
	_canvas.draw_line(a, b, col, w, true)


func _poly(pts: PackedVector2Array, col: Color) -> void:
	if pts.size() >= 3:
		_canvas.draw_colored_polygon(pts, col)


func _outline(pts: PackedVector2Array, col: Color, w: float = 2.0, closed: bool = true) -> void:
	if pts.size() < 2:
		return
	if closed:
		var arr: PackedVector2Array = pts.duplicate()
		arr.append(pts[0])
		_canvas.draw_polyline(arr, col, w, true)
	else:
		_canvas.draw_polyline(pts, col, w, true)


func _grad_poly(pts: PackedVector2Array, c1: Color, c2: Color, y1: float, y2: float) -> void:
	if pts.size() < 3:
		return
	var span: float = maxf(1.0, y2 - y1)
	var cols := PackedColorArray()
	for p in pts:
		cols.append(c1.lerp(c2, clampf((p.y - y1) / span, 0.0, 1.0)))
	_canvas.draw_polygon(pts, cols)


func _grad_rect(r: Rect2, c1: Color, c2: Color) -> void:
	var pts := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	_grad_poly(pts, c1, c2, r.position.y, r.end.y)


func _ellipse_pts(center: Vector2, rx: float, ry: float, n: int = 18) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(n):
		var ang: float = TAU * float(i) / float(n)
		pts.append(center + Vector2(cos(ang) * rx, sin(ang) * ry))
	return pts


func _fill_ellipse(center: Vector2, rx: float, ry: float, col: Color, n: int = 18) -> void:
	_canvas.draw_colored_polygon(_ellipse_pts(center, rx, ry, n), col)


func _ring(center: Vector2, radius: float, col: Color, w: float = 2.0, segs: int = 28) -> void:
	if radius <= 0.5:
		return
	_canvas.draw_arc(center, radius, 0.0, TAU, segs, col, w, true)


func _draw_dashed_ring(center: Vector2, radius: float, col: Color, segs: int = 28, width: float = 2.0) -> void:
	if radius <= 0.5:
		return
	for i in range(segs):
		if i % 2 == 1:
			continue
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float(i + 1) / float(segs)
		_canvas.draw_arc(center, radius, a0, a1, 6, col, width, true)


func _chamfer_pts(r: Rect2, cut: float) -> PackedVector2Array:
	var x0: float = r.position.x
	var y0: float = r.position.y
	var x1: float = r.end.x
	var y1: float = r.end.y
	return PackedVector2Array([
		Vector2(x0 + cut, y0), Vector2(x1 - cut, y0), Vector2(x1, y0 + cut), Vector2(x1, y1 - cut),
		Vector2(x1 - cut, y1), Vector2(x0 + cut, y1), Vector2(x0, y1 - cut), Vector2(x0, y0 + cut),
	])


func _rrect_pts(r: Rect2, rad: float, seg: int = 4) -> PackedVector2Array:
	var rr: float = minf(rad, minf(r.size.x, r.size.y) * 0.5)
	var pts := PackedVector2Array()
	var corners := [
		[Vector2(r.end.x - rr, r.position.y + rr), -PI * 0.5],
		[Vector2(r.end.x - rr, r.end.y - rr), 0.0],
		[Vector2(r.position.x + rr, r.end.y - rr), PI * 0.5],
		[Vector2(r.position.x + rr, r.position.y + rr), PI],
	]
	for c in corners:
		var ctr: Vector2 = c[0]
		var a0: float = c[1]
		for i in range(seg + 1):
			var a: float = a0 + (PI * 0.5) * float(i) / float(seg)
			pts.append(ctr + Vector2(cos(a), sin(a)) * rr)
	return pts


func _fill_rrect(r: Rect2, rad: float, col: Color) -> void:
	_poly(_rrect_pts(r, rad), col)


func _stroke_rrect(r: Rect2, rad: float, col: Color, w: float = 2.0) -> void:
	_outline(_rrect_pts(r, rad), col, w)


func _grad_rrect(r: Rect2, rad: float, c1: Color, c2: Color) -> void:
	_grad_poly(_rrect_pts(r, rad), c1, c2, r.position.y, r.end.y)


func _grad_rect_h(r: Rect2, c1: Color, c2: Color) -> void:
	var pts := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	var cols := PackedColorArray([c1, c2, c2, c1])
	_canvas.draw_polygon(pts, cols)


func _sparkle(pos: Vector2, size: float, col: Color) -> void:
	# 四角星閃：外 radius=size，內 radius=size*0.36。
	var pts := PackedVector2Array()
	for i in range(8):
		var ang: float = TAU * float(i) / 8.0 - PI * 0.5
		var rr: float = size if i % 2 == 0 else size * 0.36
		pts.append(pos + Vector2(cos(ang), sin(ang)) * rr)
	_poly(pts, col)


func _diamond(pos: Vector2, radius: float, col: Color, outline: Color = COL_OUTLINE) -> void:
	var pts := PackedVector2Array([
		pos + Vector2(0, -radius), pos + Vector2(radius, 0),
		pos + Vector2(0, radius), pos + Vector2(-radius, 0),
	])
	_canvas.draw_colored_polygon(pts, col)
	if outline.a > 0.01:
		_outline(pts, outline, maxf(1.0, radius * 0.28))


func _corner_brackets(r: Rect2, col: Color, w: float = 2.4, arm: float = 8.0) -> void:
	var x0: float = r.position.x
	var y0: float = r.position.y
	var x1: float = r.end.x
	var y1: float = r.end.y
	_line(Vector2(x0, y0), Vector2(x0 + arm, y0), col, w)
	_line(Vector2(x0, y0), Vector2(x0, y0 + arm), col, w)
	_line(Vector2(x1, y0), Vector2(x1 - arm, y0), col, w)
	_line(Vector2(x1, y0), Vector2(x1, y0 + arm), col, w)
	_line(Vector2(x0, y1), Vector2(x0 + arm, y1), col, w)
	_line(Vector2(x0, y1), Vector2(x0, y1 - arm), col, w)
	_line(Vector2(x1, y1), Vector2(x1 - arm, y1), col, w)
	_line(Vector2(x1, y1), Vector2(x1, y1 - arm), col, w)


func _hash(x: int, y: int = 0) -> float:
	var h: int = (x * 374761393 + y * 668265263 + 1442695041) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	h = h ^ (h >> 16)
	return float(h & 0xffff) / 65535.0


func _text_center(txt: String, pos: Vector2, size: int, col: Color) -> void:
	if _font == null or txt == "":
		return
	var ts: Vector2 = _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	_canvas.draw_string(_font, Vector2(pos.x - ts.x * 0.5, pos.y + ts.y * 0.35), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _hp_color(ratio: float) -> Color:
	if ratio < 0.3:
		return Color("#ff6b78")
	if ratio < 0.6:
		return Color("#ffd166")
	return Color("#7ee787")


# ---------------------------------------------------------------------------
# 場地：背景 / 地板 / 熱圖 / 格線 / 路線
# ---------------------------------------------------------------------------
func _draw_backdrop(lane_i: int, team: Color) -> void:
	var r := Rect2(GameData.LANE_X, GameData.LANE_Y, GameData.LANE_W, GameData.LANE_H)
	_grad_rect(r, Color("#f3e0c2"), Color("#e9d0ad"))
	# 左上暖白光束（斜向，柔和）
	_poly(PackedVector2Array([Vector2(0, 44), Vector2(430, 44), Vector2(170, 764), Vector2(0, 764)]), Color(1, 1, 1, 0.12))
	_poly(PackedVector2Array([Vector2(520, 44), Vector2(760, 44), Vector2(480, 764), Vector2(250, 764)]), Color(1, 1, 1, 0.07))
	_fill_ellipse(Vector2(260, 150), 240, 240, _a(CLAY_CREAM, 0.28), 36)
	# 柔和散景圓點
	for i in range(10):
		var bx: float = _hash(i, lane_i * 31 + 11) * float(GameData.LANE_W)
		var by: float = GameData.LANE_Y + 30.0 + _hash(i, lane_i * 31 + 13) * (float(GameData.LANE_H) - 60.0)
		var br: float = 7.0 + _hash(i, lane_i + 5) * 4.0
		_fill_ellipse(Vector2(bx, by), br, br, Color(1, 1, 1, 0.34), 14)
	# 四邊暖色 vignette（代替黑暗）
	var vg := Color(0.29, 0.23, 0.32)
	_grad_rect(Rect2(0, 44, GameData.LANE_W, 90), _a(vg, 0.22), _a(vg, 0.0))
	_grad_rect(Rect2(0, 674, GameData.LANE_W, 90), _a(vg, 0.0), _a(vg, 0.22))
	_grad_rect_h(Rect2(0, 44, 120, GameData.LANE_H), _a(vg, 0.22), _a(vg, 0.0))
	_grad_rect_h(Rect2(GameData.LANE_W - 120, 44, 120, GameData.LANE_H), _a(vg, 0.0), _a(vg, 0.22))


func _draw_tiles(lane: Simulation.LaneState, team: Color) -> void:
	# 忌廉色枱面 + grout 底
	_canvas.draw_rect(Rect2(GameData.LANE_X, GameData.LANE_Y, GameData.LANE_W, GameData.LANE_H), CLAY_GROUT)
	for col in range(GameData.COLS):
		_canvas.draw_rect(Rect2(GameData.LANE_X + col * GameData.TILE - 1.0, GameData.LANE_Y, 2.0, GameData.LANE_H), _a(Color("#d9b98f"), 0.55))
	for row in range(GameData.ROWS):
		_canvas.draw_rect(Rect2(GameData.LANE_X, GameData.LANE_Y + row * GameData.TILE - 1.0, GameData.LANE_W, 2.0), _a(Color("#d9b98f"), 0.55))
	for row in range(GameData.ROWS):
		for col in range(GameData.COLS):
			var r := Rect2(GameData.LANE_X + col * GameData.TILE, GameData.LANE_Y + row * GameData.TILE, GameData.TILE, GameData.TILE)
			var inner: Rect2 = r.grow(-2.0)
			if GameData.is_no_build(col, row):
				_fill_rrect(inner, 14.0, Color("#ead5b4"))
				_fill_rrect(Rect2(inner.position.x + 3.0, inner.position.y + 3.0, inner.size.x - 6.0, inner.size.y - 6.0), 12.0, Color("#f2dfc0"))
				var h: float = _hash(col * 7 + 1, row * 13 + 2)
				var rc: Vector2 = r.get_center() + Vector2((h - 0.5) * 8.0, (h * 0.6 - 0.3) * 6.0)
				_fill_ellipse(rc + Vector2(0, 19.0), 26.0, 7.0, _a(CLAY_SHADOW, 0.4))
				var rock := _ellipse_pts(rc, 25.0 + h * 3.0, 19.0 + h * 2.0, 18)
				_grad_poly(rock, Color("#e0d0f4"), Color("#a892c8"), rc.y - 21.0, rc.y + 21.0)
				_outline(rock, COL_OUTLINE, 3.0)
				_fill_ellipse(rc + Vector2(-9.0, -8.0), 8.0, 4.3, Color(1, 1, 1, 0.55))
				_fill_ellipse(rc + Vector2(8.0, 3.0), 3.0, 2.4, _a(Color("#8a74ae"), 0.7))
				_fill_ellipse(rc + Vector2(-4.0, 8.0), 2.2, 1.8, _a(Color("#8a74ae"), 0.6))
			else:
				var tc: Color = CLAY_BOARD_LIGHT if (col + row) % 2 == 0 else CLAY_BOARD_DARK
				_fill_rrect(inner, 14.0, tc)
				# 頂邊柔和高光 + 底邊壓邊
				_line(Vector2(inner.position.x + 16.0, inner.position.y + 3.0), Vector2(inner.end.x - 16.0, inner.position.y + 3.0), Color(1, 1, 1, 0.5), 2.0)
				_line(Vector2(inner.position.x + 16.0, inner.end.y - 2.0), Vector2(inner.end.x - 16.0, inner.end.y - 2.0), _a(Color("#e6c9a6"), 0.5), 2.0)
				# 格磚壓痕小圓點 + 偶爾四角星閃
				var dh: float = _hash(col * 13 + 5, row * 7 + 3)
				if dh > 0.35:
					var dots: int = 1 + int(dh * 3.0) % 2
					for k in range(dots):
						var dx: float = inner.position.x + 16.0 + _hash(col * 5 + k, row * 3 + k + 1) * (inner.size.x - 32.0)
						var dy: float = inner.position.y + 16.0 + _hash(col * 11 + k + 2, row * 17 + k) * (inner.size.y - 32.0)
						_fill_ellipse(Vector2(dx, dy), 2.6, 2.6, _a(CLAY_GROUT, 0.55), 10)
				if _hash(col + 7, row * 19 + 4) > 0.68:
					var sx: float = inner.position.x + 14.0 + _hash(col + 3, row + 9) * (inner.size.x - 28.0)
					var sy: float = inner.position.y + 14.0 + _hash(col + 9, row + 3) * (inner.size.y - 28.0)
					_sparkle(Vector2(sx, sy), 4.5, _a(CLAY_CARD, 0.9))


func _draw_grid() -> void:
	for col in range(GameData.COLS + 1):
		var x: float = float(GameData.LANE_X + col * GameData.TILE)
		_line(Vector2(x, float(GameData.LANE_Y)), Vector2(x, float(GameData.LANE_Y + GameData.LANE_H)), _a(COL_OUTLINE, 0.16), 1.0)
	for row in range(GameData.ROWS + 1):
		var y: float = float(GameData.LANE_Y + row * GameData.TILE)
		_line(Vector2(float(GameData.LANE_X), y), Vector2(float(GameData.LANE_X + GameData.LANE_W), y), _a(COL_OUTLINE, 0.16), 1.0)


func _draw_heat(lane: Simulation.LaneState) -> void:
	var entry_i: int = GameData.grid_idx(GameData.ENTRY.x, GameData.ENTRY.y)
	var max_d: int = lane.dist[entry_i]
	var exit_c := Color("#3fa9e0")
	var mid_c := Color("#ffd166")
	var entry_c := Color("#ff7d87")
	for row in range(GameData.ROWS):
		for col in range(GameData.COLS):
			var idx: int = GameData.grid_idx(col, row)
			var r := Rect2(GameData.LANE_X + col * GameData.TILE + 2.0, GameData.LANE_Y + row * GameData.TILE + 2.0, GameData.TILE - 4.0, GameData.TILE - 4.0)
			if lane.blocked[idx] == 1:
				_fill_rrect(r, 13.0, _a(CLAY_WARN, 0.45))
			elif lane.dist[idx] >= GameData.INF or max_d >= GameData.INF:
				_fill_rrect(r, 13.0, _a(Color("#8a7484"), 0.45))
			else:
				var t: float = clampf(float(lane.dist[idx]) / float(max_d), 0.0, 1.0)
				var col_c: Color = exit_c.lerp(mid_c, clampf(t * 2.0, 0.0, 1.0)).lerp(entry_c, clampf((t - 0.5) * 2.0, 0.0, 1.0))
				_fill_rrect(r, 13.0, _a(col_c, 0.52))
	var label := "路徑長度：%d 格" % max_d if max_d < GameData.INF else "路徑：封死"
	var lx: float = float(GameData.LANE_X + 12)
	var ly: float = float(GameData.LANE_Y + 10)
	var lr := Rect2(lx, ly, 172.0, 28.0)
	_fill_rrect(lr, 14.0, CLAY_CARD)
	_stroke_rrect(lr, 14.0, COL_OUTLINE, 2.2)
	_text_center(label, Vector2(lx + 86.0, ly + 5.0), 14, COL_OUTLINE)


func _path_points(lane: Simulation.LaneState) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var c := Vector2i(GameData.ENTRY.x, GameData.ENTRY.y)
	var d0: int = lane.dist[GameData.grid_idx(c.x, c.y)]
	if d0 >= GameData.INF:
		return pts
	pts.append(cell_px(c.x, c.y))
	var steps: int = 0
	while c != Vector2i(GameData.EXIT.x, GameData.EXIT.y) and steps < 400:
		steps += 1
		var best := Vector2i(-1, -1)
		var best_d: int = lane.dist[GameData.grid_idx(c.x, c.y)]
		for dd in GameData.DIRS:
			var nc: int = c.x + dd.x
			var nr: int = c.y + dd.y
			if not GameData.in_bounds(nc, nr):
				continue
			var nd: int = lane.dist[GameData.grid_idx(nc, nr)]
			if nd < best_d:
				best_d = nd
				best = Vector2i(nc, nr)
		if best.x < 0:
			break
		c = best
		pts.append(cell_px(c.x, c.y))
	return pts


func _path_ortho(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	if pts.size() == 0:
		return out
	out.append(pts[0])
	for i in range(1, pts.size()):
		var b: Vector2 = pts[i]
		var last: Vector2 = out[out.size() - 1]
		if absf(last.x - b.x) > 1.0 and absf(last.y - b.y) > 1.0:
			# 對角步：拆成直角（先橫後直，或者延續上一段方向）
			if out.size() >= 2 and absf(out[out.size() - 2].y - last.y) < 1.0:
				out.append(Vector2(b.x, last.y))
			else:
				out.append(Vector2(last.x, b.y))
		out.append(b)
	return out


func _stroke_path(pts: PackedVector2Array, col: Color, w: float) -> void:
	for i in range(pts.size() - 1):
		_line(pts[i], pts[i + 1], col, w)
	var rad: float = w * 0.5
	for p in pts:
		_fill_ellipse(p, rad, rad, col, 14)


func _path_sample(pts: PackedVector2Array, dist: float) -> Array:
	var total: float = 0.0
	for i in range(pts.size() - 1):
		total += pts[i].distance_to(pts[i + 1])
	if total <= 0.001:
		return [pts[0], Vector2(1, 0), total]
	var d: float = fposmod(dist, total)
	var acc: float = 0.0
	for i in range(pts.size() - 1):
		var seg: float = pts[i].distance_to(pts[i + 1])
		if acc + seg >= d and seg > 0.001:
			var f: float = (d - acc) / seg
			return [pts[i].lerp(pts[i + 1], f), (pts[i + 1] - pts[i]).normalized(), total]
		acc += seg
	return [pts[pts.size() - 1], Vector2(1, 0), total]


func _draw_flow(lane: Simulation.LaneState, team: Color, with_dots: bool = true) -> void:
	var raw: PackedVector2Array = _path_points(lane)
	if raw.size() < 2:
		var msg := "入口被塞住：怪物暫時行唔到"
		var mr := Rect2(GameData.LANE_X + GameData.LANE_W * 0.5 - 170.0, GameData.LANE_Y + 10.0, 340.0, 30.0)
		_fill_rrect(mr, 15.0, CLAY_CARD)
		_stroke_rrect(mr, 15.0, CLAY_WARN, 2.2)
		_text_center(msg, Vector2(mr.position.x + 170.0, mr.position.y + 6.0), 14, CLAY_WARN)
		return
	var pts: PackedVector2Array = _path_ortho(raw)
	# 4 層柔和黏土路：影 / 路底 / 中線 / 粉紅芯
	var shadow := PackedVector2Array()
	for p in pts:
		shadow.append(p + Vector2(0, 5.0))
	_stroke_path(shadow, _a(CLAY_SHADOW, 0.4), 26.0)
	_stroke_path(pts, CLAY_ROAD, 24.0)
	_stroke_path(pts, CLAY_ROAD_MID, 14.0)
	_stroke_path(pts, CLAY_ROUTE, 6.0)
	# 沿路箭嘴（粉紅填色 + 奶白描邊）
	var total: float = 0.0
	for i in range(pts.size() - 1):
		total += pts[i].distance_to(pts[i + 1])
	if total > 40.0:
		var step: float = 190.0
		var off: float = fmod(90.0, step)
		var cnt: int = int(total / step) + 1
		for k in range(cnt):
			var sample: Array = _path_sample(pts, off + float(k) * step)
			var pos: Vector2 = sample[0]
			var d: Vector2 = sample[1]
			var nrm := Vector2(-d.y, d.x)
			var tip: Vector2 = pos + d * 7.0
			var base: Vector2 = pos - d * 5.0
			var tri := PackedVector2Array([tip, base + nrm * 6.0, base - nrm * 6.0])
			_poly(tri, CLAY_ROUTE)
			_outline(tri, CLAY_CARD, 2.4)
		if with_dots:
			_draw_flow_dots_from(pts, total)


## 3 個白心粉圈圓點沿路流動（動態部分；快取模式每 frame 另外畫）。
func _draw_flow_dots(lane: Simulation.LaneState) -> void:
	var raw: PackedVector2Array = _path_points(lane)
	if raw.size() < 2:
		return
	var pts: PackedVector2Array = _path_ortho(raw)
	var total: float = 0.0
	for i in range(pts.size() - 1):
		total += pts[i].distance_to(pts[i + 1])
	if total > 40.0:
		_draw_flow_dots_from(pts, total)


func _draw_flow_dots_from(pts: PackedVector2Array, total: float) -> void:
	for k in range(3):
		var sample2: Array = _path_sample(pts, _anim * 60.0 + float(k) * total / 3.0)
		var dp: Vector2 = sample2[0]
		_fill_ellipse(dp, 7.0, 7.0, CLAY_CARD, 16)
		_ring(dp, 7.0, CLAY_ROUTE, 4.0, 18)


# ---------------------------------------------------------------------------
# 基地 / 入口傳送門
# ---------------------------------------------------------------------------
func _draw_flag(base: Vector2, height: float, col: Color, phase: float, width: float) -> void:
	_line(base, base + Vector2(0, -height), _a(COL_OUTLINE, col.a), 3.0)
	var wave: float = sin(_anim * 4.0 + phase) * 2.0
	var top: Vector2 = base + Vector2(0, -height)
	var fh: float = maxf(6.0, height * 0.44)
	var pts := PackedVector2Array([
		top + Vector2(1, 1), top + Vector2(width, 4 + wave),
		top + Vector2(width - 2, fh + wave), top + Vector2(1, fh),
	])
	_canvas.draw_colored_polygon(pts, col)
	_outline(pts, _a(COL_OUTLINE, 0.95 * col.a), 2.0)


func _draw_base(lane_i: int) -> void:
	_draw_base_static(lane_i)
	_draw_base_live(lane_i)


func _base_anchor() -> Vector2:
	return Vector2(float(GameData.LANE_X) + (float(GameData.EXIT.x) + 0.3) * float(GameData.TILE), float(GameData.LANE_Y) + (float(GameData.EXIT.y) + 0.5) * float(GameData.TILE))


## 主堡靜態部分（可烘入場地 texture）。
func _draw_base_static(lane_i: int) -> void:
	var owner_id: String = _sim.state.lanes[lane_i].owner
	var team: Color = GameData.faction_color(owner_id)
	var sc: float = float(GameData.TILE) / 48.0
	_push_xform(Transform2D(0.0, Vector2(sc, sc), 0.0, _base_anchor()))
	var p := Vector2.ZERO
	# 地面陰影 + 奶油石台
	_fill_ellipse(p + Vector2(0, 22), 62.0, 20.0, _a(CLAY_SHADOW, 0.4))
	_grad_rrect(Rect2(p.x - 52, p.y + 6, 104, 30), 15.0, Color("#f6e5ca"), Color("#d9bd98"))
	_stroke_rrect(Rect2(p.x - 52, p.y + 6, 104, 30), 15.0, COL_OUTLINE, 3.0)
	# 主堡（奶油色積木城堡）
	var keep_r := Rect2(p.x - 34, p.y - 26, 68, 44)
	_grad_rrect(keep_r, 10.0, Color("#fffaf0"), Color("#ffe9c9"))
	_stroke_rrect(keep_r, 10.0, COL_OUTLINE, 3.0)
	_line(Vector2(p.x - 26, p.y - 23), Vector2(p.x - 4, p.y - 23), Color(1, 1, 1, 0.6), 2.0)
	# 積木磚縫
	_line(Vector2(p.x - 30, p.y - 11), Vector2(p.x + 30, p.y - 11), _a(CLAY_GROUT, 0.85), 1.6)
	_line(Vector2(p.x - 30, p.y + 1), Vector2(p.x + 30, p.y + 1), _a(CLAY_GROUT, 0.85), 1.6)
	for i in range(3):
		var jx: float = p.x - 18.0 + float(i) * 18.0
		_line(Vector2(jx, p.y - 11), Vector2(jx, p.y + 18), _a(CLAY_GROUT, 0.7), 1.4)
	# 圓拱城門
	_fill_rrect(Rect2(p.x - 14, p.y - 8, 28, 26), 10.0, CLAY_DARK)
	_fill_ellipse(Vector2(p.x, p.y - 8), 14.0, 10.0, CLAY_DARK)
	_fill_rrect(Rect2(p.x - 10, p.y - 5, 20, 20), 7.0, CLAY_DARK2)
	_fill_ellipse(Vector2(p.x, p.y - 5), 10.0, 7.0, CLAY_DARK2)
	# 門上陣營圓徽
	_fill_ellipse(Vector2(p.x, p.y - 19), 8.0, 8.0, team)
	_ring(Vector2(p.x, p.y - 19), 8.0, COL_OUTLINE, 2.0)
	_fill_ellipse(Vector2(p.x - 2.4, p.y - 21.4), 2.0, 1.6, Color(1, 1, 1, 0.75))
	# 珊瑚色城垛
	for i in range(4):
		var bx: float = p.x - 33.0 + float(i) * 19.0
		_grad_rrect(Rect2(bx, p.y - 35, 12, 11), 4.0, Color("#ffb0b6"), Color("#ff8a94"))
		_stroke_rrect(Rect2(bx, p.y - 35, 12, 11), 4.0, COL_OUTLINE, 2.0)
	_pop_xform()


## 主堡動態部分：旗（飄動）+ 生命藥丸（每 frame 變）。
func _draw_base_live(lane_i: int) -> void:
	var owner_id: String = _sim.state.lanes[lane_i].owner
	var player: Simulation.PlayerState = _sim.find_player(owner_id)
	var team: Color = GameData.faction_color(owner_id)
	var sc: float = float(GameData.TILE) / 48.0
	_push_xform(Transform2D(0.0, Vector2(sc, sc), 0.0, _base_anchor()))
	var p := Vector2.ZERO
	_draw_flag(Vector2(p.x + 24, p.y - 35), 30.0, team, float(lane_i), 16.0)
	# 生命條（圓角藥丸）
	var hp: float = float(player.hp) if player != null else 0.0
	var ratio: float = clampf(hp / float(GameData.START_HP), 0.0, 1.0)
	var bw: float = 86.0
	var bx0: float = p.x - bw * 0.5
	var by: float = p.y - 58.0
	_fill_rrect(Rect2(bx0 - 2, by - 2, bw + 4, 12), 6.0, COL_OUTLINE)
	if ratio > 0.01:
		_fill_rrect(Rect2(bx0, by, maxf(6.0, bw * ratio), 8), 4.0, _hp_color(ratio))
	_text_center("%d / %d" % [int(ceilf(hp)), int(GameData.START_HP)], Vector2(p.x, by + 3.0), 11, CLAY_CARD)
	_pop_xform()


func _draw_portal(lane_i: int) -> void:
	var src_faction: Dictionary = GameData.FACTIONS[(lane_i + 3) % 4]
	var team: Color = Color(src_faction["color"])
	var p := Vector2(float(GameData.LANE_X) + (float(GameData.ENTRY.x) + 0.9) * float(GameData.TILE), float(GameData.LANE_Y) + (float(GameData.ENTRY.y) + 0.5) * float(GameData.TILE))
	var sc: float = float(GameData.TILE) / 48.0
	_push_xform(Transform2D(0.0, Vector2(sc, sc), 0.0, p))
	p = Vector2.ZERO
	var pulse: float = 0.5 + 0.5 * sin(_anim * 2.4 + float(lane_i))
	# 地面影 + 奶油平台
	_fill_ellipse(p + Vector2(0, 23), 46.0, 16.0, _a(CLAY_SHADOW, 0.4))
	_grad_rrect(Rect2(p.x - 38, p.y + 5, 76, 28), 15.0, Color("#f6e5ca"), Color("#d9bd98"))
	_stroke_rrect(Rect2(p.x - 38, p.y + 5, 76, 28), 15.0, COL_OUTLINE, 3.0)
	# 兩支棉花糖柱 + 橙色柱帽
	for i in range(2):
		var px: float = p.x + (-30.0 if i == 0 else 30.0)
		_grad_rrect(Rect2(px - 7, p.y - 24, 14, 38), 7.0, Color("#fff3da"), Color("#ffe2bd"))
		_stroke_rrect(Rect2(px - 7, p.y - 24, 14, 38), 7.0, COL_OUTLINE, 2.6)
		var cap := _ellipse_pts(Vector2(px, p.y - 24), 12.0, 8.0, 18)
		_grad_poly(cap, Color("#ffd09a"), Color("#ffa94f"), p.y - 32, p.y - 16)
		_outline(cap, COL_OUTLINE, 2.6)
		_fill_ellipse(Vector2(px - 4.0, p.y - 28.0), 3.6, 2.2, Color(1, 1, 1, 0.7), 12)
	# 光暈
	var c := Vector2(p.x, p.y - 14.0)
	_fill_ellipse(c, 33.0 + pulse * 3.0, 39.0 + pulse * 3.0, _a(Color("#ffd9a6"), 0.55), 26)
	# 紫色漩渦
	_fill_ellipse(c, 27.0, 33.0, CLAY_DARK, 26)
	_outline(_ellipse_pts(c, 27.0, 33.0, 26), COL_OUTLINE, 3.0)
	_fill_ellipse(c, 19.5, 24.5, CLAY_DARK2, 22)
	# 橙／奶白螺旋（慢轉）
	for i in range(2):
		var r0: float = 10.5 + float(i) * 6.5
		var a0: float = _anim * (1.4 + float(i) * 0.45) * (1.0 if i % 2 == 0 else -1.0)
		var acol: Color = Color("#ffb866") if i == 0 else Color("#ffe9c4")
		for k in range(2):
			var s0: float = a0 + float(k) * PI
			_canvas.draw_arc(c, r0, s0, s0 + 1.45, 12, acol, 5.0, true)
	# 中心
	_fill_ellipse(c, 8.0, 10.0, Color("#ffe9c4"), 18)
	# 波點
	var dot_off := [
		[Vector2(-22, -20), 4.6, Color("#ffb866")],
		[Vector2(22, 21), 4.6, Color("#ffb866")],
		[Vector2(22, -22), 3.6, Color("#fff1d6")],
		[Vector2(-20, 24), 3.6, Color("#fff1d6")],
	]
	for i in range(dot_off.size()):
		var d0: Vector2 = dot_off[i][0]
		var rr: float = d0.length()
		var ang: float = d0.angle() + _anim * 0.5 + float(lane_i) * 0.4
		var fp: Vector2 = c + Vector2(cos(ang), sin(ang)) * rr
		var dcol: Color = dot_off[i][2]
		_fill_ellipse(fp, dot_off[i][1], dot_off[i][1], dcol, 14)
		if i < 2:
			_ring(fp, dot_off[i][1], COL_OUTLINE, 2.0, 14)
	_pop_xform()


# ---------------------------------------------------------------------------
# 互動提示：hover / 起塔預覽 / 選中射程
# ---------------------------------------------------------------------------
func _draw_hover_hint(lane_i: int, st: Dictionary) -> void:
	if _sim == null:
		return
	var hc: Vector3i = st.get("hover_cell", Vector3i(-1, -1, -1))
	if hc.x != lane_i or hc.y < 0:
		return
	var my_lane: int = int(st.get("my_lane", -1))
	if lane_i != my_lane:
		return
	var c := cell_px(hc.y, hc.z)
	var reading_tower: bool = int(st.get("selected_tower_id", -1)) >= 0
	if reading_tower:
		return
	if str(st.get("selected_build", "")) != "":
		return
	_stroke_rrect(Rect2(c.x - 31, c.y - 31, 62, 62), 12.0, _a(COL_OUTLINE, 0.5), 2.2)


func _preview_path_len(lane: Simulation.LaneState, bc: int, br: int) -> int:
	var dist := PackedInt32Array()
	dist.resize(GameData.CELL_COUNT)
	dist.fill(GameData.INF)
	var exit_i: int = GameData.grid_idx(GameData.EXIT.x, GameData.EXIT.y)
	dist[exit_i] = 0
	var queue: Array[int] = [exit_i]
	var head: int = 0
	while head < queue.size():
		var cur: int = queue[head]
		head += 1
		var cc: int = cur % GameData.COLS
		var cr: int = cur / GameData.COLS
		var nd: int = dist[cur] + 1
		for dd in GameData.DIRS:
			var nc: int = cc + dd.x
			var nr: int = cr + dd.y
			if not GameData.in_bounds(nc, nr):
				continue
			if nc == bc and nr == br:
				continue
			var ni: int = GameData.grid_idx(nc, nr)
			if lane.blocked[ni] == 1 or dist[ni] != GameData.INF:
				continue
			dist[ni] = nd
			queue.append(ni)
	return dist[GameData.grid_idx(GameData.ENTRY.x, GameData.ENTRY.y)]


func _draw_build_preview(lane_i: int, st: Dictionary) -> void:
	if _sim == null:
		return
	var btype: String = str(st.get("selected_build", ""))
	if btype == "":
		return
	var my_lane: int = int(st.get("my_lane", -1))
	if my_lane != lane_i:
		return
	var hc: Vector3i = st.get("hover_cell", Vector3i(-1, -1, -1))
	if hc.x != lane_i or hc.y < 0:
		return
	var lane: Simulation.LaneState = _sim.state.lanes[lane_i]
	var res: Dictionary = _sim.can_place(lane, lane.owner, hc.y, hc.z)
	var c := cell_px(hc.y, hc.z)
	var cell_r := Rect2(c.x - 35, c.y - 35, 70, 70)
	var def: Dictionary = GameData.TOWERS.get(btype, {})
	var col: Color = Color(def.get("color", "#e8edf7"))
	if bool(res.get("ok", false)):
		_fill_rrect(cell_r.grow(-2), 12.0, _a(CLAY_GOOD, 0.14))
		_stroke_rrect(cell_r.grow(-2), 12.0, Color("#3fbf7f"), 3.0)
		_fill_ellipse(Vector2(c.x, c.y + 20), 26.0, 10.0, _a(CLAY_SHADOW, 0.35))
		_draw_tower_art(c, btype, 1, -PI * 0.5, 0.0, 0.62, GameData.faction_color(lane.owner), true)
		var rng_cells: float = GameData.tower_range_of(btype, 1)
		if rng_cells > 0.0:
			var rr: float = rng_cells * float(GameData.TILE)
			_fill_ellipse(c, rr, rr, _a(col, 0.10), 36)
			_ring(c, rr, _a(col, 0.65), 2.2)
		var old_len: int = lane.dist[GameData.grid_idx(GameData.ENTRY.x, GameData.ENTRY.y)]
		var new_len: int = _preview_path_len(lane, hc.y, hc.z)
		if old_len < GameData.INF and new_len < GameData.INF and new_len != old_len:
			var delta: int = new_len - old_len
			var txt: String = ("路徑 +%d 格" % delta) if delta > 0 else ("路徑 %d 格" % delta)
			var tc: Color = Color("#2f9e6a") if delta > 0 else Color("#d98a2b")
			for o in [Vector2(-1.2, 0), Vector2(1.2, 0), Vector2(0, -1.2), Vector2(0, 1.2)]:
				_text_center(txt, Vector2(c.x, c.y - 50.0) + o, 14, CLAY_CARD)
			_text_center(txt, Vector2(c.x, c.y - 50.0), 14, tc)
	else:
		_stroke_rrect(cell_r.grow(-2), 12.0, CLAY_WARN, 3.0)
		_fill_rrect(cell_r.grow(-4), 10.0, _a(CLAY_WARN, 0.22))
		var msg: String = GameData.action_message(str(res.get("reason", "")))
		if msg != "":
			var w: float = float(52 + msg.length() * 14)
			w = clampf(w, 110.0, 240.0)
			var bx: float = clampf(c.x - w * 0.5, float(GameData.LANE_X) + 6.0, float(GameData.LANE_X + GameData.LANE_W) - w - 6.0)
			var by: float = clampf(c.y - 46.0, float(GameData.LANE_Y) + 6.0, float(GameData.LANE_Y + GameData.LANE_H) - 30.0)
			_fill_rrect(Rect2(bx, by, w, 26.0), 13.0, CLAY_CARD)
			_stroke_rrect(Rect2(bx, by, w, 26.0), 13.0, CLAY_WARN, 2.2)
			_text_center(msg, Vector2(bx + w * 0.5, by + 5.0), 13, CLAY_WARN)


func _find_tower_by_id(tid: int):
	for tw in _sim.state.towers:
		if tw.id == tid:
			return tw
	return null


func _draw_selected_range(lane_i: int, st: Dictionary) -> void:
	if _sim == null:
		return
	var tid: int = int(st.get("selected_tower_id", -1))
	if tid < 0:
		return
	var tw = _find_tower_by_id(tid)
	if tw == null or tw.lane != lane_i:
		return
	var def: Dictionary = GameData.TOWERS.get(tw.type, {})
	if def.is_empty():
		return
	var c := cell_px(tw.col, tw.row)
	var base_col: Color = Color(def["color"])
	_stroke_rrect(Rect2(c.x - 31, c.y - 31, 62, 62), 12.0, Color("#d98a2b"), 3.0)
	var range_cells: float = _sim.tower_range(tw)
	if range_cells > 0.0:
		var rr: float = range_cells * float(GameData.TILE)
		_fill_ellipse(c, rr, rr, _a(base_col, 0.10), 40)
		_ring(c, rr, _a(base_col, 0.7), 2.2)
	if tw.type == "amplifier":
		_draw_dashed_ring(c, float(def["buff"]["radius"]) * float(GameData.TILE), _a(Color("#a48cec"), 0.85))
	elif tw.type == "armorBreaker":
		_draw_dashed_ring(c, float(def["shred"]["radius"]) * float(GameData.TILE), _a(Color("#ffb38a"), 0.9))
	elif tw.type == "vault":
		_ring(c, 1.0 * float(GameData.TILE), _a(Color("#d98a2b"), 0.55), 1.8)


# ---------------------------------------------------------------------------
# 場上物件：塔同怪獸
# ---------------------------------------------------------------------------
func _item_less(a, b) -> bool:
	return float(a[0]) < float(b[0])


func _draw_items(lane_i: int, st: Dictionary) -> void:
	_items.clear()
	var x_lo: float = _cam - CULL_MARGIN
	var x_hi: float = _cam + float(GameData.VIEW_W) + CULL_MARGIN
	for tw in _sim.state.towers:
		if tw.lane != lane_i:
			continue
		var tc := cell_px(tw.col, tw.row)
		if tc.x < x_lo or tc.x > x_hi:
			continue
		_items.append([tc.y, true, tw])
	var n_vis: int = 0
	for m in _sim.state.monsters:
		if not (m.alive and m.lane == lane_i and float(m.spawn_delay) <= 0.0 and _sim.is_visible_to(m, _viewer_id)):
			continue
		var lp := lane_px(m.x, m.y)
		if lp.x < x_lo or lp.x > x_hi:
			continue
		_items.append([lp.y, false, m])
		n_vis += 1
	# LOD：多怪時先轉用烘好嘅 sprite texture（每隻 1 個 quad），少怪時轉返程序美術（有完整動畫）。
	if _sprite_lod:
		if n_vis < SPRITE_LOD_OFF:
			_sprite_lod = false
	elif n_vis >= SPRITE_LOD_ON:
		_sprite_lod = true
	if _cache != null and _cache.is_on() and n_vis >= SPRITE_PRE_ON:
		for it in _items:
			if it[1]:
				continue
			var mm = it[2]
			if _is_hidden(mm) and mm.owner != _viewer_id:
				continue
			_request_creep_sprites(mm.type, GameData.faction_color(mm.owner), creep_flip(_creep_dir(mm)))
	if _item_less_cb.is_null():
		_item_less_cb = Callable(self, "_item_less")
	_items.sort_custom(_item_less_cb)
	for it in _items:
		if it[1]:
			_draw_tower(it[2], lane_i, st)
		else:
			_draw_creep(lane_i, it[2])


func _tower_aim_angle(tw) -> float:
	# 凸粒積木塔嘅樞軸喺頸環（格內 y≈32.5），舊塔喺塔頂附近。
	var pivot_y: float = -3.5 if BRICK_TYPES.has(tw.type) else -30.0
	var pivot := cell_px(tw.col, tw.row) + Vector2(0, pivot_y)
	var m = _sim.aim_target(tw) if _sim != null else null
	if m == null:
		return -PI * 0.5
	var s: float = float(CREEP_RADIUS.get(m.type, 12.0))
	var p: Vector2 = lane_px(m.x, m.y) + Vector2(0, -s * (1.25 if GameData.is_flying(m.type) else 0.10))
	return (p - pivot).angle()


func _draw_tower(tw, lane_i: int, st: Dictionary) -> void:
	var c := cell_px(tw.col, tw.row)
	var def: Dictionary = GameData.TOWERS.get(tw.type, {})
	if def.is_empty():
		return
	var team: Color = GameData.faction_color(tw.owner)
	var aim: float = -PI * 0.5
	if BRICK_TYPES.has(tw.type) or tw.type == "sniper" or tw.type == "twin":
		aim = _tower_aim_angle(tw)
	var iv: float = float(def.get("interval", 0.0))
	var fire: float = 0.0
	if iv > 0.0:
		fire = clampf(float(tw.cooldown) / iv, 0.0, 1.0)
	if BRICK_TYPES.has(tw.type):
		# 凸粒積木塔跟 iter3 tbase：影 ellipse (cy 54, rx 27, ry 9) + 陣營色圈 (cy 53, rx 22, ry 7.5)
		_fill_ellipse(c + Vector2(0, 17.3), 27.0, 9.0, _a(CLAY_SHADOW, 0.35))
		_outline(_ellipse_pts(c + Vector2(0, 16.7), 22.0, 7.5, 28), _a(team, 0.95), 3.5)
	else:
		_fill_ellipse(c + Vector2(0, 21.0), 28.0, 10.0, _a(CLAY_SHADOW, 0.35))
		_outline(_ellipse_pts(c + Vector2(0, 20.0), 25.0, 8.5, 28), _a(team, 0.95), 3.5)
	if int(st.get("selected_tower_id", -1)) == tw.id:
		_fill_ellipse(c, 34.0, 34.0, _a(CLAY_BUTTER, 0.22))
	var skin_id: String = str(_tower_skins.get(GameData.card_tier(tw.type), ""))
	_draw_tower_art(c, tw.type, tw.level, aim, fire, 1.0, team, false, skin_id)


func _draw_tower_bars(tw, c: Vector2) -> void:
	if tw.hp >= tw.max_hp:
		return
	var w: float = 50.0
	var ratio: float = clampf(float(tw.hp) / float(max(1, tw.max_hp)), 0.0, 1.0)
	var x0: float = c.x - w * 0.5
	var y0: float = c.y - (36.0 if BRICK_TYPES.has(tw.type) else 48.0)
	_fill_rrect(Rect2(x0 - 2.0, y0 - 2.0, w + 4.0, 9.0), 4.5, COL_OUTLINE)
	if ratio > 0.01:
		_canvas.draw_rect(Rect2(x0, y0, maxf(4.0, w * ratio), 5.0), _hp_color(ratio))


func _draw_tower_art(c: Vector2, type_key: String, level: int, aim: float, fire: float, A: float, team: Color, ghost: bool, skin_id: String = "") -> void:
	var sc: float = float(GameData.TILE) / 48.0
	var wc_x: float = c.x
	_push_xform(Transform2D(0.0, Vector2(sc, sc), 0.0, c))
	var b := Vector2(0, 12)
	c = Vector2.ZERO
	var skin_def: Dictionary = GameData.tower_skin_def(skin_id) if skin_id != "" else {}
	var skin_col: Color = GameData.tier_color(str(skin_def.get("tier", ""))) if not skin_def.is_empty() else Color.WHITE
	var brick: bool = BRICK_TYPES.has(type_key)
	if brick:
		# 陣營小旗（iter3 tbase：旗杆 cell x 11 y 22–44，畫喺塔後面）
		_draw_flag(Vector2(-16.667, 5.333), 14.667, _a(team, A * 0.95), wc_x * 0.02, 9.333)
	if not skin_def.is_empty() and not ghost:
		# 塔皮膚：階色底座光環（只改外觀）
		if brick:
			_fill_ellipse(Vector2(0, 11.333), 18.0, 6.4, _a(skin_col, 0.26 * A), 24)
			_fill_ellipse(Vector2(0, 11.333), 14.0, 4.6, _a(skin_col.lightened(0.35), 0.42 * A), 20)
			_fill_ellipse(Vector2(0, 11.333), 9.0, 2.8, _a(Color("#ffffff"), 0.22 * A), 16)
		else:
			_fill_ellipse(b + Vector2(0, 9), 25.0, 10.0, _a(skin_col, 0.24 * A), 24)
			_fill_ellipse(b + Vector2(0, 9), 19.0, 7.0, _a(skin_col.lightened(0.35), 0.42 * A), 20)
			_fill_ellipse(b + Vector2(0, 9), 12.0, 4.2, _a(Color("#ffffff"), 0.22 * A), 16)
	var brick_drawn: bool = brick and _draw_brick_tower(type_key, aim, fire, A, ghost)
	if not brick_drawn:
		match type_key:
			"arrow": _draw_arrow_tower(c, b, level, aim, fire, A, team, ghost)
			"cannon": _draw_cannon_tower(c, b, level, aim, fire, A, team, ghost)
			"frost": _draw_frost_tower(c, b, level, aim, fire, A, team, ghost)
			"watcher": _draw_watcher_tower(c, b, level, aim, fire, A, team, ghost)
			"tesla": _draw_tesla_tower(c, b, level, aim, fire, A, team, ghost)
			"venom": _draw_venom_tower(c, b, level, aim, fire, A, team, ghost)
			"sniper": _draw_sniper_tower(c, b, level, aim, fire, A, team, ghost)
			"flame": _draw_flame_tower(c, b, level, aim, fire, A, team, ghost)
			"amplifier": _draw_amplifier_tower(c, b, level, aim, fire, A, team, ghost)
			"armorBreaker": _draw_armor_breaker_tower(c, b, level, aim, fire, A, team, ghost)
			"vault": _draw_vault_tower(c, b, level, aim, fire, A, team, ghost)
			"twin": _draw_twin_tower(c, b, level, aim, fire, A, team, ghost)
			_: _draw_arrow_tower(c, b, level, aim, fire, A, team, ghost)
	if brick_drawn:
		# 升級標記（同舊箭塔一樣：Lv2 金鑽、Lv4 白鑽）
		if level >= 2:
			_diamond(Vector2(0, -22.0), 4.0, _a(COL_GOLD, A), _a(COL_OUTLINE, A))
		if level >= 4:
			_diamond(Vector2(0, -28.0), 3.2, _a(Color("#fff1b8"), A), _a(COL_OUTLINE, A))
	if not skin_def.is_empty() and not ghost:
		# 塔皮膚徽記：塔頂階色鑽石＋兩側小光點
		if brick_drawn:
			_diamond(Vector2(0, -34.0), 4.6, _a(skin_col.lightened(0.15), A), _a(COL_OUTLINE, A * 0.9))
			_fill_ellipse(Vector2(-12.0, -30.0), 2.0, 2.0, _a(skin_col, 0.75 * A), 10)
			_fill_ellipse(Vector2(12.0, -30.0), 2.0, 2.0, _a(skin_col, 0.75 * A), 10)
		else:
			_diamond(Vector2(0, -36.0), 5.2, _a(skin_col.lightened(0.15), A), _a(COL_OUTLINE, A * 0.9))
			_fill_ellipse(Vector2(-14.0, -28.0), 2.2, 2.2, _a(skin_col, 0.75 * A), 10)
			_fill_ellipse(Vector2(14.0, -28.0), 2.2, 2.2, _a(skin_col, 0.75 * A), 10)
	if not brick_drawn:
		# 陣營小旗（一眼睇到座塔屬於邊營）；凸粒積木塔已經喺塔後面畫咗
		_draw_flag(Vector2(c.x - 21.0, c.y + 10.0), 17.0, _a(team, A * 0.95), wc_x * 0.02, 6.0)
	_pop_xform()


## 凸粒積木塔（iter3 推薦方案）：固定 base sprite，再將 turret sprite 圍住頸環樞軸轉向；
## 開火時沿炮口反方向後坐。冇 sprite 檔就回傳 false，caller 畫返舊有程序版本。
func _draw_brick_tower(type_key: String, aim: float, fire: float, A: float, ghost: bool) -> bool:
	var base_tex: Texture2D = _sprite_tex("brick_%s_base.png" % type_key)
	var turret_tex: Texture2D = _sprite_tex("brick_%s_turret.png" % type_key)
	if base_tex == null or turret_tex == null:
		return false
	var tint := Color(1.0, 1.0, 1.0, A)
	_canvas.draw_texture_rect(base_tex, BRICK_ART_RECT, false, tint)
	# 炮塔預設向上；圍頸環左右擺到 ±70°，target 喺後面就 clamp 住。
	var pivot := Vector2(0.0, float(BRICK_PIVOT_Y.get(type_key, -2.0)))
	var tilt: float = clampf(wrapf(aim + PI * 0.5, -PI, PI), -BRICK_TURRET_TILT, BRICK_TURRET_TILT)
	var muzzle: Vector2 = Vector2.from_angle(tilt - PI * 0.5)
	var idle_bob: float = 0.0
	if not ghost:
		# 少量 idle 動效：炮塔微弱呼吸（唔郁 base）
		idle_bob = sin(_anim * 2.2 + float(type_key.length())) * 0.35
	var recoil_px: float = (2.4 if type_key == "cannon" else 1.2) * fire + idle_bob
	var recoil: Vector2 = -muzzle * (recoil_px / 1.5)
	_push_xform(Transform2D(tilt, Vector2.ONE, 0.0, pivot + recoil) * Transform2D(0.0, Vector2.ONE, 0.0, -pivot))
	_canvas.draw_texture_rect(turret_tex, BRICK_ART_RECT, false, tint)
	_pop_xform()
	return true


func _draw_anchored_tex(tex: Texture2D, anchor: Vector2, pos: Vector2, sc: float, tint: Color, alpha: float) -> void:
	var xf: Transform2D = _cur_xform * Transform2D(0.0, Vector2(sc, sc), 0.0, pos)
	_canvas.draw_set_transform(xf.origin, xf.get_rotation(), xf.get_scale())
	_canvas.draw_texture(tex, -anchor, Color(tint.r, tint.g, tint.b, alpha))
	_canvas.draw_set_transform(_cur_xform.origin, _cur_xform.get_rotation(), _cur_xform.get_scale())


func _draw_arrow_tower(c: Vector2, b: Vector2, level: int, aim: float, fire: float, A: float, team: Color, ghost: bool) -> void:
	var tex: Texture2D = _sprite_tex("tower_arrow_lv1.png")
	if tex != null:
		_draw_anchored_tex(tex, TOWER_SPRITE_ANCHOR, b + Vector2(0, 1), TOWER_SPRITE_SCALE, Color.WHITE, A)
		if level >= 2:
			_diamond(b + Vector2(0, -30), 4.0, _a(COL_GOLD, A), _a(COL_OUTLINE, A))
		if level >= 4:
			_diamond(b + Vector2(0, -39), 3.2, _a(Color("#fff1b8"), A), _a(COL_OUTLINE, A))
		return
	# 冇 sprite 時嘅後備程序箭塔
	var hi := Color("#9fb4cf")
	var lo := Color("#465a78")
	var pts := _chamfer_pts(Rect2(b.x - 12, b.y - 26, 24, 30), 4)
	_grad_poly(pts, hi, lo, b.y - 26, b.y + 4)
	_outline(pts, _a(COL_OUTLINE, A), 2.0)
	var dir := Vector2.from_angle(aim)
	_line(b + Vector2(0, -26), b + Vector2(0, -26) + dir * 18.0, _a(COL_TEXT, A), 3.0)
	_diamond(b + Vector2(0, -26) + dir * 22.0, 5.0, _a(Color("#63b3ed"), A), _a(COL_OUTLINE, A))


func _draw_cannon_tower(c: Vector2, b: Vector2, level: int, aim: float, fire: float, A: float, team: Color, ghost: bool) -> void:
	_fill_ellipse(b + Vector2(0, 2), 17.0, 8.0, Color(0.04, 0.06, 0.1, 0.4 * A))
	var base_pts := _chamfer_pts(Rect2(b.x - 15, b.y - 18, 30, 26), 5)
	_grad_poly(base_pts, Color("#6b7c99"), Color("#33415c"), b.y - 18, b.y + 8)
	_outline(base_pts, _a(COL_OUTLINE, A), 2.0)
	if level >= 2:
		_line(Vector2(b.x - 12, b.y - 6), Vector2(b.x + 12, b.y - 6), _a(COL_GOLD, A), 2.0)
	# 炮管
	var pivot := b + Vector2(0, -20)
	var dir := Vector2.from_angle(aim)
	var side := Vector2(-dir.y, dir.x)
	var m0: Vector2 = pivot - dir * (fire * 5.0)
	var barrel := PackedVector2Array([
		m0 + side * 6.0 - dir * 6.0, m0 - side * 6.0 - dir * 6.0,
		m0 - side * 4.6 + dir * 20.0, m0 + side * 4.6 + dir * 20.0,
	])
	_canvas.draw_colored_polygon(barrel, _a(Color("#2b3347"), A))
	_outline(barrel, _a(COL_OUTLINE, A), 1.8)
	_fill_ellipse(m0 + dir * 21.0, 5.0, 5.0, _a(Color("#1c2333"), A))
	_fill_ellipse(m0 + dir * (21.0 + fire * 5.0), 3.2 + fire * 4.0, 3.2 + fire * 4.0, _a(Color("#f6a04d"), 0.55 * A * fire))
	# 炮身
	_blob(pivot, 12.0, 12.0, Color("#5d6f8f"), Color("#2f3b55"), 2.0, A, 16)
	_fill_ellipse(pivot + Vector2(0, -1), 7.0, 7.0, _a(Color("#f6a04d"), A))
	_fill_ellipse(pivot + Vector2(-2, -3), 2.6, 2.6, _a(Color.WHITE, 0.5 * A))


func _draw_frost_tower(c: Vector2, b: Vector2, level: int, aim: float, fire: float, A: float, team: Color, ghost: bool) -> void:
	_fill_ellipse(b + Vector2(0, 2), 15.0, 7.0, Color(0.04, 0.06, 0.1, 0.4 * A))
	var ped := _chamfer_pts(Rect2(b.x - 14, b.y - 10, 28, 18), 5)
	_grad_poly(ped, Color("#6f8ea6"), Color("#2f455c"), b.y - 10, b.y + 8)
	_outline(ped, _a(COL_OUTLINE, A), 2.0)
	var spire := PackedVector2Array([
		Vector2(b.x - 9, b.y - 8), Vector2(b.x - 5, b.y - 26), Vector2(b.x, b.y - 36),
		Vector2(b.x + 5, b.y - 26), Vector2(b.x + 9, b.y - 8),
	])
	_grad_poly(spire, Color("#c8f2ff"), Color("#3f7c99"), b.y - 36, b.y - 8)
	_outline(spire, _a(COL_OUTLINE, A), 2.0)
	_line(Vector2(b.x, b.y - 36), Vector2(b.x, b.y - 8), _a(Color.WHITE, 0.5 * A), 1.5)
	_line(Vector2(b.x - 5, b.y - 26), Vector2(b.x, b.y - 20), _a(Color.WHITE, 0.45 * A), 1.2)
	_line(Vector2(b.x + 5, b.y - 26), Vector2(b.x, b.y - 20), _a(Color.WHITE, 0.45 * A), 1.2)
	var p: float = 0.5 + 0.5 * sin(_anim * 2.6)
	_fill_ellipse(Vector2(b.x, b.y - 30), 18.0 + p * 4.0, 18.0 + p * 4.0, _a(Color("#67e8f9"), 0.12 * A))
	for i in range(3):
		var ang: float = _anim * 1.4 + float(i) * TAU / 3.0
		var sp: Vector2 = Vector2(b.x, b.y - 30) + Vector2.from_angle(ang) * 20.0
		_diamond(sp, 3.4, _a(Color("#c8f2ff"), A), _a(COL_OUTLINE, A))
	if level >= 2:
		_line(Vector2(b.x - 10, b.y - 8), Vector2(b.x + 10, b.y - 8), _a(COL_GOLD, A), 2.0)


func _draw_watcher_tower(c: Vector2, b: Vector2, level: int, aim: float, fire: float, A: float, team: Color, ghost: bool) -> void:
	_fill_ellipse(b + Vector2(0, 2), 15.0, 7.0, Color(0.04, 0.06, 0.1, 0.4 * A))
	var ped := _chamfer_pts(Rect2(b.x - 13, b.y - 10, 26, 18), 5)
	_grad_poly(ped, Color("#6a648c"), Color("#2d2a4a"), b.y - 10, b.y + 8)
	_outline(ped, _a(COL_OUTLINE, A), 2.0)
	_canvas.draw_rect(Rect2(b.x - 2.5, b.y - 30, 5, 22), _a(Color("#3d3660"), A))
	var eye := Vector2(b.x, b.y - 34)
	var p: float = 0.5 + 0.5 * sin(_anim * 3.0)
	_fill_ellipse(eye, 19.0 + p * 3.0, 19.0 + p * 3.0, _a(Color("#b69cff"), 0.14 * A))
	_fill_ellipse(eye, 13.0, 13.0, _a(Color("#2b2452"), A))
	_ring(eye, 13.0, _a(Color("#b69cff"), A), 2.0)
	_fill_ellipse(eye, 9.5, 6.0, _a(Color("#ede9fe"), A))
	var look := Vector2(cos(_anim * 0.8) * 2.4, 0)
	_fill_ellipse(eye + look, 4.2, 4.2, _a(Color("#7c3aed"), A))
	_fill_ellipse(eye + look, 2.0, 2.0, _a(Color("#1e1b4b"), A))
	_fill_ellipse(eye + look + Vector2(-1.2, -1.2), 1.0, 1.0, _a(Color.WHITE, A))
	for i in range(4):
		var ang: float = _anim * 1.1 + float(i) * TAU / 4.0
		var a0: Vector2 = eye + Vector2.from_angle(ang) * 15.0
		var a1: Vector2 = eye + Vector2.from_angle(ang) * 19.0
		_line(a0, a1, _a(Color("#d8ccff"), 0.8 * A), 1.6)
	if level >= 2:
		_diamond(eye + Vector2(0, -18), 4.0, _a(COL_GOLD, A), _a(COL_OUTLINE, A))


func _draw_tesla_tower(c: Vector2, b: Vector2, level: int, aim: float, fire: float, A: float, team: Color, ghost: bool) -> void:
	_fill_ellipse(b + Vector2(0, 2), 15.0, 7.0, Color(0.04, 0.06, 0.1, 0.4 * A))
	var hi := Color("#cfd8e6")
	var lo := Color("#56627a")
	var base_pts := _chamfer_pts(Rect2(b.x - 14, b.y - 12, 28, 20), 5)
	_grad_poly(base_pts, hi, lo, b.y - 12, b.y + 8)
	_outline(base_pts, _a(COL_OUTLINE, A), 2.0)
	var pole := Rect2(b.x - 3.0, b.y - 34.0, 6.0, 24.0)
	_grad_rect(pole, hi.darkened(0.1), lo)
	_canvas.draw_rect(pole, _a(COL_OUTLINE, A), false, 1.5)
	var coil_n: int = 3 if level < 2 else 4
	for i in range(coil_n):
		var yy: float = b.y - 12.0 - float(i) * 5.0
		var rx: float = 8.0 - float(i) * 0.8
		_fill_ellipse(Vector2(b.x, yy), rx, 2.8, _a(Color("#f0a64a"), A))
		_ring(Vector2(b.x, yy), rx, _a(Color("#7c3f12"), A), 1.2)
	var orb := Vector2(b.x, b.y - 37.0)
	var pulse: float = 0.5 + 0.5 * sin(_anim * 6.0)
	_fill_ellipse(orb, 11.0 + pulse * 2.0, 11.0 + pulse * 2.0, _a(Color("#ffe066"), 0.20 * A))
	_fill_ellipse(orb, 7.5, 7.5, _a(Color("#fff3a3"), A))
	_fill_ellipse(orb + Vector2(-2, -2), 3.0, 3.0, _a(Color.WHITE, A))
	_outline(_ellipse_pts(orb, 7.5, 7.5, 16), _a(COL_OUTLINE, A), 1.5)
	if fire > 0.05 or pulse > 0.78:
		for i in range(3):
			var ang: float = _anim * 3.0 + float(i) * TAU / 3.0
			var p1: Vector2 = orb + Vector2.from_angle(ang) * 10.0
			var mid: Vector2 = orb + Vector2.from_angle(ang + 0.5) * 16.0
			var p2: Vector2 = orb + Vector2.from_angle(ang + 0.2) * 21.0
			_line(p1, mid, _a(Color("#fff7c2"), 0.9 * A), 1.6)
			_line(mid, p2, _a(Color("#ffe066"), 0.8 * A), 1.2)
	if level >= 2:
		_line(Vector2(b.x - 11, b.y - 12), Vector2(b.x + 11, b.y - 12), _a(COL_GOLD, A), 2.0)


func _draw_venom_tower(c: Vector2, b: Vector2, level: int, aim: float, fire: float, A: float, team: Color, ghost: bool) -> void:
	_fill_ellipse(b + Vector2(0, 2), 16.0, 7.0, Color(0.04, 0.06, 0.1, 0.4 * A))
	_fill_ellipse(b + Vector2(0, -2), 15.0, 7.0, _a(Color("#24382b"), A))
	var body := _chamfer_pts(Rect2(b.x - 13, b.y - 22, 26, 22), 6)
	_grad_poly(body, Color("#4c6b52"), Color("#24382b"), b.y - 22, b.y)
	_outline(body, _a(COL_OUTLINE, A), 2.0)
	_fill_ellipse(Vector2(b.x, b.y - 22), 13.0, 5.5, _a(Color("#7ee787"), 0.9 * A))
	_fill_ellipse(Vector2(b.x, b.y - 22), 10.0, 3.8, _a(Color("#b9f6ca"), A))
	for i in range(3):
		var ph: float = fmod(_anim * 0.9 + float(i) * 0.37, 1.0)
		var bx: float = b.x - 6.0 + float(i) * 6.0
		_fill_ellipse(Vector2(bx, b.y - 24.0 - ph * 12.0), 2.2, 2.2, _a(Color("#c8ffd8"), (1.0 - ph) * A))
	var dir := Vector2.from_angle(aim)
	var side := Vector2(-dir.y, dir.x)
	var m0: Vector2 = Vector2(b.x, b.y - 14) + dir * 10.0
	var sp := PackedVector2Array([
		m0 + side * 4.0, m0 - side * 4.0,
		m0 - side * 3.0 + dir * 12.0, m0 + side * 3.0 + dir * 12.0,
	])
	_canvas.draw_colored_polygon(sp, _a(Color("#3f5c47"), A))
	_outline(sp, _a(COL_OUTLINE, A), 1.6)
	var tip: Vector2 = m0 + dir * (12.0 + fire * 3.0)
	_fill_ellipse(tip, 5.0, 5.0, _a(Color("#86efac"), 0.35 * A))
	_fill_ellipse(tip, 2.6, 2.6, _a(Color("#d9ffe8"), A))
	if level >= 2:
		_line(Vector2(b.x - 10, b.y - 13), Vector2(b.x + 10, b.y - 13), _a(COL_GOLD, A), 2.0)


func _draw_sniper_tower(c: Vector2, b: Vector2, level: int, aim: float, fire: float, A: float, team: Color, ghost: bool) -> void:
	_fill_ellipse(b + Vector2(0, 2), 14.0, 6.0, _a(CLAY_SHADOW, 0.4 * A))
	# 底座（天藍軟膠 + 奶白邊）
	_grad_rrect(Rect2(b.x - 13, b.y - 10, 26, 17), 7.0, Color("#bfe3f7"), Color("#7fb8dc"))
	_stroke_rrect(Rect2(b.x - 13, b.y - 10, 26, 17), 7.0, _a(COL_OUTLINE, A), 2.4)
	_line(Vector2(b.x - 8, b.y - 7), Vector2(b.x + 2, b.y - 7), Color(1, 1, 1, 0.6 * A), 2.0)
	# 塔身（奶油 + 天藍）
	_grad_rrect(Rect2(b.x - 10, b.y - 33, 20, 26), 7.0, Color("#c9e9fa"), Color("#9bd7f5"))
	_stroke_rrect(Rect2(b.x - 10, b.y - 33, 20, 26), 7.0, _a(COL_OUTLINE, A), 2.4)
	_line(Vector2(b.x - 5, b.y - 30), Vector2(b.x + 1, b.y - 30), Color(1, 1, 1, 0.65 * A), 2.0)
	_line(Vector2(b.x - 9, b.y - 18), Vector2(b.x + 9, b.y - 18), _a(CLAY_LAV, 0.7 * A), 2.0)
	# 薰衣草色帽簷
	_grad_rrect(Rect2(b.x - 13, b.y - 39, 26, 8), 4.0, Color("#dcd0ff"), Color("#a48cec"))
	_stroke_rrect(Rect2(b.x - 13, b.y - 39, 26, 8), 4.0, _a(COL_OUTLINE, A), 2.2)
	# 狙擊炮管
	var pivot := Vector2(b.x, b.y - 40)
	var dir := Vector2.from_angle(aim)
	var side := Vector2(-dir.y, dir.x)
	var m0: Vector2 = pivot - dir * (fire * 6.0)
	var barrel := PackedVector2Array([
		m0 + side * 3.2, m0 - side * 3.2,
		m0 - side * 2.4 + dir * 30.0, m0 + side * 2.4 + dir * 30.0,
	])
	_canvas.draw_colored_polygon(barrel, _a(Color("#fffaf0"), A))
	_outline(barrel, _a(COL_OUTLINE, A), 2.0)
	_fill_ellipse(m0 + dir * 29.0, 3.0, 3.0, _a(CLAY_ROSE, A))
	# 珊瑚色瞄準鏡
	var sc_pos: Vector2 = m0 + dir * 8.0
	_fill_ellipse(sc_pos, 5.0, 4.2, _a(CLAY_ROSE, A))
	_ring(sc_pos, 4.2, _a(COL_OUTLINE, A), 1.8)
	_fill_ellipse(sc_pos + Vector2(-1.4, -1.4), 1.6, 1.4, Color(1, 1, 1, 0.85 * A), 10)
	if fire > 0.35:
		_sparkle(m0 + dir * 31.0, 4.0 + fire * 5.0, _a(Color("#fff1b8"), 0.9 * A))
		_fill_ellipse(m0 + dir * 31.0, 3.0 + fire * 2.0, 3.0 + fire * 2.0, _a(CLAY_CARD, 0.9 * A), 12)
	if level >= 2:
		_grad_rrect(Rect2(b.x - 9, b.y - 27, 18, 4), 2.0, Color("#ffe9b0"), Color("#ffd166"))
		_stroke_rrect(Rect2(b.x - 9, b.y - 27, 18, 4), 2.0, _a(COL_OUTLINE, A), 1.4)


func _draw_flame_tower(c: Vector2, b: Vector2, level: int, aim: float, fire: float, A: float, team: Color, ghost: bool) -> void:
	_fill_ellipse(b + Vector2(0, 2), 15.0, 7.0, _a(CLAY_SHADOW, 0.4 * A))
	# 蜜桃色底座
	_grad_rrect(Rect2(b.x - 15, b.y - 11, 30, 18), 7.0, Color("#ffd6b8"), Color("#ffb38a"))
	_stroke_rrect(Rect2(b.x - 15, b.y - 11, 30, 18), 7.0, _a(COL_OUTLINE, A), 2.4)
	_line(Vector2(b.x - 9, b.y - 8), Vector2(b.x + 1, b.y - 8), Color(1, 1, 1, 0.6 * A), 2.0)
	# 牛油色火盆
	_grad_rrect(Rect2(b.x - 12, b.y - 22, 24, 14), 6.0, Color("#ffe9b0"), Color("#ffb866"))
	_stroke_rrect(Rect2(b.x - 12, b.y - 22, 24, 14), 6.0, _a(COL_OUTLINE, A), 2.4)
	_grad_rrect(Rect2(b.x - 13, b.y - 25, 26, 6), 3.0, Color("#fff3da"), Color("#ffd9a6"))
	_stroke_rrect(Rect2(b.x - 13, b.y - 25, 26, 6), 3.0, _a(COL_OUTLINE, A), 2.0)
	_fill_ellipse(Vector2(b.x, b.y - 28), 19.0, 14.0, _a(CLAY_PEACH, (0.18 + 0.22 * fire) * A), 20)
	var fl: float = 1.0 + fire * 0.8
	for i in range(3):
		var bx: float = b.x + (float(i) - 1.0) * 6.0
		var h: float = (12.0 + 7.0 * absf(sin(_anim * 9.0 + float(i) * 1.7))) * fl
		var sway: float = sin(_anim * 7.0 + float(i)) * 2.0
		var outer_c: Color = Color("#ff9f43") if i != 1 else Color("#ffb866")
		# 軟膠水滴形火焰
		_fill_ellipse(Vector2(bx + sway * 0.5, b.y - 25.0 - h * 0.45), 5.6, h * 0.62, _a(outer_c, A), 14)
		_fill_ellipse(Vector2(bx + sway, b.y - 26.0 - h), 3.4, 4.0, _a(outer_c, A), 12)
		_fill_ellipse(Vector2(bx + sway * 0.6, b.y - 25.0 - h * 0.4), 3.0, h * 0.38, _a(Color("#ffd166"), A), 12)
		_fill_ellipse(Vector2(bx + sway * 0.4, b.y - 24.0 - h * 0.25), 1.7, h * 0.2, _a(Color("#fff3da"), A), 10)
	if level >= 2:
		_grad_rrect(Rect2(b.x - 13, b.y - 14, 26, 4), 2.0, Color("#ffe9b0"), Color("#ffd166"))
		_stroke_rrect(Rect2(b.x - 13, b.y - 14, 26, 4), 2.0, _a(COL_OUTLINE, A), 1.4)


func _draw_amplifier_tower(c: Vector2, b: Vector2, level: int, aim: float, fire: float, A: float, team: Color, ghost: bool) -> void:
	_fill_ellipse(b + Vector2(0, 2), 15.0, 7.0, _a(CLAY_SHADOW, 0.4 * A))
	# 奶油底座
	_grad_rrect(Rect2(b.x - 14, b.y - 11, 28, 18), 7.0, Color("#fffaf0"), Color("#ffe9c9"))
	_stroke_rrect(Rect2(b.x - 14, b.y - 11, 28, 18), 7.0, _a(COL_OUTLINE, A), 2.4)
	_line(Vector2(b.x - 8, b.y - 8), Vector2(b.x + 1, b.y - 8), Color(1, 1, 1, 0.7 * A), 2.0)
	# 薰衣草色柱
	_grad_rrect(Rect2(b.x - 5, b.y - 24, 10, 15), 4.0, Color("#dcd0ff"), Color("#a48cec"))
	_stroke_rrect(Rect2(b.x - 5, b.y - 24, 10, 15), 4.0, _a(COL_OUTLINE, A), 2.2)
	var bob: float = sin(_anim * 2.4) * 2.0
	var cc := Vector2(b.x, b.y - 34.0 + bob)
	var pulse: float = 0.5 + 0.5 * sin(_anim * 3.6)
	_fill_ellipse(cc, 18.0 + pulse * 3.0, 18.0 + pulse * 3.0, _a(CLAY_LAV, 0.38 * A), 20)
	_diamond(cc, 12.0, _a(Color("#a48cec"), A), _a(COL_OUTLINE, A))
	_diamond(cc + Vector2(-2, -2), 6.0, _a(Color("#e6ddff"), A), Color(0, 0, 0, 0))
	_sparkle(cc + Vector2(-4, -4), 2.6, _a(Color.WHITE, 0.85 * A))
	_ring(cc, 15.0, _a(Color("#c3b2f2"), 0.75 * A), 2.0)
	var orb_pos: Vector2 = cc + Vector2.from_angle(_anim * 2.2) * 15.0
	_fill_ellipse(orb_pos, 3.0, 3.0, _a(Color("#fffaf0"), A), 12)
	_ring(orb_pos, 3.0, _a(CLAY_LAV, A), 1.4)
	if level >= 2:
		_diamond(cc + Vector2(0, -17), 4.0, _a(COL_GOLD, A), _a(COL_OUTLINE, A))


func _draw_armor_breaker_tower(c: Vector2, b: Vector2, level: int, aim: float, fire: float, A: float, team: Color, ghost: bool) -> void:
	_fill_ellipse(b + Vector2(0, 2), 16.0, 7.0, _a(CLAY_SHADOW, 0.4 * A))
	var pulse: float = 0.5 + 0.5 * sin(_anim * 4.0)
	_fill_ellipse(Vector2(b.x, b.y - 5), 21.0, 9.0, _a(CLAY_PEACH, (0.2 + 0.2 * pulse) * A), 18)
	# 天藍鐵砧（圓角軟膠）
	_grad_rrect(Rect2(b.x - 13, b.y - 8, 26, 12), 5.0, Color("#bfe3f7"), Color("#8fc6e8"))
	_stroke_rrect(Rect2(b.x - 13, b.y - 8, 26, 12), 5.0, _a(COL_OUTLINE, A), 2.4)
	_grad_rrect(Rect2(b.x - 17, b.y - 14, 34, 8), 4.0, Color("#d6eefb"), Color("#9bd7f5"))
	_stroke_rrect(Rect2(b.x - 17, b.y - 14, 34, 8), 4.0, _a(COL_OUTLINE, A), 2.4)
	_line(Vector2(b.x - 11, b.y - 11), Vector2(b.x - 1, b.y - 11), Color(1, 1, 1, 0.65 * A), 2.0)
	# 蜜桃色錘（旋轉 local frame：x 軸 = 錘方向）
	var swing: float = -0.6 + 0.5 * sin(_anim * 2.2) + fire * 0.4
	var pivot := Vector2(b.x, b.y - 16)
	var hdir := Vector2.from_angle(-PI * 0.5 + swing)
	var old_xf: Transform2D = _cur_xform
	_push_xform(Transform2D(hdir.angle(), Vector2.ONE, 0.0, pivot))
	_grad_rrect(Rect2(0, -2.6, 24, 5.2), 2.6, Color("#ffe9c4"), Color("#ffb866"))
	_stroke_rrect(Rect2(0, -2.6, 24, 5.2), 2.6, _a(COL_OUTLINE, A), 2.0)
	_grad_rrect(Rect2(20, -8, 12, 16), 4.0, Color("#ffd6b8"), Color("#ff9f43"))
	_stroke_rrect(Rect2(20, -8, 12, 16), 4.0, _a(COL_OUTLINE, A), 2.4)
	_line(Vector2(23, -5), Vector2(28, -5), Color(1, 1, 1, 0.6 * A), 1.8)
	_cur_xform = old_xf
	_canvas.draw_set_transform(_cur_xform.origin, _cur_xform.get_rotation(), _cur_xform.get_scale())
	if level >= 2:
		_grad_rrect(Rect2(b.x - 12, b.y - 4, 24, 4), 2.0, Color("#ffe9b0"), Color("#ffd166"))
		_stroke_rrect(Rect2(b.x - 12, b.y - 4, 24, 4), 2.0, _a(COL_OUTLINE, A), 1.4)


func _draw_vault_tower(c: Vector2, b: Vector2, level: int, aim: float, fire: float, A: float, team: Color, ghost: bool) -> void:
	_fill_ellipse(b + Vector2(0, 2), 17.0, 7.0, _a(CLAY_SHADOW, 0.4 * A))
	# 奶油色金庫身
	_grad_rrect(Rect2(b.x - 15, b.y - 20, 30, 28), 8.0, Color("#fffaf0"), Color("#ffe9c9"))
	_stroke_rrect(Rect2(b.x - 15, b.y - 20, 30, 28), 8.0, _a(COL_OUTLINE, A), 2.4)
	_line(Vector2(b.x - 10, b.y - 16), Vector2(b.x + 1, b.y - 16), Color(1, 1, 1, 0.7 * A), 2.0)
	# 牛油色屋頂
	var roof := PackedVector2Array([Vector2(b.x - 17, b.y - 19), Vector2(b.x, b.y - 34), Vector2(b.x + 17, b.y - 19)])
	_grad_poly(roof, Color("#ffe9b0"), Color("#ffd166"), b.y - 34, b.y - 19)
	_outline(roof, _a(COL_OUTLINE, A), 2.6)
	_line(Vector2(b.x - 10, b.y - 22), Vector2(b.x - 2, b.y - 30), Color(1, 1, 1, 0.6 * A), 2.0)
	# 金幣徽
	var cc := Vector2(b.x, b.y - 7)
	_fill_ellipse(cc, 7.5, 7.5, _a(COL_GOLD, A))
	_ring(cc, 7.5, _a(COL_OUTLINE, A), 2.0)
	_ring(cc, 4.2, _a(Color("#d98a2b"), A), 1.4)
	_line(cc + Vector2(0, -3), cc + Vector2(0, 3), _a(Color("#d98a2b"), A), 1.8)
	_fill_ellipse(cc + Vector2(-2.4, -2.6), 1.6, 1.3, Color(1, 1, 1, 0.75 * A), 10)
	var sp: float = 0.5 + 0.5 * sin(_anim * 5.0)
	_sparkle(roof[1] + Vector2(0, -3), 2.4 + sp * 2.6, _a(Color("#fff3da"), (0.55 + 0.35 * sp) * A))
	for i in range(2):
		_grad_rrect(Rect2(b.x + 8.5, b.y - 3.0 - float(i) * 4.5, 8.5, 3.8), 1.8, Color("#ffe9b0"), Color("#ffd166"))
		_stroke_rrect(Rect2(b.x + 8.5, b.y - 3.0 - float(i) * 4.5, 8.5, 3.8), 1.8, _a(COL_OUTLINE, A), 1.4)
	if level >= 2:
		_diamond(Vector2(b.x, b.y - 39), 4.0, _a(COL_GOLD, A), _a(COL_OUTLINE, A))


func _draw_twin_tower(c: Vector2, b: Vector2, level: int, aim: float, fire: float, A: float, team: Color, ghost: bool) -> void:
	_fill_ellipse(b + Vector2(0, 2), 16.0, 7.0, _a(CLAY_SHADOW, 0.4 * A))
	# 天藍底座
	_grad_rrect(Rect2(b.x - 15, b.y - 15, 30, 23), 8.0, Color("#d6eefb"), Color("#9bd7f5"))
	_stroke_rrect(Rect2(b.x - 15, b.y - 15, 30, 23), 8.0, _a(COL_OUTLINE, A), 2.4)
	_line(Vector2(b.x - 9, b.y - 12), Vector2(b.x + 1, b.y - 12), Color(1, 1, 1, 0.65 * A), 2.0)
	var pivot := Vector2(b.x, b.y - 20)
	var dir := Vector2.from_angle(aim)
	var side := Vector2(-dir.y, dir.x)
	var rec: float = fire * 4.0
	for i in range(2):
		var off: float = (float(i) - 0.5) * 10.0
		var m0: Vector2 = pivot + side * off - dir * rec
		var bpts := PackedVector2Array([
			m0 + side * 2.8, m0 - side * 2.8,
			m0 - side * 2.4 + dir * 22.0, m0 + side * 2.4 + dir * 22.0,
		])
		_canvas.draw_colored_polygon(bpts, _a(Color("#fffaf0"), A))
		_outline(bpts, _a(COL_OUTLINE, A), 2.0)
		_fill_ellipse(m0 + dir * 22.0, 3.6, 3.6, _a(CLAY_ROSE, A))
		_fill_ellipse(m0 + dir * 22.0, 1.6, 1.6, _a(CLAY_CARD, A))
		if fire > 0.3:
			_sparkle(m0 + dir * 26.0, 2.4 + fire * 2.0, _a(Color("#fff3da"), 0.9 * A))
	_blob(pivot, 9.5, 8.5, Color("#d6eefb"), Color("#8fc6e8"), 2.2, A, 16)
	_fill_ellipse(pivot + Vector2(0, -1), 4.2, 4.2, _a(CLAY_CARD, A), 14)
	_ring(pivot + Vector2(0, -1), 4.2, _a(CLAY_ROSE, A), 2.0, 14)
	if level >= 2:
		_grad_rrect(Rect2(b.x - 12, b.y - 12, 24, 4), 2.0, Color("#ffe9b0"), Color("#ffd166"))
		_stroke_rrect(Rect2(b.x - 12, b.y - 12, 24, 4), 2.0, _a(COL_OUTLINE, A), 1.4)


# ---------------------------------------------------------------------------
# 怪獸
# ---------------------------------------------------------------------------
func _draw_creep(lane_i: int, m) -> void:
	var def: Dictionary = GameData.MONSTERS.get(m.type, {})
	if def.is_empty():
		return
	var p := lane_px(m.x, m.y)
	var s: float = float(CREEP_RADIUS.get(m.type, 12.0))
	var team: Color = GameData.faction_color(m.owner)
	var col: Color = Color(def["color"])
	var traits: Array = def.get("traits", [])
	var dir: Vector2 = _creep_dir(m)
	var now: float = _sim.state.t
	var flying: bool = traits.has("flying")
	var hit_left: float = _hit_flash_left(m)
	var bob: float = (sin(_anim * 3.4 + float(m.id) * 0.9) * s * 0.22) if flying else 0.0
	var bp: Vector2 = _creep_body(m)
	_fill_ellipse(p + Vector2(0, s * 0.78), s * (0.82 if flying else 0.95), s * 0.36, _a(CLAY_SHADOW, (0.4 if not flying else 0.26) * col.a))
	if float(m.bounty_scale) < 0.999:
		_ring(p + Vector2(0, s * 0.78), s * 1.06, _a(Color("#ffd166"), 0.9), 2.4)
	elif flying:
		_draw_dashed_ring(p + Vector2(0, s * 0.78), s * 0.78, _a(team, 0.7), 16, 2.0)
	else:
		_ring(p + Vector2(0, s * 0.78), s * 0.95, _a(team, 0.9), 3.5)
	if now < float(m.slow_until) and not traits.has("unslowable"):
		_ring(p + Vector2(0, s * 0.78), s * 1.12, _a(CLAY_SKY, 0.85), 2.4)
	if traits.has("berserk"):
		var bt: Dictionary = def["berserk"]
		if m.max_hp > 0 and float(m.hp) / float(m.max_hp) <= float(bt["hp_pct"]):
			_fill_ellipse(bp + Vector2(0, s * 0.2 - bob), s * 1.25, s * 1.1, _a(CLAY_ROSE, 0.26 + 0.12 * sin(_anim * 8.0)))
	if traits.has("aura"):
		var au: Dictionary = def["aura"]
		_ring(p + Vector2(0, s * 0.6), float(au["radius"]) * float(GameData.TILE), _a(CLAY_BUTTER, 0.42), 2.4)
	if traits.has("regen"):
		var rg: float = 0.5 + 0.5 * sin(_anim * 3.2 + float(m.id))
		_ring(p + Vector2(0, s * 0.6), s * (1.0 + 0.14 * rg), _a(CLAY_HP_FULL, 0.45 + 0.3 * rg), 2.4)
		for k in range(2):
			var ph: float = fmod(_anim * 0.7 + float(k) * 0.5 + float(m.id) * 0.17, 1.0)
			_fill_ellipse(p + Vector2((float(k) - 0.5) * s * 0.9, s * 0.5 - ph * s * 1.4), s * 0.14, s * 0.14, _a(CLAY_LEAF, (1.0 - ph) * 0.9))
	if m.max_shield > 0 and float(m.shield) > 0.0:
		var sr: float = s * 1.45
		_fill_ellipse(bp + Vector2(0, s * 0.25), sr, sr * 1.05, _a(CLAY_SKY, 0.2))
		_ring(bp + Vector2(0, s * 0.25), sr, _a(CLAY_SKY, 0.85), 2.6)
	if now < float(m.poison_until):
		_fill_ellipse(p + Vector2(0, s * 0.6), s * 0.8, s * 0.3, _a(CLAY_LEAF, 0.45))
	if traits.has("siege") and int(m.target_tower_id) >= 0:
		var tw = _find_tower_by_id(int(m.target_tower_id))
		if tw != null and tw.lane == lane_i:
			var tp: Vector2 = cell_px(tw.col, tw.row) + Vector2(0, -6)
			var flick: float = 0.55 + 0.3 * sin(_anim * 12.0)
			_line(bp + Vector2(0, -s * 0.3), tp, _a(CLAY_PEACH, flick), 3.0)
			_fill_ellipse(tp, 5.0, 5.0, _a(CLAY_BUTTER, flick))
	if traits.has("heal"):
		var rd: float = float(def["heal"]["radius"]) * float(GameData.TILE)
		_ring(p + Vector2(0, s * 0.6), rd, _a(CLAY_BUTTER, 0.22 + 0.12 * sin(_anim * 2.0)), 2.2)
	if _is_hidden(m) and m.owner != _viewer_id:
		# 正常應該已經被 is_visible_to 過濾走；呢度只係保險。
		_draw_hidden_shimmer(bp, s, m)
	else:
		var drew_sprite: bool = false
		if _sprite_lod and _cache != null and _cache.is_on():
			var stex: Texture2D = _cache.get_tex(creep_sprite_key(m.type, team, creep_flip(dir), creep_pose(m)))
			if stex != null:
				_draw_creep_sprite(stex, bp)
				drew_sprite = true
		if not drew_sprite:
			_draw_creep_body(m.type, s, col, team, int(m.id), dir, bp, false)
		if hit_left > 0.0:
			# 受擊閃白＋一圈衝擊光，等玩家清楚見到邊隻怪食緊傷害。
			_fill_ellipse(bp, s * 0.94, s * 0.94, Color(1.0, 1.0, 1.0, 0.42 * hit_left))
			_ring(bp, s * (1.0 + 0.4 * (1.0 - hit_left)), _a(CLAY_CARD, 0.9 * hit_left), 2.4)


func _hit_flash_left(m) -> float:
	# Q2：hit_until = 命中時刻 + 0.10s；命中前唔閃，到命中先由 1 淡到 0。
	if _sim == null:
		return 0.0
	var now: float = _sim.state.t
	var end_t: float = float(m.hit_until)
	if now < end_t - 0.10:
		return 0.0
	return clampf((end_t - now) / 0.10, 0.0, 1.0)


func _creep_body(m) -> Vector2:
	var p := lane_px(m.x, m.y)
	var s: float = float(CREEP_RADIUS.get(m.type, 12.0))
	var flying: bool = GameData.is_flying(m.type)
	var bob: float = (sin(_anim * 3.4 + float(m.id) * 0.9) * s * 0.22) if flying else 0.0
	var lift: float = (s * 1.25) if flying else 0.0
	return p + Vector2(0, -lift + bob) + _creep_dir(m) * 4.0 * _hit_flash_left(m)


func _draw_bars(lane_i: int) -> void:
	if _sim == null:
		return
	var x_lo: float = _cam - CULL_MARGIN
	var x_hi: float = _cam + float(GameData.VIEW_W) + CULL_MARGIN
	for tw in _sim.state.towers:
		if tw.lane != lane_i:
			continue
		var tc := cell_px(tw.col, tw.row)
		if tc.x < x_lo or tc.x > x_hi:
			continue
		_draw_tower_bars(tw, tc)
	for m in _sim.state.monsters:
		if not (m.alive and m.lane == lane_i and float(m.spawn_delay) <= 0.0 and _sim.is_visible_to(m, _viewer_id)):
			continue
		var bp: Vector2 = _creep_body(m)
		if bp.x < x_lo or bp.x > x_hi:
			continue
		_draw_creep_bars(m, bp, float(CREEP_RADIUS.get(m.type, 12.0)))


func _is_hidden(m) -> bool:
	if m.revealed:
		return false
	var def: Dictionary = GameData.MONSTERS.get(m.type, {})
	return (def.get("traits", []) as Array).has("invisible")


func _creep_dir(m) -> Vector2:
	if _sim == null:
		return Vector2(1, 0)
	var lane: Simulation.LaneState = _sim.state.lanes[m.lane]
	var cc: int = clampi(int(floor(m.x)), 0, GameData.COLS - 1)
	var cr: int = clampi(int(floor(m.y)), 0, GameData.ROWS - 1)
	var d0: int = lane.dist[GameData.grid_idx(cc, cr)]
	if d0 >= GameData.INF:
		return Vector2(1, 0)
	var best := Vector2(1, 0)
	var best_d: int = d0
	for dd in GameData.DIRS:
		var nc: int = cc + dd.x
		var nr: int = cr + dd.y
		if not GameData.in_bounds(nc, nr):
			continue
		var nd: int = lane.dist[GameData.grid_idx(nc, nr)]
		if nd < best_d:
			best_d = nd
			best = Vector2(dd.x, dd.y)
	return best


func _sprite_dir_name(dir: Vector2) -> String:
	if absf(dir.x) >= absf(dir.y):
		return "right" if dir.x >= 0.0 else "left"
	return "down" if dir.y >= 0.0 else "up"


func _draw_grunt_sprite(s: float, dir: Vector2, anim_id: int, p: Vector2) -> bool:
	var frame: int = int(floor(_anim * GRUNT_SPRITE_FPS + float(anim_id) * 0.37)) % 4
	var tex: Texture2D = _sprite_tex("grunt_walk_%s_%02d.png" % [_sprite_dir_name(dir), frame])
	if tex == null:
		return false
	var sc: float = GRUNT_SCALE * (s / 11.0)
	var xf: Transform2D = _cur_xform * Transform2D(0.0, Vector2(sc, sc), 0.0, p + Vector2(0, 3.0))
	_canvas.draw_set_transform(xf.origin, xf.get_rotation(), xf.get_scale())
	_canvas.draw_texture(tex, -GRUNT_ANCHOR, Color.WHITE)
	_canvas.draw_set_transform(_cur_xform.origin, _cur_xform.get_rotation(), _cur_xform.get_scale())
	return true


func _draw_creep_body(type_key: String, s: float, col: Color, team: Color, anim_id: int, dir: Vector2, p: Vector2, use_sprite: bool = false) -> void:
	var flip: float = -1.0 if dir.x < -0.15 else 1.0
	_draw_creep_art(type_key, s, col, team, anim_id, flip, p)


## 怪獸美術本體：以 (0,0) 做中心、flip = ±1（烘 sprite 同即時繪圖共用）。
func _draw_creep_art(type_key: String, s: float, col: Color, team: Color, anim_id: int, flip: float, p: Vector2) -> void:
	# B-01：所有怪（包括 grunt）都走柔光黏土程序美術。
	# 美術 function 以 (0,0) 做怪獸中心，要用 local transform 搬去 p。
	_push_xform(Transform2D(0.0, Vector2.ONE, 0.0, p))
	match type_key:
		"swarm": _draw_swarm_art(s, col, team, anim_id, flip)
		"runner": _draw_runner_art(s, col, team, anim_id, flip)
		"mossling": _draw_mossling_art(s, col, team, anim_id, flip)
		"bat": _draw_bat_art(s, col, team, anim_id, flip)
		"brute": _draw_brute_art(s, col, team, anim_id, flip)
		"shade": _draw_shade_art(s, col, team, anim_id, flip)
		"ram": _draw_ram_art(s, col, team, anim_id, flip)
		"shield": _draw_shield_art(s, col, team, anim_id, flip)
		"healer": _draw_healer_art(s, col, team, anim_id, flip)
		"bomber": _draw_bomber_art(s, col, team, anim_id, flip)
		"berserker": _draw_berserker_art(s, col, team, anim_id, flip)
		"colossus": _draw_colossus_art(s, col, team, anim_id, flip)
		"gargoyle": _draw_gargoyle_art(s, col, team, anim_id, flip)
		"warlord": _draw_warlord_art(s, col, team, anim_id, flip)
		"splitter": _draw_splitter_art(s, col, team, anim_id, flip)
		"assassin": _draw_assassin_art(s, col, team, anim_id, flip)
		"immortal": _draw_immortal_art(s, col, team, anim_id, flip)
		"dragon": _draw_dragon_art(s, col, team, anim_id, flip)
		"titan": _draw_titan_art(s, col, team, anim_id, flip)
		_: _draw_grunt_art(s, col, team, anim_id, flip)
	_pop_xform()


func _draw_hidden_shimmer(p: Vector2, s: float, m) -> void:
	for i in range(2):
		var ph: float = fmod(_anim * 0.7 + float(i) * 0.5 + float(m.id) * 0.13, 1.0)
		_fill_ellipse(p + Vector2(0, s * 0.2), s * (0.5 + ph * 0.7), s * (0.35 + ph * 0.5), _a(Color("#e6ddff"), (1.0 - ph) * 0.24))
	_fill_ellipse(p + Vector2(0, -s * 0.1), s * 0.35, s * 0.3, _a(Color("#c3b2f2"), 0.5))
	_fill_ellipse(p + Vector2(-s * 0.14, -s * 0.12), s * 0.07, s * 0.05, _a(CLAY_CARD, 0.9))
	_fill_ellipse(p + Vector2(s * 0.14, -s * 0.12), s * 0.07, s * 0.05, _a(CLAY_CARD, 0.9))
	var tw: float = 0.5 + 0.5 * sin(_anim * 3.0 + float(m.id))
	_sparkle(p + Vector2(-s * 0.5, s * 0.3 - tw * s * 0.4), s * 0.14, _a(CLAY_CARD, 0.35 + 0.4 * tw))
	_line(p + Vector2(-s * 0.5, s * 0.3 - tw * s * 0.4), p + Vector2(s * 0.5, s * 0.1 + tw * s * 0.3), _a(Color("#e6ddff"), 0.3 + 0.3 * tw), 1.6)


func _draw_creep_bars(m, p: Vector2, s: float) -> void:
	var w: float = maxf(24.0, s * 2.1)
	var top: float = p.y - s * 1.75 - 6.0
	var x0: float = p.x - w * 0.5
	var h: float = 5.0
	var hp_top: float = top
	if m.max_shield > 0:
		_fill_rrect(Rect2(x0 - 1.5, top - 1.0, w + 3.0, 5.0), 2.5, COL_OUTLINE)
		var sr: float = clampf(float(m.shield) / float(max(1, m.max_shield)), 0.0, 1.0)
		_canvas.draw_rect(Rect2(x0, top, maxf(2.0, w * sr), 3.0), CLAY_SKY)
		hp_top = top + 6.0
	_fill_rrect(Rect2(x0 - 2.0, hp_top - 2.0, w + 4.0, h + 4.0), 4.5, COL_OUTLINE)
	var ratio: float = clampf(float(m.hp) / float(max(1, m.max_hp)), 0.0, 1.0)
	_canvas.draw_rect(Rect2(x0, hp_top, maxf(4.0, w * ratio), h), _hp_color(ratio))
	var armor: int = GameData.monster_armor_of(m.type, m.level)
	var left_x: float = x0 - 7.0
	if armor > 0:
		_diamond(Vector2(left_x, hp_top + h * 0.5), 4.2, Color("#c9e9fa"), COL_OUTLINE)
		left_x -= 9.0
	if float(m.bounty_scale) < 0.999:
		_diamond(Vector2(left_x, hp_top + h * 0.5), 3.6, CLAY_BUTTER, COL_OUTLINE)
	if int(m.level) > 1:
		for i in range(mini(int(m.level) - 1, 3)):
			_diamond(Vector2(x0 + w + 6.0 + float(i) * 7.0, hp_top + h * 0.5), 2.8, CLAY_BUTTER, COL_OUTLINE)


func _mon_walk(anim_id: int, speed: float = 8.0) -> float:
	return absf(sin(_anim * speed + float(anim_id) * 0.7))


func _mon_walk_signed(anim_id: int, speed: float = 8.0) -> float:
	return sin(_anim * speed + float(anim_id) * 0.7)


func _eyes(l: Vector2, r: Vector2, radius: float, a: float) -> void:
	for e in [l, r]:
		_fill_ellipse(e, radius, radius * 1.05, _a(CLAY_EYE, a))
		_fill_ellipse(e + Vector2(radius * 0.32, -radius * 0.34), radius * 0.4, radius * 0.4, _a(Color("#ffffff"), a))


func _blob(center: Vector2, rx: float, ry: float, top: Color, bot: Color, out_w: float, out_a: float, n: int = 16) -> PackedVector2Array:
	var pts := _ellipse_pts(center, rx, ry, n)
	_grad_poly(pts, top, bot, center.y - ry, center.y + ry)
	if out_w > 0.0:
		_outline(pts, _a(COL_OUTLINE, out_a), out_w)
	return pts


func _draw_grunt_art(s: float, col: Color, team: Color, anim_id: int, flip: float) -> void:
	var bob: float = _mon_walk(anim_id) * s * 0.10
	var step: float = _mon_walk_signed(anim_id) * s * 0.3
	var a: float = col.a
	# 短腳
	_blob(Vector2(-s * 0.3 + step * 0.3, s * 0.72), s * 0.22, s * 0.16, Color("#9ad97a"), Color("#7fc25e"), s * 0.12, a, 12)
	_blob(Vector2(s * 0.3 - step * 0.3, s * 0.72), s * 0.22, s * 0.16, Color("#9ad97a"), Color("#7fc25e"), s * 0.12, a, 12)
	# 青綠糰子
	var hc := Vector2(0, s * 0.18 + bob)
	_blob(hc + Vector2(0, s * 0.1), s * 0.62, s * 0.56, col.lightened(0.25), col.darkened(0.12), s * 0.15, a)
	# 頭頂葉
	_line(hc + Vector2(0, -s * 0.42), hc + Vector2(s * 0.14, -s * 0.66), Color("#7fc25e"), s * 0.11)
	_blob(hc + Vector2(s * 0.22, -s * 0.72), s * 0.24, s * 0.12, Color("#c8f0a0"), Color("#a6e07a"), s * 0.11, a, 12)
	_fill_ellipse(hc + Vector2(-s * 0.24, -s * 0.14), s * 0.2, s * 0.12, Color(1, 1, 1, 0.55 * a), 14)
	_fill_ellipse(hc + Vector2(-s * 0.36, s * 0.2), s * 0.1, s * 0.07, _a(CLAY_ROSE, 0.35 * a), 10)
	_fill_ellipse(hc + Vector2(s * 0.36, s * 0.2), s * 0.1, s * 0.07, _a(CLAY_ROSE, 0.35 * a), 10)
	_eyes(hc + Vector2(-s * 0.22, s * 0.02), hc + Vector2(s * 0.22, s * 0.02), s * 0.14, a)
	_line(hc + Vector2(-s * 0.1, s * 0.3), hc + Vector2(s * 0.1, s * 0.3), _a(CLAY_EYE, a), s * 0.08)


func _draw_runner_art(s: float, col: Color, team: Color, anim_id: int, flip: float) -> void:
	var bob: float = _mon_walk(anim_id, 12.0) * s * 0.16
	var step: float = _mon_walk_signed(anim_id, 12.0) * s * 0.5
	var a: float = col.a
	# 速度線（奶白）
	for i in range(3):
		var yy: float = -s * 0.3 + float(i) * s * 0.3
		var ln: float = s * (0.62 + 0.18 * float(i % 2))
		_line(Vector2(-flip * s * 0.92, yy + bob * 0.3), Vector2(-flip * (s * 0.92 + ln), yy + bob * 0.3), _a(CLAY_CREAM, 0.8 * a), s * 0.12)
	# 短腳
	_blob(Vector2(-s * 0.24 + step * 0.4, s * 0.7), s * 0.22, s * 0.16, Color("#ffc48a"), Color("#ff9a4d"), s * 0.12, a, 12)
	_blob(Vector2(s * 0.24 - step * 0.4, s * 0.7), s * 0.22, s * 0.16, Color("#ffc48a"), Color("#ff9a4d"), s * 0.12, a, 12)
	var hc := Vector2(flip * s * 0.06, -s * 0.08 + bob)
	# 兔耳
	for i in range(2):
		var ex: float = float(i) * 0.24 - 0.2
		var et: Vector2 = hc + Vector2(ex * s + flip * s * 0.08, -s * 0.9 + float(i) * s * 0.1)
		_blob(et, s * 0.14, s * 0.3, Color("#ffe3c4"), Color("#ffcf9e"), s * 0.11, a, 12)
		_fill_ellipse(et + Vector2(0, s * 0.04), s * 0.06, s * 0.17, _a(Color("#ffb38a"), 0.7 * a), 10)
	_blob(hc + Vector2(0, s * 0.22), s * 0.54, s * 0.5, col.lightened(0.25), col.darkened(0.1), s * 0.15, a)
	_fill_ellipse(hc + Vector2(-s * 0.22, s * 0.04), s * 0.16, s * 0.1, Color(1, 1, 1, 0.55 * a), 12)
	_eyes(hc + Vector2(-s * 0.2, s * 0.12), hc + Vector2(s * 0.2, s * 0.12), s * 0.13, a)
	_line(hc + Vector2(-s * 0.09, s * 0.38), hc + Vector2(s * 0.09, s * 0.38), _a(CLAY_EYE, a), s * 0.08)


func _draw_brute_art(s: float, col: Color, team: Color, anim_id: int, flip: float) -> void:
	var bob: float = _mon_walk(anim_id, 5.0) * s * 0.08
	var step: float = _mon_walk_signed(anim_id, 5.0) * s * 0.26
	var a: float = col.a
	_fill_ellipse(Vector2(-s * 0.42 + step * 0.4, s * 0.76), s * 0.34, s * 0.24, col.darkened(0.35))
	_fill_ellipse(Vector2(s * 0.42 - step * 0.4, s * 0.76), s * 0.34, s * 0.24, col.darkened(0.35))
	_blob(Vector2(-s * 0.86, s * 0.22 + bob), s * 0.3, s * 0.34, col.lightened(0.12), col.darkened(0.28), s * 0.14, a, 12)
	_blob(Vector2(s * 0.86, s * 0.22 - bob), s * 0.3, s * 0.34, col.lightened(0.12), col.darkened(0.28), s * 0.14, a, 12)
	_blob(Vector2(0, s * 0.22 + bob), s * 0.78, s * 0.6, col.lightened(0.2), col.darkened(0.25), s * 0.16, a, 18)
	_line(Vector2(-s * 0.6, -s * 0.08 + bob), Vector2(s * 0.55, s * 0.45 + bob), _a(team, a), s * 0.16)
	_fill_ellipse(Vector2(-s * 0.55, s * 0.42 + bob), s * 0.14, s * 0.14, _a(COL_GOLD, a))
	var hc := Vector2(0, -s * 0.42 + bob)
	_blob(hc, s * 0.5, s * 0.42, col.lightened(0.26), col.darkened(0.02), s * 0.15, a, 14)
	_line(hc + Vector2(-s * 0.42, -s * 0.08), hc + Vector2(0, s * 0.02), _a(COL_OUTLINE, a), s * 0.12)
	_line(hc + Vector2(s * 0.42, -s * 0.08), hc + Vector2(0, s * 0.02), _a(COL_OUTLINE, a), s * 0.12)
	_eyes(hc + Vector2(-s * 0.2, s * 0.08), hc + Vector2(s * 0.2, s * 0.08), s * 0.11, a)
	_poly(PackedVector2Array([hc + Vector2(-s * 0.22, s * 0.26), hc + Vector2(-s * 0.32, s * 0.48), hc + Vector2(-s * 0.1, s * 0.3)]), Color("#f1f5f9"))
	_poly(PackedVector2Array([hc + Vector2(s * 0.22, s * 0.26), hc + Vector2(s * 0.32, s * 0.48), hc + Vector2(s * 0.1, s * 0.3)]), Color("#f1f5f9"))


func _draw_shade_art(s: float, col: Color, team: Color, anim_id: int, flip: float) -> void:
	var aa: float = 0.94
	var drift: float = sin(_anim * 3.0 + float(anim_id)) * s * 0.1
	var tail := PackedVector2Array([
		Vector2(-s * 0.52, s * 0.24 + drift), Vector2(s * 0.52, s * 0.24 - drift),
		Vector2(s * 0.3, s * 0.8 + drift), Vector2(0, s * 0.96), Vector2(-s * 0.32, s * 0.78 - drift),
	])
	_grad_poly(tail, _a(col.darkened(0.12), aa), _a(col, 0.18 * aa), 0.0, s * 0.96)
	_outline(tail, _a(COL_OUTLINE, aa), s * 0.12)
	# 兜帽糰子
	_blob(Vector2(0, -s * 0.12 + drift * 0.5), s * 0.72, s * 0.72, col.lightened(0.22), col.darkened(0.18), s * 0.14, aa, 18)
	_fill_ellipse(Vector2(-s * 0.26, -s * 0.44 + drift * 0.5), s * 0.2, s * 0.11, Color(1, 1, 1, 0.45 * aa), 12)
	var face := Vector2(0, -s * 0.08 + drift * 0.4)
	_blob(face, s * 0.46, s * 0.44, _a(Color("#5a4470"), aa), _a(CLAY_DARK, aa), s * 0.12, aa, 14)
	var glow: float = 0.7 + 0.3 * sin(_anim * 4.0 + float(anim_id))
	for e in [-1.0, 1.0]:
		var ep: Vector2 = face + Vector2(e * s * 0.18, -s * 0.02)
		_fill_ellipse(ep, s * 0.14, s * 0.12, _a(CLAY_BUTTER, glow * aa), 12)
		_fill_ellipse(ep + Vector2(-e * s * 0.03, -s * 0.03), s * 0.045, s * 0.045, _a(CLAY_CARD, glow * aa), 8)


func _draw_ram_art(s: float, col: Color, team: Color, anim_id: int, flip: float) -> void:
	var a: float = col.a
	var lurch: float = _mon_walk_signed(anim_id, 6.0) * s * 0.1
	# 白煙
	for i in range(3):
		var ph: float = fmod(_anim * 1.1 + float(i) * 0.33 + float(anim_id) * 0.1, 1.0)
		var sp := Vector2(-s * 0.95 - ph * s * 0.7, s * 0.2 - ph * s * 0.45)
		_fill_ellipse(sp, s * (0.14 + ph * 0.14), s * (0.12 + ph * 0.1), _a(CLAY_CARD, (1.0 - ph) * 0.75 * a), 12)
	# 牛油色底盤
	_grad_rrect(Rect2(-s * 0.95, s * 0.3, s * 1.9, s * 0.42), s * 0.2, col.lightened(0.3), col.darkened(0.12))
	_stroke_rrect(Rect2(-s * 0.95, s * 0.3, s * 1.9, s * 0.42), s * 0.2, _a(COL_OUTLINE, a), s * 0.13)
	# 珊瑚輪
	for i in range(2):
		var wx: float = -s * 0.62 if i == 0 else s * 0.62
		var wc := Vector2(wx, s * 0.74)
		_fill_ellipse(wc, s * 0.3, s * 0.3, _a(CLAY_ROSE, a), 16)
		_ring(wc, s * 0.3, _a(COL_OUTLINE, a), s * 0.12, 16)
		_fill_ellipse(wc, s * 0.13, s * 0.13, _a(CLAY_CREAM, a), 12)
		_fill_ellipse(wc, s * 0.05, s * 0.05, _a(CLAY_GOLDY, a), 10)
	# 奶油艙
	_grad_rrect(Rect2(-s * 0.42, -s * 0.34, s * 0.78, s * 0.66), s * 0.16, Color("#fff3d6"), Color("#ffe0a8"))
	_stroke_rrect(Rect2(-s * 0.42, -s * 0.34, s * 0.78, s * 0.66), s * 0.16, _a(COL_OUTLINE, a), s * 0.13)
	_line(Vector2(-s * 0.32, -s * 0.26), Vector2(-s * 0.1, -s * 0.26), Color(1, 1, 1, 0.65 * a), s * 0.08)
	_blob(Vector2(-s * 0.12, -s * 0.02), s * 0.23, s * 0.19, Color("#fffaf0"), Color("#ffe9b0"), s * 0.1, a, 12)
	_eyes(Vector2(-s * 0.19, -s * 0.02), Vector2(-s * 0.01, -s * 0.02), s * 0.07, a)
	# 撞桿
	var hx: float = s * 0.42 + lurch
	_grad_rrect(Rect2(hx, -s * 0.22, s * 0.8, s * 0.34), s * 0.14, Color("#fff3d6"), Color("#ffcf9e"))
	_stroke_rrect(Rect2(hx, -s * 0.22, s * 0.8, s * 0.34), s * 0.14, _a(COL_OUTLINE, a), s * 0.12)
	_blob(Vector2(hx + s * 0.82, -s * 0.05), s * 0.2, s * 0.25, Color("#ffe9b0"), Color("#ffb866"), s * 0.12, a, 12)
	_fill_ellipse(Vector2(hx + s * 0.58, -s * 0.1), s * 0.14, s * 0.08, Color(1, 1, 1, 0.55 * a), 10)


func _draw_shield_art(s: float, col: Color, team: Color, anim_id: int, flip: float) -> void:
	var bob: float = _mon_walk(anim_id, 7.0) * s * 0.1
	var step: float = _mon_walk_signed(anim_id, 7.0) * s * 0.25
	var a: float = col.a
	_blob(Vector2(-s * 0.3 + step * 0.4, s * 0.72), s * 0.22, s * 0.16, Color("#cfd9ea"), Color("#9fadc6"), s * 0.12, a, 12)
	_blob(Vector2(s * 0.3 - step * 0.4, s * 0.72), s * 0.22, s * 0.16, Color("#cfd9ea"), Color("#9fadc6"), s * 0.12, a, 12)
	# 灰藍身
	_blob(Vector2(0, s * 0.2 + bob), s * 0.56, s * 0.55, col.lightened(0.3), col.darkened(0.18), s * 0.14, a)
	# 頭盔糰子
	var hc := Vector2(flip * s * 0.06, -s * 0.36 + bob)
	_blob(hc, s * 0.52, s * 0.46, Color("#dfe7f3"), Color("#b9c6dc"), s * 0.14, a, 14)
	_fill_ellipse(hc + Vector2(-s * 0.2, -s * 0.22), s * 0.16, s * 0.08, Color(1, 1, 1, 0.55 * a), 12)
	_grad_rrect(Rect2(hc.x - s * 0.4, hc.y - s * 0.14, s * 0.8, s * 0.24), s * 0.1, Color("#8fa3c4"), Color("#6f84a8"))
	_stroke_rrect(Rect2(hc.x - s * 0.4, hc.y - s * 0.14, s * 0.8, s * 0.24), s * 0.1, _a(COL_OUTLINE, a), s * 0.1)
	_fill_ellipse(hc + Vector2(-s * 0.15, -s * 0.02), s * 0.07, s * 0.055, _a(CLAY_EYE, a))
	_fill_ellipse(hc + Vector2(s * 0.15, -s * 0.02), s * 0.07, s * 0.055, _a(CLAY_EYE, a))
	_fill_ellipse(hc + Vector2(-s * 0.13, -s * 0.04), s * 0.03, s * 0.025, _a(CLAY_CARD, a), 8)
	_fill_ellipse(hc + Vector2(s * 0.17, -s * 0.04), s * 0.03, s * 0.025, _a(CLAY_CARD, a), 8)
	# 頭盔頂羽
	_blob(hc + Vector2(0, -s * 0.48), s * 0.12, s * 0.2, Color("#c9e9fa"), Color("#9bd7f5"), s * 0.11, a, 12)
	# 天藍盾（前方）
	var sx: float = flip * s * 0.58
	var sh := PackedVector2Array([
		Vector2(sx - s * 0.42, s * 0.0), Vector2(sx + s * 0.42, s * 0.0), Vector2(sx + s * 0.38, s * 0.44),
		Vector2(sx + s * 0.2, s * 0.72), Vector2(sx, s * 0.86), Vector2(sx - s * 0.2, s * 0.72), Vector2(sx - s * 0.38, s * 0.44),
	])
	_grad_poly(sh, Color("#e0f3fc"), Color("#9bd7f5"), s * 0.0, s * 0.86)
	_outline(sh, _a(COL_OUTLINE, a), s * 0.13)
	_line(Vector2(sx, s * 0.08), Vector2(sx, s * 0.76), _a(CLAY_CARD, 0.9 * a), s * 0.1)
	_line(Vector2(sx - s * 0.3, s * 0.24), Vector2(sx + s * 0.3, s * 0.24), _a(CLAY_CARD, 0.9 * a), s * 0.1)
	_fill_ellipse(Vector2(sx, s * 0.26), s * 0.13, s * 0.13, _a(CLAY_BUTTER, a), 12)
	_ring(Vector2(sx, s * 0.26), s * 0.13, _a(COL_OUTLINE, a), s * 0.08, 12)
	_fill_ellipse(Vector2(sx - s * 0.2, s * 0.14), s * 0.1, s * 0.06, Color(1, 1, 1, 0.6 * a), 10)


func _draw_healer_art(s: float, col: Color, team: Color, anim_id: int, flip: float) -> void:
	var bob: float = _mon_walk(anim_id, 5.0) * s * 0.1
	var a: float = col.a
	var sx: float = -flip * s * 0.74
	# 杖（cocoa）+ 牛油燈
	_line(Vector2(sx, s * 0.86), Vector2(sx - flip * s * 0.08, -s * 0.72 + bob), _a(COL_OUTLINE, a), s * 0.14)
	_line(Vector2(sx, s * 0.86), Vector2(sx - flip * s * 0.08, -s * 0.72 + bob), _a(Color("#c9b8a8"), a), s * 0.05)
	var orb := Vector2(sx - flip * s * 0.08, -s * 0.86 + bob)
	_fill_ellipse(orb, s * 0.36 + 0.05 * s * sin(_anim * 4.0 + float(anim_id)), s * 0.36, _a(CLAY_BUTTER, 0.38 * a), 14)
	_blob(orb, s * 0.2, s * 0.2, Color("#fff3c8"), Color("#ffd166"), s * 0.12, a, 12)
	_fill_ellipse(orb + Vector2(-s * 0.06, -s * 0.07), s * 0.06, s * 0.05, Color(1, 1, 1, 0.8 * a), 8)
	# 粉紅斗篷身
	_blob(Vector2(0, s * 0.38 + bob * 0.4), s * 0.58, s * 0.5, col.lightened(0.28), col.darkened(0.18), s * 0.14, a, 16)
	_fill_ellipse(Vector2(0, s * 0.72 + bob * 0.4), s * 0.46, s * 0.12, _a(CLAY_ROSE, 0.55 * a), 12)
	# 圓拱兜帽
	var hc := Vector2(0, -s * 0.32 + bob)
	_blob(hc, s * 0.5, s * 0.48, col.lightened(0.38), col.lightened(0.05), s * 0.14, a, 16)
	_fill_ellipse(hc + Vector2(-s * 0.2, -s * 0.26), s * 0.16, s * 0.08, Color(1, 1, 1, 0.55 * a), 12)
	_fill_ellipse(hc + Vector2(0, s * 0.06), s * 0.33, s * 0.28, Color("#ffe6ea"))
	_ring(hc + Vector2(0, s * 0.06), s * 0.33, _a(COL_OUTLINE, 0.5 * a), s * 0.08, 14)
	# 奶油額帶
	_grad_rrect(Rect2(hc.x - s * 0.38, hc.y - s * 0.22, s * 0.76, s * 0.17), s * 0.08, Color("#fffaf0"), Color("#fff3da"))
	_stroke_rrect(Rect2(hc.x - s * 0.38, hc.y - s * 0.22, s * 0.76, s * 0.17), s * 0.08, _a(COL_OUTLINE, a), s * 0.09)
	_fill_ellipse(hc + Vector2(0, -s * 0.135), s * 0.07, s * 0.05, _a(CLAY_ROSE, a), 10)
	_eyes(hc + Vector2(-s * 0.13, s * 0.12), hc + Vector2(s * 0.13, s * 0.12), s * 0.09, a)


func _draw_bomber_art(s: float, col: Color, team: Color, anim_id: int, flip: float) -> void:
	var bob: float = _mon_walk(anim_id, 9.0) * s * 0.14
	var step: float = _mon_walk_signed(anim_id, 9.0) * s * 0.35
	var a: float = col.a
	_blob(Vector2(-s * 0.3 + step * 0.4, s * 0.72), s * 0.24, s * 0.17, col.lightened(0.1), col.darkened(0.25), s * 0.12, a, 12)
	_blob(Vector2(s * 0.3 - step * 0.4, s * 0.72), s * 0.24, s * 0.17, col.lightened(0.1), col.darkened(0.25), s * 0.12, a, 12)
	_blob(Vector2(0, s * 0.24 + bob * 0.4), s * 0.5, s * 0.48, col.lightened(0.15), col.darkened(0.25), s * 0.14, a)
	var hc := Vector2(flip * s * 0.05, -s * 0.32 + bob)
	_blob(hc, s * 0.56, s * 0.5, col.lightened(0.28), col.darkened(0.02), s * 0.14, a, 14)
	# 牛油頭帶
	var band_pts := PackedVector2Array([hc + Vector2(-s * 0.52, -s * 0.27), hc + Vector2(s * 0.52, -s * 0.27), hc + Vector2(s * 0.5, -s * 0.1), hc + Vector2(-s * 0.5, -s * 0.1)])
	_canvas.draw_colored_polygon(band_pts, _a(CLAY_BUTTER, a))
	_line(hc + Vector2(-flip * s * 0.45, -s * 0.2), hc + Vector2(-flip * s * 1.05, -s * 0.05), _a(CLAY_BUTTER, a), s * 0.13)
	_fill_ellipse(hc + Vector2(-s * 0.22, -s * 0.24), s * 0.16, s * 0.08, Color(1, 1, 1, 0.55 * a), 12)
	_eyes(hc + Vector2(-s * 0.2, 0.0), hc + Vector2(s * 0.2, 0.0), s * 0.14, a)
	var bc := Vector2(flip * s * 0.72, s * 0.08 + bob * 0.5)
	_fill_ellipse(bc, s * 0.42 + 0.05 * s * sin(_anim * 6.0), s * 0.42, _a(CLAY_DARK, a))
	_ring(bc, s * 0.42, _a(COL_OUTLINE, a), s * 0.1)
	_fill_ellipse(bc + Vector2(-s * 0.14, -s * 0.14), s * 0.12, s * 0.09, _a(Color("#6a5670"), a))
	_line(bc + Vector2(0, -s * 0.4), bc + Vector2(flip * s * 0.16, -s * 0.68), _a(CLAY_BUTTER, a), s * 0.09)
	var sp: float = 0.7 + 0.3 * sin(_anim * 14.0 + float(anim_id))
	var tip: Vector2 = bc + Vector2(flip * s * 0.18, -s * 0.72)
	_fill_ellipse(tip, s * 0.16 * sp, s * 0.16 * sp, _a(Color("#fbbf24"), a))
	_fill_ellipse(tip, s * 0.08, s * 0.08, _a(Color("#fff7cc"), a))


func _draw_berserker_art(s: float, col: Color, team: Color, anim_id: int, flip: float) -> void:
	var bob: float = _mon_walk(anim_id, 8.0) * s * 0.1
	var swing: float = _mon_walk_signed(anim_id, 8.0) * s * 0.25
	var a: float = col.a
	_blob(Vector2(-s * 0.36, s * 0.72), s * 0.26, s * 0.18, col.lightened(0.1), col.darkened(0.28), s * 0.12, a, 12)
	_blob(Vector2(s * 0.36, s * 0.72), s * 0.26, s * 0.18, col.lightened(0.1), col.darkened(0.28), s * 0.12, a, 12)
	for i in range(2):
		var side: float = -1.0 if i == 0 else 1.0
		var hx: float = side * s * 0.8
		_line(Vector2(hx * 0.72, s * 0.35), Vector2(hx, -s * 0.35 + side * swing), Color("#b98d68"), s * 0.14)
		var ac := Vector2(hx, -s * 0.4 + side * swing)
		var axe := PackedVector2Array([
			ac + Vector2(-s * 0.26, -s * 0.2), ac + Vector2(s * 0.3, -s * 0.34),
			ac + Vector2(s * 0.34, s * 0.06), ac + Vector2(-s * 0.12, s * 0.2),
		])
		_grad_poly(axe, Color("#e0f3fc"), Color("#9bd7f5"), ac.y - s * 0.34, ac.y + s * 0.2)
		_outline(axe, _a(COL_OUTLINE, a), s * 0.11)
	_blob(Vector2(0, s * 0.2 + bob), s * 0.62, s * 0.56, col.lightened(0.2), col.darkened(0.25), s * 0.15, a)
	_grad_rrect(Rect2(-s * 0.52, s * 0.34 + bob, s * 1.04, s * 0.17), s * 0.08, Color("#fff3d6"), Color("#ffe08a"))
	_stroke_rrect(Rect2(-s * 0.52, s * 0.34 + bob, s * 1.04, s * 0.17), s * 0.08, _a(COL_OUTLINE, a), s * 0.1)
	var hc := Vector2(0, -s * 0.38 + bob)
	_blob(hc, s * 0.5, s * 0.46, col.lightened(0.3), col.darkened(0.02), s * 0.14, a, 14)
	var helm := PackedVector2Array([hc + Vector2(-s * 0.52, -s * 0.08), hc + Vector2(0, -s * 0.62), hc + Vector2(s * 0.52, -s * 0.08)])
	_grad_poly(helm, Color("#fffaf0"), Color("#c9e9fa"), hc.y - s * 0.62, hc.y - s * 0.08)
	_outline(helm, _a(COL_OUTLINE, a), s * 0.12)
	_poly(PackedVector2Array([hc + Vector2(-s * 0.46, -s * 0.3), hc + Vector2(-s * 0.9, -s * 0.6), hc + Vector2(-s * 0.34, -s * 0.5)]), Color("#fff3da"))
	_poly(PackedVector2Array([hc + Vector2(s * 0.46, -s * 0.3), hc + Vector2(s * 0.9, -s * 0.6), hc + Vector2(s * 0.34, -s * 0.5)]), Color("#fff3da"))
	_line(hc + Vector2(-s * 0.3, -s * 0.02), hc + Vector2(-s * 0.08, s * 0.08), _a(COL_OUTLINE, a), s * 0.1)
	_line(hc + Vector2(s * 0.3, -s * 0.02), hc + Vector2(s * 0.08, s * 0.08), _a(COL_OUTLINE, a), s * 0.1)
	_eyes(hc + Vector2(-s * 0.18, s * 0.1), hc + Vector2(s * 0.18, s * 0.1), s * 0.1, a)


func _draw_colossus_art(s: float, col: Color, team: Color, anim_id: int, flip: float) -> void:
	var bob: float = _mon_walk(anim_id, 4.0) * s * 0.07
	var step: float = _mon_walk_signed(anim_id, 4.0) * s * 0.2
	var a: float = col.a
	var dark: Color = col.darkened(0.35)
	var l1 := _chamfer_pts(Rect2(-s * 0.58 + step * 0.3, s * 0.45, s * 0.42, s * 0.5), s * 0.1)
	var l2 := _chamfer_pts(Rect2(s * 0.16 - step * 0.3, s * 0.45, s * 0.42, s * 0.5), s * 0.1)
	_grad_poly(l1, col.lightened(0.05), dark, s * 0.45, s * 0.95)
	_outline(l1, _a(COL_OUTLINE, a), s * 0.12)
	_grad_poly(l2, col.lightened(0.05), dark, s * 0.45, s * 0.95)
	_outline(l2, _a(COL_OUTLINE, a), s * 0.12)
	var arm_l := _ellipse_pts(Vector2(-s * 0.88, s * 0.15 + bob), s * 0.34, s * 0.46, 10)
	var arm_r := _ellipse_pts(Vector2(s * 0.88, s * 0.15 - bob), s * 0.34, s * 0.46, 10)
	_grad_poly(arm_l, col.lightened(0.1), dark, -s * 0.3, s * 0.6)
	_outline(arm_l, _a(COL_OUTLINE, a), s * 0.12)
	_grad_poly(arm_r, col.lightened(0.1), dark, -s * 0.3, s * 0.6)
	_outline(arm_r, _a(COL_OUTLINE, a), s * 0.12)
	var torso := PackedVector2Array([
		Vector2(-s * 0.66, -s * 0.4 + bob), Vector2(s * 0.62, -s * 0.44 + bob),
		Vector2(s * 0.76, s * 0.12 + bob), Vector2(s * 0.52, s * 0.5 + bob),
		Vector2(-s * 0.52, s * 0.5 + bob), Vector2(-s * 0.76, s * 0.1 + bob),
	])
	_grad_poly(torso, col.lightened(0.18), dark, -s * 0.44, s * 0.5)
	_outline(torso, _a(COL_OUTLINE, a), s * 0.15)
	var glow: float = 0.65 + 0.35 * sin(_anim * 3.0 + float(anim_id))
	_fill_ellipse(Vector2(0, s * 0.06 + bob), s * 0.24, s * 0.24, _a(CLAY_SKY, 0.3 * glow))
	_diamond(Vector2(0, s * 0.06 + bob), s * 0.16, _a(CLAY_SKY, glow), _a(COL_OUTLINE, a))
	var head := _chamfer_pts(Rect2(-s * 0.34, -s * 0.82 + bob, s * 0.68, s * 0.46), s * 0.1)
	_grad_poly(head, col.lightened(0.22), col.darkened(0.18), -s * 0.82, -s * 0.36)
	_outline(head, _a(COL_OUTLINE, a), s * 0.13)
	_fill_ellipse(Vector2(-s * 0.14, -s * 0.6 + bob), s * 0.08, s * 0.05, Color(0.65, 0.95, 0.99, glow))
	_fill_ellipse(Vector2(s * 0.14, -s * 0.6 + bob), s * 0.08, s * 0.05, Color(0.65, 0.95, 0.99, glow))
	_line(Vector2(-s * 0.4, -s * 0.1 + bob), Vector2(-s * 0.2, s * 0.15 + bob), _a(COL_OUTLINE, 0.5 * a), s * 0.07)
	_fill_ellipse(Vector2(s * 0.42, -s * 0.34 + bob), s * 0.2, s * 0.1, _a(Color("#a6e07a"), 0.7 * a))


func _draw_warlord_art(s: float, col: Color, team: Color, anim_id: int, flip: float) -> void:
	var bob: float = _mon_walk(anim_id, 6.0) * s * 0.08
	var a: float = col.a
	var wave: float = sin(_anim * 4.0 + float(anim_id)) * s * 0.14
	var cape := PackedVector2Array([
		Vector2(-s * 0.35, -s * 0.3 + bob), Vector2(-s * 1.05, s * 0.1 + wave),
		Vector2(-s * 0.9, s * 0.8 + wave), Vector2(-s * 0.2, s * 0.72 + bob),
	])
	_grad_poly(cape, col.darkened(0.1), col.darkened(0.4), -s * 0.3, s * 0.8)
	_outline(cape, _a(COL_OUTLINE, a), s * 0.12)
	_blob(Vector2(-s * 0.3, s * 0.72), s * 0.26, s * 0.18, col.lightened(0.1), col.darkened(0.3), s * 0.12, a, 12)
	_blob(Vector2(s * 0.3, s * 0.72), s * 0.26, s * 0.18, col.lightened(0.1), col.darkened(0.3), s * 0.12, a, 12)
	_blob(Vector2(0, s * 0.16 + bob), s * 0.62, s * 0.62, col.lightened(0.22), col.darkened(0.3), s * 0.15, a, 18)
	_fill_ellipse(Vector2(0, s * 0.2 + bob), s * 0.22, s * 0.26, _a(COL_GOLD, a))
	_grad_rrect(Rect2(-s * 0.48, s * 0.34 + bob, s * 0.96, s * 0.16), s * 0.08, Color("#fff3d6"), Color("#ffe08a"))
	_stroke_rrect(Rect2(-s * 0.48, s * 0.34 + bob, s * 0.96, s * 0.16), s * 0.08, _a(COL_OUTLINE, a), s * 0.1)
	var hc := Vector2(0, -s * 0.45 + bob)
	_blob(hc, s * 0.44, s * 0.42, col.lightened(0.32), col.darkened(0.05), s * 0.14, a, 14)
	var crown := PackedVector2Array([
		hc + Vector2(-s * 0.42, -s * 0.28), hc + Vector2(-s * 0.46, -s * 0.78), hc + Vector2(-s * 0.2, -s * 0.5),
		hc + Vector2(0, -s * 0.88), hc + Vector2(s * 0.2, -s * 0.5), hc + Vector2(s * 0.46, -s * 0.78),
		hc + Vector2(s * 0.42, -s * 0.28),
	])
	_grad_poly(crown, Color("#fff3b0"), Color("#d9a13c"), hc.y - s * 0.88, hc.y - s * 0.28)
	_outline(crown, _a(COL_OUTLINE, a), s * 0.12)
	_fill_ellipse(hc + Vector2(0, -s * 0.62), s * 0.08, s * 0.08, _a(CLAY_ROSE, a))
	_eyes(hc + Vector2(-s * 0.16, s * 0.02), hc + Vector2(s * 0.16, s * 0.02), s * 0.1, a)
	_poly(PackedVector2Array([hc + Vector2(-s * 0.28, s * 0.2), hc + Vector2(s * 0.28, s * 0.2), hc + Vector2(0, s * 0.58)]), Color("#fff3da"))
	var bx: float = s * 0.85
	_line(Vector2(bx, s * 0.8), Vector2(bx, -s * 0.95), Color("#b98d68"), s * 0.12)
	_diamond(Vector2(bx, -s * 1.02), s * 0.14, _a(CLAY_CREAM, a), _a(COL_OUTLINE, a))
	var ban_wave: float = sin(_anim * 5.0 + float(anim_id)) * s * 0.1
	_poly(PackedVector2Array([
		Vector2(bx, -s * 0.88), Vector2(bx + s * 0.5, -s * 0.78 + ban_wave),
		Vector2(bx + s * 0.44, -s * 0.46 + ban_wave), Vector2(bx, -s * 0.56),
	]), _a(CLAY_ROSE, a))


func _draw_splitter_art(s: float, col: Color, team: Color, anim_id: int, flip: float) -> void:
	var a: float = col.a
	var wob: float = sin(_anim * 6.0 + float(anim_id)) * s * 0.12
	var hop: float = absf(sin(_anim * 5.0 + float(anim_id))) * s * 0.16
	var body := _ellipse_pts(Vector2(0, s * 0.3 - hop), s * 0.86 + wob * 0.5, s * 0.62 - wob * 0.3, 20)
	_grad_poly(body, col.lightened(0.3), col.darkened(0.25), -s * 0.4, s * 0.9)
	_outline(body, _a(COL_OUTLINE, a), s * 0.15)
	var lobe := _ellipse_pts(Vector2(flip * s * 0.55, s * 0.02 - hop * 0.5 + wob), s * 0.36, s * 0.3, 14)
	_grad_poly(lobe, col.lightened(0.4), col.darkened(0.05), -s * 0.3, s * 0.3)
	_outline(lobe, _a(COL_OUTLINE, a), s * 0.13)
	_fill_ellipse(Vector2(0, s * 0.38 - hop), s * 0.26, s * 0.18, _a(CLAY_BUTTER, 0.9 * a))
	_eyes(Vector2(-s * 0.28, s * 0.1 - hop), Vector2(s * 0.02, s * 0.14 - hop), s * 0.15, a)
	_eyes(Vector2(s * 0.48, -s * 0.02 - hop * 0.5 + wob), Vector2(flip * s * 0.66, -hop * 0.5 + wob), s * 0.09, a)
	_line(Vector2(-s * 0.16, s * 0.42 - hop), Vector2(s * 0.16, s * 0.42 - hop), _a(COL_OUTLINE, a), s * 0.1)
	for i in range(3):
		var ph: float = fmod(_anim * 0.8 + float(i) * 0.33 + float(anim_id) * 0.11, 1.0)
		_fill_ellipse(Vector2(-s * 0.5 + float(i) * s * 0.5, s * 0.5 - hop + ph * s * 0.5), s * 0.1, s * 0.12, _a(col.lightened(0.4), (1.0 - ph) * a))
	_fill_ellipse(Vector2(-flip * s * 0.95, s * 0.55), s * 0.22, s * 0.2, _a(col.lightened(0.15), a))
	_ring(Vector2(-flip * s * 0.95, s * 0.55), s * 0.22, _a(COL_OUTLINE, a), s * 0.1)


func _draw_swarm_art(s: float, col: Color, team: Color, anim_id: int, flip: float) -> void:
	var a: float = col.a
	var wig: float = sin(_anim * 14.0 + float(anim_id)) * s * 0.16
	for i in range(2):
		var side: float = -1.0 if i == 0 else 1.0
		_line(Vector2(0, s * 0.2), Vector2(side * s * 0.75 + wig * 0.4, s * 0.55), _a(col.lightened(0.35), 0.7 * a), s * 0.14)
	_blob(Vector2(wig * 0.2, s * 0.08), s * 0.6, s * 0.5, col.lightened(0.3), col.darkened(0.25), s * 0.13, a, 12)
	_line(Vector2(wig * 0.2, -s * 0.36), Vector2(wig * 0.2 + flip * s * 0.35, -s * 0.7), _a(COL_OUTLINE, a), s * 0.09)
	_fill_ellipse(Vector2(wig * 0.2, s * 0.15), s * 0.2, s * 0.15, _a(CLAY_BUTTER, 0.9 * a))
	_eyes(Vector2(-s * 0.2 + wig * 0.2, -s * 0.18), Vector2(s * 0.2 + wig * 0.2, -s * 0.18), s * 0.11, a)


func _draw_mossling_art(s: float, col: Color, team: Color, anim_id: int, flip: float) -> void:
	var a: float = col.a
	var bob: float = _mon_walk(anim_id, 4.0) * s * 0.08
	var squish: float = sin(_anim * 3.5 + float(anim_id)) * s * 0.05
	# 短腳
	_blob(Vector2(-s * 0.34, s * 0.7), s * 0.24, s * 0.16, Color("#a8e8d0"), Color("#7fc2a6"), s * 0.12, a, 12)
	_blob(Vector2(s * 0.34, s * 0.7), s * 0.24, s * 0.16, Color("#a8e8d0"), Color("#7fc2a6"), s * 0.12, a, 12)
	var bc := Vector2(0, s * 0.2 + bob)
	_blob(bc, s * 0.8 + squish, s * 0.64 - squish, col.lightened(0.3), col.darkened(0.12), s * 0.15, a, 20)
	# 三個苔球
	for i in range(3):
		var ang: float = -PI * 0.5 + (float(i) - 1.0) * 0.62
		var mp: Vector2 = bc + Vector2.from_angle(ang) * s * 0.6
		var rr: float = s * (0.32 if i == 1 else 0.27)
		_blob(mp, rr, rr * 0.9, Color("#c6f4e0"), Color("#8fdcbc"), s * 0.12, a, 14)
		_fill_ellipse(mp + Vector2(-rr * 0.3, -rr * 0.3), rr * 0.34, rr * 0.24, Color(1, 1, 1, 0.5 * a), 10)
	_fill_ellipse(bc + Vector2(-s * 0.26, -s * 0.16), s * 0.18, s * 0.11, Color(1, 1, 1, 0.5 * a), 12)
	_eyes(bc + Vector2(-s * 0.24, s * 0.08), bc + Vector2(s * 0.24, s * 0.08), s * 0.13, a)
	_line(bc + Vector2(-s * 0.1, s * 0.34), bc + Vector2(s * 0.1, s * 0.34), _a(CLAY_EYE, a), s * 0.08)
	for i in range(3):
		var ph: float = fmod(_anim * 0.8 + float(i) * 0.33 + float(anim_id) * 0.11, 1.0)
		_fill_ellipse(Vector2(-s * 0.5 + float(i) * s * 0.5, s * 0.45 + bob - ph * s * 0.8), s * 0.09, s * 0.09, _a(Color("#c6f4e0"), (1.0 - ph) * 0.85 * a), 10)


func _draw_bat_art(s: float, col: Color, team: Color, anim_id: int, flip: float) -> void:
	var a: float = col.a
	var flap: float = sin(_anim * 11.0 + float(anim_id) * 0.8)
	var wy: float = flap * s * 0.34
	# 兩圓翼
	for i in range(2):
		var side: float = -1.0 if i == 0 else 1.0
		var wc := Vector2(side * s * 0.7, -s * 0.05 - wy * 0.6)
		_blob(wc, s * 0.46, s * 0.42, Color("#e6ddff"), Color("#a48cec"), s * 0.13, a, 16)
		_fill_ellipse(wc + Vector2(side * s * 0.06, s * 0.08), s * 0.22, s * 0.18, _a(Color("#c3b2f2"), 0.9 * a), 12)
		_fill_ellipse(wc + Vector2(side * s * 0.14, -s * 0.16), s * 0.12, s * 0.07, Color(1, 1, 1, 0.5 * a), 10)
	var hc := Vector2(0, s * 0.02)
	# 耳
	for i in range(2):
		var side2: float = -1.0 if i == 0 else 1.0
		var ear: Vector2 = hc + Vector2(side2 * s * 0.24, -s * 0.44)
		_blob(ear, s * 0.15, s * 0.22, Color("#efe6ff"), Color("#c3b2f2"), s * 0.12, a, 12)
		_fill_ellipse(ear + Vector2(0, s * 0.04), s * 0.07, s * 0.12, _a(Color("#dcd0ff"), 0.9 * a), 10)
	# 薰衣草身
	_blob(hc, s * 0.38, s * 0.42, Color("#efe6ff"), Color("#dcd0ff"), s * 0.14, a, 16)
	_fill_ellipse(hc + Vector2(-s * 0.14, -s * 0.18), s * 0.12, s * 0.07, Color(1, 1, 1, 0.55 * a), 10)
	_eyes(hc + Vector2(-s * 0.14, s * 0.02), hc + Vector2(s * 0.14, s * 0.02), s * 0.1, a)
	_poly(PackedVector2Array([hc + Vector2(-s * 0.07, s * 0.18), hc + Vector2(-s * 0.035, s * 0.3), hc + Vector2(0, s * 0.18)]), _a(CLAY_CARD, a))
	_poly(PackedVector2Array([hc + Vector2(0, s * 0.18), hc + Vector2(s * 0.035, s * 0.3), hc + Vector2(s * 0.07, s * 0.18)]), _a(CLAY_CARD, a))


func _draw_gargoyle_art(s: float, col: Color, team: Color, anim_id: int, flip: float) -> void:
	var a: float = col.a
	var bob: float = sin(_anim * 3.0 + float(anim_id)) * s * 0.08
	var flap: float = sin(_anim * 5.0 + float(anim_id)) * s * 0.18
	for i in range(2):
		var side: float = -1.0 if i == 0 else 1.0
		var w := PackedVector2Array([
			Vector2(side * s * 0.3, -s * 0.25 + bob), Vector2(side * s * 1.25, -s * 0.55 + bob + flap),
			Vector2(side * s * 1.05, -s * 0.05 + bob - flap * 0.5), Vector2(side * s * 0.85, s * 0.2 + bob),
			Vector2(side * s * 0.55, s * 0.02 + bob), Vector2(side * s * 0.35, s * 0.28 + bob),
		])
		_grad_poly(w, col.lightened(0.2), col.darkened(0.35), -s * 0.6, s * 0.3)
		_outline(w, _a(COL_OUTLINE, a), s * 0.13)
		_line(Vector2(side * s * 0.45, -s * 0.28 + bob), Vector2(side * s * 1.0, -s * 0.4 + bob + flap * 0.6), _a(col.lightened(0.4), 0.6 * a), s * 0.08)
	_blob(Vector2(0, s * 0.2 + bob), s * 0.6, s * 0.62, col.lightened(0.18), col.darkened(0.3), s * 0.15, a, 16)
	_fill_ellipse(Vector2(0, s * 0.32 + bob), s * 0.24, s * 0.2, _a(CLAY_LAV, 0.85 * a))
	var hc := Vector2(0, -s * 0.42 + bob)
	var head := _chamfer_pts(Rect2(hc.x - s * 0.42, hc.y - s * 0.38, s * 0.84, s * 0.74), s * 0.16)
	_grad_poly(head, col.lightened(0.28), col.darkened(0.15), hc.y - s * 0.38, hc.y + s * 0.36)
	_outline(head, _a(COL_OUTLINE, a), s * 0.14)
	_poly(PackedVector2Array([hc + Vector2(-s * 0.36, -s * 0.28), hc + Vector2(-s * 0.62, -s * 0.85), hc + Vector2(-s * 0.14, -s * 0.38)]), col.darkened(0.2))
	_poly(PackedVector2Array([hc + Vector2(s * 0.36, -s * 0.28), hc + Vector2(s * 0.62, -s * 0.85), hc + Vector2(s * 0.14, -s * 0.38)]), col.darkened(0.2))
	var glow: float = 0.7 + 0.3 * sin(_anim * 4.0 + float(anim_id))
	_fill_ellipse(hc + Vector2(-s * 0.17, -s * 0.02), s * 0.09, s * 0.06, _a(CLAY_BUTTER, glow * a))
	_fill_ellipse(hc + Vector2(s * 0.17, -s * 0.02), s * 0.09, s * 0.06, _a(CLAY_BUTTER, glow * a))
	_fill_ellipse(hc + Vector2(-s * 0.17, -s * 0.02), s * 0.035, s * 0.035, _a(CLAY_EYE, glow * a), 8)
	_fill_ellipse(hc + Vector2(s * 0.17, -s * 0.02), s * 0.035, s * 0.035, _a(CLAY_EYE, glow * a), 8)
	_line(hc + Vector2(-s * 0.16, s * 0.2), hc + Vector2(s * 0.16, s * 0.2), _a(COL_OUTLINE, a), s * 0.09)


func _draw_assassin_art(s: float, col: Color, team: Color, anim_id: int, flip: float) -> void:
	var a: float = col.a
	var bob: float = _mon_walk(anim_id, 11.0) * s * 0.1
	var step: float = _mon_walk_signed(anim_id, 11.0) * s * 0.5
	for i in range(2):
		var ph: float = fmod(_anim * 0.9 + float(i) * 0.5 + float(anim_id) * 0.1, 1.0)
		_fill_ellipse(Vector2(-flip * s * (0.6 + ph * 0.5), s * 0.55 - ph * s * 0.3), s * 0.32 * (1.0 - ph * 0.5), s * 0.2, _a(col.lightened(0.4), (1.0 - ph) * 0.35 * a))
	_line(Vector2(-s * 0.12, s * 0.42), Vector2(-s * 0.2 + step * 0.4, s * 0.92), col.darkened(0.3), s * 0.2)
	_line(Vector2(s * 0.12, s * 0.42), Vector2(s * 0.2 - step * 0.4, s * 0.92), col.darkened(0.3), s * 0.2)
	var cloak := PackedVector2Array([
		Vector2(-s * 0.4, -s * 0.3 + bob), Vector2(s * 0.4, -s * 0.3 + bob),
		Vector2(s * 0.56, s * 0.62 + bob), Vector2(0, s * 0.78 + bob), Vector2(-s * 0.56, s * 0.62 + bob),
	])
	_grad_poly(cloak, col.lightened(0.22), col.darkened(0.35), -s * 0.3, s * 0.8)
	_outline(cloak, _a(COL_OUTLINE, a), s * 0.14)
	_line(Vector2(-flip * s * 0.15, s * 0.05 + bob), Vector2(flip * s * 0.3, s * 0.62 + bob), _a(CLAY_LAV, 0.95 * a), s * 0.15)
	var hc := Vector2(flip * s * 0.05, -s * 0.44 + bob)
	var hood := PackedVector2Array([
		hc + Vector2(-s * 0.42, s * 0.28), hc + Vector2(-s * 0.34, -s * 0.42), hc + Vector2(0, -s * 0.66),
		hc + Vector2(s * 0.34, -s * 0.42), hc + Vector2(s * 0.42, s * 0.28), hc + Vector2(0, s * 0.12),
	])
	_grad_poly(hood, col.lightened(0.28), col.darkened(0.12), hc.y - s * 0.66, hc.y + s * 0.28)
	_outline(hood, _a(COL_OUTLINE, a), s * 0.13)
	_fill_ellipse(hc + Vector2(0, s * 0.02), s * 0.26, s * 0.2, _a(CLAY_DARK, a))
	var glow: float = 0.75 + 0.25 * sin(_anim * 6.0 + float(anim_id))
	_fill_ellipse(hc + Vector2(-s * 0.12, 0.0), s * 0.07, s * 0.045, _a(CLAY_BUTTER, glow * a))
	_fill_ellipse(hc + Vector2(s * 0.12, 0.0), s * 0.07, s * 0.045, _a(CLAY_BUTTER, glow * a))
	for i in range(2):
		var side: float = -1.0 if i == 0 else 1.0
		var base := Vector2(side * s * 0.72, s * 0.12 + bob + side * step * 0.25)
		_line(base, base + Vector2(side * s * 0.18, -s * 0.62), Color("#c9e9fa"), s * 0.1)
		_line(base, base + Vector2(-side * s * 0.12, s * 0.14), Color("#b98d68"), s * 0.11)


func _draw_immortal_art(s: float, col: Color, team: Color, anim_id: int, flip: float) -> void:
	var a: float = col.a
	var bob: float = sin(_anim * 2.2 + float(anim_id)) * s * 0.1
	var glow: float = 0.6 + 0.4 * sin(_anim * 3.0 + float(anim_id))
	_fill_ellipse(Vector2(0, bob), s * 1.35, s * 1.45, _a(Color("#e9d5ff"), 0.14 * glow * a))
	var robe := PackedVector2Array([
		Vector2(-s * 0.5, -s * 0.05 + bob), Vector2(s * 0.5, -s * 0.05 + bob),
		Vector2(s * 0.78, s * 0.86), Vector2(0, s * 0.98), Vector2(-s * 0.78, s * 0.86),
	])
	_grad_poly(robe, col.lightened(0.2), col.darkened(0.32), -s * 0.1, s * 1.0)
	_outline(robe, _a(COL_OUTLINE, a), s * 0.14)
	_line(Vector2(-s * 0.32, bob), Vector2(-s * 0.5, s * 0.84), _a(CLAY_LAV, 0.85 * a), s * 0.12)
	_line(Vector2(s * 0.32, bob), Vector2(s * 0.5, s * 0.84), _a(CLAY_LAV, 0.85 * a), s * 0.12)
	var chest := _chamfer_pts(Rect2(-s * 0.36, -s * 0.15 + bob, s * 0.72, s * 0.62), s * 0.12)
	_grad_poly(chest, col.lightened(0.42), col.darkened(0.05), -s * 0.15, s * 0.5)
	_outline(chest, _a(COL_OUTLINE, a), s * 0.12)
	_diamond(Vector2(0, s * 0.18 + bob), s * 0.18, _a(CLAY_BUTTER, glow * a), _a(COL_OUTLINE, a))
	var hc := Vector2(0, -s * 0.44 + bob)
	_blob(hc, s * 0.36, s * 0.4, col.lightened(0.5), col.lightened(0.05), s * 0.13, a, 14)
	_fill_ellipse(hc + Vector2(-s * 0.13, -s * 0.02), s * 0.075, s * 0.06, _a(Color("#a5f3fc"), glow * a))
	_fill_ellipse(hc + Vector2(s * 0.13, -s * 0.02), s * 0.075, s * 0.06, _a(Color("#a5f3fc"), glow * a))
	_ring(hc + Vector2(0, -s * 0.56), s * 0.34, _a(Color("#fff3b0"), (0.65 + 0.35 * glow) * a), s * 0.11)
	for i in range(4):
		var ang: float = _anim * 0.9 + float(i) * TAU / 4.0
		var sp := Vector2(cos(ang) * s * 1.05, sin(ang) * s * 0.9 - s * 0.1 + bob)
		_diamond(sp, s * 0.11, _a(Color("#f5f3ff"), 0.8 * a), _a(COL_OUTLINE, 0.4 * a))


func _draw_dragon_art(s: float, col: Color, team: Color, anim_id: int, flip: float) -> void:
	var a: float = col.a
	var bob: float = sin(_anim * 2.8 + float(anim_id)) * s * 0.1
	var flap: float = sin(_anim * 4.5 + float(anim_id)) * s * 0.42
	for i in range(2):
		var side: float = -1.0 if i == 0 else 1.0
		var w := PackedVector2Array([
			Vector2(side * s * 0.3, -s * 0.4 + bob), Vector2(side * s * 1.35, -s * 1.0 + bob - flap),
			Vector2(side * s * 1.15, -s * 0.35 + bob - flap * 0.45), Vector2(side * s * 1.25, s * 0.1 + bob - flap * 0.2),
			Vector2(side * s * 0.9, -s * 0.1 + bob), Vector2(side * s * 0.85, s * 0.35 + bob),
			Vector2(side * s * 0.4, s * 0.08 + bob),
		])
		_grad_poly(w, col.lightened(0.25), col.darkened(0.4), -s * 1.1, s * 0.4)
		_outline(w, _a(COL_OUTLINE, a), s * 0.14)
		_line(Vector2(side * s * 0.45, -s * 0.42 + bob), Vector2(side * s * 1.15, -s * 0.78 + bob - flap * 0.8), _a(Color("#fde68a"), 0.55 * a), s * 0.09)
	var tail := PackedVector2Array([
		Vector2(-flip * s * 0.25, s * 0.25 + bob), Vector2(-flip * s * 1.15, s * 0.42 + bob + sin(_anim * 3.0 + float(anim_id)) * s * 0.16),
		Vector2(-flip * s * 1.45, s * 0.78 + bob), Vector2(-flip * s * 0.82, s * 0.62 + bob), Vector2(-flip * s * 0.2, s * 0.56 + bob),
	])
	_grad_poly(tail, col.lightened(0.12), col.darkened(0.35), s * 0.2, s * 0.85)
	_outline(tail, _a(COL_OUTLINE, a), s * 0.13)
	_blob(Vector2(0, s * 0.16 + bob), s * 0.72, s * 0.68, col.lightened(0.22), col.darkened(0.35), s * 0.16, a, 18)
	_fill_ellipse(Vector2(0, s * 0.34 + bob), s * 0.36, s * 0.28, _a(CLAY_BUTTER, 0.8 * a))
	_line(Vector2(-s * 0.2, s * 0.22 + bob), Vector2(s * 0.2, s * 0.22 + bob), _a(Color("#fde68a"), 0.6 * a), s * 0.09)
	var neck := Vector2(flip * s * 0.48, -s * 0.32 + bob)
	_line(Vector2(flip * s * 0.2, -s * 0.05 + bob), neck, col.darkened(0.12), s * 0.34)
	var hc := Vector2(flip * s * 0.78, -s * 0.5 + bob)
	var head := PackedVector2Array([
		hc + Vector2(-s * 0.38, -s * 0.16), hc + Vector2(s * 0.22, -s * 0.34), hc + Vector2(s * 0.58, -s * 0.12),
		hc + Vector2(s * 0.42, s * 0.18), hc + Vector2(-s * 0.2, s * 0.24), hc + Vector2(-s * 0.42, s * 0.06),
	])
	_grad_poly(head, col.lightened(0.3), col.darkened(0.2), hc.y - s * 0.34, hc.y + s * 0.24)
	_outline(head, _a(COL_OUTLINE, a), s * 0.14)
	_line(hc + Vector2(-s * 0.18, -s * 0.24), hc + Vector2(-s * 0.62, -s * 0.72), Color("#fff3da"), s * 0.14)
	_line(hc + Vector2(s * 0.08, -s * 0.3), hc + Vector2(-s * 0.2, -s * 0.86), Color("#fff3da"), s * 0.12)
	var glow: float = 0.7 + 0.3 * sin(_anim * 5.0 + float(anim_id))
	_fill_ellipse(hc + Vector2(s * 0.12, -s * 0.06), s * 0.1, s * 0.065, _a(Color("#fde047"), glow * a))
	for i in range(3):
		var ph: float = fmod(_anim * 1.6 + float(i) * 0.33 + float(anim_id) * 0.12, 1.0)
		var fp: Vector2 = hc + Vector2(flip * (s * 0.62 + ph * s * 0.5), s * 0.08 - ph * s * 0.25)
		_fill_ellipse(fp, s * 0.13 * (1.0 - ph * 0.6), s * 0.1 * (1.0 - ph * 0.6), _a(Color("#fb923c"), (1.0 - ph) * 0.8 * a))


func _draw_titan_art(s: float, col: Color, team: Color, anim_id: int, flip: float) -> void:
	var a: float = col.a
	var bob: float = _mon_walk(anim_id, 3.2) * s * 0.06
	var step: float = _mon_walk_signed(anim_id, 3.2) * s * 0.2
	var dark: Color = col.darkened(0.45)
	for i in range(2):
		var side: float = -1.0 if i == 0 else 1.0
		var lr := _chamfer_pts(Rect2(side * s * 0.46 - s * 0.24 - step * 0.3 * (1.0 if i == 0 else -1.0), s * 0.38, s * 0.48, s * 0.6), s * 0.1)
		_grad_poly(lr, col.lightened(0.1), dark, s * 0.38, s * 0.98)
		_outline(lr, _a(COL_OUTLINE, a), s * 0.13)
	for i in range(2):
		var side2: float = -1.0 if i == 0 else 1.0
		_blob(Vector2(side2 * s * 0.94, -s * 0.12 + bob), s * 0.42, s * 0.44, col.lightened(0.25), dark, s * 0.14, a, 14)
		_fill_ellipse(Vector2(side2 * s * 0.94, -s * 0.12 + bob), s * 0.16, s * 0.16, _a(CLAY_BUTTER, 0.9 * a))
		_line(Vector2(side2 * s * 0.9, s * 0.15 + bob), Vector2(side2 * s * 1.0, s * 0.62 + bob), col.darkened(0.25), s * 0.3)
		_fill_ellipse(Vector2(side2 * s * 1.0, s * 0.68 + bob), s * 0.24, s * 0.22, col.lightened(0.12))
		_ring(Vector2(side2 * s * 1.0, s * 0.68 + bob), s * 0.24, _a(COL_OUTLINE, a), s * 0.11)
	var torso := PackedVector2Array([
		Vector2(-s * 0.72, -s * 0.42 + bob), Vector2(s * 0.72, -s * 0.42 + bob),
		Vector2(s * 0.84, s * 0.12 + bob), Vector2(s * 0.56, s * 0.52 + bob),
		Vector2(-s * 0.56, s * 0.52 + bob), Vector2(-s * 0.84, s * 0.12 + bob),
	])
	_grad_poly(torso, col.lightened(0.24), dark, -s * 0.5, s * 0.55)
	_outline(torso, _a(COL_OUTLINE, a), s * 0.16)
	var glow: float = 0.65 + 0.35 * sin(_anim * 3.2 + float(anim_id))
	_fill_ellipse(Vector2(0, s * 0.05 + bob), s * 0.3, s * 0.3, _a(CLAY_BUTTER, 0.32 * glow * a))
	_diamond(Vector2(0, s * 0.05 + bob), s * 0.2, _a(CLAY_BUTTER, glow * a), _a(COL_OUTLINE, a))
	var hc := Vector2(0, -s * 0.66 + bob)
	var head := _chamfer_pts(Rect2(hc.x - s * 0.34, hc.y - s * 0.3, s * 0.68, s * 0.56), s * 0.12)
	_grad_poly(head, col.lightened(0.28), col.darkened(0.2), hc.y - s * 0.3, hc.y + s * 0.26)
	_outline(head, _a(COL_OUTLINE, a), s * 0.14)
	_line(hc + Vector2(-s * 0.24, -s * 0.14), hc + Vector2(-s * 0.52, -s * 0.5), col.lightened(0.35), s * 0.14)
	_line(hc + Vector2(s * 0.24, -s * 0.14), hc + Vector2(s * 0.52, -s * 0.5), col.lightened(0.35), s * 0.14)
	_fill_ellipse(hc + Vector2(-s * 0.14, 0.0), s * 0.085, s * 0.06, _a(Color("#fde047"), glow * a))
	_fill_ellipse(hc + Vector2(s * 0.14, 0.0), s * 0.085, s * 0.06, _a(Color("#fde047"), glow * a))
	var hx: float = flip * s * 1.28
	_line(Vector2(hx, s * 0.72), Vector2(hx, -s * 0.62 + bob), Color("#b98d68"), s * 0.17)
	var ram_c := Vector2(hx, -s * 0.72 + bob)
	_blob(ram_c, s * 0.34, s * 0.3, col.lightened(0.2), col.darkened(0.3), s * 0.13, a, 12)
	_fill_ellipse(ram_c + Vector2(-flip * s * 0.12, -s * 0.1), s * 0.1, s * 0.08, _a(Color("#fde047"), glow * a))


# ---------------------------------------------------------------------------
# 特效 / 粒子 / 飄字
# ---------------------------------------------------------------------------
func _draw_bolt(from: Vector2, to: Vector2, col: Color, w: float, segs: int, seed_val: int, jitter_frac: float = 0.32) -> void:
	var d: Vector2 = to - from
	var nrm := Vector2(-d.y, d.x).normalized()
	var pts := PackedVector2Array([from])
	for i in range(1, segs):
		var f: float = float(i) / float(segs)
		var jitter: float = (_hash(seed_val * 31 + i, 7) - 0.5) * jitter_frac * d.length()
		pts.append(from + d * f + nrm * jitter)
	pts.append(to)
	_canvas.draw_polyline(pts, col, w, true)


func _clamp_fx_y(p: Vector2, half_h: float) -> Vector2:
	return Vector2(p.x, maxf(p.y, GameData.LANE_Y + 4.0 + half_h))


func _size_scale(target_r: float) -> float:
	return lerpf(0.65, 1.0, clampf((target_r - 9.0) / 23.0, 0.0, 1.0))


func _arc_pos(from: Vector2, to: Vector2, u: float, amp: float) -> Vector2:
	return from.lerp(to, u) + Vector2(0, -amp * 4.0 * u * (1.0 - u))


func _draw_effects(effects: Array) -> void:
	var shot_count: int = 0
	var casts: Dictionary = {}
	for e in effects:
		if str(e.get("kind", "shot")) != "shot":
			continue
		shot_count += 1
		var tt: String = str(e.get("tower_type", "arrow"))
		var cid: int = int(e.get("cast_id", -1))
		if (tt == "flame" or tt == "tesla") and cid >= 0:
			if not casts.has(cid):
				casts[cid] = []
			casts[cid].append(e)
	var lod: int = 0
	if shot_count > 56:
		lod = 2
	elif shot_count > 32:
		lod = 1
	var seen_casts: Dictionary = {}
	for e in effects:
		var dur: float = float(e.get("dur", 0.2))
		var t: float = clampf(float(e.get("t", 0.0)) / maxf(0.0001, dur), 0.0, 1.0)
		var kind: String = str(e.get("kind", "shot"))
		if kind == "ring":
			var r: float = float(e.get("radius", 20.0)) * (0.35 + 0.65 * t)
			var col: Color = e.get("color", Color.WHITE)
			var w: float = maxf(1.0, float(e.get("width", 2.5)) * (1.0 - t * 0.6))
			_ring(e.get("pos", Vector2.ZERO), r, _a(col, (1.0 - t) * 0.8), w)
		elif kind == "shot":
			var ttype: String = str(e.get("tower_type", "arrow"))
			var cid: int = int(e.get("cast_id", -1))
			if (ttype == "flame" or ttype == "tesla"):
				if cid >= 0:
					if seen_casts.has(cid):
						continue
					seen_casts[cid] = true
					var evs: Array = casts.get(cid, [e])
					evs.sort_custom(func(a, b): return int(a.get("order", 0)) < int(b.get("order", 0)))
					if ttype == "flame":
						_draw_flame_cast(evs, lod)
					else:
						_draw_tesla_cast(evs, lod)
				elif ttype == "flame":
					_draw_flame_cast([e], lod)
				else:
					_draw_tesla_cast([e], lod)
			else:
				_draw_shot_effect(e, lod)
		elif kind == "portal":
			var pp: Vector2 = e.get("pos", Vector2.ZERO)
			_ring(pp, 10.0 + 44.0 * t, _a(Color("#ffd9a6"), (1.0 - t) * 0.85), maxf(1.0, 3.2 - 1.8 * t))
			_ring(pp, 4.0 + 26.0 * t, _a(CLAY_CREAM, (1.0 - t) * 0.75), 2.0)
			for k in range(6):
				var ang: float = float(k) * TAU / 6.0 + t * 3.0
				var q: Vector2 = pp + Vector2(cos(ang), sin(ang) * 0.72) * (10.0 + 34.0 * t)
				var dot_col: Color = CLAY_ORANGE if k % 2 == 0 else CLAY_CREAM
				_fill_ellipse(q, 3.2 * (1.0 - t) + 1.0, 3.2 * (1.0 - t) + 1.0, _a(dot_col, 1.0 - t), 10)
			_sparkle(pp + Vector2(0, -18.0 * t), 5.0 * (1.0 - t) + 1.0, _a(Color("#ffd9a6"), 0.9 * (1.0 - t)))


func _muzzle_rays(from: Vector2, dir: Vector2, col: Color, core: Color, fade: float, n: int, len_min: float, len_max: float, spread: float, seed_i: int) -> void:
	var base: float = dir.angle()
	for i in range(n):
		var ha: float = _hash(seed_i * 13 + i, 3)
		var ang: float = base + (ha * 2.0 - 1.0) * spread
		var dv := Vector2(cos(ang), sin(ang))
		var ln: float = (len_min + (len_max - len_min) * _hash(seed_i + i, 7)) * (0.6 + 0.4 * fade)
		_sparkle(from + dv * ln, 2.6 + 1.8 * fade, _a(col.lightened(0.2), 0.9 * fade))
	_fill_ellipse(from, 2.6 + 1.8 * fade, 2.6 + 1.8 * fade, _a(core, 0.95 * fade), 10)


func _draw_muzzle(from: Vector2, dir: Vector2, col: Color, core: Color, mf: float, ttype: String, seed_i: int, fx: Dictionary) -> void:
	var fade: float = clampf(1.0 - mf, 0.0, 1.0)
	if fade <= 0.0:
		return
	var side := Vector2(-dir.y, dir.x)
	match ttype:
		"sniper":
			for i in range(2):
				var off: Vector2 = side * (4.0 if i == 0 else -4.0)
				_line(from + off, from + off + dir * (14.0 + 4.0 * mf), _a(Color("#ffd6da"), 0.85 * fade), 2.2)
			_fill_ellipse(from, 5.0 + 2.0 * fade, 5.0 + 2.0 * fade, _a(core, 0.95 * fade), 12)
		"cannon":
			var reach: float = 14.0 * (0.6 + 0.4 * fade)
			var cone := PackedVector2Array([from + side * 2.5, from + dir * reach + side * 6.0, from + dir * reach - side * 6.0, from - side * 2.5])
			_poly(cone, _a(col, 0.85 * fade))
			_fill_ellipse(from + side * 5.0, 3.0 + 1.5 * fade, 3.0 + 1.5 * fade, _a(Color("#c9b8a8"), 0.4 * fade), 10)
			_fill_ellipse(from, 4.0, 4.0, _a(core, 0.9 * fade), 10)
		"venom":
			for i in range(2):
				var ang: float = dir.angle() + (0.55 if i == 0 else -0.55)
				var p: Vector2 = from + Vector2(cos(ang), sin(ang)) * 6.0 * (0.7 + 0.3 * fade)
				_fill_ellipse(p, 2.6, 2.6, _a(col, 0.9 * fade), 10)
			_fill_ellipse(from, 4.0 * (0.8 + 0.4 * fade), 4.0 * (0.8 + 0.4 * fade), _a(core, 0.9 * fade), 10)
		"frost":
			for i in range(3):
				var ang: float = dir.angle() + (float(i) - 1.0) * 0.5
				var p: Vector2 = from + Vector2(cos(ang), sin(ang)) * (10.0 * (0.5 + 0.5 * fade))
				_diamond(p, 3.0 * (0.5 + 0.5 * fade), _a(Color("#fff3da"), 0.9 * fade), Color(0, 0, 0, 0))
		"twin":
			_line(from, from + dir * 8.0, _a(col.lightened(0.3), 0.9 * fade), 2.2)
			_ring(from, 3.0 + 2.0 * fade, _a(core, 0.85 * fade), 1.6, 14)
		"watcher":
			_ring(from, 7.0 + 3.0 * (1.0 - fade), _a(col.lightened(0.2), 0.85 * fade), 1.8, 14)
			_fill_ellipse(from, 2.5, 2.5, _a(core, 0.9 * fade), 10)
		"flame":
			var cone2 := PackedVector2Array([from + side * 3.0, from + dir * 10.0 + side * 1.5, from + dir * 10.0 - side * 1.5, from - side * 3.0])
			_poly(cone2, _a(col, 0.8 * fade))
			_fill_ellipse(from + dir * 3.0, 3.0, 3.0, _a(core, 0.9 * fade), 10)
		"tesla":
			for i in range(2):
				var ang: float = dir.angle() + (0.6 if i == 0 else -0.6)
				var ep: Vector2 = from + Vector2(cos(ang), sin(ang)) * 10.0
				_draw_bolt(from, ep, _a(col, 0.9 * fade), 2.2, 3, seed_i + i, 0.15)
			_fill_ellipse(from, 3.0, 3.0, _a(core, 0.95 * fade), 10)
		"arrow":
			_muzzle_rays(from, dir, col, core, fade, 3, 8.0, 12.0, 1.0, seed_i)
		_:
			_muzzle_rays(from, dir, col, core, fade, 3, 8.0, 8.0, 1.0, seed_i)


func _draw_flight_body(p: Vector2, from: Vector2, to: Vector2, u: float, dir: Vector2, side: Vector2, fx: Dictionary, col: Color, core: Color, amp: float, seed_i: int, ttype: String, lod: int) -> void:
	match ttype:
		"arrow":
			_line(p - dir * 22.0, p - dir * 4.0, _a(col, 0.35 * (1.0 - u * 0.5)), 2.0)
			var fe := PackedVector2Array([p - dir * 17.0, p - dir * 13.0 + side * 4.0, p - dir * 10.5, p - dir * 13.0 - side * 4.0])
			_poly(fe, _a(CLAY_ORANGE, 0.95))
			_outline(fe, _a(COL_OUTLINE, 0.85), 1.2)
			_line(p - dir * 15.0, p - dir * 3.0, _a(COL_OUTLINE, 0.85), 3.2)
			_line(p - dir * 14.0, p - dir * 3.0, _a(col, 1.0), 2.0)
			var head := PackedVector2Array([p + dir * 7.0, p - dir * 5.0 + side * 3.5, p - dir * 5.0 - side * 3.5])
			_poly(head, col.lightened(0.15))
			_outline(head, _a(COL_OUTLINE, 0.85), 1.5)
			_line(p - dir * 4.0, p + dir * 4.5, _a(core, 0.95), 1.8)
		"twin":
			_line(p - dir * 20.0, p - dir * 5.0, _a(col, 0.4), 2.2)
			var dm := PackedVector2Array([p + dir * 6.0, p + side * 3.0, p - dir * 6.0, p - side * 3.0])
			_poly(dm, col)
			_outline(dm, _a(COL_OUTLINE, 0.85), 1.5)
			_line(p - dir * 4.0, p + dir * 4.0, _a(core, 1.0), 2.2)
		"frost":
			_line(p - dir * 18.0, p - dir * 5.0, _a(col, 0.32), 2.2)
			if lod == 0:
				for i in range(2):
					var su: float = clampf(u - 0.10 * float(i + 1), 0.0, 1.0)
					var sp: Vector2 = from.lerp(to, su) + side * (4.0 if i == 0 else -4.0)
					_diamond(sp, 2.4, _a(Color("#9bd7f5"), 0.75 * (1.0 - u)), Color(0, 0, 0, 0))
			var hex := PackedVector2Array([
				p + dir * 8.0, p + dir * 3.0 + side * 3.0, p - dir * 5.0 + side * 3.0,
				p - dir * 8.0, p - dir * 5.0 - side * 3.0, p + dir * 3.0 - side * 3.0,
			])
			_poly(hex, col.lightened(0.1))
			_outline(hex, _a(COL_OUTLINE, 0.9), 1.2)
			_line(p - dir * 5.0, p + dir * 5.0, _a(core, 1.0), 2.0)
		"watcher":
			if lod == 0:
				_line(_clamp_fx_y(from, 2.0), p, _a(CLAY_LAV, 0.3), 1.5)
			_fill_ellipse(p, 6.6, 6.6, _a(COL_OUTLINE, 0.85), 12)
			_fill_ellipse(p, 5.0, 5.0, col, 12)
			_ring(p, 8.0, _a(Color("#dcd0ff"), 0.9), 1.6, 16)
			_fill_ellipse(p, 2.25, 2.25, core, 10)
		"cannon":
			var ball_p: Vector2 = _clamp_fx_y(p, 7.0)
			if lod == 0:
				_fill_ellipse(Vector2(ball_p.x, to.y + 12.0), 10.0, 4.0, _a(CLAY_SHADOW, 0.3), 10)
				for i in range(3):
					var su: float = clampf(u - 0.12 * float(i + 1), 0.0, 1.0)
					if su <= 0.0:
						continue
					var sp: Vector2 = _arc_pos(from, to, su, amp) + side * (float(i) - 1.0) * 3.0
					_fill_ellipse(sp, 4.0 - 0.7 * float(i), 4.0 - 0.7 * float(i), _a(Color("#c9b8a8"), 0.3 * (1.0 - 0.25 * float(i))), 10)
			_fill_ellipse(ball_p, 7.5, 7.5, _a(COL_OUTLINE, 0.85), 12)
			_fill_ellipse(ball_p, 6.5, 6.5, fx["shell"], 12)
			_ring(ball_p, 5.6, _a(CLAY_BUTTER, 0.95), 2.0, 16)
			_fill_ellipse(ball_p + Vector2(-1.8, -1.8), 2.2, 2.2, core, 10)
		"venom":
			if lod == 0:
				_fill_ellipse(Vector2(p.x, to.y + 12.0), 10.0, 4.0, _a(CLAY_SHADOW, 0.3), 10)
				for i in range(2):
					var ui: float = clampf(u - 0.10 * float(i + 1), 0.0, 1.0)
					var dp: Vector2 = _clamp_fx_y(_arc_pos(from, to, ui, amp) + Vector2(0, 46.0 * (u - ui)), 4.0)
					_fill_ellipse(dp, 3.2, 3.2, col, 10)
					_fill_ellipse(dp + Vector2(-0.9, -0.9), 1.3, 1.3, core, 8)
			_line(p - dir * 18.0, p - dir * 5.0, _a(col, 0.3), 1.5)
			var vp: Vector2 = _clamp_fx_y(p, 7.0)
			_fill_ellipse(vp, 7.4, 7.4, _a(COL_OUTLINE, 0.85), 12)
			_fill_ellipse(vp, 6.0, 6.0, col, 12)
			_fill_ellipse(vp + Vector2(-1.8, -1.8), 2.2, 2.2, core, 10)
		_:
			_line(p - dir * 20.0, p - dir * 5.0, _a(col, 0.35), 2.0)
			_fill_ellipse(p, 7.4, 7.4, _a(COL_OUTLINE, 0.85), 12)
			_fill_ellipse(p, 5.0, 5.0, Color("#ffffff"), 12)
			_ring(p, 8.0, _a(col, 0.95), 1.6, 16)


func _draw_shot_effect(e: Dictionary, lod: int) -> void:
	var from: Vector2 = e.get("from", Vector2.ZERO)
	var to: Vector2 = e.get("to", Vector2.ZERO)
	var ttype: String = str(e.get("tower_type", "arrow"))
	var fx: Dictionary = GameData.shot_fx(ttype)
	var col: Color = fx["color"]
	var core: Color = fx["core"]
	var dur: float = float(e.get("dur", fx["dur"]))
	var travel: float = dur * float(fx["tf"])
	var impact_dur: float = maxf(0.02, float(fx["impact"]))
	var t_sec: float = float(e.get("t", 0.0))
	var target_r: float = float(e.get("target_r", 15.0))
	var r_eff: float = float(fx["r_max"]) * _size_scale(target_r)
	var seed_i: int = int(e.get("seed", 1))
	var missed: bool = bool(e.get("missed", false))
	var miss_t: float = float(e.get("miss_t", 0.0))
	var d: Vector2 = to - from
	var dist: float = maxf(1.0, d.length())
	var dir: Vector2 = d / dist
	var side := Vector2(-dir.y, dir.x)
	if missed:
		var u_miss: float = clampf((t_sec - miss_t) / 0.05, 0.0, 1.0)
		var fade_m: float = 1.0 - u_miss
		if fade_m > 0.0:
			var pm: Vector2 = _clamp_fx_y(to, 8.0)
			_fill_ellipse(pm, 8.0 + 3.0 * u_miss, 8.0 + 3.0 * u_miss, _a(Color("#b9c6dc"), 0.32 * fade_m), 10)
			_fill_ellipse(pm, 5.0 * fade_m + 1.0, 5.0 * fade_m + 1.0, _a(col, 0.85 * fade_m), 10)
		return
	if t_sec < float(fx.get("muzzle_dur", 0.05)) and lod == 0:
		_draw_muzzle(_clamp_fx_y(from, 4.0), dir, col, core, t_sec / float(fx.get("muzzle_dur", 0.05)), ttype, seed_i, fx)
	if ttype == "sniper":
		var front_u: float = clampf(t_sec / 0.04, 0.0, 1.0)
		var head: Vector2 = from.lerp(to, front_u)
		var beam_a: float = 1.0
		if t_sec >= travel:
			beam_a = clampf(1.0 - (t_sec - travel) / 0.08, 0.0, 1.0)
		if beam_a > 0.0:
			var fa: Vector2 = _clamp_fx_y(from, 3.0)
			var ha: Vector2 = _clamp_fx_y(head, 5.0)
			_line(fa, ha, _a(CLAY_ROSE, 0.4 * beam_a), 7.0)
			_line(fa, ha, _a(Color("#ffd6da"), 0.8 * beam_a), 4.0)
			_line(fa, ha, _a(CLAY_CARD, beam_a), 2.5)
			if t_sec < travel:
				_fill_ellipse(ha, 8.0, 8.0, _a(CLAY_ROSE, 0.4 * beam_a), 12)
				_fill_ellipse(ha, 5.0, 5.0, _a(CLAY_CARD, beam_a), 12)
	if t_sec < travel:
		var u: float = clampf(t_sec / maxf(0.0001, travel), 0.0, 1.0)
		var amp: float = 0.0
		var p: Vector2
		if fx.has("arc"):
			var arc: Array = fx["arc"]
			amp = clampf(dist * float(arc[0]), float(arc[1]), float(arc[2]))
			p = _arc_pos(from, to, u, amp)
		else:
			p = from.lerp(to, u)
		if ttype == "watcher":
			p += side * sin(u * TAU) * 4.0
		p = _clamp_fx_y(p, 10.0)
		if ttype != "sniper":
			_draw_flight_body(p, from, to, u, dir, side, fx, col, core, amp, seed_i, ttype, lod)
	else:
		var k: float = clampf((t_sec - travel) / impact_dur, 0.0, 1.0)
		var center: Vector2 = _clamp_fx_y(to, minf(r_eff * 0.5, 18.0))
		_draw_shot_impact(center, col, k, seed_i, ttype, r_eff, dir, side, lod)


func _draw_impact_sparks(center: Vector2, col: Color, fade: float, k: float, seed_i: int, ttype: String, r_eff: float, dir: Vector2, n: int) -> void:
	var p_prog: float = 1.0 - pow(1.0 - minf(1.0, k / 0.35), 2.0)
	var directional: bool = ttype == "arrow" or ttype == "twin" or ttype == "frost" or ttype == "watcher" or ttype == "sniper"
	var base_ang: float = dir.angle()
	var cone: float = 0.61 if ttype == "sniper" else 1.05
	var radial_from: int = int(ceil(float(n) * 0.8))
	for i in range(n):
		var ha: float = _hash(seed_i * 17 + i, 5)
		var hb: float = _hash(seed_i * 31 + i, 9)
		var ang: float
		if directional and i < radial_from:
			ang = base_ang + (ha * 2.0 - 1.0) * cone
		else:
			ang = TAU * (float(i) / float(maxi(1, n)) + (ha - 0.5) * 0.35)
		var sd := Vector2(cos(ang), sin(ang))
		var reach: float = r_eff * (0.75 + 0.55 * hb) * p_prog
		if reach < 2.0:
			continue
		var tip: Vector2 = center + sd * reach
		if i % 2 == 0:
			_sparkle(tip, 3.2 + 2.2 * fade, _a(Color("#fff3c8"), fade * 0.95))
		var crumb_cols: Array = [Color("#ffd166"), Color("#ff9f43"), Color("#ff7d87"), Color("#9bd7f5"), Color("#c3b2f2"), CLAY_CARD]
		var crumb_col: Color = crumb_cols[(seed_i + i) % crumb_cols.size()]
		var crumb_p: Vector2 = center + sd * reach * 0.78 + Vector2(0, 3.0 * k * k)
		_fill_ellipse(crumb_p, 1.8 + 1.6 * fade, 1.8 + 1.6 * fade, _a(crumb_col, fade * 0.9), 8)


func _draw_shot_impact(center: Vector2, col: Color, k: float, seed_i: int, ttype: String, r_eff: float, dir: Vector2, side: Vector2, lod: int) -> void:
	if k >= 1.0:
		return
	var fade: float = pow(1.0 - k, 1.6)
	var ring_r: float = r_eff * (0.35 + 0.65 * (1.0 - (1.0 - k) * (1.0 - k)))
	_ring(center, ring_r, _a(col.lightened(0.35), fade * 0.9), maxf(1.2, 2.4 * fade + 0.6), 20)
	var core_r: float = clampf(r_eff * 0.36, 6.0, 13.0) * pow(1.0 - k, 0.8)
	if core_r > 0.3:
		_fill_ellipse(center, core_r * 1.18, core_r * 1.18, _a(CLAY_CREAM, minf(1.0, fade * 1.15)), 12)
		_fill_ellipse(center, core_r * 0.72, core_r * 0.72, _a(Color("#ffffff"), fade), 12)
	if fade < 0.15:
		return
	if ttype == "cannon":
		_ring(center, r_eff * (0.22 + 0.62 * k), _a(Color("#fff4d6"), fade * 0.6), maxf(1.0, 2.2 * fade), 20)
		if lod == 0:
			_ring(center + Vector2(0, 12.0), 86.0 * (0.6 + 0.4 * k), _a(Color("#ffd08a"), 0.20 * fade), 1.4, 28)
	if ttype == "watcher":
		_ring(center, r_eff * (0.5 + 0.5 * k), _a(Color("#dcd0ff"), fade * 0.6), 1.6, 16)
	if ttype == "venom" and lod == 0:
		_fill_ellipse(center + Vector2(0, 10.0), 20.0 * (0.6 + 0.4 * k), 9.0 * (0.6 + 0.4 * k), _a(Color("#a6e07a"), 0.32 * fade), 12)
	if lod < 2:
		var n: int = 4
		match ttype:
			"arrow": n = 5
			"twin": n = 4
			"frost": n = 6
			"watcher": n = 8
			"tesla": n = 5
			"sniper": n = 6
			"cannon": n = 8
			"venom": n = 6
			"flame": n = 3
		if lod == 1:
			n = mini(4, n)
		if n > 0:
			_draw_impact_sparks(center, col, fade, k, seed_i, ttype, r_eff, dir, n)
	match ttype:
		"arrow":
			for i in range(2):
				var fa: float = dir.angle() + PI + (0.5 if i == 0 else -0.5)
				var fd := Vector2(cos(fa), sin(fa))
				var fp: Vector2 = center + fd * r_eff * 0.5 * k
				_line(fp, fp + fd * 5.0, _a(CLAY_ORANGE, fade * 0.85), 2.0)
		"frost":
			for i in range(6):
				var ang: float = dir.angle() + (float(i) - 2.5) / 2.5 * 1.1
				var fp2: Vector2 = center + Vector2(cos(ang), sin(ang)) * r_eff * (0.45 + 0.55 * k)
				_diamond(fp2, (3.5 + 1.5 * _hash(seed_i + i, 17)) * fade + 0.4, _a(Color("#fff3da"), fade), Color(0, 0, 0, 0))
			var cross: float = 4.0 * (1.0 - k * 0.5)
			_line(center + Vector2(-cross, 0), center + Vector2(cross, 0), _a(Color("#ffffff"), fade), 2.0)
			_line(center + Vector2(0, -cross), center + Vector2(0, cross), _a(Color("#ffffff"), fade), 2.0)
		"watcher":
			for i in range(8):
				var wa: float = TAU * float(i) / 8.0 + _hash(seed_i + i, 41) * 0.3
				var wd := Vector2(cos(wa), sin(wa))
				var r0: float = r_eff * 0.4 + 6.0 * k
				_line(center + wd * r0, center + wd * (r0 + 6.0 + 4.0 * _hash(seed_i + i, 43)), _a(Color("#dcd0ff"), fade * 0.85), 1.8)
		"tesla":
			for i in range(5):
				var ta: float = TAU * (float(i) / 5.0 + _hash(seed_i, i + 51) * 0.4)
				var tp: Vector2 = center + Vector2(cos(ta), sin(ta)) * r_eff * (0.35 + 0.6 * k)
				var mid: Vector2 = center.lerp(tp, 0.5) + Vector2(-sin(ta), cos(ta)) * 4.0 * (0.5 + _hash(seed_i + i, 59))
				_line(center.lerp(tp, 0.3), mid, _a(Color("#ffd166"), fade), 2.0)
				_line(mid, tp, _a(Color("#fff6d6"), fade), 1.6)
		"sniper":
			var prog: float = 0.55 + 0.45 * k
			_line(center - dir * r_eff * 1.3 * prog, center + dir * r_eff * 1.3 * prog, _a(CLAY_CARD, fade), maxf(1.0, 2.4 * fade))
			_line(center - side * r_eff * 0.72 * prog, center + side * r_eff * 0.72 * prog, _a(Color("#ffd6da"), fade * 0.9), maxf(1.0, 2.0 * fade))
		"cannon":
			if lod < 2:
				for i in range(4):
					var ca: float = TAU * (float(i) / 4.0 + _hash(seed_i, i + 21) * 0.3)
					var cp: Vector2 = center + Vector2(cos(ca), sin(ca)) * r_eff * 0.55 * k
					_fill_ellipse(cp, 5.5 * fade + 1.0, 5.5 * fade + 1.0, _a(Color("#c9b8a8"), fade * 0.6), 10)
		"venom":
			if lod < 2:
				for i in range(6):
					var va: float = TAU * (float(i) / 6.0 + _hash(seed_i, i + 41) * 0.35)
					var vp: Vector2 = center + Vector2(cos(va), sin(va)) * r_eff * (0.25 + 0.75 * k) + Vector2(0, 6.0 * k * k)
					_fill_ellipse(vp, 3.4 * fade + 0.8, 3.4 * fade + 0.8, _a(Color("#a6e07a"), fade * 0.9), 10)
		"flame":
			if lod < 2:
				for i in range(3):
					var ea: float = TAU * (float(i) / 3.0 + _hash(seed_i, i + 61) * 0.35)
					var ep: Vector2 = center + Vector2(cos(ea), sin(ea) * 0.8) * r_eff * (0.2 + 0.7 * k) + Vector2(0, -8.0 * k)
					_fill_ellipse(ep, 4.2 * fade + 0.8, 4.6 * fade + 0.8, _a(CLAY_ORANGE, fade * 0.8), 10)
					_fill_ellipse(ep + Vector2(0, -1.5), 2.2 * fade + 0.5, 2.4 * fade + 0.5, _a(Color("#fff3c4"), fade * 0.9), 10)


func _draw_flame_cast(evs: Array, lod: int) -> void:
	if evs.is_empty():
		return
	var e0: Dictionary = evs[0]
	var fx: Dictionary = GameData.shot_fx("flame")
	var col: Color = fx["color"]
	var core: Color = fx["core"]
	var travel: float = float(fx["dur"]) * float(fx["tf"])
	var stagger: float = float(fx.get("stagger", 0.015))
	var impact_dur: float = maxf(0.02, float(fx["impact"]))
	var t_sec: float = float(e0.get("t", 0.0))
	var muzzle: Vector2 = _clamp_fx_y(e0.get("from", Vector2.ZERO), 4.0)
	var seed_i: int = int(e0.get("seed", 1))
	var pr: float = clampf(t_sec / maxf(0.001, travel), 0.0, 1.0)
	if t_sec < travel:
		var pulse_r: float = 20.0 + (158.4 - 20.0) * pr
		var pulse_fade: float = 1.0 - pr
		_ring(muzzle, pulse_r, _a(col, 0.55 * (0.35 + 0.65 * pulse_fade)), 2.4, 24)
		if lod == 0:
			_fill_ellipse(muzzle, 6.0, 6.0, _a(Color("#fff3c4"), 0.8 * pulse_fade), 10)
	if t_sec < float(fx.get("muzzle_dur", 0.05)) and lod == 0:
		var dir0: Vector2 = ((evs[0].get("to", muzzle) as Vector2) - muzzle).normalized()
		if dir0.length_squared() < 0.01:
			dir0 = Vector2.RIGHT
		_draw_muzzle(muzzle, dir0, col, core, t_sec / float(fx.get("muzzle_dur", 0.05)), "flame", seed_i, fx)
	var target_evs: Array = evs.duplicate()
	if lod == 2 and target_evs.size() > 4:
		target_evs.sort_custom(func(a, b):
			return (a.get("to", muzzle) as Vector2).distance_squared_to(muzzle) < (b.get("to", muzzle) as Vector2).distance_squared_to(muzzle))
		target_evs = target_evs.slice(0, 4)
	for e in target_evs:
		var from: Vector2 = _clamp_fx_y(e.get("from", muzzle), 4.0)
		var to: Vector2 = _clamp_fx_y(e.get("to", muzzle), 6.0)
		var order_i: int = int(e.get("order", 0))
		var local_delay: float = stagger * float(mini(order_i, 3))
		var e_t: float = float(e.get("t", t_sec))
		var u: float = clampf((e_t - local_delay) / maxf(0.001, travel), 0.0, 1.0)
		var dv: Vector2 = to - from
		var dir: Vector2 = dv.normalized()
		if dir.length_squared() < 0.01:
			dir = Vector2.RIGHT
		var perp := Vector2(-dir.y, dir.x)
		if u > 0.0:
			var p_end: Vector2 = from.lerp(to, u)
			var tongue := PackedVector2Array([from + perp * 5.0, p_end + perp * 2.0, p_end - perp * 2.0, from - perp * 5.0])
			_poly(tongue, _a(col, 0.72))
			if lod < 2:
				var inner := PackedVector2Array([from + perp * 2.8, p_end + perp * 1.1, p_end - perp * 1.1, from - perp * 2.8])
				_poly(inner, _a(core, 0.9))
				_line(from, p_end, _a(Color("#fff3c4"), 0.9), 1.6)
		if not bool(e.get("missed", false)):
			var hit_at: float = travel + local_delay
			if e_t >= hit_at:
				var k: float = clampf((e_t - hit_at) / impact_dur, 0.0, 1.0)
				var target_r: float = float(e.get("target_r", 15.0))
				var r_eff: float = float(fx["r_max"]) * _size_scale(target_r)
				_draw_shot_impact(to, col, k, seed_i + order_i * 7, "flame", r_eff, dir, perp, lod)


func _draw_tesla_segment(a: Vector2, b: Vector2, col: Color, core: Color, alpha: float, seed_val: int, lod: int) -> void:
	var dd: Vector2 = b - a
	var ln: float = dd.length()
	if ln < 0.5 or alpha <= 0.01:
		return
	var nrm: Vector2 = Vector2(-dd.y, dd.x) / ln
	var segs: int = maxi(4, int(ln / 18.0))
	var jitter_amp: float = 0.15 * (ln / float(segs))
	var pts := PackedVector2Array([a])
	for i in range(1, segs):
		var f: float = float(i) / float(segs)
		var j: float = (_hash(seed_val * 31 + i, 7) - 0.5) * 2.0 * jitter_amp
		pts.append(a + dd * f + nrm * j)
	pts.append(b)
	_canvas.draw_polyline(pts, _a(col, 0.9 * alpha), 4.5, true)
	_canvas.draw_polyline(pts, _a(core, alpha), 1.8, true)
	if lod == 0 and segs >= 2:
		var ddir: Vector2 = dd / ln
		for i in range(1, segs):
			var ha: float = _hash(seed_val * 17 + i, 23)
			var hb: float = _hash(seed_val * 13 + i, 29)
			var bp: Vector2 = pts[i]
			var side_sign: float = 1.0 if ha > 0.5 else -1.0
			var bdir: Vector2 = (nrm * side_sign + ddir * (0.3 + 0.4 * hb)).normalized()
			_sparkle(bp + bdir * (8.0 + 6.0 * hb), 2.4 + 1.6 * hb, _a(core, 0.9 * alpha))


func _draw_tesla_cast(evs: Array, lod: int) -> void:
	if evs.is_empty():
		return
	var fx: Dictionary = GameData.shot_fx("tesla")
	var col: Color = fx["color"]
	var core: Color = fx["core"]
	var dur: float = float(fx["dur"])
	var hop_delay: float = float(fx.get("hop_delay", 0.035))
	var impact_dur: float = maxf(0.02, float(fx["impact"]))
	var t_sec: float = float(evs[0].get("t", 0.0))
	var seed_i: int = int(evs[0].get("seed", 1))
	var muzzle: Vector2 = _clamp_fx_y(evs[0].get("from", Vector2.ZERO), 5.0)
	var step_i: int = int(floor(t_sec * 30.0)) / 2
	var flick: float = 0.85 + 0.15 * _hash(step_i + seed_i * 7, 13)
	var end_fade: float = clampf((dur - t_sec) / 0.06, 0.0, 1.0)
	if t_sec < float(fx.get("muzzle_dur", 0.05)) and lod == 0:
		var dir0: Vector2 = ((evs[0].get("to", muzzle) as Vector2) - muzzle).normalized()
		if dir0.length_squared() < 0.01:
			dir0 = Vector2.RIGHT
		for i in range(2):
			var ang: float = dir0.angle() + (0.6 if i == 0 else -0.6)
			var ep: Vector2 = muzzle + Vector2(cos(ang), sin(ang)) * 10.0
			_draw_bolt(muzzle, ep, _a(col, 0.9), 2.2, 3, seed_i + i, 0.15)
		_fill_ellipse(muzzle, 4.0, 4.0, _a(core, 0.95), 10)
	var nodes: Array = [muzzle]
	for i in range(evs.size()):
		var e: Dictionary = evs[i]
		var e_t: float = float(e.get("t", t_sec))
		var seg_start: float = float(i) * hop_delay
		if e_t < seg_start:
			break
		var target: Vector2 = _clamp_fx_y(e.get("to", muzzle), 6.0)
		var seg_end: Vector2 = target
		var u: float = clampf((e_t - seg_start) / maxf(0.001, hop_delay), 0.0, 1.0)
		if u < 1.0:
			seg_end = nodes[i].lerp(target, u)
		_draw_tesla_segment(nodes[i], seg_end, col, core, flick * end_fade * 0.9, seed_i + i * 11, lod)
		if u >= 1.0:
			nodes.append(target)
			if not bool(e.get("missed", false)):
				var hit_at: float = float(i + 1) * hop_delay
				if e_t >= hit_at:
					var k: float = clampf((e_t - hit_at) / impact_dur, 0.0, 1.0)
					var target_r: float = float(e.get("target_r", 15.0))
					var r_eff: float = float(fx["r_max"]) * _size_scale(target_r)
					var dir_i: Vector2 = (target - nodes[i]).normalized()
					if dir_i.length_squared() < 0.01:
						dir_i = Vector2.RIGHT
					_draw_shot_impact(target, col, k, seed_i + i * 7, "tesla", r_eff, dir_i, Vector2(-dir_i.y, dir_i.x), lod)
		else:
			break


func _draw_particles(particles: Array) -> void:
	for p in particles:
		var dur: float = float(p.get("dur", 0.5))
		var tt: float = float(p.get("t", 0.0))
		var t: float = clampf(tt / maxf(0.0001, dur), 0.0, 1.0)
		var col: Color = p.get("color", Color.WHITE)
		var pos: Vector2 = p.get("pos", Vector2.ZERO) + p.get("vel", Vector2.ZERO) * tt + Vector2(0, 40.0 * tt * tt)
		var r: float = maxf(0.5, float(p.get("size", 3.0)) * (1.0 - t))
		_fill_ellipse(pos, r, r, _a(col, 1.0 - t), 10)


func _draw_floaters(floaters: Array) -> void:
	for f in floaters:
		var dur: float = float(f.get("dur", 0.9))
		var t: float = clampf(float(f.get("t", 0.0)) / maxf(0.0001, dur), 0.0, 1.0)
		var pos: Vector2 = f.get("pos", Vector2.ZERO) + Vector2(0, -34.0 * t)
		var col: Color = f.get("color", COL_GOLD)
		var size: int = int(f.get("size", 14))
		var txt: String = str(f.get("text", ""))
		_text_center(txt, pos + Vector2(-1.5, 0), size, _a(COL_OUTLINE, (1.0 - t * 0.7) * 0.9))
		_text_center(txt, pos + Vector2(1.5, 0), size, _a(COL_OUTLINE, (1.0 - t * 0.7) * 0.9))
		_text_center(txt, pos + Vector2(0, 1.5), size, _a(COL_OUTLINE, (1.0 - t * 0.7) * 0.9))
		_text_center(txt, pos, size, _a(col, 1.0 - t * t))
