"""Verify card decimal formatting with both UI languages on the macOS host."""
from pathlib import Path
import subprocess

root = Path(__file__).resolve().parents[1]
card = root / "Pure Pets/MainApp/PetsAdsFiles/PetsAdvertiseImagesAndCells/PPUniversalCellSwiftUI.swift"
source = card.read_text()
helper = source[source.index("@MainActor\nprivate enum PPUniversalPriceNumber {"):source.index("// MARK: - Card Renderer")]
assert "PPUniversalPriceNumber.format(value, arabic: store.isRightToLeft)" in source
assert "PPUniversalPriceNumber.format(value, arabic: store.isHomePresentation && store.isRightToLeft)" in source
fixture = "import Foundation\n" + helper + r"""
// Compare against fresh formatters using the two original setup orders.
func reference(_ value: Decimal, rtl: Bool, home: Bool, discovery: Bool) -> String {
    let f = NumberFormatter()
    let locale = Locale(identifier: rtl && (discovery || home) ? "ar_QA" : "en_QA")
    if discovery {
        f.locale = locale
        f.numberStyle = .decimal
    } else {
        f.numberStyle = .decimal
        f.locale = locale
    }
    f.maximumFractionDigits = 2
    let number = NSDecimalNumber(decimal: value)
    f.minimumFractionDigits = number.doubleValue.truncatingRemainder(dividingBy: 1) == 0 ? 0 : 2
    return f.string(from: number) ?? number.stringValue
}
let values = ["0","0.0","0.01","0.99","1","2.5","-5.55","9.995","100000.09","1000","-3","12345678901234567.12"]
    .map { Decimal(string: $0)! } + (-80...80).map { Decimal($0) / Decimal(37) }
var checks = 0
for value in values {
    for rtl in [true, false] {
        for home in [true, false] {
            for discovery in [true, false] {
                let expected = reference(value, rtl: rtl, home: home, discovery: discovery)
                let actual = PPUniversalPriceNumber.format(value, arabic: rtl && (home || discovery))
                precondition(expected.utf8.elementsEqual(actual.utf8))
                checks += 1
            }
        }
    }
}
print("PASS \(checks) card price formatting comparisons")
"""
subprocess.run(["swift", "-swift-version", "6", "-"], input=fixture, text=True, check=True, timeout=60)
