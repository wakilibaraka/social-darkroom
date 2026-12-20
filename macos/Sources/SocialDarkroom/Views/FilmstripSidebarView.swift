import AppKit
import SwiftUI

public struct FilmstripSidebarView: View {
  @Bindable var store: DarkroomStore

  public init(store: DarkroomStore) {
    self.store = store
  }

  private let filterOptions: [SidebarFilter] = [
    .all, .picks, .carousel(1), .carousel(2), .carousel(3), .carousel(4), .rejected,
  ]

  public var body: some View {
    VStack(spacing: 0) {
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 5) {
          ForEach(filterOptions, id: \.self) { opt in
            Button {
              store.sidebarFilter = opt
            } label: {
              Text(opt.label)
                .font(.caption.weight(.medium))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                  store.sidebarFilter == opt ? Color.accentColor.opacity(0.22) : Color.secondary.opacity(0.14),
                  in: Capsule()
                )
                .foregroundStyle(store.sidebarFilter == opt ? Color.accentColor : Color.secondary)
            }
            .buttonStyle(.plain)
          }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
      }

      Divider()

      if store.filteredItems.isEmpty {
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
              onShareURL: { store.makeShareFileURL(for: item) }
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

private struct FilmstripRowView: View {
  let item: PhotoItem
  let thumb: CGImage?
  let isSelected: Bool
  let onShareURL: () -> URL?

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      ZStack(alignment: .topTrailing) {
        if let cg = thumb {
          Image(decorative: cg, scale: 1.0)
            .resizable()
            .aspectRatio(contentMode: .fill)
            .frame(height: 98)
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
              .font(.system(size: 11, weight: .semibold))
              .padding(.horizontal, 5)
              .padding(.vertical, 2)
              .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 4))
              .foregroundStyle(.black)
          }
          if item.flag == .pick {
            Image(systemName: "checkmark.circle.fill")
              .foregroundStyle(.green)
              .background(Circle().fill(Color.black.opacity(0.65)))
          } else if item.flag == .reject {
            Image(systemName: "xmark.circle.fill")
              .foregroundStyle(.red)
              .background(Circle().fill(Color.black.opacity(0.65)))
          }
          if item.isExported {
            Image(systemName: "arrow.down.circle.fill")
              .foregroundStyle(.cyan)
              .background(Circle().fill(Color.black.opacity(0.65)))
          }
        }
        .padding(5)
      }
      .clipShape(RoundedRectangle(cornerRadius: 6))
      .overlay(
        RoundedRectangle(cornerRadius: 6)
          .strokeBorder(isSelected ? Color.accentColor : Color.clear, lineWidth: 2)
      )

      Text(item.filename)
        .font(.system(size: 11))
        .lineLimit(1)
        .truncationMode(.middle)
        .foregroundStyle(item.flag == .reject ? .secondary : .primary)
    }
    .opacity(item.flag == .reject ? 0.55 : 1.0)
    .contentShape(Rectangle())
    .onDrag {
      if let url = onShareURL() {
        return NSItemProvider(object: url as NSURL)
      }
      return NSItemProvider(object: item.url as NSURL)
    }
  }
}
