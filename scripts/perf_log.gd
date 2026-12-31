extends RefCounted
## 研發用局內性能記錄（CSV）。
## Client 每 frame 一行、server 每 sim tick 一行；用嚟事後追查卡頓來源。
## 檔頭有 `# key=value` 中繼資料，跟住一行 column header，結尾有 `# summary <col> ...`
## （avg／p50／p95／p99／max／over_budget）同 `# rows=N`。
## 唔用 class_name；由 main.gd／game_server.gd preload。詳見 docs/perf-log.md。

const DEFAULT_SUBDIR := "perf_logs"

var path: String = ""
var columns: Array = []
var row_count: int = 0

var _file: FileAccess = null
var _summary_specs: Array = []        # [{col, idx, budget}]
var _summary_by_idx: Dictionary = {}  # column idx -> col name
var _summary_vals: Dictionary = {}    # col -> Array[float]
var _last_flush_ms: int = 0


## 預設 `user://perf_logs`（Linux：~/.local/share/godot/app_userdata/Lane Tower Wars/perf_logs）。
static func resolve_dir(dir_override: String = "") -> String:
	var d: String = dir_override.strip_edges()
	if d != "":
		if d.begins_with("user://") or d.begins_with("res://"):
			d = ProjectSettings.globalize_path(d)
		return d
	return OS.get_user_data_dir().path_join(DEFAULT_SUBDIR)


## `<dir>/<prefix>_<YYYYMMDD-HHMMSS>_p<pid>.csv`，並確保目錄存在。
static func make_path(prefix: String, dir_override: String = "") -> String:
	var dir: String = resolve_dir(dir_override)
	DirAccess.make_dir_recursive_absolute(dir)
	var safe_prefix: String = prefix
	for bad in ["/", "\\", ":", " ", "*", "?", "\"", "<", ">", "|"]:
		safe_prefix = safe_prefix.replace(bad, "_")
	var dt: Dictionary = Time.get_datetime_dict_from_system()
	var stamp: String = "%04d%02d%02d-%02d%02d%02d" % [
		int(dt.get("year", 0)), int(dt.get("month", 0)), int(dt.get("day", 0)),
		int(dt.get("hour", 0)), int(dt.get("minute", 0)), int(dt.get("second", 0)),
	]
	return dir.path_join("%s_%s_p%d.csv" % [safe_prefix, stamp, OS.get_process_id()])


## summary: [{col, budget}]（budget <= 0 表示唔計 over_budget）。
func open(p_path: String, p_columns: Array, meta: Dictionary = {}, summary: Array = []) -> bool:
	if _file != null:
		close({})
	path = p_path
	columns = p_columns.duplicate()
	row_count = 0
	_summary_specs = []
	_summary_by_idx = {}
	_summary_vals = {}
	for s in summary:
		var col_name: String = ""
		var budget: float = -1.0
		if s is Dictionary:
			col_name = str(s.get("col", ""))
			budget = float(s.get("budget", -1.0))
		else:
			col_name = str(s)
		var idx: int = columns.find(col_name)
		if idx >= 0:
			_summary_specs.append({"col": col_name, "idx": idx, "budget": budget})
			_summary_by_idx[idx] = col_name
			_summary_vals[col_name] = []
	_file = FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		push_warning("[perf] cannot write %s (err %d)" % [path, FileAccess.get_open_error()])
		return false
	_last_flush_ms = Time.get_ticks_msec()
	for key in meta.keys():
		_file.store_line("# %s=%s" % [str(key), _clean_meta(str(meta[key]))])
	_file.store_line(",".join(PackedStringArray(columns)))
	return true


func is_open() -> bool:
	return _file != null


func row(values: Array) -> void:
	if _file == null:
		return
	var n: int = columns.size()
	var out := PackedStringArray()
	for i in range(n):
		var v = values[i] if i < values.size() else null
		out.append(_format(v))
		if _summary_by_idx.has(i) and (typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT):
			var col_name: String = str(_summary_by_idx[i])
			var arr: Array = _summary_vals[col_name]
			arr.append(float(v))
	_file.store_line(",".join(out))
	row_count += 1
	var now: int = Time.get_ticks_msec()
	if now - _last_flush_ms >= 1000:
		_file.flush()
		_last_flush_ms = now


func close(extra_meta: Dictionary = {}) -> void:
	if _file == null:
		return
	for s in _summary_specs:
		var col_name: String = str(s["col"])
		var vals: Array = _summary_vals.get(col_name, [])
		if vals.is_empty():
			continue
		vals.sort()
		var n: int = vals.size()
		var total: float = 0.0
		for v in vals:
			total += float(v)
		var budget: float = float(s["budget"])
		var over: int = 0
		if budget > 0.0:
			for v in vals:
				if float(v) > budget:
					over += 1
		var line: String = "# summary %s n=%d avg=%.2f p50=%.2f p95=%.2f p99=%.2f max=%.2f" % [
			col_name, n, total / float(n),
			percentile(vals, 0.50), percentile(vals, 0.95), percentile(vals, 0.99),
			float(vals[n - 1]),
		]
		if budget > 0.0:
			line += " budget_ms=%.2f over_budget=%d" % [budget, over]
		_file.store_line(line)
	for key in extra_meta.keys():
		_file.store_line("# %s=%s" % [str(key), _clean_meta(str(extra_meta[key]))])
	_file.store_line("# rows=%d" % row_count)
	_file.flush()
	_file.close()
	_file = null
	_summary_specs = []
	_summary_by_idx = {}
	_summary_vals = {}


## sorted_vals 必須已排序；用線性插值（同 numpy percentile 一樣）。
static func percentile(sorted_vals: Array, p: float) -> float:
	var n: int = sorted_vals.size()
	if n <= 0:
		return 0.0
	var t: float = clampf(p, 0.0, 1.0) * float(n - 1)
	var lo: int = int(floor(t))
	var hi: int = mini(lo + 1, n - 1)
	var frac: float = t - float(lo)
	return lerpf(float(sorted_vals[lo]), float(sorted_vals[hi]), frac)


static func _clean_meta(s: String) -> String:
	return s.replace("\r", " ").replace("\n", " ")


static func _format(v) -> String:
	if v == null:
		return ""
	var tv: int = typeof(v)
	if tv == TYPE_BOOL:
		return "1" if bool(v) else "0"
	if tv == TYPE_INT:
		return str(int(v))
	if tv == TYPE_FLOAT:
		var f: float = float(v)
		if is_nan(f) or is_inf(f):
			return ""
		return "%.2f" % f
	if tv == TYPE_STRING or tv == TYPE_STRING_NAME:
		var s: String = str(v)
		if s.contains(",") or s.contains("\"") or s.contains("\n"):
			return "\"" + s.replace("\"", "\"\"") + "\""
		return s
	return _format(str(v))
