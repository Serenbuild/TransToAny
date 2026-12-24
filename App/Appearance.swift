import SwiftUI

extension Color {
  init(rgb: Int) {
    self.init(
      .sRGB, red: Double(rgb >> 16 & 255) / 255,
      green: Double(rgb >> 8 & 255) / 255, blue: Double(rgb & 255) / 255, opacity: 1)
  }
}
enum Skin: String, CaseIterable {
  case rose, parasol, monochrome
  func title(_ zh: Bool) -> String {
    switch self {
    case .rose: return zh ? "玫瑰轻语" : "Rose Whisper"
    case .parasol: return zh ? "晴光漫野" : "Fields of Light"
    case .monochrome: return zh ? "月下墨影" : "Moonlit Ink"
    }
  }
  func tone(_ rose: Int, _ light: Int, _ dark: Int) -> Color {
    Color(rgb: self == .rose ? rose : self == .parasol ? light : dark)
  }
  var ground: Color { tone(0xfff7fa, 0xf8fcff, 0x09090b) }
  var card: Color { tone(0xfffbfc, 0xfefdf9, 0x18181b) }
  var ink: Color { tone(0x39252e, 0x263039, 0xfafafa) }
  var soft: Color { tone(0x916d7d, 0x4c5b66, 0xa1a1aa) }
  var edge: Color { tone(0xe8d4dd, 0xd6dee4, 0x3f3f46) }
  var action: Color { tone(0xd1244f, 0x35728e, 0xfafafa) }
  var onAction: Color { tone(0xffffff, 0xffffff, 0x18181b) }
  var tint: Color { tone(0xfff0f5, 0xe5f3fa, 0x27272a) }
  var light: Color { tone(0xe16c94, 0x7db9d2, 0xd4d4d8) }
  var dot: Color { tone(0xeba9c3, 0xdfbb8c, 0x646b85) }
  var danger: Color { tone(0xb51d3c, 0xb53237, 0xff8c93) }
  var green: Color { tone(0x178b69, 0x4f5e39, 0x34d399) }
  var gradient: LinearGradient {
    .init(colors: [light, action], startPoint: .topLeading, endPoint: .bottomTrailing)
  }
}
struct ActionStyle: ButtonStyle {
  let skin: Skin
  let primary: Bool
  let danger: Bool
  init(skin: Skin, primary: Bool = false, danger: Bool = false) {
    self.danger = danger
    self.skin = skin
    self.primary = primary
  }
  @Environment(\.isEnabled) var enabled
  @State private var hover = false
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.font(.system(size: 13, weight: .semibold))
      .padding(.horizontal, 14).frame(height: 36)
      .foregroundStyle(primary ? skin.onAction : skin.ink)
      .background(
        primary ? (danger ? skin.danger : skin.action) : hover ? skin.tint : skin.card,
        in: RoundedRectangle(cornerRadius: 10)
      )
      .overlay(RoundedRectangle(cornerRadius: 10).stroke(primary ? .clear : skin.edge))
      .opacity(!enabled ? 0.42 : configuration.isPressed ? 0.65 : hover && primary ? 0.88 : 1)
      .onHover { hover = $0 }
  }
}
extension View {
  func card(_ skin: Skin, _ radius: CGFloat = 15) -> some View {
    self.background(skin.card, in: RoundedRectangle(cornerRadius: radius))
      .overlay(RoundedRectangle(cornerRadius: radius).stroke(skin.edge.opacity(0.68)))
  }
}

// Use the same accent in key and inactive windows. AppKit's inactive native bar is grey.
struct TransferBar: View {
  let skin: Skin
  let value: Double
  let label: String
  var body: some View {
    GeometryReader { geo in
      ZStack(alignment: .leading) {
        Capsule().fill(skin.edge.opacity(0.6))
        Capsule().fill(
          LinearGradient(
            colors: [skin.light, skin.action], startPoint: .leading, endPoint: .trailing)
        )
        .frame(width: geo.size.width * CGFloat(min(1, max(0, value))))
      }
    }.frame(height: 6)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text(label))
      .accessibilityValue(Text(value.formatted(.percent.precision(.fractionLength(0)))))
  }
}
