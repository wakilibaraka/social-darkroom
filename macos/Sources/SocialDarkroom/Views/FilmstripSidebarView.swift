import AppKit
import SwiftUI

public struct FilmstripSidebarView: View {
  @Bindable var store: DarkroomStore
  @FocusState private var isSearchFocused: Bool

  public init(store: DarkroomStore) {
    self.store = store
  }

  public var body: some View {
    VStack(spacing: 0) {
      // Search & Subfolder filter (for large ~/Pictures libraries)
      VStack(spacing: 6) {
        HStack(spacing: 6) {
          Image(systemName: "magnifyingglass")
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
          TextField("Search photos…", text: $store.searchQuery)
            .textFieldStyle(.plain)
            .font(.system(size: 11.5))
            .focused($isSearchFocused)
          if !store.searchQuery.isEmpty {
            Button {
              store.searchQuery = ""
            } label: {
              Image(systemName: "xmark.circle.fill")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Clear search")
          }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color.secondary.opacity(0.14), in: RoundedRectangle(cornerRadius: 7))

        if store.availableSubfolders.count > 1 {
          Picker("Folder", selection: $store.selectedSubfolder) {
            Text("All Folders (\(store.items.count))").tag("All")
            ForEach(store.availableSubfolders, id: \.self) { folder in
              Text("\(folder) (\(store.subfolderCount(folder)))").tag(folder)
            }
          }
          .labelsHidden()
          .controlSize(.small)
        }
      }
      .padding(.horizontal, 10)
      .padding(.top, 8)
      .padding(.bottom, 4)
      .onChange(of: store.focusSearchTrigger) { _, _ in
        isSearchFocused = true
      }

      // Always-visible 2-row filter bar (no clipped horizontal overflow)
      VStack(spacing: 5) {
        HStack(spacing: 5) {
          FilterPillButton(
            title: "All",
            count: store.items.count,
            isSelected: store.sidebarFilter == .all
          ) { store.sidebarFilter = .all }

          FilterPillButton(
            title: "Picks",
            count: store.picksCount,
            isSelected: store.sidebarFilter == .picks
          ) { store.sidebarFilter = .picks }

          FilterPillButton(
            title: "Rej",
            count: store.items.filter { $0.flag == .reject }.count,
            isSelected: store.sidebarFilter == .rejected
          ) { store.sidebarFilter = .rejected }
        }

        HStack(spacing: 5) {
          ForEach(1...4, id: \.self) { n in
            let count = store.items.filter { $0.carousel == n }.count
            FilterPillButton(
              title: "C\(n)",
              count: count > 0 ? count : nil,
              isSelected: store.sidebarFilter == .carousel(n),
              compact: true
            ) { store.sidebarFilter = .carousel(n) }
          }
        }
      }
      .padding(.horizontal, 10)
      .padding(.vertical, 8)

      Divider()

      if store.isLoadingFolder {
        VStack(spacing: 10) {
          ProgressView()
          Text("Scanning photos…")
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else if store.filteredItems.isEmpty {
        ContentUnavailableView(
          "No Photos",
          systemImage: "photo.on.rectangle",
          description: Text(store.items.isEmpty ? "Open a folder or AI recipe." : "No frames match this filter.")
        )
      } else {
        ScrollViewReader { proxy in
          List(store.filteredItems, selection: Binding(
            get: { store.selectedID },
            set: { if let id = $0 { store.select(id) } }
          )) { item in
            FilmstripRowView(
              item: item,
              thumb: store.thumbnails[item.id],
              isSelected: item.id == store.selectedID,
              canPasteGrade: store.copiedGrade != nil,
              onShareURL: { store.cachedDragURL(for: item) },
              onDoubleClick: {
                store.select(item.id)
                store.workspaceMode = .darkroom
              },
              onPick: { store.setFlag(.pick, for: item.id, advance: false) },
              onReject: { store.setFlag(.reject, for: item.id, advance: false) },
              onClearFlag: { store.setFlag(.none, for: item.id, advance: false) },
              onToggleCarousel: { n in store.toggleCarousel(n, for: item.id) },
              onCopyGrade: {
                store.select(item.id)
                store.copyGrade()
              },
              onPasteGrade: { store.pasteGrade(to: item.id) },
              onExport: { store.exportItem(item) },
              onReveal: { store.revealInFinder(item) }
            )
            .tag(item.id)
            .listRowInsets(EdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8))
            .listRowSeparator(.hidden)
          }
          .listStyle(.sidebar)
          .onChange(of: store.selectedID) { _, newID in
            if let newID {
              withAnimation(.easeOut(duration: 0.15)) {
                proxy.scrollTo(newID, anchor: .center)
              }
            }
          }
        }
      }

      Divider()
      HStack {
        Text("\(store.filteredItems.count) shown")
        Spacer()
        Text("\(store.picksCount) picked")
      }
      .font(.caption2)
      .foregroundStyle(.secondary)
      .padding(.horizontal, 12)
      .padding(.vertical, 6)
    }
  }
}

private struct FilterPillButton: View {
  let title: String
  var count: Int? = nil
  let isSelected: Bool
  var compact: Bool = false
  let action: () -> Void

  @State private var isHovering = false

  var body: some View {
    Button(action: action) {
      HStack(spacing: 3) {
        Text(title)
          .font(.system(size: compact ? 11 : 11.5, weight: isSelected ? .semibold : .medium))
          .lineLimit(1)
        if let count, count > 0, !compact {
          Text("\(count)")
            .font(.system(size: 10, weight: .medium).monospacedDigit())
            .opacity(0.75)
        }
      }
      .frame(maxWidth: .infinity, minHeight: compact ? 25 : 27)
      .background(
        isSelected
          ? Color.accentColor.opacity(0.24)
          : (isHovering ? Color.secondary.opacity(0.24) : Color.secondary.opacity(0.14)),
        in: Capsule()
      )
      .overlay(
        Capsule()
          .strokeBorder(isSelected ? Color.accentColor.opacity(0.55) : Color.clear, lineWidth: 1)
      )
      .foregroundStyle(isSelected ? Color.accentColor : Color.primary.opacity(0.82))
      .contentShape(Capsule())
    }
    .buttonStyle(.plain)
    .onHover { isHovering = $0 }
    .accessibilityAddTraits(isSelected ? .isSelected : [])
    .accessibilityLabel(count.map { "\(title), \($0) photos" } ?? title)
  }
}

private struct FilmstripRowView: View {
  let item: PhotoItem
  let thumb: CGImage?
  let isSelected: Bool
  let canPasteGrade: Bool
  let onShareURL: () -> URL
  let onDoubleClick: () -> Void
  let onPick: () -> Void
  let onReject: () -> Void
  let onClearFlag: () -> Void
  let onToggleCarousel: (Int) -> Void
  let onCopyGrade: () -> Void
  let onPasteGrade: () -> Void
  let onExport: () -> Void
  let onReveal: () -> Void

  @State private var isHovering = false

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      ZStack(alignment: .topTrailing) {
        if let cg = thumb {
          Color.clear
            .frame(height: 98)
            .overlay {
              Image(decorative: cg, scale: 1.0)
                .resizable()
                .scaledToFill()
            }
            .clipped()
        } else {
          Rectangle()
            .fill(Color.secondary.opacity(0.15))
            .frame(height: 98)
            .overlay(ProgressView().controlSize(.small))
        }

        HStack(spacing: 4) {
          if let c = item.carousel {
            Text("C\(c)")
              .font(.system(size: 10.5, weight: .bold))
              .padding(.horizontal, 5)
              .padding(.vertical, 2)
              .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 4))
              .foregroundStyle(.white)
          }
          if item.flag == .pick {
            Image(systemName: "checkmark.circle.fill")
              .foregroundStyle(.green)
              .background(Circle().fill(Color.black.opacity(0.7)))
          } else if item.flag == .reject {
            Image(systemName: "xmark.circle.fill")
              .foregroundStyle(.red)
              .background(Circle().fill(Color.black.opacity(0.7)))
          }
          if item.isExported {
            Image(systemName: "arrow.down.circle.fill")
              .foregroundStyle(.cyan)
              .background(Circle().fill(Color.black.opacity(0.7)))
          }
        }
        .padding(5)
      }
      .clipShape(RoundedRectangle(cornerRadius: 6))
      .overlay(
        RoundedRectangle(cornerRadius: 6)
          .strokeBorder(
            isSelected
              ? Color.accentColor
              : (isHovering ? Color.white.opacity(0.28) : Color.clear),
            lineWidth: isSelected ? 2 : 1
          )
      )

      Text(item.filename)
        .font(.system(size: 11))
        .lineLimit(1)
        .truncationMode(.middle)
        .foregroundStyle(item.flag == .reject ? .secondary : .primary)
    }
    .opacity(item.flag == .reject ? 0.55 : 1.0)
    .contentShape(Rectangle())
    .onHover { isHovering = $0 }
    .simultaneousGesture(TapGesture(count: 2).onEnded { onDoubleClick() })
    .onDrag {
      NSItemProvider(object: onShareURL() as NSURL)
    }
    .contextMenu {
      Button("Edit in Darkroom") { onDoubleClick() }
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
      Button("Copy Grade") { onCopyGrade() }
      Button("Paste Grade") { onPasteGrade() }
        .disabled(!canPasteGrade)
      Divider()
      Button("Export Photo") { onExport() }
      Button("Reveal in Finder") { onReveal() }
    }
  }
}
