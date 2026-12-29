--异常状态生命周期表

CREATE TABLE IF NOT EXISTS demo.dwd_payment_error_issue (
    issue_id STRING COMMENT '异常问题编号',
    source_record_id STRING COMMENT '原始数据记录唯一标识',
    check_id STRING COMMENT '质量规则编号',
    error_status STRING COMMENT '问题状态:PENDING待处理、PROCESSING处理中、FIXED已修复、IGNORED已忽略',
    first_discover_time TIMESTAMP COMMENT '首次发现时间',
    last_discover_time TIMESTAMP COMMENT '最近发现时间',
    handle_time TIMESTAMP COMMENT '问题处理完成时间',
    handle_remark STRING COMMENT '问题处理说明'
)
STORED AS ORC;

--对异常状态生命周期表追加字段 用来解决表达不清 复发,忽略治理,复查的问题
ALTER TABLE demo.dwd_payment_error_issue
ADD COLUMNS(
    prev_issue_id string COMMENT '复发时,上一个问题id,首次出现时填NULL',
    root_issue_id string COMMENT '根问题id,等于自己的issue_id',
    ignore_reason string COMMENT '问题链根issue_id,首次出现时等于自身issue_id',
    ignored_by string COMMENT '忽略操作人,首次出现填写NULL',
    ignored_time TIMESTAMP COMMENT '忽略时间,首次出现填写NULL',
    review_date string COMMENT '忽略到期复查日,首次出现填写NULL'
)

DESC demo.dwd_payment_error_issue;