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

let old = OperatingPeriod("shop@1", scope: "shop", start: 20250101, days: 90)
let new = OperatingPeriod("shop@2", scope: "shop", start: 20250401, days: 90)
let profit = OperatingStudy(.profit, old: old, new: new, currency: "EUR")
let typedProfit = try profit.evaluate(data)
try output(typedProfit)
