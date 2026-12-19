//
//  PPCartFloatingBarState.swift
//  PurePetsSwiftUIRefactor
//
//  Created for PurePets Platform SwiftUI Root Architecture.
//

import Foundation

/// Value type representing the cart summary supplied by CartManager and the current presentation owner.
public struct PPCartFloatingBarState: Equatable, Sendable {
    public var itemCount: Int
    public var totalAmount: Double
    public var isVisible: Bool
    
    public init(
        itemCount: Int = 0,
        totalAmount: Double = 0.0,
        isVisible: Bool = false
    ) {
        self.itemCount = max(0, itemCount)
        // A missing or invalid total must use the localized review prompt.
        // Keep a stable sentinel so duplicate snapshots remain equatable.
        self.totalAmount = totalAmount.isFinite && totalAmount >= 0 ? totalAmount : .infinity
        self.isVisible = isVisible
    }
}
