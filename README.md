# PythonLab Pilot 1.2.1 · Windows 11 x64

„PythonLab“ įdiegia ir kasdien atnaujina vartotojo CPython x64. **„Python Install Manager“ turi būti įdiegtas atskirai per „Intune“.** Trūkstant šios programos arba jos `pymanager.exe` pseudonimo, diegimas baigiasi kodu `1`. Paketas „Manager“ nediegia ir neatnaujina.

## Diegimas per „Intune“

1. Pirmiausia priskirk „Python Install Manager“ vartotojams ir patikrink, ar jų profiliuose veikia `pymanager list --only-managed`. „Microsoft Store app (new)“ priskirk atskirai. [Win32 priklausomybes](https://learn.microsoft.com/en-us/intune/app-management/deployment/add-win32#step-5-dependencies) galima nustatyti tik tarp Win32 programų.
2. Įkelk [PythonLab-Pilot.intunewin](Intune/PythonLab-Pilot.intunewin) kaip „Windows app (Win32)“. Pasirink **User**, „Windows 11 x64“ ir atskirai įkelk [Detect.ps1](Intune/Detect.ps1) kaip aptikimo skriptą. **Run as 32-bit on x64 → No**.
3. Pridėk [Require-Manager.ps1](Intune/Require-Manager.ps1) kaip papildomą „Requirements“ taisyklę. Vykdyk prisijungusio naudotojo teisėmis 64 bitų režimu. Sąlyga **Integer → Equals → 1**. Kai „Manager“ nėra, „PythonLab“ diegimo sąlyga netenkinama.
4. Naudok [šias komandas ir nustatymus](Intune/PythonLab-pilot.txt). Atnaujinant 1.2 pakeisk paketą, aptikimo skriptą ir pridėk naują diegimo sąlygą. Senesnėms versijoms taip pat pakeisk abi komandas. Sena užduotis bus atnaujinta tuo pačiu vardu.

**Diegimo komanda** taip pat tinka patikrai iš išskleisto ZIP aplanko įprastomis vartotojo teisėmis.

```powershell
powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File ".\Install.ps1"
```

**Pašalinimo komanda** išregistruoja vartotojo užduotį ir pašalina tik „PythonLab“ failus, įskaitant žurnalą ir laukiančius leidimus. Visos „Python“ versijos ir „Manager“ išlieka. Prieš pašalinimą išsisaugok reikalingus žurnalus.

```powershell
powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File ".\Uninstall.ps1"
```

Jei „Intune“ paleidžia 32 bitų procesą, abu skriptai persijungia į 64 bitų „Windows PowerShell“ per `Sysnative`. Parametras `Bypass` taikomas tik paleistam procesui. Sistemos politikos nekeičiamos. Įmonės grupės politikos ir programų vykdymo apribojimai lieka galioti.

## Kasdienė patikra

Diegimo metu ir kasdien 12 val. vietos laiku prisijungus vartotojui, „Manager“ pagal `default` parenka stabilią CPython x64 versiją. „PythonLab“ įdiegia trūkstamą šaką arba atnaujina jos pataisų versiją ir paleidžia interpretatorių su `ssl`, `sqlite3` ir `venv`. Nauja šaka gali pakeisti numatytąjį interpretatorių. Kitų šakų pataisos nėra automatiškai diegiamos.

Patikrai nelaukiant vidurdienio paleisk užduotį ir palauk naujo `LastRunTime` bei būsenos `Ready`.

```powershell
$name = 'PythonLab-Pilot-' + [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
Start-ScheduledTask -TaskName $name
```

```powershell
Get-ScheduledTask -TaskName $name | Select-Object State
Get-ScheduledTaskInfo -TaskName $name | Format-List LastRunTime,LastTaskResult,NextRunTime
Get-Content "$env:LOCALAPPDATA\PythonLabPilot\history.log" -Tail 15
pymanager list --only-managed
```

Sėkmę patvirtina kodas `0` ir naujas `SUCCESS` įrašas. Po klaidos išlieka ankstesnis `last-success.json`, todėl patikrink datą ir žurnalą. Aptikimas vertina paketo būseną. Jis nesijungia prie internetinio katalogo.

## Kas nutinka pašalinus „Manager“

Per suplanuotą patikrą „PythonLab“ ieško šio vartotojo „Manager“ paketo ir `pymanager.exe`. Jeigu abiejų nėra, po 10 sekundžių tikrina dar kartą. Patvirtinęs, kad jų vis dar nėra, išregistruoja savo užduotį ir pašalina tik šio vartotojo „PythonLab“ failus, įskaitant žurnalą ir laukiančius leidimus. „Python“ interpretatoriai, projektai ir kitų paskyrų užduotys paliekami. Paprastas `Update.ps1` paleidimas be `-Scheduled` šio veiksmo neatlieka.

Vien išjungtas pseudonimas, nesėkminga paketo užklausa arba interneto klaida pašalinimo nesukelia. Jeigu vartotojas neprisijungęs, užduotis galės veikti jam prisijungus. Jei „Manager“ lieka priskirtas kaip „Required“ arba yra automatiškai diegiama Win32 priklausomybė, „Intune“ gali jį grąžinti. Norėdamas nutraukti platinimą, pakeisk abiejų programų priskyrimus. Kai „Manager“ jau pašalintas, 1.2 ar senesniame kompiuteryje naudok seno paketo pašalinimo komandą, nes 1.2.1 be „Manager“ neįsidiegs.

## Pasirenkamas vienos senos versijos šalinimas

Pagal nutylėjimą ankstesnės šakos išlieka. **Pirmiausia patikrink, ar senos versijos nereikia projektams, virtualioms aplinkoms ar kitoms užduotims.** Procesų patikra negali nustatyti visų priklausomybių. Šalinimas neperkelia bibliotekų ar virtualių aplinkų.

Jei jau patikrinta naujesnė šaka ir nori leisti per kitą užduotį pašalinti, pavyzdžiui, būtent 3.14.11, paleisk iš 64 bitų „Windows PowerShell“ to paties vartotojo vardu.

```powershell
powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$env:LOCALAPPDATA\PythonLabPilot\Update.ps1" -ApproveRemoval 3.14.11
```

Vienkartinis leidimas galioja iki 7 dienų. Užduotis pirmiausia turi sėkmingai patikrinti naujesnę versiją. Ji tikrina vartotoją, „Manager“ valdomo diegimo ID, versiją, kelią, failo sukūrimo laiką ir SHA-256. Jei aptiktas `python*` procesas, šalinimas atidedamas. Pasikeitus diegimui leidimas atšaukiamas. Prieš vykdant `pymanager uninstall --by-id` leidimas sunaudojamas. Žurnale ieškok `SKIP`, `REMOVED` arba `FAIL`.

Laukiantį leidimą gali atšaukti šia komanda.

```powershell
powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$env:LOCALAPPDATA\PythonLabPilot\Update.ps1" -CancelRemoval
```

## Paketo atkūrimas

Į tuščią aplanką `payload` nukopijuok tik `Install.ps1`, `Update.ps1` ir `Uninstall.ps1`. Paleisk [Microsoft Win32 Content Prep Tool](https://github.com/microsoft/Microsoft-Win32-Content-Prep-Tool) iš kito aplanko.

```powershell
.\IntuneWinAppUtil.exe -c .\payload -s Install.ps1 -o .\packed -q
Copy-Item .\packed\Install.intunewin .\Intune\PythonLab-Pilot.intunewin -Force
```

Aptikimo ir diegimo sąlygos skriptai įkeliami atskirai. Platinimą ir organizacijos saugumo politiką reikia patikrinti bandomojoje „Intune“ grupėje.
