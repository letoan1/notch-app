#!/bin/bash
# Giả lập một đơn giao đồ ăn: chuẩn bị → tài xế lấy món → đang tới (đếm ngược) → đã giao.
# Thay các dòng `sleep` bằng lệnh đọc trạng thái thật (API, email, webhook…) là thành tích hợp thật.
#   examples/live/delivery-demo.sh
set -euo pipefail
ROOST=$(command -v roost || echo /Applications/Roost.app/Contents/MacOS/roost-hook)
ID=food-demo

"$ROOST" live start "Đơn cơm tấm" --id "$ID" --app "Giao hàng" --icon bag.fill \
  --state "Quán đang chuẩn bị món" --eta 25m --progress 10 --tone yellow
sleep 4
"$ROOST" live update --id "$ID" --icon bicycle --state "Tài xế đã lấy món" --eta 12m --progress 45 --tone blue
sleep 4
"$ROOST" live update --id "$ID" --state "Tài xế cách bạn 800 m" --eta 3m --progress 85 --alert
sleep 4
"$ROOST" live end --id "$ID" --icon checkmark.circle.fill --state "Đã giao. Chúc ngon miệng!" --dismiss 10
