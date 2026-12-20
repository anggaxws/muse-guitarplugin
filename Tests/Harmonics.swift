import AVFoundation

// Measure the third harmonic relative to the fundamental, independent of output gain.
func checkDistortion(_ unit: AUAudioUnit) throws {
    let format = AVAudioFormat(standardFormatWithSampleRate:48000,channels:1)!
    try unit.inputBusses[0].setFormat(format)
    try unit.outputBusses[0].setFormat(format)
    try unit.allocateRenderResources()
    defer { unit.deallocateRenderResources() }
    let frames: UInt32 = 240
    let block = unit.renderBlock
    let buffer = AVAudioPCMBuffer(pcmFormat:format,frameCapacity:frames)!
    buffer.frameLength = frames
    var time = AudioTimeStamp()
    time.mFlags = .sampleTimeValid
    let step = 2 * Double.pi * 82 / 48000
    var passed = true
    for bypass in [true,false] {
        unit.shouldBypassEffect = bypass
        for db in [-40,-30,-20] {
            let amplitude = pow(10.0,Double(db)/20)
            var a = 0.0, b = 0.0, c = 0.0, d = 0.0
            for index in 0..<240 {
                let start = time.mSampleTime
                var flags = AudioUnitRenderActionFlags()
                let status = block(&flags,&time,frames,0,buffer.mutableAudioBufferList) { _,_,count,_,list in
                    let input = list.pointee.mBuffers.mData!.assumingMemoryBound(to:Float.self)
                    for i in 0..<Int(count) {
                        input[i] = Float(amplitude*sin(step*(start+Double(i))))
                    }
                    return 0
                }
                guard status == 0 else { throw NSError(domain:NSOSStatusErrorDomain,code:Int(status)) }
                time.mSampleTime += Double(frames)
                if index < 40 { continue }
                for i in 0..<Int(frames) {
                    let phase = step*(start+Double(i))
                    let y = Double(buffer.floatChannelData![0][i])
                    a += y*sin(phase)
                    b += y*cos(phase)
                    c += y*sin(3*phase)
                    d += y*cos(3*phase)
                }
            }
            let ratio = hypot(c,d)/hypot(a,b)
            print(String(format:"82 Hz %d dBFS %@ third harmonic %.3f%%",db,bypass ? "dry" : "wet",100*ratio))
            passed = passed && (bypass ? ratio < 0.001 : ratio > 0.08)
        }
    }
    if !passed { exit(4) }
}
