import UIKit
import PencilKit
import UIKit.UIGestureRecognizerSubclass

/// Appui immobile pendant un trait (comme dans les applis de notes) : le trait devient une
/// ligne droite entre son point de départ et le stylet, et la fin suit encore le stylet
/// jusqu'à ce qu'on le lève.
///
/// Ce reconnaisseur observe seulement les touchers (il ne bloque jamais le dessin PencilKit).
/// Quand l'appui immobile est détecté, le trait à main levée en cours est annulé, une ligne
/// d'aperçu est affichée, puis la vraie ligne est ajoutée au dessin au moment où l'on lève.
final class HoldToLineRecognizer: UIGestureRecognizer, UIGestureRecognizerDelegate {
    static let holdDelay: TimeInterval = 0.55
    static let holdSlop: CGFloat = 4 // tremblement toléré, en points écran

    private weak var canvas: PKCanvasView?
    /// Vrai si ce toucher dessine (stylet, ou doigt quand le doigt écrit).
    var canDraw: (UITouch) -> Bool = { _ in true }
    /// Appelé avec le dessin d'avant et celui d'après, pour l'enregistrement et l'annulation.
    var onCommit: (PKDrawing, PKDrawing) -> Void = { _, _ in }

    private var touch: UITouch?
    private var before: PKDrawing?
    private var start = CGPoint.zero      // dans le repère du dessin
    private var stillPoint = CGPoint.zero // dans le repère de l'écran
    private var lastPoint = CGPoint.zero  // dans le repère du dessin
    private var timer: DispatchWorkItem?
    private var lineMode = false
    private let preview = CAShapeLayer()

    init(canvas: PKCanvasView) {
        self.canvas = canvas
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
        delegate = self
        preview.fillColor = nil
        preview.lineCap = .round
        preview.zPosition = 1000
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

    private var zoom: CGFloat { max(canvas?.zoomScale ?? 1, 0.01) }

    private func drawingPoint(_ t: UITouch) -> CGPoint {
        guard let canvas else { return .zero }
        let p = t.location(in: canvas)
        return CGPoint(x: p.x / zoom, y: p.y / zoom)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard touch == nil, touches.count == 1, let t = touches.first, let canvas,
              canvas.drawingGestureRecognizer.isEnabled, canvas.tool is PKInkingTool, canDraw(t) else {
            // Deuxième doigt (zoom) : on abandonne.
            cancelTracking(restoreLine: true)
            return
        }
        touch = t
        before = canvas.drawing
        start = drawingPoint(t)
        lastPoint = start
        lineMode = false
        arm(t)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let t = touch, touches.contains(t), let canvas else { return }
        lastPoint = drawingPoint(t)
        if lineMode {
            updatePreview()
            return
        }
        let p = t.location(in: canvas.superview)
        if hypot(p.x - stillPoint.x, p.y - stillPoint.y) > Self.holdSlop { arm(t) }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let t = touch, touches.contains(t) else {
            if touch == nil { state = .failed }
            return
        }
        lastPoint = drawingPoint(t)
        if lineMode { commitLine() }
        cancelTracking(restoreLine: false)
        state = .failed
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let t = touch, touches.contains(t) else {
            if touch == nil { state = .failed }
            return
        }
        // Notre propre annulation du trait PencilKit n'arrive pas ici ; un vrai abandon, si.
        if lineMode { commitLine() }
        cancelTracking(restoreLine: false)
        state = .failed
    }

    override func reset() {
        super.reset()
        cancelTracking(restoreLine: false)
    }

    private func arm(_ t: UITouch) {
        stillPoint = t.location(in: canvas?.superview)
        timer?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.becomeLine() }
        timer = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.holdDelay, execute: work)
    }

    private func becomeLine() {
        guard let canvas, touch != nil, !lineMode else { return }
        // Un simple point ne devient pas une ligne.
        guard hypot(lastPoint.x - start.x, lastPoint.y - start.y) * zoom > 10 else { return }
        lineMode = true
        // Annule le trait à main levée en cours : on désactive puis réactive le dessin.
        canvas.drawingGestureRecognizer.isEnabled = false
        canvas.drawingGestureRecognizer.isEnabled = true
        if let before { canvas.drawing = before }
        if let tool = canvas.tool as? PKInkingTool {
            preview.strokeColor = tool.color.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)).cgColor
            preview.lineWidth = max(1, tool.width) * zoom
            preview.opacity = tool.inkType == .marker ? 0.45 : 1
        }
        canvas.layer.addSublayer(preview)
        updatePreview()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func updatePreview() {
        let path = UIBezierPath()
        path.move(to: CGPoint(x: start.x * zoom, y: start.y * zoom))
        path.addLine(to: CGPoint(x: lastPoint.x * zoom, y: lastPoint.y * zoom))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        preview.path = path.cgPath
        CATransaction.commit()
    }

    private func commitLine() {
        guard let canvas, let before, let tool = canvas.tool as? PKInkingTool else { return }
        let w = max(0.5, tool.width)
        let len = hypot(lastPoint.x - start.x, lastPoint.y - start.y)
        let steps = max(1, Int(len / 4))
        var pts: [PKStrokePoint] = []
        for k in 0...steps {
            let f = CGFloat(k) / CGFloat(steps)
            pts.append(PKStrokePoint(location: CGPoint(x: start.x + (lastPoint.x - start.x) * f,
                                                       y: start.y + (lastPoint.y - start.y) * f),
                                     timeOffset: TimeInterval(k) * 0.008,
                                     size: CGSize(width: w, height: w), opacity: 1, force: 0.5,
                                     azimuth: 0, altitude: .pi / 2))
        }
        let stroke = PKStroke(ink: PKInk(tool.inkType, color: tool.color),
                              path: PKStrokePath(controlPoints: pts, creationDate: Date()))
        var after = before
        after.strokes.append(stroke)
        canvas.drawing = after
        onCommit(before, after)
        lineMode = false
    }

    private func cancelTracking(restoreLine: Bool) {
        timer?.cancel()
        timer = nil
        if restoreLine, lineMode, let canvas, let before { canvas.drawing = before }
        preview.removeFromSuperlayer()
        touch = nil
        before = nil
        lineMode = false
    }
}
