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
            return NSTextGen(subString)
        }
        
        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else {
                return
            }
            
            text = textView.string
        }
    }
}

func NSTextGen(_ str: String) -> NSTextParagraph {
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
    
//    if let lists = checkListPatterns(str) {
//        let mutableString = NSMutableAttributedString(string: str, attributes: [.font: NSFont.systemFont(ofSize: 16)])
//        for list in lists{
//            mutableString.replaceCharacters(in: list.listRange, with: "・")
//            mutableString.addAttribute(
//                .foregroundColor,
//                value: NSColor.gray,
//                range: list.listRange
//            )
//        }
//        
//        if let patterns = checkHighlightPatterns(str) {
//            addAccentPatterns(attributedString: mutableString, patterns: patterns, type: .highlight)
//        }
//        if let patterns = checkItalicPatterns(str) {
//            addAccentPatterns(attributedString: mutableString, patterns: patterns, type: .italic)
//        }
//        return NSTextParagraph(attributedString: mutableString)
//    }
    
    if let lists = checkListsPatterns(str) {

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

//struct Lists {
//    let listRange: NSRange
//}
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
    
    enum list {
        static func lists(level: Int) -> String {
            let indentation = String(repeating: "\t", count: level)
            return #"^(\#(indentation))(-)\s+(.*)$"#
        }
    }
    
//    func lists(level: Int) -> String {
//        if level == 0 {
//            return #"^(-)\s+(.*)$"#
//        } else if level == 1 {
//            return #"^\t(-)\s+(.*)$"#
//        } else if level == 2 {
//            return #"^\t\t(-)\s+(.*)$"#
//        } else {
//            return #"^\t\t(-)\s+(.*)$"#
//        }
//    }
    // case checkbox = #"^(・[\s])\s+(.*)$"#
    // case strikethrough = /*主な取り消し線スタイル（NSUnderlineStyle）*/
}

//func checkListPatterns(_ str: String) -> [Lists]? {
//    let listPattern = MarkdownPattern.list.rawValue
//    let regex = try! NSRegularExpression(
//        pattern: listPattern,
//        options: [.anchorsMatchLines]
//    )
//    
//    let matches = regex.matches(
//        in: str,
//        range: str.fullNSRange
//    )
//    
//    let matchedlen: [Lists] = matches.compactMap { match in
//        guard let list = Range(match.range(at: 1), in: str) else {
//            return nil
//        }
//        return Lists(listRange: NSRange(list, in: str))
//    }
//    if matchedlen.isEmpty {
//        return nil
//    } else {
//        return matchedlen
//    }
//}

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

//func checkListsPatterns(_ str: String) -> [Lists]? {
//    let strlist: [String] = str.split(separator: "\n").map{String($0)}
//    var depth = [0, 1]
//    var returnedLists: [Lists] = []
//    var flag: Int?
//    
//    for strData in strlist {
//        outloop: for d in depth {
//            let listPattern = MarkdownPattern.list.lists(level: d)
//            let regex = try! NSRegularExpression(
//                pattern: listPattern,
//                options: [.anchorsMatchLines]
//            )
//            let matches = regex.matches(
//                in: strData,
//                range: str.fullNSRange
//            )
//            for match in matches {
//                if let range = Range(match.range(at: 1), in: str) {
//                    flag = d
//                    returnedLists.append(Lists(listRange: NSRange(range, in: str)))
//                    break outloop
//                }
//            }
//        }
//        
//        if let d = flag {
//            if d == 0 {
//                depth = [0, 1]
//            } else {
//                depth = [d-1, d, d+1]
//            }
//            flag = nil
//        } else {
//            depth = [0]
//            flag = nil
//        }
//    }
//}

func checkListsPatterns(_ str: String) -> [Lists]? {

    let pattern = #"^([ \t]*)(-)[ \t]+(.*)$"#

    let regex = try! NSRegularExpression(
        pattern: pattern,
        options: [.anchorsMatchLines]
    )

    let matches = regex.matches(
        in: str,
        range: str.fullNSRange
    )

    let nsString = str as NSString

    let results: [Lists] = matches.compactMap { match -> Lists? in

        guard
            let indentationSwiftRange = Range(
                match.range(at: 1),
                in: str
            )
        else {
            return nil
        }

        let indentation = String(str[indentationSwiftRange])

        let indentationColumns = indentation.reduce(into: 0) { columns, character in
            columns += character == "\t" ? 4 : 1
        }
        let level = indentationColumns / 4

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

