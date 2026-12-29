--告警表ods_order,ods_order_item
--订单主表里有这笔订单,但订单明细里一行都没有(主从断裂)
select
    *
from ods_order oo left join  demo.ods_order_item oi
on oo.order_no=oi.order_no
where oi.order_no is null and oo.order_no not in(select order_no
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
                                                 where rn > 1)
;

