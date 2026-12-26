import SwiftUI
// Draws the app icon: swift Resources/MakeIcon.swift <output.png>
struct Icon: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.36, green: 0.62, blue: 1), Color(red: 0.10, green: 0.30, blue: 0.86)], startPoint: .top, endPoint: .bottom))
                .frame(width: 824, height: 824).shadow(color: .black.opacity(0.3), radius: 12, y: 10)
            mouse.fill(LinearGradient(colors: [.white, Color(white: 0.86)], startPoint: .top, endPoint: .bottom))
                .frame(width: 356, height: 600).shadow(color: .black.opacity(0.28), radius: 18, y: 12)
            Path { p in p.move(to: .init(x: 512, y: 214)); p.addLine(to: .init(x: 512, y: 470)); p.move(to: .init(x: 352, y: 462)); p.addQuadCurve(to: .init(x: 672, y: 462), control: .init(x: 512, y: 486)) }
                .stroke(Color(white: 0.66), lineWidth: 8)
            Capsule().fill(Color(white: 0.30)).frame(width: 54, height: 122).position(x: 512, y: 340)
            Capsule().fill(Color(red: 0.25, green: 0.95, blue: 0.62)).frame(width: 22, height: 50).position(x: 512, y: 540)
        }.frame(width: 1024, height: 1024)
    }
    var mouse: Path {
        let w = 356.0, h = 600.0
        func at(_ x: Double, _ y: Double) -> CGPoint { .init(x: x * w, y: y * h) }
        return Path { p in
            p.move(to: at(0.5, 0)); p.addCurve(to: at(0.97, 0.20), control1: at(0.80, 0), control2: at(0.95, 0.05))
            p.addCurve(to: at(0.93, 0.52), control1: at(0.99, 0.32), control2: at(0.91, 0.40)); p.addCurve(to: at(0.5, 1), control1: at(1.04, 0.80), control2: at(0.84, 1))
            p.addCurve(to: at(0.07, 0.52), control1: at(0.16, 1), control2: at(-0.04, 0.80)); p.addCurve(to: at(0.03, 0.20), control1: at(0.09, 0.40), control2: at(0.01, 0.32))
            p.addCurve(to: at(0.5, 0), control1: at(0.05, 0.05), control2: at(0.20, 0))
        }
    }
}
MainActor.assumeIsolated {
    let image = ImageRenderer(content: Icon()).cgImage!
    try! NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
}
