create table demo.ods_order_item(
                                    order_no string comment '订单号',
                                    item_id string comment '商品id',
                                    sku_id string comment '规格id',
                                    qty string comment '该商品购买数量',
                                    unit_price string comment '成交单价',
                                    item_amt string comment '该行商品金额=unit_price×qty',
                                    item_discount string comment '该行分摊到的优惠金额'
)comment '贴源-商品表'
    partitioned by (dt string comment '业务日期')
    row format delimited fields terminated by ','
    stored as textfile ;