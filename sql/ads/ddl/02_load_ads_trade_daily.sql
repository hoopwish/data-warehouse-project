with u as (
    select dt, count(distinct user_id) as pay_users
    from demo.dws_trade_pay_user_1d
    group by dt
)
insert overwrite table demo.ads_trade_daily partition (dt)
select
    tp.pay_amt                                            as pay_amt,
    tp.pay_orders                                         as pay_orders,
    coalesce(u.pay_users, 0)                              as pay_users,
    round(try_divide(tp.pay_amt, tp.pay_orders), 2)       as aov,
    tp.refund_amt                                         as refund_amt,
    tp.pay_amt - tp.refund_amt                            as net_income,
    round(try_divide(tp.refund_amt, tp.pay_amt) * 100, 2) as refund_rate_pct,
    tp.dt                                                 as dt
from demo.dws_trade_pay_1d tp
         left join u on u.dt = tp.dt;

