import SwiftUI

@main
struct MacRemoteApp: App {
    @StateObject private var session = RemoteSession()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(session)
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active: session.reload()
            case .background: session.suspend()
            default: break
            }
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var session: RemoteSession
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            Group {
                if session.isConfigured {
                    ControlView()
                } else {
                    ContentUnavailableView {
                        Label("연결할 맥을 설정해 주세요", systemImage: "desktopcomputer")
                    } description: {
                        Text("헬퍼 앱 방식 또는 SSH 방식 중 하나를 골라 맥을 연결해요.")
                    } actions: {
                        Button("설정 열기") { showSettings = true }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
            .navigationTitle(session.state?.macName ?? "MacRemote")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                }
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
            }
        }
    }
}
