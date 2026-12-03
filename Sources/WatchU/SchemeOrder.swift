import CoreGraphics

enum SchemeOrder {
    static func sorted(_ avatars: [Avatar], by order: [String]) -> [Avatar] {
        let rank = Dictionary(order.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: { first, _ in first })
        return avatars.enumerated()
            .sorted { (rank[$0.element.id] ?? order.count, $0.offset) < (rank[$1.element.id] ?? order.count, $1.offset) }
            .map(\.element)
    }

    static func merged(listed: [String], into order: [String]) -> [String] {
        let names = Set(listed)
        var rest = listed[...]
        var result: [String] = []
        var placed = Set<String>()
        for id in order {
            if !names.contains(id) {
                if placed.insert(id).inserted { result.append(id) }
            } else if let next = rest.popFirst() {
                result.append(next)
            }
        }
        return result + rest
    }
}

struct SchemeGrid: Equatable {
    var columns: Int
    var width: CGFloat
    var cardHeight: CGFloat
    var thumbnailHeight: CGFloat
    var count: Int

    static let columnSpacing: CGFloat = 14
    static let rowSpacing: CGFloat = 16
    private static let leadingCells = 1

    var cardWidth: CGFloat { (width - Self.columnSpacing * CGFloat(columns - 1)) / CGFloat(max(columns, 1)) }
    private var columnStep: CGFloat { cardWidth + Self.columnSpacing }
    private var rowStep: CGFloat { cardHeight + Self.rowSpacing }
    var isUsable: Bool { columns > 0 && count > 0 && cardWidth > 0 && cardHeight > 0 && thumbnailHeight > 0 }

    func thumbnail(at index: Int) -> CGRect {
        let cell = index + Self.leadingCells
        return CGRect(x: CGFloat(cell % columns) * columnStep, y: CGFloat(cell / columns) * rowStep,
                      width: cardWidth, height: thumbnailHeight)
    }

    func index(at point: CGPoint) -> Int? {
        guard isUsable, point.x >= 0, point.y >= 0 else { return nil }
        let column = Int(point.x / columnStep), row = Int(point.y / rowStep)
        let index = row * columns + column - Self.leadingCells
        guard column < columns, index >= 0, index < count, thumbnail(at: index).contains(point) else { return nil }
        return index
    }

    func destination(for center: CGPoint) -> Int {
        guard isUsable else { return 0 }
        let column = min(max(Int((center.x + Self.columnSpacing / 2) / columnStep), 0), columns - 1)
        let row = min(max(Int(((center.y + Self.rowSpacing / 2) / rowStep).rounded(.down)), 0),
                      (count - 1 + Self.leadingCells) / columns)
        return min(max(row * columns + column - Self.leadingCells, 0), count - 1)
    }
}
