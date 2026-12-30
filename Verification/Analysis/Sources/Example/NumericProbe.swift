import Calculation
import Foundation

func numericProbe() throws {
    let source = "999999999999999999999999.99999999999999"
    let x = CalculationExpression.decimal(source)
    let square = CalculationRequest(.call(.multiply, [x, x]))
    try printJSON(square.evaluate())
    guard let decimal = Decimal(string: source, locale: Locale(identifier: "en_US_POSIX")) else {
        throw CalculationError.invalidDecimal
    }
    var a = decimal, b = decimal, result = Decimal()
    let status = NSDecimalMultiply(&result, &a, &b, .plain)
    try printJSON(["decimalProduct": result.description, "status": String(status.rawValue)])
    let profile = CalculationRequest(.call(.npv, [.decimal("0.1"), .vector(["-100","230","-132"])]))
    try printJSON(profile.evaluate())
}
