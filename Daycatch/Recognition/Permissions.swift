import AppKit
import AVFoundation

/// 系统权限：查看、请求，以及打开系统设置里对应的那一页。请求只有第一次会弹窗
@MainActor
enum Permissions {
    static var isAccessibilityTrusted: Bool { AXIsProcessTrusted() }
    static func promptAccessibility() { _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) }

    static var hasScreenRecordingAccess: Bool { CGPreflightScreenCaptureAccess() }
    static func requestScreenRecording() { CGRequestScreenCaptureAccess() }

    static func requestMicrophone() async -> Bool { await AVCaptureDevice.requestAccess(for: .audio) }

    enum Pane: String {
        case accessibility = "Accessibility", screenRecording = "ScreenCapture", calendars = "Calendars", reminders = "Reminders", microphone = "Microphone"
    }

    static func openSystemSettings(_ pane: Pane) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(pane.rawValue)")!)
    }
}
