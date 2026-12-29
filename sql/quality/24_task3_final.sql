-- ============================================================
-- task:       task3 批次汇总
-- 依赖:       task1（同批次 rule_run + check_result）
-- 参数:       ${check_dt} ${batch_id}
-- 读:         demo.dwd_quality_rule_run, demo.dwd_quality_check_result
-- 写:         demo.dwd_quality_check_summary (check_dt,batch_id) 静态分区
-- 粒度:       批次 × 表（一批一表一行）
-- 幂等:       覆盖本批次分区；重跑行数/值不变
-- 守卫:       本批次 summary > 0 行；result 每规则最多 1 行
-- ============================================================

-- 语义层视图：BI 直接查，持久视图，不要改成 TEMP
CREATE OR REPLACE VIEW demo.v_quality_batch_summary AS
SELECT
    batch_id,
    table_name,
    dt,
    check_dt,
    total_check,
    success_cnt,
    skipped_cnt,
    failed_cnt,
    pass_checks,
    fail_checks,
    scan_row_cnt,
    error_cnt,
    CASE
        WHEN failed_cnt > 0 THEN 'FAIL'   -- 规则跑挂：这批不可信
        WHEN fail_checks > 0 THEN 'FAIL'  -- 跑成功了，但数据不合格
        WHEN pass_checks > 0 THEN 'PASS'
        ELSE 'NOT_RUN'
        END AS overall_status
FROM (
         SELECT
             rr.batch_id,
             rr.table_name,
             rr.dt,
             rr.check_dt,
             COUNT(DISTINCT rr.check_id) AS total_check,
             SUM(CASE WHEN rr.run_status = 'SUCCESS' THEN 1 ELSE 0 END) AS success_cnt,
             SUM(CASE WHEN rr.run_status = 'SKIPPED' THEN 1 ELSE 0 END) AS skipped_cnt,
             SUM(CASE WHEN rr.run_status = 'FAILED'  THEN 1 ELSE 0 END) AS failed_cnt,
             SUM(CASE WHEN c.check_result = 'PASS' THEN 1 ELSE 0 END) AS pass_checks,
             SUM(CASE WHEN c.check_result = 'FAIL' THEN 1 ELSE 0 END) AS fail_checks,
             COALESCE(SUM(c.total_count), 0) AS scan_row_cnt,
             COALESCE(SUM(c.error_count), 0) AS error_cnt
         FROM demo.dwd_quality_rule_run rr
                  LEFT JOIN demo.dwd_quality_check_result c
                            ON rr.batch_id = c.batch_id
                                AND rr.check_id = c.check_id
                                AND rr.table_name = c.table_name
                                AND rr.dt = c.dt
                                AND rr.check_dt = c.check_dt
         GROUP BY rr.batch_id, rr.table_name, rr.dt, rr.check_dt
     ) t;

-- 本批次快照
CREATE OR REPLACE TEMP VIEW task3_summary AS
SELECT *
FROM demo.v_quality_batch_summary
WHERE check_dt = '${check_dt}'
  AND batch_id = '${batch_id}';

CACHE TABLE task3_summary;

-- 守卫一：批次不能为空（task1 没跑 / 跑挂，别静默写 0 行）
SELECT assert_true(count(*) > 0) FROM task3_summary;

-- 守卫二：result 每个 (batch, check, table) 只能一行，防 join 放大
SELECT assert_true(
               count(*) = count(DISTINCT concat(batch_id, '|', check_id, '|', table_name))
       )
FROM demo.dwd_quality_check_result
WHERE check_dt = '${check_dt}'
  AND batch_id = '${batch_id}';

-- 覆盖本批次
INSERT OVERWRITE TABLE demo.dwd_quality_check_summary
    PARTITION (check_dt = '${check_dt}', batch_id = '${batch_id}')
SELECT
    table_name,
    dt,
    total_check,
    success_cnt,
    skipped_cnt,
    failed_cnt,
    pass_checks,
    fail_checks,
    scan_row_cnt,
    error_cnt,
    overall_status
FROM task3_summary;

SELECT count(*) FROM demo.dwd_quality_check_summary;

SELECT batch_id, overall_status FROM demo.v_quality_batch_summary
WHERE batch_id='batch_20261128_002';



