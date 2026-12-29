create table if not exists demo.ods_payment(
                                               payment_no string comment '支付流水号',
                                               order_no string comment '订单号',
                                               pay_channel string comment '支付渠道:ALIPAY/WECHAT/CARD',
                                               pay_amt string comment '实付金额(应等于订单payable_amt)',
                                               pay_time string comment '支付成功时间',
                                               pay_status string comment '支付状态',
                                               src_update_time string comment '源系统更新时间'

)comment '贴源-支付表'
    partitioned by (dt string comment '业务日期')
    row format delimited fields terminated by ','
    stored as textfile ;