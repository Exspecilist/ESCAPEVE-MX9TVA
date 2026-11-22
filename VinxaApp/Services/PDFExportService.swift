// PDFExportService.swift
// Renders a Session to a PDF using UIGraphicsPDFRenderer.
// Returns a temporary file URL suitable for ShareLink / UIActivityViewController.

import UIKit

@MainActor
enum PDFExportService {

    static func export(session: Session) -> URL {
        let pageWidth: CGFloat  = 612   // US Letter
        let pageHeight: CGFloat = 792
        let margin: CGFloat     = 56

        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight))
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(sanitize(session.title))
            .appendingPathExtension("pdf")

        try? renderer.writePDF(to: url) { ctx in
            ctx.beginPage()
            var y: CGFloat = margin

            // ── Title ─────────────────────────────────────────────────
            y = draw(
                text: session.title,
                at: CGPoint(x: margin, y: y),
                width: pageWidth - margin * 2,
                font: .boldSystemFont(ofSize: 20),
                color: .black
            )
            y += 8

            // ── Date + duration ───────────────────────────────────────
            let meta = "\(session.createdAt.formatted(date: .long, time: .shortened))  ·  \(TimeFormat.mmss(session.duration))"
            y = draw(text: meta, at: CGPoint(x: margin, y: y),
                     width: pageWidth - margin * 2,
                     font: .systemFont(ofSize: 11), color: .darkGray)
            y += 16

            // Horizontal rule
            UIColor.lightGray.setStroke()
            let path = UIBezierPath()
            path.move(to: CGPoint(x: margin, y: y))
            path.addLine(to: CGPoint(x: pageWidth - margin, y: y))
            path.lineWidth = 0.5
            path.stroke()
            y += 16

            // ── AI Summary (if available) ─────────────────────────────
            if let summary = session.summaryText, !summary.isEmpty {
                y = draw(text: "Summary", at: CGPoint(x: margin, y: y),
                         width: pageWidth - margin * 2,
                         font: .boldSystemFont(ofSize: 13), color: .black)
                y += 4
                y = draw(text: summary, at: CGPoint(x: margin, y: y),
                         width: pageWidth - margin * 2,
                         font: .systemFont(ofSize: 11), color: .darkGray)
                y += 14

                let decisions = session.decisions
                if !decisions.isEmpty {
                    y = draw(text: "Decisions", at: CGPoint(x: margin, y: y),
                             width: pageWidth - margin * 2,
                             font: .boldSystemFont(ofSize: 13), color: .black)
                    y += 4
                    for d in decisions {
                        y = draw(text: "• \(d)", at: CGPoint(x: margin + 8, y: y),
                                 width: pageWidth - margin * 2 - 8,
                                 font: .systemFont(ofSize: 11), color: .darkText)
                        y += 2
                    }
                    y += 10
                }

                let items = session.actionItems
                if !items.isEmpty {
                    y = draw(text: "Action Items", at: CGPoint(x: margin, y: y),
                             width: pageWidth - margin * 2,
                             font: .boldSystemFont(ofSize: 13), color: .black)
                    y += 4
                    for item in items {
                        y = draw(text: "☐ \(item)", at: CGPoint(x: margin + 8, y: y),
                                 width: pageWidth - margin * 2 - 8,
                                 font: .systemFont(ofSize: 11), color: .darkText)
                        y += 2
                    }
                    y += 14
                }

                // Rule before transcript
                UIColor.lightGray.setStroke()
                let rule = UIBezierPath()
                rule.move(to: CGPoint(x: margin, y: y))
                rule.addLine(to: CGPoint(x: pageWidth - margin, y: y))
                rule.lineWidth = 0.5
                rule.stroke()
                y += 14
            }

            // ── Transcript ────────────────────────────────────────────
            y = draw(text: "Transcript", at: CGPoint(x: margin, y: y),
                     width: pageWidth - margin * 2,
                     font: .boldSystemFont(ofSize: 13), color: .black)
            y += 8

            let tsWidth: CGFloat = 42
            for line in session.lines {
                // Start a new page if needed
                if y > pageHeight - margin * 2 {
                    ctx.beginPage()
                    y = margin
                }

                // Timestamp column
                draw(text: TimeFormat.mmss(line.timestamp),
                     at: CGPoint(x: margin, y: y),
                     width: tsWidth,
                     font: .monospacedSystemFont(ofSize: 10, weight: .regular),
                     color: .gray)

                // Speaker + text column
                let xText = margin + tsWidth + 8
                let textWidth = pageWidth - xText - margin
                var lineText = line.text
                if let speaker = line.speaker {
                    lineText = "\(speaker): \(lineText)"
                }
                let newY = draw(text: lineText,
                                at: CGPoint(x: xText, y: y),
                                width: textWidth,
                                font: .systemFont(ofSize: 11),
                                color: .black)
                y = max(newY, y + 14) + 2
            }
        }

        return url
    }

    // MARK: - Helpers

    @discardableResult
    private static func draw(
        text: String,
        at point: CGPoint,
        width: CGFloat,
        font: UIFont,
        color: UIColor
    ) -> CGFloat {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color
        ]
        let boundingRect = (text as NSString).boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attrs,
            context: nil
        )
        (text as NSString).draw(in: CGRect(x: point.x, y: point.y,
                                           width: width, height: boundingRect.height),
                                withAttributes: attrs)
        return point.y + boundingRect.height
    }

    private static func sanitize(_ name: String) -> String {
        name.components(separatedBy: CharacterSet.alphanumerics.union(.init(charactersIn: " -")).inverted)
            .joined()
            .trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: " ", with: "_")
    }
}
