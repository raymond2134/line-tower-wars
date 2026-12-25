# Design Pack — Clash Royale 獎勵／貨幣／卡片／升級機制拆解

| 欄位 | 內容 |
|---|---|
| 日期 | 2026-12-24 |
| 專案 | line-tower-wars（v0.9.0） |
| 類型 | 參考拆解（reference teardown）＋ 對 LTW 嘅設計啟示 |
| 狀態 | draft — 待 Raymond 過目 |
| 關聯 | `docs/design/clash-royale-teardown/brief.md`、`docs/design/shards-progression/design-pack.md` |
| 對象版本 | Clash Royale 2026-12 現行（L16 世代、Lucky Chests、Collection Level） |

> **資料方法聲明（請先讀）**
> 2026-12-24 用 WebSearch 搜公開資料。**WebFetch 全部被擋**（Supercell、Supercell Support、Fandom、RoyaleAPI、DeckAI 等域名都回 "Unable to verify if domain is safe to fetch"），所以今次**冇逐頁核對**，所有數字來自搜尋結果摘要；每項都標來源編號，URL 見 §9（對應 §9 的 [A1]…[C3]），查證日期一律 2026-12-24，版本以來源標題／日期為準。
> 可信度標籤：**[A] 官方**（Supercell 公告／支援中心）｜**[B] 社群**（Fandom、RoyaleAPI、攻略站、第三方經濟分析）｜**[C] 舊版／可能過時**（多為 2025 年前文章）｜**[D] 本文推算／未查證內部知識**。同一個數字如有衝突，會喺 §8 統整，唔會偷偷揀一個。

---

## 0. 一頁摘要（2026-12 現行）

1. 今次拆嘅係 **2026-12 現行 CR**（L16、Lucky Chests、Collection Level），唔係網上最常見嘅「4 格定時寶箱」舊制。
2. 2025-03-31 係分水嶺：寶箱格數／計時／鑰匙、Season Shop、Daily Tasks、Banner Tokens 全部移除；獎勵改為即時派發（[A3][A4]）。
3. 現行節奏係「**即時抽箱 + 每日首 4 勝 + 賽季 Pass + 收藏軌**」；寶箱唔再卡時間，改為卡**每日場次**。
4. 貨幣大幅收斂：金幣、寶石、卡牌 copies、Wild Cards、Evo Shards、Hero Coins 為核心；Crystals 只做外觀出口；Star Points 仍在但來源極窄（[A19][B3][B18]）。
5. 升級仍然係「**卡量 + 金幣**」雙軌；L16 後 L12 起所有 rarity 金幣同價，L15→16 = 90k→120k（[A2][B8]）。
6. 單卡 L1→16：Common 要 23,086 張／365,625 金；Champion 只要 41 張／335,000 金；**卡量差 563 倍**，瓶頸係卡源唔係金幣（[A2][B8]，本文加總）。
7. 卡池約 123–127 張（含 4 張 Tower Troops），5 個 rarity；起始等級 Common 1／Rare 3／Epic 6／Legendary 9／Champion 11（[B5][B12][B13]）。
8. Magic Lucky Chest 有 4 次 tap、最多 5★；1★ 起步時 31.64% 留 1★、43.04% 2★、20.25% 3★、4.06% 4★、1.01% 5★；4★ 起步有 4% 上 5★（[A5][B1][B9]）。
9. 每日 F2P 主收入 = 首 4 勝各 1 個 Magic Lucky Chest；舊「3 勝 Lucky Drop」／Daily Tasks 講法已過時（[A5][A7][A8]）。
10. Pass Royale 90 級、約 $11.99／季；Gold Pass 已移除；免費軌約 75 Hero Coins + 少量 gems／Wild Shards（[A13][B9][B10]，[C] 舊價）。
11. F2P 時間：一套競技 deck 12–18 個月、全 max 3–4 年（樂觀）至 10+ 年（第三方）；**互相矛盾**，用 45M 金幣 ÷ 100–200k/月 做算術係 19–38 年，見 §5.5（[B11][B14][B15]）。
12. 心理設計：星級抽箱（variable reward + near-miss）、4★/5★ 稀有、每日 4 勝上限、賽季 FOMO、月度排名 reset；**冇體力**（[A5][B15][C3]）。
13. 2025–26 方向係「**減負 + 拉長天花板**」：移除時間閘／魔法物品／XP，加 catch-up 同 Collection Level 獎勵，同時把上限由 L15 升到 L16、加 Hero 同 Evo（[A1][A9][A11][A18][A24]）。
14. 對 LTW：現時 110.3h 全 5★ 比 CR 快 50–100 倍，**唔應該照搬 CR 嘅 treadmill**；值得借保底、帳號里程碑、滿星出口、機率透明；唔好借真錢商店、體力、PvP 通脹（§7）。

---

## 1. 範圍、方法與版本時間線

### 1.1 方法

- 搜尋主題：CR 2026 現行貨幣、Lucky Chests 機率、L16 升級成本、Collection Level、Hero Coins、Evo shards、Star Points／Trade Tokens 現況、F2P 時間、舊寶箱循環、心理設計文章。
- 數字處理：優先用官方公告／支援中心；官方冇嘅用 RoyaleAPI／Fandom；第三方攻略站只作方向性；矛盾處保留兩邊。
- 本文件只做**設計研究**，唔係 CR 完整 database；所有「本文推算」都標 [D]。

### 1.2 版本時間線（只列同經濟有關）

| 日期／版本 | 改動 | 對經濟嘅影響 | 來源 |
|---|---|---|---|
| 2024-09（舊聞） | Gold Pass 移除，只留 Diamond Pass | 付費軌收窄；舊文章仍寫 Gold Pass | [C][B10] |
| 2025-03-31 April Update | 移除寶箱格數／計時／鑰匙、Season Shop、Daily Tasks、Banner Tokens；舊鑰匙每把換 5,000 金，上限 30 把 = 150,000 金 | 由「時間閘」轉「即時獎勵 + 每日上限」 | [A3][A4] |
| 2025-10 October Update | Lucky Chests 上線（Standard／Magic／Seasonal），每日首 4 勝各 1 個 Magic Lucky Chest | 抽箱即時化；星級 upgrade 成為核心 suspense | [A5][A7][A8] |
| 2025-11-24 | 等級上限升 L16；移除 Books、Magic Coins、Elite Wild Cards；寶石可直接完成升級；Ranked 曾封頂 L15 至 2026-05 | 天花板拉長；資源種類再收斂 | [A1][A2][A25] |
| 2025-11 | Ranked（Path of Legends）獎勵削減、移除 EWC 相關獎勵 | 排名模式回報下降 | [B][A25]，中等信心 |
| 2026-02 | 公佈 Hero Coins 自選解鎖、duplicate protection（少於 60 張 max 卡時唔派已滿卡） | 隨機改自選；減少 wasted drop | [A9] |
| 2026-03-16 | 移除隨機 Hero summon；Hero 用 200 Hero Coins 自選 | 「隨機高影響解鎖」正式被棄用 | [A10] |
| 2026-03 | Trophy Road 改為 0–14,000 | 中段獎勵集中喺 12k–14k | [A26] |
| 2026-05-26 | Collection Level 取代 XP 同 King's Journey；Mastery 改 gold-only；Ranked 入場 13,500；Trophy Road 季節段 14,000–15,000；Ranked 解除 L15 封頂 | 進度可視化由「King Level」變「收藏總分」 | [A11][A27] |
| 2026-06 | Collection Level catch-up rewards 測試 | 追進度 cushion | [A12] |
| 2026-11-09 | Evo Mirror、Evo Giant 上線 | Evo 系統繼續擴張；Evo Mirror 可複製成 Evolved 形態 | [A28][A29][B22] |
| 2026-12 | Royal Market 活動（季節性 token／市集） | 活動 token 通常會過期 | [B]，低信心 |

> 提醒：2025 年前嘅文章（甚至 2025 上半年）仍然大量寫「4 格寶箱 + 3 勝 Lucky Drop + Daily Tasks + Gold Pass」。呢啲喺 2026-12 已經唔成立，本文件標 [C]。

---

## 2. 貨幣體系

### 2.1 現行貨幣總表（2026-12）

| 貨幣 | 主要來源 | 用途 | 可兌換性 | soft／hard 角色 | 通脹／sink | 來源 |
|---|---|---|---|---|---|---|
| **金幣 Gold** | 對戰、Lucky Chests（主要 1–3★）、Pass、Trophy Road、Mastery、Challenges、Clan Wars、捐卡、Shop 免費禮 | 升級卡、Shop 買卡、捐卡 | 可用寶石買金；上限 5,000,000，到頂後勝利／寶箱停派金 | Soft；升級主 sink，同時係 Shop 定價單位 | 最大 sink = L12–16 升級（單卡 365k）；cap 防通脹 | [A2][A6][B8][B11] |
| **寶石 Gems** | Pass、Trophy Road、Collection Level 里程碑、成就／活動、Shop（真錢） | 買 Shop offer、即刻完成升級、跳 Pass 級、入 Challenges、買金 | 可買金／買時間，唔可逆 | Hard（真錢錨） | 約 500 gems／$4.99；Pass Diamond 約 $11.99／季 [C] | [B10][B15]，價格低信心 |
| **卡牌 Copies** | 寶箱、Shop、Pass、Trophy Road、捐贈、Clan Wars、Mastery | 升級（同 rarity 同名卡） | 滿等後 overflow → Crystals；Trade Token 可換卡 | Soft；按 rarity 分層 | 升級卡量（Common 23,086／Champion 41）；overflow 有出口 | [A2][A19][B8] |
| **Wild Cards** | Pass、Trophy Road、Lucky Chests（4–5★）、Collection Level | 代替**同 rarity** 任何卡 copies | 唔可跨 rarity；可補任何卡 | Soft，rarity-bound choice currency | 主要用喺高 rarity 卡；滿等卡唔再收 | [A9][B6] |
| **Evo Shards（specific + Wild Shards）** | Evo Box（3★=1、4★=2、5★=6）、Lucky Chests 4–5★、Pass、Trophy Road | 6 個解鎖一個 Evolution | Wild Shards 可補任何 Evo；上限 6，overflow 儲起；多餘 specific shards 自動轉 card copies | 收集型 unlock currency | Evo slot 每副牌限 1；40+ Evolutions；Full Evo 機率來源衝突（5.0% vs 9.5%） | [A2][B1][B6]，衝突見 §8 |
| **Hero Coins** | 免費 Pass（約 75／季）、Arena 5 送 200、舊玩家一次性 200、重複 Hero 轉換 | **只解鎖 Hero**（200 自選），唔係升級 currency | 上限 200；overflow 1:1 轉 gem | 一次性解鎖 currency；刻意設上限 | 解鎖後 Hero 跟 base card 用金幣／copies 升 L16；duplicates 轉 Hero Coins + base cards | [A10][B6] |
| **Crystals** | 滿等卡 overflow 轉換：Common 1／Rare 6／Epic 60／Legendary 600／Champion 1,200；活動 | 只買外觀（emote、banner、tower skin） | 唔可換戰力 | 外觀出口，隔離戰力通脹 | 純 cosmetic sink；與進度脫鈎 | [A19][A23] |
| **Star Points** | Arena 5 解鎖；主要靠**捐贈滿等卡**換 gold + Star Points | 卡 Lv7+ 外觀星級：5,000／10,000／20,000（合 35,000） | 純外觀，唔可換戰力 | 外觀 currency；cap 5,000,000 | XP 移除後來源極窄；舊「升級／捐贈得 XP」已過時 | [B3][B18] |
| **Trade Tokens** | 舊有：Clan Wars／活動／Shop；**2025-10 後常規來源不明**，Fandom 一度寫不可獲得 | 同 clan 換卡（需 King Level 16+；36h 自動取消並退 token） | 每 rarity 上限 10；多出換金：Common 250／Rare 500／Epic 1,000／Legendary 2,000 | 半退役 currency | 交易本身係 sink；上限防止囤積 | [A22][B21]，不確定 |
| **Clan War Medals** | Clan Wars | **只用嚟計分／排名，唔係可消費貨幣** | 唔可兌換 | 進度指標，非 currency | 冇 sink（唔係錢） | [A14] |
| **Event Tokens** | 季節活動（例：2026-12 Royal Market） | 活動商店兌換 | 通常會過期；token 唔跨季 | 季節性 soft currency | 過期即成 sink；實際名稱／匯率變動大 | [B]，低信心 |
| **已移除：Keys** | 舊寶箱即開 | 已廢 | 2025-03-31 每把換 5,000 金（上限 30 把） | 已退場 | — | [A3][A4] |
| **已移除：Magic Items（Books、Magic Coins、Elite Wild Cards）** | 舊 Pass／活動／寶箱 | 舊升級加速 | 2025-11-24 移除；寶石可直接完成升級取代 | 已退場 | — | [A1][A2][A18] |
| **已移除：Season Shop／Banner Tokens／Daily Tasks** | 舊賽季系統 | 已廢 | 2025-03-31 移除 | 已退場 | — | [A3][A4] |
| **唔存在：Raid Medals** | — | 係 Clash of Clans，唔係 CR | — | — | 常見混淆，特別註明 | [D] |

### 2.2 貨幣設計觀察

1. **2025–26 係「收斂 + 隔離」**：砍走 Keys、Magic Items、Season Shop、Banner Tokens；保留嘅外觀貨幣（Crystals、Star Points）同戰力完全分開，唔可以換金／卡。咁樣令「付費／收集」唔會直接倒灌入升級曲線（[A1][A3][A19]）。
2. **Choice currency 取代隨機**：Wild Cards 係「同 rarity 自選」、Wild Shards 係「任何 Evo 自選」、Hero Coins 係「200 自選 Hero」。2026-03 連 Hero 都由隨機 summon 改自選（[A10][B6]）。
3. **上限係設計工具**：Hero Coins cap 200（= 一隻 Hero）、Trade Tokens cap 10/rarity、Star Points cap 5M、Gold cap 5M。上限令玩家唔會囤到爆，亦令 overflow 有明確規則（[A10][A22][B3]）。
4. **冇 energy**：CR 卡嘅係「每日首 4 勝」同「7 小時 request CD」，唔係體力。玩家可以無限打，只係收益遞減（[A5][A15]）。
5. **金幣係雙面刃**：既係升級 sink，又係 Shop 定價單位；5M cap 之後勝利／寶箱停派金，防止金幣貶值（[B11]）。LTW 冇金幣貨幣，呢點唔使跟。

---

## 3. 獎勵來源

### 3.1 現行獎勵來源一覽

| 來源 | 頻率／上限 | 數量／內容 | F2P 價值（粗略） | 備註／可信度 |
|---|---|---|---|---|
| **每日首 4 勝：Magic Lucky Chest** | 每日最多 4 個（首 4 勝各 1） | 1–5★，4 taps；見 §3.2 機率 | 最高：每日穩定抽箱，取代舊 Daily Tasks／3 勝 | [A5][A7][A8]；舊「3 勝」為 [C] |
| **登入 streak／每日免費禮** | 每日 | 小量 gold／卡／gift | 低 | [B16]，低信心；細節賽季變 |
| **Shop 每日輪換** | 24h refresh | 每日 deals、免費 gift、星期日免費 Epic、Hoggy Bank | 中低；免費 gift 係穩定小收入 | [A16][B9]；舊價 [C] |
| **Pass Royale（免費軌）** | 每季 90 級 | 約 75 Hero Coins、2 Wild Shards、100–225 gems、若干 chests | 中；Hero Coins 主力來源 | [A13][B9][B10]；每季內容有變 |
| **Pass Royale（Diamond 付費軌）** | 約 $11.99／季 | 季節自選 Hero／Evo／6 Wild Shards、225–500 gems、5× 3★ Magic Lucky Chests、外觀 | 高（付費）；tier skip 10 gems／crown；Lucky Loop 35 bonus milestones | [B9][B10]；價格 [C] 需核 |
| **Trophy Road** | 一次性 0–14,000（2026-03 起） | 12k–14k 共 28 個 milestones：105k gold、800 gems、800 common wild、140 rare wild、5 common lucky chests、2× 3★；12,975 Evo Box；13,975 5★ chest；另有 gold／卡 | 中高（一次性） | [A26][A27][B9]；分數線改過 |
| **Trophy Road 季節段** | 14,000–15,000（2026-05 起） | 季節性里程碑 | 中 | [A27] |
| **Ranked（Path of Legends）** | 每月 reset、7 league | 一次性約 90k gold；每季約 25k gold + wild cards（中等信心）；2025-11 後削減 | 中；只對 PvP 玩家有意義 | [A25][B]，中等信心 |
| **Mastery** | Arena 4 解鎖；每卡最多 3 組任務 | 每任務 gold-only：4,000／6,000／15,000；舊 gems／wild 移去 Collection Level | 中低（一次性、長線） | [A11] |
| **Challenges** | 常駐 Classic（10 gems）／Mega Draft（50）／Grand（100） | 舊數：Classic 12 勝 2,000 gold + 100 cards；Grand 22,000 gold + 550 cards；等級封頂 11 | 中（技術型玩家） | [A17]，獎勵數字可能 2025-06 後過時 [C] |
| **Clan Wars** | 每週：3 training + 4 battle days；50 人；最少 10 人；Arena 3 解鎖 | 每週 River Chest；任何 league 第 1 名保證 Legendary；建議 ~80 副 deck | 中（需要活躍 clan） | [A14] |
| **捐贈／Card Requests** | 每 7h 可 request；每日 donation cap 跟 Arena：90／180／270／360 | request：Common 4／Rare 2／Epic 1（Sunday）；Legendary／Champion 唔可 request | 中低；主要靠 clan | [A15]；捐 max 卡得 gold + Star Points |
| **Collection Level 里程碑** | 一次性；2026-05-26 起 | gems、wild cards、5★ chests、evo boxes、banners、tower skins；2026-06 加 catch-up rewards 測試 | 中高（一次性 catch-up） | [A11][A12] |
| **Hero 一次性** | Arena 5 送 200 Hero Coins；舊玩家再送 200 | 直接解鎖 1 Hero（自選） | 高（一次性） | [A10][B6] |
| **Evo 來源** | Evo Box、4–5★ Lucky Chests、Pass、Trophy Road | 6 shards 解鎖 1 Evo；Wild Shards 可補 | 中高 | [A2][B6] |
| **活動／季節（Album、Road to Victory、Royal Market）** | 季節性 | event tokens、外觀、卡／箱 | 變動大 | [B]，低信心；token 通常過期 |

### 3.2 Lucky Chests：星級與機率

**機制**：Lucky Chest 一打開就決定起始星級，然後有若干次 tap／upgrade 機會升星（Magic 4 taps，最多 5★；Standard 最多 4★、冇 5★）。玩家見到「差一級就上 5★」，形成 near-miss（[A5][B1][B9]）。

**Magic Lucky Chest 最終星級機率**（%）

| 起始星級 | 1★ | 2★ | 3★ | 4★ | 5★ | 備註 |
|---|---:|---:|---:|---:|---:|---|
| 1★ | 31.64 | 43.04 | 20.25 | 4.06 | 1.01 | 最常見起步；5★ 約 1% |
| 2★ | — | 33.36 | 45.59 | 19.71 | 1.34 | 46% 機會上 3★ |
| 3★ | — | — | 40.96 | 56.97 | 2.07 | 過半上 4★ |
| 4★ | — | — | — | 96.00 | 4.00 | 4% 上 5★ |
| 5★ | — | — | — | — | 100.00 | 已頂 |

來源：[A5][B1][B9]；每行合計 ≈100%，屬 [B] 級整理。

**Standard Lucky Chest**（最多 4★，1★ 起步）：1★ 31.44／2★ 45.71／3★ 18.53／4★ 4.32；冇 5★（[A5][B1]）。

**獎勵類型機率**（Chest Level 13+；%）。原表欄位有錯位風險，以下按每行合計 ≈100% 重建；當作方向性，唔好當精確 law（[A6][B1]）。

| 星級 | Gold | Common | Rare | Epic | Legendary | Champion | Wilds | Evo | 外觀 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 1★ | 50.00 | 25.89 | 24.11 | — | — | — | — | — | — |
| 2★ | 38.46 | 20.11 | 18.72 | 18.86 | — | — | — | — | 3.85 |
| 3★ | 28.85 | 18.75 | 17.46 | 17.59 | 10.41 | 3.10 | — | — | 3.85 |
| 4★ | — | 16.44 | 15.30 | 15.42 | 9.12 | 2.72 | C8.0／R7.5／E7.0／L6.5／Ch6.5 | 2 shards 5.5 | — |
| 5★ | — | 16.02–16.58 | 14.91–15.43 | 15.02–15.55 | 8.89–9.20 | 2.65–2.74 | 4.0–9.0 | Full Evo 5.0 或 9.5（衝突） | Emote／Banner 3.85 |

觀察：
- **Gold 只喺 1–3★ 出現**；4–5★ 改派卡、Wilds、Evo。即高星箱唔會「浪費」喺金幣（[B1] 表）。
- 5★ 頂級獎勵有兩個來源版本（Full Evo 5.0% vs 9.5%），見 §8；唔影響「5★ 好稀有」嘅結論。
- 數量會跟 Chest Level／Arena 放大，呢度只列機率。

### 3.3 舊寶箱系統（2025-03-31 前，歷史）

| 項目 | 舊制 | 已改為 |
|---|---|---|
| 格數 | 4 格，同時只解 1 個 | 已移除 |
| 循環 | 240 箱：180 Silver、52 Gold、4 Magical、4 Giant（[B2]） | 即時 Lucky Chests |
| 計時 | Silver 3h／Gold 8h／Magical 12h／Giant 24h（Legendary／Super Magical 24h） | 無計時 |
| 即開 | 寶石或鑰匙 | 鑰匙 5,000 金換、上限 30 把 |
| Pass 加速 | 可加速／排隊 | — |
| 相關 | Season Shop、Daily Tasks、Banner Tokens | 一併移除 |

來源：[A3][A4][B2]；舊制數字屬 [C]（歷史用）。教訓：CR 自己都嫌時間閘太重，2025 年親手拆咗；LTW 唔應該走返轉頭。

### 3.4 F2P 價值觀察

- 每日最穩定嘅 F2P 收入係 **4 個 Magic Lucky Chests**；其餘（Pass 免費軌、Trophy Road、Collection Level）係「賽季／一次性」。
- 冇體力、冇每日入場費；理論上打得幾多場都得，但收益集中喺首 4 勝。
- 真正卡進度嘅係「卡源 + 金幣」同「時間」；付費主要買**加速**（寶石完成升級、Pass 多箱、Shop 卡），唔係買 exclusive 卡（大部分卡都 F2P 解鎖，[A9]）。

---

## 4. 卡片系統

### 4.1 Rarity 總表（2026-12）

| Rarity | 卡數（127 拆法） | 卡數（123 拆法） | 起始等級 | 解鎖 | 每副牌限制 | 可 request | 備註 |
|---|---:|---:|---:|---|---|---|---|
| Common | 30 | 29 | L1 | 早期 Training Camp | — | 4／7h | 卡量需求最大（23,086 張） |
| Rare | 31 | 31 | L3 | 早期 | — | 2／7h | |
| Epic | 34 | 33 | L6 | Arena 6 | — | 1／7h（Sunday） | |
| Legendary | 24 | 22 | L9 | Arena 11（3,400 盃） | — | 唔可 | |
| Champion | 8 | 8 | L11 | Arena 16（5,500 盃） | 1 | 唔可 | 3-card cycle ability |
| Tower Troops | 4（含喺拆法？） | 4 | 跟 King Tower | 寶箱／Shop／活動 | 1 | — | 計入收藏 |
| **合計** | **127** | **123** | | | | | 123 = 可入牌組；127 = 連 4 Tower Troops |

來源：[B4][B5][B12][B13][B20]；兩套卡數並存（§8）。分類：90 troops／21 spells／12 buildings／4 tower troops（[B13]）。

### 4.2 解鎖與競技場

- 最後一個「解鎖新卡」嘅 Arena = Arena 18（6,500 盃）；之後嘅 Arena 只出獎勵／功能（[B5][B12]）。
- Champion 每副牌限 1；Tower Troop 每副牌限 1；Evolution 每副牌限 1；Hero 每副牌限 1（Hero slot Arena 5；Wild slot Arena 10；2026 初約 9+ Heroes）[A10][B6]。
- 牌組 8 張卡（+ 1 Tower Troop／Hero／Evo 槽位嘅形式視版本）；Champion 唔可以多過 1（[B5][B6]）。

### 4.3 等級上限：King Tower／Collection Level

- 卡等上限 **L16**（2025-11-24 起）；2025-11 至 2026-05 期間 Ranked 封頂 L15（[A1][A2][A27]）。
- 2026-05-26 前：King Tower level 限制卡等；King Tower 經 XP／King's Journey 升。
- 2026-05-26 後：**Collection Level** 取代 XP 同 King's Journey：
  - Collection Level = 全部卡等級總和 + 每個 Evo +5 + 每個 Hero +5；每次 upgrade +1（當時 125 張卡）[A11]。
  - King Tower level 由收藏進度推導：Lv16 = 14 張 Lv15+；Lv15 = 13 張 Lv14+；Lv14 = 12 張 Lv13+；Lv2 = 9 張 Lv1+（[A11][A21]）。
  - 新功能改由 Arena 解鎖，唔再綁 King Tower。[A11]
  - Collection Level milestones 派 gems、wild cards、5★ chests、evo boxes、banners、tower skins；2026-06 測試 catch-up rewards。[A11][A12]
- 呢個設計嘅意思：**進度分數 = 收藏廣度 + 深度**，而唔係單純「打幾多場」。對 LTW 嘅「總星數」里程碑有直接參考價值（§7.5 P1）。

### 4.4 特殊卡／系統互動

| 系統 | 規則 | 同其他系統互動 | 來源 |
|---|---|---|---|
| **Mirror（鏡像法術）** | 複製上一張打出的卡，等級 +1（上限 L16）；唔可以複製 Champion（舊 wiki 講法） | 係 Epic spell，自己都要升等；Evo Mirror（2026-11）可以複製成 Evolved 形態，即使嗰張卡冇放 Evo slot／未解鎖該 Evo，只需該卡有 Evo；2 cycle 充能；可同時場上出現 Hero + Evo 版本 | [B24][B22][A28][A29]；Champion 限制屬 [B/C] |
| **Evolution** | 6 Evo shards 解鎖一個 Evo；每副牌 1 個 Evo slot；40+ Evolutions | Wild Shards 可補任何 Evo（上限 6、overflow 儲起）；多餘 specific shards 自動轉 card copies；Evo Box 3★=1／4★=2／5★=6；4–5★ 箱可出 Full Evo（5.0% vs 9.5% 衝突）；Evo Mirror 例外地可「借用」未解鎖 Evo | [A2][B6][B22] |
| **Heroes** | Base card 嘅「金色形態」；200 Hero Coins 自選解鎖；**唔係獨立升級線**，跟 base card 用金幣／copies 升到 L16 | 每副牌 1 Hero slot（Arena 5）；Hero Coins 上限 200、overflow 1:1 gem；免費 Pass 約 75／季；Arena 5 送 200；重複 Hero 轉 Hero Coins + base cards；2026-03-16 移除隨機 summon；Royal Market／活動可出 | [A10][B6]；重複轉換細節 [B] |
| **Tower Troops** | 4 張；每副牌限 1；**等級跟 King Tower**，唔使獨立升 | 由 Lucky Chests／Shop／活動取得；計入 Collection Level | [A20][B5] |
| **Champion** | 8 張；每副牌限 1；3-card cycle ability；起始 L11；Arena 16 解鎖 | 唔可 request；base Mirror 唔複製（[B/C]）；Evo Mirror 對 Champion 嘅行為未經官方確認 | [A21][B5][B24] |
| **Overflow／Duplicate** | 滿等卡 copies → Crystals（C 1／R 6／E 60／L 600／Ch 1,200）；2026-02 duplicate protection：少於 60 張 max 卡時，寶箱唔派已滿卡 | 滿等卡捐贈 → gold + Star Points；Wild Cards 唔會派已滿卡 | [A9][A19][A23][B3] |
| **Star Levels** | 卡 Lv7+；Star Level 1／2／3 要 5,000／10,000／20,000 Star Points（合 35,000）；純外觀 | XP 移除後主要靠捐 max 卡賺 Star Points | [B3][B18] |

---

## 5. 升級曲線、time walls、F2P

### 5.1 金幣成本（每級，2025-11 L16 版）

| 目標等級 | Common | Rare | Epic | Legendary | Champion |
|---|---:|---:|---:|---:|---:|
| L2 | 5 | — | — | — | — |
| L3 | 20 | — | — | — | — |
| L4 | 50 | 50 | — | — | — |
| L5 | 150 | 150 | — | — | — |
| L6 | 400 | 400 | — | — | — |
| L7 | 1,000 | 1,000 | **400** | — | — |
| L8 | 2,000 | 2,000 | 2,000 | — | — |
| L9 | 4,000 | 4,000 | 4,000 | — | — |
| L10 | 8,000 | 8,000 | 8,000 | **5,000** | — |
| L11 | 15,000 | 15,000 | 15,000 | 15,000 | — |
| L12 | 25,000 | 25,000 | 25,000 | 25,000 | 25,000 |
| L13 | 40,000 | 40,000 | 40,000 | 40,000 | 40,000 |
| L14 | 60,000 | 60,000 | 60,000 | 60,000 | 60,000 |
| L15 | 90,000 | 90,000 | 90,000 | 90,000 | 90,000 |
| L16 | 120,000 | 120,000 | 120,000 | 120,000 | 120,000 |
| **合計** | **365,625** | **365,600** | **364,400** | **355,000** | **335,000** |

來源：[A2][B8][B20]；粗體 = 該 rarity 第一步例外（Epic L7 400、Legendary L10 5,000）。L12 起所有 rarity 同價。Rare 合計 365,600 與逐項相加吻合；個別轉載表見 365,620，屬 ±20 排版差異（[D] 核算）。

### 5.2 卡量成本（copies，每級）

| 目標等級 | Common | Rare | Epic | Legendary | Champion |
|---|---:|---:|---:|---:|---:|
| L2 | 2 | — | — | — | — |
| L3 | 4 | — | — | — | — |
| L4 | 10 | 2 | — | — | — |
| L5 | 20 | 4 | — | — | — |
| L6 | 50 | 10 | — | — | — |
| L7 | 100 | 20 | 2 | — | — |
| L8 | 200 | 50 | 4 | — | — |
| L9 | 400 | 100 | 10 | — | — |
| L10 | 800 | 200 | 20 | 2 | — |
| L11 | 1,000 | 300 | 30 | 4 | — |
| L12 | 1,500 | 400 | 50 | 6 | 2 |
| L13 | 2,500 | 550 | 70 | 9 | 5 |
| L14 | 3,500 | 750 | 100 | 12 | 8 |
| L15 | 5,500 | 1,000 | 130 | 14 | 11 |
| L16 | 7,500 | 1,400 | 180 | 20 | 15 |
| **合計** | **23,086** | **4,786** | **596** | **67** | **41** |

來源：[A2][B8][B20]；[D] 逐項加總核對。

### 5.3 總成本與邊際增長

| 指標 | 數值 | 備註 |
|---|---:|---|
| Common 卡量／金幣 | 23,086／365,625 | 卡量係 Champion 嘅 563 倍 |
| Rare 卡量／金幣 | 4,786／365,600 | |
| Epic 卡量／金幣 | 596／364,400 | |
| Legendary 卡量／金幣 | 67／355,000 | |
| Champion 卡量／金幣 | 41／335,000 | |
| 最後 2 級（L15→16）金幣 | 90k + 120k = 210,000 | 佔單卡金幣 57.4% |
| 最後 4 級（L13→16）金幣 | 40+60+90+120 = 310,000 | 佔 84.8% |
| 全 127 張金幣（按 127 拆法推算） | 約 45.9M | 30C×365,625 + 31R×365,600 + 34E×364,400 + 24L×355,000 + 8Ch×335,000；[D] |
| 8 卡一套 deck 金幣 | 約 2.925M | 第三方數字（[B15]）；用均價 ~365.6k×8 約 2.925M，吻合 |
| 金幣上限 | 5,000,000 | 到頂後勝利／寶箱停派金（[B11]） |

觀察：金幣曲線喺 L12 之後爆炸，但對 Common 卡嚟講，**卡量（23,086）先係真正牆**；Champion 就反過來，金幣牆（335k）同 41 張卡都唔算誇張，因為卡源極稀少。CR 用「掉落權重 + rarity 起始等級」去抵銷卡量差異，而唔係調金幣。

### 5.4 Time walls（2026-12 現行）

| 牆 | 上限／CD | 影響 | 來源 |
|---|---|---|---|
| 每日 Lucky Chest | 首 4 勝、每日 4 個 Magic | 主要卡／金收入；打多過 4 場冇箱 | [A5][A7] |
| Card request | 每 7 小時 1 次；Common 4／Rare 2／Epic 1（Sun） | 長線卡源；Legendary／Champion 唔可 request | [A15] |
| Donation cap | 每日 90／180／270／360（跟 Arena） | 捐卡賺金／Star Points 有上限 | [A15] |
| 金幣 cap | 5,000,000 | 到頂停派金 | [B11] |
| 賽季 Pass | 90 級／季；tier skip 10 gems／crown | 付費加速；免費軌有限 | [A13][B10] |
| 月度 Ranked reset | 每月 | 排名獎勵要重打；loss aversion | [B] |
| 寶箱計時／體力 | **冇**（2025-03-31 已移除） | 唔再卡時間；改成卡每日 4 勝 | [A3][A4] |
| 公會捐贈／Clan Wars | 每週 4 battle days；24h | 需要活躍 clan；單機玩家冇 | [A14] |

CR 嘅「牆」大部分係**每日／每週收益上限**，唔係「唔課金就唔准玩」。呢點對 LTW 嘅單機節奏好重要：LTW 冇每日 reset，所以唔應該照搬每日上限。

### 5.5 F2P 時間、付費加速與算術檢查

**第三方講法（全部 [B]，互相衝突）**

| 來源 | 講法 | 備註 |
|---|---|---|
| TrophyCoach | 一套競技 deck 12–18 個月；全 max 5–7 年；金幣收入 80–120k／月；Pass 約 18–24 個月 | [B15] |
| Clash Markets | 全 max 3–4 年 F2P | 較樂觀 [B14] |
| IGItems | 全 max 10+ 年；全 127 卡金幣 ~45M；全滿 ~$14,500（~2M gems）；一個 deck ~$940 | [B11] |
| Timesaver | Pass 約 $11.99／季（~$145／年） | [B10] |
| PocketGamer | 2025–26 進度 overhaul 係減負 + catch-up | [B17] |

**本文算術檢查（[D]）**

| 情境 | 需要金幣 | @100k／月 | @200k／月 | 對第三方講法嘅意思 |
|---|---:|---:|---:|---|
| 一套 8 卡 deck | 2.925M | 29.3 個月 | 14.6 個月 | 如果月入 100–120k，要 24–29 個月，唔係 12–18 個月；要 12–18 個月就需 ~162–244k／月 |
| 全 127 卡 | ~45.9M | 37.5 年 | 18.8 年 | 即使月入 200k 都要近 19 年；「3–4 年」需要 ~1M／月；「10+ 年」較接近算術 |
| Pass 玩家（假設 2× 收入） | 45.9M | 18.8 年 | 9.4 年 | 「Pass 約 18–24 個月」只可能係講一套 deck，唔係全 max |

結論：**第三方 F2P 時間唔可以照信**；「全 max 3–4 年」同 45M 金幣、80–120k／月 嘅講法算術上唔相容。CR 官方從來冇公佈「全 max 需幾多年」。本文只採用「一套 deck 以年計、全 max 以十年計」嘅方向性結論，唔用精確年數。

付費加速倍數：官方冇公開；Pass + 額外箱 + 寶石完成升級，粗略 1.5–3×（[D] 估算），但唔建議引用。

---

## 6. 數值／心理設計

| Pattern | CR 做法 | 證據 | 適合 LTW？（單機／AI vs 線上 PvP） | 備註 |
|---|---|---|---|---|
| **Variable reward** | Lucky Chest 起始星級 + tap 升星，最終 1–5★ | [A5][B1] | 適合（單機） | LTW 寶箱已係隨機抽；可加「升星 suspense」而唔影響機率 |
| **Near-miss** | 4★ 起步 4% 上 5★；1★ 起步 1.01% 上 5★；見到差一級 | [A5][B9] | 適合（但要節制） | 單機冇消費壓力；「差少少」係樂趣，唔係逼課 |
| **Suspense／儀式** | 4 taps、逐級揭曉、動效 | [A5][B9] | 適合（單機） | LTW `_draw()` 可做簡單翻牌／星級升級動效；成本中 |
| **Endowed progress** | 箱起步已有 1★；多數會升到 2–3★ | [B1] | 適合 | 已有「每抽 +1 碎片」；可考慮首箱保底 2★ 之類（唔建議額外） |
| **Loss aversion** | 月度 Ranked reset、聯賽掉分 | [B] | 只適合線上 PvP | 單機冇 ranked，唔好照搬 reset |
| **FOMO** | Season Pass 期限、每日 Shop 輪換、季節 Evo／Hero、活動 token 過期 | [A13][A16][B9] | 只適合線上 PvP／營運 | LTW 單機冇季節壓力；錯過嘅內容應該可以日後取得 |
| **Daily caps／energy** | 每日 4 勝箱、7h request、每日 donation cap；**冇 energy** | [A5][A7][A15] | 只適合線上（或者完全唔要） | 單機用家可以一日爆玩；上限會令人煩 |
| **Social／clan** | 捐卡、Clan Wars、trade | [A14][A15] | 只適合線上 | LTW 單機／AI 冇 clan |
| **P2W 界線** | 付費買加速、箱、金；大部分卡 F2P 解鎖；ladder 唔 normalize，Challenges 封頂 L11 | [A9][A17][B15] | 只適合線上（LTW 可借「normalized 模式」概念） | LTW 冇真錢商店，根本唔應該有 P2W |
| **Duplicate protection** | 2026-02：少於 60 張 max 卡時唔派已滿卡 | [A9] | 適合（單機） | LTW 已有 5★ 重複轉 1:1 萬能；可再加「唔會派已滿卡」？ |
| **Deterministic／choice** | Evo Box 固定 shard；Hero 200 幣自選；Wild Cards 同 rarity 自選 | [A10][B6] | 適合（單機） | LTW 萬能係同階自選；可加帳號里程碑固定派 |
| **Cap／overflow** | Hero Coins cap 200、Trade Token cap 10、Star Points cap 5M、Gold cap 5M；overflow 轉換 | [A10][A19][A22][B3] | 適合（單機） | LTW 5★ 滿星轉萬能、萬能滿？→ 見 §7.5 P3 |
| **Transparent odds** | 官方支援中心有 drop rate 表；Challenges／箱資訊公開 | [A6] | 適合（單機） | LTW rules modal 已有權重（700）；可加「平均幾箱」 |
| **減負 + 拉天花板** | 移除時間閘、魔法物品、XP；加 catch-up 同 CL 獎勵；同時升 L16 | [A1][A3][A11] | 適合（方向） | LTW 應該「減摩擦」而唔係「加時間閘」 |
| **Normalized challenge** | Challenges 卡等封頂 L11；Ranked 另計 | [A17] | 適合（單機／未來） | LTW 可做固定 1★／3★ 牌組試煉（§7.5 P4） |
| **Power treadmill** | L16 + Evo + Hero 持續拉高 collection 需求 | [A1][B6] | 唔適合（單機） | LTW 5★ 已封頂；唔好再加 L17 |

---

## 7. 對 line-tower-wars 嘅啟示

### 7.1 LTW 現狀快照（v0.9.0，`shards-progression` v2）

| 項目 | LTW 數值 |
|---|---|
| 卡數 | 32（12 塔 + 20 怪）；新檔解鎖 12（default decks），20 locked |
| 五階權重 | 木 45／銅 27／銀 16／金 9／鑽 3；每張塔權重 25；總權重 700 |
| 每場 | 1 箱 × 3 抽；每抽 +1 碎片 |
| 解鎖成本 U | 木 5／銅 5／銀 4／金 3／鑽 2 |
| 升星 step B | 木 10／銅 10／銀 8／金 6／鑽 4；star cost = B × (target−1) |
| 5★ 成本（木／銅） | 2★ 10、3★ 20、4★ 30、5★ 40；全 32 張 5★ = 160 星 |
| 萬能 | 5★ 重複 1:1 轉同階萬能；只可升星、同階、唔可解鎖；混合支付原始先、萬能補尾 |
| 局內等級 | 1–2★ Lv3、3–4★ Lv4、5★ Lv5；Lv3／Lv5 特殊效果（Lv5 取代 Lv3） |
| 全 32 張 5★ | 2,547 碎片；瓶頸鑽階 1,324 箱 ≈ 110.3h @5 min／場（4–6 min = 88.3–132.4h） |
| 解鎖全 20 張 | ≈ 64 箱 ≈ 5.3h |
| Starter 12 全 5★ | 1,140 碎片；銀瓶頸 240／0.596 ≈ 403 箱 ≈ 33.6h |
| 單張鑽階怪 0→5★ | 3,267 箱 ≈ 272.2h |

### 7.2 最重要嘅節奏判斷

LTW 全 5★ = **110.3h**（約 22 個 5 分鐘 session）；CR 全 max = **以年計**（第三方 3–10+ 年，算術上 19–38 年）。就算只比「一套 deck」：CR 12–18 個月 vs LTW starter 12 全 5★ 33.6h。LTW 快咗 **50–100 倍**。

所以：
- **唔好**因為 CR 有 L16／Evo／Hero 就加新天花板；LTW 嘅 5★ 封頂 + Lv5 效果已經夠。
- **唔好**加時間閘（寶箱 CD、能量、每日上限）；LTW 係單機，玩家想爆玩就爆玩。
- 可以借嘅係 CR 點樣**減少挫敗**：保底、choice、里程碑、overflow 出口、透明機率。
- LTW 嘅長尾問題唔係「太長」，而係「鑽階 0.159 碎片／箱 + 4★/5★ 30/40 碎片」造成極端變異（單張鑽怪 272h）；可以針對長尾，唔係整體加長。

### 7.3 可借用（mechanism → why → expected effect）

| # | 機制 | 點解適合 LTW | 預期效果 | 成本 | 對應現有系統 |
|---|---|---|---|---|---|
| 1 | **帳號級里程碑（Collection Level analog）** | 單機玩家需要「唔止單卡 5★」嘅長期目標；CR 用總卡等 + Evo/Hero 做 score | 中段有目標、減少只望鑽階；可控制通脹 | 低中 | 可用「已解鎖卡總星數」（起 12★、滿 160★）做 score |
| 2 | **保底／乾旱保護** | CR 有 duplicate protection + Evo Box 固定；LTW 鑽階稀有（5.3%），長尾痛 | 砍極端長尾；平均影響 <2% | 低 | `boxes_since_diamond` |
| 3 | **滿星 overflow 出口** | CR overflow 轉 Crystals；LTW 5★ 重複轉萬能，但當全階 5★ 後萬能無用 | 避免 endgame 貨幣變死；可做外觀 | 低 | 10 同階萬能 → 1 外觀；需改 Q8 |
| 4 | **透明機率／expected boxes** | CR 官方公開 drop rate；LTW rules modal 已有 700 權重 | 玩家理解「幾耐到手」；減少覺得被坑 | 低 | rules modal 加「平均 X 箱」 |
| 5 | **Choice currency（自選）** | CR Hero 由隨機改 200 幣自選；Wild Cards 同 rarity 自選 | 減少隨機挫敗 | 低 | LTW 萬能已係同階自選；可保留 |
| 6 | **Normalized 模式（未來）** | CR Challenges 封頂 L11，保持技術公平 | 未來 PvP／試煉可以用固定星級 | 高 | 新玩法模式（Out of current brief） |
| 7 | **Suspense／升星儀式** | CR 4 taps、星級揭曉 | 抽箱更有記憶點 | 中 | `_draw()` 動效；唔改機率 |
| 8 | **Duplicate protection** | 2026-02 CR 做法；LTW 已有 1:1 轉萬能 | 已解決大部分；可加「已滿卡唔再出」？ | 低 | 改權重池（要小心 Q9） |

### 7.4 唔宜照搬（mechanism → why not）

| 機制 | 唔好照搬嘅原因 | 適合邊種遊戲 |
|---|---|---|
| 4 格寶箱 + 計時 + 鑰匙 | CR 自己 2025-03-31 都拆咗；同單機節奏衝突 | 舊式手遊留存 |
| 真錢商店／寶石買升級／Pass | LTW 冇營運、冇 server、冇付費動機；會破壞「原創單機」定位 | 線上 F2P |
| Energy／每日 4 勝上限／7h request CD | 單機玩家一日爆玩係樂趣；上限只會令人煩 | 線上 F2P |
| 月度 Ranked reset／trophy inflation | 需要線上 PvP 人群；單機冇 ranked | 線上 PvP |
| Clan／捐卡／Trade Tokens／Clan Wars | 需要社群同 server；LTW 係單機 + AI | 線上社交 |
| Season Pass／FOMO／季節限定 Evo／Hero／活動 token 過期 | 單機玩家唔應該因為错过就永久冇；亦唔應該逼每日登入 | 線上營運 |
| L16 天花板／Evo/Hero 持續加層 | LTW 110h 已夠；再加只係 treadmill，而且 32 卡嘅 5★ 封頂好清晰 | 長期線上 |
| 45M 金幣 sink／127 卡池 | LTW 規模細 4 倍、110h 完成；照搬會變十年工程 | 大型線上 |
| 隨機高影響解鎖（舊 Hero summon） | CR 自己 2026-03 都改成 200 幣自選 | 任何（教訓） |
| 金幣做 meta 通用貨幣 | LTW 已有局內 gold 概念；唔好再引入一套帳號金幣，否則同碎片經濟打架 | — |
| Near-miss 變現（用 4★→5★ 差一級去推付費） | 單機冇付費；僅保留「差一級」嘅趣味，唔好加大稀有度去製造 | 線上（但都有道德爭議） |
| 活動 token 過期 | 同上 FOMO；LTW 冇季節 | 線上營運 |

### 7.5 4 個具體改善建議

> 全部只係**建議**，未經 Raymond 批准；改動會影響 `shards-progression` design-pack §5.2.8 嘅 growth curve 同規則，實作前要重新 sim。

#### P1（推薦先做）— 收藏星數里程碑（Collection Star Milestones）

- **改乜**：新增一個 derived score `S = Σ 已解鎖卡星數`（新檔 12 張 × 1★ = 12；全 32 張 5★ = 160）。喺 S = 20、40、60、80、100、120、140、160 設 8 個永久里程碑，自動派一次性萬能碎片（總值 24 片）：

| 里程碑 S | 獎勵 | 累計 |
|---:|---|---|
| 20★ | 2 銀萬能 | 2 銀 |
| 40★ | 2 金萬能 | 2 銀／2 金 |
| 60★ | 2 銀萬能 | 4 銀／2 金 |
| 80★ | 2 鑽萬能 | 4 銀／2 金／2 鑽 |
| 100★ | 2 金 + 2 銀 | 6 銀／4 金／2 鑽 |
| 120★ | 2 鑽 | 6 銀／4 金／4 鑽 |
| 140★ | 2 金 + 2 鑽 | 6 銀／6 金／6 鑽 |
| 160★ | 2 鑽 + 2 金 + 2 銀 | 8 銀／8 金／8 鑽 |

- **數值方向**：8 鑽 + 8 金 + 8 銀 = 24 萬能；估計節省：鑽 8／0.159 ≈ 50 箱（4.2h）、金 8／0.27 ≈ 30 箱（2.5h）、銀 8／0.596 ≈ 13 箱（1.1h）→ 約 **7.8h**；全 5★ 由 110.3h 降到約 **102.5h**（−7%）。鑽階需求 210，8 鑽 = 3.8%（[D] 估算，需 sim 確認）。
- **實作／成本**：profile 加 `milestone_claimed: 0–8`（或直接用 S 對照、auto-grant）；每次 profile load／award 後檢查；舊檔 S 已過門檻就一次性補派（catch-up）。UI 加一個小清單（可放 rules modal 或收藏頁）；唔使新美術。成本低中。
- **風險**：改 growth curve（Q4 model 要重算）；如果覺得太快，可減到 4 鑽（總 12 片，省 ~4h）。獎勵只派萬能（同階、只可升星），**唔可以解鎖**，保留 Q8 原意。
- **同 brief 衝突**：同 Q1–Q11 冇直接衝突；但要更新 growth curve／levers（§5.2.8）預期。若 Raymond 想維持 110h 正負 10%，P1 可選「只派金／銀、鑽減半」版本。

#### P2（推薦第二）— 鑽階乾旱保底（Diamond Pity）

- **改乜**：profile 加 `boxes_since_diamond`。連續 20 箱（60 抽）冇出過鑽階碎片 → 下一箱第 1 抽強制鑽階（只改 tier roll，卡權重不變）；之後 reset。UI 喺開箱／rules modal 寫明「最多 20 箱必出鑽階」。
- **數值方向**：自然 60 抽無鑽機率 = (663/700)^60 ≈ **3.85%**（[D]）；觸發時嗰 20 箱本來期望 3.17 鑽碎片，保底補 1 片 → 平均 +0.0385／20 箱 ≈ **+1.2%** 鑽碎片。全 5★ 由 110.3h → 約 **109h**；單張鑽怪 272h 嘅極端尾部大幅收窄。保底唔保證指定卡，只保證「有鑽階」。
- **實作／成本**：1 個 profile field + 1 個 if；RNG 要 deterministic test；規則文字 1 行。成本低。
- **風險**：直接同 **Q9「權重不變」**有張力（呢個係條件式加權）；要 Raymond 拍板。如果唔想改 Q9，可將門檻拉到 30 箱（90 抽，自然機率 0.75%），影響更細但長尾仍在。
- **同 brief 衝突**：Q9；另 rules modal 要更新。唔影響解鎖成本、5★ 上限、萬能規則。

#### P3（可選、延後）— 滿星後萬能外觀出口

- **改乜**：當某階全部卡 5★，該階萬能變成「多餘」。可加：10 同階萬能 → 1 個「星塵」外觀 token（用嚟解鎖卡框／稱號／收藏頁徽章），純外觀、唔影響戰力。
- **數值方向**：10:1（好貴，確保唔會鼓勵刷）；全 32 張 5★ 後先 enable；或者干脆接受「endgame 死貨幣」，等未來加新卡時萬能自動有用（現時已經係同階 stored，新卡加入即可用）。
- **實作／成本**：低，但要新外觀系統，超出了 `shards-progression` 範圍。
- **風險／衝突**：直接同 **Q8「萬能只可升星」**衝突；要改 Q8。若唔想改，**建議唔做**，接受 endgame 萬能閒置（因為未來新卡仍可用）。
- **優先**：低；等真的有玩家去到 160★ 再講。

#### P4（遠期、Out of scope）— 正規化「試煉」模式

- **改乜**：參考 CR Challenges 封頂 L11；提供固定 seed、固定 1★／3★／5★ 牌組嘅一次性試煉，獎勵少量萬能／外觀，唔受玩家收藏影響。
- **數值方向**：每週 1 次、固定 3 個難度；失敗可重試；獎勵上限每週 ~2 金萬能（唔影響 110h 太多）。
- **成本／風險**：高（新玩法模式、UI、平衡、AI）；屬 Phase 2，**現時 brief Out of scope**；只列作日後方向。
- **衝突**：新玩法模式係 `shards-progression` brief 嘅 Out；唔建議 v1 做。

### 7.6 建議次序與組合

1. **P1 + P2 一齊做**（若 Raymond 接受 Q9 鬆綁）：P1 令中段有目標、P2 砍鑽階長尾；合計全 5★ 約 100–102h，仍然遠長過現時 starter 33.6h，節奏合理。
2. **只做 P1**（若堅持 Q9 不變）：安全、唔改機率、只改獎勵派發；growth curve 要重算一次。
3. **P3 延後**，P4 只留文件。

### 7.7 同現有 brief 衝突一覽

| 建議 | 衝突 | 嚴重度 | 處理 |
|---|---|---|---|
| P1 | 改 growth curve（Q4 model／§5.2.8 levers 預期） | 中 | 重新 sim；可調總量 |
| P2 | Q9「權重不變」 | 中 | 要 Raymond 決定；可改 30 箱門檻 |
| P3 | Q8「萬能只可升星」 | 中 | 唔做，或改 Q8 |
| P4 | Out of scope「新玩法模式」 | 高 | 只列遠期 |

---

## 8. 未解問題／風險／資料可靠性

### 8.1 來源衝突（保留兩邊，唔揀邊）

| 項目 | 版本 A | 版本 B | 影響 | 處理 |
|---|---|---|---|---|
| 卡池總數 | 127（含 4 Tower Troops）[B13] | 123（可入牌組）[B12] | rarity 拆法／全 max 金幣 | 兩者都列；全 45.9M 用 127 拆法 [D] |
| Rarity 拆法 | C30／R31／E34／L24／Ch8 = 127 | 約 C29／R31／E33／L22／Ch8 = 123 | 同上 | 當 ±4 誤差；唔用嚟計精確 |
| Full Evo 機率 | 5.0%（2 個來源） | 9.5%（1–2 個來源） | 4★/5★ Evo 產出 | 取「5.0–9.5%」範圍；唔用單一數 |
| 5★ 獎勵 % | 各項有 ±0.1–0.6 差異 | — | 細節 | 列範圍；只信「5★ 稀有」 |
| Lucky Chest reward 表 | 原表欄位疑似錯位 | 按行合計重建 | 1–4★ 類型機率 | 標 [B] 重建；當方向性 |
| Rare 金幣總和 | 365,600（本文加總） | 365,620（個別轉載） | 20 金，微不足道 | 用 365,600；註明 ±20 |
| F2P 時間 | 一套 deck 12–18 個月 [B15] | 2.925M ÷ 80–120k／月 = 24–37 個月 [D] | 結論 | 只取「以年計」方向；§5.5 列算術 |
| 全 max 時間 | 3–4 年 [B14] | 10+ 年 [B11]；算術 19–38 年 [D] | 同上 | 只取「十年計」方向；唔引用精確年 |
| 全滿成本 | ~$14,500／~2M gems [B11] | 官方冇公佈 | 只作參考 | 標 [B] 低信心 |
| Legendary Shop 價 | 15,000 金 | 40,000 金（舊版） | Shop 價值 | 新版用 15,000；舊版 [C] |
| Star Points 來源 | 仍然存在，主要靠捐 max 卡 [B3] | 舊文章話升級／捐贈得 XP | 舊文過時 | 用新來源；舊來源標 [C] |
| 金幣收入 | 80–120k／月 [B15] | 其他來源冇明確 | §5.5 算術 | 當「低估值」；實際可能更高 |

### 8.2 低可信度清單（要當「方向性」）

- Pass 價格／每季獎勵細節（每季有變）；Gold Pass 移除日期（2024-09，未逐頁核）。
- Ranked 獎勵（約 90k 一次性、每季 25k gold）——中等信心。
- Shop 每日免費 gift、星期日 Epic、Hoggy Bank 細節。
- 登入 streak、每日免費禮。
- Trade Tokens 2026 取得方式（常規來源似乎已冇；Fandom 曾寫 unobtainable；第三方話「no confirmed way」）。
- Royal Market 2026-12、Evo Giant／Evo Mirror 以外嘅 2026 內容（Barbarian King Champion、Evo Archer Queen 等）只有零星來源，未核。
- Star Levels 實際成本 5k／10k／20k（[B18][B3]）——wiki／攻略站，非官方。
- Hero 重複轉換比例、Hero 數量 9+。
- Collection Level 里程碑實際獎勵數量（官方只講類型）。
- Challenge 獎勵（2025-06 前數字）。
- Clan Wars 細節（2025–26 有冇改）。
- 「每日 4 勝」係官方支援中心講法 [A5][A7]，相對可信；但實際 2026-12 有冇再改，未逐頁核。

### 8.3 對 LTW 設計嘅風險

1. **照搬 L16／treadmill**：LTW 32 卡、110h，加天花板會變幾年工程——唔好。
2. **照搬每日上限／體力**：單機玩家反感；亦同 LTW「15 分鐘一場、想玩就玩」定位衝突。
3. **P1 通脹過頭**：24 萬能 = −7.8h；如果之後再加其他獎勵，會累積；要一次過 sim。
4. **P2 改 Q9**：一旦接受條件式加權，rules modal／模擬／測試都要更新；亦要諗「保底鑽階」會唔會令鑽階卡變得太易得。
5. **P3 外觀系統**：LTW 美術係原創 vector；新外觀 token 要新 art，成本可能被低估。
6. **資料過時**：CR 每 2–3 個月改一次；本文只代表 2026-12 搜尋摘要。日後再引用要重新查。

### 8.4 建議下一步（研究）

- 如果 Raymond 想落 P1／P2：用現有 `shards-progression` 模擬器重跑 10,000 次，計 mean／p90／p99 時間；對照 Q4。
- 用官方支援中心頁面（WebFetch 若解封）核對 Lucky Chest 機率、L16 成本表、Collection Level。
- 核對 Trade Tokens 同 Star Points 2026 現況（官方支援中心）。
- 評估 P1 獎勵總量（8/8/8 vs 4/4/4）對 starter 12 節奏嘅影響。

---

## 9. Sources

> 全部經 WebSearch 摘要取得，查證日期 2026-12-24；WebFetch 被擋，未逐頁核對。URL 只作追溯用。

### [A] 官方 Supercell／Support

| ID | 來源 | URL | 用途 |
|---|---|---|---|
| A1 | Supercell — Coming in the Next Update（2025-11-10） | https://supercell.com/en/games/clashroyale/blog/news/coming-in-the-next-update/ | L16、移除 Books/Magic Coins/Elite Wild、寶石完成升級 |
| A2 | RoyaleAPI — Level 16 and Economy Changes（2025 Q4） | https://royaleapi.com/blog/level-16-and-economy-changes-2025-q4 | L16 成本表、copies、Evo/Hero 經濟（官方 Blog 轉載／整理） |
| A3 | Supercell — April Update（2025-03-31） | https://supercell.com/en/games/clashroyale/blog/release-notes/april-update/ | 移除寶箱／Season Shop／Daily Tasks、鑰匙換金 |
| A4 | RoyaleAPI — RIP Chests（2025 Q1） | https://royaleapi.com/blog/rip-chests-2025-q1-update | 舊寶箱循環、移除細節 |
| A5 | Supercell Support — Lucky Chests & Boxes | https://support.supercell.com/clash-royale/zh/articles/lucky-chests-6.html | Lucky Chest 機制、每日首 4 勝 |
| A6 | Supercell Support — Info / Drop Rates | https://ingame.help.supercellsupport.com/clash-royale/en/articles/info-cr.html | 寶箱類型機率、drop rates |
| A7 | Supercell Support — Daily Battle Rewards | https://ingame.help.supercellsupport.com/clash-royale/en/articles/daily-battle-rewards-3.html | 每日首 4 勝 |
| A8 | Supercell — October Update 2025 | https://supercell.com/en/games/clashroyale/blog/release-notes/october-update-2025/ | Lucky Chests 上線 |
| A9 | Supercell — Upcoming Changes（2026-02） | https://supercell.com/en/games/clashroyale/blog/news/upcoming-changes-to-clash-royale/ | Hero Coins 自選、duplicate protection |
| A10 | Supercell — Mid-March Update 2026 | https://supercell.com/en/games/clashroyale/blog/news/mid-march-update/ | 移除隨機 Hero summon、Hero Coins 200 |
| A11 | Supercell — New Collection Levels & Mastery Changes | https://supercell.com/en/games/clashroyale/blog/news/new-collection-levels-and-mastery-changes/ | Collection Level、Mastery gold-only |
| A12 | Supercell Support — What's New June 2026 | https://ingame.help.supercellsupport.com/clash-royale/en/articles/whats-new-june-2026-3.html | catch-up rewards 測試 |
| A13 | Supercell Support — Pass Royale | https://ingame.help.supercellsupport.com/clash-royale/en/articles/pass-royale-11.html | Pass 90 級、獎勵類型 |
| A14 | Supercell Support — About Clan Wars | https://ingame.help.supercellsupport.com/clash-royale/en/articles/about-clan-wars-2.html | Clan Wars 結構、River Chest |
| A15 | Supercell Support — Requesting & Donating Cards | https://ingame.help.supercellsupport.com/clash-royale/en/articles/requesting-and-donating-cards-2.html | request CD、捐贈 cap、捐卡金 |
| A16 | Supercell Support — Shop Offers | https://support.clashroyale.com/hc/en-us/articles/49484889956251-Shop-Offers | Shop 輪換、免費 gift |
| A17 | Supercell Support — Challenges | https://ingame.help.supercellsupport.com/clash-royale/en/articles/challenges-5.html | Challenge 入場費、獎勵、L11 cap |
| A18 | Supercell Support — Magic Items | https://ingame.help.supercellsupport.com/clash-royale/en/articles/magic-items-12.html | Magic Items 歷史 |
| A19 | Supercell Support — Crystals | https://ingame.help.supercellsupport.com/clash-royale/en/articles/crystals-2.html | Crystals 用途、overflow 轉換 |
| A20 | Supercell Support — Tower Troops | https://ingame.help.supercellsupport.com/clash-royale/en/articles/tower-troops-4.html | Tower Troops 規則 |
| A21 | Supercell Support — King Tower Level | https://ingame.help.supercellsupport.com/clash-royale/en/articles/king-tower-level.html | King Tower level 條件、Champion 解鎖 |
| A22 | Supercell Support — Trade Tokens | https://ingame.help.supercellsupport.com/clash-royale/en/articles/trade-tokens-2.html | Trade Token cap、交易、兌金 |
| A23 | Supercell Support — Conversions | https://ingame.help.supercellsupport.com/clash-royale/en/articles/conversions-8.html | overflow 轉換 |
| A24 | Supercell — December Update 2025 | https://supercell.com/en/games/clashroyale/blog/release-notes/december-update-2025/ | 2025-12 內容 |
| A25 | RoyaleAPI — 2025 Q4 Hero Update（2025-11） | https://royaleapi.com/blog/2025-q4-update-november-2025 | Hero／Ranked 改動 |
| A26 | RoyaleAPI — 2026 Q1 Mid-March Update | https://royaleapi.com/blog/2026-q1a-update-mid-march-2026 | Trophy Road 0–14,000、Hero 改動 |
| A27 | RoyaleAPI — 2026 Q2 Update（2026-05） | https://royaleapi.com/blog/2026-q2-update-may-2026-preview-1 | Collection Level、Ranked 13,500、季節 Trophy Road |
| A28 | Supercell Support — What's New November 2026 | https://support.supercell.com/clash-royale/zh/articles/whats-new-november-2026.html | Evo Mirror、Evo Giant |
| A29 | Supercell — 全新主題季：雙王對決（2026-11） | https://supercell.com/en/games/clashroyale/zh/blog/release-notes/%E5%85%A8%E6%96%B0-%E4%B8%BB%E9%A1%8C%E5%AD%A3-%E9%9B%99%E7%8E%8B%E5%B0%8D%E6%B1%BA/ | Evo Mirror 官方規則 |

### [B] 社群／第三方

| ID | 來源 | URL | 用途 |
|---|---|---|---|
| B1 | Fandom — Lucky Chests | https://clashroyale.fandom.com/wiki/Lucky_Chests | 星級機率、reward 表 |
| B2 | Fandom — Chests | https://clashroyale.fandom.com/wiki/Chests | 舊寶箱循環、計時 |
| B3 | Fandom — Star Points | https://clashroyale.fandom.com/wiki/Star_Points | Star Levels 成本、來源 |
| B4 | DeckAI — June 2026 Update | https://deckai.app/en-US/wiki/updates/2026/june-update | 2026 年中改動、Collection Level |
| B5 | DeckAI — Card Levels | https://deckai.app/en-US/wiki/mechanics/card-levels | 起始等級、上限、解鎖 |
| B6 | DeckAI — Evolutions & Heroes | https://deckai.app/en-US/wiki/mechanics/evolutions-and-heroes | Evo／Hero 規則、英雄數量 |
| B7 | Clashboard — Card Levels | https://clashboard.gg/guides/card-levels | 卡等／Arena 解鎖 |
| B8 | Alviran — Upgrade Costs 2026 | https://alviran.net/blog/clash-royale-upgrade-costs-gold-cards-level-16-2026/ | L16 金幣／copies 表 |
| B9 | Timesaver — Lucky Chests（2026-12） | https://timesaver.gg/blog/clash-royale-chests | Lucky Chest、每日 4 勝、Pass 獎勵 |
| B10 | Timesaver — Pass Royale（2026-09） | https://timesaver.gg/blog/is-pass-royale-worth-it-september-2026 | Pass 價格、獎勵、Gold Pass 舊聞 |
| B11 | IGItems — Max Account 2026 | https://igitems.com/post/how-much-does-it-cost-to-max-a-clash-royale-account-2026 | 45M 金、$14,500、10+ 年（低信心） |
| B12 | IGItems — Cards Guide 2026 | https://igitems.com/post/the-complete-guide-for-clash-royale-cards-in-2026 | 123 卡、rarity |
| B13 | Alviran — All 127 Cards 2026 | https://alviran.net/blog/clash-royale-cards-release-order-every-card-2026/ | 127 卡、分類 |
| B14 | Clash Markets — Progression Guide | https://clash-markets.com/clash-royale-progression-guide/ | 3–4 年 F2P（樂觀） |
| B15 | TrophyCoach — Is CR P2W 2026 | https://trophycoach.com/guides/is-clash-royale-pay-to-win | 12–18 個月、5–7 年、80–120k／月 |
| B16 | After Strategy — Free Rewards 2026 | https://after-strategy.com/en/clash-royale-free-rewards-guide-2026/ | 每日／免費獎勵清單 |
| B17 | PocketGamer — Progression Overhaul | https://www.pocketgamer.com/clash-royale/progression-update/ | 減負方向 |
| B18 | PlayerAuctions — Star Levels | https://www.playerauctions.com/clash-royale-guide/tips-guides/clash-royale-star-levels/ | Star Points 成本 |
| B19 | Timesaver — Card Levels（2026-09） | https://timesaver.gg/blog/clash-royale-card-levels-explained-september-2026 | 卡等／升級概覽 |
| B20 | Clash World — Upgrade Costs L16 | https://clash.world/guides/clash-royale-upgrade-costs-level-16-table-by-rarity/ | 各 rarity 成本表 |
| B21 | ManaBuy — Trade Tokens | https://manabuy.com/blog/clash-royale/clash-royale-trade-tokens-guide | Trade Token 現況 |
| B22 | ClashRoyaleDicas — Evo Mirror | https://www.clashroyaledicas.com/2026/10/tudo-sobre-espelho-evo.html | Evo Mirror 規則、+1 級 |
| B23 | LDPlayer — Evo Mirror／Evo Giant（2026-11） | https://ru.ldplayer.net/weblog/novye-evolyutsii-noyabr-2026-v-clash-royale.html | Evo Mirror 配 Hero（二手） |
| B24 | Fandom（中文）— 鏡像法術 | https://clashroyale.fandom.com/zh/wiki/%E9%95%9C%E5%83%8F%E6%B3%95%E6%9C%AF | Mirror 舊規則、Champion 限制 |

### [C] 分析／學術（設計心理）

| ID | 來源 | URL | 用途 |
|---|---|---|---|
| C1 | GameRes — Deconstructing Clash Royale（Telfer 轉載） | https://www.gameres.com/forum/t/489469 | 進度／留存設計分析（概括） |
| C2 | Abertay — Playing with Agency（thesis） | https://rke.abertay.ac.uk/files/63856382/Simpson_PlayingWithAgency_MbR_Thesis.pdf | 遊戲設計／agency 背景（只作概念） |
| C3 | Zenodo — dark patterns 記錄 | https://zenodo.org/records/21307260 | FOMO／near-miss 等 dark pattern 分類參考 |

### [D] 本文推算（唔係來源）

- 每 rarity 金幣／copies 合計、全 127 卡 45.9M 金幣。
- 最後 2 級 57.4%、最後 4 級 84.8%。
- §5.5 金幣 ÷ 月收入算術。
- §7.5 P1 省時估算（8 鑽／8 金／8 銀 ≈ 7.8h）、P2 保底機率（3.85%、+1.2%）。
- 任何標 [D] 嘅句子。
