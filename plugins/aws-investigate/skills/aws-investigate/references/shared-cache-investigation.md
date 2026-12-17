# 共用 Redis／共用快取查案

用途：一個 Redis（ElastiCache）同時給多個服務或產品使用，記憶體、key 數或流量出現異常時，用來找出「是誰、從哪次變更開始、為什麼」。目標是在掃程式碼之前，先用指標與部署紀錄把嫌疑縮到單一服務，並用三個獨立來源的數字對上才定案。

`investigation-toolkit.md` 的 T5 處理「單一服務的 Redis 暴增」：確認成長類型、命令類型、key 前綴、流量比值。本檔補的是 T5 之前的歸因：多個服務共用一個 Redis 時，先決定要對哪個服務跑 T5。

目錄：
1. 歸因順序
2. 指標分型：三種成長型態
3. 轉折點定位與清除事件指紋
4. 外部觸發驗證
5. 三方對帳
6. 已知坑
7. 住戶對照表（寫在 `context.local.md`）

時區、Insights 與 FilterLogEvents 的時間單位這類跨流程共用的陷阱見 `query-basics.md`「執行環境陷阱」，本檔不重複。

---

## 1. 歸因順序

照下面順序查，除了第 2 步寫明的分支，前一步沒做完不跳下一步：

1. **指標分型**：從 CloudWatch 判斷是哪一種成長（第 2 節）。分型決定後面要找哪一類變更。
2. **部署紀錄鎖定服務**：拿轉折點（第 3 節）對照所有住戶服務的部署完成時間，找出時間吻合的那幾個。上線時間的認定見第 6 節「commit 時間不等於上線時間」。轉折點附近沒有任何住戶部署時，不硬挑時間最近的那次，改先做第 3 步鎖定住戶，再照第 4 節查那個住戶的外部觸發（爬蟲、批次、新的呼叫方）。
3. **縮小到單一 DB 或 key 前綴**：用住戶對照表（第 7 節）與 `INFO keyspace`、key 前綴取樣，確認成長落在哪個服務的 DB 或前綴。
4. **最後才掃程式碼**：只對已鎖定的服務、已鎖定的部署區間查，例如 `git log -S '<關鍵字>' <上一版>..<這一版>`。

為什麼要照這個順序：多個服務共用時，先掃程式碼等於把所有住戶的所有變更都讀一遍，成本最高、也最容易「看到合理解釋就停」。指標分型與部署時間是便宜又能大幅縮小範圍的證據，先用它們排除大部分住戶。歸因中途若部署紀錄跟程式碼推論對不上，以部署紀錄為準重新推，不硬拗程式碼的解釋。

---

## 2. 指標分型：三種成長型態

同時拉 `CurrItems`（key 筆數）與 `BytesUsedForCache`（快取使用的記憶體），分段比較。有明顯週內週期（平日與週末流量不同）時，用週平均比較前後兩段，避免把週期起伏當成轉折。

| 型態 | CurrItems | BytesUsedForCache | 常見原因 |
| --- | --- | --- | --- |
| key 筆數累積 | 持續上升 | 跟著上升，平均每筆大小穩定 | 新 key 沒設過期時間、每個請求都產生新 key |
| value 膨脹 | 持平 | 上升 | 同一批 key 存的內容變大，例如快取了更完整的物件 |
| 集合型 key 內部長大 | 持平或幾乎不動 | 上升 | List、Set、Hash、Sorted Set 這類 key 不斷加成員，筆數不變 |

- **平均每筆大小**：BytesUsedForCache / CurrItems。比較轉折前後的值，比單看總量更快分出前兩型。
- **第三型不會反映在 CurrItems**：只看筆數會誤判成「沒有新 key，所以不是快取問題」。懷疑第三型時用 `redis-cli --bigkeys` 或 `--memkeys` 找最大的幾個 key，再用 `MEMORY USAGE <key>` 與對應的長度指令（`LLEN`、`SCARD`、`HLEN`、`ZCARD`）確認。
- **`--bigkeys`、`--memkeys` 也會加重負載**：它們用 `SCAN` 走完整個 keyspace，並對每個 key 多下指令，key 多時 `EngineCPUUtilization` 會明顯上升，共用 Redis 會影響所有住戶。加 `-i 0.1` 讓每批之間暫停，有 replica 時優先對 replica 執行。
- **看有沒有設過期時間**：`INFO keyspace` 每個 DB 會列 `keys` 與 `expires`。某個 DB 的 `expires` 遠少於 `keys`，代表那個住戶有大量 key 沒設過期時間，是第一型最常見的原因。
- 線上環境一律用 `SCAN` 系列，不用 `KEYS`。

---

## 3. 轉折點定位與清除事件指紋

**由粗到細找轉折點**：先用日粒度看幾週的全貌，找出階梯或斜率改變的那幾天；在轉折附近改用小時粒度；最後在那一兩個小時內改用 5 分鐘粒度。一開始就拉 5 分鐘粒度看長區間，雜訊會蓋掉轉折，查詢量也大。

**清除事件的指紋**：記憶體曲線突然往下掉的那一刻，同時看 CurrItems 掉了多少。

- 每筆被清掉的 key 平均大小：BytesUsedForCache 掉的量 / CurrItems 掉的筆數。
- 拿這個平均大小去比對各 key 前綴的取樣大小，通常能反推是哪一類 key 被清掉。
- 掉落的時間點本身也是線索：剛好在某服務部署完成時掉，多半是那個服務啟動時清了自己的快取；整點或固定間隔掉，多半是排程；分散的小幅下降多半是過期時間到了。
- 確認是不是有人手動清除或 failover 時，查 ElastiCache events，注意保留期限（第 6 節）。`describe-events` 不帶時間參數時只回最近 1 小時，空結果不能當成「沒有發生」，一定要指定時間範圍與對象：

  ```bash
  aws elasticache describe-events --source-type cache-cluster --source-identifier {node} \
    --start-time {轉折前} --end-time {轉折後} --profile {profile}
  ```

---

## 4. 外部觸發驗證

懷疑是爬蟲、批次或某個外部呼叫方觸發快取大量寫入時，用 ALB log（Athena）驗證：

- 用 path 與 user-agent 分組，找出轉折時段突然出現、或量明顯放大的組合。
- **RequestCount 平坦不是反證**：幾百筆打到高基數路徑的請求，淹在整體請求量的基線裡看不出來，但每筆都可能寫進一個新的快取 key。要看該組合的回應大小總和（`sent_bytes`）與請求的 path 有幾種不同值，而不只看請求數。
- 驗證到可疑來源後，比對它的請求時段與第 3 節的轉折點是否吻合。

---

## 5. 三方對帳

定案前，三個獨立來源的數字要對得上。ElastiCache 的指標以節點為單位，三方都只取 primary 節點：replica 的 `NetworkBytesIn` 含 primary 送來的複寫資料，跟用戶端寫入是兩回事；cluster mode 開啟時把各分片的 primary 加總。

| 來源 | 量什麼 |
| --- | --- |
| 記憶體階梯 | 轉折前後 BytesUsedForCache 增加的 MB 數 |
| 寫入流量 | 同一時段 `NetworkBytesIn` 高出平常基線的量 |
| 內容估算 | 可疑 key 前綴的筆數 × 取樣得到的每筆平均大小 |

- 三者在同一個數量級、大致吻合，才把歸因寫成結論。
- 有一方差很多時，代表還有別的住戶或別的機制在貢獻，先查清差額再定案；報告寫明哪一方對不上、差多少、還在查什麼。
- 寫入流量含協定開銷與覆寫，通常會比記憶體增加的量大一些。明顯比記憶體增加的量小時，先排除兩種不靠寫入流量就會長記憶體的情況，再推論有其他來源：
  - 小 value 的 key 大量累積：每個 key 有固定的結構開銷，value 很小時每筆佔的記憶體可能比寫入的位元組還多。用 `MEMORY USAGE <key>` 對照實際 value 長度。
  - 集合型 key 編碼轉換：成員數或成員大小超過 listpack 上限時會轉成 hashtable 或 skiplist，記憶體一次跳好幾倍。用 `OBJECT ENCODING <key>` 確認。

---

## 6. 已知坑

| 坑 | 說明 | 怎麼避免 |
| --- | --- | --- |
| commit 時間不等於上線時間 | commit 與 merge 到主分支之後，可能隔好幾天才部署 | 依序取：部署流水線的完成時間，或 ECS deployment、task definition 的時間；都查不到才退回 release 分支的 merge 時間，報告標明「以 merge 時間推估」 |
| 應用層的快取新鮮度不等於 Redis 的過期時間 | 很多快取框架的「多久算過期」只控制讀取時要不要重算，寫進 Redis 的 key 是否帶 TTL 由儲存層的另一個設定決定 | 歸因到某個快取時，直接到 Redis 抽樣 `TTL <key>` 確認，不靠讀程式碼裡的快取時間設定推論 |
| ElastiCache events 只保留 14 天 | 超過就查不到 failover、重啟、手動操作紀錄 | 轉折點較久遠時，改從部署紀錄與指標推斷，報告標明 events 已過保留期 |
| 部署流水線的執行歷史有保留上限 | 歷史太久或執行次數太多時，早期紀錄會被淘汰 | 上限以官方 quotas 為準；查不到時改用 git 的 release tag 或 merge 紀錄 |
| ECS 服務只列出目前的 deployment | `describe-services` 看不到已經被取代的舊 deployment | 舊的部署時間改從流水線歷史、service events 或 task definition 的註冊時間推 |
| 本機 CLI 輸出的時間帶當地時區 | 部分 AWS CLI 回傳的 Timestamp 會換成本機時區，跟 CloudWatch 與 log 的 UTC 混用就會對錯時段 | 所有時間先統一成 UTC 再比對，報告寫時間時標時區 |
| `KEYS` 會卡住線上 Redis | 單執行緒的 Redis 在大量 key 時執行 `KEYS` 會阻塞其他請求 | 一律用 `SCAN`、`--scan`、`--bigkeys`；後兩者也會加重負載，加 `-i 0.1`，有 replica 時對 replica 執行 |

---

## 7. 住戶對照表（寫在 `context.local.md`）

歸因第 2、3 步需要知道「這個 Redis 上住了哪些服務、各自用哪個 DB 或 key 前綴、部署紀錄去哪裡查」。這張表是組織專屬資訊，寫在 `context.local.md` 的「共用快取住戶對照」一節，不寫進本 skill。

建議欄位：

| 欄位 | 說明 |
| --- | --- |
| Redis cluster 或節點 | CloudWatch 的 `CacheClusterId`，註明哪個是 primary |
| 環境 | 例如 Staging、Production |
| DB 編號或 key 前綴 | 這個住戶用哪個 DB、或在共用 DB 裡用哪個前綴 |
| 服務或 repo | 寫入這些 key 的程式在哪裡 |
| 部署紀錄來源 | 流水線名稱或 release 分支 |
| 是否設過期時間 | 已知有沒有設 TTL，與最後確認的日期 |

- 表不存在時，第一次查案先用 `INFO keyspace`、key 前綴取樣、各服務的 Redis 連線設定把它建起來，查完寫回 `context.local.md`。
- 每次查案發現對照表跟實際不符，當場更新該列。
