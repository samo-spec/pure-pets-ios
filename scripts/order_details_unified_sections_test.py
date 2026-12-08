#!/usr/bin/env python3
"""Static regression contract for the unified Order Details section cards."""
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
VIEWS = ROOT / "Pure Pets/MainApp/PAYMENTS/CartAndOrdersFiles/PPOrderDetailsMissionControlViews.swift"
EN = ROOT / "Pure Pets/en.lproj/Localizable.strings"
AR = ROOT / "Pure Pets/ar.lproj/Localizable.strings"

source = VIEWS.read_text(encoding="utf-8")
en = EN.read_text(encoding="utf-8")
ar = AR.read_text(encoding="utf-8")

def section(start, end):
    a = source.index(start)
    b = source.index(end, a)
    return source[a:b]

section_component = section("struct PPOrderMissionSection<Content: View>: View {", "struct PPOrderMissionTimelineRow: View {")
assert ".accessibilityAddTraits(.isHeader)" in section_component

layout = section("private var adaptiveMissionLayout: some View {", "private var hero: some View {")
assert layout.count("deliveryWorkspaceSection") == 2
assert layout.count("fulfillmentAndItemsSection") == 2
assert layout.count("timelineSection") == 2
assert layout.count("financialSection") == 2
assert "courierInfoCard" not in layout
assert "destinationSection" not in layout
assert "manifestSection" not in layout
assert "fulfillmentSection" not in layout
assert layout.index("deliveryWorkspaceSection") < layout.index("timelineSection")
assert layout.index("fulfillmentAndItemsSection") < layout.index("financialSection")

delivery = section("private var deliveryWorkspaceSection: some View {", "private func copyDeliveryOtp()")
assert delivery.count("PPOrderMissionSection(") == 1
assert "order_mission_delivery_group_eyebrow" in delivery
assert "order_mission_delivery_group_title" in delivery
assert "if store.state.hasCourierInfo" in delivery
assert "courierInfoContent" in delivery
assert "destinationContent" in delivery
assert "Divider().overlay(Color.ppSeparator)" in delivery

courier = section("private var courierInfoContent: some View {", "private var deliveryWorkspaceSection: some View {")
courier_header = section("private var courierHeader: some View {", "private var courierCompanyLine: String {")
assert "if dynamicTypeSize.isAccessibilitySize" in courier_header
courier_call = section("private var courierCallButton: some View {", "private var courierHeader: some View {")
assert "deliveryDriverPhone" in courier_call
assert 'URL(string: "tel://\\(clean)")' in courier_call
assert ".frame(minHeight: 44)" in courier_call
assert "deliveryDriverName" in courier
assert "deliveryCompanyName" in courier
courier_title = section("private var courierTitleBlock: some View {", "private var courierCallButton: some View {")
assert ".accessibilityAddTraits(.isHeader)" in courier_title
company_line = section("private var courierCompanyLine: String {", "private var courierInfoContent: some View {")
assert "order_courier_company_line" in company_line
assert "Text(courierCompanyLine)" in courier
assert "if reduceMotion" in source
assert ".accessibilityLabel(action.v6Title)" in source
assert "PPOrderMissionGlassCard" not in courier

combined = section("private var fulfillmentAndItemsSection: some View {", "private var financialSection: some View {")
assert combined.count("PPOrderMissionSection(") == 1
assert "fulfillmentContent" in combined
assert "manifestContent" in combined
assert "order_mission_fulfillment_group_eyebrow" in combined
assert "order_mission_fulfillment_group_title" in combined

fulfillment = section("@ViewBuilder\n    private var fulfillmentContent: some View {", "private var manifestContent: some View {")
assert "fulfillmentSummary" in fulfillment
assert "fulfillmentLoading" in fulfillment
assert "fulfillmentErrorMessage" in fulfillment
assert "isPartial" in fulfillment
assert "ForEach(store.state.fulfillments)" in fulfillment
assert "store.activeSheet = .fulfillment(fulfillment)" in fulfillment
assert "fulfillments.isEmpty" in fulfillment
assert "fulfillment_not_available" in fulfillment

manifest = section("private var manifestContent: some View {", "private var financialSection: some View {")
assert "order_items_section_title" in manifest
assert "store.state.items.isEmpty" in manifest
assert "ForEach(store.state.items)" in manifest
assert "store.openItem(item)" in manifest
assert ".disabled(!item.canOpen)" in manifest
assert "PPOrderMissionItemRow" in manifest
assert "order_details_no_items" in manifest

destination = section("private struct PPOrderMissionDestinationCard: View {", "@available(iOS 17.0, *)\nprivate struct PPOrderMissionMap")
for token in [
 "state.destinationRecipient","state.hasCoordinate","state.addressEditable",
 "state.addressEditChecking","state.addressEditRetryable","state.isDeliveryStarted",
 "hasPendingChange","changeAddress","openMap","retryEligibility",
 "order.destination.verifyChange","order.destination.changeDisabled",
 "order.destination.retry","order.destination.openMaps"
]:
    assert token in destination, token
assert ".modifier(PPOrderMissionGlassCard" not in destination
assert ".clipShape(" in destination

item_row = section("private struct PPOrderMissionItemRow: View {", "private struct PPOrderMissionKeyValue: View {")
assert "@Environment(\\.dynamicTypeSize)" in item_row
assert "dynamicTypeSize.isAccessibilitySize ? nil : 2" in item_row
assert "dynamicTypeSize.isAccessibilitySize ? nil : 1" in item_row
assert "AppRemoteImage" in item_row
assert "item.lineTotalText" in item_row

summary = section("private struct PPOrderMissionFulfillmentSummaryView: View {", "struct PPOrderMissionFulfillmentRow: View {")
assert "@Environment(\\.dynamicTypeSize)" in summary
assert "dynamicTypeSize.isAccessibilitySize ? nil : 2" in summary

fulfillment_row = section("struct PPOrderMissionFulfillmentRow: View {", "private struct PPOrderMissionRequestPreview: View {")
assert "@Environment(\\.dynamicTypeSize)" in fulfillment_row
assert "dynamicTypeSize.isAccessibilitySize ? nil : 2" in fulfillment_row

keys = [
 "order_mission_delivery_group_eyebrow",
 "order_mission_delivery_group_title",
 "order_mission_fulfillment_group_eyebrow",
 "order_mission_fulfillment_group_title",
 "order_courier_company_line"
]
for key in keys:
    assert len(re.findall(r'^"' + re.escape(key) + r'"\s*=', en, re.M)) == 1, ("en", key)
    assert len(re.findall(r'^"' + re.escape(key) + r'"\s*=', ar, re.M)) == 1, ("ar", key)

for obsolete in ["courierInfoCard","destinationSection","manifestSection","fulfillmentSection"]:
    assert obsolete not in source, obsolete

diff = subprocess.check_output(["git","-C",str(ROOT),"diff","--name-only"],text=True).splitlines()
for forbidden in [
 "Pure Pets/MainApp/PAYMENTS/CartAndOrdersFiles/PPOrderDetailsMissionControlStore.swift",
 "Pure Pets/MainApp/PAYMENTS/CartAndOrdersFiles/PPOrderDetailsMissionControlModels.swift",
 "Pure Pets/MainApp/PAYMENTS/CartAndOrdersFiles/PPOrderDetailsMissionControlBridge.m",
 "Pure Pets/MainApp/PAYMENTS/CartAndOrdersFiles/PPOrderDetailsMissionControlViewController.swift",
 "Pure Pets/MainApp/PAYMENTS/CartAndOrdersFiles/PPOrderDetailsRouter.m"
]:
    assert forbidden not in diff, ("out-of-scope source changed", forbidden)

print("PASS: two unified section surfaces, preserved source-owned actions/states, bilingual copy and AX5 text reflow")
