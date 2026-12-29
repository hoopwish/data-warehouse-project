--使用七个场景对周期表进行闭环测试

--普遍操作是这样的(规则跑了，就写 rule_run；跑出结果，就写 check_result；发现异常，就写 error_detail；复查了 issue，就写 issue_verify。)
--01.先把issue01 补全日志
INSERT INTO demo.dwd_issue_status_log
SELECT 
    'LOG001 ' as log_id,
    'issue01' as issue_id,
    NULL as from_status,
    'PENDING' as to_status,
    '2026-11-26 09:18:15' as change_time,
    '系统' as operator,
    '首次发现异常,自动创建' as remark

--补齐周期表 使用insert overwrite 普通hive表无法通过update来补齐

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
  COALESCE(root_issue_id, issue_id) AS root_issue_id,
  ignore_reason,
  ignored_by,
  ignored_time,
  review_date
FROM demo.dwd_payment_error_issue;

--02.测试同批次重复发现,不新建issue
--跑一次异常检测,需要填写执行日志rule_run
INSERT INTO demo.dwd_quality_rule_run PARTITION (check_dt='2026-11-30')
SELECT
  'batch_20261130_001',
  'DQ001',
  'dwd_payment_detail',
  '2026-11-27',
  'SUCCESS',
  12,
  1,
  '2026-11-30 01:14:50',
  '2026-11-30 01:15:00',
  'v1',
  NULL
FROM (SELECT 1) t;

--跑完记录rule_run之后,再进行补全check_result
INSERT INTO demo.dwd_quality_check_result PARTITION (check_dt='2026-11-30')
SELECT
  'batch_20261130_001',
  'DQ001',
  'dwd_payment_detail',
  'payment_id非空检查',
  'FAIL',
  12,
  1,
  '2026-11-30 01:15:00',
  '2026-11-27'
FROM (SELECT 1) t;
--往error_detail插入新数据
INSERT INTO TABLE demo.dwd_payment_error_detail
PARTITION (check_dt='2026-11-30')
SELECT
  'ERR003' as error_id,
  'issue01' as issue_id,
  'batch_20261130_001' as batch_id,
  'DQ001' as check_id,
  'dwd_payment_detail' as table_name,
  'SRC006' as  source_record_id,
  'payment_id is NULL' as error_reason,
  current_timestamp() as discover_time

ALTER TABLE demo.dwd_payment_error_detail DROP PARTITION (check_dt='2026-11-28');

--更新last_discover_time
INSERT overwrite TABLE demo.dwd_payment_error_issue
SELECT 
  i.issue_id,
  i.source_record_id,
  i.check_id,
  i.error_status,
  i.first_discover_time,
  CASE 
    WHEN d.issue_id is not NULL THEN current_timestamp() 
    ELSE i.last_discover_time  
  END as last_discover_time,
  i.handle_time,
  i.handle_remark,
  i.prev_issue_id,
  i.root_issue_id,
  i.ignore_reason,
  i.ignored_by,
  i.ignored_time,
  i.review_date
FROM demo.dwd_payment_error_issue i
LEFT JOIN (
  select DISTINCT issue_id FROM demo.dwd_payment_error_detail
  WHERE batch_id = 'batch_20261130_001' and check_dt ='2026-11-30'
) d
ON i.issue_id=d.issue_id;

--03.规则被SKIPPED,复查NOT_RUN,不能关闭
--补全rule_run
INSERT INTO dwd_quality_rule_run
PARTITION (check_dt='2026-11-30')
SELECT
    'batch_20261130_002' as batch_id,
    'DQ001' as check_id,
    'dwd_payment_detail' as table_name,
    '2026-11-27' as dt,
    'SKIPPED' as run_status,
    NULL as scan_cnt,
    NULL as fail_cnt,
    NULL as start_time,
    NULL as end_time,
    'v1' as rule_version,
    '上游数据缺失,暂时跳过' as error_msg

--补全issue_verify
INSERT INTO dwd_issue_verify
PARTITION (check_dt='2026-11-30')
SELECT
  'VER001' as verify_id,
  'issue01' as issue_id,
  'batch_20261130_002' as batch_id,
  'DQ001' as check_id,
  'dwd_payment_detail' as table_name,
  "SRC006" as source_record_id,
  'NOT_RUN' as verify_result,
  current_timestamp() as verify_time,
  'v1' as rule_version,
  '该批次因上游数据缺失SKIPPED' as evidence,
  '2026-11-20' as dt


INSERT OVERWRITE TABLE demo.dwd_quality_rule_run PARTITION (check_dt='2026-11-30')
SELECT
  batch_id,
  check_id,
  table_name,
  '2026-11-20' AS dt,
  run_status,
  scan_cnt,
  fail_cnt,
  start_time,
  end_time,
  rule_version,
  error_msg
FROM demo.dwd_quality_rule_run
WHERE check_dt = '2026-11-30';

--04.规则跑了、结果 PASS、但没扫到这条记录(not_cover)
INSERT INTO dwd_quality_rule_run
PARTITION (check_dt='2026-12-01')
SELECT
  'batch_20261201_001' as batch_id,
  'DQ001' as check_id,
  'dwd_payment_detail' as table_name,
  '2026-11-20' as dt,
  'SUCCESS' as run_status,
  11 as scan_cnt,
  0 as fail_cnt,
  '2026-12-01 02:00:00' as start_time,
  '2026-12-01 02:00:12' as end_time,
  'v1' as rule_version,
  NULL as error_msg

INSERT INTO dwd_quality_check_result
PARTITION (check_dt='2026-12-01')
SELECT
  'batch_20261201_001' as batch_id,
  'DQ001' as check_id,
  'dwd_payment_detail' as table_name,
  'payment_id is not NULL' as check_name,
  'PASS' as check_result,
  11 as total_count,
  0 as error_count,
  '2026-12-01 02:00:12' as check_time,
  '2026-11-20' as dt

INSERT INTO dwd_issue_verify
PARTITION (check_dt='2026-12-01')
SELECT
  'VER002' as verify_id,
  'issue01' as issue_id,
  'batch_20261201_001' as batch_id,
  'DQ001' as check_id,
  'dwd_payment_detail' as table_name,
  'SRC006' as source_record_id,
  'NOT_COVERED' as verify_result,
  current_timestamp() as verify_time,
  'v1' as rule_version,
  '批次batch_20261201_001中规则DQ001在dwd_payment_detail上执行状态为SUCCESS,
本次扫描没有覆盖到该异常,因此无法判定 SRC006是否已修复' as evidence,
  '2026-11-20' as dt


--05.复查FAIL,必须保持PROCESSING
--issue01 状态改变,记录issue_status_log
insert into dwd_issue_status_log
SELECT
  'LOG002' as log_id,
  'issue01' as issue_id,
  'PENDING' as from_status,
  'PROCESSING' as to_status,
  current_timestamp() as change_time,
  'hoop' as operator,
  '业务反馈SRC006已补齐,转入处理中' as remark
from (SELECT 1) t

--修改生命周期表issue 中的状态
INSERT OVERWRITE TABLE demo.dwd_payment_error_issue
SELECT
  issue_id,
  source_record_id,
  check_id,
  'PROCESSING' AS error_status,
  first_discover_time,
  last_discover_time,
  current_timestamp() AS handle_time,
  handle_remark,
  prev_issue_id,
  root_issue_id,
  ignore_reason,
  ignored_by,
  ignored_time,
  review_date
FROM demo.dwd_payment_error_issue;
--此时重跑仍发现异常,复查FAIL
--写rule_run,check_result,error_detail,issue_verify
INSERT INTO dwd_quality_rule_run
PARTITION(check_dt='2026-12-01')
SELECT
  'batch_20261201_002' as batch_id,
  'DQ001' as check_id,
  'dwd_payment_detail' as table_name,
  '2026-11-20' as dt,
  'SUCCESS' as run_status,
  12 as scan_cnt,
  1 as fail_cnt,
  '2026-12-01 03:10:00' as start_time,
  '2026-12-01 03:10:15' as end_time,
  'v1' as rule_version,
  NULL as error_msg
FROM 
(SELECT 1) t;

INSERT INTO dwd_quality_check_result
PARTITION (check_dt='2026-12-01')
SELECT
  'batch_20261201_002' as batch_id,
  'DQ001' as check_id,
  'dwd_payment_detail' as table_name,
  'payment_id非空检查' as check_name ,
  'FAIL' check_result,
  12 as total_count,
  1 as error_count,
  '2026-12-01 03:10:15' as check_time,
  '2026-11-20' as dt
FROM
  (SELECT 1) t;

INSERT INTO dwd_payment_error_detail
PARTITION (check_dt='2026-12-01')
SELECT
  'ERR004' as error_id,
  'issue01' as issue_id,
  'batch_20261201_002' as batch_id,
  'DQ001' as check_id,
  'dwd_payment_detail' as table_name,
  'SRC006' as source_record_id,
  'payment_id is NULL' as error_reason,
  current_timestamp() as discover_time
FROM
  (SELECT 1) t;

INSERT INTO dwd_issue_verify
PARTITION (check_dt='2026-12-01')
SELECT
  'VER003' as verify_id,
  'issue01' as issue_id,
  'batch_20261201_002' as batch_id,
  'DQ001' as check_id,
  'dwd_payment_detail' as table_name,
  'SRC006' as source_record_id,
  'FAIL' as verify_result,
  current_timestamp() as verify_time,
  'v1' as rule_version,
  '批次 batch_20261201_002 中规则 DQ001 在 dwd_payment_detail 上执行 SUCCESS(scan_cnt=12, fail_cnt=1),检查结果 FAIL;复查 SRC006 的 payment_id 仍为 NULL,问题未修复' as evidence,
  '2026-11-20' as dt
FROM
  (SELECT 1) t;

--复查pass才允许FIXE
--修数据 → 重跑规则 → 得到 PASS → 才能改状态
INSERT OVERWRITE TABLE demo.dwd_payment_detail
SELECT
  CASE WHEN source_record_id = 'SRC006' THEN 'P006' ELSE payment_id END AS payment_id,
  order_id,
  user_id,
  pay_amount,
  payment_type,
  dt,
  source_record_id
FROM demo.dwd_payment_detail;

INSERT INTO dwd_quality_rule_run
PARTITION (check_dt='2026-12-02')
SELECT
  'batch_20261202_001' as batch_id,
  'DQ001' as check_id,
  'dwd_payment_detail' as table_name,
  '2026-11-20' as dt,
  'SUCCESS' as run_status,
  12 as scan_cnt,
  0 as fail_cnt,
  '2026-12-02 02:00:00' as start_time,
  '2026-12-02 02:00:12' as end_time,
  'v1' as rule_version,
  NULL as error_msg
FROM 
  (SELECT 1) t;


INSERT INTO dwd_quality_check_result
PARTITION (check_dt='2026-12-02')
SELECT
  'batch_20261202_001' as batch_id,
  'DQ001' as check_id,
  'dwd_payment_detail' as table_name,
  'payment_id非空检查' as check_name,
  'PASS' as check_result,
  12 as total_count,
  0 as error_count,
  current_timestamp() as check_time,
  '2026-11-20' as dt
FROM
  (SELECT 1) t;


INSERT INTO dwd_issue_verify
PARTITION (check_dt='2026-12-02')
SELECT
  'VER004' as verify_id,
  'issue01' as issue_id,
  'batch_20261202_001' as batch_id,
  'DQ001' as check_id,
  'dwd_payment_detail' as table_name,
  'SRC006' as source_record_id,
  'PASS' as verify_result,
  current_timestamp() as verify_time,
  'v1' as rule_version,
  '批次 batch_20261202_001 中规则 DQ001 在 dwd_payment_detail 上执行 SUCCESS(scan_cnt=12, fail_cnt=0),检查结果 PASS;复查 SRC006 的 payment_id 已补齐为 P006、非空校验通过,问题已修复' as evidence,
  '2026-11-20' as dt
FROM
  (SELECT 1) t;


INSERT overwrite TABLE demo.dwd_payment_error_issue
SELECT
  issue_id,
  source_record_id,
  check_id,
  'FIXED' as error_status,
  first_discover_time,
  last_discover_time,
  handle_time,
  'SRC006的payment_id,业务人员已经修复,为P006' as handle_remark,
  prev_issue_id,
  root_issue_id,
  ignore_reason,
  ignored_by,
  ignored_time,
  review_date
FROM
  dwd_payment_error_issue;

INSERT INTO dwd_issue_status_log
SELECT
  'LOG003' as log_id,
  'issue01' as issue_id,
  'PROCESSING' as from_status,
  'FIXED' as to_status,
  current_timestamp() as change_time,
  'hoop' as operator,
  '业务人员补齐数据,通过检测并且通过复查' as remark
from
  (SELECT 1) t;

--07.重复发现旧问题,新建异常周期
--制造复发
INSERT OVERWRITE TABLE demo.dwd_payment_detail
SELECT
  CASE WHEN source_record_id = 'SRC006' THEN NULL ELSE payment_id END AS payment_id,
  order_id,
  user_id,
  pay_amount,
  payment_type,
  dt,
  source_record_id
FROM demo.dwd_payment_detail;

--rule_run
INSERT INTO demo.dwd_quality_rule_run PARTITION (check_dt='2026-12-03')
SELECT
  'batch_20261203_001',
  'DQ001',
  'dwd_payment_detail',
  '2026-11-20',
  'SUCCESS',
  12,
  1,
  '2026-12-03 02:00:00',
  '2026-12-03 02:00:12',
  'v1',
  NULL
FROM (SELECT 1) t;

--check_result
INSERT INTO demo.dwd_quality_check_result PARTITION (check_dt='2026-12-03')
SELECT
  'batch_20261203_001',
  'DQ001',
  'dwd_payment_detail',
  'payment_id非空检查',
  'FAIL',
  12,
  1,
  '2026-12-03 02:00:12',
  '2026-11-20'
FROM (SELECT 1) t;

--error_detail
INSERT INTO demo.dwd_payment_error_detail PARTITION (check_dt='2026-12-03')
SELECT
  'ERR005',
  'issue02',
  'batch_20261203_001',
  'DQ001',
  'dwd_payment_detail',
  'SRC006',
  'payment_id IS NULL',
  current_timestamp()
FROM (SELECT 1) t;

--新建issue02
INSERT INTO demo.dwd_payment_error_issue
SELECT
  'issue02',
  'SRC006',
  'DQ001',
  'PENDING',
  current_timestamp(),
  current_timestamp(),
  NULL,
  NULL,
  'issue01',
  'issue01',
  NULL,
  NULL,
  NULL,
  NULL
FROM (SELECT 1) t;

--LOG004
INSERT INTO demo.dwd_issue_status_log
SELECT
  'LOG004',
  'issue02',
  NULL,
  'PENDING',
  current_timestamp(),
  'hoop',
  '关闭后复发,新建生命周期,关联issue01'
FROM (SELECT 1) t;


DESC demo.dwd_quality_check_summary;
SELECT * FROM demo.dwd_quality_check_summary ORDER BY check_dt, batch_id;