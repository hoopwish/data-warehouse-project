set spark.sql.session.timeZone=Asia/Shanghai;

select 'ods_order' as t, count(distinct dt) as days, min(dt) as min_dt, max(dt) as max_dt, count(*) as rows
from demo.ods_order
union all
select 'ods_order_item', count(distinct dt), min(dt), max(dt), count(*) from demo.ods_order_item
union all
select 'ods_payment', count(distinct dt), min(dt), max(dt), count(*) from demo.ods_payment
union all
select 'ods_refund', count(distinct dt), min(dt), max(dt), count(*) from demo.ods_refund;

select load_status, count(*) as cnt
from demo.ods_load_log
group by load_status;

select table_name, count(*) as log_rows, count(distinct dt) as log_days
from demo.ods_load_log
group by table_name
order by table_name;
