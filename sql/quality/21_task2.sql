--先确定好error_id 并且找出错误的SRC 一会方便写入error_detail
select
    concat('ERR','|','batch_20261203_002','|','DQ001','|',source_record_id) as error_id,
    'batch_20261203_002' as batch_id,
    'DQ001' as check_id,
    'dwd_payment_detail' as table_name,
    source_record_id,
    'payment_id is NULL' as error_reason,
    '2026-12-03 02:10:00' as discover_time,
    '2026-12-03' as check_dt
from dwd_payment_detail
where payment_id is null or trim(payment_id)='';

--这段代码解决的是发现一个新异常 要不要建立新的issueid

with a as (
    select
        concat('ERR','|','batch_20261203_002','|','DQ001','|',source_record_id) as error_id,
        'batch_20261203_002' as batch_id,
        'DQ001' as check_id,
        'dwd_payment_detail' as table_name,
        source_record_id,
        'payment_id is NULL' as error_reason,
        '2026-12-03 02:10:00' as discover_time,
        '2026-12-03' as check_dt
    from dwd_payment_detail
    where payment_id is null or trim(payment_id)=''
),
open_issue as(
    select issue_id,check_id,source_record_id
    from dwd_payment_error_issue
    where error_status in ('PENDING','PROCESSING','IGNORED')
),
candidate as (
    select
        a.*,
        concat('ISSUE|', a.batch_id, '|', a.check_id, '|', a.source_record_id) AS derived_issue_id,
        oi.issue_id as open_issue_id
    from a
    left join open_issue oi
    on a.check_id=oi.check_id
    and a.source_record_id=oi.source_record_id
)
select
    c.error_id,
    c.source_record_id,
    c.derived_issue_id,
    c.open_issue_id,
    coalesce(c.open_issue_id,c.derived_issue_id) as target_issue_id,
    case when c.open_issue_id is not null then 'REUSE'
         when e.issue_id is not null then 'REUSE'
         else 'CREATE' end  as action
from candidate c
left join demo.dwd_payment_error_issue e
on c.derived_issue_id=e.issue_id;


-- ========== 0. 参数（将来调度器注入） ==========
-- batch_id   = 'batch_20261203_002'
-- check_dt   = '2026-12-03'
-- batch_time = '2026-12-03 02:10:00'

create or replace view task2_violations as
with a as (
    select
        concat('ERR','|','batch_20261203_002','|','DQ001','|',source_record_id) as error_id,
        'batch_20261203_002' as batch_id,
        'DQ001' as check_id,
        'dwd_payment_detail' as table_name,
        source_record_id,
        'payment_id is NULL' as error_reason,
        cast('2026-12-03 02:10:00' as timestamp) as discover_time,
        '2026-12-03' as check_dt
    from dwd_payment_detail
    where payment_id is null or trim(payment_id)=''
),
           open_issue as(
               select issue_id,check_id,source_record_id
               from dwd_payment_error_issue
               where error_status in ('PENDING','PROCESSING','IGNORED')
           ),
           candidate as (
               select
                   a.*,
                   concat('ISSUE|', a.batch_id, '|', a.check_id, '|', a.source_record_id) AS derived_issue_id,
                   oi.issue_id as open_issue_id
               from a
                        left join open_issue oi
                                  on a.check_id=oi.check_id
                                      and a.source_record_id=oi.source_record_id
           )
      select
          c.error_id,
          c.batch_id,
          c.check_id,
          c.table_name,
          c.source_record_id,
          c.error_reason,
          c.discover_time,
          c.check_dt,
          c.derived_issue_id,
          c.open_issue_id,
          coalesce(c.open_issue_id,c.derived_issue_id) as target_issue_id,
          case when c.open_issue_id is not null then 'REUSE'
               when e.issue_id is not null then 'REUSE'
               else 'CREATE' end  as action
      from candidate c
               left join demo.dwd_payment_error_issue e
                         on c.derived_issue_id=e.issue_id;

CACHE TABLE task2_violations;

select * from task2_violations;

CREATE OR REPLACE TEMP VIEW task2_touch AS
SELECT
    target_issue_id AS issue_id,
    max(discover_time) AS batch_time
FROM task2_violations
WHERE action = 'REUSE'
GROUP BY target_issue_id;


create or replace view task2_issue_next as
select
    i.issue_id,
    i.source_record_id,
    i.check_id,
    i.error_status,
    i.first_discover_time,
    case when  i.issue_id is null then i.last_discover_time
         when  i.last_discover_time is null then t.batch_time
         when  t.batch_time> i.last_discover_time then batch_time
         else i.last_discover_time end as last_discover_time,
    i.handle_time,
    i.handle_remark,
    i.prev_issue_id,
    i.root_issue_id,
    i.ignore_reason,
    i.ignored_by,
    i.ignored_time,
    i.review_date
from    dwd_payment_error_issue i
left join (SELECT
               target_issue_id AS issue_id,
               max(discover_time) AS batch_time
           FROM task2_violations
           WHERE action = 'REUSE'
           GROUP BY target_issue_id) t
on t.issue_id=i.issue_id;

CACHE TABLE task2_issue_next;


select * from task2_issue_next;


INSERT OVERWRITE TABLE demo.dwd_payment_error_issue
SELECT * FROM task2_issue_next


select *
from dwd_payment_error_issue;

--刷新spark的缓存
REFRESH TABLE demo.dwd_payment_error_issue;

--找出上一个issue
create or replace temporary view task2_prev as
select
    check_id,
    source_record_id,
    issue_id,
    root_issue_id,
    row_number() over (
        partition by check_id,source_record_id
        order by first_discover_time desc ,issue_id desc
        ) as rn
from dwd_payment_error_issue;

--生成新的issueid
create or replace TEMP view task2_new_issue as
select
    v.target_issue_id as issue_id,
    v.source_record_id as source_record_id,
    v.check_id as check_id,
    'PENDING' as error_status,
    v.discover_time as first_discover_time,
    v.discover_time as last_discover_time,
    cast(NULL as timestamp) as handle_time,
    cast(null as string) as handle_remark,
    p.issue_id as prev_issue_id,
    case
        when p.issue_id is  null then v.target_issue_id
        else coalesce(p.root_issue_id,p.issue_id) end as root_issue_id,
    cast(null as string) as ignore_reason,
    cast(null as string) as ignore_by,
    cast(null as timestamp) as ignore_time,
    cast(null as string) as review_date
from task2_violations v
left join task2_prev p on v.check_id = p.check_id and v.source_record_id = p.source_record_id and rn=1
where v.action='CREATE';


--把step3与step4的逻辑连接起来 这样就可以通过一个语句 达到 插入新的数据 并且还修改了last_discover_time 这样可以保证幂等性 要成功都成功,要失败都失败
create or replace TEMP view task2_issue_next as
select
    i.issue_id,
    i.source_record_id,
    i.check_id,
    i.error_status,
    i.first_discover_time,
    case when  i.issue_id is null then i.last_discover_time
         when  i.last_discover_time is null then t.batch_time
         when  t.batch_time> i.last_discover_time then batch_time
         else i.last_discover_time end as last_discover_time,
    i.handle_time,
    i.handle_remark,
    i.prev_issue_id,
    i.root_issue_id,
    i.ignore_reason,
    i.ignored_by,
    i.ignored_time,
    i.review_date
from    dwd_payment_error_issue i
            left join (SELECT
                           target_issue_id AS issue_id,
                           max(discover_time) AS batch_time
                       FROM task2_violations
                       WHERE action = 'REUSE'
                       GROUP BY target_issue_id) t
                      on t.issue_id=i.issue_id
union all

select
    v.target_issue_id as issue_id,
    v.source_record_id as source_record_id,
    v.check_id as check_id,
    'PENDING' as error_status,
    v.discover_time as first_discover_time,
    v.discover_time as last_discover_time,
    cast(NULL as timestamp) as handle_time,
    cast(null as string) as handle_remark,
    p.issue_id as prev_issue_id,
    case
        when p.issue_id is  null then v.target_issue_id
        else coalesce(p.root_issue_id,p.issue_id) end as root_issue_id,
    cast(null as string) as ignore_reason,
    cast(null as string) as ignore_by,
    cast(null as timestamp) as ignore_time,
    cast(null as string) as review_date
from task2_violations v
         left join (
    select
        check_id,
        source_record_id,
        issue_id,
        root_issue_id,
        row_number() over (
            partition by check_id,source_record_id
            order by first_discover_time desc ,issue_id desc
            ) as rn
    from dwd_payment_error_issue
) p on v.check_id = p.check_id and v.source_record_id = p.source_record_id and rn=1
where v.action='CREATE';

select *
from task2_issue_next;

CACHE table task2_issue_next;

select * from  task2_issue_next;

show tables in demo;


INSERT OVERWRITE TABLE demo.dwd_payment_error_issue
SELECT * FROM task2_issue_next;


--现在要写明细表error_detail
--还是需要进行迁移 建一个v2 表   然后 动态分区迁移   然后进行这俩表的数据对比 保证数据正确 然后进行swap
create table demo.dwd_payment_error_datail_v2(
    error_id string ,
    issue_id string,
    check_id string,
    table_name string,
    source_record_id string,
    error_reason string,
    discover_time timestamp
)
partitioned by (check_dt string,batch_id string)
stored as ORC;

SET hive.exec.dynamic.partition=true;
SET hive.exec.dynamic.partition.mode=nonstrict;

insert overwrite table demo.dwd_payment_error_datail_v2
partition (check_dt,batch_id)
select
    error_id,issue_id,check_id,table_name,source_record_id,error_reason,discover_time,check_dt,batch_id
from demo.dwd_payment_error_detail;


select * from dwd_payment_error_datail_v2;
select * from dwd_payment_error_detail;


ALTER TABLE demo.dwd_payment_error_detail
    RENAME TO demo.dwd_payment_error_detail_old;

ALTER TABLE demo.dwd_payment_error_datail_v2
    RENAME TO demo.dwd_payment_error_detail;

--写进明细
INSERT OVERWRITE TABLE demo.dwd_payment_error_detail
    PARTITION (check_dt = '2026-12-03', batch_id = 'batch_20261203_002')
SELECT
    error_id,
    target_issue_id AS issue_id,
    check_id,
    table_name,
    source_record_id,
    error_reason,
    discover_time
FROM task2_violations;

select * from dwd_payment_error_detail;


--插入一个新错误,临时把issue02 当成已经关闭
CREATE OR REPLACE TEMP VIEW issue_sim AS
SELECT
    issue_id, source_record_id, check_id,
    CASE WHEN issue_id = 'issue02' THEN 'FIXED' ELSE error_status END AS error_status,
    first_discover_time, last_discover_time, handle_time, handle_remark,
    prev_issue_id, root_issue_id, ignore_reason, ignored_by, ignored_time, review_date
FROM demo.dwd_payment_error_issue;


--写status_log  首先第一步设计log_id
--目前采用和error_id ,issue_id 一样的类型 (由业务键派生出来的)
--log_id = LOG | issue_id | from_status | change_time
CREATE OR REPLACE TEMP VIEW task2_new_log AS
SELECT
    concat('LOG|', n.issue_id, '|INIT|PENDING|',
           date_format(n.first_discover_time, 'yyyy-MM-dd HH:mm:ss')) AS log_id,
    n.issue_id,
    CAST(NULL AS STRING)   AS from_status,
    'PENDING'              AS to_status,
    n.first_discover_time  AS change_time,
    'system'               AS operator,
    '批次首次发现，自动建单' AS remark
FROM task2_new_issue n;

INSERT INTO TABLE demo.dwd_issue_status_log
SELECT l.*
FROM task2_new_log l
         LEFT JOIN demo.dwd_issue_status_log e
                   ON e.log_id = l.log_id
WHERE e.log_id IS NULL;

select * from dwd_issue_status_log;

select * from task2_new_log;

