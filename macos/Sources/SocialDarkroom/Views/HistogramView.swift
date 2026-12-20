import SwiftUI

public struct HistogramView: View {
  public let data: HistogramData

  public init(data: HistogramData) {
    self.data = data
  }

  private var shadowsClipped: Bool {
    (data.luma.first ?? 0) > 0.85
  }

  private var highlightsClipped: Bool {
    (data.luma.last ?? 0) > 0.85
  }

  public var body: some View {
    ZStack(alignment: .top) {
      Canvas { context, size in
        // Subtle quartile grid guides
        let guideColor = Color.white.opacity(0.08)
        for q in [0.25, 0.5, 0.75] {
          let x = size.width * q
          var gridPath = Path()
          gridPath.move(to: CGPoint(x: x, y: 0))
          gridPath.addLine(to: CGPoint(x: x, y: size.height))
          context.stroke(gridPath, with: .color(guideColor), lineWidth: 1)
        }

        drawChannel(context: context, size: size, values: data.red, color: Color.red.opacity(0.45))
        drawChannel(context: context, size: size, values: data.green, color: Color.green.opacity(0.40))
        drawChannel(context: context, size: size, values: data.blue, color: Color.blue.opacity(0.48))
        drawStroke(context: context, size: size, values: data.luma, color: Color.white.opacity(0.75))
      }
      .frame(height: 76)

      HStack {
        Circle()
          .fill(shadowsClipped ? Color.cyan : Color.white.opacity(0.14))
          .frame(width: 6, height: 6)
          .help(shadowsClipped ? "Shadow clipping detected" : "Shadows within range")
        Spacer()
        Circle()
          .fill(highlightsClipped ? Color.red : Color.white.opacity(0.14))
          .frame(width: 6, height: 6)
          .help(highlightsClipped ? "Highlight clipping detected" : "Highlights within range")
      }
      .padding(2)
    }
    .padding(8)
    .background(Color.black.opacity(0.32), in: RoundedRectangle(cornerRadius: 8))
    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
    .accessibilityLabel("RGB and luminance histogram")
  }

  private func drawChannel(context: GraphicsContext, size: CGSize, values: [Float], color: Color) {
    guard values.count > 1 else { return }
    var path = Path()
    path.move(to: CGPoint(x: 0, y: size.height))
    let step = size.width / CGFloat(values.count - 1)
    for (i, v) in values.enumerated() {
      let x = CGFloat(i) * step
      let y = size.height - CGFloat(min(max(v, 0), 1)) * (size.height - 4)
      path.addLine(to: CGPoint(x: x, y: y))
    }
    path.addLine(to: CGPoint(x: size.width, y: size.height))
    path.closeSubpath()
    context.fill(path, with: .color(color))
  }

  private func drawStroke(context: GraphicsContext, size: CGSize, values: [Float], color: Color) {
    guard values.count > 1 else { return }
    var path = Path()
    let step = size.width / CGFloat(values.count - 1)
    for (i, v) in values.enumerated() {
      let x = CGFloat(i) * step
      let y = size.height - CGFloat(min(max(v, 0), 1)) * (size.height - 4)
      if i == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
    }
    context.stroke(path, with: .color(color), lineWidth: 1.1)
  }
}
