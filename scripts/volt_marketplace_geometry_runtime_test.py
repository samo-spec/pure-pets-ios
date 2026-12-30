"""macOS host regression test for Marketplace scroll geometry. No app or device.

Run with python3 scripts/volt_marketplace_geometry_runtime_test.py.
Set VOLT_MARKETPLACE_SOURCE_DIR to test a staged PPDataView directory.
"""
import os
from pathlib import Path
import subprocess

source_dir = Path(os.environ.get(
    "VOLT_MARKETPLACE_SOURCE_DIR",
    Path(__file__).resolve().parents[1] / "Pure Pets/MainApp/ModrenAppVC/PPDataView",
))
components = (source_dir / "PPMarketplaceDataViewComponents.swift").read_text()
screen = (source_dir / "PPMarketplaceDataViewScreen.swift").read_text()


def declaration(marker):
    start = components.index(marker)
    end = components.index("\n}", start) + 2
    return components[start:end] + "\n"


for call in ("PPMarketplaceScrollGeometry.seamMinY(", "PPMarketplaceScrollGeometry.replacementFloor("):
    if call not in screen:
        raise AssertionError(f"Screen is missing {call}")

# Execute the real progress driver, including its queued synchronization and pin state.
swift = "import Foundation\nimport Combine\n"
swift += declaration("enum PPMarketplaceScrollGeometry")
swift += "@MainActor\n" + declaration("final class PPMarketplaceDockPinState:")
swift += "@MainActor\n" + declaration("final class PPMarketplaceSeamDriver:")
swift += r"""
typealias Geometry = PPMarketplaceScrollGeometry

func check(_ condition: Bool, _ message: @autoclosure () -> String) {
    if !condition {
        print("FAIL \(message())")
        exit(1)
    }
}

// Frozen reference for the previous, unbounded stack preference. Keep these
// constants independent of production so changes to endpoints are detected.
struct Original {
    var hero: CGFloat = 136
    var pinned = false
    var collapse: CGFloat = 0
    var underflow: CGFloat = 0
    var stretch: CGFloat = 0

    mutating func step(stack: CGFloat, dock: CGFloat) {
        let candidate = dock - stack
        if dock > 2 && candidate >= 40 && candidate <= 420 { hero = candidate }
        let span = max(44, hero)
        let travel = max(0, -stack)
        pinned = travel > 1 && dock <= (pinned ? 4 : 1)
        func advance(_ current: CGFloat, _ raw: CGFloat) -> CGFloat {
            let next = min(1, max(0, raw))
            return abs(next - current) > 0.008 || next == 0 || next == 1 ? next : current
        }
        collapse = advance(collapse, pinned ? 1 : travel / span)
        underflow = advance(underflow, (travel - span) / 34)
        stretch = advance(stretch, stack / 68)
    }
}

@MainActor
func testGeometry() async {
    check(Geometry.maximumHeroHeight == 420 && Geometry.underflowDistance == 34, "seam endpoints")
    var floors = 0
    for viewport: CGFloat in [0, 1, 320, 667.5, 932, 1366] {
        for height in [0, max(0, viewport - 1), viewport, viewport + 0.5, viewport + 299.99,
                       viewport + 300, viewport + 300.01, viewport + 100_000, CGFloat.greatestFiniteMagnitude] {
            let floor = Geometry.replacementFloor(content: height, viewport: viewport)
            check(floor == min(max(height, viewport), viewport + 300), "floor \(height) / \(viewport)")
            floors += 1
        }
    }

    let driver = PPMarketplaceSeamDriver()
    var old = Original()
    var previousRaw: CGFloat?
    var previousBounded: CGFloat?
    var previousDock: CGFloat?
    var rawUpdates = 0, boundedUpdates = 0, samples = 0
    // SwiftUI sends each preference only if its scalar changed. Keep the dock
    // independent so pin changes while deep in the catalog are still tested.
    func frame(_ stack: CGFloat, _ dock: CGFloat) async {
        let bounded = Geometry.seamMinY(stack)
        check(bounded == max(stack, -454), "unexpected seam input \(stack) -> \(bounded)")
        old.step(stack: stack, dock: dock)
        samples += 1
        if stack != previousRaw { rawUpdates += 1 }
        if dock != previousDock { driver.update(dockMinY: dock) }
        if bounded != previousBounded {
            boundedUpdates += 1
            driver.update(stackMinY: bounded)
        }
        if dock != previousDock || bounded != previousBounded {
            // Wait behind the production driver's main-queue callback, no sleeps.
            await withCheckedContinuation { (resume: CheckedContinuation<Void, Never>) in
                DispatchQueue.main.async { resume.resume() }
            }
        }
        check(driver.collapseProgress == old.collapse && driver.underflowProgress == old.underflow &&
              driver.overscrollStretch == old.stretch && driver.isDockPinned == old.pinned &&
              driver.pinState.isPinned == old.pinned, "progress at \(stack), dock \(dock), expected \(old)")
        previousRaw = stack
        previousBounded = bounded
        previousDock = dock
    }

    for hero: CGFloat in [39, 40, 44, 136, 220.5, 420, 421] {
        for stack: CGFloat in [0, 0.01, 23, 67.99, 68, 300, 68, 49, 0.25, 0] {
            await frame(stack, hero + stack)
        }
        for i in 0...160 {
            let y = CGFloat(i) * 3
            await frame(-y, max(0, hero - y))
        }
        for y: CGFloat in [490, 800, 4096, 12000, .greatestFiniteMagnitude, 500, 454.1,
                           454, 453.99, 453, 440, 421, 420, 419.99, 136, 12, 1, 0] {
            await frame(-y, max(0, hero - y))
        }
    }

    // Travel threshold, pin and release hysteresis, then dock-only changes.
    for stack: CGFloat in [-1, -1.01, -33, -454, -8192, -454, -33, -1, 0] {
        for dock: CGFloat in [4.1, 2, 1.01, 1, 0.99, 0, 1.01, 2, 4, 4.01, 3, 1] {
            await frame(stack, dock)
        }
    }
    await frame(0, 420)
    await frame(-454, 0)
    let beforeRaw = rawUpdates, beforeBounded = boundedUpdates
    for i in 455...2048 { await frame(-CGFloat(i), 0) }
    for i in (454...2047).reversed() { await frame(-CGFloat(i), 0) }
    let deepRaw = rawUpdates - beforeRaw
    let deepBounded = boundedUpdates - beforeBounded
    check(deepRaw == 3188 && deepBounded == 0, "deep-scroll preference change count")
    for y: CGFloat in [453, 427, 420, 419, 416, 415, 140, 1, 0, -68, 0] {
        await frame(-y, max(0, 420 - y))
    }
    print("PASS \(samples) scroll samples, \(floors) floors. Stack preference changes \(rawUpdates) -> \(boundedUpdates), deep scroll \(deepRaw) -> \(deepBounded).")
}

await testGeometry()
"""
subprocess.run(["swift", "-"], input=swift, text=True, check=True)
