import CoreGraphics
import CoreText
import Foundation

/// A one-page PDF shaped like a real one with a broken text layer: its Type 3 font draws Helvetica's outlines, but
/// codes are given out in order of first use and named a, b, c… with no Unicode map, so the page looks right while
/// its own text reads as nonsense ("abcdbefghf ijkbfgkbcdb").
enum BrokenTextPDF {
    static func make(_ lines: [String]) -> Data {
        let font = CTFontCreateWithName("Helvetica" as CFString, 1000, nil)
        let names = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ").map(String.init)
        let firstCode = 0x41
        var characters: [Character] = []
        for character in lines.joined() where character != " " && !characters.contains(character) {
            characters.append(character)
        }
        precondition(characters.count <= names.count, "Too many different characters for the made-up font")

        func glyph(_ character: Character) -> CGGlyph {
            var units = Array(String(character).utf16)
            var glyphs = [CGGlyph](repeating: 0, count: units.count)
            CTFontGetGlyphsForCharacters(font, &units, &glyphs, units.count)
            return glyphs[0]
        }
        func advance(_ character: Character) -> Int {
            var glyph = glyph(character)
            var size = CGSize.zero
            CTFontGetAdvancesForGlyphs(font, .horizontal, &glyph, &size, 1)
            return Int(size.width.rounded())
        }
        func procedure(_ character: Character) -> String {
            var operators = "\(advance(character)) 0 d0\n"
            guard let path = CTFontCreatePathForGlyph(font, glyph(character), nil) else { return operators }
            func written(_ point: CGPoint) -> String { String(format: "%.1f %.1f", point.x, point.y) }
            var current = CGPoint.zero
            path.applyWithBlock { element in
                let points = element.pointee.points
                switch element.pointee.type {
                case .moveToPoint:
                    operators += "\(written(points[0])) m\n"
                    current = points[0]
                case .addLineToPoint:
                    operators += "\(written(points[0])) l\n"
                    current = points[0]
                case .addQuadCurveToPoint:
                    let control = points[0], end = points[1]
                    let first = CGPoint(x: current.x + 2 / 3 * (control.x - current.x), y: current.y + 2 / 3 * (control.y - current.y))
                    let second = CGPoint(x: end.x + 2 / 3 * (control.x - end.x), y: end.y + 2 / 3 * (control.y - end.y))
                    operators += "\(written(first)) \(written(second)) \(written(end)) c\n"
                    current = end
                case .addCurveToPoint:
                    operators += "\(written(points[0])) \(written(points[1])) \(written(points[2])) c\n"
                    current = points[2]
                case .closeSubpath:
                    operators += "h\n"
                @unknown default:
                    break
                }
            }
            return operators + "f\n"
        }

        var content = "BT\n/F1 20 Tf\n"
        for (index, line) in lines.enumerated() {
            content += "1 0 0 1 50 \(750 - index * 40) Tm\n["
            for character in line {
                content += character == " "
                    ? " -\(advance(" ")) "
                    : String(format: "<%02X>", firstCode + characters.firstIndex(of: character)!)
            }
            content += "] TJ\n"
        }
        content += "ET\n"

        let used = characters.indices.map { names[$0] }
        var objects = [
            "<< /Type /Catalog /Pages 2 0 R >>",
            "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
            "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << /Font << /F1 5 0 R >> >> /Contents 4 0 R >>",
            "<< /Length \(content.utf8.count) >>\nstream\n\(content)endstream",
            """
            << /Type /Font /Subtype /Type3 /FontBBox [-200 -300 1200 1000] /FontMatrix [0.001 0 0 0.001 0 0] \
            /CharProcs << \(used.enumerated().map { "/\($1) \(6 + $0) 0 R" }.joined(separator: " ")) >> \
            /Encoding << /Type /Encoding /Differences [\(firstCode) \(used.map { "/\($0)" }.joined(separator: " "))] >> \
            /FirstChar \(firstCode) /LastChar \(firstCode + characters.count - 1) \
            /Widths [\(characters.map { String(advance($0)) }.joined(separator: " "))] >>
            """,
        ]
        for character in characters {
            let operators = procedure(character)
            objects.append("<< /Length \(operators.utf8.count) >>\nstream\n\(operators)endstream")
        }

        var pdf = "%PDF-1.4\n"
        var offsets: [Int] = []
        for (index, object) in objects.enumerated() {
            offsets.append(pdf.utf8.count)
            pdf += "\(index + 1) 0 obj\n\(object)\nendobj\n"
        }
        let xref = pdf.utf8.count
        pdf += "xref\n0 \(objects.count + 1)\n0000000000 65535 f \n" + offsets.map { String(format: "%010d 00000 n \n", $0) }.joined()
        pdf += "trailer\n<< /Size \(objects.count + 1) /Root 1 0 R >>\nstartxref\n\(xref)\n%%EOF\n"
        return Data(pdf.utf8)
    }
}
