#!/usr/bin/env bash
# PreToolUse guard for the freqtrade-skills plugin (Claude Code only).
# Reads the hook JSON on stdin. Exit 2 (deny) when Claude would start a Freqtrade bot
# or set "dry_run": false; exit 0 otherwise. Greps the raw JSON on purpose: no jq,
# Python or Node needed, so quotes arrive escaped (\") and newlines/tabs as \n / \t.
input="$(cat)"

deny() {
  echo "freqtrade-skills: this plugin never starts a bot or sets dry_run to false. Run that yourself if you decide to." >&2
  exit 2
}

# Token end inside a JSON string: whitespace, an escaped \n / \t / \", a quote or end of input.
end='([[:space:]]|\\[nt"]|"|$)'

if printf '%s' "$input" | grep -Eq '"tool_name"[[:space:]]*:[[:space:]]*"Bash"'; then
  # Same command segment (no | ; &) between the program and the subcommand.
  printf '%s' "$input" | grep -Eq "freqtrade[^|;&]*[[:space:]]trade$end" && deny
  printf '%s' "$input" | grep -Eq "docker[- ]compose[^|;&]*[[:space:]]up$end" && deny
fi

# Edit's old_string is what gets replaced, so "dry_run": false there is fine (turning dry-run on).
new="$(printf '%s' "$input" | sed -E 's/"old_string"[[:space:]]*:[[:space:]]*"([^"\\]|\\.)*"//g')"
printf '%s' "$new" | grep -Eq '\\?"dry_run\\?"([[:space:]]|\\t)*:([[:space:]]|\\t)*false' && deny

exit 0
