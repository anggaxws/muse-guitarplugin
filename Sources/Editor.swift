import Combine
import SwiftUI

struct Editor: View {
    @ObservedObject var store: Store
    @StateObject private var ui = EditorState()
    private let timer = Timer.publish(every:0.06,on:.main,in:.common).autoconnect()
    private let key = "PersonalPresets.v1"
    private var current: Preset { store.session.current }
    private var results: [Preset] { store.session.search(ui.query) }

    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:12) {
                HStack {
                    Text("MUSE").font(.title.bold()).tracking(3)
                    Text("DISTORTION").foregroundColor(.orange).font(.headline)
                    Spacer()
                    Toggle("Compare",isOn:$store.comparing).toggleStyle(.button)
                        .help("Hear the starting sound with approximate level matching")
                    Toggle("Bypass",isOn:$store.session.bypass).toggleStyle(.button)
                }
                if store.session.bypass {
                    Text("BYPASSED · Dry guitar only. Turn off Bypass to hear distortion.")
                        .font(.headline).foregroundColor(.orange)
                } else {
                    Text("v0.4 · Compare plays the starting preset. Use Bypass to hear the dry guitar.")
                        .font(.caption).foregroundColor(.secondary)
                }
                Text("Bypass extra amps and cabinets. Hearing two guitars? Check direct and software monitoring.")
                    .font(.callout).foregroundColor(.secondary)
                meters
                Divider()
                browser
                HStack {
                    VStack(alignment:.leading) {
                        Text(current.name.isEmpty ? current.label : current.name).font(.title3.bold())
                        Text(current.part + " · " + current.provenance + " · " + current.notes).font(.caption)
                    }
                    Spacer()
                    if current.values[15] == 2 { Button("Modernize") { store.modernize() } }
                    if store.session.original != nil {
                        Button("Original") {
                            store.comparing = false
                            store.session.restoreOriginal()
                        }
                    }
                    Button("Reset part") { store.session.current = store.session.baseline }
                }
                if store.comparing { Text("Playing starting sound · estimated level match").foregroundColor(.orange) }
                controls(0..<8)
                DisclosureGroup("Input, hum and gate") {
                    controls(8..<15)
                    Toggle("Auto threshold",isOn:$store.session.current.automatic)
                    Text("Set Reduction to 0 for gate bypass. Buzz during notes can remain. Try another cable, guitar orientation or interface gain.")
                        .font(.caption)
                }
                DisclosureGroup("Drive, amp and cabinet") { controls(15..<25) }
                DisclosureGroup("Echo, reverb and output") { controls(25..<30) }
                DisclosureGroup("Performance · experiments") {
                    HStack {
                        control(31)
                        Button("Return to zero") { store.session.current.values[31] = 0 }
                    }
                    if current.values[15] == 2 { control(32) }
                    Text("Pitch adds variable delay up to 32 ms. Zero bypasses the shifter.").font(.caption)
                }
                Divider()
                HStack {
                    TextField("My riff",text:$ui.name)
                    Button("Save",action:save).disabled(ui.name.trimmingCharacters(in:.whitespaces).isEmpty)
                    Menu("Personal presets") {
                        ForEach(ui.library) { p in Button(p.name) { select(p) } }
                    }.frame(width:175).disabled(ui.library.isEmpty)
                }
                if !store.notice.isEmpty { Text(store.notice).foregroundColor(.orange) }
            }.padding(18)
        }
        .tint(.orange)
        .onReceive(timer,perform:readMeters)
        .onDisappear {
            ui.start = nil
            store.previewMask = nil
        }
        .onAppear {
            guard let data = UserDefaults.standard.data(forKey:key) else { return }
            if let items = try? JSONDecoder().decode([Preset].self,from:data), items.allSatisfy(\.valid) {
                ui.library = items
            } else { store.notice = "Personal presets unreadable. Retry or use manual controls." }
        }
    }

    private var browser: some View {
        VStack(alignment:.leading,spacing:6) {
            HStack {
                TextField("Search songs",text:$ui.query)
                Button("Cancel") {
                    ui.query = ""
                    store.notice = "Search cancelled. Sound unchanged."
                }
                Menu("Suggested…") {
                    Picker("Style",selection:$ui.style) {
                        ForEach(["Clean","Crunch","Fuzz","Heavy"],id:\.self) { Text($0) }
                    }
                    Picker("Part",selection:$ui.part) {
                        ForEach(["Rhythm","Lead"],id:\.self) { Text($0) }
                    }
                    Button("Apply \(ui.style) · \(ui.part)") { select(.suggestion(ui.query,ui.style,ui.part)) }
                }.frame(width:150)
            }
            if results.isEmpty { Text("No match. Choose a style and part under Suggested.").font(.caption) }
            ForEach(results.map(\.label).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } },id:\.self) { label in
                HStack {
                    Text(label).font(.callout)
                    Spacer()
                    ForEach(results.filter { $0.label == label }) { p in
                        Button(p.part) { select(p) }.foregroundColor(current.id == p.id ? .orange : .primary)
                    }
                }
            }
            Text("Missing a part? Use Suggested to build a starting sound.").font(.caption).foregroundColor(.secondary)
        }
    }

    private func select(_ p:Preset) {
        guard p.valid else { store.notice = "Invalid preset. Retry or use manual controls."; return }
        store.comparing = false
        store.session.select(p)
        store.notice = ""
    }

    private func save() {
        var p = current
        p.id = UUID().uuidString
        p.name = ui.name
        p.provenance = "Personal"
        let next = ui.library + [p]
        guard let data = try? JSONEncoder().encode(next) else { store.notice = "Save failed. Retry."; return }
        UserDefaults.standard.set(data,forKey:key)
        ui.library = next
        select(p)
        ui.name = ""
        store.notice = "Saved \(p.name)"
    }

    private var meters: some View {
        VStack(alignment:.leading) {
            HStack {
                Button(ui.start == nil ? "Check input" : "Cancel check") {
                    if ui.start != nil {
                        ui.start = nil
                        store.previewMask = nil
                        ui.prompt = "Check cancelled. Previous settings kept."
                        return
                    }
                    ui.rawIdle = -120
                    ui.measured = false
                    ui.requested = false
                    ui.learned = nil
                    ui.start = Date()
                    ui.check = InputCheck()
                    ui.prompt = "Mute strings for four seconds"
                }
                .disabled(store.testingMute || store.comparing || store.session.bypass)
                bar("In",ui.input,ui.clipUntil)
                Text(current.values[14] == 0 ? "Gate off" : (ui.gate ? "Gate open" : "Gate closed")).font(.caption)
                bar("Out",ui.output,ui.overloadUntil)
            }
            HStack {
                Button(store.testingMute ? "Output muted" : "Mute test · 3 s") {
                    store.testMonitoring()
                    ui.prompt = "If you still hear guitar through headphones, check direct monitoring and other tracks."
                }.disabled(store.testingMute || store.session.bypass || ui.start != nil)
                Text("After filter: " + String(Int(ui.filtered)) + " dBFS")
                    .font(.caption.monospacedDigit())
                Spacer()
                Toggle("Gate",isOn:Binding(
                    get:{ current.values[14] != 0 },
                    set:{ enabled in
                        if !enabled { ui.reduction = current.values[14] }
                        store.session.current.values[14] = enabled ? ui.reduction : 0
                    }
                )).disabled(store.comparing || ui.start != nil)
            }
            if let mask = store.session.buzzMask, mask != 0 {
                Toggle("Buzz filter · " + frequencies(mask),isOn:Binding(
                    get:{ store.session.buzzEnabled != false },
                    set:{ store.session.buzzEnabled = $0 }
                )).disabled(current.values[9] != 0)
                if current.values[9] != 0 {
                    Text("Manual Hum overrides the learned filter. Set Hum to Off to use it.").font(.caption)
                }
            }
            Text(ui.prompt.isEmpty ? "Run Check input with strings muted to learn buzz, then follow the prompts." : ui.prompt)
                .font(.caption).foregroundColor(.secondary)
        }
    }

    private func frequencies(_ mask:Int) -> String {
        let hz = (0..<20).filter { (mask & (1 << $0)) != 0 }.map { i in
            (i % 10 + 1) * (i < 10 ? 50 : 60)
        }
        return hz.sorted().map { String($0) }.joined(separator:", ") + " Hz"
    }

    private func bar(_ label:String,_ db:Float,_ until:Date) -> some View {
        HStack {
            Text(label)
            ProgressView(value:min(1,max(0,(db+72)/72)))
            Text(Date() < until ? "CLIP" : "\(Int(db)) dBFS")
                .foregroundColor(Date() < until ? .red : .primary).frame(width:70)
        }.font(.caption.monospacedDigit())
    }

    private func readMeters(_ now:Date) {
        ui.filtered = 20*log10(max(0.000001,detectorPeak(store.processor)))
        ui.input = 20*log10(max(0.000001,meter(store.processor,0)))
        ui.output = 20*log10(max(0.000001,meter(store.processor,1)))
        ui.gate = meter(store.processor,2) > 0.1
        if ui.input >= -0.1 { ui.clipUntil = now.addingTimeInterval(2) }
        if ui.output >= -0.1 { ui.overloadUntil = now.addingTimeInterval(2) }
        guard let start = ui.start else { return }
        let seconds = now.timeIntervalSince(start)
        // Skip the first second so the player can settle the strings.
        if seconds >= 1 && seconds < 1.8 && !ui.requested {
            beginBuzzCapture(store.processor)
            ui.requested = true
        }
        if seconds >= 1 && seconds < 3 { ui.rawIdle = max(ui.rawIdle,ui.input) }
        if ui.input >= -0.1 { ui.check.clipped = true }
        if ui.requested && ui.learned == nil && seconds < 2.8 {
            let mask = readBuzzMask(store.processor)
            if mask >= 0 {
                ui.learned = Int(mask)
                store.previewMask = Int(mask)
            }
        }
        // Let the notch filters settle before measuring the actual gate input.
        if seconds >= 3 && seconds < 4 { ui.measured = true }
        if seconds >= 3 { ui.check.capture(ui.filtered,seconds:seconds-1) }
        if seconds < 4 { ui.prompt = "Mute strings · \(4-Int(seconds)) s" }
        else if seconds < 7 { ui.prompt = "Play a quiet note · \(7-Int(seconds)) s" }
        else if seconds < 10 { ui.prompt = "Strum hard · \(10-Int(seconds)) s" }
        else {
            ui.start = nil
            defer { store.previewMask = nil }
            guard let mask = ui.learned, ui.measured, ui.rawIdle > -120, ui.rawIdle < -20 else {
                ui.prompt = "Check monitoring and mute the strings, then retry. Previous settings kept."
                return
            }
            ui.prompt = ui.check.message
            guard let threshold = ui.check.threshold else {
                ui.prompt += " Previous settings kept."
                return
            }
            var next = store.session
            next.buzzMask = mask
            next.buzzEnabled = mask != 0
            next.idle = ui.check.idle
            next.suggestedGate = threshold
            next.current.automatic = true
            store.session = next
            if current.values[9] != 0 { ui.prompt += " · Manual Hum active." }
            else { ui.prompt += mask == 0 ? " · No mains buzz detected." : " · Buzz filter learned." }
        }
    }

    private func controls(_ range:Range<Int>) -> some View {
        LazyVGrid(columns:[GridItem(.adaptive(minimum:290),spacing:20)],spacing:8) {
            ForEach(range,id:\.self) { i in control(i) }
        }.disabled(store.comparing)
    }

    private func control(_ i:Int) -> some View {
        let c = Control.all[i]
        let binding = Binding<Float>(get:{
            if i == 8 { return store.session.trim }
            if i == 5 && current.automatic { return store.session.suggestedGate ?? c.initial }
            return current.values[i]
        }, set:{ value in
            if i == 8 { store.session.trim = value; return }
            if i == 5 { store.session.current.automatic = false }
            store.session.current.values[i] = value
        })
        return HStack {
            Text(c.name).frame(width:82,alignment:.leading)
            if c.options.isEmpty {
                Slider(value:binding,in:c.range,step:c.unit == "Hz" ? 100 : c.unit == "ms" ? 1 : 0.1)
                    .accessibilityLabel(c.name)
                Text(String(format:"%.1f",binding.wrappedValue)+c.unit)
                    .font(.caption.monospacedDigit()).frame(width:70)
            } else {
                Picker(c.name,selection:binding) {
                    ForEach(c.options.indices,id:\.self) { j in Text(c.options[j]).tag(Float(j)) }
                }.labelsHidden()
            }
            Button { binding.wrappedValue = i == 8 ? 0 : store.session.baseline.values[i] }
                label: { Image(systemName:"arrow.counterclockwise") }
                .buttonStyle(.borderless).help("Reset "+c.name).accessibilityLabel("Reset "+c.name)
        }
    }
}

private final class EditorState: ObservableObject {
    @Published var query = ""
    @Published var name = ""
    @Published var style = "Heavy"
    @Published var part = "Rhythm"
    @Published var library: [Preset] = []
    @Published var input: Float = -120
    @Published var output: Float = -120
    @Published var gate = false
    @Published var check = InputCheck()
    @Published var filtered: Float = -120
    var rawIdle: Float = -120
    var measured = false
    var reduction: Float = 80
    var requested = false
    var learned: Int?
    @Published var start: Date?
    @Published var prompt = ""
    @Published var clipUntil = Date.distantPast
    @Published var overloadUntil = Date.distantPast
}
