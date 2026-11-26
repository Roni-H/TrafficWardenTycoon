# Traffic Warden Tycoon: toteutusmalli

Perustuu Studion nykyiseen sisältöön (24.11.2026). Kaikki on luettu edit-tilassa. Mitään ei ole muutettu eikä peliä ole ajettu Play-tilassa.

JOS OLET AI; ENNENKUN ALOITAT MITÄÄN TARKISTA MITÄ ON JO TEHTY ETTET RAKENNA PÄÄLLE.

## 1. Mitä on jo olemassa

| Osa | Tila | Mitä tehdään |
| --- | --- | --- |
| Puhelin (11 sovellusta) | Valmis. Skannaus, haku, kuvat, sakko ja tulostus menevät palvelimen tarkistuksen kautta | Pidetään, laajennetaan |
| Tietokone (9 osiota) | Valmis. Työntekijät, vuorot, alueet, ajoneuvot, valitukset, talous | Pidetään, lisätään Kauppa ja Toimisto |
| Raha | Yksi saldo: pelaajan Money on yrityksen saldo | Pidetään |
| Puhelin → yritys | Puhelimella kirjoitettu sakko kirjautuu jo tietokoneelle (`recordPlayerTicket`) | Pidetään, korjataan alue |
| Päivitykset | Palvelin valmis (Sneakers, Better Pen), mutta mikään käyttöliittymä ei kutsu ostoa | Kauppa tietokoneeseen |
| Kartta, minimap, reittipiste | Valmis | Lisätään alueiden rajat |
| Taso ja XP | Puuttuu kokonaan | Uusi |
| Rakennus ja muokkaus | Puuttuu. Tontti 90 × 110 studia, työpiste paikallaan | Uusi |
| Ajettava auto | Puuttuu (0 VehicleSeatiä). Yrityksen autot ovat vain dataa | Uusi |
| Vaatteet | Puuttuu | Uusi |

## 2. Ongelmat, jotka pitää korjata ensin

1. **Sakotettavat autot eivät ilmesty kaupunkiin.** `ViolationSpot`-tageja on 0, joten koodi käyttää varapaikkoja maailman origossa. Se on noin 1 900 studin päässä toimistosta ja noin 280 studia alempana.
2. **Kaupungin 266 autoa ovat koristeita.** Sakotettava auto on erillinen palikkamalli. Pelaaja ei voi tarkastaa yhtäkään näkemäänsä oikeaa autoa.
3. **Rojo voi tuhota työn.** Levyllä on vanha 12 tiedoston runko väliaikaisessa kansiossa ilman gitiä. Studiossa on yli 40 skriptiä. Projektitiedosto kytkee myös `Workspace.Map`-kansion tyhjään kansioon. Jos joku yhdistää Rojon, puhelin, tietokone ja koko kaupunki voivat kadota.
4. **Kolme eri kelloa.** Puhelin näyttää oikeaa aikaa, tietokone pelikelloa (vuorokausi = 12 min) ja valaistus seisoo klo 15:18. "Väärä kellonaika" -sakko ei voi toimia näin.
5. **Alueet eivät vastaa karttaa.** Tietokoneella on Kauppakeskus, Satama ja Lentokenttä. Kartassa on Downtown, MidA, MidB ja Outer. Alueen avaaminen vaikuttaa vain työntekijöihin, ja pelaajan sakko kirjautuu aina City Centeriin.
6. **Tallennus.** Studiossa API-oikeus on pois, joten testeissä mikään ei tallennu. Istuntolukko puuttuu.
7. **Mitat.** Oikeat autot ovat noin 19 studia pitkiä, palikka-auto 12. Tarkasta-etäisyys (12, mitataan auton keskeltä) ja puhelimen kameran kuvausetäisyys (17) ovat liian lyhyitä.
8. **Tasapaino.** Työntekijät arpovat sakkotyypit tasan eli keskimäärin noin $63. Pelaajan painotettu keskiarvo on noin $40. Maine vaikuttaa vain työntekijöiden tuloihin. Väärä rikkomusperuste ei maksa mitään, ja hakijalistan voi arpoa ilmaiseksi.
9. **Palvelin.** MaxPlayers on 60, mutta sakotettavia autoja on enintään 8 koko palvelimelle.
10. **Money on IntValue.** Se menee rikki noin 2,1 miljardin kohdalla.

## 3. Pelisilmukka

```
 AUTO KAUPUNGISSA ──Tarkasta──▶ PUHELIN ──sakko──▶ RAHA + XP
        ▲                                             │
        │ uudet alueet,                               ▼
        │ rikkomukset, autot                   TASO nousee → avaa
        │                                             │
 PARANNUKSET ◀──vaikutus── TOIMISTO ◀──osto── TIETOKONE
 (nopeus, kantama,         (koneet, työpisteet,   (kauppa, alueet,
  palkkio, vaatteet)        rakennuksen koko)      työntekijät)
```

- **Taso antaa luvan ostaa, raha ostaa.** Pelkkä raha ei ohita tasoa.
- **Rakennus on osa taloutta.** Työpisteiden määrä on työntekijöiden enimmäismäärä ja tallipaikat ajoneuvojen. Koneet antavat bonuksia vain, kun ne on sijoitettu toimistoon.

## 4. Miten osat keskustelevat

Kolme sääntöä:

1. **Palvelin omistaa totuuden.** Puhelin ja tietokone vain pyytävät ja näyttävät.
2. **Yksi tapahtuma, monta kuulijaa.** `TicketIssued` ja `LevelUp` lähetetään palvelimen sisäiseen `GameEvents`-väylään. Järjestelmät eivät kutsu toisiaan ristiin.
3. **Yksi paikka laskee vaikutukset.** `StatService` yhdistää päivitykset, koneet, vaatteet ja auton. Kaikki muut kysyvät siltä.

```
Puhelin   ─▶ TicketService ──▶ GameEvents ─▶ Economy      (raha)
                                          ─▶ Progression  (XP, taso)
                                          ─▶ Company      (kirjanpito, valitukset)
Tietokone ─▶ Company / Shop / HQ ─▶ Economy.spend ─▶ StatService laskee uudelleen
                          │
                          ▼
                    StateService ──StateUpdate──▶ HUD, puhelin, tietokone, 3D-toimisto
```

| Muutos | Puhelin | Tietokone | Maailma |
| --- | --- | --- | --- |
| Sakko | Historia, vuoro, tulostin | Sakot, talous, kaavio | Lappu tuulilasissa, auto poistuu |
| Taso nousee | Ilmoitus, uusi rikkomus listaan | Kaupan lukot aukeavat | HUD-palkki, rakennusoikeus |
| Päivitys | Kantama, kuvien määrä | Omistettu-merkintä | Kävelynopeus, auto, asu |
| Alue avataan | Valvonta-alue ja kartta | Alueet, työntekijät | Alueen autot tarkastettaviksi |
| Kone sijoitetaan | Bonus voimaan | Kapasiteetti kasvaa | Malli tontille |

Nyt tietokone hakee koko tilan 2 sekunnin välein ja puhelimen vuorotilasto on vain clientissä. Molemmat siirtyvät `StateUpdate`-viestiin, joka lähettää vain muuttuneet osat.

## 5. Autot ja rikkomukset

### Paikat
Työkalu lukee nykyiset 266 autoa ja tekee niistä `ViolationSpot`-paikat. Koristeautot poistetaan vasta, kun paikat on tarkistettu. Elävät autot käyttävät samoja malleja kuin kaupungissa nyt. Paikan attribuutit:

`AreaId`, `Zone` (Paid, Disc, Resident, Disabled, Loading, NoParking), `MaxMinutes`, `ActiveFrom`, `ActiveTo`, `BadPoses` (sallitut väärät asennot)

Paikan vieressä on oikea liikennemerkki, jonka teksti tulee samoista attribuuteista.

### Totuus lasketaan, ei arvota
`ParkingRules.evaluate(paikka, auto, kello)` palauttaa rikkomuksen tai ei mitään. Merkki, kojelaudan kiekko, puhelimen tiedot ja sakon hyväksyntä käyttävät samaa tulosta, joten ne eivät voi olla ristiriidassa.

| Toiveesi | Rikkomus | Mistä pelaaja näkee |
| --- | --- | --- |
| Ei parkkikiekkoa | `NoDisc` (uusi) | Kiekkopaikan merkki, kojelauta tyhjä |
| Väärä aika | `DiscExpired`, `WrongHours` (uudet) | Kiekon aika tai merkin kellonajat ja pelikello |
| Väärällä merkillä | `WrongPermit`, `LoadingZone` (uudet) | Merkki vaatii lupaa, puhelimen Luvat |
| Väärin parkkeerattu | `OutsideLines` (uusi), `Sidewalk`, `DoubleParked`, `Hydrant` | Auton asento maailmassa |
| Maksu | `Unpaid`, `ExpiredMeter` (on jo) | Puhelimen Maksut |
| Muut | `NoParking`, `DisabledBay` (on jo) | Merkki ja Luvat |

- Puhelin näyttää rekisteritiedot (maksu, lupa). Kiekko, merkki ja asento katsotaan itse autolta, jotta tarkastaminen on peliä eikä listan lukemista.
- **Aika jäädytetään tarkastuksessa.** Pelitunti on 30 s ja sakko kestää 30–60 s, joten ilman jäädytystä tilanne voisi muuttua kesken.
- Noin 40 % autoista on laillisia. Väärä peruste maksaa ja laskee mainetta.
- Autojen määrä: 12 + 6 per pelaaja, vain avatuilla alueilla. Pelaajaraja 12.

## 6. Taso ja avautuvat asiat

Oikea sakko noin 20 XP, vaikeammat enemmän. Laillisen auton oikea ohitus 5 XP. Työntekijän sakko 4 XP.
Seuraavaan tasoon tarvitaan `40 + 15 × taso` XP. Taso 10 on noin 50 sakkoa ja taso 50 noin 1 000 sakkoa. Luvut ovat lähtöarvoja testaukseen.

| Taso | Avautuu |
| --- | --- |
| 1 | Alue 1, maksu- ja kieltorikkomukset, nimi ja logo |
| 2 | Lenkkarit |
| 3 | Parkkikiekko |
| 4 | Parempi kynä |
| 5 | Partioauto 1 |
| 6 | Ensimmäinen työpiste ja työntekijä |
| 7 | Kellonaikarikkomukset |
| 8 | Virkapuku 1 |
| 9 | Seinä- ja lattiavärit |
| **10** | **Rakennus 2**, alue 2 |
| 11 | ANPR-kantama |
| 12 | Väärä lupa |
| 13 | Kamera (2 kuvaa riittää) |
| 14 | Kalustesarja 2 |
| 15 | Partioauto 2 |
| 16 | Tulostinkone |
| 17 | Virkapuku 2 |
| 18 | Lastauspaikat |
| 19 | Työntekijän yrityksen auto |
| **20** | **Rakennus 3**, alue 3 |
| 21–29 | Autotalli, viivojen yli pysäköinti, kahvihuone, palvelinkaappi, partioauto 3, esimies, virkapuku 3, rengaslukko, kalustesarja 3 |
| **30** | **Rakennus 4**, alue 4 |
| 31–39 | Hinausauto, valvontakamerat, koulutushuone, partioauto 4, VIP-autot, virkapuku 4, julkisivut, ruuhkatapahtuma, kalustesarja 4 |
| **40** | **Rakennus 5**, alue 5 |
| 41–49 | Valvomo, partioauto 5, päävalvoja, drooni, virkapuku 5, kattokyltti, lakiosasto, erikoistapahtuma, kalustesarja 5 |
| **50** | **Rakennus 6** (koko tontti), toinen kerros |

## 7. Toimistorakennus

Nykyinen tietokone pysyy paikallaan ja rakennus kasvaa sen ympärille. Takaseinä on kiinni kohdassa z = -1400.

| Taso | Koko (leveys × syvyys) | Työpisteet | Tallipaikat |
| --- | --- | --- | --- |
| 1 | 30 × 36 | 1 | 1 |
| 10 | 42 × 46 | 3 | 2 |
| 20 | 54 × 58 | 5 | 3 |
| 30 | 66 × 72 | 8 | 5 |
| 40 | 78 × 88 | 10 | 8 |
| 50 | 84 × 100, toinen kerros | 12 | 12 |

- **Pelaaja päättää:** pohjan malli (2–3 per taso), seinät, lattia, katto, julkisivu, kyltti sekä kaikkien kalusteiden ja koneiden paikat.
- **Rakennustila** avataan tietokoneen Toimisto-osiosta: 2 studin ruudukko, haamumalli, kierto, siirto, myynti.
- Palvelin tarkistaa omistuksen, tason, rajat ja päällekkäisyyden. Tallennetaan vain esineen tunnus, ruutu, kierto ja kerros.
- Laajennus ei koskaan siirrä tai poista sijoitettuja esineitä.
- Spawn siirtyy tontin eteen jalkakäytävälle, koska nykyinen paikka jää myöhemmin seinien sisään.

**Moninpeli:** kaikki käyttävät samaa tonttia, ja jokainen näkee oman rakennuksensa. Palvelin omistaa datan ja client piirtää mallin. Vaihtoehto on usea erillinen tontti, mutta se vaatii kartan muokkausta ja pienemmän pelaajarajan.

## 8. Mitä rahalla saa

| Ryhmä | Vaikutus |
| --- | --- |
| Varusteet | Kävelynopeus, palkkio, ANPR-kantama, kuvien määrä |
| Koneet toimistossa | Työntekijöiden teho, virheiden määrä, kapasiteetti |
| Partioautot 1–5 | Huippunopeus ja kiihtyvyys. Runkona `Var_Medium_Warden` |
| Virkapuvut 1–5 | Ulkoasu ja pieni XP- tai mainebonus |
| Alueet | Enemmän autoja, parempi kerroin, uusia rikkomuksia |
| Työntekijät | Passiivinen tulo (on jo), myöhemmin näkyvät NPC-valvojat |

Kaikki ostot kulkevat tietokoneen `CompanyAction`-reittiä, joten ne näkyvät talouden kirjanpidossa. Vanha `PurchaseUpgrade` poistuu.

## 9. Moduulit

**Uudet palvelimella:** `GameEvents`, `StateService`, `ClockService`, `StatService`, `ProgressionService`, `ShopService`, `HQService`, `PatrolCarService`, `UniformService`

**Muuttuvat:** `ViolationService` jaetaan kahdeksi (`CarService` autoille, `TicketService` puhelimelle). `CompanyService` saa tasolukot, kapasiteetin toimistosta ja oikeat alueet. `UpgradeService` sulautuu `ShopService`en. `DataService` saa istuntolukon ja version 2.

**Jaetut:** `ParkingRules`, `Progression`, `HQCatalog`, `ShopCatalog`

**Client:** `ClientState`, `BuildController`, `HQRenderer`, HUDin tasopalkki. Puhelimeen liikennemerkin tarkistus ja Vuoro palvelimelta. Tietokoneeseen Kauppa ja Toimisto.

**Tallennus v2:** `Level`, `XP`, `Stats`, `Owned`, `Equipped`, `HQ { Stage, Layout, Style, Items }` ja nykyiset kentät. Vanhat tallennukset muunnetaan.

## 10. Toteutusjärjestys

Jokainen vaihe testataan Play-tilassa ennen seuraavaa.

| Vaihe | Sisältö | Valmis, kun |
| --- | --- | --- |
| 0 Turva (VALMIS) | Varmuuskopio, Studion skriptit pysyvään kansioon ja gitiin, Map pois Rojosta, API-oikeus Studioon | Rojo yhdistyy ilman yhtään poistoa, raha säilyy uudelleen liittymisessä |
| 1 Runko (VALMIS) | GameEvents, StateService, ClockService, StatService, tallennus v2 | Puhelin, tietokone ja valaistus näyttävät samaa aikaa, sakko näkyy kaikkialla heti |
| 2 Autot (EI TEHTY) | Paikat, oikeat automallit, merkit, ParkingRules, uudet rikkomukset, alueet | Kaupungissa voi tarkastaa auton ja jokainen rikkomus on pääteltävissä |
| 3 Taso ja kauppa (Pohja valmis, vaatii parantelua)| XP, lukot, HUD, Kauppa tietokoneeseen | Sakko → XP → taso → osto → vaikutus toimii |
| 4 Toimisto (Pohja valmis, vaatii parantelua) | Rakennuksen tasot, rakennustila, koneet, kapasiteetti | Taso 10 suurentaa rakennusta ja sisustus säilyy |
| 5 Auto ja vaatteet (EI TEHTY) | Ajettava partioauto, asut | Nopeus muuttuu oston jälkeen, asu säilyy |
| 6 Elämä ja tasapaino (EI TEHTY) | NPC-valvojat, ilmoitukset, opastus, hinnat, mobiili | Uusi pelaaja pääsee tasolle 10 ilman ohjeita |
7 - PEli on singleplayer tycoon mutta myös multiplayer. Pelaajalla on mahdollisuus kutsua omalle tycoonille max 4 pelaaja(1+3).

## 11. Päätökset (oletus, ellet muuta)

1. **Tontti:** yhteinen paikka, jokainen näkee oman rakennuksensa.
3. **Alueet:** nykyisen kartan kaupunginosat. Satamaa, lentokenttää ja kauppakeskusta ei rakenneta nyt.
4. **Väärä sakko:** sakkomaksu ja maineen lasku, ei tason menetystä.
5. **Vaatteet:** paitojen ja housujen kuvat pitää ladata Robloxiin sinun tililläsi.
