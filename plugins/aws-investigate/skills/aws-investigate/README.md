# aws-investigate

一個 Claude Code plugin skill，用於調查 AWS 線上環境問題——error、效能劣化、基礎設施異常。

## 功能

- **定期掃描**：彙總 CloudWatch Logs、ALB logs（Athena）、基礎設施指標的錯誤，產出分級報告
- **特定問題調查**：透過 trace ID 追蹤個別 error、分析 exception 內容、追查 root cause 到程式碼
- **資安查案**：查某個 IP 或某把 access key 有沒有存取 AWS，依序查 GuardDuty、CloudTrail、WAF、CloudFront、應用程式 log 與公開情資，並說明每個「查無」有多少證明力
- **自動報告產出**：產出摘要、本文、附錄三層的事件報告，摘要層自成完整結論

### 支援的 AWS 服務

| 服務 | 工具 | 用途 |
| --- | --- | --- |
| CloudWatch Logs | Insights + FilterLogEvents | 應用層 error 分析 |
| ALB Access Logs | Athena | 網路層異常偵測 |
| CloudWatch Metrics | get-metric-statistics | 基礎設施健康監控 |
| ECS | describe-tasks/services | Container crash 診斷 |
| CodePipeline | list-pipeline-executions | 部署關聯比對 |
| GuardDuty、CloudTrail | list-findings、lookup-events／Athena | 資安查案 |
| WAF、CloudFront Logs | Athena／S3 | 資安查案：外部請求與回應 |
| ElastiCache (Redis) | Metrics + CLI | Memory 暴增調查 |

## 安裝

### 透過 Marketplace 安裝（推薦）

先加入 marketplace（若尚未加入）：

```
/plugin marketplace add goodjack/claude-marketplace
```

安裝 plugin：

```
/plugin install aws-investigate@goodjack-claude-marketplace
```

### 手動安裝

若要從本機 checkout 安裝 plugin，請把整個 marketplace repo 加入 Claude Code，再安裝其中的 `aws-investigate` plugin：

```bash
git clone https://github.com/goodjack/claude-marketplace.git
cd claude-marketplace
```

在 Claude Code 中執行：

```
/plugin marketplace add .
/plugin install aws-investigate@goodjack-claude-marketplace
```

不建議只複製 `skills/aws-investigate/` 到 skills 目錄，因為這會跳過 plugin manifest 與 marketplace metadata。

## 首次設定

第一次使用時，skill 會引導你完成互動式設定，產出 `~/.claude/aws-investigate/config.local.yaml`：

1. **AWS profiles** — production/staging 使用哪些 CLI profile
2. **Log group prefix** — CloudWatch log group 探索用的預設前綴
3. **Log 格式對應** — 哪些 log group 使用 Python structlog、哪些用 Nuxt SSR
4. **Athena 設定** — workgroup、ALB table 名稱（選填）
5. **Redis key prefix** — Redis memory 調查用的 key 前綴（選填）
6. **時區** — 報告時間顯示

你也可以手動複製 `config.example.yaml` 為 `~/.claude/aws-investigate/config.local.yaml` 並編輯。

## 使用方式

### 透過 Slash Command 呼叫

```
/aws-investigate scan          # 定期掃描（最近 7 天）
/aws-investigate 69dfb888      # 用 trace ID 追蹤特定請求
/aws-investigate "timeout"     # 調查特定 error keyword
```

### 或讓 Claude 自動偵測

直接描述你想調查的問題：
- 「查一下這週的 production error」
- 「這個 trace ID 69dfb888 發生什麼事？」
- 「Redis memory 在暴增，幫我查」
- 「寫一份 502 error 的事件報告」
- 「這個 IP 有沒有打我們？」

## 設定檔

兩個本機檔都放在 `~/.claude/aws-investigate/`。plugin 升版後安裝目錄會換，放在 skill 目錄外才不會在升版後失聯。skill 會先找 `~/.claude/aws-investigate/`，找不到再找目前版本的 skill 目錄；兩處都沒有時，會從 plugin 快取裡舊版本的 skill 目錄找既有的設定與專案知識，經你同意後複製到新位置（有多份就列出來讓你選，不覆寫新位置已有的檔），都找不到才跑首次設定。

從設定還放在 skill 目錄的舊版本（0.4.0 以前）升級後，請在 14 天內跑一次 skill：Claude Code 會在升版 14 天後清掉舊版本的資料夾，過了這段時間舊設定與專案知識就找不回來。

### `config.local.yaml`

儲存你的環境特定設定。放在 repo 與 skill 目錄外，不會意外 commit 敏感資訊。

欄位說明見 `config.example.yaml`。

### `context.local.md`

`config.local.yaml` 的補充——config 放結構化設定，這裡放 config 裝不下的自由格式知識：log 格式陷阱、trace ID 格式、code path 注意事項、已知雜訊 pattern、歷史案例等。Skill 在 Phase 0 載入此檔案，由 AI 在調查過程中主動維護。

此檔案為**選填**——首次使用時 skill 會提議掃描 codebase 建立基礎版，之後在每次調查中持續更新。沒有它 skill 仍可正常運作，但有了它調查效率會持續提升。

內建調查流程使用 TWN/UTC+8、Python structlog、Nuxt SSR/pino、ASGI/FastAPI、Jira ticket 與摘要、本文、附錄三層的事件報告結構。若實際專案不同，agent 會先依 log / code / config 觀察結果調整當次調查，並把穩定規則記錄到 `context.local.md`。

## 檔案結構

```
aws-investigate/
├── SKILL.md                    # 主 skill 指引
├── config.example.yaml         # 設定範例（附說明）
├── .gitignore                  # 忽略舊版放在這裡的本機檔
├── README.md
└── references/
    ├── setup.md                # 從舊版本搬移與首次設定（沒有設定檔時才用）
    ├── query-basics.md         # CloudWatch 查詢基礎
    ├── periodic-scan.md        # Scan 1-5 完整流程
    ├── investigation-toolkit.md # T1-T5 深入調查工具
    ├── shared-cache-investigation.md # 共用 Redis／快取的歸因順序與已知坑
    ├── known-patterns.md       # 跨組織通用的已知行為
    ├── aws-tools.md            # AWS 診斷工具速查
    ├── security-investigation.md # 資安查案流程（IP／金鑰）
    ├── metrics-charts.md       # CloudWatch 圖表產生模板
    ├── report-guidelines.md    # 報告撰寫指引
    ├── report-template.md      # 報告模板（定期掃描 + 事件）
    └── analysis-principles.md  # 分析判讀原則與陷阱

~/.claude/aws-investigate/
├── config.local.yaml           # 你的本地設定
└── context.local.md            # 專案特定知識（AI 維護）
```

## 前置需求

- 已設定 SSO 或 IAM profile 的 AWS CLI
- CloudWatch Logs、Athena（ALB logs 用）、CloudWatch Metrics 的存取權限
- Claude Code 的 Bash 工具存取權限

## License

MIT
