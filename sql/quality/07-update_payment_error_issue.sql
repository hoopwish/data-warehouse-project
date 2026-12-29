--异常状态中间表 用insert overwrite 来覆写异常状态生命周期表
--删除上一次可能遗留的中间表 
DROP TABLE IF EXISTS tmp_payment_error_issue_update;

--异常状态生命周期表中间表
CREATE TABLE IF NOT EXISTS tmp_payment_error_issue_update
stored as orc
as
select  
issue_id,
source_record_id,
check_id,
error_status,
first_discover_time,
CASE 
    WHEN issue_id='issue01' THEN  current_timestamp
    ELSE  last_discover_time
END as last_discover_time,
handle_time,
handle_remark
 from dwd_payment_error_issue

 SELECT * FROM tmp_payment_error_issue_update

--覆盖原来的异常状态生命周期表
INSERT overwrite TABLE dwd_payment_error_issue
SELECT * FROM
tmp_payment_error_issue_update