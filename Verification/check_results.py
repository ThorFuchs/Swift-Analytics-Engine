"""Check the external Swift consumer against the unmodified corpus and v1 schemas."""
import json
from pathlib import Path
import subprocess

from jsonschema import Draft202012Validator

if not __debug__:
    raise SystemExit("Run without -O so all qualification checks execute")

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
assert len(cases) == 33

# The schema sees decoded objects. Send the original lines separately to Swift
# so duplicate keys, numeric token spelling and escapes survive the test.
# Each tuple gives the wire text, the pinned validator's verdict and the Swift error.
controls = [
    (r'{"version":1,"expr":{"decimal":"1","decim\u0061l":"2"}}', True, "duplicateKey"),
    (r'{"version":1.0,"expr":{"decimal":"1"}}', True, "invalidRequest"),
    (r'{"version":1,"expr":{"decimal":"1\n"}}', True, "invalidDecimal"),
    (r'{"version":1,"expr":{"decimal":"\uff11"}}', False, "invalidRequest"),
    (r'{"version":1,"expr":{"op":"sum","args":[{"decimal":"1"}]}}', True, "expectedVector"),
]
lines = [json.dumps(case["request"]) for case in cases] + [wire for wire, _, _ in controls]
run = subprocess.run(
    ["swift", "run", "--package-path", "Verification/Consumer", "Consumer", "--fixtures"],
    cwd=root, input="\n".join(lines) + "\n",
    text=True, capture_output=True,
)
if run.returncode:
    raise SystemExit(run.stderr)
outputs = [json.loads(line) for line in run.stdout.splitlines()]
assert len(outputs) == len(lines)
for output in outputs:
    results.validate(output)
for index, (case, output) in enumerate(zip(cases, outputs[:len(cases)], strict=True), 1):
    assert requests.is_valid(case["request"]) == case.get("schemaValid", True), index
    for key, expected in case["expect"].items():
        assert output[key] == expected, (index, output, case["expect"])

for (wire, schema_valid, error), output in zip(controls, outputs[len(cases):], strict=True):
    assert requests.is_valid(json.loads(wire)) == schema_valid, wire
    assert output.get("error") == error, (wire, output)

assert outputs[0]["inputs"] == ["rates@1/A/currentBP", "rates@1/A/previousBP"]
assert outputs[2]["inputs"] == [
    "orders@3/A/price", "orders@3/B/price", "orders@3/A/weight", "orders@3/B/weight"
]
assert outputs[1]["inputs"] == ["rates@1/A/currentBP", "rates@1/A/previousBP"]
assert outputs[1]["operations"] == ["subtract", "divide", "multiply"]
assert (outputs[1]["nodes"], outputs[1]["cells"]) == (7, 3)
assert outputs[5] == dict(ok=True, value="0.3", unit="1", precision="exact",
                          nodes=3, cells=0, inputs=[], operations=["add"])
assert not results.is_valid({**outputs[5], "value": 3})
assert not results.is_valid({**outputs[6], "value": "0"})
assert not results.is_valid({**outputs[0], "inputs": outputs[0]["inputs"] * 2})
limit = "-1" + "0" * 31 + "." + "0" * 95 + "1"
assert results.is_valid({**outputs[5], "value": limit})
assert not results.is_valid({**outputs[5], "value": limit + "0"})
print("PASS 33 Swift cases, 2 lineage checks, 38 request/result schema checks including 5 wire controls")

# The garden report is client metadata around unchanged v1 result envelopes.
def garden(config):
    output = subprocess.check_output(
        ["swift", "run", "--package-path", "Verification/Consumer", "-c", config,
         "Consumer", "--pairs"], cwd=root, text=True,
    )
    return json.loads(output)


report = garden("debug")
assert report == garden("release")
entries = report["entries"]
assert len(entries) == 8
for entry in entries:
    result = entry["result"]
    results.validate(result)
    crop, method = entry["id"].split(".")
    assert method == entry["method"] and method in ("deltaPP", "relativePercent")
    relative = method == "relativePercent"
    current, baseline = f"trial@2/{crop}/treatedBP", f"trial@1/{crop}/controlBP"
    reads = entry["plannedReads"]
    assert [r["coordinate"] for r in reads] == [current, baseline] + ([baseline] if relative else [])
    assert all(r["unit"] == "bp" and isinstance(r["decimal"], str) for r in reads)
    if relative:
        assert reads[1] == reads[2]
    if crop == "basil":
        assert [r["decimal"] for r in reads[:2]] == ["7000", "4500"]
    assert entry["plannedOperationCount"] == len(entry["plannedOperations"]) == (3 if relative else 1)
    assert entry["displayUnit"] == ("%" if relative else "pp")
    assert entry["scaleFactor"] == ("100" if relative else "0.01")
    assert entry["rounding"] == ("halfEven" if relative else "none")
    assert entry.get("scale") == (2 if relative else None)
    if result["ok"]:
        assert result["inputs"] == [current, baseline]
        assert result["operations"] == entry["plannedOperations"]
    else:
        assert entry["id"] == "dill.relativePercent" and result["error"] == "divisionByZero"
assert report["affectedByCell"]["trial@1/mint/controlBP"] == ["mint.deltaPP", "mint.relativePercent"]
assert report["affectedByRow"]["trial@2/dill"] == ["dill.deltaPP"]
print("PASS 8 paired result envelopes and client metadata, identical in debug and release")
