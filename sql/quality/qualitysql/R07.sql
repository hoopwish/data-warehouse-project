--告警表demo.ods_payment,ods_refund
--负支付无退款

select *
from ods_payment op
left join demo.ods_refund orf on op.payment_no=orf.payment_no
where cast(op.pay_amt as decimal(18,2))<0;