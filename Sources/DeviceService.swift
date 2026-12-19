import Foundation
import Darwin
import IOKit

struct Phone: Identifiable, Hashable {
    let id: String
    let name: String
    let model: String
    let version: String
    let connection: String
    let transport: String
    let usbConnected: Bool
    let developerMode: String
    let paired: Bool
    var developerModeEnabled: Bool { developerMode == "已开启" }
    var usesWiredTransport: Bool { ["wired", "usb"].contains(transport.lowercased()) }
    var developerChannelConnected: Bool { connection.lowercased() == "connected" }
    // A USB-attached phone can have no developer tunnel until the first
    // command. Conversely, an old wired transport record is not USB presence.
    var available: Bool { usbConnected || (!usesWiredTransport && ["connected", "available", "disconnected"].contains(connection.lowercased())) }
    var connected: Bool { usbConnected || (!usesWiredTransport && developerChannelConnected) }
    var stateLabel: String {
        if usbConnected { return "USB 已连接" }
        if usesWiredTransport { return paired ? "已配对 · 未连接" : "未连接" }
        switch connection.lowercased() {
        case "connected":
            if transport.lowercased().contains("network") { return "无线已连接" }
            return "开发通道已连接"
        case "connecting": return "正在连接"
        case "available": return "可发现"
        case "disconnected": return paired ? "已配对 · 未连接" : "未连接"
        case "unavailable": return "离线"
        default: return "状态未知"
        }
    }
}

struct CommandResult: Sendable {
    let data: Data?
    let output: String
}

enum DeviceService {
    static let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("LocationConsole", isDirectory: true)

    static func prepareDirectory() throws {
        try FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: support.path)
    }

    static func developerDirectory(_ path: String) throws -> String {
        let expanded = (path.trimmingCharacters(in: .whitespacesAndNewlines) as NSString).expandingTildeInPath
        let dir = expanded.hasSuffix(".app") ? expanded + "/Contents/Developer" : expanded
        guard FileManager.default.fileExists(atPath: dir + "/usr/bin/devicectl") else {
            throw ConsoleError("找不到 Xcode 的 devicectl。请在帮助与设置中选择完整的 Xcode.app；命令行工具目录不能替代完整 Xcode。")
        }
        return dir
    }

    static func discoverXcode(preferred: String?) -> String {
        if let preferred, (try? developerDirectory(preferred)) != nil { return preferred }
        let standard = "/Applications/Xcode.app"
        if (try? developerDirectory(standard)) != nil { return standard }
        for parent in [URL(fileURLWithPath: "/Applications"), FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications")] {
            let apps = (try? FileManager.default.contentsOfDirectory(at: parent, includingPropertiesForKeys: nil)) ?? []
            for app in apps.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) where app.pathExtension == "app" && app.lastPathComponent.lowercased().contains("xcode") {
                if (try? developerDirectory(app.path)) != nil { return app.path }
            }
        }
        return preferred ?? standard
    }

    static func appURL(for path: String) -> URL {
        let expanded = (path.trimmingCharacters(in: .whitespacesAndNewlines) as NSString).expandingTildeInPath
        let url = URL(fileURLWithPath: expanded)
        return expanded.hasSuffix("/Contents/Developer") ? url.deletingLastPathComponent().deletingLastPathComponent() : url
    }

    static func run(_ arguments: [String], xcode: String, timeout: Int = 25) async throws -> CommandResult {
        let directory = try developerDirectory(xcode)
        do {
            return try await ProcessRunner.run(executable: "/usr/bin/xcrun", arguments: ["devicectl"] + arguments,
                                               environment: ["DEVELOPER_DIR": directory], timeout: timeout, deviceJSON: true)
        } catch let failure as ToolFailure {
            throw ConsoleError("Xcode 命令失败（\(failure.status)）。\n\(failure.output.isEmpty ? "请解锁手机、信任 Mac 并开启开发者模式；在环境检查页面查看准备步骤。" : failure.output)")
        } catch is ToolTimeout {
            throw ConsoleError("Xcode 命令超时，设备状态未确认。若刚才在启动模拟，请使用「停止并清除」后在手机上确认。")
        }
    }

    static func phones(from data: Data?) throws -> [Phone] {
        guard let data, let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let result = json["result"] as? [String: Any], let devices = result["devices"] as? [[String: Any]] else {
            throw ConsoleError("Xcode 返回的设备列表格式无法识别，请查看日志。")
        }
        let attachedUSBPhones = usbPhoneIdentifiers()
        return devices.compactMap { item in
            let properties = item["properties"] as? [String: Any] ?? [:]
            let hardware = properties["hardware"] as? [String: Any] ?? item["hardwareProperties"] as? [String: Any] ?? [:]
            guard hardware["deviceType"] as? String == "iPhone" else { return nil }
            let state = properties["state"] as? [String: Any] ?? [:]
            let software = properties["software"] as? [String: Any] ?? [:]
            let old = item["deviceProperties"] as? [String: Any] ?? [:]
            let connection = properties["connection"] as? [String: Any] ?? item["connectionProperties"] as? [String: Any] ?? [:]
            let version = software["osVersionNumber"] as? [String: Any]
            let identifier = hardware["udid"] as? String ?? item["identifier"] as? String
            guard let identifier else { return nil }
            let mode = state["developerModeStatus"] as? [String: Any]
            let developer = mode?["enabled"] != nil || old["developerModeStatus"] as? String == "enabled"
            return Phone(id: identifier, name: state["name"] as? String ?? old["name"] as? String ?? "iPhone",
                         model: hardware["marketingName"] as? String ?? "iPhone",
                         version: version?["stringValue"] as? String ?? old["osVersionNumber"] as? String ?? "未知",
                         connection: connection["state"] as? String ?? connection["tunnelState"] as? String ?? "unknown",
                         transport: connection["transportType"] as? String ?? "unknown",
                         usbConnected: attachedUSBPhones.contains(normalizedUSBIdentifier(identifier)),
                         developerMode: developer ? "已开启" : "未开启或未知", paired: connection["pairingState"] as? String == "paired")
        }.sorted { $0.available && !$1.available }
    }

    private static func normalizedUSBIdentifier(_ identifier: String) -> String {
        identifier.lowercased().filter { $0.isHexDigit }
    }

    private static func usbPhoneIdentifiers() -> Set<String> {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOUSBHostDevice"), &iterator) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }
        var identifiers = Set<String>()
        while true {
            let device = IOIteratorNext(iterator)
            guard device != 0 else { break }
            defer { IOObjectRelease(device) }
            let product = IORegistryEntryCreateCFProperty(device, "USB Product Name" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String ?? ""
            guard product.localizedCaseInsensitiveContains("iPhone"),
                  let serial = IORegistryEntryCreateCFProperty(device, "USB Serial Number" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String else { continue }
            let normalized = normalizedUSBIdentifier(serial)
            if !normalized.isEmpty { identifiers.insert(normalized) }
        }
        return identifiers
    }
}
