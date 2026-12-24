# API、資料模型、Q 表、風險同下一步（shards-progression v2）

> 配套：`design-pack.md`（決策／成本／growth curve）、`ui-spec-v2.md`（UI 幾何）、`effects-lv3-lv5.md`（效果／pipeline）。
> 狀態：**設計定稿，未實作**；對應現有 v0.6.0（`PROFILE_VERSION := 2`）。實作前請 Raymond 確認 Q14（塔 tier 分配）同 Q20（效果 Phase 切分）；冇異議就照本 pack。

---

## 1. 資料模型（profile.json v3）

```json
{
  "version": 3,
  "inventory": {
    "version": 3,
    "cards": {
      "arrow": { "unlocked": true, "stars": 1, "shards": 0 },
      "frost": { "unlocked": true, "stars": 1, "shards": 0 }
      // ... 32 張；未解鎖：{ "unlocked": false, "stars": 1, "shards": n }
    },
    "chests": 0,
    "universal_shards": { "wood": 0, "bronze": 0, "silver": 0, "gold": 0, "diamond": 0 }
  },
  "deck": {
    "tower_cards": ["arrow", "cannon", "frost", "watcher", "tesla", "venom"],
    "monster_cards": ["grunt", "runner", "mossling", "shield", "shade", "ram"]
  },
  "presets": {
    "single": [
      { "tower_cards": ["arrow", "..."], "monster_cards": ["grunt", "..."], "saved_at": 1766500000 },
      null,
      null
    ],
    "double": [null, null, null]
  },
  "tutorial_seen": true,
  "muted": false
}
```

- `presets` 由 `deck-presets` 套件管理（schema 詳見 `../deck-presets/design-pack.md` §5.4）；`deck` 沿用現有 key `tower_cards`／`monster_cards`。本 pack 只要求 `is_unlocked(cid)` 為正式 helper 名同 preset 只可包已解鎖卡。`normalize_inventory()` 唔可以覆蓋 `presets`／`deck`（只改 `inventory`／`version`）；`normalize_presets()` 亦只改 `presets`。
- 每張卡 `{unlocked: bool, stars: int, shards: int}`；`shards` = 原始碎片（卡專屬）；`universal_shards` = 五階萬能碎片。
- `chests` = 未開寶箱數；每場（勝負都計）完成 +1（現有邏輯）；`open_chest` 扣 1。
- 新檔：`unlocked = cid in DEFAULT_TOWER_DECK + DEFAULT_MONSTER_DECK`（12 張），`stars = 1`、`shards = 0`、`universal_shards` 全 0；`chests = 0`（或沿用現有初始值）。
- 舊檔 v2→v3 migration：**全部 32 張 `unlocked = true`**；`stars`（1–3）保留；`copies` → `shards`；`universal_shards` 全 0；`version = 3`。舊玩家唔會見到 locked。
- 舊 v0.3 遷移（Q7）：沿用 v1 spec；最終都要落到 v3 形狀。
- 寫入：沿用 `.tmp` → `.bak` 原子 save；`PROFILE_VERSION := 3`。

**Invariants**（`normalize_inventory()` 強制）
- `unlocked == false` ⇒ `stars == 1`（鎖定卡冇星級）；`stars` clamp `1..5`。
- `shards >= 0`；`universal_shards[t] >= 0`；`stars == 5` ⇒ `shards == 0`（升到 5★ 時剩餘已轉萬能；如讀到異常值，轉去對應 universal 或清零，實作選「轉去 universal」較保資料）。
- `stars < 5` ⇒ 唔會自動轉萬能（原始碎片可留）。
- `deck.towers`／`deck.monsters` 只可包含 `unlocked` 卡；`normalize_deck` 剔走 locked／未知 id；不足位補 default 已解鎖卡或留空（跟現有 deck 規則）。
- 確認窗 state 互斥：`star_confirm_card_id` 同 `unlock_confirm_card_id` 最多一個非空。
- `chests >= 0`；`universal_shards` 五個 key 齊全；`ALL_CARD_IDS` 32 張齊全。

---

## 2. 常數（`scripts/game_data.gd`）

| 常數 | 值 |
|---|---|
| `MAX_STARS` | `5` |
| `MAX_LEVEL` | `5` |
| `LEVEL4_STAR` | `3`（3★ 解鎖局內 Lv4） |
| `LEVEL5_STAR` | `5`（5★ 解鎖局內 Lv5） |
| `UNIVERSAL_TIERS` | `["wood", "bronze", "silver", "gold", "diamond"]` |
| `STAR_STAT_MULTIPLIER` | `{1:1.00, 2:1.15, 3:1.30, 4:1.45, 5:1.60}` |
| `STAR_SHARD_STEP`（經 `TIERS[t].star_shards_step`） | 木 10／銅 10／銀 8／金 6／鑽 4 |
| `UNLOCK_COST`（經 `TIERS[t].unlock_cost`） | 木 5／銅 5／銀 4／金 3／鑽 2 |
| `TOWERS[t]["tier"]` | 木 arrow；銅 frost, watcher, venom, flame；銀 cannon, tesla, armorBreaker；金 sniper, vault, twin；鑽 amplifier |
| `TOWER_UPGRADE_COST_MULT` | 加 `[5] = 4.2`（保留 1–4） |
| `MONSTER_UPGRADE_COST_MULT` | 加 `[5] = 3.9`（保留 1–4） |
| `TOWER_LEVEL_MODS` | 加 `[5] = {"damage": 3.7, "hp": 3.0, "range": 1.2}` |
| `MONSTER_LEVEL_MODS` | 加 `[5] = {"hp": 2.7, "armor": 4.0, "speed": 1.20}` |
| `LEVEL_EFFECTS` | `{cid: {"lvl3": {...}, "lvl5": {...}}}`，全部 32 張；每個 dict 有 `text`；詳見 `effects-lv3-lv5.md` |
| `GENERIC_LEVEL_STAT_BONUS` | `{3: 1.1, 5: 1.2}`（只作缺表 fallback） |
| `CHESTS_PER_MATCH` | 維持 `1`（Q4／playtest 可調） |
| `CARDS_PER_CHEST` | 維持 `3` |
| `CHEST_TOWER_WEIGHT` | 維持 `25`（每張塔） |
| 怪權重 | 木 45／銅 27／銀 16／金 9／鑽 3（維持） |
| `BASE_MAX_LEVEL` | 維持 `3`（1–2★ 最高 Lv3） |
| `FULL_STAR_MAX_LEVEL` | 改為 `5`（或由 `max_level_for_star` 取代；舊 `4` 常數只可留 alias） |

**刪除／停用舊常數**：`TOWER_STAR_SHARD_BASE`、`TOWER_UNLOCK_COST`、`TOWER_SHARD_TIER`（改由卡 tier 統一）；`BASE_MAX_LEVEL`／`FULL_STAR_MAX_LEVEL` 如現有 code 多處引用，可保留但由 `max_level_for_star` 主導。

---

## 3. `GameData` API

| 函數 | 行為 |
|---|---|
| `card_tier(cid: String) -> String` | 32 張卡（塔＋怪）屬邊個 tier；查唔到回 `"wood"`／warning |
| `card_shard_tier(cid) -> String` | alias `card_tier(cid)`（向後相容） |
| `card_kind_color(cid) -> Color` | 卡面 icon 光環用；塔藍 `#4c8fd6`、怪 tier 色（**唔**用於階級 accent） |
| `tier_name(tier) -> String` | 木／銅／銀／金／鑽 |
| `tier_color(tier) -> Color` | 木 `#a3b18a`、銅 `#c98b5a`、銀 `#c7d2e0`、金 `#ffd166`、鑽 `#8be9fd` |
| `card_unlock_cost(cid) -> int` | `U = TIERS[card_tier(cid)].unlock_cost` |
| `star_shard_cost(cid, target: int) -> int` | `(target - 1) * B`；target 2..5；其他回 0／clamp |
| `star_stat_multiplier(star: int) -> float` | `STAR_STAT_MULTIPLIER[clamp(star,1,5)]` |
| `max_level_for_star(star: int) -> int` | `>=5 → 5`；`>=3 → 4`；否則 `3` |
| `level_effect(cid, level: int) -> Dictionary` | `level>=5 → lvl5`；`level>=3 → lvl3`；否則 `{}`；Lv5 取代 Lv3 |
| `level_stat_mult(cid, level) -> float` | 有表 → `1.0`；缺表 → `GENERIC_LEVEL_STAT_BONUS[level]`；其他 `1.0` |
| `tower_level_mod(level)`／`monster_level_mod(level)` | 加 `[5]`；Lv4 維持現有 |
| `tower_upgrade_cost(type, target)`／`monster_upgrade_cost(type, target)` | 自動跟 `[5]` 倍率；Lv4／Lv5 成本表已列於 design-pack |
| `tower_trait_lines(type) -> Array[String]` | 詳情特性用；塔 special text；空 → 單體攻擊文 |
| `tower_tip(type, star=1)`／`monster_tip(type, star=1)` | 尾加 `Lv3 {text}`、`Lv5（5★）{text}`；唔改 index 0–4 |
| `stars_text(star: int)` | clamp 1..5；5 粒星顯示 |
| `is_flying(type)`／`is_anti_air(type)` | 不變 |

**成本驗算**：`star_shard_cost`：木／銅 10、20、30、40（2–5★）；銀 8、16、24、32；金 6、12、18、24；鑽 4、8、12、16；1→5★ 總計 100／100／80／60／40；解鎖＋1→5★ = 105／105／84／63／42。Lv5 成本：塔 `round(base × 4.2)`（arrow 168、cannon 315、frost 231、watcher 210、tesla 357、venom 252、sniper 378、flame 294、amplifier 315、armorBreaker 294、vault 315、twin 378）；怪 `round(base × 3.9)`（swarm 140、grunt 195、runner 187、mossling 176、bat 203、shield 218、shade 234、brute 187、bomber 312、berserker 293、healer 304、ram 328、splitter 374、gargoyle 351、colossus 390、warlord 429、assassin 546、immortal 507、dragon 585、titan 624）。

---

## 4. `Meta` API（`scripts/meta.gd`）

| 函數 | 行為 |
|---|---|
| `is_unlocked(cid) -> bool` | **正式名**（deck-presets 文件舊寫 `is_card_unlocked`；統一用呢個）；`true` 如果 `cards[cid].unlocked`；未知 id `false` |
| `can_unlock(cid) -> bool` | `!is_unlocked(cid)` 且 `shards(cid) >= card_unlock_cost(cid)`；**唔計萬能** |
| `unlock_card(cid) -> bool` | 重驗 `can_unlock`；`shards -= U`；`unlocked = true`；`stars = 1`；save；回 `true`；失敗回 `false`（唔扣、唔 save 或照 save 均可，但 state 不變） |
| `can_star_up(cid) -> bool` | `is_unlocked(cid)` 且 `stars < 5` 且 `shards + universal[tier] >= star_shard_cost(cid, stars+1)`；用 `split_payment` 驗 |
| `split_payment(cid, cost) -> Dictionary` | `{"original": use_orig, "universal": use_univ, "tier": t, "can_pay": bool, "short": d}`；`use_orig = min(shards, cost)`；`need = cost - use_orig`；`use_univ = min(universal[t], need)`；`can_pay = use_orig + use_univ == cost`；**原始先、萬能補尾** |
| `star_up(cid) -> bool` | 重驗 `can_star_up`；`cost = star_shard_cost(cid, stars+1)`；`p = split_payment(cid, cost)`；扣 `shards -= p.original`、`universal[t] -= p.universal`；`stars += 1`；**若 `stars == 5`**：剩餘 `shards` 1:1 轉 `universal[t]`（`universal[t] += shards; shards = 0`）；save；回 `true`；失敗 `false` |
| `chest_pool() -> Array` | `ALL_CARD_IDS`（全 32 張；5★ 都佔權重） |
| `open_chest(rng = null) -> Array` | 扣 1 箱（`chests > 0` 才可）；抽 `CARDS_PER_CHEST`（3）次；每次依現有權重抽卡：若該卡 `stars == 5` → 加 `universal[tier] +1`、reveal `kind="universal"`；否則加 `shards +1`、reveal `kind="shard"`；save；回 reveal 記錄（每項至少 `card_id`、`kind`、`amount`、`tier`、`after`/`after_universal`） |
| `normalize_inventory()` | 建新檔／讀檔後修正 invariants（§1）；v2→v3 邏輯可獨立 `_migrate_v2_to_v3()` |
| `PROFILE_VERSION` | `3` |

**權重**：每張塔 25（12×25=300）；怪按 tier 每張 45／27／16／9／3（各 4 張：木 180、銅 108、銀 64、金 36、鑽 12）；總 `700`。`open_chest` 用現有加權抽選，唔因 unlocked／stars 改權重（Q9 已決）。

**Reveal 記錄**：`kind` 只會係 `"shard"` 或 `"universal"`；`5★` 卡一定 `"universal"`；tile 顯示見 `ui-spec-v2.md` §7。`after` 係加完之後嘅該卡 shards 或 universal 數。

**Migration v2→v3**（詳見 design-pack §5.1.3）：
1. 讀舊 `version == 2`：每張卡 `{copies, stars}` → `{unlocked: true, stars: clamp(stars,1,5), shards: max(0,copies)}`；`universal_shards` 全 0。
2. 舊資勢已有 `stars` 1–3；唔會因為改 5★ 上限而自動升星；`stars` 保留。
3. `version = 3`；保留 `deck`、`chests`、`tutorial_seen`、`muted`；`presets` 如存在保留。
4. 寫入新檔前備份 `.bak`（現有 atomic save 流程）。
5. 舊 v0.3：沿用 v1 遷移，最後過 v2→v3。

---

## 5. `main.gd` state／函數

- State：`star_confirm_card_id: String = ""`、`unlock_confirm_card_id: String = ""`（互斥）；`collection_filter`（沿用 v2：`all`／`tower`／`monster`／`unlockable`／`ready` 等）；新增 `meta` 查詢。
- 清理 state：`_open_collection()`／`_open_deck()`／`_open_rules()` 清空兩個 confirm id；`_open_card_detail()` 唔清。
- 流程函數：
  - `_try_unlock(cid)`：`can_unlock` 真 → set `unlock_confirm_card_id`（唔扣、sfx click）；假 → toast「仲差 {d} 碎片先解鎖」＋ error。
  - `_confirm_unlock()`：`meta.unlock_card(cid)`；成功 → sfx `star_up`、toast「解鎖 {名}！1★」、清 state；失敗 → 關窗、toast「碎片不足（仲差 {d}）」＋ error。
  - `_cancel_unlock()`：清 state、sfx click、唔扣。
  - `_try_star_up(cid)`：`can_star_up` 真 → set `star_confirm_card_id`；假 → toast（碎片不足）。
  - `_confirm_star_up()`：`meta.star_up(cid)`；成功 → sfx `star_up`、toast（3★／5★ 文案見 ui-spec-v2 §5.4）、清 state；失敗 → 關窗＋toast。
  - `_cancel_star_confirm()`：清 state、sfx click。
  - `_draw_unlock_confirm()`／`_draw_star_confirm()`：見 ui-spec-v2 §5。
  - `_card_detail_star_rect()`／`_card_detail_unlock_rect()` = `Rect2(588, 706, 424, 32)`。
  - `_card_detail_accent(cid)` = `tier_color(card_tier(cid))`；`_card_detail_badge` = `{階}階防禦塔`／`{階}階怪獸`。
- **Input 優先**：① `M` 全域靜音（最前）→ ② 確認窗（任何 click／key 先交俾佢；Enter／Space／KP_ENTER 確認、Esc 取消、←／→／A／D／U／L／R 封鎖、Space 唔開箱）→ ③ overlay（規則／詳情）→ ④ 收藏 base。
- 開箱：`_open_chest` 後 `collection_filter = "all"`（v2 已決）；開箱期間確認窗開住時所有 input 被確認窗截。
- 卡面：可解鎖青掣 → `_try_unlock`（開確認窗）；可升星金掣 → `_try_star_up`；detail 掣同理；`★ 可升星` filter 用 `can_star_up`（V9 包萬能補足）；`◆ 可解鎖` 用 `!unlocked && shards>=U`。
- 詳情：5-node rail、tier accent、locked 灰 1★、Lv3／Lv5 效果行、5★ 文案；`U` 鍵只限 unlocked 且 `can_star_up`；locked 詳情 Enter／Space 關詳情。
- 規則 modal：680×700 六段；開關清 confirm state（`_open_rules`）。
- 卡面 icon：`draw_icon(..., maxi(1, stars))`；`stars_text` clamp 1..5。

---

## 6. 驗收／測試（headless）

**Meta／存檔**
- 新檔：`PROFILE_VERSION == 3`；12 unlocked、20 locked；`stars=1`；`shards=0`；universal 全 0；default decks 全部 unlocked。
- v2→v3 migration：32 unlocked；stars 1–3 保留；copies→shards；universal 0；`.bak` 生成；再讀一次一致。
- `normalize_inventory`：locked stars 強制 1；stars clamp 1..5；5★ shards 0；負數清零；deck 剔 locked。
- `can_unlock`：剛好夠 U、差 1、有萬能但原始唔夠 → false；`unlock_card` 重驗失敗唔扣；成功扣 U、stars=1、save。
- `split_payment`：原始夠（univ=0）；原始唔夠、萬能補足；兩者都唔夠；`can_pay` 正確；原始先扣。
- `star_up`：2★→3★、3★→4★、4★→5★；5★ 剩餘 shards 1:1 轉同 tier universal、shards=0；跨 tier 萬能唔會扣；5★ 後 `can_star_up` false。
- `open_chest`：扣 1 箱；抽 3；5★ 卡 → universal +1；非 5★ → shards +1；全 32 池；權重分佈 smoke（10k 抽，每張塔約 25/700，tier 怪約 tier 權重/700）；無箱唔可抽。
- 5★ 卡再抽到唔加 shards；其他 tier 萬能唔受影響。
- `is_unlocked`／`is_card_unlocked`：grep 全 repo，唔再有舊名（除註解）。

**GameData**
- `card_tier` 全 32 張；塔 12 張五階分配正確；`card_unlock_cost`／`star_shard_cost` 每 tier 正確；`star_stat_multiplier` 1..5；`max_level_for_star` 1..5。
- `level_effect` level 1／2／4 → `{}`；3→lvl3；5→lvl5；32 張 text 非空。
- Lv5 數值例：arrow 5★ Lv5 傷害 65.12、生命 768、射程 4.7；grunt 5★ Lv5 生命 173、護甲 4。
- 舊 tower 常數已刪；`tower_upgrade_cost`／`monster_upgrade_cost` Lv5 值同表一致。
- `stars_text` 1..5 唔爆版（Q6 截圖）。

**Simulation**
- `_hit`／`_apply_raw_damage`／`_effective_armor` 次序同公式（effects-lv3-lv5 §8）。
- 32 卡 Lv3／Lv5 逐張 smoke；Lv5 取代 Lv3；Phase 1（A＋B）＋ C fallback。
- DoT 經 raw damage；monster→tower 唔經 `_hit`；`unslowaable` 免凍但食 stun；flying 免 shred。
- 現有回歸測試全過；AI 同步有 Lv3 效果。

**UI／截圖**（見 ui-spec-v2 §10）
- 卡面 5 狀態；解鎖確認窗（餘數 0／有剩）；升星確認窗（2→3、混合、4→5）；詳情 unlocked／locked／3★／5★；規則 modal 680×700；reveal universal；開箱後 filter reset。
- 確認窗 input：Enter／Space／Esc／scrim／×；Space 唔開箱；M mute 最前。
- 深度截圖檢查：冇 text 溢出／重疊；5-node rail 位置 618/709/800/891/982；掣 y=706；hint baseline 752。
- 塔／怪 32 張 detail 逐張快速 scroll（自動 screenshot 或 headless layout check）。

---

## 7. Q 表（2026-12-23）

### 已決

| # | 問題 | 決定 |
|---|---|---|
| Q1 | Starter 12 張 = default 6 塔＋6 怪？ | 是 |
| Q2 | 塔卡分級？ | 是；按強度分五階（提案見 §2） |
| Q3 | 解鎖要確認窗？ | 要 |
| Q4 | 4★／5★ 成本 30／40？ | 先照用，playtest 後再調；要做 growth curve（已做） |
| Q5 | 加局內 Lv5？Lv3／Lv5 效果？ | 加；Lv3 同 Lv5 各有特殊效果（Lv4 只數值） |
| Q8 | 滿星轉化比例？ | 1:1 |
| Q9 | 卡池／權重？ | 全 32 張、現有權重；之後可調 |
| Q10 | locked 詳情顯示 1★ 屬性？ | 顯示（灰色） |
| V9 | `★ 可升星` 包萬能補足？ | 包（有得升就顯示） |
| V11 | 規則 modal 680×700 一頁過？ | 一頁過 |
| Preset | 「使用中」= 內容相等？ | 是 |
| Preset | v1 唔改名、唔攔截未儲存改動？ | 是 |

### 仍待／實作時確認

| # | 問題 | 狀態 | 備註 |
|---|---|---|---|
| Q6 | `stars_text` 5 星 ripple | 實作驗證 | 截圖；`_card_detail_trait_lines` 改 helper |
| Q7 | 舊 v0.3 migration | 實作 | v1 spec；落到 v3 |
| Q11 | 4★→5★ 提示位置 | 實作量度 | v2 放 baseline 586 一行 |
| Q12 | 舊 helper 清理 | grep | `get_copies`／`star_copy_cost` 等 |
| Q13 | README／game-design／中文 notes 同步 | 實作後 | 勿忘文件 |
| Q14 | 塔 tier 分配（提案） | 待確認／playtest | 木 arrow；銅 4；銀 3；金 3；鑽 amplifier；改一行 tier |
| Q15 | 塔權重不變後果 | playtest | 鑽塔較快滿；levers 見 §5.2.8 |
| Q16 | Lv3／Lv5 效果平衡 | playtest | Phase 1 = A＋B；C（warlord Lv5）可 fallback |
| Q17 | Lv5 mods／倍率（3.7／3.0／1.2；2.7／4／1.2；4.2／3.9） | playtest | 可調 |
| Q18 | collection v2／deck-presets 對齊 | 另一 agent／文件 | ui-spec-v2 §11 |
| Q19 | Lv5 成本經濟（塔 168–378、怪 140–624） | playtest | 觀察後期金錢通脹 |
| Q20 | 32 效果 Phase 切分 | 待定 | 建議 Phase 1 先 A＋B；C 後補 |

---

## 8. 風險

1. **塔 tier 不改權重** → 高 tier 塔（尤其鑽 amplifier）每張權重同木塔一樣 25，會比高 tier 怪快好多儲夠；係有意（塔每張權重 25），但 5★ 後會較多萬能流入鑽 tier。Levers 已列（塔按 tier 改權重、總成本、箱／抽數），playtest 再調。
2. **Lv3 效果令 1★ 卡局內變強**（任何星級可升到 Lv3）→ 全盤節奏加快；AI 同步有 Lv3 效果，對稱；仍要 playtest。
3. **Lv5 成本／倍率**：後期金錢壓力＋乘 1.6 星级可能過強；用 playtest 校準。
4. **32 卡效果實作量大**：Phase 1（A＋B）先上，C 只有 warlord Lv5 可 fallback；`GENERIC_LEVEL_STAT_BONUS` 作保險。
5. **舊檔 migration**：v2→v3 全部 unlocked；如 normalize 出錯會影響舊玩家；`.tmp`→`.bak`＋測試。
6. **文件未對齊**：`collection-redesign/design-pack-v2-changes.md` 同 `deck-presets/design-pack.md` 仍有 v1 字句／舊 helper 名；以本 pack 為準（ui-spec-v2 §11 有 diff 清單）。
7. **Growth curve 係期望值模型**（每場 4–6 分鐘、每場 1 箱、3 抽、i.i.d.、唔計活動）；真實變異（抽卡運氣、長尾）可能更大；鑽怪單張最長尾 ~272 h（改權重可緩和，唔建議首版）。
8. **參考資料**：v2 新加 Tower tier／milestone effect／growth curve 參考屬內部知識，2026-12-23 WebSearch 失敗、未查證；v1 URLs 只係搜尋摘要，未逐頁 fetch。
9. **文件長度／工具**：本 pack 拆 4 個檔係因為設計 agent 單次輸出有限；實作時以 4 檔互相對照（design-pack 為主）。
10. **Q14／Q20 未最終確認**：實作前請 Raymond 過目；改 tier 只需改 `TOWERS[t]["tier"]` 同成本函數，成本低。

---

## 9. 下一步（實作次序）

1. **確認**：Raymond 過目 v2 摘要、Q14 塔 tier、Q20 Phase；冇異議就開工。
2. (a) `game_data.gd`：塔 tier、成本、星倍率、Lv5 mods／cost、`LEVEL_EFFECTS`、tips、刪舊常數。
3. (b) `meta.gd`：v3 schema、migration、`is_unlocked`／`can_unlock`／`unlock_card`／`can_star_up`／`split_payment`／`star_up`／`open_chest`／`normalize_inventory`。
4. (c) `simulation.gd`：傷害 pipeline、新 monster fields、32 效果（先 Phase 1；C fallback）。
5. (d) 收藏 UI v2（同 collection v2 對齊）：五狀態卡面、filter、資訊行、萬能列、reveal／dock。
6. (e) 確認窗（升星＋解鎖）＋ input 優先（確認窗 > overlay > base；M 最前）。
7. (f) 詳情 v2：5-node rail、效果行、locked 灰 1★、tier accent、掣 y=706、hint 752。
8. (g) 規則 modal 680×700 六段；牌組 preset；局內 tip；結算；README／game-design／中文 notes。
9. (h) Headless tests＋Xvfb 截圖 review（ui-spec-v2 §10）＋修正。
10. **Playtest 校準**：每場箱數／時間、4★／5★ 成本、塔權重、Lv5 mods／倍率；再更新 growth curve。
11. **Release**：等 Raymond 明確叫先；小改 0.0X、大改 0.X0；更新 VERSION、README、export presets、zip、中文 notes；release artifacts 只上 GitHub Release，唔用 Discord `[[file:...]]`。

---

## 附錄：參考 URL

> v1 已記錄；全部為 2026-12-22 WebSearch 摘要，未逐頁 WebFetch。2026-12-23 再做 WebSearch 失敗（`Stream closed`），v2 新增嘅 Tower tier、milestone effect（Lv3／Lv5）、growth curve 部分屬內部知識、**未查證**；唔好當成已驗證來源。

- Clash Royale wiki — card rarity／upgrade：https://clashroyale.fandom.com/wiki/Cards
- Royal Kingdom 官方 — 收集玩法：https://royalkingdom.com/
- WWE Champions 支援 — 同階材料／碎片：https://www.wwechampions.com/support
- Angry Birds Match 支援 — 收集活動：https://support.rovio.com/
- 中文策略文章（碎片養成節奏／數值設計）：來源為 2026-12-22 WebSearch 摘要，原文未保留；如需引用請重新搜尋。
- 內部參考（未查證）：Bloons TD 6 tower upgrade paths（tier 3／tier 5 milestone）、一般 tower defense 卡牌 rarity／養成成本曲線。

---

## 附錄：檔案清單（本 pack）

- `design-pack.md`：摘要、修訂記錄、§1 現狀／決定／假設、§2 參考、§3 方向、§4 子決定、§5.1 數據模型、§5.2 成本／Lv5／growth curve。
- `ui-spec-v2.md`：§1 token、§2 卡面、§3 toolbar、§4 詳情、§5 確認窗、§6 規則、§7 reveal／dock、§8 流程、§9 edges、§10 checklist、§11 文件對齊。
- `effects-lv3-lv5.md`：§1 結構、§2 pipeline、§3 new fields、§4 塔、§5 怪、§6 tip、§7 simulation 對照、§8 測試、§9 平衡。
- `api-and-open.md`（本檔）：§1 schema、§2 常數、§3 GameData、§4 Meta、§5 Main、§6 驗收、§7 Q 表、§8 風險、§9 下一步、附錄。
- `brief.md`：原始 brief＋Raymond 決定（2026-12-23）。
