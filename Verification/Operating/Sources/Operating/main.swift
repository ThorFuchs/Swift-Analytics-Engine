import Calculation
import CalculationTool
import Foundation

typealias Column = CalculationSnapshot.Column
typealias Table = [String: Column]
func pair(_ a: String, _ b: String, _ unit: String = "EUR") -> Column {
    .init(unit: unit, rows: [.init("A", decimal: a), .init("B", decimal: b)])
}
func total(_ amount: String?) -> Column {
    .init(unit: "EUR", rows: [.init("total", decimal: amount)])
}
let prior: Table = ["units": pair("6","4","1"), "revenue": pair("60","80"),
                    "variable": pair("36","48"), "fixed": total("20")]
let current: Table = ["units": pair("4","8","1"), "revenue": pair("44","144"),
                      "variable": pair("28","112"), "fixed": total("24")]
let data = CalculationSnapshot(columns: ["shop@1": prior, "shop@2": current])
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
func output(_ value: some Encodable) throws {
    print(String(decoding: try encoder.encode(value), as: UTF8.self))
}
let matched = RevenueBridge(oldUnits: .init(ref: "shop@1", column: "units"),
                            newUnits: .init(ref: "shop@2", column: "units"),
                            oldRevenue: .init(ref: "shop@1", column: "revenue"),
                            newRevenue: .init(ref: "shop@2", column: "revenue"), currency: "EUR")
let original = try matched.evaluateExact(data)
for (key, value) in ["oldRevenue":"140", "newRevenue":"188", "volume":"28", "mix":"32", "price":"-12"] {
    precondition(original[key]?.fraction?.numerator == value && original[key]?.fraction?.denominator == "1")
}
try output(original)

let profitHost = Host(name:.profit, scope:"shop", columns:["units","revenue","variable"], scalars:["fixed"])
let typedProfit = try profitHost.check(.profit, data)
try output(typedProfit)

func funding(_ purchases: String, _ r: String, _ i: String, _ p: String) -> Table {
    ["purchases":total(purchases), "receivables":total(r), "inventory":total(i), "payables":total(p)]
}
let opening = prior.merging(funding("84","14","21","14")) { a,_ in a }
let closing = current.merging(funding("154","47","35","21")) { a,_ in a }
func shop(_ current: Table) -> CalculationSnapshot {
    .init(columns:["shop@1":opening,"shop@2":current])
}
let balances = ["receivables","inventory","payables"]
let capitalHost = Host(name:.workingCapital, scope:"shop", columns:["revenue","variable"],
                       scalars:balances + ["purchases"],
                       options:#","options":{"source":"products","purchases":"credit"}"#)
let capital = try capitalHost.check(.workingCapital(.products,purchases:true), shop(closing))
try output(capital)

let cycleHost = Host(name:.workingCapital, scope:"cycle", columns:[],
                     scalars:balances + ["creditSales","cogs","purchases"],
                     options:#","options":{"source":"reported","purchases":"credit"}"#)
var slow = funding("360","100","120","60"), fast = funding("450","144","126","90")
slow["creditSales"] = total("900")
slow["cogs"] = total("540")
fast["creditSales"] = total("1080")
fast["cogs"] = total("630")
let cycle = try cycleHost.check(.workingCapital(.reported,purchases:true),
                                .init(columns:["cycle@1":slow,"cycle@2":fast]))
try output(cycle)

let cashHost = Host(name:.cashFlow, scope:"shop", columns:[], scalars:balances,
                    currentOnly:["fixed","depreciation","taxes","capex"],
                    currentColumns:["units","revenue","variable"], options:#","options":{"source":"products"}"#)
let paid = closing.merging(["depreciation":total("6"),"taxes":total("4"),"capex":total("12")]) { a,_ in a }
let cash = try cashHost.check(.cashFlow(.products), shop(paid))
try output(cash)

let targetHost = Host(name:.collectionTarget, scope:"shop", columns:[], scalars:balances,
                      currentOnly:cashHost.currentOnly, currentColumns:cashHost.currentColumns, edited:"receivables",
                      options:#","options":{"source":"products","minimum":"0","lower":0,"upper":90}"#)
let targetMethod = OperatingMethod.collectionTarget(.products, minimum:"0", lower:0, upper:90)
let target = try targetHost.check(targetMethod, shop(paid))
try output(target)

func assortmentCase(_ incoming: String) throws -> OperatingReport {
    let host = Host(name:.assortment, scope:"range",columns:["units","revenue"],scalars:[],
                    options:#","options":{"oldIDs":["A","B","C"],"newIDs":["A","B","\#(incoming)"],"coverage":"complete"}"#)
    func add(_ table: Table, _ id: String, _ q: String, _ r: String) -> Table {
        var result = Table()
        for (role,value) in [("units",q),("revenue",r)] {
            let col = table[role]!
            result[role] = .init(unit:col.unit, rows:[.init(id,decimal:value)] + col.rows)
        }
        return result
    }
    let snapshot = CalculationSnapshot(columns:["range@1":add(prior,"C","2","12"),
                                                "range@2":add(current,incoming,"3","18")])
    return try host.check(.assortment(oldIDs:["A","B","C"],newIDs:["A","B",incoming],complete:true),snapshot)
}
let rangeReport = try assortmentCase("D")
try output(rangeReport)

let visits = Host(name:.rateMix, scope:"visits", columns:["successes","eligible"], scalars:[],
                  options:#","options":{"oldMeaning":"conversion","newMeaning":"conversion"}"#)
let groups = CalculationSnapshot(columns:[
    "visits@1":["successes":pair("8","18","1"),"eligible":pair("10","90","1")],
    "visits@2":["successes":pair("63","1","1"),"eligible":pair("90","10","1")]
])
let rates = try visits.check(.rateMix(oldMeaning:"conversion",newMeaning:"conversion"),groups)
try output(rates)
