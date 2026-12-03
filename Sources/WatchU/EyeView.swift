import SwiftUI
import QuartzCore
#if os(macOS)
import AppKit
#else
import UIKit
#endif

enum AvatarPresentation: Equatable {
    case windowed
    case immersive
}

struct AvatarCue {
    var gaze: CGPoint
    var expression: EyeExpression
    var detail = ExpressionDetail()
    var framesPerSecond: Float
}

struct EyeView: View {
    @Environment(\.appLanguage) private var language
    let avatar: Avatar
    let gaze: CGPoint
    let expression: EyeExpression
    let blink: Double
    var detail = ExpressionDetail()
    var isActive: Bool = true
    var presentation: AvatarPresentation = .windowed
    var sizeMultiplier: Double = 1
    var position: AvatarPosition = .center
    var timeSize: Double?
    var referenceShortSide: CGFloat?
    var isAdjusting = false
    var timeInsets: TimeLayout.Insets = .zero
    var timeDim: CGFloat = 1
    var onMakeView: ((NativeAvatarView) -> Void)?

    var body: some View {
        NativeCharacterView(manifest: avatar.manifest, gaze: gaze, expression: expression, detail: detail, active: isActive,
                            presentation: presentation, sizeMultiplier: sizeMultiplier, position: position, timeSize: timeSize,
                            referenceShortSide: referenceShortSide, isAdjusting: isAdjusting, language: language,
                            timeInsets: timeInsets, timeDim: timeDim, onMakeView: onMakeView)
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(language.text("accessibility.blinking_character", avatar.displayName(in: language)))
    }
}

#if os(macOS)
private typealias PlatformViewRepresentable = NSViewRepresentable
#else
private typealias PlatformViewRepresentable = UIViewRepresentable
#endif

private struct NativeCharacterView: PlatformViewRepresentable {
    let manifest: AvatarManifest
    let gaze: CGPoint
    let expression: EyeExpression
    let detail: ExpressionDetail
    let active: Bool
    let presentation: AvatarPresentation
    let sizeMultiplier: Double
    let position: AvatarPosition
    let timeSize: Double?
    let referenceShortSide: CGFloat?
    let isAdjusting: Bool
    let language: AppLanguage
    let timeInsets: TimeLayout.Insets
    var timeDim: CGFloat = 1
    let onMakeView: ((NativeAvatarView) -> Void)?

    private func makeView() -> NativeAvatarView {
        let view = NativeAvatarView()
        update(view)
        onMakeView?(view)
        return view
    }

    private func update(_ view: NativeAvatarView) {
        view.configure(manifest: manifest, gaze: gaze, expression: expression, detail: detail, active: active,
                       presentation: presentation, sizeMultiplier: sizeMultiplier, position: position, timeSize: timeSize,
                       referenceShortSide: referenceShortSide, isAdjusting: isAdjusting, language: language)
        if view.timeInsets != timeInsets { view.timeInsets = timeInsets }
        if view.timeDim != timeDim { view.timeDim = timeDim }
    }

    #if os(macOS)
    func makeNSView(context: Context) -> NativeAvatarView { makeView() }
    func updateNSView(_ view: NativeAvatarView, context: Context) { update(view) }
    static func dismantleNSView(_ view: NativeAvatarView, coordinator: ()) { view.stopDisplayLink() }
    #else
    func makeUIView(context: Context) -> NativeAvatarView { makeView() }
    func updateUIView(_ view: NativeAvatarView, context: Context) { update(view) }
    static func dismantleUIView(_ view: NativeAvatarView, coordinator: ()) { view.stopDisplayLink() }
    #endif
}

@MainActor
final class NativeAvatarView: PlatformView {
    private static let fallbackFramesPerSecond: Float = 60

    private var engine = NativeBloubEngine()
    private var symbolPick: (start: Double, place: Int)?
    private var lastSymbolPlace: (place: Int, at: CFTimeInterval)?
    private var restFrame: (frame: NativeBloubFrame, gaze: CGPoint)?
    private var link: CADisplayLink?
    private let driver = DisplayDriver()
    private let canvas = NativeAvatarCanvas()
    private let timeCanvas = NativeAvatarCanvas()
    private var drawnExtent = CGRect.null
    private var symbolExtent = CGRect.null
    private let glowView = NativeGlowView()
    private var wantsAnimation = false
    private var lastTimestamp: Double?
    private var lastDrawTime: Double?
    private var bodyColor = CGColor(gray: 0, alpha: 1)
    private var eyeColor = CGColor(gray: 1, alpha: 1)
    private var stageColor = CGColor(gray: 0, alpha: 1)
    private var configuredManifest: AvatarManifest?
    private var presentation: AvatarPresentation = .windowed
    private var sizeMultiplier = 1.0
    private var position = AvatarPosition.center
    private var timeSize: Double?
    private(set) var animationTime = 0.0
    private(set) var frameIntervals: [Double] = []
    private(set) var renderTimes: [Double] = []
    private(set) var drawIntervals: [Double] = []
    private(set) var renderedFrames = 0
    var collectMetrics = false
    var collectsCharacterHitPath = false
    var showsGlow = true
    private var characterHitPaths: [CGPath] = []
    private var referenceShortSide: CGFloat?
    private var isAdjusting = false
    var timeInsets = TimeLayout.Insets.zero { didSet { needsDisplay = true } }
    var timeDim: CGFloat = 1 {
        didSet {
            guard timeDim != oldValue else { return }
            let now = CACurrentMediaTime()
            timeFade = (from: timeFade == nil ? (hidesTime ? 0 : oldValue) : timeOpacity(at: now), start: now)
            needsDisplay = true
        }
    }
    private var language: AppLanguage?
    private var gaze = CGPoint.zero
    private var expression = EyeExpression.neutral
    private var expressionDetail = ExpressionDetail()
    private var shownTime: TimeLayout.Placement?
    private var leavingTime: (placement: TimeLayout.Placement, start: Double)?
    private var hidesTime = false
    private var timeFade: (from: CGFloat, start: Double)?
    private var drawnMinute: Int?
    private var minuteTimer: Timer?

    func containsCharacter(_ point: CGPoint) -> Bool {
        characterHitPaths.contains { $0.contains(point) }
    }

    var targetFramesPerSecond: Float {
        let screen = screenMaximumFramesPerSecond ?? Self.fallbackFramesPerSecond
        return framesPerSecondCap.map { min($0, screen) } ?? screen
    }

    var framesPerSecondCap: Float? {
        didSet {
            guard framesPerSecondCap != oldValue, let link else { return }
            configureFrameRate(link)
        }
    }
    var routine: ((_ time: Double, _ elapsed: Double) -> AvatarCue)?
    var avatarCenter: CGPoint { composition().center }
    var restGaze: CGPoint {
        NativeBloubFrame.restGaze(at: composition().placement.position, type: (configuredManifest ?? .default).avatarType)
    }

    private func composition() -> AvatarComposition {
        AvatarComposition.resolve(manifest: configuredManifest ?? .default,
                                  placement: AvatarPlacement(scale: sizeMultiplier, position: position, timeSize: timeSize), in: bounds,
                                  referenceShortSide: referenceShortSide, timeInsets: timeInsets,
                                  currentSide: isAdjusting ? shownTime?.side : nil)
    }

    private var screenMaximumFramesPerSecond: Float? {
        #if os(macOS)
        guard let maximum = window?.screen?.maximumFramesPerSecond, maximum > 0 else { return nil }
        #else
        guard let maximum = window?.screen.maximumFramesPerSecond, maximum > 0 else { return nil }
        #endif
        return Float(maximum)
    }

    func resetMetrics() {
        frameIntervals.removeAll(keepingCapacity: true)
        renderTimes.removeAll(keepingCapacity: true)
        drawIntervals.removeAll(keepingCapacity: true)
        renderedFrames = 0
        lastDrawTime = nil
    }

    #if os(macOS)
    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    override var acceptsFirstResponder: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        driver.view = self
        addLayers()
    }

    override var needsDisplay: Bool {
        get { canvas.needsDisplay || timeCanvas.needsDisplay }
        set {
            if newValue { drawnExtent = .null; placeCanvases() }
            canvas.needsDisplay = newValue
            timeCanvas.needsDisplay = newValue
        }
    }

    override func layout() {
        super.layout()
        drawnExtent = .null
        placeCanvases()
    }
    #else
    override init(frame frameRect: CGRect) {
        super.init(frame: frameRect)
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
        contentMode = .redraw
        driver.view = self
        addLayers()
    }

    override func setNeedsDisplay() {
        drawnExtent = .null
        placeCanvases()
        canvas.setNeedsDisplay()
        timeCanvas.setNeedsDisplay()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        drawnExtent = .null
        placeCanvases()
    }
    #endif

    private func addLayers() {
        canvas.owner = self
        timeCanvas.owner = self
        timeCanvas.drawsTime = true
        glowView.frame = bounds
        canvas.frame = bounds
        timeCanvas.frame = bounds
        addSubview(glowView)
        addSubview(canvas)
        addSubview(timeCanvas)
    }

    private func placeCanvases() {
        glowView.frame = bounds
        timeCanvas.frame = bounds
        timeCanvas.isHidden = configuredManifest?.time?.isEnabled != true && shownTime == nil
        let next = characterCanvasFrame()
        if canvas.frame != next {
            canvas.frame = next
            canvas.needsDisplay = true
        }
    }

    private func characterCanvasFrame() -> CGRect {
        guard wantsAnimation, configuredManifest != nil, !bounds.isEmpty else { return bounds }
        var area = composition().reach
        if !drawnExtent.isNull { area = area.isNull ? drawnExtent : area.union(drawnExtent) }
        if !symbolExtent.isNull { area = area.isNull ? symbolExtent : area.union(symbolExtent) }
        guard !area.isNull, !area.isEmpty else { return bounds }
        let margin = max(12, max(area.width, area.height) * 0.08)
        let rect = area.insetBy(dx: -margin, dy: -margin).integral.intersection(bounds)
        return rect.isNull || rect.isEmpty ? bounds : rect
    }
    convenience init() { self.init(frame: .zero) }
    required init?(coder: NSCoder) { nil }

    func configure(manifest: AvatarManifest, gaze: CGPoint, expression: EyeExpression,
                   detail: ExpressionDetail = ExpressionDetail(), active: Bool,
                   presentation: AvatarPresentation = .windowed, sizeMultiplier: Double = 1, position: AvatarPosition = .center,
                   timeSize: Double? = nil, referenceShortSide: CGFloat? = nil, isAdjusting: Bool = false, language: AppLanguage? = nil,
                   hidesTime: Bool = false) {
        if self.hidesTime != hidesTime {
            timeFade = (from: timeOpacity(at: CACurrentMediaTime()), start: CACurrentMediaTime())
            self.hidesTime = hidesTime
            needsDisplay = true
        }
        if self.sizeMultiplier != sizeMultiplier || self.position != position || self.timeSize != timeSize
            || self.referenceShortSide != referenceShortSide || self.isAdjusting != isAdjusting
            || self.language != language {
            self.sizeMultiplier = sizeMultiplier
            self.position = position
            self.timeSize = timeSize
            self.referenceShortSide = referenceShortSide
            self.isAdjusting = isAdjusting
            self.language = language
            needsDisplay = true
        }
        if self.presentation != presentation {
            self.presentation = presentation
            needsDisplay = true
        }
        if configuredManifest != manifest {
            bodyColor = Self.color(manifest.bodyColor)
            eyeColor = Self.color(manifest.eyeColor)
            stageColor = Self.color(manifest.backgroundColor)
            configuredManifest = manifest
            restFrame = nil
            needsDisplay = true
        }
        if routine == nil {
            self.gaze = gaze
            self.expression = expression
            self.expressionDetail = detail
        }
        if wantsAnimation != active {
            wantsAnimation = active
            lastTimestamp = nil
            if active { restartEngine(manifest) }
            synchronizeDisplayLink()
        }
        engine.reduceMotion = PlatformAccessibility.reduceMotion
        updateEngine()
        synchronizeMinuteTimer()
        if !active { needsDisplay = true }
    }

    private func restartEngine(_ manifest: AvatarManifest) {
        engine = NativeBloubEngine.atRest(manifest, gaze: restGaze)
        animationTime = NativeBloubEngine.restTime
    }

    #if os(macOS)
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        movedToWindow()
    }
    #else
    override func didMoveToWindow() {
        super.didMoveToWindow()
        movedToWindow()
    }
    #endif

    private func movedToWindow() {
        synchronizeDisplayLink()
        synchronizeMinuteTimer()
        needsDisplay = true
    }

    private func updateEngine() {
        guard let manifest = configuredManifest else { return }
        engine.update(manifest: manifest, gaze: gaze, expression: expression, detail: expressionDetail, atTime: animationTime)
    }

    private func synchronizeMinuteTimer() {
        guard window != nil, configuredManifest?.time?.isEnabled == true else {
            minuteTimer?.invalidate()
            minuteTimer = nil
            return
        }
        guard minuteTimer == nil else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.drawnMinute != TimeRenderer.minute(of: Date()) else { return }
                self.needsDisplay = true
            }
        }
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
        minuteTimer = timer
    }

    private func synchronizeDisplayLink() {
        guard window != nil, wantsAnimation else { stopDisplayLink(); return }
        guard link == nil else { return }
        #if os(macOS)
        let displayLink = displayLink(target: driver, selector: #selector(DisplayDriver.frame(_:)))
        #else
        let displayLink = CADisplayLink(target: driver, selector: #selector(DisplayDriver.frame(_:)))
        #endif
        configureFrameRate(displayLink)
        displayLink.add(to: .main, forMode: .common)
        link = displayLink
    }

    private func configureFrameRate(_ displayLink: CADisplayLink) {
        let fallback = Self.fallbackFramesPerSecond
        let range: CAFrameRateRange
        if framesPerSecondCap != nil {
            var rate = targetFramesPerSecond
            if wantsAnimation, let blink = engine.blinkFrameRate(atTime: animationTime) {
                rate = max(rate, min(blink, screenMaximumFramesPerSecond ?? Self.fallbackFramesPerSecond))
            }
            if wantsAnimation, let swing = engine.chainFrameRate {
                rate = max(rate, min(swing, screenMaximumFramesPerSecond ?? Self.fallbackFramesPerSecond))
            }
            range = CAFrameRateRange(minimum: rate, maximum: rate, preferred: rate)
        } else if screenMaximumFramesPerSecond == nil {
            range = CAFrameRateRange(minimum: fallback, maximum: fallback, preferred: fallback)
        } else {
            range = .default
        }
        if displayLink.preferredFrameRateRange != range {
            displayLink.preferredFrameRateRange = range
        }
    }

    fileprivate func advance(_ sender: CADisplayLink) {
        let timestamp = sender.targetTimestamp
        if let previous = lastTimestamp {
            let interval = max(0, timestamp - previous)
            animationTime += min(interval, 0.1)
            if let cue = routine?(animationTime - NativeBloubEngine.restTime, min(interval, 0.1)) {
                gaze = cue.gaze
                expression = cue.expression
                expressionDetail = cue.detail
                framesPerSecondCap = cue.framesPerSecond
                updateEngine()
            }
            if collectMetrics { frameIntervals.append(interval * 1000) }
        }
        lastTimestamp = timestamp
        configureFrameRate(sender)
        placeCanvases()
        canvas.needsDisplay = true
        if timeFade != nil || leavingTime != nil
            || (configuredManifest?.time?.isEnabled == true && drawnMinute != TimeRenderer.minute(of: Date())) {
            timeCanvas.needsDisplay = true
        }
    }

    func stopDisplayLink() {
        link?.invalidate()
        link = nil
        lastTimestamp = nil
        lastDrawTime = nil
        if window == nil {
            minuteTimer?.invalidate()
            minuteTimer = nil
        }
    }

    fileprivate func drawCanvas() {
        #if os(macOS)
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        #else
        guard let context = UIGraphicsGetCurrentContext() else { return }
        #endif
        let start = CACurrentMediaTime()
        if collectMetrics {
            if let previous = lastDrawTime { drawIntervals.append((start - previous) * 1000) }
            lastDrawTime = start
        }
        let origin = canvas.frame.origin
        context.clear(CGRect(origin: .zero, size: canvas.frame.size))
        context.translateBy(x: -origin.x, y: -origin.y)
        let composition = composition()
        var frame: NativeBloubFrame
        if wantsAnimation {
            engine.symbolOnLeft = composition.symbolOnLeft
            frame = engine.frame(atTime: animationTime)
        } else {
            let gaze = NativeBloubFrame.restGaze(at: composition.placement.position,
                                                type: (configuredManifest ?? .default).avatarType)
            if let rest = restFrame, rest.gaze == gaze {
                frame = rest.frame
            } else {
                frame = NativeBloubFrame.atRest(configuredManifest ?? .default, gaze: gaze)
                restFrame = (frame, gaze)
            }
        }
        let layout = NativeAvatarLayout.make(frame: frame, in: bounds, presentation: presentation,
                                             sizeMultiplier: composition.placement.scale,
                                             position: composition.placement.position)
        if collectsCharacterHitPath {
            let hitPath = CGMutablePath()
            if frame.avatarType != .twoEyes {
                hitPath.addPath(frame.bodyPath, transform: layout.bodyTransform)
            } else {
                let area = composition.safeArea
                let corner = min(area.width, area.height) * 0.4
                hitPath.addRoundedRect(in: area, cornerWidth: corner, cornerHeight: corner)
            }
            var bodyTransform = layout.bodyTransform
            let worn = NativeAvatarAccessories.headwearSilhouette(configuredManifest?.accessories ?? [], frame: frame)
            characterHitPaths = [hitPath] + worn.compactMap { $0.copy(using: &bodyTransform) }
        }
        if let start = frame.symbolStart {
            if symbolPick?.start != start {
                let recent = lastSymbolPlace.flatMap { CACurrentMediaTime() - $0.at < 4 ? $0.place : nil }
                symbolPick = (start, frame.pickSymbolPlace(layout: layout, preferring: recent,
                                                           clearOf: hidesTime ? nil : composition.time.map { drifted($0, at: Date()).frame }))
            }
            frame.symbolPick = symbolPick?.place
            if let place = symbolPick?.place {
                lastSymbolPlace = (place, CACurrentMediaTime())
                symbolExtent = frame.symbolCanvasExtent(layout: layout, place: place) ?? .null
            }
        } else {
            symbolPick = nil
            symbolExtent = .null
        }
        let glow = showsGlow ? configuredManifest?.glow : nil
        glowView.show(glow.flatMap { frame.glowPlacement($0, layout: layout, bodyColor: bodyColor, eyeColor: eyeColor) })
        frame.draw(in: context, layout: layout, bodyColor: bodyColor, eyeColor: eyeColor,
                   accessories: configuredManifest?.accessories ?? [],
                   backgroundColor: showsGlow ? stageColor : nil)
        var extent = frame.drawnBounds(layout: layout)
        var bodyTransform = layout.bodyTransform
        for hat in NativeAvatarAccessories.headwearSilhouette(configuredManifest?.accessories ?? [], frame: frame) {
            if let worn = hat.copy(using: &bodyTransform) { extent = extent.union(worn.boundingBoxOfPath) }
        }
        if !extent.isNull {
            drawnExtent = drawnExtent.isNull ? extent : drawnExtent.union(extent)
        }
        renderedFrames += 1
        if collectMetrics { renderTimes.append((CACurrentMediaTime() - start) * 1000) }
    }

    fileprivate func drawTimeCanvas() {
        #if os(macOS)
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        #else
        guard let context = UIGraphicsGetCurrentContext() else { return }
        #endif
        context.clear(bounds)
        let composition = composition()
        let now = Date()
        let minute = TimeRenderer.minute(of: now)
        drawnMinute = minute
        drawTime(composition.time, at: now, in: context)
    }

    private func timeOpacity(at clock: Double) -> CGFloat {
        let target: CGFloat = hidesTime ? 0 : timeDim
        guard let fade = timeFade, !engine.reduceMotion else { return target }
        let progress = CGFloat((clock - fade.start) / TimeLayout.switchDuration)
        return progress >= 1 ? target : fade.from + (target - fade.from) * max(0, progress)
    }

    private func drifted(_ time: TimeLayout.Placement, at date: Date) -> TimeLayout.Placement {
        wantsAnimation && !engine.reduceMotion ? time.drifted(minute: TimeRenderer.minute(of: date)) : time
    }

    private func drawTime(_ placed: TimeLayout.Placement?, at date: Date, in context: CGContext) {
        guard let resting = placed, let manifest = configuredManifest else {
            shownTime = nil
            leavingTime = nil
            return
        }
        let time = drifted(resting, at: date)
        let opacity = timeOpacity(at: CACurrentMediaTime())
        if let fade = timeFade {
            if CACurrentMediaTime() - fade.start >= TimeLayout.switchDuration || engine.reduceMotion {
                timeFade = nil
            } else if link == nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0 / 60) { [weak self] in self?.needsDisplay = true }
            }
        }
        let text = TimeRenderer.text(at: date, language: language)
        let color = TimeRenderer.color(for: manifest)
        let clock = CACurrentMediaTime()
        if let shown = shownTime, shown.side != time.side, !engine.reduceMotion {
            leavingTime = (shown, clock)
        }
        shownTime = time
        var appearing: CGFloat = 1
        if let leaving = leavingTime {
            let progress = (clock - leaving.start) / TimeLayout.switchDuration
            if progress >= 1 {
                leavingTime = nil
            } else {
                appearing = CGFloat(max(0, progress))
                TimeRenderer.draw(leaving.placement, text: text, color: color, alpha: (1 - appearing) * opacity, in: context)
                if link == nil {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0 / 60) { [weak self] in self?.needsDisplay = true }
                }
            }
        }
        TimeRenderer.draw(time, text: text, color: color, alpha: appearing * opacity, in: context)
    }

    private static func color(_ hex: String) -> CGColor {
        let value = UInt32(hex.dropFirst(), radix: 16) ?? 0
        return CGColor(srgbRed: CGFloat((value >> 16) & 255) / 255,
                       green: CGFloat((value >> 8) & 255) / 255,
                       blue: CGFloat(value & 255) / 255, alpha: 1)
    }
}

extension NativeBloubFrame {
    func draw(in context: CGContext, layout: NativeAvatarLayout, bodyColor: CGColor, eyeColor: CGColor,
              accessories: [AvatarAccessory] = [], glow: AvatarGlow? = nil, backgroundColor: CGColor? = nil) {
        var palette = NativeAvatarAccessories.Palette(body: bodyColor, eye: eyeColor, background: backgroundColor)
        let ink = style.isOneColour ? bodyColor : nil
        palette.line = ink
        context.saveGState()
        context.clip(to: layout.safeEyeBounds)
        context.setAllowsAntialiasing(true)
        context.setShouldAntialias(true)
        if let glow, glow.isEnabled {
            drawGlow(glow, in: context, layout: layout, bodyColor: bodyColor, eyeColor: eyeColor)
        }
        if avatarType == .sprite {
            context.saveGState()
            context.concatenate(layout.bodyTransform)
            context.setAlpha(bodyAlpha)
            NativeAvatarAccessories.drawBehindBody(accessories, in: context, frame: self, palette: palette)
            style.fill(bodyPath, in: context, color: bodyColor, background: backgroundColor, turn: turn,
                       lineFloor: 2 / max(layout.scale, 0.01))
            if !bodyMarks.isEmpty, ink == nil {
                context.saveGState()
                context.addPath(bodyPath)
                context.clip()
                for mark in bodyMarks {
                    let shade = mark.paint == .bodyPanel ? NativeBloubGeometry.panelShade : NativeBloubGeometry.markShade
                    context.setAlpha(bodyAlpha * mark.alpha)
                    context.setFillColor(style.shadeColor(onBody: bodyColor, shade: shade))
                    context.addPath(mark.path)
                    context.fillPath()
                }
                context.restoreGState()
                context.setAlpha(bodyAlpha)
            }
            NativeAvatarAccessories.drawOnBody(accessories, in: context, frame: self, palette: palette)
            context.restoreGState()
            context.saveGState()
            var bodyTransform = layout.bodyTransform
            let faceRoom: CGPath = {
                guard ink != nil else { return bodyPath }
                let line = max(bodyPath.boundingBoxOfPath.width * AvatarStyle.lineWidth, 2 / max(layout.scale, 0.01))
                return bodyPath.subtracting(bodyPath.copy(strokingWithWidth: line * 3, lineCap: .round, lineJoin: .round, miterLimit: 1))
            }()
            if let bodyClip = faceRoom.copy(using: &bodyTransform) {
                context.addPath(bodyClip)
                context.clip()
            }
            let faceGround = faceShade > 0
                ? AvatarTone.mixed(bodyColor, with: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1), faceShade) : bodyColor
            let behindDarkGlass = ink != nil && accessories.worn(.eyewear) == .sunglasses
            drawEyes(in: context, transform: layout.eyeTransform, color: eyeColor, background: backgroundColor, body: faceGround,
                     ink: ink, eyeScale: behindDarkGlass ? NativeAvatarAccessories.eyeBehindDarkLine : 1)
            context.restoreGState()
            drawSymbol(in: context, transform: symbolTransform(layout: layout), color: bodyColor, bounds: layout.safeEyeBounds)
            if !accessories.isEmpty {
                context.concatenate(layout.bodyTransform)
                context.setAlpha(bodyAlpha)
                NativeAvatarAccessories.draw(accessories, in: context, frame: self, palette: palette)
            }
        } else if let bust {
            context.saveGState()
            context.concatenate(layout.bodyTransform)
            NativeAvatarAccessories.drawBehindBody(accessories, in: context, frame: self, palette: palette)
            context.saveGState()
            let toStage = BustCharacter.named(bust.character).toStage
            context.concatenate(toStage)
            bust.draw(in: context, body: bodyColor, eye: eyeColor,
                      background: backgroundColor ?? CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1),
                      style: style, stage: backgroundColor,
                      lineFloor: 2 / max(layout.scale * hypot(toStage.a, toStage.b), 0.01))
            context.restoreGState()
            NativeAvatarAccessories.drawOnBody(accessories, in: context, frame: self, palette: palette)
            NativeAvatarAccessories.draw(accessories, in: context, frame: self, palette: palette)
            context.restoreGState()
            drawSymbol(in: context, transform: symbolTransform(layout: layout), color: bodyColor, bounds: layout.safeEyeBounds)
        } else {
            drawEyes(in: context, transform: layout.eyeTransform, color: eyeColor, background: backgroundColor, body: nil)
            drawSymbol(in: context, transform: symbolTransform(layout: layout), color: eyeColor, bounds: layout.safeEyeBounds)
            let eyewear = accessories.filter { $0.slot == .eyewear }
            if !eyewear.isEmpty {
                let stage = backgroundColor ?? CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)
                let between = AvatarTone.mixed(eyeColor, with: stage, 0.55)
                context.saveGState()
                context.concatenate(layout.eyeTransform)
                NativeAvatarAccessories.draw(eyewear, in: context, frame: self,
                                             palette: NativeAvatarAccessories.Palette(body: between, eye: eyeColor, background: backgroundColor,
                                                                                      ground: stage))
                context.restoreGState()
            }
        }
        context.restoreGState()
    }

    private func drawSymbol(in context: CGContext, transform: CGAffineTransform, color: CGColor, bounds: CGRect) {
        guard !symbol.isEmpty else { return }
        let room = Self.symbolRoom(bounds)
        func box(_ pieces: [ExpressionSymbolPiece]) -> CGRect {
            pieces.reduce(CGRect.null) { $0.union($1.path.boundingBoxOfPath) }.applying(transform)
        }
        let places = [symbol] + symbolElsewhere
        let picked = symbolPick.flatMap { $0 < places.count && !places[$0].isEmpty ? places[$0] : nil }
        let pieces = picked ?? places.first { !$0.isEmpty && room.contains(box($0)) } ?? symbol
        let shown = box(pieces)
        let dx = shown.minX < room.minX ? room.minX - shown.minX : (shown.maxX > room.maxX ? room.maxX - shown.maxX : 0)
        let dy = shown.minY < room.minY ? room.minY - shown.minY : (shown.maxY > room.maxY ? room.maxY - shown.maxY : 0)
        context.saveGState()
        context.translateBy(x: dx, y: dy)
        context.concatenate(transform)
        context.setFillColor(color)
        for piece in pieces {
            context.setAlpha(piece.alpha)
            context.addPath(piece.path)
            context.fillPath()
        }
        context.restoreGState()
    }

    func pickSymbolPlace(layout: NativeAvatarLayout, preferring: Int? = nil, clearOf time: CGRect? = nil) -> Int {
        let room = Self.symbolRoom(layout.safeEyeBounds)
        let transform = symbolTransform(layout: layout)
        func reach(_ place: Int) -> CGRect? {
            place < symbolReach.count && !symbolReach[place].isNull ? symbolReach[place].applying(transform) : nil
        }
        func fits(_ place: Int) -> Bool { reach(place).map { room.contains($0) } ?? false }
        func clear(_ place: Int) -> Bool {
            guard let box = reach(place) else { return false }
            guard let time, !time.isNull else { return true }
            return !box.intersects(time)
        }
        if let preferring, fits(preferring), clear(preferring) { return preferring }
        return symbolReach.indices.first { fits($0) && clear($0) }
            ?? symbolReach.indices.first { clear($0) }
            ?? symbolReach.indices.first(where: fits) ?? 0
    }

    func symbolCanvasExtent(layout: NativeAvatarLayout, place: Int) -> CGRect? {
        guard place < symbolReach.count, !symbolReach[place].isNull else { return nil }
        let measured = symbolReach[place].applying(symbolTransform(layout: layout))
        let pad = 0.15 * max(measured.width, measured.height)
        let box = measured.insetBy(dx: -pad, dy: -pad)
        let room = Self.symbolRoom(layout.safeEyeBounds)
        let dx = box.minX < room.minX ? room.minX - box.minX : (box.maxX > room.maxX ? room.maxX - box.maxX : 0)
        let dy = box.minY < room.minY ? room.minY - box.minY : (box.maxY > room.maxY ? room.maxY - box.maxY : 0)
        return box.union(box.offsetBy(dx: dx, dy: dy))
    }

    private func symbolTransform(layout: NativeAvatarLayout) -> CGAffineTransform {
        if avatarType == .twoEyes { return layout.eyeTransform }
        if let bust { return BustCharacter.named(bust.character).toStage.concatenating(layout.bodyTransform) }
        return layout.bodyTransform
    }

    private static func symbolRoom(_ bounds: CGRect) -> CGRect {
        bounds.insetBy(dx: min(bounds.width, bounds.height) * 0.02, dy: min(bounds.width, bounds.height) * 0.02)
    }

    func drawAccessories(_ accessories: [AvatarAccessory], in context: CGContext, layout: NativeAvatarLayout,
                         bodyColor: CGColor, eyeColor: CGColor, backgroundColor: CGColor?) {
        guard avatarType == .sprite, !accessories.isEmpty else { return }
        var palette = NativeAvatarAccessories.Palette(body: bodyColor, eye: eyeColor, background: backgroundColor, ground: backgroundColor)
        if let backgroundColor, AvatarTone.luminance(backgroundColor) < 0.5 {
            palette.black = CGColor(srgbRed: 0.5, green: 0.5, blue: 0.53, alpha: 1)
        }
        context.saveGState()
        context.setAllowsAntialiasing(true)
        context.setShouldAntialias(true)
        context.concatenate(layout.bodyTransform)
        NativeAvatarAccessories.drawBehindBody(accessories, in: context, frame: self, palette: palette)
        NativeAvatarAccessories.drawOnBody(accessories, in: context, frame: self, palette: palette)
        NativeAvatarAccessories.draw(accessories, in: context, frame: self, palette: palette)
        context.restoreGState()
    }

    private func drawGlow(_ glow: AvatarGlow, in context: CGContext, layout: NativeAvatarLayout,
                          bodyColor: CGColor, eyeColor: CGColor) {
        guard let placement = glowPlacement(glow, layout: layout, bodyColor: bodyColor, eyeColor: eyeColor) else { return }
        if let outline = placement.outline {
            guard let image = Self.outlineGlowImage(outline, color: placement.color, strength: placement.strength) else { return }
            context.saveGState()
            context.translateBy(x: 0, y: placement.frame.maxY)
            context.scaleBy(x: 1, y: -1)
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: placement.frame.minX, y: 0, width: placement.frame.width, height: placement.frame.height))
            context.restoreGState()
            return
        }
        guard let gradient = Self.glowGradient(color: placement.color, strength: placement.strength) else { return }
        let center = CGPoint(x: placement.frame.midX, y: placement.frame.midY)
        context.drawRadialGradient(gradient, startCenter: center, startRadius: 0,
                                   endCenter: center, endRadius: placement.frame.width / 2, options: [])
    }

    func glowPlacement(_ glow: AvatarGlow, layout: NativeAvatarLayout,
                       bodyColor: CGColor, eyeColor: CGColor) -> NativeGlowPlacement? {
        guard glow.isEnabled else { return nil }
        let size = min(AvatarGlow.sizeRange.upperBound, max(0, glow.size))
        var strength = min(1, max(0, glow.brightness)) * bodyAlpha
        if let bust {
            let character = BustCharacter.named(bust.character)
            let outline = BustGlowOutline(character: character.id, facing: bust.facing,
                                          reach: character.headWidth * BustGlowOutline.reachPerSize * size)
            guard outline.reach > 0, outline.reach.isFinite else { return nil }
            let frame = outline.box.applying(character.toStage).applying(layout.bodyTransform)
            return NativeGlowPlacement(frame: frame, color: bodyColor, strength: strength, outline: outline)
        }
        let center: CGPoint
        let radius: CGFloat
        let color: CGColor
        if avatarType == .sprite {
            let box = bodyPath.boundingBoxOfPath.applying(layout.bodyTransform)
            center = CGPoint(x: box.midX, y: box.midY)
            radius = max(box.width, box.height) / 2
            color = bodyColor
        } else {
            let bounds = layout.safeEyeBounds
            center = layout.center
            radius = min(bounds.width, bounds.height) * 0.3 * layout.zoom
            color = eyeColor
            strength *= 0.45
        }
        let outer = radius * size * 1.4
        guard outer > 0, outer.isFinite else { return nil }
        return NativeGlowPlacement(frame: CGRect(x: center.x - outer, y: center.y - outer, width: outer * 2, height: outer * 2),
                                   color: color, strength: strength)
    }

    static func glowGradient(color: CGColor, strength: CGFloat) -> CGGradient? {
        let stops: [(CGFloat, CGFloat)] = [(0, 1), (0.42, 0.72), (0.66, 0.34), (0.86, 0.09), (1, 0)]
        let colors = stops.map { color.copy(alpha: strength * $0.1) ?? color } as CFArray
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGGradient(colorsSpace: space, colors: colors, locations: stops.map(\.0))
    }

    static func glowImage(color: CGColor, strength: CGFloat, side: Int = 512) -> CGImage? {
        guard let gradient = glowGradient(color: color, strength: strength),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        let half = CGFloat(side) / 2
        let center = CGPoint(x: half, y: half)
        context.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center,
                                   endRadius: half, options: [])
        return context.makeImage()
    }

    static func outlineGlowImage(_ outline: BustGlowOutline, color: CGColor, strength: CGFloat,
                                 longestSide: CGFloat = 512) -> CGImage? {
        let key = OutlineGlowCache.Key(outline: outline, color: color, strength: strength, longestSide: longestSide)
        if let cached = OutlineGlowCache.shared.image(for: key) { return cached }
        guard let image = drawOutlineGlow(outline, color: color, strength: strength, longestSide: longestSide) else { return nil }
        OutlineGlowCache.shared.store(image, for: key)
        return image
    }

    private static func drawOutlineGlow(_ outline: BustGlowOutline, color: CGColor, strength: CGFloat,
                                        longestSide: CGFloat) -> CGImage? {
        let box = outline.box
        guard box.width > 0, box.height > 0, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let pixels = longestSide / max(box.width, box.height)
        let width = Int((box.width * pixels).rounded(.up)), height = Int((box.height * pixels).rounded(.up))
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: pixels, y: -pixels)
        context.translateBy(x: -box.minX, y: -box.minY)
        let away = (box.width + outline.reach * 4)
        let glowColor = color.copy(alpha: min(1, strength)) ?? color
        context.setShadow(offset: CGSize(width: away * pixels, height: 0),
                          blur: outline.reach * BustGlowOutline.blurShare * pixels, color: glowColor)
        context.translateBy(x: -away, y: 0)
        let shape = outline.shape
        context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1))
        context.setStrokeColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1))
        context.setLineWidth(outline.reach * BustGlowOutline.growShare * 2)
        context.setLineJoin(.round)
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        context.addPath(shape)
        context.fillPath()
        context.addPath(shape)
        context.strokePath()
        context.endTransparencyLayer()
        return context.makeImage()
    }

    func drawnBounds(layout: NativeAvatarLayout) -> CGRect {
        var box = CGRect.null
        if avatarType != .twoEyes {
            box = bodyPath.boundingBoxOfPath.applying(layout.bodyTransform)
        }
        for eye in eyes {
            let rect = eye.path.boundingBoxOfPath.applying(eye.transform.concatenating(layout.eyeTransform))
            box = box.isNull ? rect : box.union(rect)
        }
        return box
    }

    private func drawEyes(in context: CGContext, transform: CGAffineTransform, color: CGColor, background: CGColor?,
                          body: CGColor?, ink: CGColor? = nil, eyeScale: CGFloat = 1) {
        let background = background ?? CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)
        var paints: [NativeBloubEye.Paint: CGColor] = [.eye: color, .background: background]
        if let ink {
            paints = [.eye: ink, .background: background, .nose: ink, .nostrils: ink, .mouth: ink]
        } else if let body {
            paints[.nose] = AvatarTone.nose(onBody: body)
            paints[.nostrils] = AvatarTone.nostrils(onBody: body)
            paints[.mouth] = AvatarTone.mouth(onBody: body)
        } else {
            paints[.nose] = AvatarTone.mixed(color, with: background, 0.45)
            paints[.nostrils] = AvatarTone.mixed(color, with: background, 0.75)
            paints[.mouth] = color
        }
        draw(eyes, in: context, transform: transform, paints: paints, eyeScale: eyeScale)
    }

    private func draw(_ eyes: [NativeBloubEye], in context: CGContext, transform: CGAffineTransform,
                      paints: [NativeBloubEye.Paint: CGColor], eyeScale: CGFloat = 1) {
        context.saveGState()
        context.concatenate(transform)
        for eye in eyes {
            context.saveGState()
            context.concatenate(eye.transform)
            if eyeScale != 1, eye.paint == .eye || eye.paint == .background {
                let box = eye.path.boundingBoxOfPath
                context.translateBy(x: box.midX, y: box.midY)
                context.scaleBy(x: eyeScale, y: eyeScale)
                context.translateBy(x: -box.midX, y: -box.midY)
            }
            context.setAlpha(bodyAlpha * eye.alpha)
            if let fill = paints[eye.paint] { context.setFillColor(fill) }
            context.addPath(eye.path)
            context.fillPath()
            context.restoreGState()
        }
        context.restoreGState()
    }
}

struct NativeGlowPlacement: Equatable {
    var frame: CGRect
    var color: CGColor
    var strength: CGFloat
    var outline: BustGlowOutline?
}

private final class OutlineGlowCache: @unchecked Sendable {
    struct Key: Hashable {
        let outline: BustGlowOutline
        let color: CGColor
        let strength: CGFloat
        let longestSide: CGFloat
    }

    static let shared = OutlineGlowCache()
    private let lock = NSLock()
    private var images: [Key: CGImage] = [:]

    func image(for key: Key) -> CGImage? {
        lock.lock(); defer { lock.unlock() }
        return images[key]
    }

    func store(_ image: CGImage, for key: Key) {
        lock.lock(); defer { lock.unlock() }
        if images.count >= 24 { images.removeAll() }
        images[key] = image
    }
}

struct BustGlowOutline: Hashable {
    let character: String
    let facing: Double
    let reach: CGFloat

    static let reachPerSize: CGFloat = 0.7
    static let growShare: CGFloat = 0.4
    static let blurShare: CGFloat = 1.1

    var shape: CGPath {
        let character = BustCharacter.named(character)
        return BustEngine.outline(character.shape(yaw: facing))
    }

    var box: CGRect {
        let character = BustCharacter.named(character)
        let bounds = BustEngine.outline(character.shape(yaw: facing)).boundingBoxOfPath
        let margin = reach * (Self.growShare + Self.blurShare)
        let bottom = CGFloat(character.artBottom) + margin
        return CGRect(x: bounds.minX - margin, y: bounds.minY - margin,
                      width: bounds.width + margin * 2, height: bottom - (bounds.minY - margin))
    }
}

struct NativeAvatarLayout {
    static let sizeRange = AvatarManifest.scaleRange
    static let viewBoxSide: CGFloat = 260
    static let twoEyesViewBoxWidth: CGFloat = 460
    static let bustHeadShare: CGFloat = 0.45
    static let silhouetteRadius: CGFloat = 118

    let bodyTransform: CGAffineTransform
    let eyeTransform: CGAffineTransform
    let safeEyeBounds: CGRect
    var center = CGPoint.zero
    var scale: CGFloat = 1
    var zoom: CGFloat = 1

    static func make(frame: NativeBloubFrame, in bounds: CGRect,
                     presentation: AvatarPresentation, sizeMultiplier: Double = 1,
                     position: AvatarPosition = .center) -> NativeAvatarLayout {
        let placement = placement(in: bounds, sizeMultiplier: sizeMultiplier, type: frame.avatarType)
        let center = placement.center(at: position)
        let scale = placement.scale
        let framing = CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: center.x, ty: center.y)
        let zoom = sizeMultiplier.isFinite ? min(sizeRange.upperBound, max(sizeRange.lowerBound, sizeMultiplier)) : 1
        return NativeAvatarLayout(bodyTransform: framing, eyeTransform: framing, safeEyeBounds: bounds,
                                  center: center, scale: scale, zoom: zoom)
    }

    static func placement(in bounds: CGRect, sizeMultiplier: Double, type: AvatarType = .sprite) -> Placement {
        let requested = sizeMultiplier.isFinite ? sizeMultiplier : 1
        let zoom = min(sizeRange.upperBound, max(sizeRange.lowerBound, requested))
        let insetZoom = min(zoom, AvatarManifest.legacyScaleRange.upperBound)
        if type == .twoEyes {
            let baseScale = max(0, min(bounds.width / twoEyesViewBoxWidth, bounds.height / viewBoxSide))
            let half = TwoEyesEngine.pairSize(eyeSize: 1, spacing: TwoEyesEngine.defaultSpacing)
            return Placement(bounds: bounds, scale: baseScale * zoom,
                             halfSize: CGSize(width: half.width / 2 * baseScale * zoom, height: half.height / 2 * baseScale * zoom),
                             insetHalfSize: CGSize(width: half.width / 2 * baseScale * insetZoom,
                                                   height: half.height / 2 * baseScale * insetZoom),
                             centersHorizontally: true)
        }
        if type == .bust {
            let character = BustCharacter.naiwa
            let baseScale = max(1, min(bounds.width, bounds.height)) * bustHeadShare / character.headWidth
            let half = CGSize(width: character.headWidth / 2, height: BustCharacter.headCentre)
            return Placement(bounds: bounds, scale: baseScale * zoom,
                             halfSize: CGSize(width: half.width * baseScale * zoom, height: half.height * baseScale * zoom),
                             insetHalfSize: CGSize(width: half.width * baseScale * insetZoom,
                                                   height: half.height * baseScale * insetZoom))
        }
        let baseScale = max(1, min(bounds.width, bounds.height)) / viewBoxSide
        let scale = baseScale * zoom
        let insetRadius = silhouetteRadius * baseScale * insetZoom
        return Placement(bounds: bounds, scale: scale, radius: silhouetteRadius * scale, insetRadius: insetRadius)
    }

    struct Placement {
        let bounds: CGRect
        let scale: CGFloat
        let halfSize: CGSize
        let insetHalfSize: CGSize
        let centersHorizontally: Bool
        var radius: CGFloat { max(halfSize.width, halfSize.height) }

        init(bounds: CGRect, scale: CGFloat, halfSize: CGSize, insetHalfSize: CGSize, centersHorizontally: Bool = false) {
            self.bounds = bounds
            self.scale = scale
            self.halfSize = halfSize
            self.insetHalfSize = insetHalfSize
            self.centersHorizontally = centersHorizontally
        }

        init(bounds: CGRect, scale: CGFloat, radius: CGFloat, insetRadius: CGFloat) {
            self.init(bounds: bounds, scale: scale, halfSize: CGSize(width: radius, height: radius),
                      insetHalfSize: CGSize(width: insetRadius, height: insetRadius))
        }

        private var horizontal: Axis { axis(halfExtent: bounds.width / 2, half: halfSize.width, inset: insetHalfSize.width) }
        private var vertical: Axis { axis(halfExtent: bounds.height / 2, half: halfSize.height, inset: insetHalfSize.height) }

        private func axis(halfExtent: CGFloat, half: CGFloat, inset: CGFloat) -> Axis {
            Axis(inner: max(0, halfExtent - inset), limit: halfExtent + half * 0.2)
        }

        func center(at position: AvatarPosition) -> CGPoint {
            CGPoint(x: bounds.midX + (centersHorizontally ? 0 : horizontal.offset(at: position.x)),
                    y: bounds.midY + vertical.offset(at: position.y))
        }

        func moving(_ position: AvatarPosition, by translation: CGSize) -> AvatarPosition {
            AvatarPosition(x: centersHorizontally ? 0 : horizontal.moving(position.x, by: translation.width),
                           y: vertical.moving(position.y, by: translation.height))
        }

        private struct Axis {
            let inner: CGFloat
            let limit: CGFloat

            func offset(at position: Double) -> CGFloat {
                let magnitude = abs(position)
                let distance = magnitude <= 1 ? magnitude * inner : inner + (magnitude - 1) * (limit - inner)
                return position < 0 ? -distance : distance
            }

            func moving(_ position: Double, by delta: CGFloat) -> Double {
                guard delta != 0, limit > 0 else { return position }
                let offset = offset(at: position) + delta
                let distance = min(abs(offset), limit)
                guard distance > 0 else { return 0 }
                let magnitude = distance <= inner && inner > 0
                    ? distance / inner
                    : 1 + (distance - inner) / (limit - inner)
                return offset < 0 ? -magnitude : magnitude
            }
        }
    }
}

private final class NativeAvatarCanvas: PlatformView {
    weak var owner: NativeAvatarView?
    var drawsTime = false

    #if os(macOS)
    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }
    #else
    override init(frame frameRect: CGRect) {
        super.init(frame: frameRect)
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
        contentMode = .redraw
    }
    #endif
    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: CGRect) {
        if drawsTime { owner?.drawTimeCanvas() } else { owner?.drawCanvas() }
    }
}

private final class NativeGlowView: PlatformView {
    private let glowLayer = CALayer()
    private var image: (color: CGColor, strength: CGFloat, outline: BustGlowOutline?)?

    #if os(macOS)
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        let host = CALayer()
        host.isGeometryFlipped = true
        host.masksToBounds = true
        layer = host
        wantsLayer = true
        setUp()
    }
    #else
    override init(frame frameRect: CGRect) {
        super.init(frame: frameRect)
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
        clipsToBounds = true
        setUp()
    }
    #endif
    required init?(coder: NSCoder) { nil }

    private func setUp() {
        glowLayer.isHidden = true
        glowLayer.contentsGravity = .resize
        #if os(macOS)
        layer?.addSublayer(glowLayer)
        #else
        layer.addSublayer(glowLayer)
        #endif
    }

    func show(_ placement: NativeGlowPlacement?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        guard let placement else {
            glowLayer.isHidden = true
            return
        }
        if image?.color != placement.color || image?.strength != placement.strength || image?.outline != placement.outline {
            glowLayer.contents = placement.outline.map {
                NativeBloubFrame.outlineGlowImage($0, color: placement.color, strength: placement.strength)
            } ?? NativeBloubFrame.glowImage(color: placement.color, strength: placement.strength)
            image = (placement.color, placement.strength, placement.outline)
        }
        glowLayer.frame = placement.frame
        glowLayer.isHidden = false
    }
}

@MainActor
private final class DisplayDriver: NSObject {
    weak var view: NativeAvatarView?
    @objc func frame(_ sender: CADisplayLink) { view?.advance(sender) }
}
