using Windows.Media.Capture;
using Windows.Media.FaceAnalysis;
using Windows.Media.Capture.Frames;
using Windows.Media.MediaProperties;
using Windows.Graphics.Imaging;

sealed class Camera
{
    CancellationTokenSource? active;
    readonly SemaphoreSlim gate = new(1);
    public void Enable(bool enabled, Action<object> send)
    {
        if (!enabled) { active?.Cancel(); active = null; return; }
        if (active != null) return;
        active = new();
        _ = Track(active, send);
    }
    async Task Track(CancellationTokenSource source, Action<object> send)
    {
        var token = source.Token;
        await gate.WaitAsync();
        try
        {
            token.ThrowIfCancellationRequested();
            using var capture = new MediaCapture();
            await capture.InitializeAsync(new MediaCaptureInitializationSettings
            {
                StreamingCaptureMode = StreamingCaptureMode.Video,
                SharingMode = MediaCaptureSharingMode.SharedReadOnly,
                MemoryPreference = MediaCaptureMemoryPreference.Cpu
            });
            var detector = await FaceDetector.CreateAsync();
            token.ThrowIfCancellationRequested();
            var input = capture.FrameSources.Values.FirstOrDefault(s => s.Info.SourceKind == MediaFrameSourceKind.Color);
            if (input == null) { send(new { cameraError = "camera.not_found" }); return; }
            var format = input.CurrentFormat.VideoFormat;
            uint height = 320 * format.Height / Math.Max(1u, format.Width);
            using var reader = await capture.CreateFrameReaderAsync(input, MediaEncodingSubtypes.Bgra8, new BitmapSize { Width = 320, Height = height });
            if (await reader.StartAsync() != MediaFrameReaderStartStatus.Success)
            {
                send(new { cameraError = "camera.in_use" });
                return;
            }
            var last = Environment.TickCount64;
            while (!token.IsCancellationRequested)
            {
                using var sample = reader.TryAcquireLatestFrame();
                using var bitmap = sample?.VideoMediaFrame?.SoftwareBitmap;
                if (bitmap == null)
                {
                    if (Environment.TickCount64 - last > 5000) { send(new { cameraError = "camera.no_frames" }); return; }
                    await Task.Delay(100, token);
                    continue;
                }
                last = Environment.TickCount64;
                using var frame = SoftwareBitmap.Convert(bitmap, BitmapPixelFormat.Gray8);
                var faces = await detector.DetectFacesAsync(frame);
                token.ThrowIfCancellationRequested();
                var targets = faces.Select(face =>
                {
                    var box = face.FaceBox;
                    return new { x = 1 - (box.X + box.Width / 2.0) / frame.PixelWidth, y = (box.Y + box.Height / 2.0) / frame.PixelHeight, size = (double)box.Width / frame.PixelWidth };
                }).ToArray();
                send(new { faces = targets });
                await Task.Delay(targets.Length == 0 ? 450 : 125, token);
            }
        }
        catch (OperationCanceledException) { }
        catch (Exception e)
        {
            if (!token.IsCancellationRequested) send(new { cameraError = e is UnauthorizedAccessException ? "camera.access_denied" : "camera.detection_failed" });
        }
        finally
        {
            if (active == source) active = null;
            source.Dispose();
            gate.Release();
        }
    }
}
