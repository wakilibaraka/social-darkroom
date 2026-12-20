import AppKit
import SwiftUI

/// Displays the canonical Social Darkroom app icon from the bundle, falling back
/// to a matching SwiftUI vector mark when running outside an `.app` bundle.
public struct BrandLogoView: View {
  public let size: CGFloat

  public init(size: CGFloat) {
    self.size = size
  }

  public var body: some View {
    Group {
      if let icon = Self.loadBundleIcon() {
        Image(nsImage: icon)
          .resizable()
          .interpolation(.high)
          .antialiased(true)
          .aspectRatio(contentMode: .fit)
      } else {
        BrandLogoVector()
      }
    }
    .frame(width: size, height: size)
    .accessibilityLabel("Social Darkroom logo")
  }

  @MainActor
  private static func loadBundleIcon() -> NSImage? {
    if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
       let img = NSImage(contentsOf: url) {
      return img
    }
    if let appIcon = NSApp?.applicationIconImage, appIcon.name() != "NSApplicationIcon" {
      return appIcon
    }
    return nil
  }
}

private struct BrandLogoVector: View {
  var body: some View {
    GeometryReader { geo in
      let s = min(geo.size.width, geo.size.height)
      ZStack {
        RoundedRectangle(cornerRadius: s * 0.22, style: .continuous)
          .fill(
            LinearGradient(
              colors: [Color(red: 0.15, green: 0.18, blue: 0.24), Color(red: 0.05, green: 0.06, blue: 0.09)],
              startPoint: .topLeading,
              endPoint: .bottomTrailing
            )
          )
          .overlay(
            RoundedRectangle(cornerRadius: s * 0.22, style: .continuous)
              .strokeBorder(Color.white.opacity(0.18), lineWidth: max(1, s * 0.015))
          )

        Circle()
          .fill(Color(red: 0.07, green: 0.08, blue: 0.11))
          .frame(width: s * 0.66, height: s * 0.66)

        Circle()
          .strokeBorder(
            LinearGradient(
              colors: [Color(red: 1.0, green: 0.84, blue: 0.46), Color(red: 0.85, green: 0.50, blue: 0.16)],
              startPoint: .topLeading,
              endPoint: .bottomTrailing
            ),
            lineWidth: max(2, s * 0.055)
          )
          .frame(width: s * 0.60, height: s * 0.60)

        ZStack {
          Circle().fill(Color(red: 1.0, green: 0.42, blue: 0.37).opacity(0.75))
            .frame(width: s * 0.20, height: s * 0.20)
            .offset(y: -s * 0.06)
          Circle().fill(Color(red: 0.32, green: 0.86, blue: 0.57).opacity(0.75))
            .frame(width: s * 0.20, height: s * 0.20)
            .offset(x: -s * 0.06, y: s * 0.04)
          Circle().fill(Color(red: 0.35, green: 0.65, blue: 1.0).opacity(0.75))
            .frame(width: s * 0.20, height: s * 0.20)
            .offset(x: s * 0.06, y: s * 0.04)
        }
        .blur(radius: s * 0.025)
        .clipShape(Circle())
        .frame(width: s * 0.30, height: s * 0.30)

        Circle()
          .fill(Color(red: 0.07, green: 0.08, blue: 0.11))
          .overlay(Circle().strokeBorder(Color(red: 0.96, green: 0.76, blue: 0.36), lineWidth: max(1, s * 0.022)))
          .frame(width: s * 0.09, height: s * 0.09)
      }
      .frame(width: s, height: s)
    }
  }
}

/// Native macOS About window displaying version metadata, credits, and project links.
public struct AboutSocialDarkroomView: View {
  public init() {}

  private var versionLine: String {
    let info = Bundle.main.infoDictionary
    let short = info?["CFBundleShortVersionString"] as? String ?? "1.1.0"
    let build = info?["CFBundleVersion"] as? String ?? "1"
    return "Version \(short) (\(build))"
  }

  public var body: some View {
    VStack(spacing: 16) {
      ZStack {
        Circle()
          .fill(
            RadialGradient(
              colors: [Color(red: 0.95, green: 0.72, blue: 0.29).opacity(0.28), .clear],
              center: .center,
              startRadius: 8,
              endRadius: 68
            )
          )
          .frame(width: 132, height: 132)
        BrandLogoView(size: 88)
      }
      .padding(.top, 4)

      VStack(spacing: 4) {
        Text("Social Darkroom")
          .font(.system(size: 22, weight: .bold))
        Text(versionLine)
          .font(.caption.monospacedDigit())
          .foregroundStyle(.secondary)
        Text("Native macOS Metal Darkroom &\nCross-Agent AI Photography Toolkit")
          .font(.system(size: 12))
          .foregroundStyle(.secondary)
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.top, 2)
      }

      VStack(alignment: .leading, spacing: 7) {
        creditRow(label: "Engine", value: "FluidGroup/Brightroom (MIT) • Core Image + Metal")
        creditRow(label: "Color", value: "sRGB ICC Export • 33-pt .cube LUT Baker")
        creditRow(label: "LUTs", value: "YahiaAngelo/Film-Luts (MIT) • slaycamera (CC BY 4.0)")
      }
      .padding(12)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
      .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.white.opacity(0.09), lineWidth: 1))

      HStack(spacing: 10) {
        if let repoURL = URL(string: "https://github.com/wakilibaraka/social-darkroom") {
          Link(destination: repoURL) {
            Label("GitHub Repository", systemImage: "chevron.left.forwardslash.chevron.right")
              .frame(maxWidth: .infinity)
          }
          .buttonStyle(.borderedProminent)
          .controlSize(.small)
        }
        if let planURL = URL(string: "https://github.com/wakilibaraka/social-darkroom/blob/main/PLAN.md") {
          Link(destination: planURL) {
            Label("Roadmap", systemImage: "map")
              .frame(maxWidth: .infinity)
          }
          .buttonStyle(.bordered)
          .controlSize(.small)
        }
      }

      Text("© 2026 Baraka Wakili • MIT License")
        .font(.caption2)
        .foregroundStyle(.tertiary)
        .padding(.bottom, 2)
    }
    .padding(24)
    .frame(width: 440)
  }

  private func creditRow(label: String, value: String) -> some View {
    HStack(alignment: .top, spacing: 8) {
      Text(label)
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(Color(red: 0.95, green: 0.72, blue: 0.29))
        .frame(width: 48, alignment: .leading)
      Text(value)
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
  }
}
