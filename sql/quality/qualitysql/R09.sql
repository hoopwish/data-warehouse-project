select order_no
from (
         select order_no,
                row_number() over (
                    partition by user_id, item_cnt, total_amt, discount_amt, freight_amt,
                        payable_amt, channel_code, province_code, order_time,
                        order_status, src_update_time, dt
                    order by order_no
                    ) as rn
         from demo.ods_order
     ) t
where rn > 1;