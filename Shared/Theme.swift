import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

/// Cores da identidade visual (céu estrelado).
enum Theme {
    static let night = Color(hex: 0x152243)    // Azul Noite Profunda
    static let impasto = Color(hex: 0x2B578C)  // Azul Impasto
    static let sky = Color(hex: 0x4A83B4)      // Céu Estrelado
    static let yellow = Color(hex: 0xF7C82C)   // Amarelo Van Gogh
    static let gold = Color(hex: 0xE5981A)     // Ouro Luminoso
    static let cream = Color(hex: 0xFFF7DC)    // Creme Luar
    static let blush = Color(hex: 0xFF8A80)
    static let heart = Color(hex: 0xF0525C)

    static let nightGradient = LinearGradient(
        colors: [night, Color(hex: 0x1E3563), impasto],
        startPoint: .top, endPoint: .bottom
    )

    static let card = impasto.opacity(0.45)

    static func font(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

/// Fundo de céu estrelado: estrelinhas, lua e um redemoinho suave.
struct StarryBackground: View {
    var showMoon = true

    // Posições fixas (0...1) pra as estrelas não mudarem de lugar a cada desenho.
    private static let stars: [(CGFloat, CGFloat, CGFloat)] = [
        (0.08, 0.06, 2.5), (0.22, 0.14, 1.5), (0.35, 0.05, 2), (0.52, 0.11, 1.5),
        (0.66, 0.04, 2.5), (0.12, 0.28, 1.5), (0.43, 0.24, 2), (0.9, 0.22, 1.5),
        (0.05, 0.45, 2), (0.28, 0.38, 1.2), (0.62, 0.34, 1.5), (0.94, 0.42, 2.5),
        (0.18, 0.58, 1.5), (0.5, 0.52, 1.2), (0.8, 0.6, 2), (0.07, 0.74, 2),
        (0.38, 0.7, 1.5), (0.7, 0.78, 1.2), (0.92, 0.86, 2), (0.25, 0.9, 1.5),
        (0.55, 0.94, 2), (0.84, 0.95, 1.2),
    ]

    var body: some View {
        GeometryReader { g in
            ZStack {
                Theme.nightGradient

                // redemoinho
                Ellipse()
                    .stroke(Theme.sky.opacity(0.25), style: StrokeStyle(lineWidth: g.size.width * 0.06, lineCap: .round))
                    .frame(width: g.size.width * 1.3, height: g.size.height * 0.35)
                    .rotationEffect(.degrees(-12))
                    .blur(radius: 6)
                    .offset(y: g.size.height * 0.05)
                Ellipse()
                    .stroke(Theme.yellow.opacity(0.08), style: StrokeStyle(lineWidth: g.size.width * 0.02, lineCap: .round))
                    .frame(width: g.size.width * 0.9, height: g.size.height * 0.22)
                    .rotationEffect(.degrees(-12))
                    .blur(radius: 3)
                    .offset(y: g.size.height * 0.05)

                ForEach(Self.stars.indices, id: \.self) { i in
                    let s = Self.stars[i]
                    Circle()
                        .fill(Theme.cream)
                        .frame(width: s.2, height: s.2)
                        .shadow(color: Theme.yellow.opacity(0.9), radius: s.2 * 1.5)
                        .position(x: s.0 * g.size.width, y: s.1 * g.size.height)
                }

                if showMoon {
                    Image(systemName: "moon.fill")
                        .font(.system(size: min(g.size.width, g.size.height) * 0.12))
                        .foregroundStyle(Theme.yellow)
                        .shadow(color: Theme.yellow.opacity(0.7), radius: 12)
                        .rotationEffect(.degrees(-20))
                        .position(x: g.size.width * 0.84, y: g.size.height * 0.09)
                }
            }
        }
    }
}

/// Barrinha de necessidade (barriguinha, energia...).
struct StatBar: View {
    var emoji: String
    var value: Double
    var label: String? = nil
    var height: CGFloat = 10

    var body: some View {
        HStack(spacing: 6) {
            Text(emoji).font(.system(size: height * 1.4))
            if let label {
                Text(label)
                    .font(Theme.font(15, .medium))
                    .foregroundStyle(Theme.cream)
                    .frame(width: 96, alignment: .leading)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.night.opacity(0.6))
                    Capsule()
                        .fill(LinearGradient(colors: barColors, startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(height, g.size.width * min(value, 100) / 100))
                }
            }
            .frame(height: height)
            if label != nil {
                Text("\(Int(value.rounded()))%")
                    .font(Theme.font(13, .medium))
                    .foregroundStyle(Theme.cream.opacity(0.8))
                    .frame(width: 40, alignment: .trailing)
            }
        }
    }

    private var barColors: [Color] {
        if value < 25 { return [Theme.heart, Theme.blush] }
        if value < 55 { return [Theme.gold, Theme.yellow] }
        return [Theme.sky, Theme.yellow]
    }
}
