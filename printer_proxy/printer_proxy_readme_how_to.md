# printer_proxy – web tlačiarne, ktorý sa v Edge/Chrome neotvorí

Malý lokálny proxy v Pythone. Prehliadač sa pripojí na `localhost`, proxy sa s tlačiarňou
dohodne cez TLS 1.2. Slúži na to, aby si sa dostal do webového rozhrania tlačiarne a opravil
príčinu, najčastejšie aktualizáciou firmvéru a zapnutím TLS 1.3. Nie je to trvalé riešenie.

## Kedy to pomôže

Edge alebo Chrome hlási na `https://<IP tlačiarne>` chybu
**ERR_SSL_PROTOCOL_ERROR** (prípadne ERR_SSL_VERSION_OR_CIPHER_MISMATCH). Prakticky overené
na Xerox VersaLink B405. Dve časté príčiny:

1. **Firmvér nezvládne veľký ClientHello.** Edge/Chrome posielajú od roku 2024 post-kvantový
   kľúč ML-KEM, s ktorým má úvodná správa TLS asi 1,5 KB. Starší firmvér odpovie alertom
   `decode_error`. V novom Edge sa to vypnúť nedá: flag aj politika `PostQuantumKeyAgreementEnabled`
   zmizli.
2. **Tlačiareň ponúka len staré šifry TLS_RSA_\*** (napr. AES256-SHA256 bez ECDHE). Tie Edge
   a Chrome už nepodporujú.

Na Xeroxe VersaLink obe veci opraví aktualizácia firmvéru (pre B405 aspoň xx.71.21) a zapnutie
**System → Security → SSL/TLS Settings → Enable TLS 1.3**. Proxy potrebuješ na to, aby si sa
k týmto nastaveniam dostal.

## Čo treba

- Python 3.8 alebo novší (bez ďalších balíkov)
- pre režim `--https`: openssl. Je súčasťou Git for Windows a skript ho tam nájde sám.
  Inak zadaj vlastný certifikát cez `--cert` a `--key`.
- sieťový prístup k tlačiarni (LAN alebo VPN)

## Použitie

**HTTPS režim (odporúčaný, funguje aj s prihlásením):**

```
python printer_proxy.py 192.168.1.50 --https
```

Otvor **https://localhost/**, odklikni varovanie o certifikáte („Rozšírené → Pokračovať“)
a prihlás sa ako admin.

Pri prvom spustení sa vedľa skriptu vytvorí `localhost_cert.pem` a `localhost_key.pem`
(self-signed pre localhost). Port 443 musí byť na PC voľný. Ak nie je, použi napr. `--port 8443`.
Pri tlačiarňach, ktoré pred prihlásením skočia na `https://<hostname>/` bez portu, však musí
proxy bežať na 443.

**HTTP režim (len prezeranie):**

```
python printer_proxy.py 192.168.1.50
```

Otvor **http://localhost:8444/**. Na Xeroxe s vynúteným SSL sa zobrazí úvodná stránka, ale
tlačidlo **Log In** presmeruje na `https://localhost` a prihlásenie zlyhá
(ERR_CONNECTION_REFUSED). Na prihlásenie použi HTTPS režim.

**Ukončenie:** Ctrl+C v okne, kde proxy beží.

## Voľby

| Voľba | Význam |
|---|---|
| `target` | IP alebo meno tlačiarne (povinné) |
| `--https` | proxy beží na HTTPS (predvolený port 443) |
| `--port N` | lokálny port (predvolene 443 pri `--https`, inak 8444) |
| `--target-port N` | HTTPS port tlačiarne (predvolene 443) |
| `--cert`, `--key` | vlastný certifikát a kľúč (PEM) namiesto vygenerovaného |

## Ako to funguje

- Proxy počúva len na `127.0.0.1`, z iných PC nie je dostupný.
- K tlačiarni sa pripája cez TLS 1.2 s povolenými aj starými šiframi TLS_RSA a **neoveruje
  jej certifikát**. Tlačiarne majú takmer vždy self-signed certifikát. Používaj to preto len
  v dôveryhodnej sieti.
- V odpovediach prepisuje absolútne odkazy `https://<tlačiareň>` na `localhost`, aby navigácia
  zostala v proxy.
- Časový limit k tlačiarni je 15 minút, takže cez proxy prejde aj nahratie firmvéru cez
  „Update with File Specified“. Celý súbor sa však najprv načíta do pamäte, a cez pomalú VPN
  je bezpečnejšie nahrávať firmvér z PC priamo v sieti tlačiarne.

## Postup opravy (Xerox VersaLink)

1. Spusti proxy v režime `--https`, otvor https://localhost/ a prihlás sa ako admin.
2. **System → Software Update → Check Now.** Ak hlási „Could not connect“, skontroluj
   **Connectivity → Ethernet**: bránu, **DNS** (staré DNS poskytovateľa nahraď interným DNS
   alebo routerom) a vypni „IPv6 Priority over IPv4“. Zmeny sa neuložia, kým je v rade úloha
   („A job is in progress“): v **Jobs** ju zmaž alebo doplň papier.
3. Po aktualizácii zapni **System → Security → SSL/TLS Settings → Enable TLS 1.3**.
4. Over, že `https://<IP tlačiarne>` ide v Edge priamo, a proxy ukonči.

## Diagnostika

- Alert **50 (decode_error)** na veľký ClientHello a OK na malý: príčina 1.
- `openssl s_client -connect <IP>:443 -tls1_2` vráti `Cipher is AES256-SHA256` (bez ECDHE):
  príčina 2.
- Edge net-log (`msedge --log-net-log=netlog.json`) ukáže pri príčine 1 chybu BoringSSL
  `error_reason 1050` (= 1000 + alert 50).
