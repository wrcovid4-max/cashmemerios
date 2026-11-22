import Foundation
import PDFKit
import UIKit

/// Marks drawn on top of a generated memo — a note, a tick, a cross, and pen / highlighter strokes
/// that arrive from the Android app.
///
/// Stored as coordinates rather than as a flattened PDF. The memo is re-rendered
/// from Core Data every time it is opened, so a saved image would go stale the
/// moment a line item changed. Positions are fractions of the page box, which
/// means a mark keeps its place even when the memo grows a row and the page gets
/// taller.
struct MemoMarkup: Codable, Equatable {
    struct Mark: Codable, Equatable, Identifiable {
        enum Kind: String, Codable {
            case text, check, cross, pen, highlight
        }

        var id = UUID()
        var pageIndex: Int
        /// 0…1 across the page, left to right.
        var x: Double
        /// 0…1 up the page, bottom to top — PDF coordinates, not screen ones.
        var y: Double
        var kind: Kind
        var text: String = ""
        /// Pen and highlighter only: the stroke as flattened page fractions `[x0, y0, x1, y1, …]`
        /// (same bottom-up `y` as `x`/`y` above). Optional so markup saved before strokes existed still decodes.
        var points: [Double]? = nil
        /// Pen and highlighter only: ARGB colour (highlights carry their own alpha).
        var colourARGB: UInt32? = nil
        /// Pen and highlighter only: stroke width as a fraction of the page width.
        var strokeWidth: Double? = nil
    }

    var marks: [Mark] = []

    var isEmpty: Bool { marks.isEmpty }

    // MARK: - Storage

    static func decode(_ json: String?) -> MemoMarkup {
        guard
            let json = json,
            let data = json.data(using: .utf8),
            let decoded = try? JSONDecoder().decode(MemoMarkup.self, from: data)
        else { return MemoMarkup() }
        return decoded
    }

    func encoded() -> String? {
        guard !marks.isEmpty else { return nil }
        guard let data = try? JSONEncoder().encode(self) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    // MARK: - Drawing

    /// Replaces whatever marks are on the document with these.
    ///
    /// Every free-text annotation is cleared first. The generated memo carries
    /// none of its own, so anything found is a mark from a previous pass.
    func apply(to document: PDFDocument) {
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index) else { continue }
            // The generated memo carries no free text or ink of its own, so any found is from a previous pass.
            for annotation in page.annotations where annotation.type == "FreeText" || annotation.type == "Ink" {
                page.removeAnnotation(annotation)
            }
        }

        for mark in marks {
            guard
                mark.pageIndex >= 0, mark.pageIndex < document.pageCount,
                let page = document.page(at: mark.pageIndex)
            else { continue }
            page.addAnnotation(Self.annotation(for: mark, on: page))
        }
    }

    static func annotation(for mark: Mark, on page: PDFPage) -> PDFAnnotation {
        let box = page.bounds(for: .mediaBox)
        if mark.kind == .pen || mark.kind == .highlight, let ink = inkAnnotation(for: mark, in: box) { return ink }
        let size = mark.kind == .text
            ? CGSize(width: 200, height: 28)
            : CGSize(width: 34, height: 34)

        let bounds = CGRect(
            x: box.minX + CGFloat(mark.x) * box.width - size.width / 2,
            y: box.minY + CGFloat(mark.y) * box.height - size.height / 2,
            width: size.width,
            height: size.height
        )

        let annotation = PDFAnnotation(bounds: bounds, forType: .freeText, withProperties: nil)
        annotation.contents = displayText(for: mark)
        annotation.font = UIFont.systemFont(
            ofSize: mark.kind == .text ? 13 : 24,
            weight: mark.kind == .text ? .medium : .bold
        )
        annotation.fontColor = colour(for: mark.kind)
        // Transparent, so a mark sits on the memo rather than blocking it out.
        annotation.color = .clear
        return annotation
    }

    /// A pen / highlighter stroke as a PDF ink annotation. The path is relative to the annotation's
    /// bounds, so the bounds are the stroke's bounding box (padded by the line width).
    private static func inkAnnotation(for mark: Mark, in box: CGRect) -> PDFAnnotation? {
        guard let flat = mark.points, flat.count >= 4 else { return nil }
        let argb = mark.colourARGB ?? (mark.kind == .highlight ? 0x66FFEB3B : 0xFF000000)
        let colour = UIColor(
            red: CGFloat((argb >> 16) & 0xFF) / 255,
            green: CGFloat((argb >> 8) & 0xFF) / 255,
            blue: CGFloat(argb & 0xFF) / 255,
            alpha: CGFloat((argb >> 24) & 0xFF) / 255
        )
        let lineWidth = max(1, CGFloat(mark.strokeWidth ?? (mark.kind == .highlight ? 0.03 : 0.004)) * box.width)

        let pagePoints: [CGPoint] = stride(from: 0, to: flat.count - 1, by: 2).map { i in
            CGPoint(x: box.minX + CGFloat(flat[i]) * box.width, y: box.minY + CGFloat(flat[i + 1]) * box.height)
        }
        let xs = pagePoints.map(\.x), ys = pagePoints.map(\.y)
        let pad = lineWidth
        let bounds = CGRect(
            x: (xs.min() ?? 0) - pad, y: (ys.min() ?? 0) - pad,
            width: (xs.max() ?? 0) - (xs.min() ?? 0) + 2 * pad,
            height: (ys.max() ?? 0) - (ys.min() ?? 0) + 2 * pad
        )

        let path = UIBezierPath()
        for (index, point) in pagePoints.enumerated() {
            let local = CGPoint(x: point.x - bounds.minX, y: point.y - bounds.minY)
            index == 0 ? path.move(to: local) : path.addLine(to: local)
        }
        path.lineCapStyle = .round
        path.lineJoinStyle = .round

        let annotation = PDFAnnotation(bounds: bounds, forType: .ink, withProperties: nil)
        annotation.color = colour
        let border = PDFBorder()
        border.lineWidth = lineWidth
        annotation.border = border
        annotation.add(path)
        return annotation
    }

    private static func displayText(for mark: Mark) -> String {
        switch mark.kind {
        case .text: return mark.text
        case .check: return "✓"
        case .cross: return "✗"
        case .pen, .highlight: return ""
        }
    }

    private static func colour(for kind: Mark.Kind) -> UIColor {
        switch kind {
        case .text: return .black
        case .check: return UIColor(red: 0.11, green: 0.60, blue: 0.16, alpha: 1)
        case .cross: return UIColor(red: 0.70, green: 0.15, blue: 0.12, alpha: 1)
        case .pen, .highlight: return .black
        }
    }
}
