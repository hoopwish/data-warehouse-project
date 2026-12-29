-- 模板：5 个变量由 scripts/load_ods_all.sh 用 sed 展开后执行
--   ${dt} / ${file_name} / ${file_row_cnt} / ${load_id} / ${batch_id}
-- 单日测试：docker exec spark bash /project/scripts/load_ods_all.sh 20261211 refund 1
set spark.sql.session.timeZone=Asia/Shanghai;

load data local inpath '/project/data/landing/refund/dt=${dt}/${file_name}'
    overwrite into table demo.ods_refund partition (dt='${dt}');

insert into table demo.ods_load_log
select '${load_id}'      as load_id,
       'ods_refund'      as table_name,
       '${file_name}'    as source_file,
       '${dt}'           as dt,
       ${file_row_cnt}   as file_row_cnt,
       (select count(*) from demo.ods_refund where dt='${dt}') as loaded_row_cnt,
       'SUCCESS'         as load_status,
       from_unixtime(unix_timestamp()) as etl_time,
       '${batch_id}'     as batch_id;
