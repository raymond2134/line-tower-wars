# 平衡目標門檻同改數記錄

> 唯一數值來源係 `scripts/game_data.gd`；屬性快照見 `docs/balance_table.md`，由 GameData 自動出嘅 micro／macro 表見 `docs/balance_report.md`。
> 每次改數（塔、怪、經濟、AI 決策）之後，照下面「每次改數流程」跑一次，對住門檻 regress。

## 每次改數流程

```bash
# 1. 重新產生 micro／macro 報告（幾秒）
godot --headless --path . --script res://tools/balance_report.gd -- --out=docs/balance_report.md

# 2. 邏輯測試（改 game_data／ai／simulation 必跑；全套見 README）
godot --headless --path . --script res://tests/test_sim.gd
godot --headless --path . --script res://tests/test_ai.gd

# 3. 多 seed 宏觀量測（20 seeds 約 15–20 分鐘；快速 smoke 用 5 seeds）
godot --headless --path . --script res://tools/balance_sim.gd -- \
  --seeds=20 --start-seed=1000 --quiet --csv=build/balance_baseline_20.csv
```

- 結構性失敗（未完場、hit tick cap、超時限、AI 動作失敗、CSV 寫入失敗）一定 exit 1，唔可以接受。
- 超門檻只出 warning（真正 fail 要加 `--strict`）；warning 係「要睇」唔係「一定錯」，但每次改數都要同下面 baseline 比較，講得出點解變好／變差。
- 改完數值同步更新 `docs/balance_table.md`、`docs/balance_table.docx`（`python3 tools/balance_docx.py`）、本檔「改數記錄」同 `docs/balance_report.md`。

## 一、宏觀目標門檻（`tools/balance_sim.gd`）

對應 `balance_sim.gd` 頂部常數（`WARN_*`）；預設座位 `normal,normal,hard,easy`、seed 1000 起、紅營隨機牌組。

| # | 指標 | 目標／warning 門檻 | 原因 |
|---:|---|---|---|
| 1 | 時間到完場佔比 | **< 50%**（≥50% 警告） | 太多和局＝冇淘汰壓力、加時變常態 |
| 2 | 完全冇淘汰對局 | **< 30%**（≥30% 警告） | 對局要有淘汰，唔係純鬥磨 |
| 3 | 單一座位勝率 | **< 65%**（≥65% 警告；理想 15–35%） | 座位／難度公平；65% 係硬警報線 |
| 4 | 平均首次淘汰時間 | **> 120 秒**（≤120 警告；理想 180–420 秒） | 防止開局 snowball |
| 5 | 勝者平均最終 HP | **< 60**（≥60 警告；理想 20–50） | 贏得太輕鬆＝碾壓 |
| 6 | 難度倒掛 | easy − normal ≤ 8pts 且 normal − hard ≤ 8pts | 難度排序合理（同時要 hard 唔好全勝） |
| 7 | AI `decide()` 延遲 | 平均 **< 5ms**、p95 **< 15ms**、最大 **< 50ms** | AI 唔可以拖慢模擬／伺服器 |
| 8 | 結構性 | 未完場 0、hit tick cap 0、超時限 0、AI 動作失敗 0 | 模擬穩定性 |
| 9 | 對局長度（觀察值） | 平均 **300–600 秒**；超過 750 秒要檢討 | 目標節奏；單場上限 900s＋加時 60s |

## 二、微觀目標（`docs/balance_report.md`）

以下係「應該係點」嘅設計目標；現時數值見報告，偏離就喺改數記錄寫低原因。

1. **升級 vs 起新塔（tall vs wide）**
   - 每金 Δ單體 DPS：純數值級（Lv2／Lv4）應該遞減，唔好愈升高愈抵。
   - 對照同塔 Lv1 新塔效率：Lv2 升級約 **30–50%**、Lv4 約 **20–40%**（其餘價值喺 HP ×1.5／2.5、射程 +0.3／0.9、保留格子同唔使再砌路）；Lv3／Lv5 有特殊效果可以高過，但要有成本／條件代價。
   - 如果某塔 Lv2 升級效率 **> 新塔**：wide 會完全唔使諗升級；如果連 Lv5 特效塔都 **< 新塔 20%**：tall 冇吸引力。兩邊都要有可行路線。
   - 現時對照（1★、0 甲）：新箭塔 0.393 DPS／金 vs 箭塔 Lv2 升級 0.131（33%）、Lv4 0.081（21%）；全塔 Lv2 約 33%、Lv4 約 20–40%。Lv3／Lv5 特效塔：電塔 Lv3 0.137、Lv5 0.181；雙管 Lv3 0.192、Lv5 0.202；毒塔 Lv5 直接 DPS 0.265（毒仲可疊層，實際更高）。
2. **特殊效果價位**：Lv3／Lv5 效果要令「升到嗰級」有明確 spike，但唔好令其他塔完全冇位。現時 spike 最大：毒塔 Lv5（0.265）、雙管 Lv5（0.202）、雙管 Lv3（0.192）、電塔 Lv5（0.181）。
3. **護甲**：冇破甲時，Lv1 箭塔打甲 4 剩約 64%、甲 6 剩約 45%；重甲系要令破甲塔、狙擊（Lv3+ 無視甲）、毒／燃燒（無視甲）有價值，但唔好令箭塔／砲塔完全打唔入（傷害下限 1）。破甲塔 −4（Lv3 −6、Lv5 −10 下限）。
4. **出兵收入回本**：每次派出嘅收入回本時間應該 **10–14 個收入 tick（200–280 秒 @20s）**、每金收入 **0.08–0.10**；現時 20 種怪全部 11–12 tick（0.080–0.096），一致。
5. **金庫塔**：Lv1 回本 ~300 秒（15 tick）；之後每級回本時間遞增（Lv5 57 tick / 1147 秒）＝後段才值。唔好令 Lv1 回本短過 10 tick（否則開局必買）。
6. **怪獸升級 HP／金**：Lv2 約 0.85–2.9、Lv5 約 0.47–1.7（坦克系高、刺客／飛蝠系低）——快攻型怪靠速度／特效唔靠 HP。
7. **基礎波**：30 波（首波 10s、每 30s 一波），HP ×0.40 起、每波 ×1.10（第 30 波 ×6.35）；每 4 波 +1 甲、每 10 波漏血 +1（上限 +2）；波 5/10/15/20/25/30 特殊怪。基礎波係「雙方都唔出兵」時嘅最低壓力，唔應該單靠佢爆基地。
8. **座位／難度**：預設席位 normal,normal,hard,easy；理想座位勝率 15–35%，難度排序 easy < normal < hard（差距 ≤ 8pts 倒掛只係防呆，唔代表理想）。

## 三、當前基準（baseline）

### v1.1.0（AI 升級修正＋加時，2026-12-31；20 seeds, seed 1000–1019）

> 跑法：`godot --headless --path . --script res://tools/balance_sim.gd -- --seeds=20 --start-seed=1000 --quiet --csv=build/balance_baseline_20.csv`
> 注意：已包含 v1.1.0 改動（加時 60s、`BASE_WAVE_SPECIALS` 基礎波特殊怪、AI 升級決策）。

- 20 場全部 `lastStanding`（時間到 0、`allEliminated` 0），平均 **576.0 秒**（360.0–928.8，中位 479.4；1 場入加時 928.8s），首次淘汰平均 **377.7 秒**，冇淘汰對局 0%，勝者平均最終 HP **72.9**（唯一 warning：≥60）。
- 座位勝率：P1 紅（normal）10%（2 場）、P2 藍（normal）40%（8 場）、P3 綠（hard）45%（9 場）、P4 橙（easy）5%（1 場）。難度：easy 5%、normal 25%、hard 45%（hard 高過 normal 20pts，未到 65% 硬線，但明顯偏強）。
- AI `decide()` 20,056 次：平均 0.43ms、p95 4.70ms、最大 26.25ms；AI 動作失敗 0，各項延遲門檻全過。
- 事件：`towerBuilt=1223`、`towerUpgraded=355`、`towerDestroyed=587`、`towersCleared=60`、`monsterUpgraded=51`、`summoned=1288`。塔型分佈：arrow 798、watcher 215、frost 75、venom 51、cannon 34、flame 25、tesla 11、sniper 8、twin 6（AI 缺錢時 fallback 揀最平嘅箭塔，wide 箭塔海仍然主導）。
- 對比舊 baseline：對局 493.8s → 576.0s、首次淘汰 360.6s → 377.7s、勝者 HP 62.0 → 72.9（更差，warning 仍在）、困難勝率 65% → 45%、普通勝率 12.5% → 25%、AI 升級 0 → 355。

### 舊基準：v0.5.0 數值、v0.6.0／v0.7.0 未改平衡（20 seeds, seed 1000–1019；AI 未識升級）

20 場全部 `lastStanding`，平均 493.8 秒（328.8–656.8），首次淘汰平均 360.6 秒，平均最終生還 1.00 人，勝者平均最終 HP 62.0。座位勝率：紅（普通）10%、藍（普通）15%、綠（困難）65%、橙（簡單）10%。AI 決策 17,657 次：平均 0.38ms、p95 1.25ms、最大 27.54ms；AI 動作失敗 0。警告 2 個：綠營（困難）勝率 65%、勝者平均最終 HP 62.0。

### 2-seed smoke（AI 升級修正後；seed 1000–1001）

2/2 `lastStanding`，平均 898.4 秒（867.9–928.8，其中一場入加時），首次淘汰平均 345.2 秒，勝者平均最終 HP 43.0。`towerUpgraded=120`（修正前 0）、`towerBuilt=268`、`towerDestroyed=188`、`towersCleared=6`、AI 動作失敗 0。警告 1 個：normal 50% > hard 0%（2 場樣本太細，不足為準）。

## 四、改數記錄

| 日期 | 版本／commit | 改動 | 量測結果／備註 |
|---|---|---|---|
| 2026-12-31 | `8f8890d`（v1.0.0） | 冰塔 Lv3「冰封」改為所有攻擊範圍 1 格；Lv5「極寒冰封」範圍 1 格＋減速 +20%（合共 50%）。毒塔 Lv3「累毒」改為毒可疊層＋攻速 +30%；Lv5「毒王＋累毒」基礎攻速 0.3 秒、可疊層、死亡傳播。 | 之前冰塔 Lv3／Lv5 係「每第 4 次攻擊凍結」、毒塔 Lv3／Lv5 係「毒霧／瘟疫」；改為同 sim 現有機制一致嘅範圍減速／疊毒路線。未單獨量測，待下一輪 baseline 對照。 |
| 2026-12-31 | v1.1.0 | `scripts/ai.gd`：normal／hard 喺非 defending 時，起塔前比較「升級現有塔到下一個 breakpoint（Lv3 或 max）」同「起新塔」嘅性價比（`best_upgrade`／`tower_power`），金 >= 120 時迴圈後再補一次升級；easy 唔升級。`tests/test_ai.gd` 加對應測試。 | 2-seed smoke：`towerUpgraded` 0 → 120；平均對局 502.8s → 898.4s（長好多，接近時限）；勝者 HP 94 → 43。宏觀節奏明顯變長，係下一輪要處理嘅重點。 |
| 2026-12-31 | v1.1.0 | `tools/balance_sim.gd`：`max_ticks` 同 `over_limit` 計入 `OVERTIME_DURATION`（60s），配合加時制度。 | 修正前加時對局（902s）被誤判 hit tick cap／超時限；修正後 2-seed PASS。 |
| 2026-12-31 | v1.1.0 | 新增 `tools/balance_report.gd`（由 `game_data.gd` 自動出 9 節 micro／macro 報告）同 `docs/balance_report.md`；新增本檔 `docs/balance_targets.md`。 | 工具報告：`docs/balance_report.md`（12 塔、20 怪、升級邊際、護甲、收入回本、基礎波）。 |
| 2026-12-31 | v1.1.0 | 20-seed baseline（`--seeds=20 --start-seed=1000 --quiet`，單 process 281.7 秒）。 | 20 場 lastStanding、平均 576.0s、首次淘汰 377.7s、勝者 HP 72.9（1 warning ≥60）、座位 10%／40%／45%／5%、AI 升級 355、動作失敗 0。較舊 baseline 勝者 HP 更差（62→72.9）、困難更接近普通（65%→45% vs 12.5%→25%）。 |
