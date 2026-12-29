create table if not exists demo.ads_trade_daily(
    pay_amt decimal(18,2) comment '全站当天支付金额',
    pay_orders bigint comment '全站当天支付订单数',
    pay_users bigint comment '全站当天支付用户数(多少人)',
    aov decimal(18,2) comment '客单价(平均每单多少钱)',
    refund_amt decimal(18,2) comment '全站当天退款金额',
    net_income decimal(18,2) comment  '当天净收入（支付金额-退款金额）' ,
    refund_rate_pct decimal(18,2) comment '金额退款率（%，refund_amt/pay_amt*100）'
)comment '电商交易日报看板指标表（ADS，粒度：dt 一天一行）'
partitioned by (dt string comment '业务日期')
stored as orc  ;

desc formatted demo.ads_trade_daily;