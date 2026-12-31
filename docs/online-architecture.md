# Line Tower Wars 線上對戰架構（Steam 預備設計）

> 狀態：**規劃草案；Slice 1 部分已實作**（v1.0.0：1 個 headless GameServer＋client direct-connect＋3 AI 補位，見 `docs/slice1-run.md`；配對後端／Steam／重連未實作），基於 v0.9.0 codebase（Godot 4.8、GDScript、4 陣營 FFA）。
> 對象：Line Tower Wars 由單機 vs 3 AI 擴展成「線上真人對戰 + AI 補位」，需符合 Steam 遊戲架構。
> 涵蓋：多人連線、防作弊／防改數據、物品與經濟、Steam 功能對接、資料模型、部署、里程碑。
> 日期：2026-12-24。

---

## 0. 決策摘要（TL;DR）

| 題目 | 建議決定 | 理由 |
| --- | --- | --- |
| 權威模型 | **專用遊戲伺服器（dedicated server）權威**，1 場對局 = 1 個 headless Godot process | 呢隻 game 有隱形怪等隱藏資訊；玩家做主機／listen server 可以改記憶體偷睇、改結果。Steam 官方 anti-cheat 指引亦建議由 server 管 game state |
| 遊戲伺服器 | Linux headless Godot 4.8，重用 `Simulation`／`GameData`／`GameAI` | 現有 `Simulation` 已經係純邏輯、固定 30Hz、可重播；AI 都喺 server 跑 |
| 後端 | Python 3.12 + FastAPI + PostgreSQL 16 + Redis 7 | 身分、存檔、物品、配對、結算；負載細，開發快；同現有 Python tools 一致 |
| 身分驗證 | Steam Session Ticket → 後端 `AuthenticateUserTicket` → 自家 session token；對局用後端簽名 join token | Steam 負責身分；後端／server 唔會直接信任 client 自稱嘅 SteamID |
| 傳輸 | **M1：ENet UDP（開發／封測）→ M3：SteamNetworkingSockets + SDR**；用 `NetTransport` 抽象層隔開 | 先打通 gameplay，後加隱藏 IP、防 DDoS、加密同 Steam 身分；細節見 4.4 |
| 配對 | 後端 queue + Steam Lobby（好友邀請／自訂房）；空位由 server AI 補 | Lobby 只做社交／邀請；實際配對、座位、開局由後端同 game server 決定 |
| 物品／存檔 | **線上進度全部存後端 DB**；離線 `profile.json` 保留但同線上帳號完全分開、不可匯入 | 而家 `GameMeta` 全部係 client 話事，改檔就改到；線上唔可以再信 |
| 寶箱／抽卡 | 開箱、解鎖、升星全部後端 transaction；抽卡用 server CSPRNG（唔用 `Mulberry32`） | 防止改 seed、改機率、重複領取 |
| 反作弊 | Server authority + 所有 action 重新驗證 + rate limit + per-viewer 資訊過濾 + action log 重播審計 + Steam Game Ban | 分層防禦；唔靠單一「反外掛程式」 |
| Steam Inventory Service | **v1 唔用嚟做主存**；只預留日後可交易／造型物品 | 我哋嘅經濟係卡＋碎片＋星＋箱，用自家 DB 直接好多；Steam Inventory 嘅價值在 trading／market |
| Steam Wallet／MicroTxn | v1 唔賣嘢；如果日後賣寶箱／造型，**必須**用 Steam Wallet，由後端 `InitTxn`／`FinalizeTxn` | Steam 規則要求；同時有退款／chargeback 風險要處理 |
| Steam Cloud | 只放本機設定（音量、教學、鍵位）；**唔放**進度／物品 | Cloud 玩家可以自己改、可以關 sync，唔係防竄改存檔 |
| 離線模式 | 保留現有單機模式（本地 profile、本地寶箱），但唔計入線上經濟 | 唔想一刀切取消單機，但線上／離線要清楚分界 |
| 首發範圍 | 4 人 FFA、快速配對 + 自訂房（Steam 邀請）、AI 補位、斷線 AI 接管／重連；**唔做** P2P host、玩家自架 server、即時旁觀、遊戲內聊天 | 控制範圍，先把核心做好 |

---

## 1. 目標、範圍、前提

### 1.1 目標

1. 4 個座位（紅／藍／綠／橙）可以係真人或者 AI；真人唔夠 4 個時由 AI 補位，維持現有 15 分鐘正規＋1 分鐘加時 FFA 玩法。
2. 所有對局邏輯、隨機、勝負、獎勵由可信伺服器決定；client 只負責輸入同畫面。
3. 線上帳號嘅卡牌收藏、碎片、星級、寶箱、牌組預設全部由後端持久化，任何 client 改檔／改記憶體都影響唔到線上進度。
4. 符合 Steam 生態：Steam 登入、Steam Lobby／邀請、Steam Datagram Relay（SDR）、Steam Game Server、Steam Game Bans；唔違反 Steam 對 microtransaction／Inventory／Cloud 嘅要求。
5. 可以喺單一區域（東亞：香港／新加坡）用一兩部 VPS 起步，日後加 region／加機器唔使大改。

### 1.2 非目標（v1 唔做，但架構要預留位）

- Peer-to-peer／玩家自架 host（包括 listen server）。如果要「朋友玩樂房」，日後可以另外做無獎勵嘅 P2P 模式，但唔可以同線上經濟混埋。
- 即時旁觀、觀戰延遲、replay 分享 UI（但所有對局都會存 action log，日後可以加）。
- 跨平台（Steam Deck 當 Linux PC 可玩；手機／主機唔喺 v1）。
- 交易系統、市場、玩家間送禮、加密貨幣（完全唔做）。
- 即時語音／文字聊天（用 Steam 本身嘅語音／好友聊天已經夠；遊戲內錄音／文字有 moderation 負擔）。
- 離線存檔匯入線上（避免改檔；如果真係要做，日後再設計一次性、可審計嘅匯入）。

### 1.3 前提

- 遊戲只喺 Steam 發行（Windows + Linux）；SDR 服務條款要求有 Steam 版本，並承諾一段時間內配合更新。
- 現有玩法規則保持：4 陣營、26×10、30Hz 固定步進、15 分鐘限時＋1 分鐘加時（加時停止所有操作：派怪、起塔、升級、拆除、升怪，並停基礎波）、`START_HP 100`、`START_GOLD 150`、`SUMMON_LOCK 50`、每場 1 個寶箱、每箱 3 抽。
- 首發唔賣嘢、唔做交易；所有物品都係玩對局取得（每場 1 箱），因此經濟防濫用主要針對「刷箱效率」同「重複領取」，而唔係「盜賣」。

---

## 2. 現有 codebase 點接上

現有 codebase 最大嘅優勢：**`Simulation` 已經係 UI 無關嘅權威模擬**，而且係固定步進、 seeded、有事件 queue。好多嘢唔使重寫，只要搬去 server 同改「邊個有權寫」。

| 檔案 | 現時角色 | 上線後角色 | 改動重點 |
| --- | --- | --- | --- |
| `scripts/simulation.gd` | 單機核心模擬；`start_match(seed, options)`、`step(dt)`、`apply_action(player_id, action)`、`drain_events()`、`is_visible_to(monster, viewer_id)` | **遊戲伺服器核心**；client 都用同一個 class 做「view-only」狀態容器 | 1) `start_match` 支援 4 個 seat 自訂（人／AI、deck、stars、AI 難度）；2) 加 action log／tick 記錄；3) 加 `snapshot_for(viewer_id)`／還原 state；4) 確認 `apply_action` 全部路徑都安全（型別、範圍）；5) 注意 `state.tick` 而家係「收入次數」，唔係模擬 tick，協議要另開 `sim_tick` |
| `scripts/game_data.gd` | 規則、數值、卡池、寶箱權重、`action_message` | **規則單一來源**；server 直接用；後端用匯出 JSON | 加 `RULES_VERSION`／hash 匯出工具（`tools/export_rules.gd`），後端同 client handshake 比對 |
| `scripts/ai.gd` | 本地跑 3 個 AI | **只喺 server 跑**（補位、斷線接管）；client 線上模式唔跑 | 加「難度由 config 傳入」，唔再綁死 `GameData.AI_PLAN` 座位 |
| `scripts/meta.gd` | 本地 `profile.json` v3：收藏、碎片、星、寶箱、牌組、預設 | **只保留畀離線模式**；線上版用後端 profile | 後端需要同一套規則（`create_initial_inventory`、`normalize_inventory`、`unlock_card`、`split_payment`、`star_up`、`open_chest`、牌組驗證）→ 用 rules JSON + 對拍 test，唔好直接信 client |
| `scripts/main.gd` | UI／流程：開局、seed、本地 step、本地 AI、本地派箱 | 拆成「離線模式」同「線上模式」兩條路 | 線上：唔用本地 seed、唔本地 step、唔本地 AI、唔本地 `award_chest`；action 經網絡送；結果等 server；`_show_result` 唔再自己派箱；加 pending／被拒提示、連線狀態、排隊／Lobby UI |
| `scripts/battle_view.gd` | 場地繪圖，讀 `sim.state` | **唔使大改** | 佢只用 `state.lanes/players/towers/monsters`、`find_player`、`is_visible_to`、`can_place`、`tower_range`、`aim_target`；只要 client 嘅 view `Simulation` 有同樣 state 同方法，就可以照畫 |
| `scripts/rng.gd` | `Mulberry32`（模擬確定性） | 模擬繼續用；**唔可以做抽卡／獎勵隨機** | 寶箱用後端 CSPRNG（詳見 7.6） |
| `export_presets.cfg` | Windows／Linux 桌面 | 加 **Linux Dedicated Server** preset | `dedicated_server` feature、Strip Visuals、排除 `tests/*`、`docs/*`；server entry 同 client UI 分開 |
| `tests/` | `test_sim`／`test_ai`／`test_meta`／`test_ui` | 保留；加網絡、可見性、重播、後端 API test | 見 8.6 |

### 2.1 而家 `Simulation` 入面要注意嘅細節

- `player.id` 係陣營 id：`crimson`、`azure`、`verdant`、`amber`（見 `GameData.FACTIONS`），唔係 SteamID。線上就用「seat index（0–3）↔ 陣營 id」做對應，server 另外有一個 `seat → account_id` 表。
- `start_match` 而家假設 seat 0 = 人、seat 1–3 = AI（`GameData.AI_PLAN = [null, "normal", "hard", "easy"]`），AI 用 seeded 洗牌抽 random deck。線上要改成 config 主導：每個 seat 可以係人（指定 deck／star）或者 AI（指定難度）。
- `state.tick` 只係 `_update_income()` 入面每次收入結算 `+1`，唔係固定步進次數。協議用獨立 `sim_tick`（server 每 call 一次 `step` +1），唔好直接攞 `state.tick`。
- `step()` 一次過做：income → base wave → aura → movement → combat → elimination → time limit。Server 要錄低「每個 action 喺邊個 tick 生效」，重播先可以完全一致。
- `is_visible_to(monster, viewer_id)` 已經係 server-side 資訊過濾嘅現成基礎：隱形怪只會俾自己、俾有反隱塔覆蓋嘅觀眾、或者被標記時見到。**必須**喺 server 出 snapshot／event 之前用佢過濾，唔可以靠 client 自己隱藏。
- `apply_action` 內部已有唔少驗證（`notInDeck`、`gold`、`can_place`、`maxLevel`、`sellLocked`、`summonLocked`、`noTarget`），但係：
  - 佢信任傳入嘅 `action` 型別（例如 `int(action.get("col", -1))`）；server 入口要先用嚴格 schema 驗一次，唔好俾 `NaN`／超大數／錯型別入去。
  - 佢假定 caller 已經知道 `player_id` 係邊個；online 一定要由連線嘅 seat 決定 `player_id`，**永遠唔好由 client packet 入面攞 player id**。
  - `apply_action` 成功會改 state 並 `_emit`；被拒唔會改 state。Server 要將成功同失敗都記入 action log（失敗唔計入 replay，但要計 telemetry）。

---

## 3. 總體架構

### 3.1 組件圖

```
                         ┌────────────────────────── Steam ──────────────────────────┐
                         │  Session Tickets / Web API   Lobby   SDR   Game Bans      │
                         │  (身分)                       (邀請)  (傳輸) (封禁)          │
                         └──────▲──────────────────────────▲───────────▲─────────────┘
                                │ GetAuthTicket            │ Create/Join│ (M3) SDR
┌───────────────────┐  HTTPS    │                          │ Lobby      │
│  Godot Client     │◄──────────┼───────────────┐          │            │
│  (Win / Linux)    │           │               │          │            │
│  GodotSteam       │           │               │          │            │
│  - 單機模式        │           │               │          │            │
│  - 線上模式        │           │               │          │            │
└─────────┬─────────┘           │               │          │            │
          │ 對局封包              │               │          │            │
          │ ENet (M1) →          │               ▼          │            │
          │ SteamNetworkingSockets (M3)      ┌─────────────────────┐        │
          │                     │             │   Backend API       │◄───────┘
          │                     │             │   FastAPI           │
          │                     │             │  - Steam 驗證       │
          │                     │             │  - Profile/物品      │
          │                     │             │  - 配對/開房         │
          │                     │             │  - 伺服器分配        │
          │                     │             │  - 結算/獎勵         │
          │                     │             └────┬───────────┬────┘
          │                     │                  │           │
          │                     │                  ▼           ▼
          │                     │          ┌────────────┐ ┌───────────┐
          │                     │          │ PostgreSQL │ │  Redis    │
          │                     │          │ 持久化      │ │ queue/cache│
          │                     │          └────────────┘ └───────────┘
          │                     │                  ▲
          │                     │  internal API    │ (mTLS / HMAC)
          │                     │                  │
          │          ┌──────────┴──────────────────┴─────┐
          └─────────►│  Game Server (headless Godot 4.8)  │
                     │  1 process = 1 match               │
                     │  Simulation 30Hz · GameAI · 過濾    │
                     │  ENet listener / SteamNetworking    │
                     └────────────────────────────────────┘
```

### 3.2 信任邊界

| 組件 | 信任程度 | 可以做乜 | 唔可以信乜 |
| --- | --- | --- | --- |
| 遊戲 client | **完全唔信** | 送輸入意圖（action）、睇自己有权睇嘅狀態、顯示 UI | 任何數值、勝負、物品、SteamID 自稱、隱藏資訊 |
| 遊戲伺服器 | 可信（我哋控制），但**最小權限** | 跑權威模擬、驗 action、出 filtered snapshot、回報結果 | 唔可以直接寫 DB、唔可以有 Steam publisher key／後端 admin key；只可以有自己嗰場嘅 scoped token |
| 後端 API | 可信核心 | 驗 Steam ticket、發 token、存檔、配對、分配 server、結算獎勵、出 ban | 唔做即時對局模擬 |
| PostgreSQL | 可信 | 唯一線上進度來源 | 唔對外開放；只俾後端（同受控內部工具）連 |
| Redis | 半可信（可重建） | queue、rate limit、短暫 cache | 唔好當持久化唯一來源 |
| Steam | 身分／平台權威 | 驗 ticket、Lobby、SDR、Game Ban、Wallet | 唔會幫你管對局邏輯 |

**核心原則：** Client 只可以「提出」action，唔可以「宣布」結果；Server 只可以「回報」結果，唔可以「直接派獎」；後端只可以「驗證過嘅 match」派獎。

### 3.3 組件職責

#### A. Godot Client
- 單機模式：完全照舊（本地 `Simulation` + 本地 `GameMeta`）。
- 線上模式：
  - 啟動時初始化 Steam → 攞 Web API ticket → 登入後端 → 攞 session token（只存記憶體）。
  - 讀取後端 profile（收藏、牌組、預設、寶箱數）；UI 用一個 `OnlineProfile` cache，改動全部經 API。
  - 配對／開房／入 Lobby → 收 match 連線資料 + join token → 連 game server。
  - 對局中：將玩家操作包成 action 送 server；用 server snapshot + events 更新畫面上的 `Simulation`（view-only，唔跑 `step()`）。
  - 結果／獎勵：由 server／後端提供，本地唔派箱。
  - 重連：app 重開後 `GET /v1/me` 見到 active match → 攞新 join token → 連返原 server。
- 本機設定（音量、教學、鍵位）可以繼續用本地檔／Steam Cloud；唔影響經濟。

#### B. Backend API（FastAPI）
- **Auth**：`POST /v1/auth/steam`；Steam Web API 驗 ticket；建／取 account；發 session token；檢查 ban。
- **Profile／物品**：讀寫 inventory、deck、presets；開箱、解鎖、升星（transaction + ledger + idempotency）。
- **配對**：queue join/leave/status；自訂房建立；invite／join token 簽發；MMR。
- **伺服器分配**：向 region node agent 要一個 worker；傳 match config（seed、seats、frozen loadouts）；收集 ready 資訊（endpoint／SteamID／hosted address）。
- **結算**：收 game server `finish`；驗證 match／server token；寫 result；idempotent 派獎；更新 rating／stats。
- **Ban／admin**：自家 suspend／ban；Steam Game Ban 提交流程；管理工具（獨立 admin 介面／CLI，唔好同玩家 API 同權限）。
- **Privacy／retention**：刪帳號、資料匯出、log 清理 job。

#### C. Game Server（headless Godot）
- 每場一個 process（或 worker slot）；由 region node agent 啟動，讀 match config（環境變數／本機檔／internal API）。
- 用 `Simulation.start_match`（擴充版）建立權威 state：server 自己生成／接收 seed，寫入 AI seats、frozen decks／stars。
- 監聽對局連線；用 join token（後端 Ed25519 簽名）驗證玩家同座位；唔需要喺 server 做 Steam ticket 驗證（除非 M3 加 secure server／SDR ticket flow）。
- 主 loop：固定 30Hz step；每 tick apply 已驗證 action；drain events；per-viewer 過濾；定時出 snapshot。
- 記錄 action log（tick、seat、action、結果、state hash）→ 完場連 replay 上傳／交後端。
- 完場：送 `MATCH_END` 俾 client；call 後端 `finish`（retry outbox）；收到結算結果後送 `REWARD`（或者 client 自己 fetch）。
- 斷線：AI 接管、保留座位、接受重連。
- 唔直接連 DB、唔持有 Steam publisher key。

#### D. Region Node Agent（每部遊戲 VPS 一個）
- 一個長期運行嘅小 daemon（systemd 服務；Python 或 Go 都得）。
- 對後端提供 internal API：`GET /slots`、`POST /allocate`、`GET /health`（只聽內網／mTLS）。
- 收到 allocate 後：準備 match config、啟動一個 headless Godot worker（Docker container 或 systemd-run／獨立 process）、監控 exit、回收；一個 worker 同一時間只打一場。
- 提供基本 metrics（CPU、記憶體、worker 數、失敗次數）；可 drain（唔再收新場，等現有場完）。

#### E. 資料層
- PostgreSQL：accounts、sessions、profiles、loadouts、inventory_ledger、matches、match_seats、match_rewards、ratings、bans、idempotency。
- Redis：配對 queue、短暫 session／rate limit、server slot 狀態 cache（DB 仍然係最終真相）。
- Object storage（或本機 disk + 備份）：壓縮 action log／replay、server log。

### 3.4 一次快速對戰（quick match）時序

```
Client A          Backend             Node Agent        Game Server      Steam
   │                 │                    │                  │              │
   │ 啟動 → Steam init（Steam 已登入）      │                  │              │
   │ GetAuthTicketForWebApi ────────────────────────────────────────────────►│
   │ ◄─────────────────────────────────────────────── GetTicketForWebApiResponse
   │ POST /v1/auth/steam {ticket} ──►│                                    │
   │                                 │ HTTPS AuthenticateUserTicket ──────►│
   │                                 │ ◄── steamid / 驗證結果              │
   │                                 │ upsert account；發 session token     │
   │ ◄── {session_token, profile} ───│                                    │
   │ POST /v1/queue/join {mode:quick, region:asia} → queue entry（Redis）  │
   │ ◄── {queue_id, state:queued} ───│                                    │
   │                                 │ matcher：4 個玩家（或 timeout）      │
   │                                 │ POST node /allocate ──────────────►│
   │                                 │ ◄── {server_id, endpoint/…} ───────│
   │                                 │ 啟動 worker（match config: seed, seats, loadouts, join token 公鑰）
   │                                 │                    │  POST /internal/matches/{id}/ready
   │                                 │ ◄──────────────────┤ {server_id, endpoint, steam_id}
   │ GET /v1/queue/status（poll）────►│                                    │
   │ ◄── {state:match_found, match_id, endpoint, server_steam_id,         │
   │      seat, join_token, roster} ─│                                    │
   │ 連線 Game Server（ENet / SDR）─────────────────────────────────────────►│
   │ C_HELLO {protocol, match_id, join_token, rules_hash} ───────────────►│
   │ ◄── S_HELLO_OK {seat, roster, tick, server_t} ───────────────────────│
   │ ◄── S_SNAPSHOT（filtered）─────────────────────────────────────────────│
   │ 對局中：C_ACTION / S_ACTION_RESULT / S_EVENTS / S_SNAPSHOT            │
   │ ◄── S_MATCH_END {result} ────────────────────────────────────────────│
   │                                 │ ◄── POST /internal/matches/{id}/finish
   │                                 │ 驗證 → DB transaction 派獎 → 回傳 reward
   │ ◄── S_REWARD {chest +1, profile_version} ────────────────────────────│
   │ GET /v1/me（重新同步 profile）──►│                                    │
```

**開始前 barrier：** 4 個真人座位連接並 `C_READY`（或 15 秒 timeout，未到者轉 AI）→ server 廣播 `S_MATCH_START {start_at_server_t}`；之後先開始 `Simulation`。如果有人中途斷線先 reconnect（未曾入過場），後端可重新發 token 並容許佢喺第一個 `SUMMON_LOCK` 之內補入？**v1 建議唔補位**：未連到就當 AI 佔咗，避免開局後換人／雙重座位；重連只限「開局時已在場、之後斷線」嘅座位。

### 3.5 部署拓撲（起步版）

```
Region: asia（例如 香港／新加坡 VPS）
┌──────────────────────────────────────────────────────────────────┐
│ Public VPS #1（backend）                                          │
│  Caddy/Nginx TLS → FastAPI (uvicorn, 2 workers) → PostgreSQL      │
│  Redis（本機或同一 private network）                                │
│  只開 443；admin 經 SSH tunnel／VPN                                 │
├──────────────────────────────────────────────────────────────────┤
│ Public VPS #2（game node）                                        │
│  node_agent（只聽 private / mTLS）                                 │
│  worker pool（Docker；每個 match 一個 container）                   │
│  開放 UDP 埠（ENet）或只靠 SDR relay（M3 後可以封 UDP 對外）          │
└──────────────────────────────────────────────────────────────────┘
        ▲ HTTPS（client → backend；client → game server 用 UDP）
        │ internal：backend ↔ node_agent ↔ worker（private network／mTLS）
```

- 起步可以 backend + game node 同一部 VPS（但用 Docker network 隔離，game worker 唔可以掂 DB 同 Redis 密碼）；有玩家就拆機。
- 地區：香港／新加坡／東京，視玩家分佈；初期一個 asia region 就夠。配對時可以俾玩家揀 region／用 ping 探測。
- 成本粗估：一部 2 vCPU／4GB 遊戲 VPS 可以跑幾多場取決於實測（M0／M4 benchmark）；以 GDScript 30Hz + 每場最多 ~200 隻怪估算，一個 match 大約佔一小部分 core，保守規劃 5–10 場／vCPU，實際數字到時量。頻寬每場 4 個玩家 × 100 kbps 級數，15 分鐘約 45MB，對 VPS traffic 唔算負擔。SDR 模式下 game node 只需要應付 relay 流量同你嘅 backend。
- 唔建議一開始就上 Kubernetes／Agones；等有規模、需要自動伸縮先考慮（Agones 或 Edgegap 等 orchestration 服務）。Node agent 嘅 interface 設計成日後可以換 allocator 而唔改 game server。

---

## 4. Steam 平台對接

### 4.1 功能總表

| Steam 功能 | 我哋點用 | 階段 | 注意事項 |
| --- | --- | --- | --- |
| **User Auth／Session Tickets** | 玩家登入：client 攞 Web API ticket，後端用 publisher key 向 Steam 驗 | M1 | Ticket 一次性；key 只留喺後端；後端必須另外發自家 session token |
| **Lobby** | 自訂房（好友邀請、房主選座位、按開始）；快速對戰唔一定用 Lobby | M1（基本）／M2（完整） | Lobby 只做社交層；座位、開局、允許哪些 SteamID 入場由後端決定；開局後 `leaveLobby` |
| **Game Server API** | Dedicated server 以獨立身分登入 Steam；M3 用嚟配合 SDR／server 身分 | M3 | Headless build 用 GodotSteam **Server** add-on；`SetDedicatedServer(true)` 要喺 `LogOn` 之前 |
| **SteamNetworkingSockets／SDR** | 對局傳輸：隱藏玩家 IP、防 DDoS、加密、relay | M3 | 開發期用 ENet；GodotSteam 有 Networking Sockets API；hosted dedicated server 模式要 Valve 配合 |
| **Inventory Service** | **v1 唔做主存**；日後可交易／造型物品先用 | 日後 | 我哋嘅卡／碎片／星／箱用自家 DB；Steam Inventory 嘅 server-less 模式只適合 playtime drop，唔適合明確派獎 |
| **MicroTxn／Wallet** | v1 唔賣嘢；日後賣寶箱／造型先接 | 日後 | 一定要經 Steam Wallet；後端要處理 `GetUserInfo`／`GetReport`、退款 clawback、72 小時交易限制 |
| **Cloud** | 只同步本機設定（音量、鍵位、教學進度） | M1／M2 | 進度唔放 Cloud；Cloud 唔係權威 |
| **Stats／Achievements** | 線上成就由 server 經 Web API 解鎖（例如「首場線上勝利」） | M3 | 唔好由 client 自己 unlock；唔好將成就當經濟獎勵 |
| **Leaderboards** | 例如最高分／最多擊殺，日後先做 | 日後 | 用 **Writes: Trusted**，只由後端寫，client 只有讀權 |
| **Game Bans** | 嚴重作弊者由後端經 `ICheatReportingService/RequestPlayerGameBan` 提交 | M4 | 公開喺 Steam 個人檔案；封鎖該 AppID 嘅 secure server；影響 Family Library Sharing 嘅擁有者；唔會自動退款；只為 competitive cheating 用；需要「Manage Signing」權限 |
| **VAC** | 唔依賴 | — | 需要 Valve 安排；我哋主要靠 server authority + 自家 ban |
| **Steam DRM** | 上架時可選用 | 上架 | 只係防隨手複製執行檔，唔係反作弊 |

### 4.2 登入時序（最關鍵嘅一條路）

```
Client（Godot + GodotSteam）                 Backend（FastAPI）                Steam Web API
   │                                             │                               │
   │ Steam 已啟動並登入（steam_appid.txt／Steam client）                             │
   │ getAuthTicketForWebApi("ltr-backend") ────────────────────────────────────────►│（本機 Steam）
   │ ◄─ get_ticket_for_web_api_response_t {ticket bytes, handle}（非同步 callback）│
   │ ticket_hex = ticket.hex_encode()             │                               │
   │ POST /v1/auth/steam {ticket: ticket_hex,     │                               │
   │                      client_version, platform}│                               │
   │ ────────────────────────────────────────────►│                               │
   │                                             │ GET partner.steam-api.com/     │
   │                                             │   ISteamUserAuth/AuthenticateUserTicket/v1
   │                                             │   ?key=<publisher key>&appid=<appid>&ticket=<hex>
   │                                             │ ─────────────────────────────►│
   │                                             │ ◄─ {result:"OK", steamid, ownersteamid, vacbanned, publisherbanned}
   │                                             │ 檢查 appid 正確、steamid 有效、非 publisher ban
   │                                             │ upsert accounts；建立 session token
   │ ◄─ 200 {session_token, account:{steam_id, persona}, profile, loadouts, version}│
   │                                             │                               │
   │ 之後所有 REST：Authorization: Bearer <session_token>                          │
```

**實作守則：**

1. **Ticket 一次性。** `GetAuthTicketForWebApi` 攞到嘅 ticket 只可以用一次；每次重新登入（開 app、token 過期、換 device）都要攞新 ticket。唔好將同一張 ticket 同時用嚟登入後端同其他服務。
2. **等 callback 先送。** `GetAuthTicketForWebApi` 係非同步；未收到 `GetTicketForWebApiResponse_t`（或 GodotSteam 對應 signal）之前唔好送 HTTP。Timeout（例如 10 秒）要俾 UI 重試。
3. **AppID 檢查。** Backend 用自己 config 嘅 AppID 去驗；authenticate 回應如果 appid 唔對、或 `result != OK`，一律 401（唔好 fallback 去 client 自稱嘅 steamid）。
4. **Publisher/Web API Key 只留後端。** 用環境變數／secret manager；唔入 repo、唔入 PCK、唔入 client log。呢條 key 可以代表你嘅 app 去驗 ticket，泄露等於俾人偽造登入。
5. **自家 session token。** 32 bytes CSPRNG，`base64url`；DB 只存 SHA-256 hash；TTL 建議 12–24 小時（或 7 日，加 refresh）；只存 client 記憶體（唔好寫落 `user://` 明文檔；真係要記住就用 OS keyring／加密）。登出／封禁即 revoke。
6. **`ownersteamid`／Family Sharing。** 如果將來要限制 Family Sharing（例如封禁要影響擁有者），backend 要記低 `ownersteamid`；Steam Game Ban 本身會影響共享擁有者。v1 只需要知悉，唔做額外限制。
7. **VAC／publisher ban 欄位。** 只作參考；我哋自己嘅 ban table 才係最終決定（Steam 只會教你 VAC ban 狀態，唔會幫你 ban 非 VAC 遊戲）。
8. **唔好喺 client 自己呼叫 `AuthenticateUserTicket`**，亦唔好將 Steam Web API key 放入 client。
9. **Persona name。** 可以由 backend 用 Web API 攞（`ISteamUser/GetPlayerSummaries`）或者 client 經 Steam 攞咗再送（送入去只作顯示，唔作身分）；建議 backend 快取，每場開局 refresh 一次。

### 4.3 Steam Lobby 同邀請

用途：好友之間開自訂房、組隊、Steam overlay 邀請。**Lobby 唔係權威**：Lobby 入面嘅人數、metadata、座位全部可以被 lobby 成員改，所以只可以當「召集」用。

流程：

1. 房主 client `createLobby(LOBBY_TYPE_FRIENDS_ONLY 或 PUBLIC, maxMembers=4)`，設定 metadata：`mode=custom`、`version`、`region`、`state=open`。
2. Steam 好友經 overlay／好友列表加入；client 收到 `lobby_chat_update_t`／`lobby_data_update_t`，更新房內名單。
3. 外部邀請：Steam overlay「Invite friends」；好友接受後如果遊戲未開，會以 `+connect_lobby <lobby_id>` 啟動，client 啟動時要 parse command line，或收到 `game_lobby_join_requested_t`（Steam callback）之後 `joinLobby(lobby_id)`。
4. 房主按「開始」：
   - Client `POST /v1/matches/custom`，帶 `lobby_id`（可選）同 `steam_ids`（lobby 成員；**只係 allowlist，唔係身分證明**）。
   - Backend 建立 `matches`（status=`allocating`）、`match_seats`（最多 4 個 human，剩餘 AI；指定咗 AI 難度就用，否則 default `normal`）、每個入選 SteamID 一條 invite。
   - Backend 通知 Lobby 成員嘅 client（佢哋已經喺度 poll `GET /v1/matches/invites`，或者房主經 Lobby chat／shared metadata 傳 `match_id`）；每個 client 用**自己嘅 session token** `POST /v1/matches/{match_id}/accept` → 後端確認「你嘅 SteamID 真係喺 allowlist」→ 發 join token + 連線資訊。
   - 未 accept 嘅座位（例如有人唔喺度）由 AI 補。
5. 所有人收到 `S_MATCH_START` 之前，client 保持喺 Lobby；收到後 `leaveLobby(lobby_id)`（避免好友以為仲可以加入）。
6. Lobby metadata 必須包含 `protocol_ver` 同 `rules_hash`；唔夾嘅 client 唔好顯示「可加入」，並提示更新。

**限制：** 快速對戰唔需要 Lobby；如果日後要做「同朋友一齊排 quick」，先喺 Lobby 組隊，再由房主帶隊入 queue（back-end 要為 party 預留 4 個位；v1 唔做，見開放決策）。

### 4.4 傳輸：ENet → SteamNetworkingSockets／SDR

#### 點解要分兩階段

- **M1 用 ENet（或 `NetTransport` 介面背後嘅 UDP）**：零 Steam 審批、本地同 loopback 都易 debug、Godot 內置 `ENetMultiplayerPeer` 已經有；代價係玩家 IP 互相可見（其實 client 只連 server，玩家之間唔會直連，所以玩家 IP 唔會泄露俾其他玩家；只係 server IP 暴露，容易被 UDP flood）、冇 Steam 身分綁定、冇 relay。
- **M3 用 SteamNetworkingSockets（SDR）**：所有對局流量經 Valve relay，玩家／伺服器 IP 隱藏、流量認證同加密、有基本 rate limit、防 DDoS；Steam 亦建議用 SDR 做 multiplayer 傳輸。代價係要 GodotSteam Networking Sockets API、server 可能要 GodotSteam Server build、有 setup 同審批流程。

#### Transport 抽象

GDScript 入面開一個細 interface，唔好將 ENet 嘅 peer／packet API 散落 gameplay：

```gdscript
# scripts/net/net_transport.gd（示意）
class_name NetTransport
extends RefCounted

signal peer_connected(peer_id: int)
signal peer_disconnected(peer_id: int)
signal packet_received(peer_id: int, payload: PackedByteArray)

func host(port: int) -> Error: ...
func connect_to(endpoint: Dictionary) -> Error: ...
func send(peer_id: int, payload: PackedByteArray, reliable: bool) -> void: ...
func broadcast(payload: PackedByteArray, reliable: bool, exclude: int = -1) -> void: ...
func poll() -> void: ...
func close() -> void: ...
```

- `E netTransport`: 用 `ENetMultiplayerPeer`／`ENetConnection`；`reliable=true` → `TRANSFER_MODE_RELIABLE`，false → `UNRELIABLE`（或 `UNRELIABLE_ORDERED`）。
- `SteamTransport`（M3）：用 `SteamNetworkingSockets`（GodotSteam `createListenSocketP2P`／`connectP2P`／`acceptConnection`／`sendMessageToConnection`／`receiveMessagesOnConnection`）；用 connection handle 做 `peer_id` 映射。
- Transport 只管「送 byte array」；上層 `Protocol` 做 encode／decode、seq、ack（如果 transport 冇提供）。
- Server 同 client 都用同一 `Protocol`；測試可以用 `LoopbackTransport`（in-process queue），唔使用真實 socket。

#### SDR 部署模式（M3）

| 模式 | Server 點監聽 | Client 點連 | 適用 | 要求 |
| --- | --- | --- | --- | --- |
| **Simple P2P（SDR relay）** | `Steam.createListenSocketP2P(virtual_port, options)`（或 IP socket，由 SDR 代理） | `Steam.connectP2P(server_steam_id, virtual_port, options)` | 我哋最可能用：server 喺任何 VPS，經 SDR 收發 | Server 要登入 Steam（Game Server API，anonymous 或 GSLT）；用 GodotSteam **Server** build 做專用 server；client 要 `initRelayNetworkAccess()`；backend 要知道 server 嘅 SteamID |
| **Hosted Dedicated Server** | `Steam.createHostedDedicatedServerListenSocket(virtual_port, options)` | `Steam.connectToHostedDedicatedServer(steam_id, virtual_port, options)` | 日後喺 Valve 指定 data center 跑 | 要 Valve 批（SDR key／cert、指定 DC、server 用 game coordinator SDK 攞 ticket）；流程長，**M1 就要開始問 Valve**，但唔好當佢係 M3 嘅前置 |
| **Plain UDP（dev／fallback）** | 普通 UDP listen | 普通 UDP connect | 開發、內部測試、SDR 故障 fallback | 冇 SDR 保護；正式環境要用 backend 發 join token 授權；唔好當長遠方案 |

**GodotSteam 具體注意（以現有文件為準，實作時再核對版本）：**

- GodotSteam 嘅 Networking Sockets 功能主要喺 `Steam`（client）同 `SteamServer`（Server build）singleton；**唔好**同主線 Godot 內置 `ENetMultiplayerPeer` 混用。
- 初始化次序：client `SteamInitEx()` → sign in → `Steam.initRelayNetworkAccess()`（等 relay 可用先連）；server `SteamServer.serverInitEx(app_id)` → `setDedicatedServer(true)` → `logOn(token)` 或 `logOnAnonymous()` → 攞 `getSteamID()` → `createListenSocketP2P(...)`。
- `SDR_LISTEN_PORT`：hosted dedicated server 模式下，SDR 會指定你要聽嘅 port；喺 process env 讀，唔好 hardcode。`SDR_IP`、`SDR_POPID`（空白＝「dev」環境，**正式環境一定要設**）、`SDR_PRIVATE_KEY`、`SDR_CERT`、`SDR_NETWORK_CONFIG` 同理；私鑰／cert 只放 secret manager，唔入 repo。
- Server SteamID：anonymous logon 每次重啟都會變；所以 node agent 要喺 worker ready 時將 `server_steam_id` ＋ virtual port 報返 backend，backend 先發俾 client（client 唔好 cache）。
- 連線授權：SDR 只保證「對面係一個 Steam 用戶／遊戲伺服器」，唔保證「佢有權坐呢個位」。所以 `C_HELLO` 入面嘅 join token 驗證**照樣要做**，而且要做喺任何 game 訊息之前。未驗證嘅 connection 5 秒收唔到有效 HELLO 就 disconnect。
- 開發環境：`SDR_POPID` 留空會被當「dev」，只適合本機／內部測試；Steam 可能要用測試 AppID 同 dev 帳號。詳情以 Steamworks「Steam Datagram Relay」文件為準。
- SDR／Networking Sockets 只支援有 Steam 版本嘅遊戲；如果日後上其他 store，要為非 Steam 版保留 ENet／其他 transport（我哋嘅 `NetTransport` 抽象正好應付）。

**為何 client 唔會見到其他玩家 IP：** 就算 ENet 模式，拓撲都係「client → game server」星型，玩家之間冇直接連線；SDR 再進一步隱藏 server IP（client 只見到 Steam relay 節點）。所以「玩家 IP 泄露」喺 v1 本身唔存在；SDR 主要價值係保護 server IP、防 UDP flood、加密、Steam 身分。

### 4.5 Game Server API／GSLT

- **Anonymous logon**：`logOnAnonymous()`；每次重啟新 SteamID。適合「冇 server browser、冇 VAC、SteamID 由 backend 動態傳俾 client」嘅 dedicated fleet。**M3 建議先用 anonymous**，最簡單。
- **GSLT**：喺 steamcommunity.com/dev/managegameservers 用 base AppID 產生；一個運行中嘅 server instance 用一個 token；**唔可以**多個 instance 共用同一 GSLT（會被 Steam 踢）；存 secret manager；唔入 repo／log／client。需要 GSLT 嘅情況：要固定 server 身分、要上 server browser、要用 VAC secure。v1 唔需要，預留。
- `setDedicatedServer(true)`：必須喺 `logOn`／`logOnAnonymous` 之前叫；否則 Steam 會當你係 client，唔可以用 dedicated server 相關功能。Headless build 一定要有 GodotSteam Server add-on（client 版 add-on 嘅 `Steam` singleton 唔會自動變 dedicated server）。
- Server 唔使做 Steam ticket 驗證（用自家 join token 就夠）；只有日後想用 VAC／secure server／hosted DC 時，先需要接 `BeginAuthSession` 等 flow。
- Server 唔需要開 server browser（`SetGameTags`／`SetAdvertiseServerActive` 等）——我哋用 backend 配對，唔用 Valve 嘅 server list。

### 4.6 Steam Inventory Service：點解 v1 唔用

Steam Inventory Service 有兩個模式：

| 模式 | 派物品方法 | 適合 | 唔適合 |
| --- | --- | --- | --- |
| Server-less（client 呼叫 `TriggerItemDrop` 等） | Client 以 playtime drop 方式觸發；item definitions 喺 Steamworks 後台 | 免費遊戲 playtime drop、簡單飾品 | 明確派獎（寶箱、排名獎勵）、需要同自己進度綁定嘅卡牌；client key 可以做假 |
| Trusted server（publisher key 呼叫 `AddItem` 等） | 後端用 privileged key 明確加物品 | 可交易／market 物品、跨遊戲物品 | 需要自己處理 Steam inventory 同自家 DB 兩套真相、syncing、item definitions 版本 |

我哋嘅物品（32 張卡、碎片、星、寶箱、牌組）有幾個特質：

- 同進度深度綁定（碎片合成、星級、保底式轉換），需要 transaction 一致性；放 Steam Inventory 反而要雙寫同步。
- v1 冇交易、冇市場、冇送禮；Steam Inventory 最大價值（trading／Steam 市場）用唔著。
- 自家 PostgreSQL 可以直接做 ledger、idempotency、客服補償、ban 審計，簡單好多。
- Steam Inventory 嘅 item schema 更改／版本管理要喺 Steamworks 後台做，唔靈活。

**結論：** v1 進度物品全部自家 DB。日後如果真係要做「可交易造型／steam market」，先將嗰類物品搬去 Steam Inventory（trusted server 模式），卡牌進度留自家 DB，兩者用 `steam_inventory_item_id` 關聯。架構上：`profiles.inventory` 用 JSONB，預留 `external_items` 欄位。

### 4.7 MicroTxn／Steam Wallet（日後）

如果 v1 之後要賣寶箱、造型、通行證：

- **必須**用 Steam MicroTxn（Steam Wallet）——Steam 規則唔容許用其他支付方式賣遊戲內數位物品。
- 流程：client 發起購買 → 後端 `ISteamMicroTxn/InitTxn`（帶 orderid、steamid、item id、金額）→ 俾 client 開 Steam overlay 授權 → Steam callback／client 通知 → 後端 `FinalizeTxn` → `QueryTxn` 確認。
- 防欺詐：`GetUserInfo` 檢查 `Active`／`Trusted`／`Locked`；`GetReport` 每日一次，處理 refund／chargeback／fraud；新購買後 72 小時內禁止交易／送禮（避免盜用信用卡）；遇到退款要 clawback（收回物品；如果玩家已用咗，記負數／停權）。
- 對應員工帳號／測試：Steamworks 有 test accounts／sandbox。
- 呢啲全部係「真錢」流程，audit／客服要求高；v1 唔賣嘢可以避免成條 line item。

### 4.8 Steam Cloud、Stats、Achievements、Leaderboards

- **Cloud**：只同步 `settings.json`（音量、鍵位、語言、教學 flag）＋可選嘅離線 profile **備份**（明確標示「只供離線模式」）。線上模式開機時一律以後端 profile 為準，唔會讀 Cloud 嘅進度。如果將本地 `profile.json` 放 Cloud，玩家可以喺另一部機改完再 sync 返——所以線上版 UI 要分開「離線存檔」同「線上進度」兩個位，避免玩家混淆。
- **Stats／Achievements**：成就由 server 喺 match finish 後經 Web API 寫（`ISteamUserStats/SetUserStatsForGame` 或 game server stats），client 只讀。成就唔可以解鎖物品（避免經濟繞路）；純粹係標記。
- **Leaderboards**：如果用，開 **Writes: Trusted**（只有 Steam Web API／publisher key 可以寫），client 只有讀；分數一定由 server 結算後寫，唔好信 client submit。v1 唔做 ranked 顯示亦可先唔用 Leaderboards，用自家 DB 已經夠。

### 4.9 Game Bans、自家 Ban 同申訴

- **自家 ban（DB）**：`accounts.status`／`bans` 表；範圍：`online`（唔可以排隊／登入online）、`game_ban`（Steam 層）。由後端 Auth／queue API 檢查；即時生效（session revoke）。可以臨時（suspended）或永久。
- **Steam Game Ban**：`ICheatReportingService/RequestPlayerGameBan`（Web API，需 publisher key 同「Manage Signing」權限）。效果：公開喺 Steam 個人檔案、封鎖該 AppID 嘅 secure server、影響 Family Library Sharing 擁有者；唔會自動退款；Valve 講明只應該用喺 competitive cheating（唔好用嚟封「離線改檔」或者言語問題——言論／行為問題用自家 ban／Steam 舉報）。
- 需要保留證據：match replay、action log、異常偵測記錄（見 6.7）。Game Ban 一經提交會公開，所以要有人工覆核步驟，唔好全自動。
- 申訴：Steam 支持／客服 email；提供 match replay hash；自家 ban 可以喺後台查閱同解除。
- 注意：Game Ban 唔會幫你收返已派物品；經濟濫用主要靠 rate limit、每日上限、異常偵測同自家 ban。

## 5. 多人連線設計

### 5.1 座位、陣營同身分

| Seat | 陣營 id（`GameData.FACTIONS[seat].id`） | 顏色 | 說明 |
| --- | --- | --- | --- |
| 0 | `crimson` | 紅 | 現時單機嘅人類座位；線上唔再固定係人 |
| 1 | `azure` | 藍 | 現時 AI normal |
| 2 | `verdant` | 綠 | 現時 AI hard |
| 3 | `amber` | 橙 | 現時 AI easy |

- 一場對局入面，每個 seat 只可以有一個控制者：`human(account_id)` 或者 `ai(difficulty)`。
- `seat → 陣營 id` 係固定對應；`Simulation` 內部仍然用陣營 id 做 `player_id`，server 另外維護 `seat_by_player_id` / `player_id_by_seat`。
- **連線 = 座位。** 玩家連入之後，用 `C_HELLO` 帶嘅 join token 驗證並綁定 seat；之後所有 `C_ACTION` 一律用「呢條連線綁定嘅 seat」做 `player_id`。Action packet 入面**冇** player id 欄位，免得俾人冒充。
- 一個 seat 同一時間只有一條 active connection。同一 seat 有新連線成功 HELLO（例如重連）→ 舊連線收到 `S_ERROR{reason:"replaced"}` 後被關閉；新連線由 server 最新 state 繼續。

### 5.2 為何唔用 lockstep／客戶端模擬

現有單機係「client 自己跑 `Simulation`」。線上如果照搬（所有 client 跑同一 seed、同步 action），會有三個致命問題：

1. **隱藏資訊。** `is_visible_to` 刻意唔俾對手見到隱形怪、對手金幣／收入。Lockstep 要將所有 action + seed 派俾所有 client 自己計，等於將隱藏資訊嘅「原料」送咗出去；改一個 client 就可以計到對手全部經濟同隱形怪位置（就算 UI 唔顯示）。
2. **改檔容易。** Client 有 seed 同所有 action，就可以自己改規則／跳時間／計出「最佳 action」；勝負由 client 自己判，無法阻止。
3. **版本唔一致。** 玩家改咗 game 檔案或者 rules 唔同，lockstep 會 desync；server authority 可以直接拒收唔同 `rules_hash`。

所以：**Server 跑唯一權威 `Simulation`；Client 只收「你呢個 viewer 有權見嘅 state」**，再用同一個 class 做 view-only 顯示。代價係多咗 server 運算同頻寬，但呢隻 game 每場只有 4 個玩家、30Hz 邏輯，成本很低（見 5.9）。

### 5.3 遊戲伺服器主迴圈

Server 每 tick（固定 1/30 秒，用累加器追 wall clock，唔可以因為 lag 一次跳多步）：

```
每個 server tick（sim_tick += 1）：
  1. 收包：transport.poll()；decode；HELLO／READY／ACTION／PING；驗證後入 per-seat queue
  2. 套 action：按到達次序（同 tick 內）逐個
       - 驗證 schema／rate limit／seq／對局狀態
       - 成功：sim.apply_action(seat_player_id, action)；寫 action log {sim_tick, seat, seq, action, source}
       - 失敗：寫 rejected log＋telemetry；回 S_ACTION_RESULT{ok:false, reason}
  3. AI 控制：到咗 AI 決策 tick（例如每 60 sim ticks）就為每個 AI／被接管 seat 叫 GameAI.decide()
       - 所有 AI 決策喺同一個 tick 內完成，並寫入 action log（source="ai"）
  4. sim.step(FIXED_DT)
  5. events = sim.drain_events()；按 viewer 過濾，累積（同一 tick 可以 batch 埋）
  6. 每 3 ticks（10Hz）：為每個 viewer 產生 snapshot，送 S_SNAPSHOT
  7. 有 events 就送 S_EVENTS（reliable）
  8. 心跳：每 5 秒送 S_PING／收 C_PING（或者靠 transport keepalive）
  9. 檢查完場：sim.state.status == "ended" → 收尾流程（5.8）
```

- `sim.step` 嘅次序（income → base wave → aura → movement → combat → elimination → time limit）唔可以改；所有 client 同 server 都係同一份 `simulation.gd`，所以顯示會一致。
- AI 決策必須**用 sim tick 驅動**，唔可以用 wall-clock timer（而家 `main.gd` 係每 2 秒 real time 跑一次）；否則重播唔會一致。建議每 60 ticks（2 秒）一次，同現有節奏一樣。
- Server 嘅 wall clock 只用嚟決定「幾時跑下一個 tick」同 timeout；遊戲邏輯一律用 `sim_tick` 同 `state.t`。

### 5.4 訊息協議

所有封包：`uint32 length（little-endian）| uint8 type | payload`。Control 類用 JSON（易 debug，量少），高頻對局類（snapshot／events）用二進位（見附錄 A）；`protocol_ver` 唔同直接拒連。

#### Client → Server

| Type | 名稱 | 可靠？ | Payload | 說明 |
| --- | --- | --- | --- | --- |
| `0x01` | `C_HELLO` | 可靠 | `{protocol_ver, match_id, join_token, rules_hash, client_version}` | 連上第一件事；驗 token、match、rules hash；成功回 `S_HELLO_OK` |
| `0x02` | `C_READY` | 可靠 | `{}` | 資源載入完，可以開局；server 集齊人或 timeout 就 `S_MATCH_START` |
| `0x10` | `C_ACTION` | 可靠 | `{seq:u32, kind:u8, ...args}` | 玩家操作意圖；kind：`build/upgrade/sell/summon/upgradeMonster`（args 同 `Simulation.apply_action` 一致，但 server 嚴格驗型別同範圍） |
| `0x11` | `C_CANCEL_ACTION` | 可靠 | `{seq:u32}` | 可選：未得到 result 前取消（例如連按）；server 未套用就跳過 |
| `0x20` | `C_PING` | 不可靠 | `{client_time_ms:i64}` | 量 RTT／估算時鐘偏移 |
| `0x21` | `C_LEAVE` | 可靠 | `{reason}` | 主動離開（視為放棄，座位轉 AI；可重連） |
| `0x22` | `C_ACK_SNAPSHOT` | 不可靠 | `{sim_tick:u32}` | 可選：量測；唔係正確性必須 |
| `0x30` | `C_RESYNC_REQUEST` | 可靠 | `{}` | Client 覺得 state 唔對（例如漏咗太多 snapshot）→ server 即刻補 full snapshot |

#### Server → Client

| Type | 名稱 | 可靠？ | Payload | 說明 |
| --- | --- | --- | --- | --- |
| `0x81` | `S_HELLO_OK` | 可靠 | `{seat, faction_id, roster, sim_tick, server_t, last_action_seq, rules_hash, reconnect}` | Roster：每個 seat 嘅顯示名、係人／AI、連接狀態；唔包含對手 deck |
| `0x82` | `S_ERROR` | 可靠 | `{code, message}` | `code`：`bad_token/expired_token/rules_mismatch/version_mismatch/match_full/replaced/rate_limited/not_ready/...` |
| `0x83` | `S_MATCH_START` | 可靠 | `{start_at_server_t, time_limit, overtime}` | 倒數幾秒後開始（或即時）；之後先會有 `S_SNAPSHOT` 流 |
| `0x84` | `S_SNAPSHOT` | 不可靠 | 二進位，見附錄 A | 每個 viewer 專屬過濾；10Hz；含 `sim_tick`、`t`、玩家公開／自己私有欄位、塔、可見怪 |
| `0x85` | `S_EVENTS` | 可靠 | 二進位 event batch | 同一 tick 或幾個 tick 嘅事件；已經按 viewer 過濾 |
| `0x86` | `S_ACTION_RESULT` | 可靠 | `{seq, ok, reason, sim_tick, own_gold, own_income}` | 對應 `C_ACTION`；失敗 `reason` 用 `GameData.action_message()` 嘅 key |
| `0x87` | `S_SEAT_STATE` | 可靠 | `{seat, connected, ai_takeover, persona, ...}` | 玩家連線／斷線／AI 接管／重連通知；UI 顯示「已離線，AI 接管中」 |
| `0x88` | `S_MATCH_END` | 可靠 | `{reason, ended_at, ranks:[{seat, rank, alive, hp}], winner_seat}` | 對局結束、名次；**未含獎勵** |
| `0x89` | `S_REWARD` | 可靠 | `{ok, chests_added, profile_version, reward_summary, error?}` | 後端結算完先送；`ok=false` 表示結算失敗（client 可重試 fetch `/v1/me`） |
| `0x8A` | `S_AI_TAKEOVER` | 可靠 | `{seat, enabled, difficulty}` | （可合併入 `S_SEAT_STATE`） |
| `0x8B` | `S_SERVER_SHUTDOWN` | 可靠 | `{reason, retry_after}` | Server drain／崩潰前通知；此場作廢、不派獎 |
| `0xA0` | `S_PONG` | 不可靠 | `{client_time_ms, server_time_ms}` | RTT／時鐘同步 |

**設計備註：**

- Action 用可靠 channel；Snapshot 用不可靠（掉咗下個補上；訂閱式 delta 留待 M2／M4 優化）。
- 所有控制訊息都有 `match_id` 驗證（連線 handshake 已綁定 match，之後 packet 唔使重複帶）。
- Server **唔會**將 `seed`、`rng` 狀態、`_spawn_gate`、`incoming`（AI 用嘅召喚佇列）、對手 deck、對手金幣／收入／升級等級放入任何封包。詳見 5.6。
- `C_ACTION` 嘅 args 要嚴格驗：整數範圍（`col 0..25`、`row 0..9`、`tower_id` 正整數且存在、`tower_type`／`monster_type` 喺 `GameData` 表入面、`monster_type` 必須喺該玩家 deck）；唔接受 float、string、NaN、負數、超長 array／未知 key。
- 每個訊息有大小上限（例如 control ≤ 4KB、action ≤ 256B、HELLO ≤ 2KB）；超過即刻 disconnect＋記 telemetry。
- 未知 type 一律忽略／記數，唔好 crash。

### 5.5 連線握手同對局狀態機

#### 對局生命週期（後端 `matches.status`）

```
queued（只係 queue，未有 match）
   │ 4 人／timeout／自訂房開始
   ▼
allocating ──失敗──► voided（client 返 queue 或報錯）
   │ node agent 開咗 worker、ready
   ▼
starting（worker 等齊人 C_READY；最長 15 秒）
   │ 全部 human ready 或 timeout（未 ready 者轉 AI）
   ▼
running（Simulation 跑緊；可以 disconnect／reconnect／AI 接管）
   │ sim 完場（全滅／time limit／只剩一個）
   ▼
ending（server 送 S_MATCH_END、上傳 replay、call finish）
   │ 後端驗證＋transaction
   ▼
settled（派獎完成；S_REWARD）
   │
   └─ 任何階段 server 崩／back-end 判定無效 ──► voided
```

- `voided`：冇獎勵、冇 rating 變化；client 提示「此場作廢」，可重新排隊。
- `settled` 之後重複收到 `finish`：idempotent 回傳之前結果，唔會再派獎（見 7.4）。
- 一場 `starting` 階段如果 15 秒內完全冇 human ready（例如全部連唔到）→ node agent 收 worker、後端 voided。

#### Game Server 內部狀態

```
WAIT_HELLO → WAIT_READY → RUNNING → ENDED → SETTLING → CLOSED
```

- `WAIT_HELLO`：開始聽 transport；收到合法 `C_HELLO` 先綁 seat；可以多條連線同時 handshake。
- `WAIT_READY`：全部 human 座已 HELLO ＋ C_READY，或 15 秒 timeout（未到者 controller 轉 AI，座位仍然預留俾人重連？——**未連過就唔預留**：timeout 後該 seat 永久 AI；已連過但斷線嘅 seat 先可以重連）。
- `RUNNING`：每 tick 驗 seat 連線超時（例如 10 秒冇心跳 → 標記 disconnected → 5 秒後 AI 接管；`S_SEAT_STATE` 通知其他人）。
- `ENDED`：停止收 action；送最終 snapshot + `S_MATCH_END`；等所有 client ACK 或 5 秒。
- `SETTLING`：上傳 replay／action log 去後端（或 object storage）＋ call `POST /internal/matches/{id}/finish`（帶 server token）；失敗就 exponential backoff retry（最多例如 10 分鐘，之後標 `settlement_pending` 交後端 job 處理）。
- `CLOSED`：送 `S_REWARD` 俾仍然連線嘅 client；關連線；process exit。

#### 重連（reconnect）

1. Client 重開／網絡回復：用 session token 叫 `GET /v1/me/active-match`；後端查 `matches` + `match_seats`（該 account 有 running／starting 場）→ 若果係，發新 join token（舊 token 唔使 revoke，因為 server 會用新連線取代舊連線）。
2. Client 連返同一 server endpoint／SteamID，`C_HELLO` 帶新 token；server 驗 match 仍在 RUNNING → 綁 seat；如果之前 AI 接管，即刻轉返 human；送 `S_HELLO_OK{reconnect:true}` + full snapshot + 之後嘅 events。
3. 重連窗口：成場 `RUNNING` 期間都可以重連（唔止 30 秒）；但座位由 AI 接管期間，玩家有可能已被淘汰——照樣可以連返，client 顯示「已被淘汰／觀戰」狀態（v1 可以只顯示結果畫面）。
4. 重連時 client 本地未確認嘅 action：`S_HELLO_OK.last_action_seq` 話俾 client 知 server 收到邊個 seq；client 丟棄 ≤ 該 seq 嘅 pending，> 嘅如果仍然想做就重新送（server 會按新 `sim_tick` 重新驗證）。
5. 如果場已經 `ending/settled`：`GET /v1/me/active-match` 回 `null`；client 去 `GET /v1/matches/{id}/result` 攞結果同獎勵。

**斷線策略（建議值，可調）：**
- 10 秒冇任何 packet（含 ping）→ 標記 disconnected，UI 通知。
- +5 秒（即總共 15 秒）→ AI 接管，AI 難度 `normal`；座位保留。
- 任何時候重連 → 即時收回控制。
- 全場完全冇 human 在線持續 60 秒（或者 n 個 human 都走晒而 AI 之間打完都要等 16 分鐘？）→ 為免浪費 server，`match` 可以提前 voided（唔派獎），或者由 AI 快進打完唔派獎；建議：**冇任何 connected human 超過 60 秒 → void**（server 通知後端；client 重連會見到場已 void，返大廳）。

### 5.6 可見性過濾（fog of war）

Server 係唯一知道全部 state 嘅地方；**過濾要做喺 server 出 packet 之前**，client 永遠收唔到唔應該見嘅資料。現有 `Simulation.is_visible_to(monster, viewer_id)` 已經定義咗可見性規則：

- 非隱形怪：所有人可見。
- 隱形怪（`invisible`）：擁有者自己可見；被 `marked_until` 標記期間所有人可見；viewer 自己嘅塔有 `reveals` 且喺射程內（同 lane）可見。
- 其他：不可見。

#### Snapshot 過濾規則

| 資料 | 自己 seat | 其他 seat | 備註 |
| --- | --- | --- | --- |
| 所有塔（位置、類型、等級、HP、是否賣鎖） | 全部 | 全部 | 塔係場上公開資訊；`battle_view` 需要畫 |
| 所有怪物（自己） | 全部（含隱形） | 只限 `is_visible_to(m, viewer)` | 隱形怪對對手完全消失（唔係 `alpha=0`，係根本唔喺 array） |
| 怪物 HP／armor／狀態（減速、標記等） | 全部 | 只限可見 | 敵人可見時，HP bar 係公開 |
| 玩家 HP、存活、排名 | 自己＋公開 | 公開 | 現有 UI 對其他玩家顯示 HP |
| 玩家金幣、收入、`monster_levels`（全域升級） | 自己 | **唔送**（或填 0，client 唔顯示） | 對手 UI 而家只顯示難度／HP |
| 玩家 deck、star、AI 難度（如係真 AI 補位） | 自己 | 唔送 | Roster 只顯示名同「玩家／AI」；AI 難度唔送 |
| 種子、`rng` 內部狀態、`_spawn_gate`、`incoming` | 唔送 | 唔送 | 冇任何理由要俾 client |
| 對局 config（其他 seat 嘅 account_id／steam_id） | 只送自己 | 唔送 | 只送顯示名同 seat |

#### Event 過濾規則

| Event | 受眾 | 備註 |
| --- | --- | --- |
| `baseWave` | 所有人 | 全場公告 |
| `eliminated` | 所有人 | 淘汰係公開 |
| `matchEnd` | 所有人 | 只喺 server 決定結束後送（唔好靠 client 自己判） |
| `leak` | 被 leak 嘅玩家＋見到該怪嘅 viewer | HP 變化係公開（下個 snapshot 見到）；洩漏位置／怪種類按可見性過濾；對其他人可送「某玩家洩漏」摘要而唔送座標 |
| `towersCleared` | 所有人 | 清塔係公開 |
| `summoned` | 所有人（依現有設計） | 召喚係公開情報（通知＋傳送門特效）；**唔包含**怪物 HP／精確 hidden 資訊；若日後要更硬，可以只送俾被召喚目標（開放決策） |
| `towerBuilt`／`towerUpgraded`／`towerDestroyed` | 所有人 | 塔公開 |
| `income`／`incomeFast` | 只有擁有者 | 收入係私有 |
| `monsterUpgraded` | 只有擁有者 | 全域升級等級私有 |
| `shot` | 擁有塔嘅玩家＋見到目標怪嘅 viewer | 目標怪對 viewer 唔可見 → 呢個 viewer 收唔到呢一發；或者只送「塔開火」而唔帶目標座標（避免暴露隱形怪位置） |
| `breath`／`explode` | 擁有者＋見到來源怪嘅 viewer | 同上，避免用特效暴露隱形怪 |
| `teleport` | 擁有者＋見到該怪嘅 viewer | 同上 |
| `kill` | 攻擊者、被殺怪擁有者、見到該怪嘅 viewer | 擊殺廣播唔可以泄露隱形怪位置；對唔可見嘅 viewer 只送不含座標嘅摘要 |
| `action rejected`（`S_ACTION_RESULT`） | 只有發送者 | |

**實作方式：** `Simulation` 加 `events_for(viewer_id)`（或者 server 層 filter），用同一套 `is_visible_to`；每條 event 自帶 `refs`（tower_id／monster_id）同 `owner_seat`，server 用呢啲做判斷。加測試：對每個 viewer、每個 event／snapshot 做 assert（見 8.6）。

**思考：`summoned` 公開係咪一個漏洞？** 依現有玩法，被召喚方一定要知（遊戲體驗），隱形只係遮「位置同血量」。公開「某人召喚咗某怪」等於俾對手知 deck 同策略，但呢個係現有設計已接受嘅情報；如果將來想加強，可以將 `summoned` 改為只送 victim（或者延遲 5 秒），但唔好喺 v1 改，避免影響平衡。呢個列喺開放決策。

### 5.7 配對（matchmaking）

#### 快速對戰

- Client `POST /v1/queue/join {mode:"quick", region:"asia", party_size:1}` → backend 檢查：未登入、被封、已喺另一場／queue → 建 queue entry（Redis + DB 記錄），回 `{queue_id}`。
- Matcher（backend 內背景 loop，每 1 秒）：
  - 按 region、mode 分組；先試完美 4 人；唔夠就 2–3 人＋AI 補；1 人等 timeout。
  - 建議規則：等 10 秒後可以 AI 補位（例如 2 人＋2 AI）；等 45–60 秒後 1 人＋3 AI（或者問玩家要唔要繼續等——v1 直接開，避免呆等）。
  - 唔好將 rating 差距大嘅人硬配；v1 可以只用 hidden rating 由 1000 開始、差值 > 300 就唔配（或者人少時放寬），AI 補位平衡。
  - 同一批玩家唔好連續配到？v1 唔理。
- 齊人 → 建立 `matches`（`seed` 用 CSPRNG 產生 64-bit 整數，唔好由 client 或時間推導）、`match_seats`、invite 紀錄；叫 node agent allocate；成功 ready 後，client poll `GET /v1/queue/status` 或 WebSocket／long-poll 收到 `match_found`。
- Queue timeout：60–90 秒都配唔到 → 開 AI 場（1 人亦可）或者錯誤提示；要防止「排隊時離開」— entry 有 TTL，心跳／poll 更新，逾時自動清。
- **排隊／開局期間嘅封禁／登出：** 每次 join / match 建立前重新檢查 account status；被封即刻踢出 queue。

#### 自訂房

- 見 4.3；`POST /v1/matches/custom {steam_ids:[...], ai_fill:true, ai_difficulty:"normal", mode:"custom"}`。房主一定要喺名單入面；最多 4 個唔重複 SteamID；其餘 AI 補。
- 自訂房 v1 可以照派箱（同 quick 一樣），但要防刷：見 7.7（每日上限／最低人類數）。如果擔心「同朋友互刷」，可以日後將 custom 設為唔派箱；v1 建議同一 policy + daily cap。
- 名單只係 allowlist：每個玩家用自己 Steam ticket 登入嘅 account 去 accept；account 嘅 SteamID 要同 allowlist 對得上。唔可以幫人 accept。

#### Region／延遲

- 初期一個 region（asia）。Client 可以量度 backend／game node ping（`/v1/regions` 回 candidate endpoints）；玩家可以手動揀 region。
- Backend 分配 server 時，優先同 region；如果該 region 冇 slot，可以 fallback 另一個 region 並通知 client（或者等一會）。

### 5.8 對局結束、結果同獎勵時序

```
Game Server                         Backend                         Client
   │ sim 完場（sim.state.status=ended）│                               │
   │ 產生 provisional result（用 sim.state.rank）                      │
   │ 送 S_MATCH_END（所有在線 client）─┼──────────────────────────────►│ 顯示結果畫面（暫無獎勵）
   │ 整理 action log + replay（壓縮）   │                               │
   │ POST /internal/matches/{id}/finish│                               │
   │ {server_token, sim_tick, result, action_log_sha256, replay}       │
   │ ─────────────────────────────────►│ 驗 server token、match 狀態     │
   │                                   │ 驗 result 同 action log 一致？   │
   │                                   │ DB transaction：settled + 派獎   │
   │ ◄── {ok, rewards:{account_id: ...}}│                               │
   │ 送 S_REWARD 俾各在線 client ───────┼──────────────────────────────►│ 顯示 +1 箱／解鎖動畫
   │                                   │                               │ GET /v1/me 重新同步
```

- **結算依據：** 唔好信 client 自稱名次；用 game server（我哋控制）交嘅 result。後端可以額外驗：`result` 入面每個 seat 嘅 account_id 同 `match_seats` 一致、名次係 1–4 嘅 permutation、winner 合理；如果 `replay` 可用，背景 job 重播驗證（見 6.7）。
- **提早被淘汰嘅玩家：** `_show_result` 現時喺 `ended=false`（被淘汰）就會 `meta.award_chest()`；線上**唔可以**咁做。線上提早淘汰只顯示「你已出局，等待其他玩家完成」；獎勵一律等 `settled` 後由 `S_REWARD`／`GET /v1/matches/{id}/result` 攞。玩家可以留喺度睇完（或離開，獎勵照派，只要場完成）。
- **中途離開：** 座位轉 AI，玩家可以重連；如果最終場完成，照派獎（除非產品決定「早退冇獎」——見開放決策）。如果全場 voided，冇獎。
- **Reward 內容（v1）：** 每場 1 箱（`GameData.CHESTS_PER_MATCH`），經後端 transaction 加落 `profiles.inventory.chests`；`S_REWARD` 只講「+1 箱」，實際開箱由玩家自己之後叫 `POST /v1/inventory/chests/open`。可以喺結果畫面直接開（call 後端 open API），但抽卡結果一定由後端回。
- **每日上限／反刷：** 見 7.7。
- **結算失敗：** server 重試；如果 server 死咗，node agent／backend job 可以由 `ending` 狀態接手（result 已存喺 object storage 或者由 replay 重算）。最壞情況：場 voided（冇獎），但**唔可以**派兩次。
- **Replay 儲存：** 壓縮 JSONL：`{match_id, sim_version, rules_hash, seed, seats config, actions:[{sim_tick, seat, seq, source, kind, args, ok}], controller_changes:[...], final_state_hash, ended_reason}`。重播 = 用同一 server image 起 `Simulation`、按紀錄 apply action、每 N tick 比 state hash。Replay 唔可以直接俾玩家下載（含 seed 同隱藏資訊，只供審計）。

### 5.9 頻寬、延遲同效能預算

| 項目 | 目標 | 備註 |
| --- | --- | --- |
| Tick rate | 30Hz 邏輯 | 現有 `FIXED_DT = 1/30` |
| Snapshot | 10Hz（每 3 ticks） | MVP full snapshot；M2／M4 可改 delta／只送變化 |
| Snapshot 大小 | MVP：~5–15 KB／個 viewer（睇場上怪物數） | 150 隻可見怪 × ~40B = 6KB；塔 ~50 × 24B = 1.2KB；加玩家／header；**實測為準** |
| 頻寬（下載） | MVP：~0.5–1.2 Mbps；目標（delta 後）：<200 kbps | 10Hz × 10KB = 100KB/s ≈ 800kbps；broadband 冇問題，但 15 分鐘 4 人約 50–80MB，要實測同優化 |
| 頻寬（上傳） | <20 kbps | 只有 action（1–8Hz 點擊）＋ping；HELLO 後幾乎冇 |
| Events | 每 tick 有就送（reliable），一般 <10Hz | 戰鬥密集時 shot／kill 多；batch＋二進位＋可合併同類 FX |
| 輸入延遲 | 自己 action → 生效 ≤ 1–2 ticks（33–66ms）＋RTT/2 | Server 收到即下個 tick 套用；冇 client 預測 |
| 顯示延遲 | 100–150ms interpolation buffer | 用 2 個 snapshot 之間插值，遮 jitter；`state.t` 用 render time |
| 時鐘 | 用 ping 估 offset；UI timer 用 server_t | `state.t` 係 float 秒 |
| 每場 CPU | 30Hz `Simulation` + 3 AI（每 2 秒）＋過濾／序列化 | 以 GDScript headless 量；估計單核可跑多場（M0／M4 benchmark 定實數） |
| 記憶體 | 每 worker < 100MB（冇貼圖／音效） | dedi build 精簡 |

**Snapshot 內容（概念）：**

```
S_SNAPSHOT {
  sim_tick:u32, t:f32, income_tick:u32（對應 state.tick）, next_income_at:f32,
  next_base_wave_at:f32, status:u8, time_left:f32,
  players: [
    {seat:u8, hp:f32, alive:bool, rank:u8,
     // 只係自己先有：
     gold:f32?, income:f32?, monster_levels:{...}?}
  ],
  towers: [{id:u32, seat:u8, type:u8, col:u8, row:u8, level:u8, hp:f32?, ...}],
  monsters: [ /* 只包含 viewer 可見 */ {id:u32, seat:u8, type:u8, lane:u8, x:f32, y:f32, hp:f32, max_hp:f32, armor:f32?, state:u8, marked:bool, ...} ],
  incoming_count?:u8   // 只有自己（如果你想顯示）
}
```

- 客戶端 `apply_snapshot` 直接覆蓋 `state` 入面對應 arrays（towers／monsters／players）；`battle_view` 嘅 `can_place`、`tower_range`、`aim_target` 等係純函數，照用。
- Snapshot 之間插值：`monster.x/y`、`hp`、塔 HP；tower 新增／移除唔插值。
- 唔好將 snapshot 當成「完整遊戲狀態」嚟做任何運算；client 唔會用 snapshot 再 `step()`。

## 6. 反作弊／防改數據

### 6.1 威脅模型

| # | 威脅 | 攻擊者點做 | 影響 | 主要防禦 | 偵測／處理 |
| --- | --- | --- | --- | --- | --- |
| T1 | 改本地存檔／記憶體改金幣、卡、星、箱 | 改 `profile.json`、Cheat Engine、改 client 記憶體 | 線上經濟被污染、卡池失衡 | 線上 profile 只存後端；client 改只影響自己畫面；每場結束由後端結算 | 後端 ledger 對賬；client 上報版本／hash 只作 telemetry |
| T2 | 改對局數值（HP、金幣、CD、速度、傷害） | 改 client 記憶體／腳本 | 不公平勝利 | Server 跑唯一 `Simulation`；client 只畫 snapshot；鏡像數值唔影響結果 | Server 唔接收任何數值；client 數值只影響自己顯示 |
| T3 | 加速／時間操控（speedhack） | 改 client 時間／OS 計時 | 多行動、偷步 | Server 以自己 wall clock 行 30Hz；action 到達時間以 server 為準；提前 action 只會喺到達 tick 生效 | Server 度量 action cadence；過密即 rate limit |
| T4 | 重放／重複／偽造 action | 重送舊 packet、改 seq、複製別人 action | 重複建造／召喚、搶別人操作 | 每連線綁 seat；`seq` 單調＋server dedupe；action 冇 player id；join token 簽名＋TTL；舊連線被取代 | 重複 seq 記數；多次重放請求 → 短期 suspend |
| T5 | 非法 action | 冇錢召喚、用非 deck 卡、起喺路／重疊、越界、場外操作、未知種類 | 破壞規則 | Server 入口 schema 驗證 → rate limit → `sim.apply_action` 規則驗證；全部用 `GameData` 表 | 回 `S_ACTION_RESULT{ok:false}`；連續大量非法 → 記分／kick |
| T6 | 資訊外掛（wallhack）睇隱形怪、對手金幣／收入、seed | 讀 client 記憶體／封包、改 UI | 取得不應有嘅情報 | Per-viewer 過濾喺 server 做；隱形怪根本唔入 snapshot／event；private 欄位唔送；seed／rng 唔送 | 定期 audit 過濾（自動 test）；bug bounty 式內部檢查 |
| T7 | 封包竄改／冒充／中間人 | 改 UDP packet、假裝其他玩家連線 | 冒名操作、偷 token | M3 SDR 認證＋加密；M1 只喺封測用；join token 綁 match+seat；一 seat 一連線 | 簽名／token 驗證失敗即拒；異常連線記錄 |
| T8 | IP 泄露／DDoS | 睇封包攞 server／玩家 IP、UDP flood | 打殘對局／伺服器 | 星型拓撲（玩家唔直連）；M3 SDR 隱藏 IP＋relay 吸收攻擊；VPS 供應商 DDoS 防護 | Node agent 監控；受攻擊可切 relay／換 endpoint |
| T9 | 假結果／重複領獎 | 自己送「我贏咗」、重 call settle API | 盜取寶箱 | 結果只由 game server→backend internal API；讀寫分離；`match_rewards` PK `(match_id, account_id)`；idempotent | 重複 finish 回傳原結果；對賬 ledger |
| T10 | 物品 dup／race | 同時開兩個箱、同時升星／解鎖、重複 request | 多咗箱／卡 | DB transaction + row lock（`FOR UPDATE`）＋version 樂觀鎖＋ledger＋idempotency key | 對賬；異常 response 記錄 |
| T11 | 抽卡 RNG 操控 | 改 seed／時間、預測、重抽 | 揀好抽 | 後端 CSPRNG（`secrets`），唔用 `Mulberry32`；唔用時間做 seed；抽出嚟嘅嘢即時入 ledger | 統計監控；ledger 可審計 |
| T12 | 刷分／協同／多開／AFK 掛機 | 朋友互送、開細號、入場 AFK 靠 AI | 經濟膨脹 | 每場獎勵固定 1 箱（同名次無關）；每日上限；Steam 帳號成本；rating 只用 quick 場；AFK 佔用 server 有限 | 每日統計異常（場數、時長、 disconnect 模式）；人工覆核 |
| T13 | 自動化腳本（bot） | 讀畫面／模擬點擊自動玩 | 刷箱、影響真人體驗 | 行為特徵（操作速度、點擊間隔、反應時間）＋rate limit；唔好單靠 CAPTCHA | Anomaly score → 人工覆核 → suspend／Game Ban |
| T14 | 逆向 client／解包偷 key | 反編譯 PCK、搵 secret | 如果 client 有 key 就大件事 | Client **唔放任何 secret**；publisher key／DB 密碼／簽名私鑰全在後端；PCK 加密／代碼簽名只係減速帶 | 泄露 key 可即時 rotate；client 改版無效 |
| T15 | 後端 API 濫用 | 未授權呼叫、越權（改別人 account）、枚舉 match id | 改人資料／偷獎 | 每個 endpoint 用 session token 驗身＋ownership check；唔接受 client 傳 account_id；rate limit；idempotency | WAF／metrics；異常 401／403 告警 |
| T16 | Game server 被攻陷／內部人 | RCE、偷 server 檔、內部人員 | 改結果、偷 seed／replay | Server 最小權限：冇 DB 密碼，只有 scoped server token＋pubkey；container 隔離、唯讀 rootfs、只出站去 backend；replay 存 object storage | 驗 replay／hash；audit log；rotate token |
| T17 | 帳號被盜／共享 | 用朋友帳號、賣帳號 | 輕微經濟影響 | Steam 2FA／Steam Guard 係玩家自己責任；Family Sharing ownersteamid 記錄；封禁跟 owner | Game Ban 影響 owner；新 device 提示 |
| T18 | 版本／rules 唔一致 | 舊版 client 連新 server、改 rules 檔 | 經濟漏洞、desync | 後端同 server 比對 `rules_hash` 同 `sim_version`；client HELLO 帶 `rules_hash`，唔夾就拒 | 更新強制；舊 server drain |
| T19 | 聊天／言論濫用 | 辱罵、廣告 | 社群投訴 | v1 冇遊戲內文字聊天（用 Steam 好友／語音）；persona 名由 Steam 管 | Steam 檢舉；自家 suspend |

### 6.2 核心原則

1. **Server authority：** 所有影響結果嘅決定（seed、隨機、時間、傷害、金幣、勝負、物品）只可以由 server／後端做。Client 只送「我想做乜」。
2. **Need to know：** 只送玩家有權見嘅資料；唔好「送咗先喺 UI 收埋」。隱藏資訊嘅防禦要喺 server 過濾嗰一刻做。
3. **Validate everything：** 每個輸入都要當係攻擊者砌嘅：schema、範圍、ownership、遊戲規則、rate。Validation 分層：transport → framing → schema → rate → match state → sim 規則。
4. **Least privilege：** Client 冇 secret；game server 冇 DB key；backend 先有 Steam publisher key。每層只可以 call 下一層必要嘅 API。
5. **Audit by default：** 每場有 action log＋replay＋state hash；每次物品改動有 ledger；每次結算 idempotent。有事可以查，唔係靠信。
6. **Defense in depth：** SDR／傳輸加密、client 硬化、rate limit、anomaly detection、人工覆核、Steam Game Ban 係唔同層；唔好只靠其中一樣。
7. **Fail closed，但唔好誤傷：** Token／rules／簽名唔對 → 拒連；rate limit → 丟 action／短暫冷卻，唔好即刻永久封；封禁要人工／有證據。

### 6.3 Action 驗證管線

```
封包到達
  → 長度檢查（≤ 上限）
  → 解密／認證（M3 SDR；M1 冇）
  → frame type 白名單
  → 連線已 HELLO？match 係 RUNNING／WAIT_READY？
  → 解碼 + 嚴格型別／範圍（schema table）
  → per-seat token bucket（總量 + 各 kind）
  → seq 單調檢查（≤ last_seq → 忽略／回 duplicate）
  → seat controller 係 human？（AI 接管期間 action 拒絕，或者接受？建議：AI 接管期間暫停收該 seat action，等重連）
  → sim.apply_action(seat_player_id, clean_action)
      → 遊戲規則（金幣、deck、位置、CD、擁有權、上限）
  → 寫 action log（成功／失敗分開）＋ telemetry
  → 回 S_ACTION_RESULT
```

| Kind | 結構驗證（server 入口） | 遊戲規則（`Simulation` 再做一次） |
| --- | --- | --- |
| `build` | `tower_type:u8` 喺 tower 表；`col:u8 0..25`；`row:u8 0..9` | 喺玩家 deck、地圖可建、格仔空、夠金幣、對局進行中 |
| `upgrade` | `tower_id:u32 > 0` | 塔存在、屬於自己 seat、等級 < max、夠金幣 |
| `sell` | `tower_id:u32 > 0` | 塔存在、屬於自己、唔係 sellLocked、可賣 |
| `summon` | `monster_type:u8` 喺 monster 表；`target_lane`（如有）合法 | 喺玩家 deck、召喚 CD 完、目標 lane 有效、夠金幣／資源、對局進行中 |
| `upgradeMonster` | `monster_type:u8` 喺 monster 表 | 已解鎖該怪、未到 max level、夠金幣 |

**Rate limit 建議（每 seat）：**
- 總 action：可持續 10 次／秒，burst 30（token bucket，每秒補 10）。
- `build`／`upgrade`／`sell` 合共：可持續 8／秒，burst 20。
- `summon`：可持續 4／秒，burst 10。
- `upgradeMonster`：可持續 4／秒，burst 10。
- 超過 → 丟棄該 action，回 `S_ACTION_RESULT{ok:false, reason:"rate_limited"}`，記數；每 10 秒被限 > N 次或者連續 60 秒大量非法 → 暫時冷卻／斷線（唔自動 ban）。
- 正常人玩呢隻 game 點擊速度遠低於呢個數；rate limit 主要係防腳本／重放風暴，唔好設得緊到誤傷快速操作玩家。

**為何 sim 要再做一次規則驗證：** 入口 schema 只保證「形狀啱」；遊戲規則（夠唔夠錢、位置可唔可以起、deck 有冇）由 `Simulation.apply_action` 統一判斷，避免兩套規則唔一致。Server 入口唔好自己重寫一份「金幣夠唔夠」邏輯，直接用 sim 嘅結果，但記得 sim 嘅 `reason` 唔好直接當英文錯誤碼傳（用 `GameData.action_message`）。

### 6.4 資訊隱藏實作同測試

**Server 端：**
- `Simulation.snapshot_for(viewer_id)`：新 method，內部用 `is_visible_to(m, viewer_id)` 決定 `monsters`；`players` 只填 viewer 私有欄位；唔包 `rng`、`seed`、`incoming`、`_spawn_gate`。
- `Simulation.events_for(viewer_id)`／server filter：用 event 嘅 `refs`（`monster_id`／`tower_id`）＋ `owner` pen；按 5.6 表決定送唔送；唔肯定就唔送。
- `S_HELLO_OK` roster：只送 `seat`、顯示名、`is_ai`、`connected`；唔送 AI 難度、account_id、SteamID。
- 對手 deck／star：只在後端；對局中唔會再經任何 API 攞到（`GET /v1/matches/{id}` 只返回自己嘅 seat 資訊同 roster）。
- Debug／admin 工具唔可以連去玩家 server；server log 唔好將完整 snapshot 寫落 public log。

**必須有嘅自動測試（見 8.6）：**
1. 對每個 viewer seat，行完整場（bot 操作），每個 snapshot assert：每隻 monster 都 `is_visible_to(m, viewer)`；所有隱形且不可見嘅對手怪都唔存在；自己嘅隱形怪存在。
2. 對每個 viewer，所有 `S_EVENTS` 入面引用嘅 monster 都係可見（或者 event 已經去咗座標只留摘要）；`income`／`incomeFast`／`monsterUpgraded` 只去 owner。
3. Snapshot JSON／binary serialize 之後 grep：唔可以有 `seed`、`rng`、`gold`（其他人）、`monster_levels`（其他人）、`deck`（其他人）、`difficulty`。
4. 玩家 A 嘗試用 B 嘅 join token → 綁 B seat（token 本身就係 B 嘅）→ 只能控制 B；A 嘅 session 攞唔到 B 嘅 token（後端 ownership test）。
5. 重連 snapshot 同斷線前規則一致（唔會因為重連泄露多咗）。

### 6.5 Client 硬化（雖然唔係主要防線）

- **Client 唔放秘密：** 冇 publisher key、冇 DB 連線字串、冇 Ed25519 私鑰、冇 GSLT；Steam AppID 本身係公開嘅。
- **PCK 加密／代碼簽名：** Godot 支援 PCK encryption；可以開，但只係「唔好俾人隨手改」，唔係安全邊界（key 喺 executable 入面，有心人遲早搵到）。開啟與否視乎效能同 Steam 上架流程，唔阻礙 M1。
- **反 debug／反注入／核心驅動 anti-cheat：** v1 唔做。成本高、Steam Deck／Linux 相容性問題、誤判風險，而且 server authority 已經令改 client 冇乜著數。日後如果 ranked 有獎品再評估。
- **只上報事實：** client 可以將自己版本、載入時間、異常 event（例如 snapshot 解析失敗）上報；唔好上報「我懷疑自己作弊」之類無意義嘅嘢，亦唔好俾 telemetry 影響 reward。
- **不要將 session token 寫落 `user://` 明文**；如果要用 OS keyring，要處理 Linux／Steam Deck 相容。
- **不要在 client log 印 ticket／token／join token。**

### 6.6 經濟濫用防禦

- **固定獎勵：** 每場完成 = 1 箱，同你第幾名無關 → 「故意輸／互送」冇額外著數（除咗快啲完場？15 分鐘限時，快極有限）。
- **唯一結算：** `match_rewards(match_id, account_id)` PK + `matches.status` 狀態機；重複 finish 唔會再派。
- **每日上限：** config `REWARD_DAILY_CHEST_CAP`（建議 10–12 個／日，視乎你想玩家玩幾多場）；`reward_daily(account_id, date)` 用 ledger 計；超過就唔派箱（場照計 rating？v1 可以 rating 都唔計或者照計，見開放決策）。
- **有效場定義：** match `settled`＋該 seat 由開局到結束都係 human 座位（唔係 AI 補位）；AI 補位嘅 human 玩家照有獎（否則單人／冷門時段玩唔到）；自訂房 v1 照有獎但受每日上限限制。
- **早退／AFK：** 座位轉 AI 後場照打；結算時如果 account 當時唔在線（斷線超過 grace），可以照派（因為佢可能係 crash）或者唔派（防掛機）——建議：**最後 60 秒內有連線紀錄就派**；否則只記結果唔派箱，並喺結果頁講明。呢個 policy 要同產品夾（見 11）。
- **Ranked／rating（如果加）：** 只計 quick match；AI 補位場嘅 rating 變化要打折（例如 K 值 ×0.5）；custom 房唔計 rating。唔好將 rating 同寶箱獎勵掛鈎住。
- **多開／farm：** 每個 Steam 帳號一個 account；Steam 要付費購買遊戲，成本高；可選加「同 IP hash 多個帳號同時排隊」flag 俾人工睇，但唔好自動封（共享 IP 可能係網吧）。
- **客服補償：** 唔好直接改 JSON；用 admin endpoint 寫 ledger（帶原因、操作者、idempotency key）。

### 6.7 偵測、審計同執法

**偵測（telemetry／metrics）：**
- Per-account：每場 rejected action 數、rate_limited 數、平均 action 間隔（極度規律＝bot 可疑）、 disconnect 次數、排隊失敗、每日箱數、每日場數。
- 系統：auth 失敗率、token 驗證失敗、未知封包 type、oversize packet、server 錯誤、結算延遲、voided 場比例。
- 規則：例如「連續 3 場 rejected > 20」「action 間隔標準差 < 5ms」「每場都喺同一秒數斷線」→ 自動 flag（唔自動封）。
- 記錄：structured log（request_id、account_id、match_id；唔好 log token／ticket）。

**審計：**
- 每晚 job：抽樣 N 場 replay 重播，計 state hash 同 server 當日提交嘅 `final_state_hash` 比對；唔同就告警（可能 server 版本漂移或者有人改 replay）。
- 被 flag 嘅帳號：攞 replay＋action log＋telemetry 做 evidence pack，人工睇。
- 結算對賬：每日 `sum(ledger delta)` vs `profiles` 快照；`match_rewards` 數 vs `matches` settled 數；唔對即查。
- 定期 metrics review（每週）：新註冊、留存、每日箱、異常模式。

**執法階梯：**
1. 自動：丟 action、rate limit 冷卻、斷線（協議濫用）。
2. 短期 suspend（自動 flag + 人工確認）：1–7 日唔可以 online。
3. 長期／永久 online ban（自家 DB）：賬號唔可以登入 online／排隊；可以玩離線。
4. Steam Game Ban：只限 competitive cheating（例如改 client 數值影響結果、自動化嚴重影響對手）；要有 replay／證據、人工覆核；留意公開性同申訴。
5. 如果涉及盜用信用卡（日後 MTX）：Steam 流程＋停止 account。

**申訴：** 提供 email／Steam 討論區；自家 ban 可查期限同原因（唔好泄露偵測細節，避免教人繞過）；Game Ban 申訴跟 Steam 流程。

### 6.8 呢套設計擋唔到乜（誠實聲明）

- **純人手外掛（玩家自己用巨集滑鼠、自己睇畫面決定）**：如果只係快少少，rate limit 內嘅輔助工具擋唔到；行為偵測只能減低。
- **買通對手／送分**：FFA 冇固定隊友，送分成本高；rating 如果重要先再處理。
- **Client 被完全控制**：如果攻擊者改咗 client 顯示，佢可以睇到嘅只係自己嗰份 filtered state（同正常 client 一樣）；佢改唔到 server 結果。佢可以自動化輸入（見上）。
- **Server 側漏洞**：如果我哋自己 `Simulation` 有 bug（例如負數金幣、重複 id），攻擊者可以用合法 packet 觸發 → 要靠 fuzz test、replay 審計、action 驗證、code review。
- **DDoS**：M1 要靠 VPS 防護；M3 SDR 後大幅減少暴露面，但 backend HTTPS 仍然要 CDN／WAF。
- **實體／帳號安全**：玩家自己帳號被盜、Steam Guard 冇開，唔係我哋控制範圍。

---

## 7. 物品、經濟、存檔

### 7.1 原則

- **線上進度唯一來源 = 後端 PostgreSQL。** Client 本地 `GameMeta`（`user://profile.json`）只係離線模式用；線上模式唔讀、唔寫、唔匯入本地進度。
- **所有改動經 transaction + ledger。** 任何一個物品數量變化都有一條 ledger；出錯可以重播／對賬。
- **Client 只提出請求，後端驗證＋執行＋回傳新狀態。** Client 唔會自己計抽卡／升星／解鎖結果。
- **經濟規則同現有 `GameMeta` 對齊。** 官網／現有玩家預期唔變：每場 1 箱、每箱 3 抽、重複變碎片、5★ 多出嘅變萬用碎片、原始碎片優先扣。規則實作喺後端（Python），用 test 對拍 GDScript `GameMeta`。

### 7.2 物品模型（沿用現有 v3 結構）

```json
{
  "version": 3,
  "cards": {
    "tower_arrow": {"unlocked": true, "stars": 3, "shards": 12},
    "monster_goblin": {"unlocked": true, "stars": 1, "shards": 0}
  },
  "chests": 2,
  "universal_shards": {"wood": 0, "bronze": 4, "silver": 0, "gold": 0, "diamond": 1}
}
```

- 32 張卡（`GameData.ALL_CARD_IDS`）：12 塔 + 20 怪，分 5 tier（wood／bronze／silver／gold／diamond）。
- 每張卡：`unlocked`、`stars`（0–5）、`shards`（解鎖／升星用嘅專屬碎片）。
- `chests`：未開寶箱數。
- `universal_shards`：按 tier 嘅萬用碎片（5★ 後抽到重複卡轉換而成；或者按現有規則）。
- `STARTER_CARD_IDS`：新 account 初始解鎖嘅卡（同 `GameMeta.create_initial_inventory` 一致）。
- 牌組：`deck = {tower_cards:[6], monster_cards:[6]}`（`DECK_SIZE = 6`）；預設 `presets` 結構沿用 `GameMeta.normalize_presets`。
- 驗證規則：deck 入面每張卡必須 `unlocked`；唔可以有重複；長度啱；預設只可以引用自己擁有嘅卡。後端喺開局 freeze 一份 loadout 入 `match_seats.loadout`，對局中改 deck 唔影響呢場。

### 7.3 REST API（玩家用）

全部 `/v1`，HTTPS，`Authorization: Bearer <session_token>`；JSON；除 `auth/steam` 外全部要登入＋檢查 account status。錯誤格式統一 `{error:{code, message, retryable}}`。

| Method | Path | 用途 | 備註 |
| --- | --- | --- | --- |
| POST | `/v1/auth/steam` | Steam ticket 換 session | body `{ticket, client_version, platform}`；rate limit per IP |
| POST | `/v1/auth/logout` | Revoke session | |
| GET | `/v1/me` | 帳號＋profile＋loadouts＋active match＋ban 狀態 | 開 app 同步用 |
| GET | `/v1/regions` | 可用 region／ping endpoint | 公開 |
| POST | `/v1/queue/join` | 入快速隊列 | body `{mode:"quick", region}`；重複呼叫回現有 entry |
| GET | `/v1/queue/status` | 隊列狀態／match_found | poll 或 long-poll；回 endpoint／join_token／seat／roster |
| POST | `/v1/queue/leave` | 離開隊列 | |
| POST | `/v1/matches/custom` | 開自訂房 | body `{lobby_id?, steam_ids:[...], ai_fill, ai_difficulty?}`；最多 4 人 |
| GET | `/v1/matches/invites` | 我收到嘅 invite | 自訂房用 |
| POST | `/v1/matches/{match_id}/accept` | 接受 invite → 攞 join token | 驗證 SteamID 喺 allowlist |
| GET | `/v1/me/active-match` | 有冇進行中場（重連用） | 回 match_id＋新 join_token＋endpoint |
| GET | `/v1/matches/{match_id}/result` | 結果＋獎勵（結算後） | 只可以睇自己有份嘅場 |
| POST | `/v1/inventory/chests/open` | 開 1 個箱（回 3 抽結果＋新 profile） | 要 `Idempotency-Key` header（optional 但建議）；transaction＋CSPRNG |
| POST | `/v1/inventory/cards/{card_id}/unlock` | 用碎片解鎖卡 | body `{payment:"auto"}` 或指定碎片來源（用返 `split_payment` 規則） |
| POST | `/v1/inventory/cards/{card_id}/star-up` | 升星 | 5★ 滿咗再升 → 多出碎片轉萬用（同現有規則） |
| PUT | `/v1/loadouts/deck` | 設 deck | body `{tower_cards, monster_cards}`；server 驗證擁有權 |
| PUT | `/v1/loadouts/presets` | 儲存預設 | 最多 N 個（同 `GameMeta` 一致） |
| POST | `/v1/loadouts/preset/{id}/apply` | 套用預設到 deck | |
| GET | `/v1/inventory/ledger?cursor=...` | 自己嘅物品變動紀錄（可選） | 客服／透明度；分頁 |
| POST | `/v1/me/delete` | 要求刪帳號（可選，法規） | 軟刪＋grace period |

**唔好做嘅 API：** 任何「直接設定金幣／卡／星／箱」嘅玩家 endpoint；任何接受 `account_id` 參數而唔核對 session 嘅 endpoint；任何由 client 傳「抽卡結果」嘅 endpoint。

**Idempotency：** 所有會改經濟嘅 POST 接受 `Idempotency-Key`（client 每次操作 generate UUID；重試用同一個 key）。後端存 `idempotency_keys(account_id, key) → response`；重複請求直接回之前 response（唔好再做一次）。如果 client 冇帶 key，就用 request body hash + 短窗口去重，但最好強制。

**Rate limit：**
- Open chest：每個 account 例如 5 秒 1 次（防連點／重放）；同時只可以有一個 open in-flight（DB row lock 已經 serialize）。
- Unlock／star-up：例如 10 次／10 秒。
- Deck／presets：5 次／10 秒。
- Auth：每 IP 10 次／分鐘；失敗多就冷卻。

### 7.4 資料模型（PostgreSQL）

完整 DDL 見附錄 D。核心表：

| 表 | 用途 | 關鍵約束 |
| --- | --- | --- |
| `accounts` | Steam 帳號 ↔ account | `steam_id` UNIQUE；`status`（active／suspended／banned）；`owner_steam_id` |
| `sessions` | Session token hash | `token_hash` UNIQUE；`expires_at`；`revoked_at`；只存 hash |
| `profiles` | 線上 inventory JSONB | PK `account_id`；`version` 樂觀鎖；`updated_at` |
| `loadouts` | deck＋presets | PK `account_id`；`version` |
| `inventory_ledger` | 所有物品變動 | `idempotency_key` UNIQUE nullable；`op`、`delta`、`state_after`、`ref` |
| `matches` | 對局 | `status`；`seed`（**唔可以 log／唔可以出 API**）；`sim_version`；`rules_hash`；`result`；`replay_uri` |
| `match_seats` | 座位 ↔ account／AI | PK `(match_id, seat)`；`UNIQUE(match_id, account_id)`；`loadout`（frozen） |
| `match_rewards` | 每場每 account 派過乜 | PK `(match_id, account_id)` |
| `idempotency_keys` | API 重試 | PK `(account_id, key)`；`response` JSONB；TTL cleanup |
| `player_ratings` | hidden rating | PK `(account_id, mode)` |
| `bans` | 自家 ban 紀錄 | `account_id`、`scope`、`expires_at`、`reason`、`evidence_ref` |
| `daily_reward_counters` | 每日箱數（可選；或者由 ledger 計） | PK `(account_id, day)`；`chests` |
| `audit_log` | Admin 操作 | 邊個 admin 做咗乜、幾時 |

**Seed 保密：** `matches.seed` 係對局 RNG seed，唔好放入任何 client API response、log、error message；admin 工具先可以睇。Replay 存 object storage，入面有 seed，唔好 public bucket。

### 7.5 Transaction 範例

#### 開箱（`POST /v1/inventory/chests/open`）

```
BEGIN;
  SELECT inventory, version FROM profiles WHERE account_id = $1 FOR UPDATE;
  -- idempotency：INSERT INTO idempotency_keys(account_id, key, endpoint) VALUES (...) ON CONFLICT DO NOTHING;
  --   如果 conflict：SELECT response 返出去（唔好再開）
  -- 檢查 inventory.chests >= 1，否則 409 no_chest
  -- roll 3 次（CSPRNG；規則見 7.6）→ 用後端 rules 計新 inventory（扣 1 箱、加卡／碎片／萬用）
  -- 驗證 normalize_inventory(new) 唔變（sanity）
  UPDATE profiles SET inventory = $new, version = version + 1, updated_at = now()
    WHERE account_id = $1 AND version = $v;   -- 0 rows → rollback（樂觀鎖衝突）
  INSERT INTO inventory_ledger(account_id, op, delta, state_after, ref, idempotency_key)
    VALUES ($1, 'open_chest', $delta, $new, NULL, $key);
  UPDATE idempotency_keys SET response = $response WHERE account_id = $1 AND key = $key;
COMMIT;
```

- 回傳：`{reveals:[{card_id, kind:"shard"|"universal"|..., amount, tier, stars, after, after_universal}, ...], profile:{inventory, version}}`。
- 併發兩個 open：row lock serialize；第二個見到箱數已扣；如果 client 重試同一個 key → idempotency 回同一個結果。
- 萬一 `chests < 1`：409；唔好偷偷生成箱。

#### 解鎖／升星

- 同一個 pattern：`FOR UPDATE` → 檢查 `can_unlock`／`can_star_up`（後端 rules，對應 `GameMeta`）→ `split_payment`（先扣原碎片，唔夠先扣萬用）→ 更新 → ledger → commit。
- 重複點擊：第二個 request 見到已解鎖／已升星 → 409 `already_unlocked`／`max_stars`；idempotency 下重試回原 response。
- 5★ 後再升：按現有規則將多出碎片轉萬用（`star_up` 入面嘅邏輯）；後端要對拍測試。

#### 結算（`POST /internal/matches/{id}/finish`）

```
BEGIN;
  SELECT * FROM matches WHERE match_id = $1 FOR UPDATE;
  -- 驗 status IN ('starting','running','ending')；如果已 'settled' → 直接回之前結果（idempotent）
  -- 驗 server_token（HMAC／簽名，綁 match_id + server_id）
  -- 驗 result：seat／rank permutation；winner 同 ended_reason 一致
  UPDATE matches SET status='settled', ended_at=..., result=$result, replay_uri=..., action_log_sha256=...
    WHERE match_id=$1;
  -- 為每個有效 human account（按 account_id 升序 lock，避免 deadlock）：
  --   INSERT INTO match_rewards(match_id, account_id, reward) VALUES (...) ON CONFLICT DO NOTHING RETURNING account_id;
  --   如果 inserted（即第一次）：SELECT profiles ... FOR UPDATE; chests += 1; version+1;
  --     INSERT ledger(op='match_reward', ref=match_id);
  --     UPDATE daily_reward_counters ...
  UPDATE match_seats SET rank=... WHERE match_id=$1;
  UPDATE matches SET status='settled' ...
COMMIT;
```

- **Lock 次序：** 先 lock `matches` row，再按 `account_id` 升序 lock `profiles`（多個 account 時避免死鎖）。
- 如果後端 transaction rollback：server 收到 5xx → retry（同一 server_token，idempotent）。如果 server 死咗：node agent 知道 worker exit，通知後端 mark `voided`（或者由 job 用已上傳 replay 重算—v1 建議直接 voided，簡單）。
- `match_rewards` 嘅 `reward` JSON 記錄：`{chests:1, cap_applied:false, policy:"v1"}`，方便日後加其他獎勵。

### 7.6 寶箱隨機（CSPRNG）同公平性

- **來源：** Python `secrets`（OS CSPRNG）；**唔好**用 `random`（Mersenne Twister 可預測）、**唔好**用時間做 seed、**唔好**用 `Mulberry32`（模擬用，client 都知 algorithm）。
- **抽法：** 同現有 `GameMeta.open_chest`／`pick_weighted` 等價嘅 integer weighted selection：
  - 池：`ALL_CARD_IDS`（32 張）；權重：塔固定 `CHEST_TOWER_WEIGHT = 25`；怪按 tier：wood 45、bronze 27、silver 16、gold 9、diamond 3（以 `game_data.gd` 為準；匯出 rules JSON 時一齊匯出）。
  - 每抽一次用 `secrets.randbelow(total_weight)` 揀 offset；重複卡 → 專屬碎片（數量按 `GameData` 規則）；5★ 卡重複 → 同 tier 萬用碎片。
  - 同一箱 3 抽係咪可以重複同一張卡？以現有 `open_chest` 行為為準；後端實作要同 GDScript 對拍測試（例如固定 rng sequence 餵入兩邊比較）。
- **審計：** 每箱結果入 ledger；記錄 `roll_id`／`server_time`／`weights_version`（唔好記 CSPRNG 原始 bytes）；出問題可以重播「邊個箱、邊次改動」。
- **唔好做「保底」而唔講：** 如果日後加 pity／保底，要明文寫喺遊戲／機率說明（Steam／各地法規可能要求公示機率）；規則要版本化，舊箱用舊權重。
- **機率公示：** 付費箱（如果日後有）好多地區要求公示機率；v1 箱係免費遊玩取得，但都建議喺遊戲內寫清楚權重。

### 7.7 每日上限同防刷

| 規則 | 建議值（可 config） | 說明 |
| --- | --- | --- |
| `REWARD_DAILY_CHEST_CAP` | 10 個／日（每 account；按 UTC 或本地日？建議 UTC 日，簡單） | 超過上限：場照完、rating 照計（如果係 quick）、但唔派箱；結果頁講明 |
| 有效場 | `settled`，該 seat 係 human，中途 AI 接管都可以 | AI 補位場照計 |
| 早退 | 最後 60 秒有連線 → 派；否則唔派 | 防掛機；crash 都有 60 秒 buffer（重連即刻恢復） |
| Minimum duration | 場自然結束或全滅（唔設 minimum，因為全滅可以好快，但快極都要人打） | 如果發現「極速自殺 farm」可以加：少於 N 分鐘唔派 |
| 自訂房 | v1 同 quick 同一 policy＋cap | 日後可以改為 custom 唔派 |
| Rating | 只用 quick；AI 補位打折；custom 唔計 | 如果 rating 同獎勵掛鈎要小心 |
| 多開偵測 | 只標記，唔自動封 | |

### 7.8 離線模式 vs 線上模式

| 項目 | 離線模式（保留） | 線上模式 |
| --- | --- | --- |
| 進度存邊 | `user://profile.json`（`GameMeta` v3） | 後端 PostgreSQL |
| 寶箱 | 本地 `award_chest`／`open_chest` | 後端結算／open API |
| 對手 | 本地 AI（`GameAI`） | Server `Simulation`＋真人／AI |
| 可唔可以改檔 | 可以（單機玩家自己負責） | 改 client 檔冇效 |
| Steam Cloud | 可選備份本地 profile（標明係離線） | 唔同步進度；只同步設定 |
| 匯入 | 唔可以匯入線上 | 唔可以由離線匯入 |

- UI：主選單清楚分「單機（離線）」同「線上對戰」；第一次入線上要登入 Steam＋建線上 profile；兩者進度唔互通，要喺 UI 講明，免得玩家以為單機解鎖會帶去線上。
- 如果玩家想「單機練習」，可以照用離線模式；線上練習場（vs AI）可以經 quick match 1 人 + 3 AI（受每日上限），或者另設「無獎練習」模式（見開放決策）。
- 日後如果要「離線進度一次性上傳」，要設計成只可以上傳一次、有審計、限新帳號——v1 唔做，避免被改檔。

### 7.9 私隱、資料保留

- 收集：SteamID、persona（顯示）、region、IP（只存 hash＋salt，salted，短期）、對局紀錄、物品 ledger、telemetry。
- 唔收集：email／密碼（用 Steam）、Steam ticket（驗完即丟，唔 log）、付款資料（如果日後 MTX 由 Steam 處理）。
- 保留：replays／action log 90 日（或者更短）；ledger 無限期（經濟對賬）；server log 30 日；IP hash 30 日；auth session 過期即清。
- 刪帳號：軟刪帳號＋匿名化 SteamID／persona；保留 ledger 匿名紀錄（或按法規刪）；寫入 privacy policy 同 Steam 商店頁。
- 存取控制：DB 只內網；admin 工具要 2FA／VPN；所有 admin 操作入 `audit_log`。

## 8. 後端同部署實作

### 8.1 技術選型

| 層 | 選擇 | 理由 |
| --- | --- | --- |
| 語言 | Python 3.12 | 開發快、async、生態齊；現有 repo 已經有 Python tools；經濟規則用 Python 寫 test 容易 |
| Web | FastAPI + Uvicorn（2 workers） | 自動 OpenAPI 文件、Pydantic schema 驗證、async |
| DB | PostgreSQL 16 | JSONB（inventory）、transaction／`FOR UPDATE`／unique constraint、成熟備份 |
| Cache／queue | Redis 7 | 配對 queue（sorted set）、rate limit、短 cache；可重建 |
| DB access | SQLAlchemy 2.0 + Alembic migrations（或者 asyncpg 手寫 SQL） | 視乎團隊喜好；DDL 一定要入 migration |
| HTTP client | `httpx`（async）call Steam Web API | timeout＋retry；只喺後端 |
| 密碼學 | `cryptography`（Ed25519 簽 join token）、`secrets`（CSPRNG） | 標準 libs |
| 測試 | pytest + pytest-asyncio + testcontainers／docker compose | 見 8.6 |
| Node agent | Python（同 backend 共用 libs）或 Go 單一 binary | 只需 subprocess／Docker 管理同 internal API；Python 快 |
| 遊戲 worker | headless Godot Linux export（Docker image） | 重用 `Simulation`／`GameData`／`GameAI` |
| 反向代理 | Caddy（自動 TLS）或 Nginx | 只暴露 443；rate limit 喺 proxy＋app 兩層 |
| 物件儲存 | 本機 disk（起步）→ S3-compatible（backup／replays） | replay 只內部讀 |

**唔揀嘅：** 唔用 serverless function 做對局（長期 WebSocket／UDP）；唔用 Firebase 等 managed BaaS（經濟 transaction／ledger 要自己控制）；唔用區塊鏈（唔需要，亦唔符合 Steam 生態）。

### 8.2 Repo 結構（建議）

```
line-tower-wars/
├─ scripts/
│  ├─ simulation.gd            # 權威模擬（共用）
│  ├─ game_data.gd             # 規則常數（共用）
│  ├─ ai.gd                    # AI（server／離線）
│  ├─ meta.gd                  # 離線 profile
│  ├─ main.gd / battle_view.gd # client UI
│  └─ net/
│     ├─ protocol.gd           # 封包 encode／decode（client + server 共用）
│     ├─ net_transport.gd      # 抽象
│     ├─ enet_transport.gd
│     ├─ loopback_transport.gd # 測試
│     ├─ steam_transport.gd    # M3
│     ├─ client_match.gd       # client 對局 session（收 snapshot／events）
│     └─ online_api.gd         # REST client（auth／profile／queue）
├─ server/
│  ├─ server.tscn              # 專用 server 入口 scene（無 UI）
│  ├─ game_server.gd           # 主迴圈、transport、握手
│  ├─ match_session.gd         # 一場對局：Simulation、座位、action 驗證
│  ├─ event_filter.gd          # per-viewer events
│  ├─ snapshot_codec.gd        # snapshot 序列化
│  ├─ ai_controller.gd         # AI 決策排程（sim tick 驅動）
│  ├─ replay_writer.gd         # action log／state hash
│  └─ server_config.gd
├─ backend/
│  ├─ app/
│  │  ├─ main.py
│  │  ├─ config.py
│  │  ├─ api/          auth.py  me.py  queue.py  matches.py  inventory.py  loadouts.py  internal.py  admin.py  regions.py
│  │  ├─ services/     steam_auth.py  tokens.py  matchmaking.py  allocator.py  settlement.py  inventory.py  chest_rng.py  rules.py  ratings.py  bans.py  audit.py
│  │  ├─ db/           session.py  models.py  migrations/
│  │  └─ workers/      matcher.py  settlement_retry.py  audit_replay.py  cleanup.py
│  ├─ rules/rules.json          # 由 tools/export_rules.gd 產生（入 repo，CI 驗證同步）
│  ├─ tests/
│  ├─ Dockerfile
│  ├─ pyproject.toml
│  └─ .env.example
├─ node_agent/
│  ├─ agent.py
│  └─ Dockerfile
├─ tools/
│  ├─ export_rules.gd           # Godot headless 匯出 rules.json＋hash
│  └─ ...
├─ docker-compose.dev.yml       # postgres + redis + backend + node agent
├─ export_presets.cfg           # 加 Linux Dedicated Server preset
└─ docs/
   └─ online-architecture.md    # 本文件
```

### 8.3 規則同步（GDScript ↔ Python）

- **唯一規則來源：** `scripts/game_data.gd`（同 `simulation.gd`／`meta.gd` 入面嘅規則）。
- `tools/export_rules.gd`（SceneTree script，`godot --headless --path . --script res://tools/export_rules.gd`）輸出 `backend/rules/rules.json`：
  - 常數：`DECK_SIZE`、`MAX_STARS`、`CHESTS_PER_MATCH`、`CARDS_PER_CHEST`、`CHEST_TOWER_WEIGHT`、`UNIVERSAL_TIERS`、`START_GOLD`、`START_HP`、`SUMMON_LOCK`、`TIME_LIMIT` 等。
  - 卡表：`ALL_CARD_IDS`、每張卡嘅 `kind`（tower／monster）、`tier`、`unlock_cost`、`star_costs`、`shard_amount`、`starter`。
  - 塔／怪數值：`tower_defs`、`monster_defs`（server 本身用 GDScript，後端只需要經濟／驗證相關欄位）。
  - 寶箱權重：`chest_weights`（tower 固定 25；monster 按 tier 45／27／16／9／3）。
  - 初始 inventory／starter cards。
  - `rules_hash = sha256(canonical_json(rules))`（canonical：sort keys、無空白、UTF-8）。
- `game_data.gd` 加 `static func rules_hash() -> String`（runtime 由同一份資料砌 JSON 再 hash，或者 export 時寫入常數並由 test assert 一致）。
- **CI 驗證：** `tools/export_rules.gd` 重新輸出 → `git diff --exit-code backend/rules/rules.json`；後端 `test_rules_parity.py` 讀 rules.json 驗證關鍵值（例如 `CHEST_TOWER_WEIGHT == 25`、starter 卡數量）。
- **握手：** client `C_HELLO` 帶 `rules_hash`；game server 同自己 `GameData.rules_hash()` 比；唔夾 → `S_ERROR{rules_mismatch}` + 提示更新。Backend 建立 match 時記低 `rules_hash`；server ready 時回報自己 hash；唔夾 → 後端 void 場並告警（部署事故）。
- **改規則流程：** 改 `game_data.gd` → 跑 export → commit `rules.json` → 後端同 server 一齊 deploy；舊 server drain；`matches` 記錄當時 `rules_hash`／`sim_version`，唔會用新規則重算舊場。

### 8.4 Node Agent 同 Worker 生命週期

**Internal API（只聽 private IP／mTLS，或者 backend 用 shared secret HMAC）：**

| Endpoint | 方向 | 用途 |
| --- | --- | --- |
| `GET /health` | backend → agent | 存活、版本、capacity／used |
| `POST /allocate` | backend → agent | `{match_id, config, config_token}` → 啟動 worker；回 `{server_id, endpoint, transport}` 或 503 |
| `POST /drain` | backend → agent | 唔再收新場；等現有完 |
| `POST /matches/{id}/ready` | worker → backend | `{server_id, match_token, endpoint, transport, server_steam_id?, virtual_port?, rules_hash}` |
| `POST /matches/{id}/finish` | worker → backend | 見 5.8／7.5 |
| `POST /matches/{id}/void` | worker → backend | 開局失敗／server shutdown |

**Worker 啟動：**

1. Backend 配對成功 → `matches` row（`allocating`）＋ `seed`（CSPRNG）＋座位＋frozen loadouts → 揀一個有 slot 嘅 agent → `POST /allocate`。
2. Agent：`docker run --rm --name ltr-{match_id} --read-only --tmpfs /tmp --network game-net -v {config_dir}:/config:ro ltr-server:{version}`；config 寫入 read-only 檔（`match.json`，內含 seed、seats、server_token、backend_url、rules_hash、transport 設定）；env 只放非敏感運行參數。**Docker network：** worker 可以出站去 backend（HTTPS）＋需要嘅 transport 埠；唔可以掂 Postgres／Redis。
3. Worker `_ready()`：讀 config；初始化 `Simulation`（`start_match_config`）；開 transport；call ready；等 client HELLO／READY。
4. Worker exit（正常／被殺）：agent 見到 process 結束 → 如果 matches 未 settled，通知 backend `void`（backend 確認狀態）；slot 釋放。
5. Backend 定時 reconciliation：agent 回報 running 列表 vs DB `running` matches；唔一致就告警／void 孤兒場。

**Capacity：** agent 用 config `MAX_SLOTS`（按 CPU／記憶體實測）；每個 worker 限制 `--cpus`、`--memory`；超過就 reject（503），backend 試下一個 agent；全部滿 → client 排隊提示或報錯。
**Drain／deploy：** 出新版前 backend 叫 agent drain；等 running 場完（最多 16 分鐘（15 分鐘正規＋1 分鐘加時）＋結算）先 restart；因為 `sim_version`／`rules_hash` 固定，唔會新舊 client／server 混場；正式 deploy 揀低峰時段。

### 8.5 環境、設定、秘密

| 環境 | 用途 | 設定 |
| --- | --- | --- |
| dev（本機） | 開發／test | docker compose：postgres、redis、backend、node agent；Godot 直接跑（`--headless` server + client）；Steam 用測試 AppID／Dev Comp；`STEAM_AUTH_MOCK=1` 可以 bypass Steam（**只限 dev，prod 一定 false**） |
| staging | 上線前驗證 | 同 prod 同架構、細機；Steam AppID 一樣（ticket 驗證用真 AppID）；測試帳號 |
| prod | 玩家 | TLS、secret manager、備份、監控、WAF |

**環境變數（backend）：** `STEAM_APP_ID`、`STEAM_WEB_API_KEY`（publisher key，secret）、`ED25519_PRIVATE_KEY`（join token 簽名，secret；對應 public key 喺 game server build／config）、`DATABASE_URL`、`REDIS_URL`、`NODE_AGENTS`（URL＋shared secret）、`REGION`、`REWARD_DAILY_CHEST_CAP`、`MIN_CLIENT_VERSION`、`MATCH_MAX_DURATION`、`ENV`。
**環境變數（worker）：** `LTR_CONFIG`（match.json 路徑）、`BACKEND_URL`、`LTR_SERVER_VERSION`；M3 SDR：`SDR_LISTEN_PORT`、`SDR_IP`、`SDR_POPID`、`SDR_PRIVATE_KEY`（secret）、`SDR_CERT`、`SDR_NETWORK_CONFIG`。
**規矩：** `.env` 唔入 repo；secret 只放 secret manager／server 環境；CI 用 dummy secret 跑 mock；log 唔 print secret；rotate 流程要寫（Steam key、Ed25519 key 可以 rotate：backend 支援新舊 public key 並存一段時間，game server config 帶多個 pubkey）。
**Steam 測試：** 開發早期可以用 Steam 嘅測試 AppID（例如 Spacewar 480）或者自己 app 嘅 Dev Comp；真正上線用自己 AppID；Steamworks 後台要開好 Web API key、Lobby、Inventory（唔用都開定）、Game Bans 權限（Manage Signing）、DLC／MTX（日後）。

### 8.6 測試策略

| 層 | 測試 | 工具 |
| --- | --- | --- |
| 模擬 | 現有 `test_sim`／`test_ai`／`test_meta`／`test_ui` 保持綠；加 `test_snapshot_roundtrip`、`test_visibility`、`test_replay_hash` | GDScript headless |
| 協議 | encode／decode roundtrip、malformed（truncated、overflow、NaN、未知 type、超大 length）、每 kind 邊界值 | GDScript `test_protocol.gd` |
| MatchSession | loopback 4 個 bot client 打完整場（可調短 time limit）：握手、action、rate limit、reconnect、disconnect→AI、完場；4 條連線唔會互相影響 | GDScript headless，`LoopbackTransport` |
| Replay／確定性 | 100 場隨機 bot 場：記錄 action log → 重播 → `final_state_hash` 一致；改一個 action 就唔一致 | GDScript |
| 可見性 | 每個 viewer 每個 snapshot／event assert（見 6.4）；掃 binary／JSON 唔可以有 seed／private 欄位 | GDScript |
| 規則對拍 | `rules.json` 同 `game_data.gd` 一致；後端 `inventory`／`chest_rng` 用固定 rng stub 對 GDScript `GameMeta.open_chest` 同樣輸入 → 同樣 reveal（或者：詳細 distribution test＋規則值 test） | pytest + GDScript |
| 後端 API | auth（mock Steam）、profile、open chest、unlock、star-up、deck 驗證、idempotency（併發）、rate limit、ownership（A 改唔到 B）、ban | pytest |
| 經濟 | 併發 open chest（兩個 request 同時）→ 只扣一次；結算重複 call → 只派一次；ledger 對賬；每日上限 | pytest + Postgres |
| 配對／分配 | 4 人、2 人＋AI、1 人＋AI；agent 滿／死；worker ready 前 disconnect；reconcile | pytest（fake agent） |
| 端到端 | docker compose 起全套；Godot bot client×4 連真 server；完場派箱；斷線重連；後端重啟 | CI job（nightly） |
| 負載 | 一部機跑 N 場 worker；量 CPU／記憶體／snapshot 大小／頻寬；找 max slots | 自寫 harness |
| 安全 | fuzz HELLO／ACTION；重放；改 token；過期 token；錯 rules hash；隱藏資訊掃描；依賴 scan | pytest + fuzz script |

**CI 必須 block merge 嘅：** `test_sim`／`test_meta`／`test_ai`、protocol、visibility、replay、rules parity、後端 unit（唔使真 Steam）。Nightly 跑 e2e／load／fuzz。

### 8.7 可觀測性同營運

- **Metrics（Prometheus）：** HTTP request count／latency／error；auth success／fail；queue size、queue wait time、match fill（AI 比例）；matches started／ended／voided；settlement latency、settlement failures／retries；open chest count；invalid actions、rate_limited；disconnect／reconnect；worker CPU／memory／slots；WS／UDP 活躍連線。
- **Log：** JSON structured；`request_id`、`account_id`（唔好 log token／ticket／seed／password）；game server log 寫 stdout → docker log（保留 7–30 日）。
- **Alerts：** settlement backlog > 0 超過 5 分鐘；5xx rate > 1%；auth failure spike；agent unreachable／0 free slots；worker crash loop；replay hash mismatch；DB disk／backup failure。
- **Runbook：**（1）結算卡住點處理（重送 finish／查 `matches.status`／用 replay 重算／手動 ledger 補償）；（2）server 全部死（drain、重啟、void 場）；（3）Steam API 掛（auth 失敗 → 顯示維護訊息，唔好繞過）；（4）封禁／申訴；（5）backup restore 演練。
- **備份：** Postgres 每日全量＋WAL（或 managed PITR）；每週 test restore；object storage replay 備份；密鑰備份離線。
- **Admin 工具：** 獨立 CLI／web（唔同玩家 API），要 SSO／2FA；可以睇 account、ledger、matches、bans、action log（審計用）；所有操作入 `audit_log`；唔可以經玩家 API 攞到。

### 8.8 安全檢查清單（部署前）

- [ ] TLS 1.2+／HSTS；HTTP 自動轉 HTTPS；cert 自動續期。
- [ ] 冇 secret 入 repo／client／Docker image；`git grep` 掃 key；`.env` 入 `.gitignore`。
- [ ] Postgres／Redis 唔對外；只俾後端 private network；DB user 最小權限（app 唔係 superuser）。
- [ ] Steam Web API 回應嚴格驗（appid、result、steamid 格式）；timeout／retry；唔好將 Steam 錯誤原文回俾 client。
- [ ] 所有玩家 endpoint 有 auth＋ownership check；admin endpoint 分開＋IP allowlist。
- [ ] 輸入大小限制（HTTP body、封包）；JSON parser 防止深度炸彈；binary decode 做 bounds check。
- [ ] Rate limit（proxy＋app）；Steam ticket 登入失敗鎖 IP（短時間）。
- [ ] Game server container：非 root、read-only rootfs、冇 DB／Redis credential、只出站去 backend＋必要 transport；image 掃 CVE。
- [ ] 冇 debug endpoint／Godot remote inspector／`--remote-debug` 喺 prod；headless server 唔開 editor。
- [ ] Backups 加密；restore 演練過；retention 同 privacy policy 一致。
- [ ] Ban／Game Ban 流程有人工覆核；Game Ban 權限只俾最少人。
- [ ] 依賴（pip／Godot addons）版本鎖定＋定期更新；SDR 私鑰／GSLT 只喺 secret manager。

---

## 9. 客戶端改動清單

### 9.1 新模式開關

- 主選單加「線上對戰」／「單機模式」；線上要 Steam 登入＋後端 auth。
- 一個 `OnlineSession` autoload（或 `Net` singleton）：持有 session token（記憶體）、profile cache、連線狀態、Server push 的 UI signal。
- 離線路徑完全保持現有行為；所有 online 分支用明確 flag（`is_online`），唔好靠 `sim.state` 差異去猜。

### 9.2 檔案級改動

| 檔案 | 改動 |
| --- | --- |
| `scripts/net/protocol.gd`（新） | 封包 type、length framing、encode／decode；control JSON＋snapshot／events binary；`protocol_ver`；共用錯誤碼 enum；單元 test |
| `scripts/net/net_transport.gd`（新） | 抽象 interface（5.4） |
| `scripts/net/enet_transport.gd`（新） | ENet 實作（client 用 `ENetMultiplayerPeer` 或 `ENetConnection`） |
| `scripts/net/steam_transport.gd`（M3） | GodotSteam Networking Sockets 實作；`initRelayNetworkAccess`；connection handle ↔ peer id |
| `scripts/net/client_match.gd`（新） | 連線、HELLO／READY、送 action（seq、pending、重送）、收 snapshot／events、估算 server_t、interpolation、update 一個 view-only `Simulation` |
| `scripts/net/online_api.gd`（新） | REST client：auth、me、queue、custom、accept、active-match、result、chest open、unlock、star-up、deck、presets；idempotency key 產生；401 → 重新 Steam auth；統一錯誤顯示 |
| `scripts/net/steam_glue.gd`（新） | GodotSteam 初始化、`getAuthTicketForWebApi` callback、Lobby create／join／invite／leave、`+connect_lobby`、`game_lobby_join_requested_t`；M3 時 `initRelayNetworkAccess` |
| `scripts/simulation.gd` | 加：`start_match_config(config)`（4 seat 自訂、唔用 `AI_PLAN`）；`apply_snapshot(snapshot)`／view mode；`snapshot_for(viewer_id)`；`events_for(viewer_id)`；`sim_tick`；`state_hash()`；`controller`（human／ai）切換 API；action log 接口（server 用）；保持 `start_match` 舊簽名俾離線／test 用 |
| `scripts/game_data.gd` | 加 `RULES_VERSION`／`rules_hash()`；action 錯誤 key 保持一致；確認所有常數可以由 export 工具讀到 |
| `scripts/ai.gd` | `decide()` 唔好依賴 client UI／wall clock；server 用 `ai_controller.gd` 定時呼叫；動作要經同一個 `apply_action`（或者 `apply_ai_action`）並入 log |
| `scripts/meta.gd` | 保持離線；**唔好**喺線上模式呼叫 `award_chest`／`save_profile`；可以抽一個 `OnlineProfile`（只讀顯示用）但唔好混入 `meta.inventory` |
| `scripts/main.gd` | 分離 offline／online：`_start_match` online 唔用本地 seed、唔跑本地 AI、唔 `sim.step`；`_human_action` online 送 `C_ACTION`；`_process` online 只 update view interpolation；`_process_events` online 用 server events（reuse `_ev_*`，加 guard）；`_show_result` online 唔派箱、等 `S_MATCH_END`＋`S_REWARD`；`_open_chest` online call API；`_draw_faction_tab`／`_draw_resources` 對其他玩家隱藏金幣／收入、顯示「玩家名／AI」；加「連線中／已離線 AI 接管」狀態；加排隊／自訂房／Lobby UI；加錯誤 toast；加「你已被淘汰，等待結算」畫面；加線上／離線進度分開提示 |
| `scripts/battle_view.gd` | 加 guard：view-only state 唔一定有 `gold`／`income`／`incoming`／`rng`；`is_visible_to` 照用（server 已過濾）；interpolation 由 `client_match.gd` 準備好嘅 state 提供；選中塔／effect 用 snapshot id；唔改繪圖邏輯 |
| `export_presets.cfg` | 加 `Linux Dedicated Server` preset（`dedicated_server=true`、strip visuals、exclude docs／tests／screenshots）；server 入口用 `server/server.tscn`；client preset 不變 |
| `project.godot` | 加 autoload（`Online`／`Net`）；確保 dedicated build 唔會 load client-only autoload（或者 autoload 自己 check headless）；Steam app id 設定 |
| `tests/` | 加 `test_protocol.gd`、`test_visibility.gd`、`test_replay.gd`、`test_match_session.gd`、`test_client_match.gd` |
| `README.md`／`docs/` | 上線後更新遊玩說明；加 `docs/online-ops.md`（runbook） |

### 9.3 線上模式 UI 注意事項

- 其他玩家：顯示 Steam persona（或「AI」）；只顯示 HP／存活／淘汰；唔好顯示金幣、收入、deck、星數。
- 自己：金幣、收入、HP、deck、召喚 CD 全部由 snapshot 自己欄位／`S_ACTION_RESULT` 更新；唔好再本地加減。
- 等待 server 確認：按鈕可以 disabled 或者顯示 pending；收到 `S_ACTION_RESULT{ok:false}` 顯示 `GameData.action_message(reason)`；唔好靜靜失敗。
- 數字唔好「樂觀更新」再被 snapshot 打返轉頭（會閃）；可以等到 `S_ACTION_RESULT` 先更新金幣，或者用短暫 pending 樣式。
- 連線品質：顯示 RTT／斷線圖示；重連 overlay「連線中…」；超過 15 秒重試；`S_SERVER_SHUTDOWN` 顯示「此場作廢」。
- 結果畫面：先顯示 provisional 名次（`S_MATCH_END`），獎勵欄顯示「結算中…」，收到 `S_REWARD` 再顯示 +1 箱／新進度；如果 client 已離開，下次登入 `GET /v1/me` 同步。
- 開箱：call `POST /v1/inventory/chests/open`，用回傳 reveals 播動畫；網絡失敗用同一個 idempotency key 重試。

### 9.4 Dedicated server export 細節

- Godot 4.3+ 支援 export preset 嘅 `dedicated_server=true`（Export Mode：Export as dedicated server）；匯出時會自動加 `dedicated_server` feature tag，並強制 headless；Strip Visuals 會移除貼圖／材質等（server 只需要 `Simulation`）。
- 程式入口判斷：`OS.has_feature("dedicated_server") or DisplayServer.get_name() == "headless"` → 唔好開主 UI，直接 boot `server/server.tscn`（`GameServer` node）；注意 `OS.has_feature("headless")` 喺 Godot 4 係 false，唔好用。
- Server preset 應該排除 `tests/*`、`docs/*`、`screenshots/*`；如果 client scripts 有 `class_name` 引用，確認 server 入口唔會 preload `battle_view.gd`／`main.gd`。
- M3 加 GodotSteam **Server** add-on 到 dedicated build：`SteamServer` singleton；client build 用普通 GodotSteam（`Steam`）；兩個 add-on 唔好喺同一個 build 混用（或者跟 GodotSteam 文件建議）。
- Linux export template 要喺 build machine 安裝；CI 用 `godot --headless --export-release "Linux Dedicated Server" build/server/LaneTowerWarsServer.x86_64`；Docker image 包住 binary＋rules.json（如果需要）。

## 10. 里程碑同驗收

> 粗估係「單人全職、有 AI 輔助、包含測試同行文件」嘅範圍；可以重疊（例如 backend 同 Steam 申請並行）。SDR／hosted dedicated server 要預早同 Valve 傾，lead time 唔計入下面。

| 里程碑 | 範圍 | 交付物 | 驗收條件 |
| --- | --- | --- | --- |
| **M0 核心網絡化**（~2–3 週） | 令 `Simulation` 可以做 server 權威；打通協議同 loopback／ENet | `start_match_config`、`snapshot_for`／`apply_snapshot`、`events_for`、`sim_tick`、`state_hash`、action log；`scripts/net/`；`server/`（GameServer、MatchSession、AI 排程、snapshot／event codec）；dedicated export preset；protocol／visibility／replay test | 4 個 bot client 經 loopback **同** localhost ENet 打完整場；對手 snapshot 永遠唔含不可見隱形怪；重播 `state_hash` 一致；現有離線 test 全綠；Linux headless server binary 起到 |
| **M1 後端＋線上快速對戰 MVP**（~3–4 週） | 真人可以經 Steam 登入、排隊、打一場、收箱 | FastAPI＋Postgres schema／migration＋docker compose；Steam ticket auth＋session；`/v1/me`、queue、matchmaking、allocator、node agent；join token；server ready／finish；client 線上模式（登入、排隊、連線、打、結果）；重連＋AI 接管；結算＋最小開箱 API；ENet | 4 個真人經互聯網打完整 15 分鐘＋1 分鐘加時場（或 1 人＋3 AI）；斷線 15 秒後 AI 接管、重連即收回；完場後 DB 只加一次箱；改本地 `profile.json` 對線上冇效；後端／server 重啟測試過 |
| **M2 物品／經濟完整 server 權威**（~2–3 週） | 收藏、碎片、星、箱、deck、預設全部經後端 | 後端 inventory 模組（normalize／unlock／star_up／split_payment／5★ 轉萬用／權重）；`/v1/inventory/*`、`/v1/loadouts/*`；ledger＋idempotency；每日上限；線上收藏 UI；離線／線上官網分界；replay 審計 job；admin CLI | 後端規則同 `GameMeta` 對拍 test 綠；併發重複 open／unlock 只生效一次；ledger 對賬每日一致；每日上限生效；刪本地 profile 唔影響線上；開箱→解鎖→升星→改 deck→再打一場全流程通 |
| **M3 Steam 完整整合**（~2–4 週，另加 Valve lead time） | Lobby／邀請、SDR、Game Server、Cloud／成就 | Steam Lobby 建立／加入／邀請／`+connect_lobby`／開局 leave；自訂房；`SteamTransport`＋GodotSteam Server build；`initRelayNetworkAccess`；server logon（anonymous／GSLT）；SDR simple P2P（或 hosted DC，如獲批）；Cloud 只同步設定；server-side 成就 | Steam overlay 邀請朋友入房成功；經 `+connect_lobby` 啟動入房成功；對局經 SteamNetworkingSockets／relay；玩家／伺服器 IP 唔暴露；開局後 Lobby 已離開；設定經 Cloud 同步；成就由後端解鎖 |
| **M4 反作弊營運、壓力測試、封測**（~2–3 週） | 將防禦變成可營運嘅系統 | Telemetry／anomaly flag；evidence pack；自家 suspend／ban＋Steam Game Ban 流程（Manage Signing）；rate limit 調校；load test＋容量數字；snapshot delta 優化（如需要）；安全 review／fuzz；backup restore 演練；privacy policy／runbook；Steam Playtest | Load test 達標（例如起步機 ≥ 30–50 同時場，實測而定）；隱藏資訊 audit 全過；fuzz 冇 crash；restore 演練成功；Playtest 20–50 人冇 P0／P1；封禁流程有人工覆核同 audit |
| **M5 上線**（~1–2 週） | 正式推出 | Steam store／build review；production 部署；監控／alert；rollback plan；客服流程 | 正式 build 上線；監控正常；rollback 演練過；上線一週冇數據不一致／結算 backlog |

**依賴次序：** M0 → M1 → M2；M3 可以喺 M1 後並行（Steam Lobby 唔阻 M2）；M4 等 M2／M3 完成。**盡早做：**（1）Steamworks 開 app、Web API key、Game Bans「Manage Signing」；（2）如果有意用 hosted dedicated server／SDR，M1 期間就 email Valve 問流程；（3）決定 hosting region／機。

---

## 11. 風險同開放決策

### 11.1 主要風險

| 風險 | 影響 | 對策 |
| --- | --- | --- |
| SDR／hosted DC 審批慢或唔批 | 要用 plain UDP／ENet 上線，暴露 server IP | 一早問 Valve；simple P2P SDR 唔使 hosted DC；保留 ENet＋VPS DDoS 防護做 fallback；`NetTransport` 抽象 |
| GodotSteam Networking Sockets API 版本變動／功能唔齊 | M3 延期 | M0 已經用抽象；M3 前做 spike（一個細 demo 連線）；跟 GodotSteam 版本鎖定 |
| GDScript headless 效能／記憶體 | 一部機跑唔到足夠場 | M0 就 benchmark；唔夠就減 snapshot 頻率／優化 filter；極端情況先考慮將 `Simulation` 移植去其他語言（唔建議，牽涉兩套規則） |
| 15 分鐘 4 人場頻寬過高 | 玩家數據用量大、VPS 流量成本 | MVP full snapshot 可接受；M2／M4 做 delta／量化／降頻；實測後再調 |
| 規則兩套（GDScript／Python）走樣 | 經濟漏洞、玩家投訴 | `rules.json` 單一來源＋CI parity＋對拍 test；改規則一律跑 export |
| 結算失敗／重複 | 玩家冇箱或重複箱 | Idempotent schema＋outbox retry＋對賬 job＋runbook |
| 玩家太少（region 冷啟動） | 排隊耐、體驗差 | AI 補位（10 秒後 2 人開、45–60 秒 1 人開）；只開一個 region；Steam 免費／demo 導流；顯示排隊人數 |
| 離線改檔玩家混淆 | 覺得「線上進度唔見咗」 | UI 清楚分開；第一次入線上顯示說明；FAQ |
| Steam 退款／chargeback（日後 MTX） | 經濟損失 | v1 唔賣嘢；日後用 Steam 流程＋`GetReport`＋clawback |
| 外掛／自動化 | 不公平、刷箱 | Server authority＋rate limit＋anomaly＋ban；接受呢個係持續營運，唔係一次過做完 |
| 依賴單一 VPS | 死機全站停 | 起步接受；DB 備份＋一鍵重建；有玩家就拆 backend／game node；多 agent |
| 私隱／法規 | 罰款／下架 | 最少資料；privacy policy；刪帳號流程；唔收 email／付款資料 |

### 11.2 開放決策（要 Raymond 拍板）

| # | 決策 | 選項 | 建議 |
| --- | --- | --- | --- |
| D1 | 首發 region／VPS | 香港／新加坡／東京；哪間供應商 | 新加坡或香港 1 部 backend＋1 部 game node；先搞 ping 測試 |
| D2 | 後端語言 | Python FastAPI／Go／Node | Python FastAPI（快、同 tools 一致） |
| D3 | 傳輸次序 | ENet MVP→SDR／Day 1 SDR | ENet MVP + M3 SDR；M1 開始問 Valve |
| D4 | SDR 模式 | Simple P2P／Hosted DC／兩者 | 先 Simple P2P（唔使等 Valve 批）；Hosted DC 如果 Valve 批先升級 |
| D5 | 離線→線上 | 完全分開／一次性匯入 | 完全分開；離線照玩（本地箱），線上由零開始 |
| D6 | 單機練習場 | 冇獎練習／1 人＋3 AI 有獎 | 1 人＋3 AI 有獎但受每日上限；另可加無獎練習（M2 之後） |
| D7 | 每日箱上限 | 5／10／12／無限 | 10 個／日（約 2.5 個鐘）起步，跟數據調 |
| D8 | 早退／AFK 有冇獎 | 有／冇／最後 60 秒在線先有 | 最後 60 秒在線先有（crash 重連可救） |
| D9 | 自訂房派唔派箱 | 派／唔派／只在有 2+ 真人 | 派，受每日上限；日後可關 |
| D10 | 派對排 quick | 支援 2–4 人 party／只單排 | v1 只單排（自訂房應付朋友）；日後加 party |
| D11 | Rating／排名 | 可見 rank／hidden MMR／冇 | v1 hidden MMR 只配對用，唔顯示；AI 補位場打折 |
| D12 | 交易／MTX | 完全冇／造型／開箱 | v1 完全冇；日後造型或箱一定要 Steam Inventory／Wallet |
| D13 | 遊戲內聊天 | 冇／快捷語句／文字 | 冇（用 Steam 好友／語音）；快捷語句可 M3 後加 |
| D14 | 旁觀／replay 分享 | 冇／有延遲旁觀 | v1 冇；action log 已足夠日後加 |
| D15 | `summoned` 事件公開？ | 公開（現有）／只 victim | 維持公開（現有平衡）；列作日後可調 |
| D16 | 首發平台 | Windows only／Windows＋Linux（Steam Deck） | Steam 預設 Windows＋Linux（Dedicated server 都係 Linux）；Steam Deck 當 Linux PC |
| D17 | 帳號刪除／資料保留 | 90 日 replay／30 日 log | 跟 7.9；上線前寫 privacy policy |
| D18 | 遊戲名稱／Steam AppID | 現有 app？新 app？ | 用現有 Steam app（如果有）；冇就開新 AppID；Dev Comp 用嚟測 |

---

## 12. 附錄

### A. 封包格式（建議；實作時 code 為準）

**Framing：**

```
uint32 length_le   // 跟住 type+payload 嘅 byte 數（唔包自己）
uint8  type
byte[length] payload
```

- `length` 上限：control 4 KiB、action 256 B、snapshot 64 KiB、events 16 KiB；超過即 disconnect。
- 所有整數 little-endian；float 用 IEEE-754 float32（或者量化整數，見下）；string 用 `uint16 len + UTF-8`。
- 高頻 snapshot／events 用二進位；control 用 JSON（UTF-8）方便 debug，日後可以轉 MessagePack，但 `protocol_ver` 要 bump。

**`C_HELLO`（JSON）：**

```json
{
  "protocol_ver": 1,
  "match_id": "8f1c2a9e-...",
  "join_token": "eyJ2IjoxLCJtYXRjaF9pZCI6Ii4uLiJ9.<sig>",
  "rules_hash": "sha256:...",
  "client_version": "v0.9.0",
  "platform": "windows"
}
```

**Join token（Ed25519，backend 簽，game server 用 public key 驗）：**

```json
{
  "v": 1,
  "match_id": "8f1c2a9e-...",
  "seat": 2,
  "faction": "verdant",
  "account_id": 12345,
  "steam_id": "7656119...",
  "kind": "human",
  "iat": 1766000000,
  "exp": 1766001800,
  "jti": "random-16-bytes-hex"
}
```

- TTL 建議 30 分鐘（場最長 15 分鐘＋buffer）；只可以喺該 match 用；game server 記住每 seat 現有 connection，新連線成功 HELLO 就取代舊連線。
- Backend 只會發俾「該 seat 嘅 account 嘅 session」持有人（ownership check）；唔會將 token 放入 log／URL query。
- 日後如果要「單次使用」，可以加 server 端 `jti` used set（重連就要 backend 再簽新 token）；v1 用「一 seat 一連線＋TTL」已經夠。

**Match config（backend → node agent → game server，JSON，絕對唔入 client）：**

```json
{
  "match_id": "8f1c2a9e-...",
  "region": "asia",
  "mode": "quick",
  "seed": 1234567890123456789,
  "sim_version": "v0.9.0",
  "rules_hash": "sha256:...",
  "protocol_ver": 1,
  "time_limit": 900,
  "overtime": 60,
  "server_token": "random-32-bytes-hex",
  "backend_url": "https://backend.internal",
  "transport": {"kind": "enet", "port": 7777},
  "seats": [
    {"seat": 0, "kind": "human", "faction": "crimson", "account_id": 12345, "steam_id": "7656119...",
     "display_name": "Raymond", "deck": {"tower_cards": [], "monster_cards": []},
     "tower_stars": {}, "monster_stars": {}},
    {"seat": 1, "kind": "ai", "faction": "azure", "ai_difficulty": "normal"},
    {"seat": 2, "kind": "ai", "faction": "verdant", "ai_difficulty": "hard"},
    {"seat": 3, "kind": "ai", "faction": "amber", "ai_difficulty": "easy"}
  ],
  "disconnect": {"heartbeat_timeout_s": 10, "ai_takeover_after_s": 5, "void_if_no_humans_s": 60},
  "ready_timeout_s": 15,
  "snapshot_hz": 10
}
```

- `seed` 由 backend CSPRNG 產生（63-bit 正整數）；game server 收到之後只交給 `Simulation`，唔會出任何封包／log（除咗 replay）。
- 如果將來 hosted DC／SDR，config 加 `transport: {kind:"steam", ...}` 同 node agent 注入嘅 SDR env。

**Snapshot（建議二進位 layout；MVP 可以先用 JSON 驗證邏輯再轉）：**

```
u32 sim_tick
f32 t
u32 income_tick          // = state.tick（收入次數）
f32 next_income_at
f32 next_base_wave_at
u8  status
f32 time_left
u8  player_count         // 4
repeat player_count:
  u8 seat; f32 hp; u8 alive; u8 rank; u8 flags   // flags bit0 = 有私有欄位
  if flags & 1: f32 gold; f32 income; u8 monster_level_count; repeat: u8 type, u8 level
u16 tower_count
repeat tower_count:
  u32 id; u8 seat; u8 type; u8 col; u8 row; u8 level; f32 hp; f32 max_hp
u16 monster_count        // 只包含 viewer 可見
repeat monster_count:
  u32 id; u8 seat; u8 type; u8 lane; i16 x_q; i16 y_q; f32 hp; f32 max_hp; u8 state; u8 flags
// x_q / y_q = round(x*64) / round(y*64) 之類量化；state 用 enum；flags bit0=marked
```

- 實際欄位要跟 `battle_view.gd` 用嘅 `sim.state` 欄位對齊（例如 `p.eliminated`／`p.hp`、`tower.col,row,type,level`、`monster.lane,x,y,hp,type` 等）；呢度只係示意。
- Snapshot 唔包：`rng`、`_spawn_gate`、`incoming`、其他玩家 `gold`／`income`／`monster_levels`／deck／`difficulty`。

**Events（建議二進位 layout）：**

```
u32 sim_tick
u16 event_count
repeat event_count:
  u8  type              // 對應 Simulation event type enum（server 加一個穩定 table）
  u32 refs_count
  repeat refs_count: u32 id   // tower_id / monster_id / lane index 等
  ... event-specific payload（位置、數值、seat 等；已經 per-viewer 過濾）
```

- Event enum 同 payload 由 `server/event_filter.gd`＋`snapshot_codec.gd` 定義；client 用同一個 `protocol.gd` 解；未知 type 跳過（forward compat）。
- 任何 event 如果引用 monster，喺 server 過濾時已經確認 viewer 可見（見 5.6）；唔可見就唔送或者送去識別化摘要。

### B. Action log／replay 格式（JSONL，壓縮儲存）

```jsonl
{"header":{"v":1,"match_id":"...","sim_version":"v0.9.0","rules_hash":"sha256:...","seed":123,"time_limit":900,"overtime":60,"protocol_ver":1,"seats":[...]}}
{"tick":0,"type":"controller","seat":0,"controller":"human"}
{"tick":0,"type":"controller","seat":1,"controller":"ai","difficulty":"normal"}
{"tick":37,"type":"action","seat":0,"seq":1,"source":"human","kind":"build","args":{"tower_type":2,"col":10,"row":4},"ok":true}
{"tick":120,"type":"action","seat":2,"seq":1,"source":"ai","kind":"summon","args":{"monster_type":5},"ok":true}
{"tick":300,"type":"controller","seat":3,"controller":"ai","difficulty":"normal","reason":"disconnect"}
{"tick":900,"type":"controller","seat":3,"controller":"human","reason":"reconnect"}
{"tick":27000,"type":"end","status":"ended","reason":"time_limit","ranks":[...],"state_hash":"sha256:..."}
```

- 重播：開新 `Simulation`（同 `sim_version`／`rules_hash`）→ 用 `header.seed` 同 seats 建場 → 逐 tick：先套用該 tick 嘅 controller changes／action（按紀錄次序）→ `step(FIXED_DT)` → 完場比 `state_hash`；另外可以每 300 ticks 比一次中間 hash。
- AI 買 action 都照入 log（`source:"ai"`）；live 時 AI 用 `GameAI.decide()`，replay 時唔使再跑 AI。
- Action log 包含 seed，所以只可以內部儲存；唔可以當 replay 分享俾玩家（除非另外做「只含可見事件」嘅 replay）。

### C. PostgreSQL DDL（建議初版）

```sql
-- extensions
CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE accounts (
  account_id     BIGSERIAL PRIMARY KEY,
  steam_id       BIGINT NOT NULL UNIQUE,
  owner_steam_id BIGINT,
  persona        TEXT,
  status         TEXT NOT NULL DEFAULT 'active'
                 CHECK (status IN ('active','suspended','banned')),
  suspended_until TIMESTAMPTZ,
  status_reason  TEXT,
  created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  last_seen_at   TIMESTAMPTZ,
  flags          JSONB NOT NULL DEFAULT '{}'::jsonb
);

CREATE TABLE sessions (
  session_id   UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  account_id   BIGINT NOT NULL REFERENCES accounts(account_id) ON DELETE CASCADE,
  token_hash   BYTEA NOT NULL UNIQUE,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  expires_at   TIMESTAMPTZ NOT NULL,
  revoked_at   TIMESTAMPTZ,
  client_ver   TEXT,
  platform     TEXT,
  ip_hash      BYTEA
);
CREATE INDEX sessions_account_idx ON sessions (account_id, expires_at);

CREATE TABLE profiles (
  account_id   BIGINT PRIMARY KEY REFERENCES accounts(account_id) ON DELETE CASCADE,
  inventory    JSONB NOT NULL,
  version      INTEGER NOT NULL DEFAULT 1,
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE loadouts (
  account_id   BIGINT PRIMARY KEY REFERENCES accounts(account_id) ON DELETE CASCADE,
  deck         JSONB NOT NULL,
  presets      JSONB NOT NULL,
  version      INTEGER NOT NULL DEFAULT 1,
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE inventory_ledger (
  ledger_id       BIGSERIAL PRIMARY KEY,
  account_id      BIGINT NOT NULL REFERENCES accounts(account_id),
  op              TEXT NOT NULL,          -- open_chest / unlock_card / star_up / match_reward / admin_adjust ...
  delta           JSONB NOT NULL,
  state_after     JSONB,
  ref             TEXT,                   -- match_id / 'chest' / admin ticket ...
  idempotency_key TEXT,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (account_id, idempotency_key)
);
CREATE INDEX inventory_ledger_account_idx ON inventory_ledger (account_id, ledger_id);

CREATE TABLE matches (
  match_id       UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  mode           TEXT NOT NULL CHECK (mode IN ('quick','custom')),
  region         TEXT NOT NULL,
  status         TEXT NOT NULL CHECK (status IN ('allocating','starting','running','ending','settled','voided')),
  server_id      TEXT,
  seed           BIGINT NOT NULL,
  sim_version    TEXT NOT NULL,
  rules_hash     TEXT NOT NULL,
  protocol_ver   INTEGER NOT NULL,
  created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  started_at     TIMESTAMPTZ,
  ended_at       TIMESTAMPTZ,
  result         JSONB,
  replay_uri     TEXT,
  action_log_sha256 BYTEA,
  settle_error   TEXT
);
CREATE INDEX matches_status_idx ON matches (status, created_at);

CREATE TABLE match_seats (
  match_id    UUID NOT NULL REFERENCES matches(match_id) ON DELETE CASCADE,
  seat        SMALLINT NOT NULL CHECK (seat BETWEEN 0 AND 3),
  kind        TEXT NOT NULL CHECK (kind IN ('human','ai')),
  account_id  BIGINT REFERENCES accounts(account_id),
  steam_id    BIGINT,
  ai_difficulty TEXT,
  display_name TEXT,
  loadout     JSONB,
  rank        SMALLINT,
  connected_at TIMESTAMPTZ,
  disconnected_at TIMESTAMPTZ,
  PRIMARY KEY (match_id, seat),
  UNIQUE (match_id, account_id),
  CHECK ((kind = 'human' AND account_id IS NOT NULL) OR
         (kind = 'ai' AND account_id IS NULL))
);

CREATE TABLE match_rewards (
  match_id   UUID NOT NULL REFERENCES matches(match_id) ON DELETE CASCADE,
  account_id BIGINT NOT NULL REFERENCES accounts(account_id),
  reward     JSONB NOT NULL,
  granted_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (match_id, account_id)
);

CREATE TABLE match_invites (
  match_id   UUID NOT NULL REFERENCES matches(match_id) ON DELETE CASCADE,
  steam_id   BIGINT NOT NULL,
  seat       SMALLINT,
  accepted_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (match_id, steam_id)
);

CREATE TABLE idempotency_keys (
  account_id BIGINT NOT NULL REFERENCES accounts(account_id) ON DELETE CASCADE,
  key        TEXT NOT NULL,
  endpoint   TEXT NOT NULL,
  response   JSONB,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (account_id, key)
);
CREATE INDEX idempotency_created_idx ON idempotency_keys (created_at);

CREATE TABLE daily_reward_counters (
  account_id BIGINT NOT NULL REFERENCES accounts(account_id) ON DELETE CASCADE,
  day        DATE NOT NULL,
  chests     INTEGER NOT NULL DEFAULT 0,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (account_id, day)
);

CREATE TABLE player_ratings (
  account_id BIGINT NOT NULL REFERENCES accounts(account_id) ON DELETE CASCADE,
  mode       TEXT NOT NULL DEFAULT 'quick',
  rating     INTEGER NOT NULL DEFAULT 1000,
  games      INTEGER NOT NULL DEFAULT 0,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (account_id, mode)
);

CREATE TABLE bans (
  ban_id      BIGSERIAL PRIMARY KEY,
  account_id  BIGINT NOT NULL REFERENCES accounts(account_id),
  steam_id    BIGINT NOT NULL,
  scope       TEXT NOT NULL CHECK (scope IN ('online','game_ban')),
  reason      TEXT NOT NULL,
  evidence_ref TEXT,
  starts_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  expires_at  TIMESTAMPTZ,
  created_by  TEXT NOT NULL,
  steam_reported_at TIMESTAMPTZ
);
CREATE INDEX bans_account_idx ON bans (account_id, expires_at);

CREATE TABLE audit_log (
  audit_id   BIGSERIAL PRIMARY KEY,
  actor      TEXT NOT NULL,
  action     TEXT NOT NULL,
  target     TEXT,
  detail     JSONB,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
```

- 實際 migration 用 Alembic；上面係概念 schema，index／constraint 可以再調。
- `profiles.inventory` 用 JSONB 係因為同現有 `GameMeta` shape 一致、讀寫簡單；每次改動都係成個 inventory 覆蓋＋`version+1`＋ledger。如果你想要「每張卡一行」嘅正規化 schema，日後可以加 view／materialized 表做統計，唔影響 API。
- `sessions.token_hash` = SHA-256(token bytes)；login 時比對 hash；唔存明文。
- `matches.seed` 唔好經任何 API 出；admin 查閱要 audit。

### D. Steam 上線檢查清單

- [ ] Steamworks App 設定完成：AppID、depot（Windows／Linux）、build branch。
- [ ] Steam Web API key 已建立（publisher key），只放後端 secret manager；必要時限制 IP。
- [ ] Steam Lobby 功能已啟用（通常預設）；測過 overlay 邀請、`+connect_lobby`。
- [ ] Steam Cloud 設定：只同步 `settings.json`（同可選離線備份，清楚標示）；檔案大小上限。
- [ ] Steam Stats／Achievements（如有）定義好；只由後端解鎖。
- [ ] Leaderboards（如有）：Writes = Trusted；只有後端寫。
- [ ] Game Bans：確認有「Manage Signing」權限；流程／證據／申訴文件準備好；只喺 competitive cheating 用。
- [ ] SDR：如用 simple P2P，確認 app 有 SDR 權限；如用 hosted DC，Valve 批文／cert／private key 已配置；`SDR_POPID` 正式環境唔可以空白。
- [ ] Game Server：anonymous logon 或 GSLT 已申請；`SetDedicatedServer` 次序正確；GSLT／私鑰唔入 repo。
- [ ] 年齡分級／隱私政策／機率說明（如有箱）。
- [ ] Steam Playtest／封測 branch；測試帳號。
- [ ] 商店頁面：標明線上多人、需要互聯網、Steam 帳號。
- [ ] 客戶端 build：PCK 加密與否決定；冇 secret；`steam_appid.txt` 唔好放入正式 build（Steam 會提供 appid）。
- [ ] 版本檢查：`MIN_CLIENT_VERSION` 同 Steam build 對齊；舊 client 收到更新提示。
- [ ] 客服資料：privacy policy URL、support email、ban 申訴方法。

### E. 參考

**本 repo：**
- `scripts/simulation.gd`（`start_match`、`step`、`apply_action`、`is_visible_to`、`drain_events`、事件類型）
- `scripts/game_data.gd`（`FACTIONS`、`AI_PLAN`、`ALL_CARD_IDS`、`CHEST_TOWER_WEIGHT`、`CARDS_PER_CHEST`、`CHESTS_PER_MATCH`、`DECK_SIZE`、`MAX_STARS`、`action_message`）
- `scripts/meta.gd`（`PROFILE_VERSION`、inventory shape、`split_payment`、`star_up`、`open_chest`、`pick_weighted`、`award_chest`）
- `scripts/main.gd`（`_start_match`、`_run_ai`、`_human_action`、`_show_result`、`_process_events`）
- `scripts/battle_view.gd`（`draw_world`、`sim.state`／`is_visible_to`／`can_place`／`tower_range`／`aim_target`）
- `scripts/ai.gd`（`GameAI.decide`）
- `export_presets.cfg`、`README.md`、`docs/v0.4-architecture-monster-tiers.md`

**Steamworks 文件（已下載到 `/tmp/steamtxt` 查閱）：**
- User Authentication and Ownership／Session Tickets（`GetAuthTicketForWebApi`、`GetTicketForWebApiResponse_t`、`AuthenticateUserTicket`）
- Steam Game Servers／Dedicated Servers（`LogOn`、anonymous logon、GSLT、`SetDedicatedServer`）
- Steam Datagram Relay／Steam Networking（`CreateListenSocketP2P`、`ConnectP2P`、hosted dedicated server、`SDR_*` 環境變數）
- Steam Inventory Service（server-less vs trusted server）
- Steam Microtransactions（`InitTxn`／`FinalizeTxn`／`GetUserInfo`／`GetReport`、fraud／chargeback）
- Steam Game Bans（`ICheatReportingService/RequestPlayerGameBan`、Manage Signing）
- Steam Leaderboards（Writes: Trusted）、Steam Cloud、Steam Lobby／Matchmaking & Invites
- Anti-Cheat and Game Bans（Valve 最佳實踐：server authority、唔好送多餘狀態）

**Godot／GodotSteam：**
- Godot 4 dedicated server export（Export Mode: Export as dedicated server、`dedicated_server` feature tag、strip visuals）
- GodotSteam Networking Sockets（`createListenSocketP2P`、`connectP2P`、`initRelayNetworkAccess`、`SteamServer` server build）
- Edgegap 範例（以 Steam auth／advertising＋ENet 做 hosting 嘅參考模式）





