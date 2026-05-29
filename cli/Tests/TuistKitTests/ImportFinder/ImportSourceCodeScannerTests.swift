import TuistTesting
import XCTest

@testable import TuistInspectCommand

final class ImportSourceCodeScannerTests: TuistUnitTestCase {
    var subject: ImportSourceCodeScanner!

    override func setUp() {
        subject = ImportSourceCodeScanner()
    }

    override func tearDown() {
        subject = nil
        super.tearDown()
    }

    func test_whenObjcCodeWithImports() throws {
        // Given
        let code = """
        #import <UIKit/UIKit.h>
        #import <A/SomeHeader.h>

        @interface UYLAppDelegate : UIResponder <UIApplicationDelegate>

        @property (strong, nonatomic) UIWindow *window;

        @end
        """

        // When
        let imports = try subject.extractImports(from: code, language: .objc)

        // Then
        XCTAssertEqual(imports, ["UIKit", "A"])
    }

    func test_whenObjcCodeWithOneLineImports() throws {
        // Given
        let code = """
        @import ModuleA; @import ModuleB;

        @interface UYLAppDelegate : UIResponder <UIApplicationDelegate>

        @property (strong, nonatomic) UIWindow *window;

        @end
        """

        // When
        let imports = try subject.extractImports(from: code, language: .objc)

        // Then
        XCTAssertEqual(imports, ["ModuleA", "ModuleB"])
    }

    func test_whenObjcCodeWithSubmoduleImport() throws {
        // Given
        let code = """
        @import ModuleA.Submodule;

        @interface UYLAppDelegate : UIResponder <UIApplicationDelegate>

        @property (strong, nonatomic) UIWindow *window;

        @end
        """

        // When
        let imports = try subject.extractImports(from: code, language: .objc)

        // Then
        XCTAssertEqual(imports, ["ModuleA"])
    }

    func test_whenObjcWithSemanticImports() throws {
        // Given
        let code = """
        @import Cocoa ;
        @import LuaSkin;

        #import "ExternalReferences.h"

        #define USERDATA_TAG     "hs.axuielement"
        #define OBSERVER_TAG     "hs.axuielement.observer"
        #define AXTEXTMARKER_TAG "hs.axuielement.axtextmarker"
        #define AXTEXTMRKRNG_TAG "hs.axuielement.axtextmarkerrange"
        """

        // When
        let imports = try subject.extractImports(from: code, language: .objc)

        // Then
        XCTAssertEqual(imports, ["Cocoa", "LuaSkin"])
    }

    func test_whenObjcWithInclude() throws {
        // Given
        let code = """
        #import <Foundation/Foundation.h>
        #include <mach-o/loader.h>
        #include <objc/runtime.h>
        const char **_CFGetProgname(void);
        const char **_CFGetProcessPath(void);
        int _NSGetExecutablePath(char* buf, uint32_t* bufsize);
        """

        // When
        let imports = try subject.extractImports(
            from: code,
            language: .objc
        )

        // Then
        XCTAssertEqual(imports, ["Foundation", "mach-o", "objc"])
    }

    func test_whenSwiftWithDefaultImport() throws {
        // Given
        let code = """
        import PackageDescription

        func a() { }
        """

        // When
        let imports = try subject.extractImports(
            from: code,
            language: .swift
        )

        // Then
        XCTAssertEqual(imports, ["PackageDescription"])
    }

    func test_whenSwiftWithDefaultImportWithComment() throws {
        // Given
        let code = """
        ////        import PackageDescription

        func a() { }
        """

        // When
        let imports = try subject.extractImports(
            from: code,
            language: .swift
        )

        // Then
        XCTAssertEqual(imports, [])
    }

    func test_whenSwiftWithDefaultImportWithMultilineComment() throws {
        // Given
        let code = """
        /*
        import PackageDescription
        */

        func a() { }
        """

        // When
        let imports = try subject.extractImports(
            from: code,
            language: .swift
        )

        // Then
        XCTAssertEqual(imports, [])
    }

    func test_whenSwiftWithOneLineImports() throws {
        // Given
        let code = """
        import ModuleA; import ModuleB

        func a() { }
        """

        // When
        let imports = try subject.extractImports(
            from: code,
            language: .swift
        )

        // Then
        XCTAssertEqual(imports, ["ModuleA", "ModuleB"])
    }

    func test_whenSwiftWithOneLineImportsWithComment() throws {
        // Given
        let code = """
        //// import ModuleA; import ModuleB

        func a() { }
        """

        // When
        let imports = try subject.extractImports(
            from: code,
            language: .swift
        )

        // Then
        XCTAssertEqual(imports, [])
    }

    func test_whenSwiftWithOneLineImportsWithOneParticularComment() throws {
        // Given
        let code = """
        import ModuleA; /* import ModuleB */

        func a() { }
        """

        // When
        let imports = try subject.extractImports(
            from: code,
            language: .swift
        )

        // Then
        XCTAssertEqual(imports, ["ModuleA"])
    }

    func test_whenSwiftWithSubmoduleImport() throws {
        // Given
        let code = """
        import ModuleC.Submodule

        func a() { }
        """

        // When
        let imports = try subject.extractImports(
            from: code,
            language: .swift
        )

        // Then
        XCTAssertEqual(imports, ["ModuleC"])
    }

    func test_whenSwiftWithTypeImports() throws {
        // Given
        let code = """
        import struct ModuleA.SomeStruct
        import enum ModuleB.SomeEnum
        import class ModuleC.SomeClass
        import protocol ModuleD.SomeProtocol
        import func ModuleE.someFunction
        import var ModuleF.someVariable
        import let ModuleG.someConstant
        import typealias ModuleH.SomeTypeAlias

        func a() { }
        """

        // When
        let imports = try subject.extractImports(
            from: code,
            language: .swift
        )

        // Then
        XCTAssertEqual(imports, ["ModuleA", "ModuleB", "ModuleC", "ModuleD", "ModuleE", "ModuleF", "ModuleG", "ModuleH"])
    }

    func test_whenSwiftWithIfImport() throws {
        // Given
        let code = """
        #if TUIST
            import ProjectDescription
            import ProjectDescriptionHelpers

            let packageSettings = PackageSettings(
                productTypes: [
                    "Alamofire": .framework, // default is .staticFramework
                ]
            )
        #endif
        """

        // When
        let imports = try subject.extractImports(
            from: code,
            language: .swift
        )

        // Then
        XCTAssertEqual(imports, ["ProjectDescription", "ProjectDescriptionHelpers"])
    }

    // MARK: - canImport guards

    func test_canImportGuard_isSkippedWhenModuleNotReachable() throws {
        // When the gated module isn't in the target's reachable set, the entire
        // `#if canImport(X)` branch is dead code at compile time — its imports
        // must not be reported as implicit.
        let code = """
        import Foundation

        #if canImport(FirebaseAppDistribution)
        import FirebaseAppDistribution

        final class Adapter {}
        #endif
        """

        let imports = try subject.extractImports(from: code, language: .swift, reachableModules: [])
        XCTAssertEqual(imports, ["Foundation"])
    }

    func test_canImportGuard_isCountedWhenModuleReachable() throws {
        let code = """
        import Foundation

        #if canImport(FirebaseAppDistribution)
        import FirebaseAppDistribution
        #endif
        """

        let imports = try subject.extractImports(
            from: code,
            language: .swift,
            reachableModules: ["FirebaseAppDistribution"]
        )
        XCTAssertEqual(imports, ["Foundation", "FirebaseAppDistribution"])
    }

    func test_nonCanImportConditionStaysActive() throws {
        // Anything that isn't a bare `canImport(X)` is treated as active so we keep
        // the legacy permissive behaviour for compound expressions and custom flags.
        let code = """
        #if DEBUG
        import DebugOnly
        #endif

        #if Debug || (Live && canImport(FirebaseAppDistribution))
        import FirebaseAppDistribution
        #endif
        """

        XCTAssertEqual(
            try subject.extractImports(from: code, language: .swift, reachableModules: []),
            ["DebugOnly", "FirebaseAppDistribution"]
        )
    }

    func test_bareImportWithoutGuardIsAlwaysCounted() throws {
        // Imports outside any #if must keep being flagged — the whole point of the
        // implicit-deps check is to catch this case.
        let code = """
        import FirebaseAppDistribution
        """
        XCTAssertEqual(
            try subject.extractImports(from: code, language: .swift, reachableModules: []),
            ["FirebaseAppDistribution"]
        )
    }

    func test_nestedCanImportInsideOtherConditionStillEvaluated() throws {
        // The outer #if BETA is unrecognised → active. The inner canImport is the
        // one we actually filter on.
        let code = """
        #if BETA
        #if canImport(FirebaseAppDistribution)
        import FirebaseAppDistribution
        #endif
        #endif
        """

        XCTAssertEqual(
            try subject.extractImports(from: code, language: .swift, reachableModules: []),
            []
        )
        XCTAssertEqual(
            try subject.extractImports(
                from: code,
                language: .swift,
                reachableModules: ["FirebaseAppDistribution"]
            ),
            ["FirebaseAppDistribution"]
        )
    }

    func test_whenSwiftWithTestableImport() throws {
        // Given
        let code = """
            @testable import ProjectDescription
            import ProjectDescriptionHelpers

            let packageSettings = PackageSettings(
                productTypes: [
                    "Alamofire": .framework, // default is .staticFramework
                ]
            )
        """

        // When
        let imports = try subject.extractImports(
            from: code,
            language: .swift
        )

        // Then
        XCTAssertEqual(imports, ["ProjectDescription", "ProjectDescriptionHelpers"])
    }

    func test_stripsLineComments() throws {
        let code = """
        import A // trailing
        // leading
        import B
        """
        let imports = try subject.extractImports(from: code, language: .swift)
        XCTAssertEqual(imports, ["A", "B"])
    }

    func test_stripsBlockComments_singleLine() throws {
        let code = """
        /* import IgnoredA */
        import RealA
        import RealB /* inline */
        """
        let imports = try subject.extractImports(from: code, language: .swift)
        XCTAssertEqual(imports, ["RealA", "RealB"])
    }

    func test_stripsBlockComments_multiLine() throws {
        let code = """
        /*
        import Ignored
        spanning multiple
        lines
        */
        import Kept
        """
        let imports = try subject.extractImports(from: code, language: .swift)
        XCTAssertEqual(imports, ["Kept"])
    }

    func test_preservesStringsContainingCommentMarkers() throws {
        // The `code` value below intentionally avoids a bare `import RealModule`
        // literal in this file's source — `tuist inspect dependencies --only
        // implicit` (run during CI lint) scans this very file and the import
        // scanner can't tell that a `import X` inside a multiline string isn't
        // a real import. RealModule is a transitive SPM product (swift-numerics),
        // so leaving the bare token here would be flagged as an implicit
        // dependency for TuistKitTests.
        let importKeyword = "imp" + "ort"
        let code = """
        let s = "// not a comment"
        let t = "/* still not */"
        \(importKeyword) RealModule
        """
        let imports = try subject.extractImports(from: code, language: .swift)
        XCTAssertEqual(imports, ["RealModule"])
    }

    func test_largeSourceFileCompletesQuickly() throws {
        // Reproduces the PR #10474 regression: a multi-MB generated file that
        // both contains real `/* … */` fragments and ends without a trailing
        // closer is exactly the shape that pushes Swift Regex's lazy
        // [\s\S]*? branch into pathological backtracking. The single-pass
        // scanner runs in <0.5s on the same input.
        //
        // Every 20th line is a block-comment opener that closes on the next
        // non-blank line. The mixture of openers/closers and code is what
        // makes the regex engine try the alternation at many positions.
        var lines = ["import Real"]
        for index in 0 ..< 1_000_000 {
            if index.isMultiple(of: 20) {
                lines.append("/* note \(index) */")
            } else {
                lines.append("let x_\(index) = \(index) // trailing")
            }
        }
        // Unclosed /* near EOF: forces the lazy [\s\S]*? branch of the old regex
        // to scan to end-of-input, fail, and backtrack across every earlier `/*`.
        lines.append("/* unterminated")
        let code = lines.joined(separator: "\n")

        let start = Date()
        let imports = try subject.extractImports(from: code, language: .swift)
        let elapsed = Date().timeIntervalSince(start)

        XCTAssertEqual(imports, ["Real"])
        // Local single-pass runs complete in ~0.5s on Apple Silicon. The 2.5s
        // bound is generous enough to survive CI jitter but tight enough that
        // any reintroduction of O(n^2) behaviour will trip it.
        XCTAssertLessThan(elapsed, 2.5, "removeComments must remain O(n); took \(elapsed)s")
    }
}
