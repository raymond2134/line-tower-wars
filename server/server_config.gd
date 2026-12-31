extends RefCounted
## Slice 1 dedicated server 設定：預設值 + `--config=path` JSON + CLI flags。
## 支援：--config=、--bind=、--port=、--humans=、--max-clients=、--time-limit=、
## --overtime=、--seed=、--ready-timeout=、--snapshot-hz=、--exit-delay=、--no-exit、
## --match-id=、--join-token=、--perf-log=、--perf-log-dir=、--help。亦有 `--key value` 寫法。

const DEFAULTS := {
	"bind": "127.0.0.1",
	"port": 7777,
	"humans": 1,
	"max_clients": 8,
	"time_limit": 900.0,
	"overtime": 60.0,
	"seed": -1,
	"ready_timeout": 15.0,
	"snapshot_hz": 10.0,
	"exit_on_end": true,
	"exit_delay": 2.0,
	"match_id": "",
	"join_token": "",
	"perf_log": "auto",
	"perf_log_dir": "",
}

const USAGE := """Lane Tower Wars dedicated server (Slice 1)
Usage: <binary> --headless [options]
  --config=FILE         JSON file with any of the keys below (CLI overrides)
  --bind=IP             Bind address (default 127.0.0.1)
  --port=N              UDP port (default 7777)
  --humans=N            Human seats 0..4 (default 1); seats beyond are AI
  --max-clients=N       ENet max clients (default 8)
  --time-limit=SEC      Regulation length in seconds (default 900)
  --overtime=SEC        Overtime after regulation: all actions locked, no new waves (default 60; 0 = off)
  --seed=N              Fix match seed (-1 = random)
  --ready-timeout=SEC   Wait for humans HELLO+READY before AI takeover (default 15)
  --snapshot-hz=N       Snapshots per second (default 10)
  --exit-delay=SEC      Delay after match end before exit (default 2)
  --exit-on-end         Quit after match end (default)
  --no-exit             Keep running after match end (do not quit)
  --match-id=ID         Require C_HELLO.match_id == ID (optional)
  --join-token=TOKEN    Require C_HELLO.join_token == TOKEN (optional)
  --perf-log=MODE       Perf CSV log per sim tick: auto (default; on for debug builds) | on | off
  --no-perf-log         Shorthand for --perf-log=off
  --perf-log-dir=DIR    Perf CSV directory (default: user://perf_logs)
  --help                Show this help"""


static func parse(args: Array, user_args: Array = []) -> Dictionary:
	var cfg: Dictionary = DEFAULTS.duplicate(true)
	var all_args: Array = []
	all_args.append_array(args)
	all_args.append_array(user_args)

	# 先處理 --config=FILE
	var config_path: String = ""
	for a in all_args:
		var s: String = str(a)
		if s.begins_with("--config="):
			config_path = s.substr(9)
	if config_path != "":
		var text: String = ""
		if FileAccess.file_exists(config_path):
			text = FileAccess.get_file_as_string(config_path)
		if text == "":
			push_warning("[server_config] cannot read config: " + config_path)
		else:
			var parsed = JSON.parse_string(text)
			if parsed is Dictionary:
				_merge_json(cfg, parsed)
			else:
				push_warning("[server_config] invalid config JSON: " + config_path)

	var i: int = 0
	while i < all_args.size():
		var arg: String = str(all_args[i])
		if arg == "--help" or arg == "-h":
			cfg["help"] = true
			i += 1
			continue
		if arg == "--no-exit":
			cfg["exit_on_end"] = false
			i += 1
			continue
		if arg == "--exit" or arg == "--exit-on-end":
			cfg["exit_on_end"] = true
			i += 1
			continue
		if arg == "--no-perf-log":
			cfg["perf_log"] = "off"
			i += 1
			continue
		if arg.begins_with("--"):
			var key: String = ""
			var val: String = ""
			if arg.find("=") >= 0:
				key = arg.substr(2, arg.find("=") - 2)
				val = arg.substr(arg.find("=") + 1)
				i += 1
			else:
				key = arg.substr(2)
				# 下一個係另一個 flag（--xxx）就唔好當佢係值吞咗
				if i + 1 < all_args.size() and not str(all_args[i + 1]).begins_with("--"):
					val = str(all_args[i + 1])
					i += 2
				else:
					i += 1
					continue
			_apply_key(cfg, key, val)
			continue
		i += 1
	return cfg


static func _apply_key(cfg: Dictionary, key: String, val: String) -> void:
	match key:
		"bind":
			cfg["bind"] = val
		"port":
			var p: int = val.to_int()
			if p >= 1 and p <= 65535:
				cfg["port"] = p
		"humans":
			var h: int = val.to_int()
			if h >= 0 and h <= 4:
				cfg["humans"] = h
		"max-clients", "max_clients":
			var m: int = val.to_int()
			if m >= 1 and m <= 64:
				cfg["max_clients"] = m
		"time-limit", "time_limit":
			var t: float = val.to_float()
			if is_finite(t) and t > 0.0:
				cfg["time_limit"] = t
		"overtime":
			var o: float = val.to_float()
			if is_finite(o) and o >= 0.0:
				cfg["overtime"] = o
		"seed":
			if val.is_valid_int():
				cfg["seed"] = val.to_int()
		"ready-timeout", "ready_timeout":
			var r: float = val.to_float()
			if is_finite(r) and r >= 0.0:
				cfg["ready_timeout"] = r
		"snapshot-hz", "snapshot_hz":
			var hz: float = val.to_float()
			if is_finite(hz) and hz >= 1.0:
				cfg["snapshot_hz"] = hz
		"exit-delay", "exit_delay":
			var d: float = val.to_float()
			if is_finite(d) and d >= 0.0:
				cfg["exit_delay"] = d
		"match-id", "match_id":
			cfg["match_id"] = val
		"join-token", "join_token":
			cfg["join_token"] = val
		"perf-log", "perf_log":
			var pl: String = val.strip_edges().to_lower()
			if pl in ["auto", "on", "off", "1", "0", "true", "false", "yes", "no"]:
				cfg["perf_log"] = pl
		"perf-log-dir", "perf_log_dir":
			cfg["perf_log_dir"] = val
		_:
			pass


static func _merge_json(cfg: Dictionary, obj: Dictionary) -> void:
	for key in obj.keys():
		var k: String = str(key)
		if k == "transport" and obj[key] is Dictionary:
			var tr: Dictionary = obj[key]
			if tr.get("port") != null:
				_apply_key(cfg, "port", str(tr["port"]))
			if tr.get("bind") != null:
				_apply_key(cfg, "bind", str(tr["bind"]))
			continue
		if k == "exit_on_end":
			cfg["exit_on_end"] = bool(obj[key])
			continue
		var v = obj[key]
		if v is bool:
			if k == "exit_on_end":
				cfg["exit_on_end"] = v
			continue
		if v is int or v is float or v is String:
			_apply_key(cfg, k, str(v))
