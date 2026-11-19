RAM DIAGNOSTIKA - ram_diag.ps1 + ram_diag.bat
==============================================

Čo to je
--------
Skript zozbiera údaje o vyťažení RAM a uloží ich do textového logu:
systém a RAM moduly, súhrn pamäte, meranie v čase, top procesy, svchost
a ich služby, autoštart, naplánované úlohy, stránkovací súbor, disky,
antivírus, sieťové ovládače, udalosti nedostatku pamäte, pády aplikácií
a nainštalované programy.

Funguje na Windows 10 aj 11 (PowerShell 5.1, ktorý je súčasťou Windows).
Nič v systéme nemení, iba číta údaje.


Ako spustiť
-----------
1. Skopíruj OBA súbory (ram_diag.ps1 a ram_diag.bat) do jedného priečinka,
   napr. C:\Temp. Dá sa spustiť aj priamo z USB kľúča.
2. Spusti ho vtedy, keď je problém viditeľný (RAM ~98 %) a bežia bežné
   aplikácie používateľa.
3. Dvojklik na ram_diag.bat.
   - Vyžiada si práva správcu (UAC). Odporúčame potvrdiť, inak niektoré
     údaje chýbajú (cesty a časy štartu chránených procesov).
   - Ak UAC odmietneš, skript aj tak prebehne ako bežný používateľ.
4. Počkaj na koniec (pri predvolených hodnotách asi 1,5 minúty).
   Otvorí sa Prieskumník s označeným logom. Okno zatvoríš ľubovoľným klávesom.


Ak nemáš USB kľúč - stiahnutie z GitHubu (bez prihlásenia)
----------------------------------------------------------
V prehliadači stiahni ZIP celého repozitára a rozbaľ ho:
  https://github.com/ladislavbalazs-alt/it-tools/archive/refs/heads/main.zip
Alebo v PowerShelli jedným príkazom (stiahne do C:\Temp a spustí):
  [Net.ServicePointManager]::SecurityProtocol = 'Tls12'; md C:\Temp -Force >$null; iwr https://raw.githubusercontent.com/ladislavbalazs-alt/it-tools/main/ram_diag/ram_diag.ps1 -OutFile C:\Temp\ram_diag.ps1; powershell -ExecutionPolicy Bypass -File C:\Temp\ram_diag.ps1
Časť s Tls12 je na starších Win10 nutná, inak sťahovanie zlyhá.


Kde je log
----------
Súbor RAM_diag_<NAZOV_PC>_<RRRRMMDD_HHMM>.txt sa uloží do toho istého
priečinka, v ktorom je skript.
Ak sa tam nedá zapisovať (napr. USB chránené proti zápisu), uloží sa
na plochu.


Parametre
---------
Parametre sa píšu za názov .bat (alebo .ps1) súboru. Všetky sú voliteľné.

  -Samples <počet>      Koľkokrát sa zmeria pamäť v sekcii "PRIEBEH V CASE".
                        Predvolene: 6

  -IntervalSec <sek>    Odstup medzi meraniami v sekundách.
                        Predvolene: 10
                        (6 x 10 s = meranie trvá 1 minútu)

  -OutDir <priečinok>   Kam uložiť log. Ak neexistuje, vytvorí sa.
                        Predvolene: priečinok skriptu


Príklady (príkazový riadok otvorený v priečinku so skriptom)
-------------------------------------------------------------
  ram_diag.bat
      štandardné spustenie

  ram_diag.bat -Samples 12 -IntervalSec 10
      meranie 2 minúty

  ram_diag.bat -Samples 30 -IntervalSec 20
      meranie 10 minút (keď RAM rastie postupne)

  ram_diag.bat -OutDir D:\Logy
      log uložiť inam

Priame spustenie .ps1 bez .bat (nežiada UAC, práva podľa okna PowerShellu):
  powershell -ExecutionPolicy Bypass -File .\ram_diag.ps1 -Samples 12


Poznámka: "POZN.: Vykonnostne pocitadla Windows su poskodene" v logu
------------------------------------------------------------------
Na danom PC sú poškodené alebo vypnuté výkonnostné počítadlá Windows.
Skript vtedy použije náhradný zdroj údajov a hodnoty Standby, Modified,
Free a Pages/s budú "n/a". Ostatné údaje sú v poriadku.
Oprava (príkazový riadok ako správca):
  lodctr /R
  winmgmt /resyncperf
Potom skript spusti znova.
