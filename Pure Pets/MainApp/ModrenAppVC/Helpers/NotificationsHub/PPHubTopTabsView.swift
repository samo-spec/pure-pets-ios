//
//  PPHubTopTabsView.swift
//  Pure Pets
//

import SwiftUI
import UIKit

struct PPHubTopTabItem: Identifiable, Equatable {
    let id: Int
    let title: String
    let systemImage: String
}

struct PPHubTopTabsView: View {
    let items: [PPHubTopTabItem]
    let selectedIndex: Int
    let availableWidth: CGFloat
    let onSelect: (Int) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .callout) private var labelSize: CGFloat = 16
    @Namespace private var selectionNamespace

    var body: some View {
        let font = PPHubTypography.headerFont(labelSize)
        let innerWidth = availableWidth - 2 * PPHubMetrics.trackPadding
        let columnWidth = innerWidth / CGFloat(max(items.count, 1))
        // Keep equal targets. Drop symbols together before moving to stacked labels.
        let longest = items.map { PPHubTypography.width(of: $0.title, font: font) }.max() ?? 0
        let labelWidth = longest + 2 * PPSpace.xs
        let iconWidth = PPHubMetrics.symbolSize + PPHubMetrics.segmentContentSpacing
        let stacked = columnWidth < max(PPHubMetrics.touchTargetMin, labelWidth)
        let showsIcons = columnWidth >= labelWidth + iconWidth

        Group {
            if stacked {
                VStack(spacing: PPSpace.xxs) {
                    segments(font: font, showsIcons: false)
                }
            } else {
                HStack(spacing: 0) {
                    segments(font: font, showsIcons: showsIcons)
                }
            }
        }
        .padding(PPHubMetrics.trackPadding)
        .background(
            Color.ppTextPrimary.opacity(colorScheme == .dark ? 0.13 : 0.06),
            in: RoundedRectangle(cornerRadius: PPCorner.small + PPHubMetrics.trackPadding,
                                 style: .continuous)
        )
        .animation(reduceMotion ? nil : .easeInOut(duration: PPHubMetrics.selectionDuration),
                   value: selectedIndex)
        .accessibilityElement(children: .contain)
    }

    private func segments(font: UIFont, showsIcons: Bool) -> some View {
        ForEach(items) { item in
            let selected = item.id == selectedIndex
            Button {
                guard !selected else { return }
                onSelect(item.id)
            } label: {
                segmentLabel(item, font: font, selected: selected, showsIcons: showsIcons)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("notificationsHub.tab.\(item.id)")
            .accessibilityLabel(item.title)
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        }
    }

    private func segmentLabel(_ item: PPHubTopTabItem, font: UIFont,
                              selected: Bool, showsIcons: Bool) -> some View {
        HStack(spacing: PPHubMetrics.segmentContentSpacing) {
            if showsIcons {
                Image(systemName: item.systemImage)
                    .resizable()
                    .scaledToFit()
                    .frame(width: PPHubMetrics.symbolSize, height: PPHubMetrics.symbolSize)
                    .foregroundStyle(selected ? Color.ppAccentText : Color.ppTextSecondary)
                    .accessibilityHidden(true)
            }
            Text(item.title)
                .font(Font(font))
                .foregroundStyle(selected ? Color.ppTextPrimary : Color.ppTextSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(PPSpace.xs)
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: PPHubMetrics.touchTargetMin)
        .background {
            if selected {
                selection(outlined: !showsIcons || differentiateWithoutColor || contrast == .increased)
            }
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func selection(outlined: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: PPCorner.small, style: .continuous)
        let fill = colorScheme == .dark ? Color.ppTextPrimary.opacity(0.10) : Color.ppSurface
        let backing = shape.fill(fill)
            .shadow(color: .black.opacity(0.08), radius: 2, y: 1)
            .overlay {
                if outlined {
                    shape.strokeBorder(Color.ppTextPrimary, lineWidth: 1.5)
                }
            }
            .accessibilityHidden(true)
            .allowsHitTesting(false)

        if reduceMotion {
            backing
        } else {
            backing.matchedGeometryEffect(id: "notificationsHub.selectedTab", in: selectionNamespace)
        }
    }
}
