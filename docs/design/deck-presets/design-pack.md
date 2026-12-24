# Design Pack — 單人卡片 Preset（deck-presets）

> 日期：2026-12-23 ｜ 專案：line-tower-wars（v0.6.0）｜ 類型：研究 + 規格
> 狀態：設計方案（2026-12-23 已對齊 shards-progression v2），未實作。只覆蓋 `docs/design/deck-presets/`，唔改任何 production 檔。
> 配套：`brief.md`、`../shards-progression/design-pack.md`、`../shards-progression/api-and-open.md`（共用 profile v3／解鎖 helper 權威）、`../shards-progression/ui-spec-v2.md`、`mockups/deck-presets.html`（可互動 mockup）、`screenshots/02_deck.png`、`scripts/main.gd`、`scripts/meta.gd`、`scripts/game_data.gd`、`README.md`。
> Raymond 已決（2026-12-23）：單人 preset 每種 3 個（雙人只預留 UI）；「使用中」＝內容相等；v1 唔改名、唔攔截未儲存改動、唔做雙人功能。

## 0. 摘要同推薦

牌組頁（`SCREEN_DECK`）而家只有一份「出戰牌組」：玩家砌完 6 塔 + 6 怪，要撳「開始對戰（Enter）」才會寫入 `profile.json` 嘅 `deck`。想試另一套組合、或者想記住之前砌好嘅牌組，就要自己記住 12 張卡再逐張揀返；收藏頁亦唔再提供「去揀牌組」入口（Raymond 已決定），所以「保存／載入牌組」全部要喺牌組頁完成。

**推薦方向 A「底部 3-slot preset dock」**：利用牌組頁而家完全空置嘅底部 band（y=782–884，全闊 1508px），加一條同現有「開始對戰／返回」按鈕分開嘅 preset dock。dock 左邊係標題＋「單人 · 3 格」＋「雙人：未開放」預留文字；右邊橫排 3 個 440×80 slot，每個 slot 直接顯示：編號、`預設 N`、狀態（空／已存／使用中／未解鎖 N 張／損壞）、12 張卡名摘要、同對應動作掣（空：`儲存現時牌組`；已存：`載入`／`覆寫`／`清除`）。`使用中` 用「而家出戰牌組內容等於 slot 內容」即時計算，唔另存 active id（Raymond 已決）；覆寫同清除用一個 520×276 確認小窗（沿用現有 scrim 風格）。資料加入共用 `profile.json` v3（同 shards-progression 共用同一個 `version: 3`、`inventory` 由該 pack 管理；v2→v3 一次過 migration，舊檔自動補 3 個空 slot）；slot 只可以包含已解鎖卡（用正式 helper `meta.is_unlocked(cid)`），未解鎖／損壞 slot 拒絕載入但可以覆寫或清除。v1 唔做改名、唔做雙人功能、唔做載入時 unsaved-changes 攔截（Raymond 已決）。

預期效果：一眼睇到 3 套預設同邊套用緊；儲存／載入 1–2 撳完成；舊存檔零損失；改動集中喺 `main.gd` 牌組頁一組 draw／rect／click／key 函數＋`meta.gd` 新增 preset 存取，唔加 dependency、唔加 bitmap。

## 1. 現狀

### 1.1 牌組頁版面（v0.6.0 code 為準）

| 區塊 | 現時 Rect2／位置（`scripts/main.gd`） | 備註 |
|---|---|---|
| 標題／副標 | 標題中心 x=800、baseline 58、32px gold；副標 baseline 88、14px muted（L2021–2022） | 「揀選牌組」；副標提到 Q–Y 塔卡、1–6 怪獸卡 |
| 塔卡 pool（12 張） | 4 欄 × 3 行：`Rect2(24 + 108*(i%4), 152 + 122*int(i/4), 100, 116)`（L1679–1680），範圍 x 24–448、y 152–504 | 右邊留 12px 到中間 panel |
| 塔卡圖例 | x=24、y=530–616、11px（L2033–2040） | 「空／地／支援塔」、五階等 |
| 出戰牌組 panel | `Rect2(460, 148, 276, 558)`（L2041），範圍 x 460–736、y 148–706 | 6 塔 slot `Rect2(472, 196 + 30i, 252, 27)`；6 怪 `Rect2(472, 402 + 30i, 252, 27)`（L1687–1692）；計數 baseline 606；提示 630／650／670 |
| 怪獸卡 pool（20 張） | 5 欄 × 4 行：`Rect2(792 + 150*(i%5), 148 + 140*int(i/5), 140, 132)`（L1683–1684），範圍 x 792–1532、y 148–688 | 最後一列 bottom 688 |
| 底部按鈕 | 返回 `Rect2(540, 722, 130, 48)`；開始對戰 `Rect2(690, 722, 230, 48)`（L1695–1700） | bottom 770 |
| **底部空位** | **y=770–900 全闊（x 0–1600）完全空置**，只畫背景 motes | 高 130px；扣 12px gap + 16px 底邊，可放 102px dock |
| 左下空位 | x 24–448、y 624–706（高 ~82px） | 太矮，唔夠放 slot 摘要＋按鈕 |

### 1.2 資料流同存檔

- `_open_deck()`（L295–304）：`meta.get_deck()` → 填入 `deck_towers`、`deck_monsters`（工作陣列，順序即 Q–Y／1–6 次序）。
- `_toggle_deck_card()`（L339–350）：卡池 click 加入（上限 6）／移除；已選列 click 直接 `remove_at(i)`。
- `_confirm_deck()`（L353–363）：要 6+6；`meta.set_deck()` 寫入 `deck` 並 `save_profile()`；成功即 `_start_match()`。
- 返回（`Esc`／返回掣）唔存檔，改動直接丟棄；重新入牌組頁會由 `meta.deck` 重新載入。呢個「只有開始對戰才寫入 deck」行為要保留。
- `profile.json`（`scripts/meta.gd`）：v0.6 `PROFILE_VERSION := 2`，欄位 `version / inventory / deck / tutorial_seen / muted`；`normalize_deck()` 過濾未知 id、去重、必須 6+6 否則 fallback 去 `DEFAULT_TOWER_DECK` / `DEFAULT_MONSTER_DECK`（L62–82）；`save_profile()` 原子寫入 `.tmp → .bak → 主檔`，讀檔失敗自動試 `.bak`（L121–174）。
- 新 v3（shards-progression 定稿）：`version / inventory / universal_shards / chests / deck / presets / tutorial_seen / muted`；`inventory.cards[cid] = {unlocked, stars, shards}`。本 pack 只加 `presets`；`inventory`／`universal_shards`／`chests` 由 shards-progression 定義（見 `../shards-progression/api-and-open.md` §3–4）。**共用同一個 `version: 3`**：`meta.gd` 一次過做 v2→v3 migration，唔可以先後兩次升版本。
- `deck` 現時係唯一嘅已存牌組；`meta.new_match_options()` 將 `deck` 同星級帶入對局（L307–319）。
- 收藏頁：v0.6 全部 32 張卡開局已 1★、無「未解鎖」概念；shards-progression v2 改為新檔只解鎖 12 張（`arrow / frost / watcher / venom / cannon / tesla` ＋ `grunt / runner / mossling / shield / shade / ram`＝剛好等於 `DEFAULT_TOWER_DECK`／`DEFAULT_MONSTER_DECK`），其餘 20 張用各自碎片解鎖。解鎖查詢用 `meta.is_unlocked(cid)`（正式名，見 §5.4）。

### 1.3 問題／機會

1. **冇位記住多套牌組**：而家只有一個 `deck`，唯一「儲存」方式係開始對戰。
2. **底部 130px 浪費**：y 770–900 全空，正適合放一條唔干擾現有 6+6 流程嘅 preset dock。
3. **新解鎖系統帶嚟新問題**：如果未來卡池加卡或舊存檔有未解鎖卡，牌組頁同 preset 要有明確規則，唔可以靜靜雞用咗未解鎖卡。
4. **收藏頁冇咗「去揀牌組」**（Raymond 決定），所以牌組頁要有齊保存／載入／清除能力。

### 1.4 約束同假設

- 1600×900、Godot 4.8、`_draw()` 自訂向量 UI、Noto Sans TC；唔加 dependency、唔加新 bitmap／音效。
- 保留現有牌組流程：6+6、點卡加入／移除、已選列移除、Q–Y／1–6 次序、`開始對戰（Enter）`、`返回（Esc）`、`set_deck` 於開始對戰時寫入。
- 3 個 **單人** preset slot；雙人只預留 schema＋介面標示，唔實作功能。
- preset 只可包含已解鎖卡；「已解鎖」經正式 helper `meta.is_unlocked(cid)` 查詢（見 §5.4）。shards-progression 已定稿，一齊實作，唔需要過渡 fallback；新檔初始 12 張已解鎖＝默認牌組 12 張，所以新檔即刻可以儲存 preset。
- 假設玩家用滑鼠＋鍵盤；slot 內所有動作可以用滑鼠完成，鍵盤只支援載入同確認窗。
- 不改任何卡牌數值、卡池、星級或寶箱規則；slot 只存卡 id 同次序，唔存星級（星級永遠跟收藏即時同步，同現有 `deck` 一樣）。
- 動效盡量用現有 `anim_time`；如果成本高接受即時切換（fallback 見 §5.3）。

## 2. 參考案例

**查證說明（2026-12-23）**：用 WebSearch 搵到以下來源；WebFetch 對 `support.supercell.com`、`www.georgeqle.com` 都被安全政策擋回「Unable to verify if domain ... is safe to fetch」，未能全文核實。表內內容係搜尋結果摘要（＋少量內部知識），每行標明查證狀態。**全部只作 UI pattern 風格參考；成品必須原創，唔可以抄任何商業素材、角色、名字、logo、版面像素、文案或音效。**

| 來源（URL / 作品） | 類型 | 借鑒乜 | 唔好抄乜 | 查證 |
|---|---|---|---|---|
| Clash Royale 官方支援「Cards & Decks」<br>`https://support.supercell.com/clash-royale/en/articles/cards-and-decks-6.html` | 手機卡牌對戰支援文件 | **每種模式有自己一套已存牌組**（1v1／2v2 分開，每模式多個 slot）；slot 數固定、位置記憶 | 課金／解鎖 slot、進化／英雄 slot 機制、商業美術；佢冇自訂名，我們 v1 同樣用固定 `預設 N` | 搜尋摘要，WebFetch 被擋，未全文核實 |
| phase-rs DeckBuilder（React）+ tests<br>`https://github.com/phase-rs/phase/blob/main/client/src/components/deck-builder/DeckBuilder.tsx` | 開源 deck builder | **覆寫／載入前確認**、`pendingAction` 延後執行；儲存成功要 toast；「改名 existing deck 係改名唔係複製」 | React 實作、`beforeunload`、完整 save-conflict 三方合併（對我哋太重） | 搜尋摘要，未讀完整檔 |
| physarum「feat(slots): slot-grid library affordances + slot-picker save」<br>`https://git.jkaindl.de/jkaindl/physarum/commit/6f584b353213fc5d3c49c2369b0d2828efb80ad8` | 開源 app 更新 | 已用 slot 顯示 **名稱＋摘要 preview**；**覆寫前 confirm**；空 slot 一撳即填；**current slot 有外框** | SwiftUI 實作、24-slot grid（我哋只要 3 格） | 搜尋摘要，未讀完整 diff |
| Zeridor wiki「Колоды」<br>`https://zeridor.online/wiki/index.php?slug=decks` | 遊戲 wiki | 固定 slot 有 **active 標記（⭐）**；明確 Save／Load／Overwrite／Delete 四個動作；載入時驗證失蹤／佔用卡 | 俄文遊戲內容、partial load「缺卡就唔加入」（我哋揀拒絕載入，見 §5.5） | 搜尋摘要，未全文核實 |
| Lua UI save-slot picker `M.slots`<br>`https://modulus.isonomia.net/cosimo.cgi/artifact/ed4fb8d0a6ac2367` | 開源 UI 元件 | Empty 狀態寫明「No save yet」；列表式 slot 有 Load／Continue 同 in-use badge | 現代碼；唔好將空狀態做成好似有內容 | 搜尋摘要，未全文核實 |
| gskillpacks deck-creation user-flow map<br>`https://www.georgeqle.com/brain/agentic-skills/history/2026-06-10/192601/user-flow-map-deck-creation.html` | UX flow 規格 | **destructive 動作要確認**；狀態分類 empty／partial／complete／stale-data；按鈕 disabled 都要有解釋 | 網站框架、佢嘅流程圖；我哋 1600×900 固定版面用唔到 | 搜尋摘要，WebFetch 被擋，未全文核實 |

**歸納（我哋用嘅 pattern）**

1. **每種模式一套獨立 slot，固定數量、固定位置**（Clash Royale）：所以 schema 分 `single`／`double`，UI 只顯示單人 3 格，雙人只留文字。
2. **slot 一眼睇到內容同狀態**（physarum、Lua picker）：已存 slot 要顯示 6 塔 + 6 怪的摘要，唔好只寫「預設 1」；active／使用中要有清楚 badge。
3. **覆寫同清除一定要確認**（physarum、phase-rs、gskillpacks）；空 slot 儲存唔需要確認。
4. **損壞／未解鎖係獨立狀態，唔好靜靜當空**（gskillpacks stale-data）：保留原資料、清楚講原因、提供覆寫／清除出路。
5. **唔好照搬商業遊戲嘅貨幣化 slot、多人模式切換、雲同步**：我哋係單機、3 格、固定 1600×900、flat 向量深藍風格。

## 3. 方向比較

| 方向 | 概念 | 優點 | 成本 | 風險 | 原創性 | 契合度 |
|---|---|---|---|---|---|---|
| **A. 底部 3-slot dock**（推薦） | 利用 y=782–884 空 band 放 1508×102 dock：左標題欄＋右 3 個 440×80 slot；每個 slot 自帶摘要＋狀態＋載入／覆寫／清除掣；覆寫／清除用確認小窗 | 一眼睇晒 3 格同使用中狀態；零遮擋現有 6+6 流程；抄寫／載入 1 撳（鍵盤 1–3）；改動集中；符合「底部有空間」 | **低–中**：`main.gd` 加 dock draw、slot state helper、click/key、confirm overlay；`meta.gd` 加 presets 存取＋version 3；現有 rect 全部唔郁 | 低：slot 高 80px 內 3 行字（名／摘要／按鈕）字級要控制；確認窗要記住關閉次序 | 中：3-slot dock 係常見 pattern，但「固定 3 格＋使用中=內容相等＋五態（空／已存／使用中／未解鎖／損壞）＋雙人預留」係為本專案度身 | **高（5/5）**：貼 1600×900、現有 `_draw()`、現有深藍金配色、現有 save 流程 |
| **B. 出戰牌組 panel 內 tabs** | 喺 276px 闊嘅「你嘅出戰牌組」panel 頂加 3 個 tab，點 tab 切換顯示邊個 slot 嘅 6+6 | 唔需要新 dock；同「出戰牌組」概念最貼 | **中**：panel 闊 276，放唔落 6 塔＋6 怪摘要同 4 個動作掣；要另開 popup 做儲存／覆寫／清除；tab 文字（預設 1/2/3）已經佔半行；要壓縮現有 slot 高 27px 或改 panel 高 558 | 中：panel 內 slot 只剩 252 闊，摘要要截到幾乎睇唔到；玩家要逐個 tab 點入去先知有乜；同覆寫確認流程都要額外 popup | 中：tab 式牌組切換常見，但塞入窄 panel 變成資訊密度災難 | 中（3/5）：貼近 panel 但空間唔夠，反而令現有出戰牌組更亂 |
| **C. 「牌組預設」按鈕 + modal drawer** | 牌組頁加一個 `牌組預設` 掣，打開 860×560 modal，入面 3 個大 slot（可顯示完整 6+6 卡名、時間等）＋所有操作 | 現有版面零改動；modal 空間大，將來加改名、雙人、更多格都易；風險最低 | **中**：要多一套 modal draw／click／key；入面重複「出戰牌組」展示；玩家要記住有呢個掣；唔符合「一眼睇到 preset」 | 低–中：多一層 modal，流程變長；「下次開 game 直接揀返」多 1 撳；modal 內同背景 deck 關係要小心處理 | 中：常見 drawer pattern，但 3 格 preset 唔值一個全 modal | 中（3.5/5）：安全但唔夠直接；可作為 B 之後嘅 fallback |

**一句總結**

- **A 底部 dock**：善用空 band、最直接、資訊量剛好；推薦。
- **B panel tabs**：省位但 276px 太窄，令摘要同按鈕都放唔落。
- **C modal drawer**：唔改現有版面、擴展性最好，但多一層、可發現性差；如果之後要加改名／雙人／10 格，可以回頭考慮。

## 4. 推薦同理由

**揀 A「底部 3-slot preset dock」。**

1. **空間現成**：y 782–884 完全空置，dock 同現有「開始對戰／返回」按鈕（bottom 770）有 12px 分隔，唔搶綠色主 CTA。
2. **一眼睇晒**：3 個 slot 同屏，每格有名稱、狀態 badge、12 卡摘要；`使用中` 即時比較 `deck_towers`／`deck_monsters`，唔會出現「active id 同實際牌組唔同步」嘅 bug。
3. **保留現有流程**：`_open_deck()`、`_toggle_deck_card()`、`_confirm_deck()`、`set_deck()` 一行都唔使改語意；`開始對戰` 依然係唯一寫入 `deck` 嘅位置。
4. **配合新解鎖系統**：加卡入口同載入入口都經同一個「已解鎖」查詢；slot 五態清楚分開「未解鎖」同「損壞」，唔會靜靜載入有問題嘅牌組。
5. **改動面細**：`main.gd` 只加牌組頁尾部 draw／rect／click 同一個 confirm overlay；`meta.gd` 加 preset 存取 + version 3 migration；無新 asset。
6. **原創性**：唔靠新插畫，靠固定 3 格、狀態語言（金／綠／橙／紅）、卡名摘要同確認小窗；配色沿用現有 `GameData.COL_*` 同 collection-redesign 的 token。

**乜情況下揀 C**：如果之後要求自訂 slot 名（要文字輸入 overlay）、雙人各自 3 格、或 slot 加到 6–10 格，底部 dock 會塞爆，到時應改成 modal drawer 或獨立「牌組管理」畫面；A 嘅 slot state、schema、confirm 邏輯可以原封搬過去。

**今次唔做（non-goals）**：改名／自訂名、雙人功能、載入前 unsaved-changes 攔截、自動推薦牌組、牌組分享代碼、slot 拖曳排序、slot 自動存檔、收藏頁入口、新 bitmap／音效、改任何卡牌數值。

## 5. 實作規格

> 全部座標係 1600×900 全域 pixel。沿用現有 helper：`_panel()`、`_text()`、`_text_center()`、`_text_center_in()`、`_text_right()`、`_text_w()`、`_fit_text()`、`_button()`（新掣有自己狀態色，見 §5.2.2）。圓角 0、唔用漸層／模糊陰影，同現有 flat 面板一致。以下「現有」指 v0.6.0 code。

### 5.1 版面／流程

#### 5.1.1 全域版面（1600×900）

```
┌────────────────────────────────────────────────────────────────────────────┐ 0
│                              揀選牌組                                       │ 58
│            揀 6 座塔 + 6 隻怪獸（20 隻五階怪可選）…                          │ 88
│ 塔（Q–Y · 12 張）             ┌──────────────┐     怪獸（1–6 · 20 張）      │ 140–148
│ ┌───┐┌───┐┌───┐┌───┐          │ 你嘅出戰牌組 │   ┌────┐┌────┐┌────┐┌────┐┌────┐│
│ │   ││   ││   ││   │          │  塔 6 slots  │   │    ││    ││    ││    ││    ││
│ └───┘└───┘└───┘└───┘          │  怪 6 slots  │   └────┘└────┘└────┘└────┘└────┘│
│ …3 行 12 張（x24–448）         │ 計數＋提示   │   …4 行 20 張（x792–1532）      │
│ 圖例（y530–616）               └──────────────┘   (y148–706)                  │
│                        [返回（Esc）] [開始對戰（Enter）]                      │ 722–770
├────────────────────────────────────────────────────────────────────────────┤ 782
│ 牌組預設   ┌─1 預設 1 ────── 使用中 ┐ ┌─2 預設 2 ─────── 已存 ┐ ┌─3 預設 3 ── 空 ┐│
│ 單人·3格   │ 塔… ｜ 怪…               │ │ 塔… ｜ 怪…            │ │（空）未儲存牌組   ││
│ 雙人:未開放│ [載入][覆寫][清除]        │ │ [載入][覆寫][清除]    │ │ [儲存現時牌組]    ││
│ 1–3 載入   └───────────────────────────┘ └───────────────────────┘ └──────────────────┘│
└────────────────────────────────────────────────────────────────────────────┘ 900
```

**新元素 Rect2 總表**

| 元素 | Rect2 | 備註 |
|---|---|---|
| Preset dock 外框 | `Rect2(24, 782, 1508, 102)` | x 24–1532（同牌組頁最左、最右內容對齊）；y 782–884；距按鈕 bottom 770 有 12px；距畫面底 16px |
| 左標題欄 | x=40–180、y 796–872 | 4 行文字，見下 |
| Slot（i=0,1,2） | `Rect2(192 + 450*i, 792, 440, 80)` | x：192–632、642–1082、1092–1532；gap 10；dock 內上 10、下 12、右 0 |
| Slot index chip | `Rect2(slot.x + 10, slot.y + 7, 22, 22)` | `1`／`2`／`3` |
| Slot 名 | x = slot.x + 40、baseline slot.y + 23 | `預設 1`／`預設 2`／`預設 3`，14px |
| Slot 狀態 badge／文字 | 右對齊 slot.x + 430、baseline slot.y + 23 | 使用中 pill：`Rect2(slot.x + 352, slot.y + 8, 78, 20)` |
| Slot 摘要行 | x = slot.x + 10、baseline slot.y + 42 | 11px，`_fit_text(..., 420, 11)` |
| Slot 按鈕列 | y = slot.y + 48、高 26、bottom slot.y + 74（slot 底 80 留 6px） | 見下 |
| 空 slot `儲存現時牌組` | `Rect2(slot.x + 10, slot.y + 48, 140, 26)` | 只喺空 slot 出現 |
| 已存／使用中／未解鎖／損壞：`載入` | `Rect2(slot.x + 10, slot.y + 48, 84, 26)` | — |
| `覆寫` | `Rect2(slot.x + 102, slot.y + 48, 76, 26)` | — |
| `清除` | `Rect2(slot.x + 186, slot.y + 48, 64, 26)` | ghost 樣式 |
| 確認 overlay panel | `Rect2(540, 312, 520, 276)` | 置中 x=800；scrim 全畫面 |
| 確認掣列 | 取消 `Rect2(640, 508, 140, 44)`；確認 `Rect2(800, 508, 160, 44)` | y 508–552；中心 800 |

**Dock 左標題欄文字**

| 內容 | 位置 | 字級／顏色 |
|---|---|---|
| `牌組預設` | x=40、baseline 812 | 14px `#ffd166` |
| `單人 · 3 格` | x=40、baseline 832 | 11px `#a9b6cf` |
| `雙人：未開放` | x=40、baseline 850 | 10px `#8794ad`（disabled 視覺；純文字，唔可撳） |
| `1–3 載入` | x=40、baseline 868 | 10px `#8a97b3`（鍵盤提示） |

- Dock 外框：fill `#101828`、border 1px `#2c3b5e`（同 collection dock 一致）。
- 雙人只保留呢行文字（＋schema `double` 3 個 null，見 §5.4），**唔畫雙人 slot、唔收 click、唔收快捷鍵**。

#### 5.1.2 Slot anatomy 同五種狀態

Slot 外觀：fill `#131b2e`、border 1px `#2c3b5e`；hover（滑鼠喺 slot rect 內）fill `#1c2942`、border `#4c8fd6`（除非係使用中，見下）。空 slot：fill `#0f1626`、border 1px `#2c3b5e`。Index chip：fill `#1c2942`、border 1px `#2c3b5e`、數字 12px `#ffd166` 置中（baseline slot.y + 23）。Slot 名 14px `#e8edf7`。

**摘要行格式**（`_fit_text(..., 420, 11)`）：
- 空：`（空）仲未儲存牌組`，顏色 `#8a97b3`。
- 結構有效（已存／使用中／未解鎖）：`塔 箭塔・砲塔・冰塔・哨塔・電塔・毒塔 ｜ 怪 小兵・疾行・苔蘚怪・盾衛・幽影・破城`；12 個名跟 slot 儲存次序；顏色 `#a9b6cf`。如果太長，`_fit_text` 截尾加 `…`（優先保住「塔」同開頭卡名）。
- 損壞：`內容無效（無法載入）`，顏色 `#ff6b6b`。

| 狀態 | 判定條件 | 狀態顯示 | 摘要 | 按鈕（左→右） | 整格 border |
|---|---|---|---|---|---|
| **空** | slot == null | 右字 `空`，11px `#8a97b3` | `（空）仲未儲存牌組` | `儲存現時牌組`（enabled 條件見下） | 1px `#2c3b5e`；fill `#0f1626` |
| **已存** | 結構有效、12 張全部已解鎖、**而家出戰牌組唔等於 slot** | 右字 `已存`，11px `#8a97b3` | 12 卡摘要 | `載入`（藍 enabled）／`覆寫`（中性 enabled）／`清除`（ghost enabled） | 1px `#2c3b5e` |
| **使用中** | 結構有效、全部已解鎖、`slot.tower_cards == deck_towers and slot.monster_cards == deck_monsters`（順序敏感） | 綠色 pill：fill `#12261f`、border 1px `#2f7d4f`、文字 `使用中` 11px `#7ee787` 置中（pill x = slot.x+352、y = slot.y+8、78×20） | 12 卡摘要（名字可保持 `#a9b6cf`） | `載入`（disabled 視覺）／`覆寫`（中性 enabled）／`清除`（ghost enabled） | **2px `#2f7d4f`**（hover 唔轉藍框，只換 fill） |
| **未解鎖** | 結構有效、但有 ≥1 張卡 `not meta.is_unlocked(id)` | 右字 `未解鎖 %d 張`，11px `#f6a04d`（%d = 鎖定卡數） | 12 卡摘要（照顯示，唔隱藏卡名） | `載入`（disabled 視覺）／`覆寫`（中性 enabled）／`清除`（ghost enabled） | 1px `#2c3b5e` |
| **損壞** | slot 唔係 null，但結構無效：唔係 Dictionary、tower/monster 唔係 array、張數 ≠ 6、有重複、有唔屬於 `GameData.TOWER_ORDER`／`MONSTER_ORDER` 嘅 id、或含非字串項 | 右字 `損壞`，11px `#ff6b6b` | `內容無效（無法載入）` `#ff6b6b` | `載入`（disabled 視覺）／`覆寫`（中性 enabled）／`清除`（ghost enabled） | 1px `#2c3b5e` |

**按鈕 enabled／disabled 規則**

- `儲存現時牌組`（空 slot）：enabled 條件 = 而家 `deck_towers.size() == 6 and deck_monsters.size() == 6` **而且** 12 張全部已解鎖（正常情況由 grid 已擋，呢度係防守）。disabled 仍然收到 click → toast `要揀齊 6 座塔 + 6 隻怪獸先儲存到` ＋ `sfx.play("error")`。
- `載入`：
  - 已存 → enabled；click 立即載入（見 §5.1.4 流程）。
  - 使用中 → disabled 視覺；click → toast `呢個 preset 已經係你而家嘅出戰牌組`（中性色 `COL_MUTED`，唔用 error sfx，用 click）。
  - 未解鎖 → disabled 視覺；click → toast 列名（見 §5.6）＋ error sfx。
  - 損壞 → disabled 視覺；click → toast `「預設 %d」已損壞，無法載入；可以覆寫或清除` ＋ error sfx。
- `覆寫`（已存／使用中／未解鎖／損壞）：enabled 條件 = 而家牌組 6+6 齊＋全部已解鎖；唔齊 → disabled 視覺，click → 同「儲存」嘅 toast。
  - 如果 slot 內容 **同而家牌組完全一樣**（即使用中狀態）→ click 唔開確認窗，直接 toast `呢個 preset 同而家嘅牌組一樣，唔使覆寫`（中性色、click sfx）。
  - 其他情況 → 開確認 overlay（§5.1.3）。
- `清除`：永遠 enabled；click → 開確認 overlay。

**「使用中」係即時計算、唔持久化**：
- 冇 `active_preset_id` 欄位。每次 draw／click 用 `_preset_slot_state(i)` 計。
- 兩格內容相同 → 兩格都顯示使用中（容許重複 preset）。
- 玩家改任何一張卡 → 使用中即刻消失，該 slot 變「已存」。
- 儲存現時牌組入空 slot 後 → 該 slot 即刻變「使用中」。
- 載入 preset → 被載入嗰格變「使用中」，之前使用中嗰格（如果唔同內容）變「已存」。
- 清掉使用中嘅 slot → slot 變空；而家出戰牌組不變（變成冇任何 slot 使用中）。

#### 5.1.3 確認 overlay（`overlay = "deck_preset_confirm"`）

觸發：`覆寫`（內容唔同）或 `清除`。只影響一個 slot；用兩個 state 變數記住：`preset_confirm_action`（`"overwrite"`／`"clear"`）、`preset_confirm_index`（0..2）。

- Scrim：全畫面 `Color(0.015, 0.025, 0.06, 0.8)`（同 card_detail 一致）。
- Panel：`Rect2(540, 312, 520, 276)`；fill `#131b2e`、border 2px `#2c3b5e`；頂 4px accent bar `Rect2(540, 312, 520, 4)` fill `#ff6b6b`（destructive 提示）。
- 內容（全部水平置中 x=800）：

| 元素 | baseline／位置 | 文案／樣式 |
|---|---|---|
| 標題 | baseline 360 | overwrite：`覆寫「預設 %d」？`；clear：`清除「預設 %d」？`；22px `#e8edf7` |
| 說明第 1 行 | baseline 398 | overwrite：`會用而家嘅 6 塔 + 6 怪覆蓋原本儲存內容。`；clear：`會刪除呢個 preset 儲存嘅 6 塔 + 6 怪。`；14px `#cfd8ea` |
| 補充行 | baseline 426，`_fit_text(..., 456, 12)` | overwrite：`原本：塔 箭塔・砲塔・… ｜ 怪 小兵・疾行・…`（舊 slot 摘要）；clear：`而家嘅出戰牌組唔受影響。`；12px `#a9b6cf` |
| 警告 | baseline 452 | `呢個動作無法復原。`；12px `#ff6b6b` |
| 分隔線 | y=472、x 560–1040 | 1px `#2c3b5e` |
| 取消掣 | `Rect2(640, 508, 140, 44)` | `取消（Esc）`，14px；fill `#3a4358`、border 1px `#5a6888`、text `#e8edf7`；hover `#4a5570`；pressed `#2f374a` |
| 確認掣 | `Rect2(800, 508, 160, 44)` | overwrite：`覆寫`；clear：`清除`；15px；fill `#8c3542`、border 1.5px `#ff8f8f`、text `#ffffff`；hover `#a34252`；pressed `#6e2833` |
| 鍵盤提示 | baseline 574 | `Esc 取消 · Enter 確認`，11px `#8a97b3` |

- 關閉方式：`取消` 掣、`Esc`、點 panel 外背景（scrim）→ 關 overlay、清 `preset_confirm_action/index`、sfx click，唔改任何資料。
- 確認方式：確認掣或 `Enter`／`KP_Enter` → 執行：
  - overwrite：`meta.save_preset(i, deck_towers, deck_monsters)`；成功 → `deck_presets[i]` 更新、關 overlay、toast `已覆寫「預設 %d」`（`COL_GOOD` 或 `COL_TEXT`）、sfx click；失敗 → 保持 overlay 關閉？**規格：關 overlay、toast `寫入存檔失敗，請再試一次`（`COL_BAD`）、error sfx**，slot 維持舊內容（`meta` 負責 rollback）。
  - clear：`meta.clear_preset(i)`；成功 → `deck_presets[i] = null`、關 overlay、toast `已清除「預設 %d」`（`COL_GOOD`／`COL_TEXT`）；失敗 → 關 overlay、toast `清除失敗，請再試一次`（`COL_BAD`）。
- Overlay 開住時：底層 slot／卡牌唔收 click；Enter 唔會開始對戰；Esc 唔會返主選單；`1–3` 唔會載入；只有 `M`（全域靜音）照常。
- 如果打開 overlay 後資料有變（正常唔會，因背景被鎖）→ 確認時 `meta.save_preset` 會再驗證一次；失敗照上面 toast。

#### 5.1.4 載入 preset 流程

1. 玩家撳已存 slot 嘅 `載入`，或撳鍵盤 `1`／`2`／`3`（對應 slot 0／1／2）。
2. 先 check state：
   - `empty` → toast `「預設 %d」係空嘅，未儲存牌組`（`COL_MUTED`）＋ error sfx；唔改牌組。
   - `corrupt` → 見上 toast。
   - `locked` → 見上 toast（列最多 3 個名）。
   - `in_use` → toast `呢個 preset 已經係你而家嘅出戰牌組`；唔改牌組。
   - `saved` → 繼續。
3. 直接取代工作陣列（**冇確認窗**，v1 決定）：
   - `deck_towers = slot.tower_cards.duplicate()`
   - `deck_monsters = slot.monster_cards.duplicate()`
   - 次序跟 slot 儲存次序（即原本 Q–Y／1–6 次序）。
4. sfx click；toast `已載入「預設 %d」 · 開始對戰時會寫入存檔`（`COL_GOOD` 或 `COL_TEXT`）。
5. 唔會即時寫 `meta.deck`；玩家撳 `開始對戰（Enter）` 時 `_confirm_deck()` → `meta.set_deck()` 照現有流程寫入 `deck` 並開局；返回（Esc）就照現有流程丟棄改動。
6. Draw 下一 frame 自動重算：被載入嗰格變 `使用中`，其他格按內容比較更新。
7. 玩家而家牌組唔齊 6+6（例如 5+6）都照可以撳 `載入`：直接變成完整 6+6，冇警告（載入本身就係「用 slot 完整內容取代」）。

#### 5.1.5 牌組 grid 未解鎖卡（配合 shards-progression）

- `_draw_deck_card()` 加一個 locked 判斷（經 `meta.is_unlocked(card_id)`）。
- Locked 卡外觀：卡內容照畫（icon、名、價、星級等），但上面疊一層 `draw_rect(rect, Color(0.04, 0.06, 0.10, 0.62))`；border 改 1px `#22304a`；卡底加一條 18px 高 bar `Rect2(rect.x + 2, rect.y + rect.h - 20, rect.w - 4, 18)` fill `#0b1020`（alpha 0.9）；bar 中間畫 `未解鎖`，11px `#f6a04d`，baseline = `rect.y + rect.h - 7`。
- Locked 卡唔可以 selected（`deck_towers.has`／`deck_monsters.has` 一定 false，因為 toggle 會擋）；hover 唔變光、唔顯示選中紅條。
- Click locked 卡（包括已選列位置唔可能發生）→ toast `「%s」未解鎖，去卡牌收藏解鎖先可以放入牌組`（`COL_WARN` 或 `COL_BAD`）＋ error sfx；唔加入牌組。
- `_toggle_deck_card()` 開頭加：如果 `kind` 對應嘅 `card_id` 未解鎖 → 同上 toast、return，唔理會目前數量。
- `_open_deck()`：由 `meta.get_deck()` 載入後，過濾走未解鎖卡（保持次序）：
  ```
  removed = 0
  deck_towers = deck_towers.filter(func(id): return meta.is_unlocked(id)) ; removed += ...
  deck_monsters = ... ; removed += ...
  if removed > 0: _toast("出戰牌組有 %d 張卡未解鎖，已暫時移走" % removed, GameData.COL_WARN)
  ```
  呢個情況只會喺舊存檔／卡池或解鎖狀態改動後出現；唔會改寫 `meta.deck`，直到玩家重新 `開始對戰`。
- `meta.is_unlocked(cid)` 由 shards-progression 實作（正式名，`inventory.cards[cid].unlocked`；未知 id `false`）。本 pack 同 shards-progression 一齊實作，唔需要「未實作 → return true」過渡分支；若分開落地，`GameMeta` 暫時寫 `func is_unlocked(cid: String) -> bool: return true`，UI 一律經呢個 wrapper，唔好硬寫 `true`。
- 解鎖只影響「可唔可以放入牌組／preset」；`_open_deck()` 嘅過濾只係防守（新檔初始 12 張已解鎖＝默認牌組，v2 舊檔全部 32 張已解鎖），正常情況下移除 0 張。

#### 5.1.6 主要流程

1. **入牌組頁**：主選單 → 開始對戰 → `_open_deck()`；載入 `meta.get_deck()`、過濾未解鎖（如有）、`deck_presets = meta.get_presets("single")`（3 格）；清 confirm state；screen = `SCREEN_DECK`。外觀同現有完全一樣，只多底部 dock。
2. **砌牌**：照現有（點卡加入／移除、已選列移除）；未解鎖卡不可加入。每次改動下一 frame 自動重算 slot 使用中狀態。
3. **儲存到空 slot**：
   - 6+6 齊：撳空 slot `儲存現時牌組` → `meta.save_preset(i, deck_towers, deck_monsters)`；成功 → `deck_presets[i]` 更新、slot 即時變 `使用中`、toast `已儲存到「預設 %d」`、sfx click。
   - 未齊：掣係 disabled 視覺；撳 → toast `要揀齊 6 座塔 + 6 隻怪獸先儲存到` ＋ error sfx。
4. **覆寫已存 slot**：撳 `覆寫` → （如果內容完全一樣：toast 唔使覆寫）→ 確認 overlay → `Enter`／`覆寫` → `meta.save_preset`；成功 → slot 變 `使用中`、toast `已覆寫「預設 %d」`；`Esc`／`取消` → 返回、冇改動。
5. **載入**：撳 `載入` 或 `1–3` → 見 §5.1.4；工作陣列換成 slot 內容；toast 提示開始對戰才寫檔。
6. **清除**：撳 `清除` → 確認 overlay → `Enter`／`清除` → `meta.clear_preset(i)`；slot 變空；出戰牌組不變；toast `已清除「預設 %d」`。
7. **開始對戰**：照現有 `Enter`／綠色掣 → `_confirm_deck()` → `meta.set_deck()`（會驗證 6+6＋已解鎖）→ `_start_match()`。Preset 本身唔受影響；下一次入牌組頁，同 `meta.deck` 內容一樣嘅 slot 會顯示 `使用中`。
8. **返回**：照現有 `Esc`／返回掣 → `screen = SCREEN_MENU`（先關 confirm overlay，如開住）。冇儲存嘅牌組改動照現有行為丟棄；已寫入嘅 preset 保留。
9. **重開遊戲**：`meta.load_profile()` 讀 `presets`；入牌組頁 3 格照顯示；`meta.deck` 同某 slot 內容一樣 → 該 slot `使用中`。

#### 5.1.7 滑鼠命中次序同鍵盤

**Click 次序（`_click_deck(pos)`；`overlay != ""` 已經喺 `_on_click` 轉去 `_click_overlay`）**

1. `_deck_back_rect()` → 返主選單（現有）
2. `_deck_confirm_rect()` → `_confirm_deck()`（現有）
3. Tower pool i=0..11（現有）；Monster pool i=0..19（現有）
4. Chosen tower／monster slots i=0..5（現有）
5. **Preset dock** i=0..2：
   - state = `_preset_slot_state(i)`
   - 如果 state == empty：check `_deck_preset_save_rect(i)`（= `Rect2(192+450i+10, 792+48, 140, 26)`）→ 跑儲存邏輯（enabled 定 disabled 都處理，disabled 出 toast）。
   - 否則：check `_deck_preset_load_rect(i)` → 載入邏輯；再 check `_deck_preset_overwrite_rect(i)` → 覆寫邏輯；再 check `_deck_preset_clear_rect(i)` → 開 clear 確認。
   - slot 空白位 click → no-op（唔會誤載入）。
6. 其他位置 → no-op。

**Overlay click（`_click_overlay(pos)` 加 case `"deck_preset_confirm"`）**
- `_deck_preset_confirm_cancel_rect()` → 取消（關 overlay、清 state、sfx click）。
- `_deck_preset_confirm_ok_rect()` → 執行 overwrite／clear（見 §5.1.3）。
- 點 panel 外（`not _deck_preset_confirm_panel_rect().has_point(pos)`）→ 取消。
- 其他位置 no-op。

**鍵盤（`_handle_deck_key(key)`）**
- 無 overlay：
  - `Enter`／`KP_Enter` → `_confirm_deck()`（現有）。
  - `Esc` → 返主選單（現有）。
  - `KEY_1`／`KEY_2`／`KEY_3`（主鍵盤同 KP？用 `KEY_1`..`KEY_3`，同 `GameData.SUMMON_KEYCODES` 一致做法；KP_1..3 可一併接受）→ 呼叫對應 slot（index 0／1／2）嘅載入邏輯（同撳 `載入` 一樣，包括空／使用中／未解鎖／損壞嘅 toast）。
  - 其他鍵不變。
- Overlay `"deck_preset_confirm"`（`_handle_overlay_key` 加 case）：
  - `Enter`／`KP_Enter` → 確認（同撳確認掣）。
  - `Esc` → 取消。
  - 其他鍵（包括 `1–3`）忽略；`M` 由 `_handle_key` 最前面處理，照常靜音。
- 唔設定「鍵盤儲存／覆寫／清除」：避免誤按破壞存檔；v1 呢三個動作只接受滑鼠（confirm 窗可用 Enter 確認，係 second step）。

**新增 helper 命名建議（實作自由，保持單一來源）**
- Rects：`_deck_preset_dock_rect()`、`_deck_preset_slot_rect(i)`、`_deck_preset_save_rect(i)`、`_deck_preset_load_rect(i)`、`_deck_preset_overwrite_rect(i)`、`_deck_preset_clear_rect(i)`、`_deck_preset_confirm_panel_rect()`、`_deck_preset_confirm_cancel_rect()`、`_deck_preset_confirm_ok_rect()`。
- State：`deck_presets: Array`（3 格 copy；null 或 dict）、`preset_confirm_action: String`、`preset_confirm_index: int`、`overlay` 加 `"deck_preset_confirm"`。
- Logic：`_preset_slot_state(i) -> Dictionary`（回 `state`／`locked`／`tower_cards`／`monster_cards`／`summary`）、`_preset_summary(slot) -> String`、`_load_preset(i)`、`_request_overwrite(i)`、`_request_clear(i)`、`_apply_preset_confirm()`、`_cancel_preset_confirm()`、`_preset_save_ready() -> bool`。

### 5.2 視覺

#### 5.2.1 色彩 token

沿用現有 `GameData.COL_*`（`COL_BG #0b1020`、`COL_PANEL #131b2e`、`COL_PANEL_LIGHT #1c2942`、`COL_BORDER #2c3b5e`、`COL_TEXT #e8edf7`、`COL_MUTED #8a97b3`、`COL_GOLD #ffd166`、`COL_GOOD #7ee787`、`COL_WARN #f6a04d`、`COL_BAD #ff6b6b`）同 collection-redesign token（`#101828` dock 底、`#a9b6cf` subtext、`#8794ad` disabled text、`#22304a` 深邊、`#0f1626` 空底、`#1a2438` disabled bg、`#2d4a7a`／`#3a5c94`／`#4c8fd6` 藍次要掣、`#2f7d4f`／`#12261f` 綠、`#3a4358`／`#4a5570`／`#5a6888` 中性）。

**新增 local token（建議放 `main.gd` const 或 `GameData`）**

| Token | Hex／值 | 用途 |
|---|---|---|
| `PRESET_DOCK_BG` | `#101828` | dock 底 |
| `PRESET_SLOT_BG` | `#131b2e` | slot 底 |
| `PRESET_SLOT_EMPTY_BG` | `#0f1626` | 空 slot 底 |
| `PRESET_SLOT_HOVER` | `#1c2942` | slot hover |
| `PRESET_SLOT_ACTIVE_BORDER` | `#2f7d4f` | 使用中 2px 邊框 |
| `PRESET_ACTIVE_BG` | `#12261f` | 使用中 pill 底 |
| `PRESET_ACTIVE_TEXT` | `#7ee787` | 使用中 pill 字 |
| `PRESET_SUBTEXT` | `#a9b6cf` | 摘要行、左欄副標 |
| `PRESET_DISABLED_BG` | `#1a2438` | disabled 掣底 |
| `PRESET_DISABLED_BORDER` | `#2c3b5e` | disabled 掣邊 |
| `PRESET_DISABLED_TEXT` | `#8794ad` | disabled 掣字 |
| `PRESET_SAVE_BG`／HOVER／BORDER | `#2d4a7a`／`#3a5c94`／`#4c8fd6` | 藍 action（儲存現時牌組、載入） |
| `PRESET_NEUTRAL_BG`／HOVER／BORDER | `#2a3348`／`#3a4662`／`#4a5878` | 覆寫掣 |
| `PRESET_CLEAR_BG`／HOVER_BG／HOVER_BORDER／HOVER_TEXT | transparent／`#3a1f28`／`#ff6b6b`／`#ffb3b3` | 清除 ghost 掣 |
| `PRESET_DANGER_BG`／HOVER／PRESSED／BORDER | `#8c3542`／`#a34252`／`#6e2833`／`#ff8f8f` | 確認窗 destructive 掣 |
| `PRESET_CONFIRM_TITLE` | `#e8edf7` | 確認窗標題 |
| `PRESET_CONFIRM_BODY` | `#cfd8ea` | 確認窗說明 |
| `PRESET_LOCKED_TEXT` | `#f6a04d` | 未解鎖 badge、未解鎖卡 tag |

**對比度（WCAG 2.1，供驗收）**
- `#e8edf7` on `#131b2e` = 14.6:1；`#a9b6cf` on `#131b2e` = 8.4:1；`#8794ad` on `#1a2438` = 5.08:1。
- `#ffd166` on `#1c2942` = 8.6:1；`#7ee787` on `#12261f` = 10.3:1；`#f6a04d` on `#131b2e` = 8.0:1；`#ff6b6b` on `#131b2e` = 5.4:1。
- `#ffffff` on `#8c3542` = 6.3:1；`#ffb3b3` on `#3a1f28` = 7.2:1；`#e8edf7` on `#2d4a7a` = 7.5:1；`#e8edf7` on `#2a3348` = 10.4:1。
- 11px 以下主要資訊唔用 `#8a97b3`（只做 11px 以下裝飾／次要提示，同 collection 規則一致）。

#### 5.2.2 字體／字級

全部 Noto Sans TC（現有 font）；靠 size＋color 分層（唔假造 bold）。

| 位置 | 字級 | 顏色 | 備註 |
|---|---|---|---|
| Dock 標題 `牌組預設` | 14px | `#ffd166` | baseline 812 |
| 左欄副標 `單人 · 3 格` | 11px | `#a9b6cf` | baseline 832 |
| 左欄 `雙人：未開放` | 10px | `#8794ad` | disabled 視覺 |
| 左欄鍵盤提示 `1–3 載入` | 10px | `#8a97b3` | baseline 868 |
| Slot 編號 | 12px | `#ffd166` | 22×22 chip 置中 |
| Slot 名 `預設 N` | 14px | `#e8edf7` | — |
| Slot 狀態文字 | 11px | 空／已存 `#8a97b3`；未解鎖 `#f6a04d`；損壞 `#ff6b6b` | — |
| 使用中 pill | 11px | `#7ee787` | 78×20 置中 |
| Slot 摘要 | 11px | `#a9b6cf`；空 `#8a97b3`；損壞 `#ff6b6b` | `_fit_text` max 420 |
| Slot 按鈕文字 | 12px | enabled `#e8edf7`；disabled `#8794ad`；清除 `#a9b6cf` | 26px 高置中；baseline = y + 13 + 12*0.36 ≈ y + 17.3 |
| 確認窗標題 | 22px | `#e8edf7` | 置中 |
| 確認窗說明 1 | 14px | `#cfd8ea` | — |
| 確認窗補充行 | 12px | `#a9b6cf` | `_fit_text` 456 |
| 確認窗警告 | 12px | `#ff6b6b` | — |
| 確認窗掣 | 15px／14px | `#ffffff`／`#e8edf7` | 44px 高 |
| 確認窗 hint | 11px | `#8a97b3` | — |
| 未解鎖卡 tag | 11px | `#f6a04d` | 卡底 bar 置中 |

#### 5.2.3 間距、線條、圖示

- 基準 8px；dock padding 10–12；slot 內左右 10；按鈕 gap 8；按鈕列距摘要 6px；slot gap 10。
- 線條：一般 1px；使用中 slot border 2px；確認窗 border 2px＋頂 4px red bar；pill 1px。
- 角落 0px；唔用陰影、漸層、圓角（pill 都係直角矩形）。
- 圖示：全部用現有文字 glyph／`_draw_rect`；唔加新 asset。狀態用文字 badge（`空`／`已存`／`使用中`／`未解鎖 N 張`／`損壞`），唔靠顏色單一編碼。
- 動效：可選；fallback 即時切換（見 §5.3.3）。

### 5.3 互動／狀態

#### 5.3.1 Slot 狀態矩陣

| 狀態 | 觸發 | 視覺 |
|---|---|---|
| Normal（空） | slot null | fill `#0f1626`、border 1px `#2c3b5e`；摘要 `（空）仲未儲存牌組`；`儲存現時牌組`（enabled／disabled 跟牌組是否 6+6） |
| Normal（已存） | 有效＋全部解鎖＋唔等於現時牌組 | fill `#131b2e`、border 1px `#2c3b5e`；右字 `已存`；3 掣 |
| Hover | 滑鼠喺 slot rect 內 | fill `#1c2942`；border 1px `#4c8fd6`（使用中保持 2px `#2f7d4f`）；掣各自 hover 色 |
| Pressed | 滑鼠按下 slot 內按鈕 | 按鈕 pressed 色（見下）；slot 唔整體變色 |
| Active（使用中） | 有效＋全部解鎖＋內容 == 現時牌組 | fill `#131b2e`（hover `#1c2942`）、border **2px `#2f7d4f`**；綠色 pill `使用中`；`載入` disabled 視覺 |
| Locked（未解鎖） | 有效但有卡未解鎖 | 同已存外框；右字 `未解鎖 N 張` `#f6a04d`；`載入` disabled 視覺；click 出列名 toast |
| Corrupt（損壞） | 結構無效 | 同已存外框；右字 `損壞` `#ff6b6b`；摘要 `內容無效（無法載入）`；`載入` disabled 視覺；可 `覆寫`／`清除` |
| Disabled（掣） | 條件唔夠 | fill `#1a2438`、border 1px `#2c3b5e`、text `#8794ad`；hover 唔變；click 仍然有 toast 解釋 |
| Empty（slot） | slot null | 見上 Normal（空） |

**優先次序**：corrupt > locked > in_use > saved > empty（由資料決定，唔會重疊）；hover 只改 fill／邊框色，唔改狀態文字。

#### 5.3.2 按鈕狀態色票

| 按鈕 | Normal | Hover | Pressed | Disabled |
|---|---|---|---|---|
| `儲存現時牌組`、`載入`（enabled） | fill `#2d4a7a`、border 1px `#4c8fd6`、text `#e8edf7` | fill `#3a5c94` | fill `#243d66` | fill `#1a2438`、border `#2c3b5e`、text `#8794ad` |
| `覆寫`、`取消`（取消用中性色） | fill `#2a3348`、border 1px `#4a5878`、text `#e8edf7`（取消：fill `#3a4358`、border `#5a6888`） | fill `#3a4662`／`#4a5570` | fill `#222a3a`／`#2f374a` | 同 disabled 色 |
| `清除`（slot ghost） | fill transparent、border 1px `#2c3b5e`、text `#a9b6cf` | fill `#3a1f28`、border `#ff6b6b`、text `#ffb3b3` | fill `#2e1920` | —（清除永遠 enabled） |
| 確認窗 `覆寫`／`清除`（destructive） | fill `#8c3542`、border 1.5px `#ff8f8f`、text `#ffffff` | fill `#a34252` | fill `#6e2833` | — |
| 使用中 pill | fill `#12261f`、border 1px `#2f7d4f`、text `#7ee787` | — | — | — |

#### 5.3.3 動效

- v1 可以全部即時切換（0ms）；可選：
  - 載入成功：slot 綠色 border pulse 240ms（alpha 0.9→0.3，用 `anim_time`）；同時出戰牌組 panel 刷新。
  - 儲存成功：slot border brief flash 180ms。
  - 確認窗 fade／scale：120ms ease-out（scrim alpha 0→1；panel 可省）。
- Fallback：如果 `_draw()` 成本或時間唔夠，拎走所有動效，只保留 toast＋sfx 回饋；唔可以影響正確性。

### 5.4 資料 schema 同 API

#### 5.4.1 `profile.json`（共用 v3：`PROFILE_VERSION := 3`）

共用 schema 由本 pack 同 shards-progression 一齊用；**`inventory` 由 shards-progression 定義**（見 `../shards-progression/api-and-open.md` §1），**`presets` 由本 pack 定義**，`deck` key 名沿用現有 `tower_cards`／`monster_cards`。`api-and-open.md` 示意圖嘅 `deck.towers`／`presets.single.towers` 只係草圖，實際 key 以本節同現有 code 為準。

```json
{
  "version": 3,
  "inventory": {
    "version": 3,
    "cards": {
      "arrow": { "unlocked": true, "stars": 1, "shards": 0 },
      "flame": { "unlocked": false, "stars": 1, "shards": 3 }
    },
    "chests": 0,
    "universal_shards": { "wood": 0, "bronze": 0, "silver": 0, "gold": 0, "diamond": 0 }
  },
  "deck": {
    "tower_cards": ["arrow", "cannon", "frost", "watcher", "tesla", "venom"],
    "monster_cards": ["grunt", "runner", "mossling", "shield", "shade", "ram"]
  },
  "presets": {
    "single": [
      {
        "tower_cards": ["arrow", "cannon", "frost", "watcher", "tesla", "venom"],
        "monster_cards": ["grunt", "runner", "mossling", "shield", "shade", "ram"],
        "saved_at": 1766500000
      },
      null,
      null
    ],
    "double": [null, null, null]
  },
  "tutorial_seen": false,
  "muted": false
}
```

- `presets.single`：固定長度 3 嘅 array；元素係 `null`（空）或 slot object。
- slot object：`tower_cards`（array，6 個塔 id，順序＝Q–Y）、`monster_cards`（array，6 個怪 id，順序＝1–6）、`saved_at`（unix 秒，int；v1 只存唔顯示，方便日後顯示時間／排序）。
- `presets.double`：**預留**，固定 3 個 `null`；v1 唔讀唔寫（除 normalize 保持原狀），介面唔顯示 slot。
- 唔存 `name`（v1 slot 名由 index 產生 `預設 1/2/3`）；唔存 `stars`（跟收藏即時同步）；唔存 `active`（使用中係即時比較）。
- 空 slot = `null`，唔用空 dict。

#### 5.4.2 預設值同 migration

- `create_default_presets()` → `{"single": [null, null, null], "double": [null, null, null]}`。
- `normalize_presets(raw)`：
  - 非 Dictionary → default。
  - 對 `"single"` 同 `"double"`：取 raw.get(mode, null)；如果係 Array → 取前 3 個，每個經 `normalize_preset_slot()`；唔夠 3 個補 `null`；多過 3 個截走（唔會報錯）。
  - 其他 mode key 忽略（保留向前相容空間）。
- `normalize_preset_slot(raw)`：
  - `raw == null` 或唔係 Dictionary → `null`。
  - 複製 arrays：只有 String element 才保留（非字串丟棄；之後結構檢查會判損壞）；保留原順序、唔去重、唔過濾未知 id（**保留原始資料以顯示「損壞」，唔好靜靜變空**）。
  - 如果 `tower_cards`／`monster_cards` 唔係 Array → 存成 `[]`（之後判損壞）。
  - `saved_at`：`max(0, int(floor(to_float(raw.get("saved_at", 0), 0.0))))`；亂值 → 0。
  - 回 `{"tower_cards": [...], "monster_cards": [...], "saved_at": int}`。
- **共用 v2 → v3 migration（一個版本、一次過）**：`_apply_profile()` 同時做 shards-progression 嘅 `normalize_inventory(...)`（舊 v2 全部 32 張 `unlocked = true`、`stars` 1–3 保留、`copies`→`shards`、`universal_shards` 全 0）同本 pack 嘅 `presets = normalize_presets(data.get("presets", null))`。舊 v2 檔冇 `presets` → 3 格空；`deck`、`tutorial_seen`、`muted` 保持不變；唔會自動將現有 `deck` 塞入 slot 1（避免玩家未撳就多咗 preset；「使用中」本身已經反映而家出戰牌組）。下次 `save_profile()` 寫入 `version: 3`、`inventory` 同 `presets`。
- `normalize_inventory()` **只改 `inventory`／`version`，唔可以覆蓋 `presets`、`deck`、`tutorial_seen`、`muted`**；`normalize_presets()` 亦只改 `presets`。`load_profile()` 之後兩者要並存。
- `save_profile()` 加入 `"presets": presets`；原子寫入／`.bak`／讀檔 fallback 邏輯不變。
- **舊版向下相容**：v0.6 舊 build 讀 v3 檔會忽略 `presets`（亦唔識新 `inventory.cards`），下次儲存就寫走（降級會失 preset／碎片進度）。release note 要提醒唔好 downgrade；`.bak` 可以救返對上一次。詳見 §7。
- 現有 v1→v2 migration（舊 12 怪）不需改，但最終都要落到 v3 形狀（由 shards-progression `normalize_inventory` 一次過做）。

#### 5.4.3 `GameMeta` 建議 API

```text
var presets: Dictionary          # {"single":[slot|null ×3], "double":[null ×3]}

static func create_default_presets() -> Dictionary
static func normalize_presets(raw) -> Dictionary
static func normalize_preset_slot(raw) -> Variant        # slot dict | null

# 已解鎖查詢（由 shards-progression 定義；正式名 is_unlocked）
func is_unlocked(card_id: String) -> bool

func get_presets(mode: String = "single") -> Array       # deep copy，長度 3
func get_preset(index: int, mode: String = "single") -> Variant   # deep copy | null
func save_preset(index: int, tower_cards: Array, monster_cards: Array, mode: String = "single") -> bool
func clear_preset(index: int, mode: String = "single") -> bool
```

**`save_preset` 驗證（全部通過先寫）**
1. `mode == "single"`（`"double"` 或其他 v1 一律 return false；預留）。
2. `index` 0..2。
3. `tower_cards`：Array、size 6、每項 String、無重複、全部喺 `GameData.TOWER_ORDER`。
4. `monster_cards`：Array、size 6、每項 String、無重複、全部喺 `GameData.MONSTER_ORDER`。
5. 12 張全部 `is_unlocked(id) == true`。
6. 通過 → 記低 `previous = presets[mode][index]`；寫入 `{"tower_cards": towers.duplicate(), "monster_cards": monsters.duplicate(), "saved_at": int(Time.get_unix_time_from_system())}`；`save_profile()`；如果回 false → 還原 `previous`、return false；否則 return true。

**`clear_preset(index, mode="single")`**：mode／index 無效 return false；記低 previous；設 null；`save_profile()`；失敗還原、return false；成功 return true（slot 本身已 null 都當成功 no-op，唔寫檔）。

**`get_preset`**：回 deep copy，避免 UI 改到內部資料。

**`set_deck`（改動建議）**：加與 `save_preset` 相同嘅卡池／解鎖檢查（6+6、unique、全部 `is_unlocked`）；未通過 return false（現有 `_confirm_deck()` 會 toast `牌組唔合法，請再揀過`）。新檔／v2 舊檔全部預設牌組卡都已解鎖，正常行為不變。
**`normalize_deck` fallback**：`DEFAULT_TOWER_DECK`／`DEFAULT_MONSTER_DECK` 12 張**已經等於** shards-progression 新檔初始解鎖 12 張（塔：`arrow / cannon / frost / watcher / tesla / venom`；怪：`grunt / runner / mossling / shield / shade / ram`），所以 fallback 永遠出已解鎖卡；舊 v2 檔全部 32 張已解鎖，亦唔會出問題。**以後改初始解鎖或默認牌組時，兩邊要一齊改**（見 §7）。

### 5.5 行為規則

1. **儲存驗證**：一定要齊 6 塔 + 6 怪、無重複、全部已解鎖；次序照 `deck_towers`／`deck_monsters` 儲存（Q–Y、1–6 次序保留）。唔齊 → 掣 disabled 視覺＋toast，唔會寫檔。
2. **「使用中」**：內容相等（array 次序都要一樣）＋結構有效＋全部已解鎖，先算使用中；即時計算，唔存檔。
3. **載入**：唔寫 `meta.deck`，只換工作陣列；`開始對戰` 才寫；唔會自動儲存返原本 slot；唔會改 slot 內容。
4. **覆寫**：只覆蓋目標 slot；唔影響其他 slot／`deck`／收藏；內容完全一樣就唔開確認窗；確認後新內容即刻變使用中。
5. **清除**：只清目標 slot；出戰牌組不變；要確認；唔可以復原。
6. **未解鎖卡**：
   - 牌組 grid 唔可以加入；如果現有出戰牌組含未解鎖卡（舊存檔／狀態改動），`_open_deck()` 移走並 toast。
   - Slot 有未解鎖卡 → 狀態 `未解鎖 N 張`；**拒絕整個載入**（唔做 partial load，避免 5+6 半套牌同 slot 顯示唔一致）；toast 列最多 3 個名＋總數；可以覆寫或清除。
   - 玩家解鎖該卡之後，slot 自動變返可載入（已存或使用中，視乎而家牌組）。
   - 卡池新增新卡：唔影響現有 slot；牌組 grid 會見到新卡（已解鎖先可揀）。
7. **卡池刪卡／改 id**：slot 保留原資料；結構檢查發現未知 id → `損壞`；唔可以載入；可以覆寫或清除。唔會自動刪卡／自動修正。
8. **損壞 slot**：載入 profile 時唔會丟棄、唔會變空、唔會 crash；UI 顯示 `損壞`；下一次 `save_profile()` 會照寫返原資料（保留證據）；玩家用覆寫／清除處理。
9. **改名**：v1 **唔支援改名**；slot 固定叫 `預設 1／2／3`。原因：現有 `_draw()` UI 未有文字輸入，中文 IME 要新 input 處理；3 格固定位置記憶已夠；schema 亦刻意唔存 `name`。日後如要加：slot object 加 optional `name`（string），migration 舊 slot 用 `預設 N`；限制建議 1–12 字（trim 前後空白、唔准換行／控制字元、空白當預設名、重複名容許）；需要新文字輸入 overlay，屬另一個 feature。
10. **雙人**：schema `double` 3 格預留；UI 只顯示 `雙人：未開放`；`save_preset`／`clear_preset` 對 `"double"` return false；唔加任何雙人掣或快捷鍵。
11. **重複 preset**：容許兩個 slot 內容一樣；兩格同時顯示使用中；清除其中一格唔影響另一格。
12. **快速連撳**：每個 click 都即時重算 state；確認窗一開背景已鎖；save／clear 個別呼叫 `meta`，唔會有 race。
13. **存檔失敗**：`save_profile()` 回 false（磁碟／rename 失敗）→ `meta` rollback 記憶體；UI toast 錯誤；原本 slot 內容維持（`.bak`／主檔由現有原子寫入保護）。
14. **Slot 唔存星級**：slot 只存 id 同次序；載入後星級、數值即時跟 `meta.get_stars()`（同現有牌組一致）。

### 5.6 邊界情況同錯誤訊息（粵語）

| 情境 | 觸發 | 回饋 |
|---|---|---|
| 牌組未齊 6+6 撳儲存／覆寫 | 空 slot `儲存現時牌組` 或已存 slot `覆寫`，而 `deck_towers.size()!=6 or deck_monsters.size()!=6`（或含未解鎖） | 掣 disabled 視覺；click → toast `要揀齊 6 座塔 + 6 隻怪獸先儲存到`（`COL_WARN`）＋ error sfx；唔開窗、唔寫檔 |
| 儲存成功 | 6+6 齊撳空 slot `儲存現時牌組` | 寫檔；slot 即變使用中；toast `已儲存到「預設 %d」`（`COL_GOOD`）；click sfx |
| 覆寫成功 | 確認窗確認 | 寫檔；slot 使用中；toast `已覆寫「預設 %d」`（`COL_GOOD`）；click sfx |
| 覆寫內容一樣 | 使用中 slot 撳 `覆寫` | 唔開窗；toast `呢個 preset 同而家嘅牌組一樣，唔使覆寫`（`COL_MUTED`）；click sfx |
| 清除成功 | 確認窗確認 | 寫檔；slot 變空；出戰牌組不變；toast `已清除「預設 %d」`（`COL_GOOD`）；click sfx |
| 載入成功 | 已存 slot 撳 `載入`／撳 `1–3` | 換工作陣列；toast `已載入「預設 %d」 · 開始對戰時會寫入存檔`（`COL_GOOD`）；click sfx |
| 載入使用中 slot | 撳 `載入`／快捷鍵 | 唔改動；toast `呢個 preset 已經係你而家嘅出戰牌組`（`COL_MUTED`）；click sfx |
| 載入空 slot（快捷鍵） | 撳 `1–3` 對應空 slot | toast `「預設 %d」係空嘅，未儲存牌組`（`COL_MUTED`）；error sfx |
| 載入未解鎖 slot | 撳 `載入`／快捷鍵 | toast `「預設 %d」有 %d 張卡未解鎖：%s。去卡牌收藏解鎖後再用。`（`%s` 最多列 3 個名，用「、」分隔；多過 3 個加 `等`；`COL_WARN`）；error sfx |
| 載入損壞 slot | 撳 `載入`／快捷鍵 | toast `「預設 %d」已損壞，無法載入；可以覆寫或清除`（`COL_BAD`）；error sfx |
| 撳未解鎖卡（grid） | 塔／怪 pool 未解鎖卡 | 唔加入；toast `「%s」未解鎖，去卡牌收藏解鎖先可以放入牌組`（`COL_WARN`）；error sfx |
| 開牌組頁發現舊牌組有未解鎖卡 | `_open_deck()` 過濾後 `removed > 0` | toast `出戰牌組有 %d 張卡未解鎖，已暫時移走`（`COL_WARN`）；相關 slot 留空 |
| 寫檔失敗（儲存／覆寫） | `save_profile()` false | 唔改 slot；關確認窗；toast `寫入存檔失敗，請再試一次`（`COL_BAD`）；error sfx |
| 寫檔失敗（清除） | 同上 | slot 維持原狀；關確認窗；toast `清除失敗，請再試一次`（`COL_BAD`）；error sfx |
| 確認窗取消 | `取消`／`Esc`／點背景 | 關窗、清 state；冇 toast；click sfx |
| 舊 profile 冇 presets | 第一次讀 v2 檔 | 唔出 toast（共用 v2→v3 正常 migration）；3 格空；`inventory` 按 shards-progression 轉 v3（全部 32 張已解鎖、copies→shards）、`deck`／教學／靜音不變 |
| profile 某 slot JSON 壞 | 手改檔／寫入中斷 | 該格顯示 `損壞`，其餘 slot、`deck`、收藏照常；唔 crash |

**Toast 長度**：`_draw_toast()` 最大闊 1100px、15px 字；「未解鎖列名」最長約 45 個中文字，安全。用現有 `_toast()`（2.4 秒）；deck 頁 toast 喺 y=18，同現有一樣（會短暫蓋住標題，接受，唔另改位置）。

### 5.7 Asset manifest

| 檔名 | 尺寸 | 格數／方向 | FPS | 備註 |
|---|---|---|---|---|
| （無） | — | — | — | 全部用現有 font glyph、`_draw_rect()`、`_text()`；唔加 bitmap／音效／dependency |

Mockup（只作設計參考，唔入遊戲）：`docs/design/deck-presets/mockups/deck-presets.html`。

## 6. 驗收 checklist

**資料／migration**
- [ ] 舊 v2 `profile.json`（無 `presets`）開 game：牌組頁 3 格空；共用 migration 生效（`inventory` 轉 v3、全部 32 張已解鎖、stars 保留、copies→shards、universal 0），`deck`／寶箱、教學／靜音全部不變；冇 error／toast。
- [ ] `normalize_inventory()` 跑完唔會覆蓋或清走 `presets`；`normalize_presets()` 唔會改 `inventory`／`deck`。
- [ ] 新檔初始 12 張已解鎖（＝`DEFAULT_TOWER_DECK`＋`DEFAULT_MONSTER_DECK`），可以直接儲存第一格 preset；未解鎖 20 張喺牌組 grid 變暗。
- [ ] 新 profile：`presets.single`／`double` 各 3 個 `null`；第一次儲存後檔案 `version` = 3、`presets.single[i]` 有 6+6 id 同 `saved_at`。
- [ ] 手改 slot 成 5 張／重複 id／未知 id／非 array → 載入後該格顯示 `損壞`，唔 crash，其餘 slot 正常；可以覆寫或清除。
- [ ] `normalize_presets()` 唔會丟棄損壞 slot、唔會自動修正未知 id；重複 normalize 結果穩定。
- [ ] `.tmp`／`.bak` 原子寫入流程不被破壞；`save_profile()` 失敗時 `save_preset`／`clear_preset` rollback、slot 維持舊內容。
- [ ] 收藏星級改動後再入牌組頁／載入 preset：slot 唔存星級，顯示跟最新星級。

**UI 版面**
- [ ] Dock 位置 `Rect2(24, 782, 1508, 102)`；3 個 slot `x=192/642/1092, y=792, 440×80`；唔遮擋返回／開始對戰、塔卡、怪獸卡、出戰牌組 panel。
- [ ] 五種狀態外觀齊：空（`#0f1626`）、已存、使用中（綠色 pill＋2px 綠框）、未解鎖 N 張（橙字）、損壞（紅字）。
- [ ] Slot 摘要正確顯示 6 塔 + 6 怪名（次序同 slot 一致），超長用 `_fit_text` 截尾唔溢出。
- [ ] 左欄顯示 `牌組預設`／`單人 · 3 格`／`雙人：未開放`（唔可撳）／`1–3 載入`。
- [ ] 所有按鈕 hover／pressed／disabled 色同 §5.3.2 一致；disabled 撳落有 toast 解釋。
- [ ] 11px 主要文字對比度達標（用 §5.2.1 數字核對）。

**互動**
- [ ] 空 slot：6+6 齊撳 `儲存現時牌組` → 存入、即時變使用中、toast；未齊 → 唔存、toast。
- [ ] 已存 slot：撳 `載入` → 出戰牌組 panel 12 格即時更新、Q–Y／1–6 次序保留、slot 變使用中、toast；上一格使用中變已存。
- [ ] 鍵盤 `1`／`2`／`3` 對應載入；空／未解鎖／損壞／使用中各有對應 toast 且唔改牌組。
- [ ] 改任一張卡 → 使用中即刻消失變已存；載入返 → 恢復。
- [ ] 覆寫：唔同內容開確認窗；`Esc`／取消／點背景唔改；確認後更新＋使用中；內容一樣唔開窗直接 toast。
- [ ] 清除：開確認窗；確認後 slot 變空、出戰牌組不變；取消唔改。
- [ ] 確認窗開住：Enter 確認、Esc 取消；唔會誤觸開始對戰／返回／載入／1–3；`M` 靜音照常。
- [ ] 兩個 slot 內容一樣 → 兩格都顯示使用中；清一格另一格仍使用中。
- [ ] 未齊 6+6（5+6）撳已存 slot `載入` → 照載入變完整 6+6（冇確認）。
- [ ] 載入後撳 `開始對戰` → `meta.deck` 更新、對局用新牌組；返回唔開始 → `meta.deck` 不變（現有行為）。
- [ ] 重開 game → preset 仍在；`meta.deck` 同某格一樣 → 該格顯示使用中。
- [ ] Slot 空白位置 click、右鍵、hover 都唔會誤觸發動作（右鍵照現有 deck 頁 no-op）。

**解鎖系統配合（同 shards-progression 一齊實作）**
- [ ] 未解鎖卡喺牌組 grid 變暗、有 `未解鎖` tag、click 唔加入＋toast；hover 唔亮、唔會出現在已選列。
- [ ] Slot 含未解鎖卡 → 顯示 `未解鎖 N 張`；撳載入 toast 列名（最多 3 個＋等）；覆寫／清除可用。
- [ ] 將該卡設回已解鎖 → slot 自動變已存／使用中，可載入。
- [ ] 舊 `deck` 含未解鎖卡 → 入牌組頁時移走＋toast，已選列有位空出。
- [ ] `meta.set_deck()` 拒絕未解鎖卡（有 helper 之後），返回 false、`_confirm_deck` toast `牌組唔合法，請再揀過`。
- [ ] `meta.save_preset()` 拒絕含未解鎖卡／未齊 6+6 嘅輸入。

**流程／回歸**
- [ ] 現有牌組流程零回歸：點卡加入／移除、上限 6、已選列移除、Enter 開始、Esc 返回。
- [ ] 雙人：UI 唔可操作；`double` schema 3 個 null 保持；冇新快捷鍵。
- [ ] `tests/test_meta.gd` 加 preset normalize／save／clear／rollback／migration 測試；`tests/test_ui.gd` 加 slot click／鍵盤／confirm flow smoke。
- [ ] `screenshots/02_deck.png` 更新（睇到 dock）＋新截圖（例：`20_deck_presets.png` 有已存／使用中／未解鎖／損壞；`21_deck_preset_confirm.png` 覆寫確認窗）。

## 7. 未解問題／風險

1. **已對齊 shards-progression（2026-12-23）**：`shards-progression/design-pack.md`、`api-and-open.md`、`ui-spec-v2.md` 已定稿；helper 正式名 `GameMeta.is_unlocked(cid)`（取代舊假設 `is_card_unlocked`）；共用 `PROFILE_VERSION := 3`、`normalize_inventory()` 只改 `inventory`／`version` 唔覆蓋 `presets`；舊 v2 檔全部 32 張 `unlocked = true`（stars 1–3 保留、copies→shards），所以舊玩家唔會見到 locked。**實作次序**：`meta.gd` 一次過做 v2→v3 migration ＋ unlock API ＋ preset API，再出 UI。
2. **初始解鎖卡已覆蓋默認牌組**：`DEFAULT_TOWER_DECK`／`DEFAULT_MONSTER_DECK` 12 張＝shards-progression 新檔初始解鎖 12 張（已核對）。風險只剩「日後改初始解鎖或默認牌組時兩邊唔同步」：`DEFAULT_*_DECK` fallback 就會出未解鎖卡。改動時要同時改 shards-progression 初始解鎖名單，並加 test 斷言 `DEFAULT_*_DECK` 全部 `is_unlocked`。
3. **「使用中」語意（Raymond 已決）**：內容相等（array 次序一樣）＋結構有效＋全部已解鎖；即時計算，唔存 `active`。兩格內容相同 → 兩格都使用中。唔加「最後載入就算」嘅持久化欄位。
4. **載入時 unsaved-changes 攔截（Raymond 已決）**：v1 唔攔截（載入即時取代，undo 靠再撳另一 slot 或返回）。如果 playtest 反映易誤觸，先再加 `deck_dirty` 比較＋confirm，今次唔做。
5. **改名（Raymond 已決）**：v1 固定 `預設 1/2/3`、唔存 `name`；如果之後要改名，要加文字輸入 overlay（中文 IME、字數限制）＋schema optional `name` migration；成本中等，建議等有需要再做。
6. **雙人預留深度（Raymond 已決）**：今次只做單人；schema 已留 `double` 3 格同左欄「雙人：未開放」，UI 唔畫唔收 click；如果未來雙人規則唔係「每種 3 個 slot」而係共用／更多格，schema 可能要再改（到時 version 3→4）。
7. **降級風險**：舊 v0.6 build 讀到 v3 `profile.json` 會忽略 `presets`，下次儲存就寫走 presets；`.bak` 只保到對上一次。Release note 要提醒唔好 downgrade；如果要更穩，可留一個 `presets.bak`（成本低，但今次唔要求）。
8. **Confirm 窗 Enter 確認 destructive 動作**：已用兩步（先撳清除／覆寫，再 Enter）＋紅色提示；如果測試發現容易誤按，可改成 Enter 一律取消、只接受滑鼠撳確認（成本極低）。
9. **Slot 按鈕高度 26px**：比一般 40px 掣細，但高過現有已選列 27px hit area；如測試覺得難撳，可將 slot 加到 86–90px 高（dock 102 要跟住加高，可能要將開始對戰掣上移 8px），需要再睇截圖。
10. **Toast 蓋標題**：現有 `_draw_toast()` 喺非戰鬥畫面 y=18，會短暫覆蓋「揀選牌組」標題；屬現有行為，今次唔改；驗收時確認新 toast 唔會遮住 dock（dock 喺底，唔會）。
11. **`_open_deck()` 過濾未解鎖卡會改工作陣列**：如果玩家唔開始對戰就返回，`meta.deck` 仍保留舊（含未解鎖）內容，下次入頁再過濾一次、再出 toast；可接受，但如果覺得煩，可以在 `open` 時 silent sanitize 並記住只 toast 一次；今次 spec 用每次提示。
12. **Slot 摘要 420px 夠唔夠**：12 個中文名＋分隔符可能超長要截；mockup 用真實字型量度；如果太常截到怪獸名，可改兩行摘要（需要 slot 高 +12px）或只顯示 6 塔＋「+6 怪」。

## 8. 建議下一步

1. ~~等 `shards-progression` design-pack 出爐~~ 已完成（2026-12-23）：`is_unlocked` 接口、共用 v3 migration、初始解鎖 12 張＝默認牌組 12 張全部對齊。
2. Raymond 確認後開始 production 實作（見下方次序）；如對 mockup（`mockups/deck-presets.html`）有改動（dock 位置、slot 摘要、覆寫／清除確認窗），先改 spec 再實作。
3. 實作次序建議（同 shards-progression 一齊）：(a) `meta.gd` 共用 v2→v3 migration＋`normalize_inventory`＋`is_unlocked`／碎片 API＋preset normalize／save／clear／API＋tests；(b) 收藏頁解鎖／升星／確認窗；(c) `main.gd` 牌組頁 dock draw＋rect＋click（空／已存／使用中／未解鎖）＋grid locked；(d) preset confirm overlay＋鍵盤 1–3；(e) rules modal＋輸入優先次序；(f) 更新 `test_meta.gd`／`test_ui.gd` 同截圖。
4. 實作完交 contact sheet／截圖做 review（新 `review.md`），重點驗五種 slot 狀態、confirm 窗、1600×900 原尺寸、字型量度。
