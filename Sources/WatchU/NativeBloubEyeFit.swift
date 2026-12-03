import CoreGraphics

enum NativeBloubEyeFit {
    static func offset(shape: String) -> CGPoint {
        offsets[shape] ?? .zero
    }

    private static let offsets: [String: CGPoint] = [
        "capsule": CGPoint(x: -0.044766, y: 0.077537),
        "cercle": CGPoint(x: 0, y: 0),
        "galet": CGPoint(x: -0.011836, y: 0.020501),
        "goutte": CGPoint(x: -0.017095, y: 0.029609),
        "hexagone": CGPoint(x: 0, y: 0),
        "nuage": CGPoint(x: -0.017075, y: 0.029574),
        "squircle": CGPoint(x: 0, y: 0),
        "triangle": CGPoint(x: -0.003002, y: 0.0052),
        "caca": CGPoint(x: 0, y: 0.17)
    ]
}
