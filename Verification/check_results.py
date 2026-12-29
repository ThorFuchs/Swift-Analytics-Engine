"""Check the external Swift consumer against the unmodified corpus and v1 schemas."""
import json
from pathlib import Path
import subprocess

from jsonschema import Draft202012Validator

root = Path(__file__).resolve().parents[1]


def read(path):
    return json.loads((root / path).read_text(encoding="utf-8"))


def validator(name):
    schema = read(f"Schema/{name}-v1.schema.json")
    Draft202012Validator.check_schema(schema)
    return Draft202012Validator(schema)


requests = validator("calc")
results = validator("result")
cases = read("Reference/fixtures/examples.json") + read("Reference/fixtures/tests.json")
deferred = {1, 3, 4, 8, 9, 10, 11, 16, 17, 18, 19, 20, 23, 24, 25}
assert len(cases) == 33
run = subprocess.run(
    ["swift", "run", "--package-path", "Verification/Consumer", "Consumer", "--fixtures"],
    cwd=root, input="".join(json.dumps(case["request"]) + "\n" for case in cases),
    text=True, capture_output=True,
)
if run.returncode:
    raise SystemExit(run.stderr)
outputs = [json.loads(line) for line in run.stdout.splitlines()]
for index, (case, output) in enumerate(zip(cases, outputs, strict=True), 1):
    assert requests.is_valid(case["request"]) == case.get("schemaValid", True), index
    results.validate(output)
    if index in deferred:
        assert output.get("error") == "unsupportedOperation", (index, output)
    else:
        for key, expected in case["expect"].items():
            assert output[key] == expected, (index, output, case["expect"])

assert outputs[1]["inputs"] == ["rates@1/A/currentBP", "rates@1/A/previousBP"]
assert outputs[1]["operations"] == ["subtract", "divide", "multiply"]
assert (outputs[1]["nodes"], outputs[1]["cells"]) == (7, 3)
assert outputs[5] == dict(ok=True, value="0.3", unit="1", precision="exact",
                          nodes=3, cells=0, inputs=[], operations=["add"])
assert not results.is_valid({**outputs[5], "value": 3})
assert not results.is_valid({**outputs[6], "value": "0"})
print("PASS 18 CAL01 cases, 15 explicit CAL02 rejections, 33 request/result schema checks")
