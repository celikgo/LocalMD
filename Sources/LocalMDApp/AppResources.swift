import Foundation

enum AppResources {
    /// SwiftPM's generated executable accessor also embeds a build-machine path.
    /// Prefer the conventional packaged location so distributed apps are self-contained.
    static let bundle: Bundle = {
        if let resources = Bundle.main.resourceURL,
           let bundled = Bundle(url: resources.appendingPathComponent("LocalMD_LocalMDApp.bundle")) {
            return bundled
        }
        return Bundle.module
    }()
}
