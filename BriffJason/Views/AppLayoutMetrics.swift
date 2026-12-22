import CoreGraphics

/// Shared horizontal measures for the sidebar and the top-bar lane above it.
enum AppLayoutMetrics {
    /// Wide enough for the complete "Briff Jason" wordmark and icon in the
    /// sidebar-width top-bar lane.
    static let sidebarWidth: CGFloat = 380
    static let windowControlInset: CGFloat = 84
    static let toolbarTrailingInset: CGFloat = 16

    /// Wide enough for both "Indent" and the wider "Compact" label, so the
    /// formatting control never changes width as its cycle advances.
    static let formatControlWidth: CGFloat = 88

    /// The sidebar lane ends at the sidebar’s trailing edge, leaving the file
    /// toolbar controls to start in the view’s own top-bar area.
    static let sidebarToolbarWidth = sidebarWidth - windowControlInset
}
