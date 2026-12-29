--要先记住基线
--batch_summary,9
--check_full,10
--result,6

select 'result'  as obj, count(*) as cnt from demo.dwd_quality_check_result
union all
select 'check_full', count(*) from demo.v_quality_check_full
union all
select 'batch_summary', count(*) from demo.v_quality_batch_summary;



--进行swap操作
ALTER TABLE demo.dwd_quality_check_result     RENAME TO demo.dwd_quality_check_result_old;

ALTER TABLE demo.dwd_quality_check_result_v2  RENAME TO demo.dwd_quality_check_result;


--对rule_run 进行swap
select 'rule_run'      as obj, count(*) from demo.dwd_quality_rule_run
union all
select 'check_full',   count(*) from demo.v_quality_check_full
union all
select 'batch_summary',count(*) from demo.v_quality_batch_summary;


ALTER TABLE demo.dwd_quality_rule_run     RENAME TO demo.dwd_quality_rule_run_old;
ALTER TABLE demo.dwd_quality_rule_run_v2  RENAME TO demo.dwd_quality_rule_run;

ALTER TABLE demo.dwd_quality_check_summary     RENAME TO demo.dwd_quality_check_summary_old;
ALTER TABLE demo.dwd_quality_check_summary_v2  RENAME TO demo.dwd_quality_check_summary;

