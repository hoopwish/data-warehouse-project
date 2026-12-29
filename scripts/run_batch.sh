#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -ne 5 ]; then
  echo "usage: $0 <task1|task2|task3|all> <check_dt> <batch_id> <dt> <batch_time>" >&2
  exit 2
fi

STEP=$1
CHECK_DT=$2
BATCH_ID=$3
DT=$4
BATCH_TIME=$5

SPARK_SQL=/opt/spark/bin/spark-demo
SQL_DIR=/project/sql/quality
LOG_DIR=/project/logs
mkdir -p "$LOG_DIR"
RUN_LOG="$LOG_DIR/${BATCH_ID}_${STEP}.log"

run_step() {
  local name=$1 file=$2

  # Spark 写表用表级临时目录 <table>/_temporary/0：
  # 两个作业同时写同一张表会互相删除临时文件（FileNotFoundException）。
  # 所以按“步骤→写表组”加锁，组间不相交：
  #   task1 → rule_run + result        task2 → issue/detail/log/stage        task3 → summary
  exec 9>"$LOG_DIR/.write_${name}.lock"
  echo "[$(date '+%F %T')] WAIT  $name write lock" | tee -a "$RUN_LOG"
  flock 9

  # 测试钩子：FAIL_STEP=task1 时模拟第一步失败，用来验证"失败即停"
  if [ "${FAIL_STEP:-}" = "$name" ]; then
    echo "[$(date '+%F %T')] INJECTED FAILURE $name" | tee -a "$RUN_LOG"
    exit 1
  fi

  echo "[$(date '+%F %T')] START $name" | tee -a "$RUN_LOG"
  if "$SPARK_SQL" \
      --conf spark.sql.cli.continueOnError=false \
      --hivevar check_dt="$CHECK_DT" \
      --hivevar batch_id="$BATCH_ID" \
      --hivevar dt="$DT" \
      --hivevar batch_time="$BATCH_TIME" \
      -f "$SQL_DIR/$file" >> "$RUN_LOG" 2>&1; then
    echo "[$(date '+%F %T')] OK    $name" | tee -a "$RUN_LOG"
  else
    echo "[$(date '+%F %T')] FAIL  $name (see $RUN_LOG)" | tee -a "$RUN_LOG"
    exit 1
  fi
}

case "$STEP" in
  task1) run_step task1 22_task1_final.sql ;;
  task2) run_step task2 23_task2_final.sql ;;
  task3) run_step task3 24_task3_final.sql ;;
  all)
    run_step task1 22_task1_final.sql
    run_step task2 23_task2_final.sql
    run_step task3 24_task3_final.sql
    ;;
  *)
    echo "unknown step: $STEP" >&2
    exit 2
    ;;
esac
