#!/usr/bin/env python3
"""Generates FujiRecipeStudio.xcodeproj (Xcode 16+ synchronized folder format).

The project uses PBXFileSystemSynchronizedRootGroup so new Swift files added to
the source folders are picked up automatically by Xcode and xcodebuild.

The proprietary Fujifilm SDK is intentionally not part of the repository or the
project file. A build phase runs scripts/fujifilm_sdk_build.sh, which validates
the local SDK download and copies its macOS runtime files into the app bundle.
"""
from pathlib import Path
import hashlib

ROOT = Path(__file__).resolve().parent.parent
PROJECT_NAME = "FujiRecipeStudio"
BUNDLE_ID = "com.example.FujiRecipeStudio"


def oid(name: str) -> str:
    return hashlib.sha1(name.encode("utf-8")).hexdigest()[:24].upper()


# Stable IDs
IDS = {
    "project": oid("project"),
    "main_group": oid("main_group"),
    "products_group": oid("products_group"),
    "app_group": oid("app_group"),
    "tests_group": oid("tests_group"),
    "uitests_group": oid("uitests_group"),
    "app_target": oid("app_target"),
    "tests_target": oid("tests_target"),
    "uitests_target": oid("uitests_target"),
    "app_product": oid("app_product"),
    "tests_product": oid("tests_product"),
    "uitests_product": oid("uitests_product"),
    "project_config_list": oid("project_config_list"),
    "app_config_list": oid("app_config_list"),
    "tests_config_list": oid("tests_config_list"),
    "uitests_config_list": oid("uitests_config_list"),
    "project_debug": oid("project_debug"),
    "project_release": oid("project_release"),
    "app_debug": oid("app_debug"),
    "app_release": oid("app_release"),
    "tests_debug": oid("tests_debug"),
    "tests_release": oid("tests_release"),
    "uitests_debug": oid("uitests_debug"),
    "uitests_release": oid("uitests_release"),
    "app_sources": oid("app_sources"),
    "app_frameworks": oid("app_frameworks"),
    "app_sdk_phase": oid("app_sdk_phase"),
    "app_resources": oid("app_resources"),
    "tests_sources": oid("tests_sources"),
    "tests_frameworks": oid("tests_frameworks"),
    "tests_resources": oid("tests_resources"),
    "uitests_sources": oid("uitests_sources"),
    "uitests_frameworks": oid("uitests_frameworks"),
    "uitests_resources": oid("uitests_resources"),
    "tests_dependency": oid("tests_dependency"),
    "uitests_dependency": oid("uitests_dependency"),
    "tests_proxy": oid("tests_proxy"),
    "uitests_proxy": oid("uitests_proxy"),
}

COMMON_PROJECT_SETTINGS = """
				ALWAYS_SEARCH_USER_PATHS = NO;
				ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS = NO;
				CLANG_ANALYZER_NONNULL = YES;
				CLANG_ANALYZER_NUMBER_OBJECT_CONVERSION = YES_AGGRESSIVE;
				CLANG_CXX_LANGUAGE_STANDARD = "gnu++20";
				CLANG_ENABLE_MODULES = YES;
				CLANG_ENABLE_OBJC_ARC = YES;
				CLANG_ENABLE_OBJC_WEAK = YES;
				CLANG_WARN_BLOCK_CAPTURE_AUTORELEASING = YES;
				CLANG_WARN_BOOL_CONVERSION = YES;
				CLANG_WARN_COMMA = YES;
				CLANG_WARN_CONSTANT_CONVERSION = YES;
				CLANG_WARN_DEPRECATED_OBJC_IMPLEMENTATIONS = YES;
				CLANG_WARN_DIRECT_OBJC_ISA_USAGE = YES_ERROR;
				CLANG_WARN_DOCUMENTATION_COMMENTS = YES;
				CLANG_WARN_EMPTY_BODY = YES;
				CLANG_WARN_ENUM_CONVERSION = YES;
				CLANG_WARN_INFINITE_RECURSION = YES;
				CLANG_WARN_INT_CONVERSION = YES;
				CLANG_WARN_NON_LITERAL_NULL_CONVERSION = YES;
				CLANG_WARN_OBJC_IMPLICIT_RETAIN_SELF = YES;
				CLANG_WARN_OBJC_LITERAL_CONVERSION = YES;
				CLANG_WARN_OBJC_ROOT_CLASS = YES_ERROR;
				CLANG_WARN_QUOTED_INCLUDE_IN_FRAMEWORK_HEADER = YES;
				CLANG_WARN_RANGE_LOOP_ANALYSIS = YES;
				CLANG_WARN_STRICT_PROTOTYPES = YES;
				CLANG_WARN_SUSPICIOUS_MOVE = YES;
				CLANG_WARN_UNGUARDED_AVAILABILITY = YES_AGGRESSIVE;
				CLANG_WARN_UNREACHABLE_CODE = YES;
				CLANG_WARN__DUPLICATE_METHOD_MATCH = YES;
				COPY_PHASE_STRIP = NO;
				DEAD_CODE_STRIPPING = YES;
				ENABLE_STRICT_OBJC_MSGSEND = YES;
				ENABLE_USER_SCRIPT_SANDBOXING = NO;
				GCC_C_LANGUAGE_STANDARD = gnu17;
				GCC_NO_COMMON_BLOCKS = YES;
				GCC_WARN_64_TO_32_BIT_CONVERSION = YES;
				GCC_WARN_ABOUT_RETURN_TYPE = YES_ERROR;
				GCC_WARN_UNDECLARED_SELECTOR = YES;
				GCC_WARN_UNINITIALIZED_AUTOS = YES_AGGRESSIVE;
				GCC_WARN_UNUSED_FUNCTION = YES;
				GCC_WARN_UNUSED_VARIABLE = YES;
				LOCALIZATION_PREFERS_STRING_CATALOGS = YES;
				MACOSX_DEPLOYMENT_TARGET = 14.0;
				MTL_FAST_MATH = YES;
				SDKROOT = macosx;
				SWIFT_EMIT_LOC_STRINGS = YES;
				SWIFT_VERSION = 6.0;
"""

PROJECT_DEBUG = COMMON_PROJECT_SETTINGS + """
				DEBUG_INFORMATION_FORMAT = dwarf;
				ENABLE_TESTABILITY = YES;
				GCC_DYNAMIC_NO_PIC = NO;
				GCC_OPTIMIZATION_LEVEL = 0;
				GCC_PREPROCESSOR_DEFINITIONS = (
					"DEBUG=1",
					"$(inherited)",
				);
				ONLY_ACTIVE_ARCH = YES;
				SWIFT_ACTIVE_COMPILATION_CONDITIONS = "DEBUG $(inherited)";
				SWIFT_OPTIMIZATION_LEVEL = "-Onone";
"""

PROJECT_RELEASE = COMMON_PROJECT_SETTINGS + """
				DEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";
				ENABLE_NS_ASSERTIONS = NO;
				SWIFT_COMPILATION_MODE = wholemodule;
"""

APP_COMMON = f"""
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = accent;
				CODE_SIGN_ENTITLEMENTS = Config/FujiRecipeStudio.entitlements;
				CODE_SIGN_IDENTITY = "-";
				CODE_SIGN_STYLE = Manual;
				COMBINE_HIDPI_IMAGES = YES;
				CURRENT_PROJECT_VERSION = 1;
				DEVELOPMENT_TEAM = "";
				ENABLE_APP_SANDBOX = YES;
				ENABLE_HARDENED_RUNTIME = YES;
				ENABLE_PREVIEWS = YES;
				GENERATE_INFOPLIST_FILE = YES;
				INFOPLIST_KEY_CFBundleDisplayName = "Fuji Recipe Studio";
				INFOPLIST_KEY_CFBundleName = "Fuji Recipe Studio";
				INFOPLIST_KEY_LSApplicationCategoryType = "public.app-category.photography";
				INFOPLIST_KEY_NSHumanReadableCopyright = "";
				INFOPLIST_KEY_NSPrincipalClass = NSApplication;
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/../Frameworks",
				);
				MARKETING_VERSION = 1.0;
				OTHER_LDFLAGS = (
					"$(inherited)",
					"-framework",
					CoreFoundation,
				);
				PRODUCT_BUNDLE_IDENTIFIER = {BUNDLE_ID};
				SWIFT_OBJC_BRIDGING_HEADER = "Config/FujiRecipeStudio-Bridging-Header.h";
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_STRICT_CONCURRENCY = complete;
"""

TESTS_COMMON = f"""
				BUNDLE_LOADER = "$(TEST_HOST)";
				CODE_SIGN_IDENTITY = "-";
				CODE_SIGN_STYLE = Manual;
				CURRENT_PROJECT_VERSION = 1;
				DEVELOPMENT_TEAM = "";
				GENERATE_INFOPLIST_FILE = YES;
				MACOSX_DEPLOYMENT_TARGET = 14.0;
				MARKETING_VERSION = 1.0;
				PRODUCT_BUNDLE_IDENTIFIER = {BUNDLE_ID}Tests;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_STRICT_CONCURRENCY = complete;
				TEST_HOST = "$(BUILT_PRODUCTS_DIR)/FujiRecipeStudio.app/Contents/MacOS/FujiRecipeStudio";
"""

UITESTS_COMMON = f"""
				CODE_SIGN_IDENTITY = "-";
				CODE_SIGN_STYLE = Manual;
				CURRENT_PROJECT_VERSION = 1;
				DEVELOPMENT_TEAM = "";
				GENERATE_INFOPLIST_FILE = YES;
				MACOSX_DEPLOYMENT_TARGET = 14.0;
				MARKETING_VERSION = 1.0;
				PRODUCT_BUNDLE_IDENTIFIER = {BUNDLE_ID}UITests;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_STRICT_CONCURRENCY = complete;
				TEST_TARGET_NAME = FujiRecipeStudio;
"""


def config(identifier: str, name: str, settings: str) -> str:
    return f"""		{identifier} = {{
			isa = XCBuildConfiguration;
			buildSettings = {{{settings}			}};
			name = {name};
		}};
"""


def config_list(identifier: str, debug: str, release: str) -> str:
    return f"""		{identifier} = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{debug},
				{release},
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
"""


pbx = f"""// !$*UTF8*$!
{{
	archiveVersion = 1;
	classes = {{
	}};
	objectVersion = 77;
	objects = {{

/* Begin PBXBuildFile section */
/* End PBXBuildFile section */

/* Begin PBXContainerItemProxy section */
		{IDS['tests_proxy']} /* PBXContainerItemProxy */ = {{
			isa = PBXContainerItemProxy;
			containerPortal = {IDS['project']} /* Project object */;
			proxyType = 1;
			remoteGlobalIDString = {IDS['app_target']};
			remoteInfo = FujiRecipeStudio;
		}};
		{IDS['uitests_proxy']} /* PBXContainerItemProxy */ = {{
			isa = PBXContainerItemProxy;
			containerPortal = {IDS['project']} /* Project object */;
			proxyType = 1;
			remoteGlobalIDString = {IDS['app_target']};
			remoteInfo = FujiRecipeStudio;
		}};
/* End PBXContainerItemProxy section */

/* Begin PBXFileReference section */
		{IDS['app_product']} /* FujiRecipeStudio.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = FujiRecipeStudio.app; sourceTree = BUILT_PRODUCTS_DIR; }};
		{IDS['tests_product']} /* FujiRecipeStudioTests.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = FujiRecipeStudioTests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};
		{IDS['uitests_product']} /* FujiRecipeStudioUITests.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = FujiRecipeStudioUITests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};
/* End PBXFileReference section */

/* Begin PBXFileSystemSynchronizedRootGroup section */
		{IDS['app_group']} /* FujiRecipeStudio */ = {{
			isa = PBXFileSystemSynchronizedRootGroup;
			path = FujiRecipeStudio;
			sourceTree = "<group>";
		}};
		{IDS['tests_group']} /* FujiRecipeStudioTests */ = {{
			isa = PBXFileSystemSynchronizedRootGroup;
			path = FujiRecipeStudioTests;
			sourceTree = "<group>";
		}};
		{IDS['uitests_group']} /* FujiRecipeStudioUITests */ = {{
			isa = PBXFileSystemSynchronizedRootGroup;
			path = FujiRecipeStudioUITests;
			sourceTree = "<group>";
		}};
/* End PBXFileSystemSynchronizedRootGroup section */

/* Begin PBXFrameworksBuildPhase section */
		{IDS['app_frameworks']} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{IDS['tests_frameworks']} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{IDS['uitests_frameworks']} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
		{IDS['main_group']} = {{
			isa = PBXGroup;
			children = (
				{IDS['app_group']} /* FujiRecipeStudio */,
				{IDS['tests_group']} /* FujiRecipeStudioTests */,
				{IDS['uitests_group']} /* FujiRecipeStudioUITests */,
				{IDS['products_group']} /* Products */,
			);
			sourceTree = "<group>";
		}};
		{IDS['products_group']} /* Products */ = {{
			isa = PBXGroup;
			children = (
				{IDS['app_product']} /* FujiRecipeStudio.app */,
				{IDS['tests_product']} /* FujiRecipeStudioTests.xctest */,
				{IDS['uitests_product']} /* FujiRecipeStudioUITests.xctest */,
			);
			name = Products;
			sourceTree = "<group>";
		}};
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
		{IDS['app_target']} /* FujiRecipeStudio */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {IDS['app_config_list']} /* Build configuration list for PBXNativeTarget "FujiRecipeStudio" */;
			buildPhases = (
				{IDS['app_sources']} /* Sources */,
				{IDS['app_frameworks']} /* Frameworks */,
				{IDS['app_sdk_phase']} /* Fujifilm SDK */,
				{IDS['app_resources']} /* Resources */,
			);
			buildRules = (
			);
			dependencies = (
			);
			fileSystemSynchronizedGroups = (
				{IDS['app_group']} /* FujiRecipeStudio */,
			);
			name = FujiRecipeStudio;
			packageProductDependencies = (
			);
			productName = FujiRecipeStudio;
			productReference = {IDS['app_product']} /* FujiRecipeStudio.app */;
			productType = "com.apple.product-type.application";
		}};
		{IDS['tests_target']} /* FujiRecipeStudioTests */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {IDS['tests_config_list']} /* Build configuration list for PBXNativeTarget "FujiRecipeStudioTests" */;
			buildPhases = (
				{IDS['tests_sources']} /* Sources */,
				{IDS['tests_frameworks']} /* Frameworks */,
				{IDS['tests_resources']} /* Resources */,
			);
			buildRules = (
			);
			dependencies = (
				{IDS['tests_dependency']} /* PBXTargetDependency */,
			);
			fileSystemSynchronizedGroups = (
				{IDS['tests_group']} /* FujiRecipeStudioTests */,
			);
			name = FujiRecipeStudioTests;
			packageProductDependencies = (
			);
			productName = FujiRecipeStudioTests;
			productReference = {IDS['tests_product']} /* FujiRecipeStudioTests.xctest */;
			productType = "com.apple.product-type.bundle.unit-test";
		}};
		{IDS['uitests_target']} /* FujiRecipeStudioUITests */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {IDS['uitests_config_list']} /* Build configuration list for PBXNativeTarget "FujiRecipeStudioUITests" */;
			buildPhases = (
				{IDS['uitests_sources']} /* Sources */,
				{IDS['uitests_frameworks']} /* Frameworks */,
				{IDS['uitests_resources']} /* Resources */,
			);
			buildRules = (
			);
			dependencies = (
				{IDS['uitests_dependency']} /* PBXTargetDependency */,
			);
			fileSystemSynchronizedGroups = (
				{IDS['uitests_group']} /* FujiRecipeStudioUITests */,
			);
			name = FujiRecipeStudioUITests;
			packageProductDependencies = (
			);
			productName = FujiRecipeStudioUITests;
			productReference = {IDS['uitests_product']} /* FujiRecipeStudioUITests.xctest */;
			productType = "com.apple.product-type.bundle.ui-testing";
		}};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
		{IDS['project']} /* Project object */ = {{
			isa = PBXProject;
			attributes = {{
				BuildIndependentTargetsInParallel = 1;
				LastSwiftUpdateCheck = 2600;
				LastUpgradeCheck = 2600;
				TargetAttributes = {{
					{IDS['app_target']} = {{
						CreatedOnToolsVersion = 26.0;
					}};
					{IDS['tests_target']} = {{
						CreatedOnToolsVersion = 26.0;
						TestTargetID = {IDS['app_target']};
					}};
					{IDS['uitests_target']} = {{
						CreatedOnToolsVersion = 26.0;
						TestTargetID = {IDS['app_target']};
					}};
				}};
			}};
			buildConfigurationList = {IDS['project_config_list']} /* Build configuration list for PBXProject "FujiRecipeStudio" */;
			developmentRegion = en;
			hasScannedForEncodings = 0;
			knownRegions = (
				en,
				vi,
				Base,
			);
			mainGroup = {IDS['main_group']};
			minimizedProjectReferenceProxies = 1;
			preferredProjectObjectVersion = 77;
			productRefGroup = {IDS['products_group']} /* Products */;
			projectDirPath = "";
			projectRoot = "";
			targets = (
				{IDS['app_target']} /* FujiRecipeStudio */,
				{IDS['tests_target']} /* FujiRecipeStudioTests */,
				{IDS['uitests_target']} /* FujiRecipeStudioUITests */,
			);
		}};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
		{IDS['app_resources']} /* Resources */ = {{
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{IDS['tests_resources']} /* Resources */ = {{
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{IDS['uitests_resources']} /* Resources */ = {{
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXResourcesBuildPhase section */

/* Begin PBXShellScriptBuildPhase section */
		{IDS['app_sdk_phase']} /* Fujifilm SDK */ = {{
			isa = PBXShellScriptBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			inputFileListPaths = (
			);
			inputPaths = (
				"$(SRCROOT)/scripts/fujifilm_sdk_build.sh",
			);
			name = "Fujifilm SDK";
			outputFileListPaths = (
			);
			outputPaths = (
				"$(TARGET_BUILD_DIR)/$(UNLOCALIZED_RESOURCES_FOLDER_PATH)/XAPI.bundle/Contents/Info.plist",
				"$(TARGET_BUILD_DIR)/$(UNLOCALIZED_RESOURCES_FOLDER_PATH)/FTLPTP.dylib",
				"$(TARGET_BUILD_DIR)/$(UNLOCALIZED_RESOURCES_FOLDER_PATH)/FTLPTPIP.dylib",
				"$(TARGET_BUILD_DIR)/$(UNLOCALIZED_RESOURCES_FOLDER_PATH)/XSDK.DAT",
			);
			runOnlyForDeploymentPostprocessing = 0;
			shellPath = /bin/sh;
			shellScript = "\\"$SRCROOT/scripts/fujifilm_sdk_build.sh\\"\\n";
		}};
/* End PBXShellScriptBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
		{IDS['app_sources']} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{IDS['tests_sources']} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{IDS['uitests_sources']} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXSourcesBuildPhase section */

/* Begin PBXTargetDependency section */
		{IDS['tests_dependency']} /* PBXTargetDependency */ = {{
			isa = PBXTargetDependency;
			target = {IDS['app_target']} /* FujiRecipeStudio */;
			targetProxy = {IDS['tests_proxy']} /* PBXContainerItemProxy */;
		}};
		{IDS['uitests_dependency']} /* PBXTargetDependency */ = {{
			isa = PBXTargetDependency;
			target = {IDS['app_target']} /* FujiRecipeStudio */;
			targetProxy = {IDS['uitests_proxy']} /* PBXContainerItemProxy */;
		}};
/* End PBXTargetDependency section */

/* Begin XCBuildConfiguration section */
{config(IDS['project_debug'], 'Debug', PROJECT_DEBUG)}{config(IDS['project_release'], 'Release', PROJECT_RELEASE)}{config(IDS['app_debug'], 'Debug', APP_COMMON)}{config(IDS['app_release'], 'Release', APP_COMMON)}{config(IDS['tests_debug'], 'Debug', TESTS_COMMON)}{config(IDS['tests_release'], 'Release', TESTS_COMMON)}{config(IDS['uitests_debug'], 'Debug', UITESTS_COMMON)}{config(IDS['uitests_release'], 'Release', UITESTS_COMMON)}/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
{config_list(IDS['project_config_list'], IDS['project_debug'], IDS['project_release'])}{config_list(IDS['app_config_list'], IDS['app_debug'], IDS['app_release'])}{config_list(IDS['tests_config_list'], IDS['tests_debug'], IDS['tests_release'])}{config_list(IDS['uitests_config_list'], IDS['uitests_debug'], IDS['uitests_release'])}/* End XCConfigurationList section */
	}};
	rootObject = {IDS['project']} /* Project object */;
}}
"""

project_dir = ROOT / f"{PROJECT_NAME}.xcodeproj"
project_dir.mkdir(exist_ok=True)
(project_dir / "project.pbxproj").write_text(pbx, encoding="utf-8")

# Scheme
scheme_dir = project_dir / "xcshareddata" / "xcschemes"
scheme_dir.mkdir(parents=True, exist_ok=True)

def buildable_ref(target_id: str, buildable_name: str, blueprint_name: str) -> str:
    return f"""<BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{target_id}"
               BuildableName = "{buildable_name}"
               BlueprintName = "{blueprint_name}"
               ReferencedContainer = "container:{PROJECT_NAME}.xcodeproj">
            </BuildableReference>"""

scheme = f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "2600"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            {buildable_ref(IDS['app_target'], 'FujiRecipeStudio.app', 'FujiRecipeStudio')}
         </BuildActionEntry>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "NO"
            buildForProfiling = "NO"
            buildForArchiving = "NO"
            buildForAnalyzing = "NO">
            {buildable_ref(IDS['tests_target'], 'FujiRecipeStudioTests.xctest', 'FujiRecipeStudioTests')}
         </BuildActionEntry>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "NO"
            buildForProfiling = "NO"
            buildForArchiving = "NO"
            buildForAnalyzing = "NO">
            {buildable_ref(IDS['uitests_target'], 'FujiRecipeStudioUITests.xctest', 'FujiRecipeStudioUITests')}
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES"
      shouldAutocreateTestPlan = "YES">
      <Testables>
         <TestableReference
            skipped = "NO">
            {buildable_ref(IDS['tests_target'], 'FujiRecipeStudioTests.xctest', 'FujiRecipeStudioTests')}
         </TestableReference>
         <TestableReference
            skipped = "NO">
            {buildable_ref(IDS['uitests_target'], 'FujiRecipeStudioUITests.xctest', 'FujiRecipeStudioUITests')}
         </TestableReference>
      </Testables>
      <MacroExpansion>
         {buildable_ref(IDS['app_target'], 'FujiRecipeStudio.app', 'FujiRecipeStudio')}
      </MacroExpansion>
   </TestAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         {buildable_ref(IDS['app_target'], 'FujiRecipeStudio.app', 'FujiRecipeStudio')}
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         {buildable_ref(IDS['app_target'], 'FujiRecipeStudio.app', 'FujiRecipeStudio')}
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction
      buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
"""
(scheme_dir / f"{PROJECT_NAME}.xcscheme").write_text(scheme, encoding="utf-8")
print(f"Generated {project_dir}")
