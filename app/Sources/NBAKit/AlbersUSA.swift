import Foundation

/// The projection of d3's geoAlbersUsa, scaled by 1300 onto a 975 × 610 canvas: the one us-atlas's
/// pre-projected shapes are drawn with. Alaska and Hawaii sit in their insets, bottom left.
public enum AlbersUSA {
    public static let width = 975.0
    public static let height = 610.0
    static let k = 1300.0
    static let x = 487.5
    static let y = 305.0

    /// A conic equal-area projection, as d3 builds it: rotated, centred, scaled and moved.
    struct Conic {
        let n, c, r0, rotate, cx, cy, scale, tx, ty: Double
        /// Where its points may land: a point outside is not its own.
        let extent: (Double, Double, Double, Double)

        init(parallels: (Double, Double), rotate: Double, center: (Double, Double), scale: Double,
             translate: (Double, Double), extent: (Double, Double, Double, Double)) {
            let sy0 = sin(parallels.0 * .pi / 180)
            n = (sy0 + sin(parallels.1 * .pi / 180)) / 2
            c = 1 + sy0 * (2 * n - sy0)
            r0 = c.squareRoot() / n
            self.rotate = rotate * .pi / 180
            self.scale = scale
            tx = translate.0
            ty = translate.1
            self.extent = extent
            // The centre is given after the rotation.
            let (px, py) = Conic.raw(center.0 * .pi / 180, center.1 * .pi / 180, n: n, c: c, r0: r0)
            cx = px
            cy = py
        }

        static func raw(_ lambda: Double, _ phi: Double, n: Double, c: Double, r0: Double) -> (Double, Double) {
            let r = max(0, c - 2 * n * sin(phi)).squareRoot() / n
            return (r * sin(lambda * n), r0 - r * cos(lambda * n))
        }

        func callAsFunction(longitude: Double, latitude: Double) -> (x: Double, y: Double)? {
            var lambda = longitude * .pi / 180 + rotate
            if lambda > .pi { lambda -= 2 * .pi } else if lambda < -.pi { lambda += 2 * .pi }
            let (px, py) = Conic.raw(lambda, latitude * .pi / 180, n: n, c: c, r0: r0)
            let point = (x: tx + scale * (px - cx), y: ty - scale * (py - cy))
            guard point.x >= extent.0, point.y >= extent.1, point.x <= extent.2, point.y <= extent.3 else { return nil }
            return point
        }
    }

    static let lower48 = Conic(parallels: (29.5, 45.5), rotate: 96, center: (-0.6, 38.7), scale: k, translate: (x, y),
                               extent: (x - 0.455 * k, y - 0.238 * k, x + 0.455 * k, y + 0.238 * k))
    static let alaska = Conic(parallels: (55, 65), rotate: 154, center: (-2, 58.5), scale: 0.35 * k,
                              translate: (x - 0.307 * k, y + 0.201 * k),
                              extent: (x - 0.425 * k, y + 0.120 * k, x - 0.214 * k, y + 0.234 * k))
    static let hawaii = Conic(parallels: (8, 18), rotate: 157, center: (-3, 19.9), scale: k,
                              translate: (x - 0.205 * k, y + 0.212 * k),
                              extent: (x - 0.214 * k, y + 0.166 * k, x - 0.115 * k, y + 0.234 * k))

    /// Where a place is on the canvas; nil outside the United States.
    public static func project(latitude: Double, longitude: Double) -> (x: Double, y: Double)? {
        lower48(longitude: longitude, latitude: latitude)
            ?? alaska(longitude: longitude, latitude: latitude)
            ?? hawaii(longitude: longitude, latitude: latitude)
    }
}
