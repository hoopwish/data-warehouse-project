set spark.sql.session.timeZone=Asia/Shanghai;

create table if not exists demo.dwd_payment_detail_di(
    payment_no           string        comment '支付流水号（粒度：一笔支付）',
    order_no             string        comment '订单号',
    pay_channel          string        comment '支付渠道 ALIPAY/WECHAT/CARD',
    pay_amt              decimal(18,2) comment '实付金额（负数原样保留，不做业务过滤）',
    pay_time             timestamp     comment '支付成功时间',
    pay_status           string        comment '支付状态',
    src_update_time      timestamp     comment '源系统更新时间',
    is_amt_cast_failed   int           comment '金额转不出来标记',
    is_amt_precision_lost int          comment '金额精度被截断标记'
)
comment '支付明细（粒度：一笔支付流水，DWD 只做技术清洗不做业务过滤）'
partitioned by (dt string comment '业务日期 = 支付日期')
stored as orc;

insert overwrite table demo.dwd_payment_detail_di
partition (dt)
select
    p.payment_no,
    p.order_no,
    p.pay_channel,
    try_cast(p.pay_amt as decimal(18,2)),
    try_cast(p.pay_time as timestamp),
    p.pay_status,
    try_cast(p.src_update_time as timestamp),
    case when trim(p.pay_amt) <> ''
              and try_cast(p.pay_amt as decimal(18,2)) is null
         then 1 else 0 end                    as is_amt_cast_failed,
    case when p.pay_amt rlike '^-?[0-9]+\.[0-9]{3,}$'
         then 1 else 0 end                    as is_amt_precision_lost,
    p.dt
from demo.ods_payment p;

