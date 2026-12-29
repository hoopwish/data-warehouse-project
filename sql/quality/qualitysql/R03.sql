--告警表ods_order
--金额三位小数或者更多
select *
from demo.ods_order
where total_amt rlike '^[0-9]+[.][0-9]{3,}$';
