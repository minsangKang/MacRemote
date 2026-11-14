import AppKit
import SwiftUI

@main
struct MacRemoteHelperApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @ObservedObject private var model = HelperModel.shared

    var body: some Scene {
        MenuBarExtra {
            MenuView()
                .environmentObject(model)
                .environmentObject(model.displays)
                .environmentObject(model.volume)
                .environmentObject(model.sleep)
                .environmentObject(model.server)
        } label: {
            Image(systemName: model.server.clientCount > 0 ? "av.remote.fill" : "av.remote")
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillTerminate(_ notification: Notification) {
        // 소프트웨어 디밍을 원래 색으로 되돌린다
        HelperModel.shared.displays.restoreGamma()
    }
}
