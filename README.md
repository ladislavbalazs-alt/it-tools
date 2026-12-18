# it-tools

Diagnostické a správcovské skripty pre Windows PC (Windows 10/11, PowerShell 5.1).
Všetko je všeobecné – žiadne interné údaje, heslá ani adresy.

| Priečinok | Popis |
|---|---|
| [ram_diag](ram_diag/) | Diagnostika vyťaženia RAM → textový log (procesy, služby, pooly, stránkovací súbor, udalosti). Návod: [readme.txt](ram_diag/readme.txt) |
| [printer_proxy](printer_proxy/) | Lokálny proxy na web tlačiarne, ktorý Edge/Chrome neotvorí (ERR_SSL_PROTOCOL_ERROR – starý firmvér, veľký ClientHello s ML-KEM, staré TLS_RSA šifry). Python. Návod: [printer_proxy_readme_how_to.md](printer_proxy/printer_proxy_readme_how_to.md) |

## Ako dostať skripty na PC bez USB kľúča

**Celý repozitár ako ZIP (prehliadač):**
<https://github.com/ladislavbalazs-alt/it-tools/archive/refs/heads/main.zip>
Rozbaľ, otvor potrebný priečinok a spusti jeho `.bat`.

**Jeden skript z PowerShellu (bez prihlásenia):**

```powershell
[Net.ServicePointManager]::SecurityProtocol = 'Tls12'; md C:\Temp -Force >$null; iwr https://raw.githubusercontent.com/ladislavbalazs-alt/it-tools/main/ram_diag/ram_diag.ps1 -OutFile C:\Temp\ram_diag.ps1; powershell -ExecutionPolicy Bypass -File C:\Temp\ram_diag.ps1
```

Časť `Tls12` je na starších Win10 nutná. Bez nej PowerShell 5.1 skúsi TLS 1.0
a sťahovanie z GitHubu zlyhá.

**Celý repozitár z PowerShellu do C:\Temp\it-tools:**

```powershell
[Net.ServicePointManager]::SecurityProtocol = 'Tls12'; md C:\Temp -Force >$null; iwr https://github.com/ladislavbalazs-alt/it-tools/archive/refs/heads/main.zip -OutFile C:\Temp\it-tools.zip; Expand-Archive C:\Temp\it-tools.zip C:\Temp -Force; Rename-Item C:\Temp\it-tools-main it-tools -ErrorAction SilentlyContinue; explorer C:\Temp\it-tools
```
