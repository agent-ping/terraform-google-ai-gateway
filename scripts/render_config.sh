#!/usr/bin/env sh
# Prints the LiteLLM config.yaml the module would deploy for the default
# inputs, without contacting Google Cloud. Used by CI to check the config
# against the pinned image, and handy for review.
#
# Usage: scripts/render_config.sh [output-file]
# Requires: terraform init -backend=false to have been run in the repo root.
set -eu
cd "$(dirname "$0")/.."

rendered="$(printf 'local.litellm_config_yaml\n' | terraform console \
    -var 'project_id=example-project' \
    -var 'region=europe-west2' \
    -var 'models={default={provider="vertex_ai",model_id="example-model"}}' |
    sed -e '1{/^<<EOT$/d}' -e '${/^EOT$/d}')"

if [ -n "${1:-}" ]; then
    printf '%s\n' "$rendered" > "$1"
else
    printf '%s\n' "$rendered"
fi
