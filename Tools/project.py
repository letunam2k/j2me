"""Regenerate the checked-in Xcode project using only Python's standard library."""
import hashlib, json, os
from pathlib import Path
from xml.etree import ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
os.chdir(ROOT)
objects = {}
def add(label, isa, **fields):
    key = hashlib.sha256(label.encode()).hexdigest()[:24].upper()
    assert key not in objects
    objects[key] = {'isa':isa, **fields}
    return key

def ref(path, kind, tree='SOURCE_ROOT'):
    return add('ref '+path, 'PBXFileReference', lastKnownFileType=kind, path=path, sourceTree=tree)

def phase(kind, refs):
    files = [add('build '+r, 'PBXBuildFile', fileRef=r) for r in refs]
    return add(kind, kind, buildActionMask='2147483647', files=files, runOnlyForDeploymentPostprocessing='0')

def group(name, children):
    return add('group '+name, 'PBXGroup', name=name, children=children, sourceTree='<group>')

def configs(scope, settings):
    ids = []
    for name in ['Debug','Release']:
        ids.append(add(scope+name,'XCBuildConfiguration',name=name,buildSettings=settings(name)))
    return add(scope+' configs','XCConfigurationList',buildConfigurations=ids,defaultConfigurationIsVisible='0',defaultConfigurationName='Release')

types = {'.swift':'sourcecode.swift','.cpp':'sourcecode.cpp.cpp','.m':'sourcecode.c.objc','.mm':'sourcecode.cpp.objcpp'}
def sources(paths):
    return [ref(str(p),types[p.suffix]) for p in sorted(paths)]

app = sources(Path('App').glob('*.swift'))
bridge = sources(Path('Bridge').glob('*.cpp'))
core = sources(Path('Vendor/Core/src').rglob('*.cpp'))
apple = sources(p for p in Path('Vendor/Apple').iterdir() if p.suffix in types)
assets = [ref(str(p),'image.png' if p.suffix=='.png' else 'file') for p in sorted(Path('Art').iterdir()) if '@' not in p.name]
assets.append(ref('Assets.xcassets','folder.assetcatalog'))
bundled_license = ref('Vendor/LICENSE-phoneME','text')
assets.append(bundled_license)
frameworks = [ref('System/Library/Frameworks/'+n+'.framework','wrapper.framework','SDKROOT')
              for n in ['UIKit','Foundation','AVFoundation','AudioToolbox','MediaPlayer','Metal','Security','ImageIO','CoreGraphics','CoreText','CoreFoundation']]
product = add('app','PBXFileReference',explicitFileType='wrapper.application',includeInIndex='0',path='AnPi.app',sourceTree='BUILT_PRODUCTS_DIR')
products = group('Products',[product])
root_group = group('AnPi',[
    group('Application',app+[ref('App/Info.plist','text.plist.xml')]), group('Bridge',bridge+[ref('Bridge/AnPi.h','sourcecode.c.h')]),
    group('Interpreter',core+apple), group('Resources',assets),group('Frameworks',frameworks),products])
def target_settings(config):
    return dict(PRODUCT_NAME='AnPi', PRODUCT_BUNDLE_IDENTIFIER='com.anpi.j2me.dev' if config=='Debug' else 'com.anpi.j2me',
                INFOPLIST_FILE='App/Info.plist',GENERATE_INFOPLIST_FILE='NO',ASSETCATALOG_COMPILER_APPICON_NAME='AppIcon',
                CODE_SIGN_STYLE='Automatic',SWIFT_OBJC_BRIDGING_HEADER='Bridge/AnPi.h', SWIFT_VERSION='5.0',
                HEADER_SEARCH_PATHS=['$(inherited)','$(SRCROOT)/Vendor/Core/include','$(SRCROOT)/Bridge'],OTHER_LDFLAGS=['$(inherited)','-lc++','-lz','-liconv'],
                TARGETED_DEVICE_FAMILY='1',SUPPORTED_PLATFORMS='iphoneos iphonesimulator',SUPPORTS_MACCATALYST='NO',
                LD_RUNPATH_SEARCH_PATHS=['$(inherited)','@executable_path/Frameworks'])
target=add('AnPi target','PBXNativeTarget',name='AnPi',productName='AnPi',productReference=product,productType='com.apple.product-type.application',
           buildConfigurationList=configs('target',target_settings),buildPhases=[phase('PBXSourcesBuildPhase',app+bridge+core+apple),phase('PBXFrameworksBuildPhase',frameworks),phase('PBXResourcesBuildPhase',assets)],buildRules=[],dependencies=[])
def project_settings(config):
    return dict(IPHONEOS_DEPLOYMENT_TARGET='16.0',SDKROOT='iphoneos',CLANG_CXX_LANGUAGE_STANDARD='c++23',CLANG_CXX_LIBRARY='libc++',
                CLANG_ENABLE_MODULES='YES',CLANG_ENABLE_OBJC_ARC='YES',GCC_PREPROCESSOR_DEFINITIONS=['$(inherited)','PHONEME_ENABLE_DECODED_EXECUTION=1','PHONEME_IPHONEOS_ONLY=1'],
                GCC_OPTIMIZATION_LEVEL='0' if config=='Debug' else 's',SWIFT_OPTIMIZATION_LEVEL='-Onone' if config=='Debug' else '-O',
                DEBUG_INFORMATION_FORMAT='dwarf' if config=='Debug' else 'dwarf-with-dsym')
project=add('project','PBXProject',attributes={'LastSwiftUpdateCheck':'1640','LastUpgradeCheck':'1640'},buildConfigurationList=configs('project',project_settings),
            compatibilityVersion='Xcode 14.0',developmentRegion='vi',knownRegions=['vi','Base'],mainGroup=root_group,productRefGroup=products,
            projectDirPath='',projectRoot='',targets=[target])
def encode(value, level=0):
    if isinstance(value, dict):
        pad='\t'*(level+1)
        return '{\n'+''.join(pad+json.dumps(k)+' = '+encode(v,level+1)+';\n' for k,v in value.items())+'\t'*level+'}'
    if isinstance(value,list): return '('+', '.join(encode(v,level+1) for v in value)+')'
    return json.dumps(value)
directory = Path('AnPi.xcodeproj')
directory.mkdir(exist_ok=True)
(directory/'project.pbxproj').write_text('// !$*UTF8*$!\n'+encode(dict(archiveVersion='1',classes={},objectVersion='56',objects=objects,rootObject=project))+'\n')
schemes=directory/'xcshareddata/xcschemes'
schemes.mkdir(parents=True,exist_ok=True)
s=ET.Element('Scheme',LastUpgradeVersion='1640',version='1.7')
build=ET.SubElement(s,'BuildAction',parallelizeBuildables='YES',buildImplicitDependencies='YES')
entry=ET.SubElement(ET.SubElement(build,'BuildActionEntries'),'BuildActionEntry',**{'buildFor'+k:'YES' for k in ['Testing','Running','Profiling','Archiving','Analyzing']})
def reference(parent):
    ET.SubElement(parent,'BuildableReference',BuildableIdentifier='primary',BlueprintIdentifier=target,BuildableName='AnPi.app',BlueprintName='AnPi',ReferencedContainer='container:AnPi.xcodeproj')
reference(entry)
for action,config in [('TestAction','Debug'),('LaunchAction','Debug'),('ProfileAction','Release'),('AnalyzeAction','Debug'),('ArchiveAction','Release')]:
    node=ET.SubElement(s,action,buildConfiguration=config)
    if action in ('LaunchAction','ProfileAction'): reference(ET.SubElement(node,'BuildableProductRunnable',runnableDebuggingMode='0'))
    if action=='LaunchAction': node.attrib.update(selectedDebuggerIdentifier='Xcode.DebuggerFoundation.Debugger.LLDB',selectedLauncherIdentifier='Xcode.DebuggerFoundation.Launcher.LLDB',launchStyle='0',useCustomWorkingDirectory='NO')
ET.indent(s)
ET.ElementTree(s).write(schemes/'AnPi.xcscheme',encoding='UTF-8',xml_declaration=True)
