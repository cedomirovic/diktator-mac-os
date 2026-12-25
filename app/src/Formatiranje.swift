// Lokalno formatiranje dugackog diktata: deli tekst u citljive pasuse i
// izgovoreno nabrajanje stavlja u nove redove. Ne menja reci ni smisao i
// ne koristi mrezu.
import Foundation

enum Formatiranje {
    /// Koliko reci najvise ide u jedan pasus pre nego sto ga razlomimo.
    static let ciljReci = 45
    /// Koliko recenica najvise ide u jedan pasus.
    static let najviseRecenica = 3
    /// Kratak tekst se ne dira: za formatiranje treba bar cetiri recenice
    /// i dovoljno reci, ili preko `ciljReci` reci.
    static let najmanjeReciZaViseredni = 30

    private static let krajnjiZnaci: Set<Character> = [".", "!", "?", "…"]
    private static let zatvaraci: Set<Character> = ["\"", "”", "’", "'", "»", ")", "]"]

    /// Skracenice posle kojih tacka ne zavrsava recenicu.
    private static let skracenice: Set<String> = [
        "dr", "prof", "doc", "g", "gđa", "gđica", "gdin", "mr", "ing",
        "npr", "tj", "itd", "br", "ul", "sv", "st", "v", "v.d", "d.o.o",
        "doo", "ad", "a.d", "s.d", "tzv", "čl", "cl", "str", "tel", "mob",
        "min", "max", "sek", "god", "mes", "jan", "feb", "mar", "apr", "jun",
        "jul", "avg", "sep", "okt", "nov", "dec", "pon", "uto", "sre", "čet",
        "cet", "ned", "e.g", "i.e", "etc", "vs", "mrs", "ms", "inc", "ltd",
        "jr", "vol", "fig", "approx",
    ]

    /// Reci koje cesto pocinju novu misao, pa je lepo da pasus krene od njih.
    private static let prelazneJedna: Set<String> = [
        "međutim", "medjutim", "ali", "zato", "takođe", "takodje", "dakle",
        "znači", "znaci", "zatim", "potom", "ukratko", "zaključno", "however",
        "but", "therefore", "also", "finally", "lastly", "meanwhile", "instead",
        "moreover", "additionally", "next", "then",
    ]

    private static let prelazneFraze: Set<String> = [
        "na kraju", "u zaključku", "sve u svemu", "drugim rečima",
        "drugim recima", "pored toga", "osim toga", "na primer", "pre svega",
        "posle toga", "nakon toga", "u svakom slučaju", "u svakom slucaju",
        "for example", "for instance", "in addition", "in conclusion",
        "on the other hand", "to sum up", "s druge strane", "sa druge strane",
    ]

    /// Oznake nabrajanja: srpski redni brojevi (srednji rod), engleski i
    /// izgovoreno „kao prvo“.
    private static let listaRegex: NSRegularExpression = {
        let srpski = "prvo|drugo|treće|trece|četvrto|cetvrto|peto|šesto|sesto|sedmo|osmo|deveto|deseto"
        let engleski = "firstly|first|secondly|second|thirdly|third|fourthly|fourth|fifth|finally|lastly"
        // Pocetna oznaka reda se proverava zasebno: ICU regex sa `^` na
        // pocetku obrasca ume da zakuca pretragu samo na prvi znak.
        let pattern = #"((?:[:;,]\s*)|(?:[.!?…]\s+))((?:kao\s+)?(?:"# + srpski + ")|" + engleski + #")(?![\p{L}])"#
        return try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }()

    /// Formatira ceo tekst. Postojeci prelomi redova (npr. iz doterivanja)
    /// se cuvaju; svaki red koji je i dalje predug se dodatno lomi.
    static func uredi(_ tekst: String) -> String {
        let normalizovan = tekst
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let redovi = normalizovan
            .components(separatedBy: "\n")
            .map { ocistiRed($0) }
            .filter { !$0.isEmpty }
        guard !redovi.isEmpty else { return "" }

        // Ako je model vec vratio nabrajanje u vise redova („Prvo…“,
        // „Drugo…“), ti redovi ostaju lista i ne dobijaju prazne redove.
        let rednihRedova = redovi.filter { oznakaReda($0) != nil }.count
        let vecJeLista = rednihRedova >= 2

        var rezultat = ""
        var prethodniJeLista = false
        var prethodniZavrsavaDvotackom = false

        for red in redovi {
            let jeLista = jeListaRed(red) || (vecJeLista && oznakaReda(red) != nil)
            if jeLista {
                let ociscen = red
                if rezultat.isEmpty {
                    rezultat = ociscen
                } else if prethodniJeLista || prethodniZavrsavaDvotackom {
                    rezultat += "\n" + ociscen
                } else {
                    rezultat += "\n\n" + ociscen
                }
                prethodniJeLista = true
                prethodniZavrsavaDvotackom = false
                continue
            }

            let uredjen = urediPasus(red)
            if rezultat.isEmpty {
                rezultat = uredjen
            } else {
                rezultat += "\n\n" + uredjen
            }
            prethodniJeLista = uredjen.contains("\n") && jeListaBlok(uredjen)
            prethodniZavrsavaDvotackom = uredjen.hasSuffix(":")
        }

        return rezultat
    }

    // MARK: - Jedan pasus

    private static func urediPasus(_ tekst: String) -> String {
        // Nabrajanje je najbolje prepoznati pre deljenja na recenice, jer
        // moze da bude u jednom dahu: „Uradi: prvo ovo, drugo ono…“.
        if let lista = listaAkoPostoji(tekst) {
            return lista
        }

        let recenice = podeliNaRecenice(tekst)
        guard recenice.count >= 3 else { return tekst }
        let reci = brojReci(tekst)
        guard (recenice.count > najviseRecenica && reci >= najmanjeReciZaViseredni)
            || reci > ciljReci else {
            return tekst
        }

        let grupe = grupisi(recenice)
        guard grupe.count >= 2 else { return tekst }
        return grupe
            .map { $0.joined(separator: " ") }
            .joined(separator: "\n\n")
    }

    private static func listaAkoPostoji(_ tekst: String) -> String? {
        let ns = tekst as NSString
        let opseg = NSRange(location: 0, length: ns.length)
        let poklapanja = listaRegex.matches(in: tekst, range: opseg)

        var oznake: [(pocetak: Int, rang: Int)] = []
        var jakUvod = false
        if let rang = oznakaReda(tekst) {
            oznake.append((pocetak: 0, rang: rang))
            jakUvod = true
        }
        for poklapanje in poklapanja {
            let separator = ns.substring(with: poklapanje.range(at: 1))
            let fraza = ns.substring(with: poklapanje.range(at: 2))
            guard let rang = rangOznake(fraza) else { continue }
            let pocetak = poklapanje.range(at: 2).location
            if let poslednja = oznake.last, poslednja.rang == rang { continue }
            oznake.append((pocetak, rang))
            if separator.contains(":") || separator.rangeOfCharacter(
                from: CharacterSet(charactersIn: ".!?…")
            ) != nil {
                jakUvod = true
            }
        }
        // Samo zarezi bez uvoda („bilo je prvo, drugo, treće mesto“) nisu
        // nabrajanje stavki, nego deo iste rečenice.
        guard jakUvod,
              oznake.count >= 2,
              Set(oznake.map(\.rang)).count >= 2 else { return nil }

        let prvaOznaka = oznake[0].pocetak
        var uvod = ocistiRed(ns.substring(to: prvaOznaka))
        if uvod.hasSuffix(",") || uvod.hasSuffix(";") {
            uvod.removeLast()
            uvod = uvod.trimmingCharacters(in: .whitespaces) + ":"
        }

        var stavke: [String] = []
        for (indeks, oznaka) in oznake.enumerated() {
            let kraj = indeks + 1 < oznake.count ? oznake[indeks + 1].pocetak : ns.length
            var deo = ns.substring(with: NSRange(location: oznaka.pocetak, length: kraj - oznaka.pocetak))
            deo = ocistiRed(deo)
            if deo.hasSuffix(",") || deo.hasSuffix(";") {
                deo.removeLast()
                deo = deo.trimmingCharacters(in: .whitespaces)
                if let poslednji = deo.last, !krajnjiZnaci.contains(poslednji) {
                    deo += "."
                }
            }
            deo = uvecajPrvoSlovo(deo)
            if !deo.isEmpty {
                stavke.append(deo)
            }
        }
        guard stavke.count >= 2 else { return nil }

        let lista = stavke.joined(separator: "\n")
        if uvod.isEmpty { return lista }
        let odvajac = uvod.hasSuffix(":") ? "\n" : "\n\n"
        return uvod + odvajac + lista
    }

    private static func rangOznake(_ fraza: String) -> Int? {
        var t = fraza.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasPrefix("kao ") {
            t.removeFirst(4)
            t = t.trimmingCharacters(in: .whitespaces)
        }
        let mapa: [String: Int] = [
            "prvo": 1, "drugo": 2, "treće": 3, "trece": 3, "četvrto": 4,
            "cetvrto": 4, "peto": 5, "šesto": 6, "sesto": 6, "sedmo": 7,
            "osmo": 8, "deveto": 9, "deseto": 10,
            "firstly": 1, "first": 1, "secondly": 2, "second": 2,
            "thirdly": 3, "third": 3, "fourthly": 4, "fourth": 4,
            "fifth": 5, "finally": 99, "lastly": 99,
        ]
        return mapa[t]
    }

    /// Oznaka reda koji vec pocinje nabrajanjem (bez pocetne tacke/crte).
    private static func oznakaReda(_ red: String) -> Int? {
        let ociscen = skiniPocetnuOznakuListe(red)
        let reci = ociscen
            .split(separator: " ", maxSplits: 2)
            .prefix(2)
            .map(String.init)
        guard let prva = reci.first else { return nil }
        if reci.count >= 2, ocistiRec(prva) == "kao" {
            return rangOznakePrveReci(reci[1])
        }
        return rangOznakePrveReci(prva)
    }

    private static func rangOznakePrveReci(_ rec: String) -> Int? {
        let ociscena = rec
            .trimmingCharacters(in: CharacterSet(charactersIn: "\"'„“”‘’()[]-–—"))
            .trimmingCharacters(in: CharacterSet(charactersIn: ",.;:!?"))
            .lowercased()
        let mapa: [String: Int] = [
            "prvo": 1, "drugo": 2, "treće": 3, "trece": 3, "četvrto": 4,
            "cetvrto": 4, "peto": 5, "šesto": 6, "sesto": 6, "sedmo": 7,
            "osmo": 8, "deveto": 9, "deseto": 10,
            "firstly": 1, "first": 1, "secondly": 2, "second": 2,
            "thirdly": 3, "third": 3, "fourthly": 4, "fourth": 4,
            "fifth": 5, "finally": 99, "lastly": 99,
        ]
        return mapa[ociscena]
    }

    // MARK: - Deljenje na recenice

    private static func podeliNaRecenice(_ tekst: String) -> [String] {
        let znakovi = Array(tekst)
        var recenice: [String] = []
        var pocetak = 0
        var i = 0

        while i < znakovi.count {
            guard krajnjiZnaci.contains(znakovi[i]) else {
                i += 1
                continue
            }

            // Uzastopna interpunkcija („?!“, „...“) ostaje uz recenicu.
            var j = i
            while j + 1 < znakovi.count && krajnjiZnaci.contains(znakovi[j + 1]) {
                j += 1
            }
            // Zatvoreni navodnik ili zagrada posle tacke pripada recenici.
            var k = j + 1
            while k < znakovi.count && zatvaraci.contains(znakovi[k]) {
                k += 1
            }
            var m = k
            while m < znakovi.count && (znakovi[m] == " " || znakovi[m] == "\t") {
                m += 1
            }
            let imaRazmak = m > k
            guard m == znakovi.count || imaRazmak else {
                i = j + 1
                continue
            }

            let tacka = znakovi[i] == "." || znakovi[i] == "…"
            if tacka && j == i && jeSkracenica(znakovi, tackaNa: i) {
                i = j + 1
                continue
            }
            if tacka, m < znakovi.count, znakovi[m].isLowercase,
               jeBrojIspred(znakovi, tackaNa: i) {
                // „15. marta“ i slični datumi nisu kraj recenice.
                i = j + 1
                continue
            }

            let deo = String(znakovi[pocetak..<k]).trimmingCharacters(in: .whitespaces)
            if !deo.isEmpty { recenice.append(deo) }
            pocetak = m
            i = m
        }

        if pocetak < znakovi.count {
            let ostatak = String(znakovi[pocetak...]).trimmingCharacters(in: .whitespaces)
            if !ostatak.isEmpty { recenice.append(ostatak) }
        }
        return recenice
    }

    private static func recIspred(_ znakovi: [Character], tackaNa indeks: Int) -> String {
        var pocetak = indeks
        while pocetak > 0 {
            let znak = znakovi[pocetak - 1]
            if znak.isLetter || znak.isNumber || znak == "." {
                pocetak -= 1
            } else {
                break
            }
        }
        return String(znakovi[pocetak..<indeks])
            .trimmingCharacters(in: CharacterSet(charactersIn: "\"'„“”‘’()[]"))
            .lowercased()
    }

    private static func jeSkracenica(_ znakovi: [Character], tackaNa indeks: Int) -> Bool {
        let rec = recIspred(znakovi, tackaNa: indeks)
        guard !rec.isEmpty else { return false }
        if skracenice.contains(rec) { return true }
        // Inicijal: „N. Čedomirović“.
        if rec.count == 1, let prvi = rec.first, prvi.isLetter { return true }
        return false
    }

    private static func jeBrojIspred(_ znakovi: [Character], tackaNa indeks: Int) -> Bool {
        let rec = recIspred(znakovi, tackaNa: indeks)
        return !rec.isEmpty && rec.allSatisfy(\.isNumber)
    }

    // MARK: - Pasusi

    private static func grupisi(_ recenice: [String]) -> [[String]] {
        var grupe: [[String]] = []
        var tekuci: [String] = []
        var tekuciReci = 0

        for recenica in recenice {
            let reci = brojReci(recenica)
            let prelazna = pocinjePrelazno(recenica)
            let prekid =
                !tekuci.isEmpty && (
                    tekuci.count >= najviseRecenica
                        || tekuciReci + reci > ciljReci
                        || (prelazna && tekuci.count >= 2)
                )
            if prekid {
                grupe.append(tekuci)
                tekuci = []
                tekuciReci = 0
            }
            tekuci.append(recenica)
            tekuciReci += reci
        }
        if !tekuci.isEmpty { grupe.append(tekuci) }

        // Nemoj da zadnji pasus ostane sam tackica ako prethodni moze da
        // podeli po jednu recenicu sa njim.
        if grupe.count >= 2,
           grupe[grupe.count - 1].count == 1,
           grupe[grupe.count - 2].count >= 3 {
            let recenica = grupe[grupe.count - 2].removeLast()
            grupe[grupe.count - 1].insert(recenica, at: 0)
        }
        return grupe
    }

    private static func pocinjePrelazno(_ recenica: String) -> Bool {
        let reci = recenica
            .split(separator: " ", maxSplits: 2)
            .prefix(3)
            .map { ocistiRec(String($0)) }
        guard let prva = reci.first else { return false }
        if prelazneJedna.contains(prva) { return true }
        if reci.count >= 2 && prelazneFraze.contains(reci[0] + " " + reci[1]) {
            return true
        }
        if reci.count >= 3 && prelazneFraze.contains(reci.joined(separator: " ")) {
            return true
        }
        return false
    }

    // MARK: - Pomoćne

    private static func ocistiRec(_ rec: String) -> String {
        rec
            .trimmingCharacters(in: CharacterSet(charactersIn: "\"'„“”‘’()[]-–—"))
            .trimmingCharacters(in: CharacterSet(charactersIn: ",.;:!?"))
            .lowercased()
    }

    private static func ocistiRed(_ red: String) -> String {
        var t = red.replacingOccurrences(of: "\u{00A0}", with: " ")
        t = t.replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression)
        return t.trimmingCharacters(in: .whitespaces)
    }

    private static func brojReci(_ tekst: String) -> Int {
        tekst.split(whereSeparator: { $0.isWhitespace }).count
    }

    private static func uvecajPrvoSlovo(_ tekst: String) -> String {
        guard let prvi = tekst.first, prvi.isLowercase else { return tekst }
        return prvi.uppercased() + tekst.dropFirst()
    }

    private static func jeListaRed(_ red: String) -> Bool {
        let t = red.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("- ") || t.hasPrefix("* ") || t.hasPrefix("• ")
            || t.hasPrefix("– ") || t.hasPrefix("— ") {
            return true
        }
        let znakovi = Array(t)
        var i = 0
        while i < znakovi.count && znakovi[i].isNumber { i += 1 }
        if i > 0 && i <= 2 && i < znakovi.count && (znakovi[i] == "." || znakovi[i] == ")") {
            return i + 1 < znakovi.count && znakovi[i + 1] == " "
        }
        return false
    }

    private static func skiniPocetnuOznakuListe(_ red: String) -> String {
        let t = red.trimmingCharacters(in: .whitespaces)
        for prefiks in ["- ", "* ", "• ", "– ", "— "] where t.hasPrefix(prefiks) {
            return String(t.dropFirst(prefiks.count))
        }
        let znakovi = Array(t)
        var i = 0
        while i < znakovi.count && znakovi[i].isNumber { i += 1 }
        if i > 0 && i <= 2 && i < znakovi.count && (znakovi[i] == "." || znakovi[i] == ")"),
           i + 1 < znakovi.count && znakovi[i + 1] == " " {
            return String(znakovi[(i + 2)...])
        }
        return t
    }

    /// Da li tekst koji je vratio `urediPasus` sadrzi listu (stavke u
    /// pojedinacnim redovima, bez praznih redova izmedju).
    private static func jeListaBlok(_ tekst: String) -> Bool {
        let redovi = tekst.components(separatedBy: "\n").filter { !$0.isEmpty }
        guard redovi.count >= 2 else { return false }
        let prvih = redovi.prefix(3)
        return prvih.allSatisfy { oznakaReda($0) != nil }
    }

    // MARK: - Samoprovera (--test-formatiranje)

    static func samoprovera() -> Bool {
        var proslo = 0
        var palo = 0

        func proveri(_ naziv: String, _ uslov: Bool) {
            if uslov {
                proslo += 1
            } else {
                palo += 1
                print("PALO: \(naziv)")
            }
        }

        let kratak = "Dobar dan. Kako si?"
        proveri("kratak tekst ostaje netaknut", uredi(kratak) == kratak)

        let prazan = "   \n\n  "
        proveri("prazan tekst", uredi(prazan) == "")

        let dug = "Jutros sam ustao rano i popio kafu. Vreme je bilo lepo pa sam odlučio da prošetam do parka. U parku sam sreo starog prijatelja Marka. Pričali smo o poslu i planovima za leto. Međutim, počela je kiša pa smo se sklonili u kafić. Tamo smo nastavili razgovor uz čaj. Na kraju smo se dogovorili da se vidimo sledeće nedelje. Bilo je to lepo jutro."
        let uredjen = uredi(dug)
        let pasusi = uredjen.components(separatedBy: "\n\n")
        proveri("dug pasus se deli u vise pasusa", pasusi.count >= 2)
        proveri("dug pasus ne gubi reci",
                brojReci(uredjen) == brojReci(dug))
        proveri("pasusi imaju razumno malo reci",
                pasusi.allSatisfy { brojReci($0) <= ciljReci + 15 })
        proveri("pasusi nemaju vise od tri recenice",
                pasusi.allSatisfy { podeliNaRecenice($0).count <= najviseRecenica })
        proveri("idempotentno", uredi(uredjen) == uredjen)

        let prelazak = "Jutros smo radili na novom projektu i pravili plan za nedelju. Posle ručka smo otišli u šetnju pored reke i razgovarali o svemu. Međutim, vreme se naglo pokvarilo pa smo se brzo vratili kući. Uveče smo pregledali sve zadatke i dogovorili šta radimo sutra. Nije bilo puno problema. Na kraju smo zadovoljni otišli na spavanje."
        let pasusiPrelazak = uredi(prelazak).components(separatedBy: "\n\n")
        proveri("prelazak pre Međutim pocinje novi pasus",
                pasusiPrelazak.count >= 2 && pasusiPrelazak[1].hasPrefix("Međutim"))
        print("--- formatiran dug pasus ---")
        print(uredjen)
        print("----------------------------")

        let nabrajanje = "Postupak je sledeći: prvo otvori fajl, drugo sačuvaj izmene, treće zatvori program."
        let uredjenoNabrajanje = uredi(nabrajanje)
        proveri("nabrajanje u jednom dahu ide u redove",
                uredjenoNabrajanje == "Postupak je sledeći:\nPrvo otvori fajl.\nDrugo sačuvaj izmene.\nTreće zatvori program.")
        proveri("nabrajanje je idempotentno",
                uredi(uredjenoNabrajanje) == uredjenoNabrajanje)

        let nijeLista = "Bilo je prvo, drugo, treće mesto na takmičenju."
        proveri("obican spisak reci nije lista", uredi(nijeLista) == nijeLista)

        let receniceLista = "Uradićemo sledeće. Prvo, pozovi Marka. Drugo, pošalji mejl. Treće, završi izveštaj."
        let uredjenaLista = uredi(receniceLista)
        proveri("nabrajanje kroz recenice ide u redove",
                uredjenaLista == "Uradićemo sledeće.\n\nPrvo, pozovi Marka.\nDrugo, pošalji mejl.\nTreće, završi izveštaj.")

        let engleski = "First, open the file. Second, save your changes. Third, close the app."
        proveri("englesko nabrajanje",
                uredi(engleski) == "First, open the file.\nSecond, save your changes.\nThird, close the app.")

        let kaoPrvo = "Kao prvo, pročitaj ugovor. Kao drugo, potpiši ga. Kao treće, pošalji kopiju."
        proveri("kao prvo / kao drugo",
                uredi(kaoPrvo) == "Kao prvo, pročitaj ugovor.\nKao drugo, potpiši ga.\nKao treće, pošalji kopiju.")

        let skracenice = "Dr. Marković je došao u kancelariju. Rekao je da je sve u redu. Zatim je otišao kući."
        let uredjeneSkracenice = uredi(skracenice)
        proveri("skracenica dr. ne deli recenicu",
                uredjeneSkracenice.contains("Dr. Marković"))
        proveri("kratak tekst sa skracenicom se ne deli",
                uredjeneSkracenice == skracenice)

        let postojec = "Prvi pasus ima dve kratke recenice. To je dovoljno.\n\nDrugi pasus je isto kratak. Ostaje takav."
        proveri("postojeci pasusi se cuvaju",
                uredi(postojec) == postojec)

        let markdownLista = "Uradi ovo:\n- otvori fajl\n- sačuvaj izmene\n- zatvori program"
        proveri("markdown lista se cuva",
                uredi(markdownLista) == markdownLista)

        let jednaDuga = "Ovo je jedna veoma dugačka rečenica koja ima mnogo reči i ne treba da se lomi na pola jer nema interpunkcije koja bi označila kraj misli u ovom tekstu i tako ostaje cela."
        proveri("jedna duga recenica ostaje cela", uredi(jednaDuga) == jednaDuga)

        let obaZajedno = "Danas smo radili naporno. Bilo je lepo. Međutim, uveče je počela kiša. Ostali smo kod kuće."
        proveri("kratak tekst se ne deli", uredi(obaZajedno) == obaZajedno)

        let staraPodesavanja = Data(#"{"jezik":"auto"}"#.utf8)
        let dekodiranaStara = try? JSONDecoder().decode(Podesavanja.self, from: staraPodesavanja)
        proveri("stara podesavanja dobijaju formatiranje",
                dekodiranaStara?.formatiranje == true)
        let iskljuceno = Data(#"{"formatiranje":false}"#.utf8)
        let dekodiranoIskljuceno = try? JSONDecoder().decode(Podesavanja.self, from: iskljuceno)
        proveri("iskljuceno formatiranje se pamti",
                dekodiranoIskljuceno?.formatiranje == false)

        print("formatiranje: \(proslo) prošlo, \(palo) palo")
        return palo == 0
    }
}
