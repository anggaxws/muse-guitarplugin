import pathlib
import plistlib
import sys

app = pathlib.Path(sys.argv[1])
effect = app / "PlugIns/MuseEffect.appex/Contents"
for path, name, suffix in [(app,"Muse",""),(effect,"MuseEffect",".effect")]:
    info = dict(CFBundleExecutable=name, CFBundleName=name, CFBundleDisplayName="Muse Distortion",
                CFBundleIdentifier="local.angw.muse"+suffix, CFBundleVersion="4",
                CFBundleShortVersionString="0.4", CFBundleInfoDictionaryVersion="6.0",
                LSMinimumSystemVersion="13.0", CFBundlePackageType="APPL" if not suffix else "XPC!")
    if suffix:
        component = dict(name="Angw: Muse Distortion", description="Guitar distortion",
                         manufacturer="Angw", type="aufx", subtype="MsDs", version=65539,
                         tags=["Effects","Distortion"], sandboxSafe=True)
        info["NSExtension"] = dict(NSExtensionPointIdentifier="com.apple.AudioUnit-UI",
                                   NSExtensionPrincipalClass="MuseFactory",
                                   NSExtensionAttributes=dict(AudioComponents=[component]))
    (path/"Info.plist").write_bytes(plistlib.dumps(info))
pathlib.Path("build/sandbox.plist").write_bytes(plistlib.dumps({"com.apple.security.app-sandbox":True}))
