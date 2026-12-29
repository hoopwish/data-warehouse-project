--质量检测  检测支付明细表 中的payment_id是否为空 并且写入 质量检测结果表
INSERT INTO table dwd_quality_check_result
partition (check_dt='2026-11-24')
select 
    'batch_20261124_001' as batch_id,
    'DQ001' as check_id,
    'dwd_payment_detail' as table_name,
    'payment_id非空检查' as check_name,
    CASE 
        WHEN SUM(CASE 
            WHEN payment_id is  NULL THEN 1 
            ELSE 0 
        END) =0 THEN  'PASS'
        ELSE  "FAIL"
    END as check_result,
    count(*) as total_count,
    SUM(CASE 
        WHEN payment_id IS NULL THEN 1 
        ELSE  0
    END) as error_count,
    current_timestamp as check_time,
    '2026-11-20' as dt
from dwd_payment_detail;

select * from dwd_quality_check_result

select * FROM dwd_payment_detail WHERE payment_id is NULL;

DESCRIBE formatted dwd_payment_detail;