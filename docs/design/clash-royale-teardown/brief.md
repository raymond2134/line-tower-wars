# Brief — Clash Royale 獎勵／貨幣／卡片／升級機制拆解

| 欄位 | 內容 |
|---|---|
| 日期 | 2026-12-24 |
| 專案 | line-tower-wars（v0.9.0） |
| 類型 | 遊戲設計研究（reference teardown）／進度與經濟設計 |
| 狀態 | draft — 待 Raymond 過目 |
| 相關文件 | `docs/design/shards-progression/brief.md`、`docs/design/shards-progression/design-pack.md`、`README.md` |

## 點解做（問題／目標）

`shards-progression` v2 已經定咗 LTW 自己一套碎片／5★／萬能／寶箱經濟，但係好多設計選擇（成本曲線、保底、里程碑、滿星後去處）都係第一次拍板，未同一個成熟嘅商業遊戲經濟對照過。

Clash Royale（CR）係最接近嘅同類：卡牌收集、碎片合成、寶箱、升星、稀有度分層。但 CR 喺 2025–2026 經歷咗大改（移除定時寶箱、加 Lucky Chests、上限升到 L16、改用 Collection Level），網上好多資料仍然寫舊制。目標係：

1. 用 **2026-12 現行** CR 嘅實際數字，拆解貨幣、獎勵來源、卡片系統、升級曲線同心理設計。
2. 分出邊啲機制適合 LTW 嘅 **單機／AI 對戰**（唔係線上 PvP），邊啲只係為線上營運／真錢變現而生，唔應該照搬。
3. 對照現有 `shards-progression`，出 2–4 個具體、可以實作嘅改善建議。

## 使用者／情境

- **Raymond**：設計決定者，會用呢份嘢決定 LTW 進度經濟要唔要改、改幾多。
- **設計／實作 agent**：日後改 `shards-progression` 或寫新 feature 時，可以查返 CR 嘅做法同埋「唔好抄」嘅清單。
- 情境：v1 經濟已實作（v0.9.0），未開始做新一輪平衡／playtest。

## 現狀（LTW）

- 32 張卡（12 塔 + 20 怪），五階：木／銅／銀／金／鑽；寶箱權重 45/27/16/9/3（總 700）。
- 每場 1 箱 × 3 抽，每抽 +1 碎片；5★ 重複 1:1 轉同階萬能；萬能只可升星、同階、唔可解鎖。
- 解鎖成本 U：木 5／銅 5／銀 4／金 3／鑽 2；升星 step B：木 10／銅 10／銀 8／金 6／鑽 4；5★ 上限。
- 屬性倍率 1.00/1.15/1.30/1.45/1.60；局內最高 Lv 1–2★ Lv3、3–4★ Lv4、5★ Lv5；Lv3/Lv5 有特殊效果（Lv5 取代 Lv3）。
- 起始解鎖 12 張；全 32 張 5★ = 2,547 碎片 ≈ 110.3h @5 min/場（瓶頸鑽階）；全解鎖 ≈ 5.3h；starter 12 全 5★ ≈ 33.6h。
- 冇真錢商店、冇體力、冇 PvP；目標係單機／AI 對戰嘅收集節奏。

## 限制

- 只可以用公開資料（官方公告／支援中心、wiki、RoyaleAPI、攻略站）。今次 WebFetch 被擋，只能靠 WebSearch 摘要，**未逐頁核對**；所有數字要標可信度。
- CR 改版密，2025 年前嘅文章好多已過時；需要區分「現行」「舊版」「未查證」。
- 只寫 `docs/design/`；唔改 production code、README、設定。
- 研究時間：一個工作 session。

## 成功標準（checklist）

- [ ] 每個關鍵數字有來源 URL + 版本／日期；明確標 [A] 官方／[B] 社群／[C] 舊版／[D] 推算。
- [ ] 涵蓋 7 個範圍：貨幣、獎勵來源、卡片系統、升級曲線／time walls／F2P、心理設計、LTW 啟示、未解問題。
- [ ] 老實講來源衝突（卡數、Full Evo 機率、F2P 時間等），唔作數。
- [ ] 有「可借用 vs 唔宜照搬」表，逐項講原因同適合單機／AI 定只適合線上 PvP。
- [ ] 2–4 個 LTW 改善建議：改乜、數值方向、成本／風險、同現有 brief 邊條衝突、優先次序。
- [ ] design-pack 開頭有 10–15 行一頁摘要。

## 參考／偏好

- `/home/raymond/design/taste.md`：原創、暖色石質 UI、1600×900、唔抄商業素材／名字。
- `/home/raymond/design/decisions.md`：2026-12-23 收藏 redesign 方向 A；5★／萬能／起始 12 張已拍板。
- `shards-progression` brief Q1–Q11 與 design-pack §5.2.8 levers：唔好提出要重寫經濟嘅方案。

## 範圍

**In：** CR 2026-12 現行經濟（金幣、寶石、卡牌、Wild Cards、Evo Shards、Hero Coins、Crystals、Star Points、Trade Tokens、Clan War Medals、event tokens）；獎勵來源；卡片系統與特殊卡（Mirror／Evolution／Heroes／Tower Troops／Champion）；升級成本表與 F2P 時間；心理設計；LTW 對照與建議。

**Out：** CR 戰鬥數值／卡組 meta；Supercell 商業財務；LTW 實作 code、新玩法模式設計（只列遠期想法）；其他 Supercell 遊戲（Clash of Clans 等）。

## 交付

- `docs/design/clash-royale-teardown/brief.md`（本檔）
- `docs/design/clash-royale-teardown/design-pack.md`（主體）
