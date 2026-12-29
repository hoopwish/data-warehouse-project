# 质量规则真值验收报告（R01–R10）

- 规则 SQL：`sql/quality/qualitysql/R01.sql` ~ `R10.sql`
- 真值：`data/truth/injected_anomalies.csv`（由生成器 `scripts/gen/gen_all.py` 注入并产出），共 **1,098** 条
- 对账方式：规则抓到 vs 真值（business_key；R10 无业务键按 `biz_date` 每日数量对齐）
- 口径：precision = 命中 / 规则抓到；recall = 命中 / 真值
- 说明：这是**已知注入异常的回测结果**，不代表真实生产未知异常也能 100% 发现（见文末「局限与反思」）

## 验收总表

| 规则 | 检测层 / 条件 | 规则抓到 | 真值 | 命中 | 误报 | 漏报 | precision | recall |
|---|---|---|---|---|---|---|---|---|
| R01 重复投递 | ODS/DWD payment：同一 `payment_no` 多行（全表，不去 E 过滤） | 128 | 128 | 128 | 0 | 0 | 100% | 100% |
| R02 主从断裂 | `ods_order` 无 `ods_order_item` 行，且排除 R09 重复单 | 72 | 72 | 72 | 0 | 0 | 100% | 100% |
| R03 金额三位小数 | `ods_order.total_amt` 匹配 `^-?[0-9]+[.][0-9]{3,}$` | 218 | 218 | 218 | 0 | 0 | 100% | 100% |
| R04 支付早于下单 | `ods_payment` join `ods_order`：`pay_time < order_time` | 64 | 64 | 64 | 0 | 0 | 100% | 100% |
| R05 状态回退 | `ods_order.order_status='CREATED'` 且存在支付流水 | 64 | 64 | 64 | 0 | 0 | 100% | 100% |
| R06 编码乱码 | `ods_order.province_code` 非 6 位数字，且排除 R09 重复单 | 145 | 145 | 145 | 0 | 0 | 100% | 100% |
| R07 负支付 | `ods_payment.pay_amt < 0`（**不加**“无退款”条件） | 64 | 64 | 64 | 0 | 0 | 100% | 100% |
| R08 枚举越界 | `ods_payment.pay_channel='UNKNOWN'` | 128 | 128 | 128 | 0 | 0 | 100% | 100% |
| R09 重复下单 | `ods_order` 除 `order_no` 外全字段相同，保留最早，标后者 | 72 | 72 | 72 | 0 | 0 | 100% | 100% |
| R10 整行全空 | `ods_order_item` 全字段为空串；按 dt 每日数量对齐（73 天） | 143 | 143 | 143 | 0 | 0 | 100% | 100% |
| **合计** | | **1,098** | **1,098** | **1,098** | **0** | **0** | **100%** | **100%** |

## 三个必须会讲的坑（实测）

1. **规则要落在贴源 ODS，不在 DWD**
   - R03 的 `total_amt`、R05 的 `order_status`、R02 无明细的订单头、R09 重复单、R10 全空行在 DWD 里要么没有、要么被 inner join 丢掉。
   - 用 DWD 验规则 = 证据已经被清洗掉。

2. **归因去重：同一坏数据会撞多条规则**
   - R09 生成的 72 个重复订单头**没有明细行** → 若 R02 直接写“订单无明细行”会抓到 **144**（多 72 个，precision 50%）。先识别 R09，重复单不计入 R02 → 72/72。
   - 其中 1 个重复单复制了乱码 `province_code` → R06 直接查非法省份抓到 **146**，排除 R09 重复单后 145/145。
   - 做法：按**根因**归因，同一订单先判重复下单，再判主从/乱码。

3. **不盲信备注文字：R07 备注“负支付无退款”是错的，有退款的负支付仍不是正常数据**
   - 64 笔负支付里 **4 笔确实有退款**（`P00062719`/`P00048663`/`P00011674`/`P00061786`）。
   - 若规则写“负支付且无退款”只抓到 **60**，recall 93.75%，漏这 4 笔。
   - 例 `P00062719`：订单应付 77.87；支付 `-77.87` SUCCESS（负收款）；8 天后退款 `+77.87` SUCCESS（又付出一笔）。两者不抵消，净流出 154.74，比“负支付无退款”更异常。
   - 结论：**退款不会冲正负支付**；R07 判定口径 = `pay_amt < 0`（64/64）。备注与数据不一致是生成器文字缺陷，已在报告记录。

## 典型 SQL 片段（ODS）

```sql
-- R02（排除 R09 重复单）
with r09 as (
  select order_no from (
    select order_no, row_number() over (
      partition by user_id,item_cnt,total_amt,discount_amt,freight_amt,payable_amt,
                   channel_code,province_code,order_time,order_status,src_update_time,dt
      order by order_no
    ) rn from demo.ods_order
  ) t where rn > 1
)
select distinct o.order_no
from demo.ods_order o
left anti join demo.ods_order_item i on o.order_no = i.order_no
left anti join r09 on o.order_no = r09.order_no;

-- R07
select distinct payment_no from demo.ods_payment
where cast(pay_amt as decimal(18,2)) < 0;

-- R10（按日对齐）
select dt, count(*) cnt from demo.ods_order_item
where concat_ws('', order_no,item_id,sku_id,qty,unit_price,item_amt,item_discount) = ''
group by dt;
```

## 局限与反思：「带着答案找问题」

- 这份 100% 是**已知注入异常的回测结果**，不代表真实生产未知异常也能 100% 发现。
- 我们的 10 条规则设计时知道异常种类和真值；真实企业没有 truth CSV，规则来自数据契约、业务约束、监控与抽查，不是照着答案写。
- **可推广的契约型规则**（掌握不变量，能抓未知变体）：R01 主键重复、R03 金额精度、R04 时间先后、R05 状态与支付一致性、R06 编码格式（非 6 位数字都抓，不是写死"髀夸鏈"）、R07 负金额、R08 枚举白名单、R09 重复下单、R10 整行空。
- **面向验收对齐的取舍**（必须说明，不能假装天然）：R07 因真值与备注冲突改为「负支付金额」，需业务确认；R02/R06 排除 R09 是「规则优先级/根因归因」，生产要显式配置，不是为了让分数好看；R10 因业务键为空只能按 dt 数量核对。
- 生产补充手段：数据剖析（分布/空值/重复/枚举漂移）、量级/新鲜度监控、跨表对账、抽样审计、人工反馈；truth 回测只作为回归测试集。
- 面试说法：不能把「回测 100%」说成「生产不漏报」；要讲清回测的边界与未知异常发现机制。

## 30 秒版总结

> 我们在 ODS 贴源层给 R01–R10 写了异常检测规则，用生成器埋点的 1,098 条真值做回测，最终 10 条规则 precision / recall 都是 100%。关键不是 SQL 写完就报 100%，而是三个口径：规则必须扫贴源全表，不能在 DWD 或指标口径 E 上查；重复下单会连带触发主从断裂和乱码，要按根因归因避免重复计；真值备注与数据不一致时（R07 4 笔负支付有退款）以数据为准并把差异写进报告。
