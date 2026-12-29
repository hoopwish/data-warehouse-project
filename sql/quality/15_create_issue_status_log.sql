--异常问题状态变化日志
--一行代表着  一条issue 的一次状态变化
CREATE TABLE IF NOT EXISTS demo.dwd_issue_status_log(
    log_id STRING COMMENT '日志编号',
    issue_id STRING COMMENT '哪条issue',
    from_status STRING COMMENT '变化前状态,首次创建为null',
    to_status STRING COMMENT '变化后的状态:PENDING/PROCESSING/FIXED/IGNORED',
    change_time TIMESTAMP COMMENT '状态变化时间',
    operator STRING COMMENT '操作人',
    remark string COMMENT '变化原因/备注'
)COMMENT '异常问题状态变化日志'
stored as ORC;