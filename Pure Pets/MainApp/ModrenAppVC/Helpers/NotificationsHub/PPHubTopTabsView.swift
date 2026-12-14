//  PPHubTopTabsView.swift
//  Pure Pets
//
//  Communication rail: one semantic selection marker, no outer card or glow.
//  The hub model remains the sole selection and navigation owner.
import SwiftUI

struct PPHubTopTabItem: Identifiable, Equatable {
    let id: Int
    let title: String
    let systemImage: String
}

struct PPHubTopTabsView: View {
    let items: [PPHubTopTabItem]
    let selectedIndex: Int
    let onSelect: (Int) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selectionNamespace

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: PPSpace.xs) {
                    ForEach(items) { item in
                        segment(for: item, expanded: true)
                    }
                }
            } else {
                HStack(alignment: .bottom, spacing: PPSpace.sm) {
                    ForEach(items) { item in
                        segment(for: item, expanded: false)
                    }
                }
            }
        }
        .overlay(alignment: .bottom) {
            if !dynamicTypeSize.isAccessibilitySize {
                Rectangle()
                    .fill(Color.ppBorder)
                    .frame(height: 1)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .zIndex(-1)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func segment(for item: PPHubTopTabItem, expanded: Bool) -> some View {
        let isSelected = item.id == selectedIndex
        return Button {
            guard !isSelected else { return }
            onSelect(item.id)
        } label: {
            if expanded {
                HStack(spacing: PPSpace.md) {
                    icon(for: item, selected: isSelected)
                    title(for: item, selected: isSelected)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Color.ppAccentText)
                            .accessibilityHidden(true)
                    }
                }
                .padding(.horizontal, PPSpace.sm)
                .padding(.vertical, PPSpace.sm)
                .frame(minHeight: PPHubMetrics.touchTargetMin)
                .background(isSelected ? Color.ppPrimary.opacity(0.08) : Color.clear,
                            in: RoundedRectangle(cornerRadius: PPCorner.small))
                .contentShape(Rectangle())
            } else {
                VStack(spacing: PPSpace.xs) {
                    icon(for: item, selected: isSelected)
                    title(for: item, selected: isSelected)
                        .multilineTextAlignment(.center)
                    Group {
                        if isSelected && !reduceMotion {
                            Capsule()
                                .fill(Color.ppAccentText)
                                .frame(width: 28, height: 3)
                                .matchedGeometryEffect(id: "notificationsHub.selectedTab", in: selectionNamespace)
                        } else {
                            Capsule()
                                .fill(isSelected ? Color.ppAccentText : Color.clear)
                                .frame(width: 28, height: 3)
                        }
                    }
                    .accessibilityHidden(true)
                }
                .padding(.top, PPSpace.sm)
                .frame(maxWidth: .infinity, minHeight: PPHubMetrics.touchTargetMin)
                .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("notificationsHub.tab.\(item.id)")
        .accessibilityLabel(item.title)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private func icon(for item: PPHubTopTabItem, selected: Bool) -> some View {
        Image(systemName: item.systemImage)
            .font(.body.weight(selected ? .semibold : .regular))
            .foregroundStyle(selected ? Color.ppAccentText : Color.ppTextSecondary)
            .accessibilityHidden(true)
    }

    private func title(for item: PPHubTopTabItem, selected: Bool) -> some View {
        Text(item.title)
            .font(PPHubTypography.segmentTitle())
            .foregroundStyle(selected ? Color.ppAccentText : Color.ppTextSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
