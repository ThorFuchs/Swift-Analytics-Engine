"""Check both Swift paths against independent rational arithmetic and ordered coordinates."""
from copy import deepcopy
from fractions import Fraction as F
import json
from pathlib import Path
import subprocess

from jsonschema import Draft202012Validator

if not __debug__:
    raise SystemExit("Assertions required")

root = Path(__file__).resolve().parents[2]
schema = json.loads((root / "Schema/bridge-exact-v1.schema.json").read_text())
Draft202012Validator.check_schema(schema)
validator = Draft202012Validator(schema)


def run(config):
    cmd = ["swift", "run", "--package-path", "Verification/Exact", "-c", config, "ExactExample"]
    return [json.loads(line) for line in subprocess.check_output(cmd, cwd=root).splitlines()]


def check(report, q0, p0, *, revenues=False):
    validator.validate(report)
    if revenues:
        assert report["plan"]["method"] == "volume-mix-price.totals.v1"
        q1, p1 = [5, 9], [F(31, 5), F(60, 9)]
    else:
        assert report["plan"]["method"] == "volume-mix-price.v1"
        q1, p1 = [30, 90], [9, 19]
    dot = lambda a, b: sum(x*y for x, y in zip(a, b))
    start, end = dot(q0, p0), dot(q1, p1)
    old, new = F(start, sum(q0)), F(end, sum(q1))
    volume_stage, mix_stage = old * sum(q1), dot(q1, p0)
    volume = old * (sum(q1) - sum(q0))
    mix = sum((p-old)*q for p, q in zip(p0, q1))
    price = end - mix_stage
    delta = end - start
    all_cols = "q0 q1 p0 p1"
    expected = {
        "oldRevenue": (start, "q0 p0"),
        "newRevenue": (end, "q1 p1"),
        "oldAverage": (old, "q0 p0"),
        "newAverage": (new, "q1 p1"),
        "newAtOldMix": (F(dot(q0, p1), sum(q0)), "q0 p1"),
        "volumeStage": (volume_stage, "q0 q1 p0"),
        "mixStage": (mix_stage, "q1 p0"),
        "volume": (volume, "q0 q1 p0"),
        "mix": (mix, "q0 q1 p0"),
        "price": (price, "q1 p0 p1"),
        "observedDelta": (delta, all_cols),
        "residual": (delta - volume - mix - price, all_cols),
        "productResidual": (delta - sum(q1[i]*p1[i]-q0[i]*p0[i] for i in range(2)), all_cols),
    }
    if start:
        expected["revenueGrowth"] = (100 * F(delta, start), all_cols)
        expected["averageGrowth"] = (100 * (new-old) / old, all_cols)
    if p1[0] <= old <= p1[1]:
        expected["requiredShare.B"] = (100 * (old-p1[0]) / (p1[1]-p1[0]), "q0 p0 p1")
    for i, row in enumerate("AB"):
        expected["product." + row] = (q1[i]*p1[i] - q0[i]*p0[i], all_cols)
        expected["unitChange." + row] = (p1[i] - p0[i], "p0 p1")
        expected["oldShare." + row] = (100 * F(q0[i], sum(q0)), "q0")
        expected["newShare." + row] = (100 * F(q1[i], sum(q1)), "q1")
    by_id = {r["display"]["id"]: r for r in report["results"]}
    assert set(by_id) == set(expected) | (set() if start else {"revenueGrowth", "averageGrowth"})
    assert len(by_id) == len(report["results"])
    assert report["cells"] == 8 and report["operations"] <= report["plan"]["maxOperations"]
    for key, (number, columns) in expected.items():
        result = by_id[key]
        f = F(number)
        assert result["kind"] == "exact"
        assert result["fraction"] == {"numerator": str(f.numerator), "denominator": str(f.denominator)}, key
        metric = result["display"]
        assert metric["method"] == report["plan"]["method"]
        unit = "%" if "Share." in key or key.endswith("Growth") else "EUR"
        assert metric["unit"] == unit and metric["scale"] == 2
        cents = round(f * 100)
        sign = "-" if cents < 0 else ""
        assert metric["value"] == f"{sign}{abs(cents)//100}.{abs(cents)%100:02d}"
        assert metric["precision"] == ("exact" if cents == f * 100 else "rounded")
        rows = key[-1] if key.startswith(("product.", "unitChange.")) else "AB"
        ordered = columns.split()
        if revenues:
            # Price inputs depend on both original columns in the corresponding period.
            selected = set(ordered)
            for period in "01":
                if "p" + period in selected:
                    selected.update(["q" + period, "r" + period])
            ordered = [c for c in ("q0", "q1", "r0", "r1") if c in selected]
        keys = [f"sales@1/{row}/{c}" for c in ordered for row in rows]
        assert metric["inputs"] == keys and metric["cells"] == len(keys), key
    assert volume + mix + price == delta
    if not start:
        for key in ["revenueGrowth", "averageGrowth"]:
            assert by_id[key]["kind"] == "undefined" and by_id[key]["display"]["undefined"] == "zeroBase"


reports = run("debug")
assert reports == run("release")
cases = [([2, 1], [3, 4]), ([80, 20], [10, 20]), ([70, 20], [10, 20]),
         ([100, 20], [10, 20]), ([1, 1], [0, 0]), ([1, 1], [F(1, 8)] * 2)]
for report, args in zip(reports[:-2], cases, strict=True):
    check(report, *args)

single, multi = reports[-2:]
validator.validate(single)
assert single["plan"]["method"] == "volume-mix-price.totals.v1"
by_id = {r["display"]["id"]: r["fraction"] for r in single["results"]}
assert by_id["oldAverage"] == {"numerator": "100", "denominator": "3"}
assert by_id["oldRevenue"] == by_id["newRevenue"] == {"numerator": "100", "denominator": "1"}
for key in ("volume", "mix", "price", "residual", "productResidual"):
    assert by_id[key] == {"numerator": "0", "denominator": "1"}
check(multi, [3, 7], [F(100, 3), F(50, 7)], revenues=True)

for field, value in [("numerator", "-0"), ("numerator", "01"), ("denominator", "0"),
                     ("denominator", "-1"), ("numerator", "1"*1025), ("extra", "1")]:
    invalid = deepcopy(reports[0])
    invalid["results"][0]["fraction"][field] = value
    assert not validator.is_valid(invalid)
print("PASS direct and authorized, debug and release, 6 price baskets and 2 totals baskets, 6 schema controls")
