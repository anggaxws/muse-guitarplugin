import Foundation

struct Control {
    let name: String
    let initial: Float
    let range: ClosedRange<Float>
    let unit: String
    let options: [String]
    init(_ name: String, _ initial: Float, _ range: ClosedRange<Float> = 0...10, _ unit: String = "") {
        self.name = name
        self.initial = initial
        self.range = range
        self.unit = unit
        options = []
    }
    init(_ name: String, _ initial: Float, _ options: [String]) {
        self.name = name
        self.initial = initial
        self.options = options
        range = 0...Float(options.count - 1)
        unit = ""
    }
    static let all: [Control] = [
        .init("Tight",7), .init("Gain",5), .init("Bass",5), .init("Mids",7), .init("Treble",5),
        .init("Noise Gate",-55,-90 ... -10,"dB"), .init("Echo",0), .init("Reverb",0),
        .init("Trim",0,-24...24,"dB"), .init("Hum",0,["Off","50 Hz","60 Hz"]),
        .init("Harmonics",0,["Off","On"]), .init("Attack",1,1...30,"ms"),
        .init("Hold",40,0...500,"ms"), .init("Release",120,20...1500,"ms"),
        .init("Reduction",80,0...90,"dB"), .init("Drive",1,["Off","Modern","Fuzz"]),
        .init("Tone",5), .init("Level",0,-24...12,"dB"),
        .init("Amp",3,["Off","Clean","Crunch","High gain"]), .init("Amp gain",5),
        .init("Cabinet",1,["Off","Closed","Open"]), .init("Presence",5), .init("Edge",5),
        .init("Fizz Cut",8000,4000...12000,"Hz"), .init("Oversample",0,["2×","4×"]),
        .init("Delay",250,10...1500,"ms"), .init("Feedback",30,0...90,"%"),
        .init("Space",0,["Room","Plate"]), .init("Decay",1,0.2...8,"s"),
        .init("Output",0,-24...12,"dB"), .init("Bypass",0,["Off","On"]),
        .init("Pitch",0,-12...12,"st"), .init("Oscillation",0)
    ]
}

struct Preset: Codable, Identifiable {
    var id: String
    var artist = "Muse"
    var title: String
    var version = "Studio target"
    var part: String
    var provenance = "Prototype"
    var notes: String
    var values = Control.all.map(\.initial)
    var automatic = true
    var name = ""
    var label: String { [artist,title,version].filter { !$0.isEmpty }.joined(separator:" · ") }
    var valid: Bool {
        !id.isEmpty && !title.isEmpty && !part.isEmpty && values.count == Control.all.count &&
        zip(values,Control.all).allSatisfy { value, control in
            control.range.contains(value) && (control.options.isEmpty || value.rounded() == value)
        }
    }

    static func prototype(_ id:String,_ title:String,_ part:String,_ knobs:[Float],_ notes:String) -> Self {
        var p = Self(id:id,title:title,part:part,notes:notes)
        p.values.replaceSubrange(0..<5,with:knobs)
        if id == "baby" || id == "intro" {
            p.values[15] = 2
            p.values[18] = 1
        }
        return p
    }
    static let catalog = [
        prototype("psycho","Psycho","Main riff",[7,5,5,7,5],"Check muted stops and pick attack."),
        prototype("chorus","Psycho","Chorus",[5,6,6,6,5],"Check chord width and level."),
        prototype("kill","Kill or Be Killed","Rhythm",[8,7,5,6,6],"Check low note separation."),
        prototype("reapers","Reapers","Rhythm",[7,6,4,7,6],"Check rapid attacks."),
        prototype("baby","Plug In Baby","Main riff",[3,5,4,7,6],"Check fuzz sustain and separation."),
        prototype("solo","Reapers","Solo",[6,6,4,7,6],"Experiment · open Performance for pitch sweep."),
        prototype("intro","Plug In Baby","Intro",[3,5,4,7,6],"Experiment · open Performance for fuzz oscillation.")
    ]
    static func suggestion(_ title:String,_ style:String,_ part:String) -> Self {
        var p = Self(id:UUID().uuidString,artist:"",title:title.isEmpty ? "Untitled" : title,
                     version:"Starting sound",part:part,provenance:"Suggested",notes:"Based on \(style) · \(part)")
        p.values[15] = style == "Clean" ? 0 : style == "Fuzz" ? 2 : 1
        p.values[18] = style == "Heavy" ? 3 : style == "Crunch" ? 2 : 1
        if part == "Lead" { p.values[13] = 450; p.values[6] = 2; p.values[7] = 2 }
        return p
    }
}

struct Session: Codable {
    var schema = 1
    var current = Preset.catalog[0]
    var baseline = Preset.catalog[0]
    var edits = [String:Preset]()
    var trim: Float = 0
    var suggestedGate: Float?
    var idle: Float?
    var buzzMask: Int?
    var buzzEnabled: Bool?
    var bypass = false
    var original: Preset?

    func search(_ query:String, in catalog:[Preset] = Preset.catalog) -> [Preset] {
        func key(_ s:String) -> String { s.lowercased().filter { $0.isLetter || $0.isNumber } }
        let q = key(query)
        return catalog.filter { q.isEmpty || key($0.label).contains(q) }
            .sorted { key($0.title) == q && key($1.title) != q }
    }
    mutating func select(_ p:Preset) {
        guard p.valid else { return }
        edits[current.id] = current
        baseline = p
        current = edits[p.id] ?? p
        original = nil
    }
    static func decode(_ data:Data) throws -> Self {
        let s = try JSONDecoder().decode(Self.self,from:data)
        guard (0..<1048576).contains(s.buzzMask ?? 0), s.schema == 1, s.current.valid, s.baseline.valid,
              s.original?.valid != false, s.edits.allSatisfy({ $0.key == $0.value.id && $0.value.valid }),
              Control.all[8].range.contains(s.trim),
              s.suggestedGate.map({ Control.all[5].range.contains($0) }) != false
        else { throw CocoaError(.coderReadCorrupt) }
        return s
    }
}

struct InputCheck {
    var clipped = false
    var idle: Float = -120
    var quiet: Float = -120
    var hard: Float = -120
    mutating func capture(_ db:Float, seconds:Double) {
        if seconds < 3 { idle = max(idle,db) }
        else if seconds < 6 { quiet = max(quiet,db) }
        else { hard = max(hard,db) }
    }
    var threshold: Float? {
        let candidate = max(-90,min(-10,idle+6))
        guard !clipped, max(idle,quiet,hard) < -0.1, hard > -90,
              candidate > idle, candidate < quiet-2 else { return nil }
        return candidate
    }
    var message: String {
        if clipped || max(idle,quiet,hard) >= -0.1 { return "Clipping risk. Lower interface gain and retry." }
        if hard <= -90 { return "No strum detected. Check monitoring and retry." }
        guard let level = threshold else {
            return "Noise overlaps soft notes. Reduce attenuation or set Reduction to 0 to bypass."
        }
        return "Idle \(Int(idle)) dBFS · Auto gate \(Int(level)) dB"
    }
}

extension Session {
    mutating func restoreOriginal() {
        guard let original else { return }
        select(original)
    }

    mutating func modernize() {
        let source = current
        var p = source
        p.id = UUID().uuidString
        p.name = "Modern · " + source.part
        p.provenance = "Personal variation"
        p.values[15] = 1
        p.values[18] = 3
        select(p)
        original = source
    }
}
