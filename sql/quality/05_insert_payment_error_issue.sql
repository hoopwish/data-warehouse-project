--测试异常状态表
INSERT INTO TABLE dwd_payment_error_issue
SELECT 
    'issue01' as issue_Id,
    p.source_record_id,
    'DQ001' as check_id,
    'PENDING' as error_status,
    current_timestamp as first_discover_time,
    current_timestamp as last_discover_time,
    cast(NULL as timestamp) as handle_time,
    cast(NULL as string) as handle_remake
from dwd_payment_detail p
left JOIN dwd_payment_error_issue i  
    on p.source_record_id=i.source_record_id
    and i.check_id='DQ001'
    and i.error_status in ('PENDING',"PROCESSING",'IGNORED')
where p.source_record_id='SRC006'
    AND payment_id IS NULL
    AND i.issue_id is NULL;

    set hive.auto.convert.join=false;

