extends RefCounted
## 局內繪圖快取（DrawCache）：用一個隱藏 SubViewport 將靜態場地／怪獸 sprite 烘成 Texture2D，
## 之後每 frame 只畫一張 texture，唔使 _draw 每 frame 重畫幾千個向量指令。
##
## - auto 模式喺 headless（--headless，冇 GPU renderer）自動停用，測試／dedicated server 唔受影響。
## - `--draw-cache=off` 強制用返原本程序繪圖（A/B 對照）。
## - 烘圖失敗（讀唔到圖／全透明）連續 3 次就永久轉 fallback（程序繪圖），唔會卡住。
## - 每 frame 由 main 叫一次 pump()：同一時間只烘一個 job，每次用一個 frame 等 RenderingServer.frame_post_draw。
## - 呼叫方（battle_view）負責喺 draw_fn 入面畫嘢；job["stale"] = true 代表 job 已過期，唔會存入快取。

const MAX_FAIL_STREAK := 3
const MAX_ATTEMPTS_PER_JOB := 3
const MAX_PENDING := 96


class BakeSheet extends Node2D:
	## SubViewport 入面嘅畫布：_draw 時叫返 draw_fn 畫 job。
	var draw_fn: Callable
	var job: Dictionary = {}
	var gen: int = 0
	var drawn_gen: int = 0

	func _draw() -> void:
		drawn_gen += 1
		if draw_fn.is_valid():
			draw_fn.call(self, job)


var _enabled: bool = false
var _state: String = "off"
var _host: Node = null
var _vp: SubViewport = null
var _sheet: BakeSheet = null
var _tex: Dictionary = {}
var _pending: Array = []
var _pending_keys: Dictionary = {}
var _cur: Dictionary = {}
var _busy: bool = false
var _baked: int = 0
var _failed: int = 0
var _dropped: int = 0
var _fail_streak: int = 0


## mode: "auto" | "on" | "off"（亦接受 0／false／no 當 off）。
func setup(host: Node, mode: String = "auto") -> void:
	_host = host
	_tex.clear()
	_pending.clear()
	_pending_keys.clear()
	_cur = {}
	_busy = false
	_baked = 0
	_failed = 0
	_dropped = 0
	_fail_streak = 0
	var m: String = mode.strip_edges().to_lower()
	var want: bool = true
	if m in ["off", "0", "false", "no"]:
		want = false
		_state = "off-arg"
	elif m in ["auto", ""] and DisplayServer.get_name() == "headless":
		want = false
		_state = "off-headless"
	elif host == null or not is_instance_valid(host) or not host.is_inside_tree():
		want = false
		_state = "off-nohost"
	else:
		_state = "on"
	_enabled = want
	if not want:
		return
	_vp = SubViewport.new()
	_vp.name = "DrawCacheViewport"
	_vp.transparent_bg = true
	_vp.disable_3d = true
	_vp.gui_disable_input = true
	_vp.handle_input_locally = false
	_vp.snap_2d_transforms_to_pixel = true
	_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_vp.size = Vector2i(16, 16)
	host.add_child(_vp)
	_sheet = BakeSheet.new()
	_sheet.name = "BakeSheet"
	_vp.add_child(_sheet)


func is_on() -> bool:
	return _enabled


## "on" / "fallback" / "off-arg" / "off-headless" / "off-nohost" / "off"
func state() -> String:
	if _enabled:
		return "on"
	return _state


func stats() -> Dictionary:
	return {
		"baked": _baked,
		"failed": _failed,
		"dropped": _dropped,
		"queued": _pending.size(),
		"cached": _tex.size(),
	}


func get_tex(key: String) -> Texture2D:
	return _tex.get(key)


## 排隊烘圖；同一個 key 只會排一次；priority=true 會插隊（例如起塔後場地要即刻重烘）。
## payload 一定要有 "size": Vector2i（SubViewport 大細）；battle_view 另外會加自己嘅欄位。
func request(key: String, payload: Dictionary, priority: bool = false) -> void:
	if not _enabled or key == "":
		return
	if _tex.has(key) or _pending_keys.has(key):
		return
	if _busy and str(_cur.get("key", "")) == key:
		return
	var job: Dictionary = payload.duplicate()
	job["key"] = key
	_pending_keys[key] = true
	while _pending.size() >= MAX_PENDING:
		# 滿咗：普通 job 掉最舊（頭），priority job 掉最尾（留返優先 job 喺前面）
		var old: Dictionary = _pending.pop_back() if priority else _pending.pop_front()
		_pending_keys.erase(str(old.get("key", "")))
	if priority:
		_pending.push_front(job)
	else:
		_pending.append(job)


## 每 frame 叫一次：唔忙就攞下一個 job 開烘（async，唔會 block 主 loop）。
func pump(draw_fn: Callable) -> void:
	if not _enabled or _busy or _sheet == null or _vp == null:
		return
	if _cur.is_empty():
		while not _pending.is_empty():
			var job: Dictionary = _pending.pop_front()
			var k: String = str(job.get("key", ""))
			_pending_keys.erase(k)
			if _tex.has(k):
				continue
			_cur = job
			break
		if _cur.is_empty():
			return
	_busy = true
	_run_job(draw_fn)


func _run_job(draw_fn: Callable) -> void:
	var job: Dictionary = _cur
	var key: String = str(job.get("key", ""))
	var size: Vector2i = job.get("size", Vector2i(16, 16))
	if size.x <= 0 or size.y <= 0:
		_finish_job(job, null)
		return
	_vp.size = size
	_sheet.job = job
	_sheet.draw_fn = draw_fn
	_sheet.gen += 1
	var want: int = _sheet.gen
	_sheet.queue_redraw()
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var img: Image = null
	for _attempt in range(MAX_ATTEMPTS_PER_JOB):
		await RenderingServer.frame_post_draw
		if not is_instance_valid(_vp) or not is_instance_valid(_sheet):
			_cur = {}
			_busy = false
			return
		if _sheet.drawn_gen >= want:
			var vt: Texture2D = _vp.get_texture()
			if vt != null:
				img = vt.get_image()
			break
		# 未畫到：再叫一次 redraw + 下 frame 再等
		_sheet.queue_redraw()
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_finish_job(job, img, size if img != null else Vector2i.ZERO)


func _finish_job(job: Dictionary, img: Image, size: Vector2i = Vector2i.ZERO) -> void:
	var key: String = str(job.get("key", ""))
	_cur = {}
	_busy = false
	if _sheet != null and is_instance_valid(_sheet):
		_sheet.job = {}
		_sheet.draw_fn = Callable()
	if bool(job.get("stale", false)):
		_dropped += 1
		return
	if _valid_image(img, size):
		if img.get_format() != Image.FORMAT_RGBA8:
			img.convert(Image.FORMAT_RGBA8)
		# 透明底 SubViewport 讀返嚟嘅圖係預乘 alpha（colour 已經乘咗 a）；
		# 之後用普通 mix blend 畫會再乘一次 a，半透明部位／AA 邊會變淡。sprite 先還原 straight alpha。
		if str(job.get("kind", "")) == "creep":
			img = unpremultiply_alpha(img)
		_tex[key] = ImageTexture.create_from_image(img)
		_baked += 1
		_fail_streak = 0
		_purge_superseded(key)
	else:
		_failed += 1
		_fail_streak += 1
		if _fail_streak >= MAX_FAIL_STREAK:
			_fallback()


func _valid_image(img: Image, size: Vector2i) -> bool:
	if img == null or img.is_empty():
		return false
	if img.get_width() != size.x or img.get_height() != size.y:
		return false
	return not img.is_invisible()


## 預乘 alpha（rgb 已乘 a）→ straight alpha（rgb = premul * 255 / a，clamp 255）。
## 只改 0 < a < 255 嘅 pixel；全不透明（場地圖）或者冇半透明 pixel 嘅圖會原樣 return，唔使複製。
static func unpremultiply_alpha(img: Image) -> Image:
	if img == null or img.is_empty() or img.get_format() != Image.FORMAT_RGBA8:
		return img
	var data: PackedByteArray = img.get_data()
	var count: int = data.size()
	var changed: bool = false
	var i: int = 0
	while i < count:
		var a: int = data[i + 3]
		if a > 0 and a < 255:
			data[i] = mini(255, (data[i] * 255 + (a >> 1)) / a)
			data[i + 1] = mini(255, (data[i + 1] * 255 + (a >> 1)) / a)
			data[i + 2] = mini(255, (data[i + 2] * 255 + (a >> 1)) / a)
			changed = true
		i += 4
	if not changed:
		return img
	return Image.create_from_data(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8, data)


## 場地 texture key 係 "lane:<i>|<owner>|<tower_sig>"：新 key 存入後，同線舊 key 全部掉走（最多 4 張場地）。
func _purge_superseded(key: String) -> void:
	if not key.begins_with("lane:"):
		return
	var bar: int = key.find("|")
	if bar <= 0:
		return
	var lane_prefix: String = key.substr(0, bar + 1)
	for k in _tex.keys():
		if k != key and str(k).begins_with(lane_prefix):
			_tex.erase(k)


func _fallback() -> void:
	push_warning("[draw_cache] 烘圖連續失敗 %d 次，改用程序繪圖" % _fail_streak)
	_enabled = false
	_state = "fallback"
	_pending.clear()
	_pending_keys.clear()
	_cur = {}
	_tex.clear()
	if _sheet != null and is_instance_valid(_sheet):
		_sheet.job = {}
		_sheet.draw_fn = Callable()
	if _vp != null and is_instance_valid(_vp):
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
