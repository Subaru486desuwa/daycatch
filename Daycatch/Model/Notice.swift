import Foundation

/// 出错或要用户处理时的说明：怎么了、怎么办、能点什么
struct Notice: Equatable, Sendable {
    enum Action: Sendable { case retry, openSettings, recapture, calendarPrivacy, remindersPrivacy }

    var title: String
    var message: String
    var action: Action?
}

/// 知道该怎么办的错误
protocol NoticeError: LocalizedError { var notice: Notice { get } }
extension NoticeError { var errorDescription: String? { notice.title } }

/// 只有一句说明的错误
struct Failure: LocalizedError {
    var errorDescription: String?
    init(_ reason: String) { errorDescription = reason }
}

extension Notice {
    init(_ error: any Error) { self = (error as? any NoticeError)?.notice ?? .failed(error.localizedDescription) }

    static func failed(_ reason: String) -> Notice { Notice(title: L("识别失败", "Recognition failed"), message: reason, action: .retry) }
}
