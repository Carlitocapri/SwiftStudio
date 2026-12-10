//
//  EditorView.swift
//  SwiftStudio
//

import Combine
import PhotosUI
import SwiftUI
import UIKit

struct EditorView: View {
    @EnvironmentObject private var store: StudioStore
    @AppStorage("editor.fontSize") private var fontSize = 13.0
    @AppStorage("editor.lineNumbers") private var lineNumbers = true

    @State private var cursorLine = 1
    @State private var cursorColumn = 1
    @State private var insertion: EditorInsertion?
    @State private var keyboardVisible = false
    @State private var showingDetails = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var showingPhotoPicker = false

    var body: some View {
        NavigationStack {
            ZStack {
                StudioTheme.background.ignoresSafeArea()

                if let project = store.selectedProject, let file = store.selectedFile {
                    VStack(spacing: 0) {
                        topBar(project: project)
                        fileTabs(project: project, activeFile: file)
                        snippetBar

                        CodeEditor(
                            text: store.sourceBinding(for: file.id),
                            fontSize: CGFloat(fontSize),
                            showsLineNumbers: lineNumbers,
                            pendingInsertion: $insertion,
                            onCursorChange: { line, column in
                                cursorLine = line
                                cursorColumn = column
                            },
                            onBuild: { dismissKeyboard(); store.build() }
                        )
                        .padding(.horizontal, 2)

                        statusBar(file: file)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        dismissKeyboard()
                    }
                } else {
                    EmptyEditorState()
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showingDetails) {
                if let project = store.selectedProject {
                    ProjectDetailsView(projectID: project.id)
                        .environmentObject(store)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                keyboardVisible = true
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                keyboardVisible = false
            }
            .photosPicker(
                isPresented: $showingPhotoPicker,
                selection: $photoItems,
                maxSelectionCount: 8,
                matching: .images
            )
            .onChange(of: photoItems) { _, items in
                importPhotos(items)
            }
        }
    }

    // MARK: - Photos

    private func importPhotos(_ items: [PhotosPickerItem]) {
        guard let project = store.selectedProject, !items.isEmpty else {
            photoItems = []
            return
        }
        let projectID = project.id

        Task { @MainActor in
            var imported: [String] = []
            for item in items {
                guard let data = try? await item.loadTransferable(type: Data.self) else { continue }
                let pathExtension = item.supportedContentTypes.first?.preferredFilenameExtension ?? "png"
                if let name = store.importImage(data: data, fileExtension: pathExtension, into: projectID) {
                    imported.append(name)
                }
            }
            photoItems = []

            guard let firstName = imported.first else {
                store.consoleEntries.append(.warning("No photos could be imported."))
                return
            }

            insertion = EditorInsertion(text: "Image(\"\(firstName)\")")
            store.consoleEntries.append(
                .success("Imported \(imported.count) photo\(imported.count == 1 ? "" : "s"): \(imported.joined(separator: ", "))")
            )
        }
    }

    // MARK: - Leaving the editor

    private func goBack() {
        dismissKeyboard()
        withAnimation(.easeInOut(duration: 0.2)) {
            store.tab = .projects
        }
    }

    private func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    // MARK: - Top bar

    private func topBar(project: StudioProject) -> some View {
        HStack(spacing: 8) {
            Button {
                goBack()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(StudioTheme.textSecondary)
                    .frame(width: 34, height: 34)
                    .background(StudioTheme.surface, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back to projects")

            Button {
                showingDetails = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: project.symbol)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(StudioTheme.accent)

                    Text(project.name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(StudioTheme.textPrimary)
                        .lineLimit(1)

                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(StudioTheme.textTertiary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(StudioTheme.surface, in: Capsule())
            }
            .buttonStyle(.plain)
            .layoutPriority(1)

            Spacer(minLength: 0)

            if keyboardVisible {
                Button {
                    dismissKeyboard()
                } label: {
                    Image(systemName: "keyboard.chevron.compact.down")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(StudioTheme.textSecondary)
                        .frame(width: 34, height: 34)
                        .background(StudioTheme.surface, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Hide keyboard")
            }

            if store.isBuilding {
                ProgressView()
                    .controlSize(.small)
                    .tint(StudioTheme.accent)
            }

            Button {
                dismissKeyboard()
                store.build()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "hammer.fill")
                        .font(.system(size: 11, weight: .semibold))
                    Text("Build")
                        .font(.system(size: 13, weight: .semibold))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(StudioTheme.accent, in: Capsule())
                .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
            .disabled(store.isBuilding)
            .opacity(store.isBuilding ? 0.6 : 1)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    // MARK: - Files

    private func fileTabs(project: StudioProject, activeFile: StudioFile) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(project.files) { file in
                    fileTab(file, isActive: file.id == activeFile.id)
                }

                Button {
                    store.addFile(to: project.id)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(StudioTheme.textSecondary)
                        .frame(width: 30, height: 30)
                        .background(StudioTheme.surface, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                .buttonStyle(.plain)
                Button {
                    showingPhotoPicker = true
                } label: {
                    Image(systemName: "photo.badge.plus")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(StudioTheme.textSecondary)
                        .frame(width: 30, height: 30)
                        .background(StudioTheme.surface, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Import photo")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
        }
    }

    private func fileTab(_ file: StudioFile, isActive: Bool) -> some View {
        Button {
            store.selectFile(file.id)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "swift")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(isActive ? StudioTheme.accent : StudioTheme.textTertiary)

                Text(file.name)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isActive ? StudioTheme.textPrimary : StudioTheme.textSecondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                isActive ? StudioTheme.accent.opacity(0.16) : StudioTheme.surface,
                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(isActive ? StudioTheme.accent.opacity(0.40) : Color.clear, lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Snippet bar

    private var snippetBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                snippet("Text", text: "Text(\"Hello\")")
                snippet("Image", text: "Image(systemName: \"star.fill\")")
                snippet("VStack", text: "VStack(spacing: 12) {\n    \n}", caretOffsetFromEnd: 2)
                snippet("HStack", text: "HStack(spacing: 12) {\n    \n}", caretOffsetFromEnd: 2)
                snippet("Button", text: "Button(\"Tap me\")")
                snippet("Spacer", text: "Spacer()")
                snippet("Divider", text: "Divider()")
                snippet(".padding", text: ".padding(16)")
                snippet(".font", text: ".font(.title)")
                snippet(".background", text: ".background(.white)")
                snippet(".cornerRadius", text: ".cornerRadius(20)")
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
    }

    private func snippet(_ title: String, text: String, caretOffsetFromEnd: Int = 0) -> some View {
        Button {
            insertion = EditorInsertion(text: text, caretOffsetFromEnd: caretOffsetFromEnd)
        } label: {
            Text(title)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(StudioTheme.textSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(StudioTheme.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Status bar

    private func statusBar(file: StudioFile) -> some View {
        HStack(spacing: 8) {
            Text("Ln \(cursorLine), Col \(cursorColumn)")
            Text("Lines: \(lineCount(file.source))")
            Text("Words: \(wordCount(file.source))")

            Spacer(minLength: 0)

            if let summary = store.lastBuild, summary.fileName == file.name {
                HStack(spacing: 4) {
                    Image(systemName: summary.succeeded ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    Text(summary.succeeded ? "\(Int(summary.durationMS)) ms" : "\(summary.errors) errors")
                }
                .foregroundStyle(summary.succeeded ? StudioTheme.success : StudioTheme.error)
            }
        }
        .font(.system(size: 10, weight: .medium, design: .monospaced))
        .foregroundStyle(StudioTheme.textTertiary)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.35))
    }

    private func lineCount(_ text: String) -> Int {
        max(1, text.components(separatedBy: "\n").count)
    }

    private func wordCount(_ text: String) -> Int {
        text.split { $0.isWhitespace || $0.isNewline }.count
    }
}

// MARK: - Empty state

private struct EmptyEditorState: View {
    @EnvironmentObject private var store: StudioStore

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "chevron.left.forwardslash.chevron.right")
                .font(.system(size: 42, weight: .light))
                .foregroundStyle(StudioTheme.accent)

            Text("No project open")
                .font(.system(size: 20, weight: .semibold, design: .rounded))
                .foregroundStyle(StudioTheme.textPrimary)

            Text("Create a project or pick one in Projects to start writing SwiftUI code.")
                .font(.system(size: 14))
                .foregroundStyle(StudioTheme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 44)

            Button {
                store.tab = .projects
            } label: {
                Text("Browse projects")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(StudioTheme.accent, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
    }
}

// MARK: - Insertion request

struct EditorInsertion: Equatable {
    let id = UUID()
    let text: String
    let caretOffsetFromEnd: Int

    init(text: String, caretOffsetFromEnd: Int = 0) {
        self.text = text
        self.caretOffsetFromEnd = caretOffsetFromEnd
    }
}

// MARK: - UIKit code editor

struct CodeEditor: UIViewRepresentable {
    @Binding var text: String
    var fontSize: CGFloat
    var showsLineNumbers: Bool
    @Binding var pendingInsertion: EditorInsertion?
    var onCursorChange: (Int, Int) -> Void
    var onBuild: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        container.backgroundColor = .clear

        let gutter = LineNumberGutter()
        gutter.translatesAutoresizingMaskIntoConstraints = false
        gutter.fontSize = max(9, fontSize - 2)

        let textView = UITextView()
        textView.translatesAutoresizingMaskIntoConstraints = false
        textView.delegate = context.coordinator
        textView.backgroundColor = .clear
        textView.textColor = CodeTheme.plain
        textView.font = UIFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        textView.textContainerInset = UIEdgeInsets(top: 12, left: 10, bottom: 28, right: 12)
        textView.textContainer.lineFragmentPadding = 0
        textView.keyboardDismissMode = .interactive
        textView.autocorrectionType = .no
        textView.autocapitalizationType = .none
        textView.spellCheckingType = .no
        textView.smartQuotesType = .no
        textView.smartDashesType = .no
        textView.smartInsertDeleteType = .no
        textView.alwaysBounceVertical = true
        textView.indicatorStyle = .white
        textView.inputAccessoryView = makeKeyboardToolbar(coordinator: context.coordinator)
        textView.attributedText = SyntaxHighlighter.attributedString(text, fontSize: fontSize)

        container.addSubview(gutter)
        container.addSubview(textView)

        let gutterWidth = gutter.widthAnchor.constraint(equalToConstant: showsLineNumbers ? 36 : 0)

        NSLayoutConstraint.activate([
            gutter.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            gutter.topAnchor.constraint(equalTo: container.topAnchor),
            gutter.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            gutterWidth,
            textView.leadingAnchor.constraint(equalTo: gutter.trailingAnchor),
            textView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            textView.topAnchor.constraint(equalTo: container.topAnchor),
            textView.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])

        gutter.textView = textView
        context.coordinator.textView = textView
        context.coordinator.gutter = gutter
        context.coordinator.gutterWidth = gutterWidth

        let blankTap = UITapGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleBlankAreaTap)
        )
        blankTap.cancelsTouchesInView = false
        blankTap.delegate = context.coordinator
        textView.addGestureRecognizer(blankTap)

        textView.addObserver(context.coordinator, forKeyPath: "contentOffset", options: [.new], context: nil)
        return container
    }

    private func makeKeyboardToolbar(coordinator: Coordinator) -> UIToolbar {
        let toolbar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 360, height: 44))
        toolbar.barStyle = .black
        toolbar.tintColor = UIColor(StudioTheme.accent)

        let braces = UIBarButtonItem(title: "{ }", style: .plain, target: coordinator, action: #selector(Coordinator.insertBraces))
        let parens = UIBarButtonItem(title: "( )", style: .plain, target: coordinator, action: #selector(Coordinator.insertParens))
        let quote = UIBarButtonItem(title: "\"", style: .plain, target: coordinator, action: #selector(Coordinator.insertQuote))
        let spacer = UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil)
        let build = UIBarButtonItem(image: UIImage(systemName: "hammer.fill"), style: .plain, target: coordinator, action: #selector(Coordinator.runBuild))
        let done = UIBarButtonItem(title: "Done", style: .done, target: coordinator, action: #selector(Coordinator.dismissKeyboard))

        toolbar.items = [braces, parens, quote, spacer, build, done]
        toolbar.sizeToFit()
        return toolbar
    }

    func updateUIView(_ container: UIView, context: Context) {
        context.coordinator.parent = self
        guard let textView = context.coordinator.textView,
              let gutter = context.coordinator.gutter else { return }

        context.coordinator.gutterWidth?.constant = showsLineNumbers ? 36 : 0
        gutter.isHidden = !showsLineNumbers
        gutter.fontSize = max(9, fontSize - 2)

        let font = UIFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        if textView.font != font {
            textView.font = font
            context.coordinator.applyStyling()
        }

        if textView.text != text {
            context.coordinator.applyStyling()
        }

        if let request = pendingInsertion, request.id != context.coordinator.handledInsertionID {
            context.coordinator.handledInsertionID = request.id
            DispatchQueue.main.async {
                context.coordinator.insert(request.text, caretOffsetFromEnd: request.caretOffsetFromEnd)
                self.pendingInsertion = nil
            }
        }
    }

    static func dismantleUIView(_ uiView: UIView, coordinator: Coordinator) {
        coordinator.textView?.removeObserver(coordinator, forKeyPath: "contentOffset")
    }

    // MARK: Coordinator

    final class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
        var parent: CodeEditor
        weak var textView: UITextView?
        weak var gutter: LineNumberGutter?
        var gutterWidth: NSLayoutConstraint?
        var handledInsertionID: UUID?
        private var isApplyingStyling = false

        init(_ parent: CodeEditor) {
            self.parent = parent
        }

        func textViewDidChange(_ textView: UITextView) {
            guard !isApplyingStyling else { return }
            parent.text = textView.text ?? ""
            applyStyling()
            reportCursor()
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            reportCursor()
        }

        func applyStyling() {
            guard let textView else { return }
            let content = textView.text ?? ""
            let selected = textView.selectedRange
            let length = (content as NSString).length
            let location = min(selected.location, length)

            isApplyingStyling = true
            textView.attributedText = SyntaxHighlighter.attributedString(content, fontSize: parent.fontSize)
            textView.typingAttributes = SyntaxHighlighter.baseAttributes(fontSize: parent.fontSize)
            textView.selectedRange = NSRange(location: location, length: 0)
            isApplyingStyling = false

            gutter?.setNeedsDisplay()
        }

        func insert(_ string: String, caretOffsetFromEnd: Int) {
            guard let textView else { return }

            let content = textView.text ?? ""
            let wasFocused = textView.isFirstResponder
            var payload = string
            var baseLocation = textView.selectedRange.location

            // Tapping a snippet with no caret in the code appends it below the file.
            if !wasFocused {
                baseLocation = (content as NSString).length
                if !content.isEmpty, !content.hasSuffix("\n") {
                    payload = "\n" + string
                }
            }

            let nsContent = content as NSString
            let safeLocation = min(max(0, baseLocation), nsContent.length)
            let range = NSRange(location: safeLocation, length: 0)
            let updated = nsContent.replacingCharacters(in: range, with: payload)
            let payloadLength = (payload as NSString).length

            textView.becomeFirstResponder()
            textView.text = updated

            let end = safeLocation + payloadLength
            let caret = max(safeLocation, end - caretOffsetFromEnd)
            textView.selectedRange = NSRange(location: caret, length: 0)

            parent.text = updated
            applyStyling()
            reportCursor()
            textView.scrollRangeToVisible(NSRange(location: caret, length: 0))
        }

        @objc func insertBraces() {
            insert("{\n    \n}", caretOffsetFromEnd: 2)
        }

        @objc func insertParens() {
            insert("()", caretOffsetFromEnd: 1)
        }

        @objc func insertQuote() {
            insert("\"\"", caretOffsetFromEnd: 1)
        }

        @objc func runBuild() {
            parent.onBuild()
        }

        @objc func dismissKeyboard() {
            textView?.resignFirstResponder()
        }

        @objc func handleBlankAreaTap(_ recognizer: UITapGestureRecognizer) {
            guard let textView, textView.isFirstResponder else { return }

            // A tap in the empty space below the last line recedes the keyboard,
            // a tap on the code itself still moves the caret.
            let location = recognizer.location(in: textView)
            let layoutManager = textView.layoutManager
            let insetTop = textView.textContainerInset.top
            var textBottom = insetTop

            let length = textView.textStorage.length
            if length > 0, layoutManager.numberOfGlyphs > 0 {
                let glyph = layoutManager.glyphIndexForCharacter(at: length - 1)
                let fragment = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
                textBottom = fragment.maxY + insetTop
            }

            if location.y > textBottom - textView.contentOffset.y + 16 {
                textView.resignFirstResponder()
            }
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            true
        }

        func reportCursor() {
            guard let textView else { return }
            let content = textView.text ?? ""
            let nsContent = content as NSString
            let offset = min(textView.selectedRange.location, nsContent.length)
            let prefix = nsContent.substring(to: offset)
            let lines = prefix.components(separatedBy: "\n")
            let column = (lines.last ?? "").count + 1
            parent.onCursorChange(max(1, lines.count), column)
        }

        override func observeValue(
            forKeyPath keyPath: String?,
            of object: Any?,
            change: [NSKeyValueChangeKey: Any]?,
            context: UnsafeMutableRawPointer?
        ) {
            if keyPath == "contentOffset" {
                gutter?.setNeedsDisplay()
            } else {
                super.observeValue(forKeyPath: keyPath, of: object, change: change, context: context)
            }
        }
    }
}

// MARK: - Gutter

final class LineNumberGutter: UIView {
    weak var textView: UITextView?
    var fontSize: CGFloat = 11 {
        didSet { setNeedsDisplay() }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isUserInteractionEnabled = false
        contentMode = .redraw
        clipsToBounds = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ rect: CGRect) {
        guard let textView,
              textView.layoutManager.numberOfGlyphs > 0,
              let context = UIGraphicsGetCurrentContext() else { return }

        context.clear(bounds)

        let content = textView.text ?? ""
        guard !content.isEmpty else { return }

        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.monospacedDigitSystemFont(ofSize: fontSize, weight: .regular),
            .foregroundColor: UIColor.white.withAlphaComponent(0.26)
        ]

        let layoutManager = textView.layoutManager
        let insetTop = textView.textContainerInset.top
        let offsetY = textView.contentOffset.y
        let lines = content.components(separatedBy: "\n")
        var location = 0

        for (lineIndex, line) in lines.enumerated() {
            if location < textView.textStorage.length {
                let glyph = layoutManager.glyphIndexForCharacter(at: location)
                let fragment = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
                let number = "\(lineIndex + 1)"
                let size = (number as NSString).size(withAttributes: attributes)
                let y = fragment.origin.y + insetTop - offsetY

                if y > -24, y < bounds.height + 24 {
                    let frame = CGRect(
                        x: bounds.width - size.width - 8,
                        y: y + (fragment.height - size.height) / 2,
                        width: size.width,
                        height: size.height
                    )
                    (number as NSString).draw(in: frame, withAttributes: attributes)
                }
            }
            location += (line as NSString).length + 1
        }
    }
}
