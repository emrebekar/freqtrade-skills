#!/usr/bin/env bash
# Pre-tool guard for the freqtrade-skills plugin (Claude Code, Codex, Copilot, Cursor, Gemini CLI, OpenCode, Antigravity).
# Reads the hook JSON on stdin and denies starting a Freqtrade bot or turning dry-run off.
# Exit 2 denies, exit 0 allows. Antigravity is the exception (payload has "toolCall"): always
# exit 0 with a JSON decision on stdout, because it ignores a hook that exits non-zero.
# Greps the raw JSON on purpose: no jq, Python or Node needed, so quotes arrive escaped (\") and newlines/tabs as \n / \t.
# Antigravity may send & < > as JSON unicode escapes.
input="$(sed -e 's/\\u0026/\&/g' -e 's/\\u003c/</g' -e 's/\\u003e/>/g')"
agy=""
printf '%s' "$input" | grep -Eq '"toolCall"[[:space:]]*:' && agy=1

deny() {
  msg="freqtrade-skills: this plugin never starts a bot or sets dry_run to false. Run that yourself if you decide to."
  if [ -n "$agy" ]; then printf '{"decision":"deny","reason":"%s"}' "$msg"; exit 0; fi
  echo "$msg" >&2
  exit 2
}

# Only these string values count; cwd, transcript_path, description and the text
# an edit replaces (old_string, Target) are ignored.
field() { printf '%s' "$input" | grep -oE "\"$1\"[[:space:]]*:[[:space:]]*\"([^\"\\\\]|\\\\.)*\""; }
# A patch (Codex sends it as "command", OpenCode as "patchText") is file text: only its added lines count.
patch="$(printf '%s' "$input" | grep -oE '"[A-Za-z_]+"[[:space:]]*:[[:space:]]*"\*\*\* Begin Patch([^"\\]|\\.)*"')"
added=""
[ -n "$patch" ] && added="$(printf '%s' "$patch" | grep -oE '\\n\+([^\\]|\\[^n])*')"
cmd="$(field '(command|CommandLine)' | grep -vF '"*** Begin Patch')"
written="$cmd$added"
# content/new_string: Claude Code, Gemini. file_text/new_str: Copilot. newString: OpenCode. Content/Replacement: Antigravity.
written="$written$(field '(contents?|new_string|file_text|new_str|newString|Content|Replacement)')"

# Separator inside a JSON string: whitespace, escaped \n / \r / \t, or a line-continuation backslash (backtick in PowerShell).
sep='([[:space:]]|\\[nrt\\]|`)+'
# Token end: separator, closing quote, or a shell control character.
end='([[:space:]]|\\[nrt]|"|[|;&])'

if [ -n "$cmd" ]; then
  # Same command segment (no | ; &) between the program and the subcommand.
  printf '%s' "$cmd" | grep -Eq "freqtrade[^|;&]*${sep}trade${end}" && deny
  # PowerShell: Start-Process passes the subcommand as a quoted argument.
  printf '%s' "$cmd" | grep -Eiq "start-process[^|;&]*freqtrade[^|;&]*[\"']trade([\\\\\"']|[[:space:]])" && deny
  printf '%s' "$cmd" | grep -Eq "docker[- ]compose[^|;&]*${sep}(up|start|restart)${end}" && deny
  # `docker compose run [flags] <service>` with no subcommand runs the service's default
  # command, which is `trade` in Freqtrade's docker-compose.yml.
  # shortcut: flags that take a separate value (-e X=1) hide this case; parse argv if that matters.
  printf '%s' "$cmd" | grep -Eq "docker[- ]compose${sep}run(${sep}-[^[:space:]\\\\\"]+)*${sep}[A-Za-z0-9_.-]+([[:space:]]|\\\\[nt])*(\"\$|[|;&])" && deny
fi

# dry_run set to false in JSON, Python, jq, PowerShell ($false) or an env var (FREQTRADE__DRY_RUN=false);
# `== False` comparisons and dry_run_wallet do not match.
ws='([[:space:]]|\\t)*'
qt="(\\\\?[\"'])?"
printf '%s' "$written" | grep -Eiq "dry_run${qt}\\]?${ws}[:=]${ws}${qt}[$]?false" && deny

[ -n "$agy" ] && printf '{}'
exit 0
