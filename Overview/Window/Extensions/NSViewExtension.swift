/*
 Window/Extensions/NSViewExtension.swift
 Overview

 Finding a view's ancestor of a given type.
*/

import AppKit

extension NSView {
    func ancestorOrSelf<T>(ofType type: T.Type) -> T? {
        if let self = self as? T {
            return self
        }
        return superview?.ancestorOrSelf(ofType: type)
    }
}
