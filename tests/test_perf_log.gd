extends SceneTree
## 內檢 CSV（scripts/perf_log.gd）＋ server perf config＋ server 一場短局寫檔 測試。
## 執行：Godot --headless --path <project> -s res://tests/test_perf_log.gd

const PerfLog = preload("res://scripts/perf_log.gd")
const ServerConfig = preload("res://server/server_config.gd")
const GameServer = preload("res://server/game_server.gd")
const NetClient = preload("res://scripts/net/net_client.gd")

var _checks: int = 0
var _failures: Array = []


func _check(cond: bool, label: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(label)


func _initialize() -> void:
	print("== test_perf_log ==")
	var tmp: String = OS.get_temp_dir().path_join("ltw_perf_test_%d" % Time.get_ticks_usec())
	_test_perf_log_unit(tmp)
	_test_percentile()
	_test_server_config()
	_test_net_client_helpers()
	_test_server_match_writes_csv(tmp)
	_cleanup_dir(tmp)
	if _failures.is_empty():
		print("ALL TESTS PASSED (%d checks)" % _checks)
		quit(0)
	else:
		print("TESTS FAILED: %d failures / %d checks" % [_failures.size(), _checks])
		for f in _failures:
			print("  FAIL: " + str(f))
		quit(1)


func _test_perf_log_unit(tmp: String) -> void:
	_check(PerfLog.resolve_dir(tmp) == tmp, "resolve_dir override")
	_check(str(PerfLog.resolve_dir("")).ends_with("perf_logs"), "resolve_dir default ends perf_logs")
	var path: String = PerfLog.make_path("unit", tmp)
	_check(path.begins_with(tmp) and path.get_file().begins_with("unit_") and path.ends_with(".csv"), "make_path name (%s)" % path)
	_check(DirAccess.dir_exists_absolute(tmp), "make_path creates dir")
	var pl = PerfLog.new()
	var ok: bool = pl.open(path, ["a", "b", "c", "s"], {"role": "test", "note": "x,y"}, [{"col": "a", "budget": 5.0}])
	_check(ok and pl.is_open(), "open ok")
	pl.row([1.0, 2, "x\"y", "hello, world"])
	pl.row([3.0, 4, null, "plain"])
	pl.row([7.0, 8, true, "ok"])
	pl.close({"extra": "done"})
	_check(not pl.is_open() and pl.row_count == 3, "closed after 3 rows")
	var text: String = FileAccess.get_file_as_string(path)
	var lines: PackedStringArray = text.split("\n", false)
	_check(lines.size() >= 9, "file line count (%d)" % lines.size())
	_check(lines[0] == "# role=test", "meta role line")
	_check(lines[1] == "# note=x,y", "meta note line")
	_check(lines[2] == "a,b,c,s", "header line (%s)" % lines[2])
	_check(lines[3] == "1.00,2,\"x\"\"y\",\"hello, world\"", "row escaping (%s)" % lines[3])
	_check(lines[4] == "3.00,4,,plain", "row null (%s)" % lines[4])
	_check(lines[5] == "7.00,8,1,ok", "row bool (%s)" % lines[5])
	var summary: String = ""
	for ln in lines:
		if str(ln).begins_with("# summary a "):
			summary = str(ln)
	_check(summary == "# summary a n=3 avg=3.67 p50=3.00 p95=6.60 p99=6.92 max=7.00 budget_ms=5.00 over_budget=1", "summary line (%s)" % summary)
	_check(text.contains("# extra=done"), "extra meta")
	_check(text.contains("# rows=3"), "rows meta")


func _test_percentile() -> void:
	_check(is_equal_approx(PerfLog.percentile([1.0, 2.0, 3.0, 4.0], 0.5), 2.5), "percentile 50 linear")
	_check(is_equal_approx(PerfLog.percentile([5.0], 0.9), 5.0), "percentile single")
	_check(is_equal_approx(PerfLog.percentile([], 0.5), 0.0), "percentile empty")
	_check(is_equal_approx(PerfLog.percentile([1.0, 10.0], 1.0), 10.0), "percentile max")


func _test_server_config() -> void:
	var d: Dictionary = ServerConfig.parse([])
	_check(str(d.get("perf_log", "")) == "auto", "default perf_log auto")
	_check(str(d.get("perf_log_dir", "x")) == "", "default perf_log_dir empty")
	_check(str(ServerConfig.parse(["--perf-log=on"]).get("perf_log", "")) == "on", "flag --perf-log=on")
	_check(str(ServerConfig.parse(["--perf-log", "off"]).get("perf_log", "")) == "off", "flag --perf-log off")
	_check(str(ServerConfig.parse(["--no-perf-log"]).get("perf_log", "")) == "off", "flag --no-perf-log")
	_check(str(ServerConfig.parse(["--perf-log-dir=/tmp/x"]).get("perf_log_dir", "")) == "/tmp/x", "flag --perf-log-dir=")
	_check(str(ServerConfig.parse(["--perf-log", "bogus"]).get("perf_log", "")) == "auto", "invalid perf_log ignored")
	# 回歸：未知無值 flag（--exit-on-end）唔可以吞咗下一個 flag（曾令 exported server 收唔到 --perf-log=on）
	var after_exit: Dictionary = ServerConfig.parse(["--exit-on-end", "--perf-log=on", "--perf-log-dir=/tmp/y"])
	_check(str(after_exit.get("perf_log", "")) == "on", "--exit-on-end does not swallow --perf-log=on")
	_check(str(after_exit.get("perf_log_dir", "")) == "/tmp/y", "--exit-on-end does not swallow --perf-log-dir=")
	_check(bool(after_exit.get("exit_on_end", false)) == true, "--exit-on-end sets exit_on_end")
	_check(str(ServerConfig.parse(["--unknown-flag", "--perf-log", "on"]).get("perf_log", "")) == "on", "unknown no-value flag does not swallow following flag")
	_check(str(ServerConfig.parse(["--perf-log", "--perf-log-dir=/tmp/z"]).get("perf_log", "")) == "auto", "--perf-log without value ignored")
	_check(ServerConfig.USAGE.contains("--perf-log="), "usage mentions --perf-log")
	_check(ServerConfig.USAGE.contains("--perf-log-dir="), "usage mentions --perf-log-dir")


func _test_net_client_helpers() -> void:
	var nc = NetClient.new()
	_check(nc.last_snapshot_bytes == 0 and nc.snapshot_bytes_received == 0, "net_client byte counters default 0")
	_check(nc.snapshot_age_ms() == -1, "snapshot_age_ms -1 before first snapshot")
	nc._last_snapshot_ms = Time.get_ticks_msec() - 120
	var age: int = int(nc.snapshot_age_ms())
	_check(age >= 115 and age < 600, "snapshot_age_ms elapsed (%d)" % age)


func _test_server_match_writes_csv(tmp: String) -> void:
	var dir: String = tmp.path_join("srv")
	var cfg: Dictionary = {
		"bind": "127.0.0.1", "port": 0, "humans": 0, "max_clients": 4,
		"time_limit": 0.5, "overtime": 0.0, "seed": 42, "ready_timeout": 0.2,
		"snapshot_hz": 10.0, "exit_on_end": false, "exit_delay": 0.0,
		"perf_log": "on", "perf_log_dir": dir,
	}
	var srv = GameServer.new()
	var err: int = srv.start(cfg)
	_check(err == OK, "server start ok (err %d)" % err)
	if err != OK:
		srv.free()
		return
	var guard: int = 0
	while srv.phase == "running" and guard < 400:
		srv.advance(1.0 / 30.0)
		guard += 1
	_check(srv.phase == "ended", "server match ended (phase %s)" % str(srv.phase))
	srv.stop()
	srv.free()
	var files: PackedStringArray = []
	if DirAccess.dir_exists_absolute(dir):
		for f in DirAccess.get_files_at(dir):
			if str(f).begins_with("server_") and str(f).ends_with(".csv"):
				files.append(str(f))
	_check(files.size() == 1, "server wrote 1 perf csv (%d)" % files.size())
	if files.is_empty():
		return
	var path: String = dir.path_join(files[0])
	var text: String = FileAccess.get_file_as_string(path)
	var lines: PackedStringArray = text.split("\n", false)
	_check(text.contains("# role=server"), "server meta role")
	_check(text.contains("# seed=42"), "server meta seed")
	_check(text.contains("# end_reason=time"), "server meta end_reason")
	_check(text.contains("# snapshot_hz=10.0\n"), "server meta snapshot_hz")
	var header_idx: int = -1
	for i in range(lines.size()):
		if str(lines[i]).begins_with("tick,t,gap_ms,"):
			header_idx = i
			break
	_check(header_idx >= 0, "server csv header")
	var data_rows: int = 0
	var col_ok: bool = true
	var tick_first: int = -1
	var tick_last: int = -1
	for i in range(header_idx + 1, lines.size()):
		var ln: String = str(lines[i])
		if ln == "" or ln.begins_with("#"):
			continue
		data_rows += 1
		var cols: PackedStringArray = ln.split(",")
		if cols.size() != GameServer.PERF_COLUMNS.size():
			col_ok = false
		if tick_first < 0:
			tick_first = int(cols[0])
		tick_last = int(cols[0])
	_check(data_rows >= 10, "server csv data rows (%d)" % data_rows)
	_check(col_ok, "server csv column count matches PERF_COLUMNS")
	_check(tick_first >= 1 and tick_last > tick_first, "server csv ticks advance (%d..%d)" % [tick_first, tick_last])
	_check(text.contains("# summary gap_ms n="), "server summary gap_ms")
	_check(text.contains("# summary wall_ms n="), "server summary wall_ms")
	_check(text.contains("# rows=%d" % data_rows), "server summary rows count")


func _cleanup_dir(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	_remove_tree(dir)


func _remove_tree(dir: String) -> void:
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(str(f)))
	for sub in DirAccess.get_directories_at(dir):
		_remove_tree(dir.path_join(str(sub)))
	DirAccess.remove_absolute(dir)
