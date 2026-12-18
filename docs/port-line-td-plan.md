# 將 line-td 成套玩法移植入 line-tower-wars — 規劃

> 參考實作：`raymond2134/line-td` v0.1.3（TypeScript + Vite + Canvas 2D）
> 目標：`line-tower-wars` v0.2.0（Godot 4.8 / GDScript）
> 狀態：規劃中，未開始實作

---

## 1. 目標定義

把 line-td 的**完整玩法**搬入 Godot 版 line-tower-wars：

- 4 人環形對戰（玩家紅 + AI 藍/綠/橙），攻擊鏈 紅→藍→綠→橙→紅
- 每座位一條可見賽道，任何時間只顯示一個座位（可切換觀戰）
- 26×14 賽道、入口 (0,7)、出口 (25,7)
- 12 種塔卡 + 12 種怪獸卡，賽前選 6+6 牌組
- 場內塔升級 Lv1–Lv4（3★ 卡先可 Lv4）、場內怪獸升級 Lv1–Lv4
- 卡牌星級 / 複製數 / 寶箱 / 收藏 / 星升，存檔持久化
- 所有塔與怪獸特性（連鎖、毒、增幅、破甲、金庫、雙發、隱形、護盾、治療、自爆、狂暴、巨像、領主、分裂、攻城）
- 淘汰、目標轉移、勝負結算（無時間限制）
- 3 種 AI 難度（normal / hard / easy）與 deterministic 牌組
- 完整 UI 流程：主選單 → 牌組選擇 → 對戰 → 結算（+1 寶箱）→ 收藏 → 下一局

line-tower-wars 保留：Godot 專案外殼、設定（音量）、Sfx 架構、既有 Blender 素材（箭塔、grunt）、截圖工具、README/文件風格。

---

## 2. 差距分析

| 項目 | line-tower-wars v0.2 | line-td v0.1.3 |
|---|---|---|
| 對戰人數 | 1 人 vs 1 AI，2 條固定賽道 | 4 人環形，紅/藍/綠/橙 |
| 地圖 | 26×6，入口 (25,2)，出口 (0,2) | 26×14，入口 (0,7)，出口 (25,7) |
| 塔 | 4 種（arrow/cannon/frost/watcher），最高 Lv2 | 12 種，最高 Lv3（3★ 可 Lv4） |
| 怪獸 | 5 種（grunt/runner/brute/shade/ram） | 12 種，可場內升級 Lv1–4 |
| 卡牌/牌組 | 無 | 6 塔卡 + 6 怪獸卡，賽前選擇 |
| 收藏/星級/寶箱 | 無 | 1–3★、複製數、寶箱、收藏畫面 |
| 收入 | 12/20s | 12/20s + 金庫加成 |
| 淘汰 | 無（720s 限時 + 平手判定） | HP≤0 淘汰、目標順延、最後生還者勝 |
| 視角 | 兩條賽道同畫面 | 同時只顯示 1 座位，可切換、有 minimap |
| AI | 1 個 bot | easy/normal/hard（固定座位 normal/hard/easy） |
| 畫面 | 1280×720，自繪 UI | 1600×900，lane 1248×672 + 頂欄 56px + 底欄 172px |
| 測試 | test_sim 317 + test_ui 95 checks | Vitest 98 tests + headless sim |

**結論**：核心模擬（2 賽道、塔 Lv2、無卡牌）與 line-td 差異太大，建議**以 line-td 的模型重寫 Simulation**，而唔係喺舊模擬上打補丁；舊檔保留為 v0.2 tag/備份。

---

## 3. 核心資料與規則（全部照 line-td）

### 3.1 經濟
- START_GOLD 150、BASE_INCOME 12、INCOME_TICK 20s、START_HP 60
- SELL_REFUND 0.5（只可賣 Lv1）、SAFE_WAVE_INTERVAL 45s
- 收入 tick：`gold += income + vaultIncomeBonus`（金庫每座 +5，每級 +2）
- 召喚：`gold -= cost; income += incomeGain`
- 擊殺：`gold += max(1, round(bounty * bountyScale))`
- 漏怪：`hp -= leakDamage`
- 保底波：每 45 秒，每條存活賽道 `2 + floor(t/180)` 隻 grunt（bounty ×0.5、無收入、用上游玩家屬性）

### 3.2 環形與淘汰
- 玩家 0 紅（人類）、1 藍（normal AI）、2 綠（hard AI）、3 橙（easy AI）
- 攻擊鏈：每位玩家嘅怪獸進入「下一個存活玩家」賽道（順時針，排除自己）
- 淘汰：HP≤0 → alive=false、該賽道怪獸清空並發 `eliminated`
- 目標轉發：目標被淘汰時自動跳去再下一個存活玩家
- 結束：存活 ≤1；全滅時 max HP → max income → 平手（draw）
- **不設 720 秒限時**（跟 line-td，只以淘汰分勝負）

### 3.3 塔（12 種）
arrow、cannon、frost、watcher、tesla、venom、sniper、flame、amplifier、armorBreaker、vault、twin。
完整 cost/hp/dmg/interval/range/升級費/特性數值照 line-td `config/towers.ts`，包括：
- 升級費用倍率 ×1.8 / ×2.6 / ×3.4（round）
- Lv2/3/4 數值倍率 dmg ×1.6/2.3/3.0、hp ×1.5/2.0/2.5、range +0.3/+0.6/+0.9
- 目標選擇：first（最接近出口）、cluster（cannon）、strongest（sniper）、all（flame）
- 連鎖（tesla，2 跳、每跳 ×0.6、跳距 2.2）、毒（venom，5 dps 3s、隨塔傷倍率、無視護甲但先扣盾）、緩速（frost 40% 1.6s）、反隱（watcher 3.0）、濺射（cannon 1.2）、增幅（amplifier −20% 間隔/+5% 每級、上限 −60%、不疊加）、破甲（armorBreaker −4/+1 每級、取最大）、金庫（vault +5/+2 每級、不攻擊）、雙發（twin 2 目標）
- 傷害公式：`armor = max(0, base + levelArmor - shred)`，`dmg = max(1, damage - armor)`
- Lv>1 不可賣；Lv1 賣出 refund floor(cost × 0.5)

### 3.4 怪獸（12 種）
grunt、runner、brute、shade、ram、shield、healer、bomber、berserker、colossus、warlord、splitter。
完整 cost/incomeGain/hp/armor/speed/bounty/leakDamage 與特性照 line-td：
- 場內升級費用 ×1.5 / ×2.2 / ×3.0；Lv2 hp ×1.35 armor+1 speed ×1.05；Lv3 ×1.75/+2/×1.10；Lv4 ×2.2/+3/×1.15
- 新生成怪獸用升級後數值；舊怪獸不變
- 星級倍率：1★ ×1.0、2★ ×1.15（10 dupes）、3★ ×1.30（20 dupes）；套用於塔傷/塔血、怪獸血/護盾
- 特性：隱形（shade，watcher 反隱）、攻城（ram 1.5 格每 1s 打塔 15）、護盾（shield 40，5s 未受擊回滿）、治療（healer 每 2s 15HP、半徑 2、不補自己）、自爆（bomber 死亡 1.5 格 40 傷、漏怪不爆）、狂暴（berserker HP≤50% 速度 +50%）、巨像（colossus 免緩速）、領主（warlord 半徑 2.5 速度 +15%、不疊加、自己不吃）、分裂（splitter 死亡 2 隻 grunt Lv1/1★/bounty×0.5）

### 3.5 卡牌與收藏
- 卡池 24 張，初始全部 1★、copies 0
- 牌組固定 6+6；預設塔 `[arrow,cannon,frost,watcher,tesla,venom]`、怪獸 `[grunt,runner,brute,shade,ram,shield]`
- AI 每局用 seed 抽 6+6，固定 1★；玩家用收藏星級
- 每局完結 +1 寶箱；開 1 箱抽 3 張未滿 3★ 卡各 +1 copy（全滿則全卡池抽）
- 收藏畫面手動升星（2★ 需 10 copies、3★ 需 20 copies）；3★ 解鎖場內 Lv4

### 3.6 AI
- 純函數 `decide(state, seat, difficulty) -> Action[]`
- 個性 aggression 0.8–1.2（每座位 personal seed）；座位偏移 `seed % 4`
- easy：scatter 陣、只攻塔、只買最便宜怪、無升級
- normal：S_FOLD 陣、收入前 4 秒爆發、牌組輪替、有盈餘可升級、見隱形會出 watcher
- hard：S_FOLD + 集中火力、前 3 秒爆發、更多塔、可升級、目標選最低 HP 對手（同分退回下家）
- AI 牌組由 seed deterministic 抽牌

---

## 4. 目標架構（Godot）

```
scripts/
  game_data.gd       # 常數、12 塔/12 怪獸/卡牌/升級表、stats helper（保留檔名，內容全面擴充）
  simulation.gd      # 重寫：4 座位 MatchState、26×14 賽道、grid/pathfield/placement、
                     #   action 執行、economy/summon/combat/movement/wave/elimination、events
  ai.gd              # 新增：templates + decide()（easy/normal/hard）
  meta.gd            # 新增：CardInventory、牌組、寶箱、升星、tutorial/mute 存檔（路徑可注入，方便測試）
  main.gd            # 重寫 UI 流程：主選單/牌組選擇/對戰 HUD/暫停/結算/收藏/教學/說明
  battle_view.gd     # 改寫：26×14、48px tile、單賽道切換、24 種單位/塔、投射物/特效、小地圖、路徑熱圖
  sfx.gd             # 保留並擴充新事件音效
assets/
  sprites/           # 新塔/怪獸圖（優先由 line-td SVG 匯入；arrow/grunt 沿用現有 Blender 素材）
tests/
  test_sim.gd        # 重寫核心規則測試（移植 line-td 測試案例）
  test_ai.gd         # 新增
  test_meta.gd       # 新增（存讀檔、寶箱、升星）
  test_ui.gd         # 更新 UI 流程測試
tools/
  balance_sim.gd     # 新增：headless 多局模擬（移植 tools/sim.ts）
  capture_screenshots.gd/sh  # 更新（UI 完成後才用）
```

### 4.1 Simulation 設計
- `MatchState`：t、tick、next_income_at、next_safe_wave_at、players[4]、lanes[4]（blocked/dist/dirty）、towers[]、monsters[]、status/winner、seq
- 固定時間步（30Hz）保持 deterministic；`step(dt)` 內部照 line-td 順序：
  `t += dt → updateIncome → updateSafeWave → updateMovement → updateCombat → updateElimination → drain events`
- 公開 API（取代舊 2 賽道 API）：
  - `new_match(seed, options)`（player deck + star overrides）
  - `apply_action(seat, action)`（build / upgrade / sell / summon / upgrade_monster）
  - `preview_build(seat, col, row, type)`、`get_tower_at(...)`、`trace_path(seat)`、`lane_dist(seat, col, row)`
  - 錯誤碼：outOfBounds / noBuildZone / occupied / notOwner / wouldBlock / gold / noTarget / notFound / maxLevel / sellLocked / notInDeck
  - `drain_events()`（income、kill、leak、shot、towerDestroyed、eliminated、gameOver、wave…）
- 每個座位 lane 獨立 blocked/dist；建塔/賣塔/摧毀後 `set_block` + `recompute_lane`；`can_place` 用暫存 distance field 檢查 `wouldBlock`
- 路線：4 鄰 BFS 距離場（由出口 (25,7) 反向），怪物每步選距離最低鄰格；卡喺塔格時強制向右
- 怪物統一存一個 list（帶 lane index），所有範圍效果按 lane 過濾

### 4.2 Meta 存檔
- 檔案：`user://profile.json`（或 ConfigFile；單一 profile 物件）
- 內容：`cards: {id:{stars,copies}}`、`chests`、`deck: {tower_cards[6], monster_cards[6]}`、`tutorial_seen`、`muted`（音量設定沿用現有 `user://settings.cfg`）
- 資料驗證（normalize）：未知 id 忽略、stars 夾 1–3、copies≥0、牌組長度/重複/合法性檢查，失敗 fallback 預設
- Meta 類別接受路徑參數；測試用臨時檔，不污染真實存檔
- 開箱用可注入 RNG（測試固定序列）

### 4.3 畫面/UI 佈局
- 視窗改為 **1600×900**（跟 line-td 比例；如想保留 1280×720，要縮 tile 到 32px，畫面會細好多）
- 佈局：頂欄 56px（4 陣營頭像可切換視角、gold/income/HP、下次收入倒數最後 3 秒紅色脈動、tick）；賽道 26×14×48px = 1248×672 置中；底欄 172px
- 底欄：左下戰鬥 log（最多 7 行）、中間 minimap、右下 inspection panel + 6 塔卡（Q W E R T Y）+ 6 怪獸卡（1–6，顯示 Lv、中央「+」升級）、build/upgrade/sell/help/mute/restart
- 快捷鍵：Q–Y 選塔、1–6 選怪獸、U 升級、X 賣、F3 路徑熱圖、G 格線、Space/Esc 暫停
- 畫面流程：主選單（開始、收藏 C、說明 H、靜音 M）→ 牌組選擇（6+6）→ 對戰 → 結算（時間/名次/HP/收入/寶箱+1、再來一局/觀戰/主選單）→ 收藏（開箱、升星）
- 教學與說明畫面保留/擴充

### 4.4 美術策略
- 現有：arrow 塔 + grunt 怪獸 Blender sprite
- 其餘 10 塔 + 11 怪獸：先由 line-td `src/assets/svg/{towers,monsters}/*.svg` 匯入做 texture（Godot 可直接 import SVG），保證 12+12 全部有圖
- 之後有需要再逐隻 Blender 重製（Q 版怪獸風格）；不阻塞玩法移植
- 特效：投射物、連鎖閃電、濺射圈、毒霧、治療、自爆、護盾/光環提示用 `_draw()` 畫

### 4.5 音效
- 沿用 `sfx.gd` 程序音效；按新事件（build/upgrade/sell/summon/income/kill/leak/towerDestroyed/eliminated/chest/starUp/win/lose）擴充

---

## 5. 分階段里程碑

| 階段 | 內容 | 完成標準 |
|---|---|---|
| M0 | 決策確認、開 branch、備份 v0.2（tag）、視窗改 1600×900 | 舊版可回退；空殼可 run |
| M1 | `game_data.gd`：12 塔/12 怪獸/卡牌/升級/經濟常數 + stats helper | 資料與 line-td 逐項對齊 |
| M2 | 重寫 `simulation.gd`：4 座位、26×14 路徑場、action、經濟、召喚、戰鬥、移動、特性、淘汰、保底波 | `test_sim.gd` 全過；headless 可完成一局 |
| M3 | `ai.gd`：3 難度決策、陣型模板、seeded 牌組、aggression/offset | `test_ai.gd` 全過；3 AI 對局可完場 |
| M4 | `meta.gd`：存檔、牌組、寶箱、升星、normalize | `test_meta.gd` 全過 |
| M5 | `main.gd` + UI：主選單/選牌/HUD/暫停/結算/收藏/教學/說明、快捷鍵 | UI 測試過；手動流程行得通 |
| M6 | `battle_view.gd`：26×14 繪圖、賽道切換、24 種單位、特效、minimap、路徑熱圖、選取/預覽 | 實機畫面正常 |
| M7 | 音效、視覺 polish、平衡模擬（移植 `tools/sim.ts`） | 無 fail；平衡數據合理 |
| M8 | 測試整理、截圖、README/文件更新、版本 release | 全套測試 + 實機截圖 |

**依賴關係**：M1 → M2 → (M3, M4 可並行) → M5/M6（UI 同繪圖可並行）→ M7 → M8。
**UI 改動後**：用 `tools/capture_screenshots.gd` 經 Xvfb 出真實截圖畀你睇。

---

## 6. 需要你決定嘅事項（附建議）

1. **視窗解像度**
   - 建議：改 **1600×900**（同 line-td 一致，26×14×48px 剛好放得落）
   - 替代：保留 1280×720，tile 縮到 32px（賽道 832×448，字同單位偏細）
2. **限時**
   - 建議：跟 line-td **移除 720 秒限時**，只以淘汰分勝負
   - 替代：保留超長上限（例如 20 分鐘）防呆
3. **難度選單**
   - 建議：跟 line-td 固定座位（藍 normal / 綠 hard / 橙 easy），主選單直接開始
   - 替代：主選單先揀 AI 難度，再套落 3 個 AI
4. **新塔/怪獸美術**
   - 建議：先用 line-td SVG 匯入（快、齊 24 種），arrow/grunt 保留現有 Blender 圖；之後再逐隻 Blender 重製
   - 替代：一開始就 Blender 做晒 24 種（慢，阻塞玩法）
5. **舊 v0.2 2 人玩法**
   - 建議：直接由 line-td 玩法取代，v0.2 留 git tag
   - 替代：主選單保留「經典 1v1」模式（多做一套 UI/模擬分支，唔建議）
6. **卡牌/收藏存檔**
   - 建議：獨立 `user://profile.json`，同音量設定分開
7. **玩家召喚目標**
   - 建議：跟 line-td 預設「下一個存活玩家」，內部 action 保留 optional target（畀 AI／未來 UI 用）

---

## 7. 風險與注意

- **規模**：現時 GDScript 約 6.3k 行；移植後估計 10–13k 行，最大工作量喺 Simulation（特性多）同 HUD/繪圖。
- **規則細節多**：25 種塔/怪獸特性、升級倍率、星級、目標選擇、淘汰 tiebreak，要逐項由 line-td config/systems 對照，唔靠記憶。
- **Determinism**：AI 同牌組抽牌用獨立 seed（`seed ^ (index*0x9e3779b9)`、`seed ^ ((index+1)*0x85ebca6b)`），移植時保留位運算。
- **舊測試**：v0.2 的 `test_sim.gd`/`test_ui.gd` 針對舊 API，會改寫而唔係相容。
- **平衡**：line-td BALANCE.md 自己都註明 easy/hard 未重新校準（Hard 座位偏向綠色、easy 平均 3:36、收入雪球）；先 1:1 移植，平衡調整留 M7 有數據後再做。
- **Git**：`/home/raymond/line-tower-wars` 係 git repo；改動前開 branch，唔直接改 main。
- **截圖**：M5/M6 UI 改動後才跑 Xvfb 截圖流程（用戶要求）。
