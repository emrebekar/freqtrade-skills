#!/usr/bin/env bash
# Self-test for run_checks.sh output folders: a strategy run in both spot
# and futures must keep both sets of logs under tests/out/<Strategy>-<mode>/.
# Uses a stub `docker` on PATH, so no image is pulled and no freqtrade runs.
set -u
cd "$(dirname "$0")/.."
fail=0
STRATEGY="OutModeExample"
SPOT_OUT="tests/out/$STRATEGY-spot"
FUTURES_OUT="tests/out/$STRATEGY-futures"

STUB_DIR="$(mktemp -d)"
trap 'rm -rf "$STUB_DIR" "$SPOT_OUT" "$FUTURES_OUT" "tests/out/$STRATEGY"' EXIT
cat > "$STUB_DIR/docker" <<'STUB'
#!/usr/bin/env bash
# Stub for `docker run ... <image> <freqtrade args>`: succeed at every
# subcommand run_checks.sh calls, and echo the -c config into the
# backtest log so the test can tell the two runs' logs apart.
config=""; prev=""
for arg in "$@"; do
  [ "$prev" = "-c" ] && config="$arg"
  [ "$prev" = "--lookahead-analysis-exportfilename" ] && : > "$arg"
  prev="$arg"
done
for arg in "$@"; do
  case "$arg" in
    backtesting) echo "BACKTESTING REPORT (config: $config)" ;;
  esac
done
exit 0
STUB
chmod +x "$STUB_DIR/docker"
export PATH="$STUB_DIR:$PATH"

rm -rf "$SPOT_OUT" "$FUTURES_OUT" "tests/out/$STRATEGY"

out=$(bash tests/run_checks.sh "$STRATEGY" --config tests/config.test.json 2>&1); rc=$?
[ "$rc" -eq 0 ] || { echo "FAIL spot run: exit $rc"; echo "$out"; fail=1; }
[ -f "$SPOT_OUT/backtest.log" ] || { echo "FAIL spot run: no $SPOT_OUT/backtest.log"; fail=1; }

out=$(bash tests/run_checks.sh "$STRATEGY" --config tests/config.futures.json 2>&1); rc=$?
[ "$rc" -eq 0 ] || { echo "FAIL futures run: exit $rc"; echo "$out"; fail=1; }
[ -f "$FUTURES_OUT/backtest.log" ] || { echo "FAIL futures run: no $FUTURES_OUT/backtest.log"; fail=1; }

# The futures run must not have deleted or overwritten the spot logs.
if [ -f "$SPOT_OUT/backtest.log" ]; then
  grep -q "config.test.json" "$SPOT_OUT/backtest.log" \
    || { echo "FAIL spot log overwritten by futures run:"; cat "$SPOT_OUT/backtest.log"; fail=1; }
fi
if [ -f "$FUTURES_OUT/backtest.log" ]; then
  grep -q "config.futures.json" "$FUTURES_OUT/backtest.log" \
    || { echo "FAIL futures log does not name the futures config:"; cat "$FUTURES_OUT/backtest.log"; fail=1; }
fi
[ ! -e "tests/out/$STRATEGY" ] || { echo "FAIL unsuffixed tests/out/$STRATEGY was created"; fail=1; }

[ "$fail" -eq 0 ] && echo "OK: run_checks output-mode self-test passed"
exit $fail
