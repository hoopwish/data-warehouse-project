--这个视图可以回答DQ001 在B002跑没跑,结果如何
--哪条规则从来没有被调度过
--哪条规则被停用了
CREATE View demo.v_quality_check_full AS
SELECT 
    r.check_id,
    r.check_name,
    r.table_name,
    r.rule_version,
    r.is_enabled,
    rr.batch_id,
    rr.dt,
    rr.check_dt,
    rr.run_status,
    CASE 
        WHEN r.is_enabled=0 THEN  'DISABLED'
        WHEN rr.check_id is NULL THEN  'NOT_SCHEDULED'
        WHEN rr.run_status in ('SKIPPED','FAILED') THEN  'NOT_RUN'
        when rr.run_status ='SUCCESS' THEN cr.check_result
        ELSE NULL
    END as check_result,
    cr.total_count,
    cr.error_count,
    rr.error_msg
FROM demo.dim_quality_rule r
left JOIN dwd_quality_rule_run rr
ON r.check_id=rr.check_id 
    AND r.table_name=rr.table_name
LEFT JOIN dwd_quality_check_result cr
ON rr.batch_id=cr.batch_id 
    AND rr.check_id=cr.check_id
    AND rr.table_name = cr.table_name 
    AND rr.dt = cr.dt
    AND rr.check_dt = cr.check_dt;

set hive.auto.convert.join=false;


SELECT * FROM demo.v_quality_check_full;