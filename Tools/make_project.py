"""Génère ATMOS.xcodeproj. Les dossiers sont synchronisés : tout fichier ajouté est pris en compte (Xcode 16+)."""
import hashlib, pathlib
root = pathlib.Path(__file__).resolve().parent.parent
def uid(name): return hashlib.md5(name.encode()).hexdigest()[:24].upper()
objects = {}
def add(section, name, body): objects.setdefault(section, []).append((uid(name), name, body)); return uid(name)
def ids(names): return "(\n" + "".join(f"\t\t\t\t{uid(n)} /* {n} */,\n" for n in names) + "\t\t\t)"
FOLDERS = ["App", "Core", "Models", "Services", "Features", "Widgets/Views", "Widgets/Extension", "Shared", "Tests/Unit", "Tests/Snapshots"]
for f in FOLDERS:
    add("PBXFileSystemSynchronizedRootGroup", f, f'isa = PBXFileSystemSynchronizedRootGroup; path = "{f}"; sourceTree = "<group>";')
add("PBXFileReference", "Config/App-Info.plist", 'isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = "Config/App-Info.plist"; sourceTree = "<group>";')
add("PBXFileReference", "Config/Widget-Info.plist", 'isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = "Config/Widget-Info.plist"; sourceTree = "<group>";')
add("PBXFileReference", "Config/ATMOS.entitlements", 'isa = PBXFileReference; lastKnownFileType = text.plist.entitlements; path = "Config/ATMOS.entitlements"; sourceTree = "<group>";')
add("PBXFileReference", "README.md", 'isa = PBXFileReference; lastKnownFileType = net.daringfireball.markdown; path = README.md; sourceTree = "<group>";')
PRODUCTS = {"ATMOS.app": "wrapper.application", "ATMOSWidgets.appex": '"wrapper.app-extension"', "ATMOSTests.xctest": "wrapper.cfbundle"}
for p, t in PRODUCTS.items():
    add("PBXFileReference", p, f"isa = PBXFileReference; explicitFileType = {t}; includeInIndex = 0; path = {p}; sourceTree = BUILT_PRODUCTS_DIR;")
add("PBXGroup", "Products", f"isa = PBXGroup; children = {ids(PRODUCTS)}; name = Products; sourceTree = \"<group>\";")
add("PBXGroup", "Root", f"isa = PBXGroup; children = {ids(FOLDERS + ['Config/App-Info.plist', 'Config/Widget-Info.plist', 'Config/ATMOS.entitlements', 'README.md', 'Products'])}; sourceTree = \"<group>\";")
add("PBXBuildFile", "Embed ATMOSWidgets.appex", f"isa = PBXBuildFile; fileRef = {uid('ATMOSWidgets.appex')}; settings = {{ATTRIBUTES = (RemoveHeadersOnCopy, ); }};")
add("PBXCopyFilesBuildPhase", "Embed Foundation Extensions", f'isa = PBXCopyFilesBuildPhase; buildActionMask = 2147483647; dstPath = ""; dstSubfolderSpec = 13; files = {ids(["Embed ATMOSWidgets.appex"])}; name = "Embed Foundation Extensions"; runOnlyForDeploymentPostprocessing = 0;')
def dependency(name, target):
    add("PBXContainerItemProxy", f"proxy {name}", f"isa = PBXContainerItemProxy; containerPortal = {uid('Project')}; proxyType = 1; remoteGlobalIDString = {uid('target ' + target)}; remoteInfo = {target};")
    add("PBXTargetDependency", f"dependency {name}", f"isa = PBXTargetDependency; target = {uid('target ' + target)}; targetProxy = {uid('proxy ' + name)};")
dependency("app-widget", "ATMOSWidgets"); dependency("tests-app", "ATMOS")
def configs(owner, common, debug=None, release=None):
    for c, extra in (("Debug", debug or {}), ("Release", release or {})):
        rows = "".join(f'\t\t\t\t{k} = "{v}";\n' for k, v in sorted({**common, **extra}.items()))
        add("XCBuildConfiguration", f"{owner} {c}", f"isa = XCBuildConfiguration; buildSettings = {{\n{rows}\t\t\t}}; name = {c};")
    add("XCConfigurationList", f"configs {owner}", f"isa = XCConfigurationList; buildConfigurations = {ids([f'{owner} Debug', f'{owner} Release'])}; defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;")
configs("Project", {
    "ALWAYS_SEARCH_USER_PATHS": "NO", "CLANG_ENABLE_MODULES": "YES", "ENABLE_USER_SCRIPT_SANDBOXING": "YES",
    "IPHONEOS_DEPLOYMENT_TARGET": "17.0", "SDKROOT": "iphoneos", "TARGETED_DEVICE_FAMILY": "1",
    "SWIFT_VERSION": "5.0", "MARKETING_VERSION": "1.0", "CURRENT_PROJECT_VERSION": "1", "CODE_SIGN_STYLE": "Automatic",
    "GENERATE_INFOPLIST_FILE": "NO", "ENABLE_PREVIEWS": "YES", "COPY_PHASE_STRIP": "NO", "SWIFT_EMIT_LOC_STRINGS": "NO",
}, {"ONLY_ACTIVE_ARCH": "YES", "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "DEBUG", "SWIFT_OPTIMIZATION_LEVEL": "-Onone", "ENABLE_TESTABILITY": "YES", "DEBUG_INFORMATION_FORMAT": "dwarf"},
   {"SWIFT_COMPILATION_MODE": "wholemodule", "DEBUG_INFORMATION_FORMAT": "dwarf-with-dsym", "VALIDATE_PRODUCT": "YES"})
configs("ATMOS", {
    "PRODUCT_BUNDLE_IDENTIFIER": "app.atmos.weather", "PRODUCT_NAME": "$(TARGET_NAME)", "INFOPLIST_FILE": "Config/App-Info.plist",
    "CODE_SIGN_ENTITLEMENTS": "Config/ATMOS.entitlements", "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
    "LD_RUNPATH_SEARCH_PATHS": "$(inherited) @executable_path/Frameworks"})
configs("ATMOSWidgets", {
    "PRODUCT_BUNDLE_IDENTIFIER": "app.atmos.weather.widgets", "PRODUCT_NAME": "$(TARGET_NAME)", "INFOPLIST_FILE": "Config/Widget-Info.plist",
    "CODE_SIGN_ENTITLEMENTS": "Config/ATMOS.entitlements", "SKIP_INSTALL": "YES", "APPLICATION_EXTENSION_API_ONLY": "YES",
    "LD_RUNPATH_SEARCH_PATHS": "$(inherited) @executable_path/Frameworks @executable_path/../../Frameworks"})
configs("ATMOSTests", {
    "PRODUCT_BUNDLE_IDENTIFIER": "app.atmos.weather.tests", "PRODUCT_NAME": "$(TARGET_NAME)", "GENERATE_INFOPLIST_FILE": "YES",
    "TEST_HOST": "$(BUILT_PRODUCTS_DIR)/ATMOS.app/ATMOS", "BUNDLE_LOADER": "$(TEST_HOST)"})
def target(name, product, kind, folders, extra=(), deps=()):
    phases = []
    for phase in ("Sources", "Frameworks", "Resources"):
        add(f"PBX{phase}BuildPhase", f"{phase} {name}", f"isa = PBX{phase}BuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0;")
        phases.append(f"{phase} {name}")
    add("PBXNativeTarget", f"target {name}", f"isa = PBXNativeTarget; buildConfigurationList = {uid('configs ' + name)}; buildPhases = {ids(phases + list(extra))}; buildRules = (); dependencies = {ids([f'dependency {d}' for d in deps])}; fileSystemSynchronizedGroups = {ids(folders)}; name = {name}; productName = {name}; productReference = {uid(product)}; productType = \"{kind}\";")
COMMON = ["Core", "Models", "Services", "Widgets/Views", "Shared"]
target("ATMOS", "ATMOS.app", "com.apple.product-type.application", ["App", "Features"] + COMMON, ["Embed Foundation Extensions"], ["app-widget"])
target("ATMOSWidgets", "ATMOSWidgets.appex", "com.apple.product-type.app-extension", ["Widgets/Extension"] + COMMON)
target("ATMOSTests", "ATMOSTests.xctest", "com.apple.product-type.bundle.unit-test", ["Tests/Unit", "Tests/Snapshots"], deps=["tests-app"])
TARGETS = ["target ATMOS", "target ATMOSWidgets", "target ATMOSTests"]
add("PBXProject", "Project", f"isa = PBXProject; attributes = {{BuildIndependentTargetsInParallel = 1; LastSwiftUpdateCheck = 2600; LastUpgradeCheck = 2600; }}; buildConfigurationList = {uid('configs Project')}; developmentRegion = fr; hasScannedForEncodings = 0; knownRegions = (fr, Base, ); mainGroup = {uid('Root')}; preferredProjectObjectVersion = 77; productRefGroup = {uid('Products')}; projectDirPath = \"\"; projectRoot = \"\"; targets = {ids(TARGETS)};")
out = "// !$*UTF8*$!\n{\n\tarchiveVersion = 1;\n\tclasses = {\n\t};\n\tobjectVersion = 77;\n\tobjects = {\n"
for section in sorted(objects):
    out += f"\n/* Begin {section} section */\n" + "".join(f"\t\t{i} /* {n} */ = {{{b}}};\n" for i, n, b in objects[section]) + f"/* End {section} section */\n"
out += f"\t}};\n\trootObject = {uid('Project')} /* Project object */;\n}}\n"
project = root / "ATMOS.xcodeproj"; (project / "xcshareddata/xcschemes").mkdir(parents=True, exist_ok=True)
(project / "project.pbxproj").write_text(out)
def ref(name, product): return f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{uid("target " + name)}" BuildableName="{product}" BlueprintName="{name}" ReferencedContainer="container:ATMOS.xcodeproj"/>'
app = ref("ATMOS", "ATMOS.app")
(project / "xcshareddata/xcschemes/ATMOS.xcscheme").write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2600" version="1.7">
  <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries>
    <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{app}</BuildActionEntry>
  </BuildActionEntries></BuildAction>
  <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables>
    <TestableReference skipped="NO">{ref("ATMOSTests", "ATMOSTests.xctest")}</TestableReference>
  </Testables></TestAction>
  <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">{app}</BuildableProductRunnable></LaunchAction>
  <ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES"><BuildableProductRunnable runnableDebuggingMode="0">{app}</BuildableProductRunnable></ProfileAction>
  <AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
''')
