import SwiftUI
import AppKit
//import Playgrounds
import Markdown
import SwiftData

struct TextView: NSViewRepresentable {
    
    @Binding var text: String
    
    func makeNSView(context: Context) -> NSScrollView {
        let view = NSTextView.scrollableTextView()
        guard let textView = view.documentView as? NSTextView else {
            return view
        }
        
        
        textView.delegate = context.coordinator
        textView.font = NSFont.systemFont(ofSize: 16)
        textView.textColor = .textColor
        textView.backgroundColor = .textBackgroundColor
        
        textView.allowsUndo = true
        textView.usesAdaptiveColorMappingForDarkAppearance = true
        

        textView.string = text

        textView.textContentStorage?.delegate = context.coordinator
        textView.textLayoutManager?.delegate = context.coordinator

        return view
    }
    
    func updateNSView(_ nsView: NSViewType, context: Context) {
        guard let textView = nsView.documentView as? NSTextView else {
            return
        }
        
        if textView.string != text {
            textView.string = text
        }
    }
    
    func makeCoordinator() -> Coordinator {
        return Coordinator(text: $text)
    }
    
    class Coordinator: NSObject, NSTextViewDelegate, NSTextContentStorageDelegate, NSTextLayoutManagerDelegate {
        @Binding var text: String
        var oldRange: NSTextRange?
        init(text: Binding<String>) {
            _text = text
        }
        
        func textContentStorage(_ textContentStorage: NSTextContentStorage, textParagraphWith range: NSRange) -> NSTextParagraph? {
            guard
                let string = textContentStorage.textStorage?.string,
                let paragraphRange = Range(range, in: string)
            else {
                return nil
            }

            let subString = String(string[paragraphRange])
            let listDepth = effectiveListDepth(in: string as NSString, paragraphRange: range)
            return NSTextGen(subString, listDepth: listDepth)
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else {
                return
            }

            text = textView.string
            refreshFollowingListLines(in: textView)
        }

        func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            guard !textView.hasMarkedText() else {
                return false
            }
            switch commandSelector {
            case #selector(NSResponder.insertNewline(_:)):
                return handleListNewline(in: textView)
            case #selector(NSResponder.insertTab(_:)):
                return changeListDepth(in: textView, by: 1)
            case #selector(NSResponder.insertBacktab(_:)):
                return changeListDepth(in: textView, by: -1)
            default:
                return false
            }
        }

        /// 編集行より下に続くリスト行の深さ判定が変わりうるため、それらの行の NSTextParagraph を再生成させる
        private func refreshFollowingListLines(in textView: NSTextView) {
            guard
                let storage = textView.textStorage,
                let contentStorage = textView.textContentStorage
            else {
                return
            }
            let nsString = storage.string as NSString
            let location = min(textView.selectedRange().location, nsString.length)
            let currentRange = nsString.paragraphRange(for: NSRange(location: location, length: 0))

            var end = NSMaxRange(currentRange)
            while end < nsString.length {
                let nextRange = nsString.paragraphRange(for: NSRange(location: end, length: 0))
                guard rawListDepth(of: nsString.substring(with: nextRange)) != nil else {
                    break
                }
                end = NSMaxRange(nextRange)
            }

            let refreshRange = NSRange(location: currentRange.location, length: end - currentRange.location)
            guard refreshRange.length > 0 else {
                return
            }
            contentStorage.performEditingTransaction {
                storage.edited(.editedAttributes, range: refreshRange, changeInLength: 0)
            }
        }

        /// リスト行での改行: 同じ深さのリストを次行に自動挿入する。空のリスト行ではリストを終了する。
        private func handleListNewline(in textView: NSTextView) -> Bool {
            let nsString = textView.string as NSString
            let selection = textView.selectedRange()
            let line = lineInfo(in: nsString, at: selection.location)

            guard
                selection.location <= line.contentEnd,
                let depth = effectiveListDepth(in: nsString, paragraphRange: line.range)
            else {
                return false
            }

            // "\t" * depth + "-" + 空白 の後ろにカーソルがない場合は通常の改行
            let markerEnd = line.range.location + depth + 2
            guard selection.location >= markerEnd else {
                return false
            }

            let contentRange = NSRange(location: markerEnd, length: line.contentEnd - markerEnd)
            let content = nsString.substring(with: contentRange)

            if selection.length == 0 && content.trimmingCharacters(in: .whitespaces).isEmpty {
                // 空のリスト行: 許可される範囲内であれば深さを一つ下げる
                var previousDepth: Int? = nil
                if line.range.location > 0 {
                    let previousRange = nsString.paragraphRange(for: NSRange(location: line.range.location - 1, length: 0))
                    previousDepth = effectiveListDepth(in: nsString, paragraphRange: previousRange)
                }
                if depth > 0, isAllowedListDepth(depth - 1, previous: previousDepth) {
                    // 次の行がリストの場合、深さを下げた後も次の行の深さが許可される必要がある
                    let nextStart = NSMaxRange(line.range)
                    if nextStart < nsString.length {
                        let nextRange = nsString.paragraphRange(for: NSRange(location: nextStart, length: 0))
                        if let nextDepth = effectiveListDepth(in: nsString, paragraphRange: nextRange),
                           !isAllowedListDepth(nextDepth, previous: depth - 1) {
                            NSSound.beep()
                            return true
                        }
                    }
                    replaceText(
                        in: textView,
                        range: NSRange(location: line.range.location, length: 1),
                        with: "",
                        selection: NSRange(location: selection.location - 1, length: 0)
                    )
                    return true
                }

                // これ以上深さを下げられない（深さ0、または前行の深さ-1）場合: マーカーを削除してリストを終了する
                let lineContentRange = NSRange(location: line.range.location, length: line.contentEnd - line.range.location)
                replaceText(
                    in: textView,
                    range: lineContentRange,
                    with: "",
                    selection: NSRange(location: line.range.location, length: 0)
                )
                return true
            }

            let insertion = "\n" + String(repeating: "\t", count: depth) + "- "
            replaceText(
                in: textView,
                range: selection,
                with: insertion,
                selection: NSRange(location: selection.location + (insertion as NSString).length, length: 0)
            )
            return true
        }

        /// Tab / Shift+Tab でリストの深さを変更する。許可されない深さになる場合は何もしない。
        private func changeListDepth(in textView: NSTextView, by delta: Int) -> Bool {
            let nsString = textView.string as NSString
            let selection = textView.selectedRange()
            let line = lineInfo(in: nsString, at: selection.location)

            guard
                selection.location <= line.contentEnd,
                let depth = effectiveListDepth(in: nsString, paragraphRange: line.range)
            else {
                // リスト行でなければ通常の Tab 動作
                return false
            }

            let newDepth = depth + delta

            var previousDepth: Int? = nil
            if line.range.location > 0 {
                let previousRange = nsString.paragraphRange(for: NSRange(location: line.range.location - 1, length: 0))
                previousDepth = effectiveListDepth(in: nsString, paragraphRange: previousRange)
            }
            guard newDepth >= 0, isAllowedListDepth(newDepth, previous: previousDepth) else {
                NSSound.beep()
                return true
            }

            // 次の行がリストの場合、変更後も次の行の深さが許可される必要がある
            let nextStart = NSMaxRange(line.range)
            if nextStart < nsString.length {
                let nextRange = nsString.paragraphRange(for: NSRange(location: nextStart, length: 0))
                if let nextDepth = effectiveListDepth(in: nsString, paragraphRange: nextRange),
                   !isAllowedListDepth(nextDepth, previous: newDepth) {
                    NSSound.beep()
                    return true
                }
            }

            if delta > 0 {
                replaceText(
                    in: textView,
                    range: NSRange(location: line.range.location, length: 0),
                    with: "\t",
                    selection: NSRange(location: selection.location + 1, length: selection.length)
                )
            } else {
                replaceText(
                    in: textView,
                    range: NSRange(location: line.range.location, length: 1),
                    with: "",
                    selection: NSRange(location: max(selection.location - 1, line.range.location), length: selection.length)
                )
            }
            return true
        }

        private func lineInfo(in nsString: NSString, at location: Int) -> (range: NSRange, contentEnd: Int) {
            let range = nsString.paragraphRange(for: NSRange(location: min(location, nsString.length), length: 0))
            var contentEnd = NSMaxRange(range)
            while contentEnd > range.location {
                let character = nsString.character(at: contentEnd - 1)
                guard character == 0x0A || character == 0x0D else {
                    break
                }
                contentEnd -= 1
            }
            return (range, contentEnd)
        }

        /// TextStorage を Undo 可能な形で書き換える
        private func replaceText(in textView: NSTextView, range: NSRange, with string: String, selection: NSRange) {
            guard textView.shouldChangeText(in: range, replacementString: string) else {
                return
            }
            textView.textStorage?.replaceCharacters(in: range, with: string)
            textView.didChangeText()
            textView.setSelectedRange(selection)
        }
    }
}

// MARK: - List depth

/// 行がリスト（先頭タブ* + "-" + 空白）であれば、その深さ（先頭タブの数）を返す
func rawListDepth(of line: String) -> Int? {
    var depth = 0
    var index = line.startIndex
    while index < line.endIndex, line[index] == "\t" {
        depth += 1
        index = line.index(after: index)
    }
    guard index < line.endIndex, line[index] == "-" else {
        return nil
    }
    index = line.index(after: index)
    guard index < line.endIndex, line[index] == " " || line[index] == "\t" else {
        return nil
    }
    return depth
}

/// 前行の深さ previous に対して depth が許可されるか（CLAUDE.md「許可する深さについて」）
/// previous が nil（前行がリストでない）の場合は深さ0のみ許可する
func isAllowedListDepth(_ depth: Int, previous: Int?) -> Bool {
    guard let previous else {
        return depth == 0
    }
    let lower = previous > 0 ? previous - 1 : previous
    return (lower...(previous + 1)).contains(depth)
}

/// 連続する行それぞれについて、リストとして描画する深さを返す（許可されない行は nil = 通常テキスト）
func effectiveListDepths(of lines: [String]) -> [Int?] {
    var previous: Int? = nil
    return lines.map { line in
        guard let depth = rawListDepth(of: line), isAllowedListDepth(depth, previous: previous) else {
            previous = nil
            return nil
        }
        previous = depth
        return depth
    }
}

/// paragraphRange の行について、上に続くリスト行を遡って深さの妥当性を判定する
func effectiveListDepth(in string: NSString, paragraphRange: NSRange) -> Int? {
    let line = string.substring(with: paragraphRange)
    guard rawListDepth(of: line) != nil else {
        return nil
    }

    var lines = [line]
    var location = paragraphRange.location
    while location > 0 {
        let previousRange = string.paragraphRange(for: NSRange(location: location - 1, length: 0))
        let previousLine = string.substring(with: previousRange)
        guard rawListDepth(of: previousLine) != nil else {
            break
        }
        lines.insert(previousLine, at: 0)
        location = previousRange.location
    }

    return effectiveListDepths(of: lines).last ?? nil
}

func NSTextGen(_ str: String, listDepth: Int? = nil) -> NSTextParagraph {
    let mutableString = NSMutableAttributedString(string: str, attributes: [.font: NSFont.systemFont(ofSize: 16)])
    if let titles = checkTitlePatterns(str) {
        print("title: \(titles)")
        for title in titles {
            
            let ofSize: [CGFloat] = [26,24,22,20,18,16]
            var level: CGFloat = 16.0
            if (1...6) ~= title.level {
                level = ofSize[title.level-1]
            } else {
                level = 16
            }
            
            mutableString.addAttribute(
                .font,
                value: NSFont.systemFont(
                    ofSize: level,
                    weight: .bold
                ),
                range: title.contentRange
            )
            
            mutableString.addAttribute(
                .font,
                value: NSFont.systemFont(
                    ofSize: level,
                    weight: .bold
                ),
                range: title.sharpRange
            )
            
            mutableString.addAttribute(
                .foregroundColor,
                value: NSColor.clear,
                range: title.sharpRange
            )
            
            let omissionRange = NSRange(location: title.sharpRange.location, length: title.sharpRange.length + 1)
            mutableString.replaceCharacters(
                in: omissionRange,
                with: String(repeating: "\u{200B}", count: omissionRange.length)
            )
            
            if let patterns = checkHighlightPatterns(str) {
                print("will called")
                addAccentPatterns(attributedString: mutableString, patterns: patterns, type: .highlight)
            }
            if let patterns = checkItalicPatterns(str) {
                print("will called")
                addAccentPatterns(attributedString: mutableString, patterns: patterns, type: .italic)
            }
            applyStrikethrough(to: mutableString, in: str)
        }
        
        return NSTextParagraph(attributedString: mutableString)
    }
    
    if let sharps = checkSharpPatterns(str) {
        print("sharps: \(sharps)")
        let mutableString = NSMutableAttributedString(string: str, attributes: [.font: NSFont.systemFont(ofSize: 16)])
        for sharp in sharps {
            let ofSize: [CGFloat] = [26,24,22,20,18,16]
            var level: CGFloat = 16.0
            if (1...6) ~= sharp.level {
                level = ofSize[sharp.level-1]
            } else {
                level = 16
            }
            mutableString.addAttribute(
                .font,
                value: NSFont.systemFont(
                    ofSize: level,
                    weight: .bold
                ),
                range: sharp.sharpRange
            )
            mutableString.addAttribute(
                .foregroundColor,
                value: NSColor.gray,
                range: sharp.sharpRange
            )
            
        }
        
        applyStrikethrough(to: mutableString, in: str)
        
        return NSTextParagraph(attributedString: mutableString)
        
    }
    
    // 深さが許可されていないリスト行は listDepth が nil となり、通常テキストとして描画する
    if listDepth != nil, let lists = checkListsPatterns(str) {

        let mutableString = NSMutableAttributedString(
            string: str,
            attributes: [.font: NSFont.systemFont(ofSize: 16)]
        )

        for list in lists {

            mutableString.replaceCharacters(
                in: list.indentationRange,
                with: String(repeating: "\u{200B}", count: list.indentationRange.length)
            )

            applyListIndent(
                attributedString: mutableString,
                list: list
            )

            mutableString.replaceCharacters(
                in: list.listRange,
                with: "•"
            )

            mutableString.addAttribute(
                .foregroundColor,
                value: NSColor.gray,
                range: list.listRange
            )
        }

        if let patterns = checkHighlightPatterns(str) {
            addAccentPatterns(
                attributedString: mutableString,
                patterns: patterns,
                type: .highlight
            )
        }

        if let patterns = checkItalicPatterns(str) {
            addAccentPatterns(
                attributedString: mutableString,
                patterns: patterns,
                type: .italic
            )
        }
        applyStrikethrough(to: mutableString, in: str)

        return NSTextParagraph(
            attributedString: mutableString
        )
    }
    if let patterns = checkHighlightPatterns(str) {
        print("will called")
        addAccentPatterns(attributedString: mutableString, patterns: patterns, type: .highlight)
    }
    if let patterns = checkItalicPatterns(str) {
        print("will called")
        addAccentPatterns(attributedString: mutableString, patterns: patterns, type: .italic)
    }
    applyStrikethrough(to: mutableString, in: str)
    
    
    return NSTextParagraph(attributedString: mutableString)
}

func applyListIndent(
    attributedString: NSMutableAttributedString,
    list: Lists
) {

    let indentWidth: CGFloat = 20

    let paragraphStyle = NSMutableParagraphStyle()

    // 先頭行のインデント
    paragraphStyle.firstLineHeadIndent =
        CGFloat(list.level) * indentWidth

    // 2行目以降のインデント
    paragraphStyle.headIndent =
        CGFloat(list.level + 1) * indentWidth

    attributedString.addAttribute(
        .paragraphStyle,
        value: paragraphStyle,
        range: list.lineRange
    )
}

func addAccentPatterns(attributedString: NSMutableAttributedString, patterns: [Accent], type: MarkdownPattern) {
    for pattern in patterns {
        switch type {
        case .highlight:
            attributedString.addAttribute(
                .font,
                value: NSFont.boldSystemFont(ofSize: 16),
                range: pattern.contentRange
            )
            attributedString.replaceCharacters(in: pattern.leftRange, with: String(repeating: "\u{200B}", count: 2))
            attributedString.replaceCharacters(in: pattern.rightRange, with: String(repeating: "\u{200B}", count: 2))
        case .italic:
            let baseFont = NSFont.systemFont(ofSize: 16)
            let italicDescriptor = baseFont.fontDescriptor.withSymbolicTraits(.italic)
            let italicFont = NSFont(descriptor: italicDescriptor, size: 16) ?? baseFont
            attributedString.addAttribute(
                .font,
                value: italicFont,
                range: pattern.contentRange
            )
            attributedString.replaceCharacters(in: pattern.leftRange, with: String(repeating: "\u{200B}", count: 1))
            attributedString.replaceCharacters(in: pattern.rightRange, with: String(repeating: "\u{200B}", count: 1))
        case .strikethrough:
            attributedString.addAttribute(
                .strikethroughStyle,
                value: NSUnderlineStyle.single.rawValue,
                range: pattern.contentRange
            )
            attributedString.replaceCharacters(in: pattern.leftRange, with: String(repeating: "\u{200B}", count: 2))
            attributedString.replaceCharacters(in: pattern.rightRange, with: String(repeating: "\u{200B}", count: 2))
        default:
            print("")
            
        }
    }
    print("addHigilightPatterns is called")
}

extension NSString {
    var fullNSRange: NSRange {
        NSRange(location: 0, length: self.length)
    }
}

struct Lines {
    let numString: String
    let level: Int
    let sharpRange: NSRange
    let contentRange: NSRange
    let allRange: NSRange
}

struct Sharps {
    let numString: String
    let level: Int
    let sharpRange: NSRange
}

struct Accent {
    let contentRange: NSRange
    let leftRange: NSRange
    let rightRange: NSRange
}

struct Lists {
    let listRange: NSRange
    let level: Int
    let indentationRange: NSRange
    let lineRange: NSRange
}

struct Dots {
    let dotRange: NSRange
}

enum MarkdownPattern: String, CaseIterable {
    case title = #"^(#{1,6})\s+(.*)$"#
    case sharp = #"^(#{1,6})$"#
    case highlight = #"(\*{2})([^*]+?)(\*{2})"#
    case italic = #"(\_{1})([^*]+?)(\_{1})"#
    case strikethrough = #"~~([^~\n]+?)~~"#
    case list = #"^(\t*)(-)[ \t]+(.*)$"#

    // case checkbox = #"^(・[\s])\s+(.*)$"#
    // case strikethrough = /*主な取り消し線スタイル（NSUnderlineStyle）*/
}

func checkItalicPatterns(_ str: String) -> [Accent]? {
    let highlightPattern = MarkdownPattern.italic.rawValue
    let regex = try! NSRegularExpression(
        pattern: highlightPattern,
        options: [.anchorsMatchLines]
    )
    
    let matches = regex.matches(
        in: str,
        range: str.fullNSRange
    )
    
    let matchedHighlight: [Accent] = matches.compactMap { match in
        guard let contentRange = Range(match.range(at: 2), in: str),
              let leftRange = Range(match.range(at: 1), in: str),
              let rightRange = Range(match.range(at: 3), in: str) else {
            return nil
        }
        
        return Accent(
            contentRange: NSRange(contentRange, in: str),
            leftRange: NSRange(leftRange, in: str),
            rightRange: NSRange(rightRange, in: str)
        )
    }
    
    if matchedHighlight.isEmpty {
        return nil
    } else {
        return matchedHighlight
    }
}

func checkHighlightPatterns(_ str: String) -> [Accent]? {
    let highlightPattern = MarkdownPattern.highlight.rawValue
    let regex = try! NSRegularExpression(
        pattern: highlightPattern,
        options: [.anchorsMatchLines]
    )
    
    let matches = regex.matches(
        in: str,
        range: str.fullNSRange
    )
    
    let matchedHighlight: [Accent] = matches.compactMap { match in
        guard let contentRange = Range(match.range(at: 2), in: str),
              let leftRange = Range(match.range(at: 1), in: str),
              let rightRange = Range(match.range(at: 3), in: str) else {
            return nil
        }
        
        return Accent(
            contentRange: NSRange(contentRange, in: str),
            leftRange: NSRange(leftRange, in: str),
            rightRange: NSRange(rightRange, in: str)
        )
    }
    
    if matchedHighlight.isEmpty {
        return nil
    } else {
        return matchedHighlight
    }
}

func checkListsPatterns(_ str: String) -> [Lists]? {

    // 深さはタブ文字の数で表す（rawListDepth と同じ規則）
    let regex = try! NSRegularExpression(
        pattern: MarkdownPattern.list.rawValue,
        options: [.anchorsMatchLines]
    )

    let matches = regex.matches(
        in: str,
        range: str.fullNSRange
    )

    let nsString = str as NSString

    let results: [Lists] = matches.compactMap { match -> Lists? in

        let level = match.range(at: 1).length

        let listRange = match.range(at: 2)
        let indentationRange = match.range(at: 1)
        let lineRange = nsString.paragraphRange(
            for: NSRange(location: match.range.location, length: 0)
        )

        return Lists(
            listRange: listRange,
            level: level,
            indentationRange: indentationRange,
            lineRange: lineRange
        )
    }

    return results.isEmpty ? nil : results
}

func applyStrikethrough(to attributedString: NSMutableAttributedString, in string: String) {
    guard let patterns = checkStrikethroughPatterns(string) else {
        return
    }
    addAccentPatterns(
        attributedString: attributedString,
        patterns: patterns,
        type: .strikethrough
    )
}

func checkStrikethroughPatterns(_ string: String) -> [Accent]? {
    let regex = try! NSRegularExpression(
        pattern: MarkdownPattern.strikethrough.rawValue
    )
    let nsString = string as NSString
    let matches = regex.matches(
        in: string,
        range: nsString.fullNSRange
    )

    let patterns = matches.map { match in
        let contentRange = match.range(at: 1)
        return Accent(
            contentRange: contentRange,
            leftRange: NSRange(location: match.range.location, length: 2),
            rightRange: NSRange(location: NSMaxRange(contentRange), length: 2)
        )
    }
    return patterns.isEmpty ? nil : patterns
}

func checkTitlePatterns(_ str: String) -> [Lines]? {
    let titlePattern = MarkdownPattern.title.rawValue
    let regex = try! NSRegularExpression(
        pattern: titlePattern,
        options: [.anchorsMatchLines]
    )
    
    let matches = regex.matches(
        in: str,
        range: str.fullNSRange
    )
    
    let matchedlen: [Lines] = matches.compactMap { match in
        guard let sharpRange = Range(match.range(at: 1), in: str) else {
            return nil
        }
        guard let titleRange = Range(match.range(at: 2), in: str) else {
            return nil
        }
        guard let allRange = Range(match.range, in: str) else {
            return nil
        }
        let numString = String(str[sharpRange])
        var count = 0
        for i in numString {
            if i == "#" {
                count += 1
            } else {
                break
            }
        }
        return Lines(
            numString: numString,
            level: count,
            sharpRange: NSRange(sharpRange, in: str),
            contentRange: NSRange(titleRange, in: str),
            allRange: NSRange(allRange, in: str)
        )
    }
    if matchedlen.isEmpty {
        return nil
    } else {
        return matchedlen
    }
}

func checkSharpPatterns(_ str: String) -> [Sharps]? {
    
    let sharpPattern = MarkdownPattern.sharp.rawValue
//    let titlePattern = MarkdownPattern.title.rawValue
    let regex = try! NSRegularExpression(
        pattern: sharpPattern,
        options: [.anchorsMatchLines]
    )
    
    let matches = regex.matches(
        in: str,
        range: str.fullNSRange
    )
    
    let matchedSharp: [Sharps] = matches.compactMap { match in
        guard let sharpRange = Range(match.range(at: 1), in: str) else {
            return nil
        }
        let numString = String(str[sharpRange])
        var count = 0
        for i in numString {
            if i == "#" {
                count += 1
            } else {
                break
            }
        }
        return Sharps(
            numString: numString,
            level: count,
            sharpRange: NSRange(sharpRange, in: str)
        )
    }
    
    if matchedSharp.isEmpty {
        return nil
    } else {
        return matchedSharp
    }
}



struct ContentView: View {
    @State private var window: NSWindow?
    @State var text = ""
    @State private var parsedText = Document(parsing: "")
    @State private var id = UUID()
    @Environment(\.modelContext) var modelContext
    @Environment(\.scenePhase) var scenePhase
    @State private var textData: TextModel?
    @Query var data: [TextModel]
    
    var body: some View {
        NavigationSplitView {
            List {
                ForEach(data) { f in
                    SwiftUI.Text("\(f.id)")
                    SwiftUI.Text("\(f.text)")
                }
            }
        } detail: {
        TextView(text: $text)
                .onChange(of: text) {
                    print("text: \(text)")
                }
            .onDisappear {
                // ウインドウが閉じた時の処理
                print("text: \(text)")
                let model = TextModel(id: UUID(), text: text)
                if let textdata = textData {
                    modelContext.delete(textdata)
                }
                modelContext.insert(model)
            }
            .onAppear() {
                print(data)
                if let singleData = data.first {
                    print("data: \(singleData.text)")
                    textData = singleData
                    text = singleData.text
                } else {
                    text = ""
                }
            }
        }
        .padding([.leading], 7)
    }
    
}


@Model
class TextModel {
    var text: String
    var id: UUID
    init(id: UUID, text: String) {
        self.text = text
        self.id = id
    }
}

