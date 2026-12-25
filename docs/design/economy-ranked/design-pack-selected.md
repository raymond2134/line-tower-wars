# Design Pack 補篇 — Raymond 已選方向（C5-C 每日／每週任、C6-C 裝飾為主）

- 日期：2026-12-24｜專案：line-tower-wars（基準 v0.9.0）
- 狀態：**方向已拍板，已實作**（2026-12-24；v4 存檔；`scripts/main.gd`／`meta.gd`／`game_data.gd`）。本檔補寫 C5-C／C6-C 嘅完整規格；其餘 14 項跟 `design-pack.md` §6 預設。主文件 `design-pack.md`、`design-pack-ranked.md` 原文保留，凡同本檔衝突以本檔為準。
- 相關：`brief.md`、`design-pack.md`、`design-pack-ranked.md`、`design-pack-directions.md`

## 0. 已選方向一覽（Raymond，2026-12-24）

| 題 | 選擇 | 說明 |
|---|---|---|
| C1 銀幣雙軌 | **A 全雙軌線性** | 解鎖＋每星一步都收銀幣（跟 A2） |
| C2 銀幣來源 | **A 名次＋開箱 +20** | 150／100／60／40；每箱 +20（跟 A4） |
| C3 聯賽形態 | **A 分數＋5 大段×3 小段＋軟重置**（Raymond 寫「分數+段位」） | 跟 B1–B8 |
| C4 軟重置 | **40%** | 沿用預設（跟 B5） |
| C5 任務 | **C 每日／每週任務**（偏離文件推薦 A） | 見本檔 §2 |
| C6 寶石定位 | **C 裝飾為主**（偏離文件推薦 A） | 見本檔 §3；裝飾由 Phase 2 提前到 Phase 1，全做 |

其餘 §6 待拍板 14 項全部跟文件預設：改名「資金」、保留「金庫塔」、新檔銀幣 0、舊檔送 3,000 銀幣＋追溯里程碑＋4 狀態成就、成本 ×1.0、軟重置 40%、單一模式、每日遞減 12／24、獎勵自動派、傳奇前 10% 加碼、全 5★ 後每抽 +5 寶石、商店 B 鍵 modal＋詳情寶石補片＋寶石確認。

**設計取捨註記（C5-C）**：文件原本推薦「v1 冇任務」係怕 FOMO／登入壓力。既然 Raymond 揀 C 每日／每週任，以下用「低壓版」實作去減風險：
1. 全部**手動領取**、**冇過期罰則**（未領就只係重置後重新嚟，唔扣嘢）；
2. 指標全部係正常遊玩自然累積（打場、頭 3、開箱、升星），唔要求特定卡／特定模式；
3. 獎勵以銀幣為主、寶石少量（每日 120 銀＋15 寶、每週 700 銀＋60 寶），唔取代里程碑／成就／聯賽嘅寶石地位；
4. 唔設登入連續獎勵、唔設「今日唔打就懲罰」。

**設計取捨註記（C6-C）**：C6-C 令寶石主要流向外觀。為免「F2P 玩家冇感覺」，保留原有加速用途（寶箱／指定碎片／銀幣兌換）為商店第三行；裝飾做齊 6 件（2 頭像框、2 收藏底色、2 銀幣稱號）＋聯賽自動稱號 2 個，全部 Phase 1 可買、可裝備。

---

## 1. 任務（C5-C）

### 1.1 任務表

**每日 3 個（本地時間 00:00 換日重置）**

| id | 名 | 指標 | 目標 | 銀幣 | 寶石 | 描述 |
|---|---|---|---|---|---|---|
| `d_play` | 熱身 | `matches` | 2 | 50 | 5 | 完成 2 場對局（棄權唔計） |
| `d_podium` | 上頒獎台 | `podiums` | 1 | 40 | 6 | 任一對局入頭 3 名 |
| `d_chest` | 開箱手氣 | `chests_opened` | 2 | 30 | 4 | 打開 2 個寶箱 |

每日合計：**120 銀幣＋15 寶石**（＝約 1.1 場銀幣收入＋0.6 個寶箱價）。

**每週 3 個（本地時間逢週一 00:00 重置；`week` 存該週週一日期）**

| id | 名 | 指標 | 目標 | 銀幣 | 寶石 | 描述 |
|---|---|---|---|---|---|---|
| `w_play` | 每週活躍 | `matches` | 12 | 300 | 25 | 本週完成 12 場對局（棄權唔計） |
| `w_win` | 每週冠軍 | `wins` | 3 | 250 | 20 | 本週第 1 名 3 次 |
| `w_star` | 穩步成長 | `star_ups` | 3 | 150 | 15 | 本週升星 3 次 |

每週合計：**700 銀幣＋60 寶石**（＝約 6.6 場銀幣收入＋1.5 個寶箱價）。

- 指標口徑：`matches`＝完成對局（非棄權）；`podiums`＝名次 ≤3；`wins`＝名次 1；`chests_opened`＝`open_chest()` 成功次數；`star_ups`＝成功升星次數。
- 7 日全清：每日 840＋每週 700＝**1,540 銀幣＋165 寶石／週**。全期寶石由約 1,254 增至約 3,400（以 3.7 個月計）；仍然買唔起全收集（全買鑽片 ≈ −15% 箱），維持「唔可以靠寶石跳過曲線」。裝飾全部買齊＝840 寶石＋8,000 銀幣（後期收水）。

### 1.2 重置與領取規則

- 狀態存 `missions`：`{"day":"YYYY-MM-DD","daily":{id:{progress,claimed}},"week":"YYYY-MM-DD","weekly":{id:{progress,claimed}}}`。
- `refresh_missions()`（`meta.gd`）：
  - `day != 今日` → 重建 `daily`（全部 `progress:0, claimed:false`），`day = 今日`；
  - `week != 本週週一日期` → 重建 `weekly`，`week = 週一日期`。
  - 缺 id／壞值 → 補默認；`progress` clamp 0..goal。
- 觸發時機：`load_profile()` 後、`_apply_match()` 內、`open_chest()` 內、`star_up()` 內、開任務頁時、開主選單時（只係字串比較，成本好低）。
- 進度累加：`meta._mission_add(stat, n)` 對 daily＋weekly 同時加（只加未 claimed 或已 claimed 都照加，進度只向上升，clamp 到 goal）。
  - `_apply_match(rank, forfeit)`：非棄權 → `matches +1`；`rank <= 3` → `podiums +1`；`rank == 1` → `wins +1`。棄權唔加任何 mission 進度（但聯賽照計）。
  - `open_chest()` 成功 → `chests_opened +1`（每箱一次）。
  - `star_up()` 成功 → `star_ups +1`。
- 領取：`meta.claim_mission(period, id) -> Dictionary` 回 `{ok:bool, reason:""|"unknown"|"not_done"|"claimed", silver:int, gems:int}`。成功：`silver += reward`、`gems += reward`、`stats.silver_earned += silver`、`stats.gems_earned += gems`、`claimed = true`、一次 `save_profile()`。
- 冇過期補償、冇一鍵全領（3 行手動點），冇紅點強迫。主選單「任務」掣可顯示可領數（`meta.claimable_missions()` 回傳 int）。

### 1.3 任務 UI（`overlay = "missions"`）

- 主選單新掣：`Rect2(640,794,320,52)`，字「任務（T）」；有可領時字尾加「 · 可領 N」；樣式同 help 掣。原 y880 底部提示唔變（794+52=846 < 880）。
- 按鍵：主選單無 modal 時 `T` → `_open_missions()`；`overlay="missions"` 時：`Q`／`E` 或 `←`／`→` 切換每日／每週分頁、`1`／`2`／`3` 領取對應任務、`Esc` 關；滑鼠點 tab／領取掣。
- 面板：scrim 0.80；`Rect2(320,110,960,680)`（同商店），`COL_PANEL`，頂 4px accent bar `COL_UNLOCK`。
  - 標題 `(348,158,26)` `COL_GOLD`「任務」；餘額 right 1252 baseline 158（銀幣＋寶石 icon＋數字）；關閉 `Rect2(1228,128,32,32)` ×。
  - 分頁：每日 `Rect2(348,180,160,40)`、每週 `Rect2(520,180,160,40)`；選中：底色 `#8a6a25`＋`COL_GOLD` 2px 邊、字 `#fff4d6`；未選：`#3a4358`＋字 `COL_TEXT`。右邊重置註 right 1252 baseline 206，12px muted：每日「本地時間 00:00 重置」／每週「本地時間逢週一 00:00 重置」。
  - 任務列 3 行：`Rect2(348, 232 + i×136, 904, 120)`，底色 `#111a2c`／`COL_PANEL_LIGHT` 隔行，邊 `COL_BORDER` 1px；可領列邊 `COL_GOLD` 1.2px。
    - 名 `(x+20, y+34, 17)` `COL_TEXT`；描述 `(x+20, y+58, 12)` muted。
    - 進度條 `Rect2(x+20, y+76, 560, 10)`：底 `#0b1324`、填 `COL_UNLOCK`（完成填 `COL_GOLD`）。
    - 進度字 right `(x+596, y+86)` 12px：`{progress}／{goal}`。
    - 獎勵 chips：`(x+620, y+22)` 起 —— 銀幣 icon＋`+50 銀幣`（13px `#c7d2e0`）；其右 `+5 寶石`（13px `#8be9fd`，菱形 icon）。
    - 掣 `Rect2(x+760, y+66, 124, 38)`：可領 →「領取」金底 `#8a6a25` 邊 `COL_GOLD` 字 `#fff4d6`；已領 →「已領取」disabled；未完成 →「未完成」disabled。
  - 底部提示 `(348,762,12)` muted：`1／2／3 領取 · Q／E 或 ←／→ 切換每日／每週 · Esc 關`。
- 結算 overlay 唔加任務行（保持 R6 版面）。

### 1.4 存檔同指標

- `stats` 新增 `star_ups`、`unlocks`（累計，唔重置；每日／每週進度用 `missions` 獨立存，唔靠 stats 差值）。
- 任務進度喺 `missions`；`_normalize_v4` 補齊缺欄。

---

## 2. 裝飾（C6-C）

### 2.1 裝飾清單（Phase 1 全部可買、可裝備）

| id | 類型 | 名 | 價 | 貨幣 | 副標 | 視覺 |
|---|---|---|---|---|---|---|
| `frame_gold` | 頭像框 | 金環 | 120 | 寶石 | 頭像框 · 聯賽榜你嘅頭像外環 | 玩家頭像外圈金色雙環 |
| `frame_frost` | 頭像框 | 霜環 | 180 | 寶石 | 頭像框 · 聯賽榜你嘅頭像外環 | 玩家頭像外圈冰藍光環 |
| `theme_night` | 收藏底色 | 夜幕 | 240 | 寶石 | 收藏底色 · 收藏頁背景 | 收藏頁背景換深夜藍紫漸層色 |
| `theme_dawn` | 收藏底色 | 晨曦 | 260 | 寶石 | 收藏底色 · 收藏頁背景 | 收藏頁背景換暖晨曦色 |
| `title_master` | 稱號 | 塔主 | 3,000 | 銀幣 | 稱號 · 主選單顯示 | 主選單頂部稱號 pill |
| `title_veteran` | 稱號 | 百戰 | 5,000 | 銀幣 | 稱號 · 主選單顯示 | 同上 |
| `title_league_general` | 稱號 | 統帥 | —（聯賽自動） | — | 統帥段位賽季獎自動送 | 同上 |
| `title_league_legend` | 稱號 | 傳奇 | —（聯賽自動） | — | 傳奇段位賽季獎自動送 | 同上 |

- 收藏底色原文件「夜幕 300 寶石」改為 240；新增「霜環 180」「晨曦 260」；銀幣稱號保留塔主 3,000／百戰 5,000。裝飾總價：840 寶石＋8,000 銀幣。
- 稱號顯示：主選單左上標題下方 `(68, 118)` 畫 pill：`稱號 · {名}`；冇裝備就唔畫。聯賽頁左面板段位大名上方唔加（免擠）；角色名唔改。

### 2.2 商店 modal 版面（取代 `design-pack-ranked.md` R4 嘅格表）

面板 `Rect2(320,110,960,680)`、標題／餘額／關閉／提示座標不變。3×3 格 `Rect2(348+c×304, 186+r×158, 284, 140)`：

| 格 | id | 內容 |
|---|---|---|
| (0,0) | `frame_gold` | 頭像框「金環」120 寶石 |
| (1,0) | `frame_frost` | 頭像框「霜環」180 寶石 |
| (2,0) | `theme_night` | 收藏底色「夜幕」240 寶石 |
| (0,1) | `theme_dawn` | 收藏底色「晨曦」260 寶石 |
| (1,1) | `title_master` | 稱號「塔主」3,000 銀幣 |
| (2,1) | `title_veteran` | 稱號「百戰」5,000 銀幣 |
| (0,2) | `chest` | 寶箱 ×1 · 40 寶石（全 5★ 隱藏，顯示灰格「已售罄」） |
| (1,2) | `silver_250` | 銀幣 250 · 10 寶石 |
| (2,2) | `silver_1250` | 銀幣 1,250 · 50 寶石 |

- 格內容：名 `(x+16,y+34,15)`；價 `(x+16,y+64,14)`（配 icon）；副 `(x+16,y+88,11)` muted；掣 `Rect2(x+16,y+96,252,32)`。
- 掣字：
  - 未擁有：`買（120 寶石）`／`買（3,000 銀幣）`；唔夠：`寶石不足`／`銀幣不足` disabled（點 disabled → toast＋error 聲）。
  - 已擁有（裝飾）：未裝備 → `裝備`（金底）；已裝備 → `已裝備`（disabled 樣式，但點擊可「卸下」？預設：點擊已裝備掣＝toast「已裝備」；卸下用 T 切換稱號／再點其他同類裝飾取代）。統一：已裝備掣字 `已裝備`，點擊 toast；換裝揀另一件即可。
  - 已擁有稱號：`裝備`／`已裝備`。
  - `chest` 全 5★：灰格＋「已售罄」badge，導覽跳過。
- 格下裝備條（新）：`Rect2(348, 682, 904, 44)`，底 `#0f1626`、邊 `#22304a`：
  - 左 `(364, 710, 12)` muted：`目前稱號`；中 `(450, 710, 13)`：`{名}`（冇 →「無」）；
  - 右 `Rect2(1080, 688, 156, 32)`：「切換稱號（T）」掣；點擊或 `T` 逐個循環 `[無] + 已擁有稱號`（依 `cosmetics.titles` 次序），並即時 `equip_cosmetic`＋save。
  - 提示行 `(348,762,12)` 改：`↑↓←→ 揀 · Enter 揀／買 · T 切換稱號 · Esc 關`。
- 已裝備嘅頭像框／底色喺格內名右邊加小字「已裝備」（`COL_GOOD`, 11px）。

### 2.3 購買／裝備 API（`meta.gd`）

- `cosmetics = {"titles":[], "owned":[], "equipped":{"title":"","frame":"","theme":""}}`。
- `owns_cosmetic(id)`：`owned.has(id)`（titles 子集同步加入 owned）。
- `equipped_cosmetic(slot)`：回 equipped[slot]。
- `buy_cosmetic(id) -> {ok, reason:""|"unknown"|"owned"|"gems"|"silver", short:int}`：查 `GameData.COSMETICS[id]`；`price < 0` → unknown（非賣品）；已擁有 → owned；貨幣唔夠 → reason＋short；成功扣款、加 `owned`（type title → 同時加 `titles`）、自動裝備去對應 slot、`save_profile()`。
- `equip_cosmetic(id) -> bool`：`id == ""` → 卸下；否則要 `owned`；按 type 寫 `equipped[type] = id`；save。
- `cycle_title() -> String`：`[""] + titles` 入面搵目前稱號下一個（循環）；`equip_cosmetic`；回傳新 id。
- 聯賽結算派稱號：`grants_title(id)` → 加入 `owned`＋`titles`（唔重複）；如果目前 `equipped.title == ""` → 自動裝備。
- 寶石確認窗（R5）用於全部購買：`gem_confirm_kind ∈ {"chest","shard","silver","cosmetic","title"}`（`title` 保留俾銀幣稱號；`cosmetic` 俾寶石裝飾）。價錢／餘額行跟 R5；銀幣價顯示 `−3,000 銀幣`／`剩 2,000 銀幣`／`差 N 銀幣`。確認成功即扣款＋toast（例：`已購買 頭像框「金環」`、`已裝備 稱號「塔主」`）。
- 已擁有裝飾唔開確認窗。

### 2.4 視覺

- 頭像框（聯賽榜玩家列）：頭像圓 r 16（原 r 12）；`frame_gold`：外圈 `#ffd166` 2.5px＋`#fff4d6` 1px 內環；`frame_frost`：外圈 `#8be9fd` 2.5px＋外發光圈 alpha 0.3。幽靈冇框。冇裝扮都將玩家頭像改畫 r 16（統一）。
- 收藏底色：`_draw_collection()` 背景 ── `theme_night`：`#10132a` 底＋`#1a1f44` 頂部 160px 淡帶；`theme_dawn`：`#2a1f1a` 底＋`#4a2f1e` 頂部 160px 淡帶。其他 collection 元素唔變（文字對比：`COL_TEXT`／`#a9b6cf` 仍可讀）。
- 稱號：主選單 `(68, 118)`（標題下方）畫 pill：底 `#1c2942`、邊 `COL_GOLD` 1px、字 12px `COL_GOLD`「稱號 · 塔主」。
- 裝備即時反映（下次重畫）。

### 2.5 規則／HELP 文字

`HELP_TEXTS`、收藏規則（`_draw_collection_rules`）加：銀幣、寶石、聯賽、任務各一段；`_draw_collection_rules` 原本已有「開箱」段加「每箱 +20 銀幣」；解鎖／升星段加銀幣成本一句。如果 680×700 唔夠位 → 用現有自動縮字機制；仍唔夠就刪「升星同局內等級」長段嘅括號細節（實作時以截圖無截字為準）。

---

## 3. 對主文件／分冊嘅修訂

| 位置 | 原本 | 本檔取代 |
|---|---|---|
| `design-pack.md` §0 第 1 點 | 「v1 冇每日／每週任務；寶石＝加速＋指定碎片＋裝飾」 | C5-C 每日／每週任；C6-C 裝飾為主（Phase 1 全做） |
| `design-pack.md` §1.1 #3 | 「建議 v1 唔做每日任務」 | 已選 C5-C；低壓版見本檔 §1 |
| `design-pack.md` §5 C5／C6 | 推薦 A／A | 已選 C；§2／§3 |
| `design-pack.md` §6 #9 | 預設 v1 冇 | 已選 C（低壓版） |
| `design-pack.md` §6 #13 | 預設 Phase 2 | 已選 C：Phase 1 全做裝飾（6 件＋2 聯賽稱號） |
| `design-pack.md` §3 A5 裝飾列 | 金環 200、夜幕 300、塔主 5,000、百戰 8,000；Phase 2 | 本檔 §2.1：金環 120、霜環 180、夜幕 240、晨曦 260、塔主 3,000、百戰 5,000；League 稱號自動送 |
| `design-pack-ranked.md` R4 格表 | 3／2／2 格；Phase 1 裝飾灰 | 本檔 §2.2：3×3 裝飾為主；格下裝備條 |
| `design-pack-ranked.md` R8 schema | 冇 missions；stats 6 鍵 | 加 `missions`；stats 加 `star_ups`／`unlocks` |
| `design-pack-ranked.md` R5 kind | `chest,shard,silver,title` | 加 `"cosmetic"`（title 保留銀幣稱號） |
| `design-pack-directions.md` D4 #13 | 商店 7 格、裝飾灰 | 本檔 §2.2；#9 等任務新增驗收見下 |

## 4. 新增驗收（C5-C／C6-C）

29. 任務：新檔每日 3 個進度 0；完成 2 場（非棄權）→ `d_play` 可領；頭 3 → `d_podium`；開 2 箱 → `d_chest`；領取後 `silver +50/gems +5` 且 `claimed=true`，重複領取 fail。
30. 任務重置：`day` 唔同 → 每日 3 個清零、`claimed=false`；`week` 唔同（跨週一）→ 每週 3 個清零；棄權唔加 `matches`；升星成功先加 `star_ups`。
31. 任務 UI：主選單 `T` 開、Q／E 切分頁、1／2／3 領取、Esc 關；結算 overlay 冇多行；截圖文字冇截。
32. 裝飾：商店 9 格；買金環扣 120 寶石＋自動裝備，聯賽玩家頭像顯示金環；買夜幕切換收藏底色；買塔主扣 3,000 銀幣＋主選單顯示稱號 pill；T 循環已擁有稱號；聯賽傳奇稱號自動入 `titles` 並可裝備。
33. 裝飾確認：寶石／銀幣唔夠 → 掣 disabled＋`差 N`；已擁有 → `裝備`／`已裝備`；買寶箱仍 +1 箱（扣 40 寶石），全 5★ 顯示「已售罄」。
34. 經濟：`cosmetics.owned`／`titles` 唔重複；卸下（`equip_cosmetic("")`）後主選單唔畫 pill；存檔 v4 重載裝飾、裝備、任務、聯賽齊全。
