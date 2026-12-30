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

def capital(report, old, new, a, b):
    m = metrics(report)
    net = lambda x: x[0]+x[1]-x[2]
    days = lambda x, flow: [F(90*v,f) for v,f in zip(x,flow)]
    stage = [F(x*y,z) for x,y,z in zip(a,new,old)]
    assert [m[k] for k in ["oldCapital","capitalStage","newCapital"]] == [net(a),net(stage),net(b)]
    assert m["activity"] == net(stage)-net(a) and m["daysEffect"] == net(b)-net(stage)
    assert m["capitalDelta"] == m["activity"]+m["daysEffect"] == -m["cashEffect"]
    assert m["capitalResidual"] == m["balanceResidual"] == 0
    for name,x,flow in [("old",a,old),("new",b,new)]:
        assert m[name+"Cycle"] == net(days(x,flow))
        assert [m[name+k] for k in ("DSO","DIO","DPO")] == days(x,flow)
    return m

w = capital(reports[2], [sum(r0),sum(c0),84], [sum(r1),sum(c1),154], [14,21,14], [47,35,21])
assert (w["capitalStage"],w["activity"],w["daysEffect"]) == (F(422,15),F(107,15),F(493,15))
cycle = capital(reports[3], [900,540,360], [1080,630,450], [100,120,60],[144,126,90])
assert (cycle["oldCycle"],cycle["newCycle"],cycle["activity"],cycle["daysEffect"]) == (15,12,25,-5)

cash = metrics(reports[4])
operating = profit1 + 6 - 4 + (14+21-14) - (47+35-21)
free = operating-12
assert cash["operatingProfit"] == profit1 and cash["capitalCash"] == w["cashEffect"]
assert cash["operatingCash"] == operating == -14 and cash["freeCash"] == free == -26
assert cash["operatingResidual"] == cash["freeResidual"] == 0

target = metrics(reports[5])
daily = F(sum(r1),90)
eligible = [i for i in range(91) if free + 47 - i*daily >= 0]
assert target["lastDay"] == max(eligible) == 10
assert target["observedDSO"] == F(45,2) and target["continuousLimit"] == F(945,94)
assert (target["lastCash"], target["nextCash"]) == (F(1,9),-F(89,45))

basket = metrics(reports[6])
assert [basket[k] for k in ["oldTotal","newTotal"]] == [sum(r0)+12,sum(r1)+18]
basket_effects = [basket[k] for k in ["volume","mix","price","entry","exit"]]
assert basket_effects == [28,32,-12,18,-12]
assert sum(basket_effects) == basket["newTotal"]-basket["oldTotal"] == basket["populationDelta"] == 54
assert basket["residual"] == basket["populationResidual"] == 0
assert [basket["membership."+k] for k in "ABCD"] == [-16,64,-12,18]

rates = metrics(reports[7])
old = F(8+18,10+90)*100
new = F(63+1,90+10)*100
stage = F(90*8,10) + F(10*18,90)
assert [rates[k] for k in ["oldRate","newMixOldRates","newRate"]] == [old,stage,new] == [26,74,64]
assert [rates[k] for k in ["mix","within","rateDelta"]] == [stage-old,new-stage,new-old] == [48,-10,38]
assert rates["mixResidual"] == rates["withinResidual"] == rates["rateResidual"] == 0
for group, expected in [("A",[10,90,80,70,-10,64,-9]), ("B",[90,10,20,10,-10,-16,-1])]:
    assert [rates[k+"."+group] for k in ("oldShare","newShare","oldRate","newRate","change","mix","within")] == expected
assert reports[7]["status"]["direction"] == "reversal"
