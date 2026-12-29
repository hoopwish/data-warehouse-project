#!/usr/bin/env bash
# ============================================================
# ODS 全量装载驱动（4 张表 × 落地目录里实际存在的每一天）
#
# 唯一输入：批次日期。其余全部派生：
#   dt            ← 目录名 dt=YYYY-MM-DD
#   file_name     ← <表名>_<yyyyMMdd>.csv
#   file_row_cnt  ← 数文件行数（度量，不手写）
#   load_id       ← LD<批次日期>_<表名>_<yyyyMMdd>
#   batch_id      ← batch_<批次日期>_001
#   table_name    ← 常量（每个模板文件自己知道）
#
# 用法（宿主机）：
#   docker exec spark bash /project/scripts/load_ods_all.sh 20261211
#   docker exec spark bash /project/scripts/load_ods_all.sh 20261211 payment
#   docker exec spark bash /project/scripts/load_ods_all.sh 20261211 payment 1   # 只装 1 天
#
# 参数：
#   $1 批次日期 yyyyMMdd（必填）
#   $2 只装某张表 order|order_item|payment|refund（默认 all）
#   $3 每表最多装几天，0=全部（默认 0）
# ============================================================
set -euo pipefail

BATCH_DATE="${1:?用法: load_ods_all.sh <批次日期yyyyMMdd> [表名] [最多天数]}"
ONLY="${2:-all}"
MAX_DAYS="${3:-0}"

BATCH_ID="batch_${BATCH_DATE}_001"
LANDING="/project/data/landing"
LOGDIR="/project/logs"
mkdir -p "$LOGDIR"

declare -A TPL=(
  [order]="/project/sql/ods/load/01_load_ods_order.sql"
  [order_item]="/project/sql/ods/load/02_load_ods_order_item.sql"
  [payment]="/project/sql/ods/load/03_load_ods_payment.sql"
  [refund]="/project/sql/ods/load/04_load_ods_refund.sql"
)
declare -A EXP_ROWS=() EXP_DAYS=()

# 模板展开：只替换 5 个变量，不碰表名
expand() { # $1=模板 $2=dt $3=file $4=rows $5=load_id
  sed -e 's/\r$//' \
      -e "s|\${dt}|$2|g" \
      -e "s|\${file_name}|$3|g" \
      -e "s|\${file_row_cnt}|$4|g" \
      -e "s|\${load_id}|$5|g" \
      -e "s|\${batch_id}|${BATCH_ID}|g" \
      "$1"
}

run_table() {
  local t="$1"
  local tpl="${TPL[$t]}"
  local out="/tmp/load_${t}.sql"
  : > "$out"
  local n=0

  for d in "$LANDING/$t"/dt=*; do
    [ -d "$d" ] || continue
    local dt="${d##*dt=}"
    local dtn="${dt//-/}"
    local file="${t}_${dtn}.csv"
    if [ ! -f "$d/$file" ]; then
      echo "[ERROR] 文件不存在: $d/$file" >&2
      return 1
    fi
    local rows
    rows=$(awk 'END{print NR}' "$d/$file")
    local load_id="LD${BATCH_DATE}_${t}_${dtn}"
    expand "$tpl" "$dt" "$file" "$rows" "$load_id" >> "$out"
    EXP_ROWS[$t]=$(( ${EXP_ROWS[$t]:-0} + rows ))
    EXP_DAYS[$t]=$(( ${EXP_DAYS[$t]:-0} + 1 ))
    n=$((n+1))
    if [ "$MAX_DAYS" -gt 0 ] && [ "$n" -ge "$MAX_DAYS" ]; then break; fi
  done

  echo "[$(date +%T)] ${t}: ${n} 天 → ${out}"
  /opt/spark/bin/spark-demo \
      --conf spark.sql.cli.continueOnError=false \
      -f "$out" > "${LOGDIR}/load_ods_${t}_${BATCH_DATE}.log" 2>&1
  echo "[$(date +%T)] ${t}: OK（日志 ${LOGDIR}/load_ods_${t}_${BATCH_DATE}.log）"
}

for t in order order_item payment refund; do
  if [ "$ONLY" != "all" ] && [ "$ONLY" != "$t" ]; then continue; fi
  run_table "$t"
done

# 对账用的期望值来自文件本身（不是日志）。
# 注意：ods_load_log 是 append-only，重跑会涨，不能拿来求和当数据量。
{
  echo "set spark.sql.session.timeZone=Asia/Shanghai;"
  first=1
  for t in order order_item payment refund; do
    [ -n "${EXP_DAYS[$t]:-}" ] || continue
    [ "$first" -eq 1 ] || echo "union all"
    first=0
    echo "select 'ods_${t}' as table_name,"
    echo "       ${EXP_DAYS[$t]} as dirs_expected, ${EXP_ROWS[$t]} as rows_expected,"
    echo "       count(distinct dt) as dirs_actual, count(*) as rows_actual,"
    echo "       case when count(distinct dt) = ${EXP_DAYS[$t]} and count(*) = ${EXP_ROWS[$t]}"
    echo "            then 'PASS' else 'FAIL' end as result"
    echo "from demo.ods_${t}"
  done
} > /tmp/ods_check.sql

echo "===== 对账（batch_id=${BATCH_ID}，边际=文件行数）====="
/opt/spark/bin/spark-demo --conf spark.sql.cli.continueOnError=false -f /tmp/ods_check.sql
