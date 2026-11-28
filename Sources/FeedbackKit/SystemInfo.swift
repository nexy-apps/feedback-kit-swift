import Foundation

/// アプリと Mac の情報（部品が自分で集める）
struct SystemInfo: Equatable, Sendable {
    /// 版（CFBundleShortVersionString）
    var version: String
    /// ビルド番号（CFBundleVersion）
    var build: String?
    /// macOS の版（例 26.1）
    var osVersion: String
    /// Mac の種類（Apple Silicon か Intel）
    var macKind: String

    /// context の「版」の値（例 0.1.0（1））
    var versionText: String {
        guard let build, !build.isEmpty, build != version else { return version }
        return "\(version)（\(build)）"
    }

    /// いま動いているアプリと Mac の情報を集める
    static func current(bundle: Bundle = .main) -> SystemInfo {
        let info = bundle.infoDictionary ?? [:]
        let version = (info["CFBundleShortVersionString"] as? String) ?? "不明"
        let build = info["CFBundleVersion"] as? String
        return SystemInfo(
            version: version,
            build: build,
            osVersion: osVersionText(ProcessInfo.processInfo.operatingSystemVersion),
            macKind: isAppleSilicon() ? "Apple Silicon" : "Intel"
        )
    }

    /// 26.1.0 は 26.1、26.1.2 は 26.1.2 と書く
    static func osVersionText(_ version: OperatingSystemVersion) -> String {
        var text = "\(version.majorVersion).\(version.minorVersion)"
        if version.patchVersion != 0 { text += ".\(version.patchVersion)" }
        return text
    }

    /// Mac が Apple Silicon か。
    /// Intel 向けのアプリを変換して動かしているときも Mac そのものの種類を返すよう、
    /// アプリの作りではなく Mac に問い合わせる
    static func isAppleSilicon() -> Bool {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname("hw.optional.arm64", &value, &size, nil, 0) == 0 else {
            #if arch(arm64)
            return true
            #else
            return false
            #endif
        }
        return value == 1
    }
}
