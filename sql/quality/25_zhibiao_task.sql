-- A 全表求和   590.00
select sum(pay_amount) from demo.dwd_payment_detail;

-- B 只算正常支付  580.00
select sum(pay_amount) from demo.dwd_payment_detail
where payment_type = 'NORMAL';

-- C 只算正常支付且金额为正  630.00
select sum(pay_amount) from demo.dwd_payment_detail
where payment_type = 'NORMAL' and pay_amount > 0;


select
    source_record_id,
    pay_amount,
    payment_type,
    dt
from dwd_payment_detail