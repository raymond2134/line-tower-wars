# Design Pack — projectile-fx

> 日期：2026-12-24 ｜ 專案：Lane Tower Wars（v0.8.0）｜ 類型：研究＋規格
> 狀態：**設計方案，未實作**。只寫規格，production code 未改。
> 配套：`brief.md`；視覺對照 mockup：`mockups/projectile-sheet.svg`（1× 同 2×）。

## 0. 摘要同推薦

現時九座塔嘅投射物係「有環、有火花、有炮口閃光，但粒彈本身睇唔到」：飛行本體細到 2.4–5.6px（`_draw_shot_effect` L1883–2000），而 impact 環同火花反而最大（r_max 20–40）；`from` 一律係 `cell+(0,-20)`、`to` 一律係 `lane_px+(0,-8)`（`main.gd` L1652–1659），唔跟塔款炮口、亦唔追移動目標，飛行 0.12–0.29s 期間傷害老早喺發射 tick 扣咗（`simulation.gd` L1383–1386），runner／assassin 會跑開 20–60px；flame AoE 每個目標出一個 shot（`simulation.gd` L1579–1587），6 隻怪等於 6 個 muzzle＋24 粒火球；tesla 每跳由塔重畫一條全長 bolt（L1589–1621）；effects 畫喺 `_draw_items` 之後（`battle_view.gd` L70–73），所以 impact 會蓋住怪 HP 條。

**推薦方向 B（M，約半日至一日）**：「三拍制＋每塔語彙＋追蹤命中」——sim 只加純視覺欄位（`cast_id`／`target_id`／`target_r`／`target_flying`／`order`），**唔改傷害時序、唔改 shot 事件數目**（現有 test 斷言照過）；每 frame 將 `to` 追到怪物身體中心；飛行壓到 0.06–0.19s；本體放大到短邊 ≥ 10px、加 1.5px 深色外輪廓；九塔各有形狀＋色相；impact 第一幀即峰值、火花集中前錐、半徑跟怪物大小縮放；flame 一個 cast 一個脈衝、tesla 一條鏈、twin 每目標一粒；HP 條抽到 FX 之上；加 LOD／上限。A 係時間唔夠嘅 fallback；C 會改戰鬥節奏，唔建議而家做。

## 1. 現狀

### 1.1 時間模型（已核實）

- `main.gd` L1340–1354 `_add_shot`：每塔 `dur` 同 `col`；L1652–1659 `_ev_shot`：`from = cell_px(col,row)+(0,-20)`、`to = lane_px(x,y)+(0,-8)`，`seed = _shot_seq` 遞增。
- `battle_view.gd` L1883–2000 `_draw_shot_effect`：`t` 係 0..1 正規化；`tf = travel_frac`（預設 0.56；tesla 0.34、flame 0.62、sniper 0.44、cannon 0.52）；`u = t/tf`、`k = (t-tf)/(1-tf)`。
- `main.gd` L1380–1398 `_update_fx`：每 frame `t += dt/dur`，到 1 移除。`effects`／`particles` 冇上限（floaters 有 cap 48）。
- 傷害權威：`simulation.gd` L1383–1386 `_hit` 喺**發射同一 tick** 即扣血、`hit_until = state.t + 0.10`（純視覺欄位，供受擊閃白）。30Hz 固定步。
- 每 frame 只畫 active lane：`main.gd` L1401–1406 `_fx_for_lane`。

| 塔 | dur | tf | 飛行 s | 飛行本體（現況） | shot 色 | impact r_max | 主要問題 |
|---|---|---|---|---|---|---|---|
| arrow | 0.28 | 0.56 | **0.157** | diamond r3.4（6.8px）＋1.8px 線 | `#ffd166` | 20 | 太細；同 tesla 撞色 |
| twin | 0.28 | 0.56 | 0.157 | 2× core 2.4＋halo 4 | `#f9a8d4` | 16×2（每 event 畫兩次） | 兩粒相距 7.2px 融成一點粉；shot 粉 vs 塔藍 `#7dd3fc` 唔一致 |
| frost | 0.34 | 0.56 | 0.190 | core 4.2＋diamond 2.6 | `#a5f3fc` | 26 | 冰晶細、淡色喺深藍底弱 |
| watcher | 0.36 | 0.56 | 0.202 | core 2.4＋空心 ring 5→9 | `#c4b5fd` | 24 | 本體係空心環，讀唔到「一粒嘢」 |
| tesla | 0.40 | 0.34 | 0.136 | 2 層全長 bolt（jitter 0.32×len） | `#ffe066` | 24 | 3 跳＝3 條由塔出發嘅全長 bolt 疊住；jitter 過大似塗鴉 |
| sniper | 0.28 | 0.44 | 0.123 | head 5px＋1.6px 線（0.077s 已到） | `#ff9f6e` | 30 | 同炮／火撞橙；head 到咗線仲留 |
| flame | 0.46 | 0.62 | **0.285** | 4 火球，r 最大 ≈18（**36px 直徑**） | `#ff7a3d` | 30 | 每目標一個 shot：6 怪＝6 muzzle＋24 火球；火球大過 swarm 本體 |
| venom | 0.50 | 0.56 | **0.280** | core 4.2＋固定 16px 弧 | `#8ee36b` | 26 | 慢；弧唔跟距離（近距離都跳 16px） |
| cannon | 0.50 | 0.52 | 0.260 | core 5.6 深色＋3 煙 | `#f6a04d` | 40 | 直線無拋物；r_max 40 撞到 HP 條高度；慢 |
| `_` fallback | 0.20 | 0.56 | — | ellipse 3.6＋trail 2.6 | `#ffd166` | 20 | **死碼**：得 9 種塔會射（`simulation.gd` L1555–1561：damage>0 且 interval>0），新傷害塔會靜靜用 3.6px 點 |

### 1.2 實際問題（連代碼行號／截圖證據）

- **P1 命中同傷害唔同步（最傷打擊感）**：傷害喺 t=0 結算；視覺抵達喺 `dur×tf`：cannon 0.26s、venom 0.28s、flame 0.285s。runner 2.6 cells/s（187px/s）跑 49–53px（≈0.7 格），assassin 3.0 cells/s 跑 56–61px。目標死咗，擊殺環／粒子喺發射時爆，投射物之後飛去空地。證據：`simulation.gd` L1383–1386、L1579–1643；`main.gd` L1340–1354；`screenshots/_quick/fx_mid.png` 見到環同火花，但飛行本體唔見。
- **P2 炮口唔對位**：`from` 固定 `cell+(0,-20)`；實際炮口（世界 px，相對格中心 c）：cannon `c+(0,-12)+dir*31.5`、sniper `c−39+dir*48`、twin `c−12±7.5+dir*33`、venom `c+(0,-3)+dir*33`、tesla `c−37.5`、watcher `c−33`、frost `c−36`、flame 中心 `c−27`（`battle_view.gd` L806–1105）。側射時粒彈由塔身中間飛出。
- **P3 本體太細、光暈太弱**：見上表；halo α 只 0.26–0.32，喺 tile `#23324a`／`#293a54` 上幾乎睇唔到（`screenshots/_quick/fx_mid_crop.png`）。
- **P4 顏色語彙撞色**：arrow `#ffd166` vs tesla `#ffe066`（幾乎同色）；cannon `#f6a04d`、sniper `#ff9f6e`、flame `#ff7a3d` 三個橙；個個都係白 core＋弱 halo 分色；twin shot `#f9a8d4` 同塔色 `#7dd3fc`（`game_data.gd` L177–250）唔一致。
- **P5 多重事件疊加**：flame AoE 每目標一個 shot（`simulation.gd` L1579–1587）→ 每粒 4 火球＋muzzle＋r30 impact＋9 火花＋5 餘燼；interval 0.6s、dur 0.46s 幾乎長駐。tesla 每跳 `_emit_shot(tower,current)`（L1589–1621），每條都由塔出發；twin 每 event 畫兩粒＋兩個 impact（每目標）。
- **P6 命中點偏低**：`to = lane_px+(0,-8)`；地面怪身體中心＝`p`（`_draw_creep` L1111–1175 受擊閃白 ellipse 畫喺 `bp=p`），飛怪中心＝`p−s*1.25`（bat 低 9.5px、dragon 低 25.75px）；titan（s=32）都係 −8，等於打腳。`game_data.gd` L35–41。
- **P7 FX 蓋 HP 條**：`draw_world` 次序 items → effects → particles → floaters（`battle_view.gd` L70–73）；怪 HP 條喺 `_draw_items` 內畫（L1174 → `_draw_creep_bars` L1267–1290）。cannon ring r40 中心 `p−8` → 頂到 `p−48`，正正係 brute／ram 條位；flame 餘燼頂到 `p−43`。證據：`screenshots/_quick/fx_impact_crop.png`。
- **P8 fallback 死碼**：見表。
- **P9 全部線性、無重量**：所有 `lerp(from,to,u)` 直線；cannon 無拋物、venom 弧固定；impact ring 用 `0.25+0.75k`、火花用 `0.35+0.65*min(1,k*1.5)` 慢慢脹；muzzle flash 畫到 `t < tf*0.6`（cannon 成 0.156s）太長（`battle_view.gd` L1883–2000 內）。
- **P10 受擊閃白易錯過**：`hit_until = t+0.10`（`simulation.gd` L1383–1386）；cannon／venom 飛行 0.26–0.28s，閃白喺粒彈到之前已經完咗。
- **P11 炮口方向唔跟目標**：`_tower_aim_angle`（`battle_view.gd` L728–744）揀**歐氏最近**怪，但 sim 「first」targeting 揀**最前**（`simulation.gd` L1502–1507，`_dist_field_of` 最細）。多怪時炮管指向 A、粒彈飛向 B。

## 2. 參考案例

> 全部來自 WebSearch 摘要；`github.com` 同 `toronto.ubisoft.com` 兩頁 WebFetch 被安全驗證擋住，**未逐頁核實全文**，只借用原則，數值已換算成我哋自己 px／秒。

| 來源 | 借鑒乜 | 唔好抄乜 |
|---|---|---|
| Riot VFX Style Guide（League of Legends）— https://nexus.leagueoflegends.com/wp-content/uploads/2017/10/VFX_Styleguide_final_public_hidpjqwx7lqyx0pjj3ss.pdf | Primary element 高 value、高 opacity、清晰剪影；secondary（trail／halo）低 value、低 opacity；projectile 頭最亮、trail 唔好讀成傷害範圍；AoE 要準確代表命中範圍；timing 唔好純線性（anticipation → impact peak → dissipation） | 唔好抄佢嘅角色、材質、配色、具體法術形狀；唔好做到成個 screen 都係 glow |
| VFX Apprentice — 10 LoL VFX design tips — https://www.vfxapprentice.com/blog/10-league-of-legends-vfx-design-tips | 讀取性先於靚；形狀語言（shape language）區分職業；用對比（value／saturation／hue）分敵我同技能 | 唔好照搬具體配色組合或漸變 curve 數值 |
| 80.lv — Constructing VFX Worthy of LoL — https://80.lv/articles/constructing-vfx-worthy-of-league-of-legends | 先剪影後細節；細 element 要少而準 | 唔好抄商業 texture／brush |
| Ubisoft Toronto — Combat systems that pack a punch（VFX 角度）— https://toronto.ubisoft.com/game-dev-pov-developing-combat-systems-that-pack-a-punch-from-the-pov-of-a-vfx-artist/ | 對比、強度、剪影、timing 四件事；命中要短促而集中 | 唔好為咗 punch 加鏡頭震／全屏閃（我哋係 1600×900 策略遊戲，會遮資訊） |
| Vlambeer「Art of Screenshake」（Jan Willem Nijman）— https://www.youtube.com/watch?v=AJdEqssNZ-U ；報導 https://www.gamedeveloper.com/design/vlambeer-co-founder-shares-advice-on-building-better-action-games | Bigger bullets、muzzle flash、impact feel；「一粒彈要大到你睇得見」 | Hit-pause／screen shake／大幅後座唔啱塔防 30Hz 模擬，亦唔好改戰鬥節奏（留畀 C） |
| LihFolk Vault — Projectile VFX: Muzzle, Travel and Impact — https://github.com/lihfolk-cy/v2-vault/blob/43ba05dbad93e9ff4e4b06633d10260ca59f0602/LihFolk%20Vault%20V2/07%20Lighting%20VFX%20and%20Audio/Projectile%20VFX%20-%20Muzzle%2C%20Travel%20and%20Impact.md | 三拍制；muzzle 約 0.16–0.3s、impact 峰值喺 life 前段、muzzle 能量 ≈ 0.6–0.7× impact（我哋整體節奏快，按比例壓縮到 muzzle ≤ 0.07s） | 唔好照用佢時長（我哋 attack interval 0.6–2.2s，要短好多） |
| Hades readability thesis（Minenko）— https://www.theseus.fi/bitstream/handle/10024/900621/Thesis_Minenko_Egor.pdf?sequence=2 | Projectile 對背景 contrast ≥ 3:1；telegraph；HUD／VFX 遮擋 ≤ 10% | 唔好抄佢嘅量測口號式結論，要自己截圖量 |
| gdad.wiki — VFX Value and Colour — https://gdad.wiki/wiki/game-art/vfx-value-and-colour | Value 先於 hue；亮核心、暗外圍；暖色向前、冷色後退 | — |

原創性：以上只借「原則」。所有形狀（箭矢、鐵球、冰晶、符核、電弧鏈、光束、火焰脈衝、毒球、雙管彈）同 hex 都係針對本作塔美術／陣營色重新定，全部 `_draw` 程序生成，**零 bitmap、零外部素材**。

## 3. 方向比較

| 方向 | 概念 | 優點 | 成本 | 風險 | 原創性 | 契合度 |
|---|---|---|---|---|---|---|
| **A 最小改動** | 唔改 sim／事件：`_draw_shot_effect` 加 per-tower muzzle offset 表、縮短 dur、放大 core＋1.5px outline、換色去撞色、`to` y 改 −14、muzzle flash 縮短、flame 火球縮細減數、HP 條照舊或簡單移後 | 1–2 小時、只掂 2 個檔、零 test 風險 | S | 移動目標仍然錯位（只係少啲）；tesla 仍 3 條全長 bolt；flame 仍 N 個 event；無弧線重量；P7 如果唔改 `_draw_items` 就仲遮 HP 條 | 中（同款換色） | 高 |
| **B 三拍制＋每塔語彙＋追蹤命中（推薦）** | sim `_emit_shot` 加純視覺欄位（`cast_id`／`target_id`／`target_r`／`target_flying`／`order`），**事件數目不變**；`_update_fx` 每 frame 追目標更新 `to`；`SHOT_FX` 表統一 dur／tf／muzzle／色／impact；逐塔重寫飛行本體＋impact；flame 按 `cast_id` 畫一個脈衝、tesla 按 `cast_id` 畫一條鏈、twin 每 event 一粒；HP 條抽去 FX 後；LOD＋上限；fallback 表 | 真正解決 P1–P11；視覺詞彙清楚；唔改戰鬥節奏、唔改 test 斷言；全部程序向量、零素材；模組化（新塔填表） | M（約 0.5–1 日：sim ~30 行、main ~80 行、view ~300 行、test 1 條） | 要小心 `_draw_creep_bars` 搬位後 hidden／spawn_delay 過濾一致；追蹤要處理目標中途死亡／隱形；`cast_id` 分組要喺 `_draw_effects` 內 reset | 高 | 高 |
| **C 完整投射物實體＋延遲命中** | 傷害改喺抵達 tick 結算；投射物係 sim entity、有 flight time、lead target、可被閃避／攔截、hit-pause、粒子池 | 物理上最「真」，可延伸 gameplay（閃避、護盾、彈道） | L（數日） | 改權威模擬／30Hz 對齊／確定性／平衡／大量 test（L1081、L1118、傷害數值都會變）；同現有「即時結算」設計衝突 | 高 | 低（而家） |

## 4. 推薦同理由

**揀 B。** 因為最痛嘅三樣（粒彈睇唔到、打唔中移動目標、命中同閃白唔同步）唔可以靠換色解決：要 B 嘅 `target_id` 追蹤＋縮短 flight；同時 B 可以守住「唔改傷害時序、唔改事件數目」，`tests/test_sim.gd` L951–954／L1081／L1118 全部照過，AI／平衡零影響。A 係 fallback：如果實作時間少過 2 小時，先做 A 嘅 1–5 項（muzzle 表、dur／tf、core＋outline、換色、`to` y），P1／P5／P7 留待 B。

**幾時揀 C**：只有當之後想加「投射物可以打空／被護盾 intercept／有 lead 預判」呢類 gameplay 時，先值得改權威模擬；唔好為咗 VFX 而做。

**可選加分（B 內，低風險）**：改 `_tower_aim_angle`（`battle_view.gd` L728–744）跟返 sim targeting 規則（first→`_dist_field_of` 最細；strongest→hp 最高；cluster→`splash` 半徑內最多），消 P11。純視覺、約 10 行。

## 5. 實作規格

> 所有尺寸係 **world px @ 1600×900**（TILE 72px；1 格 = 72px）。FX 全部喺 `_base_xform` 世界座標畫，唔用 screen 座標、唔補償 `camera_x`；`canvas_items` stretch 會等比縮放全部尺寸（1280×720 = 0.8×，所以本體短邊 ≥ 10px 保證 720p 都 ≥ 8px）。冇 bitmap asset。

### 5.1 資料流、圖層、流程

#### (a) `Simulation._emit_shot`（`simulation.gd` L1724–1729）— 只加純視覺欄位

簽名改做 `_emit_shot(tower, target, cast_id: int = -1, order: int = 0, cast_size: int = 1)`；event **保留**現有 `event/tower_id/lane/tower_type/col/row/x/y`，新增：

| 欄位 | 值 | 用途 |
|---|---|---|
| `cast_id` | 每次塔攻擊 +1（tower 上加 `cast_seq`，或用 state 計數器）；同一攻擊嘅多個 event 共用 | flame 脈衝、tesla 鏈、twin 雙發分組 |
| `order` | flame：目標 index（按候選次序）；tesla：hop index 0..n-1；twin：0/1；其餘 0 | 鏈跳次序／舌頭 stagger／炮管左右 |
| `cast_size` | 同一 `cast_id` 嘅 event 總數 | 分組／封頂 |
| `target_id` | `target.id`（`MonsterState.id` 已存在，`simulation.gd` L20） | 每 frame 追蹤 |
| `target_r` | `GameData.MONSTER_RADIUS[target.type]` | impact 大小縮放、身體中心 |
| `target_flying` | `bool(GameData.MONSTERS[target.type]["flying"])` | 身體中心 lift |

呼叫點改動（事件數目不變）：
- AoE `flame`（L1579–1587）：一個 `cast_id`、`order = i`、`cast_size = targets.size()`，仍然每目標 `_emit_shot` 一次（test L1081「flame emits 2 shots」照過）。
- chain `tesla`（L1589–1621）：一個 `cast_id`、`order = hop_i`、`cast_size = hops`（test L1118「tesla 3 shots」照過）。
- 一般／twin（L1623–1643）：每次攻擊新 `cast_id`；twin `order = 0/1`。
- 傷害／減速／擊殺時序**完全不改**。

#### (b) `main.gd` `_add_shot`（L1340–1354）／`_ev_shot`（L1652–1659）

- `from` 改用 `SHOT_FX[type].muzzle`（下表）計算：`c + muzzle + dir * muzzle_out`（twin 加 `±perp * 7.5`，`perp = dir.orthogonal()`，`side = +1 if seed % 2 == 0 else -1`）；`dir = (to - from_pivot).angle()`，`to` 初始用 `lane_px(x,y)+(0, -body_lift)`，其中 body center：地面 `p+(0,-s*0.10)`、飛 `p+(0,-s*1.25)`。`default` 用 `(0,-20)+dir*12`。
- 存 `cast_id/order/cast_size/target_id/target_r/target_flying`；`to0`（發射時位置）另存，目標死後用嚟淡出。
- `dur`／`col` 由 `SHOT_FX` 讀（刪咗 main 同 view 兩份重複表）；`ttype` 保留。
- **上限**：`_add_shot` 先清走已完嘅 shot；若 shot 類 effects ≥ **64**，移除最舊嗰個 shot（ring／其他 effects 唔動）。

#### (c) `main.gd` `_update_fx`（L1380–1398）— 追蹤

- 有 shot 先起一個 `id → monster` 字典（掃 `sim.state.monsters` 一次／frame，唔好每 shot 掃一次）。
- shot 每 frame：`hitt = dur * tf`（秒）。`t_sec = t * dur`。
  - `t_sec < hitt` 且目標 alive：`to = body_center(monster)`（公式同上，飛怪用 `p + (0, -s*1.25)`，唔跟 bob，避免粒彈跳）。
  - 目標死／唔見（隱形、移除）：`missed = true`，`to` 凍結喺最後位置；投射物喺 0.05s 內縮細淡出，**唔出 impact ring**，只出 8px 小煙。
  - `t_sec ≥ hitt`：`to` 凍結（命中點）。
- `effects` 加 cap：shot 類最多 64；其他唔限。

#### (d) `battle_view.gd` 圖層次序（`draw_world` L70–73）

```
_draw_items(lane_i, st)      # 塔＋怪 body（唔畫 HP 條）
_draw_effects(...)           # muzzle／飛行／impact／脈衝／鏈
_draw_particles(...)
_draw_bars(lane_i)           # 新：塔 HP 條＋怪 HP 條／護盾／護甲／等級（最上）
_draw_floaters(...)
```

- `_draw_items`（L712–725）繼續 y-sort；`_draw_tower`（L747–771）同 `_draw_creep`（L1111–1175）**唔再**畫條；`_draw_creep_bars`（L1267–1290）抽出由 `_draw_bars` 叫；塔條同樣抽 `_draw_tower_bars(tw, c, st)`。
- `_draw_bars(lane_i)` 用同 `_draw_items` 一樣嘅過濾：塔 `tw.lane == lane_i`；怪 `m.alive and m.lane == lane_i and spawn_delay <= 0 and _sim.is_visible_to(m, _viewer_id)`。怪嘅 `bp` 用新 helper `_creep_body(m)`（同 `_draw_creep` 共用公式：`p + (0, -lift + bob) + dir*4*hit_left`）。
- 其餘次序（backdrop → tiles → flow → base/portal → preview/range → items）不變；HUD 由 `main._draw` 喺 `draw_world` 之後畫，天然喺最上。

#### (e) 新增 `SHOT_FX` 表（放 `battle_view.gd` 頂，main 可 `BattleView.SHOT_FX` 讀；或放 `game_data.gd` 做 `SHOT_FX`）

| 塔 | dur (s) | tf | 飛行 s | muzzle（相對 c） | muzzle_out | 主色 | 核心色 |
|---|---|---|---|---|---|---|---|
| arrow | 0.24 | 0.50 | **0.120** | (0,-22) | 12 | `#ffd43b` | `#fff7d6` |
| twin | 0.22 | 0.55 | **0.121** | (0,-12)，side ±7.5 | 31 | `#60a5fa` | `#e0f2fe` |
| frost | 0.26 | 0.50 | **0.130** | (0,-30) | 6 | `#22d3ee` | `#e0f2fe` |
| watcher | 0.30 | 0.48 | **0.144** | (0,-33) | 10 | `#a78bfa` | `#f5f3ff` |
| tesla | 0.34 | 0.30 | 鏈 0–0.102（每跳 +0.035） | (0,-37) | 8 | `#fff36b` | `#fffbe6` |
| sniper | 0.28 | 0.22 | **0.062**（front 0.04） | (0,-39) | 48 | `#ff4f7b` | `#fff5f5` |
| cannon | 0.42 | 0.45 | **0.189** | (0,-12) | 32 | `#ffa94d`（殼 `#2b3347`） | `#ffe0a3` |
| venom | 0.40 | 0.45 | **0.180** | (0,-3) | 33 | `#4ade80` | `#dcfce7` |
| flame | 0.34 | 0.40 | 脈衝 0–0.136 | (0,-24) | 12 | `#ff7a2f` | `#ffd166` |
| default | 0.22 | 0.50 | 0.110 | (0,-20) | 12 | 事件 `col` | `#ffffff` |

> arrow 炮口 `-22` 係按 sprite 推估（sprite 頂 ≈ `c−52`：`tower_arrow_lv1.png` anchor (107.9,190.3)、scale 0.25、`b+(0,1)`，`battle_view.gd` L806–830），**未逐像素核實**，實作時用 debug 十字對一次；其餘八個係由塔 art code 直接讀出。

### 5.2 視覺規格（逐塔）

共通：外輪廓 `#0b0f1a` α 0.85、1.5px（光束／電弧／火舌除外）；本體短邊 ≥ 10px；trail／halo 用主色 α ≤ 0.4、唔可以亮過本體；**頭最亮、尾較暗**（Riot 原則）。Impact 中心核心 `#ffffff`（內）＋`#fff6e0`（外），第一幀最大。

| 塔 | 飛行本體形狀／尺寸 | 拖尾／附加 | 飛行曲線 | impact（時長，r_max） | impact 元素 | muzzle flash（時長） |
|---|---|---|---|---|---|---|
| **arrow** | 箭矢：箭頭三角 12×7＋桿 2.5×12；head outline 1.5px；桿中線 core `#fff7d6` 1.8px；尾羽 `#ff922b` 4×5 | 直帶 2px×22px α0.35（`#ffd43b`）沿 −dir，尾端 fade | 直線追蹤 | 0.12s，r_max **16** | 環＋5 火花（前錐 ±55°，12–22px，闊 2.2px）＋2 尾羽碎 | 3 射線 8–12px（0.05s） |
| **twin** | 短桿彈：12×6 菱形，outline 1.5；core 2.2px `#e0f2fe` | 直帶 2.2px×20px α0.4＋2 小點 | 直線追蹤 | 0.10s，r_max **15** | 環＋4 火花前錐 ±55°（10–18px） | 1 線 8px＋小環 d6（0.04s） |
| **frost** | 冰晶：16×6 長六角（沿 dir），outline 1.2px `#0b1a2e`；中線 core `#e0f2fe` 2px；附色 `#67e8f9` | 2 粒碎晶 2.4px 沿路 fade | 直線追蹤，方向跟 dir | 0.13s，r_max **22** | 環＋6 冰晶 diamond 3.5–5px（集中前錐）＋2px 雪花十字 | 3 碎晶 diamond 3px 向前 10px（0.05s） |
| **watcher** | 符核：orb d10 `#a78bfa` outline 1.5＋外環 d16 線 1.6px `#c4b5fd`；core d4.5 `#f5f3ff` | tether 1.5px α0.25 由 muzzle 到 orb；垂直正弦 ±4px | 直線追蹤＋wobble | 0.16s，r_max **20** | 環＋8 輻射短線 6–10px＋1 小環 | 小環 r7→10＋中心 d5（0.05s） |
| **tesla** | 電弧鏈：每段 outer 4.5px `#fff36b` α0.9＋inner 1.8px `#fffbe6`；seg 長 ≈18px（`max(4, len/18)`）；jitter ≤ **0.15×段長**；每段 1 短分支 8–14px；flicker 用 hash 每 2 frame ±15% | 目標身上殘留 2 小弧 0.08s | 塔→t1→t2→t3，逐跳 +0.035s；**一條鏈** | 每目標 0.20s，r_max **20** | 環＋5 小鋸齒弧 8–14px＋核心 | 2 小弧 10px＋光球 d6（0.05s） |
| **sniper** | 光束：core 2.5px `#fff5f5`＋mid 4px `#ffb3c1` α0.8＋glow 7px `#ff4f7b` α0.45；前端亮點 d10（glow d16） | 無 trail（光束本體）；beam 到 target 後 0.08s 淡出 | 直線，front 0.04s 到 | 0.218s，r_max **28** | 十字星芒 4 線（軸向 36px／橫向 20px）＋6 火花前錐 ±35°（16–28px）＋環 | 2 反衝線 14–18px＋核心 d10（0.06s） |
| **cannon** | 鐵球 d13：殼 `#2b3347`、outline 1.5、暖 rim `#ffb347` 2px、高光 `#ffe0a3` r2.2 | 煙 2–3 粒 d8→4 `#8b8fa3` α0.25（沿路）；地面影 ellipse 10×4 α0.22 喺 `(x, to.y)` | **拋物線**（見 5.4） | 0.231s，r_max **36** | 環＋內環 `#fff4d6`＋core d16＋8 放射火花＋4 碎塊 `#4b5162`＋地面濺射圈 r86 α0.20（表達 splash 1.2 格） | 錐形 14px＋1 煙粒 d8（0.07s） |
| **venom** | 毒球 d12：`#4ade80`、outline 1.5（`#0b0f1a`）、高光 `#dcfce7` r2.2、附色 `#86efac` | 2 液滴 d3 下墜＋細帶 1.5px×18px α0.3；地面影同 cannon | **拋物線**（弧高過 cannon，見 5.4） | 0.22s，r_max **22** | 環＋地面 splat ellipse 20×9 α0.32＋6 液滴（拋物下墮）＋core d10 | 2 液滴 6px＋小閃 d8（0.06s） |
| **flame** | **錐形脈衝**（非單粒彈）：塔碗 `m` 擴散環 r 20→**158**（= range 2.2 格，2.4px `#ff7a2f` α0.55）；每個目標一條火舌：長 = `m` 到目標距離、闊 10→4px `#ff7a2f`＋core 3px `#ffd166`＋芯 1.6px `#fff3c4`，front 0.136s 到 | 無；目標小爆之後 3 粒餘燼上升 8px | 直線到各目標，stagger 0.015s/目標 | 每目標 0.16s，r_max **14** | 環 r14＋核心＋3 餘燼；**唔好**再畫大火球（舊 r18） | 小錐 10px（0.05s） |
| **default** | 白核 d10＋事件 `col` 環 d16＋1.5px outline | 直帶 2px×20px | 直線追蹤 | 0.14s，r_max 18 | 環＋4 火花 | 3 線 8px（0.05s） |

Impact 火花細節：方向性塔（arrow／twin／frost／watcher／sniper）≥ 80% 火花落喺 `dir ± 60°` 錐內，其餘 radial；長度 `r_eff*(0.75+0.55*hb)`；外線主色 lightened(0.35)、闊 2.4px；內線白 1.2px。

### 5.3 狀態／時間曲線／LOD

**時間軸（每粒 shot）**
1. **Muzzle**：`t_sec < 0.07`（每塔表）；畫喺 `from` 沿 `dir`；亮度／尺寸 ≤ impact × 0.6。
2. **Travel**：`0 ≤ t_sec < hitt`；u 曲線：拋物類 `u` 線性（弧由 y offset 提供）；其他 `u = t_sec/hitt`；trail alpha `(1-u)*0.35+0.15`？→ 用 `(1-u)*0.35`（到達時 0）。
3. **Impact**：`k = (t_sec - hitt)/(dur - hitt)`：
   - `fade = (1-k)^1.6`
   - 環半徑 `r_eff*(0.35 + 0.65*(1-(1-k)^2))`，線闊 `max(1.2, 2.4*fade + 0.6)`
   - 核心半徑 `clamp(r_eff*0.36, 6.0, 13.0) * (1-k)^0.8` → 直徑 12–26px，**k=0 最大**
   - 火花進度 `p = 1-(1-min(1,k/0.35))^2`；`fade < 0.15` 唔畫火花
4. **Missed**（目標中途死）：`missed` 點亮後 0.05s 內本體縮到 0、alpha → 0，無環；小煙 d8 一粒。

**覆蓋例子**：`k=0`（抵達後第一幀）→ 環係最細但最實、核心最白最大；`k=0.35` 火花到最遠；`k=1` 全清。

**狀態表**

| 狀態 | 觸發 | 視覺 |
|---|---|---|
| normal | 飛行中、目標 alive | 5.2 表 |
| homing | 每 frame 目標移動 | `to` 跟住 body center；拋物類每 frame 重算弧高（用當前 dist） |
| impact | `t_sec ≥ hitt` | 5.3 曲線；方向性火花 |
| missed | 目標中途死／隱形 | 淡出＋小煙，無環 |
| empty | 冇 shot | 唔畫 |
| fallback | `SHOT_FX` 冇該 `tower_type` | default 行；**每個 `TOWERS` 入面 `damage>0 && interval>0` 嘅塔都要有 entry**（加 test 檢查） |
| LOD 1 | active lane shot 數 **> 32** | 唔畫 muzzle、煙、tether、地面影、splash 圈；火花數 → min(4, n)；trail 只留 1 條線；**本體／核心／環尺寸不變** |
| LOD 2 | active lane shot 數 **> 56** | 只畫本體＋核心＋環（無火花／碎塊）；flame 火舌只畫最近 4 個目標；tesla 分支唔畫 |
| cap | shot effects ≥ 64 | 移除最舊 shot；LOD 切換唔可以令本體尺寸跳（body/core 只由 `SHOT_FX` 決定） |

**Flame 分組**：`_draw_effects` 每 frame 開 `seen_casts = {}`；iterate effects，遇 `tower_type=="flame"` 且 `cast_id >= 0`：第一次見先畫成個 cast（脈衝環＋所有舌頭＋各目標 impact）；之後同 `cast_id` 嘅 event 跳過。目標清單由同 `cast_id` 嘅 events 收集（`order` 排序）。`cast_id < 0` 舊事件當單目標畫。

**Tesla 分組**：同 `cast_id` 收集 hops 按 `order` 排；節點 `[muzzle, t1, t2, …]`（t_i = hop i 嘅 body center）；`t_sec ≥ i*0.035` 先畫第 i 段；最後一段畫完後 flicker 到 `dur`；每目標 impact 由 `t_sec ≥ (i+1)*0.035` 開始，用剩餘時間做 k。

**Twin**：每 event 只畫一粒；`side = +1 if seed % 2 == 0 else -1`；`from = c + (0,-12) + dir*31 + dir.orthogonal()*7.5*side`；impact 一次。

### 5.4 數值／公式

- **拋物線**：`u = t_sec/hitt`；`pos = from.lerp(to, u) + Vector2(0, -amp*4.0*u*(1.0-u))`；`amp = clampf(dist*0.12, 10.0, 34.0)`（cannon）、`clampf(dist*0.16, 12.0, 44.0)`（venom）；`dist = from.distance_to(to)`（每 frame 當前值）。
- **venom 液滴**：`u_i = clampf(u - 0.10*(i+1), 0, 1)`；`pos_i = arc_pos(u_i) + Vector2(0, 46*(u-u_i))`；r 3 → 2。
- **impact 大小縮放**：`size_scale = lerpf(0.65, 1.0, clampf((target_r - 9.0)/23.0, 0.0, 1.0))`；`r_eff = r_max * size_scale`（swarm s=9 → 0.65×；grunt 16.5 → 0.76×；titan 32 → 1.0×）。
- **身體中心**：地面 `lane_px(m.x,m.y) + Vector2(0, -s*0.10)`；飛 `lane_px(m.x,m.y) + Vector2(0, -s*1.25)`（同 `_draw_creep` 受擊 ellipse 一致，唔加 bob）。
- **y 邊界**：任何 FX（muzzle／impact／核心）頂部 `y = max(y, LANE_Y + 4)`（= 48）；底部唔使 clamp（HUD 後畫會蓋住）。
- **dip／cap**：`MAX_SHOT_EFFECTS = 64`；LOD1 `> 32`、LOD2 `> 56`（active lane 計，喺 `_draw_effects` 內數）。
- **Draw 預算**（每 shot，active lane）：
  - 飛行段：本體 ≤ 6 ops、trail ≤ 3、halo ≤ 1 → **≤ 10**；
  - muzzle ≤ 4 ops（≤ 0.07s）；
  - impact ≤ 14 ops（cannon ≤ 20、flame cast ≤ 20 + 6×目標數、tesla 每跳 ≤ 6）；
  - 粒子 ellipse 用 10–12 segments（`_fill_ellipse(..., n=10)`）；impact ring 用 20 segments（`_ring` 而家 28）；`_draw_bolt` 段數 `max(4, int(len/18.0))`。
  - 目標：滿場 24 個同時 live shot ≤ ~380 draw ops／frame（之前每 shot 35–48 ops、flame 6 怪 = 6×48）。
- **現有 `_fill_ellipse` 預設 18 segments、`_ring` 28 segments**（`battle_view.gd` L226–280）——細粒子改 10 會明顯省。

### 5.5 Asset manifest

| 檔名 | 尺寸 | 格數／方向 | FPS | 備註 |
|---|---|---|---|---|
| — | — | — | — | **無新 asset**；全部 `_draw` 程序向量（圓、線、多邊形、arc）。字體不變。 |

## 6. 驗收 checklist

截圖方法：真 case 用 `tools/capture_screenshots.gd`（showcase `_step_until(main, 14.5)`）；mid-flight 凍結格用**臨時** scratch capture script（唔提交）設 `Engine.time_scale = 0.05`（或 `_step_until` 後停 frame）連拍，再 crop 2×（現有 `screenshots/_quick/*_crop.png` 就係咁嚟；**該工具唔在 repo**，驗收前要補返工具或手動）。

**A. 可讀性**
- [ ] 2× crop 量度飛行本體：arrow 箭頭 12×7、twin 12×6、frost 16×6、cannon d13、venom d12、watcher orb d10＋環 d16、sniper core ≥ 2.5px、tesla bolt ≥ 4.5px、flame 火舌根部 ≥ 10px（±1px）。
- [ ] 剪影測試：mid-flight 截圖 crop 每個投射物、填黑只看剪影，9 種中 ≥ 7 種可辨（至少 arrow／cannon／frost／tesla／sniper／venom／flame 形狀互異）。
- [ ] 對比：本體色對 tile `#23324a`／`#293a54` relative luminance ratio ≥ 3:1（arrow `#ffd43b`、frost `#22d3ee`、venom `#4ade80`、watcher `#a78bfa`、twin `#60a5fa`、tesla `#fff36b` 全部過；cannon 靠橙 rim＋煙）。

**B. 時序／對位**
- [ ] 飛行時間 = `SHOT_FX.dur × tf`：arrow 0.120／twin 0.121／frost 0.130／watcher 0.144／sniper 0.062（front 0.04）／cannon 0.189／venom 0.180／flame 0.136／tesla t1 0.035；全部 ≤ 0.19s。code review + 由 `_update_fx` log 驗。
- [ ] 追蹤：對 runner（2.6 cells/s，187px/s）橫向跑，impact 中心同怪物 body center 誤差 ≤ 2px（log `to` vs `body_center` 或 2× crop 量）。
- [ ] 目標中途死：投射物 0.05s 內消失、無 impact ring、無火花；`missed` 路徑有覆蓋。
- [ ] 受擊閃白同 impact 首幀時間差：非拋物 ≤ 0.14s、cannon／venom ≤ 0.19s（如做 §7 Q2 延長 `hit_until`，則全部 ≤ 0.05s）。

**C. 打擊感**
- [ ] impact 第一幀（k=0）核心直徑 = `clamp(r_eff*0.72, 12, 26)` px（swarm 12、grunt ≥ 12、titan 26），亮度峰值喺第一幀唔係慢慢 grow。
- [ ] 火花 k ≤ 0.35 到最遠；impact 總長 0.10–0.24s；`fade<0.15` 之後唔畫火花。
- [ ] 方向性塔 ≥ 80% 火花喺 `dir±60°` 錐內；cannon／venom／tesla／flame radial。
- [ ] 縮放：同一塔打 swarm vs titan，`r_eff` 比 ≥ 1.5（0.65 vs 1.0）。
- [ ] muzzle：t < 0.07 時閃光中心同 5.1 muzzle 點距離 ≤ 6px；水平／垂直方向各截一張；muzzle 亮度 ≤ impact 核心。

**D. 分辨度**
- [ ] 色表：arrow `#ffd43b`、cannon `#ffa94d`＋`#2b3347`、frost `#22d3ee`、watcher `#a78bfa`、tesla `#fff36b`、sniper `#ff4f7b`、flame `#ff7a2f`、venom `#4ade80`、twin `#60a5fa`；暖色系（箭／炮／火／電／狙）靠形狀分：箭矢／鐵球／錐形脈衝／鋸齒鏈／光束，模糊 r=2px 後仍分到炮（深色球）vs 箭 vs 火。
- [ ] twin 投射物色同塔色同系（`#60a5fa` vs 塔 `#7dd3fc`，唔再係粉 `#f9a8d4`）；sniper 冇用玩家陣營紅 `#ff5d68`。
- [ ] flame 一次 attack（同 `cast_id`）只畫 **1** 個脈衝圈＋N 條舌頭（唔係 N 個 muzzle／N 組火球）；tesla 一天攻擊只畫 **1** 條 塔→t1→t2→t3 鏈（唔係 3 條由塔出發）；twin 每目標 **1** 粒。
- [ ] fallback：臨時加一個 dummy 攻擊塔（或讀表）→ 用 default（白核 d10、環 d16、dur 0.22），唔係 3.6px 點；加 test 掃 `GameData.TOWERS`：`damage>0 && interval>0` ⇒ `SHOT_FX.has(type)`。
- [ ] P11：多怪時炮管指向同粒彈 `dir` 夾角 ≤ 15°（如有做 §4 可選修正）。

**E. 遮擋**
- [ ] 任何 impact／flame 脈衝期間：怪物 HP 條（4px 高）、護盾條、護甲鑽石、等級菱形、塔 HP 條 100% 完整。做法：對 bars bbox（外擴 2px）逐像素比對「冇 FX vs 有 FX」截圖，像素不變。
- [ ] FX 冇任何像素喺世界座標 `y < 48`（頂欄 44px + 4 margin）；底部被底欄覆蓋。
- [ ] cannon 濺射圈 r86 線闊 1.4px α ≤ 0.20；flame 脈衝圈闊 ≤ 2.4px α ≤ 0.55——唔會遮住怪物。

**F. 效能／穩定**
- [ ] 壓力場景（showcase 14.5s，或 12 塔＋24 怪）：active lane shots 峰值 ≤ 48、`effects` ≤ 64；LOD1/LOD2 有觸發（log 一次計數）。
- [ ] 平均每 shot draw ops ≤ 22；shot／impact 總數 ≤ 380 ops／frame；frame time 唔高過基線 +10%（Godot profiler／print 平均 300 幀）。
- [ ] LOD 切換前後本體／核心／環尺寸一樣（只少 secondary）。
- [ ] `tests/test_sim.gd` 全過：特別 L951–954（shot payload）、L1081（flame 2 shots）、L1118（tesla 3 shots）；其他 test suite（ai、ui）無新 fail。

**G. 唔退步**
- [ ] 擊殺環、漏怪、傳送門、build preview、hover 射程圈、選中塔 panel、漂浮字、拖曳、AI 行為不變。
- [ ] 非 active lane 嘅 shots 唔顯示（`_fx_for_lane`）。

## 7. 未解問題／風險

- **Q1 arrow 炮口位置**：`(0,-22)+dir*12` 係推估；sprite 錨點／透明留白未逐像素核。若唔對，只改 `SHOT_FX.arrow.muzzle`／`muzzle_out`，唔影響其他。
- **Q2 受擊閃白同 impact 未真正同步**：`hit_until` 喺發射 tick 設 0.10s（`simulation.gd` L1383–1386）；cannon／venom 0.18–0.19s 後先到，閃白已經完。全部同步要 C，或者做小步：`_hit` 改 `hit_until = state.t + 0.10 + HIT_DELAY[type]`（純視覺欄位；`HIT_DELAY` 表放 `game_data.gd`，跟 `SHOT_FX`）。**要 Raymond 決定**——會令怪「遲半拍」閃白；建議做，因為同步感覺最強。
- **Q3 P11 aim**：改 `_tower_aim_angle` 會改所有塔炮管指向（包括塔 idle 時）；低風險但屬額外改動，可獨立 commit。
- **Q4 HP 條搬位**：`_draw_creep_bars` 現時喺 `_draw_creep` 尾；搬去 `_draw_bars` 要鏡像 `_draw_items` 過濾（alive／lane／visible／spawn_delay）；`_draw_creep` 只喺 L725 叫過、`_draw_tower` 只喺 L723，已查。要小心 `bp` 公式唔好漏 `bob`／`hit_left`。
- **Q5 test 依賴**：現有 test 只斷言 shot 事件數目同性質欄位；新增欄位係 additive，唔應爆。但 `_emit_shot` 改簽名要逐个 call site（箭、炮、冰、哨、電、毒、狙、焰、雙＋隱形 target 相關 path）核對 default 值。
- **Q6 截圖工具缺口**：`screenshots/_quick/*` 唔由 repo 內 `tools/` 產生；驗收要臨時 script（唔提交）或擴充 `tools/capture_screenshots.gd`（由實作 agent 決定；本文件唔建議提交 debug code）。
- **Q7 30Hz 模擬 vs 60fps 視覺**：`hit_until` 同投射物抵達用 frame time，target 位置每 frame 由 sim 讀（sim 30Hz），移動會有一格頓；追蹤已掩蓋大部分，但 2× crop 可能見到。可接受；唔好為此插值。
- **Q8 未來新塔**：冇 entry 會落 default；加 test 強制（見 §6D）就夠，唔使 runtime error。
- **Q9 flame 脈衝圈**：r158 係真 range，但穿牆（sim 都穿）；視覺上圈過牆可能俾玩家「穿透」印象——同現有 sim 一致，唔改。

## 8. 建議下一步

1. 由實作 agent 分兩個 commit：**(1) sim＋main＋`SHOT_FX` 表＋追蹤＋muzzle＋dur**（先令「打中、快、對位」）；**(2) view 逐塔重寫＋flame／tesla 分組＋HP 條搬位＋LOD**。
2. 做 Q2（`hit_until` 延遲）同 Q4（bars pass），各加 test／截圖檢查。
3. 跑 `tests/test_sim.gd`、`tests/test_ai.gd`；用 showcase 截 before／after 對比（mid-flight 2× crop、impact 2× crop、HP 條像素比對）。
4. 本地 review 後先按 Raymond 意願 release（0.0X／0.X0）。
