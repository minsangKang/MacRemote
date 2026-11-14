import SwiftUI

/// 메뉴바 창: 페어링 정보와 로컬 테스트용 제어
struct MenuView: View {
    @EnvironmentObject private var model: HelperModel
    @EnvironmentObject private var displays: DisplayManager
    @EnvironmentObject private var volume: VolumeController
    @EnvironmentObject private var sleep: SleepController
    @EnvironmentObject private var server: RemoteServer

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            pairingSection
            Divider()
            displaySection
            Divider()
            volumeSection
            Divider()
            sleepSection
            Divider()
            footer
        }
        .padding(16)
        .frame(width: 320)
    }

    private var pairingSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(model.macName).font(.headline)
                Spacer()
                Circle()
                    .fill(server.isListening ? Color.green : Color.orange)
                    .frame(width: 8, height: 8)
                Text(server.clientCount > 0 ? "아이폰 \(server.clientCount)대 연결됨" : "연결 대기 중")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Text("페어링 코드").foregroundStyle(.secondary)
                Text(model.pairingCode)
                    .font(.system(.title2, design: .monospaced).weight(.semibold))
                    .textSelection(.enabled)
                Spacer()
                Button("새 코드") { model.regenerateCode() }
                    .help("코드를 바꾸면 기존에 연결한 아이폰은 다시 페어링해야 해요")
            }
            if let error = server.lastError {
                Text(error).font(.caption).foregroundStyle(.red)
            }
        }
    }

    private var displaySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("디스플레이 밝기").font(.subheadline.weight(.semibold))
            ForEach(displays.displays) { display in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(display.name).lineLimit(1)
                        Spacer()
                        MethodBadge(method: display.method)
                    }
                    Slider(
                        value: Binding(
                            get: { display.brightness },
                            set: { displays.setBrightness(displayID: display.id, value: $0) }
                        ),
                        in: 0...1
                    )
                    .disabled(display.method == .unavailable)
                }
            }
            Button("디스플레이 다시 확인") { displays.refresh() }
                .font(.caption)
        }
    }

    private var volumeSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("볼륨").font(.subheadline.weight(.semibold))
                Spacer()
                Text(volume.deviceName ?? "").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            if let current = volume.volume {
                HStack {
                    Button {
                        volume.setMuted(!(volume.muted ?? false))
                    } label: {
                        Image(systemName: volume.muted == true ? "speaker.slash.fill" : "speaker.wave.2.fill")
                            .frame(width: 20)
                    }
                    .buttonStyle(.borderless)
                    Slider(value: Binding(get: { current }, set: { volume.setVolume($0) }), in: 0...1)
                }
            } else {
                Text("이 출력 장치는 볼륨을 조절할 수 없어요").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var sleepSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("잠자기").font(.subheadline.weight(.semibold))
            if let date = sleep.scheduledDate {
                HStack {
                    Text("\(date.formatted(date: .omitted, time: .shortened))에 잠자기")
                    Text(date, style: .relative).foregroundStyle(.secondary)
                    Spacer()
                    Button("취소") { sleep.cancel() }
                }
            }
            HStack {
                ForEach([1, 15, 30, 60], id: \.self) { minutes in
                    Button("\(minutes)분") { sleep.schedule(at: Date().addingTimeInterval(Double(minutes) * 60)) }
                }
                Spacer()
                Button("지금") { sleep.sleepNow() }
            }
        }
    }

    private var footer: some View {
        HStack {
            Toggle("로그인 시 실행", isOn: $model.launchAtLogin)
                .toggleStyle(.checkbox)
            Spacer()
            Button("종료") { NSApplication.shared.terminate(nil) }
        }
    }
}
