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
        .navigationSplitViewColumnWidth(min: 170, ideal: 196, max: 260)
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
          Text(msg)
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.accentColor.opacity(0.65), lineWidth: 1))
            .padding(.bottom, 64)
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
          .padding(.bottom, 108)
        }
      }
      .animation(.easeOut(duration: 0.18), value: store.statusToast)
      .inspector(isPresented: $store.showInspector) {
        InspectorPanelView(store: store)
      }
    }
    .navigationTitle(store.selectedItem?.filename ?? "Social Darkroom")
    .navigationSubtitle(store.sourceLabel)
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
            Label(m.label, systemImage: m.symbol).tag(m)
          }
        }
        .pickerStyle(.segmented)
        .frame(width: 280)
      }

      ToolbarItemGroup(placement: .primaryAction) {
        Button {
          if let item = store.selectedItem, let url = store.makeShareFileURL(for: item) {
            let picker = NSSharingServicePicker(items: [url])
            if let window = NSApp.keyWindow, let view = window.contentView {
              picker.show(relativeTo: NSRect(x: view.bounds.midX, y: view.bounds.maxY - 48, width: 1, height: 1), of: view, preferredEdge: .minY)
            }
          }
        } label: {
          Label("Share", systemImage: "square.and.arrow.up")
        }
        .disabled(store.selectedItem == nil || store.isExporting)
        .help("Share via AirDrop / Messages / Social")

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
    .frame(minWidth: 1120, minHeight: 720)
    .preferredColorScheme(.dark)
  }
}
