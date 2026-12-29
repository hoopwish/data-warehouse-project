# 运行手册（Runbook）

> 说明：本手册记录项目 SQL 与脚本的实际执行方式。底层 Hadoop/Hive/Spark/DS/Superset 容器来自本地实验集群（独立仓库，未包含在本仓库 `deploy/` 中），见「已知问题 #5」。

## 1. 前置环境

| 组件 | 版本 / 说明 |
|---|---|
| Docker 网络 | `hadoop-net`；项目目录挂载到 Spark 容器 `/project` |
| HDFS / YARN | 实验集群（`hadoop1-3` 等容器） |
| Hive | 4.0.1（`hive-metastore` + `hive-server2`），元数据库 MySQL 8，库名 `demo` |
| Spark | 4.1.1（镜像 `local/spark:4.1.1-hive4`），容器 `spark`（交互/批处理）与 `spark-thrift`（宿主 10001 → 容器 10000） |
| DolphinScheduler | 3.2.2 standalone（宿主 `http://127.0.0.1:12345`，文件型 H2 元数据） |
| Superset | 6.1（宿主 `http://127.0.0.1:8089`），挂载 `scripts/superset_config.py` 开启中文界面 |

说明：
- 容器内执行 SQL 使用 `/opt/spark/bin/spark-demo`（实验环境提供的 Spark SQL 包装命令）；等价地也可以用 `spark-sql`。`spark-sql` 不在 PATH，需写全路径。
- 宿主机执行 `docker exec spark ...` 时，容器内路径为 `/project/...`。

## 2. 数据生成

```bash
python scripts/gen/gen_all.py
```

产出：
- `data/landing/{order,order_item,payment,refund}/dt=YYYY-MM-DD/<表>_<yyyyMMdd>.csv`（无表头）
- `data/truth/injected_anomalies.csv`（1,098 条注入异常真值）

日期边界：order/order_item 09-01~11-30；payment 09-01~12-01；refund 09-03~12-15。固定种子，重复运行结果逐字节一致。

## 3. ODS 层

```bash
# 建表（4 个 DDL，按需在 spark-demo / Hive 中执行）
sql/ods/ddl/01_create_ods_order.sql
sql/ods/ddl/02_create_ods_order_item.sql
sql/ods/ddl/03_create_ods_payment.sql
sql/ods/ddl/04_create_ods_refund.sql

# 装载（自动按落地目录天数逐日装载 + 文件行数对账）
docker exec spark bash /project/scripts/load_ods_all.sh 20261211
# 可选参数：第 2 个参数为单表 order|order_item|payment|refund，第 3 个参数为每表最多装载天数
```

对账逻辑：期望值来自 CSV 文件行数（`awk 'END{print NR}'`），与 `demo.ods_*` 实际行数、分区数比对，输出 PASS/FAIL。
`demo.ods_load_log` 是 append-only 审计表，重跑会新增记录，**不能用于对账**。

已验收基线：4 张表 378 个分区、284,770 行全 PASS。

## 4. DWD 层

`sql/dwd/ddl/01_create_dwd_order_detail.sql`、`02_create_dwd_payment_detail_di.sql`、`03_create_dwd_refund_detail_di.sql` 每个文件都包含「建表 + `insert overwrite` 覆盖装载」，用 `spark-demo -f <文件>` 执行即可（可重跑）。

已验收基线：

| 表 | 分区 | 行数 | 金额合计 |
|---|---|---|---|
| `demo.dwd_order_detail` | 91 | 143,777 | 4,974,445.73 |
| `demo.dwd_payment_detail_di` | 92 | 64,159 | 4,561,246.27 |
| `demo.dwd_refund_detail_di` | 104 | 3,819 | 234,148.15 |

DWD SQL 使用 Spark 特有函数（如 `try_cast`），只在 Spark 通道执行，**不要在 Hive 里跑**。

## 5. DWS 层

按顺序在 Spark 中执行：

```sql
-- 建表
sql/dws/ddl/01_create_dws_trade_pay_1d.sql
sql/dws/ddl/03_create_dws_trade_pay_user_1d.sql
-- 装载（insert overwrite table ... partition(dt)，可重跑）
sql/dws/ddl/02_load_dws_trade_pay_1d.sql
sql/dws/ddl/04_load_dws_trade_pay_user_1d.sql
```

基线：`dws_trade_pay_1d` 91 行（支付 4,555,899.43 / 订单 63,966 / 退款 212,616.69 / 退款单 3,477）；`dws_trade_pay_user_1d` 59,671 行、91 天、5,000 人。

## 6. ADS 层

按顺序在 Spark 中执行：

```sql
sql/ads/ddl/01_create_ads_trade_daily.sql
sql/ads/ddl/02_load_ads_trade_daily.sql
```

基线：`ads_trade_daily` 91 行 / 8 列；与 DWS 重算逐列 0 差异。

## 7. 质量规则与闭环

### 7.1 R01–R10 贴源规则回测

规则 SQL 位于 `sql/quality/qualitysql/R01.sql ~ R10.sql`，结果与 `data/truth/injected_anomalies.csv` 按业务键比对（R10 按 `dt` 每日数量对齐）。验收表与三个实测坑见 `docs/quality-truth-acceptance.md`。

### 7.2 质量闭环 v1（调度任务）

- 入口：`scripts/run_batch.sh <task1|task2|task3|all> <check_dt> <batch_id> <dt> <batch_time>`
- task1：规则检查 → 写 `dwd_quality_rule_run` / `dwd_quality_check_result`
- task2：违规明细 → issue 生命周期（新建/更新/关闭/复发）→ 写 `dwd_payment_error_detail` / `dwd_payment_error_issue` / `dwd_issue_status_log`
- task3：批次汇总 → `dwd_quality_check_summary`
- 失败阻断：任务非 0 退出即停，下游不执行（DS 依赖链 + 脚本 `set -euo pipefail`）
- 测试钩子：`FAIL_STEP=task1` 环境变量可模拟某一步失败

### 7.3 调度（DolphinScheduler）

- 工作流：`task1 → task2 → task3` 串行依赖；每日 02:00 定时。
- 参数通过 `--hivevar` 传入：`check_dt`、`batch_id`、`dt`、`batch_time`。
- 重试、失败阻断与 HTTP 告警已在本地环境验证（告警接收端为本地 webhook 测试服务）。
- DAG 定义目前保存在 DS 容器内，未随仓库导出（见 known-issues #7）。

## 8. Superset 看板

1. 启动 Superset（挂载 `scripts/superset_config.py` 后中文界面生效；`scripts/superset_zh_pack.py` 为汉化补充脚本）。
2. 建数据集 `bi_trade_daily`（虚拟数据集，直接查 `demo.ads_trade_daily`，SQL 见 README）。
3. 建 5 张图并绑定该数据集：支付金额趋势、支付订单数、支付用户数、退款 vs 净收入、客单价。
4. 组装看板「电商交易日报」。

数据集与看板定义目前保存在 Superset 容器元数据库中，未随仓库导出（见 known-issues #7）。

## 9. 重新验收清单

| 验收项 | 方法 | 期望 |
|---|---|---|
| ODS 行数/分区 | `load_ods_all.sh` 自带对账输出 | 4 表 378 分区 284,770 行 PASS |
| DWD 行数/金额 | `select count(*), sum(...) from demo.dwd_*` | 与第 4 节基线一致 |
| DWS/ADS 对账 | ADS 对 DWS 与公式重算逐列比对 | 0 差异 |
| 质量规则 | R01–R10 对照 truth | 1,098 / 1,098 |
| 看板 | SQL Lab 跑数据集 SQL | 91 行、8 列，合计见 README |
