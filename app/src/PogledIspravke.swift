// Dijalog za rucnu ispravku prepisa: tekst moze da se izmeni, a novi i
// ispravljeni pojmovi se predlazu za recnik da bi ih Whisper sledeci put
// lakse prepoznao.
import SwiftUI

/// Podaci potrebni za otvaranje dijaloga ispravke iz Pregleda ili Istorije.
struct ZahtevIspravke: Identifiable {
    let id = UUID()
    let original: String
    let zapisID: UUID?
    /// Istina kada se menja „Poslednji prepis“ (i kada zapis nije u istoriji).
    let menjaPoslednji: Bool
}

struct PogledIspravke: View {
    @EnvironmentObject private var app: AppStanje
    @Environment(\.dismiss) private var dismiss

    let zahtev: ZahtevIspravke

    @State private var tekst: String
    @State private var izabrano = Set<String>()
    /// Predlozi iz izmene koji su vec jednom ponudjeni — da ih korisnikovo
    /// iskljucivanje ne bi ponistilo pri sledecem kucanju.
    @State private var vidjeni = Set<String>()
    @State private var rucno = ""

    init(zahtev: ZahtevIspravke, pocetniTekst: String? = nil) {
        self.zahtev = zahtev
        _tekst = State(initialValue: pocetniTekst ?? zahtev.original)
    }

    private var predlozi: [Ispravka.Predlog] {
        Ispravka.predlozi(original: zahtev.original, izmenjeni: tekst, recnik: app.recnik)
    }

    private var izabraniPojmovi: [String] {
        let izabrani = predlozi
            .filter { izabrano.contains($0.id) }
            .map(\.pojam)
        return Ispravka.pojmoviZaDodavanje(izabrani: izabrani, rucno: rucno, recnik: app.recnik)
    }

    private var prazanTekst: Bool {
        tekst.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            zaglavlje
                .padding(.horizontal, 22)
                .padding(.top, 20)
                .padding(.bottom, 14)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    urednik
                    predloziKartica
                    rucniUnos
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 16)
            }

            Rectangle()
                .fill(Izgled.ivica)
                .frame(height: 1)

            podnozje
                .padding(.horizontal, 22)
                .padding(.vertical, 14)
        }
        .frame(width: 720, height: 620)
        .background(Izgled.pozadina)
        .onAppear {
            osveziAutomatskePredloge()
        }
        .onChange(of: tekst) { _ in
            osveziAutomatskePredloge()
        }
    }

    // MARK: - Delovi

    private var zaglavlje: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "pencil.and.outline")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Izgled.akcenat)
                .frame(width: 36, height: 36)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Izgled.akcenat.opacity(0.11))
                )

            VStack(alignment: .leading, spacing: 3) {
                Text("Ispravi tekst")
                    .font(.system(size: 17, weight: .bold))
                Text("Ispravi ono što je pogrešno prepoznato. Izmenjeni i novi pojmovi idu u rečnik, pa ih Whisper sledeći put lakše pogodi.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var urednik: some View {
        VStack(alignment: .leading, spacing: 7) {
            NaslovGrupe("Tekst")

            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: Izgled.ugaoReda, style: .continuous)
                    .fill(Izgled.kartica)

                TextEditor(text: $tekst)
                    .font(.system(size: 13))
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .accessibilityLabel("Tekst za ispravku")
            }
            .frame(height: 160)
            .overlay(
                RoundedRectangle(cornerRadius: Izgled.ugaoReda, style: .continuous)
                    .stroke(Izgled.ivica, lineWidth: 1)
            )
        }
    }

    private var predloziKartica: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                NaslovGrupe("Pojmovi za rečnik")
                Spacer()
                if !izabraniPojmovi.isEmpty {
                    Text("\(izabraniPojmovi.count) izabrano")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Izgled.akcenat)
                }
            }

            if predlozi.isEmpty {
                Text("Nema novih pojmova. Ispravi greške u tekstu iznad ili dopiši pojam ispod.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            } else {
                Text("Ispravljeni i novi pojmovi su unapred izabrani. Imena i pojmove iz teksta možeš dodati klikom.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 110), spacing: 8, alignment: .leading)],
                    alignment: .leading,
                    spacing: 8
                ) {
                    ForEach(predlozi) { predlog in
                        dugmePredloga(predlog)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Izgled.ugaoKartice, style: .continuous)
                .fill(Izgled.kartica)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Izgled.ugaoKartice, style: .continuous)
                .stroke(Izgled.ivica, lineWidth: 1)
        )
    }

    private func dugmePredloga(_ predlog: Ispravka.Predlog) -> some View {
        let izabran = izabrano.contains(predlog.id)

        return Button {
            prebaci(predlog)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: izabran ? "checkmark.circle.fill" : (predlog.izIzmene ? "wand.and.sparkles" : "plus.circle"))
                    .font(.system(size: 10.5, weight: .semibold))

                Text(predlog.pojam)
                    .font(.system(size: 12, weight: izabran ? .semibold : .regular))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .foregroundStyle(izabran ? Color.white : Color.primary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                Capsule()
                    .fill(izabran ? Izgled.akcenat : Color.primary.opacity(0.06))
            )
            .overlay(
                Capsule()
                    .stroke(izabran ? Color.clear : Izgled.ivica, lineWidth: 1)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(predlog.izIzmene ? "Novo ili ispravljeno u tekstu" : "Pojam iz teksta")
        .accessibilityLabel(predlog.pojam)
        .accessibilityValue(izabran ? "Izabran" : "Nije izabran")
    }

    private var rucniUnos: some View {
        VStack(alignment: .leading, spacing: 7) {
            NaslovGrupe("Dopiši pojam ručno")

            TextField("npr. Novi Sad, Đorđe Balašević", text: $rucno)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Izgled.kartica)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(Izgled.ivica, lineWidth: 1)
                )
                .accessibilityLabel("Pojmovi za rečnik, ručni unos")

            Text("Više pojmova odvoji zarezom ili novim redom. Pojmovi koji su već u rečniku se preskaču.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var podnozje: some View {
        HStack(spacing: 10) {
            Text(sazetak)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 12)

            Button("Otkaži") {
                dismiss()
            }
            .keyboardShortcut(.cancelAction)
            .buttonStyle(.bordered)

            Button("Sačuvaj") {
                sacuvaj()
            }
            .keyboardShortcut(.defaultAction)
            .buttonStyle(.borderedProminent)
            .tint(Izgled.akcenat)
            .disabled(prazanTekst)
        }
    }

    private var sazetak: String {
        let broj = izabraniPojmovi.count
        let bezIzmene = tekst.trimmingCharacters(in: .whitespacesAndNewlines)
            == zahtev.original.trimmingCharacters(in: .whitespacesAndNewlines)

        if broj == 0 {
            return bezIzmene ? "Nema izmena." : "Tekst će biti sačuvan bez novih pojmova."
        }
        return broj == 1 ? "1 pojam ide u rečnik." : "\(broj) pojmova ide u rečnik."
    }

    // MARK: - Radnje

    /// Cim se u tekstu pojavi nova ispravka, ona se unapred izabere za recnik.
    private func osveziAutomatskePredloge() {
        for predlog in predlozi where predlog.izIzmene && predlog.preporucen {
            if !vidjeni.contains(predlog.id) {
                vidjeni.insert(predlog.id)
                izabrano.insert(predlog.id)
            }
        }
    }

    private func prebaci(_ predlog: Ispravka.Predlog) {
        vidjeni.insert(predlog.id)
        if izabrano.contains(predlog.id) {
            izabrano.remove(predlog.id)
        } else {
            izabrano.insert(predlog.id)
        }
    }

    private func sacuvaj() {
        let novi = tekst.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !novi.isEmpty else { return }
        app.sacuvajIspravku(
            novi,
            zapisID: zahtev.zapisID,
            menjaPoslednji: zahtev.menjaPoslednji,
            pojmovi: izabraniPojmovi
        )
        dismiss()
    }
}
