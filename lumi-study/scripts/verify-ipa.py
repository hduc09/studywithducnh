from pathlib import Path
from zipfile import ZipFile
import plistlib
import struct
import sys


def verify(path):
    with ZipFile(path) as archive:
        assert archive.testzip() is None
        for bundle, bundle_id in [('Payload/LUMIStudy.app', 'com.hduc09.lumistudy'), ('Payload/LUMIStudy.app/PlugIns/LUMIWidgets.appex', 'com.hduc09.lumistudy.widgets')]:
            info = plistlib.loads(archive.read(bundle + '/Info.plist'))
            assert info['CFBundleIdentifier'] == bundle_id
            assert info['MinimumOSVersion'] == '15.5'
            assert info['CFBundleSupportedPlatforms'] == ['iPhoneOS']
            binary = archive.read(bundle + '/' + info['CFBundleExecutable'])
            magic, cpu = struct.unpack_from('<II', binary)
            assert magic == 0xFEEDFACF and cpu == 0x0100000C
            ncmds = struct.unpack_from('<I', binary, 16)[0]
            offset = 32; found_version = False
            for _ in range(ncmds):
                cmd, size = struct.unpack_from('<II', binary, offset)
                if cmd == 0x32:  # LC_BUILD_VERSION
                    platform, minos = struct.unpack_from('<II', binary, offset + 8)
                    assert platform == 2 and minos <= ((15 << 16) | (5 << 8))
                    found_version = True
                offset += size
            assert found_version
            print('PASS device arm64, MinimumOSVersion and Mach-O min iOS 15.5:', bundle_id)
        widget = plistlib.loads(archive.read('Payload/LUMIStudy.app/PlugIns/LUMIWidgets.appex/Info.plist'))
        assert widget['NSExtension']['NSExtensionPointIdentifier'] == 'com.apple.widgetkit-extension'
        privacy = plistlib.loads(archive.read('Payload/LUMIStudy.app/PrivacyInfo.xcprivacy'))
        assert privacy['NSPrivacyTracking'] is False
        assert {item['NSPrivacyAccessedAPIType'] for item in privacy['NSPrivacyAccessedAPITypes']} == {'NSPrivacyAccessedAPICategorySystemBootTime', 'NSPrivacyAccessedAPICategoryUserDefaults'}
        for name in ['soft', 'piano', 'knock', 'clear']:
            import io, wave
            with wave.open(io.BytesIO(archive.read('Payload/LUMIStudy.app/' + name + '.wav'))) as sound:
                assert sound.getnframes() / sound.getframerate() < 30
        print('PASS widget embedded and four original notification sounds shorter than 30 seconds')
    root = Path(__file__).resolve().parents[1]
    for filename in ['app-entitlements.plist', 'widget-entitlements.plist']:
        file = root / '.build' / filename
        if file.exists():
            ent = plistlib.loads(file.read_bytes())
            assert ent['com.apple.security.application-groups'] == ['group.com.hduc09.lumistudy']
            assert not any(key in ent for key in ['platform-application', 'com.apple.private.security.no-sandbox', 'dynamic-codesigning'])
            print('PASS minimal entitlements:', filename)


if __name__ == '__main__':
    verify(sys.argv[1])
