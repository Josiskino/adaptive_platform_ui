import Foundation
import ImageIO

/// One loader per native view. Requests and completions run on the main
/// thread, while ImageIO decodes thumbnails on the session's worker queue.
final class AvatarLoader<Image: AnyObject> {
    private let session: URLSession
    private let pixelSize: Int
    private let render: (CGImage) -> Image
    private let cache = NSCache<NSString, Image>()
    private var tasks: [String: URLSessionDataTask] = [:]
    private var callbacks: [String: [(Image?) -> Void]] = [:]

    init(session: URLSession = .shared, pixelSize: Int, render: @escaping (CGImage) -> Image) {
        self.session = session
        self.pixelSize = pixelSize
        self.render = render
    }

    deinit {
        for task in tasks.values { task.cancel() }
    }

    func cached(_ key: String) -> Image? {
        cache.object(forKey: key as NSString)
    }

    func isLoading(_ key: String) -> Bool {
        tasks[key] != nil
    }

    func load(_ key: String, completion: @escaping (Image?) -> Void) {
        if let image = cached(key) { return completion(image) }
        guard let url = URL(string: key), !key.isEmpty else { return completion(nil) }
        callbacks[key, default: []].append(completion)
        guard tasks[key] == nil else { return }

        let task = session.dataTask(with: url) { [weak self, pixelSize, render] data, _, error in
            let image = error == nil ? data.flatMap { Self.thumbnail($0, side: pixelSize) }.map(render) : nil
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.tasks[key] = nil
                if let image = image { self.cache.setObject(image, forKey: key as NSString) }
                let pending = self.callbacks.removeValue(forKey: key) ?? []
                for callback in pending { callback(image) }
            }
        }
        tasks[key] = task
        task.resume()
    }

    private static func thumbnail(_ data: Data, side: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = info[kCGImagePropertyPixelWidth] as? Int,
              let height = info[kCGImagePropertyPixelHeight] as? Int,
              min(width, height) > 0 else { return nil }

        // Aspect fill needs the short edge to cover the avatar, even for
        // landscape photos. Never ask ImageIO to enlarge a small source.
        let scale = min(1, Double(side) / Double(min(width, height)))
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: Int(ceil(Double(max(width, height)) * scale)),
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
