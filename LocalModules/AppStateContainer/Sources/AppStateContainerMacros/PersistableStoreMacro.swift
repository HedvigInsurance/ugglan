import SwiftCompilerPlugin
import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxMacros

public struct PersistableStoreMacro: ExtensionMacro {
    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        guard let classDecl = declaration.as(ClassDeclSyntax.self) else {
            context.diagnose(
                Diagnostic(node: Syntax(node), message: MacroDiagnostic.notAClass)
            )
            return []
        }

        let persisted = persistedProperties(in: classDecl, context: context)
        let accessModifier = accessLevelModifier(for: classDecl)
        let memberPrefix = accessModifier.isEmpty ? "" : "\(accessModifier) "

        let snapshotFields =
            persisted
            .map { "        var \($0.name): \($0.type)" }
            .joined(separator: "\n")
        let initArgs =
            persisted
            .map { "\($0.name): \($0.name)" }
            .joined(separator: ", ")
        let applyAssignments =
            persisted
            .map { "        \($0.name) = snapshot.\($0.name)" }
            .joined(separator: "\n")

        // Defining `init(from:)` drops the implicit memberwise init, so spell it out.
        let memberwiseParams =
            persisted
            .map { "\($0.name): \($0.type)" }
            .joined(separator: ", ")
        let memberwiseAssignments =
            persisted
            .map { "            self.\($0.name) = \($0.name)" }
            .joined(separator: "\n")
        // Each property decodes on its own and falls back to the restoring store's default when it has gone
        // stale, so one changed model no longer discards the whole snapshot. See `decodePersisted`.
        let decodeAssignments =
            persisted
            .map {
                "            \($0.name) = try container.decodePersisted("
                    + "\($0.type).self, forKey: .\($0.name), fallback: defaults.map(\\.\($0.name)))"
            }
            .joined(separator: "\n")
        let snapshotInits =
            persisted.isEmpty
            ? ""
            : """

                    init(\(memberwiseParams)) {
            \(memberwiseAssignments)
                    }
                    \(memberPrefix)init(from decoder: Decoder) throws {
                        let defaults = decoder.userInfo[.snapshotDefaults] as? Snapshot
                        let container = try decoder.container(keyedBy: CodingKeys.self)
            \(decodeAssignments)
                    }
            """

        let snapshotBody = persisted.isEmpty ? "" : "\n\(snapshotFields)\n\(snapshotInits)\n    "
        let snapshotInit = persisted.isEmpty ? "Snapshot()" : "Snapshot(\(initArgs))"
        let applyBody = persisted.isEmpty ? "" : "\n\(applyAssignments)\n    "

        let source: String = """
            extension \(type.trimmedDescription): PersistableAppStore {
                \(memberPrefix)struct Snapshot: Codable, Sendable {\(snapshotBody)}
                \(memberPrefix)var snapshot: Snapshot {
                    \(snapshotInit)
                }
                \(memberPrefix)func apply(snapshot: Snapshot) {\(applyBody)}
            }
            """

        return [try ExtensionDeclSyntax("\(raw: source)")]
    }

    private static func persistedProperties(
        in classDecl: ClassDeclSyntax,
        context: some MacroExpansionContext
    ) -> [(name: String, type: String)] {
        var result: [(name: String, type: String)] = []

        for member in classDecl.memberBlock.members {
            guard let variable = member.decl.as(VariableDeclSyntax.self) else { continue }

            // Persist stored `var` state only. `let`, `static`/`class`, and `lazy`
            // properties cannot be assigned back from a decoded snapshot, so skip them.
            guard variable.bindingSpecifier.tokenKind == .keyword(.var) else { continue }
            guard
                !hasModifier(variable, .static),
                !hasModifier(variable, .class),
                !hasModifier(variable, .lazy)
            else { continue }

            // `@Transient` opts a property out of persistence; `@Inject` marks a DI
            // service that is not Codable. Everything else is persisted by default.
            guard
                !hasAttribute(variable, named: "Transient"),
                !hasAttribute(variable, named: "Inject")
            else { continue }

            for binding in variable.bindings {
                // Computed properties have no stored value to snapshot.
                guard !isComputed(binding) else { continue }

                guard
                    let identifier = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text
                else { continue }

                guard let typeAnnotation = binding.typeAnnotation?.type.trimmedDescription else {
                    context.diagnose(
                        Diagnostic(
                            node: Syntax(binding),
                            message: MacroDiagnostic.missingExplicitType(name: identifier)
                        )
                    )
                    continue
                }

                result.append((name: identifier, type: typeAnnotation))
            }
        }

        return result
    }

    private static func hasAttribute(_ variable: VariableDeclSyntax, named name: String) -> Bool {
        variable.attributes.contains { element in
            guard let attribute = element.as(AttributeSyntax.self) else { return false }
            return attribute.attributeName.trimmedDescription == name
        }
    }

    private static func hasModifier(_ variable: VariableDeclSyntax, _ keyword: Keyword) -> Bool {
        variable.modifiers.contains { $0.name.tokenKind == .keyword(keyword) }
    }

    private static func isComputed(_ binding: PatternBindingSyntax) -> Bool {
        guard let accessorBlock = binding.accessorBlock else { return false }
        switch accessorBlock.accessors {
        case .getter:
            // `var x: Int { 5 }` — getter shorthand.
            return true
        case .accessors(let accessors):
            // A `get` accessor means computed; `willSet`/`didSet` only are still stored.
            return accessors.contains { $0.accessorSpecifier.tokenKind == .keyword(.get) }
        }
    }

    private static func accessLevelModifier(for classDecl: ClassDeclSyntax) -> String {
        for modifier in classDecl.modifiers {
            switch modifier.name.tokenKind {
            case .keyword(.public), .keyword(.open):
                return "public"
            case .keyword(.package):
                return "package"
            default:
                continue
            }
        }
        return ""
    }
}

public struct TransientMacro: PeerMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        []
    }
}

enum MacroDiagnostic: DiagnosticMessage {
    case notAClass
    case missingExplicitType(name: String)

    var severity: DiagnosticSeverity { .error }

    var message: String {
        switch self {
        case .notAClass:
            return "@PersistableStore can only be applied to a class"
        case .missingExplicitType(let name):
            return
                "@PersistableStore requires an explicit type annotation on '\(name)' (e.g. `var \(name): Bool = false`)"
        }
    }

    var diagnosticID: MessageID {
        switch self {
        case .notAClass:
            return MessageID(domain: "AppStateContainerMacros", id: "notAClass")
        case .missingExplicitType:
            return MessageID(domain: "AppStateContainerMacros", id: "missingExplicitType")
        }
    }
}

@main
struct AppStateContainerPlugin: CompilerPlugin {
    let providingMacros: [Macro.Type] = [
        PersistableStoreMacro.self,
        TransientMacro.self,
    ]
}
