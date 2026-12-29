#!/usr/bin/env python
"""Build Superset's Chinese language pack inside the `superset` container.

Why this exists
---------------
The official apache/superset image ships gettext `.po` catalogs for each
locale but does NOT ship the compiled artifacts:
  * `messages.json`  -> consumed by the React frontend via
                        GET /superset/language_pack/<lang>/
  * `messages.mo`    -> consumed by flask-babel on the server side
Without messages.json the frontend logs "Failed to fetch language pack"
and falls back to English, even after the user picks 简体中文 in the menu.

What it does
------------
1. Reads /app/superset/translations/{zh,zh_TW}/LC_MESSAGES/messages.po
2. Emits messages.json in Jed format (Superset's empty_language_pack.json
   shows the shape: {"domain":"superset","locale_data":{"superset":{...}}})
3. Compiles messages.mo for server-side gettext
4. Applies a few overrides where the official zh catalog is visibly wrong
   (e.g. "Nothing here yet" -> "无触发", "Languages" -> "范围")

Run it:
    docker cp scripts/superset_zh_pack.py superset:/tmp/gen_zh_pack.py
    docker exec -u root superset /app/.venv/bin/python /tmp/gen_zh_pack.py
    docker restart superset

Note: files written inside the container are lost if the container is
removed. Re-run this script after recreating it (or mount a volume).
"""
import json
import os

from babel.messages.mofile import write_mo
from babel.messages.pofile import read_po

BASE = "/app/superset/translations"

# Official zh entries that are wrong enough to confuse learners in a demo.
OVERRIDES = {
    "Home": "首页",
    "Recents": "最近",
    "Mine": "我的",
    "All": "全部",
    "Nothing here yet": "暂无内容",
    "No results": "无结果",
    "View All": "查看全部",
    "SQL Lab": "SQL 实验室",
    "Languages": "语言",
    "Sign In": "登录",
    "Welcome": "欢迎",
    "Select Database and Schema": "选择数据库和模式",
    "Select database": "选择数据库",
    "Select a database": "选择一个数据库",
}


def build_pack(locale: str) -> None:
    po_path = os.path.join(BASE, locale, "LC_MESSAGES", "messages.po")
    with open(po_path, "rb") as f:
        catalog = read_po(f)

    plural_expr = catalog.plural_expr or "0"
    num_plurals = catalog.num_plurals or 1
    pack = {
        "": {
            "domain": "superset",
            "lang": locale,
            "plural_forms": f"nplurals={num_plurals}; plural={plural_expr}",
        }
    }

    count = 0
    for msg in catalog:
        if not msg.id:
            continue
        if isinstance(msg.id, (list, tuple)):
            key = msg.id[0]
            vals = msg.string if isinstance(msg.string, (list, tuple)) else [msg.string]
            vals = [v for v in vals if v]
            if not key or not vals:
                continue
            pack[key] = vals
        else:
            if not msg.string:
                continue
            pack[msg.id] = [msg.string]
        count += 1

    for key, val in OVERRIDES.items():
        pack[key] = [val]

    out_dir = os.path.join(BASE, locale, "LC_MESSAGES")
    json_path = os.path.join(out_dir, "messages.json")
    with open(json_path, "w", encoding="utf8") as f:
        json.dump(
            {"domain": "superset", "locale_data": {"superset": pack}},
            f,
            ensure_ascii=False,
            separators=(",", ":"),
        )
    with open(os.path.join(out_dir, "messages.mo"), "wb") as f:
        write_mo(f, catalog)

    print(f"{locale}: {count} entries -> {json_path} (+messages.mo)")


for loc in ("zh", "zh_TW"):
    build_pack(loc)
