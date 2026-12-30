"""Independent exact controls. No Swift imports or output used to derive expectations."""
from fractions import Fraction as F

q0, q1 = [6, 4], [4, 8]
r0, r1 = [60, 80], [44, 144]
c0, c1 = [36, 48], [28, 112]
profit0 = sum(r0) - sum(c0) - 20
profit1 = sum(r1) - sum(c1) - 24
volume = F(sum(r0)-sum(c0), sum(q0)) * (sum(q1)-sum(q0))
mix = sum((F(q1[i], sum(q1))-F(q0[i], sum(q0))) * sum(q1)
          * F(r0[i]-c0[i], q0[i]) for i in range(2))
price = sum(r1) - sum(F(q1[i]*r0[i], q0[i]) for i in range(2))
cost = sum(F(q1[i]*c0[i], q0[i]) for i in range(2)) - sum(c1)
effects = [volume, mix, price, cost, 20-24]
assert effects == [F(56,5), F(64,5), -12, -20, -4]
assert sum(effects) == profit1-profit0 == -12
assert (profit0,profit1) == (36,24)

def metrics(report):
    result = {}
    assert report["operations"] <= report["plan"]["analysis"]["maxOperations"]
    assert report["cells"] <= report["plan"]["analysis"]["maxCells"]
    for entry in report["results"]:
        d = entry["display"]
        assert d["id"] not in result and len(d["inputs"]) == d["cells"]
        if entry["kind"] == "undefined":
            assert d["undefined"] and "value" not in d and "fraction" not in entry
            result[d["id"]] = None
            continue
        n, den = (entry["fraction"][k] for k in ("numerator","denominator"))
        v = F(int(n),int(den))
        assert (n,den) == (str(v.numerator),str(v.denominator))
        assert F(d["value"]) == round(v,d["scale"])
        result[d["id"]] = v
    return result


import json
import sys

if not __debug__:
    raise SystemExit("Assertions required")
reports = [json.loads(row) for row in sys.stdin]
p = metrics(reports[1])
assert [p[k] for k in ["volume","mix","price","variableCost","fixedCost"]] == effects
assert [p[k] for k in ["oldProfit","newProfit","profitDelta","profitResidual"]] == [profit0,profit1,-12,0]
assert [p[k] for k in ["oldContribution","newContribution","oldRevenue","newRevenue"]] == [56,48,140,188]
assert [p[k] for k in ["revenueVolume","revenueMix","revenuePrice","revenueResidual"]] == [28,32,-12,0]
assert p["newProfitMargin"] == F(24*100,188)
