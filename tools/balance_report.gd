extends SceneTree

## 微觀／宏觀平衡報告：全部數字由 scripts/game_data.gd 即場計出，唔手算。
## 同 docs/balance_table.md（純屬性快照）互補：呢份集中喺「效率／性價比／回本」，
## 用嚟每次改數之後快速對照（micro：單卡效率；macro：收入回本、基礎波節奏）。
##
## 用法：
##   godot --headless --path . --script res://tools/balance_report.gd
##   godot --headless --path . --script res://tools/balance_report.gd -- --out=docs/balance_report.md
## 選項：
##   --out=PATH   寫入檔案（預設 print 去 stdout）
##   --help       顯示用法
##
## 注意：
##   - 全部以 1★、無天賦（identity）計算；星級倍率見「二、成長曲線」。
##   - 「單體 DPS」= 扣甲前、只打 1 個目標、0 護甲、唔計毒／燃燒／減速／破甲；
##     「多目標 DPS」= 單體 DPS × 估算命中數（濺射／範圍／連鎖／多目標），用嚟睇清場力。
##   - 護甲公式（simulation.gd）：每次命中實際傷害 = max(1, 傷害 − 有效護甲)。


func _initialize() -> void:
	var out_path: String = ""
	for arg in OS.get_cmdline_user_args():
		if arg == "--help" or arg == "-h":
			print("Usage: godot --headless --path . --script res://tools/balance_report.gd -- [--out=PATH]")
			quit(0)
			return
		elif arg.begins_with("--out="):
			out_path = arg.substr(6)
	var text: String = _build_report()
	if out_path != "":
		var dir_path: String = out_path.get_base_dir()
		if dir_path != "" and not DirAccess.dir_exists_absolute(dir_path):
			DirAccess.make_dir_recursive_absolute(dir_path)
		var f: FileAccess = FileAccess.open(out_path, FileAccess.WRITE)
		if f == null:
			printerr("balance_report: cannot write %s" % out_path)
			quit(1)
			return
		f.store_string(text)
		f.close()
		print("balance_report: wrote %s (%d bytes)" % [out_path, text.length()])
	else:
		print(text)
	quit(0)


func _build_report() -> String:
	var L: Array = []
	L.append("# 平衡報告：微觀效率 × 宏觀節奏（由 `scripts/game_data.gd` 自動產生）")
	L.append("")
	L.append("> 重新產生：`godot --headless --path . --script res://tools/balance_report.gd -- --out=docs/balance_report.md`")
	L.append("> 目標門檻同改數記錄見 `docs/balance_targets.md`；屬性快照見 `docs/balance_table.md`。")
	L.append("> 基準：1★、無天賦（identity）、0 護甲；護甲公式 `max(1, 傷害 − 護甲)`。")
	L.append("")
	L.append_array(_section_economy())
	L.append_array(_section_growth())
	L.append_array(_section_towers())
	L.append_array(_section_tower_upgrades())
	L.append_array(_section_armor_matrix())
	L.append_array(_section_monsters())
	L.append_array(_section_monster_upgrades())
	L.append_array(_section_income_payback())
	L.append_array(_section_base_waves())
	return "\n".join(L) + "\n"


# ---------------------------------------------------------------------------
# 一、經濟常數
# ---------------------------------------------------------------------------

func _section_economy() -> Array:
	var L: Array = []
	L.append("## 一、經濟常數（宏觀）")
	L.append("")
	L.append("| 項目 | 數值 | 備註 |")
	L.append("| --- | ---: | --- |")
	L.append("| 開局資金 `START_GOLD` | %d | |" % GameData.START_GOLD)
	L.append("| 基礎收入 `BASE_INCOME` | %d ／tick | 每 20 秒結算一次 → 0.6 資／秒 |" % GameData.BASE_INCOME)
	L.append("| 收入間隔 `INCOME_TICK` | %.0f 秒 | `t < 600` 適用 |" % GameData.INCOME_TICK)
	L.append("| 快速收入 `INCOME_TICK_FAST` | %.0f 秒 | `t >= %.0f` 之後每 tick %.0f 秒 |" % [
		GameData.INCOME_TICK_FAST, GameData.INCOME_FAST_AT, GameData.INCOME_TICK_FAST,
	])
	L.append("| 出兵解鎖 `SUMMON_LOCK` | %.0f 秒 | 開局呢段時間唔可以派怪 |" % GameData.SUMMON_LOCK)
	L.append("| 對局時限 `MATCH_TIME_LIMIT` | %.0f 秒 | 加時 `OVERTIME_DURATION` %.0f 秒 |" % [
		GameData.MATCH_TIME_LIMIT, GameData.OVERTIME_DURATION,
	])
	L.append("| 基地 HP `START_HP` | %d | |" % GameData.START_HP)
	L.append("| 賣塔退款 `SELL_REFUND` | %.0f%% | 升級過嘅塔唔可以賣 |" % (float(GameData.SELL_REFUND) * 100.0))
	L.append("| AI 決策間隔 `AI_INTERVAL` | %.1f 秒 | |" % GameData.AI_INTERVAL)
	L.append("")
	return L


# ---------------------------------------------------------------------------
# 二、成長曲線
# ---------------------------------------------------------------------------

func _section_growth() -> Array:
	var L: Array = []
	L.append("## 二、成長曲線")
	L.append("")
	L.append("### 星級（`STAR_STAT_MULTIPLIER`／`max_level_for_star`）")
	L.append("")
	L.append("| 星 ★ | 數值倍率 | 最高等級 | 備註 |")
	L.append("| ---: | ---: | ---: | --- |")
	for star in range(1, GameData.MAX_STARS + 1):
		var mult: float = GameData.star_stat_multiplier(star)
		var max_l: int = GameData.max_level_for_star(star)
		var note: String = ""
		if max_l >= 5:
			note = "Lv5 效果解鎖"
		elif max_l >= 4:
			note = "Lv4 數值"
		else:
			note = "只到 Lv3 效果"
		L.append("| %d | ×%.2f | %d | %s |" % [star, mult, max_l, note])
	L.append("")
	L.append("### 等級倍率（`TOWER_LEVEL_MODS`／`MONSTER_LEVEL_MODS`）")
	L.append("")
	L.append("| Lv | 塔傷害 × | 塔 HP × | 塔射程 + | 怪 HP × | 怪護甲 + | 怪移速 × | 通用數值加成 `level_stat_mult` |")
	L.append("| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |")
	for lvl in range(1, GameData.MAX_LEVEL + 1):
		var tm: Dictionary = GameData.tower_level_mod(lvl)
		var mm: Dictionary = GameData.monster_level_mod(lvl)
		# 通用加成只喺「該級冇特殊效果」時生效（有 Lv3／Lv5 效果就 ×1.0）
		var generic: float = float(GameData.GENERIC_LEVEL_STAT_BONUS.get(lvl, 1.0))
		L.append("| %d | ×%.2f | ×%.2f | +%.1f | ×%.2f | +%d | ×%.2f | ×%.2f（只有冇特殊效果嘅卡先用） |" % [
			lvl, float(tm["damage"]), float(tm["hp"]), float(tm["range"]),
			float(mm["hp"]), int(mm["armor"]), float(mm["speed"]), generic,
		])
	L.append("")
	L.append("### 升級成本倍率（× 基礎造價／總召喚價）")
	L.append("")
	L.append("| 目標 Lv | 塔 `TOWER_UPGRADE_COST_MULT` | 怪 `MONSTER_UPGRADE_COST_MULT` |")
	L.append("| ---: | ---: | ---: |")
	for lvl in range(2, GameData.MAX_LEVEL + 1):
		L.append("| %d | ×%.1f | ×%.1f |" % [
			lvl,
			float(GameData.TOWER_UPGRADE_COST_MULT.get(lvl, 0.0)),
			float(GameData.MONSTER_UPGRADE_COST_MULT.get(lvl, 0.0)),
		])
	L.append("")
	return L


# ---------------------------------------------------------------------------
# 三、防禦塔屬性表
# ---------------------------------------------------------------------------

func _tower_interval(type: String, level: int) -> float:
	var def: Dictionary = GameData.TOWERS[type]
	var eff: Dictionary = GameData.level_effect(type, level)
	return maxf(0.05, float(eff.get("interval", def.get("interval", 1.0))) * float(eff.get("interval_mult", 1.0)))


## 單體目標時嘅等效命中倍率（1 次攻擊打 1 個目標嘅總傷害倍率）。
## 連鎖單體：simulation 會併成一下（1 + single_gain × chain）；雙管 focus：少目標時集火 ×targets。
func _single_hits(type: String, level: int) -> float:
	var def: Dictionary = GameData.TOWERS[type]
	var eff: Dictionary = GameData.level_effect(type, level)
	if def.has("chain") and int(def.get("chain", 0)) > 0:
		var chain_count: int = int(eff.get("chain", def["chain"]))
		var single_gain: float = float(eff.get("chain_single_gain", 0.0))
		return 1.0 + single_gain * float(chain_count)
	if bool(eff.get("focus", false)):
		return float(int(eff.get("targets", def.get("targets", 1))))
	return 1.0


## 多目標時嘅估算命中數（用嚟睇清場力；濺射／範圍係粗估）。
func _multi_hits(type: String, level: int) -> float:
	var def: Dictionary = GameData.TOWERS[type]
	var eff: Dictionary = GameData.level_effect(type, level)
	var targets: int = int(eff.get("targets", def.get("targets", 1)))
	if targets > 1:
		return float(targets)
	if def.has("chain") and int(def.get("chain", 0)) > 0:
		var chain_count: int = int(eff.get("chain", def["chain"]))
		var chain_gain: float = float(eff.get("chain_gain", 0.0))
		return 1.0 + float(chain_count) + chain_gain * float(chain_count) * float(chain_count + 1) * 0.5
	if def.has("splash") and float(def.get("splash", 0.0)) > 0.0:
		return 1.0 + 0.5 * float(def["splash"])
	if bool(def.get("aoe", false)):
		return 3.0
	if float(eff.get("aoe_radius", 0.0)) > 0.0:
		return 1.0 + 2.0 * float(eff["aoe_radius"])
	return 1.0


func _single_dps(type: String, level: int, armor: float = 0.0) -> float:
	var def: Dictionary = GameData.TOWERS.get(type, {})
	if def.is_empty() or float(def.get("damage", 0.0)) <= 0.0:
		return 0.0
	var eff: Dictionary = GameData.level_effect(type, level)
	var dmg: float = GameData.tower_damage_of(null, type, level)
	var interval: float = _tower_interval(type, level)
	if bool(eff.get("ignore_armor", false)):
		armor = 0.0
	var hit_dmg: float = dmg * _single_hits(type, level)
	return maxf(1.0, hit_dmg - armor) / interval


func _multi_dps(type: String, level: int) -> float:
	var def: Dictionary = GameData.TOWERS.get(type, {})
	if def.is_empty() or float(def.get("damage", 0.0)) <= 0.0:
		return 0.0
	var dmg: float = GameData.tower_damage_of(null, type, level)
	var interval: float = _tower_interval(type, level)
	return dmg * _multi_hits(type, level) / interval


func _tower_cum_cost(type: String, level: int) -> int:
	var total: int = int(GameData.TOWERS[type]["cost"])
	for lvl in range(2, level + 1):
		var step: int = GameData.tower_upgrade_cost(GameData.TOWERS[type], lvl)
		if step < 0:
			break
		total += step
	return total


func _section_towers() -> Array:
	var L: Array = []
	L.append("## 三、防禦塔屬性表（12 種 · Lv1／Lv3／Lv5，1★）")
	L.append("")
	L.append("| 塔 | 階 | 造價 | HP | 射程 | 間隔 | Lv1 傷害 | Lv1 單體 DPS | Lv3 單體 DPS | Lv5 單體 DPS | Lv5 多目標 DPS（估） | Lv5 累計成本 | Lv5 DPS／累計金 | 對空 | 特點 |")
	L.append("| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- | --- |")
	for id in GameData.TOWER_ORDER:
		var def: Dictionary = GameData.TOWERS[id]
		var has_dmg: bool = float(def.get("damage", 0.0)) > 0.0
		var d1: String = "—"
		var d3: String = "—"
		var d5: String = "—"
		var m5: String = "—"
		var eff5: String = "—"
		if has_dmg:
			var s5: float = _single_dps(id, 5)
			var cum5: int = _tower_cum_cost(id, 5)
			d1 = "%.1f" % _single_dps(id, 1)
			d3 = "%.1f" % _single_dps(id, 3)
			d5 = "%.1f" % s5
			m5 = "%.1f" % _multi_dps(id, 5)
			eff5 = "%.3f" % (s5 / float(maxi(1, cum5)))
		var aa: String = "✓" if bool(def.get("anti_air", false)) else "—"
		var traits: String = "、".join(GameData.tower_trait_lines(id))
		L.append("| %s `%s` | %s | %d | %.0f | %.1f | %s | %s | %s | %s | %s | %s | %d | %s | %s | %s |" % [
			str(def["name"]), id, str(def["tier"]), int(def["cost"]), float(def["hp"]),
			float(def["range"]),
			("%.2f" % float(def["interval"])) if float(def["interval"]) > 0.0 else "—",
			("%.0f" % float(def["damage"])) if has_dmg else "—",
			d1, d3, d5, m5, _tower_cum_cost(id, 5), eff5, aa, traits,
		])
	L.append("")
	L.append("- 支援／經濟塔（傷害 0）唔計 DPS；增幅塔、破甲塔、金庫塔效果見上表「特點」同 `docs/balance_table.md`。")
	L.append("- 「單體 DPS」用 0 護甲；雙管 Lv3+ 嘅集火（focus）同電塔 Lv3+ 嘅單體加成已計入。")
	L.append("- 「多目標 DPS（估）」未計毒（毒塔）、燃燒（火焰塔 Lv3+）、減速、破甲、標記；只作清場力參考。")
	L.append("- 毒塔 Lv3+ 毒可疊層，實際打單體唔止表入面嘅直接 DPS。")
	L.append("")
	return L


func _section_tower_upgrades() -> Array:
	var L: Array = []
	L.append("## 四、防禦塔升級邊際效益（每級：Δ單體 DPS / 花費）")
	L.append("")
	L.append("| 塔 | 升 Lv | 升級費 | 累計成本 | 傷害倍率 | 單體 DPS | ΔDPS | ΔDPS／金 | 該級效果 |")
	L.append("| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |")
	for id in GameData.TOWER_ORDER:
		var def: Dictionary = GameData.TOWERS[id]
		if float(def.get("damage", 0.0)) <= 0.0:
			continue
		var prev_dps: float = _single_dps(id, 1)
		for lvl in range(2, GameData.MAX_LEVEL + 1):
			var cost: int = GameData.tower_upgrade_cost(def, lvl)
			var dps: float = _single_dps(id, lvl)
			var delta: float = dps - prev_dps
			var eff_txt: String = ""
			if lvl == 3 or lvl == 5:
				eff_txt = str(GameData.level_effect(id, lvl).get("text", ""))
			var ratio: String = "%.4f" % (delta / float(maxi(1, cost)))
			L.append("| %s `%s` | %d | %d | %d | ×%.2f | %.1f | %+.1f | %s | %s |" % [
				str(def["name"]), id, lvl, cost, _tower_cum_cost(id, lvl),
				float(GameData.tower_level_mod(lvl)["damage"]), dps, delta, ratio, eff_txt,
			])
			prev_dps = dps
	L.append("")
	L.append("- 「傷害倍率」未計 Lv3／Lv5 嘅 `level_stat_mult`（有特殊效果時該級唔再乘通用加成）。")
	L.append("- 數值設計目標（見 `docs/balance_targets.md`）：升級每金 DPS 應該同「起新塔」相若或略低（遞減），唔好升級永遠壓倒起塔或者永遠唔值。")
	L.append("")
	return L


func _section_armor_matrix() -> Array:
	var L: Array = []
	L.append("## 五、防禦塔 vs 護甲（扣甲後單體 DPS；Lv1／Lv3／Lv5）")
	L.append("")
	var armors: Array = [0, 1, 2, 4, 6, 7]
	var header: String = "| 塔 | 等級 |"
	for a in armors:
		header += " 甲%d |" % int(a)
	L.append(header)
	var sep: String = "| --- | ---: |"
	for _a in armors:
		sep += " ---: |"
	L.append(sep)
	for id in GameData.TOWER_ORDER:
		var def: Dictionary = GameData.TOWERS[id]
		if float(def.get("damage", 0.0)) <= 0.0:
			continue
		for lvl in [1, 3, 5]:
			var row: String = "| %s `%s` | Lv%d |" % [str(def["name"]), id, lvl]
			for a in armors:
				row += " %.1f |" % _single_dps(id, lvl, float(a))
			L.append(row)
	L.append("")
	L.append("- 毒（無視護甲）同燃燒（無視護甲）唔喺表入面；狙擊塔 Lv3+ 無視護甲所以各甲數值一樣。")
	L.append("- 破甲塔（−4，Lv3 −6，Lv5 −10 下限）同重甲 Lv5（免疫破甲）會改有效護甲。")
	L.append("")
	return L


# ---------------------------------------------------------------------------
# 六、怪獸屬性表
# ---------------------------------------------------------------------------

func _monster_cum_upgrade(type: String, level: int) -> int:
	var total: int = 0
	for lvl in range(2, level + 1):
		var step: int = GameData.monster_upgrade_cost(type, lvl)
		if step < 0:
			break
		total += step
	return total


func _section_monsters() -> Array:
	var L: Array = []
	L.append("## 六、怪獸屬性表（20 種 · Lv1，1★）")
	L.append("")
	L.append("| 怪 | 階 | 總價 | 隻數 | 單隻 HP | 總 HP | 甲 | 速 | 漏血／隻 | 賞金／隻 | 收入／次 | 收入／金 | Lv5 總 HP | Lv5 累計升級費 | Lv5 HP／（召喚＋升級） | 特徵 |")
	L.append("| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |")
	for id in GameData.MONSTER_ORDER:
		var def: Dictionary = GameData.MONSTERS[id]
		var cost: int = GameData.monster_total_cost(id)
		var count: int = GameData.monster_count(id)
		var hp1: float = GameData.monster_max_hp_of(null, id, 1)
		var hp5: float = GameData.monster_max_hp_of(null, id, 5)
		var gain: int = int(def.get("income_gain", 0))
		var inc_per_gold: String = ("%.3f" % (float(gain) / float(maxi(1, cost)))) if gain > 0 else "—"
		var up5: int = _monster_cum_upgrade(id, 5)
		var hp_per_gold: String = "%.2f" % (hp5 * float(count) / float(maxi(1, cost + up5)))
		var traits: Array = def.get("traits", [])
		var trait_txt: String = "、".join(traits) if traits.size() > 0 else "—"
		L.append("| %s `%s` | %s | %d | %d | %.1f | %.1f | %.1f | %.2f | %d | %d | %d | %s | %.1f | %d | %s | %s |" % [
			str(def["name"]), id, str(def["tier"]), cost, count, hp1, hp1 * float(count),
			GameData.monster_armor_of(id, 1), GameData.monster_speed_of(id, 1),
			int(def.get("leak_damage", 1)), int(def.get("bounty", 0)), gain, inc_per_gold,
			hp5 * float(count), up5, hp_per_gold, trait_txt,
		])
	L.append("")
	L.append("- 「總價」= `unit_cost × count`（一次派出）；收入係每次派出永久增加（基礎收入 tick）。")
	L.append("- 特徵：`flying` 只有對空塔打得到；`invisible` 要哨塔照到；`siege`／`bomb`／`breath` 會拆塔；`regen`／`shield`／`heal` 拖時間。")
	L.append("")
	return L


func _section_monster_upgrades() -> Array:
	var L: Array = []
	L.append("## 七、怪獸升級邊際效益（HP 增幅／升級費）")
	L.append("")
	L.append("| 怪 | 升 Lv | 升級費 | 累計升級費 | HP × | 單隻 HP | 總 HP | Δ總 HP | Δ總 HP／金 | 護甲 | 移速 | 該級效果 |")
	L.append("| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |")
	for id in GameData.MONSTER_ORDER:
		var count: int = GameData.monster_count(id)
		var prev_total: float = GameData.monster_max_hp_of(null, id, 1) * float(count)
		for lvl in range(2, GameData.MAX_LEVEL + 1):
			var cost: int = GameData.monster_upgrade_cost(id, lvl)
			var hp: float = GameData.monster_max_hp_of(null, id, lvl)
			var total_hp: float = hp * float(count)
			var delta: float = total_hp - prev_total
			var eff_txt: String = ""
			if lvl == 3 or lvl == 5:
				eff_txt = str(GameData.level_effect(id, lvl).get("text", ""))
			L.append("| %s `%s` | %d | %d | %d | ×%.2f | %.1f | %.1f | %+.1f | %.3f | %.1f | %.2f | %s |" % [
				str(GameData.MONSTERS[id]["name"]), id, lvl, cost, _monster_cum_upgrade(id, lvl),
				float(GameData.monster_level_mod(lvl)["hp"]) * GameData.star_stat_multiplier(1),
				hp, total_hp, delta, delta / float(maxi(1, cost)),
				GameData.monster_armor_of(id, lvl), GameData.monster_speed_of(id, lvl), eff_txt,
			])
			prev_total = total_hp
	L.append("")
	return L


# ---------------------------------------------------------------------------
# 八、出兵收入回本（宏觀）
# ---------------------------------------------------------------------------

func _section_income_payback() -> Array:
	var L: Array = []
	L.append("## 八、出兵收入回本（宏觀）")
	L.append("")
	L.append("假設每 20 秒一次收入 tick（`t < 600`；之後 10 秒）；回本 = 總價 ÷ `income_gain` 個 tick。")
	L.append("")
	L.append("| 怪 | 總價 | 收入／次 | 回本 tick 數 | 回本時間（秒） | 每金收入 |")
	L.append("| --- | ---: | ---: | ---: | ---: | ---: |")
	for id in GameData.MONSTER_ORDER:
		var def: Dictionary = GameData.MONSTERS[id]
		var cost: int = GameData.monster_total_cost(id)
		var gain: int = int(def.get("income_gain", 0))
		if gain <= 0:
			continue
		var ticks: int = int(ceil(float(cost) / float(gain)))
		L.append("| %s `%s` | %d | %d | %d | %.0f | %.3f |" % [
			str(def["name"]), id, cost, gain, ticks, float(ticks) * GameData.INCOME_TICK,
			float(gain) / float(maxi(1, cost)),
		])
	L.append("")
	L.append("### 金庫塔（vault）回本")
	L.append("")
	L.append("金庫每次結算 +5（每級再 +2）；Lv3 每 5 次結算 +8、Lv5 每 3 次結算 +12（平均攤入每 tick）。")
	L.append("")
	L.append("| Lv | 累計成本 | 每次結算平均 +資 | 回本 tick 數 | 回本時間（秒） | 效果 |")
	L.append("| ---: | ---: | ---: | ---: | ---: | --- |")
	for lvl in range(1, GameData.MAX_LEVEL + 1):
		var def: Dictionary = GameData.TOWERS["vault"]
		var per_tick: float = float(def["income_bonus"]) + float(lvl - 1) * 2.0
		var eff: Dictionary = GameData.level_effect("vault", lvl)
		var every: int = int(eff.get("compound_every", 0))
		if every > 0:
			per_tick += float(eff.get("compound_bonus", 0.0)) / float(every)
		var cum: int = _tower_cum_cost("vault", lvl)
		var ticks: float = float(cum) / maxf(0.01, per_tick)
		L.append("| %d | %d | %.2f | %.1f | %.0f | %s |" % [
			lvl, cum, per_tick, ticks, ticks * GameData.INCOME_TICK,
			str(eff.get("text", "")),
		])
	L.append("")
	L.append("- 注意：回本時間係以「未計機會成本」計；金庫要 300 秒左右先回本，對局後段價值較高。")
	L.append("")
	return L


# ---------------------------------------------------------------------------
# 九、基礎波
# ---------------------------------------------------------------------------

func _section_base_waves() -> Array:
	var L: Array = []
	L.append("## 九、基礎波（宏觀節奏）")
	L.append("")
	L.append("首波 %.0f 秒、每 %.0f 秒一波；HP ×%.2f 起、每波 ×%.2f；每 %d 波 +1 甲；移速每波 +%.0f%%（上限 ×%.1f）；每 %d 波漏血 +1（上限 +%d）；賞金倍率 ×%.2f 起、每波 ×%.2f。" % [
		GameData.BASE_WAVE_FIRST, GameData.BASE_WAVE_INTERVAL, GameData.BASE_WAVE_HP_START,
		GameData.BASE_WAVE_HP_GROWTH, GameData.BASE_WAVE_ARMOR_EVERY,
		GameData.BASE_WAVE_SPEED_GROWTH * 100.0, GameData.BASE_WAVE_SPEED_CAP,
		GameData.BASE_WAVE_LEAK_EVERY, GameData.BASE_WAVE_LEAK_CAP_BONUS,
		GameData.BASE_WAVE_BOUNTY_SCALE, GameData.BASE_WAVE_BOUNTY_GROWTH,
	])
	L.append("")
	L.append("| 波 | 時間（秒） | HP 倍率 | 基礎 grunt HP | 甲加成 | 速倍率 | 漏血加成 | 賞金倍率 | 特殊 |")
	L.append("| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |")
	var total: int = GameData.base_wave_total()
	for w in range(1, total + 1):
		var st: Dictionary = GameData.base_wave_stats(w)
		var t: float = GameData.BASE_WAVE_FIRST + float(w - 1) * GameData.BASE_WAVE_INTERVAL
		var grunt_hp: float = round(40.0 * float(st["hp_mult"]))
		var spec: Dictionary = GameData.base_wave_special(w)
		var spec_txt: String = "—"
		if not spec.is_empty():
			var units: Array = spec.get("units", [])
			var parts: Array = []
			for u in units:
				parts.append("%s×%d" % [str(GameData.MONSTERS[u["type"]]["name"]), int(u["count"])])
			spec_txt = "%s（%s）" % [str(spec.get("label", "特殊")), "、".join(parts)]
		L.append("| %d | %.0f | ×%.2f | %.0f | +%d | ×%.2f | +%d | ×%.2f | %s |" % [
			w, t, float(st["hp_mult"]), grunt_hp, int(st["armor_bonus"]),
			float(st["speed_mult"]), int(st["leak_bonus"]), float(st["bounty_scale"]), spec_txt,
		])
	L.append("")
	L.append("- 基礎 grunt 基準 HP = 40（`MONSTERS.grunt.hp`）；特殊怪套用同一波 HP 倍率。")
	L.append("")
	return L
