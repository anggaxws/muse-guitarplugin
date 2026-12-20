import CoreAudioKit
import SwiftUI

@objc(MuseFactory)
final class MuseFactory: AUViewController, AUAudioUnitFactory {
    private var model: Store?
    nonisolated func createAudioUnit(with description: AudioComponentDescription) throws -> AUAudioUnit {
        let effect = try MuseUnit(componentDescription: description)
        performSelector(onMainThread:#selector(attach(_:)),with:effect,waitUntilDone:false)
        return effect
    }
    @objc private func attach(_ effect:MuseUnit) {
        model = effect.store
        if isViewLoaded { install() }
    }
    override func loadView() {
        preferredContentSize = NSSize(width:780,height:600)
        view = NSView(frame:NSRect(origin:.zero,size:preferredContentSize))
        install()
    }
    private func install() {
        guard let model else { return }
        let host = NSHostingController(rootView:Editor(store:model))
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.width,.height]
        view.addSubview(host.view)
    }
}
