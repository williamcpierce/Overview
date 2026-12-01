/*
 Overlay/Views/EditIndicatorOverlay.swift
 Overview

 Created by William Pierce on 1/13/25.

 Renders a visual indicator when edit mode is enabled for preview windows.
*/

import Defaults
import SwiftUI

struct EditIndicatorOverlay: View {
    // Public Properties
    let isEditModeEnabled: Bool

    // Overlay Settings
    @Default(.focusBorderColor) private var focusBorderColor

    var body: some View {
        Group {
            if isEditModeEnabled {
                VStack {
                    Spacer()
                    indicator
                }
            }
        }
    }

    // MARK: - Private Views

    private var indicator: some View {
        HStack {
            Spacer()
            triangle
                .offset(x: 0.5)
        }
    }

    /// The symbol only exists from macOS 14, so earlier versions draw the shape.
    @ViewBuilder private var triangle: some View {
        if #available(macOS 14.0, *) {
            Image(systemName: "righttriangle.fill")
                .font(.caption)
                .foregroundColor(focusBorderColor)
        } else {
            CornerTriangle()
                .fill(focusBorderColor)
                .frame(width: 9, height: 9)
        }
    }
}

/// A right triangle filling the bottom right half of its frame.
struct CornerTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
