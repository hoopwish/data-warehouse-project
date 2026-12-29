--问题复查记录表
--一行代表着  一条issue 在一次批次中的一次定向复查
--注意evidence四要素 批次 规则 执行状态 结论
CREATE TABLE IF NOT EXISTS demo.dwd_issue_verify(
    verify_id STRING COMMENT '复查记录编号',
    issue_id STRING COMMENT '被复查的issue',
    batch_id STRING COMMENT '复查所在批次',
    check_id STRING COMMENT '用哪条规则复查',
    table_name STRING COMMENT '被检查的表',
    source_record_id string COMMENT '被复查的原始记录',
    verify_result STRING COMMENT '复查结果:PASS/FAIL/NOT_COVERED/NOT_RUN',
    verify_time TIMESTAMP COMMENT '复查时间',
    rule_version STRING COMMENT '复查时用的规则版本',
    evidence STRING COMMENT '证据',
    dt STRING COMMENT '数据业务日期'
)COMMENT '异常问题复查记录'
partitioned by (check_dt string comment '复查执行日期')
stored as ORC