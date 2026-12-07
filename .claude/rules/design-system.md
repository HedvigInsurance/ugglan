---
paths:
  - "Projects/*/Sources/{Views,Screens,View,Viewables,Navigation,Components}/**/*.swift"
  - "Projects/*/Sources/*.swift"
  - "Projects/hCoreUI/Sources/**/*.swift"
  - "Projects/AuthenticationUI/Sources/**/*.swift"
---

# hCoreUI design system

<!-- Kept as a path-scoped rule so it loads when editing views in any module, not only inside hCoreUI.
     Keep it to "what exists and which one to pick"; signatures are in the source. -->

Every public type has the `h` prefix; use them instead of raw SwiftUI (`hForm` not `Form`/`ScrollView`, `hSection` not
`Section`, `hText` not `Text`, `hButton` not `Button`).
Configuration goes through environment modifiers, e.g. `.hFieldSize(.large)`, `.sectionContainerStyle(.opaque)`,
`.hButtonIsLoading(true)`.

## A typical screen

```swift
hForm {
    hSection {
        // content
    }
    .sectionContainerStyle(.transparent)
}
.hFormTitle(title: .init(.standard, .heading1, L10n.someTitle))   // optional subTitle:
.hFormContentPosition(.compact)
.hFormAttachToBottom {
    hSection {
        hButton(.large, .primary, content: .init(title: L10n.generalContinueButton)) { vm.next() }
    }
    .sectionContainerStyle(.transparent)
}
```

**Which one to pick**
- Content position: `.compact` for most screens, `.center` for a single message or state, `.bottom` when the content
  belongs next to the bottom actions, `.top` rarely.
- Section style: `.transparent` for content laid directly on the screen (the common case); `.opaque` for grouped rows
  shown as a card. `.hWithoutHorizontalPadding([.section])` or `([.row, .divider])` for edge-to-edge content.
- Buttons: the screen's main action is `hButton(.large, .primary, …)` in `hFormAttachToBottom`; alternatives under it
  are `.secondary` or `.ghost`. Use `.medium` for buttons inside the content (e.g. side by side). Prefer
  `hContinueButton` / `hCancelButton` / `hCloseButton` / `hSaveButton` when the label is the standard one.
- Feedback: `InfoCard` for context that stays on screen; a toast for the transient result of an action (e.g. a failed
  tap); `GenericErrorView` / `.trackErrorState` when the whole screen failed to load; `ProcessingStateView` for a
  submit with loading → success / error steps.

## Components

**Layout**
- `hForm` — scrollable screen container: keyboard handling, title, bottom-attached views, content position
- `hSection` / `hRow` / `hRowDivider` — card sections and their rows (accessories, tap handlers, dividers)
- `.sectionContainerStyle(...)` — `.transparent`, `.opaque`, `.translucent`, `.black`, `.negative`, `.primary`;
  `.sectionContainerDecorations([.border, .shadow])` adds a border and/or shadow

**Buttons**
- `hButton` — size (large/medium/small) × type (primary/primaryAlt/secondary/secondaryAlt/ghost/alert) × content
- `hCloseButton`, `hContinueButton`, `hCancelButton`, `hSaveButton` — pre-configured, localized
- `ToolbarButtonView` — navigation-bar button with tooltip; set via `setToolbar` / `setToolbarLeading` /
  `setToolbarTrailing` / `setHomeNavigationBars`, which also resolve the tooltip direction

**Text**
- `hText(_:style:)` with `HFontTextStyle` (display1-3, heading1-3, body1-3, label, finePrint, tabBar, responsive
  displayXXLShort…displayXSLong); falls back to the environment style or `.body1`
- `MarkdownView`, `hAttributedTextView` — Markdown / attributed text

**Input**
- `hFloatingTextField` (masking, focus, errors, clear button), `hFloatingField` (read-only, tap to open a picker)
- `hCounterField`, `hDatePickerField`, `hTextView` (multi-line with counter), `DropdownView`, `ItemPickerScreen`
- `hRadioOption` + `hRadioOptionList` — current radio spec. **Use these for new code, not `hRadioField`.**
  Navigation variants swap the indicator for a chevron and selection for `onTap`. `hRadioOptionList` owns the card
  and dividers (`.vertical` / `.horizontal`; pass `spacing:` for separate cards)
- `hRadioIndicator` — radio glyph only; for checkboxes use `hRadioOptionSelectedView` or `CheckboxToggleStyle`
- `hFieldSize` environment value — small, medium (default), large, extraLarge

**Feedback & state**
- `ProcessingStateView`, `SuccessScreen`, `GenericErrorView`, `StateView` — loading/success/error/empty screens
- `InfoCard` — info/attention/campaign/error/neutral/escalation card with optional buttons
- `Toasts.shared.displayToastBar(toast:)` / `ToastBar` — top toasts, typed by `NotificationType` (`.error`,
  `.info`, …)
- `Shimmer`, `BlurredProgressOverlay`, `ActivityIndicator` — loading placeholders

**Presentation** — `hNavigationStack`, `NavigationRouter`, `.detent`, `.modally`, `.embededInNavigation`: see
`.claude/rules/navigation.md`

**Visual & misc**
- `hPill` (`PillColor` green…grey/clear × `PillColorLevel` one/two/three), `hRoundedRectangle` (per-corner radius)
- `.hShadow(type:)`, `.withGradientBorder(shape:)`, `AccordionView`, `CardView` / `CardStack`, `AddonPillowView`
- `hPagerDots`, `ScrollableSegmentedView`, `MarqueeText`, `ListItem`
- Animations: `.expandAppearAnimation()`, `.slideUpAppearAnimation()`, `.slideUpFadeAppearAnimation()`, `.rotate(...)`
- Shared screens: `QuoteSummaryScreen`, `ContractOverviewScreen`, `ConfirmChangesScreen`, `EditContractScreen`,
  `UpdateAppScreen`, `UpdateOSScreen`
- Also: `InfoViewHolder`, `PriceField` / `PriceBreakdownView`, `FileView` / `FileSourcePickerView`,
  `DocumentPreview`, `WaveformView`, `AudioPlayer`, `DatePickerView`, `StatusCard`

## Tokens

**Colors** — `hColor` types adapt to light/dark and base/elevated levels:
- `hTextColor.{Opaque,Translucent}`: primary, negative, secondary, tertiary, disabled, white, black, accordion;
  `hTextColor.Color`: action, link
- `hFillColor.{Opaque,Translucent}`: primary, secondary, tertiary, disabled, negative, black, white
- `hSurfaceColor.{Opaque,Translucent}`: primary, secondary (Translucent also `highLight`);
  `hBackgroundColor`: primary, negative, frosted, black, white, clear; `hBorderColor`: primary, secondary, highlight
- `hSignalColor.{Green,Amber,Red,Blue}`: element, fill, highlight, text — semantic status. Amber and Blue spell it
  `highLight`; `Grey` has only `element`; `Blue.firstVet` is the FirstVet brand color
- `hHighlightColor.<Group>`: fillOne/Two/Three — for pills and tags
- Button palettes `Primary`, `PrimaryAlt`, `Secondary`, `SecondaryAlt`, `Ghost` are top-level structs conforming to
  `hButtonColor` (resting/hover/disabled); `hButtonConfigurationType` picks one, so views never reference them

**Spacing** — `CGFloat` statics `.padding2` … `.padding96` (e.g. `.padding8`, `.padding16`, `.padding24`).
Use one of these rather than a literal.

**Corner radius** — `.cornerRadiusXXXS` (2), `XS` (6), `S` (8), `M` (10), `L` (12), `XL` (16), `XXL` (24),
`XXXL` (32).

**Typography** — HedvigLetters-Standard for body/heading/label, HedvigLetters-Big for display. Dynamic Type scales via
a multiplier capped at 2.5×.

## Gotchas
- For rows built from an array, use the `hSection(items) { item in ... }` initializer (`Identifiable` elements, or
  pass `id:`).
- `hColor` is not a SwiftUI `Color`. Resolve with `.colorFor(scheme, level).color`, or pass it straight to the
  overloaded `.foregroundColor()`.
- `hForm` disables scroll bounce when the content fits; re-enable with `.hSetScrollBounce(to: true)`.
- Fields read `hFieldSize` (default `.medium`); set it explicitly when you need another size.
- `hRadioOption` decides whether to draw its own card from internal environment values only `hRadioOptionList` sets.
  Setting them by hand strips the background.
- Put a flush `hRadioOptionList` in a `.sectionContainerStyle(.transparent)` section, or you get a second card behind
  it. With non-zero `spacing` the options carry their own cards.
