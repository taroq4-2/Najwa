// Makes the notification sounds from the Android recordings: the first 29 seconds (iOS allows up to 30), fading out.
// usage: swift ios/scripts/make_sounds.swift <raw folder> <output folder>
import AVFoundation

let raw = URL(fileURLWithPath: CommandLine.arguments[1]), out = URL(fileURLWithPath: CommandLine.arguments[2])
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
for (source, name) in [("adhan_1.m4a", "adhan1"), ("adhan_2.m4a", "adhan2")] {
    let file = try AVAudioFile(forReading: raw.appendingPathComponent(source))
    let format = file.processingFormat
    let frames = AVAudioFrameCount(min(Double(file.length), 29.0 * format.sampleRate))
    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
    try file.read(into: buffer, frameCount: frames)
    let fade = Int(min(2.5 * format.sampleRate, Double(buffer.frameLength)))
    for c in 0..<Int(format.channelCount) {
        let p = buffer.floatChannelData![c]
        for i in 0..<fade { p[Int(buffer.frameLength) - 1 - i] *= Float(i) / Float(fade) }
    }
    let wav = out.appendingPathComponent(name + ".wav")
    do {
        let target = try AVAudioFile(forWriting: wav, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: format.sampleRate,
                                                                AVNumberOfChannelsKey: format.channelCount, AVLinearPCMBitDepthKey: 16], commonFormat: format.commonFormat, interleaved: format.isInterleaved)
        try target.write(from: buffer)
    }
    let convert = Process()
    convert.executableURL = URL(fileURLWithPath: "/usr/bin/afconvert")
    convert.arguments = ["-f", "caff", "-d", "ima4@22050", "-c", "1", wav.path, out.appendingPathComponent(name + ".caf").path]
    try convert.run()
    convert.waitUntilExit()
    try FileManager.default.removeItem(at: wav)
    print(name, Double(frames) / format.sampleRate, "seconds")
}
