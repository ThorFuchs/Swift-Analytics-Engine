/// Only bridge runs explicitly requesting exact disclosure construct this format.
public struct ExactBridgeReport: Sendable, Encodable {
    public let version = "bridge-exact-v1"
    public let plan: AnalysisPlan
    public let results: [BridgeMetric]
    public let inputUnits: [String: String]
    public let cells: Int
    public let operations: Int

    public subscript(_ id: String) -> BridgeMetric? {
        results.first { $0.display.id == id }
    }

    public func affected(by coordinate: String) -> [String] {
        results.filter { $0.display.inputs.contains(coordinate) }.map { $0.display.id }
    }
}

public struct BridgeMetric: Sendable, Encodable {
    public enum Kind: String, Sendable, Encodable { case exact, undefined }

    public let kind: Kind
    public let fraction: CanonicalFraction?
    public let display: Metric

    init(_ metric: Metric, number: ExactScalar) {
        display = metric
        kind = metric.undefined == nil ? .exact : .undefined
        fraction = metric.undefined == nil ? number.canonical : nil
    }
}
