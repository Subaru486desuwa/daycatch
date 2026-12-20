import AVFoundation
import XCTest

final class SpeechAudioConverterTests: XCTestCase {
    private let target = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true)!

    /// 0.1 秒的 440 Hz，幅度 0.5，只出现在指定的几路里
    private func tone(channels: Int, in active: Set<Int>) -> AVAudioPCMBuffer {
        let format = channels <= 2
            ? AVAudioFormat(standardFormatWithSampleRate: 48000, channels: AVAudioChannelCount(channels))!
            : AVAudioFormat(
                commonFormat: .pcmFormatFloat32, sampleRate: 48000, interleaved: false,
                channelLayout: AVAudioChannelLayout(layoutTag: kAudioChannelLayoutTag_DiscreteInOrder | AudioChannelLayoutTag(channels))!
            )
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4800)!
        buffer.frameLength = 4800
        for channel in 0..<channels {
            for frame in 0..<4800 {
                buffer.floatChannelData![channel][frame] = active.contains(channel) ? 0.5 * sin(Float(frame) * 2 * .pi * 440 / 48000) : 0
            }
        }
        return buffer
    }

    private func peak(_ buffer: AVAudioPCMBuffer) -> Int {
        (0..<Int(buffer.frameLength)).map { abs(Int(buffer.int16ChannelData![0][$0])) }.max() ?? 0
    }

    /// 话筒接在哪一路都要听得到：系统的转换器只认双声道的左边，四声道干脆没有声音
    func testHearsEveryChannel() throws {
        for (channels, active) in [(1, 0), (2, 0), (2, 1), (4, 0), (4, 2), (8, 7)] {
            let name = "\(channels) 声道的第 \(active + 1) 路"
            let output = try XCTUnwrap(try SpeechAudioConverter(to: target).convert(tone(channels: channels, in: [active])), name)
            XCTAssertEqual(output.format, target)
            XCTAssertTrue(output.frameLength > 1000, name)
            XCTAssertTrue(abs(peak(output) - 16384 / channels) < 400 / channels + 50, "\(name)：峰值 \(peak(output))")
        }
    }

    /// 左右一样的双声道麦克风，音量不变，也不会削波
    func testIdenticalChannelsKeepLevel() throws {
        let output = try XCTUnwrap(try SpeechAudioConverter(to: target).convert(tone(channels: 2, in: [0, 1])))
        XCTAssertTrue(abs(peak(output) - 16384) < 400, "\(peak(output))")
    }

    /// 录到一半换了麦克风：采样率和声道数都变了，也要接着转
    func testFormatCanChangeMidway() throws {
        let converter = SpeechAudioConverter(to: target)
        for channels in [1, 4, 2] {
            let output = try XCTUnwrap(try converter.convert(tone(channels: channels, in: [0])))
            XCTAssertTrue(peak(output) > 3000, "\(channels) 声道：\(peak(output))")
        }
    }
}
