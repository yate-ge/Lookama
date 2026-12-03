#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
mkdir -p .shots
work=$(mktemp -d .shots/pointer-reference.XXXXXX)
trap 'rm -r -- "$work"' EXIT
src=../Sources/WatchU
block() {
  sed -n "/^$2[: {]/,/^}/p" "$src/$1.swift"
}
{
  cat <<'SWIFT'
import Foundation
import CoreGraphics
enum InteractionGaze: Equatable { case pointer(CGPoint), relative(CGPoint) }
enum Drowsiness {
    enum Strength { case strong, medium, weak }
    enum WakingStyle { case startled, slow, dazed }
}
enum MouseGazeSampler { struct Sample { var point: CGPoint; var didInteract: Bool } }
SWIFT
  block Avatar 'enum EyeExpression'
  block EyeCover 'enum ExpressionSymbol'
  block InteractionState 'struct InteractionPose'
  block InteractionState 'enum GazeReason'
  block InteractionState 'enum InteractionIdle'
  block Interaction 'struct GazeRandom'
  block Interaction 'enum GazeDrift'
  block Attention 'struct Teasing'
  block Attention 'struct Response'
  block Attention 'enum ResponseTrigger'
  block Attention 'struct Responses'
  block Attention 'struct Spirit'
  echo 'enum NativeBloubEngine {'
  sed -n '/^    static func noise(/,/^    }/p' "$src/NativeBloubEngine.swift"
  echo '}'
  cat "$src/MouseInteraction.swift"
  cat <<'SWIFT'
for mode in ["poke", "shake"] {
    var mouse = MouseInteraction(random: GazeRandom(seed: 74), at: 0)
    var spirit = Spirit(at: 0)
    var responses = Responses(random: GazeRandom(seed: 78))
    var previous = ""
    var hash: UInt32 = 2166136261
    var transitions: [String] = []
    func quantized(_ value: Double) -> String { String(Int((value * 100000).rounded())) }
    for tick in 0...2160 {
        let now = Double(tick) / 60
        if mode == "poke", tick <= 600, tick % 15 == 0 {
            spirit.note(.strong, at: now)
            responses.liveliness = spirit.effective(at: now, drowsiness: 0)
            mouse.click(at: CGPoint(x: 12, y: 9), time: now, tracksPointer: true,
                        onCharacter: true, responses: &responses)
        }
        if mode == "shake", tick <= 450, tick % 8 == 0 {
            let point = CGPoint(x: tick % 16 == 0 ? 90 : 10, y: 60)
            let shook = mouse.sample(.init(point: point, didInteract: true),
                                     dragging: false, keepsClickOnExit: false, at: now)
            spirit.note(shook ? .strong : .weak, at: now)
        }
        let pose = mouse.pose(at: now)
        let phase = String(describing: mouse.phase)
        if phase != previous {
            transitions.append("\(tick) \(phase)")
            previous = phase
        }
        guard tick >= 10 else { continue }
        let point: CGPoint, absolute: String
        switch pose.gaze {
        case .relative(let p): (point, absolute) = (p, "0")
        case .pointer(let p): (point, absolute) = (p, "1")
        }
        let fields = [pose.expression.rawValue, String(pose.variant), String(pose.symbol?.rawValue ?? 0),
                      quantized(pose.intensity), absolute, quantized(point.x), quantized(point.y)]
        for byte in (fields.joined(separator: ",") + ";").utf8 {
            hash = (hash ^ UInt32(byte)) &* 16777619
        }
    }
    print(mode, hash, transitions.joined(separator: ", "))
}
SWIFT
} > "$work/reference.swift"
swift -module-cache-path "$work/modules" "$work/reference.swift"
