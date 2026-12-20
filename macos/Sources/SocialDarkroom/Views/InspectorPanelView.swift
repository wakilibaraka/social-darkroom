import SwiftUI

public struct InspectorPanelView: View {
  @Bindable var store: DarkroomStore

  @State private var showPlatform = true
  @State private var showLooks = true
  @State private var showTone = true
  @State private var showFinishing = true

  public init(store: DarkroomStore) {
    self.store = store
  }

  public var body: some View {
    VStack(spacing: 0) {
      ScrollView {
        VStack(alignment: .leading, spacing: 14) {
          HistogramView(data: store.histogram)

          if let item = store.selectedItem {
            DisclosureGroup(isExpanded: $showPlatform) {
              VStack(alignment: .leading, spacing: 8) {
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

                DarkroomSlider(
                  label: "Crop Y",
                  value: item.params.cropY,
                  range: 0...1,
                  defaultValue: 0.3,
                  format: "%.2f",
                  onEditingChanged: { editing in
                    if editing { store.beginInteractionEdit() } else { store.endInteractionEdit() }
                  },
                  onChange: { v in
                    store.updateSelectedParams(recordUndo: false) { $0.cropY = v }
                  },
                  onReset: {
                    store.updateSelectedParams(recordUndo: true) { $0.cropY = 0.3 }
                  }
                )

                DarkroomSlider(
                  label: "Crop X",
                  value: item.params.cropX,
                  range: 0...1,
                  defaultValue: 0.5,
                  format: "%.2f",
                  onEditingChanged: { editing in
                    if editing { store.beginInteractionEdit() } else { store.endInteractionEdit() }
                  },
                  onChange: { v in
                    store.updateSelectedParams(recordUndo: false) { $0.cropX = v }
                  },
                  onReset: {
                    store.updateSelectedParams(recordUndo: true) { $0.cropX = 0.5 }
                  }
                )
              }
              .padding(.top, 8)
            } label: {
              SectionHeaderLabel("Platform & Framing")
            }

            Divider()

            DisclosureGroup(isExpanded: $showLooks) {
              VStack(alignment: .leading, spacing: 8) {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                  ForEach(LookPreset.allCases) { lk in
                    let isSelected = item.params.look == lk && item.params.customLUTPath == nil
                    LookPillButton(title: lk.label, isSelected: isSelected) {
                      store.applyLook(lk)
                    }
                  }
                }

                HStack(spacing: 8) {
                  Button("Load .cube…") {
                    store.openCustomLUTPanel()
                  }
                  .font(.caption)
                  .frame(maxWidth: .infinity)
                  Button("Bake 33-pt .cube…") {
                    store.bakeCubeLUTPanel()
                  }
                  .font(.caption)
                  .frame(maxWidth: .infinity)
                }

                if let custom = item.params.customLUTPath {
                  Text("Custom: \(URL(fileURLWithPath: custom).lastPathComponent)")
                    .font(.caption2)
                    .foregroundStyle(Color.accentColor)
                    .lineLimit(1)
                }

                let defaultLUT = item.params.look.defaultParameters().lutIntensity
                DarkroomSlider(
                  label: "LUT Intensity",
                  value: item.params.lutIntensity,
                  range: 0...1,
                  defaultValue: defaultLUT,
                  format: "%.0f%%",
                  scale: 100,
                  onEditingChanged: { editing in
                    if editing { store.beginInteractionEdit() } else { store.endInteractionEdit() }
                  },
                  onChange: { v in
                    store.updateSelectedParams(recordUndo: false) { $0.lutIntensity = v }
                  },
                  onReset: {
                    store.updateSelectedParams(recordUndo: true) { $0.lutIntensity = defaultLUT }
                  }
                )
              }
              .padding(.top, 8)
            } label: {
              SectionHeaderLabel("Looks & .cube LUTs")
            }

            Divider()

            DisclosureGroup(isExpanded: $showTone) {
              VStack(alignment: .leading, spacing: 8) {
                sliderRow("Exposure (EV)", value: item.params.exposureEV, range: -2.0...2.0, defaultVal: 0, fmt: "%+.2f") { $0.exposureEV = $1 }
                sliderRow("Contrast", value: item.params.contrast, range: -0.35...0.45, defaultVal: 0, fmt: "%+.2f") { $0.contrast = $1 }
                sliderRow("Highlights", value: item.params.highlights, range: -100...100, defaultVal: 0, fmt: "%+.0f") { $0.highlights = $1 }
                sliderRow("Shadows", value: item.params.shadows, range: -100...100, defaultVal: 0, fmt: "%+.0f") { $0.shadows = $1 }
                sliderRow("Temp (K)", value: item.params.temperature, range: -1500...1500, defaultVal: 0, fmt: "%+.0f") { $0.temperature = $1 }
                sliderRow("Tint", value: item.params.tint, range: -100...100, defaultVal: 0, fmt: "%+.0f") { $0.tint = $1 }
                sliderRow("Saturation", value: item.params.saturation, range: -1.0...0.5, defaultVal: 0, fmt: "%+.2f") { $0.saturation = $1 }
                sliderRow("Vibrance", value: item.params.vibrance, range: -100...100, defaultVal: 0, fmt: "%+.0f") { $0.vibrance = $1 }
              }
              .padding(.top, 8)
            } label: {
              SectionHeaderLabel("Tone & Color")
            }

            Divider()

            DisclosureGroup(isExpanded: $showFinishing) {
              VStack(alignment: .leading, spacing: 8) {
                sliderRow("Clarity", value: item.params.clarity, range: -100...100, defaultVal: 0, fmt: "%+.0f") { $0.clarity = $1 }
                sliderRow("Fade", value: item.params.fade, range: 0...0.45, defaultVal: 0, fmt: "%.2f") { $0.fade = $1 }
                sliderRow("Grain", value: item.params.grain, range: 0...60, defaultVal: 0, fmt: "%.0f") { $0.grain = $1 }
                sliderRow("Vignette", value: item.params.vignette, range: 0...1.0, defaultVal: 0, fmt: "%.2f") { $0.vignette = $1 }
              }
              .padding(.top, 8)
            } label: {
              SectionHeaderLabel("Film & Finishing")
            }
          } else {
            Text("Select a photo to adjust exposure, LUTs, framing, and export settings.")
              .font(.caption)
              .foregroundStyle(.secondary)
          }
        }
        .padding(14)
      }

      // Sticky bottom culling & reset footer (always reachable without scrolling)
      if let item = store.selectedItem {
        Divider()
        VStack(spacing: 8) {
          HStack(spacing: 8) {
            Button {
              store.setFlag(item.flag == .pick ? .none : .pick, advance: false)
            } label: {
              Label("Pick", systemImage: item.flag == .pick ? "checkmark.circle.fill" : "checkmark.circle")
                .frame(maxWidth: .infinity, minHeight: 24)
            }
            .buttonStyle(.borderedProminent)
            .tint(item.flag == .pick ? .green : Color.secondary.opacity(0.32))
            .help("Pick Photo (P)")

            Button {
              store.setFlag(item.flag == .reject ? .none : .reject, advance: false)
            } label: {
              Label("Reject", systemImage: item.flag == .reject ? "xmark.circle.fill" : "xmark.circle")
                .frame(maxWidth: .infinity, minHeight: 24)
            }
            .buttonStyle(.borderedProminent)
            .tint(item.flag == .reject ? .red : Color.secondary.opacity(0.32))
            .help("Reject Photo (X)")
          }

          HStack(spacing: 6) {
            Text("Carousel")
              .font(.caption)
              .foregroundStyle(.secondary)
            ForEach(1...4, id: \.self) { n in
              Button {
                store.toggleCarousel(n)
              } label: {
                Text("\(n)")
                  .font(.caption.weight(.semibold))
                  .frame(minWidth: 28, minHeight: 26)
                  .background(
                    item.carousel == n ? Color.accentColor : Color.secondary.opacity(0.18),
                    in: RoundedRectangle(cornerRadius: 6)
                  )
                  .foregroundStyle(item.carousel == n ? .white : .primary)
              }
              .buttonStyle(.plain)
              .help("Toggle Carousel \(n) (Key \(n))")
            }
            Spacer()
            Button("Reset") {
              store.resetCurrentGrade()
            }
            .font(.caption)
            .buttonStyle(.bordered)
            .controlSize(.small)
            .help("Reset Grade (⌘⇧R)")
          }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
      }
    }
    .frame(minWidth: 278, idealWidth: 304, maxWidth: 350)
  }

  private func sliderRow(
    _ label: String,
    value: Double,
    range: ClosedRange<Double>,
    defaultVal: Double,
    fmt: String,
    setter: @escaping @MainActor (inout GradeParameters, Double) -> Void
  ) -> some View {
    DarkroomSlider(
      label: label,
      value: value,
      range: range,
      defaultValue: defaultVal,
      format: fmt,
      onEditingChanged: { editing in
        if editing { store.beginInteractionEdit() } else { store.endInteractionEdit() }
      },
      onChange: { v in
        store.updateSelectedParams(recordUndo: false) { p in setter(&p, v) }
      },
      onReset: {
        store.updateSelectedParams(recordUndo: true) { p in setter(&p, defaultVal) }
      }
    )
  }
}

private struct SectionHeaderLabel: View {
  let title: String
  init(_ title: String) { self.title = title }

  var body: some View {
    Text(title.uppercased())
      .font(.system(size: 11, weight: .semibold))
      .foregroundStyle(.secondary)
      .tracking(0.5)
  }
}

private struct LookPillButton: View {
  let title: String
  let isSelected: Bool
  let action: () -> Void

  @State private var isHovering = false

  var body: some View {
    Button(action: action) {
      Text(title)
        .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
        .lineLimit(1)
        .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
        .padding(.horizontal, 9)
        .background(
          isSelected
            ? Color.accentColor
            : (isHovering ? Color.secondary.opacity(0.24) : Color.secondary.opacity(0.14)),
          in: RoundedRectangle(cornerRadius: 7)
        )
        .foregroundStyle(isSelected ? Color.white : Color.primary)
        .contentShape(RoundedRectangle(cornerRadius: 7))
    }
    .buttonStyle(.plain)
    .onHover { isHovering = $0 }
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}

private struct DarkroomSlider: View {
  let label: String
  let value: Double
  let range: ClosedRange<Double>
  let defaultValue: Double
  let format: String
  var scale: Double = 1.0
  let onEditingChanged: @MainActor (Bool) -> Void
  let onChange: @MainActor (Double) -> Void
  let onReset: @MainActor () -> Void

  private var isModified: Bool {
    abs(value - defaultValue) > 0.005
  }

  var body: some View {
    VStack(spacing: 3) {
      HStack(spacing: 6) {
        Text(label)
          .font(.system(size: 11.5))
          .onTapGesture(count: 2) { onReset() }
          .help("Double-click to reset \(label)")
        Spacer()
        if isModified {
          Button {
            onReset()
          } label: {
            Image(systemName: "arrow.counterclockwise")
              .font(.system(size: 9.5, weight: .semibold))
              .foregroundStyle(.secondary)
              .frame(width: 20, height: 20)
              .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .help("Reset \(label)")
          .accessibilityLabel("Reset \(label)")
        }
        Text(String(format: format, value * scale))
          .font(.system(size: 11.5, weight: isModified ? .semibold : .regular).monospacedDigit())
          .foregroundStyle(isModified ? Color.accentColor : Color.secondary)
          .onTapGesture(count: 2) { onReset() }
      }
      Slider(
        value: Binding(get: { value }, set: onChange),
        in: range,
        onEditingChanged: onEditingChanged
      )
      .controlSize(.regular)
    }
  }
}
