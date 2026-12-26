import SwiftUI

/// Top view of the mouse; each button is its own clickable area. Points are fractions of the frame.
struct MouseDrawing: View {
    @Binding var selection: Int
    let titles: [String]
    /// Colour of the active DPI stage, shown as on the real mouse.
    let light: [UInt8]
    @Environment(\.colorScheme) private var scheme
    private var shell: [Color] { scheme == .dark ? [Color(white: 0.34), Color(white: 0.20)] : [Color(white: 0.99), Color(white: 0.86)] }
    private var edge: Color { .primary.opacity(0.22) }
    private func fill(_ index: Int) -> AnyShapeStyle {
        if selection == index { return AnyShapeStyle(.tint) }
        if index < 2 { return AnyShapeStyle(Color.primary.opacity(0.03)) }
        return AnyShapeStyle(scheme == .dark ? Color(white: 0.5) : Color(white: 0.72))
    }

    private struct Outline: Shape {
        let build: @Sendable (inout Path, (Double, Double) -> CGPoint) -> Void
        func path(in r: CGRect) -> Path {
            Path { p in build(&p) { .init(x: r.minX + $0 * r.width, y: r.minY + $1 * r.height) } }
        }
    }
    private static let body = Outline { p, at in
        p.move(to: at(0.5, 0.0))
        p.addCurve(to: at(0.97, 0.20), control1: at(0.80, 0.0), control2: at(0.95, 0.05))
        p.addCurve(to: at(0.93, 0.52), control1: at(0.99, 0.32), control2: at(0.91, 0.40))
        p.addCurve(to: at(0.5, 1.0), control1: at(1.04, 0.80), control2: at(0.84, 1.0))
        p.addCurve(to: at(0.07, 0.52), control1: at(0.16, 1.0), control2: at(-0.04, 0.80))
        p.addCurve(to: at(0.03, 0.20), control1: at(0.09, 0.40), control2: at(0.01, 0.32))
        p.addCurve(to: at(0.5, 0.0), control1: at(0.05, 0.05), control2: at(0.20, 0.0))
    }
    private static let left = Outline { p, at in
        p.move(to: at(0.47, 0.015))
        p.addCurve(to: at(0.055, 0.20), control1: at(0.22, 0.015), control2: at(0.075, 0.06))
        p.addCurve(to: at(0.095, 0.42), control1: at(0.04, 0.29), control2: at(0.09, 0.35))
        p.addQuadCurve(to: at(0.47, 0.45), control: at(0.28, 0.455))
        p.closeSubpath()
    }
    private static let right = Outline { p, at in
        p.move(to: at(0.53, 0.015))
        p.addCurve(to: at(0.945, 0.20), control1: at(0.78, 0.015), control2: at(0.925, 0.06))
        p.addCurve(to: at(0.905, 0.42), control1: at(0.96, 0.29), control2: at(0.91, 0.35))
        p.addQuadCurve(to: at(0.53, 0.45), control: at(0.72, 0.455))
        p.closeSubpath()
    }
    private static let wheel = Outline { p, at in
        let a = at(0.44, 0.11), b = at(0.56, 0.30)
        p.addRoundedRect(in: .init(x: a.x, y: a.y, width: b.x - a.x, height: b.y - a.y), cornerSize: .init(width: (b.x - a.x) / 2, height: (b.x - a.x) / 2))
    }
    private static func side(_ top: Double, _ bottom: Double) -> Outline {
        Outline { p, at in
            p.move(to: at(0.065, top)); p.addLine(to: at(0.135, top + 0.012))
            p.addLine(to: at(0.125, bottom - 0.012)); p.addLine(to: at(0.045, bottom))
            p.closeSubpath()
        }
    }
    private var parts: [(Int, Outline)] { [(0, Self.left), (1, Self.right), (2, Self.wheel), (4, Self.side(0.455, 0.555)), (3, Self.side(0.565, 0.665))] }
    /// Where each label's line ends on the mouse, and the label's side and height.
    private let labels: [(button: Int, x: Double, y: Double, leading: Bool, height: Double)] = [
        (0, 0.27, 0.16, true, 0.16), (1, 0.73, 0.16, false, 0.16), (2, 0.5, 0.25, false, 0.36), (4, 0.09, 0.505, true, 0.44), (3, 0.085, 0.615, true, 0.68)]

    var body: some View {
        GeometryReader { geo in
            let mouse = CGSize(width: min(geo.size.width * 0.42, geo.size.height * 0.52), height: min(geo.size.width * 0.42, geo.size.height * 0.52) * 1.72)
            let origin = CGPoint(x: (geo.size.width - mouse.width) / 2, y: (geo.size.height - mouse.height) / 2)
            ZStack(alignment: .topLeading) {
                ZStack {
                    Self.body.fill(LinearGradient(colors: shell, startPoint: .top, endPoint: .bottom))
                    Self.body.stroke(edge, lineWidth: 1)
                    ForEach(parts, id: \.0) { index, shape in
                        Button { selection = index } label: {
                            shape.fill(fill(index)).overlay(shape.stroke(edge, lineWidth: 1))
                                .contentShape(shape)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHidden(true) // the labels carry the same buttons
                    }
                    Capsule().fill(Color(.sRGB, red: Double(light[0]) / 255, green: Double(light[1]) / 255, blue: Double(light[2]) / 255))
                        .overlay(Capsule().stroke(edge)).frame(width: mouse.width * 0.05, height: mouse.width * 0.12)
                        .position(x: mouse.width / 2, y: mouse.height * 0.375).allowsHitTesting(false)
                        .help(L("Color of the active DPI stage", "目前 DPI 段位的顏色"))
                }
                .frame(width: mouse.width, height: mouse.height).offset(x: origin.x, y: origin.y)
                ForEach(labels, id: \.button) { item in
                    let width = max(origin.x - 26, 90), y = origin.y + item.height * mouse.height
                    Path { p in
                        p.move(to: .init(x: origin.x + item.x * mouse.width, y: origin.y + item.y * mouse.height))
                        p.addLine(to: .init(x: item.leading ? width + 4 : geo.size.width - width - 4, y: y))
                    }
                    .stroke(selection == item.button ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary), lineWidth: 1)
                    .allowsHitTesting(false)
                    label(item.button).frame(width: width).position(x: item.leading ? width / 2 : geo.size.width - width / 2, y: y)
                }
            }
        }
    }
    private func label(_ index: Int) -> some View {
        Button { selection = index } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(ButtonActions.buttonName(index)).font(.caption).foregroundStyle(.secondary)
                Text(titles[index]).fontWeight(.medium).lineLimit(2).multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(9)
            .background(.quinary, in: .rect(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(selection == index ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), lineWidth: 1.5))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(ButtonActions.buttonName(index)): \(titles[index])")
        .accessibilityAddTraits(selection == index ? .isSelected : [])
    }
}
