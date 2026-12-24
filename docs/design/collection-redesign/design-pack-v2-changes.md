# Design Pack v2 變更 — 收藏頁「收藏控制台」整合碎片進度系統

> 版本：2026-12-23（v2；對應 `brief-v2-changes.md`）
> 基礎文件：`docs/design/collection-redesign/design-pack.md`（v1，方向 A）
> 數值／規則唯一來源：`docs/design/shards-progression/design-pack.md`（下稱「碎片 pack」）
> 幾何／小窗／規則 modal 唯一來源：`docs/design/shards-progression/ui-spec-v2.md`（下稱「ui-spec v2」；本文件 §4–§6 同佢衝突時以 ui-spec v2 為準）
> 相關：`docs/design/shards-progression/brief.md`、`docs/design/deck-presets/brief.md`、`/home/raymond/design/decisions.md`

---

## 0. 摘要

**結論：保留 v1 方向 A「收藏控制台」全部版面骨架（8×4 全景、卡 176×150、gap 8、slim dock 96px、詳情 464×620、x=68..1532 對齊、直角、`_draw()` 向量、無新 bitmap）；只做以下 v2 變更：**

1. **Header**：移除「去揀牌組」；剩「寶箱 chip → 開寶箱 CTA → 返回」三個元素，整體靠右。
2. **Toolbar**：新增兩個快速 chip——`◆ 可解鎖 L`（filter `"unlockable"`）同 `★ 可升星 R`（filter `"ready"`，計數改用 mixed-payment 嘅 `can_star_up`）；資訊行加「已解鎖／可解鎖／可升星／5★」；右側加**萬能碎片列**（五階）；移除 v1 右側操作提示。
3. **卡面**：3 粒星 → **5 粒星（pitch 12）**；塔卡同怪獸一樣按強度分五階（`card_tier`，木箭塔…鑽增幅塔）；「飛行」tag 搬去卡名行；進度改「碎片 x／y」；五種狀態：**locked／可解鎖（青）／可升星（金）／未夠（灰 disabled）／5★ 滿星（綠）**；掣由「即時升星」改為「開確認小窗」，**解鎖同升星都要確認**（Q3）。
4. **詳情 popup**：5 粒星、5 node 星級軌；新增 **locked 版**（Q10：1★ 基礎屬性灰字＋解鎖進度＋解鎖掣）；unlocked 版加入混合支付提示、5★ 狀態、`U` 開升星確認小窗、**Lv3／Lv5 效果行**（Q5）。
5. **確認小窗（新 overlay，兩款）**：**升星確認窗**（`star_confirm_card_id`）同**解鎖確認窗**（`unlock_confirm_card_id`）共用外框、互斥、最優先處理輸入；疊喺詳情或 grid 之上；規格全文見 ui-spec v2 §5（本文件只列收藏頁整合位）。
6. **開箱 dock**：reveal tile 由「複製 +1」改為「碎片 +1 · 而家 x／y · 差 d／可以解鎖！／可升星！」同「已滿星 5★ · 轉化為{階}萬能碎片 +1」；標題 `最新開箱 ×n · 碎片 +n`。
7. **規則 modal**：由 600×580 改為 `Rect2(460, 100, 680, 700)`，一頁 6 段（V11：開箱／權重＋塔五階表／解鎖／升星／萬能／升星同局內 Lv3–Lv5），文案見 ui-spec v2 §6。
8. **空狀態**：新增 `unlockable` 空狀態；v1「真正冇卡（未擁有）」分支刪除（locked 卡照顯示，全池永遠 32 張）。
9. **移除牌組 return context**：v1 `去揀牌組`／`deck_return_screen` 相關規格作廢；牌組入口同 preset 由 `deck-presets` 文件負責，唔喺收藏頁。

**三色語意（保留＋擴充）**：金 `#ffd166` = 可升星；青 `#7dd3fc` = 新取得（NEW）＋可解鎖；綠 `#7ee787` = 已滿星／成功／確認窗「升後新值」。詳見 §5.2。

---

## 1. 前提同範圍

- v1 §0–§4（方向比較、推薦方向 A、理由）**不變**；v1 嘅參考案例（§2）唔重複。
- 所有成本／倍率／權重／拆帳／遷移／確認小窗內容，**一律以碎片 pack 為準**（`GameData`＋`Meta` 係唯一來源）；本文件只講收藏頁 UI 點樣反映。
- 牌組頁、對戰局內 UI、結算／主選單唔喺本文件；佢哋受 `MAX_STARS = 5`／`stars_text()` 影響嘅點列喺碎片 pack §7 Q6；Lv3／Lv5 效果全文喺 `effects-lv3-lv5.md`。
- 塔卡五階（Q2）：木 `arrow`；銅 `frost、watcher、venom、flame`；銀 `cannon、tesla、armorBreaker`；金 `sniper、vault、twin`；鑽 `amplifier`。所有階級顯示／token／accent／萬能／成本都用 `tier_color(card_tier(cid))`；卡面 icon 光環維持 `card_kind_color(cid)`（塔藍 `#4c8fd6`），只作光環／art 底，唔代表階級。
- `docs/design/deck-presets/` 嘅單人 preset 入口（3 個）不影響收藏頁；收藏頁唔再有任何「去牌組」按鈕。
- 新檔起始 12 張 unlocked（`DEFAULT_TOWER_DECK + DEFAULT_MONSTER_DECK`）、其餘 20 張 locked（碎片 pack 假設 A1）；grid「全部」filter 永遠顯示 32 張（locked 都顯示），所以 8×4 版面永不縮水。

---

## 2. 取代／修訂對照（v1 章節 → v2 狀態）

| v1 章節 | v1 內容 | v2 狀態 | v2 新內容 |
|---|---|---|---|
| §0 摘要 | 方向 A 摘要 | 修訂 | 本文件 §0 |
| §1、§3、§4 | 現狀／方向／推薦 | **保留** | 不變 |
| §2 參考案例 | 商業 UI 參考 | **保留** | 不變（碎片 pack §2 另有 pattern 參考） |
| §5.1.1 全域版面圖 | Header 4 個元素、1 個快速 chip、3★ 卡面 | 修訂 | §4.1–§4.4 |
| §5.1.2 Header | 寶箱 chip 864、CTA 1032、去牌組 1252、返回 1416 | **取代** | §4.1（去牌組刪除；三元素新座標） |
| §5.1.3 Toolbar／篩選 | 7 分類 chips＋1 快速 chip `ready`；3 個摘要數字；右側操作提示 | **取代** | §4.2（兩個快速 chip、5 個摘要數字、萬能碎片列、無操作提示） |
| §5.1.4 卡面 anatomy | 3 粒星 pitch 14；飛行 tag 喺星級行；「複製」進度；掣三態（即時升星） | **取代** | §4.3（5 粒星、飛行 tag 搬卡名行、碎片進度、五狀態、掣開確認窗） |
| §5.1.5 Dock | 預設「點樣升星？」／reveal「每張 +1 複製」 | 修訂 | §4.4（文案／狀態行改碎片；幾何不變） |
| §5.1.6 規則 modal | 600×580、3 段 | **取代** | §4.7（680×700、6 段，內容引用 ui-spec v2 §6） |
| §5.1.7 詳情 popup | 只改四點；3★ 軌；「複製」 | **取代** | §4.5（5 星、5 node、locked 版、U 開確認窗） |
| §5.1.8 空狀態 | ready 空狀態＋「未擁有」B | 修訂 | §4.6（加 unlockable 空狀態；B 刪除） |
| §5.1.9 主要流程 | 第 5 步「直接升星」、第 7 步「去揀牌組」 | **取代** | §4.8（確認小窗流程；去牌組刪除） |
| §5.1.10 命中次序／鍵盤 | 無 confirm；有去牌組 | **取代** | §4.9（confirm 最優先；U；移除 deck 分支） |
| §5.2.1 色彩 token | 舊 token | 修訂 | §5.1（新增解鎖、locked、confirm、碎片 token） |
| §5.2.2 字體／字級 | 舊表 | 修訂 | §5.3（只加新 row） |
| §5.2.3 間距／線條 | — | **保留** | 不變 |
| §5.2.4 語意規則 | 金＝可升星、青＝NEW、綠＝滿星 | 修訂 | §5.2（青＋可解鎖；綠＋確認窗新值） |
| §5.3.1 狀態矩陣 | 5 狀態（含「未擁有（預留）」） | **取代** | §4.3（正式 locked 等五狀態；「未擁有」併入 locked） |
| §5.3.2 其他元件狀態 | chip／tile／掣 | 修訂 | §4.2、§4.3、§4.4、ui-spec v2 §5 |
| §5.3.3–5.3.4 動效／音效 | — | **保留**（新增加 confirm／解鎖行） | ui-spec v2 §5；本文件 §5.4 |
| §5.4.1–5.4.2 舊升星／複製公式 | `copies`、`MAX_STARS=3` | **作廢** | 碎片 pack §5.2、§5.5 |
| §5.4.3 Filter 同計數 | 8 個 id；R／M 公式 | 修訂 | §4.2（9 個 id；U／L／R／M 公式） |
| §5.4.4 寶箱規則 | 只抽未滿 3★、copies+1 | **作廢** | 碎片 pack §5.2.3（永遠全 32 張、碎片） |
| §5.4.5 版面公式 | rect 表 | 修訂 | §6（delta 表；其餘公式不變） |
| §5.5 Asset manifest | 無新 asset | 修訂 | §5.5（加 token／菱形方形 token；仍無新 bitmap） |
| §5.6 Code 對照 | 影響地圖 | 修訂 | §7（新 state、confirm、無 deck return；meta／game_data 見碎片 pack §5.5） |
| §5.7 Fallback | 6 項 | 修訂 | §8（刪去牌組 return fallback；confirm 唔可以 fallback 成即時升星） |
| §6 驗收 checklist | v1 清單 | 修訂 | §9（v2 增補；v1 未衝突項照用） |
| §7 未解問題 | 13 題 | 修訂 | §10（Q1／Q2／Q3／Q9 已解決；其餘保留） |
| §8 下一步 | 階段 | **取代** | §11（v2 次序；對應碎片 pack §8） |
| 附錄 URL | — | **保留** | 不變；碎片 pack 附錄另有新 URL |

---

## 3. 保留嘅 v1 核心（照舊）

- 1600×900；內容左右界 x=68..1532（w=1464）；Header 0–72、Toolbar 72–144、Grid `Rect2(68,148,1464,624)`、Dock `Rect2(68,788,1464,96)`、底部留 16。
- 卡 176×150、gap 8；8×4（n=32）；欄數公式 `n>16→8`、`n>8→6`、`n<=8→max(1,n)`；每行置中；整組垂直置中；`n<=4` 預留 summary panel（`Rect2(520, row_bottom+24, 560, 72)`，垂直置中計算同 v1 一樣）。
- 卡 hover 抬 2px、pressed 填 `#26375a`、selected 2px `#e8edf7`；`NEW` badge 36×16 喺 icon 左下；開箱後 600ms 青框 pulse（可省）。
- Reveal tile：`Rect2(100+475j, 820, 465, 54)`、icon 40×40、名 x+56 baseline y+21、狀態行 x+56 baseline y+40 `_fit_text(...,399,11)`、tag、hover `#26375a`、tile 撳開詳情（唔直接升星）；`清除` `Rect2(1452,796,64,24)`；dock 標題 x=100、baseline 813；進場動效（可省）。
- 詳情 modal `Rect2(568,140,464,620)`；關閉 `Rect2(990,148,32,32)`；背景 click 關；`←／→／A／D` 切卡（喺當前 filter subset 循環）；舞台 `Rect2(588,200,424,150)`；屬性 2×3 tiles 同特性位置不變；scrim `Color(0.015,0.025,0.06,0.8)`；外框光暈／四角裝飾不變。**v2 詳情下半部（星軌、進度、效果行、掣、hint）以 ui-spec v2 §4 為準**（見 §4.5）。
- 開箱後 `collection_filter = "all"`（Raymond 已確認接受）；`NEW` badge 集合 = reveal card_id 去重；連續開箱取代舊 reveal；`清除` 回預設 dock 並清 `NEW`。
- 規則 modal 用 overlay id `"collection_rules"`；Esc／×／閂埋／點背景關（panel 內唔關）。
- 直角 0、無圓角／blur／gradient；無新 dependency、無新 bitmap；Noto Sans TC；全部文字用 `_fit_text` 保護。

---

## 4. v2 版面同元件規格

### 4.1 Header（取代 v1 §5.1.2）

```
┌────────────────────────────────────────────────────────────────────────────┐
│ 卡牌收藏                          [寶箱 ×N] [開寶箱（Space）] [返回（Esc）] │
└────────────────────────────────────────────────────────────────────────────┘
```

| 元素 | Rect2／位置 | 內容／字級 | 狀態 |
|---|---|---|---|
| 標題 | x=68、baseline 46 | `卡牌收藏`，28px，`#ffd166` | 固定（不變） |
| 寶箱 chip | **`Rect2(1028, 16, 160, 40)`** | 同 v1：fill `#1c2942`、border 1px `#2c3b5e`、chest glyph 22×22、`寶箱 ×%d` 16px；N=0 文字 `#a9b6cf` | 唔可點（不變） |
| 開寶箱 CTA | **`Rect2(1196, 12, 212, 48)`** | 同 v1：`開寶箱（Space）` 15px；enabled `#8a6a25`／`#ffd166` 1.5px／`#fff4d6`；hover `#a17f2e`；pressed `#6f551d`；disabled `#1a2438`／`#2c3b5e`／`#8794ad`；disabled 仍收 click → toast「冇寶箱喇！去打返場就有」＋ error sfx | enabled = `meta.chests() > 0` |
| 返回 | **`Rect2(1416, 16, 116, 40)`**（不變） | `返回（Esc）` 14px；同 v1 | 永遠 enabled；click／無 overlay Esc → `SCREEN_MENU` |
| ~~去揀牌組~~ | — | **刪除** | 唔畫、唔 hit test、`_collection_deck_rect()` 刪除 |

- 間距：chip 右界 1188 → CTA 1196（8px）→ CTA 右界 1408 → 返回 1416（8px）→ 右界 1532。
- 冇「去牌組」之後，chip 左界 1028（比 v1 遲 164px）；title 同 chip 之間留白更多，唔需要補其他元素。
- Esc：有 overlay（規則／詳情／confirm）先閂 overlay；冇 overlay 先返主選單（同 v1）。

### 4.2 Toolbar 同篩選（取代 v1 §5.1.3）

| 元素 | Rect2／位置 | 內容／字級 | 狀態／行為 |
|---|---|---|---|
| 「篩選」label | x=68、baseline 103 | `篩選` 12px `#8a97b3` | 不變 |
| 分類 chips ×7 | `Rect2(112+80k, 82, 72, 34)`，k=0..6（右界 664） | `全部／塔／木／銅／銀／金／鑽`；13px | 同 v1：radio；active fill `#2d4a7a`＋2px 金框；click 設 `collection_filter = fid` |
| **可解鎖 chip** | **`Rect2(1180, 82, 168, 34)`** | `◆ 可解鎖 %d`（L＝全池可解鎖數），13px 置中 | filter id `"unlockable"`；同分類 chips、`ready` 互斥；click 設 `collection_filter = "unlockable"`；active 再 click → `"all"` |
| **可升星 chip** | **`Rect2(1356, 82, 176, 34)`** | `★ 可升星 %d`（R＝全池可升星數，計混合支付），13px 置中 | filter id `"ready"`（同 v1 位置改為 1356）；互斥；active 再 click → `"all"` |
| 狀態摘要 | x=68、baseline 136 | `顯示 %d／32 張 · 已解鎖 %d · 可解鎖 %d · 可升星 %d · 5★ %d`，12px `#a9b6cf` | 每次 state 變即時更新；N=0 時仍顯示全池 U／L／R／M |
| **萬能碎片列** | 右對齊 x=1532、baseline 136 | `萬能碎片　木 %d · 銅 %d · 銀 %d · 金 %d · 鑽 %d`；12px；label `#8a97b3`；每階數字用該階色（木 `#a3b18a`、銅 `#c98b5a`、銀 `#c7d2e0`、金 `#ffd166`、鑽 `#8be9fd`）；每項前 6×6 菱形色塊（`draw_colored_polygon`，唔用 glyph 都得，glyph fallback `◆`） | 即時更新；數值 0 照顯示，數字用 tier 色（唔轉灰，保持五階一致）；唔可點 |
| ~~操作提示~~ | — | **刪除**（右側讓俾萬能碎片列；提示搬去 dock 預設文案同詳情 hint） | — |

**快速 chip 外觀**

- `★ 可升星 R`：同 v1——off + R>0：fill `#1c2942`、border 1px `#2c3b5e`、text `#ffd166`；hover fill `#26375a`、border `#ffd166`、text `#fff4d6`；pressed `#243d66`；on：fill `#8a6a25`、border 2px `#ffd166`、text `#fff4d6`；off + R==0：fill `#131b2e`、border 1px `#22304a`、text `#8794ad`（click no-op）；on + R==0：保留 on 外觀，click → `"all"`。
- `◆ 可解鎖 L`：off + L>0：fill `#1c2942`、border 1px `#2c3b5e`、text `#7dd3fc`；hover fill `#26375a`、border `#7dd3fc`、text `#eaf9ff`；pressed `#243d66`；**on**：fill `#175a75`、border 2px `#7dd3fc`、text `#eaf9ff`；off + L==0：fill `#131b2e`、border 1px `#22304a`、text `#8794ad`（click no-op）；on + L==0：保留 on 外觀，click → `"all"`。
- 兩個快速 chip 同時最多一個 active；分類 chip active 時兩個都 off；快速 chip active 時分類全部 off。
- 圖示：`◆`／`★` 用現有 font glyph；`◆` 同 diamond 階色系（`#8be9fd`）唔好混淆？→ `◆` 用 chip 嘅青 `#7dd3fc`，同 diamond 粒色有少少似；如實測混淆，改用 `未解鎖` 無圖示或 `＋`（列 fallback，§8）。
- L 隨 reveal／解鎖確認成功即時變；R 隨 reveal／升星確認成功即時變。

**Filter id 同 predicate（取代 v1 §5.4.3）**

| id | 顯示 ids | 張數 |
|---|---|---|
| `all` | `ALL_CARD_IDS` | 32（永遠，包括 locked） |
| `tower` | `TOWER_ORDER` | 12 |
| `wood／bronze／silver／gold／diamond` | 該 tier 怪獸 | 4 |
| `unlockable`（新） | `ALL_CARD_IDS` 中 `meta.can_unlock(cid)`（= `!unlocked && shards >= unlock_cost`） | 0–32（動態 L） |
| `ready`（改 predicate） | `ALL_CARD_IDS` 中 `meta.can_star_up(cid)`（已計 mixed payment；locked／5★ → false） | 0–32（動態 R） |

```
shown        = len(ids)
unlocked_total = count(cid in ALL_CARD_IDS where meta.is_unlocked(cid))            # U
unlockable_total = count(cid in ALL_CARD_IDS where meta.can_unlock(cid))           # L
ready_total  = count(cid in ALL_CARD_IDS where meta.can_star_up(cid))              # R
maxed_total  = count(cid in ALL_CARD_IDS where meta.is_unlocked(cid) and meta.get_stars(cid) >= 5)   # M
info_line = "顯示 %d／32 張 · 已解鎖 %d · 可解鎖 %d · 可升星 %d · 5★ %d" % [shown, U, L, R, M]
quick_unlock = "◆ 可解鎖 %d" % L
quick_ready  = "★ 可升星 %d" % R
```
- `ids` 保持 `ALL_CARD_IDS` 原順序（兩個新 filter 都係）。
- `collection_filter` 有效 id：`all, tower, wood, bronze, silver, gold, diamond, unlockable, ready`；離開收藏頁重設 `"all"`，唔持久化。

### 4.3 卡面 v2（取代 v1 §5.1.4 卡面部分）

**不變**：卡底 176×150、icon `Rect2(x+10,y+12,56,54)`、卡名 x+80 baseline y+30、副資訊 x+80 baseline y+67、分隔線 `(x+10,y+77)→(x+166,y+77)`、進度條 `Rect2(x+10,y+99,156,6)`、掣 `Rect2(x+10,y+112,156,30)`、`NEW` badge `Rect2(x+6,y+54,36,16)`、hover 抬 2px、selected 2px `#e8edf7`、hit test 用未抬起 rect。

**階級 accent（改）**：頂 accent 4px 由「塔固定 `#4c8fd6`」改為 **`tier_color(card_tier(cid))`**（塔、怪都用自己階）；卡面 icon 光環仍用 `card_kind_color(cid)`（塔藍／怪 tier 色）——光環唔代表階級。

**改動**

| 元素 | v1 | v2 |
|---|---|---|
| 星級 | 3 粒，pitch 14（x+80、94、108）；亮 `#ffd166`／暗 `#33415d` | **5 粒，pitch 12（x+80、92、104、116、128）**，13px `★`；亮 = `i < stars`，暗 `#33415d`；locked 全暗（5 粒都 `#33415d`） |
| 飛行 tag | 右對齊 x+166、baseline y+49（星級行） | **搬去卡名行**：右對齊 x+166、baseline **y+30**，11px `#7dd3fc`；卡名寬度：非飛行 `_fit_text(name, 86, 16)`；飛行 `_fit_text(name, 58, 16)`（飛行怪名 ≤3 字，例 飛蝠／石像鬼／古龍）。星級行唔再畫 tag |
| 卡名顏色 | `#e8edf7` | locked：`#a9b6cf`；其餘 `#e8edf7` |
| 副資訊 | 塔 `#a9b6cf`；怪 tier color | 不變（locked：統一 `#8794ad`，唔用 tier 色，減視覺吸引） |
| 進度左字 | `複製 x／y`／`3★ 滿星` | locked 未夠：`碎片 x／U`；locked 可解鎖：`碎片 x／U`；unlocked：`碎片 x／C`（C = `GameData.star_shard_cost(cid, stars + 1)`）；5★：`5★ 滿星`。11px，唔 cap 顯示值 |
| 進度右字 | `差 N 張`／`可升星 ↑`／`解鎖 Lv4` | locked 未夠：`差 d`；可解鎖：`可解鎖 ↑`；unlocked 未夠：`差 d`；可升星：`可升星 ↑`；5★：`{階}萬能 +1`（**塔都用自己階**：箭塔 `木萬能 +1`、增幅塔 `鑽萬能 +1`）。11px 右對齊 x+166 |
| 進度條 | fill 未夠 accent／可升金／滿星綠 | locked 未夠：fill `tier_color(card_tier(cid))` alpha 0.35；可解鎖：全滿 `#7dd3fc`；unlocked 未夠：fill accent（同 v1，accent 用 tier 色）；可升星：`#ffd166`（混合補足部分用 `#ffd166` 45% alpha 填剩餘段，optional）；5★：全滿 `#7ee787`；pct clamp 0..1，`pct>0` 最少 4px 寬 |
| 掣 | 三態（即時升星） | **五態**（見下表） |

**卡面掣五態**

| 狀態 | 條件 | fill／border／text | label（13px；disabled 12px） | click |
|---|---|---|---|---|
| Locked 未夠 | `!unlocked && shards < U` | `#1a2438`／`#2c3b5e`／`#8794ad` | `仲差 %d 碎片` | 視覺 disabled；click → toast「仲差 %d 碎片先解鎖」＋ error sfx；唔開詳情 |
| **可解鎖** | `!unlocked && shards >= U` | **`#17607f`／`#7dd3fc` 1px／`#eaf9ff`**；hover `#1d7498`；pressed `#124c66` | `解鎖（%d 碎片）` | **開解鎖確認小窗**（`unlock_confirm_card_id = cid`，Q3）；**唔即時扣**；唔開詳情。確認後方由 `meta.unlock_card(cid)` 扣 U、轉 unlocked 1★、toast「解鎖 {名}！1★」、sfx `star_up`；取消唔扣 |
| Unlocked 未夠 | `unlocked && stars<5 && shards+univ < C` | `#1a2438`／`#2c3b5e`／`#8794ad` | `仲差 %d 碎片` | click → toast「碎片不足：仲差 %d（{階}萬能得 %d）」＋ error sfx |
| **可升星** | `unlocked && stars<5 && shards+univ >= C` | `#ffd166`／`#fff0b8` 1px／`#1a1406`；hover `#ffe08a`；pressed `#d9ad4c` | `升星（%d 碎片）`（C） | **開確認小窗**（`star_confirm_card_id = cid`），**唔即時扣**、唔開詳情 |
| **5★ 滿星** | `unlocked && stars >= 5` | `#12261f`／`#2f7d4f` 1px／`#7ee787` | `已滿星 · 5★` | click → toast「已經滿星（5★）；重複碎片會轉做{階}萬能碎片」＋ error sfx |

- `C = GameData.star_shard_cost(cid, stars + 1)`；`U = GameData.card_unlock_cost(cid)`；`t = GameData.card_tier(cid)`；`univ = meta.get_universal(t)`。
- 塔同怪都用 `card_tier(cid)` 決定萬能階；**冇「塔＝銅級」特例**；混合支付／5★ 提示寫 `{階}萬能`（例：箭塔 → 木萬能；增幅塔 → 鑽萬能）。
- 撳卡身（非掣）→ 開詳情（locked 都開 locked 詳情）。

**卡面五狀態視覺（取代 v1 §5.3.1）**

| 狀態 | 觸發 | 視覺 |
|---|---|---|
| **Locked（未夠解鎖）**（新） | `!unlocked && shards < U` | fill `#0f1626`；border 1px `#22304a`；頂 accent 條 `#22304a`（唔用 tier 色）；icon 正常畫再疊 `Rect2(x+10,y+12,56,54)` 填 `Color(0.02,0.03,0.06,0.62)`；名 `#a9b6cf`；副資訊 `#8794ad`；5 粒暗星 `#33415d`；進度左 `#a9b6cf`、右 `#8a97b3`；bar fill `tier_color(card_tier(cid))` alpha 0.35；掣 disabled；**hover：border `#3a4f78`，唔抬升、唔改 fill**；pressed 唔變；唔設 NEW pulse（locked 卡都可以係新抽到，NEW badge 照疊） |
| **可解鎖**（新） | `!unlocked && shards >= U` | fill `#131b2e`；**border 2px `#7dd3fc`**；頂 accent 條用返正常 accent（`tier_color(card_tier(cid))`）；icon 正常（唔加暗層）；名 `#e8edf7`；5 粒星第 1 粒亮金、其餘暗（解鎖後會係 1★）；進度左／右 `#7dd3fc`；bar 全滿 `#7dd3fc`；掣青（上表）；hover：fill `#1c2942`、抬 2px、border `#a5e6ff`；selected 2px `#e8edf7` 優先 |
| Normal／Hover／Pressed／Selected | 同 v1 | fill／border／抬升同 v1（locked 例外見上）；可升星 card hover border `#ffe08a` |
| **Ready（可升星）** | `unlocked && can_star_up(cid)` | 同 v1 金框金掣；進度左字 `#ffd166`、右 `可升星 ↑` `#ffd166`；bar 金（混合段淡金 optional）；星級：已亮星金，下一粒可用 `#ffe08a` 外框提示（optional） |
| 未夠（unlocked） | unlocked 且唔夠、未 5★ | 同 v1「未夠」：正常 border、進度 `#a9b6cf`／`#8a97b3`、灰掣 |
| **5★ 滿星** | `unlocked && stars >= 5` | 5 粒全金星；進度左 `5★ 滿星`、右 `{階}萬能 +1`、bar 全滿綠 `#7ee787`；掣綠 disabled；**border 維持一般（唔加綠框）**；hover 同 normal |
| New（reveal 中） | `cid in collection_reveal` | 同 v1：NEW badge；border 青 1.5px 只喺非 ready／非 unlockable／非 selected 時用；unlockable 青框、ready 金框優先；開箱後 pulse 600ms |
| Empty（無卡） | ids 空 | 唔畫卡（§4.6） |

**Conflict resolution（取代 v1）**：`selected` 2px `#e8edf7` > `ready` 2px `#ffd166` > `unlockable` 2px `#7dd3fc` > `new` 1.5px `#7dd3fc` > hover／normal border。fill 由 hover／pressed 覆寫（locked hover 除外）。badge 獨立疊加。進度／掣永遠由資料決定。

**Summary panel（n≤4；v2 文案）**——位置、尺寸、垂直置中同 v1；accent bar 同標題色：

| filter | accent／標題色 | 標題（14px） | 第 1 行（12px `#a9b6cf`） | 第 2 行（11px `#8a97b3`） |
|---|---|---|---|---|
| tier（木／銅／銀／金／鑽） | tier color lightened 0.15 | `{階}怪獸 · 4 種` | `寶箱權重 %d · 解鎖 %d · 升星 %d／%d／%d／%d 碎片`（例：`寶箱權重 45 · 解鎖 5 · 升星 10／20／30／40 碎片`；銀：`權重 16 · 解鎖 4 · 升星 8／16／24／32`） | `此階可升星 %d 種 · 5★ %d 種`（shown 4 張計） |
| `ready` | `#ffd166` | `可升星卡牌 · %d 種` | `撳「升星」會先開確認小窗（原始碎片＋同階萬能碎片）` | `升星後數值提升；3★ 解鎖局內 Lv4、5★ 解鎖局內 Lv5` |
| `unlockable` | `#7dd3fc` | `可解鎖卡牌 · %d 種` | `撳「解鎖」會開確認小窗（只用該卡原始碎片）` | `解鎖後 1★；萬能碎片唔可以用嚟解鎖` |

- `tower` filter（12 張、6×2）v1 冇 summary；照舊冇（12 張唔觸發 n≤4）。
- tier line 1 長度：`寶箱權重 45 · 解鎖 5 · 升星 10／20／30／40 碎片` 約 30 字（12px ≈ 300px）< 560−48，OK。

### 4.4 Dock 同 reveal（修訂 v1 §5.1.5；幾何不變）

**A. 預設狀態**

| 元素 | 位置 | 內容／樣式 |
|---|---|---|
| Accent bar | `Rect2(84, 804, 4, 64)` | `#4c8fd6`（不變） |
| 標題 | x=100、baseline 819 | **`點樣解鎖同升星？`**，14px，`#ffd166` |
| 第 1 行 | x=100、baseline 842 | `完成對戰送寶箱 ×1；每箱抽 3 份碎片。未解鎖卡儲夠原始碎片解鎖；已解鎖卡儲夠可升星（最高 5★）。` 13px `#cfd8ea` |
| 第 2 行 | x=100、baseline 864 | `5★ 後重複碎片 1:1 轉同階萬能碎片（只可補升星）；解鎖同升星都會開確認小窗。` 12px `#8a97b3` |
| 規則掣 | `Rect2(1404, 824, 112, 36)`（不變） | `規則／機率`；click → `overlay = "collection_rules"` |

- 兩行文字最右約 x≈880，唔撞規則掣（1404）；用 `_fit_text(..., 1280, 13)`／`_fit_text(..., 1280, 12)` 保護。

**B. 開箱結果狀態**

| 元素 | 位置 | 內容／樣式 |
|---|---|---|
| Accent bar | `Rect2(84, 802, 4, 68)` | `#ffd166`（不變） |
| 標題 | x=100、baseline 813 | **`最新開箱 ×%d · 碎片 +%d`**（兩個 `%d` 都係 `reveal.size()`，通常 3），12px `#ffd166` |
| 清除掣 | `Rect2(1452, 796, 64, 24)`（不變） | `清除`；行為同 v1 |
| 結果 tile ×j | `Rect2(100 + 475j, 820, 465, 54)`（不變） | 見下 |

**Reveal tile（anatomy 不變；狀態行改碎片）**
- fill、border、頂 3px accent、icon 40×40、名（`＋{名}`，`_fit_text(...,130,14)`）、tag（`塔` 或 `%s階`）、hover、click → 開詳情：全部同 v1。
- icon 星級：用 item 嘅 `stars`（1..5）；kind=`universal` 時 item 嘅 `stars` 係 5。（`draw_icon` 原生已支援 stars 1–5——`maxi(1, stars)`；現有 code 已咁做。）
- **狀態行**（x+56、baseline y+40、11px、`_fit_text(...,399,11)`）依 `item.kind`：

| item | 條件 | 文案 | 顏色 |
|---|---|---|---|
| `shard` | 未解鎖、未夠 | `碎片 +1 · 而家 {shards}／{unlock_cost} · 差 {d}` | `#a9b6cf` |
| `shard` | 未解鎖、剛可解鎖 | `碎片 +1 · 而家 {shards}／{unlock_cost} · 可以解鎖！` | `#7dd3fc` |
| `shard` | 已解鎖、未夠 | `碎片 +1 · 而家 {shards}／{next_cost} · 差 {d}` | `#a9b6cf` |
| `shard` | 已解鎖、可升星（含混合） | `碎片 +1 · 而家 {shards}／{next_cost} · 可升星！` | `#ffd166` |
| `universal` | 已 5★ 轉化 | `已滿星 5★ · 轉化為{階}萬能碎片 +1（而家 {universal}）`；塔用自己階（例：`木萬能碎片`） | `#7ee787` |

- `item` 欄位見碎片 pack §5.2.3；`d = max(0, cost - shards)`；`next_cost` 用 `star_shard_cost(cid, stars+1)`（item 已附）。
- 同一箱抽到同一張兩次：兩個 tile，各自當時 `shards`／`universal`；grid 只畫一個 NEW。
- 開箱成功 toast：`開咗 1 個寶箱：+3 碎片`（取代 v1 `+3 張卡`）；`collection_filter = "all"`；`collection_reveal = reveals`；`NEW` 集合＝card_id 去重；sfx `chest`。

### 4.5 詳情 popup v2（取代 v1 §5.1.7；幾何以 ui-spec v2 §4 為準）

**共通**：`Rect2(568, 140, 464, 620)`（inner_x 588、inner_w 424）、關閉 `Rect2(990, 148, 32, 32)`、背景 click 關、←／→／A／D 切卡、Esc／Enter／Space／×／背景關（除非確認窗開住）；`U` 鍵：unlocked 且 `can_star_up` → 開**升星確認小窗**；否則 toast 講原因（locked 詳情冇 `U`）。標題 5 粒星（`MAX_STARS=5`；`name_max_w` 減 80px；4 字名仍夠位）。舞台／屬性 2×3／特性位置不變。accent 用 `tier_color(card_tier(cid))`（塔都用自己階）；badge 寫 `{階}階防禦塔`／`{階}階怪獸`。屬性 tiles 永遠展示 **1★ 基礎值**（唔乘星級；倍率喺進度區講）。詳情內升星／解鎖**唔會即時**——撳掣／U 都係開確認小窗。

**A. Unlocked 版（v1 結構＋以下改動）**

| 位置 | v2 內容 |
|---|---|
| 標題星 | 5 粒，`i < stars` 金 `#ffd166`，否則 `#33415d`；x = `mx+mw-44-(5-i)*16`（沿用現有公式，MAX_STARS 改 5 自動） |
| 分隔線／section | 分隔線 `my+414`（554）；section `卡片進度與升星` `my+432`（572） |
| 星級軌（取代 3 node） | **5 node**：`node_xs[k] = inner_x + 30 + k*(inner_w-60)/4`（k=0..4 → **618／709／800／891／982**），`node_y = my+450`（**590**），半徑 **11**；連線 achieved 金、否則 `#2c3b5e`；node 內 `★`；achieved 金、next accent、其餘 muted（下一粒外圈 `#ffe08a` optional）；label 10px baseline `my+472`（**612**）：`1★ 起始`、`2★ {C2}`、`3★ {C3}`、`4★ {C4}`、`5★ {C5}`（例 `2★ 10`、`3★ 20`、`4★ 30`、`5★ 40`）；已滿 5★ 全部金 |
| 進度行（baseline `my+490`／630） | 10px；左 label `原始碎片` muted；右：未夠 `碎片 {shards}／{C}（仲差 {d}）` `#a9b6cf`；可升星且原始夠 `碎片 {shards}／{C} · 可以升星！` `#ffd166`；可升星但要混合 `碎片 {shards}／{C} · 可用{階}萬能 {univ}` `#ffd166`；5★ `已滿星 5★（最高）· 重複碎片 → {階}萬能碎片` `#7ee787` |
| 進度條 | `Rect2(inner_x, my+496, inner_w, 11)`（636–647）；fill = 原始部分 `clamp(shards/C)`；混合補足段用金 45% alpha（fallback：`clamp((shards+univ)/C,0,1)` 純金 fill） |
| 加成行（baseline `my+518`／658） | 10px `#9fb0cc`：`升星加成：{屬性} ×{cur} → ×{next}（{next}★）` ＋（next=3：` · 解鎖局內 Lv4`；next=5：` · 解鎖局內 Lv5`）；5★：`已達最高倍率 ×1.60（5★）· Lv3／Lv5 效果已解鎖`（綠）。屬性字：塔 `傷害與生命`；怪有護盾 `生命與護盾`、否則 `生命`；例：2★→3★ 箭塔 `升星加成：傷害與生命 ×1.15 → ×1.30（3★） · 解鎖局內 Lv4` |
| **Lv3 效果行**（baseline `my+537`／677） | 11px：`[Lv3]` chip（accent fill 0.20、border accent 0.55、text accent.lightened(0.35)、26×14，x=inner_x，y=baseline−11）＋ text x=inner_x+32，`_fit_text(text3, inner_w−32, 11)`，`#cfd8ea`；無效果 → 唔畫行或畫 `—`（效果全文見 `effects-lv3-lv5.md`） |
| **Lv5 效果行**（baseline `my+555`／695） | 11px：`[Lv5]` chip（5★ 金／未到 muted）＋ text（stars<5 前綴 `（5★ 解鎖）` `#8a97b3`；5★ 綠 `#7ee787`） |
| 升星掣 `_card_detail_star_rect()` = `Rect2(588, 706, 424, 32)` | 14px；可升星原始夠：金 `升星到 {n+1}★（消耗 {C} 碎片）`；可升星要混合：金 `升星到 {n+1}★（碎片 {x}＋萬能 {u}）`；未夠：灰 `碎片不足（仲差 {d}）`（disabled；click toast）；5★：綠 disabled `已滿星（最高 5★）`；可升星 click → **開升星確認小窗**（`star_confirm_card_id = cid`）；未夠／5★ click → toast |
| Hint（baseline `my+612`／752） | 10px：`←／→ 切換卡牌 · U 升星 · Esc 閂埋　｜　碎片由寶箱抽到（每次對戰送 1 箱）`；全部 `_fit_text` |

**B. Locked 版（Q10：灰色 1★ 基礎屬性）**

- Badge `{階}階防禦塔`／`{階}階怪獸`；subtitle 前綴 `未解鎖 · `（muted）；art = tier accent darkened 0.35 ＋暗層 `Color(0.02,0.03,0.06,0.55)`；左上 `未解鎖` tag `Rect2(inner_x+10, my+70, 54, 18)`（fill `#22304a`、text `#a9b6cf` 10px）；標題 5 粒暗星 `#33415d`。
- 屬性：section 標題 `屬性（解鎖後 1★）`；tile label `#7d8aa6`、value `#a9b6cf`（hot tile value `#c7b27a`、左條金色 0.5 alpha）；特性 `#a9b6cf`／desc `#7d8aa6`。
- 進度區（取代星級軌）：
  - section `解鎖進度` `my+432`（572）。
  - 大進度條 `Rect2(inner_x, my+442, inner_w, 14)`（582–596）：track `#0b1324`、border `#2c3b5e`；可解鎖時全滿 tier 色（`tier_color(card_tier(cid))`）。
  - 進度字 baseline `my+468`（608）11px：左 `原始碎片 {shards}／{U}`（唔 cap）；右 `可以解鎖！`（tier 色 lightened）或 `仲差 {d} 碎片` `#a9b6cf`。
  - 預覽行 baseline `my+488`（628）10px `#8a97b3`：`解鎖後 1★；升至 5★ 共需 {4B} 原始碎片（可補{階}萬能）。`
  - 第二行 baseline `my+508`（648）10px `#8a97b3`：`解鎖後可升星：3★ 解鎖局內 Lv4、5★ 解鎖局內 Lv5`。
  - 效果行 1／2（`my+537`／`my+555`）同 unlocked 位置，但 muted `#8a97b3`、chips muted；Lv5 前綴 `（5★ 解鎖）`。
  - **解鎖掣** `_card_detail_unlock_rect()` = `Rect2(588, 706, 424, 32)`：可解鎖青主掣 `解鎖（消耗 {U} 原始碎片）`（click → **開解鎖確認小窗**，唔即時）；未夠 disabled `原始碎片不足（仲差 {d}）`（click → toast「仲差 {d} 碎片先解鎖」＋ error）。
  - Hint baseline `my+612`（752）：`←／→ 切換卡牌 · Esc 閂埋　｜　撳「解鎖」開確認小窗；原始碎片集齊先解鎖（唔可以用萬能碎片）`。
- 解鎖確認後，詳情即時轉 unlocked 1★ 版（同一個 modal）；`collection_selected` 不變，`stars=1`、unlocked=true。

### 4.6 空狀態（修訂 v1 §5.1.8）

| 情境 | 條件 | panel／內容 |
|---|---|---|
| Filter 後 0 張 | `collection_filter == "ready"` 且 R==0 | 同 v1 底 `Rect2(520,378,560,164)`；icon `★` 22px `#ffd166`；標題 `而家冇卡可以升星`；副標 `開寶箱儲多啲碎片；原始唔夠可以用同階萬能碎片補足。`；主掣 `睇全部卡` |
| Filter 後 0 張（新） | `collection_filter == "unlockable"` 且 L==0 | 同 panel；icon `◆` 22px `#7dd3fc`；標題 `而家冇卡可以解鎖`；副標：如果全部 32 張已解鎖 → `全部 32 張卡已解鎖！`，否則 `開寶箱儲原始碎片，夠數就可以解鎖。`；主掣 `睇全部卡` |
| 其他 filter 0 張（理論唔會：tier 每階 4 張固定） | — | 標題 `呢個篩選暫時冇卡`、副標 `試下切換其他篩選。`、主掣 `重設篩選`（同 v1 通用 fallback） |
| ~~真正冇卡（未擁有）~~ | — | **刪除**：locked 卡照顯示，全池永遠 32 張；`all` filter 唔會 0 張 |

- 主掣位置 `Rect2(700, 470, 200, 40)`、色票同 v1；click → `collection_filter = "all"`，sfx click。
- 空狀態出現時：grid 唔畫卡；dock 照常；快速 chip 維持 on（count=0）畀玩家睇到係 filter 結果；info line 照顯示全池數字。
- 時序：升星／解鎖成功後 R／L 變 0 → 下一 frame 顯示空狀態；toast 照出。

### 4.7 規則 modal（取代 v1 §5.1.6）

- 觸發／關閉／scrim 同 v1（`overlay = "collection_rules"`；Esc／×／閂埋／點背景關）。
- Panel：**`Rect2(460, 100, 680, 700)`**（x 460..1140、y 100..800）；fill `#131b2e`、border 2px `#2c3b5e`、頂 4px `#4c8fd6`。
- 標題：`收藏規則／寶箱機率`，24px `#ffd166`，置中 x=800、baseline 152。
- 關閉掣：**`Rect2(1092, 112, 32, 32)`**，`×` 16px。
- 內容區：x=490、寬 620；section heading 15px `#ffd166`；body 13px `#cfd8ea`；20px 行距；用 `_wrap_text(..., 620, 13)`。
- **內容 6 段（唯一來源：ui-spec v2 §6；一頁過 V11）**：1 開箱、2 權重＋塔五階表（木 arrow｜銅 frost、watcher、venom、flame｜銀 cannon、tesla、armorBreaker｜金 sniper、vault、twin｜鑽 amplifier）、3 解鎖（含解鎖確認窗、萬能不可解鎖）、4 升星（成本表、混合支付、確認窗）、5 萬能碎片（1:1、同階、塔按自己階）、6 升星同局內等級（倍率表、Lv3–5 對應、Lv3／Lv5 特殊效果、Lv5 升級費 ×4.2／×3.9）。
- Footer：主掣 `閂埋（Esc）` **`Rect2(730, 742, 140, 40)`**（14px，fill `#2d4a7a`、border `#4c8fd6`）；**唔再畫 hint 行**（v1 嘅 baseline 700 hint 取消；panel 底 800，按鈕底 782，留 18）。
- 實作備註：6 段實際高度要逐段用 `_wrap_text` 量；如超出 100..700（內容區底 700，按鈕頂 742，留 42），先 body 13→12.5 無效（font size 要整數，改 12px）或者拆兩欄（左 3 段、右 3 段，欄寬 300）；**唔可以溢出 panel**。成本表可寫成兩行文字，唔使畫格。

### 4.8 主要流程（取代 v1 §5.1.9）

1. **入收藏頁**：`collection_filter = "all"`；清 `collection_reveal`、`hover`、`star_confirm_card_id`、`unlock_confirm_card_id`、`overlay`。新檔會見到 12 unlocked（1★）＋20 locked。
2. **解鎖**：撳 `◆ 可解鎖 L` → 只顯示可解鎖卡（順序 `ALL_CARD_IDS`）；撳卡面青掣（或 locked 詳情的解鎖掣）→ **開解鎖確認小窗**（唔即時扣）→ Enter／Space／確認解鎖 → `meta.unlock_card(cid)` → 小窗關、該卡變 unlocked 1★、L 減 1（如果 filter 變空 → 空狀態）、toast、sfx `star_up`；Esc／取消／點 scrim → 唔扣、返原本 context。撳卡身開 locked 詳情，解鎖後詳情即時轉 unlocked 版。
3. **升星（由 grid）**：撳可升星卡金掣 → **開升星確認小窗**（唔即時扣）→ Enter／Space／確認升星 → `meta.star_up(cid)` → 小窗關、toast、sfx `star_up`、grid 更新；Esc／取消／點 scrim → 唔扣、返 grid。撳金掣**唔會**開詳情。
4. **升星（由詳情）**：撳卡身開詳情 → 撳詳情金掣或 `U` → 開確認小窗（詳情留喺下面）→ 確認 → 詳情即時更新（星軌／進度／加成／掣）＋ grid 同步；取消 → 返詳情；詳情開住再撳 `U` 唔會疊第二個窗。
5. **睇詳情**：撳卡身（非掣）→ 詳情（locked 或 unlocked 版）；←／→ 切換（喺當前 filter subset 內循環，包括 locked 卡）。
6. **開箱**：撳 `開寶箱（Space）` 或 Space／Enter（無 overlay、無 confirm 時）：成功 → `meta.open_chest()`（全 32 張池、每抽碎片／滿星轉萬能）→ `collection_filter = "all"` → reveal dock → NEW badge＋600ms pulse → toast `開咗 1 個寶箱：+3 碎片` → 寶箱 chip −1；失敗（chests ≤ 0）→ toast＋ error，版面不變。連續開箱取代舊 reveal；`清除` 回預設 dock 並清 NEW。
7. **睇規則**：dock `規則／機率` → 規則 modal；Esc／×／閂埋／點背景關。
8. **返回**：header `返回（Esc）` 或無 overlay 時 Esc → 主選單。
9. ~~去揀牌組~~：**刪除**。牌組入口唔喺收藏頁；v1 嘅 return context（`deck_return_screen`）唔需要。

### 4.9 命中次序同鍵盤（取代 v1 §5.1.10）

**Click 次序（`_click_collection(pos)` 建議流程）**

1. 若 `star_confirm_card_id != ""` 或 `unlock_confirm_card_id != ""`（互斥，最多一個）：先 check `_confirm_ok_rect()`（確認升星／解鎖）→ `_confirm_cancel_rect()`（取消）→ `_confirm_close_rect()`（取消）→ panel 外（scrim，取消）；panel 內空位 no-op；**return**（唔好跌落詳情／grid／rules）。
2. 若 `overlay == "collection_rules"`：關閉掣、閂埋掣、panel 外背景；return。
3. 若 `overlay == "card_detail"`：詳情關閉掣、詳情升星掣／解鎖掣（可升星／可解鎖 → 開對應 confirm；否則 toast）、卡身點擊（no-op）、背景（關詳情）；return。
4. 收藏頁 base：
   1. `_collection_back_rect()` → menu
   2. `_collection_open_rect()` → `_open_chest()`
   3. 分類 chips k=0..6（`_collection_filter_rect(k)`）
   4. `_collection_unlockable_rect()` → filter `"unlockable"` toggle
   5. `_collection_ready_rect()` → filter `"ready"` toggle
   6. `_collection_rules_rect()`（只在預設 dock）→ 規則 modal
   7. 有 reveal：`_collection_reveal_clear_rect()` → 清 reveal；再 3 個 `_collection_reveal_tile_rect(j)` → 開該卡詳情
   8. ids 空：空狀態主掣 → `collection_filter = "all"`
   9. 逐張卡 i：先 `_collection_star_rect(i)`（卡內掣，不管 enabled）→ 依狀態：locked 未夠／unlocked 未夠 → toast；可解鎖 → `_try_unlock(id)`（開解鎖 confirm）；可升星 → `_try_star_up(id)`（開升星 confirm）；5★ → toast；再 `_collection_card_rect(i)` → `_open_card_detail(id)`；return。
5. 其他區域：no-op。

**鍵盤**

- **確認窗開住（`star_confirm_card_id != ""` 或 `unlock_confirm_card_id != ""`，最優先）**：`Enter`／`Space`／`KP Enter` → 確認（升星／解鎖）；`Esc` → 取消；`←／→／A／D／U／L／R`、開箱 key 全部封鎖（no-op）；`Space` 唔會開箱。
- 規則 modal：Esc → 關；Enter／Space no-op；其他忽略。
- 詳情 modal：`←／→／A／D` 切換；`U` → unlocked 且可升星就開升星 confirm、否則 toast（locked 詳情冇 `U`）；`Esc`／`Enter`／`Space`／×／背景 → 關（同 v1；confirm 開住時除外）。
- 收藏頁 base（無 overlay）：`Space`／`Enter`／`KP Enter` → `_open_chest()`；`Esc` → 主選單；不加 grid 方向鍵；`U` 唔綁（避免誤開窗）。
- 注意：key handler 要**先**檢查兩個 confirm state，再 `collection_rules`，再 `card_detail`，最後 base；任何時候確認窗／overlay 開住都唔可以觸發 `_open_chest()`；`M` 全域靜音仍然最前（同 ui-spec v2 §8）。

---

## 5. 視覺 token 同字體

### 5.1 新增／改動 token（v1 §5.2.1 之上）

| Token（建議名） | Hex／值 | 用途 |
|---|---|---|
| `COL_UNLOCK` | `#7dd3fc` | 可解鎖：2px 框、進度字、bar、chip text、空狀態 icon（同 `COL_NEW`／flying 共用色） |
| `COL_UNLOCK_BG` | `#17607f` | 可解鎖主掣 fill |
| `COL_UNLOCK_HOVER` | `#1d7498` | 可解鎖掣 hover |
| `COL_UNLOCK_PRESSED` | `#124c66` | 可解鎖掣 pressed |
| `COL_UNLOCK_TEXT` | `#eaf9ff` | 可解鎖掣文字 |
| `COL_UNLOCK_BORDER_HOVER` | `#a5e6ff` | 可解鎖卡 hover 框 |
| `COL_UNLOCK_BG_ON`（chip on） | `#175a75` | `◆ 可解鎖` chip active fill |
| `COL_LOCKED_BG` | `#0f1626` | locked 卡底 |
| `COL_LOCKED_BORDER` | `#22304a` | locked 卡框、locked 頂條 |
| `COL_LOCKED_HOVER_BORDER` | `#3a4f78` | locked 卡 hover 框 |
| `COL_LOCKED_OVERLAY` | `Color(0.02, 0.03, 0.06, 0.62)` | locked 卡 icon 暗層 |
| `COL_LOCKED_TEXT` | `#a9b6cf` | locked 卡名、進度左字 |
| `COL_LOCKED_MUTED` | `#8794ad` | locked 副資訊、進度右字 |
| `COL_SHARD_MIXED` | `Color("#ffd166")` alpha 0.45 | 混合支付 bar 嘅萬能補足段（optional） |
| `COL_CONFIRM_SCRIM` | `Color(0.015, 0.025, 0.06, 0.72)` | 確認小窗 scrim（比詳情 0.8 略淡） |
| `COL_CONFIRM_OLD` | `#a9b6cf` | 確認窗「目前」數值 |
| `COL_CONFIRM_ARROW` | `#5f6f8c` | 確認窗 `→` |
| `COL_CONFIRM_NEW` | `#7ee787` | 確認窗「升後」數值、delta、5★ 目標星提示（= `COL_GOOD`） |
| `COL_CONFIRM_OK_BG` | `#ffd166`（hover `#ffe08a`、pressed `#d9ad4c`、border `#fff0b8`、text `#1a1406`） | 確認小窗「確認升星」掣（同金主掣一套） |
| `COL_CONFIRM_CANCEL_BG` | `#3a4358`（hover `#4a5570`、pressed `#2f374a`、border `#5a6888`、text `#e8edf7`） | 確認小窗「取消」掣（同返回掣一套） |
| 碎片 token（原始） | 8×8 方形；`tier_color(card_tier(cid))`（塔、怪都用自己階） | 確認小窗消耗列表、萬能列（原始用途：詳情／小窗） |
| 碎片 token（萬能） | 8×8 菱形；tier 色 | 萬能碎片列、確認小窗消耗列表 |

- 對比檢查：`#eaf9ff` on `#17607f` ≈ 6.6:1；`#7dd3fc` on `#131b2e` ≈ 10.6:1；`#7dd3fc` on `#175a75` ≈ 4.6:1（title 13px medium）；`#a9b6cf` on `#0f1626` ≈ 9.0:1；`#7ee787` on `#131b2e` = 11.2:1；`#8794ad` on `#0f1626` ≈ 5.4:1；`#5f6f8c` 只做箭頭裝飾（非資訊）；`#1a1406` on `#ffd166` = 12.7:1；`#e8edf7` on `#3a4358` ≈ 8.6:1。
- 禁：`#8794ad` 做 11px 以下主要資訊（同 v1）；青唔做大面積背景（解鎖掣用深青 `#17607f` 底＋青框，唔用 `#7dd3fc` 全填）；綠唔用嚟做「可升星」。

### 5.2 語意規則（v1 §5.2.4 擴充）

- **金 `#ffd166`**：可升星（框／掣／進度／chip）＋標題＋星級＋確認小窗主掣；唔用嚟表示「普通／已滿／已完成」。
- **青 `#7dd3fc`**：新取得（NEW badge／pulse）＋**可解鎖**（2px 框／進度／bar／青掣／chip）＋飛行 tag；面積限制：大面積用深青底，唔用純青填。
- **綠 `#7ee787`**：已滿星（進度／掣）＋**成功（toast／sfx 語意）**＋**確認小窗升後新值同 delta**（正向變化）；唔用嚟做「可升星」。
- **tier color**：卡牌階級（塔、怪都用自己階：頂條、詳情／確認窗 accent、副資訊、summary、reveal accent、萬能碎片數字、碎片 token）；卡面 icon 光環另用 `card_kind_color(cid)`（塔藍 `#4c8fd6`／怪 tier 色），只作光環／art 底；唔用 tier color 畫升星／解鎖掣（金／青語意優先）。金階 `#ffd166` 同可升星金嘅潛在混淆維持 v1 處理（靠形狀／面積分）。
- **藍 `#2d4a7a`／`#4c8fd6`**：次要行動（active filter、規則閂埋、空狀態 CTA）；冇咗去牌組。
- **灰**：中性（返回、關閉、取消）＋ disabled；locked 卡用更深灰藍系（`#0f1626`／`#22304a`），同「已解鎖但碎片唔夠」嘅 disabled 掣區分。
- 一畫面同時最多：1 主 CTA（開寶箱）、≤N 金掣（可升星卡）、1 青掣（可解鎖卡，刻意可多）、1 中性返回；confirm 開住時下面全部被 scrim 壓暗。

### 5.3 字體／字級（v1 §5.2.2 增補 row）

| 位置 | 字級 | 顏色 | 備註 |
|---|---|---|---|
| 卡面 5 星 | 13px | `#ffd166`／`#33415d` | pitch 12；locked 全暗 |
| 飛行 tag（名行） | 11px Medium | `#7dd3fc` | 右對齊 x+166、baseline y+30 |
| 可解鎖掣 | 13px Medium | `#eaf9ff` | `解鎖（%d 碎片）` |
| 5★ 掣 | 12px Medium | `#7ee787` | `已滿星 · 5★` |
| 快速 chip `◆ 可解鎖` | 13px Medium | 見 §4.2 | — |
| 萬能碎片列 | 12px Regular | label `#8a97b3`；數字 tier 色 | baseline 136 右對齊 |
| Locked 詳情 tag | 10px | `#a9b6cf` | fill `#22304a` |
| 詳情星級軌 label | 10px | 金／`#8a97b3` | `1★ 起始`、`2★ 10`…；10px 只用喺呢個裝飾／短標，主要進度資訊仍有 11px 以上（可改 11px 如夠位） |
| 確認小窗標題 | 20px Bold/600 | `#ffd166` | `確認升星`／`確認解鎖` |
| 確認小窗 section | 13px Medium | `#ffd166` | 升星：`屬性變化（Lv1 基礎值）`、`今次消耗`；解鎖：`解鎖後（1★ 基礎值）`、`今次消耗` |
| 確認小窗 row | 13–14px | label `#a9b6cf`；升星舊值 `#a9b6cf`、新值／delta `#7ee787`；解鎖 value `#cfd8ea`；箭頭 `#5f6f8c` | 數值右對齊 |
| 確認小窗副行 | 11–12px | `#a9b6cf`／`#8a97b3` | 名、階、`升星 x★ → y★`／`解鎖後 1★`、轉化提示 |
| 確認小窗掣 | 14px Medium | 升星確認 `#1a1406` on 金；解鎖確認 `#eaf9ff` on `#17607f`；取消 `#e8edf7` | 228×44 |

其餘 v1 字級表不變；最小字級維持 9px（只限 NEW badge）／10px（限短標）。

---

## 6. 版面公式 delta（v1 §5.4.5 之上）

```
# 改動
_collection_chest_chip_rect()    = Rect2(1028, 16, 160, 40)
_collection_open_rect()          = Rect2(1196, 12, 212, 48)
_collection_back_rect()          = Rect2(1416, 16, 116, 40)
# 刪除：_collection_deck_rect()、deck_return_screen

_collection_unlockable_rect()    = Rect2(1180, 82, 168, 34)     # 新
_collection_ready_rect()         = Rect2(1356, 82, 176, 34)     # 改位置（v1: 1336,82,196,34）

_rules_panel_rect()              = Rect2(460, 100, 680, 700)    # 改（v1: 500,160,600,580）
_rules_close_rect()              = Rect2(1092, 112, 32, 32)     # 改
_rules_done_rect()               = Rect2(730, 742, 140, 40)     # 改

# 新（確認小窗）
_confirm_panel_rect()            = Rect2(540, 228, 520, 444)
_confirm_close_rect()            = Rect2(1012, 242, 32, 32)
_confirm_ok_rect()               = Rect2(808, 606, 228, 44)
_confirm_cancel_rect()           = Rect2(564, 606, 228, 44)
# 確認小窗內部座標見 ui-spec v2 §5（identity row 564,282；divider 344／474；屬性 rows 394／420／446；消耗 rows 522／546；summary 568；hint 586）；解鎖窗額外有標題 266、section 368／492、rows 394／420／446、消耗 row 516／540、說明 562、optional Lv3 584

# 不變（照 v1）
_collection_card_rect(i, n)      # 公式不變（含 summary n<=4 垂直置中）
_collection_star_rect(i)         = card_rect.position + (10,112), size (156,30)   # 同時做解鎖／升星掣
_collection_reveal_tile_rect(j)  = Rect2(100 + 475*j, 820, 465, 54)
_collection_reveal_clear_rect()  = Rect2(1452, 796, 64, 24)
_collection_rules_rect()         = Rect2(1404, 824, 112, 36)
_empty_cta_rect()                = Rect2(700, 470, 200, 40)
_collection_summary_rect(n)      = Rect2(520, y0 + total_h + 24, 560, 72)         # n<=4
_collection_detail_rect()        = Rect2(568, 140, 464, 620)
_collection_close_card_rect()    = Rect2(990, 148, 32, 32)
_card_detail_star_rect()         = Rect2(588, 706, 424, 32)      # 升星掣（ui-spec v2 §4.1）
_card_detail_unlock_rect()       = Rect2(588, 706, 424, 32)      # 解鎖掣（locked 詳情；ui-spec v2 §4.2）
```

- `_collection_filtered_ids()`：
  - `"ready"`：`ALL_CARD_IDS` 中 `meta.can_star_up(cid)`（新 predicate）。
  - `"unlockable"`：`ALL_CARD_IDS` 中 `meta.can_unlock(cid)`。
  - 其他同 v1。
- 卡面內部座標（v2）：星 5 粒 x+80+12k、y+49；飛行 tag x 右對齊 166、y+30；其餘同 v1。

---

## 7. Code 對照（v1 §5.6 修訂；API 名以 `api-and-open.md` §3–§5 為準）

- `scripts/game_data.gd`／`scripts/meta.gd`：全部見 `api-and-open.md` 同碎片 pack（`MAX_STARS=5`、`MAX_LEVEL=5`、`LEVEL4_STAR=3`、`LEVEL5_STAR=5`、`UNIVERSAL_TIERS`、`star_shard_cost`、`card_unlock_cost`、`card_tier`、`tier_color`、`tier_name`、`card_kind_color`、`is_unlocked`、`get_shards`、`get_universal`、`can_unlock`、`can_star_up`、`split_payment`、`unlock_card`、`star_up`、`chest_pool`、`open_chest` 新 reveal 格式、`normalize_inventory` v3 遷移、`max_level_for_star`、`level_effect`）。
- `scripts/main.gd`：
  - 常數：`COLLECTION_FILTERS` 保留 7 個分類；`UNLOCKABLE_FILTER := "unlockable"`、`READY_FILTER := "ready"`（或加入陣列但另畫位置）；`MAX_STARS` 引用 `GameData.MAX_STARS`。
  - State：新增 `var star_confirm_card_id: String = ""`、`var unlock_confirm_card_id: String = ""`（**互斥**）；`collection_filter` 加 `"unlockable"`；`collection_reveal` 維持；`collection_selected` 維持；`overlay` 維持 `"collection_rules"`／`"card_detail"`（confirm 唔用 `overlay`，用獨立 state，避免覆蓋詳情）。
  - `_open_collection()`：清空兩個 confirm state。
  - `_draw_collection()`：重寫 header（3 元素）、toolbar（2 快速 chip＋5 數字＋萬能列）、grid；dock 拆 `_draw_collection_dock()`；summary panel 文案 v2。
  - `_draw_collection_card()`：5 星、飛行 tag 搬位、碎片進度、五狀態、五態掣、locked 暗層；accent 用 `tier_color(card_tier(cid))`；icon 光環保留 `card_kind_color(cid)`。
  - `_draw_collection_reveal()`：狀態行依 `kind`；標題碎片；icon stars。
  - `_draw_star_confirm()`／`_draw_unlock_confirm()`（新，共用外框）：畫喺 `_draw_card_detail()` 之後（最頂層）；scrim、panel、屬性差（綠）／解鎖後 1★、消耗、掣。accent = `tier_color(card_tier(cid))`。
  - `_draw_card_detail()`：5 星（自動）、5 node 星軌（618／709／800／891／982，y=590，見 §4.5）、locked 版分支、進度／加成／Lv3／Lv5 效果行／掣文案、`U` 提示。
  - `_draw_collection_rules()`：新 panel 尺寸、6 段內容（ui-spec v2 §6）。
  - Rects：§6 全部。
  - `_click_collection()`：§4.9 次序（兩個 confirm 最優先；刪 deck 分支；加 unlockable chip；可升星 → 開升星 confirm；可解鎖 → 開解鎖 confirm）。
  - `_try_star_up(cid)`：`if meta.can_star_up(cid): star_confirm_card_id = cid else: toast 原因 + error sfx`；`_try_unlock(cid)`：`if meta.can_unlock(cid): unlock_confirm_card_id = cid else: toast + error sfx`。
  - 新增 `_confirm_star_up()`（呼叫 `meta.star_up(cid)`、toast、sfx、清 state）、`_confirm_unlock()`（呼叫 `meta.unlock_card(cid)`、toast、sfx、清 state）、`_cancel_confirm()`（清兩個 state）。
  - `_handle_collection_key()`：§4.9 優先次序（confirm → rules → detail → base）。
  - `_open_chest()`：toast `+%d 碎片`；filter 回 `"all"`；維持 `collection_reveal = meta.open_chest(chest_rng)`。
  - 刪除：`_collection_deck_rect()`、去牌組 click 分支、`deck_return_screen`（如果 v1 未實作就唔使加；如已加，收藏頁入口移除後可清）。
  - `_open_deck()`：收藏頁唔再呼叫；牌組入口由主選單／`deck-presets` 規格決定，唔改呢個文件。
- `README.md`／`docs/game-design.md`：實作後由實作者更新（唔屬設計文件範圍）。
- 截圖：`screenshots/` 新 capture 建議見 §9。

---

## 8. Fallback／降級（取代 v1 §5.7 第 2 項）

1. **確認小窗係硬性規則（解鎖同升星都係），唔可以 fallback 成即時解鎖／升星**。如果時間緊：保留同一 `Rect2(540,228,520,444)`、無動效、無外圍光暈、無 5 星 transition 裝飾；但**必須**有：標題（`確認解鎖`／`確認升星`）、升星屬性差（舊灰／箭頭／新值＋delta 綠 `#7ee787`）或解鎖後 1★ 基礎值、3★／5★ 等級行（`Lv3 → Lv4`／`Lv4 → Lv5`）、原始＋萬能兩行消耗（含剩餘；解鎖 row 2 寫「唔可以用嚟解鎖」）、確認／取消掣、Esc／Enter／Space。
2. **5 粒星太密**：如 13px×pitch 12 真係頂住，改 pitch 11（x+80..124）或 12px 字；飛行 tag 已搬走，空間應該夠（x+80..141 < x+166）。再唔得就 5★ 卡喺卡面寫 `5★` 文字＋4 粒亮星（唔建議）。
3. **飛行 tag 放卡名行太逼**：fallback 改放 icon 右上角 `Rect2(x+42,y+10,26,14)` 或卡面唔畫（詳情／牌組仍有飛行提示）；功能唔受影響。
4. **規則 modal 6 段溢出**：先 body 13→12px、heading 15→14px；再改兩欄（左：開箱／權重／解鎖；右：升星／萬能／效果），欄寬 300、x=490／x=810；最後手段縮短文案但**唔可以刪數字**（成本、倍率、權重、1:1、塔五階表、唔可用萬能解鎖）。
5. **萬能碎片列同左側摘要撞**：先收起 label「萬能碎片」只留 `木 3 銅 1 銀 0 金 0 鑽 0`；再縮每項 token 6→0、或改 `木3 銅1 …`（無空格）；1600 闊正常唔會撞（左 ~360px、右 ~260px）。
6. **動效太貴**：唔做 hover lift／filter fade／reveal slide／pulse／確認窗動效；保留全部靜態狀態色、NEW badge、toast＋sfx（同 v1 fallback 1）。
7. **`◆` glyph 同鑽階色混淆**：可解鎖 chip 改用 `未解鎖` 文字或 `＋`；唔影響 filter 功能。
8. **`_fit_text` 寬度**：卡面 `碎片 123／200` 最長約 88px；卡內左字 x+10 到右字左邊約 x+110 → 100px 空間，OK；但 `差 123` 右字要 `_fit_text(...,50,11)` 保護。詳情 `碎片 123／200 · 可用{階}萬能 12` 要 `_fit_text`；唔好 ellipsis 掉「可用萬能」意思（可拆成兩行）。

---

## 9. 驗收 checklist（v2 增補；v1 §6 未衝突項照用）

> 建議新截圖：`26_collection_new_locked.png`（新檔 12 unlocked＋20 locked）、`27_collection_unlockable_filter.png`、`28_collection_card_states.png`（hover／可解鎖／可升星／5★ 同屏或拼圖）、`29_collection_detail_locked.png`、`30_collection_detail_5star.png`、`31_star_confirm_basic.png`（2★→3★ 純原始）、`32_star_confirm_mixed.png`（混合支付）、`33_star_confirm_5star.png`（4★→5★ 含轉化提示）、`34_collection_reveal_shards.png`（含可解鎖／可升星／轉化）、`35_collection_rules_v2.png`、`36_collection_empty_unlockable.png`、`37_unlock_confirm_after0.png`（解鎖確認，餘數 0）、`38_unlock_confirm_after_rest.png`（解鎖確認，有剩）、`39_detail_lv3_lv5_effects.png`（3★ 詳情 Lv3 效果亮）。Fixture：新檔（starter 12）、混合（有 locked、可解鎖、可升星、5★）、舊 v0.6 profile。

**版面**
- [ ] Header 只有 3 個右側元素；chip `Rect2(1028,16,160,40)`、CTA `Rect2(1196,12,212,48)`、返回 `Rect2(1416,16,116,40)`；**冇「去揀牌組」**；右界 1532；間距 8。
- [ ] Toolbar：7 分類 chips 位置同 v1（112+80k）；`◆ 可解鎖 L` `Rect2(1180,82,168,34)`；`★ 可升星 R` `Rect2(1356,82,176,34)`；三者唔重疊。
- [ ] 資訊行 5 個數字（顯示／已解鎖／可解鎖／可升星／5★）同實際一致；萬能碎片列五階數字同 `meta.get_universal` 一致，右對齊 1532、baseline 136；同左側摘要留 ≥24px。
- [ ] 冇咗 v1 右側操作提示、冇 toolbar 權重字串。
- [ ] Grid：`all` filter 仍然 32 張 8×4（包括 locked）；卡 176×150、gap 8；位置同 v1 公式一致。
- [ ] `unlockable`／`ready` filter 張數同 L／R 一致、順序同 `ALL_CARD_IDS`；分類 chips 全部 off、對應快速 chip on；active 再 click 回 `all`；off+0 disabled no-op；on+0 保留 on 可切返 `all`；兩個快速 chip 互斥。

**卡面**
- [ ] 5 粒星 pitch 12：亮金／暗 `#33415d`；1★ 只有第 1 粒亮；5★ 全亮；locked 全暗；唔撞任何文字。
- [ ] 飛行 tag 喺卡名行右對齊（x+166、baseline y+30），只出現喺飛蝠／石像鬼／古龍；飛行怪名冇被裁切；非飛行卡名仍 16px 最大 86px。
- [ ] Locked 卡：fill `#0f1626`、border／頂條 `#22304a`、icon 有暗層、名 `#a9b6cf`、副資訊 `#8794ad`、進度 `碎片 x／U`＋`差 d`、bar 淡、灰掣 `仲差 d 碎片`；hover 只 border `#3a4f78` 唔抬升；click 掣 → toast＋error，唔開詳情；click 卡身 → locked 詳情。
- [ ] 可解鎖卡：2px 青框、青進度 `碎片 x／U`＋`可解鎖 ↑`、bar 全滿青、青掣 `解鎖（U 碎片）`；hover fill `#1c2942`＋抬 2px。
- [ ] 可升星卡：2px 金框、金進度 `碎片 x／C`＋`可升星 ↑`、金掣 `升星（C 碎片）`；混合支付（原始唔夠＋同階萬能夠）都算可升星。
- [ ] 5★ 卡：5 粒金星、`5★ 滿星`＋`{階}萬能 +1`、bar 全滿綠、綠掣 `已滿星 · 5★`、border 唔加綠；click 掣 → toast＋error。
- [ ] 未夠（unlocked）卡：灰掣 `仲差 d 碎片`；click → toast（含萬能提示）。
- [ ] 邊框優先級：selected > ready > unlockable > new > hover／normal；NEW badge 喺 locked 同 unlocked 都有。
- [ ] Summary panel（n≤4）：tier／ready／unlockable 文案同 §4.3 表一致、唔溢出 560 panel。

**詳情**
- [ ] 標題 5 粒星；4 字名（攻城泰坦／暗影刺客）唔被裁切。
- [ ] Unlocked：5 node 星軌（618／709／800／891／982，y=590，r=11），label baseline 612 `1★ 起始`＋`2★ 10`…；達成／下一／未達成顏色正確；進度行 baseline 630 四種狀態（未夠／可升星純原始／可升星混合／5★）；進度條 `my+496` 同 pct 一致；加成行 baseline 658 `×cur → ×next`，next=3 加 `解鎖局內 Lv4`、next=5 加 `解鎖局內 Lv5`；5★ 顯示 `已達最高倍率 ×1.60（5★）· Lv3／Lv5 效果已解鎖`；**Lv3 效果行 677、Lv5 效果行 695**（5★ 前 Lv5 有 `（5★ 解鎖）` muted）；掣 `Rect2(588,706,424,32)` label 四種（純原始／混合／未夠／5★）；hint baseline 752。
- [ ] 詳情掣／`U` 開升星確認小窗，**唔會即時扣碎片**；未夠／5★ 只出 toast，唔開窗。
- [ ] Locked 詳情：`未解鎖` tag `Rect2(598,210,54,18)`、5 粒暗星、`屬性（解鎖後 1★）` 灰值（hot value `#c7b27a`）、大 bar `my+442`、`原始碎片 x／U` baseline 608、預覽行 628／648、效果行 muted、解鎖掣 `Rect2(588,706,424,32)` 青／灰；撳解鎖 → 開解鎖確認小窗（唔即時）；確認成功 → 同一個 modal 即時變 unlocked 1★；唔用萬能；hint baseline 752。
- [ ] 詳情 hint 文案正確（unlocked 有 `U 升星`；locked 冇 `U` 但有「撳『解鎖』開確認小窗；唔可以用萬能碎片」）。
- [ ] ←／→ 喺 locked／unlocked 卡之間照切換；Esc／Enter／Space／×／背景關（confirm 未開時）；confirm 開住時全部封鎖。

**確認小窗（解鎖＋升星共用外框）**
- [ ] 觸發：卡面金掣、詳情金掣、詳情 `U` → 升星窗；卡面青掣、詳情解鎖掣 → 解鎖窗。panel `Rect2(540,228,520,444)` 置中；scrim `Color(0.015,0.025,0.06,0.72)`；頂 4px accent = `tier_color(card_tier(cid))`；關閉 `Rect2(1012,242,32,32)`；兩窗互斥，最多一個 state 有值。
- [ ] 解鎖窗：標題 `確認解鎖`、副行 `{階}階 · 防禦塔／怪獸 · 解鎖後 1★`、右 5 粒星第 1 粒金其餘暗；section `解鎖後（1★ 基礎值）` 右 `未解鎖 → 已解鎖`；塔 rows 生命／傷害（`{dmg} ／擊`；0→`—`）／射程（`{range} 格`；0→`—`）、怪 rows 生命／護甲／移速（`{speed} 格／s`）；消耗 row 1 原始 `−{U}　剩 {after}`、row 2 菱形 `唔可以用嚟解鎖`；說明 562 三種餘數文案；optional Lv3 效果行 584；確認掣青 `確認解鎖（Enter）`。
- [ ] 升星窗：名、階／類型、`升星 x★ → y★`、5 粒星（目前金、下一粒綠外框 `#7ee787`）；`屬性變化（Lv1 基礎值）`；屬性 rows 舊值灰、`→`、新值＋delta 綠 `#7ee787`；2★→3★ 有 `局內最高等級 Lv3 → Lv4（只加數值）`；4★→5★ 有 `局內最高等級 Lv4 → Lv5（新效果）`＋hint 586（含 `5★ 新效果：{text5}`）；1★→2★、3★→4★ 冇等級行；例：箭塔 2★→3★ 生命 `184 → 208（+24）`、傷害 `12.65 → 14.30（+1.65）`；盾衛 2★→3★ 護盾 `40 → 46（+6）`。
- [ ] 升星消耗：`今次消耗`＋`成本 C 碎片`；原始 row `−x（剩 a）`；萬能 row `−y（剩 b）`（`y==0` 顯示 `−0（唔使）` 灰）；summary `總共 C 碎片：原始 x ＋ {階}萬能 y`；混合時明顯見到 `y>0`；4★→5★ 有 5★ 新效果／轉化提示。
- [ ] 掣：取消 `Rect2(564,606,228,44)` 灰；升星確認 `Rect2(808,606,228,44)` 金；解鎖確認同位置青（`#17607f`／`#7dd3fc`／`#eaf9ff`）；hover／pressed 有反應。
- [ ] 鍵盤／滑鼠：Enter／Space／KP Enter 確認；Esc 取消；點 scrim 取消；點 panel 內唔取消；`←／→／A／D／U／L／R` 封鎖；連撳確認唔會升／解鎖兩次；Space 唔會開箱；M 仍可靜音。
- [ ] 升星確認成功：扣原始先、差額扣同階萬能；`stars+1`；toast（3★ 提 Lv4；5★ 提 Lv5＋剩餘轉化；其他 `{名} 升到 {stars}★！`）；sfx `star_up`；詳情（若開住）即時更新為新星級同新掣；grid 同步；如果 filter=ready 而該卡不再可升 → 卡消失／空狀態；L／R／M／U 即時更新。
- [ ] 取消：唔扣任何嘢、唔存檔、返原 context（grid 或詳情）；解鎖窗確認失敗（碎片唔夠）→ 關窗＋toast，唔扣。
- [ ] 5★ 當刻剩餘原始碎片 >0：確認後 `shards = 0` 且對應 universal 增加（同小窗提示數目一致）；跨階萬能唔會扣。

**解鎖／開箱／rules**
- [ ] 解鎖：青掣／詳情掣開**解鎖確認窗**（唔即時扣）；確認後 shards 扣 U、餘數保留、stars 1、universal 不變、toast「解鎖 {名}！1★」、sfx `star_up`；card 即轉 unlocked 版；L 減 1；`unlockable` filter 下卡消失／空狀態；餘數 >= C2 時說明行提示已夠升 2★。
- [ ] 開箱：title `最新開箱 ×3 · 碎片 +3`；tile 狀態行五種（未夠／可以解鎖／可升星／已解鎖未夠／轉化）文案、顏色正確；`universal` tile 綠字；tile icon 星級 1–5；同一箱重複卡兩個 tile 數值遞增；toast `+3 碎片`；filter 回 `all`；NEW 只保留最新一批。
- [ ] 規則 modal：panel `Rect2(460,100,680,700)`；標題／關閉／閂埋位置；6 段內容同 ui-spec v2 §6 一致（開箱、權重＋塔五階表、解鎖含確認、升星成本表＋混合支付、萬能 1:1 同階兼塔按自己階、倍率表＋Lv3–5 對應＋Lv3／Lv5 特殊效果＋Lv5 升級費 ×4.2／×3.9）；唔溢出；Esc／×／閂埋／點背景關；開住時 Space 唔開箱。
- [ ] 空狀態：`ready` 0 張文案；`unlockable` 0 張文案（未全解鎖／全解鎖兩版）；主掣回 `all`；dock 照常。
- [ ] 牌組：收藏頁冇入口；header 返回照返主選單；main menu 去牌組照舊。
- [ ] 舊 v0.6 profile 入收藏：32 張全部 unlocked（冇 locked）、舊 3★ 顯示 3 粒金星＋`碎片 x／30`／`碎片 x／40`、copies 變 shards、R／L／M 合理。
- [ ] 新檔：12 unlocked＋20 locked；8×4 滿 32 張；默認 deck 6＋6 全部 unlocked。

**視覺／回歸**
- [ ] 三色語意：金只做可升星／標題／星；青只做 NEW／可解鎖／飛行；綠只做滿星／成功／確認窗新值；冇用金表示已滿、冇用綠表示可升星、冇用青做大面積純色填。
- [ ] 對比：`#eaf9ff` on `#17607f`、`#7dd3fc` on `#131b2e`、`#e8edf7` on `#3a4358`、`#7ee787` on `#131b2e` ≥ 4.5:1；`#8794ad` 唔做 11px 以下主要資訊。
- [ ] 無新 bitmap／dependency；直角；1600×900 唔溢出（特別檢查 dock y=884、規則 modal 底 800、confirm 底 672）。
- [ ] 回歸：v1 全部操作（hover、開箱、清除、←／→、filter、返回、規則）仍正常；`meta` 數值只由 `unlock_card`／`star_up`／`open_chest` 改，UI 唔直接改。
- [ ] 動效時間同 v1 §5.3.3；confirm 冇 loop 動效。

---

## 10. 未解問題／風險（v1 §7 更新）

**已解決（v1）**
- 問題 1（「未擁有」模型）：由碎片解鎖正式取代；locked 狀態已定義（§4.3／§4.5）；v1「未擁有（預留）」併入 locked。
- 問題 2（開箱後 filter 返 `all`）：Raymond 已接受，維持。
- 問題 3（去牌組 return context）：入口已刪除，唔再需要；牌組入口／preset 見 `deck-presets` 文件。
- 問題 9（全滿星後 copies 顯示）：5★ 後唔再累積原始碎片，改為 1:1 轉萬能（碎片 pack §5.2.4）；5★ 卡面顯示 `{階}萬能 +1` 提示；「5★ 後 copies 睇唔到」問題消失。

**仍有效（v1）**
- 問題 4（金階 tier color 同可升星金同色）：照 v1，靠形狀／面積分；截圖評審再決定。
- 問題 5（快速 chip toggle 行為）：而家有兩個快速 chip，互斥邏輯同 active 再 click 回 `all` 要逐個測（v1 原則照用）。
- 問題 6（NEW badge 生命週期）：同 v1。
- 問題 7（文字量度）：v2 字串多咗（`碎片 13／20`、`已滿星 5★ · 轉化為木萬能碎片 +1（而家 4）`、`升星加成：傷害與生命 ×1.15 → ×1.30（3★） · 3★ 解鎖局內 Lv4`），實作時逐個 `_fit_text`／`_wrap_text` 驗。
- 問題 8（動效成本）：同 v1。
- 問題 11（規則 modal 措辭）：v2 用 ui-spec v2 §6 文案；可按現有 toast 語氣微調，但數字／權重／成本／倍率／1:1／塔五階表／唔可用萬能解鎖唔可以改。
- 問題 12（截圖檔名）：v2 建議 `26`–`36`，跟現有工具命名即可。
- 問題 13（牌組返回路徑）：作廢（冇入口）。

**v2 新增（Raymond 2026-12-23 已決）**
| # | 問題 | 決定 |
|---|---|---|
| V1 | 資訊行 5 個數字＋萬能碎片列擁擠 | 照 spec；fallback 收起 label（§8.5） |
| V2 | 飛行 tag 搬卡名行夠唔夠位 | 照 spec；fallback 放 icon 右上角（§8.3） |
| V3 | Locked 詳情顯示 1★ 基礎屬性？ | **顯示（灰色）** |
| V4 | `◆` icon 同鑽階色近 | 照 `◆` 青色；fallback 換文字（§8.7） |
| V5 | 解鎖 SFX | `star_up`（同升星一致） |
| V6 | 星軌 label 10px | 照 10px；夠位可 11px |
| V7 | 規則 modal 6 段一欄高度 | 一頁過 680×700；實作量 `_wrap_text`，唔夠先縮段距／兩欄 |
| V8 | 新檔預設 filter | 照 `all`；locked 卡有青 `◆ 可解鎖` chip 引導 |
| V9 | `ready` filter 包唔包萬能補足 | **包**（用 `can_star_up`） |
| V10 | 塔用邊階萬能 | **塔都要分五階**（木箭塔…鑽增幅塔）；塔用自己階萬能，`{階}萬能 +1` |
| V11 | 規則 modal 尺寸 | **680×700 一頁過** |
| V12 | 解鎖要唔要確認窗 | **要**（Q3）；解鎖掣開解鎖確認窗，唔即時扣 |
| V13 | 5★ 局內等級／Lv3、Lv5 效果 | **加 Lv5**；Lv3 同 Lv5 有特殊效果，Lv4 只加數值（Q5；見 `effects-lv3-lv5.md`） |

**風險**
- **Input 路由**（最大）：`star_confirm_card_id` 同 `unlock_confirm_card_id` 要喺 click、key、draw 三處都最優先（互斥）；否則 Space 會開箱／Esc 會閂詳情／U 會再開窗。緩解：§4.9 次序＋checklist 逐 key 測。
- **`MAX_STARS` ripple**：詳情標題、卡面星、`stars_text()`、`max_level_for_star` 全部要分清「5★ 上限」、「3★ Lv4」、「5★ Lv5」；緩解：`LEVEL4_STAR := 3`、`LEVEL5_STAR := 5`。
- **規則 modal 溢出**：6 段＋成本表係本頁最多字；緩解：`_wrap_text` 量高＋兩欄 fallback。
- **新檔 locked 視覺過暗／過灰**：8×4 入面 20 張暗卡可能令收藏頁第一次睇落「死氣沉沉」；緩解：locked 卡保留 tier 頂條色？→ 我哋 spec 用 `#22304a` 頂條；如截圖覺得太灰，可保留 tier 色頂條 alpha 0.5（列 fallback，設計評審決定）。
- **節奏／平衡**：collection 頁只反映碎片 pack 嘅數值；鑽階 5★ 好長（碎片 pack §7 Q4）、萬能通脹（Q8）風險由碎片 pack 管。

---

## 11. 建議下一步

1. Raymond 已確認碎片 pack §7 嘅 Q1／Q2／Q3／Q4／Q5／Q8／Q9／Q10 同本文件 V3／V9／V11（2026-12-23）；其餘 Q6／Q7／Q11–Q20 見 `api-and-open.md`。
2. 實作次序（同碎片 pack §8 一致）：
   - (a) `GameData`／`Meta` 數值＋schema v3＋migration（先唔掂 UI）；
   - (b) 收藏頁 v2 版面：Header（去牌組）、Toolbar（兩 chip＋萬能列）、卡面五狀態、summary、dock／reveal、規則 modal；
   - (c) 詳情 unlocked／locked、星軌、星級、進度、Lv3／Lv5 效果行；
   - (d) 解鎖 flow（開解鎖確認窗）＋升星確認窗＋input 路由（最優先）；確認窗同 input 路由一齊做；
   - (e) 空狀態、動效、跨畫面（牌組／局內／README）；
   - (f) 截圖（§9 清單）＋ design review。
3. Design review 時，用 `screenshots/` 對本文件 §9 同碎片 pack §6 逐項 pass／fail；特別截新檔（20 locked）、混合支付 confirm、5★ 詳情、reveal 轉化、規則 modal 5 張。

---

### 附錄：v2 相關 URL

- 碎片／萬能 pattern 參考見 `docs/design/shards-progression/design-pack.md` §2 同附錄。
- v1 收藏 UI 參考 URL 見 `docs/design/collection-redesign/design-pack.md` 附錄（不變）。
- 本文件冇新增外部來源。
