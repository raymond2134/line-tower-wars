# Design Review — meta-ui（局外介面重整，P1–P3）

- 日期：2026-12-31
- 對照 spec：`docs/design/meta-ui/design-pack.md`（v1.1，方向 A「黏土玩具桌」）
- 評審素材：
  - 截圖 1600×900，`screenshots/` 01–46（共 46 張）；重點覆核 P3 畫面：27–37、40–46，以及 P1/P2 抽樣 01、02、08、13、18、19、20、21、24、26。
  - 實作：`scripts/main.gd`（唯讀查證；專案非 git repo，無 diff 可比）。
  - 測試現況（由實作方提供）：test_sim 1113、test_ai 431、test_meta 1872、test_ui 829 checks 全綠；`capture_screenshots.gd` 跑完 46/46。
- 範圍：P1–P3 全部 meta 畫面（主選單、牌組、收藏、聯賽、任務、商店、天賦、玩法說明、全部 confirm、toast）。局內 B-01 畫面（03–12、38、39）只作回歸抽看，唔在評審範圍。
- 修正後覆審：2026-12-31，截圖已重截為 01–47（新增 `47_shop_equipped_soldout.png`），詳見文末「修正後覆審（2026-12-31）」。

## 總評：要改先出貨（冇 blocker）

方向 A 落地完整：46 張 meta 截圖全部係奶油漸變＋`M_CARD`＋ink 框，冇舊深藍／`COL_PANEL` 殘留；badge 三類、任務金框、收藏五種狀態、confirm 系列、主題 wash 都對得上 spec。**冇 blocker。**

但要改先出貨，原因係 4 個 Major（全部係細改、低風險，估計半日內可以修完）：

1. **主選單收藏進度分母錯**：用咗「已滿星卡數」做分母，變成「12／0 張」，42 更誤顯示「已全集齊」。
2. **任務列進度分數同進度條重疊＋對比不足**：27／28 已領取行嘅「2／2」幾乎睇唔到。
3. **`_clay_toast` 寬度公式錯**：所有長過 ~14 個中文字嘅 toast 都無故截 8px（24 失去「得 0」）。
4. **Toast y=20 遮主選單頂欄**：42 遮住稱號 chip 左半。

另外 checklist 第 4、9、13 項因為上述問題或 code 證據而 Fail，詳見下表。

（覆審後：以上 4 個 Major 全部已修好；下表已更新為覆審後判定，原文理由保留。）

## 逐項對照（design-pack §5.10，共 13 項）

| # | Spec 項目 | Pass/Fail | 備註（圖／code 證據） |
|---|---|---|---|
| 1 | 所有 meta 畫面冇舊深藍底／`COL_PANEL`；奶油漸變＋`M_CARD` ink 框 | Pass | 46 張全查；`_meta_bg` L1033–1045、`_clay_modal` L607–616、`_clay_panel`。覆審：47 張同樣無舊色。 |
| 2 | 主選單 1600×900：CTA 唯一最大、7 舊入口＋deck 可點、頂欄五項齊 | **Pass（覆審）** | 版式／入口／頂欄全過（01、40、42）。原 Fail 只係收藏數字（M1）；修後 01／40／42 收藏卡同 rail 都係「12／32 張」、進度條約 37.5%，冇「已全集齊」；`_menu_collection_progress` L1189–1200。 |
| 3 | Badge 只 missions／chests／talent 3 類；0 唔顯示；>99 顯示 99+；任務 strip 金框；冇永久紅點 | Pass | 40 圖三類 badge＋strip 金框；42 領取後 missions badge 即時消失；`_clay_badge` L985–997 有 `99+`；`_menu_badges` L4131–4135 只有 3 個 key。 |
| 4 | 文字對比 ≥4.5:1（≤14px） | **Pass（覆審）** | 原 Fail：M2＋m1。修後：`M_MUTED #6f5a6b`（L409，on M_SINK ≈5.1、on M_DISABLED_BG ≈5.1）、`M_SKY_INK #1f6fa8`（L433，on M_CARD ≈5.1、on M_CREAM ≈4.9，用於 L5118／L5152／L5195）、任務已領取分數 `M_INK2` on `M_SINK` ≈5.4（L8347）；45／02／13 目視清楚。其餘抽樣位置維持過。 |
| 5 | 狀態覆蓋：normal／hover／pressed／selected／disabled；locked；收藏 ready／可解鎖／已滿星／鎖住／hover | Pass（覆審） | 44 圖五態齊；45 disabled；27 已領取／可領取／未完成；02 selected＋hover；`_clay_button` L812–832 有 pressed。商店「已裝備」「已售罄」（47，L8180–8210／L8234–8247）；`theme_dawn` 仍無截圖（P4）。 |
| 6 | 主題化妝品淺色 wash，對比仍 ≥4.5；其餘畫面唔受影響 | Pass | 46 `theme_night` 正常（`#eef3fb`→`#e3eaf7`，dot `#c9d6ee`）；`theme_dawn` code 有（`_meta_bg` L1033 起）但冇截圖（design-pack §5.9／§5.10 已列 P4）；只影響 meta 背景。 |
| 7 | Overlay 120ms、點外唔關、Esc 分層、返 parent、開 overlay 時 menu 鍵唔觸發 | Pass | 46 張冇半透明 mid-fade；`_tick_meta_anim` L574–580 120ms ease-out；行為由 test_ui 829 checks 覆蓋（截圖驗證唔到，靠測試）。 |
| 8 |  Keyboard：舊鍵位＋D＋Tab | Pass | `_menu_hint` L4138 含 D；code 有 D／Tab；test_ui 全綠。 |
| 9 | UI 唔溢出：長稱號、7 位數銀幣、最大寶箱數、modal 內容唔撞唔切 | **Pass（覆審，有註）** | 原 Fail：M2（任務分數壓條）＋m5＋m6。修後：進度條 520 唔再壓分數；toast `_fit_text(w−48)` 唔再截；詳情 hint 縮短、bonus fit 276 避開寶石掣；empty panel CTA y=476 有呼吸位（43）。**註**：詳情 Lv5 長效果行仍以「…」截斷（19、24；唔撞，只係截字，留 P4 m5 尾項）。 |
| 10 | test_ui 全綠；test_meta／sim／ai 零改動全綠 | Pass（未獨立跑） | 由實作方提供：全綠；覆審只讀到 test_ui 新增斷言（L1130–1132 idle key、L1154–1157 12／32、L1417 詳情寶石掣 toast），無 Bash 可獨立跑。 |
| 11 | capture 出齊 01–45；冇 mid-fade、冇舊色 | Pass（覆審） | 跑完 47/47，全張無舊色無 mid-fade；`_capture()` L36–45 每張影完清 `hover_pos`（m9）；27／41 剩下嘅橙框係 `_click` 座標嘅真實 hover，唔係舊相殘留。 |
| 12 | 冇新依賴／asset／save format 改動；vector-only | Pass（未獨立驗證） | 非 git repo 冇 diff；依檔案清單同實作方陳述，未見新 asset 引用；`battle_view.draw_icon` 沿用。 |
| 13 | Idle 時唔會持續 `queue_redraw()` | **Pass（覆審）** | `_process` L3376–3383 idle gating（`busy`／`_idle_was_busy`）；`_gui_input` L3390、`_unhandled_key_input` L3442、`_toast` L305、`_shop_toast` L1652、`_start_overlay_anim` L601 各自 `queue_redraw()`；test_ui L1130–1132 有斷言。 |

## 特別回答：3 個已知偏離

### 1. `45_confirm_disabled`：寶石不足 UI 流程

**結論：keep 現行「toast 擋住、唔開 confirm」做主流程；`45` 保留做 defensive render 截圖，但唔可以當成正常流程。**

- 現行：`_shop_click_item` L1647–1693 寶石／銀幣不足 → `_shop_toast("寶石不足：仲差 N 寶石")`＋error sfx，唔開 confirm；商店格本身已經係 disabled「寶石不足」＋價格紅字，玩家喺撳之前已知買唔起。
- 「開 confirm 但 OK disabled」係死路 modal：多一步、要撳取消／Esc 先返到商店，冇任何新資訊（只係重複「差 N 寶石」）。
- 防守已經足夠：`_confirm_gem_purchase` L1487–1491 有 `if not _gem_confirm_affordable(): ... return`，`_draw_gem_confirm` 保留 disabled OK 係正確嘅 defensive state（例如 modal 開住時餘額變咗），45 影到只證明呢條防守 render 正常。
- 建議：`45_confirm_disabled` 嘅檔名／說明加註「防守狀態；正常由商店入唔會開到」；capture 段可改為「商店寶石不足撳 disabled 掣 → toast」截圖做正常流程證據。
- **順手統一**（m8）：卡牌詳情粒「用寶石解鎖／寶石補 1 片」掣唔夠寶石時係 disabled（`_draw_card_detail_gem_btn` L6474–6505），但 click handler（L3702–3704、L3849–3851）照 `_open_gem_confirm("shard", ...)` 開 confirm（得 disabled OK）。同一情境兩種行為。**推薦同商店一致：唔夠寶石唔開 confirm，改出 toast「寶石不足：仲差 N 寶石」**（`_shop_toast` 或 `_toast`）。
- （覆審：m8 已修——`_click_card_detail_gem` L6518–6526 唔夠寶石出 `_toast`、唔開 confirm；45 照舊保留做 defensive 截圖，design-pack §5.9 已加註。）

### 2. `42_toast_meta`：toast 位置

**結論：要改，但只改主選單；其他畫面保持 y=20。**

- 現況：`_draw_toast` L4758 非戰鬥一律 `_clay_toast(toast_text, toast_color, 20.0)` → pill 佔 y 20..64，而主選單頂欄 dock 係 (860,12,708,64)，42 圖中 pill x≈660..940 遮住稱號 chip（872..1020）左半。其他畫面 header 標題喺左邊，pill 置中唔會撞。
- **建議主選單用 y=92**（pill 佔 92..136）：dock 底 76 以下有 16px 緩衝；hero kicker baseline 164，字頂約 150，唔會撞字；只疊 hero 卡頂部留白 112..136，視覺上似「浮喺內容上面」，可接受。
- **唔建議 y=84**：收藏畫面 quick filter chips 大約 y 82..116，會撞。
- **唔建議「panel 頂」**：主選單冇 panel；modal 畫面 y=20 本身已經唔撞標題，只係疊喺已變暗嘅 top bar 上，可接受。
- 實作：`_draw_toast()` L4758 改 `var ty: float = 92.0 if overlay == "" and screen != SCREEN_BATTLE else 20.0`（或加 `_is_menu()` 判斷）；同步更新 design-pack §5.4。
- 可選：`shop_message` toast（L8221–8222，現 y=20）喺商店 modal 開住時座喺變暗嘅 dock 上；可改 y=62（panel top 110 − 48）貼住 modal 頂，唔急。
- （覆審：已修——`_draw_toast` L4800 `ty = 92.0 if (overlay == "" and screen != SCREEN_BATTLE) else 20.0`；42 pill 佔 y≈92..136，唔遮稱號 chip；design-pack §5.4 已更新。`shop_message` 仍 y=20，可選項未改，唔急。）

### 3. `27_missions_daily`：第三行「開箱手氣」橙框

**結論：係 hover 效果，唔係 focus；合規格。**

- `_draw_mission_row` L8274–8275：`hovered = row.has_point(hover_pos)`；非 claimed row hover → `_clay_card(row, "normal", hovered)` 即橙框 2.4＋上移 2px（L8275 附近 `dy = -2`）。任務 modal 冇任何 focus／鍵盤游標高亮邏輯。
- 第二行金框＋左金條＋「可領取」chip＋gold「領取（2）」＝claimable（"ready"），同 hover 無關。
- spec §5.5.4 寫明「hover 未領取列橙框」，所以合規格。問題唔係 UI，係 **capture 殘留 `hover_pos`**（m9）：27 截圖前 mouse 停咗喺第三行。建議 `capture_screenshots.gd` 每張相前 `main.hover_pos = Vector2(-1, -1)`（44 刻意 hover 除外）。
- 語義上可選 tweak（n6）：可領取列已經用金框，非可領取列 hover 改 `M_HOVER_BORDER`（`#b7a088`，同 rail hover 一致）可以減少「橙框 vs 金框」混淆；但 spec 寫明橙框，要改就同步改 spec，唔急。
- （覆審：`_capture()` 已每張影完清 hover；新 27 第三行橙框係前一步 `_click`（preset confirm 取消掣，座標 710,530）留低嘅真實 hover 座標，剛好落喺第三行，唔係舊相殘留；n6 未改，留 P4。）

## 問題清單

### Blocker
- 冇。

### Major
- [x] **M1 主選單收藏進度分母錯（`scripts/main.gd` `_collection_counts` L1173–1190、`_draw_menu` L4914 與 L4981–4983）** —— 覆審：已修好（見文末「修正後覆審」）
  - 觀察：`counts["max"]` 係 `_card_state == "max"`（5★ 已滿星卡數），唔係總卡數。01 顯示「12／0 張」、rail「12／0 張」、進度條畫滿（`unlocked / maxi(1, 0)` 被 clamp 到 1.0）；27 rail「12／1 張」；42 收藏卡 `all_done = unlocked >= max and max > 0` 成立，誤顯示「已全集齊」＋mint 條。
  - 修法：分母改用 `GameData.ALL_CARD_IDS.size()`（=32），同 `_draw_collection` L5986 一致：
    `var total: int = GameData.ALL_CARD_IDS.size()`；rail 同卡用 `total`；`all_done = unlocked >= total`；進度 `float(unlocked) / float(total)`。`counts["max"]` 留返做「已滿星」統計。
  - 加 test_ui 斷言：01 收藏進度卡／rail 顯示「12／32 張」，且 `!= "已全集齊"`。
- [x] **M2 任務列進度分數同進度條重疊＋對比不足（`_draw_mission_row` L8291–8292；圖 27、28）** —— 覆審：已修好
  - 觀察：進度條 x+20..x+580（560 寬）；分數右對齊 x+596、12px，文字左邊界 = 596 − 字寬 ≈ 576（「2／2」）至 565（「10／10」），壓住進度條右端 4–15px。已領取行用 `M_GOLD_DEEP` on `M_GOLD` ≈2.75:1，27 第一行「2／2」個「2」幾乎睇唔到；未完成行 `M_INK2` on `M_TRACK` ≈4.30:1，進度近滿時都略低。
  - 修法：進度條寬 560 → 520（右端 x+540），分數維持右對齊 x+596（左邊留 30px 空、右邊距獎勵 pill x+612 有 16px）；done 行分數字色改 `M_INK2`（或 `M_INK`），唔用 `M_GOLD_DEEP`。
- [x] **M3 `_clay_toast` 寬度公式錯，長 toast 永遠截 8px（`_clay_toast` L1025–1031；圖 24）** —— 覆審：已修好
  - 觀察：`w = clamp(_text_w + 56, 280, 1100)`，但 `_fit_text(text, w − 64, size)`；任何 `_text_w > 224px`（約 14 個中文字）嘅 toast 都被截 8px 出「…」。24 顯示「碎片不足：仲差 2（銅階怪碎片得 …」，失去「得 0」。
  - 修法：`_fit_text(text, w - 48.0, size)`（或 `w = _text_w(text, size) + 64.0`），兩邊保留 10px＋圓點位；加 test_ui：長訊息 toast 文字尾唔應該有「…」。
- [x] **M4 Toast y=20 遮主選單頂欄（`_draw_toast` L4745–4758；圖 42）** —— 覆審：已修好
  - 觀察：見上面「特別回答 2」。
  - 修法：主選單（`overlay == ""` 且 `screen != SCREEN_BATTLE`）用 y=92，其餘保持 y=20；同步更新 design-pack §5.4。

### Minor
- [x] **m1 對比不足（全局色／少量位置）** —— 覆審：已修好
  - `M_MUTED` `#7a6476` on `M_SINK` `#f3e7d6` ≈4.39:1（locked 卡名、已領取任務 desc）；on `M_DISABLED_BG` `#efe6da` ≈4.34:1（所有 disabled 掣字，45 可見）；`M_SKY_LINE` `#3fa9e0` on `M_CARD` ≈2.52:1（02「可對空」9px L5074、「飛行」10px L5108、L5151 11px 說明），on `M_CREAM` ≈2.40:1。
  - 建議：最省事係將 `M_MUTED` 加深到 `#6f5a6b`（on M_SINK ≈5.1、on M_DISABLED_BG ≈5.1，全局 +0.6 左右、其餘位置只會更好）；另加 `M_SKY_INK := Color("#1f6fa8")`（on M_CARD ≈5.1、on M_CREAM ≈4.9），L5074／L5108／L5151 改用它（tag 邊框維持 `M_SKY_LINE`）。
- [ ] **m2 玩法說明（08、41）未做 §5.5.7 嘅 keycap／`M_CREAM` 分組框（`_draw_help_overlay` L7633–7661）** —— 覆審：接受（P4；design-pack §5.5.7 已改為「現行純文字、keycap 可選」，08／41 同 spec 一致）
  - 觀察：兩欄純文字，小標 15（spec 16 bold）、內文 13（spec 14），冇 `_clay_keycap`、冇奶油分組框。spec §5.9 又寫 41 係「B-01 版」，前後有矛盾。
  - 建議：如果時間唔夠接受現狀（partial），至少將內聯鍵位（Esc／Space／A D／Q–Y／1–6）用現有 `_clay_keycap` 畫；同步喺 design-pack §5.5.7 標明「可選／P4」，或直接更新 spec 為現狀。
- [x] **m3 牌組「儲存現時牌組」用咗 primary 橙色（`_draw_preset_slot`／`_draw_preset_btn` L5266–5273；圖 02）** —— 覆審：已修好
  - 觀察：`kind = "blue"` → `"primary" if enabled else "secondary"`，即 primary 橙；spec §5.5.1 要 save／overwrite 都用 secondary。02 底部三個橙色掣好搶眼，同「出發（Enter）」primary 爭。
  - 建議：`"blue"` 改 `"secondary"`（or `"ghost"`）；一句改完。
- [x] **m4 狀態覆蓋缺口：商店「已裝備」「已售罄」冇截圖（圖 30）** —— 覆審：已修好（新增 47）
  - 觀察：code 有（`_draw_shop` L8118–8155：已裝備 `#e6f7ec`＋`M_GOOD` 框；已售罄 `M_SINK`＋chip），但 30 嘅 profile 冇裝備任何件、9 格都未售罄。
  - 建議：capture 加一張（例如 30b：裝備一件＋買走一件），或 30 本身改用已裝備 profile。
- [ ] **m5 卡牌詳情面板底部擠迫（19、24；`_draw_card_detail` L6507–6777）** —— 覆審：主要已修（hint 縮短、bonus fit 276 避開寶石掣）；剩 Lv5 效果行長文仍截「…」＋底部呼吸位偏緊，留 P4
  - 觀察：冇真正重疊，但 Lv5 baseline 701 同 star／unlock 掣 top 706 只差 5px；hint baseline 752 離 panel 底 760 只 8px，而且 19／24 都被 `_fit_text(inner_w=424)` 截「…」（19「…（商店 B 買…」、24「…寶石可補 1 片」）；Lv5 長文亦被截「…」；bonus 行（baseline 655，最闊可到 x 1012）同 gem 掣（872..1012, 652..676）垂直重疊 5px，24 剛好未撞。
  - 建議：hint 拆短（例如「←／→ 切換 · U 升星／解鎖 · Esc 閂埋」；「碎片由寶箱抽到；寶石可補 1 片」搬去上面已有嘅說明區）；bonus `_fit_text(..., 276, 10)` 避開 gem 掣；Lv3／Lv5 行可上移 2–3px 換多啲呼吸位。
- [x] **m6 收藏 empty panel 副文貼住 CTA（43；`_draw_collection_empty` L6205–6233）** —— 覆審：已修好
  - 觀察：sub baseline 466，CTA top 470，只差 4px，視覺上黏住。
  - 建議：icon／title／sub 整體上移 4px（sub baseline 462），或 CTA 落至 y=476（`_collection_empty_cta_rect` 同步）。
- [x] **m7 Empty state 文案同 spec §5.5.2 字串唔同（43）** —— 覆審：接受，design-pack §5.5.2 已列出三個 filter 文案
  - 觀察：「而家冇卡可以升星」／「開寶箱儲多啲碎片；原始唔夠可以用同階同類碎片（塔／怪）補足。」／「睇全部卡」（READY_FILTER）、「而家冇卡可以解鎖」／「睇全部卡」（UNLOCKABLE_FILTER），同 spec 嘅「呢個篩選冇卡」／「清除篩選」唔同。
  - 判斷：**語境化版本更好**（玩家知點解冇結果、下一步係乜）。建議接受，更新 design-pack §5.5.2 列出三個 filter 各自文案；default 版維持「呢個篩選冇卡／清除篩選」。
- [x] **m8 卡牌詳情寶石掣唔夠錢照開 confirm（L3702–3704、L3849–3851）** —— 覆審：已修好（`_click_card_detail_gem` L6518–6526 改 toast 擋）
  - 觀察：掣已畫成 disabled（`_draw_card_detail_gem_btn` L6474–6505），但 click 照 `_open_gem_confirm("shard", ...)`；商店係 toast 擋。同一情境兩種行為。
  - 建議：見「特別回答 1」——推薦統一為 toast 擋、唔開 confirm。
- [x] **m9 Capture hover 殘留（02、27、41、42；`capture_screenshots.gd`）** —— 覆審：已修好（`_capture()` 每張影完清 hover；27／41 剩下嘅橙框係 `_click` 座標嘅真實 hover，唔係舊相殘留，見覆審「新觀察」）
  - 觀察：02 冰塔／哨塔、27 第三行、41／42 幫助 rail 有橙框 hover 殘留，令 reviewer 要查 code 先肯定係 hover（27 就係例子）。
  - 建議：每張相前 `main.hover_pos = Vector2(-1, -1)`（44 刻意 hover 除外）；同步重跑受影響截圖。
- [x] **m10 Idle 持續 `queue_redraw()`（`_process` L3345；checklist #13 Fail）** —— 覆審：已修好（idle gating 已實作）
  - 觀察：`_process` 尾無條件 `queue_redraw()`；`_gui_input` L3352–3353 改 `hover_pos` 時冇自己 `queue_redraw()`，所以靠每 frame 重畫支撐 hover 回饋。meta 畫面 idle 時仍然 60fps 全畫面 vector 重畫。
  - 建議二擇一：
    1. 實作 gating：`_process` 尾改
       `var busy: bool = screen == SCREEN_BATTLE or toast_timer > 0.0 or shop_message_timer > 0.0 or _meta_anim_t < 1.0`
       `if busy: queue_redraw()`，並喺 `_gui_input` 每個會改畫面狀態嘅分支（mouse motion、button、key）尾、`_toast()`、`_start_overlay_anim()`、`_shop_toast()`、`_open_gem_confirm()` 等加 `queue_redraw()`；改完要人手試 hover／toast／overlay 動畫唔會「啞咗」。
    2. 如果想避免風險：喺 design-pack §5.7／§5.10 #13 明確改寫做「meta 動畫用 real-time（`Time.get_ticks_msec()`），唔累加 delta；idle redraw 屬現有引擎行為、今次唔改」，並喺 checklist 標 N/A。
  - 嚴重度維持 minor：冇可見症狀，只係效能／規格一致性；但因為 checklist 明文寫咗，要明確處理。

### Nit
- [ ] **n1** 01 主選單仍帶天賦 badge「3」（spec §5.9 只要求「可」清零）——可接受。
- [x] **n2** 42 收藏進度卡「已全集齊」係 M1 後果，修 M1 後自動消失。（覆審：已隨 M1 消失）
- [ ] **n3** 38 result 副標「你已被淘汰 · 可以留低觀戰」同「你贏咗！」矛盾——局內 B-01 既有，out of scope，另開單。
- [ ] **n4** 30 商店 hint 冇列 B 鍵（spec §5.6 shop 有 B）——現有 hint 可留。
- [x] **n5** 見 m1（disabled 掣字）。（覆審：已隨 m1 修好）
- [ ] **n6** 27 第三行橙框（hover）同可領取金框太似——可選改 `M_HOVER_BORDER`，要同步改 spec（見「特別回答 3」）。（覆審：未改，留 P4）

## 最重要 3 個改進（impact / effort）

| 次序 | 改進 | Impact | Effort | 原因 |
|---|---|---|---|---|
| 1 | 修 M1 主選單收藏分母（`_draw_menu` L4914、L4981–4983）＋test_ui 斷言 | 高（用戶第一個見到嘅數字係錯，仲會誤報「已全集齊」） | 低（2 行＋1 test） | 主選單係門面；修完 01、27、40、42 四張相一齊好返 |
| 2 | 修 M2 任務列分數重疊＋字色（`_draw_mission_row` L8291–8292） | 中高（每日都會睇；而家已領取行個分數係睇唔到） | 低（bar 560→520；`M_GOLD_DEEP`→`M_INK2`） | 一個數值改動同時改善可讀性同 checklist #4、#9 |
| 3 | 修 M3＋M4 toast：`w-48`／`y=92`（`_clay_toast` L1025、`_draw_toast` L4758）＋更新 §5.4 | 中（資訊唔再被截；主選單唔再遮稱號） | 低（2 行＋spec 註解） | 一次過清 checklist #9 同已知偏離 2 |

（Minor 建議順序：m1 調色 → m3 儲存掣 → m9 capture hover → m8 統一寶石掣 → m5／m6 版面微調 → m2／m7／m10 處理 spec 一致性。）

## 建議更新 design-pack（spec）嘅位

1. §5.4 Toast：加註「主選單 `overlay == ""` 用 y=92；其餘畫面 y=20」；寬度公式改 `w = clamp(text_w + 64, 280, 1100)`。
2. §5.1 對比表：`M_MUTED` 對 `M_SINK`／`M_DISABLED_BG` 未到 4.5（4.39／4.34）；建議色值改 `#6f5a6b`，另加 `M_SKY_INK #1f6fa8` 做淺底藍字。更正「全部 ≥4.5」嘅聲稱。
3. §5.5.2 收藏 empty panel：改列三個 filter 各自標題／副文／CTA（m7）。
4. §5.5.7 玩法說明：標明 keycap／分組框係「可選」定要改；同 §5.9「41 主選單開玩法說明（B-01 版）」對齊措辭。
5. §5.7／§5.10 #13：如果唔做 idle gating，改寫條文同 checklist。
6. §5.10 #5／#6 截圖覆蓋：加商店已裝備／已售罄、`theme_dawn` 截圖要求（或標「可選」）。
7. §5.9 `45_confirm_disabled` 改註「防守狀態，正常流程唔會開到；正常流程用 toast 擋」，並考慮加一張「商店寶石不足撳 disabled 掣 → toast」截圖。

（覆審：以上 7 項 design-pack 已全部更新／對齊；剩 `theme_dawn` 截圖同 help keycap 列 P4。）

## 未解問題／風險

1. **`M_SKY_LINE` 低對比係幾時引入？** 「可對空／飛行／L5151 說明」喺 P2 牌組卡已存在，唔肯定係 B-01 遺留定 P2 新加；修色要順手檢查有冇 test 斷言舊色值。
2. **idle redraw gating** 要試 hover／toast／overlay 動畫唔會甩幀或唔更新；如果唔想冒險，接受改 spec。
3. **卡牌詳情寶石掣唔夠錢照開 confirm**：統一做 toast 擋會改到既有 test（如果有 test 直接 click gem 掣預期開 confirm），要實作方確認 `test_ui` 該段。
4. **非 git repo**：checklist #12（冇新依賴／asset／save format 改動）同 #10（test_meta／sim／ai 零改動）只能靠實作方陳述＋檔案檢查，未能獨立 diff 驗證。
5. **38 result 文字矛盾**（n3）屬局內 B-01，唔喺今次範圍，建議另開單。

（覆審：#1 已解（`M_SKY_INK` 改用，tag 邊框保留 `M_SKY_LINE`）；#2 已實作 gating 並有 test；#3 已統一 toast 擋並有 test；#4、#5 維持。）

## 結論

- [x] 通過（2026-12-31 修正後覆審完成，見下節）
- [ ] 修正後再審（已於 2026-12-31 完成，保留作紀錄）

## 修正後覆審（2026-12-31）

- 覆審素材：重截 `screenshots/` 01–47（47 張，新增 `47_shop_equipped_soldout.png`）；`scripts/main.gd`、`tools/capture_screenshots.gd`、`tests/test_ui.gd` 唯讀查證（無 Bash，測試「全綠」沿用實作方陳述）；design-pack v1.1（§5.1／§5.4／§5.5.1／§5.5.2／§5.5.7／§5.7／§5.9／§5.10 已更新）。
- 實際睇過嘅截圖：01、02、08、13、19、24、25、27、28、29、30、40、41、42、43、44、45、46、47（其餘沿用上一輪／抽樣）。

### 問題狀態（M1–M4、m1–m10）

| 項目 | 狀態 | 證據 |
|---|---|---|
| M1 收藏分母 | 已修好 | `_menu_collection_progress()` L1189–1200：`total = GameData.ALL_CARD_IDS.size()`（32）、`all_done = unlocked >= total`；rail L4957、卡 L5024–5027 用同一 dict。01／40／42 顯示「12／32 張」＋進度條約 37.5%；42 唔再「已全集齊」。test_ui L1154–1157 有 12／32 ＋ not all_done ＋ 全 32 斷言。 |
| M2 任務分數重疊 | 已修好 | `_draw_mission_row` L8346 進度條 `Rect2(x+20, y+76, 520, 10)`（右端 x+540）；L8347 分數右對齊 x+596、色 `M_INK2`（唔再 `M_GOLD_DEEP`）。27／28 各行「2／2」「1／1」「1／2」「5／12」「3／3」「1／3」同進度條最少約 30px 空，已領取行對比 ≈5.4:1。 |
| M3 toast 截字 | 已修好 | `_clay_toast` L1026–1040：`w = clamp(_text_w + 56, 280, 1100)`、`_fit_text(text, w - 48, 16)`、圓角 21；24／19 toast「碎片不足：仲差 2（銅階怪碎片得 0）」尾字完整，冇「…」。 |
| M4 toast 遮頂欄 | 已修好 | `_draw_toast` L4800：`ty = 92.0 if (overlay == "" and screen != SCREEN_BATTLE) else 20.0`；42 pill 佔 y≈92..136，喺 dock（12..76）以下 16px，只疊 hero 卡頂部留白，冇遮稱號 chip。 |
| m1 對比 | 已修好 | `M_MUTED #6f5a6b`（L409）、`M_SKY_INK #1f6fa8`（L433）；`M_SKY_INK` 用喺牌組「可對空」tag L5118、「飛行」L5152、說明 L5195。45 disabled 掣字清楚；02 tag／13「飛行」藍字清楚。 |
| m2 玩法說明 keycap | 接受（P4） | 08／41 仍係純文字兩欄；design-pack §5.5.7 已寫「現行（review 後定稿）」＋keycap 可選 P4，spec 已對齊，唔再係缺陷。 |
| m3 儲存牌組掣 | 已修好 | `_draw_preset_btn` L5310–5317：`"blue"` → `"secondary"`；02／25「儲存現時牌組」係奶油 secondary，全頁唯一橙 primary 係「出發（Enter）」。 |
| m4 已裝備／已售罄截圖 | 已修好 | 新增 `47_shop_equipped_soldout.png`：頭像框「金環」mint 底＋綠框＋「已裝備」chip＋disabled「已裝備」；寶箱×1 sink 底＋「已售罄」chip＋disabled「已售罄」；對應 `_draw_shop` L8180–8210、L8234–8247。 |
| m5 詳情底部 | 主要已修（尾項 P4） | hint 縮短（L6714／L6831），19／24 完整顯示唔再截；bonus `_fit_text(..., 276, 10)`（L6802）右端 ≤ x 864，同寶石掣（872..1012）有 8px 空；寶石掣標籤「寶石補 1 片（25）」完整。**未改**：Lv5 效果行（L6818–6819）長文仍以「…」截斷（24、19）；hint baseline 752 離 panel 底 760 仍 8px。唔撞、只係截字同偏緊 → 留 P4。 |
| m6 empty panel CTA | 已修好 | 43 sub baseline 466、CTA top 476（`_collection_empty_cta_rect` L4470–4471），中間約 10px＋字高留白，唔再黏住。 |
| m7 empty 文案 | 接受 | 43 語境化三組文案同 design-pack §5.5.2 一致。 |
| m8 詳情寶石掣 | 已修好 | `_click_card_detail_gem` L6518–6526：唔夠寶石 → error sfx＋`_toast("寶石不足：仲差 N 寶石")`，唔開 confirm；夠錢先 `_open_gem_confirm("shard", card_id)`。同商店一致；test_ui L1417 有斷言。 |
| m9 capture hover | 已修好 | `tools/capture_screenshots.gd` L36–45：每張影完 `hover_pos = Vector2(-1,-1)`＋`queue_redraw()`；02／44 用 `_motion` 刻意設 hover。42 已無殘留。 |
| m10 idle redraw | 已修好 | `_process` L3376–3383：`busy = battle or toast_timer>0 or shop_message_timer>0 or _meta_anim_t<1 or cur_key != _idle_key`，`redraw_now = busy or _idle_was_busy`；`_gui_input` L3390、`_unhandled_key_input` L3442、`_toast` L305、`_shop_toast` L1652、`_start_overlay_anim` L601 各自 `queue_redraw()`。test_ui L1130–1132 有 filter 改變令 idle key 變嘅斷言。 |

### Checklist 重判（#2、#4、#9、#13）

| # | 重判 | 理由 |
|---|---|---|
| 2 | **Pass** | 01／40／42 收藏卡同 rail 都係「12／32 張」，進度條約 37.5%，冇「已全集齊」；版式／入口／頂欄維持過。 |
| 4 | **Pass** | `M_MUTED #6f5a6b`（on M_SINK ≈5.1、on M_DISABLED_BG ≈5.1）、`M_SKY_INK #1f6fa8`（on M_CARD ≈5.1）、任務已領取分數 `M_INK2` on `M_SINK` ≈5.4；45／02／13 目視清楚。 |
| 9 | **Pass（有註）** | 任務分數唔再壓條；toast 唔再截；詳情 hint／bonus 唔撞唔切；empty 副文／CTA 有呼吸位。剩 Lv5 長效果行仍截「…」（唔撞，P4 m5 尾項）。 |
| 13 | **Pass** | idle gating 已實作＋各輸入路徑自己 `queue_redraw()`；test_ui 有斷言；47 張截圖全為最終狀態（42 toast、40 badge、47 已裝備／已售罄都正常），冇「畫面唔更新」跡象。 |

### 新觀察（全部 nit／觀察，冇新 blocker／major）

1. **27 第三行「開箱手氣」橙框**：capture 前一步 `_click(_deck_preset_confirm_cancel_rect())` 座標 (710, 530) 剛好落喺第三行（row rect 348..1252 × 504..624），`_gui_input` 把 `hover_pos` 設咗做 click 座標，所以 27 帶住 hover。係真實 hover 座標、唔係舊相殘留（`_capture()` 已清）。41 嘅 help rail 橙框同理（就係剛 click 嘅幫助掣）。可選衛生：capture 喺唔想見 hover 嘅鏡頭前清 `hover_pos`（P4）。
2. **詳情卡 icon 嘅 idle 擺動**：`_draw_card_detail` L6620 用 `anim_time` 做 bob；idle gate 生效後，淡入完（120ms）就停格，唔會再擺。冇 spec 要求 idle 動畫，靜態可接受；如想保留要將呢類狀態加入 `busy`（P4，唔急）。
3. **`_idle_scene_key()` 覆蓋面**：已包 overlay 狀態、filter／選中卡／分頁／商店 index／聯賽 scroll／confirm 欄位／reveal 數／deck／preset／hover／銀幣／寶石／聯賽分／toast 文字。missions 進度、已裝備外觀、天賦點唔喺 key 入面，但佢哋只會經 `_gui_input`／`_unhandled_key_input`（已 `queue_redraw()`）改，暫時冇漏；日後新增「非輸入觸發」嘅 meta 狀態改動要記住加 key 或 `queue_redraw()`。
4. **n3（38 result 文案）／`theme_dawn` 截圖／help keycap**：維持 out of scope／P4，同上一輪一樣。
5. **測試全綠**：冇 Bash 獨立跑；test_ui 新增斷言（12／32、idle key、詳情寶石掣 toast）已喺 source 讀到，其餘沿用實作方陳述。

### 最終結論：**可出貨（冇 blocker、冇未修 major）**

M1–M4 全部已修好；m1、m3、m4、m6、m8、m9、m10 已修好；m2、m7 接受（spec 已更新）；m5 主要已修、剩 Lv5 截字留 P4；n6、`theme_dawn` 截圖、help keycap、n3 留 P4／另開單。
