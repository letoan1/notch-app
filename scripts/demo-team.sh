#!/bin/bash
# Thử TeamLink (mã hoá đầu cuối) bằng máy thử chạy Node 22+. Chạy không tham số để xem cách dùng.
#   cd server/team-link && npm run dev                   # cửa sổ 1: server ở máy
#   scripts/demo-team.sh create mac-a dev --approve      # cửa sổ 2: tạo team, tự duyệt người xin vào
#   scripts/demo-team.sh invite mac-a                    # in mã mời, dán vào Roost (Cài đặt › TeamLink)
#   scripts/demo-team.sh send mac-a "chào"               # gửi cả team
set -euo pipefail
exec node "$(dirname "$0")/demo-team.mjs" "$@"
