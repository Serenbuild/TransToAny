import AppKit
import SwiftUI

extension Browser {
  var modeSwitch: some View {
    HStack(spacing: 2) {
      ForEach([false, true], id: \.self) { dual in
        let label = dual ? t("极客版", "Geek") : t("默认版", "Default")
        Button {
          w.dismiss()
          w.history = false
          geek = dual
        } label: {
          HStack(spacing: 5) {
            Image(systemName: dual ? "rectangle.split.2x1" : "sidebar.left")
            Text(label)
          }.padding(.horizontal, 10).frame(height: 27)
            .foregroundStyle(geek == dual ? skin.onAction : skin.soft)
            .background(geek == dual ? skin.action : .clear, in: Capsule())
        }.buttonStyle(.plain).accessibilityAddTraits(geek == dual ? .isSelected : [])
      }
    }.fixedSize().padding(4).card(skin, 18).disabled(!w.idle)
  }

  var dualBrowser: some View {
    HStack(spacing: 12) {
      pane(true)
      VStack(spacing: 22) {
        shuttle(true).keyboardShortcut("u")
        shuttle(false).keyboardShortcut("d")
      }.frame(width: 56)
      pane(false)
        .overlay(RoundedRectangle(cornerRadius: 15)
          .stroke(targeted && w.ready ? skin.action : .clear, lineWidth: 2)
          .allowsHitTesting(false))
        .dropDestination(for: URL.self) { urls, _ in
          guard w.ready, w.panel == nil, !urls.isEmpty, urls.allSatisfy(\.isFileURL) else { return false }
          upload(urls)
          return true
        } isTargeted: { targeted = $0 }
    }.onAppear {
      if w.local.folder == nil { w.local.open(mac) }
    }
  }

  func shuttle(_ sending: Bool) -> some View {
    let count = sending ? w.local.selected.count : w.selected.count
    let enabled = w.ready && w.local.usable && count > 0
    let label = sending ? t("发送", "Send") : t("接收", "Receive")
    let help = sending ? t("复制到手机当前目录", "Copy to the phone folder")
                       : t("复制到 Mac 当前目录", "Copy to the Mac folder")
    return Button {
      guard enabled, w.panel == nil else { return }
      if sending { w.sendLeftSelection() } else { w.saveToLeft(w.selected) }
    } label: {
      VStack(spacing: 7) {
        Image(systemName: sending ? "arrow.right" : "arrow.left")
          .font(.system(size: 19, weight: .semibold))
          .foregroundStyle(enabled ? skin.onAction : skin.soft.opacity(0.6))
          .frame(width: 44, height: 44)
          .background(enabled ? skin.action : skin.card, in: RoundedRectangle(cornerRadius: 14))
          .overlay(RoundedRectangle(cornerRadius: 14).stroke(enabled ? .clear : skin.edge))
        Text(label).font(.system(size: 11, weight: .semibold))
          .foregroundStyle(enabled ? skin.action : skin.soft)
      }.contentShape(Rectangle())
    }.buttonStyle(.plain).disabled(!enabled).help(help).accessibilityLabel(Text(help))
  }

  func pane(_ local: Bool) -> some View {
    @Bindable var disk = w.local
    let items = local ? disk.visible : w.visible
    let selected = local ? $disk.selected : $w.selected
    let icons = local ? $macIcons : $phoneIcons
    let query = local ? $disk.query : $w.query
    let ready = local ? w.local.usable && w.idle : w.ready
    return VStack(spacing: 0) {
      paneHeader(local, icons)
      if local || w.connected {
        paneControls(local, query)
        Divider()
        if local && !w.local.error.isEmpty {
          HStack {
            Text(explain(w.local.error, zh)).lineLimit(2)
            Spacer()
            Button { w.local.error = "" } label: { Image(systemName: "xmark") }
          }.buttonStyle(.plain).font(.caption).foregroundStyle(skin.danger).padding(10)
        }
        ZStack {
          if (local && w.local.loading) || (!local && w.busy == .list) {
            ProgressView().controlSize(.small)
          } else if local && w.local.unreadable {
            VStack(spacing: 12) {
              Image(systemName: "folder.badge.questionmark").font(.largeTitle)
              Text(t("无法读取此文件夹，请检查访问权限。", "Cannot read this folder. Check access."))
              Button(t("选择文件夹", "Choose folder")) { chooseDestination() }
                .buttonStyle(ActionStyle(skin: skin))
            }.foregroundStyle(skin.soft)
          } else if items.isEmpty {
            VStack(spacing: 10) {
              Image(systemName: query.wrappedValue.isEmpty ? "folder" : "magnifyingglass").font(.largeTitle)
              Text(query.wrappedValue.isEmpty ? t("空文件夹", "Empty folder") : t("没有匹配的文件", "No matches"))
            }.foregroundStyle(skin.soft)
          } else {
            PaneFiles(rows: items, selected: selected, icons: icons.wrappedValue, skin: skin,
              zh: zh, symbol: symbol) { row in
              guard ready, w.panel == nil else { return }
              if local, let url = w.local.listing.urls[row.id] {
                if row.folder { w.local.open(url) }
                else { NSWorkspace.shared.activateFileViewerSelecting([url]) }
              } else if !local {
                if row.folder { w.navigate(w.path + [row]) }
                else { download([row.id]) }
              }
            }.allowsHitTesting(ready)
          }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
        Divider()
        paneFooter(local, items, selected).disabled(!ready)
      } else {
        VStack(spacing: 15) {
          Image(systemName: "cable.connector").font(.system(size: 32)).foregroundStyle(skin.action)
          Text(t("解锁手机并选择 USB「文件传输」", "Unlock your phone and choose USB File transfer"))
            .multilineTextAlignment(.center)
          if !w.failure.isEmpty && w.failure != "absent" {
            Text(explain(w.failure, zh)).foregroundStyle(skin.soft)
          }
          Button(t("重新连接", "Reconnect")) { w.connect() }
            .buttonStyle(ActionStyle(skin: skin, primary: true)).disabled(!w.idle)
        }.padding(18).frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }.frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity).card(skin)
  }

  private func compactPath(_ path: String) -> String {
    let display = (path as NSString).abbreviatingWithTildeInPath
    let parts = display.split(separator: "/")
    if parts.count <= 3 { return display }
    return "… / " + parts.suffix(2).joined(separator: " / ")
  }

  func paneHeader(_ local: Bool, _ icons: Binding<Bool>) -> some View {
    let place = local ? (w.local.folder ?? mac).path(percentEncoded: false)
      : ([storageLabel(w.current?.name ?? "Android")] + w.path.map(\.name)).joined(separator: " / ")
    let canChoose = local || !w.path.isEmpty || w.stores.count > 1
    return HStack(spacing: 11) {
      Image(systemName: local ? "laptopcomputer" : "iphone").font(.system(size: 19, weight: .medium))
        .frame(width: 40, height: 40).foregroundStyle(skin.action)
        .background(skin.tint, in: RoundedRectangle(cornerRadius: 12))
      VStack(alignment: .leading, spacing: 5) {
        Text(local ? t("我的 Mac", "My Mac") : (w.connected ? w.model : "Android"))
          .font(.system(size: 17, weight: .bold)).lineLimit(1)
        if local || w.connected {
          Button {
            if local { chooseDestination() }
            else { w.panel = w.path.isEmpty ? .stores : .trail }
          } label: {
            HStack(spacing: 4) {
              Text(verbatim: local ? compactPath(place) : place)
                .lineLimit(1).truncationMode(.middle)
              if canChoose { Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)) }
            }.font(.system(size: 12, weight: .medium)).foregroundStyle(skin.soft)
          }.buttonStyle(.plain).disabled(!w.idle || !canChoose).help(place)
            .anchorPreference(key: PanelBounds.self, value: .bounds) { local ? [:] : [.trail: $0] }
        } else { Text(t("未连接", "Offline")).font(.caption).foregroundStyle(skin.soft) }
      }
      Spacer(minLength: 0)
      HStack(spacing: 2) {
        ForEach([false, true], id: \.self) { grid in
          let title = grid ? t("图标视图", "Icon view") : t("列表视图", "List view")
          Button { icons.wrappedValue = grid } label: {
            Image(systemName: grid ? "square.grid.2x2.fill" : "list.bullet")
              .frame(width: 32, height: 27)
              .foregroundStyle(icons.wrappedValue == grid ? skin.action : skin.soft)
              .background(icons.wrappedValue == grid ? skin.card : .clear, in: RoundedRectangle(cornerRadius: 7))
          }.buttonStyle(.plain).help(title).accessibilityLabel(Text(title))
            .accessibilityAddTraits(icons.wrappedValue == grid ? .isSelected : [])
        }
      }.padding(3).background(skin.tint, in: RoundedRectangle(cornerRadius: 10))
    }.padding(.horizontal, 17).frame(height: 77)
  }

  func paneControls(_ local: Bool, _ query: Binding<String>) -> some View {
    let folder = w.local.folder ?? mac
    let atRoot = local ? folder.path == "/" : w.path.isEmpty
    let enabled = local ? w.local.usable : w.ready
    return HStack(spacing: 6) {
      Button {
        if local { w.local.open(folder.deletingLastPathComponent()) }
        else { w.navigate(Array(w.path.dropLast())) }
      } label: { Image(systemName: "arrow.up").frame(width: 27, height: 30) }
        .disabled(atRoot).help(t("上级目录", "Parent folder"))
      Button {
        if local { w.local.open(folder) } else { w.navigate(w.path) }
      } label: { Image(systemName: "arrow.clockwise").frame(width: 27, height: 30) }
        .help(t("刷新", "Refresh"))
      Button { w.present(local ? .localNew : .mkdir) } label: {
        Image(systemName: "folder.badge.plus").frame(width: 30, height: 30)
      }.disabled(!enabled).help(t("新建文件夹", "New folder"))
      if !local && w.stores.count > 1 {
        Button { w.panel = .stores } label: {
          Image(systemName: "internaldrive").frame(width: 28, height: 30)
        }.help(t("切换存储设备", "Switch storage")).panelAnchor(.stores)
      }
      HStack(spacing: 7) {
        Image(systemName: "magnifyingglass")
        TextField(t("搜索当前文件夹", "Search folder"), text: query).textFieldStyle(.plain)
          .onChange(of: query.wrappedValue) { _, _ in if !local { w.selected = [] } }
        if !query.wrappedValue.isEmpty {
          Button { query.wrappedValue = "" } label: { Image(systemName: "xmark.circle.fill") }
        }
      }.padding(.horizontal, 10).frame(height: 31).foregroundStyle(skin.soft)
        .background(skin.ground, in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(skin.edge).allowsHitTesting(false))
        .disabled(!enabled)
    }.buttonStyle(.plain).padding(.horizontal, 13).padding(.bottom, 13).disabled(!w.idle)
  }

  func paneFooter(_ local: Bool, _ rows: [Entry], _ selected: Binding<Set<UInt32>>) -> some View {
    let count = selected.wrappedValue.count
    let all = count == rows.count && count > 0
    return HStack(spacing: 12) {
      Button(all ? t("取消全选", "Clear all") : t("全选", "Select all")) {
        selected.wrappedValue = all ? [] : Set(rows.map(\.id))
      }.disabled(rows.isEmpty)
      Text(count == 0 ? t("\(rows.count) 项", "\(rows.count) items")
        : t("已选 \(count) / \(rows.count)", "\(count) of \(rows.count) selected"))
        .foregroundStyle(skin.soft).monospacedDigit()
      Spacer(minLength: 0)
      if local {
        Button {
          if let row = rows.first(where: { selected.wrappedValue.contains($0.id) }) {
            w.present(.localRename, entry: row)
          }
        } label: { Image(systemName: "pencil").frame(width: 25, height: 28) }
          .disabled(count != 1).help(t("重命名", "Rename"))
        Button {
          if count == 0 { NSWorkspace.shared.open(w.local.folder ?? mac) }
          else { NSWorkspace.shared.activateFileViewerSelecting(w.local.sources) }
        } label: { Label(t("访达", "Finder"), systemImage: "arrow.up.forward.square") }
      } else {
        Button { w.panel = .phoneTools } label: {
          Label(t("文件操作", "Actions"), systemImage: "ellipsis.circle")
        }.disabled(count == 0).panelAnchor(.phoneTools)
      }
    }.buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(skin.action)
      .padding(.horizontal, 16).frame(height: 44)
  }
}
