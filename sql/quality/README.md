# sql/quality 文件说明

> 历史上做过多次迭代（v1 闭环 → spark 校验 v2 → 贴源 R01–R10），目录里同时保留了最终链路与过程文件。

## 当前调度实际使用（最终链路）

| 文件 | 作用 |
|---|---|
| `22_task1_final.sql` | task1：规则级检查（读 `dim_quality_rule` 与支付明细 → 写 `dwd_quality_rule_run`、`dwd_quality_check_result`） |
| `23_task2_final.sql` | task2：违规明细 → issue 生命周期（新建/更新/关闭/复发）→ `dwd_payment_error_detail`、`dwd_payment_error_issue`、`dwd_issue_status_log` |
| `24_task3_final.sql` | task3：批次汇总 → `dwd_quality_check_summary` / `v_quality_batch_summary` |

由 `scripts/run_batch.sh` 调用（`<task1|task2|task3|all> <check_dt> <batch_id> <dt> <batch_time>`），DolphinScheduler 工作流与之一一对应。

## R01–R10 贴源规则

| 文件 | 作用 |
|---|---|
| `qualitysql/R01.sql` ~ `R10.sql` | 10 条贴源 ODS 异常检测规则（回测结果见 `docs/quality-truth-acceptance.md`） |

> R01–R10 目前是规则 SQL + truth 回测，尚未接入 DS 每日任务（known-issues #2）。

## 基础表 DDL / 种子数据

| 文件 | 作用 |
|---|---|
| `10_create_quality_rule.sql`、`12_insert_qulity_rule.sql` | 规则维度表 `demo.dim_quality_rule` 及种子规则 |
| `09_create_quality_rule_run.sql`（及 `18_create_spark_check_result.sql` 的 v2 表） | 检查执行日志与结果表 |
| `03_create_payment_error_detail.sql`、`04_create_payment_error_issue.sql`、`14_create_issue_verify.sql`、`15_create_issue_status_log.sql`、`17_final_quality_check.sql`、`migrations/20261207_stage_partitioned.sql` | 异常明细 / issue / 复查 / 状态流水 / 阶段表 / 汇总表等 |

## 过程文件（历史迭代，保留备查）

`01`、`02`、`05`~`08`、`11`、`13`、`16`、`19`、`20`、`21`、`25` 等编号文件为早期探索版本（初始质量表、单条规则示例、支付错误样例、旧版 task1/task2 等），不参与当前调度链路的执行；后续整理到 `archive/` 并在本表更新。
