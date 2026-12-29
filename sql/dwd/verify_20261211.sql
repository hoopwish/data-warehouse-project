set spark.sql.session.timeZone=Asia/Shanghai;

-- ===== A. 支付表验收 =====
select 'A1_rows' as chk, count(*) as v from demo.dwd_payment_detail_di where dt='2026-09-01';
select 'A2_amt'  as chk, round(sum(pay_amt),2) as v from demo.dwd_payment_detail_di where dt='2026-09-01';
select 'A3_null_time' as chk, count(*) as v from demo.dwd_payment_detail_di where dt='2026-09-01' and pay_time is null;
select 'A4_flags' as chk, sum(is_amt_cast_failed) as cast_failed, sum(is_amt_precision_lost) as precision_lost
  from demo.dwd_payment_detail_di where dt='2026-09-01';
select 'A5_dup' as chk, count(*) as v from (
  select payment_no, count(*) c from demo.dwd_payment_detail_di
  where dt='2026-09-01' group by payment_no having c > 1
) t;

-- ===== B. 覆盖度：假 0 的来源 =====
select 'B1_total' as chk, count(*) as v from demo.ods_payment where dt='2026-09-01';
select 'B2_covered_with_dt_filter' as chk, count(*) as v
from demo.ods_payment p
join demo.ods_order o on o.order_no = p.order_no and o.dt = '2026-09-01'
where p.dt = '2026-09-01';

-- ===== C. 跨天规则：支付早于下单 =====
select 'C1_pay_before_order' as chk, p.payment_no, p.pay_time, o.dt as order_dt, o.order_time
from demo.ods_payment p
join demo.ods_order o on o.order_no = p.order_no
where p.dt = '2026-09-01'
  and try_cast(p.pay_time as timestamp) < try_cast(o.order_time as timestamp);



select count(distinct payment_no) from dwd_payment_detail_di;

select * ,
       row_number() over (partition by payment_no order by dt asc ,src_update_time asc) as rn
from dwd_payment_detail_di
where dt between '2026-09-01' and '2026-11-30'
and pay_amt>=0
and pay_status='SUCCESS';

select count(*) as num,
       round(sum(pay_amt),2) as amt
from (select * ,
             row_number() over (partition by payment_no order by dt asc ,src_update_time asc) as rn
      from dwd_payment_detail_di
      where dt between '2026-09-01' and '2026-11-30'
        and pay_amt>=0
        and pay_status='SUCCESS') as t
where t.rn=1;


