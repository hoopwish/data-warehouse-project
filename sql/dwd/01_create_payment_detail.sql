CREATE EXTERNAL TABLE demo.dwd_payment_detail (
    payment_id STRING COMMENT '业务支付编号',
    order_id STRING COMMENT '订单编号',
    user_id STRING COMMENT '用户编号',
    pay_amount DECIMAL(10,2) COMMENT '支付金额',
    payment_type STRING COMMENT '支付类型：NORMAL正常支付，REVERSAL冲正',
    dt STRING COMMENT '业务日期',
    source_record_id STRING COMMENT '原始数据记录唯一标识'
)
STORED AS ORC;

