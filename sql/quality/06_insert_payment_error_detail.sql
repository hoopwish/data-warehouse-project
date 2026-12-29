INSERT INTO TABLE dwd_payment_error_detail
PARTITION (check_dt='2026-11-24')
SELECT 
    'ERR001' as error_id,
    i.issue_id,
    'batch_20261124_001' as batch_id,
    'DQ001' as check_id,
    'dwd_payment_detail' as table_name,
    p.source_record_id,
    'payment_id is NULL' as error_reason,
    i.first_discover_time as discover_time
FROM dwd_payment_detail p
JOIN dwd_payment_error_issue  i
    ON p.source_record_id = i.source_record_id 
    AND i.check_id ='DQ001'
    AND i.error_status in ('PENDING','PROCESSING')
left JOIN dwd_payment_error_detail e
    ON e.batch_id='batch_20261124_001'
    AND e.check_id ='DQ001'
    and e.source_record_id = p.source_record_id
    AND e.check_dt ='2026-11-24'
WHERE p.source_record_id = 'SRC006'
    AND p.payment_id IS NULL
    AND e.error_id IS NULL

--这解决返回'code 1'的问题 
    set hive.auto.convert.join=false;