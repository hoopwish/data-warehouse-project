set spark.sql.session.timeZone=Asia/Shanghai;
create table  if not exists demo.dwd_refund_detail_di(
    refund_no string comment '退单号',
    order_no string comment '订单号',
    payment_no string comment '支付号',
    refund_amt decimal(18,2) comment '退款金额',
    refund_reason string comment '退款原因',
    apply_time timestamp comment '退款申请时间',
    refund_time timestamp comment '退款到账时间',
    refund_status string comment '退款状态',
    is_amt_cast_failed int comment '金额转不出来标记',
    is_amt_precision_lost int comment '金额精度被截断标记'
)comment '退款明细表'
partitioned by (dt string comment '业务日期')
stored as ORC;

insert overwrite table demo.dwd_refund_detail_di
partition (dt)
select
    refund_no,
    order_no,
    payment_no,
    try_cast(refund_amt as  decimal(18,2)),
    refund_reason,
    try_cast(apply_time as timestamp),
    try_cast(refund_time as timestamp),
    refund_status,
    case when trim(refund_amt) <> ''
        and try_cast( refund_amt as decimal(18,2)) is null
             then 1 else 0 end                    as is_amt_cast_failed,
    case when refund_amt rlike '^-?[0-9]+\.[0-9]{3,}$'
             then 1 else 0 end                    as is_amt_precision_lost,
    ods_refund.dt
from   demo.ods_refund;


