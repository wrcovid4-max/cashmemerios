import Foundation

/// Works out sums such as 3×450+20 typed into a price field.
enum PriceSum {
    static func value(_ text: String) -> Decimal? {
        let clean = text
            .replacingOccurrences(of: "×", with: "*")
            .replacingOccurrences(of: "÷", with: "/")
            .replacingOccurrences(of: "−", with: "-")
            .filter { $0 != " " } + "+"
        var total: Decimal = 0, term: Decimal = 1, sign: Decimal = 1
        var number = ""
        var dividing = false
        for character in clean {
            if character.isNumber || character == "." { number.append(character); continue }
            guard "+-*/".contains(character), let next = Decimal(string: number) else { return nil }
            if dividing {
                guard next != 0 else { return nil }
                term /= next
            } else {
                term *= next
            }
            number = ""
            dividing = character == "/"
            if character == "+" || character == "-" {
                total += sign * term
                term = 1
                sign = character == "-" ? -1 : 1
            }
        }
        var rounded = Decimal()
        NSDecimalRound(&rounded, &total, 2, .plain)
        return rounded
    }
}
