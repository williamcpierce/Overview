/*
 Settings/Components/WiggleModifier.swift
 Overview

 A short wiggle that draws attention to a warning symbol.
*/

import SwiftUI

struct WiggleModifier: ViewModifier {
    @State private var angle: Double = 0

    func body(content: Content) -> some View {
        content
            .rotationEffect(.degrees(angle))
            .onAppear {
                for (step, target) in [10.0, -10, 10, -10, 10, 0].enumerated() {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1 * Double(step)) {
                        withAnimation(.easeInOut(duration: 0.1)) {
                            angle = target
                        }
                    }
                }
            }
    }
}
