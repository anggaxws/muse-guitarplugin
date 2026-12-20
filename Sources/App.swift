import SwiftUI

@main
struct MuseApp: App {
    var body: some Scene {
        WindowGroup("Muse Distortion") {
            VStack(alignment:.leading,spacing:16) {
                Image(systemName:"waveform").font(.largeTitle).foregroundColor(.orange)
                Text("Muse Distortion").font(.largeTitle.bold())
                Text("Open GarageBand and select a clean guitar track. In Smart Controls, add Audio Units → Angw → Muse Distortion.")
                Text("Bypass extra amps and cabinets. If you hear two guitars, check direct and software monitoring. Use wired headphones.")
                Text("Choose Check input, then search for Psycho and select Main riff. The five studio targets are listening prototypes.")
                    .foregroundColor(.secondary)
            }.padding(32).frame(width:480).fixedSize(horizontal:false,vertical:true)
        }
    }
}
