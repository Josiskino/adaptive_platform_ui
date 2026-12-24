// Run on macOS with swiftc <path to AvatarLoader.swift> test/native/AvatarLoaderTests.swift -o /tmp/avatar-tests && /tmp/avatar-tests
import Foundation
import ImageIO

private final class FixtureProtocol: URLProtocol {
    private static let lock = NSLock()
    private static var requestCount = 0
    private static var wasCancelled = false
    static var requests: Int { lock.withLock { requestCount } }
    static var cancelled: Bool { lock.withLock { wasCancelled } }
    static let fixture: Data = {
        let data = NSMutableData()
        let context = CGContext(data: nil, width: 2400, height: 1200, bitsPerComponent: 8,
                                bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let destination = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        precondition(CGImageDestinationFinalize(destination))
        return data as Data
    }()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.lock.withLock { Self.requestCount += 1 }
        let url = request.url!
        if url.path == "/pending" { return }
        let data = url.path == "/broken" ? Data() : Self.fixture
        let response = URLResponse(url: url, mimeType: "image/jpeg", expectedContentLength: data.count, textEncodingName: nil)
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {
        if request.url?.path == "/pending" { Self.lock.withLock { Self.wasCancelled = true } }
    }
}

@main
struct AvatarLoaderTests {
    static func waitUntil(_ done: () -> Bool) {
        let deadline = Date().addingTimeInterval(5)
        while !done() && Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        }
        precondition(done())
    }

    static func main() {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [FixtureProtocol.self]
        let session = URLSession(configuration: config)
        let url = "https://example.invalid/avatar"
        var loader: AvatarLoader<CGImage>? = AvatarLoader(session: session, pixelSize: 78) { $0 }
        var delivered = 0
        for _ in 0..<50 {
            loader!.load(url) { image in
                precondition(Thread.isMainThread)
                precondition(image?.width == 156 && image?.height == 78)
                delivered += 1
            }
        }
        waitUntil { delivered == 50 }
        precondition(FixtureProtocol.requests == 1)
        precondition(loader!.cached(url) != nil)
        loader!.load(url) { _ in delivered += 1 }
        precondition(delivered == 51 && FixtureProtocol.requests == 1)
        for i in 1...2 {
            loader!.load("https://example.invalid/broken") { image in
                precondition(image == nil)
                delivered += 1
            }
            waitUntil { delivered == 51 + i }
        }
        precondition(FixtureProtocol.requests == 3)
        loader!.load("https://example.invalid/pending") { _ in fatalError("Callback after disposal") }
        waitUntil { FixtureProtocol.requests == 4 }
        loader = nil
        waitUntil { FixtureProtocol.cancelled }
        session.invalidateAndCancel()
        print("50 concurrent loads, 1 request, 156x78 thumbnail, cache hit, failure retry and cancellation passed")
    }
}
