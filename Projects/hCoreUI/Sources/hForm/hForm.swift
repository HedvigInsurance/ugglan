import Combine
import SwiftUI
@_spi(Advanced) import SwiftUIIntrospect
import hCore

public struct hForm<Content: View>: View, KeyboardReadable {
    @Environment(\.hFormBottomAttachedView) var bottomAttachedView
    @Environment(\.hFormAlwaysVisibleBottomAttachedView) var hFormAlwaysVisibleBottomAttachedView
    @Environment(\.hFormAlwaysVisibleBottomBackground) var alwaysVisibleBottomBackground
    @Environment(\.hFormTitle) var hFormTitle
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @Environment(\.hFormContentPosition) var contentPosition
    @Environment(\.hEnableScrollBounce) var hEnableScrollBounce
    @Environment(\.hFormBottomBackgroundStyle) var bottomBackgroundStyle
    @Environment(\.hFormIgnoreBottomPadding) var hFormIgnoreBottomPadding
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.verticalSizeClass) var verticalSizeClass
    @State fileprivate var vm = hUpdatedFormViewModel()
    @Namespace var animationNamespace
    var content: Content

    public init(
        @ViewBuilder _ builder: () -> Content
    ) {
        content = builder()
    }

    public var body: some View {
        ZStack {
            VStack(spacing: 0) {
                scrollView
                if verticalSizeClass == .regular {
                    getAlwaysVisibleBottomView
                        .matchedGeometryEffect(id: "bottom", in: animationNamespace)
                        // Only measured here: in compact size class it is inside the scroll view content.
                        .onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
                            vm.alwaysVisibleBottomViewHeight = height
                        }
                }
            }
            .frame(maxWidth: .infinity)
            .frame(maxHeight: .infinity)
            .background {
                GeometryReader { geometry in
                    Group {
                        switch bottomBackgroundStyle {
                        case let .gradient(from, to):
                            LinearGradient(
                                colors: [
                                    from.colorFor(colorScheme, .base).color,
                                    from.colorFor(colorScheme, .base).color,
                                    to.colorFor(colorScheme, .base).color,
                                    to.colorFor(colorScheme, .base).color,
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        case .aiPoweredGradient:
                            hCoreUIAssets.submitClaimBg.view
                                .resizable()
                                .scaledToFill()
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        case .transparent:
                            Color.clear
                        case .default:
                            if #available(iOS 26.0, *), contentPosition == .compact {
                                Color.clear
                            } else {
                                hBackgroundColor.primary
                            }
                        }
                    }
                    .ignoresSafeArea()
                    .onAppear {
                        vm.viewHeight = geometry.size.height
                    }
                    .onChange(of: geometry.size) { _, value in
                        vm.viewHeight = value.height
                    }
                }
            }
            .ignoresSafeArea(.keyboard, edges: vm.ignoreKeyboard ? .bottom : [])
        }
        .task {
            vm.scrollBounces = hEnableScrollBounce
        }
        .onChange(of: verticalSizeClass, initial: true) { _, value in
            vm.isVerticalSizeClassRegular = value == .regular
        }
        .hFieldFocusScope()
    }

    private var scrollView: some View {
        GeometryReader { geometry in
            ScrollViewReader { proxy in
                ScrollView {
                    centerContent
                        .frame(minHeight: contentPosition == .compact ? nil : geometry.size.height)
                        .frame(maxWidth: .infinity)
                        .frame(maxHeight: .infinity)
                        .background {
                            GeometryReader { geometry in
                                Group {
                                    if #available(iOS 26.0, *), contentPosition == .compact {
                                        Color.clear
                                    } else if case .aiPoweredGradient = bottomBackgroundStyle {
                                        Color.clear
                                    } else if case .transparent = bottomBackgroundStyle {
                                        Color.clear
                                    } else {
                                        hBackgroundColor.primary
                                    }
                                }
                                .onAppear {
                                    vm.scrollViewHeight = geometry.size.height
                                }
                                .onChange(of: geometry.size) { _, value in
                                    vm.scrollViewHeight = value.height
                                }
                            }
                        }
                }
                .frame(maxWidth: .infinity)
                .frame(maxHeight: .infinity)
                .introspect(.scrollView, on: .iOS(.v17...)) { [vm] scrollView in
                    if scrollView != vm.scrollView {
                        vm.scrollView = scrollView
                        vm.keyboardCancellable =
                            keyboardPublisher
                            .throttle(for: .milliseconds(200), scheduler: DispatchQueue.main, latest: true)
                            .sink { _ in
                            } receiveValue: { [weak vm] keyboardHeight in
                                guard let vm else { return }
                                // Only react to the keyboard when nothing is presented over the form,
                                // or when the presented controller is a search or alert controller.
                                let presented = vm.vc?.presentedViewController
                                let handlesKeyboard =
                                    presented == nil || presented is UISearchController
                                    || presented is UIAlertController
                                vm.ignoreKeyboard = !handlesKeyboard
                            }
                    }
                }
                .introspect(.viewController, on: .iOS(.v17...)) { [vm] vc in
                    vm.vc = vc
                }
                .environment(\.hFormScrollProxy, proxy)
            }
        }
    }

    private var centerContent: some View {
        VStack(spacing: 0) {
            switch contentPosition {
            case .top:
                formTitle
                    .layoutPriority(3)
                content
                    .layoutPriority(2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                    .layoutPriority(bottomAttachedView == nil ? 2 : 1)
                getBottomAttachedView
                    .layoutPriority(2)
            case .center:
                formTitle
                Spacer(minLength: 0)
                content
                Spacer(minLength: 0)
                getBottomAttachedView
            case .bottom:
                formTitle
                Spacer()
                content
                getBottomAttachedView
            case .compact:
                formTitle
                content
                getBottomAttachedView
            }
            if verticalSizeClass == .compact {
                getAlwaysVisibleBottomView
                    .matchedGeometryEffect(id: "bottom", in: animationNamespace)
            }
        }
    }

    @ViewBuilder
    private var formTitle: some View {
        if let hFormTitle {
            VStack(alignment: hFormTitle.title.alignment == .leading ? .leading : .center, spacing: 0) {
                hText(hFormTitle.title.text, style: hFormTitle.title.fontSize)
                if let subTitle = hFormTitle.subTitle {
                    hText(subTitle.text, style: subTitle.fontSize)
                        .foregroundColor(hTextColor.Opaque.secondary)
                        .multilineTextAlignment(hFormTitle.title.alignment == .center ? .center : .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: hFormTitle.title.alignment)
            .multilineTextAlignment(hFormTitle.title.alignment == .center ? .center : .leading)
            .padding(.top, hFormTitle.title.type.topMargin)
            .padding(.horizontal, hFormTitle.title.type.horizontalMargin)
            .padding(
                .bottom,
                verticalSizeClass == .compact
                    ? .padding16
                    : hFormTitle.subTitle?.type.bottomMargin
                        ?? hFormTitle.title.type.bottomMargin
            )
            .padding(.horizontal, horizontalSizeClass == .regular ? .padding60 : .padding16)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        }
    }

    @ViewBuilder
    private var getBottomAttachedView: some View {
        if let bottomAttachedView {
            Group {
                if hFormAlwaysVisibleBottomAttachedView != nil || hFormIgnoreBottomPadding {
                    bottomAttachedView
                } else {
                    bottomAttachedView.padding(.bottom, .padding16)
                }
            }
            .padding(.top, verticalSizeClass == .compact ? .padding8 : 0)
        }
    }

    @ViewBuilder
    private var getAlwaysVisibleBottomView: some View {
        hFormAlwaysVisibleBottomAttachedView?
            .padding(.top, .padding16)
            .padding(.bottom, hFormIgnoreBottomPadding ? 0 : .padding16)
            .background {
                switch alwaysVisibleBottomBackground {
                case .blur:
                    BackgroundBlurView()
                        .ignoresSafeArea()
                case .primary:
                    hBackgroundColor.primary
                        .ignoresSafeArea()
                }
            }
    }
}

#Preview {
    hForm {
        hText("Main content")
        Rectangle().frame(width: 100, height: 100)
        Rectangle().frame(width: 100, height: 100)
        Rectangle().frame(width: 100, height: 100)
        Rectangle().fill(Color.red.opacity(0.1)).frame(width: 300, height: 300)
        Rectangle().fill(Color.blue.opacity(0.1)).frame(width: 300, height: 300)
    }
    .hFormAttachToBottom {
        hText("BOTTOM")
    }
    .hFormAlwaysAttachToBottom {
        hSection {
            hText("Always visible content")
        }
        .sectionContainerStyle(.transparent)
    }
    .hFormTitle(title: .init(.small, .body1, "title", alignment: .leading), subTitle: nil)
}

// MARK: View model

@MainActor
@Observable
private class hUpdatedFormViewModel {
    @ObservationIgnored var keyboardCancellable: AnyCancellable?
    var ignoreKeyboard: Bool = false
    @ObservationIgnored weak var scrollView: UIScrollView? {
        didSet {
            scrollView?.clipsToBounds = false
            setAdditionalDetentHeight()
            setScrollView()
            setBouces()
        }
    }

    @ObservationIgnored weak var vc: UIViewController? {
        didSet {
            setScrollView()
        }
    }

    @ObservationIgnored var viewHeight: CGFloat = 0 {
        didSet {
            setBouces()
        }
    }

    @ObservationIgnored var alwaysVisibleBottomViewHeight: CGFloat = 0 {
        didSet {
            setAdditionalDetentHeight()
        }
    }

    @ObservationIgnored var isVerticalSizeClassRegular: Bool = true {
        didSet {
            setAdditionalDetentHeight()
        }
    }

    /// The always visible bottom view is outside of the scroll view only for regular vertical size class,
    /// in compact it is part of the scroll view content and already included in its content size.
    private func setAdditionalDetentHeight() {
        scrollView?.additionalDetentHeight = isVerticalSizeClassRegular ? alwaysVisibleBottomViewHeight : 0
    }

    @ObservationIgnored var scrollViewHeight: CGFloat = 0 {
        didSet {
            setBouces()
        }
    }

    @ObservationIgnored var scrollBounces: Bool? {
        didSet {
            setBouces()
        }
    }

    private func setBouces() {
        if let scrollBounces {
            scrollView?.bounces = scrollBounces
        } else {
            if scrollViewHeight - 1 > viewHeight {
                scrollView?.bounces = true
            } else {
                scrollView?.bounces = false
            }
        }
    }

    private func setScrollView() {
        if let vc, let scrollView {
            vc.setContentScrollView(scrollView)
        }
    }
}

// MARK: hForm Environment Values

public enum ContentPosition {
    case top
    case center
    case bottom
    case compact
}

public enum hFormBottomBackgroundStyle {
    case `default`
    case gradient(from: any hColor, to: any hColor)
    case aiPoweredGradient
    /// Draws nothing, for a form shown over its own backdrop.
    case transparent
}

/// What is drawn behind the view attached with `hFormAlwaysAttachToBottom`
public enum hFormAlwaysVisibleBottomBackground: Sendable {
    /// Blurs the content scrolling underneath
    case blur
    /// The form's primary background color, hiding the content underneath
    case primary
}

public enum HFormTitleSpacingType {
    case standard
    case small
    case navigationLike
    case none

    var topMargin: CGFloat {
        switch self {
        case .standard: 56
        case .small: 16
        case .navigationLike: 36
        case .none: 0
        }
    }

    var bottomMargin: CGFloat {
        switch self {
        case .standard: 64
        case .navigationLike: 24
        case .small, .none: 0
        }
    }

    var horizontalMargin: CGFloat {
        self == .navigationLike ? 24 : 0
    }
}

public struct hTitle {
    var type: HFormTitleSpacingType
    var fontSize: HFontTextStyle
    var text: String
    var alignment: Alignment

    public init(
        _ type: HFormTitleSpacingType,
        _ fontSize: HFontTextStyle,
        _ text: String,
        alignment: Alignment? = .center
    ) {
        self.type = type
        self.fontSize = fontSize
        self.text = text
        self.alignment = alignment ?? .center
    }
}

extension EnvironmentValues {
    @Entry public var hEnableScrollBounce: Bool? = nil
    @Entry public var hFormAlwaysVisibleBottomAttachedView: AnyView? = nil
    @Entry public var hFormAlwaysVisibleBottomBackground: hFormAlwaysVisibleBottomBackground = .blur
    @Entry public var hFormContentPosition: ContentPosition = .top
    @Entry public var hFormBottomAttachedView: AnyView? = nil
    @Entry public var hFormBottomBackgroundStyle: hFormBottomBackgroundStyle = .default
    @Entry public var hFormTitle: (title: hTitle, subTitle: hTitle?)? = nil
    @Entry public var hFormIgnoreBottomPadding: Bool = false
    /// Lets fields inside the form scroll themselves into view when they get focus
    @Entry var hFormScrollProxy: ScrollViewProxy? = nil
}

extension View {
    /// Used to determine if we should bounce effect on the scroll view
    /// nil: default behaviour depending on the content position and content size
    /// true: always on
    /// false : always off
    public func hSetScrollBounce(to value: Bool?) -> some View {
        environment(\.hEnableScrollBounce, value)
    }
}

extension View {
    /// View that is not part of the scroll view, but just bellow it ignoring keyboard. Default spacing to top and bottom are added to this view
    public func hFormAlwaysAttachToBottom<Content: View>(
        background: hFormAlwaysVisibleBottomBackground = .blur,
        @ViewBuilder _ content: () -> Content
    ) -> some View {
        environment(\.hFormAlwaysVisibleBottomAttachedView, AnyView(content()))
            .environment(\.hFormAlwaysVisibleBottomBackground, background)
    }
}

extension View {
    public func hFormContentPosition(_ position: ContentPosition) -> some View {
        environment(\.hFormContentPosition, position)
    }
}

extension View {
    public func hFormAttachToBottom<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        environment(\.hFormBottomAttachedView, AnyView(content()))
    }
}

extension View {
    public func hFormBottomBackgroundColor(_ style: hFormBottomBackgroundStyle) -> some View {
        environment(\.hFormBottomBackgroundStyle, style)
    }
}

extension View {
    public func hFormTitle(title: hTitle, subTitle: hTitle? = nil) -> some View {
        environment(\.hFormTitle, (title, subTitle))
    }
}

extension View {
    public var hFormIgnoreBottomPadding: some View {
        environment(\.hFormIgnoreBottomPadding, true)
    }
}

public struct BackgroundView: UIViewRepresentable {
    public init() {}
    public func updateUIView(_ uiView: UIViewType, context _: Context) {
        uiView.backgroundColor = .brand(.primaryBackground())
    }

    public func makeUIView(context _: Context) -> some UIView {
        UIView()
    }
}

public struct BackgroundBlurView: UIViewRepresentable {
    public init() {}

    public func makeUIView(context _: Context) -> UIView {
        let view = UIVisualEffectView(effect: UIBlurEffect(style: .regular))
        for subview in view.subviews {
            subview.backgroundColor = UIColor.clear
        }
        return view
    }

    public func updateUIView(_ view: UIView, context _: Context) {}
}
