#!/bin/bash
# Thử Live Activity: chạy lần lượt ví dụ giao hàng, tỷ số và `roost live run`.
#   scripts/demo-live.sh
set -euo pipefail
cd "$(dirname "$0")/.."
ROOST=$(command -v roost || echo /Applications/Roost.app/Contents/MacOS/roost-hook)
examples/live/delivery-demo.sh &
sleep 2
examples/live/score-demo.sh &
sleep 2
"$ROOST" live run "Chạy thử 8 giây" --icon hourglass -- sleep 8 || true
wait
