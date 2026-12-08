import UIKit

enum PrototypeTabIcon {
    enum Kind: Equatable { case home, ai, post, news, me }
    static func image(_ kind: Kind, selected: Bool) -> UIImage {
        let size: CGFloat = kind == .post ? 44 : 28
        return UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { output in
            let ctx = output.cgContext
            let path = UIBezierPath()
            switch kind {
            case .post: path.append(UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: 44, height: 44)))
            case .home:
                path.move(to: CGPoint(x: 2, y: 7)); path.addQuadCurve(to: CGPoint(x: 26, y: 7), controlPoint: CGPoint(x: 14, y: 10)); path.addLine(to: CGPoint(x: 23, y: 3)); path.addLine(to: CGPoint(x: 5, y: 3)); path.close()
                path.append(UIBezierPath(roundedRect: CGRect(x: 3, y: 11, width: 22, height: 5), cornerRadius: 2))
                path.append(UIBezierPath(rect: CGRect(x: 6, y: 15, width: 5, height: 11)))
                path.append(UIBezierPath(rect: CGRect(x: 17, y: 15, width: 5, height: 11)))
                path.append(UIBezierPath(rect: CGRect(x: 10, y: 16, width: 8, height: 4)))
            case .ai: path.append(UIBezierPath(ovalIn: CGRect(x: 3, y: 3, width: 22, height: 22)))
            case .news:
                path.append(UIBezierPath(roundedRect: CGRect(x: 2, y: 4, width: 24, height: 20), cornerRadius: 10))
                path.move(to: CGPoint(x: 6, y: 18)); path.addLine(to: CGPoint(x: 4, y: 27)); path.addLine(to: CGPoint(x: 14, y: 22)); path.close()
            case .me: path.append(UIBezierPath(roundedRect: CGRect(x: 4, y: 3, width: 21, height: 23), cornerRadius: 10))
            }
            ctx.saveGState(); path.addClip()
            if selected || kind == .post {
                let colors = [PrototypeUI.sky.cgColor, UIColor(red: 1, green: 0.95, blue: 0.82, alpha: 1).cgColor] as CFArray
                if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                    ctx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size * 0.6, y: size), options: [])
                }
            } else { UIColor(white: 0.65, alpha: 1).setFill(); ctx.fill(CGRect(x: 0, y: 0, width: size, height: size)) }
            ctx.restoreGState(); UIColor.black.setFill(); UIColor.black.setStroke()
            switch kind {
            case .post:
                let plus = UIBezierPath(); plus.move(to: CGPoint(x: 22, y: 11)); plus.addLine(to: CGPoint(x: 22, y: 33)); plus.move(to: CGPoint(x: 11, y: 22)); plus.addLine(to: CGPoint(x: 33, y: 22)); plus.lineWidth = 2.5; plus.lineCapStyle = .round; plus.stroke()
            case .ai:
                UIBezierPath(roundedRect: CGRect(x: 7, y: 8, width: 14, height: 13), cornerRadius: 6).fill()
                (selected ? UIColor(red: 0.85, green: 0.96, blue: 0.95, alpha: 1) : UIColor(white: 0.65, alpha: 1)).setFill()
                UIBezierPath(ovalIn: CGRect(x: 10, y: 12, width: 3, height: 5)).fill(); UIBezierPath(ovalIn: CGRect(x: 16, y: 12, width: 3, height: 5)).fill()
            case .news:
                for x: CGFloat in [8, 14, 20] { UIBezierPath(ovalIn: CGRect(x: x - 1.3, y: 12, width: 2.6, height: 2.6)).fill() }
            case .me:
                UIBezierPath(ovalIn: CGRect(x: 10, y: 11, width: 2.5, height: 4)).fill(); UIBezierPath(ovalIn: CGRect(x: 17, y: 11, width: 2.5, height: 4)).fill()
            case .home: break
            }
        }.withRenderingMode(.alwaysOriginal)
    }
}
