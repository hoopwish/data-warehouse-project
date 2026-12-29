# 电商交易离线数仓 MVP

基于模拟电商交易业务的离线数据仓库项目：**Hive 建表 + Spark SQL 计算 + DolphinScheduler 调度 + Superset 看板**，覆盖 ODS → DWD → DWS → ADS 四层，配套数据质量监控闭环（R01–R10 规则 + 真值回测）与 12 个指标的统一口径。

- 数据范围：2026-09-01 ~ 2026-11-30，共 **91 个完整业务日**（支付/退款原始数据另含 12 月的跨期尾巴，按边界隔离）
- 数据规模：ODS 4 张表 378 个分区 **284,770 行**；DWD 3 张明细表；DWS 2 张汇总表；ADS 1 张 8 列日报表 91 行
- 质量规则：10 条（R01–R10），对生成器埋点的 **1,098** 条真值回测命中 1,098，precision / recall 100%（已知注入异常，不代表生产 100%）
- 看板：Superset「电商交易日报」，5 张图，窗口锁定 2026-09-01 ~ 2026-11-30

## 技术栈

| 组件 | 版本 / 作用 |
|---|---|
| Hive | 4.0.1，ODS 外部表与全部分区表元数据（MySQL 8 作 Metastore） |
| Spark SQL | 4.1.1（local 模式 + Hive 支持），全部 DWD/DWS/ADS 加工与质量规则计算 |
| DolphinScheduler | 3.2.2，每日定时、失败重试、下游阻断、HTTP 告警 |
| Superset | 6.1，数据集 + 5 张图 + 看板（中文界面） |
| HDFS / Docker | 实验集群（Hadoop + Docker Compose）与数据着陆区挂载 |

## 架构

```mermaid
flowchart LR
    subgraph SRC["源系统导出文件（生成器 v1，固定种子）"]
        direction TB
        F1["order / order_item<br/>09-01 ~ 11-30"]
        F2["payment<br/>09-01 ~ 12-01"]
        F3["refund<br/>09-03 ~ 12-15"]
    end

    ODS["<b>ODS 贴源层</b>（Hive 外部表）<br/>ods_order / ods_order_item<br/>ods_payment / ods_refund<br/>ods_load_log 装载审计"]
    DWD["<b>DWD 明细层</b><br/>dwd_order_detail（订单商品行）<br/>dwd_payment_detail_di（一笔支付）<br/>dwd_refund_detail_di（一笔退款）"]
    DWS["<b>DWS 汇总层</b>（只存可加量）<br/>dws_trade_pay_1d（dt × 全站）<br/>dws_trade_pay_user_1d（dt × user_id）"]
    ADS["<b>ADS 应用层</b><br/>ads_trade_daily（dt 一天一行）<br/>支付/订单/用户/客单价/退款/净收入/退款率"]
    BI["Superset 数据集 bi_trade_daily<br/>5 张图 + 看板「电商交易日报」"]

    F1 & F2 & F3 -->|"load_ods_all.sh<br/>逐日装载 + 文件行数对账"| ODS
    ODS -->|"清洗 / 标准化 / 保留异常标记<br/>insert overwrite 覆盖"| DWD
    DWD -->|"按 dt 聚合<br/>insert overwrite partition(dt)"| DWS
    DWS -->|"比率 only in ADS<br/>try_divide 防除零"| ADS
    ADS -->|"单一事实源，无 join"| BI

    Q["质量闭环（R01–R10 贴源规则）<br/>规则 → 检查结果 → 异常明细<br/>→ issue 生命周期 → 复查 → 关闭"]
    ODS -.->|"truth 1,098 条回测"| Q
    DS["DolphinScheduler 3.2.2<br/>task1 规则检查 → task2 issue → task3 汇总<br/>失败重试 / 阻断 / 告警"] -.-> Q
```

## 分层与表清单

| 层 | 表 | 粒度（一行 = ？） | 分区 | 行数 | 说明 |
|---|---|---|---|---|---|
| ODS | `demo.ods_order` | 一条订单头 | dt | 91 个分区 | 外部表贴源，不做业务过滤 |
| ODS | `demo.ods_order_item` | 一条订单商品行 | dt | 91 个分区 | 与订单头构成主从 |
| ODS | `demo.ods_payment` | 一笔支付流水 | dt | 92 个分区（含 12-01） | 原始层保留重复、负金额等异常 |
| ODS | `demo.ods_refund` | 一笔退款 | dt | 104 个分区（09-03~12-15） | 同上 |
| ODS | `demo.ods_load_log` | 一次装载记录 | — | append-only | 审计用，**不能拿来对账**（重跑会涨） |
| DWD | `demo.dwd_order_detail` | 一条订单商品行 | dt | 91 分区 / 143,777 行 / 4,974,445.73 | 金额标准化为 `decimal(18,2)`，保留 cast 失败标记 |
| DWD | `demo.dwd_payment_detail_di` | 一笔支付（按 `payment_no`） | dt | 92 分区 / 64,159 行 / 4,561,246.27 | 不做业务过滤；重复投递保留供质量规则识别 |
| DWD | `demo.dwd_refund_detail_di` | 一笔退款（按 `refund_no`） | dt | 104 分区 / 3,819 行 / 234,148.15 | 同上 |
| DWS | `demo.dws_trade_pay_1d` | dt（全站一天一行） | dt | 91 行 | 支付金额 4,555,899.43 / 订单 63,966 / 退款金额 212,616.69 / 退款单 3,477 |
| DWS | `demo.dws_trade_pay_user_1d` | dt × user_id（某用户当天小计） | dt | 59,671 行 / 91 天 / 5,000 人 | 日去重人数由 ADS 再聚合；`dt×user_id` 无重复 |
| ADS | `demo.ads_trade_daily` | dt（一天一行） | dt | 91 行 × 8 列 | 看板唯一数据源 |

> 窗口（91 天）与全期（含 12 月尾巴）是两套口径，指标值见 [docs/metrics-dictionary.md](docs/metrics-dictionary.md)。

## 核心结果

**窗口（2026-09-01 ~ 2026-11-30，91 天，看板口径）**

| 指标 | 值 |
|---|---|
| 支付金额 | 4,555,899.43 |
| 支付订单数 | 63,966 |
| 支付用户数（窗口去重） | 5,000（DWS 用户表日合计 59,671 人天，**不可当窗口 UV**） |
| 客单价 | 71.22 |
| 退款金额（dt ≤ 11-30） | 212,616.69（3,477 单） |
| 净收入（按发生日） | 4,343,282.74 |
| 金额退款率 | 4.67% |

**全期（09-01 ~ 12-15，口径字典）**

支付金额 4,556,127.01 / 支付订单 63,968 / 客单价 71.23 / 退款金额 234,148.15 / 净收入 4,321,978.86 / 金额退款率 5.14% / 订单退款率 5.97% / 平均支付时长 19.96 分钟（每单首笔支付，剔除 64 条负时长）。

**质量规则回测**（[docs/quality-truth-acceptance.md](docs/quality-truth-acceptance.md)）

| 规则 | 含义 | 抓到 / 真值 | precision / recall |
|---|---|---|---|
| R01 | 重复投递（同一 `payment_no` 多行） | 128 / 128 | 100% / 100% |
| R02 | 订单头无明细行（排除 R09 重复单） | 72 / 72 | 100% / 100% |
| R03 | 金额三位小数 | 218 / 218 | 100% / 100% |
| R04 | 支付早于下单 | 64 / 64 | 100% / 100% |
| R05 | 状态回退（CREATED 但有支付） | 64 / 64 | 100% / 100% |
| R06 | 省份编码乱码（排除 R09） | 145 / 145 | 100% / 100% |
| R07 | 负支付金额 | 64 / 64 | 100% / 100% |
| R08 | 支付渠道枚举越界 | 128 / 128 | 100% / 100% |
| R09 | 重复下单 | 72 / 72 | 100% / 100% |
| R10 | 整行全空字符串 | 143 / 143 | 100% / 100% |
| **合计** | | **1,098 / 1,098** | **100% / 100%** |

## 关键设计取舍

1. **口径去重，质量报错，互不替代**：有效支付 E 按 `payment_no` 去重（`row_number() over (partition by payment_no order by dt asc, src_update_time asc) = 1`）后过滤 `pay_status='SUCCESS' and pay_amt>=0`；被排除的重复与负金额仍由 R01/R07 报告——「口径管算不算，质量管报不报」。
2. **日去重指标不可加**：`dws_trade_pay_1d.pay_orders` 按天去重，跨天不能直接相加（91 天 sum=64,091 vs 区间 distinct=63,966，差 125 笔重复投递）；`pay_users` 一天一人一行，ADS 再 `count(distinct user_id)` 成日 UV，窗口 UV 需回到明细重算。
3. **DWS 只落可加量，比率只放 ADS**：客单价、退款率、净收入都在 ADS 用 `try_divide` 计算（防 0/分母为 NULL），不落 DWS。
4. **幂等两层**：存储层 `insert overwrite partition(dt)` 覆盖对应分区；业务层用确定性 ID 生成（`load_id = LD{批次日期}_{表}_{yyyyMMdd}`、`batch_id = batch_{批次日期}_001`），不用 `max(id)+1` 或 `current_timestamp()`。
5. **质量规则必须扫 ODS 贴源层**：R03 的原始金额、R05 的状态、R02 的无明细订单、R09 重复单、R10 全空行在 DWD 里要么没有、要么已被清洗掉；规则按根因归因（先判 R09，再判 R02/R06），否则重复计数。
6. **对账期望值来自原始文件行数**：`ods_load_log` 是 append-only 审计表，重跑会涨，不能拿来和实际行数对账。
7. **BI 单一事实源**：Superset 数据集 `bi_trade_daily` 直接查 `demo.ads_trade_daily`（窗口过滤 + `cast(dt as date)`），不 join DWD，口径只算一次。

## 看板

![电商交易日报](docs/images/dashboard.jpeg)

> 2026-12-29 实测截图：数据集 `bi_trade_daily` 直接查 `demo.ads_trade_daily`（91 行，`sum(pay_users)=59,671`，`sum(pay_amt)=4,555,899.43`，`sum(pay_orders)=63,966`）。

Superset 数据集 `bi_trade_daily`（虚拟数据集）→ 5 张图 → 看板「电商交易日报」（id=1）：

1. 支付金额趋势（日）
2. 支付订单数（日）
3. 支付用户数（日）—— 日值合计 59,671 人天，窗口去重 5,000 人
4. 退款 vs 净收入（日）
5. 客单价（日）

数据集 SQL：

```sql
select cast(dt as date) as dt,
       pay_amt, pay_orders, pay_users, aov,
       refund_amt, net_income, refund_rate_pct
from demo.ads_trade_daily
where dt between '2026-09-01' and '2026-11-30'
order by dt
```

看板定义与调度工作流导出在 `deploy/`（见 [deploy/README.md](deploy/README.md)）。

## 目录结构

```text
.
├── data/
│   ├── landing/              # 生成的着陆区 CSV（被 .gitignore，可重新生成）
│   └── truth/                # injected_anomalies.csv：1,098 条注入真值
├── scripts/
│   ├── gen/gen_all.py        # 四张源表 × 91 天 + 真值清单生成器（固定种子）
│   ├── load_ods_all.sh       # ODS 逐日装载 + 文件行数对账
│   ├── run_batch.sh          # 质量闭环 task1/task2/task3 执行入口（DS 调用）
│   ├── superset_config.py    # Superset 中文界面配置
│   └── superset_zh_pack.py   # Superset 汉化补充脚本
├── sql/
│   ├── ods/{ddl,load}/       # 4 张 ODS 表建表 + 装载模板 + verify_full_load.sql
│   ├── dwd/ddl/              # 3 张 DWD 表建表与装载（01~03）
│   ├── dws/ddl/              # 2 张 DWS 表建表（奇数）+ 装载（偶数）
│   ├── ads/ddl/              # ADS 建表 01 + 装载 02
│   └── quality/              # 质量闭环表与 task1~3；qualitysql/R01~R10.sql 贴源规则
├── docs/
│   ├── images/dashboard.jpeg # Superset 看板截图（2026-12-29）
│   ├── metrics-dictionary.md # 12 指标口径字典（含全期/窗口两套值）
│   ├── quality-truth-acceptance.md
│   ├── runbook.md            # 环境与运行步骤
│   └── known-issues.md       # 已知问题与后续计划
├── deploy/                   # Superset 导出包 + DolphinScheduler 工作流导出
├── archive/                  # 历史版本（不参与当前链路）
└── LICENSE
```

## 快速开始

完整步骤（环境依赖、建表顺序、装载命令、指标体系与质量规则执行）见 [docs/runbook.md](docs/runbook.md)。核心流程：

```bash
# 1) 生成 91 天源数据 + truth（宿主机，固定种子可复现）
python scripts/gen/gen_all.py

# 2) ODS 建表 4 个文件（sql/ods/ddl）后，全量装载并自动对账
docker exec spark bash /project/scripts/load_ods_all.sh 20261211

# 3) 依次执行 DWD（sql/dwd/ddl 01~03）、DWS（sql/dws/ddl 01~04）、ADS（sql/ads/ddl 01~02）
#    每个文件用容器内 spark-demo 执行；DWD/DWS/ADS 均覆盖对应 dt 分区，可重跑

# 4) 质量规则回测：sql/quality/qualitysql/R01.sql ~ R10.sql 对照 data/truth/injected_anomalies.csv
```

## 已知问题与后续计划

- 59 笔已支付订单「有头无行」未进入 `dwd_order_detail`（3,473.78 元，涉及 46 天）——看板已通过 ADS 绕开，根因与修复方案见 [docs/known-issues.md](docs/known-issues.md)。
- R01–R10 目前完成规则 SQL + truth 回测，尚未全部接入 DolphinScheduler 定时任务；现有调度链路是质量闭环 task1~task3（基于支付明细的 v1 规则）。
- 其他见 [docs/known-issues.md](docs/known-issues.md)。

## 说明

- 数据为固定种子生成的模拟数据，不包含任何真实用户或交易信息。
- 项目开发过程中使用了 AI 辅助编写脚手架、SQL 草稿与文档；所有 SQL 均在本地 Hive/Spark/Superset 环境实际执行并通过对账验证（设计决策与取舍由作者负责）。

## License

[MIT](LICENSE)
