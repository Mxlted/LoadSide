import SwiftUI

/// A stack of plates, drawn at the destination scale. The small mark omits the
/// construction lines and edges that would disappear in the navigation bar.
struct ArchiveMark: View {
    var detailed = false

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 100
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.scaleBy(x: scale, y: scale)

            func polygon(_ vertices: [CGPoint]) -> Path {
                Path { path in
                    path.addLines(vertices)
                    path.closeSubpath()
                }
            }
            func plate(_ y: CGFloat) -> Path {
                polygon([CGPoint(x: 0, y: y - 21), CGPoint(x: 45, y: y), CGPoint(x: 0, y: y + 21), CGPoint(x: -45, y: y)])
            }
            let outline = StrokeStyle(lineWidth: detailed ? 1.6 : 3, lineCap: .round, lineJoin: .round)
            if detailed {
                var shadow = context
                shadow.translateBy(x: 5, y: 6)
                shadow.fill(plate(22), with: .color(Palette.ink.opacity(0.10)))
                let guides = Path { path in
                    for x in [-45.0, 45.0] {
                        path.move(to: CGPoint(x: x, y: -35))
                        path.addLine(to: CGPoint(x: x, y: 33))
                    }
                }
                context.stroke(guides, with: .color(Palette.muted.opacity(0.6)), style: StrokeStyle(lineWidth: 1, dash: [2, 3]))
            }
            for y: CGFloat in [22, 2, -19] {
                let color = y < 0 ? Palette.pigment : y == 2 && detailed ? Palette.surface : Palette.ink
                if detailed {
                    let rim = polygon([
                        CGPoint(x: -45, y: y), CGPoint(x: 45, y: y), CGPoint(x: 45, y: y + 5),
                        CGPoint(x: 0, y: y + 26), CGPoint(x: -45, y: y + 5)
                    ])
                    context.fill(rim, with: .color(y < 0 ? Palette.accent : Palette.edge))
                    context.stroke(rim, with: .color(Palette.ink), style: outline)
                } else if y < 22 {
                    context.stroke(plate(y), with: .color(Palette.background), style: StrokeStyle(lineWidth: 12, lineJoin: .round))
                }
                context.fill(plate(y), with: .color(color))
                context.stroke(plate(y), with: .color(detailed ? Palette.ink : color), style: outline)
            }
            if detailed {
                let arrow = Path { path in
                    path.move(to: CGPoint(x: 12, y: -25))
                    path.addLine(to: CGPoint(x: -12, y: -14))
                    path.move(to: CGPoint(x: -12, y: -23))
                    path.addLine(to: CGPoint(x: -12, y: -14))
                    path.addLine(to: CGPoint(x: 6, y: -14))
                }
                context.stroke(arrow, with: .color(.white), style: StrokeStyle(lineWidth: 4.4, lineCap: .round, lineJoin: .round))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// Registration marks define the drop target even without a color change.
struct DropSurface: View {
    let targeted: Bool
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            var dots = Path()
            for x in stride(from: center.x.truncatingRemainder(dividingBy: 15), to: size.width, by: 15) {
                for y in stride(from: center.y.truncatingRemainder(dividingBy: 15), to: size.height, by: 15) {
                    dots.addEllipse(in: CGRect(x: x, y: y, width: 1.5, height: 1.5))
                }
            }
            context.fill(
                dots,
                with: .radialGradient(
                    Gradient(colors: [.clear, Palette.muted.opacity(0.24)]), center: center,
                    startRadius: 65, endRadius: max(140, size.width / 2)))
            var marks = Path()
            for x in [CGFloat(14), size.width - 14] {
                for y in [CGFloat(14), size.height - 14] {
                    marks.move(to: CGPoint(x: x + (x == 14 ? 10 : -10), y: y))
                    marks.addLine(to: CGPoint(x: x, y: y))
                    marks.addLine(to: CGPoint(x: x, y: y + (y == 14 ? 10 : -10)))
                }
            }
            context.stroke(marks, with: .color(targeted ? Palette.accent : Palette.muted.opacity(0.64)), lineWidth: 1.4)
        }
        .background(targeted ? Palette.pigment.opacity(0.10) : Palette.paper.opacity(0.64))
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(
                targeted ? Palette.accent : contrast == .increased ? Palette.ink : Palette.edge,
                lineWidth: targeted ? 2 : 1)
        )
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct ArchiveFileIcon: View {
    var body: some View {
        ZStack(alignment: .bottom) {
            Image(systemName: "doc").font(.system(size: 40, weight: .light)).foregroundStyle(Palette.muted)
            Text("IPA").font(.system(size: 10, weight: .bold, design: .monospaced)).tracking(0.8)
                .foregroundStyle(Palette.onAccent).padding(.horizontal, 5).padding(.vertical, 2)
                .background(Palette.accent, in: RoundedRectangle(cornerRadius: 3))
                .offset(x: -4, y: -5)
        }.frame(width: 42).accessibilityHidden(true)
    }
}
