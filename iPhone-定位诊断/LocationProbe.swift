import SwiftUI
import CoreLocation
import Combine
import UIKit

@main
struct LocationProbeApp: App {
    var body: some Scene {
        WindowGroup { ProbeView() }
    }
}

struct Sample: Identifiable {
    static let currentAgeLimit: TimeInterval = 10
    let id = UUID()
    let receivedAt: Date
    let location: CLLocation
    let callbackGap: Double?
    let derivedSpeed: Double?
    let state: String

    static func state(for location: CLLocation, receivedAt: Date, latestTimestamp: Date?) -> String {
        let age = receivedAt.timeIntervalSince(location.timestamp)
        guard age.isFinite, age >= -5 else { return "invalid_timestamp" }
        guard age <= currentAgeLimit else { return "cached" }
        if let latestTimestamp, location.timestamp <= latestTimestamp { return "out_of_order" }
        guard CLLocationCoordinate2DIsValid(location.coordinate), location.horizontalAccuracy >= 0 else {
            return "invalid_position"
        }
        return "current"
    }

    func isCurrent(at date: Date) -> Bool {
        state == "current" && date.timeIntervalSince(location.timestamp) <= Self.currentAgeLimit
    }
    var simulated: String {
        guard let source = location.sourceInformation else { return "未知" }
        return source.isSimulatedBySoftware ? "是" : "否"
    }
    var accessory: String {
        guard let source = location.sourceInformation else { return "未知" }
        return source.isProducedByAccessory ? "是" : "否"
    }
}

@MainActor
final class LocationMonitor: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var samples: [Sample] = []
    @Published var count = 0
    @Published var running = false
    @Published var status = "点开始后允许使用定位，并开启精确位置。"
    @Published var precision = "尚未确认"
    @Published var exportURL: URL?
    @Published var latestSample: Sample?
    @Published var historicalCount = 0
    @Published var waitingForLocation = false
    private let manager = CLLocationManager()
    private var file: FileHandle?
    private var previousLocation: CLLocation?
    private var previousCallbackUptime: TimeInterval?
    private let iso = ISO8601DateFormatter()

    override init() {
        super.init()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = kCLDistanceFilterNone
        manager.activityType = .fitness
        manager.pausesLocationUpdatesAutomatically = false
    }

    func start() {
        guard !running else { return }
        do {
            let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let name = "location-\(Int(Date().timeIntervalSince1970)).csv"
            let url = folder.appendingPathComponent(name)
            let header = "received_at,location_timestamp,callback_gap_s,location_age_s,latitude,longitude,horizontal_accuracy_m,speed_mps,speed_accuracy_mps,course_deg,course_accuracy_deg,is_simulated_by_software,is_produced_by_accessory,derived_speed_mps,accuracy_authorization,sample_state\n"
            try Data(header.utf8).write(to: url, options: .atomic)
            file = try FileHandle(forWritingTo: url)
            try file?.seekToEnd()
            exportURL = url
            samples = []
            count = 0
            latestSample = nil
            historicalCount = 0
            waitingForLocation = false
            previousLocation = nil
            previousCallbackUptime = nil
            running = true
            status = "等待位置；请保持此 App 在前台。"
            if manager.authorizationStatus == .notDetermined {
                manager.requestWhenInUseAuthorization()
            } else {
                updateAuthorization()
            }
        } catch {
            status = "无法创建记录：\(error.localizedDescription)"
            running = false
            try? file?.close()
            file = nil
        }
    }

    func stop() {
        manager.stopUpdatingLocation()
        running = false
        do {
            try file?.synchronize()
            try file?.close()
            file = nil
            status = "已停止，共记录 \(count) 个位置。"
        } catch {
            file = nil
            status = "文件保存出现错误：\(error.localizedDescription)"
        }
    }

    private func updateAuthorization() {
        precision = manager.accuracyAuthorization == .fullAccuracy ? "精确位置" : "大致位置"
        guard running else { return }
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            manager.startUpdatingLocation()
            status = "记录中；请保持此 App 在前台。"
        case .denied, .restricted:
            stop()
            status = "定位未获授权，请到设置中允许定位。"
        default: break
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        updateAuthorization()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard running else { return }
        let now = Date()
        let uptime = ProcessInfo.processInfo.systemUptime
        let gap = previousCallbackUptime.map { uptime - $0 }
        previousCallbackUptime = uptime
        for (index, location) in locations.enumerated() {
            let state = Sample.state(for: location, receivedAt: now, latestTimestamp: latestSample?.location.timestamp)
            var derived: Double?
            if state == "current", let previous = previousLocation {
                let dt = location.timestamp.timeIntervalSince(previous.timestamp)
                let sameSource = previous.sourceInformation?.isSimulatedBySoftware == location.sourceInformation?.isSimulatedBySoftware &&
                    previous.sourceInformation?.isProducedByAccessory == location.sourceInformation?.isProducedByAccessory
                if dt > 0, dt <= Sample.currentAgeLimit, sameSource,
                   previous.horizontalAccuracy >= 0, location.horizontalAccuracy >= 0 {
                    derived = location.distance(from: previous) / dt
                }
            }
            let sample = Sample(receivedAt: now, location: location,
                                callbackGap: index == 0 ? gap : nil, derivedSpeed: derived, state: state)
            let source = location.sourceInformation
            let fields = [
                iso.string(from: now), iso.string(from: location.timestamp),
                index == 0 ? gap.map { String($0) } ?? "" : "",
                String(now.timeIntervalSince(location.timestamp)),
                String(location.coordinate.latitude), String(location.coordinate.longitude),
                String(location.horizontalAccuracy), String(location.speed),
                String(location.speedAccuracy), String(location.course), String(location.courseAccuracy),
                source.map { $0.isSimulatedBySoftware ? "true" : "false" } ?? "unknown",
                source.map { $0.isProducedByAccessory ? "true" : "false" } ?? "unknown",
                derived.map { String($0) } ?? "",
                manager.accuracyAuthorization == .fullAccuracy ? "full" : "reduced", state
            ]
            do {
                try file?.write(contentsOf: Data((fields.joined(separator: ",") + "\n").utf8))
            } catch {
                stop()
                status = "写入失败：\(error.localizedDescription)"
                return
            }
            samples.insert(sample, at: 0)
            if samples.count > 20 { samples.removeLast(samples.count - 20) }
            if state == "current" {
                latestSample = sample
                previousLocation = location
                waitingForLocation = false
                status = "记录中；请保持此 App 在前台。"
            } else {
                historicalCount += 1
                if latestSample == nil && !waitingForLocation {
                    status = "收到历史或无效位置，等待新的定位；原始数据已记录。"
                }
            }
            count += 1
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard running else { return }
        waitingForLocation = true
        let nsError = error as NSError
        if nsError.domain == kCLErrorDomain && nsError.code == CLError.locationUnknown.rawValue {
            status = "暂时无法获取位置，正在等待系统更新；记录仍在继续。"
        } else if nsError.domain == kCLErrorDomain && nsError.code == CLError.denied.rawValue {
            stop()
            status = "定位未获授权或定位服务已关闭，请在设置中检查。"
        } else {
            status = "定位暂不可用（\(nsError.domain)，错误 \(nsError.code)）；正在等待更新。"
        }
    }
}

struct ProbeView: View {
    @StateObject private var monitor = LocationMonitor()
    private func number(_ value: Double?, suffix: String = "") -> String {
        guard let value else { return "未知" }
        return String(format: "%.3f", value) + suffix
    }

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 1)) { context in
            List {
                Section("记录") {
                    Text(monitor.running && !monitor.waitingForLocation &&
                         monitor.latestSample.map { !$0.isCurrent(at: context.date) } == true
                         ? "暂未收到新位置，正在等待系统更新。" : monitor.status)
                    LabeledContent("位置授权", value: monitor.precision)
                    LabeledContent("已记录", value: "\(monitor.count) 个位置")
                    if monitor.historicalCount > 0 {
                        LabeledContent("历史或无效样本", value: "\(monitor.historicalCount) 条，已保留在 CSV")
                    }
                    Button(monitor.running ? "停止记录" : "开始新记录") {
                        if monitor.running { monitor.stop() } else { monitor.start() }
                    }
                    if !monitor.running, let url = monitor.exportURL {
                        ShareLink("导出 CSV 记录", item: url)
                    }
                    Button("打开此 App 的设置") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                }
                if let sample = monitor.latestSample {
                    let current = sample.isCurrent(at: context.date) && !monitor.waitingForLocation
                    Section(current ? "最近有效位置" : "最近有效位置（等待更新）") {
                        LabeledContent("位置时间", value: sample.location.timestamp.formatted(date: .omitted, time: .standard))
                        LabeledContent("距今", value: number(max(0, context.date.timeIntervalSince(sample.location.timestamp)), suffix: " s"))
                        LabeledContent("系统速度", value: !current ? "等待新定位" : sample.location.speed < 0 ? "无效（\(sample.location.speed)）" : number(sample.location.speed * 3.6, suffix: " km/h"))
                        LabeledContent("坐标推算速度", value: current ? number(sample.derivedSpeed.map { $0 * 3.6 }, suffix: " km/h") : "等待新定位")
                        LabeledContent("水平精度", value: sample.location.horizontalAccuracy < 0 ? "无效" : number(sample.location.horizontalAccuracy, suffix: " m"))
                        LabeledContent("软件模拟标记", value: current ? sample.simulated : "历史样本：\(sample.simulated)")
                        LabeledContent("外设来源标记", value: current ? sample.accessory : "历史样本：\(sample.accessory)")
                        LabeledContent("回调间隔", value: number(sample.callbackGap, suffix: " s"))
                        Text(String(format: "纬度 %.7f， 经度 %.7f", sample.location.coordinate.latitude, sample.location.coordinate.longitude))
                            .font(.footnote).textSelection(.enabled)
                    }
                }
                Section("说明") {
                    Text("保持本页前台。日志保存在手机本地，可停止后手动导出。位置来源缺失时显示未知，不推断为否。")
                    Text("超过 10 秒、时间倒退或无效的位置保留在 CSV，不替换最近有效位置。旧样本不代表当前仍在模拟。")
                    Text("系统速度原样记录。坐标推算仅使用同来源、时间相邻的有效位置；模拟与真实位置切换时不推算速度。负速度或负精度表示无效。")
                    Text("这里测量的是本诊断 App 收到的数据；其他 App 的授权、采样及处理方式可能不同。")
                }
            }
            }
            .navigationTitle("定位诊断")
        }
    }
}
