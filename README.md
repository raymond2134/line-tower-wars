# Lane Tower Wars

奇幻主題、上下雙防線、純技術嘅單機塔防對戰（Godot 4.8 / GDScript）。v0.2 參考 line-TD 重製成**連續即時迷宮塔防**。

你守住**上面**防線，AI 守住**下面**防線。怪會由右邊傳送門出現，沿住你起嘅塔砌成嘅迷宮行去左邊基地；漏怪就扣基地 HP。你起塔擋 AI 送過嚟嘅怪，同時用金幣隨時出兵去打 AI 基地。**先爆對手基地就贏**；最長 12 分鐘，時間到就比基地 HP → 擊殺數 → 收入。冇解鎖、冇永久數值成長，每局純技術對決。

## 下載試玩（v0.2.0）

去 [Releases](../../releases) 下載最新版本：

- **Windows**：`LaneTowerWars-windows.zip`，解壓後雙擊 `LaneTowerWars.exe`。
- **Linux**：`LaneTowerWars-linux.zip`，解壓後 `chmod +x LaneTowerWars.x86_64 && ./LaneTowerWars.x86_64`。

系統需求：Windows 10/11 或 Linux x86_64，支援 OpenGL 3.3（Godot GL Compatibility renderer）。

## v0.2 有咩新嘢

- **連續即時**：取消準備／戰鬥波次，雙方由第一秒開始同時起塔、出兵、結算收入。
- **迷宮塔防**：26×6 格自由起塔，BFS flow-field 自動搵路；可以拉長路線，但唔可以完全封死。
- **永久收入**：每次出兵永久增加收入，每 20 秒結算一次；擊殺怪有賞金。
- **4 塔 2 級**：箭塔／炮塔／冰塔／哨塔（反隱），每座升一次（Lv.2）。
- **5 種兵**：小兵、疾行、重甲（護甲）、幽影（隱形，要哨塔照）、破城（拆塔）。
- **保底波**：每 45 秒雙方各一批小怪（賞金減半、唔加收入），唔怕冇錢卡死。
- **AI 模板與難度**：簡單（散塔／即時出兵）、普通（S 形迷宮／結算前 4 秒爆發）、困難（深迷宮／混合編隊／3 秒爆發）。
- **回饋**：新手教學、操作說明、戰報、tooltip、結算統計、程序化音效（可靜音）、背景光點同攻擊特效。
- **設定持久化**：音效開關同「已睇教學」會記入 `user://settings.cfg`。

## 玩法與操作

- **主選單**：撳難度卡（或 1／2／3）→「開始遊戲」（或 Enter）；H 開說明；M 靜音。
- **起塔**：Q／W／E／R 揀塔卡 → 左鍵撳自己防線（上面）空格起塔。可以連續起；右鍵或再按同一個鍵取消。預覽會顯示路線長度變化，紅色代表唔起得（走廊、已有塔、有怪、封死路線、唔夠金）。
- **揀塔／升級／賣塔**：左鍵撳塔睇詳情；**U** 升級（每塔一次）；**X** 賣塔（退 50%，只限 Lv.1——升級後不可賣）。
- **出兵**：**1–5** 或撳出兵卡，隨時派怪去對手防線；幾時按都得，冇冷卻，但每種兵受 AI／玩家金幣同對方防線影響。
- **其他**：Tab 切換 1x／2x／3x；Space 暫停；H 說明；M 靜音；Esc 取消選取／暫停；左鍵撳頂部「選單」返回主選單。
- **勝負**：對手基地 HP 歸零即贏；自己基地歸零即輸；12 分鐘到先比基地 HP，再比擊殺數，再比收入，最後平手（雙方基地同時爆都係平手）。

### 防禦塔（4 種，最高 Lv.2）

| 塔 | 鍵 | 費用 | HP | 傷害 | 間隔 | 射程（格） | 升級費 | 特性 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 箭塔 | Q | 40 | 160 | 11 | 0.70s | 3.5 | 72 | 單體、優先最接近基地嘅怪 |
| 炮塔 | W | 75 | 130 | 30 | 1.80s | 3.0 | 135 | 濺射 1.2 格、自動揀最密怪堆 |
| 冰塔 | E | 55 | 110 | 6 | 1.00s | 2.8 | 99 | 減速 40%、持續 1.6s |
| 哨塔 | R | 50 | 90 | 6 | 0.80s | 4.0 | 90 | 偵測 3 格隱形（現形後永久可見） |

- 升 Lv.2：傷害 ×1.6、射程 +0.3、HP ×1.5；Lv.2 塔不可賣。
- 護甲公式：實際傷害 = `max(1, 傷害 - 護甲)`。

### 怪物／出兵（5 種）

| 兵 | 鍵 | 費用 | 收入 + | HP | 護甲 | 速度（格／秒） | 漏怪 | 賞金 | 特性 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 小兵 | 1 | 6 | 1 | 45 | 0 | 1.4 | 1 | 4 | — |
| 疾行 | 2 | 12 | 2 | 55 | 0 | 2.4 | 1 | 8 | 高速 |
| 重甲 | 3 | 24 | 3 | 200 | 3 | 1.0 | 2 | 16 | 厚血高甲 |
| 幽影 | 4 | 20 | 2 | 70 | 0 | 1.8 | 1 | 13 | 隱形 |
| 破城 | 5 | 45 | 4 | 320 | 2 | 0.9 | 3 | 30 | 拆塔 |

- 破城怪行到塔 1.5 格內會停低拆塔（15 傷／秒），拆完繼續行。
- 幽影未現形前打唔中；要哨塔 3 格範圍照到先現形（現形後永久可見）。

### 經濟／節奏

- 起手金 150、基礎收入 12、基地 HP 60、最長 720 秒（12 分鐘）。
- 每 20 秒收入結算一次（基礎收入 + 所有出兵累積嘅永久收入）。
- 每 45 秒保底波：每條線出 `2 + floor(t/180)` 隻小兵（`bounty × 0.5`、唔加收入）；保底波怪唔屬於任何一方。
- 路線長度用格數計；入口 `(25,2)` 同出口 `(0,2)` 兩側走廊格唔可以起塔。

### 難度（AI 模板）

| 難度 | 模板 | AI 重點 |
| --- | --- | --- |
| 簡單 | scatter | 沿路散塔最多 4 座、唔起哨塔、有錢就派小兵（上限 8） |
| 普通 | s_fold | S 形折返迷宮、最多 14 塔、結算前 4 秒爆發、會補哨塔、之後轉疾行（上限 60） |
| 困難 | s_fold | 更快擴建至 18 塔、結算前 3 秒爆發、混用重甲／幽影／破城（上限 100） |

## 開發

需要 Godot 4.8（本專案用 GL Compatibility renderer，1280×720，`canvas_items` stretch、keep aspect）。

```bash
# 首次匯入（產生 .godot/ cache 同字體 import）
godot --headless --path . --import

# 開遊戲（要顯示器）
godot --path .

# 跑邏輯測試（317 checks）
godot --headless --path . --script res://tests/test_sim.gd

# 跑 UI 流程 smoke test（95 checks）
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
  game_data.gd          靜態數值表：塔、兵、難度、AI 模板、地圖常數、公式
  simulation.gd         純邏輯模擬（RefCounted）：30Hz 固定 tick、固定 RNG seed、
                        確定性、flow-field 尋路、經濟、保底波、AI、勝負結算
  main.gd               畫面／輸入：自訂 `_draw()` 繪圖、選單、戰鬥 HUD、
                        塔／兵卡、教學／說明／暫停／結算 overlay、特效同飄字
  sfx.gd                程序化音效（runtime 合成 AudioStreamWAV，headless safe）
tests/
  test_sim.gd           headless 邏輯測試（規則、迷宮、經濟、AI、tiebreak、確定性、自動對局）
  test_ui.gd            headless UI 流程 smoke test
docs/
  game-design.md        GDD（設計決定、流程、系統、v0.2 改版）
  planning-options.md   最初規劃選項
assets/fonts/           Noto Sans TC（SIL Open Font License 1.1，見 OFL.txt）
```

## 目前範圍與限制（v0.2.0）

- 單人對 AI、一張對稱地圖、四種塔（各 2 級）、五種兵、三個難度、兩套 AI 模板。
- 未有用戶存檔／解鎖系統（設計上每局純技術）；只有音效同教學設定持久化。
- 未有正式美術（全部向量繪製）、旁白音樂、PvP 連線（模擬已預留確定性同指令制）。
- 未做手機觸控最佳化；建議桌面 16:9 視窗遊玩。

## 字體授權

`assets/fonts/NotoSansTC.ttf` 採用 SIL Open Font License 1.1，條款見 `assets/fonts/OFL.txt`。
