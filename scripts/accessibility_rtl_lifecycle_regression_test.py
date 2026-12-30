#!/usr/bin/env python3
"""
Pure Pets iOS Commerce — Phase 13 Accessibility + Arabic/RTL + Apple Interaction Test Suite

Comprehensive contract & source verification across all consumer iOS commerce surfaces:
1. Dynamic Type & Font Scaling Across Commerce Surfaces.
2. VoiceOver Announcements, Elements, Traits, Hints & Cohesion.
3. Minimum Interactive Touch Targets (>= 44pt).
4. Arabic RTL Layout, Leading/Trailing Anchors, Semantic Content & Chevron Mirroring.
5. Reduce Motion & Low-Power Accessibility Compliance.
6. Reduce Transparency & High Contrast Adaptation.
7. Localization Integrity (Arabic Primary RTL & English Secondary LTR).
"""

import os
import re
import sys
from pathlib import Path

IOS_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "Pure Pets"))

def check_file_patterns(rel_path, patterns, desc):
    abs_path = os.path.join(IOS_ROOT, rel_path)
    if not os.path.exists(abs_path):
        return False, f"Missing file: {rel_path}"
    with open(abs_path, "r", encoding="utf-8") as f:
        content = f.read()
    for p in patterns:
        if not re.search(p, content):
            return False, f"Pattern not found in {rel_path}: {p}"
    return True, desc

def check_no_patterns(rel_path, patterns, desc):
    abs_path = os.path.join(IOS_ROOT, rel_path)
    if not os.path.exists(abs_path):
        return False, f"Missing file: {rel_path}"
    with open(abs_path, "r", encoding="utf-8") as f:
        content = f.read()
    for p in patterns:
        match = re.search(p, content)
        if match:
            return False, f"Forbidden pattern found in {rel_path}: {p} -> {match.group(0)}"
    return True, desc

def verify_string_key(key, ar_path, en_path):
    with open(ar_path, "r", encoding="utf-8") as f:
        ar_content = f.read()
    with open(en_path, "r", encoding="utf-8") as f:
        en_content = f.read()
    ar_match = re.search(rf'"{re.escape(key)}"\s*=\s*"([^"]+)";', ar_content)
    en_match = re.search(rf'"{re.escape(key)}"\s*=\s*"([^"]+)";', en_content)
    if not ar_match or not en_match:
        return False, f"Key '{key}' missing or empty (ar: {bool(ar_match)}, en: {bool(en_match)})"
    return True, f"Key '{key}' -> ar: '{ar_match.group(1)}', en: '{en_match.group(1)}'"

def check_cart_reflow():
    """Trace each output axis to its selected accessibility and width branches."""
    path = os.path.join(IOS_ROOT, "MainApp/PAYMENTS/CartAndOrdersFiles/PPCartTableCell.m")
    with open(path, encoding="utf-8") as f:
        source = f.read()
    start = re.search(r"-\s*\(void\)pp_updateLayoutForWidth:[^{]*\{", source)
    if not start:
        return False, "Missing cart width layout method"
    layout = source[start.end():].split("\n}", 1)[0]
    if "UIFontMetrics metricsForTextStyle" not in source:
        return False, "Cart text must use Dynamic Type"
    if not re.search(r"BOOL\s+accessibility\s*=\s*UIContentSizeCategoryIsAccessibilityCategory\("
                     r"self\.traitCollection\.preferredContentSizeCategory\)", layout):
        return False, "Cart must consult the current preferred content size"
    assignments = dict(re.findall(r"(?:BOOL|UILayoutConstraintAxis)\s+(\w+)\s*=\s*([^;]+);", layout))
    for row in ("identityRow", "bottomRow", "savedActionsRow"):
        match = re.search(rf"self\.{row}\.axis\s*=(?!=)\s*([^;]+);", layout)
        if not match:
            return False, f"{row} never receives an axis"
        expression = match.group(1).strip()
        selection = assignments.get(expression, expression)
        parts = re.fullmatch(r"(.+?)\s*\?\s*UILayoutConstraintAxisVertical\s*:\s*"
                             r"UILayoutConstraintAxisHorizontal\s*", selection, re.S)
        if not parts:
            return False, f"{row} must stack vertically and restore horizontal layout"
        condition = parts.group(1).strip()
        condition = assignments.get(condition, condition)
        if not re.search(r"^\(?\s*accessibility\s*\|\|", condition) or "available <" not in condition:
            return False, f"{row} must reflow for accessibility sizes and constrained widths"
    if not re.search(r"inlineSavedActions\s*=\s*self\.savedForLaterMode\s*&&\s*!verticalIdentity", layout):
        return False, "Inline saved actions must leave the identity row when it stacks"
    return True, "Cart identity, footer and saved actions reflow at large type and narrow widths"


def check_order_marker_contrast():
    """Use production tokens. Native trait resolution is covered separately by XCTest."""
    root = Path(IOS_ROOT)
    cart = root / "MainApp/PAYMENTS/CartAndOrdersFiles"
    header = (cart / "PPOrderStatusAppearance.h").read_text()
    view = (cart / "PPOrderDetailsMissionControlViews.swift").read_text()
    palette = (root / "DesignFiles/PP/PPStyles/PurePets-DesignSystem.swift").read_text()
    marker = view.partition("private func marker(stage:")[2].split("private struct PPOrderStatusPulse", 1)[0]
    if ("PPOrderStatusMarkerColorForKey(state.statusKey)" not in marker or
            "Circle().fill(markerFill)" not in marker or ".foregroundStyle(Color.ppForeground)" not in marker):
        return False, "Missing semantic marker fill or ppForeground glyph"
    if not re.search(r"static var ppForeground: UIColor\s*\{\s*ppSurface\s*\}", palette):
        return False, "Check the foreground token before evaluating contrast"
    surfaces = re.findall(r'static let surface\s*=\s*"([0-9a-fA-F]{6})"', palette)
    colors = header.partition("PPOrderStatusAccentColorForPhase(")[2].split("PPOrderStatusShineColorForPhase(")[0]
    accents = {phase: (light, dark) for phase, light, dark in re.findall(
        r"case PPOrderStatusVisualPhase(\w+):\s*return PPOrderStatusDynamicColor\(0x([0-9A-F]{6}), 0x([0-9A-F]{6})\)", colors)}
    overrides = header.partition("PPOrderStatusMarkerColorForKey(")[2].split("PPOrderStatusShineColorForKey(")[0]
    pairs = re.findall(r"PPOrderStatusHexColor\(increase\s*\?\s*0x([0-9A-F]{6})\s*:\s*0x([0-9A-F]{6})", overrides)
    if len(surfaces) != 2 or len(pairs) != 2 or accents.get("Assigned") != ("AF52DE", "AF52DE"):
        return False, "Verify the marker palette and assigned violet in both appearances"
    if "UIUserInterfaceStyleDark" not in overrides or "UIAccessibilityContrastHigh" not in overrides:
        return False, "Marker must respect appearance and Increase Contrast"

    def luminance(rgb):
        components = [int(rgb[i:i + 2], 16) / 255 for i in (0, 2, 4)]
        linear = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in components]
        return sum(c * w for c, w in zip(linear, (0.2126, 0.7152, 0.0722)))

    ratios = []
    for phase, fills in (("Placed", pairs[0]), ("Delivered", pairs[1]), ("Completed", pairs[1]),
                         ("Assigned", (accents["Assigned"][0],) * 2)):
        for variant, fill in zip(("increased", "light", "dark"), (*fills, accents[phase][1])):
            background = surfaces[1 if variant == "dark" else 0]
            lo, hi = sorted((luminance(fill), luminance(background)))
            ratio = (hi + 0.05) / (lo + 0.05)
            if ratio < 3:
                return False, f"{phase} {variant} marker has only {ratio:.2f}:1 contrast"
            ratios.append(ratio)
    return True, f"Order marker foreground contrast across {len(ratios)} pairs, minimum {min(ratios):.2f}:1"


def main():
    print("\n" + "=" * 65)
    print(" Pure Pets iOS Commerce — Phase 13 Accessibility & RTL Suite")
    print("=" * 65 + "\n")

    total_tests = 0
    passed_tests = 0
    failed_tests = 0

    def run_check(fn, group_name):
        nonlocal total_tests, passed_tests, failed_tests
        total_tests += 1
        ok, msg = fn()
        if ok:
            passed_tests += 1
            print(f"  ✅ PASS: {msg}")
        else:
            failed_tests += 1
            print(f"  ❌ FAIL [{group_name}]: {msg}")

    # =========================================================================
    # Group 1: Dynamic Type & Font Scaling
    # =========================================================================
    print("[Group 1: Dynamic Type & Font Scaling Across Commerce Surfaces]")

    run_check(lambda: check_file_patterns(
        "MainApp/Accessories/AccessFiles/PPAccessoryViewerComponents.swift",
        [
            r"@Environment\(\\.dynamicTypeSize\)\s*private\s*var\s*dynamicTypeSize",
            r"dynamicTypeSize\.isAccessibilitySize"
        ],
        "PPAccessoryViewerComponents adapts to Dynamic Type with accessibility stacking"
    ), "Group 1")

    run_check(check_cart_reflow, "Group 1")

    run_check(lambda: check_file_patterns(
        "MainApp/PAYMENTS/PPPaymentsFiles/PPPaymentMethodCell.m",
        [
            r"UIFontMetrics metricsForTextStyle:UIFontTextStyleHeadline",
            r"for\s*\(UILabel\s*\*label\s*in\s*@\[self\.titleLabel,\s*self\.subtitleLabel\]\)",
            r"label\.adjustsFontForContentSizeCategory\s*=\s*YES;"
        ],
        "PPPaymentMethodCell scales fonts with UIFontMetrics and adjustsFontForContentSizeCategory"
    ), "Group 1")

    run_check(lambda: check_file_patterns(
        "MainApp/PAYMENTS/CartAndOrdersFiles/OrderItemCell.m",
        [
            r"_nameLabel\.adjustsFontForContentSizeCategory\s*=\s*YES;",
            r"_quantityLabel\.adjustsFontForContentSizeCategory\s*=\s*YES;",
            r"_priceLabel\.adjustsFontForContentSizeCategory\s*=\s*YES;"
        ],
        "OrderItemCell scales product item labels for Dynamic Type"
    ), "Group 1")

    run_check(lambda: check_file_patterns(
        "MainApp/PAYMENTS/CartAndOrdersFiles/PPOrderHistorySurfaceView.swift",
        [
            r"@Environment\(\\.dynamicTypeSize\)\s*private\s*var\s*dynamicTypeSize",
            r"accessibilitySize:\s*dynamicTypeSize\.isAccessibilitySize",
            r"\.lineLimit\(accessibilitySize\s*\?\s*nil\s*:\s*2\)"
        ],
        "PPOrderHistorySurfaceView dynamically unclamps line limits on accessibility sizes"
    ), "Group 1")

    run_check(lambda: check_file_patterns(
        "MainApp/PAYMENTS/CartAndOrdersFiles/PPOrderDetailsMissionControlViews.swift",
        [
            r"@Environment\(\\.dynamicTypeSize\)\s*private\s*var\s*dynamicTypeSize",
            r"if\s*dynamicTypeSize\.isAccessibilitySize\s*\{"
        ],
        "PPOrderDetailsMissionControlViews stacks action buttons vertically on accessibility sizes"
    ), "Group 1")

    # =========================================================================
    # Group 2: VoiceOver Announcements, Traits & Elements
    # =========================================================================
    print("\n[Group 2: VoiceOver Announcements, Traits & Cohesion]")

    run_check(lambda: check_file_patterns(
        "MainApp/Accessories/AccessFiles/PPAccessoryViewerComponents.swift",
        [
            r"\.accessibilityElement\(children:\s*\.ignore\)",
            r"\.accessibilityAddTraits\(isSelected\s*\?\s*\[\.isButton,\s*\.isSelected\]\s*:\s*\.isButton\)",
            r"case\s*\.outOfStock:",
            r"case\s*\.incompatible:"
        ],
        "PPAccessoryViewerComponents announces variant option availability and selection traits"
    ), "Group 2")

    run_check(lambda: check_file_patterns(
        "MainApp/PAYMENTS/CartAndOrdersFiles/PPCartTableCell.m",
        [
            r"self\.nameLabel\.accessibilityTraits\s*=\s*UIAccessibilityTraitStaticText;",
            r"self\.quantityLabel\.accessibilityLabel\s*=\s*kLang\(@\"a11y_cart_qty_stepper\"\);",
            r"self\.minusButton\.accessibilityLabel\s*=",
            r"self\.plusButton\.accessibilityLabel\s*=",
            r"self\.saveForLaterButton\.accessibilityLabel\s*=",
            r"self\.lineTotalLabel\.accessibilityLabel\s*=",
            r"self\.accessibilityElements\s*=\s*elements;"
        ],
        "PPCartTableCell supplies structured VoiceOver elements, values, hints, and traits"
    ), "Group 2")

    run_check(lambda: check_file_patterns(
        "MainApp/PAYMENTS/PPPaymentsFiles/PPPaymentMethodCell.m",
        [
            r"self\.isAccessibilityElement\s*=\s*YES;",
            r"self\.accessibilityTraits\s*=\s*UIAccessibilityTraitButton",
            r"\(self\.currentSelectionState\s*\?\s*UIAccessibilityTraitSelected\s*:\s*0\);",
            r"pp_updateAccessibilityText"
        ],
        "PPPaymentMethodCell exposes accessible button traits with dynamic selection state"
    ), "Group 2")

    run_check(lambda: check_file_patterns(
        "MainApp/PAYMENTS/PPPaymentsFiles/PPSelectPaymentVC.m",
        [
            r"self\.heroTitleLabel\.accessibilityTraits\s*=\s*UIAccessibilityTraitHeader;",
            r"self\.heroBackButton\s*=\s*\[PPAuthScaffoldView navigationBackButton\];"
        ],
        "PPSelectPaymentVC provides an accessible header and the shared back button"
    ), "Group 2")

    run_check(lambda: check_file_patterns(
        "MainApp/UserFiles/SignIn Files/PPAuthScaffoldView.m",
        [
            r"\+ \(UIButton \*\)navigationBackButton\s*\{[^}]*button\.accessibilityLabel\s*=\s*kLang\(@\"Back\"\);"
        ],
        "The shared back button has a localized accessibility label"
    ), "Group 2")

    run_check(lambda: check_file_patterns(
        "MainApp/PAYMENTS/CartAndOrdersFiles/PPOrderProgressTimelineRowView.m",
        [
            r"self\.isAccessibilityElement\s*=\s*YES;",
            r"self\.accessibilityTraits\s*=\s*UIAccessibilityTraitUpdatesFrequently",
            r"self\.accessibilityLabel\s*=\s*self\.titleText;",
            r"self\.accessibilityValue\s*=\s*\[valueComponents\s*componentsJoinedByString:@\",\s*\"\];",
            r"kLang\(@\"fulfillment_status_completed\"\)",
            r"kLang\(@\"fulfillment_status_unknown\"\)",
            r"kLang\(@\"fulfillment_status_failed\"\)",
            r"kLang\(@\"fulfillment_summary_pending\"\)"
        ],
        "PPOrderProgressTimelineRowView announces timeline step state, title, and timestamp as a single VoiceOver unit"
    ), "Group 2")

    run_check(lambda: check_file_patterns(
        "MainApp/PAYMENTS/CartAndOrdersFiles/PPOrderProgressTimelineView.m",
        [
            r"- \(NSArray \*\)accessibilityElements",
            r"if\s*\(index\s*<\s*self\.rowViews\.count\s*&&\s*!self\.rowViews\[index\]\.hidden\)",
            r"\[elements\s*addObject:self\.rowViews\[index\]\];"
        ],
        "PPOrderProgressTimelineView exposes visible timeline rows to VoiceOver in reading order"
    ), "Group 2")

    run_check(lambda: check_file_patterns(
        "MainApp/PAYMENTS/CartAndOrdersFiles/PPOrderStatusStepperView.m",
        [
            r"self\.isAccessibilityElement\s*=\s*YES;",
            r"self\.accessibilityTraits\s*=\s*UIAccessibilityTraitUpdatesFrequently;",
            r"self\.accessibilityLabel\s*=\s*kLang\(@\"order_status\"\);",
            r"pp_updateAccessibility"
        ],
        "PPOrderStatusStepperView announces overall progress to VoiceOver with fractional step context"
    ), "Group 2")

    run_check(lambda: check_file_patterns(
        "MainApp/PAYMENTS/CartAndOrdersFiles/OrderCell.m",
        [
            r"self\.isAccessibilityElement\s*=\s*YES;",
            r"self\.accessibilityTraits\s*=\s*UIAccessibilityTraitButton;",
            r"self\.accessibilityLabel\s*=\s*\[components\s*componentsJoinedByString:@\",\s*\"\];",
            r"self\.accessibilityHint\s*=\s*kLang\(@\"order_history_row_accessibility_hint\"\);"
        ],
        "OrderCell combines order name, quantity, price, status, and navigation hint into cohesive VoiceOver readout"
    ), "Group 2")

    run_check(lambda: check_file_patterns(
        "MainApp/PAYMENTS/CartAndOrdersFiles/OrderItemCell.m",
        [
            r"self\.accessibilityLabel\s*=\s*\[NSString\s*stringWithFormat:@\"%@,\s*%@,\s*%@\",\s*_nameLabel\.text",
            r"_itemImageView\.accessibilityElementsHidden\s*=\s*YES;"
        ],
        "OrderItemCell aggregates item text and hides decorative image from VoiceOver"
    ), "Group 2")

    run_check(lambda: check_file_patterns(
        "MainApp/PAYMENTS/CartAndOrdersFiles/PPOrderSupportComposerViewController.m",
        [
            r"self\.heroBackButton\.accessibilityLabel\s*=\s*kLang\(@\"Back\"\);",
            r"self\.submitButton\.accessibilityLabel\s*=\s*kLang\(@\"order_request_submit\"\);",
            r"self\.heroSurfaceView\.accessibilityLabel\s*="
        ],
        "PPOrderSupportComposerViewController provides accessible labels for actions and hero surface"
    ), "Group 2")

    # =========================================================================
    # Group 3: Minimum Interactive Touch Targets (>= 44pt)
    # =========================================================================
    print("\n[Group 3: Minimum Interactive Touch Targets (>= 44pt)]")

    run_check(lambda: check_file_patterns(
        "MainApp/Accessories/AccessFiles/PPAccessoryViewerComponents.swift",
        [
            r"\.frame\(minHeight:\s*44\)"
        ],
        "PPAccessoryViewerComponents enforces >= 44pt minimum height on option buttons"
    ), "Group 3")

    run_check(lambda: check_file_patterns(
        "MainApp/PAYMENTS/CartAndOrdersFiles/PPCartTableCell.m",
        [
            r"CGFloat dx = MAX\(0\.0,\s*\(48\.0\s*-\s*CGRectGetWidth\(self\.bounds\)\)\s*/\s*2\.0\);",
            r"CGFloat dy = MAX\(0\.0,\s*\(48\.0\s*-\s*CGRectGetHeight\(self\.bounds\)\)\s*/\s*2\.0\);",
            r"CGRect hitFrame = CGRectInset\(self\.bounds,\s*-dx,\s*-dy\);"
        ],
        "PPCartTableCell expands small button hit regions to 48x48pt"
    ), "Group 3")

    run_check(lambda: check_file_patterns(
        "MainApp/PAYMENTS/PPPaymentsFiles/PPPaymentMethodCell.m",
        [
            r"\[self\.iconContainerView\.widthAnchor constraintEqualToConstant:52\.0\]",
            r"\[self\.iconContainerView\.heightAnchor constraintEqualToConstant:44\.0\]"
        ],
        "PPPaymentMethodCell enforces >= 44pt dimension on touch icon container"
    ), "Group 3")

    # =========================================================================
    # Group 4: Arabic RTL Natural Alignment, Constraints & Mirroring
    # =========================================================================
    print("\n[Group 4: Arabic RTL Alignment, Layout & Directionality]")

    run_check(lambda: check_file_patterns(
        "MainApp/PAYMENTS/PPPaymentsFiles/PPPaymentMethodCell.m",
        [
            r"UIImage systemImageNamed:@\"chevron\.forward\"",
            r"self\.semanticContentAttribute\s*=\s*Language\.semanticAttributeForCurrentLanguage;",
            r"self\.titleLabel\.textAlignment\s*=\s*Language\.alignmentForCurrentLanguage;",
            r"self\.subtitleLabel\.textAlignment\s*=\s*Language\.alignmentForCurrentLanguage;"
        ],
        "PPPaymentMethodCell mirrors disclosure chevron and uses natural text alignment for RTL"
    ), "Group 4")

    run_check(lambda: check_file_patterns(
        "MainApp/PAYMENTS/CartAndOrdersFiles/OrderCell.m",
        [
            r"isRTL\s*\?\s*@\"chevron\.left\"\s*:\s*@\"chevron\.right\"",
            r"NSTextAlignment leadingAlign = isRTL \? NSTextAlignmentRight : NSTextAlignmentLeft;",
            r"UISemanticContentAttribute semanticAttr = isRTL \? UISemanticContentAttributeForceRightToLeft : UISemanticContentAttributeForceLeftToRight;"
        ],
        "OrderCell mirrors disclosure chevron and enforces proper RTL semantic attributes"
    ), "Group 4")

    run_check(lambda: check_file_patterns(
        "MainApp/PAYMENTS/CartAndOrdersFiles/PPOrderProgressTimelineView.m",
        [
            r"CGFloat trackX = \[Language isRTL\] \? \(width - 18\.0\) : 18\.0;"
        ],
        "PPOrderProgressTimelineView mirrors vertical timeline track position in RTL"
    ), "Group 4")

    run_check(lambda: check_file_patterns(
        "MainApp/PAYMENTS/CartAndOrdersFiles/PPOrderProgressTimelineRowView.m",
        [
            r"return self\.isRTL \? \(width - 18\.0\) : 18\.0;",
            r"CGFloat contentLeading = self\.isRTL \? 0\.0 : 46\.0;"
        ],
        "PPOrderProgressTimelineRowView mirrors markers and content leading margins in RTL"
    ), "Group 4")

    run_check(lambda: check_file_patterns(
        "MainApp/PAYMENTS/CartAndOrdersFiles/PPOrderStatusStepperView.m",
        [
            r"if\s*\((\[Language languageVal\] == 1|\[Language isRTL\])\)\s*\{",
            r"return MAX\(0,\s*\(NSInteger\)self\.steps\.count\s*-\s*1\s*-\s*logicalIndex\);"
        ],
        "PPOrderStatusStepperView reverses logical horizontal stepper progression for RTL"
    ), "Group 4")

    run_check(lambda: check_file_patterns(
        "MainApp/Accessories/AccessFiles/PetAccessory.m",
        [
            r"if\s*\(Language\.isRTL\)\s*\{",
            r"return\s*\[NSString\s*stringWithFormat:@\"من\s*%@\s*إلى\s*%@\""
        ],
        "PetAccessory formats price ranges with natural Arabic grammatical ordering"
    ), "Group 4")

    run_check(lambda: check_no_patterns(
        "MainApp/PAYMENTS/CartAndOrdersFiles/PPCartTableCell.m",
        [
            r"leftAnchor constraint",
            r"rightAnchor constraint"
        ],
        "PPCartTableCell uses strict leading/trailing layout constraints (zero left/right anchors)"
    ), "Group 4")

    # =========================================================================
    # Group 5: Reduce Motion & Low-Power Accessibility Compliance
    # =========================================================================
    print("\n[Group 5: Reduce Motion & Low-Power Accessibility Compliance]")

    run_check(lambda: check_file_patterns(
        "MainApp/Accessories/AccessFiles/PPAccessoryViewerComponents.swift",
        [
            r"@Environment\(\\.accessibilityReduceMotion\)\s*private\s*var\s*reduceMotion"
        ],
        "PPAccessoryViewerComponents respects Reduce Motion environment"
    ), "Group 5")

    run_check(lambda: check_file_patterns(
        "MainApp/PAYMENTS/CartAndOrdersFiles/PPCartTableCell.m",
        [
            r"if\s*\(UIAccessibilityIsReduceMotionEnabled\(\)\)\s*\{",
            r"UIAccessibilityReduceMotionStatusDidChangeNotification"
        ],
        "PPCartTableCell bypasses stepper bounce/bloom and listens to Reduce Motion status changes"
    ), "Group 5")

    run_check(lambda: check_file_patterns(
        "MainApp/PAYMENTS/PPPaymentsFiles/PPPaymentMethodCell.m",
        [
            r"!UIAccessibilityIsReduceMotionEnabled\(\)"
        ],
        "PPPaymentMethodCell gates payment selection spring animations on Reduce Motion"
    ), "Group 5")

    run_check(lambda: check_file_patterns(
        "MainApp/PAYMENTS/CartAndOrdersFiles/PPOrderProgressTimelineView.m",
        [
            r"if\s*\(animated\s*&&\s*!UIAccessibilityIsReduceMotionEnabled\(\)\)"
        ],
        "PPOrderProgressTimelineView skips transition animations when Reduce Motion is enabled"
    ), "Group 5")

    run_check(lambda: check_file_patterns(
        "MainApp/PAYMENTS/CartAndOrdersFiles/PPOrderProgressTimelineRowView.m",
        [
            r"!UIAccessibilityIsReduceMotionEnabled\(\)"
        ],
        "PPOrderProgressTimelineRowView stops continuous halo and marker pulsing under Reduce Motion"
    ), "Group 5")

    run_check(lambda: check_file_patterns(
        "MainApp/PAYMENTS/CartAndOrdersFiles/PPOrderStatusStepperView.m",
        [
            r"!UIAccessibilityIsReduceMotionEnabled\(\)"
        ],
        "PPOrderStatusStepperView deactivates stepper pulsing when Reduce Motion is active"
    ), "Group 5")

    run_check(lambda: check_file_patterns(
        "MainApp/PAYMENTS/CartAndOrdersFiles/OrderCell.m",
        [
            r"!UIAccessibilityIsReduceMotionEnabled\(\)"
        ],
        "OrderCell status pill transition respects Reduce Motion"
    ), "Group 5")

    # =========================================================================
    # Group 6: Reduce Transparency & High Contrast Adaptation
    # =========================================================================
    print("\n[Group 6: Reduce Transparency & High Contrast Adaptation]")
    run_check(check_order_marker_contrast, "Group 6")

    run_check(lambda: check_file_patterns(
        "MainApp/PAYMENTS/CartAndOrdersFiles/PPCartTableCell.m",
        [
            r"accessibilityContrast\s*==\s*UIAccessibilityContrastHigh"
        ],
        "PPCartTableCell renders heavier borders and distinct strokes for High Contrast mode"
    ), "Group 6")

    run_check(lambda: check_file_patterns(
        "MainApp/PAYMENTS/CartAndOrdersFiles/OrderDetailsViewController.m",
        [
            r"UIAccessibilityIsReduceTransparencyEnabled\(\)\s*\?\s*1\.0\s*:"
        ],
        "OrderDetailsViewController renders fully opaque card materials for Reduce Transparency"
    ), "Group 6")

    run_check(lambda: check_file_patterns(
        "MainApp/PAYMENTS/CartAndOrdersFiles/OrderItemCell.m",
        [
            r"UIAccessibilityIsReduceTransparencyEnabled\(\)\s*\?\s*1\.0\s*:"
        ],
        "OrderItemCell removes surface transparency under Reduce Transparency"
    ), "Group 6")

    run_check(lambda: check_file_patterns(
        "MainApp/PAYMENTS/CartAndOrdersFiles/PPOrderDetailsMissionControlViews.swift",
        [
            r"@Environment\(\\.accessibilityReduceTransparency\)\s*private\s*var\s*reduceTransparency"
        ],
        "PPOrderDetailsMissionControlViews adapts SwiftUI glass surfaces to Reduce Transparency"
    ), "Group 6")

    # =========================================================================
    # Group 7: Localization Integrity Across RTL & LTR
    # =========================================================================
    print("\n[Group 7: Localization Integrity Across RTL & LTR]")

    ar_strings = os.path.join(IOS_ROOT, "ar.lproj", "Localizable.strings")
    en_strings = os.path.join(IOS_ROOT, "en.lproj", "Localizable.strings")

    critical_keys = [
        "accessory_view_options_title",
        "saved_for_later",
        "cart_cell_save_for_later",
        "order_status",
        "fulfillment_status_completed",
        "order_parcels_delivered_format",
        "order_parcels_status_hint",
        "order_review_captured",
        "order_review_revised",
        "fulfillment_status_unknown",
        "fulfillment_status_failed",
        "fulfillment_summary_pending",
        "order_history_row_accessibility_hint",
        "order_request_submit",
        "payment_add_method",
        "payment_pay_now",
        "Back",
        "QuantityLabel"
    ]

    for key in critical_keys:
        run_check(lambda k=key: verify_string_key(k, ar_strings, en_strings), "Group 7")

    # =========================================================================
    # Summary
    # =========================================================================
    print("\n" + "=" * 65)
    print(f"  RESULTS: {passed_tests}/{total_tests} tests passed ({failed_tests} failures)")
    print("=" * 65 + "\n")

    if failed_tests == 0:
        print("🎉 ALL PHASE 13 ACCESSIBILITY & RTL LIFECYCLE TESTS PASSED (100% GREEN)!\n")
        return 0
    else:
        print(f"❌ {failed_tests} TESTS FAILED IN PHASE 13 SUITE.\n")
        return 1

if __name__ == "__main__":
    sys.exit(main())
