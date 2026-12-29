-- Active: 1793784215302@@127.0.0.1@10000@demo
-- 异常状态结果表
create table if NOT EXISTS dwd_quality_check_result(
    batch_id STRING COMMENT '检查批次编号',
    check_id STRING COMMENT '检查规则编号',
    table_name STRING COMMENT '被检查的表名',
    check_name STRING COMMENT '检查规则名称',
    check_result STRING COMMENT '检查结果:PASS/warn/fail',
    total_count BIGINT COMMENT '总记录数',
    error_count BIGINT COMMENT '异常记录数',
    check_time TIMESTAMP COMMENT '检查时间',
    dt string COMMENT '数据日期'
)
COMMENT '数据质量检查明细结果表'
partitioned by (check_dt string)
stored as orc;

--异常状态整体表
CREATE TABLE IF NOT EXISTS dwd_quality_check_summary(
    batch_id STRING COMMENT '检查批次编号',
    table_name STRING COMMENT '被检查的表名',
    total_check int COMMENT '检查规则总数',
    pass_checks int comment '通过规则数',
    fail_checks int COMMENT '失败规则数',
    warn_checks int COMMENT '警告规则数',
    overall_status STRING COMMENT '整体状况:PASS/FAIL/WARN',
    start_time TIMESTAMP COMMENT '检查开始时间',
    end_time TIMESTAMP COMMENT '检查结束时间',
    dt STRING COMMENT '被检查的数据日期'
)COMMENT '数据质量检查批次汇总表'
partitioned by (check_dt string)
stored as orc;




