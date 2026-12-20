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
            Text("Preview color harmony, spacing, and 3:4 grid crops before posting.")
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
            let cg = store.gridPreviews[item.id] ?? store.thumbnails[item.id]
            Button {
              store.select(item.id)
              store.workspaceMode = .darkroom
            } label: {
              ZStack(alignment: .topTrailing) {
                if let cg {
                  Image(decorative: cg, scale: 1.0)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(height: 280)
                    .clipped()
                } else {
                  Rectangle()
                    .fill(Color.secondary.opacity(0.15))
                    .frame(height: 280)
                }
                if let c = item.carousel {
                  Text("C\(c)")
                    .font(.system(size: 11, weight: .bold))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Color.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 4))
                    .foregroundStyle(.white)
                    .padding(6)
                }
              }
              .aspectRatio(3.0 / 4.0, contentMode: .fit)
              .background(Color.black)
              .clipped()
            }
            .buttonStyle(.plain)
            .onAppear {
              if store.gridPreviews[item.id] == nil {
                store.refreshGridPreview(for: item)
              }
            }
            .help("Click to edit \(item.filename)")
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

public struct CarouselSimulatorView: View {
  @Bindable var store: DarkroomStore
  @State private var slideIndex: Int = 0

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
            Text("Carousel \(n)").tag(n)
          }
        }
        .pickerStyle(.segmented)
        .frame(width: 340)
        .onChange(of: store.activeCarouselDeck) { _, _ in slideIndex = 0 }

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
        let safeIdx = min(max(slideIndex, 0), deckItems.count - 1)
        let current = deckItems[safeIdx]
        let cg = store.gridPreviews[current.id] ?? store.thumbnails[current.id]

        HStack(spacing: 18) {
          Button {
            slideIndex = max(0, safeIdx - 1)
          } label: {
            Image(systemName: "chevron.left.circle.fill")
              .font(.system(size: 30))
          }
          .buttonStyle(.borderless)
          .disabled(safeIdx == 0)

          VStack(spacing: 10) {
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
              }

              Text("\(safeIdx + 1)/\(deckItems.count)")
                .font(.system(size: 11, weight: .semibold))
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(.black.opacity(0.72), in: Capsule())
                .foregroundStyle(.white)
                .padding(10)
            }
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .shadow(color: .black.opacity(0.45), radius: 18, y: 8)
            .onAppear {
              if store.gridPreviews[current.id] == nil {
                store.refreshGridPreview(for: current)
              }
            }
            .onChange(of: safeIdx) { _, _ in
              let item = deckItems[min(slideIndex, deckItems.count - 1)]
              if store.gridPreviews[item.id] == nil { store.refreshGridPreview(for: item) }
            }

            // Slide indicator dots
            HStack(spacing: 6) {
              ForEach(deckItems.indices, id: \.self) { i in
                Circle()
                  .fill(i == safeIdx ? Color.accentColor : Color.secondary.opacity(0.4))
                  .frame(width: i == safeIdx ? 8 : 6, height: i == safeIdx ? 8 : 6)
                  .onTapGesture { slideIndex = i }
              }
            }

            HStack {
              Text(current.filename)
                .font(.caption)
                .foregroundStyle(.secondary)
              Button("Edit Slide") {
                store.select(current.id)
                store.workspaceMode = .darkroom
              }
              .buttonStyle(.link)
              .font(.caption)
            }
          }

          Button {
            slideIndex = min(deckItems.count - 1, safeIdx + 1)
          } label: {
            Image(systemName: "chevron.right.circle.fill")
              .font(.system(size: 30))
          }
          .buttonStyle(.borderless)
          .disabled(safeIdx >= deckItems.count - 1)
        }
      }
      Spacer(minLength: 8)
    }
    .padding(24)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color(nsColor: .underPageBackgroundColor))
  }
}
