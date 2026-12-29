# 部署与平台定义（deploy/）

本目录保存 Superset 与 DolphinScheduler 的导出定义，便于在本地环境重建看板与调度（数据仍由 `scripts/` 与 `sql/` 重建）。

## superset/

| 文件 | 说明 |
|---|---|
| `dashboard_export.zip` | Superset 原生导出包（看板 id=1 及其关联图表/数据集），可在 Superset 6.x「导入看板」或 `POST /api/v1/dashboard/import/` 导入 |
| `dataset_bi_trade_daily.json` | 数据集 `bi_trade_daily`（id=1）定义（GET `/api/v1/dataset/1`） |
| `dashboard_1.json` | 看板「电商交易日报」（id=1）定义（GET `/api/v1/dashboard/1`） |
| `charts.json` | 全部 5 张图列表（GET `/api/v1/chart/`） |

看板截图：`docs/images/dashboard.jpeg`（2026-12-29 实测，数据集已直接读 `demo.ads_trade_daily`，`sum(pay_users)=59,671`）。

导入提示：Superset 导出包中的数据库连接名/URI 需指向本地 `Spark Demo` 数据源（SQLAlchemy URI 为本地演示地址，导包后如不匹配需在「数据集 → 编辑 → 数据库」重新选择）。

## dolphinscheduler/

| 文件 | 说明 |
|---|---|
| `quality_closed_loop_export.json` | 工作流 `quality_closed_loop` 原生导出（含 processDefinition / 任务 / 依赖关系 / 定时 schedule）；来自 `POST /dolphinscheduler/projects/{project}/process-definition/batch-export`（codes=191688369109792），参数为 `codes` 表单字段 |
| `quality_closed_loop_detail.json` | 工作流详情接口返回（GET `/projects/{project}/process-definition/{code}`） |
| `schedules.json` | 定时配置（cron `0 0 2 * * ? *`，时区 Asia/Shanghai，失败策略 CONTINUE，告警类型 FAILURE） |

工作流结构：`task1_rule_run → task2_issue_lifecycle / task3_summary`（三个 SHELL 任务，`docker exec spark bash /project/scripts/run_batch.sh <step> ${check_dt} ${batch_id} ${dt} "${batch_time}"`）。
导入提示：DS 3.2.2 导入工作流需在「项目管理 → 工作流定义 → 导入工作流」上传 JSON；导出文件里的项目编码/租户/Worker 分组需按目标环境调整。

> 说明：导出文件不包含数据库连接密码；本地环境凭据（DS/Superset 管理账号、Hive MySQL 等）见本地实验环境配置，不在仓库中。
