public enum ScreenPreviewSize {
    public static func resolve(width: Int, height: Int) -> (width: Int, height: Int)? {
        guard width > 0, height > 0 else { return nil }
        let factor = min(1.0, 320.0 / Double(max(width, height)))
        return (max(1, Int(Double(width) * factor)), max(1, Int(Double(height) * factor)))
    }
}
