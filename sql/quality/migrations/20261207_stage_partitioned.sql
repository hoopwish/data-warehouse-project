-- ============================================================
-- 用途: dwd_payment_error_issue_stage 由“单份共享快照”改为“按批次分区”
-- 原因: 两个批次并发跑 task2 时，共用一张 stage 会互相覆盖，发布出去可能是别的批次的快照
-- 影响: stage 是临时落地表，允许直接 drop；不影响 issue / detail / summary
-- 幂等: 可重复执行（drop if exists + create if not exists）
-- ============================================================

DROP TABLE IF EXISTS demo.dwd_payment_error_issue_stage;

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
