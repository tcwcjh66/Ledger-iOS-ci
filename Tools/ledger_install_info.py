import json
import sqlite3
import sys

path = sys.argv[1]
try:
    con = sqlite3.connect(path)
    con.row_factory = sqlite3.Row
    row = con.execute(
        "select * from installations where name = 'Ledger' and deleted_at is null order by id desc limit 1"
    ).fetchone()
    print(json.dumps(dict(row) if row else {}, ensure_ascii=False))
except Exception:
    print("{}")