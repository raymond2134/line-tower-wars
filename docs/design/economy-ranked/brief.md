# Design Brief — 帳號經濟（銀幣＋寶石）＋ 非同步聯賽（economy-ranked）

- 日期：2026-12-24
- 專案：line-tower-wars（設計基準 v0.9.0；含 shards-progression v2 設計）
- 類型：遊戲設計（經濟／進度）＋ 系統設計（聯賽排行榜）＋ UI/UX
- 問題／目標：
  1. 現時進度只有「碎片」一條軌：解鎖要碎片、升星要碎片，冇任何帳號級通用貨幣，玩家打完局嘅回報只有寶箱。加入**帳號銀幣**做第二條軌：解鎖同升星改為「碎片＋銀幣」雙軌成本。
  2. 現時只有單機對局，冇任何跨局目標。加入**非同步聯賽**：每場對 AI 嘅名次換聯賽分 → 段位 → 月度結算，令「打完一場」有短期目標，「玩一個月」有中期目標。
  3. 加入**寶石**（F2P 可賺、遊戲內冇內購）做高級貨幣：可以用嚟買寶箱、指定碎片、銀幣、裝飾，提供「選擇」而唔係純隨機。
  4. 解決新舊貨幣撞名：現時局內「金幣」同名；帳號貨幣改叫「銀幣」，局內「金幣」改叫「資金」，兩者分開。
- 使用者／情境：玩家打完一場（5 分鐘）→ 結算見銀幣、寶箱、聯賽分變動 → 開箱拎碎片＋銀幣 → 收藏頁用「碎片＋銀幣」解鎖／升星 → 間中入聯賽頁睇段位同榜 → 每月 1 號開 game 自動見上個月結算同獎勵。
- 現狀（相關檔案／截圖）：
  - `scripts/meta.gd`：存檔 v3（`PROFILE_VERSION := 3`），`profile.json` 原子寫入（`.tmp` → `.bak`）、v1/v2 normalizer、碎片／萬能碎片／解鎖／升星／開箱／牌組 preset；**未有**銀幣、寶石、聯賽、成就、里程碑欄位。
  - `scripts/game_data.gd`：局內經濟常數（`START_GOLD 150`、`BASE_INCOME 12`、`INCOME_TICK 20`、`INCOME_TICK_FAST 10`、`INCOME_FAST_AT 600`）、`AI_PLAN := [null, "normal", "hard", "easy"]`、五階、`TIERS`、tower tier、`COL_*`；局內字串用「金」（例如 `"vault": "金庫塔"`、`"gold": "金幣不足"`、多處 `"N 金"`）。
  - `scripts/simulation.gd`：`start_match(seed, options)` 只讀牌組／星級／隨機化；AI 難度硬編 `GameData.AI_PLAN`；無 `ai_plan` option；無帳號獎勵邏輯。
  - `scripts/main.gd`：`_draw()` 向量 UI；`_show_result()`（結算：派 1 箱，寫 `last_result_*`）；`_draw_result_overlay()`（panel `Rect2(440,170,720,540)`，行 y520 寶箱、y548 觀戰／勝者，掣 y600）；`_draw_collection_card()` 五態（locked／unlockable／normal／ready／max）；確認小窗 520×444（`Rect2(540,228,520,444)`）；詳情 modal `Rect2(568,140,464,620)`；主選單四粒掣（400／474／538／602）同底部提示行。
  - 設計文件：`docs/design/shards-progression/design-pack.md`（成長模型 §5.2.8、Q1–Q11）、`docs/design/shards-progression/ui-spec-v2.md`、`docs/design/clash-royale-teardown/design-pack.md`（§7.4）。
  - 截圖：`screenshots/13_collection.png`、`14_collection_chest.png`、`17_collection_filter.png`、`18_collection_detail_tower.png`、`19_collection_detail_monster.png`（今次未重新開圖，數字以 source 為準）。
- 限制：
  - 1600×900、Godot 4.8、GDScript、`_draw()` 自訂向量 UI、Noto Sans TC；唔加 dependency、唔加 bitmap、唔加 server／帳號系統。
  - 單機存檔：只改本機 `profile.json`（v3 → v4），必須保留所有舊進度、原子寫入、`.bak` fallback。
  - 保留 32 張卡（12 塔／20 怪）、五階、寶箱權重（怪 45／27／16／9／3、塔 25，總 700）、每場 1 箱 3 抽、萬能碎片 1:1、5★ 上限、牌組 6+6。
  - 唔加時間閘／體力（已否決）；唔加每日任務／簽到 FOMO（建議）；月度排名獎勵每月派一次可以。
  - 只出設計文件；唔改 `scripts/`、`scenes/`、`assets/`、README、設定。
  - 原創：參考只借結構／節奏，唔可以抄商業素材、名字、角色、UI 像素。
- 成功標準（可驗收）：
  - 貨幣命名唯一、唔撞現有字串；銀幣／寶石／聯賽分／段位各有清楚來源、用途、上限。
  - 一張完整銀幣成本表（解鎖＋每星一步）、來源表、成長曲線（公式、總量、時間、瓶頸、±20% 敏感度）、寶石來源用途匯率、通脹控制。
  - 聯賽：入場定級、計分公式（名次、連勝、墊底保護、每日遞減）、段位表、升跌護段、幽靈玩家規則（種子、命名、誠實標示）、月度重置時間／軟重置公式／獎勵表／佔收入比例、存檔 v4 schema 同遷移、極端情況。
  - UI 規格精確到 rect／字級／顏色／狀態，包括聯賽頁、結算 modal、商店、結算 overlay、收藏卡面六態、詳情同確認小窗改動。
  - 方向比較（每個題目 2–3 個真正不同方向）＋推薦＋「幾時揀另一個」。
  - 「待 Raymond 拍板」清單（每項有預設）；衝突／取代舊決定逐項標明；驗收 checklist；實作影響檔案（只列）。
- 參考／偏好：`/home/raymond/design/taste.md`、`/home/raymond/design/decisions.md`；docs 風格（粵語書面、表格為主、一頁摘要 ≤15 行）。
- 範圍：
  - In：帳號銀幣（成本、來源、遷移）、寶石（來源、用途、匯率）、銀幣／碎片瓶頸同節奏、聯賽（分數、段位、幽靈玩家、結算、獎勵）、存檔 v4、相關 UI 規格、方向比較、驗收。
  - Out：程式實作、對局模擬改動（AI 難度 option）、真人連線／server／排行榜後端、正式內購、裝飾美術 production（只列 Phase 2 選項）、局內經濟重平衡（只改名）。

## 已確認決定（Raymond，2026-12-24）

1. 先出 design pack，Raymond 揀方向後才實作。
2. 保留 shards-progression：碎片解鎖＋升星＋萬能碎片＋5★；**每個解鎖／升星變「碎片＋銀幣」雙軌成本**；銀幣＝帳號永久貨幣。
3. 寶石＝F2P 可賺嘅高級貨幣（本作冇內購）；來源：成就、里程碑、聯賽、每日等；用途：買寶箱、指定碎片、裝飾。
4. PvP＝**非同步排行榜**：AI 對局名次 → 聯賽分 → 段位；榜上係本機幽靈玩家；每月結算重置；單機存檔、冇 server。
5. 延續舊決定：唔加時間閘／體力；月度排名獎勵每月派一次可以。

## 今次明確推翻嘅舊決定（必須喺文件標明）

| 舊決定 | 出處 | 新決定 |
|---|---|---|
| 「唔加帳號金幣」（現稱銀幣） | `clash-royale-teardown/design-pack.md` §7.4 | **推翻**：加帳號銀幣，做解鎖／升星第二軌 |
| 「唔做月度 Ranked reset」 | 同上 §7.4 | **推翻**：做月度聯賽 + 軟重置 + 月度獎勵 |
| teardown 另兩項仍然有效 | §7.4 P2（鑽石 pity）、P3（溢出→裝飾） | 維持唔做（P2 撞 Q9；P3 裝飾只列 Phase 2、默認唔做） |
