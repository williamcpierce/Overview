/*
 Overlay/Views/SourceIconOverlay.swift
 Overview

 Shows the source application's icon in a corner away from the title.
*/

import Defaults
import SwiftUI

struct SourceIconOverlay: View {
    let processID: pid_t?

    @Default(.sourceIconEnabled) private var sourceIconEnabled
    @Default(.sourceTitleLocation) private var isTitleAtTop

    var body: some View {
        GeometryReader { preview in
            if sourceIconEnabled, let processID,
                let icon = NSRunningApplication(processIdentifier: processID)?.icon
            {
                let side = min(32, preview.size.height / 3)
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: side, height: side)
                    .padding(6)
                    .frame(
                        maxWidth: .infinity, maxHeight: .infinity,
                        alignment: isTitleAtTop ? .bottomTrailing : .topTrailing)
            }
        }
        .allowsHitTesting(false)
    }
}
