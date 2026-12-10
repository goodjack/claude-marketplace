# goodjack-claude-marketplace

goodjack 的個人 Claude Code plugin marketplace。

## 安裝

```bash
/plugin marketplace add goodjack/claude-marketplace
```

或使用本地路徑：

```bash
/plugin marketplace add ./path/to/goodjack-claude-marketplace
```

## 可用 Plugins

### code-review

統一程式碼審查工具，支援 PR review、local review、CI 自動化審查。

包含以下 skills：
- **review** — 統一程式碼審查，支援 PR review（行級 GitHub comments）和 local review（終端機輸出），CI 環境自動偵測
- **addressing-pr-reviews** — 處理收到的 PR review 留言：盤點未解決 threads、查證宣稱、分類採納/反駁、回覆 reviewer、修正 push 並 resolve

### aws-investigate

AWS 線上環境調查工具——error 分析、效能劣化追查、基礎設施異常診斷、資安查案。

包含以下 skills：
- **aws-investigate** — 調查 AWS 線上環境的 error、效能劣化、基礎設施異常，支援定期掃描（彙總+篩選+報告）、特定問題調查（trace 追蹤+root cause 分析）與資安查案（某個 IP 或金鑰有沒有存取、打到哪、回了什麼）

### writing-style

文件與長回覆的寫作風格指南，依據 Google／Microsoft Style Guide、NN/g 掃描閱讀研究與教育部《重訂標點符號手冊》等公開來源整理。

包含以下 skills：
- **writing-style** — 寫給人讀的文件、長回覆、Jira 單、GitHub Issue 或 PR 說明時的寫作規範。目標是好讀，不失真是底線：開頭前兩句講全貌與要讀者做的事；段落約三行、段首粗體方便掃讀；不貼證據標籤；書面短語標題；術語用讀者平常講的詞；細節預設收合；操作步驟照做不用判斷；依內容選條列、表格、圖或時間線。附各類文件骨架與畫圖寫法（Graphviz、Mermaid）。

包含以下 hooks：
- **台灣用語檢查**（PostToolUse，Edit/Write）— 寫檔後自動掃描目標檔案中的中國用語，發現時以提醒回饋給模型修正；advisory 不阻擋，詞表本體與刻意舉例等合法引用由模型自行判斷。詞表全表見 skill 的 `references/taiwan-terms.md`，hook 使用可機械比對的高頻子集
- **文件形狀檢查**（PostToolUse，Edit/Write，只看 `.md`）— 檢查模型讀了規則也常守不住的事：開頭長度（第一個 `##` 之前超過 400 字元）、正文用符號串接語意、破折號與分號是否過量、段落超過約三行（預設 120 字，條列與行內程式碼不計）、可能畫不出來的圖區塊名稱；另可用環境變數啟用 Mermaid 舊版相容與給人讀的部分長度檢查。advisory 不阻擋；給 AI 讀的檔（memory、handoff、AGENTS.md、CLAUDE.md、PROJECT-STATE.md）不檢查。

### research-methods

高槓桿研究與判斷的方法：先立基準、查證共識、跨模型家族交叉研究。三支 skill 會互相引用，所以包在一起。

包含以下 skills：
- **reference-first** — 基準先行：先查權威共識的理想做法當基準，再對手上資料做差距分析，不讓資料可得性改寫問題定義；偏離基準一律明示替換理由、效度損失與撤回條件
- **consensus** — 查證某主題當前的官方與社群共識，主動找反例，輸出校準過的信心等級；「沒有共識」也是合格答案
- **cross-model-research** — Claude、Codex（GPT）、Gemini 三個模型家族各自獨立研究、全文互讀並表態、整合成唯一一份、三家各自審查後交使用者裁決；附三家各自怎麼開獨立對話（直接用 CLI 或用 Orca）

### laravel-upgrade

Laravel 版本升級的雙軌方法論。

包含以下 skills：
- **laravel-upgrade** — 官方 upgrade guide 處理行為破壞，[版本快照 repo](https://github.com/goodjack/laravel-upgrade) 的 skeleton diff 處理結構演進；每版先「相容升級」後「skeleton 採用」兩段式 commit，diff 分 skeleton 演進、專案客製、專案自有物三類處理

## 安裝特定 Plugin

```bash
/plugin install <plugin-name>@goodjack-claude-marketplace
```

## 版號管理

每個 plugin 的 `plugin.json` 都有 `version` 欄位，遵循 [Semantic Versioning](https://semver.org/lang/zh-TW/)。發版流程：

1. 更新該 plugin 的 `.claude-plugin/plugin.json` 的 `version`
2. Commit & merge 到 main
3. 在 repo 根目錄執行下面的指令，`PLUGIN_NAME` 換成 `plugins/` 底下的 plugin 目錄名（例如 `writing-style`）：

   ```bash
   claude plugin tag --push plugins/PLUGIN_NAME
   ```

當 plugin 之間有相依關係時，可在 `dependencies` 中限制對方的版本範圍，避免上游破壞性更新影響下游。詳見 [Plugin Dependencies](https://docs.claude.com/zh-TW/docs/claude-code/plugin-dependencies)。
