#!/usr/bin/env sh
# Live smoke test for a deployed gateway (acceptance tests A03, A05, A12).
# Uses synthetic prompts only. Never run it against production traffic limits
# you cannot afford to spend, and never put real user data in it.
#
# Required environment:
#   GATEWAY_URL    base URL, for example https://gateway.example.com
#   GATEWAY_KEY    a LiteLLM virtual key (not the master key)
#   GATEWAY_MODEL  a configured model alias (default: default)
set -eu

: "${GATEWAY_URL:?set GATEWAY_URL}"
: "${GATEWAY_KEY:?set GATEWAY_KEY}"
MODEL="${GATEWAY_MODEL:-default}"
BASE="${GATEWAY_URL%/}"
failures=0
body="$(mktemp)"
trap 'rm -f "$body"' EXIT

check() {
    # check <id> <description> <expected status pattern> <actual status>
    if printf '%s' "$4" | grep -Eq "^($3)$"; then
        printf 'PASS  %s  %s (HTTP %s)\n' "$1" "$2" "$4"
    else
        printf 'FAIL  %s  %s (HTTP %s, expected %s)\n' "$1" "$2" "$4" "$3"
        failures=$((failures + 1))
    fi
}

post_chat() {
    # post_chat <authorization header value> <json body>
    curl -sS -o "$body" -w '%{http_code}' --max-time 120 \
        -H "Authorization: $1" -H "Content-Type: application/json" \
        -d "$2" "$BASE/v1/chat/completions"
}

status="$(curl -sS -o "$body" -w '%{http_code}' --max-time 30 "$BASE/health/liveliness")"
check A01 "liveness endpoint responds" "200" "$status"

status="$(curl -sS -o "$body" -w '%{http_code}' --max-time 30 -H "Authorization: Bearer $GATEWAY_KEY" "$BASE/v1/models")"
check A03 "model catalogue lists models" "200" "$status"
if ! grep -q "\"$MODEL\"" "$body"; then
    printf 'FAIL  A03  model alias %s is not in the catalogue\n' "$MODEL"
    failures=$((failures + 1))
fi

benign="{\"model\":\"$MODEL\",\"messages\":[{\"role\":\"user\",\"content\":\"Reply with the single word: ready\"}],\"max_tokens\":16}"
status="$(post_chat "Bearer $GATEWAY_KEY" "$benign")"
check A03 "benign chat completion succeeds" "200" "$status"

status="$(curl -sS -o "$body" -w '%{http_code}' --max-time 30 -H "Content-Type: application/json" -d "$benign" "$BASE/v1/chat/completions")"
check A05 "request without a key is rejected" "401|403" "$status"

status="$(post_chat "Bearer sk-invalid-synthetic-key" "$benign")"
check A05 "request with an invalid key is rejected" "401|403" "$status"

streaming="{\"model\":\"$MODEL\",\"stream\":true,\"messages\":[{\"role\":\"user\",\"content\":\"Reply with the single word: ready\"}],\"max_tokens\":16}"
status="$(post_chat "Bearer $GATEWAY_KEY" "$streaming")"
check A12 "stream=true is rejected" "400" "$status"

if [ "$failures" -gt 0 ]; then
    printf '%s check(s) failed\n' "$failures"
    exit 1
fi
printf 'All smoke checks passed\n'
