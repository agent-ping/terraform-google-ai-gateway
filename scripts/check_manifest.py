#!/usr/bin/env python3
"""Checks deployment-manifest.json against its schema and the Terraform source.

Fails when the manifest drifts from what the module actually declares:
inputs (names and required flags), outputs, Terraform and provider version
constraints, and the pinned image digest. Uses only the standard library plus
the terraform-docs binary.

Usage: python3 scripts/check_manifest.py
"""

from __future__ import annotations

import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FORBIDDEN = [
    (re.compile(r"sk-[A-Za-z0-9]{16,}"), "something shaped like an API key"),
    (re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----"), "a private key"),
    (re.compile(r"postgres(ql)?://[^<\s\"]+:[^<\s\"]+@"), "a database URL with credentials"),
    (re.compile(r"\bAIza[0-9A-Za-z_-]{30,}"), "something shaped like a Google API key"),
]


def validate(value, schema, root, path="$"):
    """Validates the subset of JSON Schema that the manifest schema uses."""
    errors = []
    if "$ref" in schema:
        target = root
        for part in schema["$ref"].lstrip("#/").split("/"):
            target = target[part]
        return validate(value, target, root, path)

    kinds = {"object": dict, "array": list, "string": str, "boolean": bool}
    expected = schema.get("type")
    if expected and not isinstance(value, kinds[expected]):
        return [f"{path}: expected {expected}"]

    if "enum" in schema and value not in schema["enum"]:
        errors.append(f"{path}: {value!r} is not one of {schema['enum']}")
    if "pattern" in schema and not re.search(schema["pattern"], value):
        errors.append(f"{path}: {value!r} does not match {schema['pattern']}")

    if isinstance(value, dict):
        properties = schema.get("properties", {})
        for key in schema.get("required", []):
            if key not in value:
                errors.append(f"{path}: missing required key {key!r}")
        extra = schema.get("additionalProperties", True)
        for key, item in value.items():
            if key in properties:
                errors += validate(item, properties[key], root, f"{path}.{key}")
            elif extra is False:
                errors.append(f"{path}: unexpected key {key!r}")
            elif isinstance(extra, dict):
                errors += validate(item, extra, root, f"{path}.{key}")
    if isinstance(value, list) and "items" in schema:
        for index, item in enumerate(value):
            errors += validate(item, schema["items"], root, f"{path}[{index}]")
    return errors


def terraform_docs():
    with tempfile.NamedTemporaryFile("w", suffix=".yml", delete=False) as config:
        config.write("formatter: json\n")
    result = subprocess.run(
        ["terraform-docs", "-c", config.name, str(ROOT)],
        check=True,
        capture_output=True,
        text=True,
    )
    Path(config.name).unlink()
    return json.loads(result.stdout)


def main() -> int:
    manifest_text = (ROOT / "deployment-manifest.json").read_text()
    manifest = json.loads(manifest_text)
    schema = json.loads((ROOT / "schemas" / "deployment-manifest.schema.json").read_text())
    errors = validate(manifest, schema, schema)

    for pattern, label in FORBIDDEN:
        if pattern.search(manifest_text):
            errors.append(f"manifest contains {label}")

    docs = terraform_docs()

    declared_inputs = {i["name"]: i["required"] for i in docs["inputs"]}
    manifest_inputs = {i["name"]: i["required"] for i in manifest["inputs"]}
    for name in sorted(declared_inputs.keys() - manifest_inputs.keys()):
        errors.append(f"input {name!r} is declared in Terraform but missing from the manifest")
    for name in sorted(manifest_inputs.keys() - declared_inputs.keys()):
        errors.append(f"input {name!r} is in the manifest but not declared in Terraform")
    for name in sorted(declared_inputs.keys() & manifest_inputs.keys()):
        if declared_inputs[name] != manifest_inputs[name]:
            errors.append(f"input {name!r}: required flag differs from Terraform ({declared_inputs[name]})")

    declared_outputs = {o["name"] for o in docs["outputs"]}
    manifest_outputs = set(manifest["outputs"])
    for name in sorted(declared_outputs - manifest_outputs):
        errors.append(f"output {name!r} is declared in Terraform but missing from the manifest")
    for name in sorted(manifest_outputs - declared_outputs):
        errors.append(f"output {name!r} is in the manifest but not declared in Terraform")

    requirements = {r["name"]: r["version"] for r in docs["requirements"]}
    if manifest["terraform"]["required_version"] != requirements.get("terraform"):
        errors.append(f"terraform.required_version differs from versions.tf ({requirements.get('terraform')})")
    manifest_providers = {p["name"]: p["version"] for p in manifest["providers"]}
    declared_providers = {k: v for k, v in requirements.items() if k != "terraform"}
    if manifest_providers != declared_providers:
        errors.append(f"providers differ from versions.tf ({declared_providers})")

    variables = (ROOT / "variables.tf").read_text()
    image = manifest["image"]
    pinned = f'{image["repository"]}@{image["digest"]}'
    if f'"{pinned}"' not in variables:
        errors.append("image repository/digest differs from the runtime.image default in variables.tf")

    for label, target in manifest["docs"].items():
        if not (ROOT / target).exists():
            errors.append(f"docs.{label}: {target} does not exist")
    for profile in manifest["profiles"]:
        if not (ROOT / profile["example"] / "main.tf").exists():
            errors.append(f"profile {profile['id']}: example {profile['example']} does not exist")
    for capability in manifest["capabilities"]:
        evidence = capability.get("evidence")
        if evidence and not (ROOT / evidence.split("#")[0]).exists():
            errors.append(f"capability {capability['id']}: evidence {evidence} does not exist")
        if capability["status"] == "verified" and not evidence:
            errors.append(f"capability {capability['id']}: verified status needs evidence")

    if manifest["gateway"]["implementation"] != "litellm":
        errors.append("gateway.implementation must be litellm (single gateway architecture)")

    if errors:
        print("deployment-manifest.json is out of date or invalid:", file=sys.stderr)
        for error in errors:
            print(f"  - {error}", file=sys.stderr)
        return 1
    print("deployment-manifest.json matches the schema and the Terraform source.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
