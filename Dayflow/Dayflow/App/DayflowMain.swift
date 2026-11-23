import AppKit
import Foundation

/// The entry point. Dayflow's own executable doubles as the Privacy Shield helper process
/// (`PrivacyShieldHelper`): started with its flag, it runs the text check and never shows any UI.
@main
enum DayflowMain {
  @MainActor
  static func main() {
    #if DEBUG
      // XCTest injects its runtime before main. Keep its event loop alive without
      // constructing the SwiftUI app or starting recording, helpers, or iCloud scans.
      if NSClassFromString("XCTestCase") != nil {
        NSApplication.shared.setActivationPolicy(.prohibited)
        NSApplication.shared.run()
        return
      }
    #endif

    if CommandLine.arguments.contains(PrivacyShieldHelper.launchArgument) {
      PrivacyShieldHelper.runHelperProcess()
    }
    DayflowApp.main()
  }
}
