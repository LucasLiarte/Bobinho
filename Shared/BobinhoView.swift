import SwiftUI

/// O Bobinho: uma bolinha fofinha dourada, tipo uma estrelinha viva.
/// Desenhado só com formas, então funciona em qualquer tamanho (app, widget, ilha dinâmica).
struct BobinhoView: View {
    var mood: Mood
    var size: CGFloat = 120
    var animated = false
    var glow = true

    @State private var breathe = false

    private let ink = Color(hex: 0x1B2340)
    private let bodyTop = Color(hex: 0xFFE68A)
    private let bodyBottom = Color(hex: 0xF0A82E)

    private var line: CGFloat { max(1.2, size * 0.035) }
    private var showExtras: Bool { size >= 40 }

    var body: some View {
        let s = size
        ZStack {
            // orelhinhas
            HStack(spacing: s * 0.34) {
                ear
                ear
            }
            .offset(y: -s * 0.33)

            // corpinho
            Ellipse()
                .fill(LinearGradient(colors: [bodyTop, bodyBottom], startPoint: .top, endPoint: .bottom))
                .frame(width: s, height: s * 0.84)
                .overlay(
                    Ellipse()
                        .fill(Color.white.opacity(0.45))
                        .frame(width: s * 0.28, height: s * 0.14)
                        .rotationEffect(.degrees(-18))
                        .offset(x: -s * 0.22, y: -s * 0.22)
                )
                .shadow(color: glow ? Theme.yellow.opacity(0.55) : .clear, radius: s * 0.12)

            if mood == .dirty { dirt }

            // bochechas
            HStack(spacing: s * 0.5) {
                cheek
                cheek
            }
            .offset(y: s * 0.08)

            // olhinhos
            HStack(spacing: s * 0.26) {
                eye
                eye
            }
            .offset(y: -s * 0.06)

            mouth.offset(y: s * 0.13)

            if showExtras { extra }
        }
        .frame(width: s * 1.15, height: s * 1.05)
        .scaleEffect(x: breathe ? 1.03 : 1, y: breathe ? 0.96 : 1, anchor: .bottom)
        .onAppear {
            guard animated else { return }
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) {
                breathe = true
            }
        }
    }

    private var ear: some View {
        Circle()
            .fill(bodyTop)
            .frame(width: size * 0.24, height: size * 0.24)
            .overlay(
                Circle()
                    .fill(Theme.blush.opacity(0.45))
                    .frame(width: size * 0.11, height: size * 0.11)
            )
    }

    private var cheek: some View {
        Ellipse()
            .fill(Theme.blush.opacity(0.55))
            .frame(width: size * 0.15, height: size * 0.085)
    }

    private var stroke: StrokeStyle { StrokeStyle(lineWidth: line, lineCap: .round) }

    @ViewBuilder private var eye: some View {
        let w = size * 0.13
        switch mood {
        case .happy:
            CurveShape(curve: -1)
                .stroke(ink, style: stroke)
                .frame(width: w, height: w * 0.7)
        case .sleepy:
            CurveShape(curve: 0.7)
                .stroke(ink, style: stroke)
                .frame(width: w, height: w * 0.5)
        default:
            Circle()
                .fill(ink)
                .frame(width: w * 0.85, height: w * 0.85)
                .overlay(
                    Circle()
                        .fill(Color.white)
                        .frame(width: w * 0.3, height: w * 0.3)
                        .offset(x: -w * 0.14, y: -w * 0.14)
                )
        }
    }

    @ViewBuilder private var mouth: some View {
        let w = size * 0.16
        switch mood {
        case .happy:
            CurveShape(curve: 1).stroke(ink, style: stroke).frame(width: w, height: w * 0.6)
        case .ok:
            CurveShape(curve: 0.8).stroke(ink, style: stroke).frame(width: w * 0.7, height: w * 0.4)
        case .hungry:
            Ellipse().fill(ink).frame(width: w * 0.45, height: w * 0.55)
        case .sleepy:
            Circle().stroke(ink, lineWidth: line).frame(width: w * 0.3, height: w * 0.3)
        case .lonely, .sad:
            CurveShape(curve: -0.9).stroke(ink, style: stroke).frame(width: w * 0.7, height: w * 0.45)
        case .dirty:
            WavyShape().stroke(ink, style: stroke).frame(width: w * 0.8, height: w * 0.25)
        }
    }

    @ViewBuilder private var extra: some View {
        let s = size
        switch mood {
        case .happy:
            Image(systemName: "heart.fill")
                .font(.system(size: s * 0.16))
                .foregroundStyle(Theme.heart)
                .offset(x: s * 0.47, y: -s * 0.36)
        case .ok:
            Image(systemName: "sparkle")
                .font(.system(size: s * 0.14))
                .foregroundStyle(Theme.yellow)
                .offset(x: s * 0.48, y: -s * 0.34)
        case .sleepy:
            Text("z z")
                .font(.system(size: s * 0.14, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.cream.opacity(0.85))
                .offset(x: s * 0.5, y: -s * 0.38)
        case .sad:
            Image(systemName: "drop.fill")
                .font(.system(size: s * 0.1))
                .foregroundStyle(Theme.sky)
                .offset(x: s * 0.2, y: s * 0.04)
        case .hungry:
            Text("🍓")
                .font(.system(size: s * 0.16))
                .offset(x: s * 0.5, y: -s * 0.34)
        case .lonely:
            Image(systemName: "heart.slash.fill")
                .font(.system(size: s * 0.14))
                .foregroundStyle(Theme.blush)
                .offset(x: s * 0.48, y: -s * 0.34)
        case .dirty:
            EmptyView()
        }
    }

    private var dirt: some View {
        let s = size
        let mud = Color(hex: 0x8A5A3B).opacity(0.55)
        return ZStack {
            Circle().fill(mud).frame(width: s * 0.12, height: s * 0.12).offset(x: s * 0.28, y: s * 0.2)
            Circle().fill(mud).frame(width: s * 0.07, height: s * 0.07).offset(x: s * 0.36, y: s * 0.05)
            Circle().fill(mud).frame(width: s * 0.09, height: s * 0.09).offset(x: -s * 0.3, y: s * 0.24)
            Circle().fill(mud).frame(width: s * 0.05, height: s * 0.05).offset(x: -s * 0.12, y: -s * 0.3)
        }
    }
}

/// Uma curvinha: positivo = sorriso (∪), negativo = (∩).
struct CurveShape: Shape {
    var curve: CGFloat

    func path(in r: CGRect) -> Path {
        var p = Path()
        let baseY = curve >= 0 ? r.minY : r.maxY
        p.move(to: CGPoint(x: r.minX, y: baseY))
        p.addQuadCurve(
            to: CGPoint(x: r.maxX, y: baseY),
            control: CGPoint(x: r.midX, y: baseY + curve * r.height * 2)
        )
        return p
    }
}

struct WavyShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.midY))
        p.addQuadCurve(to: CGPoint(x: r.midX, y: r.midY), control: CGPoint(x: r.minX + r.width / 4, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.midY), control: CGPoint(x: r.maxX - r.width / 4, y: r.maxY))
        return p
    }
}

#Preview {
    VStack(spacing: 30) {
        HStack { BobinhoView(mood: .happy); BobinhoView(mood: .hungry) }
        HStack { BobinhoView(mood: .sleepy); BobinhoView(mood: .sad) }
    }
    .padding()
    .background(StarryBackground())
}
