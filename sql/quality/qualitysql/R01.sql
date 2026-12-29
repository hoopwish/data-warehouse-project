--告警表dwd_payment_detail_di
--R01 重复投递
select
    *
from (select
    *,
    row_number() over (partition by payment_no order by dt ,src_update_time ) as rn
from demo.dwd_payment_detail_di) t
where rn>1;

