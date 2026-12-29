--创建汇总表
--思路是这样的  一个视图+一个汇总表  这个视图负责计算 统一口径   这个汇总表负责BI报表
CREATE TABLE IF NOT EXISTS demo.dwd_quality_check_summary (
    table_name     string COMMENT '被检查表',
    dt             string COMMENT '被检查数据业务日期',
    total_check    int    COMMENT '本批次该表执行的规则数（去重 check_id）',
    success_cnt    int    COMMENT '执行成功规则数',
    skipped_cnt    int    COMMENT '跳过规则数',
    failed_cnt     int    COMMENT '执行失败规则数',
    pass_checks    int    COMMENT '结果 PASS 规则数',
    fail_checks    int    COMMENT '结果 FAIL 规则数',
    scan_row_cnt   bigint COMMENT '规则扫描行次之和（同表多规则累加，不是表行数）',
    error_cnt      bigint COMMENT '异常发现次数（同表多规则累加；去重坏行数回 detail）',
    overall_status string COMMENT '批次健康度：FAIL > PASS > NOT_RUN；FAILED 归 FAIL'
)
    PARTITIONED BY (check_dt string, batch_id string)
    STORED AS ORC;

-- task2 落地表：先把“下一版 issue 全量快照”算完写这里，再从 stage 覆盖 issue
-- 目的：避免 INSERT OVERWRITE issue 的查询里又 FROM issue（Spark 禁止读己覆盖）
-- 按 (check_dt,batch_id) 分区：并发跑批各写各的快照，发布时只读自己的分区
CREATE TABLE IF NOT EXISTS demo.dwd_payment_error_issue_stage (
    issue_id            string COMMENT '问题单ID',
    source_record_id    string COMMENT '源记录ID',
    check_id            string COMMENT '规则ID',
    error_status        string COMMENT '状态:PENDING/PROCESSING/FIXED/IGNORED',
    first_discover_time timestamp COMMENT '首次发现时间',
    last_discover_time  timestamp COMMENT '最近发现时间',
    handle_time         timestamp COMMENT '处理时间',
    handle_remark       string COMMENT '处理备注',
    prev_issue_id       string COMMENT '前序单ID',
    root_issue_id       string COMMENT '根因单ID',
    ignore_reason       string COMMENT '忽略原因',
    ignored_by          string COMMENT '忽略人',
    ignored_time        timestamp COMMENT '忽略时间',
    review_date         string COMMENT '复查日期'
)
    PARTITIONED BY (check_dt string, batch_id string)
    STORED AS ORC;

