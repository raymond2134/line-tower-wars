# 塔重設計 iter3｜BASE 塔基 ＋ TURRET 旋轉炮塔 — Design Pack（agent-a）

- 日期：2026-12-29
- 範圍：`line-tower-wars` 6 種塔（箭／砲／冰／哨／電／毒）嘅 in-game 造型（場上 72×72 格＋卡牌 icon），唔改 UI／場景／怪物／色系。
- 輸入 feedback（Raymond）：「更似真正嘅塔－base＋turret」。
- 任務：2 個方案，每個 6 塔：
  1. **凸粒積木塔 Brick Tower**（slug `brick-tower`）
  2. **積木機械塔 Technic Tower**（slug `technic-tower`）
- 產出：
  - `mockups/00-redesign-sheet.svg` — 1600×900 對照表（2 行 × 6 欄、大塔 168×185、BASE／TURRET 標註線、旋轉箭嘴、每格 72×72 場上 sample）
  - `mockups/01-battle-brick-tower.svg` — 推薦方案（`brick-tower`）1:1 戰鬥畫面，只換 6 個 `art-*` symbol（`tw-*` 與卡牌 `<use>` 自動跟隨）
  - `design-pack.md` — 本檔

---

## 1. 同 iter2 嘅關係

- iter2 對照表：Raymond 認可「疊疊積木」積木家族（保留），但否決當時嘅塔形（「塔既設計不行」— 似屋仔／散件堆疊）。
- iter3 只改一件事：**每座塔明確砌成兩層——固定塔基 BASE（下）＋ 可旋轉炮塔 TURRET（上），中間有轉盤頸環**。
- 色碼、粗描邊 `#4a3a52`、柔和陰影 `#b98d68 35%`、Soft-Clay 場景／UI／怪物全部不變。
- iter2 sheet 嘅已知小瑕疵：場上 72×72 sample 嘅 `<use href="#tbase"/>` 同小塔 `<use>` 漏咗 translate wrapper（會畫咗喺格仔原點）。iter3 sheet 已修正（`<g transform="translate(10 206)">` 包住 sample）。iter2 檔案未改動。

---

## 2. 參考研究（風格參考，成品必須原創）

以下連結嚟自 iter1 研究輪（本輪沿用，未再重新上網查證）；只借「方法／原則」，唔抄任何圖像、角色、名稱。

| # | 來源 | 借鑒 | 唔照抄 |
|---|------|------|--------|
| 1 | [Shape Language and Silhouette Testing（LihFolk Vault）](https://github.com/lihfolk-cy/v2-vault/blob/43ba05dbad93e9ff4e4b06633d10260ca59f0602/LihFolk%20Vault%20V2/55%20Modelling%20Nuance%20and%20Readability/Shape%20Language%20and%20Silhouette%20Testing.md) | 剪影黑填充測試；「頂部 1/3 決定辨識」；大形狀佔 60–70% | 具體屋型／角色 |
| 2 | [character-design patterns（omer-metin）](https://github.com/omer-metin/skills-for-antigravity/blob/main/skills/character-design/references/patterns.md) | 每個角色 2–3 個 landmark；大中小形狀層級 | 角色設定、配色 |
| 3 | [Roblox character design（skillhub）](https://skillhub.360.com/skills/rodesignerai/roblox-skills/roblox-character-design) | 玩具化比例（矮闊、粗輪廓、圓角）、toy-like block 語言 | 任何 Roblox 素材或造型 |
| 4 | [Room Invasion TD（Razer deals）](https://deals.razer.com/games/room-invasion-td) | 塔防中「塔座＋炮頭」兩段式剪影，一眼睇出武器類型 | 遊戲美術、角色 |
| 5 | [Colorful block tower（StockCake）](https://stockcake.com/i/colorful-block-tower_3845265_1795872)、[Playful pastel toys（StockCake）](https://stockcake.com/i/playful-pastel-toys_3731302_1742377) | 粉彩積木色感、軟光、matte 質地 | 構圖、任何實際圖像 |

設計原則（本輪）：
- **兩層剪影**：下半（BASE）一定闊過上半（TURRET）最闊處或相若，形成「塔座→頸→頭」三段；頸位有一條橫向轉盤（ellipse）做分界線。
- **武器＝頂部 landmark**：6 塔嘅頂部形狀互不相同（弓弧／斜炮口／菱形晶／帽檐圓眼／光球雙圈／漏斗瓶），40×44 黑剪影都分得出。
- **積木感放喺 BASE 同細節**：凸粒（studs）、板縫（seam line）、門拱、鉚釘、高光；TURRET 保持簡潔大形狀。
- 原創性：所有形狀為本輪新繪，無引用任何商業素材、角色或名字。

---

## 3. 共同幾何規格

### 3.1 雙 LOD

| 用途 | viewBox | 實際顯示 | 描邊 | 位置 |
|------|---------|----------|------|------|
| 對照表大圖 | 0 0 80 88 | 168×185 | 2.2（圓頭圓角） | sheet 每格 `<use x=44 y=4 w=168 h=185>` |
| 場上／卡牌小圖 | 0 0 40 44 | 40×44 | 2.6（圓頭圓角） | 場上：tbase（72×72）＋ art 放 (16, 8)；卡牌：`<use x y w=40 h=44>` |

- 大圖（80×88）：BASE 區 y 44→86（≈48%）、TURRET 區 y 1→44（≈49%）；頸環中心約 (40, 44–46)。
- 小圖（40×44）：BASE 區 y 24.5→43（≈43%）、TURRET 區 y 0→24.5（≈56%）；頸環中心 (20, 24.5)。**小 LOD 嘅 turret 比例刻意放大少少**，因為 40px 高要保住 landmark 可讀性（見 §10 未解問題）。
- 陰影：`<ellipse fill="#b98d68" opacity="0.35">`，大圖 cy 85 rx 28–34 ry 4；小圖沿用 tbase（cy 54 rx 27 ry 9）。
- 共用底座之外嘅場上元素（tbase：影子、旗杆、粉紅旗／圈）不變，唔改 tw-* 結構。

### 3.2 兩層通用解剖（由下至上）

1. **地台 plate**（最闊，rx 3.5–5）：角色色淺階，帶 1 條深色 seam。
2. **塔身方塊／支柱**：主色漸變，左右上角 2 粒凸粒（stud，圓點 3px 淺色）或孔（dark dot 2.6px）。
3. **平台／門拱**：角色第二色；可選小門（箭、哨）、雪花牌（冰）、電箱（電）、木底座（毒）、炮階（砲）。
4. **轉盤頸環**：扁 ellipse（大圖 rx 17–20 ry 4.6–5.2；小圖 rx 10–11 ry 2.8–3），色 `#ffd166` 金（箭／砲／毒）或角色色（冰 `#7cc4e8`、哨 `#a48cec`、電 `#ffd95e`）。**呢條環＝BASE／TURRET 分界，亦係旋轉樞軸。**
5. **炮塔盒**：半高盒子（rx 5–11），角色主色。
6. **武器／landmark**：置於塔頂，6 塔各異。

---

## 4. 方案 1：凸粒積木塔 Brick Tower（`brick-tower`）

概念：**傳統積木砌嘅小塔**——最底係闊地台，上兩層方塊塔身（有小門／板縫／凸粒），頂住一個金色轉盤頸環，上面坐住細一號嘅「炮塔盒」＋武器。形狀層級＝闊地台 > 塔身 > 頸環 > 炮塔盒 > 武器。

### 4.1 六塔逐一（大圖 80×88；括號為小圖 40×44 對應）

| 塔 | BASE（下 50%） | TURRET（上 50%） | 頂部 landmark／剪影 | 場上動效建議 |
|----|----------------|------------------|----------------------|--------------|
| **箭雨轉塔**（箭，40 資） | 薄荷地台 `#8fdfc2`（x8–72）；`gMint` 塔身方塊＋深薄荷板縫＋左右凸粒；**珊瑚拱門** `#ff8a80`（中央拱門 14×8）；珊瑚階盒＋金頸環 `#ffd166` | `gMint` 炮塔盒 28×15＋2 凸粒；**C 形弩弓**（珊瑚 `#ff8a80`，深描邊 7.5/4.3 雙線）＋弦 `#fff3da`＋箭桿＋珊瑚箭頭 | 弓弧＋向上箭頭（剪影：半圓弓＋尖箭） | 炮塔整體圍頸環轉向目標；射擊時弦拉後 2px 再彈、箭頭前衝 2px（0.25s 內完成） |
| **重炮轉塔**（砲，75 資） | 薰衣草地台 `#b6a2ee`；`gLilac` 塔身＋板縫＋凸粒；**橙階盒** `#ffc891` 44×14；金頸環（rx 19） | `gOrange` **圓炮塔** 36×18（rx 9）；**斜 24° 炮管** `#ff9a4d`（L44，2 鉚釘 `#ffd3a2`）＋深色炮口 r8＋蛋黃內膛 `#ffb020`＋高光；右上珊瑚炮彈 `#ff8a80` | 斜炮口（剪影：圓塔身＋斜出粗管＋遠端圓口） | 炮塔追敵轉向；開炮後座：沿炮管反方向 −2px（0.06s）→ 回彈（0.14s），炮口閃光；炮彈預備彈可輕微上下浮 |
| **冰晶轉塔**（冰，55 資） | 天藍地台 `#8fd0f2`；`gSky` 塔身＋板縫＋凸粒；`#bfe7fb` 階盒＋**雪花牌**（`#dff4ff` 28×9＋`#7cc4e8` 米字）；藍頸環 `#7cc4e8`（rx 18） | `gSky` 冰座 28×20（rx 7）＋左右小冰刺；**菱形冰晶** polygon 40,1.5→50,14→40,28→30,14 `#dff4ff`＋內十字線 | 菱形冰晶尖頂（剪影：純菱形） | 炮塔緩慢轉向；冰晶自轉 ±10°、光澤閃（opacity 0.4↔0.75 循環 1.2s）；命中時冰晶縮 6% |
| **探照轉塔**（哨，50 資） | 牛油地台 `#ffd97a`；`gButter` 塔身＋板縫＋凸粒；**紫拱門** `gLilac`；`#ffd166` 階盒＋紫頸環 `#a48cec`（rx 19） | `gLilac` **眼盒** 42×30（rx 11）；**大圓眼**（白 `#fffaf0` r11.5＋瞳 r5.6＋高光）；**黃帽檐** `#ffe08a` 梯形（上窄下闊）；側鏡筒 `#ffd166`；頂天線＋小燈 | 帽檐＋大圓眼（剪影：扁平帽檐＋盒身＋頂天線） | 炮塔轉向目標；眼球在眼盒內左右掃視 ±25°（1.4s 來回）；偵到隱形目標時燈閃／帽檐微抬 |
| **線圈轉塔**（電，85 資） | 薰衣草地台 `#b6a2ee`；`gLilac` 塔身＋板縫＋凸粒；**黃電箱** `#ffd95e` 10×10（帶閃電紋）；紫座 `#c3b2f2`；金黃頸環 `#ffd95e`（rx 20） | `#c3b2f2` 柱；**雙圈線圈**（金黃 `#ffd95e`、橙 `#ffb020`，深底 6.6／彩色 3.4）；**光球** `gOrb` r10＋白高光；右側閃電 `#ffb020` | 光球＋雙圈＋閃電（剪影：頂部圓球、頸部兩片圓盤、閃電折線） | 炮塔轉向；光球呼吸（r 10↔10.8，0.6s）；放電時閃電折線閃 2 幀、線圈亮起；連鎖 2 跳時炮塔頭扭向第二目標 |
| **毒瓶轉塔**（毒，60 資） | 綠地台 `#8ad86a`；`gGreen` 塔身＋板縫＋凸粒；中綠階盒 `#7fd07a`；金頸環 `#ffd166`（rx 18） | `gGreen` **圓肚毒瓶** 28×27（rx 9）＋高光條；白標籤 `#fffaf0` 22×11＋兩點眼；軟木塞 `#e2b47a`；**漏斗** `#d8f8be`；右上毒泡 `#b8f0a0`×2 | 圓瓶＋漏斗尖＋氣泡（剪影：圓肚、頂部倒三角、旁有兩圓泡） | 炮塔轉向；氣泡由瓶口升起淡出（0.9s 循環）；每次攻擊漏斗下壓 1px 再回彈 |

**小圖 40×44 對應**（`art-*`，描邊 2.6，見 `mockups/01-battle-brick-tower.svg` 第 75–127 行）：
- arrow：地台 `gMint` x5–35 → 珊瑚階 → 金環 cy24.5 → 薄荷盒 → 弓 `M7,16 C4,4 36,4 33,16`（深 5.6／珊瑚 3）＋箭桿＋箭頭。
- cannon：薰衣草地台 → 橙階 → 金環 → `gOrange` 盒 → `rotate(-24 20 20)` 炮管＋炮口＋珊瑚彈。
- frost：天藍地台 → `#bfe7fb` 階 → `#7cc4e8` 環 → 冰座 → 菱形晶（20,0.8→27.5,10→20,20→12.5,10）＋內線。
- watcher：牛油地台 → `#ffd166` 階 → 紫環 → `gLilac` 眼盒 → 大眼＋帽檐 `M4,9 L36,9 L32,2 L8,2 Z`。
- tesla：薰衣草地台 → `#c3b2f2` 座 → `#ffd95e` 環 → 柱 → 線圈 → `gOrb` 光球 → 閃電折線。
- venom：綠地台 → `#8ad86a` 階 → 金環 → `gGreen` 瓶＋白標籤＋木塞＋漏斗＋毒泡。

**色盤（方案 1）**
- 描邊 `#4a3a52`（大 2.2／小 2.6）；陰影 `#b98d68` 35%；高光白 50–80%。
- 箭：薄荷 `#c9f5e4`／`#8fdfc2`／`#6fc7a8`；珊瑚 `#ff8a80`／`#ffb9a8`／`#ff6b78`（門、弓、箭頭）。
- 砲：薰衣草 `#ddd1fc`／`#b6a2ee`／`#8a74c0`；橙 `#ffc891`／`#ff9a4d`／`#ffd3a2`；內膛 `#ffb020`；炮彈珊瑚。
- 冰：`#c8ecfc`／`#8fd0f2`／`#bfe7fb`／`#dff4ff`／`#7cc4e8`／`#5fb0d8`。
- 哨：牛油 `#fff1b8`／`#ffd97a`／`#ffd166`／`#ffe08a`；紫 `#ddd1fc`／`#c3b2f2`／`#a48cec`；眼白 `#fffaf0`。
- 電：紫 `#ddd1fc`／`#c3b2f2`／`#b6a2ee`／`#8a74c0`；蛋黃 `#ffd95e`／`#ffd166`／`#ffb020`／`#ffb347`（`gOrb`）。
- 毒：綠 `#bdf0b4`／`#8ad86a`／`#7fd07a`／`#d8f8be`／`#b8f0a0`／`#5aa84a`；木塞 `#e2b47a`；標籤 `#fffaf0`。
- 頸環：箭／砲／毒＝金 `#ffd166`；冰 `#7cc4e8`；哨 `#a48cec`；電 `#ffd95e`。

**小圖對戰檔案色盤差異**：`01-battle-brick-tower.svg` 沿用原 `01-soft-clay-toy.svg` defs 嘅漸變（`gMint #c6f4e0→#7fd3b4`、`gLilac #dcd0ff→#a48cec`、`gSky #d6f2ff→#86cdf5`、`gButter #fff3c8→#ffd166`、`gGreen #d8f8be→#8ad86a`、`gOrange #ffd3a2→#ff9a4d`、`gOrb`），同 iter2 一樣「唔加新 defs」，色相不變。

---

## 5. 方案 2：積木機械塔 Technic Tower（`technic-tower`）

概念：**孔梁＋插銷＋齒輪＋輪軸**砌出塔基同旋轉平台。地台／支柱係帶深色孔嘅 beams，塔身中間係**大齒輪轉盤**（黃色輪轂＋深色軸心），砲塔就係裝喺齒輪上嘅機關頭；武器本身都係可見嘅機關（弩臂、炮管、風扇、雷達碟、線圈、針筒）。

### 5.1 六塔逐一（大圖 80×88）

| 塔 | BASE（下 50%） | TURRET（上 50%，齒輪／轉盤＋機關頭） | 頂部 landmark／剪影 | 場上動效建議 |
|----|----------------|-------------------------------------|----------------------|--------------|
| **弩臂塔**（箭，40 資） | `gMint` 孔梁地台 68×12＋3 個深色孔；兩條薄荷孔柱（x16／x55，各 2 孔）；`#c9f5e4` 橫梁 60×10；梁中 **紫齒輪** `#a48cec` r11＋金轂 `#ffd166`；右下側齒輪 `#ffd166` r6 | `#8fdfc2` 小梁 28×9；**C 弩臂**（深 8／珊瑚 `#ff8a80` 4.6）；弦 `#fff3da`；**木色箭桿** `#f7d9a8` 34×4.4＋珊瑚箭頭；尾羽 `#fff3da` | 雙柱＋C 弓弧＋橫箭（剪影：兩個直柱、半圓弓、水平箭） | 全炮塔（弩臂＋箭）圍梁中齒輪轉向；射擊時箭沿桿前衝、弦回彈，齒輪同步轉 15° |
| **齒輪炮塔**（砲，75 資） | `gLilac` 孔梁地台 68×13＋2 孔；4 粒紫插銷 `#a48cec` r3；**大齒輪** `#a48cec` r17（中心 (40,58)）＋金轂 r8 `#ffd166`＋深軸心 r2.8 | 齒輪上半露出當轉盤；**斜 24° 炮管** `#ff9a4d` 44×14（3 粒鉚釘）＋深炮口 r8＋`#ffb020` 內膛＋高光；珊瑚炮彈 `#ff8a80` r6.8 | 大齒輪＋斜炮口（剪影：圓齒盤＋斜粗管） | 開炮時大齒輪轉 10–15°；炮管後座 −2.5px 回彈；炮彈浮動 |
| **風扇冰塔**（冰，55 資） | `gSky` 孔梁地台 60×11＋2 孔；**氣缸**（圓角柱 28×30，`gSky`）＋兩條淺藍箍 `#bfe7fb`；左側小冰晶 `#dff4ff` | 天藍環 `#7cc4e8` cy46；活塞桿 `#dff4ff` 8×18；**圓風扇** r12 `#dff4ff`＋內圈虛線＋3 葉 `#5fb0d8`＋軸心深色 | 圓風扇＋側冰晶（剪影：圓盤＋三葉、旁一粒菱形） | 風扇頭高速自轉（≈90°/s，攻擊時加速）；活塞桿上下 1.5px；側冰晶微轉 |
| **雷達塔**（哨，50 資） | `gButter` 孔梁地台 56×10＋2 孔；**三腳架**：由 (40,50) 至左右腳 (22,78)/(58,78) 嘅金黃斜柱 `#ffd166`（深 7.5／黃 4）；頂關節 `#ffe08a` r5；紫環 `#a48cec` cy48 | `gButter` 眼盒 36×22＋大圓眼＋瞳；側鏡筒 `#ffd166`；**斜 −22° 雷達鍋** `#c3b2f2`（rx19 ry7 內圈 `#e6dcff` 軸心）；頂小燈天線 | 三腳架＋斜碟（剪影：A 字腳＋斜橢圓碟） | 雷達鍋左右掃描 ±20°（1.6s 來回）；偵隱時碟心閃；眼盒輕微跟目標轉 |
| **線圈塔**（電，85 資） | `gLilac` 孔梁地台 68×13＋3 孔；`#c3b2f2` 平台 36×16；金黃環 `#ffd95e` cy48 rx19；右下側齒輪 `#ffd166` r6.5 | `#c3b2f2` 柱 12×30；**雙圈線圈**（金黃 cy40、橙 `#ffb020` cy31）；**光球** `gOrb` r10＋高光；側閃電 `#ffb020` | 光球＋雙圈＋閃電（同方案 1 類似，但有孔梁地台＋側齒輪） | 側齒輪慢轉；線圈輪亮（交錯亮 0.3s）；光球呼吸；放電閃電跳 |
| **針筒塔**（毒，60 資） | `gGreen` 孔梁地台 56×11＋2 孔；中綠平台 `#8ad86a` 40×17（深描邊 2）；金環 `#ffd166` cy50 rx19 | 直筒針筒 `#e6fbd6` 24×36＋刻度線 `#8ad86a`；藥液 `gGreen` 20×13＋小泡；推桿 `#d8f8be`；**T 推柄** `#ffd166` 28×7；測管 `#8ad86a` 連去右側金閥 `#ffd166` r6.5；右側毒泡 | 直筒＋T 推柄（剪影：直筒、頂部一橫 T） | 攻擊時 T 推柄下壓 3px → 回彈；藥液面略降；毒泡由閥口冒出 |

**小圖 40×44 對應**（`w2-*`，在 sheet 內；未出戰檔）：
- arrow：孔梁地台＋雙孔柱＋横梁＋紫齒輪（r4.6）＋C 弓＋橫箭。
- cannon：孔梁地台＋大齒輪（cy29 r9.5，金轂）＋斜炮管＋炮口＋珊瑚彈。
- frost：孔梁地台＋氣缸＋藍環＋活塞桿＋圓風扇（r7.4、3 葉）＋側冰晶。
- watcher：孔梁地台＋A 字腳（金黃）＋紫環＋眼盒＋斜雷達碟（rotate −22）。
- tesla：孔梁地台＋紫平台＋金環＋柱＋線圈＋光球＋閃電＋側齒輪。
- venom：孔梁地台＋金環＋針筒筒身＋刻度＋推桿＋T 推柄＋毒泡。

**色盤（方案 2）**：同方案 1 同一組角色色碼；新增／重用嘅中性件：
- 孔（深色圓點）：`#4a3a52`（填充、無描邊）r 2.2–2.6（大圖）／r 2（小圖）。
- 齒輪：紫 `#a48cec`（砲、箭）／金黃 `#ffd166`／`#ffd95e`（轂、側齒輪）；軸心 `#4a3a52`。
- 金黃斜柱 `#ffd166`、活塞桿 `#dff4ff`、針筒筒身 `#e6fbd6`、刻度 `#8ad86a`、箭桿木色 `#f7d9a8`。
- 雷達碟 `#c3b2f2`／內圈 `#e6dcff`。

---

## 6. 對照表

| 軸 | 方案 1 凸粒積木塔 Brick Tower | 方案 2 積木機械塔 Technic Tower |
|----|------------------------------|--------------------------------|
| 概念 | 闊地台＋兩層凸粒方塊塔身＋金頸環＋細一號炮塔盒＋武器 | 孔梁地台＋支柱／三腳架＋大齒輪轉盤＋機關頭，武器＝可見機關 |
| 優點 | 最貼「塔」嘅三段剪影（闊底→身→頸→頭）；凸粒同拱門一眼認出係積木；同現有 Soft-Clay 最夾（少深色孔、少細碎件）；40×44 最乾淨 | 「轉」嘅概念最明顯（齒輪＋軸心就係 turntable）；機關感強、最原創；頂部 landmark 好有特色（風扇／碟／T 柄） |
| 成本 | 中：每塔 6–8 個元件，全部係矩形＋ellipse＋單一 landmark，Godot `_draw` 易分層 | 中高：每塔 10–14 個元件，孔、插銷、齒輪節點多，細尺寸要簡化；雙層（齒輪喺 base 頂／turret 底）交界要對位 |
| 風險 | 同 iter2 一樣用凸粒／方塊，若層級唔夠強會再被覺得「似屋仔」——靠闊地台＋頸環＋頂部武器拉開 | 40×44 下孔同齒輪易糊成一粒粒；深色孔＋粗描邊可能令場面變「噪」；同柔光黏土質地略有張力 |
| 原創性 | 中高：造型原創，但屬常見積木塔語彙 | 高：孔梁＋齒輪＋機關頭組合少見 |
| 同現有系統契合度 | 高：沿用 iter2 積木家族、原 defs 漸變、tbase；`art-*` 即插即用 | 中高：一樣可以用 `art-*` 接口，但色盤加入較多深色點同中性齒輪色，風格略偏工業 |
| 40×44 可讀性（預估） | 高：地台色塊＋頸環＋單一 landmark | 中高：landmark 好認，但地台細節（孔、柱）在 40px 會合併 |
| 動效可實現性 | 高：炮塔層獨立、樞軸＝頸環中心 | 高：樞軸＝齒輪中心；但部分塔（風扇、雷達碟）除公轉外有自轉子動效，成本＋少少 |
| 同 Raymond feedback 對應 | 最直接：「更似真正嘅塔－base＋turret」 | 都有 base＋turret，但「機械」多過「塔」 |

---

## 7. 推薦

**推薦方案 1：凸粒積木塔 Brick Tower（`brick-tower`）** → 已出 `mockups/01-battle-brick-tower.svg`。

理由：
1. 最直接回應「更似真正嘅塔－base＋turret」：闊地台→塔身→頸環→細一號炮塔盒，剪影就係一座塔，而唔係一盒積木上面擺嘢。
2. 保留 iter2 已獲認可嘅積木家族（凸粒、板縫、門拱、粉彩色），改動集中喺「層級同分界」，唔係推倒重來。
3. 40×44 最穩：每塔地台色塊＋一條頸環＋一個大 landmark，無細碎孔／齒輪。
4. 改用最中性嘅金／角色色頸環做「轉盤」，比齒輪更易喺細尺寸睇到轉動分界。

**幾時揀方案 2（Technic）**：如果 Raymond 想「機關／轉動」做主角、接受場面更工業更密（多深色孔同齒輪），或者想同其他 TD 嘅玩具塔明顯唔同——方案 2 嘅齒輪炮塔、風扇冰塔、雷達塔、針筒塔原創性最高。可以再出 `01-battle-technic-tower.svg`。

---

## 8. 實作規格（畀 production 用）

### 8.1 接口（維持現有結構，零改動外圍）
- 場上塔：維持 `tw-*` symbol／cell 畫法不變，只替換 6 個 `art-*` 造型（viewBox 0 0 40 44、放置 (16, 8)、w40 h44）。
- 卡牌 icon：6 個 `<use href="#art-*">` 自動跟隨，位置尺寸不變。
- 需要嘅新 palette 常數（建議加落現有 palette）：
  - `OUTLINE #4a3a52`（已有）；`SHADOW #b98d68` 35%（已有）。
  - 新增 flat：`#c9f5e4 #8fdfc2 #6fc7a8 #ff8a80 #ffd166 #ffd95e #ffb020 #ffb347 #ffc891 #ff9a4d #ffd3a2 #bfe7fb #dff4ff #7cc4e8 #5fb0d8 #ffd97a #ffe08a #fff1b8 #a48cec #c3b2f2 #8ad86a #7fd07a #d8f8be #b8f0a0 #e2b47a #fffaf0`。
  - 若 production 想少加色：可以用現有 `#a8e6cf #ff8a80 #ffd166 #9bd7f5 #c3b2f2 #8a74c0 #ffe08a #ffd166 #b8e986 #e6c9a6` 作 1:1 替換，色相唔變。

### 8.2 分層旋轉（Godot `_draw()`）
- 把每塔拆兩個繪圖函式：`_draw_base()`（地台、塔身、門／階、頸環底）＋ `_draw_turret()`（炮塔盒＋武器，畫喺頸環之後／上面）。
- 樞軸（72×72 格內座標）：小圖頸環中心 = art 放置 (16,8) ＋ (20, 24.5) = **(36, 32.5)**。大圖（80×88）= (40, 44–46)。
- 轉向：
  ```
  aim = atan2(target.y - pivot.y, target.x - pivot.x)      # 螢幕座標，x 右 y 下
  desired = clamp(wrapf(aim + PI/2, -PI, PI), -deg_to_rad(70), deg_to_rad(70))  # 圖形預設向上
  turret_rot = lerp_angle(turret_rot, desired, 1 - exp(-14 * delta))
  ```
  - 目標喺正左／左後時：`turret_rot < -70°` 被 clamp；可選擇水平鏡像（`draw_set_transform(pivot, 0, Vector2(-1,1))`）避免反角度。第一版可以唔鏡像，接受夾角。
  - 樞軸 transform：`draw_set_transform(pivot + recoil_offset, turret_rot, Vector2.ONE)`，畫完還原 `draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)`。
- 預設朝向：所有塔預設向「上」（圖形原樣），與 tbase 旗／影一致。
- 後座（攻擊）：`recoil_offset = -dir_turret * 2px * ease_out(t)`，t 0→1 用 0.06s 出去、0.14s 彈返；`dir_turret = Vector2(cos(turret_rot - PI/2), sin(turret_rot - PI/2))`（即砲口方向）；總時長 0.2s ≤ 最短攻擊間隔 0.7s（箭）。
- 各塔攻擊子動效（可選，第一版可只做後座＋轉向）：
  - 箭：箭頭前沖 3px→回；弓弦拉後 1.5px（以 `0.7s` 間隔計，攻擊瞬間 0.15s）。
  - 砲：炮口閃光 1 幀（0.08s）＋後座 2.5px＋炮彈微浮。
  - 冰：冰晶 scale 1.0→1.06→1.0（0.2s）＋命中目標冰環。
  - 哨：眼球轉向目標（`eye_offset = clamp(aim_dir * 2px)`）；偵隱中目標顯示時帽檐燈閃 0.2s。
  - 電：放電瞬間光球 scale 1.12、閃電折線 alpha 1→0（0.15s）；連鎖 target2 時頭快速扭向（0.1s）。
  - 毒：漏斗下壓 1px（0.1s）＋毒泡冒出（0.5s 淡出）。
- 空閒（idle）：所有塔炮塔靜止；可選呼吸（冰晶、光球）——但唔好郁 base。

### 8.3 Asset manifest（向量，無 raster；如需 PNG fallback）
| 資產 | 類型 | 尺寸 | 備註 |
|------|------|------|------|
| `art-arrow / art-cannon / art-frost / art-watcher / art-tesla / art-venom` | vector symbol（`_draw` 函式或 SVG symbol） | viewBox 40×44；格內 drawn at (16,8) | 場上＋卡牌共用；描邊 2.6 |
| `big-*`（對照表用，可唔入 production） | vector | 80×88 | 168×185 展示；描邊 2.2 |
| `tbase` | 共用底 | 72×72 | 照舊：影子、旗杆、旗、粉紅圈 |
| （fallback）`tower_<role>.png` | 可選 raster sprite sheet | 每格 40×44 × 5 旋轉角（−60/−30/0/+30/+60） | 若 `_draw` 分層暫做唔到，可先用 5 角預渲染 |
| （fallback 2）`tower_<role>_base.png`、`tower_<role>_turret.png` | 兩張圖 | 40×44 各一 | base 固定、turret 畫喺 transform 內 |

- 無新 FPS／動畫 frame 要求（全部即時 transform／tween）；idle 動效 ≤ 0.6s 週期，攻擊後座 ≤ 0.2s。

### 8.4 Fallback
1. 唔想改 `_draw` 分層：先出「靜態版」——炮塔預設角度（同對照表一樣），只保留命中／後座 tween 以外觀感；可讀性已達標（BASE／TURRET 分界清晰）。
2. 色盤暫唔加新色：用 §8.1 現有色 1:1 替換。
3. 40×44 太細：維持 `art-*` 40×44；如需再大少少，可改 `use` 到 44×48（(14,6)），但要同步改 tw-* 與卡牌位置——唔建議本輪做。

---

## 9. 驗收 checklist

- [ ] `00-redesign-sheet.svg` 開到：1600×900；2 行 × 6 欄；每格大塔高 170–200px（現 185）；每格有「TURRET」／「BASE」標註線、紫色雙頭旋轉弧箭、72×72 場上 sample、塔名／角色／BASE／TURRET 文字。
- [ ] 純 SVG、無外部資源（無 `<image>`／`foreignObject`／http 連結，除 xmlns）；font-family 為 `Noto Sans TC, sans-serif`。
- [ ] 6 個大塔：每座都睇到「闊地台 → 塔身 → 頸環 → 細炮塔盒 → 武器」至少 4 層；頸環係一條橫 ellipse；武器明顯喺頸環之上。
- [ ] 6 塔色碼：箭＝薄荷＋珊瑚、砲＝薰衣草＋橙、冰＝天藍、哨＝牛油＋紫、電＝紫＋蛋黃、毒＝綠；描邊 `#4a3a52`；陰影 `#b98d68` 低透明。
- [ ] 剪影測試：將 sheet 六個大塔（或場上六個小塔）全部填黑，仍可憑頂部 landmark 分辨 6 塔（弓弧＋箭／斜炮口／菱形晶／帽檐圓眼／光球閃電／漏斗瓶）。
- [ ] 場上 72×72 sample：塔置中、唔壓到格邊、地台同 tbase 影子對齊；40×44 仍分得出 BASE（地台色塊）同 TURRET（頸環上嘅武器）。
- [ ] `01-battle-brick-tower.svg`：1600×900；同 `01-soft-clay-toy.svg` 比較，除 6 個 `art-*`（連 tw-*／卡牌 icon）外，UI、場景、怪物、基地、文字、佈局一致（可用 diff 只集中喺 art 定義區）。
- [ ] 對照表同實機：比較兩者 6 塔外形一致（大圖係小圖嘅「詳細版」，唔係另一個設計）。
- [ ] 實作後截圖：場上 25 座塔全部可辨；卡牌 6 個 icon 清楚；縮到 50% 縮放仍分得出角色。
- [ ] 動效（若做）：base 完全唔郁；turret 圍頸環中心轉向目標（誤差 ≤ 5°）；攻擊後座 ≤ 0.2s 並回位；射向左方無穿幫（clamp ±70° 或鏡像）。

---

## 10. 未解問題／風險

1. **小 LOD 比例**：40×44 下 BASE 約 43%、TURRET 約 56%，略低於「base 下 50–60%」嘅下限（大圖 80×88 約 48%／49%，接近規格）。原因係細尺寸要保住 landmark。如需嚴格 ≥50%：可將頸環下移 1.5–2px（小圖 cy 24.5→26，大圖 44→46），但武器高度會少 1–2px，需再對照。等確認。
2. **左／後方目標**：炮塔 art 係 3/4 正視圖，旋轉 ±70° 以外（目標喺塔後）要 clamp 或水平鏡像二選一；鏡像會令非對稱零件（炮管斜向、毒泡、閃電）左右反轉——可接受但要在實機試。
3. **tbase 旗杆重疊**：場上 tbase 嘅旗（x12–26, y23–33）同 art 左緣（x16–26, y22–33）有少少重疊；iter2 已係咁，睇落係旗喺塔側。若覺得阻，可將 art 右移 2px 或改旗位置（要同步改 tw-*，本輪未做）。
4. **箭／哨拱門位置**：小圖 40×44 嘅拱門簡化成色塊（省略），大圖有拱門；如 production 要大小一致，可加回 1 個細拱（2px 高），需試。
5. **方案 2 未出戰檔**：如一輪後想睇 Technic 實機效果，需另出 `01-battle-technic-tower.svg`（可以同接口直接換 `art-*`）。
6. **視覺語氣**：方案 1 仲有「盒」嘅感覺（炮塔盒），但已用頸環＋武器拉開；如 Raymond 仍覺「唔夠塔」，下一輪可將塔身改為上窄下闊嘅梯形（像燈塔），或加高塔身至 3 層。
7. **參考資料**：連結嚟自 iter1，本輪未重新上網查證；如要即時來源，需另做 WebSearch。

---

## Sources
- [Shape Language and Silhouette Testing（LihFolk Vault）](https://github.com/lihfolk-cy/v2-vault/blob/43ba05dbad93e9ff4e4b06633d10260ca59f0602/LihFolk%20Vault%20V2/55%20Modelling%20Nuance%20and%20Readability/Shape%20Language%20and%20Silhouette%20Testing.md)
- [character-design patterns（omer-metin / skills-for-antigravity）](https://github.com/omer-metin/skills-for-antigravity/blob/main/skills/character-design/references/patterns.md)
- [Roblox character design（skillhub）](https://skillhub.360.com/skills/rodesignerai/roblox-skills/roblox-character-design)
- [Room Invasion TD（Razer deals）](https://deals.razer.com/games/room-invasion-td)
- [Colorful block tower（StockCake）](https://stockcake.com/i/colorful-block-tower_3845265_1795872)
- [Playful pastel toys（StockCake）](https://stockcake.com/i/playful-pastel-toys_3731302_1742377)
