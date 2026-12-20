import SwiftUI

public struct HistogramView: View {
  public let data: HistogramData

  public init(data: HistogramData) {
    self.data = data
  }

  public var body: some View {
    Canvas { context, size in
      drawChannel(context: context, size: size, values: data.red, color: Color.red.opacity(0.45))
      drawChannel(context: context, size: size, values: data.green, color: Color.green.opacity(0.42))
      drawChannel(context: context, size: size, values: data.blue, color: Color.blue.opacity(0.48))
      drawStroke(context: context, size: size, values: data.luma, color: Color.primary.opacity(0.65))
    }
    .frame(height: 68)
    .padding(8)
    .background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 8))
    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
    .accessibilityLabel("RGB and luminance histogram")
  }

  private func drawChannel(context: GraphicsContext, size: CGSize, values: [Float], color: Color) {
    guard values.count > 1 else { return }
    var path = Path()
    path.move(to: CGPoint(x: 0, y: size.height))
    let step = size.width / CGFloat(values.count - 1)
    for (i, v) in values.enumerated() {
      let x = CGFloat(i) * step
      let y = size.height - CGFloat(min(max(v, 0), 1)) * (size.height - 2)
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
      let y = size.height - CGFloat(min(max(v, 0), 1)) * (size.height - 2)
      if i == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
    }
    context.stroke(path, with: .color(color), lineWidth: 1.0)
  }
}
