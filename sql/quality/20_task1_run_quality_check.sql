--task1 要在一个批次里做完三件事：读源表 → 算每条规则的指标 → 写 rule_run（执行日志）→ 写 result（检查结果）
--block1  写select语句  写条件代码

-- 参数（手工执行时替换；调度时由外部传入）
-- batch_id = batch_20261203_002
-- check_dt = 2026-12-03
-- dt       = 2026-11-20
select
    dpd.check_id,
    dpd.table_name,
    dqr.check_name,
    dqr.rule_version,
    dpd.scan_cnt,
    dpd.fail_cnt
from (
    select
        'DQ001' as check_id,
        'dwd_payment_detail' as table_name,
        count(*) as scan_cnt,
        sum(case when payment_id is null or trim(payment_id)='' then 1 else 0 end) as fail_cnt
    from demo.dwd_payment_detail
) dpd
left join demo.dim_quality_rule dqr
on dpd.check_id=dqr.check_id
and dpd.table_name=dqr.table_name
where dqr.is_enabled=1;


--block2  创建临时视图 然后物化成表 到内存当中后续再查它，不用重新扫原始文件、重跑计算，直接读缓存提速
create or replace view task1_metrics as
select
    dpd.check_id,
    dpd.table_name,
    dqr.check_name,
    dqr.rule_version,
    dpd.scan_cnt,
    dpd.fail_cnt
from (
         select
             'DQ001' as check_id,
             'dwd_payment_detail' as table_name,
             count(*) as scan_cnt,
             sum(case when payment_id is null or trim(payment_id)='' then 1 else 0 end) as fail_cnt
         from demo.dwd_payment_detail
     ) dpd
         left join demo.dim_quality_rule dqr
                   on dpd.check_id=dqr.check_id
                       and dpd.table_name=dqr.table_name
where dqr.is_enabled=1;

--物化成表到内存当中,后续再查它，不用重新扫原始文件、重跑计算，直接读缓存提速
CACHE TABLE task1_metrics;

--执行守卫 必须count(*)>0 才可以执行下面的insert语句
SELECT count(*) FROM task1_metrics;   -- 必须是 1

--block3
--insert rule_run(执行日志)
INSERT OVERWRITE TABLE demo.dwd_quality_rule_run
    PARTITION (check_dt = '2026-12-03', batch_id = 'batch_20261203_002')
SELECT
    check_id,
    table_name,
    '2026-11-20'          AS dt,
    'SUCCESS'             AS run_status,
    scan_cnt,
    fail_cnt,
    current_timestamp()   AS start_time,
    current_timestamp()   AS end_time,
    rule_version,
    CAST(NULL AS STRING)  AS error_msg
FROM task1_metrics;

--insert check_result (检查结果)
INSERT OVERWRITE TABLE demo.dwd_quality_check_result
    PARTITION (check_dt = '2026-12-03', batch_id = 'batch_20261203_002')
SELECT
    check_id,
    table_name,
    check_name,
    CASE WHEN fail_cnt = 0 THEN 'PASS' ELSE 'FAIL' END AS check_result,
    scan_cnt  AS total_count,
    fail_cnt  AS error_count,
    current_timestamp() AS check_time,
    '2026-11-20' AS dt
FROM task1_metrics;

SELECT * FROM demo.v_quality_check_full
WHERE batch_id='batch_20261203_002';
--其中有一个注意事项 就是这个start_time和end_time 这个先用current_timestamp()占位 后续这个时间必须由调度器具体执行时间来写
