#!/bin/zsh
# Đo CPU của Roost đang chạy theo từng kịch bản, so với ngưỡng (xem plans/smoothness-and-ui-hardening.md).
#   scripts/perf-check.sh [số mẫu mỗi kịch bản, mặc định 12]
# Chạy lúc máy rảnh. Script di chuột và nhấn Shift (không bấm, không gõ chữ), cuối cùng trả chuột về chỗ cũ.
# Terminal cần quyền Trợ năng để gửi sự kiện giả. Thoát mã 1 nếu có kịch bản vượt ngưỡng.
set -u
cd "$(dirname "$0")/.."

samples=${1:-12}
pid=$(pgrep -x Roost | head -1)
[[ -z "$pid" ]] && { echo "Roost is not running."; exit 2; }

# Biên dịch công cụ một lần (chạy bằng `swift` thông dịch thì khởi động chậm).
tool_dir="${TMPDIR:-/tmp}/roost-perf"
tool="$tool_dir/synth-input"
mkdir -p "$tool_dir"
if [[ ! -x "$tool" || scripts/synth-input.swift -nt "$tool" ]]; then
  swiftc -O scripts/synth-input.swift -o "$tool" || exit 2
fi

# Trung bình và cao nhất của %CPU, bỏ mẫu đầu (top tính mẫu đầu từ lúc tiến trình khởi động).
cpu() {
  top -pid $pid -l $((samples + 1)) -s 1 -stats pid,cpu |
    awk -v p=$pid '$1==p{n++; if(n>1){s+=$2; c++; if($2>m)m=$2}} END{printf "%.1f %.1f", s/c, m}'
}

failed=0
rows=()
# scenario <tên> <chế độ synth-input hoặc "-"> <ngưỡng hoặc "-">
scenario() {
  local name=$1 input=$2 limit=$3 result avg max verdict
  if [[ $input != - ]]; then "$tool" $input $((samples + 3)) & sleep 1; fi
  result=$(cpu)
  [[ $input != - ]] && wait
  avg=${result% *}; max=${result#* }
  if [[ $limit == - ]]; then verdict="-"
  elif (( avg <= limit )); then verdict="ok"
  else verdict="OVER"; failed=1
  fi
  rows+=("$(printf "%-28s %7s%% %7s%% %8s %6s" $name $avg $max $limit $verdict)")
  sleep 3
}

start=$("$tool" where)
pet=$(defaults read io.github.letoan1.roost desktopPet.enabled 2>/dev/null || echo 0)
echo "Roost pid $pid, desktop pet $([[ $pet == 1 ]] && echo on || echo off), $samples samples per scenario"

scenario idle         -       0.5
scenario mouse-far    far     1.5
scenario mouse-near   near    -
scenario hover-open   hover   1.5
"$tool" far 1 >/dev/null  # rời notch để nó đóng lại
sleep 2
scenario typing       keys    1.0

"$tool" move ${=start}
printf "\n%-28s %8s %8s %8s %6s\n" scenario avg max limit result
printf "%s\n" "${rows[@]}"
exit $failed
