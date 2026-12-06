#!/bin/bash
# Cho mèo trên bàn phím (desktop pet) đi qua các trạng thái Claude Code bằng hook giả:
#   đeo kính (đang nghĩ) → vẫy tay + "!" (cần bạn) → đeo kính lại → ăn mừng (xong).
#   scripts/demo-pet-agent.sh [số giây mỗi bước, mặc định 6]
# Cần bật thú cưng trên màn hình (Premium) trong Cài đặt. Bước "cần bạn" có âm báo và thẻ nhanh trên notch.
# Nếu thú cưng trên notch là Rái thì lượt xong được tính một con cá như lượt Claude Code thật.
set -euo pipefail

HOOK="/Applications/Roost.app/Contents/MacOS/roost-hook"
[[ -x "$HOOK" ]] || { echo "Chưa thấy $HOOK. Cài app trước: ./build.sh install"; exit 1; }

STEP="${1:-6}"
SESSION="roost-pet-demo-$(date +%s)"
CWD="/tmp/roost-demo/my-app"

send() {
  printf '{"session_id":"%s","cwd":"%s","hook_event_name":"%s"%s}' "$SESSION" "$CWD" "$1" "${2:-}" \
    | env -u CLAUDE_PID "$HOOK" >/dev/null || true
}

echo "Đang nghĩ: mèo đeo kính"
send UserPromptSubmit
sleep "$STEP"

echo "Cần bạn: mèo vẫy tay"
send Notification ',"notification_type":"permission_prompt","message":"Claude needs your permission to use Bash"'
sleep "$STEP"

echo "Chạy tiếp: đeo kính lại"
send PostToolUse ',"tool_name":"Bash","tool_input":{"command":"npm test"}'
sleep "$STEP"

echo "Xong: mèo ăn mừng"
send Stop
