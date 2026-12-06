#!/bin/bash
# Cho mèo trên bàn phím (desktop pet) đi qua các trạng thái Claude Code bằng hook giả:
#   đeo kính (đang nghĩ) → vẫy tay + "!" (cần bạn) → đeo kính lại → ăn mừng (xong).
#   scripts/demo-pet-agent.sh [--codex] [số giây mỗi bước, mặc định 6]
#   --codex: gửi như hook của Codex (roost-hook --codex). Codex không có Notification, nên bước
#   "cần bạn" của Codex là một thẻ xin quyền thật trên notch (tự huỷ sau 20 giây nếu không bấm).
# Cần bật thú cưng trên màn hình (Premium) trong Cài đặt. Bước "cần bạn" có âm báo và thẻ nhanh trên notch.
# Nếu thú cưng trên notch là Rái thì lượt xong được tính một con cá như lượt Claude Code thật.
set -euo pipefail

HOOK="/Applications/Roost.app/Contents/MacOS/roost-hook"
[[ -x "$HOOK" ]] || { echo "Chưa thấy $HOOK. Cài app trước: ./build.sh install"; exit 1; }

AGENT=()
if [[ "${1:-}" == "--codex" ]]; then AGENT=(--codex); shift; fi
STEP="${1:-6}"
SESSION="roost-pet-demo-$(date +%s)"
CWD="/tmp/roost-demo/my-app"

send() {
  printf '{"session_id":"%s","cwd":"%s","hook_event_name":"%s"%s}' "$SESSION" "$CWD" "$1" "${2:-}" \
    | env -u CLAUDE_PID "$HOOK" ${AGENT[@]+"${AGENT[@]}"} >/dev/null || true
}

echo "Đang nghĩ: mèo đeo kính"
send UserPromptSubmit
sleep "$STEP"

echo "Cần bạn: mèo vẫy tay"
if [[ ${#AGENT[@]} -gt 0 ]]; then
  printf '{"session_id":"%s","cwd":"%s","hook_event_name":"PermissionRequest","tool_name":"Bash","tool_input":{"command":"npm test"}}' \
    "$SESSION" "$CWD" | env -u CLAUDE_PID NOTCH_HOOK_TIMEOUT=20 "$HOOK" --codex >/dev/null || true
else
  send Notification ',"notification_type":"permission_prompt","message":"Claude needs your permission to use Bash"'
  sleep "$STEP"
fi

echo "Chạy tiếp: đeo kính lại"
send PostToolUse ',"tool_name":"Bash","tool_input":{"command":"npm test"}'
sleep "$STEP"

echo "Xong: mèo ăn mừng"
send Stop
