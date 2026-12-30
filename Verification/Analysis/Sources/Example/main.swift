import Calculation
import Foundation

func printJSON(_ value: some Encodable) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    print(String(decoding: try encoder.encode(value), as: UTF8.self))
}

let command = CommandLine.arguments.dropFirst().first ?? "all"
if command == "probe" || command == "all" { try probe() }
if command == "metrics" || command == "all" { try metrics() }
if command == "expanded" || command == "all" { try expandedBridge() }
if command == "bridge" || command == "all" { try bridge() }
if command == "scenarios" || command == "all" { try scenarios() }
if command == "targets" || command == "all" { try targets() }
if command == "numeric-probe" || command == "all" { try numericProbe() }
if command == "roots" || command == "all" { try roots() }
if command == "periods" || command == "all" { try periods() }
if command == "investment" || command == "all" { try investment() }
if command == "statistics" || command == "all" { try statistics() }
