#!/usr/bin/env bash
set -euo pipefail

# STRIKEZONE v3 — Roblox Open Cloud Place Publisher
PLACE_FILE="${1:-STRIKEZONE-v3.rbxlx}"
if [[ -z "${ROBLOX_API_KEY:-}" || -z "${ROBLOX_PLACE_ID:-}" ]]; then
  echo "ERROR: Set ROBLOX_API_KEY (user-owned, universe:publish) and ROBLOX_PLACE_ID first."
  exit 1
fi
if [[ ! -f "$PLACE_FILE" ]]; then
  echo "ERROR: Place file not found: $PLACE_FILE"
  exit 1
fi

echo "Uploading $PLACE_FILE to Place ID $ROBLOX_PLACE_ID..."
RESP=$(curl --silent --show-error --fail-with-body \
  --request PATCH "https://apis.roblox.com/assets/v1/assets/${ROBLOX_PLACE_ID}" \
  --header "x-api-key: ${ROBLOX_API_KEY}" \
  --form "request={\"assetId\": ${ROBLOX_PLACE_ID}, \"assetType\": \"Place\", \"published\": true}" \
  --form "fileContent=@${PLACE_FILE};type=application/xml")

OP_PATH=$(python3 -c 'import json,sys; print(json.loads(sys.argv[1]).get("path",""))' "$RESP")
if [[ -z "$OP_PATH" ]]; then
  echo "ERROR: Missing operation path in response: $RESP"
  exit 1
fi

for i in $(seq 1 30); do
  POLL=$(curl --silent --show-error --request GET "https://apis.roblox.com/assets/v1/${OP_PATH}" --header "x-api-key: ${ROBLOX_API_KEY}")
  DONE=$(python3 -c 'import json,sys; print(str(json.loads(sys.argv[1]).get("done", False)).lower())' "$POLL")
  echo "[$i] done=$DONE"
  if [[ "$DONE" == "true" ]]; then
    echo "Published successfully: $POLL"
    exit 0
  fi
  sleep 2
done
echo "Timed out waiting for publish completion."
exit 1
