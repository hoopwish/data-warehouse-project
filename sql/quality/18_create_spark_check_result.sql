--假如一个批次失败了,重跑一次 ,如果应该避免重复插入
--建立一个二级分区(partitioned by) 这样使用insert overwrite 不会把整个分区得数据都删除了
create table dwd_quality_check_result_v2 (
                                             check_id     string,
                                             table_name   string,
                                             check_name   string,
                                             check_result string,
                                             total_count  bigint,
                                             error_count  bigint,
                                             check_time   timestamp,
                                             dt           string
)
    partitioned by (check_dt string, batch_id string)
    stored as orc;

--insert 把原表迁移到v2中
insert overwrite table dwd_quality_check_result_v2
partition (check_dt,batch_id)
select
    check_id,
    table_name,
    check_name,
    check_result,
    total_count,
    error_count,
    check_time,
    dt,
    check_dt,
    batch_id
from dwd_quality_check_result;

select count(*) from demo.dwd_quality_check_result_v2;

select batch_id, check_dt, count(*)
from demo.dwd_quality_check_result_v2
group by batch_id, check_dt;

--测幂等性  重跑一个批次,只覆盖它自己
insert overwrite table demo.dwd_quality_check_result
    partition (check_dt = '2026-12-02', batch_id = 'batch_20261202_001')
select
    check_id, table_name, check_name, check_result,
    total_count, error_count, check_time, dt
from demo.dwd_quality_check_result
where check_dt = '2026-12-02'
  and batch_id = 'batch_20261202_001';

--同时rule_run面临同样的问题 所以也要进行swap(这个操作指的就是两个rename)
drop table demo.dwd_quality_rule_run_v2;
create table demo.dwd_quality_rule_run_v2(
    check_id string,
    table_name string,
    dt string,
    run_status string,
    scan_cnt bigint,
    fail_cnt bigint,
    start_time timestamp,
    end_time timestamp,
    rule_version string,
    error_msg string
)partitioned by (check_dt string,batch_id string)
stored as orc ;

insert overwrite table  dwd_quality_rule_run_v2
partition (check_dt,batch_id)
select
    check_id,
    table_name,
    dt,
    run_status,
    scan_cnt,
    fail_cnt,
    start_time,
    end_time,
    rule_version,
    error_msg,
    check_dt,
    batch_id
from dwd_quality_rule_run;

--测幂等性  重跑一个批次,只覆盖它自己
insert overwrite table demo.dwd_quality_rule_run
    partition (check_dt = '2026-12-01', batch_id = 'batch_20261201_001')
select
    check_id, table_name, dt, run_status, scan_cnt, fail_cnt,
    start_time, end_time, rule_version, error_msg
from demo.dwd_quality_rule_run
where check_dt = '2026-12-01'
  and batch_id = 'batch_20261201_001';


--还有修改check_summary
create table demo.dwd_quality_check_summary_v2 (
                                                   table_name     string,
                                                   dt             string,
                                                   total_check    int,
                                                   success_cnt    int,
                                                   skipped_cnt    int,
                                                   failed_cnt     int,
                                                   pass_checks    int,
                                                   fail_checks    int,
                                                   record_cnt     bigint,
                                                   error_cnt      bigint,
                                                   overall_status string
)
    partitioned by (check_dt string, batch_id string)
    stored as orc;


insert overwrite table demo.dwd_quality_check_summary_v2
    partition (check_dt, batch_id)
select
    table_name,
    dt,
    total_check,
    success_cnt,
    skipped_cnt,
    failed_cnt,
    pass_checks,
    fail_checks,
    record_cnt,
    error_cnt,
    overall_status,
    check_dt,
    batch_id
from demo.dwd_quality_check_summary;

--测幂等性  重跑一个批次,只覆盖它自己
INSERT OVERWRITE TABLE demo.dwd_quality_check_summary
    PARTITION (check_dt = '2026-12-01', batch_id = 'batch_20261201_001')
SELECT
    table_name, dt, total_check, success_cnt, skipped_cnt,
    failed_cnt, pass_checks, fail_checks, record_cnt, error_cnt, overall_status
FROM demo.v_quality_batch_summary
WHERE check_dt = '2026-12-01'
  AND batch_id = 'batch_20261201_001';

