"""Exercise the public adapter boundary with the offline v1 validator environment."""
from copy import deepcopy
import json
from pathlib import Path
import subprocess

from jsonschema import Draft202012Validator

if not __debug__:
    raise SystemExit("Run without -O so assertions execute")

root = Path(__file__).resolve().parents[2]
schema = json.loads((root / "Schema/tool-v1.schema.json").read_text())
Draft202012Validator.check_schema(schema)
validator = Draft202012Validator(schema)
lines = (root / "Verification/Tool/requests.jsonl").read_text().splitlines()
requests = [json.loads(line) for line in lines]
assert len(requests) == 13
assert {r["tool"] for r in requests} == set(schema["properties"]["tool"]["enum"])
for request in requests:
    validator.validate(request)


def changed(index, **fields):
    request = deepcopy(requests[index])
    request["arguments"].update(fields)
    return json.dumps(request)


# Keep original text for spelling checks. The validator sees decoded objects.
controls = [
    (lines[0].replace('"version":1', r'"version":1,"versi\u006fn":1'), True, "decode", "duplicateKey"),
    (lines[0].replace('"version":1', '"version":1.0'), True, "decode", "invalidRequest"),
    (changed(0, policy={"allow": True}), False, "decode", "invalidRequest"),
    (changed(0, data={"bp": "1"}), False, "decode", "invalidRequest"),
    (changed(3, lower=0), False, "decode", "invalidRequest"),
    (changed(3, lower="1e2"), False, "preflight", "invalidDecimal"),
    (changed(7, degree=13), False, "preflight", "invalidPlan"),
    (lines[0].replace("rates@1", "rates@0"), True, "authorization", "inputDenied"),
    (changed(11, cases=[{"id": "test", "changes": {"fixed": "0"}}]), True, "authorization", "overrideDenied"),
    (changed(1, currency="USD"), True, "evaluation", "unitMismatch"),
]
for wire, valid, _, _ in controls:
    assert validator.is_valid(json.loads(wire)) == valid, wire
payload = "\n".join(lines + [c[0] for c in controls]) + "\n"


def invoke(config, *options):
    command = ["swift", "run", "--package-path", "Verification/Tool", "-c", config, "ToolExample", *options]
    output = subprocess.check_output(command, cwd=root, input=payload, text=True)
    records = [json.loads(line) for line in output.splitlines()]
    assert len(records) == len(lines) + len(controls)
    return records


plans = invoke("debug", "--plan")
reports = invoke("debug")
assert plans == invoke("release", "--plan")
assert reports == invoke("release")
for i, request in enumerate(requests):
    prepared, report = plans[i], reports[i]
    assert prepared["tool"] == request["tool"] == report["tool"]
    assert prepared["version"] == report["version"] == 1
    assert "analysis" not in prepared and "results" not in prepared
    assert report["ok"] is True
    analysis = report["analysis"]
    plan = analysis["plan"]
    assert plan == prepared["plan"]
    assert analysis["cells"] <= plan["maxCells"] <= 128
    assert analysis["operations"] <= plan["maxOperations"] <= 50_000
    for result in analysis["results"] + report["estimates"]:
        inputs = result["inputs"]
        assert len(set(inputs)) == len(inputs) <= result["cells"] <= analysis["cells"]
        assert set(inputs) <= analysis["inputUnits"].keys()
        assert result["operations"] <= analysis["operations"]
        if "value" in result:
            assert isinstance(result["value"], str)
            assert result["precision"] in ("exact", "rounded", "approximate")


def values(i):
    report = reports[i]
    return {r["id"]: r.get("value") for r in report["analysis"]["results"] + report["estimates"]}


assert values(0) == {"absolute": "2500.00", "points": "25.00", "growth": "55.56"}
assert [values(1)[name] for name in ("volume", "mix", "price", "residual")] == ["240.00", "660.00", "-120.00", "0.00"]
assert plans[2]["overrideCoordinates"] == ["shop@1/A/price", "shop@1/A/units"]
assert [values(2)[f"r{i}c{j}"] for i in range(3) for j in range(2)] == ["-60", "60", "20", "180", "100", "300"]
assert values(3)["threshold"] == "75.00"
assert values(4)["cagr"] == "22.474487"
assert reports[5]["irrCoverage"] == "multiple"
assert [r["value"] for r in reports[5]["estimates"]] == ["0.10000000", "0.20000000"]
assert values(6)["sampleSD"] == "1.732051"
assert values(7)["root"] == "1.41421356"
assert values(8)["irr"] == "0.10000000"
assert values(9)["solution"] == "0.30"
assert values(10)["threshold"] == "2.00"
assert values(11)["low"] == "20.00"
assert values(12)["pearson"] == "-1.000000"

for i, (_, _, stage, code) in enumerate(controls, len(lines)):
    expected = {"version": 1, "ok": False, "stage": stage, "code": code}
    assert reports[i] == expected, reports[i]
    if stage == "evaluation":
        assert "plan" in plans[i]
    else:
        assert plans[i] == expected
print("PASS 8 tools, 13 requests and 10 negative controls in debug and release, plan and execution")
