#!/bin/bash
# Weekly/monthly refresh: scrape release notes -> classify -> render per-product PNGs.
#
# Usage:
#   ./refresh.sh                   # last 12 months ending current month
#   ./refresh.sh 2025-01 2026-05   # explicit range
#
# Reads ANTHROPIC_API_KEY from env (or your shell rc). If unset, falls back to
# keyword classifier and tells you. Set via:
#   export ANTHROPIC_API_KEY=sk-ant-...
#
# Requires: python3, curl (built-in on macOS), rsvg-convert (brew install librsvg)

set -euo pipefail
cd "$(dirname "$0")"

# ── Date range ─────────────────────────────────────────────────
if [ $# -eq 2 ]; then
  START="$1"
  END="$2"
else
  # Default: last 12 months ending this month.
  END=$(date "+%Y-%m")
  START=$(python3 -c "
from datetime import date
d = date.today().replace(day=1)
for _ in range(12):
    d = (d - __import__('datetime').timedelta(days=1)).replace(day=1)
print(d.strftime('%Y-%m'))
")
fi

echo "== Databricks release-notes refresh =="
echo "  range:        $START .. $END"
echo "  refresh date: $(date '+%Y-%m-%d')"
echo "  api key:      $([ -n "${ANTHROPIC_API_KEY:-}" ] && echo set || echo NOT SET — will use keyword fallback)"
echo

RAW_JSON="features-12mo.json"
CLASSIFIED_JSON="features-classified.json"

# ── Snapshot prior run for diff ────────────────────────────────
PRIOR_COUNT=0
if [ -f "$CLASSIFIED_JSON" ]; then
  PRIOR_COUNT=$(python3 -c "import json; print(len(json.load(open('$CLASSIFIED_JSON'))))")
fi

# ── 1. Scrape ──────────────────────────────────────────────────
echo "[1/3] Scrape"
python3 feature-scraper.py "$START" "$END" -o "$RAW_JSON"
NEW_COUNT=$(python3 -c "import json; print(len(json.load(open('$RAW_JSON'))))")
echo

# ── 2. Classify ────────────────────────────────────────────────
echo "[2/3] Classify"
python3 feature-classifier.py "$RAW_JSON" -o "$CLASSIFIED_JSON"
echo

# ── 3. Render per-product timelines ────────────────────────────
echo "[3/3] Render"
python3 feature-timeline.py "$CLASSIFIED_JSON" --render-png

# ── Diff summary ───────────────────────────────────────────────
echo
echo "== Done =="
echo "  events: $PRIOR_COUNT -> $NEW_COUNT  (delta: $((NEW_COUNT - PRIOR_COUNT)))"
echo "  outputs: by-product/*.png  ·  $CLASSIFIED_JSON"
if [ -z "${ANTHROPIC_API_KEY:-}" ]; then
  echo
  echo "  NOTE: ANTHROPIC_API_KEY was unset. For the better LLM classification, run:"
  echo "    export ANTHROPIC_API_KEY=sk-ant-..."
  echo "    ./refresh.sh"
fi
