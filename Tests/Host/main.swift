import AVFoundation
let description = AudioComponentDescription(componentType:kAudioUnitType_Effect,componentSubType:0x4d734473,componentManufacturer:0x416e6777,componentFlags:0,componentFlagsMask:0)
for channels: UInt32 in [1,2] {
    let au = try MuseUnit(componentDescription:description)
    let format = AVAudioFormat(standardFormatWithSampleRate:48000,channels:channels)!
    try au.inputBusses[0].setFormat(format)
    try au.outputBusses[0].setFormat(format)
    try au.allocateRenderResources()
    let buffer = AVAudioPCMBuffer(pcmFormat:format,frameCapacity:256)!
    buffer.frameLength = 256
    var flags = AudioUnitRenderActionFlags()
    var time = AudioTimeStamp()
    let status = au.internalRenderBlock(&flags,&time,256,0,buffer.mutableAudioBufferList,nil) { _,_,frames,_,list in
        for b in UnsafeMutableAudioBufferListPointer(list) {
            for i in 0..<Int(frames) { b.mData!.assumingMemoryBound(to:Float.self)[i] = sin(Float(i)*0.1)*0.1 }
        }
        return 0
    }
    precondition(status == 0 && abs(buffer.floatChannelData![0][80]) > 0.1)
    au.store.session.trim = 5
    let snapshot = au.fullState
    au.store.session.trim = 0
    au.fullState = snapshot
    precondition(au.store.session.trim == 5)
    au.deallocateRenderResources()
}
print("AU mono/stereo render and fullState passed")
let store = Store()
store.session.select(Preset.catalog[4])
let reference = store.level(store.session.current)
store.modernize()
precondition(abs(reference-store.level(store.session.current)) < 1)
print("Modernized reference within 1 dB")
let modes = try MuseUnit(componentDescription:description)
modes.shouldBypassEffect = true
precondition(modes.store.session.bypass)
print("Host bypass reaches processor")
let snapshotAU = try MuseUnit(componentDescription:description)
snapshotAU.store.session.select(Preset.catalog[4])
snapshotAU.store.modernize()
let before = snapshotAU.store.session.original!
snapshotAU.store.session.restoreOriginal()
precondition(snapshotAU.store.session.current.id == before.id)
precondition(snapshotAU.store.session.baseline.id == before.id)
print("Original fuzz baseline restored")
let transition = try MuseUnit(componentDescription:description)
try transition.allocateRenderResources()
let samples = AVAudioPCMBuffer(pcmFormat:transition.outputBusses[0].format,frameCapacity:256)!
samples.frameLength = 256
var phase: Float = 0
func renderTransition() -> [Float] {
    var flags = AudioUnitRenderActionFlags()
    var time = AudioTimeStamp()
    let status = transition.internalRenderBlock(&flags,&time,256,0,samples.mutableAudioBufferList,nil) { _,_,frames,_,list in
        for i in 0..<Int(frames) {
            for b in UnsafeMutableAudioBufferListPointer(list) {
                b.mData!.assumingMemoryBound(to:Float.self)[i] = sin(phase)*0.08
            }
            phase += 0.02
        }
        return 0
    }
    precondition(status==0)
    return Array(UnsafeBufferPointer(start:samples.floatChannelData![0],count:256))
}
for _ in 0..<8 { _ = renderTransition() }
let previous = renderTransition().last!
transition.store.session.current.values[18] = 0
transition.store.session.current.values[15] = 0
let next = renderTransition()
precondition(abs(previous-next[7])<0.08)
print("Amp and drive switch continuity passed")
try checkDistortion(MuseUnit(componentDescription:description))
let buzzUnit = try MuseUnit(componentDescription:description)
try buzzUnit.allocateRenderResources()
let processor = buzzUnit.store.processor
beginBuzzCapture(processor)
let idleBuffer = AVAudioPCMBuffer(pcmFormat:buzzUnit.outputBusses[0].format,frameCapacity:256)!
idleBuffer.frameLength = 256
var sampleNumber = 0
func feedHum() {
    for _ in 0..<180 {
        var flags = AudioUnitRenderActionFlags()
        var time = AudioTimeStamp()
        let status = buzzUnit.internalRenderBlock(&flags,&time,256,0,idleBuffer.mutableAudioBufferList,nil) { _,_,count,_,list in
            let channel = UnsafeMutableAudioBufferListPointer(list)
            for i in 0..<Int(count) {
                channel[0].mData!.assumingMemoryBound(to:Float.self)[i] = 0
                channel[1].mData!.assumingMemoryBound(to:Float.self)[i] = Float(0.005*sin(2*Double.pi*50*Double(sampleNumber)/44100))
                sampleNumber += 1
            }
            return 0
        }
        precondition(status==0)
    }
}
feedHum()
let learned = readBuzzMask(processor)
precondition(learned==1)
buzzUnit.store.session.buzzMask = Int(learned)
buzzUnit.store.session.select(Preset.catalog[2])
let saved = buzzUnit.fullState
buzzUnit.store.session.buzzMask = nil
buzzUnit.fullState = saved
precondition(buzzUnit.store.session.buzzMask == 1)
print("Stereo buzz capture and recall passed")
let unfiltered = meter(processor,0)
let residual = detectorPeak(processor)
precondition(unfiltered > 0.004 && residual > 0.004)
print("Gate detector metering passed")
muteOutput(transition.store.processor,1)
precondition(renderTransition().suffix(100).allSatisfy { $0 == 0 })
muteOutput(transition.store.processor,0)
precondition(renderTransition().suffix(100).contains { abs($0)>0.001 })
print("Temporary output mute and recovery passed")

feedHum() // let the learned filters settle
_ = detectorPeak(processor)
feedHum()
let cleanIdle = detectorPeak(processor)
precondition(cleanIdle < unfiltered * 0.01)
precondition(meter(processor,0) > 0.004)
print("Calibration sees filtered idle while input meter retains raw hum")
