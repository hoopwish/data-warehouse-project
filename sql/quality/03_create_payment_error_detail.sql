--异常明细表
CREATE TABLE IF NOT EXISTS demo.dwd_payment_error_detail (
    error_id STRING COMMENT '异常发现记录编号',
    issue_id STRING COMMENT '异常问题编号',
    batch_id STRING COMMENT '质量检查批次编号',
    check_id STRING COMMENT '质量规则编号',
    table_name STRING COMMENT '发生异常的数据表',
    source_record_id STRING COMMENT '原始数据记录唯一标识',
    error_reason STRING COMMENT '具体异常原因',
    discover_time TIMESTAMP COMMENT '异常发现时间'
)
PARTITIONED BY (
    check_dt STRING COMMENT '质量检查日期'
)
STORED AS ORC;