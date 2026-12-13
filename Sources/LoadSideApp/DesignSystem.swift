import AppKit
import SwiftUI

enum AppMetrics {
    static let minimumWindowSize = CGSize(width: 940, height: 610)
    static let defaultWindowSize = CGSize(width: 1100, height: 740)
    static let pagePadding: CGFloat = 30
    static let iconButtonSize: CGFloat = 30

    static func inspectorWidth(_ width: CGFloat) -> CGFloat {
        min(450, max(346, (width * 0.36).rounded()))
    }
}

/// Paper, graphite and printer's orange. Resolve colors against the hosting
/// window so the workspace, sheets and detached test windows agree.
enum Palette {
    static let background = pair(0xFCFBF8, 0x1D1D1B)
    static let paper = pair(0xF3F1EB, 0x262623)
    static let surface = pair(0xFFFFFF, 0x302F2C)
    static let field = pair(0xF6F4EF, 0x191917)
    static let ink = pair(0x252520, 0xF6F4EC)
    static let muted = pair(0x686760, 0xB9B7AE)
    static let separator = pair(0xDFDCD3, 0x41413A)
    static let edge = pair(0xC6C3B8, 0x605F56)
    static let pigment = Color(red: 0.97, green: 0.325, blue: 0.13)
    static let accent = pair(0xB8350B, 0xFF875C)
    static let onAccent = pair(0xFFFFFF, 0x271B15)
    static let warning = pair(0x8B5408, 0xF5C279)
    static let error = pair(0xAD2926, 0xFF8E85)
    static let success = pair(0x336549, 0x93CFAB)

    private static func pair(_ light: Int, _ dark: Int) -> Color {
        Color(
            nsColor: NSColor(name: nil) { appearance in
                let rgb = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
                return NSColor(
                    srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                    blue: CGFloat(rgb & 255) / 255, alpha: 1)
            })
    }
}

struct Rule: View {
    @Environment(\.colorSchemeContrast) private var contrast
    var vertical = false

    var body: some View {
        Rectangle().fill(contrast == .increased ? Palette.muted : Palette.separator)
            .frame(width: vertical ? 1 : nil, height: vertical ? nil : 1)
            .accessibilityHidden(true)
    }
}

struct ActionStyle: ButtonStyle {
    enum Kind { case primary, secondary, quiet }
    var kind: Kind = .secondary
    var large = false

    func makeBody(configuration: Configuration) -> some View {
        Face(configuration: configuration, kind: kind, large: large)
    }

    private struct Face: View {
        let configuration: ButtonStyleConfiguration
        let kind: Kind
        let large: Bool
        @State private var hovered = false
        @Environment(\.isEnabled) private var enabled
        @Environment(\.colorSchemeContrast) private var contrast

        var body: some View {
            let fill: Color =
                switch kind {
                case .primary: enabled ? Palette.accent : Palette.ink.opacity(0.09)
                case .secondary: Palette.surface
                case .quiet: .clear
                }
            let outline = contrast == .increased ? Palette.muted : kind == .secondary ? Palette.edge : .clear
            let shape = RoundedRectangle(cornerRadius: large ? 9 : 7, style: .continuous)
            configuration.label
                .font(.system(size: large ? 14 : 13, weight: large ? .semibold : .medium))
                .foregroundStyle(enabled ? (kind == .primary ? Palette.onAccent : Palette.ink) : Palette.muted)
                .padding(.horizontal, large ? 16 : kind == .quiet ? 8 : 12)
                .frame(minHeight: large ? 40 : 30)
                .background(fill, in: shape)
                .background(hovered && enabled ? Palette.ink.opacity(0.06) : .clear, in: shape)
                .overlay(shape.fill(enabled && configuration.isPressed ? .black.opacity(0.12) : .clear))
                .overlay(shape.strokeBorder(hovered && enabled && kind == .secondary ? Palette.ink : outline))
                .contentShape(shape)
                .onHover { hovered = $0 }
        }
    }
}

struct PageHeading: View {
    let title: String
    var detail: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 27, weight: .bold)).tracking(-0.7).accessibilityAddTraits(.isHeader)
            if let detail { Text(detail).helperText() }
        }
    }
}

struct SectionHeading: View {
    let title: String
    var detail: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 17, weight: .semibold)).tracking(-0.25).accessibilityAddTraits(.isHeader)
            if let detail { Text(detail).helperText() }
        }
    }
}

struct Panel<Content: View>: View {
    @Environment(\.colorSchemeContrast) private var contrast
    var padding: CGFloat = 18
    @ViewBuilder let content: Content
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.surface, in: shape)
            .overlay(shape.strokeBorder(contrast == .increased ? Palette.muted : Palette.separator))
    }
}

struct FileRow: View {
    let url: URL
    var symbol = "doc"
    var remove: (() -> Void)?
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).foregroundStyle(Palette.muted).frame(width: 20).accessibilityHidden(true)
            Text(url.lastPathComponent).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 2)
            if let remove { RemoveButton(label: "Remove \(url.lastPathComponent)", action: remove) }
        }.help(url.path)
    }
}

struct RemoveButton: View {
    let label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)).frame(width: 14)
        }
        .buttonStyle(ActionStyle(kind: .quiet)).help(label).accessibilityLabel(label)
    }
}

struct JobStatusLabel: View {
    let status: JobStatus

    private var style: (String, Color) {
        switch status {
        case .completed: ("checkmark.circle.fill", Palette.success)
        case .failed: ("xmark.octagon.fill", Palette.error)
        case .running: ("arrow.triangle.2.circlepath", Palette.accent)
        case .cancelled, .interrupted: ("stop.circle", Palette.warning)
        }
    }

    var body: some View {
        Label(status.title, systemImage: style.0)
            .font(.system(size: 12, weight: .medium)).foregroundStyle(style.1)
            .accessibilityElement(children: .combine)
    }
}

struct InlineNotice: View {
    let message: String
    var color: Color = Palette.warning
    var symbol = "exclamationmark.triangle"
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            Image(systemName: symbol).foregroundStyle(color).accessibilityHidden(true)
            Text(message).font(.system(size: 13)).lineSpacing(2).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
    }
}

struct EmptyState: View {
    let symbol: String
    let title: String
    let description: String
    var actionTitle: String?
    var action: (() -> Void)?
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 43, weight: .light))
                .foregroundStyle(Palette.accent).padding(.bottom, 8).accessibilityHidden(true)
            Text(title).font(.system(size: 20, weight: .semibold)).tracking(-0.3)
            Text(description).helperText().multilineTextAlignment(.center).frame(maxWidth: 360)
            if let actionTitle, let action {
                Button(actionTitle, action: action).buttonStyle(ActionStyle()).padding(.top, 6)
            }
        }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct MetadataRow: View {
    let label: String
    let value: String
    var monospaced = false
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label).foregroundStyle(Palette.muted).frame(width: 115, alignment: .leading)
            Text(value).font(.system(size: 13, design: monospaced ? .monospaced : .default))
                .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
        }.font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
    }
}

extension View {
    func inputField() -> some View {
        self.textFieldStyle(.plain).font(.system(size: 13)).padding(.horizontal, 10).padding(.vertical, 8)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Palette.edge).allowsHitTesting(false))
    }

    func helperText() -> some View {
        self.font(.system(size: 13)).lineSpacing(2).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
    }

    func smallLabel() -> some View {
        self.font(.system(size: 11, weight: .semibold, design: .monospaced))
            .tracking(1.1).textCase(.uppercase).foregroundStyle(Palette.muted)
    }
}

struct FullRowDisclosureStyle: DisclosureGroupStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var headerVerticalPadding: CGFloat = 8

    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.16)) { configuration.isExpanded.toggle() }
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                        .rotationEffect(.degrees(configuration.isExpanded ? 90 : 0))
                        .accessibilityHidden(true)
                    configuration.label
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, headerVerticalPadding)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(configuration.isExpanded ? "Expanded" : "Collapsed")
            .accessibilityHint("Expand or collapse section")
            if configuration.isExpanded {
                configuration.content.disclosureGroupStyle(self)
            }
        }
    }
}

struct FilterField: View {
    let prompt: String
    @Binding var text: String
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Palette.muted).accessibilityHidden(true)
            TextField(prompt, text: $text).textFieldStyle(.plain).focused($focused).accessibilityLabel(prompt)
                .onExitCommand { if text.isEmpty { focused = false } else { text = "" } }
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Palette.muted)
                }.buttonStyle(.plain).accessibilityLabel("Clear search")
            }
        }
        .font(.system(size: 13)).frame(height: 31).padding(.horizontal, 10)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 7))
        .overlay(
            RoundedRectangle(cornerRadius: 7).strokeBorder(focused ? Palette.accent : Palette.edge, lineWidth: focused ? 2 : 1)
                .allowsHitTesting(false))
    }
}
