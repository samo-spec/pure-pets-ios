//
//  PPHubTopTabsView.swift
//  Pure Pets
//

import SwiftUI
import UIKit

struct PPHubTopTabItem: Identifiable, Equatable {
    let id: Int
    let title: String
}

struct PPHubTopTabsView: View {
    let items: [PPHubTopTabItem]
    let selectedIndex: Int
    let availableWidth: CGFloat
    let onSelect: (Int) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
    @Environment(\.colorSchemeContrast) private var contrast
    @ScaledMetric(relativeTo: .callout) private var labelSize: CGFloat = 18
    @Namespace private var selectionNamespace

    var body: some View {
        let font = PPHubTypography.headerFont(labelSize)
        let columnWidth = availableWidth / CGFloat(max(items.count, 1))
        let longest = items.map { PPHubTypography.width(of: $0.title, font: font) }.max() ?? 0
        let stacked = columnWidth < max(PPHubMetrics.touchTargetMin, longest + 2 * PPSpace.xs)

        Group {
            if stacked {
                VStack(spacing: PPSpace.xxs) {
                    segments(font: font)
                }
            } else {
                HStack(spacing: 0) {
                    segments(font: font)
                }
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: PPHubMetrics.selectionDuration),
                   value: selectedIndex)
        .accessibilityElement(children: .contain)
    }

    private func segments(font: UIFont) -> some View {
        ForEach(items) { item in
            let selected = item.id == selectedIndex
            Button {
                guard !selected else { return }
                onSelect(item.id)
            } label: {
                segmentLabel(item, font: font, selected: selected)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("notificationsHub.tab.\(item.id)")
            .accessibilityLabel(item.title)
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        }
    }

    private func segmentLabel(_ item: PPHubTopTabItem, font: UIFont, selected: Bool) -> some View {
        Text(item.title)
            .font(Font(font))
            .foregroundStyle(selected ? Color.ppAccentText : Color.ppTextSecondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(PPSpace.xs)
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: PPHubMetrics.touchTargetMin)
            .overlay(alignment: .bottom) {
                if selected { selection() }
            }
            .contentShape(Rectangle())
    }

    @ViewBuilder
    private func selection() -> some View {
        let marker = Capsule()
            .fill(Color.ppAccentText)
            .frame(width: 62, height: differentiateWithoutColor || contrast == .increased ? 5 : 3)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
        if reduceMotion {
            marker
        } else {
            marker.matchedGeometryEffect(id: "notificationsHub.selectedTab", in: selectionNamespace)
        }
    }
}
