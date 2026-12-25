# Diktator · lokalni alat za diktiranje

Treći projekat pored `moja-zemlja-crm` (port 3000) i `alat` (port 3001).
Ova dva se **ne diraju odavde** — svaki ima svoj `AGENTS.md` i svoj git.

Diktator snima govor sa mikrofona, prepisuje ga lokalno (whisper.cpp) i predaje
tekst klipbordu ili aktivnoj aplikaciji. Sve ostaje na mašini — nema oblaka i
nema npm paketa. Glavni deo je sada **macOS aplikacija** (`app/`, Swift +
SwiftUI), a stari Node CLI (`diktator.js`) ostaje kao rezerva.

## Pokretanje

```bash
bash app/build.sh                 # napravi app/build/Diktator.app
bash app/instaliraj.sh            # build + kopija u /Applications
bash app/instaliraj.sh --prepisi  # zameni postojeću (stara u .bak)

# stari CLI
node diktator.js stanje
node diktator.js diktat
npm test
```

## Struktura

```
app/src/          Swift izvori (DiktatorApp, AppStanje, Snimac, Prepisivac…)
app/Info.plist    bundle, dozvole, Dock i menu bar
app/build.sh      građenje + potpisivanje (swiftc, bez Xcode-a)
app/pripremi-whisper.sh  statički whisper.cpp (Metal + BLAS)
app/instaliraj.sh build + /Applications
app/vendor/       whisper.cpp biblioteke — ne ide u git
diktator.js        stariji CLI ulaz — parsira opcije i zove lib/
lib/             stariji CLI (snimak, prepis, tekst)
test/            testovi; pokretanje: node --test test/
snimci/, izlaz/  korisnikovi fajlovi — u .gitignore
```

## Pravila koja se lako prekrše

1. **Bez npm paketa.** Samo ugrađeni moduli Node-a; za aplikaciju samo Swift,
   AppKit/SwiftUI i statički whisper.cpp — bez SPM/CocoaPods zavisnosti.
2. **Node 22.5+** za CLI, ES moduli (`import`), ne CommonJS.
3. **Sve putanje kroz `path.join()` / `path.resolve()`** u Node delu; u Swiftu
   kroz `URL`/`appendingPathComponent`, nikad spajanje stringova sa `/`.
4. **Bezbedan rad sa fajlovima:**
   - probni rad (`--dry-run`) pre svake izmene,
   - postojeći fajl se ne prepisuje bez `--prepisi` (stari ide u `.bak`),
   - ne izlazi iz zadatog foldera (`putanjaUDaljem`),
   - snimci i prepisi nikad ne idu u git.
5. **Tekstovi i komentari na srpskom** (latinica); imena funkcija i
   promenljivih takođe na srpskom, bez dijakritika (`proveriFajl`).
6. **Git:** posle svakog završenog koraka `git add` + `git commit`, poruka na
   srpskom.
7. **Privatnost:** snimak i tekst ostaju lokalno. Nikakvo slanje na server,
   nema telemetrije. DeepSeek je opcion i šalje samo tekst.
8. **Dozvole:** mikrofon, „Accessibility“ i „Input Monitoring“ traži korisnik;
   kod koji ih zahteva mora to jasno da kaže u poruci o grešci.

## Provera posle izmena

```bash
node --check diktator.js lib/*.js
node diktator.js --help
npm test
bash app/build.sh
app/build/Diktator.app/Contents/MacOS/Diktator --test-whisper
app/build/Diktator.app/Contents/MacOS/Diktator --dozvole
```

## Stanje projekta

*(Ovaj deo se prepisuje na kraju svake sesije. Istorijske beleške koriste
današnje ime aplikacije.)*

- **23.10.2026.** — projekat pokrenut i postavljen skelet: `package.json`
  (bez zavisnosti), `.gitignore`, `diktator.js` (CLI: `stanje`, `snimi`,
  `prepis`, `diktat`), `lib/` (pomoc, snimak, prepis, tekst), `test/`
  (11 provera), `README.md`, `AGENTS.md`.
  Utvrđeno: Apple-ov Speech framework na ovoj mašini **ne podržava srpski**
  (63 jezika, nema `sr`), pa je izbor pao na whisper.cpp.
- **23.10.2026. (nastavak)** — napravljena prava macOS aplikacija u `app/`:
  AppKit + SwiftUI, menu bar, HUD tokom snimanja, istorija, rečnik, dozvole,
  preuzimanje modela, opciono DeepSeek doterivanje. Whisper.cpp 1.9.5 je
  **statički** ugrađen (Metal + BLAS), model `large-v3 q5_0` (1 GB).
  Ključne odluke:
  - model se učitava lenjo i oslobađa posle 5 min; radno stanje se oslobađa
    odmah posle prepisa (`whisper_state`), pa mirna aplikacija drži ~15 MB,
    a sa modelom ~1,4 GB (pik ~1,9 GB tokom prepisa);
  - srpski izlaz se transliteriše ćirilica → latinica (`Tekst.naLatnicu`);
  - `Fn` hold preko CGEventTap-a; lepljenje preko `Cmd+V` (Accessibility);
  - statičke biblioteke se grade sa `CMAKE_OSX_DEPLOYMENT_TARGET=13.0`.
  Provereno: TTS snimak (`/tmp/sr.wav`) daje „Diktator, Test, Nemanja
  Čedomirović, Tamara Pandža. Danas je lepo vreme u Beogradu.” za ~2,8 s
  (posle prvog Metal kompajliranja).
  Instalirano u `/Applications/Diktator.app`, potpis `Pichi Local Dev`.
- **23.10.2026. (čišćenje)** — stara `Pichi.app` (`com.johnny.pichi`) potpuno
  uklonjena jer se i ona javljala na `Fn`. Model od 1 GB je pre toga premešten
  iz `~/Library/Application Support/Pichi/models/ggml-small-q5_1.bin` u
  `~/Library/Application Support/Diktator/models/ggml-large-v3-q5_0.bin`
  (1.081.140.203 bajta). Obrisani su i stari Application Support (1,7 GB),
  `com.johnny.pichi.plist` i sam bundle; novi rečnik je već bio identičan.
  `--test-whisper` sada čita novu putanju i daje isti srpski tekst za ~3,2 s.
  Na mašini je ostala samo nova aplikacija, ušteda ~730 MB.
- **23.10.2026. (jezici)** — diktat sada automatski prepoznaje **srpski i
  engleski**; podrazumevano je `auto` umesto `sr`. Bitna zamka: u whisper.cpp
  1.9.5 polje `detect_language` služi **samo za detekciju** i vraća se pre
  dekodiranja (prazan tekst). Zato se detekcija pokreće vrednošću `"auto"` u
  `params.language`, a `detect_language` ostaje `false`. Prepoznati jezik se
  pamti uz zapis; `hr`/`bs` se prikazuju kao `sr` jer je izlaz isti. DeepSeek
  dobija uputstvo na prepoznatom jeziku. Provereno TTS snimcima: srpski daje
  isti tekst, engleski „Diktator, Test, My name is Nemanja Čedomirović…”; auto
  detekcija dodaje ~1,5 s (prepis ~4,5 s umesto ~3 s).
- **23.10.2026. (objava)** — projekat je javno objavljen:
  <https://github.com/cedomirovic/pitchi> (MIT licenca). Dodati su `LICENSE`,
  uputstvo za instalaciju iz izvornog koda i dve slike u `docs/`. Provereno je
  da **svež klon** radi: `app/build.sh` sam preuzme i kompajlira whisper.cpp
  (5–10 min), pa napravi aplikaciju; `--test-whisper` na engleskom daje isti
  tekst. Napravljen je i release `v0.1.0` sa `Diktator-0.1.0-macOS-arm64.zip`
  (2,9 MB, ad-hoc potpis, bez modela). Aplikacija nije notarizovana — u
  uputstvu piše desni klik → Open ili `xattr -dr com.apple.quarantine`.
- **23.10.2026. (modeli, prijava, Dock)** — dodato je biranje modela sa
  preuzimanjem u aplikaciji, opciono pokretanje pri prijavi i ikonica u Docku.
  Odluke:
  - katalog `PonudaModela.swift`: Tiny (77.691.713 B), Base (147.951.465 B),
    Small (487.601.967 B), Large v3 Turbo (574.041.195 B) i Large v3
    (1.081.140.203 B); model je „preuzet” samo ako veličina tačno odgovara;
  - novi korisnici dobijaju Turbo kao preporučeni model, a stara podešavanja
    bez polja `model` automatski biraju najbolji model koji već postoji na
    disku (kod korisnika je to Large v3);
  - `Prijava.swift` koristi `SMAppService.mainApp` (macOS 13+), bez
    LaunchAgenta; u Podešavanjima postoji i dugme za Login Items ako macOS
    traži odobrenje;
  - `LSUIElement` je uklonjen, aplikacija je `.regular` pa se vidi u Docku i
    Cmd+Tab-u; `applicationShouldHandleReopen` ponovo otvara prozor klikom na
    Dock, a `applicationWillTerminate` sinhrono oslobađa whisper model
    (`oslobodiSada`) da Metal ne bi pucao pri izlasku.
  Provereno na živoj aplikaciji: picker nudi svih pet modela, Tiny je preuzet
  kroz UI (74 MB, tačna veličina), prepis Tiny modelom radi (~0,4 s) ali je
  kvalitet slabiji; posle probe je Tiny obrisan i vraćen je Large v3. Login
  item je uključen i isključen kroz UI (`sfltool dumpbtm` potvrdio), a
  aplikacija je posle zatvaranja prozora ponovo otvorena preko Docka. Verzija
  je podignuta na `0.2.0` i objavljen je release `v0.2.0` sa
  `Diktator-0.2.0-macOS-arm64.zip` (2,9 MB, SHA-256
  `6f47d7f8d8453dfdb69da092aec9482566cff583f7271c1f7a085d573c7b02b3`).
- **23.10.2026. (izbor LLM servisa)** — doterivanje više nije vezano samo za
  DeepSeek. Odluke:
  - `ProvajderiDoterivanja.swift` je katalog: DeepSeek, OpenAI / ChatGPT,
    Anthropic Claude, Ollama (lokalno) i „Drugi OpenAI-kompatibilni“;
    podrazumevani modeli su `deepseek-chat`, `gpt-4o-mini`,
    `claude-haiku-5-5`, `llama3.2` i `local-model`;
  - `Doterivac` zna tri formata: OpenAI chat, Anthropic Messages i Ollama chat;
    ima timeout od 60 s i jasnije poruke za 401/403, 404 i 429;
  - ključevi se čuvaju u Keychain-u **po servisu**; stari DeepSeek nalog
    `deepseek` ostaje važeći, a novi servisi dobijaju svoje naloge;
  - `Podesavanja` čuva `provajderDoterivanja`, `modeliDoterivanja` (model po
    servisu) i `adresaCustomDoterivanja`; stara podešavanja se dekodiraju bez
    greške i dalje koriste DeepSeek;
  - u Podešavanjima su izbor servisa, dinamičko polje za ključ, model, adresa
    za custom servis i dugme „Test veze“; verzija u „O aplikaciji“ se sada čita
    iz `Info.plist` (ranije je bila hardkodovana na `0.1.0`);
  - README i Pomoć objašnjavaju povezivanje svih servisa; posebno piše da
    **Claude Code nije API** i da se za Claude koristi Anthropic API ključ.
  Provereno: samostalni test protiv lokalnog mock servera za OpenAI,
  Anthropic i Ollama odgovore, HTTP 401, prazan tekst i nedostajući ključ;
  kroz UI su prošli „Test veze“ (uspeh i greška) i prebacivanje servisa sa
  čuvanjem/ucitavanjem ključa po servisu. Živi pozivi nisu probani jer nema
  API ključeva. Verzija je podignuta na `0.3.0` i objavljen je release
  `v0.3.0` sa `Diktator-0.3.0-macOS-arm64.zip` (3,0 MB, SHA-256
  `bbb3aea0cefa7d298750a104efefed2305218d5da90f6c47cdc1f66f47530e92`).
- **23.10.2026. (ažuriranja)** — dodata je provera novih izdanja i obaveštenje.
  Odluke:
  - `Azuriranje.swift` čita `releases/latest` sa GitHub-a; poređenje verzija je
    brojevno (`0.10.0` ide posle `0.9.0`, `v` prefiks se ignoriše);
  - provera ide 4 s posle pokretanja i najviše jednom dnevno; timer na 6 h
    nadoknađuje propuštenu proveru posle spavanja ili prekida mreže;
  - `UNUserNotificationCenter` prikaže sistemsko obaveštenje (prvi put traži
    dozvolu), a klik otvara zip asset; ako obaveštenja nisu dozvoljena, radi
    traka u prozoru i naslov u menu baru;
  - u Podešavanjima → **Ažuriranja** su trenutna verzija, „Proveri ažuriranja“,
    dugmad „Preuzmi“ i „Stranica izdanja“, „Preskoči ovu verziju“ i prekidač
    `proveravajAzuriranja` (podrazumevano uključen; stara podešavanja se
    dekodiraju sa `true`);
  - poznata novija verzija se pamti u `UserDefaults` i vraća odmah pri sledećem
    pokretanju, dok dnevna provera ne stigne sa svežim linkom; ista verzija se
    obaveštava samo jednom, a preskočena se nudi ponovo tek posle ručne provere
    ili nove verzije;
  - aplikacija se ne menja sama — „Preuzmi“ otvara zip u browseru, pa korisnik
    zameni `Diktator.app` u `/Applications`.
  Provereno: test poređenja verzija i dekodiranja GitHub odgovora protiv
  lokalnog mock servera; živa aplikacija je sa mock izdanjem `0.4.0`/`0.5.0`
  upisala `zadnjaVerzija` i `obavestenaVerzija`, a pravi GitHub je vratio
  `0.3.0` i aplikacija je ispravno zaključila da je `0.4.0` ažurna. Tabovi su
  nacrtani kroz `--slika` sa lažnim izdanjem (`DIKTATOR_SLIKA_AZURIRANJE=1`);
  `--test-whisper` i dalje daje isti srpski tekst. Verzija je podignuta na
  `0.4.0` (build 4) i instalirana u `/Applications`. Objavljen je release
  `v0.4.0` sa `Diktator-0.4.0-macOS-arm64.zip` (3,0 MB, SHA-256
  `244d39a0cb2bb7a3c85e421414271a2b678a0b9a41843147f986109e88a91bf1`).
- **23.10.2026. (ime)** — aplikacija je preimenovana u **Diktator**.
  Odluke:
  - `Diktator.app`, izvršni fajl `Diktator`, `CFBundleDisplayName` i
    `CFBundleName` su novi; svi vidljivi tekstovi (meni, prozor, HUD,
    obaveštenja, pomoć, README) takođe. Fajlovi su `DiktatorApp.swift`,
    `Diktator-Bridging-Header.h`, `diktator.js` i `diktator.test.mjs`.
  - `CFBundleIdentifier` je ostao `com.cedomirovic.pitchi`, a UserDefaults
    ključ i Keychain servis takođe, da dozvole, podešavanja, API ključevi i
    login item nastave da rade bez ponovnog davanja. Zato u tim internim
    identifikatorima i dalje stoji staro ime — to je svesna kompatibilnost.
  - `~/Library/Application Support/Pitchi` se pri prvom pokretanju premešta u
    `~/Library/Application Support/Diktator` (model, istorija, rečnik); ako
    premestanje ne uspe, koristi se stari folder. Isto radi i stari CLI.
  - `instaliraj.sh` instalira `Diktator.app`, a stariju kopiju istog bundle
    ID-a pronalazi po identifikatoru i čuva je kao `.bak`.
  - Razvojne promenljive su `DIKTATOR_AZURIRANJE_API` i
    `DIKTATOR_SLIKA_AZURIRANJE`; lažno izdanje za `--slika` je `0.6.0`.
  - Javni repo za izdanja je zadržao adresu `cedomirovic/pitchi` jer se tu već
    nalaze release-i; `cedomirovic/diktator` je drugi, privatni projekat i nije
    diran.
  Provereno: `node --check diktator.js lib/*.js`, `node diktator.js --help`,
  `npm test` (11/11), `bash app/build.sh`, `--test-whisper` sa novim TTS
  snimkom daje „Diktator, Test, Nemanja Čedomirović, Tamara Pandža. Danas je
  lepo vreme u Beogradu.”, `--dozvole` čita stvarne dozvole, a `--slika` crta
  tabove sa imenom Diktator. Verzija je podignuta na `0.5.0` (build 5);
  instalirano u `/Applications/Diktator.app`, login item ponovo uključen preko
  `--prijava`. Objavljen je release `v0.5.0` sa
  `Diktator-0.5.0-macOS-arm64.zip` (3,0 MB, SHA-256
  `d067de37fd14e826e4ec0e78ba33635116ae70fab4ab010ed291e3fa969305f8`);
  starija izdanja zadržavaju istorijske nazive fajlova.
- **23.10.2026. (prečica)** — dodato je biranje prečice za diktiranje.
  Odluke:
  - `Precica` u `Modeli.swift` nudi `Fn`, desni `Option`, `Command`, `Control`
    i `Shift`, kao i `F13`–`F19`; desni modifikatori su izabrani da levi
    ostane slobodan za normalno kucanje.
  - `Podesavanja.precica` čuva izbor i podrazumevano je `fn`; stara
    podešavanja bez tog polja se dekodiraju kao `Fn`, a nepoznata vrednost se
    vraća na `Fn`.
  - `Tastatura` sada sluša `flagsChanged`, `keyDown` i `keyUp`; ponovljeni
    `keyDown` se ignoriše, `Fn` koristi `.maskSecondaryFn`, a desni
    modifikatori `CGEventSource.keyState`. Event tap ostaje živ pa promena
    prečice važi odmah; ako se prečica promeni usred snimanja, snimak se
    završava da ne ostane zaglavljen.
  - U Podešavanjima → Diktiranje je izbor „Prečica za diktiranje“, a svi
    vidljivi tekstovi (Početak, HUD, pomoć, dozvole, istorija i tooltip u menu
    baru) prate izabranu prečicu.
  Provereno: `node --check diktator.js lib/*.js`, `node diktator.js --help`,
  `npm test` (11/11), `bash app/build.sh`; `--slika` crta novi izbor, a
  `docs/pocetak.png` i `docs/podesavanja.png` su ponovo nacrtani. Kroz UI je
  prečica promenjena `Fn` → `F13` → `Fn`, a podešavanja su sadržala
  `"precica": "f13"` odnosno `"fn"`. Sintetički `F13` (držan 5 s) prikazuje
  „Snimam…“ i „Pusti F13 kada završiš“, a kratak `F13` kroz System Events daje
  „Snimak je prekratak — drži F13 dok govoriš.“ `--test-whisper` i dalje daje
  isti srpski tekst, a `--dozvole` čita stvarne dozvole. Desni modifikatori
  nisu probani fizički (na mašini nema takvog tastera u testu), ali su izbor,
  keycode i logika preko `CGEventSource.keyState` provereni kodom.
  Verzija je podignuta na `0.6.0` (build 6), `package.json` na `0.6.0`, a
  lažno izdanje za `--slika` je `0.7.0`. Instalirano je u
  `/Applications/Diktator.app`; objavljen je release `v0.6.0` sa
  `Diktator-0.6.0-macOS-arm64.zip` (3,0 MB, SHA-256
  `de8569f72317790e6c248f2d1718dd1e7b2e83eb54bcae4b41327759946488b4`).
- **23.10.2026. (zahvalnica)** — dodata je zahvalnica da je Diktator inspirisan
  aplikacijom **Pichi** (<https://github.com/ndjerma/pichi-release>). U README-u
  je prva stavka u „Zahvalnost“, a u Podešavanjima → **O aplikaciji** stoji
  link „Inspirisano aplikacijom Pichi“. Verzija je podignuta na `0.6.1`
  (build 7), `package.json` na `0.6.1`; `--slika` i `docs/pocetak.png` /
  `docs/podesavanja.png` su ponovo nacrtani. Provereno: `node --check`,
  `npm test` (11/11), `--dozvole`, `--test-whisper` daje isti srpski tekst;
  instalirano u `/Applications/Diktator.app`. Objavljen je release `v0.6.1`
  sa `Diktator-0.6.1-macOS-arm64.zip` (3,0 MB, SHA-256
  `0b62ea24e8a1d80217c560031ed08c6638ac428c0f367a7ca9ba4bfce1d37ba6`).
- **25.10.2026. (memorija, režim prepisa, bezbednost)** — aplikacija je
  optimizovana da troši manje RAM-a, a bezbednosne provere su zaokružene.
  Odluke:
  - model se sada oslobađa po izabranom vremenu i kada snimak bude prekratak,
    otkazan, tih ili kada whisper baci grešku; ranije je u tim putevima timer
    ostajao nezakazan pa je model mogao zauvek da ostane u RAM-u;
  - timer se zakazuje odmah posle prepisa, pre opcionog doterivanja, pa model
    može da se oslobodi dok LLM još čeka mrežu;
  - snimak je ograničen na 5 minuta (`Snimac.najduzeSekundi`), da ne raste
    neograničeno; audio tap više ne pravi privremeni niz za svaki deo;
  - dodat je `RezimPrepisa`: `kvalitet` (beam search 5, staro ponašanje) i
    `stedljivo` (greedy `best_of = 1`); nova instalacija podrazumevano dobija
    `stedljivo`, a stara podešavanja bez polja se dekodiraju kao `kvalitet`;
    korisniku je kroz UI izabran `stedljivo` (može da vrati `kvalitet`);
  - izmereno na `/tmp/sr.wav` sa Large v3: beam 5 ~2,37 GB, greedy ~1,93 GB
    (ušteda ~440 MB), isti tekst; u pregledu stoji savet da Turbo troši ~500 MB
    manje od Large v3;
  - bezbednosne izmene: Keychain stavke sa
    `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`, LLM adrese samo `https://`
    (osim `localhost`/`127.0.0.1`), GitHub samo za ažuriranja, fajlovi
    `0700`/`0600`, provera statusa/preusmeravanja/veličine preuzimanja,
    `SECURITY.md`.
  Provereno: `node --check diktator.js lib/*.js`, `npm test` (11/11),
  `bash app/build.sh` (10 postojećih upozorenja), `--test-whisper` u oba režima
  daje isti srpski tekst, `--dozvole` čita stvarne dozvole, a kroz UI su
  provereni izbor režima (upis `"rezimPrepisa": "stedljivo"`) i vraćanje
  provajdera na DeepSeek. Verzija je `0.7.0` (build 9), `package.json` `0.7.0`;
  lažno izdanje za `--slika` je `0.8.0`. Instalirano u
  `/Applications/Diktator.app`; objavljen je release `v0.7.0` sa
  `Diktator-0.7.0-macOS-arm64.zip` (3,1 MB, SHA-256
  `5aedd193a5e25e7a50d874c918083b98c037d98df1b6bd82367af027e3d938fd`).
- **25.10.2026. (Fn + Space)** — dodata je prečica `Fn + Space` koja radi kao
  prekidač: prvi pritisak počinje snimak, drugi ga završava i šalje tekst.
  Odluke:
  - `Precica.fnSpace` (`"fn-space"`, keycode 49) je nova stavka u izboru;
    `jePrekidac` menja uputstva u celom UI-ju (Početak, HUD, Pomoć, Istorija,
    Podešavanja, tooltip u menu baru), a stare prečice i dalje rade kao
    „drži i govori“;
  - `Tastatura` na `keyDown` sa Fn flagom zove `naPrekidac` →
    `AppStanje.prebaciSnimanje()`; ponovljeni `keyDown` se ignoriše, a Space
    `keyDown`/`keyUp` se proguta (`progutajSpace`) da se razmak ne upiše u
    aktivnu aplikaciju; kombinacije sa Cmd/Ctrl/Option se ne hvataju;
  - promena prečice usred snimanja završava snimak (`sacuvajPodesavanja`);
  - kroz UI je korisniku izabran `Fn + Space` (upis `"precica": "fn-space"`),
    a stara podešavanja bez tog polja ostaju `Fn` (drži);
  - `--slika` je ponovo nacrtao `docs/pocetak.png` i `docs/podesavanja.png`
    sa prekidačem i lažnim izdanjem `0.8.0` („Imaš 0.7.1“).
  Provereno: `node --check diktator.js lib/*.js`, `node diktator.js --help`,
  `npm test` (11/11), `bash app/build.sh` (10 postojećih upozorenja),
  `--test-whisper` u oba režima daje isti srpski tekst, `--dozvole` čita
  stvarne dozvole; sintetički `Fn + Space` je pokrenuo snimak („Snimam…“,
  „Govori sada — pritisni Fn + Space ponovo da završiš.“), drugi pritisak ga
  zaustavio i vratio u „Spreman“; u TextEdit-u je posle oba pritiska ostalo
  samo „X“ (Space nije upisan), a zatim je tekst zalepljen. Verzija je
  `0.7.1` (build 10), `package.json` `0.7.1`; lažno izdanje za `--slika` je
  `0.8.0`. Instalirano u `/Applications/Diktator.app`; objavljen je release
  `v0.7.1` sa `Diktator-0.7.1-macOS-arm64.zip` (3,1 MB, SHA-256
  `e3756280177cfd474f097a3fcb2d4f0d98d974c99db0bdc0493bbad19550a582`).
- **25.10.2026. (Gemini, čist paket)** — doterivanje sada podržava i **Google
  Gemini**, a pripremljen je čist paket za slanje drugima. Odluke:
  - `ProvajderiDoterivanja.gemini` (`id: "gemini"`) koristi Gemini REST
    `POST /v1beta/models/{model}:generateContent`, ključ ide u zaglavlje
    `x-goog-api-key`, a telo u camelCase formatu (`systemInstruction`,
    `contents`, `generationConfig`); odgovor se čita iz
    `candidates[].content.parts[].text`, a delovi sa `thought: true` se
    preskaču;
  - podrazumevani model je `gemini-3.5-flash-lite` (Gemini 2.5 je ograničen na
    postojeće korisnike), a model se može promeniti u polju **Model**;
    `models/` prefiks se skida pre sastavljanja URL-a, a naziv sme da sadrži
    samo slova, brojeve, tačku, crtu i donju crtu;
  - Gemini je dodat u README, Pomoć i tehnički pregled; stari DeepSeek ključ i
    podešavanja ostaju netaknuti;
  - verzija je `0.8.0` (build 11), `package.json` `0.8.0`, a lažno izdanje za
    `--slika` je `0.9.0` („Imaš 0.8.0“); `docs/pocetak.png` i
    `docs/podesavanja.png` su ponovo nacrtani;
  - Dock je očišćen: uklonjen je zaostali unos iz `recent-apps`, a provera je
    potvrdila samo jedan `AXDockItem` za `/Applications/Diktator.app`.
  Provereno: `node --check diktator.js lib/*.js`, `node diktator.js --help`,
  `npm test` (11/11), `bash app/build.sh`, `--test-whisper` u oba režima daje
  isti srpski tekst, `--dozvole` čita stvarne dozvole; Gemini je testiran
  protiv lokalnog mock servera (uspešan odgovor sa `thought` delom, HTTP 401 i
  `models/` prefiks). Aplikacija je instalirana u `/Applications/Diktator.app`
  (0.8.0, build 11), a podešavanja su zadržala Large v3, `Fn + Space`,
  `stedljivo` i isključeno doterivanje. Objavljen je release `v0.8.0` sa
  `Diktator-0.8.0-macOS-arm64.zip` (3.209.707 bajtova, SHA-256
  `85da08f212f7c4bcfd4fa268130109b618aff9da594d0fa32d4c0f51ef1a0c28`);
  paket je očišćen od `__MACOSX` metapodataka i proveren posle raspakivanja
  (`codesign --verify`, verzija 0.8.0/11).
- **27.10.2026. (statistika)** — dodat je tab **Statistika**, po uzoru na
  Wispr Flow. Odluke:
  - `Statistika.swift` je zaseban modul: `StatistickiZapis` (datum, reči,
    trajanje, jezik, model, uspeh) i `Statistika` kao vrednosni tip, pa svaka
    promena kroz `@Published` automatski osveži SwiftUI;
  - tekst diktata se **ne** upisuje — samo brojevi; fajl je
    `~/Library/Application Support/Diktator/statistika.json` sa dozvolama 0600;
  - mere: ukupno reči, diktati, vreme diktiranja, brzina govora, ušteđeno vreme
    prema kucanju od 40 reči/min, današnji brojevi, serija dana zaredom,
    neuspeli pokušaji, aktivnost za 14 dana i podela po jeziku i modelu;
  - neuspeo prepis se broji kao pokušaj, ali ne ulazi u reči ni u vreme;
  - pamtimo najviše 5.000 zapisa, da fajl ne raste unedogled;
  - grafikon je nacrtan običnim SwiftUI oblicima, bez Swift Charts, da se ne
    dodaju novi framework-i u `build.sh`;
  - tab je umetnut na indeks 2, pa su Podešavanja sada 3, a Pomoć 4; svi skokovi
    na podešavanja su pomereni.
  Provereno: `node --check`, `node diktator.js --help`, `npm test` (11/11),
  `bash app/build.sh`, `--dozvole`; `--slika` je nacrtao svih pet tabova, a
  demo prikaz statistike je pregledan (1.460 reči, 26 min ušteđeno, grafikon).
  Verzija je `0.9.0` (build 12), `package.json` `0.9.0`; lažno izdanje za
  `--slika` je `1.0.0`. Aplikacija je instalirana u `/Applications/Diktator.app`.
  Korisnik je potvrdio da statistika radi uživo, pa je objavljen release
  `v0.9.0` sa `Diktator-0.9.0-macOS-arm64.zip` (3.262.886 bajtova, SHA-256
  `86e21950e80177e40365586a7f403ba5cf4233ae7207ae0e4ffc50e9dba20fd8`);
  paket je očišćen od `__MACOSX` metapodataka i proveren posle raspakivanja
  (`codesign --verify`, verzija 0.9.0/12). `--test-whisper` je proveren novim
  TTS snimkom (engleski glas je iskrivio srpske reči, ali pipeline radi).
- **27.10.2026. (brzi režim, memorija)** — dodat je **brzi režim** i čuvar
  memorije, posle merenja velikih modela. Odluke:
  - `Podesavanja` dobija `brziRezim` i `unapredUcitajModel`; stara podešavanja
    se dekodiraju kao `false`, pa se ponašanje starih instalacija ne menja;
  - brzi režim bira **Large v3 Turbo**, `stedljivo`, oslobađanje posle 30
    minuta i učitavanje modela odmah po pokretanju; ako Turbo nije preuzet,
    dugme u Podešavanjima pokreće preuzimanje i posle uspeha sam učita model;
  - `pripremiModel` radi u pozadini sa tokenom; nova priprema poništava staru,
    a `pripremaUToku` sprečava dvostruko učitavanje na uzastopne događaje
    buđenja;
  - `postaviCuvarMemorije` sluša `DispatchSource` pritisak na RAM, spavanje
    ekrana, buđenje i Low Power Mode; model se pušta na pritisak/san, a vraća
    na buđenje i kada Low Power Mode prestane;
  - `Prepisivac.oslobodi` sada odmah označi model kao neučitan, pa novi diktat
    ne može da uleti u oslobađanje i dobije „model nije preuzet“;
  - promena modela i uključivanje brzog režima su blokirani dok traje snimak,
    da završeni snimak ne bi ostao bez izabranog modela;
  - probano je i **audio_ctx** skraćivanje za kratke snimke: tekst se raspao
    (nonsens, ~11 s zbog ponovnog dekodiranja), pa je uklonjeno;
    `single_segment` sam nije doneo ubrzanje i takođe je uklonjen. Testna
    zastavica `--model <id>` u `--test-whisper` je ostala za merenja.
  Merenja na snimku od 4,35 s, greedy: Large v3 ~3,7 s i ~1,9 GB pik; Turbo
  ~2,9 s i ~0,9 GB; učitavanje ~0,7 s prema ~0,2 s. Verzija je `0.9.1`
  (build 13), `package.json` `0.9.1`; aplikacija je instalirana u
  `/Applications/Diktator.app`. Korisnik je potvrdio da brzi režim radi, pa je
  objavljen release `v0.9.1` sa `Diktator-0.9.1-macOS-arm64.zip` (3.283.260
  bajtova, SHA-256
  `77e7cb43cb33864e11f5da97927bae5d2dd762d7b055231266e1cdafe6cb5a67`);
  paket je očišćen od `__MACOSX` metapodataka i proveren posle raspakivanja
  (`codesign --verify`, verzija 0.9.1/13, prepis Turbo modelom ~2,9 s).
- **27.10.2026. (rečnik, granica prompta)** — provereno je da li najčešće
  srpske reči mogu da budu osnova rečnika; odgovor je ne, i to je izmereno.
  Odluke:
  - `initial_prompt` je ograničen na 600 znakova (`Recnik.kaoPrompt`), a
    whisper.cpp ga dodatno seče na pola tekstualnog konteksta; top 1000 reči
    spojenih zarezom ima 6.754 znaka, pa do modela stiže samo 116 pojmova;
  - proba na TTS snimku od 11,6 s (Turbo, greedy): bez rečnika „Swift UII“,
    „Visper CPP“, „Tamara Pandva“; sa 100 najčešćih reči iste greške **i**
    izgubljena velika slova; sa imenima i pojmovima tekst je tačan. Zato
    najčešće reči nisu baza — troše budžet koji treba imenima;
  - `Recnik.granica` je sada konstanta, rečnik se seče **između pojmova** (ne u
    pola reči), a u Podešavanjima stoji brojač „N pojmova · X / 600 znakova“ i
    narandžasto upozorenje kada spisak pređe limit;
  - popravljen `Tekst.ocisti`: tačka se više ne odvaja od reči u imenima i
    brojevima, pa „whisper.cpp“, „Node.js“ i „v1.2“ ostaju celi (ranije je
    izlazilo „whisper. cpp“); razmak se dodaje samo ispred velikog slova;
  - README i Pomoć objašnjavaju da u rečnik idu imena i pojmovi, ne obične
    reči, i da najvažnije treba staviti na početak.
  Provereno: `node --check`, `npm test` (11/11), `bash app/build.sh`,
  `--dozvole`; `--slika` je nacrtao karticu sa 1.015 pojmova i upozorenjem
  („597 / 600 znakova“); prepis sa stvarnim rečnikom sada daje ceo
  „whisper.cpp“. Verzija je `0.9.2` (build 14), `package.json` `0.9.2`;
  aplikacija je instalirana u `/Applications/Diktator.app`. Release se
  objavljuje posle korisnikove probe.
- **29.10.2026. (uputstvo za instalaciju)** — README sada objašnjava kako se
  otključava nenotarizovana aplikacija **kroz System Settings, bez terminala**:
  Done u prozoru upozorenja, Privacy & Security → Security → **Open Anyway**,
  potvrda lozinkom ili Touch ID-jem, pa ponovno pokretanje i Open Anyway.
  `xattr` je ostao samo kao napredna alternativa. Dodato je i da je **najduži
  snimak 5 minuta** i da se snimanje tada samo završi i tekst prepiše. Usput je
  iz uputstva uklonjeno ime stare verzije paketa (0.8.0), sada piše „najnoviji“.
- **29.10.2026. (šta je novo u obaveštenju)** — obaveštenje o novom izdanju
  sada kaže **šta je novo**, umesto samo broja verzije. Odluke:
  - `Izdanje` dobija `body` (opis izdanja sa GitHub-a) i `novine`, a
    `Napomene` pretvara markdown u kratke stavke: preskače naslove, tabele,
    slike i blokove koda, skida `**`, backtick i linkove, i stavlja veliko
    prvo slovo; ako izdanje ima spisak, koristi njega, a ne uvodne rečenice;
  - obaveštenje ima naslov „Dostupno je ažuriranje Diktatora X“ i telo
    „Šta je novo“ sa do tri skraćene stavke;
  - traka u prozoru prikazuje do tri stavke, a Podešavanja → Ažuriranja do
    šest, u kutiji iznad dugmadi;
  - opis se pamti u `diktator.azuriranja.napomena`, pa „šta je novo“ ostaje i
    posle pokretanja, dok dnevna provera ne stigne sa svežim podacima.
  Provereno: parser na stvarnim opisima `v0.9.0` i `v0.9.1`; lažni GitHub
  server je vratio izdanje `1.0.0` sa opisom, a aplikacija je upisala
  `napomena`, `zadnjaVerzija` i `obavestenaVerzija`; `--slika` je nacrtala
  traku i karticu sa stavkama. Verzija je `0.9.3` (build 15), `package.json`
  `0.9.3`; instalirano u `/Applications/Diktator.app`. Release posle probe.
- **29.10.2026. (snimci ekrana, objava `v0.9.3`)** — osveženi su snimci
  ekrana i objavljeno izdanje sa svim promenama od `v0.9.1`.
  - Opcija `--slika` sada crta **demo stanje** (`AppStanje.demoStanje`): Turbo,
    brzi režim sa 30 minuta, sve tri dozvole, rečnik sa imenima i primer
    istorije i statistike; stvarna podešavanja mašine više ne utiču na slike
    (`osveziDozvole` preskače osvežavanje u demo režimu, jer `ContentView`
    poziva `osveziDozvole` na `onAppear` i pregazio bi ih).
  - Korisnik je u međuvremenu sam objavio tri snimka (`02e25c6`, „Novi
    skrisotovi“) — oni su zadržani, a dodata su tri nova iz iste generacije
    (`istorija.png`, `pomoc.png`, `azuriranje.png`) u svetloj temi; README ih
    prikazuje u dve tabele, pa traka „Šta je novo“ sada ima svoju sliku.
  - Napomena za sledeće snimke: na macOS-u 26 prekidači (`.switch`) u
    neaktivnom prozoru izgledaju sivi, a `CGWindowListCreateImage` je u
    SDK-u označen kao nedostupan (radi samo uz stariji cilj); zato `--slika`
    ostaje na `cacheDisplay`.
  - Korisnik je potvrdio da su rečnik, brojač i „šta je novo“ u redu, pa je
    objavljen release `v0.9.3` sa `Diktator-0.9.3-macOS-arm64.zip`
    (3.295.863 bajta, SHA-256
    `b731d8bb3d6905fab39d366fa2bb2ef22a62dc58fe050500c372adf91b778c0a`);
    paket napravljen sa `ditto -c -k --norsrc --noextattr` (bez `__MACOSX`),
    proveren posle raspakivanja (`codesign --verify --deep --strict`,
    verzija 0.9.3/15). Opis izdanja je napisan sa spiskom, pa ga nova
    aplikacija prikazuje kao „šta je novo“.
- **29.10.2026. (novi izgled)** — ceo interfejs je preuređen po dostavljenom
  dizajnu (četiri slike: Statistika, Istorija, Podešavanja, Pomoć). Odluke:
  - `Delovi.swift` sada drži dizajn sistem: plava `#0A84FF`, bela kartica na
    sivoj podlozi prozora, ugao 14, leva navigacija širine 208 sa providnom
    podlogom i plavim izborom strane; `ZaglavljeStrane` je naslov od 27 pt sa
    sivim podnaslovom i mestom za kontrolu desno, a `SekcijaPodesavanja` i
    `RedPodesavanja` daju grupisana podešavanja (ikona, naslov, opis, kontrola);
  - `ContentView` više nema segmentirane tabove, nego levu navigaciju
    (Pregled, Istorija, Statistika, Podešavanja, Pomoć) sa logom, napomenom o
    dozvolama i verzijom na dnu; prozor je 1120×780 (najmanje 900×640);
  - `Prekidac` se crta sam (plava kapsula) jer sistemski `.switch` u
    neaktivnom prozoru izgleda sivo, pa `--slika` nije verno prikazivao stanje;
    isto važi za dugme „Otvori GitHub“ i „Preuzmi“ u traci izdanja;
  - dizajn je imao izmišljene delove, pa su spojeni sa stvarnim funkcijama:
    „AI model / OpenAI Whisper“ → whisper modeli, „Kontaktirajte podršku“ →
    GitHub, prsten „Tipovi sadržaja“ → podela po jeziku, „Prikaži sve“ →
    osam stvarnih pitanja;
  - Statistika dobija izbor perioda (7/14/30 dana), poređenje sa prethodnim
    periodom u procentima, stubove po danima, liniju brzine (dani bez diktata
    se preskaču, a prazan dan je siva crta umesto plavog stuba), prsten po
    jeziku i trake po modelu — sve po izabranom periodu, pa se brojevi na
    strani slažu; dodatne funkcije u `Statistika.swift` su `StatistickiPeriod`,
    `period(dana:pomak:)`, `promena(sada:pre:)`, `najaktivnijiDan`,
    `najduziDiktat`, `poJeziku(dana:)`, `poModelu(dana:)`, `vremeKratko`,
    `oznakaDana`, `nazivDana` i `dugDatum` (srpski lokal `sr_Latn_RS`);
  - traka o novom izdanju je premeštena na dno prozora (iznad trake sa
    porukama) da ne pomera naslov strane; ima „Šta je novo“, „Preuzmi“ i
    zatvaranje, a detalji ostaju u Podešavanjima → Ažuriranja;
  - prečica `Fn + Space` se ispisuje rečima jer znak „␣“ nema u sistemskom
    fontu pa se u znački isecao (videlo se „Fn …“);
  - ikonica je obojena u plavu (bio ljubičasti gradijent) u
    `napravi-ikonu.swift`, pa su `AppIcon.icns` i `AppIcon-1024.png` ponovo
    napravljeni kroz `app/napravi-ikonu.sh`.
  Provereno: `node --check diktator.js lib/*.js`, `npm test` (11/11),
  `bash app/build.sh`, `--dozvole`, `--test-whisper` (pipeline radi),
  `--slika` je nacrtao svih pet strana i traku izdanja, a `docs/*.png` su
  zamenjeni snimcima iz novog izgleda (širina 1640). Aplikacija je
  instalirana u `/Applications/Diktator.app` i pokrenuta.
  Zbog novog izgleda verzija je podignuta na **`1.0.0`** (build 16),
  `package.json` na `1.0.0`, a lažno izdanje za `--slika` je sada `1.1.0`
  (traka u snimku kaže „imaš 1.0.0“, a opis izdanja govori o novom izgledu).
  Objavljen je release `v1.0.0` sa `Diktator-1.0.0-macOS-arm64.zip`
  (2.849.391 bajt, SHA-256
  `7f1fba5b41591e8475723f9a5863dabbc877adb86d7e12335e1888043765144e`);
  paket napravljen sa `ditto -c -k --norsrc --noextattr`, proveren posle
  raspakivanja (`codesign --verify --deep --strict`, verzija 1.0.0/16, bez
  `__MACOSX`). Korisnik je odlučio da se Tiny, Base i Small modeli **ne
  brišu**.
- **29.10.2026. (popravke posle 1.0.0)** — tri prijave korisnika posle novog
  izgleda. Odluke:
  - **fokus posle diktata**: `isporuci` više ne aktivira bilo koju aplikaciju,
    nego samo onu koja ume da primi tekst (`prihvataTekst`); Finder (radna
    površina) i sam Diktator su izuzeti, jer nemaju polje za unos pa je
    njihovo aktiviranje samo odnosilo fokus i ostavljalo prozor u pozadini.
    Rezervni cilj (`aplikacijaPreSnimanja`) koristi se samo kada je Diktator
    u prvom planu, pa se tekst i dalje lepi u aplikaciju u kojoj je korisnik
    bio, ali se na radnoj površini ništa ne aktivira — tekst ostaje u
    klipbordu uz poruku;
  - **rečnik**: `Recnik.pojmovi` sada deli i po zarezu, ne samo po novom
    redu, pa spisak u jednom redu („A, B, C“) daje tačan brojač; ranije je
    isti spisak brojan kao jedan pojam iako je prompt bio ispravan. Uputstvo
    u Podešavanjima i README kažu da su oba oblika ravnopravna;
  - **obaveštenje o izdanju**: provereno stvarnim GitHub izdanjem — parser
    `Napomene.stavke` ispravno čita 6 stavki iz opisa `v1.0.0`. Dodate su dve
    zaštite: ako svež opis ne stigne, obaveštenje uzima zadnji zapamćeni
    (`SkladisteAzuriranja.zadnjaNapomena`), a traka na dnu, kada stavki nema,
    piše „Detalji su u Podešavanjima → Ažuriranja“ umesto praznog reda;
  - nova razvojna zastavica `--test-obavestenje` proveri GitHub, ispiše
    „šta je novo“ i pošalje obaveštenje bez otvaranja prozora (kao
    `--dozvole`, `--test-whisper` i `--slika`).
  Provereno: `bash app/build.sh`, `--test-obavestenje` (najnovija 1.0.0, 6
  stavki), `node --check`, `npm test` (11/11), `--slika` je ponovo nacrtao
  snimke (u podnožju piše 1.0.1) i `docs/*.png` su zamenjeni. Verzija je
  `1.0.1` (17), `package.json` `1.0.1`; aplikacija je instalirana u
  `/Applications/Diktator.app`. Korisnik je potvrdio da sve tri popravke rade,
  pa je objavljen release `v1.0.1` sa `Diktator-1.0.1-macOS-arm64.zip`
  (2.851.512 bajtova, SHA-256
  `ae9bec7bd840ee1a1b9cdc28a3bfce1eccf878d70c1c744d2260463108f47b6e`);
  paket napravljen sa `ditto -c -k --norsrc --noextattr --keepParent` i
  proveren posle raspakivanja (`codesign --verify --deep --strict`, verzija
  1.0.1/17, bez `__MACOSX`). `--test-obavestenje` protiv stvarnog izdanja
  čita 3 stavke iz opisa; tag `v1.0.1` je na `17f08b4`.
- **29.10.2026. (brzina strana)** — korisnik je prijavio da prebacivanje
  strana „deluje sporo“, pa je prvo izmereno, a onda optimizovano. Odluke:
  - nova razvojna zastavica `--test-brzina`: aplikacija se pokrene normalno,
    pa posle 2,5 s izmeri građenje svake strane (odvojen `NSHostingView`) i
    stvarni prelaz u pravom prozoru, i izađe. Meri se **najduži blok glavne
    niti** u fiksnom prozoru od 400 ms — to je ono što se oseti kao zastoj.
  - dve zamke pri merenju: (1) petlja koja izađe posle tri kratka prolaza
    propušta odloženo crtanje i pripisuje ga sledećoj izmeri — tako je nastalo
    lažnih „stalnih 90 ms“; (2) prozor van ekrana ne raspoređuje sadržaj i daje
    lažnu nulu, pa se meri samo pravi, vidljivi prozor. Zato `probni` prozori i
    prekidači (`DIKTATOR_BEZ_NAV` i sl.) više nisu u kodu.
  - izmereno pre optimizacija (medijane, 46 prepisa / 16 zapisa): građenje
    Istorija 70–74 ms, Podešavanja 76–97 ms, ostale 8–15 ms; blok pri prelazu
    Pregled 117, Istorija 161–224, Statistika 128–137, Podešavanja 213–215,
    Pomoć 100 ms, prazan hod 0,5 ms.
  - optimizacije: `LazyVStack` umesto `VStack` u tabeli Istorije i u
    Podešavanjima (grade se samo vidljive sekcije); `dnevnaAktivnost` sabira u
    jednom prolazu kroz zapise umesto `isDate(inSameDayAs:)` za svaki dan;
    `Statistika.broj` grupiše hiljade bez `NumberFormatter`-a (pravio se pri
    svakom broju); `Putanje.podrska` i `Putanje.modeli` su sada `static let`,
    pa `PonudaModela.preuzet` više ne radi `mkdir`/`chmod` pri svakom crtanju.
  - izmereno posle: građenje Istorija 70 → 23 ms, Podešavanja 76 → 49 ms
    (prvi put 117–167 → 69–90 ms); blok pri prelazu Pregled 117 → 91, Istorija
    218 → 88, Statistika 133 → 112, Podešavanja 214 → 129, Pomoć 100 → 87 ms.
  - probano i odbačeno: držanje svih strana u `ZStack`-u sa `opacity` (prelaz
    jeftiniji, ali svaka promena stanja košta 40 ms jer svih pet strana prati
    `AppStanje` — loše za snimanje); `.drawingGroup()` (kvari polja za unos, a
    na tri strane je bilo sporije); providna podloga navigacije nije uzrok.
  - ostaje: preostalih ~90–130 ms je SwiftUI raspored i crtanje nove strane u
    prozoru 1120×780; dalje bi značilo smanjivati broj elemenata u stranama.
  Provereno: `node --check diktator.js lib/*.js`, `node diktator.js --help`,
  `npm test` (11/11), `bash app/build.sh`, `--dozvole`, `--test-brzina` (tri
  pokretanja, isti red veličina), `--slika` (svih pet strana se ispravno crta
  sa `LazyVStack`), `--test-whisper` (radi). Verzija je `1.0.2` (build 18),
  `package.json` `1.0.2`; instalirano u `/Applications/Diktator.app` (stara
  kopija u `Diktator.app.bak`). Korisnik je potvrdio da prebacivanje strana
  radi brže, pa je objavljen release `v1.0.2` sa
  `Diktator-1.0.2-macOS-arm64.zip` (2.864.627 bajtova, SHA-256
  `5adef30667da5936e7a7f36bd5ac85de3e41d5c9a8ed4adac0d1ba4a288476e1`);
  paket napravljen sa `ditto -c -k --norsrc --noextattr --keepParent` i
  proveren posle raspakivanja (`codesign --verify --deep --strict`, verzija
  1.0.2/18, bez `__MACOSX`), a `--test-obavestenje` protiv stvarnog izdanja
  čita svih 5 stavki iz opisa; tag `v1.0.2` je na `abd2860`.
- **07.11.2026. (ime repoa)** — javni repo je preimenovan sa `pitchi` na
  **`diktator-mac-os`**, a lokalni folder prati novo ime. Odluke:
  - menjane su **samo spoljne adrese**: `Azuriranja.repozitorij`, linkovi u
    Pomoći i Podešavanjima, demo izdanje za `--slika`, `README.md`,
    `app/README.md` i `SECURITY.md` (uključujući `cd diktator-mac-os`);
  - **identitet aplikacije nije diran**: `CFBundleIdentifier`
    (`com.cedomirovic.pitchi`), Keychain servis, ključ podešavanja
    `pitchi.podesavanja.v1`, potpis `Pichi Local Dev`, migracija
    Application Support foldera i `STARI_ID` u `instaliraj.sh` ostaju isti —
    zato dozvole, login item, istorija, rečnik i ključevi prežive izmenu;
  - stare instalacije zovu staru adresu, ali GitHub preusmerava
    (`api.github.com/repos/cedomirovic/pitchi/releases/latest` → 301 na novi
    repo), pa provera ažuriranja radi i bez nove verzije;
  - `git remote` je prebačen na novo ime, `gh repo set-default` više nije
    potreban jer remote nosi ime.
  Provereno: `node --check`, `node diktator.js --help`, `npm test` (11/11),
  `bash app/build.sh`, `--dozvole`, `--test-obavestenje` (sa novog repoa čita
  1.0.2, 5 stavki), `curl` na staru API adresu daje 301, a stari link paketa
  radi (200 posle preusmerenja). Verzija je `1.0.3` (build 19), `package.json`
  `1.0.3`; instalirano u `/Applications/Diktator.app` (stara u `.bak`), bundle
  ID i dalje `com.cedomirovic.pitchi`. Objavljen je release `v1.0.3` sa
  `Diktator-1.0.3-macOS-arm64.zip` (2.864.604 bajta, SHA-256
  `36390e77bf757ef57d48b8d3800377704839ba7038de8a11bb6f0b0291caaa9c`);
  paket proveren posle raspakivanja (`codesign --verify --deep --strict`,
  verzija 1.0.3/19, bez `__MACOSX`), a `--test-obavestenje` protiv novog
  izdanja čita 3 stavke. Tag `v1.0.3` je na `c9f7848`.
- **25.12.2026. (formatiranje teksta)** — dodat je lokalno formatiranje dugog
  diktata u pasuse i redove. Odluke:
  - novi `Formatiranje.swift`: `Formatiranje.uredi` deli dugačak pasus u
    pasuse od po 2–3 rečenice (najviše ~45 reči), uz prelom pre reči kao što
    su „Međutim“, „Zato“, „Na primer“ i „Na kraju“; kratak tekst (do 3
    rečenice i ~30 reči) se ne dira;
  - nabrajanje se prepoznaje po oznakama „prvo, drugo, treće…“, „kao prvo…“,
    engleskim „first, second, third…“ i pretvara u po jednu stavku u novom
    redu; radi i za nabrajanje u jednom dahu posle dvotačke ili zapete, uz
    uslov da postoji pravi uvod (dvotačka, kraj rečenice ili početak teksta),
    da običan spisak reči „prvo, drugo, treće mesto“ ne bi bio pogrešno
    prelomljen; postojeće crtice/brojevi iz doterivanja se čuvaju;
  - `Tekst.ocisti` i dalje spaja whisper segmente u jedan red; formatiranje
    ide posle njega i ponovo posle uspešnog doterivanja (da se sačuva i ono
    što LLM sam razlomi); `Doterivac` dobija `formatiraj` i uputstvo servisu
    da dugačak tekst razlomi u pasuse i sačuva nabrajanje;
  - `Podesavanja.formatiranje` je uključeno po defaultu; i stara podešavanja
    bez tog polja se dekodiraju kao `true`, da bi formatiranje radilo odmah;
    prekidač „Formatiranje teksta“ je u Podešavanjima → Ponašanje aplikacije;
  - dodat je `--test-formatiranje` (22 provere: kratak tekst, skraćenice,
    pasusi, prelazak, nabrajanja na srpskom i engleskom, idempotentnost,
    stara podešavanja i dr.);
  - README, Pomoć i broj pitanja su ažurirani, a `docs/*.png` su ponovo
    nacrtani kroz `--slika` (lažno izdanje je sada `1.2.0`).
  Provereno: `node --check diktator.js lib/*.js`, `node diktator.js --help`,
  `npm test` (11/11), `bash app/build.sh`, `--test-formatiranje` (22/22),
  `--dozvole`. Verzija je `1.1.0` (build 20), `package.json` `1.1.0`;
  aplikacija je instalirana u `/Applications/Diktator.app` (stara u `.bak`).
  Release još nije objavljen — čeka se proba uživo.
- **25.12.2026. (ispravka teksta i učenje rečnika)** — dodat je dijalog za
  ručnu ispravku prepisa i pamćenje ispravljenih pojmova u rečnik, po uzoru na
  iOS „Dodaj u rečnik“. Odluke:
  - novi `Ispravka.swift` čuva tokenizer sa tačkom, plusom, crtom i donjom
    crtom (`whisper.cpp`, `Node.js`, `C++`, `e-mail`); `Ispravka.predlozi`
    prvo predlaže promene (nove reči, drugačije veliko slovo i drugačiji
    dijakritik), pa imena i pojmove sa velikim slovom iz teksta kao na iOS-u
    (preporučeni samo van početka rečenice); česte srpske i engleske
    funkcijske reči se preskaču, pojmovi koji su već u rečniku se ne
    prikazuju, a lista je ograničena na 40 predloga;
  - `Recnik.dodaj` dodaje pojmove bez duplikata (bez obzira na velika i mala
    slova), čuva postojeći oblik zapisa (zarez ili novi red) i vraća listu
    stvarno dodatih pojmova;
  - `PogledIspravke.swift` je sheet 720×620: `TextEditor` sa tekstom, čipovi
    za predloge (ispravke iz izmene se same unapred označe čim se pojave, a
    korisnik može da ih isključi; imena iz teksta se dodaju klikom), ručni
    unos pojmova odvojenih zarezom ili novim redom, „Otkaži“ i „Sačuvaj“
    (onemogućen za prazan tekst); `ZahtevIspravke` bira zapis i da li menja
    „Poslednji prepis“;
  - dugme **Ispravi** je u kartici „Poslednji prepis“ u Pregledu, a u Istoriji
    su stavke **Ispravi…** u meniju zapisa i u kontekstnom meniju;
  - `AppStanje.poslednjiZapisID` prati zapis u istoriji koji odgovara
    poslednjem tekstu (briše se sa zapisom ili celom istorijom);
    `AppStanje.sacuvajIspravku` upisuje izmenjeni tekst u poslednji tekst
    i/ili istoriju, čuva pojmove preko `Recnik.dodaj` i `Recnik.sacuvaj` i
    prikazuje poruku šta je sačuvano, odnosno koji su pojmovi dodati u rečnik;
  - dodat je `--test-ispravka` (20 provera čistih funkcija) i razvojna
    provera `DIKTATOR_SLIKA_ISPRAVKA=1` koja kroz `--slika` crta dijalog sa
    izmenjenim tekstom u `/tmp/diktator-ispravka.png`; lažno izdanje za
    `--slika` je sada `1.3.0` („Ispravka teksta i učenje rečnika“);
  - README, Pomoć (novo pitanje o ispravci i rečniku) i `docs/*.png` su
    ažurirani; dodat je i snimak `docs/ispravka.png`.
  Provereno: `node --check diktator.js lib/*.js`, `node diktator.js --help`,
  `npm test` (11/11), `bash app/build.sh` (10 postojećih upozorenja),
  `--test-ispravka` (20/20), `--test-formatiranje` (22/22), `--dozvole`,
  `--slika` sa oba hook-a (svih pet tabova i dijalog ispravke). Verzija je
  `1.2.0` (build 21), `package.json` `1.2.0`; aplikacija je instalirana u
  `/Applications/Diktator.app` (stara u `.bak`). Release još nije objavljen —
  čeka se proba uživo.
- **25.12.2026. (Intel podrška, univerzalni paket, izdanje 1.2.0)** — pregledan
  je i prihvaćen PR #1 autora `a-zujkovic` („Podrška za Intel Mac (x86_64)“,
  merge `38f1f97`), pa su lokalna dva commita (formatiranje i ispravka)
  prebačena rebase-om iznad njega. Odluke:
  - PR je ispravan: `Prepisivac.swift` na x86_64 isključuje `use_gpu` i
    `flash_attn` (Metal na Intel Iris grafici daje pogrešan jezik/prazan
    tekst), a na arm64 ostaje Metal + flash attention; skripte već imaju
    `DIKTATOR_ARCH`. Autor je probao na Intel MacBook Pro 2020 (macOS 14.8).
  - `pripremi-whisper.sh` sada podržava `arm64`, `x86_64` i `universal`.
    Univerzalni build gradi whisper.cpp odvojeno po arhitekturi pa spaja
    šest statičkih biblioteka sa `lipo`. Za x86_64 je `GGML_NATIVE=OFF` uz
    SSE4.2/F16C/FMA/BMI2/AVX/AVX2: `-march=native` je pri cross-buildu pucao
    („unknown target CPU 'apple-m3'“), a zajednički CMake build za obe
    arhitekture pada na generički CPU (sporije).
  - `build.sh` za `universal` kompajlira Swift dva puta (arm64 i x86_64) i
    spaja izvršni fajl sa `lipo`; pre builda proverava da vendor biblioteke
    imaju traženu arhitekturu. Podrazumevano se i dalje gradi za arhitekturu
    Maca (`uname -m`).
  - README, `app/README.md`, Pomoć („macOS 13+, Apple Silicon i Intel“) i
    lažno izdanje za `--slika` (univerzalni asset) su ažurirani; `docs/*.png`
    su ponovo nacrtani.
  Provereno: `node --check`, `node diktator.js --help`, `npm test` (11/11),
  `bash app/build.sh` (arm64) i `DIKTATOR_ARCH=universal bash app/build.sh`
  (`lipo -info` daje `x86_64 arm64`), `--test-formatiranje` (22/22) i
  `--test-ispravka` (20/20) i na arm64 i preko `arch -x86_64` (Rosetta),
  `--dozvole`, `--slika`; x86_64 `--test-whisper` kroz Rosettu je prošao
  (CPU putanja bez Metal-a, sporije). Paket je proveren posle raspakivanja
  (`codesign --verify --deep --strict`, verzija 1.2.0/21, bez `__MACOSX`).
  Objavljen je release `v1.2.0` sa univerzalnim paketom
  `Diktator-1.2.0-macOS-universal.zip` (5.953.279 bajtova, SHA-256
  `c717d3e3f8e2adcfb184510a2f66afcc8a6d57965062bb905935df27145e66f8`);
  tag `v1.2.0` je na `4338102`, `main` je push-ovan. Univerzalna verzija je
  instalirana u `/Applications/Diktator.app` (stara u `.bak`).
- Sledeći korak: probati ispravku uživo (izmena u „Poslednjem prepisu“ i u
  Istoriji, dodavanje predloženih i ručnih pojmova, upis u `recnik.txt`),
  probati formatiranje na živom diktatu (dug pasus i nabrajanje), probati
  univerzalni paket na pravom Intel Macu (mikrofon, `Fn`, lepljenje), probni
  diktat sa stvarnim Gemini API ključem (ili drugim izabranim servisom),
  fizički probati `Fn + Space` i desni modifikator na tastaturi koja ga ima,
  po potrebi brisanje modela koje korisnik ne želi (Tiny/Base/Small, ~713 MB)
  i eventualni prelazak `diktator` repoa na ovu aplikaciju.
