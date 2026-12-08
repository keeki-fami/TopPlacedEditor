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
            guard let string = textContentStorage.textStorage?.string, let newRange = Range(range, in: string) else {
                return nil
            }
            
            let subString = String(string[newRange])
            return NSTextGen(subString)
        }
        
        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else {
                return
            }
            
            text = textView.string
        }
        
        func textStorage(_ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorageEditActions, range editedRange: NSRange, changeInLength delta: Int) {
            print("finish")
        }
        
        func textStorage(_ textStorage: NSTextStorage, willProcessEditing editedMask: NSTextStorageEditActions, range editedRange: NSRange, changeInLength delta: Int) {
            print("start")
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
            
            let omissionRange = NSRange(location: title.sharpRange.location, length: title.sharpRange.length+1)
            mutableString.replaceCharacters(in: omissionRange, with: String(repeating: "\u{200B}", count: title.level))
            
            if let patterns = checkHighlightPatterns(str) {
                print("will called")
                addHighlightPatterns(attributedString: mutableString, patterns: patterns)
            }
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
        
        return NSTextParagraph(attributedString: mutableString)
        
    }
    
    if let lists = checkListPatterns(str) {
        let mutableString = NSMutableAttributedString(string: str, attributes: [.font: NSFont.systemFont(ofSize: 16)])
        for list in lists{
            mutableString.replaceCharacters(in: list.listRange, with: "・")
            mutableString.addAttribute(
                .foregroundColor,
                value: NSColor.gray,
                range: list.listRange
            )
        }
        if let patterns = checkHighlightPatterns(str) {
            addHighlightPatterns(attributedString: mutableString, patterns: patterns)
        }
        return NSTextParagraph(attributedString: mutableString)
    }
    
    if let patterns = checkHighlightPatterns(str) {
        print("will called")
        addHighlightPatterns(attributedString: mutableString, patterns: patterns)
    }
    
    return NSTextParagraph(attributedString: mutableString)
}

func addHighlightPatterns(attributedString: NSMutableAttributedString, patterns: [Highlights]) {
    for pattern in patterns {
        attributedString.addAttribute(
            .font,
            value: NSFont.boldSystemFont(ofSize: 16),
            range: pattern.contentRange
        )
        attributedString.replaceCharacters(in: pattern.leftRange, with: String(repeating: "\u{200B}", count: 2))
        attributedString.replaceCharacters(in: pattern.rightRange, with: String(repeating: "\u{200B}", count: 2))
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

struct Highlights {
    let contentRange: NSRange
    let leftRange: NSRange
    let rightRange: NSRange
}

struct Lists {
    let listRange: NSRange
}

struct Dots {
    let dotRange: NSRange
}

enum MarkdownPattern: String, CaseIterable {
    case title = #"^(#{1,6})\s+(.*)$"#
    case sharp = #"^(#{1,6})$"#
    case list = #"^(-)\s+(.*)$"#
    case highlight = #"(\*{2})(.+?)(\*{2})"#
    //    case checkbox = #"^(・[\s])\s+(.*)$"#
}

func checkListPatterns(_ str: String) -> [Lists]? {
    let listPattern = MarkdownPattern.list.rawValue
    let regex = try! NSRegularExpression(
        pattern: listPattern,
        options: [.anchorsMatchLines]
    )
    
    let matches = regex.matches(
        in: str,
        range: str.fullNSRange
    )
    
    let matchedlen: [Lists] = matches.compactMap { match in
        guard let list = Range(match.range(at: 1), in: str) else {
            return nil
        }
        return Lists(listRange: NSRange(list, in: str))
    }
    if matchedlen.isEmpty {
        return nil
    } else {
        return matchedlen
    }
}

func checkHighlightPatterns(_ str: String) -> [Highlights]? {
    let highlightPattern = MarkdownPattern.highlight.rawValue
    let regex = try! NSRegularExpression(
        pattern: highlightPattern,
        options: [.anchorsMatchLines]
    )
    
    let matches = regex.matches(
        in: str,
        range: str.fullNSRange
    )
    
    let matchedHighlight: [Highlights] = matches.compactMap { match in
        guard let contentRange = Range(match.range(at: 2), in: str),
              let leftRange = Range(match.range(at: 1), in: str),
              let rightRange = Range(match.range(at: 3), in: str) else {
            return nil
        }
        
        let contentStr = String(str[contentRange])
        let leftStr = String(str[leftRange])
        let rightStr = String(str[rightRange])
        
        return Highlights(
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

