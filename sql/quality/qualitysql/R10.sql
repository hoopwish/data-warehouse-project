--告警表ods_order_item
--整行为空
select *
from demo.ods_order_item
where order_no = ''
  and item_id = ''
  and sku_id = ''
  and qty = ''
  and unit_price = ''
  and item_amt = ''
  and item_discount = '';
