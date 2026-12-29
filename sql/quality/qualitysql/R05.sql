--告警表ods_order,ods_payment
--状态回退(有支付流水,但是订单状态是CREATED)
select
    *
from demo.ods_payment op left join demo.ods_order oo on  op.order_no=oo.order_no
where oo.order_status='CREATED';