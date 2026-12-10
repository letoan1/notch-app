#!/bin/bash
# Xem thống kê ẩn danh của Roost (D1 roost-stats, cần wrangler đã đăng nhập).
#   scripts/stats.sh            # tổng quan 30 ngày
#   scripts/stats.sh sql "..."  # chạy một câu SQL tuỳ ý
set -euo pipefail
cd "$(dirname "$0")/../server/stats"
WHERE=${STATS_WHERE:---remote}   # STATS_WHERE=--local để xem D1 của wrangler dev
q() {
  echo; echo "== $1"
  npx --yes wrangler d1 execute roost-stats $WHERE --json --command "$2" 2>/dev/null | python3 -c '
import json, sys
rows = json.load(sys.stdin)[0]["results"]
if not rows: print("(trống)"); sys.exit()
cols = list(rows[0])
w = [max(len(str(c)), *(len(str(r[c])) for r in rows)) for c in cols]
print("  ".join(str(c).ljust(n) for c, n in zip(cols, w)))
for r in rows: print("  ".join(str(r[c]).ljust(n) for c, n in zip(cols, w)))'
}

if [ "${1:-}" = sql ]; then q "SQL" "$2"; exit; fi

q "Người dùng (DAU 14 ngày)" "SELECT day, COUNT(*) AS users FROM pings WHERE day >= date('now','-14 day') GROUP BY day ORDER BY day"
q "Tổng: 1 / 7 / 30 ngày" "SELECT
  (SELECT COUNT(DISTINCT install) FROM pings WHERE day >= date('now','-1 day')) AS dau,
  (SELECT COUNT(DISTINCT install) FROM pings WHERE day >= date('now','-7 day')) AS wau,
  (SELECT COUNT(DISTINCT install) FROM pings WHERE day >= date('now','-30 day')) AS mau,
  (SELECT COUNT(DISTINCT install) FROM pings WHERE first >= date('now','-7 day')) AS new_7d"
for col in ver os arch lang theme; do
  q "Theo $col (7 ngày)" "SELECT $col, COUNT(DISTINCT install) AS users FROM pings WHERE day >= date('now','-7 day') GROUP BY $col ORDER BY users DESC LIMIT 15"
done
q "Tính năng đang bật (7 ngày, số máy)" "SELECT f.value AS feature, COUNT(DISTINCT install) AS users
  FROM pings, json_each(pings.features) f WHERE day >= date('now','-7 day') GROUP BY feature ORDER BY users DESC"
q "Lượt dùng (7 ngày)" "SELECT c.key AS action, SUM(c.value) AS times, COUNT(DISTINCT install) AS users
  FROM pings, json_each(pings.counts) c WHERE day >= date('now','-7 day') GROUP BY action ORDER BY times DESC"
q "Crash theo phiên bản (7 ngày)" "SELECT ver, COUNT(DISTINCT install) AS users, SUM(crashes) AS crashes, SUM(unclean) AS unclean_exits,
  ROUND(100.0 * COUNT(DISTINCT CASE WHEN crashes > 0 THEN install END) / COUNT(DISTINCT install), 1) AS pct_users_crashed
  FROM pings WHERE day >= date('now','-7 day') GROUP BY ver ORDER BY ver DESC"
# Giữ chân: trong các máy cài đủ lâu, bao nhiêu % còn gửi ping vào ngày thứ N trở đi.
q "Giữ chân (D1 / D7 / D30)" "WITH c AS (SELECT install, MIN(first) AS first, MAX(day) AS last FROM pings GROUP BY install)
  SELECT
    SUM(first <= date('now','-1 day'))  AS n1,  ROUND(100.0 * SUM(first <= date('now','-1 day')  AND last >= date(first,'+1 day'))  / MAX(SUM(first <= date('now','-1 day')), 1), 1)  AS d1_pct,
    SUM(first <= date('now','-7 day'))  AS n7,  ROUND(100.0 * SUM(first <= date('now','-7 day')  AND last >= date(first,'+7 day'))  / MAX(SUM(first <= date('now','-7 day')), 1), 1)  AS d7_pct,
    SUM(first <= date('now','-30 day')) AS n30, ROUND(100.0 * SUM(first <= date('now','-30 day') AND last >= date(first,'+30 day')) / MAX(SUM(first <= date('now','-30 day')), 1), 1) AS d30_pct
  FROM c"
q "Giữ chân theo tuần cài (D7)" "WITH c AS (SELECT install, MIN(first) AS first, MAX(day) AS last FROM pings GROUP BY install)
  SELECT strftime('%Y-W%W', first) AS cohort, COUNT(*) AS installs,
    ROUND(100.0 * SUM(last >= date(first,'+7 day')) / COUNT(*), 1) AS d7_pct
  FROM c WHERE first <= date('now','-7 day') GROUP BY cohort ORDER BY cohort DESC LIMIT 12"
