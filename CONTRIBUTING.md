# Contributing

Issues and pull requests are welcome. Report security problems privately; see `SECURITY.md`.

## Ground rules

- LiteLLM is the only application gateway. Changes that add another proxy, a gateway selector or a native-only deployment path will not be accepted.
- Never weaken a default to make something work. Unsupported requests are rejected with a clear validation error, not silently ignored.
- No capability is described as verified without a passing live test recorded in `tests/STATUS.md`.
- No secrets, real project IDs, private URLs, state or plan files in the repository, in examples or in issues.
- Use synthetic data in tests and bug reports.

## Before opening a pull request

```sh
terraform fmt -check -recursive
terraform init -backend=false && terraform validate
(cd examples/minimal && terraform init -backend=false && terraform validate)
(cd examples/production && terraform init -backend=false && terraform validate)
terraform test -test-directory=tests/terraform
tflint --init && tflint --recursive --config "$PWD/.tflint.hcl"
trivy config .
scripts/docs.sh --check
python3 scripts/check_manifest.py
python3 scripts/check_links.py
python3 scripts/sync_prompt.py --check
```

If you change an input, an output, a version constraint or the pinned image, update `deployment-manifest.json` and run `scripts/docs.sh`. If you change behaviour, update the relevant page under `docs/`, `docs/feature-matrix.md` and `CHANGELOG.md`.

Add or update a mocked test in `tests/terraform/` for every new validation rule and every security-relevant default.

## Live tests

Live tests create billable resources. Run them only in a sandbox project you are authorised to use, with a budget, and destroy what you create. Pull requests from forks never receive cloud credentials.

## Licence

By contributing you agree that your contribution is licensed under the Apache License 2.0.
