#!/usr/bin/env bash
exec bash "$(dirname "${BASH_SOURCE[0]}")/../_shared/scaffold-project.sh" tests/fixtures/strategies/LookaheadBad.py
