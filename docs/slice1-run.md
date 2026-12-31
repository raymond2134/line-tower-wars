# Slice 1 單機連線測試指南

目標：一部機跑 1 個 headless server（127.0.0.1）＋ 1 個 client ＋ 3 個 AI，
打通「連線 → 對局 → server 權威結算」。

## 最快：兩個 terminal

Terminal 1（server，預設 127.0.0.1:7777，1 個人類座位，時間到自動完場）：

```bash
~/tools/godot/Godot_v4.8-stable_linux.x86_64 --headless --path ~/line-tower-wars \
  -- --port=7777 --humans=1 --time-limit=180 --overtime=0 --ready-timeout=30
```

Terminal 2（client，有畫面）：

```bash
~/tools/godot/Godot_v4.8-stable_linux.x86_64 --path ~/line-tower-wars -- --connect=127.0.0.1:7777
```

或者唔用 CLI：開 game → 主選單撳「連線測試（localhost）」／按 `O`。

流程：
1. client 自動 HELLO → READY（座位 0＝crimson，其餘 3 個 AI）。
2. 入對局後 tile 操作照舊（Q–W–E–R–T–Y 起塔等），全部經 server `apply_action` 裁決；
   server 拒絕時會有錯誤 toast。
3. 對局中唔可以暫停／重開（只會出提示）；退出＝返主選單並斷線。
4. 完場 → 結算畫面由 server 最終 snapshot／S_MATCH_END 決定名次；
   連線測試局唔計聯賽分、冇銀幣／寶箱／XP，唔改 profile。
5. 結算畫面撳「主選單」返選單；server 完場關機後結算畫面仍會保留。

## Dedicated server build（Linux headless）

已加 export preset「Linux Dedicated Server」（`dedicated_server=true`）。

```bash
~/tools/godot/Godot_v4.8-stable_linux.x86_64 --headless --path ~/line-tower-wars \
  --export-release "Linux Dedicated Server" \
  ~/line-tower-wars/build/server/LaneTowerWarsServer.x86_64
```

跑 exported server（**要加 `--headless`**）：

```bash
build/server/LaneTowerWarsServer.x86_64 --headless --port=7777 --humans=1 --time-limit=900
```

常用 flags（`-- --help` 睇齊）：`--bind=`、`--port=`、`--humans=0..4`、`--max-clients=`、
`--time-limit=`、`--overtime=`（預設 60；正規完結後加時，期間所有操作停止：派怪、起塔、升級、拆除、升怪，亦唔再出基礎波，0 = 關）、`--seed=`、`--ready-timeout=`、`--snapshot-hz=`、`--exit-delay=`、
`--no-exit`、`--match-id=`、`--join-token=`、`--config=file.json`、`--perf-log=auto|on|off`（預設 auto：debug build 且非測試 run 開）、`--no-perf-log`、`--perf-log-dir=DIR`（內檢 CSV 目錄，預設 `user://perf_logs/`；詳見 `docs/perf-log.md`）。

Client 同樣支援 `--perf-log=on|off`、`--no-perf-log`、`--perf-log-dir=DIR`、`--perf-hud`；遊戲中按 **F4** 開關性能 HUD；詳見 `docs/perf-log.md`。

`--humans=0` = 4 個 AI 自動開局（smoke test 用）；`--ready-timeout` 內冇 READY 嘅座位會轉 AI 接管。

## 自動測試

```bash
G=~/tools/godot/Godot_v4.8-stable_linux.x86_64
$G --headless --path ~/line-tower-wars -s res://tests/test_ui_online.gd
$G --headless --path ~/line-tower-wars -s res://tests/test_net_match.gd
```

`test_ui_online.gd`：真 GameServer + main.gd client，覆蓋連線、入局、build action、
server 拒絕、完場結算、唔改 profile、結算返回主選單、重連已開始對局失敗提示、
完場後 server 關閉保留結算畫面。
