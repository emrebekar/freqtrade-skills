#!/usr/bin/env bash
# Build a small Docker Freqtrade project in the current (empty) eval workspace from the repo's
# test data. Usage: scaffold-project.sh <strategy file under tests/>. Needs Docker and the
# pinned image pulled beforehand (the scaffold has a 120 s limit).
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
STRATEGY_FILE="$REPO/$1"
IMAGE="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["image"])' "$REPO/freqtrade-version.json")"
mkdir -p user_data/strategies user_data/data/okx
cp "$STRATEGY_FILE" user_data/strategies/
cp "$REPO"/tests/data/okx/*-5m.feather "$REPO"/tests/data/okx/*-1h.feather user_data/data/okx/
sed 's#"datadir": "tests/data/okx"#"datadir": "user_data/data/okx"#' "$REPO/tests/config.test.json" > user_data/config.json
cat > docker-compose.yml <<YML
services:
  freqtrade:
    image: $IMAGE
    volumes:
      - "./user_data:/freqtrade/user_data"
    command: trade --config /freqtrade/user_data/config.json
YML
