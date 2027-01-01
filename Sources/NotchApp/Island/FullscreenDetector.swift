import AppKit

/// Finds displays that are showing a fullscreen app's space.
///
/// A normal space always has desktop windows on screen behind everything: Finder's icon layer and the wallpaper.
/// A fullscreen or Split View space has neither. Checking for them tells a real fullscreen space apart from a
/// maximised window, which can be just as large when the menu bar and Dock are set to hide.
/// Window owners, layers and bounds are public information; only window titles and contents need Screen Recording.
/// The alternatives are worse: comparing window sizes confuses those two cases, and asking for a window's fullscreen
/// attribute needs Accessibility.
@MainActor enum FullscreenDetector {
    /// These also draw full-size windows below all others, but do so in fullscreen spaces too.
    private static let systemOwners: Set<String> = ["Dock", "Window Server"]

    static func fullscreenDisplays(among displays: Set<CGDirectDisplayID>) -> Set<CGDirectDisplayID> {
        // Without an answer, keep the island visible.
        guard let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]],
              !windows.isEmpty else { return [] }

        let desktops = windows.compactMap { window -> CGRect? in
            guard let layer = window[kCGWindowLayer as String] as? Int, layer < 0,
                  let owner = window[kCGWindowOwnerName as String] as? String, !systemOwners.contains(owner),
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary else { return nil }
            return CGRect(dictionaryRepresentation: bounds)
        }
        return displays.filter { display in
            !desktops.contains { $0.contains(CGDisplayBounds(display)) }
        }
    }
}
