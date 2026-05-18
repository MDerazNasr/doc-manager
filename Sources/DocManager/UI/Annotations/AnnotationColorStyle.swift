import SwiftUI
import AppKit

extension AnnotationColor {
    var swatchColor: Color {
        switch self {
        case .yellow:
            Color.yellow.opacity(0.85)
        case .green:
            Color.green.opacity(0.75)
        case .blue:
            Color.blue.opacity(0.75)
        case .pink:
            Color.pink.opacity(0.75)
        case .graphite:
            Color.gray.opacity(0.85)
        }
    }

    var nsColor: NSColor {
        switch self {
        case .yellow:
            .systemYellow
        case .green:
            .systemGreen
        case .blue:
            .systemBlue
        case .pink:
            .systemPink
        case .graphite:
            .systemGray
        }
    }
}

extension AnnotationKind {
    var symbolName: String {
        switch self {
        case .highlight:
            "highlighter"
        case .underline:
            "underline"
        case .strikethrough:
            "strikethrough"
        case .comment:
            "text.bubble"
        }
    }
}
