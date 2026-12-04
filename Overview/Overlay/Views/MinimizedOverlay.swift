/*
 Overlay/Views/MinimizedOverlay.swift
 Overview

 Says that a preview's window is minimized, since its picture then stands
 still. Clicking the preview restores the window.
*/

import SwiftUI

struct MinimizedOverlay: View {
    // Public Properties
    let isMinimized: Bool

    var body: some View {
        if isMinimized {
            Text("Minimized")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.primary)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(.regularMaterial, in: Capsule())
                .allowsHitTesting(false)
        }
    }
}
