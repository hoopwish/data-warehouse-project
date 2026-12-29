--告警表ods_payment
--枚举越界  出现合法取值以外的值
select *
from ods_payment
where pay_channel not in('ALIPAY','WECHAT','CARD');