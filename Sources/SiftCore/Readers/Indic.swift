import Foundation

/// Devanagari (Hindi, Marathi) text-layer repair.
public enum Indic {
    static func isConsonant(_ v: UInt32) -> Bool { (0x0915...0x0939).contains(v) || (0x0958...0x095F).contains(v) }
    static let virama: UInt32 = 0x094D, iMatra: UInt32 = 0x093F, nukta: UInt32 = 0x093C

    /// Many PDFs store Devanagari in visual order: the short-i sign ि comes before the consonant cluster it belongs to
    /// ("िकराना" for "किराना"). A ि that starts a word or follows a space can only be visual order, so when a document
    /// shows that, move every ि after its cluster. Correctly ordered documents are left untouched.
    public static func fixVisualOrder(_ lines: [TextLine]) -> [TextLine] {
        let joined = lines.map { l -> TextLine in var l = l; l.text = joinIsolatedSigns(l.text); return l }
        guard joined.contains(where: { hasVisualOrder($0.text) }) else { return joined }
        return joined.map { var l = $0; l.text = reorder(l.text); return l }
    }

    /// PDF text sometimes isolates a vowel sign between spaces ("अक्ट ू बर"). A sign can't start a word, so rejoin it.
    static func joinIsolatedSigns(_ s: String) -> String {
        guard s.unicodeScalars.contains(where: { (0x0900...0x097F).contains($0.value) }) else { return s }
        var u = Array(s.unicodeScalars)
        var i = 1
        while i < u.count {
            // ि is skipped: after a space it is visual order, handled by reorder.
            if u[i - 1] == " ", u[i].value != iMatra, isSign(u[i].value) || u[i].value == virama || u[i].value == nukta {
                u.remove(at: i - 1)
                // The sign stood alone: the space after it split the same word too.
                if i < u.count, u[i] == " ", i + 1 < u.count, isConsonant(u[i + 1].value) { u.remove(at: i) }
                continue
            }
            i += 1
        }
        var out = String.UnicodeScalarView(); out.append(contentsOf: u)
        return String(out)
    }

    static let ra: UInt32 = 0x0930

    /// Vowel signs, anusvara, candrabindu, visarga: they follow a consonant cluster.
    static func isSign(_ v: UInt32) -> Bool { (0x0900...0x0903).contains(v) || (0x093A...0x094C).contains(v) || (0x094E...0x094F).contains(v) || (0x0962...0x0963).contains(v) }

    static func hasVisualOrder(_ s: String) -> Bool {
        let u = s.unicodeScalars.map(\.value)
        for (i, v) in u.enumerated() {
            // ि after anything but a consonant.
            if v == iMatra, !(i > 0 && (isConsonant(u[i - 1]) || u[i - 1] == nukta)) { return true }
            // A reph (र्) must lead a consonant; at a word's end it was moved there visually.
            if v == ra, i + 1 < u.count, u[i + 1] == virama, i > 0, isConsonant(u[i - 1]) || isSign(u[i - 1]),
               i + 2 >= u.count || !isConsonant(u[i + 2]) { return true }
        }
        return false
    }

    static func reorder(_ s: String) -> String { moveReph(moveIMatra(s)) }

    /// "शमार्" → "शर्मा": a trailing र् goes back in front of the syllable it sits after.
    static func moveReph(_ s: String) -> String {
        var u = Array(s.unicodeScalars)
        var i = 1
        while i + 1 < u.count {
            defer { i += 1 }
            guard u[i].value == ra, u[i + 1].value == virama, i + 2 >= u.count || !isConsonant(u[i + 2].value) else { continue }
            var k = i - 1
            while k >= 0, isSign(u[k].value) || u[k].value == nukta { k -= 1 }
            guard k >= 0, isConsonant(u[k].value) else { continue }
            while k >= 2, u[k - 1].value == virama, isConsonant(u[k - 2].value) { k -= 2 }
            let reph = [u[i], u[i + 1]]
            u.removeSubrange(i...(i + 1))
            u.insert(contentsOf: reph, at: k)
            i += 1
        }
        var out = String.UnicodeScalarView(); out.append(contentsOf: u)
        return String(out)
    }

    static func moveIMatra(_ s: String) -> String {
        let u = Array(s.unicodeScalars)
        var out = String.UnicodeScalarView()
        var i = 0
        while i < u.count {
            guard u[i].value == iMatra, i + 1 < u.count, isConsonant(u[i + 1].value) else { out.append(u[i]); i += 1; continue }
            // Cluster: consonant (nukta)? (virama consonant (nukta)?)*
            var j = i + 1
            j += 1
            if j < u.count, u[j].value == nukta { j += 1 }
            while j + 1 < u.count, u[j].value == virama, isConsonant(u[j + 1].value) {
                j += 2
                if j < u.count, u[j].value == nukta { j += 1 }
            }
            out.append(contentsOf: u[(i + 1)..<j])
            out.append(u[i])
            i = j
        }
        return String(out)
    }
}
