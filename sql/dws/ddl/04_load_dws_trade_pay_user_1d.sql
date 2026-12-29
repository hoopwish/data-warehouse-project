insert overwrite table demo.dws_trade_pay_user_1d partition (dt)
select
    o.user_id,
    sum(d.pay_amt) as pay_amt,
    count(distinct d.order_no) as pay_orders,
    d.dt
from (
         select *
         from (
                  select p.*,
                         row_number() over (
                             partition by p.payment_no
                             order by p.dt asc, p.src_update_time asc
                             ) as rn
                  from demo.dwd_payment_detail_di p
                  where p.pay_status = 'SUCCESS'
                    and p.pay_amt >= 0
                    and p.dt between '2026-09-01' and '2026-11-30'
              ) t
         where rn = 1
     ) d
         left join (
    select order_no, user_id
    from (
             select ord.*,
                    row_number() over (
                        partition by ord.order_no
                        order by ord.dt asc, ord.src_update_time asc
                        ) as rn
             from demo.ods_order ord
         ) m
    where rn = 1
) o on d.order_no = o.order_no
group by d.dt, o.user_id;


select count(*) as unmatched_cnt
from (
         select *
         from (
                  select p.*,
                         row_number() over (
                             partition by p.payment_no
                             order by p.dt asc, p.src_update_time asc
                             ) as rn
                  from demo.dwd_payment_detail_di p
                  where p.pay_status = 'SUCCESS'
                    and p.pay_amt >= 0
                    and p.dt between '2026-09-01' and '2026-11-30'
              ) t
         where rn = 1
     ) d
         left join (
    select order_no, user_id
    from (
             select ord.*,
                    row_number() over (
                        partition by ord.order_no
                        order by ord.dt asc, ord.src_update_time asc
                        ) as rn
             from demo.ods_order ord
         ) m
    where rn = 1
) o on d.order_no = o.order_no
where o.user_id is null;

select * from dws_trade_pay_user_1d