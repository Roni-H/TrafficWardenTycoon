# Traffic Warden Tycoon – pelisuunnitelma

> Luonnos. Tämä on lähtöpiste, ei laki: muokatkaa vapaasti ja pyytäkää Claudea päivittämään.
> Kohdat "Päätettävää" lopussa kannattaa käydä läpi yhdessä ennen isoja rakennuspäätöksiä.

## Idea yhdellä lauseella

Aloitat vasta-alkavana parkkivalvojana, sakotat väärin pysäköityjä autoja ja kasvatat
sakkorahoilla valvontaimperiumin: parempia varusteita, apulaisia, kameroita ja uusia kaupunginosia.

## Pelaajan fantasia

"Olen kaupungin pelätyin (ja rikkain) parkkivalvoja." Hauska, kevyt sävy: ylimielinen
kuljettaja huutaa, viitta heiluu, sakkolappu paukahtaa tuulilasiin.

## Ydinsilmukka (30 sekuntia)

1. Näe laittomasti pysäköity auto (merkki + nimi, esim. "Blocking a hydrant")
2. Juokse sen luo, pidä **E** pohjassa → sakko
3. Saat rahaa, auto katoaa, uusi ilmestyy
4. Osta päivitys → liiku/ansaitse nopeammin → toista

## Pidemmän aikavälin silmukka (tycoon-osuus)

- **Warden HQ** – pelaajan oma tontti, jonne ostetaan rakennuksia napeilla (perinteinen tycoon-tyyli):
  sakkokone, kahvila (buffit), autojen hinausasema, valvomo
- **Passiivinen tulo**: valvontakamerat ja palkatut apulaisvalvojat (NPC) sakottavat automaattisesti
- **Kaupunginosat** avautuvat rahalla/tasolla: Downtown → Satama → Ostoskeskus → Stadion
- **Ylennys (rebirth)**: Rookie → Officer → Sergeant → Chief (`Config.Rebirth`, RebirthService).
  Vaatii tason 50 ja rahaa: Officer $250 000, Sergeant $750 000, Chief $2 000 000 (summa menee
  ylennyksessä). Nollaa rahan, tason/XP:n, gear-päivitykset ja yrityksen (vain City Center auki,
  ei työntekijöitä/ajoneuvoja; nimi, logo ja asetukset jäävät). Toimisto, kosmetiikka ja partioautot,
  Robux-ostot, saavutukset, parkour ja koodit jäävät. Pysyvä rahakerroin x1,5 / x2 / x3 kaikkeen
  sakko- ja työntekijätuloon, passien ja boostien päälle. Chief on viimeinen arvo.

## Sakkotyypit (nyt Config.luau:ssa)

| Tyyppi | Palkkio | Yleisyys |
| --- | --- | --- |
| Expired meter | $40 | yleinen |
| No parking zone | $60 | melko yleinen |
| Double parked | $90 | harvinaisempi |
| Blocking a hydrant | $135 | harvinainen |
| Disabled bay | $225 | erittäin harvinainen |

(Kaikki pohjapalkkiot nostettiin 1,5-kertaisiksi marraskuussa 2026; täysi lista Config.luau:ssa.)

## Autojen harvinaisuus (Shared/Rarity.luau)

Puolet autoista on parempia kuin Basic, jotta harvinaisia löytyy usein (dopamiini). "1 in N" =
tämä tai harvinaisempi: Common 1/2, Rare 1/6, Ultra Rare 1/20, Legendary 1/75, Exotic 1/300,
Impossible 1/1 200, Mythic 1/5 000 … Infinity 1/10M. Palkkiokertoimet kasvavat maltillisesti
(Rare x2, Legendary x6, Impossible x25, Mythic x50), joten keskimäärin auto maksaa ~1,4x Basicin.
Koko serverille ilmoitetaan vain Impossible ja harvinaisemmat. Rarity paljastetaan vain oikean
päätöksen jälkeen.

## Toimisto (HQ Park, 6 tonttia)

- Rakennus on pieni ja kasvaa ylöspäin: enintään **3 kerrosta** (2. tasolla 12, 3. tasolla 25),
  jokainen kerros sisustettava. Kerrosten välillä U-portaat takaseinällä (kävellään).
- Tontin etuosa on **piha** (HQCatalog.Yard), johon pelaaja rakentaa pihaesineitä (suihkulähde,
  puut, penkit, nimikyltti …). Keskipolku ovelle pysyy vapaana.
- **Sivuovi** +X-seinässä vie suoraan parkkipaikan 8 garage bay -ruutuun.
- Tyylit: seinät, lattia, katto, julkisivu, pihan pohja ja brändiväri.
- Rakennustila: välilehdet (Työ, Koneet, Huonekalut, Koristeet, Piha, Tyyli), 3D-esikatselut,
  kerrosvalitsin, zoom ja WASD. Matot ja nurmet ovat "Flat": huonekalut voivat olla päällä.
- Vanha HQ-kortteli (1260, -1450) on nyt **Food Truck Plaza**.

Ideoita lisää: ylinopeus (tutkapistooli), rikkinäinen valo, VIP-auto (iso palkkio, kuljettaja
kiihtyy pois jos et ehdi), "rush hour" -tapahtuma (kaksinkertaisesti autoja).

## Partioauto (ajettava)

- Oma auto kutsutaan puhelimesta/napista (GearService). Kori rakennetaan osista
  (`Server/CarBuilder`): tavallinen partioauto (valkoinen, sininen raita, "PARKING WARDEN"),
  superautot matalalla Sport-korilla. Varustetaso (Kit 1–5) tuo kattokyltin, majakat,
  puskurin, raidat ja alavalot; maalit, vanteet ja hehkut ovat kosmetiikkaa.
- 4 paikkaa: omistaja ajaa (F), muut nousevat kyytiin (G). Ulos F:llä tai hypyllä, oven viereen.
- GTA-tyylinen arcade-ajo: hyvä pito, nopeuden mukaan kapeneva ohjaus, käsijarrulla
  (välilyönti) saa perän luistamaan. Huippunopeus ja kiihtyvyys tulevat auton tasosta
  (Gear.Cars MaxSpeed / Torque), muut säädöt `Config.Vehicle`issa.
- Myöhemmin: superautoille omat 3D-mallit samaan rigiin (kori + 4 pyörää + ratti), omilla
  nimillä (ei oikeita merkkejä eikä toisen pelin autolistaa).

## Päivitykset (nyt koodissa)

| Päivitys | Vaikutus | Max-taso |
| --- | --- | --- |
| Comfy Sneakers | +2 kävelynopeus / taso | 10 |
| Better Pen | +10 % raha / sakko / taso | 20 |

Lisää: sakkoblokki (nopeampi sakotus), laajempi kantama, polkupyörä/skootteri, sarvi, apulaiset.

## Monetisointi (Kauppa-ikkuna, `Shared/Monetization.luau`)

Yksi pitkä vieritys, välilehdet hyppäävät osioon. Kaikki hinnat ja id:t ovat `Monetization.luau`:ssa;
kun id on 0, Studio antaa tuotteen ilmaiseksi testiin.

- **Suositut paketit**: Pro Pack (2 h tuloja + 1 h 2x raha), Ultra Pack (6 h tuloja + 3 h 2x raha +
  eksklusiivinen Ultra GT), Promotion Pack (1 h tuloja + 2 h 2x raha + 2 tasoa)
- **Game passit**: 2x Money Forever (myös henkilöstön sakot ja offline-tulot), VIP (VIP Viper GT,
  +20 % tulot, +25 % onni, kultainen VIP-chattitagi), 2x Walk Speed, Lucky Warden (harvinaiset autot
  ~2x useammin), Chief's Office (4 pikatehtävää, ohitus 30 s välein), Night Shift Crew (offline 100 %
  8 h), Style Studio Pro (kosmetiikka)
- **Boostit** (peliajassa): 2x raha 5 min – 1 päivä, 2x juoksu, 2x henkilöstö, 2x XP, Patrol- ja
  Tycoon-boostipaketit
- **Koko serverille**: Payday (2x raha kaikille), Money Rain (tuloja kaikille)
- **Oikotiet**: legendaarinen auto, +1 / +4 tasoa
- **Rahapaketit**: 30 min – 12 h tuloja (summa kasvaa tason ja henkilöstön mukana) + ilmainen 30 s
  tuloja 15 min välein
- Ei pay-to-win -fiilistä: ostettava asia nopeuttaa, ei estä pelaamasta ilmaiseksi

## Tekninen suunta

- Palvelin päättää kaiken (raha, sakot, päivitykset); client vain näyttää ja pyytää
- Kartta tehdään Studiossa paloina (`map/*.rbxm`); autopaikat merkitään tagilla `ViolationSpot`
- Kaikki balansointiluvut `src/shared/Config.luau`:ssa

## Päätettävää (täyttäkää yhdessä)

- [ ] Tycoon-tontti per pelaaja vai yhteinen kaupunki kaikille?
- [ ] Taidetyyli: lowpoly, cartoon, realistinen?
- [ ] Moninpeli-fiilis: yhteistyö (yhteinen tavoite) vai kilpailu (leaderboard)?
- [ ] Miten rankaisemme? (esim. jos sakotat väärin / auton omistaja huutaa)
- [ ] Pelin lopullinen nimi, ikoni ja kuvaus Robloxia varten
- [ ] Kohderyhmä-ikä (vaikuttaa sävyyn ja monetisointiin)
