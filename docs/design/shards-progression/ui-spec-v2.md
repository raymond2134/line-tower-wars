# UI Spec v2 — 碎片收藏、詳情、解鎖／升星確認窗、規則 modal（shards-progression）

> 配套：`design-pack.md`（數據、成本、growth curve）、`effects-lv3-lv5.md`（32 卡效果）、`api-and-open.md`（API／Q 表）。
> 基線：`collection-redesign/design-pack-v2-changes.md` 方向 A 版面（8×4、176×150、slim dock）；本檔只講 v2 新增／改動幾何同行為。v1 嘅詳情／確認窗細節已併入本檔，唔再另存。

---

## 1. 共用視覺 token

| 項目 | 值 |
|---|---|
| 解析度 | 1600×900；Noto Sans TC；`_draw()` 向量 UI |
| 卡面／詳情 accent | `tier_color(card_tier(cid))`（塔、怪都用自己 tier） |
| 卡面 icon 光環 | 維持 `card_kind_color(cid)`（塔藍 `#4c8fd6`；怪 tier 色）；**只**用於光環／art 底，唔用於階級 chip／碎片／確認窗 |
| tier 色 | 木 `#a3b18a`、銅 `#c98b5a`、銀 `#c7d2e0`、金 `#ffd166`、鑽 `#8be9fd` |
| 星級動作色 | 可升星金 `#ffd166`；可解鎖青 `#7dd3fc`／fill `#17607f`；5★ 完成綠 `#7ee787` |
| 暗色 | border `#22304a`、track `#0b1324`、muted `#8794ad`／`#8a97b3`、暗星 `#33415d` |
| Panel | fill `#131b2e`、border 2px accent、頂 4px accent bar；grow(10) accent 0.10 淡光；grow(14) black 0.25 陰影；四角裝飾線 |
| Scrim | 詳情／規則 0.80；確認小窗 0.72 `Color(0.015, 0.025, 0.06, 0.72)` |

`tier_name(t)`：木／銅／銀／金／鑽；`{階}階防禦塔`、`{階}階怪獸`、`{階}萬能碎片`。

---

## 2. 卡面（176×150；5 狀態）

| 狀態 | 條件 | 視覺 | 掣行為 |
|---|---|---|---|
| Locked | `!unlocked && shards < U` | 卡底 `#0f1626`、border `#22304a`；icon 正常畫再疊暗層 `Color(0.02,0.03,0.06,0.62)`；名 `#a9b6cf`；5 暗星 `#33415d`；sub-info `#8794ad`；頂條 `#22304a`；進度 `碎片 x／U`／`差 d`；bar fill tier 色 35% alpha | disabled `仲差 {d} 碎片`；click → toast「仲差 {d} 碎片先解鎖」＋ error |
| 可解鎖 | `!unlocked && shards >= U` | border 2px `#7dd3fc`；進度字青；右字 `可解鎖 ↑`；bar 全滿青 | **青主掣** fill `#17607f`／border `#7dd3fc`／text `#eaf9ff`；label `解鎖（{U} 碎片）`；click → **開解鎖確認窗**（唔即時扣） |
| 已解鎖・未夠 | `unlocked && stars<5 && shards+univ < next_cost` | 正常 border；進度 `碎片 x／C`、右 `差 d`；bar fill accent | disabled `仲差 {d} 碎片`；click → toast「碎片不足：仲差 {d}（{階}萬能得 {univ}）」＋ error |
| 可升星 | `unlocked && stars<5 && shards+univ >= next_cost` | border 2px 金；進度字金；bar 金（原始實金、萬能補足部分金 45% alpha／斜紋 optional）；右 `可升星 ↑`；亮星逐粒金 | **金主掣** fill `#ffd166`／border `#fff0b8`／text `#1a1406`；label `升星（{C} 碎片）`；click → 開升星確認窗 |
| 5★ 滿星 | `unlocked && stars==5` | 5 粒全金星；進度左 `5★ 滿星`、右 `{階}萬能 +1`、bar 全滿綠 `#7ee787`；border 普通 | 綠 disabled fill `#12261f`／border `#2f7d4f`／text `#7ee787`；label `已滿星 · 5★`；click → toast「已經滿星（5★）；重複碎片會轉做{階}萬能碎片」＋ error |

- 卡面階級文字用 `tier_name(card_tier(cid))`（塔都有）；5 星 pitch 12px（x+80、92、104、116、128）；`飛行` tag 放卡名行右對齊 x+166 baseline y+30。
- `New` badge／pulse 沿用 collection v2；非可升星／可解鎖時 border 1.5px `#7dd3fc`，600ms pulse。
- Replay／reveal 中 `5★` 卡顯示 `{階}萬能 +1`；`kind=="universal"` 用綠 `#7ee787`。
- Hover／pressed／selected 沿用 v2；locked hover 只提亮 border `#3a4f78`，唔抬升。

---

## 3. Toolbar／filter／資訊行

- 分類 chips 7 個沿用 collection v2。
- Quick chips（radio；再撳 active 回 `"all"`）：
  - `◆ 可解鎖 {L}`：`Rect2(1180, 82, 168, 34)`，filter `"unlockable"`；條件 `!unlocked && shards >= U`；off text `#7dd3fc`／border `#2c3b5e`；on fill `#175a75`／border 2px `#7dd3fc`／text `#eaf9ff`；off 且 L=0 disabled `#8794ad`。
  - `★ 可升星 {R}`：`Rect2(1356, 82, 176, 34)`，filter `"ready"`；條件 **`meta.can_star_up(cid)`**（含原始＋同階萬能補足；V9 已決）；金 chip。
- 資訊行 baseline 136 左：`顯示 {N}／32 張 · 已解鎖 {U} · 可解鎖 {L} · 可升星 {R} · 5★ {M}`，12px `#a9b6cf`。
- 資訊行右（x=1532 右對齊）：`萬能碎片　木 {n} · 銅 {n} · 銀 {n} · 金 {n} · 鑽 {n}`；label `#8a97b3`、數字用該 tier 色；每項前 6×6 菱形色塊；與左側留 ≥24px。
- Dock 預設文案更新（見 §8）。

---

## 4. 詳情 popup（`Rect2(568, 140, 464, 620)`；inner_x 588、inner_w 424）

**共通**：標題列 5 粒星（`MAX_STARS=5`；`name_max_w` 減 `5×16=80px`）；關閉掣不變；`←／→` 切卡、`Esc／Enter／Space／×／背景` 關（確認窗開住時除外）；`U` 鍵：unlocked 且 `can_star_up` → 開升星確認窗，否則 toast；`_card_detail_accent(cid) = tier_color(card_tier(cid))`；badge `{階}階防禦塔`／`{階}階怪獸`；屬性 tiles 展示 1★ 基礎值（詳情唔會因星級改 tile 數值；乘率喺進度區講）。

### 4.1 Unlocked

- 舞台 150、屬性 2×3、特性不變；舞台 icon 用 `draw_icon(..., maxi(1,stars), ...)` 支援 1..5★。
- 特性行：`_card_detail_trait_lines` 嘅塔改用 `tower_trait_lines(type)`（special text；空 →「單體攻擊，優先打最接近出口嘅怪」）。
- 分隔線 `my+414`（554）；section `卡片進度與升星` `my+432`（572）。
- **5-node 星軌**：`node_xs[k] = inner_x + 30 + k*(inner_w−60)/4`（618、709、800、891、982）；`node_y = my+450`（590）；半徑 11；連線 achieved 金，否則 `#2c3b5e`；node 內 `★`；achieved 金、next accent、其餘 muted。
  - labels baseline `my+472`（612）10px：`1★ 起始`、`2★ {C2}`、`3★ {C3}`、`4★ {C4}`、`5★ {C5}`（`C = star_shard_cost(cid, n)`；例 `2★ 10`、`3★ 20`、`4★ 30`、`5★ 40`）。
- **進度行** baseline `my+490`（630）10px：左 `原始碎片` muted；右：
  - `stars>=5`：`已滿星 5★（最高）· 重複碎片 → {階}萬能碎片`（綠 `#7ee787`）。
  - `can_star_up` 且 `shards >= next_cost`：`碎片 {x}／{C} · 可以升星！`（金）。
  - `can_star_up` 但要萬能補足：`碎片 {x}／{C} · 可用{階}萬能 {u}`（金）。
  - 未夠：`碎片 {x}／{C}（仲差 {d}）`（`#a9b6cf`）。
- **進度條** `Rect2(inner_x, my+496, inner_w, 11)`（636–647）：fill = 原始部分 `clamp(shards/C)`；混合補足段用金 45% alpha（fallback：`clamp((shards+univ)/C,0,1)` 純金 fill）。
- **加成行** baseline `my+518`（658）10px `#9fb0cc`：`升星加成：{屬性} ×{cur} → ×{next}（{next}★）` ＋（next=3：` · 解鎖局內 Lv4`；next=5：` · 解鎖局內 Lv5`）；5★：`已達最高倍率 ×1.60（5★）· Lv3／Lv5 效果已解鎖`（綠）。屬性字：塔 `傷害與生命`；怪有 shield `生命與護盾`；否則 `生命`。
- **Lv3 效果行** baseline `my+537`（677）11px：`[Lv3]` chip（accent fill 0.20、border accent 0.55、text accent.lightened(0.35)、26×14，x=inner_x，y=baseline−11）＋ text x=inner_x+32，`_fit_text(text3, inner_w−32, 11)`，`#cfd8ea`。
- **Lv5 效果行** baseline `my+555`（695）11px：`[Lv5]` chip（5★ 金／未到 muted）＋ text（stars<5 前綴 `（5★ 解鎖）` `#8a97b3`；5★ 綠 `#7ee787`）。
- **升星掣** `_card_detail_star_rect()` = `Rect2(588, 706, 424, 32)`，14px：
  - 原始夠：`升星到 {n+1}★（消耗 {C} 碎片）`（金）
  - 要混合：`升星到 {n+1}★（碎片 {x}＋萬能 {u}）`（金）
  - 未夠：`碎片不足（仲差 {d}）`（disabled；click toast）
  - 5★：`已滿星（最高 5★）`（綠 disabled）
  - click → 開升星確認窗，**唔即時升**。
- **Hint** baseline `my+612`（752）10px：`←／→ 切換卡牌 · U 升星 · Esc 閂埋　｜　碎片由寶箱抽到（每次對戰送 1 箱）`。全部 `_fit_text`。

### 4.2 Locked（Q10：灰色 1★ 基礎屬性）

- Badge `{階}階防禦塔`／`{階}階怪獸`；subtitle 前綴 `未解鎖 · `（muted）；art = tier accent darkened 0.35 ＋暗層 `Color(0.02,0.03,0.06,0.55)`；左上 `未解鎖` tag `Rect2(inner_x+10, my+70, 54, 18)`（fill `#22304a`、text `#a9b6cf` 10px）；標題 5 粒暗星 `#33415d`。
- 屬性 section 標題 `屬性（解鎖後 1★）`；tile label `#7d8aa6`、value `#a9b6cf`（hot tile value `#c7b27a`、左條金色 0.5 alpha）；特性 `#a9b6cf`／desc `#7d8aa6`。
- 進度區：
  - section `解鎖進度` `my+432`（572）。
  - 大進度條 `Rect2(inner_x, my+442, inner_w, 14)`（582–596）：可解鎖時全滿 tier 色；track `#0b1324`、border `#2c3b5e`。
  - 進度字 baseline `my+468`（608）11px：左 `原始碎片 {shards}／{U}`（唔 cap）；右 `可以解鎖！`（tier 色 lightened）或 `仲差 {d} 碎片` `#a9b6cf`。
  - 預覽行 baseline `my+488`（628）10px `#8a97b3`：`解鎖後 1★；升至 5★ 共需 {4B} 原始碎片（可補{階}萬能）。`
  - 第二行 baseline `my+508`（648）10px `#8a97b3`：`解鎖後可升星：3★ 解鎖局內 Lv4、5★ 解鎖局內 Lv5`。
  - 效果行 1／2（`my+537`／`my+555`）同位置但 muted `#8a97b3`，chips muted；Lv5 前綴 `（5★ 解鎖）`。
  - **解鎖掣** `_card_detail_unlock_rect()` = `Rect2(588, 706, 424, 32)`：可解鎖青主掣 `解鎖（消耗 {U} 原始碎片）`（click → 開解鎖確認窗，唔即時）；未夠 disabled `原始碎片不足（仲差 {d}）`（click → toast「仲差 {d} 碎片先解鎖」＋ error）。
  - Hint baseline `my+612`（752）：`←／→ 切換卡牌 · Esc 閂埋　｜　撳「解鎖」開確認小窗；原始碎片集齊先解鎖（唔可以用萬能碎片）`。
- 解鎖確認後，詳情即時轉 unlocked 1★ 版（同一個 modal）。

---

## 5. 確認小窗（升星＋解鎖共用外框）

### 5.1 共用 state／input

- `star_confirm_card_id: String = ""`、`unlock_confirm_card_id: String = ""`；**互斥**（最多一個有值）。
- `_open_collection()`／`_open_deck()`／`_open_rules()` 清空兩個。
- 有值時先畫現有畫面，再畫 scrim＋小窗；**最高 input 優先**：任何 click／key 先交俾確認窗（高過 rules／detail／base）；`M` 全域靜音照舊最前。
- `Enter`／`Space`／`KP_ENTER` = 確認；`Esc` = 取消；`←／→／A／D／U／L／R` 封鎖（唔切卡、唔開新窗、唔開箱）；`Space` 唔會開箱；`Tab` 不支援。
- 點 scrim = 取消（唔扣）；點 panel 內空位唔取消；點 × = 取消；開窗期間封鎖詳情關窗、切卡、開箱、filter toggle。
- 確認／取消後清 state，返原本 context（由詳情觸發 → 詳情仍開；由卡面觸發 → 留在 grid）。

### 5.2 幾何（兩窗相同）

- Scrim 全畫面 0.72；panel `Rect2(540, 228, 520, 444)`（x 540..1060、y 228..672）；關閉 × `Rect2(1012, 242, 32, 32)`；取消 `Rect2(564, 606, 228, 44)`；確認 `Rect2(808, 606, 228, 44)`；gap 16；panel fill `#131b2e`、border 2px tier accent、頂 4px tier bar；accent = `tier_color(card_tier(cid))`（塔都係）。
- 取消掣：fill `#3a4358`、border `#5a6888`、text `#e8edf7`、hover `#4a5570`、pressed `#2f374a`。
- 標題：20px `#ffd166`，x=564、baseline 266。
- 身分行：icon `Rect2(564, 282, 48, 48)`（`draw_icon(..., maxi(1,stars), accent.lightened(0.25), anim_time)`）；名 x=624 baseline 302 18px `#e8edf7`（`_fit_text(name, 300, 18)`）；副行 x=624 baseline 322 11–12px `#a9b6cf`；右邊 5 粒星右對齊 x=1036。

### 5.3 解鎖確認窗

- 標題 `確認解鎖`；副行 `{階}階 · {防禦塔／怪獸} · 解鎖後 1★`；右邊 5 粒星 12px（pitch 14）：第 1 粒金 `#ffd166`、其餘暗 `#33415d`。
- 分隔線 `(564,344)→(1036,344)` `#22304a`。
- Section `解鎖後（1★ 基礎值）` baseline 368 13px `#ffd166`；右邊 `未解鎖 → 已解鎖` 10px `#8a97b3`。
- Rows baseline 394／420／446（左 12px label `#a9b6cf`、右 13px value `#cfd8ea`）：
  - 塔：`生命`／`傷害`（`{dmg} ／擊`；0 → `—`）／`射程`（`{range} 格`；0 → `—`）。
  - 怪：`生命`／`護甲`／`移速`（`{speed} 格／s`）。
- 分隔線 `(564,470)→(1036,470)`。
- Section `今次消耗` baseline 492 13px `#ffd166`；右邊 `{U} 原始碎片` 10px `#8a97b3`。
  - Row 1 baseline 516：8×8 方形 token（tier 色）＋ `原始碎片（{階}）` 12px `#cfd8ea`；右 `−{U}　剩 {after}` 12px `#e8edf7`（`after = shards − U`）。
  - Row 2 baseline 540：8×8 菱形 token（tier 色）＋ `萬能碎片` 12px `#8a97b3`；右 `唔可以用嚟解鎖` 11px `#8794ad`。
  - Row 3 baseline 562 11px `#8a97b3`（`_fit_text(...,472,11)`）：after==0 → `解鎖後 1★；原始碎片清零。`；after >= C2 → `解鎖後 1★；剩 {after} 碎片（已夠升 2★：{C2}）。`；否則 `解鎖後 1★；剩 {after} 碎片（{after}／{C2}）留作 2★ 進度。`
  - Optional 行 baseline 584 10px muted：`Lv3 效果：{text3}`（`_fit_text(...,472,10)`）。
- 按鈕：`取消（Esc）`；**確認掣（青）** fill `#17607f`、border `#7dd3fc`、text `#eaf9ff`、hover `#1d7498`、pressed `#124c66`；label `確認解鎖（Enter）`；disabled fill `#1f2a3d`、border `#33415d`、text `#6b7a96`。

**流程**
1. 卡面青掣／詳情解鎖掣 → `_try_unlock(cid)`：`meta.can_unlock(cid)` 真 → `unlock_confirm_card_id = cid`（唔即時扣；sfx click）；假 → toast「仲差 {d} 碎片先解鎖」＋ error sfx。
2. 確認 → `meta.unlock_card(cid)`（重驗 `can_unlock`；`shards -= U; unlocked = true; stars = 1; save`）→ 成功：sfx `star_up`、toast「解鎖 {名}！1★」、清 state、卡即轉 unlocked 1★、`L` 減；詳情如開住即時轉 unlocked 版；grid 同步；`filter=="unlockable"` 變空則下一 frame 空狀態。
3. 失敗（讀檔後資料變咗）：關窗、toast「碎片不足（仲差 {d}）」＋ error；唔扣。
4. 取消：清 state、sfx click、唔扣。冇快捷鍵開解鎖窗（`U` 只限升星）；locked 詳情 Enter／Space 照舊關詳情。

### 5.4 升星確認窗 v2 更新

沿用 v1 外框同消耗區，v2 改：
- Panel accent = tier 色（同解鎖窗）。
- 副行：`{階}階{防禦塔／怪獸} · 升星 {stars}★ → {stars+1}★`。
- 右 5 粒星 16px：目前亮金、下一粒淺綠外框 `#7ee787`、其餘暗 `#33415d`。
- 屬性 rows baseline 394／420／446：塔 `生命`、`傷害`；怪 `生命`、`護盾`（有 shield 才列）。舊值 `#a9b6cf` → 新值 **綠 `#7ee787`** ＋ `（+{delta}）` 綠。
- 等級行（排屬性行後）：
  - `stars+1 == 3`：`局內最高等級　Lv3 → Lv4（只加數值）`（新值／動作綠）。
  - `stars+1 == 5`：`局內最高等級　Lv4 → Lv5（新效果）`。
  - 1★→2★、3★→4★ 冇等級行。
- 消耗區同 v1：連續 token 用 tier 色；`原始碎片` 先扣、`萬能碎片（{階}）` 補尾；`use_universal==0` 顯示 `−0（唔使）` muted；總計行 `總共 {C} 碎片：原始 {use_original} ＋ {階}萬能 {use_universal}`。
- `stars+1 == 5` 時 hint baseline 586 10px `#8a97b3`（`_fit_text(...,472,10)`）：`5★ 新效果：{text5}（升級後重複碎片轉{階}萬能）`；若 `after_original == 0` 省略括號字句；太長可省括號保留效果。
- 確認掣維持金（v1）：fill `#ffd166`／border `#fff0b8`／text `#1a1406`；label `確認升星（Enter）`。
- 確認成功 toast：
  - 3★：`{名} 升到 3★！局內最高 Lv4`
  - 5★：`{名} 升到 5★！局內最高 Lv5`（＋若有剩餘：`；剩餘 {n} 碎片轉為{階}萬能碎片`）
  - 其他：`{名} 升到 {stars}★！`
- 成功後：`meta.star_up(cid)`；sfx `star_up`；清 state；詳情／grid 即時重繪；5★ 剩餘碎片 1:1 轉同階萬能（唔可跨階；塔用自己 tier）。

---

## 6. 規則 modal（`Rect2(460, 100, 680, 700)` 一頁過；V11）

- Scrim、開關同 v1；頂 4px `#4c8fd6`；標題 `收藏規則／寶箱機率` 24px `#ffd166`，x=800 baseline 152；關閉 × `Rect2(1092, 112, 32, 32)`；內容 x=490、寬 620；footer 主掣 `閂埋（Esc）` `Rect2(730, 742, 140, 40)`（panel 底 800）。
- 6 段（heading 15px `#ffd166`；body 13px `#cfd8ea`；`_wrap_text(...,620,13)` 行距 20px）：
  1. **開箱**：`完成對戰送寶箱 ×1；每箱抽 3 份碎片（每抽 +1）。卡池永遠係全部 32 張卡（未解鎖、已解鎖、5★ 都會抽到）。`
  2. **權重**：`塔 25；怪獸：木 45／銅 27／銀 16／金 9／鑽 3。` `每階 4 張，所以全池總權重 = 700；抽到咩卡影響你有幾快儲夠該卡碎片。` 加塔五階表：`木 arrow｜銅 frost、watcher、venom、flame｜銀 cannon、tesla、armorBreaker｜金 sniper、vault、twin｜鑽 amplifier`。
  3. **解鎖**：`新卡預設未解鎖，只用該卡原始碎片解鎖（唔可以用萬能碎片）。` `解鎖成本按卡嘅階：木／銅 5、銀 4、金 3、鑽 2（塔按自己階）。` `儲夠可以喺收藏撳「解鎖」開確認小窗；確認先扣碎片，解鎖後 1★，多出碎片照保留。`
  4. **升星**：`已解鎖卡用原始碎片升星，最高 5★。原始唔夠可以用同階萬能碎片補（先扣原始、後扣萬能）。每次升星都要確認。` 成本表：`木／銅 10／20／30／40；銀 8／16／24／32；金 6／12／18／24；鑽 4／8／12／16（2★／3★／4★／5★；塔按自己階）。`
  5. **萬能碎片**：`5★ 後再抽到該卡碎片，1:1 轉為同階萬能碎片；升到 5★ 時剩餘原始碎片亦 1:1 轉化。萬能碎片只可補升星、唔可以解鎖、唔可以跨階用（例：木萬能只升木卡、鑽萬能只升鑽卡）。塔卡按自己階（例：箭塔 → 木；增幅塔 → 鑽）。`
  6. **升星同局內等級**：`數值倍率：1★ ×1.00、2★ ×1.15、3★ ×1.30、4★ ×1.45、5★ ×1.60（塔：傷害與生命；怪獸：生命與護盾）。局內最高 Lv：1–2★ Lv3、3–4★ Lv4、5★ Lv5。Lv3 同 Lv5 各有特殊效果，Lv4 只加數值；局內升級費 Lv5：塔 ×4.2、怪 ×3.9。效果字句喺詳情同局內提示睇。`
- 實作時用 `_wrap_text` 量高度；6 段總高約 560 + 標題 70 + footer 70 = 700。唔好溢出；如太逼，優先縮段距（唔好刪內容）。

---

## 7. Reveal／dock 文案

- Reveal tile（465×54）：
  - `kind=="shard"`、未解鎖未夠：`碎片 +1 · 而家 {shards}／{U} · 差 {d}` `#a9b6cf`
  - `kind=="shard"`、剛可解鎖：`碎片 +1 · 而家 {shards}／{U} · 可以解鎖！` `#7dd3fc`
  - `kind=="shard"`、已解鎖未夠：`碎片 +1 · 而家 {shards}／{next_cost} · 差 {d}` `#a9b6cf`
  - `kind=="shard"`、可升星（含混合）：`碎片 +1 · 而家 {shards}／{next_cost} · 可升星！` `#ffd166`
  - `kind=="universal"`：`已滿星 5★ · 轉化為{階}萬能碎片 +1（而家 {universal}）` `#7ee787`
  - `stars==5` 一定係 `universal`；tile click 開該卡詳情（locked → locked 版）。
- Dock 標題：`最新開箱 ×{n} · 碎片 +{n}`；開箱成功 toast：`開咗 1 個寶箱：+3 碎片`；`collection_filter = "all"` 照 v2（開箱後自動 reset 全部）。
- Dock 預設兩行：
  - 標題：`點樣解鎖同升星？` 14px `#ffd166`。
  - 第 1 行 13px `#cfd8ea`：`完成對戰送寶箱 ×1；每箱抽 3 份碎片。未解鎖卡儲夠原始碎片解鎖；已解鎖卡儲夠可升星（最高 5★）。`
  - 第 2 行 12px `#8a97b3`：`5★ 後重複碎片 1:1 轉同階萬能碎片（只可補升星）；解鎖同升星都會開確認小窗。`
  - 右邊 `規則／機率` 掣照 v2。

---

## 8. 流程／input 優先次序

1. `M` 全域靜音（最前，任何狀態）。
2. 確認窗（`star_confirm_card_id != ""` 或 `unlock_confirm_card_id != ""`）：所有 click／key 先交俾佢；確認／取消後清 state。
3. 規則 modal → 關閉。
4. 詳情 modal（`card_detail_id != ""`）：`←／→` 切卡、`U` 升星窗（若可）、`Esc／Enter／Space／×／背景` 關；locked 詳情無 `U`。
5. 收藏 base：filter toggle、卡面 click（解鎖掣開確認窗；其他開詳情）、開箱 CTA、dock、返回。
- `_open_collection()`／`_open_deck()`／`_open_rules()` 清 `star_confirm_card_id`／`unlock_confirm_card_id`；`_open_card_detail` 唔清（由卡面開窗時無 confirm；由詳情開 confirm 時詳情保留）。
- 開箱時 filter reset 全部（v2 已決）；開箱按鈕在確認窗開住時被封鎖（Space 唔會觸發開箱）。

---

## 9. Edge cases

- 解鎖確認窗開住時，碎片／萬能數字被改（讀檔／外部）：確認時 `meta.unlock_card` 重驗；失敗關窗＋toast，唔扣。
- 解鎖後 `stars` 必須 = 1；`unlocked=false` 時 `stars` 強制 1（`normalize_inventory`）。
- 5★ 卡詳情：`已滿星 5★（最高）· 重複碎片 → {階}萬能碎片`；Lv5 效果亮綠；升星掣綠 disabled。
- 5★ 卡再抽到：`kind="universal"`、`{階}萬能 +1`；唔會出現 `kind="shard"`。
- 升星到 5★ 時剩餘原始碎片：1:1 轉同階萬能並清零；toast 講剩餘 n；`star_up` 內部做。
- 混合支付：原始先、萬能補尾；萬能不足 → `can_star_up` false、掣 disabled；`unlock` 唔用萬能。
- 塔 tier：所有階級顯示、token、accent、萬能都跟 `card_tier(cid)`；卡面 icon 光環仍 `card_kind_color`（塔藍）。
- Filter `ready` 包含靠萬能補足（V9）；`unlockable` 只計原始碎片。
- Filter `unlockable` 解鎖最後一張後變空 → 下一 frame 空狀態；filter 恢復 `all` 與否沿用 v2（不自動改，只顯示空狀態加「睇全部卡」）。
- `stars_text` 要支援 1..5（Q6 實作驗證；`★` 數量、名稱寬度、確認窗、詳情、卡面）。
- 舊存檔 v2→v3：全部 `unlocked=true`、copies→shards、stars 1–3 保留；因此舊檔唔會見到 locked 狀態；`universal_shards` 由 0 開始。
- `deck` 只可包含已解鎖卡；`normalize_deck` 要剔走 locked（新檔 starter = default decks，所以初始牌組合規；舊檔全解鎖）。
- 詳情屬性 tiles 永遠 1★ 基礎值（唔乘星級）；加成行講倍率；避免同確認窗「Lv1 基礎值」混淆（確認窗 heading 都係基礎值，新值係乘星後）。
- 規則 modal 680×700 一頁過；字太長用 `_fit_text`／`_wrap_text`，唔好溢出 panel。
- 冇新 bitmap／dependency；確認窗、星軌、token、icon 全部 `_draw()` 向量。

---

## 10. 驗收 checklist（實作後）

- [ ] 新檔 `profile.json` v3：12 張 unlocked、20 locked；default decks 全部 unlocked。
- [ ] 舊檔 v2→v3：32 張 unlocked、stars/copies 保留、universal 全 0；`.tmp`→`.bak` 原子寫入正常。
- [ ] 塔 12 張全部有 `card_tier`；卡面／詳情／確認窗／規則表階級一致。
- [ ] 卡面 5 狀態視覺同掣行為（解鎖唔即時扣、開確認窗）。
- [ ] 解鎖確認窗：Enter/Space 確認、Esc／scrim／× 取消；萬能不可用；餘數文案正確；成功 toast／詳情即時轉 1★。
- [ ] 升星確認窗：屬性差舊→新綠高亮；消耗列原始＋萬能；3★ 有 `Lv3 → Lv4（只加數值）`；5★ 有 `Lv4 → Lv5（新效果）`＋hint；混合支付正確。
- [ ] 5★ 溢出／升星剩餘 1:1 轉同階萬能；跨階不可用。
- [ ] 詳情 unlocked：5-node 星軌（618/709/800/891/982）、進度行、加成行、Lv3/Lv5 效果行、掣 y=706、hint y=752，唔重疊。
- [ ] 詳情 locked：灰 1★ 屬性、解鎖進度、兩行預覽、效果 muted、掣 y=706、hint y=752。
- [ ] `★ 可升星` filter 包萬能補足；`◆ 可解鎖` 只計原始。
- [ ] 規則 modal 680×700 六段一頁過、無溢出；成本／倍率／塔階表同 code 一致。
- [ ] Reveal 四種 shard 狀態＋universal；開箱後 filter reset `all`。
- [ ] 輸入優先：確認窗 > 規則 > 詳情 > base；Space 唔會開箱；M 最前。
- [ ] 截圖：新檔 collection（locked mix）、locked 詳情、1★ 詳情、3★ 詳情、5★ 詳情、解鎖確認窗（餘數 0／有剩各一）、升星確認窗（2★→3★、混合支付、4★→5★）、規則 modal、reveal universal、開箱後 filter reset。
- [ ] headless tests（見 `api-and-open.md` §6）：schema／migration／unlock／star_up／split_payment／chest／normalize／max_level_for_star／Lv3/Lv5 效果觸發。

---

## 11. 文件對齊（§5.11）

- `collection-redesign/design-pack-v2-changes.md` 要跟本 pack 對齊：
  - 刪「塔＝銅級／`bronze`／解鎖即時無確認／5★ 只加數值／塔 accent 固定 `#4c8fd6` 用於階級元素」。
  - 加塔五階表；階級相關 accent／token／chip／確認窗全部 `tier_color(card_tier(cid))`；卡面 icon 光環先保留 `card_kind_color`。
  - 解鎖掣 → 開解鎖確認窗；加 Lv5／Lv3 效果行；詳情改 5-node 星軌（node_xs 618/709/800/891/982）、掣 `Rect2(588,706,424,32)`、hint baseline 752；locked 詳情顯示灰色 1★；規則 modal 680×700 六段；`★ 可升星` 用 `meta.can_star_up`。
- `deck-presets/design-pack.md`：
  - 統一 helper 名 `meta.is_unlocked(cid)`（原 `is_card_unlocked`）；preset 只可包含已解鎖卡。
  - 共用 v3 schema（inventory + presets）；starter 12 = 默認牌組，default decks 全部合規。
  - preset「使用中」= 內容相等；v1 唔改名、唔攔截未儲存改動（Raymond 已決）。
- `README.md`／`game-design` 文件：實作後再同步（Q13）。
