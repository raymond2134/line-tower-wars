# Design Brief — 單人卡片 Preset（deck-presets）

- 日期：2026-12-23
- 專案：line-tower-wars（v0.6.0）
- 類型：UI/UX
- 問題／目標：收藏頁唔要「去揀牌組」入口。改為在牌組頁做**單人卡片 preset**：每種類可保存 **3 個 preset**。現在只做單人；雙人 preset 介面可預留位，但今次唔實作功能。
- 使用者／情境：玩家喺牌組選擇畫面砌好 6 塔 + 6 怪嘅牌組，可以存低、載入、覆寫；下次開 game 可以直接揀返。
- 現狀：`scripts/main.gd` 牌組頁（揀 6 塔 + 6 怪、預設牌組、開始對戰）；`scripts/meta.gd` `profile.json`（原子寫入）存現有牌組；README v0.6 牌組說明；screenshots/02_deck.png。
- 限制：
  - 1600×900、Godot 4.8、`_draw()` 自訂向量 UI、Noto Sans TC；唔加 dependency、唔加 bitmap
  - 要保留現有牌組流程（6 塔 + 6 怪、點卡加入／移除、快捷鍵、開始對戰、預設牌組）
  - 3 個 preset slot；單人用；資料入現有 profile.json（要 migration／預設值）
  - 同新解鎖／碎片系統配合：preset 只可以包含已解鎖卡；載入時如有卡未解鎖要點處理？
  - 只出設計文件，唔實作 code
- 成功標準：UI 版面規格、互動流程（存／載入／覆寫／改名？）、狀態（空 slot／已存／使用中／唔夠卡）、資料 schema、edge cases、驗收 checklist。
- 參考／偏好：`/home/raymond/design/taste.md`
- 範圍：In = 牌組頁 preset UI／UX、資料結構、互動；Out = 雙人模式功能、牌組自動推薦、程式實作
