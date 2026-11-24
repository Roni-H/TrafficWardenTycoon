# Traffic Warden Tycoon

Roblox-tycoon, jossa pelaaja on parkkipirkko: sakota väärin pysäköidyt autot, ansaitse rahaa,
päivitä varusteet ja rakenna oma valvontaimperiumi.

Tämä repo on tehty niin, että kaksi ihmistä voi rakentaa peliä yhtä aikaa **Claude Codella**.
Koodi on tiedostoina (`src/`) ja se synkataan Roblox Studioon **Rojolla**; versionhallinta
hoituu **gitillä**.

## Mitä pohjassa jo toimii

- Pelaajadata (raha, sakot, päivitykset) tallentuu DataStoreen (`DataService`)
- Raha + sakkolaskuri leaderboardiin ja HUDiin (`EconomyService`, `HudController`)
- Laittomasti pysäköityjä autoja ilmestyy kartalle; pidä **E** auton vieressä → sakko → rahaa
  (`ViolationService`)
- Päivitykset: Comfy Sneakers (nopeus) ja Better Pen (enemmän rahaa) palvelinpuolella valmiina
  (`UpgradeService`) – kauppa-UI puuttuu vielä, katso roadmap

## Pika-aloitus

Täydelliset ohjeet: **[docs/TEAMWORK.md](docs/TEAMWORK.md)**. Tiivistettynä:

1. Asenna Rojo (`rokit add rojo-rbx/rojo`, sitten `rokit install`) ja Rojo-plugin Studioon (`rojo plugin install`)
2. Avaa Studiossa yhteinen Team Create -peli
3. Projektikansiossa: `rojo serve` → Studiossa Rojo-plugin → **Connect**
4. Paina Play ja kävele autojen luo

## Kansiot

| Kansio | Mitä | Studiossa |
| --- | --- | --- |
| `src/shared` | Config, tyypit, remotes, apufunktiot | `ReplicatedStorage.Shared` |
| `src/server` | Palvelimen logiikka (`Services/`) | `ServerScriptService.Server` |
| `src/client` | UI ja syötteet (`Controllers/`) | `StarterPlayerScripts.Client` |
| `reference` | Kopiot vain Studiossa olevista skripteistä | ei synkata |
| `backups` | `.rbxl`-varmuuskopiot (eivät mene gitiin) | ei synkata |
| `tools` | `export-place.mjs`: Studion skriptit tiedostoiksi | ei synkata |
| `docs` | Pelisuunnitelma, roadmap, tiimiohje | – |

## Dokumentit

- [docs/GAME_DESIGN.md](docs/GAME_DESIGN.md) – pelin idea ja mekaniikat (muokkaa vapaasti!)
- [docs/ROADMAP.md](docs/ROADMAP.md) – tehtävälista ja kuka tekee mitä
- [docs/TEAMWORK.md](docs/TEAMWORK.md) – asennus ja yhteistyötapa
- [CLAUDE.md](CLAUDE.md) – ohjeet joita Claude noudattaa tässä projektissa
