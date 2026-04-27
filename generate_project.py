#!/usr/bin/env python3
"""
Generates AIScreenShot.xcodeproj/project.pbxproj for the AIScreenShot macOS app.
Run from the project root: python3 generate_project.py
"""

import os, uuid

def pbx_uuid(seed: int) -> str:
    """Return a deterministic 24-char uppercase hex UUID."""
    h = format(seed, '024X')
    return h

# --------------------------------------------------------------------------
# All Swift source files in AIScreenShot/
# --------------------------------------------------------------------------
SWIFT_FILES = [
    "AIScreenShotApp.swift",
    "AppDelegate.swift",
    "SettingsStore.swift",
    "StatusBarController.swift",
    "CaptureManager.swift",
    "CaptureHistoryStore.swift",
    "AreaSelectorView.swift",
    "WindowSelectorController.swift",
    "ScrollingCaptureManager.swift",
    "ScreenRecorder.swift",
    "OCRManager.swift",
    "AnnotationWindowController.swift",
    "AnnotationCanvasView.swift",
    "CaptureHistoryView.swift",
    "PreviewWindowController.swift",
    "PinWindowController.swift",
    "SettingsView.swift",
    "DesktopIconsManager.swift",
    "HotKeyManager.swift",
    "Extensions.swift",
]

# Assign stable UUIDs by index
BASE = 0x1000
PROJ_UUID        = pbx_uuid(BASE + 0)
MAIN_GROUP       = pbx_uuid(BASE + 1)
SRC_GROUP        = pbx_uuid(BASE + 2)
PRODUCTS_GROUP   = pbx_uuid(BASE + 3)
FWKS_GROUP       = pbx_uuid(BASE + 4)
TARGET_UUID      = pbx_uuid(BASE + 5)
PRODUCT_UUID     = pbx_uuid(BASE + 6)
PROJ_CFG_LIST    = pbx_uuid(BASE + 7)
PROJ_DEBUG_CFG   = pbx_uuid(BASE + 8)
PROJ_RELEASE_CFG = pbx_uuid(BASE + 9)
TGT_CFG_LIST     = pbx_uuid(BASE + 10)
TGT_DEBUG_CFG    = pbx_uuid(BASE + 11)
TGT_RELEASE_CFG  = pbx_uuid(BASE + 12)
SOURCES_PHASE    = pbx_uuid(BASE + 13)
FWKS_PHASE       = pbx_uuid(BASE + 14)
RESOURCES_PHASE  = pbx_uuid(BASE + 15)
INFO_PLIST_FR    = pbx_uuid(BASE + 16)
ASSETS_FR        = pbx_uuid(BASE + 17)
ASSETS_BF        = pbx_uuid(BASE + 18)
ENTITLEMENTS_FR  = pbx_uuid(BASE + 19)

# File refs and build files for Swift sources
swift_frs = {}   # filename -> file ref UUID
swift_bfs = {}   # filename -> build file UUID
for i, fn in enumerate(SWIFT_FILES):
    swift_frs[fn] = pbx_uuid(BASE + 100 + i * 2)
    swift_bfs[fn] = pbx_uuid(BASE + 101 + i * 2)

def gen():
    lines = []
    def w(s=""): lines.append(s)

    w("// !$*UTF8*$!")
    w("{")
    w("\tarchiveVersion = 1;")
    w("\tclasses = {")
    w("\t};")
    w("\tobjectVersion = 56;")
    w("\tobjects = {")
    w()

    # ---- PBXBuildFile ----
    w("/* Begin PBXBuildFile section */")
    for fn in SWIFT_FILES:
        w(f"\t\t{swift_bfs[fn]} /* {fn} in Sources */ = {{isa = PBXBuildFile; fileRef = {swift_frs[fn]} /* {fn} */; }};")
    w(f"\t\t{ASSETS_BF} /* Assets.xcassets in Resources */ = {{isa = PBXBuildFile; fileRef = {ASSETS_FR} /* Assets.xcassets */; }};")
    w("/* End PBXBuildFile section */")
    w()

    # ---- PBXFileReference ----
    w("/* Begin PBXFileReference section */")
    for fn in SWIFT_FILES:
        w(f"\t\t{swift_frs[fn]} /* {fn} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {fn}; sourceTree = \"<group>\"; }};")
    w(f"\t\t{INFO_PLIST_FR} /* Info.plist */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = Info.plist; sourceTree = \"<group>\"; }};")
    w(f"\t\t{ASSETS_FR} /* Assets.xcassets */ = {{isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; path = Assets.xcassets; sourceTree = \"<group>\"; }};")
    w(f"\t\t{ENTITLEMENTS_FR} /* AIScreenShot.entitlements */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.entitlements; path = AIScreenShot.entitlements; sourceTree = \"<group>\"; }};")
    w(f"\t\t{PRODUCT_UUID} /* AIScreenShot.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = AIScreenShot.app; sourceTree = BUILT_PRODUCTS_DIR; }};")
    w("/* End PBXFileReference section */")
    w()

    # ---- PBXFrameworksBuildPhase ----
    w("/* Begin PBXFrameworksBuildPhase section */")
    w(f"\t\t{FWKS_PHASE} /* Frameworks */ = {{")
    w("\t\t\tisa = PBXFrameworksBuildPhase;")
    w("\t\t\tbuildActionMask = 2147483647;")
    w("\t\t\tfiles = (")
    w("\t\t\t);")
    w("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
    w("\t\t};")
    w("/* End PBXFrameworksBuildPhase section */")
    w()

    # ---- PBXGroup ----
    w("/* Begin PBXGroup section */")
    # Main group
    w(f"\t\t{MAIN_GROUP} /* AIScreenShot */ = {{")
    w("\t\t\tisa = PBXGroup;")
    w("\t\t\tchildren = (")
    w(f"\t\t\t\t{SRC_GROUP} /* AIScreenShot */,")
    w(f"\t\t\t\t{PRODUCTS_GROUP} /* Products */,")
    w("\t\t\t);")
    w("\t\t\tsourceTree = \"<group>\";")
    w("\t\t};")
    # Source group
    w(f"\t\t{SRC_GROUP} /* AIScreenShot */ = {{")
    w("\t\t\tisa = PBXGroup;")
    w("\t\t\tchildren = (")
    for fn in SWIFT_FILES:
        w(f"\t\t\t\t{swift_frs[fn]} /* {fn} */,")
    w(f"\t\t\t\t{ASSETS_FR} /* Assets.xcassets */,")
    w(f"\t\t\t\t{INFO_PLIST_FR} /* Info.plist */,")
    w(f"\t\t\t\t{ENTITLEMENTS_FR} /* AIScreenShot.entitlements */,")
    w("\t\t\t);")
    w("\t\t\tpath = AIScreenShot;")
    w("\t\t\tsourceTree = \"<group>\";")
    w("\t\t};")
    # Products group
    w(f"\t\t{PRODUCTS_GROUP} /* Products */ = {{")
    w("\t\t\tisa = PBXGroup;")
    w("\t\t\tchildren = (")
    w(f"\t\t\t\t{PRODUCT_UUID} /* AIScreenShot.app */,")
    w("\t\t\t);")
    w("\t\t\tname = Products;")
    w("\t\t\tsourceTree = \"<group>\";")
    w("\t\t};")
    w("/* End PBXGroup section */")
    w()

    # ---- PBXNativeTarget ----
    w("/* Begin PBXNativeTarget section */")
    w(f"\t\t{TARGET_UUID} /* AIScreenShot */ = {{")
    w("\t\t\tisa = PBXNativeTarget;")
    w(f"\t\t\tbuildConfigurationList = {TGT_CFG_LIST} /* Build configuration list for PBXNativeTarget \"AIScreenShot\" */;")
    w("\t\t\tbuildPhases = (")
    w(f"\t\t\t\t{SOURCES_PHASE} /* Sources */,")
    w(f"\t\t\t\t{FWKS_PHASE} /* Frameworks */,")
    w(f"\t\t\t\t{RESOURCES_PHASE} /* Resources */,")
    w("\t\t\t);")
    w("\t\t\tbuildRules = (")
    w("\t\t\t);")
    w("\t\t\tdependencies = (")
    w("\t\t\t);")
    w("\t\t\tname = AIScreenShot;")
    w(f"\t\t\tproductName = AIScreenShot;")
    w(f"\t\t\tproductReference = {PRODUCT_UUID} /* AIScreenShot.app */;")
    w("\t\t\tproductType = \"com.apple.product-type.application\";")
    w("\t\t};")
    w("/* End PBXNativeTarget section */")
    w()

    # ---- PBXProject ----
    w("/* Begin PBXProject section */")
    w(f"\t\t{PROJ_UUID} /* Project object */ = {{")
    w("\t\t\tisa = PBXProject;")
    w("\t\t\tattributes = {")
    w("\t\t\t\tBuildIndependentTargetsInParallel = 1;")
    w("\t\t\t\tLastSwiftUpdateCheck = 1540;")
    w("\t\t\t\tLastUpgradeCheck = 1540;")
    w(f"\t\t\t\tTargetAttributes = {{")
    w(f"\t\t\t\t\t{TARGET_UUID} = {{")
    w("\t\t\t\t\t\tCreatedOnToolsVersion = 15.4;")
    w("\t\t\t\t\t};")
    w("\t\t\t\t};")
    w("\t\t\t};")
    w(f"\t\t\tbuildConfigurationList = {PROJ_CFG_LIST} /* Build configuration list for PBXProject \"AIScreenShot\" */;")
    w("\t\t\tcompatibilityVersion = \"Xcode 14.0\";")
    w("\t\t\tdevelopmentRegion = en;")
    w("\t\t\thasScannedForEncodings = 0;")
    w("\t\t\tknownRegions = (")
    w("\t\t\t\ten,")
    w("\t\t\t\tBase,")
    w("\t\t\t);")
    w(f"\t\t\tmainGroup = {MAIN_GROUP};")
    w(f"\t\t\tproductsGroup = {PRODUCTS_GROUP} /* Products */;")
    w("\t\t\tprojectDirPath = \"\";")
    w("\t\t\tprojectRoot = \"\";")
    w("\t\t\ttargets = (")
    w(f"\t\t\t\t{TARGET_UUID} /* AIScreenShot */,")
    w("\t\t\t);")
    w("\t\t};")
    w("/* End PBXProject section */")
    w()

    # ---- PBXResourcesBuildPhase ----
    w("/* Begin PBXResourcesBuildPhase section */")
    w(f"\t\t{RESOURCES_PHASE} /* Resources */ = {{")
    w("\t\t\tisa = PBXResourcesBuildPhase;")
    w("\t\t\tbuildActionMask = 2147483647;")
    w("\t\t\tfiles = (")
    w(f"\t\t\t\t{ASSETS_BF} /* Assets.xcassets in Resources */,")
    w("\t\t\t);")
    w("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
    w("\t\t};")
    w("/* End PBXResourcesBuildPhase section */")
    w()

    # ---- PBXSourcesBuildPhase ----
    w("/* Begin PBXSourcesBuildPhase section */")
    w(f"\t\t{SOURCES_PHASE} /* Sources */ = {{")
    w("\t\t\tisa = PBXSourcesBuildPhase;")
    w("\t\t\tbuildActionMask = 2147483647;")
    w("\t\t\tfiles = (")
    for fn in SWIFT_FILES:
        w(f"\t\t\t\t{swift_bfs[fn]} /* {fn} in Sources */,")
    w("\t\t\t);")
    w("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
    w("\t\t};")
    w("/* End PBXSourcesBuildPhase section */")
    w()

    # ---- XCBuildConfiguration ----
    w("/* Begin XCBuildConfiguration section */")

    # Project Debug
    w(f"\t\t{PROJ_DEBUG_CFG} /* Debug */ = {{")
    w("\t\t\tisa = XCBuildConfiguration;")
    w("\t\t\tbuildSettings = {")
    w("\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;")
    w("\t\t\t\tCLANG_ANALYZER_NONNULL = YES;")
    w("\t\t\t\tCLANG_ANALYZER_NUMBER_OBJECT_CONVERSION = YES_AGGRESSIVE;")
    w("\t\t\t\tCLANG_CXX_LANGUAGE_STANDARD = \"gnu++20\";")
    w("\t\t\t\tCLANG_ENABLE_MODULES = YES;")
    w("\t\t\t\tCLANG_ENABLE_OBJC_ARC = YES;")
    w("\t\t\t\tCLANG_WARN_BLOCK_CAPTURE_AUTORELEASING = YES;")
    w("\t\t\t\tCLANG_WARN_BOOL_CONVERSION = YES;")
    w("\t\t\t\tCLANG_WARN_COMMA = YES;")
    w("\t\t\t\tCLANG_WARN_CONSTANT_CONVERSION = YES;")
    w("\t\t\t\tCLANG_WARN_DEPRECATED_OBJC_IMPLEMENTATIONS = YES;")
    w("\t\t\t\tCLANG_WARN_DIRECT_OBJC_ISA_USAGE = YES_ERROR;")
    w("\t\t\t\tCLANG_WARN_DOCUMENTATION_COMMENTS = YES;")
    w("\t\t\t\tCLANG_WARN_EMPTY_BODY = YES;")
    w("\t\t\t\tCLANG_WARN_ENUM_CONVERSION = YES;")
    w("\t\t\t\tCLANG_WARN_INFINITE_RECURSION = YES;")
    w("\t\t\t\tCLANG_WARN_INT_CONVERSION = YES;")
    w("\t\t\t\tCLANG_WARN_NON_LITERAL_NULL_CONVERSION = YES;")
    w("\t\t\t\tCLANG_WARN_OBJC_IMPLICIT_RETAIN_SELF = YES;")
    w("\t\t\t\tCLANG_WARN_OBJC_LITERAL_CONVERSION = YES;")
    w("\t\t\t\tCLANG_WARN_OBJC_ROOT_CLASS = YES_ERROR;")
    w("\t\t\t\tCLANG_WARN_QUOTED_INCLUDE_IN_FRAMEWORK_HEADER = YES;")
    w("\t\t\t\tCLANG_WARN_RANGE_LOOP_ANALYSIS = YES;")
    w("\t\t\t\tCLANG_WARN_STRICT_PROTOTYPES = YES;")
    w("\t\t\t\tCLANG_WARN_SUSPICIOUS_MOVE = YES;")
    w("\t\t\t\tCLANG_WARN_UNGUARDED_AVAILABILITY = YES_AGGRESSIVE;")
    w("\t\t\t\tCLANG_WARN_UNREACHABLE_CODE = YES;")
    w("\t\t\t\tCLANG_WARN__DUPLICATE_METHOD_MATCH = YES;")
    w("\t\t\t\tCOPY_PHASE_STRIP = NO;")
    w("\t\t\t\tDEBUG_INFORMATION_FORMAT = dwarf;")
    w("\t\t\t\tENABLE_STRICT_OBJC_MSGSEND = YES;")
    w("\t\t\t\tENABLE_TESTABILITY = YES;")
    w("\t\t\t\tENABLE_USER_SCRIPT_SANDBOXING = YES;")
    w("\t\t\t\tGCC_C_LANGUAGE_STANDARD = gnu17;")
    w("\t\t\t\tGCC_DYNAMIC_NO_PIC = NO;")
    w("\t\t\t\tGCC_NO_COMMON_BLOCKS = YES;")
    w("\t\t\t\tGCC_OPTIMIZATION_LEVEL = 0;")
    w("\t\t\t\tGCC_PREPROCESSOR_DEFINITIONS = (")
    w("\t\t\t\t\t\"DEBUG=1\",")
    w("\t\t\t\t\t\"$(inherited)\",")
    w("\t\t\t\t);")
    w("\t\t\t\tGCC_WARN_64_TO_32_BIT_CONVERSION = YES;")
    w("\t\t\t\tGCC_WARN_ABOUT_RETURN_TYPE = YES_ERROR;")
    w("\t\t\t\tGCC_WARN_UNDECLARED_SELECTOR = YES;")
    w("\t\t\t\tGCC_WARN_UNINITIALIZED_AUTOS = YES_AGGRESSIVE;")
    w("\t\t\t\tGCC_WARN_UNUSED_FUNCTION = YES;")
    w("\t\t\t\tGCC_WARN_UNUSED_VARIABLE = YES;")
    w("\t\t\t\tMACOSX_DEPLOYMENT_TARGET = 14.0;")
    w("\t\t\t\tMTL_ENABLE_DEBUG_INFO = INCLUDE_SOURCE;")
    w("\t\t\t\tMTL_FAST_MATH = YES;")
    w("\t\t\t\tONLY_ACTIVE_ARCH = YES;")
    w("\t\t\t\tSDKROOT = macosx;")
    w("\t\t\t\tSWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG;")
    w("\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = \"-Onone\";")
    w("\t\t\t};")
    w("\t\t\tname = Debug;")
    w("\t\t};")

    # Project Release
    w(f"\t\t{PROJ_RELEASE_CFG} /* Release */ = {{")
    w("\t\t\tisa = XCBuildConfiguration;")
    w("\t\t\tbuildSettings = {")
    w("\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;")
    w("\t\t\t\tCLANG_ANALYZER_NONNULL = YES;")
    w("\t\t\t\tCLANG_CXX_LANGUAGE_STANDARD = \"gnu++20\";")
    w("\t\t\t\tCLANG_ENABLE_MODULES = YES;")
    w("\t\t\t\tCLANG_ENABLE_OBJC_ARC = YES;")
    w("\t\t\t\tCOPY_PHASE_STRIP = NO;")
    w("\t\t\t\tDEBUG_INFORMATION_FORMAT = \"dwarf-with-dsym\";")
    w("\t\t\t\tENABLE_NS_ASSERTIONS = NO;")
    w("\t\t\t\tENABLE_STRICT_OBJC_MSGSEND = YES;")
    w("\t\t\t\tENABLE_USER_SCRIPT_SANDBOXING = YES;")
    w("\t\t\t\tGCC_C_LANGUAGE_STANDARD = gnu17;")
    w("\t\t\t\tGCC_NO_COMMON_BLOCKS = YES;")
    w("\t\t\t\tGCC_WARN_64_TO_32_BIT_CONVERSION = YES;")
    w("\t\t\t\tGCC_WARN_ABOUT_RETURN_TYPE = YES_ERROR;")
    w("\t\t\t\tGCC_WARN_UNDECLARED_SELECTOR = YES;")
    w("\t\t\t\tGCC_WARN_UNINITIALIZED_AUTOS = YES_AGGRESSIVE;")
    w("\t\t\t\tGCC_WARN_UNUSED_FUNCTION = YES;")
    w("\t\t\t\tGCC_WARN_UNUSED_VARIABLE = YES;")
    w("\t\t\t\tMACOSX_DEPLOYMENT_TARGET = 14.0;")
    w("\t\t\t\tMTL_FAST_MATH = YES;")
    w("\t\t\t\tSDKROOT = macosx;")
    w("\t\t\t\tSWIFT_COMPILATION_MODE = wholemodule;")
    w("\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = \"-O\";")
    w("\t\t\t};")
    w("\t\t\tname = Release;")
    w("\t\t};")

    # Target Debug
    w(f"\t\t{TGT_DEBUG_CFG} /* Debug */ = {{")
    w("\t\t\tisa = XCBuildConfiguration;")
    w("\t\t\tbuildSettings = {")
    w("\t\t\t\tASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;")
    w("\t\t\t\tASSETPATH = Assets;")
    w("\t\t\t\tASSETSXCCATALOGCOMPILATION_NOTICE = NO;")
    w("\t\t\t\tCODE_SIGN_ENTITLEMENTS = AIScreenShot/AIScreenShot.entitlements;")
    w("\t\t\t\tCODE_SIGN_STYLE = Automatic;")
    w("\t\t\t\tCOMBINE_HIDPI_IMAGES = YES;")
    w("\t\t\t\tCURRENT_PROJECT_VERSION = 1;")
    w("\t\t\t\tDEVELOPMENT_TEAM = \"\";")
    w("\t\t\t\tENABLE_PREVIEWS = YES;")
    w("\t\t\t\tGENERATE_INFOPLIST_FILE = NO;")
    w("\t\t\t\tINFOPLIST_FILE = AIScreenShot/Info.plist;")
    w("\t\t\t\tINFOPLIST_KEY_LSUIElement = YES;")
    w("\t\t\t\tINFOPLIST_KEY_NSHumanReadableCopyright = \"Copyright © 2026 AIScreenShot\";")
    w("\t\t\t\tINFOPLIST_KEY_NSMainStoryboardFile = \"\";")
    w("\t\t\t\tINFOPLIST_KEY_NSPrincipalClass = NSApplication;")
    w("\t\t\t\tLE_TYPE = APPL;")
    w("\t\t\t\tMARKETING_VERSION = 1.0;")
    w("\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.aiscreenshot.app;")
    w("\t\t\t\tPRODUCT_NAME = \"$(TARGET_NAME)\";")
    w("\t\t\t\tSWIFT_EMIT_LOC_STRINGS = YES;")
    w("\t\t\t\tSWIFT_VERSION = 5.0;")
    w("\t\t\t\tWRAPPER_EXTENSION = app;")
    w("\t\t\t};")
    w("\t\t\tname = Debug;")
    w("\t\t};")

    # Target Release
    w(f"\t\t{TGT_RELEASE_CFG} /* Release */ = {{")
    w("\t\t\tisa = XCBuildConfiguration;")
    w("\t\t\tbuildSettings = {")
    w("\t\t\t\tASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;")
    w("\t\t\t\tASSETSXCCATALOGCOMPILATION_NOTICE = NO;")
    w("\t\t\t\tCODE_SIGN_ENTITLEMENTS = AIScreenShot/AIScreenShot.entitlements;")
    w("\t\t\t\tCODE_SIGN_STYLE = Automatic;")
    w("\t\t\t\tCOMBINE_HIDPI_IMAGES = YES;")
    w("\t\t\t\tCURRENT_PROJECT_VERSION = 1;")
    w("\t\t\t\tDEVELOPMENT_TEAM = \"\";")
    w("\t\t\t\tENABLE_PREVIEWS = YES;")
    w("\t\t\t\tGENERATE_INFOPLIST_FILE = NO;")
    w("\t\t\t\tINFOPLIST_FILE = AIScreenShot/Info.plist;")
    w("\t\t\t\tINFOPLIST_KEY_LSUIElement = YES;")
    w("\t\t\t\tINFOPLIST_KEY_NSHumanReadableCopyright = \"Copyright © 2026 AIScreenShot\";")
    w("\t\t\t\tINFOPLIST_KEY_NSMainStoryboardFile = \"\";")
    w("\t\t\t\tINFOPLIST_KEY_NSPrincipalClass = NSApplication;")
    w("\t\t\t\tLE_TYPE = APPL;")
    w("\t\t\t\tMARKETING_VERSION = 1.0;")
    w("\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.aiscreenshot.app;")
    w("\t\t\t\tPRODUCT_NAME = \"$(TARGET_NAME)\";")
    w("\t\t\t\tSWIFT_EMIT_LOC_STRINGS = YES;")
    w("\t\t\t\tSWIFT_VERSION = 5.0;")
    w("\t\t\t\tWRAPPER_EXTENSION = app;")
    w("\t\t\t};")
    w("\t\t\tname = Release;")
    w("\t\t};")

    w("/* End XCBuildConfiguration section */")
    w()

    # ---- XCConfigurationList ----
    w("/* Begin XCConfigurationList section */")
    w(f"\t\t{PROJ_CFG_LIST} /* Build configuration list for PBXProject \"AIScreenShot\" */ = {{")
    w("\t\t\tisa = XCConfigurationList;")
    w("\t\t\tbuildConfigurations = (")
    w(f"\t\t\t\t{PROJ_DEBUG_CFG} /* Debug */,")
    w(f"\t\t\t\t{PROJ_RELEASE_CFG} /* Release */,")
    w("\t\t\t);")
    w("\t\t\tdefaultConfigurationIsVisible = 0;")
    w("\t\t\tdefaultConfigurationName = Release;")
    w("\t\t};")
    w(f"\t\t{TGT_CFG_LIST} /* Build configuration list for PBXNativeTarget \"AIScreenShot\" */ = {{")
    w("\t\t\tisa = XCConfigurationList;")
    w("\t\t\tbuildConfigurations = (")
    w(f"\t\t\t\t{TGT_DEBUG_CFG} /* Debug */,")
    w(f"\t\t\t\t{TGT_RELEASE_CFG} /* Release */,")
    w("\t\t\t);")
    w("\t\t\tdefaultConfigurationIsVisible = 0;")
    w("\t\t\tdefaultConfigurationName = Release;")
    w("\t\t};")
    w("/* End XCConfigurationList section */")
    w()

    # Close objects + root
    w("\t};")
    w(f"\trootObject = {PROJ_UUID} /* Project object */;")
    w("}")

    return "\n".join(lines)


if __name__ == "__main__":
    os.makedirs("AIScreenShot.xcodeproj", exist_ok=True)
    content = gen()
    with open("AIScreenShot.xcodeproj/project.pbxproj", "w") as f:
        f.write(content)
    print("✅ Generated AIScreenShot.xcodeproj/project.pbxproj")
    print("   Open AIScreenShot.xcodeproj in Xcode to build.")
