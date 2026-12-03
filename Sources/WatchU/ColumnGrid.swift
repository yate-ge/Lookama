import SwiftUI

struct ColumnGrid: Layout {
    var columns: Int
    var spacing: CGFloat = 0
    var rowSpacing: CGFloat = 0

    private func columnWidth(in width: CGFloat) -> CGFloat {
        max(0, (width - spacing * CGFloat(columns - 1)) / CGFloat(columns))
    }

    private func rowHeights(_ subviews: Subviews, columnWidth: CGFloat) -> [CGFloat] {
        stride(from: 0, to: subviews.count, by: columns).map { start in
            subviews[start..<min(start + columns, subviews.count)]
                .map { $0.sizeThatFits(ProposedViewSize(width: columnWidth, height: nil)).height }
                .max() ?? 0
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ideal = (subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0) * CGFloat(columns)
            + spacing * CGFloat(columns - 1)
        let width = proposal.width.map { $0.isFinite ? $0 : ideal } ?? ideal
        let rows = rowHeights(subviews, columnWidth: columnWidth(in: width))
        return CGSize(width: width, height: rows.reduce(0, +) + rowSpacing * CGFloat(max(0, rows.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let column = columnWidth(in: bounds.width)
        var y = bounds.minY
        for (row, height) in rowHeights(subviews, columnWidth: column).enumerated() {
            let start = row * columns
            for index in start..<min(start + columns, subviews.count) {
                let x = bounds.minX + CGFloat(index - start) * (column + spacing)
                subviews[index].place(at: CGPoint(x: x + column / 2, y: y + height / 2), anchor: .center,
                                      proposal: ProposedViewSize(width: column, height: height))
            }
            y += height + rowSpacing
        }
    }
}
