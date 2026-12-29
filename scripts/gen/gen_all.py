# -*- coding: utf-8 -*-
"""
四张源表生成器 v1
=================
产出 91 天（2026-09-01 ~ 2026-11-30）的「源系统导出文件」，外加一份真值清单。

设计要点：
  1. 固定种子 SEED -> 重跑逐字节相同（可复现）
  2. 先造 order_item，再聚合出 order 的金额 -> 订单行之和 == 订单金额（关系自洽）
  3. 支付时间晚于下单；退款时间晚于支付 1~15 天 -> 跨日（口径坑的素材）
  4. 文件不带表头 -> Hive / Spark 读出行数一致
  5. 注入 10 类脏数据，逐条写入 truth/injected_anomalies.csv（规则开发时不许看）

字段口径：
  order.total_amt     = 商品总金额（= sum(order_item.item_amt)）
  order.discount_amt  = 订单级优惠（= sum(order_item.item_discount)）
  order.freight_amt   = 运费（满 99 包邮）
  order.payable_amt   = total_amt - discount_amt + freight_amt
  payment.pay_amt     = 实付金额（正常 == order.payable_amt）
"""

import csv
import datetime as dt
import os
import random

# ------------------------------------------------------------------ 参数
SEED = 42
START = dt.date(2026, 9, 1)
DAYS = 91                       # 2026-09-01 ~ 2026-11-30
ORDERS_PER_DAY = 800
USER_POOL = 5000
ITEM_POOL = 2000
CATEGORY_CNT = 8
CHANNELS = ["TMALL", "JD", "PDD"]
CHANNEL_W = [0.50, 0.30, 0.20]
PROVINCES = ["110000", "310000", "440000", "330000", "510000", "420000"]
UNPAID_RATE = 0.12
REFUND_RATE = 0.06
FREE_SHIP_THRESHOLD = 99.0
FREIGHT = 8.0

ROOT = r"D:\shucang\data-warehouse-project\data"
LANDING = os.path.join(ROOT, "landing")
TRUTH = os.path.join(ROOT, "truth")
MOJIBAKE = "\u9ac0\u5938\u93c8"   # 乱码样例：GBK 字节被当成 UTF-8 读出来的样子

# 脏数据注入比例（每类独立）
INJECT_RATE = {
    "R01_重复投递": 0.002,
    "R02_主从断裂": 0.001,
    "R03_金额三位小数": 0.003,
    "R04_支付早于下单": 0.001,
    "R05_状态回退": 0.001,
    "R06_编码乱码": 0.002,
    "R07_负支付无退款": 0.001,
    "R08_枚举越界": 0.002,
    "R09_重复下单": 0.001,
    "R10_整行全NULL": 0.001,
}


def pct_pick(items: list, rate: float) -> list:
    """按比例随机挑一批元素（用已经 seed 好的 random）。"""
    n = max(1, int(len(items) * rate)) if items else 0
    n = min(n, len(items))
    return random.sample(items, n) if n else []


def build_item_price_table() -> dict:
    """每个 SKU 一个稳定的基准价：9.9 ~ 2999（长尾）。"""
    table = {}
    for item_id in range(1, ITEM_POOL + 1):
        price = min(2999.0, 9.9 * (1.0 + random.lognormvariate(0.0, 1.0)))
        table[item_id] = round(price, 2)
    return table


def main() -> None:
    random.seed(SEED)
    item_price = build_item_price_table()

    orders, items, payments, refunds = [], [], [], []
    truth = []
    seq = 0

    # ---------------------------------------------------------- 造订单
    for d in range(DAYS):
        day = START + dt.timedelta(days=d)
        for _ in range(ORDERS_PER_DAY):
            seq += 1
            order_no = f"A{seq:06d}"
            user_id = f"U{random.randint(1, USER_POOL):04d}"
            channel = random.choices(CHANNELS, weights=CHANNEL_W)[0]
            province = random.choice(PROVINCES)
            order_time = dt.datetime.combine(day, dt.time(0, 0, 0)) + dt.timedelta(
                seconds=random.randint(0, 86399)
            )

            n_item = random.choices([1, 2, 3, 4, 5], weights=[0.45, 0.28, 0.15, 0.08, 0.04])[0]
            goods_amt = 0.0
            disc_amt = 0.0
            for _ in range(n_item):
                item_id = random.randint(1, ITEM_POOL)
                sku_id = f"S{item_id:05d}"
                qty = random.choices([1, 2, 3], weights=[0.75, 0.18, 0.07])[0]
                unit_price = round(item_price[item_id] * random.uniform(0.90, 1.10), 2)
                item_amt = round(unit_price * qty, 2)
                item_disc = round(item_amt * random.uniform(0.0, 0.10), 2)
                goods_amt += item_amt
                disc_amt += item_disc
                items.append(
                    {
                        "order_no": order_no,
                        "item_id": f"I{item_id:05d}",
                        "sku_id": sku_id,
                        "qty": qty,
                        "unit_price": f"{unit_price:.2f}",
                        "item_amt": f"{item_amt:.2f}",
                        "item_discount": f"{item_disc:.2f}",
                        "dt": order_time.date(),
                    }
                )

            goods_amt = round(goods_amt, 2)
            disc_amt = round(disc_amt, 2)
            freight = 0.0 if goods_amt >= FREE_SHIP_THRESHOLD else FREIGHT
            payable = round(goods_amt - disc_amt + freight, 2)

            paid = random.random() >= UNPAID_RATE
            orders.append(
                {
                    "order_no": order_no,
                    "user_id": user_id,
                    "item_cnt": n_item,
                    "total_amt": goods_amt,
                    "discount_amt": disc_amt,
                    "freight_amt": freight,
                    "payable_amt": payable,
                    "channel_code": channel,
                    "province_code": province,
                    "order_time": order_time,
                    "order_status": "PAID" if paid else "CREATED",
                    "src_update_time": order_time + dt.timedelta(minutes=random.randint(1, 30)),
                    "dt": order_time.date(),
                }
            )

            if not paid:
                continue

            # ------------------------------------------------------ 支付
            delay_min = int(random.lognormvariate(2.4, 1.1))  # 中位数 ~11 分钟，有长尾
            delay_min = min(delay_min, 60 * 24 * 3)
            pay_time = order_time + dt.timedelta(minutes=delay_min)
            pay_no = f"P{seq:08d}"
            payments.append(
                {
                    "payment_no": pay_no,
                    "order_no": order_no,
                    "pay_channel": random.choices(["ALIPAY", "WECHAT", "CARD"], weights=[0.55, 0.35, 0.10])[0],
                    "pay_amt": f"{payable:.2f}",
                    "pay_time": pay_time,
                    "pay_status": "SUCCESS",
                    "src_update_time": pay_time + dt.timedelta(seconds=random.randint(1, 120)),
                    "dt": pay_time.date(),
                }
            )

            # ------------------------------------------------------ 退款
            if random.random() < REFUND_RATE:
                rdelay_days = random.randint(1, 15)
                refund_time = pay_time + dt.timedelta(
                    days=rdelay_days, seconds=random.randint(0, 86399)
                )
                ratio = random.choices([1.0, 0.5], weights=[0.75, 0.25])[0]
                r_amt = round(payable * ratio, 2)
                refunds.append(
                    {
                        "refund_no": f"R{seq:08d}",
                        "order_no": order_no,
                        "payment_no": pay_no,
                        "refund_amt": f"{r_amt:.2f}",
                        "refund_reason": random.choice(
                            ["七天无理由", "包装破损", "发错货", "质量问题", "不想要了"]
                        ),
                        "apply_time": refund_time - dt.timedelta(hours=random.randint(1, 48)),
                        "refund_time": refund_time,
                        "refund_status": "SUCCESS",
                        "dt": refund_time.date(),
                    }
                )

    # ---------------------------------------------------------- 注入脏数据
    # R01 重复投递：把一小撮支付原样再投一次（落到次日文件），模拟源系统重推
    for p in pct_pick(payments, INJECT_RATE["R01_重复投递"]):
        dup = dict(p)
        dup["dt"] = p["dt"] + dt.timedelta(days=1)
        dup["src_update_time"] = p["src_update_time"] + dt.timedelta(days=1)
        payments.append(dup)
        truth.append(["R01_重复投递", "payment", p["payment_no"], p["dt"], "整行重复（次日文件再投一次）"])

    # R02 主从断裂：订单在，订单行全缺
    broken = {o["order_no"] for o in pct_pick(orders, INJECT_RATE["R02_主从断裂"])}
    items = [i for i in items if i["order_no"] not in broken]
    for no in broken:
        truth.append(["R02_主从断裂", "order_item", no, "", "该订单所有订单行被剔除"])

    # R03 金额三位小数
    for o in pct_pick(orders, INJECT_RATE["R03_金额三位小数"]):
        o["total_amt"] = round(o["total_amt"] + 0.005, 3)
        truth.append(["R03_金额三位小数", "order", o["order_no"], o["dt"], f"total_amt={o['total_amt']}"])

    # R04 支付时间早于下单时间
    order_time_by_no = {o["order_no"]: o["order_time"] for o in orders}
    for p in pct_pick(payments, INJECT_RATE["R04_支付早于下单"]):
        p["pay_time"] = order_time_by_no[p["order_no"]] - dt.timedelta(hours=random.randint(1, 6))
        p["dt"] = p["pay_time"].date()
        truth.append(["R04_支付早于下单", "payment", p["payment_no"], p["dt"], "pay_time < order_time"])

    # R05 状态回退：有支付流水，订单状态却是 CREATED
    for o in pct_pick([x for x in orders if x["order_status"] == "PAID"], INJECT_RATE["R05_状态回退"]):
        o["order_status"] = "CREATED"
        truth.append(["R05_状态回退", "order", o["order_no"], o["dt"], "有支付流水但状态=CREATED"])

    # R06 编码乱码
    for o in pct_pick(orders, INJECT_RATE["R06_编码乱码"]):
        o["province_code"] = MOJIBAKE
        truth.append(["R06_编码乱码", "order", o["order_no"], o["dt"], "GBK 字节塞进 UTF-8"])

    # R07 负支付金额且无退款单
    for p in pct_pick(payments, INJECT_RATE["R07_负支付无退款"]):
        if not p["pay_amt"].startswith("-"):
            p["pay_amt"] = f"-{p['pay_amt']}"
            truth.append(["R07_负支付无退款", "payment", p["payment_no"], p["dt"], "pay_amt 为负但无对应退款单"])

    # R08 枚举越界
    for p in pct_pick(payments, INJECT_RATE["R08_枚举越界"]):
        p["pay_channel"] = "UNKNOWN"
        truth.append(["R08_枚举越界", "payment", p["payment_no"], p["dt"], "pay_channel=UNKNOWN"])

    # R09 重复下单：字段相同但 order_no 不同
    for o in pct_pick(orders, INJECT_RATE["R09_重复下单"]):
        seq += 1
        dup = dict(o)
        dup["order_no"] = f"A{seq:06d}"
        orders.append(dup)
        truth.append(["R09_重复下单", "order", dup["order_no"], dup["dt"], f"与 {o['order_no']} 各字段相同"])

    # R10 整行全 NULL
    for i in pct_pick(items, INJECT_RATE["R10_整行全NULL"]):
        items.append(
            {
                "order_no": "",
                "item_id": "",
                "sku_id": "",
                "qty": "",
                "unit_price": "",
                "item_amt": "",
                "item_discount": "",
                "dt": i["dt"],
            }
        )
        truth.append(["R10_整行全NULL", "order_item", "", i["dt"], "整行只有分隔符，内容全空"])

    # ---------------------------------------------------------- 落文件
    def write_table(name: str, rows: list, header: list) -> int:
        by_day = {}
        for r in rows:
            by_day.setdefault(r["dt"], []).append(r)

        total = 0
        for day, day_rows in by_day.items():
            folder = os.path.join(LANDING, name, f"dt={day}")
            os.makedirs(folder, exist_ok=True)
            path = os.path.join(folder, f"{name}_{day.strftime('%Y%m%d')}.csv")
            with open(path, "w", newline="", encoding="utf-8") as f:
                w = csv.writer(f)
                for r in day_rows:
                    vals = []
                    for h in header:
                        v = r.get(h, "")
                        if isinstance(v, dt.datetime):
                            v = v.strftime("%Y-%m-%d %H:%M:%S")
                        vals.append(v)
                    w.writerow(vals)
            total += len(day_rows)
        return total

    n_order = write_table(
        "order",
        orders,
        ["order_no", "user_id", "item_cnt", "total_amt", "discount_amt", "freight_amt",
         "payable_amt", "channel_code", "province_code", "order_time", "order_status",
         "src_update_time"],
    )
    n_item = write_table(
        "order_item",
        items,
        ["order_no", "item_id", "sku_id", "qty", "unit_price", "item_amt", "item_discount"],
    )
    n_pay = write_table(
        "payment",
        payments,
        ["payment_no", "order_no", "pay_channel", "pay_amt", "pay_time", "pay_status",
         "src_update_time"],
    )
    n_ref = write_table(
        "refund",
        refunds,
        ["refund_no", "order_no", "payment_no", "refund_amt", "refund_reason",
         "apply_time", "refund_time", "refund_status"],
    )

    os.makedirs(TRUTH, exist_ok=True)
    with open(os.path.join(TRUTH, "injected_anomalies.csv"), "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["rule_id", "table_name", "business_key", "biz_date", "note"])
        w.writerows(truth)

    # ---------------------------------------------------------- 自检
    paid_cnt = sum(1 for o in orders if o["order_status"] == "PAID")
    print(f"order      : {n_order} 行")
    print(f"order_item : {n_item} 行")
    print(f"payment    : {n_pay} 行")
    print(f"refund     : {n_ref} 行")
    print(f"invoice    : 状态=PAID 的订单 {paid_cnt} 个（脏数据会让它和支付笔数对不上）")
    print(f"truth      : {len(truth)} 条脏数据记录 -> {os.path.join(TRUTH, 'injected_anomalies.csv')}")


if __name__ == "__main__":
    main()
