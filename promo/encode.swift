// encode frames wav|- out.mp4 fps [Mbit/s] : JPEG sequence + optional WAV -> H.264/AAC MP4 with AVFoundation
import AVFoundation
import CoreImage
let a = CommandLine.arguments, dir = a[1], fps = Int32(a[4])!, out = URL(fileURLWithPath: a[3])
let names = try FileManager.default.contentsOfDirectory(atPath: dir).filter { $0.hasPrefix("f") && $0.hasSuffix(".jpg") }.sorted()
let ctx = CIContext(options: [.workingColorSpace: NSNull()]), W = 1080, H = 1920
let w = try AVAssetWriter(outputURL: out, fileType: .mp4); w.shouldOptimizeForNetworkUse = true
let v = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: W, AVVideoHeightKey: H,
  AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2, AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2],
  AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: (a.count > 5 ? Int(a[5])! : 16) * 1_000_000, AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel, AVVideoMaxKeyFrameIntervalKey: 60]])
let ad = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: v, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: W, kCVPixelBufferHeightKey as String: H])
let sound = a[2] != "-", au = AVURLAsset(url: URL(fileURLWithPath: sound ? a[2] : "/dev/null"))
var rd: AVAssetReader?, ro: AVAssetReaderTrackOutput?
if sound { rd = try AVAssetReader(asset: au); let tr = try await au.loadTracks(withMediaType: .audio)[0]
ro = AVAssetReaderTrackOutput(track: tr, outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false]); rd!.add(ro!) }
let s = AVAssetWriterInput(mediaType: .audio, outputSettings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48000, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 256000])
w.add(v); if sound { w.add(s) }; w.startWriting(); w.startSession(atSourceTime: .zero); rd?.startReading()
var i = 0, audioDone = !sound
while i < names.count || !audioDone {
  var busy = false
  if i < names.count, v.isReadyForMoreMediaData {
    autoreleasepool { let img = CIImage(contentsOf: URL(fileURLWithPath: dir + "/" + names[i]), options: [.colorSpace: NSNull()])!; var pb: CVPixelBuffer?; CVPixelBufferPoolCreatePixelBuffer(nil, ad.pixelBufferPool!, &pb); ctx.render(img, to: pb!, bounds: CGRect(x: 0, y: 0, width: W, height: H), colorSpace: nil); if !ad.append(pb!, withPresentationTime: CMTime(value: Int64(i), timescale: fps)) { fatalError("\(String(describing: w.error))") } }
    i += 1; busy = true; if i == names.count { v.markAsFinished() } }
  if !audioDone, s.isReadyForMoreMediaData { if let b = ro!.copyNextSampleBuffer() { s.append(b) } else { s.markAsFinished(); audioDone = true }; busy = true }
  if !busy { usleep(2000) }
}
await w.finishWriting(); print(w.status == .completed ? "ok" : "FAILED \(String(describing: w.error))", names.count, "frames")
