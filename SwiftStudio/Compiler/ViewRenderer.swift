//
//  ViewRenderer.swift
//  SwiftStudio
//
//  Draws a compiled ViewNode tree as live SwiftUI views inside the preview,
//  applying the SwiftUI modifiers the compiled file uses.
//

import SwiftUI
import UIKit

enum ViewRenderer {
    static func render(_ node: ViewNode, scope: PreviewScope, depth: Int = 0) -> AnyView {
        guard depth < 12 else { return AnyView(EmptyView()) }

        switch node.kind {
        case .conditional(let condition, let thenBranch, let elseBranch):
            let branch = scope.runtime.isTrue(condition, locals: scope.locals) ? thenBranch : elseBranch
            var view = AnyView(content(branch, scope: scope, depth: depth))
            for spec in node.modifiers {
                view = apply(spec, to: view)
            }
            return view

        case .each(let collection, let itemName, let children):
            let elements = scope.runtime.elements(of: collection)
            var view = AnyView(
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(elements.enumerated()), id: \.offset) { item in
                        renderChildren(children, scope: scope.scoped([itemName: item.element]), depth: depth)
                    }
                }
            )
            for spec in node.modifiers {
                view = apply(spec, to: view)
            }
            return view

        case .custom(let name, let bindings):
            guard let body = scope.runtime.views[name] else { return AnyView(EmptyView()) }
            var locals: [String: PreviewValue] = [:]
            for binding in bindings {
                locals[binding.name] = scope.runtime.evaluate(binding.expression, locals: scope.locals)
            }
            var view = render(body, scope: scope.scoped(locals), depth: depth + 1)
            for spec in node.modifiers {
                view = apply(spec, to: view)
            }
            return view

        default:
            break
        }

        // Text carries its own typography modifiers, which must be applied to the
        // Text itself before it is erased to AnyView.
        if case .leaf(.text(let template)) = node.kind {
            var content = scope.display(expression: template)
            for spec in node.modifiers where spec.name == "textCase" {
                let value = spec.args.joined(separator: " ").lowercased()
                if value.contains("uppercase") { content = content.uppercased() }
                if value.contains("lowercase") { content = content.lowercased() }
            }

            var text = Text(content)
            var remaining: [ViewModifierSpec] = []
            for spec in node.modifiers where spec.name != "textCase" {
                if applyText(spec, to: &text) { continue }
                remaining.append(spec)
            }
            var view = AnyView(text)
            for spec in remaining {
                view = apply(spec, to: view)
            }
            return view
        }

        var view = AnyView(baseView(for: node, scope: scope, depth: depth))
        for spec in node.modifiers {
            view = apply(spec, to: view)
        }
        return view
    }

    private static func content(_ children: [ViewNode], scope: PreviewScope, depth: Int) -> AnyView {
        AnyView(
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(children.enumerated()), id: \.offset) { item in
                    render(item.element, scope: scope, depth: depth + 1)
                }
            }
        )
    }

    private static func renderChildren(_ children: [ViewNode], scope: PreviewScope, depth: Int) -> AnyView {
        content(children, scope: scope, depth: depth)
    }

    // MARK: - Base views

    private enum StackAxis {
        case vertical
        case horizontal
    }

    private static func baseView(for node: ViewNode, scope: PreviewScope, depth: Int) -> AnyView {
        if case .container(let container, let children) = node.kind {
            switch container {
            case .vstack, .list, .form, .group, .scroll, .navigationStack, .navigationView,
                 .windowGroup, .grid, .section, .lazyVStack:
                return stack(
                    .vertical,
                    children: children,
                    spacing: container == .group ? 8 : 12,
                    scope: scope,
                    depth: depth
                )
            case .hstack, .gridRow, .lazyHStack:
                return stack(.horizontal, children: children, spacing: 12, scope: scope, depth: depth)
            case .zstack:
                return AnyView(
                    ZStack {
                        ForEach(Array(children.enumerated()), id: \.offset) { item in
                            render(item.element, scope: scope, depth: depth + 1)
                        }
                    }
                )
            }
        }

        if case .leaf(let leaf) = node.kind {
            switch leaf {
            case .text(let template):
                return AnyView(
                    Text(scope.display(expression: template))
                        .fixedSize(horizontal: false, vertical: true)
                )
            case .image(let name):
                return image(named: name, scope: scope) ?? AnyView(ImagePlaceholder())
            case .color(let spec):
                return AnyView(color(for: spec).frame(maxWidth: .infinity, maxHeight: .infinity))
            case .button(let template, let actions):
                return button(title: scope.display(expression: template), actions: actions, scope: scope)
            case .toggle(let template, let binding):
                return toggle(title: scope.display(expression: template), binding: binding, scope: scope)
            case .textField(let prompt, let binding):
                return textField(prompt: scope.display(expression: prompt), binding: binding, scope: scope)
            case .slider(let binding, let lower, let upper):
                return slider(binding: binding, lower: lower, upper: upper, scope: scope)
            case .stepper(let template, let binding, let lower, let upper):
                return stepper(
                    title: scope.display(expression: template),
                    binding: binding,
                    lower: lower,
                    upper: upper,
                    scope: scope
                )
            case .spacer:
                return AnyView(Color.clear.frame(width: 12, height: 12))
            case .divider:
                return AnyView(Rectangle().fill(Color.primary.opacity(0.12)).frame(height: 1))
            case .shape(let name):
                return shapeView(named: name)
            case .label(let template, let symbol):
                return AnyView(
                    HStack(spacing: 8) {
                        if UIImage(systemName: symbol) != nil {
                            Image(systemName: symbol)
                        }
                        Text(scope.display(expression: template))
                    }
                )
            case .progress:
                return AnyView(ProgressView(value: 0.6).tint(Color.accentColor))
            }
        }

        return AnyView(EmptyView())
    }

    private static func stack(
        _ axis: StackAxis,
        children: [ViewNode],
        spacing: CGFloat,
        scope: PreviewScope,
        depth: Int
    ) -> AnyView {
        switch axis {
        case .vertical:
            return AnyView(
                VStack(alignment: .leading, spacing: spacing) {
                    ForEach(Array(children.enumerated()), id: \.offset) { item in
                        render(item.element, scope: scope, depth: depth + 1)
                    }
                }
            )
        case .horizontal:
            return AnyView(
                HStack(alignment: .center, spacing: spacing) {
                    ForEach(Array(children.enumerated()), id: \.offset) { item in
                        render(item.element, scope: scope, depth: depth + 1)
                    }
                }
            )
        }
    }

    private static func button(title: String, actions: [PreviewAction], scope: PreviewScope) -> AnyView {
        AnyView(
            Button {
                scope.runtime.perform(actions)
            } label: {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color.accentColor.opacity(0.16), in: Capsule())
            }
            .buttonStyle(.plain)
        )
    }

    private static func toggle(title: String, binding: String?, scope: PreviewScope) -> AnyView {
        if let binding, scope.runtime.hasValues {
            return AnyView(Toggle(title, isOn: scope.runtime.boolBinding(for: binding)))
        }
        return AnyView(UnboundToggle(title: title))
    }

    private static func textField(prompt: String, binding: String?, scope: PreviewScope) -> AnyView {
        if let binding {
            return AnyView(
                TextField(prompt, text: scope.runtime.stringBinding(for: binding))
                    .textFieldStyle(.roundedBorder)
            )
        }
        return AnyView(UnboundTextField(prompt: prompt))
    }

    private static func slider(binding: String?, lower: Double, upper: Double, scope: PreviewScope) -> AnyView {
        let bounds = lower...max(lower, upper)
        if let binding {
            return AnyView(Slider(value: scope.runtime.doubleBinding(for: binding), in: bounds))
        }
        return AnyView(UnboundSlider(bounds: bounds))
    }

    private static func stepper(
        title: String,
        binding: String?,
        lower: Double,
        upper: Double,
        scope: PreviewScope
    ) -> AnyView {
        let range = Int(lower)...Int(max(lower, upper))
        if let binding {
            return AnyView(
                Stepper(title, value: scope.runtime.intBinding(for: binding), in: range)
                    .font(.subheadline)
            )
        }
        return AnyView(Text(title).font(.subheadline))
    }

    private static func image(named name: String, scope: PreviewScope) -> AnyView? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let photo = scope.runtime.image(named: trimmed) {
            return AnyView(
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 260, maxHeight: 260)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            )
        }

        guard UIImage(systemName: trimmed) != nil else { return nil }
        return AnyView(
            Image(systemName: trimmed)
                .font(.system(size: 40, weight: .regular))
                .foregroundStyle(.tint)
        )
    }

    private static func shapeView(named name: String) -> AnyView {
        switch name {
        case "Circle":
            return AnyView(Circle().fill(Color.accentColor.opacity(0.25)).frame(width: 120, height: 120))
        case "Capsule":
            return AnyView(Capsule().fill(Color.accentColor.opacity(0.25)).frame(width: 160, height: 56))
        default:
            return AnyView(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.accentColor.opacity(0.25)).frame(width: 160, height: 100))
        }
    }

    // MARK: - Text modifiers

    private static func applyText(_ spec: ViewModifierSpec, to text: inout Text) -> Bool {
        let arguments = ModifierArguments(spec)

        switch spec.name {
        case "bold":
            text = text.bold()
            return true
        case "italic":
            text = text.italic()
            return true
        case "fontWeight":
            text = text.fontWeight(weight(from: arguments.first))
            return true
        case "fontDesign":
            text = text.fontDesign(design(from: arguments.first))
            return true
        case "underline":
            text = text.underline(arguments.boolean ?? true, color: arguments.value(for: "color").map { color(from: $0) })
            return true
        case "strikethrough":
            text = text.strikethrough(arguments.boolean ?? true, color: arguments.value(for: "color").map { color(from: $0) })
            return true
        case "kerning":
            text = text.kerning(CGFloat(arguments.number ?? 0))
            return true
        case "tracking":
            text = text.tracking(CGFloat(arguments.number ?? 0))
            return true
        case "baselineOffset":
            text = text.baselineOffset(CGFloat(arguments.number ?? 0))
            return true
        case "monospaced":
            text = text.monospaced()
            return true
        case "monospacedDigit":
            text = text.monospacedDigit()
            return true
        default:
            return false
        }
    }

    // MARK: - Modifiers

    private static func apply(_ spec: ViewModifierSpec, to view: AnyView) -> AnyView {
        let arguments = ModifierArguments(spec)

        switch spec.name {
        // MARK: Layout

        case "padding":
            return padding(view, arguments: arguments)
        case "safeAreaPadding":
            return AnyView(view.safeAreaPadding(CGFloat(arguments.number ?? 12)))
        case "frame":
            return frame(view, arguments: arguments)
        case "fixedSize":
            return AnyView(
                view.fixedSize(
                    horizontal: arguments.boolean(for: "horizontal") ?? true,
                    vertical: arguments.boolean(for: "vertical") ?? true
                )
            )
        case "layoutPriority":
            return AnyView(view.layoutPriority(arguments.number ?? 0))
        case "aspectRatio":
            return AnyView(
                view.aspectRatio(
                    arguments.number.map { CGFloat($0) },
                    contentMode: (arguments.lowercased.contains("fill") ? .fill : .fit)
                )
            )
        case "scaledToFit":
            return AnyView(view.scaledToFit())
        case "scaledToFill":
            return AnyView(view.scaledToFill())
        case "offset":
            return offset(view, arguments: arguments)
        case "position":
            let x = arguments.number(for: "x") ?? 0
            let y = arguments.number(for: "y") ?? 0
            return AnyView(view.position(x: x, y: y))
        case "zIndex":
            return AnyView(view.zIndex(arguments.number ?? 0))
        case "containerRelativeFrame":
            if arguments.lowercased.contains("vertical") {
                return AnyView(view.containerRelativeFrame(.vertical))
            }
            return AnyView(view.containerRelativeFrame(.horizontal))
        case "clipped":
            return AnyView(view.clipped())
        case "clipShape":
            return AnyView(view.clipShape(shape(from: arguments.first)))
        case "cornerRadius":
            let radius = CGFloat(arguments.number ?? 16)
            return AnyView(view.clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous)))
        case "contentShape":
            return view

        // MARK: Paint

        case "background":
            return background(view, arguments: arguments)
        case "overlay":
            return overlay(view, arguments: arguments)
        case "border":
            let width = CGFloat(arguments.number(for: "width") ?? 1)
            return AnyView(view.border(style(from: arguments.value(for: "content") ?? arguments.first), width: width))
        case "shadow":
            let radius = CGFloat(arguments.number(for: "radius") ?? arguments.number ?? 8)
            let x = CGFloat(arguments.number(for: "x") ?? 0)
            let y = CGFloat(arguments.number(for: "y") ?? (arguments.number(for: "radius") == nil ? radius / 2 : 0))
            let shadowColor = color(from: arguments.value(for: "color") ?? ".black").opacity(0.19)
            return AnyView(view.shadow(color: shadowColor, radius: radius, x: x, y: y))
        case "opacity":
            return AnyView(view.opacity(arguments.number ?? 1))
        case "blur":
            return AnyView(view.blur(radius: CGFloat(arguments.number ?? 0), opaque: arguments.boolean(for: "opaque") ?? false))
        case "brightness":
            return AnyView(view.brightness(arguments.number ?? 0))
        case "contrast":
            return AnyView(view.contrast(arguments.number ?? 1))
        case "saturation":
            return AnyView(view.saturation(arguments.number ?? 1))
        case "grayscale":
            return AnyView(view.grayscale(arguments.number ?? 1))
        case "hueRotation":
            return AnyView(view.hueRotation(angle(from: arguments)))
        case "colorInvert":
            return AnyView(view.colorInvert())
        case "colorMultiply":
            return AnyView(view.colorMultiply(color(from: arguments.first)))
        case "luminanceToAlpha":
            return AnyView(view.luminanceToAlpha())
        case "blendMode":
            return AnyView(view.blendMode(blendMode(from: arguments.first)))
        case "foregroundStyle":
            return AnyView(view.foregroundStyle(style(from: arguments.first)))
        case "foregroundColor":
            return AnyView(view.foregroundStyle(color(from: arguments.first)))
        case "backgroundStyle":
            return AnyView(view.backgroundStyle(style(from: arguments.first)))
        case "tint", "accentColor":
            return AnyView(view.tint(color(from: arguments.first)))
        case "symbolRenderingMode":
            return AnyView(view.symbolRenderingMode(symbolRenderingMode(from: arguments.first)))
        case "symbolVariant":
            if arguments.lowercased.contains("fill") {
                return AnyView(view.symbolVariant(.fill))
            }
            return view
        case "imageScale":
            return AnyView(view.imageScale(imageScale(from: arguments.first)))

        // MARK: Transform

        case "rotationEffect":
            return AnyView(
                view.rotationEffect(
                    angle(from: arguments),
                    anchor: unitPoint(named: arguments.value(for: "anchor") ?? "center")
                )
            )
        case "rotation3DEffect":
            return AnyView(view.rotation3DEffect(angle(from: arguments), axis: (x: 0, y: 1, z: 0)))
        case "scaleEffect":
            let x = CGFloat(arguments.number(for: "x") ?? arguments.number ?? 1)
            let y = CGFloat(arguments.number(for: "y") ?? arguments.number ?? 1)
            return AnyView(view.scaleEffect(x: x, y: y))
        case "hidden":
            return AnyView(view.hidden())

        // MARK: Text

        case "font":
            return AnyView(view.font(font(from: arguments)))
        case "fontWeight":
            return AnyView(view.fontWeight(weight(from: arguments.first)))
        case "lineLimit":
            return AnyView(view.lineLimit(Int(arguments.number ?? 1)))
        case "multilineTextAlignment":
            return AnyView(view.multilineTextAlignment(textAlignment(from: arguments.first)))
        case "minimumScaleFactor":
            return AnyView(view.minimumScaleFactor(CGFloat(arguments.number ?? 1)))
        case "allowsTightening":
            return AnyView(view.allowsTightening(arguments.boolean ?? true))
        case "truncationMode":
            return AnyView(view.truncationMode(truncationMode(from: arguments.first)))
        case "textSelection":
            if arguments.lowercased.contains("disabled") {
                return AnyView(view.textSelection(.disabled))
            }
            return AnyView(view.textSelection(.enabled))
        case "redacted":
            let placeholder = (arguments.value(for: "reason") ?? arguments.joined).lowercased().contains("placeholder")
            return AnyView(view.redacted(reason: placeholder ? RedactionReasons.placeholder : RedactionReasons()))
        case "unredacted":
            return AnyView(view.unredacted())
        case "dynamicTypeSize":
            return AnyView(view.dynamicTypeSize(dynamicTypeSize(from: arguments.first)))

        // MARK: Controls and containers

        case "buttonStyle":
            if arguments.lowercased.contains("borderedprominent") {
                return AnyView(view.buttonStyle(.borderedProminent))
            }
            if arguments.lowercased.contains("bordered") {
                return AnyView(view.buttonStyle(.bordered))
            }
            if arguments.lowercased.contains("borderless") {
                return AnyView(view.buttonStyle(.borderless))
            }
            if arguments.lowercased.contains("plain") {
                return AnyView(view.buttonStyle(.plain))
            }
            return AnyView(view.buttonStyle(.automatic))
        case "toggleStyle":
            if arguments.lowercased.contains("button") {
                return AnyView(view.toggleStyle(.button))
            }
            return AnyView(view.toggleStyle(.switch))
        case "labelStyle":
            if arguments.lowercased.contains("icononly") {
                return AnyView(view.labelStyle(.iconOnly))
            }
            if arguments.lowercased.contains("titleonly") {
                return AnyView(view.labelStyle(.titleOnly))
            }
            return AnyView(view.labelStyle(.titleAndIcon))
        case "labelsHidden":
            return AnyView(view.labelsHidden())
        case "controlSize":
            return AnyView(view.controlSize(controlSize(from: arguments.first)))
        case "listStyle":
            return listStyle(view, arguments: arguments)
        case "listRowBackground":
            return AnyView(view.listRowBackground(color(from: arguments.first)))
        case "listRowSeparator":
            return AnyView(view.listRowSeparator(arguments.lowercased.contains("hidden") ? .hidden : .visible))
        case "listRowInsets":
            return AnyView(view.listRowInsets(insets(from: arguments.joined)))
        case "scrollContentBackground":
            return AnyView(view.scrollContentBackground(arguments.lowercased.contains("hidden") ? .hidden : .visible))
        case "headerProminence":
            return AnyView(view.headerProminence(arguments.lowercased.contains("increased") ? .increased : .standard))
        case "pickerStyle":
            return pickerStyle(view, arguments: arguments)
        case "textFieldStyle":
            if arguments.lowercased.contains("roundedborder") {
                return AnyView(view.textFieldStyle(.roundedBorder))
            }
            if arguments.lowercased.contains("plain") {
                return AnyView(view.textFieldStyle(.plain))
            }
            return view
        case "keyboardType":
            return AnyView(view.keyboardType(keyboardType(from: arguments.first)))
        case "submitLabel":
            return AnyView(view.submitLabel(submitLabel(from: arguments.first)))
        case "autocorrectionDisabled":
            return AnyView(view.autocorrectionDisabled(arguments.boolean ?? true))
        case "textInputAutocapitalization":
            return AnyView(view.textInputAutocapitalization(textInputAutocapitalization(from: arguments.first)))
        case "scrollDismissesKeyboard":
            return AnyView(view.scrollDismissesKeyboard(scrollDismissesKeyboardMode(from: arguments.first)))
        case "disabled":
            return AnyView(view.disabled(arguments.boolean ?? true))
        case "allowsHitTesting":
            return AnyView(view.allowsHitTesting(arguments.boolean ?? true))
        case "preferredColorScheme":
            return AnyView(view.preferredColorScheme(colorScheme(from: arguments.first)))
        case "layoutDirection":
            return AnyView(
                view.environment(
                    \.layoutDirection,
                    arguments.lowercased.contains("right") ? .rightToLeft : .leftToRight
                )
            )

        // MARK: Accessibility

        case "accessibilityLabel":
            return AnyView(view.accessibilityLabel(arguments.first))
        case "accessibilityHint":
            return AnyView(view.accessibilityHint(arguments.first))
        case "accessibilityIdentifier":
            return AnyView(view.accessibilityIdentifier(arguments.first))
        case "accessibilityValue":
            return AnyView(view.accessibilityValue(arguments.first))
        case "accessibilityHidden":
            return AnyView(view.accessibilityHidden(arguments.boolean ?? false))

        // MARK: Accepted, no effect in a static preview

        case "ignoresSafeArea":
            return ignoresSafeArea(view, arguments: arguments)
        case "resizable", "interpolation", "antialiased", "renderingMode",
             "projectionEffect", "transformEffect",
             "navigationTitle", "navigationBarTitleDisplayMode", "navigationBarBackButtonHidden",
             "toolbar", "sheet", "fullScreenCover", "alert", "confirmationDialog", "popover",
             "onAppear", "onDisappear", "onChange", "onReceive", "task", "refreshable",
             "searchable", "draggable", "dropDestination", "focusable", "focusEffectDisabled",
             "onTapGesture", "onLongPressGesture", "gesture", "simultaneousGesture",
             "highPriorityGesture", "onHover", "onSubmit", "animation", "transition",
             "contentTransition", "symbolEffect", "matchedGeometryEffect", "phaseAnimator",
             "keyframeAnimator", "help", "badge", "tabViewStyle", "indexViewStyle",
             "id", "tag", "modifier", "environment", "typesettingLanguage", "listRowSpacing":
            return view

        default:
            return view
        }
    }

    // MARK: - Modifier helpers

    private static func ignoresSafeArea(_ view: AnyView, arguments: ModifierArguments) -> AnyView {
        let joined = arguments.lowercased

        // The preview has no keyboard of its own.
        if joined.contains("keyboard"), !joined.contains("container") {
            return view
        }

        // The simulated screen keeps a safe area for the Dynamic Island and the
        // home indicator; negative padding lets a view bleed into it.
        if joined.contains("edges") || joined.contains(".top") || joined.contains(".bottom")
            || joined.contains(".leading") || joined.contains(".trailing") {
            let horizontal: CGFloat = joined.contains("horizontal") ? -PreviewScreenInsets.horizontal : 0
            let insets = EdgeInsets(
                top: joined.contains("top") ? -PreviewScreenInsets.top : 0,
                leading: joined.contains("leading") ? -PreviewScreenInsets.horizontal : horizontal,
                bottom: joined.contains("bottom") ? -PreviewScreenInsets.bottom : 0,
                trailing: joined.contains("trailing") ? -PreviewScreenInsets.horizontal : horizontal
            )
            return AnyView(view.padding(insets))
        }

        return AnyView(
            view.padding(
                EdgeInsets(
                    top: -PreviewScreenInsets.top,
                    leading: -PreviewScreenInsets.horizontal,
                    bottom: -PreviewScreenInsets.bottom,
                    trailing: -PreviewScreenInsets.horizontal
                )
            )
        )
    }

    private static func padding(_ view: AnyView, arguments: ModifierArguments) -> AnyView {
        guard !arguments.first.isEmpty else {
            return AnyView(view.padding(12))
        }
        if arguments.joined.contains("EdgeInsets") {
            return AnyView(view.padding(insets(from: arguments.joined)))
        }
        if arguments.first.hasPrefix(".") {
            let amount = CGFloat(arguments.args.dropFirst().first.flatMap(firstNumber(in:)) ?? 12)
            return AnyView(view.padding(edgeSet(from: arguments.lowercased), amount))
        }
        return AnyView(view.padding(CGFloat(arguments.number ?? 12)))
    }

    private static func frame(_ view: AnyView, arguments: ModifierArguments) -> AnyView {
        let width = dimension(label: "width", arguments: arguments)
        let height = dimension(label: "height", arguments: arguments)
        let alignmentValue = alignment(named: arguments.value(for: "alignment"))

        if width != nil || height != nil {
            return AnyView(view.frame(width: width, height: height, alignment: alignmentValue))
        }

        return AnyView(
            view.frame(
                minWidth: dimension(label: "minWidth", arguments: arguments),
                maxWidth: dimension(label: "maxWidth", arguments: arguments),
                minHeight: dimension(label: "minHeight", arguments: arguments),
                maxHeight: dimension(label: "maxHeight", arguments: arguments),
                alignment: alignmentValue
            )
        )
    }

    private static func offset(_ view: AnyView, arguments: ModifierArguments) -> AnyView {
        if arguments.args.count == 1, arguments.value(for: "x") == nil, arguments.value(for: "y") == nil,
           let size = arguments.number {
            return AnyView(view.offset(CGSize(width: size, height: size)))
        }
        let x = CGFloat(arguments.number(for: "x") ?? 0)
        let y = CGFloat(arguments.number(for: "y") ?? 0)
        return AnyView(view.offset(x: x, y: y))
    }

    private static func background(_ view: AnyView, arguments: ModifierArguments) -> AnyView {
        let styleValue = style(from: arguments.value(for: "style") ?? arguments.first)
        if let shapeValue = arguments.value(for: "in") {
            return AnyView(
                view.background(
                    styleValue,
                    in: shape(from: shapeValue),
                    fillStyle: FillStyle()
                )
            )
        }
        return AnyView(view.background(styleValue))
    }

    private static func overlay(_ view: AnyView, arguments: ModifierArguments) -> AnyView {
        let styleValue = style(from: arguments.value(for: "style") ?? arguments.first)
        if let shapeValue = arguments.value(for: "in") {
            return AnyView(
                view.overlay(
                    styleValue,
                    in: shape(from: shapeValue),
                    fillStyle: FillStyle()
                )
            )
        }
        return AnyView(view.overlay(styleValue))
    }

    private static func listStyle(_ view: AnyView, arguments: ModifierArguments) -> AnyView {
        let name = arguments.lowercased
        if name.contains("insetgrouped") { return AnyView(view.listStyle(.insetGrouped)) }
        if name.contains("inset") { return AnyView(view.listStyle(.inset)) }
        if name.contains("grouped") { return AnyView(view.listStyle(.grouped)) }
        if name.contains("sidebar") { return AnyView(view.listStyle(.sidebar)) }
        if name.contains("plain") { return AnyView(view.listStyle(.plain)) }
        return AnyView(view.listStyle(.automatic))
    }

    private static func pickerStyle(_ view: AnyView, arguments: ModifierArguments) -> AnyView {
        let name = arguments.lowercased
        if name.contains("segmented") { return AnyView(view.pickerStyle(.segmented)) }
        if name.contains("wheel") { return AnyView(view.pickerStyle(.wheel)) }
        if name.contains("inline") { return AnyView(view.pickerStyle(.inline)) }
        if name.contains("menu") { return AnyView(view.pickerStyle(.menu)) }
        return AnyView(view.pickerStyle(.automatic))
    }

    private static func dimension(label: String, arguments: ModifierArguments) -> CGFloat? {
        guard let raw = arguments.value(for: label) else { return nil }
        if raw.lowercased().contains("infinity") { return .infinity }
        if let number = firstNumber(in: raw) { return CGFloat(number) }
        return nil
    }

    // MARK: - Value parsing

    private static func font(from arguments: ModifierArguments) -> Font {
        let value = arguments.first
        guard !value.isEmpty else { return .body }
        let lowered = value.lowercased()

        if lowered.contains("system") {
            let size = firstNumber(in: arguments.joined) ?? 17
            return .system(size: size, weight: weight(from: arguments.joined), design: design(from: arguments.joined))
        }

        switch value {
        case ".largeTitle": return .largeTitle
        case ".title": return .title
        case ".title2": return .title2
        case ".title3": return .title3
        case ".headline": return .headline
        case ".subheadline": return .subheadline
        case ".body": return .body
        case ".callout": return .callout
        case ".footnote": return .footnote
        case ".caption": return .caption
        case ".caption2": return .caption2
        default: return .body
        }
    }

    private static func weight(from text: String?) -> Font.Weight {
        guard let text else { return .regular }
        let lowered = text.lowercased()
        if lowered.contains("ultralight") { return .ultraLight }
        if lowered.contains("semibold") { return .semibold }
        if lowered.contains("bold") { return .bold }
        if lowered.contains("thin") { return .thin }
        if lowered.contains("light") { return .light }
        if lowered.contains("medium") { return .medium }
        if lowered.contains("heavy") { return .heavy }
        if lowered.contains("black") { return .black }
        return .regular
    }

    private static func design(from text: String?) -> Font.Design {
        let lowered = text?.lowercased() ?? ""
        if lowered.contains("serif") { return .serif }
        if lowered.contains("monospaced") { return .monospaced }
        if lowered.contains("rounded") { return .rounded }
        return .default
    }

    private static func textCase(from text: String?) -> Text.Case? {
        let lowered = text?.lowercased() ?? ""
        if lowered.contains("uppercase") { return .uppercase }
        if lowered.contains("lowercase") { return .lowercase }
        return nil
    }

    static func color(from text: String?) -> Color {
        guard var value = text?.trimmingCharacters(in: .whitespaces), !value.isEmpty else {
            return .primary
        }
        if value.hasPrefix("Color.") {
            value = String(value.dropFirst("Color.".count))
        }
        if value.hasPrefix(".") {
            value = String(value.dropFirst())
        }

        var opacityValue: Double = 1
        if let range = value.range(of: "opacity(") {
            let suffix = value[range.upperBound...]
            if let end = suffix.firstIndex(of: ")"), let parsed = Double(suffix[..<end]) {
                opacityValue = parsed
            }
            value = String(value[..<range.lowerBound])
        }
        if value.hasSuffix(".") {
            value.removeLast()
        }

        let base = namedColor(value)
        return opacityValue < 1 ? base.opacity(opacityValue) : base
    }

    private static func namedColor(_ value: String) -> Color {
        switch value.lowercased() {
        case "blue": return .blue
        case "red": return .red
        case "green": return .green
        case "orange": return .orange
        case "yellow": return .yellow
        case "purple": return .purple
        case "pink": return .pink
        case "teal": return .teal
        case "indigo": return .indigo
        case "mint": return .mint
        case "cyan": return .cyan
        case "brown": return .brown
        case "gray", "grey": return .gray
        case "white": return .white
        case "black": return .black
        case "clear": return .clear
        case "secondary": return .secondary
        case "accentcolor", "accent", "tint": return .accentColor
        default: return .primary
        }
    }

    private static func color(for spec: PreviewColorSpec) -> Color {
        if let name = spec.name {
            return color(from: "." + name)
        }
        if let white = spec.white {
            return Color(white: white).opacity(spec.opacity ?? 1)
        }
        if let red = spec.red, let green = spec.green, let blue = spec.blue {
            return Color(red: red, green: green, blue: blue).opacity(spec.opacity ?? 1)
        }
        return .black
    }

    private static func style(from text: String?) -> AnyShapeStyle {
        guard let value = text?.trimmingCharacters(in: .whitespaces), !value.isEmpty else {
            return AnyShapeStyle(Color.primary)
        }
        let lowered = value.lowercased()

        if lowered.contains("gradient") {
            let colors = gradientColors(in: value)
            let resolved = colors.isEmpty ? [Color.accentColor, Color.accentColor.opacity(0.35)] : colors
            if lowered.contains("radial") {
                return AnyShapeStyle(RadialGradient(colors: resolved, center: .center, startRadius: 0, endRadius: 180))
            }
            if lowered.contains("angular") {
                return AnyShapeStyle(AngularGradient(colors: resolved, center: .center))
            }
            return AnyShapeStyle(
                LinearGradient(
                    colors: resolved,
                    startPoint: unitPoint(named: labeledPoint("startPoint", in: value) ?? "top"),
                    endPoint: unitPoint(named: labeledPoint("endPoint", in: value) ?? "bottom")
                )
            )
        }

        if let material = material(named: lowered) {
            return AnyShapeStyle(material)
        }

        return AnyShapeStyle(color(from: value))
    }

    private static func material(named text: String) -> Material? {
        if text.contains("ultrathin") { return .ultraThinMaterial }
        if text.contains("thickmaterial") || text.contains("ultrathick") { return .ultraThickMaterial }
        if text.contains("thinmaterial") || text.contains("thin") { return .thinMaterial }
        if text.contains("thickmaterial") || text.contains("thick") { return .thickMaterial }
        if text.contains("regularmaterial") || text.contains("regular") { return .regularMaterial }
        if text.contains("bar") { return .bar }
        return nil
    }

    private static func gradientColors(in text: String) -> [Color] {
        guard let open = text.firstIndex(of: "["), let close = text.firstIndex(of: "]"), open < close else {
            return []
        }
        let inside = text[text.index(after: open)..<close]
        return inside.split(separator: ",").compactMap { component in
            let raw = String(component).trimmingCharacters(in: .whitespaces)
            guard !raw.isEmpty else { return nil }
            return color(from: raw)
        }
    }

    private static func labeledPoint(_ label: String, in text: String) -> String? {
        guard let colon = text.range(of: label + ":") else { return nil }
        guard let dot = text[colon.upperBound...].firstIndex(of: ".") else { return nil }
        var name = ""
        var cursor = text.index(after: dot)
        while cursor < text.endIndex, text[cursor].isLetter {
            name.append(text[cursor])
            cursor = text.index(after: cursor)
        }
        return name.isEmpty ? nil : name
    }

    private static func unitPoint(named name: String) -> UnitPoint {
        let lowered = name.lowercased()
        if lowered.contains("topleading") { return .topLeading }
        if lowered.contains("toptrailing") { return .topTrailing }
        if lowered.contains("bottomleading") { return .bottomLeading }
        if lowered.contains("bottomtrailing") { return .bottomTrailing }
        if lowered.contains("top") { return .top }
        if lowered.contains("bottom") { return .bottom }
        if lowered.contains("leading") { return .leading }
        if lowered.contains("trailing") { return .trailing }
        return .center
    }

    private static func shape(from text: String?) -> AnyShape {
        let value = text?.trimmingCharacters(in: .whitespaces) ?? ""
        let lowered = value.lowercased()

        if lowered.contains("capsule") { return AnyShape(Capsule()) }
        if lowered.contains("circle") { return AnyShape(Circle()) }
        if lowered.contains("ellipse") { return AnyShape(Ellipse()) }
        if lowered.contains("roundedrectangle") || lowered.contains("rounded") {
            let radius = firstNumber(in: value) ?? 16
            return AnyShape(RoundedRectangle(cornerRadius: CGFloat(radius), style: .continuous))
        }
        if lowered.contains("buttonborder") {
            return AnyShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        return AnyShape(Rectangle())
    }

    private static func edgeSet(from text: String) -> Edge.Set {
        var edges = Edge.Set()
        var matched = false
        if text.contains("horizontal") { edges = edges.union(.horizontal); matched = true }
        if text.contains("vertical") { edges = edges.union(.vertical); matched = true }
        if text.contains("top") { edges = edges.union(.top); matched = true }
        if text.contains("bottom") { edges = edges.union(.bottom); matched = true }
        if text.contains("leading") { edges = edges.union(.leading); matched = true }
        if text.contains("trailing") { edges = edges.union(.trailing); matched = true }
        if text.contains("all") { return .all }
        return matched ? edges : .all
    }

    private static func insets(from text: String) -> EdgeInsets {
        EdgeInsets(
            top: CGFloat(value(for: "top", in: text).flatMap(firstNumber(in:)) ?? 0),
            leading: CGFloat(value(for: "leading", in: text).flatMap(firstNumber(in:)) ?? 0),
            bottom: CGFloat(value(for: "bottom", in: text).flatMap(firstNumber(in:)) ?? 0),
            trailing: CGFloat(value(for: "trailing", in: text).flatMap(firstNumber(in:)) ?? 0)
        )
    }

    private static func value(for label: String, in text: String) -> String? {
        guard let range = text.range(of: label + ":") else { return nil }
        var raw = ""
        var remainder = text[range.upperBound...]
        while let character = remainder.first {
            if character == "," || character == ")" { break }
            raw.append(character)
            remainder = remainder.dropFirst()
        }
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func alignment(named text: String?) -> Alignment {
        let lowered = text?.trimmingCharacters(in: .whitespaces).lowercased() ?? ""
        switch lowered {
        case ".topleading", "topleading": return .topLeading
        case ".top", "top": return .top
        case ".toptrailing", "toptrailing": return .topTrailing
        case ".leading", "leading": return .leading
        case ".trailing", "trailing": return .trailing
        case ".bottomleading", "bottomleading": return .bottomLeading
        case ".bottom", "bottom": return .bottom
        case ".bottomtrailing", "bottomtrailing": return .bottomTrailing
        default: return .center
        }
    }

    private static func angle(from arguments: ModifierArguments) -> Angle {
        let number = arguments.number ?? 0
        if arguments.lowercased.contains("radian") {
            return .radians(number)
        }
        return .degrees(number)
    }

    private static func textAlignment(from text: String?) -> TextAlignment {
        let lowered = text?.lowercased() ?? ""
        if lowered.contains("leading") { return .leading }
        if lowered.contains("trailing") { return .trailing }
        return .center
    }

    private static func truncationMode(from text: String?) -> Text.TruncationMode {
        let lowered = text?.lowercased() ?? ""
        if lowered.contains("head") { return .head }
        if lowered.contains("middle") { return .middle }
        return .tail
    }

    private static func dynamicTypeSize(from text: String?) -> DynamicTypeSize {
        let lowered = text?.lowercased() ?? ""
        switch lowered {
        case ".xsmall": return .xSmall
        case ".small": return .small
        case ".medium": return .medium
        case ".large": return .large
        case ".xlarge": return .xLarge
        case ".xxlarge": return .xxLarge
        case ".xxxlarge": return .xxxLarge
        case ".accessibility1": return .accessibility1
        case ".accessibility2": return .accessibility2
        case ".accessibility3": return .accessibility3
        case ".accessibility4": return .accessibility4
        case ".accessibility5": return .accessibility5
        default: return .large
        }
    }

    private static func controlSize(from text: String?) -> ControlSize {
        let lowered = text?.lowercased() ?? ""
        if lowered.contains("mini") { return .mini }
        if lowered.contains("small") { return .small }
        if lowered.contains("large") { return .large }
        if lowered.contains("extralarge") { return .extraLarge }
        return .regular
    }

    private static func colorScheme(from text: String?) -> ColorScheme? {
        let lowered = text?.lowercased() ?? ""
        if lowered.contains("dark") { return .dark }
        if lowered.contains("light") { return .light }
        return nil
    }

    private static func symbolRenderingMode(from text: String?) -> SymbolRenderingMode {
        let lowered = text?.lowercased() ?? ""
        if lowered.contains("hierarchical") { return .hierarchical }
        if lowered.contains("palette") { return .palette }
        if lowered.contains("multicolor") { return .multicolor }
        return .monochrome
    }

    private static func imageScale(from text: String?) -> Image.Scale {
        let lowered = text?.lowercased() ?? ""
        if lowered.contains("small") { return .small }
        if lowered.contains("large") { return .large }
        return .medium
    }

    private static func blendMode(from text: String?) -> BlendMode {
        let lowered = text?.lowercased() ?? ""
        if lowered.contains("multiply") { return .multiply }
        if lowered.contains("screen") { return .screen }
        if lowered.contains("overlay") { return .overlay }
        if lowered.contains("darken") { return .darken }
        if lowered.contains("lighten") { return .lighten }
        if lowered.contains("colordodge") { return .colorDodge }
        if lowered.contains("colorburn") { return .colorBurn }
        if lowered.contains("softlight") { return .softLight }
        if lowered.contains("hardlight") { return .hardLight }
        if lowered.contains("difference") { return .difference }
        if lowered.contains("exclusion") { return .exclusion }
        if lowered.contains("hue") { return .hue }
        if lowered.contains("saturation") { return .saturation }
        if lowered.contains("luminosity") { return .luminosity }
        if lowered.contains("plusdarker") { return .plusDarker }
        if lowered.contains("pluslighter") { return .plusLighter }
        if lowered.contains("destinationover") { return .destinationOver }
        if lowered.contains("destinationout") { return .destinationOut }
        if lowered.contains("sourceatop") { return .sourceAtop }
        if lowered.contains("color") { return .color }
        return .normal
    }

    private static func keyboardType(from text: String?) -> UIKeyboardType {
        let lowered = text?.lowercased() ?? ""
        if lowered.contains("numberpad") { return .numberPad }
        if lowered.contains("decimalpad") { return .decimalPad }
        if lowered.contains("phone") { return .phonePad }
        if lowered.contains("email") { return .emailAddress }
        if lowered.contains("url") { return .URL }
        if lowered.contains("twitter") { return .twitter }
        if lowered.contains("websearch") { return .webSearch }
        if lowered.contains("numbersandpunctuation") { return .numbersAndPunctuation }
        if lowered.contains("namephone") { return .namePhonePad }
        if lowered.contains("ascii") { return .asciiCapable }
        return .default
    }

    private static func submitLabel(from text: String?) -> SubmitLabel {
        let lowered = text?.lowercased() ?? ""
        if lowered.contains("go") { return .go }
        if lowered.contains("send") { return .send }
        if lowered.contains("join") { return .join }
        if lowered.contains("route") { return .route }
        if lowered.contains("search") { return .search }
        if lowered.contains("next") { return .next }
        if lowered.contains("continue") { return .continue }
        if lowered.contains("return") { return .return }
        return .done
    }

    private static func textInputAutocapitalization(from text: String?) -> TextInputAutocapitalization {
        let lowered = text?.lowercased() ?? ""
        if lowered.contains("never") { return .never }
        if lowered.contains("sentence") { return .sentences }
        if lowered.contains("character") { return .characters }
        return .words
    }

    private static func scrollDismissesKeyboardMode(from text: String?) -> ScrollDismissesKeyboardMode {
        let lowered = text?.lowercased() ?? ""
        if lowered.contains("immediately") { return .immediately }
        if lowered.contains("interactively") { return .interactively }
        if lowered.contains("never") { return .never }
        return .automatic
    }

    static func boolean(from text: String?) -> Bool? {
        guard let raw = text?.trimmingCharacters(in: .whitespaces).lowercased(), !raw.isEmpty else {
            return nil
        }
        if raw.contains("false") { return false }
        if raw.contains("true") { return true }
        return nil
    }

    private static func value(from arguments: ModifierArguments, label: String) -> String? {
        arguments.value(for: label)
    }

    static func firstNumber(in text: String) -> Double? {
        var digits = ""
        var seenDot = false
        for character in text {
            if character.isNumber {
                digits.append(character)
            } else if character == ".", !digits.isEmpty, !seenDot {
                seenDot = true
                digits.append(character)
            } else if !digits.isEmpty {
                break
            }
        }
        return Double(digits)
    }
}

// MARK: - Arguments

private struct ModifierArguments {
    let args: [String]

    init(_ spec: ViewModifierSpec) {
        args = spec.args
    }

    var first: String {
        args.first?.trimmingCharacters(in: .whitespaces) ?? ""
    }

    var joined: String {
        args.joined(separator: ", ")
    }

    var lowercased: String {
        joined.lowercased()
    }

    var number: Double? {
        ViewRenderer.firstNumber(in: joined)
    }

    var boolean: Bool? {
        ViewRenderer.boolean(from: first)
    }

    func value(for label: String) -> String? {
        for argument in args {
            let trimmed = argument.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix(label + ":") else { continue }
            let raw = String(trimmed.dropFirst(label.count + 1)).trimmingCharacters(in: .whitespaces)
            return raw.isEmpty ? nil : raw
        }
        return nil
    }

    func number(for label: String) -> Double? {
        guard let raw = value(for: label) else { return nil }
        return ViewRenderer.firstNumber(in: raw)
    }

    func boolean(for label: String) -> Bool? {
        ViewRenderer.boolean(from: value(for: label))
    }
}

// MARK: - Supporting visuals

private struct UnboundToggle: View {
    let title: String
    @State private var isOn = false

    var body: some View {
        Toggle(title, isOn: $isOn)
    }
}

private struct UnboundTextField: View {
    let prompt: String
    @State private var text = ""

    var body: some View {
        TextField(prompt, text: $text)
            .textFieldStyle(.roundedBorder)
    }
}

private struct UnboundSlider: View {
    let bounds: ClosedRange<Double>
    @State private var value: Double

    init(bounds: ClosedRange<Double>) {
        self.bounds = bounds
        _value = State(initialValue: bounds.lowerBound)
    }

    var body: some View {
        Slider(value: $value, in: bounds)
    }
}

private struct ImagePlaceholder: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(Color.primary.opacity(0.08))
            .frame(width: 120, height: 90)
            .overlay {
                VStack(spacing: 6) {
                    Image(systemName: "photo")
                        .font(.system(size: 22))
                    Text("No image")
                        .font(.caption2)
                }
                .foregroundStyle(.secondary)
            }
    }
}
