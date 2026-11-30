#!/bin/bash
# Giả lập tỷ số một trận bóng: tỷ số nằm trên cánh notch, có bàn thắng thì thả thẻ xuống.
# Muốn dùng dữ liệu thật: thay phần giả lập bằng một vòng lặp gọi API tỷ số (football-data.org,
# api-football…) mỗi 30-60 giây, chỉ gửi `update` khi tỷ số hoặc phút thay đổi.
#   examples/live/score-demo.sh
set -euo pipefail
ROOST=$(command -v roost || echo /Applications/Roost.app/Contents/MacOS/roost-hook)
ID=match-demo

"$ROOST" live start "Việt Nam vs Thái Lan" --id "$ID" --app "Bóng đá" --icon soccerball \
  --value "0-0" --state "Hiệp 1, phút 1" --tone green
sleep 3
"$ROOST" live update --id "$ID" --value "1-0" --state "Phút 23: Tiến Linh ghi bàn" --alert
sleep 3
"$ROOST" live update --id "$ID" --value "1-0" --state "Nghỉ giữa hiệp" --tone yellow
sleep 3
"$ROOST" live update --id "$ID" --value "2-1" --state "Phút 78: Quang Hải sút phạt thành bàn" --tone green --alert
sleep 3
"$ROOST" live end --id "$ID" --value "2-1" --state "Hết trận. Việt Nam thắng" --dismiss 15
