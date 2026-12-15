# Lane Tower Wars

奇幻主題、上下雙防線、純技術嘅單機塔防對戰 prototype（Godot 4.8 / GDScript）。

你守住**上面**防線，AI 守住**下面**防線。你起塔擋住 AI 送過嚟嘅怪，同時用金幣出兵去打 AI 基地。**先爆對手基地就贏**；最長 12 分鐘，時間到就比基地血量，再比擊殺數。冇解鎖、冇永久數值成長，每局純技術對決。

## 下載試玩

去 [Releases](../../releases) 下載最新版本：

- **Windows**：`LaneTowerWars-windows.zip`，解壓後雙擊 `LaneTowerWars.exe`。
- **Linux**：`LaneTowerWars-linux.zip`，解壓後 `chmod +x LaneTowerWars.x86_64 && ./LaneTowerWars.x86_64`。

系統需求：Windows 10/11 或 Linux x86_64，支援 OpenGL 3.3（Godot GL Compatibility renderer）。

## 玩法與操作

- **主選單**：揀難度（簡單／普通／困難）→「開始遊戲」（或 Enter）。
- **準備階段（20 秒）**：
  - 撳左下角塔卡（箭塔／炮塔／冰塔）→ 撳自己防線（上面）空格起塔。路線行（中間一行）唔可以起塔。
  - 撳出兵卡（快兵／群兵／重兵／攻城兵）→ 送兵去對手防線。只限準備階段，每種兵每輪最多 5 次。
  - 撳自己座塔 → 右邊面板可以升級（最高 3 級）或賣塔（退還 70% 總投資）。
  - 右邊會顯示 AI 下一波出兵預告。
  - 撳「開戰」或按 **Space** 提早開始戰鬥。
- **戰鬥階段**：塔自動攻擊同行線、射程內最前嘅怪；炮塔濺射、冰塔減速。怪行到左邊基地就扣基地血。清完所有怪後派每波收入（+20），入下一波準備。
- **其他**：撳「1x」切換 1x／2x／3x 速度；「暫停」或 **Esc** 暫停；右鍵取消選取；「選單」返回主選單。
- **勝負**：對手基地 HP 歸零即贏；自己基地歸零即輸；12 分鐘到先比基地 HP，再比擊殺數，最後平手。

## 數值一覽

| 塔 | 費用 | 傷害 | 攻速 | 射程 | 特性 |
| --- | --- | --- | --- | --- | --- |
| 箭塔 | 50 | 15 | 1.3/s | 165 | 單體輸出 |
| 炮塔 | 80 | 30 | 0.6/s | 125 | 濺射半徑 58 |
| 冰塔 | 70 | 6 | 1.0/s | 120 | 減速 30%（2 秒） |

| 兵 | 費用 | HP | 速度 | 數量 | 漏怪傷害 | 擊殺賞金 |
| --- | --- | --- | --- | --- | --- | --- |
| 快兵 | 20 | 40 | 168 | 1 | 1 | 8 |
| 群兵 | 40 | 18 | 134.4 | 5 | 1 | 2 |
| 重兵 | 50 | 160 | 76.8 | 1 | 3 | 15 |
| 攻城兵 | 90 | 300 | 57.6 | 1 | 5 | 25 |

- 基地 HP 20；起手金 100；每波收入 +20。
- 塔最高 3 級，每升一級傷害 ×1.6；升級費 = 基礎價 × 1.5 × 當前等級；賣塔退 70%。
- 難度：簡單（AI 起手 80 金、收入 +16／波、出兵 35%）、普通（100 金、+20／波、出兵 45%）、困難（120 金、+24／波、出兵 55%）。AI 會將收入按比例分為出兵基金同防守基金，獨立滾存。

## 開發

需要 Godot 4.8（本專案用 GL Compatibility renderer，1280×720，`canvas_items` stretch、keep aspect）。

```bash
# 首次匯入（產生 .godot/ cache 同字體 import）
godot --headless --path . --import

# 開遊戲（要顯示器）
godot --path .

# 跑邏輯測試（136 checks）
godot --headless --path . --script res://tests/test_sim.gd

# 跑 UI 流程 smoke test（35 checks）
godot --headless --path . --script res://tests/test_ui.gd
```

### 匯出

需要安裝 Godot 4.8 export templates。`export_presets.cfg` 已設定 Windows Desktop 同 Linux 兩個 preset（單檔嵌入 pck）：

```bash
mkdir -p build/windows build/linux
godot --headless --path . --export-release "Windows Desktop" build/windows/LaneTowerWars.exe
godot --headless --path . --export-release "Linux" build/linux/LaneTowerWars.x86_64
```

### 專案結構

```
project.godot           Godot 專案設定（1280×720、GL Compatibility、主場景）
scenes/main.tscn        主場景（Control root + scripts/main.gd）
scripts/
  game_data.gd          靜態數值表：塔、兵、難度、地圖常數、公式
  simulation.gd         純邏輯模擬（RefCounted）：30Hz 固定 tick、固定 RNG seed、
                        確定性、指令式 API、AI、勝負結算；唔依賴畫面
  main.gd               畫面／輸入：自訂 `_draw()` 繪圖、選單、戰鬥 HUD、
                        商店面板、暫停／結算 overlay、特效同飄字
tests/
  test_sim.gd           headless 邏輯測試（規則、經濟、AI、tiebreak、確定性、自動對局）
  test_ui.gd            headless UI 流程 smoke test
docs/
  game-design.md        GDD v0.2（設計決定、流程、系統、里程碑）
  planning-options.md   最初規劃選項
assets/fonts/           Noto Sans TC（SIL Open Font License 1.1，見 OFL.txt）
```

## 目前範圍與限制（v0.1.0 prototype）

- 單人對 AI、一張對稱地圖、三種塔、四種兵、三個難度。
- 未有用戶存檔／解鎖系統（設計上每局純技術）。
- 未有音效、正式美術、教學關卡、PvP 連線（模擬已預留確定性同指令制）。
- 未做手機觸控最佳化；建議桌面 16:9 視窗遊玩。

## 字體授權

`assets/fonts/NotoSansTC.ttf` 採用 SIL Open Font License 1.1，條款見 `assets/fonts/OFL.txt`。
