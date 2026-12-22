#!/usr/bin/env python3
"""Generate BriffJason.xcodeproj from the source tree.

The project is intentionally kept generated instead of hand-edited: adding a
Swift file under BriffJason/ or BriffJasonTests/ is enough for the next build.
The Samples directory is a folder reference so the bundled JSON Sample Vault
keeps its directory structure.
"""

from __future__ import annotations

import hashlib
import os
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PROJECT_NAME = "BriffJason"
APP_PRODUCT_NAME = "Briff Jason"
APP_MODULE_NAME = "BriffJason"
BUNDLE_ID = "net.briff.jason"
TEST_BUNDLE_ID = "net.briff.jason.tests"
DEPLOYMENT_TARGET = "14.0"
SWIFT_VERSION = "6.0"


def discover(folder: str, suffix: str) -> list[str]:
    base = ROOT / folder
    return sorted(
        path.relative_to(ROOT).as_posix()
        for path in base.rglob(f"*{suffix}")
        if path.is_file() and "/." not in path.as_posix()
    )


APP_SOURCES = discover("BriffJason", ".swift")
TEST_SOURCES = discover("BriffJasonTests", ".swift")
UI_TEST_SOURCES = discover("BriffJasonUITests", ".swift")

# Real files and folder references copied into Contents/Resources.
PRIVACY_MANIFEST = "BriffJason/Resources/PrivacyInfo.xcprivacy"
ENTITLEMENTS = ["BriffJason/BriffJason.entitlements"]
RESOURCES = [
    "BriffJason/Resources/AppIcon.icns",
    "BriffJason/Resources/BrandMark.png",
    PRIVACY_MANIFEST,
    "BriffJason/Resources/Samples",
]
INFO_PLIST = "BriffJason/Info.plist"
ALL_FILES = APP_SOURCES + TEST_SOURCES + UI_TEST_SOURCES + RESOURCES + [INFO_PLIST] + ENTITLEMENTS


def uid(*parts: str) -> str:
    return hashlib.sha1("::".join(parts).encode()).hexdigest()[:24].upper()


def q(value: str) -> str:
    """Quote a pbxproj value when it has characters outside the safe set."""
    if value and all(c.isalnum() or c in "._/$" for c in value):
        return value
    return '"' + value.replace("\\", "\\\\").replace('"', '\\"') + '"'


FILE_REF = {path: uid("fileref", path) for path in ALL_FILES}
BUILD_FILE = {path: uid("buildfile", path) for path in ALL_FILES if path not in {INFO_PLIST}}

ID = {
    "project": uid("project"),
    "main_group": uid("main_group"),
    "products_group": uid("products_group"),
    "app_group": uid("app_group"),
    "tests_group": uid("tests_group"),
    "ui_tests_group": uid("ui_tests_group"),
    "resources_group": uid("resources_group"),
    "app_target": uid("app_target"),
    "test_target": uid("test_target"),
    "ui_test_target": uid("ui_test_target"),
    "app_product": uid("app_product"),
    "test_product": uid("test_product"),
    "ui_test_product": uid("ui_test_product"),
    "app_sources_phase": uid("app_sources_phase"),
    "test_sources_phase": uid("test_sources_phase"),
    "ui_test_sources_phase": uid("ui_test_sources_phase"),
    "app_frameworks_phase": uid("app_frameworks_phase"),
    "test_frameworks_phase": uid("test_frameworks_phase"),
    "ui_test_frameworks_phase": uid("ui_test_frameworks_phase"),
    "app_resources_phase": uid("app_resources_phase"),
    "test_resources_phase": uid("test_resources_phase"),
    "ui_test_resources_phase": uid("ui_test_resources_phase"),
    "config_list_project": uid("config_list_project"),
    "config_list_app": uid("config_list_app"),
    "config_list_test": uid("config_list_test"),
    "config_list_ui": uid("config_list_ui"),
    "config_project_debug": uid("config_project_debug"),
    "config_project_release": uid("config_project_release"),
    "config_app_debug": uid("config_app_debug"),
    "config_app_release": uid("config_app_release"),
    "config_test_debug": uid("config_test_debug"),
    "config_test_release": uid("config_test_release"),
    "config_ui_debug": uid("config_ui_debug"),
    "config_ui_release": uid("config_ui_release"),
    "test_dependency": uid("test_dependency"),
    "test_proxy": uid("test_proxy"),
    "test_ui_dependency": uid("test_ui_dependency"),
    "test_ui_proxy": uid("test_ui_proxy"),
}

TOP_GROUPS = {
    "App": "BriffJason/App",
    "Models": "BriffJason/Models",
    "Views": "BriffJason/Views",
}
for name in list(TOP_GROUPS) + ["Resources"]:
    ID["group_" + name] = uid("group", name)


FILE_TYPES = {
    ".swift": "sourcecode.swift",
    ".plist": "text.plist.xml",
    ".icns": "image.icns",
    ".png": "image.png",
    ".json": "text.json",
    ".entitlements": "text.plist.entitlements",
    ".xcprivacy": "text.xml",
}


def file_type(path: str) -> str:
    if path.endswith(".icns"):
        return "image.icns"
    if path == "BriffJason/Resources/Samples":
        return "folder"
    return FILE_TYPES.get(Path(path).suffix, "text")


lines: list[str] = []
add = lines.append

add("// !$*UTF8*$!")
add("{")
add("\tarchiveVersion = 1;")
add("\tclasses = {")
add("\t};")
add("\tobjectVersion = 60;")
add("\tobjects = {")

# PBXBuildFile
add("\n/* Begin PBXBuildFile section */")
for path in APP_SOURCES:
    add(f"\t\t{BUILD_FILE[path]} /* {Path(path).name} in Sources */ = {{isa = PBXBuildFile; fileRef = {FILE_REF[path]} /* {Path(path).name} */; }};")
for path in TEST_SOURCES:
    add(f"\t\t{BUILD_FILE[path]} /* {Path(path).name} in Sources */ = {{isa = PBXBuildFile; fileRef = {FILE_REF[path]} /* {Path(path).name} */; }};")
for path in UI_TEST_SOURCES:
    add(f"\t\t{BUILD_FILE[path]} /* {Path(path).name} in Sources */ = {{isa = PBXBuildFile; fileRef = {FILE_REF[path]} /* {Path(path).name} */; }};")
for path in RESOURCES:
    add(f"\t\t{BUILD_FILE[path]} /* {Path(path).name} in Resources */ = {{isa = PBXBuildFile; fileRef = {FILE_REF[path]} /* {Path(path).name} */; }};")
add("/* End PBXBuildFile section */")

# PBXContainerItemProxy
add("\n/* Begin PBXContainerItemProxy section */")
add(f"\t\t{ID['test_proxy']} /* PBXContainerItemProxy */ = {{")
add("\t\t\tisa = PBXContainerItemProxy;")
add(f"\t\t\tcontainerPortal = {ID['project']} /* Project object */;")
add("\t\t\tproxyType = 1;")
add(f"\t\t\tremoteGlobalIDString = {ID['app_target']};")
add(f"\t\t\tremoteInfo = {PROJECT_NAME};")
add("\t\t};")
add(f"\t\t{ID['test_ui_proxy']} /* PBXContainerItemProxy */ = {{")
add("\t\t\tisa = PBXContainerItemProxy;")
add(f"\t\t\tcontainerPortal = {ID['project']} /* Project object */;")
add("\t\t\tproxyType = 1;")
add(f"\t\t\tremoteGlobalIDString = {ID['app_target']};")
add(f"\t\t\tremoteInfo = {PROJECT_NAME};")
add("\t\t};")
add("/* End PBXContainerItemProxy section */")

# PBXFileReference
add("\n/* Begin PBXFileReference section */")
add(f"\t\t{ID['app_product']} /* {APP_PRODUCT_NAME}.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = \"{APP_PRODUCT_NAME}.app\"; sourceTree = BUILT_PRODUCTS_DIR; }};")
add(f"\t\t{ID['test_product']} /* {PROJECT_NAME}Tests.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = {PROJECT_NAME}Tests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};")
add(f"\t\t{ID['ui_test_product']} /* {PROJECT_NAME}UITests.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = {PROJECT_NAME}UITests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};")
for path in ALL_FILES:
    name = Path(path).name
    add(
        f"\t\t{FILE_REF[path]} /* {name} */ = {{isa = PBXFileReference; "
        f"lastKnownFileType = {file_type(path)}; path = {q(name)}; sourceTree = \"<group>\"; }};"
    )
add("/* End PBXFileReference section */")

# PBXFrameworksBuildPhase
add("\n/* Begin PBXFrameworksBuildPhase section */")
for key in ("app_frameworks_phase", "test_frameworks_phase", "ui_test_frameworks_phase"):
    add(f"\t\t{ID[key]} /* Frameworks */ = {{")
    add("\t\t\tisa = PBXFrameworksBuildPhase;")
    add("\t\t\tbuildActionMask = 2147483647;")
    add("\t\t\tfiles = (")
    add("\t\t\t);")
    add("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
    add("\t\t};")
add("/* End PBXFrameworksBuildPhase section */")

# PBXGroup
add("\n/* Begin PBXGroup section */")
add(f"\t\t{ID['main_group']} = {{")
add("\t\t\tisa = PBXGroup;")
add("\t\t\tchildren = (")
add(f"\t\t\t\t{ID['app_group']} /* {PROJECT_NAME} */,")
add(f"\t\t\t\t{ID['tests_group']} /* {PROJECT_NAME}Tests */,")
add(f"\t\t\t\t{ID['ui_tests_group']} /* {PROJECT_NAME}UITests */,")
add(f"\t\t\t\t{ID['products_group']} /* Products */,")
add("\t\t\t);")
add("\t\t\tsourceTree = \"<group>\";")
add("\t\t};")

add(f"\t\t{ID['app_group']} /* {PROJECT_NAME} */ = {{")
add("\t\t\tisa = PBXGroup;")
add("\t\t\tchildren = (")
for name in TOP_GROUPS:
    add(f"\t\t\t\t{ID['group_' + name]} /* {name} */,")
add(f"\t\t\t\t{ID['group_Resources']} /* Resources */,")
add(f"\t\t\t\t{FILE_REF[INFO_PLIST]} /* Info.plist */,")
for path in ENTITLEMENTS:
    add(f"\t\t\t\t{FILE_REF[path]} /* {Path(path).name} */,")
add("\t\t\t);")
add(f"\t\t\tpath = {PROJECT_NAME};")
add("\t\t\tsourceTree = \"<group>\";")
add("\t\t};")

for name, folder in TOP_GROUPS.items():
    children = [p for p in APP_SOURCES if Path(p).parent.as_posix() == folder]
    add(f"\t\t{ID['group_' + name]} /* {name} */ = {{")
    add("\t\t\tisa = PBXGroup;")
    add("\t\t\tchildren = (")
    for path in children:
        add(f"\t\t\t\t{FILE_REF[path]} /* {Path(path).name} */,")
    add("\t\t\t);")
    add(f"\t\t\tpath = {q(name)};")
    add("\t\t\tsourceTree = \"<group>\";")
    add("\t\t};")

add(f"\t\t{ID['group_Resources']} /* Resources */ = {{")
add("\t\t\tisa = PBXGroup;")
add("\t\t\tchildren = (")
for path in RESOURCES:
    add(f"\t\t\t\t{FILE_REF[path]} /* {Path(path).name} */,")
add("\t\t\t);")
add("\t\t\tpath = Resources;")
add("\t\t\tsourceTree = \"<group>\";")
add("\t\t};")

add(f"\t\t{ID['tests_group']} /* {PROJECT_NAME}Tests */ = {{")
add("\t\t\tisa = PBXGroup;")
add("\t\t\tchildren = (")
for path in TEST_SOURCES:
    add(f"\t\t\t\t{FILE_REF[path]} /* {Path(path).name} */,")
add("\t\t\t);")
add(f"\t\t\tpath = {PROJECT_NAME}Tests;")
add("\t\t\tsourceTree = \"<group>\";")
add("\t\t};")

add(f"\t\t{ID['ui_tests_group']} /* {PROJECT_NAME}UITests */ = {{")
add("\t\t\tisa = PBXGroup;")
add("\t\t\tchildren = (")
for path in UI_TEST_SOURCES:
    add(f"\t\t\t\t{FILE_REF[path]} /* {Path(path).name} */,")
add("\t\t\t);")
add(f"\t\t\tpath = {PROJECT_NAME}UITests;")
add("\t\t\tsourceTree = \"<group>\";")
add("\t\t};")

add(f"\t\t{ID['products_group']} /* Products */ = {{")
add("\t\t\tisa = PBXGroup;")
add("\t\t\tchildren = (")
add(f"\t\t\t\t{ID['app_product']} /* {APP_PRODUCT_NAME}.app */,")
add(f"\t\t\t\t{ID['test_product']} /* {PROJECT_NAME}Tests.xctest */,")
add(f"\t\t\t\t{ID['ui_test_product']} /* {PROJECT_NAME}UITests.xctest */,")
add("\t\t\t);")
add("\t\t\tname = Products;")
add("\t\t\tsourceTree = \"<group>\";")
add("\t\t};")
add("/* End PBXGroup section */")

# PBXNativeTarget
add("\n/* Begin PBXNativeTarget section */")
add(f"\t\t{ID['app_target']} /* {PROJECT_NAME} */ = {{")
add("\t\t\tisa = PBXNativeTarget;")
add(f"\t\t\tbuildConfigurationList = {ID['config_list_app']};")
add("\t\t\tbuildPhases = (")
add(f"\t\t\t\t{ID['app_sources_phase']} /* Sources */,")
add(f"\t\t\t\t{ID['app_frameworks_phase']} /* Frameworks */,")
add(f"\t\t\t\t{ID['app_resources_phase']} /* Resources */,")
add("\t\t\t);")
add("\t\t\tbuildRules = (")
add("\t\t\t);")
add("\t\t\tdependencies = (")
add("\t\t\t);")
add(f"\t\t\tname = {PROJECT_NAME};")
add(f"\t\t\tproductName = \"{APP_PRODUCT_NAME}\";")
add(f"\t\t\tproductReference = {ID['app_product']} /* {APP_PRODUCT_NAME}.app */;")
add("\t\t\tproductType = \"com.apple.product-type.application\";")
add("\t\t};")

add(f"\t\t{ID['test_target']} /* {PROJECT_NAME}Tests */ = {{")
add("\t\t\tisa = PBXNativeTarget;")
add(f"\t\t\tbuildConfigurationList = {ID['config_list_test']};")
add("\t\t\tbuildPhases = (")
add(f"\t\t\t\t{ID['test_sources_phase']} /* Sources */,")
add(f"\t\t\t\t{ID['test_frameworks_phase']} /* Frameworks */,")
add(f"\t\t\t\t{ID['test_resources_phase']} /* Resources */,")
add("\t\t\t);")
add("\t\t\tbuildRules = (")
add("\t\t\t);")
add("\t\t\tdependencies = (")
add(f"\t\t\t\t{ID['test_dependency']} /* PBXTargetDependency */,")
add("\t\t\t);")
add(f"\t\t\tname = {PROJECT_NAME}Tests;")
add(f"\t\t\tproductName = {PROJECT_NAME}Tests;")
add(f"\t\t\tproductReference = {ID['test_product']} /* {PROJECT_NAME}Tests.xctest */;")
add("\t\t\tproductType = \"com.apple.product-type.bundle.unit-test\";")
add("\t\t};")

add(f"\t\t{ID['ui_test_target']} /* {PROJECT_NAME}UITests */ = {{")
add("\t\t\tisa = PBXNativeTarget;")
add(f"\t\t\tbuildConfigurationList = {ID['config_list_ui']};")
add("\t\t\tbuildPhases = (")
add(f"\t\t\t\t{ID['ui_test_sources_phase']} /* Sources */,")
add(f"\t\t\t\t{ID['ui_test_frameworks_phase']} /* Frameworks */,")
add(f"\t\t\t\t{ID['ui_test_resources_phase']} /* Resources */,")
add("\t\t\t);")
add("\t\t\tbuildRules = (")
add("\t\t\t);")
add("\t\t\tdependencies = (")
add(f"\t\t\t\t{ID['test_ui_dependency']} /* PBXTargetDependency */,")
add("\t\t\t);")
add(f"\t\t\tname = {PROJECT_NAME}UITests;")
add(f"\t\t\tproductName = {PROJECT_NAME}UITests;")
add(f"\t\t\tproductReference = {ID['ui_test_product']} /* {PROJECT_NAME}UITests.xctest */;")
add("\t\t\tproductType = \"com.apple.product-type.bundle.ui-testing\";")
add("\t\t};")
add("/* End PBXNativeTarget section */")

# PBXProject
add("\n/* Begin PBXProject section */")
add(f"\t\t{ID['project']} /* Project object */ = {{")
add("\t\t\tisa = PBXProject;")
add("\t\t\tattributes = {")
add("\t\t\t\tBuildIndependentTargetsInParallel = 1;")
add("\t\t\t\tLastSwiftUpdateCheck = 2600;")
add("\t\t\t\tLastUpgradeCheck = 2600;")
add("\t\t\t\tTargetAttributes = {")
add(f"\t\t\t\t\t{ID['app_target']} = {{")
add("\t\t\t\t\t\tCreatedOnToolsVersion = 26.0;")
add("\t\t\t\t\t};")
add(f"\t\t\t\t\t{ID['test_target']} = {{")
add("\t\t\t\t\t\tCreatedOnToolsVersion = 26.0;")
add(f"\t\t\t\t\t\tTestTargetID = {ID['app_target']};")
add("\t\t\t\t\t};")
add(f"\t\t\t\t\t{ID['ui_test_target']} = {{")
add("\t\t\t\t\t\tCreatedOnToolsVersion = 26.0;")
add(f"\t\t\t\t\t\tTestTargetID = {ID['app_target']};")
add("\t\t\t\t\t};")
add("\t\t\t\t};")
add("\t\t\t};")
add(f"\t\t\tbuildConfigurationList = {ID['config_list_project']};")
add("\t\t\tcompatibilityVersion = \"Xcode 15.0\";")
add("\t\t\tdevelopmentRegion = en;")
add("\t\t\thasScannedForEncodings = 0;")
add("\t\t\tknownRegions = (")
add("\t\t\t\ten,")
add("\t\t\t\tBase,")
add("\t\t\t);")
add(f"\t\t\tmainGroup = {ID['main_group']};")
add(f"\t\t\tproductRefGroup = {ID['products_group']} /* Products */;")
add("\t\t\tprojectDirPath = \"\";")
add("\t\t\tprojectRoot = \"\";")
add("\t\t\ttargets = (")
add(f"\t\t\t\t{ID['app_target']} /* {PROJECT_NAME} */,")
add(f"\t\t\t\t{ID['test_target']} /* {PROJECT_NAME}Tests */,")
add(f"\t\t\t\t{ID['ui_test_target']} /* {PROJECT_NAME}UITests */,")
add("\t\t\t);")
add("\t\t};")
add("/* End PBXProject section */")

# PBXResourcesBuildPhase
add("\n/* Begin PBXResourcesBuildPhase section */")
add(f"\t\t{ID['app_resources_phase']} /* Resources */ = {{")
add("\t\t\tisa = PBXResourcesBuildPhase;")
add("\t\t\tbuildActionMask = 2147483647;")
add("\t\t\tfiles = (")
for path in RESOURCES:
    add(f"\t\t\t\t{BUILD_FILE[path]} /* {Path(path).name} in Resources */,")
add("\t\t\t);")
add("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
add("\t\t};")
add(f"\t\t{ID['test_resources_phase']} /* Resources */ = {{")
add("\t\t\tisa = PBXResourcesBuildPhase;")
add("\t\t\tbuildActionMask = 2147483647;")
add("\t\t\tfiles = (")
add("\t\t\t);")
add("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
add("\t\t};")
add(f"\t\t{ID['ui_test_resources_phase']} /* Resources */ = {{")
add("\t\t\tisa = PBXResourcesBuildPhase;")
add("\t\t\tbuildActionMask = 2147483647;")
add("\t\t\tfiles = (")
add("\t\t\t);")
add("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
add("\t\t};")
add("/* End PBXResourcesBuildPhase section */")

# PBXSourcesBuildPhase
add("\n/* Begin PBXSourcesBuildPhase section */")
add(f"\t\t{ID['app_sources_phase']} /* Sources */ = {{")
add("\t\t\tisa = PBXSourcesBuildPhase;")
add("\t\t\tbuildActionMask = 2147483647;")
add("\t\t\tfiles = (")
for path in APP_SOURCES:
    add(f"\t\t\t\t{BUILD_FILE[path]} /* {Path(path).name} in Sources */,")
add("\t\t\t);")
add("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
add("\t\t};")
add(f"\t\t{ID['test_sources_phase']} /* Sources */ = {{")
add("\t\t\tisa = PBXSourcesBuildPhase;")
add("\t\t\tbuildActionMask = 2147483647;")
add("\t\t\tfiles = (")
for path in TEST_SOURCES:
    add(f"\t\t\t\t{BUILD_FILE[path]} /* {Path(path).name} in Sources */,")
add("\t\t\t);")
add("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
add("\t\t};")
add(f"\t\t{ID['ui_test_sources_phase']} /* Sources */ = {{")
add("\t\t\tisa = PBXSourcesBuildPhase;")
add("\t\t\tbuildActionMask = 2147483647;")
add("\t\t\tfiles = (")
for path in UI_TEST_SOURCES:
    add(f"\t\t\t\t{BUILD_FILE[path]} /* {Path(path).name} in Sources */,")
add("\t\t\t);")
add("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
add("\t\t};")
add("/* End PBXSourcesBuildPhase section */")

# PBXTargetDependency
add("\n/* Begin PBXTargetDependency section */")
add(f"\t\t{ID['test_dependency']} /* PBXTargetDependency */ = {{")
add("\t\t\tisa = PBXTargetDependency;")
add(f"\t\t\ttarget = {ID['app_target']} /* {PROJECT_NAME} */;")
add(f"\t\t\ttargetProxy = {ID['test_proxy']} /* PBXContainerItemProxy */;")
add("\t\t};")
add(f"\t\t{ID['test_ui_dependency']} /* PBXTargetDependency */ = {{")
add("\t\t\tisa = PBXTargetDependency;")
add(f"\t\t\ttarget = {ID['app_target']} /* {PROJECT_NAME} */;")
add(f"\t\t\ttargetProxy = {ID['test_ui_proxy']} /* PBXContainerItemProxy */;")
add("\t\t};")
add("/* End PBXTargetDependency section */")

# Build configurations
COMMON = [
    ("ALWAYS_SEARCH_USER_PATHS", "NO"),
    ("CLANG_ENABLE_MODULES", "YES"),
    ("CLANG_ENABLE_OBJC_ARC", "YES"),
    ("COPY_PHASE_STRIP", "NO"),
    ("ENABLE_STRICT_OBJC_MSGSEND", "YES"),
    ("GCC_C_LANGUAGE_STANDARD", "gnu17"),
    ("GCC_NO_COMMON_BLOCKS", "YES"),
    ("SWIFT_VERSION", SWIFT_VERSION),
    ("MACOSX_DEPLOYMENT_TARGET", DEPLOYMENT_TARGET),
    ("SDKROOT", "macosx"),
]

PROJECT_DEBUG = COMMON + [
    ("DEBUG_INFORMATION_FORMAT", "dwarf"),
    ("ENABLE_TESTABILITY", "YES"),
    ("GCC_OPTIMIZATION_LEVEL", "0"),
    ("ONLY_ACTIVE_ARCH", "YES"),
    ("SWIFT_ACTIVE_COMPILATION_CONDITIONS", '"DEBUG $(inherited)"'),
    ("SWIFT_OPTIMIZATION_LEVEL", '"-Onone"'),
    ("SWIFT_STRICT_CONCURRENCY", "complete"),
]

PROJECT_RELEASE = COMMON + [
    ("DEBUG_INFORMATION_FORMAT", '"dwarf-with-dsym"'),
    ("ENABLE_NS_ASSERTIONS", "NO"),
    ("SWIFT_COMPILATION_MODE", "wholemodule"),
    ("SWIFT_STRICT_CONCURRENCY", "complete"),
]

APP_COMMON = [
    ("CODE_SIGN_IDENTITY", '"-"'),
    ("CODE_SIGN_STYLE", "Manual"),
    ("COMBINE_HIDPI_IMAGES", "YES"),
    ("CURRENT_PROJECT_VERSION", "1"),
    ("DEVELOPMENT_TEAM", '""'),
    ("ENABLE_APP_SANDBOX", "NO"),
    ("ENABLE_HARDENED_RUNTIME", "NO"),
    ("GENERATE_INFOPLIST_FILE", "NO"),
    ("INFOPLIST_FILE", '"BriffJason/Info.plist"'),
    ("LD_RUNPATH_SEARCH_PATHS", '(\n\t\t\t\t\t"$(inherited)",\n\t\t\t\t\t"@executable_path/../Frameworks",\n\t\t\t\t)'),
    ("MARKETING_VERSION", "1.0.0"),
    ("PRODUCT_BUNDLE_IDENTIFIER", BUNDLE_ID),
    ("PRODUCT_MODULE_NAME", APP_MODULE_NAME),
    ("PRODUCT_NAME", f'"{APP_PRODUCT_NAME}"'),
    ("SWIFT_EMIT_LOC_STRINGS", "NO"),
    ("SWIFT_STRICT_CONCURRENCY", "complete"),
]

APP_RELEASE_ONLY = [
    ("CODE_SIGN_ENTITLEMENTS", '"BriffJason/BriffJason.entitlements"'),
    ("CODE_SIGN_IDENTITY", '"Apple Development"'),
    ("CODE_SIGN_STYLE", "Automatic"),
    ("DEVELOPMENT_TEAM", "8ZHG6P989M"),
    ("ENABLE_APP_SANDBOX", "YES"),
    ("ENABLE_HARDENED_RUNTIME", "YES"),
]

TEST_COMMON = [
    ("BUNDLE_LOADER", '"$(TEST_HOST)"'),
    ("CODE_SIGN_IDENTITY", '"-"'),
    ("CODE_SIGN_STYLE", "Manual"),
    ("CURRENT_PROJECT_VERSION", "1"),
    ("DEVELOPMENT_TEAM", '""'),
    ("ENABLE_APP_SANDBOX", "NO"),
    ("GENERATE_INFOPLIST_FILE", "YES"),
    ("MARKETING_VERSION", "1.0.0"),
    ("PRODUCT_BUNDLE_IDENTIFIER", TEST_BUNDLE_ID),
    ("PRODUCT_NAME", '"$(TARGET_NAME)"'),
    ("SWIFT_EMIT_LOC_STRINGS", "NO"),
    ("SWIFT_STRICT_CONCURRENCY", "complete"),
    ("TEST_HOST", f'"$(BUILT_PRODUCTS_DIR)/{APP_PRODUCT_NAME}.app/Contents/MacOS/{APP_PRODUCT_NAME}"'),
]

UI_TEST_COMMON = [
    ("CODE_SIGN_IDENTITY", '"-"'),
    ("CODE_SIGN_STYLE", "Manual"),
    ("CURRENT_PROJECT_VERSION", "1"),
    ("DEVELOPMENT_TEAM", '""'),
    ("ENABLE_APP_SANDBOX", "NO"),
    ("GENERATE_INFOPLIST_FILE", "YES"),
    ("MARKETING_VERSION", "1.0.0"),
    ("PRODUCT_BUNDLE_IDENTIFIER", TEST_BUNDLE_ID + ".uitests"),
    ("PRODUCT_NAME", '"$(TARGET_NAME)"'),
    ("SWIFT_VERSION", "5.0"),
    ("SWIFT_EMIT_LOC_STRINGS", "NO"),
    ("SWIFT_STRICT_CONCURRENCY", "minimal"),
    ("TEST_TARGET_NAME", PROJECT_NAME),
]


def write_config(config_id: str, name: str, settings: list[tuple[str, str]]) -> None:
    add(f"\t\t{config_id} /* {name} */ = {{")
    add("\t\t\tisa = XCBuildConfiguration;")
    add("\t\t\tbuildSettings = {")
    for key, value in settings:
        add(f"\t\t\t\t{key} = {value};")
    add("\t\t\t};")
    add(f"\t\t\tname = {name};")
    add("\t\t};")


add("\n/* Begin XCBuildConfiguration section */")
write_config(ID["config_project_debug"], "Debug", PROJECT_DEBUG)
write_config(ID["config_project_release"], "Release", PROJECT_RELEASE)
write_config(ID["config_app_debug"], "Debug", sorted(APP_COMMON))
write_config(ID["config_app_release"], "Release",
             sorted({**dict(APP_COMMON), **dict(APP_RELEASE_ONLY)}.items()))
write_config(ID["config_test_debug"], "Debug", sorted(TEST_COMMON))
write_config(ID["config_test_release"], "Release", sorted(TEST_COMMON))
write_config(ID["config_ui_debug"], "Debug", sorted(UI_TEST_COMMON))
write_config(ID["config_ui_release"], "Release", sorted(UI_TEST_COMMON))
add("/* End XCBuildConfiguration section */")

add("\n/* Begin XCConfigurationList section */")


def write_config_list(config_list_id: str, debug_id: str, release_id: str, label: str) -> None:
    add(f"\t\t{config_list_id} /* Build configuration list for {label} */ = {{")
    add("\t\t\tisa = XCConfigurationList;")
    add("\t\t\tbuildConfigurations = (")
    add(f"\t\t\t\t{debug_id} /* Debug */,")
    add(f"\t\t\t\t{release_id} /* Release */,")
    add("\t\t\t);")
    add("\t\t\tdefaultConfigurationIsVisible = 0;")
    add("\t\t\tdefaultConfigurationName = Release;")
    add("\t\t};")


write_config_list(ID["config_list_project"], ID["config_project_debug"],
                  ID["config_project_release"], "PBXProject")
write_config_list(ID["config_list_app"], ID["config_app_debug"],
                  ID["config_app_release"], f'PBXNativeTarget "{PROJECT_NAME}"')
write_config_list(ID["config_list_test"], ID["config_test_debug"],
                  ID["config_test_release"], f'PBXNativeTarget "{PROJECT_NAME}Tests"')
write_config_list(ID["config_list_ui"], ID["config_ui_debug"],
                  ID["config_ui_release"], f'PBXNativeTarget "{PROJECT_NAME}UITests"')
add("/* End XCConfigurationList section */")

add("\t};")
add(f"\trootObject = {ID['project']} /* Project object */;")
add("}")

project_dir = ROOT / f"{PROJECT_NAME}.xcodeproj"
project_dir.mkdir(exist_ok=True)
(project_dir / "project.pbxproj").write_text("\n".join(lines) + "\n", encoding="utf-8")

schemes_dir = project_dir / "xcshareddata" / "xcschemes"
schemes_dir.mkdir(parents=True, exist_ok=True)
scheme = f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion = "2600" version = "1.7">
   <BuildAction parallelizeBuildables = "YES" buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry buildForTesting = "YES" buildForRunning = "YES" buildForProfiling = "YES" buildForArchiving = "YES" buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{ID['app_target']}"
               BuildableName = "{APP_PRODUCT_NAME}.app"
               BlueprintName = "{PROJECT_NAME}"
               ReferencedContainer = "container:{PROJECT_NAME}.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv = "YES">
      <Testables>
         <TestableReference skipped = "NO">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{ID['test_target']}"
               BuildableName = "{PROJECT_NAME}Tests.xctest"
               BlueprintName = "{PROJECT_NAME}Tests"
               ReferencedContainer = "container:{PROJECT_NAME}.xcodeproj">
            </BuildableReference>
         </TestableReference>
         <TestableReference skipped = "NO">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{ID['ui_test_target']}"
               BuildableName = "{PROJECT_NAME}UITests.xctest"
               BlueprintName = "{PROJECT_NAME}UITests"
               ReferencedContainer = "container:{PROJECT_NAME}.xcodeproj">
            </BuildableReference>
         </TestableReference>
      </Testables>
   </TestAction>
   <LaunchAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle = "0" useCustomWorkingDirectory = "NO" ignoresPersistentStateOnLaunch = "NO" debugDocumentVersioning = "YES" debugServiceExtension = "internal" allowLocationSimulation = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{ID['app_target']}"
            BuildableName = "{APP_PRODUCT_NAME}.app"
            BlueprintName = "{PROJECT_NAME}"
            ReferencedContainer = "container:{PROJECT_NAME}.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction buildConfiguration = "Release" shouldUseLaunchSchemeArgsEnv = "YES" savedToolIdentifier = "" useCustomWorkingDirectory = "NO" debugDocumentVersioning = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{ID['app_target']}"
            BuildableName = "{APP_PRODUCT_NAME}.app"
            BlueprintName = "{PROJECT_NAME}"
            ReferencedContainer = "container:{PROJECT_NAME}.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction buildConfiguration = "Release" revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
"""
(schemes_dir / f"{PROJECT_NAME}.xcscheme").write_text(scheme, encoding="utf-8")

print(f"Generated {project_dir.name}: {len(APP_SOURCES)} app sources, {len(TEST_SOURCES)} tests, {len(RESOURCES)} resources")
