create table if not exists demo.ods_order(
                                             order_no        string comment '订单号',
                                             user_id         string comment '用户号',
                                             item_cnt        string comment '商品件数',
                                             total_amt       string comment '商品总金额（未扣优惠、不含运费）',
                                             discount_amt    string comment '订单优惠金额',
                                             freight_amt     string comment '运费',
                                             payable_amt     string comment '应付金额 = 商品总额 - 优惠 + 运费',
                                             channel_code    string comment '渠道编码',
                                             province_code   string comment '省份编码',
                                             order_time      string comment '下单时间',
                                             order_status    string comment '订单状态 PAID / CREATED',
                                             src_update_time string comment '源系统更新时间'
)
    comment '贴源-下单表（每日增量文件，全 string，不做类型转换）'
    partitioned by (dt string comment '业务日期 = 下单日期')
    row format delimited fields terminated by ','
    stored as textfile;