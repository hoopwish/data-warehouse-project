--1. violations      违规 + 判定          CACHE
--2. touch           复用的最大发现时间
--3. prev            发布前的“上一个 issue”
--4. new_issue       新单 delta            CACHE ← 关键
--5. issue_next      旧行更新 + 新行
--6. detail          写本批次明细（静态分区）
--7. status_log      追加 + 反连接
--8. stage           下一版 issue 全量快照（按批次分区，先落盘）
--9. issue           唯一一次全表覆盖（只读本批次 stage 分区，放最后）



-- ========== 0. 参数（将来调度器注入） ==========
-- batch_id   = 'batch_20261203_002'
-- check_dt   = '2026-12-03'
-- batch_time = '2026-12-03 02:10:00'
--违规+判定
create or replace temp view task2_violations as
with a as (
    select
        concat('ERR','|','${batch_id}','|','DQ001','|',source_record_id) as error_id,
        '${batch_id}' as batch_id,
        'DQ001' as check_id,
        'dwd_payment_detail' as table_name,
        source_record_id,
        'payment_id is NULL' as error_reason,
        cast('${batch_time}' as timestamp) as discover_time,
        '${check_dt}' as check_dt
    from demo.dwd_payment_detail
    where payment_id is null or trim(payment_id)=''
),
     open_issue as(
         select issue_id,check_id,source_record_id
         from demo.dwd_payment_error_issue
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

-- 守卫：同一 (check_id, source_record_id) 只能出现一行
select assert_true(
               count(*) = count(distinct concat(check_id, '|', source_record_id))
       ) from task2_violations;

--复用:每个issue的最大发现时间,也就是最新发现时间
CREATE OR REPLACE TEMP VIEW task2_touch AS
SELECT
    target_issue_id AS issue_id,
    max(discover_time) AS batch_time
FROM task2_violations
WHERE action = 'REUSE'
GROUP BY target_issue_id;

--发布前找上一个issue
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
from demo.dwd_payment_error_issue;

--新issue,这个必须在发布前计算出来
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
    cast(null as string) as ignored_by,
    cast(null as timestamp) as ignored_time,
    cast(null as string) as review_date
from task2_violations v
         left join task2_prev p on v.check_id = p.check_id and v.source_record_id = p.source_record_id and p.rn=1
where v.action='CREATE';

CACHE table task2_new_issue;

--核心!  在修改的同时进行插入 同时实现对旧数据的修改和对新数据的插入,采用union all
create or replace TEMP view task2_issue_next as
select
    i.issue_id,
    i.source_record_id,
    i.check_id,
    i.error_status,
    i.first_discover_time,
    case when  t.issue_id is null then i.last_discover_time
         when  i.last_discover_time is null then t.batch_time
         when  t.batch_time> i.last_discover_time then t.batch_time
         else i.last_discover_time end as last_discover_time,
    i.handle_time,
    i.handle_remark,
    i.prev_issue_id,
    i.root_issue_id,
    i.ignore_reason,
    i.ignored_by,
    i.ignored_time,
    i.review_date
from    demo.dwd_payment_error_issue i
            left join task2_touch t
                      on t.issue_id=i.issue_id
union all

select
    issue_id,
    source_record_id,
    check_id,
    error_status,
    first_discover_time,
    last_discover_time,
    handle_time,
    handle_remark,
    prev_issue_id,
    root_issue_id,
    ignore_reason,
    ignored_by,
    ignored_time,
    review_date
from task2_new_issue;

-- 不缓存：task2_issue_next 只被 stage 写入用一次；缓存不能绕过“读己覆盖”的限制

--覆盖异常明细
INSERT OVERWRITE TABLE demo.dwd_payment_error_detail
    PARTITION (check_dt = '${check_dt}', batch_id = '${batch_id}')
SELECT
    error_id,
    target_issue_id AS issue_id,
    check_id,
    table_name,
    source_record_id,
    error_reason,
    discover_time
FROM task2_violations;


--状态日志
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

INSERT OVERWRITE TABLE demo.dwd_payment_error_issue_stage
    PARTITION (check_dt = '${check_dt}', batch_id = '${batch_id}')
SELECT
    issue_id,
    source_record_id,
    check_id,
    error_status,
    first_discover_time,
    last_discover_time,
    handle_time,
    handle_remark,
    prev_issue_id,
    root_issue_id,
    ignore_reason,
    ignored_by,
    ignored_time,
    review_date
FROM task2_issue_next;

-- 最后一步：只读 stage 中本批次自己的分区，不读 issue，Spark 才允许覆盖
INSERT OVERWRITE TABLE demo.dwd_payment_error_issue
SELECT
    issue_id,
    source_record_id,
    check_id,
    error_status,
    first_discover_time,
    last_discover_time,
    handle_time,
    handle_remark,
    prev_issue_id,
    root_issue_id,
    ignore_reason,
    ignored_by,
    ignored_time,
    review_date
FROM demo.dwd_payment_error_issue_stage
WHERE check_dt = '${check_dt}'
  AND batch_id = '${batch_id}';
