import SwiftUI
import AppKit
//import Playgrounds
import Markdown

struct TextView: NSViewRepresentable {
    
    @Binding var text: String
    
    func makeNSView(context: Context) -> NSScrollView {
        let view = NSTextView.scrollableTextView()
        guard let textView = view.documentView as? NSTextView else {
            return view
        }
        
        
        textView.delegate = context.coordinator
        textView.font = NSFont.systemFont(ofSize: 16)
        textView.textColor = .labelColor

        textView.string = text
        
        textView.textStorage?.delegate = context.coordinator // これを読んだらいけた。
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
    
    class Coordinator: NSObject, NSTextViewDelegate, NSTextContentStorageDelegate, NSTextLayoutManagerDelegate, NSTextStorageDelegate {
        @Binding var text: String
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
        
        // カーソル位置を
        func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            let line = textView.textStorage
            let string = textView.string
            let range = textView.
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
                value: NSColor.gray,
                range: title.sharpRange
            )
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
        return NSTextParagraph(attributedString: mutableString)
    }
    return NSTextParagraph(attributedString: mutableString)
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
}

struct Sharps {
    let numString: String
    let level: Int
    let sharpRange: NSRange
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
    case checkbox = #"^(・[\s])\s+(.*)$"#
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
            contentRange: NSRange(titleRange, in: str)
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
    
    var body: some View {
        TextView(text: $text)
    }
}





