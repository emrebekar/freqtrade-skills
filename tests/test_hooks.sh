#!/usr/bin/env bash
# Self-test for hooks/guard.sh: feed sample PreToolUse inputs, check the exit code
# (2 = deny, 0 = allow) and the deny message. Every case runs a second time as the payload
# Antigravity sends, where the answer is exit 0 plus a JSON decision on stdout.
set -uo pipefail
cd "$(dirname "$0")/.."
fail=0
failed="$(mktemp)"
trap 'rm -f "$failed"' EXIT

# Cases are independent: run up to 8 at a time.
case_() {
  while [ "$(jobs -rp | wc -l)" -ge 8 ]; do wait -n; done
  check_ "$@" &
}
check_() {
  local want="$1" name="$2" json="$3" err rc
  err="$(printf '%s' "$json" | bash hooks/guard.sh 2>&1 >/dev/null)"; rc=$?
  if [ "$rc" != "$want" ]; then echo "FAIL $name (rc $rc, want $want)"; echo x >> "$failed"; return; fi
  if [ "$want" = 2 ] && [[ "$err" != *"never starts a bot"* ]]; then echo "FAIL $name (message: $err)"; echo x >> "$failed"; return; fi
  [ -n "${4:-}" ] || agy_ "$want" "$name" "$json" || return
  echo "ok $name"
}
# Same call in Antigravity's format; its JSON encoder may write & < > as \u0026 \u003c \u003e.
agy_() {
  local want="$1" name="$2" json out rc
  json="$(printf '%s' "$3" | sed -E -e 's/"tool_name":"(Bash|PowerShell)","tool_input":\{/"toolCall":{"name":"run_command","args":{/' \
    -e 's/"tool_name":"[A-Za-z]+","tool_input":\{/"toolCall":{"name":"edit_file","args":{/' \
    -e 's/"command":/"CommandLine":/; s/"content":/"Content":/; s/"old_string":/"Target":/; s/"new_string":/"Replacement":/' \
    -e 's/&/\\u0026/g; s/</\\u003c/g; s/>/\\u003e/g')}"
  out="$(printf '%s' "$json" | bash hooks/guard.sh 2>/dev/null)"; rc=$?
  if [ "$rc" != 0 ]; then echo "FAIL $name as Antigravity (rc $rc, want 0)"; echo x >> "$failed"; return 1; fi
  case "$want:$out" in
    2:'{"decision":"deny","reason":"'*"never starts a bot"*'"}' | 0:'{}') ;;
    *) echo "FAIL $name as Antigravity (output: $out)"; echo x >> "$failed"; return 1 ;;
  esac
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
case_ 0 chained-grep     "$(bash_ 'freqtrade list-data && grep trade out.txt')"
case_ 0 compose-down     "$(bash_ 'docker compose down')"
case_ 0 write-dry-true   '{"tool_name":"Write","tool_input":{"file_path":"config.json","content":"{\"dry_run\": true, \"dry_run_wallet\": 1000}"}}'
case_ 0 edit-wallet      '{"tool_name":"Edit","tool_input":{"file_path":"config.json","old_string":"x","new_string":"\"dry_run_wallet\": 500"}}'
case_ 0 edit-turn-on     '{"tool_name":"Edit","tool_input":{"file_path":"config.json","old_string":"\"dry_run\": false","new_string":"\"dry_run\": true"}}'
case_ 0 write-strategy   '{"tool_name":"Write","tool_input":{"file_path":"s.py","content":"# freqtrade will trade this pair\n"}}'
case_ 0 read             '{"tool_name":"Read","tool_input":{"file_path":"config.json"}}'

# Real payloads carry cwd, transcript_path and description: only the command counts.
real_() { printf '{"session_id":"s","transcript_path":"C:\\\\x\\\\freqtrade-bot\\\\t.jsonl","cwd":"C:\\\\x\\\\freqtrade-bot","hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"%s","description":"%s"}}' "$1" "$2"; }
case_ 0 cwd-freqtrade    "$(real_ 'grep -c trade results.txt' 'Count trades')"
case_ 0 desc-trade       "$(real_ 'freqtrade backtesting --strategy X' 'Backtest and show per trade stats')"
case_ 0 desc-up          "$(real_ 'docker compose run --rm freqtrade download-data' 'Download data to set up backtest')"
case_ 2 real-trade       "$(real_ 'docker compose run --rm freqtrade trade' 'Start')"

# Other ways to start the bot or turn dry-run off.
case_ 2 compose-run-default "$(bash_ 'docker compose run -d freqtrade')"
case_ 2 compose-start    "$(bash_ 'docker compose start')"
case_ 2 compose-restart  "$(bash_ 'docker compose restart freqtrade')"
case_ 2 trade-continued  "$(bash_ 'freqtrade \\\ntrade --config c.json')"
case_ 2 jq-dry-false     "$(bash_ "jq '.dry_run = false' c.json > t && mv t c.json")"
case_ 2 env-dry-false    "$(bash_ 'FREQTRADE__DRY_RUN=false freqtrade backtesting')"
case_ 2 py-dry-false     '{"tool_name":"Write","tool_input":{"file_path":"x.py","content":"cfg[\"dry_run\"] = False\n"}}'
case_ 0 py-dry-compare   '{"tool_name":"Write","tool_input":{"file_path":"s.py","content":"if self.config[\"dry_run\"] == False:\n"}}'

# PowerShell tool (Claude Code on Windows): same rules, PowerShell syntax.
ps_() { printf '{"tool_name":"PowerShell","tool_input":{"command":"%s"}}' "$1"; }
case_ 2 ps-trade         "$(ps_ 'freqtrade trade --config config.json')"
case_ 2 ps-exe-path      "$(ps_ '& \"C:\\\\ft\\\\.venv\\\\Scripts\\\\freqtrade.exe\" trade')"
case_ 2 ps-continued     "$(ps_ 'freqtrade `\r\n  trade --config c.json')"
case_ 2 ps-start-process "$(ps_ 'Start-Process freqtrade -ArgumentList \"trade\",\"--config\",\"c.json\"')"
case_ 2 ps-start-single  "$(ps_ "Start-Process -FilePath freqtrade.exe -ArgumentList 'trade --config c.json'")"
case_ 2 ps-compose-up    "$(ps_ 'docker compose up -d')"
case_ 2 ps-compose-run   "$(ps_ 'docker compose run --rm freqtrade trade')"
case_ 2 ps-env-string    "$(ps_ '$env:FREQTRADE__DRY_RUN = \"false\"; freqtrade show-config')"
case_ 2 ps-env-bool      "$(ps_ '$env:FREQTRADE__DRY_RUN=$false')"
case_ 2 ps-json-prop     "$(ps_ '$c.dry_run = $false; $c | ConvertTo-Json | Set-Content c.json')"
case_ 0 ps-backtest      "$(ps_ 'freqtrade backtesting --strategy X --export trades')"
case_ 0 ps-start-backtest "$(ps_ 'Start-Process freqtrade -ArgumentList \"backtesting\",\"--export\",\"trades\"')"
case_ 0 ps-dry-true      "$(ps_ '$c.dry_run = $true')"
case_ 0 ps-dry-compare   "$(ps_ 'if ($c.dry_run -eq $false) { 1 }')"

# Payloads of the other harnesses: "native" skips the Antigravity rerun.
case_ 2 copilot-create   '{"tool_name":"Write","tool_input":{"path":"c.json","file_text":"{\"dry_run\": false}"}}' native
case_ 2 copilot-edit     '{"tool_name":"Edit","tool_input":{"path":"c.json","old_str":"x","new_str":"\"dry_run\": false"}}' native
case_ 0 copilot-turn-on  '{"tool_name":"Edit","tool_input":{"path":"c.json","old_str":"\"dry_run\": false","new_str":"\"dry_run\": true"}}' native
case_ 2 opencode-edit    '{"tool_name":"edit","tool_input":{"filePath":"c.json","oldString":"x","newString":"\"dry_run\": false"}}' native
case_ 2 gemini-shell     '{"hook_event_name":"BeforeTool","tool_name":"run_shell_command","tool_input":{"command":"freqtrade trade"}}' native
patch_() { printf '{"tool_name":"apply_patch","tool_input":{"%s":"*** Begin Patch\\n*** Update File: c.json\\n@@\\n%s\\n*** End Patch"}}' "$1" "$2"; }
case_ 2 patch-dry-false  "$(patch_ command '-  \"dry_run\": true,\n+  \"dry_run\": false,')" native
case_ 2 patch-opencode   "$(patch_ patchText '+\t\"dry_run\": false')" native
case_ 0 patch-turn-on    "$(patch_ command '-  \"dry_run\": false,\n+  \"dry_run\": true,')" native
case_ 0 patch-docs       "$(patch_ command '+Start it yourself: freqtrade trade')" native

wait
[ -s "$failed" ] && fail=1

# One release version in every manifest.
manifests=(.claude-plugin/plugin.json .cursor-plugin/plugin.json .antigravity-plugin/plugin.json .github/plugin/plugin.json gemini-extension.json package.json)
versions="$(sed -nE 's/^  "version": "([^"]+)".*/\1/p' "${manifests[@]}")"
if [ "$(echo "$versions" | wc -l)" = "${#manifests[@]}" ] && [ "$(echo "$versions" | sort -u | wc -l)" = 1 ]; then echo "ok manifest-versions"; else echo "FAIL manifest-versions: $versions"; fail=1; fi
# commands/*.md has two copies: commands/*.toml (Gemini CLI) and antigravity/*/SKILL.md.
for md in commands/*.md; do
  name="$(basename "$md" .md)"; desc="$(sed -n 's/^description: //p' "$md")"; prompt="$(tail -n 1 "$md")"; prompt="${prompt%\$ARGUMENTS}"
  if grep -qxF "description = $desc" "commands/$name.toml" && grep -qxF "prompt = \"$prompt{{args}}\"" "commands/$name.toml" \
    && grep -qxF "description: $desc" "antigravity/$name/SKILL.md" && grep -qF "$prompt" "antigravity/$name/SKILL.md"; then
    echo "ok copies $name"; else echo "FAIL copies $name"; fail=1; fi
done

# The guard only runs for tools the matcher names.
if grep -Eq '"matcher": "([A-Za-z]+\|)*PowerShell(\||")' hooks/hooks.json; then echo "ok matcher-powershell"; else echo "FAIL matcher-powershell"; fail=1; fi

[ "$fail" = 0 ] && echo "test_hooks: PASS" || echo "test_hooks: FAIL"
exit $fail
