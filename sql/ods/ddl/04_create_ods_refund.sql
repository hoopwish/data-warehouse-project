set spark.sql.session.timeZone=Asia/Shanghai;

create table if not exists demo.ods_refund(
    refund_no     string comment '退款单号',
    order_no      string comment '订单号，关联 ods_order',
    payment_no    string comment '原支付流水号，关联 ods_payment',
    refund_amt    string comment '退款金额（可小于实付，支持部分退）',
    refund_reason string comment '退款原因',
    apply_time    string comment '申请退款时间',
    refund_time   string comment '退款成功时间（dt 取此列的日期）',
    refund_status string comment '退款状态 SUCCESS'
)
comment '贴源-退款表（每日增量文件，全 string，不做类型转换）'
partitioned by (dt string comment '业务日期 = 退款成功日期')
row format delimited fields terminated by ','
stored as textfile;
