import AVFoundation
import Combine

final class Store: ObservableObject {
    let processor = createProcessor()
    @Published var session = Session() { didSet { send() } }
    @Published var comparing = false { didSet { send() } }
    @Published var notice = ""
    var previewMask: Int? { didSet { send() } }
    @Published private(set) var testingMute = false
    func testMonitoring() {
        guard !testingMute else { return }
        testingMute = true
        muteOutput(processor,1)
        DispatchQueue.main.asyncAfter(deadline:.now()+3) { [weak self] in
            guard let self else { return }
            muteOutput(self.processor,0)
            self.testingMute = false
        }
    }
    init() { send() }
    deinit { destroyProcessor(processor) }

    func level(_ preset:Preset) -> Float {
        referenceLevel(preset.values,Int32(preset.values.count))
    }
    func matched(_ p:Preset, to reference:Preset) -> Preset {
        var result = p
        let target = level(reference)
        for _ in 0..<2 {
            let gain = result.values[29] + target - level(result)
            result.values[29] = min(12,max(-24,gain))
        }
        return result
    }
    func modernize() {
        var next = session
        next.modernize()
        next.current = matched(next.current,to:session.current)
        next.baseline = next.current
        session = next
    }
    func send() {
        let p = comparing ? matched(session.baseline,to:session.current) : session.current
        var v = p.values
        v[8] = session.trim
        v[30] = session.bypass ? 1 : 0
        if p.automatic, let gate = session.suggestedGate { v[5] = gate }
        let mask = session.buzzEnabled == false ? 0 : session.buzzMask ?? 0
        publish(processor,v,Int32(v.count),Int32(previewMask ?? mask))
    }
}

final class MuseUnit: AUAudioUnit {
    let store = Store()
    private var inputs: AUAudioUnitBusArray!
    private var outputs: AUAudioUnitBusArray!
    override var inputBusses: AUAudioUnitBusArray { inputs }
    override var outputBusses: AUAudioUnitBusArray { outputs }
    override var channelCapabilities: [NSNumber]? { [1,1,2,2] }
    override var internalRenderBlock: AUInternalRenderBlock { renderer(store.processor) }
    override init(componentDescription:AudioComponentDescription,
                  options:AudioComponentInstantiationOptions = []) throws {
        try super.init(componentDescription:componentDescription,options:options)
        let format = AVAudioFormat(standardFormatWithSampleRate:44100,channels:2)!
        func makeBus() throws -> AUAudioUnitBus {
            let b = try AUAudioUnitBus(format:format)
            b.maximumChannelCount = 2
            return b
        }
        inputs = try AUAudioUnitBusArray(audioUnit:self,busType:.input,busses:[makeBus()])
        outputs = try AUAudioUnitBusArray(audioUnit:self,busType:.output,busses:[makeBus()])
    }
    override func allocateRenderResources() throws {
        let f = inputs[0].format
        guard f == outputs[0].format, f.isStandard, (1...2).contains(f.channelCount),
              (8000...192000).contains(f.sampleRate) else {
            throw NSError(domain:NSOSStatusErrorDomain,code:Int(kAudioUnitErr_FormatNotSupported))
        }
        try super.allocateRenderResources()
        prepare(store.processor,f.sampleRate,Int32(f.channelCount),Int32(maximumFramesToRender))
    }

    private func onMain<T>(_ work: () -> T) -> T {
        Thread.isMainThread ? work() : DispatchQueue.main.sync(execute:work)
    }
    override var shouldBypassEffect: Bool {
        get { onMain { store.session.bypass } }
        set { onMain { store.session.bypass = newValue } }
    }

    override var fullState: [String:Any]? {
        get {
            var state = super.fullState ?? [:]
            state["MuseSession"] = onMain { try? JSONEncoder().encode(store.session) }
            return state
        }
        set {
            guard let data = newValue?["MuseSession"] as? Data else { return }
            onMain {
                do {
                    let restored = try Session.decode(data)
                    store.comparing = false
                    store.session = restored
                } catch { store.notice = "Invalid project preset. Current sound kept. Retry or adjust manually." }
            }
        }
    }
}
