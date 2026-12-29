--支付/退款日汇总
--粒度是一天一行
create table if not exists demo.dws_trade_pay_1d(
    pay_amt decimal(18,2) comment '支付金额',
    pay_orders bigint comment '支付订单数',
    refund_amt decimal(18,2) comment '退款金额',
    refund_orders bigint comment '退款订单数'

)comment '支付/退款日汇总'
partitioned by (dt string comment '业务日期')
stored as orc ;