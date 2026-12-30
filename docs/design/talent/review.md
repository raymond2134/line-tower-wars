# 局外天賦系統 — 實作後設計評審

**結論：有條件出貨（只限文件）**——產品角度（邏輯、數值、UI、截圖、測試）全部通過，冇 production code 必改項；條件係修正 design-pack 兩處文件筆誤（§5.4.9 稅收例、§5.4.8 Build A／B／C「核心狀態」欄）同 README 一句措辭。三項都唔使改 code。

- 評審對象：`docs/design/talent/design-pack.md` v2、`brief.md`、README v0.14.0
- 實作檔案（只讀）：`scripts/game_data.gd`、`scripts/meta.gd`、`scripts/simulation.gd`、`scripts/main.gd`
- 截圖：`screenshots/01_menu.png`、`35`–`39`、`08_help.png`、`09_pause.png`、`12_result_win.png`
- 測試實跑：`test_sim` 1,113／`test_ai` 431／`test_meta` 1,872／`test_ui` 827 = **4,243 checks，全部 PASS**；`capture_screenshots` 通過，`screenshots/` 39 張 PNG。
- 本次評審只寫本檔；冇改任何其他檔案。

狀態圖例：**符合**＝同規格一致；**偏差可接受**＝同規格有出入但意圖正確、有理由，唔使跟進；**要跟進**＝文件或實作要改。

---

## 1. 對照表（design-pack §5.1–§5.8）

| 規格項 | 狀態 | 證據／備註 |
|---|---|---|
| §5.1 主選單入口 rect／hover／顏色／文字（3 種 label）／K／底部「K 天賦」 | 符合 | `main.gd` `_talent_menu_rect()` = `Rect2(68,16,380,52)`（L3690 附近）、`_talent_menu_label()`／`_talent_menu_label_color()`（L6506–6638）；`01_menu.png` 顯示「天賦　Lv 12 · 可用 3 點」金；README L22、L279 |
| §5.1 talent overlay：backdrop 0.62、panel `320,110,960,680`、頂金條 4、標題 20 金、× 32×32、XP bar `348,160,900,6`、header y188、divider y198、三欄 `348+i*306`、欄底 `292×512`、欄頭 accent 20／狀態 11、4 個區塊 label、8 卡 rect、重置 `348,730,200,34`、hint `568,752` 12 | 符合（header 歷練格式＝偏差 3） | `main.gd` L3690–3724、L6730–6955；`35_talents_lv1.png`、`36_talents_build_a.png`、`37_talents_build_c_mastery.png` 尺寸／位置逐項對得上 |
| §5.1 鍵：Esc／K 閂 overlay，K 開／toggle | 符合 | `main.gd` L2926–2929（overlay 開時 Esc／K 閂）、L2979–2981（menu 開）、L3196（點入口） |
| §5.1 toast 文案／顏色／sfx | 符合 | `main.gd` `_talent_try_buy` L6674–6691、`_talent_do_reset` L6694–6700、`_talent_fail_text` L6506–6638；成功 UNLOCK、核心／精研 GOLD、錯 WARN＋`sfx error`；文案逐句對得上 |
| §5.1 結算 y520「· 歷練 +%d」／封頂「· 歷練已封頂」；y548「· 升至 Lv %d（天賦點 +%d）」 | 符合（封頂判斷＝偏差 6） | `main.gd` `_result_xp_suffix`／`_result_levelup_suffix` L7002–7017、結算繪製 L7101–7163；`38_result_xp.png`、`12_result_win.png` |
| §5.1 局內：開局 toast「天賦生效：…」（summary 為「—」唔彈）；暫停頁摘要 `(800,598,13)`＋「（剩 %d 點未用）」 | 偏差可接受（顏色＝偏差 4） | `main.gd` L1870、`_draw_pause_overlay` L6981–6999；`38`／`39`／`09_pause.png`；summary 為「—」時唔彈（`_toast` 前判斷） |
| §5.1 HELP_TEXTS 13→14＋「其他按鍵」尾加「K 天賦」 | 偏差可接受（字級 13→12、行距 16、段距 3＝偏差 5） | `main.gd` L80–95（14 條；第 13 條文字同規格一致）；`08_help.png` 14 段全顯示、最後一行 baseline ≈771 < 閂掣頂 806、無溢出 |
| §5.2 視覺：accent／hover／鎖色、字級、卡樣式（小／強／核心／精研）各狀態 | 偏差可接受（強卡 locked 無 pip＝偏差 7；小卡 hover 加 PANEL_LIGHT 底；核心 locked_prereq 用 PANEL＋BORDER；欄底無邊框） | `main.gd` L76–78（`COL_TALENT_HOVER`／`LOCK_BG`／`LOCK_BORDER`）、L6789–6955；`35`／`36`／`37`；card rect 同字級對得上；`talent_mods` 精研 hover 句用 `mastery_desc` |
| §5.3 `talent_core_state` 6 級次序 | 符合 | `meta.gd` L1999–2021（unknown→chosen→locked_core→locked_prereq→points→available）；`test_meta` 覆蓋 9 核心狀態 |
| §5.3 `talent_can_buy` 4 tier 次序＋reason | 符合 | `meta.gd` L2025–2088；reason：`unknown`／`maxRank`／`locked`／`points`／`coreChosen`；`test_meta` |
| §5.3 `talent_buy`／`talent_reset`／每次成功即 `save_profile()` | 符合（重置無確認窗＝偏差 8） | `meta.gd` L2092–2132；`main.gd` `_click_talents` L6703–6727、`_talent_do_reset` L6694–6700（used<=0 直接 return，無 toast、無音效） |
| §5.4.1 XP 曲線 `xp_need`／`xp_for_level`／`level_from_xp`、錨點 455／1855／4680、封頂 4,680 | 符合 | `game_data.gd` L1087–1109（`XP_TOTAL_CAP := 4680`）；自行驗算 Lv10 = 225+180+50 = 455、Lv20 = 475+855+525 = 1855、Lv30 = 725+2030+1925 = 4680；`test_meta._test_talent_xp_curve` |
| §5.4.2 XP 來源：名次 120／90／70／50、開箱 +10、每日 +25、每週 +75、里程碑 +50、成就 0、forfeit 0 | 符合 | `meta.gd` L1794–1796、L1818（forfeit 0）、L1170、L1249、L1038；`test_meta._test_talent_xp_sources`；`38`／`12` 顯示 +120 |
| §5.4.3 結構／硬性質／全滿表（30 點、兩核心買唔到、跨版一半、clamp ≥0.50） | 符合（稅收一行見偏差 1） | `game_data.gd` L1185–1270；`test_meta._test_talent_api_and_builds`、`test_sim`；實作稅收精研 `vault_bonus += int(floor(m/5.0))` → m10 每座 5+2 = 7，同 §5.4.3 表「vault 5+2 = 7（+40%）」一致 |
| §5.4.4 24 節點（id／名／max_rank／cost／link／desc／mastery_desc） | 符合 | `game_data.gd` L301–389；`TALENT_NODE_INDEX` 24 個；`test_meta._test_talent_nodes_and_mods`（L1530–1593）逐個核對 id／名／上限／link／小合 5／強合 5 |
| §5.4.5 常量＋`talent_mods(spent)` 17 key 公式（塔／怪／金）、`identity_talent_mods()` | 符合 | `game_data.gd` L1185–1283；`talent_mods` 公式同規格偽碼逐行一致（`t_dmg *= 1+0.15+0.015*m`、`interval max(0.50, 1-0.15-0.006*m)`、`build max(0.50, 1-0.15-0.005*m)`、`upgrade max(0.50, 1-0.20-0.015*m)`、`vault_cost max(0.50, 1-0.20-0.01*m)`）；`test_sim` 覆蓋 m0／m5／m10 |
| §5.4.6 `simulation.gd` hooks（只人類 index 0；AI identity；開局資金／每 tick 收入／金庫／賞金／怪 HP／speed／armor／潮湧 count／hp／leak／`_effective_interval` 疊乘） | 符合 | `simulation.gd` L79、L142–171（`talent_mods` snapshot、AI `identity_talent_mods()`、`p.gold = START_GOLD + start_gold_bonus`）、L405–429（vault_income_bonus／income_per_tick）、L508–811（怪／基礎波）、L1369（bounty）、L1495–1496（interval）；`test_sim`（91 處 talent 相關） |
| §5.4.7 存檔 v5、`talent` 欄 `{xp, spent}`、v4→v5 保留／唔 backfill／自動存、v3→v5 清 XP、`normalize_talent`、API、XP hooks、`new_match_options` 帶 snapshot | 符合 | `meta.gd` `PROFILE_VERSION`（見 L537–666）、L573–588（v4 保留→`create_initial_talent()`、`migrated_from_legacy = true`；v3 先 `_migrate_v3_to_v4()` 再 `create_initial_talent()` 清 XP）、L635–637 自動 `save_profile()`；`normalize_talent` L117–133；`new_match_options` L2203–2215；`test_meta._test_talent_migration_v5` |
| §5.4.8 示範 build A–G | 符合（表內「核心狀態」欄 3 處筆誤＝偏差 2；Build 分配＝偏差 10 核對無誤） | `test_meta._test_talent_api_and_builds`；`36_talents_build_a.png`（塔破陣 20＋怪小強 10；怪 3 核「尚差 10」、金 3 核鎖）、`37_talents_build_c_mastery.png`（金賞金＋精研 10） |
| §5.4.9 局內效果驗證例（16 項） | 偏差可接受（稅收 m10 一行係 design-pack 筆誤，見偏差 1；其餘 15 項 pass） | `test_sim`（5.4.9 全部驗證例）；例：破陣精研 10 `11×1.16×1.30 = 16.588`、金庫結算 vault 滿 5+3 = 8、賞金滿 ×1.50、開局 150+12+18 = 180 |
| §5.5 Asset manifest（無新 bitmap／音效；重用 click／error／`_toast`；新 const） | 符合 | 無新 asset 檔；`main.gd` 只加 `COL_TALENT_*` 3 個、`game_data.gd` 加 `TALENT_*`／XP 常數；`sfx.play("click")`／`sfx.play("error")` |
| §5.6 測試計劃 | 符合（超出估值） | 4 檔 4,243 checks（估 ~3,150）；`test_meta` 有 `_test_talent_xp_curve`／`_test_talent_nodes_and_mods`／`_test_talent_sanitize_normalize`／`_test_talent_xp_sources`／`_test_talent_migration_v5`／`_test_talent_api_and_builds` |
| §5.7 截圖計劃 34→39（01 重影、35 Lv1、36 Build A、37 Build C 精研、38 結算、39 暫停） | 符合（01 重影／新檔時序＝偏差 9） | `screenshots/` 共 39 張；6 張指定畫面逐一核對（見 §3） |
| §5.8 README 更新（v0.14.0、局外成長段、存檔 v5、K、HELP 14、截圖 39、測試數） | 符合（細節見 §8） | README L3、L22、L26–48、L79、L174、L234–237、L263–274、L279 |

### §6 驗收 checklist

| 項目 | 狀態 | 證據 |
|---|---|---|
| Lv1 1 點；Lv30 4,680、30 點 | 通過 | `test_meta`；`35` 顯示 Lv1／1 點 |
| 30 點總數、兩核心買唔到、點完核心剩 10、單版 30、三版 0 核心 30（build A–G） | 通過 | `test_meta._test_talent_api_and_builds` |
| 9 核心可買／互斥／可重置；24 節點 id 齊 | 通過 | `test_meta`（L1530–1593）；`TALENT_NODE_INDEX.size() == 24` |
| `talent_can_buy` 6 reason；UI toast 對應 | 通過 | `meta.gd` L2025–2088；`main.gd` `_talent_fail_text`；`test_meta`／`test_ui` |
| normalize：非法 core／強前置／超支清，保留 xp | 通過 | `game_data.gd` `sanitize_tree_spent` L1112–1164；`meta.gd` `normalize_talent`；`_test_talent_sanitize_normalize` |
| v4→v5 保留舊欄位、Lv1、1 點、無 backfill、自動存；v3→v5 清 XP | 通過 | `meta.gd` L573–588、L635–637；`_test_talent_migration_v5` |
| `new_match_options` snapshot；AI identity；對局中 snapshot 不變 | 通過 | `meta.gd` L2203–2215；`simulation.gd` L142–171；`test_sim` |
| §5.4.9 數值驗證例 | 通過（實作數值同 §5.4.3／§5.4.4／§5.4.5 一致；§5.4.9 稅收行文字筆誤） | `test_sim` |
| UI：8 卡 rect、pips、鎖、hover 全句、重置免費即時、K／Esc、結算／暫停文案、HELP 14 | 通過 | `test_ui`（827 checks）；`08`／`09`／`35`–`39` |
| 截圖 39 張（含重影 01）；README 更新 | 通過 | `screenshots/`；README |
| 無新 bitmap／音效；1600×900 可讀、`_fit_text` 無溢出 | 通過 | `_fit_text` 截斷加「…」；`08`／`35`–`39` 無截字、無重疊 |

---

## 2. 截圖評審

| 截圖 | 結果 | 觀察 |
|---|---|---|
| `01_menu.png`（重影） | Pass | 左上 `(68,16,380,52)` 金色「天賦　Lv 12 · 可用 3 點」居中，同右上銀幣／寶石 chip 無重疊；底部按鍵提示有「K 天賦」；右下 v0.14.0。同 §5.1 一致。 |
| `35_talents_lv1.png` | Pass（minor 觀察） | Lv1／30、歷練 0／4680、可用點數 1（金）；XP bar 空；三欄並排、欄頭 accent（塔 #86cdf5／怪 #ff9f43／金 #ffd166）、右上「核心：未選」；4 區塊 label 位置正確；小卡可點（堅壁 0／3、鋒刃 0／2、起步 0／4、精算 0／1）；強卡鎖：深底＋橙 tag「需堅壁滿」等＋「0／max」、無 pip；核心鎖 tag「需小 5＋強 5」、無 accent bar；精研鎖「核心精研」「需先選此版核心」、10 粒灰 pip、0／10；重置灰；hint 預設句。無重疊、無截字。**Minor**：小卡未點 pip 用 `COL_BORDER`，在 `COL_PANEL` 深底上對比低（截圖上僅隱約可辨）；精研 10 粒灰 pip 偏細；「核心精研」label（y 642）同精研卡（y 650）只有 8px，稍緊但可讀。 |
| `36_talents_build_a.png` | Pass | Lv30／30、歷練已封頂（金）、可用點數 0；塔欄全滿＋破陣 chosen（fill `COL_PANEL_HI`、金框 2.0、頂金條、左金 bar、名金、tag「已選」），疾風／巧築「已選其他核心」灰；怪欄小／強滿（金框 1.4、金 pip、3／3、2／2），3 核心 tag「尚差 10」橙 `COL_WARN`＋左 accent bar；金欄未點（強鎖「需起步滿」「需精算滿」、核心「需小 5＋強 5」、精研鎖）；重置掣亮；hint 預設。狀態層級清楚，無重疊。 |
| `37_talents_build_c_mastery.png` | Pass | 金欄 Build C：起步 4／4、精算 1／1、厚蓄 3／3、善算 2／2、賞金 chosen；稅收／金庫「已選其他核心」；精研卡 hover 中（底 `COL_PANEL_LIGHT`、框 HOVER 1.5）：「核心精研 · 賞金」、「每級 賞金再 +2%（10 級合計 +20%）」、10 粒金 pip、10／10；欄右上「核心：賞金 · 精研 10」；底部 hint 換成「效果：每級 賞金再 +2%（10 級合計 +20%）」。塔／怪欄全 0 鎖。無截字。 |
| `38_result_xp.png` | Pass（capture 時序 minor） | 米色 B-01 結算面板；「銀幣 +150 · 寶箱 +1（去「卡牌收藏」開箱）· 歷練 +120」（歷練金色）同一行無重疊；「勝出：紅營 · 升至 Lv 13（天賦點 +1）」（綠）；「聯賽分 +30 → 530（先鋒 II）」。**Minor**：開局 toast「天賦生效：塔：小 5・強 4｜怪：—｜金：—」同結算同框，係 capture 流程（開局後即結算）造成；正常對局 3 秒 toast 早已消失，唔影響文字遮擋。 |
| `39_pause_talents.png` | Pass（minor 觀察） | B-01 暫停面板 4 鈕；底部摘要「已啟用天賦：塔：破陣｜怪：小 5・強 5｜金：—」置中 B01_MUTED，fit 440 無截字；對比略淡但可讀。**Minor**：面板外下方有同一句開局 toast（capture 時序；實戰中開局數秒內暫停會同時見到兩處，可接受）。底部怪物卡「未解鎖 50s 後」係開局倒數，非天賦問題。 |
| `08_help.png` | Pass（偏差 5 可接受） | B-01 玩法說明面板 `380,36,840,828`；14 段全部顯示，12px、折行闊 780、左 x410、右約 1190（面板右 1220，餘約 30px）；最後一段 baseline ≈771 < 閂掣頂 806；第 13 段天賦文字完整；無溢出、無截字。行距 16／段距 3 偏密但 1600×900 下清晰。 |
| `09_pause.png` | Pass | 新檔 Lv1 未花 1 點：「已啟用天賦：—（剩 1 點未用）」B01_MUTED 置中，同實作／README L48 一致；其餘 UI 如舊。 |
| `12_result_win.png` | Pass | 「銀幣 +150 · 寶箱 +1（去「卡牌收藏」開箱）· 歷練 +120」；「勝出：紅營 · 升至 Lv 7（天賦點 +3）」；「定級賽 2／3 · 聯賽分 +25 → 50」；無開局 toast。同規格一致。 |

---

## 3. 數值／規則驗收

| 項目 | 結果 | 依據 |
|---|---|---|
| XP 曲線錨點：Lv10 455、Lv20 1855、Lv30 4680；封頂 4,680 | Pass | `game_data.gd` L1087–1109；自行驗算三錨點吻合；`test_meta._test_talent_xp_curve` |
| 30 點分配：Lv1 已有 1 點，Lv30 共 30 點；每版 小 5＋強 5＋核心 10＋精研 10 = 30 | Pass | `TALENT_TIER_POINTS`／`create_initial_spent`；`test_meta` |
| 核心互斥：同版 3 核只可選 1；兩核心最低 40 點買唔到 | Pass | `talent_can_buy` core 分支回 `coreChosen`／`maxRank`；`test_meta`、`36`（疾風／巧築「已選其他核心」）、`37`（稅收／金庫「已選其他核心」） |
| 前置 gating：強卡需對應小卡滿；核心需小 5＋強 5；精研需已選核心 | Pass | `talent_core_state`／`talent_can_buy`／`sanitize_tree_spent`；`35`（鎖 tag）、`36`（金欄鎖）、`test_meta` |
| 跨版一半限制：點完核心（20）剩 10 只可另版小＋強或自己精研，買唔到第二個核心 | Pass | `test_meta` Builds；`36`（塔已選後怪 3 核「尚差 10」）、`37`（塔／怪欄全鎖） |
| 重置：免費、保留 xp、`refunded = used`；used==0 回 `{ok:false, refunded:0}`；UI 灰掣點擊無效 | Pass | `meta.gd` L2125–2132；`main.gd` L6694–6700；`test_meta`／`test_ui`；`35`（灰掣）、`36`（亮掣） |
| 只影響人類玩家：AI 用 `identity_talent_mods()`（全 1.0／0 加成） | Pass | `simulation.gd` L170；`test_ai`（431 checks）、`test_sim`（AI identity） |
| 金幣只改局內資金：開局資金／每 tick 收入／擊殺賞金／金庫；唔加帳號銀幣 | Pass | `simulation.gd` L171、L405–429、L1369；`meta.gd` `apply_match` 銀幣來源只有名次銀幣，同天賦無關；`test_sim`、`test_meta` |
| 金庫基礎「每座結算 +5」（金庫塔）＋天賦 `vault_bonus`（稅收精研 m/5 或金庫核心 +3），複利沿用 | Pass（同 §5.4.3／§5.4.4／§5.4.5 一致；§5.4.9 筆誤） | `simulation.gd` L405–424；README 金庫塔「每次收入結算 +5 資金」；`test_sim`（tax m0 = 7，m10 = 7＋vault_bonus 2；金庫 5+3=8） |
| snapshot 開局鎖定：`new_match_options()` 帶 `talents` 深拷貝；對局中改 meta 唔變 | Pass | `meta.gd` L2160–2164、L2203–2215；`simulation.gd` L142–144；`test_sim`（snapshot 隔離） |
| forfeit 0 XP、0 銀幣、0 箱；結算唔顯示歷練／升級句 | Pass | `meta.gd` L1794（`if not forfeit`）、L1818–1820；`main.gd` L2101–2105、`_result_xp_suffix`；`test_meta` |
| 結算封頂：`xp_match > 0 and xp <= 0` →「· 歷練已封頂」；否則「· 歷練 +%d」 | Pass（偏差 6） | `main.gd` `_result_xp_suffix` L7002–7017；`test_ui` |
| 24 節點數值：小合 5／強合 5（塔 3+2／2+3、怪 3+2／2+3、金 4+1／3+2）；核心 10 點；精研 10 級 | Pass | `game_data.gd` L301–389；`test_meta._test_talent_nodes_and_mods` |
| 全滿主維度：破陣 1.508（+50.8%）、疾風 0.79（+46.8% DPS）、巧築 upgrade 0.65（−35%）、獸王 ×1.61＋armor 1、督軍 ×1.38、潮湧 11×1.20×1.21、稅收 19／tick＋vault 7、賞金 ×1.50、金庫 vault 8＋cost 0.70 | Pass | `talent_mods`；`test_meta`／`test_sim`（公式逐項） |
| 下限 clamp：interval／build／upgrade／vault_cost ≥ 0.50 | Pass | `talent_mods`；`test_sim` |
| 防禦式讀取：非法 core／強前置未滿／mastery 無 core／超支 → 清；保留 xp | Pass | `sanitize_tree_spent`、`normalize_talent`；`test_meta._test_talent_sanitize_normalize` |

---

## 4. 偏差／假設清單

### 4.1 已知 10 項（判定）

| # | 內容 | 判定 | 理由 |
|---|---|---|---|
| 1 | 稅收精研 m10：design-pack 文字與實作「每座 +2」不同（基礎 5→7） | **可接受（文件筆誤）** | 精確講：§5.4.3 表寫「vault 5+2 = 7（+40%）」、§5.4.4 寫「m10 → +2」、§5.4.5 公式 `vault_bonus += floor(m/5)`，三者一致支持「合計 +2」；只有 §5.4.9 例寫「m10 金庫每座 +5+2+2=9」（多計一次 +2）同其餘三處矛盾。實作跟 §5.4.3／§5.4.4／§5.4.5，node desc「每 5 級 每座金庫結算 +1（10 級合計 +2）」同 README L45 一致。**要跟進：改 design-pack §5.4.9 一行（改 9 → 7），唔改 code。** |
| 2 | §5.4.8 Build A／B／C 表「核心狀態」欄寫 `points`，實作依 §5.3 回 `locked_prereq` | **可接受（表筆誤）** | 依 §5.3 次序，核心未夠前置且同版未選其他核心 → `locked_prereq`（第 4 級），唔係 `points`。實作正確（`36` 怪核心「尚差 10」＝points 因怪小強已滿；金 3 核鎖「需小 5＋強 5」＝locked_prereq）。表內需要改嘅只有：**A「金 3 核 points」→ `locked_prereq`**、**B「塔 points」→ `locked_prereq`**、**C「塔／怪 points」→ `locked_prereq`**；A「怪 3 核 points」、B「金 points」、D「9 核心全部 points」、G「金 points」本身正確，唔好一併改。`test_meta` 已按 §5.3 驗證。 |
| 3 | 天賦頁 header 歷練顯示累積「歷練 x／4680」（封頂「歷練已封頂」＋金條） | **可接受（設計未定）** | §5.1 只寫「歷練 %d／%d」（封頂「歷練已封頂」），冇定義分子分母；實作取「累積 xp／XP_TOTAL_CAP 4680」同 XP bar 填 `xp/4680` 一致，亦同同列「Lv %d／30」語義一致。`35` 顯示「歷練 0／4680」，`36` 顯示「歷練已封頂」。建議在 design-pack 補一句確認此解讀（文件，非必改）。 |
| 4 | 暫停頁摘要用 B01_MUTED（配 v0.13.0 米色 B-01 面板），唔用規格 COL_MUTED | **可接受** | `_draw_pause_overlay` 用 B-01 面板，用 B01 色系係正確做法；`39`／`09` 可讀。 |
| 5 | HELP_TEXTS 加到 14 條後字級 13→12、行距 16、段距 3 | **可接受** | 為一頁容納 14 條；`08_help.png` 無溢出、無截字（最後行 771 < 按鈕頂 806），可讀。 |
| 6 | 結算封頂判斷 `xp_match > 0 and xp <= 0` | **可接受** | forfeit（`xp_match = 0`）唔顯示；滿級後非 forfeit 顯示「· 歷練已封頂」；唔會將「滿級但今場 +0」誤判成無歷練。`test_ui` 覆蓋。 |
| 7 | 卡視覺微調：強卡 locked 唔畫 pip、改右上 tag；核心 locked_prereq 用 PANEL 底＋BORDER 框；hover 非 chosen／locked_core 框用 HOVER；欄底無邊框 | **可接受** | 規格 §5.2 對 locked 強卡只指定 tag、冇指定 pip；省略 pip 令鎖卡更易辨；locked_prereq 用 PANEL 底＋BORDER 同 available 卡區分（available 有左 accent bar＋UNLOCK tag），`35` 可辨；欄底無邊框屬視覺簡化。 |
| 8 | 天賦重置冇確認窗（`_talent_do_reset()` 一按即退） | **可接受** | 設備免費、可即時再買回，重設計未要求確認；toast「天賦已重置，退回 %d 點」已提供即時回饋。 |
| 9 | 01_menu 重影＋之後截圖（09／11／12）見到新檔狀態（剩 1 點未用、結算歷練行） | **可接受（capture artifact）** | capture 流程先設 Lv12／已花 9 點影 01，之後重置新檔影 35 起；屬 §5.7 已標「重影」計劃。唔影響產品；跨截圖（01 Lv12 vs 09 Lv1）內部唔一致，評審時知悉即可。 |
| 10 | Build A＝塔破陣 20＋怪小強 10（30）；Build C＝金賞金＋精研 10（30） | **核對無誤** | 同 §5.4.8 表吻合；`36` 塔破陣＋怪小強（怪 3／3、2／2、3／3、2／2）；`37` 金起步 4、精算 1、厚蓄 3、善算 2、賞金、精研 10；`test_meta` Build A–C pass。 |

### 4.2 額外發現（評審新增）

| # | 內容 | 判定 | 備註 |
|---|---|---|---|
| E1 | design-pack 內部矛盾（稅收精研）：§5.4.3／§5.4.4／§5.4.5 = 合計 +2（vault 7）；§5.4.9 例 = 9 | **要跟進（文件）** | 同偏差 1 同一根源，已在 §4.1 #1 精確定位；改 §5.4.9 一行。 |
| E2 | design-pack §5.4.8「核心狀態」欄 3 處筆誤（A 金、B 塔、C 塔／怪） | **要跟進（文件）** | 同偏差 2；實作跟 §5.3 正確。 |
| E3 | README L48「升級時下一行『升至 Lv N（天賦點 +M）』」與實作／design-pack §5.1 不一致：升級句係加在 y548「勝出：X 營」同一行尾（「勝出：紅營 · 升至 Lv 13（天賦點 +1）」）；只有冇勝出行時才單獨一行 | **要跟進（文件 minor）** | `38`／`12` 截圖可見同一行；設計規格 §5.1 寫「y 548 升級時加『· 升至 Lv %d（天賦點 +%d）』」，係加尾綴。改 README 一句。 |
| E4 | hover 鎖定強卡／鎖定精研卡：底部 hint 會顯示「效果：…」句，但唔會講解鎖條件（強卡 locked 亦冇 hover 高亮）；例如精研鎖 hover 顯示「效果：強化已選核心」而唔係「需先選此版核心」。撳落去就會有 toast 講條件。 | **之後可以改（UX minor）** | `main.gd` `_talent_hover_text` 可加 locked 判斷：強卡 locked →「未解鎖：需先將 %s 升滿（%d／%d）」；精研 locked →「未解鎖：需先選此版核心」；核心 locked_prereq →「未解鎖：需先完成此版小天賦 5 點＋強天賦 5 點」。成本低、唔改數值。 |
| E5 | 小卡未點 pip 用 `COL_BORDER`（設計指定）在深底 `COL_PANEL` 上對比低；精研 10 粒灰 pip 細 | **之後可以改（視覺 minor，可維持）** | `35` 可見但偏暗；如要改善，可將未點 pip 改成 `COL_TALENT_LOCK_BORDER`（#22304a）或稍亮色；因設計指定 `COL_BORDER`，屬設計決定而唔係實作偏差。 |
| E6 | 截圖集冇「核心 available（tag『10 點』UNLOCK）」狀態同「重置成功 toast」畫面 | **之後可以改（截圖計劃 minor）** | 35 全鎖、36 塔 chosen／怪 points、37 金 chosen，冇一張係「小強已滿＋可用 10 點」嘅可買核心狀態；`test_ui` 有覆蓋 tag／色，唔影響功能。日後 re-capture 可補。 |
| E7 | 結算頁 `xp_suffix` 只在 `silver > 0` 時同銀幣行一齊畫（`main.gd` L7101 附近）；若理論上 silver<=0 而 xp_suffix 非空，歷練句會被略去 | **唔使改（理論 edge）** | 正常對局 non-forfeit silver = 150／100／60／40 > 0；forfeit `xp_match = 0`。現行遊戲流程觸發唔到。 |
| E8 | 暫停摘要 B01_MUTED 對比略淡（`39`／`09`）；同局開局數秒內暫停會同開局 toast 兩處重複同一句 | **可接受（minor）** | 可讀；重複僅限極短對局或 capture。可選：摘要改 `B01_INK2`、或開暫停時短暫唔畫 toast；唔急。 |
| E9 | README L45 金庫核心寫「每座金庫 +3」，node.desc／design-pack 寫「每座金庫每次結算 +3」；README 未提 §5.4.8 示範 build（非矛盾，屬補充） | **之後可以改（文件 minor）** | 數值一致，只係少了「每次結算」四字；build 表可加一句指向 design-pack §5.4.8。 |
| E10 | design-pack §5.6 測試數係估值 ~3,150，實測 4,243（README 寫實測，正確） | **之後可以改（文件 minor）** | 可在 design-pack §5.6 加「實測 4,243（v0.14.0）」備註。 |

---

## 5. 測試覆蓋摘要

| 測試檔 | checks | talent 相關 | 覆蓋重點（依 design-pack §5.6） |
|---|---|---|---|
| `tests/test_meta.gd` | 1,872 | 284 處 | `_test_talent_xp_curve`（錨點／封頂）、`_test_talent_nodes_and_mods`（24 節點、id、名、上限、link、小合 5／強合 5、accent、`talent_mods` 9 核心 m0／m5／m10）、`_test_talent_sanitize_normalize`、`_test_talent_xp_sources`（名次／箱／日／週／里程碑／成就 0／forfeit 0）、`_test_talent_migration_v5`（v4→v5 保留／無 backfill、v3→v5 清 XP、自動存、round-trip）、`_test_talent_api_and_builds`（can_buy 各 reason、9 核心 core_state、Build A–G、`talent_short_summary`） |
| `tests/test_sim.gd` | 1,113 | 91 處 | `talent_mods` 公式、§5.4.9 驗證例（箭塔 dmg／HP／interval、巧築、金庫造價、獸王、督軍、潮湧、開局資金、每 tick 收入、金庫結算、賞金）、snapshot 隔離、AI identity、`tower_range_of` 不變、`_effective_interval` 疊乘、下限 0.50 |
| `tests/test_ai.gd` | 431 | 6 處 | AI 唔受天賦影響、AI 行為照舊 |
| `tests/test_ui.gd` | 827 | 131 處 | 8 卡 rect、精研 10 pips、卡狀態色／tag、重置 disabled、toast 文案、HELP_TEXTS 14、K 開關、結算 y520／y548、暫停摘要 fit、截圖 39（含 01 重影） |
| 合計 | **4,243** | — | 全部 PASS（design-pack 估 ~3,150，實測超出） |

另：`tools/capture_screenshots.gd` 通過，`screenshots/` 39 張 PNG（34 舊＋5 新 35–39；01 重影）。未見覆蓋缺口；只有截圖集未含「核心 available／重置 toast」畫面（見 E6，非測試缺口）。

---

## 6. 建議

### 上線前必改（全部係文件，唔改 code）

1. **design-pack §5.4.9 稅收例**：「m10 金庫每座 `+5+2+2=9`」→「`+5+2=7`」（同 §5.4.3 表、§5.4.4、§5.4.5 一致）。依據：E1／偏差 1。
2. **design-pack §5.4.8「核心狀態」欄**：Build A「金 3 核 `points`」→ `locked_prereq`；Build B「塔 `points`」→ `locked_prereq`；Build C「塔／怪 `points`」→ `locked_prereq`（A 怪、B 金、D 全部、G 金保持 `points`）。依據：E2／偏差 2、§5.3 次序。
3. **README L48 措辭**：「升級時下一行『升至 Lv N（天賦點 +M）』」→「升級時喺勝出行尾加『· 升至 Lv N（天賦點 +M）』（冇勝出行時單獨一行）」。依據：E3、`38`／`12` 截圖、design-pack §5.1。

> 冇 production code 必改項。

### 之後可以改（按 impact／effort）

1. **鎖卡 hover 顯示解鎖條件**（impact 中／effort 低）：`_talent_hover_text` 對 locked 強卡／locked 精研／locked_prereq 核心加條件句，取代「效果：…」或並列。依據：E4。
2. **文件小修**（impact 低／effort 低）：README L45 金庫加「每次結算」、README 加 §5.4.8 build 指向；design-pack §5.1 補「歷練 x／4680」定義；design-pack §5.6 註實測 4,243。依據：E9、E10、偏差 3。
3. **小卡未點 pip 對比**（impact 低／effort 低）：未點 pip 由 `COL_BORDER` 調亮少少（例如 `#22304a` 系）；如維持設計就唔改。依據：E5。
4. **截圖補「核心 available（10 點）」＋「重置 toast」**（impact 低／effort 低）：下次 re-capture 時加。依據：E6。
5. **暫停摘要顏色／短暫重複 toast**（impact 低／effort 低）：可選改 `B01_INK2`，或開暫停時隱藏開局 toast。依據：E8。

### 唔使改

- 偏差 3（歷練 累積／4680）、4（B01_MUTED）、5（HELP 12px）、6（封頂判斷）、7（強 locked 無 pip、locked_prereq 視覺、欄底無邊框）、8（重置無確認窗）、9（01 重影／新檔時序）、10（Build 分配）——全部意圖正確、有理由。
- 結算 `xp_suffix` 的 `silver > 0` 條件（E7）——正常流程觸發唔到。
- §5.4.5 公式、§5.4.6 hooks、§5.4.7 存檔遷移——同規格一致，唔使動。

---

## 7. 文件一致性：README v0.14.0 對 design-pack v2

**一致（核對過）**
- 版本／存檔：README 寫 v0.14.0、存檔 v5、`talent` `{xp, spent}`、v3／v4 舊檔由 Lv1 起（1 點、0 已花、無 backfill、XP 0）——同 design-pack §5.4.7 及 `meta.gd` L573–588 一致。
- 數值表（README L43–45）逐項對 `game_data.gd`／design-pack §5.4.4：破陣、疾風、巧築、獸王、督軍、潮湧、稅收（精研合計 +2）、賞金（+30%／+2%／合計 +20%）、金庫（+3、−20%／−1%／合計 −10%）、小／強上限（塔 3+2／2+3、怪同、金 4+1／3+2）——全部一致，包括稅收精研「合計 +2」（同實作、§5.4.3、§5.4.4、§5.4.5 一致；只有 design-pack §5.4.9 一處寫 9）。
- XP：上限 4,680、錨點 455／1,855／4,680、公式、來源 120／90／70／50、棄權 0、箱 +10、日 +25、週 +75、里程碑 +50、成就 0——一致。
- 操作／文案：K、Esc／K／×、toast 例句、失敗 reason 6 句、hover 全句（精研用已選核心句）、暫停摘要（＋「剩 N 點未用」）、開局 toast、結算「· 歷練 +N」／「· 歷練已封頂」——一致。
- 測試數：README 寫 1,113／431／1,872／827，同實跑一致；design-pack §5.6 的 ~3,150 係估值（見 E10）。
- 截圖：README L279 描述 39 張、天賦頁 3 張（Lv1／Build A／Build C）同 `capture_screenshots` 一致。
- 主要檔案：README L263–274 列出 `game_data.gd`／`simulation.gd`／`meta.gd`／`main.gd`／`docs/design/talent/design-pack.md`／`review.md`——一致。

**差異（全部文件 minor，見 E3／E9）**
- README L48「升級時下一行」vs 實作「勝出行尾綴」（E3，要跟進）。
- README L45 金庫核心少「每次結算」四字（E9）。
- README 未提 §5.4.8 示範 build（屬補充，唔係矛盾；README L39 已註「數值以 `TALENT_NODES` 為準」）。
- README 冇寫天賦頁 header 具體「歷練 x／4680」（只寫「歷練進度條」；唔算矛盾，可補）。

**結論**：README v0.14.0 同 design-pack v2 冇數值或規則矛盾；只有上面兩句措辭同 design-pack 自身兩處筆誤需要修。修完之後，局外天賦系統可以正式出貨。
