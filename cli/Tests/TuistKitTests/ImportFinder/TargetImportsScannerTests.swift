import FileSystem
import Foundation
import Path
import Testing
import TuistCore
import TuistSupport
import TuistTesting
import XcodeGraph
@testable import TuistInspectCommand
@testable import TuistKit

struct TargetImportsScannerTests {
    private let fileSystem = FileSystem()

    @Test func imports() async throws {
        // Given
        try await fileSystem.runInTemporaryDirectory(prefix: UUID().uuidString) { temporaryDirectory in
            let targetPath = temporaryDirectory.appending(components: "FirstTarget", "Sources")

            let targetFirstFile = targetPath.appending(component: "FirstFile.swift")
            let targetSecondFile = targetPath.appending(component: "SecondFile.swift")

            try await fileSystem.makeDirectory(at: targetPath)

            try await fileSystem.writeText(
                """
                import SecondTarget
                import A

                let a = 5
                """,
                at: targetFirstFile
            )

            try await fileSystem.writeText(
                """
                @testable import ThirdTarget

                func main() { }
                """,
                at: targetSecondFile
            )

            let target = Target.test(
                name: "FirstTarget",
                sources: [
                    SourceFile(path: targetFirstFile),
                    SourceFile(path: targetSecondFile),
                ]
            )

            // When
            let result = try await TargetImportsScanner()
                .imports(for: target)

            // Then
            #expect(result == ["SecondTarget", "ThirdTarget", "A"])
        }
    }

    @Test func imports_in_buildable_folder_sources() async throws {
        // Given
        try await fileSystem.runInTemporaryDirectory(prefix: UUID().uuidString) { temporaryDirectory in
            let targetPath = temporaryDirectory.appending(components: "FirstTarget", "Sources")

            let targetFirstFile = targetPath.appending(component: "FirstFile.swift")
            let targetSecondFile = targetPath.appending(component: "SecondFile.swift")

            try await fileSystem.makeDirectory(at: targetPath)

            try await fileSystem.writeText(
                """
                import SecondTarget
                import A

                let a = 5
                """,
                at: targetFirstFile
            )

            try await fileSystem.writeText(
                """
                @testable import ThirdTarget

                func main() { }
                """,
                at: targetSecondFile
            )

            let target = Target.test(
                name: "FirstTarget",
                buildableFolders: [
                    BuildableFolder(
                        path: "/Sources",
                        exceptions: [],
                        resolvedFiles: [
                            BuildableFolderFile(path: targetFirstFile, compilerFlags: nil),
                            BuildableFolderFile(path: targetSecondFile, compilerFlags: nil),
                        ]
                    ),
                ]
            )

            // When
            let result = try await TargetImportsScanner()
                .imports(for: target)

            // Then
            #expect(result == ["SecondTarget", "ThirdTarget", "A"])
        }
    }

    @Test func imports_when_filesAreAbsent() async throws {
        try await fileSystem.runInTemporaryDirectory(prefix: UUID().uuidString) { temporaryDirectory in
            // Given
            let sourcesPath = temporaryDirectory.appending(components: "Target", "Sources")
            let sourcePath = sourcesPath.appending(component: "Source.swift")
            let target = Target.test(
                name: "Target",
                sources: [
                    SourceFile(path: sourcePath),
                ]
            )

            // When
            let result = try await TargetImportsScanner()
                .imports(for: target)

            // Then
            #expect(result == [])
        }
    }

    @Test func targetImportsMap_runsTargetsConcurrently() async throws {
        // Given: 8 internal targets, each with a single source. The mock scanner
        // sleeps briefly per call and records how many calls were in flight at
        // peak. A serial loop tops out at 1; the new parallel loop must exceed 1.
        let projectPath = try AbsolutePath(validating: "/tmp/Project")
        let targets: [Target] = (0 ..< 8).map { i in Target.test(name: "T\(i)") }
        let project = Project.test(path: projectPath, targets: targets)
        let graph = Graph.test(projects: [projectPath: project], dependencies: [:])
        let graphTraverser = GraphTraverser(graph: graph)

        let scanner = ConcurrencyRecordingScanner()
        let subject = GraphImportsLinter(targetScanner: scanner)

        // When
        _ = try await subject.lint(
            graphTraverser: graphTraverser,
            inspectType: .implicit,
            ignoreTagsMatching: []
        )

        // Then
        let observed = await scanner.maxConcurrent
        #expect(observed > 1, "expected target scans to overlap, max concurrent was \(observed)")
    }

    @Test func imports_limitsConcurrentFileScans() async throws {
        // Given
        let sourceCodeReader = ConcurrentSourceCodeReader()
        let sources = try (0 ..< 20).map { index -> SourceFile in
            let path = try AbsolutePath(validating: "/Target/Sources/File\(index).swift")
            return SourceFile(path: path)
        }
        let target = Target.test(
            name: "FirstTarget",
            sources: sources
        )

        // When
        let result = try await TargetImportsScanner(
            maxConcurrentFileScans: 3,
            sourceCodeReader: sourceCodeReader.read(at:)
        )
        .imports(for: target)

        // Then
        #expect(result == ["SecondTarget"])
        #expect(await sourceCodeReader.maxConcurrentReads <= 3)
    }
}

private actor ConcurrencyRecordingScanner: TargetImportsScanning {
    private var active = 0
    private(set) var maxConcurrent = 0

    func imports(for _: XcodeGraph.Target, reachableModules _: Set<String>?) async throws -> Set<String> {
        active += 1
        maxConcurrent = max(maxConcurrent, active)
        defer { active -= 1 }
        try await Task.sleep(nanoseconds: 50_000_000) // 50ms
        return []
    }
}

private actor ConcurrentSourceCodeReader {
    private var activeReads = 0
    private(set) var maxConcurrentReads = 0

    func read(at _: AbsolutePath) async throws -> String? {
        activeReads += 1
        maxConcurrentReads = max(maxConcurrentReads, activeReads)
        defer { activeReads -= 1 }

        try await Task.sleep(nanoseconds: 10_000_000)
        return "import SecondTarget"
    }
}
