import Foundation

@main struct Probe {
  static func main() {
    transtoany_prepare()
    let result = Bridge.run(.connect)
    print("USB:", result.error.isEmpty ? "connected" : result.error)
    precondition(!result.error.isEmpty || !result.stores.isEmpty)
    _ = Bridge.run(.close)
    precondition(Bridge.run(.list).error == "absent")
  }
}
