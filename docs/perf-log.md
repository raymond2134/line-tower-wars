# 遊戲內性能內檢（Perf Log / F4 HUD）

> 狀態：**已實作**（研發階段內檢工具；`scripts/perf_log.gd`、`scripts/main.gd`、`scripts/net/net_client.gd`、`server/game_server.gd`、`server/server_config.gd`）。
> 目的：錄低「主動放怪 lag」呢類局內卡頓嘅原始數據，分開 client frame 成本（proc／draw／poll／apply／sim）同 server tick 成本（AI／sim／snapshot encode），之後離線分析百分位同 spike 成因。

---

## 1. 檔案放邊度

預設目錄（Linux／Steam Deck；由 `OS.get_user_data_dir()` 決定）：

```
~/.local/share/godot/app_userdata/Lane Tower Wars/perf_logs/
```

完整路徑即係：

```
/home/raymond/.local/share/godot/app_userdata/Lane Tower Wars/perf_logs/
```

Windows（`OS.get_user_data_dir()` → `%APPDATA%\Godot\app_userdata\Lane Tower Wars`）：

```
C:\Users\<你嘅 Windows 用戶名>\AppData\Roaming\Godot\app_userdata\Lane Tower Wars\perf_logs\
```

（`%APPDATA%` 預設係 `C:\Users\<用戶名>\AppData\Roaming`；喺檔案總管網址欄打 `%APPDATA%\Godot\app_userdata\Lane Tower Wars\perf_logs` 就開到。）

檔名：`<prefix>_<YYYYMMDD-HHMMSS>_p<pid>.csv`

| 檔案 | 產生者 | prefix |
| --- | --- | --- |
| Client（離線／單機） | 遊戲 client，`mode=offline` | `client_offline_...csv` |
| Client（線上） | 遊戲 client，`mode=online` | `client_online_...csv` |
| Server | headless `GameServer` | `server_...csv` |

- 每場對局開一個新檔；入 battle 時開、離開 battle／返回選單／入下一場／關 game 時收檔（寫 summary）。
- Server 喺 match start 開檔，match end（時間到／爆塔／投降）或 shutdown 收檔。
- 寫檔期間每 ~1 秒 flush 一次；就算 process 被強制 kill（例如 timeout／`kill -9`），已寫嘅數據行仍然喺檔入面，只係冇咗最後嘅 `# summary` 同 `# rows=`。
- 可以用 `--perf-log-dir=DIR` 改去其他目錄（兩邊都支援）。

終端機會 print 一行確認路徑，例如：

```
[perf] client log: /home/raymond/.local/share/godot/app_userdata/Lane Tower Wars/perf_logs/client_online_20261231-055816_p231465.csv
[perf] server log: /home/raymond/.local/share/godot/app_userdata/Lane Tower Wars/perf_logs/server_20261231-055816_p231450.csv
```

---

## 2. 點樣開關

### Client（`scripts/main.gd`）

- 預設：debug build（由 source 直接開，包括 editor run／`godot --path .`）**自動開**；export release build 預設**關**。
- 測試 run（`-s`／`--script`／`res://tests/`）自動關，避免測試寫檔。
- 可用 flag 覆寫（放喺 `--` 之後）：
  - `--perf-log=on` / `--perf-log=off` / `--perf-log on|off`
  - `--no-perf-log`（等同 off）
  - `--perf-log-dir=DIR`（或 `--perf-log-dir DIR`）
  - `--perf-hud`（一開 game 就顯示 F4 HUD）
  - `--draw-cache=on|off|auto`（或 `--draw-cache on|off|auto`）、`--no-draw-cache`：繪圖快取開關；`auto` 喺 headless／測試 run 自動關

#### Windows：開 exe 同時開 log（放喺 exe 隔籬）

Release export 預設唔開，所以 `%APPDATA%\...\perf_logs\` 唔會自動出現。喺 `LaneTowerWars.exe` 同一個 folder 放一個 `.bat`：

```bat
@echo off
set "DIR=%~dp0"
if not exist "%DIR%perf_logs" mkdir "%DIR%perf_logs"
start "" "%DIR%LaneTowerWars.exe" --perf-log=on --perf-hud --perf-log-dir="%DIR%perf_logs"
```

之後 log 會寫去 exe 隔籬嘅 `perf_logs\`。Server 同理：`LaneTowerWarsServer.x86_64 --headless -- --perf-log=on --perf-log-dir=DIR`（或 config JSON）。

### Server（`server/server_config.gd`）

- 預設 `perf_log = auto`：debug build 且唔係測試 run 就開；release export 預設關。
- Flag：
  - `--perf-log=auto|on|off`（亦接受 `1/0/true/false/yes/no`）
  - `--no-perf-log`
  - `--perf-log-dir=DIR`
- Config JSON 亦可寫 `"perf_log": "on"`、`"perf_log_dir": "/path"`。

### F4 HUD（client 內）

遊戲中按 **F4** 開關左上角內檢面板（`HELP_TEXTS` 亦有列出），即時顯示：

1. FPS、frame dt、慢 frame 數（> 16.67 ms）、最大 dt；
2. EMA（指數移動平均）`proc` / `draw` / `poll` / `apply` / `sim` ms；
3. 怪物數（總數／本 lane）、snapshot age ms、RTT ms、今 frame 收到嘅 snapshot 數；
4. 繪圖快取：`cache <state> baked <n> fail <n> tex <n> q <n>`（`state` = `on`／`off-arg`／`off-headless`／`off-nohost`／`fallback`；`baked` 累計成功烘圖數、`fail` 失敗數、`tex` 現存 texture 數、`q` 待烘 queue 長度）；
5. 現正寫緊嘅 CSV 檔名（或 `CSV: 關（--perf-log=on 開）`）。

F4 HUD 只係即時睇；詳細分析以 CSV 為準。

### 繪圖快取（draw cache）

放怪卡頓優化：固定賽道背景同怪獸 sprite 喺入局後按需要喺 `SubViewport` 烘一次做 texture，之後每 frame 只畫一個 quad（取代幾千個程序繪圖 command）。`--draw-cache=off`／`--no-draw-cache` 可以 A/B 對比；`--draw-cache=on` 喺 headless 會直接用 `off-headless`。烘圖失敗（null image／空圖／尺寸唔對）連續 3 次會自動 fallback 返程序繪圖，state 變 `fallback`，CSV meta 會見到。

---

## 3. CSV 格式

- 檔頭一行一個 `# key=value` metadata。
- 跟住一行 CSV header（欄名）。
- 之後每 frame（client）／每 tick（server）一行，數值 `"%.2f"`，bool 用 `1/0`，空值留空。
- 檔尾（正常收檔時）有：
  - `# summary <欄> n= avg= p50= p95= p99= max= budget_ms= over_budget=`（百分位用線性插值）
  - 額外 metadata（client 無；server 有 `end_reason`、`winner_seat`、`end_tick`、`ended_at`）
  - `# rows=N`

---

## 4. Client CSV 欄位（每 render frame 一行）

Meta：`role=client`、`mode=online|offline`、`app`、`version`、`godot`、`pid`、`seat`、`online_host`、`online_port`、`budget_ms=16.67`、`started_at`、`draw_cache`（`on`／`off-arg`／`off-headless`／`off-nohost`／`fallback`）；收檔時加 `draw_cache_baked`、`draw_cache_failed`、`draw_cache_dropped`（累計烘圖成功／失敗／過期丟棄數）。

| 欄 | 意思 |
| --- | --- |
| `frame` | 今場對局嘅 frame 序號（由 1 起） |
| `dt_ms` | 同上一 frame 嘅 wall-clock 間隔（ms）；卡頓時呢個會跳升 |
| `proc_ms` | 成個 `_process()` 用時（`net_client.poll()`＋offline sim＋`drain_snapshots()`＋`drain_events()`＋其他邏輯） |
| `draw_ms` | 對上一次 `_draw()` 用時（GDScript 繪製邏輯成本；唔包含 GPU／engine render） |
| `sim_ms` | offline 模式 `sim.step()` 用時（online 模式為 0，因為 simulation 喺 server） |
| `poll_ms` | `net_client.poll()`（ENet 收包／解包到 queue）用時 |
| `apply_ms` | 套用所有 queued snapshot 落 client state 嘅用時 |
| `ev_ms` | 處理所有 queued event（`drain_events()`）用時 |
| `snap_n` | 今 frame 套用咗幾多個 snapshot（online） |
| `snap_bytes` | 今 frame 收到嘅 snapshot payload bytes 總和 |
| `ev_n` | 今 frame 處理咗幾多個 event |
| `fps` | `Engine.get_frames_per_second()` |
| `monsters` | 場上怪物總數（client 所見） |
| `lane_monsters` | 本機玩家 lane 嘅怪物數 |
| `towers` | 本機玩家塔數 |
| `gold` | 本機玩家金錢 |
| `sim_t` | 對局經過時間（秒；由 snapshot／offline sim 讀） |
| `sim_tick` | 對局 tick |
| `snap_age_ms` | 距離上一個收到 snapshot 過咗幾多 ms（`-1` = 未收過／已斷線） |
| `rtt_ms` | NetClient 量到嘅 RTT（`-1` = 未有） |
| `snaps_recv` | 成場累計收到 snapshot 數 |
| `events_recv` | 成場累計收到 event 數 |
| `resync` | 累計 resync 次數 |
| `summon_req` | 今 frame 有冇送出「主動放怪」請求（1 = 有）；用嚟標記放怪嗰一 frame |
| `summons_total` | 成場累計送出嘅放怪請求數 |
| `mem_mb` | `Performance.MEMORY_STATIC`（MB） |
| `active_lane` | 本機玩家所屬 lane／座位編號 |
| `overlay` | 當時 overlay 狀態（例如 `result`） |
| `mode` | `online` / `offline` |

Client summary 欄同 budget：`dt_ms` 16.67、`proc_ms` 16.67、`draw_ms` 16.67、`sim_ms` 8.00、`apply_ms` 8.00、`poll_ms` 4.00、`ev_ms` 4.00。

> 注意：`draw_ms` 係上一個 frame `_draw()` 嘅時間，所以同 `proc_ms` 同一行唔係同一個 frame；想睇 spike 睇 `dt_ms`／`proc_ms` 最直接。

---

## 5. Server CSV 欄位（每 simulation tick 一行，30 Hz）

Meta：`role=server`、`app`、`godot`、`pid`、`seed`、`time_limit`、`overtime`、`snapshot_hz`、`tick_rate`、`humans`、`seats`、`started_at`；收檔時加 `end_reason`（`time`／`tower`／`stop`／`shutdown` 等）、`winner_seat`、`end_tick`、`ended_at`。

| 欄 | 意思 |
| --- | --- |
| `tick` | simulation tick 序號 |
| `t` | 對局模擬時間（秒） |
| `gap_ms` | 同上一 tick 行嘅 wall-clock 間隔（目標 ~33.3 ms；> budget 表示 server loop 追唔切） |
| `wall_ms` | 成個 `step_tick()` 用時 |
| `ai_ms` | 行 AI 用時 |
| `step_ms` | `sim.step()` 用時 |
| `snap_ms` | 呢個 tick 砌＋encode snapshot 用時 |
| `snap_n` | 呢個 tick 送出嘅 snapshot 數（viewers） |
| `snap_bytes` | 呢個 tick snapshot bytes 總和 |
| `snap_bytes_max` | 單一 viewer 最大 snapshot bytes |
| `snap_reliable` | 呢個 tick 有幾多個 snapshot 行 reliable channel |
| `ev_n` | 呢個 tick 產生嘅 event 數 |
| `viewers` | 收 snapshot 嘅 viewer 數 |
| `monsters` | 場上活怪物總數 |
| `towers` | 場上塔總數 |
| `alive_players` | 未出局玩家數 |
| `accum_ms` | server main loop 累積未行嘅時間（ms；如果持續上升表示 loop 追唔切） |
| `snaps_sent` | 累計送出 snapshot 數 |
| `snaps_dropped` | 累計因為 queue 滿而 drop 嘅 snapshot 數 |
| `mem_mb` | `Performance.MEMORY_STATIC`（MB） |

Server summary 欄同 budget：`gap_ms` 50.00、`wall_ms` 33.34、`step_ms` 16.67、`snap_ms` 16.67、`ai_ms` 8.00。

---

## 6. 點樣睇（分析流程）

1. 用 `tools/perf_log_summary.py` 快速睇（Python 3，無第三方依賴）：

   ```bash
   python3 tools/perf_log_summary.py "~/.local/share/godot/app_userdata/Lane Tower Wars/perf_logs/client_online_*.csv"
   python3 tools/perf_log_summary.py --top 20 --around-summon "…/client_online_….csv"
   ```

   佢會印 meta、summary、最慢 spike 行（連 context 欄），同放怪 frame 前後嘅時間。

2. 想對「放怪 lag」，重點對照：
   - Client：`summon_req=1` 嗰幾行及其後 1–2 秒嘅 `dt_ms`、`proc_ms`、`poll_ms`、`apply_ms`、`ev_ms`、`snap_n`、`snap_bytes`、`monsters`、`snap_age_ms`。
   - Server：同一時間（`t`）嘅 `snap_ms`、`snap_n`、`snap_bytes_max`、`snap_reliable`、`wall_ms`、`gap_ms`、`accum_ms`、`monsters`。
   - 兩邊檔名有 `started_at`，可以對時間；或者直接對 `sim_t`（client）／`t`（server）。

3. 常見判斷：
   - Client `dt_ms` spike 但 `proc_ms` 唔高 → 樽頸喺 render／`_draw`（睇前一行 `draw_ms`）或 OS scheduling。
   - Client `proc_ms` spike，`apply_ms` 高、`snap_n` 大／`snap_bytes` 大 → snapshot queue 積壓（一次過套多個 snapshot）。
   - Client `poll_ms` 高、`snap_age_ms` 跳 → 網絡收包或 server 遲到。
   - Server `snap_ms`／`snap_bytes_max` 高、`snap_reliable` > 0、`monsters` 高 → snapshot 太重（例如怪物數由 30 跳到 100+）。
   - Server `gap_ms`／`accum_ms` 持續高 → server loop 追唔切 tick。

---

## 7. 開關例子

```bash
# Server（debug build 預設已經開；想指定目錄／關閉）
"$GODOT" --headless --path . -- --port=7777 --humans=1 --time-limit=600 --perf-log=on --perf-log-dir=/tmp/ltw_perf
"$GODOT" --headless --path . -- --port=7777 --no-perf-log

# Client（debug build 預設已經開）
"$GODOT" --path . -- --connect=127.0.0.1:7777 --perf-log-dir=/tmp/ltw_perf
"$GODOT" --path . -- --perf-log=on --perf-hud
"$GODOT" --path . -- --no-perf-log
```

---

## 8. 已知限制

- 只喺 debug build 自動開；release export 要明確 `--perf-log=on` 或 server config `"perf_log": "on"`。
- Client `draw_ms` 係 GDScript `_draw()` 成本（同一個 frame 嘅 `_draw` 喺 `_process` 之後），唔包含 engine render（`RenderingServer`／GPU）時間。
- Headless client 嘅 `draw_ms` 仍然會量到 GDScript `_draw()` 時間，但 render backend 係 dummy，唔代表真機 GPU 成本。
- 檔尾 summary 只有正常收檔（返回選單／關 game／離開 battle）先有；被強制 kill 就冇。
- 寫檔本身每 ~1 秒 flush 一次，寫檔 I/O 成本會計入下一次 `dt_ms`，但量好細。
- Server 只記錄 server 自己 process 嘅時間，唔會知道 client 卡唔卡；要兩邊 CSV 一齊睇。
