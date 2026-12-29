--应跑规则清单
--它回答'这个批次本来应该跑哪些规则'
CREATE TABLE IF NOT EXISTS demo.dim_quality_rule(
    check_id STRING COMMENT '规则编号',
    check_name STRING COMMENT '规则名称',
    table_name STRING COMMENT '检查使用哪张表',
    rule_type STRING COMMENT '规则类型,用于分类统计',
    rule_version string COMMENT '当前版本',
    is_enabled TINYINT COMMENT '是否启用:1为启用/0为不启用',
    create_time TIMESTAMP COMMENT '创建时间',
    update_time TIMESTAMP COMMENT '最后更新时间'
)COMMENT '应跑规则清单'
stored as ORC;

