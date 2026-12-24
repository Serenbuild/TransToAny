import AppKit
import SwiftUI

struct PanelBounds: PreferenceKey {
  static let defaultValue: [Panel: Anchor<CGRect>] = [:]
  static func reduce(value: inout [Panel: Anchor<CGRect>], nextValue: () -> [Panel: Anchor<CGRect>])
  {
    value.merge(nextValue(), uniquingKeysWith: { _, new in new })
  }
}

extension View {
  func panelSurface(_ skin: Skin, radius: CGFloat, shadow: CGFloat) -> some View {
    let shape = RoundedRectangle(cornerRadius: radius)
    return self.background(
      shape.fill(skin.card).shadow(color: .black.opacity(0.14), radius: shadow, y: shadow * 0.4)
    )
    .overlay(shape.stroke(skin.edge.opacity(0.7)).allowsHitTesting(false))
  }

  func panelAnchor(_ panel: Panel) -> some View {
    anchorPreference(key: PanelBounds.self, value: .bounds) { [panel: $0] }
  }
}

private struct Choice: View {
  let skin: Skin
  let title: String
  var icon: String = ""
  var dot: Color?
  var selected = false
  var danger = false
  let perform: () -> Void
  @State private var hover = false
  var body: some View {
    Button(action: perform) {
      HStack(spacing: 10) {
        if let dot {
          RoundedRectangle(cornerRadius: 5).fill(dot).frame(width: 16, height: 16)
        } else {
          Image(systemName: icon).frame(width: 16)
        }
        Text(verbatim: title).lineLimit(1).truncationMode(.middle)
        Spacer(minLength: 4)
        if selected { Image(systemName: "checkmark").font(.caption.bold()) }
      }.fontWeight(selected ? .semibold : .medium)
        .foregroundStyle(danger ? skin.danger : selected || hover ? skin.action : skin.ink)
        .padding(.horizontal, 11).frame(height: 36)
        .background(
          hover ? skin.edge.opacity(0.46) : selected ? skin.tint : .clear,
          in: RoundedRectangle(cornerRadius: 9)
        ).contentShape(Rectangle())
    }.buttonStyle(.plain).onHover { hover = $0 }
      .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

extension Browser {
  @ViewBuilder func presentation(_ panel: Panel, _ anchors: PanelBounds.Value, _ geo: GeometryProxy)
    -> some View
  {
    ZStack(alignment: .topLeading) {
      Color.black.opacity(panel.modal ? 0.26 : 0.001)
        .contentShape(Rectangle()).onTapGesture { if !panel.modal { w.dismiss() } }
      if panel.modal {
        editor(panel).frame(maxWidth: .infinity, maxHeight: .infinity)
      } else if let anchor = anchors[panel] {
        let rect = geo[anchor]
        let width: CGFloat = panel == .trail ? 264 : 208
        let left =
          panel == .actions
          ? rect.minX + w.menuPoint.x : panel == .themes ? rect.maxX - width : rect.minX
        let top = panel == .actions ? rect.minY + w.menuPoint.y
          : panel == .phoneTools ? rect.minY - 132 : rect.maxY + 7
        choices(panel).padding(6).frame(width: width).panelSurface(skin, radius: 14, shadow: 13)
          .offset(
            x: min(max(12, left), geo.size.width - width - 12),
            y: min(top, geo.size.height - (panel == .trail ? 284 : 140)))
      }
    }
    .onExitCommand { w.dismiss() }
  }

  @ViewBuilder func choices(_ panel: Panel) -> some View {
    VStack(spacing: 2) {
      switch panel {
      case .themes:
        ForEach(Skin.allCases, id: \.rawValue) { option in
          Choice(skin: skin, title: option.title(zh), dot: option.dot, selected: option == skin) {
            w.dismiss()
            theme = option.rawValue
          }
        }
      case .trail:
        ScrollViewReader { scroll in
          ScrollView {
            VStack(spacing: 2) {
              ForEach(0..<(w.path.count + 1), id: \.self) { depth in
                let name =
                  depth == 0 ? storageLabel(w.current?.name ?? "Android") : w.path[depth - 1].name
                Choice(
                  skin: skin, title: name, icon: depth == 0 ? "internaldrive" : "folder.fill",
                  selected: depth == w.path.count
                ) {
                  w.dismiss()
                  if depth < w.path.count { w.navigate(Array(w.path.prefix(depth))) }
                }.id(depth)
              }
            }
          }.scrollBounceBehavior(.basedOnSize)
            .frame(height: CGFloat(min(7, w.path.count + 1) * 38 - 2))
            .onAppear { scroll.scrollTo(w.path.count, anchor: .bottom) }
        }
      case .stores:
        ForEach(w.stores) { store in
          Choice(skin: skin, title: storageLabel(store.name), icon: "internaldrive",
            selected: store.id == w.sid) {
            w.dismiss()
            w.navigate([], store: store.id)
          }
        }
      case .actions, .phoneTools:
        Choice(skin: skin, title: t("存到 Mac", "Save to Mac"), icon: "arrow.down.to.line") {
          w.dismiss()
          download(w.selected)
        }
        .disabled(geek && !w.local.usable)
        if w.selected.count == 1, let entry = w.rows.first(where: { w.selected.contains($0.id) }) {
          Choice(skin: skin, title: t("重命名", "Rename"), icon: "pencil") {
            w.present(.rename, entry: entry)
          }
          if !entry.folder {
            skin.edge.frame(height: 1).padding(.horizontal, 8)
            Choice(
              skin: skin, title: t("永久删除…", "Delete permanently…"), icon: "trash", danger: true
            ) {
              w.present(.remove, entry: entry)
            }
          }
        }
      default: EmptyView()
      }
    }
  }

  func editor(_ panel: Panel) -> some View {
    let deleting = panel == .remove
    let local = panel == .localNew || panel == .localRename
    let creating = panel == .mkdir || panel == .localNew
    let title =
      deleting
      ? t("永久删除文件？", "Permanently delete file?")
      : creating ? t("新建文件夹", "New folder") : t("重命名", "Rename")
    let valid =
      !w.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      && ![".", ".."].contains(w.draft) && !w.draft.contains("/") && w.draft != w.target?.name
    return VStack(alignment: .leading, spacing: 18) {
      HStack(spacing: 12) {
        Image(systemName: deleting ? "trash" : creating ? "folder.badge.plus" : "pencil")
          .font(.system(size: 17, weight: .semibold)).foregroundStyle(
            deleting ? skin.danger : skin.action
          )
          .frame(width: 36, height: 36).background(
            skin.tint, in: RoundedRectangle(cornerRadius: 11))
        Text(title + (local ? " · Mac" : "")).font(.system(size: 19, weight: .bold))
      }
      if deleting {
        Text(verbatim: w.target?.name ?? "").fontWeight(.semibold).lineLimit(3).truncationMode(
          .middle)
        Text(
          t("文件将从手机中永久删除，不会进入废纸篓。", "This removes the file from your phone. It won’t go to Trash.")
        )
        .foregroundStyle(skin.soft).fixedSize(horizontal: false, vertical: true)
      } else {
        TextField(t("输入名称", "Name"), text: $w.draft)
          .textFieldStyle(.plain).focused($nameFocused).padding(.horizontal, 12).frame(height: 40)
          .background(skin.ground, in: RoundedRectangle(cornerRadius: 10))
          .overlay(RoundedRectangle(cornerRadius: 10).stroke(nameFocused ? skin.light : skin.edge))
          .onAppear { nameFocused = true }
      }
      HStack(spacing: 10) {
        Spacer()
        Button(t("取消", "Cancel")) { w.dismiss() }
          .buttonStyle(ActionStyle(skin: skin)).keyboardShortcut(.cancelAction)
        if deleting {
          Button(t("永久删除", "Delete permanently")) {
            if let entry = w.target, !entry.folder, w.ready {
              w.run(.remove, [String(entry.id), entry.name])
            }
          }.buttonStyle(ActionStyle(skin: skin, primary: true, danger: true)).disabled(!w.ready)
        } else {
          Button(creating ? t("创建", "Create") : t("保存", "Save")) {
            if local {
              guard creating || w.target != nil else { return }
              w.local.edit(w.draft, replacing: creating ? nil : w.target)
              w.dismiss()
            } else if creating {
              w.run(.mkdir, [w.draft])
            } else if let entry = w.target {
              w.run(.rename, [String(entry.id), entry.name, w.draft])
            }
          }.buttonStyle(ActionStyle(skin: skin, primary: true))
            .keyboardShortcut(.defaultAction).disabled(!valid || (local ? !w.local.usable || !w.idle : !w.ready))
        }
      }
    }.padding(24).frame(width: 402).panelSurface(skin, radius: 20, shadow: 22)
  }
}

// Keep NSTableView's selection, scrolling and column resizing. Only consume a
// secondary click or double click inside an actual row of this table.
struct TableClicks: NSViewRepresentable {
  let action: (Int, CGPoint, Bool) -> Void
  func makeNSView(context: Context) -> Listener { Listener() }
  func updateNSView(_ view: Listener, context: Context) { view.action = action }
  static func dismantleNSView(_ view: Listener, coordinator: ()) { view.stop() }

  final class Listener: NSView {
    var action: ((Int, CGPoint, Bool) -> Void)?
    var monitor: Any?
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    func stop() {
      if let monitor { NSEvent.removeMonitor(monitor) }
      monitor = nil
    }
    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      stop()
      guard window != nil else { return }
      monitor = NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown, .leftMouseDown]) {
        [weak self] event in
        guard let self else { return event }
        return self.handle(event)
      }
    }
    func handle(_ event: NSEvent) -> NSEvent? {
      let secondary = event.type == .rightMouseDown || event.modifierFlags.contains(.control)
      guard secondary || event.clickCount == 2, let window = self.window,
        event.window === window, let root = window.contentView
      else { return event }
      let p = self.convert(event.locationInWindow, from: nil)
      guard self.bounds.contains(p) else { return event }
      // A SwiftUI hosting view can intercept hitTest before AppKit reaches
      // the table. Resolve the row in the visible table's own coordinates.
      func rowAtClick(in view: NSView) -> Int? {
        guard !view.isHidden else { return nil }
        if let table = view as? NSTableView {
          let local = table.convert(event.locationInWindow, from: nil)
          guard table.visibleRect.contains(local) else { return nil }
          let row = table.row(at: local)
          return row >= 0 ? row : nil
        }
        for child in view.subviews {
          if let row = rowAtClick(in: child) { return row }
        }
        return nil
      }
      guard let row = rowAtClick(in: root) else { return event }
      self.action?(row, p, secondary)
      return nil
    }
  }
}
