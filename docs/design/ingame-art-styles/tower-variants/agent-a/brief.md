# Design Brief — 局內塔造型風格探索（Agent A：生活／自然／童趣）

- 日期：2026-12-29
- 專案：line-tower-wars
- 類型：美術（局內塔造型探索）
- 問題／目標：Raymond 睇過 6 個局內畫風 mockup 後揀咗「01 柔光黏土玩具 Soft-Clay Toy」，原話：「這個 UI 及場景／怪物風格非常好，不過塔的風格我想睇多幾款」。今次只探索**塔嘅造型風格**，要俾佢睇多幾款唔同嘅塔語彙。
- 使用者／情境：對局中 1600×900 戰場，每格 72×72，塔以約 40×44px 顯示；底欄手牌用同一張 40×44 插畫。玩家要一眼分到 6 種塔（箭／砲／冰／哨／電／毒）。
- 現狀（相關檔案／截圖）：
  - 選中基準：`docs/design/ingame-art-styles/previews/b-01-soft-clay-toy.png`
  - 原 SVG：`docs/design/ingame-art-styles/agent-b/mockups/01-soft-clay-toy.svg`（6 個 `<symbol id="art-*">` 40×44 同時用於戰場 `tw-*` 同手牌）
  - 色盤／材質規格：`docs/design/ingame-art-styles/agent-b/design-pack.md`
  - 6 塔定位：`scripts/game_data.gd` 約 line 371–406（箭＝單體平價／砲＝範圍重炮／冰＝減速／哨＝偵隱／電＝連鎖閃電／毒＝中毒持續傷害）
- 限制（不可改）：
  - UI、場景（棋盤／路線／傳送門）、怪物、基地、配色、材質、版面全部沿用 01 柔光黏土玩具，只換塔。
  - 每款塔仍以 `art-*` 40×44 + `tw-*` 72×72 + `tbase`（柔影、陣營圈、旗）結構交付；粗圓描邊 `#4a3a52`、暖色、柔陰影、Q 版。
  - 純 SVG primitives；`<image>`／`foreignObject`／外部 CSS／外部字都唔用；字體 Noto Sans TC。
  - 原創：只借鑒風格原則，唔抄商業素材、角色、名字。
- 成功標準（可驗收）：
  1. 4 個方向明顯唔同（剪影語言唔同，唔係換色）。
  2. 每個方向 6 種塔喺 40×44（場上 72×72）都一眼分得出，靠剪影／頂部主體／招牌道具。
  3. 4 個方向放在 01 嘅 UI／場景／怪物旁都屬於同一個 Soft-Clay Toy 世界。
  4. 對照表 `00-compare-sheet.svg` 一頁睇晒 4×6；推薦方向有完整 1600×900 戰鬥 mockup。
  5. SVG 結構完整、可被 XML parser 讀入、無外部資源。
- 參考／偏好：Raymond taste.md（3/4 俯視、左上暖光、厚實剪影、Q 版大頭、原創優先）；見 design-pack 參考研究。
- 範圍：
  - In：4 個方向（動物小屋／甜點烘焙／盆栽花園／疊疊積木）、6 塔造型、剪影／材質／色盤、可讀性、待機／攻擊動效建議、推薦方向完整戰鬥 mockup。
  - Out：唔做寫 code、唔改 UI／場景／怪物／基地、唔做另一個 agent 負責嘅太空／魔法／浴室／發條機械方向；唔做 Lv 外觀或升星素材（只提建議）。
