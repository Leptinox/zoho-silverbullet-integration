#!/usr/bin/env python3
"""Verify Lua syntax (luac -p), Bash syntax (bash -n), and JSON schema compliance."""
import json
import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent


def check_bash():
    script = ROOT / "scripts" / "zoho-self-client-bootstrap.sh"
    subprocess.run(["bash", "-n", str(script)], check=True)
    print(f"PASS: bash -n {script.name}")


def check_lua_syntax():
    lib_dir = ROOT / "space" / "Library" / "ZohoProjects"
    for md in sorted(lib_dir.glob("*.md")):
        blocks = re.findall(r"```space-lua\n(.*?)\n```", md.read_text(), re.S)
        assert blocks, f"No space-lua block in {md.name}"
        code = "\n".join(blocks)
        res = subprocess.run(["luac", "-p", "-"], input=code.encode(), capture_output=True)
        if res.returncode != 0:
            raise AssertionError(f"luac syntax error in {md.name}:\n{res.stderr.decode()}")
        # SilverBullet Space Lua reserves `query` as a syntax keyword
        if re.search(r"\b(?:local\s+query|function\s+[^(]*\([^)]*\bquery\b)", code):
            raise AssertionError(f"Space Lua reserved keyword 'query' used as identifier in {md.name}")
        print(f"PASS: luac -p {md.name}")


def validate_against_schema(data, schema, path="$"):
    expected_type = schema.get("type")
    if expected_type == "object":
        assert isinstance(data, dict), f"{path}: expected object, got {type(data).__name__}"
        for req in schema.get("required", []):
            assert req in data, f"{path}: missing required key '{req}'"
        props = schema.get("properties", {})
        if schema.get("additionalProperties") is False:
            extra = set(data) - set(props)
            assert not extra, f"{path}: unexpected properties {extra}"
        for k, v in data.items():
            if k in props:
                validate_against_schema(v, props[k], f"{path}.{k}")
    elif expected_type == "array":
        assert isinstance(data, list), f"{path}: expected array, got {type(data).__name__}"
        if "items" in schema:
            for idx, item in enumerate(data):
                validate_against_schema(item, schema["items"], f"{path}[{idx}]")
    elif expected_type == "string":
        assert isinstance(data, str), f"{path}: expected string"
        if "enum" in schema:
            assert data in schema["enum"], f"{path}: '{data}' not in {schema['enum']}"
    elif expected_type == "integer":
        assert isinstance(data, int) and not isinstance(data, bool), f"{path}: expected integer"
        if "minimum" in schema:
            assert data >= schema["minimum"], f"{path}: {data} < {schema['minimum']}"
        if "maximum" in schema:
            assert data <= schema["maximum"], f"{path}: {data} > {schema['maximum']}"


def check_json_schemas():
    schema = json.loads((ROOT / "copilot" / "trigger-payload.schema.json").read_text())
    sample = json.loads((ROOT / "copilot" / "sample-payload.json").read_text())
    validate_against_schema(sample, schema)
    print("PASS: copilot/sample-payload.json matches trigger-payload.schema.json")

    live_path = pathlib.Path("/tmp/zoho_test_payload.json")
    if live_path.exists():
        live = json.loads(live_path.read_text())
        validate_against_schema(live, schema)
        live_path.unlink(missing_ok=True)
        print("PASS: Lua-generated Copilot payload matches trigger-payload.schema.json")


if __name__ == "__main__":
    check_bash()
    check_lua_syntax()
    subprocess.run(["lua", str(ROOT / "tests" / "run_tests.lua"), str(ROOT)], check=True)
    check_json_schemas()
    print("\nALL VERIFICATION CHECKS PASSED.")
