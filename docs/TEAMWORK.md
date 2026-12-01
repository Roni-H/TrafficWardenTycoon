# Tiimityö: asennus ja työtapa

Kaksi ihmistä, yksi peli. Ideana: **koodi on tiedostoina gitissä**, Rojo vie sen Studioon, ja
kumpikin käyttää omaa Claude Codea samassa repossa.

```
        GitHub (yhteinen repo)
         ▲ push/pull    ▲ push/pull
   Sinä (Claude Code)   Kaveri (Claude Code)
         │ tiedostot         │ tiedostot
      Rojo ──► Studio     Rojo ──► Studio     (kummallakin oma Studio-ikkuna)
```

## 1. Kertaluontoinen asennus (kummallekin)

Tarvitset: Roblox Studio, Git, Claude Code (Claude-sovellus) ja Rojo.

**Rojo** (palvelin, joka synkkaa tiedostot Studioon). Helpoin tapa on työkalunhallinta Rokit:

1. Lataa Rokit: <https://github.com/rojo-rbx/rokit/releases> (tai pyydä Claudea asentamaan se)
2. Projektikansiossa:

```powershell
rokit add rojo-rbx/rojo
```

```powershell
rokit install
```

3. Asenna Rojo-plugin Studioon:

```powershell
rojo plugin install
```

(Vaihtoehto: Rojo-plugin Roblox Creator Storesta tai VS Coden Rojo-laajennus.)

> Kun ensimmäinen on ajanut `rokit add`, tiedosto `rokit.toml` syntyy – commitoikaa se, niin
> kaverin tarvitsee vain ajaa `rokit install`.

**Studio:** Game Settings → Security → **Enable Studio Access to API Services** (jotta
tallennusta voi testata Studiossa).

## 2. Yhteinen repo (kerran)

Toinen teistä:

1. Luo GitHubissa **yksityinen** repo (esim. `traffic-warden-tycoon`)
2. Projektikansiossa:

```powershell
git init -b main
```

```powershell
git add .
```

```powershell
git commit -m "Initial project skeleton"
```

```powershell
git remote add origin https://github.com/KÄYTTÄJÄ/traffic-warden-tycoon.git
```

```powershell
git push -u origin main
```

3. GitHub → Settings → Collaborators → kutsu kaveri

Kaveri kloonaa repon omalle koneelleen (`git clone <repon-osoite>`) ja avaa kansion Claude
Codessa.

## 3. Päivittäinen työtapa

1. **`git pull`** – hae toisen työt
2. Luo oma haara: `git switch -c feature/upgrade-shop`
3. Käynnistä Rojo projektikansiossa: `rojo serve`
4. Studio: avaa yhteinen Team Create -peli → Rojo-plugin → **Connect**. Vain toinen teistä
   pitää Rojon yhdistettynä kerrallaan. Jos Rojo ehdottaa poistoja, **peru**.
5. Pyydä Claudea koodaamaan (se muokkaa `src/`-tiedostoja, Studio päivittyy livenä)
6. Play-testaa Studiossa, katso Output-ikkuna
7. Commit + push, avaa Pull Request (tai yhdistä `main`iin kun olette sopineet)
8. Ruksaa tehtävä `docs/ROADMAP.md`:ssä

Pienet commitit ja usein `main`iin = vähän konflikteja.

## 4. Säännöt joilla vältetään ongelmat

- **Skriptit vain tiedostoissa.** Älä muokkaa skriptejä Studion sisällä – Rojo ylikirjoittaa ne
  eivätkä ne päädy gitiin.
- **Eri tiedostot, eri ihmiset.** Sopikaa roadmapissa kuka tekee mitä. Palvelut/kontrollerit ovat
  omia tiedostojaan, joten rinnakkaistyö on helppoa.
- **Kartta ja mallit elävät Studiossa** (Team Create). Sopikaa kumpi muokkaa mitäkin aluetta.
- **Balansointi** (hinnat, palkkiot) vain `src/shared/Config.luau`:ssa; sitä muokataan usein,
  joten pitäkää muutokset pieninä ja pushatkaa nopeasti.
- **Helpoimmat säädöt** ovat `src/shared/GameSettings.luau`:ssa: rahan ja XP:n kertoimet,
  autojen määrä, työntekijöiden tulot, offline-tulot, kuljettajien todennäköisyydet,
  ponnahdusikkunoiden ajat ja aloitusraha, jokainen omalla rivillään selityksen kanssa.
  Tiedoston alussa on lista Studion testikoukuista (`DevLevel`, `DevGuideStep`,
  `DevOfflineHours` jne.). Config lukee arvot sieltä, joten niitä ei muokata kahteen paikkaan.
- Älä committaa `.rbxl`-tiedostoja tai avaimia.

## 5. Kartan teko (Studiossa)

Kartta ja rakennukset tehdään Studion työkaluilla (niitä ei voi kirjoittaa koodina järkevästi):

1. Rakenna alue Studiossa (Workspace-kansioon, vaikka Model nimeltä `Downtown`)
2. Merkitse autopaikat: lisää Part parkkiruutuun, **Tag Editor** (View → Tag Editor) →
   lisää tagi `ViolationSpot`. Auto ilmestyy Partin päälle, pituussuunta = Partin Z-akseli.
   Tee Partista läpinäkyvä ja `CanCollide = false`.
3. Tallenna Studiossa. Kartta elää vain Team Createssa, **Rojo ei koske siihen**.

Älä lisää `Workspace`-, `map`- tai `assets`-kansiota `default.project.json`-tiedostoon: tyhjä kansio
poistaisi kaupungin Studiosta.

## 6. Claude + Roblox Studio (valinnainen mutta kätevä)

Kun Studio on auki, Claude näkee Roblox Studio -työkalut: se voi lukea Output-konsolin, katsoa
pelipuuta, käynnistää/pysäyttää playtestin ja ottaa kuvakaappauksen. Käytä näitä
**tarkistamiseen** ("toimiiko tämä?"). Koodin muokkaus tehdään silti tiedostoihin (`src/`).

## 7. Hyviä aloituskehotteita Claudelle

- "Lue CLAUDE.md ja docs/ROADMAP.md. Tee Vaihe 1:n päivityskauppa-UI (client) joka käyttää `PurchaseUpgrade`-remotea."
- "Lisää uusi sakkotyyppi 'Speeding' Configiin ja ViolationServiceen."
- "Tee PlotService: jokaiselle pelaajalle oma tontti ja napit jotka ostavat rakennuksia."
- "Tarkista koodi bugien ja haavoittuvuuksien (huijauksen) varalta."

## 8. Jos jokin ei toimi

| Ongelma | Ratkaisu |
| --- | --- |
| Rojo-plugin ei yhdistä | Onko `rojo serve` käynnissä projektikansiossa? Portti 34872 vapaa? |
| `rojo build` valittaa `$path` | Kansio puuttuu – `src/shared`, `src/server` ja `src/client` pitää olla olemassa |
| "Failed to load data" Outputissa | Studiossa ei API-oikeutta tai ei julkaistu peliä. Peli toimii, mutta ei tallenna. |
| Autoja ei näy | Katso Output; Workspace.Violations-kansion pitäisi täyttyä. Oletuksena rengas Baseplaten päällä (Y = 0) |
| Git-konflikti `.rbxm`-tiedostossa | Valitse toisen versio (`git checkout --theirs <tiedosto>`) ja sopikaa kuka muokkaa |
