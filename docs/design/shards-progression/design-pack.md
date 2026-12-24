# Design Pack — 碎片解鎖、5★ 升星、塔卡分級、局內 Lv5 同確認小窗（shards-progression）

> 版本：**v2（2026-12-23）** — 對應 v0.6.0 現有 code；未有實作。本 pack 係唯一 source of truth，由三個檔組成（同一 folder）：
> - **`design-pack.md`**（本檔）：摘要、假設、方向、數據模型、經濟／成本、growth curve、API、Q 表、下一步
> - `ui-spec-v2.md`：UI 幾何（詳情／解鎖確認／升星確認／規則）、流程、edge cases、checklist、文件對齊
> - `effects-lv3-lv5.md`：32 卡 Lv3／Lv5 特殊效果表、傷害 pipeline、新 fields、simulation 對照、測試
> brief：`brief.md`；相關：`collection-redesign/`、`deck-presets/`（由另一 agent 維護，見 `ui-spec-v2.md` §5.11）

**修訂記錄**

| 版本 | 日期 | 變更 |
|---|---|---|
| v1 | 2026-12-23 | 初稿：方向 A、成本表、收藏 UI、升星確認窗。當時暫定：塔＝銅級、解鎖即時、5★ 只加數值。Q1–Q13 未決。 |
| **v2** | 2026-12-23 | 按 Raymond 決定：① **塔按強度分五階**（§5.2.1.1；刪「塔＝銅級」）；② **解鎖要確認小窗**（`ui-spec-v2.md` §5.3.7）；③ **加局內 Lv5**（5★ 解鎖）、**Lv3 同 Lv5 各有特殊效果**（§5.2.2.1、`effects-lv3-lv5.md`）；④ 加 **initial growth curve**（§5.2.8）；⑤ Q1–Q11／V9／V11 已決，更新 §7；⑥ 清走「塔＝銅級／解鎖即時／5★ 只加數值／4★→5★ 無等級行」矛盾字句；⑦ 加 §5.11 文件對齊。 |

---

## 0. 摘要同推薦

**一句話**：現有「複製 copies」1:1 改名「原始碎片」；**32 張卡（12 塔＋20 怪）每張有自己五階 tier**，決定解鎖成本、升星成本、萬能碎片階級；新檔只解鎖默認 12 張；最高 5★；1–2★ 局內 Lv3、3–4★ Lv4、**5★ Lv5**，Lv3／Lv5 各有特殊效果；5★ 後碎片 1:1 轉同階萬能（只可升星、唔可解鎖、只可升同階）；**解鎖同升星都要確認小窗**。

**推薦方向**：A「統一碎片 + 同階萬能」（§3；v2 無變，Raymond 已確認）。

| 項目 | 值 |
|---|---|
| 塔 tier | 木 arrow｜銅 frost, watcher, venom, flame｜銀 cannon, tesla, armorBreaker｜金 sniper, vault, twin｜鑽 amplifier |
| 解鎖成本 U | 木 5／銅 5／銀 4／金 3／鑽 2（塔、怪按自己 tier） |
| 升星成本（到 N★） | B × (N−1)：2★=B、3★=2B、4★=3B、5★=4B；B：木 10／銅 10／銀 8／金 6／鑽 4 |
| 每星倍率 | 1★ 1.00／2★ 1.15／3★ 1.30／4★ 1.45／5★ 1.60（塔傷、塔血、怪血、怪盾） |
| 局內最高 Lv | 1–2★ Lv3；3–4★ Lv4；**5★ Lv5** |
| Lv3／Lv5 效果 | 32 卡每張各一（Lv5 取代 Lv3，非疊加）；Lv4 只加數值 |
| 局內升級成本倍率 | 塔 2/3/4/5 級：1.8／2.6／3.4／**4.2**；怪：1.5／2.2／3.0／**3.9** |
| Lv5 數值 mods | 塔 damage 3.7／hp 3.0／range 1.2；怪 hp 2.7／armor 4／speed 1.20 |
| 寶箱 | 每場 1 箱 × 3 抽；每抽 +1 碎片；權重不變（塔 25；木 45／銅 27／銀 16／金 9／鑽 3；總 700）；永遠全 32 張 |
| 滿星轉化 | 1:1 轉同階萬能（塔轉自己 tier，例 arrow→木、amplifier→鑽） |
| 混合支付 | 原始先、萬能補尾；萬能限升星、限同階、唔可解鎖 |
| 解鎖方式 | 撳「解鎖」→ **解鎖確認小窗** → 確認先扣（ui-spec-v2 §5.3） |
| 舊存檔 | v2→v3；32 張全 unlocked，stars 1–3 保留，copies→shards；舊 3★ = 新 3★ |
| 成長曲線 | 新檔全 32 張 5★：共需 2,547 碎片；瓶頸鑽階 1,324 箱 ≈ 110.3 h（@5 分鐘／場，4–6 分鐘 = 88.3–132.4 h）；解鎖全 20 張 ≈ 64 箱 ≈ 5.3 h（§5.2.8） |

**最重要 3 點**
1. **統一 tier 規則**：`card_tier(cid)` 對全部 32 張有值；成本、萬能階級、階級顯示、碎片色全部跟同一 tier，冇「塔＝銅級」特例。`card_kind_color`（塔藍 `#4c8fd6`／怪 tier 色）只用於卡面 icon 光環；階級相關元素用 `tier_color(card_tier(cid))`。
2. **消費一律確認**：升星同解鎖都用 520×444 確認小窗；state `star_confirm_card_id`／`unlock_confirm_card_id` 互斥、最高 input 優先（`ui-spec-v2.md`）。
3. **局內成長兩層**：星級（永久倍率）＋局內等級（金錢）；3★ 解 Lv4（數值）、5★ 解 Lv5（數值＋新效果）；Lv3 效果 1★ 都升得到，AI（星 1）上限 Lv3 亦有 Lv3 效果。

**對其他文件嘅影響（2026-12-23 已對齊）**
- `collection-redesign/design-pack-v2-changes.md` 已更新：刪「塔＝銅級／解鎖即時無確認／5★ 只加數值」；塔五階表、Lv3／Lv5 效果行、解鎖＋升星兩款確認窗、5-node 星軌、rules modal 六段全部跟齊（見 `ui-spec-v2.md` §11）。
- `deck-presets/design-pack.md` 已更新：helper 正名 `meta.is_unlocked(cid)`、preset 只可包含已解鎖卡、共用 profile v3（inventory＋presets）、「使用中」＝內容相等、v1 唔改名／唔攔截未儲存改動。
- `collection-redesign/design-pack.md`（v1）係歷史基礎文件；衝突以 `design-pack-v2-changes.md`＋`ui-spec-v2.md` 為準。

---

## 1. 現狀、已決同假設

**v0.6.0 現狀（code 核實）**：copies 邏輯、`MAX_STARS := 3`、`STAR_STAT_MULTIPLIER {1:1.0,2:1.15,3:1.3}`、`STAR_COPY_COST {2:10,3:20}`（怪用 `TIERS[t]["star_copies"]`）；`max_level_for_star(star)` = 3★→4 否則 3；`TOWER_LEVEL_MODS`／`MONSTER_LEVEL_MODS` 只有 1–4；`TOWER_UPGRADE_COST_MULT {2:1.8,3:2.6,4:3.4}`、`MONSTER_UPGRADE_COST_MULT {2:1.5,3:2.2,4:3.0}`；`card_tier(cid)` 只支援怪（塔回 `""`）；`profile.json` v2；收藏頁無「未解鎖」狀態、無 universal、升星即時扣、無確認窗（v1 已列；`main.gd` 詳情幾何見 `ui-spec-v2.md`）。

**Raymond 已決（2026-12-23，取代 v1 假設）**

| Q | 決定 | 落點 |
|---|---|---|
| Q1 | 新檔 starter 12 = `DEFAULT_TOWER_DECK + DEFAULT_MONSTER_DECK`；其餘 20 locked | §5.1.2 |
| Q2 | 塔卡按強度分五階；tier 唔改寶箱權重（維持每張塔 25、怪 tier 權重） | §5.2.1.1 |
| Q3 | 解鎖卡要確認小窗（卡名、階級、成本、確認／取消；Enter/Space 確認、Esc 取消；獨立 input 優先、與詳情／升星互斥） | ui-spec-v2 §5.3 |
| Q4 | 4★／5★ 成本先照 30／40；加 initial growth curve，常數可調，playtest 校準 | §5.2.8 |
| Q5 | 加局內 Lv5：3★ 解 Lv4、5★ 解 Lv5（1–2★ Lv3、3–4★ Lv4、5★ Lv5）；Lv3 同 Lv5 都有特殊效果（32 卡表） | §5.2.2.1、effects-lv3-lv5.md |
| Q8 | 滿星轉化 1:1 | §5.2.4 |
| Q9 | 全 32 張池、現有權重不變（之後可調） | §5.2.3 |
| Q10 | locked 詳情顯示灰色 1★ 基礎屬性 | ui-spec-v2 §4.2 |
| V9 | `★ 可升星` filter 包括靠萬能補足（用 `meta.can_star_up`） | ui-spec-v2 §3 |
| V11 | 規則 modal 680×700 一頁過 | ui-spec-v2 §6 |

**本 pack 提案、仍屬假設（playtest 校準）**：A1 塔 tier 分配（§5.2.1.1）；A2 塔權重維持 25 嘅後果（高階塔較快滿，lever 見 §5.2.8）；A3 Lv5 mods 同成本倍率 4.2／3.9；A4 32 卡效果數值同 Phase 範圍（effects-lv3-lv5.md）；A5 4★／5★ 照 3B／4B；A6 解鎖窗細節（沿用升星窗幾何、Space 亦確認、scrim 取消、無快捷鍵開窗）。

**約束**：原創、無新 dependency、無 bitmap；1600×900；`_draw()` 向量 UI + Noto Sans TC；只改 `GameData`／`GameMeta`／`Simulation`／`main.gd`／`ai.gd`（如需要）；費用變動只可有利舊玩家。

---

## 2. 參考案例

沿用 v1 已記錄來源（全部「搜尋摘要；未逐頁 WebFetch」）：Clash Royale（卡牌稀有度、複製升級）、Royal Kingdom（碎片／拼圖式收集）、WWE Champions（同階材料）、Angry Birds Match（同類素材轉換）、中文策略文章（碎片養成節奏）。

**v2 新增參考**：2026-12-23 試過兩次 WebSearch（Bloons TD 6 升級路里程碑、TD 卡牌稀有度成本），工具回 `Stream closed`，**上唔到網**。以下屬**內部知識、未查證**，只作 pattern、唔作數據來源：
- Bloons TD 6：每塔 3 條升級路，高階（tier 3–5）升級係質變能力而唔係純數值；對應本 pack「Lv3 小效果、Lv5 大效果、Lv4 過渡數值」。
- 卡牌遊戲常見「稀有度越高、單張成本越低／掉落越低」；本 pack 選咗「成本按 tier 遞減、掉落不變」（§5.2.1.1），後果同 lever 已寫明。

---

## 3. 方向比較（v2 無變）

| 方向 | 概念 | 結論 |
|---|---|---|
| **A（推薦）** | 統一碎片（每卡碎片）＋同階萬能碎片（只補升星）＋按 tier 成本 | Raymond 已確認；v2 全文按 A |
| B | 純碎片，冇萬能 | 否決：滿星後抽到變廢物、長尾太差 |
| C | 雙貨幣（通用碎片＋專屬碎片） | 否決：多一層貨幣、UI 混亂、同 A 差唔多效果 |

---

## 4. 子決定表（v2 更新）

| 題目 | 決定 |
|---|---|
| 滿星轉化 | 1:1（Q8） |
| 混合支付 | 原始先、萬能補尾（唔可反過嚟） |
| 滿星剩餘碎片 | 升到 5★ 時剩餘原始碎片 1:1 轉同階萬能 |
| 5★ 後再抽到 | `+1` 同階萬能（`{階}萬能 +1`） |
| 解鎖方式 | 撳 → **解鎖確認小窗** → 確認先扣（Q3）；取消唔扣 |
| 解鎖後碎片 | 餘數保留（照做 2★ 進度） |
| 卡池 | 永遠全 32 張；權重不變（Q9） |
| 塔階級 | 每張塔有自己 tier（Q2；§5.2.1.1）；塔 5★ 轉自己 tier 萬能 |
| Lv4 解鎖 | 3★ 解鎖 Lv4（照舊） |
| Lv5 解鎖 | 5★ 解鎖 Lv5（Q5） |
| Lv3／Lv5 效果 | 每張卡各一個（Q5）；Lv5 取代 Lv3；Lv4 無 |
| 局內升級成本 | 到 Lv5 用新倍率（塔 4.2／怪 3.9） |
| 4★／5★ 成本 | 先照 3B／4B（Q4）；levers §5.2.8 |
| 新變數命名 | 正式 helper：`meta.is_unlocked(cid)`；`card_tier(cid)` 通用；`level_effect(cid, level)`；state `unlock_confirm_card_id` |

---

## 5.1 數據模型

**5.1.1 存檔 v3（`profile.json`）**：`PROFILE_VERSION := 3`；top-level `{version, inventory:{version, cards, chests, universal_shards}, deck, tutorial_seen, muted}`；每卡 `{unlocked: bool, stars: int, shards: int}`；`universal_shards: {wood, bronze, silver, gold, diamond}`（5 個 int key，缺當 0）。`normalize_inventory()` 補齊、clamp（stars 1..5；unlocked=false → stars 1、shards 照留；universal ≥ 0）。tier 係 code data，唔入存檔。

**5.1.2 Starter**：`STARTER_CARD_IDS := DEFAULT_TOWER_DECK + DEFAULT_MONSTER_DECK` = 塔 arrow, cannon, frost, watcher, tesla, venom；怪 grunt, runner, mossling, shield, shade, ram（12 張，1★、0 碎片、unlocked=true）；其餘 20 張 unlocked=false、stars=1、shards=0。Starter 塔分佈：木 1（arrow）／銅 3（frost, watcher, venom）／銀 2（cannon, tesla）；locked 塔：銅 1（flame）／銀 1（armorBreaker）／金 3（sniper, vault, twin）／鑽 1（amplifier）。

**5.1.3 Migration v2→v3**：`cards` 全部 `unlocked=true`；舊 `copies` → `shards`；舊 `stars` 1–3 保留；`universal_shards` 全 0。`inventory.version` 更新；保留 `.tmp`→`.bak` 原子寫入。未解鎖卡唔存在於 v2，所以 migration 唔需要決定 unlocked 值。

**5.1.4 Invariant**：`unlocked=false ⇒ stars == 1`；`stars ∈ 1..5`；`shards ≥ 0`；`universal[tier] ≥ 0`；`5★ 後 shards` 只會係 0（抽到即時轉萬能）或「升星時剩餘」已轉走（→ 0）；`unlock_confirm_card_id != "" ⇒ star_confirm_card_id == ""`（反之亦然）；`unlocked=true ⇒ card id ∈ ALL_CARD_IDS`；deck 只可包含 unlocked 卡。

---

## 5.2 經濟、成本、Lv5、growth curve

**5.2.1 成本表（按卡自己 tier）**

| tier | B | U | 2★ | 3★ | 4★ | 5★ | 1→5★ 總 | 解鎖+1→5★ |
|---|---|---|---|---|---|---|---|---|
| 木 | 10 | 5 | 10 | 20 | 30 | 40 | 100 | 105 |
| 銅 | 10 | 5 | 10 | 20 | 30 | 40 | 100 | 105 |
| 銀 | 8 | 4 | 8 | 16 | 24 | 32 | 80 | 84 |
| 金 | 6 | 3 | 6 | 12 | 18 | 24 | 60 | 63 |
| 鑽 | 4 | 2 | 4 | 8 | 12 | 16 | 40 | 42 |

- 公式：`star_shard_cost(cid, target) = B × (target − 1)`；`card_unlock_cost(cid) = U`；`B = TIERS[card_tier(cid)]["star_shards_step"]`、`U = TIERS[card_tier(cid)]["unlock_cost"]`（tier 表唯一來源）。
- 塔、怪共用同一表（按自己 tier）。刪除 `TOWER_STAR_SHARD_BASE`／`TOWER_UNLOCK_COST`／`TOWER_SHARD_TIER`。
- 舊 2★／3★ 成本：木／銅卡（含 arrow＋4 張銅塔）不變 10／20；銀／金／鑽卡（塔同怪）2★→3★ 由 20 變 16／12／8（更平，舊玩家有利）。

**5.2.1.1 12 塔 tier 提案（Q2）** — 分佈 木 1／銅 4／銀 3／金 3／鑽 1

| 塔（id） | tier | 造價 | 傷／間隔 | 單體 DPS | 特殊 | Starter | 理由 |
|---|---|---|---|---|---|---|---|
| arrow 箭塔 | 木 | 40 | 11／0.7s | 15.7 | first、對空 | ✅ | 最平、最通用、最早用到；木級基準 |
| frost 冰塔 | 銅 | 55 | 6／1.0s | 6.0 | slow 40%／1.6s、對空 | ✅ | 平價控場工具塔 |
| watcher 哨塔 | 銅 | 50 | 6／0.8s | 7.5 | detection 3.0、對空 | ✅ | 反隱工具，場合性 |
| venom 毒塔 | 銅 | 60 | 5／1.0s | 5＋DoT | poison 5/s×3s、只地 | ✅ | 平價 DoT 支援 |
| flame 火塔 | 銅 | 70 | 4／0.6s | 6.7 AoE | aoe、只地、射程 2.2 | ❌ | 入門 AoE，射程短 |
| cannon 加農炮 | 銀 | 75 | 30／1.8s | 16.7 | splash 1.2、只地 | ✅ | 中期地面 AoE 主力 |
| tesla 電塔 | 銀 | 85 | 16／1.1s | 14.5 連鎖 | chain 2、對空 | ✅ | 中價多目標清群 |
| armorBreaker 破甲塔 | 銀 | 70 | — | — | shred 4／r3.0、只地 | ❌ | 反甲支援，場合性 |
| sniper 狙擊塔 | 金 | 90 | 55／2.2s | 25.0 | 射程 5.5、strongest、對空 | ❌ | 高價遠程點殺、最高單發 |
| vault 金庫 | 金 | 75 | — | — | income +5／每級 +2 | ❌ | 經濟引擎、長期收益最高 |
| twin 雙管塔 | 金 | 90 | 9／0.6s ×2 | 30.0 | targets 2、對空 | ❌ | 高價高 DPS 後期主力 |
| amplifier 增幅塔 | 鑽 | 75 | — | — | 攻速光環 +20%／r2.5 | ❌ | 唯一乘算光環、最強支援 |

**實作**：`TOWERS[t]["tier"]`；`card_tier(cid) = TOWERS.has(cid) ? TOWERS[cid]["tier"] : monster_tier(cid)`（所有 32 張有值）；`card_shard_tier` = alias。`chest_weight(cid)` 不變（塔 25）。**後果**：塔 tier 唔改權重 → 鑽塔 amplifier 1★→5★ 只需 16 碎片（~149 箱）比木塔 arrow 40（~373 箱）快（Q2＋Q9 直接後果，接受）。如 playtest 想平衡：lever（a）per-tower weight 按 tier（例 木35／銅30／銀25／金18／鑽12；塔總 296、全池 696）；（b）per-tier 塔成本表。只改 `GameData`。視覺：`tier_color(card_tier(cid))` 用於階級 chip、碎片 token、萬能文字、5★ 轉化、確認窗 accent、規則表；卡面 icon 光環仍 `card_kind_color`。

**5.2.2 星級倍率同局內最高 Lv**

| 星 | 1★ | 2★ | 3★ | 4★ | 5★ |
|---|---|---|---|---|---|
| 倍率 | 1.00 | 1.15 | 1.30 | 1.45 | 1.60 |
| 局內最高 Lv | 3 | 3 | 4 | 4 | **5** |

`STAR_STAT_MULTIPLIER := {1:1.0, 2:1.15, 3:1.3, 4:1.45, 5:1.6}`。覆蓋：塔傷害（`tower_damage_of`）、塔血（`tower_max_hp_of`）、怪血（`monster_max_hp_of`）、怪盾（`spawn_monster_at` max_shield）。`max_level_for_star(star)`：`star >= 5 → MAX_LEVEL (5)`；`star >= 3 → 4`；否則 3（常數 `LEVEL4_STAR := 3`、`LEVEL5_STAR := 5`；取代 `MAX_LEVEL_STAR`）。例：arrow 5★ 傷害 11×1.6=17.6、血 round(160×1.6)=256；titan 5★ 血 2,240。

**5.2.2.1 局內 Lv5：數值、成本、提示（Q5）**

| 局內 Lv | 星級要求 | 塔 dmg | 塔 hp | 塔 range | 怪 hp | 怪 armor | 怪 speed | 塔升級乘數 | 怪升級乘數 | 特殊效果 |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 1★ | 1.0 | 1.0 | 0 | 1.0 | 0 | 1.0 | — | — | — |
| 2 | 1★ | 1.6 | 1.5 | 0.3 | 1.35 | 1 | 1.05 | 1.8 | 1.5 | — |
| 3 | 1★ | 2.3 | 2.0 | 0.6 | 1.75 | 2 | 1.10 | 2.6 | 2.2 | **Lv3 效果** |
| 4 | 3★ | 3.0 | 2.5 | 0.9 | 2.2 | 3 | 1.15 | 3.4 | 3.0 | —（只數值） |
| 5 | 5★ | **3.7** | **3.0** | **1.2** | **2.7** | **4** | **1.20** | **4.2** | **3.9** | **Lv5 效果** |

- 成本公式不變：`tower_upgrade_cost(def, target) = round(def["cost"] × TOWER_UPGRADE_COST_MULT[target])`；`monster_upgrade_cost(type, target) = round(monster_total_cost(type) × MONSTER_UPGRADE_COST_MULT[target])`；target 唔在 dict → −1。加 `[5]` entry 即可；Lv4 不變。
- 塔 Lv4／Lv5（`round(cost×3.4)`／`round(cost×4.2)`）：arrow 136／168；cannon 255／315；frost 187／231；watcher 170／210；tesla 289／357；venom 204／252；sniper 306／378；flame 238／294；amplifier 255／315；armorBreaker 238／294；vault 255／315；twin 306／378。
- 怪 Lv4／Lv5（`round(total×3.0)`／`round(total×3.9)`）：swarm 108／140；grunt 150／195；runner 144／187；mossling 135／176；bat 156／203；shield 168／218；shade 180／234；brute 144／187；bomber 240／312；berserker 225／293；healer 234／304；ram 252／328；splitter 288／374；gargoyle 270／351；colossus 300／390；warlord 330／429；assassin 420／546；immortal 390／507；dragon 450／585；titan 480／624。
- 例（5★＋Lv5）：arrow 傷 11×3.7×1.6 = 65.12；血 round(160×3.0×1.6)=768；射程 3.5+1.2=4.7。grunt 血 round(40×2.7×1.6)=173；護甲 4；移速 1.4×1.20×1.15 ≈ 1.93。
- AI：星 1 → `max_level_for_star(1)=3` → AI 升到 Lv3（有 Lv3 效果、冇 Lv4／Lv5）；`ai.gd` 不限改（上限本身 3）。`tower_tip` 嘅「局內最高 Lv%d」同 `monster_tip` 嘅「局內 Lv%d／%d（已滿級）」自動跟新 helper。

**5.2.3 寶箱**：不變（`CHESTS_PER_MATCH:=1`、`CARDS_PER_CHEST:=3`；權重 塔 25、木 45／銅 27／銀 16／金 9／鑽 3；總 700；池 = `ALL_CARD_IDS`，唔再因 `stars < MAX_STARS` 縮池）；`pick_weighted` 唔變；reveal 每抽回 `{card_id, kind: "shard"|"universal", tier, amount:1, stars, univ_amount}`。塔權重唔按 tier 加權（Q9）。

**5.2.4 滿星轉化**：5★ 卡再抽到 → `universal_shards[card_tier(cid)] += 1`；升到 5★ 時剩餘 `shards` 1:1 轉同階萬能、`shards = 0`。塔轉自己 tier（arrow→木、amplifier→鑽）。

**5.2.5 混合支付**：`split_payment(cid, cost)`：`use_orig = min(shards, cost)`、`need = cost − use_orig`、`use_univ = min(universal[tier], need)`；`can_pay = use_orig + use_univ == cost`；扣款先 `shards -= use_orig`、`universal[tier] -= use_univ`（`star_up` 內）。解鎖唔用萬能（`can_unlock` 只看 `shards ≥ U`）。

**5.2.6 文案（例）**：5★ 卡面右字 `{階}萬能 +1`（例 arrow `木萬能 +1`、amplifier `鑽萬能 +1`）；詳情滿星 `已滿星 5★（最高）· 重複碎片 → {階}萬能碎片`；詳情進度「碎片 {x}／{C}」「碎片不足（仲差 {d}）」「可用{階}萬能 {u}」；解鎖確認「原始碎片（{階}）−{U} 剩 {after}」。

**5.2.7 舊 3★ 對應**：舊 3★ = 新 3★（保留；Lv4 不變；新 5★ 先有 Lv5＋效果）；舊 2★ = 2★；舊 1★ = 1★。舊檔全部 32 張 unlocked。舊 3★ 帶 copies 者：copies 入 `shards`，可照新規則升 4★／5★（成本 3B／4B）；唔會倒退。

**5.2.8 Initial growth curve 模型（Q4；期望值，常數可調）**

假設：每場對戰（勝負都計）1 箱；每箱 3 抽；每抽 +1 碎片；全 32 池、權重固定；新檔 12 張 starter 已解鎖 1★、0 碎片；唔計活動／教學送箱；場長 4–6 分鐘（基準 5 分鐘；@4／@6 = 基準 ±20%）；期望值模型（i.i.d. 抽樣；單卡分佈右偏，真實中位數會低過平均）；tier 內 5★ 溢出轉同階萬能 → tier 層面總量守恆（解鎖唔可用萬能，所以「未解鎖解鎖」部分冇捷徑）。

每箱每卡期望碎片 = weight/700×3：塔 0.1071；怪 木 0.1929／銅 0.1157／銀 0.0686／金 0.0386／鑽 0.0129。

**新檔分佈**：starter 12 張 = 木 4（arrow + 3 木怪）／銅 5（frost、watcher、venom + 2 銅怪）／銀 3（cannon、tesla + 1 銀怪）；locked 20 張 = 木 1／銅 3／銀 4／金 7／鑽 5。新檔需碎片 = starter `10B` ＋ locked `(U + 10B)`。

| tier | 卡數（塔／怪） | 權重 | 每箱期望 | 新檔全 5★ 需碎片 | 理想箱數 | @5 分鐘 |
|---|---|---|---|---|---|---|
| 木 | 5（1／4） | 205 | 0.879 | 505 | 575 | 47.9 h |
| 銅 | 8（4／4） | 208 | 0.891 | 815 | 914 | 76.2 h |
| 銀 | 7（3／4） | 139 | 0.596 | 576 | 967 | 80.6 h |
| 金 | 7（3／4） | 111 | 0.476 | 441 | 927 | 77.3 h |
| 鑽 | 5（1／4） | 37 | 0.159 | 210 | **1,324** | **110.3 h** |
| 合計 | 32（12／20） | 700 | 3.000 | **2,547** | 瓶頸 1,324（總量 849） | **110.3 h（4–6 分鐘：88.3–132.4 h）** |

（新檔需碎片：木 505 = starter 4×100 + locked 1×105；銅 815 = 5×100 + 3×105；銀 576 = 3×80 + 4×84；金 441 = 7×63；鑽 210 = 5×42。舊檔全部已解鎖，1★→5★ 共 2,480 = 5×100 + 8×100 + 7×80 + 7×60 + 5×40；差額 67 就係新檔 20 張解鎖成本。）

| 單卡（tier） | U | 1★→5★ | 0→5★ | 每箱期望 | 1★→5★ 箱 | @5 分鐘 | 0→5★ 箱（小時） |
|---|---|---|---|---|---|---|---|
| 塔 木／銅 | 5 | 40 | 45 | 0.1071 | 373 | 31.1 h | 420（35.0 h） |
| 塔 銀 | 4 | 32 | 36 | 0.1071 | 299 | 24.9 h | 336（28.0 h） |
| 塔 金 | 3 | 24 | 27 | 0.1071 | 224 | 18.7 h | 252（21.0 h） |
| 塔 鑽 | 2 | 16 | 18 | 0.1071 | 149 | 12.4 h | 168（14.0 h） |
| 怪 木 | 5 | 40 | 45 | 0.1929 | 207 | 17.3 h | 233（19.4 h） |
| 怪 銅 | 5 | 40 | 45 | 0.1157 | 346 | 28.8 h | 389（32.4 h） |
| 怪 銀 | 4 | 32 | 36 | 0.0686 | 467 | 38.9 h | 525（43.8 h） |
| 怪 金 | 3 | 24 | 27 | 0.0386 | 622 | 51.9 h | 700（58.3 h） |
| 怪 鑽 | 2 | 16 | 18 | 0.0129 | 1,244 | 103.7 h | **3,267（272.2 h）** |

| 情境 | 需碎片（木／銅／銀／金／鑽） | 瓶頸 | 理想箱 | @5 分鐘（4–6 分鐘） |
|---|---|---|---|---|
| 新檔解鎖全部 20 張 | 67（5／15／16／21／10） | 鑽 10 | 64 | 5.3 h（4.3–6.4） |
| 新檔全 32 張 5★ | 2,547（505／815／576／441／210） | 鑽 210 | 1,324 | 110.3 h（88.3–132.4） |
| 舊檔全 1★→全 5★ | 2,480（500／800／560／420／200） | 鑽 200 | 1,262 | 105.2 h（84.1–126.2） |
| 舊檔全 2★→全 5★ | 2,232（450／720／504／378／180） | 鑽 180 | 1,135 | 94.6 h（75.7–113.5） |
| 舊檔全 3★→全 5★ | 1,736（350／560／392／294／140） | 鑽 140 | 883 | 73.6 h（58.9–88.3） |
| 單張鑽怪 0→5★（例 titan） | 42 | 鑽 | 3,267 | 272.2 h（217.8–326.7） |
| 單張 amplifier 1★→5★ | 16 | 鑽塔（權重 25） | 149 | 12.4 h（9.9–14.9） |

**解讀**：解鎖全部 20 張 ~5.3 h（新玩家第一星期目標）；全 32 張 5★ ~110 h（長線終局，@4–6 分鐘 88–132 h）。瓶頸永遠係鑽階（37/700 = 5.3% 權重；每箱期望 0.159 碎片）。Lv5 唔影響曲線（局內金錢升級，唔用碎片）。單卡最長尾係單張鑽怪 ~272 h，但全 tier 可用萬能互相補。

**Levers（全部改常數，改完要重算本節）**

| Lever | 改法 | 影響（全 32 張 5★） |
|---|---|---|
| 成本曲線 | 星級總成本 10B → 6B（例：2★ B／3★ B／4★ 2B／5★ 2B） | 需 1,555（star 1,488 + unlock 67）；瓶頸鑽 130 → 820 箱 ≈ 68.3 h（54.6–82.0 h） |
| 每箱抽數 | `CARDS_PER_CHEST` 3→4／→5 | 瓶頸鑽 993 箱 ≈ 82.8 h（66.2–99.3 h）／795 箱 ≈ 66.2 h（53.0–79.5 h） |
| 每場箱數 | `CHESTS_PER_MATCH` 1→2 | 時間減半 → ≈ 55.2 h（44.1–66.2 h）；箱數不變 |
| 塔權重按 tier | 例 木35／銅30／銀25／金18／鑽12（塔總 296、全池 696） | 高階塔慢、低階塔快；改完要重算全表（未計） |
| 單卡長尾 | 鑽怪權重 3→4 | 單張鑽怪 0→5★ 1,400 → 1,050 箱；改動較大，唔建議首版 |
| 滿星轉化 | 2:1 | 緩和萬能堆積但拖慢 tier 補足；唔建議 |

---

## 5.5 常數／API（v2）

**`game_data.gd`**：`MAX_STARS := 5`；`MAX_LEVEL := 5`；`LEVEL4_STAR := 3`；`LEVEL5_STAR := 5`；`UNIVERSAL_TIERS := ["wood","bronze","silver","gold","diamond"]`；`STAR_STAT_MULTIPLIER {1:1.0,2:1.15,3:1.3,4:1.45,5:1.6}`；`TIERS[tier]` 加 `unlock_cost`、`star_shards_step`；`TOWERS[t]["tier"]`；`TOWER_UPGRADE_COST_MULT[5] := 4.2`、`MONSTER_UPGRADE_COST_MULT[5] := 3.9`；`TOWER_LEVEL_MODS[5] := {"damage":3.7,"hp":3.0,"range":1.2}`、`MONSTER_LEVEL_MODS[5] := {"hp":2.7,"armor":4,"speed":1.20}`；`LEVEL_EFFECTS`（effects-lv3-lv5.md）；`GENERIC_LEVEL_STAT_BONUS := {3:1.1, 5:1.2}`（fallback）。刪 `TOWER_STAR_SHARD_BASE`／`TOWER_UNLOCK_COST`／`TOWER_SHARD_TIER`。

函數：`card_tier(cid)`（全 32 張）；`card_shard_tier(cid)` = alias；`card_kind_color(cid)`；`card_unlock_cost(cid)`；`star_shard_cost(cid, target)`；`star_stat_multiplier(star)`；`max_level_for_star(star)`（≥5→5；≥3→4；否則 3）；`level_effect(cid, level)`（≥5→lvl5；≥3→lvl3；否則 `{}`）；`tower_level_mod(level)`／`monster_level_mod(level)` 加 `[5]`；`tower_upgrade_cost`／`monster_upgrade_cost`（自動跟 `[5]`）；`tower_trait_lines(type)`（新增，詳情特性用）；`tower_tip(type, star=1)`／`monster_tip(...)` 尾加 Lv3／Lv5 行（唔改現有 index 0–4；`_card_detail_trait_lines` 改用 `tower_trait_lines`）；`stars_text(star)` clamp 1..5；`is_flying`／`is_anti_air` 不變。

**`meta.gd`**：`is_unlocked(cid)`（**正式名**；deck-presets 文件寫錯 `is_card_unlocked`）；`can_unlock(cid)`（`shards ≥ U`）；`unlock_card(cid)`（重驗 `can_unlock`；扣 U；`unlocked=true`；`stars=1`；save；回 bool）；`can_star_up(cid)`（含萬能補足）；`split_payment(cid, cost)`；`star_up(cid)`（扣混合；`stars+1`；5★ 時剩餘 shards 轉 universal；save）；`chest_pool()` = `ALL_CARD_IDS`；`open_chest(rng=null)`（扣 1 箱、3 抽；5★→對應 tier 萬能；回 reveal 記錄）；`normalize_inventory()`；`PROFILE_VERSION := 3`。

**`main.gd`**：state `star_confirm_card_id`、`unlock_confirm_card_id`（互斥；`_open_collection()`／`_open_deck()`／`_open_rules()` 清空）；`_try_star_up`／`_confirm_star_up`／`_cancel_star_confirm`；`_try_unlock`／`_confirm_unlock`／`_cancel_unlock`；`_draw_star_confirm()`／`_draw_unlock_confirm()`；`_card_detail_star_rect()`／`_card_detail_unlock_rect()` = `Rect2(588, 706, 424, 32)`；`_card_detail_accent(cid)` = `tier_color(card_tier(cid))`；`_card_detail_badge` = `{階}階防禦塔`／`{階}階怪獸`；input 優先：① 確認窗（最高，任何 click／key 先入）② overlay 詳情／規則 ③ 畫面；`M` 全域靜音照舊最前。詳細見 `ui-spec-v2.md`。

---

## 7. 未解問題同風險

| # | 問題 | 狀態（2026-12-23） | 決定／備註 |
|---|---|---|---|
| Q1 | Starter 12 張 | ✅ 已決 | default decks（§5.1.2） |
| Q2 | 塔按強度分 tier | ✅ 已決（方向）；提案待確認 | §5.2.1.1；tier 唔改權重 |
| Q3 | 解鎖確認小窗 | ✅ 已決 | ui-spec-v2 §5.3 |
| Q4 | 4★／5★ 成本 | ✅ 已決：先 30／40 | §5.2.8 growth curve |
| Q5 | Lv5＋Lv3／Lv5 效果 | ✅ 已決 | §5.2.2.1；effects-lv3-lv5.md |
| Q6 | `stars_text` 5 星 ripple | ⏳ 仍待（實作驗證） | 截圖；`_card_detail_trait_lines` 改 helper |
| Q7 | 舊 v0.3 遷移 | ⏳ 仍待（實作） | spec 已定（v1 §5.1.3） |
| Q8 | 滿星轉化 | ✅ 已決 1:1 | §5.2.4 |
| Q9 | 寶箱池／權重 | ✅ 已決：全 32、現有權重 | §5.2.3；之後可調 |
| Q10 | locked 詳情 | ✅ 已決：灰 1★ 基礎屬性 | ui-spec-v2 §4.2 |
| Q11 | 4★→5★ 提示位置 | ⏳ 仍待（實作量度） | v2 放 baseline 586 一行 |
| Q12 | 舊 helper 清理 | ⏳ 仍待（grep） | `get_copies`／`star_copy_cost` |
| Q13 | README／game-design 同步 | ⏳ 未做 | 實作後 |
| Q14 | 塔 tier 分配（提案） | ⏳ 待 playtest／Raymond 確認 | 木 arrow／銅 4／銀 3／金 3／鑽 amplifier；改一行 tier 即可 |
| Q15 | 塔權重不變後果 | ⏳ playtest 觀察 | 鑽塔快滿；levers §5.2.8 |
| Q16 | Lv3／Lv5 效果平衡 | ⏳ playtest | Phase 1 做 A＋B；C（warlord Lv5）可 fallback |
| Q17 | Lv5 mods／倍率 | ⏳ playtest | 4.2／3.9 提案 |
| Q18 | collection v2／deck-presets 對齊 | ⏳ 另一 agent | ui-spec-v2 §5.11 |
| Q19 | Lv5 成本（塔 168–378、怪 140–624）經濟 | ⏳ playtest | 後期金錢通脹觀察 |
| Q20 | 跨系統效果 Phase 切分 | ⏳ 待定 | effects-lv3-lv5.md §5.7.2 fallback |

**風險**：① 塔 tier 令金／鑽塔較易滿星（有意；lever 有）；② Lv3 效果令 1★ 卡局內變強 → 全盤節奏加快（AI 同步有 Lv3 效果，對稱）；③ Lv5 成本令後期金錢壓力大；④ 32 卡效果實作量大 → Phase 1／fallback 控制；⑤ 舊檔 v3 migration 出錯風險 → `.tmp`→`.bak` 已備；⑥ collection v2 文件未對齊時實作會跟錯（本 pack 為準）。

---

## 8. 下一步

1. 確認 Q14（塔 tier 提案）同 Q20（效果 Phase 切分）；冇異議就照 spec。
2. 實作次序：(a) `game_data.gd`：塔 tier、成本、星倍率、Lv5 mods／cost、`LEVEL_EFFECTS`、tips；(b) `meta.gd`：v3 schema＋migration＋unlock／star／universal＋`can_unlock`／`unlock_card`／`is_unlocked`；(c) `simulation.gd`：傷害 pipeline、新 monster fields、32 效果（先 Phase 1）；(d) 收藏 UI v2（同 collection agent 對齊）；(e) 確認窗（升星＋解鎖）＋ input 優先；(f) 詳情 v2（5 node 軌、效果行、locked 灰、掣 y 706）；(g) 牌組、局內 tip、結算、README；(h) 截圖 review（ui-spec-v2 §6）。
3. Playtest 校準 §5.2.8 常數（實測每場箱數／時間 vs 模型）。

---

## 附錄：參考 URL（v1 已記錄；全部「搜尋摘要，未逐頁 WebFetch」）
- Clash Royale wiki — card rarity／upgrade：https://clashroyale.fandom.com/wiki/Cards
- Royal Kingdom 官方 — 收集玩法：https://royalkingdom.com/
- WWE Champions 支援 — 同階材料／碎片：https://www.wwechampions.com/support
- Angry Birds Match 支援 — 收集活動：https://support.rovio.com/
- 中文策略文章（碎片養成節奏／數值設計）：來源為 2026-12-22 WebSearch 摘要，原文未保留；如需引用請重新搜尋。
- 註：2026-12-23 再做 WebSearch 失敗（Stream closed），v2 新增參考屬內部知識、未查證（§2）。
