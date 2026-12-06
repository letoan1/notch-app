#!/bin/zsh
# Chụp notch thu gọn và từng tab mở (trừ Gương) cho mọi giao diện ra PNG, để so trước / sau khi sửa UI.
#   scripts/snapshots.sh [thư mục ra, mặc định build/snapshots/<giờ>]
# Thoát Roost đang chạy, chạy /Applications/Roost.app ở chế độ ROOST_SNAPSHOT_DIR (notch tự mở / đổi giao diện
# khoảng nửa phút, không ghi gì vào cài đặt), rồi mở lại Roost như bình thường.
set -u
cd "$(dirname "$0")/.."
out=${1:-build/snapshots/$(date +%Y%m%d-%H%M%S)}
mkdir -p "$out"
out=$(cd "$out" && pwd)
app=/Applications/Roost.app

osascript -e 'quit app "Roost"' 2>/dev/null
for _ in {1..20}; do pgrep -x Roost >/dev/null || break; sleep 0.25; done
ROOST_SNAPSHOT_DIR="$out" "$app/Contents/MacOS/Roost" >/dev/null 2>&1
open -a "$app"
ls "$out" | wc -l | xargs printf "%s images in $out\n"
