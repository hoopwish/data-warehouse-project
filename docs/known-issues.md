# 已知问题与后续计划

> 实事求是地记录当前版本未做到位的地方，避免把「跑通」说成「生产可用」。

## 1. `dwd_order_detail` 缺 59 笔「有头无行」的已支付订单

- **现象**：这批订单在 `ods_order` 有订单头（且已支付），但在 `ods_order_item` 没有明细行，`dwd_order_detail` 由订单头 inner join 明细生成，因此进不了 DWD。
- **规模**：共 144 个订单头无明细（其中 72 个是 R09 识别出的重复下单）；受影响的真实订单里 **59 笔已支付，金额合计 3,473.78 元**，分布在 **46 天**。
- **影响**：
  - `dwd_order_detail` 缺这 59 笔，基于它算的用户数会少算；
  - 旧版看板数据集 join `dwd_order_detail`，导致 39 天 `pay_users` 少算（合计 49 人天）；
  - `pay_users` 窗口合计 59,622（旧）vs 59,671（ADS）即来自此问题。
- **已做的缓解**：DWS 用户表 `dws_trade_pay_user_1d` 的 `user_id` 取自 `ods_order`（订单头），不走 `dwd_order_detail`；ADS 与看板数据集改读 `ads_trade_daily`，已修复看板口径。
- **未做**：`dwd_order_detail` 本身仍未补；`dwd_order_di`（订单头表）尚未建。
- **下一步**：设计 `dwd_order_di` 订单粒度明细/累积快照，对无明细的已支付订单保留订单头（明细相关字段置 NULL，并与缺失明细区分），同步修订 DWD 行数与金额对账口径。这是「看板绕开 ≠ 修复」。
- **质量规则对应**：R02（主从断裂）负责报告该问题，不与 R09 重复计数。

## 2. R01–R10 尚未全部接入调度任务

- 现状：`sql/quality/qualitysql/R01.sql ~ R10.sql` 是贴源 ODS 规则，已用 `data/truth/injected_anomalies.csv` 1,098 条真值完成离线回测（precision/recall 100%，见 `quality-truth-acceptance.md`）。
- 调度里跑的是质量闭环 v1（`sql/quality/22_task1_final.sql` 等，基于支付明细的规则 → issue 生命周期 → 批次汇总），**R01–R10 未接到 DolphinScheduler 的每日任务中**。
- 下一步：把 R01–R10 作为规则表接入 task1 的检查执行，写入统一 rule_run/check_result，并配置失败阻断与告警。

## 3. 回测 100% 的边界

- 1,098 条真值来自生成器注入，规则设计时知道异常类型；**不能对外说「生产不漏报」**。
- 回测只作为回归测试集；未知异常的发现需要契约型规则（不写死具体值）、数据剖析、量级/新鲜度监控、跨表对账共同覆盖。

## 4. 看板为草稿状态，未正式发布

- 看板「电商交易日报」当前在 Superset 中为草稿（`published=False`），管理员可见；截图与导出包已更新（`docs/images/dashboard.jpeg`、`deploy/superset/dashboard_export.zip`）。
- 下一步：需要时在看板界面点发布，并把发布状态写进导出。

## 5. 环境搭建脚本未入仓

- 本项目运行依赖实验环境（Hadoop + Hive 4.0.1 + Spark 4.1.1 + DolphinScheduler 3.2.2 + Superset 6.1，容器位于 `hadoop-net` 网络，`/project` 挂载本仓库）。
- 对应的 docker compose 配置属于单独的实验集群仓库（含本地路径与演示密码），**未整理进本仓库的 `deploy/`**；`docs/runbook.md` 目前写的是运行步骤和前置条件，不是一键启动脚本。
- 下一步：整理最小可复现的 compose/初始化脚本（去敏、参数化）到 `deploy/`，并验证从零启动。

## 6. 只有全量装载，没有增量/迟到数据处理

- ODS 目前按批次重刷全量 91 天（幂等覆盖）；真实生产需要日增量、迟到数据（如 12-01 才支付的 2 笔 11-30 订单）回刷影响分区、上下游依赖与补数流程。
- 12 月尾巴（12-01 支付 2 笔 227.58；12-01 起退款 41 笔 2,696.62）被窗口截断，按发生日口径 12 月净收入为负（-2,286.26）——这是选「发生日」口径的必然结果，不是数据错误。

## 7. 平台定义已导出，但未做过「空环境导入验证」

- 已导出：`deploy/superset/`（数据集/看板 JSON + 原生导入包 `dashboard_export.zip`）、`deploy/dolphinscheduler/`（工作流 `quality_closed_loop` 导出 JSON + 定时配置）；说明见 `deploy/README.md`。
- 未验证：还没有在全新 Superset/DS 上实际导入走一遍。Superset 导出包中的数据库连接 URI、DS 导出里的项目/租户/Worker 分组需要按目标环境调整。
- `docs/runbook.md` 与 `deploy/` 不包含本地容器的 compose 配置（见 #5）。

## 8. `sql/quality` 目录历史文件较多

- `sql/quality` 下有 20 多个编号文件（早期试验、迁移、v1/v2 并行）；当前调度实际使用 `22_task1_final.sql`、`23_task2_final.sql`、`24_task3_final.sql`，R01–R10 在 `qualitysql/`。
- 已补 `sql/quality/README.md` 逐类说明哪些是最终链路、哪些是过程文件；物理归档到 `archive/` 尚未做（为免误移影响复现，留待后续整理）。
