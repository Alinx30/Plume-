package com.alinx.plume.render

import com.alinx.plume.data.PAGE_GAP
import com.alinx.plume.data.PAGE_H
import com.alinx.plume.data.Page
import com.alinx.plume.data.Stroke
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min

/**
 * Contenu qui déborde d'une page.
 *
 * Chaque trait, photo ou texte appartient à une page et garde ses coordonnées de page, même
 * quand il dépasse en bas (y > PAGE_H) ou en haut (y < 0). Les pages sont empilées avec
 * [PAGE_GAP] entre elles : ce qui dépasse s'affiche simplement sur la page voisine, décalé de
 * [PAGE_STEP], comme si le document était une seule longue feuille. Rien n'est coupé ni perdu,
 * et les anciennes notes restent lisibles telles quelles.
 */
object PageFlow {
    /** Distance verticale entre le haut d'une page et le haut de la suivante. */
    const val PAGE_STEP = PAGE_H + PAGE_GAP

    /** Nombre de pages voisines (au-dessus et au-dessous) dont on affiche le débordement. */
    const val REACH = 2

    /** Décalage de page du point y (coordonnées de page) : 0 sur la page, 1 sur la suivante… */
    fun pageShift(y: Float): Int = floor((y + PAGE_GAP / 2f) / PAGE_STEP).toInt()

    fun strokeTop(s: Stroke): Float {
        var v = Float.MAX_VALUE
        var i = 1
        while (i < s.points.size) { v = min(v, s.points[i]); i += 3 }
        return v - s.width / 2f
    }

    fun strokeBottom(s: Stroke): Float {
        var v = -Float.MAX_VALUE
        var i = 1
        while (i < s.points.size) { v = max(v, s.points[i]); i += 3 }
        return v + s.width / 2f
    }

    fun strokeCenterY(s: Stroke): Float = (strokeTop(s) + strokeBottom(s)) / 2f

    /** Bas du contenu de la page (null si elle est vide). */
    fun contentBottom(page: Page): Float? {
        var b = -Float.MAX_VALUE
        var any = false
        for (s in page.strokes) if (s.points.size >= 3) { b = max(b, strokeBottom(s)); any = true }
        for (t in page.texts) { b = max(b, t.y + max(PageRenderer.textHeight(t), t.size)); any = true }
        for (im in page.images) { b = max(b, im.y + im.height); any = true }
        return if (any) b else null
    }

    /** Nombre de pages qui suivent la page et que son contenu touche en débordant. */
    fun overflowPages(page: Page): Int {
        val b = contentBottom(page) ?: return 0
        if (b <= PAGE_H) return 0
        return ceil((b - PAGE_H) / PAGE_STEP).toInt().coerceIn(0, 1000)
    }

    /**
     * Nombre minimal de pages pour montrer tout le contenu, débordements compris
     * (0 si la note est vide).
     */
    fun pagesNeeded(pages: List<Page>): Int {
        var needed = 0
        for (i in pages.indices.reversed()) {
            // Un débordement ne va pas plus loin que REACH pages : inutile de tout parcourir.
            if (needed > 0 && i < needed - 1 - REACH) break
            val p = pages[i]
            if (!p.hasContent()) continue
            needed = max(needed, i + 1 + min(overflowPages(p), REACH))
        }
        return needed
    }

    /** Les pages, complétées par des pages blanches si du contenu déborde après la dernière. */
    fun withOverflowPages(pages: List<Page>): List<Page> {
        val n = pagesNeeded(pages)
        if (n <= pages.size) return pages
        return pages + List(n - pages.size) { Page() }
    }
}
