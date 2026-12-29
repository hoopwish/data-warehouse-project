--'支付用户日汇总（粒度：dt×user_id，一行=一个用户一天）'
--粒度为一天一行一个用户  该用户当天支付订单数
create table if not exists demo.dws_trade_pay_user_1d(
    user_id string comment '用户编号',
    pay_amt decimal(18,2) comment '该用户当日支付金额小计' ,
    pay_orders bigint comment '该用户当日支付订单数'
)comment '支付用户日汇总（粒度：dt×user_id，一行=一个用户一天）'
partitioned by (dt string comment '业务日期')
stored as orc  ;