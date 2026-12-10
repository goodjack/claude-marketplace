---
name: laravel-upgrade
description: Laravel 專案版本升級的雙軌方法論與 laravel-upgrade 版本快照 repo 的維護規則。觸發時機：任何 Laravel 升級任務（升版、跟進官方 skeleton、比對兩版 skeleton 差異、維護版本快照 repo）開工前載入。
---

# Laravel 升級雙軌方法論

## 升級流程

- Laravel 升級一律雙軌：官方 upgrade guide 處理行為破壞，版本快照 repo 的 diff 處理結構演進。
- 版本快照 repo：[goodjack/laravel-upgrade](https://github.com/goodjack/laravel-upgrade)，每個 Laravel 版本一個分支，內容是該版官方 skeleton。比對兩版的結構差異：`git -C <快照 repo> diff origin/<舊版號> origin/<新版號>`。以下用 `<快照 repo>` 代表這個 repo 的本機 clone 路徑，例如先 `git clone https://github.com/goodjack/laravel-upgrade.git ~/src/laravel-upgrade`，再把 `<快照 repo>` 換成 `~/src/laravel-upgrade`。
- 每版兩段式 commit（不可違反）：先「相容升級」後「skeleton 採用」。分開才能單獨 revert 結構變更。
- 套 diff 時分三類處理：
  - skeleton 演進：照搬。
  - 專案客製：搬運不覆蓋，搬運點列給使用者 review。
  - 專案自有物（tests、phpunit.xml 等）：跳過不套，除非專案已決定跟進。

## 快照 repo 維護

- 主線每版一個 `laravel new --no-interaction` 快照（官方預設即基準線，預設換了就跟著換），並照舊補上 Sail，實際指令記在 commit message。
- starter kit 等變體開變體分支（沿用既有 `-react`／`-vue` 這類後綴慣例），不進主線。
- 自己維護快照時，fork 一份再照上面兩條補版本分支。

## 前置檢查

- 快照 repo 的最新版本可能落後於升級目標。開工前先 `git -C <快照 repo> fetch`，再跑 `git -C <快照 repo> branch -r | grep -E 'origin/[0-9]+\.[0-9]+\.[0-9]+$' | sort -V | tail -1` 確認最新的版本快照分支（只看純版本號分支，master、變體與 Dependabot 分支不算）。目標版本還沒有快照時，照「快照 repo 維護」補齊再開工。
