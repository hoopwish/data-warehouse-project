ALTER TABLE dwd_payment_detail
ADD COLUMNs(
    source_record_id string COMMENT '原始数据记录唯一标识'
);

SELECT * FROM dwd_payment_detail;