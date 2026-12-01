/*
 Capture/Capture.swift
 Overview

 Draws a capture's frames. Frames go straight to the view's layer rather than
 through SwiftUI, which would otherwise rebuild the preview for every frame.
*/

import Combine
import SwiftUI

struct Capture: NSViewRepresentable {
    // Dependencies
    let captureCoordinator: CaptureCoordinator

    func makeNSView(context: Context) -> CaptureView {
        let view = CaptureView()
        view.show(captureCoordinator.capturedFrame)
        view.subscribe(to: captureCoordinator.frames)
        return view
    }

    func updateNSView(_ nsView: CaptureView, context: Context) {}

    static func dismantleNSView(_ nsView: CaptureView, coordinator: ()) {
        nsView.unsubscribe()
    }
}

/// A layer-backed view whose layer shows the latest frame's surface, stretched to
/// fill the view.
final class CaptureView: NSView {
    // Private State
    private var surface: IOSurface?
    private var subscription: AnyCancellable?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var wantsUpdateLayer: Bool { true }

    /// Puts the surface back whenever AppKit redraws the view.
    override func updateLayer() {
        layer?.contents = surface
    }

    func subscribe(to frames: some Publisher<CapturedFrame?, Never>) {
        subscription = frames.sink { [weak self] frame in self?.show(frame) }
    }

    func unsubscribe() {
        subscription = nil
    }

    func show(_ frame: CapturedFrame?) {
        surface = frame?.surface

        // Without this, each new surface fades in over the last.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.contents = surface
        if let scale = frame?.contentScale {
            layer?.contentsScale = scale
        }
        CATransaction.commit()
    }
}
