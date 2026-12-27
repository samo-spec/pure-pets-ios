//
//  PPRootAvatarView.swift
//  PurePetsSwiftUIRefactor
//
//  Created for PurePets Platform SwiftUI Root Architecture.
//

import SwiftUI
import UIKit

/// Menu tab symbol for guests and profile avatar for signed-in users.
public struct PPRootAvatarView: View {
    public let sessionState: PPRootSessionState
    public let isSelected: Bool
    
    public init(sessionState: PPRootSessionState, isSelected: Bool) {
        self.sessionState = sessionState
        self.isSelected = isSelected
    }
    
    public var body: some View {
        ZStack {
            if sessionState.isGuest {
                Image(systemName: isSelected ? "line.3.horizontal.circle.fill" : "line.3.horizontal.circle")
                    .font(.system(size: 22, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? Color.ppAccentText : Color.ppTextSecondary)
                    .frame(width: 32, height: 32)
            } else {
                loggedInAvatar
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(sessionState.effectiveDisplayName)
    }

    private var loggedInAvatar: some View {
        let avatarSize: CGFloat = isSelected ? 26.0 : 24.0
        let ringWidth: CGFloat = isSelected ? 2.0 : 1.0

        return AppRemoteImage(
            url: sessionState.userImageUrl,
            displaySize: CGSize(width: avatarSize, height: avatarSize),
            contentMode: .fill,
            showsRetryAction: false
        ) {
            avatarPlaceholder
        } failurePlaceholder: {
            avatarPlaceholder
        }
        .frame(width: avatarSize, height: avatarSize)
        .clipShape(Circle())
        .overlay {
            Circle().strokeBorder(
                isSelected
                    ? Color.ppAccentText
                    : Color.ppTextSecondary.opacity(0.32),
                lineWidth: ringWidth
            )
        }
        .frame(width: 32, height: 32)
    }

    private var avatarPlaceholder: some View {
        Image("UserAvatarBerryMini").resizable().scaledToFill()
    }
}
