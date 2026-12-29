--告警表ods_payment,ods_order
--支付早于下单
select
    *
from demo.ods_payment op left join demo.ods_order oo on  op.order_no=oo.order_no
where cast(op.pay_time as timestamp)<cast(oo.order_time as timestamp);