extends Control
## 《Lane Tower Wars》v0.4（line-td 玩法）：四營環形攻防。
## 流程：主選單 → 揀選牌組 → 對戰（26×10 大場地、鏡頭左右移動、五階怪獸）→ 排名結算／觀戰 → 卡牌收藏開箱升星。
## 純 UI：規則全部經 Simulation.apply_action 同 Simulation.step；設定／存檔經 GameMeta。

const SfxScript := preload("res://scripts/sfx.gd")
const BattleViewScript := preload("res://scripts/battle_view.gd")
const NetClientScript := preload("res://scripts/net/net_client.gd")
const ServerMainScript := preload("res://server/server_main.gd")
const PerfLogScript := preload("res://scripts/perf_log.gd")

const VERSION := "v1.1.2"
const ONLINE_DEFAULT_HOST := "127.0.0.1"
const ONLINE_DEFAULT_PORT := 7777

const SCREEN_MENU := 0
const SCREEN_DECK := 1
const SCREEN_BATTLE := 2
const SCREEN_COLLECTION := 3
const SCREEN_LEAGUE := 4

const HUMAN_INDEX := 0
const MAX_LOG_LINES := 6

# 局內性能內檢（client 每 frame 一行 CSV；見 docs/perf-log.md）
const PERF_COLUMNS := [
	"frame", "dt_ms", "proc_ms", "draw_ms", "sim_ms", "poll_ms", "apply_ms", "ev_ms",
	"snap_n", "snap_bytes", "ev_n", "fps", "monsters", "lane_monsters", "towers", "gold",
	"sim_t", "sim_tick", "snap_age_ms", "rtt_ms", "snaps_recv", "events_recv", "resync",
	"summon_req", "summons_total", "mem_mb", "active_lane", "overlay", "mode",
]
const PERF_SUMMARY := [
	{"col": "dt_ms", "budget": 16.67},
	{"col": "proc_ms", "budget": 16.67},
	{"col": "draw_ms", "budget": 16.67},
	{"col": "sim_ms", "budget": 8.0},
	{"col": "apply_ms", "budget": 8.0},
	{"col": "poll_ms", "budget": 4.0},
	{"col": "ev_ms", "budget": 4.0},
]
const PERF_FRAME_BUDGET_MS := 16.67
const PERF_HUD_RING := 240

const CAMERA_SPEED := 900.0
const CAMERA_EDGE_SPEED := 620.0
const TOWER_ACTION_OFFSET := 48.0
const TOWER_ACTION_RADIUS := 21.0
const CAMERA_DRAG_THRESHOLD := 6.0
const CAMERA_PAN_MARGIN := 90.0
const MAX_SHOT_EFFECTS := 64

const COLLECTION_FILTERS := [
	["all", "全部"], ["tower", "塔"], ["wood", "木"], ["bronze", "銅"],
	["silver", "銀"], ["gold", "金"], ["diamond", "鑽"],
]
const UNLOCKABLE_FILTER := "unlockable"
const READY_FILTER := "ready"

# 收藏／確認窗／牌組預設 token（ui-spec v2 §1）
const COL_UNLOCK := Color("#7dd3fc")
const COL_UNLOCK_BG := Color("#17607f")
const COL_UNLOCK_HOVER := Color("#1d7498")
const COL_UNLOCK_PRESSED := Color("#124c66")
const COL_UNLOCK_TEXT := Color("#eaf9ff")
const COL_UNLOCK_BORDER_HOVER := Color("#a5e6ff")
const COL_UNLOCK_BG_ON := Color("#175a75")
const COL_LOCKED_BG := Color("#0f1626")
const COL_LOCKED_BORDER := Color("#22304a")
const COL_LOCKED_HOVER_BORDER := Color("#3a4f78")
const COL_LOCKED_OVERLAY := Color(0.02, 0.03, 0.06, 0.62)
const COL_LOCKED_TEXT := Color("#a9b6cf")
const COL_LOCKED_MUTED := Color("#8794ad")
const COL_CONFIRM_SCRIM := Color(0.015, 0.025, 0.06, 0.72)
const COL_CONFIRM_OLD := Color("#a9b6cf")
const COL_CONFIRM_ARROW := Color("#5f6f8c")
const COL_CONFIRM_NEW := Color("#7ee787")
const COL_CONFIRM_OK_BG := Color("#ffd166")
const COL_CONFIRM_OK_HOVER := Color("#ffe08a")
const COL_CONFIRM_OK_PRESSED := Color("#d9ad4c")
const COL_CONFIRM_OK_BORDER := Color("#fff0b8")
const COL_CONFIRM_OK_TEXT := Color("#1a1406")
const COL_CONFIRM_CANCEL_BG := Color("#3a4358")
const COL_CONFIRM_CANCEL_HOVER := Color("#4a5570")
const COL_CONFIRM_CANCEL_PRESSED := Color("#2f374a")
const COL_CONFIRM_CANCEL_BORDER := Color("#5a6888")
const COL_PRESET_BLUE_BG := Color("#2d4a7a")
const COL_PRESET_BLUE_HOVER := Color("#3a5c94")
const COL_PRESET_BLUE_PRESSED := Color("#243d66")
const COL_PRESET_OVERWRITE_BG := Color("#2a3348")
const COL_PRESET_OVERWRITE_HOVER := Color("#3a4662")
const COL_PRESET_OVERWRITE_PRESSED := Color("#222a3a")
const COL_PRESET_OVERWRITE_BORDER := Color("#4a5878")
const COL_PRESET_DANGER_BG := Color("#8c3542")
const COL_PRESET_DANGER_HOVER := Color("#a34252")
const COL_PRESET_DANGER_PRESSED := Color("#6e2833")
const COL_PRESET_DANGER_BORDER := Color("#ff8f8f")
const COL_PRESET_CLEAR_HOVER_BG := Color("#3a1f28")
const COL_PRESET_CLEAR_HOVER_TEXT := Color("#ffb3b3")
# 天賦 overlay（docs/design/talent/design-pack.md v2 §5.2）
const COL_TALENT_HOVER := Color("#a5e6ff")
const COL_TALENT_LOCK_BG := Color("#151c2c")
const COL_TALENT_LOCK_BORDER := Color("#22304a")

const HELP_TEXTS := [
	"目標：四營環形對戰。你守紅色賽道（生命 100），派怪去打順時針下一個仲生存嘅營地。正規時間 15 分鐘，之後 1 分鐘加時（加時期間所有操作（派怪、起塔、升級、拆除）都會停，系統亦唔再出基礎波，現有怪獸繼續行）；全場 16 分鐘完結按剩餘生命排名（同血就比擊殺賞金）；最後生還即刻勝出；生命歸零就淘汰。",
	"資金同收入：開局 150 資。每 20 秒結算收入（基本 12＋你派怪累積嘅收入＋金庫塔加成）；10:00 之後改為每 10 秒結算，每次金額不變（等於 ×2）。擊殺怪獸有賞金（都係資金）。",
	"場地同鏡頭：賽道係 26×10 大格。右鍵或中鍵拖曳可以左右移動鏡頭；滑鼠移到畫面左右邊緣會自動捲動；A／D 或 ←／→ 移動（按住 Shift 快啲）；撳小地圖可以切換賽道同跳去該位置。",
	"基礎波：每 30 秒一波（開局 10 秒後第一波；15 分鐘正規時間全場共 30 波，15:00 之後唔再出新波），每個生存營地會免費派 10 隻基礎怪去打順時針下一個營地。基礎怪屬性按波數成長：每波 HP ×1.10（第 1 波基礎 grunt 16 HP）、每 4 波 +1 護甲、每波移速 +1%（上限 ×1.4）、每 10 波漏怪傷害 +1（上限 +2）、賞金每波 +4%（基礎 50%）；頭三波調整到 3 座未升級基礎箭塔就守得住。第 5／15／25 波每條賽道加派精英（盾衛×2／石像鬼×2／不朽者×2），第 10／20／30 波加派 BOSS（巨像／攻城泰坦／古龍）；特殊怪套用同一波成長倍率，同基礎波一樣唔會加收入。",
	"起塔（Q–Y）：撳 Q–Y 揀牌組入面 6 張塔卡，再喺自己賽道空格左鍵起塔。塔會佔格令怪繞路。標記「空」= 可對空（打到飛行怪）；「地」= 只打地面；支援塔冇攻擊。",
	"升級／拆除：左鍵揀自己座塔，塔左右會彈出兩個圓圈——左邊「升級」（Lv2–Lv5；3★ 解鎖局內 Lv4、5★ 解鎖局內 Lv5）、右邊「拆除」（賣塔，只可賣未升級塔，退一半資金）。亦可以用 U 升級、X 拆除。撳場上怪獸（要睇得見）打開屬性面板；滑鼠停留右下角放怪卡都會彈出完整屬性面板。",
	"派怪（1–6）：開局 50 秒後先解鎖（卡牌會顯示倒數；升局內等級唔受限）。每張怪獸卡寫明「每次 N 隻 × 單價 ＝ 總價」；撳一下派出全部 N 隻（按怪獸大細同速度錯開出場，唔會一次過疊埋；大約 0.2–1 秒一隻）去打順時針下一個營，收入只加一次。短時間內連續撳多批，每批各自同時進行同樣嘅出場節奏，唔會後一批排喺前一批後面。卡片「＋」用資金升局內等級（費用 = 總價 × 1.5／2.2／3.0／3.9）。正規時間完結（15:00）後進入加時，所有派怪／起塔／升級／拆除操作都會停，等場上怪獸行完就按生命排名。",
	"怪獸五階（木–銅–銀–金–鑽）：越高階越貴越強，寶箱權重 45／27／16／9／3。特性包括隱形（要哨塔反隱；隱形怪只有自己放出、你嘅哨塔探測範圍內或者被標記時先睇得見，對手同小地圖都唔會顯示）、飛行（只有對空塔打得到）、回血、破城拆塔、護盾、治療、自爆、狂戰、光環、分裂、免疫減速、泰坦等。",
	"漏怪同淘汰：怪到出口會扣營地生命（睇卡牌 leak 數值），但唔會消失——會傳送去順時針下一條生還、而且唔係主人自己嘅賽道入口，保留血量、護盾、等級、星級等狀態。已經漏過嘅賽道可以重複漏：例如你（紅）出怪、對手得藍同綠，藍守唔住會順延到綠，綠守唔住又返藍，一路藍→綠→藍…（永遠跳過紅）；如果綠之後死亡、場上得返紅同藍，藍方嘅怪會順延到紅，紅方嘅怪就會落到藍，各自喺對方場地循環。只有所有玩家都死晒，隻怪先會消失。生命歸零：清走你賽道上所有塔（冇退款），你唔可以再起塔／派怪；你條賽道仲有怪行，但到達出口唔會再扣你血，會直接傳去順時針下一條生還、非主人嘅賽道（可重複循環）。只剩一個營生還即刻完場。",
	"其他按鍵：F3 路徑熱圖、F4 性能內檢（HUD／每 frame CSV 記錄）、G 格線、Space／Esc 暫停、H 說明、M 靜音、右鍵（唔拖動）取消選取；撳頂部頭像或小地圖切換賽道；K 天賦。",
	"卡牌收藏：每場完結送寶箱 ×1＋銀幣（按名次 150／100／60／40）＋每箱 +20 銀幣；每箱抽 3 份碎片（分池：塔池 1 抽＋怪池 2 抽；塔池 12 張均等，怪池按階權重 45／27／16／9／3）。每張卡用自己嘅原始碎片（木／銅 5、銀 4、金 3、鑽 2）＋銀幣解鎖；解鎖後用碎片＋銀幣升星（最高 5★；碎片成本 = 木／銅 10、銀 8、金 6、鑽 4 ×（目標星−1），銀幣成本按階遞增）。5★ 後再抽到會 1:1 轉同階同類碎片（塔卡→塔碎片、怪卡→怪碎片，兩類唔互通、只可補升星）；多餘碎片可喺「碎片工坊」10:1 升階，或用塔碎片買對應階塔皮膚；全 5★ 時寶箱改派寶石。每星數值 ×1.15／×1.3／×1.45／×1.6，3★ 解鎖 Lv4、5★ 解鎖 Lv5。解鎖同升星都會開確認小窗。",
	"銀幣、寶石、聯賽、任務：銀幣（帳號）嚟自對戰名次（150／100／60／40）＋每箱 +20＋每日／每週任務＋賽季獎勵＋聯賽前 10%，用嚟解鎖／升星／買稱號；寶石嚟自任務、賽季獎勵、聯賽前 10% 同全 5★ 寶箱轉化，用嚟寶石補 1 片、買寶箱（40）、銀幣包、裝飾。主選單 L 聯賽（5 大段×3 小段、每月 1 號 00:00 結算、軟重置 ×0.4、頭 3 場定級）；T 任務（每日／每週）；B 商店。",
	"天賦（主選單左上或 K）：Lv1–30 每級 1 點（Lv1 已有 1 點）。三版：塔類、怪類、金幣收入；每版分三層——小天賦（2 個、合 5 點）、強天賦（2 個、合 5 點，每個都要對應小天賦滿級）、核心天賦（3 選 1、10 點，要同一版小 5＋強 5 全滿）；揀咗核心後可點「核心精研」（10 點，強化該核心）。核心連前置共 20 點，所以 30 點只夠一個核心；剩 10 點可點另一版小＋強（該版一半）或者自己精研。重置免費；只影響你本人類玩家，AI 唔受影響；金幣版只加局內資金，唔加帳號銀幣。",
	"對手：藍 普通、綠 困難、橙 簡單，座位固定（同 line-td 一樣）。",
]

# 可注入（測試用）
var profile_path: String = GameMeta.DEFAULT_PATH
var fixed_seed: int = -1
var chest_rng = null

# 系統
var font: Font = null
var battle_view: BattleView = null
var meta: GameMeta = null
var sfx = null

# 畫面狀態
var screen: int = SCREEN_MENU
var overlay: String = ""
var help_from_pause: bool = false

# 對戰狀態
var sim: Simulation = null
var active_lane: int = 0
var my_lane: int = HUMAN_INDEX
var selected_build: String = ""
var selected_tower_id: int = -1
var selected_monster_id: int = -1
var hover_pos: Vector2 = Vector2(-999, -999)
var hover_cell: Vector3i = Vector3i(-1, -1, -1)
var show_heat: bool = false
var show_grid: bool = false
var sim_accum: float = 0.0
var ai_timer: float = 0.0
var watching: bool = false
var result_awarded: bool = false
var last_result_title: String = ""
var last_result_rank: int = 0
var last_result_chest: int = 0
var last_result_won: bool = false
var last_result_draw: bool = false
var last_result_reason: String = ""
var last_result_rows: Array = []
var last_result_silver: int = 0
var last_result_chest_gems: int = 0
var last_result_delta: int = 0
var last_result_before: int = 0
var last_result_after: int = 0
var last_result_placing: bool = false
var last_result_placement_completed: bool = false
var last_result_placement_left: int = 0
var last_result_streak_bonus: int = 0
var last_result_bottom_protected: bool = false
var last_result_shield_protected: bool = false
var last_result_clamped: bool = false
var last_result_promoted: bool = false
var last_result_demoted: bool = false
var last_result_division_before: Dictionary = {}
var last_result_division_after: Dictionary = {}
var last_result_xp: int = 0
var last_result_xp_match: int = 0
var last_result_level_before: int = 0
var last_result_level_after: int = 0
var last_result_levels_gained: int = 0
var last_result_points_gained: int = 0
var log_lines: Array = []
var effects: Array = []
var particles: Array = []
var floaters: Array = []
var anim_time: float = 0.0
var toast_text: String = ""
var toast_color: Color = Color("#e8edf7")
var toast_timer: float = 0.0
var tutorial_active: bool = false
var tutorial_step: int = 0
var summon_unlock_notified: bool = false
var overtime_notified: bool = false
var _sell_pending: Dictionary = {}
var _shot_seq: int = 1

# 鏡頭（水平捲動；只顯示 VIEW_W × VIEW_H 嘅世界）
var camera_x: float = 0.0
var _drag_button: int = 0
var _drag_active: bool = false
var _drag_moved: bool = false
var _drag_start_pos: Vector2 = Vector2.ZERO
var _drag_start_cam: float = 0.0

# 牌組畫面
var deck_towers: Array = []
var deck_monsters: Array = []
var deck_presets: Array = []
var preset_confirm_action: String = ""
var preset_confirm_index: int = -1

# 收藏畫面
var collection_reveal: Array = []
var collection_filter: String = "all"
var collection_selected: String = ""
var star_confirm_card_id: String = ""
var unlock_confirm_card_id: String = ""
var gem_confirm_kind: String = ""
var gem_confirm_arg: String = ""
var gem_confirm_return: String = ""
var forfeit_confirm: bool = false
var forfeit_confirm_action: String = ""
var forfeit_return_overlay: String = ""

# 聯賽／商店／任務畫面
var league_scroll: int = 0
var league_return_screen: int = SCREEN_MENU
var shop_index: int = 0
var missions_tab: String = "daily"
var shop_message: String = ""
var shop_message_col: Color = Color("#ffd166")
var shop_message_timer: float = 0.0

# 背景光點
var motes: Array = []

# Slice 1 連線（server 權威直連）
var net_client = null
var online: bool = false
var online_host: String = ""
var online_port: int = 0
var online_ready_sent: bool = false
var online_in_battle: bool = false
var online_ai_takeover: bool = false
var online_result_mode: bool = false
var online_result_ended: bool = false
var online_result_out: bool = false
var online_was_closed: bool = false

# 局內性能內檢（F4 overlay＋可選 CSV；見 docs/perf-log.md）
var _perf = null
var _perf_wanted: bool = false
var _perf_dir_override: String = ""
var _perf_hud: bool = false
var _draw_cache_mode: String = "auto"
var _perf_frame: int = 0
var _perf_prev_usec: int = 0
var _perf_proc_usec: int = 0
var _perf_draw_usec: int = 0
var _perf_sim_usec: int = 0
var _perf_poll_usec: int = 0
var _perf_apply_usec: int = 0
var _perf_ev_usec: int = 0
var _perf_snap_n: int = 0
var _perf_snap_bytes: int = 0
var _perf_ev_n: int = 0
var _perf_summon_req: int = 0
var _perf_summons_total: int = 0
var _perf_mem_mb: float = 0.0
var _perf_ema_dt: float = 0.0
var _perf_ema_proc: float = 0.0
var _perf_ema_draw: float = 0.0
var _perf_ema_poll: float = 0.0
var _perf_ema_apply: float = 0.0
var _perf_ema_sim: float = 0.0
var _perf_ring: Array = []
var _perf_ring_i: int = 0
var _perf_hud_snap_n: int = 0
var _perf_log_name: String = ""


func _ready() -> void:
	if _should_boot_dedicated_server():
		_boot_dedicated_server()
		return
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	font = load("res://assets/fonts/NotoSansTC.ttf")
	if font == null:
		font = ThemeDB.fallback_font
	battle_view = BattleViewScript.new()
	meta = GameMeta.new(profile_path)
	meta.refresh_season()
	if bool(meta.ranked.get("pending_match", false)):
		var fr: Dictionary = meta.forfeit_pending()
		if not fr.is_empty():
			if bool(fr.get("placing", false)):
				_toast("上場對局未完成，當第 4 名：定級賽 −1 場（±0 分）", GameData.COL_WARN)
			else:
				_toast("上場對局未完成，當第 4 名：聯賽 −10 分", GameData.COL_WARN)
	if bool(meta.ranked.get("settlement_pending", false)):
		overlay = "season_settle"
	if chest_rng == null:
		chest_rng = Mulberry32.new(int(Time.get_ticks_usec() % 900000) + 7)
	sfx = SfxScript.new()
	add_child(sfx)
	sfx.set_muted(meta.muted)
	_init_motes()
	set_process(true)
	set_process_unhandled_key_input(true)
	_perf_parse_args(OS.get_cmdline_args() + OS.get_cmdline_user_args())
	battle_view.attach_draw_cache(self, _draw_cache_mode)
	# CLI 直連：--connect=host:port（放喺 -- 後面嘅 user args 都得）
	var connect_spec: String = _parse_connect_arg(OS.get_cmdline_args() + OS.get_cmdline_user_args())
	if connect_spec != "":
		var hp: Array = _split_host_port(connect_spec, ONLINE_DEFAULT_PORT)
		if hp.size() == 2:
			_start_online_connect(str(hp[0]), int(hp[1]))


# ---------------------------------------------------------------------------
# Dedicated server（headless）／CLI 連線
# ---------------------------------------------------------------------------
func _should_boot_dedicated_server() -> bool:
	if OS.has_feature("dedicated_server"):
		return true
	if DisplayServer.get_name() != "headless":
		return false
	# headless 測試（godot --headless -s res://tests/xxx.gd）照跑 UI，唔好變 server
	for a in OS.get_cmdline_args():
		var s: String = str(a)
		if s == "-s" or s == "--script" or s.begins_with("res://tests/") or s.contains("res://tests/"):
			return false
	# headless client（--connect=...）唔係 server
	if _parse_connect_arg(OS.get_cmdline_args() + OS.get_cmdline_user_args()) != "":
		return false
	return true


func _boot_dedicated_server() -> void:
	set_process(false)
	set_process_unhandled_key_input(false)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	var srv = ServerMainScript.new()
	srv.name = "ServerMain"
	add_child(srv)


func _parse_connect_arg(args: Array) -> String:
	for i in range(args.size()):
		var s: String = str(args[i])
		if s.begins_with("--connect="):
			return s.substr("--connect=".length())
		if s == "--connect" and i + 1 < args.size():
			return str(args[i + 1])
	return ""


# ---------------------------------------------------------------------------
# 局內性能內檢（見 docs/perf-log.md）
# ---------------------------------------------------------------------------
func _is_test_run() -> bool:
	for a in OS.get_cmdline_args():
		var s: String = str(a)
		if s == "-s" or s == "--script" or s.begins_with("res://tests/") or s.contains("res://tests/"):
			return true
	return false


func _perf_parse_args(args: Array) -> void:
	# 預設：debug build（由 source／editor 跑）開，測試（-s res://tests/...）唔開。
	_perf_wanted = OS.is_debug_build() and not _is_test_run()
	var i: int = 0
	while i < args.size():
		var s: String = str(args[i])
		if s == "--no-perf-log":
			_perf_wanted = false
		elif s == "--perf-log":
			_perf_wanted = true
		elif s.begins_with("--perf-log="):
			var v: String = s.substr("--perf-log=".length()).strip_edges().to_lower()
			_perf_wanted = not (v in ["off", "0", "false", "no"])
		elif s == "--perf-hud":
			_perf_hud = true
		elif s.begins_with("--perf-log-dir="):
			_perf_dir_override = s.substr("--perf-log-dir=".length())
		elif s == "--perf-log-dir" and i + 1 < args.size():
			_perf_dir_override = str(args[i + 1])
			i += 1
		elif s == "--no-draw-cache":
			_draw_cache_mode = "off"
		elif s.begins_with("--draw-cache="):
			var dc: String = s.substr("--draw-cache=".length()).strip_edges().to_lower()
			_draw_cache_mode = dc if dc in ["on", "off", "auto"] else "auto"
		elif s == "--draw-cache" and i + 1 < args.size():
			var dc2: String = str(args[i + 1]).strip_edges().to_lower()
			_draw_cache_mode = dc2 if dc2 in ["on", "off", "auto"] else "auto"
			i += 1
		i += 1


func _perf_mode() -> String:
	return "online" if (online or online_result_mode) else "offline"


func _perf_sync(battle_active: bool) -> void:
	if battle_active and _perf == null and _perf_wanted:
		_perf_open()
	elif not battle_active and _perf != null:
		_perf_close({})


func _perf_open() -> void:
	if _perf != null:
		return
	var mode: String = _perf_mode()
	var pl = PerfLogScript.new()
	var path: String = PerfLogScript.make_path("client_" + mode, _perf_dir_override)
	var meta: Dictionary = {
		"role": "client",
		"mode": mode,
		"app": "Lane Tower Wars",
		"version": VERSION,
		"godot": str(Engine.get_version_info().get("string", "")),
		"pid": OS.get_process_id(),
		"seat": my_lane,
		"online_host": online_host if mode == "online" else "",
		"online_port": online_port if mode == "online" else 0,
		"budget_ms": PERF_FRAME_BUDGET_MS,
		"draw_cache": battle_view.draw_cache_state() if battle_view != null else "off",
		"started_at": Time.get_datetime_string_from_system(false, true),
	}
	if not pl.open(path, PERF_COLUMNS, meta, PERF_SUMMARY):
		return
	_perf = pl
	_perf_log_name = path.get_file()
	_perf_frame = 0
	_perf_ema_dt = 0.0
	_perf_ema_proc = 0.0
	_perf_ema_draw = 0.0
	_perf_ema_poll = 0.0
	_perf_ema_apply = 0.0
	_perf_ema_sim = 0.0
	_perf_ring = []
	_perf_ring_i = 0
	print("[perf] client log: %s" % path)


func _perf_close(extra: Dictionary = {}) -> void:
	if _perf == null:
		return
	var merged: Dictionary = extra.duplicate()
	if battle_view != null:
		var cs: Dictionary = battle_view.draw_cache_stats()
		merged["draw_cache"] = battle_view.draw_cache_state()
		merged["draw_cache_baked"] = int(cs.get("baked", 0))
		merged["draw_cache_failed"] = int(cs.get("failed", 0))
		merged["draw_cache_dropped"] = int(cs.get("dropped", 0))
	_perf.close(merged)
	_perf = null
	_perf_log_name = ""


func _perf_emit_row(proc_usec: int, wall_dt_ms: float) -> void:
	if sim == null:
		return
	var p = _human()
	var gold: int = int(p.gold) if p != null else -1
	var monsters: int = 0
	var lane_monsters: int = 0
	for m in sim.state.monsters:
		if m == null or not m.alive:
			continue
		monsters += 1
		if int(m.lane) == active_lane:
			lane_monsters += 1
	var mode: String = _perf_mode()
	_perf_frame += 1
	var nc = net_client
	var snap_age: int = int(nc.snapshot_age_ms()) if nc != null else -1
	var rtt: int = int(nc.rtt_ms) if nc != null else -1
	var snaps_recv: int = int(nc.snapshots_received) if nc != null else 0
	var events_recv: int = int(nc.events_received) if nc != null else 0
	var resync: int = int(nc.resync_count) if nc != null else 0
	if _perf != null:
		_perf.row([
			_perf_frame, wall_dt_ms, float(proc_usec) / 1000.0, float(_perf_draw_usec) / 1000.0,
			float(_perf_sim_usec) / 1000.0, float(_perf_poll_usec) / 1000.0,
			float(_perf_apply_usec) / 1000.0, float(_perf_ev_usec) / 1000.0,
			_perf_snap_n, _perf_snap_bytes, _perf_ev_n, Engine.get_frames_per_second(),
			monsters, lane_monsters, sim.state.towers.size(), gold,
			float(sim.state.t), int(sim.state.tick), snap_age, rtt, snaps_recv, events_recv, resync,
			_perf_summon_req, _perf_summons_total, _perf_mem_mb,
			active_lane, overlay, mode,
		])


func _perf_after_frame(proc_usec: int, wall_dt_ms: float) -> void:
	var a: float = 0.08
	if wall_dt_ms > 0.0:
		_perf_ema_dt = lerpf(_perf_ema_dt, wall_dt_ms, a) if _perf_ema_dt > 0.0 else wall_dt_ms
		if _perf_ring.size() < PERF_HUD_RING:
			_perf_ring.append(wall_dt_ms)
		else:
			_perf_ring[_perf_ring_i] = wall_dt_ms
		_perf_ring_i = (_perf_ring_i + 1) % PERF_HUD_RING
	_perf_ema_proc = lerpf(_perf_ema_proc, float(proc_usec) / 1000.0, a)
	_perf_ema_draw = lerpf(_perf_ema_draw, float(_perf_draw_usec) / 1000.0, a)
	_perf_ema_poll = lerpf(_perf_ema_poll, float(_perf_poll_usec) / 1000.0, a)
	_perf_ema_apply = lerpf(_perf_ema_apply, float(_perf_apply_usec) / 1000.0, a)
	_perf_ema_sim = lerpf(_perf_ema_sim, float(_perf_sim_usec) / 1000.0, a)
	_perf_mem_mb = float(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1048576.0
	_perf_hud_snap_n = _perf_snap_n
	_perf_reset_frame()


func _perf_reset_frame() -> void:
	_perf_sim_usec = 0
	_perf_poll_usec = 0
	_perf_apply_usec = 0
	_perf_ev_usec = 0
	_perf_snap_n = 0
	_perf_snap_bytes = 0
	_perf_ev_n = 0
	_perf_summon_req = 0


func _split_host_port(spec: String, default_port: int) -> Array:
	var s: String = spec.strip_edges()
	if s == "":
		return []
	var host: String = s
	var port: int = default_port
	if s.contains(":"):
		var idx: int = s.rfind(":")
		host = s.substr(0, idx)
		var ps: String = s.substr(idx + 1)
		if not ps.is_valid_int():
			return []
		port = int(ps)
	if host == "":
		host = ONLINE_DEFAULT_HOST
	if port <= 0 or port > 65535:
		return []
	return [host, port]


func _init_motes() -> void:
	motes.clear()
	for i in range(40):
		motes.append({
			"x": float((i * 211 + 40) % 1600),
			"y": float((i * 127 + 60) % 900),
			"speed": 5.0 + float(i % 5) * 3.0,
			"r": 1.0 + float(i % 3) * 0.7,
			"phase": float(i) * 0.7,
		})


# ---------------------------------------------------------------------------
# 小工具
# ---------------------------------------------------------------------------
func _human_id() -> String:
	return str(GameData.FACTIONS[clampi(my_lane, 0, GameData.FACTIONS.size() - 1)]["id"])


func _human():
	if sim == null:
		return null
	return sim.find_player(_human_id())


func _tint(col: Color, alpha: float) -> Color:
	return Color(col.r, col.g, col.b, alpha)


func _fmt_num(value: float) -> String:
	if is_equal_approx(value, round(value)):
		return str(int(round(value)))
	return String.num(value, 2)


func _fmt_thousands(n: int) -> String:
	var neg: bool = n < 0
	var s: String = str(absi(n))
	var out: String = ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	out = s + out
	return ("-" + out) if neg else out


func _signed_delta(d: int) -> String:
	if d > 0:
		return "+%d" % d
	if d < 0:
		return "−%d" % absi(d)
	return "±0"


func _add_log(text: String, color: Color = Color("#4a3a52")) -> void:
	log_lines.append({"text": text, "color": _b01_from_theme(color)})
	while log_lines.size() > MAX_LOG_LINES:
		log_lines.pop_front()


func _toast(text: String, color: Color = Color("#e8edf7")) -> void:
	toast_text = text
	toast_color = color
	toast_timer = 2.4
	queue_redraw()


func _text(s: String, x: float, baseline_y: float, size: int, color: Color) -> void:
	draw_string(font, Vector2(x, baseline_y), s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, color)


func _text_w(s: String, size: int) -> float:
	return font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x


func _text_center(s: String, cx: float, baseline_y: float, size: int, color: Color) -> void:
	var w: float = _text_w(s, size)
	draw_string(font, Vector2(cx - w * 0.5, baseline_y), s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, color)


func _text_center_at(s: String, cx: float, baseline_y: float, size: int, color: Color) -> void:
	_text_center(s, cx, baseline_y, size, color)


func _text_center_in(s: String, rect: Rect2, baseline_y: float, size: int, color: Color) -> void:
	_text_center(s, rect.position.x + rect.size.x * 0.5, baseline_y, size, color)


func _text_right(s: String, right_x: float, baseline_y: float, size: int, color: Color) -> void:
	var w: float = _text_w(s, size)
	draw_string(font, Vector2(right_x - w, baseline_y), s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, color)


func _fit_text(s: String, max_w: float, size: int) -> String:
	if _text_w(s, size) <= max_w:
		return s
	var out: String = s
	while out.length() > 1 and _text_w(out + "…", size) > max_w:
		out = out.substr(0, out.length() - 1)
	return out + "…"


func _wrap_text(s: String, max_width: float, size: int) -> Array:
	var lines: Array = []
	var cur: String = ""
	for i in range(s.length()):
		var ch: String = s.substr(i, 1)
		if ch == "\n":
			lines.append(cur)
			cur = ""
			continue
		var test: String = cur + ch
		if font.get_string_size(test, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x > max_width and cur != "":
			lines.append(cur)
			cur = ch
		else:
			cur = test
	if cur != "":
		lines.append(cur)
	if lines.is_empty():
		lines.append("")
	return lines


# ---------------------------------------------------------------------------
# B-01「柔光黏土玩具 Soft-Clay Toy」局內 UI 色盤／圓角工具
# ---------------------------------------------------------------------------
const B01_INK := Color("#4a3a52")
const B01_INK2 := Color("#6a5670")
const B01_MUTED := Color("#8a7484")
const B01_CARD := Color("#fffaf0")
const B01_CREAM := Color("#fff3da")
const B01_BAR1 := Color("#fffaf0")
const B01_BAR2 := Color("#ffedd4")
const B01_TABLE := Color("#e6c9a6")
const B01_SHADOW := Color("#b98d68")
const B01_ROSE := Color("#ff8a94")
const B01_PINK := Color("#ffd6da")
const B01_SKY := Color("#c9e9fa")
const B01_MINT := Color("#c8f0d6")
const B01_PEACH := Color("#ffe1bd")
const B01_ORANGE := Color("#ff9f43")
const B01_RED := Color("#e0525f")
const B01_GOOD := Color("#2f9e6a")
const B01_GOLDY := Color("#d98a2b")
const B01_BTN := Color("#ffe9c9")
const B01_GOLD := Color("#f0a020")
const B01_KEY := Color("#3a7fb8")
const B01_GREEN_BTN := Color("#7ee787")
const B01_GREEN_INK := Color("#1f6a3a")
const B01_TRACK := Color("#e6cdaa")
const B01_TRACK2 := Color("#f0dcc0")

# --- 局外「黏土玩具桌」色盤（design-pack §5.1；唔改 _b01_*）----------------
const M_BG_TOP := Color("#fff7ea")
const M_BG_BOTTOM := Color("#ffeede")
const M_BG_DOT := Color("#f3d9bd")
const M_CARD := Color("#fffaf0")
const M_CREAM := Color("#fff3da")
const M_SOFT := Color("#ffe9c9")
const M_SINK := Color("#f3e7d6")
const M_TRACK := Color("#e6cdaa")
const M_BORDER := Color("#4a3a52")
const M_BORDER_SOFT := Color("#d7c1a2")
const M_BORDER_MUTED := Color("#c9bba9")
const M_HOVER_BORDER := Color("#b7a088")
const M_INK := Color("#4a3a52")
const M_INK2 := Color("#6a5670")
const M_MUTED := Color("#6f5a6b")
const M_SHADOW := Color("#b98d68")
const M_ORANGE := Color("#ff9f43")
const M_ORANGE_HOVER := Color("#ffb15f")
const M_ORANGE_PRESS := Color("#ef8a2a")
const M_ORANGE_INK := Color("#8a4a12")
const M_PEACH := Color("#ffe1bd")
const M_GOLD := Color("#f0a020")
const M_GOLD_HOVER := Color("#ffb43c")
const M_GOLD_PRESS := Color("#d98a2b")
const M_GOLD_SOFT := Color("#ffe9c9")
const M_GOLD_DEEP := Color("#8a5a00")
const M_GOOD := Color("#2f9e6a")
const M_MINT := Color("#c8f0d6")
const M_GREEN_BTN := Color("#7ee787")
const M_GREEN_INK := Color("#14502b")
const M_RED := Color("#b23a4a")
const M_RED_HOVER := Color("#c94a5a")
const M_RED_PRESS := Color("#9a2f3d")
const M_RED_BORDER := Color("#7e2434")
const M_BADGE := Color("#c9344a")
const M_ROSE := Color("#ff8a94")
const M_SKY := Color("#c9e9fa")
const M_SKY_LINE := Color("#3fa9e0")
const M_SKY_INK := Color("#1f6fa8")
const M_GEM := Color("#8be9fd")
const M_SILVER := Color("#c7d2e0")
const M_SCRIM := Color("#3a2a33")
const M_DISABLED_BG := Color("#efe6da")
const M_DISABLED_BORDER := Color("#c9bba9")
const M_INFO_BG := Color("#eaf5fc")


func _b01_pts(r: Rect2, rad: float, seg: int = 5) -> PackedVector2Array:
	var rr: float = minf(rad, minf(r.size.x, r.size.y) * 0.5)
	if rr <= 0.01:
		return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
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


func _b01_fill(r: Rect2, rad: float, col: Color) -> void:
	draw_colored_polygon(_b01_pts(r, rad), col)


func _b01_stroke(r: Rect2, rad: float, col: Color, w: float = 2.0) -> void:
	var pts: PackedVector2Array = _b01_pts(r, rad)
	pts.append(pts[0])
	draw_polyline(pts, col, w, true)


func _b01_panel(r: Rect2, rad: float, fill: Color, border: Color = B01_INK, border_w: float = 2.4, shadow: bool = false) -> void:
	if shadow:
		_b01_fill(Rect2(r.position.x, r.position.y + 3.0, r.size.x, r.size.y), rad, Color(B01_SHADOW, 0.38))
	_b01_fill(r, rad, fill)
	if border_w > 0.0:
		_b01_stroke(r.grow(-border_w * 0.5), maxf(0.0, rad - border_w * 0.5), border, border_w)


func _b01_grad_v(r: Rect2, c1: Color, c2: Color) -> void:
	var pts := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	draw_polygon(pts, PackedColorArray([c1, c1, c2, c2]))


func _b01_grad_h(r: Rect2, c1: Color, c2: Color) -> void:
	var pts := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	draw_polygon(pts, PackedColorArray([c1, c2, c2, c1]))


func _b01_sparkle(pos: Vector2, size: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(8):
		var ang: float = TAU * float(i) / 8.0 - PI * 0.5
		var rr: float = size if i % 2 == 0 else size * 0.38
		pts.append(pos + Vector2(cos(ang), sin(ang)) * rr)
	draw_colored_polygon(pts, col)


func _b01_button(rect: Rect2, label: String, fill: Color, text_col: Color, enabled: bool = true, size: int = 13, rad: float = -1.0) -> void:
	var hovered: bool = enabled and rect.has_point(hover_pos)
	var rad2: float = minf(rect.size.y * 0.5, 14.0) if rad < 0.0 else rad
	var bg: Color = fill
	if enabled:
		bg = fill.lightened(0.14) if hovered else fill
	else:
		bg = Color("#e8ddcf")
	if hovered:
		_b01_fill(Rect2(rect.position.x, rect.position.y + 2.0, rect.size.x, rect.size.y), rad2, Color(B01_SHADOW, 0.35))
	_b01_fill(rect, rad2, bg)
	_b01_stroke(rect.grow(-1.0), maxf(0.0, rad2 - 1.0), B01_INK, 2.0)
	var baseline: float = rect.position.y + rect.size.y * 0.5 + float(size) * 0.36
	_text_center_in(label, rect, baseline, size, text_col if enabled else B01_MUTED)


## 舊深藍主題色 → B-01 深墨色（戰報等文字用）。
func _b01_from_theme(c: Color) -> Color:
	if c == GameData.COL_TEXT or c == Color("#e8edf7"):
		return B01_INK
	if c == GameData.COL_MUTED or c == GameData.COL_TIER_NEUTRAL:
		return B01_INK2
	if c == GameData.COL_GOLD:
		return B01_GOLDY
	if c == GameData.COL_GOOD:
		return B01_GOOD
	if c == GameData.COL_WARN:
		return B01_GOLDY
	if c == GameData.COL_BAD or c == GameData.COL_HP:
		return B01_RED
	# 陣營亮粉彩色 → 壓深少少，喺忌廉底上睇得清。
	if c.get_luminance() > 0.42:
		return c.darkened(0.32)
	return c


# ---------------------------------------------------------------------------
# 局外 Meta-UI「黏土玩具桌」共用組件（design-pack §5.2）
# ---------------------------------------------------------------------------
var _meta_anim_key: String = ""
var _meta_anim_start_ms: int = -100000
var _meta_anim_t: float = 1.0
var _idle_key: String = ""
var _idle_was_busy: bool = false


## 舊深藍主題色 → 黏土色盤（只用於繪圖；邏輯仍保留 GameData.COL_*）。
func _meta_pal(c: Color) -> Color:
	if c == GameData.COL_GOLD:
		return M_GOLD
	if c == GameData.COL_GOOD:
		return M_GOOD
	if c == GameData.COL_WARN:
		return M_ORANGE_INK
	if c == GameData.COL_BAD or c == GameData.COL_HP:
		return M_RED
	if c == COL_UNLOCK:
		return Color("#1f6a9c")
	if c == GameData.COL_MUTED or c == GameData.COL_TIER_NEUTRAL:
		return M_MUTED
	if c == GameData.COL_TEXT or c == Color("#e8edf7"):
		return M_INK
	if c == GameData.COL_PANEL:
		return M_CARD
	if c == GameData.COL_PANEL_LIGHT:
		return M_CREAM
	if c == GameData.COL_BORDER:
		return M_BORDER_SOFT
	if c == GameData.COL_PANEL_HI:
		return M_SOFT
	if c.get_luminance() > 0.5:
		return c.darkened(0.32)
	return c


func _overlay_state_key() -> String:
	return "%d|%s|%s|%s|%s" % [screen, overlay, star_confirm_card_id, unlock_confirm_card_id, "1" if help_from_pause else "0"]


func _idle_scene_key() -> String:
	# 唔包住 overlay fade 用嘅 key（唔想改 filter 就重播淡入）；只係俾 idle redraw gate 判斷「畫面有冇變」
	var key: String = _overlay_state_key()
	key += "|%s|%s|%s|%s|%s" % [collection_filter, collection_selected, missions_tab, str(shop_index), str(league_scroll)]
	key += "|%s|%s|%s|%s|%s" % [gem_confirm_kind, gem_confirm_arg, gem_confirm_return, preset_confirm_action, str(preset_confirm_index)]
	key += "|%s|%s|%s|%s|%s" % [str(collection_reveal.size()), str(deck_towers), str(deck_monsters), str(deck_presets), str(hover_pos)]
	key += "|%s|%s|%s|%s" % [str(meta.silver), str(meta.gems), str(meta.ranked.get("points", 0)), toast_text]
	key += "|%s|%s" % [str(online), _online_menu_status()]
	return key


func _tick_meta_anim() -> void:
	var k: String = _overlay_state_key()
	if k != _meta_anim_key:
		_meta_anim_key = k
		_meta_anim_start_ms = Time.get_ticks_msec()
	var kk: float = clampf(float(Time.get_ticks_msec() - _meta_anim_start_ms) / 120.0, 0.0, 1.0)
	_meta_anim_t = 1.0 - (1.0 - kk) * (1.0 - kk)


func _start_overlay_anim() -> void:
	_meta_anim_key = _overlay_state_key()
	_meta_anim_start_ms = Time.get_ticks_msec()
	_meta_anim_t = 0.0
	queue_redraw()


func _overlay_fade() -> float:
	if _overlay_state_key() != _meta_anim_key:
		_tick_meta_anim()
	return _meta_anim_t


func _clay_oval(center: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(32):
		var a: float = TAU * float(i) / 32.0
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, col)


func _clay_panel(r: Rect2, rad: float = 18.0, fill: Color = M_CARD, border: Color = M_BORDER, border_w: float = 2.4, shadow: bool = true) -> void:
	_b01_panel(r, rad, fill, border, border_w, shadow)


func _clay_modal(r: Rect2, accent: Color = M_ORANGE, with_scrim: bool = true) -> void:
	var fade: float = _overlay_fade()
	if with_scrim:
		draw_rect(Rect2(0.0, 0.0, 1600.0, 900.0), Color(M_SCRIM, 0.62 * fade))
	var dy: float = 10.0 * (1.0 - fade)
	var rr := Rect2(r.position.x, r.position.y + dy, r.size.x, r.size.y)
	_b01_fill(Rect2(rr.position.x, rr.position.y + 4.0, rr.size.x, rr.size.y), 24.0, Color(M_SHADOW, 0.38 * fade))
	_b01_fill(rr, 24.0, Color(M_CARD, fade))
	_b01_stroke(rr.grow(-1.5), 22.5, Color(M_BORDER, fade), 3.0)
	_b01_fill(Rect2(rr.position.x + 18.0, rr.position.y - 3.0, rr.size.x - 36.0, 8.0), 4.0, Color(accent, fade))


func _clay_close_btn(r: Rect2, hovered: bool = false) -> void:
	var hov: bool = hovered or r.has_point(hover_pos)
	var rad: float = minf(12.0, r.size.y * 0.5)
	if hov:
		_b01_fill(Rect2(r.position.x, r.position.y - 1.0, r.size.x, r.size.y), rad, M_CREAM)
		_b01_stroke(Rect2(r.position.x, r.position.y - 1.0, r.size.x, r.size.y).grow(-0.8), maxf(0.0, rad - 0.8), M_HOVER_BORDER, 1.6)
	else:
		_b01_stroke(r.grow(-0.8), maxf(0.0, rad - 0.8), M_BORDER_SOFT, 1.6)
	var c: Vector2 = r.get_center()
	var k: float = minf(r.size.x, r.size.y) * 0.22
	var col: Color = M_INK if hov else M_INK2
	draw_line(c + Vector2(-k, -k), c + Vector2(k, k), col, 2.6, true)
	draw_line(c + Vector2(-k, k), c + Vector2(k, -k), col, 2.6, true)


func _clay_keycap(r: Rect2, label: String) -> void:
	var rad: float = minf(8.0, r.size.y * 0.5)
	var card_r := Rect2(r.position.x, r.position.y, r.size.x, r.size.y - 2.0)
	_b01_fill(r, rad, M_TRACK)
	_b01_fill(card_r, rad, M_CARD)
	if card_r.size.y > 4.0:
		_b01_stroke(card_r.grow(-0.6), maxf(0.0, rad - 0.6), M_BORDER_SOFT, 1.2)
	var fsize: int = 11 if _text_w(label, 12) > r.size.x - 8.0 else 12
	_text_center_in(label, card_r, card_r.position.y + card_r.size.y * 0.5 + float(fsize) * 0.36, fsize, M_INK2)


func _clay_icon(kind: String, center: Vector2, s: float, col: Color = M_INK) -> void:
	var c: Vector2 = center
	var h: float = s * 0.5
	var ink_w: float = maxf(1.4, s * 0.09)
	match kind:
		"play":
			var pts := PackedVector2Array([c + Vector2(-h * 0.62, -h * 0.82), c + Vector2(h * 0.86, 0.0), c + Vector2(-h * 0.62, h * 0.82)])
			draw_colored_polygon(pts, col)
			draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[0]]), col, maxf(1.8, s * 0.14), true)
		"cards":
			var back := Rect2(c.x - h * 0.92, c.y - h * 0.50, h * 0.94, h * 1.28)
			var front := Rect2(c.x - h * 0.02, c.y - h * 0.70, h * 0.94, h * 1.28)
			_b01_fill(back, h * 0.22, M_ORANGE)
			_b01_stroke(back.grow(-0.8), maxf(0.0, h * 0.22 - 0.8), M_BORDER, ink_w)
			_b01_fill(front, h * 0.22, M_CREAM)
			_b01_stroke(front.grow(-0.8), maxf(0.0, h * 0.22 - 0.8), M_BORDER, ink_w)
			draw_circle(Vector2(front.get_center().x, front.position.y + front.size.y * 0.36), h * 0.16, M_SKY_LINE)
		"trophy":
			var cup := Rect2(c.x - h * 0.50, c.y - h * 0.85, h * 1.0, h * 1.0)
			draw_arc(Vector2(c.x - h * 0.50, c.y - h * 0.36), h * 0.30, PI * 0.5, PI * 1.5, 10, M_GOLD, maxf(2.0, s * 0.13), true)
			draw_arc(Vector2(c.x + h * 0.50, c.y - h * 0.36), h * 0.30, -PI * 0.5, PI * 0.5, 10, M_GOLD, maxf(2.0, s * 0.13), true)
			_b01_fill(cup, h * 0.30, M_GOLD)
			_b01_stroke(cup.grow(-0.9), maxf(0.0, h * 0.30 - 0.9), M_BORDER, ink_w * 1.2)
			draw_rect(Rect2(c.x - h * 0.14, c.y + h * 0.12, h * 0.28, h * 0.44), M_GOLD)
			var base := Rect2(c.x - h * 0.62, c.y + h * 0.50, h * 1.24, h * 0.34)
			_b01_fill(base, h * 0.16, M_CREAM)
			_b01_stroke(base.grow(-0.8), maxf(0.0, h * 0.16 - 0.8), M_BORDER, ink_w)
		"check":
			draw_circle(c, h * 0.92, M_MINT)
			draw_arc(c, h * 0.92, 0.0, TAU, 24, M_BORDER, maxf(1.6, s * 0.10), true)
			draw_polyline(PackedVector2Array([c + Vector2(-h * 0.42, h * 0.04), c + Vector2(-h * 0.08, h * 0.36), c + Vector2(h * 0.46, -h * 0.32)]), M_GREEN_INK, maxf(2.2, s * 0.15), true)
		"bag":
			draw_arc(Vector2(c.x, c.y - h * 0.26), h * 0.42, PI, TAU, 14, M_BORDER, maxf(1.8, s * 0.11), true)
			var body := Rect2(c.x - h * 0.72, c.y - h * 0.26, h * 1.44, h * 1.16)
			_b01_fill(body, h * 0.28, M_ORANGE)
			_b01_stroke(body.grow(-0.9), maxf(0.0, h * 0.28 - 0.9), M_BORDER, ink_w * 1.2)
			_b01_sparkle(Vector2(c.x, c.y + h * 0.30), h * 0.26, M_GOLD)
		"help":
			draw_circle(c, h * 0.92, M_SKY)
			draw_arc(c, h * 0.92, 0.0, TAU, 24, M_BORDER, maxf(1.6, s * 0.10), true)
			_text_center_at("?", c.x, c.y + h * 0.46, int(s * 0.74), M_INK)
		"sound_on", "sound_off":
			var sp := PackedVector2Array([c + Vector2(-h * 0.82, -h * 0.26), c + Vector2(-h * 0.42, -h * 0.26), c + Vector2(-h * 0.02, -h * 0.66), c + Vector2(-h * 0.02, h * 0.66), c + Vector2(-h * 0.42, h * 0.26), c + Vector2(-h * 0.82, h * 0.26)])
			draw_colored_polygon(sp, M_SOFT)
			draw_polyline(PackedVector2Array([sp[0], sp[1], sp[2], sp[3], sp[4], sp[5], sp[0]]), M_BORDER, maxf(1.6, s * 0.09), true)
			if kind == "sound_on":
				draw_arc(c + Vector2(h * 0.02, 0.0), h * 0.40, -PI * 0.30, PI * 0.30, 10, M_ORANGE, maxf(2.0, s * 0.12), true)
				draw_arc(c + Vector2(h * 0.02, 0.0), h * 0.72, -PI * 0.28, PI * 0.28, 10, M_ORANGE, maxf(2.0, s * 0.12), true)
			else:
				draw_line(c + Vector2(h * 0.16, -h * 0.42), c + Vector2(h * 0.78, h * 0.42), M_RED, maxf(2.0, s * 0.12), true)
				draw_line(c + Vector2(h * 0.78, -h * 0.42), c + Vector2(h * 0.16, h * 0.42), M_RED, maxf(2.0, s * 0.12), true)
		"spark":
			var pts2 := PackedVector2Array()
			for i in range(8):
				var ang: float = TAU * float(i) / 8.0 - PI * 0.5
				var rr: float = h * 0.96 if i % 2 == 0 else h * 0.38
				pts2.append(c + Vector2(cos(ang), sin(ang)) * rr)
			draw_colored_polygon(pts2, M_GOLD)
		"lock":
			draw_arc(Vector2(c.x, c.y - h * 0.20), h * 0.42, PI, TAU, 12, M_BORDER, maxf(2.0, s * 0.13), true)
			var lbody := Rect2(c.x - h * 0.74, c.y - h * 0.20, h * 1.48, h * 1.10)
			_b01_fill(lbody, h * 0.22, M_CREAM)
			_b01_stroke(lbody.grow(-0.9), maxf(0.0, h * 0.22 - 0.9), M_BORDER, ink_w * 1.2)
			draw_circle(Vector2(c.x, c.y + h * 0.26), h * 0.16, M_BORDER)
		"star":
			var pts3 := PackedVector2Array()
			for i in range(10):
				var ang2: float = -PI * 0.5 + TAU * float(i) / 10.0
				var rr2: float = h * 0.96 if i % 2 == 0 else h * 0.44
				pts3.append(c + Vector2(cos(ang2), sin(ang2)) * rr2)
			draw_colored_polygon(pts3, col)
			var outline: Color = M_BORDER_MUTED if (col == M_TRACK or col == M_SINK or col == M_CREAM) else M_GOLD_DEEP
			pts3.append(pts3[0])
			draw_polyline(pts3, outline, maxf(1.2, s * 0.07), true)
		"chest":
			var cbody := Rect2(c.x - h * 0.88, c.y - h * 0.44, h * 1.76, h * 1.30)
			_b01_fill(cbody, h * 0.26, M_ORANGE)
			_b01_stroke(cbody.grow(-0.9), maxf(0.0, h * 0.26 - 0.9), M_BORDER, ink_w * 1.2)
			var lid := Rect2(c.x - h * 0.88, c.y - h * 0.44, h * 1.76, h * 0.38)
			_b01_fill(lid, h * 0.18, M_GOLD)
			_b01_stroke(lid.grow(-0.8), maxf(0.0, h * 0.18 - 0.8), M_BORDER, ink_w)
			var lk := Rect2(c.x - h * 0.20, c.y - h * 0.12, h * 0.40, h * 0.46)
			_b01_fill(lk, h * 0.12, M_CREAM)
			_b01_stroke(lk.grow(-0.8), maxf(0.0, h * 0.12 - 0.8), M_BORDER, ink_w)
		"silver":
			draw_circle(c, h * 0.88, M_SILVER)
			draw_arc(c, h * 0.88, 0.0, TAU, 24, M_BORDER, maxf(1.6, s * 0.10), true)
			draw_circle(c, h * 0.60, Color("#eef3f8"))
			_b01_sparkle(c, h * 0.32, M_GOLD)
		"gem":
			var d := PackedVector2Array([c + Vector2(0.0, -h * 0.95), c + Vector2(h * 0.88, 0.0), c + Vector2(0.0, h * 0.95), c + Vector2(-h * 0.88, 0.0)])
			draw_colored_polygon(d, M_GEM)
			draw_colored_polygon(PackedVector2Array([d[0], d[1], c]), Color(1, 1, 1, 0.45))
			draw_line(d[0], d[2], M_BORDER, maxf(1.0, s * 0.06), true)
			d.append(d[0])
			draw_polyline(d, M_BORDER, maxf(1.6, s * 0.10), true)
		"univ":
			var pts4 := PackedVector2Array()
			for i in range(8):
				var ang3: float = -PI * 0.5 + TAU * float(i) / 8.0
				var rr3: float = h * 0.98 if i % 2 == 0 else h * 0.46
				pts4.append(c + Vector2(cos(ang3), sin(ang3)) * rr3)
			draw_colored_polygon(pts4, M_SKY)
			pts4.append(pts4[0])
			draw_polyline(pts4, M_BORDER, maxf(1.6, s * 0.09), true)
			draw_circle(c, h * 0.34, M_GEM)
			draw_arc(c, h * 0.34, 0.0, TAU, 16, M_BORDER, maxf(1.2, s * 0.07), true)
		"arrow_left":
			draw_polyline(PackedVector2Array([c + Vector2(h * 0.55, -h * 0.7), c + Vector2(-h * 0.55, 0.0), c + Vector2(h * 0.55, h * 0.7)]), col, maxf(2.2, s * 0.13), true)
		"close":
			draw_line(c + Vector2(-h * 0.68, -h * 0.68), c + Vector2(h * 0.68, h * 0.68), col, maxf(2.2, s * 0.13), true)
			draw_line(c + Vector2(-h * 0.68, h * 0.68), c + Vector2(h * 0.68, -h * 0.68), col, maxf(2.2, s * 0.13), true)
		"info":
			draw_circle(c, h * 0.92, M_SKY)
			draw_arc(c, h * 0.92, 0.0, TAU, 24, M_BORDER, maxf(1.6, s * 0.10), true)
			_text_center_at("i", c.x, c.y + h * 0.44, int(s * 0.72), M_INK)
		_:
			draw_circle(c, h * 0.7, col)


func _clay_button(r: Rect2, label: String, kind: String = "secondary", enabled: bool = true, size: int = 16, icon: String = "", key_hint: String = "") -> void:
	var hov: bool = enabled and r.has_point(hover_pos)
	var pressed: bool = hov and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var fill: Color = M_CREAM
	var hover_fill: Color = M_SOFT
	var press_fill: Color = Color("#f6dab4")
	var border: Color = M_BORDER
	var border_w: float = 2.4
	var text_col: Color = M_INK
	var icon_col: Color = M_INK
	match kind:
		"primary":
			fill = M_ORANGE
			hover_fill = M_ORANGE_HOVER
			press_fill = M_ORANGE_PRESS
		"gold":
			fill = M_GOLD
			hover_fill = M_GOLD_HOVER
			press_fill = M_GOLD_PRESS
		"danger":
			fill = M_RED
			hover_fill = M_RED_HOVER
			press_fill = M_RED_PRESS
			border = M_RED_BORDER
			text_col = M_CARD
			icon_col = M_CARD
		"ghost":
			fill = Color(0.0, 0.0, 0.0, 0.0)
			hover_fill = M_CREAM
			press_fill = M_SOFT
			border = M_BORDER_SOFT
			border_w = 1.6
			text_col = M_INK2
			icon_col = M_INK2
		_:
			pass
	if not enabled:
		fill = M_DISABLED_BG
		hover_fill = M_DISABLED_BG
		press_fill = M_DISABLED_BG
		border = M_DISABLED_BORDER
		border_w = 2.4
		text_col = M_MUTED
		icon_col = M_MUTED
	var rad: float = r.size.y * 0.5
	var y_off: float = 0.0
	var sh_off: float = 3.0
	if enabled:
		if pressed:
			y_off = 2.0
			sh_off = 0.0
		elif hov:
			y_off = -2.0 if size >= 26 else -1.0
			sh_off = 4.0
	var rr := Rect2(r.position.x, r.position.y + y_off, r.size.x, r.size.y)
	if enabled and sh_off > 0.0 and r.size.y >= 36.0:
		_b01_fill(Rect2(rr.position.x, rr.position.y + sh_off, rr.size.x, rr.size.y), rad, Color(M_SHADOW, 0.38))
	var bg: Color = fill
	if enabled:
		if pressed:
			bg = press_fill
		elif hov:
			bg = hover_fill
	_b01_fill(rr, rad, bg)
	if border_w > 0.0:
		_b01_stroke(rr.grow(-border_w * 0.5), maxf(0.0, rad - border_w * 0.5), border, border_w)
	if enabled and pressed:
		draw_rect(Rect2(rr.position.x + rad * 0.6, rr.position.y + 4.0, rr.size.x - rad * 1.2, 2.0), Color(0.0, 0.0, 0.0, 0.16))
	var kc_w: float = 0.0
	if key_hint != "":
		kc_w = maxf(28.0, _text_w(key_hint, 12) + 18.0)
	var icon_s: float = 0.0
	if icon != "":
		icon_s = minf(float(size) + 6.0, rr.size.y - 18.0)
	var gap_i: float = 10.0 if icon != "" else 0.0
	var content_w: float = icon_s + gap_i + _text_w(label, size)
	var area_x: float = rr.position.x
	var area_w: float = rr.size.x
	if key_hint != "":
		area_w -= 16.0 + kc_w + 12.0
	var x0: float = area_x + (area_w - content_w) * 0.5
	var cy: float = rr.position.y + rr.size.y * 0.5
	if icon != "":
		_clay_icon(icon, Vector2(x0 + icon_s * 0.5, cy), icon_s, icon_col)
		x0 += icon_s + gap_i
	_text(label, x0, cy + float(size) * 0.36, size, text_col)
	if key_hint != "":
		_clay_keycap(Rect2(rr.end.x - 16.0 - kc_w, cy - 12.0, kc_w, 24.0), key_hint)


func _clay_tab(r: Rect2, label: String, active: bool, hovered: bool = false) -> void:
	var hov: bool = hovered or r.has_point(hover_pos)
	var rad: float = minf(20.0, r.size.y * 0.5)
	var fill: Color = M_CREAM
	var border: Color = M_BORDER_SOFT
	var bw: float = 1.6
	var tcol: Color = M_INK2
	if active:
		fill = M_PEACH
		border = M_BORDER
		bw = 2.4
		tcol = M_INK
	elif hov:
		fill = M_CARD
		border = M_HOVER_BORDER
	_b01_fill(r, rad, fill)
	_b01_stroke(r.grow(-bw * 0.5), maxf(0.0, rad - bw * 0.5), border, bw)
	if active:
		_b01_fill(Rect2(r.position.x + 12.0, r.end.y - 3.0, r.size.x - 24.0, 3.0), 2.0, M_ORANGE)
	_text_center_in(label, r, r.position.y + r.size.y * 0.5 + 16.0 * 0.36, 16, tcol)


func _clay_chip(r: Rect2, label: String, selected: bool = false, icon: String = "", badge: String = "", enabled: bool = true, hovered: bool = false, tone: String = "") -> void:
	var hov: bool = enabled and (hovered or r.has_point(hover_pos))
	var pressed: bool = hov and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var fill: Color = M_CREAM
	var border: Color = M_BORDER_SOFT
	var border_w: float = 1.6
	var text_col: Color = M_INK2
	var rad: float = minf(17.0, r.size.y * 0.5)
	var y_off: float = 0.0
	if not enabled:
		fill = M_DISABLED_BG
		border = M_BORDER_MUTED
		text_col = M_MUTED
	else:
		if tone == "gold":
			fill = M_GOLD_SOFT
			border = M_GOLD_PRESS
			border_w = 2.0
			text_col = M_INK
		elif tone == "info":
			fill = M_INFO_BG
			border = M_SKY_LINE
			border_w = 2.0
			text_col = M_INK
		if selected:
			fill = M_PEACH
			border = M_BORDER
			border_w = 2.0
			text_col = M_INK
		elif hov:
			if pressed:
				fill = M_SOFT
				y_off = 1.0
			else:
				if tone == "":
					fill = M_CARD
					text_col = M_INK
				border = M_HOVER_BORDER
				y_off = -1.0
	var rr := Rect2(r.position.x, r.position.y + y_off, r.size.x, r.size.y)
	_b01_fill(rr, rad, fill)
	if border_w > 0.0:
		_b01_stroke(rr.grow(-border_w * 0.5), maxf(0.0, rad - border_w * 0.5), border, border_w)
	var cy: float = rr.position.y + rr.size.y * 0.5
	var isize: float = minf(rr.size.y - 14.0, 20.0) if icon != "" else 0.0
	var gap: float = 6.0 if icon != "" else 0.0
	var total: float = isize + gap + _text_w(label, 13)
	var x0: float = rr.position.x + (rr.size.x - total) * 0.5
	if icon != "":
		_clay_icon(icon, Vector2(x0 + isize * 0.5, cy), isize, text_col)
		x0 += isize + gap
	_text(label, x0, cy + 13.0 * 0.36, 13, text_col)
	if badge != "":
		_clay_badge(Vector2(rr.end.x - 2.0, rr.position.y + 1.0), badge)


func _clay_card(r: Rect2, state: String = "normal", hovered: bool = false, border_col: Color = M_BORDER_SOFT, fill_override: Color = Color(0, 0, 0, 0)) -> void:
	var rad: float = 14.0
	var fill: Color = M_CARD
	var border: Color = border_col
	var bw: float = 1.6
	var y_off: float = 0.0
	var shadow: bool = false
	var rr: Rect2 = r
	match state:
		"hover":
			border = M_ORANGE
			bw = 2.4
			y_off = -2.0
			shadow = true
			rr = Rect2(r.position.x, r.position.y + y_off, r.size.x, r.size.y)
		"selected":
			border = M_BORDER
			bw = 2.8
			_b01_stroke(r.grow(1.5), rad + 1.5, M_GOLD, 3.0)
		"ready":
			border = M_GOLD
			bw = 2.4
		"unlockable":
			fill = Color("#f7fbfe")
			border = M_SKY_LINE
			bw = 2.0
		"max":
			fill = Color("#f6fbf8")
			border = M_GOOD
			bw = 2.4
		"locked":
			fill = M_SINK
			border = M_BORDER_MUTED
		"disabled":
			fill = M_DISABLED_BG
			border = M_BORDER_MUTED
		_:
			if hovered:
				border = M_ORANGE
				bw = 2.4
				y_off = -2.0
				shadow = true
				rr = Rect2(r.position.x, r.position.y + y_off, r.size.x, r.size.y)
	if fill_override.a > 0.0:
		fill = fill_override
	if shadow:
		_b01_fill(Rect2(rr.position.x, rr.position.y + 4.0, rr.size.x, rr.size.y), rad, Color(M_SHADOW, 0.38))
	_b01_fill(rr, rad, fill)
	if bw > 0.0:
		_b01_stroke(rr.grow(-bw * 0.5), maxf(0.0, rad - bw * 0.5), border, bw)


func _clay_badge(anchor: Vector2, text: String = "", dot: bool = false) -> void:
	if text == "":
		if dot:
			draw_circle(anchor, 6.0, M_BADGE)
		return
	var label: String = text
	if label.is_valid_int() and int(label) > 99:
		label = "99+"
	var w: float = maxf(20.0, _text_w(label, 12) + 12.0)
	var r := Rect2(anchor.x - w, anchor.y, w, 20.0)
	_b01_fill(r, 10.0, M_BADGE)
	_b01_stroke(r.grow(-0.8), 9.2, M_CARD, 1.6)
	_text_center_in(label, r, r.position.y + 14.5, 12, M_CARD)


func _clay_progress(r: Rect2, ratio: float, col: Color = M_GOLD, label: String = "") -> void:
	var rad: float = r.size.y * 0.5
	_b01_fill(r, rad, M_TRACK)
	var k: float = clampf(ratio, 0.0, 1.0)
	if k > 0.0:
		var fw: float = clampf(r.size.x * k, minf(r.size.y, r.size.x), r.size.x)
		_b01_fill(Rect2(r.position.x, r.position.y, fw, r.size.y), rad, col)
	if label != "":
		_text_right(label, r.end.x, r.position.y - 4.0, 12, M_INK2)


func _clay_toast(text: String, col: Color, y: float = 20.0, timer: float = -1.0, dur: float = 2.4) -> void:
	if text == "":
		return
	var tt: float = toast_timer if timer < 0.0 else timer
	if tt <= 0.0:
		return
	var out_a: float = clampf(tt / 0.35, 0.0, 1.0)
	var elapsed: float = maxf(0.0, dur - tt)
	var k: float = clampf(elapsed / 0.10, 0.0, 1.0)
	var ease: float = 1.0 - (1.0 - k) * (1.0 - k)
	var alpha: float = out_a * ease
	if alpha <= 0.0:
		return
	var size: int = 16
	var w: float = clampf(_text_w(text, size) + 56.0, 280.0, 1100.0)
	var yy: float = y - 6.0 * (1.0 - ease)
	var r := Rect2(800.0 - w * 0.5, yy, w, 44.0)
	# rad 唔好等於半高：_b01_pts 會出現重複頂點，Godot triangulation 會失敗
	_b01_fill(r, 21.0, Color(M_INK, alpha))
	var dot_col: Color = _meta_pal(col)
	draw_circle(Vector2(r.position.x + 22.0, yy + 22.0), 5.0, Color(dot_col, alpha))
	_text_center_in(_fit_text(text, w - 48.0, size), Rect2(r.position.x + 12.0, r.position.y, r.size.x, r.size.y), yy + 22.0 + float(size) * 0.36, size, Color(M_CARD, alpha))

func _meta_bg(theme: String = "") -> void:
	var top: Color = M_BG_TOP
	var bot: Color = M_BG_BOTTOM
	var dot: Color = M_BG_DOT
	if theme == "night":
		top = Color("#eef3fb")
		bot = Color("#e3eaf7")
		dot = Color("#c9d6ee")
	elif theme == "dawn":
		top = Color("#fff1e4")
		bot = Color("#ffe4d6")
		dot = Color("#f2c8b3")
	_b01_grad_v(Rect2(0.0, 0.0, 1600.0, 900.0), top, bot)
	for i in range(34):
		var x: float = 24.0 + float(i) * 48.0
		for j in range(19):
			var y: float = 48.0 + float(j) * 48.0
			draw_circle(Vector2(x, y), 3.0, Color(dot, 0.55))


func _meta_top_bar(height: float = 88.0) -> void:
	_b01_grad_v(Rect2(0.0, 0.0, 1600.0, height), Color("#fffaf0"), Color("#ffeed6"))
	_b01_fill(Rect2(0.0, height, 1600.0, 4.0), 0.0, Color(M_SHADOW, 0.30))
	draw_rect(Rect2(0.0, height - 3.0, 1600.0, 3.0), M_BORDER)


func _meta_bottom_bar() -> void:
	var y: float = 836.0
	_b01_grad_v(Rect2(0.0, y, 1600.0, 64.0), Color("#fffaf0"), Color("#ffeed6"))
	draw_rect(Rect2(0.0, y, 1600.0, 3.0), M_BORDER)


func _meta_header(title: String, sub: String = "", theme: String = "", x: float = 68.0) -> void:
	var h: float = 72.0
	var top: Color = Color("#fffaf0")
	var bot: Color = Color("#ffeed6")
	if theme == "night":
		top = Color("#f4f8ff")
		bot = Color("#e6eef9")
	elif theme == "dawn":
		top = Color("#fff6ec")
		bot = Color("#ffe9da")
	_b01_grad_v(Rect2(0.0, 0.0, 1600.0, h - 3.0), top, bot)
	_b01_fill(Rect2(0.0, h, 1600.0, 4.0), 0.0, Color(M_SHADOW, 0.25))
	draw_rect(Rect2(0.0, h - 3.0, 1600.0, 3.0), M_BORDER)
	if title != "":
		_text(_fit_text(title, 520.0, 28), x, 44.0, 28, M_INK)
	if sub != "":
		_text(_fit_text(sub, 1200.0, 13), x, 64.0, 13, M_INK2)


func _panel(rect: Rect2, fill: Color, border: Color, border_w: float = 1.5) -> void:
	draw_rect(rect, fill)
	if border_w > 0.0:
		draw_rect(rect, border, false, border_w)


func _button(rect: Rect2, label: String, base: Color, enabled: bool = true, size: int = 16) -> void:
	var hovered: bool = enabled and rect.has_point(hover_pos)
	var bg: Color = Color("#222a3a")
	if enabled:
		bg = base.lightened(0.14) if hovered else base
	draw_rect(rect, bg)
	draw_rect(rect, Color(1, 1, 1, 0.16) if enabled else Color(1, 1, 1, 0.05), false, 1.5)
	var baseline: float = rect.position.y + rect.size.y * 0.5 + float(size) * 0.36
	_text_center_in(label, rect, baseline, size, GameData.COL_TEXT if enabled else GameData.COL_MUTED)


func _card_name(card_id: String) -> String:
	if GameData.TOWERS.has(card_id):
		return str(GameData.TOWERS[card_id]["name"])
	if GameData.MONSTERS.has(card_id):
		return str(GameData.MONSTERS[card_id]["name"])
	return card_id


func _card_kind(card_id: String) -> String:
	if GameData.TOWERS.has(card_id):
		return "tower"
	if GameData.MONSTERS.has(card_id):
		return "monster"
	return ""


## 呢張卡而家裝備緊嘅塔皮膚（怪卡／冇皮膚回 ""）。
func _tower_skin_for(card_id: String) -> String:
	if not GameData.TOWERS.has(card_id):
		return ""
	return meta.equipped_tower_skin(GameData.card_tier(card_id))


func _shard_tier_label(kind: String, tier_id: String) -> String:
	return "%s階%s碎片" % [GameData.tier_name(tier_id), GameData.shard_kind_name(kind)]


func _style_button(rect: Rect2, label: String, fill: Color, border: Color, text_col: Color, hover_fill: Color, pressed_fill: Color, enabled: bool = true, size: int = 13, border_w: float = 1.5) -> void:
	var hovered: bool = enabled and rect.has_point(hover_pos)
	var pressed: bool = hovered and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var bg: Color = fill
	if hovered:
		bg = hover_fill
	if pressed:
		bg = pressed_fill
	draw_rect(rect, bg)
	if border_w > 0.0:
		draw_rect(rect, border, false, border_w)
	var baseline: float = rect.position.y + rect.size.y * 0.5 + float(size) * 0.36
	_text_center_in(label, rect, baseline, size, text_col)


func _draw_diamond(center: Vector2, r: float, col: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array([
		center + Vector2(0.0, -r), center + Vector2(r, 0.0),
		center + Vector2(0.0, r), center + Vector2(-r, 0.0),
	])
	draw_colored_polygon(pts, col)


func _draw_stars_row(x: float, baseline_y: float, count: int, size: int, on_col: Color, off_col: Color, pitch: float = 12.0, total: int = 5) -> void:
	for i in range(total):
		_text("★", x + float(i) * pitch, baseline_y, size, on_col if i < count else off_col)


func _card_state(card_id: String) -> String:
	if not meta.is_unlocked(card_id):
		if meta.get_shards(card_id) < GameData.card_unlock_cost(card_id):
			return "locked"
		if meta.get_silver() < GameData.silver_unlock_cost(card_id):
			return "silver_short"
		return "unlockable"
	if meta.get_stars(card_id) >= GameData.MAX_STARS:
		return "max"
	var chk: Dictionary = meta.can_star_up(card_id)
	if bool(chk.get("ok", false)):
		return "ready"
	if str(chk.get("reason", "")) == "silver":
		return "silver_short"
	return "normal"


func _menu_collection_progress(counts: Dictionary) -> Dictionary:
	var total: int = GameData.ALL_CARD_IDS.size()
	var unlocked: int = int(counts["unlocked"])
	var all_done: bool = total > 0 and unlocked >= total
	return {
		"total": total,
		"unlocked": unlocked,
		"all_done": all_done,
		"text": "已全集齊" if all_done else "%d／%d 張" % [unlocked, total],
		"rail_text": "%d／%d 張" % [unlocked, total],
		"ratio": float(unlocked) / float(maxi(1, total)),
	}


func _collection_counts() -> Dictionary:
	var out: Dictionary = {"unlocked": 0, "unlockable": 0, "ready": 0, "max": 0, "silver_short": 0}
	for cid in GameData.ALL_CARD_IDS:
		var cid_s: String = str(cid)
		if meta.is_unlocked(cid_s):
			out["unlocked"] = int(out["unlocked"]) + 1
		match _card_state(cid_s):
			"unlockable":
				out["unlockable"] = int(out["unlockable"]) + 1
			"silver_short":
				out["silver_short"] = int(out["silver_short"]) + 1
			"max":
				out["max"] = int(out["max"]) + 1
			"ready":
				out["ready"] = int(out["ready"]) + 1
			_:
				pass
	return out


func _draw_universal_row(right_x: float, baseline_y: float) -> void:
	var total: int = 0
	for kind in GameData.SHARD_KINDS:
		for tier in GameData.UNIVERSAL_TIERS:
			total += meta.get_universal(str(kind), str(tier))
	var label: String = "萬能碎片 ×%d" % total
	_text_right(label, right_x - 22.0, baseline_y, 12, M_INK2)
	_clay_icon("univ", Vector2(right_x - 8.0, baseline_y - 4.0), 16.0, M_INK2)


func _shard_lab_has_upgrade() -> bool:
	for kind in GameData.SHARD_KINDS:
		for tier in GameData.UNIVERSAL_TIERS:
			var u: Dictionary = meta.can_upgrade_universal(str(kind), str(tier))
			if int(u.get("can_times", 0)) > 0:
				return true
	return false

func _draw_trait_chip(x: float, baseline_y: float, tag: String, col: Color, tag_w: float = 26.0) -> void:
	var rect: Rect2 = Rect2(x, baseline_y - 10.5, tag_w, 13.0)
	_b01_fill(rect, 6.5, M_CREAM)
	_b01_stroke(rect.grow(-0.7), 5.8, M_BORDER_SOFT, 1.2)
	_text_center_in(tag, rect, rect.position.y + 9.8, 9, _clay_ink(col))

func _base_pos() -> Vector2:
	return battle_view.lane_px(float(GameData.EXIT.x) + 0.5, float(GameData.EXIT.y) + 0.5)


func _portal_pos() -> Vector2:
	return battle_view.lane_px(float(GameData.ENTRY.x) + 0.5, float(GameData.ENTRY.y) + 0.5)


# ---------------------------------------------------------------------------
# 流程
# ---------------------------------------------------------------------------
func _open_help(from_pause: bool) -> void:
	help_from_pause = from_pause
	overlay = "help"


func _close_help() -> void:
	sfx.play("click")
	overlay = "pause" if help_from_pause else ""
	help_from_pause = false


func _toggle_mute() -> void:
	meta.set_muted(not meta.muted)
	sfx.set_muted(meta.muted)
	if not meta.muted:
		sfx.play("click")
	var lab: String = "開" if not meta.muted else "關"
	_toast("音效：%s" % lab, GameData.COL_MUTED)


func _open_deck() -> void:
	var d: Dictionary = meta.get_deck()
	deck_towers = []
	for tid in d.get("tower_cards", []):
		if meta.is_unlocked(str(tid)):
			deck_towers.append(str(tid))
	deck_monsters = []
	for mid in d.get("monster_cards", []):
		if meta.is_unlocked(str(mid)):
			deck_monsters.append(str(mid))
	var removed: int = d.get("tower_cards", []).size() - deck_towers.size() + d.get("monster_cards", []).size() - deck_monsters.size()
	deck_presets = meta.get_presets("single")
	while deck_presets.size() < 3:
		deck_presets.append(null)
	preset_confirm_action = ""
	preset_confirm_index = -1
	star_confirm_card_id = ""
	unlock_confirm_card_id = ""
	screen = SCREEN_DECK
	overlay = ""
	if removed > 0:
		_toast("出戰牌組有 %d 張卡未解鎖，已暫時移走" % removed, GameData.COL_WARN)


func _open_collection() -> void:
	screen = SCREEN_COLLECTION
	overlay = ""
	collection_selected = ""
	collection_reveal = []
	collection_filter = "all"
	star_confirm_card_id = ""
	unlock_confirm_card_id = ""
	gem_confirm_kind = ""
	gem_confirm_arg = ""
	gem_confirm_return = ""
	forfeit_confirm = false
	forfeit_confirm_action = ""
	forfeit_return_overlay = ""


func _exit_tree() -> void:
	_perf_close({})


func _back_to_menu() -> void:
	_online_close_session()
	_perf_close({})
	my_lane = HUMAN_INDEX
	screen = SCREEN_MENU
	overlay = ""
	sim = null
	watching = false
	tutorial_active = false
	help_from_pause = false
	selected_build = ""
	selected_tower_id = -1
	selected_monster_id = -1
	show_heat = false
	show_grid = false
	camera_x = 0.0
	_drag_active = false
	_drag_button = 0
	_drag_moved = false
	last_result_rows.clear()
	last_result_reason = ""
	effects.clear()
	particles.clear()
	floaters.clear()
	log_lines.clear()
	toast_timer = 0.0
	toast_text = ""
	collection_selected = ""
	star_confirm_card_id = ""
	unlock_confirm_card_id = ""
	preset_confirm_action = ""
	preset_confirm_index = -1
	deck_presets.clear()
	shop_index = 0
	shop_message = ""
	shop_message_timer = 0.0
	missions_tab = "daily"
	league_scroll = 0
	league_return_screen = SCREEN_MENU
	gem_confirm_kind = ""
	gem_confirm_arg = ""
	gem_confirm_return = ""
	forfeit_confirm = false
	forfeit_confirm_action = ""
	forfeit_return_overlay = ""
	if meta.refresh_season() and bool(meta.ranked.get("settlement_pending", false)):
		overlay = "season_settle"


# ---------------------------------------------------------------------------
# 聯賽／商店／任務／結算／棄權／寶石確認
# ---------------------------------------------------------------------------
func _open_league() -> void:
	meta.refresh_season()
	league_return_screen = SCREEN_MENU
	var pr: int = meta.player_rank()
	league_scroll = clampi((pr - 1) - 7, 0, 26)
	screen = SCREEN_LEAGUE
	overlay = ""
	sfx.play("click")


func _close_league() -> void:
	sfx.play("click")
	_back_to_menu()


func _handle_league_key(key: int) -> void:
	if key == KEY_ESCAPE or key == KEY_L:
		_close_league()
	elif key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
		sfx.play("click")
		_open_deck()
	elif key == KEY_UP:
		league_scroll = clampi(league_scroll - 1, 0, 26)
		sfx.play("click")
	elif key == KEY_DOWN:
		league_scroll = clampi(league_scroll + 1, 0, 26)
		sfx.play("click")
	elif key == KEY_PAGEUP:
		league_scroll = clampi(league_scroll - 10, 0, 26)
		sfx.play("click")
	elif key == KEY_PAGEDOWN:
		league_scroll = clampi(league_scroll + 10, 0, 26)
		sfx.play("click")
	elif key == KEY_HOME:
		league_scroll = 0
		sfx.play("click")
	elif key == KEY_END:
		league_scroll = 26
		sfx.play("click")


func _click_league(pos: Vector2) -> void:
	if _league_back_rect().has_point(pos):
		_close_league()
	elif _league_play_rect().has_point(pos):
		sfx.play("click")
		_open_deck()


func _slot_label(typ: String) -> String:
	match typ:
		"frame":
			return "頭像框"
		"theme":
			return "收藏底色"
		"title":
			return "稱號"
		"chest":
			return "寶箱"
		"silver":
			return "銀幣"
	return "裝飾"


func _open_gem_confirm(kind: String, arg: String) -> void:
	gem_confirm_return = overlay
	gem_confirm_kind = kind
	gem_confirm_arg = arg
	overlay = "gem_confirm"
	sfx.play("click")


func _cancel_gem_confirm() -> void:
	gem_confirm_kind = ""
	gem_confirm_arg = ""
	overlay = gem_confirm_return
	gem_confirm_return = ""
	sfx.play("click")


func _gem_confirm_info() -> Dictionary:
	var kind: String = gem_confirm_kind
	var arg: String = gem_confirm_arg
	var out: Dictionary = {
		"item": "", "sub": "", "price_text": "", "currency": "gems",
		"price": 0, "is_silver": false,
	}
	if kind == "shard":
		var cid: String = arg
		var price: int = GameData.gem_shard_price(cid)
		var shards: int = meta.get_shards(cid)
		out["item"] = "%s 碎片 ×1" % _card_name(cid)
		out["sub"] = "%s 碎片 %d → %d" % [_card_name(cid), shards, shards + 1]
		out["price"] = price
		out["price_text"] = "−%d 寶石" % price
	elif kind == "chest":
		out["item"] = "寶箱 ×1"
		out["sub"] = "塔 1 抽＋怪 2 抽＋銀幣 20"
		out["price"] = GameData.GEM_CHEST_PRICE
		out["price_text"] = "−%d 寶石" % GameData.GEM_CHEST_PRICE
	elif kind == "silver":
		var def: Dictionary = GameData.cosmetic_def(arg)
		out["item"] = str(def.get("name", "銀幣"))
		out["sub"] = str(def.get("desc", ""))
		out["price"] = int(def.get("price", 0))
		out["price_text"] = "−%d 寶石" % int(def.get("price", 0))
	else:
		var d: Dictionary = GameData.cosmetic_def(arg)
		var cur: String = str(d.get("currency", "gems"))
		var price2: int = int(d.get("price", 0))
		out["item"] = "%s「%s」" % [_slot_label(str(d.get("type", ""))), str(d.get("name", ""))]
		out["sub"] = str(d.get("desc", ""))
		out["price"] = price2
		out["is_silver"] = cur == "silver"
		out["currency"] = cur
		out["price_text"] = ("−%s 銀幣" % _fmt_thousands(price2)) if cur == "silver" else ("−%d 寶石" % price2)
	return out


func _gem_confirm_affordable() -> bool:
	var info: Dictionary = _gem_confirm_info()
	var price: int = int(info.get("price", 0))
	if price < 0:
		return false
	if bool(info.get("is_silver", false)):
		return meta.get_silver() >= price
	return meta.get_gems() >= price


func _gem_confirm_short() -> int:
	var info: Dictionary = _gem_confirm_info()
	var price: int = int(info.get("price", 0))
	if bool(info.get("is_silver", false)):
		return maxi(0, price - meta.get_silver())
	return maxi(0, price - meta.get_gems())


func _gem_confirm_unaffordable_toast() -> void:
	var info: Dictionary = _gem_confirm_info()
	var d: int = _gem_confirm_short()
	var msg: String = ""
	if bool(info.get("is_silver", false)):
		msg = "銀幣不足：仲差 %d 銀幣" % d
	else:
		msg = "寶石不足：仲差 %d 寶石" % d
	_toast(msg, GameData.COL_WARN)
	if gem_confirm_return == "shop":
		_shop_toast(msg, GameData.COL_WARN)


func _confirm_gem_purchase() -> void:
	if not _gem_confirm_affordable():
		sfx.play("error")
		_gem_confirm_unaffordable_toast()
		return
	var kind: String = gem_confirm_kind
	var arg: String = gem_confirm_arg
	var ret: String = gem_confirm_return
	var res: Dictionary = {"ok": false, "reason": "", "short": 0}
	var ok_msg: String = ""
	var info: Dictionary = _gem_confirm_info()
	if kind == "shard":
		res = meta.buy_shard_with_gems(arg)
		ok_msg = "已購買 %s 碎片 ×1（%s）" % [_card_name(arg), str(info.get("price_text", ""))]
	elif kind == "chest":
		res = meta.buy_chest_with_gems()
		ok_msg = "已購買 寶箱 ×1（%s）" % str(info.get("price_text", ""))
	elif kind == "silver":
		var def: Dictionary = GameData.cosmetic_def(arg)
		res = meta.buy_silver(arg)
		ok_msg = "已購買 %s（%s）" % [str(def.get("name", "銀幣")), str(info.get("price_text", ""))]
	else:
		var d: Dictionary = GameData.cosmetic_def(arg)
		var label: String = _slot_label(str(d.get("type", "")))
		res = meta.buy_cosmetic(arg)
		ok_msg = "已購買 %s「%s」（%s）" % [label, str(d.get("name", "")), str(info.get("price_text", ""))]
	if not bool(res.get("ok", false)):
		var reason: String = str(res.get("reason", ""))
		var msg2: String = "購買失敗"
		if reason == "gems":
			msg2 = "寶石不足：仲差 %d 寶石" % int(res.get("short", 0))
		elif reason == "silver":
			msg2 = "銀幣不足：仲差 %d 銀幣" % int(res.get("short", 0))
		elif reason == "sold_out":
			msg2 = "寶箱已售罄"
		_toast(msg2, GameData.COL_WARN)
		if ret == "shop":
			_shop_toast(msg2, GameData.COL_WARN)
		sfx.play("error")
		return
	gem_confirm_kind = ""
	gem_confirm_arg = ""
	overlay = ret
	sfx.play("star_up")
	if ret == "shop":
		_shop_toast(ok_msg, GameData.COL_GOLD)
	else:
		_toast(ok_msg, GameData.COL_GOLD)


func _close_season_settle() -> void:
	meta.clear_settlement_pending()
	if overlay == "season_settle":
		overlay = ""
	sfx.play("click")


func _open_forfeit_confirm(action: String) -> void:
	if online_result_mode:
		if action == "restart":
			_toast("連線對局唔可以中途重開", GameData.COL_MUTED)
			return
		_back_to_menu()
		return
	var human = _human()
	if sim == null or str(sim.state.status) != "running" or human == null or not human.alive:
		if action == "restart":
			_start_match()
		else:
			_back_to_menu()
		return
	forfeit_return_overlay = overlay
	forfeit_confirm = true
	forfeit_confirm_action = action
	overlay = "forfeit_confirm"


func _cancel_forfeit_confirm() -> void:
	forfeit_confirm = false
	forfeit_confirm_action = ""
	overlay = forfeit_return_overlay
	forfeit_return_overlay = ""
	sfx.play("click")


func _forfeit_leave(action: String) -> void:
	if online_result_mode:
		# 連線對局唔計本地聯賽，直接離開
		forfeit_confirm = false
		forfeit_confirm_action = ""
		forfeit_return_overlay = ""
		_back_to_menu()
		return
	var res: Dictionary = meta.apply_match(4, true)
	forfeit_confirm = false
	forfeit_confirm_action = ""
	forfeit_return_overlay = ""
	var msg: String = "中途離開：當第 4 名"
	if bool(res.get("placing", false)):
		msg += " · 定級賽 −1 場（±0 分）"
	elif not res.is_empty():
		msg += " · 聯賽 %s 分（而家 %d 分）" % [_signed_delta(int(res.get("delta", 0))), int(res.get("after", 0))]
	if action == "restart":
		_start_match()
	else:
		_back_to_menu()
	_toast(msg, GameData.COL_WARN)


func _shop_item_id(index: int) -> String:
	if index < 0 or index >= 9:
		return ""
	var row: int = index / 3
	var col: int = index % 3
	var layout_row: Array = GameData.SHOP_LAYOUT[row]
	return str(layout_row[col])


func _shop_navigable(index: int) -> bool:
	var id: String = _shop_item_id(index)
	if id == "":
		return false
	if id == "chest" and meta.all_cards_max():
		return false
	return true


func _open_shop() -> void:
	shop_message = ""
	shop_message_timer = 0.0
	if not _shop_navigable(shop_index):
		shop_index = 0
	overlay = "shop"
	sfx.play("click")


func _close_shop() -> void:
	if overlay == "shop":
		overlay = ""
	shop_message = ""
	shop_message_timer = 0.0
	sfx.play("click")


func _shop_toast(msg: String, col: Color = GameData.COL_GOLD) -> void:
	shop_message = msg
	shop_message_col = col
	shop_message_timer = 2.6
	queue_redraw()


func _shop_move(delta: int) -> void:
	var idx: int = shop_index
	for _i in range(9):
		idx = posmod(idx + delta, 9)
		if _shop_navigable(idx):
			shop_index = idx
			sfx.play("click")
			return


func _shop_activate() -> void:
	_shop_click_item(shop_index)


func _shop_cycle_title() -> void:
	var nxt: String = meta.cycle_title()
	sfx.play("click")
	if nxt == "":
		_shop_toast("已卸下稱號", GameData.COL_MUTED)
	else:
		_shop_toast("已裝備 稱號「%s」" % GameData.cosmetic_name(nxt), GameData.COL_GOOD)


func _shop_click_item(index: int) -> void:
	var item_id: String = _shop_item_id(index)
	if item_id == "":
		return
	var def: Dictionary = GameData.cosmetic_def(item_id)
	var typ: String = str(def.get("type", ""))
	if typ == "chest":
		if meta.all_cards_max():
			_shop_toast("寶箱已售罄（全部卡牌 5★）", GameData.COL_WARN)
			sfx.play("error")
			return
		if meta.get_gems() < int(def.get("price", 0)):
			_shop_toast("寶石不足：仲差 %d 寶石" % (int(def.get("price", 0)) - meta.get_gems()), GameData.COL_WARN)
			sfx.play("error")
			return
		_open_gem_confirm("chest", "chest")
		return
	if typ == "silver":
		if meta.get_gems() < int(def.get("price", 0)):
			_shop_toast("寶石不足：仲差 %d 寶石" % (int(def.get("price", 0)) - meta.get_gems()), GameData.COL_WARN)
			sfx.play("error")
			return
		_open_gem_confirm("silver", item_id)
		return
	if meta.owns_cosmetic(item_id):
		if meta.equipped_cosmetic(typ) == item_id:
			_shop_toast("已裝備 %s「%s」" % [_slot_label(typ), str(def.get("name", ""))], GameData.COL_MUTED)
			return
		if meta.equip_cosmetic(item_id):
			sfx.play("click")
			_shop_toast("已裝備 %s「%s」" % [_slot_label(typ), str(def.get("name", ""))], GameData.COL_GOOD)
		return
	var currency: String = str(def.get("currency", "gems"))
	var price: int = int(def.get("price", 0))
	if price < 0:
		_shop_toast("呢件裝飾只可以透過聯賽賽季獎獲得", GameData.COL_MUTED)
		sfx.play("error")
		return
	if currency == "gems" and meta.get_gems() < price:
		_shop_toast("寶石不足：仲差 %d 寶石" % (price - meta.get_gems()), GameData.COL_WARN)
		sfx.play("error")
		return
	if currency == "silver" and meta.get_silver() < price:
		_shop_toast("銀幣不足：仲差 %d 銀幣" % (price - meta.get_silver()), GameData.COL_WARN)
		sfx.play("error")
		return
	_open_gem_confirm("title" if currency == "silver" else "cosmetic", item_id)


func _click_shop(pos: Vector2) -> void:
	if _shop_close_rect().has_point(pos) or not _shop_panel_rect().has_point(pos):
		_close_shop()
		return
	if _shop_title_cycle_rect().has_point(pos):
		_shop_cycle_title()
		return
	for i in range(9):
		if _shop_buy_rect(i).has_point(pos):
			shop_index = i
			_shop_click_item(i)
			return
		if _shop_cell_rect(i).has_point(pos):
			shop_index = i
			return


func _open_missions() -> void:
	meta.refresh_missions()
	missions_tab = "daily"
	overlay = "missions"
	sfx.play("click")


func _close_missions() -> void:
	if overlay == "missions":
		overlay = ""
	sfx.play("click")


func _missions_set_tab(period: String) -> void:
	if missions_tab == period:
		return
	missions_tab = period
	sfx.play("click")


func _missions_claim_slot(i: int) -> void:
	var list: Array = meta.mission_list(missions_tab)
	if i < 0 or i >= list.size():
		return
	var m: Dictionary = list[i]
	if not bool(m.get("claimable", false)):
		sfx.play("error")
		return
	var res: Dictionary = meta.claim_mission(missions_tab, str(m.get("id", "")))
	if bool(res.get("ok", false)):
		sfx.play("star_up")
		_toast("已領取：+%d 銀幣、+%d 寶石" % [int(res.get("silver", 0)), int(res.get("gems", 0))], GameData.COL_GOLD)
	else:
		sfx.play("error")


func _click_missions(pos: Vector2) -> void:
	if _missions_close_rect().has_point(pos) or not _missions_panel_rect().has_point(pos):
		_close_missions()
		return
	if _missions_tab_rect("daily").has_point(pos):
		_missions_set_tab("daily")
		return
	if _missions_tab_rect("weekly").has_point(pos):
		_missions_set_tab("weekly")
		return
	for i in range(3):
		if _missions_claim_rect(i).has_point(pos):
			_missions_claim_slot(i)
			return


func _toggle_deck_card(kind: String, card_id: String) -> void:
	if not meta.is_unlocked(card_id):
		_toast("「%s」未解鎖，去卡牌收藏解鎖先可以放入牌組" % _card_name(card_id), GameData.COL_WARN)
		sfx.play("error")
		return
	var arr: Array = deck_towers if kind == "tower" else deck_monsters
	if arr.has(card_id):
		arr.erase(card_id)
		sfx.play("click")
		return
	if arr.size() >= GameData.DECK_SIZE:
		_toast("最多揀 %d 張，先移除一張" % GameData.DECK_SIZE, GameData.COL_WARN)
		sfx.play("error")
		return
	arr.append(card_id)
	sfx.play("click")


# ---------------------------------------------------------------------------
# 牌組 preset（deck-presets design-pack）
# ---------------------------------------------------------------------------
func _preset_lists_ok(tc: Array, mc: Array) -> bool:
	if tc.size() != GameData.DECK_SIZE or mc.size() != GameData.DECK_SIZE:
		return false
	var seen: Dictionary = {}
	for cid in tc:
		if not (cid is String) or not GameData.TOWERS.has(cid) or seen.has(cid):
			return false
		seen[cid] = true
	for cid in mc:
		if not (cid is String) or not GameData.MONSTERS.has(cid) or seen.has(cid):
			return false
		seen[cid] = true
	return true


func _preset_struct_ok(slot) -> bool:
	if not (slot is Dictionary):
		return false
	var tc = slot.get("tower_cards", null)
	var mc = slot.get("monster_cards", null)
	if not (tc is Array) or not (mc is Array):
		return false
	return _preset_lists_ok(tc, mc)


func _preset_same_as_deck(tc: Array, mc: Array) -> bool:
	if tc.size() != deck_towers.size() or mc.size() != deck_monsters.size():
		return false
	for i in range(tc.size()):
		if str(tc[i]) != str(deck_towers[i]):
			return false
	for i in range(mc.size()):
		if str(mc[i]) != str(deck_monsters[i]):
			return false
	return true


func _preset_slot_state(index: int) -> Dictionary:
	var slot = null
	if index >= 0 and index < deck_presets.size():
		slot = deck_presets[index]
	if slot == null:
		return {"state": "empty", "slot": null, "locked_ids": []}
	if not _preset_struct_ok(slot):
		return {"state": "corrupt", "slot": slot, "locked_ids": []}
	var tc: Array = slot["tower_cards"]
	var mc: Array = slot["monster_cards"]
	var locked_ids: Array = []
	for cid in tc:
		if not meta.is_unlocked(str(cid)):
			locked_ids.append(str(cid))
	for cid in mc:
		if not meta.is_unlocked(str(cid)):
			locked_ids.append(str(cid))
	if locked_ids.size() > 0:
		return {"state": "locked", "slot": slot, "locked_ids": locked_ids}
	if _preset_same_as_deck(tc, mc):
		return {"state": "active", "slot": slot, "locked_ids": []}
	return {"state": "saved", "slot": slot, "locked_ids": []}


func _preset_summary(slot) -> String:
	if slot == null:
		return "（空）仲未儲存牌組"
	if not _preset_struct_ok(slot):
		return "內容無效（無法載入）"
	var tnames: Array = []
	for cid in slot["tower_cards"]:
		tnames.append(_card_name(str(cid)))
	var mnames: Array = []
	for cid in slot["monster_cards"]:
		mnames.append(_card_name(str(cid)))
	return "塔 %s ｜ 怪 %s" % ["・".join(PackedStringArray(tnames)), "・".join(PackedStringArray(mnames))]


func _preset_save_ready() -> bool:
	return _preset_lists_ok(deck_towers, deck_monsters)


func _load_preset(index: int) -> void:
	if index < 0 or index > 2:
		return
	var info: Dictionary = _preset_slot_state(index)
	var state: String = str(info["state"])
	var slot_num: int = index + 1
	if state == "empty":
		_toast("「預設 %d」係空嘅，未儲存牌組" % slot_num, GameData.COL_MUTED)
		sfx.play("error")
		return
	if state == "corrupt":
		_toast("「預設 %d」已損壞，無法載入；可以覆寫或清除" % slot_num, GameData.COL_BAD)
		sfx.play("error")
		return
	if state == "locked":
		var locked_ids: Array = info["locked_ids"]
		var names: Array = []
		for i in range(mini(3, locked_ids.size())):
			names.append(_card_name(str(locked_ids[i])))
		var name_txt: String = "、".join(PackedStringArray(names))
		if locked_ids.size() > 3:
			name_txt += " 等"
		_toast("「預設 %d」有 %d 張卡未解鎖：%s。去卡牌收藏解鎖後再用。" % [slot_num, locked_ids.size(), name_txt], GameData.COL_WARN)
		sfx.play("error")
		return
	if state == "active":
		_toast("呢個 preset 已經係你而家嘅出戰牌組", GameData.COL_MUTED)
		sfx.play("click")
		return
	var slot: Dictionary = info["slot"]
	deck_towers = slot["tower_cards"].duplicate()
	deck_monsters = slot["monster_cards"].duplicate()
	sfx.play("click")
	_toast("已載入「預設 %d」 · 開始對戰時會寫入存檔" % slot_num, GameData.COL_GOOD)


func _save_preset_to(index: int) -> void:
	if index < 0 or index > 2:
		return
	if not _preset_save_ready():
		_toast("要揀齊 6 座塔 + 6 隻怪獸先儲存到", GameData.COL_WARN)
		sfx.play("error")
		return
	if not meta.save_preset(index, deck_towers, deck_monsters, "single"):
		_toast("寫入存檔失敗，請再試一次", GameData.COL_BAD)
		sfx.play("error")
		deck_presets = meta.get_presets("single")
		return
	deck_presets = meta.get_presets("single")
	sfx.play("click")
	_toast("已儲存到「預設 %d」" % (index + 1), GameData.COL_GOOD)


func _request_overwrite(index: int) -> void:
	if index < 0 or index > 2:
		return
	var info: Dictionary = _preset_slot_state(index)
	if str(info["state"]) == "empty":
		_save_preset_to(index)
		return
	if not _preset_save_ready():
		_toast("要揀齊 6 座塔 + 6 隻怪獸先儲存到", GameData.COL_WARN)
		sfx.play("error")
		return
	if str(info["state"]) == "active":
		_toast("呢個 preset 同而家嘅牌組一樣，唔使覆寫", GameData.COL_MUTED)
		sfx.play("click")
		return
	preset_confirm_action = "overwrite"
	preset_confirm_index = index
	overlay = "deck_preset_confirm"
	sfx.play("click")


func _request_clear(index: int) -> void:
	if index < 0 or index > 2:
		return
	var info: Dictionary = _preset_slot_state(index)
	if str(info["state"]) == "empty":
		return
	preset_confirm_action = "clear"
	preset_confirm_index = index
	overlay = "deck_preset_confirm"
	sfx.play("click")


func _apply_preset_confirm() -> void:
	var action: String = preset_confirm_action
	var index: int = preset_confirm_index
	preset_confirm_action = ""
	preset_confirm_index = -1
	if overlay == "deck_preset_confirm":
		overlay = ""
	if index < 0 or index > 2:
		return
	if action == "overwrite":
		if not meta.save_preset(index, deck_towers, deck_monsters, "single"):
			deck_presets = meta.get_presets("single")
			_toast("寫入存檔失敗，請再試一次", GameData.COL_BAD)
			sfx.play("error")
			return
		deck_presets = meta.get_presets("single")
		sfx.play("click")
		_toast("已覆寫「預設 %d」" % (index + 1), GameData.COL_GOOD)
	elif action == "clear":
		if not meta.clear_preset(index, "single"):
			_toast("清除失敗，請再試一次", GameData.COL_BAD)
			sfx.play("error")
			return
		deck_presets = meta.get_presets("single")
		sfx.play("click")
		_toast("已清除「預設 %d」" % (index + 1), GameData.COL_GOOD)


func _cancel_preset_confirm() -> void:
	preset_confirm_action = ""
	preset_confirm_index = -1
	if overlay == "deck_preset_confirm":
		overlay = ""
	sfx.play("click")


# ---------------------------------------------------------------------------
# 收藏：碎片工坊（同類碎片 10:1 升階／塔皮膚）
# ---------------------------------------------------------------------------
func _open_shard_lab() -> void:
	if overlay != "":
		return
	star_confirm_card_id = ""
	unlock_confirm_card_id = ""
	overlay = "shard_lab"
	sfx.play("click")


func _close_shard_lab() -> void:
	if overlay == "shard_lab":
		overlay = ""
	sfx.play("click")


func _do_shard_upgrade(kind: String, from_tier: String, all_times: bool) -> void:
	var chk: Dictionary = meta.can_upgrade_universal(kind, from_tier)
	if not bool(chk.get("ok", false)):
		sfx.play("error")
		match str(chk.get("reason", "")):
			"max":
				_toast("鑽石碎片已經係最高階，唔可以再升", GameData.COL_WARN)
			"short":
				_toast("%s唔夠 10 張（仲差 %d）" % [_shard_tier_label(kind, from_tier), int(chk.get("short", 0))], GameData.COL_WARN)
			_:
				_toast("呢款碎片唔可以升階", GameData.COL_WARN)
		return
	var times: int = int(chk.get("can_times", 1)) if all_times else 1
	if times <= 0:
		times = 1
	var res: Dictionary = meta.upgrade_universal(kind, from_tier, times)
	if not bool(res.get("ok", false)):
		sfx.play("error")
		_toast("%s唔夠（仲差 %d）" % [_shard_tier_label(kind, from_tier), int(res.get("short", 0))], GameData.COL_WARN)
		return
	sfx.play("star_up")
	var converted: int = int(res.get("converted", times))
	var to_tier: String = str(res.get("to_tier", ""))
	_toast("升級成功：%d 張%s → %d 張%s" % [converted * GameData.SHARD_UPGRADE_RATE, _shard_tier_label(kind, from_tier), converted, _shard_tier_label(kind, to_tier)], GameData.COL_GOOD)


func _do_shard_skin_action(tier_idx: int) -> void:
	if tier_idx < 0 or tier_idx >= GameData.UNIVERSAL_TIERS.size():
		return
	var tier_id: String = str(GameData.UNIVERSAL_TIERS[tier_idx])
	var skin_id: String = GameData.tower_skin_id(tier_id)
	var def: Dictionary = GameData.tower_skin_def(skin_id)
	if def.is_empty():
		return
	var skin_name: String = str(def.get("name", skin_id))
	if meta.owns_cosmetic(skin_id):
		if meta.equipped_tower_skin(tier_id) == skin_id:
			meta.unequip_tower_skin(tier_id)
			sfx.play("click")
			_toast("已卸下%s（%s階塔用返原版外觀）" % [skin_name, GameData.tier_name(tier_id)], GameData.COL_TEXT)
		else:
			meta.equip_tower_skin(skin_id)
			sfx.play("click")
			_toast("已裝備%s（%s階塔）" % [skin_name, GameData.tier_name(tier_id)], GameData.COL_GOOD)
		return
	var price: int = int(def.get("price", 0))
	var have: int = meta.get_universal(GameData.SHARD_KIND_TOWER, tier_id)
	if have < price:
		sfx.play("error")
		_toast("塔碎片唔夠：%s仲差 %d 張（皮膚只收同階塔碎片）" % [_shard_tier_label(GameData.SHARD_KIND_TOWER, tier_id), price - have], GameData.COL_WARN)
		return
	var res: Dictionary = meta.buy_tower_skin(skin_id)
	if not bool(res.get("ok", false)):
		sfx.play("error")
		match str(res.get("reason", "")):
			"owned":
				_toast("已經有呢款皮膚", GameData.COL_WARN)
			"shards":
				_toast("塔碎片唔夠（仲差 %d）" % int(res.get("short", 0)), GameData.COL_WARN)
			_:
				_toast("買唔到呢款皮膚", GameData.COL_WARN)
		return
	sfx.play("star_up")
	_toast("買到＋裝備 %s（%s階塔皮膚）" % [skin_name, GameData.tier_name(tier_id)], GameData.COL_GOLD)


func _click_shard_lab(pos: Vector2) -> void:
	if _shard_lab_close_rect().has_point(pos) or _shard_lab_done_rect().has_point(pos):
		_close_shard_lab()
		return
	if not _shard_lab_panel_rect().has_point(pos):
		_close_shard_lab()
		return
	for kind_idx in range(GameData.SHARD_KINDS.size()):
		var kind: String = str(GameData.SHARD_KINDS[kind_idx])
		for i in range(GameData.UNIVERSAL_TIERS.size() - 1):
			var tier_id: String = str(GameData.UNIVERSAL_TIERS[i])
			if _shard_lab_upgrade_rect(kind_idx, i).has_point(pos):
				_do_shard_upgrade(kind, tier_id, false)
				return
			if _shard_lab_upgrade_all_rect(kind_idx, i).has_point(pos):
				_do_shard_upgrade(kind, tier_id, true)
				return
	for i in range(GameData.UNIVERSAL_TIERS.size()):
		if _shard_lab_skin_btn_rect(i).has_point(pos):
			_do_shard_skin_action(i)
			return


func _draw_shard_lab() -> void:
	var panel: Rect2 = _shard_lab_panel_rect()
	_clay_modal(panel, M_GOLD, true)
	_text("碎片工坊", 368.0, 122.0, 24, M_INK)
	_text(_fit_text("10 張同類低階碎片 → 1 張同類高一階（木→銅→銀→金→鑽）；塔／怪碎片唔互通", 860.0, 12), 368.0, 146.0, 12, M_INK2)
	_clay_close_btn(_shard_lab_close_rect())
	_text("塔碎片（塔卡升星／塔皮膚）", 368.0, 178.0, 14, M_GOLD_DEEP)
	_text("怪碎片（怪卡升星）", 812.0, 178.0, 14, M_ORANGE_INK)
	for kind_idx in range(GameData.SHARD_KINDS.size()):
		var kind: String = str(GameData.SHARD_KINDS[kind_idx])
		for i in range(GameData.UNIVERSAL_TIERS.size()):
			_draw_shard_lab_shard_row(kind, kind_idx, i)
	_text("塔皮膚（只收同階塔碎片 · 只改外觀）", 368.0, 470.0, 14, M_GOLD_DEEP)
	for i in range(GameData.UNIVERSAL_TIERS.size()):
		_draw_shard_lab_skin_row(i)
	_text("點樣用？", 812.0, 476.0, 14, M_ORANGE_INK)
	var notes: Array = [
		"碎片分塔／怪兩類，各自有木／銅／銀／金／鑽五階。塔碎片只可以升塔階同買塔皮膚；怪碎片只可以升怪階。兩類唔可以互相轉換。",
		"多餘碎片可 10:1 升階：撳「升 1 次」升一張，撳「全升」將該階可升次數一次過升晒。鑽石已經係最高階。",
		"塔皮膚每階一款（木紋 20／銅鑄 20／銀輝 16／金冠 12／鑽稜 8），用同階塔碎片買；買入自動裝備，可隨時裝備／卸下。皮膚唔影響數值。",
		"5★ 後抽到重複卡會自動轉為同階同類碎片；升星時原始碎片唔夠，會自動用同階同類碎片補。",
	]
	var ny: float = 500.0
	for para in notes:
		for ln in _wrap_text(str(para), 400.0, 12):
			_text(str(ln), 812.0, ny, 12, M_INK2)
			ny += 19.0
		ny += 6.0
	_clay_button(_shard_lab_done_rect(), "閂埋（Esc）", "secondary", true, 15)

func _draw_shard_lab_shard_row(kind: String, kind_idx: int, tier_idx: int) -> void:
	var r: Rect2 = _shard_lab_row_rect(kind_idx, tier_idx)
	var tier_id: String = str(GameData.UNIVERSAL_TIERS[tier_idx])
	var tcol: Color = GameData.tier_color(tier_id)
	var have: int = meta.get_universal(kind, tier_id)
	var hov: bool = r.has_point(hover_pos)
	_clay_panel(r, 12.0, M_CREAM, M_HOVER_BORDER if hov else M_BORDER_SOFT, 1.6, false)
	_b01_fill(Rect2(r.position.x + 8.0, r.position.y + 9.0, 5.0, r.size.y - 18.0), 2.5, tcol.darkened(0.12) if tcol.get_luminance() > 0.68 else tcol)
	_draw_diamond(Vector2(r.position.x + 26.0, r.position.y + 23.0), 6.0, tcol)
	_text("%s階" % GameData.tier_name(tier_id), r.position.x + 40.0, r.position.y + 28.0, 13, _clay_ink(tcol))
	_text("×%d" % have, r.position.x + 86.0, r.position.y + 29.0, 15, M_INK if have > 0 else M_MUTED)
	var next_txt: String = "最高階"
	var can_one: bool = false
	var times_max: int = 0
	if tier_idx < GameData.UNIVERSAL_TIERS.size() - 1:
		var chk: Dictionary = meta.can_upgrade_universal(kind, tier_id)
		can_one = bool(chk.get("ok", false))
		times_max = int(chk.get("can_times", 0))
		var next_tier: String = str(chk.get("to_tier", ""))
		next_txt = ("10:1 → %s" % GameData.tier_name(next_tier)) if next_tier != "" else ""
	_text(next_txt, r.position.x + 136.0, r.position.y + 28.0, 11, M_MUTED)
	if tier_idx < GameData.UNIVERSAL_TIERS.size() - 1:
		var can_all: bool = can_one and times_max > 1
		var r1: Rect2 = _shard_lab_upgrade_rect(kind_idx, tier_idx)
		var r2: Rect2 = _shard_lab_upgrade_all_rect(kind_idx, tier_idx)
		_clay_button(r1, "升 1 次", "gold", can_one, 11)
		_clay_button(r2, "全升", "secondary", can_all, 11)

func _draw_shard_lab_skin_row(tier_idx: int) -> void:
	var r: Rect2 = _shard_lab_skin_rect(tier_idx)
	var tier_id: String = str(GameData.UNIVERSAL_TIERS[tier_idx])
	var tcol: Color = GameData.tier_color(tier_id)
	var skin_id: String = GameData.tower_skin_id(tier_id)
	var def: Dictionary = GameData.tower_skin_def(skin_id)
	if def.is_empty():
		return
	var owned: bool = meta.owns_cosmetic(skin_id)
	var equipped: bool = owned and meta.equipped_tower_skin(tier_id) == skin_id
	var price: int = int(def.get("price", 0))
	var have: int = meta.get_universal(GameData.SHARD_KIND_TOWER, tier_id)
	var hov: bool = r.has_point(hover_pos)
	_clay_panel(r, 12.0, M_CREAM, M_HOVER_BORDER if hov else M_BORDER_SOFT, 1.6, false)
	_b01_fill(Rect2(r.position.x + 8.0, r.position.y + 9.0, 5.0, r.size.y - 18.0), 2.5, tcol.darkened(0.12) if tcol.get_luminance() > 0.68 else tcol)
	draw_circle(Vector2(r.position.x + 32.0, r.position.y + 24.0), 15.0, Color(tcol, 0.22))
	draw_arc(Vector2(r.position.x + 32.0, r.position.y + 24.0), 15.0, 0.0, TAU, 24, _clay_ink(tcol), 1.6, true)
	_draw_diamond(Vector2(r.position.x + 32.0, r.position.y + 24.0), 7.0, tcol)
	_text("%s · %s階" % [str(def.get("name", "")), GameData.tier_name(tier_id)], r.position.x + 56.0, r.position.y + 21.0, 13, M_INK)
	var sub: String = ""
	var sub_col: Color = M_INK2
	if equipped:
		sub = "使用中"
		sub_col = M_GOOD
	elif owned:
		sub = "已擁有 · 未裝備"
		sub_col = M_GOLD_DEEP
	else:
		sub = "塔碎片 %d／%d" % [have, price]
		sub_col = M_INK2 if have >= price else M_RED
	_text(sub, r.position.x + 56.0, r.position.y + 38.0, 11, sub_col)
	var br: Rect2 = _shard_lab_skin_btn_rect(tier_idx)
	if equipped:
		_clay_button(br, "卸下", "secondary", true, 12)
	elif owned:
		_clay_button(br, "裝備", "primary", true, 12)
	else:
		_clay_button(br, "解鎖 %d" % price, "gold", have >= price, 12)

func _open_rules() -> void:
	if overlay != "":
		return
	star_confirm_card_id = ""
	unlock_confirm_card_id = ""
	overlay = "collection_rules"
	sfx.play("click")


func _close_rules() -> void:
	if overlay == "collection_rules":
		overlay = ""
	sfx.play("click")


func _cancel_confirm() -> void:
	star_confirm_card_id = ""
	unlock_confirm_card_id = ""
	sfx.play("click")


func _confirm_active_confirm() -> void:
	if star_confirm_card_id != "":
		_confirm_star_up(star_confirm_card_id)
	elif unlock_confirm_card_id != "":
		_confirm_unlock(unlock_confirm_card_id)


func _confirm_star_up(card_id: String) -> void:
	star_confirm_card_id = ""
	unlock_confirm_card_id = ""
	if _card_kind(card_id) == "" or not meta.is_unlocked(card_id):
		return
	var stars_before: int = meta.get_stars(card_id)
	if stars_before >= GameData.MAX_STARS:
		return
	var cost: int = GameData.star_shard_cost(card_id, stars_before + 1)
	var pay: Dictionary = meta.split_payment(card_id, cost)
	var chk: Dictionary = meta.can_star_up(card_id)
	if not bool(chk.get("ok", false)):
		if str(chk.get("reason", "")) == "silver":
			_toast("仲差 %d 銀幣（去聯賽／開箱賺銀幣）" % int(chk.get("short", 0)), GameData.COL_WARN)
		else:
			var tier_id: String = GameData.card_tier(card_id)
			var sk: String = GameData.card_shard_kind(card_id)
			_toast("碎片不足：仲差 %d（%s碎片得 %d）" % [int(pay["short"]), _shard_tier_label(sk, tier_id), meta.get_universal(sk, tier_id)], GameData.COL_WARN)
		sfx.play("error")
		return
	if not bool(pay["can_pay"]):
		_toast("碎片不足", GameData.COL_WARN)
		sfx.play("error")
		return
	var leftover: int = maxi(0, meta.get_shards(card_id) - int(pay["original"]))
	if not meta.star_up(card_id):
		_toast("升星失敗", GameData.COL_BAD)
		sfx.play("error")
		return
	sfx.play("star_up")
	var nm: String = _card_name(card_id)
	var new_stars: int = meta.get_stars(card_id)
	var msg: String = "%s 升到 %d★！（−%d 銀幣）" % [nm, new_stars, GameData.silver_star_cost(card_id)]
	if new_stars == GameData.LEVEL5_STAR:
		msg = "%s 升到 5★！局內最高 Lv5" % nm
		if leftover > 0:
			var sk2: String = GameData.card_shard_kind(card_id)
			msg += "；剩餘 %d 碎片轉為%s" % [leftover, _shard_tier_label(sk2, GameData.card_tier(card_id))]
	elif new_stars == GameData.LEVEL4_STAR:
		msg = "%s 升到 3★！局內最高 Lv4" % nm
	_toast(msg, GameData.COL_GOLD)


func _confirm_unlock(card_id: String) -> void:
	star_confirm_card_id = ""
	unlock_confirm_card_id = ""
	if _card_kind(card_id) == "" or meta.is_unlocked(card_id):
		return
	var chk: Dictionary = meta.can_unlock(card_id)
	if not bool(chk.get("ok", false)):
		if str(chk.get("reason", "")) == "silver":
			_toast("仲差 %d 銀幣（去聯賽／開箱賺銀幣）" % int(chk.get("short", 0)), GameData.COL_WARN)
		else:
			_toast("碎片不足（仲差 %d）" % int(chk.get("short", 0)), GameData.COL_WARN)
		sfx.play("error")
		return
	if not meta.unlock_card(card_id):
		_toast("解鎖失敗", GameData.COL_BAD)
		sfx.play("error")
		return
	sfx.play("star_up")
	_toast("解鎖 %s！1★（−%d 銀幣）" % [_card_name(card_id), GameData.silver_unlock_cost(card_id)], GameData.COL_GOLD)


func _try_unlock(card_id: String) -> void:
	if _card_kind(card_id) == "" or meta.is_unlocked(card_id):
		return
	var chk: Dictionary = meta.can_unlock(card_id)
	if bool(chk.get("ok", false)):
		unlock_confirm_card_id = card_id
		star_confirm_card_id = ""
		sfx.play("click")
		return
	if str(chk.get("reason", "")) == "silver":
		_toast("仲差 %d 銀幣（去聯賽／開箱賺銀幣）" % int(chk.get("short", 0)), GameData.COL_WARN)
	else:
		_toast("仲差 %d 碎片先解鎖" % int(chk.get("short", 0)), GameData.COL_WARN)
	sfx.play("error")


func _click_card_star(card_id: String) -> void:
	var state: String = _card_state(card_id)
	var tier_id: String = GameData.card_tier(card_id)
	if state == "unlockable":
		_try_unlock(card_id)
		return
	if state == "ready":
		_try_star_up(card_id)
		return
	if state == "locked":
		var d: int = maxi(0, GameData.card_unlock_cost(card_id) - meta.get_shards(card_id))
		_toast("仲差 %d 碎片先解鎖" % d, GameData.COL_WARN)
		sfx.play("error")
		return
	if state == "silver_short":
		var sc: int = maxi(0, GameData.silver_unlock_cost(card_id) - meta.get_silver()) if not meta.is_unlocked(card_id) else maxi(0, GameData.silver_star_cost(card_id) - meta.get_silver())
		_toast("仲差 %d 銀幣（去聯賽／開箱賺銀幣）" % sc, GameData.COL_WARN)
		sfx.play("error")
		return
	if state == "max":
		var skm: String = GameData.card_shard_kind(card_id)
		_toast("已經滿星（5★）；重複碎片會轉做%s" % _shard_tier_label(skm, tier_id), GameData.COL_MUTED)
		sfx.play("error")
		return
	var stars: int = meta.get_stars(card_id)
	var cost: int = GameData.star_shard_cost(card_id, stars + 1)
	var pay: Dictionary = meta.split_payment(card_id, cost)
	var skc: String = GameData.card_shard_kind(card_id)
	_toast("碎片不足：仲差 %d（%s碎片得 %d）" % [int(pay["short"]), _shard_tier_label(skc, tier_id), meta.get_universal(skc, tier_id)], GameData.COL_WARN)
	sfx.play("error")


func _click_confirm(pos: Vector2) -> void:
	if _confirm_ok_rect().has_point(pos):
		_confirm_active_confirm()
		return
	if _confirm_cancel_rect().has_point(pos) or _confirm_close_rect().has_point(pos):
		_cancel_confirm()
		return
	if not _confirm_panel_rect().has_point(pos):
		_cancel_confirm()


func _confirm_deck() -> void:
	if deck_towers.size() != GameData.DECK_SIZE or deck_monsters.size() != GameData.DECK_SIZE:
		_toast("要揀齊 6 座塔 + 6 隻怪獸先開得波", GameData.COL_WARN)
		sfx.play("error")
		return
	if not meta.set_deck(deck_towers, deck_monsters):
		_toast("牌組唔合法，請再揀過", GameData.COL_BAD)
		sfx.play("error")
		return
	sfx.play("click")
	_start_match()


func _reset_result_fields() -> void:
	result_awarded = false
	last_result_title = ""
	last_result_rank = 0
	last_result_chest = 0
	last_result_chest_gems = 0
	last_result_silver = 0
	last_result_delta = 0
	last_result_before = 0
	last_result_after = 0
	last_result_placing = false
	last_result_placement_completed = false
	last_result_placement_left = 0
	last_result_streak_bonus = 0
	last_result_bottom_protected = false
	last_result_shield_protected = false
	last_result_clamped = false
	last_result_promoted = false
	last_result_demoted = false
	last_result_division_before = {}
	last_result_division_after = {}
	last_result_xp = 0
	last_result_xp_match = 0
	last_result_level_before = 0
	last_result_level_after = 0
	last_result_levels_gained = 0
	last_result_points_gained = 0
	last_result_won = false
	last_result_draw = false
	last_result_reason = ""
	last_result_rows.clear()


func _start_match() -> void:
	_online_close_session()
	_perf_close({})
	my_lane = HUMAN_INDEX
	sim = Simulation.new()
	var seed_val: int = fixed_seed if fixed_seed >= 0 else (int(Time.get_ticks_usec() / 1000) % 1000000 + 1)
	sim.start_match(seed_val, meta.new_match_options())
	meta.begin_match()
	screen = SCREEN_BATTLE
	overlay = ""
	help_from_pause = false
	forfeit_confirm = false
	forfeit_confirm_action = ""
	forfeit_return_overlay = ""
	gem_confirm_kind = ""
	gem_confirm_arg = ""
	gem_confirm_return = ""
	active_lane = my_lane
	selected_build = ""
	selected_tower_id = -1
	selected_monster_id = -1
	hover_cell = Vector3i(-1, -1, -1)
	show_heat = false
	show_grid = false
	sim_accum = 0.0
	ai_timer = 0.0
	watching = false
	_reset_result_fields()
	camera_x = 0.0
	_drag_active = false
	_drag_button = 0
	_drag_moved = false
	_sell_pending = {}
	_shot_seq = 1
	effects.clear()
	particles.clear()
	floaters.clear()
	log_lines.clear()
	toast_text = ""
	toast_timer = 0.0
	tutorial_step = 0
	summon_unlock_notified = false
	overtime_notified = false
	tutorial_active = not meta.tutorial_seen
	_add_log("守住紅色賽道（生命 100），派怪打順時針下一個營。正規 15 分鐘＋1 分鐘加時後按生命排名！", GameData.COL_TEXT)
	_add_log("Q–Y 起塔 · 1–6 派怪（50 秒解鎖） · A／D 拖曳移鏡頭 · Space 暫停", GameData.COL_MUTED)
	_run_ai()
	var early: Array = sim.drain_events()
	if not early.is_empty():
		_process_events(early)
	if not tutorial_active:
		var tsum: String = meta.talent_short_summary()
		if tsum != "—":
			_toast("天賦生效：" + tsum, GameData.COL_GOLD)


# ---------------------------------------------------------------------------
# Slice 1 連線 client（server 權威）
# ---------------------------------------------------------------------------
func _start_online_connect(p_host: String, p_port: int) -> void:
	_online_close_session()
	online = true
	online_host = p_host
	online_port = p_port
	online_ready_sent = false
	online_in_battle = false
	online_ai_takeover = false
	online_result_mode = false
	online_result_ended = false
	online_result_out = false
	online_was_closed = false
	my_lane = HUMAN_INDEX
	net_client = NetClientScript.new()
	var opts: Dictionary = meta.new_match_options() if meta != null else {}
	var err: int = net_client.connect_to(online_host, online_port, opts, VERSION)
	if err != OK:
		_online_close_session()
		_toast("連線失敗：開咗 server 未？（%s:%d）" % [p_host, p_port], GameData.COL_BAD)
		sfx.play("error")
		return
	_toast("連線中… %s:%d" % [p_host, p_port], GameData.COL_MUTED)
	sfx.play("click")


func _online_close_session() -> void:
	if net_client != null:
		if net_client.state == NetClientScript.STATE_LOBBY or net_client.state == NetClientScript.STATE_PLAYING:
			net_client.send_leave("leave")
		net_client.close()
		net_client = null
	online = false
	online_host = ""
	online_port = 0
	online_ready_sent = false
	online_in_battle = false
	online_ai_takeover = false
	online_result_mode = false
	online_result_ended = false
	online_result_out = false
	online_was_closed = false


func _online_reconnect() -> void:
	var h: String = online_host if online_host != "" else ONLINE_DEFAULT_HOST
	var p: int = online_port if online_port > 0 else ONLINE_DEFAULT_PORT
	_back_to_menu()
	_start_online_connect(h, p)


func _online_menu_status() -> String:
	if not online or net_client == null:
		return ""
	match net_client.state:
		NetClientScript.STATE_CONNECTING, NetClientScript.STATE_HANDSHAKING:
			return "● 連線中… %s:%d" % [online_host, online_port]
		NetClientScript.STATE_LOBBY:
			return "● 已連線（座位 %d）・等待開局…" % (net_client.seat + 1)
		NetClientScript.STATE_PLAYING:
			return "● 對局進行中"
		NetClientScript.STATE_ENDED:
			return "● 對局完結"
	return ""


func _online_error_text(code: String, message: String, p_host: String, p_port: int) -> String:
	match code:
		"connect_failed":
			return "連線失敗：開咗 server 未？（%s:%d）" % [p_host, p_port]
		"connect_timeout":
			return "連線逾時（%s:%d）" % [p_host, p_port]
		"hello_timeout":
			return "伺服器冇回應（握手逾時）"
		"match_full":
			return "對局已滿／已開始，無法加入"
		"rules_mismatch":
			return "版本規則唔一致（請用同一個 build）"
		"version_mismatch":
			return "伺服器版本唔同"
		"bad_token", "expired_token":
			return "連線憑證錯誤"
		"server_shutdown":
			return "伺服器已關閉"
		"disconnected":
			return "與伺服器斷線"
	if message != "":
		return "連線錯誤：%s" % message
	return "連線錯誤：%s" % (code if code != "" else "unknown")


func _online_enter_battle() -> void:
	if net_client == null or online_in_battle:
		return
	_perf_close({})
	online_in_battle = true
	my_lane = clampi(net_client.seat, 0, 3)
	active_lane = my_lane
	online_ai_takeover = false
	sim = Simulation.new()
	screen = SCREEN_BATTLE
	overlay = ""
	help_from_pause = false
	forfeit_confirm = false
	forfeit_confirm_action = ""
	forfeit_return_overlay = ""
	gem_confirm_kind = ""
	gem_confirm_arg = ""
	gem_confirm_return = ""
	selected_build = ""
	selected_tower_id = -1
	selected_monster_id = -1
	hover_cell = Vector3i(-1, -1, -1)
	show_heat = false
	show_grid = false
	sim_accum = 0.0
	ai_timer = 0.0
	watching = false
	_reset_result_fields()
	online_result_mode = true
	online_result_ended = false
	online_result_out = false
	camera_x = 0.0
	_drag_active = false
	_drag_button = 0
	_drag_moved = false
	_sell_pending = {}
	_shot_seq = 1
	effects.clear()
	particles.clear()
	floaters.clear()
	log_lines.clear()
	toast_text = ""
	toast_timer = 0.0
	tutorial_step = 0
	summon_unlock_notified = false
	overtime_notified = false
	tutorial_active = false
	_add_log("連線對局：你係 %s 營（座位 %d）。所有操作由伺服器裁決。" % [GameData.faction_name(_human_id()), my_lane + 1], GameData.COL_TEXT)
	_add_log("Q–Y 起塔 · 1–6 派怪（50 秒解鎖） · A／D 拖曳移鏡頭 · H 說明", GameData.COL_MUTED)
	_toast("連線對局開始：你係 %s 營" % GameData.faction_name(_human_id()), GameData.COL_GOOD)


func _online_apply_snapshot(snap: Dictionary) -> void:
	if snap.is_empty():
		return
	if sim == null:
		_online_enter_battle()
	if sim == null:
		return
	sim.apply_snapshot(snap)


func _online_apply_seat_state(ss: Dictionary) -> void:
	if ss.is_empty() or net_client == null:
		return
	var seat: int = int(ss.get("seat", -1))
	if seat < 0 or seat != net_client.seat:
		return
	var takeover: bool = bool(ss.get("ai_takeover", false))
	if takeover != online_ai_takeover:
		online_ai_takeover = takeover
		if takeover and online_in_battle:
			_toast("連線超時：你嘅營由 AI 接管", GameData.COL_WARN)
			sfx.play("error")


func _online_check_result() -> void:
	if sim == null or not online_result_mode or online_result_ended:
		return
	var ended: bool = str(sim.state.status) != "running"
	if overlay == "result":
		if online_result_out and ended:
			_online_show_result(true)
		return
	if overlay != "":
		return
	var human = _human()
	var human_out: bool = human == null or not human.alive
	if ended:
		_online_show_result(true)
	elif human_out and not watching:
		_online_show_result(false)


func _online_show_result(ended: bool) -> void:
	if ended:
		online_result_ended = true
	else:
		online_result_out = true
	online_result_mode = true
	_show_result(ended)


func _online_on_closed() -> void:
	if net_client == null:
		return
	var code: String = net_client.error_code
	var message: String = net_client.last_error
	var h: String = online_host
	var p: int = online_port
	var was_ended: bool = online_result_ended or (sim != null and str(sim.state.status) != "running")
	var was_battle: bool = online_in_battle
	_online_close_session()
	if was_ended:
		# 完場後 server 關閉：保留結算畫面
		online_result_mode = true
		online_result_ended = true
		return
	if was_battle:
		_back_to_menu()
	_toast(_online_error_text(code, message, h, p), GameData.COL_BAD)
	sfx.play("error")


func _online_human_action(action: Dictionary) -> bool:
	if net_client == null or net_client.state != NetClientScript.STATE_PLAYING:
		return false
	if sim == null or str(sim.state.status) != "running" or overlay != "":
		return false
	if online_ai_takeover:
		_toast("你嘅營已經由 AI 接管", GameData.COL_WARN)
		return false
	var p = _human()
	if p == null or not p.alive:
		return false
	if bool(p.is_ai):
		online_ai_takeover = true
		_toast("你嘅營已經由 AI 接管", GameData.COL_WARN)
		return false
	if _overtime_locked():
		return false
	if net_client.send_action(action) <= 0:
		_toast("送唔到操作（連線唔穩定）", GameData.COL_BAD)
		sfx.play("error")
		return false
	return true


func _poll_online() -> void:
	if net_client == null:
		return
	var perf_bytes_before: int = int(net_client.snapshot_bytes_received)
	var perf_poll_t0: int = Time.get_ticks_usec()
	net_client.poll()
	_perf_poll_usec += Time.get_ticks_usec() - perf_poll_t0
	_perf_snap_bytes += int(net_client.snapshot_bytes_received) - perf_bytes_before
	if net_client.state == NetClientScript.STATE_LOBBY and not online_ready_sent:
		if net_client.send_ready():
			online_ready_sent = true
			_toast("已連線，等待開局…", GameData.COL_GOOD)
			sfx.play("click")
	var has_match: bool = (not net_client.match_start.is_empty()) or net_client.state == NetClientScript.STATE_PLAYING or net_client.state == NetClientScript.STATE_ENDED
	if net_client.seat >= 0 and not online_in_battle and has_match:
		_online_enter_battle()
	for ss in net_client.drain_seat_states():
		if ss is Dictionary:
			_online_apply_seat_state(ss)
	var perf_apply_t0: int = Time.get_ticks_usec()
	for snap in net_client.drain_snapshots():
		if snap is Dictionary and not online_result_ended:
			_perf_snap_n += 1
			_online_apply_snapshot(snap)
	_perf_apply_usec += Time.get_ticks_usec() - perf_apply_t0
	var perf_ev_t0: int = Time.get_ticks_usec()
	for batch in net_client.drain_events():
		if not (batch is Dictionary) or online_result_ended:
			continue
		var evs = batch.get("events", [])
		if evs is Array and not evs.is_empty() and online_in_battle and sim != null:
			_perf_ev_n += evs.size()
			_process_events(evs)
	_perf_ev_usec += Time.get_ticks_usec() - perf_ev_t0
	for r in net_client.drain_action_results():
		if r is Dictionary and not bool(r.get("ok", false)):
			_toast(GameData.action_message(str(r.get("reason", ""))), GameData.COL_BAD)
			sfx.play("error")
	net_client.drain_errors()
	if online_in_battle and sim != null:
		_online_check_result()
	if net_client != null and net_client.state == NetClientScript.STATE_CLOSED:
		_online_on_closed()


func _run_ai() -> void:
	if sim == null or str(sim.state.status) != "running":
		return
	for i in range(1, sim.state.players.size()):
		var p = sim.state.players[i]
		if p == null or not p.alive:
			continue
		var diff: String = "normal"
		if i < GameData.AI_PLAN.size() and GameData.AI_PLAN[i] != null:
			diff = str(GameData.AI_PLAN[i])
		var acts: Array = GameAI.decide(sim, p.id, diff)
		for a in acts:
			if a is Dictionary:
				sim.apply_action(p.id, a)


func _overtime_locked() -> bool:
	if sim == null or not sim.is_overtime():
		return false
	_toast(GameData.action_message("overtime"), GameData.COL_WARN)
	sfx.play("error")
	return true


func _human_action(action: Dictionary) -> bool:
	if online_result_mode:
		return _online_human_action(action)
	if sim == null or str(sim.state.status) != "running" or overlay != "":
		return false
	var p = _human()
	if p == null or not p.alive:
		return false
	if sim.is_overtime():
		_toast(GameData.action_message("overtime"), GameData.COL_WARN)
		sfx.play("error")
		return false
	var res: Dictionary = sim.apply_action(_human_id(), action)
	var evs: Array = sim.drain_events()
	_process_events(evs)
	if not bool(res.get("ok", false)):
		_toast(GameData.action_message(str(res.get("reason", ""))), GameData.COL_BAD)
		sfx.play("error")
		return false
	if tutorial_active:
		var k: String = str(action.get("kind", ""))
		if tutorial_step == 0 and k == "build":
			tutorial_step = 1
		elif tutorial_step == 1 and k == "summon":
			tutorial_step = 2
	return true


func _can_act_human() -> bool:
	if sim == null or str(sim.state.status) != "running" or overlay != "":
		return false
	var p = _human()
	if p == null or not p.alive:
		return false
	if online_result_mode:
		if net_client == null or net_client.state != NetClientScript.STATE_PLAYING:
			return false
		if online_ai_takeover or bool(p.is_ai):
			return false
	return true


func _tutorial_advance() -> void:
	if not tutorial_active:
		return
	sfx.play("click")
	if tutorial_step < 2:
		tutorial_step += 1
	else:
		_tutorial_finish()


func _tutorial_finish() -> void:
	if not tutorial_active:
		return
	tutorial_active = false
	tutorial_step = 0
	meta.set_tutorial_seen(true)


func _watch_match() -> void:
	if not _result_watch_available():
		return
	watching = true
	overlay = ""
	selected_build = ""
	selected_tower_id = -1
	selected_monster_id = -1
	_add_log("觀戰中：睇住其他三營決戰…", GameData.COL_MUTED)


func _result_watch_available() -> bool:
	return sim != null and str(sim.state.status) == "running"


func _fmt_time(sec: float) -> String:
	var s: int = maxi(0, int(floor(sec)))
	return "%02d:%02d" % [s / 60, s % 60]


func _survivor_before(a, b) -> bool:
	if absf(a.hp - b.hp) > 0.0001:
		return a.hp > b.hp
	if a.killed_bounty != b.killed_bounty:
		return a.killed_bounty > b.killed_bounty
	return a.index < b.index


func _eliminated_before(a, b) -> bool:
	if absf(a.eliminated_at - b.eliminated_at) > 0.0001:
		return a.eliminated_at > b.eliminated_at
	return a.index < b.index


func _rank_tie(a, b) -> bool:
	if a.alive != b.alive:
		return false
	if a.alive:
		return absf(a.hp - b.hp) <= 0.0001 and a.killed_bounty == b.killed_bounty
	return absf(a.eliminated_at - b.eliminated_at) <= 0.0001


## 對戰進行中（自己已被淘汰、其他營仲打緊）用嘅即時排名。
func _live_ranking() -> Array:
	var rows: Array = []
	if sim == null:
		return rows
	var survivors: Array = []
	var eliminated: Array = []
	for p in sim.state.players:
		if p == null:
			continue
		if p.alive:
			survivors.append(p)
		else:
			eliminated.append(p)
	for i in range(1, survivors.size()):
		var cur = survivors[i]
		var j: int = i - 1
		while j >= 0 and _survivor_before(cur, survivors[j]):
			survivors[j + 1] = survivors[j]
			j -= 1
		survivors[j + 1] = cur
	for i in range(1, eliminated.size()):
		var cur2 = eliminated[i]
		var j2: int = i - 1
		while j2 >= 0 and _eliminated_before(cur2, eliminated[j2]):
			eliminated[j2 + 1] = eliminated[j2]
			j2 -= 1
		eliminated[j2 + 1] = cur2
	var ordered: Array = []
	ordered.append_array(survivors)
	ordered.append_array(eliminated)
	var prev = null
	var prev_rank: int = 0
	for i in range(ordered.size()):
		var p2 = ordered[i]
		var rank_v: int = i + 1
		if i > 0 and prev != null and _rank_tie(p2, prev):
			rank_v = prev_rank
		rows.append({
			"player": p2.id, "index": p2.index, "rank": rank_v,
			"hp": int(round(p2.hp)), "alive": p2.alive,
			"eliminated_at": -1.0 if p2.alive else float(p2.eliminated_at),
			"killed_bounty": int(p2.killed_bounty), "is_ai": bool(p2.is_ai),
			"difficulty": str(p2.difficulty),
		})
		prev = p2
		prev_rank = rank_v
	return rows


func _player_rank(human) -> int:
	if sim == null or human == null:
		return 4
	if str(sim.state.status) != "running" and sim.state.rank.size() > 0:
		for e in sim.state.rank:
			if str(e.get("player", "")) == str(human.id):
				return int(e.get("rank", 4))
	var rows: Array = _live_ranking()
	for e in rows:
		if str(e.get("player", "")) == str(human.id):
			return int(e.get("rank", 4))
	return 4


func _show_result(ended: bool) -> void:
	if sim == null:
		return
	var human = _human()
	var human_id: String = _human_id()
	var rows: Array = []
	if ended and sim.state.rank.size() > 0:
		rows = sim.state.rank.duplicate(true)
	else:
		rows = _live_ranking()
	var rank: int = 4
	for e in rows:
		if str(e.get("player", "")) == human_id:
			rank = int(e.get("rank", 4))
			break
	var winner = sim.state.winner
	var won: bool = ended and winner != null and str(winner) == human_id
	var draw_game: bool = ended and (winner == null or str(winner) == "")
	var title: String = "你被淘汰"
	if won:
		title = "你嬴咗！"
	elif draw_game:
		title = "平局"
	elif ended:
		title = "對戰結束 · 第 %d 名" % rank
	elif human != null and human.alive:
		title = "對戰結束"
	var res: Dictionary = {}
	if not result_awarded and not online_result_mode:
		res = meta.apply_match(rank, false)
	result_awarded = true
	if not res.is_empty():
		last_result_silver = int(res.get("silver", 0))
		last_result_chest = int(res.get("chest", 0))
		last_result_chest_gems = int(res.get("chest_gems", 0))
		last_result_delta = int(res.get("delta", 0))
		last_result_before = int(res.get("before", 0))
		last_result_after = int(res.get("after", 0))
		last_result_placing = bool(res.get("placing", false))
		last_result_placement_completed = bool(res.get("placement_completed", false))
		last_result_placement_left = int(res.get("placement_left", 0))
		last_result_streak_bonus = int(res.get("streak_bonus", 0))
		last_result_bottom_protected = bool(res.get("bottom_protected", false))
		last_result_shield_protected = bool(res.get("shield_protected", false))
		last_result_clamped = bool(res.get("clamped", false))
		last_result_promoted = bool(res.get("promoted", false))
		last_result_demoted = bool(res.get("demoted", false))
		last_result_division_before = res.get("division_before", {})
		last_result_division_after = res.get("division_after", {})
		last_result_xp = int(res.get("xp", 0))
		last_result_xp_match = int(res.get("xp_match", 0))
		last_result_level_before = int(res.get("level_before", 0))
		last_result_level_after = int(res.get("level_after", 0))
		last_result_levels_gained = int(res.get("levels_gained", 0))
		last_result_points_gained = int(res.get("points_gained", 0))
	else:
		last_result_silver = 0
		last_result_chest = 0
		last_result_chest_gems = 0
		last_result_delta = 0
		last_result_xp = 0
		last_result_xp_match = 0
		last_result_level_before = 0
		last_result_level_after = 0
		last_result_levels_gained = 0
		last_result_points_gained = 0
	last_result_title = title
	last_result_rank = rank
	last_result_won = won
	last_result_draw = draw_game
	last_result_rows = rows
	last_result_reason = str(sim.state.end_reason) if ended else ""
	overlay = "result"
	selected_build = ""
	selected_tower_id = -1
	selected_monster_id = -1
	tutorial_active = false
	if won:
		sfx.play("victory")
	elif draw_game:
		sfx.play("draw")
	else:
		sfx.play("defeat")


func _check_match_end() -> void:
	if online_result_mode:
		return
	if sim == null or overlay == "result":
		return
	var human = _human()
	var ended: bool = str(sim.state.status) != "running"
	var human_out: bool = human == null or not human.alive
	if ended:
		_show_result(true)
	elif human_out and not watching:
		_show_result(false)


# ---------------------------------------------------------------------------
# 動作
# ---------------------------------------------------------------------------
func _select_build(tower_type: String) -> void:
	if _overtime_locked():
		return
	if selected_build == tower_type:
		selected_build = ""
	else:
		selected_build = tower_type
		selected_tower_id = -1
		selected_monster_id = -1
	sfx.play("click")


func _select_tower(tower_id: int) -> void:
	selected_build = ""
	selected_tower_id = tower_id
	selected_monster_id = -1
	# 如果座塔喺畫面外，將鏡頭捲過去
	var tw = _sim_tower_by_id(tower_id)
	if tw != null and tw.lane == active_lane:
		var sx: float = (float(tw.col) + 0.5) * float(GameData.TILE) - camera_x
		if sx < CAMERA_PAN_MARGIN or sx > float(GameData.VIEW_W) - CAMERA_PAN_MARGIN:
			camera_x = _clamp_camera((float(tw.col) + 0.5) * float(GameData.TILE) - float(GameData.VIEW_W) * 0.5)
	sfx.play("click")


func _selected_tower():
	if sim == null or selected_tower_id < 0:
		return null
	for tw in sim.state.towers:
		if tw.id == selected_tower_id:
			return tw
	selected_tower_id = -1
	return null


func _sim_tower_by_id(tower_id: int):
	if sim == null:
		return null
	for tw in sim.state.towers:
		if tw.id == tower_id:
			return tw
	return null


func _tower_at(lane_i: int, col: int, row: int):
	if sim == null:
		return null
	for tw in sim.state.towers:
		if tw.lane == lane_i and tw.col == col and tw.row == row:
			return tw
	return null


func _upgrade_selected() -> void:
	if not _can_act_human():
		_toast("你已被淘汰，得個睇字", GameData.COL_MUTED)
		return
	if _overtime_locked():
		return
	var tw = _selected_tower()
	if tw == null:
		_toast("先左鍵揀一座塔", GameData.COL_WARN)
		sfx.play("error")
		return
	if tw.owner != _human_id():
		_toast("唔可以升級對手嘅塔", GameData.COL_WARN)
		sfx.play("error")
		return
	_human_action({"kind": "upgrade", "tower_id": tw.id})


func _sell_selected() -> void:
	if not _can_act_human():
		_toast("你已被淘汰，得個睇字", GameData.COL_MUTED)
		return
	if _overtime_locked():
		return
	var tw = _selected_tower()
	if tw == null:
		_toast("先左鍵揀一座塔", GameData.COL_WARN)
		sfx.play("error")
		return
	if tw.owner != _human_id():
		_toast("唔可以賣對手嘅塔", GameData.COL_WARN)
		sfx.play("error")
		return
	var def: Dictionary = GameData.TOWERS.get(tw.type, {})
	var refund: int = int(floor(float(def.get("cost", 0)) * GameData.SELL_REFUND))
	_sell_pending = {
		"key": "%s:%d:%d" % [tw.owner, tw.col, tw.row],
		"refund": refund,
		"type_name": str(def.get("name", "塔")),
	}
	var ok: bool = _human_action({"kind": "sell", "tower_id": tw.id})
	_sell_pending = {}
	if ok:
		selected_tower_id = -1
		selected_monster_id = -1


func _summon(monster_type: String) -> void:
	if not _can_act_human():
		_toast("你已被淘汰，得個睇字", GameData.COL_MUTED)
		return
	if sim.state.t < float(GameData.SUMMON_LOCK) - 1e-6:
		_toast("開局 50 秒後先可以派怪（仲有 %.1fs）" % sim.summon_lock_remaining(), GameData.COL_WARN)
		sfx.play("error")
		return
	if _overtime_locked():
		return
	if _human_action({"kind": "summon", "monster_type": monster_type}):
		_perf_summon_req = 1
		_perf_summons_total += 1


func _upgrade_monster(monster_type: String) -> void:
	if not _can_act_human():
		_toast("你已被淘汰，得個睇字", GameData.COL_MUTED)
		return
	if _overtime_locked():
		return
	_human_action({"kind": "upgradeMonster", "monster_type": monster_type})


func _set_active_lane(index: int, keep_camera: bool = false) -> void:
	if index < 0 or index > 3:
		return
	var changed: bool = index != active_lane
	active_lane = index
	selected_tower_id = -1
	selected_monster_id = -1
	if not keep_camera and changed:
		camera_x = 0.0
	hover_cell = _cell_at(hover_pos)
	sfx.play("click")


func _clamp_camera(x: float) -> float:
	return clampf(x, 0.0, float(GameData.SCROLL_MAX))


func _camera_for_col(col: int) -> float:
	return _clamp_camera((float(col) + 0.5) * float(GameData.TILE) - float(GameData.VIEW_W) * 0.5)


func _update_camera(delta: float) -> void:
	if screen != SCREEN_BATTLE or overlay != "" or sim == null:
		return
	if _drag_active:
		return
	var dir: float = 0.0
	for k in GameData.CAMERA_LEFT_KEYS:
		if Input.is_key_pressed(k):
			dir -= 1.0
			break
	for k in GameData.CAMERA_RIGHT_KEYS:
		if Input.is_key_pressed(k):
			dir += 1.0
			break
	if dir != 0.0:
		var spd: float = CAMERA_SPEED * (2.0 if Input.is_key_pressed(KEY_SHIFT) else 1.0)
		camera_x = _clamp_camera(camera_x + dir * spd * delta)
		return
	if hover_pos.x >= 0.0 and hover_pos.x <= float(GameData.CANVAS_W) and hover_pos.y >= float(GameData.LANE_Y) and hover_pos.y <= float(GameData.LANE_Y + GameData.LANE_H):
		if hover_pos.x <= float(GameData.EDGE_SCROLL_MARGIN):
			camera_x = _clamp_camera(camera_x - CAMERA_EDGE_SPEED * delta)
		elif hover_pos.x >= float(GameData.VIEW_W) - float(GameData.EDGE_SCROLL_MARGIN):
			camera_x = _clamp_camera(camera_x + CAMERA_EDGE_SPEED * delta)


# ---------------------------------------------------------------------------
# 特效產生
# ---------------------------------------------------------------------------
func _add_ring(lane: int, pos: Vector2, color: Color, radius: float = 26.0, dur: float = 0.45, width: float = 2.5) -> void:
	effects.append({"kind": "ring", "lane": lane, "pos": pos, "color": color, "radius": radius, "dur": dur, "width": width, "t": 0.0})


func _shot_effect_count() -> int:
	var n: int = 0
	for e in effects:
		if str(e.get("kind", "")) == "shot":
			n += 1
	return n


func _add_shot(lane: int, tower_type: String, from: Vector2, to: Vector2, extra: Dictionary = {}) -> void:
	var fx: Dictionary = GameData.shot_fx(tower_type)
	var e: Dictionary = {
		"kind": "shot", "lane": lane, "tower_type": tower_type, "from": from, "to": to,
		"to0": to, "color": fx["color"], "core": fx["core"],
		"dur": float(fx["dur"]), "t": 0.0, "seed": _shot_seq,
		"cast_id": -1, "order": 0, "cast_size": 1,
		"target_id": -1, "target_r": 15.0, "target_flying": false,
		"missed": false, "miss_t": 0.0,
	}
	for k in extra:
		e[k] = extra[k]
	# 上限：shot 類 effects 最多 64 個，滿咗就移除最舊嗰個 shot（其他 kind 唔動）。
	if _shot_effect_count() >= MAX_SHOT_EFFECTS:
		for i in range(effects.size()):
			if str(effects[i].get("kind", "")) == "shot":
				effects.remove_at(i)
				break
	effects.append(e)
	_shot_seq += 1


func _add_particles(lane: int, pos: Vector2, color: Color, count: int = 6, speed: float = 70.0) -> void:
	for i in range(count):
		_shot_seq += 1
		var ang: float = TAU * float(i) / float(maxi(1, count)) + float(_shot_seq) * 0.37
		var sp: float = speed * (0.55 + 0.45 * float((i * 37) % 10) / 10.0)
		particles.append({
			"lane": lane, "pos": pos, "vel": Vector2(cos(ang), sin(ang)) * sp,
			"color": color, "size": 2.5 + float(i % 3) * 0.8,
			"dur": 0.45 + float(i % 4) * 0.06, "t": 0.0,
		})


func _add_floater(lane: int, pos: Vector2, text: String, color: Color, size: int = 14) -> void:
	if floaters.size() > 48:
		floaters.pop_front()
	floaters.append({"lane": lane, "pos": pos, "text": text, "color": color, "size": size, "dur": 1.0, "t": 0.0})


func _add_portal_fx(lane: int, pos: Vector2, color: Color) -> void:
	effects.append({"kind": "portal", "lane": lane, "pos": pos, "color": color, "dur": 0.6, "t": 0.0})
	_add_particles(lane, pos, color.lightened(0.25), 6, 55.0)


func _fx_monster_center(m) -> Vector2:
	var s: float = float(GameData.MONSTER_RADIUS.get(m.type, 12.0))
	var p: Vector2 = battle_view.lane_px(m.x, m.y)
	return p + Vector2(0, -s * (1.25 if GameData.is_flying(m.type) else 0.10))


func _shot_hit_time(e: Dictionary) -> float:
	var ttype: String = str(e.get("tower_type", "arrow"))
	var fx: Dictionary = GameData.shot_fx(ttype)
	var dur: float = float(fx["dur"])
	if ttype == "tesla":
		return float(int(e.get("order", 0)) + 1) * float(fx.get("hop_delay", 0.035))
	if ttype == "flame":
		return dur * float(fx["tf"]) + float(fx.get("stagger", 0.0)) * float(mini(int(e.get("order", 0)), 3))
	return dur * float(fx["tf"])


func _update_shot_tracking(e: Dictionary, mons: Dictionary) -> void:
	if bool(e.get("missed", false)) or int(e.get("target_id", -1)) < 0:
		return
	var t_sec: float = float(e.get("t", 0.0))
	if t_sec >= _shot_hit_time(e):
		return
	var m = mons.get(int(e.get("target_id", -1)), null)
	var gone: bool = m == null or not m.alive
	if not gone and sim != null and sim._is_hidden(m):
		gone = true
	if gone:
		e["missed"] = true
		e["miss_t"] = t_sec
		return
	e["to"] = _fx_monster_center(m)


func _update_fx(delta: float) -> void:
	var mons: Dictionary = {}
	if sim != null and sim.state != null and _shot_effect_count() > 0:
		for m in sim.state.monsters:
			if m.alive:
				mons[m.id] = m
	var i: int = effects.size() - 1
	while i >= 0:
		effects[i]["t"] = float(effects[i].get("t", 0.0)) + delta
		if str(effects[i].get("kind", "")) == "shot":
			_update_shot_tracking(effects[i], mons)
		if float(effects[i]["t"]) >= float(effects[i].get("dur", 0.3)):
			effects.remove_at(i)
		i -= 1
	i = particles.size() - 1
	while i >= 0:
		particles[i]["t"] = float(particles[i].get("t", 0.0)) + delta
		if float(particles[i]["t"]) >= float(particles[i].get("dur", 0.5)):
			particles.remove_at(i)
		i -= 1
	i = floaters.size() - 1
	while i >= 0:
		floaters[i]["t"] = float(floaters[i].get("t", 0.0)) + delta
		if float(floaters[i]["t"]) >= float(floaters[i].get("dur", 1.0)):
			floaters.remove_at(i)
		i -= 1


func _fx_for_lane(list: Array, lane: int) -> Array:
	var out: Array = []
	for e in list:
		if int(e.get("lane", lane)) == lane:
			out.append(e)
	return out


# ---------------------------------------------------------------------------
# 事件 → 畫面／音效／戰報
# ---------------------------------------------------------------------------
func _process_events(events: Array) -> void:
	for ev in events:
		if not (ev is Dictionary):
			continue
		var kind: String = str(ev.get("event", ""))
		match kind:
			"towerBuilt":
				_ev_tower_built(ev)
			"towerUpgraded":
				_ev_tower_upgraded(ev)
			"towerDestroyed":
				_ev_tower_destroyed(ev)
			"summoned":
				_ev_summoned(ev)
			"monsterUpgraded":
				_ev_monster_upgraded(ev)
			"income":
				_ev_income(ev)
			"incomeFast":
				_ev_income_fast()
			"baseWave":
				_ev_base_wave(ev)
			"leak":
				_ev_leak(ev)
			"teleport":
				_ev_teleport(ev)
			"kill":
				_ev_kill(ev)
			"shot":
				_ev_shot(ev)
			"towersCleared":
				_ev_towers_cleared(ev)
			"eliminated":
				_ev_eliminated(ev)
			"matchEnd":
				_ev_match_end(ev)


func _ev_tower_built(ev: Dictionary) -> void:
	var pid: String = str(ev.get("player", ""))
	var lane: int = GameData.faction_index(pid)
	var ttype: String = str(ev.get("tower_type", ""))
	var pos: Vector2 = battle_view.cell_px(int(ev.get("col", 0)), int(ev.get("row", 0))) + Vector2(0, 6)
	var team: Color = GameData.faction_color(pid)
	_add_ring(lane, pos, team, 30.0, 0.45, 2.6)
	_add_particles(lane, pos, team.lightened(0.2), 8, 65.0)
	if pid == _human_id():
		var def: Dictionary = GameData.TOWERS.get(ttype, {})
		sfx.play("build")
		_add_log("你起咗 %s（-%d 資）" % [str(def.get("name", ttype)), int(def.get("cost", 0))], team.lightened(0.25))


func _ev_tower_upgraded(ev: Dictionary) -> void:
	var pid: String = str(ev.get("player", ""))
	var lane: int = int(ev.get("lane", GameData.faction_index(pid)))
	var ttype: String = str(ev.get("tower_type", ""))
	var pos: Vector2 = battle_view.cell_px(int(ev.get("col", 0)), int(ev.get("row", 0))) + Vector2(0, 4)
	var tw = _sim_tower_by_id(int(ev.get("tower_id", -1)))
	var lv: int = int(tw.level) if tw != null else 2
	_add_ring(lane, pos, GameData.COL_GOLD, 34.0, 0.5, 2.4)
	_add_particles(lane, pos, GameData.COL_GOLD, 7, 60.0)
	_add_floater(lane, pos + Vector2(0, -22), "Lv.%d" % lv, GameData.COL_GOLD, 13)
	if pid == _human_id():
		var def: Dictionary = GameData.TOWERS.get(ttype, {})
		sfx.play("upgrade")
		_add_log("你將 %s 升到 Lv.%d" % [str(def.get("name", ttype)), lv], GameData.COL_GOLD)


func _ev_tower_destroyed(ev: Dictionary) -> void:
	var pid: String = str(ev.get("player", ""))
	var lane: int = GameData.faction_index(pid)
	var col: int = int(ev.get("col", 0))
	var row: int = int(ev.get("row", 0))
	var pos: Vector2 = battle_view.cell_px(col, row)
	var team: Color = GameData.faction_color(pid)
	var key: String = "%s:%d:%d" % [pid, col, row]
	if not _sell_pending.is_empty() and str(_sell_pending.get("key", "")) == key:
		var refund: int = int(_sell_pending.get("refund", 0))
		var tname: String = str(_sell_pending.get("type_name", "塔"))
		_add_floater(lane, pos + Vector2(0, -18), "+%d" % refund, GameData.COL_GOLD, 15)
		_add_ring(lane, pos, GameData.COL_GOLD, 24.0, 0.35, 2.0)
		_add_particles(lane, pos, team, 5, 55.0)
		if pid == _human_id():
			sfx.play("sell")
			_add_log("你賣咗 %s（+%d 資）" % [tname, refund], GameData.COL_GOLD)
		return
	_add_ring(lane, pos, Color("#ff6b6b"), 34.0, 0.55, 2.6)
	_add_particles(lane, pos, Color("#9aa4b8"), 10, 85.0)
	_add_floater(lane, pos + Vector2(0, -18), "拆塔！", Color("#ff8a8a"), 14)
	if pid == _human_id():
		sfx.play("tower_down")
		_add_log("你座塔俾人拆咗！", GameData.COL_BAD)


func _ev_summoned(ev: Dictionary) -> void:
	var pid: String = str(ev.get("player", ""))
	var victim: String = str(ev.get("victim", ""))
	var lane: int = GameData.faction_index(victim)
	var mtype: String = str(ev.get("monster_type", ""))
	var mname: String = str(GameData.MONSTERS.get(mtype, {}).get("name", mtype))
	var count: int = int(ev.get("count", GameData.monster_count(mtype)))
	var cost: int = int(ev.get("cost", GameData.monster_total_cost(mtype)))
	var team: Color = GameData.faction_color(pid)
	var pos: Vector2 = _portal_pos()
	_add_ring(lane, pos, team, 26.0, 0.45, 2.4)
	_add_particles(lane, pos, team.lightened(0.15), 7, 60.0)
	if pid == _human_id():
		sfx.play("send")
		_add_log("你派咗 %s ×%d（-%d 資）去打 %s 營" % [mname, count, cost, GameData.faction_name(victim)], team.lightened(0.25))
	elif victim == _human_id():
		sfx.play("enemy_leak")
		_add_log("%s 派咗 %s ×%d 嚟打你！" % [GameData.faction_name(pid), mname, count], GameData.COL_WARN)
	elif lane == active_lane:
		_add_log("%s → %s：%s ×%d" % [GameData.faction_name(pid), GameData.faction_name(victim), mname, count], GameData.COL_MUTED)


func _ev_monster_upgraded(ev: Dictionary) -> void:
	var pid: String = str(ev.get("player", ""))
	if pid != _human_id():
		return
	var mtype: String = str(ev.get("monster_type", ""))
	var mname: String = str(GameData.MONSTERS.get(mtype, {}).get("name", mtype))
	sfx.play("monster_upgrade")
	_add_log("你將 %s 升到 Lv.%d" % [mname, int(ev.get("level", 1))], GameData.COL_GOLD)


func _ev_income(ev: Dictionary) -> void:
	var pid: String = str(ev.get("player", ""))
	var lane: int = GameData.faction_index(pid)
	var amount: int = int(ev.get("amount", 0))
	if amount <= 0:
		return
	var pos: Vector2 = _base_pos()
	_add_floater(lane, pos + Vector2(0, -20), "+%d 資" % amount, GameData.COL_GOLD, 16)
	_add_ring(lane, pos, GameData.COL_GOLD, 40.0, 0.6, 2.4)
	if pid == _human_id():
		sfx.play("income")
		if bool(ev.get("fast", false)):
			_add_log("收入結算（10 秒加速）：+%d 資" % amount, GameData.COL_GOLD)
		else:
			_add_log("收入結算：+%d 資" % amount, GameData.COL_GOLD)
	else:
		_add_particles(lane, pos, GameData.COL_GOLD, 5, 50.0)


func _ev_income_fast() -> void:
	_toast("10:00！收入加速：每 10 秒結算一次（×2）", GameData.COL_GOLD)
	_add_log("10:00 收入加速：每 20 秒變每 10 秒結算", GameData.COL_GOLD)
	sfx.play("income")


func _ev_base_wave(ev: Dictionary) -> void:
	var from_id: String = str(ev.get("from", ""))
	var lane: int = int(ev.get("lane", 0))
	var count: int = int(ev.get("count", GameData.BASE_WAVE_COUNT))
	var grunt_count: int = int(ev.get("grunt_count", count))
	var wave: int = int(ev.get("wave", 1))
	var special_label: String = str(ev.get("special_label", ""))
	var boss: bool = bool(ev.get("boss", false))
	var specials: Array = []
	if ev.get("specials", []) is Array:
		specials = ev.get("specials", [])
	var specials_txt: Array = []
	for sp in specials:
		if not (sp is Dictionary):
			continue
		var stype: String = str(sp.get("type", ""))
		var scount: int = int(sp.get("count", 0))
		if stype == "" or scount <= 0:
			continue
		var sname: String = str(GameData.MONSTERS.get(stype, {}).get("name", stype))
		specials_txt.append("%s×%d" % [sname, scount])
	var specials_join: String = "、".join(specials_txt)
	var hp_mult: float = float(ev.get("hp_mult", 1.0))
	var stats_txt: Array = ["HP ×%.2f" % hp_mult]
	var armor_bonus: int = int(ev.get("armor_bonus", 0))
	if armor_bonus > 0:
		stats_txt.append("護甲 +%d" % armor_bonus)
	var speed_mult: float = float(ev.get("speed_mult", 1.0))
	if speed_mult > 1.001:
		stats_txt.append("移速 ×%.2f" % speed_mult)
	var leak_bonus: int = int(ev.get("leak_bonus", 0))
	if leak_bonus > 0:
		stats_txt.append("漏怪 +%d" % leak_bonus)
	var stats_join: String = "、".join(stats_txt)
	var target_id: String = ""
	if lane >= 0 and lane < sim.state.players.size() and sim.state.players[lane] != null:
		target_id = str(sim.state.players[lane].id)
	var pos: Vector2 = _portal_pos()
	var wave_title: String = "第 %d 波" % wave
	if special_label != "":
		wave_title += "・" + special_label
	var log_col: Color = GameData.COL_MUTED
	if boss:
		log_col = GameData.COL_BAD
	elif not specials_txt.is_empty():
		log_col = GameData.COL_WARN
	var ring_col: Color = Color("#b7c4dc")
	if boss:
		ring_col = Color("#ff6b6b")
	elif not specials_txt.is_empty():
		ring_col = Color("#f6a04d")
	_add_ring(lane, pos, ring_col, 22.0, 0.4, 1.8)
	if not specials_txt.is_empty():
		_add_floater(lane, pos + Vector2(0, -26), special_label if special_label != "" else "特殊波", ring_col, 15)
	if from_id == _human_id():
		if specials_txt.is_empty():
			_add_log("你嘅基礎波（第 %d 波）出發：%d 隻去打 %s 營（%s）" % [wave, count, GameData.faction_name(target_id), stats_join], log_col)
		else:
			_add_log("你嘅基礎波（%s）出發：%d 小兵＋%s（共 %d 隻）去打 %s 營（%s）" % [wave_title, grunt_count, specials_join, count, GameData.faction_name(target_id), stats_join], log_col)
	elif lane == active_lane:
		if specials_txt.is_empty():
			_add_log("%s 基礎波（第 %d 波）：%d 隻（%s）" % [GameData.faction_name(from_id), wave, count, stats_join], log_col)
		else:
			_add_log("%s 基礎波（%s）：%d 小兵＋%s（共 %d 隻）（%s）" % [GameData.faction_name(from_id), wave_title, grunt_count, specials_join, count, stats_join], log_col)
	if lane == active_lane and from_id != _human_id() and not specials_txt.is_empty():
		if boss:
			_toast("BOSS 來襲！%s 第 %d 波：%s" % [GameData.faction_name(from_id), wave, specials_join], GameData.COL_BAD)
		else:
			_toast("精英波來襲！%s 第 %d 波：%s" % [GameData.faction_name(from_id), wave, specials_join], GameData.COL_WARN)


func _ev_teleport(ev: Dictionary) -> void:
	var from_lane: int = int(ev.get("from_lane", 0))
	var to_lane: int = int(ev.get("to_lane", 0))
	var mtype: String = str(ev.get("monster_type", ""))
	var mname: String = str(GameData.MONSTERS.get(mtype, {}).get("name", mtype))
	var team: Color = GameData.faction_color(str(ev.get("owner", "")))
	_add_portal_fx(from_lane, _base_pos(), team.lightened(0.35))
	_add_portal_fx(to_lane, _portal_pos(), team.lightened(0.1))
	_add_floater(to_lane, _portal_pos() + Vector2(0, -26), "傳送！", team.lightened(0.3), 13)
	if from_lane == active_lane:
		_add_log("%s 漏出出口 → 傳送去 %s 營入口" % [mname, GameData.faction_name(str(sim.state.players[to_lane].id) if to_lane >= 0 and to_lane < sim.state.players.size() and sim.state.players[to_lane] != null else "")], GameData.COL_WARN)


func _ev_towers_cleared(ev: Dictionary) -> void:
	var pid: String = str(ev.get("player", ""))
	var count: int = int(ev.get("count", 0))
	if count <= 0:
		return
	var lane: int = GameData.faction_index(pid)
	var pos: Vector2 = _base_pos()
	_add_ring(lane, pos, GameData.COL_BAD, 62.0, 0.9, 3.0)
	if pid == _human_id():
		_add_log("你賽道上 %d 座塔全部被清除！" % count, GameData.COL_BAD)
		sfx.play("tower_down")
	elif lane == active_lane:
		_add_log("%s 營 %d 座塔已清除" % [GameData.faction_name(pid), count], GameData.COL_MUTED)


func _ev_leak(ev: Dictionary) -> void:
	var victim: String = str(ev.get("victim", ""))
	var lane: int = GameData.faction_index(victim)
	var dmg: int = int(ev.get("damage", 0))
	var pos: Vector2 = _base_pos()
	_add_floater(lane, pos + Vector2(0, -22), "-%d 生命" % dmg, GameData.COL_BAD, 17)
	_add_ring(lane, pos, GameData.COL_HP, 46.0, 0.55, 3.0)
	_add_particles(lane, pos, GameData.COL_HP, 8, 80.0)
	if victim == _human_id():
		sfx.play("leak")
		_add_log("漏怪！你扣咗 %d 生命" % dmg, GameData.COL_BAD)
	elif lane == active_lane:
		_add_log("%s 漏怪（-%d 生命）" % [GameData.faction_name(victim), dmg], GameData.COL_MUTED)


func _ev_kill(ev: Dictionary) -> void:
	var defender: String = str(ev.get("defender", ""))
	var lane: int = int(ev.get("lane", 0))
	var mtype: String = str(ev.get("monster_type", ""))
	var mdef: Dictionary = GameData.MONSTERS.get(mtype, {})
	var mcol: Color = mdef.get("color", Color("#e8edf7"))
	var pos: Vector2 = battle_view.lane_px(float(ev.get("x", 0.0)), float(ev.get("y", 0.0)))
	var bounty: int = int(ev.get("bounty", 0))
	if bounty > 0:
		_add_floater(lane, pos + Vector2(0, -14), "+%d" % bounty, GameData.COL_GOLD, 12)
	_add_ring(lane, pos, mcol.lightened(0.35), 20.0, 0.34, 2.4)
	_add_particles(lane, pos, mcol, 9, 105.0)
	_add_particles(lane, pos, Color("#fff2cc"), 4, 135.0)
	if defender == _human_id():
		sfx.play("kill")
	# 自己派嘅怪被殺唔再洗版通知（擊殺特效／賞金照舊）。


func _ev_shot(ev: Dictionary) -> void:
	var lane: int = int(ev.get("lane", 0))
	var ttype: String = str(ev.get("tower_type", "arrow"))
	var fx: Dictionary = GameData.shot_fx(ttype)
	var c: Vector2 = battle_view.cell_px(int(ev.get("col", 0)), int(ev.get("row", 0)))
	var target_r: float = float(ev.get("target_r", 15.0))
	var flying: bool = bool(ev.get("target_flying", false))
	var p: Vector2 = battle_view.lane_px(float(ev.get("x", 0.0)), float(ev.get("y", 0.0)))
	var body: Vector2 = p + Vector2(0, -target_r * (1.25 if flying else 0.10))
	var pivot: Vector2 = c + Vector2(0, -20)
	var dir: Vector2 = body - pivot
	if dir.length_squared() < 0.0001:
		dir = Vector2.RIGHT
	dir = dir.normalized()
	var from: Vector2 = c + (fx["muzzle"] as Vector2) + dir * float(fx.get("out", 12.0))
	if ttype == "twin":
		var side: float = 1.0 if _shot_seq % 2 == 0 else -1.0
		from += dir.orthogonal() * float(fx.get("side", 7.5)) * side
	from.y = maxf(from.y, GameData.LANE_Y + 4.0 + 10.0)
	_add_shot(lane, ttype, from, body, {
		"cast_id": int(ev.get("cast_id", -1)),
		"order": int(ev.get("order", 0)),
		"cast_size": int(ev.get("cast_size", 1)),
		"target_id": int(ev.get("target_id", -1)),
		"target_r": target_r,
		"target_flying": flying,
		"to0": body,
	})
	if lane == active_lane:
		sfx.play("shot_%s" % ttype)


func _ev_eliminated(ev: Dictionary) -> void:
	var pid: String = str(ev.get("player", ""))
	var lane: int = GameData.faction_index(pid)
	var pos: Vector2 = _base_pos()
	_add_ring(lane, pos, GameData.COL_BAD, 54.0, 0.8, 3.2)
	_add_particles(lane, pos, GameData.faction_color(pid), 14, 110.0)
	if pid == _human_id():
		_add_log("你已被淘汰！", GameData.COL_BAD)
	else:
		_add_log("%s 已被淘汰！" % GameData.faction_name(pid), GameData.COL_GOOD)
		sfx.play("tower_down")


func _ev_match_end(ev: Dictionary) -> void:
	var w = ev.get("winner", null)
	var reason: String = str(ev.get("reason", ""))
	var why: String = ""
	match reason:
		"time":
			why = "時間到"
		"lastStanding":
			why = "最後生還"
		"allEliminated":
			why = "全員淘汰"
	if w == null or str(w) == "":
		_add_log("對戰結束：平局", GameData.COL_TEXT)
	elif why != "":
		_add_log("對戰結束（%s）：%s 勝出" % [why, GameData.faction_name(str(w))], GameData.COL_GOLD)
	else:
		_add_log("對戰結束：%s 勝出" % GameData.faction_name(str(w)), GameData.COL_GOLD)


# ---------------------------------------------------------------------------
# _process
# ---------------------------------------------------------------------------
func _process(delta: float) -> void:
	var perf_now: int = Time.get_ticks_usec()
	var perf_dt_ms: float = 0.0
	if _perf_prev_usec > 0:
		perf_dt_ms = float(perf_now - _perf_prev_usec) / 1000.0
	_perf_prev_usec = perf_now
	var perf_t0: int = perf_now
	_poll_online()
	if battle_view != null:
		battle_view.pump_draw_cache()
	anim_time += delta
	for m in motes:
		m["x"] = fmod(float(m["x"]) + float(m["speed"]) * delta, 1600.0)
		m["y"] = float(m["y"]) - float(m["speed"]) * 0.4 * delta
		if float(m["y"]) < -12.0:
			m["y"] = 912.0
	if toast_timer > 0.0:
		toast_timer = maxf(0.0, toast_timer - delta)
	if shop_message_timer > 0.0:
		shop_message_timer = maxf(0.0, shop_message_timer - delta)
		if shop_message_timer <= 0.0:
			shop_message = ""
	_update_fx(delta)
	_update_camera(delta)
	_tick_meta_anim()
	if screen == SCREEN_BATTLE and sim != null:
		var paused: bool = overlay == "pause" or overlay == "help" or overlay == "result" or overlay == "forfeit_confirm"
		if not paused and not online_result_mode and str(sim.state.status) == "running":
			var perf_sim_t0: int = Time.get_ticks_usec()
			sim_accum += delta
			var steps: int = 0
			while sim_accum >= GameData.FIXED_DT and steps < 30:
				sim.step(GameData.FIXED_DT)
				sim_accum -= GameData.FIXED_DT
				steps += 1
				if str(sim.state.status) != "running":
					break
				ai_timer += GameData.FIXED_DT
				if ai_timer >= GameData.AI_INTERVAL:
					ai_timer -= GameData.AI_INTERVAL
					_run_ai()
			if sim_accum > 0.25:
				sim_accum = 0.25
			if steps > 0:
				var evs: Array = sim.drain_events()
				if not evs.is_empty():
					_process_events(evs)
			_perf_sim_usec += Time.get_ticks_usec() - perf_sim_t0
		if not paused and not online_result_mode:
			_check_match_end()
		if not summon_unlock_notified and str(sim.state.status) == "running" and float(sim.state.t) >= float(GameData.SUMMON_LOCK) - 1e-6:
			summon_unlock_notified = true
			_toast("50 秒到！派怪已解鎖（撳 1–6）", GameData.COL_GOOD)
			_add_log("派怪解鎖：而家可以撳 1–6 派怪", GameData.COL_GOOD)
			sfx.play("income")
		if not overtime_notified and str(sim.state.status) == "running" and sim.is_overtime():
			overtime_notified = true
			selected_build = ""
			var ot_end: String = _fmt_time(sim.match_end_time())
			_toast("正規時間到！進入加時至 %s：所有操作停止" % ot_end, GameData.COL_WARN)
			_add_log("正規時間到！進入加時（%s 完場），派怪／起塔／升級／拆除全部停止" % ot_end, GameData.COL_WARN)
			sfx.play("error")
	# 局內性能內檢：對戰中先寫 CSV（每 frame 一行）；離開對戰自動收檔。
	var perf_proc: int = Time.get_ticks_usec() - perf_t0
	var perf_battle: bool = screen == SCREEN_BATTLE and sim != null
	_perf_sync(perf_battle)
	if perf_battle:
		_perf_emit_row(perf_proc, perf_dt_ms)
	_perf_after_frame(perf_proc, perf_dt_ms)
	# 局外 idle 唔持續重畫：只喺對戰、toast／動畫未完，或者畫面狀態剛變時先 queue_redraw
	var cur_key: String = _idle_scene_key()
	var busy: bool = screen == SCREEN_BATTLE or toast_timer > 0.0 or shop_message_timer > 0.0 or _meta_anim_t < 1.0 or cur_key != _idle_key
	_idle_key = cur_key
	var redraw_now: bool = busy or _idle_was_busy
	_idle_was_busy = busy
	if redraw_now:
		queue_redraw()


# ---------------------------------------------------------------------------
# 輸入
# ---------------------------------------------------------------------------
func _gui_input(event: InputEvent) -> void:
	queue_redraw()
	if event is InputEventMouseMotion:
		hover_pos = event.position
		hover_cell = _cell_at(hover_pos)
		if _drag_active:
			var dx: float = event.position.x - _drag_start_pos.x
			if absf(dx) >= CAMERA_DRAG_THRESHOLD:
				_drag_moved = true
			if _drag_moved:
				camera_x = _clamp_camera(_drag_start_cam - dx)
				hover_cell = _cell_at(hover_pos)
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		hover_pos = event.position
		hover_cell = _cell_at(hover_pos)
		if not mb.pressed and _drag_active and mb.button_index == _drag_button:
			var was_moved: bool = _drag_moved
			var btn: int = _drag_button
			_drag_active = false
			_drag_button = 0
			_drag_moved = false
			if btn == MOUSE_BUTTON_RIGHT and not was_moved and screen == SCREEN_BATTLE and overlay == "":
				_on_right_click(hover_pos)
			return
		if not mb.pressed:
			return
		if screen == SCREEN_BATTLE and overlay == "" and sim != null and (mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE):
			_drag_active = true
			_drag_button = mb.button_index
			_drag_moved = false
			_drag_start_pos = hover_pos
			_drag_start_cam = camera_x
			return
		if screen == SCREEN_LEAGUE and overlay == "" and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var wstep: int = -2 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 2
			league_scroll = clampi(league_scroll + wstep, 0, 26)
			sfx.play("click")
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_on_click(hover_pos)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_on_right_click(hover_pos)


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ek := event as InputEventKey
	if not ek.pressed:
		return
	# 鍵盤操作唔經 _gui_input；idle redraw gate 下要自己叫一次重畫
	queue_redraw()
	var key: int = ek.keycode
	if key == 0:
		key = ek.physical_keycode
	_handle_key(key, ek.echo)


func _handle_key(key: int, _echo: bool = false) -> void:
	if key == KEY_M:
		_toggle_mute()
		return
	if key == KEY_F4:
		_perf_hud = not _perf_hud
		sfx.play("click")
		queue_redraw()
		return
	if star_confirm_card_id != "" or unlock_confirm_card_id != "":
		if key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
			_confirm_active_confirm()
		elif key == KEY_ESCAPE:
			_cancel_confirm()
		return
	if overlay != "":
		_handle_overlay_key(key)
		return
	match screen:
		SCREEN_MENU:
			_handle_menu_key(key)
		SCREEN_DECK:
			_handle_deck_key(key)
		SCREEN_BATTLE:
			_handle_battle_key(key)
		SCREEN_COLLECTION:
			_handle_collection_key(key)
		SCREEN_LEAGUE:
			_handle_league_key(key)


func _handle_overlay_key(key: int) -> void:
	match overlay:
		"help":
			if key == KEY_ESCAPE or key == KEY_H:
				_close_help()
		"pause":
			if key == KEY_ESCAPE or key == KEY_SPACE:
				sfx.play("click")
				overlay = ""
			elif key == KEY_H:
				_open_help(true)
		"result":
			if key == KEY_ENTER or key == KEY_KP_ENTER:
				sfx.play("click")
				if online_result_mode:
					_online_reconnect()
				else:
					_start_match()
			elif key == KEY_ESCAPE:
				sfx.play("click")
				_back_to_menu()
		"card_detail":
			if key == KEY_ESCAPE or key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
				_close_card_detail()
			elif key == KEY_U:
				if collection_selected != "":
					if meta.is_unlocked(collection_selected):
						_try_star_up(collection_selected)
					else:
						_click_card_star(collection_selected)
			elif key == KEY_LEFT or key == KEY_A or key == KEY_RIGHT or key == KEY_D:
				var ids: Array = _collection_filtered_ids()
				var idx: int = ids.find(collection_selected)
				if idx >= 0 and ids.size() > 1:
					var step: int = -1 if key == KEY_LEFT or key == KEY_A else 1
					idx = (idx + step + ids.size()) % ids.size()
					collection_selected = str(ids[idx])
					sfx.play("click")
		"collection_rules":
			if key == KEY_ESCAPE:
				_close_rules()
		"shard_lab":
			if key == KEY_ESCAPE:
				_close_shard_lab()
		"deck_preset_confirm":
			if key == KEY_ENTER or key == KEY_KP_ENTER:
				_apply_preset_confirm()
			elif key == KEY_ESCAPE:
				_cancel_preset_confirm()
		"forfeit_confirm":
			if key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
				_forfeit_leave(forfeit_confirm_action)
			elif key == KEY_ESCAPE:
				_cancel_forfeit_confirm()
		"season_settle":
			if key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE or key == KEY_ESCAPE:
				_close_season_settle()
		"gem_confirm":
			if key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
				_confirm_gem_purchase()
			elif key == KEY_ESCAPE:
				_cancel_gem_confirm()
		"talents":
			if key == KEY_ESCAPE or key == KEY_K:
				sfx.play("click")
				overlay = ""
		"shop":
			if key == KEY_ESCAPE or key == KEY_B:
				_close_shop()
			elif key == KEY_T:
				_shop_cycle_title()
			elif key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
				_shop_activate()
			elif key == KEY_UP or key == KEY_W:
				_shop_move(-3)
			elif key == KEY_DOWN or key == KEY_S:
				_shop_move(3)
			elif key == KEY_LEFT or key == KEY_A:
				_shop_move(-1)
			elif key == KEY_RIGHT or key == KEY_D:
				_shop_move(1)
		"missions":
			if key == KEY_ESCAPE or key == KEY_T:
				_close_missions()
			elif key == KEY_TAB:
				_missions_set_tab("weekly" if missions_tab == "daily" else "daily")
			elif key == KEY_Q or key == KEY_LEFT or key == KEY_A:
				_missions_set_tab("daily")
			elif key == KEY_E or key == KEY_RIGHT or key == KEY_D:
				_missions_set_tab("weekly")
			elif key == KEY_1 or key == KEY_KP_1:
				_missions_claim_slot(0)
			elif key == KEY_2 or key == KEY_KP_2:
				_missions_claim_slot(1)
			elif key == KEY_3 or key == KEY_KP_3:
				_missions_claim_slot(2)


func _handle_menu_key(key: int) -> void:
	if key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
		sfx.play("click")
		_open_deck()
	elif key == KEY_D:
		sfx.play("click")
		_open_deck()
	elif key == KEY_C:
		sfx.play("click")
		_open_collection()
	elif key == KEY_H:
		sfx.play("click")
		_open_help(false)
	elif key == KEY_L:
		sfx.play("click")
		_open_league()
	elif key == KEY_B:
		sfx.play("click")
		_open_shop()
	elif key == KEY_T:
		sfx.play("click")
		_open_missions()
	elif key == KEY_K:
		sfx.play("click")
		_open_talents()
	elif key == KEY_O:
		sfx.play("click")
		_start_online_connect(ONLINE_DEFAULT_HOST, ONLINE_DEFAULT_PORT)


func _handle_deck_key(key: int) -> void:
	if key == KEY_ENTER or key == KEY_KP_ENTER:
		_confirm_deck()
	elif key == KEY_ESCAPE:
		sfx.play("click")
		_back_to_menu()
	elif key == KEY_1 or key == KEY_KP_1:
		_load_preset(0)
	elif key == KEY_2 or key == KEY_KP_2:
		_load_preset(1)
	elif key == KEY_3 or key == KEY_KP_3:
		_load_preset(2)


func _handle_collection_key(key: int) -> void:
	if key == KEY_SPACE or key == KEY_ENTER or key == KEY_KP_ENTER:
		_open_chest()
	elif key == KEY_ESCAPE:
		sfx.play("click")
		_back_to_menu()


func _handle_battle_key(key: int) -> void:
	if sim == null:
		return
	for i in range(GameData.BUILD_KEYCODES.size()):
		if key == GameData.BUILD_KEYCODES[i]:
			if _can_act_human():
				var p = _human()
				if i < p.tower_cards.size():
					_select_build(str(p.tower_cards[i]))
			return
	for i in range(GameData.SUMMON_KEYCODES.size()):
		if key == GameData.SUMMON_KEYCODES[i] or key == (KEY_KP_1 + i):
			if _can_act_human():
				var p2 = _human()
				if i < p2.monster_cards.size():
					_summon(str(p2.monster_cards[i]))
			return
	if key == KEY_U:
		_upgrade_selected()
		return
	if key == KEY_X:
		_sell_selected()
		return
	if key == KEY_F3:
		show_heat = not show_heat
		sfx.play("click")
		return
	if key == KEY_G:
		show_grid = not show_grid
		sfx.play("click")
		return
	if key == KEY_H:
		sfx.play("click")
		_open_help(false)
		return
	if key == KEY_SPACE:
		if online_result_mode:
			_toast("連線對局唔可以暫停", GameData.COL_MUTED)
			return
		sfx.play("click")
		overlay = "pause"
		return
	if key == KEY_ESCAPE:
		if selected_build != "" or selected_tower_id >= 0 or selected_monster_id >= 0:
			selected_build = ""
			selected_tower_id = -1
			selected_monster_id = -1
			sfx.play("click")
		elif online_result_mode:
			_toast("連線對局唔可以暫停（H 睇說明）", GameData.COL_MUTED)
		else:
			sfx.play("click")
			overlay = "pause"
		return


func _cell_at(pos: Vector2) -> Vector3i:
	if pos.x < 0.0 or pos.x >= float(GameData.VIEW_W):
		return Vector3i(-1, -1, -1)
	if pos.y < float(GameData.LANE_Y) or pos.y >= float(GameData.LANE_Y + GameData.LANE_H):
		return Vector3i(-1, -1, -1)
	var wx: float = pos.x + camera_x - float(GameData.LANE_X)
	var col: int = int(floor(wx / float(GameData.TILE)))
	var row: int = int(floor((pos.y - float(GameData.LANE_Y)) / float(GameData.TILE)))
	if col < 0 or col >= GameData.COLS or row < 0 or row >= GameData.ROWS:
		return Vector3i(-1, -1, -1)
	return Vector3i(active_lane, col, row)


func _on_click(pos: Vector2) -> void:
	if star_confirm_card_id != "" or unlock_confirm_card_id != "":
		_click_confirm(pos)
		return
	if overlay != "":
		_click_overlay(pos)
		return
	match screen:
		SCREEN_MENU:
			_click_menu(pos)
		SCREEN_DECK:
			_click_deck(pos)
		SCREEN_BATTLE:
			_click_battle(pos)
		SCREEN_COLLECTION:
			_click_collection(pos)
		SCREEN_LEAGUE:
			_click_league(pos)


func _on_right_click(_pos: Vector2) -> void:
	if screen == SCREEN_BATTLE and overlay == "" and sim != null:
		if selected_build != "" or selected_tower_id >= 0 or selected_monster_id >= 0:
			selected_build = ""
			selected_tower_id = -1
			selected_monster_id = -1
			sfx.play("click")


func _click_overlay(pos: Vector2) -> void:
	match overlay:
		"help":
			if _help_close_rect().has_point(pos):
				_close_help()
		"pause":
			if _pause_resume_rect().has_point(pos):
				sfx.play("click")
				overlay = ""
			elif _pause_help_rect().has_point(pos):
				sfx.play("click")
				_open_help(true)
			elif _pause_restart_rect().has_point(pos):
				sfx.play("click")
				_open_forfeit_confirm("restart")
			elif _pause_menu_rect().has_point(pos):
				sfx.play("click")
				_open_forfeit_confirm("menu")
		"result":
			if _result_rematch_rect().has_point(pos):
				sfx.play("click")
				if online_result_mode:
					_online_reconnect()
				else:
					_start_match()
			elif _result_watch_rect().has_point(pos) and _result_watch_available():
				sfx.play("click")
				_watch_match()
			elif _result_menu_rect().has_point(pos):
				sfx.play("click")
				_back_to_menu()
		"card_detail":
			if _card_detail_close_rect().has_point(pos):
				_close_card_detail()
			elif _card_detail_gem_rect().has_point(pos):
				if collection_selected != "":
					_click_card_detail_gem(collection_selected)
			elif _card_detail_star_rect().has_point(pos):
				if collection_selected != "":
					_click_card_star(collection_selected)
			elif not _collection_detail_rect().has_point(pos):
				_close_card_detail()
		"collection_rules":
			if _rules_close_rect().has_point(pos) or _rules_done_rect().has_point(pos):
				_close_rules()
			elif not _rules_panel_rect().has_point(pos):
				_close_rules()
		"shard_lab":
			_click_shard_lab(pos)
		"deck_preset_confirm":
			if _deck_preset_confirm_ok_rect().has_point(pos):
				_apply_preset_confirm()
			elif _deck_preset_confirm_cancel_rect().has_point(pos) or not _deck_preset_confirm_panel_rect().has_point(pos):
				_cancel_preset_confirm()
		"forfeit_confirm":
			if _forfeit_confirm_ok_rect().has_point(pos):
				_forfeit_leave(forfeit_confirm_action)
			elif _forfeit_confirm_cancel_rect().has_point(pos) or not _forfeit_confirm_panel_rect().has_point(pos):
				_cancel_forfeit_confirm()
		"season_settle":
			if _season_settle_btn_rect().has_point(pos):
				_close_season_settle()
		"gem_confirm":
			if _gem_confirm_ok_rect().has_point(pos):
				if _gem_confirm_affordable():
					_confirm_gem_purchase()
				else:
					sfx.play("error")
					_gem_confirm_unaffordable_toast()
			elif _gem_confirm_cancel_rect().has_point(pos) or not _gem_confirm_panel_rect().has_point(pos):
				_cancel_gem_confirm()
		"shop":
			_click_shop(pos)
		"missions":
			_click_missions(pos)
		"talents":
			_click_talents(pos)


func _click_menu(pos: Vector2) -> void:
	if _menu_online_rect().has_point(pos):
		sfx.play("click")
		_start_online_connect(ONLINE_DEFAULT_HOST, ONLINE_DEFAULT_PORT)
	elif _menu_play_rect().has_point(pos) or _menu_deck_rect().has_point(pos):
		sfx.play("click")
		_open_deck()
	elif _menu_collection_rect().has_point(pos) or _menu_collection_card_rect().has_point(pos):
		sfx.play("click")
		_open_collection()
	elif _menu_league_rect().has_point(pos) or _menu_league_chip_rect().has_point(pos):
		sfx.play("click")
		_open_league()
	elif _menu_shop_rect().has_point(pos) or _menu_title_chip_rect().has_point(pos):
		sfx.play("click")
		_open_shop()
	elif _menu_missions_rect().has_point(pos) or _menu_task_strip_rect().has_point(pos):
		sfx.play("click")
		_open_missions()
	elif _menu_help_rect().has_point(pos):
		sfx.play("click")
		_open_help(false)
	elif _talent_menu_rect().has_point(pos):
		sfx.play("click")
		_open_talents()
	elif _menu_mute_rect().has_point(pos):
		_toggle_mute()


func _click_deck(pos: Vector2) -> void:
	if _deck_back_rect().has_point(pos):
		sfx.play("click")
		screen = SCREEN_MENU
		return
	if _deck_confirm_rect().has_point(pos):
		_confirm_deck()
		return
	for i in range(GameData.TOWER_ORDER.size()):
		if _deck_tower_rect(i).has_point(pos):
			_toggle_deck_card("tower", str(GameData.TOWER_ORDER[i]))
			return
	for i in range(GameData.MONSTER_ORDER.size()):
		if _deck_monster_rect(i).has_point(pos):
			_toggle_deck_card("monster", str(GameData.MONSTER_ORDER[i]))
			return
	for i in range(GameData.DECK_SIZE):
		if _deck_chosen_tower_rect(i).has_point(pos):
			if i < deck_towers.size():
				deck_towers.remove_at(i)
				sfx.play("click")
			return
		if _deck_chosen_monster_rect(i).has_point(pos):
			if i < deck_monsters.size():
				deck_monsters.remove_at(i)
				sfx.play("click")
			return
	for i in range(3):
		if _deck_preset_slot_rect(i).has_point(pos):
			var state: String = str(_preset_slot_state(i)["state"])
			if state == "empty":
				if _deck_preset_save_rect(i).has_point(pos):
					_save_preset_to(i)
					return
			else:
				if _deck_preset_load_rect(i).has_point(pos):
					_load_preset(i)
					return
				if _deck_preset_overwrite_rect(i).has_point(pos):
					_request_overwrite(i)
					return
				if _deck_preset_clear_rect(i).has_point(pos):
					_request_clear(i)
					return
			return


func _click_quick_filter(kind: String) -> void:
	if collection_filter == kind:
		collection_filter = "all"
		sfx.play("click")
		return
	var counts: Dictionary = _collection_counts()
	var cnt: int = int(counts["unlockable"]) if kind == UNLOCKABLE_FILTER else int(counts["ready"])
	if cnt <= 0:
		return
	collection_filter = kind
	sfx.play("click")


func _click_collection(pos: Vector2) -> void:
	if star_confirm_card_id != "" or unlock_confirm_card_id != "":
		_click_confirm(pos)
		return
	if overlay == "collection_rules":
		if _rules_close_rect().has_point(pos) or _rules_done_rect().has_point(pos):
			_close_rules()
		elif not _rules_panel_rect().has_point(pos):
			_close_rules()
		return
	if overlay == "shard_lab":
		_click_shard_lab(pos)
		return
	if overlay == "card_detail":
		if _card_detail_close_rect().has_point(pos):
			_close_card_detail()
		elif _card_detail_gem_rect().has_point(pos):
			if collection_selected != "":
				_click_card_detail_gem(collection_selected)
		elif _card_detail_star_rect().has_point(pos):
			if collection_selected != "":
				_click_card_star(collection_selected)
		elif not _collection_detail_rect().has_point(pos):
			_close_card_detail()
		return
	if _collection_back_rect().has_point(pos):
		sfx.play("click")
		_back_to_menu()
		return
	if _collection_open_rect().has_point(pos):
		_open_chest()
		return
	for k in range(COLLECTION_FILTERS.size()):
		if _collection_filter_rect(k).has_point(pos):
			collection_filter = str(COLLECTION_FILTERS[k][0])
			sfx.play("click")
			return
	if _collection_unlockable_rect().has_point(pos):
		_click_quick_filter(UNLOCKABLE_FILTER)
		return
	if _collection_ready_rect().has_point(pos):
		_click_quick_filter(READY_FILTER)
		return
	if collection_reveal.is_empty():
		if _collection_shard_lab_rect().has_point(pos):
			_open_shard_lab()
			return
		if _collection_rules_rect().has_point(pos):
			_open_rules()
			return
	else:
		if _collection_reveal_clear_rect().has_point(pos):
			collection_reveal = []
			sfx.play("click")
			return
		for j in range(mini(3, collection_reveal.size())):
			if _collection_reveal_tile_rect(j).has_point(pos):
				var item: Dictionary = collection_reveal[j]
				if str(item.get("card_id", "")) != "":
					_open_card_detail(str(item["card_id"]))
				return
	var ids: Array = _collection_filtered_ids()
	if ids.is_empty():
		if _collection_empty_cta_rect().has_point(pos):
			collection_filter = "all"
			sfx.play("click")
		return
	for i in range(ids.size()):
		if _collection_star_rect(i).has_point(pos):
			_click_card_star(str(ids[i]))
			return
		if _collection_card_rect(i).has_point(pos):
			_open_card_detail(str(ids[i]))
			return


func _open_chest() -> void:
	if meta.chests() <= 0:
		_toast("冇寶箱喇！去打返場就有", GameData.COL_WARN)
		sfx.play("error")
		return
	var reveals: Array = meta.open_chest(chest_rng)
	if reveals.is_empty():
		_toast("開箱失敗", GameData.COL_BAD)
		sfx.play("error")
		return
	collection_filter = "all"
	star_confirm_card_id = ""
	unlock_confirm_card_id = ""
	collection_reveal = reveals
	sfx.play("chest")
	_toast("開咗 1 個寶箱：+%d 碎片、+%d 銀幣" % [reveals.size(), GameData.SILVER_OPEN_CHEST], GameData.COL_GOLD)


func _open_card_detail(card_id: String) -> void:
	if not GameData.TOWERS.has(card_id) and not GameData.MONSTERS.has(card_id):
		return
	collection_selected = card_id
	overlay = "card_detail"
	sfx.play("click")


func _close_card_detail() -> void:
	sfx.play("click")
	overlay = ""
	collection_selected = ""


func _try_star_up(card_id: String) -> void:
	if _card_kind(card_id) == "":
		return
	if not meta.is_unlocked(card_id):
		_toast("「%s」未解鎖，解鎖後先可以升星" % _card_name(card_id), GameData.COL_WARN)
		sfx.play("error")
		return
	if meta.get_stars(card_id) >= GameData.MAX_STARS:
		var skt: String = GameData.card_shard_kind(card_id)
		_toast("已經滿星（5★）；重複碎片會轉做%s" % _shard_tier_label(skt, GameData.card_tier(card_id)), GameData.COL_MUTED)
		sfx.play("error")
		return
	var chk: Dictionary = meta.can_star_up(card_id)
	if bool(chk.get("ok", false)):
		star_confirm_card_id = card_id
		unlock_confirm_card_id = ""
		sfx.play("click")
		return
	if str(chk.get("reason", "")) == "silver":
		_toast("仲差 %d 銀幣（去聯賽／開箱賺銀幣）" % int(chk.get("short", 0)), GameData.COL_WARN)
		sfx.play("error")
		return
	var stars: int = meta.get_stars(card_id)
	var cost: int = GameData.star_shard_cost(card_id, stars + 1)
	var tier_id: String = GameData.card_tier(card_id)
	var pay: Dictionary = meta.split_payment(card_id, cost)
	var skt2: String = GameData.card_shard_kind(card_id)
	_toast("碎片不足：仲差 %d（%s碎片得 %d）" % [int(pay["short"]), _shard_tier_label(skt2, tier_id), meta.get_universal(skt2, tier_id)], GameData.COL_WARN)
	sfx.play("error")


func _click_battle(pos: Vector2) -> void:
	if sim == null:
		return
	if tutorial_active:
		if _tutorial_next_rect().has_point(pos):
			_tutorial_advance()
			return
		if _tutorial_skip_rect().has_point(pos):
			sfx.play("click")
			_tutorial_finish()
			return
	for i in range(4):
		if _faction_rect(i).has_point(pos):
			_set_active_lane(i)
			return
	var p = _human()
	if p != null and p.alive and str(sim.state.status) == "running":
		for i in range(p.tower_cards.size()):
			if _tower_card_rect(i).has_point(pos):
				_select_build(str(p.tower_cards[i]))
				return
		for i in range(p.monster_cards.size()):
			if _monster_plus_rect(i).has_point(pos):
				_upgrade_monster(str(p.monster_cards[i]))
				return
			if _monster_card_rect(i).has_point(pos):
				_summon(str(p.monster_cards[i]))
				return
	for act in _tower_action_buttons():
		if Vector2(act["center"]).distance_to(pos) <= float(act["radius"]) + 4.0:
			if str(act["kind"]) == "upgrade":
				_upgrade_selected()
			else:
				_sell_selected()
			return
	if _help_btn_rect().has_point(pos):
		sfx.play("click")
		_open_help(false)
		return
	if _mute_btn_rect().has_point(pos):
		_toggle_mute()
		return
	if _restart_btn_rect().has_point(pos):
		sfx.play("click")
		_open_forfeit_confirm("restart")
		return
	var mr: Rect2 = _minimap_rect()
	for i in range(4):
		var cr: Rect2 = battle_view.minimap_cell_rect(mr, i)
		if cr.has_point(pos):
			var fx: float = clampf((pos.x - cr.position.x) / maxf(1.0, cr.size.x), 0.0, 1.0)
			_set_active_lane(i, true)
			camera_x = _clamp_camera(fx * float(GameData.LANE_W) - float(GameData.VIEW_W) * 0.5)
			hover_cell = _cell_at(hover_pos)
			return
	if selected_build == "":
		var hit = _monster_at(pos)
		if hit != null:
			if selected_monster_id == int(hit.id):
				selected_monster_id = -1
			else:
				selected_monster_id = int(hit.id)
				selected_tower_id = -1
			sfx.play("click")
			return
	var cell: Vector3i = _cell_at(pos)
	if cell.x >= 0:
		var col: int = cell.y
		var row: int = cell.z
		if selected_build != "":
			if active_lane == my_lane:
				var existing = _tower_at(active_lane, col, row)
				if existing != null:
					_select_tower(int(existing.id))
					return
				_human_action({"kind": "build", "tower_type": selected_build, "col": col, "row": row})
				return
			_toast("要返自己賽道先可以起塔", GameData.COL_WARN)
			sfx.play("error")
			return
		var tw = _tower_at(active_lane, col, row)
		if tw != null:
			_select_tower(int(tw.id))
		else:
			selected_tower_id = -1
			selected_monster_id = -1


# ---------------------------------------------------------------------------
# Layout 矩形
# ---------------------------------------------------------------------------
func _lane_rect() -> Rect2:
	return Rect2(0.0, float(GameData.LANE_Y), float(GameData.VIEW_W), float(GameData.VIEW_H))


func _menu_play_rect() -> Rect2:
	return Rect2(392, 324, 440, 88)


func _menu_deck_rect() -> Rect2:
	return Rect2(392, 436, 220, 52)


func _menu_online_rect() -> Rect2:
	return Rect2(628, 436, 236, 52)


func _menu_collection_rect() -> Rect2:
	return Rect2(56, 168, 240, 68)


func _menu_league_rect() -> Rect2:
	return Rect2(56, 244, 240, 68)


func _menu_missions_rect() -> Rect2:
	return Rect2(56, 320, 240, 68)


func _menu_shop_rect() -> Rect2:
	return Rect2(56, 396, 240, 68)


func _menu_help_rect() -> Rect2:
	return Rect2(56, 472, 240, 68)


func _menu_mute_rect() -> Rect2:
	return Rect2(56, 576, 240, 48)


func _menu_title_chip_rect() -> Rect2:
	return Rect2(872, 20, 148, 48)


func _menu_silver_chip_rect() -> Rect2:
	return Rect2(1172, 20, 122, 48)


func _menu_gem_chip_rect() -> Rect2:
	return Rect2(1302, 20, 114, 48)


func _menu_league_chip_rect() -> Rect2:
	return Rect2(1424, 20, 124, 48)


func _menu_task_strip_rect() -> Rect2:
	return Rect2(392, 596, 620, 116)


func _menu_task_btn_rect() -> Rect2:
	return Rect2(852, 638, 140, 40)


func _menu_collection_card_rect() -> Rect2:
	return Rect2(1040, 560, 504, 156)


func _menu_collection_btn_rect() -> Rect2:
	return Rect2(1384, 660, 140, 40)


func _menu_badges() -> Dictionary:
	var m: int = int(meta.claimable_missions()) if meta != null else 0
	var c: int = int(meta.chests()) if meta != null else 0
	var t: int = int(meta.talent_available()) if meta != null else 0
	return {"missions": maxi(0, m), "chests": maxi(0, c), "talent": maxi(0, t)}


func _menu_hint() -> String:
	return "Enter 開始對戰　·　D 牌組　·　O 連線　·　C 收藏　·　L 聯賽　·　T 任務　·　B 商店　·　K 天賦　·　H 幫助"


func _deck_tower_rect(i: int) -> Rect2:
	return Rect2(24.0 + float(i % 4) * 108.0, 152.0 + float(i / 4) * 122.0, 100.0, 116.0)


func _deck_monster_rect(i: int) -> Rect2:
	return Rect2(792.0 + float(i % 5) * 150.0, 148.0 + float(i / 5) * 140.0, 140.0, 132.0)


func _deck_chosen_tower_rect(i: int) -> Rect2:
	return Rect2(472.0, 196.0 + float(i) * 30.0, 252.0, 27.0)


func _deck_chosen_monster_rect(i: int) -> Rect2:
	return Rect2(472.0, 402.0 + float(i) * 30.0, 252.0, 27.0)


func _deck_confirm_rect() -> Rect2:
	return Rect2(690, 722, 230, 48)


func _deck_back_rect() -> Rect2:
	return Rect2(540, 722, 130, 48)


func _faction_rect(i: int) -> Rect2:
	return Rect2(6.0 + float(i) * 132.0, 5.0, 126.0, 34.0)


func _tower_card_rect(i: int) -> Rect2:
	return Rect2(788.0 + float(i) * 59.0, 766.0, 55.0, 128.0)


func _monster_card_rect(i: int) -> Rect2:
	return Rect2(1146.0 + float(i) * 75.0, 766.0, 72.0, 128.0)


func _monster_plus_rect(i: int) -> Rect2:
	var r: Rect2 = _monster_card_rect(i)
	return Rect2(r.position.x + 46.0, r.position.y + 105.0, 22.0, 21.0)


func _tower_action_buttons() -> Array:
	# 選中自己座塔時，塔左右各彈一個圓形選項：左＝升級、右＝拆除（賣塔）。
	var out: Array = []
	if sim == null or selected_tower_id < 0:
		return out
	var tw = _selected_tower()
	if tw == null or tw.lane != active_lane:
		return out
	var human = _human()
	if human == null or tw.owner != _human_id():
		return out
	var def: Dictionary = GameData.TOWERS.get(tw.type, {})
	if def.is_empty():
		return out
	var center: Vector2 = battle_view.cell_px(tw.col, tw.row) - Vector2(camera_x, 0.0)
	if center.x < -40.0 or center.x > float(GameData.VIEW_W) + 40.0:
		return out
	var cy: float = clampf(center.y, float(GameData.LANE_Y) + 26.0, float(GameData.LANE_Y + GameData.LANE_H) - 62.0)
	var up_center := Vector2(clampf(center.x - TOWER_ACTION_OFFSET, TOWER_ACTION_RADIUS + 6.0, float(GameData.VIEW_W) - TOWER_ACTION_RADIUS - 6.0), cy)
	var sell_center := Vector2(clampf(center.x + TOWER_ACTION_OFFSET, TOWER_ACTION_RADIUS + 6.0, float(GameData.VIEW_W) - TOWER_ACTION_RADIUS - 6.0), cy)
	var in_overtime: bool = sim.is_overtime()
	# 升級
	var up_title: String = "升級"
	var up_sub: String = ""
	var up_enabled: bool = false
	if tw.level >= GameData.player_max_level(human, "tower", tw.type):
		up_title = "滿級"
		up_sub = "Lv.%d" % int(tw.level)
	elif not human.alive:
		up_sub = "已淘汰"
	elif in_overtime:
		up_sub = "加時停用"
	else:
		var uc: int = GameData.tower_upgrade_cost(def, tw.level + 1)
		up_enabled = human.gold >= uc
		up_sub = "%d 資" % uc if up_enabled else "%d 資（唔夠）" % uc
	out.append({
		"kind": "upgrade", "center": up_center, "radius": TOWER_ACTION_RADIUS,
		"enabled": up_enabled, "title": up_title, "sub": up_sub,
		"color": Color("#3fbf7f"), "icon": "up",
	})
	# 拆除（賣塔：只限未升級塔，退一半資）
	var sell_title: String = "拆除"
	var sell_sub: String = ""
	var sell_enabled: bool = false
	if tw.level > 1:
		sell_sub = "已升級"
	elif not human.alive:
		sell_sub = "已淘汰"
	elif in_overtime:
		sell_sub = "加時停用"
	else:
		var refund: int = int(floor(float(def.get("cost", 0)) * GameData.SELL_REFUND))
		sell_sub = "+%d 資" % refund
		sell_enabled = true
	out.append({
		"kind": "sell", "center": sell_center, "radius": TOWER_ACTION_RADIUS,
		"enabled": sell_enabled, "title": sell_title, "sub": sell_sub,
		"color": Color("#ff7d87"), "icon": "x",
	})
	return out


func _help_btn_rect() -> Rect2:
	return Rect2(596, 856, 52, 26)


func _mute_btn_rect() -> Rect2:
	return Rect2(654, 856, 52, 26)


func _restart_btn_rect() -> Rect2:
	return Rect2(712, 856, 52, 26)


func _minimap_rect() -> Rect2:
	return Rect2(338, 796, 230, 90)


func _tutorial_banner_rect() -> Rect2:
	return Rect2(488, 52, 624, 70)


func _tutorial_next_rect() -> Rect2:
	return Rect2(916, 71, 92, 32)


func _tutorial_skip_rect() -> Rect2:
	return Rect2(1014, 71, 86, 32)


func _help_close_rect() -> Rect2:
	return Rect2(700, 806, 200, 42)


func _pause_resume_rect() -> Rect2:
	return Rect2(660, 330, 280, 50)


func _pause_help_rect() -> Rect2:
	return Rect2(660, 392, 280, 50)


func _pause_restart_rect() -> Rect2:
	return Rect2(660, 454, 280, 50)


func _pause_menu_rect() -> Rect2:
	return Rect2(660, 516, 280, 50)


func _result_rematch_rect() -> Rect2:
	return Rect2(530, 600, 170, 48)


func _result_watch_rect() -> Rect2:
	return Rect2(715, 600, 170, 48)


func _result_menu_rect() -> Rect2:
	return Rect2(900, 600, 170, 48)


# 天賦（docs/design/talent/design-pack.md v2 §5.1）
func _talent_menu_rect() -> Rect2:
	return Rect2(1028, 20, 136, 48)


func _talent_panel_rect() -> Rect2:
	return Rect2(320, 110, 960, 680)


func _talent_close_rect() -> Rect2:
	return Rect2(1228, 128, 32, 32)


func _talent_reset_rect() -> Rect2:
	return Rect2(348, 730, 200, 34)


func _talent_col_x(i: int) -> float:
	return 348.0 + float(i) * 306.0


func _talent_small_rect(i: int, k: int) -> Rect2:
	return Rect2(_talent_col_x(i), 252.0 + float(k) * 44.0, 288.0, 40.0)


func _talent_strong_rect(i: int, k: int) -> Rect2:
	return Rect2(_talent_col_x(i), 362.0 + float(k) * 48.0, 288.0, 44.0)


func _talent_core_rect(i: int, j: int) -> Rect2:
	return Rect2(_talent_col_x(i), 478.0 + float(j) * 52.0, 288.0, 48.0)


func _talent_mastery_rect(i: int) -> Rect2:
	return Rect2(_talent_col_x(i), 650.0, 288.0, 56.0)


func _collection_open_rect() -> Rect2:
	return Rect2(1196, 12, 212, 48)


func _collection_back_rect() -> Rect2:
	return Rect2(1416, 16, 116, 40)


func _collection_chest_chip_rect() -> Rect2:
	return Rect2(1028, 16, 160, 40)


func _collection_silver_chip_rect() -> Rect2:
	return Rect2(240, 16, 108, 36)


func _collection_gem_chip_rect() -> Rect2:
	return Rect2(356, 16, 108, 36)


func _collection_filter_rect(k: int) -> Rect2:
	return Rect2(112.0 + float(k) * 80.0, 82.0, 72.0, 34.0)


func _collection_unlockable_rect() -> Rect2:
	return Rect2(1180, 82, 168, 34)


func _collection_ready_rect() -> Rect2:
	return Rect2(1356, 82, 176, 34)


func _collection_rules_rect() -> Rect2:
	return Rect2(1404, 824, 112, 36)


func _collection_shard_lab_rect() -> Rect2:
	return Rect2(1280, 824, 112, 36)


func _shard_lab_panel_rect() -> Rect2:
	return Rect2(340, 76, 920, 748)


func _shard_lab_close_rect() -> Rect2:
	return Rect2(1206, 88, 32, 32)


func _shard_lab_done_rect() -> Rect2:
	return Rect2(720, 770, 160, 38)


func _shard_lab_col_x(kind_idx: int) -> float:
	return 368.0 + float(kind_idx) * 444.0


func _shard_lab_row_rect(kind_idx: int, tier_idx: int) -> Rect2:
	return Rect2(_shard_lab_col_x(kind_idx), 194.0 + float(tier_idx) * 52.0, 420.0, 46.0)


func _shard_lab_upgrade_rect(kind_idx: int, tier_idx: int) -> Rect2:
	var r: Rect2 = _shard_lab_row_rect(kind_idx, tier_idx)
	return Rect2(r.position.x + 246.0, r.position.y + 7.0, 80.0, 32.0)


func _shard_lab_upgrade_all_rect(kind_idx: int, tier_idx: int) -> Rect2:
	var r: Rect2 = _shard_lab_row_rect(kind_idx, tier_idx)
	return Rect2(r.position.x + 332.0, r.position.y + 7.0, 78.0, 32.0)


func _shard_lab_skin_rect(tier_idx: int) -> Rect2:
	return Rect2(368.0, 488.0 + float(tier_idx) * 56.0, 420.0, 48.0)


func _shard_lab_skin_btn_rect(tier_idx: int) -> Rect2:
	var r: Rect2 = _shard_lab_skin_rect(tier_idx)
	return Rect2(r.position.x + 286.0, r.position.y + 8.0, 122.0, 32.0)


func _collection_reveal_tile_rect(j: int) -> Rect2:
	return Rect2(100.0 + 475.0 * float(j), 820.0, 465.0, 54.0)


func _collection_reveal_clear_rect() -> Rect2:
	return Rect2(1452, 796, 64, 24)


func _collection_empty_panel_rect() -> Rect2:
	return Rect2(520, 378, 560, 164)


func _collection_empty_cta_rect() -> Rect2:
	return Rect2(700, 476, 200, 40)


func _collection_dock_rect() -> Rect2:
	return Rect2(68, 788, 1464, 96)


func _collection_filtered_ids() -> Array:
	var out: Array = []
	match collection_filter:
		"tower":
			for tid in GameData.TOWER_ORDER:
				out.append(str(tid))
		"all":
			out = GameData.ALL_CARD_IDS.duplicate()
		"unlockable":
			for cid in GameData.ALL_CARD_IDS:
				if bool(meta.can_unlock(str(cid)).get("ok", false)):
					out.append(str(cid))
		"ready":
			for cid in GameData.ALL_CARD_IDS:
				if bool(meta.can_star_up(str(cid)).get("ok", false)):
					out.append(str(cid))
		_:
			for mid in GameData.MONSTER_ORDER:
				if GameData.monster_tier(str(mid)) == collection_filter:
					out.append(str(mid))
	return out


func _collection_cols(n: int) -> int:
	if n > 16:
		return 8
	if n > 8:
		return 6
	return maxi(1, n)


func _collection_grid_metrics(n: int) -> Dictionary:
	var cols: int = _collection_cols(n)
	var rows_n: int = int(ceil(float(maxi(1, n)) / float(cols)))
	var total_h: float = float(rows_n) * 150.0 + float(rows_n - 1) * 8.0
	var reserved: float = 96.0 if n <= 4 and n > 0 else 0.0
	var avail: float = 624.0 - reserved
	var y0: float = 148.0 + maxf(0.0, (avail - total_h) * 0.5)
	return {"cols": cols, "y0": y0, "total_h": total_h}


func _collection_card_rect(i: int) -> Rect2:
	var n: int = _collection_filtered_ids().size()
	var m: Dictionary = _collection_grid_metrics(n)
	var cols: int = int(m["cols"])
	var y0: float = float(m["y0"])
	var row: int = i / cols
	var col: int = i % cols
	var row_count: int = mini(cols, n - row * cols)
	var total_w: float = float(row_count) * 176.0 + float(row_count - 1) * 8.0
	var row_x0: float = (float(GameData.CANVAS_W) - total_w) * 0.5
	return Rect2(row_x0 + float(col) * 184.0, y0 + float(row) * 158.0, 176.0, 150.0)


func _collection_star_rect(i: int) -> Rect2:
	var r: Rect2 = _collection_card_rect(i)
	return Rect2(r.position.x + 10.0, r.position.y + 112.0, 156.0, 30.0)


func _collection_summary_rect(n: int) -> Rect2:
	var m: Dictionary = _collection_grid_metrics(n)
	return Rect2(520.0, float(m["y0"]) + float(m["total_h"]) + 24.0, 560.0, 72.0)


func _collection_detail_rect() -> Rect2:
	return Rect2(568, 140, 464, 620)


func _card_detail_close_rect() -> Rect2:
	return Rect2(990, 148, 32, 32)


func _card_detail_star_rect() -> Rect2:
	return Rect2(588, 706, 424, 32)


func _card_detail_unlock_rect() -> Rect2:
	return Rect2(588, 706, 424, 32)


func _card_detail_gem_rect() -> Rect2:
	return Rect2(872, 652, 140, 24)


func _rules_panel_rect() -> Rect2:
	return Rect2(460, 100, 680, 700)


func _rules_close_rect() -> Rect2:
	return Rect2(1092, 112, 32, 32)


func _rules_done_rect() -> Rect2:
	return Rect2(730, 742, 140, 40)


func _confirm_panel_rect() -> Rect2:
	return Rect2(540, 228, 520, 480)


func _confirm_close_rect() -> Rect2:
	return Rect2(1012, 242, 32, 32)


func _confirm_ok_rect() -> Rect2:
	return Rect2(808, 634, 228, 44)


func _confirm_cancel_rect() -> Rect2:
	return Rect2(564, 634, 228, 44)


func _gem_confirm_panel_rect() -> Rect2:
	return Rect2(540, 228, 520, 444)


func _gem_confirm_ok_rect() -> Rect2:
	return Rect2(808, 606, 228, 44)


func _gem_confirm_cancel_rect() -> Rect2:
	return Rect2(564, 606, 228, 44)


func _forfeit_confirm_panel_rect() -> Rect2:
	return Rect2(540, 288, 520, 300)


func _forfeit_confirm_cancel_rect() -> Rect2:
	return Rect2(568, 510, 220, 44)


func _forfeit_confirm_ok_rect() -> Rect2:
	return Rect2(812, 510, 220, 44)


func _season_settle_panel_rect() -> Rect2:
	return Rect2(540, 180, 520, 540)


func _season_settle_btn_rect() -> Rect2:
	return Rect2(564, 630, 472, 46)


func _league_back_rect() -> Rect2:
	return Rect2(1416, 16, 116, 40)


func _league_play_rect() -> Rect2:
	return Rect2(1196, 12, 212, 48)


func _league_row_rect(j: int) -> Rect2:
	return Rect2(544.0, 144.0 + float(j) * 38.0, 972.0, 34.0)


func _league_scroll_track_rect() -> Rect2:
	return Rect2(1524, 144, 4, 566)


func _shop_panel_rect() -> Rect2:
	return Rect2(320, 110, 960, 680)


func _shop_close_rect() -> Rect2:
	return Rect2(1228, 128, 32, 32)


func _shop_cell_rect(index: int) -> Rect2:
	var col: int = index % 3
	var row: int = index / 3
	return Rect2(348.0 + float(col) * 304.0, 186.0 + float(row) * 158.0, 284.0, 140.0)


func _shop_buy_rect(index: int) -> Rect2:
	var r: Rect2 = _shop_cell_rect(index)
	return Rect2(r.position.x + 16.0, r.position.y + 96.0, 252.0, 32.0)


func _shop_title_cycle_rect() -> Rect2:
	return Rect2(1080, 688, 156, 32)


func _missions_panel_rect() -> Rect2:
	return Rect2(320, 110, 960, 680)


func _missions_close_rect() -> Rect2:
	return Rect2(1228, 128, 32, 32)


func _missions_tab_rect(period: String) -> Rect2:
	if period == "weekly":
		return Rect2(520, 180, 160, 40)
	return Rect2(348, 180, 160, 40)


func _missions_row_rect(i: int) -> Rect2:
	return Rect2(348.0, 232.0 + float(i) * 136.0, 904.0, 120.0)


func _missions_claim_rect(i: int) -> Rect2:
	var r: Rect2 = _missions_row_rect(i)
	return Rect2(r.position.x + 760.0, r.position.y + 66.0, 124.0, 38.0)


func _deck_preset_dock_rect() -> Rect2:
	return Rect2(24, 782, 1508, 102)


func _deck_preset_slot_rect(i: int) -> Rect2:
	return Rect2(192.0 + 450.0 * float(i), 792.0, 440.0, 80.0)


func _deck_preset_save_rect(i: int) -> Rect2:
	var s: Rect2 = _deck_preset_slot_rect(i)
	return Rect2(s.position.x + 10.0, s.position.y + 48.0, 140.0, 26.0)


func _deck_preset_load_rect(i: int) -> Rect2:
	var s: Rect2 = _deck_preset_slot_rect(i)
	return Rect2(s.position.x + 10.0, s.position.y + 48.0, 84.0, 26.0)


func _deck_preset_overwrite_rect(i: int) -> Rect2:
	var s: Rect2 = _deck_preset_slot_rect(i)
	return Rect2(s.position.x + 102.0, s.position.y + 48.0, 76.0, 26.0)


func _deck_preset_clear_rect(i: int) -> Rect2:
	var s: Rect2 = _deck_preset_slot_rect(i)
	return Rect2(s.position.x + 186.0, s.position.y + 48.0, 64.0, 26.0)


func _deck_preset_confirm_panel_rect() -> Rect2:
	return Rect2(540, 312, 520, 276)


func _deck_preset_confirm_cancel_rect() -> Rect2:
	return Rect2(640, 508, 140, 44)


func _deck_preset_confirm_ok_rect() -> Rect2:
	return Rect2(800, 508, 160, 44)


# ---------------------------------------------------------------------------
# _draw
# ---------------------------------------------------------------------------
func _draw() -> void:
	var perf_draw_t0: int = Time.get_ticks_usec()
	draw_rect(Rect2(0, 0, float(GameData.CANVAS_W), float(GameData.CANVAS_H)), GameData.COL_BG)
	_draw_motes()
	match screen:
		SCREEN_MENU:
			_draw_menu()
		SCREEN_DECK:
			_draw_deck()
		SCREEN_BATTLE:
			_draw_battle()
		SCREEN_COLLECTION:
			_draw_collection()
		SCREEN_LEAGUE:
			_draw_league()
	if overlay == "help":
		_draw_help_overlay()
	elif overlay == "pause":
		_draw_pause_overlay()
	elif overlay == "result":
		_draw_result_overlay()
	elif overlay == "card_detail":
		_draw_card_detail()
	elif overlay == "collection_rules":
		_draw_collection_rules()
	elif overlay == "shard_lab":
		_draw_shard_lab()
	elif overlay == "deck_preset_confirm":
		_draw_deck_preset_confirm()
	elif overlay == "season_settle":
		_draw_season_settle()
	elif overlay == "shop":
		_draw_shop()
	elif overlay == "gem_confirm":
		if gem_confirm_return == "shop":
			_draw_shop()
		elif gem_confirm_return == "card_detail":
			_draw_card_detail()
		_draw_gem_confirm()
	elif overlay == "missions":
		_draw_missions()
	elif overlay == "talents":
		_draw_talents()
	elif overlay == "forfeit_confirm":
		if forfeit_return_overlay == "pause":
			_draw_pause_overlay()
		_draw_forfeit_confirm()
	if star_confirm_card_id != "":
		_draw_star_confirm()
	elif unlock_confirm_card_id != "":
		_draw_unlock_confirm()
	_draw_toast()
	if _perf_hud:
		_draw_perf_hud()
	_perf_draw_usec = Time.get_ticks_usec() - perf_draw_t0


func _draw_perf_hud() -> void:
	var r: Rect2 = Rect2(12.0, 52.0, 404.0, 114.0)
	_b01_panel(r, 8.0, Color(0.06, 0.07, 0.10, 0.86), B01_MUTED, 1.4, false)
	var x: float = r.position.x + 12.0
	var col_t := Color("#e8edf7")
	var col_m := Color("#8a97b3")
	var col_warn := Color("#f6a04d")
	var col_bad := Color("#ff6b6b")
	var slow: int = 0
	var max_dt: float = 0.0
	for v in _perf_ring:
		var d: float = float(v)
		if d > PERF_FRAME_BUDGET_MS:
			slow += 1
		if d > max_dt:
			max_dt = d
	var ring_n: int = _perf_ring.size()
	var snap_age: int = -1
	var rtt: int = -1
	var q_n: int = 0
	if net_client != null:
		snap_age = int(net_client.snapshot_age_ms())
		rtt = int(net_client.rtt_ms)
		q_n = _perf_hud_snap_n
	var monsters: int = 0
	var lane_monsters: int = 0
	if sim != null:
		for m in sim.state.monsters:
			if m != null and m.alive:
				monsters += 1
				if int(m.lane) == active_lane:
					lane_monsters += 1
	var y: float = r.position.y + 20.0
	var dt_col: Color = col_bad if _perf_ema_dt > PERF_FRAME_BUDGET_MS * 1.5 else (col_warn if _perf_ema_dt > PERF_FRAME_BUDGET_MS else col_t)
	_text("內檢 F4  FPS %d  dt %.1f / %.1fms  slow %d/%d (max %.1f)" % [
		Engine.get_frames_per_second(), _perf_ema_dt, PERF_FRAME_BUDGET_MS, slow, ring_n, max_dt], x, y, 13, dt_col)
	y += 19.0
	_text("proc %.2f  draw %.2f  poll %.2f  apply %.2f  sim %.2f ms" % [
		_perf_ema_proc, _perf_ema_draw, _perf_ema_poll, _perf_ema_apply, _perf_ema_sim], x, y, 13, col_t)
	y += 19.0
	var age_col: Color = col_warn if snap_age > 250 else col_m
	_text("怪 %d（本線 %d）  snap age %dms  rtt %dms  q %d" % [
		monsters, lane_monsters, snap_age, rtt, q_n], x, y, 13, age_col)
	y += 19.0
	if battle_view != null:
		var dcs: Dictionary = battle_view.draw_cache_stats()
		_text("cache %s  baked %d  fail %d  tex %d  q %d" % [
			battle_view.draw_cache_state(), int(dcs.get("baked", 0)), int(dcs.get("failed", 0)),
			int(dcs.get("cached", 0)), int(dcs.get("queued", 0))], x, y, 12, col_m)
		y += 19.0
	var log_txt: String = ("CSV: " + _perf_log_name) if _perf != null else "CSV: 關（--perf-log=on 開）"
	_text(_fit_text(log_txt, r.size.x - 24.0, 12), x, y, 12, col_m)


func _draw_motes() -> void:
	for m in motes:
		var alpha: float = 0.055 + 0.035 * sin(anim_time * 0.8 + float(m["phase"]))
		draw_circle(Vector2(float(m["x"]), float(m["y"])), float(m["r"]), Color(0.65, 0.8, 1.0, alpha))


func _draw_toast() -> void:
	if toast_timer <= 0.0 or toast_text == "":
		return
	var alpha: float = clampf(toast_timer / 0.35, 0.0, 1.0)
	var size: int = 15
	var w: float = minf(1100.0, _text_w(toast_text, size) + 36.0)
	var y: float = 690.0 if screen == SCREEN_BATTLE else 18.0
	var rect := Rect2(800.0 - w * 0.5, y, w, 34.0)
	if screen == SCREEN_BATTLE:
		var tc: Color = _b01_from_theme(toast_color)
		_b01_panel(rect, 12.0, Color(B01_CARD, 0.96 * alpha), Color(tc, 0.85 * alpha), 2.2, true)
		_text_center_in(toast_text, rect, y + 22.0, size, Color(tc, alpha))
	else:
		# 主選單頂欄 dock 佔 y 12..76，toast 要落喺 92 先唔會遮住帳號／稱號 chip
		var ty: float = 92.0 if (overlay == "" and screen != SCREEN_BATTLE) else 20.0
		_clay_toast(toast_text, toast_color, ty)


# ---------------------------------------------------------------------------
# 主選單「黏土玩具桌」（design-pack §5.3）
# ---------------------------------------------------------------------------
func _menu_deck_summary() -> Dictionary:
	var deck: Dictionary = meta.get_deck()
	var tc: int = 0
	var mc: int = 0
	for cid in deck.get("tower_cards", []):
		if meta.is_unlocked(str(cid)):
			tc += 1
	for cid in deck.get("monster_cards", []):
		if meta.is_unlocked(str(cid)):
			mc += 1
	return {"towers": tc, "monsters": mc, "missing": maxi(0, GameData.DECK_SIZE * 2 - tc - mc)}


func _menu_tip_text() -> String:
	var tips: Array = [
		"撳 D 或 Enter 直接入牌組；1／2／3 切換預設牌組。",
		"開局 50 秒後解鎖派怪；6 塔 6 怪互相剋制。",
		"每日任務同每週任務記得去「任務」領獎勵。",
		"收藏度達標會自動派寶箱，去「收藏」開箱。",
	]
	var h: int = int(abs(hash(meta.today_string())))
	return str(tips[h % tips.size()])


func _draw_menu_rail_item(r: Rect2, icon: String, label: String, sub: String, badge: String = "", key: String = "") -> void:
	var hov: bool = r.has_point(hover_pos)
	var y: float = r.position.y - (2.0 if hov else 0.0)
	var rr := Rect2(r.position.x, y, r.size.x, r.size.y)
	if hov:
		_b01_fill(Rect2(rr.position.x, rr.position.y + 3.0, rr.size.x, rr.size.y), 16.0, Color(M_SHADOW, 0.30))
	_b01_fill(rr, 16.0, M_CARD if hov else M_CREAM)
	_b01_stroke(rr.grow(-1.0), 15.0, M_ORANGE if hov else M_BORDER_SOFT, 2.4 if hov else 1.6)
	_clay_icon(icon, Vector2(rr.position.x + 28.0, y + 34.0), 32.0, M_INK)
	_text(label, rr.position.x + 58.0, y + 32.0, 18, M_INK)
	_text(sub, rr.position.x + 58.0, y + 52.0, 12, M_INK2)
	if badge != "":
		_clay_badge(Vector2(rr.end.x - 6.0, y - 6.0), badge)
	if key != "":
		_clay_keycap(Rect2(rr.position.x + 204.0, y + 22.0, 28.0, 24.0), key)


func _draw_toy_tower(pos: Vector2, col: Color) -> void:
	_clay_oval(Vector2(pos.x, pos.y + 24.0), 17.0, 5.0, Color(M_SHADOW, 0.35))
	var body := Rect2(pos.x - 13.0, pos.y - 6.0, 26.0, 28.0)
	_b01_fill(body, 8.0, col)
	_b01_stroke(body.grow(-1.0), 7.0, M_BORDER, 2.0)
	_b01_fill(Rect2(pos.x - 3.5, pos.y - 28.0, 7.0, 8.0), 3.0, M_BORDER)
	draw_circle(Vector2(pos.x, pos.y - 12.0), 12.0, col.lightened(0.18))
	draw_arc(Vector2(pos.x, pos.y - 12.0), 12.0, 0.0, TAU, 20, M_BORDER, 2.0, true)
	draw_circle(Vector2(pos.x - 4.5, pos.y - 12.0), 2.4, M_BORDER)
	draw_circle(Vector2(pos.x + 4.5, pos.y - 12.0), 2.4, M_BORDER)


func _draw_toy_blob(pos: Vector2, col: Color) -> void:
	_clay_oval(Vector2(pos.x, pos.y + 15.0), 13.0, 4.0, Color(M_SHADOW, 0.30))
	draw_circle(Vector2(pos.x - 7.0, pos.y + 12.0), 4.5, col.darkened(0.14))
	draw_circle(Vector2(pos.x + 7.0, pos.y + 12.0), 4.5, col.darkened(0.14))
	var body := Rect2(pos.x - 14.0, pos.y - 13.0, 28.0, 27.0)
	_b01_fill(body, 13.0, col)
	_b01_stroke(body.grow(-1.0), 12.0, M_BORDER, 2.0)
	draw_circle(Vector2(pos.x - 5.0, pos.y - 3.0), 2.5, M_BORDER)
	draw_circle(Vector2(pos.x + 5.0, pos.y - 3.0), 2.5, M_BORDER)


func _draw_menu_lane(r: Rect2) -> void:
	_b01_fill(r, 14.0, Color("#e6c9a6"))
	var cols: int = 8
	var rows: int = 2
	var cw: float = r.size.x / float(cols)
	var ch: float = r.size.y / float(rows)
	for i in range(cols):
		for j in range(rows):
			if (i + j) % 2 == 0:
				_b01_fill(Rect2(r.position.x + float(i) * cw + 2.0, r.position.y + float(j) * ch + 2.0, cw - 4.0, ch - 4.0), 6.0, Color("#fdf4e4"))


func _draw_menu_table(r: Rect2) -> void:
	var cx: float = r.position.x + r.size.x * 0.5
	var cy: float = r.position.y + r.size.y * 0.5 + 6.0
	_clay_oval(Vector2(cx, cy + 126.0), 228.0, 48.0, Color(M_SHADOW, 0.25))
	_clay_oval(Vector2(cx, cy + 14.0), 236.0, 150.0, M_BORDER)
	_clay_oval(Vector2(cx, cy + 8.0), 236.0, 150.0, Color("#e6c9a6"))
	_clay_oval(Vector2(cx, cy), 214.0, 130.0, Color("#fdf4e4"))
	var lane_top := Rect2(cx - 168.0, cy - 74.0, 336.0, 62.0)
	var lane_bot := Rect2(cx - 168.0, cy + 12.0, 336.0, 62.0)
	_draw_menu_lane(lane_top)
	_draw_menu_lane(lane_bot)
	var top_y: float = lane_top.position.y + 34.0
	var bot_y: float = lane_bot.position.y + 30.0
	for i in range(4):
		var f: Dictionary = GameData.FACTIONS[i]
		var tx: float = lane_top.position.x + lane_top.size.x * (0.16 + 0.225 * float(i))
		var bx: float = lane_bot.position.x + lane_bot.size.x * (0.84 - 0.225 * float(i))
		_draw_toy_tower(Vector2(tx, top_y), f["color"])
		_draw_toy_blob(Vector2(bx, bot_y), f["color"])
	for sp in [[cx - 202.0, cy - 96.0, 8.0, M_GOLD], [cx + 194.0, cy - 78.0, 10.0, M_ORANGE], [cx - 188.0, cy + 62.0, 7.0, M_ORANGE], [cx + 206.0, cy + 46.0, 9.0, M_GOLD], [cx - 54.0, cy - 112.0, 6.0, M_ORANGE], [cx + 86.0, cy + 108.0, 7.0, M_GOLD]]:
		_b01_sparkle(Vector2(float(sp[0]), float(sp[1])), float(sp[2]), sp[3])


func _draw_menu_chip(r: Rect2, icon: String, label: String, clickable: bool = false, clickable_hit: bool = false) -> void:
	var hov: bool = clickable and (clickable_hit or r.has_point(hover_pos))
	_b01_fill(r, 16.0, M_CARD if hov else M_CREAM)
	_b01_stroke(r.grow(-0.8), 15.2, M_HOVER_BORDER if hov else M_BORDER_SOFT, 1.6)
	_clay_icon(icon, Vector2(r.position.x + 22.0, r.position.y + 24.0), 22.0, M_INK)
	_text_right(label, r.end.x - 12.0, r.position.y + 24.0 + 5.5, 15, M_INK)


func _draw_menu() -> void:
	_meta_bg()
	_meta_top_bar()
	# ---- 頂欄：logo + 字標 ----
	var logo := Rect2(32, 20, 48, 48)
	_b01_fill(Rect2(logo.position.x, logo.position.y + 3.0, logo.size.x, logo.size.y), 14.0, Color(M_SHADOW, 0.35))
	_b01_fill(logo, 14.0, M_ORANGE)
	_b01_stroke(logo.grow(-1.4), 12.6, M_BORDER, 2.4)
	draw_rect(Rect2(42, 40, 28, 16), M_CREAM)
	draw_rect(Rect2(42, 40, 28, 16), M_BORDER, false, 2.0)
	draw_line(Vector2(46, 48), Vector2(66, 48), M_BORDER, 2.0, true)
	_b01_fill(Rect2(43, 30, 9, 14), 3.5, M_CARD)
	_b01_stroke(Rect2(43, 30, 9, 14).grow(-0.9), 2.6, M_BORDER, 1.8)
	_b01_fill(Rect2(60, 30, 9, 14), 3.5, M_CARD)
	_b01_stroke(Rect2(60, 30, 9, 14).grow(-0.9), 2.6, M_BORDER, 1.8)
	_text("LANE TOWER WARS", 92, 46, 26, M_INK)
	_text("黏土玩具塔防", 92, 68, 12, M_INK2)
	# ---- 訓練員 dock（稱號／天賦／銀幣／寶石／聯賽）----
	_b01_fill(Rect2(860, 12, 708, 64), 20.0, M_CREAM)
	_b01_stroke(Rect2(860, 12, 708, 64).grow(-0.8), 19.2, M_BORDER_SOFT, 1.6)
	var title_id: String = str(meta.equipped_cosmetic("title"))
	var title_name: String = GameData.cosmetic_name(title_id) if title_id != "" else "見習訓練員"
	var tchip: Rect2 = _menu_title_chip_rect()
	var thov: bool = tchip.has_point(hover_pos)
	_b01_fill(tchip, 16.0, M_CARD if thov else M_SOFT)
	_b01_stroke(tchip.grow(-0.8), 15.2, M_HOVER_BORDER if thov else M_BORDER_SOFT, 1.6)
	_clay_icon("spark", Vector2(tchip.position.x + 22.0, tchip.position.y + 24.0), 18.0, M_INK)
	_text(_fit_text(title_name, 88.0, 13), tchip.position.x + 38.0, tchip.position.y + 24.0 + 4.5, 13, M_INK)
	_draw_talent_menu_entry()
	_draw_menu_chip(_menu_silver_chip_rect(), "silver", _fmt_thousands(int(meta.get_silver())))
	_draw_menu_chip(_menu_gem_chip_rect(), "gem", str(int(meta.get_gems())))
	var lchip: Rect2 = _menu_league_chip_rect()
	var lhov: bool = lchip.has_point(hover_pos)
	var div: Dictionary = GameData.league_division_for(int(meta.ranked.get("points", 0)))
	_b01_fill(lchip, 16.0, M_CARD if lhov else M_CREAM)
	_b01_stroke(lchip.grow(-0.8), 15.2, M_HOVER_BORDER if lhov else M_BORDER_SOFT, 1.6)
	_clay_icon("trophy", Vector2(lchip.position.x + 18.0, lchip.position.y + 24.0), 20.0, M_INK)
	_text(_fit_text(str(div["name"]), 78.0, 13), lchip.position.x + 33.0, lchip.position.y + 24.0 + 4.5, 13, M_INK)
	# ---- 左側導覽欄 ----
	_clay_panel(Rect2(32, 112, 288, 700), 22.0, M_CREAM, M_BORDER, 2.4, true)
	_text("去邊度？", 56, 150, 12, M_MUTED)
	var counts: Dictionary = _collection_counts()
	var badges: Dictionary = _menu_badges()
	_draw_menu_rail_item(_menu_collection_rect(), "cards", "收藏", str(_menu_collection_progress(counts)["rail_text"]), str(int(badges["chests"])) if int(badges["chests"]) > 0 else "", "C")
	_draw_menu_rail_item(_menu_league_rect(), "trophy", "聯賽", "段位・榜", "", "L")
	_draw_menu_rail_item(_menu_missions_rect(), "check", "任務", "每日＋每週", str(int(badges["missions"])) if int(badges["missions"]) > 0 else "", "T")
	_draw_menu_rail_item(_menu_shop_rect(), "bag", "商店", "外觀・寶箱", "", "B")
	_draw_menu_rail_item(_menu_help_rect(), "help", "幫助", "規則・快捷鍵", "", "H")
	draw_rect(Rect2(56, 560, 240, 2), Color("#e7d3b4"))
	var mr: Rect2 = _menu_mute_rect()
	var mhov: bool = mr.has_point(hover_pos)
	if mhov:
		_b01_fill(mr, 12.0, M_CARD)
		_b01_stroke(mr.grow(-0.8), 11.2, M_BORDER_SOFT, 1.6)
	_clay_icon("sound_off" if meta.muted else "sound_on", Vector2(mr.position.x + 24.0, mr.position.y + 24.0), 24.0, M_INK)
	_text("音效：%s" % ("關" if meta.muted else "開"), mr.position.x + 46.0, mr.position.y + 30.0, 16, M_INK)
	_clay_keycap(Rect2(mr.position.x + 204.0, mr.position.y + 12.0, 28.0, 24.0), "M")
	var tip := Rect2(56, 648, 240, 116)
	_clay_panel(tip, 16.0, M_CARD, M_BORDER_SOFT, 1.6, false)
	_text("小貼士", 72, 672, 12, M_ORANGE_INK)
	var tip_lines: Array = _wrap_text(_menu_tip_text(), 208.0, 12)
	for i in range(mini(3, tip_lines.size())):
		_text(str(tip_lines[i]), 72, 694.0 + float(i) * 18.0, 12, M_INK2)
	# ---- 主區 hero ----
	_clay_panel(Rect2(344, 112, 1224, 700), 26.0, M_CARD, M_BORDER, 2.4, true)
	_text("賽季 %s · %s" % [str(meta.current_season_id()), str(div["name"])], 392, 164, 13, M_ORANGE_INK)
	_text("開始對戰", 392, 238, 56, M_INK)
	_text("6 塔 + 6 怪 · 15 分鐘＋1 分鐘加時 · 贏咗有寶箱", 394, 286, 17, M_INK2)
	_clay_button(_menu_play_rect(), "開始對戰", "primary", true, 28, "play", "Enter")
	_clay_button(_menu_deck_rect(), "牌組", "ghost", true, 18, "cards", "D")
	_clay_button(_menu_online_rect(), "連線測試（localhost）", "secondary", true, 15)
	var dsum: Dictionary = _menu_deck_summary()
	if int(dsum["missing"]) > 0:
		_text("出戰牌組：仲差 %d 張（%d 塔 + %d 怪）" % [int(dsum["missing"]), int(dsum["towers"]), int(dsum["monsters"])], 392, 524, 14, M_RED)
	else:
		_text("出戰牌組：%d 塔 + %d 怪" % [int(dsum["towers"]), int(dsum["monsters"])], 392, 524, 14, M_INK2)
	var ostatus: String = _online_menu_status()
	if ostatus != "":
		_text(_fit_text(ostatus, 230.0, 14), 628, 524, 14, M_GOOD if online else M_INK2)
	# ---- 今日任務條 ----
	var strip := Rect2(392, 596, 620, 116)
	_clay_panel(strip, 18.0, M_CREAM, M_BORDER_SOFT, 1.6, false)
	_text("今日任務", 412, 624, 14, M_INK2)
	var dl: Array = meta.mission_list("daily")
	var dtotal: int = dl.size()
	var ddone: int = 0
	var dclaim: int = 0
	var dprog: float = 0.0
	for m in dl:
		if bool(m.get("done", false)) or int(m.get("progress", 0)) >= int(m.get("goal", 1)):
			ddone += 1
		if bool(m.get("claimable", false)):
			dclaim += 1
		var goal_i: int = maxi(1, int(m.get("goal", 1)))
		dprog += clampf(float(int(m.get("progress", 0))) / float(goal_i), 0.0, 1.0)
	var status_txt: String = "暫無任務"
	var status_col: Color = M_INK2
	if dtotal > 0:
		status_txt = "%d／%d 完成" % [ddone, dtotal]
		if dclaim > 0:
			status_txt += " · %d 項可領" % dclaim
			status_col = M_ORANGE_INK
		elif ddone >= dtotal:
			status_txt = "全部完成"
			status_col = M_GOOD
	_text(status_txt, 412, 654, 18, status_col)
	_clay_progress(Rect2(412, 676, 360, 10), (dprog / float(dtotal)) if dtotal > 0 else 0.0, M_ORANGE if dclaim > 0 else M_GOLD)
	_clay_button(_menu_task_btn_rect(), "去任務　T", "gold" if dclaim > 0 else "secondary", true, 15)
	# ---- 玩具桌插畫 ----
	_draw_menu_table(Rect2(1040, 140, 504, 400))
	# ---- 收藏進度卡 ----
	var ccard := Rect2(1040, 560, 504, 156)
	_clay_panel(ccard, 18.0, M_CREAM, M_BORDER_SOFT, 1.6, false)
	_text("收藏進度", 1060, 588, 14, M_INK2)
	var cprog: Dictionary = _menu_collection_progress(counts)
	var all_done: bool = bool(cprog["all_done"])
	_text(str(cprog["text"]), 1060, 624, 24, M_GOOD if all_done else M_INK)
	_clay_progress(Rect2(1060, 638, 300, 12), float(cprog["ratio"]), M_GOOD if all_done else M_GOLD)
	var cchip := Rect2(1060, 660, 150, 36)
	_b01_fill(cchip, 18.0, M_CARD)
	_b01_stroke(cchip.grow(-0.8), 17.2, M_BORDER_SOFT, 1.6)
	_clay_icon("chest", Vector2(cchip.position.x + 22.0, cchip.position.y + 18.0), 22.0, M_INK)
	_text("寶箱 ×%d" % int(meta.chests()), cchip.position.x + 40.0, cchip.position.y + 18.0 + 5.0, 14, M_INK)
	_clay_button(_menu_collection_btn_rect(), "去收藏　C", "secondary", true, 15)
	# ---- 底欄 ----
	_meta_bottom_bar()
	_text(_menu_hint(), 32, 874, 14, M_INK2)
	_text_right(VERSION, 1568, 874, 12, M_MUTED)


# ---------------------------------------------------------------------------
# 揀選牌組
# ---------------------------------------------------------------------------
func _clay_dashed_rect(r: Rect2, col: Color, dash: float = 6.0, gap: float = 4.0, w: float = 1.6) -> void:
	var edges: Array = [
		[Vector2(r.position.x, r.position.y), Vector2(r.end.x, r.position.y)],
		[Vector2(r.end.x, r.position.y), Vector2(r.end.x, r.end.y)],
		[Vector2(r.end.x, r.end.y), Vector2(r.position.x, r.end.y)],
		[Vector2(r.position.x, r.end.y), Vector2(r.position.x, r.position.y)],
	]
	for e in edges:
		var a: Vector2 = e[0]
		var b: Vector2 = e[1]
		var total: float = a.distance_to(b)
		var dir: Vector2 = (b - a).normalized()
		var d: float = 0.0
		while d < total:
			var seg_end: float = minf(total, d + dash)
			draw_line(a + dir * d, a + dir * seg_end, col, w, true)
			d += dash + gap


func _clay_star_row(x: float, cy: float, stars: int, pitch: float = 11.0, size: float = 11.0) -> void:
	for i in range(GameData.MAX_STARS):
		_clay_icon("star", Vector2(x + pitch * (float(i) + 0.5), cy), size, M_GOLD if i < stars else M_TRACK)


func _clay_lock_badge(center: Vector2, s: float = 20.0) -> void:
	draw_circle(center, s * 0.5, M_CARD)
	draw_arc(center, s * 0.5, 0.0, TAU, 20, M_BORDER_MUTED, 1.4, true)
	_clay_icon("lock", center, s * 0.62, M_MUTED)

func _draw_deck_card(rect: Rect2, kind: String, card_id: String, selected: bool, hovered: bool, level: int) -> void:
	var team: Color = GameData.faction_color(_human_id())
	var locked: bool = not meta.is_unlocked(card_id)
	if locked:
		selected = false
		hovered = false
	var dy: float = -2.0 if hovered else 0.0
	var rr := Rect2(rect.position.x, rect.position.y + dy, rect.size.x, rect.size.y)
	if locked:
		_clay_card(rect, "locked")
	elif selected:
		if hovered:
			_clay_card(rect, "hover", false, M_BORDER_SOFT, M_PEACH)
			_b01_stroke(rr.grow(1.5), 15.5, M_GOLD, 3.0)
		else:
			_clay_card(rect, "selected", false, M_BORDER_SOFT, M_PEACH)
	elif hovered:
		_clay_card(rect, "hover")
	else:
		_clay_card(rect, "normal")
	var ink_col: Color = M_MUTED if locked else M_INK
	if kind == "tower":
		var def: Dictionary = GameData.TOWERS[card_id]
		var plate := Rect2(rr.position.x + 8.0, rr.position.y + 8.0, 84.0, 44.0)
		_b01_fill(plate, 10.0, M_SINK if locked else M_CREAM)
		_b01_stroke(plate.grow(-1.0), 9.0, M_BORDER_SOFT, 1.4)
		battle_view.draw_icon(self, Rect2(rr.position.x + 20.0, rr.position.y + 9.0, 60.0, 42.0), "tower", card_id, level, Color("#c9bba9") if locked else team, anim_time, _tower_skin_for(card_id))
		draw_circle(Vector2(rr.position.x + 15.0, rr.position.y + 15.0), 5.5, M_CARD)
		draw_circle(Vector2(rr.position.x + 15.0, rr.position.y + 15.0), 4.2, M_BORDER_MUTED if locked else team)
		var anti_air: bool = GameData.is_anti_air(card_id)
		var has_dmg: bool = float(def.get("damage", 0.0)) > 0.0 or bool(def.get("ground_only", false))
		if not locked and not selected and (anti_air or has_dmg):
			var tag := Rect2(rr.position.x + 76.0, rr.position.y + 5.0, 18.0, 16.0)
			_b01_fill(tag, 8.0, M_SKY if anti_air else M_PEACH)
			_b01_stroke(tag.grow(-0.7), 7.3, M_SKY_LINE if anti_air else M_ORANGE_PRESS, 1.2)
			_text_center_in("空" if anti_air else "地", tag, tag.position.y + 11.6, 9, M_INK if anti_air else M_ORANGE_INK)
		var cx: float = rr.position.x + rr.size.x * 0.5
		_text_center(_fit_text(str(def["name"]), 88.0, 13), cx, rr.position.y + 70.0, 13, ink_col)
		_clay_star_row(cx - 27.5, rr.position.y + 85.0, 0 if locked else meta.get_stars(card_id), 11.0, 11.0)
		_text_center("%d 資" % int(def["cost"]), cx, rr.position.y + 101.0, 12, M_MUTED if locked else M_GOLD_DEEP)
		var tag_txt: String = "支援塔"
		var tag_col: Color = M_MUTED
		if locked:
			tag_txt = "未解鎖"
		elif anti_air:
			tag_txt = "可對空"
			tag_col = M_SKY_INK
		elif has_dmg:
			tag_txt = "只打地面"
			tag_col = M_ORANGE_INK
		_text_center(tag_txt, cx, rr.position.y + 113.0, 9, tag_col)
		if locked:
			_clay_lock_badge(Vector2(rr.position.x + 84.0, rr.position.y + 17.0))
	else:
		var tier: String = GameData.monster_tier(card_id)
		var tcol: Color = GameData.tier_color(tier)
		var plate2 := Rect2(rr.position.x + 8.0, rr.position.y + 8.0, 52.0, 52.0)
		_b01_fill(plate2, 10.0, M_SINK if locked else M_CREAM)
		_b01_stroke(plate2.grow(-1.0), 9.0, M_BORDER_SOFT, 1.4)
		battle_view.draw_icon(self, Rect2(rr.position.x + 10.0, rr.position.y + 10.0, 48.0, 48.0), "monster", card_id, level, Color("#c9bba9") if locked else team, anim_time)
		draw_circle(Vector2(rr.position.x + 15.0, rr.position.y + 15.0), 5.5, M_CARD)
		draw_circle(Vector2(rr.position.x + 15.0, rr.position.y + 15.0), 4.2, M_BORDER_MUTED if locked else team)
		if locked:
			_clay_lock_badge(Vector2(rr.position.x + 52.0, rr.position.y + 54.0))
		var cnt: int = GameData.monster_count(card_id)
		if not selected:
			var cb := Rect2(rr.position.x + 108.0, rr.position.y + 8.0, 26.0, 16.0)
			_b01_fill(cb, 8.0, M_CREAM)
			_b01_stroke(cb.grow(-0.7), 7.3, M_BORDER_SOFT, 1.2)
			_text_center_in("×%d" % cnt, cb, cb.position.y + 11.8, 10, M_INK2)
		var tx: float = rr.position.x + 66.0
		_text(_fit_text(str(GameData.MONSTERS[card_id]["name"]), 70.0, 13), tx, rr.position.y + 28.0, 13, ink_col)
		_clay_star_row(tx, rr.position.y + 41.0, 0 if locked else meta.get_stars(card_id), 11.0, 11.0)
		_text("%d 資" % GameData.monster_total_cost(card_id), tx, rr.position.y + 60.0, 12, M_MUTED if locked else M_GOLD_DEEP)
		_text("收入 +%d" % int(GameData.MONSTERS[card_id].get("income_gain", 0)), tx, rr.position.y + 75.0, 10, M_MUTED if locked else M_GOOD)
		_text("%d 資 ×%d" % [GameData.monster_unit_cost(card_id), cnt], tx, rr.position.y + 89.0, 10, M_MUTED)
		_text("%s階" % GameData.tier_name(tier), rr.position.x + 10.0, rr.position.y + 119.0, 10, M_MUTED if locked else _clay_ink(tcol))
		if locked:
			_text_right("未解鎖", rr.end.x - 10.0, rr.position.y + 119.0, 10, M_MUTED)
		elif GameData.is_flying(card_id):
			_text_right("飛行", rr.end.x - 10.0, rr.position.y + 119.0, 10, M_SKY_INK)
	if selected:
		_clay_icon("check", Vector2(rr.end.x - 9.0, rr.position.y + 9.0), 19.0)

func _draw_deck_slot(rect: Rect2, kind: String, card_id: String, key_label: String) -> void:
	var hovered: bool = rect.has_point(hover_pos)
	if card_id == "":
		_clay_dashed_rect(rect.grow(-1.0), M_BORDER_MUTED, 6.0, 4.0, 1.6)
		_text_center_in("仲有位", rect, rect.position.y + 18.0, 12, M_MUTED)
		return
	var def: Dictionary = GameData.TOWERS[card_id] if kind == "tower" else GameData.MONSTERS[card_id]
	if hovered:
		_b01_fill(rect, 9.0, Color("#ffe0e4"))
		_b01_stroke(rect.grow(-0.8), 8.2, M_ROSE, 1.6)
	else:
		_b01_fill(rect, 9.0, Color(M_CARD, 0.85))
	var cy: float = rect.position.y + rect.size.y * 0.5
	_clay_keycap(Rect2(rect.position.x + 4.0, rect.position.y + 3.0, 20.0, rect.size.y - 6.0), key_label)
	var team: Color = GameData.faction_color(_human_id())
	draw_circle(Vector2(rect.position.x + 36.0, cy), 4.0, team)
	_text(_fit_text(str(def["name"]), 98.0, 13), rect.position.x + 46.0, rect.position.y + 18.5, 13, M_INK)
	_clay_star_row(rect.position.x + 148.0, cy, meta.get_stars(card_id), 11.0, 11.0)
	var cost_txt: String = "%d 資" % (int(def["cost"]) if kind == "tower" else GameData.monster_total_cost(card_id))
	_text_right(cost_txt, rect.end.x - (24.0 if hovered else 8.0), rect.position.y + 18.5, 11, M_INK2)
	if hovered:
		_clay_icon("close", Vector2(rect.end.x - 12.0, cy), 10.0, M_RED)

func _draw_deck() -> void:
	_meta_bg("")
	_meta_header("揀選牌組", "6 塔 + 6 怪 · 1／2／3 切換 preset · Enter 出發 · Esc 返回", "", 24.0)
	_text("塔（Q–Y · 12 張）", 24, 140, 15, M_GOLD_DEEP)
	_text("怪獸（1–6 · 20 張）", 792, 140, 15, M_ORANGE_INK)
	for i in range(GameData.TOWER_ORDER.size()):
		var tid: String = str(GameData.TOWER_ORDER[i])
		var tr: Rect2 = _deck_tower_rect(i)
		_draw_deck_card(tr, "tower", tid, deck_towers.has(tid), tr.has_point(hover_pos), meta.get_stars(tid))
	for i in range(GameData.MONSTER_ORDER.size()):
		var mid: String = str(GameData.MONSTER_ORDER[i])
		var mr: Rect2 = _deck_monster_rect(i)
		_draw_deck_card(mr, "monster", mid, deck_monsters.has(mid), mr.has_point(hover_pos), 1)
	var lx: float = 24.0
	var ly: float = 536.0
	_text("塔卡標記：", lx, ly, 11, M_INK2)
	_text("右上「空」＝可對空（打得到飛行怪）", lx, ly + 18.0, 11, M_SKY_INK)
	_text("右上「地」＝只打地面（打唔到飛行怪）；無標記＝支援塔", lx, ly + 34.0, 11, M_ORANGE_INK)
	_text("怪獸卡：×N 係一次派出隻數，卡上資金價＝總價（單隻 × N）", lx, ly + 54.0, 11, M_INK2)
	_text("每種怪獸每次派出只結算一次收入；星級同收藏同步", lx, ly + 70.0, 11, M_MUTED)
	_text("五階：木・銅・銀・金・鑽（邊框顏色），鑽階最貴最強", lx, ly + 86.0, 11, M_MUTED)
	var panel := Rect2(460, 148, 276, 558)
	_clay_panel(panel, 18.0, M_CREAM, M_BORDER_SOFT, 2.0, true)
	_text("出戰牌組", 476, 172, 18, M_INK)
	var ready: bool = deck_towers.size() == GameData.DECK_SIZE and deck_monsters.size() == GameData.DECK_SIZE
	var count_txt: String = "塔 %d／6 · 怪 %d／6" % [deck_towers.size(), deck_monsters.size()]
	if ready:
		count_txt += "　已齊"
	_text(count_txt, 476, 190, 12, M_GOOD if ready else M_INK2)
	for i in range(GameData.DECK_SIZE):
		var tid2: String = str(deck_towers[i]) if i < deck_towers.size() else ""
		_draw_deck_slot(_deck_chosen_tower_rect(i), "tower", tid2, str(GameData.BUILD_KEY_LABELS[i]))
		var mid2: String = str(deck_monsters[i]) if i < deck_monsters.size() else ""
		_draw_deck_slot(_deck_chosen_monster_rect(i), "monster", mid2, str(GameData.SUMMON_KEY_LABELS[i]))
	var cx: float = panel.position.x + panel.size.x * 0.5
	var info_lines: Array = [
		"點左邊卡牌加入／移除；點已選列都可以移除",
		"星級同收藏同步：星越高，局內數值同最高等級越高",
		"怪獸卡總價＝單隻資金價 × 隻數",
		"每種怪獸每次派出只結算一次收入",
	]
	for i in range(info_lines.size()):
		_text_center(_fit_text(str(info_lines[i]), 252.0, 10), cx, 604.0 + float(i) * 18.0, 10, M_MUTED)
	if ready:
		_clay_button(_deck_confirm_rect(), "出發（Enter）", "primary", true, 17, "play")
	else:
		var missing: int = (GameData.DECK_SIZE - deck_towers.size()) + (GameData.DECK_SIZE - deck_monsters.size())
		_clay_button(_deck_confirm_rect(), "仲差 %d 張" % missing, "primary", false, 17)
	_clay_button(_deck_back_rect(), "返回（Esc）", "secondary", true, 15, "arrow_left")
	_draw_deck_preset_dock()

func _draw_deck_preset_dock() -> void:
	var dock: Rect2 = _deck_preset_dock_rect()
	_clay_panel(dock, 18.0, M_CREAM, M_BORDER_SOFT, 2.0, true)
	_text("牌組預設", 40, 814, 14, M_INK)
	_text("單人 · 3 格", 40, 832, 11, M_INK2)
	_text("雙人：未開放", 40, 848, 10, M_MUTED)
	_text("1–3 載入", 40, 864, 10, M_MUTED)
	for i in range(3):
		_draw_deck_preset_slot(i)

func _draw_deck_preset_slot(i: int) -> void:
	var slot_rect: Rect2 = _deck_preset_slot_rect(i)
	var info: Dictionary = _preset_slot_state(i)
	var state: String = str(info["state"])
	var x: float = slot_rect.position.x
	var y: float = slot_rect.position.y
	var hov: bool = slot_rect.has_point(hover_pos)
	var fill: Color = M_CARD
	var border: Color = M_HOVER_BORDER if hov else M_BORDER_SOFT
	var bw: float = 2.2 if hov else 2.0
	var dashed: bool = false
	match state:
		"active":
			fill = M_MINT
			border = M_GOOD
			bw = 2.4
		"empty":
			fill = M_CREAM
			border = M_BORDER_MUTED
			bw = 1.6
			dashed = true
		"locked":
			fill = M_SINK
			border = M_RED
			bw = 2.0
		"corrupt":
			fill = Color("#ffe0e4")
			border = M_RED
			bw = 2.0
	if hov and not dashed:
		_b01_fill(Rect2(x, y + 4.0, slot_rect.size.x, slot_rect.size.y), 14.0, Color(M_SHADOW, 0.26))
	_b01_fill(slot_rect, 14.0, fill)
	if dashed:
		_clay_dashed_rect(slot_rect.grow(-1.0), border, 7.0, 5.0, bw)
	else:
		_b01_stroke(slot_rect.grow(-bw * 0.5), 14.0 - bw * 0.5, border, bw)
	_clay_keycap(Rect2(x + 10.0, y + 7.0, 22.0, 22.0), str(i + 1))
	_text("預設 %d" % (i + 1), x + 40.0, y + 23.0, 14, M_INK)
	var rx: float = x + 430.0
	var chip_rect := Rect2(x + 352.0, y + 8.0, 78.0, 20.0)
	if state == "active":
		_b01_fill(chip_rect, 10.0, Color("#e6f7ec"))
		_b01_stroke(chip_rect.grow(-0.8), 9.2, M_GOOD, 1.4)
		_text_center_in("使用中", chip_rect, chip_rect.position.y + 14.0, 11, M_GREEN_INK)
	elif state == "empty":
		_text_right("空白", rx, y + 23.0, 12, M_MUTED)
	elif state == "locked":
		var locked_ids: Array = info["locked_ids"]
		_text_right("含未解鎖 %d 張" % locked_ids.size(), rx, y + 23.0, 11, M_RED)
	elif state == "corrupt":
		_text_right("損壞", rx, y + 23.0, 11, M_RED)
	else:
		_b01_fill(chip_rect, 10.0, M_SKY)
		_b01_stroke(chip_rect.grow(-0.8), 9.2, M_SKY_LINE, 1.4)
		_text_center_in("已儲存", chip_rect, chip_rect.position.y + 14.0, 11, M_INK)
	var summ: String = _preset_summary(info["slot"])
	var scol: Color = M_INK2
	if state == "empty":
		scol = M_MUTED
	elif state == "corrupt":
		scol = M_RED
	_text(_fit_text(summ, 420.0, 11), x + 10.0, y + 42.0, 11, scol)
	var save_ready: bool = _preset_save_ready()
	if state == "empty":
		_draw_preset_btn(_deck_preset_save_rect(i), "儲存現時牌組", "blue", save_ready)
	else:
		_draw_preset_btn(_deck_preset_load_rect(i), "載入", "ghost", state == "saved" or state == "active")
		_draw_preset_btn(_deck_preset_overwrite_rect(i), "覆寫", "neutral", save_ready)
		_draw_preset_btn(_deck_preset_clear_rect(i), "清除", "ghost", true)

func _draw_preset_btn(rect: Rect2, label: String, kind: String, enabled: bool) -> void:
	match kind:
		"blue":
			_clay_button(rect, label, "secondary", enabled, 12)
		"ghost":
			_clay_button(rect, label, "ghost", enabled, 12)
		_:
			_clay_button(rect, label, "secondary", enabled, 12)

func _draw_deck_preset_confirm() -> void:
	if preset_confirm_index < 0 or preset_confirm_index > 2:
		return
	var panel: Rect2 = _deck_preset_confirm_panel_rect()
	var clear: bool = preset_confirm_action == "clear"
	_clay_modal(panel, M_RED if clear else M_ORANGE)
	var px: float = panel.position.x
	var py: float = panel.position.y
	var slot_num: int = preset_confirm_index + 1
	var title: String = "清除「預設 %d」？" % slot_num
	var body: String = "會刪除呢個 preset 儲存嘅 6 塔 + 6 怪。"
	var extra: String = "而家嘅出戰牌組唔受影響。"
	if not clear:
		title = "覆寫「預設 %d」？" % slot_num
		body = "會用而家嘅 6 塔 + 6 怪覆蓋原本儲存內容。"
		var info: Dictionary = _preset_slot_state(preset_confirm_index)
		extra = "原本：" + _preset_summary(info["slot"])
	_text(title, px + 24.0, py + 52.0, 22, M_INK)
	_text(body, px + 24.0, py + 92.0, 14, M_INK2)
	_text(_fit_text(extra, 472.0, 12), px + 24.0, py + 120.0, 12, M_INK2)
	_text("呢個動作無法復原。", px + 24.0, py + 150.0, 12, M_RED)
	draw_rect(Rect2(px + 20.0, py + 166.0, panel.size.x - 40.0, 2.0), M_BORDER_SOFT)
	_clay_button(_deck_preset_confirm_cancel_rect(), "取消（Esc）", "secondary", true, 15)
	_clay_button(_deck_preset_confirm_ok_rect(), "清除" if clear else "覆寫", "danger" if clear else "primary", true, 15)
	_text_center_at("Esc 取消 · Enter 確認", px + panel.size.x * 0.5, py + 264.0, 11, M_MUTED)


# ---------------------------------------------------------------------------
# 對戰
# ---------------------------------------------------------------------------
func _draw_battle() -> void:
	if sim == null:
		return
	draw_rect(Rect2(0, 0, 1600, 900), B01_TABLE)
	var lane: int = clampi(active_lane, 0, 3)
	var st := {
		"active_lane": lane,
		"my_lane": my_lane,
		"selected_tower_id": selected_tower_id,
		"selected_build": selected_build,
		"viewer_id": _human_id(),
		"hover_cell": hover_cell,
		"show_heat": show_heat,
		"show_grid": show_grid,
		"camera_x": camera_x,
		"effects": _fx_for_lane(effects, lane),
		"particles": _fx_for_lane(particles, lane),
		"floaters": _fx_for_lane(floaters, lane),
		"tower_skins": meta.tower_skin_map(),
	}
	battle_view.draw_world(self, sim, anim_time, st)
	_draw_tower_actions()
	_draw_topbar()
	_draw_bottom_bar()
	_draw_monster_tooltip()
	if tutorial_active:
		_draw_tutorial()


func _draw_tower_actions() -> void:
	for act in _tower_action_buttons():
		var c: Vector2 = act["center"]
		var r: float = float(act["radius"])
		var enabled: bool = bool(act["enabled"])
		var hovered: bool = enabled and Vector2(hover_pos).distance_to(c) <= r + 4.0
		var col: Color = act["color"] if enabled else Color("#b8a9a0")
		var is_up: bool = str(act["icon"]) == "up"
		var face: Color = (B01_MINT if is_up else B01_PINK) if enabled else Color("#e8dccb")
		if hovered:
			r += 1.5
			face = face.lightened(0.22)
		# 黏土陰影＋忌廉圓底＋墨線
		draw_circle(c + Vector2(0, 2.4), r + 0.6, Color(B01_SHADOW, 0.45))
		draw_circle(c, r, face)
		draw_arc(c, r, 0.0, TAU, 36, B01_INK, 2.6, true)
		draw_arc(c, r - 4.0, PI * 1.08, PI * 1.62, 12, Color(1, 1, 1, 0.55), 2.0, true)
		var icon_col: Color = B01_INK if enabled else Color("#a89890")
		if is_up:
			# 上箭嘴
			var tip: Vector2 = c + Vector2(0, -9.0)
			draw_polyline(PackedVector2Array([tip + Vector2(-8, 7), tip, tip + Vector2(8, 7)]), icon_col, 3.2, true)
			draw_line(c + Vector2(0, -8), c + Vector2(0, 9), icon_col, 3.2, true)
		else:
			# X
			draw_line(c + Vector2(-7, -7), c + Vector2(7, 7), icon_col, 3.2, true)
			draw_line(c + Vector2(-7, 7), c + Vector2(7, -7), icon_col, 3.2, true)
		# 文字標籤（標題＋價錢／狀態）
		var title: String = str(act["title"])
		var sub: String = str(act["sub"])
		var pw: float = maxf(_text_w(title, 11), _text_w(sub, 10)) + 16.0
		var ph: float = 32.0 if sub != "" else 20.0
		var px: float = clampf(c.x - pw * 0.5, 4.0, float(GameData.VIEW_W) - pw - 4.0)
		var pill := Rect2(px, c.y + r + 5.0, pw, ph)
		_b01_panel(pill, 9.0, B01_CARD, col.darkened(0.1) if enabled else B01_SHADOW, 2.0, true)
		_text_center_in(title, pill, pill.position.y + 13.0, 11, B01_INK if enabled else B01_MUTED)
		if sub != "":
			_text_center_in(sub, pill, pill.position.y + 26.0, 10, (B01_GOOD if is_up else B01_GOLDY) if enabled else B01_MUTED)


func _monster_at(pos: Vector2):
	if sim == null or screen != SCREEN_BATTLE or overlay != "" or tutorial_active:
		return null
	if pos.x < 0.0 or pos.x > float(GameData.VIEW_W):
		return null
	if pos.y < float(GameData.LANE_Y) or pos.y > float(GameData.LANE_Y + GameData.LANE_H):
		return null
	var viewer: String = _human_id()
	var best = null
	var best_d: float = INF
	for m in sim.state.monsters:
		if not m.alive or m.lane != active_lane or m.spawn_delay > 0.0:
			continue
		if not sim.is_visible_to(m, viewer):
			continue
		var def: Dictionary = GameData.MONSTERS.get(m.type, {})
		if def.is_empty():
			continue
		var p: Vector2 = battle_view.lane_px(m.x, m.y) - Vector2(camera_x, 0.0)
		var r: float = float(GameData.MONSTER_RADIUS.get(m.type, 12.0))
		var cy: float = p.y
		if (def.get("traits", []) as Array).has("flying"):
			cy -= r * 1.25
		var d: float = Vector2(pos.x - p.x, pos.y - cy).length()
		if d <= r + 8.0 and d < best_d:
			best_d = d
			best = m
	return best


func _selected_monster():
	if sim == null or screen != SCREEN_BATTLE or selected_monster_id < 0:
		return null
	for m in sim.state.monsters:
		if int(m.id) != selected_monster_id:
			continue
		if not m.alive or m.lane != active_lane or m.spawn_delay > 0.0:
			return null
		if not sim.is_visible_to(m, _human_id()):
			return null
		return m
	return null


func _monster_panel_lines(m, inner_w: float) -> Array:
	var def: Dictionary = GameData.MONSTERS.get(m.type, {})
	var traits: Array = def.get("traits", [])
	var team: Color = GameData.faction_color(m.owner)
	var owner_txt: String = "你" if m.owner == _human_id() else GameData.faction_name(m.owner)
	var now: float = float(sim.state.t)
	var lines: Array = []
	# 標題
	lines.append({"t": "%s · Lv.%d · %s" % [str(def.get("name", m.type)), int(m.level), GameData.stars_text(int(m.star))], "c": team.darkened(0.2), "sz": 13, "gap": 3.0})
	lines.append({"t": "陣營：%s" % owner_txt, "c": GameData.COL_MUTED, "sz": 10, "gap": 6.0})
	# 屬性
	var hp_txt: String = "HP %d／%d" % [int(ceil(m.hp)), int(ceil(m.max_hp))]
	if m.max_shield > 0.0:
		hp_txt += " · 護盾 %d／%d" % [int(ceil(m.shield)), int(ceil(m.max_shield))]
	lines.append({"t": hp_txt, "c": GameData.COL_TEXT, "sz": 11, "gap": 2.0})
	var armor_now: float = sim._effective_armor(m)
	var armor_base: float = float(GameData.monster_armor_of(m.type, m.level)) + float(m.armor_bonus)
	var armor_txt: String = "護甲 %s" % _fmt_num(armor_now)
	if absf(armor_now - armor_base) > 0.01:
		armor_txt += "（基礎 %s）" % _fmt_num(armor_base)
	lines.append({"t": armor_txt, "c": GameData.COL_TEXT, "sz": 11, "gap": 2.0})
	var speed_now: float = GameData.monster_speed_of(m.type, m.level) * float(m.speed_mult)
	var speed_txt: String = "速度 %s 格／s" % _fmt_num(speed_now)
	if now < m.slow_until and not traits.has("unslowable"):
		speed_txt += " · 緩速 −%d%%" % int(round(clampf(m.slow_pct, 0.0, 1.0) * 100.0))
	lines.append({"t": speed_txt, "c": GameData.COL_TEXT, "sz": 11, "gap": 2.0})
	var bounty: int = int(round(float(def["bounty"]) * float(m.bounty_scale)))
	var leak: int = int(def["leak_damage"]) + int(m.leak_bonus)
	lines.append({"t": "賞金 %d · 漏怪 −%d 生命" % [bounty, leak], "c": GameData.COL_GOLD, "sz": 11, "gap": 4.0})
	# 狀態
	var status: Array = []
	if now < m.stun_until:
		status.append("暈眩 %.1fs" % (m.stun_until - now))
	if now < m.poison_until and m.poison_dps > 0.0:
		status.append("中毒 %d／s（%.1fs）" % [int(round(m.poison_dps)), m.poison_until - now])
	if now < m.marked_until and m.marked_vuln > 0.0:
		status.append("標記 易傷 +%d%%" % int(round(m.marked_vuln * 100.0)))
	if now < m.shred_until and m.shred_flat > 0.0:
		status.append("破甲 −%s" % _fmt_num(m.shred_flat))
	if now < m.invuln_until:
		status.append("無敵")
	if def.has("berserk") and m.max_hp > 0.0 and m.hp <= m.max_hp * float(def["berserk"]["hp_pct"]):
		status.append("狂暴 移速 +%d%%" % int(round(float(def["berserk"]["speed_pct"]) * 100.0)))
	if traits.has("siege") and int(m.target_tower_id) >= 0:
		status.append("拆塔中")
	if not status.is_empty():
		lines.append({"t": "狀態：" + "、".join(PackedStringArray(status)), "c": GameData.COL_WARN, "sz": 11, "gap": 4.0})
	# 特性
	for trait_id in traits:
		if GameData.TRAIT_TEXT.has(trait_id):
			for wl in _wrap_text(str(GameData.TRAIT_TEXT[trait_id]), inner_w, 10):
				lines.append({"t": str(wl), "c": B01_INK2, "sz": 10, "gap": 1.0})
	# Lv3／Lv5 效果（已生效高亮，未到等級灰色預覽）
	var lv3: Dictionary = GameData.level_effect(m.type, 3)
	if not lv3.is_empty():
		var l3_txt: String = "Lv3：%s" % str(lv3.get("text", ""))
		var l3_col: Color = GameData.COL_GOOD if int(m.level) >= 3 else GameData.COL_MUTED
		for wl in _wrap_text(l3_txt, inner_w, 10):
			lines.append({"t": str(wl), "c": l3_col, "sz": 10, "gap": 1.0})
	var lv5: Dictionary = GameData.level_effect(m.type, 5)
	if not lv5.is_empty():
		var l5_txt: String = "Lv5（5★）：%s" % str(lv5.get("text", ""))
		var l5_col: Color = GameData.COL_GOOD if int(m.level) >= 5 else GameData.COL_MUTED
		for wl in _wrap_text(l5_txt, inner_w, 10):
			lines.append({"t": str(wl), "c": l5_col, "sz": 10, "gap": 1.0})
	return lines


func _monster_card_panel_lines(cid: String, lv: int, star: int, inner_w: float) -> Array:
	var def: Dictionary = GameData.MONSTERS.get(cid, {})
	var human = _human()
	var traits: Array = def.get("traits", [])
	var tier_id: String = GameData.monster_tier(cid)
	var tcol: Color = GameData.tier_color(tier_id)
	var max_lv: int = GameData.player_max_level(human, "monster", cid) if human != null else 5
	var cnt: int = GameData.monster_count(cid)
	var unit: int = GameData.monster_unit_cost(cid)
	var total: int = GameData.monster_total_cost(cid)
	var lines: Array = []
	lines.append({"t": "%s · %s階 · Lv.%d · %s" % [str(def.get("name", cid)), GameData.tier_name(tier_id), lv, GameData.stars_text(star)], "c": tcol.darkened(0.22), "sz": 13, "gap": 3.0})
	lines.append({"t": "每次派出：%d 隻 × %d 資 ＝ %d 資 · 收入 +%d" % [cnt, unit, total, int(def.get("income_gain", 0))], "c": GameData.COL_MUTED, "sz": 10, "gap": 6.0})
	var hp: float = GameData.monster_max_hp_of(human, cid, lv) if human != null else float(def.get("hp", 0.0))
	lines.append({"t": "每隻 HP %d · 護甲 %s · 速度 %s 格／s" % [int(ceil(hp)), _fmt_num(GameData.monster_armor_of(cid, lv)), _fmt_num(GameData.monster_speed_of(cid, lv))], "c": GameData.COL_TEXT, "sz": 11, "gap": 2.0})
	lines.append({"t": "擊殺賞金 %d · 漏怪 −%d 生命" % [int(def.get("bounty", 0)), int(def.get("leak_damage", 0))], "c": GameData.COL_GOLD, "sz": 11, "gap": 4.0})
	for trait_id in traits:
		if GameData.TRAIT_TEXT.has(trait_id):
			for wl in _wrap_text(str(GameData.TRAIT_TEXT[trait_id]), inner_w, 10):
				lines.append({"t": str(wl), "c": B01_INK2, "sz": 10, "gap": 1.0})
	var lv3: Dictionary = GameData.level_effect(cid, 3)
	if not lv3.is_empty():
		var l3_txt: String = "Lv3：%s" % str(lv3.get("text", ""))
		var l3_col: Color = GameData.COL_GOOD if lv >= 3 else GameData.COL_MUTED
		for wl in _wrap_text(l3_txt, inner_w, 10):
			lines.append({"t": str(wl), "c": l3_col, "sz": 10, "gap": 1.0})
	var lv5: Dictionary = GameData.level_effect(cid, 5)
	if not lv5.is_empty():
		var l5_txt: String = "Lv5（5★）：%s" % str(lv5.get("text", ""))
		var l5_col: Color = GameData.COL_GOOD if lv >= 5 else GameData.COL_MUTED
		for wl in _wrap_text(l5_txt, inner_w, 10):
			lines.append({"t": str(wl), "c": l5_col, "sz": 10, "gap": 1.0})
	if lv < max_lv:
		var up_cost: int = GameData.monster_upgrade_cost(cid, lv + 1)
		lines.append({"t": "撳卡牌「＋」升級：Lv.%d → Lv.%d（%d 資）" % [lv, lv + 1, up_cost], "c": GameData.COL_TEXT, "sz": 10, "gap": 1.0})
	else:
		lines.append({"t": "已達最高等級 Lv.%d" % lv, "c": GameData.COL_MUTED, "sz": 10, "gap": 1.0})
	return lines


func _info_lines_height(lines: Array, pad: float) -> float:
	var h: float = pad * 2.0
	for ln in lines:
		h += float(ln["sz"]) + 4.0 + float(ln["gap"])
	return h


func _draw_info_lines(lines: Array, px: float, py: float, W: float, border_col: Color) -> void:
	var pad: float = 10.0
	var h: float = _info_lines_height(lines, pad)
	_b01_panel(Rect2(px, py, W, h), 12.0, Color("#fffaf0"), _b01_from_theme(border_col), 2.4, true)
	var y: float = py + pad
	for ln in lines:
		var sz: int = int(ln["sz"])
		y += float(sz)
		_text(str(ln["t"]), px + pad, y, sz, _b01_from_theme(ln["c"]))
		y += 4.0 + float(ln["gap"])


func _draw_monster_tooltip() -> void:
	if sim == null or screen != SCREEN_BATTLE or overlay != "" or tutorial_active:
		return
	var W: float = 340.0
	var pad: float = 10.0
	var inner_w: float = W - pad * 2.0
	var min_y: float = float(GameData.LANE_Y) + 4.0
	var max_y: float = float(GameData.LANE_Y + GameData.LANE_H) - 4.0
	var max_x: float = float(GameData.VIEW_W) - W - 6.0
	# 1) 放怪面板（右下角怪獸卡）滑鼠停留 → 完整屬性面板，錨定卡牌上方
	var hc: Dictionary = _hover_card_info()
	if str(hc.get("kind", "")) == "monster":
		var p = _human()
		if p != null:
			var cid: String = str(hc["id"])
			var idx: int = p.monster_cards.find(cid)
			if idx >= 0:
				var card_rect: Rect2 = _monster_card_rect(idx)
				var lv: int = int(p.monster_levels.get(cid, 1))
				var star: int = meta.get_stars(cid)
				var lines: Array = _monster_card_panel_lines(cid, lv, star, inner_w)
				var h: float = _info_lines_height(lines, pad)
				var px: float = clampf(card_rect.position.x + card_rect.size.x * 0.5 - W * 0.5, 6.0, max_x)
				var py: float = clampf(card_rect.position.y - h - 8.0, min_y, maxf(min_y, max_y - h))
				_draw_info_lines(lines, px, py, W, GameData.tier_color(GameData.monster_tier(cid)).darkened(0.1))
				return
	# 2) 場上點擊揀中嘅怪獸 → 錨定怪獸位置
	var m = _selected_monster()
	if m == null:
		return
	var def: Dictionary = GameData.MONSTERS.get(m.type, {})
	var traits: Array = def.get("traits", [])
	var team: Color = GameData.faction_color(m.owner)
	var mp: Vector2 = battle_view.lane_px(m.x, m.y) - Vector2(camera_x, 0.0)
	var r: float = float(GameData.MONSTER_RADIUS.get(m.type, 12.0))
	var cy: float = mp.y
	if traits.has("flying"):
		cy -= r * 1.25
	# 選中圈（金色脈動）
	var pulse: float = 0.5 + 0.5 * sin(anim_time * 4.0)
	draw_arc(Vector2(mp.x, cy), r + 7.0, 0.0, TAU, 32, Color(B01_GOLD, 0.55 + 0.35 * pulse), 2.4, true)
	var lines: Array = _monster_panel_lines(m, inner_w)
	var h: float = _info_lines_height(lines, pad)
	var px: float = mp.x + r + 26.0
	if px + W > float(GameData.VIEW_W) - 6.0:
		px = mp.x - r - 26.0 - W
	px = clampf(px, 6.0, max_x)
	var py: float = clampf(cy - h * 0.5, min_y, maxf(min_y, max_y - h))
	_draw_info_lines(lines, px, py, W, team.darkened(0.12))


func _income_timer_rect() -> Rect2:
	# 下次收入倒數：緊接「收入」文字後面。
	return Rect2(752, 11, 148, 18)


func _wave_panel_rect() -> Rect2:
	# 波數條：右上角、用時下面（忌廉圓角底，避免同地圖／塔疊埋睇唔清）。
	return Rect2(1434, 48, 156, 30)


func _draw_topbar() -> void:
	_b01_grad_v(Rect2(0, 0, float(GameData.CANVAS_W), float(GameData.TOP_H)), B01_BAR1, B01_BAR2)
	draw_rect(Rect2(0, float(GameData.TOP_H) - 4.0, float(GameData.CANVAS_W), 4.0), B01_INK)
	for i in range(4):
		_draw_faction_tab(i)
	_draw_resources()


func _draw_faction_tab(i: int) -> void:
	var rect: Rect2 = _faction_rect(i)
	var f: Dictionary = GameData.FACTIONS[i]
	var col: Color = f["color"]
	var dark: Color = f["dark"]
	var p = null
	if sim != null and i < sim.state.players.size():
		p = sim.state.players[i]
	var alive: bool = p != null and p.alive
	var hovered: bool = rect.has_point(hover_pos)
	var active: bool = active_lane == i
	var tab_fills: Array = [Color("#ffd6da"), Color("#c9e9fa"), Color("#c8f0d6"), Color("#ffe1bd")]
	var tab_subs: Array = [Color("#6a5670"), Color("#3a5870"), Color("#2f6a4a"), Color("#7a5320")]
	var face: Color = tab_fills[i % 4]
	if not alive:
		face = Color("#e3d7cb")
	elif hovered:
		face = face.lightened(0.28)
	if hovered:
		_b01_fill(Rect2(rect.position.x, rect.position.y + 2.0, rect.size.x, rect.size.y), 17.0, Color(B01_SHADOW, 0.4))
	_b01_fill(rect, 17.0, face)
	_b01_stroke(rect.grow(-1.3), 15.8, B01_INK, 2.6 if active else 2.2)
	var ex: float = rect.position.x + 18.0
	var ey: float = rect.position.y + 17.0
	draw_circle(Vector2(ex, ey), 12.5, B01_INK)
	draw_circle(Vector2(ex, ey), 10.8, dark if alive else Color("#a89890"))
	var fname: String = str(f["name"])
	_text_center_at(fname.substr(0, 1), ex, ey + 5.0, 14, B01_CARD)
	var name_txt: String = fname
	if i == my_lane:
		name_txt += "（你）"
	_text(_fit_text(name_txt, 86.0, 14), rect.position.x + 34.0, rect.position.y + 15.0, 14, B01_INK if alive else B01_MUTED)
	var sub: String = ""
	var sub_col: Color = tab_subs[i % 4]
	if p == null or not alive:
		sub = "已淘汰"
		sub_col = B01_RED
	elif i == my_lane:
		sub = "HP %d・資 %d" % [int(ceil(p.hp)), int(p.gold)]
	else:
		var diff_lab: String = str(GameData.DIFFICULTY_LABELS.get(str(p.difficulty), ""))
		if diff_lab == "":
			diff_lab = "AI" if bool(p.is_ai) else "玩家"
		sub = "%s・HP %d" % [diff_lab, int(ceil(p.hp))]
	_text(_fit_text(sub, 88.0, 12), rect.position.x + 34.0, rect.position.y + 30.0, 12, sub_col)
	if active:
		_b01_sparkle(Vector2(rect.end.x - 10.0, rect.position.y + 9.0), 4.2, col)
	if p != null and not alive:
		_b01_fill(rect, 17.0, Color(0.98, 0.94, 0.88, 0.55))


func _draw_resources() -> void:
	var p = _human()
	if p == null:
		return
	_b01_fill(Rect2(541, 8, 3, 28), 1.5, Color("#e0c39c"))
	# 金幣
	var cc := Vector2(556, 22)
	draw_circle(cc + Vector2(0, 2.0), 11.0, Color(B01_SHADOW, 0.4))
	draw_circle(cc, 11.0, Color("#ffd166"))
	draw_arc(cc, 11.0, 0.0, TAU, 32, B01_INK, 2.2, true)
	draw_arc(cc, 6.5, 0.0, TAU, 24, Color(B01_CARD, 0.7), 2.0, true)
	_b01_sparkle(cc, 4.6, Color(B01_CARD, 0.9))
	_text("資 %d" % int(p.gold), 572, 28, 17, B01_INK)
	var interval: float = sim.next_income_interval()
	_text("收入 +%d／%ds" % [int(sim.income_per_tick(p)), int(interval)], 646, 28, 13, B01_GOOD)
	if bool(sim.state.fast_income):
		var pill := Rect2(1026, 11, 34, 22)
		_b01_fill(pill, 11.0, Color("#ffd166"))
		_b01_stroke(pill.grow(-1.0), 10.0, B01_INK, 2.0)
		_text_center_in("×2", pill, pill.position.y + 16, 13, Color("#7a5320"))
	_text("生命 %d／%d" % [int(ceil(p.hp)), int(GameData.START_HP)], 916, 28, 14, B01_RED)
	var t_now: float = float(sim.state.t)
	var next_in: float = maxf(0.0, float(sim.state.next_income_at) - t_now)
	var txt_col: Color = B01_INK2
	if next_in <= 3.0:
		var pulse: float = 0.5 + 0.5 * sin(anim_time * 10.0)
		txt_col = B01_INK2.lerp(B01_RED, pulse * 0.7)
	var timer_rect: Rect2 = _income_timer_rect()
	_text("下次收入 %.1fs" % next_in, timer_rect.position.x, 17, 13, txt_col)
	var bar := Rect2(timer_rect.position.x, 22, timer_rect.size.x, 7)
	_b01_fill(bar, 3.5, B01_TRACK)
	var frac: float = clampf(1.0 - next_in / maxf(1.0, interval), 0.0, 1.0)
	if frac > 0.01:
		_b01_fill(Rect2(bar.position.x, bar.position.y, maxf(7.0, bar.size.x * frac), bar.size.y), 3.5, B01_RED if next_in <= 3.0 else B01_ORANGE)
	var next_wave: float = maxf(0.0, float(sim.state.next_base_wave_at) - t_now)
	var wave_interval: float = float(GameData.BASE_WAVE_INTERVAL)
	if t_now < float(GameData.BASE_WAVE_FIRST) - 0.01:
		wave_interval = float(GameData.BASE_WAVE_FIRST)
	var total_waves: int = GameData.base_wave_total()
	var current_wave: int = GameData.base_wave_number(t_now)
	var next_wave_no: int = mini(total_waves, current_wave + 1)
	var wave_rect: Rect2 = _wave_panel_rect()
	_b01_panel(wave_rect, 15.0, B01_CARD, B01_INK, 2.2, true)
	var wave_label: String = "第%d波 %.1fs" % [next_wave_no, next_wave]
	var wave_col: Color = B01_INK
	if sim.is_overtime():
		wave_label = "加時・停止操作"
		wave_col = B01_RED
		next_wave = 0.0
	elif current_wave >= total_waves:
		wave_label = "已出 %d 波" % total_waves
		next_wave = 0.0
	else:
		var next_special: Dictionary = GameData.base_wave_special(next_wave_no)
		var next_tag: String = str(next_special.get("label", ""))
		if next_tag != "":
			wave_label = "第%d波 %s %.1fs" % [next_wave_no, next_tag, next_wave]
			wave_col = B01_RED if bool(next_special.get("boss", false)) else B01_ORANGE
	wave_label = _fit_text(wave_label, wave_rect.size.x - 20.0, 13)
	_text(wave_label, wave_rect.position.x + 10.0, wave_rect.position.y + 15.0, 13, wave_col)
	var wbar := Rect2(wave_rect.position.x + 10.0, wave_rect.position.y + 19.0, wave_rect.size.x - 20.0, 6)
	_b01_fill(wbar, 3.0, B01_TRACK2)
	var wfrac: float = clampf(1.0 - next_wave / maxf(1.0, wave_interval), 0.0, 1.0)
	if wfrac > 0.01:
		_b01_fill(Rect2(wbar.position.x, wbar.position.y, maxf(6.0, wbar.size.x * wfrac), wbar.size.y), 3.0, B01_RED if current_wave >= total_waves else Color("#ff7d87"))
	var remain: float = maxf(0.0, float(sim.state.time_limit) - t_now)
	var ccol: Color = B01_INK
	if sim.is_overtime():
		var pulse_ot: float = 0.5 + 0.5 * sin(anim_time * 8.0)
		ccol = B01_INK.lerp(B01_RED, 0.35 + pulse_ot * 0.65)
		_text_right("加時 %s" % _fmt_time(sim.overtime_remaining()), 1438, 30, 20, ccol)
	else:
		if remain <= float(GameData.TIME_WARN_AT):
			var pulse2: float = 0.5 + 0.5 * sin(anim_time * 8.0)
			ccol = B01_INK.lerp(B01_RED, pulse2 * 0.85)
		_text_right("剩餘 %s" % _fmt_time(remain), 1438, 30, 20, ccol)
	_text_right("用時 %s" % _fmt_time(t_now), 1592, 28, 13, B01_INK2)
	if watching:
		_text_right("觀戰中", 1592, 14, 10, B01_GOLDY)


func _draw_bottom_bar() -> void:
	_b01_grad_v(Rect2(0, 764, 1600, 136), B01_BAR1, B01_BAR2)
	draw_rect(Rect2(0, 764, 1600, 4), B01_INK)
	draw_rect(Rect2(0, 768, 1600, 6), Color(B01_SHADOW, 0.35))
	_draw_log_panel()
	_draw_minimap_panel()
	_draw_inspect_panel()
	_draw_tower_cards()
	_draw_monster_cards()


func _draw_log_panel() -> void:
	var rect := Rect2(8, 770, 314, 124)
	_b01_panel(rect, 16.0, B01_CARD, B01_INK, 2.5)
	_text("戰報", rect.position.x + 14, rect.position.y + 21, 14, B01_INK)
	var n: int = log_lines.size()
	var base_y: float = 883.0
	for i in range(n):
		var line: Dictionary = log_lines[i]
		var y: float = base_y - float(n - 1 - i) * 15.0
		var col: Color = line.get("color", B01_INK)
		_text(_fit_text(str(line.get("text", "")), 290.0, 13), rect.position.x + 12, y, 13, col)


func _draw_minimap_panel() -> void:
	var rect := Rect2(328, 770, 250, 124)
	_b01_panel(rect, 16.0, B01_CARD, B01_INK, 2.5)
	_text("戰場（撳切換／跳位）", rect.position.x + 12, rect.position.y + 21, 13, B01_INK)
	battle_view.draw_minimap(self, sim, _minimap_rect(), active_lane, anim_time, camera_x, _human_id())


func _hover_card_info() -> Dictionary:
	if sim == null or screen != SCREEN_BATTLE:
		return {}
	var p = _human()
	if p == null:
		return {}
	for i in range(p.tower_cards.size()):
		if _tower_card_rect(i).has_point(hover_pos):
			return {"kind": "tower", "id": str(p.tower_cards[i])}
	for i in range(p.monster_cards.size()):
		if _monster_card_rect(i).has_point(hover_pos):
			return {"kind": "monster", "id": str(p.monster_cards[i])}
	return {}


func _draw_inspect_panel() -> void:
	var rect := Rect2(584, 770, 200, 124)
	_b01_panel(rect, 16.0, B01_CARD, B01_INK, 2.5)
	_text("資訊", rect.position.x + 14, rect.position.y + 21, 14, B01_INK)
	var tw = _selected_tower()
	var title: String = "揀卡牌或塔睇資料"
	var title_col: Color = B01_MUTED
	var lines: Array = []
	var human = _human()
	if tw != null:
		var def: Dictionary = GameData.TOWERS.get(tw.type, {})
		var owner_name: String = "你" if tw.owner == _human_id() else GameData.faction_name(tw.owner)
		title = "%s Lv.%d · %s" % [str(def.get("name", tw.type)), int(tw.level), owner_name]
		title_col = GameData.faction_color(tw.owner).darkened(0.18)
		lines.append("生命 %d/%d" % [int(ceil(tw.hp)), int(tw.max_hp)])
		var dmg: float = sim.tower_damage(tw)
		if dmg > 0.0:
			var aa: String = "可對空" if GameData.is_anti_air(tw.type) else "只打地面"
			lines.append("傷害 %s · 射程 %s 格 · %s" % [_fmt_num(dmg), _fmt_num(sim.tower_range(tw)), aa])
		else:
			lines.append("支援塔（不攻擊）")
		var tip: Array = GameData.tower_tip(tw.type, GameData.player_card_star(sim.find_player(tw.owner), "tower", tw.type))
		if tip.size() > 4:
			lines.append(str(tip[4]))
	elif human != null:
		var hc: Dictionary = _hover_card_info()
		if not hc.is_empty():
			var cid: String = str(hc["id"])
			title_col = B01_INK
			if str(hc["kind"]) == "tower":
				title = _card_name(cid)
				var tlines: Array = GameData.tower_tip(cid, meta.get_stars(cid))
				for j in range(1, tlines.size()):
					lines.append(str(tlines[j]))
			else:
				title = _card_name(cid)
				var lv: int = int(human.monster_levels.get(cid, 1))
				var max_lv: int = GameData.player_max_level(human, "monster", cid)
				var up_cost: int = GameData.monster_upgrade_cost(cid, lv + 1)
				var mlines: Array = GameData.monster_tip(cid, lv, max_lv, meta.get_stars(cid), up_cost)
				for j in range(1, mlines.size()):
					lines.append(str(mlines[j]))
	if tw == null and lines.is_empty():
		_text(_fit_text(title, 172.0, 13), rect.position.x + 14, rect.position.y + 44, 13, B01_MUTED)
	else:
		_text(_fit_text(title, 172.0, 12), rect.position.x + 14, rect.position.y + 38, 12, title_col)
		for i in range(mini(3, lines.size())):
			_text(_fit_text(str(lines[i]), 172.0, 10), rect.position.x + 14, rect.position.y + 51 + i * 11, 10, B01_INK2)
	if tw != null and tw.owner == _human_id():
		_text(_fit_text("撳塔左右圓圈：升級／拆除", 172.0, 9), rect.position.x + 14, rect.position.y + 82, 9, B01_MUTED)
	elif tw != null:
		_text(_fit_text("對手嘅塔（你嘅塔先有選項）", 172.0, 9), rect.position.x + 14, rect.position.y + 82, 9, B01_MUTED)
	_b01_button(_help_btn_rect(), "說明", B01_BTN, B01_INK, true, 13)
	var mute_lab: String = "靜音" if not meta.muted else "開聲"
	_b01_button(_mute_btn_rect(), mute_lab, B01_BTN, B01_INK, true, 13)
	_b01_button(_restart_btn_rect(), "重開", B01_BTN, B01_INK, true, 13)


func _tier_soft(tier: String) -> Array:
	# [數量徽章底色, 文字色]
	match tier:
		"bronze":
			return [Color("#ffe9d2"), Color("#b0651f")]
		"silver":
			return [Color("#e0f2fd"), Color("#1f6a9c")]
		"gold":
			return [Color("#fff1c9"), Color("#8a6210")]
		"diamond":
			return [Color("#efe8ff"), Color("#5b46a0")]
		_:
			return [Color("#dcf6e4"), Color("#237a52")]


func _draw_tower_cards() -> void:
	var p = _human()
	if p == null:
		return
	var human_alive: bool = p.alive and str(sim.state.status) == "running"
	var in_overtime: bool = sim.is_overtime()
	var team: Color = GameData.faction_color(_human_id())
	for i in range(p.tower_cards.size()):
		var ttype: String = str(p.tower_cards[i])
		var rect: Rect2 = _tower_card_rect(i)
		var def: Dictionary = GameData.TOWERS.get(ttype, {})
		var cost: int = int(def.get("cost", 0))
		var star: int = GameData.player_card_star(p, "tower", ttype)
		var afford: bool = human_alive and not in_overtime and p.gold >= cost
		var sel: bool = selected_build == ttype and not in_overtime
		var hovered: bool = human_alive and not in_overtime and rect.has_point(hover_pos)
		var fill: Color = B01_CREAM if sel else (Color("#fff4de") if hovered else B01_CARD)
		if not afford:
			fill = Color("#f3ebe0")
		_b01_panel(rect, 10.0, fill, Color("#ff7d87") if sel else B01_INK, 2.8 if sel else 2.4, sel)
		var kb := Rect2(rect.position.x + 3, rect.position.y + 3, 20, 20)
		_b01_fill(kb, 6.0, Color("#ff8a94"))
		_b01_stroke(kb.grow(-0.9), 5.2, B01_INK, 1.8)
		_text_center_in(str(GameData.BUILD_KEY_LABELS[i]), kb, kb.position.y + 15.0, 13, B01_CARD)
		var anti_air: bool = GameData.is_anti_air(ttype)
		var has_dmg: bool = float(def.get("damage", 0.0)) > 0.0 or bool(def.get("ground_only", false))
		if anti_air or has_dmg:
			var tag := Rect2(rect.position.x + 32, rect.position.y + 3, 20, 20)
			var tag_bg: Color = Color("#d3eefc") if anti_air else B01_PEACH
			var tag_fg: Color = Color("#1f6a9c") if anti_air else Color("#b0651f")
			_b01_fill(tag, 6.0, tag_bg)
			_b01_stroke(tag.grow(-0.75), 5.25, tag_fg, 1.5)
			_text_center_in("空" if anti_air else "地", tag, tag.position.y + 15.0, 13, tag_fg)
		battle_view.draw_icon(self, Rect2(rect.position.x + 7, rect.position.y + 24, 40, 44), "tower", ttype, 1, team, anim_time, _tower_skin_for(ttype))
		var cx: float = rect.position.x + rect.size.x * 0.5
		if human_alive and in_overtime:
			_b01_fill(rect.grow(-3.0), 8.0, Color(0.98, 0.95, 0.90, 0.72))
			var lock_band := Rect2(rect.position.x + 4, rect.position.y + 36, 47, 30)
			_b01_fill(lock_band, 8.0, B01_CARD)
			_b01_stroke(lock_band.grow(-1.0), 7.0, B01_RED, 1.8)
			_text_center("加時停用", cx, rect.position.y + 55, 10, B01_RED)
		_text_center(_fit_text(str(def.get("name", "")), 51.0, 13), cx, rect.position.y + 82, 13, B01_INK if afford else B01_MUTED)
		_text_center(GameData.stars_text(star), cx, rect.position.y + 97, 12, B01_GOLD)
		_text_center("%d 資" % cost, cx, rect.position.y + 114, 13, B01_GOOD if afford else B01_RED)


func _draw_monster_cards() -> void:
	var p = _human()
	if p == null:
		return
	var human_alive: bool = p.alive and str(sim.state.status) == "running"
	var lock_left: float = sim.summon_lock_remaining()
	var in_overtime: bool = sim.is_overtime()
	var locked: bool = human_alive and (lock_left > 1e-6 or in_overtime)
	var team: Color = GameData.faction_color(_human_id())
	for i in range(p.monster_cards.size()):
		var mtype: String = str(p.monster_cards[i])
		var rect: Rect2 = _monster_card_rect(i)
		var def: Dictionary = GameData.MONSTERS.get(mtype, {})
		var total: int = GameData.monster_total_cost(mtype)
		var cnt: int = GameData.monster_count(mtype)
		var tier: String = GameData.monster_tier(mtype)
		var tcol: Color = GameData.tier_color(tier)
		var afford: bool = human_alive and not locked and p.gold >= total
		var hovered: bool = human_alive and not locked and rect.has_point(hover_pos)
		var fill: Color = Color("#fff4de") if hovered else B01_CARD
		if not afford:
			fill = Color("#f3ebe0")
		_b01_panel(rect, 10.0, fill, tcol if afford else tcol.lerp(B01_SHADOW, 0.45), 2.8, hovered)
		var kb := Rect2(rect.position.x + 3, rect.position.y + 3, 18, 18)
		_b01_fill(kb, 5.0, B01_KEY)
		_b01_stroke(kb.grow(-0.8), 4.2, B01_INK, 1.6)
		_text_center_in(str(GameData.SUMMON_KEY_LABELS[i]), kb, kb.position.y + 14.0, 13, B01_CARD)
		var soft: Array = _tier_soft(tier)
		var cb := Rect2(rect.position.x + 38, rect.position.y + 3, 32, 18)
		_b01_fill(cb, 5.0, soft[0] if afford else Color("#ece3d8"))
		_b01_stroke(cb.grow(-0.75), 4.25, tcol if afford else tcol.lerp(B01_SHADOW, 0.45), 1.5)
		_text_center_in("×%d" % cnt, cb, cb.position.y + 14.0, 13, soft[1] if afford else B01_MUTED)
		var cx: float = rect.position.x + 36
		_text_center(_fit_text(str(def.get("name", "")), 66.0, 13), cx, rect.position.y + 36, 13, B01_INK if afford else B01_MUTED)
		var lv: int = int(p.monster_levels.get(mtype, 1))
		var icon_rect := Rect2(rect.position.x + 18, rect.position.y + 38, 36, 36)
		if mtype == "ram":
			icon_rect = Rect2(rect.position.x + 11, rect.position.y + 40, 50, 41)
		battle_view.draw_icon(self, icon_rect, "monster", mtype, lv, team, anim_time)
		if locked:
			_b01_fill(rect.grow(-3.0), 8.0, Color(0.98, 0.95, 0.90, 0.72))
			var lock_band := Rect2(rect.position.x + 6, rect.position.y + 36, 60, 30)
			_b01_fill(lock_band, 8.0, B01_CARD)
			_b01_stroke(lock_band.grow(-1.0), 7.0, B01_RED, 1.8)
			if in_overtime and lock_left <= 1e-6:
				_text_center("加時停用", cx, rect.position.y + 54, 11, B01_RED)
			else:
				_text_center("未解鎖", cx, rect.position.y + 49, 11, B01_RED)
				_text_center("%.0fs 後" % ceil(lock_left), cx, rect.position.y + 62, 10, B01_INK)
		_text_center("%d 資" % total, cx, rect.position.y + 89, 13, Color("#b0651f") if afford else B01_RED)
		_text_center("收入 +%d" % int(def.get("income_gain", 0)), cx, rect.position.y + 103, 13, B01_GOOD if not locked and afford else B01_MUTED)
		var max_lv: int = GameData.player_max_level(p, "monster", mtype)
		var plus: Rect2 = _monster_plus_rect(i)
		var up_cost: int = GameData.monster_upgrade_cost(mtype, lv + 1)
		var can_up: bool = human_alive and not in_overtime and lv < max_lv
		var up_afford: bool = can_up and p.gold >= up_cost
		var pfill: Color = Color("#e3d9cd")
		var ptext: Color = B01_MUTED
		var plab: String = "+"
		if human_alive and in_overtime:
			plab = "停"
			pfill = Color("#e3d9cd")
		elif not can_up:
			plab = "滿"
			if human_alive:
				pfill = Color("#e3d9cd")
		elif up_afford:
			pfill = B01_GREEN_BTN
			ptext = B01_GREEN_INK
		else:
			pfill = Color("#cfe8c9")
			ptext = Color("#4a7a55")
		if can_up and plus.has_point(hover_pos):
			pfill = pfill.lightened(0.18)
		_b01_fill(plus, 6.0, pfill)
		_b01_stroke(plus.grow(-0.9), 5.1, B01_INK, 1.8)
		_text_center_in(plab, plus, plus.position.y + (15.0 if plab == "+" else 14.0), 16 if plab == "+" else 10, ptext)
		_text("Lv%d" % lv, rect.position.x + 5, rect.position.y + 121, 13, B01_INK2)


func _draw_tutorial() -> void:
	var texts := [
		"教學 1／3：撳 Q–Y 揀一張塔卡，再喺你條紅色賽道嘅空格左鍵起塔。A／D、拖曳或者掂邊緣可以左右移動鏡頭。",
		"教學 2／3：開局 50 秒後撳 1–6 派怪（每次出卡牌寫明嘅隻數），佢哋會行去順時針下一個營地，同時增加收入。",
		"教學 3／3：左鍵揀塔，塔左右會彈出升級／拆除圓圈（亦可用 U／X）；撳場上怪獸打開屬性面板，滑鼠停留右下角怪獸卡睇完整屬性。F3 熱圖，Space 暫停。準備好就撳「開始」！",
	]
	var idx: int = clampi(tutorial_step, 0, 2)
	var rect: Rect2 = _tutorial_banner_rect()
	_b01_panel(rect, 16.0, B01_CARD, B01_INK, 2.5, true)
	var lines: Array = _wrap_text(str(texts[idx]), 404.0, 12)
	var y: float = rect.position.y + 24.0
	for ln in lines:
		_text(str(ln), rect.position.x + 14.0, y, 12, B01_INK)
		y += 17.0
	var label: String = "開始" if idx >= 2 else "下一步"
	_b01_button(_tutorial_next_rect(), label, B01_GREEN_BTN, B01_GREEN_INK, true, 13)
	_b01_button(_tutorial_skip_rect(), "略過", B01_BTN, B01_INK, true, 12)


# ---------------------------------------------------------------------------
# 收藏
# ---------------------------------------------------------------------------
func _draw_collection() -> void:
	var theme_id: String = meta.equipped_cosmetic("theme")
	var mtheme: String = ""
	if theme_id == "theme_night":
		mtheme = "night"
	elif theme_id == "theme_dawn":
		mtheme = "dawn"
	_meta_bg(mtheme)
	var counts: Dictionary = _collection_counts()
	var unlockable_n: int = int(counts["unlockable"])
	var ready_n: int = int(counts["ready"])
	var chest_n: int = meta.chests()
	_meta_header("卡牌收藏", "已解鎖 %d／%d · 可升星 %d · 可解鎖 %d" % [int(counts["unlocked"]), GameData.ALL_CARD_IDS.size(), ready_n, unlockable_n], mtheme, 68.0)
	_draw_silver_chip(_collection_silver_chip_rect())
	_draw_gem_chip(_collection_gem_chip_rect())
	# 寶箱 chip（唔可點）
	var chest_chip: Rect2 = _collection_chest_chip_rect()
	_clay_panel(chest_chip, 20.0, M_CREAM, M_BORDER_SOFT, 1.6, false)
	_clay_icon("chest", Vector2(chest_chip.position.x + 24.0, chest_chip.position.y + 20.0), 22.0, M_INK)
	_text("寶箱 ×%d" % chest_n, chest_chip.position.x + 44.0, chest_chip.position.y + 25.0, 15, M_INK if chest_n > 0 else M_MUTED)
	# 開寶箱主 CTA（disabled 都收 click → toast）
	if chest_n > 0:
		_clay_button(_collection_open_rect(), "開寶箱（Space）", "gold", true, 16, "chest")
	else:
		_clay_button(_collection_open_rect(), "寶箱 ×0", "gold", false, 16, "chest")
	_clay_button(_collection_back_rect(), "返回（Esc）", "secondary", true, 14, "arrow_left")
	# Toolbar：分類 chips
	_text("篩選", 68, 103, 12, M_MUTED)
	for k in range(COLLECTION_FILTERS.size()):
		var fid: String = str(COLLECTION_FILTERS[k][0])
		var flab: String = str(COLLECTION_FILTERS[k][1])
		_clay_chip(_collection_filter_rect(k), flab, collection_filter == fid)
	_draw_quick_chip(_collection_unlockable_rect(), "可解鎖 %d" % unlockable_n, collection_filter == UNLOCKABLE_FILTER, unlockable_n > 0, COL_UNLOCK)
	_draw_quick_chip(_collection_ready_rect(), "可升星 %d" % ready_n, collection_filter == READY_FILTER, ready_n > 0, GameData.COL_GOLD)
	var ids: Array = _collection_filtered_ids()
	var silver_short_n: int = int(counts.get("silver_short", 0))
	var sum_line: String = "顯示 %d／32 張 · 已解鎖 %d · 可解鎖 %d · 可升星 %d · 5★ %d" % [ids.size(), int(counts["unlocked"]), unlockable_n, ready_n, int(counts["max"])]
	if silver_short_n > 0:
		sum_line += " · 銀幣差 %d" % silver_short_n
	_text(_fit_text(sum_line, 1180.0, 12), 68, 136, 12, M_INK2)
	_draw_universal_row(1532, 136)
	for i in range(ids.size()):
		var cid: String = str(ids[i])
		_draw_collection_card(i, _card_kind(cid), cid)
	if ids.is_empty():
		_draw_collection_empty()
	elif ids.size() <= 4:
		_draw_collection_summary(ids.size())
	_draw_collection_dock()

func _draw_silver_icon(center: Vector2, r: float) -> void:
	_clay_icon("silver", center, r * 2.3, M_INK2)

func _draw_gem_icon(center: Vector2, r: float) -> void:
	_clay_icon("gem", center, r * 2.3, M_INK2)

func _draw_silver_chip(rect: Rect2) -> void:
	_clay_panel(rect, rect.size.y * 0.5, M_CREAM, M_BORDER_SOFT, 1.6, false)
	var cy: float = rect.position.y + rect.size.y * 0.5
	_draw_silver_icon(Vector2(rect.position.x + 20.0, cy), 8.0)
	_text_right(_fmt_thousands(meta.get_silver()), rect.position.x + rect.size.x - 14.0, cy + 5.0, 14, M_INK)

func _draw_gem_chip(rect: Rect2) -> void:
	_clay_panel(rect, rect.size.y * 0.5, M_CREAM, M_BORDER_SOFT, 1.6, false)
	var cy: float = rect.position.y + rect.size.y * 0.5
	_draw_gem_icon(Vector2(rect.position.x + 20.0, cy), 8.0)
	_text_right(str(meta.get_gems()), rect.position.x + rect.size.x - 14.0, cy + 5.0, 14, M_INK)

func _draw_chest_glyph(rect: Rect2) -> void:
	_clay_icon("chest", rect.get_center(), minf(rect.size.x, rect.size.y) * 1.05, M_INK)

func _draw_quick_chip(rect: Rect2, label: String, on: bool, enabled: bool, accent: Color) -> void:
	var tone: String = "info" if accent == COL_UNLOCK else "gold"
	var icon: String = "spark" if accent == COL_UNLOCK else "star"
	_clay_chip(rect, label, on, icon, "", enabled or on, false, tone)

func _draw_card_action_btn(rect: Rect2, label: String, state: String, size: int) -> void:
	var kind: String = "secondary"
	var enabled: bool = false
	if state == "unlockable" or state == "ready":
		kind = "gold"
		enabled = true
	_clay_button(rect, label, kind, enabled, size)

func _collection_is_new(card_id: String) -> bool:
	for item in collection_reveal:
		if str((item as Dictionary).get("card_id", "")) == card_id:
			return true
	return false


func _collection_state_chip(r: Rect2, label: String, icon: String, fill: Color, tcol: Color, border: Color) -> void:
	var rad: float = r.size.y * 0.5
	_b01_fill(r, rad, fill)
	_b01_stroke(r.grow(-1.0), maxf(0.0, rad - 1.0), border, 1.6)
	var cy: float = r.position.y + r.size.y * 0.5
	var isize: float = 12.0
	var gap: float = 5.0
	var tw: float = _text_w(label, 12)
	var x0: float = r.position.x + (r.size.x - (isize + gap + tw)) * 0.5
	_clay_icon(icon, Vector2(x0 + isize * 0.5, cy), isize, tcol)
	_text(label, x0 + isize + gap, cy + 12.0 * 0.36, 12, tcol)


func _draw_collection_card(i: int, kind: String, card_id: String) -> void:
	var rect: Rect2 = _collection_card_rect(i)
	var def: Dictionary = GameData.TOWERS[card_id] if kind == "tower" else GameData.MONSTERS[card_id]
	var state: String = _card_state(card_id)
	var stars: int = meta.get_stars(card_id)
	var shards: int = meta.get_shards(card_id)
	var tier_id: String = GameData.card_tier(card_id)
	var tier_col: Color = GameData.tier_color(tier_id)
	var accent: Color = GameData.card_kind_color(card_id)
	var hovered: bool = rect.has_point(hover_pos)
	var selected: bool = collection_selected == card_id
	var is_new: bool = _collection_is_new(card_id)
	var locked: bool = state == "locked"
	var is_max: bool = state == "max"
	var ready: bool = state == "ready"
	var unlockable: bool = state == "unlockable" or state == "silver_short"
	var card_state: String = "normal"
	if locked:
		card_state = "locked"
	elif ready:
		card_state = "ready"
	elif unlockable:
		card_state = "unlockable"
	elif is_max:
		card_state = "max"
	if selected:
		card_state = "selected"
	if is_new:
		_b01_stroke(rect.grow(1.5), 15.5, Color("#5fd39a"), 3.0)
	if hovered:
		_clay_card(rect, "hover")
		if selected:
			_b01_stroke(rect.grow(1.5), 15.5, M_GOLD, 3.0)
	else:
		_clay_card(rect, card_state)
	var dy: float = rect.position.y + (-2.0 if hovered else 0.0)
	var dx: float = rect.position.x
	# 陣營色方形 + icon
	var tile := Rect2(dx + 12.0, dy + 10.0, 56.0, 56.0)
	_b01_fill(tile, 12.0, Color("#efe6da") if locked else Color(accent, 0.88))
	_b01_stroke(tile.grow(-1.0), 11.0, M_BORDER_MUTED if locked else M_BORDER, 2.0)
	var art_kind: String = "tower" if kind == "tower" else "monster"
	battle_view.draw_icon(self, Rect2(tile.position.x + 8.0, tile.position.y + 8.0, 40.0, 40.0), art_kind, card_id, maxi(1, stars), Color("#c9bba9") if locked else accent.lightened(0.25), anim_time, _tower_skin_for(card_id))
	# 階級點（右上）
	draw_circle(Vector2(dx + 151.0, dy + 16.0), 5.5, M_TRACK if locked else tier_col)
	draw_arc(Vector2(dx + 151.0, dy + 16.0), 5.5, 0.0, TAU, 16, M_BORDER_MUTED if locked else M_BORDER, 1.5, true)
	# 名
	var flying: bool = kind == "monster" and GameData.is_flying(card_id)
	var name_str: String = str(def["name"])
	var nm: String = "%s · 飛行" % name_str if flying else name_str
	_text(_fit_text(nm, 152.0, 14), dx + 12.0, dy + 88.0, 14, M_MUTED if locked else M_INK)
	# 5 星（12px）
	var next_star_index: int = stars if ready else -1
	for s in range(GameData.MAX_STARS):
		var scol: Color = M_TRACK
		if not locked:
			if s < stars:
				scol = M_GOLD
			elif s == next_star_index:
				scol = M_GOLD_HOVER
		_text("★", dx + 12.0 + float(s) * 12.0, dy + 106.0, 12, scol)
	# 右邊：碎片進度／鎖
	if locked:
		_clay_icon("lock", Vector2(dx + 151.0, dy + 100.0), 18.0, M_MUTED)
		_text_right("%d／%d" % [shards, GameData.card_unlock_cost(card_id)], dx + 138.0, dy + 105.0, 11, M_MUTED)
	elif is_max:
		_text_right("已滿星", dx + 164.0, dy + 105.0, 12, M_GOOD)
	else:
		var cost_n: int = GameData.card_unlock_cost(card_id) if not meta.is_unlocked(card_id) else GameData.star_shard_cost(card_id, stars + 1)
		_text_right("%d／%d" % [shards, cost_n], dx + 164.0, dy + 105.0, 11, M_INK2)
	# 底部狀態 chip（click 目標係 _collection_star_rect(i)）
	if not locked:
		var chip_r := Rect2(dx + 8.0, dy + 121.0, rect.size.x - 16.0, 22.0)
		if ready:
			_collection_state_chip(chip_r, "可升星", "star", Color("#ffd166"), M_INK, M_GOLD_PRESS)
		elif state == "unlockable":
			_collection_state_chip(chip_r, "可解鎖 ↑", "spark", M_SKY, M_INK, M_SKY_LINE)
		elif state == "silver_short":
			var short_n: int = int(meta.can_unlock(card_id).get("short", 0)) if not meta.is_unlocked(card_id) else int(meta.can_star_up(card_id).get("short", 0))
			_collection_state_chip(chip_r, "銀幣差 %d" % short_n, "silver", M_SKY, M_INK, M_SKY_LINE)
		elif is_max:
			_collection_state_chip(chip_r, "5★ 已滿星", "star", M_MINT, M_GREEN_INK, M_GOOD)
	if is_new:
		var nrect := Rect2(dx + 6.0, dy + 6.0, 36.0, 16.0)
		_b01_fill(nrect, 8.0, M_GOOD)
		_text_center_in("NEW", nrect, nrect.position.y + 12.0, 9, M_CARD)

func _draw_collection_summary(n: int) -> void:
	var rect: Rect2 = _collection_summary_rect(n)
	var accent: Color = M_GOLD_DEEP
	var title: String = ""
	var line1: String = ""
	var line2: String = ""
	var counts: Dictionary = _collection_counts()
	if collection_filter == READY_FILTER:
		accent = M_GOLD_DEEP
		title = "可升星卡牌 · %d 種" % int(counts["ready"])
		line1 = "撳「升星」會先開確認小窗（原始碎片＋同階同類碎片：塔／怪）"
		line2 = "升星後數值提升；3★ 解鎖局內 Lv4、5★ 解鎖局內 Lv5"
	elif collection_filter == UNLOCKABLE_FILTER:
		accent = Color("#1f5f8f")
		title = "可解鎖卡牌 · %d 種" % int(counts["unlockable"])
		line1 = "撳「解鎖」會開確認小窗（只用該卡原始碎片）"
		line2 = "解鎖後 1★；塔／怪碎片（升星用）唔可以用嚟解鎖"
	elif collection_filter != "all" and collection_filter != "tower":
		accent = GameData.tier_color(collection_filter).darkened(0.35)
		var ids: Array = _collection_filtered_ids()
		var upgrade_n: int = 0
		var max_n: int = 0
		for cid in ids:
			var cs: String = _card_state(str(cid))
			if cs == "ready":
				upgrade_n += 1
			if cs == "max":
				max_n += 1
		var step: int = int(GameData.tier_def(collection_filter).get("star_shards_step", 10))
		title = "%s怪獸 · %d 種" % [GameData.tier_name(collection_filter), ids.size()]
		line1 = "寶箱權重 %d · 解鎖 %d · 升星 %d／%d／%d／%d 碎片" % [int(GameData.tier_def(collection_filter).get("weight", 0)), int(GameData.tier_def(collection_filter).get("unlock_cost", 0)), step, step * 2, step * 3, step * 4]
		line2 = "此階可升星 %d 種 · 5★ %d 種" % [upgrade_n, max_n]
	else:
		return
	_clay_panel(rect, 16.0, M_CREAM, M_BORDER_SOFT, 1.8, true)
	_b01_fill(Rect2(rect.position.x + 12.0, rect.position.y + 12.0, 4.0, rect.size.y - 24.0), 2.0, accent)
	_text(title, rect.position.x + 24.0, rect.position.y + 24.0, 14, accent)
	_text(_fit_text(line1, rect.size.x - 48.0, 12), rect.position.x + 24.0, rect.position.y + 44.0, 12, M_INK2)
	_text(_fit_text(line2, rect.size.x - 48.0, 11), rect.position.x + 24.0, rect.position.y + 62.0, 11, M_MUTED)

func _draw_collection_empty() -> void:
	var rect: Rect2 = _collection_empty_panel_rect()
	var counts: Dictionary = _collection_counts()
	var icon: String = "info"
	var title: String = "呢個篩選冇卡"
	var line1: String = "試下清除篩選，或者去開寶箱儲碎片。"
	var cta: String = "清除篩選"
	if collection_filter == READY_FILTER:
		icon = "star"
		title = "而家冇卡可以升星"
		line1 = "開寶箱儲多啲碎片；原始唔夠可以用同階同類碎片（塔／怪）補足。"
		cta = "睇全部卡"
	elif collection_filter == UNLOCKABLE_FILTER:
		icon = "spark"
		title = "而家冇卡可以解鎖"
		if int(counts["unlocked"]) >= GameData.ALL_CARD_IDS.size():
			line1 = "全部 32 張卡已解鎖！"
		else:
			line1 = "開寶箱儲原始碎片，夠數就可以解鎖。"
		cta = "睇全部卡"
	_clay_panel(rect, 20.0, M_CREAM, M_BORDER_SOFT, 2.0, true)
	var cx: float = rect.position.x + rect.size.x * 0.5
	if icon == "info":
		_clay_icon("info", Vector2(cx, rect.position.y + 30.0), 28.0, M_INK2)
	else:
		_clay_icon(icon, Vector2(cx, rect.position.y + 30.0), 28.0, M_GOLD)
	_text_center(title, cx, rect.position.y + 66.0, 18, M_INK)
	_text_center(_fit_text(line1, rect.size.x - 48.0, 13), cx, rect.position.y + 88.0, 13, M_INK2)
	_clay_button(_collection_empty_cta_rect(), cta, "secondary", true, 15)

func _draw_collection_dock() -> void:
	var dock: Rect2 = _collection_dock_rect()
	_clay_panel(dock, 20.0, M_CREAM, M_BORDER_SOFT, 2.0, true)
	if collection_reveal.is_empty():
		_clay_icon("chest", Vector2(104.0, 818.0), 26.0, M_INK)
		_text("寶箱 ×%d" % meta.chests(), 126.0, 825.0, 18, M_INK)
		var l1: String = "開箱隨機出 3 份碎片（塔池 1 抽＋怪池 2 抽）；重複卡自動轉碎片。解鎖／升星要碎片＋銀幣（塔卡用塔碎片、怪卡用怪碎片）；銀幣可由聯賽名次、任務、寶箱賺。"
		var l2: String = "5★ 後重複碎片 1:1 轉同階同類碎片（塔／怪分開）；「碎片工坊」可 10:1 升階、用塔碎片買塔皮膚；寶石可補購碎片、買寶箱、買銀幣或裝飾（商店 B）。"
		_text(_fit_text(l1, 1140.0, 12), 100.0, 848.0, 12, M_INK2)
		_text(_fit_text(l2, 1140.0, 11), 100.0, 869.0, 11, M_MUTED)
		var sl: Rect2 = _collection_shard_lab_rect()
		_clay_button(sl, "碎片工坊", "secondary", true, 13, "spark")
		if _shard_lab_has_upgrade():
			_clay_badge(Vector2(sl.end.x - 2.0, sl.position.y - 2.0), "", true)
		_clay_button(_collection_rules_rect(), "規則／機率", "secondary", true, 13, "info")
		return
	var gem_total: int = 0
	var shard_total: int = 0
	var univ_tower_total: int = 0
	var univ_monster_total: int = 0
	for it in collection_reveal:
		var d_it: Dictionary = it
		match str(d_it.get("kind", "shard")):
			"gem":
				gem_total += int(d_it.get("amount", 0))
			"universal":
				if str(d_it.get("shard_kind", "")) == GameData.SHARD_KIND_TOWER:
					univ_tower_total += int(d_it.get("amount", 1))
				else:
					univ_monster_total += int(d_it.get("amount", 1))
			_:
				shard_total += int(d_it.get("amount", 1))
	var rev_title: String = "最新開箱 ×%d" % collection_reveal.size()
	if gem_total > 0:
		rev_title += " · 寶石 +%d" % gem_total
	if shard_total > 0:
		rev_title += " · 碎片 +%d" % shard_total
	if univ_tower_total > 0:
		rev_title += " · 塔碎片轉化 +%d" % univ_tower_total
	if univ_monster_total > 0:
		rev_title += " · 怪碎片轉化 +%d" % univ_monster_total
	rev_title += " · 銀幣 +%d" % GameData.SILVER_OPEN_CHEST
	_text(_fit_text(rev_title, 1330.0, 12), 100.0, 813.0, 12, M_INK)
	_clay_button(_collection_reveal_clear_rect(), "清除", "ghost", true, 12)
	for j in range(mini(3, collection_reveal.size())):
		_draw_collection_reveal_tile(j, collection_reveal[j])

func _draw_collection_reveal_tile(j: int, item: Dictionary) -> void:
	var rect: Rect2 = _collection_reveal_tile_rect(j)
	var cid: String = str(item.get("card_id", ""))
	var hov: bool = rect.has_point(hover_pos)
	if str(item.get("kind", "")) == "gem":
		_clay_card(rect, "hover" if hov else "normal", false, M_GOLD)
		_clay_icon("gem", Vector2(rect.position.x + 27.0, rect.position.y + 27.0), 28.0, M_INK)
		_text("＋寶石 ×%d" % int(item.get("amount", 0)), rect.position.x + 52.0, rect.position.y + 22.0, 14, M_INK)
		_text(_fit_text("全卡已滿 5★ · 而家 %d 寶石" % int(item.get("after_gems", meta.get_gems())), 398.0, 11), rect.position.x + 52.0, rect.position.y + 41.0, 11, M_INK2)
		return
	if not GameData.TOWERS.has(cid) and not GameData.MONSTERS.has(cid):
		return
	var kind: String = _card_kind(cid)
	var tier_id: String = GameData.card_tier(cid)
	var accent: Color = GameData.card_kind_color(cid)
	var item_kind: String = str(item.get("kind", "shard"))
	var stars: int = int(item.get("stars", 1))
	var art_kind: String = "tower" if kind == "tower" else "monster"
	var highlight: bool = false
	var line: String = ""
	var col: Color = M_INK2
	if item_kind == "universal":
		var rk: String = str(item.get("shard_kind", GameData.card_shard_kind(cid)))
		line = "已滿星 5★ · 轉化為%s +1（而家 %d）" % [_shard_tier_label(rk, str(item.get("tier", tier_id))), int(item.get("after_universal", 0))]
		col = M_GOOD
		highlight = true
	elif not meta.is_unlocked(cid):
		var u_cost: int = GameData.card_unlock_cost(cid)
		var cur: int = int(item.get("after", meta.get_shards(cid)))
		if cur >= u_cost:
			line = "碎片 +1 · 而家 %d／%d · 可以解鎖！" % [cur, u_cost]
			col = M_GOOD
			highlight = true
		else:
			line = "碎片 +1 · 而家 %d／%d · 差 %d" % [cur, u_cost, u_cost - cur]
	elif meta.get_stars(cid) >= GameData.MAX_STARS:
		var mk: String = GameData.card_shard_kind(cid)
		line = "已滿星 5★ · 轉化為%s +1（而家 %d）" % [_shard_tier_label(mk, tier_id), meta.get_universal(mk, tier_id)]
		col = M_GOOD
		highlight = true
	else:
		var cur_s: int = int(item.get("after", meta.get_shards(cid)))
		var c_cost: int = GameData.star_shard_cost(cid, meta.get_stars(cid) + 1)
		var univ: int = meta.get_universal(GameData.card_shard_kind(cid), tier_id)
		if cur_s + univ >= c_cost:
			line = "碎片 +1 · 而家 %d／%d · 可升星！" % [cur_s, c_cost]
			col = M_GOLD_DEEP
			highlight = true
		else:
			line = "碎片 +1 · 而家 %d／%d · 差 %d" % [cur_s, c_cost, c_cost - cur_s]
	_clay_card(rect, "hover" if hov else "normal", false, M_GOLD if highlight else M_BORDER_SOFT)
	var tile := Rect2(rect.position.x + 8.0, rect.position.y + 7.0, 40.0, 40.0)
	_b01_fill(tile, 9.0, Color(accent, 0.88))
	_b01_stroke(tile.grow(-0.8), 8.2, M_BORDER, 1.6)
	battle_view.draw_icon(self, Rect2(tile.position.x + 4.0, tile.position.y + 4.0, 32.0, 32.0), art_kind, cid, maxi(1, stars), accent.lightened(0.25), anim_time, _tower_skin_for(cid))
	var name_x: float = rect.position.x + 56.0
	var nm: String = _fit_text("＋%s" % _card_name(cid), 130.0, 14)
	_text(nm, name_x, rect.position.y + 22.0, 14, M_INK)
	var nw: float = _text_w(nm, 14)
	var tag_s: String = "塔" if kind == "tower" else "%s階" % GameData.tier_name(tier_id)
	_text(tag_s, name_x + nw + 8.0, rect.position.y + 22.0, 11, accent.darkened(0.32))
	_text(_fit_text(line, 398.0, 11), name_x, rect.position.y + 41.0, 11, col)

func _card_detail_kind(card_id: String) -> String:
	return "tower" if GameData.TOWERS.has(card_id) else "monster"


func _card_detail_accent(card_id: String) -> Color:
	return GameData.tier_color(GameData.card_tier(card_id))


func _card_detail_badge(card_id: String) -> String:
	if GameData.TOWERS.has(card_id):
		return "%s階防禦塔" % GameData.tier_name(GameData.card_tier(card_id))
	return "%s階怪獸" % GameData.tier_name(GameData.card_tier(card_id))


func _card_detail_subtitle(card_id: String) -> String:
	if GameData.TOWERS.has(card_id):
		var td: Dictionary = GameData.TOWERS[card_id]
		var tag: String = "支援塔"
		if GameData.is_anti_air(card_id):
			tag = "可對空"
		elif float(td.get("damage", 0.0)) > 0.0 or bool(td.get("ground_only", false)):
			tag = "只打地面"
		return "局內 Lv1 造塔 %d 資 · %s" % [int(td["cost"]), tag]
	var cnt: int = GameData.monster_count(card_id)
	var unit: int = GameData.monster_unit_cost(card_id)
	var total: int = GameData.monster_total_cost(card_id)
	var md: Dictionary = GameData.MONSTERS[card_id]
	var income: int = int(md.get("income_gain", 0))
	if cnt > 1:
		return "局內 Lv1 放怪 %d 隻 × %d 資（共 %d 資）· 收入 +%d" % [cnt, unit, total, income]
	return "局內 Lv1 放怪 %d 資 · 收入 +%d" % [total, income]


func _card_detail_stat_tiles(card_id: String) -> Array:
	var out: Array = []
	if GameData.TOWERS.has(card_id):
		var td: Dictionary = GameData.TOWERS[card_id]
		var dmg: float = float(td.get("damage", 0.0))
		var iv: float = float(td.get("interval", 0.0))
		var rng: float = float(td.get("range", 0.0))
		var aa: String = "可對空"
		if not GameData.is_anti_air(card_id):
			aa = "只打地面" if dmg > 0.0 or bool(td.get("ground_only", false)) else "支援塔"
		out.append({"label": "局內1級造塔", "value": "%d 資" % int(td["cost"]), "color": GameData.COL_GOLD, "hot": true})
		out.append({"label": "生命", "value": _fmt_num(float(td["hp"])), "color": GameData.COL_TEXT})
		out.append({"label": "傷害", "value": ("%s ／擊" % _fmt_num(dmg)) if dmg > 0.0 else "—", "color": GameData.COL_TEXT})
		out.append({"label": "攻擊間隔", "value": ("%s 秒" % _fmt_num(iv)) if iv > 0.0 else "—", "color": GameData.COL_TEXT})
		out.append({"label": "射程", "value": ("%s 格" % _fmt_num(rng)) if rng > 0.0 else "—", "color": GameData.COL_TEXT})
		out.append({"label": "對空", "value": aa, "color": Color("#7dd3fc") if aa == "可對空" else GameData.COL_MUTED})
	else:
		var md: Dictionary = GameData.MONSTERS[card_id]
		out.append({"label": "局內1級放怪", "value": "%d 資" % GameData.monster_total_cost(card_id), "color": GameData.COL_GOLD, "hot": true})
		out.append({"label": "生命", "value": _fmt_num(float(md["hp"])), "color": GameData.COL_TEXT})
		out.append({"label": "護甲", "value": _fmt_num(float(md["armor"])), "color": GameData.COL_TEXT})
		out.append({"label": "移速", "value": "%s 格／s" % _fmt_num(float(md["speed"])), "color": GameData.COL_TEXT})
		out.append({"label": "擊殺賞金", "value": "%d 資" % int(md["bounty"]), "color": GameData.COL_GOLD})
		out.append({"label": "漏怪傷害", "value": "−%d" % int(md["leak_damage"]), "color": GameData.COL_WARN})
	return out


func _card_detail_trait_lines(card_id: String) -> Array:
	var out: Array = []
	if GameData.TOWERS.has(card_id):
		for line in GameData.tower_trait_lines(card_id):
			out.append(str(line))
		if out.is_empty():
			out.append("單體攻擊，優先打最接近出口嘅怪")
	else:
		var md: Dictionary = GameData.MONSTERS[card_id]
		for trait_id in (md.get("traits", []) as Array):
			var tid: String = str(trait_id)
			if GameData.TRAIT_TEXT.has(tid):
				out.append(str(GameData.TRAIT_TEXT[tid]))
		if out.is_empty():
			out.append("冇特殊特性：普通行路怪，靠數量同速度")
	return out


func _card_detail_desc(card_id: String) -> String:
	if GameData.TOWERS.has(card_id):
		return str(GameData.TOWERS[card_id].get("desc", ""))
	return str(GameData.MONSTERS[card_id].get("desc", ""))


func _draw_ellipse(center: Vector2, rx: float, ry: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(28):
		var a: float = TAU * float(i) / 28.0
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, color)


func _clay_ink(col: Color) -> Color:
	var c: Color = _meta_pal(col)
	if c.get_luminance() > 0.45:
		return c.darkened(0.38)
	return c

func _draw_section_title(label: String, x: float, baseline_y: float, accent: Color, line_end_x: float) -> void:
	var ac: Color = _clay_ink(accent)
	_b01_fill(Rect2(x, baseline_y - 11.0, 4.0, 13.0), 2.0, ac)
	_text(label, x + 10.0, baseline_y, 13, M_INK)
	var lx: float = x + 10.0 + _text_w(label, 13) + 10.0
	if line_end_x > lx + 4.0:
		_b01_fill(Rect2(lx, baseline_y - 5.5, line_end_x - lx, 1.5), 0.75, M_BORDER_SOFT)

func _card_has_shield(card_id: String) -> bool:
	if not GameData.MONSTERS.has(card_id):
		return false
	var md: Dictionary = GameData.MONSTERS[card_id]
	return (md.get("traits", []) as Array).has("shield") or md.has("shield")


func _card_shield_amount(card_id: String) -> float:
	if not GameData.MONSTERS.has(card_id):
		return 0.0
	var md: Dictionary = GameData.MONSTERS[card_id]
	var sdef: Dictionary = md.get("shield", {})
	return float(sdef.get("amount", 0.0))


func _card_detail_stat_name(card_id: String) -> String:
	if GameData.TOWERS.has(card_id):
		return "傷害與生命"
	if _card_has_shield(card_id):
		return "生命與護盾"
	return "生命"


func _click_card_detail_gem(card_id: String) -> void:
	# 同商店一致：寶石不足直接 toast 擋（唔開一個 OK 灰咗嘅死路 confirm）
	var price: int = GameData.gem_shard_price(card_id)
	var have: int = meta.get_gems()
	if price < 0 or have < price:
		sfx.play("error")
		_toast("寶石不足：仲差 %d 寶石" % maxi(0, price - have), GameData.COL_WARN)
		return
	_open_gem_confirm("shard", card_id)


func _draw_card_detail_gem_btn(card_id: String) -> void:
	var rect: Rect2 = _card_detail_gem_rect()
	var price: int = GameData.gem_shard_price(card_id)
	var can: bool = price >= 0 and meta.get_gems() >= price
	var hov: bool = can and rect.has_point(hover_pos)
	var prs: bool = hov and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var rad: float = rect.size.y * 0.5
	var fill: Color = M_CREAM
	var border: Color = M_BORDER
	var text_col: Color = M_INK
	var icon_col: Color = M_INK2
	if can:
		if prs:
			fill = M_SOFT
			border = M_ORANGE_PRESS
		elif hov:
			fill = M_SOFT
			border = M_ORANGE
	else:
		fill = M_DISABLED_BG
		border = M_DISABLED_BORDER
		text_col = M_MUTED
		icon_col = M_MUTED
	var y_off: float = -1.0 if hov and not prs else 0.0
	var rr := Rect2(rect.position.x, rect.position.y + y_off, rect.size.x, rect.size.y)
	_b01_fill(rr, rad, fill)
	_b01_stroke(rr.grow(-0.8), maxf(0.0, rad - 0.8), border, 1.4)
	var label: String = "寶石補 1 片（%d）" % maxi(0, price)
	if not meta.is_unlocked(card_id):
		label = "用寶石解鎖（%d）" % maxi(0, price)
	_clay_icon("gem", Vector2(rr.position.x + 16.0, rr.position.y + rr.size.y * 0.5), 13.0, icon_col)
	_text(_fit_text(label, rr.size.x - 32.0, 11), rr.position.x + 26.0, rr.position.y + rr.size.y * 0.5 + 4.0, 11, text_col)

func _draw_card_detail() -> void:
	var card_id: String = collection_selected
	if card_id == "" or (not GameData.TOWERS.has(card_id) and not GameData.MONSTERS.has(card_id)):
		return
	var modal: Rect2 = _collection_detail_rect()
	var kind: String = _card_detail_kind(card_id)
	var def: Dictionary = GameData.TOWERS[card_id] if kind == "tower" else GameData.MONSTERS[card_id]
	var accent: Color = _card_detail_accent(card_id)
	var tier_id: String = GameData.card_tier(card_id)
	var tier_col: Color = GameData.tier_color(tier_id)
	var locked: bool = not meta.is_unlocked(card_id)
	var stars: int = 1 if locked else meta.get_stars(card_id)
	var shards: int = meta.get_shards(card_id)
	var shard_kind: String = GameData.card_shard_kind(card_id)
	var univ: int = meta.get_universal(shard_kind, tier_id)
	var art_col: Color = def.get("color", accent)
	if locked:
		art_col = accent.darkened(0.35)
	var mx: float = modal.position.x
	var my: float = modal.position.y
	var mw: float = modal.size.x
	var inner_x: float = mx + 20.0
	var inner_w: float = mw - 40.0

	_clay_modal(modal, accent, true)

	# 標題列：類型徽章、名稱、星級、副標題、關閉
	var badge_txt: String = _card_detail_badge(card_id)
	var badge_w: float = maxf(54.0, _text_w(badge_txt, 11) + 18.0)
	var badge := Rect2(inner_x, my + 16.0, badge_w, 20.0)
	_b01_fill(badge, 10.0, Color(accent, 0.16))
	_b01_stroke(badge.grow(-0.8), 9.2, Color(_clay_ink(accent), 0.55), 1.4)
	_text_center_in(badge_txt, badge, badge.position.y + 14.2, 11, _clay_ink(accent))
	var name_x: float = inner_x + badge_w + 10.0
	var name_max_w: float = (mx + mw - 30.0 - float(GameData.MAX_STARS) * 18.0 - 8.0) - name_x
	_text(_fit_text(str(def["name"]), name_max_w, 24), name_x, my + 35.0, 24, M_MUTED if locked else M_INK)
	for i in range(GameData.MAX_STARS):
		var on: bool = (not locked) and i < stars
		var sx: float = mx + mw - 28.0 - float(GameData.MAX_STARS - 1 - i) * 18.0
		_clay_icon("star", Vector2(sx, my + 27.0), 16.0, M_GOLD if on else M_TRACK)
	var sub_txt: String = _card_detail_subtitle(card_id)
	if locked:
		sub_txt = "未解鎖 · " + sub_txt
	_text(_fit_text(sub_txt, inner_w - 4.0, 11), inner_x, my + 54.0, 11, M_MUTED if locked else _clay_ink(accent))
	_clay_close_btn(_card_detail_close_rect())

	# 上方視覺圖：奶油色軟台、柔和光暈、地板、icon
	var art := Rect2(inner_x, my + 64.0, inner_w, 136.0)
	_b01_fill(art, 16.0, M_SINK if locked else M_CREAM)
	_b01_stroke(art.grow(-1.0), 15.0, M_BORDER_SOFT, 1.6)
	var cx: float = art.position.x + art.size.x * 0.5
	draw_circle(Vector2(cx, art.position.y + 62.0), 60.0, Color(art_col, 0.07))
	draw_circle(Vector2(cx, art.position.y + 62.0), 42.0, Color(art_col, 0.10))
	_draw_ellipse(Vector2(cx, art.end.y - 14.0), 68.0, 10.0, Color(M_SHADOW, 0.24))
	_draw_ellipse(Vector2(cx, art.end.y - 14.0), 48.0, 6.0, Color(art_col, 0.14))
	if kind == "tower":
		battle_view.draw_icon(self, Rect2(cx - 48.0, art.position.y + 4.0, 96.0, 118.0), "tower", card_id, maxi(1, stars), Color("#c9bba9") if locked else accent.lightened(0.25), anim_time, _tower_skin_for(card_id))
	else:
		var bob: float = sin(anim_time * 2.0) * 2.0
		battle_view.draw_icon(self, Rect2(cx - 48.0, art.position.y + 18.0 + bob, 96.0, 96.0), "monster", card_id, maxi(1, stars), Color("#c9bba9") if locked else accent.lightened(0.25), anim_time)
	if locked:
		var ltag := Rect2(art.position.x + 10.0, art.position.y + 10.0, 66.0, 22.0)
		_b01_fill(ltag, 11.0, M_CARD)
		_b01_stroke(ltag.grow(-0.8), 10.2, M_BORDER_MUTED, 1.4)
		_clay_icon("lock", Vector2(ltag.position.x + 14.0, ltag.position.y + 11.0), 12.0, M_MUTED)
		_text("未解鎖", ltag.position.x + 24.0, ltag.position.y + 15.2, 11, M_MUTED)

	# 屬性：2 行 × 3 格（首格突出顯示局內 Lv1 造塔／放怪金額）
	var attr_title: String = "屬性（解鎖後 1★）" if locked else "屬性"
	_draw_section_title(attr_title, inner_x, my + 226.0, accent, mx + mw - 20.0)
	var tiles: Array = _card_detail_stat_tiles(card_id)
	var cell_w: float = (inner_w - 8.0) / 3.0
	for row in range(2):
		var rr := Rect2(inner_x, my + 234.0 + float(row) * 44.0, inner_w, 38.0)
		_b01_fill(rr, 10.0, M_CREAM if row == 0 else Color("#fffaf0"))
		_b01_stroke(rr.grow(-0.8), 9.2, M_BORDER_SOFT, 1.2)
	for k in range(tiles.size()):
		var tcol: int = k % 3
		var trow: int = int(k / 3)
		var tr := Rect2(inner_x + 4.0 + float(tcol) * cell_w, my + 237.0 + float(trow) * 44.0, cell_w - 4.0, 32.0)
		var tile: Dictionary = tiles[k]
		var hot: bool = bool(tile.get("hot", false))
		if hot:
			_b01_fill(tr, 8.0, M_GOLD_SOFT)
			_b01_stroke(tr.grow(-0.8), 7.2, M_GOLD_PRESS, 1.4)
		_text(str(tile["label"]), tr.position.x + 9.0, tr.position.y + 12.5, 9, M_MUTED)
		var tile_col: Color = tile.get("color", GameData.COL_TEXT)
		var val_col: Color = _clay_ink(tile_col)
		if locked:
			val_col = M_GOLD_DEEP if hot else M_MUTED
		_text(_fit_text(str(tile["value"]), tr.size.x - 18.0, 14), tr.position.x + 9.0, tr.position.y + 27.0, 14, val_col)

	# 特性：被動機制 + 描述
	_draw_section_title("特性", inner_x, my + 340.0, accent, mx + mw - 20.0)
	var line_y: float = my + 356.0
	for line in _card_detail_trait_lines(card_id):
		_draw_diamond(Vector2(inner_x + 4.0, line_y - 4.0), 3.2, _clay_ink(accent))
		_text(_fit_text(str(line), inner_w - 14.0, 12), inner_x + 13.0, line_y, 12, M_MUTED if locked else M_INK2)
		line_y += 15.0
	var desc: String = _card_detail_desc(card_id)
	if desc != "":
		var desc_lines: Array = _wrap_text(desc, inner_w - 4.0, 11)
		if desc_lines.size() > 2:
			desc_lines = desc_lines.slice(0, 2)
			desc_lines[1] = _fit_text(str(desc_lines[1]) + "…", inner_w - 4.0, 11)
		for dl in desc_lines:
			_text(_fit_text(str(dl), inner_w - 4.0, 11), inner_x, line_y + 1.5, 11, M_MUTED)
			line_y += 13.0

	# 分隔
	_b01_fill(Rect2(inner_x, my + 414.0, inner_w, 1.5), 0.75, M_BORDER_SOFT)

	var t3: String = str(GameData.level_effect(card_id, 3).get("text", ""))
	var t5: String = str(GameData.level_effect(card_id, 5).get("text", ""))
	var bar_tier: Color = tier_col
	if bar_tier.get_luminance() > 0.68:
		bar_tier = bar_tier.darkened(0.24)

	if locked:
		# ---- 未解鎖版 ----
		_draw_section_title("解鎖進度", inner_x, my + 432.0, accent, mx + mw - 20.0)
		var u_cost: int = GameData.card_unlock_cost(card_id)
		var can_u: bool = shards >= u_cost
		var ubar := Rect2(inner_x, my + 442.0, inner_w, 14.0)
		var upct: float = 1.0 if can_u else clampf(float(shards) / float(maxi(1, u_cost)), 0.0, 1.0)
		_clay_progress(ubar, upct, bar_tier)
		_text("原始碎片 %d／%d" % [shards, u_cost], inner_x, my + 470.0, 11, M_INK2)
		if can_u:
			_text_right("可以解鎖！", inner_x + inner_w, my + 470.0, 11, M_GOOD)
		else:
			_text_right("仲差 %d 碎片" % (u_cost - shards), inner_x + inner_w, my + 470.0, 11, M_MUTED)
		var step: int = int(GameData.tier_def(tier_id).get("star_shards_step", 10))
		_text(_fit_text("解鎖後 1★；升至 5★ 共需 %d 原始碎片（可補%s）。" % [step * 10, _shard_tier_label(GameData.card_shard_kind(card_id), tier_id)], inner_w, 10), inner_x, my + 488.0, 10, M_MUTED)
		_text(_fit_text("解鎖後可升星：3★ 解鎖局內 Lv4、5★ 解鎖局內 Lv5", inner_w, 10), inner_x, my + 505.0, 10, M_MUTED)
		var u_silver: int = GameData.silver_unlock_cost(card_id)
		var silver_have_u: int = meta.get_silver()
		var silver_ok_u: bool = silver_have_u >= u_silver
		_text("解鎖銀幣 %s（你有 %s）" % [_fmt_thousands(u_silver), _fmt_thousands(silver_have_u)], inner_x, my + 528.0, 11, M_INK2 if silver_ok_u else M_RED)
		_draw_card_detail_gem_btn(card_id)
		# 效果行（muted）
		_draw_trait_chip(inner_x, my + 548.0, "Lv3", accent)
		_text(_fit_text(t3, inner_w - 32.0, 11), inner_x + 32.0, my + 548.0, 11, M_MUTED)
		_draw_trait_chip(inner_x, my + 561.0, "Lv5", M_MUTED)
		_text(_fit_text("（5★ 解鎖）" + t5, inner_w - 32.0, 11), inner_x + 32.0, my + 561.0, 11, M_MUTED)
		# 解鎖掣
		var ubtn: Rect2 = _card_detail_unlock_rect()
		if can_u and silver_ok_u:
			_clay_button(ubtn, "解鎖（U）", "gold", true, 15, "spark")
		elif can_u:
			_clay_button(ubtn, "銀幣差 %d" % maxi(0, u_silver - silver_have_u), "secondary", false, 15)
		else:
			_clay_button(ubtn, "碎片不足 %d／%d" % [shards, u_cost], "secondary", false, 15)
		var lhint: String = "←／→ 切換卡牌 · U 解鎖 · Esc 閂埋"
		_text_center(_fit_text(lhint, inner_w, 10), mx + mw * 0.5, my + 612.0, 10, M_MUTED)
		return

	# ---- 已解鎖版 ----
	_draw_section_title("卡片進度與升星", inner_x, my + 432.0, accent, mx + mw - 20.0)
	var node_y: float = my + 452.0
	var node_xs: Array = []
	for k in range(GameData.MAX_STARS):
		node_xs.append(inner_x + 30.0 + float(k) * (inner_w - 60.0) / 4.0)
	for k in range(GameData.MAX_STARS - 1):
		var seg_col: Color = M_GOLD if stars >= k + 2 else M_TRACK
		_b01_fill(Rect2(float(node_xs[k]), node_y - 2.0, float(node_xs[k + 1]) - float(node_xs[k]), 4.0), 2.0, seg_col)
	for k in range(GameData.MAX_STARS):
		var nx: float = float(node_xs[k])
		var achieved: bool = stars >= k + 1
		var is_next: bool = stars == k
		if achieved:
			draw_circle(Vector2(nx, node_y), 12.0, M_GOLD)
			draw_arc(Vector2(nx, node_y), 12.0, 0.0, TAU, 28, M_BORDER, 2.0)
			_clay_icon("star", Vector2(nx, node_y), 14.0, M_CARD)
		else:
			draw_circle(Vector2(nx, node_y), 12.0, M_CARD)
			draw_arc(Vector2(nx, node_y), 12.0, 0.0, TAU, 28, M_ORANGE if is_next else M_BORDER_SOFT, 2.0)
			_clay_icon("star", Vector2(nx, node_y), 14.0, M_GOLD if is_next else M_TRACK)
		var nlabel: String = "1★ 起始" if k == 0 else "%d★ %d" % [k + 1, GameData.star_shard_cost(card_id, k + 1)]
		_text_center(nlabel, nx, my + 476.0, 10, M_GOLD_DEEP if achieved else (M_INK if is_next else M_MUTED))

	var is_max: bool = stars >= GameData.MAX_STARS
	var C: int = 0 if is_max else GameData.star_shard_cost(card_id, stars + 1)
	var star_chk: Dictionary = meta.can_star_up(card_id)
	var can_up: bool = (not is_max) and bool(star_chk.get("ok", false))
	var prog_txt: String = ""
	var prog_col: Color = M_INK2
	if is_max:
		prog_txt = "已滿星 5★（最高）· 重複碎片 → %s" % _shard_tier_label(shard_kind, tier_id)
		prog_col = M_GOOD
	elif shards >= C:
		prog_txt = "碎片 %d／%d · 可以升星！" % [shards, C]
		prog_col = M_GOLD_DEEP
	elif can_up:
		prog_txt = "碎片 %d／%d · 可用%s %d" % [shards, C, _shard_tier_label(shard_kind, tier_id), univ]
		prog_col = M_GOLD_DEEP
	else:
		prog_txt = "碎片 %d／%d（仲差 %d）" % [shards, C, maxi(0, C - shards - univ)]
	_text("原始碎片", inner_x, my + 492.0, 10, M_MUTED)
	_text_right(prog_txt, inner_x + inner_w, my + 492.0, 10, prog_col)
	var pbar := Rect2(inner_x, my + 498.0, inner_w, 10.0)
	var bar_col: Color = _clay_ink(accent)
	var pct: float = 0.0
	var orig_pct: float = -1.0
	if is_max:
		pct = 1.0
		bar_col = M_GOOD
	elif shards >= C:
		pct = 1.0
		bar_col = M_GOLD
	elif can_up:
		pct = clampf(float(shards + univ) / float(maxi(1, C)), 0.0, 1.0)
		bar_col = M_GOLD
		orig_pct = clampf(float(shards) / float(maxi(1, C)), 0.0, 1.0)
	else:
		pct = clampf(float(shards) / float(maxi(1, C)), 0.0, 1.0)
	_b01_fill(pbar, pbar.size.y * 0.5, M_TRACK)
	if pct > 0.0:
		var fw: float = clampf(pbar.size.x * pct, pbar.size.y, pbar.size.x)
		if orig_pct >= 0.0 and orig_pct < pct:
			var ow: float = pbar.size.x * orig_pct
			if ow > 0.0:
				_b01_fill(Rect2(pbar.position.x, pbar.position.y, maxf(ow, pbar.size.y), pbar.size.y), pbar.size.y * 0.5, bar_col)
			_b01_fill(Rect2(pbar.position.x + ow, pbar.position.y, maxf(0.0, fw - ow), pbar.size.y), pbar.size.y * 0.5, Color(bar_col, 0.42))
		else:
			_b01_fill(Rect2(pbar.position.x, pbar.position.y, fw, pbar.size.y), pbar.size.y * 0.5, bar_col)

	var bonus_txt: String = ""
	var bonus_col: Color = M_INK2
	if is_max:
		bonus_txt = "已達最高倍率 ×1.60（5★）· Lv3／Lv5 效果已解鎖"
		bonus_col = M_GOOD
	else:
		var ns: int = stars + 1
		var cur_m: float = GameData.star_stat_multiplier(stars)
		var next_m: float = GameData.star_stat_multiplier(ns)
		bonus_txt = "升星加成：%s ×%.2f → ×%.2f（%d★）" % [_card_detail_stat_name(card_id), cur_m, next_m, ns]
		if ns == 3:
			bonus_txt += " · 解鎖局內 Lv4"
		elif ns == 5:
			bonus_txt += " · 解鎖局內 Lv5"
	_text(_fit_text(bonus_txt, 276.0, 10), inner_x, my + 515.0, 10, bonus_col)

	var s_silver: int = 0 if is_max else GameData.silver_star_cost(card_id)
	var silver_have_s: int = meta.get_silver()
	var silver_ok_s: bool = is_max or silver_have_s >= s_silver
	if is_max:
		_text("已滿星 · 唔使再花銀幣", inner_x, my + 528.0, 11, M_GOOD)
	else:
		_text("升星銀幣 %s（你有 %s）" % [_fmt_thousands(s_silver), _fmt_thousands(silver_have_s)], inner_x, my + 528.0, 11, M_INK2 if silver_ok_s else M_RED)
	_draw_card_detail_gem_btn(card_id)

	# Lv3／Lv5 效果行
	_draw_trait_chip(inner_x, my + 548.0, "Lv3", accent)
	_text(_fit_text(t3, inner_w - 32.0, 11), inner_x + 32.0, my + 548.0, 11, M_INK2)
	var lv5_on: bool = is_max
	_draw_trait_chip(inner_x, my + 561.0, "Lv5", M_GOLD if lv5_on else M_MUTED)
	var t5_txt: String = t5 if lv5_on else "（5★ 解鎖）" + t5
	_text(_fit_text(t5_txt, inner_w - 32.0, 11), inner_x + 32.0, my + 561.0, 11, M_GOOD if lv5_on else M_MUTED)

	# 升星掣
	var sbtn: Rect2 = _card_detail_star_rect()
	if is_max:
		_clay_button(sbtn, "已滿星", "secondary", false, 15)
	elif can_up:
		_clay_button(sbtn, "升星（U）", "gold", true, 15, "star")
	elif shards + univ >= C:
		_clay_button(sbtn, "銀幣差 %d" % maxi(0, s_silver - silver_have_s), "secondary", false, 15)
	else:
		_clay_button(sbtn, "碎片不足 %d／%d" % [shards + univ, C], "secondary", false, 15)
	var hint: String = "←／→ 切換卡牌 · U 升星 · Esc 閂埋"
	_text_center(_fit_text(hint, inner_w, 10), mx + mw * 0.5, my + 612.0, 10, M_MUTED)

func _draw_confirm_shell(card_id: String, title: String, subtitle: String, star_mode: String, stars: int) -> void:
	var panel: Rect2 = _confirm_panel_rect()
	_clay_modal(panel, M_GOLD)
	var px: float = panel.position.x
	var py: float = panel.position.y
	_text(title, px + 24.0, py + 52.0, 22, M_INK)
	# 身分列
	var kind: String = _card_detail_kind(card_id)
	var tier_col: Color = GameData.tier_color(GameData.card_tier(card_id))
	_b01_fill(Rect2(564.0, 294.0, 48.0, 48.0), 12.0, M_CREAM)
	battle_view.draw_icon(self, Rect2(566.0, 296.0, 44.0, 44.0), kind, card_id, maxi(1, stars), tier_col.darkened(0.12), anim_time, _tower_skin_for(card_id))
	_text(_fit_text(_card_name(card_id), 360.0, 18), 624.0, 316.0, 18, M_INK)
	_text(_fit_text(subtitle, 360.0, 11), 624.0, 336.0, 11, M_INK2)
	# 右側 5 星
	if star_mode == "unlock":
		for i in range(GameData.MAX_STARS):
			var sx: float = 1036.0 - float(GameData.MAX_STARS - i) * 14.0
			_clay_icon("star", Vector2(sx + 4.0, 318.0), 13.0, M_GOLD if i == 0 else M_TRACK)
	else:
		for i in range(GameData.MAX_STARS):
			var sx2: float = 1036.0 - float(GameData.MAX_STARS - i) * 16.0
			if i < stars:
				_clay_icon("star", Vector2(sx2 + 4.0, 318.0), 16.0, M_GOLD)
			elif i == stars:
				_clay_icon("star", Vector2(sx2 + 4.0, 318.0), 16.0, M_TRACK)
				_b01_stroke(Rect2(sx2 - 3.0, 306.0, 22.0, 24.0), 6.0, M_GOOD, 1.8)
			else:
				_clay_icon("star", Vector2(sx2 + 4.0, 318.0), 16.0, M_TRACK)
	_clay_close_btn(_confirm_close_rect())


func _draw_confirm_section(label: String, baseline_y: float, right_text: String) -> void:
	draw_rect(Rect2(564.0, baseline_y - 11.0, 4.0, 13.0), M_GOLD)
	_text(label, 574.0, baseline_y, 13, M_GOLD_DEEP)
	if right_text != "":
		_text_right(right_text, 1036.0, baseline_y, 10, M_MUTED)


func _draw_confirm_row(label: String, value: String, baseline_y: float) -> void:
	_text(label, 564.0, baseline_y, 12, M_INK2)
	_text_right(value, 1036.0, baseline_y, 13, M_INK)


func _draw_unlock_confirm() -> void:
	var card_id: String = unlock_confirm_card_id
	if card_id == "" or (not GameData.TOWERS.has(card_id) and not GameData.MONSTERS.has(card_id)):
		return
	var kind: String = _card_detail_kind(card_id)
	var tier_id: String = GameData.card_tier(card_id)
	var tier_col: Color = GameData.tier_color(tier_id)
	var U: int = GameData.card_unlock_cost(card_id)
	var shards: int = meta.get_shards(card_id)
	var after: int = shards - U
	var kind_txt: String = "防禦塔" if kind == "tower" else "怪獸"
	_draw_confirm_shell(card_id, "確認解鎖", "%s階 · %s · 解鎖後 1★" % [GameData.tier_name(tier_id), kind_txt], "unlock", 1)

	draw_rect(Rect2(564.0, 348.0, 472.0, 1.0), M_BORDER_SOFT)
	_draw_confirm_section("解鎖後（1★ 基礎值）", 372.0, "未解鎖 → 已解鎖")
	var rows: Array = []
	if kind == "tower":
		var td: Dictionary = GameData.TOWERS[card_id]
		var dmg: float = float(td.get("damage", 0.0))
		var rng: float = float(td.get("range", 0.0))
		rows.append(["生命", _fmt_num(float(td["hp"]))])
		rows.append(["傷害", ("%s ／擊" % _fmt_num(dmg)) if dmg > 0.0 else "—"])
		rows.append(["射程", ("%s 格" % _fmt_num(rng)) if rng > 0.0 else "—"])
	else:
		var md: Dictionary = GameData.MONSTERS[card_id]
		rows.append(["生命", _fmt_num(float(md["hp"]))])
		rows.append(["護甲", _fmt_num(float(md["armor"]))])
		rows.append(["移速", "%s 格／s" % _fmt_num(float(md["speed"]))])
	for i in range(rows.size()):
		_draw_confirm_row(str(rows[i][0]), str(rows[i][1]), 398.0 + float(i) * 26.0)

	draw_rect(Rect2(564.0, 474.0, 472.0, 1.0), M_BORDER_SOFT)
	_draw_confirm_section("今次消耗", 496.0, "%d 原始碎片" % U)
	# 原始碎片 row
	draw_rect(Rect2(564.0, 512.0, 8.0, 8.0), tier_col)
	_text("原始碎片（%s）" % GameData.tier_name(tier_id), 580.0, 520.0, 12, M_INK)
	_text_right("−%d　剩 %d" % [U, maxi(0, after)], 1036.0, 520.0, 12, M_INK)
	# 同類碎片 row
	_draw_diamond(Vector2(568.0, 540.0), 4.0, tier_col)
	var uk: String = GameData.card_shard_kind(card_id)
	_text("%s（升星用）" % _shard_tier_label(uk, tier_id), 580.0, 544.0, 12, M_INK2)
	_text_right("唔可以用嚟解鎖", 1036.0, 544.0, 11, M_MUTED)
	# 銀幣 row
	var u_silver: int = GameData.silver_unlock_cost(card_id)
	var silver_have: int = meta.get_silver()
	var silver_after: int = silver_have - u_silver
	var silver_ok: bool = silver_have >= u_silver
	_draw_silver_icon(Vector2(568.0, 562.0), 4.5)
	_text("銀幣", 580.0, 566.0, 12, M_INK)
	if silver_ok:
		_text_right("−%s　剩 %s" % [_fmt_thousands(u_silver), _fmt_thousands(silver_after)], 1036.0, 566.0, 12, M_INK)
	else:
		_text_right("−%s　差 %s" % [_fmt_thousands(u_silver), _fmt_thousands(-silver_after)], 1036.0, 566.0, 12, M_RED)
	# 摘要行
	var c2: int = GameData.star_shard_cost(card_id, 2)
	var sum_txt: String = ""
	if after == 0:
		sum_txt = "解鎖後 1★；碎片清零；銀幣剩 %s。" % _fmt_thousands(maxi(0, silver_after))
	elif after >= c2:
		sum_txt = "解鎖後 1★；剩 %d 碎片（已夠升 2★：%d）；銀幣剩 %s。" % [after, c2, _fmt_thousands(maxi(0, silver_after))]
	else:
		sum_txt = "解鎖後 1★；剩 %d 碎片（%d／%d）；銀幣剩 %s。" % [after, after, c2, _fmt_thousands(maxi(0, silver_after))]
	_text(_fit_text(sum_txt, 472.0, 11), 564.0, 590.0, 11, M_INK2)
	# Lv3 效果（optional）
	var t3: String = str(GameData.level_effect(card_id, 3).get("text", ""))
	if t3 != "":
		_text(_fit_text("Lv3 效果：%s" % t3, 472.0, 10), 564.0, 610.0, 10, M_MUTED)

	# 掣
	_clay_button(_confirm_cancel_rect(), "取消（Esc）", "secondary", true, 15)
	var unlock_chk: Dictionary = meta.can_unlock(card_id)
	var can_ok: bool = bool(unlock_chk.get("ok", false))
	if can_ok:
		_clay_button(_confirm_ok_rect(), "確認解鎖（Enter）", "gold", true, 15)
	elif str(unlock_chk.get("reason", "")) == "silver":
		_clay_button(_confirm_ok_rect(), "銀幣差 %s" % _fmt_thousands(int(unlock_chk.get("short", 0))), "secondary", false, 15)
	else:
		_clay_button(_confirm_ok_rect(), "確認解鎖（Enter）", "secondary", false, 15)


func _draw_star_confirm() -> void:
	var card_id: String = star_confirm_card_id
	if card_id == "" or (not GameData.TOWERS.has(card_id) and not GameData.MONSTERS.has(card_id)):
		return
	var kind: String = _card_detail_kind(card_id)
	var tier_id: String = GameData.card_tier(card_id)
	var tier_col: Color = GameData.tier_color(tier_id)
	var stars: int = meta.get_stars(card_id)
	if stars < 1 or stars >= GameData.MAX_STARS:
		return
	var ns: int = stars + 1
	var C: int = GameData.star_shard_cost(card_id, ns)
	if C < 0:
		return
	var shards: int = meta.get_shards(card_id)
	var sk: String = GameData.card_shard_kind(card_id)
	var univ: int = meta.get_universal(sk, tier_id)
	var pay: Dictionary = meta.split_payment(card_id, C)
	var use_orig: int = int(pay.get("original", 0))
	var use_univ: int = int(pay.get("universal", 0))
	var can_pay: bool = bool(pay.get("can_pay", false))
	var after_orig: int = shards - use_orig
	var after_univ: int = univ - use_univ
	var kind_txt: String = "防禦塔" if kind == "tower" else "怪獸"
	_draw_confirm_shell(card_id, "確認升星", "%s階%s · 升星 %d★ → %d★" % [GameData.tier_name(tier_id), kind_txt, stars, ns], "star", stars)

	var mult_cur: float = GameData.star_stat_multiplier(stars)
	var mult_next: float = GameData.star_stat_multiplier(ns)
	_draw_confirm_section("屬性變化（Lv1 基礎值）", 372.0, "")
	var rows: Array = []
	if kind == "tower":
		var td: Dictionary = GameData.TOWERS[card_id]
		rows.append(["生命", float(td["hp"])])
		rows.append(["傷害", float(td.get("damage", 0.0))])
	else:
		var md: Dictionary = GameData.MONSTERS[card_id]
		rows.append(["生命", float(md["hp"])])
		if _card_has_shield(card_id):
			rows.append(["護盾", _card_shield_amount(card_id)])
	for i in range(rows.size()):
		var by: float = 398.0 + float(i) * 26.0
		var base_v: float = float(rows[i][1])
		var old_v: float = base_v * mult_cur
		var new_v: float = base_v * mult_next
		var delta: float = base_v * (mult_next - mult_cur)
		_text(str(rows[i][0]), 564.0, by, 12, M_INK2)
		var old_s: String = _fmt_num(old_v)
		var new_s: String = _fmt_num(new_v)
		var d_s: String = "（+%s）" % _fmt_num(delta)
		var arr_s: String = " → "
		var total_w: float = _text_w(old_s, 13) + _text_w(arr_s, 13) + _text_w(new_s, 13) + _text_w(d_s, 13)
		var rx: float = 1036.0 - total_w
		_text(old_s, rx, by, 13, M_INK2)
		rx += _text_w(old_s, 13)
		_text(arr_s, rx, by, 13, M_MUTED)
		rx += _text_w(arr_s, 13)
		_text(new_s, rx, by, 13, M_GOOD)
		rx += _text_w(new_s, 13)
		_text(d_s, rx, by, 13, M_GOOD)

	# 局內最高等級行（跳級時先有）
	var lv_old: int = GameData.max_level_for_star(stars)
	var lv_new: int = GameData.max_level_for_star(ns)
	if lv_new > lv_old:
		var lby: float = 398.0 + float(rows.size()) * 26.0
		var l_label: String = "局內最高等級"
		_text(l_label, 564.0, lby, 12, M_INK2)
		var l_val: String = ""
		if ns == 3:
			l_val = "Lv3 → Lv4（只加數值）"
		elif ns == 5:
			l_val = "Lv4 → Lv5（新效果）"
		_text(l_val, 564.0 + _text_w(l_label, 12) + 14.0, lby, 12, M_GOOD)

	draw_rect(Rect2(564.0, 484.0, 472.0, 1.0), M_BORDER_SOFT)
	_draw_confirm_section("今次消耗", 502.0, "成本 %d 碎片" % C)
	# 原始碎片
	draw_rect(Rect2(564.0, 512.0, 8.0, 8.0), tier_col)
	_text("原始碎片", 580.0, 520.0, 12, M_INK)
	_text_right("−%d（剩 %d）" % [use_orig, maxi(0, after_orig)], 1036.0, 520.0, 12, M_INK)
	# 同類碎片
	_draw_diamond(Vector2(568.0, 540.0), 4.0, tier_col)
	_text("%s（升星用）" % _shard_tier_label(sk, tier_id), 580.0, 544.0, 12, M_INK2)
	if use_univ == 0:
		_text_right("−0（唔使）", 1036.0, 544.0, 11, M_MUTED)
	else:
		_text_right("−%d（剩 %d）" % [use_univ, maxi(0, after_univ)], 1036.0, 544.0, 12, M_INK)
	# 銀幣 row
	var s_silver: int = GameData.silver_star_cost(card_id)
	var silver_have: int = meta.get_silver()
	var silver_after: int = silver_have - s_silver
	var silver_ok: bool = silver_have >= s_silver
	_draw_silver_icon(Vector2(568.0, 562.0), 4.5)
	_text("銀幣", 580.0, 566.0, 12, M_INK)
	if silver_ok:
		_text_right("−%s　剩 %s" % [_fmt_thousands(s_silver), _fmt_thousands(silver_after)], 1036.0, 566.0, 12, M_INK)
	else:
		_text_right("−%s　差 %s" % [_fmt_thousands(s_silver), _fmt_thousands(-silver_after)], 1036.0, 566.0, 12, M_RED)
	# after-line
	var after_txt: String = "升到 %d★；原始剩 %d、%s剩 %d；銀幣剩 %s。" % [ns, maxi(0, after_orig), _shard_tier_label(sk, tier_id), maxi(0, after_univ), _fmt_thousands(maxi(0, silver_after))]
	_text(_fit_text(after_txt, 472.0, 11), 564.0, 590.0, 11, M_INK2)
	# 5★ 提示
	if ns == 5:
		var t5: String = str(GameData.level_effect(card_id, 5).get("text", ""))
		var htxt: String = "Lv5 效果：%s" % t5
		if after_orig > 0:
			htxt += "（重複碎片轉%s）" % _shard_tier_label(sk, tier_id)
		_text(_fit_text(htxt, 472.0, 10), 564.0, 610.0, 10, M_MUTED)

	var can_ok: bool = can_pay and silver_ok
	_clay_button(_confirm_cancel_rect(), "取消（Esc）", "secondary", true, 15)
	if can_ok:
		_clay_button(_confirm_ok_rect(), "確認升星（Enter）", "gold", true, 15)
	elif can_pay and not silver_ok:
		_clay_button(_confirm_ok_rect(), "銀幣差 %s" % _fmt_thousands(s_silver - silver_have), "secondary", false, 15)
	else:
		_clay_button(_confirm_ok_rect(), "確認升星（Enter）", "secondary", false, 15)


func _draw_collection_rules() -> void:
	var panel: Rect2 = _rules_panel_rect()
	_clay_modal(panel, M_ORANGE, true)
	var px: float = panel.position.x
	var py: float = panel.position.y
	_text("收藏規則／寶箱機率", px + 32.0, py + 58.0, 24, M_INK)
	_clay_close_btn(_rules_close_rect())

	var sections: Array = [
		["開箱", ["完成對戰送寶箱 ×1；每箱抽 3 份碎片（每抽 +1）＋銀幣 20（全 5★ 時每抽 +5 寶石）。卡池永遠係全部 32 張卡（未解鎖、已解鎖、5★ 都會抽到）；分池抽：塔池 1 抽＋怪池 2 抽。"]],
		["權重", ["塔池 12 張均等；怪池：木 45／銅 27／銀 16／金 9／鑽 3（每階 4 張）。", "每箱 1 抽塔池、2 抽怪池；抽到咩卡影響你有幾快儲夠該卡碎片。", "塔五階：木 arrow｜銅 frost、watcher、venom、flame｜銀 cannon、tesla、armorBreaker｜金 sniper、vault、twin｜鑽 amplifier"]],
		["解鎖", ["新卡預設未解鎖，只用該卡原始碎片解鎖（塔／怪碎片唔可以用嚟解鎖）。", "解鎖成本按卡嘅階：碎片 木／銅 5、銀 4、金 3、鑽 2（塔按自己階）；另收銀幣 木 150／銅 200／銀 300／金 450／鑽 600。", "儲夠可以喺收藏撳「解鎖」開確認小窗；確認先扣碎片＋銀幣，解鎖後 1★，多出碎片照保留。"]],
		["升星", ["已解鎖卡用原始碎片升星，最高 5★。原始唔夠可以用同階同類碎片補：塔卡用塔碎片、怪卡用怪碎片（先扣原始、後扣同類碎片）。每次升星都要確認。", "碎片成本：木／銅 10／20／30／40；銀 8／16／24／32；金 6／12／18／24；鑽 4／8／12／16（2★／3★／4★／5★）。銀幣成本：木 300／銅 360／銀 440／金 540／鑽 660。"]],
		["碎片種類／碎片工坊", ["碎片分兩類：塔碎片（只補塔卡升星）同怪碎片（只補怪卡升星），兩類完全唔互通、唔可以互相轉換。每類各有木／銅／銀／金／鑽五階。", "5★ 後再抽到該卡碎片，1:1 轉為同階同類碎片；升到 5★ 時剩餘原始碎片亦 1:1 轉化。塔卡按自己階（例：箭塔 → 木；增幅塔 → 鑽）。", "多餘碎片可喺收藏「碎片工坊」10:1 升級：10 張同類低階 → 1 張同類高一階（木→銅→銀→金→鑽；鑽石最高唔可再升）。", "每階塔有一款皮膚（木紋 20／銅鑄 20／銀輝 16／金冠 12／鑽稜 8），只收同階塔碎片，怪碎片唔可以用。買入自動裝備；皮膚只改外觀（場上塔同卡牌 icon 有階色光環／徽記），唔影響數值。"]],
		["銀幣同寶石", ["銀幣：對戰名次 150／100／60／40、每箱 +20、每日／每週任務、賽季獎勵、聯賽前 10%、商店兌換；用嚟解鎖、升星、買稱號。", "寶石：任務、賽季獎勵、聯賽前 10%、全 5★ 寶箱轉化；用嚟寶石補 1 片（木 20／銅 25／銀 40／金 70／鑽 120）、寶箱 40（3 抽＋銀幣 20）、銀幣包（10 寶石 = 250、50 寶石 = 1,250）、裝飾。"]],
		["聯賽同任務", ["聯賽（L）：單機 41 人榜（你＋40 幽靈）；5 大段×3 小段；頭 3 場定級；每日遞減、連勝加成、墊底保護、護段；每月 1 號本地 00:00 結算，派銀幣／寶石／寶箱／稱號，聯賽分軟重置 ×0.4。", "任務（T）：每日 3 個（本地 00:00 重置）、每週 3 個（週一 00:00 重置），領銀幣同寶石；商店（B）用寶石買寶箱、銀幣、裝飾。"]],
		["升星同局內等級", ["數值倍率：1★ ×1.00、2★ ×1.15、3★ ×1.30、4★ ×1.45、5★ ×1.60（塔：傷害與生命；怪獸：生命與護盾）。局內最高 Lv：1–2★ Lv3、3–4★ Lv4、5★ Lv5。Lv3 同 Lv5 各有特殊效果，Lv4 只加數值。效果字句喺詳情同局內提示睇。"]],
	]
	var content_x: float = 490.0
	var content_w: float = 620.0
	var top: float = 178.0
	var bottom: float = 728.0
	var body_size: int = 13
	var line_h: float = 20.0
	var head_size: int = 15
	var head_h: float = 26.0
	var sec_gap: float = 8.0
	var configs: Array = [
		[13, 20.0, 15, 26.0, 8.0],
		[12, 18.0, 15, 24.0, 6.0],
		[12, 17.0, 14, 22.0, 5.0],
		[11, 16.0, 14, 21.0, 4.0],
		[11, 15.0, 13, 19.0, 3.0],
		[10, 14.0, 13, 18.0, 2.0],
	]
	for cfg in configs:
		var bs: int = int(cfg[0])
		var lh: float = float(cfg[1])
		var hs: int = int(cfg[2])
		var hh: float = float(cfg[3])
		var gap: float = float(cfg[4])
		var total: float = 0.0
		for sec in sections:
			total += hh
			for para in (sec[1] as Array):
				total += float(_wrap_text(str(para), content_w, bs).size()) * lh
			total += gap
		if total <= bottom - top:
			body_size = bs
			line_h = lh
			head_size = hs
			head_h = hh
			sec_gap = gap
			break
	var y: float = top
	for sec in sections:
		_b01_fill(Rect2(content_x, y + 1.0, 4.0, 14.0), 2.0, M_ORANGE)
		_text(str(sec[0]), content_x + 10.0, y + head_h - 8.0, head_size, M_ORANGE_INK)
		y += head_h
		for para in (sec[1] as Array):
			var lines: Array = _wrap_text(str(para), content_w, body_size)
			for ln in lines:
				_text(str(ln), content_x, y + float(body_size), body_size, M_INK2)
				y += line_h
		y += sec_gap
	_clay_button(_rules_done_rect(), "明白（Esc）", "secondary", true, 15)

func _open_talents() -> void:
	overlay = "talents"


func _talent_menu_label() -> String:
	var lvl: int = meta.talent_points_total()
	var avail: int = meta.talent_available()
	if avail > 0:
		return "天賦　Lv %d · 可用 %d 點" % [lvl, avail]
	if lvl >= GameData.TALENT_LEVEL_CAP:
		return "天賦　Lv 30 · 已滿級"
	return "天賦　Lv %d · 可用 0 點" % lvl


func _talent_menu_label_color() -> Color:
	return GameData.COL_GOLD if meta.talent_available() > 0 else GameData.COL_MUTED


func _draw_talent_menu_entry() -> void:
	var rect: Rect2 = _talent_menu_rect()
	var hov: bool = rect.has_point(hover_pos)
	var lvl: int = meta.talent_points_total()
	var avail: int = meta.talent_available()
	var fill: Color = M_CARD if hov else M_CREAM
	var border: Color = M_HOVER_BORDER if hov else M_BORDER_SOFT
	var bw: float = 1.6
	if avail > 0:
		fill = M_GOLD_SOFT
		border = M_GOLD_PRESS
		bw = 2.0
	var rr := Rect2(rect.position.x, rect.position.y - (1.0 if hov else 0.0), rect.size.x, rect.size.y)
	_b01_fill(rr, 14.0, fill)
	_b01_stroke(rr.grow(-bw * 0.5), 14.0 - bw * 0.5, border, bw)
	_text("天賦 Lv %d" % lvl, rr.position.x + 14.0, rr.position.y + 21.0, 14, M_INK)
	var sub: String = "可用 %d 點" % avail
	var sub_col: Color = M_ORANGE_INK if avail > 0 else M_MUTED
	if avail <= 0 and lvl >= GameData.TALENT_LEVEL_CAP:
		sub = "已滿級"
		sub_col = M_GOOD
	_text(sub, rr.position.x + 14.0, rr.position.y + 38.0, 11, sub_col)
	if avail > 0:
		_clay_badge(Vector2(rr.end.x + 4.0, rr.position.y - 8.0), str(avail))


## 由 node_id 搵節點定義（small／strong 用 idx；core 用 cores；mastery 用 mastery）。
func _talent_node(node_id: String) -> Dictionary:
	if not GameData.TALENT_NODE_INDEX.has(node_id):
		return {}
	var info: Dictionary = GameData.TALENT_NODE_INDEX[node_id]
	var nodes: Dictionary = GameData.TALENT_NODES[str(info["tree"])]
	match str(info["tier"]):
		"small", "strong":
			return nodes[str(info["tier"])][int(info["idx"])]
		"core":
			return nodes["cores"][int(info["idx"])]
		"mastery":
			return nodes["mastery"]
	return {}


func _talent_core_name(tree: String, core_id: String) -> String:
	if not GameData.TALENT_NODES.has(tree):
		return core_id
	for c in GameData.TALENT_NODES[tree]["cores"]:
		if str(c.get("id", "")) == core_id:
			return str(c.get("name", ""))
	return core_id


func _talent_tree_spent(tree: String) -> Dictionary:
	var st: Dictionary = meta.talent_state()
	var spent = st.get("spent", {})
	if spent is Dictionary:
		return GameData.sanitize_tree_spent(spent.get(tree, {}), tree)
	return {"small": [0, 0], "strong": [0, 0], "core": "", "mastery": 0}


func _talent_xp() -> int:
	return int(meta.talent_state().get("xp", 0))


## 歷練 bar 用「累積歷練／總上限 XP_TOTAL_CAP 4680」，所以封頂＝滿條。
## （假設：design-pack §5.1 只寫「歷練 %d／%d」，冇定分子分母；取累積對總上限，
## 封頂時顯示「歷練已封頂」＋金條，同「Lv %d／30」嘅全局進度一致。）
func _talent_xp_bar_ratio() -> float:
	return clampf(float(_talent_xp()) / float(maxi(1, GameData.XP_TOTAL_CAP)), 0.0, 1.0)


func _talent_xp_progress_text() -> String:
	var xp: int = _talent_xp()
	if xp >= GameData.XP_TOTAL_CAP:
		return "歷練已封頂"
	return "歷練 %d／%d" % [xp, GameData.XP_TOTAL_CAP]


func _talent_level_text() -> String:
	return "Lv %d／%d" % [meta.talent_points_total(), GameData.TALENT_LEVEL_CAP]


func _talent_col_status_text(tree: String) -> String:
	var core_id: String = str(meta.talent_tree_state(tree).get("core", ""))
	if core_id == "":
		return "核心：未選"
	var cname: String = _talent_core_name(tree, core_id)
	var m: int = int(_talent_tree_spent(tree).get("mastery", 0))
	if m > 0:
		return "核心：%s · 精研 %d" % [cname, m]
	return "核心：%s" % cname


## hover 中嘅卡 node id（冇就 ""）。
func _talent_hover_node_id() -> String:
	for i in range(3):
		var tree: String = str(GameData.TALENT_TREES[i])
		var nodes: Dictionary = GameData.TALENT_NODES[tree]
		for k in range(2):
			if _talent_small_rect(i, k).has_point(hover_pos):
				return str(nodes["small"][k]["id"])
			if _talent_strong_rect(i, k).has_point(hover_pos):
				return str(nodes["strong"][k]["id"])
		for j in range(3):
			if _talent_core_rect(i, j).has_point(hover_pos):
				return str(nodes["cores"][j]["id"])
		if _talent_mastery_rect(i).has_point(hover_pos):
			return str(nodes["mastery"]["id"])
	return ""


## hover 卡時顯示嘅全句效果（精研用已選核心嘅 mastery_desc）。
func _talent_hover_text() -> String:
	var id: String = _talent_hover_node_id()
	if id == "":
		return ""
	var info: Dictionary = GameData.TALENT_NODE_INDEX.get(id, {})
	var tier: String = str(info.get("tier", ""))
	var tree: String = str(info.get("tree", ""))
	var node: Dictionary = _talent_node(id)
	if tier == "mastery":
		var core_id: String = str(_talent_tree_spent(tree).get("core", ""))
		if core_id != "":
			for c in GameData.TALENT_NODES[tree]["cores"]:
				if str(c.get("id", "")) == core_id:
					return str(c.get("mastery_desc", node.get("desc", "")))
	return str(node.get("desc", ""))


func _talent_default_hint() -> String:
	return "點卡加點 · 強天賦需對應小天賦滿 · 核心需小 5＋強 5 · 精研需核心 · 重置免費 · K／Esc 關"


## talent_buy 失敗 reason → 繁中提示（§5.1）。
func _talent_fail_text(node_id: String, reason: String) -> String:
	match reason:
		"maxRank":
			return "已滿級"
		"locked":
			var info: Dictionary = GameData.TALENT_NODE_INDEX.get(node_id, {})
			var tree: String = str(info.get("tree", ""))
			var tier: String = str(info.get("tier", ""))
			var node: Dictionary = _talent_node(node_id)
			if tier == "strong" and GameData.TALENT_NODES.has(tree):
				var link: int = int(node.get("link", 0))
				var small_node: Dictionary = GameData.TALENT_NODES[tree]["small"][link]
				var mx: int = int(small_node.get("max_rank", 1))
				return "需先將%s升滿（%d／%d）" % [str(node.get("link_name", small_node.get("name", ""))), mx, mx]
			if tier == "core":
				return "需先完成此版小天賦 5 點＋強天賦 5 點"
			if tier == "mastery":
				return "需先選此版核心"
			return "條件未達成"
		"points":
			var node2: Dictionary = _talent_node(node_id)
			var cost: int = int(node2.get("cost", 1))
			return "天賦點不足（尚差 %d）" % maxi(0, cost - meta.talent_available())
		"coreChosen":
			var info3: Dictionary = GameData.TALENT_NODE_INDEX.get(node_id, {})
			var tree3: String = str(info3.get("tree", ""))
			var core_id: String = str(meta.talent_tree_state(tree3).get("core", ""))
			return "此版已選核心：%s（重置後可改）" % _talent_core_name(tree3, core_id)
		_:
			return "無效天賦"


func _talent_try_buy(node_id: String) -> void:
	var res: Dictionary = meta.talent_buy(node_id)
	if not bool(res.get("ok", false)):
		_toast(_talent_fail_text(node_id, str(res.get("reason", "unknown"))), GameData.COL_WARN)
		sfx.play("error")
		return
	var info: Dictionary = GameData.TALENT_NODE_INDEX.get(node_id, {})
	var tier: String = str(info.get("tier", str(res.get("tier", ""))))
	var node: Dictionary = _talent_node(node_id)
	var rank: int = int(res.get("rank", 1))
	sfx.play("click")
	match tier:
		"core":
			_toast("已選核心：%s" % str(node.get("name", "")), GameData.COL_GOLD)
		"mastery":
			_toast("核心精研 %d／%d" % [rank, int(node.get("max_rank", GameData.TALENT_MASTERY_MAX_RANK))], GameData.COL_GOLD)
		_:
			_toast("%s %d／%d" % [str(node.get("name", "")), rank, int(node.get("max_rank", 1))], COL_UNLOCK)


func _talent_do_reset() -> void:
	if meta.talent_points_used() <= 0:
		return
	var res: Dictionary = meta.talent_reset()
	if bool(res.get("ok", false)):
		sfx.play("click")
		_toast("天賦已重置，退回 %d 點" % int(res.get("refunded", 0)), GameData.COL_GOLD)


func _click_talents(pos: Vector2) -> void:
	if _talent_close_rect().has_point(pos):
		sfx.play("click")
		overlay = ""
		return
	if _talent_reset_rect().has_point(pos):
		_talent_do_reset()
		return
	for i in range(3):
		var tree: String = str(GameData.TALENT_TREES[i])
		var nodes: Dictionary = GameData.TALENT_NODES[tree]
		for k in range(2):
			if _talent_small_rect(i, k).has_point(pos):
				_talent_try_buy(str(nodes["small"][k]["id"]))
				return
			if _talent_strong_rect(i, k).has_point(pos):
				_talent_try_buy(str(nodes["strong"][k]["id"]))
				return
		for j in range(3):
			if _talent_core_rect(i, j).has_point(pos):
				_talent_try_buy(str(nodes["cores"][j]["id"]))
				return
		if _talent_mastery_rect(i).has_point(pos):
			_talent_try_buy(str(nodes["mastery"]["id"]))
			return


func _draw_talents() -> void:
	var panel: Rect2 = _talent_panel_rect()
	_clay_modal(panel, M_GOLD, true)
	_text("天賦", 348.0, 148.0, 24, M_INK)
	_text(_talent_level_text(), 348.0 + _text_w("天賦", 24) + 14.0, 148.0, 16, M_GOLD_DEEP)
	_clay_close_btn(_talent_close_rect())
	# XP bar
	var xp: int = _talent_xp()
	var capped: bool = xp >= GameData.XP_TOTAL_CAP
	var bar := Rect2(348, 160, 900, 8)
	_clay_progress(bar, _talent_xp_bar_ratio(), M_GOLD if capped else M_SKY_LINE)
	_text(_talent_xp_progress_text(), 348.0, 188.0, 12, M_MUTED)
	var avail: int = meta.talent_available()
	_text("可用點數 %d" % avail, 660.0, 188.0, 13, M_GOLD_DEEP if avail > 0 else M_MUTED)
	draw_rect(Rect2(348, 198, 900, 2), M_BORDER_SOFT)
	for i in range(3):
		_draw_talent_column(i)
	# 重置掣（used == 0 灰、點擊無效）
	var used: int = meta.talent_points_used()
	_clay_button(_talent_reset_rect(), "重置天賦（免費）", "secondary", used > 0, 13)
	# hint：預設操作提示；hover 卡時顯示該卡全句效果
	var hint: String = _talent_default_hint()
	var hover_txt: String = _talent_hover_text()
	if hover_txt != "":
		hint = "效果：" + hover_txt
	_text(_fit_text(hint, 660.0, 12), 568.0, 752.0, 12, M_MUTED)

func _draw_talent_column(i: int) -> void:
	var tree: String = str(GameData.TALENT_TREES[i])
	var nodes: Dictionary = GameData.TALENT_NODES[tree]
	var x: float = _talent_col_x(i)
	var spent: Dictionary = _talent_tree_spent(tree)
	_b01_fill(Rect2(x - 8.0, 206.0, 304.0, 512.0), 16.0, M_CREAM)
	var has_core: bool = str(spent.get("core", "")) != ""
	_text(str(GameData.TALENT_TREE_NAMES[tree]), x + 6.0, 236.0, 16, M_GOLD_DEEP if has_core else M_INK2)
	_text_right(_talent_col_status_text(tree), x + 282.0, 236.0, 11, M_MUTED)
	for k in range(2):
		_draw_talent_small_card(_talent_small_rect(i, k), nodes["small"][k], int(spent["small"][k]))
	_text("強天賦（需對應小天賦滿 · 合 5 點）", x + 6.0, 354.0, 11, M_MUTED)
	for k in range(2):
		_draw_talent_strong_card(tree, _talent_strong_rect(i, k), nodes["strong"][k], int(spent["strong"][k]), spent)
	_text("核心天賦（3 選 1 · 10 點 · 需小 5＋強 5）", x + 6.0, 470.0, 11, M_MUTED)
	for j in range(3):
		var c: Dictionary = nodes["cores"][j]
		_draw_talent_core_card(tree, _talent_core_rect(i, j), c, meta.talent_core_state(tree, str(c["id"])))
	_text("核心精研（需已選核心 · 10 點）", x + 6.0, 642.0, 11, M_MUTED)
	_draw_talent_mastery_card(tree, _talent_mastery_rect(i), nodes["mastery"], str(spent["core"]), int(spent["mastery"]))

func _draw_talent_small_card(rect: Rect2, node: Dictionary, rank: int) -> void:
	var hov: bool = rect.has_point(hover_pos)
	var max_rank: int = int(node.get("max_rank", 1))
	var full: bool = rank >= max_rank
	var rr: Rect2 = rect
	if hov:
		rr = Rect2(rect.position.x, rect.position.y - 1.0, rect.size.x, rect.size.y)
		_b01_fill(Rect2(rr.position.x, rr.position.y + 3.0, rr.size.x, rr.size.y), 12.0, Color(M_SHADOW, 0.30))
	var fill: Color = M_CARD
	var border: Color = M_BORDER
	var bw: float = 2.0
	var name_col: Color = M_INK
	if full:
		fill = Color("#e6f7ec")
		border = M_GOOD
		name_col = M_GREEN_INK
	if hov and not full:
		border = M_ORANGE
		bw = 2.4
	_b01_fill(rr, 12.0, fill)
	_b01_stroke(rr.grow(-bw * 0.5), maxf(0.0, 12.0 - bw * 0.5), border, bw)
	var x: float = rr.position.x
	var y: float = rr.position.y
	_text(_fit_text(str(node.get("name", "")), 190.0, 13), x + 12.0, y + 17.0, 13, name_col)
	_text(_fit_text(str(node.get("desc", "")), 176.0, 11), x + 12.0, y + 32.0, 11, M_GREEN_INK if full else M_INK2)
	if full:
		_clay_icon("check", Vector2(x + 272.0, y + 13.0), 15.0, M_GREEN_INK)
	else:
		if rank <= 0:
			draw_circle(Vector2(x + 272.0, y + 14.0), 4.5, M_ORANGE)
		else:
			for p in range(max_rank):
				var cx: float = x + 272.0 - float(max_rank - 1 - p) * 11.0
				draw_circle(Vector2(cx, y + 14.0), 3.5, M_GOLD if p < rank else M_TRACK)
	_text_right("%d／%d" % [rank, max_rank], x + 276.0, y + 33.0, 11, M_GOOD if full else M_MUTED)

func _draw_talent_strong_card(tree: String, rect: Rect2, node: Dictionary, rank: int, spent: Dictionary) -> void:
	var hov: bool = rect.has_point(hover_pos)
	var max_rank: int = int(node.get("max_rank", 1))
	var full: bool = rank >= max_rank
	var link: int = int(node.get("link", 0))
	var link_node: Dictionary = GameData.TALENT_NODES[tree]["small"][link]
	var link_max: int = int(link_node.get("max_rank", 1))
	var link_rank: int = int(spent["small"][link])
	var locked: bool = link_rank < link_max
	if locked:
		_b01_fill(rect, 12.0, M_SINK)
		_b01_stroke(rect.grow(-0.8), 11.2, M_BORDER_MUTED, 1.6)
		_text(_fit_text(str(node.get("name", "")), 190.0, 13), rect.position.x + 12.0, rect.position.y + 18.0, 13, M_MUTED)
		_text(_fit_text(str(node.get("desc", "")), 176.0, 11), rect.position.x + 12.0, rect.position.y + 35.0, 11, M_MUTED)
		_clay_icon("lock", Vector2(rect.position.x + 272.0, rect.position.y + 15.0), 14.0, M_MUTED)
		_text_right("需%s滿" % str(node.get("link_name", link_node.get("name", ""))), rect.position.x + 276.0, rect.position.y + 36.0, 11, M_MUTED)
		return
	var rr: Rect2 = rect
	if hov:
		rr = Rect2(rect.position.x, rect.position.y - 1.0, rect.size.x, rect.size.y)
		_b01_fill(Rect2(rr.position.x, rr.position.y + 3.0, rr.size.x, rr.size.y), 12.0, Color(M_SHADOW, 0.30))
	var fill: Color = M_CARD
	var border: Color = M_BORDER
	var bw: float = 2.0
	var name_col: Color = M_INK
	if full:
		fill = Color("#e6f7ec")
		border = M_GOOD
		name_col = M_GREEN_INK
	if hov and not full:
		border = M_ORANGE
		bw = 2.4
	_b01_fill(rr, 12.0, fill)
	_b01_stroke(rr.grow(-bw * 0.5), maxf(0.0, 12.0 - bw * 0.5), border, bw)
	var x: float = rr.position.x
	var y: float = rr.position.y
	_text(_fit_text(str(node.get("name", "")), 190.0, 13), x + 12.0, y + 18.0, 13, name_col)
	_text(_fit_text(str(node.get("desc", "")), 176.0, 11), x + 12.0, y + 35.0, 11, M_GREEN_INK if full else M_INK2)
	if full:
		_clay_icon("check", Vector2(x + 272.0, y + 14.0), 15.0, M_GREEN_INK)
	else:
		if rank <= 0:
			draw_circle(Vector2(x + 272.0, y + 15.0), 4.5, M_ORANGE)
		else:
			for p in range(max_rank):
				var cx: float = x + 272.0 - float(max_rank - 1 - p) * 13.0
				draw_circle(Vector2(cx, y + 15.0), 4.0, M_GOLD if p < rank else M_TRACK)
	_text_right("%d／%d" % [rank, max_rank], x + 276.0, y + 36.0, 11, M_GOOD if full else M_MUTED)

func _draw_talent_core_card(tree: String, rect: Rect2, node: Dictionary, state: String) -> void:
	var hov: bool = rect.has_point(hover_pos)
	var rr: Rect2 = rect
	var fill: Color = M_CARD
	var border: Color = M_BORDER
	var bw: float = 2.0
	var name_col: Color = M_INK
	var lock_icon: bool = false
	var tag: String = ""
	var tag_col: Color = M_MUTED
	var lift: bool = false
	match state:
		"chosen":
			fill = M_GOLD_SOFT
			border = M_GOLD_PRESS
			bw = 2.8
			name_col = M_GOLD_DEEP
		"available":
			tag = "10 點"
			tag_col = M_ORANGE_INK
			lift = hov
		"points":
			tag = "尚差 %d" % maxi(0, GameData.TALENT_CORE_COST - meta.talent_available())
			tag_col = M_ORANGE_INK
			lift = hov
		"locked_prereq":
			fill = M_SINK
			border = M_BORDER_MUTED
			bw = 1.6
			name_col = M_MUTED
			lock_icon = true
			var spent: Dictionary = _talent_tree_spent(tree)
			var s_sum: int = int(spent["small"][0]) + int(spent["small"][1])
			var t_sum: int = int(spent["strong"][0]) + int(spent["strong"][1])
			tag = "小 %d／5 · 強 %d／5" % [s_sum, t_sum]
		"locked_core":
			fill = M_SINK
			border = M_BORDER_MUTED
			bw = 1.6
			name_col = M_MUTED
			lock_icon = true
			tag = "已選其他核心"
		_:
			pass
	if lift:
		rr = Rect2(rect.position.x, rect.position.y - 1.0, rect.size.x, rect.size.y)
		_b01_fill(Rect2(rr.position.x, rr.position.y + 3.0, rr.size.x, rr.size.y), 12.0, Color(M_SHADOW, 0.30))
		border = M_ORANGE
		bw = 2.4
	elif hov and state == "locked_prereq":
		border = M_HOVER_BORDER
		bw = 2.0
	_b01_fill(rr, 12.0, fill)
	_b01_stroke(rr.grow(-bw * 0.5), maxf(0.0, 12.0 - bw * 0.5), border, bw)
	var x: float = rr.position.x
	var y: float = rr.position.y
	if state == "chosen":
		_b01_fill(Rect2(x, y, rr.size.x, 3.0), 1.5, M_GOLD)
	if lock_icon:
		_clay_icon("lock", Vector2(x + 22.0, y + 17.0), 14.0, M_MUTED)
		_text(_fit_text(str(node.get("name", "")), 140.0, 13), x + 38.0, y + 21.0, 13, name_col)
		_text(_fit_text(str(node.get("desc", "")), 250.0, 11), x + 12.0, y + 39.0, 11, M_MUTED)
	else:
		_text(_fit_text(str(node.get("name", "")), 190.0 if state == "chosen" else 180.0, 13), x + 12.0, y + 21.0, 13, name_col)
		_text(_fit_text(str(node.get("desc", "")), 190.0, 11), x + 12.0, y + 39.0, 11, M_INK2 if state != "chosen" else M_GOLD_DEEP)
	if state == "chosen":
		_clay_icon("star", Vector2(x + 236.0, y + 17.0), 14.0, M_GOLD_DEEP)
		var chip := Rect2(x + 244.0, y + 7.0, 36.0, 22.0)
		_b01_fill(chip, 11.0, M_GOLD)
		_b01_stroke(chip.grow(-0.8), 10.2, M_GOLD_PRESS, 1.6)
		_text_center_in("已選", chip, chip.position.y + 15.0, 11, M_GOLD_DEEP)
	elif tag != "":
		_text_right(tag, x + 276.0, y + 20.0, 11, tag_col)

func _draw_talent_mastery_card(tree: String, rect: Rect2, node: Dictionary, core_id: String, rank: int) -> void:
	var hov: bool = rect.has_point(hover_pos)
	var max_rank: int = int(node.get("max_rank", GameData.TALENT_MASTERY_MAX_RANK))
	var locked: bool = core_id == ""
	var full: bool = rank >= max_rank
	var base_name: String = str(node.get("name", "核心精研"))
	var name_txt: String = base_name
	var desc_txt: String = "需先選此版核心"
	if not locked:
		name_txt = "%s · %s" % [base_name, _talent_core_name(tree, core_id)]
		desc_txt = str(node.get("desc", ""))
		for c in GameData.TALENT_NODES[tree]["cores"]:
			if str(c.get("id", "")) == core_id:
				desc_txt = str(c.get("mastery_desc", desc_txt))
				break
	var rr: Rect2 = rect
	var fill: Color = M_CARD
	var border: Color = M_BORDER
	var bw: float = 2.0
	var name_col: Color = M_INK
	if locked:
		fill = M_SINK
		border = M_BORDER_MUTED
		bw = 1.6
		name_col = M_MUTED
	elif full:
		fill = Color("#e6f7ec")
		border = M_GOOD
		bw = 2.4
		name_col = M_GREEN_INK
	elif hov:
		rr = Rect2(rect.position.x, rect.position.y - 1.0, rect.size.x, rect.size.y)
		border = M_ORANGE
		bw = 2.4
	if rr.position.y != rect.position.y:
		_b01_fill(Rect2(rr.position.x, rr.position.y + 3.0, rr.size.x, rr.size.y), 12.0, Color(M_SHADOW, 0.30))
	_b01_fill(rr, 12.0, fill)
	_b01_stroke(rr.grow(-bw * 0.5), maxf(0.0, 12.0 - bw * 0.5), border, bw)
	var x: float = rr.position.x
	var y: float = rr.position.y
	_text(_fit_text(name_txt, 200.0, 13), x + 12.0, y + 20.0, 13, name_col)
	_text(_fit_text(desc_txt, 200.0, 11), x + 12.0, y + 37.0, 11, M_GREEN_INK if full else M_MUTED)
	for p in range(max_rank):
		var px: float = x + 218.0 + float(p % 5) * 10.0
		var py: float = y + 16.0 + (9.0 if p >= 5 else 0.0)
		draw_circle(Vector2(px, py), 3.0, M_GOLD if p < rank else M_TRACK)
	if locked:
		_clay_icon("lock", Vector2(x + 268.0, y + 16.0), 15.0, M_MUTED)
	elif full:
		_clay_icon("check", Vector2(x + 268.0, y + 16.0), 15.0, M_GREEN_INK)
	else:
		_clay_icon("star", Vector2(x + 268.0, y + 16.0), 14.0, M_GOLD)
	_text_right("%d／%d" % [rank, max_rank], x + 276.0, y + 49.0, 11, M_GREEN_INK if full else M_MUTED)


# ---------------------------------------------------------------------------
# Overlays
# ---------------------------------------------------------------------------
const HELP_SECTIONS := [
	{"title": "目標同場地", "paras": [0, 2, 13]},
	{"title": "資金、起塔同升級", "paras": [1, 4, 5]},
	{"title": "基礎波、派怪同怪獸", "paras": [3, 6, 7]},
	{"title": "漏怪淘汰同按鍵", "paras": [8, 9]},
	{"title": "收藏、經濟同天賦", "paras": [10, 11, 12]},
]


func _help_section_h(sec: Dictionary, w: float, bs: int, lh: float) -> float:
	var h: float = 24.0
	for pi in sec["paras"]:
		h += float(_wrap_text(str(HELP_TEXTS[int(pi)]), w, bs).size()) * lh + 3.0
	return h + 8.0


func _help_layout() -> Dictionary:
	var col_w: float = 380.0
	for bs in [13, 12, 11]:
		var lh: float = float(bs) + 4.0
		var heights: Array = []
		var total: float = 0.0
		for sec in HELP_SECTIONS:
			var h: float = _help_section_h(sec, col_w, bs, lh)
			heights.append(h)
			total += h
		var best_split: int = 0
		var best_max: float = 1e9
		for sp in range(0, HELP_SECTIONS.size() + 1):
			var left_sum: float = 0.0
			for i in range(sp):
				left_sum += heights[i]
			var m: float = maxf(left_sum, total - left_sum)
			if m < best_max - 0.001:
				best_max = m
				best_split = sp
		if best_max <= 668.0 or bs == 11:
			return {"split": best_split, "max": best_max, "lh": lh, "size": bs, "col_w": col_w}
	return {"split": 3, "max": 0.0, "lh": 15.0, "size": 11, "col_w": col_w}


func _draw_help_overlay() -> void:
	var fade: float = _overlay_fade()
	var b01: bool = screen == SCREEN_BATTLE
	if b01:
		draw_rect(Rect2(0, 0, 1600, 900), Color(M_SCRIM, 0.5 * fade))
	var rect := Rect2(380, 36, 840, 828)
	_clay_modal(rect, M_ORANGE, not b01)
	_text("玩法說明", 420, 88, 26, M_INK)
	var layout: Dictionary = _help_layout()
	var bs: int = int(layout["size"])
	var lh: float = float(layout["lh"])
	var split: int = int(layout["split"])
	var col_w: float = float(layout["col_w"])
	var col_x: Array = [408.0, 408.0 + col_w + 24.0]
	var col_y: Array = [120.0, 120.0]
	for sec_i in range(HELP_SECTIONS.size()):
		var sec: Dictionary = HELP_SECTIONS[sec_i]
		var col: int = 0 if sec_i < split else 1
		var x: float = float(col_x[col])
		var y: float = float(col_y[col])
		_text(str(sec["title"]), x, y + 15.0, 15, M_ORANGE_INK)
		y += 24.0
		for pi in sec["paras"]:
			for ln in _wrap_text(str(HELP_TEXTS[int(pi)]), col_w, bs):
				_text(str(ln), x, y + float(bs), bs, M_INK)
				y += lh
			y += 3.0
		col_y[col] = y + 8.0
	_clay_button(_help_close_rect(), "閂埋（Esc）", "secondary", true, 15)

func _draw_pause_overlay() -> void:
	draw_rect(Rect2(0, 0, 1600, 900), Color(0.18, 0.13, 0.17, 0.55))
	var rect := Rect2(560, 220, 480, 420)
	_b01_panel(rect, 20.0, B01_CARD, B01_INK, 3.0, true)
	_text_center_at("暫停", 800, 290, 32, B01_INK)
	_b01_button(_pause_resume_rect(), "繼續（Space／Esc）", B01_GREEN_BTN, B01_GREEN_INK, true, 16)
	_b01_button(_pause_help_rect(), "玩法說明（H）", B01_BTN, B01_INK, true, 16)
	_b01_button(_pause_restart_rect(), "重新開始", B01_BTN, B01_INK, true, 16)
	_b01_button(_pause_menu_rect(), "返主選單", B01_PINK, Color("#8c3542"), true, 16)
	_text_center_at(_fit_text(_pause_talent_summary(), 440.0, 13), 800, 598, 13, B01_MUTED)


## 暫停頁天賦摘要：「已啟用天賦：%s」，有點未用時加「（剩 %d 點未用）」。
func _pause_talent_summary() -> String:
	var s: String = "已啟用天賦：%s" % meta.talent_short_summary()
	var avail: int = meta.talent_available()
	if avail > 0:
		s += "（剩 %d 點未用）" % avail
	return s


## 結算 y520 尾綴：「 · 歷練 +%d」（forfeit／已發放時為空）。
## 備註（假設）：apply_match 封頂時 xp_match 仍係名次分（例 120）而實際所得 xp = 0，
## 所以 xp_match > 0 代表今場應有歷練，xp <= 0 代表已封頂。
func _result_xp_suffix() -> String:
	if last_result_xp_match <= 0:
		return ""
	if last_result_xp <= 0:
		return " · 歷練已封頂"
	return " · 歷練 +%d" % last_result_xp


## 結算 y548 尾綴：「升至 Lv %d（天賦點 +%d）」（冇升級為空）。
func _result_levelup_suffix() -> String:
	if last_result_levels_gained <= 0:
		return ""
	return "升至 Lv %d（天賦點 +%d）" % [last_result_level_after, last_result_points_gained]


## 置中畫「主文＋尾綴」兩色行（結算用）。
func _draw_centered_pair(main_text: String, main_col: Color, suffix: String, suffix_col: Color, cx: float, baseline_y: float, size: int) -> void:
	var lw: float = _text_w(main_text, size) + _text_w(suffix, size)
	var lx: float = cx - lw * 0.5
	_text(main_text, lx, baseline_y, size, main_col)
	if suffix != "":
		_text(suffix, lx + _text_w(main_text, size), baseline_y, size, suffix_col)


func _draw_result_overlay() -> void:
	draw_rect(Rect2(0, 0, 1600, 900), Color(0.18, 0.13, 0.17, 0.55))
	var rect := Rect2(440, 170, 720, 540)
	_b01_panel(rect, 20.0, B01_CARD, B01_INK, 3.0, true)
	var tcol: Color = B01_GOLDY if last_result_won else B01_INK
	if not last_result_won and not last_result_draw:
		tcol = B01_RED
	_text_center_at(last_result_title, 800, 228, 34, tcol)
	var sub: String = ""
	match last_result_reason:
		"time":
			var end_tl: float = sim.match_end_time() if sim != null and sim.state != null else float(GameData.MATCH_TIME_LIMIT) + float(GameData.OVERTIME_DURATION)
			if sim != null and sim.state != null and float(sim.state.overtime) > 1e-6:
				sub = "加時結束（%s）· 按剩餘生命排名" % _fmt_time(end_tl)
			else:
				sub = "時間到（%s）· 按剩餘生命排名" % _fmt_time(end_tl)
		"lastStanding":
			sub = "最後生還者勝出"
		"allEliminated":
			sub = "全部淘汰"
		_:
			sub = "你已被淘汰 · 可以留低觀戰"
	_text_center_at(sub, 800, 260, 14, B01_MUTED)
	# 排名表
	var head_y: float = 296.0
	_text_center_at("名次", 482, head_y, 12, B01_MUTED)
	_text("營", 548, head_y, 12, B01_MUTED)
	_text_right("剩餘生命", 800, head_y, 12, B01_MUTED)
	_text_right("擊殺賞金", 920, head_y, 12, B01_MUTED)
	_text_right("淘汰時間", 1120, head_y, 12, B01_MUTED)
	var human_id: String = _human_id()
	var human_row: Dictionary = {}
	for i in range(4):
		var row_rect := Rect2(460, 306.0 + float(i) * 38.0, 680.0, 34.0)
		if i < last_result_rows.size():
			var e: Dictionary = last_result_rows[i]
			var pid: String = str(e.get("player", ""))
			var is_me: bool = pid == human_id
			if is_me:
				human_row = e
			var fill: Color = Color("#fff3da") if i % 2 == 0 else Color("#ffe9c9")
			if is_me:
				fill = GameData.faction_color(human_id).lerp(B01_CARD, 0.72)
			_b01_fill(row_rect, 8.0, fill)
			if is_me:
				_b01_stroke(row_rect.grow(-1.2), 6.8, GameData.faction_color(human_id).darkened(0.12), 2.0)
			var ty: float = row_rect.position.y + 23.0
			var rk: int = int(e.get("rank", i + 1))
			_text_center_at("%d" % rk, 482, ty, 15, B01_GOLD if rk == 1 else B01_INK)
			var fname: String = "%s（你）" % GameData.faction_name(pid) if is_me else GameData.faction_name(pid)
			_text(_fit_text(fname, 190.0, 14), 548, ty, 14, GameData.faction_color(pid).darkened(0.12))
			var hp_val: int = int(e.get("hp", 0))
			_text_right("%d" % hp_val, 800, ty, 14, B01_INK if bool(e.get("alive", false)) else B01_MUTED)
			var kb: int = int(e.get("killed_bounty", 0))
			_text_right("+%d" % kb, 920, ty, 14, B01_GOLDY if kb > 0 else B01_MUTED)
			if bool(e.get("alive", false)):
				_text_right("存活", 1120, ty, 13, B01_GOOD)
			else:
				_text_right(_fmt_time(float(e.get("eliminated_at", 0.0))), 1120, ty, 13, B01_MUTED)
		else:
			_text_center_at("-", 482, row_rect.position.y + 23.0, 14, B01_MUTED)
	if not human_row.is_empty():
		_text_center_at("你：第 %d 名 · 剩餘生命 %d · 擊殺賞金 +%d" % [int(human_row.get("rank", last_result_rank)), int(human_row.get("hp", 0)), int(human_row.get("killed_bounty", 0))], 800, 492, 15, B01_INK)
	var silver_line: String = ""
	var silver_col: Color = B01_GOLDY
	var silver_size: int = 15
	if last_result_silver > 0 and last_result_chest_gems > 0:
		silver_line = "銀幣 +%s · 寶箱 +1 → +%d 寶石" % [_fmt_thousands(last_result_silver), last_result_chest_gems]
	elif last_result_silver > 0 and last_result_chest > 0:
		silver_line = "銀幣 +%s · 寶箱 +1（去「卡牌收藏」開箱）" % _fmt_thousands(last_result_silver)
	elif last_result_silver > 0:
		silver_line = "銀幣 +%s" % _fmt_thousands(last_result_silver)
	else:
		silver_line = "今場獎勵已經發放"
		silver_col = B01_MUTED
		silver_size = 14
	var xp_suffix: String = _result_xp_suffix()
	if online_result_mode:
		_text_center_at("連線測試對局：唔計聯賽分、冇銀幣／寶箱獎勵", 800, 520, 14, B01_MUTED)
	elif xp_suffix != "" and last_result_silver > 0:
		_draw_centered_pair(silver_line, silver_col, xp_suffix, B01_GOLDY, 800.0, 520.0, silver_size)
	else:
		_text_center_at(silver_line, 800, 520, silver_size, silver_col)
	# 聯賽行（y568）
	var div_after_name: String = str(last_result_division_after.get("name", ""))
	var league_main: String = ""
	var league_col: Color = B01_MUTED
	var league_suffix: String = ""
	var league_suffix_col: Color = B01_MUTED
	if last_result_placing and last_result_placement_completed:
		league_main = "定級完成：%s（%s 分）" % [div_after_name, _fmt_thousands(last_result_after)]
		league_col = B01_GOOD
	elif last_result_placing:
		var done_n: int = clampi(GameData.LEAGUE_PLACEMENT_MATCHES - last_result_placement_left, 0, GameData.LEAGUE_PLACEMENT_MATCHES)
		league_main = "定級賽 %d／%d · 聯賽分 %s → %s" % [done_n, GameData.LEAGUE_PLACEMENT_MATCHES, _signed_delta(last_result_delta), _fmt_thousands(last_result_after)]
		league_col = B01_GOLDY if last_result_delta > 0 else B01_MUTED
	elif last_result_bottom_protected:
		league_main = "聯賽分 ±0（墊底保護）→ %s（%s）" % [_fmt_thousands(last_result_after), div_after_name]
		league_col = B01_MUTED
	else:
		league_main = "聯賽分 %s → %s（%s）" % [_signed_delta(last_result_delta), _fmt_thousands(last_result_after), div_after_name]
		if last_result_streak_bonus > 0 and last_result_delta > 0:
			league_main = "聯賽分 %s（連勝 +%d）→ %s（%s）" % [_signed_delta(last_result_delta), last_result_streak_bonus, _fmt_thousands(last_result_after), div_after_name]
		if last_result_delta > 0:
			league_col = B01_GOLDY
		elif last_result_delta < 0:
			league_col = B01_RED
		else:
			league_col = B01_MUTED
		if last_result_promoted:
			league_suffix += " · 升上 %s" % div_after_name
			league_suffix_col = B01_GOOD
		elif last_result_demoted:
			league_suffix += " · 跌到 %s" % div_after_name
			league_suffix_col = B01_RED
		if last_result_clamped:
			league_main += "（最低 0 分）"
		if last_result_shield_protected:
			league_suffix += " · 護段生效"
	if online_result_mode:
		_text_center_at("伺服器權威結算 · 名次由 server 判定", 800, 568, 13, B01_MUTED)
	elif league_main != "":
		var lw: float = _text_w(league_main, 14) + (_text_w(league_suffix, 14) if league_suffix != "" else 0.0)
		var lx: float = 800.0 - lw * 0.5
		_text(league_main, lx, 568.0, 14, league_col)
		if league_suffix != "":
			_text(league_suffix, lx + _text_w(league_main, 14), 568.0, 14, league_suffix_col)
	var sub548: String = ""
	var col548: Color = B01_MUTED
	var size548: int = 13
	if _result_watch_available():
		sub548 = "你已被淘汰，可以留低觀戰到最後。"
	elif sim != null and sim.state.winner != null and str(sim.state.winner) != "":
		sub548 = "勝出：%s 營" % GameData.faction_name(str(sim.state.winner))
		size548 = 14
	var lv_suffix: String = _result_levelup_suffix()
	if lv_suffix != "":
		if sub548 != "":
			_draw_centered_pair(sub548, col548, " · " + lv_suffix, B01_GOOD, 800.0, 548.0, size548)
		else:
			_text_center_at(lv_suffix, 800, 548, 14, B01_GOOD)
	elif sub548 != "":
		_text_center_at(sub548, 800, 548, size548, col548)
	_b01_button(_result_rematch_rect(), "重新連線" if online_result_mode else "再嚟一場", B01_GREEN_BTN, B01_GREEN_INK, true, 17)
	if _result_watch_available():
		_b01_button(_result_watch_rect(), "觀戰", B01_SKY, Color("#1f6a9c"), true, 17)
	_b01_button(_result_menu_rect(), "主選單", B01_PINK, Color("#8c3542"), true, 17)


# ---------------------------------------------------------------------------
# 聯賽／賽季結算／商店／寶石確認／任務／中途離開確認
# ---------------------------------------------------------------------------
func _draw_balance_line(right_x: float, baseline_y: float, size: int = 15) -> void:
	var cy: float = baseline_y - 5.0
	var h: float = 30.0
	var fs: int = clampi(size - 1, 12, 14)
	var silver_s: String = _fmt_thousands(meta.get_silver())
	var silver_w: float = 12.0 + 18.0 + 5.0 + maxf(_text_w(silver_s, fs), 8.0) + 14.0
	var gem_s: String = _fmt_thousands(meta.get_gems())
	var gem_w: float = 12.0 + 18.0 + 5.0 + maxf(_text_w(gem_s, fs), 8.0) + 14.0
	var gem_r := Rect2(right_x - gem_w, cy - h * 0.5, gem_w, h)
	var silver_r := Rect2(gem_r.position.x - 8.0 - silver_w, cy - h * 0.5, silver_w, h)
	_clay_panel(silver_r, h * 0.5, M_CREAM, M_BORDER_SOFT, 1.6, false)
	_clay_icon("silver", Vector2(silver_r.position.x + 21.0, cy), 18.0, M_INK)
	_text(silver_s, silver_r.position.x + 35.0, cy + float(fs) * 0.36, fs, M_INK)
	_clay_panel(gem_r, h * 0.5, M_CREAM, M_BORDER_SOFT, 1.6, false)
	_clay_icon("gem", Vector2(gem_r.position.x + 21.0, cy), 18.0, M_INK)
	_text(gem_s, gem_r.position.x + 35.0, cy + float(fs) * 0.36, fs, M_INK)

func _draw_league() -> void:
	_meta_bg("")
	var season: String = meta.current_season_id()
	var days_left: int = meta.days_left_in_season()
	var sub: String = "%s 賽季 · 剩 %d 日 · 本地時間 1 號 00:00 結算" % [season, days_left]
	if meta.season_clock_back():
		sub += "（系統日期早過賽季）"
	_meta_header("聯賽", sub, "", 68.0)
	_clay_button(_league_back_rect(), "返回（Esc）", "secondary", true, 15)
	_clay_button(_league_play_rect(), "開始對戰（Enter）", "primary", true, 17, "play")
	# 左面板：段位、進度、本季數據、獎勵
	var lp := Rect2(68, 96, 440, 724)
	var pts: int = int(meta.ranked.get("points", 0))
	var div: Dictionary = GameData.league_division_for(pts)
	var dc_v = div.get("color", M_MUTED)
	var div_col: Color = dc_v if dc_v is Color else M_MUTED
	var major: String = str(div.get("major", ""))
	var deep_by_major := {
		"見習": Color("#5a6a7a"),
		"先鋒": Color("#8a4f2a"),
		"精英": Color("#4a5a70"),
		"統帥": Color("#7a5200"),
		"傳奇": Color("#5a3a80"),
	}
	var div_deep: Color = deep_by_major.get(major, div_col.darkened(0.35))
	var is_top: bool = bool(div.get("top", false))
	_clay_panel(lp, 22.0, M_CARD, M_BORDER, 2.4, true)
	_b01_fill(Rect2(lp.position.x + 20.0, lp.position.y - 3.0, lp.size.x - 40.0, 8.0), 4.0, div_col)
	_text("聯賽段位", 88, 122, 12, M_MUTED)
	_text(str(div.get("name", "")), 88, 160, 32, div_deep)
	_text(_fmt_thousands(pts), 88, 216, 44, M_GOLD)
	if is_top:
		_text_right("傳奇 I 頂", 488, 212, 13, M_MUTED)
	else:
		var gap: int = int(div.get("next_at", pts)) - pts
		_text_right("升 %s：仲差 %s" % [str(div.get("next_name", "")), _fmt_thousands(gap)], 488, 212, 13, M_GOOD)
	var bar := Rect2(88, 236, 400, 14)
	var pct: float = 1.0
	if not is_top:
		var lo: int = int(div.get("floor", 0))
		var hi: int = int(div.get("next_at", lo + 1))
		pct = clampf(float(pts - lo) / float(maxi(1, hi - lo)), 0.0, 1.0)
	_clay_progress(bar, pct, div_col)
	if is_top:
		_text("已到頂", 88, 270, 11, M_MUTED)
	else:
		_text("升 %s @ %s" % [str(div.get("next_name", "")), _fmt_thousands(int(div.get("next_at", 0)))], 88, 270, 11, M_MUTED)
	var bottom_name: String = GameData.league_division_name(int(div.get("major_index", 0)) * 3)
	_text_right("跌 %s @ %s" % [bottom_name, _fmt_thousands(int(div.get("major_floor", 0)))], 488, 270, 11, M_MUTED)
	draw_rect(Rect2(88, 288, 400, 2), M_BORDER_SOFT)
	var season_peak: int = maxi(int(meta.ranked.get("season_peak", 0)), pts)
	var rows: Array = [
		["本季場數", str(int(meta.ranked.get("season_matches", 0)))],
		["第 1 名", str(int(meta.ranked.get("season_wins", 0)))],
		["頭 3 名", str(int(meta.ranked.get("season_podiums", 0)))],
		["本季最高分", _fmt_thousands(season_peak)],
		["歷史最高", _fmt_thousands(int(meta.ranked.get("peak_points", 0)))],
	]
	for i in range(rows.size()):
		var ly: float = 312.0 + float(i) * 26.0
		_text(str(rows[i][0]), 88, ly, 13, M_INK2)
		_text_right(str(rows[i][1]), 488, ly, 14, M_INK)
	draw_rect(Rect2(88, 436, 400, 2), M_BORDER_SOFT)
	_text("今季獎勵（月底自動派）", 88, 462, 13, M_GOLD_DEEP)
	var rw_v = GameData.SEASON_REWARDS.get(major, GameData.SEASON_REWARDS["見習"])
	var rw: Dictionary = rw_v if rw_v is Dictionary else GameData.SEASON_REWARDS["見習"]
	var rw_title: String = str(rw.get("title", ""))
	_draw_silver_icon(Vector2(98, 486), 5.5)
	_text("銀幣 %s" % _fmt_thousands(int(rw.get("silver", 0))), 112, 490, 13, M_INK)
	_draw_gem_icon(Vector2(98, 512), 5.5)
	_text("寶石 %d" % int(rw.get("gems", 0)), 112, 516, 13, M_INK)
	_clay_icon("chest", Vector2(98, 538), 15.0, M_INK)
	_text("寶箱 ×%d" % int(rw.get("chests", 0)), 112, 542, 13, M_INK)
	_clay_icon("star", Vector2(98, 564), 14.0, M_GOLD if rw_title != "" else M_TRACK)
	_text(("稱號：%s" % rw_title) if rw_title != "" else "稱號：—", 112, 568, 13, M_GOLD_DEEP if rw_title != "" else M_MUTED)
	if major == "傳奇":
		_text("前 10%%（頭 %d 名）：銀幣 +%s、寶石 +%d" % [GameData.LEAGUE_TOP10_NAMES, _fmt_thousands(GameData.LEAGUE_TOP10_SILVER), GameData.LEAGUE_TOP10_GEMS], 88, 594, 12, M_GOOD)
	var today_n: int = 0
	if str(meta.ranked.get("ranked_day", "")) == meta.today_string():
		today_n = int(meta.ranked.get("ranked_today", 0))
	_text("每日遞減：今日聯賽場數 %d／%d（第 %d 場起正分 ×0.6）" % [today_n, GameData.LEAGUE_DIMINISH_FULL, GameData.LEAGUE_DIMINISH_FULL + 1], 88, 620, 12, M_MUTED)
	_text("軟重置：季末聯賽分 ×0.4，重新爬", 88, 644, 12, M_MUTED)
	var shield_s: String = "已用" if bool(meta.ranked.get("shield_used", false)) else "未用"
	_text("護段：今季 %s" % shield_s, 88, 668, 12, M_MUTED)
	var pl: int = int(meta.ranked.get("placement_left", 0))
	_text(("定級賽：仲差 %d 場" % pl) if pl > 0 else "定級完成", 88, 692, 12, M_MUTED)
	var hbox := Rect2(88, 716, 400, 88)
	_clay_panel(hbox, 14.0, M_CREAM, M_BORDER_SOFT, 1.6, false)
	_text("聯賽對手係本機模擬嘅 AI 幽靈玩家（40 個），", 102, 750, 12, M_INK2)
	_text("唔係真人連線；分數同獎勵只存喺你部機。", 102, 776, 12, M_INK2)
	# 右面板：41 人榜
	var rp := Rect2(528, 96, 1004, 724)
	_clay_panel(rp, 22.0, M_CARD, M_BORDER, 2.4, true)
	_text_center_at("名次", 570, 126, 12, M_MUTED)
	_text("玩家", 620, 126, 12, M_MUTED)
	_text("段位", 1010, 126, 12, M_MUTED)
	_text_right("聯賽分", 1440, 126, 12, M_MUTED)
	var total: int = 1 + GameData.LEAGUE_GHOST_COUNT
	_text_right("第 %d／%d 名" % [meta.player_rank(), total], 1512, 126, 13, M_INK)
	draw_rect(Rect2(544, 134, 972, 2), M_BORDER_SOFT)
	var entries: Array = meta.leaderboard()
	var max_scroll: int = maxi(0, entries.size() - 15)
	var scroll: int = clampi(league_scroll, 0, max_scroll)
	var frame_id: String = meta.equipped_cosmetic("frame")
	var pastels: Array = [Color("#c9e9fa"), Color("#ffd6da"), Color("#c8f0d6"), Color("#ffe1bd")]
	for slot in range(15):
		var j: int = scroll + slot
		if j >= entries.size():
			break
		var e: Dictionary = entries[j]
		var is_me: bool = bool(e.get("is_player", false))
		var row: Rect2 = _league_row_rect(slot)
		var ry: float = row.position.y
		var ty: float = ry + 21.5
		if is_me:
			_b01_fill(row, 10.0, Color("#fff0c9"))
			_b01_stroke(row.grow(-1.0), 9.0, M_GOLD_PRESS, 2.0)
		else:
			_b01_fill(row, 10.0, M_CARD if (j % 2) == 0 else M_CREAM)
		var rk: int = int(e.get("rank", j + 1))
		var rc := Vector2(570.0, ry + 17.0)
		if rk == 1 or rk == 2 or rk == 3:
			var badge_col: Color = M_GOLD if rk == 1 else (M_SILVER if rk == 2 else Color("#c98b5a"))
			draw_circle(rc, 10.5, badge_col)
			draw_arc(rc, 10.5, 0.0, TAU, 24, M_BORDER, 1.8, true)
			_text_center_at(str(rk), rc.x, ry + 21.3, 12, M_INK)
		else:
			_text_center_at(str(rk), rc.x, ty, 13, M_INK2)
		var c := Vector2(612.0, ry + 17.0)
		var score: int = int(e.get("score", 0))
		if is_me:
			draw_circle(c, 13.0, M_PEACH)
			draw_arc(c, 13.0, 0.0, TAU, 28, M_BORDER, 2.0, true)
			if frame_id == "frame_gold":
				draw_arc(c, 15.5, 0.0, TAU, 32, M_GOLD, 2.6, true)
			elif frame_id == "frame_frost":
				draw_arc(c, 15.5, 0.0, TAU, 32, M_SKY_LINE, 2.6, true)
			_text_center_at("你", c.x, ry + 21.0, 11, M_INK)
			var chip := Rect2(630, ry + 6.0, 38, 22)
			_b01_fill(chip, 11.0, M_PEACH)
			_b01_stroke(chip.grow(-0.8), 10.2, M_GOLD_PRESS, 1.6)
			_text_center_at("你", chip.position.x + chip.size.x * 0.5, ry + 21.5, 13, M_GOLD_DEEP)
		else:
			var av_col: Color = pastels[j % pastels.size()]
			draw_circle(c, 13.0, av_col)
			draw_arc(c, 13.0, 0.0, TAU, 28, M_BORDER, 2.0, true)
			_text_center_at(str(e.get("initial", "?")), c.x, ry + 21.0, 11, M_INK)
			_text(_fit_text(str(e.get("name", "")), 340.0, 13), 632, ty, 13, M_INK)
		var dname: String = str(GameData.league_division_for(score).get("name", ""))
		_text(dname, 1010, ty, 13, M_INK2)
		_text_right(_fmt_thousands(score), 1440, ty, 14 if is_me else 13, M_GOLD_DEEP if is_me else M_INK)
	var track: Rect2 = _league_scroll_track_rect()
	_b01_fill(track, 2.0, M_TRACK)
	if max_scroll > 0:
		var thumb_h: float = track.size.y * 15.0 / float(entries.size())
		var thumb_y: float = track.position.y + (track.size.y - thumb_h) * (float(scroll) / float(max_scroll))
		_b01_fill(Rect2(track.position.x, thumb_y, track.size.x, thumb_h), 2.0, Color("#c49a70"))
	draw_rect(Rect2(544, 724, 972, 2), M_BORDER_SOFT)
	_text("排名只計聯賽分；同分時你排先。", 544, 750, 12, M_INK2)
	_text("獎勵喺下月 1 號 00:00 後第一次開 game 自動派發。", 544, 772, 12, M_INK2)
	_text("幽靈玩家每日線性追上目標分（基準：上季最高分 ×0.8，最少 300）。", 544, 794, 12, M_INK2)

func _draw_season_settle() -> void:
	var panel: Rect2 = _season_settle_panel_rect()
	var ls_v = meta.ranked.get("last_settlement", null)
	var ls: Dictionary = ls_v if ls_v is Dictionary else {}
	var division: String = str(ls.get("division", ""))
	var sub_name: String = str(ls.get("sub", ""))
	var mc_v = GameData.LEAGUE_MAJOR_COLORS.get(division, GameData.COL_BORDER)
	var major_col: Color = mc_v if mc_v is Color else GameData.COL_BORDER
	var accent: Color = major_col.darkened(0.25)
	_clay_modal(panel, accent)
	var px: float = panel.position.x
	var py: float = panel.position.y
	_text("賽季結算 · %s" % str(ls.get("season", "")), px + 24.0, py + 52.0, 22, M_INK)
	_b01_panel(Rect2(px + 24.0, 300.0, 472.0, 58.0), 14.0, M_CREAM, M_BORDER_SOFT, 1.6, false)
	_text_center_in(_fit_text("%s %s" % [division, sub_name], 440.0, 28), Rect2(px + 24.0, 300.0, 472.0, 58.0), 334.0, 28, accent.darkened(0.15))
	_text_center_at("第 %d／%d 名 · 聯賽分 %s" % [int(ls.get("rank", 0)), int(ls.get("ghosts", 1 + GameData.LEAGUE_GHOST_COUNT)), _fmt_thousands(int(ls.get("points", 0)))], 800, 382, 13, M_INK2)
	draw_rect(Rect2(564, 398, 472, 2), M_BORDER_SOFT)
	_text("今季獎勵（已自動領取）", 564, 426, 13, M_GOLD_DEEP)
	_draw_silver_icon(Vector2(572, 449), 5.0)
	_text("銀幣 +%s" % _fmt_thousands(int(ls.get("silver", 0))), 586, 454, 14, M_INK)
	_draw_gem_icon(Vector2(572, 475), 5.0)
	_text("寶石 +%d" % int(ls.get("gems", 0)), 586, 480, 14, M_INK)
	var chests_n: int = int(ls.get("chests", 0))
	var chest_gems: int = int(ls.get("chest_gems", 0))
	_clay_icon("chest", Vector2(572.0, 501.0), 16.0, M_INK)
	if chest_gems > 0:
		_text("寶箱 ×%d → 已轉 +%d 寶石" % [chests_n, chest_gems], 586, 506, 14, M_INK)
	else:
		_text("寶箱 ×%d（已入收藏）" % chests_n, 586, 506, 14, M_INK)
	var title_s: String = str(ls.get("title", ""))
	if title_s != "":
		_text("稱號「%s」" % title_s, 564, 532, 14, M_GOLD_DEEP)
	else:
		_text("稱號：—", 564, 532, 14, M_MUTED)
	if bool(ls.get("top10", false)):
		_text("傳奇前 10%%：銀幣 +%s、寶石 +%d" % [_fmt_thousands(int(ls.get("top10_silver", 0))), int(ls.get("top10_gems", 0))], 564, 556, 14, M_GOOD)
	draw_rect(Rect2(564, 572, 472, 2), M_BORDER_SOFT)
	_text("聯賽分 %s → %s（×0.4 軟重置；歷史最高保留）" % [_fmt_thousands(int(ls.get("points", 0))), _fmt_thousands(int(ls.get("carry", 0)))], 564, 594, 12, M_INK2)
	_text("新賽季 %s 已經開始，由 %s 分重新爬。" % [str(meta.ranked.get("season", "")), _fmt_thousands(int(ls.get("carry", 0)))], 564, 614, 12, M_INK2)
	_clay_button(_season_settle_btn_rect(), "繼續（Enter）", "gold", true, 17)


func _draw_shop_icon(typ: String, item_id: String, c: Vector2) -> void:
	match typ:
		"frame":
			var ring: Color = Color("#ffd166") if item_id == "frame_gold" else M_SKY_LINE
			var sq := Rect2(c.x - 10.0, c.y - 10.0, 20.0, 20.0)
			_b01_fill(sq, 6.0, M_CREAM)
			_b01_stroke(sq.grow(-1.0), 5.0, M_BORDER, 1.4)
			_b01_stroke(Rect2(c.x - 7.0, c.y - 7.0, 14.0, 14.0), 4.0, ring, 3.0)
		"theme":
			var bg: Color = Color("#dbe6fb") if item_id == "theme_night" else Color("#ffe0cc")
			var sq2 := Rect2(c.x - 10.0, c.y - 10.0, 20.0, 20.0)
			_b01_fill(sq2, 6.0, bg)
			_b01_stroke(sq2.grow(-0.8), 5.2, M_BORDER, 1.4)
			_clay_icon("spark", Vector2(c.x, c.y), 11.0, M_GOLD)
		"title":
			_clay_icon("trophy", c, 20.0, M_GOLD)
		"chest":
			_clay_icon("chest", c, 20.0, M_INK)
		"silver":
			_clay_icon("silver", c, 20.0, M_INK)
		_:
			_clay_icon("bag", c, 20.0, M_INK)

func _draw_shop() -> void:
	var panel: Rect2 = _shop_panel_rect()
	_clay_modal(panel, M_ORANGE, true)
	_text("商店", 348.0, 158.0, 24, M_INK)
	_draw_balance_line(1216.0, 158.0, 15)
	_clay_close_btn(_shop_close_rect())
	var silver_have: int = meta.get_silver()
	var gem_have: int = meta.get_gems()
	var cards_max: bool = meta.all_cards_max()
	for i in range(9):
		var item_id: String = _shop_item_id(i)
		if item_id == "":
			continue
		var def: Dictionary = GameData.cosmetic_def(item_id)
		var typ: String = str(def.get("type", ""))
		var cell: Rect2 = _shop_cell_rect(i)
		var x: float = cell.position.x
		var y: float = cell.position.y
		var sold_out: bool = typ == "chest" and cards_max
		var owned: bool = typ != "chest" and typ != "silver" and meta.owns_cosmetic(item_id)
		var equipped: bool = owned and meta.equipped_cosmetic(typ) == item_id
		var selected: bool = i == shop_index
		var hovered: bool = cell.has_point(hover_pos)
		var dy: float = -2.0 if hovered and not selected else 0.0
		var price: int = int(def.get("price", 0))
		var currency: String = str(def.get("currency", "gems"))
		if selected:
			_clay_card(cell, "selected", false, M_BORDER_SOFT, Color("#e6f7ec") if equipped else Color(0, 0, 0, 0))
		elif equipped:
			_clay_card(cell, "normal", hovered, M_ORANGE if hovered else M_GOOD, Color("#e6f7ec"))
		elif sold_out:
			_clay_card(cell, "normal", hovered, M_BORDER_SOFT, M_SINK)
		else:
			_clay_card(cell, "normal", hovered)
		_draw_shop_icon(typ, item_id, Vector2(x + 28.0, y + 19.0 + dy))
		var disp_name: String = str(def.get("name", item_id))
		if typ == "frame" or typ == "theme" or typ == "title":
			disp_name = "%s「%s」" % [_slot_label(typ), disp_name]
		var chip_w: float = 0.0
		if equipped:
			chip_w = 72.0
		elif sold_out:
			chip_w = 62.0
		var max_name_w: float = 224.0 if chip_w <= 0.0 else (218.0 - chip_w)
		var name_col: Color = M_MUTED if sold_out else M_INK
		_text(_fit_text(disp_name, max_name_w, 16), x + 44.0, y + 25.0 + dy, 16, name_col)
		if equipped:
			var chip := Rect2(x + cell.size.x - 16.0 - chip_w, y + 11.0 + dy, chip_w, 24.0)
			_b01_fill(chip, 12.0, M_MINT)
			_b01_stroke(chip.grow(-0.8), 11.2, M_GOOD, 1.6)
			_clay_icon("check", Vector2(chip.position.x + 14.0, chip.position.y + 12.0), 14.0, M_GREEN_INK)
			_text("已裝備", chip.position.x + 25.0, chip.position.y + 16.0, 12, M_GREEN_INK)
		elif sold_out:
			var chip2 := Rect2(x + cell.size.x - 16.0 - chip_w, y + 11.0 + dy, chip_w, 24.0)
			_b01_fill(chip2, 12.0, M_CARD)
			_b01_stroke(chip2.grow(-0.8), 11.2, M_BORDER_SOFT, 1.6)
			_text_center_in("已售罄", chip2, chip2.position.y + 16.0, 12, M_INK2)
		_text(_fit_text(str(def.get("desc", "")), 252.0, 12), x + 16.0, y + 47.0 + dy, 12, M_INK2)
		if price < 0:
			_text("聯賽賽季獎勵", x + 16.0, y + 72.0 + dy, 12, M_INK2)
		else:
			var can_pay: bool = true
			var unit_s: String = "寶石"
			var num_s: String = str(price)
			if currency == "silver":
				num_s = _fmt_thousands(price)
				unit_s = "銀幣"
				can_pay = silver_have >= price
				_clay_icon("silver", Vector2(x + 24.0, y + 66.0 + dy), 16.0, M_INK)
			else:
				can_pay = gem_have >= price
				_clay_icon("gem", Vector2(x + 24.0, y + 66.0 + dy), 16.0, M_INK)
			var price_col: Color = M_INK if can_pay else M_RED
			_text(num_s, x + 37.0, y + 71.0 + dy, 14, price_col)
			_text(unit_s, x + 41.0 + _text_w(num_s, 14), y + 71.0 + dy, 12, M_MUTED)
		# 掣
		var buy: Rect2 = _shop_buy_rect(i)
		var label: String = ""
		var btn_kind: String = "secondary"
		var enabled: bool = false
		if sold_out:
			label = "已售罄"
		elif typ == "chest" or typ == "silver":
			if gem_have >= price:
				label = "購買（%d 寶石）" % price
				btn_kind = "gold"
				enabled = true
			else:
				label = "寶石不足"
		elif price < 0:
			label = "賽季獎勵"
		elif owned:
			if equipped:
				label = "已裝備"
			else:
				label = "裝備"
				btn_kind = "primary"
				enabled = true
		elif currency == "silver":
			if silver_have >= price:
				label = "購買（%s 銀幣）" % _fmt_thousands(price)
				btn_kind = "gold"
				enabled = true
			else:
				label = "銀幣不足"
		else:
			if gem_have >= price:
				label = "購買（%d 寶石）" % price
				btn_kind = "gold"
				enabled = true
			else:
				label = "寶石不足"
		_clay_button(buy, label, btn_kind, enabled, 13)
	# 裝備條
	var eqbar := Rect2(348, 682, 904, 44)
	_clay_panel(eqbar, 14.0, M_CREAM, M_BORDER_SOFT, 1.6, false)
	_text("目前稱號", 364.0, 710.0, 14, M_INK2)
	var cur_title_id: String = meta.equipped_cosmetic("title")
	var cur_title: String = GameData.cosmetic_name(cur_title_id) if cur_title_id != "" else "無"
	_text(cur_title, 450.0, 710.0, 16, M_INK if cur_title_id != "" else M_MUTED)
	_clay_button(_shop_title_cycle_rect(), "切換稱號（T）", "secondary", true, 12)
	_text("↑↓←→ 揀 · Enter 揀／買 · T 切換稱號 · Esc 關", 348.0, 762.0, 12, M_MUTED)
	if shop_message_timer > 0.0 and shop_message != "":
		_clay_toast(shop_message, shop_message_col, 20.0, shop_message_timer, 2.6)

func _draw_gem_confirm() -> void:
	var panel: Rect2 = _gem_confirm_panel_rect()
	var info: Dictionary = _gem_confirm_info()
	var is_silver: bool = bool(info.get("is_silver", false))
	_clay_modal(panel, M_SILVER if is_silver else M_SKY)
	_text("確認購買", panel.position.x + 24.0, panel.position.y + 52.0, 22, M_INK)
	_text(_fit_text(str(info.get("item", "")), 472.0, 16), 564.0, 322.0, 16, M_INK)
	var sub_s: String = str(info.get("sub", ""))
	if sub_s != "":
		_text(_fit_text(sub_s, 472.0, 13), 564.0, 348.0, 13, M_INK2)
	var price: int = int(info.get("price", 0))
	var have: int = meta.get_silver() if is_silver else meta.get_gems()
	var after: int = maxi(0, have - price)
	var unit: String = "銀幣" if is_silver else "寶石"
	var affordable: bool = _gem_confirm_affordable()
	_b01_fill(Rect2(564.0, 368.0, 472.0, 80.0), 12.0, M_CREAM)
	_text("價錢", 580.0, 402.0, 13, M_INK2)
	_text_right(str(info.get("price_text", "")), 1020.0, 402.0, 16, M_INK)
	_text("餘額", 580.0, 430.0, 13, M_INK2)
	if affordable:
		if is_silver:
			_text_right("剩 %s %s" % [_fmt_thousands(after), unit], 1020.0, 430.0, 13, M_INK)
		else:
			_text_right("%s → %s %s" % [_fmt_thousands(have), _fmt_thousands(after), unit], 1020.0, 430.0, 13, M_INK)
	else:
		_text_right("差 %s %s" % [_fmt_thousands(_gem_confirm_short()), unit], 1020.0, 430.0, 13, M_RED)
	_text("購買後即時入帳；冇退款。", 800, 480, 12, M_MUTED)
	_clay_button(_gem_confirm_cancel_rect(), "取消（Esc）", "secondary", true, 15)
	_clay_button(_gem_confirm_ok_rect(), "確認購買（Enter）", "gold" if affordable else "secondary", affordable, 15)


func _draw_mission_reward_pill(x: float, y: float, icon: String, txt: String, dim: bool) -> float:
	var w: float = 12.0 + 16.0 + 4.0 + _text_w(txt, 13) + 12.0
	var r := Rect2(x, y, w, 28.0)
	_clay_panel(r, 14.0, M_SINK if dim else M_CREAM, M_BORDER_SOFT, 1.6, false)
	_clay_icon(icon, Vector2(x + 20.0, y + 14.0), 16.0, M_MUTED if dim else M_INK)
	_text(txt, x + 32.0, y + 18.0, 13, M_MUTED if dim else M_INK)
	return x + w





func _draw_mission_row(i: int, m: Dictionary) -> void:
	var row: Rect2 = _missions_row_rect(i)
	var x: float = row.position.x
	var y: float = row.position.y
	var claimable: bool = bool(m.get("claimable", false))
	var claimed: bool = bool(m.get("claimed", false))
	var done: bool = bool(m.get("done", false))
	var hovered: bool = row.has_point(hover_pos)
	var dy: float = -2.0 if (hovered and not claimed) else 0.0
	if claimed:
		_clay_card(row, "normal", false, M_BORDER_SOFT, M_SINK)
	elif claimable:
		if hovered:
			_clay_card(row, "hover", false, M_BORDER_SOFT, M_CARD)
		else:
			_clay_card(row, "ready", false)
	else:
		_clay_card(row, "normal", hovered)
	if claimable:
		_b01_fill(Rect2(x + 8.0, y + 18.0 + dy, 5.0, 84.0), 2.5, M_GOLD)
	_text(_fit_text(str(m.get("name", "")), 560.0, 17), x + 20.0, y + 34.0 + dy, 17, M_INK2 if claimed else M_INK)
	_text(_fit_text(str(m.get("desc", "")), 560.0, 12), x + 20.0, y + 58.0 + dy, 12, M_MUTED if claimed else M_INK2)
	var goal: int = maxi(1, int(m.get("goal", 1)))
	var prog: int = clampi(int(m.get("progress", 0)), 0, goal)
	_clay_progress(Rect2(x + 20.0, y + 76.0 + dy, 520.0, 10.0), float(prog) / float(goal), M_GOLD if done else M_SKY_LINE)
	_text_right("%d／%d" % [prog, goal], x + 596.0, y + 86.0 + dy, 12, M_INK2)
	# 獎勵 chips
	var rx: float = x + 612.0
	var sy: float = y + 16.0 + dy
	var silver_n: int = int(m.get("silver", 0))
	var gems_n: int = int(m.get("gems", 0))
	var chests_n: int = int(m.get("chests", 0))
	if silver_n > 0:
		rx = _draw_mission_reward_pill(rx, sy, "silver", "+%d" % silver_n, claimed) + 8.0
	if gems_n > 0:
		rx = _draw_mission_reward_pill(rx, sy, "gem", "+%d" % gems_n, claimed) + 8.0
	if chests_n > 0:
		rx = _draw_mission_reward_pill(rx, sy, "chest", "+%d" % chests_n, claimed) + 8.0
	# 狀態 chip
	var chip := Rect2(x + 806.0, y + 12.0 + dy, 78.0, 26.0)
	if claimable:
		_b01_fill(chip, 13.0, M_GOLD_SOFT)
		_b01_stroke(chip.grow(-0.8), 12.2, M_GOLD_PRESS, 1.6)
		_text_center_in("可領取", chip, chip.position.y + 17.5, 12, M_GOLD_DEEP)
	elif claimed:
		_b01_fill(chip, 13.0, M_MINT)
		_b01_stroke(chip.grow(-0.8), 12.2, M_GOOD, 1.6)
		_clay_icon("check", Vector2(chip.position.x + 17.0, chip.position.y + 13.0), 14.0, M_GREEN_INK)
		_text("已領取", chip.position.x + 28.0, chip.position.y + 17.5, 12, M_GREEN_INK)
	# 領取掣
	var btn: Rect2 = _missions_claim_rect(i)
	if claimable:
		_clay_button(btn, "領取（%d）" % (i + 1), "gold", true, 15)
	elif claimed:
		_clay_button(btn, "已領取", "secondary", false, 15)
	else:
		_clay_button(btn, "未完成", "secondary", false, 15)

func _draw_missions() -> void:
	var panel: Rect2 = _missions_panel_rect()
	_clay_modal(panel, M_ORANGE, true)
	_text("任務", 348.0, 158.0, 24, M_INK)
	_draw_balance_line(1216.0, 158.0, 15)
	_clay_close_btn(_missions_close_rect())
	for period in ["daily", "weekly"]:
		var trect: Rect2 = _missions_tab_rect(str(period))
		var on: bool = missions_tab == str(period)
		var tlabel: String = "每日" if str(period) == "daily" else "每週"
		_clay_tab(trect, tlabel, on)
	var reset_note: String = "本地時間 00:00 重置" if missions_tab == "daily" else "本地時間逢週一 00:00 重置"
	_text_right(reset_note, 1252.0, 206.0, 12, M_INK2)
	var list: Array = meta.mission_list(missions_tab)
	for i in range(mini(3, list.size())):
		_draw_mission_row(i, list[i])
	_text("Q／E 或 ←／→ 切換 · Tab 切換 · 1–3 領取 · Esc 關閉", 348.0, 762.0, 12, M_MUTED)

func _draw_forfeit_confirm() -> void:
	var panel: Rect2 = _forfeit_confirm_panel_rect()
	_clay_modal(panel, M_RED)
	var px: float = panel.position.x
	var py: float = panel.position.y
	_text("中途離開？", px + 24.0, py + 52.0, 22, M_INK)
	var action_label: String = "返主選單" if forfeit_confirm_action == "menu" else "重新開始"
	_text("%s：今場會當第 4 名。" % action_label, px + 24.0, py + 92.0, 15, M_INK2)
	var placing: bool = int(meta.ranked.get("placement_left", 0)) > 0
	var line2: String = "定級賽 −1 場（±0 分）；冇銀幣、冇寶箱。" if placing else "聯賽 −10 分（最低 0）；冇銀幣、冇寶箱。"
	_text(line2, px + 24.0, py + 122.0, 14, M_RED)
	_text("已淘汰而留低觀戰之後離開唔受罰。", px + 24.0, py + 150.0, 12, M_MUTED)
	draw_rect(Rect2(px + 20.0, py + 168.0, panel.size.x - 40.0, 2.0), M_BORDER_SOFT)
	_clay_button(_forfeit_confirm_cancel_rect(), "取消（Esc）", "secondary", true, 15)
	_clay_button(_forfeit_confirm_ok_rect(), "棄權（Enter）", "danger", true, 15)
