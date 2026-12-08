import ClaimsCore
import Foundation
import hCore
import hCoreUI

struct SingleItemModel: Equatable, Identifiable {
    static func == (lhs: SingleItemModel, rhs: SingleItemModel) -> Bool { lhs.id == rhs.id }
    let id: String
    let values: [SingleSelectValue]
    let multiselect: Bool
    let title: String

    var attributes: [ItemPickerAttribute] {
        var result: [ItemPickerAttribute] = []

        if !multiselect {
            result.append(.singleSelect)
        }

        return result
    }
}

struct SingleSelectValue: Hashable {
    let title: String
    let subtitle: String?
    let value: String
    let imageUrl: String?
    let isCustomSearchEntry: Bool

    init(title: String, subtitle: String?, value: String, imageUrl: String? = nil, isCustomSearchEntry: Bool = false) {
        self.title = title
        self.subtitle = subtitle
        self.value = value
        self.imageUrl = imageUrl
        self.isCustomSearchEntry = isCustomSearchEntry
    }

    var displayValue: SingleSelectValue {
        if isCustomSearchEntry {
            return SingleSelectValue(
                title: title,
                subtitle: L10n.claimChatCustomItemSubtitle,
                value: value,
                imageUrl: imageUrl,
                isCustomSearchEntry: isCustomSearchEntry
            )
        }
        return self
    }
}

struct FormFieldSearchModel: Equatable, Identifiable {
    let id: String
    let stepId: String
    let title: String
    let suggestedQuery: String?
    let modalTitle: String
    let modalSubtitle: String
}

public struct FormFieldSearchResult {
    let options: [ClaimIntentStepContentForm.ClaimIntentStepContentFormFieldOption]
    let suggestedQuery: String?

    public init(options: [ClaimIntentStepContentForm.ClaimIntentStepContentFormFieldOption], suggestedQuery: String?) {
        self.options = options
        self.suggestedQuery = suggestedQuery
    }
}

enum SubmitClaimChatMessageSender {
    case hedvig
    case member
}

public struct ClaimIntent: Sendable, Equatable {
    public static func == (lhs: ClaimIntent, rhs: ClaimIntent) -> Bool {
        lhs.id == rhs.id
    }

    let currentStep: ClaimIntentStep
    let id: String
    let isSkippable: Bool
    let isRegrettable: Bool
    let previousSteps: [ClaimIntent]
    let progress: Float
    let hint: String?
    let createdAt: Date?
    let displayName: String?
    let resumable: Bool

    public init(
        currentStep: ClaimIntentStep,
        id: String,
        isSkippable: Bool,
        isRegrettable: Bool,
        progress: Float,
        hint: String? = nil,
        createdAt: Date? = nil,
        displayName: String? = nil,
        resumable: Bool = false,
        previousSteps: [ClaimIntent] = []
    ) {
        self.currentStep = currentStep
        self.id = id
        self.isSkippable = isSkippable
        self.isRegrettable = isRegrettable
        self.progress = progress
        self.hint = hint
        self.createdAt = createdAt
        self.displayName = displayName
        self.resumable = resumable
        self.previousSteps = previousSteps
    }
}

public struct SourceMessage: Sendable {
    let id: String
    let text: String

    public init(id: String, text: String) {
        self.id = id
        self.text = text
    }
}

public struct ClaimIntentStep: Sendable {
    public let content: ClaimIntentStepContent
    public let id: String
    public let text: String?

    public init(
        content: ClaimIntentStepContent,
        id: String,
        text: String?
    ) {
        self.content = content
        self.id = id
        self.text = text
    }
}

public enum ClaimIntentStepContent: Sendable {
    case form(model: ClaimIntentStepContentForm)
    case task(model: ClaimIntentStepContentTask)
    case audioRecording(model: ClaimIntentStepContentAudioRecording)
    case fileUpload(model: ClaimIntentStepContentFileUpload)
    case summary(model: ClaimIntentStepContentSummary)
    case singleSelect(model: ClaimIntentStepContentSelect)
    case deflect(model: Deflection)
    case deflectMessage(model: ClaimIntentStepContentDeflectionMessage)
    case information(model: ClaimIntentStepContentInformation)
}

public struct ClaimIntentStepContentDeflectionMessage: Sendable {
    public let message: String

    public init(message: String) {
        self.message = message
    }
}

public struct ClaimIntentStepContentInformation: Sendable {
    public let notice: String
    public let buttonTitle: String

    public init(
        notice: String,
        buttonTitle: String
    ) {
        self.notice = notice
        self.buttonTitle = buttonTitle
    }
}

public enum ClaimIntentStepOutcome: Sendable, Hashable {
    case claim(model: ClaimIntentOutcomeClaim)
    case unknown
}

public struct ClaimIntentStepContentForm: Sendable {
    let fields: [ClaimIntentStepContentFormField]

    public init(fields: [ClaimIntentStepContentFormField]) {
        self.fields = fields
    }

    public struct ClaimIntentStepContentFormField: Sendable {
        let defaultValues: [String]
        let currentValues: [String]
        public let id: String
        let isRequired: Bool
        let maxValue: String?
        let minValue: String?
        let options: [ClaimIntentStepContentFormFieldOption]
        let suffix: String?
        let searchData: SearchData?
        let title: String
        let type: ClaimIntentStepContentFormFieldType

        public init(
            defaultValues: [String],
            id: String,
            isRequired: Bool,
            maxValue: String?,
            minValue: String?,
            options: [ClaimIntentStepContentFormFieldOption],
            suffix: String?,
            searchData: SearchData?,
            title: String,
            type: ClaimIntentStepContentFormFieldType,
            currentValues: [String] = []
        ) {
            self.defaultValues = defaultValues
            self.currentValues = currentValues
            self.id = id
            self.isRequired = isRequired
            self.maxValue = maxValue
            self.minValue = minValue
            self.options = options
            self.suffix = suffix
            self.searchData = searchData
            self.title = title
            self.type = type
        }

        /// The date the picker opens with: the saved value if present, otherwise today, clamped to min/max
        @MainActor
        func initialPickerDate(selectedValue: String?) -> Date {
            let date = selectedValue?.localDateToDate ?? Date()
            if let maxDate = maxValue?.localDateToDate, date > maxDate {
                return maxDate
            }
            if let minDate = minValue?.localDateToDate, date < minDate {
                return minDate
            }
            return date
        }
    }

    public struct SearchData: Sendable {
        let suggestedQuery: String?
        let modalTitle: String
        let modalSubtitle: String

        public init(suggestedQuery: String?, modalTitle: String, modalSubtitle: String) {
            self.suggestedQuery = suggestedQuery
            self.modalTitle = modalTitle
            self.modalSubtitle = modalSubtitle
        }
    }

    public struct ClaimIntentStepContentFormFieldOption: Sendable {
        let title: String
        let subtitle: String?
        let value: String
        let imageUrl: String?
        /// Outside the picker, where the picked option stands alone, display this instead of `title`.
        let selectedTitle: String?
        let isCustomSearchEntry: Bool

        /// The title to show once the option is picked and displayed on its own.
        var displayTitle: String {
            selectedTitle ?? title
        }

        public init(
            title: String,
            subtitle: String?,
            value: String,
            imageUrl: String? = nil,
            selectedTitle: String? = nil,
            isCustomSearchEntry: Bool = false
        ) {
            self.title = title
            self.subtitle = subtitle
            self.value = value
            self.imageUrl = imageUrl
            self.selectedTitle = selectedTitle
            self.isCustomSearchEntry = isCustomSearchEntry
        }
    }

    public enum ClaimIntentStepContentFormFieldType: Sendable {
        case text
        case date
        case number
        case phoneNumber
        case singleSelect
        case multiSelect
        case binary
        case search
    }
}

public struct ClaimIntentStepContentTask: Sendable, Equatable {
    let description: String
    let isCompleted: Bool

    public init(description: String, isCompleted: Bool) {
        self.description = description
        self.isCompleted = isCompleted
    }
}

public struct ClaimIntentStepContentAudioRecording: Sendable {
    let uploadURI: String
    let freeTextMinLength: Int
    let freeTextMaxLength: Int
    let currentAudioUrl: URL?
    let currentFreeText: String?

    public init(
        uploadURI: String,
        freeTextMinLength: Int,
        freeTextMaxLength: Int,
        currentAudioUrl: URL? = nil,
        currentFreeText: String? = nil
    ) {
        self.uploadURI = uploadURI
        self.freeTextMinLength = freeTextMinLength
        self.freeTextMaxLength = freeTextMaxLength
        self.currentAudioUrl = currentAudioUrl
        self.currentFreeText = currentFreeText
    }
}

public struct ClaimIntentStepContentFileUpload: Sendable {
    public let uploadURI: String
    public let currentFiles: [ClaimIntentStepContentFileUploadFile]

    public init(uploadURI: String, currentFiles: [ClaimIntentStepContentFileUploadFile] = []) {
        self.uploadURI = uploadURI
        self.currentFiles = currentFiles
    }
}

public struct ClaimIntentStepContentFileUploadFile: Sendable, Identifiable {
    public let id: String
    public let url: URL
    public let contentType: MimeType
    public let fileName: String

    public init(id: String, url: URL, contentType: MimeType, fileName: String) {
        self.id = id
        self.url = url
        self.contentType = contentType
        self.fileName = fileName
    }
}

public struct ClaimIntentStepContentSelect: Sendable {
    let defaultSelectedId: String?
    let currentSelectedId: String?
    let options: [ClaimIntentContentSelectOption]
    let style: ClaimIntentStepContentSelectStyle

    public enum ClaimIntentStepContentSelectStyle: Sendable {
        case pill
        case binary
    }

    public init(
        defaultSelectedId: String?,
        options: [ClaimIntentContentSelectOption],
        style: ClaimIntentStepContentSelectStyle,
        currentSelectedId: String? = nil
    ) {
        self.defaultSelectedId = defaultSelectedId
        self.currentSelectedId = currentSelectedId
        self.options = options
        self.style = style
    }
}

public struct ClaimIntentStepContentSummary: Sendable, Identifiable, Equatable {
    public static func == (lhs: ClaimIntentStepContentSummary, rhs: ClaimIntentStepContentSummary) -> Bool {
        lhs.id == rhs.id
    }

    public let id = UUID()
    let audioRecordings: [ClaimIntentStepContentSummaryAudioRecording]
    let fileUploads: [ClaimIntentStepContentSummaryFileUpload]
    let items: [ClaimIntentStepContentSummaryItem]
    let freeTexts: [String]
    let keyDetails: [ClaimIntentStepContentSummaryItem]
    let answers: [ClaimIntentStepContentSummaryAnswer]

    public init(
        audioRecordings: [ClaimIntentStepContentSummaryAudioRecording],
        fileUploads: [ClaimIntentStepContentSummaryFileUpload],
        items: [ClaimIntentStepContentSummaryItem],
        freeTexts: [String],
        keyDetails: [ClaimIntentStepContentSummaryItem] = [],
        answers: [ClaimIntentStepContentSummaryAnswer] = []
    ) {
        self.audioRecordings = audioRecordings
        self.fileUploads = fileUploads
        self.items = items
        self.freeTexts = freeTexts
        self.keyDetails = keyDetails
        self.answers = answers
    }

    public struct ClaimIntentStepContentSummaryAudioRecording: Sendable {
        let url: URL

        public init(url: URL) {
            self.url = url
        }
    }

    public struct ClaimIntentStepContentSummaryFileUpload: Sendable {
        let url: URL
        let contentType: MimeType
        let fileName: String

        public init(url: URL, contentType: MimeType, fileName: String) {
            self.url = url
            self.contentType = contentType
            self.fileName = fileName
        }
    }

    public struct ClaimIntentStepContentSummaryItem: Sendable {
        let title: String
        let value: String

        public init(title: String, value: String) {
            self.title = title
            self.value = value
        }
    }

    public struct ClaimIntentStepContentSummaryAnswer: Sendable, Identifiable {
        public let id = UUID()
        let title: String
        let value: Value

        public init(title: String, value: Value) {
            self.title = title
            self.value = value
        }

        public enum Value: Sendable {
            case text(String)
            case audio(url: URL, transcript: String?)
            case files([ClaimIntentStepContentSummaryFileUpload])
        }
    }
}

public struct Deflection: Codable, Sendable, Hashable, Identifiable {
    public let id: String
    let title: String?
    let content: InfoBlock
    let partners: [Partner]
    let infoText: String?
    let warningText: String?
    let questions: [DeflectQuestion]
    let linkOnlyPartners: [LinkOnlyPartner]
    public let buttonTitle: String

    public init(
        title: String?,
        content: InfoBlock,
        partners: [Partner],
        infoText: String?,
        warningText: String?,
        questions: [DeflectQuestion],
        linkOnlyPartners: [LinkOnlyPartner],
        buttonTitle: String,
    ) {
        self.id = UUID().uuidString
        self.title = title
        self.content = content
        self.partners = partners.filter({ $0.imageUrl != nil })
        self.linkOnlyPartners = linkOnlyPartners
        self.infoText = infoText
        self.warningText = warningText
        self.questions = questions
        self.buttonTitle = buttonTitle
    }

    public struct InfoBlock: Codable, Sendable, Hashable {
        let title: String
        let description: String

        public init(title: String, description: String) {
            self.title = title
            self.description = description
        }
    }

    var hasSupportView: Bool {
        linkOnlyPartners.isEmpty
    }
}

public struct ClaimIntentOutcomeClaim: Sendable, Hashable {
    let claimId: String
    let claim: ClaimModel

    public init(claimId: String, claim: ClaimModel) {
        self.claimId = claimId
        self.claim = claim
    }
}
