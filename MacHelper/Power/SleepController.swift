import Foundation
import IOKit.pwr_mgt
import UserNotifications

/// 즉시 잠자기와 잠자기 예약 (타이머·특정 시각 모두 목표 시각으로 처리)
final class SleepController: ObservableObject {
    @Published private(set) var scheduledDate: Date?
    var onChange: (() -> Void)?

    private static let storageKey = "scheduledSleep"
    /// 맥이 다른 이유로 잠들었다가 예약 시각을 한참 지나 깨어난 경우엔 실행하지 않는다
    private static let missedTolerance: TimeInterval = 120

    private var timer: DispatchSourceTimer?
    private var warningTimer: DispatchSourceTimer?

    init() {
        if let saved = UserDefaults.standard.object(forKey: Self.storageKey) as? Date, saved > Date() {
            schedule(at: saved)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.storageKey)
        }
    }

    /// 응답이 아이폰에 전달될 시간을 잠깐 준 뒤 잠든다.
    func sleepNow() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            let port = IOPMFindPowerManagement(kIOMainPortDefault)
            guard port != 0 else { return }
            IOPMSleepSystem(port)
            IOServiceClose(port)
        }
    }

    func schedule(at date: Date) {
        cancel(notify: false)
        scheduledDate = date
        UserDefaults.standard.set(date, forKey: Self.storageKey)

        timer = makeWallTimer(at: date) { [weak self] in
            guard let self else { return }
            let late = Date().timeIntervalSince(date)
            self.cancel()
            if late <= Self.missedTolerance { self.sleepNow() }
        }

        let warningDate = date.addingTimeInterval(-60)
        if warningDate > Date() {
            requestNotificationPermission()
            warningTimer = makeWallTimer(at: warningDate) { [weak self] in
                self?.postWarning()
            }
        }
        onChange?()
    }

    func cancel(notify: Bool = true) {
        timer?.cancel()
        warningTimer?.cancel()
        timer = nil
        warningTimer = nil
        scheduledDate = nil
        UserDefaults.standard.removeObject(forKey: Self.storageKey)
        if notify { onChange?() }
    }

    /// 벽시계 기준 타이머: 맥이 잠들어 있던 시간도 포함해 목표 시각에 맞춰 실행된다.
    private func makeWallTimer(at date: Date, handler: @escaping () -> Void) -> DispatchSourceTimer {
        let interval = date.timeIntervalSince1970
        let spec = timespec(tv_sec: Int(interval), tv_nsec: Int((interval - floor(interval)) * 1_000_000_000))
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(wallDeadline: DispatchWallTime(timespec: spec), leeway: .seconds(1))
        timer.setEventHandler(handler: handler)
        timer.resume()
        return timer
    }

    private func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func postWarning() {
        let content = UNMutableNotificationContent()
        content.title = "1분 뒤 잠자기"
        content.body = "MacRemote 예약에 따라 1분 뒤 맥이 잠자기에 들어가요."
        let request = UNNotificationRequest(identifier: "sleep-warning", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
