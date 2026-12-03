#if os(macOS)
import AppKit
#else
import UIKit
#endif
import AVFoundation
import Combine
import Vision

@MainActor
final class CameraTracker: ObservableObject {
    @Published private(set) var status = AppMessage("camera.off")
    @Published private(set) var isRunning = false
    @Published private(set) var captureSummary: AppMessage?

    var onObservation: ((CameraObservation) -> Void)?

    var frameRotation: CameraFrameRotation = .upright {
        didSet { if frameRotation != oldValue { engine.setRotation(frameRotation) } }
    }

    private var faceTracks = CameraFaceTracks()
    private var handTracks = CameraHandTracks()

    private var requestID: UUID?
    private var captureRequestedID: UUID?
    private var startPending = false
    private var permissionRequestPending = false
    private let deviceAvailable: () -> Bool
    private let authorizationStatus: () -> AVAuthorizationStatus
    private let requestPermission: (@escaping @Sendable (Bool) -> Void) -> Void
    private let makeEngine: (@escaping (UUID, CameraEvent) -> Void) -> CameraCaptureBackend

    convenience init() {
        self.init(
            deviceAvailable: { CameraDevice.preferred() != nil },
            authorizationStatus: { AVCaptureDevice.authorizationStatus(for: .video) },
            requestPermission: { AVCaptureDevice.requestAccess(for: .video, completionHandler: $0) },
            makeEngine: { CameraCaptureEngine(receive: $0) }
        )
    }

    init(deviceAvailable: @escaping () -> Bool,
         authorizationStatus: @escaping () -> AVAuthorizationStatus,
         requestPermission: @escaping (@escaping @Sendable (Bool) -> Void) -> Void,
         makeEngine: @escaping (@escaping (UUID, CameraEvent) -> Void) -> CameraCaptureBackend) {
        self.deviceAvailable = deviceAvailable
        self.authorizationStatus = authorizationStatus
        self.requestPermission = requestPermission
        self.makeEngine = makeEngine
    }

    private lazy var engine: CameraCaptureBackend = makeEngine { [weak self] id, event in
        DispatchQueue.main.async { [weak self] in
            guard let self, self.requestID == id else { return }
            switch event {
            case .ready(let summary):
                self.startPending = false
                self.isRunning = true
                self.captureSummary = summary
                self.status = AppMessage("camera.searching")
            case .faces(let detections, let handDetections, let time):
                self.startPending = false
                if !self.isRunning { self.isRunning = true }
                let faces = self.faceTracks.update(detections, at: time)
                let hands = self.handTracks.update(handDetections, faces: faces, at: time)
                let observation = CameraObservation.frame(faces, hands: hands)
                let someone = observation.seesSomeone(at: time)
                self.engine.setSomeoneInView(someone)
                let message = AppMessage(faces.isEmpty && !someone ? "camera.no_face" : "camera.tracking")
                if self.status != message { self.status = message }
                self.onObservation?(observation)
            case .unavailable(let message):
                self.startPending = false
                self.isRunning = false
                self.status = message
                self.clearObservations()
            }
        }
    }

    func start(requestPermissionIfNeeded: Bool = true) {
        guard !isRunning, !startPending else { return }
        guard deviceAvailable() else {
            stop()
            status = AppMessage("camera.not_found")
            return
        }
        let id = UUID()
        requestID = id
        startPending = true
        clearObservations()
        engine.stop()
        captureSummary = nil
        switch authorizationStatus() {
        case .authorized:
            beginCapture(id: id)
        case .notDetermined:
            guard requestPermissionIfNeeded else {
                requestID = nil
                startPending = false
                status = AppMessage("camera.request_access")
                return
            }
            status = AppMessage("camera.request_access")
            guard !permissionRequestPending else { return }
            permissionRequestPending = true
            requestPermission { [weak self] granted in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.permissionRequestPending = false
                    guard let currentID = self.requestID else { return }
                    if granted {
                        self.beginCapture(id: currentID)
                    } else {
                        self.startPending = false
                        self.status = AppMessage("camera.access_not_granted")
                    }
                }
            }
        case .denied:
            startPending = false
            status = AppMessage("camera.access_denied")
        case .restricted:
            startPending = false
            status = AppMessage("camera.access_restricted")
        @unknown default:
            startPending = false
            status = AppMessage("camera.access_unknown")
        }
    }

    func stop() {
        requestID = nil
        captureRequestedID = nil
        startPending = false
        isRunning = false
        captureSummary = nil
        status = AppMessage("camera.off")
        clearObservations()
        engine.stop()
    }

    private func clearObservations() {
        faceTracks = CameraFaceTracks()
        handTracks = CameraHandTracks()
        onObservation?(.unavailable)
    }

    func openPrivacySettings() {
        #if os(macOS)
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") else { return }
        NSWorkspace.shared.open(url)
        #else
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
        #endif
    }

    private func beginCapture(id: UUID) {
        guard requestID == id, captureRequestedID != id else { return }
        captureRequestedID = id
        status = AppMessage("camera.connecting")
        engine.start(id: id)
    }
}

enum CameraDevice {
    static func preferred() -> AVCaptureDevice? {
        #if os(macOS)
        AVCaptureDevice.default(for: .video)
        #else
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
        #endif
    }
}

enum CameraGazeMapping {
    static func normalizedPoint(in face: CGRect) -> CGPoint {
        CGPoint(x: clamp(1 - 2 * face.midX), y: clamp(1 - 2 * face.midY))
    }

    static func supportedFrameRate(minimum: Double, maximum: Double, desired: Double = CameraRate.capture) -> Double? {
        guard minimum.isFinite, maximum.isFinite, desired.isFinite,
              minimum > 0, maximum >= minimum, desired > 0 else { return nil }
        return min(maximum, max(minimum, desired))
    }

    private static func clamp(_ value: CGFloat) -> CGFloat { min(1, max(-1, value)) }
}

enum CameraRate {
    static let capture: Double = 5
    static let watching: TimeInterval = 0.15
    static let idle: TimeInterval = 0.45
    static let nobodyAfter: TimeInterval = 2

    static func analysisInterval(sinceSomeone: TimeInterval, thermal: ProcessInfo.ThermalState) -> TimeInterval {
        if runsHot(thermal) { return idle }
        return sinceSomeone > nobodyAfter ? idle : watching
    }

    static let handInterval: TimeInterval = 0.35

    static func searchesHands(sinceHands: TimeInterval, thermal: ProcessInfo.ThermalState) -> Bool {
        !runsHot(thermal) && sinceHands >= handInterval
    }

    private static func runsHot(_ thermal: ProcessInfo.ThermalState) -> Bool {
        thermal == .serious || thermal == .critical
    }
}

enum CameraEvent {
    case ready(AppMessage)
    case faces([CGRect], hands: [CameraHandDetection]? = nil, at: TimeInterval)
    case unavailable(AppMessage)
}

protocol CameraCaptureBackend: AnyObject {
    func start(id: UUID)
    func stop()
    func setRotation(_ rotation: CameraFrameRotation)
    func setSomeoneInView(_ seen: Bool)
}

extension CameraCaptureBackend {
    func setRotation(_ rotation: CameraFrameRotation) {}
    func setSomeoneInView(_ seen: Bool) {}
}

enum CameraFrameRotation: Equatable {
    case upright, portrait, portraitUpsideDown, landscapeLeft, landscapeRight

    var videoRotationAngle: CGFloat? {
        switch self {
        case .upright: return nil
        case .portrait: return 90
        case .portraitUpsideDown: return 270
        case .landscapeRight: return 180
        case .landscapeLeft: return 0
        }
    }
}

final class CameraFaceDetector {
    static let handConfidence: Float = 0.5
    static let handPoints = 10
    static let pointConfidence: Float = 0.3
    static let smallestHand: CGFloat = 0.04
    static let handMargin: CGFloat = 0.15

    private let request = VNDetectFaceRectanglesRequest()
    private let handRequest: VNDetectHumanHandPoseRequest = {
        let request = VNDetectHumanHandPoseRequest()
        request.maximumHandCount = CameraHandTracks.maximumReported
        return request
    }()

    func faces(in pixelBuffer: CVPixelBuffer) throws -> [CGRect] {
        try detect(in: pixelBuffer, findsHands: false).faces
    }

    func detect(in pixelBuffer: CVPixelBuffer, findsHands: Bool) throws -> (faces: [CGRect], hands: [CameraHandDetection]?) {
        let requests: [VNRequest] = findsHands ? [request, handRequest] : [request]
        try VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up).perform(requests)
        let faces = request.results?.map(\.boundingBox) ?? []
        guard findsHands else { return (faces, nil) }
        return (faces, (handRequest.results ?? []).compactMap(Self.hand))
    }

    static func hand(from observation: VNHumanHandPoseObservation) -> CameraHandDetection? {
        guard observation.confidence >= handConfidence,
              let points = try? observation.recognizedPoints(.all) else { return nil }
        let sure = points.filter { $0.value.confidence >= pointConfidence }
        guard sure.count >= handPoints else { return nil }
        let xs = sure.values.map(\.location.x), ys = sure.values.map(\.location.y)
        guard let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max() else { return nil }
        let core = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
        let bounds = core.insetBy(dx: -core.width * handMargin, dy: -core.height * handMargin)
        guard bounds.width >= smallestHand else { return nil }
        let palmJoints: [VNHumanHandPoseObservation.JointName] = [.wrist, .indexMCP, .middleMCP, .ringMCP, .littleMCP]
        let palmPoints = palmJoints.compactMap { sure[$0]?.location }
        let palm = palmPoints.isEmpty
            ? CGPoint(x: bounds.midX, y: bounds.midY)
            : CGPoint(x: palmPoints.map(\.x).reduce(0, +) / CGFloat(palmPoints.count),
                      y: palmPoints.map(\.y).reduce(0, +) / CGFloat(palmPoints.count))
        return CameraHandDetection(bounds: bounds, palm: palm)
    }
}

private final class CameraCaptureEngine: NSObject, CameraCaptureBackend, AVCaptureVideoDataOutputSampleBufferDelegate {
    private let queue = DispatchQueue(label: "app.watchu.camera", qos: .userInitiated)
    private let session = AVCaptureSession()
    private let receive: (UUID, CameraEvent) -> Void
    private var activeID: UUID?
    private var activeDeviceID: String?
    private var activeOutput: AVCaptureVideoDataOutput?
    private var observers: [NSObjectProtocol] = []
    private var watchdog: DispatchSourceTimer?
    private var lastFrameTime = 0.0
    private var lastAnalysisTime = 0.0
    private var lastHandSearchTime = 0.0
    private var lastSomeoneTime = 0.0
    private var analysisFailures = 0
    private var isInterrupted = false
    private var rotation = CameraFrameRotation.upright
    private let detector = CameraFaceDetector()

    init(receive: @escaping (UUID, CameraEvent) -> Void) {
        self.receive = receive
        super.init()
        installObservers()
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
        watchdog?.cancel()
        let captureSession = session
        queue.async {
            if captureSession.isRunning { captureSession.stopRunning() }
        }
    }

    func start(id: UUID) {
        queue.async { [weak self] in
            guard let self else { return }
            self.stopSession()
            self.activeID = id
            do {
                let summary = try self.configure()
                self.lastAnalysisTime = 0
                self.lastHandSearchTime = 0
                self.lastFrameTime = ProcessInfo.processInfo.systemUptime
                self.lastSomeoneTime = self.lastFrameTime
                self.analysisFailures = 0
                self.session.startRunning()
                guard self.session.isRunning else {
                    self.fail(AppMessage("camera.start_failed"))
                    return
                }
                self.emit(.ready(summary))
                self.startWatchdog()
            } catch {
                if case CaptureError.message(let message) = error {
                    self.fail(message)
                } else {
                    self.fail(.verbatim(error.localizedDescription))
                }
            }
        }
    }

    func stop() {
        queue.async { [weak self] in
            guard let self else { return }
            self.activeID = nil
            self.stopSession()
        }
    }

    func setRotation(_ rotation: CameraFrameRotation) {
        queue.async { [weak self] in
            guard let self else { return }
            self.rotation = rotation
            self.applyRotation()
        }
    }

    func setSomeoneInView(_ seen: Bool) {
        guard seen else { return }
        queue.async { [weak self] in
            self?.lastSomeoneTime = ProcessInfo.processInfo.systemUptime
        }
    }

    private func applyRotation() {
        guard let angle = rotation.videoRotationAngle,
              let connection = activeOutput?.connection(with: .video),
              connection.isVideoRotationAngleSupported(angle) else { return }
        if connection.videoRotationAngle != angle { connection.videoRotationAngle = angle }
    }

    private func configure() throws -> AppMessage {
        guard let device = CameraDevice.preferred() else {
            throw CaptureError.message(AppMessage("camera.not_found"))
        }
        let input: AVCaptureDeviceInput
        do { input = try AVCaptureDeviceInput(device: device) }
        catch { throw CaptureError.message(AppMessage("camera.connect_failed", error.localizedDescription)) }

        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.inputs.forEach(session.removeInput)
        session.outputs.forEach(session.removeOutput)
        guard session.canAddInput(input) else {
            throw CaptureError.message(AppMessage("camera.in_use"))
        }
        session.addInput(input)
        activeDeviceID = device.uniqueID

        if session.canSetSessionPreset(.vga640x480) { session.sessionPreset = .vga640x480 }
        let selected = device.formats.filter {
            let size = CMVideoFormatDescriptionGetDimensions($0.formatDescription)
            return size.width >= 320 && size.height >= 240 && !$0.videoSupportedFrameRateRanges.isEmpty
        }.min { formatScore($0) < formatScore($1) }

        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }
            if let selected { device.activeFormat = selected }
            if let choice = device.activeFormat.videoSupportedFrameRateRanges.compactMap({ range -> (Double, AVFrameRateRange)? in
                guard let rate = CameraGazeMapping.supportedFrameRate(minimum: range.minFrameRate, maximum: range.maxFrameRate) else { return nil }
                return (rate, range)
            }).min(by: { abs($0.0 - CameraRate.capture) < abs($1.0 - CameraRate.capture) }) {
                var duration = CMTime(seconds: 1 / choice.0, preferredTimescale: 1_000_000_000)
                if CMTimeCompare(duration, choice.1.minFrameDuration) < 0 { duration = choice.1.minFrameDuration }
                if CMTimeCompare(duration, choice.1.maxFrameDuration) > 0 { duration = choice.1.maxFrameDuration }
                device.activeVideoMinFrameDuration = duration
                device.activeVideoMaxFrameDuration = duration
            }
        } catch {
            throw CaptureError.message(AppMessage("camera.configure_failed", error.localizedDescription))
        }

        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddOutput(output) else {
            throw CaptureError.message(AppMessage("camera.frame_read_failed"))
        }
        session.addOutput(output)
        activeOutput = output
        let preferred: [OSType] = [kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
                                  kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                                  kCVPixelFormatType_32BGRA]
        if let pixelFormat = preferred.first(where: { output.availableVideoPixelFormatTypes.contains($0) }) {
            output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: pixelFormat]
        }
        if let connection = output.connection(with: .video), connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = false
        }
        applyRotation()
        let size = CMVideoFormatDescriptionGetDimensions(device.activeFormat.formatDescription)
        let seconds = CMTimeGetSeconds(device.activeVideoMinFrameDuration)
        let fps = seconds > 0 ? Int((1 / seconds).rounded()) : 0
        return AppMessage("camera.capture_summary", device.localizedName, String(size.width), String(size.height), String(fps))
    }

    private func formatScore(_ format: AVCaptureDevice.Format) -> Double {
        let size = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
        return abs(Double(size.width) - 640) + abs(Double(size.height) - 480)
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard activeID != nil, !isInterrupted, output === activeOutput else { return }
        let now = ProcessInfo.processInfo.systemUptime
        lastFrameTime = now
        let thermal = ProcessInfo.processInfo.thermalState
        let interval = CameraRate.analysisInterval(sinceSomeone: now - lastSomeoneTime, thermal: thermal)
        guard now - lastAnalysisTime >= interval,
              let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lastAnalysisTime = now
        do {
            let findsHands = CameraRate.searchesHands(sinceHands: now - lastHandSearchTime, thermal: thermal)
            if findsHands { lastHandSearchTime = now }
            let found = try detector.detect(in: pixelBuffer, findsHands: findsHands)
            analysisFailures = 0
            emit(.faces(found.faces, hands: found.hands, at: now))
        } catch {
            analysisFailures += 1
            if analysisFailures >= 3 { fail(AppMessage("camera.detection_failed")) }
        }
    }

    private func installObservers() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: nil) { [weak self] note in
            let detail = (note.userInfo?[AVCaptureSessionErrorKey] as? NSError)
                .map { AppMessage.verbatim($0.localizedDescription) } ?? AppMessage("camera.reconnect")
            self?.queue.async { [weak self] in self?.fail(.localized("camera.connection_lost", [detail])) }
        })
        observers.append(center.addObserver(forName: AVCaptureSession.wasInterruptedNotification, object: session, queue: nil) { [weak self] _ in
            self?.queue.async { [weak self] in
                guard let self, self.activeID != nil else { return }
                self.isInterrupted = true
                self.watchdog?.cancel()
                self.watchdog = nil
                self.emit(.unavailable(AppMessage("camera.interrupted")))
            }
        })
        observers.append(center.addObserver(forName: AVCaptureSession.interruptionEndedNotification, object: session, queue: nil) { [weak self] _ in
            self?.queue.async { [weak self] in
                guard let self, self.activeID != nil, self.isInterrupted else { return }
                if !self.session.isRunning { self.session.startRunning() }
                if self.session.isRunning {
                    self.isInterrupted = false
                    self.analysisFailures = 0
                    self.lastFrameTime = ProcessInfo.processInfo.systemUptime
                    self.lastAnalysisTime = 0
                    self.lastHandSearchTime = 0
                    self.startWatchdog()
                } else {
                    self.fail(AppMessage("camera.not_resumed"))
                }
            }
        })
        observers.append(center.addObserver(forName: AVCaptureDevice.wasDisconnectedNotification, object: nil, queue: nil) { [weak self] note in
            let deviceID = (note.object as? AVCaptureDevice)?.uniqueID
            self?.queue.async { [weak self] in
                guard let self, deviceID == self.activeDeviceID else { return }
                self.fail(AppMessage("camera.disconnected"))
            }
        })
    }

    private func startWatchdog() {
        watchdog?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 2, repeating: 2)
        timer.setEventHandler { [weak self] in
            guard let self, self.activeID != nil else { return }
            if ProcessInfo.processInfo.systemUptime - self.lastFrameTime > 6 {
                self.fail(AppMessage("camera.no_frames"))
            }
        }
        watchdog = timer
        timer.resume()
    }

    private func emit(_ event: CameraEvent) {
        if let activeID { receive(activeID, event) }
    }

    private func fail(_ message: AppMessage) {
        guard activeID != nil else { return }
        emit(.unavailable(message))
        activeID = nil
        stopSession()
    }

    private func stopSession() {
        isInterrupted = false
        watchdog?.cancel()
        watchdog = nil
        if session.isRunning { session.stopRunning() }
        session.outputs.compactMap { $0 as? AVCaptureVideoDataOutput }.forEach {
            $0.setSampleBufferDelegate(nil, queue: nil)
        }
        session.beginConfiguration()
        session.inputs.forEach(session.removeInput)
        session.outputs.forEach(session.removeOutput)
        session.commitConfiguration()
        activeDeviceID = nil
        activeOutput = nil
    }

    private enum CaptureError: Error {
        case message(AppMessage)
    }
}

enum CameraIssue: Equatable {
    case permission, missing, busy, interrupted

    var titleKey: String {
        switch self {
        case .permission: return "camera.card.permission_title"
        case .missing: return "camera.card.missing_title"
        case .busy: return "camera.card.busy_title"
        case .interrupted: return "camera.card.interrupted_title"
        }
    }
}

extension CameraIssue {
    init?(status: AppMessage) {
        guard case .localized(let key, _) = status else { return nil }
        switch key {
        case "camera.access_denied", "camera.access_not_granted", "camera.access_restricted", "camera.access_unknown":
            self = .permission
        case "camera.not_found", "camera.disconnected":
            self = .missing
        case "camera.in_use", "camera.start_failed":
            self = .busy
        case "camera.interrupted", "camera.not_resumed", "camera.connection_lost", "camera.no_frames",
             "camera.frame_read_failed", "camera.detection_failed", "camera.configure_failed",
             "camera.connect_failed", "camera.reconnect":
            self = .interrupted
        default:
            return nil
        }
    }
}

extension CameraTracker {
    var issue: CameraIssue? { CameraIssue(status: status) }
}
