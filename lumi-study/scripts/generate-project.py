"""Deterministic Xcode project generator; standard library only, no external dependency."""
from pathlib import Path
import hashlib
import json
import math
import plistlib
import struct
import wave
import zlib
from xml.etree import ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]


def resources():
    assets = ROOT / 'App/Assets.xcassets'
    icon = assets / 'AppIcon.appiconset'
    icon.mkdir(parents=True, exist_ok=True)
    (assets / 'Contents.json').write_text(json.dumps({'info': {'version': 1, 'author': 'xcode'}}))
    images = []
    sizes = [('20x20', '2x', 40), ('20x20', '3x', 60), ('29x29', '2x', 58), ('29x29', '3x', 87), ('40x40', '2x', 80), ('40x40', '3x', 120), ('60x60', '2x', 120), ('60x60', '3x', 180), ('1024x1024', '1x', 1024)]
    def png(size):
        rows = bytearray()
        for y in range(size):
            rows.append(0)
            for x in range(size):
                px, py = (x + .5) * 1024 / size, (y + .5) * 1024 / size
                color = (11, 16, 32)
                # Original vector-style L mark and rising star, rasterized at each icon size.
                if (300 <= px <= 390 and 330 <= py <= 700) or (300 <= px <= 700 and 610 <= py <= 700): color = (119, 226, 195)
                if 450 <= px <= 530 and 410 <= py <= 570: color = (124, 156, 255)
                if abs(px - 655) / 80 + abs(py - 335) / 80 < 1: color = (119, 226, 195)
                if 270 <= px <= 730 and 750 <= py <= 758: color = (47, 63, 79)
                rows.extend(color)
        def chunk(kind, data): return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data) & 0xffffffff)
        return b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', size, size, 8, 2, 0, 0, 0)) + chunk(b'IDAT', zlib.compress(rows, 9)) + chunk(b'IEND', b'')
    for points, scale, pixels in sizes:
        name = f'Icon-{pixels}.png'
        (icon / name).write_bytes(png(pixels))
        images.append({'idiom': 'ios-marketing' if pixels == 1024 else 'iphone', 'size': points, 'scale': scale, 'filename': name})
    (icon / 'Contents.json').write_text(json.dumps({'images': images, 'info': {'version': 1, 'author': 'xcode'}}, indent=2))
    sounds = ROOT / 'App/Resources'
    sounds.mkdir(parents=True, exist_ok=True)
    for name, frequencies, seconds in [('soft', [660, 880], 2.0), ('piano', [523.25, 659.25, 783.99], 2.5), ('knock', [220], .7), ('clear', [988, 1318.5], 2.0)]:
        rate, values = 22050, bytearray()
        for i in range(int(rate * seconds)):
            t = i / rate
            signal = sum(math.sin(2 * math.pi * f * t) * math.exp(-t * (4 if name == 'knock' else 2.2)) for f in frequencies) / len(frequencies)
            attack = min(1, t / .015)
            values += struct.pack('<h', int(max(-1, min(1, signal * attack * .55)) * 32767))
        with wave.open(str(sounds / (name + '.wav')), 'wb') as out:
            out.setparams((1, 2, rate, 0, 'NONE', 'not compressed')); out.writeframes(values)


def write_plists():
    app = {'CFBundleDevelopmentRegion': 'vi', 'CFBundleDisplayName': 'LUMI Study', 'CFBundleExecutable': '$(EXECUTABLE_NAME)', 'CFBundleIdentifier': '$(PRODUCT_BUNDLE_IDENTIFIER)', 'CFBundleInfoDictionaryVersion': '6.0', 'CFBundleName': '$(PRODUCT_NAME)', 'CFBundlePackageType': 'APPL', 'CFBundleShortVersionString': '1.0', 'CFBundleVersion': '1', 'LSRequiresIPhoneOS': True, 'UILaunchScreen': {}, 'UIApplicationSceneManifest': {'UIApplicationSupportsMultipleScenes': False}, 'UISupportedInterfaceOrientations': ['UIInterfaceOrientationPortrait', 'UIInterfaceOrientationLandscapeLeft', 'UIInterfaceOrientationLandscapeRight'], 'CFBundleURLTypes': [{'CFBundleURLName': 'com.hduc09.lumistudy', 'CFBundleURLSchemes': ['lumi']}], 'LSSupportsOpeningDocumentsInPlace': True, 'UIFileSharingEnabled': True}
    widget = {'CFBundleDevelopmentRegion': 'vi', 'CFBundleDisplayName': 'LUMI Study', 'CFBundleExecutable': '$(EXECUTABLE_NAME)', 'CFBundleIdentifier': '$(PRODUCT_BUNDLE_IDENTIFIER)', 'CFBundleInfoDictionaryVersion': '6.0', 'CFBundleName': '$(PRODUCT_NAME)', 'CFBundlePackageType': 'XPC!', 'CFBundleShortVersionString': '1.0', 'CFBundleVersion': '1', 'NSExtension': {'NSExtensionPointIdentifier': 'com.apple.widgetkit-extension'}}
    for path, obj in [('App/Info.plist', app), ('Widgets/Info.plist', widget)]:
        (ROOT / path).write_bytes(plistlib.dumps(obj))
    configs = ROOT / 'Configuration'; configs.mkdir(exist_ok=True)
    for target, bundle in [('App', 'com.hduc09.lumistudy'), ('Widget', 'com.hduc09.lumistudy.widgets')]:
        entitlements = {'application-identifier': bundle, 'com.apple.security.application-groups': ['group.com.hduc09.lumistudy']}
        if target == 'App': entitlements['keychain-access-groups'] = [bundle]
        (configs / (target + '.entitlements')).write_bytes(plistlib.dumps(entitlements))


def ident(value): return hashlib.sha1(value.encode()).hexdigest()[:24].upper()
def scalar(value): return json.dumps(str(value), ensure_ascii=False)
def op(value, level=0):
    if isinstance(value, dict): return '{\n' + '\n'.join('    ' * (level + 1) + scalar(k) + ' = ' + op(v, level + 1) + ';' for k, v in value.items()) + '\n' + '    ' * level + '}'
    if isinstance(value, list): return '(' + ', '.join(op(v, level) for v in value) + ')'
    return scalar(value)


def project():
    objects = {}
    def add(key, isa, **fields):
        token = ident(key); objects[token] = dict(isa=isa, **fields); return token
    files = {}
    swift_files = sorted([*ROOT.glob('App/**/*.swift'), *ROOT.glob('Core/Sources/LumiCore/*.swift'), *ROOT.glob('Shared/*.swift'), *ROOT.glob('Widgets/*.swift'), *ROOT.glob('UITests/*.swift')])
    resource_files = [ROOT / 'App/Assets.xcassets', ROOT / 'App/PrivacyInfo.xcprivacy', *sorted(ROOT.glob('App/Resources/*.wav'))]
    for path in swift_files + resource_files + [ROOT / 'App/Info.plist', ROOT / 'Widgets/Info.plist']:
        rel = path.relative_to(ROOT).as_posix()
        kind = 'sourcecode.swift' if path.suffix == '.swift' else 'folder.assetcatalog' if path.suffix == '.xcassets' else 'audio.wav' if path.suffix == '.wav' else 'text.plist.xml'
        files[rel] = add('file:' + rel, 'PBXFileReference', lastKnownFileType=kind, path=rel, sourceTree='<group>')
    products = {}
    for name, ext, filetype in [('LUMIStudy', 'app', 'wrapper.application'), ('LUMIWidgets', 'appex', 'wrapper.app-extension'), ('LUMIStudyUITests', 'xctest', 'wrapper.cfbundle')]:
        products[name] = add('product:' + name, 'PBXFileReference', explicitFileType=filetype, includeInIndex='0', path=f'{name}.{ext}', sourceTree='BUILT_PRODUCTS_DIR')
    product_group = add('products', 'PBXGroup', children=list(products.values()), name='Products', sourceTree='<group>')
    root_group = add('rootgroup', 'PBXGroup', children=list(files.values()) + [product_group], sourceTree='<group>')
    configurations = {}
    for name in ['LUMIStudy', 'LUMIWidgets', 'LUMIStudyUITests']:
        configs = []
        for mode in ['Debug', 'Release']:
            settings = {'PRODUCT_NAME': '$(TARGET_NAME)', 'PRODUCT_BUNDLE_IDENTIFIER': {'LUMIStudy': 'com.hduc09.lumistudy', 'LUMIWidgets': 'com.hduc09.lumistudy.widgets', 'LUMIStudyUITests': 'com.hduc09.lumistudy.uitests'}[name], 'TARGETED_DEVICE_FAMILY': '1', 'SUPPORTED_PLATFORMS': 'iphoneos iphonesimulator', 'SUPPORTS_MACCATALYST': 'NO', 'LD_RUNPATH_SEARCH_PATHS': ['$(inherited)', '@executable_path/Frameworks'], 'CODE_SIGN_STYLE': 'Automatic', 'CURRENT_PROJECT_VERSION': '1', 'MARKETING_VERSION': '1.0', 'SWIFT_OPTIMIZATION_LEVEL': '-Onone' if mode == 'Debug' else '-O'}
            if name == 'LUMIStudyUITests': settings.update(GENERATE_INFOPLIST_FILE='YES', TEST_TARGET_NAME='LUMIStudy', CODE_SIGNING_ALLOWED='NO')
            else:
                settings.update(GENERATE_INFOPLIST_FILE='NO', INFOPLIST_FILE='App/Info.plist' if name == 'LUMIStudy' else 'Widgets/Info.plist', CODE_SIGN_ENTITLEMENTS='Configuration/App.entitlements' if name == 'LUMIStudy' else 'Configuration/Widget.entitlements')
            if name == 'LUMIWidgets': settings.update(APPLICATION_EXTENSION_API_ONLY='YES', SKIP_INSTALL='YES', LD_RUNPATH_SEARCH_PATHS=['$(inherited)', '@executable_path/Frameworks', '@executable_path/../../Frameworks'])
            if name == 'LUMIStudy': settings.update(ASSETCATALOG_COMPILER_APPICON_NAME='AppIcon', OTHER_LDFLAGS=['$(inherited)', '-lsqlite3'])
            configs.append(add(f'config:{name}:{mode}', 'XCBuildConfiguration', buildSettings=settings, name=mode))
        configurations[name] = add('configlist:' + name, 'XCConfigurationList', buildConfigurations=configs, defaultConfigurationIsVisible='0', defaultConfigurationName='Release')
    project_configs = []
    for mode in ['Debug', 'Release']:
        settings = {'CLANG_ENABLE_MODULES': 'YES', 'CLANG_ENABLE_OBJC_ARC': 'YES', 'IPHONEOS_DEPLOYMENT_TARGET': '15.5', 'SDKROOT': 'iphoneos', 'SWIFT_VERSION': '5.0', 'SWIFT_STRICT_CONCURRENCY': 'minimal', 'DEBUG_INFORMATION_FORMAT': 'dwarf' if mode == 'Debug' else 'dwarf-with-dsym', 'ENABLE_TESTABILITY': 'YES' if mode == 'Debug' else 'NO'}
        if mode == 'Debug': settings['SWIFT_ACTIVE_COMPILATION_CONDITIONS'] = ['DEBUG', '$(inherited)']
        project_configs.append(add('projectconfig:' + mode, 'XCBuildConfiguration', name=mode, buildSettings=settings))
    project_config = add('projectconfiglist', 'XCConfigurationList', buildConfigurations=project_configs, defaultConfigurationIsVisible='0', defaultConfigurationName='Release')
    for name in ['LUMIWidgets', 'LUMIStudy', 'LUMIStudyUITests']:
        paths = [path for path in files if path.endswith('.swift') and ((name == 'LUMIStudy' and path.startswith(('App/', 'Core/', 'Shared/'))) or (name == 'LUMIWidgets' and path.startswith(('Widgets/', 'Shared/'))) or (name == 'LUMIStudyUITests' and path.startswith('UITests/')))]
        builds = [add('build:' + name + ':' + path, 'PBXBuildFile', fileRef=files[path]) for path in paths]
        phases = [add('sources:' + name, 'PBXSourcesBuildPhase', buildActionMask='2147483647', files=builds, runOnlyForDeploymentPostprocessing='0'), add('frameworks:' + name, 'PBXFrameworksBuildPhase', buildActionMask='2147483647', files=[], runOnlyForDeploymentPostprocessing='0')]
        resource_builds = [add('resource:' + path.relative_to(ROOT).as_posix(), 'PBXBuildFile', fileRef=files[path.relative_to(ROOT).as_posix()]) for path in resource_files] if name == 'LUMIStudy' else []
        phases.append(add('resources:' + name, 'PBXResourcesBuildPhase', buildActionMask='2147483647', files=resource_builds, runOnlyForDeploymentPostprocessing='0'))
        dependencies = []
        if name == 'LUMIStudy':
            embed = add('embedwidget', 'PBXBuildFile', fileRef=products['LUMIWidgets'], settings={'ATTRIBUTES': ['RemoveHeadersOnCopy']})
            phases.append(add('embedphase', 'PBXCopyFilesBuildPhase', buildActionMask='2147483647', dstPath='', dstSubfolderSpec='13', files=[embed], name='Embed App Extensions', runOnlyForDeploymentPostprocessing='0'))
        depends_on = 'LUMIWidgets' if name == 'LUMIStudy' else 'LUMIStudy' if name == 'LUMIStudyUITests' else None
        if depends_on:
            proxy = add('proxy:' + name, 'PBXContainerItemProxy', containerPortal=ident('project'), proxyType='1', remoteGlobalIDString=ident('target:' + depends_on), remoteInfo=depends_on)
            dependencies.append(add('dependency:' + name, 'PBXTargetDependency', target=ident('target:' + depends_on), targetProxy=proxy))
        add('target:' + name, 'PBXNativeTarget', buildConfigurationList=configurations[name], buildPhases=phases, buildRules=[], dependencies=dependencies, name=name, productName=name, productReference=products[name], productType='com.apple.product-type.application' if name == 'LUMIStudy' else 'com.apple.product-type.app-extension' if name == 'LUMIWidgets' else 'com.apple.product-type.bundle.ui-testing')
    add('project', 'PBXProject', attributes={'BuildIndependentTargetsInParallel': 'YES', 'LastUpgradeCheck': '1640', 'TargetAttributes': {ident('target:LUMIStudyUITests'): {'CreatedOnToolsVersion': '16.4', 'TestTargetID': ident('target:LUMIStudy')}}}, buildConfigurationList=project_config, compatibilityVersion='Xcode 14.0', developmentRegion='vi', hasScannedForEncodings='0', knownRegions=['vi', 'en', 'Base'], mainGroup=root_group, productRefGroup=product_group, projectDirPath='', projectRoot='', targets=[ident('target:' + n) for n in ['LUMIStudy', 'LUMIWidgets', 'LUMIStudyUITests']])
    project_dir = ROOT / 'LUMIStudy.xcodeproj'; project_dir.mkdir(exist_ok=True)
    (project_dir / 'project.pbxproj').write_text('// !$*UTF8*$!\n' + op({'archiveVersion': '1', 'classes': {}, 'objectVersion': '56', 'objects': objects, 'rootObject': ident('project')}) + '\n', encoding='utf-8')
    scheme = ET.Element('Scheme', LastUpgradeVersion='1640', version='1.3')
    def ref(parent, name): return ET.SubElement(parent, 'BuildableReference', BuildableIdentifier='primary', BlueprintIdentifier=ident('target:' + name), BuildableName=name + ('.app' if name == 'LUMIStudy' else '.xctest'), BlueprintName=name, ReferencedContainer='container:LUMIStudy.xcodeproj')
    action = ET.SubElement(scheme, 'BuildAction', parallelizeBuildables='YES', buildImplicitDependencies='YES'); entries = ET.SubElement(action, 'BuildActionEntries')
    ref(ET.SubElement(entries, 'BuildActionEntry', buildForTesting='YES', buildForRunning='YES', buildForProfiling='YES', buildForArchiving='YES', buildForAnalyzing='YES'), 'LUMIStudy')
    test = ET.SubElement(scheme, 'TestAction', buildConfiguration='Debug', selectedDebuggerIdentifier='Xcode.DebuggerFoundation.Debugger.LLDB', selectedLauncherIdentifier='Xcode.IDEFoundation.Launcher.LLDB', shouldUseLaunchSchemeArgsEnv='YES')
    ref(ET.SubElement(ET.SubElement(test, 'Testables'), 'TestableReference', skipped='NO'), 'LUMIStudyUITests')
    launch = ET.SubElement(scheme, 'LaunchAction', buildConfiguration='Debug', selectedDebuggerIdentifier='Xcode.DebuggerFoundation.Debugger.LLDB', selectedLauncherIdentifier='Xcode.IDEFoundation.Launcher.LLDB', launchStyle='0', useCustomWorkingDirectory='NO', ignoresPersistentStateOnLaunch='NO', debugDocumentVersioning='YES', debugServiceExtension='internal', allowLocationSimulation='YES')
    ref(ET.SubElement(launch, 'BuildableProductRunnable', runnableDebuggingMode='0'), 'LUMIStudy')
    ET.SubElement(scheme, 'AnalyzeAction', buildConfiguration='Debug'); ET.SubElement(scheme, 'ArchiveAction', buildConfiguration='Release', revealArchiveInOrganizer='YES')
    target = project_dir / 'xcshareddata/xcschemes'; target.mkdir(parents=True, exist_ok=True)
    ET.indent(scheme); ET.ElementTree(scheme).write(target / 'LUMIStudy.xcscheme', encoding='UTF-8', xml_declaration=True)
    print(f'Generated {len(objects)} Xcode objects, app + widget + UI test targets; deployment iOS 15.5')


if __name__ == '__main__':
    resources(); write_plists(); project()
