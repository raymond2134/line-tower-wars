# 《Lane Tower Wars》遊戲設計文件 GDD

版本：v0.2（2026-12-15）
平台：Godot 4.8（GDScript，2D）
模式：單人對 AI（架構預留 PvP）
階段：v0.2.0 已實作並發佈；v0.2 參考 line-TD 重製為連續即時迷宮塔防

---

## 1. 一句話概念

> 喺自己條防線上起塔拉迷宮擋怪，同時用同一份經濟隨時出兵打對手；先爆對手基地就贏。

玩家同 AI 各有一條 26×6 格嘅橫向防線同一個基地。怪由右邊傳送門出現，沿住場上塔嘅阻擋自動搵路行去左邊基地；漏怪扣基地 HP。金幣可以：

1. **起塔／升級**：砌迷宮拉長路線、輸出殺怪賺賞金，保護自己基地。
2. **出兵（Send）**：隨時送怪去對手防線，每次永久增加自己收入。

先扣光對手基地 HP 就贏；12 分鐘到比 HP → 擊殺 → 收入。

---

## 2. 核心樂趣與設計支柱

| 支柱 | 意思 | 設計要求 |
| --- | --- | --- |
| 一個經濟、兩個用途 | 防守同進攻共用同一筆金 | 每次消費都有明顯機會成本 |
| 迷宮即策略 | 路線長度＝輸出時間 | 起塔位置即時影響 flow-field；介面預覽路線格數 |
| 易上手、快睇明 | 3 頁教學＋tooltip 講清楚 | 4 塔 5 兵，一卡一數值，唔使記隱藏規則 |
| 短局高重玩 | 一局最多 12 分鐘 | 連續即時、保底波防卡死、三個難度階梯 |
| 純技術 | 冇解鎖、冇永久數值 | 只記音效／教學設定；每局由 150 金開始 |
| 預留對戰 | 模擬／畫面分離 | 固定 30Hz tick、固定 seed、指令式 API、事件流 |

---

## 3. 一局流程

```
主選單（揀難度、說明、靜音）→ 新手教學（首次）→ 連續即時對局（最多 12 分鐘）
→ 結算畫面（勝／負／和＋統計）→ 再嚟一局 / 返回主選單
```

- 冇準備／戰鬥階段：開局即時行 sim，雙方同時起塔、出兵、收入結算。
- 教學 overlay 開啟時 sim 暫停。
- 暫停可繼續、睇說明、重新開始、返回主選單。

---

## 4. 地圖與迷宮

- 兩條防線（lane）上下排列：上面 lane 0 玩家，下面 lane 1 AI。
- 每條 lane 26 欄 × 6 列（TILE 40px，grid 1040×240）：
  - 入口 `ENTRY_CELL = (25, 2)`，出口 `EXIT_CELL = (0, 2)`。
  - `is_no_build(col,row)`：`col <= 1` 或（`col >= 24` 且 `row` 係 2／3）——入口／出口走廊格。
  - 其餘格仔可自由起塔（雙方各自起自己 lane）。
- 尋路：BFS flow-field 由出口開始計距離；怪每 tick 沿距離遞減嘅鄰格移動（4 方向）。
- 唔可以完全封死路線：起塔前 `preview_build()` 會模擬並拒絕會令路線消失嘅格（`would_block`）。
- 事件座標（build／kill／leak／siege 等）以 tile 為單位，畫面經 `GameData.lane_to_px()` / `cell_center_px()` 轉 pixel。

---

## 5. 防禦塔（4 種 × 2 級）

| 塔 | key | 費用 | HP | 傷害 | 間隔 | 射程格 | 升級費 | 特性 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 箭塔 | arrow | 40 | 160 | 11 | 0.70 | 3.5 | 72 | 單體、first targeting |
| 炮塔 | cannon | 75 | 130 | 30 | 1.80 | 3.0 | 135 | 濺射 1.2、cluster targeting |
| 冰塔 | frost | 55 | 110 | 6 | 1.00 | 2.8 | 99 | 減速 40%／1.6s |
| 哨塔 | watcher | 50 | 90 | 6 | 0.80 | 4.0 | 90 | detect 3.0 格 |

- 升級（`UPGRADE_*`）：傷害 ×1.6、射程 +0.3、HP ×1.5；`MAX_TOWER_LEVEL = 2`。
- 賣塔：退 `SELL_REFUND = 0.5`（基礎價一半），只限 Lv.1；Lv.2 回 `sell_locked`。
- 護甲：`max(1, damage - armor)`；炮塔濺射對範圍內所有可瞄準怪結算。
- 隱形：幽影未 `revealed` 前唔可以被瞄準／打中；哨塔每 tick 將 detect 半徑內幽影設 `revealed = true`（永久現形）。
- 破城怪：距目標塔 `SIEGE_RANGE = 1.5` 格內會停低，每 `SIEGE_INTERVAL = 1.0s` 打 `SIEGE_DAMAGE = 15`；塔 HP≤0 觸發 `tower_destroyed` 並重算 flow-field。
- 塔被怪攻擊（siege_hit）可以由玩家 sell／upgrade 以外方式摧毀。

---

## 6. 怪物／出兵（5 種）

| 兵 | key | 費用 | 收入+ | HP | 護甲 | 速度格／s | 漏怪 | 賞金 | traits |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 小兵 | grunt | 6 | 1 | 45 | 0 | 1.4 | 1 | 4 | — |
| 疾行 | runner | 12 | 2 | 55 | 0 | 2.4 | 1 | 8 | — |
| 重甲 | brute | 24 | 3 | 200 | 3 | 1.0 | 2 | 16 | — |
| 幽影 | shade | 20 | 2 | 70 | 0 | 1.8 | 1 | 13 | invisible |
| 破城 | ram | 45 | 4 | 320 | 2 | 0.9 | 3 | 30 | siege |

- `try_send(side, unit_key)` 即刻扣金、加 `income[side] += income_gain`、喺對手 lane 嘅入口生成怪、出 `send` 事件。
- 每次出兵永久增加收入，冇冷卻；限制係金幣同對手防線。

---

## 7. 經濟、保底波、勝負

- 常數：`START_GOLD 150`、`BASE_INCOME 12`、`BASE_HP 60`、`INCOME_TICK 20s`、`SAFE_WAVE_INTERVAL 45s`、`MATCH_TIME 720s`。
- 收入：每 20 秒 `gold[side] += income[side]`，`income_tick += 1`，出 `income` 事件。
- 保底波：每 45 秒每條 lane 生 `2 + floor(t/180)` 隻 `grunt`（`owner_side = -1`、`bounty_scale = 0.5`、唔加收入）；出 `safe_wave` 事件。
- 擊殺：`gold[side] += round(bounty × bounty_scale)`、`kills[side] += 1`、出 `kill` 事件。
- 漏怪：怪到出口扣 `leak` 點基地 HP、`leaks_taken`、出 `leak` 事件。
- 勝負：
  1. 任一方 `base_hp <= 0` → `win_reason = "base"`；雙方同時 ≤0 → 平手（`winner = -1`）。
  2. `sim_time >= 720` → `win_reason = "timeout"`，順序比 `base_hp` → `kills` → `income` → 平手。
- 統計欄位：`kills`、`leaks_taken`、`monsters_sent`、`total_income`、`towers_built`、`lane_path_length()`。

---

## 8. AI（模板 + 難度）

AI 每 2 秒 decide 一次（`BOT_POLICIES[diff].interval`），有兩套起塔模板（`GameData.template_cells()`）：

- `scatter`：沿路邊分散起塔（簡單）。
- `s_fold`：S 形折返牆拉長路線（普通／困難）。

| 難度 | 模板 | tower cap | growth/秒 | 起塔佔比 | min_towers | 出兵佔比 | 爆發 | 哨塔 | 兵種 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| easy | scatter | 4 | 0 | 45% | 3 | 35% | 無（隨時） | 否 | grunt（cap 8） |
| normal | s_fold | 14 | 60s | 50% | 5 | 60% | 結算前 4s | 是 | grunt→runner（cap 60） |
| hard | s_fold | 18 | 45s | 50% | 6 | 65% | 結算前 3s | 是 | 混合 5 兵（cap 100） |

- 早期（`early_time` 前）起塔佔比提高到 85%，先穩防守。
- `defending`（自己場上塔數 < min_towers）時優先起塔、唔出兵。
- 出兵預算：`(gold - 已計劃起塔支出) × summon_share`；爆發窗口（`burst_lead`：normal 4s、hard 3s 內）放寬。
- 哨塔：`use_watcher` 或見到隱形兵（`seesInvisible || tick >= 2`）會早補 watcher。
- 大量出兵受 `call_cap` 限制（easy 8／normal 60／hard 100）。
- 玩家可選「旁觀／自動」路徑：`new_game(..., p_player_bot)` 供測試全 AI 對局。

---

## 9. 模擬架構與事件

- `scripts/simulation.gd`：`RefCounted`，30Hz 固定 tick（`FIXED_DT`），seed 固定 → 確定性。
- 每步 `step(dt)` 順序：收入結算 → 保底波 → AI decide → 塔攻擊／偵測 → 怪移動／拆塔 → 漏怪 → 勝負檢查。
- 玩家／AI 指令：`try_build_tower`、`try_upgrade_tower`、`try_sell_tower`、`try_send`、`preview_build`；錯誤碼對應 `GameData.ERROR_TEXT`。
- 事件經 `drain_events()` 交俾畫面：`income`、`safe_wave`、`build`、`upgrade`、`sell`、`tower_destroyed`、`send`、`shot`、`kill`、`leak`、`siege_hit`、`game_over`。
- 畫面 `main.gd` 只讀取模擬狀態、消費事件；`scripts/sfx.gd` 用程序化合成就 AudioStreamWAV，headless 下自動停用。

---

## 10. UI／UX

- 1280×720、自訂 `_draw()` 向量繪圖、Noto Sans TC。
- 主選單：標題、三張難度卡（tagline／desc／AI 摘要）、開始、說明、音效、玩法速覽、離開、版本號。
- 對局畫面：頂部 HUD（金、收入＋倒數、雙方基地 HP、擊殺、保底倒數、剩餘時間、難度、路線格數、速度／暫停／說明／靜音／選單）；上下兩條 lane（棋盤格、flow 箭咀、hover、起塔預覽＋射程圈＋路線格數、選中塔射程圈）；底部 4 塔卡 + 5 兵卡 + 資訊／戰報面板。
- Overlay：3 頁新手教學、操作／規則說明、暫停、結算（勝／負／和＋6 行統計＋再嚟一局／返回主選單）。
- Tooltip：hover 塔卡／兵卡／起塔預覽格／場上塔；起塔預覽會顯示路線長度變化或錯誤原因。
- 戰報：最近 5 條事件（收入、保底波、起塔、升級、賣塔、出兵、漏怪、被拆等）。
- 設定持久化：`user://settings.cfg`（`audio/muted`、`progress/tutorial_seen`）；測試用 `settings_path` 隔離。

---

## 11. 測試

- `tests/test_sim.gd`：規則／迷宮 flow-field／起塔驗證／收入／保底波／隱形與反隱／破城拆塔／升級賣塔／AI 三難度行為／timeout tiebreak／確定性／自動全對局（317 checks）。
- `tests/test_ui.gd`：headless 載入 `main.gd`，模擬滑鼠／鍵盤覆蓋 menu、難度、教學、help、起塔、選塔、升級、賣塔、出兵、速度、暫停、結算、重開、設定持久化、headless 音效安全（95 checks）。
- 兩者都係 `SceneTree` script，`--headless --script` 執行，exit code 0/1。

---

## 12. 版本里程碑

| 版本 | 內容 |
| --- | --- |
| v0.1.0 | 灰盒可玩 prototype：prep/combat 波次、3 塔 3 級、4 兵、三難度 |
| v0.2.0 | 參考 line-TD 重製：連續即時迷宮塔防、永久收入、4 塔 2 級、5 兵、哨塔反隱、破城拆塔、保底波、AI 模板、教學／說明／戰報／tooltip／結算／音效／設定持久化 |

---

## 13. 未嚟方向

- 正式美術＋音樂、更多地圖／迷宮模板、每日挑戰 seed、PvP 連線（Realtime／lockstep）、旁觀與 replay。
