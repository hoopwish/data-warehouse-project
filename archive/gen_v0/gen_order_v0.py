# -*- coding: utf-8 -*-
"""
订单数据生成器 v0
=================
只造 1 天（2026-09-01）、100 单，用来跑通「生成文件 -> 导入 ODS」的链路。

刻意的设定（每一条后面都要用到）：
  - random.seed(42) 固定种子：同一份代码跑多少遍，文件必须逐字节相同（可复现）
  - 只给 20 个用户造 100 单：自然产生复购，后面算复购率用得上
  - 12% 的订单是 CREATED（下单未付款）：后面算支付转化率用得上
  - 金额 10~500 均匀分布：TODO 之后改成对数正态，更像真实客单价
  - 文件不带表头：列顺序由数据契约保证，Hive / Spark 才能读出相同行数
"""

import csv
import datetime
import random

# ------------------------------------------------------------------ 参数
SEED = 42
BIZ_DATE = "2026-09-01"
ORDER_CNT = 100
USER_POOL = 20          # 20 个用户 -> 100 单，必然有人复购
UNPAID_RATE = 0.12

OUT = r"D:\shucang\data-warehouse-project\data\landing\order\dt=2026-09-01\order_20260901.csv"


def main() -> None:
    random.seed(SEED)
    base = datetime.datetime.strptime(BIZ_DATE, "%Y-%m-%d")

    with open(OUT, "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        for i in range(1, ORDER_CNT + 1):
            order_no = f"A{i:04d}"
            user_id = f"U{random.randint(1, USER_POOL):04d}"
            item_cnt = random.randint(1, 4)
            total_amt = f"{random.uniform(10, 500):.2f}"
            ts = base + datetime.timedelta(seconds=random.randint(0, 86399))
            order_time = ts.strftime("%Y-%m-%d %H:%M:%S")
            order_status = "CREATED" if random.random() < UNPAID_RATE else "PAID"

            w.writerow([order_no, user_id, item_cnt, total_amt, order_time, order_status])

    print(f"ok: {ORDER_CNT} rows -> {OUT}")


if __name__ == "__main__":
    main()
