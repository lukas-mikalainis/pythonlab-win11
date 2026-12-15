# PythonLab Pilot 1.1 · Windows 11 x64

Vieno vartotojo „Python“ diegimo ir naujinimo bandymas. Automatinę patikrą kasdien 12 val. vykdo „Windows Task Scheduler“, kai vartotojas prisijungęs. VM pakanka interneto ir įprastos „Windows“ paskyros. „Intune“ ir „Git“ nereikia.

## Pirmas bandymas švarioje VM

1. Jei norėsi bandymą pakartoti, prieš diegimą išsaugok VM būseną.
2. VM naršyklėje atidaryk šią saugyklą ir rinkis **Code → Download ZIP**. Jei saugykla privati, prisijunk prie „GitHub“ arba atsisiųsk ZIP pagrindiniame kompiuteryje ir perkelk į VM.
3. Patikrink, kad ZIP gavai iš šios saugyklos. 1.1 versijos diegikliui rankiniu būdu atblokuoti ZIP nereikia, jei organizacijos politika leidžia šiuos skriptus.
4. Pasirink **Extract All**. Išskleistame aplanke dukart spustelėk **Install.cmd** įprastomis vartotojo teisėmis. Palauk, kol pasirodys **READY**.
5. Naujame „Windows PowerShell“ lange patikrink rezultatą.

```powershell
pymanager list --only-managed
python --version
Get-Content "$env:LOCALAPPDATA\PythonLabPilot\history.log" -Tail 10
```

Jei „Manager“ nėra, diegiklis naudoja [oficialų „Python“ App Installer šaltinį](https://docs.python.org/3/using/windows.html#advanced-installation). Jei šiam veiksmui trūksta „App Installer“ arba jis blokuojamas, įdiek „Python Install Manager“ iš „Microsoft Store“, patikrink `pymanager help` naujame terminale ir pakartok diegimą. Toks pakartojimas patikrins kelią su jau įdiegtu „Manager“.

## Kaip patikrinti užduotį nelaukiant vidurdienio

```powershell
$name = 'PythonLab-Pilot-' + [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
Start-ScheduledTask -TaskName $name
```

Po kelių sekundžių patikrink, ar `LastRunTime` atitinka naują paleidimą. Palauk, kol būsena taps `Ready`.

```powershell
Get-ScheduledTask -TaskName $name | Select-Object State
Get-ScheduledTaskInfo -TaskName $name | Format-List LastRunTime,LastTaskResult,NextRunTime
Get-Content "$env:LOCALAPPDATA\PythonLabPilot\history.log" -Tail 12
```

Rezultatas `0` ir naujas `SUCCESS` įrašas patvirtina sėkmę. Švariame kompiuteryje diegiklis iš karto įdiegia aktualią versiją, todėl pakartotinis paleidimas paprastai parodys `Already current`. Tai patvirtina patikrą. Tikrą atnaujinimą įrodo pasikeitusi versija.

## 1.0 versijos atnaujinimas

Išskleisk naują ZIP į atskirą aplanką ir paleisk naują **Install.cmd** ta pačia vartotojo paskyra. Jis atnaujins vietinį skriptą ir perregistruos tą pačią užduotį. Vien atsisiųsti naujus failus nepakanka.

Diegimas, pirminė patikra, kasdienė užduotis ir pašalinimas naudoja PowerShell parametrą `-ExecutionPolicy Bypass` tik paleistam procesui. Sistemos ir vartotojo politikos nekeičiamos. Organizacijos grupės politikos ir programų vykdymo apribojimai išlieka. „Intune“ aptikimo skriptą vykdo pats „Intune“ agentas pagal jo nustatymus.

## Ką keičia skriptai

- „Manager“ parenka stabilią CPython x64 versiją pagal savo `default` nustatymą. Organizacijos konfigūracija gali apriboti šaką. Įdiegus naują šaką gali pasikeisti numatytasis interpretatorius.
- Senos šakos automatiškai nešalinamos. Kitų programų įdiegtos „Python“ kopijos neliečiamos. Ankstesnė demonstracija su specialiai įdiegta 3.14.11 kopija buvo atskiras bandymas.
- **Uninstall.cmd** išregistruoja šio vartotojo užduotį ir pašalina „Pilot“ failus bei žurnalą. „Manager“ ir „Python“ lieka. Prieš pašalinimą išsisaugok žurnalą, jei reikia bandymo įrodymų.

## Intune

Aplanke [Intune](Intune/) yra atskiras Win32 paketas, [aptikimo skriptas](Intune/Detect.ps1) ir [nustatymai](Intune/PythonLab-pilot.txt). Vietiniam bandymui šio aplanko nereikia. Įmonės aplinkoje reikia atskirai patikrinti vartotojo kontekstą, diegimo politiką ir ataskaitas.

**Patikrinta** vienoje „Windows 11 Pro“ VM su jau įdiegtu „Manager“ ir CPython 3.15.3. Joje pavyko įdiegti paketą, aptikti jį, paleisti suplanuotą užduotį ir pašalinti paketą. Diegimas visiškai švariame profilyje ir platinimas per „Intune“ dar nepatvirtinti.
