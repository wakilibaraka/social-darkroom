import AppKit
import SwiftUI

public struct DarkroomCanvasView: View {
  @Bindable var store: DarkroomStore

  @State private var baseZoomScale: Double? = nil
  @State private var basePanOffset: CGSize? = nil
  @State private var dragCropOrigin: (x: Double, y: Double)? = nil
  @State private var swipePreviewOffset: CGFloat = 0
  @State private var isDraggingPan = false
  @State private var isHoveringSplit = false
  @State private var isHoldingOriginalButton = false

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

          GeometryReader { outerGeo in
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
                            .allowsHitTesting(false)

                          let x = geo.size.width * store.splitPosition
                          Rectangle()
                            .fill(Color.accentColor)
                            .frame(width: 2, height: geo.size.height)
                            .position(x: x, y: geo.size.height / 2)
                            .allowsHitTesting(false)

                          // Full-height 44pt transparent hit strip + 36pt handle for easy mouse & touch dragging
                          ZStack {
                            Color.clear
                              .frame(width: 44, height: geo.size.height)
                              .contentShape(Rectangle())
                            Image(systemName: "arrow.left.and.right")
                              .font(.system(size: 13, weight: .bold))
                              .foregroundStyle(.white)
                              .frame(width: 36, height: 36)
                              .background(Color.accentColor, in: Circle())
                              .shadow(color: .black.opacity(0.38), radius: 6, y: 2)
                          }
                          .position(x: x, y: geo.size.height / 2)
                          .onHover { hovering in
                            if hovering != isHoveringSplit {
                              isHoveringSplit = hovering
                              if hovering { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
                            }
                          }
                          .highPriorityGesture(
                            DragGesture(minimumDistance: 0, coordinateSpace: .named("canvasFrame"))
                              .onChanged { value in
                                let width = max(geo.size.width, 1)
                                store.splitPosition = min(max(value.location.x / width, 0.02), 0.98)
                              }
                          )
                          .accessibilityLabel("Before and after split divider")

                          HStack {
                            Text("BEFORE")
                              .font(.system(size: 11, weight: .semibold))
                              .padding(.horizontal, 8).padding(.vertical, 3)
                              .background(.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 4))
                              .foregroundStyle(.white)
                            Spacer()
                            Text("AFTER")
                              .font(.system(size: 11, weight: .semibold))
                              .padding(.horizontal, 8).padding(.vertical, 3)
                              .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 4))
                              .foregroundStyle(.white)
                          }
                          .padding(10)
                          .frame(maxHeight: .infinity, alignment: .top)
                          .allowsHitTesting(false)
                        }

                        if store.holdOriginal {
                          Text("ORIGINAL")
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 9).padding(.vertical, 4)
                            .background(.black.opacity(0.76), in: Capsule())
                            .foregroundStyle(.white)
                            .padding(10)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .allowsHitTesting(false)
                        }

                        if store.isReframeMode && !store.holdOriginal {
                          RuleOfThirdsGrid()
                            .stroke(Color.accentColor.opacity(0.72), lineWidth: 1)
                            .allowsHitTesting(false)

                          Text("REFRAME — DRAG OR ARROWS")
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 9).padding(.vertical, 4)
                            .background(Color.accentColor, in: Capsule())
                            .foregroundStyle(.white)
                            .padding(10)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                            .allowsHitTesting(false)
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
                      .coordinateSpace(name: "canvasFrame")
                    }
                  }
                  .clipShape(RoundedRectangle(cornerRadius: 6))
                  .shadow(color: .black.opacity(0.45), radius: 18, y: 8)
                  .scaleEffect(store.zoomScale)
                  .offset(
                    x: store.panOffset.width + swipePreviewOffset,
                    y: store.panOffset.height
                  )
                  .contentShape(Rectangle())
                  .onTapGesture(count: 2) {
                    withAnimation(.spring(duration: 0.24, bounce: 0.12)) {
                      store.toggleLoupeZoom()
                    }
                  }
                  .gesture(
                    MagnifyGesture()
                      .onChanged { value in
                        let start = baseZoomScale ?? store.zoomScale
                        if baseZoomScale == nil { baseZoomScale = start }
                        let clamped = min(max(start * Double(value.magnification), 1.0), 4.0)
                        store.zoomScale = clamped
                        store.panOffset = clampPan(store.panOffset, scale: clamped, container: outerGeo.size)
                      }
                      .onEnded { _ in
                        baseZoomScale = nil
                        if store.zoomScale <= 1.04 {
                          withAnimation(.spring(duration: 0.2)) {
                            store.resetZoom()
                          }
                        }
                      }
                  )
                  .gesture(canvasDragGesture(containerSize: outerGeo.size))
                  .onHover { hovering in
                    if store.zoomScale > 1.01 && !isHoveringSplit {
                      if hovering { NSCursor.openHand.set() } else { NSCursor.arrow.set() }
                    } else if store.isReframeMode && hovering && !isHoveringSplit {
                      NSCursor.crosshair.set()
                    } else if !hovering && !isHoveringSplit {
                      NSCursor.arrow.set()
                    }
                  }
                  .contextMenu {
                    photoContextMenu(for: item)
                  }
              } else {
                ProgressView("Rendering preview…")
              }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
          }
          .padding(.horizontal, 24)

          // Floating bottom darkroom HUD bar with comfortable mouse & touch hit targets
          darkroomHUDBar(for: item)
            .padding(.bottom, 14)
        }
      } else {
        EmptyStateDropView(store: store)
      }
    }
    .onDisappear {
      if isHoveringSplit {
        isHoveringSplit = false
        NSCursor.pop()
      }
      NSCursor.arrow.set()
    }
  }

  private func canvasDragGesture(containerSize: CGSize) -> some Gesture {
    DragGesture(minimumDistance: 6)
      .onChanged { value in
        if store.zoomScale > 1.01 {
          if basePanOffset == nil {
            basePanOffset = store.panOffset
            isDraggingPan = true
            NSCursor.closedHand.set()
          }
          let base = basePanOffset ?? .zero
          let proposed = CGSize(
            width: base.width + value.translation.width,
            height: base.height + value.translation.height
          )
          store.panOffset = clampPan(proposed, scale: store.zoomScale, container: containerSize)
        } else if store.isReframeMode, let item = store.selectedItem {
          if dragCropOrigin == nil {
            dragCropOrigin = (item.params.cropX, item.params.cropY)
            store.beginInteractionEdit()
          }
          guard let origin = dragCropOrigin else { return }
          // Natural reframe: dragging photo right/down moves the image inside the frame.
          let sensX = Double(max(containerSize.width * 0.65, 1))
          let sensY = Double(max(containerSize.height * 0.65, 1))
          let nx = min(max(origin.x - Double(value.translation.width) / sensX, 0), 1)
          let ny = min(max(origin.y - Double(value.translation.height) / sensY, 0), 1)
          store.updateSelectedParams(recordUndo: false) { p in
            p.cropX = nx
            p.cropY = ny
          }
        } else if !store.showSplitCompare {
          if abs(value.translation.width) > abs(value.translation.height) * 1.25 {
            swipePreviewOffset = max(-90, min(90, value.translation.width * 0.45))
          }
        }
      }
      .onEnded { value in
        if isDraggingPan {
          isDraggingPan = false
          basePanOffset = nil
          NSCursor.openHand.set()
          return
        }
        if dragCropOrigin != nil {
          dragCropOrigin = nil
          store.endInteractionEdit()
          return
        }
        if !store.showSplitCompare && store.zoomScale <= 1.01 {
          let tx = value.translation.width
          let ty = value.translation.height
          withAnimation(.spring(duration: 0.2)) {
            swipePreviewOffset = 0
          }
          if abs(tx) > 60 && abs(tx) > abs(ty) * 1.5 {
            store.stepSelection(tx < 0 ? 1 : -1)
          }
        }
      }
  }

  private func clampPan(_ proposed: CGSize, scale: Double, container: CGSize) -> CGSize {
    guard scale > 1.01 else { return .zero }
    let maxX = container.width * CGFloat(scale - 1.0) * 0.5
    let maxY = container.height * CGFloat(scale - 1.0) * 0.5
    return CGSize(
      width: min(max(proposed.width, -maxX), maxX),
      height: min(max(proposed.height, -maxY), maxY)
    )
  }

  @ViewBuilder
  private func darkroomHUDBar(for item: PhotoItem) -> some View {
    HStack(spacing: 4) {
      HUDIconButton(systemImage: "chevron.left", help: "Previous Photo (←)") {
        store.stepSelection(-1)
      }

      HStack(spacing: 5) {
        Text(item.params.look.label)
          .font(.system(size: 11.5, weight: .semibold))
          .lineLimit(1)
          .fixedSize(horizontal: true, vertical: false)

        if let c = item.carousel {
          Text("C\(c)")
            .font(.system(size: 10.5, weight: .bold))
            .padding(.horizontal, 5).padding(.vertical, 2)
            .background(Color.accentColor, in: Capsule())
            .foregroundStyle(.white)
        }
      }
      .padding(.horizontal, 4)
      .help("Output size: \(Int(store.previewOutputSize.width))×\(Int(store.previewOutputSize.height)) px")

      HUDIconButton(systemImage: "chevron.right", help: "Next Photo (→)") {
        store.stepSelection(1)
      }

      Divider().frame(height: 18).padding(.horizontal, 2)

      // Press-and-hold Original button (mouse + touch alternative to Spacebar)
      Image(systemName: store.holdOriginal ? "eye.fill" : "eye")
        .font(.system(size: 13.5, weight: .medium))
        .foregroundStyle(store.holdOriginal ? Color.accentColor : Color.primary)
        .frame(width: 32, height: 32)
        .background(
          isHoldingOriginalButton || store.holdOriginal ? Color.accentColor.opacity(0.2) : Color.clear,
          in: RoundedRectangle(cornerRadius: 8)
        )
        .contentShape(Rectangle())
        .gesture(
          DragGesture(minimumDistance: 0)
            .onChanged { _ in
              if !isHoldingOriginalButton {
                isHoldingOriginalButton = true
                store.holdOriginal = true
              }
            }
            .onEnded { _ in
              isHoldingOriginalButton = false
              store.holdOriginal = false
            }
        )
        .help("Hold to View Original (Space)")
        .accessibilityLabel("Hold to view original")

      HUDIconButton(
        systemImage: "square.split.2x1",
        isActive: store.showSplitCompare,
        help: "Before / After Split (\\)"
      ) {
        store.showSplitCompare.toggle()
      }

      HUDIconButton(
        systemImage: "crop",
        isActive: store.isReframeMode,
        help: "Reframe Crop (C)"
      ) {
        store.isReframeMode.toggle()
      }

      HUDIconButton(
        systemImage: "viewfinder",
        isActive: store.showSafeZone,
        help: "Safe Zone Guide (G)"
      ) {
        store.showSafeZone.toggle()
      }

      Button {
        withAnimation(.spring(duration: 0.2)) {
          store.toggleLoupeZoom()
        }
      } label: {
        Text("\(Int((store.zoomScale * 100).rounded()))%")
          .font(.system(size: 11.5, weight: .medium).monospacedDigit())
          .frame(minWidth: 44, minHeight: 28)
          .padding(.horizontal, 4)
          .background(store.zoomScale > 1.01 ? Color.accentColor.opacity(0.22) : Color.secondary.opacity(0.14), in: RoundedRectangle(cornerRadius: 7))
          .foregroundStyle(store.zoomScale > 1.01 ? Color.accentColor : .primary)
      }
      .buttonStyle(.plain)
      .help("Toggle 200% Loupe (Z / Double-click)")

      Divider().frame(height: 18).padding(.horizontal, 2)

      HUDIconButton(
        systemImage: item.flag == .pick ? "checkmark.circle.fill" : "checkmark.circle",
        tint: item.flag == .pick ? .green : .primary,
        isActive: item.flag == .pick,
        activeColor: .green,
        help: "Pick Photo (P)"
      ) {
        store.setFlag(item.flag == .pick ? .none : .pick, advance: false)
      }

      HUDIconButton(
        systemImage: item.flag == .reject ? "xmark.circle.fill" : "xmark.circle",
        tint: item.flag == .reject ? .red : .primary,
        isActive: item.flag == .reject,
        activeColor: .red,
        help: "Reject Photo (X)"
      ) {
        store.setFlag(item.flag == .reject ? .none : .reject, advance: false)
      }

      // Dedicated non-blocking Drag-Out Export pill
      HStack(spacing: 4) {
        Image(systemName: "arrow.up.forward.square")
          .font(.system(size: 12))
        Text("Drag")
          .font(.system(size: 11.5, weight: .medium))
      }
      .padding(.horizontal, 8)
      .frame(height: 28)
      .background(Color.secondary.opacity(0.16), in: RoundedRectangle(cornerRadius: 7))
      .contentShape(RoundedRectangle(cornerRadius: 7))
      .onHover { hovering in
        if hovering { store.prepareDragExportForSelected() }
      }
      .onDrag {
        NSItemProvider(object: store.cachedDragURL(for: item) as NSURL)
      }
      .help("Drag photo to Finder, Messages, or Instagram")

      HUDIconButton(
        systemImage: "questionmark.circle",
        help: "Keyboard, Mouse & Touch Guide (⌘/)"
      ) {
        store.showShortcutsSheet = true
      }

      if store.isRendering {
        ProgressView().controlSize(.mini).padding(.horizontal, 4)
      }
    }
    .padding(.horizontal, 8)
    .padding(.vertical, 5)
    .background(.ultraThinMaterial, in: Capsule())
    .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
    .shadow(color: .black.opacity(0.32), radius: 12, y: 4)
  }

  @ViewBuilder
  private func photoContextMenu(for item: PhotoItem) -> some View {
    Button("Pick (P)") { store.setFlag(.pick, for: item.id, advance: false) }
    Button("Reject (X)") { store.setFlag(.reject, for: item.id, advance: false) }
    Button("Clear Flag (U)") { store.setFlag(.none, for: item.id, advance: false) }
    Menu("Assign Carousel") {
      ForEach(1...4, id: \.self) { n in
        Button(item.carousel == n ? "Remove from Carousel \(n)" : "Add to Carousel \(n)") {
          store.toggleCarousel(n, for: item.id)
        }
      }
    }
    Divider()
    Button("Copy Grade (⌘⌥C)") { store.copyGrade() }
    Button("Paste Grade (⌘⌥V)") { store.pasteGrade() }
      .disabled(store.copiedGrade == nil)
    Button("Reset Grade (⌘⇧R)") { store.resetCurrentGrade() }
    Divider()
    Button("Zoom to Fit (⌘0)") { store.resetZoom() }
    Button(store.isReframeMode ? "Exit Reframe Mode" : "Reframe Crop (C)") {
      store.isReframeMode.toggle()
    }
    Divider()
    Button("Export Current Photo (⌘E)") { store.exportItem(item) }
    Button("Share…") { store.shareItem(item) }
    Button("Reveal in Finder") { store.revealInFinder(item) }
  }
}

private struct RuleOfThirdsGrid: Shape {
  func path(in rect: CGRect) -> Path {
    var path = Path()
    for i in 1...2 {
      let x = rect.minX + rect.width * CGFloat(i) / 3.0
      path.move(to: CGPoint(x: x, y: rect.minY))
      path.addLine(to: CGPoint(x: x, y: rect.maxY))
      let y = rect.minY + rect.height * CGFloat(i) / 3.0
      path.move(to: CGPoint(x: rect.minX, y: y))
      path.addLine(to: CGPoint(x: rect.maxX, y: y))
    }
    path.addRect(rect.insetBy(dx: 0.5, dy: 0.5))
    return path
  }
}

private struct HUDIconButton: View {
  let systemImage: String
  var tint: Color = .primary
  var isActive: Bool = false
  var activeColor: Color = .accentColor
  let help: String
  let action: () -> Void

  @State private var isHovering = false

  var body: some View {
    Button(action: action) {
      Image(systemName: systemImage)
        .font(.system(size: 13.5, weight: .medium))
        .foregroundStyle(isActive ? activeColor : tint)
        .frame(width: 32, height: 32)
        .background(
          isActive
            ? activeColor.opacity(0.20)
            : (isHovering ? Color.white.opacity(0.10) : Color.clear),
          in: RoundedRectangle(cornerRadius: 8)
        )
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .onHover { isHovering = $0 }
    .help(help)
    .accessibilityLabel(help)
  }
}

public struct EmptyStateDropView: View {
  @Bindable var store: DarkroomStore
  @State private var isTargeted = false

  public var body: some View {
    VStack(spacing: 14) {
      BrandLogoView(size: 80)

      VStack(spacing: 4) {
        Text("Social Darkroom")
          .font(.title.weight(.semibold))
        Text("Drop a folder of photos or an AI-generated recipe.json to begin.")
          .font(.subheadline)
          .foregroundStyle(.secondary)
        Text("Metal GPU  •  sRGB ICC  •  33-pt .cube LUT Baker")
          .font(.caption)
          .foregroundStyle(.tertiary)
      }

      HStack(spacing: 12) {
        Button {
          store.openPicturesFolder()
        } label: {
          Label("Open Pictures", systemImage: "photo.on.rectangle.angled")
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)

        Button("Open Folder…") {
          store.openFolderPanel()
        }
        .buttonStyle(.bordered)
        .controlSize(.large)

        Button("Open AI Recipe…") {
          store.openRecipePanel()
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
      }
      .padding(.top, 4)

      if !store.recentFolders.isEmpty {
        VStack(spacing: 6) {
          Text("Recent Folders")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
          HStack(spacing: 8) {
            ForEach(store.recentFolders.prefix(4), id: \.path) { folder in
              Button {
                store.loadFolder(folder)
              } label: {
                Label(folder.lastPathComponent, systemImage: "folder")
                  .font(.caption)
                  .lineLimit(1)
              }
              .buttonStyle(.bordered)
              .controlSize(.small)
            }
          }
        }
        .padding(.top, 6)
      }

      Text("Keys: ←/→ step • A auto enhance • Space original • Z zoom • C reframe • \\ split • P/X cull • ⌘/ guide")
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
