# Line Tower Wars 線上即時對戰 — 部署需求清單

> 狀態：**規劃（部分實作）**；v1.0.0 已完成 Slice 1（direct-connect 權威 dedicated server + client，見 `docs/slice1-run.md`）；配對後端、帳號／存檔上雲、Steam 整合仍未實作。基於 `docs/online-architecture.md`（2026-12-24 草案）。
> 用途：上線前要準備齊嘅機器、軟件、帳號、網絡、密鑰同流程。實作範圍同驗收見 `online-architecture.md` §10 里程碑。

## 0. 前提

- 4 個座位（紅／藍／綠／橙），真人唔夠由 AI 補位，維持 15 分鐘正規＋1 分鐘加時 FFA（加時停止所有操作：派怪、起塔、升級、拆除、升怪，並停基礎波）。
- 權威模型：**1 場對局 = 1 個 headless Godot Linux process（Docker worker）**，由中央後端配對同結算。
- 平台：Steam（Windows＋Linux client）；v1 唔賣嘢、唔做交易／MTX，所以唔使金流設施。
- **v1.0.0 已有** `server/` 權威 GameServer、`scripts/net/` client 連線層、direct-connect 入口（`--connect=`／主選單「連線測試」）同「Linux Dedicated Server」export preset；**未有** FastAPI／Postgres／Redis 後端、Steam 整合、配對同帳號系統——呢啲係部署前必須先起嘅交付物（見 §12）。

## 1. 必備組件

| 組件 | 跑乜 | 對外暴露 | MVP 需要？ |
| --- | --- | --- | --- |
| Reverse proxy | Caddy（自動 TLS）或 Nginx | 443 TCP public | 要 |
| Backend API | FastAPI + Uvicorn（2 workers） | 只經 proxy | 要 |
| PostgreSQL 16 | 帳號、存檔、物品、對局、ledger | 只 private network | 要 |
| Redis 7 | 配對 queue、rate limit、短 cache | 只 private network | 要 |
| Node agent | 管理 Docker worker 生命週期、allocation | 只 private／mTLS | 要 |
| Game node + worker | 每場一個 container：headless Godot dedicated build | UDP（ENet MVP）或只靠 SDR relay | 要 |
| 物件儲存 | action log／replay、備份 | 內部 | 起步可用本機 disk，日後 S3-compatible |
| 監控／log | Prometheus + 集中 log（JSON stdout） | 內部 | 要（至少 alerts＋log retention） |
| Steamworks | 登入 ticket、Lobby、SDR、Game Bans、Cloud 等 | 外部 SaaS | 要 |

## 2. 伺服器硬件（起步）

| 機器 | 建議規格 | 備註 |
| --- | --- | --- |
| Backend VPS | 2 vCPU／4GB RAM／40–80GB SSD／1 公開 IPv4 | 香港／新加坡／東京，視玩家分佈 |
| Game node VPS | 4 vCPU／8GB RAM／1 公開 IPv4（ENet）／充足流量 | 實際 `MAX_SLOTS` 要 benchmark 定 |
| MVP 合併 | 一部 4 vCPU／8GB VPS 同時跑 backend + game node | 用 Docker network 隔離；worker 掂唔到 DB／Redis 密碼 |

- **GPU：伺服器唔需要**。Dedicated build 係 headless（`dedicated_server` feature、strip visuals、冇貼圖／渲染），只跑 CPU 上嘅 GDScript 模擬；普通冇 GPU 嘅 VPS 完全冇問題。玩家 client 先用顯示卡，但隻 game 係 2D、GL Compatibility，內顯已經夠。
- **容量估算（未實測）**：GDScript 30Hz + 每場最多 ~200 隻怪，保守當 **5–10 場／vCPU**；先 benchmark 再定 `MAX_SLOTS`，每 worker 設 `--cpus`／`--memory`。
- **每場 CPU／記憶體**：記憶體 < 100MB／worker；CPU 以實測為準。
- **頻寬**：MVP full snapshot 約 0.5–1.2 Mbps／玩家下載，4 人一場伺服器上載約 2–5 Mbps；16 分鐘場（15 分鐘正規＋1 分鐘加時）每位玩家約 55–90MB（一場約 220–360MB）。1TB 月流量大約夠 3,000–5,000 場。M2／M4 做 delta／降頻後目標 < 200 kbps。
- **磁碟**：DB 細；replay（action log JSONL 壓縮）每場很細，但保留 90 日要預空間。
- **伸縮**：玩家多先拆 backend／game node 兩部機，再開多個 agent；有規模先考慮 Agones／Edgegap 或多 region，唔使一開始上 K8s。

## 3. 軟件與版本

| 層 | 軟件／版本 |
| --- | --- |
| OS | Ubuntu 24.04 LTS（或同級 Linux） |
| Container | Docker Engine 27+、Docker Compose v2 |
| 遊戲伺服器 | Godot **4.8** Linux export templates＋Dedicated Server preset（`dedicated_server=true`、strip visuals、排除 `tests/*`、`docs/*`、`screenshots/*`） |
| 後端 | Python 3.12、FastAPI、Uvicorn、SQLAlchemy 2.0 + Alembic、httpx、cryptography、pytest |
| DB／Cache | PostgreSQL 16、Redis 7 |
| Proxy | Caddy 2（或 Nginx） |
| Steam | GodotSteam（client）＋GodotSteam **Server** add-on（dedicated build，M3；版本鎖定） |
| 觀察 | Prometheus、log 收集（最少保留 7–30 日）；可選 Grafana |
| CI | Linux runner：Godot headless tests、Docker build、Python tests |

## 4. 網域、埠、防火牆

| 用途 | 協定／埠 | 對外？ |
| --- | --- | --- |
| 玩家 API（auth／queue／inventory） | HTTPS 443（Caddy 自動 TLS、HSTS） | 是 |
| ACME／HTTP 轉址 | TCP 80 | 是 |
| 對局連線（ENet MVP） | UDP，例如 27015–27100（或每 worker virtual port） | 是（只 game node） |
| 對局連線（M3 SDR） | 出站至 Steam relay，唔使開入站 UDP | 否 |
| SSH 管理 | TCP 22，只限 admin IP／VPN＋key | 受限制 |
| Backend→agent internal API | private IP／mTLS 或 shared secret HMAC | 否 |
| Backend→worker callback | HTTPS 出站 | 否 |
| PostgreSQL 5432／Redis 6379 | 只 private network／Docker network | 否 |

- 需要：1 個 domain（例如 `api.<domain>`）、DNS、region 端點（`/v1/regions` 回 ping endpoint）。
- ENet 直接對外要有 DDoS 防護／供應商清洗，或提早轉 SDR。
- 冇 debug endpoint、Godot remote inspector、`--remote-debug` 喺 prod。

## 5. 外部帳號、權限與審批

| 項目 | 要準備 | 備註 |
| --- | --- | --- |
| Steamworks Partner | Steam Direct（US$100 一個 App，一次性）→ 新 **AppID**（或現有 app） | 最早搞，有 lead time |
| Steam Web API key | Publisher key，只放後端 secret manager，必要時限 IP | 用嚟 `AuthenticateUserTicket` |
| Steam 功能開啟 | Lobby／邀請、Cloud（只同步設定）、Stats／Achievements／Leaderboards（如有）、Game Bans「Manage Signing」 | Game Ban 權限只俾最少人 |
| SDR | 確認 app 有 SDR 權限；Simple P2P 可先用；**Hosted DC 要 Valve 批**（lead time 唔計入工期） | M1 期間就 email Valve 問 |
| Dedicated Server | v1 用 anonymous logon 就得；GSLT 可選（一個 running instance 一個 token） | `SetDedicatedServer(true)` 要喺 logon 前 |
| 測試 | Dev Comp／測試 AppID、Playtest branch、測試帳號 | 早期可用 mock auth（只限 dev） |
| 週邊 | VPS 帳號、domain、可選 S3-compatible 儲存、support email、privacy policy URL | Steam 商店頁要求標明線上多人 |

## 6. 密鑰、設定同規則同步

**Backend env**：`STEAM_APP_ID`、`STEAM_WEB_API_KEY`、`ED25519_PRIVATE_KEY`、`DATABASE_URL`、`REDIS_URL`、`NODE_AGENTS`（URL＋shared secret）、`REGION`、`REWARD_DAILY_CHEST_CAP`、`MIN_CLIENT_VERSION`、`MATCH_MAX_DURATION`、`ENV`。
**Worker env**：`LTR_CONFIG`（match.json）、`BACKEND_URL`、`LTR_SERVER_VERSION`；M3 SDR：`SDR_LISTEN_PORT`、`SDR_IP`、`SDR_POPID`、`SDR_PRIVATE_KEY`、`SDR_CERT`、`SDR_NETWORK_CONFIG`。

- secret 只放 secret manager／server 環境；`.env` 唔入 repo；log 唔 print secret／token／seed。
- Ed25519 簽 join token；backend 支援新舊 public key 並存以便 rotate；Steam key／SDR key 要有 rotate 流程。
- **規則單一來源**：`scripts/game_data.gd` → `tools/export_rules.gd` 產生 `backend/rules/rules.json`；CI `git diff --exit-code` 驗同步；握手比 `rules_hash`；後端同 server 一齊 deploy。
- 環境：dev（docker compose＋mock Steam）、staging（同 prod 架構細機、真 AppID）、prod。

## 7. 資料、備份、保留

- PostgreSQL：每日全量＋WAL／managed PITR；**每週做 restore 演練**；備份加密。
- 物件儲存：replay 保留 90 日；log 保留 30 日（最少 7 日）；時間同 privacy policy 一致。
- 帳號刪除流程（軟刪＋grace period）＋ privacy policy。
- DB app user 最小權限（唔係 superuser）；DB／Redis 唔對外。
- Admin 工具另開 CLI／web，SSO／2FA，所有操作入 `audit_log`，唔經玩家 API。

## 8. 建置、CI、發布流程

- **CI 必須 block merge**：`test_sim`／`test_meta`／`test_ai`、protocol roundtrip＋malformed、visibility（隱藏資訊）、replay hash 一致性、rules parity、後端 unit（mock Steam）。
- **Nightly**：e2e（compose 全套＋4 bot 連真 server）、load test、fuzz、依賴 CVE scan。
- **Build 產物**：Windows client、Linux client、Linux Dedicated Server binary＋`ltr-server:<version>` Docker image（非 root、read-only rootfs）。
- **發布次序**：`rules.json` + backend + server image + client 一齊；出版前叫 agent **drain**（唔收新場、等現有場完，最多 16 分鐘（15 分鐘正規＋1 分鐘加時）＋結算）；唔容許唔同 `rules_hash`／`sim_version` 混場；低峰時段部署；要有 rollback plan。
- `MIN_CLIENT_VERSION` 同 Steam build 對齊，舊 client 顯示更新提示。

## 9. 監控、告警、Runbook

- **Metrics**：request count／latency／error、auth success／fail、queue size／wait、matches started／ended／voided、settlement latency／failures、invalid actions／rate_limited、disconnect／reconnect、worker CPU／memory／slots。
- **Alerts**：settlement backlog > 0 超過 5 分鐘；5xx > 1%；auth failure spike；agent unreachable／0 free slots；worker crash loop；replay hash mismatch；DB disk／backup failure。
- **Runbook**：結算卡住、server 全死（drain／重啟／void）、Steam API 掛（顯示維護，唔繞過）、封禁／申訴、backup restore 演練。

## 10. 安全檢查（部署前）

- [ ] TLS 1.2+／HSTS／自動續期；HTTP 轉 HTTPS。
- [ ] 冇 secret 入 repo／client／Docker image；`git grep` 掃 key。
- [ ] Postgres／Redis 唔對外；worker 冇 DB／Redis credential。
- [ ] 所有玩家 endpoint auth＋ownership check；admin 分開＋IP allowlist。
- [ ] 輸入大小限制、binary decode bounds check、JSON depth 保護。
- [ ] Rate limit（proxy＋app）；auth 失敗鎖 IP。
- [ ] Worker container：非 root、read-only rootfs、只出站去 backend＋必要 transport；image 掃 CVE。
- [ ] Prod 冇 debug／editor／remote inspector。
- [ ] 依賴版本鎖定＋定期更新；SDR 私鑰／GSLT 只喺 secret manager。
- [ ] Restore 演練過；retention 同 privacy policy 一致；Game Ban 有人工覆核。

## 11. 最小起步成本粗估

| 項目 | 估算 |
| --- | --- |
| MVP 合併 VPS（4 vCPU／8GB／1 IPv4） | ~US$25–60／月 |
| 額外 game node（4 vCPU／8GB） | ~US$25–50／月／部 |
| Domain | ~US$10–15／年 |
| TLS（Let's Encrypt） | 免費 |
| Steam Direct | US$100 一次性 |
| SDR | 免費（要有 Steam app） |
| 物件儲存／監控 | ~US$0–10／月（自架免費） |
| **合計起步** | **~US$30–70／月 ＋ US$100 一次性** |

## 12. 部署前 Go／No-Go（而家全部未做）

- [ ] Server 端 code：`Simulation` server 模式、snapshot／event 過濾（`is_visible_to`）、protocol、`GameServer`／`MatchSession`、AI 排程、replay。
- [ ] Dedicated Server export preset＋Linux dedicated binary 起到。
- [ ] Backend：DB schema／migrations、Steam auth、session、queue、matchmaking、allocator、node agent、結算、inventory、ledger、idempotency。
- [ ] Client 線上模式：登入、排隊、連線、重連＋AI 接管、結算 UI。
- [ ] Steam App／Web API key／Lobby／Game Bans／SDR 權限。
- [ ] 真機 benchmark：`MAX_SLOTS`、CPU／記憶體／snapshot 大小／頻寬。
- [ ] Load test 達標（例如起步機 ≥ 30–50 同時場，實測定）＋安全 review／fuzz。
- [ ] Backup restore 演練、privacy policy、客服／申訴流程。

## 13. 待拍板

| # | 決定 | 建議 |
| --- | --- | --- |
| D1 | 首發 region／VPS 供應商（香港／新加坡／東京） | 新加坡或香港；先做 ping 測試 |
| D3 | 傳輸次序 | ENet MVP → M3 SDR；M1 開始問 Valve |
| D4 | SDR 模式 | 先 Simple P2P；Hosted DC 批咗先升級 |
| — | MVP 一部機定 backend／game node 分開 | 一部 4 vCPU／8GB 起步，有玩家先拆 |
| — | 遊戲名稱／Steam AppID | 有現成 app 用現成，冇就開新 AppID |

---

## 附錄 A：整套線上後端（FastAPI + Postgres + Redis + Docker）配置清單

### A.1 主機規格

| 情況 | 建議 | 說明 |
| --- | --- | --- |
| 只跑後端（Caddy＋FastAPI＋Postgres＋Redis） | 2 vCPU／4GB RAM／40GB SSD | 夠 MVP；可加 2GB swap |
| 後端＋game node 同一部機 | 4 vCPU／8GB RAM／80GB SSD | 預留 1–2GB 俾 game worker |
| 之後拆機 | backend 2 vCPU／4GB；每個 game node 4 vCPU／8GB | agent 逐部加 |
| GPU | 唔需要 | 全部 CPU |

- OS：Ubuntu 24.04 LTS x86_64；1 個公開 IPv4；系統時鐘用 NTP（Steam ticket／token 時間敏感）。
- 硬碟用量：DB 好細，主要係 log、備份、replay；每日 pg_dump 保留 14 日。

### A.2 軟件版本

- Docker Engine 27+、Docker Compose plugin v2
- `postgres:16`、`redis:7-alpine`、`caddy:2`（容器）
- Backend image：Python 3.12 + FastAPI + Uvicorn（2 workers）+ SQLAlchemy 2.0 + Alembic + httpx + cryptography
- Game node（如同機）：Godot 4.8 Linux Dedicated Server binary，包成 `ltr-server:<version>` image
- 可選：Prometheus + Grafana + cAdvisor、node_exporter

### A.3 主機目錄佈局（建議 `/srv/ltr/`）

```
/srv/ltr/
├─ compose.yml
├─ .env                  # chmod 600，root:docker；唔入 repo
├─ backend/              # 或直接 pull image
├─ caddy/Caddyfile
├─ node_agent/
├─ rules/rules.json      # tools/export_rules.gd 產生
├─ data/pg/              # Postgres data（可用 named volume）
├─ data/redis/
├─ data/replays/
└─ backups/              # 每日 pg_dump
```

### A.4 Docker Compose 服務

| 服務 | Image | 對外埠 | Volume／設定 |
| --- | --- | --- | --- |
| caddy | caddy:2 | 80、443 TCP | Caddyfile、自動 TLS；反代去 backend:8000 |
| backend | ltr-backend:\<ver\> | 無（只 internal 8000） | `.env`、`rules.json`；healthcheck `/healthz`；restart unless-stopped |
| db | postgres:16 | 無（只 internal 5432） | pgdata volume；POSTGRES_DB/USER/PASSWORD；healthcheck `pg_isready` |
| redis | redis:7-alpine | 無（只 internal 6379） | AOF everysec；`maxmemory 256mb`；可設 requirepass |
| node_agent（如同機） | ltr-agent:\<ver\> | 無（internal 9000） | 掛 Docker socket 或專用權限；`MAX_SLOTS` |
| prometheus／grafana（可選） | 官方 image | 無 | 只內部／SSH tunnel 睇 |

- Docker networks：`edge`（caddy↔backend）、`internal`（backend↔db／redis，**db／redis 唔入 edge**）、`game-net`（agent↔worker）。worker 唔可以掂 db／redis。
- Docker log 設定：`json-file`，`max-size=10m`，`max-file=5`。
- 全部服務 `restart: unless-stopped`；開機自動起（systemd docker.service enabled）。

### A.5 埠與防火牆（UFW／雲安全組）

| 方向 | 埠 | 規則 |
| --- | --- | --- |
| 入站 | 80/TCP、443/TCP | 公開（Caddy／ACME） |
| 入站 | UDP 27015–27100（或所選範圍） | 只 game node；同機就要開 |
| 入站 | 22/TCP | 只 admin IP／VPN；key-only，停用密碼登入 |
| 入站 | 8000、5432、6379、9000 | **一律唔開**（只 Docker internal） |
| 出站 | 443/TCP（HTTPS） | 去 Steam Web API、worker callback、更新套件 |
| 出站 | UDP | SDR relay（M3）；ENet 模式下 worker 應答 client 唔使特別規則 |

- 需要：domain（如 `api.<domain>`）A record 指去 VPS IP；DNS 生效先好開 Caddy。
- SSH：建非 root 用戶 `deploy`（docker 群組／sudo），root 禁止 SSH；可加 fail2ban、unattended-upgrades。

### A.6 環境變數（`.env`，prod）

```
ENV=prod
REGION=asia-sg
DATABASE_URL=postgresql+asyncpg://ltr:<strong-pass>@db:5432/ltr
REDIS_URL=redis://:<redis-pass>@redis:6379/0
STEAM_APP_ID=<appid>
STEAM_WEB_API_KEY=<publisher key>
STEAM_AUTH_MOCK=0
ED25519_PRIVATE_KEY=<private key（sign join token）>
NODE_AGENTS=[{"url":"http://node-agent:9000","secret":"..."}]
REWARD_DAILY_CHEST_CAP=10
MIN_CLIENT_VERSION=<client build>
MATCH_MAX_DURATION=960
LOG_LEVEL=info
```

- 生成 secrets：密碼／HMAC `openssl rand -hex 32`；Ed25519 `openssl genpkey -algorithm ED25519`（public key 放入 game server config，支援新舊並存 rotate）。
- `.env` 權限 600；唔入 git、唔入 image、唔 print log；離線備份一份。
- 資料庫初始化：首次 `alembic upgrade head`；app DB 用戶非 superuser、只擁有自己 database。

### A.7 備份、監控、維運

- 每日 `pg_dump` 壓縮入 `/srv/ltr/backups/`，保留 14 日；每週 restore 演練；有需要再同步去 object storage。
- Redis 可重建（AOF 只係減痛），唔使當權威資料。
- 健康檢查：`/healthz`（process 生）、`/readyz`（DB＋Redis 通）；Docker healthcheck 用。
- Metrics：FastAPI request／latency／5xx、queue size、match started／ended／voided、settlement failures；警報：5xx > 1%、settlement backlog > 5 分鐘、DB disk／備份失敗。
- Log：JSON structured，唔好 log token／ticket／seed；保留 30 日。
- Runbook：結算卡住、DB 重啟、Steam API 掛顯示維護、restore 演練。

### A.8 部署前要向外部攞／搞掂

- [ ] 域名＋DNS A record（Caddy 自動 TLS 要用）
- [ ] Steam AppID、Web API publisher key（Steamworks 後台建立，只放後端 secret）
- [ ] Steam 權限：Lobby、Game Bans「Manage Signing」、SDR（M3）
- [ ] VPS（Ubuntu 24.04、公開 IPv4）、SSH key
- [ ] privacy policy URL／support email（Steam 商店頁）
- [ ] 以上 `.env` 全部 secret 已生成

### A.9 而家 repo 仲未有嘅嘢（後端要寫）

- `backend/` 整包（FastAPI app、Dockerfile、Alembic migrations、API、結算／inventory／chest RNG）
- `node_agent/`、`server/`（GameServer、MatchSession）同 `ltr-server` Docker image
- `tools/export_rules.gd` → `backend/rules/rules.json`
- `compose.yml`（prod）、Caddyfile、備份 cron script

---

## 附錄 B：內部測試連線對戰（LAN／Tailscale／測試後端）

> 前提：v1.0.0 已完成 Slice 1（`server/`、`scripts/net/`、dedicated export preset、direct-connect 入口，見 `docs/slice1-run.md`）；測試階段**唔需要** Steam 同正式後端。以下 B 級別 1–3 可以直接用 Slice 1 binary 試；級別 4–5 要等 M1／M3 後端。

### B.1 測試方式（由易到難）

| 級別 | 場景 | 點做 | 要準備 |
| --- | --- | --- | --- |
| 1. 單機 | 一部機跑 1 個 headless server＋1 個 client（其餘 3 席 AI 補位） | server 聽 `127.0.0.1:7777` UDP（`--humans=1`）；client 用 `-- --connect=127.0.0.1:7777` 或主選單「連線測試」 | 已寫好 Slice 1；ENet 本機（多 client 房間／`--humans=4` 仍待驗證） |
| 2. 同一個 LAN | 一部機做 server，其餘機做 client | server 加 `--bind=0.0.0.0`（預設只 bind `127.0.0.1`）；client 連 `<server LAN IP>:7777`；**唔使改路由器** | 主機 firewall 開 UDP port（`ufw allow 7777:7796/udp`／Windows firewall 彈窗按允許）；Slice 1 已實測 1 client |
| 3. 唔同屋企（朋友） | server 喺屋企機，測試者喺外面 | server 加 `--bind=0.0.0.0`；兩邊裝 **Tailscale** 登入同一帳號，client 連 `100.x.x.x:7777`（經 tailnet 走 UDP） | Tailscale 兩邊安裝；唔使 port-forward |
| 4. 測試後端（M1） | 加埋 FastAPI＋Postgres＋Redis＋agent | 同一部測試機 `docker compose`；`ENV=dev`、`STEAM_AUTH_MOCK=1`；client 指去測試 backend URL | 測試機有 Docker；mock auth 只限 dev |
| 5. Steam 真測試（M3） | 真 Steam ticket、Lobby 邀請、SDR | Steam Dev Comp／測試 AppID（如 Spacewar 480）或自己 AppID；staging VPS | Steamworks 權限；正式 AppID 之前用測試帳號 |

- 內部測試**一律用權威 dedicated server**（唔好做 listen server／P2P），避免之後重寫。
- 冇公網 IP 又唔想 Tailscale：綁定 UDP port-forward＋DDNS 可以，但 NAT／防火牆問題多，唔建議做常規方案。
- 測試唔使用 prod secret／prod DB；用獨立 dev 設定同測試帳號。

### B.2 主機／網絡配置

- Game host：Linux（建議）或 Windows，跑 Linux dedicated binary（Windows 用 headless build 亦可）；固定 LAN IP 或 Tailscale IP。
- UDP 埠：預設 `7777`（每場一個 process 一個 port；可用 `--port=` 改）。
- Server config（Slice 1 用 CLI flags／可選 JSON）：`--bind=`、`--port=`、`--humans=0..4`、`--max-clients=`、`--time-limit=`、`--overtime=`、`--seed=`、`--ready-timeout=`、`--snapshot-hz=`、`--exit-delay=`、`--no-exit`、`--match-id=`、`--join-token=`、`--config=file.json`；未有 `rules_hash`／`backend_url`。
- Client 開發入口：`-- --connect=HOST:PORT`（或主選單「連線測試（localhost）」／`O`）；未有 join token／座位選擇 UI。
- 模擬線上環境：Linux 可用 `tc netem`（加 50–150ms RTT、1–2% 封包流失）；client 顯示 ping／連線狀態。

### B.3 內部測試檢查表

- [x] 1 人＋3 AI 補位打完整場；座位／陣營對應正確（Slice 1 已測）。
- [ ] 4 個真人打完整場（多 client 房間未實作／未驗證）。
- [ ] 斷線 15 秒後 AI 接管；重連即時收回座位。
- [ ] 每個 viewer 嘅 snapshot／event 都過濾隱形怪（第三方 client 封包／畫面冇）。
- [ ] `rules_hash` 唔夾被拒；非法 action、超頻 action 被拒（rate limit）。
- [ ] 完場結算只派一次（重複 call／重連唔會重複派箱）。
- [ ] Replay：action log 重播 `state_hash` 一致。
- [ ] 量度：snapshot 10Hz、大小 ~5–15KB、每玩家下載頻寬、RTT／顯示延遲。
- [ ] 16 分鐘完整場（15 分鐘正規＋1 分鐘加時）冇 crash／memory leak。

### B.4 建議次序

1. **M0／Slice 1 完成** → headless UI 連線測試（`test_ui_online.gd`）＋單機 server＋client 手動試。
2. **LAN**：兩三部機連同一個 server 手動打一場，收集 bug 同封包大小。
3. **Tailscale**：請 1–3 個朋友遠端試，測 jitter／斷線重連。
4. **M1 測試後端**：compose 起 mock Steam backend，行完整「登入→排隊→對局→結算」。
5. **M3 Steam 測試**：Dev Comp／Test AppID＋Lobby 邀請＋SDR，再上 staging／Playtest。
