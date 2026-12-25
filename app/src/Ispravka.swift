// Ucenje recnika iz ispravke teksta: poredi original i izmenjeni diktat,
// predlaze ispravljene i nove pojmove i cuva ih u recnik bez duplikata.
import Foundation

enum Ispravka {
    struct Predlog: Identifiable, Equatable {
        /// Kako se pojam pise u tekstu (npr. „Whisperu“, „whisper.cpp“).
        let pojam: String
        /// Kljuc za poredjenje, malim slovima.
        let id: String
        /// Da li pojam treba unapred oznaciti za dodavanje u recnik.
        let preporucen: Bool
        /// Da li se pojam pojavio ili promenio u odnosu na original.
        let izIzmene: Bool
    }

    private struct Token {
        let pojam: String
        let naPocetkuRecenice: Bool
    }

    /// Reci i pojmovi mogu da sadrze tacku, plus, crtu, donju crtu i apostrof
    /// (whisper.cpp, Node.js, C++, e-mail), ali ne i tacku na kraju recenice.
    private static let tokenRegex: NSRegularExpression = {
        let pattern = #"[\p{L}\p{N}](?:[\p{L}\p{N}._+\-’']*[\p{L}\p{N}+])?"#
        return try! NSRegularExpression(pattern: pattern)
    }()

    /// Ceste funkcijske reci koje ne treba predlagati za recnik. Ispravke
    /// takvih reci i dalje ostaju u tekstu, samo ne idu u prompt modela.
    private static let cesteReci: Set<String> = [
        "a", "ako", "ali", "bez", "bila", "bili", "bilo", "bio", "biti", "bi",
        "ce", "cemo", "cete", "da", "do", "ga", "gde", "i", "ili", "im", "iz",
        "ja", "je", "jer", "jesu", "jeste", "joj", "kad", "kada", "kako", "kao",
        "kod", "kroz", "li", "mada", "malo", "manje", "me", "mi", "mnogo", "moj",
        "moja", "moje", "mu", "na", "nam", "nas", "ne", "ni", "nije", "nisam",
        "nisu", "njih", "o", "od", "on", "ona", "oni", "ono", "ova", "ovo",
        "pa", "po", "posle", "pre", "s", "sa", "sad", "sada", "samo", "se",
        "sebe", "smo", "su", "sva", "sve", "svi", "svoj", "ta", "taj", "tamo",
        "te", "ti", "tim", "to", "tvoj", "tvoja", "tvoje", "u", "vam", "vas",
        "vec", "vi", "vise", "vrlo", "za", "zasto", "zato", "sta", "sto", "ko",
        "koji", "koja", "koje", "jos", "ovde", "ovaj", "onaj", "će", "ćemo",
        "ćete", "šta", "što", "još", "već", "više", "zašto", "takođe",
        "takodje", "ovako", "tako",
        "about", "all", "also", "and", "any", "are", "but", "can", "could",
        "did", "didn't", "do", "does", "doesn't", "don't", "for", "from", "had",
        "has", "have", "he", "her", "here", "him", "his", "how", "i", "i'm",
        "in", "into", "is", "isn't", "it", "it's", "its", "just", "me", "more",
        "my", "no", "not", "of", "on", "only", "or", "our", "out", "over",
        "she", "should", "so", "some", "than", "that", "the", "their", "them",
        "then", "there", "they", "this", "to", "under", "up", "very", "was",
        "we", "were", "what", "when", "where", "which", "who", "will", "with",
        "won't", "would", "you", "your",
    ]

    /// Tokeni teksta sa informacijom da li su na pocetku recenice.
    private static func tokeni(_ tekst: String) -> [Token] {
        let ns = tekst as NSString
        let opseg = NSRange(location: 0, length: ns.length)
        let granice: Set<Character> = [".", "!", "?", "…", ":", ";", "\n"]

        return tokenRegex.matches(in: tekst, range: opseg).compactMap { poklapanje in
            let pojam = ns.substring(with: poklapanje.range)
            guard pojam.count >= 2 else { return nil }

            let pre = ns.substring(to: poklapanje.range.location)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let naPocetku = pre.isEmpty
                || (pre.last.map { granice.contains($0) } ?? false)

            return Token(pojam: pojam, naPocetkuRecenice: naPocetku)
        }
    }

    /// Predlozi pojmove za recnik iz izmene teksta. Prvo idu promenjeni i novi
    /// pojmovi (sa oznakom da su iz izmene), a zatim, kao na iOS-u, imena i
    /// pojmovi sa velikim pocetnim slovom iz samog teksta.
    static func predlozi(original: String, izmenjeni: String, recnik: String) -> [Predlog] {
        let originalni = tokeni(original)
        let novi = tokeni(izmenjeni)
        let originalLower = Set(originalni.map { $0.pojam.lowercased() })
        let originalTocni = Set(originalni.map(\.pojam))
        let postojeci = Set(Recnik.pojmovi(recnik).map { $0.lowercased() })

        var rezultat: [Predlog] = []
        var vidjeni = Set<String>()

        func dodaj(_ token: Token, preporucen: Bool, izIzmene: Bool) {
            let kljuc = token.pojam.lowercased()
            guard !vidjeni.contains(kljuc), !postojeci.contains(kljuc) else { return }
            vidjeni.insert(kljuc)
            rezultat.append(
                Predlog(
                    pojam: token.pojam,
                    id: kljuc,
                    preporucen: preporucen,
                    izIzmene: izIzmene
                )
            )
        }

        // 1. Promene: reci kojih nema u originalu ili im se promenilo veliko
        // slovo. One su najvaznije, pa se predlazu prve.
        for token in novi {
            let kljuc = token.pojam.lowercased()
            let velikoSlovo = token.pojam.first?.isUppercase == true
            let promenjen = !originalLower.contains(kljuc)
                || (velikoSlovo && !originalTocni.contains(token.pojam))
            guard promenjen else { continue }

            // Ceste reci se ne predlazu ni kada su ispravljene velikim slovom
            // (na primer „Danas“ na pocetku recenice).
            guard !cesteReci.contains(kljuc) else { continue }
            dodaj(token, preporucen: true, izIzmene: true)
        }

        // 2. Predlozi iz teksta, kao u iOS pogledu „U rečnik“: velika slova
        // van pocetka recenice se unapred predlazu, ostala samo stoje u listi.
        for token in novi {
            guard token.pojam.first?.isUppercase == true else { continue }
            let kljuc = token.pojam.lowercased()
            guard !cesteReci.contains(kljuc) else { continue }
            dodaj(token, preporucen: !token.naPocetkuRecenice, izIzmene: false)
        }

        return Array(rezultat.prefix(40))
    }

    /// Rucno upisani pojmovi, razdvojeni zarezom, tackom-zarezom ili novim
    /// redom. Razmaci unutar imena ostaju.
    static func rucniPojmovi(_ tekst: String) -> [String] {
        tekst
            .components(separatedBy: CharacterSet(charactersIn: ",;\n"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// Izabrani predlozi i rucni unos, bez duplikata i bez pojmova koji su
    /// vec u recniku (poredjenje bez obzira na velika i mala slova).
    static func pojmoviZaDodavanje(
        izabrani: [String],
        rucno: String,
        recnik: String
    ) -> [String] {
        let postojeci = Set(Recnik.pojmovi(recnik).map { $0.lowercased() })
        var vidjeni = Set<String>()
        var rezultat: [String] = []

        for pojam in izabrani + rucniPojmovi(rucno) {
            let ociscen = pojam
                .replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let kljuc = ociscen.lowercased()
            guard !ociscen.isEmpty,
                  !postojeci.contains(kljuc),
                  !vidjeni.contains(kljuc) else {
                continue
            }
            vidjeni.insert(kljuc)
            rezultat.append(ociscen)
        }
        return rezultat
    }

    // MARK: - Samoprovera (--test-ispravka)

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

        let ispravka = predlozi(
            original: "Poslao sam poruku Visperu.",
            izmenjeni: "Poslao sam poruku Whisperu.",
            recnik: ""
        )
        let whisper = ispravka.first { $0.id == "whisperu" }
        proveri("ispravljena rec se predlaze", whisper != nil)
        proveri("ispravka je iz izmene", whisper?.izIzmene == true)
        proveri("ispravka je unapred oznacena", whisper?.preporucen == true)
        proveri("ispravka cuva veliko slovo", whisper?.pojam == "Whisperu")

        let tehnicki = predlozi(
            original: "Instalirao sam visper.cpp.",
            izmenjeni: "Instalirao sam whisper.cpp.",
            recnik: ""
        )
        proveri("whisper.cpp ostaje jedan pojam",
                tehnicki.contains { $0.pojam == "whisper.cpp" && $0.preporucen })

        let veliko = predlozi(
            original: "poslao sam marku poruku.",
            izmenjeni: "poslao sam Marku poruku.",
            recnik: ""
        )
        proveri("ispravljeno veliko slovo se predlaze",
                veliko.contains { $0.pojam == "Marku" && $0.izIzmene && $0.preporucen })

        let vecPostoji = predlozi(
            original: "Poslao sam Visperu.",
            izmenjeni: "Poslao sam Whisperu.",
            recnik: "Whisperu, Beograd"
        )
        proveri("pojam koji je vec u recniku se ne predlaze",
                !vecPostoji.contains { $0.id == "whisperu" })

        let bezIzmene = predlozi(
            original: "Sastanak je sa Markom u Beogradu.",
            izmenjeni: "Sastanak je sa Markom u Beogradu.",
            recnik: ""
        )
        proveri("ime iz teksta se predlaze kao na iOS-u",
                bezIzmene.contains { $0.pojam == "Markom" && !$0.izIzmene && $0.preporucen })
        proveri("ime sa velikim slovom iz teksta se predlaze",
                bezIzmene.contains { $0.pojam == "Beogradu" && $0.preporucen })
        proveri("pocetna rec recenice nije unapred izabrana",
                bezIzmene.contains { $0.pojam == "Sastanak" && !$0.preporucen })

        let ceste = predlozi(
            original: "Danas sam došao.",
            izmenjeni: "Danas smo došli.",
            recnik: ""
        )
        proveri("cesta rec se ne predlaze za recnik",
                !ceste.contains { $0.id == "smo" })
        proveri("promenjena puna rec se predlaze",
                ceste.contains { $0.id == "došli" && $0.preporucen })

        let rucno = rucniPojmovi("Nemanja, Tamara; Beograd\nNovi Sad")
        proveri("rucni pojmovi se dele zarezom, tackom-zarezom i redom",
                rucno == ["Nemanja", "Tamara", "Beograd", "Novi Sad"])

        let zaDodavanje = pojmoviZaDodavanje(
            izabrani: ["Whisperu", "Marku"],
            rucno: "Beograd, whisperu",
            recnik: "Marku"
        )
        proveri("izabrani i rucni pojmovi bez duplikata i postojecih",
                zaDodavanje == ["Whisperu", "Beograd"])

        let dodat = Recnik.dodaj("Beograd, Diktator", pojmovi: ["diktator", "whisper.cpp", "Novi Sad"])
        proveri("recnik u zarezu cuva oblik i preskace duplikate",
                dodat.tekst == "Beograd, Diktator, whisper.cpp, Novi Sad")
        proveri("dodati pojmovi se vracaju",
                dodat.dodati == ["whisper.cpp", "Novi Sad"])

        let uRedovima = Recnik.dodaj("Nemanja\nTamara", pojmovi: ["Diktator", "diktator"])
        proveri("recnik u redovima dodaje novi red",
                uRedovima.tekst == "Nemanja\nTamara\nDiktator")
        proveri("duplikat u istom pozivu se dodaje jednom",
                uRedovima.dodati == ["Diktator"])

        let prazan = Recnik.dodaj("", pojmovi: ["Prvi", "Drugi"])
        proveri("prazan recnik dobija pojmove",
                prazan.tekst == "Prvi, Drugi")

        let bezDodavanja = Recnik.dodaj("Beograd", pojmovi: ["beograd", " Beograd "])
        proveri("kada nema novih pojmova recnik ostaje isti",
                bezDodavanja.tekst == "Beograd" && bezDodavanja.dodati.isEmpty)

        print("ispravka: \(proslo) prošlo, \(palo) palo")
        return palo == 0
    }
}
