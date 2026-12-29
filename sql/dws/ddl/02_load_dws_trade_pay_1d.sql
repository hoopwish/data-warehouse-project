insert overwrite table demo.dws_trade_pay_1d partition (dt)
select
    pay.pay_amt,
    pay.pay_orders,
    coalesce(refund.refund_amt, 0) as refund_amt,
    coalesce(refund.refund_orders, 0) as refund_orders,
    pay.dt
from (
         select dt, sum(pay_amt) as pay_amt, count(distinct order_no) as pay_orders
         from (
                  select *,
                         row_number() over (partition by payment_no order by dt asc, src_update_time asc) as rn
                  from demo.dwd_payment_detail_di
                  where pay_status = 'SUCCESS' and pay_amt >= 0
                    and dt between '2026-09-01' and '2026-11-30'
              ) t
         where rn = 1
         group by dt
     ) pay
         left join (
    select dt, sum(refund_amt) as refund_amt, count(distinct order_no) as refund_orders
    from (
             select *,
                    row_number() over (partition by refund_no order by dt asc, refund_time asc) as rn
             from demo.dwd_refund_detail_di
             where refund_status = 'SUCCESS' and refund_amt >= 0
               and dt between '2026-09-01' and '2026-11-30'
         ) r
    where rn = 1
    group by dt
) refund on pay.dt = refund.dt;

select count(*) as rows_cnt,
       round(sum(pay_amt), 2) as pay_amt,
       sum(pay_orders) as pay_orders,
       round(sum(refund_amt), 2) as refund_amt,
       sum(refund_orders) as refund_orders
from demo.dws_trade_pay_1d;

select count(*) as rows_cnt,
       round(sum(pay_amt), 2) as pay_amt,
       sum(pay_orders) as pay_orders,
       round(sum(refund_amt), 2) as refund_amt,
       sum(refund_orders) as refund_orders
from demo.dws_trade_pay_1d;
