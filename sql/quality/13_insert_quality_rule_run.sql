INSERT INTO TABLE demo.dwd_quality_rule_run
PARTITION (check_dt='2026-11-24')
SELECT 
    'batch_20261124_001' as batch_id,
    'DQ001' as check_id,
    'dwd_payment_detail' as table_name,
    '2026-11-20' as dt,
    'SUCCESS' as run_status,
    12 as scan_cnt,
    1 as fail_cnt,
    '2026-11-24 10:38:20' as start_time,
    '2026-11-24 10:38:28' as end_time,
    'v1' as rule_version,
    NULL as error_msg 

--测试run_status=SKIPPED
INSERT INTO table demo.dwd_quality_rule_run
PARTITION (check_dt ='2026-11-28')
SELECT
    'batch_20261128-001' as batch_id,
    'DQ001' as check_id,
    'dwd_payment_detail' as table_name,
    '2026-11-27' as dt,
    'SKIPPED' as run_status,
    NULL as scan_cnt,
    NULL as fail_cnt,
    NULL as start_time,
    NULL as end_time,
    'v1' as rule_version,
    '上游分区未就绪' as error_msg

--测试run_status = FAILED
INSERT into table demo.dwd_quality_rule_run
PARTITION (check_dt ='2026-11-28')
SELECT 
    'batch_20261128_002' as batch_id,
    'DQ001' as check_id,
    'dwd_payment_detail' as table_name,
    '2026-11-27' as dt,
    'FAILED' as run_status,
    null as scan_cnt,
    null as fail_cnt,
    '2026-11-28 09:00:00' as start_time,
    '2026-11-28 09:00:05' as end_time,
    'v1' as rule_version,
    'SQL执行失败:字段payment_id不存在' as error_msg