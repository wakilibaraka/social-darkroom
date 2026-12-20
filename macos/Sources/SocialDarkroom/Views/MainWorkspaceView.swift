import AppKit
import SwiftUI

public struct MainWorkspaceView: View {
  @Bindable var store: DarkroomStore

  public init(store: DarkroomStore) {
    self.store = store
  }

  public var body: some View {
    NavigationSplitView {
      FilmstripSidebarView(store: store)
        .navigationSplitViewColumnWidth(min: 196, ideal: 214, max: 280)
    } detail: {
      ZStack(alignment: .bottom) {
        switch store.workspaceMode {
        case .darkroom:
          DarkroomCanvasView(store: store)
        case .grid:
          InstagramGridSimulatorView(store: store)
        case .carousel:
          CarouselSimulatorView(store: store)
        }

        if let msg = store.statusToast {
          HStack(spacing: 10) {
            Text(msg)
              .font(.system(size: 12, weight: .medium))
            if store.toastShowsReveal && store.lastExportedURL != nil {
              Button("Reveal") {
                store.revealLastExport()
              }
              .font(.system(size: 11.5, weight: .semibold))
              .buttonStyle(.borderedProminent)
              .controlSize(.mini)
            }
          }
          .padding(.horizontal, 14)
          .padding(.vertical, 7)
          .background(.ultraThinMaterial, in: Capsule())
          .overlay(Capsule().strokeBorder(Color.accentColor.opacity(0.65), lineWidth: 1))
          .padding(.bottom, 84)
          .allowsHitTesting(store.toastShowsReveal)
          .transition(.move(edge: .bottom).combined(with: .opacity))
        }

        if let prog = store.exportProgress {
          HStack(spacing: 10) {
            ProgressView(value: prog)
              .frame(width: 180)
            Text("Exporting \(Int(prog * 100))%")
              .font(.caption.monospacedDigit())
          }
          .padding(.horizontal, 14)
          .padding(.vertical, 8)
          .background(.ultraThinMaterial, in: Capsule())
          .padding(.bottom, 118)
        }
      }
      .animation(.easeOut(duration: 0.18), value: store.statusToast)
      .inspector(isPresented: $store.showInspector) {
        InspectorPanelView(store: store)
      }
    }
    .navigationTitle(store.selectedItem?.filename ?? "Social Darkroom")
    .navigationSubtitle(
      store.previewOutputSize.width > 0
        ? "\(store.sourceLabel) • \(Int(store.previewOutputSize.width))×\(Int(store.previewOutputSize.height))"
        : store.sourceLabel
    )
    .toolbar {
      ToolbarItemGroup(placement: .navigation) {
        Button { store.openFolderPanel() } label: {
          Label("Open Folder", systemImage: "folder")
        }
        .help("Open Photo Folder (⌘O)")

        Button { store.openRecipePanel() } label: {
          Label("Open Recipe", systemImage: "doc.text")
        }
        .help("Open AI Recipe JSON (⌘⇧O)")
      }

      ToolbarItem(placement: .principal) {
        Picker("Mode", selection: $store.workspaceMode) {
          ForEach(WorkspaceMode.allCases) { m in
            Text(m.label).tag(m)
          }
        }
        .pickerStyle(.segmented)
        .frame(width: 320)
        .help("Switch Workspace (⌘1 Darkroom / ⌘2 IG Grid / ⌘3 Carousel)")
      }

      ToolbarItemGroup(placement: .primaryAction) {
        Menu {
          Button("Copy Graded Photo to Clipboard (⌘⇧C)") {
            store.copyGradedImageToClipboard()
          }
          Button("Share via AirDrop / Messages / Photos…") {
            if let item = store.selectedItem {
              store.shareItem(item)
            }
          }
          Divider()
          Button("Export Current Photo (⌘E)") {
            store.exportCurrent()
          }
          Button("Export Picks / Batch… (⌘⇧E)") {
            store.exportBatch()
          }
          .disabled(store.items.isEmpty)
          if store.lastExportedURL != nil {
            Divider()
            Button("Reveal Last Export in Finder") {
              store.revealLastExport()
            }
          }
        } label: {
          Label("Share", systemImage: "square.and.arrow.up")
        }
        .disabled(store.selectedItem == nil || store.isExporting)
        .help("Copy, Share, or Export Photo")

        Button { store.exportCurrent() } label: {
          Label("Export", systemImage: "square.and.arrow.down")
        }
        .disabled(store.selectedItem == nil || store.isExporting)
        .help("Export Current Photo (⌘E)")

        Button { store.exportBatch() } label: {
          Label("Export Batch", systemImage: "square.and.arrow.down.on.square")
        }
        .disabled(store.items.isEmpty || store.isExporting)
        .help("Export All Picks / Batch (⌘⇧E)")

        Button { store.showInspector.toggle() } label: {
          Label("Inspector", systemImage: "sidebar.right")
        }
        .help("Toggle Inspector (⌘I)")
      }
    }
    .sheet(isPresented: $store.showShortcutsSheet) {
      ShortcutsGuideView {
        store.showShortcutsSheet = false
      }
    }
    .sheet(isPresented: $store.showSaveTemplateSheet) {
      SaveTemplateSheetView(
        suggestedName: store.selectedItem.map { "\($0.params.look.label) \($0.params.platform.shortLabel)" } ?? "My Template",
        onCancel: { store.showSaveTemplateSheet = false },
        onSave: { name in
          store.saveCurrentAsTemplate(name: name)
          store.showSaveTemplateSheet = false
        }
      )
    }
    .frame(minWidth: 1120, minHeight: 720)
    .preferredColorScheme(.dark)
  }
}

private struct ShortcutsGuideView: View {
  let onDismiss: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack(spacing: 12) {
        BrandLogoView(size: 36)
        VStack(alignment: .leading, spacing: 2) {
          Text("Keyboard, Mouse & Touch Guide")
            .font(.title3.weight(.semibold))
          Text("Designed for fast culling, direct manipulation, and trackpad gestures.")
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        Spacer()
        Button("Done") { onDismiss() }
          .keyboardShortcut(.cancelAction)
          .buttonStyle(.borderedProminent)
      }

      Divider()

      HStack(alignment: .top, spacing: 24) {
        shortcutColumn("Keyboard") {
          row("← / → (↑ / ↓ Grid)", "Step photo / slide / grid row")
          row("Return", "Open Grid/Carousel item in Darkroom")
          row("Space (hold)", "View original ungraded photo")
          row("A", "Auto Enhance (undoable)")
          row("P / X / U", "Pick / Reject / Clear flag")
          row("1 – 4", "Toggle Carousel deck assignment")
          row("[ / ]", "Previous / Next film look")
          row("⌘[ / ⌘]", "Rotate 90° left / right")
          row("\\  /  G  /  C", "Split compare / Safe zone / Reframe")
          row("Z  /  ⌘+ / ⌘- / ⌘0", "200% loupe / Zoom / Fit")
          row("⌘1 / ⌘2 / ⌘3", "Darkroom / IG Grid / Carousel")
          row("⌘F  /  ⌘⇧P", "Search photos / Open Pictures")
          row("⌘Z / ⌘⇧Z", "Undo / Redo grade")
          row("⌘⌥C / ⌘⌥V / ⌘⇧R", "Copy / Paste / Reset grade")
          row("⌘⇧C / ⌘E / ⌘⇧E", "Copy image / Export / Batch picks")
          row("Esc", "Exit guide, reframe, or zoom")
        }

        shortcutColumn("Mouse & Trackpad / Touch") {
          row("Pinch (2 fingers)", "Smooth zoom 100% – 400%")
          row("Two-finger swipe", "Flick prev / next photo or slide")
          row("Double-click / tap", "Toggle 200% loupe (Darkroom) / Edit (Grid)")
          row("Drag on zoomed photo", "Pan around the image")
          row("Drag in Reframe mode", "Reposition crop inside frame")
          row("Drag Split divider", "Slide anywhere along the 44pt bar")
          row("Hold Eye button", "Touch/mouse original preview")
          row("Right-click anywhere", "Quick cull, carousel, grade & Finder menu")
          row("Drag ‘Drag’ pill", "Export photo to Finder / Messages")
          row("Slider reset icon", "1-tap reset (or double-click label)")
        }
      }
    }
    .padding(24)
    .frame(width: 700)
  }

  private func shortcutColumn<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(title.uppercased())
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(Color.accentColor)
        .tracking(0.5)
      content()
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func row(_ key: String, _ desc: String) -> some View {
    HStack(alignment: .top, spacing: 10) {
      Text(key)
        .font(.system(size: 11, weight: .semibold).monospaced())
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Color.secondary.opacity(0.18), in: RoundedRectangle(cornerRadius: 4))
        .frame(width: 152, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
      Text(desc)
        .font(.system(size: 11.5))
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
  }
}

private struct SaveTemplateSheetView: View {
  let suggestedName: String
  let onCancel: () -> Void
  let onSave: (String) -> Void

  @State private var name: String = ""

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Save Custom Template")
        .font(.headline)
      Text("Saves the current look, platform framing, border, tone, and finishing sliders for 1-click reuse.")
        .font(.caption)
        .foregroundStyle(.secondary)

      TextField("Template name", text: $name)
        .textFieldStyle(.roundedBorder)
        .onSubmit {
          if !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            onSave(name)
          }
        }

      HStack {
        Spacer()
        Button("Cancel") { onCancel() }
          .keyboardShortcut(.cancelAction)
        Button("Save Template") { onSave(name) }
          .keyboardShortcut(.defaultAction)
          .buttonStyle(.borderedProminent)
          .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      }
    }
    .padding(20)
    .frame(width: 380)
    .onAppear {
      name = suggestedName
    }
  }
}
