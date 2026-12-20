#!/usr/bin/env bash
set -euo pipefail
bash "$(dirname "${BASH_SOURCE[0]}")/../_shared/scaffold-project.sh" tests/strategies/SampleSmoke.py
rm -f user_data/data/okx/*.feather
