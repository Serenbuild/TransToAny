import AppKit
import SwiftUI

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
  let state = Workspace()
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    guard state.idle else {
      if state.busy?.transfer == true { state.cancel() }
      state.quitting = true
      Bridge.worker.async {
        _ = Bridge.run(.close)
        DispatchQueue.main.async { NSApplication.shared.reply(toApplicationShouldTerminate: true) }
      }
      return .terminateLater
    }
    Bridge.worker.sync { _ = Bridge.run(.close) }
    return .terminateNow
  }
}

#if !UI_CHECK
  @main struct TransToAny: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    init() {
      if CommandLine.arguments.contains("--self-test") {
        transtoany_prepare()
        guard Bridge.run(.list).error == "absent",
          remaining(65, true) == "约 1 分 5 秒"
        else { exit(1) }
        print("TransToAny bundle self-test passed")
        exit(0)
      }
    }
    var body: some Scene {
      Window("TransToAny", id: "main") {
        Browser(w: delegate.state)
          .frame(minWidth: 970, minHeight: 650)
      }
      .defaultSize(width: 1130, height: 740)
      .windowStyle(.hiddenTitleBar)
      .windowResizability(.contentMinSize)
    }
  }

#endif

@MainActor struct Browser: View {
  @Bindable var w: Workspace
  @AppStorage("appearance") var theme = "rose"
  @AppStorage("chinese") var zh = true
  @AppStorage("destination") var destination = ""
  @AppStorage("geek") var geek = false
  @AppStorage("macIcons") var macIcons = false
  @AppStorage("phoneIcons") var phoneIcons = true
  @FocusState var search: Bool
  @State var targeted = false
  @FocusState var nameFocused: Bool
  var skin: Skin { Skin(rawValue: theme) ?? .rose }
  var mac: URL {
    if !destination.isEmpty { return URL(fileURLWithPath: destination, isDirectory: true) }
    return FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
  }
  func t(_ cn: String, _ en: String) -> String { zh ? cn : en }

  var body: some View {
    HStack(spacing: 0) {
      if !geek {
        sidebar
        skin.edge.frame(width: 1)
      }
      VStack(spacing: 0) {
        topbar
        skin.edge.opacity(0.6).frame(height: 1)
        VStack(alignment: .leading, spacing: 18) {
          if !geek || w.history { heading }
          if !w.failure.isEmpty && (w.connected || w.history) { notice }
          if w.history { logView } else if geek { dualBrowser }
          else if w.connected { directory } else { onboarding }
          if w.busy?.transfer == true {
            progress
          } else if let record = w.finished, !w.history {
            success(record)
          }
        }.padding(.horizontal, geek ? 22 : 32).padding(.vertical, geek ? 18 : 26)
      }.frame(maxWidth: .infinity, maxHeight: .infinity).background(skin.ground)
    }
    .disabled(w.panel?.modal == true)
    .allowsHitTesting(w.panel == nil)
    .accessibilityHidden(w.panel != nil)
    .overlayPreferenceValue(PanelBounds.self) { anchors in
      GeometryReader { geo in
        if let panel = w.panel {
          presentation(panel, anchors, geo)
        }
      }
    }
    .font(.system(size: 13)).foregroundStyle(skin.ink).tint(skin.action)
    .preferredColorScheme(skin == .monochrome ? .dark : .light)
    .environment(\.locale, Locale(identifier: zh ? "zh-Hans" : "en"))
    .onAppear { if !w.connected { w.connect() } }
  }

  var sidebar: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 10) {
        Image(systemName: "arrow.left.arrow.right").font(.system(size: 14, weight: .semibold))
          .scaleEffect(x: -1)  // match the app icon: the top arrow points right
          .frame(width: 36, height: 36).foregroundStyle(skin.onAction)
          .background(skin.gradient, in: RoundedRectangle(cornerRadius: 11))
          .overlay(alignment: .topLeading) {
            Circle().fill(skin.onAction.opacity(0.75)).frame(width: 4, height: 4).padding(5.5)
          }
          .shadow(color: skin.action.opacity(0.16), radius: 5, y: 3)
        HStack(spacing: 0) {
          Text("Trans")
          Text("ToAny").foregroundStyle(skin.action)
        }.font(.system(size: 20, weight: .bold)).tracking(-0.8)
      }.padding(.leading, 10).padding(.top, 36).padding(.bottom, 32)
      caption(t("工作区", "WORKSPACE"))
      nav("folder", t("手机文件", "Phone files"), !w.history) { w.history = false }
      nav("clock.arrow.circlepath", t("传输记录", "Transfers"), w.history, String(w.records.count)) {
        w.history = true
      }
      if w.connected {
        caption(t("设备存储", "STORAGE")).padding(.top, 18)
        ScrollView {
          VStack(alignment: .leading, spacing: 8) {
            ForEach(w.stores) { s in
              nav(
                "internaldrive", storageLabel(s.name), s.id == w.sid && w.path.isEmpty && !w.history
              ) {
                w.navigate([], store: s.id)
              }.disabled(!w.idle).help(s.name)
              if s.capacity > 0 && s.capacity != UInt64.max && s.free <= s.capacity {
                VStack(alignment: .leading, spacing: 7) {
                  TransferBar(
                    skin: skin, value: 1 - Double(s.free) / Double(s.capacity),
                    label: t("已用容量", "Storage used"))
                  Text(t("连接时可用 ", "Free at connection ") + bytes(s.free))
                    .font(.caption).foregroundStyle(skin.soft)
                }.padding(.horizontal, 14)
              }
            }
            if !w.shortcuts.isEmpty {
              caption(t("常用目录", "QUICK ACCESS")).padding(.top, 12)
              LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: zh ? 2 : 1),
                spacing: 5
              ) {
                ForEach(w.shortcuts) { folder in
                  let label = quickLabel(folder.name)
                  let selected = w.path.first?.id == folder.id && !w.history
                  Button {
                    w.navigate([folder])
                  } label: {
                    HStack(spacing: 7) {
                      Image(systemName: label.0).frame(width: 17)
                      Text(label.1).lineLimit(1)
                    }.font(.system(size: 12, weight: .medium)).frame(
                      maxWidth: .infinity, minHeight: 35
                    )
                    .foregroundStyle(selected ? skin.action : skin.soft)
                    .background(
                      selected ? skin.tint : Color.clear, in: RoundedRectangle(cornerRadius: 9)
                    )
                    .contentShape(Rectangle())
                  }.buttonStyle(.plain).disabled(!w.idle).help(folder.name)
                }
              }
            }
          }.frame(maxWidth: .infinity, alignment: .leading)
        }.scrollIndicators(.hidden)
      }
      Spacer(minLength: 10)
      VStack(alignment: .leading, spacing: 12) {
        Label(t("存到 Mac", "Save to Mac"), systemImage: "laptopcomputer").fontWeight(.semibold)
        Text((mac.path as NSString).abbreviatingWithTildeInPath).font(.caption).foregroundStyle(
          skin.soft
        )
        .lineLimit(2).truncationMode(.middle).help(mac.path)
        HStack {
          Button(t("更改位置", "Change")) { chooseDestination() }.disabled(!w.idle)
          Spacer()
          Button(t("打开", "Open")) { NSWorkspace.shared.open(mac) }
        }.buttonStyle(.plain).foregroundStyle(skin.action).font(
          .system(size: 12, weight: .semibold))
      }.padding(15).background(skin.tint, in: RoundedRectangle(cornerRadius: 13)).padding(
        .bottom, 13)
      Divider()
      HStack {
        Image(systemName: "cable.connector")
        Text("TransToAny  v0.2.2")
        Spacer()
        if w.connected {
          Button {
            w.run(.close)
          } label: {
            Image(systemName: "eject")
          }
          .buttonStyle(.plain).help(t("断开连接", "Disconnect")).disabled(!w.idle)
        }
      }.font(.caption).foregroundStyle(skin.soft).padding(10)
    }.padding(.horizontal, 15).padding(.bottom, 10).frame(width: 232)
      .frame(maxHeight: .infinity).background(skin.card)
  }
  func storageLabel(_ name: String) -> String {
    switch name.lowercased() {
    case "内部存储设备", "内部共享存储空间", "内部存储空间", "internal shared storage", "internal storage":
      return t("内部存储", "Internal storage")
    default: return name
    }
  }
  func quickLabel(_ name: String) -> (String, String) {
    switch name.lowercased() {
    case "dcim": return ("camera", t("相机", "Camera"))
    case "download": return ("arrow.down.circle", t("下载", "Downloads"))
    case "pictures": return ("photo.on.rectangle", t("图片", "Pictures"))
    case "movies": return ("film", t("视频", "Movies"))
    case "music": return ("music.note", t("音乐", "Music"))
    default: return ("doc.text", t("文档", "Documents"))
    }
  }
  func caption(_ text: String) -> some View {
    Text(text).tracking(1.2).font(.system(size: 10, weight: .bold)).foregroundStyle(skin.soft)
      .padding(.horizontal, 14).padding(.bottom, 5)
  }
  func nav(
    _ icon: String, _ label: String, _ selected: Bool, _ count: String = "",
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      HStack(spacing: 12) {
        Image(systemName: icon).frame(width: 18)
        Text(label).lineLimit(1).minimumScaleFactor(0.85)
        Spacer(minLength: 0)
        if !count.isEmpty { Text(count).font(.caption) }
      }.fontWeight(.semibold).padding(.horizontal, 13).frame(height: 41)
        .foregroundStyle(selected ? skin.action : skin.soft)
        .background(selected ? skin.tint : Color.clear, in: RoundedRectangle(cornerRadius: 10))
        .contentShape(Rectangle())
    }.buttonStyle(.plain)
  }
  var topbar: some View {
    HStack(spacing: 12) {
      if geek {
        HStack(spacing: 0) {
          Text("Trans")
          Text("ToAny").foregroundStyle(skin.action)
        }.font(.system(size: 18, weight: .bold)).tracking(-0.7)
        Divider().frame(height: 16)
      }
      Circle().fill(w.connected ? skin.green : skin.soft).frame(width: 7, height: 7)
      Text(w.connected ? w.model : t("未连接", "Offline")).fontWeight(.medium).lineLimit(1)
      if w.busy == .list || w.busy == .connect { ProgressView().controlSize(.small) }
      Spacer()
      if geek {
        Button {
          w.history.toggle()
        } label: {
          Image(systemName: w.history ? "rectangle.split.2x1" : "clock.arrow.circlepath")
            .font(.system(size: 15)).frame(width: 32, height: 32)
        }.buttonStyle(.plain).help(w.history ? t("返回文件", "Back to files") : t("传输记录", "Transfers"))
        if w.connected {
          Button { w.run(.close) } label: { Image(systemName: "eject").frame(width: 25, height: 32) }
            .buttonStyle(.plain).help(t("断开连接", "Disconnect")).disabled(!w.idle)
        }
      }
      modeSwitch
      Button {
        w.panel = .themes
      } label: {
        HStack(spacing: 7) {
          RoundedRectangle(cornerRadius: 5).fill(skin.dot).frame(width: 15, height: 15)
          Text(skin.title(zh))
          Image(systemName: "chevron.down").font(.caption2)
        }.padding(.horizontal, 12).frame(height: 34).card(skin, 17)
      }.buttonStyle(.plain).panelAnchor(.themes)
      HStack(spacing: 2) {
        ForEach([true, false], id: \.self) { cn in
          Button {
            zh = cn
          } label: {
            Text(cn ? "中文" : "EN").frame(width: 43, height: 27)
              .foregroundStyle(zh == cn ? skin.onAction : skin.soft)
              .background(zh == cn ? skin.action : .clear, in: Capsule())
          }.buttonStyle(.plain)
        }
      }.padding(4).card(skin, 18)
    }.font(.system(size: 12, weight: .semibold)).padding(.horizontal, geek ? 22 : 32).frame(height: 68)
  }
  var heading: some View {
    HStack(alignment: .center) {
      VStack(alignment: .leading, spacing: 8) {
        Text(w.history ? "ACTIVITY" : "ANDROID   /   USB").tracking(1.6)
          .font(.system(size: 10, weight: .bold)).foregroundStyle(skin.action)
        HStack(spacing: 1) {
          Text(w.history ? t("传输记录", "Transfers") : t("手机文件", "Phone files"))
          Text(".").foregroundStyle(skin.action)
        }.font(.system(size: 32, weight: .bold))
      }
      Spacer()
      if w.history {
        Button(t("清空记录", "Clear history")) { w.records = [] }.buttonStyle(ActionStyle(skin: skin))
          .disabled(w.records.isEmpty)
      } else if w.connected {
        Button {
          w.present(.mkdir)
        } label: {
          Image(systemName: "folder.badge.plus")
        }
        .help(t("新建文件夹", "New folder")).keyboardShortcut("n", modifiers: [.command, .shift])
        .buttonStyle(ActionStyle(skin: skin)).disabled(!w.ready)
        Button {
          download(w.selected)
        } label: {
          Label(t("存到 Mac", "Save to Mac"), systemImage: "arrow.down.to.line")
        }
        .keyboardShortcut("d").buttonStyle(ActionStyle(skin: skin)).disabled(
          !w.ready || w.selected.isEmpty)
        Button {
          chooseUpload()
        } label: {
          Label(t("发送到手机", "Send to phone"), systemImage: "arrow.up.to.line")
        }
        .keyboardShortcut("u").buttonStyle(ActionStyle(skin: skin, primary: true)).disabled(
          !w.ready)
      }
    }
  }
  var onboarding: some View {
    VStack(spacing: 19) {
      ZStack {
        Circle().fill(skin.tint).frame(width: 124, height: 124)
        Image(systemName: "iphone.and.arrow.forward").font(.system(size: 38, weight: .medium))
          .foregroundStyle(skin.onAction).frame(width: 76, height: 76)
          .background(skin.gradient, in: RoundedRectangle(cornerRadius: 24))
      }
      Text(
        w.idle
          ? t("连接你的 Android 手机", "Connect your Android phone")
          : t("正在查找设备…", "Looking for devices…")
      ).font(.title2.bold())
      Text(
        t(
          "用数据线连接 Mac，解锁手机。\n在 USB 通知中选择「文件传输」，并允许访问文件。",
          "Connect by USB and unlock your phone.\nChoose File transfer in the USB notification and allow access."
        )
      )
      .lineSpacing(6).multilineTextAlignment(.center).foregroundStyle(skin.soft)
      if !w.failure.isEmpty && w.failure != "absent" {
        Text(explain(w.failure, zh)).foregroundStyle(.orange).multilineTextAlignment(.center)
      }
      Button {
        w.connect()
      } label: {
        Label(t("重新连接", "Reconnect"), systemImage: "arrow.clockwise")
      }
      .keyboardShortcut("r").buttonStyle(ActionStyle(skin: skin, primary: true)).disabled(!w.idle)
      Text(t("请先退出 OpenMTP 等占用手机的应用。", "Quit OpenMTP and other MTP apps first.")).font(.caption)
        .foregroundStyle(skin.soft)
    }.padding(26).frame(maxWidth: .infinity, maxHeight: .infinity).card(skin)
  }
}
