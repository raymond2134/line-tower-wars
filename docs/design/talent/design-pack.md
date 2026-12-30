# Design Pack — 局外等級 + 天賦系統（三層版：小／強／核心＋核心精研）

> 2026-12-30（v2，已按 Raymond 拍板更新）｜line-tower-wars v0.13.0 → v0.14.0｜類型：研究 + 規格（待實作）
> 需求、拍板記錄、衝突解法見 `docs/design/talent/brief.md`（v2）。本檔係可實作規格。

## 0. 摘要同推薦

- **等級**：Lv1–Lv30，每級 1 點，Lv1 即有 1 點 → Lv30 啱啱 30 點。`xp_need(L) = 25 + 5(L−1) + floor((L−1)²/4)`（Lv2 需 25；Lv10 累積 455；Lv20 累積 1,855；Lv30 累積 4,680）。
- **XP 來源**（拍板 #6）：對局名次 120／90／70／50（forfeit 0）＋每箱 10＋每日任務 25／項＋每週任務 75／項＋每里程碑 50；成就唔送。~46–51 場封頂（不變）。
- **三層結構**（每版容量 30）：
  - **小天賦** 2 個節點（合 5 點；1 點／級；無前置；每級數值細）
  - **強天賦** 2 個節點（合 5 點；1 點／級；每級數值＝對應小天賦 2 倍；**需對應小天賦滿級**）
  - **核心天賦** 3 選 1（互斥；各 10 點；需同版小 5＋強 5 全滿）
  - **核心精研** 1 個節點（0–10 級；1 點／級；需已選同版核心；效果隨核心而變）——屬核心層延伸，唔係第四層。
- **30 點數學**：核心路線 R ＝ 小 5＋強 5＋核心 10 ＝ **20**。兩核心最少 40 > 30（買唔到）；點完 1 核心剩 **10** ＝ 另一版小 5＋強 5（＝另一版核心路線一半）；單版 30 ＝ 20＋精研 10；三版 0 核心 ＝ 3×10。
- **9 個核心**（照用，數值微調）：
  - 塔類：**破陣**（全塔傷害 +15%）／**疾風**（塔攻擊間隔 ×0.85）／**巧築**（起塔 −15%、升級 −20%）
  - 怪類：**獸王**（你嘅怪 HP +20%、護甲 +1）／**督軍**（你嘅怪移速 +12%、怪升級費 ×0.75）／**潮湧**（基礎波 10→11 隻、基礎波 HP +10%、漏怪 +1）
  - 金幣類：**稅收**（每次收入結算 +2）／**賞金**（擊殺賞金 +30%）／**金庫**（每座金庫每次結算 +3、金庫造價／升級 −20%）
- **全投 30 主維度**：+38%～+61%（破陣 +50.8%、疾風 DPS +46.8%、巧築升級費 −35%／購買力 +53.8%、獸王 HP +61%、督軍移速 +38%、潮湧基礎波總血 +59.7%、稅收收入 +58.3%、賞金 +50%、金庫收入 +60%／造價 −30%）。範圍 +32%～+65% 成立。
- **「金幣」＝局內資金**（拍板 #1）：開局資金／每 tick 收入／賞金／金庫／塔費；唔動帳號銀幣。
- **只影響人類**：`new_match_options()` 帶 `talents = spent.duplicate(true)`；`start_match` 只套 index 0 嘅 `PlayerState.talent_mods`；AI 全部 identity。
- **互斥／重置**：同版揀 1 核心後另 2 個鎖死（UI 灰＋API 拒＋normalize 清）；**重置免費、主選單隨時即時生效**（拍板 #2），保留 XP／等級。
- **UI**：主選單左上 `Rect2(68,16,380,52)` 常駐「天賦　Lv N · 可用 M 點」＋鍵 `K`；overlay `talents` panel `Rect2(320,110,960,680)` 三欄，每欄 4 區塊（小／強／核心／精研，共 8 卡）；結算 y520 行尾「· 歷練 +120」、升級時 y548 加「· 升至 Lv N（天賦點 +M）」；開局 toast＋暫停頁一行摘要；唔加常駐 HUD chip（拍板 #7 未覆，暫定）。
- **存檔**：`PROFILE_VERSION := 5`，加 `talent` 欄；v4→v5：舊資料全保留、`talent` ＝初始（xp 0、Lv1、1 點）、**唔做 backfill**（拍板 #5）、`migrated_from_legacy = true` 自動原子寫入。
- **無新 bitmap**：全部 `_draw()` 向量；字體 Noto Sans TC；重用 `sfx click／error`、`_toast()`。

## 1. 現狀（v0.13.0 事實）

| 項目 | 事實 |
|---|---|
| 存檔 | `meta.gd` `PROFILE_VERSION := 4`；`_apply_profile()`：`raw_version >= 4` 讀欄位，否則 `_migrate_v3_to_v4()`（+3,000 銀幣、重算里程碑）；`migrated_from_legacy` 為 true 時 `load_profile()` 尾自動 `save_profile()`；`save_profile()` `.tmp`→`.bak` 原子寫。未有任何等級／XP／talent 欄位。 |
| 帳號經濟 | `RANK_SILVER {1:150,2:100,3:60,4:40}`；`SILVER_OPEN_CHEST 20`；`MISSIONS` daily（d_play／d_podium／d_chest）＋weekly（w_play／w_win／w_star）；里程碑門檻 `[20,40,60,80,100,120,140,160]`（8 個）；`stats = {matches, wins, podiums, chests_opened, silver_earned, gems_earned, star_ups, unlocks}`。 |
| `apply_match` | 尾段 `_check_progress(); save_profile()`；回傳 dict（rank、silver、chest、delta、division…）；`forfeit` 時唔派名次銀幣。 |
| `open_chest` | +20 銀幣、`stats.chests_opened += 1`、`_check_progress()`、`save_profile()`。 |
| `claim_mission` | 成功加銀幣／寶石、`save_profile()`，回 `{ok, reason, silver, gems}`。 |
| `new_match_options` | 回 `{deck, tower_stars, monster_stars}`。 |
| 局內 | 4 陣營 index 0 人類、1–3 AI；`START_GOLD 150`、`BASE_INCOME 12`、`INCOME_TICK 20`、`BASE_WAVE_COUNT 10`。 |
| 塔 | 12 塔（箭 40／11 傷／0.7s／3.5；金庫 75／`income_bonus 5`）；`tower_damage_of(owner,type,level)`、`tower_max_hp_of(owner,type,level)` 有 owner；`tower_range_of(type,level)` 冇 owner；`_effective_interval(tower)` 計增幅塔。 |
| 怪 | 20 怪五階（grunt 基礎 HP 16）；`spawn_monster_at` 內聯計 HP 並讀 `armor_bonus`／`speed_mult`／`leak_bonus`／`bounty_scale`；`monster_max_hp_of(owner,type,level)` 有 owner；`monster_armor_of`／`monster_speed_of` 冇 owner；`_kill_monster` `bounty = max(1, round(def.bounty × monster.bounty_scale))` 入 `defender.gold`；漏怪 `int(def.leak_damage) + monster.leak_bonus`；基礎波 `_update_base_wave` 每個生還營主 10 隻 grunt。 |
| 金幣 | `vault_income_bonus(player)`＝每座金庫 `5 + (level−1)×2`＋Lv3／Lv5 複利；`income_per_tick = player.income + vault_income_bonus(player)`；`_action_build` 扣 `def["cost"]`；`_action_upgrade` 扣 `tower_upgrade_cost`；`_action_upgrade_monster` 扣 `monster_upgrade_cost`。 |
| 主選單 | `_draw_menu()`：play `(640,400,320,62)`；左上 `Rect2(68,16,380,52)` 空白；hint `(24,880)`「Enter／Space 開始　C 收藏　L 聯賽　B 商店　T 任務　H 說明　M 靜音」。 |
| 按鍵 | `_handle_menu_key`：Enter/Space、C、H、L、B、T；M 全域；**K 未用**。`_click_overlay()` 現有 `help／pause／result／card_detail／collection_rules／shard_lab／deck_preset_confirm／forfeit_confirm／season_settle／gem_confirm／shop／missions`。 |
| 結算 | panel `Rect2(440,170,720,540)`；人類摘要 y492；銀幣行 y520；觀戰／勝出行 y548；按鈕 y600。`_show_result()` 用 `meta.apply_match()` 回傳。 |
| 暫停 | `_draw_pause_overlay()`：最後按鈕 y 516–566，panel 底 640。 |
| 說明 | `HELP_TEXTS` 13 條（`main.gd` 76–90）。 |
| 測試／截圖 | test_meta 674、test_sim 968、test_ai 414、test_ui 736（合 2,792）；截圖 34 張。 |

## 2. 參考（風格／機制參考，成品必須原創）

| # | 來源 | 借鑒 | 唔好照抄 |
|---|---|---|---|
| 1 | Path of Exile 天賦樹：small passive → notable → keystone（poewiki.net／pathofexile.fandom.com Cluster_jewel；2026-12-30 WebSearch 摘要，非逐字查證） | 三層遞進：細點便宜→中點需條件→大點質變；前置要點滿；keystone 互斥質變 | 唔抄名、圖示、具體效果、星盤形狀；我哋用「版＝欄」線性版面 |
| 2 | 上一輪沿用 4 條（roguelite meta-progression 三選一、手遊 growth tree 小／大點、Hades 鏡子互斥路線、Slay the Spire 遺物層級） | 三選一互斥、免費重置、每版三方向 | 唔抄任何作品數值／命名 |
| 3 | 內部：`docs/design/talent/brief.md` v1（2026-12-12） | XP 曲線、來源、Lv20 分水嶺、+32%～+65% 力度 | v1「基礎／核心／進階」被 v2 三層取代 |

## 3. 方向比較

| 方向 | 概念 | 優點 | 成本 | 風險 | 原創性 | 契合 | 結論 |
|---|---|---|---|---|---|---|---|
| **A 三層＋核心精研（推薦）** | 每版 小 5／強 5／核心 10（3 選 1）＋精研 10 | 30 點有 3 種用法；單版全投可行；兩核心買唔到；剩 10 有意義；Lv1 就有用 | 中（8 卡／欄、24 節點） | UI 密度高、精研跟核心動態 | 高 | 高（重用現有 hooks） | **採用** |
| B v1 基礎／核心／進階 | 基礎 10＋核心 10（3 選 1）＋進階 10 | 已寫好 | 低 | 唔符合「小／強／核心」三層要求；進階無互斥、無前置，層次唔分明 | 中 | 高 | 否 |
| C 兩層 小＋核心（無精研） | 每版 小 10／核心 10 | 簡單 | 低 | 單版容量只有 20 → 30 點全投一版唔可行；點完核心剩 10 無處放 | 中 | 中 | 否 |
| D 金幣主軸＝帳號銀幣 | 金幣版影響局外銀幣 | — | — | 直接影響經濟循環，破壞平衡 | — | — | 否（拍板 #1 已定局內資金） |

## 4. 推薦同幾時改選

推薦 **A**。理由：唯一同時滿足「三層」、「30 點全投一版可行」、「兩核心 > 30」、「點完核心剩 10 ＝ 另一版一半」、「Lv1 有點用」；精研令核心有養成尾段，亦令單版全投 30 有意義；前置總數（小 5＋強 5＝10）同 v1 基礎 10 一樣 → Lv20 分水嶺、4680 XP、~46–51 場全部不變。

**幾時改選 C**：如果實作排期只夠做 6 卡／欄、或 UI 密度測試過唔到，就先上 C（小 10／核心 10），之後再加精研。改 C 時要把總點數改成 20 或另加第三版，否則 30 點買唔完。

## 5. 規格

### 5.1 版面／流程

**主選單入口**（`_draw_menu` 左上）
- `_talent_menu_rect() = Rect2(68, 16, 380, 52)`；hover `#a5e6ff` border 1.5，default `COL_BORDER` 1.0；fill `COL_PANEL`。
- 文字：有點 →「天賦　Lv %d · 可用 %d 點」`COL_GOLD`；0 點且 Lv < 30 →「天賦　Lv %d · 可用 0 點」`COL_MUTED`；Lv 30 且 0 點 →「天賦　Lv 30 · 已滿級」`COL_MUTED`。
- 鍵 `K`（`_handle_menu_key`）開 `overlay = "talents"`；未有任何 overlay 時先可以開。
- 主選單底部按鍵提示加「K 天賦」。

**talent overlay**（`overlay == "talents"`）
- backdrop 全屏 `Color(0,0,0,0.62)`；panel `Rect2(320, 110, 960, 680)`，頂金條 `Rect2(320, 110, 960, 4)`。
- 標題 `(348, 148, 20, COL_GOLD)`「天賦」；close 掣 `Rect2(1228, 128, 32, 32)`「×」。
- XP bar：`Rect2(348, 160, 900, 6)`，底 `COL_PANEL_LIGHT`，填 `COL_UNLOCK`（封頂 `COL_GOLD`）。
- header 行 y 188（13px）：`(348, 188)`「Lv %d／30」`COL_TEXT`；`(440, 188)`「歷練 %d／%d」（封頂「歷練已封頂」）`COL_MUTED`；`(660, 188)`「可用點數 %d」有點 `COL_GOLD`，0 點 `COL_MUTED`。
- divider：y 198 橫線 `COL_BORDER`（348→1248）。
- 三欄：`_talent_col_x(i) = 348 + i * 306`（348／654／960，闊 288）；欄底 `Rect2(col_x − 2, 204, 292, 512)`；欄頭 `(x+6, 224, 20, accent)`（塔 `#86cdf5`／怪 `#ff9f43`／金 `#ffd166`）；狀態右對齊 `(x+282, 224, 11, COL_MUTED)`：未選核心 →「核心：未選」；已選 →「核心：破陣」；有精研 →「核心：破陣 · 精研 4」。
- 區塊 label（11px，`COL_MUTED`）：小 `(x+6, 244)`「小天賦（1 點／級 · 合 5 點）」；強 `(x+6, 354)`「強天賦（需對應小天賦滿 · 合 5 點）」；核心 `(x+6, 470)`「核心天賦（3 選 1 · 10 點 · 需小 5＋強 5）」；精研 `(x+6, 642)`「核心精研（需已選核心 · 10 點）」。
- 卡 rect：
  - `_talent_small_rect(i,k) = Rect2(x, 252 + k*44, 288, 40)`（2 張）
  - `_talent_strong_rect(i,k) = Rect2(x, 362 + k*48, 288, 44)`（2 張）
  - `_talent_core_rect(i,j) = Rect2(x, 478 + j*52, 288, 48)`（3 張）
  - `_talent_mastery_rect(i) = Rect2(x, 650, 288, 56)`（1 張）
- 重置掣 `Rect2(348, 730, 200, 34)`「重置天賦（免費）」；used == 0 時灰、點擊無效。hint `(568, 752, 12, COL_MUTED)`。
  - 預設：「點卡加點 · 強天賦需對應小天賦滿 · 核心需小 5＋強 5 · 精研需核心 · 重置免費 · K／Esc 關」
  - hover 卡：顯示該卡全句效果（`_fit_text(…, 660)`）。
- 鍵：`Esc`／`K` 關閉（`overlay = ""`）；`K` 於 overlay 開時當 toggle。
- 流程：主選單點卡 → `meta.talent_buy(id)` → 成功即 `save_profile()`（即時生效，下場 `new_match_options()` 帶 snapshot）；對局中唔可改（暫停頁只顯示摘要）。

**toast 文案**（`_toast(text, color)`；成功 `COL_UNLOCK`，核心／精研 `COL_GOLD`，錯 `COL_WARN`）
- 成功：小／強「堅壁 2／3」；核心「已選核心：破陣」；精研「核心精研 4／10」。
- 重置（used > 0）：「天賦已重置，退回 %d 點」。
- 失敗（`reason`）：`maxRank`「已滿級」；`locked` 強 →「需先將堅壁升滿（3／3）」、核心 →「需先完成此版小天賦 5 點＋強天賦 5 點」、精研 →「需先選此版核心」；`points`「天賦點不足（尚差 %d）」；`coreChosen`「此版已選核心：%s（重置後可改）」；`unknown`「無效天賦」。失敗同時 `sfx error`。

**結算 overlay**（`_draw_result_overlay`）
- y 520 原有行尾加「· 歷練 +%d」（`xp_match`；forfeit 0 不顯示；封頂後「· 歷練已封頂」）。
- y 548 升級時加「· 升至 Lv %d（天賦點 +%d）」（`levels_gained > 0`；由 `level_before` 數到 `level_after`；`points_gained == levels_gained`）；冇升級唔顯示。

**局內顯示**（拍板 #7 未回覆，沿用推薦，文件標明）
- 開局 toast（`start_match` 後，非教學）：`_toast(「天賦生效：」＋meta.talent_short_summary(), COL_GOLD)`；summary 為「—」時唔彈。
- 暫停頁：最後按鈕 y 516–566，panel 底 640 → 加一行置中 `(panel_cx, 598, 13, COL_MUTED)`：「已啟用天賦：%s」，有點未用加「（剩 %d 點未用）」；`_fit_text(…, 440)`。唔加常駐 HUD chip。

**HELP_TEXTS** 13 → 14 條（新增）：
「天賦（主選單左上或 K）：Lv1–30 每級 1 點（Lv1 已有 1 點）。三版：塔類、怪類、金幣收入；每版分三層——小天賦（2 個、合 5 點）、強天賦（2 個、合 5 點，每個都要對應小天賦滿級）、核心天賦（3 選 1、10 點，要同一版小 5＋強 5 全滿）；揀咗核心後可點「核心精研」（10 點，強化該核心）。核心連前置共 20 點，所以 30 點只夠一個核心；剩 10 點可點另一版小＋強（該版一半）或者自己精研。重置免費；只影響你本人類玩家，AI 唔受影響；金幣版只加局內資金，唔加帳號銀幣。」
「其他按鍵」條尾加「K 天賦」。

### 5.2 視覺

- 沿用 `COL_*`；三版 accent：塔 `#86cdf5`、怪 `#ff9f43`、金 `#ffd166`；hover `#a5e6ff`；鎖底色 `#151c2c`、鎖框 `#22304a`。
- 字體 Noto Sans TC；字級：panel 題 20、欄名 20、小／強名 14、核心名 15、精研名 14、效果 11、tag／rank 11、label 11、hint 12、header 13。`_fit_text` 截斷加「…」。無 tween，hover 即時。
- 卡樣式（x＝col_x，y＝rect.y，w 288）：
  - **小卡** h 40：fill `COL_PANEL`、框 `COL_BORDER` 1.0；名 `(x+12, y+17)` 14 `COL_TEXT`；效果 `(x+12, y+33)` 11 `COL_MUTED`（fit 176）；pip：圓心 `(x + 288 − 18 − (max−1−p)×11, y+15)` r 3.5，已點 `COL_UNLOCK`、未點 `COL_BORDER`，滿級 `COL_GOLD`；rank `(x+276, y+34)` 右對齊 11「r／max」。
  - **強卡** h 44：名 `(x+12, y+18)`、效果 `(x+12, y+35)`（fit 176）、pip r 4.5 間距 13 圓心 y+16、rank `(x+276, y+35)`。已解鎖：左 bar `Rect2(x, y+3, 3, h−6)` `COL_UNLOCK`、框 1.2；鎖：fill `#151c2c`、框 `#22304a`、字 `COL_MUTED`，右 tag `(x+276, y+18, 11, COL_WARN)`「需堅壁滿」；滿級框 `COL_GOLD` 1.4。
  - **核心卡** h 48：名 `(x+12, y+20)` 15；效果 `(x+12, y+39)` 11（fit 180）；狀態 tag 右對齊 `(x+276, y+20)` 11。未選可買：左 accent bar `Rect2(x, y, 4, h)`、框 1.2、tag「10 點」`COL_UNLOCK`；已選：fill `COL_PANEL_HI`、框 `COL_GOLD` 2.0、頂 bar `Rect2(x, y, 288, 3)` `COL_GOLD`、左 bar 金、名 `COL_GOLD`、tag「已選」`COL_GOLD`；`locked_core`：灰底灰框、tag「已選其他核心」`COL_MUTED`；`locked_prereq`：tag「需小 5＋強 5」`COL_MUTED`；`points`：左 accent bar、tag「尚差 %d」`COL_WARN`。
  - **精研卡** h 56：名 `(x+12, y+20)` 14；效果 `(x+12, y+37)` 11（fit 264）；10 粒 pip 圓心 `(x+14 + p×9, y+48)` r 2.5（已點 `COL_GOLD`／未點 `COL_BORDER`）；rank `(x+276, y+52)` 11「m／10」。可加點：左 bar 3px `COL_GOLD`、框 1.2；鎖：fill `#151c2c`、框 `#22304a`、名 `COL_MUTED`、效果「需先選此版核心」；滿級框 `COL_GOLD` 1.4。已選核心時名「核心精研 · 破陣」，效果用該核心 mastery_desc。

### 5.3 互動／狀態

**`talent_core_state(tree, core_id)`** 判斷次序：

| 次序 | 條件 | 回傳 |
|---|---|---|
| 1 | tree 或 core_id 唔存在於 `TALENT_NODES[tree].cores` | `unknown` |
| 2 | `spent[tree].core == core_id` | `chosen` |
| 3 | `spent[tree].core != ""`（已選其他） | `locked_core` |
| 4 | `sum(small) < 5` 或 `sum(strong) < 5` | `locked_prereq` |
| 5 | `talent_available() < 10` | `points` |
| 6 | — | `available` |

**`talent_can_buy(node_id)`** → `{ok, reason, id, tier, tree, cost}`：

| tier | 次序 |
|---|---|
| small | unknown → `maxRank`（rank ≥ max）→ `points`（available < 1）→ `ok` |
| strong | unknown → `maxRank` → `locked`（`spent.small[link] < small[link].max_rank`）→ `points` → `ok` |
| core | unknown → 已選自己 `maxRank`；已選其他 `coreChosen` → `locked`（小或強未滿）→ `points`（available < 10）→ `ok` |
| mastery | unknown → `locked`（`spent.core == ""`）→ `maxRank`（m ≥ 10）→ `points` → `ok` |

**`talent_buy(node_id)`**：先 `can_buy`；fail 原樣回；ok 時：small／strong `rank += 1`；core `core = id`；mastery `m += 1`；`save_profile()`；回 `{ok:true, reason:"ok", id, tier, tree, cost, rank}`（core 回 rank 1）。

**`talent_reset()`**：`used = talent_points_used()`；`spent = create_initial_spent()`；保留 `xp`；`save_profile()`；回 `{ok:true, refunded: used}`；used == 0 回 `{ok:false, refunded:0}`。免費、無冷卻、隨時（主選單）。

**其他**：每次成功加點／重置即 `save_profile()`；關 overlay 只 `overlay = ""`；XP 改動由 `_check_progress()` 存檔（沿用）。

### 5.4 數值

#### 5.4.1 等級／XP 曲線（不變）

`xp_need(L) = 25 + 5*(L−1) + (L−1)*(L−1)/4`（整數除）；`xp_for_level(L)` ＝ 由 Lv1 累加到 Lv L 嘅總 XP。

| Lv | 升下一級需要 | 升到該 Lv 累積 | Lv | 升下一級需要 | 升到該 Lv 累積 |
|---|---|---|---|---|---|
| 1 | 25 | 0 | 16 | 156 | 1,152 |
| 2 | 30 | 25 | 17 | 169 | 1,308 |
| 3 | 36 | 55 | 18 | 182 | 1,477 |
| 4 | 42 | 91 | 19 | 196 | 1,659 |
| 5 | 49 | 133 | 20 | 210 | 1,855 |
| 6 | 56 | 182 | 21 | 225 | 2,065 |
| 7 | 64 | 238 | 22 | 240 | 2,290 |
| 8 | 72 | 302 | 23 | 256 | 2,530 |
| 9 | 81 | 374 | 24 | 272 | 2,786 |
| 10 | 90 | 455 | 25 | 289 | 3,058 |
| 11 | 100 | 545 | 26 | 306 | 3,347 |
| 12 | 110 | 645 | 27 | 324 | 3,653 |
| 13 | 121 | 755 | 28 | 342 | 3,977 |
| 14 | 132 | 876 | 29 | 361 | 4,319 |
| 15 | 144 | 1,008 | 30 | — | 4,680 |

- 錨點測試：`xp_for_level(2)==25`、`(5)==133`、`(10)==455`、`(15)==1008`、`(20)==1855`、`(25)==3058`、`(30)==4680`；`XP_TOTAL_CAP := 4680`。
- Lv20 分水嶺：Lv20 時有 20 點 ＝ 一條核心路線（小 5＋強 5＋核心 10）全滿；Lv1–19 係核心前小／強階段；Lv21–30 係精研或另一版小＋強。

#### 5.4.2 XP 來源（照 v1，刪 backfill）

| 來源 | XP | 位置 |
|---|---|---|
| 對局名次 1／2／3／4 | 120／90／70／50 | `apply_match`（forfeit 0） |
| 開箱（任何箱） | 10 | `open_chest` |
| 每日任務（每項） | 25 | `claim_mission`（daily） |
| 每週任務（每項） | 75 | `claim_mission`（weekly） |
| 里程碑（每個） | 50 | `_check_milestones` |
| 成就 | 0 | —（唔送） |

- 封頂：`_add_xp_raw(n)`：`xp = min(xp + n, XP_TOTAL_CAP)`；已封頂回 0。
- 舊檔（v4 或更早）：**唔追溯**（拍板 #5）；遷移後 `xp = 0`、Lv1、1 點；所有舊欄位照保留。
- 場數估算：一場平均 ~95 XP（名次＋開箱）＋每日 2 項 50／週 6 項 450 攤分 → ~46–51 場封頂；每日 2 場 ≈ 18 日。**不變**。

#### 5.4.3 三層結構、證明、max 疊加表

**結構**：每版 `small` 2 節點合 5 點；`strong` 2 節點合 5 點（需對應 small 滿）；`cores` 3 個各 10 點（需 small 合 5＋strong 合 5）；`mastery` 1 節點 0–10 級（需已選核心）。版容量 ＝ 5＋5＋10＋10 ＝ 30。

**硬性質**
- 兩核心買唔到：任何兩版各揀核心最少 2×(5＋5＋10) ＝ 40 > 30。✓
- 點完核心剩 10：30 − 20 ＝ 10 ＝ 另一版 small 5＋strong 5（＝另一版核心路線一半）；該版 core 再要 10 但可用 0 → `points`。✓
- 單版全投 30：small 5＋strong 5＋core 10＋mastery 10 ＝ 30。✓
- 三版 0 核心：3 × (5＋5) ＝ 30；9 核心全部因可用 0 → `points`（前置已滿、非 `locked_prereq`）。✓
- 疊加：小＋強 additive；核心＋精研乘上去（同維度相加後乘）；cross-tree 無乘算；clamp interval／build／upgrade／vault_cost ≥ 0.50。

**全滿（30 點）主維度**

| 核心 | 20 點（小強＋核心，m 0） | 30 點（＋精研 10） | 備註 |
|---|---|---|---|
| 塔 破陣 | dmg ×1.16×1.15 = 1.334（+33.4%） | ×1.16×1.30 = **1.508（+50.8%）** | HP ×1.21 |
| 塔 疾風 | DPS 1.16/0.85 = 1.365（+36.5%） | 1.16/0.79 = **1.468（+46.8%）** | interval ×0.85→0.79（攻速 +26.6%） |
| 塔 巧築 | build ×0.85（−15%）／upgrade ×0.80（−20%） | build ×0.80（−20%）／upgrade ×0.65（−35%，購買力 **+53.8%**） | 正價 1/0.65 = 1.538 |
| 怪 獸王 | HP 1.21+0.20 = 1.41（+41%）＋armor +1 | 1.21+0.20+0.20 = **1.61（+61%）**＋armor +1 | armor 係質變 |
| 怪 督軍 | spd 1.16+0.12 = 1.28（+28%）＋upgrade ×0.75 | 1.16+0.12+0.10 = **1.38（+38%）**＋upgrade ×0.75 | — |
| 怪 潮湧 | 11 隻 × base hp 1.10 × 怪 HP 1.21 = 1.464（+46.4%）＋leak +1 | 1.1×1.20×1.21 = **1.597（+59.7%）**＋leak +1 | — |
| 金 稅收 | income 12+5+2 = 19（**+58.3%**）；vault 5 | vault 5+2 = 7（+40%） | — |
| 金 賞金 | bounty ×1.30（+30%）；income 17 | bounty ×1.50（**+50%**）；income 17 | — |
| 金 金庫 | vault 5+3 = 8（**+60%**）；cost ×0.80（+25%） | cost ×0.70（−30%，**+42.9%**）；vault 8 | 購買力 1/0.70 − 1 |

**三版平均（0 核心，30 點）**：塔 HP +21%／dmg +16%；怪 HP +21%／spd +16%；金 開局 150+30 = 180、income 17（+41.7%）。主維度約 +15–21%；三修唔會爆錶。

#### 5.4.4 全部節點（24 個：每版 2 小＋2 強＋3 核＋1 精研）

> `rank` 上限；`cost` 每級 1 點（核心一次 10 點）；`link` 強 → 對應 small index；核心需 `small_sum==5 且 strong_sum==5`。

**塔類（tower，accent #86cdf5）**

| ID | 層 | 名 | 上限 | 前置 | 每級效果 | 滿級效果 | 疊加 |
|---|---|---|---|---|---|---|---|
| `t_s_hp` | 小 | 堅壁 | 3 | — | 全塔 HP +3% | +9% | `1 + 0.03*s0` |
| `t_s_dmg` | 小 | 鋒刃 | 2 | — | 全塔傷害 +2% | +4% | `1 + 0.02*s1` |
| `t_k_hp` | 強 | 鐵壁 | 2 | 堅壁 3／3 | 全塔 HP +6% | +12% | `+ 0.06*k0`（additive） |
| `t_k_dmg` | 強 | 重刃 | 3 | 鋒刃 2／2 | 全塔傷害 +4% | +12% | `+ 0.04*k1`（additive） |
| `break` | 核 | 破陣 | 10 點 | 小 5＋強 5 | 全塔傷害 +15% | — | `dmg × (1 + 0.15 + 0.015*m)` |
| `swift` | 核 | 疾風 | 10 點 | 小 5＋強 5 | 攻擊間隔 ×0.85 | — | `interval × (1 − 0.15 − 0.006*m)`；下限 0.50 |
| `artisan` | 核 | 巧築 | 10 點 | 小 5＋強 5 | 起塔 −15%／升級 −20% | — | `build × (1 − 0.15 − 0.005*m)`；`upgrade × (1 − 0.20 − 0.015*m)`；下限 0.50 |
| `t_mastery` | 精研 | 核心精研 | 10 | 同版核心 | 跟核心 | — | m 0–10 |

精研（塔）：破陣 每級 破陣傷害再 +1.5%（m10 → ×1.30 合計）；疾風 每級 攻擊間隔再 −0.6%（m10 → ×0.79）；巧築 每級 起塔再 −0.5%、升級再 −1.5%（m10 → ×0.80／×0.65）。

**怪類（monster，accent #ff9f43）**

| ID | 層 | 名 | 上限 | 前置 | 每級效果 | 滿級效果 | 疊加 |
|---|---|---|---|---|---|---|---|
| `m_s_hp` | 小 | 強軀 | 3 | — | 你嘅怪 HP +3% | +9% | `1 + 0.03*s0` |
| `m_s_spd` | 小 | 快足 | 2 | — | 你嘅怪移速 +2% | +4% | `1 + 0.02*s1` |
| `m_k_hp` | 強 | 厚骨 | 2 | 強軀 3／3 | HP +6% | +12% | `+ 0.06*k0`（additive） |
| `m_k_spd` | 強 | 迅足 | 3 | 快足 2／2 | 移速 +4% | +12% | `+ 0.04*k1`（additive） |
| `beast` | 核 | 獸王 | 10 點 | 小 5＋強 5 | HP +20%、護甲 +1 | — | `hp × (1 + 0.20 + 0.02*m)`；`armor + 1` |
| `warlord` | 核 | 督軍 | 10 點 | 小 5＋強 5 | 移速 +12%、怪升級費 ×0.75 | — | `spd × (1 + 0.12 + 0.01*m)`；`upgrade × 0.75` |
| `tide` | 核 | 潮湧 | 10 點 | 小 5＋強 5 | 基礎波 10→11、基礎波 HP +10%、漏怪 +1 | — | `count = 10 + 1`；`base_wave_hp = 1.10 + 0.01*m`；`leak + 1` |
| `m_mastery` | 精研 | 核心精研 | 10 | 同版核心 | 跟核心 | — | m 0–10 |

精研（怪）：獸王 每級 HP +2%（m10 → +20%，合計 ×1.61）；督軍 每級 移速 +1%（m10 → +10%，合計 ×1.38）；潮湧 每級 基礎波 HP +1%（m10 → 1.20，總血 11×1.20×1.21 = +59.7%）。

**金幣類（gold，accent #ffd166；只局內資金）**

| ID | 層 | 名 | 上限 | 前置 | 每級效果 | 滿級效果 | 疊加 |
|---|---|---|---|---|---|---|---|
| `g_s_start` | 小 | 起步 | 4 | — | 開局資金 +3 | +12 | `3*s0` |
| `g_s_income` | 小 | 精算 | 1 | — | 每 tick 收入 +1 | +1 | `1*s1` |
| `g_k_start` | 強 | 厚蓄 | 3 | 起步 4／4 | 開局資金 +6 | +18 | `6*k0`（additive） |
| `g_k_income` | 強 | 善算 | 2 | 精算 1／1 | 每 tick 收入 +2 | +4 | `2*k1`（additive） |
| `tax` | 核 | 稅收 | 10 點 | 小 5＋強 5 | 每 tick 收入 +2 | — | `income + 2` |
| `bounty` | 核 | 賞金 | 10 點 | 小 5＋強 5 | 擊殺賞金 +30% | — | `bounty × (1.30 + 0.02*m)` |
| `vault` | 核 | 金庫 | 10 點 | 小 5＋強 5 | 每座金庫結算 +3、金庫造價／升級 −20% | — | `vault_bonus + 3`；`vault_cost × (1 − 0.20 − 0.01*m)`，下限 0.50 |
| `g_mastery` | 精研 | 核心精研 | 10 | 同版核心 | 跟核心 | — | m 0–10 |

精研（金）：稅收 每 5 級 每座金庫 +1（m10 → +2）；賞金 每級 +2%（m10 → ×1.50）；金庫 每級 金庫造價／升級 −1%（m10 → ×0.70）。

> 金幣 ranks 用 4+1／3+2 而唔係塔怪 3+2／2+3：強每級要＝小 2 倍（起步 +6 vs +3；收入 +2 vs +1），同時小合 5、強合 5。

#### 5.4.5 `GameData` 常數同 `talent_mods(spent)`

```gdscript
const TALENT_LEVEL_CAP := 30
const TALENT_TREES := ["tower", "monster", "gold"]
const TALENT_TREE_NAMES := {"tower": "塔類", "monster": "怪類", "gold": "金幣"}
const TALENT_TREE_SHORT := {"tower": "塔", "monster": "怪", "gold": "金"}
const TALENT_TREE_ACCENT := {"tower": Color("#86cdf5"), "monster": Color("#ff9f43"), "gold": Color("#ffd166")}
const TALENT_CORE_COST := 10
const TALENT_MASTERY_MAX_RANK := 10
const TALENT_TIER_POINTS := {"small": 5, "strong": 5}
const TALENT_NODES := { ... }   # 每版 small[2] / strong[2] / cores[3] / mastery{}；strong 帶 link；node 有 id, name, max_rank, cost, desc；核心加 mastery_desc
const TALENT_NODE_INDEX := {}   # node_id -> {tree, tier, idx}
const XP_TOTAL_CAP := 4680
const XP_MATCH_BY_RANK := {1: 120, 2: 90, 3: 70, 4: 50}
const XP_OPEN_CHEST := 10
const XP_MISSION := {"daily": 25, "weekly": 75}
const XP_MILESTONE := 50
```

`talent_mods(spent)`（純函式，防禦式讀取；強只計於對應小滿級、核心非法當冇、精研只在 core 非空時計）：

```gdscript
static func talent_mods(spent: Dictionary) -> Dictionary:
    var t := _read_tree_spent(spent, "tower")   # {small:[..], strong:[..], core:"", mastery:0}；clamps + 防禦前置
    # t_s_hp 0, t_s_dmg 1；t_k_hp 0, t_k_dmg 1（link 0->0, 1->1）
    var t_hp := 1.0 + 0.03 * s0 + 0.06 * k0
    var t_dmg := 1.0 + 0.02 * s1 + 0.04 * k1
    var t_interval := 1.0
    var t_build := 1.0
    var t_upgrade := 1.0
    var m := t.mastery
    if t.core == "break":
        t_dmg *= 1.0 + 0.15 + 0.015 * m
    elif t.core == "swift":
        t_interval = max(0.50, 1.0 - 0.15 - 0.006 * m)
    elif t.core == "artisan":
        t_build = max(0.50, 1.0 - 0.15 - 0.005 * m)
        t_upgrade = max(0.50, 1.0 - 0.20 - 0.015 * m)

    # monster：m_s_hp 0, m_s_spd 1；m_k_hp 0, m_k_spd 1
    var m_hp := 1.0 + 0.03 * s0 + 0.06 * k0
    var m_spd := 1.0 + 0.02 * s1 + 0.04 * k1
    var m_armor := 0.0
    var m_upgrade := 1.0
    var wave_count := BASE_WAVE_COUNT
    var wave_hp := 1.0
    var wave_leak := 0
    if core == "beast":
        m_hp += 0.20 + 0.02 * m
        m_armor = 1.0
    elif core == "warlord":
        m_spd += 0.12 + 0.01 * m
        m_upgrade = 0.75
    elif core == "tide":
        wave_count = BASE_WAVE_COUNT + 1
        wave_hp = 1.10 + 0.01 * m
        wave_leak = 1

    # gold：g_s_start 0, g_s_income 1；g_k_start 0, g_k_income 1
    var start_gold := 3 * s0 + 6 * k0       # 0..30
    var income := 1 * s1 + 2 * k1           # 0..5
    var bounty_mult := 1.0
    var vault_bonus := 0
    var vault_cost := 1.0
    if core == "tax":
        income += 2
        vault_bonus += int(floor(float(m) / 5.0))
    elif core == "bounty":
        bounty_mult = 1.30 + 0.02 * m
    elif core == "vault":
        vault_bonus += 3
        vault_cost = max(0.50, 1.0 - 0.20 - 0.01 * m)

    return {
        "tower_hp_mult": t_hp, "tower_damage_mult": t_dmg, "tower_interval_mult": t_interval,
        "tower_build_mult": t_build, "tower_upgrade_mult": t_upgrade,
        "monster_hp_mult": m_hp, "monster_speed_mult": m_spd, "monster_armor_bonus": m_armor,
        "monster_upgrade_mult": m_upgrade,
        "base_wave_count": wave_count, "base_wave_hp_mult": wave_hp, "base_wave_leak_bonus": wave_leak,
        "start_gold_bonus": start_gold, "income_bonus": income, "bounty_mult": bounty_mult,
        "vault_bonus": vault_bonus, "vault_cost_mult": vault_cost,
        "core": {"tower": t.core, "monster": core, "gold": core},
    }
```

- `_read_tree_spent(spent, tree)`：缺欄位補 0／空陣列；small clamp 0..max；strong clamp 0..max 並在對應 small 未滿時歸 0；core 非合法 id 當空；core 為空或前置未齊時 mastery 歸 0；mastery clamp 0..10。
- `identity_talent_mods()`：回 `talent_mods({})`（AI 用）。
- cross-tree 無乘算：塔／怪／金三組獨立；金庫版只改金庫，唔改塔費。

#### 5.4.6 `simulation.gd` hooks

| 位置 | 改法 |
|---|---|
| `PlayerState` | 加 `var talent_mods: Dictionary = {}` |
| `start_match(seed_val, options)` | `var t = options.get("talents", {})`；index 0 人類：`p.talent_mods = GameData.talent_mods(t)`；AI：`GameData.identity_talent_mods()`；開局資金 `p.gold = START_GOLD + int(p.talent_mods["start_gold_bonus"])`（AI 0） |
| `GameData.tower_damage_of(owner, type, level)` | `base * owner.talent_mods.tower_damage_mult`（owner null／AI → 1.0） |
| `GameData.tower_max_hp_of(owner, type, level)` | `× tower_hp_mult` |
| `GameData.monster_max_hp_of(owner, type, level)` | `× monster_hp_mult` |
| `_effective_interval(tower)` | 現有 pct 算出後再 `× tower_interval_mult`，最後 `max(0.05, …)`（下限沿用） |
| `_action_build` | `max(1, int(round(def.cost * tower_build_mult * (vault_cost_mult if type=="vault" else 1.0))))` |
| `_action_upgrade` | `max(1, int(round(tower_upgrade_cost(def, level+1) * tower_upgrade_mult * (vault_cost_mult if type=="vault" else 1.0))))` |
| `_action_upgrade_monster` | `max(1, int(round(monster_upgrade_cost(type, next) * monster_upgrade_mult)))` |
| `spawn_monster_at` | 人類擁有者：`hp_mult *= monster_hp_mult`；`speed_mult *= monster_speed_mult`；`armor_bonus += monster_armor_bonus` |
| `_update_base_wave` | 人類擁有者：`count = base_wave_count`；`hp_mult = stats.hp_mult * base_wave_hp_mult`；`leak_bonus = stats.leak_bonus + base_wave_leak_bonus`；事件 count 用實際 spawn 數 |
| `income_per_tick(player)` | `player.income + vault_income_bonus(player) + int(player.talent_mods.income_bonus)`（AI 0） |
| `vault_income_bonus(player)` | 每座金庫 `def.income_bonus + (level−1)*2 + int(talent_mods.vault_bonus)`；Lv3／Lv5 複利沿用 |
| `_kill_monster` | 人類防守方且 bounty > 0：`bounty = max(1, int(round(bounty * bounty_mult)))` |

- `tower_range_of(type, level)` 唔改（無射程天賦）。
- snapshot：`new_match_options()` 傳 `talents = talent.spent.duplicate(true)`；對局中唔再讀 meta。
- 新開局：`start_match` 重置 `talent_mods`；AI 用 identity。

#### 5.4.7 存檔 v5、遷移、API

**`PROFILE_VERSION := 5`**；profile payload 新增：
```json
"talent": {
  "xp": 0,
  "spent": {
    "tower":   {"small": [0, 0], "strong": [0, 0], "core": "", "mastery": 0},
    "monster": {"small": [0, 0], "strong": [0, 0], "core": "", "mastery": 0},
    "gold":    {"small": [0, 0], "strong": [0, 0], "core": "", "mastery": 0}
  }
}
```
- `create_initial_talent()` → `{"xp": 0, "spent": create_initial_spent()}`。
- **遷移**：
  - `raw_version >= 5`：照讀舊欄位 ＋ `talent = normalize_talent(raw.get("talent", {}))`。
  - `raw_version == 4`：照讀舊欄位（現有邏輯不變）＋ `talent = create_initial_talent()`；`migrated_from_legacy = true`；唔 backfill。
  - `raw_version < 4`：行 `_migrate_v3_to_v4()` 後**再** `talent = create_initial_talent()`（清走 `_check_milestones` 可能派嘅 XP）；`migrated_from_legacy = true`。
  - `_reset_defaults()`：`talent = create_initial_talent()`、`migrated_from_legacy = false`。
  - `load_profile()`：`migrated_from_legacy` → `save_profile()`（原子寫入 v5）；舊欄位全保留（銀幣、寶石、卡牌、星級、任務、成就、里程碑）。
- **`normalize_talent(raw)`**：
  1. 非 Dictionary → `create_initial_talent()`。
  2. `xp = clamp(int(raw.get("xp", 0)), 0, XP_TOTAL_CAP)`（非數值當 0）。
  3. 每 tree：small 取 2 個 int clamp 0..max；strong 取 2 個 int clamp 0..max，若 `small[link] < small max` → 該 strong 歸 0；core 只接受該版 3 個合法 id，否則 `""`；mastery int clamp 0..10，若 core 為空或 `small_sum < 5` 或 `strong_sum < 5` → core `""`、mastery 0。
  4. 若 `spent_points(out) > level_from_xp(xp)` → `out = create_initial_spent()`（保留 xp）。
  5. 回 `{"xp": xp, "spent": out}`。
- **XP／等級 helper**：`xp_need(level)`（升下一級需要，Lv30 回 0）、`xp_for_level(level)`（累積，Lv1 0）、`level_from_xp(xp)`（1..30；封頂 30）、`_add_xp_raw(n)`（clamp 封頂，回實際加咗幾多）、`add_xp(n)`（`_add_xp_raw` 後 `_check_progress()`）。
- **API**（`GameMeta`）：

| 函式 | 回傳／行為 |
|---|---|
| `talent_points_total()` | `level_from_xp(talent.xp)`（1..30） |
| `talent_points_used()` | 三版 small＋strong 各 rank ＋ core 10（有揀）＋ mastery |
| `talent_available()` | `talent_points_total() − talent_points_used()` |
| `talent_can_buy(node_id)` | `{ok, reason, id, tier, tree, cost}`；見 5.3 |
| `talent_buy(node_id)` | 見 5.3；成功即 `save_profile()` |
| `talent_core_state(tree, core_id)` | `chosen`／`locked_core`／`locked_prereq`／`points`／`available`／`unknown` |
| `talent_reset()` | 免費重置 spent、保留 xp；`save_profile()`；`{ok, refunded}` |
| `talent_state()` | `talent` 深拷貝（`xp`, `spent`） |
| `talent_tree_state(tree)` | `{used, available, core, core_state: {core_id: state}, small_sum, strong_sum}` |
| `normalize_talent(raw)` | 見上 |
| `talent_snapshot()` | `talent.spent.duplicate(true)` |
| `talent_short_summary()` | 例：「塔：破陣＋精研 4｜怪：小 5・強 5｜金：—」；完全冇點 →「—」 |
| `new_match_options()` | 加 `"talents": talent_snapshot()` |
| `identity_talent_mods()` | `GameData.talent_mods({})` |

- `talent_short_summary()` 每版：有 core → `核心名`＋（mastery > 0 `＋精研 m`）；無 core 但有 spent → `小 %d・強 %d`；完全 0 → `—`。三版以「｜」分隔。
- **XP hooks**：
  - `apply_match(result, seed_val, forfeit)`：`if not forfeit:` 內、`_check_progress()` 前 `_add_xp_raw(XP_MATCH_BY_RANK.get(rank, 0))`；回傳加 `xp_match`（名次 XP；封頂後仍顯示名次 XP 但 `xp` 0）、`xp`（今場實際入帳）、`level_before`、`level_after`、`levels_gained`、`points_gained`（＝levels_gained）；forfeit 全部 0。
  - `open_chest()`：成功路徑 `_add_xp_raw(XP_OPEN_CHEST)` 後 `_check_progress()`；回傳可加 `xp`。
  - `claim_mission(kind, id)`：成功路徑 `_add_xp_raw(XP_MISSION[kind])` 後 `_check_progress()`；回傳加 `xp`。
  - `_check_milestones()`：`new_count > 0` → `_add_xp_raw(XP_MILESTONE * new_count)`；回傳加 `xp`。
  - 所有 XP 變動後 `_check_progress()` 存檔（沿用）；`_add_xp_raw` 唔自己存。

#### 5.4.8 示範 build（30 點，Lv30）

> small／strong 陣列次序：塔 `[堅壁, 鋒刃]`／`[鐵壁, 重刃]`；怪 `[強軀, 快足]`／`[厚骨, 迅足]`；金 `[起步, 精算]`／`[厚蓄, 善算]`。

| Build | 分配 | 點數 | 核心狀態 |
|---|---|---|---|
| A 塔破陣＋怪小強 | 塔：堅壁 3、鋒刃 2、鐵壁 2、重刃 3、破陣 → 20；怪：強軀 3、快足 2、厚骨 2、迅足 3 → 10 | 20＋10 = 30 | 塔 `chosen`；怪 3 核 `points`；金 3 核 `points` |
| B 怪獸王＋金小強 | 怪：強軀 3、快足 2、厚骨 2、迅足 3、獸王 → 20；金：起步 4、精算 1、厚蓄 3、善算 2 → 10 | 20＋10 = 30 | 怪 `chosen`；金 `points`；塔 `points` |
| C 金賞金＋精研 10 | 金：起步 4、精算 1、厚蓄 3、善算 2、賞金 → 20；金精研 10 → 10 | 20＋10 = 30 | 金 `chosen`（精研 10）；塔／怪 `points` |
| D 三版小強平均（0 核心） | 塔小強 10、怪小強 10、金小強 10 | 10＋10＋10 = 30 | 9 核心全部 `points`（前置已滿、可用 0；**唔係** `locked_prereq`） |
| E 兩核心反證 | 塔破陣 20 後嘗試點怪核心 | 可用 10 | 怪 3 核 `locked_prereq`（怪未點）；若先點怪小強 5 仍 `locked_prereq`；`talent_buy("beast")` 回 `locked`／`points`（視前置） |
| F 重置 | 任何 build → `talent_reset()` | refunded = used（30），available 回 30 | spent 全清、xp 保留 |
| G 半核心轉線 | 塔破陣 20 後重置 → 怪獸王 20＋金小強 10 | 30 | 塔 `locked_prereq`、怪 `chosen`、金 `points` |

> 修正 v1：Build D 嘅 9 核心狀態由 `locked_prereq` 改為 `points`（前置已滿、可用 0）。

#### 5.4.9 局內效果驗證例（測試用）

| 項目 | 輸入 | 期望 |
|---|---|---|
| 箭塔 Lv1 傷害（破陣精研 10） | 基礎 11 | `11 × 1.16 × 1.30 = 16.588`（取整沿用現有 round；測試用 approx） |
| 箭塔傷害（破陣 m0） | 11 | `11 × 1.16 × 1.15 = 14.674` |
| 箭塔傷害（只小強 10） | 11 | `11 × 1.16 = 12.76` |
| AI 箭塔傷害 | 11 | 11 |
| 箭塔 HP（小強滿） | 160 | `160 × 1.21 = 193.6 → round 194` |
| 箭塔 interval（疾風 m10／m0） | 0.7 | `0.7 × 0.79 = 0.553`／`0.7 × 0.85 = 0.595` |
| 巧築 m10 造箭塔／升級 | 40／72 | `40 × 0.80 = 32`；`72 × 0.65 = 46.8 → 47`；m0：34／`72 × 0.80 = 57.6 → 58` |
| 金庫造價（vault m0／m10） | 75 | `75 × 0.80 = 60`／`75 × 0.70 = 52.5 → 53` |
| 獸王滿 HP／armor | grunt 16 | `16 × 1.61 = 25.76 → 26`；armor +1 |
| 督軍滿 移速／升級費 | — | `× 1.38`；`monster_upgrade_cost × 0.75` |
| 潮湧滿 基礎波 | 10 隻、HP 16 | 11 隻；`16 × 1.21 × 1.20 = 23.232 → 23`；leak +1 |
| 開局資金 | 150 | 金小強滿 `150 + 12 + 18 = 180` |
| 每 tick 收入（稅收 m0／m10） | 12 | `12 + 5 + 2 = 19`；m10 金庫每座 `+5+2+2=9` |
| 金庫結算（vault 滿） | 每座 5 | 每座 8（`5+3`） |
| 賞金（賞金滿） | 擊殺 bounty | `× 1.50` |
| snapshot 隔離 | `new_match_options()` 後改 meta | 對局中用嘅 snapshot 唔變 |
| AI identity | 同上 | AI 所有 mod 1.0／0 加成 |

### 5.5 Asset manifest

- **無新 bitmap／無新音效**。全部 `_draw()` 向量；Noto Sans TC 沿用；accent `#86cdf5`／`#ff9f43`／`#ffd166`；hover `#a5e6ff`；鎖 `#151c2c`／`#22304a`。
- 重用 `sfx click`（成功加點／重置／開 overlay）、`sfx error`（失敗）、`_toast(text, color)`。
- 新增檔案：無。新增 const：見 5.4.5。

### 5.6 測試計劃

| 測試檔 | 現有 | 新增 cases | 目標 |
|---|---|---|---|
| `tests/test_meta.gd` | 674 | xp_need／xp_for_level 錨點；level_from_xp 封頂；XP 來源（名次、箱、日／週、里程碑、成就 0）；forfeit 0；v4→v5 遷移（舊欄位保留、Lv1、1 點、`migrated_from_legacy`）；v3→v5 清 XP；`normalize_talent`；24 節點 id；`talent_can_buy` 各 reason；9 核心 `core_state`；build A–G；`talent_short_summary`；v5 round-trip | ~820 |
| `tests/test_sim.gd` | 968 | `talent_mods` 公式（9 核心、精研 0/5/10、下限 0.50）；5.4.9 全部驗證例；snapshot 隔離；AI identity；`tower_range_of` 不變；`_effective_interval` 疊乘；怪 HP／speed／armor；潮湧 count／hp／leak；金 開局／收入／金庫／賞金；`vault_cost` 同巧築疊乘 | ~1,070 |
| `tests/test_ai.gd` | 414 | AI 唔受天賦影響；AI 行為照舊 | ~420 |
| `tests/test_ui.gd` | 736 | 8 卡 rect（三欄 × 4 區塊）；精研 10 pips；卡狀態色／tag；重置掣 disabled；toast 文案；HELP_TEXTS 14；K 開關；結算 y520／y548；暫停摘要 fit；截圖 39；01_menu 重影 | ~840 |
| 合計 | 2,792 | — | **~3,150** |

### 5.7 截圖計劃（34 → 39）

| # | 檔名 | 內容 |
|---|---|---|
| 01 | `01_menu.png`（重影） | 主選單左上入口「天賦　Lv 12 · 可用 3 點」 |
| 35 | `35_talents_lv1.png` | 新檔 Lv1、1 點、全鎖（小可點） |
| 36 | `36_talents_build_a.png` | Build A：塔破陣 20＋怪小強 10 |
| 37 | `37_talents_build_c_mastery.png` | Build C：金賞金＋精研 10（10 粒金 pip） |
| 38 | `38_result_xp.png` | 結算：歷練 +120、升至 Lv X（天賦點 +1） |
| 39 | `39_pause_talents.png` | 暫停頁底部「已啟用天賦：…」一行 |

### 5.8 README 更新

- v0.14.0；「局外成長」段：Lv1–30、每級 1 點、三層（小／強／核心＋精研）、9 核心名、重置免費、只影響人類、金幣＝局內資金；存檔 v5（舊檔由 Lv1 起、無追溯）；K 鍵；HELP_TEXTS 14；截圖 39 張；測試 ~3,150。

### 5.9 分 phase 實作

- **Phase 1（邏輯）**：`game_data.gd`（TALENT_*、talent_mods、XP 常數）；`meta.gd`（v5、talent 欄、遷移、normalize、API、XP hooks）；`simulation.gd`（PlayerState.talent_mods、hooks）；`tests/test_meta`＋`test_sim`＋`test_ai`。
- **Phase 2（UI＋文件）**：`main.gd`（menu 入口、K、overlay、`_draw_talents`、helpers、click、toast、結算、暫停、HELP_TEXTS 14）；`tests/test_ui`；截圖 39 張；README；v0.14.0。**唔自動 commit／release**，等 Raymond 話。

## 6. 驗收 checklist

- [ ] Lv1 新檔有 1 點；Lv30 累積 4,680、30 點（`test_meta`）。
- [ ] 30 點總數；兩核心買唔到；點完核心剩 10；單版全投 30；三版 0 核心 30（build A–G）。
- [ ] 9 核心全部可買、互斥可重置；24 節點 id 齊。
- [ ] `talent_can_buy` 6 個 reason 正確；UI toast 文案對應。
- [ ] normalize：非法 core／強前置／超支 → 清；保留 xp。
- [ ] v4→v5 舊欄位全保留、Lv1、1 點、無 backfill、自動存 v5；v3→v5 清 XP。
- [ ] `new_match_options` 帶 snapshot；AI identity；對局中 snapshot 不變。
- [ ] 5.4.9 全部數值驗證例 pass。
- [ ] UI：三欄 8 卡 rect、pips、鎖、hover 全句、重置免費即時、K／Esc、結算／暫停文案、HELP_TEXTS 14。
- [ ] 截圖 39 張（含重影 01_menu）；README 更新。
- [ ] 無新 bitmap／新音效；1600×900 可讀（`_fit_text` 無溢出）。

## 7. 未解問題／風險

1. **局內顯示（拍板 #7 未覆）**：暫定開局 toast＋暫停一行；如要常駐 HUD chip，加喺暫停按鈕旁（低成本）。
2. **新節點名**：堅壁／鋒刃／鐵壁／重刃／強軀／快足／厚骨／迅足／起步／精算／厚蓄／善算／核心精研——待 Raymond 過目。
3. **舊檔玩家**：由 Lv1 開始可能反彈；日後可考慮一次性和解（例如首次登入送 1 箱），今版唔做。
4. **獸王護甲 +1 係質變**：對低傷多次攻擊（炮塔）影響大；如太強改 +0.5 或改 +5% HP。
5. **精研卡高度 56**：三欄 8 卡密度高；後備：精研改細卡 40（10 粒 pip 改「m／10」文字）。
6. **`_effective_interval` 疊乘**：現有 pct（怪 buff／塔 debuff）要先後次序固定並測試；加 `max(0.05, …)`。
7. **怪 HP 一致性**：`spawn_monster_at` 同 `monster_max_hp_of` 兩處乘 `monster_hp_mult` 要一致；基礎波只另乘 `base_wave_hp_mult`。
8. **改檔玩家**：normalize 清非法、保留 xp；超出點數清 spent；唔會 crash。
9. **觀戰／聯賽**：鏡像／聯賽唔帶天賦（identity）；如要帶另議。
10. **`_fit_text` 截斷**：長效果文字（巧築精研 10 級描述）要用 264 闊；測試無「…」出現。
11. **金幣版通脹**：稅收 19／tick 對塔經濟影響要實測；如過強把 `income_bonus` 上限降 1。
12. **跨樹乘算**：已明文禁止（塔／怪／金獨立），實作唔好加乘。

## 8. 同 v1 差異

| v1 | v2 |
|---|---|
| 基礎 2×5＋核心 10＋進階 2×5（10＋10＋10） | 小 5＋強 5＋核心 10＋精研 10 |
| 12 基礎／進階名（護甲、射程、攻速、學徒、熟練、裝甲、迅捷、野性、富商、建造、投資、抄金） | 12 個新小／強名（堅壁、鋒刃、鐵壁、重刃、強軀、快足、厚骨、迅足、起步、精算、厚蓄、善算）；射程天賦取消 → `tower_range_of` 唔改 |
| 基礎／進階無前置 | 強需對應小滿；核心需小 5＋強 5；精研需核心 |
| 核心 10 點，無精研 | 核心 10＋精研 0–10（核心層延伸） |
| 單版容量 20 | 單版容量 30（＋精研 10） |
| 金 基礎 5 級／進階 5 級 | 金 小 4＋1／強 3＋2（保「強＝小 2 倍」＋合 5） |
| 稅收 +3／tick；潮湧 12 隻、+15%、leak +1 | 稅收 +2／tick；潮湧 11 隻、+10%、leak +1 |
| 獸王 HP +20%、護甲 +1 | 同（精研每級 +2% HP） |
| 督軍移速 +12%、升級費 −25% | 移速 +12%、升級費 ×0.75（−25%）；精研每級 +1% 移速 |
| 破陣／疾風／巧築精研 | 同（破陣 +1.5%／疾風 −0.6%／巧築 −0.5%・−1.5%） |
| 有 `XP_BACKFILL` 追溯 | 刪除；舊檔 Lv1、1 點、無 backfill |
| 測試 2,792 → ~3,080；截圖 34 → 38 | 2,792 → ~3,150；截圖 34 → 39 |
| 示範 build D 9 核心 `locked_prereq` | 改 `points`（前置已滿、可用 0） |

**下一步**：等 Raymond 睇 v2；實作完後交 design-research 做 `review.md`（對照本檔 5.1–5.7＋截圖 35–39）。
