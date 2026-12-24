# Design Brief Addendum — collection-redesign v2 變更（2026-12-23）

Raymond 已對 v1 Design Pack 回覆：

1. **揀方向 A「收藏控制台」**。
2. 加入新進度系統（詳見 `docs/design/shards-progression/brief.md`）：新卡要碎片解鎖、最高 5★、寶箱派碎片、滿星後卡碎片轉同級萬能碎片（只可升星、同級）、升級要有確認小視窗顯示屬性差（綠色高亮）同消耗嘅原始／萬能碎片。
3. **接受**開箱後 filter 自動重置去「全部」。
4. **唔要「去揀牌組」入口**；改由牌組頁做單人卡片 preset（3 個），詳見 `docs/design/deck-presets/brief.md`。

需要更新嘅收藏頁設計：
- Header 移除「去揀牌組」按鈕。
- 卡面／grid 加入 locked（未解鎖）、可解鎖、可升星、滿星、5★ 顯示。
- 篩選加入「可解鎖」同「可升星」？由設計決定。
- 卡牌詳情 popup 加入碎片進度、解鎖／升星掣、5★ 屬性；升級確認小視窗規格見 shards-progression。
- 開箱 dock 改為顯示碎片結果（唔再係 copy +1）。
- 保留 v1 其餘方向 A 規格（8×4 全景、三色語意、slim dock、詳情 popup）為基礎。
