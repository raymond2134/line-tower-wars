class_name BattleView
extends RefCounted
## 新玩法（Line Tower Wars 式 4 營環形對戰）嘅場地繪圖。
## 美術沿用本 project 自己嘅 3/4 視角手繪／程序風格：
## 箭塔用 Blender sprite，其餘 11 種塔同 12 種怪獸用程序繪圖。

const COL_OUTLINE := Color("#0b0f1a")
const COL_GOLD := Color("#ffd166")
const COL_TEXT := Color("#e8edf7")
const SPRITE_DIR := "res://assets/sprites/"
const GRUNT_SPRITE_FPS := 9.0
const GRUNT_SCALE := 0.19
const GRUNT_ANCHOR := Vector2(116.4, 186.7)
const TOWER_SPRITE_SCALE := 0.25
const TOWER_SPRITE_ANCHOR := Vector2(107.9, 190.3)
const CREEP_RADIUS := GameData.MONSTER_RADIUS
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
	var cam: float = clampf(float(st.get("camera_x", 0.0)), 0.0, float(GameData.SCROLL_MAX))
	_base_xform = Transform2D(0.0, Vector2.ONE, 0.0, Vector2(-cam, 0.0))
	_cur_xform = _base_xform
	canvas.draw_set_transform(_base_xform.origin, 0.0, Vector2.ONE)
	if _font == null:
		_font = _load_font()
	var lane_i: int = int(st.get("active_lane", 0))
	var lane: Simulation.LaneState = sim.state.lanes[lane_i]
	var team: Color = GameData.faction_color(lane.owner)
	var lane_rect := Rect2(GameData.LANE_X, GameData.LANE_Y, GameData.LANE_W, GameData.LANE_H)
	canvas.draw_rect(lane_rect, Color("#0b1020"))
	_draw_backdrop(lane_i, team)
	_draw_tiles(lane, team)
	if bool(st.get("show_heat", false)):
		_draw_heat(lane)
	if bool(st.get("show_grid", false)):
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
	canvas.draw_rect(lane_rect, GameData.COL_BORDER, false, 2.0)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_base_xform = Transform2D.IDENTITY
	_cur_xform = Transform2D.IDENTITY
	_canvas = null
	_sim = null
	_viewer_id = ""
	_tower_skins = {}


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
		var col: Color = Color(def2.get("color", "#e8edf7")).lerp(team, 0.22)
		var k: float = minf(rect.size.x / 36.0, rect.size.y / 36.0)
		var origin_b: Vector2 = rect.position + rect.size * 0.5 + Vector2(0, 5.0 * k)
		_base_xform = Transform2D(0.0, Vector2(k, k), 0.0, origin_b)
		_cur_xform = _base_xform
		canvas.draw_set_transform(origin_b, 0.0, Vector2(k, k))
		_fill_ellipse(Vector2(0, 11.0), 13.0, 4.0, Color(0.04, 0.06, 0.1, 0.35))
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
		canvas.draw_rect(cr, Color("#0d1526"))
		var inner: Rect2 = cr.grow(-2.0)
		canvas.draw_rect(inner, Color("#1b2740").lerp(team, 0.12))
		var cw: float = inner.size.x / float(GameData.COLS)
		var ch: float = inner.size.y / float(GameData.ROWS)
		for row in range(GameData.ROWS):
			for col in range(GameData.COLS):
				if lane.blocked[GameData.grid_idx(col, row)] == 1:
					canvas.draw_rect(Rect2(inner.position.x + col * cw, inner.position.y + row * ch, ceilf(cw), ceilf(ch)), Color(0.78, 0.84, 0.96, 0.78))
		var pts: PackedVector2Array = _path_points(lane)
		if pts.size() >= 2:
			var mp := PackedVector2Array()
			for p in pts:
				var fx: float = (p.x - GameData.LANE_X) / float(GameData.LANE_W)
				var fy: float = (p.y - GameData.LANE_Y) / float(GameData.LANE_H)
				mp.append(inner.position + Vector2(fx * inner.size.x, fy * inner.size.y))
			canvas.draw_polyline(mp, _a(team, 0.55), 1.4, true)
		for tw in sim.state.towers:
			if tw.lane != i:
				continue
			var tp := Vector2(inner.position.x + (float(tw.col) + 0.5) * cw, inner.position.y + (float(tw.row) + 0.5) * ch)
			canvas.draw_rect(Rect2(tp - Vector2(1.6, 1.6), Vector2(3.2, 3.2)), COL_GOLD)
		for m in sim.state.monsters:
			if not m.alive or m.lane != i:
				continue
			if not sim.is_visible_to(m, viewer_id):
				continue
			var mp2 := Vector2(inner.position.x + m.x * cw, inner.position.y + m.y * ch)
			canvas.draw_circle(mp2, 1.7, GameData.faction_color(m.owner).lightened(0.2))
		var bp := Vector2(inner.position.x + (float(GameData.EXIT.x) + 0.5) * cw, inner.position.y + (float(GameData.EXIT.y) + 0.5) * ch)
		canvas.draw_circle(bp, 3.0, team)
		var pp := Vector2(inner.position.x + (float(GameData.ENTRY.x) + 0.5) * cw, inner.position.y + (float(GameData.ENTRY.y) + 0.5) * ch)
		canvas.draw_circle(pp, 2.6, GameData.faction_color(GameData.FACTIONS[(i + 3) % 4]["id"]))
		if i == active_lane and (float(GameData.LANE_W) > float(GameData.VIEW_W)):
			var fx0: float = clampf(camera_x / float(GameData.LANE_W), 0.0, 1.0)
			var fx1: float = clampf((camera_x + float(GameData.VIEW_W)) / float(GameData.LANE_W), 0.0, 1.0)
			var vf := Rect2(inner.position.x + fx0 * inner.size.x, inner.position.y, maxf(2.0, (fx1 - fx0) * inner.size.x), inner.size.y)
			canvas.draw_rect(vf, Color(1, 1, 1, 0.92), false, 1.4)
		if player != null and not player.alive:
			canvas.draw_rect(cr, Color(0, 0, 0, 0.55))
			canvas.draw_line(cr.position + Vector2(6, 6), cr.end - Vector2(6, 6), Color("#ff6b6b"), 2.0)
		if i == active_lane:
			canvas.draw_rect(cr, COL_TEXT, false, 2.0)
		else:
			canvas.draw_rect(cr, GameData.COL_BORDER, false, 1.0)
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
		return Color("#ff5d68")
	if ratio < 0.6:
		return Color("#ffd166")
	return Color("#7ee787")


# ---------------------------------------------------------------------------
# 場地：背景 / 地板 / 熱圖 / 格線 / 路線
# ---------------------------------------------------------------------------
func _draw_backdrop(lane_i: int, team: Color) -> void:
	var r := Rect2(GameData.LANE_X, GameData.LANE_Y, GameData.LANE_W, GameData.LANE_H)
	_grad_rect(r, Color("#1d2941").lerp(team, 0.16), Color("#0d1322").lerp(team, 0.06))
	for i in range(9):
		var cx: float = GameData.LANE_X + _hash(i, lane_i * 17 + 3) * float(GameData.LANE_W)
		var cy: float = GameData.LANE_Y + _hash(i, lane_i * 17 + 5) * float(GameData.LANE_H)
		var rad: float = 80.0 + _hash(i, lane_i + 7) * 140.0
		_fill_ellipse(Vector2(cx, cy), rad, rad * 0.55, _a(team, 0.04 + _hash(i, 9) * 0.025), 20)


func _draw_tiles(lane: Simulation.LaneState, team: Color) -> void:
	var even_c: Color = Color("#23324a").lerp(team, 0.07)
	var odd_c: Color = Color("#293a54").lerp(team, 0.07)
	var rock_c: Color = Color("#3a3450").lerp(team, 0.10)
	for row in range(GameData.ROWS):
		for col in range(GameData.COLS):
			var r := Rect2(GameData.LANE_X + col * GameData.TILE, GameData.LANE_Y + row * GameData.TILE, GameData.TILE, GameData.TILE)
			if GameData.is_no_build(col, row):
				_canvas.draw_rect(r, rock_c.darkened(0.22))
				var h: float = _hash(col * 7 + 1, row * 13 + 2)
				var rc := r.get_center() + Vector2((h - 0.5) * 12.0, (h * 0.7 - 0.35) * 9.0)
				var rock := _ellipse_pts(rc, 22.0 + h * 6.0, 15.0 + h * 3.0, 9)
				_grad_poly(rock, rock_c.lightened(0.18), rock_c.darkened(0.25), rc.y - 18.0, rc.y + 18.0)
				_outline(rock, _a(COL_OUTLINE, 0.55), 2.0)
				_line(rc + Vector2(-12, -4), rc + Vector2(2, -7), Color(1, 1, 1, 0.10), 2.0)
			else:
				var tc: Color = even_c if (col + row) % 2 == 0 else odd_c
				_canvas.draw_rect(r, tc)
				_canvas.draw_rect(r, Color(0, 0, 0, 0.08), false, 1.0)


func _draw_grid() -> void:
	for col in range(GameData.COLS + 1):
		var x: float = float(GameData.LANE_X + col * GameData.TILE)
		_line(Vector2(x, float(GameData.LANE_Y)), Vector2(x, float(GameData.LANE_Y + GameData.LANE_H)), Color(1, 1, 1, 0.09), 1.0)
	for row in range(GameData.ROWS + 1):
		var y: float = float(GameData.LANE_Y + row * GameData.TILE)
		_line(Vector2(float(GameData.LANE_X), y), Vector2(float(GameData.LANE_X + GameData.LANE_W), y), Color(1, 1, 1, 0.09), 1.0)


func _draw_heat(lane: Simulation.LaneState) -> void:
	var entry_i: int = GameData.grid_idx(GameData.ENTRY.x, GameData.ENTRY.y)
	var max_d: int = lane.dist[entry_i]
	var exit_c := Color("#3b82f6")
	var mid_c := Color("#facc15")
	var entry_c := Color("#ef4444")
	for row in range(GameData.ROWS):
		for col in range(GameData.COLS):
			var idx: int = GameData.grid_idx(col, row)
			var r := Rect2(GameData.LANE_X + col * GameData.TILE + 1.0, GameData.LANE_Y + row * GameData.TILE + 1.0, GameData.TILE - 2.0, GameData.TILE - 2.0)
			if lane.blocked[idx] == 1:
				_canvas.draw_rect(r, Color(0.85, 0.2, 0.25, 0.42))
			elif lane.dist[idx] >= GameData.INF or max_d >= GameData.INF:
				_canvas.draw_rect(r, Color(0.1, 0.1, 0.15, 0.5))
			else:
				var t: float = clampf(float(lane.dist[idx]) / float(max_d), 0.0, 1.0)
				var col_c: Color = exit_c.lerp(mid_c, clampf(t * 2.0, 0.0, 1.0)).lerp(entry_c, clampf((t - 0.5) * 2.0, 0.0, 1.0))
				_canvas.draw_rect(r, _a(col_c, 0.42))
	var label := "路徑長度：%d 格" % max_d if max_d < GameData.INF else "路徑：封死"
	var lx: float = float(GameData.LANE_X + 12)
	var ly: float = float(GameData.LANE_Y + 10)
	_canvas.draw_rect(Rect2(lx, ly, 172.0, 26.0), Color(0.04, 0.06, 0.11, 0.86))
	_canvas.draw_rect(Rect2(lx, ly, 172.0, 26.0), _a(COL_TEXT, 0.4), false, 1.5)
	_text_center(label, Vector2(lx + 86.0, ly + 4.0), 13, COL_TEXT)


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


func _draw_flow(lane: Simulation.LaneState, team: Color) -> void:
	var pts: PackedVector2Array = _path_points(lane)
	if pts.size() < 2:
		_text_center("入口被塞住：怪物暫時行唔到", Vector2(GameData.LANE_X + GameData.LANE_W * 0.5, GameData.LANE_Y + 22.0), 14, Color("#ffb4b4"))
		return
	_canvas.draw_polyline(pts, Color(0, 0, 0, 0.16), 18.0, true)
	_canvas.draw_polyline(pts, _a(team, 0.22), 5.0, true)
	for i in range(2, pts.size() - 1, 4):
		var d: Vector2 = (pts[i + 1] - pts[i]).normalized()
		var nrm := Vector2(-d.y, d.x)
		var tip: Vector2 = pts[i] + d * 8.0
		_poly(PackedVector2Array([tip, tip - d * 12.0 + nrm * 7.0, tip - d * 12.0 - nrm * 7.0]), _a(team.lightened(0.25), 0.38))
	var total: float = 0.0
	for i in range(pts.size() - 1):
		total += pts[i].distance_to(pts[i + 1])
	if total > 1.0:
		for k in range(3):
			var dist: float = fmod(_anim * 60.0 + float(k) * total / 3.0, total)
			var acc: float = 0.0
			for i in range(pts.size() - 1):
				var seg: float = pts[i].distance_to(pts[i + 1])
				if acc + seg >= dist:
					var f: float = (dist - acc) / maxf(0.001, seg)
					_fill_ellipse(pts[i].lerp(pts[i + 1], f), 3.2, 3.2, _a(team.lightened(0.45), 0.6))
					break
				acc += seg


# ---------------------------------------------------------------------------
# 基地 / 入口傳送門
# ---------------------------------------------------------------------------
func _draw_flag(base: Vector2, height: float, col: Color, phase: float, width: float) -> void:
	_line(base, base + Vector2(0, -height), _a(COL_OUTLINE, col.a), 3.4)
	_line(base, base + Vector2(0, -height), _a(COL_TEXT, col.a), 1.4)
	var wave: float = sin(_anim * 4.0 + phase) * 2.0
	var top: Vector2 = base + Vector2(0, -height)
	var fh: float = maxf(6.0, height * 0.44)
	var pts := PackedVector2Array([
		top + Vector2(1, 1), top + Vector2(width, 4 + wave),
		top + Vector2(width - 2, fh + wave), top + Vector2(1, fh),
	])
	_canvas.draw_colored_polygon(pts, col)


func _draw_base(lane_i: int) -> void:
	var owner_id: String = _sim.state.lanes[lane_i].owner
	var player: Simulation.PlayerState = _sim.find_player(owner_id)
	var team: Color = GameData.faction_color(owner_id)
	var p := Vector2(float(GameData.LANE_X) + (float(GameData.EXIT.x) + 0.3) * float(GameData.TILE), float(GameData.LANE_Y) + (float(GameData.EXIT.y) + 0.5) * float(GameData.TILE))
	var sc: float = float(GameData.TILE) / 48.0
	_push_xform(Transform2D(0.0, Vector2(sc, sc), 0.0, p))
	p = Vector2.ZERO
	# 地面陰影 + 石台
	_fill_ellipse(p + Vector2(0, 22), 62.0, 20.0, Color(0, 0, 0, 0.35))
	var plat := _chamfer_pts(Rect2(p.x - 52, p.y + 6, 104, 30), 8)
	_grad_poly(plat, Color("#5b6a86").lerp(team, 0.15), Color("#2a3448").lerp(team, 0.1), p.y + 6, p.y + 36)
	_outline(plat, COL_OUTLINE, 2.5)
	# 主堡
	var keep := _chamfer_pts(Rect2(p.x - 34, p.y - 26, 68, 44), 6)
	_grad_poly(keep, Color("#7f8ca6").lerp(team, 0.18), Color("#3a465f"), p.y - 26, p.y + 18)
	_outline(keep, COL_OUTLINE, 2.5)
	for i in range(2):
		_line(Vector2(p.x - 30, p.y - 12 + i * 12), Vector2(p.x + 30, p.y - 12 + i * 12), Color(0, 0, 0, 0.18), 1.5)
	# 城門
	_canvas.draw_rect(Rect2(p.x - 13, p.y - 6, 26, 24), Color("#151c2c"))
	_fill_ellipse(Vector2(p.x, p.y - 6), 13, 8, Color("#151c2c"))
	# 陣營徽記
	_fill_ellipse(Vector2(p.x, p.y - 17), 9, 9, team)
	_ring(Vector2(p.x, p.y - 17), 9, COL_OUTLINE, 1.6)
	# 城垛
	for i in range(4):
		var bx: float = p.x - 33.0 + float(i) * 19.0
		_canvas.draw_rect(Rect2(bx, p.y - 34, 12, 10), Color("#8b98b3").lerp(team, 0.2))
		_canvas.draw_rect(Rect2(bx, p.y - 34, 12, 10), COL_OUTLINE, false, 1.6)
	_draw_flag(Vector2(p.x + 20, p.y - 34), 30.0, team, float(lane_i), 16.0)
	# 生命條
	var hp: float = float(player.hp) if player != null else 0.0
	var ratio: float = clampf(hp / float(GameData.START_HP), 0.0, 1.0)
	var bw: float = 86.0
	var bx0: float = p.x - bw * 0.5
	var by: float = p.y - 58.0
	_canvas.draw_rect(Rect2(bx0 - 2, by - 2, bw + 4, 12), Color(0, 0, 0, 0.72))
	_canvas.draw_rect(Rect2(bx0, by, bw, 8), Color("#2a1418"))
	_canvas.draw_rect(Rect2(bx0, by, bw * ratio, 8), _hp_color(ratio))
	_text_center("%d / %d" % [int(ceilf(hp)), int(GameData.START_HP)], Vector2(p.x, by + 3.0), 11, COL_TEXT)
	_pop_xform()


func _draw_portal(lane_i: int) -> void:
	var src_faction: Dictionary = GameData.FACTIONS[(lane_i + 3) % 4]
	var team: Color = Color(src_faction["color"])
	var p := Vector2(float(GameData.LANE_X) + (float(GameData.ENTRY.x) + 0.9) * float(GameData.TILE), float(GameData.LANE_Y) + (float(GameData.ENTRY.y) + 0.5) * float(GameData.TILE))
	var sc: float = float(GameData.TILE) / 48.0
	_push_xform(Transform2D(0.0, Vector2(sc, sc), 0.0, p))
	p = Vector2.ZERO
	_fill_ellipse(p + Vector2(0, 22), 46.0, 16.0, Color(0, 0, 0, 0.3))
	var plat := _chamfer_pts(Rect2(p.x - 34, p.y + 4, 68, 26), 6)
	_grad_poly(plat, Color("#4b556e"), Color("#242c3e"), p.y + 4, p.y + 30)
	_outline(plat, COL_OUTLINE, 2.2)
	var c := Vector2(p.x, p.y - 12)
	var pulse: float = 0.5 + 0.5 * sin(_anim * 2.4 + float(lane_i))
	_fill_ellipse(c, 30.0 + pulse * 3.0, 36.0 + pulse * 3.0, _a(team, 0.16))
	_fill_ellipse(c, 23.0, 29.0, Color("#141a2c"))
	for i in range(3):
		var r1: float = 8.0 + float(i) * 6.0
		var a0: float = _anim * (1.4 + float(i) * 0.5) * (1.0 if i % 2 == 0 else -1.0)
		for k in range(3):
			var s0: float = a0 + float(k) * TAU / 3.0
			_canvas.draw_arc(c, r1, s0, s0 + 1.3, 10, _a(team.lightened(0.25), 0.85 - float(i) * 0.2), 3.0, true)
	_fill_ellipse(c, 7.0, 10.0, _a(team.lightened(0.4), 0.8))
	for i in range(2):
		var px: float = p.x + (-29.0 if i == 0 else 29.0)
		var pil := _chamfer_pts(Rect2(px - 6, p.y - 34, 12, 40), 3)
		_grad_poly(pil, Color("#6b7891"), Color("#333d52"), p.y - 34, p.y + 6)
		_outline(pil, COL_OUTLINE, 1.8)
		_fill_ellipse(Vector2(px, p.y - 34), 8.0, 5.0, _a(team, 0.9))
	for i in range(4):
		var ang: float = _anim * 1.1 + float(i) * TAU / 4.0
		var fp := c + Vector2(cos(ang) * 26.0, sin(ang) * 31.0)
		_fill_ellipse(fp, 2.4, 2.4, _a(team.lightened(0.3), 0.85))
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
	_corner_brackets(Rect2(c.x - 31, c.y - 31, 62, 62), _a(COL_TEXT, 0.38), 2.0, 9.0)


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
		_corner_brackets(cell_r.grow(-2), Color("#7ee787"), 2.8, 11.0)
		_fill_ellipse(Vector2(c.x, c.y + 20), 26.0, 10.0, Color(0.04, 0.06, 0.1, 0.3))
		_draw_tower_art(c, btype, 1, -PI * 0.5, 0.0, 0.62, GameData.faction_color(lane.owner), true)
		var rng_cells: float = GameData.tower_range_of(btype, 1)
		if rng_cells > 0.0:
			var rr: float = rng_cells * float(GameData.TILE)
			_fill_ellipse(c, rr, rr, _a(col, 0.07), 36)
			_ring(c, rr, _a(col, 0.5), 1.8)
		var old_len: int = lane.dist[GameData.grid_idx(GameData.ENTRY.x, GameData.ENTRY.y)]
		var new_len: int = _preview_path_len(lane, hc.y, hc.z)
		if old_len < GameData.INF and new_len < GameData.INF and new_len != old_len:
			var delta: int = new_len - old_len
			var txt: String = ("路徑 +%d 格" % delta) if delta > 0 else ("路徑 %d 格" % delta)
			var tc: Color = Color("#7ee787") if delta > 0 else Color("#ffd166")
			_text_center(txt, Vector2(c.x, c.y - 48.0), 14, COL_OUTLINE)
			_text_center(txt, Vector2(c.x, c.y - 50.0), 14, tc)
	else:
		_corner_brackets(cell_r.grow(-2), Color("#ff6b6b"), 2.8, 11.0)
		_canvas.draw_rect(cell_r.grow(-4), Color(1.0, 0.3, 0.3, 0.16))
		var msg: String = GameData.action_message(str(res.get("reason", "")))
		if msg != "":
			var w: float = float(30 + msg.length() * 14)
			w = clampf(w, 96.0, 220.0)
			var bx: float = clampf(c.x - w * 0.5, float(GameData.LANE_X) + 6.0, float(GameData.LANE_X + GameData.LANE_W) - w - 6.0)
			var by: float = clampf(c.y - 44.0, float(GameData.LANE_Y) + 6.0, float(GameData.LANE_Y + GameData.LANE_H) - 28.0)
			_canvas.draw_rect(Rect2(bx, by, w, 22.0), Color(0.05, 0.07, 0.12, 0.88))
			_canvas.draw_rect(Rect2(bx, by, w, 22.0), _a(Color("#ff6b6b"), 0.8), false, 1.5)
			_text_center(msg, Vector2(bx + w * 0.5, by + 3.0), 12, Color("#ffd6d6"))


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
	_corner_brackets(Rect2(c.x - 31, c.y - 31, 62, 62), COL_GOLD, 2.6, 10.0)
	var range_cells: float = _sim.tower_range(tw)
	if range_cells > 0.0:
		var rr: float = range_cells * float(GameData.TILE)
		_fill_ellipse(c, rr, rr, _a(base_col, 0.09), 40)
		_ring(c, rr, _a(base_col, 0.65), 2.0)
	if tw.type == "watcher":
		var det: float = float(def.get("detection", 3.0))
		_ring(c, det * float(GameData.TILE), _a(Color("#c4b5fd"), 0.55), 1.8)
	elif tw.type == "amplifier":
		_draw_dashed_ring(c, float(def["buff"]["radius"]) * float(GameData.TILE), _a(Color("#c084fc"), 0.75))
	elif tw.type == "armorBreaker":
		_draw_dashed_ring(c, float(def["shred"]["radius"]) * float(GameData.TILE), _a(Color("#fb923c"), 0.75))
	elif tw.type == "vault":
		_ring(c, 1.0 * float(GameData.TILE), _a(COL_GOLD, 0.45), 1.6)


# ---------------------------------------------------------------------------
# 場上物件：塔同怪獸
# ---------------------------------------------------------------------------
func _draw_items(lane_i: int, st: Dictionary) -> void:
	var items: Array = []
	for tw in _sim.state.towers:
		if tw.lane == lane_i:
			items.append({"y": cell_px(tw.col, tw.row).y, "kind": "tower", "ref": tw})
	for m in _sim.state.monsters:
		if m.alive and m.lane == lane_i and float(m.spawn_delay) <= 0.0 and _sim.is_visible_to(m, _viewer_id):
			items.append({"y": lane_px(m.x, m.y).y, "kind": "monster", "ref": m})
	items.sort_custom(func(a, b): return float(a["y"]) < float(b["y"]))
	for it in items:
		if it["kind"] == "tower":
			_draw_tower(it["ref"], lane_i, st)
		else:
			_draw_creep(lane_i, it["ref"])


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
		_fill_ellipse(c + Vector2(0, 17.3), 27.0, 9.0, Color(0, 0, 0, 0.32))
		_outline(_ellipse_pts(c + Vector2(0, 16.7), 22.0, 7.5, 28), _a(team.lightened(0.15), 0.72), 2.8)
	else:
		_fill_ellipse(c + Vector2(0, 22.0), 28.0, 10.0, Color(0, 0, 0, 0.32))
		_ring(c + Vector2(0, 22.0), 28.0, _a(team, 0.42), 1.8)
	if int(st.get("selected_tower_id", -1)) == tw.id:
		_fill_ellipse(c, 34.0, 34.0, _a(COL_GOLD, 0.10))
	var skin_id: String = str(_tower_skins.get(GameData.card_tier(tw.type), ""))
	_draw_tower_art(c, tw.type, tw.level, aim, fire, 1.0, team, false, skin_id)


func _draw_tower_bars(tw, c: Vector2) -> void:
	if tw.hp >= tw.max_hp:
		return
	var w: float = 50.0
	var ratio: float = clampf(float(tw.hp) / float(max(1, tw.max_hp)), 0.0, 1.0)
	var x0: float = c.x - w * 0.5
	var y0: float = c.y - (36.0 if BRICK_TYPES.has(tw.type) else 48.0)
	_canvas.draw_rect(Rect2(x0 - 1.5, y0 - 1.5, w + 3.0, 8.0), Color(0, 0, 0, 0.65))
	_canvas.draw_rect(Rect2(x0, y0, w * ratio, 5.0), _hp_color(ratio))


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
	_fill_ellipse(b + Vector2(0, 2), 14.0, 6.0, Color(0.04, 0.06, 0.1, 0.4 * A))
	var pts := _chamfer_pts(Rect2(b.x - 10, b.y - 34, 20, 40), 5)
	_grad_poly(pts, Color("#d7c4b4"), Color("#6e5a55"), b.y - 34, b.y + 6)
	_outline(pts, _a(COL_OUTLINE, A), 2.0)
	_canvas.draw_rect(Rect2(b.x - 12, b.y - 36, 24, 5), _a(Color("#8a736d"), A))
	_canvas.draw_rect(Rect2(b.x - 12, b.y - 36, 24, 5), _a(COL_OUTLINE, A), false, 1.5)
	var pivot := Vector2(b.x, b.y - 38)
	var dir := Vector2.from_angle(aim)
	var side := Vector2(-dir.y, dir.x)
	var m0: Vector2 = pivot - dir * (fire * 6.0)
	var barrel := PackedVector2Array([
		m0 + side * 3.0, m0 - side * 3.0,
		m0 - side * 2.0 + dir * 32.0, m0 + side * 2.0 + dir * 32.0,
	])
	_canvas.draw_colored_polygon(barrel, _a(Color("#2c3142"), A))
	_outline(barrel, _a(COL_OUTLINE, A), 1.5)
	_fill_ellipse(m0 + dir * 8.0, 5.0, 4.0, _a(Color("#ff8a80"), A))
	_fill_ellipse(m0 + dir * 8.0, 2.4, 2.4, _a(COL_OUTLINE, A))
	if fire > 0.35:
		_fill_ellipse(m0 + dir * 34.0, 4.0 + fire * 4.0, 4.0 + fire * 4.0, _a(Color("#fff1b8"), 0.8 * A))
	if level >= 2:
		_line(Vector2(b.x - 8, b.y - 28), Vector2(b.x + 8, b.y - 28), _a(COL_GOLD, A), 2.0)


func _draw_flame_tower(c: Vector2, b: Vector2, level: int, aim: float, fire: float, A: float, team: Color, ghost: bool) -> void:
	_fill_ellipse(b + Vector2(0, 2), 15.0, 7.0, Color(0.04, 0.06, 0.1, 0.4 * A))
	var base_pts := _chamfer_pts(Rect2(b.x - 15, b.y - 12, 30, 20), 5)
	_grad_poly(base_pts, Color("#5b6274"), Color("#2a2f3d"), b.y - 12, b.y + 8)
	_outline(base_pts, _a(COL_OUTLINE, A), 2.0)
	var bowl := PackedVector2Array([
		Vector2(b.x - 12, b.y - 20), Vector2(b.x + 12, b.y - 20),
		Vector2(b.x + 8, b.y - 9), Vector2(b.x - 8, b.y - 9),
	])
	_grad_poly(bowl, Color("#8a4b2c"), Color("#4a2517"), b.y - 20, b.y - 9)
	_outline(bowl, _a(COL_OUTLINE, A), 1.8)
	_fill_ellipse(Vector2(b.x, b.y - 26), 18.0, 14.0, _a(Color("#ff7a45"), (0.12 + 0.18 * fire) * A))
	var fl: float = 1.0 + fire * 0.8
	for i in range(3):
		var bx: float = b.x + (float(i) - 1.0) * 6.0
		var h: float = (12.0 + 7.0 * absf(sin(_anim * 9.0 + float(i) * 1.7))) * fl
		var tip := Vector2(bx + sin(_anim * 7.0 + float(i)) * 2.0, b.y - 20.0 - h)
		var col: Color = Color("#ff7a45") if i != 1 else Color("#ffb347")
		_poly(PackedVector2Array([Vector2(bx - 5, b.y - 20), Vector2(bx + 5, b.y - 20), tip]), _a(col, A))
		var inner_tip: Vector2 = tip.lerp(Vector2(bx, b.y - 20), 0.35)
		_poly(PackedVector2Array([Vector2(bx - 2.5, b.y - 20), Vector2(bx + 2.5, b.y - 20), inner_tip]), _a(Color("#ffe066"), A))
	if level >= 2:
		_canvas.draw_rect(Rect2(b.x - 14, b.y - 14, 28, 3), _a(COL_GOLD, A))


func _draw_amplifier_tower(c: Vector2, b: Vector2, level: int, aim: float, fire: float, A: float, team: Color, ghost: bool) -> void:
	_fill_ellipse(b + Vector2(0, 2), 15.0, 7.0, Color(0.04, 0.06, 0.1, 0.4 * A))
	var base_pts := _chamfer_pts(Rect2(b.x - 14, b.y - 12, 28, 20), 5)
	_grad_poly(base_pts, Color("#4c4470"), Color("#2a2444"), b.y - 12, b.y + 8)
	_outline(base_pts, _a(COL_OUTLINE, A), 2.0)
	_canvas.draw_rect(Rect2(b.x - 4, b.y - 24, 8, 14), _a(Color("#3c3560"), A))
	var bob: float = sin(_anim * 2.4) * 2.0
	var cc := Vector2(b.x, b.y - 34.0 + bob)
	var pulse: float = 0.5 + 0.5 * sin(_anim * 3.6)
	_fill_ellipse(cc, 18.0 + pulse * 3.0, 18.0 + pulse * 3.0, _a(Color("#c084fc"), 0.16 * A))
	_diamond(cc, 12.0, _a(Color("#c084fc"), A), _a(COL_OUTLINE, A))
	_diamond(cc + Vector2(-2, -2), 6.0, _a(Color("#e9d5ff"), A), Color(0, 0, 0, 0))
	_line(cc + Vector2(-4, -4), cc + Vector2(2, 2), _a(Color.WHITE, 0.8 * A), 1.6)
	_ring(cc, 15.0, _a(Color("#e9d5ff"), 0.55 * A), 1.6)
	var orb_pos: Vector2 = cc + Vector2.from_angle(_anim * 2.2) * 15.0
	_fill_ellipse(orb_pos, 2.6, 2.6, _a(Color.WHITE, A))
	if level >= 2:
		_diamond(cc + Vector2(0, -17), 4.0, _a(COL_GOLD, A), _a(COL_OUTLINE, A))


func _draw_armor_breaker_tower(c: Vector2, b: Vector2, level: int, aim: float, fire: float, A: float, team: Color, ghost: bool) -> void:
	_fill_ellipse(b + Vector2(0, 2), 16.0, 7.0, Color(0.04, 0.06, 0.1, 0.4 * A))
	var anvil := PackedVector2Array([
		Vector2(b.x - 15, b.y + 2), Vector2(b.x + 15, b.y + 2), Vector2(b.x + 11, b.y - 6),
		Vector2(b.x + 5, b.y - 10), Vector2(b.x - 5, b.y - 10), Vector2(b.x - 11, b.y - 6),
	])
	_grad_poly(anvil, Color("#8a6a58"), Color("#3f2e2a"), b.y - 10, b.y + 2)
	_outline(anvil, _a(COL_OUTLINE, A), 2.0)
	var pulse: float = 0.5 + 0.5 * sin(_anim * 4.0)
	_fill_ellipse(Vector2(b.x, b.y - 4), 20.0, 8.0, _a(Color("#fb923c"), (0.08 + 0.16 * pulse) * A))
	var swing: float = -0.6 + 0.5 * sin(_anim * 2.2) + fire * 0.4
	var pivot := Vector2(b.x, b.y - 14)
	var hdir := Vector2.from_angle(-PI * 0.5 + swing)
	var hside := Vector2(-hdir.y, hdir.x)
	_line(pivot, pivot + hdir * 24.0, _a(Color("#6b4a2c"), A), 5.0)
	_line(pivot, pivot + hdir * 24.0, _a(Color("#d6a25e"), A), 2.0)
	var head_c: Vector2 = pivot + hdir * 26.0
	var head_pts := PackedVector2Array([
		head_c + hside * 11.0 - hdir * 5.0, head_c - hside * 11.0 - hdir * 5.0,
		head_c - hside * 11.0 + hdir * 5.0, head_c + hside * 11.0 + hdir * 5.0,
	])
	_canvas.draw_colored_polygon(head_pts, _a(Color("#fb923c"), A))
	_outline(head_pts, _a(COL_OUTLINE, A), 2.0)
	if level >= 2:
		_line(Vector2(b.x - 12, b.y), Vector2(b.x + 12, b.y), _a(COL_GOLD, A), 2.0)


func _draw_vault_tower(c: Vector2, b: Vector2, level: int, aim: float, fire: float, A: float, team: Color, ghost: bool) -> void:
	_fill_ellipse(b + Vector2(0, 2), 17.0, 7.0, Color(0.04, 0.06, 0.1, 0.4 * A))
	var body := _chamfer_pts(Rect2(b.x - 15, b.y - 20, 30, 28), 6)
	_grad_poly(body, Color("#8c9bb5"), Color("#3c4863"), b.y - 20, b.y + 8)
	_outline(body, _a(COL_OUTLINE, A), 2.0)
	var roof := PackedVector2Array([Vector2(b.x - 17, b.y - 20), Vector2(b.x, b.y - 34), Vector2(b.x + 17, b.y - 20)])
	_grad_poly(roof, Color("#ffe08a"), Color("#c98b2e"), b.y - 34, b.y - 20)
	_outline(roof, _a(COL_OUTLINE, A), 2.0)
	var cc := Vector2(b.x, b.y - 7)
	_fill_ellipse(cc, 7.5, 7.5, _a(COL_GOLD, A))
	_ring(cc, 7.5, _a(Color("#7a5a14"), A), 1.6)
	_ring(cc, 4.2, _a(Color("#7a5a14"), A), 1.2)
	_line(cc + Vector2(0, -3), cc + Vector2(0, 3), _a(Color("#7a5a14"), A), 1.6)
	var sp: float = 0.5 + 0.5 * sin(_anim * 5.0)
	_fill_ellipse(roof[1] + Vector2(0, -2), 3.0 + sp * 3.0, 3.0 + sp * 3.0, _a(Color("#fff3b0"), 0.6 * A))
	for i in range(2):
		_canvas.draw_rect(Rect2(b.x + 9.0, b.y - 3.0 - float(i) * 4.0, 8.0, 3.0), _a(COL_GOLD, A))
	if level >= 2:
		_diamond(Vector2(b.x, b.y - 38), 4.0, _a(COL_GOLD, A), _a(COL_OUTLINE, A))


func _draw_twin_tower(c: Vector2, b: Vector2, level: int, aim: float, fire: float, A: float, team: Color, ghost: bool) -> void:
	_fill_ellipse(b + Vector2(0, 2), 16.0, 7.0, Color(0.04, 0.06, 0.1, 0.4 * A))
	var base_pts := _chamfer_pts(Rect2(b.x - 15, b.y - 16, 30, 24), 6)
	_grad_poly(base_pts, Color("#a9c4d9"), Color("#456079"), b.y - 16, b.y + 8)
	_outline(base_pts, _a(COL_OUTLINE, A), 2.0)
	var pivot := Vector2(b.x, b.y - 20)
	var dir := Vector2.from_angle(aim)
	var side := Vector2(-dir.y, dir.x)
	var rec: float = fire * 4.0
	for i in range(2):
		var off: float = (float(i) - 0.5) * 10.0
		var m0: Vector2 = pivot + side * off - dir * rec
		var bpts := PackedVector2Array([
			m0 + side * 2.6, m0 - side * 2.6,
			m0 - side * 2.2 + dir * 22.0, m0 + side * 2.2 + dir * 22.0,
		])
		_canvas.draw_colored_polygon(bpts, _a(Color("#2c3e53"), A))
		_outline(bpts, _a(COL_OUTLINE, A), 1.5)
		_fill_ellipse(m0 + dir * 22.0, 3.4, 3.4, _a(Color("#7dd3fc"), A))
		if fire > 0.3:
			_fill_ellipse(m0 + dir * 25.0, 3.0, 3.0, _a(Color("#e0f2fe"), 0.85 * A))
	_blob(pivot, 9.0, 8.0, Color("#7fa3c4"), Color("#405c78"), 1.8, A, 14)
	_fill_ellipse(pivot + Vector2(0, -1), 4.5, 4.5, _a(Color("#7dd3fc"), A))
	if level >= 2:
		_line(Vector2(b.x - 12, b.y - 12), Vector2(b.x + 12, b.y - 12), _a(COL_GOLD, A), 2.0)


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
	var col: Color = Color(def["color"]).lerp(team, 0.22)
	var traits: Array = def.get("traits", [])
	var dir: Vector2 = _creep_dir(m)
	var now: float = _sim.state.t
	var flying: bool = traits.has("flying")
	var hit_left: float = _hit_flash_left(m)
	var bob: float = (sin(_anim * 3.4 + float(m.id) * 0.9) * s * 0.22) if flying else 0.0
	var bp: Vector2 = _creep_body(m)
	_fill_ellipse(p + Vector2(0, s * 0.78), s * (0.82 if flying else 0.95), s * 0.36, Color(0.04, 0.06, 0.1, 0.35 if not flying else 0.24))
	if float(m.bounty_scale) < 0.999:
		_ring(p + Vector2(0, s * 0.78), s * 1.06, Color(1.0, 0.82, 0.4, 0.78), 2.0)
	else:
		_ring(p + Vector2(0, s * 0.78), s * 0.95, _a(team, 0.42), 1.6)
	if flying:
		_draw_dashed_ring(p + Vector2(0, s * 0.78), s * 0.72, _a(Color("#bfdbfe"), 0.45), 16, 1.6)
	if now < float(m.slow_until) and not traits.has("unslowable"):
		_ring(p + Vector2(0, s * 0.78), s * 1.12, Color(0.4, 0.91, 0.98, 0.75), 2.0)
	if traits.has("berserk"):
		var bt: Dictionary = def["berserk"]
		if m.max_hp > 0 and float(m.hp) / float(m.max_hp) <= float(bt["hp_pct"]):
			_fill_ellipse(bp + Vector2(0, s * 0.2 - bob), s * 1.25, s * 1.1, _a(Color("#fb7185"), 0.22 + 0.1 * sin(_anim * 8.0)))
	if traits.has("aura"):
		var au: Dictionary = def["aura"]
		_ring(p + Vector2(0, s * 0.6), float(au["radius"]) * float(GameData.TILE), _a(Color("#f59e0b"), 0.28), 2.0)
	if traits.has("regen"):
		var rg: float = 0.5 + 0.5 * sin(_anim * 3.2 + float(m.id))
		_ring(p + Vector2(0, s * 0.6), s * (1.0 + 0.14 * rg), _a(Color("#4ade80"), 0.34 + 0.24 * rg), 2.0)
		for k in range(2):
			var ph: float = fmod(_anim * 0.7 + float(k) * 0.5 + float(m.id) * 0.17, 1.0)
			_fill_ellipse(p + Vector2((float(k) - 0.5) * s * 0.9, s * 0.5 - ph * s * 1.4), s * 0.14, s * 0.14, _a(Color("#86efac"), (1.0 - ph) * 0.85))
	if m.max_shield > 0 and float(m.shield) > 0.0:
		var sr: float = s * 1.45
		_fill_ellipse(bp + Vector2(0, s * 0.25), sr, sr * 1.05, _a(Color("#38bdf8"), 0.14))
		_ring(bp + Vector2(0, s * 0.25), sr, _a(Color("#7dd3fc"), 0.65), 2.0)
	if now < float(m.poison_until):
		_fill_ellipse(p + Vector2(0, s * 0.6), s * 0.8, s * 0.3, _a(Color("#86efac"), 0.35))
	if traits.has("siege") and int(m.target_tower_id) >= 0:
		var tw = _find_tower_by_id(int(m.target_tower_id))
		if tw != null and tw.lane == lane_i:
			var tp: Vector2 = cell_px(tw.col, tw.row) + Vector2(0, -6)
			var flick: float = 0.45 + 0.35 * sin(_anim * 12.0)
			_line(bp + Vector2(0, -s * 0.3), tp, _a(Color("#e07a5f"), flick), 2.8)
			_fill_ellipse(tp, 5.0, 5.0, _a(COL_GOLD, flick))
	if traits.has("heal"):
		var rd: float = float(def["heal"]["radius"]) * float(GameData.TILE)
		_ring(p + Vector2(0, s * 0.6), rd, _a(Color("#fef08a"), 0.16 + 0.10 * sin(_anim * 2.0)), 1.8)
	if _is_hidden(m) and m.owner != _viewer_id:
		# 正常應該已經被 is_visible_to 過濾走；呢度只係保險。
		_draw_hidden_shimmer(bp, s, m)
	else:
		_draw_creep_body(m.type, s, col, team, int(m.id), dir, bp, true)
		if hit_left > 0.0:
			# 受擊閃白＋一圈衝擊光，等玩家清楚見到邊隻怪食緊傷害。
			_fill_ellipse(bp, s * 0.94, s * 0.94, Color(1.0, 1.0, 1.0, 0.42 * hit_left))
			_ring(bp, s * (1.0 + 0.4 * (1.0 - hit_left)), _a(Color("#ffffff"), 0.85 * hit_left), 2.4)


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
	for tw in _sim.state.towers:
		if tw.lane == lane_i:
			_draw_tower_bars(tw, cell_px(tw.col, tw.row))
	for m in _sim.state.monsters:
		if m.alive and m.lane == lane_i and float(m.spawn_delay) <= 0.0 and _sim.is_visible_to(m, _viewer_id):
			_draw_creep_bars(m, _creep_body(m), float(CREEP_RADIUS.get(m.type, 12.0)))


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
	if type_key == "grunt" and use_sprite and _draw_grunt_sprite(s, dir, anim_id, p):
		return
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
		_fill_ellipse(p + Vector2(0, s * 0.2), s * (0.5 + ph * 0.7), s * (0.35 + ph * 0.5), _a(Color("#c4b5fd"), (1.0 - ph) * 0.16))
	_fill_ellipse(p + Vector2(0, -s * 0.1), s * 0.35, s * 0.3, _a(Color("#94a3b8"), 0.35))
	_fill_ellipse(p + Vector2(-s * 0.14, -s * 0.12), s * 0.07, s * 0.05, _a(Color("#e0e7ff"), 0.8))
	_fill_ellipse(p + Vector2(s * 0.14, -s * 0.12), s * 0.07, s * 0.05, _a(Color("#e0e7ff"), 0.8))
	var tw: float = 0.5 + 0.5 * sin(_anim * 3.0 + float(m.id))
	_line(p + Vector2(-s * 0.5, s * 0.3 - tw * s * 0.4), p + Vector2(s * 0.5, s * 0.1 + tw * s * 0.3), _a(Color("#c4b5fd"), 0.25 + 0.25 * tw), 1.4)


func _draw_creep_bars(m, p: Vector2, s: float) -> void:
	var w: float = maxf(24.0, s * 2.1)
	var top: float = p.y - s * 1.75 - 6.0
	var x0: float = p.x - w * 0.5
	var h: float = 4.0
	var hp_top: float = top
	if m.max_shield > 0:
		_canvas.draw_rect(Rect2(x0, top, w, 3.0), Color(0, 0, 0, 0.6))
		var sr: float = clampf(float(m.shield) / float(max(1, m.max_shield)), 0.0, 1.0)
		_canvas.draw_rect(Rect2(x0, top, w * sr, 3.0), Color("#38bdf8"))
		hp_top = top + 4.5
	_canvas.draw_rect(Rect2(x0 - 1.0, hp_top - 1.0, w + 2.0, h + 2.0), Color(0, 0, 0, 0.65))
	var ratio: float = clampf(float(m.hp) / float(max(1, m.max_hp)), 0.0, 1.0)
	_canvas.draw_rect(Rect2(x0, hp_top, w * ratio, h), _hp_color(ratio))
	var armor: int = GameData.monster_armor_of(m.type, m.level)
	var left_x: float = x0 - 7.0
	if armor > 0:
		_diamond(Vector2(left_x, hp_top + h * 0.5), 4.0, Color("#cbd5e1"), COL_OUTLINE)
		left_x -= 9.0
	if float(m.bounty_scale) < 0.999:
		_diamond(Vector2(left_x, hp_top + h * 0.5), 3.4, COL_GOLD, COL_OUTLINE)
	if int(m.level) > 1:
		for i in range(mini(int(m.level) - 1, 3)):
			_diamond(Vector2(x0 + w + 6.0 + float(i) * 7.0, hp_top + h * 0.5), 2.6, COL_GOLD, COL_OUTLINE)


func _mon_walk(anim_id: int, speed: float = 8.0) -> float:
	return absf(sin(_anim * speed + float(anim_id) * 0.7))


func _mon_walk_signed(anim_id: int, speed: float = 8.0) -> float:
	return sin(_anim * speed + float(anim_id) * 0.7)


func _eyes(l: Vector2, r: Vector2, radius: float, a: float) -> void:
	for e in [l, r]:
		_fill_ellipse(e, radius, radius * 1.05, _a(COL_OUTLINE, a))
		_fill_ellipse(e + Vector2(radius * 0.32, -radius * 0.34), radius * 0.36, radius * 0.36, _a(Color.WHITE, a))


func _blob(center: Vector2, rx: float, ry: float, top: Color, bot: Color, out_w: float, out_a: float, n: int = 16) -> PackedVector2Array:
	var pts := _ellipse_pts(center, rx, ry, n)
	_grad_poly(pts, top, bot, center.y - ry, center.y + ry)
	if out_w > 0.0:
		_outline(pts, _a(COL_OUTLINE, out_a), out_w)
	return pts


func _draw_grunt_art(s: float, col: Color, team: Color, anim_id: int, flip: float) -> void:
	var bob: float = _mon_walk(anim_id) * s * 0.10
	var step: float = _mon_walk_signed(anim_id) * s * 0.35
	var a: float = col.a
	_fill_ellipse(Vector2(-s * 0.36 + step * 0.5, s * 0.74), s * 0.3, s * 0.2, col.darkened(0.3))
	_fill_ellipse(Vector2(s * 0.36 - step * 0.5, s * 0.74), s * 0.3, s * 0.2, col.darkened(0.3))
	var cx: float = flip * s * 0.78
	_line(Vector2(cx, s * 0.55), Vector2(cx + flip * s * 0.18, -s * 0.35), Color("#8a5a35"), s * 0.16)
	_blob(Vector2(cx + flip * s * 0.2, -s * 0.42), s * 0.24, s * 0.28, Color("#b07a45"), Color("#7a4a25"), s * 0.12, a, 10)
	_blob(Vector2(0, s * 0.28 + bob * 0.4), s * 0.58, s * 0.52, col.lightened(0.15), col.darkened(0.25), s * 0.15, a)
	_fill_ellipse(Vector2(0, s * 0.4 + bob * 0.4), s * 0.3, s * 0.17, _a(team, 0.9 * a))
	var hc := Vector2(flip * s * 0.06, -s * 0.36 + bob)
	_poly(PackedVector2Array([hc + Vector2(-s * 0.58, -s * 0.1), hc + Vector2(-s * 1.05, -s * 0.46), hc + Vector2(-s * 0.52, -s * 0.36)]), col.darkened(0.15))
	_poly(PackedVector2Array([hc + Vector2(s * 0.58, -s * 0.1), hc + Vector2(s * 1.05, -s * 0.46), hc + Vector2(s * 0.52, -s * 0.36)]), col.darkened(0.15))
	_blob(hc, s * 0.68, s * 0.58, col.lightened(0.28), col.darkened(0.05), s * 0.15, a)
	_line(hc + Vector2(-s * 0.58, -s * 0.26), hc + Vector2(s * 0.58, -s * 0.26), _a(team, a), s * 0.14)
	_eyes(hc + Vector2(-s * 0.25, 0), hc + Vector2(s * 0.25, 0), s * 0.15, a)
	_line(hc + Vector2(-s * 0.16, s * 0.26), hc + Vector2(s * 0.16, s * 0.26), _a(COL_OUTLINE, a), s * 0.09)


func _draw_runner_art(s: float, col: Color, team: Color, anim_id: int, flip: float) -> void:
	var bob: float = _mon_walk(anim_id, 12.0) * s * 0.16
	var step: float = _mon_walk_signed(anim_id, 12.0) * s * 0.6
	var a: float = col.a
	for i in range(2):
		var yy: float = -s * 0.2 + float(i) * s * 0.45
		_line(Vector2(-flip * s * 1.5, yy), Vector2(-flip * s * 0.8, yy), _a(col.lightened(0.4), 0.5 * a), s * 0.12)
	_line(Vector2(-s * 0.15, s * 0.35), Vector2(-s * 0.2 + step * 0.6, s * 0.92), col.darkened(0.2), s * 0.22)
	_line(Vector2(s * 0.15, s * 0.35), Vector2(s * 0.2 - step * 0.6, s * 0.92), col.darkened(0.2), s * 0.22)
	_blob(Vector2(0, s * 0.1 + bob * 0.4), s * 0.46, s * 0.5, col.lightened(0.2), col.darkened(0.2), s * 0.14, a)
	_line(Vector2(-s * 0.35, s * 0.05), Vector2(-s * 0.75 - step * 0.4, s * 0.35), col, s * 0.18)
	_line(Vector2(s * 0.35, s * 0.05), Vector2(s * 0.75 + step * 0.4, s * 0.35), col, s * 0.18)
	var hc := Vector2(flip * s * 0.1, -s * 0.45 + bob)
	_blob(hc, s * 0.6, s * 0.54, col.lightened(0.32), col.darkened(0.02), s * 0.14, a)
	_line(hc + Vector2(-s * 0.52, -s * 0.22), hc + Vector2(s * 0.52, -s * 0.22), _a(team, a), s * 0.16)
	_line(hc + Vector2(-flip * s * 0.5, -s * 0.24), hc + Vector2(-flip * s * 1.15, -s * 0.12 + bob), _a(team, a), s * 0.14)
	_eyes(hc + Vector2(-s * 0.22, 0), hc + Vector2(s * 0.22, 0), s * 0.15, a)
	_line(hc + Vector2(-s * 0.14, s * 0.24), hc + Vector2(s * 0.14, s * 0.24), _a(COL_OUTLINE, a), s * 0.08)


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
	var aa: float = 0.8
	var drift: float = sin(_anim * 3.0 + float(anim_id)) * s * 0.1
	var tail := PackedVector2Array([
		Vector2(-s * 0.55, s * 0.2 + drift), Vector2(s * 0.55, s * 0.2 - drift),
		Vector2(s * 0.3, s * 0.85 + drift), Vector2(0, s * 1.0), Vector2(-s * 0.32, s * 0.8 - drift),
	])
	_grad_poly(tail, _a(col.darkened(0.1), aa), _a(col, 0.12), 0.0, s * 1.0)
	_outline(tail, _a(COL_OUTLINE, aa), s * 0.12)
	_blob(Vector2(0, -s * 0.15 + drift * 0.5), s * 0.7, s * 0.72, _a(col.lightened(0.25), aa), _a(col.darkened(0.2), aa), s * 0.13, aa, 16)
	_blob(Vector2(0, -s * 0.12 + drift * 0.3), s * 0.46, s * 0.44, Color("#0b1020"), Color("#1b2440"), 0.0, aa, 14)
	var glow: float = 0.7 + 0.3 * sin(_anim * 4.0 + float(anim_id))
	_fill_ellipse(Vector2(-s * 0.18, -s * 0.12 + drift * 0.3), s * 0.12, s * 0.09, Color(0.77, 0.71, 0.99, glow))
	_fill_ellipse(Vector2(s * 0.18, -s * 0.12 + drift * 0.3), s * 0.12, s * 0.09, Color(0.77, 0.71, 0.99, glow))
	_fill_ellipse(Vector2(flip * s * 0.5, s * 0.5 + drift), s * 0.14, s * 0.2, _a(team, 0.8))


func _draw_ram_art(s: float, col: Color, team: Color, anim_id: int, flip: float) -> void:
	var a: float = col.a
	var lurch: float = _mon_walk_signed(anim_id, 6.0) * s * 0.12
	var base := _chamfer_pts(Rect2(-s * 0.95, s * 0.35, s * 1.9, s * 0.42), s * 0.18)
	_grad_poly(base, Color("#9a6b45"), Color("#5a3a22"), s * 0.35, s * 0.77)
	_outline(base, _a(COL_OUTLINE, a), s * 0.12)
	for i in range(2):
		var wx: float = -s * 0.62 if i == 0 else s * 0.62
		_fill_ellipse(Vector2(wx, s * 0.78), s * 0.3, s * 0.3, Color("#3b2a1e"))
		_fill_ellipse(Vector2(wx, s * 0.78), s * 0.13, s * 0.13, Color("#b0885a"))
	_blob(Vector2(0, s * 0.05), s * 0.8, s * 0.62, col.lightened(0.2), col.darkened(0.25), s * 0.15, a, 18)
	_line(Vector2(-s * 0.6, s * 0.0), Vector2(s * 0.6, s * 0.0), _a(team, a), s * 0.16)
	_line(Vector2(-s * 0.6, s * 0.0), Vector2(-s * 0.6, s * 0.35), _a(team, a), s * 0.14)
	_line(Vector2(s * 0.6, s * 0.0), Vector2(s * 0.6, s * 0.35), _a(team, a), s * 0.14)
	var hx: float = s * 0.55 + lurch
	var log_pts := PackedVector2Array([
		Vector2(hx, -s * 0.12), Vector2(hx + s * 0.7, -s * 0.3), Vector2(hx + s * 0.95, -s * 0.05),
		Vector2(hx + s * 0.7, s * 0.2), Vector2(hx, s * 0.14),
	])
	_canvas.draw_colored_polygon(log_pts, Color("#7c5233"))
	_outline(log_pts, _a(COL_OUTLINE, a), s * 0.12)
	_blob(Vector2(hx + s * 0.88, -s * 0.05), s * 0.24, s * 0.3, Color("#cbd5e1"), Color("#64748b"), s * 0.12, a, 12)
	_line(Vector2(hx + s * 0.55, -s * 0.28), Vector2(hx + s * 0.8, -s * 0.62), Color("#e7d7b8"), s * 0.16)
	_line(Vector2(hx + s * 0.55, s * 0.18), Vector2(hx + s * 0.8, s * 0.5), Color("#e7d7b8"), s * 0.16)
	_fill_ellipse(Vector2(hx + s * 0.2, -s * 0.1), s * 0.12, s * 0.09, _a(COL_GOLD, a))


func _draw_shield_art(s: float, col: Color, team: Color, anim_id: int, flip: float) -> void:
	var bob: float = _mon_walk(anim_id, 7.0) * s * 0.1
	var step: float = _mon_walk_signed(anim_id, 7.0) * s * 0.25
	var a: float = col.a
	_fill_ellipse(Vector2(-s * 0.32 + step * 0.4, s * 0.74), s * 0.28, s * 0.2, col.darkened(0.35))
	_fill_ellipse(Vector2(s * 0.32 - step * 0.4, s * 0.74), s * 0.28, s * 0.2, col.darkened(0.35))
	_blob(Vector2(0, s * 0.2 + bob), s * 0.56, s * 0.55, col.lightened(0.25), col.darkened(0.25), s * 0.14, a)
	var hc := Vector2(flip * s * 0.08, -s * 0.38 + bob)
	_blob(hc, s * 0.52, s * 0.48, col.lightened(0.4), col.darkened(0.05), s * 0.14, a, 14)
	_canvas.draw_rect(Rect2(hc.x - s * 0.36, hc.y - s * 0.1, s * 0.72, s * 0.2), _a(COL_OUTLINE, a))
	_fill_ellipse(hc + Vector2(-s * 0.15, 0.0), s * 0.07, s * 0.06, Color("#7dd3fc"))
	_fill_ellipse(hc + Vector2(s * 0.15, 0.0), s * 0.07, s * 0.06, Color("#7dd3fc"))
	_poly(PackedVector2Array([hc + Vector2(0, -s * 0.46), hc + Vector2(-flip * s * 0.5, -s * 0.82), hc + Vector2(flip * s * 0.1, -s * 0.62)]), _a(team, a))
	var sx: float = flip * s * 0.55
	var sh := PackedVector2Array([
		Vector2(sx - s * 0.42, s * 0.02), Vector2(sx + s * 0.42, s * 0.02), Vector2(sx + s * 0.36, s * 0.5),
		Vector2(sx, s * 0.86), Vector2(sx - s * 0.36, s * 0.5),
	])
	_grad_poly(sh, team.lightened(0.25), team.darkened(0.25), 0.0, s * 0.86)
	_outline(sh, _a(COL_OUTLINE, a), s * 0.13)
	_line(Vector2(sx, s * 0.08), Vector2(sx, s * 0.78), _a(COL_TEXT, a), s * 0.1)
	_fill_ellipse(Vector2(sx, s * 0.3), s * 0.12, s * 0.12, _a(COL_GOLD, a))


func _draw_healer_art(s: float, col: Color, team: Color, anim_id: int, flip: float) -> void:
	var bob: float = _mon_walk(anim_id, 5.0) * s * 0.1
	var a: float = col.a
	var sx: float = -flip * s * 0.78
	_line(Vector2(sx, s * 0.85), Vector2(sx - flip * s * 0.1, -s * 0.85), Color("#a16207"), s * 0.14)
	var orb := Vector2(sx - flip * s * 0.1, -s * 0.95 + bob)
	_fill_ellipse(orb, s * 0.34 + 0.06 * s * sin(_anim * 4.0 + float(anim_id)), s * 0.34, _a(Color("#fef08a"), 0.3 * a))
	_fill_ellipse(orb, s * 0.17, s * 0.17, _a(Color("#fff7b0"), a))
	var robe := PackedVector2Array([
		Vector2(-s * 0.55, s * 0.82), Vector2(-s * 0.36, 0.0), Vector2(s * 0.36, 0.0),
		Vector2(s * 0.55, s * 0.82), Vector2(0, s * 0.9),
	])
	_grad_poly(robe, col.lightened(0.25), col.darkened(0.2), 0.0, s * 0.9)
	_outline(robe, _a(COL_OUTLINE, a), s * 0.14)
	_poly(PackedVector2Array([Vector2(-s * 0.14, 0.0), Vector2(s * 0.14, 0.0), Vector2(s * 0.2, s * 0.8), Vector2(-s * 0.2, s * 0.8)]), _a(team, a))
	var hc := Vector2(0, -s * 0.36 + bob)
	_blob(hc, s * 0.46, s * 0.44, col.lightened(0.35), col.lightened(0.02), s * 0.14, a, 14)
	_fill_ellipse(hc + Vector2(0, s * 0.08), s * 0.3, s * 0.24, Color("#f5deb3"))
	_eyes(hc + Vector2(-s * 0.12, s * 0.04), hc + Vector2(s * 0.12, s * 0.04), s * 0.09, a)
	_ring(hc + Vector2(0, -s * 0.6), s * 0.34, _a(Color("#fef08a"), 0.85 * a), s * 0.1)


func _draw_bomber_art(s: float, col: Color, team: Color, anim_id: int, flip: float) -> void:
	var bob: float = _mon_walk(anim_id, 9.0) * s * 0.14
	var step: float = _mon_walk_signed(anim_id, 9.0) * s * 0.35
	var a: float = col.a
	_fill_ellipse(Vector2(-s * 0.3 + step * 0.4, s * 0.74), s * 0.26, s * 0.2, col.darkened(0.3))
	_fill_ellipse(Vector2(s * 0.3 - step * 0.4, s * 0.74), s * 0.26, s * 0.2, col.darkened(0.3))
	_blob(Vector2(0, s * 0.24 + bob * 0.4), s * 0.5, s * 0.48, col.lightened(0.15), col.darkened(0.25), s * 0.14, a)
	var hc := Vector2(flip * s * 0.05, -s * 0.32 + bob)
	_blob(hc, s * 0.56, s * 0.5, col.lightened(0.28), col.darkened(0.02), s * 0.14, a, 14)
	_line(hc + Vector2(-s * 0.5, -s * 0.2), hc + Vector2(s * 0.5, -s * 0.2), _a(team, a), s * 0.15)
	_line(hc + Vector2(-flip * s * 0.45, -s * 0.22), hc + Vector2(-flip * s * 1.05, -s * 0.05), _a(team, a), s * 0.13)
	_eyes(hc + Vector2(-s * 0.2, 0.0), hc + Vector2(s * 0.2, 0.0), s * 0.14, a)
	var bc := Vector2(flip * s * 0.72, s * 0.08 + bob * 0.5)
	_fill_ellipse(bc, s * 0.42 + 0.05 * s * sin(_anim * 6.0), s * 0.42, _a(Color("#111827"), a))
	_ring(bc, s * 0.42, _a(COL_OUTLINE, a), s * 0.1)
	_fill_ellipse(bc + Vector2(-s * 0.14, -s * 0.14), s * 0.12, s * 0.09, _a(Color("#64748b"), a))
	_line(bc + Vector2(0, -s * 0.4), bc + Vector2(flip * s * 0.16, -s * 0.68), Color("#d6b98c"), s * 0.09)
	var sp: float = 0.7 + 0.3 * sin(_anim * 14.0 + float(anim_id))
	var tip: Vector2 = bc + Vector2(flip * s * 0.18, -s * 0.72)
	_fill_ellipse(tip, s * 0.16 * sp, s * 0.16 * sp, _a(Color("#fbbf24"), a))
	_fill_ellipse(tip, s * 0.08, s * 0.08, _a(Color("#fff7cc"), a))


func _draw_berserker_art(s: float, col: Color, team: Color, anim_id: int, flip: float) -> void:
	var bob: float = _mon_walk(anim_id, 8.0) * s * 0.1
	var swing: float = _mon_walk_signed(anim_id, 8.0) * s * 0.25
	var a: float = col.a
	_fill_ellipse(Vector2(-s * 0.36, s * 0.74), s * 0.28, s * 0.2, col.darkened(0.35))
	_fill_ellipse(Vector2(s * 0.36, s * 0.74), s * 0.28, s * 0.2, col.darkened(0.35))
	for i in range(2):
		var side: float = -1.0 if i == 0 else 1.0
		var hx: float = side * s * 0.8
		_line(Vector2(hx * 0.72, s * 0.35), Vector2(hx, -s * 0.35 + side * swing), Color("#8a5a35"), s * 0.14)
		var ac := Vector2(hx, -s * 0.4 + side * swing)
		var axe := PackedVector2Array([
			ac + Vector2(-s * 0.26, -s * 0.2), ac + Vector2(s * 0.3, -s * 0.34),
			ac + Vector2(s * 0.34, s * 0.06), ac + Vector2(-s * 0.12, s * 0.2),
		])
		_canvas.draw_colored_polygon(axe, Color("#d7dde8"))
		_outline(axe, _a(COL_OUTLINE, a), s * 0.11)
	_blob(Vector2(0, s * 0.2 + bob), s * 0.62, s * 0.56, col.lightened(0.2), col.darkened(0.25), s * 0.15, a)
	_canvas.draw_rect(Rect2(-s * 0.52, s * 0.36 + bob, s * 1.04, s * 0.16), _a(team, a))
	var hc := Vector2(0, -s * 0.38 + bob)
	_blob(hc, s * 0.5, s * 0.46, col.lightened(0.3), col.darkened(0.02), s * 0.14, a, 14)
	var helm := PackedVector2Array([hc + Vector2(-s * 0.52, -s * 0.08), hc + Vector2(0, -s * 0.62), hc + Vector2(s * 0.52, -s * 0.08)])
	_grad_poly(helm, Color("#e2e8f0"), Color("#94a3b8"), hc.y - s * 0.62, hc.y - s * 0.08)
	_outline(helm, _a(COL_OUTLINE, a), s * 0.12)
	_poly(PackedVector2Array([hc + Vector2(-s * 0.46, -s * 0.3), hc + Vector2(-s * 0.9, -s * 0.6), hc + Vector2(-s * 0.34, -s * 0.5)]), Color("#f5e6c8"))
	_poly(PackedVector2Array([hc + Vector2(s * 0.46, -s * 0.3), hc + Vector2(s * 0.9, -s * 0.6), hc + Vector2(s * 0.34, -s * 0.5)]), Color("#f5e6c8"))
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
	_fill_ellipse(Vector2(0, s * 0.06 + bob), s * 0.24, s * 0.24, _a(team, 0.3 * glow))
	_diamond(Vector2(0, s * 0.06 + bob), s * 0.16, _a(team, glow), _a(COL_OUTLINE, a))
	var head := _chamfer_pts(Rect2(-s * 0.34, -s * 0.82 + bob, s * 0.68, s * 0.46), s * 0.1)
	_grad_poly(head, col.lightened(0.22), col.darkened(0.18), -s * 0.82, -s * 0.36)
	_outline(head, _a(COL_OUTLINE, a), s * 0.13)
	_fill_ellipse(Vector2(-s * 0.14, -s * 0.6 + bob), s * 0.08, s * 0.05, Color(0.65, 0.95, 0.99, glow))
	_fill_ellipse(Vector2(s * 0.14, -s * 0.6 + bob), s * 0.08, s * 0.05, Color(0.65, 0.95, 0.99, glow))
	_line(Vector2(-s * 0.4, -s * 0.1 + bob), Vector2(-s * 0.2, s * 0.15 + bob), _a(COL_OUTLINE, 0.5 * a), s * 0.07)
	_fill_ellipse(Vector2(s * 0.42, -s * 0.34 + bob), s * 0.2, s * 0.1, _a(Color("#4ade80"), 0.7 * a))


func _draw_warlord_art(s: float, col: Color, team: Color, anim_id: int, flip: float) -> void:
	var bob: float = _mon_walk(anim_id, 6.0) * s * 0.08
	var a: float = col.a
	var wave: float = sin(_anim * 4.0 + float(anim_id)) * s * 0.14
	var cape := PackedVector2Array([
		Vector2(-s * 0.35, -s * 0.3 + bob), Vector2(-s * 1.05, s * 0.1 + wave),
		Vector2(-s * 0.9, s * 0.8 + wave), Vector2(-s * 0.2, s * 0.72 + bob),
	])
	_grad_poly(cape, team.darkened(0.1), team.darkened(0.45), -s * 0.3, s * 0.8)
	_outline(cape, _a(COL_OUTLINE, a), s * 0.12)
	_fill_ellipse(Vector2(-s * 0.3, s * 0.74), s * 0.28, s * 0.2, col.darkened(0.4))
	_fill_ellipse(Vector2(s * 0.3, s * 0.74), s * 0.28, s * 0.2, col.darkened(0.4))
	_blob(Vector2(0, s * 0.16 + bob), s * 0.62, s * 0.62, col.lightened(0.22), col.darkened(0.3), s * 0.15, a, 18)
	_fill_ellipse(Vector2(0, s * 0.2 + bob), s * 0.22, s * 0.26, _a(COL_GOLD, a))
	_line(Vector2(-s * 0.45, s * 0.42 + bob), Vector2(s * 0.45, s * 0.42 + bob), _a(team, a), s * 0.14)
	var hc := Vector2(0, -s * 0.45 + bob)
	_blob(hc, s * 0.44, s * 0.42, col.lightened(0.32), col.darkened(0.05), s * 0.14, a, 14)
	var crown := PackedVector2Array([
		hc + Vector2(-s * 0.42, -s * 0.28), hc + Vector2(-s * 0.46, -s * 0.78), hc + Vector2(-s * 0.2, -s * 0.5),
		hc + Vector2(0, -s * 0.88), hc + Vector2(s * 0.2, -s * 0.5), hc + Vector2(s * 0.46, -s * 0.78),
		hc + Vector2(s * 0.42, -s * 0.28),
	])
	_grad_poly(crown, Color("#fff3b0"), Color("#d9a13c"), hc.y - s * 0.88, hc.y - s * 0.28)
	_outline(crown, _a(COL_OUTLINE, a), s * 0.12)
	_fill_ellipse(hc + Vector2(0, -s * 0.62), s * 0.08, s * 0.08, Color("#fb7185"))
	_eyes(hc + Vector2(-s * 0.16, s * 0.02), hc + Vector2(s * 0.16, s * 0.02), s * 0.1, a)
	_poly(PackedVector2Array([hc + Vector2(-s * 0.28, s * 0.2), hc + Vector2(s * 0.28, s * 0.2), hc + Vector2(0, s * 0.58)]), Color("#e2e8f0"))
	var bx: float = s * 0.85
	_line(Vector2(bx, s * 0.8), Vector2(bx, -s * 0.95), Color("#7c5a33"), s * 0.12)
	_diamond(Vector2(bx, -s * 1.02), s * 0.14, _a(COL_TEXT, a), _a(COL_OUTLINE, a))
	var ban_wave: float = sin(_anim * 5.0 + float(anim_id)) * s * 0.1
	_poly(PackedVector2Array([
		Vector2(bx, -s * 0.88), Vector2(bx + s * 0.5, -s * 0.78 + ban_wave),
		Vector2(bx + s * 0.44, -s * 0.46 + ban_wave), Vector2(bx, -s * 0.56),
	]), _a(team, a))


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
	_fill_ellipse(Vector2(0, s * 0.38 - hop), s * 0.26, s * 0.18, _a(team, 0.85))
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
	_fill_ellipse(Vector2(wig * 0.2, s * 0.15), s * 0.2, s * 0.15, _a(team, 0.9 * a))
	_eyes(Vector2(-s * 0.2 + wig * 0.2, -s * 0.18), Vector2(s * 0.2 + wig * 0.2, -s * 0.18), s * 0.11, a)


func _draw_mossling_art(s: float, col: Color, team: Color, anim_id: int, flip: float) -> void:
	var a: float = col.a
	var bob: float = _mon_walk(anim_id, 4.0) * s * 0.08
	var squish: float = sin(_anim * 3.5 + float(anim_id)) * s * 0.06
	_fill_ellipse(Vector2(-s * 0.35, s * 0.7), s * 0.32, s * 0.2, col.darkened(0.4))
	_fill_ellipse(Vector2(s * 0.35, s * 0.7), s * 0.32, s * 0.2, col.darkened(0.4))
	var body := _ellipse_pts(Vector2(0, s * 0.22 + bob), s * 0.8 + squish, s * 0.68 - squish, 18)
	_grad_poly(body, col.lightened(0.28), col.darkened(0.3), -s * 0.45, s * 0.9)
	_outline(body, _a(COL_OUTLINE, a), s * 0.14)
	_fill_ellipse(Vector2(-s * 0.2, s * 0.1 + bob), s * 0.24, s * 0.16, _a(col.lightened(0.5), 0.6 * a))
	for i in range(3):
		var ang: float = -PI * 0.5 + (float(i) - 1.0) * 0.55 + sin(_anim * 2.0 + float(i)) * 0.08
		var tip: Vector2 = Vector2(0, -s * 0.25 + bob) + Vector2.from_angle(ang) * s * 0.95
		_line(Vector2(0, -s * 0.2 + bob), tip, Color("#3f6b2c"), s * 0.12)
		_fill_ellipse(tip, s * 0.22, s * 0.12, _a(Color("#86efac"), 0.95 * a))
	_fill_ellipse(Vector2(0, s * 0.4 + bob), s * 0.3, s * 0.14, _a(team, 0.85))
	_eyes(Vector2(-s * 0.26, s * 0.12 + bob), Vector2(s * 0.26, s * 0.12 + bob), s * 0.13, a)
	_line(Vector2(-s * 0.14, s * 0.34 + bob), Vector2(s * 0.14, s * 0.34 + bob), _a(COL_OUTLINE, a), s * 0.08)
	for i in range(3):
		var ph: float = fmod(_anim * 0.8 + float(i) * 0.33 + float(anim_id) * 0.11, 1.0)
		_fill_ellipse(Vector2(-s * 0.5 + float(i) * s * 0.5, s * 0.5 + bob - ph * s * 0.9), s * 0.1, s * 0.1, _a(Color("#bef264"), (1.0 - ph) * 0.8 * a))


func _draw_bat_art(s: float, col: Color, team: Color, anim_id: int, flip: float) -> void:
	var a: float = col.a
	var flap: float = sin(_anim * 11.0 + float(anim_id) * 0.8)
	var wing_y: float = flap * s * 0.5
	for i in range(2):
		var side: float = -1.0 if i == 0 else 1.0
		var w := PackedVector2Array([
			Vector2(side * s * 0.22, 0), Vector2(side * s * 1.15, -s * 0.35 + wing_y * 0.4),
			Vector2(side * s * 0.95, s * 0.1 + wing_y * 0.2), Vector2(side * s * 0.72, s * 0.32 - wing_y * 0.2),
			Vector2(side * s * 0.5, s * 0.12), Vector2(side * s * 0.3, s * 0.3),
		])
		_grad_poly(w, col.lightened(0.15), col.darkened(0.35), -s * 0.5, s * 0.4)
		_outline(w, _a(COL_OUTLINE, a), s * 0.12)
	var hc := Vector2(0, s * 0.05)
	_blob(hc, s * 0.36, s * 0.4, col.lightened(0.25), col.darkened(0.2), s * 0.13, a, 14)
	_poly(PackedVector2Array([hc + Vector2(-s * 0.28, -s * 0.26), hc + Vector2(-s * 0.42, -s * 0.72), hc + Vector2(-s * 0.06, -s * 0.34)]), col.darkened(0.15))
	_poly(PackedVector2Array([hc + Vector2(s * 0.28, -s * 0.26), hc + Vector2(s * 0.42, -s * 0.72), hc + Vector2(s * 0.06, -s * 0.34)]), col.darkened(0.15))
	_fill_ellipse(hc + Vector2(0, s * 0.2), s * 0.18, s * 0.14, _a(team, 0.9))
	_fill_ellipse(hc + Vector2(-s * 0.13, -s * 0.04), s * 0.09, s * 0.08, _a(Color("#fde68a"), a))
	_fill_ellipse(hc + Vector2(s * 0.13, -s * 0.04), s * 0.09, s * 0.08, _a(Color("#fde68a"), a))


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
	_fill_ellipse(Vector2(0, s * 0.32 + bob), s * 0.24, s * 0.2, _a(team, 0.85))
	var hc := Vector2(0, -s * 0.42 + bob)
	var head := _chamfer_pts(Rect2(hc.x - s * 0.42, hc.y - s * 0.38, s * 0.84, s * 0.74), s * 0.16)
	_grad_poly(head, col.lightened(0.28), col.darkened(0.15), hc.y - s * 0.38, hc.y + s * 0.36)
	_outline(head, _a(COL_OUTLINE, a), s * 0.14)
	_poly(PackedVector2Array([hc + Vector2(-s * 0.36, -s * 0.28), hc + Vector2(-s * 0.62, -s * 0.85), hc + Vector2(-s * 0.14, -s * 0.38)]), col.darkened(0.2))
	_poly(PackedVector2Array([hc + Vector2(s * 0.36, -s * 0.28), hc + Vector2(s * 0.62, -s * 0.85), hc + Vector2(s * 0.14, -s * 0.38)]), col.darkened(0.2))
	var glow: float = 0.7 + 0.3 * sin(_anim * 4.0 + float(anim_id))
	_fill_ellipse(hc + Vector2(-s * 0.17, -s * 0.02), s * 0.09, s * 0.06, _a(Color("#f97316"), glow * a))
	_fill_ellipse(hc + Vector2(s * 0.17, -s * 0.02), s * 0.09, s * 0.06, _a(Color("#f97316"), glow * a))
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
	_line(Vector2(-flip * s * 0.15, s * 0.05 + bob), Vector2(flip * s * 0.3, s * 0.62 + bob), _a(team, 0.95 * a), s * 0.15)
	var hc := Vector2(flip * s * 0.05, -s * 0.44 + bob)
	var hood := PackedVector2Array([
		hc + Vector2(-s * 0.42, s * 0.28), hc + Vector2(-s * 0.34, -s * 0.42), hc + Vector2(0, -s * 0.66),
		hc + Vector2(s * 0.34, -s * 0.42), hc + Vector2(s * 0.42, s * 0.28), hc + Vector2(0, s * 0.12),
	])
	_grad_poly(hood, col.lightened(0.28), col.darkened(0.12), hc.y - s * 0.66, hc.y + s * 0.28)
	_outline(hood, _a(COL_OUTLINE, a), s * 0.13)
	_fill_ellipse(hc + Vector2(0, s * 0.02), s * 0.26, s * 0.2, Color("#0b1020"))
	var glow: float = 0.75 + 0.25 * sin(_anim * 6.0 + float(anim_id))
	_fill_ellipse(hc + Vector2(-s * 0.12, 0.0), s * 0.07, s * 0.045, _a(Color("#fb7185"), glow * a))
	_fill_ellipse(hc + Vector2(s * 0.12, 0.0), s * 0.07, s * 0.045, _a(Color("#fb7185"), glow * a))
	for i in range(2):
		var side: float = -1.0 if i == 0 else 1.0
		var base := Vector2(side * s * 0.72, s * 0.12 + bob + side * step * 0.25)
		_line(base, base + Vector2(side * s * 0.18, -s * 0.62), Color("#e2e8f0"), s * 0.1)
		_line(base, base + Vector2(-side * s * 0.12, s * 0.14), Color("#7c5a33"), s * 0.11)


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
	_line(Vector2(-s * 0.32, bob), Vector2(-s * 0.5, s * 0.84), _a(team, 0.85 * a), s * 0.12)
	_line(Vector2(s * 0.32, bob), Vector2(s * 0.5, s * 0.84), _a(team, 0.85 * a), s * 0.12)
	var chest := _chamfer_pts(Rect2(-s * 0.36, -s * 0.15 + bob, s * 0.72, s * 0.62), s * 0.12)
	_grad_poly(chest, col.lightened(0.42), col.darkened(0.05), -s * 0.15, s * 0.5)
	_outline(chest, _a(COL_OUTLINE, a), s * 0.12)
	_diamond(Vector2(0, s * 0.18 + bob), s * 0.18, _a(team.lightened(0.2), glow * a), _a(COL_OUTLINE, a))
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
	_fill_ellipse(Vector2(0, s * 0.34 + bob), s * 0.36, s * 0.28, _a(team, 0.75))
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
	_line(hc + Vector2(-s * 0.18, -s * 0.24), hc + Vector2(-s * 0.62, -s * 0.72), Color("#f5e6c8"), s * 0.14)
	_line(hc + Vector2(s * 0.08, -s * 0.3), hc + Vector2(-s * 0.2, -s * 0.86), Color("#f5e6c8"), s * 0.12)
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
		_fill_ellipse(Vector2(side2 * s * 0.94, -s * 0.12 + bob), s * 0.16, s * 0.16, _a(team, 0.9 * a))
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
	_fill_ellipse(Vector2(0, s * 0.05 + bob), s * 0.3, s * 0.3, _a(team, 0.32 * glow * a))
	_diamond(Vector2(0, s * 0.05 + bob), s * 0.2, _a(team.lightened(0.2), glow * a), _a(COL_OUTLINE, a))
	var hc := Vector2(0, -s * 0.66 + bob)
	var head := _chamfer_pts(Rect2(hc.x - s * 0.34, hc.y - s * 0.3, s * 0.68, s * 0.56), s * 0.12)
	_grad_poly(head, col.lightened(0.28), col.darkened(0.2), hc.y - s * 0.3, hc.y + s * 0.26)
	_outline(head, _a(COL_OUTLINE, a), s * 0.14)
	_line(hc + Vector2(-s * 0.24, -s * 0.14), hc + Vector2(-s * 0.52, -s * 0.5), col.lightened(0.35), s * 0.14)
	_line(hc + Vector2(s * 0.24, -s * 0.14), hc + Vector2(s * 0.52, -s * 0.5), col.lightened(0.35), s * 0.14)
	_fill_ellipse(hc + Vector2(-s * 0.14, 0.0), s * 0.085, s * 0.06, _a(Color("#fde047"), glow * a))
	_fill_ellipse(hc + Vector2(s * 0.14, 0.0), s * 0.085, s * 0.06, _a(Color("#fde047"), glow * a))
	var hx: float = flip * s * 1.28
	_line(Vector2(hx, s * 0.72), Vector2(hx, -s * 0.62 + bob), Color("#6b4a2c"), s * 0.17)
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
			var pc: Color = e.get("color", Color.WHITE)
			_ring(pp, 10.0 + 44.0 * t, _a(pc, (1.0 - t) * 0.9), maxf(1.0, 3.4 - 2.0 * t))
			_ring(pp, 4.0 + 26.0 * t, _a(pc.lightened(0.35), (1.0 - t) * 0.7), 2.0)
			for k in range(6):
				var ang: float = float(k) * TAU / 6.0 + t * 3.0
				var q: Vector2 = pp + Vector2(cos(ang), sin(ang) * 0.72) * (10.0 + 34.0 * t)
				_fill_ellipse(q, 3.2 * (1.0 - t) + 1.0, 3.2 * (1.0 - t) + 1.0, _a(pc.lightened(0.55), 1.0 - t), 10)


func _muzzle_rays(from: Vector2, dir: Vector2, col: Color, core: Color, fade: float, n: int, len_min: float, len_max: float, spread: float, seed_i: int) -> void:
	var base: float = dir.angle()
	for i in range(n):
		var ha: float = _hash(seed_i * 13 + i, 3)
		var ang: float = base + (ha * 2.0 - 1.0) * spread
		var dv := Vector2(cos(ang), sin(ang))
		var ln: float = (len_min + (len_max - len_min) * _hash(seed_i + i, 7)) * (0.6 + 0.4 * fade)
		_line(from + dv * 2.0, from + dv * ln, _a(col.lightened(0.25), 0.85 * fade), 2.0)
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
				_line(from + off, from + off + dir * (14.0 + 4.0 * mf), _a(Color("#ffb3c1"), 0.85 * fade), 2.2)
			_fill_ellipse(from, 5.0 + 2.0 * fade, 5.0 + 2.0 * fade, _a(core, 0.95 * fade), 12)
		"cannon":
			var reach: float = 14.0 * (0.6 + 0.4 * fade)
			var cone := PackedVector2Array([from + side * 2.5, from + dir * reach + side * 6.0, from + dir * reach - side * 6.0, from - side * 2.5])
			_poly(cone, _a(col, 0.85 * fade))
			_fill_ellipse(from + side * 5.0, 3.0 + 1.5 * fade, 3.0 + 1.5 * fade, _a(Color("#8b8fa3"), 0.4 * fade), 10)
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
				_diamond(p, 3.0 * (0.5 + 0.5 * fade), _a(Color("#e0f2fe"), 0.9 * fade), Color(0, 0, 0, 0))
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
			_poly(fe, _a(Color("#ff922b"), 0.95))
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
					_diamond(sp, 2.4, _a(Color("#67e8f9"), 0.75 * (1.0 - u)), Color(0, 0, 0, 0))
			var hex := PackedVector2Array([
				p + dir * 8.0, p + dir * 3.0 + side * 3.0, p - dir * 5.0 + side * 3.0,
				p - dir * 8.0, p - dir * 5.0 - side * 3.0, p + dir * 3.0 - side * 3.0,
			])
			_poly(hex, col.lightened(0.1))
			_outline(hex, _a(Color("#0b1a2e"), 0.9), 1.2)
			_line(p - dir * 5.0, p + dir * 5.0, _a(core, 1.0), 2.0)
		"watcher":
			if lod == 0:
				_line(_clamp_fx_y(from, 2.0), p, _a(Color("#a78bfa"), 0.25), 1.5)
			_fill_ellipse(p, 6.6, 6.6, _a(COL_OUTLINE, 0.85), 12)
			_fill_ellipse(p, 5.0, 5.0, col, 12)
			_ring(p, 8.0, _a(Color("#c4b5fd"), 0.9), 1.6, 16)
			_fill_ellipse(p, 2.25, 2.25, core, 10)
		"cannon":
			var ball_p: Vector2 = _clamp_fx_y(p, 7.0)
			if lod == 0:
				_fill_ellipse(Vector2(ball_p.x, to.y + 12.0), 10.0, 4.0, Color(0, 0, 0, 0.22), 10)
				for i in range(3):
					var su: float = clampf(u - 0.12 * float(i + 1), 0.0, 1.0)
					if su <= 0.0:
						continue
					var sp: Vector2 = _arc_pos(from, to, su, amp) + side * (float(i) - 1.0) * 3.0
					_fill_ellipse(sp, 4.0 - 0.7 * float(i), 4.0 - 0.7 * float(i), _a(Color("#8b8fa3"), 0.25 * (1.0 - 0.25 * float(i))), 10)
			_fill_ellipse(ball_p, 7.5, 7.5, _a(COL_OUTLINE, 0.85), 12)
			_fill_ellipse(ball_p, 6.5, 6.5, fx["shell"], 12)
			_ring(ball_p, 5.6, _a(Color("#ffb347"), 0.95), 2.0, 16)
			_fill_ellipse(ball_p + Vector2(-1.8, -1.8), 2.2, 2.2, core, 10)
		"venom":
			if lod == 0:
				_fill_ellipse(Vector2(p.x, to.y + 12.0), 10.0, 4.0, Color(0, 0, 0, 0.22), 10)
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
			_fill_ellipse(pm, 8.0 + 3.0 * u_miss, 8.0 + 3.0 * u_miss, _a(Color("#9ca3af"), 0.28 * fade_m), 10)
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
			_line(fa, ha, _a(Color("#ff4f7b"), 0.45 * beam_a), 7.0)
			_line(fa, ha, _a(Color("#ffb3c1"), 0.8 * beam_a), 4.0)
			_line(fa, ha, _a(Color("#fff5f5"), beam_a), 2.5)
			if t_sec < travel:
				_fill_ellipse(ha, 8.0, 8.0, _a(Color("#ff4f7b"), 0.45 * beam_a), 12)
				_fill_ellipse(ha, 5.0, 5.0, _a(Color("#fff5f5"), beam_a), 12)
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
		_line(center + sd * reach * 0.28, center + sd * reach, _a(col.lightened(0.35), fade * 0.95), maxf(1.0, 2.4 * fade))
		_line(center + sd * reach * 0.42, center + sd * reach * 0.88, _a(Color("#ffffff"), fade * 0.75), maxf(0.8, 1.2 * fade))


func _draw_shot_impact(center: Vector2, col: Color, k: float, seed_i: int, ttype: String, r_eff: float, dir: Vector2, side: Vector2, lod: int) -> void:
	if k >= 1.0:
		return
	var fade: float = pow(1.0 - k, 1.6)
	var ring_r: float = r_eff * (0.35 + 0.65 * (1.0 - (1.0 - k) * (1.0 - k)))
	_ring(center, ring_r, _a(col.lightened(0.35), fade * 0.9), maxf(1.2, 2.4 * fade + 0.6), 20)
	var core_r: float = clampf(r_eff * 0.36, 6.0, 13.0) * pow(1.0 - k, 0.8)
	if core_r > 0.3:
		_fill_ellipse(center, core_r * 1.18, core_r * 1.18, _a(Color("#fff6e0"), minf(1.0, fade * 1.15)), 12)
		_fill_ellipse(center, core_r * 0.72, core_r * 0.72, _a(Color("#ffffff"), fade), 12)
	if fade < 0.15:
		return
	if ttype == "cannon":
		_ring(center, r_eff * (0.22 + 0.62 * k), _a(Color("#fff4d6"), fade * 0.6), maxf(1.0, 2.2 * fade), 20)
		if lod == 0:
			_ring(center + Vector2(0, 12.0), 86.0 * (0.6 + 0.4 * k), _a(Color("#ffd08a"), 0.20 * fade), 1.4, 28)
	if ttype == "watcher":
		_ring(center, r_eff * (0.5 + 0.5 * k), _a(Color("#e9d5ff"), fade * 0.6), 1.6, 16)
	if ttype == "venom" and lod == 0:
		_fill_ellipse(center + Vector2(0, 10.0), 20.0 * (0.6 + 0.4 * k), 9.0 * (0.6 + 0.4 * k), _a(Color("#4ade80"), 0.32 * fade), 12)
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
				_line(fp, fp + fd * 5.0, _a(Color("#ff922b"), fade * 0.85), 2.0)
		"frost":
			for i in range(6):
				var ang: float = dir.angle() + (float(i) - 2.5) / 2.5 * 1.1
				var fp2: Vector2 = center + Vector2(cos(ang), sin(ang)) * r_eff * (0.45 + 0.55 * k)
				_diamond(fp2, (3.5 + 1.5 * _hash(seed_i + i, 17)) * fade + 0.4, _a(Color("#e0f2fe"), fade), Color(0, 0, 0, 0))
			var cross: float = 4.0 * (1.0 - k * 0.5)
			_line(center + Vector2(-cross, 0), center + Vector2(cross, 0), _a(Color("#ffffff"), fade), 2.0)
			_line(center + Vector2(0, -cross), center + Vector2(0, cross), _a(Color("#ffffff"), fade), 2.0)
		"watcher":
			for i in range(8):
				var wa: float = TAU * float(i) / 8.0 + _hash(seed_i + i, 41) * 0.3
				var wd := Vector2(cos(wa), sin(wa))
				var r0: float = r_eff * 0.4 + 6.0 * k
				_line(center + wd * r0, center + wd * (r0 + 6.0 + 4.0 * _hash(seed_i + i, 43)), _a(Color("#e9d5ff"), fade * 0.85), 1.8)
		"tesla":
			for i in range(5):
				var ta: float = TAU * (float(i) / 5.0 + _hash(seed_i, i + 51) * 0.4)
				var tp: Vector2 = center + Vector2(cos(ta), sin(ta)) * r_eff * (0.35 + 0.6 * k)
				var mid: Vector2 = center.lerp(tp, 0.5) + Vector2(-sin(ta), cos(ta)) * 4.0 * (0.5 + _hash(seed_i + i, 59))
				_line(center.lerp(tp, 0.3), mid, _a(Color("#fff36b"), fade), 2.0)
				_line(mid, tp, _a(Color("#fffbe6"), fade), 1.6)
		"sniper":
			var prog: float = 0.55 + 0.45 * k
			_line(center - dir * r_eff * 1.3 * prog, center + dir * r_eff * 1.3 * prog, _a(Color("#fff5f5"), fade), maxf(1.0, 2.4 * fade))
			_line(center - side * r_eff * 0.72 * prog, center + side * r_eff * 0.72 * prog, _a(Color("#ffb3c1"), fade * 0.9), maxf(1.0, 2.0 * fade))
		"cannon":
			if lod < 2:
				for i in range(4):
					var ca: float = TAU * (float(i) / 4.0 + _hash(seed_i, i + 21) * 0.3)
					var cp: Vector2 = center + Vector2(cos(ca), sin(ca)) * r_eff * 0.55 * k
					_fill_ellipse(cp, 5.5 * fade + 1.0, 5.5 * fade + 1.0, _a(Color("#4b5162"), fade * 0.6), 10)
		"venom":
			if lod < 2:
				for i in range(6):
					var va: float = TAU * (float(i) / 6.0 + _hash(seed_i, i + 41) * 0.35)
					var vp: Vector2 = center + Vector2(cos(va), sin(va)) * r_eff * (0.25 + 0.75 * k) + Vector2(0, 6.0 * k * k)
					_fill_ellipse(vp, 3.4 * fade + 0.8, 3.4 * fade + 0.8, _a(Color("#86efac"), fade * 0.9), 10)
		"flame":
			if lod < 2:
				for i in range(3):
					var ea: float = TAU * (float(i) / 3.0 + _hash(seed_i, i + 61) * 0.35)
					var ep: Vector2 = center + Vector2(cos(ea), sin(ea) * 0.8) * r_eff * (0.2 + 0.7 * k) + Vector2(0, -8.0 * k)
					_fill_ellipse(ep, 4.2 * fade + 0.8, 4.6 * fade + 0.8, _a(Color("#ffb347"), fade * 0.8), 10)
					_fill_ellipse(ep + Vector2(0, -1.5), 2.2 * fade + 0.5, 2.4 * fade + 0.5, _a(Color("#fff3a0"), fade * 0.9), 10)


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
			_line(bp, bp + bdir * (8.0 + 6.0 * hb), _a(col, 0.75 * alpha), 2.0)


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
		_text_center(txt, pos + Vector2(-1.5, 0), size, Color(0.04, 0.06, 0.1, (1.0 - t * 0.7) * 0.85))
		_text_center(txt, pos + Vector2(1.5, 0), size, Color(0.04, 0.06, 0.1, (1.0 - t * 0.7) * 0.85))
		_text_center(txt, pos + Vector2(0, 1.5), size, Color(0.04, 0.06, 0.1, (1.0 - t * 0.7) * 0.85))
		_text_center(txt, pos, size, _a(col, 1.0 - t * t))
