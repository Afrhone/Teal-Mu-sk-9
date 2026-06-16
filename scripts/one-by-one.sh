#!/usr/bin/env bash
set -Eeuo pipefail

echo "[1/5] Install deps"
make deps

echo "[2/5] Build"
make build

echo "[3/5] Test"
make test

echo "[4/5] Copy env template if needed"
test -f .env || cp .env.example .env

echo "[5/5] Edit .env, source it, then deploy with:"
echo "source .env && make deploy-sepolia"
