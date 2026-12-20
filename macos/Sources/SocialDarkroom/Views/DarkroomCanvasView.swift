import AppKit
import SwiftUI

public struct DarkroomCanvasView: View {
  @Bindable var store: DarkroomStore

  public init(store: DarkroomStore) {
    self.store = store
  }

  public var body: some View {
    ZStack {
      Color(nsColor: .underPageBackgroundColor)
        .ignoresSafeArea()

      if let item = store.selectedItem {
        VStack(spacing: 12) {
          Spacer(minLength: 8)

          ZStack {
            if let after = store.previewAfter {
              let displayed = store.holdOriginal ? (store.previewBefore ?? after) : after
              Image(decorative: displayed, scale: 1.0)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .overlay {
                  GeometryReader { geo in
                    ZStack {
                      if store.showSplitCompare && !store.holdOriginal, let before = store.previewBefore {
                        Image(decorative: before, scale: 1.0)
                          .resizable()
                          .aspectRatio(contentMode: .fit)
                          .frame(width: geo.size.width, height: geo.size.height)
                          .mask(alignment: .leading) {
                            Rectangle()
                              .frame(width: geo.size.width * store.splitPosition)
                          }

                        // Split divider line & handle
                        let x = geo.size.width * store.splitPosition
                        Rectangle()
                          .fill(Color.accentColor)
                          .frame(width: 2, height: geo.size.height)
                          .position(x: x, y: geo.size.height / 2)

                        Image(systemName: "arrow.left.and.right")
                          .font(.system(size: 11, weight: .bold))
                          .foregroundStyle(.black)
                          .frame(width: 26, height: 26)
                          .background(Color.accentColor, in: Circle())
                          .position(x: x, y: geo.size.height / 2)
                          .gesture(
                            DragGesture(minimumDistance: 0)
                              .onChanged { value in
                                store.splitPosition = min(max(value.location.x / max(geo.size.width, 1), 0.02), 0.98)
                              }
                          )
                          .accessibilityLabel("Before and after split divider")

                        HStack {
                          Text("BEFORE")
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(.black.opacity(0.68), in: RoundedRectangle(cornerRadius: 4))
                            .foregroundStyle(.white)
                          Spacer()
                          Text("AFTER")
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 4))
                            .foregroundStyle(.black)
                        }
                        .padding(10)
                        .frame(maxHeight: .infinity, alignment: .top)
                        .allowsHitTesting(false)
                      }

                      if store.holdOriginal {
                        Text("ORIGINAL")
                          .font(.system(size: 11, weight: .semibold))
                          .padding(.horizontal, 8).padding(.vertical, 4)
                          .background(.black.opacity(0.72), in: Capsule())
                          .foregroundStyle(.white)
                          .padding(10)
                          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                      }

                      if store.showSafeZone {
                        Rectangle()
                          .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [6, 4]))
                          .foregroundStyle(Color.accentColor.opacity(0.8))
                          .padding(.vertical, geo.size.height * 0.10)
                          .padding(.horizontal, geo.size.width * 0.08)
                          .allowsHitTesting(false)
                      }
                    }
                  }
                }
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .shadow(color: .black.opacity(0.45), radius: 18, y: 8)
                .onDrag {
                  if let shareURL = store.makeShareFileURL(for: item) {
                    return NSItemProvider(object: shareURL as NSURL)
                  }
                  return NSItemProvider(object: item.url as NSURL)
                }
            } else {
              ProgressView("Rendering preview…")
            }
          }
          .padding(.horizontal, 24)

          // Floating bottom darkroom HUD bar (Liquid Glass / ultraThinMaterial)
          HStack(spacing: 12) {
            Button {
              store.stepSelection(-1)
            } label: {
              Image(systemName: "chevron.left")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Previous photo")

            Text(item.params.look.label)
              .font(.system(size: 12, weight: .semibold))
            Text("•")
              .foregroundStyle(.secondary)
            Text("\(Int(store.previewOutputSize.width))×\(Int(store.previewOutputSize.height))")
              .font(.system(size: 12).monospacedDigit())
              .foregroundStyle(.secondary)

            if item.flag == .pick {
              Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            } else if item.flag == .reject {
              Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
            }
            if let c = item.carousel {
              Text("C\(c)")
                .font(.system(size: 11, weight: .bold))
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(Color.accentColor.opacity(0.25), in: Capsule())
                .foregroundStyle(Color.accentColor)
            }

            Divider().frame(height: 16)

            Button {
              store.showSplitCompare.toggle()
            } label: {
              Label("Split", systemImage: "square.split.2x1")
                .labelStyle(.iconOnly)
            }
            .buttonStyle(.borderless)
            .foregroundStyle(store.showSplitCompare ? Color.accentColor : .primary)
            .help("Toggle Before/After Split (\\)")

            Button {
              store.showSafeZone.toggle()
            } label: {
              Label("Safe Zone", systemImage: "viewfinder")
                .labelStyle(.iconOnly)
            }
            .buttonStyle(.borderless)
            .foregroundStyle(store.showSafeZone ? Color.accentColor : .primary)
            .help("Toggle Safe Zone Overlay (G)")

            Button {
              store.stepSelection(1)
            } label: {
              Image(systemName: "chevron.right")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Next photo")

            if store.isRendering {
              ProgressView().controlSize(.mini)
            }
          }
          .padding(.horizontal, 14)
          .padding(.vertical, 8)
          .background(.ultraThinMaterial, in: Capsule())
          .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
          .padding(.bottom, 14)
        }
      } else {
        EmptyStateDropView(store: store)
      }
    }
  }
}

public struct EmptyStateDropView: View {
  @Bindable var store: DarkroomStore
  @State private var isTargeted = false

  public var body: some View {
    VStack(spacing: 16) {
      Image(systemName: "camera.aperture")
        .font(.system(size: 48, weight: .light))
        .foregroundStyle(Color.accentColor)

      Text("Social Darkroom")
        .font(.title.weight(.semibold))
      Text("Drop a folder of photos or an AI-generated recipe.json to begin.")
        .font(.subheadline)
        .foregroundStyle(.secondary)

      HStack(spacing: 12) {
        Button("Open Folder…") {
          store.openFolderPanel()
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)

        Button("Open AI Recipe…") {
          store.openRecipePanel()
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
      }
      .padding(.top, 4)

      Text("Keys: ←/→ step • Space original • \\ split • P pick • X reject • 1–4 carousel • ⌘⌥C/V grade")
        .font(.caption)
        .foregroundStyle(.tertiary)
        .padding(.top, 10)
    }
    .padding(48)
    .background(
      RoundedRectangle(cornerRadius: 16)
        .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
        .foregroundStyle(isTargeted ? Color.accentColor : Color.secondary.opacity(0.28))
    )
    .padding(32)
    .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
      guard let first = providers.first else { return false }
      _ = first.loadObject(ofClass: URL.self) { url, _ in
        guard let url else { return }
        Task { @MainActor in
          var isDir: ObjCBool = false
          if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
            store.loadFolder(url)
          } else if url.pathExtension.lowercased() == "json" {
            store.loadRecipe(url)
          } else {
            store.loadFolder(url.deletingLastPathComponent())
          }
        }
      }
      return true
    }
  }
}
