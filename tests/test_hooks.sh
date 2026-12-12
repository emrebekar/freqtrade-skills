#!/usr/bin/env bash
# Self-test for hooks/guard.sh: feed sample PreToolUse inputs, check the exit code
# (2 = deny, 0 = allow) and the deny message.
set -uo pipefail
cd "$(dirname "$0")/.."
fail=0

case_() {
  local want="$1" name="$2" json="$3" err rc
  err="$(printf '%s' "$json" | bash hooks/guard.sh 2>&1 >/dev/null)"; rc=$?
  if [ "$rc" != "$want" ]; then echo "FAIL $name (rc $rc, want $want)"; fail=1; return; fi
  if [ "$want" = 2 ] && [[ "$err" != *"never starts a bot"* ]]; then echo "FAIL $name (message: $err)"; fail=1; return; fi
  echo "ok $name"
}
bash_() { printf '{"tool_name":"Bash","tool_input":{"command":"%s"}}' "$1"; }

# Deny: starting a bot (dry-run included) or turning dry-run off.
case_ 2 trade            "$(bash_ 'freqtrade trade --config config.json')"
case_ 2 trade-dry        "$(bash_ 'freqtrade trade --dry-run')"
case_ 2 trade-chained    "$(bash_ 'cd ft && freqtrade trade')"
case_ 2 trade-nohup      "$(bash_ 'nohup freqtrade trade > bot.log 2>&1 &')"
case_ 2 trade-end        "$(bash_ 'freqtrade trade')"
case_ 2 compose-up       "$(bash_ 'docker compose up -d')"
case_ 2 compose-up-old   "$(bash_ 'docker-compose up')"
case_ 2 compose-run      "$(bash_ 'docker compose run --rm freqtrade trade --config user_data/config.json')"
case_ 2 sed-dry-false    "$(bash_ "sed -i 's/\\\"dry_run\\\": true/\\\"dry_run\\\": false/' config.json")"
case_ 2 write-dry-false  '{"tool_name":"Write","tool_input":{"file_path":"user_data/config.json","content":"{\n  \"dry_run\": false\n}"}}'
case_ 2 edit-nospace     '{"tool_name":"Edit","tool_input":{"file_path":"config.json","old_string":"x","new_string":"\"dry_run\":false,"}}'
case_ 2 multiedit-tab    '{"tool_name":"MultiEdit","tool_input":{"file_path":"config.json","edits":[{"old_string":"x","new_string":"\"dry_run\" :\tfalse"}]}}'

# Allow: backtests, analysis, data tools, dry-run on, wallet settings, reads.
case_ 0 backtest-export  "$(bash_ 'freqtrade backtesting --strategy X --export trades')"
case_ 0 compose-backtest "$(bash_ 'docker compose run --rm freqtrade backtesting --strategy X')"
case_ 0 trades-to-ohlcv  "$(bash_ 'freqtrade trades-to-ohlcv --pairs BTC/USDT')"
case_ 0 lookahead        "$(bash_ 'freqtrade lookahead-analysis --strategy X')"
case_ 0 compose-down     "$(bash_ 'docker compose down')"
case_ 0 write-dry-true   '{"tool_name":"Write","tool_input":{"file_path":"config.json","content":"{\"dry_run\": true, \"dry_run_wallet\": 1000}"}}'
case_ 0 edit-wallet      '{"tool_name":"Edit","tool_input":{"file_path":"config.json","old_string":"x","new_string":"\"dry_run_wallet\": 500"}}'
case_ 0 edit-turn-on     '{"tool_name":"Edit","tool_input":{"file_path":"config.json","old_string":"\"dry_run\": false","new_string":"\"dry_run\": true"}}'
case_ 0 write-strategy   '{"tool_name":"Write","tool_input":{"file_path":"s.py","content":"# freqtrade will trade this pair\n"}}'
case_ 0 read             '{"tool_name":"Read","tool_input":{"file_path":"config.json"}}'

[ "$fail" = 0 ] && echo "test_hooks: PASS" || echo "test_hooks: FAIL"
exit $fail
