#!/bin/bash
# Thử server TeamLink (Bước 1) bằng WebSocket có sẵn trong Node 22+.
#   cd server/team-link && npm run dev      # cửa sổ 1
#   scripts/demo-team.sh listen mac-a       # cửa sổ 2
#   scripts/demo-team.sh send mac-b "chào"  # cửa sổ 3 (thêm tên máy cuối để gửi riêng)
# TEAM_URL mặc định ws://localhost:8787/team/dev; TEAM_TOKEN lấy từ server/team-link/.dev.vars.
set -euo pipefail
cd "$(dirname "$0")/.."
mode=${1:-}; device=${2:-}
[[ "$mode" =~ ^(listen|send)$ && -n "$device" ]] || { sed -n 3,6p "$0"; exit 1; }
export TEAM_URL=${TEAM_URL:-ws://localhost:8787/team/dev}
export TEAM_TOKEN=${TEAM_TOKEN:-$(sed -n 's/^DEV_TOKEN=//p' server/team-link/.dev.vars 2>/dev/null)}
export MODE=$mode DEVICE=$device TEXT=${3:-} TO=${4:-}
exec node --input-type=module -e '
const { TEAM_URL, TEAM_TOKEN, MODE, DEVICE, TEXT, TO } = process.env;
const ws = new WebSocket(TEAM_URL);
const send = (f) => ws.send(JSON.stringify({ v: 1, ...f }));
ws.onmessage = (e) => {
  if (e.data === "pong") return;
  const f = JSON.parse(e.data);
  if (f.type === "challenge") return send({ type: "hello", device: DEVICE, name: DEVICE, token: TEAM_TOKEN });
  if (f.type === "welcome" && MODE === "send")
    return send({ type: "msg", id: crypto.randomUUID().slice(0, 8), ...(TO ? { to: [TO] } : {}), body: { text: TEXT } });
  if (f.type === "presence") return console.log("online:", f.peers.map((p) => p.device).join(", "));
  if (f.type === "msg") return console.log(`[${f.from}] ${JSON.stringify(f.body)}`);
  if (f.type === "sent") { console.log("đã tới:", f.delivered.join(", ") || "(không ai online)"); return ws.close(); }
  if (f.type === "error") console.error("lỗi:", f.code);
};
ws.onclose = (e) => { if (MODE === "listen") console.log("đóng", e.code); process.exit(0); };
ws.onerror = () => { console.error("không nối được", TEAM_URL); process.exit(1); };
setInterval(() => ws.readyState === 1 && ws.send("ping"), 5 * 60_000);
'
