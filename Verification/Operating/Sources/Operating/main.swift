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
func funding(_ purchases: String, _ r: String, _ i: String, _ p: String) -> Table {
    ["purchases":total(purchases), "receivables":total(r), "inventory":total(i), "payables":total(p)]
}
let opening = prior.merging(funding("84","14","21","14")) { a,_ in a }
let closing = current.merging(funding("154","47","35","21")) { a,_ in a }
func shop(_ current: Table) -> CalculationSnapshot {
    .init(columns:["shop@1":opening,"shop@2":current])
}
let paid = closing.merging(["depreciation":total("6"),"taxes":total("4"),"capex":total("12")]) { a,_ in a }
let data = shop(paid)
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

let balances = ["receivables","inventory","payables"]
let capitalHost = Host(name:.workingCapital, scope:"shop", columns:["revenue","variable"],
                       scalars:balances + ["purchases"],
                       options:#","options":{"source":"products","purchases":"credit"}"#)
let capital = try capitalHost.check(.workingCapital(.products,purchases:true), data)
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
let cash = try cashHost.check(.cashFlow(.products), data)
try output(cash)

let targetHost = Host(name:.collectionTarget, scope:"shop", columns:[], scalars:balances,
                      currentOnly:cashHost.currentOnly, currentColumns:cashHost.currentColumns, edited:"receivables",
                      options:#","options":{"source":"products","minimum":"0","lower":0,"upper":90}"#)
let targetMethod = OperatingMethod.collectionTarget(.products, minimum:"0", lower:0, upper:90)
let target = try targetHost.check(targetMethod, data)
try output(target)

func assortmentCase(_ incoming: String) throws -> OperatingReport {
    let scope = incoming == "D" ? "range" : "alternate"
    let host = Host(name:.assortment, scope:scope,columns:["units","revenue"],scalars:[],
                    options:#","options":{"oldIDs":["A","B","C"],"newIDs":["A","B","\#(incoming)"],"coverage":"complete"}"#)
    func add(_ table: Table, _ id: String, _ q: String, _ r: String) -> Table {
        var result = Table()
        for (role,value) in [("units",q),("revenue",r)] {
            let col = table[role]!
            result[role] = .init(unit:col.unit, rows:[.init(id,decimal:value)] + col.rows)
        }
        return result
    }
    let snapshot = CalculationSnapshot(columns:[host.old.revision:add(prior,"C","2","12"),
                                                host.new.revision:add(current,incoming,"3","18")])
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

let alternate = try assortmentCase("E")
try output(alternate)

// Every perturbation starts with the same observations and receives its own current revision.
struct Impact: Encodable {
    let source: String
    let dependent, changed, unaffected: [String]
    let report: OperatingReport
}

func perturb(_ role: String, _ amount: String) throws {
    var changed = paid
    changed[role] = total(amount)
    let cases: [(Host, OperatingMethod, OperatingReport)] = [
        (profitHost,.profit,typedProfit),
        (capitalHost,.workingCapital(.products,purchases:true),capital),
        (cashHost,.cashFlow(.products),cash),
        (targetHost,targetMethod,target)
    ]
    for (catalog,method,baseline) in cases {
        var host = catalog
        host.currentSuffix += "-" + role
        let result = try host.check(method,.init(columns:[host.old.revision:opening,host.new.revision:changed]))
        let source = host.new.revision + "/total/" + role
        let dependent = result.affected(by:source)
        precondition(dependent == baseline.affected(by:catalog.new.revision + "/total/" + role))
        var different = [String](), unaffected = [String]()
        for metric in result.results {
            let id = metric.display.id
            guard let prior = baseline[id] else { fatalError("Unknown metric") }
            let expected = prior.display.inputs.map {
                $0.replacingOccurrences(of:catalog.new.revision + "/", with:host.new.revision + "/")
            }
            precondition(metric.display.inputs == expected && metric.display.unit == prior.display.unit)
            if metric.fraction != prior.fraction || metric.display.undefined != prior.display.undefined {
                precondition(dependent.contains(id))
                different.append(id)
            }
            if !dependent.contains(id) { unaffected.append(id) }
        }
        try output(Impact(source:source,dependent:dependent,changed:different,unaffected:unaffected,report:result))
    }
}
try perturb("fixed","25")
try perturb("payables","22")

// Rounding daily sales to cents before multiplication would reject day ten.
var narrow = targetHost
narrow.options = #","options":{"source":"products","minimum":"0.11","lower":0,"upper":90}"#
let near = try narrow.check(.collectionTarget(.products,minimum:"0.11",lower:0,upper:90),data)
try output(near)

// Exercise the shared 16-row boundary for the four linked operations.
for count in [16,17] {
    func expanded(_ source: Table) -> Table {
        var table = source
        for key in ["units","revenue","variable"] {
            let rows = (0..<count).map { CalculationSnapshot.Row("p" + String($0),decimal:"1") }
            table[key] = Column(unit:key == "units" ? "1" : "EUR",rows:rows)
        }
        return table
    }
    let snapshot = CalculationSnapshot(columns:["shop@1":expanded(opening),"shop@2":expanded(paid)])
    for host in [profitHost,capitalHost,cashHost,targetHost] {
        let request = try OperatingToolRequest.decode(host.frame.utf8)
        var calls = 0
        do {
            let result = try host.execute(request,host.policy(),snapshot,&calls)
            precondition(count == 16 && calls == 1 && result.cells == result.plan.analysis.maxCells)
        } catch let failure as ToolFailure {
            precondition(count == 17 && calls == 1 && failure.stage == .evaluation && failure.code == "workLimit")
        }
    }
}
