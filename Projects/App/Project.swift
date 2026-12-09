import Foundation
import ProjectDescription
import ProjectDescriptionHelpers

let sdkFrameworks: [TargetDependency] = [
    .sdk(name: "SwiftUI", type: .framework, status: .optional),
    .sdk(name: "SceneKit", type: .framework),
    .sdk(name: "AdSupport", type: .framework),
]

let ugglanConfigurations: [Configuration] = [
    .debug(
        name: "Debug",
        settings: [
            "SWIFT_VERSION": swiftVersion,
            "CODE_SIGN_STYLE": "automatic",
            "OTHER_SWIFT_FLAGS": "$(inherited) -DPRESENTATION_DEBUGGER",
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "DEBUG",
        ],
        xcconfig: .relativeToRoot("Configurations/iOS/iOS-Application.xcconfig")
    ),
    .release(
        name: "Release",
        settings: [
            "SWIFT_VERSION": swiftVersion,
            "CODE_SIGN_STYLE": "automatic",
            "OTHER_SWIFT_FLAGS": "$(inherited) -DPRESENTATION_DEBUGGER",
        ],
        xcconfig: .relativeToRoot("Configurations/iOS/iOS-Application.xcconfig")
    ),
]

let hedvigConfigurations: [Configuration] = [
    .debug(
        name: "Debug",
        settings: [
            "SWIFT_VERSION": swiftVersion,
            "CODE_SIGN_STYLE": "automatic",
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "DEBUG",
        ],
        xcconfig: .relativeToRoot("Configurations/iOS/iOS-Application.xcconfig")
    ),
    .release(
        name: "Release",
        settings: [
            "SWIFT_VERSION": swiftVersion,
            "CODE_SIGN_STYLE": "automatic",
        ],
        xcconfig: .relativeToRoot("Configurations/iOS/iOS-Application.xcconfig")
    ),
]

let testsConfigurations: [Configuration] = [
    .debug(
        name: "Debug",
        settings: [
            "SWIFT_VERSION": swiftVersion,
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "DEBUG APP_VARIANT_STAGING",
        ],
        xcconfig: .relativeToRoot("Configurations/iOS/iOS-Base.xcconfig")
    ),
    .release(
        name: "Release",
        settings: [
            "SWIFT_VERSION": swiftVersion,
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "APP_VARIANT_STAGING",
        ],
        xcconfig: .relativeToRoot("Configurations/iOS/iOS-Base.xcconfig")
    ),
]

let notificationConfiguration: [Configuration] = [
    .debug(
        name: "Debug",
        settings: [
            "SWIFT_VERSION": swiftVersion,
            "OTHER_SWIFT_FLAGS": "$(inherited) -DPRESENTATION_DEBUGGER",
            "CODE_SIGN_STYLE": "automatic",
            "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "DEBUG",
        ],
        xcconfig: .relativeToRoot("Configurations/iOS/iOS-Application.xcconfig")
    ),
    .release(
        name: "Release",
        settings: [
            "SWIFT_VERSION": swiftVersion,
            "OTHER_SWIFT_FLAGS": "$(inherited) -DPRESENTATION_DEBUGGER",
            "CODE_SIGN_STYLE": "automatic",
        ],
        xcconfig: .relativeToRoot("Configurations/iOS/iOS-Application.xcconfig")

    ),
]

let appDependencies: [TargetDependency] = [
    [
        .project(target: "hCore", path: .relativeToRoot("Projects/hCore")),
        .project(target: "hCoreUI", path: .relativeToRoot("Projects/hCoreUI")),
        .project(target: "hGraphQL", path: .relativeToRoot("Projects/hGraphQL")),
        .project(target: "Forever", path: .relativeToRoot("Projects/Forever")),
        .project(target: "ContractsCore", path: .relativeToRoot("Projects/ContractsCore")),
        .project(target: "ContractsUI", path: .relativeToRoot("Projects/ContractsUI")),
        .project(target: "HomeCore", path: .relativeToRoot("Projects/HomeCore")),
        .project(target: "HomeUI", path: .relativeToRoot("Projects/HomeUI")),
        .project(target: "ClaimsCore", path: .relativeToRoot("Projects/ClaimsCore")),
        .project(target: "ClaimsUI", path: .relativeToRoot("Projects/ClaimsUI")),
        .project(target: "SubmitClaimChat", path: .relativeToRoot("Projects/SubmitClaimChat")),
        .project(target: "ChatCore", path: .relativeToRoot("Projects/ChatCore")),
        .project(target: "ChatUI", path: .relativeToRoot("Projects/ChatUI")),
        .project(target: "Market", path: .relativeToRoot("Projects/Market")),
        .project(target: "PaymentCore", path: .relativeToRoot("Projects/PaymentCore")),
        .project(target: "PaymentUI", path: .relativeToRoot("Projects/PaymentUI")),
        .project(target: "TravelCertificateCore", path: .relativeToRoot("Projects/TravelCertificateCore")),
        .project(target: "TravelCertificateUI", path: .relativeToRoot("Projects/TravelCertificateUI")),
        .project(target: "TerminateContractsCore", path: .relativeToRoot("Projects/TerminateContractsCore")),
        .project(target: "TerminateContractsUI", path: .relativeToRoot("Projects/TerminateContractsUI")),
        .project(target: "MoveFlowCore", path: .relativeToRoot("Projects/MoveFlowCore")),
        .project(target: "MoveFlowUI", path: .relativeToRoot("Projects/MoveFlowUI")),
        .project(target: "ProfileCore", path: .relativeToRoot("Projects/ProfileCore")),
        .project(target: "ProfileUI", path: .relativeToRoot("Projects/ProfileUI")),
        .project(target: "AuthenticationCore", path: .relativeToRoot("Projects/AuthenticationCore")),
        .project(target: "AuthenticationUI", path: .relativeToRoot("Projects/AuthenticationUI")),
        .project(target: "EditStakeholdersCore", path: .relativeToRoot("Projects/EditStakeholdersCore")),
        .project(target: "EditStakeholdersUI", path: .relativeToRoot("Projects/EditStakeholdersUI")),
        .project(target: "ChangeTierCore", path: .relativeToRoot("Projects/ChangeTierCore")),
        .project(target: "ChangeTierUI", path: .relativeToRoot("Projects/ChangeTierUI")),
        .project(target: "ChangeMileageCore", path: .relativeToRoot("Projects/ChangeMileageCore")),
        .project(target: "ChangeMileageUI", path: .relativeToRoot("Projects/ChangeMileageUI")),
        .project(target: "AddonsCore", path: .relativeToRoot("Projects/AddonsCore")),
        .project(target: "AddonsUI", path: .relativeToRoot("Projects/AddonsUI")),
        .project(target: "CrossSellCore", path: .relativeToRoot("Projects/CrossSellCore")),
        .project(target: "YearInReviewCore", path: .relativeToRoot("Projects/YearInReviewCore")),
        .project(target: "YearInReviewUI", path: .relativeToRoot("Projects/YearInReviewUI")),
        .project(target: "CrossSellUI", path: .relativeToRoot("Projects/CrossSellUI")),
        .project(target: "Onboarding", path: .relativeToRoot("Projects/Onboarding")),
        .project(target: "CampaignCore", path: .relativeToRoot("Projects/CampaignCore")),
        .project(target: "CampaignUI", path: .relativeToRoot("Projects/CampaignUI")),
        .project(target: "CoreDependencies", path: .relativeToRoot("Dependencies/CoreDependencies")),
        .project(target: "AppDependencies", path: .relativeToRoot("Dependencies/AppDependencies")),
    ],
    sdkFrameworks,
]
.flatMap { $0 }

let devAppDependencies: [TargetDependency] = {
    var dependencies = appDependencies
    dependencies.append(.target(name: "NotificationService"))
    return dependencies
}()

let prodAppDependencies: [TargetDependency] = {
    var dependencies = appDependencies
    dependencies.append(.target(name: "NotificationServiceProd"))
    return dependencies
}()

let targetScripts: [TargetScript] = [
    .post(
        path: "../../scripts/post-build-action.sh",
        arguments: [],
        name: "Clean frameworks",
        basedOnDependencyAnalysis: false
    )
]

let project = Project(
    name: "Ugglan",
    organizationName: "Hedvig",
    options: .options(
        automaticSchemesOptions: .disabled,
        disableBundleAccessors: true,
        disableSynthesizedResourceAccessors: true
    ),
    packages: [],
    targets: [
        Target.target(
            name: "Ugglan",
            destinations: .iOS,
            product: .app,
            bundleId: "com.hedvigForsakring.test.app",
            deploymentTargets: .iOS("17.0"),
            infoPlist: "Config/Test/Info.plist",
            resources: [
                "Resources/**",
                "Config/Test/Resources/**",
                "Config/PrivacyInfo.xcprivacy",
                "Config/Test/GoogleService-Info.plist",
            ],
            buildableFolders: ["Sources"],
            entitlements: "Config/Test/Ugglan.entitlements",
            scripts: targetScripts,
            dependencies: devAppDependencies,
            settings: .settings(configurations: ugglanConfigurations, defaultSettings: .app)
        ),
        Target.target(
            name: "AppTests",
            destinations: .iOS,
            product: .unitTests,
            bundleId: "com.hedvig.AppTests",
            deploymentTargets: .iOS("17.0"),
            infoPlist: nil,
            resources: [],
            // A folder, so a new test file needs no regeneration; UITests belongs to AppUITests
            buildableFolders: [.folder("Tests", exceptions: [.exception(excluded: ["UITests"])])],
            scripts: [],
            dependencies: [
                [
                    .target(name: "Ugglan"),
                    .project(
                        target: "TestDependencies",
                        path: .relativeToRoot("Dependencies/TestDependencies")
                    ),
                ]
            ]
            .flatMap { $0 },
            settings: .settings(
                // HedvigShared is a static archive already linked into AppDependencies, which the host app loads.
                // Autolinking it here too would put a second Kotlin runtime in the process and crash the test host.
                base: SettingsDictionary.generatedInfoPlist.merging([
                    "OTHER_SWIFT_FLAGS": "$(inherited) -Xfrontend -disable-autolink-framework -Xfrontend HedvigShared",
                    "OTHER_LDFLAGS": "$(inherited) -framework AppDependencies",
                ]) { _, new in new },
                configurations: testsConfigurations
            )
        ),
        Target.target(
            name: "AppUITests",
            destinations: .iOS,
            product: .uiTests,
            bundleId: "com.hedvig.AppUITests",
            deploymentTargets: .iOS("17.0"),
            infoPlist: nil,
            sources: .sourceFilesList(globs: [.glob("Tests/UITests/**")]),
            resources: [],
            scripts: [],
            dependencies: [
                .target(name: "Ugglan")
            ],
            settings: .settings(base: .generatedInfoPlist, configurations: testsConfigurations)
        ),
        Target.target(
            name: "Hedvig",
            destinations: .iOS,
            product: .app,
            bundleId: "com.hedvig.app",
            deploymentTargets: .iOS("17.0"),
            infoPlist: "Config/Production/Info.plist",
            resources: [
                "Resources/**",
                .glob(
                    pattern: "Config/Production/Resources/**",
                    excluding: ["Config/Production/Resources/AppIcon.icon/**"]
                ),
                "Config/PrivacyInfo.xcprivacy",
                "Config/Production/GoogleService-Info.plist",
            ],
            buildableFolders: ["Sources"],
            entitlements: "Config/Production/Hedvig.entitlements",
            scripts: targetScripts,
            dependencies: prodAppDependencies,
            settings: .settings(configurations: hedvigConfigurations, defaultSettings: .app)
        ),
        Target.target(
            name: "NotificationService",
            destinations: .iOS,
            product: .appExtension,
            bundleId: "com.hedvigForsakring.test.app.NotificationService",
            deploymentTargets: .iOS("17.0"),
            infoPlist: "../../Projects/NotificationService/Info.plist",
            sources: "../NotificationService/**",
            resources: ["Config/PrivacyInfo.xcprivacy"],
            entitlements: "../NotificationService/Config/Dev/NotificationService.entitlements",
            dependencies: [],
            settings: .settings(configurations: notificationConfiguration)
        ),
        Target.target(
            name: "NotificationServiceProd",
            destinations: .iOS,
            product: .appExtension,
            bundleId: "com.hedvig.app.NotificationService",
            deploymentTargets: .iOS("17.0"),
            infoPlist: "../../Projects/NotificationService/Info.plist",
            sources: "../NotificationService/**",
            resources: ["Config/PrivacyInfo.xcprivacy"],
            entitlements: "../NotificationService/Config/Prod/NotificationService.entitlements",
            dependencies: [],
            settings: .settings(configurations: notificationConfiguration)
        ),
    ],
    schemes: [
        Scheme.scheme(
            name: "Ugglan",
            shared: true,
            buildAction: BuildAction.buildAction(
                targets: ["Ugglan"],
                preActions: [.graphQLCodegen(target: "Ugglan")]
            ),
            testAction: .targets(
                [
                    TestableTarget.testableTarget(
                        target: TargetReference(stringLiteral: "AppTests"),
                        parallelization: .enabled
                    )
                ],
                arguments: Arguments.arguments(
                    environmentVariables: [
                        "SNAPSHOT_ARTIFACTS": EnvironmentVariable.environmentVariable(
                            value: "/tmp/__SnapshotFailures__",
                            isEnabled: true
                        )
                    ],
                    launchArguments: [
                        .launchArgument(name: "-UIPreferredContentSizeCategoryName", isEnabled: true),
                        .launchArgument(name: "-UICTContentSizeCategoryM", isEnabled: true),
                    ]
                )
            ),
            runAction: .runAction(executable: "Ugglan")
        ),
        Scheme.scheme(
            name: "Hedvig",
            shared: true,
            buildAction: BuildAction.buildAction(
                targets: ["Hedvig"],
                preActions: [.graphQLCodegen(target: "Hedvig")]
            ),
            runAction: .runAction(executable: "Hedvig")
        ),
    ],
    additionalFiles: []
)
