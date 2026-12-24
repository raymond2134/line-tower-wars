# Design Brief — projectile-fx

- 日期：2026-12-24
- 專案：Lane Tower Wars（Godot 4.8, v0.8.0）
- 類型：美術／遊戲回饋（VFX 清晰度、打擊感、可分辨度）
- 問題／目標：Raymond：「塔的投射物可以優化?」——上一版已加炮口閃光、曳光、衝擊環、火花，但實戰截圖仍然「見到環同火花，見唔到粒彈」，九座塔打埋一齊分唔清邊座打邊隻，命中同傷害時序唔同步。今次聚焦：**飛行本體可讀性、命中對位／時序、每塔辨識度、唔遮 HP 條、大量 shot 時唔爆數**。
- 使用者／情境：1600×900 橫向、26×10 格（TILE 72px）單線道，鏡頭只水平捲 0–272px；會戰時一屏可同時有 12 座塔、20+ 隻怪、多個 AoE／連鎖攻擊疊住。
- 現狀（相關檔案／截圖）：
  - `scripts/battle_view.gd` L1883–2000 `_draw_shot_effect`、L2003–2082 `_draw_shot_impact`（全部 `_draw` 純向量）。
  - `scripts/main.gd` L1340–1354 `_add_shot`（dur/col 表）、L1652–1659 `_ev_shot`（`from = cell+(0,-20)`、`to = lane_px+(0,-8)`）、L1380–1398 `_update_fx`、L1401–1406 `_fx_for_lane`。
  - `scripts/simulation.gd` L1579–1643 AoE／chain／twin 發射、L1724–1729 `_emit_shot`、L1383–1386 `_hit`（`hit_until = t+0.10`）。
  - `scripts/game_data.gd` L177–250 `TOWERS`、L35–41 `MONSTER_RADIUS`。
  - 截圖：`screenshots/04_battle_showcase.png`、`screenshots/05_tower_selected.png`、`screenshots/_quick/fx_mid.png`、`fx_mid_crop.png`、`fx_impact.png`、`fx_impact_crop.png`。
- 限制：
  - 只准寫 `docs/design/projectile-fx/`；production 改動只寫成規格，由實作 agent 落手。
  - 全部係程序向量 `_draw`，**唔加 bitmap asset**（保持原創、零新素材）。
  - 戰鬥權威在 `Simulation`（30Hz 固定步）：傷害／減速／擊殺喺發射同一 tick 即時結算，`_emit_shot` 只係視覺事件。**B 方向唔改傷害時序、唔改事件數目**（`tests/test_sim.gd` L1081／L1118 斷言 flame 2 shots／tesla 3 shots）。
  - 版面固定 1600×900、`canvas_items` stretch；無鏡頭縮放。
  - 用色跟 `taste.md`：深色 1.5px 外輪廓 `#0b0f1a` 系、厚實剪影、避免高頻細節。
- 成功標準（可驗收）：
  1. 九種塔飛行本體短邊 ≥ 10px、剪影可辨；同色系暖色塔靠形狀分得開。
  2. 飛行時間 ≤ 0.19s（大部分 ≤ 0.14s），命中點追住怪物身體中心（誤差 ≤ 2px）。
  3. 命中第一幀即峰值（白核 ≥ 12px、火花有方向性）；impact 唔會蓋住怪 HP 條。
  4. flame 一次施放 1 個脈衝、tesla 1 條鏈、twin 每目標 1 粒彈；active shots 上限與 LOD 生效。
  5. 現有 `tests/test_sim.gd` 全過。
- 參考／偏好：`/home/raymond/design/taste.md`；`decisions.md` 未有投射物相關決定。外部參考見 design-pack §2（WebSearch 摘要，未逐頁核實）。
- 範圍：
  - In：`_draw_shot_effect`／`_draw_shot_impact` 重寫、每塔 muzzle 對位、`_emit_shot` 加純視覺欄位（`cast_id`／`target_id`／`target_r`／`target_flying`／`order`）、`_update_fx` 追蹤目標、HP 條圖層抽後、LOD／上限、fallback 表、驗收方法。
  - Out：傷害／擊殺時序（C 方向才有）、新塔／新怪、bitmap 素材、HUD 改版、音效、鏡頭或縮放功能。
