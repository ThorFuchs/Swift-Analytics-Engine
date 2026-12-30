import Calculation

extension ToolRequest {
    /// Host-only opt-in. Tool arguments cannot request a different disclosure format.
    public func authorizeExactBridge(_ policy: ToolPolicy) throws(ToolFailure) -> PreparedExactBridge {
        let approved = try authorize(policy)
        guard case .bridge(let bridge) = self else {
            throw ToolFailure(stage: .preflight, code: "unsupportedOperation")
        }
        return PreparedExactBridge(plan: approved.plan, bridge: bridge)
    }
}

public struct PreparedExactBridge: Sendable {
    public let plan: AnalysisPlan
    private let bridge: RevenueBridge

    fileprivate init(plan: AnalysisPlan, bridge: RevenueBridge) {
        self.plan = plan
        self.bridge = bridge
    }

    public func evaluate(_ snapshot: CalculationSnapshot) throws(ToolFailure) -> ExactBridgeReport {
        try ToolFailure.checking(.evaluation) { try bridge.evaluateExact(snapshot) }
    }
}
