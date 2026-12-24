# Design Pack — 卡牌收藏頁 UI/UX 改版（collection-redesign）

> 日期：2026-12-23 ｜ 專案：line-tower-wars（v0.6.0）｜ 類型：研究 + 規格
> **⚠ 已被取代（2026-12-23）**：碎片解鎖／升星 v2 改動以 `design-pack-v2-changes.md` 為準；數值／規則見 `../shards-progression/design-pack.md`，幾何／小窗／規則 modal 見 `../shards-progression/ui-spec-v2.md`。本文件保留作 v1 歷史基礎，舊字句（未解鎖即時／塔＝銅級／`去揀牌組` 等）唔再係最新規格。
> 配套：`brief.md`、`mockups/collection-console.html`（可互動 mockup）、`screenshots/13、14、17、18、19`、`scripts/main.gd`、`scripts/meta.gd`、`scripts/game_data.gd`、`README.md`、`docs/ART_SPEC.md`。

## 0. 摘要同推薦

收藏頁係「打完 → 開箱 → 睇收藏 → 升星 → 砌牌組」嘅樞紐，但而家 32 張卡以 8×4 平鋪，每張卡塞 7–8 段 10–13px 字，真正要撳嘅「升星」只係 150×26 嘅細掣，而且同其他掣一樣色；開箱 CTA 同一般按鈕冇分別；底部 220px 長期被一大段規則文字佔住；開箱後新卡喺 grid 冇任何標記；收藏頁又冇路直接去揀牌組。結果玩家要喺 32 張卡入面自己搵「邊張升得」，再走回頭路入牌組。

**推薦方向 A「收藏控制台」（Action-first 8×4 全景格）**：保留一次過睇晒 32 張卡嘅 8×4 全景，重構做三個清楚層級——頂部 Header（寶箱狀態、`開寶箱` 主 CTA、`去揀牌組`、`返回`）、Toolbar（七個原有篩選 ＋ 右側 `★ 可升星 N` 快速篩選 ＋ 一行狀態摘要）、8×4 大卡 grid（176×150，名字 16px，可升星卡有 2px 金框＋金掣）；底部改成 96px 高 dock，平時只顯示兩行精簡規則＋「規則／機率」掣，開箱後變成三張結果 tray，並喺 grid 對應卡加 `NEW` 標記。用三種語意色分開狀態：**金 = 可升星、青 = 新取得、綠 = 已滿星**。現有 464×620 詳情 popup 同所有玩法數值／平衡保持不變。

預期效果：一眼睇到全部 32 張同邊張可升星；開箱結果同 grid 新卡有連結；由收藏去牌組只需一撳；規則文字唔再同卡牌爭位；實作主要改 `main.gd` 一個畫面嘅 draw／rect／click 函數，唔加新 dependency、唔加新 bitmap。

## 1. 現狀

### 1.1 現有畫面同實作盤點（以 v0.6.0 code 為準）

| 區塊 | 現時實作（`scripts/main.gd`） | 觀察 |
|---|---|---|
| Header | 標題「卡牌收藏」x=71、baseline 48、28px gold；`寶箱 ×N` x=300、baseline 46、18px；`開寶箱（Space）` Rect2(420,14,190,44)；`返回（Esc）` Rect2(1430,14,130,44)（L2461–2467、L1788–1793） | 開箱掣係普通棕色掣，無主 CTA 份量；寶箱數同掣分開兩個元素；冇去牌組入口 |
| 篩選列 | 「篩選」x=18、y=82、11px；7 個掣 Rect2(71+84k, 64, 78, 26)，active 填 `#2d4a7a` ＋ 2px 金框；資訊文字 x=686、y=82、11px：`共 N 張 · 塔 12（Q–Y）· 怪獸 20（木／銅／銀／金／鑽 各 4）· 寶箱權重 木45 銅27 銀16 金9 鑽3`（L2468–2478、L1796–1797） | 掣高只有 26px；一整行 11px 規格文字同篩選撈埋，重點唔清；冇「可升星」篩選 |
| 卡牌 grid | 卡 170×132、gap_x 6、gap_y 8；欄數 `>16→8, >8→6, >4→5, else n`；水平置中，y0 = 104 + 置中於 552；32 張 8×4 由 x=99 到 1501、y=104 到 656（L1815–1839） | 8×4 全景本身好用、要保留；但卡太細、字太密；filter 後卡片重新置中，4 張時周圍大片空白 |
| 卡面 | accent 頂條 4px；icon 56×54；名 13px；星級 11px；副資訊 10px；怪獸數量／飛行 10px；複製文字 10px；升星掣 150×26、11px；hover 只換 `COL_PANEL_LIGHT`（L2486–2529） | 8 段文字、最小 10px；可升星只靠按鈕底色由灰轉 `#8a6a25`；無金框、無 `NEW`、無 hover 抬升 |
| 底部面板 | `Rect2(71, 668, 1458, 220)`；預設顯示「點樣升星？」＋約 150 字、14px／23px 行距嘅規則段；開箱後變「開箱結果 ×N 張」＋三張 458×160 橫卡（x=89+474j、y=710）；`collection_reveal` 只喺重新入收藏頁先清空（L2532–2587） | 220px 長期被規則佔住，視覺重量大過卡牌本身；開箱結果無「清除」；新卡喺 grid 冇高亮；開箱後如果 filter 不是「全部」，新卡根本不在視野 |
| 詳情 popup | `Rect2(568, 140, 464, 620)`；scrim `Color(0.015,0.025,0.06,0.8)`；標題列 54px、舞台 150px、屬性 2×3、特性、星級軌、複製進度、升星掣 `Rect2(588,680,424,32)`、hint；關閉 `Rect2(992,149,26,26)`；←／→／U／Esc／Enter／Space 操作（L1545–1557、L2696–2879、L1847–1858） | 結構完整、資訊充足，係現有資產，應保留；但掣色同 card 唔一致、關閉熱區 26×26 偏細；字級由 9px 到 21px |
| 互動 | 收藏頁鍵盤：Space／Enter 開箱、Esc 返回（L1332–1337）；滑鼠：返回 → 7 個 filter → 開箱 → 逐張卡先 check 升星掣再 check 卡身（L1507–1527） | 冇「去揀牌組」；升星／開箱／詳情路徑正確但要保留 |
| 資料 | v0.6 `meta.create_initial_inventory()` 為全部 32 張卡設 `{"stars": 1, "copies": 0}`；`chest_pool()` 只抽未滿 3★，全滿退回全卡池；`open_chest()` 每箱抽 3 張、每張 `copies += 1` 並存檔；`star_up()` 扣 `next_star_cost` 並 +1★（`scripts/meta.gd` L24、L209–273） | **現時冇「未擁有」卡**，全部卡開局已擁有 1★；brief 提到「未擁有」同現時資料模型唔一致（見 §7） |

### 1.2 問題優先級

**P0（直接影響核心循環）**
1. **升星行動唔突出**：可升星卡同不可升星卡喺 32 張 grid 入面只有小小按鈕色差；冇快速篩選；玩家要逐張掃 10px 字才知「邊張升得」。
2. **卡面資訊過密、字太細**：170×132 卡塞 icon、名、星、副資訊、數量／飛行、複製文字、升星掣，字級 10–13px；招牌資訊（卡名、星級、可否升星）同次要資訊（收入、金費）爭同一視覺重量。
3. **循環斷路**：收藏頁冇「去揀牌組」入口，玩家要返回主選單再入牌組；做完「開箱 → 升星」之後嘅下一步被藏起。

**P1（明顯影響效率同清晰度）**
4. **底部規則牆**：220px 面板長期顯示 14px 長段文字（約 6–8 行），規則應喺需要時才睇；寶箱權重亦唔需要長期霸住 toolbar。
5. **篩選後嘅空白無內容**：五級篩選各只有 4 張卡，置中後上下左右大片空白；玩家亦睇唔到「呢個階級嘅權重／升星成本／有幾多張可升」。
6. **開箱同 grid 斷開**：開箱結果只喺底部出現，grid 冇 `NEW`／閃光；冇清除結果機制；filter 開住時結果同 grid 對唔上。

**P2（手感同一致性）**
7. 按鈕色票唔一致：card 升星掣 `#8a6a25`、filter active `#2d4a7a`、返回 `#3a4358`，同一種「主要／次要／中性」喺唔同位置有唔同色；hover 只有填色變化。
8. 冇狀態語意系統：可升星、新卡、滿星冇統一色碼同視覺層級。
9. 詳情 popup 關閉熱區 26×26 偏細；modal 內 progress 顏色（ready 用綠色）同 card 可考慮統一；無升級回饋動畫（只有 toast 同音效）。

### 1.3 約束同假設

- 固定 1600×900、Godot 4.8、`_draw()` 自訂向量 UI、Noto Sans TC；唔加 dependency、唔加新 bitmap／音效。
- 保留 32 張卡池（12 塔＋20 怪）、五級（木／銅／銀／金／鑽）、原有 7 個篩選（全部／塔／木／銅／銀／金／鑽）、開箱、手動升星、詳情 popup、牌組選擇。
- 唔改任何玩法數值／卡牌平衡；升星成本、倍率、寶箱權重、抽卡數量全部沿用現有 `GameData`／`Meta`。
- 卡片順序沿用 `GameData.ALL_CARD_IDS`（塔 12 張，然後怪獸木→銅→銀→金→鑽，每階 4 張）；filter 只會 subset，唔重新排序；唔加搜尋／排序控制（32 張固定池，位置記憶比搜尋更重要）。
- 假設玩家用滑鼠 + 鍵盤；grid 只做滑鼠操作（維持現狀），鍵盤操作維持 Space／Enter／Esc 同詳情 popup 內嘅 ←／→／U。
- 動效以 `anim_time` 時間驅動為目標；若 `_draw()` 成本或時間唔容許，接受「即時切換」fallback（見 §5.3、§5.7）。
- 「未擁有」狀態只喺規格預留，v0.6 唔會觸發，唔要求今次實作（見 §7 問題 1）。

## 2. 參考案例

**查證說明（2026-12-23）**：用 WebSearch 搵到以下來源；WebFetch 對多個網域（gameres.com、phaser.io、raw.githubusercontent.com、rhythmd22.github.io、supercell.com、steamcommunity.com 等）都被安全政策擋回「Unable to verify if domain ... is safe to fetch」，未能全文核實。表內內容係搜尋結果摘要＋少量內部知識，每行標明查證狀態；`w.atwiki`、Hearthstone wiki 等屬長期公開資料，但今次一樣只有搜尋摘要。**全部只作 UI pattern／風格參考；成品必須原創，唔可以抄任何商業素材、角色、名字、logo、版面像素、音效或文案。** 另一提：Brawl Stars 2026 年 9／11 月更新資料來自搜尋摘要，日期未經官方全文確認，只借 pattern，唔當事實引用。

| 來源（URL / 作品） | 類型／年份 | 借鑒乜 | 唔好抄乜 | 查證 |
|---|---|---|---|---|
| Clash Royale UI 分析（gameres 論壇）<br>`https://www.gameres.com/forum/t/655556`、`.../t/778149` | 手機卡牌對戰；內地 UI 分析文 | 卡面只放最核心 2–3 個資訊（類型、費用、等級）；收藏同出戰牌組分開；平鋪分組方便掃描 | 手機比例嘅卡框、美術、寶箱計時／課金入口；唔好照搬佢卡面資訊結構 | 搜尋摘要，未全文核實 |
| Clash Royale UI/UX Redesign portfolio<br>`https://rhythmd22.github.io/Portfolio/Clash%20Royale%20Redesign.html` | 設計師 redesign case study | 明確分開「睇卡（View）」同「改牌組（Edit）」；指出收藏頁雜亂、tab 弱、垂直空間浪費；用清晰 hierarchy 同明確 CTA | 佢嘅版面、配色、插畫、元件造型；唔好照搬 desktop 框架 | 搜尋摘要，未全文核實 |
| Clash Royale 官方 blog（卡牌等級／Mastery）<br>`https://supercell.com/en/games/clashroyale/zh/blog/news/...`（完整 URL 未保留） | 官方 blog 摘要 | 每次升級有清晰 +1 進度、統一進度追蹤、milestone 獎勵思維 → 我們用「進度條＋差 N 張」令下一步清楚 | Mastery／任務式長期養成、課金加速；唔好照抄文案 | 搜尋摘要，網域被擋，未全文核實 |
| Brawl Stars 2026 收藏／選角更新報導<br>`https://www.brawlstarsdicas.com.br/atualizacao-de-setembro-2026/`、`https://www.ldplayer.net/weblog/brawl-stars-ranked-rework-guide.html` | 手機 MOBA 收藏 UI 更新 | 卡縮細以同一畫面放更多；filter／sort 清楚；大 grid 掃描 | 橫向捲動（我們 32 張要一眼睇晒）；100+ 角色嘅搜尋／pick-ban；角色美術 | 搜尋摘要，日期同內容未經官方核實 |
| Brawl Stars GDC 演講摘要<br>`https://gameindustrylibrary.com/documents/designing-two-tasty-cores-three-times-over-the-case-of-brawl-stars` | GDC talk 摘要 | 舊升級畫面「對新玩家嚟講好難解釋」→ 升級成本同結果要用一眼睇明嘅數字同狀態；降低第一次理解成本 | 雙貨幣、power points、抽卡養成 | 搜尋摘要，未聽／未睇全文 |
| Phaser Collection Log tutorial<br>`https://phaser.io/tutorials/game-mechanics/collection-log` | 遊戲 UI 教學 | 進度計數（FOUND 8/12）＋進度條；側邊 inspector；三層邊框 hierarchy（selected／found／slate）；milestone 25/50/75/100% | 以「未發現 silhouette」為主嘅收藏玩法（我們全部已擁有）；教學 code 同美術 | 搜尋摘要，未全文核實 |
| Carved Stone design system<br>`https://raw.githubusercontent.com/j-jmnz/middle-earth-player/refs/heads/main/docs/design-system.md` | 卡牌遊戲 UI design system 文件 | filter chips；owned／in deck 開關；空狀態要分清楚「真係空」定「被 filter 濾走」；grid browse／add 尺寸分級；側邊 detail pane；grid 內 selected ring | 中土奇幻皮、材質、responsive 多斷點複雜度；唔好抄顏色同字型組合 | 搜尋摘要，未全文核實 |
| Marvel Snap 收藏／PC 版資料<br>`https://w.atwiki.jp/makarusnap/pages/860.html`、`https://www.cbr.com/marvel-snap-steam-pc-version-vs-old-version/` | 卡牌遊戲 wiki＋PC 版報導 | 上方牌組 strip＋下方卡 list；sort／filter；filter 包含 upgradeable／favorites／unowned；PC 可 toggle card 大小；patch note 提醒 active sort 要一直 highlighted、filter 唔應跨 session 殘留 | 變體／稀有度課金、多牌組管理、漫威角色同美術 | 搜尋摘要＋內部知識；未全文核實 |
| Hearthstone Collection manager<br>`https://hearthstone.wiki.gg/wiki/Collection_manager` | 卡牌遊戲 wiki | 頂部分類 tab（有數字 badge 顯示新內容）；filter；right-click／選中檢視；卡片 right-side inspect；玩家要求快速 rarity filter 按鈕 | 搜尋語法（mana／attack／text search）、crafting toggle、卡背／魔獸美術、構築規則 | 搜尋摘要＋內部知識；未全文核實 |
| Cropdeck Steam patch notes<br>`https://steamcommunity.com/games/3500680/announcements/detail/541123538847794158` | Roguelite deckbuilder 更新紀錄 | 每張卡直接顯示擁有 copies 數量方便規劃合成／升級；detail preview；sorting | 鍛造／商店循環、佢嘅卡框同插畫 | 搜尋摘要，未全文核實 |

**歸納（我哋會用嘅 pattern）**

1. **卡面只保留身分＋進度＋一個行動**：卡名、星級、階級／費用、複製進度、升星掣；詳細數值入詳情 popup（Clash Royale、Hearthstone、Carved Stone 都係 progressive disclosure）。
2. **「可以做嘅事」要有專門視覺語言**：可升星唔應該只係掣底色；要邊框＋進度色＋快速篩選三層提示，並提供「差 N 張」呢個具體下一步（Mastery blog、Cropdeck）。
3. **開箱結果要同收藏 grid 有連結**：`NEW` badge、短暫高亮、result tray 可清除；否則玩家唔知新卡喺邊（Marvel Snap 嘅 unowned／new badge、Hearthstone unviewed badge 思路）。
4. **空狀態要分兩種**：filter 後無結果（提供「睇全部卡」）vs 真正無卡（提供開箱／去打一場）；Carved Stone 明確提出呢點。
5. **filter 要顯示狀態、唔跨 session 殘留**：active chip 清楚高亮、計數即時更新；filter 屬畫面 state，離開收藏頁重設；唔加持久化（Marvel Snap patch note 提醒）。
6. **唔好照搬商業遊戲嘅資訊密度同課金元件**：我哋係單機、32 張固定池、冇每日任務／計時寶箱；視覺應該平靜、緊湊、用現有深藍＋金＋石質 flat 向量，唔加漸層、光暈、粒子特效或外來素材。

## 3. 方向比較

| 方向 | 概念 | 優點 | 成本 | 風險 | 原創性 | 契合度 |
|---|---|---|---|---|---|---|
| **A. 收藏控制台**（推薦） | Action-first 8×4 全景格：72px Header＋72px Toolbar（7 filter ＋「★ 可升星 N」快速 filter）＋176×150 大卡 8×4（x=68..1532、y=148..772）＋96px 底部 dock（預設提示／開箱結果 tray）；三色語意狀態（金／青／綠）；保留 464×620 詳情 modal | 一次過睇晒 32 張；直接解決 P0（升星突出、卡面清晰、去牌組）；開箱結果同 grid 連結；保留現有 modal、filter 名稱同所有規則；改動集中喺 `_draw_collection()` 一組函數；可漸進上線 | **低–中**：改/加 `_draw_collection*`、`_collection_*_rect`、`_click_collection`、`_handle_collection_key`；加幾個 state 變數；新增規則 overlay 同牌組 return context | 低：grid 仍然 8×4；主要風險係 176×150 卡內 11px 字同 30px 掣嘅實際字型量度、hover 動效成本、`collection_reveal` 舊行為同新 `NEW` badge 同步 | 中：pattern（filter＋grid＋dock＋modal）業界常見，但「行動優先＋三色語意＋底部 slim context dock」組合係為本專案度身；避開商業遊戲美術同元件 | **高（5/5）**：貼 1600×900、現有 `_draw()`、現有規則、現有 modal；只改收藏頁 |
| **B. 圖鑑工作台**（雙欄 inspector） | 左邊 2/3 寬度卡 grid（約 6 欄，可能需垂直捲），右邊固定 400–440px inspector 永遠顯示選中卡：icon、數值、星級軌、複製進度、升星掣；點卡只係換 inspector，唔開 modal | 放棄 modal 跳躍，睇卡＋升星同屏完成；適合未來卡池擴大／加搜尋／想同時比較；Hearthstone／Carved Stone 式 desktop 工作台 | **中–高**：要新 selection model、雙欄重排 grid（6 欄 → 32 張唔可以一次睇晒）、inspector 重複現有 modal 大量 draw 邏輯、處理 filter 後 selected 失效、可能要捲動；改動面大 | 中：資訊密度更高；32 張要捲先睇晒，破壞「一眼全覽」；細螢幕固定 1600×900 下 6 欄＋440px pane 嘅卡只有 170 左右，反而仲細；同現有 modal 功能重疊 | 中–高：layout 係常見 PC 卡牌工作台，但以單機 32 張卡嚟講偏重；可以做出自己風格 | 中（3.5/5）：長遠擴展好，但今次 brief 要保留 8×4 全景同 popup，改動大 |
| **C. 五階展櫃**（分冊＋大卡展示） | 分「塔／怪獸」分冊；怪獸再按木／銅／銀／金／鑽分成五個 section，每個 section 一行 4 張約 244×210 大卡（更似展品），每 section 有進度（可升星 N／滿星 M）＋階級權重；垂直捲動；filter 變 chapter 跳轉 | 身分感最強；可容納更大插畫、更多視覺驚喜；擴展性好（每階加卡、未來換 Blender 預渲染插畫都接得住）；tier 進度清楚；原創性最高 | **高**：要新 section header、垂直捲動／clip、大卡 variant、filter 邏輯改寫（唔再係 8×4）、可能改 layout 根底；32 張要捲先睇完；現有 modal 同 reveal 要再夾 | 中–高：投資報酬低（現時 icon 只係程序化向量，放大未必增加資訊）；「一次睇晒」優勢消失；若未來唔做正式插畫，大卡只會更空；捲動＋hover／點擊座標易出錯 | 高（4.5/5）：五階展櫃概念有記憶點，但要等美術投資先發揮到 | 低–中（2.5/5）：同現有 8×4、popup、時間預算唔太夾；適合下一階段 |

### 3.1 方向一句總結

- **A 收藏控制台**：同一個 8×4 全景，改好資訊層級同行動入口。最貼地、最低風險、最快見到效果。
- **B 圖鑑工作台**：用 persistent inspector 取代 modal，拿走「一眼睇晒 32 張」，換「揀卡即睇即升」。適合日後 40+ 張卡／滑鼠為主／加 search 嘅版本。
- **C 五階展櫃**：把收藏變成 art-first 展示冊，按階級分 section 同大卡。適合卡池擴張＋正式插畫／Blender 預渲染之後。

## 4. 推薦同理由

**揀 A「收藏控制台」。** 理由：

1. **直接對應三個 P0**：可升星卡用金框＋金掣＋`★ 可升星 N` 快速 filter＋info line 數字；卡面資訊由 8 段減到 6 段、名字 16px、星級同進度分成清楚兩行；Header 加 `去揀牌組` 直接補回循環。
2. **保留 8×4 全景**：32 張一次過睇完係現有最值錢嘅 UX，唔需要捲動；玩家靠位置記憶搵卡，filter 只係 subset。
3. **改動集中、可漸進**：主要動 `_draw_collection()`、`_draw_collection_card()`、`_draw_collection_reveal()`、`_collection_*_rect()`、`_click_collection()`、`_handle_collection_key()`；詳情 modal 沿用 464×620 同現有 draw 邏輯，只換掣色同加大關閉熱區；風險可控。
4. **三色語意＋slim dock 夠原創性**：唔靠新插畫，靠狀態語言同版面節奏解決問題；mockup 證明可實作。
5. **對未來兼容**：日後 card pool 加大，可以再由 A 演進到 B（加 inspector）或 C（加展櫃／捲動）；A 嘅卡面 anatomy、狀態 token、規則 overlay 都可沿用。

**乜情況下揀 B**：卡池加到 40–60 張以上、想加搜尋／排序／多選、玩家主要用 PC 並希望唔開 modal 就可以連續睇同升多張卡；同時接受 6 欄＋捲動、冇咗 8×4 全覽。屆時 inspector 嘅內容同 §5.1.6 詳情 popup 一樣，可直接搬。

**乜情況下揀 C**：決定做正式卡牌插畫（Blender 預渲染或手繪）並以收藏做主要展示位、卡池分階段擴張、願意用垂直捲動同大卡；亦要接受 filter／座標／reveal 全部重做。建議等美術 production 有預算先考慮。

**今次唔做（non-goals）**：搜尋、排序、多選、頁面捲動、卡牌合成／分解、卡牌即時加入牌組、開箱動畫 overlay、新玩法／新數值、新 bitmap 插畫、新音效、改動牌組頁版面。

## 5. 實作規格

> 所有座標係 1600×900 全域 pixel。helper 沿用現有 `_panel()`、`_button()`、`_text()`、`_text_right()`、`_text_w()`、`_fit_text()`、`_wrap_text()`、`_button()`。圓角一律 0（同現有 `_draw()` flat 面板一致），唔用模糊陰影／漸層。下文「monster accent」= `GameData.tier_color(tier)`，「tower accent」= `#4c8fd6`。

### 5.1 版面／流程

#### 5.1.1 全域版面圖（1600×900）

```
┌────────────────────────────────────────────────────────────────────────────┐ 0
│ 卡牌收藏             [寶箱 ×N] [開寶箱（Space）] [去揀牌組] [返回（Esc）] │ Header 0–72
├────────────────────────────────────────────────────────────────────────────┤ 72
│ 篩選 [全部][塔][木][銅][銀][金][鑽]                    [★ 可升星 N]        │ Toolbar 72–144
│ 顯示 32／32 張 · 可升星 5 · 已滿星 2       點卡牌睇詳情 · 撳「升星」直接升星 │
├────────────────────────────────────────────────────────────────────────────┤ 148
│  ┌────┐ ┌────┐ ┌────┐ ┌────┐ ┌────┐ ┌────┐ ┌────┐ ┌────┐               │
│  │ 176│ │    │ │    │ │    │ │    │ │    │ │    │ │    │  4 行 × 150      │
│  │×150│ │    │ │    │ │    │ │    │ │    │ │    │ │    │  gap 8           │
│  └────┘ └────┘ └────┘ └────┘ └────┘ └────┘ └────┘ └────┘               │
│  ... 共 4 行；x=68..1532、y=148..772；filter 少卡時垂直置中               │
├────────────────────────────────────────────────────────────────────────────┤ 788
│ ▌ 點樣升星？／最新開箱 ×3                        [規則／機率] 或 [清除]  │ Dock 788–884
│ ▌ 兩行精簡規則／三張 465×54 結果 tray                                   │
└────────────────────────────────────────────────────────────────────────────┘ 900
```

**區域 Rect2 總表**

| 區域 | Rect2 | 備註 |
|---|---|---|
| 內容左右界 | x=68..1532（w=1464） | Header、Toolbar、Grid、Dock 全部對齊呢兩條線 |
| Header | y=0..72 | 標題 x=68；右側按鈕群右界 1532 |
| Toolbar | y=72..144 | 篩選 chips y=82..116；info line baseline 136 |
| Grid 顯示區 | Rect2(68, 148, 1464, 624) | 8 欄 × 176 + 7×8 = 1464；4 行 × 150 + 3×8 = 624 |
| 卡牌 | 176×150，gap_x 8、gap_y 8 | 見 §5.1.4、§5.4 公式 |
| 底部 Dock | Rect2(68, 788, 1464, 96) | 距 grid 16px；距畫面底 16px |
| 詳情 modal | Rect2(568, 140, 464, 620) | 沿用現有 |
| 規則 modal | Rect2(500, 160, 600, 580) | 新增，見 §5.1.6 |

#### 5.1.2 Header（y=0..72）

| 元素 | Rect2／位置 | 內容／字級 | 狀態 |
|---|---|---|---|
| 標題 | x=68、baseline y=46 | `卡牌收藏`，28px，`#ffd166`，left | 固定 |
| 寶箱狀態 chip | `Rect2(864, 16, 160, 40)` | fill `#1c2942`、1px border `#2c3b5e`；細 chest glyph 22×22 喺 (876, 25)；文字 `寶箱 ×%d`，16px，`#e8edf7`，x=904、baseline 42；N=0 時文字 `#a9b6cf` | normal；唔可點（狀態顯示） |
| 開寶箱主 CTA | `Rect2(1032, 12, 212, 48)` | 文字 `開寶箱（Space）`，15px，置中；enabled：fill `#8a6a25`、border 1.5px `#ffd166`、text `#fff4d6`；hover fill `#a17f2e`；pressed fill `#6f551d`；disabled：fill `#1a2438`、border `#2c3b5e`、text `#8794ad` | enabled = `meta.chests() > 0`；disabled 仍然收到 click → 現有 toast「冇寶箱喇！去打返場就有」＋ error sfx |
| 去揀牌組 | `Rect2(1252, 16, 156, 40)` | `去揀牌組`，14px，置中；fill `#2d4a7a`、border 1px `#4c8fd6`、text `#e8edf7`；hover `#3a5c94`；pressed `#243d66` | 永遠 enabled；click → `_open_deck()`，並記住 return context（由牌組返回時返收藏） |
| 返回 | `Rect2(1416, 16, 116, 40)` | `返回（Esc）`，14px；fill `#3a4358`、border 1px `#5a6888`、text `#e8edf7`；hover `#4a5570`；pressed `#2f374a` | 永遠 enabled；click → `screen = SCREEN_MENU`（現有行為）；Esc 同效，但 overlay 開住時 Esc 先閂 overlay |

- 按鈕間距 8px：chest chip 右界 1024 → CTA 1032；CTA 右界 1244 → 去牌組 1252；去牌組右界 1408 → 返回 1416；返回右界 1532。
- 唔再喺 header 放 `寶箱 ×N` 獨立文字；由 chip 取代（寶箱數同開箱掣相鄰，形成「數量 → 行動」pair）。
- CTA 闊 212、高 48，係全頁最大按鈕；即使 disabled 都保留位置，唔好令 header 跳位。

#### 5.1.3 Toolbar 同篩選（y=72..144）

| 元素 | Rect2／位置 | 內容／字級 | 狀態 |
|---|---|---|---|
| 「篩選」label | x=68、baseline 103 | `篩選`，12px，`#8a97b3` | 固定 |
| 分類 chips（7 個） | `Rect2(112 + 80k, 82, 72, 34)`，k=0..6 | 名稱沿用 `COLLECTION_FILTERS`：`全部 / 塔 / 木 / 銅 / 銀 / 金 / 鑽`；13px，置中；最後一個右界 664 | normal：fill `#1c2942`、border 1px `#2c3b5e`、text `#a9b6cf`；hover fill `#26375a`、border `#4c8fd6`、text `#e8edf7`；pressed fill `#243d66`；active（`collection_filter == fid`）：fill `#2d4a7a`、border 2px `#ffd166`、text `#e8edf7`；click 設 `collection_filter = fid`（radio；active 再 click 不變） |
| 快速篩選 chip | `Rect2(1336, 82, 196, 34)` | `★ 可升星 %d`（`%d` = 全池 ready 數 R），13px，置中 | 獨立 filter mode `collection_filter = "ready"`，同分類 chips 互斥（一揀就換）；**off + R>0**：fill `#1c2942`、border 1px `#2c3b5e`、text `#ffd166`；hover fill `#26375a`、border `#ffd166`、text `#fff4d6`；pressed fill `#243d66`；**on**：fill `#8a6a25`、border 2px `#ffd166`、text `#fff4d6`；**off + R==0**：fill `#131b2e`、border 1px `#22304a`、text `#8794ad`，click no-op（disabled）；**on + R==0**：保留 on 外觀（讓玩家睇到空狀態再切走），click 切返 `all`；**on 再 click**：切返 `all`（toggle） |
| 狀態摘要 | x=68、baseline 136 | `顯示 %d／32 張 · 可升星 %d · 已滿星 %d`（顯示張數 N／32；R、M 永遠係全池數字），12px，`#a9b6cf` | 每次 state 變即時更新；N=0 時仍顯示實際 R／M |
| 操作提示 | 右對齊 x=1532、baseline 136 | `點卡牌睇詳情 · 撳「升星」直接升星`，12px，`#8a97b3`（用 `_text_right`） | 固定；同摘要至少留 24px 間距 |

- 移除舊資訊字串嘅「塔 12（Q–Y）· 怪獸 20（各階 4）· 寶箱權重」：Q–Y 屬對戰教學；卡池分佈由篩選 chips 呈現；權重搬去「規則／機率」modal（§5.1.6）。
- `collection_filter` 仍用原有 7 個 id；新增第 8 個 id `"ready"`。`_collection_filtered_ids()` 對 `"ready"` 的處理：
  - `out = []`；for `cid` in `GameData.ALL_CARD_IDS`：if `meta.can_star_up(cid)` → append。保持原順序。
- 切換 filter 時：`hover_pos` 自然更新；如舊 filter 有 hover 卡、新 filter 無，唔好殘留 hover 視覺（hover 由當前 card rect 即時計算即可）。
- `"ready"` 係畫面 state；離開收藏頁再入（`_open_collection()`）重設為 `"all"`，唔持久化。

#### 5.1.4 卡牌 grid 同卡面 anatomy

**Grid**
- 容器：Rect2(68, 148, 1464, 624)。
- 欄數：`n > 16 → 8`；`n > 8 → 6`；`n <= 8 → max(1, n)`（最多 8 張排一行）。n=0 由空狀態處理。
- 每行各自水平置中（ragged 行唔會靠左）；整組垂直置中於 grid 顯示區，但 n ≤ 4 時預留下方 summary panel（見下）。
- 卡 176×150、gap 8；n=32 時 x=68..1532、y=148..772（8×4）。
- 卡 hover 視覺向上抬 2px（hit test 仍用未抬起嘅 rect）；n=32 第一行抬起後 y=146，仍然低過 info line 文字底部（~139）。
- n ≤ 4 時喺卡列下方 24px 畫 **filter summary panel**：`Rect2(520, row_bottom + 24, 560, 72)`；fill `#101828`、border 1px `#2c3b5e`；左側 4px accent bar（tier filter 用該階 tier color；ready filter 用 `#ffd166`）；內容：
  - 標題 x=544、baseline panel_y+26，14px：
    - tier filter：`木階怪獸 · 4 種`（顏色 = tier color lightened 0.15）
    - ready filter：`可升星卡牌 · %d 種`（`#ffd166`）
  - 第 1 行 x=544、baseline panel_y+45，12px `#a9b6cf`：
    - tier filter：`寶箱權重 %d · 升星需要 %d／%d 複製`（例：`寶箱權重 45 · 升星需要 10／20 複製`；每張卡權重，見 §5.4）
    - ready filter：`撳卡上「升星」即可消耗複製升星（數值 ×1.15／×1.30）`
  - 第 2 行 x=544、baseline panel_y+63，11px `#8a97b3`：
    - tier filter：`此階可升星 %d 種 · 已滿星 %d 種`（計 shown 4 張）
    - ready filter：`升星後數值提升；3★ 解鎖局內 Lv4`
  - n=4 計算：row y=337..487，panel y=511..583；整個 block（337..583）垂直置中於 148..772。
- n=5..8（單行、無 summary）：row y = 148 + (624−150)/2 = 385（5 張時 x=68? 計：5*176+4*8=912，x=344；8 張 x=68）。n=12（塔）：6 欄，兩行各 6 張，x=252..1348，y0=306；row2 y=464..614。n=9..16：6 欄，row1 6 張、row2 餘數置中。

**卡面 anatomy（座標相對卡牌左上角 x,y；w=176、h=150）**

| 元素 | 位置／Rect2 | 內容 | 顏色／字級 |
|---|---|---|---|
| 卡底 | 全卡 | fill `#131b2e`；border 1px：塔 `#2c3b5e`、怪獸 `accent.darkened(0.25)` | 狀態覆寫見 §5.3 |
| 頂 accent 條 | `Rect2(x+2, y+2, 172, 4)` ＋ y+6 1px highlight | accent；highlight 用 `Color(accent, 0.35)`（保留現有做法） | 塔 `#4c8fd6`；怪獸 = tier color |
| Icon | `Rect2(x+10, y+12, 56, 54)` | `battle_view.draw_icon(self, rect, kind, card_id, max(1, stars), accent.lightened(0.25), anim_time)` | 沿用現有；唔改 icon 美術 |
| 卡名 | x+80、baseline y+30 | `_fit_text(name, 86, 16)`；最大寬 86px | 16px，`#e8edf7` |
| 星級 | x+80、baseline y+49；每粒 pitch 14px（x+80、x+94、x+108） | 3 粒 `★`；亮 = `#ffd166`，暗 = `#33415d`；逐粒用目前 stars 畫 | 13px |
| 飛行 tag | 右對齊 x+166、baseline y+49 | 只在 `GameData.is_flying(card_id)` 顯示 `飛行` | 11px，`#7dd3fc` |
| 副資訊 | x+80、baseline y+67 | `_fit_text(text, 86, 11)`；塔：`%d 金 · %s`（tag 沿用現有邏輯：`可對空`／`只打地面`／`支援塔`）；怪獸：`%s階 · 收入 +%d` | 11px；塔 `#a9b6cf`；怪獸 = tier color |
| 分隔線 | (x+10, y+77) → (x+166, y+77)，1px | — | `#22304a` |
| 進度左字 | x+10、baseline y+93 | 未夠／可升：`複製 %d／%d`；滿星：`3★ 滿星` | 11px；未夠 `#a9b6cf`；可升 `#ffd166`；滿星 `#7ee787` |
| 進度右字 | 右對齊 x+166、baseline y+93 | 未夠：`差 %d 張`；可升：`可升星 ↑`；滿星：`解鎖 Lv4` | 11px；未夠 `#8a97b3`；可升 `#ffd166`；滿星 `#7ee787` |
| 進度條 | `Rect2(x+10, y+99, 156, 6)` | track fill `#0b1324`、border 1px `#2c3b5e`；fill 寬 = `max(4, 156 * pct)`（pct>0 時），pct = `clamp(copies / next_cost, 0, 1)`；滿星 = 全滿 | fill：未夠 accent（塔 `#4c8fd6`／怪獸 tier color）；可升 `#ffd166`；滿星 `#7ee787`；頂 2px `Color(1,1,1,0.16)` highlight（optional） |
| 升星掣 | `Rect2(x+10, y+112, 156, 30)` | 文字置中、13px；見下三態 | 見下 |
| `NEW` badge | `Rect2(x+6, y+54, 36, 16)` | 只在開箱結果卡顯示；fill `#7dd3fc`、border 2px `#0b1020`、文字 `NEW` 9px `#07131c` 置中 | 疊喺 icon 左下角；重複抽到同一張只畫一次 |

**升星掣三態（卡面）**

| 狀態 | 條件 | fill / border / text | 文字 | 互動 |
|---|---|---|---|---|
| 可升星（ready） | `next_cost >= 0 and copies >= next_cost` | fill `#ffd166`／border 1px `#fff0b8`／text `#1a1406`；hover fill `#ffe08a`；pressed `#d9ad4c` | `升星（%d 複製）`（13px） | click → `_try_star_up(card_id)`；唔開詳情 |
| 未夠 | `next_cost >= 0 and copies < next_cost` | fill `#1a2438`／border `#2c3b5e`／text `#8794ad` | `仲差 %d 張`（12px） | 視覺 disabled、唔 hover 變色；click 仍然路由去 `_try_star_up()` → 現有 toast 講原因＋ error sfx，唔改狀態（唔會開詳情） |
| 已滿星 | `next_cost < 0`（stars ≥ 3） | fill `#12261f`／border 1px `#2f7d4f`／text `#7ee787` | `已滿星 · 3★`（12px） | 視覺 disabled；click → 現有 toast「已經滿星」＋ error sfx；唔開詳情 |

- 進度顯示：copies 可以超過 next_cost（例：`複製 12／10`），照實顯示原始 copies，唔 cap 顯示值（bar pct 才 cap 100%）；升星後 `meta.star_up()` 扣 cost、餘數保留、下一門檻變 3★ cost（例：10/20 → 升 2★ 後 0/20；若 20/10? 不可能 cost 固定；例如 25/10 → 升 2★ 後 15/20）。
- 文字量度：所有 `_text` 字串先用 `_fit_text` 限制寬度；若「差 123 張」或 4 字卡名超寬，用 ellipsis 並確保唔撞右邊界。
- 卡面唔再顯示：怪獸 `×N 隻`（搬去詳情 popup，已有）、`星級文字`（改逐粒星）、`可升星` 重複字（右字已寫）、`已滿星 · 解鎖 Lv4` 同時放喺進度左字／右字／掣（而家：左 `3★ 滿星`、右 `解鎖 Lv4`、掣 `已滿星 · 3★`，三者各司其職）。
- 塔副資訊「支援塔」沿用現有判定：`anti_air` → 可對空；elif `damage > 0 or ground_only` → 只打地面；else → 支援塔。實際結果：箭塔／冰塔／哨塔／電塔／狙擊塔／雙管塔 = 可對空；砲塔／毒塔／火焰塔／破甲塔 = 只打地面；增幅塔／金庫塔 = 支援塔。

#### 5.1.5 底部 Dock（Rect2(68, 788, 1464, 96)）

Dock 外框：fill `#101828`、border 1px `#2c3b5e`；左右 padding 16；頂部距 grid 16。有兩個互斥狀態：

**A. 預設狀態（`collection_reveal.is_empty()`）**

| 元素 | 位置 | 內容／樣式 |
|---|---|---|
| Accent bar | `Rect2(84, 804, 4, 64)` | fill `#4c8fd6` |
| 標題 | x=100、baseline 819 | `點樣升星？`，14px，`#ffd166` |
| 第 1 行 | x=100、baseline 842 | `完成對戰送寶箱 ×1；每箱抽 3 張未滿 3★ 卡，每張 +1 複製；複製夠就升星。`，13px，`#cfd8ea` |
| 第 2 行 | x=100、baseline 864 | `升星需求：木／銅 10／20 · 銀 8／16 · 金 6／12 · 鑽 4／8 · 塔 10／20　｜　3★ 解鎖局內 Lv4`，12px，`#8a97b3` |
| 規則掣 | `Rect2(1404, 824, 112, 36)` | `規則／機率`，13px 置中；fill `#2a3348`、border 1px `#4a5878`、text `#e8edf7`；hover fill `#3a4662`、border `#6b7c9e`；pressed `#222a3a`；click → 開 `overlay = "collection_rules"`，sfx click |

- 兩行文字最右只會到 x≈760，唔會撞規則掣（x=1404）；規則掣右界 1516（距 dock 右邊 16）。
- 舊 220px 規則段全部拆走：寶箱完整權重／全滿 fallback 等入規則 modal（§5.1.6）。

**B. 開箱結果狀態（`not collection_reveal.is_empty()`）**

| 元素 | 位置 | 內容／樣式 |
|---|---|---|
| Accent bar | `Rect2(84, 802, 4, 68)` | fill `#ffd166` |
| 標題 | x=100、baseline 813 | `最新開箱 ×%d · 每張 +1 複製`（%d = reveal.size()，通常 3），12px，`#ffd166` |
| 清除掣 | `Rect2(1452, 796, 64, 24)` | `清除`，11px，置中；text `#a9b6cf`；hover text `#e8edf7`、fill `#1c2942`、border 1px `#4c8fd6`；pressed `#26375a`；click → `collection_reveal.clear()`（同時清 `NEW` badge，回預設 dock），sfx click |
| 結果 tile ×j（j=0..2） | `Rect2(100 + 475j, 820, 465, 54)` | 見下；j=0 x=100..565、j=1 575..1040、j=2 1050..1515；高 54、gap 10 |

**Reveal tile anatomy（相對 tile x,y；w=465、h=54）**
- fill `#1c2942`；border 1px accent darkened 0.15（塔 `#4c8fd6`；怪獸 tier color）＋頂 accent bar `Rect2(x+2, y+2, 461, 3)`。
- Icon：`Rect2(x+8, y+7, 40, 40)`，用 `battle_view.draw_icon(..., kind, cid, max(1, stars), accent.lightened(0.25), anim_time)`；星級用 reveal item 入面嘅 `stars`。
- 名：x+56、baseline y+21，`_fit_text("＋" + name, 130, 14)`，14px `#e8edf7`；跟住喺名右邊（用 `_text_w` 計）畫 tag：`塔` 或 `%s階`（11px，accent lightened 0.25）。例：`＋苔蘚怪` 後加 `木階`。
- 狀態行：x+56、baseline y+40，11px，`_fit_text(line, 399, 11)`；依 reveal item 當時數據：
  - 滿星（`stars >= 3`）：`複製 +1 · 已滿星（3★）`，`#7ee787`
  - 可升星（`stars < 3` 且 `copies >= next_cost`）：`複製 +1 · 而家 %d／%d · 可升星！`，`#ffd166`
  - 未夠：`複製 +1 · 而家 %d／%d · 差 %d 張`，`#a9b6cf`
- Tile 互動：整塊 clickable → 開該卡詳情 modal（用 reveal item 嘅 card_id）；hover fill `#26375a`、border 提亮至 accent；pressed `#26375a`；唔直接升星（升星入口留喺 grid 金掣／詳情，避免同 revealed 舊 copies 混淆）。
- 同一箱抽到同一張卡兩次：reveal array 會有兩個 item（`copies` 逐次遞增），照畫兩個 tile；grid 嘅 `NEW` badge 只畫一次。Tile 顯示嘅 `copies` 用 meta 回傳當時值（唔好全部改寫成最終值）。
- 進入動效（optional，見 §5.3）：tile 由 y+8 淡入上移，每張 delay 60ms、180ms；NEW badge 同時出現。
- 開箱成功時：`collection_filter = "all"`（強制返全覽，確保新卡可見）；`collection_reveal = reveals`；`NEW` badge 集合 = reveal 內 card_id 去重；dock 進 reveal 狀態；grid 新卡播 600ms 邊框 pulse。
- 清除、離開收藏頁、下次開箱：`NEW` badge 清空／被新 reveal 取代。`collection_reveal` 本身照現有邏輯只喺 `_open_collection()` 清空；但 filter 每次入頁重設 all。

#### 5.1.6 規則 modal（新增 `overlay = "collection_rules"`）

- 觸發：預設 dock「規則／機率」掣；關閉：Esc、右上 ×、底部「閂埋」掣、點 panel 外背景（唔好將點 panel 內當關閉）。
- Scrim：全畫面 `Color(0.016, 0.024, 0.051, 0.78)`（同詳情一致）。
- Panel：`Rect2(500, 160, 600, 580)`；fill `#131b2e`、border 2px `#2c3b5e`、頂 4px accent bar `#4c8fd6`。
- 標題：`收藏規則／寶箱機率`，24px `#ffd166`，置中 x=800、baseline 214。
- 關閉掣：`Rect2(1054, 172, 32, 32)`，`×` 16px；hover fill `#1c2942`、border `#4c8fd6`。
- 內容區：x=530、寬 540；section heading 15px `#ffd166`；body 13px `#cfd8ea`，20px 行距；用 `_wrap_text(..., 540, 13)`；內容：
  1. **開箱**（heading baseline 260；body 由 284 起，最多 4 行）
     - `完成對戰（被淘汰或打到最後）送寶箱 ×1；每個寶箱抽 3 張未滿 3★ 嘅卡，每張 +1 複製；如果全部卡都已 3★，會改為抽全卡池，複製照樣累積。`
     - `每張怪獸卡權重：木 45／銅 27／銀 16／金 9／鑽 3；每張塔卡 25（只抽未滿 3★ 卡）。`
  2. **升星**（heading baseline 382；body 由 406 起，最多 3 行）
     - `複製夠就可以撳「升星」升 1 星（最高 3★），會消耗所需複製：木／銅階 10／20；銀階 8／16；金階 6／12；鑽階 4／8；塔 10／20。`
     - `多次抽到同一張卡會累積複製；升星後多出嘅複製會保留。`
  3. **升星效果**（heading baseline 484；body 由 508 起，最多 2 行）
     - `數值倍率：塔（傷害與生命）／怪獸（生命）×1.15（2★）／×1.30（3★）。3★ 解鎖局內 Lv4。`
     - `以上數值同 GameData／Meta 一致；今次改版唔改任何費用、收入、權重或平衡。`
- Footer：主掣 `Rect2(730, 624, 140, 40)`，`閂埋（Esc）`，14px，fill `#2d4a7a`、border `#4c8fd6`；hover `#3a5c94`；hint 置中 x=800、baseline 700，12px `#8a97b3`：`規則同現有 GameData 一致；Esc 或點背景閂埋`。
- 實作備註：body 內容如果 `_wrap_text` 超過上述行數，要縮短文案或縮 1px 字，唔可以溢出 panel（panel 底 740；footer hint 700）。`overlay` 檢查次序要喺 `card_detail` 之前／互相 exclusive；開規則 modal 時 grid 唔再收 click。

#### 5.1.7 詳情 popup（沿用 Rect2(568, 140, 464, 620)，只改四點）

保留 `_draw_card_detail()` 全部結構、座標、資料同操作（標題列、舞台 150、屬性 2×3、特性、星級軌、複製進度、加成、hint、←／→／U／Esc／Enter／Space）。只改：

1. **關閉掣熱區**：`_card_detail_close_rect()` → `Rect2(mx+mw-42, my+8, 32, 32)`（= `Rect2(990, 148, 32, 32)`，原本 `992,149,26,26`）；畫 `×` 照舊 16–18px 置中；normal fill `#3a4358`、hover `#4a5570`、border `#5a6888`；背景 click 關閉照舊。
2. **升星掣**：`_card_detail_star_rect()` → `Rect2(mx+20, my+538, mw-40, 34)`（= `Rect2(588, 678, 424, 34)`；原本 y=680、h=32，底部一樣 712）。三態同卡面升星掣一套色票：
   - ready：fill `#ffd166`、border 1px `#fff0b8`、text `#1a1406`、14px、label `升星到 %d★（消耗 %d 複製）`；hover `#ffe08a`；pressed `#d9ad4c`。
   - 未夠：fill `#1a2438`、border `#2c3b5e`、text `#8794ad`、label `複製不足（仲差 %d 張）`；click 照現有 → toast 原因。
   - 滿星：fill `#12261f`、border `#2f7d4f`、text `#7ee787`、label `已滿星（最高 3★）`。
3. **進度／加成顏色**：進度文字可升由 `COL_GOOD` 改 `#ffd166`（金），滿星 `#7ee787`（綠）；進度 bar fill：未夠 accent、可升 `#ffd166`、滿星 `#7ee787`；加成行由 `#9fb0cc` 改 `#a9b6cf`。星級軌維持金。
4. **underlying selected 卡**：詳情打開時，grid 中 `collection_selected` 嘅卡畫 2px `#e8edf7` 邊框（會被 scrim 壓暗，但保持語意一致；亦方便將來 B 方向重用）。

- 操作維持：卡身 click 開詳情；←／→（A／D）用現時 `_collection_filtered_ids()` 順序切換（如果 filter=ready，就喺可升星 subset 內循環）；U 升星；Esc／Enter／Space／×／點背景關閉；overlay 開住時 Space 唔會開箱（現有 overlay 路由已如此）。
- 詳情內升星成功：即時更新星級、進度、掣、加成；toast＋sfx `star_up` 照舊；`collection_reveal` 入面同 card_id 嘅 item `copies`／`stars` 照現有邏輯更新（L1574–1577）；optional 360ms 金色圈動效（§5.3）。

#### 5.1.8 空狀態

**A. Filter 後 0 張（v0.6 只會喺 `collection_filter == "ready"` 且 R==0 時出現）**
- Grid 顯示區中央 panel：`Rect2(520, 378, 560, 164)`；fill `#101828`、border 1px `#2c3b5e`。
- 星星 icon：`★` 22px `#ffd166`，置中 x=800、baseline 404（裝飾用）。
- 標題：置中 x=800、baseline 432，18px `#e8edf7`；ready filter：`而家冇卡可以升星`；其他 filter（未來）：`呢個篩選暫時冇卡`。
- 副標：置中 x=800、baseline 456，13px `#a9b6cf`；ready：`開寶箱儲多啲複製，夠數就可以升星。`；其他：`試下切換其他篩選。`
- 主掣：`Rect2(700, 470, 200, 40)`，`睇全部卡`（其他 filter：`重設篩選`），14px，fill `#2d4a7a`、border `#4c8fd6`、text `#e8edf7`；hover `#3a5c94`；click → `collection_filter = "all"`，sfx click。
- 空狀態出現時：grid 唔畫卡；dock（預設／reveal）照常顯示；快速 chip 維持 on（R=0）畀玩家清楚見到係 filter 結果；info line 顯示 `顯示 0／32 張 · 可升星 0 · 已滿星 M`。
- Trigger 時序：例如 filter=ready 剩 1 張，玩家撳金掣升星後 R 變 0 → 下一 frame 顯示空狀態；toast 升星成功照出。

**B. 真正冇卡（未來未擁有模型；v0.6 唔會觸發）**
- 同位置 panel；標題 `仲未有卡`；副標 `去打一場、開寶箱收集卡牌。`；主掣 `返回主選單`。
- 今次只需喺 `ids.is_empty()` 分支分辨：`collection_filter == "ready"` 或原本 7 個 filter → A；若將來有 `owned == 0` 狀態 → B。唔需要為 B 加資料。

**C. 寶箱 = 0**：唔係 grid 空狀態；header CTA 用 disabled 視覺，click 出 toast（見 §5.1.2）。

**D. Reveal 為空**：唔係空狀態；dock 顯示預設提示（見 §5.1.5）。

#### 5.1.9 主要流程

1. **入收藏頁**：主選單 → `SCREEN_COLLECTION`；`collection_filter = "all"`；`collection_reveal` 照現有 `_open_collection()` 清空；hover 清空；focus 無。
2. **搵可升星卡**：撳 `★ 可升星 N` → filter=`ready`，grid 只顯示 `meta.can_star_up()` 卡（R 張）；分類 chips 全部 off；撳金掣直接升星，或撳卡身睇詳情。再撳 `★ 可升星 N` → 返回 `all`。
3. **篩選階級**：撳 `木` → 4 張木階怪獸單行置中（y=337）+ 下方 summary panel（權重 45、成本 10／20、此階可升／滿星數）；撳 `全部` 返回 8×4。
4. **開箱**：撳 `開寶箱（Space）` 或 Space／Enter（無 overlay 時）：
   - 失敗（chests ≤ 0 或 `meta.open_chest()` 回空）：toast＋ error sfx，版面不變。
   - 成功：`meta.open_chest()` 回 3 個 item；`collection_filter = "all"`；`collection_reveal = reveals`；dock 切 reveal；grid 標 `NEW` + 600ms 邊框 pulse；reveal tiles 進場；sfx `chest`；toast `開咗 1 個寶箱：+3 張卡`（沿用現有文案）；header chip 寶箱數即時 −1。
   - 連續開箱：再撳 CTA / Space（如果仍有箱）→ 新 reveal 取代舊 reveal；`NEW` 只保留最新一批；舊 reveal tile 消失。
   - 清除：撳 dock `清除` → 回預設 dock；`NEW` 消失；filter 不變。
5. **由 grid 升星**：撳可升星卡金掣 → `_try_star_up(id)` 即時（無確認 dialog，維持現有手動升星模式）；成功後 copies／stars 更新、toast＋ `star_up` sfx、金框／金掣重新計算、R／M 更新、reveal 對應 item 更新；如 filter=ready 而該卡不再 ready → 卡消失；R 變 0 → 空狀態。
6. **睇詳情**：撳卡身任何非升星掣區域 → 詳情 modal；←／→ 切換；U／掣升星；關閉返 grid（filter 保持）。
7. **去揀牌組**：撳 header `去揀牌組` → `_open_deck()`；新增 return context（例：`deck_return_screen = SCREEN_COLLECTION`）；牌組頁返回掣／Esc 返回收藏（原路徑由主選單入牌組就返主選單）；返到收藏時 filter／reveal／NEW 保持原狀；牌組頁本身唔改。
8. **睇規則**：撳 dock `規則／機率` → 規則 modal；Esc／×／閂埋／點背景 → 返 grid（filter、reveal 不變）；modal 開住時 Space／Enter 唔會開箱。
9. **返回**：header `返回（Esc）` 或無 overlay 時 Esc → 主選單（現有行為）。

#### 5.1.10 滑鼠命中次序同鍵盤

**Mouse click 次序（`_click_collection(pos)` 建議流程）**
1. 若 `overlay == "collection_rules"`：先 check 關閉掣、閂埋掣、panel 外背景（關閉）；return。
2. 若 `overlay == "card_detail"`：照現有 modal click 邏輯（關閉、升星掣、背景）；return（唔好跌落 grid）。
3. 收藏頁 base：
   1. `_collection_back_rect()` → menu
   2. `_collection_deck_rect()` → 去牌組（記 return context）
   3. `_collection_open_rect()` → `_open_chest()`
   4. filter chips k=0..6（`_collection_filter_rect(k)`）→ 設 filter
   5. `_collection_ready_rect()` → 快速 filter toggle 邏輯（見 §5.1.3；off+R==0 時直接 return no-op）
   6. `_collection_rules_rect()`（只在預設 dock 啟用）→ 開規則 modal
   7. 若有 reveal：`_collection_reveal_clear_rect()` → 清 reveal；再 check 3 個 `_collection_reveal_tile_rect(j)` → 開該卡詳情
   8. 若 ids 空：check 空狀態主掣 → `collection_filter = "all"`
   9. 逐張卡 i：先 `_collection_star_rect(i)`（卡內升星掣，不管 enabled）→ `_try_star_up(id)`；再 `_collection_card_rect(i)` → `_open_card_detail(id)`；return。
4. 其他區域：no-op。

**鍵盤**
- 收藏頁 base（無 overlay）：Space／Enter／KP_Enter → `_open_chest()`；Esc → 返回主選單。維持現有，不加 grid 方向鍵。
- 規則 modal：Esc → 關閉（sfx click）；Enter／Space no-op；其他鍵忽略。
- 詳情 modal：維持現有（←／→／A／D 切換、U 升星、Esc／Enter／Space 關閉）。
- 注意：overlay 開啟時 key handler 要先處理 overlay，唔可以觸發 `_open_chest()`。

**新 helper 建議命名（實作自由，但保持單一來源）**
- Rects：`_collection_chest_chip_rect()`、`_collection_open_rect()`（改新 Rect2）、`_collection_deck_rect()`、`_collection_back_rect()`（改新 Rect2）、`_collection_filter_rect(k)`（改新）、`_collection_ready_rect()`、`_collection_rules_rect()`、`_collection_summary_rect(n)`、`_collection_empty_cta_rect()`、`_collection_reveal_clear_rect()`、`_collection_reveal_tile_rect(j)`、`_collection_rules_close_rect()`、`_collection_rules_done_rect()`、`_collection_rules_panel_rect()`。
- Rect2 舊名保留（`_collection_star_rect`、`_collection_card_rect`、`_collection_detail_rect`、`_card_detail_close_rect`、`_card_detail_star_rect`）但更新數值／新增 `n` 參數。
- State：`collection_filter`（加 `"ready"`）、`collection_reveal`（現有）、`collection_selected`（現有）、`overlay`（加 `"collection_rules"`）、`collection_new_pulse_start`（時間，用於 `NEW` pulse）、`collection_reveal_anim_start`（tile 進場；可選）、`collection_card_anim`（可選）／`deck_return_screen`。
- `_collection_card_rect(i)` 需要知道當前 ids 數量；建議先 `var ids = _collection_filtered_ids()` 傳入 helper 或暫存，避免每張卡重算 filter。`_collection_star_rect(i)` 跟住新卡幾何。

### 5.2 視覺

#### 5.2.1 色彩 token

**沿用現有 `GameData.COL_*`／accent**

| Token | Hex | 用途 |
|---|---|---|
| `COL_BG` | `#0b1020` | 全頁背景（motes 照現有 `_draw_motes()`） |
| `COL_PANEL` | `#131b2e` | 卡底、modal 底 |
| `COL_PANEL_LIGHT` | `#1c2942` | 卡 hover、tile 底、chip 底 |
| `COL_PANEL_HI` | `#26375a` | 卡／chip hover、tile hover |
| `COL_BORDER` | `#2c3b5e` | 一般邊框、分隔、track border |
| `COL_TEXT` | `#e8edf7` | 主文字／卡名 |
| `COL_MUTED` | `#8a97b3` | 三級提示文字 |
| `COL_GOLD` | `#ffd166` | 主標題、星級、可升星語意、ready fill |
| `COL_GOOD` | `#7ee787` | 已滿星語意、成功 |
| `COL_WARN` | `#f6a04d` | 現有 warning（toast）；唔用嚟做升星狀態 |
| `COL_BAD` | `#ff6b6b` | 現有錯誤 |
| tower accent | `#4c8fd6` | 塔卡 accent、塔 UI、規則 modal 頂條 |
| flying | `#7dd3fc` | 飛行 tag、NEW badge |
| tier wood | `#a3b18a` | 木階 |
| tier bronze | `#c98b5a` | 銅階 |
| tier silver | `#c7d2e0` | 銀階 |
| tier gold | `#ffd166` | 金階 |
| tier diamond | `#8be9fd` | 鑽階 |

**新增 local token（可放 `GameData` 或 `main.gd` const；命名以下為建議）**

| Token | Hex | 用途 |
|---|---|---|
| `COL_SUBTEXT` | `#a9b6cf` | 卡副資訊、進度左字、info line、body text（比 MUTED 光，12px 以下都用佢） |
| `COL_BORDER_DEEP` | `#22304a` | 卡內分隔線、disabled chip border |
| `COL_TRACK` | `#0b1324` | 進度 bar track |
| `COL_DISABLED_BG` | `#1a2438` | disabled 掣底、未夠掣底 |
| `COL_DISABLED_TEXT` | `#8794ad` | disabled 文字（對 `#1a2438` 5.08:1） |
| `COL_CTA_GOLD_BG` | `#ffd166` | 升星主掣（ready） |
| `COL_CTA_GOLD_HOVER` | `#ffe08a` | 升星 hover |
| `COL_CTA_GOLD_PRESSED` | `#d9ad4c` | 升星 pressed |
| `COL_CTA_GOLD_BORDER` | `#fff0b8` | 升星邊框 |
| `COL_CTA_GOLD_TEXT` | `#1a1406` | 升星文字（對金 12.7:1） |
| `COL_CHEST_BG` | `#8a6a25` | 開箱 CTA 正常 |
| `COL_CHEST_HOVER` | `#a17f2e` | 開箱 CTA hover |
| `COL_CHEST_PRESSED` | `#6f551d` | 開箱 CTA pressed |
| `COL_CHEST_TEXT` | `#fff4d6` | 開箱 CTA 文字（對 `#8a6a25` 4.6:1） |
| `COL_SECONDARY_BG` | `#2d4a7a` | 去牌組、active filter、主掣 |
| `COL_SECONDARY_HOVER` | `#3a5c94` | 次要 hover |
| `COL_SECONDARY_BORDER` | `#4c8fd6` | 次要邊框 |
| `COL_NEUTRAL_BG` | `#3a4358` | 返回、關閉 |
| `COL_NEUTRAL_HOVER` | `#4a5570` | 返回 hover |
| `COL_NEUTRAL_BORDER` | `#5a6888` | 中性邊框 |
| `COL_READY_BORDER` | `#ffd166` | 可升星卡 2px 金框 |
| `COL_MAXED_BG` | `#12261f` | 滿星掣底 |
| `COL_MAXED_BORDER` | `#2f7d4f` | 滿星邊框 |
| `COL_MAXED_TEXT` | `#7ee787` | 滿星文字 |
| `COL_NEW` | `#7dd3fc` | NEW badge、新卡 pulse（同 flying 共用色，語意唔衝突：都係「新奇／空中」冷色提示，面積細） |
| `COL_NEW_TEXT` | `#07131c` | NEW badge 字 |
| `COL_DOCK_BG` | `#101828` | dock、summary、空狀態 panel 底 |
| `COL_SCRIM` | `Color(0.016, 0.024, 0.051, 0.78)` | modal scrim |
| `COL_SELECTED_BORDER` | `#e8edf7` | 被詳情選中嘅卡邊框（2px） |
| `COL_EMPTY_STAR_DIM` | `#33415d` | 未亮星（沿用現有） |

**對比度（用 WCAG 2.1 相對亮度計，供驗收）**
- `#e8edf7` on `#131b2e` = 14.6:1；`#a9b6cf` on `#131b2e` = 8.4:1；`#8a97b3` on `#131b2e` = 5.85:1；`#8a97b3` on `#1c2942` = 4.95:1。
- `#ffd166` on `#131b2e` = 11.9:1；`#7ee787` on `#131b2e` = 11.2:1；`#1a1406` on `#ffd166` = 12.7:1；`#fff4d6` on `#8a6a25` = 4.6:1。
- `#8794ad` on `#1a2438` = 5.08:1；`#a9b6cf` on `#1c2942` = 7.1:1；`#e8edf7` on `#2d4a7a` = 7.5:1；`#7ee787` on `#12261f` = 10.3:1。
- tier 色 on `#131b2e`：木 7.5:1、銅 6.0:1、銀 11.2:1、金 11.9:1、鑽 12.4:1。
- **禁止**用 `#8a97b3` 做 11px 以下主要資訊；11px 用 `#a9b6cf` 或以上。`#8794ad` 只用於 disabled（非必要資訊）。星級暗星 `#33415d` 係裝飾，星數由亮星數目＋詳情文字表達。

#### 5.2.2 字體／字級

全部用 Noto Sans TC（現有 font）。如果現有 load 咗 Medium／Bold 就用；如果只有 Regular，靠 size＋color 分層級，唔好假造 bold（唔用 outline）。以下「建議 weight」係視覺目標，非硬性要求（mockup 用 500／600）。

| 位置 | 字級 | 建議 weight | 顏色 | 備註 |
|---|---|---|---|---|
| 頁標題 `卡牌收藏` | 28px | Bold／600 | `#ffd166` | x=68、baseline 46 |
| Header 寶箱 chip | 16px | Medium | `#e8edf7`／`#a9b6cf`（0 箱） | `寶箱 ×%d` |
| Header 主 CTA | 15px | Medium | `#fff4d6`／`#8794ad` | `開寶箱（Space）` |
| Header 次要掣 | 14px | Medium | `#e8edf7` | `去揀牌組`、`返回（Esc）` |
| 篩選 label | 12px | Regular | `#8a97b3` | — |
| 分類 chip | 13px | Medium | active `#e8edf7`；normal `#a9b6cf` | 72×34 |
| 快速 chip | 13px | Medium | off `#ffd166`、on `#fff4d6`、disabled `#8794ad` | `★ 可升星 N` |
| Info line | 12px | Regular | `#a9b6cf` | — |
| 操作提示 | 12px | Regular | `#8a97b3` | 右對齊 1532 |
| 卡名 | 16px | Medium／600 | `#e8edf7` | max width 86 |
| 卡星級 | 13px | Regular | 亮 `#ffd166`／暗 `#33415d` | pitch 14 |
| 飛行 tag | 11px | Medium | `#7dd3fc` | 右對齊 |
| 卡副資訊 | 11px | Regular | 塔 `#a9b6cf`；怪 tier color | — |
| 進度左／右字 | 11px | Medium（右字）／Regular（左字） | 見 §5.1.4 | 右對齊 |
| 卡升星掣 | 13px（ready）／12px（disabled、滿星） | Medium／600 | 見 §5.1.4 | 置中 |
| NEW badge | 9px | Bold | `#07131c` | 36×16，只作標記；卡狀態另有 gold／cyan 邊框提示 |
| Dock 標題 | 14px（預設）／12px（reveal） | Medium | `#ffd166` | — |
| Dock line1 | 13px | Regular | `#cfd8ea` | 行距 22（baseline 819→842） |
| Dock line2 | 12px | Regular | `#8a97b3` | baseline 864 |
| Dock 掣 | 13px | Medium | `#e8edf7` | 112×36 |
| Reveal tile 名 | 14px | Medium | `#e8edf7` | 最多 130px，加 tag |
| Reveal tile 狀態行 | 11px | Regular | 見 §5.1.5 | max 399 |
| Reveal `清除` | 11px | Regular | `#a9b6cf` | — |
| Summary 標題 | 14px | Medium | tier color／`#ffd166` | — |
| Summary line1／2 | 12px／11px | Regular | `#a9b6cf`／`#8a97b3` | — |
| 空狀態標題 | 18px | Medium | `#e8edf7` | — |
| 空狀態副標 | 13px | Regular | `#a9b6cf` | — |
| 空狀態主掣 | 14px | Medium | `#e8edf7` | 200×40 |
| 規則 modal 標題 | 24px | Bold／600 | `#ffd166` | — |
| 規則 heading | 15px | Medium | `#ffd166` | — |
| 規則 body | 13px | Regular | `#cfd8ea` | 20px 行距 |
| 規則 footer hint | 12px | Regular | `#8a97b3` | — |
| 詳情 modal | 沿用現有 9–21px | — | 見 §5.1.7 | 唔重排 |

#### 5.2.3 間距、線條、角落

- 基準單位 8px；常用 8／10／16／24。
- 頁邊距：左右 68（內容寬 1464）；上 12–16；下 16。
- 卡內 padding：左右 10（x+10）、頂 12、底 8（按鈕底 y+142，卡底 150）。icon 與文字間 14px。
- 卡與卡：8px；grid 與 dock：16px；header 與 toolbar 無硬邊界，靠元素位置分隔（chips top 82、title bottom ~46）。
- 線條：一般邊框 1px；accent 頂條 4px（卡）／3px（reveal tile）；可升星卡框 2px；active chip 框 2px；selected 卡框 2px；分隔線 1px `#22304a`。
- 角落：0px（直角）；唔用圓角、陰影 blur、gradient fill。hover「抬升」用 2px offset，唔用 shadow 疊層（mockup 可用極淡 2px offset 黑底示意）。
- 圖示：全部用現有 `battle_view.draw_icon`；新增 chest glyph（22×22，header chip 用）同 ×／擋星星 glyph 可用 `_draw_rect`／`_draw_line`／`_draw_polyline` 畫，線寬 2px；唔加新 asset 檔。Button 文字（`★`、`↑`、`×`、`+`）用現有 font glyph。
- 插畫方向（只作未來參考，今次唔 production）：原創 Q 版 3/4 俯視（相機 45–60°，現用 ~47°）；左上暖光、右下冷陰影；1–2px 深色外輪廓 `#0b0f1a`；厚實剪影、低頻細節；卡 icon 要喺 56×56 同 40×40 都讀到；商業作品只作風格參考，唔可以描圖、裁切、改色或使用角色／名字。

#### 5.2.4 語意規則（唔好亂用色）

- **金 `#ffd166`**：可升星（框／掣／進度／chip）＋標題＋星級；唔好同時用嚟表示「普通」或「已滿」。
- **青 `#7dd3fc`**：新取得（NEW badge／pulse）＋飛行 tag；面積要細，唔好做背景。
- **綠 `#7ee787`**：已滿星（進度／掣文字）；唔用嚟做「可升星」。
- **tier color**：只用嚟表達怪獸階級（頂條、副資訊、summary accent、reveal tile accent）；塔一律 `#4c8fd6`；唔好用 tier color 畫升星掣（金／綠語意優先）。
- **藍 `#2d4a7a`／`#4c8fd6`**：次要行動（去牌組、active filter、規則閂埋、空狀態 CTA）。
- **灰**：中性（返回、關閉）＋ disabled。
- 一個畫面入面同時最多：1 個主 CTA（開箱）、≤N 個金掣（可升星卡，刻意多，但每張只有一個）、1 個藍次要掣（去牌組）、1 個中性返回。Dock 規則掣用中性深灰藍，唔搶主 CTA。

### 5.3 互動／狀態

#### 5.3.1 狀態矩陣：卡牌（176×150）

| 狀態 | 觸發 | 視覺 |
|---|---|---|
| Normal | 預設 | fill `#131b2e`；border 1px（塔 `#2c3b5e`／怪 tier darkened 0.25）；頂 accent 4px；button 按 ready／未夠／滿星 |
| Hover | 滑鼠喺卡 rect 內（非升星掣） | fill `#1c2942`；border 塔 `#4c8fd6`／怪 accent lightened 0.1；可升星卡 border 2px `#ffe08a`；整體向上移 2px（120ms ease-out）；若 ready，掣 fill `#ffe08a` |
| Pressed | 滑鼠按下卡身 | fill `#26375a`；按下 0–60ms；放開後開詳情（click 制） |
| Selected | `collection_selected == cid` 且 `overlay == "card_detail"` | border 2px `#e8edf7`；其餘同 normal（喺 scrim 下）；升星掣 hover 狀態唔理 |
| Ready | `next_cost >= 0 && copies >= next_cost` | border 2px `#ffd166`；進度左字／右字金；進度 bar 金；掣 fill `#ffd166`／text `#1a1406`；hover 用 `#ffe08a` |
| 未夠 | `copies < next_cost` | 正常 border；進度右字 `差 N 張`；掣 `#1a2438` / text `#8794ad`（disabled 視覺）；hover 掣唔變 |
| 已滿星 | `next_cost < 0` | 3 粒金星；進度左 `3★ 滿星`、右 `解鎖 Lv4`、bar 全滿綠；掣 `#12261f` / border `#2f7d4f` / text `#7ee787`；border 綠？**唔加**（保持一般 border，避免同可升星金框混淆）；hover 同 normal |
| New（reveal 中） | `cid in collection_reveal` | `NEW` badge（36×16，icon 左下）；如非 ready：border 1.5px `#7dd3fc`；如 ready：金框優先；開箱後 0–600ms 外框 pulse `#7dd3fc` alpha 0.9→0（畫喺 rect 外 2px，或者直接 border 色閃；fallback：只保留靜態 NEW badge） |
| Disabled（整張） | 無（grid 卡永遠可撳開詳情）；未來未擁有先用 | 見下「未擁有（預留）」 |
| 未擁有（預留，v0.6 不觸發） | 未來 `owned == false` | fill `#0f1626`；border `#22304a`；icon alpha 0.35（或灰階）；名 `#8a97b3`；3 粒暗星；副資訊唔畫；進度行唔畫；底部顯示 `未擁有` 11px `#8794ad`；整張唔可撳（或 click toast「未擁有」）；今次**唔實作**，只保留 layout 空間概念 |
| Empty（無卡） | ids 空 | 唔畫卡；見 §5.1.8 |

**Conflict resolution（畫卡時優先次序）**：selected > ready border > new border > normal；fill 由 hover／pressed 覆寫；badge 獨立疊加；progress／button 永遠由資料（next_cost/copies/stars）決定，唔受 hover 影響（hover 只影響 fill／邊框／位置）。

#### 5.3.2 狀態矩陣：其他互動元件

| 元件 | Normal | Hover | Pressed／Active | Disabled | Empty |
|---|---|---|---|---|---|
| 分類 chip | fill `#1c2942`、border `#2c3b5e`、text `#a9b6cf` | fill `#26375a`、border `#4c8fd6`、text `#e8edf7` | active：fill `#2d4a7a`、border 2px `#ffd166`、text `#e8edf7`；pressed（未 active）fill `#243d66` | 無 | 無（每粒都有固定張數） |
| 快速 chip `★ 可升星 N` | off + R>0：fill `#1c2942`、border `#2c3b5e`、text `#ffd166` | off：fill `#26375a`、border `#ffd166`、text `#fff4d6`；on：fill `#a17f2e`、border `#ffe08a`、text `#fff7e3` | on：fill `#8a6a25`、border 2px `#ffd166`、text `#fff4d6` | off + R==0：fill `#131b2e`、border `#22304a`、text `#8794ad`，no-op | 無 |
| 開箱 CTA | enabled：fill `#8a6a25`、border 1.5px `#ffd166`、text `#fff4d6` | fill `#a17f2e` | fill `#6f551d`；開箱成功後即時更新內容 | chests==0：fill `#1a2438`、border `#2c3b5e`、text `#8794ad`；click 出 toast＋ error sfx（仍有回饋） | 無 |
| 去牌組 | fill `#2d4a7a`、border `#4c8fd6`、text `#e8edf7` | fill `#3a5c94`、border `#6aa3e8` | fill `#243d66` | 無 | 無 |
| 返回／中性掣 | fill `#3a4358`、border `#5a6888`、text `#e8edf7` | fill `#4a5570` | fill `#2f374a` | 無 | 無 |
| 卡升星掣 | ready：金；未夠：disabled；滿星：綠 disabled（見上表） | ready：`#ffe08a`；disabled 唔變 | ready：`#d9ad4c` | 未夠：fill `#1a2438`、text `#8794ad`；click toast；滿星：fill `#12261f`、text `#7ee787`；click toast | 無 |
| Reveal tile | fill `#1c2942`、border accent dim | fill `#26375a`、border accent | fill `#26375a` | 無 | 無（dock 回預設） |
| Dock 掣（規則） | fill `#2a3348`、border `#4a5878`、text `#e8edf7` | fill `#3a4662`、border `#6b7c9e` | fill `#222a3a` | 無 | 無 |
| Reveal 清除 | text `#a9b6cf`，透明底 | fill `#1c2942`、border `#4c8fd6`、text `#e8edf7` | fill `#26375a` | 無 | 無 |
| 空狀態主掣 | fill `#2d4a7a`、border `#4c8fd6`、text `#e8edf7` | fill `#3a5c94` | fill `#243d66` | 無 | 無 |
| 詳情關閉 × | fill `#3a4358`、border `#5a6888` | fill `#4a5570` | fill `#2f374a` | 無 | 無 |
| 詳情升星掣 | ready 金／未夠 disabled／滿星 disabled，同卡面 | ready `#ffe08a` | ready `#d9ad4c` | 同卡面；click toast | 無 |
| 規則底部閂埋 | fill `#2d4a7a`、border `#4c8fd6` | fill `#3a5c94` | fill `#243d66` | 無 | 無 |

#### 5.3.3 動效時間表

動效用 `anim_time` 或 record 起點計 `t = clamp((now - start)/duration, 0, 1)`；easing 默認 `ease-out`（`1 - (1-t)^2`）或 linear for color。所有動效 **optional**；如果 `_draw()` 或輸入處理成本高，保留靜態最終狀態（fallback 欄），功能唔受影響。唔加 loop 動效（避免 32 張卡同時 animate）。

| 動效 | 觸發 | 內容 | 時間 | Fallback |
|---|---|---|---|---|
| 卡 hover | 滑鼠入卡 | y offset 0→−2px；fill/border 色過渡；ready 掣色過渡 | 120ms ease-out；顏色 80ms | 即時套 hover 色，唔抬升 |
| 按鈕／chip hover | 滑鼠入 | 色提亮／邊框 | 80ms linear | 即時 |
| 按鈕按壓 | mouse down | 變 pressed 色 | 0–60ms | 即時 |
| Filter 切換 | 撳 chip | 新卡 group 淡入 0→1＋上移 4→0px；可選舊卡 80ms 淡出 | 新卡 120ms；stagger 8ms／card，cap 80ms；總 ≤140ms | 即時 re-layout（主要要求係唔好卡頓） |
| 開箱 reveal 進場 | 開箱成功 | dock 內 3 張 tile 由 y+8、alpha 0 → 定位、alpha 1；NEW badge 0.9 scale→1；grid 新卡 border pulse 青 alpha 0.9→0 | tile 每張 180ms，delay 60ms（總 300ms）；badge 120ms；pulse 600ms | 即時顯示 reveal＋NEW badge；pulse 可省 |
| 開箱掣回饋 | click 成功 | 按壓色 60ms → 鬆手；toast 即時 | 60ms | 即時 toast |
| 星級更新（卡面） | 卡面升星成功 | 新亮星由 `#33415d` 過渡 `#ffd166`；可選 card 金框 alpha 0.9→0 360ms；進度 bar 220ms tween | 160–360ms | 即時更新星／進度／掣＋toast（現有行為） |
| 星級更新（詳情） | modal 內升星 | 目標星 node 外圈半徑 10→22px、alpha 0.9→0；progress bar fill 0→新 pct | 360ms／220ms | 即時更新＋toast |
| 詳情開 | 卡身 click | scrim alpha 0→0.78；panel alpha 0→1、scale 0.98→1（或只 fade） | 140ms（scrim 120ms） | 即時 |
| 詳情關 | 關閉 | 反向 | 100ms | 即時 |
| 規則 modal 開／關 | 規則掣／關閉 | 同詳情開／關 | 140ms／100ms | 即時 |
| 空狀態 | filter 變空 | panel fade 0→1 | 120ms | 即時 |
| Toast | 現有 | 沿用現有 `_toast` | 沿用 | — |

#### 5.3.4 音效／回饋

| 動作 | sfx | 視覺回饋 |
|---|---|---|
| filter chip／快速 chip | `click` | chip 轉 active；grid／info 即時更新 |
| 去揀牌組、返回、關詳情、規則閂埋 | `click` | 畫面切換 |
| 開箱成功 | `chest` | dock reveal＋NEW＋toast（現有） |
| 開箱失敗（0 箱） | `error` | toast（現有） |
| 升星成功（卡／modal） | `star_up` | 星／進度／掣更新＋toast（現有）＋optional pulse |
| 升星失敗（掣 disabled click） | `error` | toast 原因（現有） |
| 清除 reveal | `click` | 回預設 dock；NEW 消失 |
| 規則 modal 開 | `click` | modal 進場 |
| 點空狀態「睇全部卡」 | `click` | filter 回 all |

- Toast 文案沿用現有；唔加新文案（除規則 modal 內容、dock 提示）。`收藏` 相關 toast 位置同時間照現有 `_toast()`。

### 5.4 數值／公式

> 全部沿用現有 `GameData`／`Meta`；本改版**唔改任何數值、費用、權重、平衡**，只改顯示同排序方式。

#### 5.4.1 升星／複製規則（現有）

| 卡類 | 升 2★ 需要複製 | 升 3★ 需要複製 | 來源 |
|---|---|---|---|
| 塔（全部 12 張） | 10 | 20 | `STAR_COPY_COST = {2:10, 3:20}` |
| 怪獸 木／銅 | 10 | 20 | `tier_def.star_copies` |
| 怪獸 銀 | 8 | 16 | 同上 |
| 怪獸 金 | 6 | 12 | 同上 |
| 怪獸 鑽 | 4 | 8 | 同上 |

- 最高 `MAX_STARS = 3`；開局全部卡 `stars = 1、copies = 0`（v0.6）。
- 數值倍率：`STAR_STAT_MULTIPLIER = {1: 1.0, 2: 1.15, 3: 1.3}`；塔：傷害與生命；怪獸：生命（依現有 `GameData`）。局內最高等級：1★–2★ `BASE_MAX_LEVEL = 3`；3★ `FULL_STAR_MAX_LEVEL = 4`。
- 升星動作：`meta.star_up(cid)`：`copies -= next_star_cost(cid)`；`stars += 1`；存檔。餘數保留；如果 copies 高過 cost，升星後可能仲夠下一星（例：wood 25 copies、1★ → 升 2★ 扣 10 剩 15／20，未夠 3★；如 30 copies → 20／20，可以再升）。
- 手動升星、即時生效、無確認 dialog（現有）；toast：`%s 升到 %s！局內最高 Lv%d`。

#### 5.4.2 核心 predicate／display 公式

```
stars     = meta.get_stars(cid)
copies    = meta.get_copies(cid)
next_cost = meta.next_star_cost(cid)        # -1 = 已滿星
ready     = next_cost >= 0 and copies >= next_cost
maxed     = next_cost < 0
pct       = 1.0 if maxed else clamp(copies / next_cost, 0.0, 1.0)
left_short = max(0, next_cost - copies)
```
- 進度左字：maxed → `3★ 滿星`；否則 `複製 copies／next_cost`（用原始 copies，唔 cap）。
- 進度右字：maxed → `解鎖 Lv4`；ready → `可升星 ↑`；否則 `差 left_short 張`。
- 進度 bar fill width = `0` if pct<=0 else `max(4, 156*pct)`；maxed = 156。
- 升星掣 label（卡面）：maxed → `已滿星 · 3★`；ready → `升星（next_cost 複製）`；否則 `仲差 left_short 張`。
- 升星掣 label（詳情）：maxed → `已滿星（最高 3★）`；ready → `升星到 stars+1★（消耗 next_cost 複製）`；否則 `複製不足（仲差 left_short 張）`。

#### 5.4.3 Filter 同計數

| Filter id | 顯示 ids | 張數（v0.6） |
|---|---|---|
| `all` | `GameData.ALL_CARD_IDS` | 32 |
| `tower` | `GameData.TOWER_ORDER` | 12 |
| `wood` | `MONSTER_ORDER` 中 tier == wood | 4 |
| `bronze` | tier == bronze | 4 |
| `silver` | tier == silver | 4 |
| `gold` | tier == gold | 4 |
| `diamond` | tier == diamond | 4 |
| `ready`（新增） | `ALL_CARD_IDS` 中 `meta.can_star_up(cid)` | 0–32（動態 R） |

```
shown        = len(ids)
ready_total  = count(cid in ALL_CARD_IDS where meta.can_star_up(cid))   # R，全池
maxed_total  = count(cid in ALL_CARD_IDS where meta.next_star_cost(cid) < 0)  # M，全池
info_line    = "顯示 %d／32 張 · 可升星 %d · 已滿星 %d" % [shown, ready_total, maxed_total]
quick_chip   = "★ 可升星 %d" % ready_total
```
- `ids` 保持 `ALL_CARD_IDS` 原順序；`ready` filter 都保持原順序。
- 快速 chip 顯示全池 R（唔隨分類 filter 變），因為佢係獨立 mode；分類 chips 唔顯示 count（避免同快速 chip 混淆）。
- Summary panel（n≤4）：tier filter 用 shown 4 張計 `此階可升星 X 種 · 已滿星 Y 種`；ready filter 標題用 shown N 種。
- 卡池分佈（規則 modal 用）：塔 12 張；怪獸五階各 4 張（木：蟲群、小兵、疾行、苔蘚怪；銅：飛蝠、盾衛、幽影、重甲；銀：自爆兵、狂戰士、僧侶、破城；金：分裂體、石像鬼、巨像、領主；鑽：暗影刺客、不朽者、古龍、攻城泰坦）。

#### 5.4.4 寶箱規則（現有；規則 modal 顯示用）

- 每場對戰完結送 1 箱（`CHESTS_PER_MATCH = 1`）；每箱抽 3 張（`CARDS_PER_CHEST = 3`）；每張 `copies += 1`。
- 抽卡池：只包含 `stars < 3` 嘅卡；如果全部卡已 3★，fallback 全卡池（複製仍會增加）；每次抽完即更新 pool 再抽下一張（同一箱可重複同一張卡；`open_chest()` 逐抽更新 copies 同 pool）。
- 權重（每張卡）：塔每張 `CHEST_TOWER_WEIGHT = 25`；怪獸每張跟階級 `weight`：木 45／銅 27／銀 16／金 9／鑽 3（`GameData.tier_def(...).weight`，`chest_weight()` 回傳該卡權重）。**注意**：呢個係「每張卡」權重，唔係每階總和；由於每階 4 張，實際階級總權重係 木 180／銅 108／銀 64／金 36／鑽 12，塔 12 張共 300（全部未滿星時）。舊 UI 同 README 寫「權重 木45...」係 per-card；規則 modal 要寫清「每張」。
- 開箱結果 item 由 `meta.open_chest()` 回傳：`{"card_id", "copies", "stars"}`，`copies`／`stars` 係該次抽卡後嘅即時值；reveal tile 用呢個值；grid 用 `meta.get_stars/get_copies()` 最終值；如果同一箱重複抽到同一張，tile 上 3 個 copies 可能係 11、12、13 咁樣遞增（視之前 copies），grid 顯示最終值，NEW badge 一次。
- 若 chests==0：`_open_chest()` 出 toast`冇寶箱喇！去打返場就有`＋ error sfx；唔改 state。

#### 5.4.5 版面公式（可直接實作）

**常數**
```
W=1600; H=900
GRID_X=68; GRID_Y=148; GRID_W=1464; GRID_H=624
CARD_W=176; CARD_H=150; GAP=8
SUMMARY_W=560; SUMMARY_H=72; SUMMARY_GAP=24
DOCK=Rect2(68, 788, 1464, 96)
```

**欄數**
```
func _collection_cols(n: int) -> int:
    if n > 16: return 8
    if n > 8:  return 6
    return maxi(1, n)        # n=1..8 → 單行 n 張（8 張 = 1464px）
```

**卡牌 rect（每行各自置中；n≤4 預留 summary）**
```
func _collection_card_rect(i: int, n: int) -> Rect2:
    if n <= 0:
        return Rect2(800, 460, CARD_W, CARD_H)   # 唔會用；空狀態另外畫
    cols = _collection_cols(n)
    rows = int(ceil(float(n) / float(cols)))
    total_h = rows * CARD_H + (rows - 1) * GAP
    reserved = (SUMMARY_GAP + SUMMARY_H) if n <= 4 else 0
    y0 = GRID_Y + maxf(0.0, (GRID_H - (total_h + reserved)) * 0.5)
    row = int(i / cols)
    col = i % cols
    row_count = mini(cols, n - row * cols)
    row_w = row_count * CARD_W + (row_count - 1) * GAP
    x0 = (W - row_w) * 0.5
    return Rect2(x0 + col * (CARD_W + GAP), y0 + row * (CARD_H + GAP), CARD_W, CARD_H)
```
- 驗算：n=32 → cols 8、rows 4、total_h 624、reserved 0、y0=148；x0=68；last card x=1356,y=622。n=12 → cols 6、rows 2、total_h 308、y0=148+(624−308)/2=306；row_w=6*176+5*8=1096、x0=252。n=4 → cols 4、rows 1、total_h 150、reserved 96、y0=148+(624−246)/2=337；row_w=728、x0=436；summary y=337+150+24=511。n=5 → cols 5、row_w=912、x0=344、y0=385。n=8 → cols 8、x0=68、y0=385。n=0 → 空狀態。
- Mockup 用同一公式；同 §5.1.4 一致。

**其他 rect**
```
_collection_summary_rect(n, y0_or_ids) = Rect2(520, y0 + total_h + 24, 560, 72)   # n<=4 先畫
_collection_star_rect(i)   = card_rect(i).position + (10, 112), size (156, 30)
_collection_bar_rect(i)    = card_rect(i).position + (10, 99),  size (156, 6)
_collection_ready_rect()   = Rect2(1336, 82, 196, 34)
_collection_rules_rect()   = Rect2(1404, 824, 112, 36)                 # 預設 dock
_collection_reveal_clear_rect() = Rect2(1452, 796, 64, 24)
_collection_reveal_tile_rect(j) = Rect2(100 + 475*j, 820, 465, 54)     # j=0..2
_empty_cta_rect()          = Rect2(700, 470, 200, 40)
_rules_panel_rect()        = Rect2(500, 160, 600, 580)
_rules_close_rect()        = Rect2(1054, 172, 32, 32)
_rules_done_rect()         = Rect2(730, 624, 140, 40)
_collection_close_card_rect() = Rect2(990, 148, 32, 32)                # 詳情
_card_detail_star_rect()   = Rect2(588, 678, 424, 34)                  # 詳情
```
- Hit test 用 `card_rect` 未抬起位置；hover 視覺 `y − lift`；reveal tile hover 唔改位置（只換色）。
- `_collection_filtered_ids()` 呼叫一次計 `n`；`_collection_card_rect(i)` 嘅舊式「每次入面重算 filtered ids」可以保留，但要注意新 `n` 公式一致；建議加 `_collection_ids_cache` 或直接傳 `ids.size()`。

### 5.5 Asset manifest

**今次改版唔需要新 bitmap／sprite／音效；全部沿用現有資產＋`_draw()` 向量。**

| 項目 | 尺寸 | 格數／方向 | FPS | 備註 |
|---|---|---|---|---|
| `battle_view.draw_icon`（現有） | grid 56×54；modal 塔 132×158／怪 126×126；reveal tile 40×40；詳情沿用 | 沿用現有 | 沿用現有 | 唔改圖；以 `stars`／accent 驅動現有視覺 |
| 卡牌 UI | 176×150 @1600×900 | — | — | `_draw()` 向量；0 新 asset |
| `NEW` badge | 36×16 | — | — | `_draw_rect`＋`_text("NEW", 9)`；色 `#7dd3fc` |
| Chest glyph（header chip） | 22×22 | — | — | 程序化 2–3 個 rect／polygon；可選，可用文字 `寶箱` 先頂住 |
| Star glyph | 13px（卡）／14px（詳情）／22px（空狀態） | — | — | 現有 font `★` glyph；暗星 `#33415d` |
| 新音效 | — | — | — | 唔加；沿用 click／chest／star_up／error |
| 未來卡牌插畫（非本次） | 256×256 RGBA 或更高 | 4 方向 × 4 格（角色）；靜態卡圖另議 | 8–10 FPS（sprite） | 原創 Q 版 3/4 視角；如日後做，卡面 icon 區 56×56 需保留可讀性；今次唔 production |
| Mockup | `mockups/collection-console.html` | — | — | 只作設計說明，唔屬遊戲 asset；內含 32 張卡資料，唔好 direct copy 入 production |

### 5.6 現有 code 對照（影響地圖，實作時參考）

> 以下只列設計關聯，唔係實作指令；由實作者另行改 production code。

- `scripts/main.gd`：
  - `COLLECTION_FILTERS`（L24）：保留 7 個，`"ready"` 獨立處理或加入陣列但另畫位置（建議保留陣列 7 個，`ready` 用獨立 const／state）。
  - `_open_collection()`：filter 重設 `"all"`、清 hover、清 overlay、清 `collection_reveal`（現有）；可 reset `collection_new_pulse_start`。
  - `_draw_collection()`（L2461）：重寫 header、toolbar、grid、dock；`_draw_motes()` 保留。
  - `_draw_collection_card()`（L2486）：重寫成新 anatomy；new badge、ready border、hover lift。
  - `_draw_collection_reveal()`（L2532）：拆成 `_draw_collection_dock()`（預設／reveal）＋ summary panel helper。
  - `_collection_*_rect()`（L1788–1858）：更新／新增；`_collection_cols`／`_collection_card_rect` 用新公式。
  - `_click_collection()`（L1507）、`_handle_collection_key()`（L1332）：加去牌組、快速 filter、規則掣、清除、tile、空狀態 CTA、規則 overlay 優先。
  - `_open_chest()`（L1530）：成功後加 `collection_filter = "all"`、`collection_new_pulse_start`；維持 `meta.open_chest()`。
  - `_try_star_up()`（L1559）：照現有更新 `collection_reveal`；可加 animation state；toast／sfx 保留。
  - `_open_card_detail()`／`_close_card_detail()`（L1545）：不變；詳情 overlay 照現有。
  - `_draw_card_detail()`（L2696）：只改 close rect、star rect／掣色、進度色、可選 pulse。
  - `_open_deck()`（L295）：加 `deck_return_screen = SCREEN_COLLECTION`；牌組返回掣要睇 return context（此部分喺牌組相關 handler；留意由主選單入牌組要返主選單）。如果牌組返回邏輯而家寫死 `SCREEN_MENU`，需要最小改動；如成本高，可先做「去牌組」但返回主選單（列為 fallback，見 §7）。
  - Overlay 處理（`_click_*`／`_handle_key`）：加 `collection_rules` 分支；`_draw_overlays()` 加 `_draw_collection_rules()`。
- `scripts/meta.gd`：唔改。`create_initial_inventory()` 仍然全部 1★；`chest_pool`／`open_chest`／`star_up` 不變。
- `scripts/game_data.gd`：不變（除非加 UI 用色 token；可放 `main.gd` local const，避免改 game data）。
- `README.md`／`screenshots/`：實作後由實作者更新（唔屬本設計文件範圍）；建議新增截圖見 §6。

### 5.7 Fallback／降級

1. **動效太貴**：唔做 hover lift／filter fade／reveal slide／pulse；保留所有靜態狀態色、NEW badge、星級／進度更新、toast＋sfx。hover 即時換色。
2. **牌組 return context 有風險**：`去揀牌組` 仍然可用；若無法安全改牌組返回邏輯，最簡 fallback 係由牌組返回主選單（同現有），但需喺 §7 標明並排期修正（唔建議長留）。
3. **規則 modal 成本**：若今次唔想加 overlay，最低限度保留 dock 兩行精簡規則＋將完整權重回歸文字放喺底部第二行（但唔建議；規則 modal 預期只係 ~80 行 draw + 幾個 rect，風險低）。
4. **`_fit_text` 寬度不足**：卡名 4 字用 16px 應該夠（64px < 86px）；如果 Noto Sans TC 實際 advance 偏大，先降至 15px，唔好加 ellipsis 到主卡名；測試「攻城泰坦」、「暗影刺客」。
5. **`collection_reveal` legacy 行為**：現時 reveal 只喺 `_open_collection()` 清；新設計加「清除」同 filter 重設 all；如果唔想保留跨 filter reveal，最少要保留「成功開箱後 filter → all」同 NEW badge。
6. **小螢幕／縮放**：專案固定 1600×900，唔需要 responsive；mockup 為方便預覽會等比縮放，但 spec 數字全部以 1600×900 為準。

## 6. 驗收 checklist

> 建議實作後用現有 screenshot 工具（README 提及）capture 以下畫面：`20_collection_default.png`、`21_collection_ready_filter.png`、`22_collection_chest_reveal.png`、`23_collection_empty_ready.png`、`24_collection_rules.png`、`25_collection_detail.png`（可再加 hover state 截圖）。測試前準備 profile fixture：預設（全部 1★ 0 複製）、可升星（指定 5 張夠數）、滿星（至少 2 張 3★）、混合（即 mockup 狀態）。

**版面／尺寸**
- [ ] 1600×900 截圖：Header、Toolbar、Grid、Dock 全部喺預定 Rect2；冇元素越界或互相重疊（Header 0–72、Toolbar 72–144、Grid 148–772、Dock 788–884、底部留 16）。
- [ ] `全部` filter：32 張卡 8×4；卡 176×150、gap 8；第一張左上角 (68,148)、最後一張右下角 (1532,772)；左右邊界同 Header／Dock 對齊 x=68..1532。
- [ ] `塔` filter：12 張排 6×2，每行置中；`木／銅／銀／金／鑽`：各 4 張單行置中，下方 summary panel 出現（Rect2(520, 511, 560, 72)），文字唔溢出。
- [ ] `★ 可升星` filter：只顯示 ready 卡，順序同 `ALL_CARD_IDS`；張數 = info line 嘅可升星數；分類 chips 全部 off，快速 chip 為 on 樣式。
- [ ] 卡面：名 16px、可升星卡 2px 金框＋金掣＋金進度；未夠卡灰掣寫 `仲差 N 張`；滿星卡綠掣寫 `已滿星 · 3★`；進度 bar 同數字一致；「攻城泰坦」「暗影刺客」等 4 字名唔截斷；「飛行」只出現喺飛蝠／石像鬼／古龍；塔副資訊 3 種 tag 正確（可對空／只打地面／支援塔）。

**互動／狀態**
- [ ] Hover 卡：fill 變 `#1c2942`、邊框提亮、向上 2px（或 fallback 即時變色）；hover 可升星卡邊框 `#ffe08a`；hover 完成後移開即回復。
- [ ] 撳可升星卡金掣：copies 扣 cost、stars +1、toast 出現、sfx `star_up`；卡面即時變下一個狀態（如果 copies 仲夠，維持可升；否則變灰／綠）；全池可升星數 R 減 1；如果 filter=ready 且 R 變 0 → 空狀態 panel 出現，標題「而家冇卡可以升星」，撳「睇全部卡」返回 all。
- [ ] 撳未夠卡嘅灰掣：出 toast 講差幾多＋ error sfx，唔改任何數值，唔會開詳情（事件被升星掣 hit rect 吃掉）。
- [ ] 撳卡身（非升星掣）：開 464×620 詳情 modal；背景 scrim；撳 ×（熱區 32×32）、背景、Esc／Enter／Space 都關到；←／→ 切換、U 升星照舊；modal 升星掣金／灰／綠三態同卡面一致。
- [ ] 撳 header `去揀牌組`：去到牌組畫面；如果由收藏進入，牌組返回要返收藏（filter／reveal 保持）；由主選單入牌組返回主選單。撳 `返回（Esc）` 就返主選單。
- [ ] 分類 chip active 樣式：fill `#2d4a7a`＋2px 金框；hover／pressed 狀態有反應；撳 active 分類 chip 唔會 toggle off。
- [ ] 快速 chip：off+R==0 係 disabled 外觀（text `#8794ad`），click no-op；on+R==0 保持 on 外觀，click 切返 all；on 再 click 切返 all。

**開箱／dock**
- [ ] 寶箱 > 0：開箱掣 enabled（棕底金框）；撳落／Space／Enter 成功開箱；寶箱數 chip −1；sfx `chest`；toast 文案照現有；dock 變 reveal 狀態，顯示 3 張 tile（Rect2(100+475j, 820, 465, 54)）。
- [ ] 開箱後 filter 自動返 `全部`；grid 對應 3 張卡有 `NEW` badge（重複卡只一個 badge）；新卡有 600ms 青框 pulse（或 fallback 靜態 badge）；tile 上 copies／星級／狀態字同 `meta` 回傳值一致；「可升星！」tile 撳落開詳情（唔會直接升星）。
- [ ] 開箱失敗（chests==0）：CTA 係 disabled 外觀（`#1a2438`／`#8794ad`），撳落仍然出 toast「冇寶箱喇！去打返場就有」＋ error sfx；版面不變。
- [ ] 連續開箱：第二箱取代第一箱 reveal；`NEW` 只保留最新一批；`清除` 回預設 dock 並清 `NEW`。
- [ ] 預設 dock：兩行精簡規則＋「規則／機率」掣；舊 220px 長文同 toolbar 權重字串已消失；規則掣開規則 modal（§5.1.6 內容齊全：開箱、升星、升星效果、每張卡權重、全滿 fallback）；Esc／×／閂埋／點背景關閉；modal 開住時 Space／Enter 唔會開箱。
- [ ] Dock 喺 filter 轉換、升星後保持正確狀態（reveal 唔會無故消失；清咗就返預設）。
- [ ] 空狀態之外，任何時候都見到 `開寶箱`、`去揀牌組`、`返回` 三個入口，唔會因為 filter／reveal 而隱藏。

**視覺／可讀性**
- [ ] 所有正文 ≥11px；卡名 16px；卡面正文用 `#a9b6cf` 或以上（唔好大批 10px `#8a97b3`）；最小 9px 只限 NEW badge，並有金／青邊框同位置提示。
- [ ] 隨機抽 5 個前景／背景色對檢查 ≥4.5:1（見 §5.2.1 對比表）；`#fff4d6` on `#8a6a25` ≥4.5；`#1a1406` on `#ffd166` ≥7；`#8794ad` on `#1a2438` ≥4.5。
- [ ] 三色語意冇撈亂：金只表示可升星（同標題／星級）、青只表示 NEW（同飛行 tag）、綠只表示滿星（同成功 toast）；tier color 冇用嚟畫升星掣；冇新增漸層／模糊陰影／商業素材／外來 logo／角色。
- [ ] 字型：Noto Sans TC 正常 render；中文冇變豆腐；`×`、`★`、`↑` glyph 正常；卡名、掣字、tile 字冇被裁切。
- [ ] 動效時間符合 §5.3.3（或已記錄 fallback）；冇 loop 動效爭搶注意力。
- [ ] 桌面 1600×900 實際 run：切 filter、hover、開箱、升星操作流暢；`_draw()` 冇明顯卡頓（32 張卡時 hover／filter 反應即時）。
- [ ] 回歸：所有現有操作仍可用（Space／Enter 開箱、Esc 返回、詳情 ←／→／U／Esc／Enter／Space、詳情關閉、牌組功能、牌組開始對戰）；`meta` 數值冇被 UI 改動；存讀檔正常。
- [ ] 無新 dependency、無新 asset 檔、無 production 以外改動（今次設計階段只改 `docs/design/collection-redesign/`）。

## 7. 未解問題／風險

1. **「未擁有」狀態同現時資料模型唔一致（blocking for brief wording，not for this design）**：brief 提到要突出「邊張未擁有」，但 v0.6 `meta.create_initial_inventory()` 為全部 32 張卡設定 `1★ / 0 copies`，即所有卡開局已擁有。設計已預留「未擁有」卡狀態（§5.1.4／§5.3.1），但 v0.6 唔會觸發。**要確認**：是否未來先有 locked／unowned（例如新卡要寶箱解鎖）？如果係，要另開 brief 定義取得規則同詳情 popup 對未擁有卡嘅顯示；如果唔係，brief 嘅「未擁有」應改為「未升星／未有複製／未滿星」。
2. **開箱後強制 filter 返 `全部`**：好處係新卡一定見到；代價係如果玩家本來喺「木」filter 開箱，filter 會被重設。請確認接受（建議接受）。
3. **去牌組 return context**：需要喺牌組返回邏輯加一個 return screen 變數；如果牌組頁仲有其他入口（例如結算頁）就唔好影響佢哋。若今次唔想動牌組頁，fallback 係返回主選單，但核心循環會斷一半，建議排入實作。
4. **金階 tier color 同可升星金一樣係 `#ffd166`**：金階怪獸卡嘅頂條／副資訊／summary accent 同「可升星」金框／金掣同色，可能輕微混淆。已靠形狀區分（tier 係 4px 頂條＋細字；ready 係 2px 全框＋大金掣＋金 progress）；如實測仍然撈亂，可以（a）金階卡 accent 用 `#f0c45a` 或（b）ready 掣改用更亮 `#ffd166`＋深色字（已有）；建議先照 spec 試，截圖評審再決定。
5. **快速 chip `★ 可升星 N` 係 toggle + 獨立 mode**：不同於分類 chips radio 行為；已喺 §5.1.3 定義，但實作／測試要小心 active 再 click 返 all、R==0 兩種 disabled／active 狀態。
6. **`NEW` badge 持久時間**：spec 係跟 `collection_reveal` 生命週期（清除／離開／下次開箱為止），可能跨 filter 切換仍然見到；如果玩家覺得長期亮住煩，可以改為「首次 hover／開詳情後淡化」；今次先簡單。
7. **卡片文字量度**：16px 4 字卡名＋11px 副資訊／進度字嘅實際 `_text_w` 未逐個字型量度；mockup 用 browser 字型近似。實作時要逐個測試「攻城泰坦」、「青苔／苔蘚怪」、「收入 +15」、「複製 13／20 · 差 7 張」，用 `_fit_text` 保護。
8. **`_draw()` 動效成本**：hover lift、filter fade、reveal slide、pulse 需要 per-frame redraw／state；如果 Godot `_draw()` 已每 frame 重繪（`anim_time` 現有），成本主要係 code 複雜度，唔係 GPU；如時間緊，可全部用 fallback（靜態狀態），唔影響驗收核心。
9. **全滿星後寶箱 fallback**：全部卡 3★ 後 `chest_pool()` 會抽全卡池、copies 繼續累積；卡面會顯示 `複製 N／-`? 我們的 maxed predicate `next_cost < 0` → 左字 `3★ 滿星`，唔顯示 copies；規則 modal 有講「複製照樣累積」。如果玩家想睇滿星後 copies，現階段唔顯示；可列為未來問題。
10. **金階／滿星「滿星後 copies」同上**：maxed 卡 copies 大於 0，UI 唔顯示；合理（無用途）。
11. **Rule modal 文案最終措辭**：以粵語書面寫，實作時可按現有 toast／README 語氣微調，但數值／per-card 權重／全滿 fallback 不可改。
12. **截圖工具新檔名**：現有 screenshots 係 13–19；新 capture 名 `20`–`25` 只係建議，實作時跟現有工具命名即可。
13. **牌組頁 276px 欄＋收藏頁改動**：`去揀牌組` 會令玩家由收藏跳出；牌組頁本身 UI 唔喺今次 scope，未改；如果玩家喺牌組頁改完返回，收藏頁 reveal 仍保留（state 唔重設），需實作時確認 `_open_collection()` 只喺由主選單入時清 reveal，唔好喺由牌組返回時清（否則 NEW 消失）。呢個係實作注意點，已列為風險。

## 8. 建議下一步

1. **確認 brief 兩個問題**（§7 問題 1、2、3）：未擁有模型；開箱後重設 filter；牌組返回路徑。如果 24 小時內冇回覆，按本 spec 假設（全部已擁有、開箱後返 all、牌組返回收藏）前進。
2. **快速 prototype**：直接開 `mockups/collection-console.html` 喺 browser 睇 default／可升星／木 filter／開箱 reveal／空狀態／hover；如果需要，先改 mockup 嘅文案／色再入 code（mockup 只用 HTML/CSS/JS 本地檔，無外部依賴）。
3. **實作分階段**（由實作者做，唔喺本設計階段）：
   - Phase 1：rect helper 新公式＋Header／Toolbar／grid／卡面＋狀態色（ready／未夠／滿星）＋快速 filter；先 capture `20_collection_default.png`、`21_collection_ready_filter.png` 對照。
   - Phase 2：dock（預設規則／reveal＋清除）＋`NEW` badge＋開箱 reset filter＋規則 modal；capture `22`、`23`、`24`。
   - Phase 3：詳情 modal 色票／熱區／pulse＋去牌組 return context；capture `25`；跑回歸 checklist。
   - Phase 4：動效（如果時間許可）＋更新 README／screenshots（由實作者負責）。
4. **設計評審**：實作後用 `design-research` 評審模式，對住新截图逐項 pass／fail（blocker／major／minor），特別檢查 11px 字、金／青／綠語意、click 熱區同 900px 底部對齊。
5. **記錄決定**：確認後由 Raymond 或 main agent 更新 `/home/raymond/design/decisions.md`（本文件作者唔改 docs/design 以外檔案）；如果確認「未擁有」係未來功能，另開 brief。

---

### 附錄：參考 URL 一覽（與 §2 相同，方便 copy）

- Clash Royale UI 分析：https://www.gameres.com/forum/t/655556 、https://www.gameres.com/forum/t/778149
- Clash Royale Redesign portfolio：https://rhythmd22.github.io/Portfolio/Clash%20Royale%20Redesign.html
- Supercell Clash Royale blog（卡牌等級／Mastery，搜尋摘要；完整 URL 未保留）：https://supercell.com/en/games/clashroyale/zh/blog/news/
- Brawl Stars 2026 收藏更新報導：https://www.brawlstarsdicas.com.br/atualizacao-de-setembro-2026/ 、https://www.ldplayer.net/weblog/brawl-stars-ranked-rework-guide.html
- Brawl Stars GDC talk 摘要：https://gameindustrylibrary.com/documents/designing-two-tasty-cores-three-times-over-the-case-of-brawl-stars
- Phaser Collection Log：https://phaser.io/tutorials/game-mechanics/collection-log
- Carved Stone design system：https://raw.githubusercontent.com/j-jmnz/middle-earth-player/refs/heads/main/docs/design-system.md
- Marvel Snap wiki／CBR：https://w.atwiki.jp/makarusnap/pages/860.html 、https://www.cbr.com/marvel-snap-steam-pc-version-vs-old-version/
- Hearthstone Collection manager：https://hearthstone.wiki.gg/wiki/Collection_manager
- Cropdeck Steam patch notes：https://steamcommunity.com/games/3500680/announcements/detail/541123538847794158

> 查證限制：WebSearch 可用；WebFetch 對以上多數網域被安全政策擋（"Unable to verify if domain ... is safe to fetch"），所以未能全文核實；表內為搜尋摘要＋內部知識。所有引用只作 pattern 參考；遊戲成品必須原創。
