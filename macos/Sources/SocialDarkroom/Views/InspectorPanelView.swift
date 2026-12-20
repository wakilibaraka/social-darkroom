import SwiftUI

public struct InspectorPanelView: View {
  @Bindable var store: DarkroomStore

  public init(store: DarkroomStore) {
    self.store = store
  }

  public var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        HistogramView(data: store.histogram)

        if let item = store.selectedItem {
          // Platform & Framing
          section("Platform & Framing") {
            Picker("Preset", selection: Binding(
              get: { item.params.platform },
              set: { val in store.updateSelectedParams { $0.platform = val } }
            )) {
              ForEach(PlatformPreset.allCases) { p in
                Text(p.label).tag(p)
              }
            }
            .labelsHidden()

            Picker("Border", selection: Binding(
              get: { item.params.border },
              set: { val in store.updateSelectedParams { $0.border = val } }
            )) {
              ForEach(BorderMode.allCases) { b in
                Text(b.label).tag(b)
              }
            }
            .pickerStyle(.segmented)

            slider("Crop Y", value: item.params.cropY, range: 0...1, defaultVal: 0.3, fmt: "%.2f") { v in
              store.updateSelectedParams(recordUndo: false) { $0.cropY = v }
            }
            slider("Crop X", value: item.params.cropX, range: 0...1, defaultVal: 0.5, fmt: "%.2f") { v in
              store.updateSelectedParams(recordUndo: false) { $0.cropX = v }
            }
          }

          Divider()

          // Looks & .cube LUTs
          section("Looks & .cube LUTs") {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
              ForEach(LookPreset.allCases) { lk in
                Button {
                  store.applyLook(lk)
                } label: {
                  Text(lk.label)
                    .font(.system(size: 11.5, weight: item.params.look == lk && item.params.customLUTPath == nil ? .semibold : .regular))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(
                      item.params.look == lk && item.params.customLUTPath == nil ? Color.accentColor.opacity(0.22) : Color.secondary.opacity(0.12),
                      in: RoundedRectangle(cornerRadius: 6)
                    )
                    .foregroundStyle(item.params.look == lk && item.params.customLUTPath == nil ? Color.accentColor : Color.primary)
                }
                .buttonStyle(.plain)
              }
            }

            HStack(spacing: 8) {
              Button("Load .cube…") {
                store.openCustomLUTPanel()
              }
              .font(.caption)
              Button("Bake 33-pt .cube…") {
                store.bakeCubeLUTPanel()
              }
              .font(.caption)
            }

            if let custom = item.params.customLUTPath {
              Text("Custom: \(URL(fileURLWithPath: custom).lastPathComponent)")
                .font(.caption2)
                .foregroundStyle(Color.accentColor)
                .lineLimit(1)
            }

            slider("LUT Intensity", value: item.params.lutIntensity, range: 0...1, defaultVal: 0.5, fmt: "%.0f%%", scale: 100) { v in
              store.updateSelectedParams(recordUndo: false) { $0.lutIntensity = v }
            }
          }

          Divider()

          // Tone & Color (Brightroom)
          section("Tone & Color") {
            slider("Exposure (EV)", value: item.params.exposureEV, range: -2.0...2.0, defaultVal: 0, fmt: "%+.2f") { v in
              store.updateSelectedParams(recordUndo: false) { $0.exposureEV = v }
            }
            slider("Contrast", value: item.params.contrast, range: -0.35...0.45, defaultVal: 0, fmt: "%+.2f") { v in
              store.updateSelectedParams(recordUndo: false) { $0.contrast = v }
            }
            slider("Highlights", value: item.params.highlights, range: -100...100, defaultVal: 0, fmt: "%+.0f") { v in
              store.updateSelectedParams(recordUndo: false) { $0.highlights = v }
            }
            slider("Shadows", value: item.params.shadows, range: -100...100, defaultVal: 0, fmt: "%+.0f") { v in
              store.updateSelectedParams(recordUndo: false) { $0.shadows = v }
            }
            slider("Temp (K)", value: item.params.temperature, range: -1500...1500, defaultVal: 0, fmt: "%+.0f") { v in
              store.updateSelectedParams(recordUndo: false) { $0.temperature = v }
            }
            slider("Tint", value: item.params.tint, range: -100...100, defaultVal: 0, fmt: "%+.0f") { v in
              store.updateSelectedParams(recordUndo: false) { $0.tint = v }
            }
            slider("Saturation", value: item.params.saturation, range: -1.0...0.5, defaultVal: 0, fmt: "%+.2f") { v in
              store.updateSelectedParams(recordUndo: false) { $0.saturation = v }
            }
            slider("Vibrance", value: item.params.vibrance, range: -100...100, defaultVal: 0, fmt: "%+.0f") { v in
              store.updateSelectedParams(recordUndo: false) { $0.vibrance = v }
            }
          }

          Divider()

          // Film & Finishing
          section("Film & Finishing") {
            slider("Clarity", value: item.params.clarity, range: -100...100, defaultVal: 0, fmt: "%+.0f") { v in
              store.updateSelectedParams(recordUndo: false) { $0.clarity = v }
            }
            slider("Fade", value: item.params.fade, range: 0...0.45, defaultVal: 0, fmt: "%.2f") { v in
              store.updateSelectedParams(recordUndo: false) { $0.fade = v }
            }
            slider("Grain", value: item.params.grain, range: 0...60, defaultVal: 0, fmt: "%.0f") { v in
              store.updateSelectedParams(recordUndo: false) { $0.grain = v }
            }
            slider("Vignette", value: item.params.vignette, range: 0...1.0, defaultVal: 0, fmt: "%.2f") { v in
              store.updateSelectedParams(recordUndo: false) { $0.vignette = v }
            }
          }

          Divider()

          // Culling & Actions
          HStack(spacing: 8) {
            Button("Pick (P)") { store.setFlag(.pick, advance: false) }
              .tint(item.flag == .pick ? .green : .secondary)
            Button("Reject (X)") { store.setFlag(.reject, advance: false) }
              .tint(item.flag == .reject ? .red : .secondary)
            Spacer()
            Button("Reset") { store.resetCurrentGrade() }
              .font(.caption)
          }

          HStack(spacing: 6) {
            Text("Carousel:")
              .font(.caption)
              .foregroundStyle(.secondary)
            ForEach(1...4, id: \.self) { n in
              Button("\(n)") { store.toggleCarousel(n) }
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(item.carousel == n ? Color.accentColor : Color.secondary.opacity(0.16), in: RoundedRectangle(cornerRadius: 5))
                .foregroundStyle(item.carousel == n ? .black : .primary)
                .buttonStyle(.plain)
            }
          }
        } else {
          Text("Select a photo to adjust exposure, LUTs, framing, and export settings.")
            .font(.caption)
            .foregroundStyle(.secondary)
        }
      }
      .padding(14)
    }
    .frame(minWidth: 270, idealWidth: 300, maxWidth: 340)
  }

  private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(title.uppercased())
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(.secondary)
        .tracking(0.5)
      content()
    }
  }

  private func slider(
    _ label: String,
    value: Double,
    range: ClosedRange<Double>,
    defaultVal: Double,
    fmt: String,
    scale: Double = 1.0,
    onChange: @escaping @MainActor (Double) -> Void
  ) -> some View {
    VStack(spacing: 2) {
      HStack {
        Text(label)
          .font(.system(size: 11.5))
          .onTapGesture(count: 2) { onChange(defaultVal) }
          .help("Double-click to reset")
        Spacer()
        Text(String(format: fmt, value * scale))
          .font(.system(size: 11).monospacedDigit())
          .foregroundStyle(Color.accentColor)
      }
      Slider(value: Binding(get: { value }, set: onChange), in: range)
        .controlSize(.small)
    }
  }
}
