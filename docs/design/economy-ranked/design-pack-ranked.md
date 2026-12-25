# Design Pack 分冊 — 聯賽 UI 幾何、存檔 v4、邊界案例

主文件：`design-pack.md`（§0–§11）。本分冊只寫實作需要嘅精確幾何、演算法次序、schema 同邊界案例。未寫明的字型／顏色一律跟 `ui-spec-v2.md`：Noto Sans TC、`COL_PANEL #131b2e`、`COL_PANEL_LIGHT #1c2942`、`COL_BORDER #2c3b5e`、`COL_TEXT #e8edf7`、`COL_MUTED #8a97b3`、`COL_GOLD #ffd166`、`COL_GOOD #7ee787`、`COL_BAD #ff6b6b`、`COL_UNLOCK #7dd3fc`、hover `#a5e6ff`；全部 `_draw()` 向量，唔加 bitmap。

## R1 主選單、貨幣 chip

| 元素 | Rect／座標 | 文字／樣式 |
|---|---|---|
| 聯賽掣 | `Rect2(640,666,320,52)` | 「聯賽（L）」，同 help 掣樣式 |
| 商店掣 | `Rect2(640,730,320,52)` | 「商店（B）」 |
| 銀幣 chip | `Rect2(1308,16,108,36)` | 圓形銀幣 icon（r 5，填充 `#c7d2e0`、邊 `#8a97b3`）＋數字右對齊 14px；千分位（`1,240`） |
| 寶石 chip | `Rect2(1424,16,108,36)` | 菱形 icon（8×8，`#8be9fd`）＋數字右對齊 14px |
| 底部提示 | `(24,880,13)` | `Enter／Space 開始　C 收藏　L 聯賽　B 商店　H 說明　M 靜音` |
| 按鍵 | 主選單、無 modal 時：`L` → `_open_league()`、`B` → `_open_shop()`；其餘畫面唔回應（同 C／H／M 一致）；`Esc` 由 modal 優先處理 | |

Chip 喺收藏頁如有空位同樣放右上（兩粒同座標）；聯賽頁、商店、結算 modal 各自顯示餘額，唔重複畫 chip。

## R2 聯賽頁（`SCREEN_LEAGUE := 4`）

狀態：`league_scroll: int`（0..26）、`league_return_screen`（由主選單入＝0）。

| 元素 | 座標／Rect | 備註 |
|---|---|---|
| 標題 | `(68,46,28)` `COL_GOLD` | 「聯賽」 |
| 副標 | `(68,74,13)` muted | `2026-12 賽季 · 剩 7 日 · 本地時間 1 號 00:00 結算`（`days_left = days_in_month − day + 1`，最少 1） |
| 返回 | `Rect2(1416,16,116,40)` | 「返回（Esc）」 |
| 開始對戰 | `Rect2(1196,12,212,48)` | 「開始對戰（Enter）」，主色；`Enter／Space` |
| 左面板 | `Rect2(68,96,440,724)` | `COL_PANEL`、`COL_BORDER` 2px；頂部 4px accent bar＝當前大段色 |
| 段位小標 | `(88,124,12)` muted | 「聯賽段位」 |
| 段位大名 | `(88,152,32)` 大段色 | `精英 II` |
| 聯賽分 | `(88,216,44)` `COL_GOLD` | `1,842` |
| 距下一段 | right 488，baseline 212，13px | 可升：`升 精英 I：仲差 58`（`COL_GOOD`）；已頂：`傳奇 I 頂`（muted） |
| 進度條 | `Rect2(88,236,400,10)` | 底 `#0b1324`、填大段色；pct＝(RP − 小段下限)÷(小段寬) |
| 界線標籤 | baseline 266，11px muted | 左 `(88,266)`：`升 精英 I @ 2,000`；右 `(488,266)`：`跌 精英 III @ 1,300`（當前大段邊界） |
| 分隔 | `(88,282)→(488,282)` | `COL_BORDER` |
| 本季數據 | 5 行 baseline 308／334／360／386／412 | 左 label 12px muted：本季場數／第 1 名／頭 3 名／本季最高分／歷史最高；右 value 13px `COL_TEXT` 右對齊 488 |
| 分隔 | `(88,436)→(488,436)` | |
| 獎勵標題 | `(88,462,13)` `COL_GOLD` | 「今季獎勵（月底自動派）」 |
| 獎勵行 | baseline 490／516／542／568，12px | `銀幣 1,500`／`寶石 80`／`寶箱 ×2`／`稱號：統帥`（無稱號寫 `稱號：—`） |
| 前 10% 行 | `(88,594,12)` | 只在傳奇顯示：`前 10%（頭 4 名）：銀幣 +1,000、寶石 +50`（`COL_GOOD`） |
| 說明行 | `(88,620)` `(88,644)` `(88,668)` `(88,692)`，12px muted | `每日遞減：今日聯賽場數 n／12（第 13 場起正分 ×0.6）`／`軟重置：季末聯賽分 ×0.4，重新爬`／`護段：今季 未用｜已用`／`定級賽：仲差 n 場`（定級完寫 `定級完成`） |
| 誠實框 | `Rect2(88,716,400,88)` | 底 `#0f1626`、邊 `#22304a` 1px；2 行 12px `#a9b6cf`：`聯賽對手係本機模擬嘅 AI 幽靈玩家（40 個），`／`唔係真人連線；分數同獎勵只存喺你部機。` |
| 右面板 | `Rect2(528,96,1004,724)` | `COL_PANEL` |
| 表頭 | baseline 126，12px muted | 名次 center 570／玩家 `(620)`／段位 `(1010)`／聯賽分 right 1440；右上 right 1512：`第 12／41 名`（13px `COL_TEXT`） |
| 列 | `Rect2(544, 144 + j×38, 972, 34)`，j＝0..14（可見 15 列） | 底色隔行 `#111a2c`／`COL_PANEL_LIGHT`；玩家列 `COL_PANEL_LIGHT`＋`COL_GOLD` 1.2px 邊 |
| 列內容 | 名次 center 570（14px；1 `COL_GOLD`、2 `#c7d2e0`、3 `#c98b5a`、其餘 muted）；頭像圓 center `(612, ry+17)` r 12（前綴色 45% 底＋首字 11px）；名 `(632)` 14px，玩家寫 `你`；段位 `(1010)` 13px muted；分 right 1440，15px | |
| 捲軸 | `Rect2(1524,144,4,566)` | 底 `#0b1324`、thumb `#2c3b5e`（高度 566×15/41） |
| 頁腳分隔 | `(544,724)→(1516,724)` | |
| 頁腳行 | baseline 750／772／794，12px muted | `排名只計聯賽分；同分時你排先。`／`獎勵喺下月 1 號 00:00 後第一次開 game 自動派發。`／`幽靈玩家每日線性追上目標分（基準：上季最高分 ×0.8，最少 300）。` |
| 捲動 | `↑↓` ±1、`PgUp／PgDn` ±10、`Home／End`、滾輪 ±2；開頁自動 `scroll = clamp(player_row − 7, 0, 26)`；`Esc` 返回、`Enter／Space` 開始 | |

行內 41 人排序：分數高→低；同分玩家先，其餘按幽靈 index；名次＝1-based 位置。

## R3 賽季結算 modal（`overlay = "season_settle"`）

Scrim 0.80；面板 `Rect2(540,180,520,540)`，`COL_PANEL`，頂 4px 大段色；冇 × 掣（只可「繼續」）。

| 元素 | 座標 | 備註 |
|---|---|---|
| 標題 | center 800，baseline 228，22px `COL_GOLD` | `賽季結算 · 2026-11` |
| 段位 | center 800，baseline 280，30px 大段色 | `精英 I` |
| 副標 | center 800，baseline 304，13px muted | `第 14／41 名 · 聯賽分 1,520` |
| 分隔 | `(564,322)→(1036,322)` | |
| 標題 | `(564,352,13)` `COL_GOLD` | 「今季獎勵（已自動領取）」 |
| 獎勵行 | baseline 384／412／440／468，14px | `銀幣 +1,500`／`寶石 +80`／`寶箱 ×2（已入收藏）`／`稱號「統帥」`（冇就寫 `稱號：—`）；全 5★ 時箱行寫 `寶箱 ×2 → 已轉 +30 寶石` |
| 前 10% 行 | `(564,496,14)` `COL_GOOD` | `傳奇前 10%：銀幣 +1,000、寶石 +50`（唔啱就唔畫） |
| 分隔 | `(564,514)→(1036,514)` | |
| 重置註 | `(564,542,12)` muted／`(564,566,12)` muted | `聯賽分 1,520 → 608（×0.4 軟重置；歷史最高保留）`／`新賽季 2026-12 已經開始，由 608 分重新爬。` |
| 掣 | `Rect2(564,630,472,46)` | 「繼續（Enter）」；Enter／Space／Esc 關閉並清 `settlement_pending` |

`last_settlement` 欄位：`{season, division, sub, points, rank, ghosts:41, silver, gems, chests, title, top10:bool, carry:int}`，用嚟畫上面每行；關閉後清空（保留到下次結算覆蓋）。

## R4 商店 modal（`overlay = "shop"`）

Scrim 0.80；面板 `Rect2(320,110,960,680)`。

| 元素 | 座標 | 備註 |
|---|---|---|
| 標題 | `(348,158,26)` `COL_GOLD` | 「商店」 |
| 餘額 | right 1252，baseline 158，15px | `銀幣 1,240 · 寶石 35`（各配 icon） |
| 關閉 | `Rect2(1228,128,32,32)` | ×；Esc 亦可 |
| 提示 | `(348,762,12)` muted | `↑↓←→ 揀 · Enter 買 · Esc 關` |
| 格 | `Rect2(348 + c×304, 186 + r×158, 284, 140)`，3 欄 × 3 列 | 選中：`COL_GOLD` 2px 邊；hover：`#a5e6ff` 1.5px |
| 格內容 | 名 `(x+16,y+34,15)`；價 `(x+16,y+64,14)`（配 icon）；副 `(x+16,y+88,11)` muted；掣 `Rect2(x+16,y+96,252,32)` | 掣字：`買（40 寶石）`／`銀幣不足`／`寶石不足` disabled；Phase 1 裝飾格畫灰＋「稍後推出」badge，導覽跳過 |

| 格 | 項目 | 價 | 副標 |
|---|---|---|---|
| (0,0) | 寶箱 ×1 | 40 寶石 | `3 抽碎片＋銀幣 20` |
| (1,0) | 銀幣 250 | 10 寶石 | `1 寶石＝25 銀幣` |
| (2,0) | 銀幣 1,250 | 50 寶石 | `1 寶石＝25 銀幣` |
| (0,1) | 頭像框「金環」（Phase 2） | 200 寶石 | `裝飾` |
| (1,1) | 收藏底色「夜幕」（Phase 2） | 300 寶石 | `裝飾` |
| (2,1) | 稱號「塔主」（Phase 2） | 5,000 銀幣 | `銀幣價` |
| (0,2) | 稱號「百戰」（Phase 2） | 8,000 銀幣 | `銀幣價` |

全 32 5★ 時：寶箱格隱藏，其餘照舊；買銀幣／裝飾成功 → 即時扣款＋toast（`銀幣 +250`）。

## R5 寶石／銀幣確認（`overlay = "gem_confirm"`）

Scrim 0.72；面板 `Rect2(540,228,520,444)`（同原解鎖確認框）；`gem_confirm_item`、`gem_confirm_kind ∈ {"chest","shard","silver","title"}`。

| 元素 | 座標 | 備註 |
|---|---|---|
| 標題 | center 800，baseline 266，20px `COL_GOLD` | 「確認購買」 |
| 物品 | center 800，baseline 304，15px | `寶箱 ×1`／`鑽石碎片 ×1（amplifier）`／`銀幣 250` |
| 價錢 row | baseline 394 | 左 `價錢`，右 `−40 寶石`（或 `−5,000 銀幣`） |
| 餘額 row | baseline 420 | 右 `35 → 0 寶石`；唔夠：右 `差 5 寶石` `COL_BAD`、確認掣 disabled |
| 分隔 | `(564,444)→(1036,444)` | |
| 註 | center 800，baseline 470，12px muted | `購買後即時入帳；冇退款。` |
| 掣 | 取消 `Rect2(564,606,228,44)`、確認 `Rect2(808,606,228,44)`（「確認購買」） | `Esc` 取消、`Enter` 確認 |

「指定碎片」由卡牌詳情窗嘅「寶石補 1 片」掣開；`kind="shard"` 加一行 `{卡名} 碎片 {n} → {n+1}`（baseline 330，13px muted）。買完：`meta.add_shards(card_id, 1)`、`gems −= price`、toast `{卡名} 碎片 +1`、詳情窗即時刷新。

## R6 詳情窗、確認窗（解鎖／升星）、收藏卡面 6 態

**詳情窗（`Rect2(568,140,464,620)`，inner_x 588、inner_w 424）加：**

| 元素 | 座標 | 內容 |
|---|---|---|
| 銀幣行 | `(588, my+528, 11)` | 解鎖：`解鎖銀幣 {SILVER_U}（你有 {silver}）`；升星：`升星銀幣 {SILVER}（你有 {silver}）`；夠＝`#a9b6cf`，唔夠＝`COL_BAD` |
| 寶石補片 | `Rect2(872, my+512, 140, 24)` | `寶石補 1 片（{price}）` 11px；唔夠寶石：灰底 disabled；點擊開 `gem_confirm`（kind shard） |
| 行動掣 | 原 `Rect2(588,706,424,32)` | 文字：`解鎖（U 片＋{SILVER_U} 銀幣）`／`升星（C 片＋{SILVER} 銀幣）`；碎片夠但銀幣唔夠：disabled，`銀幣差 {d}`；碎片唔夠：`仲差 {d} 碎片`（唔變） |

**確認窗（面板 `Rect2(540,228,520,480)`；close × `(1012,242,32,32)` 不變）：**

| 元素 | 座標 | 備註 |
|---|---|---|
| 標題／頭像／名稱／副標 | 不變（title 266；icon `(564,282,48,48)`；名 x624 baseline 302；副 322） | |
| 分隔／section | 不變（344／368） | |
| Row1 原始碎片 | baseline 516（不變） | `−{have_use}　剩 {after}` |
| Row2 萬能碎片 | baseline 540（不變） | 升星才顯示 |
| **Row3 銀幣（新）** | baseline 562，10px 銀幣 icon | 左 `銀幣` 12px `#cfd8ea`；右 `−{SILVER}　剩 {after}` 12px；唔夠：右 `−{SILVER}　差 {d}` `COL_BAD` |
| after-line | baseline 586，11px muted | `解鎖後 1★；碎片清零；銀幣剩 {after}。`／`升到 N★；碎片清零；銀幣剩 {after}。` |
| 可選 Lv3 | baseline 608，10px | 原內容（如果原本有） |
| 掣 | 取消 `Rect2(564,634,228,44)`、確認 `Rect2(808,634,228,44)` | 確認字：`確認解鎖`／`確認升星`；銀幣唔夠 → `銀幣差 {d}` disabled（點 disabled 掣 → toast＋error 聲） |

`meta.can_unlock(id)` / `meta.can_star_up(id)` 回傳 `{ok, reason: ""\|"shards"\|"silver", short: int}`；`unlock_card` / `star_up` 再檢一次，失敗唔改任何欄。`_collection_counts()`：`unlockable`、`ready` 只計 `ok`；新增 `silver_short` 計數（只顯示喺「全部」摘要，唔加 chip）。

**收藏卡面（`_draw_collection_card`，沿用 dx/dy/w）6 態：**

| 狀態 | 條件 | 邊框 | 進度列／右字 | 行動掣 | 點掣 |
|---|---|---|---|---|---|
| `locked` | 未解鎖、碎片 < U | `COL_BORDER` | `碎片 h／U` | `仲差 d 碎片` disabled | 無（點卡＝詳情） |
| `unlockable` | 未解鎖、碎片 ≥ U、銀幣 ≥ SILVER_U | `COL_UNLOCK` | `碎片 U／U` 100% | `解鎖（U 片·{SILVER_U} 銀幣）` 12px，fill `#17607f` | 確認窗 |
| `silver_short`（鎖） | 未解鎖、碎片 ≥ U、銀幣 < SILVER_U | `#3a4f78`（hover `#4a6490`）1.5px | 條 100% 但 0.35 alpha；左 `碎片 U／U`、右 `銀幣差 d` `COL_BAD` | `銀幣差 d` disabled | toast `仲差 d 銀幣（去聯賽／開箱賺銀幣）` |
| `normal` | 已解鎖、碎片 < C | `COL_BORDER` | `碎片 h／C` | `仲差 d 碎片` disabled | 無（點卡＝詳情） |
| `silver_short`（星） | 已解鎖、碎片 ≥ C、銀幣 < SILVER | 同 silver_short | 同 silver_short，右 `銀幣差 d` | `銀幣差 d` disabled | 同上 toast |
| `ready` | 已解鎖、碎片 ≥ C、銀幣 ≥ SILVER（或可解鎖已達 U） | 現有 ready 邊框 | 100% | `升星（C 片·{SILVER} 銀幣）` 12px，fill `#17607f` | 確認窗 |
| `max` | 5★ | 現有 | — | `已滿星 · 5★` | 詳情 |

- 頂部色條、icon、星、NEW badge、sub-info（塔：`70 資 · 可對空`；怪：`銀階 · 收入 +12`）唔變。
- 文字寬度：掣字 12px，用 `_fit_text` 限 156px；`解鎖（5 片·150 銀幣）` ≈ 13 字元 × 6.5px ≈ 85px，OK。
- `_card_state()` 新次序：`max` →（未解鎖：`unlockable`／`silver_short`／`locked`）→（已解鎖：`ready`／`silver_short`／`normal`）。

**結算 overlay 聯賽行（`Rect2(440,170,720,540)`，新增 y568，center 800，14px）：**

| 情況 | 文字 | 顏色 |
|---|---|---|
| 定級中（未完成） | `定級賽 {done}／3 · 聯賽分 +{d} → {after}`（d＝25／10／0，0 寫 `±0`） | d>0 `COL_GOLD`，0 muted |
| 定級完成嗰場 | `定級完成：{division}（{after} 分）` | `COL_GOOD` |
| 一般 | `聯賽分 {+d} → {after}（{division}）`；連勝：`聯賽分 +34（連勝 +6）→ {after}（{division}）` | + `COL_GOLD`；− `COL_BAD`；0 muted |
| 墊底保護 | `聯賽分 ±0（墊底保護）→ {after}（{division}）` | muted |
| 升段／跌段 | 喺尾加 ` · 升上 {division}`（`COL_GOOD`）／` · 跌到 {division}`（`COL_BAD`） | |
| 夾 0 | 尾加 `（最低 0 分）` | |

y520 改為：`銀幣 +{rank_silver} · 寶箱 +1（去「卡牌收藏」開箱）`（15px `COL_GOLD`）；棄權唔出 overlay；全 5★ 時箱部分寫 `寶箱 +1 → +15 寶石`。第三行 y548 不變。按鈕 y600 不變。

## R7 計分演算法（次序固定）

```
rp_delta(rank, today_ordinal, streak_before, bottom_before, placing):
  if placing:                       # placement_left > 0 時
      return {1:25, 2:10, 3:0, 4:0}[rank]   # 唔計連勝、唔遞減、唔墊底
  base = {1:30, 2:12, 3:-6, 4:-10}[rank]
  if base < 0 and rank == 4 and bottom_before >= 3:
      return 0                      # 墊底保護；之後 bottom_streak = 0
  mult = 1.0
  if base > 0:
      mult = 1.0 if today_ordinal <= 12 else (0.6 if today_ordinal <= 24 else 0.3)
  bonus = (2 * min(streak_before, 3)) if rank == 1 else 0   # bonus 唔乘 mult
  return roundi(base * mult) + bonus
```

套用（`_apply_match(rank, forfeit)`）：
1. `refresh_season()`（跨月先結算舊季）。
2. `today_ordinal = ranked_today + 1`（`ranked_day` 唔同今日 → `ranked_today = 0`、`ranked_day = 今日`）。
3. 計 `d = rp_delta(...)`；`before = points`；`points = clamp(points + d, 0, 999999)`。
4. 段位：`before_div`、`after_div` 比較 → 升／跌 flag；跌穿大段 floor：若 `shield_used == false` → `points = floor`、`shield_used = true`、記 `protected = true`；否則照跌。
5. 更新：`placement_left = max(0, placement_left − 1)`（若本來 > 0）；`streak = streak + 1 if rank == 1 else 0`；`best_streak`；`bottom_streak = bottom_streak + 1 if rank == 4 else 0`（墊底保護觸發嗰場設 0）；`ranked_today += 1`；`season_matches += 1`；`season_wins += (rank == 1)`；`season_podiums += (rank <= 3)`；`peak_points = max(peak_points, points)`；`pending_match = false`。
6. 銀幣：`rank_silver = {1:150, 2:100, 3:60, 4:40}[rank]`（forfeit → 0）；`silver += rank_silver`；箱：`award_chest(1)`（forfeit 唔派；全 5★ → +15 寶石）。
7. 成就檢查 → 一次 `save_profile()`（原子 `.tmp`→`.bak`）。

`award_chest(n)`：`if all_cards_max(): gems += 15 * n else: chests += n`。
`open_chest()`：3 抽；每抽正常派碎片；`if all_cards_max(): gems += 5`；`silver += 20`；`chests_opened += 1`；`stats.chests_opened += 1`。

## R8 賽季結算、幽靈、存檔 v4

**`refresh_season()`：**

```
cur = "%04d-%02d" % [year, month]                  # Time.get_date_dict_from_system()
if ranked.season == cur or ranked.season > cur: return   # 同一季／時鐘倒退：唔做
if ranked.season != "" and ranked.settled_season != ranked.season:
    settle_season(ranked.season)                   # 見下
    ranked.settled_season = ranked.season
ranked.season = cur
ranked.shield_used = false
ranked.ghost_seed = new_nonzero_seed()             # randi()，0 就設 1
ranked.ghost_anchor = max(300, roundi(ranked.peak_points * 0.8))
ranked.season_matches = 0; season_wins = 0; season_podiums = 0
ranked.streak = 0; ranked.bottom_streak = 0
```

**`settle_season(season)`：**
1. `if season_matches == 0: return`（唔派、唔重置、唔設 pending）。
2. `div = division(points)`；`rank = ghost_rank(points, season, day = days_in_month(season))`；`top10 = (div.major == "傳奇" and rank <= 4)`。
3. `silver_add, gems_add, chests_add, title = SEASON_REWARDS[div.major]`；`top10` → `silver_add += 1000; gems_add += 50`。
4. 入帳：`silver += silver_add`；`gems += gems_add`；箱經 `award_chest(chests_add)`（全 5★ 自動轉寶石）；稱號入 `cosmetics.titles`。
5. `carry = floori(points * 0.4)`；`points = carry`；`shield_used = false`。
6. `last_settlement = {season, division, sub, points: before, rank, ghosts: 41, silver: silver_add, gems: gems_add, chests: chests_add, title, top10, carry}`；`settlement_pending = true`。

**幽靈生成（`ghost_score(i, season, day)`，純函數）：**

```
rng = RandomNumberGenerator.new(); rng.seed = ghost_seed + i * 7919
factor = pick(rng.randf(), [[0.20,0.40,0.70],[0.50,0.70,1.00],[0.80,1.00,1.30],[0.95,1.30,1.60],[1.00,1.60,2.20]])
target = roundi(ghost_anchor * factor)
if season == ranked.season:   # 玩家睇緊嘅季：用當日
    t = clampf(day / days_in_month(season), 0.0, 1.0)
else:                         # 已完季結算：凍結月底
    t = 1.0
return roundi(target * t)
```

- anchor 喺 `refresh_season()` 定死後唔再變（即使季中 peak 升）；如果玩家季中 first 開 league 頁，隻季末結算照用存檔 anchor。
- 名：`prefix = PREFIXES[i % 20]`；`suffix = SUFFIXES[s0[i%20]]`（i<20）或 `SUFFIXES[(s0[i%20] + 3) % 6]`（i≥20），`s0[p] = rng.randi_range(0, 5)` 用 prefix p 第一次嘅 rng 抽（i<20 時記低）→ 40 名保證唔重複。
- 頭像色：`Color.from_hsv(float(hash(PREFIXES[i%20]) % 360) / 360.0, 0.45, 0.55)`。
- `ghost_rank(points, season, day)`：`1 + count_i(ghost_score(i, season, day) > points)`；同分玩家先。

**存檔 v4 schema（現有 v3 欄位名以 `meta.gd` 為準；以下係新增／改動）：**

```json
{
  "version": 4,
  "silver": 0,
  "gems": 0,
  "stats": {"matches": 0, "wins": 0, "podiums": 0, "chests_opened": 0, "silver_earned": 0, "gems_earned": 0},
  "milestones": {"claimed": 0},
  "achievements": {"claimed": []},
  "cosmetics": {"titles": [], "owned": [], "equipped": {"title": "", "frame": "", "theme": ""}},
  "ranked": {
    "season": "2026-12", "points": 0, "peak_points": 0, "placement_left": 3,
    "season_matches": 0, "season_wins": 0, "season_podiums": 0,
    "streak": 0, "best_streak": 0, "bottom_streak": 0, "shield_used": false,
    "ranked_day": "", "ranked_today": 0,
    "ghost_seed": 0, "ghost_anchor": 300,
    "pending_match": false, "settled_season": "",
    "settlement_pending": false, "last_settlement": {}
  }
}
```

- `PROFILE_VERSION := 4`；`_normalize_v4(d)`：clamp `silver`、`gems` ≥ 0；`ranked.points` 0..；`placement_left` 0..3；未知欄位補預設；`milestones.claimed` ∈ {0,20,…,160}；`achievements.claimed` 只留已知 id；`last_settlement` 缺 → `{}`。
- 遷移次序：讀 JSON →（v1／v2 舊 normalizer）→ v3 → `_migrate_v3_to_v4`（§A8）→ `_normalize_v4` → 原子寫入。
- 載入後 `_ready()`：`refresh_season()` → `if ranked.pending_match: _forfeit_pending()`（`_apply_match(4, forfeit=true)` 但唔派獎、唔出 overlay；toast「上場對局未完成，當第 4 名：聯賽 −10 分」；如果係定級就消耗 1 場 ±0；`pending_match=false`；`settlement_pending` 照常彈）→ `if ranked.settlement_pending: overlay = "season_settle"`。
- `_start_match()`：`pending_match = true; save_profile()` 先開始模擬；`_show_result()` 首先 `_apply_match(rank)`（會清 flag 同 save）。

## R9 邊界案例（15）

| # | 情境 | 行為 |
|---|---|---|
| 1 | 新檔第一季 | 銀幣 0、寶石 0、S=12；定級 3 場；第一場後 +150 銀幣、+1 箱；開箱 +20 銀幣；里程碑 20 喺 S 升到 20 時派 |
| 2 | 離線跨 1 個月 | 下次 `refresh_season()`：結算存檔季 1 次 → 軟重置 → 新季；`settlement_pending`；主選單彈結算 modal |
| 3 | 離線跨 N 個月 | 只結算存檔季 1 次；中間跳過月份冇獎、冇軟重置、冇幽靈結算；賽季設當前 |
| 4 | 該季 0 場 | 唔派獎、唔軟重置（分數保留）、唔設 pending；照換季、換 seed、換 anchor（用 peak×0.8） |
| 5 | 暫停 → 離開 | 確認小窗：「中途離開？當第 4 名：聯賽 −10 分、冇銀幣／冇寶箱」；確認 → `_apply_match(4, forfeit=true)`（場中未淘汰）；已淘汰觀戰 → 唔罰、唔彈（已結算） |
| 6 | 關窗／crash | 下次載入 `pending_match=true` → 自動棄權（−10、0 銀幣、0 箱、計每日場數同賽季場數；定級就消耗）；toast |
| 7 | 對局結束前一刻斷電 | 同上；如果 `_show_result` 已寫就唔會有 pending |
| 8 | `.tmp`／`.bak` 損壞或寫入中斷 | 現有 fallback；結算後寫檔失敗 → 下次 `settled_season` 仍然係舊值 → 重新結算（idempotent，因為舊季數據未清）；如果已清 → 用 `last_settlement` |
| 9 | 時鐘倒退 | `ranked.season > cur` → 唔結算、唔改賽季；聯賽頁副標顯示存檔賽季、「（系統日期早過賽季）」（muted，12px，加喺副標尾） |
| 10 | 時鐘快進跨月再調返 | 快進結算咗一次（`settled_season` 已記）；調返後唔會再結算、唔會回滾 |
| 11 | 跨月對局中途（23:58 開局、00:03 完） | `_show_result` → `refresh_season()` 先結算舊季 → 再套用今場 RP 落新季；今場計新季場數 |
| 12 | 全 32 5★ | 開箱每抽 +5 寶石；`award_chest` 自動轉寶石；商店箱隱藏；聯賽獎照派；稱號自動入 |
| 13 | 同分 | 玩家排先；`ghost_rank` 用嚴格大於 |
| 14 | 負分令 RP < 0 | clamp 0；`_apply_match` 記 `clamped=true` → 結算行加「（最低 0 分）」 |
| 15 | 定級／墊底保護／護段同時 | 次序：定級 → 墊底保護 → 護段 → 一般扣分；定級場唔會觸發墊底保護；護段只擋跌穿大段 floor，唔擋小段下跌 |

## R10 實作次序建議（設計側，唔係工期承諾）

1. `meta.gd`：v4 schema＋遷移＋`silver／gems／milestones／achievements`＋雙成本扣款（先做，無 UI 都測得）。
2. `game_data.gd`：常數表＋「資金」字串。
3. `main.gd`：改名全部站點、主選單 chip＋兩粒、收藏卡面 6 態、詳情／確認窗。
4. 結算 overlay ＋ `open_chest` ＋暫停棄權＋`pending_match`。
5. 聯賽頁＋點算＋結算 modal。
6. 商店＋寶石確認＋詳情寶石補片。
7. README、shards-progression 交叉引用、截圖。
