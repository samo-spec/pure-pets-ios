"""Execute the actual Foundation date selection logic, without an iOS simulator."""
from pathlib import Path
import subprocess
import tempfile
root = Path(__file__).resolve().parents[1]
s = (root / "Pure Pets/MainApp/UserFiles/PetsProfiles/PPPetProfileEditorSwiftUI.swift").read_text()
logic = s.split("enum PPPetDateSelection {", 1)[1].split("/// NextGen date composer", 1)[0]
suite = """
import Foundation
enum PPPetDateSelection {
""" + logic + """
var cal = Calendar(identifier: .gregorian)
cal.timeZone = TimeZone(secondsFromGMT: 0)!
func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
    cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
}
func replace(_ d: Date, _ c: Calendar.Component, _ v: Int, _ max: Date? = nil) -> Date {
    PPPetDateSelection.replacing(d, component: c, value: v, calendar: cal, maximum: max)
}
precondition(replace(date(2024,2,29), .year, 2025) == date(2025,2,28))
precondition(replace(date(2025,1,31), .month, 4) == date(2025,4,30))
precondition(replace(date(2024,1,31), .month, 2) == date(2024,2,29))
precondition(replace(date(2026,11,25,10,15), .day, 26) == date(2026,11,26,10,15))
precondition(replace(date(2026,11,30,10,15), .hour, 14, date(2026,11,30,12,20)) == date(2026,11,30,12,20))
precondition(replace(date(2026,11,30,10,15), .minute, 45) == date(2026,11,30,10,45))
precondition(replace(date(2026,11,30), .year, 2027, date(2026,11,30)) == date(2026,11,30))
print("PASS: seven date selection assertions")
"""
with tempfile.TemporaryDirectory() as temp:
    file = Path(temp) / "main.swift"
    file.write_text(suite)
    subprocess.run(["swift", str(file)], check=True)
