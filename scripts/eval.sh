#!/bin/bash
# Runs the AI evaluation (Eval/main.swift) against the real API and writes Eval/results-<date>.md.
# Uses the key MacLock saved in the Keychain unless ANTHROPIC_API_KEY is set.
# Options: EVAL_MODEL (default claude-haiku-5-5), EVAL_SUITES=review,intent,planner,checker
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/cli/eval
xcrun swiftc -target arm64-apple-macosx26.0 -swift-version 5 -O -module-name MacLockEval \
  $(find Shared -name '*.swift') Eval/main.swift -o build/cli/eval/MacLockEval 2>&1 | grep -E "error" || true
[ -x build/cli/eval/MacLockEval ] || exit 1
export ANTHROPIC_API_KEY="${ANTHROPIC_API_KEY:-$(security find-generic-password -s com.maclock.ai -a api-key -w)}"
export EVAL_OUT="${EVAL_OUT:-Eval/results-$(date +%Y-%m-%d).md}"
build/cli/eval/MacLockEval
