#!/bin/bash
# Theo dõi lần chạy GitHub Actions mới nhất của repo hiện tại trên notch: vòng tiến độ theo số job
# đã xong, xanh khi pass, đỏ khi fail, bấm vào thì mở trang run. Cần `gh` đã đăng nhập và `jq`.
#   examples/live/gh-ci.sh            # run mới nhất của nhánh hiện tại
#   examples/live/gh-ci.sh 1234567    # một run cụ thể
# Mẹo: `git push && examples/live/gh-ci.sh &` để vừa push vừa theo dõi.
set -euo pipefail
ROOST=$(command -v roost || echo /Applications/Roost.app/Contents/MacOS/roost-hook)
command -v gh >/dev/null && command -v jq >/dev/null || { echo "Cần gh và jq" >&2; exit 1; }

RUN=${1:-}
if [ -z "$RUN" ]; then
  sleep 5   # vừa push xong: đợi GitHub tạo run
  BRANCH=$(git rev-parse --abbrev-ref HEAD)
  RUN=$(gh run list --branch "$BRANCH" --limit 1 --json databaseId --jq '.[0].databaseId')
fi
[ -n "$RUN" ] || { echo "Không thấy run nào" >&2; exit 1; }

ID="gh-$RUN"
STARTED=0
LAST=""
while :; do
  JSON=$(gh run view "$RUN" --json status,conclusion,workflowName,displayTitle,url,jobs)
  STATUS=$(jq -r .status <<<"$JSON")
  NAME=$(jq -r .workflowName <<<"$JSON")
  URL=$(jq -r .url <<<"$JSON")
  TOTAL=$(jq '.jobs | length' <<<"$JSON")
  DONE=$(jq '[.jobs[] | select(.status == "completed")] | length' <<<"$JSON")
  CURRENT=$(jq -r '[.jobs[] | select(.status == "in_progress") | .name][0] // ""' <<<"$JSON")
  PCT=$(( TOTAL > 0 ? DONE * 100 / TOTAL : 0 ))

  if [ "$STATUS" = completed ]; then
    CONCLUSION=$(jq -r .conclusion <<<"$JSON")
    if [ "$CONCLUSION" = success ]; then TONE=green; STATE="Pass, $TOTAL job"; else TONE=red; STATE="Kết quả: $CONCLUSION"; fi
    [ $STARTED = 1 ] || "$ROOST" live start "$NAME" --id "$ID" --quiet --app GitHub --icon hammer.fill --open "$URL"
    "$ROOST" live end --id "$ID" --tone "$TONE" --state "$STATE" --value "$DONE/$TOTAL" --dismiss 20
    exit 0
  fi

  STATE=${CURRENT:-"Đang chờ runner"}
  if [ $STARTED = 0 ]; then
    "$ROOST" live start "$NAME" --id "$ID" --app GitHub --icon hammer.fill --open "$URL" \
      --state "$STATE" --progress "$PCT" --value "$DONE/$TOTAL" --stale 3600
    STARTED=1
  elif [ "$STATE|$DONE" != "$LAST" ]; then
    "$ROOST" live update --id "$ID" --state "$STATE" --progress "$PCT" --value "$DONE/$TOTAL" --stale 3600
  fi
  LAST="$STATE|$DONE"
  sleep 15
done
