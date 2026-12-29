INSERT INTO demo.dim_quality_rule
SELECT 
    'DQ001' as check_id,
    'payment_id is not null' as check_name,
    'dwd_payment_detail' as table_name,
    '完整性' as rule_type,
    'v1' as rule_version,
    1 as is_enabled,
    current_timestamp() as create_time,
    current_timestamp() as update_time;


--验证 run_status=DISABLED
INSERT INTO TABLE demo.dim_quality_rule
SELECT 
    'DQ002' as check_id,
    'pay_amount 非负检查' as check_name,
    'dwd_payment_detail' as table_name,
    '有效性' as rule_type,
    'v1' as rule_version,
    0 as is_enabled,
    current_timestamp() as creat_time,
    current_timestamp() as update_time