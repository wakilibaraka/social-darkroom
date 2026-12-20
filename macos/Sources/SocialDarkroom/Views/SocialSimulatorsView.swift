import SwiftUI

public struct InstagramGridSimulatorView: View {
  @Bindable var store: DarkroomStore
  @State private var showPicksOnly = true

  private var displayItems: [PhotoItem] {
    if showPicksOnly {
      let picks = store.items.filter { $0.flag == .pick }
      return picks.isEmpty ? store.filteredItems : picks
    }
    return store.filteredItems
  }

  public var body: some View {
    ScrollView {
      VStack(spacing: 16) {
        HStack {
          VStack(alignment: .leading, spacing: 2) {
            Text("Instagram 3:4 Profile Grid Simulator")
              .font(.headline)
            Text("Click to select • Double-click or press Return to edit in Darkroom • Right-click for quick actions.")
              .font(.caption)
              .foregroundStyle(.secondary)
          }
          Spacer()
          Toggle("Picks Only", isOn: $showPicksOnly)
            .toggleStyle(.switch)
            .controlSize(.small)
        }
        .frame(maxWidth: 660)

        let cols = [
          GridItem(.flexible(), spacing: 4),
          GridItem(.flexible(), spacing: 4),
          GridItem(.flexible(), spacing: 4),
        ]

        LazyVGrid(columns: cols, spacing: 4) {
          ForEach(displayItems) { item in
            GridTileView(
              item: item,
              cgImage: store.gridPreviews[item.id] ?? store.thumbnails[item.id],
              isSelected: item.id == store.selectedID,
              canPasteGrade: store.copiedGrade != nil,
              onSelect: { store.select(item.id) },
              onEdit: {
                store.select(item.id)
                store.workspaceMode = .darkroom
              },
              onPick: { store.setFlag(.pick, for: item.id, advance: false) },
              onReject: { store.setFlag(.reject, for: item.id, advance: false) },
              onClearFlag: { store.setFlag(.none, for: item.id, advance: false) },
              onToggleCarousel: { n in store.toggleCarousel(n, for: item.id) },
              onPasteGrade: { store.pasteGrade(to: item.id) },
              onExport: { store.exportItem(item) },
              onReveal: { store.revealInFinder(item) },
              onAppear: {
                if store.gridPreviews[item.id] == nil {
                  store.refreshGridPreview(for: item)
                }
              }
            )
          }
        }
        .frame(maxWidth: 660)
        .padding(8)
        .background(Color.black, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
      }
      .padding(24)
    }
    .background(Color(nsColor: .underPageBackgroundColor))
  }
}

private struct GridTileView: View {
  let item: PhotoItem
  let cgImage: CGImage?
  let isSelected: Bool
  let canPasteGrade: Bool
  let onSelect: () -> Void
  let onEdit: () -> Void
  let onPick: () -> Void
  let onReject: () -> Void
  let onClearFlag: () -> Void
  let onToggleCarousel: (Int) -> Void
  let onPasteGrade: () -> Void
  let onExport: () -> Void
  let onReveal: () -> Void
  let onAppear: () -> Void

  @State private var isHovering = false

  var body: some View {
    // Anchor strictly to 3:4 aspect ratio first, then overlay scaledToFill image so columns never bleed.
    Color.black
      .aspectRatio(3.0 / 4.0, contentMode: .fit)
      .overlay {
        if let cgImage {
          Image(decorative: cgImage, scale: 1.0)
            .resizable()
            .scaledToFill()
        } else {
          Color.secondary.opacity(0.16)
            .overlay(ProgressView().controlSize(.small))
        }
      }
      .clipped()
      .overlay(alignment: .topTrailing) {
        HStack(spacing: 4) {
          if let c = item.carousel {
            Text("C\(c)")
              .font(.system(size: 10.5, weight: .bold))
              .padding(.horizontal, 6).padding(.vertical, 2)
              .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 4))
              .foregroundStyle(.white)
          }
          if item.flag == .pick {
            Image(systemName: "checkmark.circle.fill")
              .foregroundStyle(.green)
              .background(Circle().fill(Color.black.opacity(0.72)))
          } else if item.flag == .reject {
            Image(systemName: "xmark.circle.fill")
              .foregroundStyle(.red)
              .background(Circle().fill(Color.black.opacity(0.72)))
          }
        }
        .padding(6)
      }
      .overlay(alignment: .bottomLeading) {
        if isHovering {
          Button("Edit") { onEdit() }
            .font(.system(size: 11, weight: .semibold))
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(.black.opacity(0.74), in: Capsule())
            .foregroundStyle(.white)
            .buttonStyle(.plain)
            .padding(6)
        }
      }
      .overlay {
        Rectangle()
          .strokeBorder(
            isSelected
              ? Color.accentColor
              : (isHovering ? Color.white.opacity(0.45) : Color.clear),
            lineWidth: isSelected ? 2.5 : 1
          )
      }
      .contentShape(Rectangle())
      .onHover { isHovering = $0 }
      .onTapGesture(count: 2) { onEdit() }
      .onTapGesture(count: 1) { onSelect() }
      .onAppear { onAppear() }
      .help("\(item.filename) — Click to select, double-click to edit")
      .contextMenu {
        Button("Edit in Darkroom") { onEdit() }
        Divider()
        Button("Pick (P)") { onPick() }
        Button("Reject (X)") { onReject() }
        Button("Clear Flag (U)") { onClearFlag() }
        Menu("Assign Carousel") {
          ForEach(1...4, id: \.self) { n in
            Button(item.carousel == n ? "Remove from Carousel \(n)" : "Add to Carousel \(n)") {
              onToggleCarousel(n)
            }
          }
        }
        Divider()
        Button("Paste Grade") { onPasteGrade() }
          .disabled(!canPasteGrade)
        Button("Export Photo") { onExport() }
        Button("Reveal in Finder") { onReveal() }
      }
  }
}

public struct CarouselSimulatorView: View {
  @Bindable var store: DarkroomStore
  @State private var dragOffsetX: CGFloat = 0

  private var deckItems: [PhotoItem] {
    store.carouselItems(store.activeCarouselDeck)
  }

  public var body: some View {
    VStack(spacing: 16) {
      HStack(spacing: 12) {
        Text("Carousel Simulator")
          .font(.headline)
        Picker("Deck", selection: $store.activeCarouselDeck) {
          ForEach(1...4, id: \.self) { n in
            Text("C\(n)").tag(n)
          }
        }
        .labelsHidden()
        .pickerStyle(.segmented)
        .frame(width: 190)
        .onChange(of: store.activeCarouselDeck) { _, _ in
          store.activeCarouselSlideIndex = 0
        }

        Spacer()
        Text("\(deckItems.count) slide\(deckItems.count == 1 ? "" : "s")")
          .font(.caption)
          .foregroundStyle(.secondary)
      }
      .frame(maxWidth: 640)

      if deckItems.isEmpty {
        ContentUnavailableView(
          "No Slides in Carousel \(store.activeCarouselDeck)",
          systemImage: "rectangle.stack",
          description: Text("Select photos in the darkroom and press \(store.activeCarouselDeck) (or P to Pick).")
        )
      } else {
        let safeIdx = min(max(store.activeCarouselSlideIndex, 0), deckItems.count - 1)
        let current = deckItems[safeIdx]
        let cg = store.gridPreviews[current.id] ?? store.thumbnails[current.id]

        HStack(spacing: 18) {
          CircleNavButton(systemImage: "chevron.left", disabled: safeIdx == 0, label: "Previous slide") {
            withAnimation(.spring(duration: 0.22)) {
              store.stepCarouselSlide(-1)
            }
          }

          VStack(spacing: 12) {
            ZStack(alignment: .topTrailing) {
              if let cg {
                Image(decorative: cg, scale: 1.0)
                  .resizable()
                  .aspectRatio(contentMode: .fit)
                  .frame(maxWidth: 420, maxHeight: 525)
              } else {
                Rectangle()
                  .fill(Color.secondary.opacity(0.15))
                  .frame(width: 420, height: 525)
                  .overlay(ProgressView())
              }

              Text("\(safeIdx + 1)/\(deckItems.count)")
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(.black.opacity(0.72), in: Capsule())
                .foregroundStyle(.white)
                .padding(10)
            }
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .shadow(color: .black.opacity(0.45), radius: 18, y: 8)
            .offset(x: dragOffsetX)
            .contentShape(Rectangle())
            .gesture(
              DragGesture(minimumDistance: 8)
                .onChanged { value in
                  if abs(value.translation.width) > abs(value.translation.height) {
                    dragOffsetX = max(-110, min(110, value.translation.width * 0.65))
                  }
                }
                .onEnded { value in
                  let tx = value.translation.width
                  withAnimation(.spring(duration: 0.22, bounce: 0.1)) {
                    dragOffsetX = 0
                    if tx < -48 && safeIdx < deckItems.count - 1 {
                      store.stepCarouselSlide(1)
                    } else if tx > 48 && safeIdx > 0 {
                      store.stepCarouselSlide(-1)
                    }
                  }
                }
            )
            .onTapGesture(count: 2) {
              store.select(current.id)
              store.workspaceMode = .darkroom
            }
            .contextMenu {
              Button("Edit in Darkroom") {
                store.select(current.id)
                store.workspaceMode = .darkroom
              }
              if current.carousel == store.activeCarouselDeck {
                Button("Remove from Carousel \(store.activeCarouselDeck)") {
                  store.toggleCarousel(store.activeCarouselDeck, for: current.id)
                }
              }
              Divider()
              Button("Export Slide") { store.exportItem(current) }
              Button("Reveal in Finder") { store.revealInFinder(current) }
            }
            .onAppear {
              if store.gridPreviews[current.id] == nil {
                store.refreshGridPreview(for: current)
              }
            }
            .onChange(of: safeIdx) { _, _ in
              let item = deckItems[min(max(store.activeCarouselSlideIndex, 0), deckItems.count - 1)]
              if store.gridPreviews[item.id] == nil { store.refreshGridPreview(for: item) }
            }

            // Touch-friendly 28x28 hit targets around crisp visual indicator dots
            HStack(spacing: 0) {
              ForEach(deckItems.indices, id: \.self) { i in
                Button {
                  withAnimation(.spring(duration: 0.2)) {
                    store.activeCarouselSlideIndex = i
                  }
                } label: {
                  Circle()
                    .fill(i == safeIdx ? Color.accentColor : Color.secondary.opacity(0.42))
                    .frame(width: i == safeIdx ? 9 : 7, height: i == safeIdx ? 9 : 7)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Slide \(i + 1) of \(deckItems.count)")
                .accessibilityAddTraits(i == safeIdx ? .isSelected : [])
              }
            }

            HStack(spacing: 12) {
              Text(current.filename)
                .font(.caption)
                .foregroundStyle(.secondary)
              Button("Edit Slide") {
                store.select(current.id)
                store.workspaceMode = .darkroom
              }
              .buttonStyle(.bordered)
              .controlSize(.small)
            }
            Text("Swipe, use ←/→ keys, or tap dots • Double-click or press Return to edit")
              .font(.caption2)
              .foregroundStyle(.tertiary)
          }

          CircleNavButton(systemImage: "chevron.right", disabled: safeIdx >= deckItems.count - 1, label: "Next slide") {
            withAnimation(.spring(duration: 0.22)) {
              store.stepCarouselSlide(1)
            }
          }
        }
      }
      Spacer(minLength: 8)
    }
    .padding(24)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color(nsColor: .underPageBackgroundColor))
  }
}

private struct CircleNavButton: View {
  let systemImage: String
  let disabled: Bool
  let label: String
  let action: () -> Void

  @State private var isHovering = false

  var body: some View {
    Button(action: action) {
      Image(systemName: systemImage)
        .font(.system(size: 18, weight: .semibold))
        .foregroundStyle(disabled ? Color.secondary.opacity(0.4) : Color.primary)
        .frame(width: 44, height: 44)
        .background(
          isHovering && !disabled ? Color.white.opacity(0.16) : Color.secondary.opacity(0.14),
          in: Circle()
        )
        .overlay(Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
        .contentShape(Circle())
    }
    .buttonStyle(.plain)
    .disabled(disabled)
    .onHover { isHovering = $0 }
    .accessibilityLabel(label)
  }
}
