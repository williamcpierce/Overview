/*
 Settings/Components/WiggleModifier.swift
 Overview

 Created by William Pierce on 1/13/25.

 Provides an attention-getting animation for warning indicators.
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
