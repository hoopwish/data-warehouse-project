set spark.sql.session.timeZone=Asia/Shanghai;
create table  if not exists demo.dwd_order_detail(
    order_no string comment '订单号',
    item_id string comment '商品id',
    sku_id string comment '规格id',
    qty int comment '购买数量',
    unit_price decimal(18,2) comment '成交单价',
    item_amt decimal(18,2) comment '该行商品金额',
    item_discount decimal(18,2) comment '该行优惠',
    user_id string comment '用户号',
    channel_code string comment '渠道',
    province_code string comment '省份',
    order_time timestamp comment '下单时间',
    is_amt_cast_failed int comment '金额转不出来的标记',
    is_amt_precision_lost int comment '金额精度被截断的标记'
)comment '商品明细宽表(粒度:一个订单行)'
partitioned by (dt string comment '业务日期')
stored as ORC;


insert overwrite table demo.dwd_order_detail
partition (dt)
select
    o.order_no,
    i.item_id,
    i.sku_id,
    try_cast(i.qty as int ),
    try_cast(i.unit_price as decimal(18,2)),
    try_cast(i.item_amt as decimal(18,2)),
    try_cast(i.item_discount as decimal(18,2)),
    o.user_id,
    o.channel_code,
    o.province_code,
    try_cast(o.order_time as timestamp),
    case when (trim(i.unit_price)    <> '' and try_cast(i.unit_price    as decimal(18,2)) is null)
        or (trim(i.item_amt)      <> '' and try_cast(i.item_amt      as decimal(18,2)) is null)
        or (trim(i.item_discount) <> '' and try_cast(i.item_discount as decimal(18,2)) is null)
             then 1 else 0 end                                           as is_amt_cast_failed,

    case when i.unit_price    rlike '^-?[0-9]+\.[0-9]{3,}$'
        or i.item_amt      rlike '^-?[0-9]+\.[0-9]{3,}$'
        or i.item_discount rlike '^-?[0-9]+\.[0-9]{3,}$'
             then 1 else 0 end    as is_amt_precision_lost,
    o.dt
 from demo.ods_order o
 inner join  demo.ods_order_item i on o.order_no=i.order_no and o.dt=i.dt;


select count(*) from dwd_payment_detail_di;


select * from ods_order_item where item_amt='';