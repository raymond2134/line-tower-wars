# Effects Lv3／Lv5 — 32 卡特殊效果、傷害 pipeline、new fields、simulation 對照、測試

> 配套：`design-pack.md`（數據／成本）、`ui-spec-v2.md`（顯示）、`api-and-open.md`（API）。
> 對應現有 `scripts/simulation.gd`（v0.6.0），**未改 production code**。目標：Lv3（3★ 解鎖）同 Lv5（5★ 解鎖）各自有清楚、同卡牌身份一致嘅特殊效果；Lv4 只加數值；Lv5 取代 Lv3。

---

## 1. 設計原則同資料結構

- **一卡一身份**：效果沿用卡現有機制（箭塔多目標、冰塔減速、哨塔標記、金庫收入、攻城濺射…），唔另開新資源／新 UI。
- **Lv3 = 玩法質變入門**（3★ 解鎖局內 Lv4）；**Lv5 = 完成體**（5★ 解鎖局內 Lv5）＋明顯升級；Lv4 只係數值中繼。
- **Lv5 取代 Lv3**：`level_effect(cid, 5)` 回傳 Lv5 dict（包含 Lv5 所需全部值，唔使再合併 Lv3 dict）；`level_effect(cid, 3)` 回 Lv3；`level_effect(cid, 4)` 同 1–2 回 `{}`（Lv4 只受 stat mods）。
- **靜態值**（targets、radius、damage_cap、resist、shield overrides、regen override、tail_speed_mult…）放 `GameData.LEVEL_EFFECTS`，經 `level_effect(cid, level)` 查。**動態狀態**（stun、marked、shred、label、last_stand、revive、invuln、ability used、breath cd、shots…）放 runtime state fields（§3）。
- **Phase**：A = 現有 fields／hooks 已夠；B = 共用少量新 monster fields；C = 新 helper／一次性 mechanic（只有 warlord Lv5；有 fallback）。Phase 1 = A＋B，C 可以後補。
- **唔加 dependency／bitmap**；效果文字用 `draw_string`。

```gdscript
# game_data.gd 概念（實作按現有風格）
const LEVEL_EFFECTS := {
	"arrow": {
		"lvl3": {"targets": 2, "text": "雙箭：每次同時攻擊 2 個目標。"},
		"lvl5": {"targets": 3, "text": "三連箭：每次同時攻擊 3 個目標。"},
	},
	# ... 32 張
}

static func level_effect(card_id: String, level: int) -> Dictionary:
	if level >= 5:
		return LEVEL_EFFECTS.get(card_id, {}).get("lvl5", {})
	if level >= 3:
		return LEVEL_EFFECTS.get(card_id, {}).get("lvl3", {})
	return {}

static func level_stat_mult(card_id: String, level: int) -> float:
	# 未上效果表嘅卡先落通用 fallback；已上表嘅卡由自己效果負責
	if not level_effect(card_id, level).is_empty():
		return 1.0
	return float(GENERIC_LEVEL_STAT_BONUS.get(level, 1.0))
```

- `GENERIC_LEVEL_STAT_BONUS := {3: 1.1, 5: 1.2}`：**只**係保險／可分階段上線用；套喺塔傷害、塔生命、怪生命（`tower_damage_of`／`tower_max_hp_of`／`monster_max_hp_of` 乘 `level_stat_mult`）；tip 寫 `Lv3 強化：數值 ×1.1`／`Lv5 強化：數值 ×1.2`。全 32 張都有表時 fallback 唔會觸發。
- 星級倍率 `STAR_STAT_MULTIPLIER = {1:1.0, 2:1.15, 3:1.3, 4:1.45, 5:1.6}`；Lv5 stat mods：塔 `{"damage":3.7, "hp":3.0, "range":1.2}`、怪 `{"hp":2.7, "armor":4, "speed":1.20}`；Lv5 升級費倍率：塔 `4.2`、怪 `3.9`。Lv3 效果**任何星級**（只要局內升到 Lv3）都會生效（局內金升級，唔受星級限制，除咗最高 Lv）。

---

## 2. 傷害 pipeline（共同規格）

### 2.1 `_hit(monster, damage, is_aoe = false, ignore_armor = false)`

1. `marked`：若 `t < monster.marked_until`，`damage *= (1.0 + monster.marked_vuln)`（watcher／sniper／任何標記共用，取 max vuln）。
2. `is_aoe`：若 `monster.aoe_resist > 0`，`damage *= (1.0 - monster.aoe_resist)`（swarm Lv3 0.5／Lv5 0.75）。
3. 裝甲：`ignore_armor` 為真 → 跳過；否則 `damage = max(1.0, damage - _effective_armor(monster))`。
4. 交 `_apply_raw_damage(monster, damage)`。

> `is_aoe = true` 只用於濺射／範圍：cannon 爆風、flame 死亡爆炸、ram／titan 攻城濺射、dragon 龍息、bomber 爆炸、bomb 連環。chain（tesla）同 DoT tick **唔算** aoe。單體命中／連鎖閃電用 `false`。

### 2.2 `_apply_raw_damage(monster, amount)`

1. `invuln`：若 `t < monster.invuln_until` → return。
2. `damage_cap`：若 `monster.damage_cap > 0`，`amount = min(amount, monster.damage_cap)`（gargoyle Lv5 80、colossus Lv3 120／Lv5 100）。
3. `berserk` 減傷：若 `monster.berserk_reduce > 0` 且 `hp <= max_hp * 0.5`，`amount *= (1.0 - monster.berserk_reduce)`（berserker Lv3 0.20／Lv5 0.35）。
4. 護盾：若 `shield > 0`，`taken = min(shield, amount)`、`shield -= taken`、`amount -= taken`；**盾破**（`shield <= 0` 且原本 > 0）→ `shield_cooldown = shield_interval`；若有 `shield_break_damage`，對 `shield_break_radius` 內塔造成傷害（唔經 `_hit`，直接扣 tower hp）；`amount <= 0` → return。
5. 扣 HP：`hp -= amount`。
6. `hp <= 0`：
   - `last_stand`：未用過（`not last_stand_used`）→ `hp = max(1, round(max_hp * pct))`、`last_stand_used = true`、return。grunt Lv3 pct 0.0（1 HP）／Lv5 0.25；berserker Lv5 1 HP。
   - `revive`：未用過（`not revive_used`）→ `hp = round(max_hp * pct)`（immortal Lv3 0.30／Lv5 0.50）、`revive_used = true`、清 `poison_until`、護盾唔重置、若 Lv5 設 `invuln_until = t + 1.0`、return。
   - 否則 `_kill_monster(monster)`。
7. DoT 每幀 tick 都經 `_apply_raw_damage`（會套 cap／berserk 減傷／護盾／last stand／revive；數值細，通常無感）。Monster→tower 傷害（bomb、siege、dragon 龍息、反震）**唔經 `_hit`**，直接扣塔 HP。

### 2.3 `_effective_armor(monster)`

1. `armor = base armor + aura_armor（warlord Lv5 +2，光環內）+ brute Lv5 +2`。
2. `flying` → 直接回 `armor`（飛行唔受地面破甲影響，維持現狀）。
3. `shred`：
   - armorBreaker 領域：`base 4 + (Lv5 ? 2 : 0) + (level - 1)`；Lv5 半徑 +1.0；對地面敵人。
   - timed shred（cannon Lv5）：`t < shred_until` 時加 `shred_flat` 3。
   - poison shred：`poison_armor_shred` 欄位保留，現時冇 Lv3／Lv5 效果使用（venom Lv5 已冇破甲）。
   - 三者加總／取最大（armorBreaker 同 timed／poison 可以疊；同類 timed 取 max）。
   - brute：Lv3 `shred *= 0.5`；Lv5 `shred = 0`（免疫破甲）＋ armor +2（已喺第 1 步）。
4. `floor`：armorBreaker Lv3 `-6`／Lv5 `-10`；否則 `0`（即正常唔會負甲）。
5. 回 `max(floor, armor - shred)`。負甲代表 `_hit` 會 `damage - (負數)` = 增傷；`_hit` 已有 `max(1.0, ...)` 保險。

### 2.4 狀態時間

- `stun_until`：movement `t < stun_until` → speed 0（flying 都停）；stun 蓋 slow；`unslowable` 免疫。現時冇 Lv3／Lv5 效果設 stun（frost 已改為範圍攻擊＋減速；電塔早已冇 stun）。
- `marked_until`／`marked_vuln`：watcher、sniper；取最長 `marked_until`、最高 `marked_vuln`；`_is_hidden` 視為已揭示；`_hit` 增傷。
- `slow_until`／`slow_pct`：frost 基礎 30%／1.6 秒、Lv5 `slow_pct 0.50`（+20%）；cannon Lv3／Lv5；取 max（唔疊）；`reduction` 抗性：`slow_resist`（runner Lv3 0.5／Lv5 1.0；bat／gargoyle Lv5 尾段 `tail_slow_immune`）；有效減速 = `slow_pct * (1 - slow_resist)`。
- `poison_until`／`poison_dps`：venom 本體毒＋flame 燃燒共用通用 DoT（flame DoT 唔叫毒，但欄位重用；`poison_armor_shred` 欄位保留但現時冇效果設）。DoT tick 每 0.25 秒扣 `dps * dt` 或現有 tick 模式。venom Lv3／Lv5 累毒用 `poison_stacks: Array`（每層獨立 `dps`／`until`／`shred`／`burn`／`spread`），aggregate `poison_dps`／`poison_until`／`poison_armor_shred` 由 stacks 重算（`_sync_poison`）。
- `burn_explode`（flame Lv5）：燃燒中死亡 → 對 1.5 格內地面敵人 `20`（經 `_hit(..., is_aoe=true)`）。
- `hidden_prev`：每幀 movement 開頭、`_reveal_targets` 之前 capture 上一幀 revealed 狀態；shade／assassin 用 previous-frame hidden 加移速／回血。

---

## 3. 新 runtime fields（`MonsterState`；`TowerState`）

| Field | 型 | 用途 |
|---|---|---|
| `stun_until` | float | 通用 stun 截止（現時冇 Lv3／Lv5 效果使用） |
| `poison_stacks` | Array | venom Lv3／Lv5 累毒獨立層（每層 `{dps, until, shred, burn, spread, merge}`） |
| `marked_until`、`marked_vuln` | float | watcher／sniper 標記（增傷＋揭示） |
| `shred_until`、`shred_flat` | float | cannon Lv5 timed 破甲 |
| `poison_armor_shred` | float | 通用 DoT 破甲（欄位保留；現時 venom 唔再設） |
| `burn_explode` | bool | flame Lv5 燃燒死亡爆炸 |
| `last_stand_used` | bool | grunt／berserker 一次保命 |
| `revive_used` | bool | immortal 一次復活 |
| `invuln_until` | float | immortal Lv5 復活後 1 秒無敵 |
| `ability_used`、`breath_cd` | bool、float | dragon 龍息（首次＋之後每 5 秒） |
| `hidden_prev` | bool | shade／assassin 上一幀隱身 |
| `shots`（TowerState） | int | 保留欄位；現時冇 Lv3／Lv5 效果使用（frost 已唔用每第 4 擊） |

**靜態值**（由 `level_effect` 讀，唔加 field）：`targets`、`chain`、`range_bonus`、`group_bonus_pct`、`group_min`、`aoe_resist`、`slow_resist`、`tail_speed_mult`、`tail_slow_immune`、`shield_amount`、`shield_interval`、`shield_break_damage`、`shield_break_radius`、`damage_cap`、`regen_override`、`split_units`、`siege_splash_pct`、`siege_splash_radius`、`siege_interval_mult`、`detect_mult`、`hidden_speed_pct`、`hidden_regen`、`aura_regen`、`aura_speed_pct`、`aura_radius`、`aura_armor`、`breath_*`。

---

## 4. 塔 12 張 Lv3／Lv5 效果

> 階級：木 arrow；銅 frost、watcher、venom、flame；銀 cannon、tesla、armorBreaker；金 sniper、vault、twin；鑽 amplifier。Lv5 取代 Lv3。

| # | 卡（階） | Lv3 效果 | Lv5 效果 | 類別 |
|---|---|---|---|---|
| 1 | arrow（木） | **雙箭**：`targets: 2`。 | **三連箭**：`targets: 3`。 | A |
| 2 | cannon（銀） | **震盪爆風**：爆風令地面怪減速 30%／1 秒（`slow_pct 0.30`、`slow_time 1.0`，取 max）。 | **破甲爆風**：減速 40%／1.2 秒＋目標護甲 −3（2 秒，`shred_until`／`shred_flat 3`）。 | B |
| 3 | frost（銅） | **冰封**：所有攻擊變成範圍 1 格（`aoe_radius 1.0`），目標周圍 1 格內敵人同樣受傷及減速。 | **極寒冰封**：所有攻擊變成範圍 1 格；減速效果 +20%（合共 50%，`slow_pct 0.50`）。 | B |
| 4 | watcher（銅） | **標記**：命中標記 1.5 秒：保持可見、受傷 +10%（`marked_until`／`marked_vuln 0.10`）。 | **鷹眼**：2.5 秒、+20%，並擴散到目標 2.0 格內所有敵人（取 max）。 | B |
| 5 | tesla（銀） | **麻痺電弧**：`chain 2→4`（總命中 4 跳），每下一個連鎖目標傷害 +10%；只打單一目標時每個剩餘連鎖 +15%（無 stun）。 | **雷暴**：`chain 2→6`（總命中 6 跳），每下一個連鎖目標傷害 +15%，可重複彈跳同一批目標（A,B,C,A,B,C…）；單一目標時每個剩餘連鎖 +25%（無 stun）。 | B |
| 6 | venom（銅） | **累毒**：毒可無限疊加、每層獨立計時，攻速 +30%（interval ×0.7）。 | **毒王＋累毒**：基礎 interval 改為 0.3 秒（累毒 +30% → 0.21）；累毒同 Lv3；怪獸死亡後把剩餘毒傳播到下一個目標（`poison_spread`）。 | B |
| 7 | sniper（金） | **穿甲彈**：無視目標護甲（`ignore_armor`）。 | **死亡標記**：無視護甲，並標記 2.0 秒：受到所有傷害 +25%（與 watcher 共用 `marked` 欄位取 max）。 | B |
| 8 | flame（銅） | **點燃**：命中附加燃燒 3／秒、2 秒（重用 `poison_until`／`poison_dps` 作通用 DoT；aoe 分支亦要加 burn）。 | **爆燃**：燃燒 4／秒、3 秒；燃燒中目標死亡時爆炸，對 1.5 格內地面敵人造成 20 傷害（`burn_explode`，`_kill_monster` 讀）。 | B |
| 9 | amplifier（鑽） | **共鳴**：光環半徑 +0.5（2.5→3.0）。 | **共振**：半徑 +1.0（3.5）；光環內有 ≥3 座其他塔時，攻速加成額外 +10%（`range_bonus`、`group_bonus_pct`、`group_min`）。 | B |
| 10 | armorBreaker（銀） | **破甲深化**：領域內地面怪護甲可降至負數（下限 −6；負甲＝等量增傷）。 | **護甲崩解**：半徑 +1.0（3.0→4.0）、破甲 +2、負甲下限 −10。 | B |
| 11 | vault（金） | **複利**：每 5 次收入結算額外 +8 金（`vault_income_bonus(player)` 讀 `state.tick`；`_update_income` 已先 `tick += 1`；`tick % every == 0`）。 | **金庫網絡**：每 3 次收入結算額外 +12 金。 | B |
| 12 | twin（金） | **集中射擊**：少過 2 個目標時兩管集中打同一目標（傷害 ×2）。 | **三管齊發**：`targets 3`；少過 3 個時剩餘管數集火同一目標。 | B |

**塔補充**
- arrow：`targets` 已存在欄位；Lv3／Lv5 直接蓋 `def.targets`。
- cannon：爆風 slow／shred 只對**地面**（`not is_flying`）；`is_aoe=true`。
- frost：基礎減速 30%／1.6 秒（`_apply_slow`，取 max）；Lv3／Lv5 `aoe_radius 1.0`：目標周圍 1 格內同 lane 敵人 `_hit(..., is_aoe=true)` 後同樣 `_apply_slow`（flying 都受；`unslowable` 免減速）；Lv5 `slow_pct 0.50` 覆蓋基礎值。
- watcher：若目標已 `marked`，取 `max(marked_vuln)`；揭示隱身（`_is_hidden` 檢查 `t < marked_until`）；Lv5 2.0 格擴散包括隱身敵人。
- tesla：`chain` 值為總命中數（base 2；Lv3 4；Lv5 6）；Lv3 `chain_gain 0.10`、`chain_single_gain 0.15`；Lv5 `chain_gain 0.15`、`chain_single_gain 0.25`、`chain_repeat true`；連鎖不減傷、無 stun。
- venom：本體命中中毒（dps 隨塔傷倍率）；Lv3／Lv5 `poison_stack true`、`interval_mult 0.7`；Lv5 `interval 0.3`、`poison_spread true`（死亡將 `spread` 毒層剩餘時間複製到同 lane 最前地面怪）。已冇毒霧／瘟疫／破甲。
- sniper：Lv5 `marked_until` 2.0、`marked_vuln 0.25`；與 watcher 標記取 max（增傷唔疊；取最高）。
- flame：aoe 攻擊（flame 本身可能 aoe？沿用現有；現時 aoe 分支 `continue` 會跳過附加效果，要喺 aoe 分支加 burn）；DoT 傷害經 `_apply_raw_damage`；Lv5 `burn_explode` 爆炸屬 aoe，對地面。
- amplifier：現有 aura 加成攻速；Lv3／Lv5 額外半徑；`_effective_interval`／`tower_range` 讀光圈內塔數（唔計自己、唔計 vault 等無攻速塔？**規格：計所有其他塔，包括支援塔**；`group_min 3`）；`range_bonus` 加落 `aura.radius`。
- armorBreaker：`shred.armor` 現為 4.0；Lv3 唔改值、只加 floor −6；Lv5 `shred +2`、`radius +1.0`、floor −10；`_effective_armor` 唔再 clamp 0。
- vault：`tick % every == 0` 額外金；Lv3 `every 5, bonus 8`；Lv5 `every 3, bonus 12`；原本 `income_bonus` +5（升級 +2）照舊，額外再加。
- twin：非 aoe／chain 分支：`targets.size() < count` → 重複打 `targets[0]` 補足管數；Lv5 `count 3`；「少過 2／3 個」動作要同 `_update_combat` 配合。

---

## 5. 怪獸 20 張 Lv3／Lv5 效果

> 階級：木 swarm、grunt、runner、mossling；銅 bat、shield、shade、brute；銀 bomber、berserker、healer、ram；金 splitter、gargoyle、colossus、warlord；鑽 assassin、immortal、dragon、titan。Lv5 取代 Lv3。

| # | 怪（階） | Lv3 效果 | Lv5 效果 | 類別 |
|---|---|---|---|---|
| 1 | swarm（木） | **散兵**：受到濺射／範圍傷害減半（`aoe_resist 0.5`；`_hit(..., is_aoe=true)`；chain／DoT 唔算）。 | **蟻甲**：範圍傷害減至 25%（`aoe_resist 0.75`）、移速 +15%。 | B |
| 2 | grunt（木） | **悍勇**：首次致命傷保留 1 HP（`last_stand_used`；`pct 0.0`）。 | **不屈**：首次致命傷保留 25% 最大 HP（`pct 0.25`）。 | B |
| 3 | runner（木） | **滑步**：減速抗性 50%（`slow_resist 0.5`）。 | **殘影**：免疫減速（`slow_resist 1.0`；凍結唔算減速）。 | B |
| 4 | mossling（木） | **苔膜**：獲得護盾 20，每 8 秒再生（`shield_amount 20`、`shield_interval 8`）。 | **巨苔**：護盾 45、每 5 秒再生、回血 3→6／秒（重用 shield／regen；`spawn_monster_at` max_shield 同 `_apply_raw_damage` shield_cooldown 用 helper）。 | B |
| 5 | bat（銅） | **俯衝**：最後 8 格（`x >= COLS−8` = 18）移速 ×1.4（`tail_speed_mult 1.4`）。 | **夜襲**：×1.8＋尾段免疫減速（`tail_slow_immune true`）。 | B |
| 6 | shield（銅） | **破盾反震**：護盾破裂時對 1.5 格內塔 25 傷害（`shield_break_damage 25`、`shield_break_radius 1.5`）。 | **厚盾反震**：護盾 70（每 4 秒再生）、反震半徑 2.0、傷害 45（`shield_amount 70`、`shield_interval 4`、`shield_break_damage 45`、`shield_break_radius 2.0`）。 | B |
| 7 | shade（銅） | **暗步**：未被揭示時移速 +25%（`hidden_speed_pct 0.25`；movement 開頭 capture `hidden_prev`）。 | **夜行**：未被揭示時移速 +50%、每秒回 5 HP（`hidden_speed_pct 0.50`、`hidden_regen 5`）。 | B |
| 8 | brute（銅） | **重甲板**：受到破甲效果減半（`shred ×0.5`）。 | **鋼甲**：免疫破甲（`shred = 0`）＋護甲 +2。 | B |
| 9 | bomber（銀） | **連環引信**：死亡爆炸引爆 2 格內其他自爆兵（即刻死亡並爆炸，只連鎖一層）。 | **大爆炸**：爆炸半徑 2.2、傷害 60；連環引爆半徑 3.0（`_kill_monster` bomb loop 加 `depth` 參數防遞迴）。 | B |
| 10 | berserker（銀） | **血怒**：狂暴時（HP ≤ 50%）受到傷害 −20%（`berserk_reduce 0.20`）。 | **狂戰不死**：狂暴時減傷 35%；首次致命傷保留 1 HP（重用 `last_stand_used`；減傷喺 `_apply_raw_damage`）。 | B |
| 11 | healer（銀） | **淨化**：治療同時清除目標中毒／燃燒（`poison_until = 0`）。 | **群療**：治療半徑 3.0、治療 25、間隔 1.6 秒；照樣清毒。 | A／B |
| 12 | ram（銀） | **震裂**：攻城攻擊對目標塔 1.5 格內其他塔濺射 50% 傷害。 | **連環破城**：濺射半徑 2.0、100% 傷害；攻城間隔 1.0→0.8 秒。 | B |
| 13 | splitter（金） | **分裂**：死亡分裂 3 隻 grunt（base 2）。 | **裂變**：死亡分裂 2 grunt＋2 runner（`split_units: [{type:"grunt",count:2},{type:"runner",count:2}]`；fallback 現有 `split`）。 | B |
| 14 | gargoyle（金） | **俯衝**：最後 8 格移速 ×1.4（`tail_speed_mult 1.4`）。 | **石像皮膚**：最後 8 格移速 ×1.8；單次傷害上限 80（`damage_cap 80`）。 | B |
| 15 | colossus（金） | **屹立**：單次傷害上限 120（`damage_cap 120`）。 | **泰坦之軀**：單次傷害上限 100；每秒回 15 HP（重用 `damage_cap`＋`regen_override 15`，即使 def 無 regen trait）。 | B |
| 16 | warlord（金） | **戰旗**：光環內友軍每秒回 6 HP（`aura_regen 6`）。 | **衝鋒號**：光環加速 15%→25%、半徑 2.5→3.5；光環內友軍護甲 +2（`_aura_boost` 擴充成 `_aura_buffs` 回 speed／regen／armor）。 | C（fallback：Lv5 只做加速 25%、半徑 3.5） |
| 17 | assassin（鑽） | **潛行大師**：反隱偵測半徑對佢 ×0.5（`detect_mult 0.5`）。 | **暗影穿梭**：偵測半徑 ×0.25；未被揭示時移速 +25%（`hidden_speed_pct 0.25`）。 | B |
| 18 | immortal（鑽） | **不朽之軀**：首次死亡原地復活 30% HP（`revive` `pct 0.30`）。 | **永生**：首次死亡原地復活 50% HP，復活後 1.0 秒無敵（`pct 0.50`；`invuln_until = t + 1.0`；清 `poison_until`、護盾不重置）。 | B |
| 19 | dragon（鑽） | **龍息**：飛到 `x >= 13` 時對同賽道所有塔造成 35 傷害一次（`ability_used`）。 | **滅世龍息**：首次 70 傷害；之後每 5 秒再對同賽道所有塔造成 20 傷害（`ability_used`／`breath_cd`；`_update_movement` flying 分支）。 | B |
| 20 | titan（鑽） | **震地**：攻城攻擊對目標塔 1.5 格內其他塔濺射 50%。 | **泰坦之怒**：濺射半徑 2.5、100% 傷害；HP ≤ 50% 時攻城間隔 −40%（1.0→0.6 秒）。 | B |

**怪補充**
- swarm：`is_aoe` 只限濺射／範圍；扣血經 `_hit`，所以 `_hit` 套 `aoe_resist`。Lv5 移速 ×1.15 加喺 base speed（受星級倍率／warlord 光環影響與否照現有順序）。
- grunt：`last_stand` 只觸發一次；觸發後 HP 至少 1；唔清 DoT（下一 tick 可能再死）。Lv5 `round(max_hp * 0.25)`。
- runner：`slow_resist` 唔影響 stun（凍結）；`unslowable` 本身已 immune（colossus／dragon）；Lv5 額外免疫。
- mossling：base regen 3；Lv5 override 6；shield 再生邏輯用 helper 讀 `shield_amount`／`shield_interval`；原本冇 shield trait，Lv3 後有（`max_shield` 初始化）。
- bat／gargoyle：`x >= COLS - 8`（COLS 26 → 18）；只改 speed，唔改其他。bat Lv5 `tail_slow_immune` 只喺尾段（唔係全程）。
- shield：base 35／5s；Lv3 只加反震（盾量不變）；Lv5 改 70／4s＋反震 45／2.0；反震只打塔（`_towers_in_radius`）；盾破觸發一次；`shield_cooldown` 設定。
- shade：hidden 判斷要 capture `hidden_prev`（movement 開頭、reveal 之前）；Lv5 回血 5／s 只在上一幀 hidden；已揭示就冇。
- brute：`_effective_armor` 套；Lv5 免疫 shred 但 `floor` 仍由 armorBreaker 提供？**規格**：shred = 0，armor = base + aura +2；負甲 floor 唔適用（因為冇 shred）；flying 本身免 shred。
- bomber：Lv3 連鎖只引爆其他 bomber（唔引爆自己），連鎖層數 `depth <= 1`；Lv5 半徑 2.2、傷害 60、連鎖半徑 3.0；`bomb` 傷害經 `_towers_in_radius`、唔經 `_hit`。
- berserker：狂暴 HP ≤ 50%；Lv3 減傷 20%；Lv5 減傷 35%＋`last_stand_used` 1 HP；`last_stand` 只在致命傷時觸發（唔係滿血）。
- healer：base 15／2s／r2；Lv3 清毒（`poison_until=0`，包括 flame burn）；Lv5 25／1.6s／r3；治療只影響友軍。
- ram／titan：攻城濺射對 `_towers_in_radius(target_tower, radius)` 其他塔；主目標照食 100%；titan Lv5 HP ≤ 50% 間隔 ×0.6；titan base interval 1.0；ram base 1.0 → Lv5 0.8。
- splitter：split 用 `split_units`（fallback `split`）；新出嘅 grunt／runner 唔再分裂（避免無限）；冇賞金；Lv3 3 grunt；Lv5 2 grunt＋2 runner。
- gargoyle：`damage_cap` 對每次 `_apply_raw_damage` 生效（DoT tick 都 cap，但數值細）；Lv5 80；Lv3 無 cap。
- colossus：Lv3 cap 120；Lv5 cap 100＋regen 15／s（def 原本無 regen；`regen_override` 令 `_update_monster_abilities` 照跑）。
- warlord：`_aura_boost` 現有速度 15%／r2.5；Lv3 加 regen 6／s；Lv5 速度 25%／r3.5／armor +2（`aura_armor`）；`_effective_armor` 讀 aura armor；C 類，fallback 只做速度 25%／r3.5（Lv5 不含 armor +2；可連 Lv3 regen 都保留？**fallback 只講 Lv5 效果**：Lv3 戰旗照做；Lv5 只有速度／半徑）。
- assassin：`_reveal_targets` 用 `level_effect` 嘅 `detect_mult` 乘哨塔射程（只對呢隻怪）；Lv5 hidden speed +25%；`hidden_prev` 同 shade。
- immortal：復活原地；清 `poison_until`；護盾唔重置（盾量保持 0／現值）；Lv5 1 秒無敵；`revive_used` 一次；DoT 唔會喺 invuln 期間扣（`_apply_raw_damage` invuln return）。
- dragon：`x >= 13` 首次觸發；Lv3 35 一次；Lv5 首次 70，之後每 5 秒 20（`breath_cd = t + 5`）；對同賽道所有塔（包括飛行路線？**同 lane 所有存活塔**），唔經 `_hit`；`ability_used` 防止重複首次。
- titan：Lv5 HP ≤ 50% 攻城間隔 ×0.6；濺射半徑 2.5、100%；主目標 100%。

---

## 6. Tip 文案同詳情接駁

### 6.1 `tower_tip`／`monster_tip`

- 唔改現有 index 0–4；**尾加**：
  - `Lv3 {text3}`
  - `Lv5（5★）{text5}`
- 兩行都要 `_fit_text`／現有 wrap 機制；tip 高度按實際行數長（或固定 max 行數，確保唔遮住）。
- 例（arrow）：`Lv3 雙箭：每次同時攻擊 2 個目標。`／`Lv5（5★）三連箭：每次同時攻擊 3 個目標。`

### 6.2 詳情／卡面

- `ui-spec-v2.md` §4：詳情效果行讀 `level_effect(cid, 3).text`／`level_effect(cid, 5).text`；未上表嘅卡 fallback 文：`Lv3 強化：數值 ×1.1`／`Lv5 強化：數值 ×1.2`。
- `tower_trait_lines(type)`：塔現有 special text 由新 helper 出；空 →「單體攻擊，優先打最接近出口嘅怪」。`_card_detail_trait_lines` 改用佢。
- 卡面唔顯示 Lv 效果（只顯示星／碎片），避免擠。

---

## 7. simulation.gd 對照（實作位置）

| 現有／新增 function | 要做嘅事 |
|---|---|
| `level_effect`（GameData） | 查 `LEVEL_EFFECTS`；≥5 lvl5、≥3 lvl3、其他 `{}` |
| `tower_damage_of`／`tower_max_hp_of`／`monster_max_hp_of` | 乘 `level_stat_mult`；Lv5 mods（`TOWER_LEVEL_MODS[5]`／`MONSTER_LEVEL_MODS[5]`）；星級倍率 |
| `tower_upgrade_cost`／`monster_upgrade_cost` | 自動跟 `[5]` 倍率（塔 4.2／怪 3.9）；Lv4／Lv5 固定成本表 |
| `tower_range`／`_effective_interval` | amplifier Lv3／Lv5 `range_bonus`、`group_bonus_pct`、`group_min` |
| `vault_income_bonus(player)` | vault Lv3／Lv5 每 N 次收入額外金（讀 `state.tick`） |
| `_update_combat` | arrow targets；cannon slow／shred；frost aoe_radius（範圍傷害＋減速）＋Lv5 slow_pct；watcher mark；tesla chain（gain／single gain／repeat）；venom poison＋stacks＋spread；sniper ignore armor／mark；flame burn（aoe 分支都要）；twin focus；armorBreaker shred；amplifier |
| `_hit` | marked vuln、aoe resist、ignore armor、effective armor、`_apply_raw_damage` |
| `_apply_raw_damage` | invuln、damage cap、berserk reduce、shield absorb／break／thorns、hp、last stand、revive、kill |
| `_effective_armor` | aura armor、brute、armorBreaker、timed shred、poison shred、floor |
| `_kill_monster` | burn explode、bomber chain（depth）、splitter `split_units`、venom Lv5 poison spread、正常死亡 |
| `_update_movement` | stun（speed 0）、slow resist、bat／gargoyle tail speed、shade／assassin hidden、dragon breath、siege interval、titan 50% interval、ram／titan splash |
| `_update_monster_abilities` | shield regen（override）、regen（override）、healer heal／cleanse／radius、warlord aura regen／speed／armor／radius、dragon breath cd、colossus／mossling regen、shade hidden regen |
| `_reveal_targets` | assassin detect mult；marked 視為 revealed |
| `_is_hidden` | marked 時 visible；hidden_prev 配合 |
| `spawn_monster_at` | max shield、split_units、cap 初始值 |
| `_towers_in_radius(pos, radius)` | 新 helper：ram／titan 濺射、bomber 爆炸、shield 反震、dragon 龍息共用 |
| `_aura_boost` → `_aura_buffs` | warlord speed／regen／armor／radius（warlord Lv5 C 類；fallback 可先只 speed／radius） |
| `_action_summon`／`monster_total_cost` | **唔改** |

> 現有 `poison_until`／`poison_dps` 重用為通用 DoT（venom 毒＋flame 燃燒）；`poison_armor_shred` 欄位保留（現時冇 Lv3／Lv5 效果設）；venom Lv3／Lv5 累毒用 `poison_stacks`（每層獨立計時，aggregate 由 `_sync_poison` 重算）。所有新 fields 喺 `MonsterState` 初始化為 0／false；舊存檔唔涉及（局內 state 唔入 profile）。

---

## 8. 測試要點（headless）

1. **`level_effect`**：level 1／2／4 → `{}`；3 → lvl3；5 → lvl5；全部 32 張有 `text`；Lv5 唔使 merge Lv3（取代）。
2. **`max_level_for_star`**：1→3、2→3、3→4、4→4、5→5。
3. **Lv5 數值**：arrow 5★ Lv5 傷害 `11 × 3.7 × 1.6 = 65.12`、生命 `round(160 × 3.0 × 1.6) = 768`、射程 `4.7`；grunt 5★ Lv5 生命 `round(40 × 2.7 × 1.6) = 173`、護甲 4、速度 `1.4 × 1.20 × 1.15 ≈ 1.93`（1.15 為 warlord 光環或星級？**測試用無光環基準**；星級只乘血，speed 由 mods／光環另計，按實作公式斷言）。
4. **`_hit` 順序**：marked +25% → aoe resist 0.5 → armor；ignore_armor 跳過裝甲；負甲增傷；最低 1。
5. **`_apply_raw_damage`**：damage cap 80／100／120；berserk 20%／35%；shield 吸收＋盾破反震；invuln return；last stand（grunt 1 HP／25%；berserker 1 HP）；revive（30%／50%＋1s invuln）優先次序。
6. **`_effective_armor`**：armorBreaker floor −6／−10；Lv5 radius＋1、shred＋2；brute 0.5／0；flying 免 shred；warlord aura armor＋2。
7. **逐卡觸發 smoke test（32 張）**：每張至少一個 case 確認效果有觸發（例如 arrow targets 2／3；frost Lv3 範圍 1 格＋減速 30%／Lv5 減速 50%；tesla chain 總命中；vault 每 5／3 次收入；swarm aoe 減傷；runner slow resist；mossling shield 20／45；bomber 連鎖一層；splitter 分裂數量；dragon 首次 70＋5 秒 20；titan HP≤50% 間隔 0.6；warlord aura regen 6／speed 25%）。
8. **Lv3／Lv5 取代**：同一卡 3★ 升到 5★（局內）後，Lv5 效果生效、Lv3 唔再額外疊（例如 frost Lv5 減速 50% 唔係 30%＋50%，但仍保留 Lv3 範圍 1 格；cannon Lv5 slow 40%；watcher 2.5s／+20%；sniper Lv5 有 mark）。
9. **fallback**：暫時移除某卡 `LEVEL_EFFECTS` → `level_stat_mult` 1.1／1.2、tip 顯示通用文、唔 crash。
10. **唔影響舊測試**：現有敵人／塔基礎行為（無 Lv3／Lv5 效果）回歸通過；`_action_summon` 不變。
11. **效能**：`_effective_armor`／`_hit` 每 frame 呼叫量正常；新 fields 唔造成大量 allocation（用 flat fields；`_towers_in_radius` 只喺事件時呼叫）。

---

## 9. 平衡備註／風險

- Lv3／Lv5 效果係局內金升級，唔影響碎片 growth curve（§5.2.8）；但 Lv5 成本 ×4.2／×3.9 同 5★ 倍率 1.6 疊加，後期一塔／一怪會明顯強。**playtest 先調** Lv5 stat mods、成本倍率，唔先鎖死。
- 最強 combo 風險：warlord Lv5 aura armor＋healer Lv5 群療＋colossus Lv5 cap 100／regen；觀察會唔會令後期太肉。Fallback：warlord Lv5 只 speed／radius。
- frost Lv5（範圍 1 格＋減速 50%）＋cannon slow 群控可能過強（電塔已冇 stun）；如 playtest 太控，縮 aoe 半徑或減速幅度。
- dragon Lv5 每 5 秒 20 對塔（全 lane）係持續壓力；如太痛改 15／7 秒。
- 遠程「最後 8 格」bat／gargoyle 加速：如果路線短，可能太快；實作可調 `COLS−8`。
- 新 fields 多，但 Phase 1 已包 A＋B；C 只有 warlord Lv5，可以先 fallback 上線。
- 所有效果文字以 `LEVEL_EFFECTS[...]["text"]` 為唯一來源；UI 同 tip 唔另寫死字句，避免不同步。
