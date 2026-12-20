import CoreAudioKit
import AppKit
import AVFoundation
let app = NSApplication.shared
let component = AudioComponentDescription(componentType:kAudioUnitType_Effect,
    componentSubType:0x4d734473,componentManufacturer:0x416e6777,componentFlags:0,componentFlagsMask:0)
AUAudioUnit.instantiate(with:component,options:.loadOutOfProcess) { node,error in
    guard let node else { fatalError(String(describing:error)) }
    node.requestViewController { controller in
        DispatchQueue.main.async {
            guard let controller, controller.view.bounds.width > 0 else { exit(1) }
            guard let snapshot = node.fullStateForDocument,
                  snapshot["MuseSession"] is Data else { exit(2) }
            node.fullStateForDocument = snapshot
            do { try checkDistortion(node) } catch { print(error); exit(5) }
            print("Registered AU editor and document snapshot passed",controller.view.bounds)
            exit(0)
        }
    }
}
DispatchQueue.main.asyncAfter(deadline:.now()+20) { exit(3) }
app.run()
