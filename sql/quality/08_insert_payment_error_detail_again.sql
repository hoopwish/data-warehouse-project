--这段sql主要用于检测 新增异常发现明细，但不创建新的问题编号（同一个问题）
insert INTO TABLE dwd_payment_error_detail
partition (check_dt ='2026-11-26')
SELECT 
    'ERR002' as error_id,
    i.issue_id,
    'batch_20261126_002' as batch_id,
    i.check_id,
    'dwd_payment_detail' as table_name,
    p.source_record_id,
    'payment_id is NULL' as error_reason,
    i.last_discover_time as discover_time
from dwd_payment_detail p
join dwd_payment_error_issue i
    on p.source_record_id=i.source_record_id
    and i.check_id ='DQ001'
    and i.error_status in ('PENDING','PROCESSING')
left join dwd_payment_error_detail e 
    on e.batch_id = 'batch_20261126_002'
    and e.check_id='DQ001'
    and e.source_record_id = p.source_record_id
    and e.check_dt ='2026-11-26'
where p.source_record_id ='SRC006'
    and p.payment_id is null
    and e.error_id is null

       set hive.auto.convert.join=false;

    
      