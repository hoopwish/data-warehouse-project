-- ============================================================
-- task:       task1 规则级检查
-- 依赖:       无
-- 参数:       ${batch_id} ${check_dt} ${dt} ${batch_time}
-- 读取:       demo.dwd_payment_detail, demo.dim_quality_rule
-- 写入:       demo.dwd_quality_rule_run
--             demo.dwd_quality_check_result
-- 写入范围:   (check_dt, batch_id) 两个静态分区
-- 幂等键:     (check_dt, batch_id)
-- 守卫:       规则数 = 1 且 scan_cnt > 0，否则中止
-- ============================================================

--  创建临时视图 然后物化成表 到内存当中后续再查它，不用重新扫原始文件、重跑计算，直接读缓存提速
create or replace temp view task1_metrics as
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

CACHE TABLE task1_metrics;

--执行守卫 必须count(*)>0 才可以执行下面的insert语句
--第一条:规则没配.被停用.维表缺失 是零行  就会抛出false 中止任务
SELECT assert_true(count(*) = 1) FROM task1_metrics;
--第二条:规则在,但源表0行,不能写pass,那是'没数据',不是'全合格'
SELECT assert_true(max(scan_cnt) > 0) FROM task1_metrics;


--insert rule_run(执行日志)
INSERT OVERWRITE TABLE demo.dwd_quality_rule_run
    PARTITION (check_dt = '${check_dt}', batch_id = '${batch_id}')
SELECT
    check_id,
    table_name,
    '${dt}',
    'SUCCESS'  ,
    scan_cnt,
    fail_cnt,
    CAST('${batch_time}' AS TIMESTAMP),
    CAST('${batch_time}' AS TIMESTAMP),
    rule_version,
    CAST(NULL AS STRING)
FROM task1_metrics;

--insert check_result (检查结果)
INSERT OVERWRITE TABLE demo.dwd_quality_check_result
    PARTITION (check_dt = '${check_dt}', batch_id = '${batch_id}')
SELECT
    check_id,
    table_name,
    check_name,
    CASE WHEN fail_cnt = 0 THEN 'PASS' ELSE 'FAIL' END ,
    scan_cnt  ,
    fail_cnt  ,
    CAST('${batch_time}' AS TIMESTAMP),
    '${dt}' AS dt
FROM task1_metrics;



-- 1. 日志：1 行，SUCCESS，12 / 1
SELECT check_id, run_status, scan_cnt, fail_cnt, dt
FROM demo.dwd_quality_rule_run
WHERE check_dt='2026-12-03' AND batch_id='batch_20261203_002';

-- 2. 结果：1 行，FAIL，12 / 1
SELECT check_id, check_result, total_count, error_count, dt
FROM demo.dwd_quality_check_result
WHERE check_dt='2026-12-03' AND batch_id='batch_20261203_002';

-- 3. 一致性：期望 0 行
SELECT rr.check_id
FROM demo.dwd_quality_rule_run rr
         LEFT JOIN demo.dwd_quality_check_result c
                   ON rr.batch_id=c.batch_id AND rr.check_id=c.check_id
                       AND rr.table_name=c.table_name AND rr.dt=c.dt
                       AND rr.check_dt=c.check_dt
WHERE rr.check_dt='2026-12-03' AND rr.batch_id='batch_20261203_002'
  AND c.check_id IS NULL;

-- 4. 重跑一次，上面三个结果不变
