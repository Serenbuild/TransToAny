import AppKit
import SwiftUI

struct PaneFiles: View {
  let rows: [Entry]
  @Binding var selected: Set<UInt32>
  let icons: Bool
  let skin: Skin
  let zh: Bool
  let symbol: (Entry) -> String
  let open: (Entry) -> Void
  @State private var anchor: UInt32?
  @State private var hovered: UInt32?

  var body: some View {
    VStack(spacing: 0) {
      if !icons {
        HStack(spacing: 8) {
          Text(zh ? "名称" : "Name")
          Spacer()
          Text(zh ? "大小" : "Size").frame(width: 75, alignment: .trailing)
          Text(zh ? "修改日期" : "Modified").frame(width: 79, alignment: .trailing)
        }.padding(.horizontal, 19).frame(height: 32)
          .font(.system(size: 11, weight: .semibold)).foregroundStyle(skin.soft)
          .background(skin.ground.opacity(0.7))
      }
      ScrollView {
        if icons {
          LazyVGrid(columns: [GridItem(.adaptive(minimum: 98), spacing: 5)], spacing: 6) {
            entries
          }.padding(10)
        } else {
          LazyVStack(spacing: 2) { entries }.padding(7)
        }
      }.background(skin.card.contentShape(Rectangle()).onTapGesture { selected = [] })
    }.onChange(of: selected) { _, value in if value.isEmpty { anchor = nil } }
  }

  private var entries: some View {
    ForEach(rows) { row in
      let active = selected.contains(row.id)
      Group {
        if icons { tile(row) } else { line(row) }
      }
      .background(active ? skin.tint : hovered == row.id ? skin.edge.opacity(0.23) : .clear,
        in: RoundedRectangle(cornerRadius: 10))
      .overlay(RoundedRectangle(cornerRadius: 10)
        .stroke(active ? skin.light.opacity(0.65) : .clear).allowsHitTesting(false))
      .contentShape(Rectangle())
      .onHover { inside in
        if inside { hovered = row.id } else if hovered == row.id { hovered = nil }
      }
      .onTapGesture(count: 2) { open(row) }
      .onTapGesture { select(row.id) }
      .help(row.name)
      .accessibilityElement(children: .combine)
      .accessibilityAddTraits(active ? [.isSelected, .isButton] : .isButton)
      .accessibilityAction { select(row.id) }
      .accessibilityAction(named: Text(zh ? "打开" : "Open")) { open(row) }
    }
  }

  private func select(_ id: UInt32) {
    let flags = NSEvent.modifierFlags
    let extend = flags.contains(.shift)
    if selected.isEmpty { anchor = nil }
    selected = PaneSelection.update(id, in: rows, selected: selected, anchor: anchor,
      extend: extend, toggle: flags.contains(.command))
    if !extend || anchor == nil { anchor = id }
  }

  private func glyph(_ row: Entry) -> some View {
    let name = symbol(row)
    return Image(systemName: name)
      .font(.system(size: icons ? (row.folder ? 36 : 29) : 17, weight: .medium))
      .foregroundStyle(row.folder ? skin.action : skin.soft)
      .frame(width: icons ? 51 : 21, height: icons ? 48 : 22)
      .background(icons && !row.folder ? skin.edge.opacity(0.28) : .clear,
        in: RoundedRectangle(cornerRadius: 12))
  }

  private func tile(_ row: Entry) -> some View {
    VStack(spacing: 6) {
      glyph(row)
      Text(verbatim: row.name).lineLimit(2, reservesSpace: true).truncationMode(.middle)
        .multilineTextAlignment(.center).font(.system(size: 12, weight: .medium))
    }.padding(.horizontal, 6).frame(maxWidth: .infinity).frame(height: 106)
      .overlay(alignment: .topTrailing) {
        if selected.contains(row.id) {
          Image(systemName: "checkmark.circle.fill").foregroundStyle(skin.action).padding(7)
        }
      }
  }

  private func line(_ row: Entry) -> some View {
    HStack(spacing: 8) {
      glyph(row)
      Text(verbatim: row.name).lineLimit(1).truncationMode(.middle)
      Spacer(minLength: 0)
      Text(row.folder ? "—" : bytes(row.size)).frame(width: 75, alignment: .trailing)
        .font(.system(size: 11)).monospacedDigit().foregroundStyle(skin.soft)
      Group {
        if row.modified > 0 {
          Text(Date(timeIntervalSince1970: Double(row.modified)), format: .dateTime.year(.twoDigits).month(.twoDigits).day(.twoDigits))
        } else { Text("—") }
      }.frame(width: 79, alignment: .trailing)
        .font(.system(size: 11)).monospacedDigit().foregroundStyle(skin.soft)
    }.lineLimit(1).padding(.horizontal, 12).frame(height: 39)
  }
}
