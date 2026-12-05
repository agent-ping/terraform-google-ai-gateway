#!/usr/bin/env sh
# Regenerates docs/reference.md from the Terraform source.
# Usage: scripts/docs.sh          rewrite the file
#        scripts/docs.sh --check  fail if the file is out of date
set -eu
cd "$(dirname "$0")/.."
if [ "${1:-}" = "--check" ]; then
    exec terraform-docs --output-check .
fi
exec terraform-docs .
