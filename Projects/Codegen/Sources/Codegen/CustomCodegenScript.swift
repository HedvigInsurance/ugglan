import ApolloCodegenLib
import ArgumentParser
import Foundation

let sourceRootURL: URL? = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()

let endpoint = (name: "octopus", url: URL(string: "https://apollo-router.dev.hedvigit.com/")!)

/// The committed schema the code is generated from; refreshed from the dev endpoint with `--update-schema`
let schemaURL = sourceRootURL!
    .appendingPathComponent("hGraphQL")
    .appendingPathComponent("GraphQL")
    .appendingPathComponent("schema.graphqls")

func findAllGraphQLFolders(basePath: String = sourceRootURL?.path ?? "") -> [URL] {
    guard let dirs = try? FileManager.default.contentsOfDirectory(atPath: basePath) else { return [] }
    let nestedDirs = dirs.compactMap {
        URL(string: basePath + "/" + $0)?
            .appendingPathComponent("Sources")
            .appendingPathComponent("Derived")
            .appendingPathComponent("GraphQL")
    }
    return nestedDirs
}

@main
struct CustomCodegenScript: AsyncParsableCommand {
    @Flag(help: "Download the latest schema from the dev endpoint before generating")
    var updateSchema = false

    func run() async throws {
        if updateSchema {
            try await downloadSchema()
        }
        await cleanDerivedData()
        let url = sourceRootURL!
            .appendingPathComponent("hGraphQL")
            .appendingPathComponent("GraphQL")
            .appendingPathComponent(endpoint.name.capitalized)
        try await buildSchema(sourceUrl: url)
    }

    func downloadSchema() async throws {
        let downloadConfiguration = ApolloSchemaDownloadConfiguration(
            using: .introspection(endpointURL: endpoint.url),
            outputPath: schemaURL.path
        )

        try await ApolloSchemaDownloader.fetch(configuration: downloadConfiguration)
        print("succeeded to download schema")
    }

    func cleanDerivedData() async {
        for sourceUrl in findAllGraphQLFolders() {
            let url = sourceUrl.path
            try? await ApolloFileManager.default.deleteDirectory(atPath: url)
        }
    }

    func buildSchema(sourceUrl: URL) async throws {
        let baseFolderUrl =
            sourceUrl
            .appendingPathComponent("../")
            .appendingPathComponent("../")
            .appendingPathComponent("Sources")
            .appendingPathComponent("Derived")
            .appendingPathComponent("GraphQL")

        let folderUrl =
            baseFolderUrl
            .appendingPathComponent(endpoint.name.capitalized)

        try await ApolloFileManager.default.deleteDirectory(atPath: folderUrl.path)
        try await ApolloFileManager.default.createDirectoryIfNeeded(atPath: baseFolderUrl.path)
        try await ApolloFileManager.default.createDirectoryIfNeeded(atPath: folderUrl.path)

        var operationSearchPaths = [String]()
        let content = try FileManager.default.contentsOfDirectory(at: sourceUrl, includingPropertiesForKeys: nil)
        operationSearchPaths.append(sourceUrl.appendingPathComponent("*.graphql").path)
        for item in content {
            if await ApolloFileManager.default.doesDirectoryExist(atPath: item.path) {
                operationSearchPaths.append(item.appendingPathComponent("*.graphql").path)
            }
        }
        let moduleType: ApolloCodegenConfiguration.SchemaTypesFileOutput.ModuleType = .embeddedInTarget(
            name: "\(endpoint.name.capitalized)GraphQL",
            accessModifier: .public
        )
        let codegenOptions = ApolloCodegenConfiguration(
            schemaNamespace: "\(endpoint.name.capitalized)GraphQL",
            input: ApolloCodegenConfiguration.FileInput(
                schemaPath: schemaURL.path,
                operationSearchPaths: operationSearchPaths
            ),
            output: ApolloCodegenConfiguration.FileOutput(
                schemaTypes: .init(path: folderUrl.path, moduleType: moduleType)
            )
        )
        try await ApolloCodegen.build(with: codegenOptions)
        print("succeeded to build schema")
    }
}

extension Sequence {
    func forEachAsync(
        _ operation: (Element) async -> Void
    ) async {
        for element in self {
            await operation(element)
        }
    }

    func forEachAsync(
        _ operation: (Element) async throws -> Void
    ) async rethrows {
        for element in self {
            try await operation(element)
        }
    }
}
