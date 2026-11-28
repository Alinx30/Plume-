import UIKit

/// Contenu qui déborde d'une page (même règle que sur Android et sur PC).
///
/// Chaque trait, photo ou texte appartient à une page et garde ses coordonnées de page, même
/// quand il dépasse en bas (y > PAGE_H) ou en haut (y < 0). Ce qui dépasse s'affiche sur la page
/// voisine, décalé de `step` : un trait commencé en bas d'une page continue sur la suivante,
/// sans rien perdre, et les anciennes notes restent lisibles telles quelles.
enum PageFlow {
    /// Distance entre le haut d'une page et le haut de la suivante.
    static let step: CGFloat = PAGE_H + PAGE_GAP
    /// Nombre de pages voisines dont on affiche le débordement.
    static let reach = 2

    static func strokeBottom(_ s: Stroke) -> CGFloat? {
        var b = -CGFloat.greatestFiniteMagnitude
        var i = 1
        while i < s.points.count { b = max(b, CGFloat(s.points[i])); i += 3 }
        return b == -CGFloat.greatestFiniteMagnitude ? nil : b + CGFloat(s.width) / 2
    }

    /// Bas du contenu de la page (nil si elle est vide).
    static func contentBottom(_ page: Page) -> CGFloat? {
        var b: CGFloat?
        func take(_ v: CGFloat) { b = max(b ?? v, v) }
        for s in page.strokes { if let v = strokeBottom(s) { take(v) } }
        for t in page.texts { take(PageRenderer.textRect(t).maxY) }
        for im in page.images { take(CGFloat(im.y + im.height)) }
        return b
    }

    /// Nombre minimal de pages pour montrer tout le contenu, débordements compris (0 si vide).
    static func pagesNeeded(_ pages: [Page]) -> Int {
        var needed = 0
        for i in pages.indices.reversed() {
            if needed > 0 && i < needed - 1 - reach { break }
            let p = pages[i]
            guard p.hasContent else { continue }
            var over = 0
            if let b = contentBottom(p), b > PAGE_H { over = min(reach, Int(ceil((b - PAGE_H) / step))) }
            needed = max(needed, i + 1 + over)
        }
        return needed
    }

    /// Les pages, complétées par des pages blanches si du contenu déborde après la dernière.
    static func withOverflowPages(_ pages: [Page]) -> [Page] {
        let n = pagesNeeded(pages)
        guard n > pages.count else { return pages }
        return pages + Array(repeating: Page(), count: n - pages.count)
    }

    /// Les pages voisines (et la page) dont le contenu peut s'afficher sur la page `index`.
    static func range(around index: Int, count: Int) -> ClosedRange<Int>? {
        let from = max(0, index - reach), to = min(count - 1, index + reach)
        return from <= to ? from...to : nil
    }
}
