--它只回答一件事就是这条规则跑没跑,跑成什么样
--质量规则执行日志
CREATE TABLE if NOT EXISTS dwd_quality_rule_run(
    batch_id STRING COMMENT '检查批次编号',
    check_id STRING COMMENT '规则编号',
    table_name STRING COMMENT '被检查的表',
    dt STRING COMMENT '被检查数据的业务日期',
    run_status STRING COMMENT '执行状态:SUCCESS/SKIPPED/FAILED',
    scan_cnt BIGINT COMMENT '本次扫描记录数',
    fail_cnt BIGINT COMMENT '本次异常记录数',
    start_time TIMESTAMP COMMENT '规则开始执行时间',
    end_time TIMESTAMP COMMENT '规则结束执行时间',
    rule_version STRING COMMENT '执行时用的规则版本',
    error_msg STRING COMMENT '执行失败/跳过的原因'
)COMMENT '质量规则执行日志'
partitioned by (check_dt string comment '检查执行日期')
stored as ORC;