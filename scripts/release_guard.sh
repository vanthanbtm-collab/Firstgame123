#!/usr/bin/env bash
set -euo pipefail

# Pre-release safety check (inspired by VN Vibe Coding community best practices):
# Prevents accidentally shipping Google Test Ad IDs to App Store / Google Play.

TEST_PREFIX="ca-app-pub-3940256099942544"

for var in ADMOB_ANDROID_RV ADMOB_ANDROID_INT ADMOB_IOS_RV ADMOB_IOS_INT; do
  val="${!var:-}"
  if [ -z "$val" ]; then
    echo "[BLOCKED] Missing required env var: $var"
    exit 1
  fi
  if [[ "$val" == *"$TEST_PREFIX"* ]]; then
    echo "[BLOCKED] $var still contains Google Test Ad ID!"
    exit 1
  fi
done

echo "==> Running 100% solver & service tests before release build..."
flutter test

echo "==> All release guards passed! Safe to build with --dart-define=PROD_ADS=true."
