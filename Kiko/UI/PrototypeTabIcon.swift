import UIKit

enum ClimbTabIcon {
    static func image(_ index: Int, selected: Bool) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 28, height: 28)).image { _ in
            (selected ? ClimbUI.lime : ClimbUI.secondary).setFill()
            let shape = UIBezierPath()
            if index == 0 {
                shape.move(to: CGPoint(x: 14, y: 1)); shape.addCurve(to: CGPoint(x: 3, y: 17), controlPoint1: CGPoint(x: 7, y: 6), controlPoint2: CGPoint(x: 3, y: 11)); shape.addLine(to: CGPoint(x: 3, y: 22)); shape.addQuadCurve(to: CGPoint(x: 9, y: 28), controlPoint: CGPoint(x: 3, y: 28)); shape.addLine(to: CGPoint(x: 19, y: 28)); shape.addQuadCurve(to: CGPoint(x: 25, y: 22), controlPoint: CGPoint(x: 25, y: 28)); shape.addLine(to: CGPoint(x: 25, y: 17)); shape.addCurve(to: CGPoint(x: 14, y: 1), controlPoint1: CGPoint(x: 25, y: 11), controlPoint2: CGPoint(x: 21, y: 6)); shape.fill()
                ClimbUI.background.setFill(); UIBezierPath(ovalIn: CGRect(x: 10.5, y: 17, width: 7, height: 7)).fill()
            } else if index == 1 {
                UIBezierPath(roundedRect: CGRect(x: 1, y: 3, width: 26, height: 19), cornerRadius: 7).fill()
                shape.move(to: CGPoint(x: 7, y: 19)); shape.addLine(to: CGPoint(x: 6, y: 28)); shape.addLine(to: CGPoint(x: 16, y: 20)); shape.close(); shape.fill()
                ClimbUI.background.setFill(); for x: CGFloat in [7, 14, 21] { UIBezierPath(ovalIn: CGRect(x: x - 1.5, y: 10, width: 3, height: 3)).fill() }
            } else {
                UIBezierPath(ovalIn: CGRect(x: 8, y: 0, width: 12, height: 12)).fill()
                shape.move(to: CGPoint(x: 2, y: 27)); shape.addCurve(to: CGPoint(x: 26, y: 27), controlPoint1: CGPoint(x: 0, y: 8), controlPoint2: CGPoint(x: 28, y: 8)); shape.addQuadCurve(to: CGPoint(x: 2, y: 27), controlPoint: CGPoint(x: 14, y: 30)); shape.fill()
                ClimbUI.background.setStroke(); let smile = UIBezierPath(); smile.move(to: CGPoint(x: 11, y: 7)); smile.addQuadCurve(to: CGPoint(x: 17, y: 7), controlPoint: CGPoint(x: 14, y: 11)); smile.lineWidth = 1; smile.stroke()
            }
        }.withRenderingMode(.alwaysOriginal)
    }
}
