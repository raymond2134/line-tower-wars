# Meta UI 設計重整 — Design Pack（局外介面 · Soft-Clay Toy 統一）

- 版本：v1.1（2026-12-31；v1 加橙色文字 ink、收藏主題化妝品、卡狀態對齊 mockup）
- 範圍：主選單、牌組、收藏（含詳情／確認／規則／碎片工坊）、聯賽、任務、商店、天賦、玩法說明、各確認小窗、全局 toast
- 不在範圍：局內 HUD／戰場（已係 B-01，只沿用其 primitive）、規則數值、存檔格式、`GameMeta` API、`GameData` 平衡
- 相關：`brief.md`、`docs/design/ingame-art-styles/agent-b/design-pack.md`（下稱「B-01 規格」）、`docs/design/collection-redesign/`、`docs/design/talent/`、`docs/design/economy-ranked/`
- Mockup：`mockups/01_main_menu.html`、`mockups/02_collection.html`（1600×900，自包含；顏色／位置以 mockup 為視覺參考，以本文件文字規格為準）

---

## 1. 摘要

**推薦方向：A「黏土玩具桌」— 全面 B-01 化 + 左側導覽 hub。**

局外由深藍扁平改成同局內一致嘅暖奶油＋可可線稿黏土風；主選單由 7 粒同尺寸按鈕堆疊，改成「左導覽 rail + 中間大 CTA + 右側玩具桌插圖／摘要」；帳號狀態集中到頂欄一條「訓練員證」。

**最重要 3 點**

1. 一個 `M_*` 色盤 + 一套 `_clay_*` primitive（panel / button / chip / tab / card / modal / badge / progress / toast / icon），全部 meta 畫面共用；`_b01_*` 同局內 code 唔改，只加 wrapper。
2. 主選單只有**一個主 CTA**（開始對戰）；二級入口放左側 rail 同頂欄；紅點只留 3 類真正可做嘅事（可領任務、有寶箱、天賦可用點），冇就唔顯示。
3. 保留所有現有 rect helper 名、鍵位同邏輯；只換皮同重排主選單 rect。`test_ui` 大部分可原封不動通過；新行為（D 直接開牌組、任務 Tab 切換、badge helper）先加測試。

---

## 2. 問題理解（現狀證據）

| 觀察 | 證據 |
|---|---|
| 局內已係 B-01（奶油底、白面板、cocoa 2.4px 框、黏土按鈕） | `04_battle_showcase.png`、B-01 規格、`scripts/main.gd` `_b01_panel` / `_b01_button`（約 367–484 行） |
| 局外仍係深藍扁平 | `01_menu.png`、`02_deck.png`、`13_collection.png`、`29_league.png`、`30_shop.png`、`35_talents_lv1.png`；`GameData.COL_PANEL` / `COL_BORDER` 等深色常量 |
| 主選單 7 粒同尺寸按鈕平鋪、主次不明 | 舊 rect：play（640,400,320,62）、collection（640,474,320,52）、help（640,538）、mute（640,602）、league（640,666）、shop（640,730）、missions（640,794） |
| 帳號狀態散落 | 天賦入口左上（68,16,380,52）、稱號 pill（68,118）、銀幣（1308,16）、寶石（1424,16）；聯賽段位只喺聯賽頁 |
| 元件唔統一 | 主選單／牌組用 `_button`、`_panel`；局內用 `_b01_*`；forfeit confirm 已用 `_b01_panel`，其他 confirm 仍係深色 4px 頂條 |
| 已有可用基礎 | `_b01_pts` / `_b01_fill` / `_b01_stroke` / `_b01_panel` / `_b01_button` / `_b01_sparkle` / `_b01_grad_*`；`battle_view.draw_icon()` 可直接畫卡面 icon |
| 測試靠 rect helper 名 | `tests/test_ui.gd` 呼叫 `_menu_*_rect()`、`_collection_*_rect()`、`_talent_*_rect()` 等；改名即爆 |

---

## 3. 參考研究

> 方法：4 次 WebSearch，讀搜尋結果摘要同少量 GitHub 文件；未能逐頁全文核實嘅標「摘要級」。全部只作 **風格／pattern 參考**，成品必須原創（唔抄素材、角色、名字、layout）。

| # | 來源 URL | 借鑒 | 唔好照抄 | 備註 |
|---|---|---|---|---|
| R1 | https://theplusaddons.com/blog/claymorphism/ | clay 半徑約短邊 1/4–1/3、光源左上、pressed 變凹面、hover 微升、tinted shadow、文字對比 ≥4.5:1 | 佢示範嘅 CSS 三層 blur shadow、紫色漸變、Baloo/Nunito 字；我哋 vector-only 冇 blur，用硬 offset shadow（B-01 做法） | 摘要級 |
| R2 | https://github.com/iifzx/design-garden/blob/main/knowledge/styles/claymorphism.md | 圓角唔好低過約 16px；陰影用底色 hue 衍生；focus 必須可見；dark mode 減少內高光（我哋唔用 dark） | 天空藍／薰衣草色盤 | 摘要級 |
| R3 | https://github.com/genspark-ai/clawverse/blob/ad28ea250911ca39efd38a84bc263b6c954bf87e/DESIGN_INTELLIGENCE.md | cozy hub 原則：progressive disclosure、一次一個主 CTA、用玩家熟悉嘅 pattern、上下文選單 5–7 項、3 秒讀懂 | Animal Crossing 圖像、角色、手機 bottom tab layout | 轉述 AC 設計原則 |
| R4 | https://www.positioniseverything.net/lord-of-the-rings-fans-the-cozy-game-youve-waited-for/ | hub 要 10 秒讀懂 2–3 個 loop；任務進度常駐可見；升級後有可見改變 | 具體版面 | 低權威來源，只作靈感 |
| R5 | https://raw.githubusercontent.com/godotengine/godot-docs/5c7154a30f20f2b5b94a0222df0f24a579bb329a/getting_started/step_by_step/ui_main_menu.rst | 先用紙／greyscale 排資訊層級；標題畫面要明確焦點 | 直接照搬 Control node 流程（我哋係單一 `_draw()`） | 官方文件 |
| R6 | https://raw.githubusercontent.com/j-jmnz/middle-earth-player/refs/heads/main/docs/design-system.md | 篩選狀態顯示喺 grid 上方；空狀態分「冇貨」同「被 filter 遮住」；active filter 要明顯；sort 穩定 | 佢嘅 sidebar 版面同尺寸 | 摘要級 |
| R7 | https://github.com/imakefun/GameHub/pull/78 、 https://github.com/Jlore-Studios/JackiOh/issues/3734 | 卡 grid：filter/sort 提升到 tab 層、角落 badge 表星級／狀態、每 set 完成進度 | Marvel Snap／Hearthstone 實際 layout、卡框、美術 | issue 標題／摘要級 |
| R8 | https://phaser.io/tutorials/game-mechanics/collection-log | 未發現用剪影；side inspector；選中／已發現／剪影三種邊框；FOUND 8/12 計數 | Phaser 技術實作 | 官方教學 |
| R9 | https://developer.huawei.com/consumer/en/doc/doccenter-ux-design/badge-0000001929816016 、 https://developer.apple.com/design/human-interface-guidelines/notifications | dot = 次要、數字 = 主要；cap 99+；cluster 到單一入口；badge 唔係唯一渠道 | 手機通知中心做法 | 官方 guideline 摘要 |
| R10 | https://webflow-new.povio.com/blog/product-design-badges 、 https://www.gameres.com/forum/t/850311 | 「全部都有 badge 就等於冇 badge」；用完即消失；子節點紅點要傳到父層；唔好留「可升級但唔夠錢」嘅永久紅點 | 具體遊戲 UI | 設計文章／社群文章 |
| R11 | https://github.com/HarnessMD/munder-difflin/blob/main/DESIGN.md | 每畫面主色 ≤8；用動效表達資訊層級 | 品牌色盤 | 摘要級 |

---

## 4. 方向比較

### A. 黏土玩具桌（推薦）

全 B-01 色盤同 primitive。主選單 = 左 rail（收藏／聯賽／任務／商店／說明／音效）+ 中央英雄區（大 CTA + 出戰牌組 shortcut + 今日任務 strip）+ 右側玩具桌 vector 插圖 + 收藏進度卡；頂欄集中稱號／天賦／銀幣／寶石／聯賽段位。

- 概念：將局內「柔光黏土玩具」延伸到所有局外畫面；主頁似一張擺好玩具嘅桌。
- 優點：同局內無縫；成本最低（重用 `_b01_*`、`draw_icon`）；資訊層級清楚；所有舊 rect helper 同鍵位可保留（除主選單）。
- 成本：中（主要係 Phase 1 主選單＋primitive）。
- 風險：玩具桌插圖要夠原創同唔搶 CTA；要控制紅色 badge 數量。
- 原創性：高（幾何 vector 黏土玩具，唔依賴任何商業素材）。
- 契合度：最高（同一 `_draw()`、同一 palette、同一字體）。

### B. 桌遊盒／玩具收納櫃主頁

主頁隱喻成一個打開嘅桌遊盒：各模式係盒入面嘅托盤／卡格，主 CTA 係盒蓋上嘅「開始」。其他畫面仍用 B-01。

- 概念：桌遊盒／收納格視覺隱喻；每個入口係一件有自己格仔嘅玩具。
- 優點：主題記憶點強；展示收藏感。
- 成本：高（要全新插圖系統；格仔／盒子用大量 vector 路徑；每個狀態都要重新畫）。
- 風險：資訊密度高、細尺寸文字易撞；主 CTA 容易被裝飾淹沒；同局內「棋盤」語言競爭。
- 原創性：高。
- 契合度：中（仍用 B-01 色盤，但 layout 同元件要為隱喻特製）。

### C. 夜間玩具店（保留深色但高質感）

深可可／夜色底，加暖燈、窗光、霓虹邊；meta 用深色，局內用亮色。

- 概念：夜晚打烊後嘅玩具店，暖燈下嘅黏土玩具。
- 優點：同局內對比大，夜晚玩舒服。
- 成本：中高（另一套 dark palette、對比調整、shadow／glow 全部重做）。
- 風險：同局內 B-01 割裂；`_draw()` 冇 blur，glow 要靠多層 alpha，成本高；紅點／按鈕對比更難控制；同 B-01 規格方向相反。
- 原創性：中（深色 glow UI 常見）。
- 契合度：低至中。

| 準則 | A 黏土玩具桌 | B 桌遊盒 | C 夜間玩具店 |
|---|---|---|---|
| 同局內連續性 | 高 | 中 | 低 |
| 實作成本 | 中 | 高 | 中高 |
| 風險 | 低至中 | 中高 | 高 |
| 資訊清晰度 | 高 | 中 | 中 |
| 原創性 | 高 | 高 | 中 |
| 保留現有 rect／測試 | 高 | 低 | 中 |

### 推薦

揀 **A**：直接解決 brief 嘅核心問題（局內外割裂、主次不明、狀態散落），同時改動最少、最容易分 phase 截圖驗收。

**幾時揀 B**：如果之後有專門美術時間、想主選單本身成為宣傳圖／商店截圖亮點，可以喺 A 嘅 hero 區局部加「玩具收納格」裝飾（唔改導覽結構）。
**幾時揀 C**：如果未來加入「夜間模式」設定並且願意維護兩套 palette；今次唔建議。

---

## 5. 規格

### 5.1 色盤（meta 專用，全部衍生自 B-01）

新增 `main.gd` 常量前綴 `M_`（唔改 `GameData.COL_*`、唔改 `B01_*`）。

| 名 | Hex | 用途 | 對比備註 |
|---|---|---|---|
| `M_BG_TOP` / `M_BG_BOTTOM` | `#fff7ea` → `#ffeede` | 全 meta 畫面背景垂直漸變 | - |
| `M_BG_DOT` | `#f3d9bd`（alpha 0.55） | 背景低頻圓點，間距 48，半徑 3 | 裝飾 |
| `M_CARD` | `#fffaf0` | panel／卡片／modal 主面（= B01_CARD） | ink 對比約 9.8:1 |
| `M_CREAM` | `#fff3da` | 次面板、rail、dock、preset、tab 底（= B01_CREAM） | ink 約 9.4:1 |
| `M_SOFT` | `#ffe9c9` | secondary hover、選中底（= B01_BTN） | ink 約 8.7:1 |
| `M_SINK` | `#f3e7d6` | 凹陷區、已領取／已售罄、locked card 底 | ink2 約 5.2:1 |
| `M_TRACK` | `#e6cdaa` | 進度條底（= B01_TRACK） | - |
| `M_BORDER` | `#4a3a52` | 主框（= B01_INK），panel 2.4px、modal 3.0px | - |
| `M_BORDER_SOFT` | `#d7c1a2` | 卡片預設框 1.6px、分隔線 | - |
| `M_BORDER_MUTED` | `#c9bba9` | disabled 框、dashed 框 | - |
| `M_INK` | `#4a3a52` | 主文字／標題 | 白面 9.8:1、cream 9.4:1、peach 約 8.2:1、orange 5.1:1、gold 4.8:1 |
| `M_INK2` | `#6a5670` | 次文字、說明 | 白面 6.4:1、cream 6.0:1 |
| `M_MUTED` | `#6f5a6b` | 12–14px 輔助字／disabled 字 | 白面約 5.9:1、cream 約 5.5:1、`M_SINK` 約 5.1:1、`M_DISABLED_BG` 約 5.1:1；**唔好放喺 peach／orange 上**（<4.5） |
| `M_SHADOW` | `#b98d68`（alpha 0.38） | 硬 offset shadow，向下 3–4px | 同 B-01 |
| `M_ORANGE` | `#ff9f43` | 主 CTA fill、重點圖示、底條 | **唔做淺底文字**（對 cream 約 2.0:1）；配 ink 字 5.1:1 |
| `M_ORANGE_HOVER` / `M_ORANGE_PRESS` | `#ffb15f` / `#ef8a2a` | 主 CTA hover／pressed | - |
| `M_ORANGE_INK` | `#8a4a12` | 淺底（card／cream）上嘅橙色語義文字：kicker、rail 小貼士標題、可領狀態、天賦可用點、規則小標、warning toast 文字 | 對 cream 約 6.2:1、對白面約 6.5:1 |
| `M_PEACH` | `#ffe1bd` | selected 底（tab、chip、rail 選中） | 配 ink |
| `M_GOLD` | `#f0a020` | 領取／購買／升星／解鎖 CTA、星、進度 fill | 配 ink 4.8:1 |
| `M_GOLD_HOVER` / `M_GOLD_PRESS` | `#ffb43c` / `#d98a2b` | - | - |
| `M_GOLD_SOFT` | `#ffe9c9` | 可領取卡底、已選核心 | 配 ink |
| `M_GOLD_DEEP` | `#8a5a00` | 淺金底上嘅細字（如需） | 對比 >4.5 |
| `M_GOOD` | `#2f9e6a` | 成功 icon、已裝備標記 | 只做 icon／大字 |
| `M_MINT` | `#c8f0d6` | 成功 chip 底、active preset 底 | 配 `M_GREEN_INK` |
| `M_GREEN_BTN` | `#7ee787` | 正向次要 CTA（少用） | 配 `M_GREEN_INK` |
| `M_GREEN_INK` | `#14502b` | mint／green 底上文字 | 對 `#7ee787` 約 6.2:1 |
| `M_RED` | `#b23a4a` | danger CTA（棄權、清除、覆寫） | 配 `#fffaf0` 5.6:1 |
| `M_RED_HOVER` / `M_RED_PRESS` | `#c94a5a` / `#9a2f3d` | - | - |
| `M_BADGE` | `#c9344a` | 紅點／數字 badge 底 | 配白字 4.9:1 |
| `M_ROSE` | `#ff8a94` | 危險圖示、hover 移除 row 底（淡） | 唔做文字 |
| `M_SKY` | `#c9e9fa` | 資訊 chip、藍 faction 淺底 | - |
| `M_SKY_LINE` | `#3fa9e0` | 可解鎖卡框、sky chip 邊 | 只做框／icon，唔做字 |
| `M_SKY_INK` | `#1f6fa8` | 淺底（card／cream）上嘅藍色細字：牌組卡「可對空」tag、怪卡「飛行」label、玩法說明規則字 | 對 card 約 5.1:1、cream 約 4.9:1；tag 邊框仍用 `M_SKY_LINE` |
| `M_GEM` | `#8be9fd` | 寶石圖示 fill（配 ink 框） | 唔做淺底文字 |
| `M_SILVER` | `#c7d2e0` | 銀幣圖示 fill（配 ink 框） | 唔做淺底文字 |
| `M_SCRIM` | `#3a2a33` alpha 0.62 | modal／overlay 遮罩 | - |
| Tier 色 | 木 `#a3b18a`、銅 `#c98b5a`、銀 `#c7d2e0`、金 `#ffd166`、鑽 `#8be9fd` | 只做點／邊／icon 底色，唔做細字色 | - |
| Faction 色 | 紅 `#ff6b78`（`#ffd6da`／`#b23a4a`）、藍 `#3fa9e0`（`#c9e9fa`／`#1f6a9c`）、綠 `#3fbf7f`（`#c8f0d6`／`#237a52`）、橙 `#ff9f43`（`#ffe1bd`／`#b0651f`） | 卡面 faction 底、列點 | 沿用 B-01 |

**舊色 → 新色映射（畫嘅時候用，唔改邏輯值）**

新增 `_meta_pal(c: Color) -> Color`：將 `GameData.COL_GOLD`→`M_GOLD`、`COL_GOOD`→`M_GOOD`、`COL_WARN`→`M_ORANGE_INK`（文字用）、`COL_BAD`→`M_RED`、`COL_UNLOCK`→`#1f6a9c`（深藍字）／圖示用 `M_SKY`、`COL_MUTED`→`M_MUTED`、`COL_TEXT`→`M_INK`、`COL_PANEL`→`M_CARD`、`COL_PANEL_LIGHT`→`M_CREAM`、`COL_BORDER`→`M_BORDER_SOFT`、`COL_PANEL_HI`→`M_SOFT`；其餘回傳原值。咁 `test_ui` 檢查 `toast_color == GameData.COL_WARN`、`_talent_menu_label_color() == GameData.COL_GOLD` 全部唔使改，只係 draw 時轉色。**只准 meta 畫面用 `_meta_pal`；局內 code 唔掂。**

**對比規則**

- 所有 ≤14px 文字只可用 `M_INK`、`M_INK2`、`M_MUTED`（唔可以放 peach／orange／gold 上）；淺色填底上嘅橙色語義文字一律用 `M_ORANGE_INK`，唔用 `M_ORANGE` 做字；淺底藍字用 `M_SKY_INK`，唔用 `M_SKY_LINE`。淺色填底上嘅字一律 `M_INK` 或指定深色 ink。`M_MUTED`（`#6f5a6b`）同 `M_SKY_INK`（`#1f6fa8`）係 review 後調深，確保對 `M_SINK`／`M_DISABLED_BG`／`M_CARD` 都 ≥4.5:1。
- 唔用顏色做唯一信號：可升星 = 金框 + 「可升星」角標；已裝備 = 勾 + 文字；可領取 = 金框 + 「可領取」；鎖 = 鎖 icon + 灰底；badge 數字本身係文字。
- disabled 唔用 opacity 淡到睇唔清：用 `#efe6da` 底、`#c9bba9` 框、`M_MUTED` 字，維持 ≥4.5:1。

### 5.2 共用 primitive（`_clay_*` 加喺 `_b01_*` 後面；`_b01_*` 唔改）

| Helper 建議 | 簽名（GDScript 風格） | 說明 |
|---|---|---|
| `_meta_pal` | `_meta_pal(c: Color) -> Color` | 舊色 → 新色映射（文字型 warning 去 `M_ORANGE_INK`） |
| `_clay_panel` | `_clay_panel(r: Rect2, rad := 18.0, fill := M_CARD, border := M_BORDER, border_w := 2.4, shadow := true)` | 包 `_b01_panel`；shadow = 向下 3px `M_SHADOW` 0.38；`rad` 16–26 |
| `_clay_modal` | `_clay_modal(r: Rect2, accent := M_ORANGE, with_scrim := true)` | 先畫 `M_SCRIM` 全屏，再畫 panel（rad 24、border_w 3.0、shadow 4px）＋頂部 accent tab：`(r.x+18, r.y-3, r.w-36, 8)` rad 4；accent 只做填色條，顏色按語義 |
| `_clay_close_btn` | `_clay_close_btn(r: Rect2, hovered := false)` | 32×32，ghost 圓角 12，畫 × |
| `_clay_button` | `_clay_button(r: Rect2, label: String, kind := "secondary", enabled := true, size := 16, icon := "", key_hint := "")` | kind：`primary` / `gold` / `secondary` / `ghost` / `danger`；hover 用全域 `hover_pos` |
| `_clay_tab` | `_clay_tab(r: Rect2, label: String, active: bool, hovered := false)` | 任務分頁 |
| `_clay_chip` | `_clay_chip(r: Rect2, label: String, selected := false, icon := "", badge := "", enabled := true, hovered := false)` | 篩選、快捷篩選、頂欄貨幣 chip |
| `_clay_card` | `_clay_card(r: Rect2, state := "normal", hovered := false, border_col := M_BORDER_SOFT)` | state：`normal` / `hover` / `selected` / `ready` / `locked` / `disabled`；只畫底，內容 caller 畫 |
| `_clay_badge` | `_clay_badge(anchor: Vector2, text := "", dot := false)` | anchor = 右上角；數字 pill h 20 最小 w 20 圓角 10；>99 顯示 `99+`；**同位置多個 badge 合併成一個**；`dot` 6px 圓點（用於非數字提醒，本設計基本只用數字） |
| `_clay_progress` | `_clay_progress(r: Rect2, ratio: float, col := M_GOLD, label := "")` | rad = h/2；底 `M_TRACK`；fill 左到右；ratio clamp 0–1 |
| `_clay_keycap` | `_clay_keycap(r: Rect2, label: String)` | 24×24（或寬版 40×24）rad 8，`M_CARD` 底、`M_BORDER_SOFT` 1.2 框、底部 2px `M_TRACK` lip、字 11–12 bold `M_INK2` |
| `_clay_toast` | `_clay_toast(text: String, col: Color, y := 20.0)` | 置中 pill，見 5.4 |
| `_clay_icon` | `_clay_icon(kind: String, center: Vector2, s: float, col := M_INK)` | vector icon，見下 |
| `_meta_bg` | `_meta_bg(theme := "")` | 背景漸變 + 圓點（見 5.4；theme 只影響收藏頁化妝品） |
| `_meta_top_bar` / `_meta_bottom_bar` | `_meta_top_bar(height := 88.0)`；`_meta_bottom_bar()` | 只主選單用；其他畫面用 72px header helper `_meta_header(title)` |
| `_meta_header` | `_meta_header(title: String, sub := "", theme := "")` | 二級畫面 72px header；見 5.4 |
| `_meta_anim` | `_meta_anim_t: float`、`_start_overlay_anim()`、`_overlay_fade() -> float` | 見 5.7 |

**Button 狀態表**

| kind | normal | hover | pressed | disabled | 用喺 |
|---|---|---|---|---|---|
| primary | fill `#ff9f43`、框 `M_BORDER` 2.4、字 `M_INK` bold、shadow 3 | `#ffb15f`、rect y-1、shadow 4 | `#ef8a2a`、y+2、shadow 0、內頂 2px 暗線 | `#efe6da`／`#c9bba9`／`M_MUTED` | 開始對戰、覆寫 preset、裝備 |
| gold | fill `#f0a020`、框 `M_BORDER`、字 `M_INK` bold | `#ffb43c`、y-1 | `#d98a2b`、y+2 | 同上 | 領取、購買、解鎖確認、升星確認、寶石確認 OK、賽季繼續 |
| secondary | fill `M_CREAM`、框 `M_BORDER` 2.4、字 `M_INK` | `M_SOFT`、y-1 | `#f6dab4`、y+2 | 同上 | 返回、取消、次要 CTA、重置、清除篩選 |
| ghost | fill transparent、框 `M_BORDER_SOFT` 1.6、字 `M_INK2` | fill `M_CREAM`、框 `#b7a088`、字 `M_INK` | fill `M_SOFT` | 無框、`M_MUTED` | 關閉 ×、小工具、rail 音效、清除全部 |
| danger | fill `#b23a4a`、框 `#7e2434` 2.4、字 `#fffaf0` bold | `#c94a5a`、y-1 | `#9a2f3d`、y+2 | 同 disabled | 棄權、清除 preset、覆寫 preset |

尺寸級別：sm h 32–36、字 13–14；md h 44、字 16；lg h 48–52、字 18–20 bold；xl h 88、字 28 bold、rad 44。除 xl 外 rad = h/2（pill）。按下位移最多 2px；hover 位移最多 1px（主 CTA 可以 -2px）。hover／pressed／selected 全部即時（0ms），唔用 tween。

**Chip 狀態**

- normal：fill `M_CREAM`、框 `M_BORDER_SOFT` 1.6、字 13–14 `M_INK2`、rad 17（h 34）。
- hover：fill `M_CARD`、框 `#b7a088`、字 `M_INK`、y-1。
- selected：fill `M_PEACH`、框 `M_BORDER` 2.0、字 `M_INK` bold；可選左邊 6px 橙點（唔必須）。
- 金語義（可升星／可領取）：fill `M_GOLD_SOFT`、框 `M_GOLD_PRESS` 2.0、字 `M_INK` bold。
- 資訊語義（可解鎖）：fill `#eaf5fc`、框 `M_SKY_LINE` 2.0、字 `M_INK` bold。
- disabled：fill `#efe6da`、框 `M_BORDER_MUTED` 1.6、字 `M_MUTED`。
- chip 內 badge：右上角 `_clay_badge`；有數字就唔加 dot。

**Tab 狀態（任務）**

- active：fill `M_PEACH`、框 `M_BORDER` 2.4、字 16 bold `M_INK`、底部 `(x+12, y+h-3, w-24, 3)` `M_ORANGE` rad 2。
- inactive：fill `M_CREAM`、框 `M_BORDER_SOFT` 1.6、字 16 `M_INK2`。
- hover：inactive → fill `M_CARD`、框 `#b7a088`。
- 尺寸：160×40、rad 20。

**Card 狀態（收藏格、preset 格、任務列、商店格共用底）**

- normal：fill `M_CARD`、框 `M_BORDER_SOFT` 1.6、rad 14、shadow 0（靜止）；hover 才加 shadow。
- hover：框 `M_ORANGE` 2.4、y-2、shadow 4px（`M_SHADOW` 0.38）、rad 14。
- selected（詳情打開／已選）：框 `M_BORDER` 2.8 + 外圈 `M_GOLD` 3px（畫喺 rect 外 3px）。
- ready：框 `M_GOLD` 2.4、底部 chip「可升星／可領取」（`M_INK` on `#ffd166`，h 22、rad 11、置底 y+h-28、左右 8）；可加 `M_GOLD_SOFT` 底條。
- locked：fill `M_SINK`、框 `M_BORDER_MUTED` 1.6（可 dashed）、icon 用 `#c9bba9` alpha 0.7 剪影、鎖 icon。
- disabled：fill `#efe6da`、框 `M_BORDER_MUTED`。
- 內距 8–16；圓角 14（大卡）／12（tile）／18（列）。

**紅色 badge 規則（克制）**

- 只 3 個來源：`missions` = 每日＋每週可領數；`chests` = 寶箱數；`talent` = 可用天賦點數（>0）。
- 顯示條件：數值 >0；0 就完全唔畫（唔留空位）。
- 位置：對應 rail item 右上角；talent chip 右上角；collection 卡／rail 收藏項共用 chests 數；任務 strip 內用文字「1 項可領」＋金框，唔再加第二個 badge。
- 數字 >99 顯示 `99+`；唔做脈衝動畫；動作完成後下一個 state refresh 即消失。
- 唔好加「銀幣夠買但唔想買」、「聯賽可打」等永久紅點。

**圖示（全部 vector，`_clay_icon`）**

| kind | 畫法 |
|---|---|
| `play` | 圓角三角，fill `M_INK`（放 orange CTA 上）或 `M_CARD`；三頂點用 `_b01_pts` 圓角 |
| `cards` | 兩張疊起圓角矩形 18×22，後張 rotate -8°，fill `M_ORANGE`、框 ink 2、前面 cream |
| `trophy` | 杯身 fill `M_GOLD`、雙耳弧、底座 `M_CREAM`、框 ink 2 |
| `check` | 圓底 `M_MINT` 框 ink 2 + 粗勾 `M_GREEN_INK` 2.6 |
| `bag` | 袋身 `M_ORANGE` 圓角、提手弧、star 印章 `M_GOLD`、框 ink 2 |
| `help` | 圓 `M_SKY` 框 ink 2 + 問號 ink bold；或打開書本 icon（本設計用書本） |
| `sound_on` / `sound_off` | 喇叭 `M_SOFT` 框 ink 2；on 加兩條聲波 `M_ORANGE`；off 加斜線 `M_RED` |
| `spark` | 4 尖星 `M_GOLD` |
| `lock` | 鎖身 rad 4 `M_CREAM`、鎖環粗弧、框 ink 2 |
| `star` | 5 尖圓角星，fill col（`M_GOLD`／`M_TRACK` 空星），框 `#8a5a00` 1.2（金）或 `M_BORDER_MUTED` |
| `chest` | 箱身 `M_ORANGE`、蓋帶 `M_GOLD`、鎖 `M_CREAM`、框 ink 2；尺寸 18–40 |
| `silver` | 圓 coin 直徑 16–20，fill `M_SILVER`、框 ink 2、內圈 `#eef3f8` 高光、中心小星 `M_GOLD` |
| `gem` | 菱形／六角切面，fill `M_GEM`、框 ink 2、左上白 alpha 0.8 三角、切面線 ink 1 |
| `univ`（萬能碎片） | 4 尖星 `M_SKY` 框 ink 1.8 + 中心圓 `M_GEM` 框 ink 1.4 |
| `arrow_left` / `close` | 粗線 2.6 圓頭 |
| `info` | 圓 `M_SKY` + i |

Keycap：h 24、rad 8、底部 2px lip；寬版（如 Enter、Esc）按文字量 28–48×24。icon 附近唔加 emoji。

### 5.3 主選單新資訊架構（1600×900）

**分區**

1. 頂欄（0,0,1600,88）：左 logo mark + wordmark + tagline；右「訓練員證」dock（稱號、天賦、銀幣、寶石、聯賽段位）。底 3px `M_BORDER` + 4px 陰影。
2. 左導覽 rail（32,112,288,700）：收藏、聯賽、任務、商店、玩法說明、音效、小貼士。每項有 icon、主 label 18 bold、sub 12 `M_MUTED`、右側 keycap（M 除外）。
3. Hero（344,112,1224,700）：kicker（聯賽段位／賽季）、H1「開始對戰」、副句、主 CTA、牌組 shortcut、出戰牌組摘要、今日任務 strip；右側玩具桌插圖（1040,140,504,400）＋收藏進度卡（1040,560,504,156）。
4. 底欄（0,836,1600,64）：操作提示（左）＋版本號（右）。

**精確 rect（x, y, w, h）**

| 元素 | Rect | 內容／狀態 |
|---|---|---|
| Top bar | (0,0,1600,88) | 漸變 `#fffaf0`→`#ffeed6`，底 3px ink，底陰影 4px |
| Logo mark | (32,20,48,48) | 圓角 14 toy 方塊：橙底、ink 框、內畫兩塔一線 |
| Wordmark | 文字 baseline (92,46) | 「LANE TOWER WARS」26 bold ink |
| Tagline | 文字 baseline (92,68) | 「黏土玩具塔防」12 `M_INK2` |
| 訓練員證 dock | (860,12,708,64) | panel rad 20，fill `M_CARD`，框 ink 2.4，shadow 3 |
| 稱號 chip | (872,20,148,48) | icon `spark` + 稱號名 14 bold，最長用 `_fit_text`；點擊 → 開商店（稱號裝備處）；hover 邊框橙 |
| 天賦 chip | (1028,20,136,48) | 兩行：`天賦 Lv N` 14 bold、`可用 M 點` 11 `M_INK2`（可用 >0 用 `M_ORANGE_INK` bold）；右上 badge M；現有 helper `_talent_menu_label()` 文字不變，畫嘅時候分行；文字色仍回傳 `GameData.COL_GOLD`（>0）／`COL_MUTED`（0） |
| 銀幣 chip | (1172,20,122,48) | `silver` icon + 數字 14 bold 右對齊；不可點 |
| 寶石 chip | (1302,20,114,48) | `gem` icon + 數字 14 bold；不可點 |
| 聯賽 chip | (1424,20,124,48) | `trophy` icon + 段位名縮寫（如「白銀 II」）13 bold；點擊 → 開聯賽 |
| Rail panel | (32,112,288,700) | `_clay_panel` rad 22、fill `M_CREAM`、框 ink 2.4、shadow 3 |
| Rail header | 文字 baseline (56,150) | 「去邊度？」12 bold `M_MUTED` 字距粗 |
| Rail item i | (56, 168+76*i, 240, 68) | i=0 收藏 y168、1 聯賽 y244、2 任務 y320、3 商店 y396、4 玩法說明 y472（end 540）；rad 16；normal 透明、hover `M_CARD`＋框 `M_BORDER_SOFT` 1.6＋y-1、pressed `M_SOFT`；icon 32 喺 (x+12,y+18)；label baseline (x+58,y+32) 18 bold；sub baseline (x+58,y+52) 12 `M_MUTED`；keycap (x+204,y+22,28,24)（i=4 用 H） |
| 收藏 sub／badge | - | sub「12／32 張」動態；badge = chests |
| 聯賽 sub | - | 「段位・榜」 |
| 任務 sub | - | 「每日＋每週」；badge = 可領數 |
| 商店 sub | - | 「外觀・寶箱」 |
| 玩法說明 sub | - | 「規則・快捷鍵」 |
| Divider | (56,560,240,2) | `#e7d3b4` |
| 音效 item | (56,576,240,48) | icon sound_on/off；label「音效：開／關」16；keycap M；hover 同 rail item；點擊 toggle（同舊 mute 行為） |
| Rail 小貼士 | (56,648,240,116) | panel rad 16、fill `M_CARD`、框 `M_BORDER_SOFT` 1.6；標題「小貼士」12 bold `M_ORANGE_INK`（baseline 672）；內文 12 `M_INK2` 最多 3 行（baseline 694 起，行距 18），例如「重置天賦免費，隨時可以試新流派。」 |
| Hero panel | (344,112,1224,700) | `_clay_panel` rad 26、fill `M_CARD`、框 ink 2.4、shadow 3 |
| Kicker | baseline (392,164) | 例「賽季 3 · 白銀 II」13 bold `M_ORANGE_INK`（用 `_fit_text`） |
| H1 | baseline (392,238) | 「開始對戰」56 bold `M_INK` |
| 副句 | baseline (394,286) | 「6 塔 + 6 怪 · 3 分鐘一局 · 贏咗有寶箱」17 `M_INK2` |
| 主 CTA | (392,324,440,88) | `_clay_button` primary xl「開始對戰」28 bold + `play` icon；右側 keycap「Enter」；hover y-2、shadow 4；Enter／Space 觸發 |
| 牌組 ghost | (392,436,220,52) | `_clay_button` secondary「牌組　D」18 bold；新增快捷鍵 D；點擊／D → 開牌組 |
| 出戰摘要 | baseline (392,524) | 「出戰牌組：6 塔 + 6 怪」14 `M_INK2`；若未夠 12 張用 `M_RED`「仲差 N 張」 |
| 今日任務 strip | (392,596,620,116) | `_clay_card` fill `M_CREAM`、框 `M_BORDER_SOFT` 1.6、rad 18；標題 (412,624)「今日任務」14 bold `M_INK2`；狀態 (412,654)「2／3 完成 · 1 項可領」18 bold；可領時文字 `M_ORANGE_INK` 或加 `M_GOLD_SOFT` 底；進度條 (412,676,360,10)；按鈕 (852,638,140,40) secondary sm「去任務　T」；可領時按鈕改 gold；冇任務時顯示「暫無任務」 |
| 玩具桌插圖 | (1040,140,504,400) | 靜態 vector：奶油圓桌橢圓、棋盤格 lane 兩條（`#fdf4e4`／`#f5e2c4`、grout `#e6c9a6`）、4 座紅藍綠橙玩具塔（圓角方塊 + 圓頂 + 眼點）、4 隻怪 blob、sparkles；地面 contact shadow `#b98d68` 0.25；全部框 ink 2。**唔做每 frame 動畫** |
| 收藏進度卡 | (1040,560,504,156) | `_clay_card` fill `M_CREAM`、框 `M_BORDER_SOFT`、rad 18；標題 (1060,588)「收藏進度」14 bold `M_INK2`；大字 (1060,624)「12／32 張」24 bold；進度條 (1060,638,300,12) gold；寶箱 chip (1060,660,150,36)「寶箱 ×N」；按鈕 (1384,660,140,40) secondary sm「去收藏　C」；全收集時進度條 mint、文字「已全集齊」 |
| Bottom bar | (0,836,1600,64) | 漸變 cream、頂 3px ink；hint baseline (32,874) 14 `M_INK2`「Enter 開始 · D 牌組 · C 收藏 · L 聯賽 · T 任務 · B 商店 · K 天賦 · H 說明 · M 音效」；version 右 baseline (1568,874) 12 `M_MUTED` 右對齊「v0.14.0」 |

**主選單 rect helper**

- 保留名：`_menu_play_rect()` = (392,324,440,88)；`_menu_collection_rect()` = (56,168,240,68)；`_menu_league_rect()` = (56,244,240,68)；`_menu_missions_rect()` = (56,320,240,68)；`_menu_shop_rect()` = (56,396,240,68)；`_menu_help_rect()` = (56,472,240,68)；`_menu_mute_rect()` = (56,576,240,48)；`_talent_menu_rect()` = (1028,20,136,48)。
- 新增：`_menu_deck_rect()` = (392,436,220,52)；`_menu_title_chip_rect()` = (872,20,148,48)；`_menu_league_chip_rect()` = (1424,20,124,48)；`_menu_silver_chip_rect()` = (1172,20,122,48)；`_menu_gem_chip_rect()` = (1302,20,114,48)；`_menu_task_strip_rect()` = (392,596,620,116)；`_menu_task_btn_rect()` = (852,638,140,40)；`_menu_collection_card_rect()` = (1040,560,504,156)；`_menu_collection_btn_rect()` = (1384,660,140,40)。
- 舊 `_menu_*` rect 如 `_menu_silver_rect` 等如存在，保留名但指向新位置；唔好刪。

**主選單 badge helper**

`_menu_badges() -> Dictionary`：`{"missions": int, "chests": int, "talent": int}`，由現有 `GameMeta`／任務狀態計，唔改存檔；測試同 draw 共用。`_menu_hint() -> String` 回傳底欄提示（方便測試文字包含 D）。

**主選單點擊行為**

- 點 rail → 開對應 overlay（同舊鍵位一致）；點 CTA → 開始（舊 play）；點牌組 → 開 deck；點音效 → toggle；點稱號 chip → 開 shop；點聯賽 chip → 開 league；點天賦 chip → 開 talents；點任務 strip 非按鈕區 → 開 missions；點收藏卡非按鈕區 → 開 collection。
- 主選單 hover 只換色／加 shadow；`hover_pos` 更新要 `queue_redraw()`。
- 開 overlay 後主選單仍喺下面，但所有點擊／鍵盤由 overlay 處理；關閉後返主選單，hover 重設。

### 5.4 全局 chrome 同 modal 規則

- **背景**：`_meta_bg(theme := "")` 畫垂直漸變 + 圓點 grid（x 24+48i、y 48+48j、半徑 3、alpha 0.55，只喺面板外可見）。唔做 pattern 動畫。theme 只影響收藏頁化妝品，見 5.5.2。
- **二級畫面 header（72px）**：所有 overlay（收藏、聯賽、牌組）用 `_meta_header()`：奶油漸變條、底 3px ink、標題 26–28 bold baseline y=44、副標 12–13 `M_INK2` baseline y=66；右側返／開箱等按鈕按現有 rect。modals（任務、商店、天賦、規則、碎片工坊、確認）唔用 header，用 `_clay_modal`。
- **Scrim**：`M_SCRIM` 全屏；modal 外點擊唔會關（保留現有行為）。help overlay 於戰鬥中用 `rgba(58,42,51,0.5)` 遮罩，panel 仍係 clay。
- **Toast**：置中 pill，h 44、rad 21（唔用 22＝半高，避免 `_b01_pts` 重複頂點令 triangulation 失敗）；fill `M_INK`（唔透明），字 16 bold `M_CARD`（`_fit_text(text, w-48, 16)`），左邊 10px 圓點用 `_meta_pal(toast_color)`（warning → `M_ORANGE_INK`）；**y 跟畫面**：主選單（`overlay == ""` 且 `screen != SCREEN_BATTLE`）用 y=92（喺頂欄 dock 之下，唔遮稱號 chip），其餘畫面 y=20（唔遮 header 標題）；w = clamp(text 寬 + 56, 280, 1100)，文字可用寬 w−48，長訊息（如 24 碎片不足）唔會被截；in 0.10s（y -6→0、alpha 0→1），hold 用現有計時，out 用現有最後 0.35s alpha 線性淡出；`toast_color` 邏輯值不改。`shop_message` 同樣用 `_clay_toast`（y=20，唔再另畫）。多個 toast 後到覆蓋前到。
- **確認小窗**：統一 `_clay_modal`、accent tab 語義；標題 22 bold baseline panel.y+52；內文 14–15 `M_INK2`；按鈕一律 cancel 左（secondary）＋ ok 右（gold 或 danger），h 44、rad 22；現有 rect 保留。
  - unlock confirm：accent `M_GOLD`；ok「解鎖（Enter）」gold。
  - star confirm：accent `M_GOLD`；stat diff 綠色 `M_GOOD`＋「+」；消耗原始／萬能碎片 chips；不足時 ok disabled。
  - gem confirm：accent `M_SKY`（寶石）或 `M_SILVER`（銀幣）；ok「確認（Enter）」gold；不足時 disabled。
  - title confirm：同 gem confirm，accent `M_GOLD`。
  - preset confirm：accent `M_ORANGE`（覆寫／載入）或 `M_RED`（清除）；ok 按動作 primary／danger。
  - forfeit confirm：accent `M_RED`；標題「中途離開？」；懲罰行 `M_RED` 14 bold；ok danger「棄權（Enter）」。
  - season settle：accent 用段位 deep 色；按鈕 (564,630,472,46) gold；內容沿用。
  - 全部 modal 標題左對齊 x = panel.x + 24；關閉 × 用 `_clay_close_btn` 維持舊 rect。
- **面板圓角**：modal 24；大 panel（hero、dock）22–26；regular panel 18；card 14；tile 12；chip/tab/button 用 h/2。框粗：modal 3.0、panel 2.4、card 1.6–2.4、chip 1.6。

### 5.5 各畫面規格

以下只列**改動**；rect 全部保留現有名同數值，除非另註明。狀態未講到嘅沿用現有行為。

#### 5.5.1 牌組（02_deck、25、26）

- Header：由舊深色改 `_meta_bg` + 標題「揀選牌組」28 bold baseline (24,46)、副標 (24,70) 13「6 塔 + 6 怪 · 1／2／3 切換 preset · Enter 出發 · Esc 返回」。塔 grid 起點 y=152 不變。
- 背景卡格：`_clay_card` rad 12；已解鎖正常 `M_CARD`／`M_BORDER_SOFT`；hover 橙框 2.4＋y-2；已選（喺出戰牌組）ink 框 2.8 + `M_PEACH` 底 + 右上 `check` 圓章（18px）；未解鎖 `M_SINK`＋鎖 icon＋剪影；disabled 唔可點。
- 卡內容：icon 用 `battle_view.draw_icon` 畫喺上半（加 `M_CREAM` 圓角底板 8 增加對比，可選）；名稱 12–13 bold 底部置中（`_fit_text`）；星級 pips 11px；faction 色點左上 8px。
- 出戰欄（460,148,276,558）：`_clay_panel` fill `M_CREAM` rad 18；標題「出戰牌組」18 bold (476,176)；計數「塔 6／6 · 怪 6／6」13，滿用 `M_GOOD` 文字「已齊」。Tower rows（472,196+i*30,252,27）：normal 透明、hover fill `#ffe0e4`＋框 `M_ROSE` 1.6＋右邊 ×（提示移除）；內容 faction 點＋名 13＋碎片星。空位顯示 dashed 框 `M_BORDER_MUTED`＋「仲有位」12 `M_MUTED`。Monster rows（472,402+i*30,252,27）同樣。
- 確認（690,722,230,48）：primary；未齊 6+6 時 disabled，label「仲差 N 張」；齊咗「出發（Enter）」。返回（540,722,130,48）secondary「返回（Esc）」。
- Preset dock（24,782,1508,102）：`_clay_panel` fill `M_CREAM` rad 18；左邊標題「牌組預設」14 bold（36,820 附近，垂直置中）；slot（192+450i,792,440,80）用 `_clay_card` rad 14：
  - 使用中：fill `M_MINT`、框 `M_GOOD` 2.4、右上 chip「使用中」`M_GREEN_INK` on `#e6f7ec`。
  - 已儲存：fill `M_CARD`、框 ink 2.0、chip「已儲存」`M_SKY`。
  - 空白：fill `M_CREAM`、dashed `M_BORDER_MUTED`、文字「空白」12 `M_MUTED`。
  - 含未解鎖／損壞：fill `M_SINK`／`#ffe0e4`、框 `M_RED` 2.0、標籤「含未解鎖卡」/「損壞」。
  - 小掣（save/load/overwrite/clear）沿用 rect：sm h 26–28、字 12；save 同 overwrite 用 secondary；load 已使用中時 ghost 但可點（現有 toast 行為）；clear ghost。全部 disabled 狀態用 disabled 樣式。
- Preset confirm（540,312,520,276）：`_clay_modal` accent 見 5.4；標題 22 bold；內容 14；cancel（640,508,140,44）secondary；ok（800,508,160,44）primary（覆寫／載入）或 danger（清除）。

#### 5.5.2 收藏（13、14、17–24、43、44）

- Header：title「卡牌收藏」28 bold baseline (68,44)，副標 (68,66) 12「已解鎖 12／32 · 可升星 3 · 可解鎖 4」；其餘 chip 位置不變，全部新 chip／button 樣式：
  - open（1196,12,212,48）：gold（可開箱）或 disabled（無箱，label「寶箱 ×0」）；有箱「開寶箱（Space）」＋右上 badge 箱數（>0）。
  - back（1416,16,116,40）：secondary。
  - chest chip（1028,16,160,40）：chip，icon `chest`「寶箱 ×N」；不可點。
  - silver（240,16,108,36）／gem（356,16,108,36）：chip 樣式，唔可點；數字右對齊。
  - rules（1404,824,112,36）／shard lab（1280,824,112,36）：secondary sm（建議 shard lab secondary，有可升碎片時加橙點）。
- Filter row：7 個（112+k*80,82,72,34）用 `_clay_chip`；selected 樣式（見 5.2）；hover；按下即時 filter。
- 快捷 chip：unlockable（1180,82,168,34）、ready（1356,82,176,34）：可勾選 chip；label 保留現有「◆ 可解鎖 N」／「★ 可升星 N」；ready count>0 用金語義（5.2），unlockable count>0 用資訊語義；選中 `M_PEACH`。摘要行 (68,136) 12 `M_INK2`「顯示 32／32 張 · 已解鎖 12 · 可解鎖 4 · 可升星 3 · 5★ 1」；萬能碎片右對齊 (1532,136) 12「萬能碎片 ×N」＋`univ` icon。
- Grid（8 欄，176×150，gap 8，y0=148）卡狀態：
  - 正常（已解鎖、唔係 ready）：`M_CARD`、框 `M_BORDER_SOFT` 1.6、rad 14；faction 色底圓角方 56 喺 (x+12,y+12)，框 ink 2，`battle_view.draw_icon` 置中 40px；名稱 14 bold baseline (x+12,y+90)；星行 5 粒 12px 喺 (x+12,y+98)（已達星 `M_GOLD`、未達 `M_TRACK`）；右上 tier 圓點 11px 喺 (x+151,y+16)（tier 色 + ink 1.5 框）；碎片「n／cost」11 `M_INK2` 右對齊 baseline (x+164,y+112)；解鎖但未升滿且碎片夠 → 進入 ready 樣式。
  - ready：框 `M_GOLD` 2.4、底 chip「可升星」`M_INK` on `#ffd166`（h 22、rad 11、置底 y+122、左右 8、帶 `star` icon 11）；左下星行照畫；碎片「n／cost」照畫。
  - 可解鎖：框 `M_SKY_LINE` 2.0、fill `#f7fbfe`、底 chip「可解鎖 ↑」`M_INK` on `M_SKY`；碎片「n／cost」照畫。
  - 已滿星：框 `M_GOOD` 2.4、fill `#f6fbf8`、5 粒星全金、碎片位改「已滿星」`M_GOOD` 12 bold、底 chip「5★ 已滿星」`M_GREEN_INK` on `M_MINT`（框 `M_GOOD`）。
  - 鎖住：fill `M_SINK`、框 `M_BORDER_MUTED` 1.6、faction 底板收成 `#efe6da`＋icon 剪影 `#c9bba9`、鎖 icon 16px 右下 (x+146,y+100)、碎片進度「n／cost」11 `M_MUTED` 右對齊 baseline (x+164,y+112)、名稱 `M_MUTED` 500；唔畫底 chip。
  - hover：框 `M_ORANGE` 2.4、y-2、shadow 4px（hover 優先於對應態嘅邊框顏色，chip 保留）。
  - 選中（詳情打開）：ink 框 2.8＋外圈 `M_GOLD` 3px。
  - 新獲得（reveal 後第一 frame）：可選 0.6s `M_MINT` 外圈，唔做都得；static 唔要求動畫。
- **收藏主題化妝品（`theme_night`／`theme_dawn`）**：保留現有效果，但唔可以轉深色底破壞淺色字對比。`_draw_collection()` 讀 `meta.equipped_cosmetic("theme")` 傳做 `_meta_bg(theme)` 同 `_meta_header(..., theme)`：
  - `theme_night`「夜幕」：背景漸變 `#eef3fb`→`#e3eaf7`，圓點 `#c9d6ee`，header 漸變 `#f4f8ff`→`#e6eef9`；panel／card 仍 `M_CARD`，字仍 `M_INK`／`M_INK2`（對比 ≥8:1）。
  - `theme_dawn`「晨曦」：背景漸變 `#fff1e4`→`#ffe4d6`，圓點 `#f2c8b3`，header 漸變 `#fff6ec`→`#ffe9da`；panel／card 仍 `M_CARD`。
  - 其餘（無裝備）用預設 `M_BG_*`；collection 以外畫面唔受影響；商店商品名／價／desc 唔改。
- Empty panel（520,378,560,164）：`_clay_panel` fill `M_CREAM`、rad 20；按 filter 出語境化文案（review 後落實 m7）：
  - 預設／其他：icon `info`、標題「呢個篩選冇卡」18 bold 置中、副「試下清除篩選，或者去開寶箱儲碎片。」13 `M_INK2`、CTA「清除篩選」。
  - `READY_FILTER`（可升星）：icon `star`、標題「而家冇卡可以升星」、副「開寶箱儲多啲碎片；原始唔夠可以用同階同類碎片（塔／怪）補足。」、CTA「睇全部卡」。
  - `UNLOCKABLE_FILTER`（可解鎖）：icon `spark`、標題「而家冇卡可以解鎖」、副「開寶箱儲原始碎片，夠數就可以解鎖。」（全 32 張已解鎖時「全部 32 張卡已解鎖！」）、CTA「睇全部卡」。
  - CTA（700,476,200,40）secondary（同副文留 ≥14px 呼吸位）；唔好顯示「收藏係空」字眼（除非真係 0 張且 filter 全）。
- Dock（68,788,1464,96）：`_clay_panel` fill `M_CREAM` rad 20；左「寶箱 ×N」18 bold＋「開箱隨機出碎片，重複卡自動轉碎片」12 `M_INK2`；有 reveal results 時 reveal tile（100+475j,820,465,54）用 `_clay_card` fill `M_CARD` 框 `M_GOLD`（新卡／升星）或 `M_BORDER_SOFT`（碎片）；reveal clear（1452,796,64,24）ghost「清除」。
- 詳情（568,140,464,620）：加 `M_SCRIM`（若現有已 dim 保留 alpha，用 `M_SCRIM` 0.62）；panel `_clay_panel` rad 22 fill `M_CARD` border 3；頂部 faction 色帶 8px；close（990,148,32,32）ghost；icon 96；名 24 bold；星；碎片 bar；屬性表：偶數列 `#fffaf0`、奇數列 `M_CREAM` 圓角；未解鎖顯示灰色 1★ 基礎屬性＋鎖 chip「未解鎖」；star btn（588,706,424,32）：可升星 → gold「升星（U）」；可解鎖 → gold「解鎖（U）」；max → disabled「已滿星」；唔夠碎片 → disabled「碎片不足 n／cost」；gem btn（872,652,140,24）secondary「用寶石解鎖」；夠寶石才 enabled。
- Unlock／star confirm（540,228,520,480）同 gem confirm（540,228,520,444）見 5.4；stat diff 新值 `M_GOOD`、舊值 `M_INK2`；碎片消耗行用 icon＋數字；萬能碎片補足顯示「原始 x／需求 · 萬能 y」。
- 規則（460,100,680,700）：`_clay_modal` accent `M_ORANGE`；close（1092,112,32,32）；done（730,742,140,40）secondary「明白」；標題 24 bold baseline (492,158)；內文 14–15 ink、行距 22；小標 `M_ORANGE_INK` 14 bold；單頁（依 brief 決定，唔好拆頁）。
- 碎片工坊（340,76,920,748）：`_clay_modal` accent `M_GOLD`；close（1206,88）；done（720,770,160,38）secondary；tier rows（col_x,194+tier*52,420,46）：`_clay_card` fill `M_CREAM`；tier 色點 12；文字「木 碎片 12 · 萬能 3」14；upgrade（x+246,y+7,80,32）sm gold（夠料）／disabled；upgrade all（x+332,y+7,78,32）sm secondary（有任何可升時可用）；skin rows（368,488+tier*56,420,48）：已解鎖／已裝備／未解鎖三態；skin btn（x+286,y+8,122,32）sm：裝備 primary、使用中 disabled、解鎖 gold。
- 收藏側現有 `unlockable`／`ready` 篩選邏輯不變；empty state 文案改上述。

#### 5.5.3 聯賽（29）

- Header：`_meta_bg` + `_meta_header` 標題「聯賽」；back（1416,16,116,40）secondary；play（1196,12,212,48）primary（label 沿用「開始對戰（Enter）」）。
- 左 panel（68,96,440,724）：`_clay_panel` fill `M_CARD` rad 22；頂 accent 條（x+20,y-3,w-40,8）用段位色；段位名 32 bold 用**深色版本**（例：見習 `#5a6a7a`、青銅 `#8a4f2a`、白銀 `#4a5a70`、精英 `#7a5200`、傳奇 `#5a3a80`；或由原色加深到對 `M_CARD` ≥4.5:1；原色仍用喺進度條／徽章／avatar 邊）；division 文字 16；進度 `_clay_progress`（h 14）；統計列 14 ink／值 bold；獎勵列用 icon `silver`／`gem`／`chest`；底部說明盒（88,716,400,88）fill `M_CREAM` 框 `M_BORDER_SOFT` 1.6 字 12 `M_INK2`。
- 右 panel（528,96,1004,724）：`_clay_panel`；表頭 12 `M_MUTED`；rows（544,144+j*38,972,34）：偶數 `M_CARD`、奇數 `M_CREAM`，rad 10；玩家自己行 `#fff0c9`＋框 `M_GOLD_PRESS` 2.0＋「你」chip；rank 1–3 用金／銀／銅小圓章（tier 色 + ink 框）；avatar 26px 圓 fill faction 色 `#c9e9fa`／`#ffd6da`／`#c8f0d6`／`#ffe1bd` + ink 2 框；名 13，分數 13 bold 右對齊；scroll track（1524,144,4,566）用 `M_TRACK`、thumb 用 `#c49a70`；底註 12 `M_INK2`。

#### 5.5.4 任務（27、28）

- panel（320,110,960,680）：`_clay_modal` accent `M_ORANGE`；title「任務」24 bold；close（1228,128）。
- tabs（348,180,160,40）每日、（520,180,160,40）每週：`_clay_tab`；右邊重置說明 12 `M_INK2`（例如「每日 04:00 更新」）。
- rows（348,232+i*136,904,120）：可領取 → `_clay_card` fill `M_CARD`、框 `M_GOLD` 2.4、左邊 6px gold 條、右上「可領取」chip；已領取 → fill `M_SINK`、框 `M_BORDER_SOFT`、文字 `M_INK2`、右上 mint chip「已領取」＋勾；未完成 → `M_CARD`、框 `M_BORDER_SOFT`；hover 未領取列橙框；進度條（h 10）；獎勵 chips 用 `silver`／`gem`／`chest`＋數字；claim（x+760,y+66,124,38）：可領 gold「領取（1）」、未完成 disabled「未完成」、已領 disabled「已領取」。
- 底部提示 12 `M_MUTED`「Q／E 或 ←／→ 切換 · Tab 切換 · 1–3 領取 · Esc 關閉」。
- 行為：新增 Tab 切換每日／每週；唔改 claim 鍵 1/2/3。

#### 5.5.5 商店（30、31、32）

- panel（320,110,960,680）：`_clay_modal` accent `M_ORANGE`；title「商店」24 bold；header 右邊顯示銀幣／寶石 chips（用 `_clay_chip`，唔可點）；close（1228,128）。
- cells（348+col*304,186+row*158,284,140）：`_clay_card` rad 16：
  - normal：`M_CARD`、框 `M_BORDER_SOFT`；hover 橙框 2.4。
  - selected（鍵盤游標）：框 `M_BORDER` 2.8＋外圈 `M_GOLD` 3px。
  - 已裝備：fill `#e6f7ec`、框 `M_GOOD` 2.4、右上 chip「已裝備」`M_GREEN_INK`＋check。
  - 已售罄／已擁有（非稱號可重複）：fill `M_SINK`、框 `M_BORDER_SOFT`、文字 `M_INK2`、chip「已售罄」。
  - 買唔起（銀幣／寶石不足）：卡正常，但 buy btn disabled，價格文字 `M_RED`（14 bold）。
  - 聯賽限定（price <0）：正常卡＋說明「聯賽賽季獎勵」12 `M_INK2`；buy disabled「賽季獎勵」。
  - 內容：icon／預覽（框、主題、稱號、箱、銀幣包）用 vector 小圖；名 16 bold baseline y+24；desc 12 `M_INK2` y+46；價格行 y+68 icon＋數字 14 bold；buy（x+16,y+96,252,32）sm：可買 gold「購買」／裝備 primary「裝備」／disabled。
- 裝備列（348,682,904,44）：`_clay_panel` fill `M_CREAM` rad 14 無陰影；「目前稱號」14 `M_INK2` + 名稱 16 bold；title cycle（1080,688,156,32）secondary sm「切換稱號（T）」；提示 12（基於現有 hint）。
- `shop_message`：用 `_clay_toast` 畫（頂置）；文字、顏色邏輯不變。

#### 5.5.6 天賦（35–37、39）

- panel（320,110,960,680）：`_clay_modal` accent `M_GOLD`；title「天賦」24 bold + `Lv N／30` 16 bold（金色系）；XP bar（348,160,900,6）：`_clay_progress`（保留 rect，h 6–8）；close（1228,128）。
- labels y 188／198：字 12 `M_MUTED` 保留。
- 三欄 col_x = 348+306i：欄頭（baseline y=236）名 16 bold；核心未選時 `M_INK2`、已選 `M_GOLD_DEEP`；欄底色唔畫（直接喺 modal 上）或畫 `M_CREAM` rad 16 底（x-8,y+206,304,?）可選；唔好搶。
- 小卡（col_x,252+k*44,288,40）：rad 12；locked：fill `M_SINK`、框 `M_BORDER_MUTED`、label `M_MUTED`、lock 12px；available：fill `M_CARD`、框 `M_BORDER` 2.0、label `M_INK`、右邊橙色小點（可點）；maxed：fill `#e6f7ec`、框 `M_GOOD` 2.0、label `M_GREEN_INK`、check 12；hover：橙框 2.4＋y-1；已花點（rank>0 未滿）：左上 3 粒 fill pips `M_GOLD`、未花 `M_TRACK`；字 13 bold；sub／效果值 11 `M_INK2` 如空間。
- 強卡（col_x,362+k*48,288,44）：同上，2 pips，box 稍高；核心前置未夠時 locked 並顯示「小 3／5 · 強 2／5」11 `M_MUTED`。
- 核心卡（col_x,478+j*52,288,48）：chosen：fill `M_GOLD_SOFT`、框 `M_GOLD_PRESS` 2.8、右「已選」chip＋皇冠／star icon；available：`M_CARD` 框 ink 2.0、hover 橙框；locked：`M_SINK` 框 muted、lock、前置進度 11 `M_MUTED`。
- 精研卡（col_x,650,288,56）：解鎖後 available：`M_CARD` 框 ink 2.0、gold 小 star、hover 橙框；未解鎖：`M_SINK`＋lock；10 粒 pips（5×2）；已滿 mint 框。
- reset（348,730,200,34）secondary sm；hint（568,752）12 `M_MUTED`（含「重置免費」同「K／Esc」）；toast 仍用現有 `_talent_toast` 文字／顏色，經 `_clay_toast` 畫。
- 點擊行為、點數、hover text 全部不變。

#### 5.5.7 玩法說明（08、41）

- panel（380,36,840,828）：`_clay_modal` accent `M_ORANGE`（戰鬥中用較淡 scrim `rgba(58,42,51,0.5)`）；標題「玩法說明」26 bold baseline (420,88)；close（700,806,200,42）secondary（保留現有 enabled 邏輯，唔改）；唔好露出深色舊 panel。戰鬥中暫停頁（39）已用 B-01，唔改。
  - **現行（review 後定稿）**：兩欄純文字，小標 15 bold `M_ORANGE_INK`、內文 13–14 `M_INK`（`_help_layout()` 按欄高自適應）；冇 `_clay_keycap`、冇 `M_CREAM` 分組框。
  - **可選（P4）**：內聯鍵位（Esc／Space／A D／Q–Y／1–6）改用 `_clay_keycap`、用 `M_CREAM` 圓角框分組；時間夠先做，唔阻出貨。

### 5.6 導覽、快捷鍵、overlay 進出

- **保留全部現有鍵位**（menu：Enter/Space 開始、C 收藏、L 聯賽、H 說明、B 商店、T 任務、K 天賦、M 音效；deck：1/2/3、Enter、Esc；collection：Space、Esc、方向／A D、U；rules：Esc／Enter／Space；detail：←→／A D、U、Esc／Enter／Space；league：Esc／L、Enter／Space、↑↓、PgUp／PgDn、Home／End、wheel；missions：Q／E／←→、1／2／3、Esc；shop：方向、Enter、T、Esc／B；talents：K／Esc；battle 不變）。
- **新增**：
  - 主選單 `D` → 開牌組（同點 ghost 掣）；deck Esc 返主選單（已有）。
  - 任務 `Tab` → 每日 ↔ 每週（同 Q/E）。
  - 主選單 `1`–`5` 唔加（避免同任務 claim 混淆）。
  - 任何 overlay 開啟時，主選單快捷鍵（C/L/H/B/T/K/D）**唔好**再觸發（現有 overlay 分支已處理；實作時確保先檢查 `overlay`）。
- **Esc 分層**（由最上層開始）：confirm → 返上一層（detail／shard lab／collection／deck）；rules → collection；detail → collection；shard lab → collection；mission／shop／talents → main menu；league → main menu；collection → main menu；deck → main menu；main menu → 無動作。season settle 只可撳繼續（保留）；forfeit confirm Esc = 取消返回戰鬥暫停（保留）。
- **Overlay 進出關係**：主選單 → {collection, league, missions, shop, talents, help, deck}；collection → {detail, rules, shard lab, unlock confirm, star confirm, gem confirm}；shop → {gem confirm, title confirm}；league → season settle（舊邏輯）；deck → preset confirm；battle pause → help／forfeit confirm。任何 modal 關閉返佢嘅 parent，唔係直接跳主選單。
- 點 overlay 外面唔關（保留）；modal 內 focus trap 概念：所有點擊／鍵盤只作用最上層。
- 滑鼠：rail、chip、卡、按鈕全部 hover 游標保持箭頭（現有自訂 cursor 不變）；唔新增 cursor 圖。

### 5.7 動效

`_draw()` 係全畫面 vector 重畫；成本主要係每 frame 重畫全部 primitives，所以**唔做持續動畫**。

| 動效 | 時間 | Easing | 實作 |
|---|---|---|---|
| Hover 換色／位移／shadow | 0ms（即時） | - | 靠 `hover_pos` + `_gui_input` 開頭 `queue_redraw()`（idle 時 `_process` 唔再每 frame 重畫） |
| Press | 0ms（即時） | - | 按下時 y+2、填色 press 色 |
| Overlay／modal 開 | 120ms | ease-out quad：`t = 1-(1-k)^2` | scrim alpha 0→0.62；panel y offset +10→0、alpha 0→1（scale 0.985→1 可選，用 `_b01_pts` 重算；唔做都得）。邏輯狀態即時設定（`overlay` 即刻改），只係 draw 用 `_meta_anim` 由 `Time.get_ticks_msec()` 計；動畫未完時 `queue_redraw()`；完成後停止 |
| Overlay 關 | 0ms（即時） | - | 唔做 fade out，減少狀態 |
| Toast in | 100ms | ease-out quad | y -6→0、alpha 0→1 |
| Toast hold／out | 沿用現有計時 | 線性 | out：最後 0.35s alpha `toast_timer/0.35`（同舊） |
| 進度條／XP bar | 0ms | - | 直接畫最終值；唔做 fill 動畫 |
| 主頁 sparkles／玩具桌 | 靜止 | - | 唔做 loop；避免 idle 時持續重畫 |
| Badge | 靜止（可選一次性 0.25s scale-in） | ease-out back | 建議唔做，直接顯示 |

- 測試冇 render，`_meta_anim` 唔影響邏輯；`capture_screenshots.gd` 開 overlay 後要等 ≥10 個 frame（約 0.16s）先截圖，否則會影到半透明。建議 capture 加 `await _frames(12)` helper；唔建議加 production flag。
- **Idle redraw gating（已實作）**：`_process` 尾唔再無條件 `queue_redraw()`；只在 `screen == SCREEN_BATTLE`、`toast_timer > 0`、`shop_message_timer > 0`、`_meta_anim_t < 1.0`、`_idle_scene_key()` 有變（screen／overlay／confirm id／filter／selected／tab／shop index／hover_pos／銀幣／寶石／牌組／toast 文字等）或者上一 frame 仍然 busy 時先 `queue_redraw()`（`_idle_was_busy` 確保最後一 frame 畫到最終狀態）。`_gui_input`、`_unhandled_key_input`、`_toast`、`_shop_toast`、`_start_overlay_anim` 各自叫 `queue_redraw()`。`anim_time`／`motes` 仍每 frame 更新（局內用），但 meta idle 唔會再全畫面重畫。

### 5.8 實作次序（3 個 phase，每個可獨立截圖驗收）

| Phase | 內容 | 完成後可截圖 | 測試改動 |
|---|---|---|---|
| **P1 基礎 + 主選單 + 小窗 + toast + help** | 加 `M_*`、`_meta_pal`、`_clay_*` helpers、`_meta_bg`、`_meta_header`、`_meta_top_bar`／`_meta_bottom_bar`；重寫 `_draw_menu`（新 IA + rect helpers + badges + D 鍵）；重繪所有 confirm（unlock/star/gem/title/preset/forfeit/season settle）＋ toast＋ help（主選單同戰鬥）；主選單／confirm 細微動效 | 01、08、20、21、24、26、31、32、33、34 更新；新增 40、41、42、45 | `test_ui`：更新任何依賴主選單座標嘅 helper（helper 名保留）；加：D 開 deck、Esc 返、rail 各入口、帳號 chip 入口、`_menu_badges()` 0／>0、overlay 開時 menu 鍵唔觸發、`_menu_hint()` 含 D；其餘舊測試應原封不動過 |
| **P2 收藏 + 牌組** | 重繪 `_draw_collection`（header、chips、filter、8×4 卡狀態、empty、dock、reveal、detail、confirms、rules、shard lab、主題化妝品淺色 wash）同 `_draw_deck`（header、卡格、出戰欄、preset dock、preset confirm）；保留全部 rect helper 名 | 02、13、14、17、18、19、20、22、23、24、25、26、43、44 更新／新增 | 行為測試唔改；如需要加：empty state CTA 清除 filter、卡 hover 唔改邏輯；確認 `test_ui` 舊座標（80,400／80,300／420,120）仍然 pass |
| **P3 聯賽 + 任務 + 商店 + 天賦** | 重繪 `_draw_league`、`_draw_missions`、`_draw_shop`、`_draw_talents`（含 3 欄卡狀態、reset、hint）；加任務 Tab 鍵；shop message 用 `_clay_toast`；最後統一檢查殘留舊色 | 27–31、35–39 更新；新增 40–45 全套完成 | 加：任務 Tab 切換測試；其餘 `test_ui` 不變；跑 `test_meta`、`test_sim`、`test_ai` 確認零改動通過 |

- 每個 phase 完都要跑：`godot --headless --path . --script tests/test_ui.gd`（實際命令依 README）；重跑 `tools/capture_screenshots.gd`；人手對照本 spec checklist。
- 如果時間只夠做一部分：P1 一定先做，因為佢直接解決主選單主次問題同統一 confirm／toast；P2、P3 係換皮，可以分開 review。

### 5.9 `test_ui`、`capture_screenshots.gd` 更新同新截圖清單

**`tests/test_ui.gd`**

- 必須保留所有現有 `_*_rect()` 名；只改內部座標（主選單）同加新 helper。
- 現有斷言要留意：
  - `_talent_menu_label()` 文字不變「天賦　Lv 1 · 可用 1 點」；`_talent_menu_label_color()` 仍回傳 `GameData.COL_GOLD`／`COL_MUTED`；`_talent_default_hint()` 含「重置免費」同「K／Esc」。
  - `toast_color` 邏輯值不改（`main.toast_color == GameData.COL_WARN` 等）。
  - 主選單 `_click(main, Vector2(800,400))`：新 CTA rect (392,324,440,88) 包含 (800,400)！舊測試若係測「點空白唔觸發」，要改去 (1000,300) 或 (640,580) 等非互動位；若係測「點 hero 中間會開始」，行為啱啱相反，要睇上下文。實作時先檢查 test_ui 用呢個座標嘅上下文。呢個係 P1 要處理嘅唯一已知座標衝突風險（見第 6 節）。
  - collection 外圍點（80,400／80,300／420,120）唔喺 modal 內 → 仍然有效。
- 新增測試（P1）：D 鍵開 deck、Esc 返 menu；點 rail collection／league／missions／shop／help 開對應 overlay；點 mute 切換；點 title chip 開 shop、league chip 開 league、talent chip 開 talents；`_menu_badges()` 在新檔 = {missions:0, chests:0, talent:0}（或跟 starter profile）；設定可領任務／寶箱／天賦點後 >0；`_menu_hint()` 含「D」；overlay 開住時按 C 唔會切去 collection。
- 新增測試（P3）：missions Tab 切換 tab。
- 唔好加需要 render／pixel 嘅測試。

**`tools/capture_screenshots.gd`**

- 保留 01–39 檔名同順序；因為 overlay 有 120ms fade，所有開 overlay 之後嘅截圖前要等 ≥10 frame（`await _frames(10)`；現有 3 frame 先唔夠）。可加 `_open_and_wait(main, rect)` helper。
- 01_menu：維持現有設定（天賦 Lv12 可用 3 點），但新主選單會同時顯示 badge；如要 01 係乾淨 baseline，可於 01 前暫時 `_menu_badges` 全 0（唔改存檔，只 reset 展示 profile）；另用 40 展示有 badge 狀態。
- 新增截圖（40–47）：
  - `40_menu_badges.png`：主選單展示 3 類 badge（寶箱 ×2、任務可領 1、天賦可用 3）＋任務 strip 金框。
  - `41_help_from_menu.png`：主選單開玩法說明（clay modal 兩欄純文字；keycap／分組框可選 P4）。
  - `42_toast_meta.png`：meta toast（例如領取任務後「已領取：每日對戰」）。用現有 toast 觸發，等 2–3 frame（在 hold 期內）截；主選單 toast 喺 y=92。
  - `43_collection_empty_filter.png`：收藏 filter 後冇結果嘅 empty panel（「可升星」冇卡；語境化文案見 §5.5.2）。
  - `44_collection_locked_hover.png`：hover 未解鎖卡（鎖 icon、剪影、碎片進度）。
  - `45_confirm_disabled.png`：**防守狀態**——寶石不足時 gem confirm（gold OK disabled）；正常由商店撳寶石商品係 toast 擋、唔會開到呢個 confirm（由 `_open_gem_confirm` 直接開截圖）。正常流程證據可另睇商店 disabled 格＋toast。
  - `46_collection_theme_night.png`：收藏頁 `theme_night` 淺色 wash。
  - `47_shop_equipped_soldout.png`：商店已裝備（金環：mint 底＋`M_GOOD` 框＋已裝備 chip＋disabled 掣）＋寶箱已售罄（全部卡 5★）；同時展示收藏頁全 5★ 背景。
  - `theme_dawn` 截圖可選（P4），有時間先加。
- 注意 33 season settle 會改 ranked 日期、01 前後還原新檔等現有流程唔變；40 用同一 profile 設定再還原。
- 每張 `_capture()` 影完會清走 `hover_pos`（`Vector2(-1, -1)`）再 `queue_redraw()`，免得 hover 殘留到下一張；要 hover 嘅相（02、44 等）喺 `_capture` 前自己 `_motion()`。

### 5.10 驗收 checklist

- [ ] 所有 meta 畫面（主選單、牌組、收藏、聯賽、任務、商店、天賦、help、全部 confirm、toast）冇舊深藍底／`COL_PANEL` 深色 panel；背景全部係奶油漸變，panel 係 `M_CARD` + ink 框。
- [ ] 主選單 1600×900：CTA 完全可見且係唯一最大按鈕；7 個舊入口（play、collection、league、missions、shop、help、mute）＋新 deck 全部可點；頂欄顯示稱號、天賦 Lv／可用點、銀幣、寶石、聯賽段位；收藏進度卡／rail 分母用**總卡數**（32），全 32 張先顯示「已全集齊」。
- [ ] Badge：只有 missions／chests／talent 3 類；0 就唔顯示；>99 顯示 99+；任務 strip 有可領時金框＋文字；冇「銀幣夠但唔想買」類永久紅點。
- [ ] 文字對比：所有 ≤14px 字用 ink／ink2／muted（`#6f5a6b`）或淺底橙色語義用 `M_ORANGE_INK`、淺底藍字用 `M_SKY_INK`，放喺 card／cream／mint／sky／sink／disabled 上 ≥4.5:1；peach／orange／gold 上只用 ink；用工具或肉眼截圖抽查 10 個代表位置（尤其 kicker、小貼士標題、可領狀態、任務分數、規則小標、warning toast、disabled 掣字）。
- [ ] 狀態覆蓋：每個互動元素有 normal／hover／pressed／selected／disabled；disabled 可讀且點擊無效；locked 卡有鎖＋剪影＋進度；收藏卡有 ready／可解鎖／已滿星／鎖住／hover；商店有已裝備／已售罄（47）。
- [ ] 收藏主題化妝品：裝備 `theme_night`／`theme_dawn` 後背景轉淺色 wash，文字／panel 對比仍然 ≥4.5:1；無裝備時同預設一致；其他畫面唔受影響（`theme_night` 有 46；`theme_dawn` 截圖可選 P4）。
- [ ] Overlay：開 120ms 內完成；點外面唔關；Esc 分層正確；modal 關閉返 parent；開 overlay 時主選單快捷鍵唔觸發。
- [ ] 鍵盤：README 列出現有鍵位全部仍然有效；D 開牌組、Tab 切任務有效；deck 1/2/3／Enter／Esc 不變。
- [ ] UI 唔溢出：最長稱號、7 位數銀幣、最大寶箱數、各 modal 標題／內容、長 toast（24）、任務進度分數、卡牌詳情 hint／bonus 喺 1600×900 內唔撞唔切。
- [ ] `test_ui` 全綠（新舊測試）；`test_meta`、`test_sim`、`test_ai` 行為零改動全綠。
- [ ] `capture_screenshots.gd` 跑完出齊 01–47；人手檢查無半透明 mid-fade、無舊色殘留、無 hover 殘留。
- [ ] 冇新依賴、冇新 asset 檔、冇改 save format／`GameMeta` API／平衡；vector-only；`battle_view.draw_icon` 沿用。
- [ ] Idle 時唔會持續 `queue_redraw()`（hover 唔動、冇 toast 時）；只有對戰、動畫中／toast 計時中、畫面狀態有變先重畫（`_idle_scene_key()` + `_idle_was_busy`）。

---

## 6. 未解問題／風險

1. **`test_ui` 舊座標衝突**：舊測試有 `_click(main, Vector2(800,400))`；新 hero 入面 (800,400) 落入 CTA rect (392,324,440,88)。P1 要先睇清楚該測試上下文；如果係測「點空白唔觸發」，改用 (1000,300) 或 (640,580) 等非互動位，並同步更新 capture。其他固定座標（100,400；80,400 等）經檢查唔受影響。
2. **`_meta_pal` 範圍**：`GameData.COL_*` 喺局內、結算、暫停都用；映射只可以喺 meta draw path 用，唔可以改 `GameData` 常量，否則會影響局內 B-01／舊測試。逐個 `_draw_*` 換色時要 review。
3. **Overlay fade 同截圖時序**：headless 測試唔受影響（邏輯即時），但 capture 要等 ≥10 frame；如果唔想改太多 capture call，可以選擇將 fade 縮到 80ms 並等 8 frame。呢個係 P1 實作決定。
4. **主頁玩具桌插圖成本**：係 P1 最大美術工序；如果時間緊，fallback 用 4 個 faction 色圓角塔積木 + 兩條 lane 條紋 + 6 個 sparkles 嘅簡化版（仍然係原創 vector），唔好 delay CTA／rail。
5. **稱號 chip 點擊開商店**：合理但新行為；如果唔想，可以令稱號 chip 唔可點（只顯示），要喺 P1 前決定。聯賽 chip 開聯賽、天賦 chip 開天賦同理。
6. **`battle_view.draw_icon` 喺淺底對比**：卡 icon 可能本身有深色 outline；喺 cream 卡面可能太深或太花；P2 睇截圖後可加 `M_CREAM` 圓角底板或縮小 icon，唔改 icon 函數。
7. **Badge 噪音**：3 類 badge 同時出現（寶箱＋任務＋天賦）要睇落唔亂；如果太多，優先順序：任務 > 寶箱 > 天賦，或天賦 badge 改 chip 內文字「可用 3 點」唔加角標。P1 截圖 review 決定。
8. **舊 `COL_CONFIRM_*` 等常量**：保留常量（唔刪，可能有 test 引用），draw 改用新色；如果 test 檢查某 confirm 色值，先確認。
9. **商店 message 同全局 toast 位置**：`shop_message` 舊位置喺 panel 底（y=806）；建議統一改用頂部全局 toast；如果覺得遮住 modal 標題，可改 y=panel.y-24 或 keep 806。P3 決定。
10. **字體／字重**：Noto Sans TC 已用；今次唔加新字型。標題 700、內文 500 沿用 B-01。若 `_draw_string` 冇 bold 字重 fallback，沿用現有做法。
11. **未查證參考**：部分 online 來源係搜尋摘要／secondary（已於第 3 節標明），冇逐頁全文核實；所有設計決定以 B-01 規格同本 project 限制為準。
12. **Mockup 同真機差異**：mockup 用 CSS 圓點／SVG icon 示意；真機用 `_draw()` 畫，圓點用半透明圓、shadow 係硬 offset 無 blur；mockup 卡名／碎片數字為示意，真機以 profile 同現有數值為準。
