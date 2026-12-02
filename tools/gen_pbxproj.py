#!/usr/bin/env python3
"""Generate Toolbox.xcodeproj/project.pbxproj (hand-written, no Xcode on this machine).

Deterministic UUIDs: md5 of a stable name, first 24 hex chars, upper-case.
Run: python3 tools/gen_pbxproj.py  (writes Toolbox.xcodeproj/project.pbxproj)
Verify: plutil -lint Toolbox.xcodeproj/project.pbxproj
"""
import hashlib
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "Toolbox.xcodeproj", "project.pbxproj")


def uid(name: str) -> str:
    return hashlib.md5(name.encode()).hexdigest()[:24].upper()


# ---------------------------------------------------------------- files
# (group, filename, lastKnownFileType)
APP_FILES = [
    ("Toolbox", "ToolboxApp.swift", "sourcecode.swift"),
    ("Toolbox", "Theme.swift", "sourcecode.swift"),
    ("Toolbox", "ToolRegistry.swift", "sourcecode.swift"),
    ("Toolbox", "RootView.swift", "sourcecode.swift"),
    ("Toolbox", "HomeView.swift", "sourcecode.swift"),
    ("Toolbox", "Workshop.swift", "sourcecode.swift"),
    ("Toolbox", "TextWorkshop.swift", "sourcecode.swift"),
    ("Toolbox", "FilesWorkshop.swift", "sourcecode.swift"),
    ("Toolbox", "MediaWorkshop.swift", "sourcecode.swift"),
    ("Toolbox", "SettingsView.swift", "sourcecode.swift"),
    ("Toolbox", "TimerStore.swift", "sourcecode.swift"),
    ("Toolbox", "ToolDetailView.swift", "sourcecode.swift"),
    ("Toolbox", "ToolsCore.swift", "sourcecode.swift"),
    ("Toolbox", "ToolsMedia.swift", "sourcecode.swift"),
    ("Toolbox", "VideoFlow.swift", "sourcecode.swift"),
    ("Toolbox", "ConversionStore.swift", "sourcecode.swift"),
    ("Toolbox", "Assets.xcassets", "folder.assetcatalog"),
    ("Toolbox", "Info.plist", "text.plist.xml"),
    ("Toolbox", "PrivacyInfo.xcprivacy", "text.plist.xml"),
]
SHARED_FILES = [
    ("Shared", "Models.swift", "sourcecode.swift"),
    ("Shared", "MediaProbe.swift", "sourcecode.swift"),
    ("Shared", "ConversionEngine.swift", "sourcecode.swift"),
    ("Shared", "FeatureEngine.swift", "sourcecode.swift"),
    ("Shared", "ArchiveEngine.swift", "sourcecode.swift"),
    ("Shared", "LivePhotoEngine.swift", "sourcecode.swift"),
    ("Shared", "LinkDownloader.swift", "sourcecode.swift"),
]
EXT_FILES = [
    ("ToolboxShareExtension", "ShareViewController.swift", "sourcecode.swift"),
    ("ToolboxShareExtension", "Info.plist", "text.plist.xml"),
    ("ToolboxShareExtension", "PrivacyInfo.xcprivacy", "text.plist.xml"),
]

APP_SOURCES = ["ToolboxApp.swift", "Theme.swift", "ToolRegistry.swift", "RootView.swift",
               "HomeView.swift", "Workshop.swift", "TextWorkshop.swift", "FilesWorkshop.swift", "MediaWorkshop.swift", "SettingsView.swift", "TimerStore.swift", "ToolDetailView.swift", "ToolsCore.swift", "ToolsMedia.swift",
               "VideoFlow.swift", "ConversionStore.swift",
               "Models.swift", "MediaProbe.swift", "ConversionEngine.swift", "FeatureEngine.swift",
               "ArchiveEngine.swift", "LivePhotoEngine.swift", "LinkDownloader.swift"]
EXT_SOURCES = ["ShareViewController.swift",
               "Models.swift", "MediaProbe.swift", "ConversionEngine.swift",
               "FeatureEngine.swift", "ArchiveEngine.swift", "LivePhotoEngine.swift",
               "LinkDownloader.swift"]
APP_RESOURCES = ["Assets.xcassets", "PrivacyInfo.xcprivacy"]
EXT_RESOURCES = ["PrivacyInfo.xcprivacy"]

# ---------------------------------------------------------------- ids
P = {
    "project": uid("PBXProject:Toolbox"),
    "mainGroup": uid("PBXGroup:main"),
    "appGroup": uid("PBXGroup:Toolbox"),
    "sharedGroup": uid("PBXGroup:Shared"),
    "extGroup": uid("PBXGroup:ToolboxShareExtension"),
    "productsGroup": uid("PBXGroup:Products"),
    "appTarget": uid("PBXNativeTarget:Toolbox"),
    "extTarget": uid("PBXNativeTarget:ToolboxShareExtension"),
    "appProduct": uid("PBXFileReference:Toolbox.app"),
    "extProduct": uid("PBXFileReference:ToolboxShareExtension.appex"),
    "appSources": uid("PBXSourcesBuildPhase:Toolbox"),
    "extSources": uid("PBXSourcesBuildPhase:ToolboxShareExtension"),
    "appFrameworks": uid("PBXFrameworksBuildPhase:Toolbox"),
    "extFrameworks": uid("PBXFrameworksBuildPhase:ToolboxShareExtension"),
    "appResources": uid("PBXResourcesBuildPhase:Toolbox"),
    "extResources": uid("PBXResourcesBuildPhase:ToolboxShareExtension"),
    "embedExt": uid("PBXCopyFilesBuildPhase:EmbedAppExtensions"),
    "targetDep": uid("PBXTargetDependency:Toolbox->ToolboxShareExtension"),
    "containerProxy": uid("PBXContainerItemProxy:ToolboxShareExtension"),
    "remotePkg": uid("XCRemoteSwiftPackageReference:ffmpeg-kit"),
    "pkgProductApp": uid("XCSwiftPackageProductDependency:ffmpegkit:Toolbox"),
    "pkgProductExt": uid("XCSwiftPackageProductDependency:ffmpegkit:ToolboxShareExtension"),
    "projDebug": uid("XCBuildConfiguration:Project:Debug"),
    "projRelease": uid("XCBuildConfiguration:Project:Release"),
    "appDebug": uid("XCBuildConfiguration:Toolbox:Debug"),
    "appRelease": uid("XCBuildConfiguration:Toolbox:Release"),
    "extDebug": uid("XCBuildConfiguration:ToolboxShareExtension:Debug"),
    "extRelease": uid("XCBuildConfiguration:ToolboxShareExtension:Release"),
    "projList": uid("XCConfigurationList:Project"),
    "appList": uid("XCConfigurationList:Toolbox"),
    "extList": uid("XCConfigurationList:ToolboxShareExtension"),
}

FILE_REFS = {}   # filename -> uuid
BUILD_FILES = {}  # (target, filename) -> uuid


SHARED_NAMES = {name for _, name, _ in SHARED_FILES}


def fileref(group, name):
    return uid("PBXFileReference:" + group + "/" + name)


def fref_for(target, name):
    # shared sources live in the Shared group; everything else in the target's own group
    if name in SHARED_NAMES:
        return fileref("Shared", name)
    return fileref("Toolbox" if target == "Toolbox" else "ToolboxShareExtension", name)


def buildfile(target, name):
    return uid("PBXBuildFile:%s:%s" % (target, name))


lines = []
add = lines.append


def section(name):
    add("/* Begin %s section */" % name)


def end_section(name):
    add("/* End %s section */" % name)


# ================================================================ header
add("// !$*UTF8*$!")
add("{")
add("\tarchiveVersion = 1;")
add("\tclasses = {")
add("\t};")
add("\tobjectVersion = 56;")
add("\tobjects = {")

# ================================================================ PBXBuildFile
section("PBXBuildFile")
# app sources
for f in APP_SOURCES:
    bf = buildfile("Toolbox", f)
    BUILD_FILES[("Toolbox", f)] = bf
    add("\t\t%s /* %s in Sources */ = {isa = PBXBuildFile; fileRef = %s /* %s */; };"
        % (bf, f, fref_for("Toolbox", f), f))
# ext sources
for f in EXT_SOURCES:
    bf = buildfile("ToolboxShareExtension", f)
    BUILD_FILES[("ToolboxShareExtension", f)] = bf
    add("\t\t%s /* %s in Sources */ = {isa = PBXBuildFile; fileRef = %s /* %s */; };"
        % (bf, f, fref_for("ToolboxShareExtension", f), f))
# frameworks (ffmpegkit product, both targets; real Xcode uses productRef, not fileRef, and one product dep per target)
for t, key in (("Toolbox", "pkgProductApp"), ("ToolboxShareExtension", "pkgProductExt")):
    bf = buildfile(t, "ffmpegkit")
    BUILD_FILES[(t, "ffmpegkit")] = bf
    add("\t\t%s /* ffmpegkit in Frameworks */ = {isa = PBXBuildFile; productRef = %s /* ffmpegkit */; };"
        % (bf, P[key]))
# resources
for f in APP_RESOURCES:
    bf = buildfile("Toolbox", f)
    BUILD_FILES[("Toolbox", f)] = bf
    add("\t\t%s /* %s in Resources */ = {isa = PBXBuildFile; fileRef = %s /* %s */; };"
        % (bf, f, fref_for("Toolbox", f), f))
for f in EXT_RESOURCES:
    bf = buildfile("ToolboxShareExtension", f)
    BUILD_FILES[("ToolboxShareExtension", f)] = bf
    add("\t\t%s /* %s in Resources */ = {isa = PBXBuildFile; fileRef = %s /* %s */; };"
        % (bf, f, fref_for("ToolboxShareExtension", f), f))
# embed app extension
bf = buildfile("Toolbox", "ToolboxShareExtension.appex")
BUILD_FILES[("Toolbox", "ToolboxShareExtension.appex")] = bf
add("\t\t%s /* ToolboxShareExtension.appex in Embed App Extensions */ = {isa = PBXBuildFile; fileRef = %s /* ToolboxShareExtension.appex */; settings = {ATTRIBUTES = (RemoveHeadersOnCopy, ); }; };"
    % (bf, P["extProduct"]))
end_section("PBXBuildFile")
add("")

# ================================================================ PBXContainerItemProxy
section("PBXContainerItemProxy")
add("\t\t%s = {isa = PBXContainerItemProxy; containerPortal = %s /* Toolbox.xcodeproj */; proxyType = 1; remoteGlobalIDString = %s; remoteInfo = ToolboxShareExtension; };"
    % (P["containerProxy"], P["project"], P["extTarget"]))
end_section("PBXContainerItemProxy")
add("")

# ================================================================ PBXCopyFilesBuildPhase
section("PBXCopyFilesBuildPhase")
add("\t\t%s /* Embed App Extensions */ = {isa = PBXCopyFilesBuildPhase; buildActionMask = 2147483647; dstPath = \"\"; dstSubfolderSpec = 13; files = ("
    % P["embedExt"])
add("\t\t\t%s /* ToolboxShareExtension.appex in Embed App Extensions */," % BUILD_FILES[("Toolbox", "ToolboxShareExtension.appex")])
add("\t\t); name = \"Embed App Extensions\"; runOnlyForDeploymentPostprocessing = 0; };")
end_section("PBXCopyFilesBuildPhase")
add("")

# ================================================================ PBXFileReference
section("PBXFileReference")
for group, name, ftype in APP_FILES + SHARED_FILES + EXT_FILES:
    FILE_REFS[(group, name)] = fileref(group, name)
    add("\t\t%s /* %s */ = {isa = PBXFileReference; lastKnownFileType = %s; path = %s; sourceTree = \"<group>\"; };"
        % (fileref(group, name), name, ftype, name))
add("\t\t%s /* Toolbox.app */ = {isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = Toolbox.app; sourceTree = BUILT_PRODUCTS_DIR; };"
    % P["appProduct"])
add("\t\t%s /* ToolboxShareExtension.appex */ = {isa = PBXFileReference; explicitFileType = wrapper.app-extension; includeInIndex = 0; path = ToolboxShareExtension.appex; sourceTree = BUILT_PRODUCTS_DIR; };"
    % P["extProduct"])
end_section("PBXFileReference")
add("")

# ================================================================ PBXFrameworksBuildPhase
section("PBXFrameworksBuildPhase")
for t, phase in (("Toolbox", P["appFrameworks"]), ("ToolboxShareExtension", P["extFrameworks"])):
    add("\t\t%s /* Frameworks */ = {isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = ("
        % phase)
    add("\t\t\t%s /* ffmpegkit in Frameworks */," % BUILD_FILES[(t, "ffmpegkit")])
    add("\t\t); runOnlyForDeploymentPostprocessing = 0; };")
end_section("PBXFrameworksBuildPhase")
add("")

# ================================================================ PBXGroup
section("PBXGroup")
add("\t\t%s = {isa = PBXGroup; children = ("
    % P["mainGroup"])
for g in (P["appGroup"], P["sharedGroup"], P["extGroup"], P["productsGroup"]):
    add("\t\t\t%s," % g)
add("\t\t); sourceTree = \"<group>\"; };")
add("\t\t%s /* Toolbox */ = {isa = PBXGroup; children = (" % P["appGroup"])
for group, name, _ in APP_FILES:
    add("\t\t\t%s /* %s */," % (fileref(group, name), name))
add("\t\t); path = Toolbox; sourceTree = \"<group>\"; };")
add("\t\t%s /* Shared */ = {isa = PBXGroup; children = (" % P["sharedGroup"])
for group, name, _ in SHARED_FILES:
    add("\t\t\t%s /* %s */," % (fileref(group, name), name))
add("\t\t); path = Shared; sourceTree = \"<group>\"; };")
add("\t\t%s /* ToolboxShareExtension */ = {isa = PBXGroup; children = (" % P["extGroup"])
for group, name, _ in EXT_FILES:
    add("\t\t\t%s /* %s */," % (fileref(group, name), name))
add("\t\t); path = ToolboxShareExtension; sourceTree = \"<group>\"; };")
add("\t\t%s /* Products */ = {isa = PBXGroup; children = (" % P["productsGroup"])
add("\t\t\t%s /* Toolbox.app */," % P["appProduct"])
add("\t\t\t%s /* ToolboxShareExtension.appex */," % P["extProduct"])
add("\t\t); name = Products; sourceTree = \"<group>\"; };")
end_section("PBXGroup")
add("")

# ================================================================ PBXNativeTarget
section("PBXNativeTarget")
add("\t\t%s /* Toolbox */ = {isa = PBXNativeTarget; buildConfigurationList = %s /* Build configuration list for PBXNativeTarget \"Toolbox\" */; buildPhases = ("
    % (P["appTarget"], P["appList"]))
for ph in (P["appSources"], P["appFrameworks"], P["appResources"], P["embedExt"]):
    add("\t\t\t%s," % ph)
add("\t\t); buildRules = (")
add("\t\t); dependencies = (")
add("\t\t\t%s /* PBXTargetDependency */," % P["targetDep"])
add("\t\t); name = Toolbox; packageProductDependencies = (")
add("\t\t\t%s /* ffmpegkit */," % P["pkgProductApp"])
add("\t\t); productName = Toolbox; productReference = %s /* Toolbox.app */; productType = \"com.apple.product-type.application\"; };"
    % P["appProduct"])
add("\t\t%s /* ToolboxShareExtension */ = {isa = PBXNativeTarget; buildConfigurationList = %s /* Build configuration list for PBXNativeTarget \"ToolboxShareExtension\" */; buildPhases = ("
    % (P["extTarget"], P["extList"]))
for ph in (P["extSources"], P["extFrameworks"], P["extResources"]):
    add("\t\t\t%s," % ph)
add("\t\t); buildRules = (")
add("\t\t); dependencies = (")
add("\t\t); name = ToolboxShareExtension; packageProductDependencies = (")
add("\t\t\t%s /* ffmpegkit */," % P["pkgProductExt"])
add("\t\t); productName = ToolboxShareExtension; productReference = %s /* ToolboxShareExtension.appex */; productType = \"com.apple.product-type.app-extension\"; };"
    % P["extProduct"])
end_section("PBXNativeTarget")
add("")

# ================================================================ PBXProject
section("PBXProject")
add("\t\t%s /* Project object */ = {isa = PBXProject; attributes = {BuildIndependentTargetsInParallel = 1; LastUpgradeCheck = 1600; TargetAttributes = {"
    % P["project"])
add("\t\t\t%s = {CreatedOnToolsVersion = 16.0; };"
    % P["appTarget"])
add("\t\t\t%s = {CreatedOnToolsVersion = 16.0; };"
    % P["extTarget"])
add("\t\t}; }; buildConfigurationList = %s /* Build configuration list for PBXProject \"Toolbox\" */; compatibilityVersion = \"Xcode 14.0\"; developmentRegion = en; hasScannedForEncodings = 0; knownRegions = ("
    % P["projList"])
add("\t\t\ten,")
add("\t\t\tBase,")
add("\t\t); mainGroup = %s; packageReferences = (" % P["mainGroup"])
add("\t\t\t%s /* XCRemoteSwiftPackageReference \"ffmpeg-kit\" */," % P["remotePkg"])
add("\t\t); productRefGroup = %s /* Products */; projectDirPath = \"\"; projectRoot = \"\"; targets = ("
    % P["productsGroup"])
add("\t\t\t%s /* Toolbox */," % P["appTarget"])
add("\t\t\t%s /* ToolboxShareExtension */," % P["extTarget"])
add("\t\t); };")
end_section("PBXProject")
add("")

# ================================================================ PBXResourcesBuildPhase
section("PBXResourcesBuildPhase")
for t, phase, files in (("Toolbox", P["appResources"], APP_RESOURCES),
                        ("ToolboxShareExtension", P["extResources"], EXT_RESOURCES)):
    add("\t\t%s /* Resources */ = {isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = (" % phase)
    for f in files:
        add("\t\t\t%s /* %s in Resources */," % (BUILD_FILES[(t, f)], f))
    add("\t\t); runOnlyForDeploymentPostprocessing = 0; };")
end_section("PBXResourcesBuildPhase")
add("")

# ================================================================ PBXSourcesBuildPhase
section("PBXSourcesBuildPhase")
for t, phase, files in (("Toolbox", P["appSources"], APP_SOURCES),
                        ("ToolboxShareExtension", P["extSources"], EXT_SOURCES)):
    add("\t\t%s /* Sources */ = {isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = (" % phase)
    for f in files:
        add("\t\t\t%s /* %s in Sources */," % (BUILD_FILES[(t, f)], f))
    add("\t\t); runOnlyForDeploymentPostprocessing = 0; };")
end_section("PBXSourcesBuildPhase")
add("")

# ================================================================ PBXTargetDependency
section("PBXTargetDependency")
add("\t\t%s /* PBXTargetDependency */ = {isa = PBXTargetDependency; target = %s /* ToolboxShareExtension */; targetProxy = %s /* PBXContainerItemProxy */; };"
    % (P["targetDep"], P["extTarget"], P["containerProxy"]))
end_section("PBXTargetDependency")
add("")

# ================================================================ XCBuildConfiguration
section("XCBuildConfiguration")


def config(uuid, name, settings):
    add("\t\t%s /* %s */ = {isa = XCBuildConfiguration; buildSettings = {" % (uuid, name))
    for k, v in settings.items():
        add("\t\t\t%s = %s;" % (k, v))
    add("\t\t}; name = %s; };" % name)


proj_common = {
    "ALWAYS_SEARCH_USER_PATHS": "NO",
    "ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS": "YES",
    "CLANG_ANALYZER_NONNULL": "YES",
    "CLANG_ANALYZER_NUMBER_OBJECT_CONVERSION": "YES_AGGRESSIVE",
    "CLANG_CXX_LANGUAGE_STANDARD": '"gnu++20"',
    "CLANG_ENABLE_MODULES": "YES",
    "CLANG_ENABLE_OBJC_ARC": "YES",
    "CLANG_ENABLE_OBJC_WEAK": "YES",
    "CLANG_WARN_BLOCK_CAPTURE_AUTORELEASING": "YES",
    "CLANG_WARN_BOOL_CONVERSION": "YES",
    "CLANG_WARN_COMMA": "YES",
    "CLANG_WARN_CONSTANT_CONVERSION": "YES",
    "CLANG_WARN_DEPRECATED_OBJC_IMPLEMENTATIONS": "YES",
    "CLANG_WARN_DIRECT_OBJC_ISA_USAGE": "YES_ERROR",
    "CLANG_WARN_DOCUMENTATION_COMMENTS": "YES",
    "CLANG_WARN_EMPTY_BODY": "YES",
    "CLANG_WARN_ENUM_CONVERSION": "YES",
    "CLANG_WARN_INFINITE_RECURSION": "YES",
    "CLANG_WARN_INT_CONVERSION": "YES",
    "CLANG_WARN_NON_LITERAL_NULL_CONVERSION": "YES",
    "CLANG_WARN_OBJC_IMPLICIT_RETAIN_SELF": "YES",
    "CLANG_WARN_OBJC_LITERAL_CONVERSION": "YES",
    "CLANG_WARN_OBJC_ROOT_CLASS": "YES_ERROR",
    "CLANG_WARN_QUOTED_INCLUDE_IN_FRAMEWORK_HEADER": "YES",
    "CLANG_WARN_RANGE_LOOP_ANALYSIS": "YES",
    "CLANG_WARN_STRICT_PROTOTYPES": "YES",
    "CLANG_WARN_SUSPICIOUS_MOVE": "YES",
    "CLANG_WARN_UNGUARDED_AVAILABILITY": "YES_AGGRESSIVE",
    "CLANG_WARN_UNREACHABLE_CODE": "YES",
    "CLANG_WARN__DUPLICATE_METHOD_MATCH": "YES",
    "COPY_PHASE_STRIP": "NO",
    "CURRENT_PROJECT_VERSION": "1",
    "DEBUG_INFORMATION_FORMAT": '"dwarf-with-dsym"',
    "ENABLE_STRICT_OBJC_MSGSEND": "YES",
    "ENABLE_TESTABILITY": "YES",
    "GCC_C_LANGUAGE_STANDARD": "gnu17",
    "GCC_DYNAMIC_NO_PIC": "NO",
    "GCC_NO_COMMON_BLOCKS": "YES",
    "GCC_OPTIMIZATION_LEVEL": "0",
    "GCC_PREPROCESSOR_DEFINITIONS": '("DEBUG=1", "$(inherited)",)',
    "GCC_WARN_64_TO_32_BIT_CONVERSION": "YES",
    "GCC_WARN_ABOUT_RETURN_TYPE": "YES_ERROR",
    "GCC_WARN_UNDECLARED_SELECTOR": "YES",
    "GCC_WARN_UNINITIALIZED_AUTOS": "YES_AGGRESSIVE",
    "GCC_WARN_UNUSED_FUNCTION": "YES",
    "GCC_WARN_UNUSED_VARIABLE": "YES",
    "IPHONEOS_DEPLOYMENT_TARGET": "17.0",
    "LOCALIZATION_PREFS": '""',
    "MARKETING_VERSION": "1.0.0",
    "MTL_ENABLE_DEBUG_INFO": "INCLUDE_SOURCE",
    "MTL_FAST_MATH": "YES",
    "ONLY_ACTIVE_ARCH": "YES",
    "SDKROOT": "iphoneos",
    "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "DEBUG",
    "SWIFT_OPTIMIZATION_LEVEL": '"-Onone"',
    "SWIFT_VERSION": "5.0",
}
proj_release = dict(proj_common)
proj_release.update({
    "COPY_PHASE_STRIP": "YES",
    "DEBUG_INFORMATION_FORMAT": '"dwarf-with-dsym"',
    "ENABLE_NS_ASSERTIONS": "NO",
    "ENABLE_TESTABILITY": "NO",
    "GCC_OPTIMIZATION_LEVEL": "s",
    "GCC_PREPROCESSOR_DEFINITIONS": '"$(inherited)"',
    "MTL_ENABLE_DEBUG_INFO": "NO",
    "ONLY_ACTIVE_ARCH": "NO",
    "SWIFT_ACTIVE_COMPILATION_CONDITIONS": '""',
    "SWIFT_OPTIMIZATION_LEVEL": '"-O"',
    "VALIDATE_PRODUCT": "YES",
})
config(P["projDebug"], "Debug", proj_common)
config(P["projRelease"], "Release", proj_release)

app_common = {
    "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
    "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
    "CODE_SIGN_STYLE": "Automatic",
    "INFOPLIST_FILE": "Toolbox/Info.plist",
    "LD_RUNPATH_SEARCH_PATHS": '("$(inherited)", "@executable_path/Frameworks",)',
    "PRODUCT_BUNDLE_IDENTIFIER": "com.aipxu7xs.Toolbox",
    "PRODUCT_NAME": '"$(TARGET_NAME)"',
    "SWIFT_EMBED_LIBRARIES_WITH_INSTALL": "YES",
    "TARGETED_DEVICE_FAMILY": "1",
}
config(P["appDebug"], "Debug", app_common)
config(P["appRelease"], "Release", app_common)

ext_common = {
    "APPLICATION_EXTENSION_API_ONLY": "YES",
    "CODE_SIGN_STYLE": "Automatic",
    "INFOPLIST_FILE": "ToolboxShareExtension/Info.plist",
    "LD_RUNPATH_SEARCH_PATHS": '("$(inherited)", "@executable_path/Frameworks", "@executable_path/../../Frameworks",)',
    "PRODUCT_BUNDLE_IDENTIFIER": "com.aipxu7xs.Toolbox.ShareExtension",
    "PRODUCT_NAME": '"$(TARGET_NAME)"',
    "SKIP_INSTALL": "YES",
    "TARGETED_DEVICE_FAMILY": "1",
}
config(P["extDebug"], "Debug", ext_common)
config(P["extRelease"], "Release", ext_common)
end_section("XCBuildConfiguration")
add("")

# ================================================================ XCConfigurationList
section("XCConfigurationList")
for lid, name, dbg, rel in (
    (P["projList"], "Build configuration list for PBXProject \"Toolbox\"", P["projDebug"], P["projRelease"]),
    (P["appList"], "Build configuration list for PBXNativeTarget \"Toolbox\"", P["appDebug"], P["appRelease"]),
    (P["extList"], "Build configuration list for PBXNativeTarget \"ToolboxShareExtension\"", P["extDebug"], P["extRelease"]),
):
    add("\t\t%s /* %s */ = {isa = XCConfigurationList; buildConfigurations = (" % (lid, name))
    add("\t\t\t%s /* Debug */," % dbg)
    add("\t\t\t%s /* Release */," % rel)
    add("\t\t); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release; };")
end_section("XCConfigurationList")
add("")

# ================================================================ XCRemoteSwiftPackageReference
section("XCRemoteSwiftPackageReference")
add("\t\t%s /* XCRemoteSwiftPackageReference \"ffmpeg-kit\" */ = {isa = XCRemoteSwiftPackageReference; repositoryURL = \"https://github.com/jaywcjlove/ffmpeg-kit\"; requirement = {kind = exactVersion; version = 1.7.0; }; };"
    % P["remotePkg"])
end_section("XCRemoteSwiftPackageReference")
add("")

# ================================================================ XCSwiftPackageProductDependency
section("XCSwiftPackageProductDependency")
add("\t\t%s /* ffmpegkit */ = {isa = XCSwiftPackageProductDependency; package = %s /* XCRemoteSwiftPackageReference \"ffmpeg-kit\" */; productName = ffmpegkit; };"
    % (P["pkgProductApp"], P["remotePkg"]))
add("\t\t%s /* ffmpegkit */ = {isa = XCSwiftPackageProductDependency; package = %s /* XCRemoteSwiftPackageReference \"ffmpeg-kit\" */; productName = ffmpegkit; };"
    % (P["pkgProductExt"], P["remotePkg"]))
end_section("XCSwiftPackageProductDependency")
add("")

# ================================================================ footer
add("\t};")
add("\trootObject = %s /* Project object */;" % P["project"])
add("}")

os.makedirs(os.path.dirname(OUT), exist_ok=True)
with open(OUT, "w") as f:
    f.write("\n".join(lines) + "\n")
print("wrote", OUT, len(lines), "lines")
