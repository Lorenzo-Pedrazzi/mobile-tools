<#
.SYNOPSIS
Verifica e predispone sulla postazione Windows gli strumenti necessari per compilare ed eseguire Mobile Tools.

.DESCRIPTION
Lo script verifica la presenza dei componenti elencati di seguito e installa nel profilo dell'utente corrente, senza richiedere privilegi di amministratore, quelli mancanti.

- SDK .NET 10: se nessun SDK 10 è presente, viene installato in %LOCALAPPDATA%\Microsoft\dotnet tramite lo script ufficiale dotnet-install.ps1.
- Workload .NET MAUI maui-android, maui-ios e maui-windows: sono considerati validi anche i workload android, ios e maui-windows installati da Visual Studio. Se l'SDK .NET si trova in una cartella che richiede privilegi di amministratore, lo script indica la procedura da seguire e prosegue con gli altri controlli.
- JDK: è accettato un JDK di versione 17 o 21 già presente, compreso quello installato da Visual Studio; in mancanza viene installato Microsoft OpenJDK 21 in %LOCALAPPDATA%\Programs\Microsoft\jdk-21.
- SDK Android con i pacchetti platform-tools, platforms;android-36, build-tools;36.0.0, cmdline-tools;latest, emulator e system-images;android-36;google_apis;x86_64. Se l'SDK già configurato, anche da Visual Studio, non esiste o non è scrivibile, viene predisposto un SDK in %LOCALAPPDATA%\Android\Sdk, nel quale vengono copiati i pacchetti già disponibili.
- Licenze dell'SDK Android, accettate in modo non interattivo tramite il comando yes.exe di Git per Windows, che deve quindi essere installato.
- Dispositivo virtuale MobileTools_API36 (Pixel 7, immagine Google APIs x86_64, API 36) e accelerazione hardware dell'emulatore.

Al termine lo script scrive nella radice del repository il file MobileTools.local.props, escluso dal controllo di versione, con le proprietà AndroidSdkDirectory e JavaSdkDirectory della postazione, e stampa un riepilogo con le colonne Componente, Stato e Percorso.

Le variabili d'ambiente di sistema e dell'utente non vengono modificate. Lo script è idempotente: una seconda esecuzione non scarica nuovamente i componenti già presenti. I file scaricati vengono salvati in %LOCALAPPDATA%\MobileTools\download, cartella eliminata al termine dell'esecuzione.

Il codice di uscita è 0 se tutti i componenti sono pronti, 1 in caso contrario.

.PARAMETER SdkAndroid
Percorso dell'SDK Android da utilizzare; se la cartella non esiste viene creata. Se il parametro è omesso, lo script utilizza l'SDK già configurato (MobileTools.local.props, Visual Studio, variabili ANDROID_HOME e ANDROID_SDK_ROOT, percorsi predefiniti) oppure %LOCALAPPDATA%\Android\Sdk.

.PARAMETER SenzaEmulatore
Esclude il pacchetto emulator, l'immagine di sistema, la creazione del dispositivo virtuale MobileTools_API36 e la verifica dell'accelerazione hardware.

.PARAMETER Radice
Radice del repository nella quale scrivere MobileTools.local.props. Il valore predefinito è la cartella padre della cartella scripts.

.EXAMPLE
.\scripts\Install-Prerequisites.ps1

Verifica e installa tutti i prerequisiti, compreso l'emulatore Android.

.EXAMPLE
.\scripts\Install-Prerequisites.ps1 -SenzaEmulatore

Verifica e installa i soli prerequisiti necessari alla compilazione.

.EXAMPLE
.\scripts\Install-Prerequisites.ps1 -SdkAndroid 'D:\Android\Sdk'

Utilizza, o crea, l'SDK Android nella cartella indicata.
#>
[CmdletBinding()]
param(
    [string]$SdkAndroid,
    [switch]$SenzaEmulatore,
    [string]$Radice
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
    Write-Host 'Lo script è destinato esclusivamente ai sistemi Windows.' -ForegroundColor Red
    exit 1
}

$NomeAvd = 'MobileTools_API36'
$DispositivoAvd = 'pixel_7'
$ImmagineSistema = 'system-images;android-36;google_apis;x86_64'
$UrlDotnetInstall = 'https://dot.net/v1/dotnet-install.ps1'
$UrlJdk = 'https://aka.ms/download-jdk/microsoft-jdk-21-windows-x64.zip'
$UrlJdkImpronta = 'https://aka.ms/download-jdk/microsoft-jdk-21-windows-x64.zip.sha256sum.txt'
$UrlRepositorioAndroid = 'https://dl.google.com/android/repository/repository2-3.xml'
$UrlBaseAndroid = 'https://dl.google.com/android/repository/'
$UrlCmdlineToolsStabile = 'https://dl.google.com/android/repository/commandlinetools-win_latest.zip'
$NomeFileProprieta = 'MobileTools.local.props'

$DotnetUtente = Join-Path $env:LOCALAPPDATA 'Microsoft\dotnet'
$JdkUtente = Join-Path $env:LOCALAPPDATA 'Programs\Microsoft\jdk-21'
$SdkAndroidUtente = Join-Path $env:LOCALAPPDATA 'Android\Sdk'
$CartellaMobileTools = Join-Path $env:LOCALAPPDATA 'MobileTools'
$CartellaDownload = Join-Path $CartellaMobileTools 'download'

$PacchettiAndroid = @(
    [pscustomobject]@{ Id = 'platform-tools'; Cartella = 'platform-tools'; Verifica = 'platform-tools\adb.exe'; Emulatore = $false }
    [pscustomobject]@{ Id = 'platforms;android-36'; Cartella = 'platforms\android-36'; Verifica = 'platforms\android-36\android.jar'; Emulatore = $false }
    [pscustomobject]@{ Id = 'build-tools;36.0.0'; Cartella = 'build-tools\36.0.0'; Verifica = 'build-tools\36.0.0\lib\apksigner.jar'; Emulatore = $false }
    [pscustomobject]@{ Id = 'cmdline-tools;latest'; Cartella = 'cmdline-tools\latest'; Verifica = 'cmdline-tools\latest\bin\sdkmanager.bat'; Emulatore = $false }
    [pscustomobject]@{ Id = 'emulator'; Cartella = 'emulator'; Verifica = 'emulator\emulator.exe'; Emulatore = $true }
    [pscustomobject]@{ Id = $ImmagineSistema; Cartella = 'system-images\android-36\google_apis\x86_64'; Verifica = 'system-images\android-36\google_apis\x86_64\system.img'; Emulatore = $true }
)

$script:Riepilogo = New-Object 'System.Collections.Generic.List[object]'
$script:Indicazioni = New-Object 'System.Collections.Generic.List[string]'
$script:VariabiliOriginali = @{}

function Add-Riepilogo {
    param([string]$Componente, [string]$Stato, [string]$Posizione, [bool]$Pronto)
    $script:Riepilogo.Add([pscustomobject]@{ Componente = $Componente; Stato = $Stato; Percorso = $Posizione; Pronto = $Pronto })
}

function Add-Indicazione {
    param([string]$Testo)
    $script:Indicazioni.Add($Testo)
}

function Write-Fase {
    param([string]$Titolo)
    Write-Host ''
    Write-Host "== $Titolo" -ForegroundColor Cyan
}

function Set-VariabileProcesso {
    param([string]$Nome, [string]$Valore)
    if (-not $script:VariabiliOriginali.ContainsKey($Nome)) {
        $script:VariabiliOriginali[$Nome] = [Environment]::GetEnvironmentVariable($Nome, 'Process')
    }
    [Environment]::SetEnvironmentVariable($Nome, $Valore, 'Process')
}

function Restore-VariabiliProcesso {
    foreach ($nomeVariabile in @($script:VariabiliOriginali.Keys)) {
        [Environment]::SetEnvironmentVariable($nomeVariabile, $script:VariabiliOriginali[$nomeVariabile], 'Process')
    }
}

function Resolve-PercorsoUtente {
    param([string]$Indicato)
    return $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Indicato)
}

function Get-PercorsoNormalizzato {
    param([string]$Originale)
    $completo = [IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($Originale.Trim().Trim('"')))
    if ($completo.Length -gt 3) { $completo = $completo.TrimEnd('\') }
    return $completo
}

function Add-Candidato {
    param($Elenco, [string]$Candidato)
    if ([string]::IsNullOrWhiteSpace($Candidato)) { return }
    try {
        $normalizzato = Get-PercorsoNormalizzato -Originale $Candidato
    } catch {
        return
    }
    foreach ($esistente in $Elenco) {
        if ([string]::Equals($esistente, $normalizzato, [StringComparison]::OrdinalIgnoreCase)) { return }
    }
    $Elenco.Add($normalizzato)
}

function Invoke-Comando {
    param(
        [Parameter(Mandatory = $true)][string]$Eseguibile,
        [string[]]$Argomenti = @(),
        [string[]]$Ingresso
    )
    $ErrorActionPreference = 'Continue'
    $global:LASTEXITCODE = 0
    if ($PSBoundParameters.ContainsKey('Ingresso')) {
        $uscita = $Ingresso | & $Eseguibile @Argomenti 2>&1
    } else {
        $uscita = & $Eseguibile @Argomenti 2>&1
    }
    $codice = $global:LASTEXITCODE
    $righe = @($uscita | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_ })
    return [pscustomobject]@{ Codice = $codice; Righe = $righe }
}

function Invoke-ComandoVisibile {
    param(
        [Parameter(Mandatory = $true)][string]$Eseguibile,
        [string[]]$Argomenti = @(),
        [string[]]$Ingresso
    )
    $ErrorActionPreference = 'Continue'
    $global:LASTEXITCODE = 0
    if ($PSBoundParameters.ContainsKey('Ingresso')) {
        $Ingresso | & $Eseguibile @Argomenti 2>&1 | ForEach-Object { Write-Host ([string]$_) }
    } else {
        & $Eseguibile @Argomenti 2>&1 | ForEach-Object { Write-Host ([string]$_) }
    }
    return $global:LASTEXITCODE
}

function Find-YesGit {
    $candidati = New-Object System.Collections.Generic.List[string]
    $git = Get-Command git.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $git) {
        $cartellaGit = Split-Path -Parent $git.Source
        $candidati.Add((Join-Path (Split-Path -Parent $cartellaGit) 'usr\bin\yes.exe'))
        $candidati.Add((Join-Path (Split-Path -Parent (Split-Path -Parent $cartellaGit)) 'usr\bin\yes.exe'))
    }
    $candidati.Add((Join-Path $env:ProgramFiles 'Git\usr\bin\yes.exe'))
    foreach ($candidato in $candidati) {
        if (Test-Path -LiteralPath $candidato -PathType Leaf) { return $candidato }
    }
    return $null
}

function Approve-LicenzeAndroid {
    param([Parameter(Mandatory = $true)][string]$Sdkmanager, [Parameter(Mandatory = $true)][string]$Sdk)
    $yes = Find-YesGit
    if ($null -eq $yes) {
        throw "per accettare le licenze in modo non interattivo occorre Git per Windows, che fornisce il comando yes.exe, e il comando non è stato trovato."
    }
    $info = New-Object System.Diagnostics.ProcessStartInfo
    $info.FileName = $env:ComSpec
    $info.Arguments = '/d /s /c ""' + $yes + '" | "' + $Sdkmanager + '" "--sdk_root=' + $Sdk + '" --licenses"'
    $info.UseShellExecute = $false
    $info.RedirectStandardOutput = $true
    $processo = [System.Diagnostics.Process]::Start($info)
    $uscita = $processo.StandardOutput.ReadToEnd()
    $processo.WaitForExit()
    $esito = @($uscita -split "`r?`n" | Where-Object { $_ -match 'licenses accepted|not accepted' } | Select-Object -Last 1)
    if ($esito.Count -gt 0) { Write-Host $esito[0] }
    return $processo.ExitCode
}

function New-RisposteAffermative {
    param([int]$Numero)
    return @(1..$Numero | ForEach-Object { 'y' })
}

function Initialize-Rete {
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    } catch {
        Write-Verbose 'Impostazione del protocollo TLS 1.2 non applicabile.'
    }
    try {
        if ($null -ne [Net.WebRequest]::DefaultWebProxy) {
            [Net.WebRequest]::DefaultWebProxy.Credentials = [Net.CredentialCache]::DefaultNetworkCredentials
        }
    } catch {
        Write-Verbose 'Credenziali predefinite del proxy non applicabili.'
    }
}

function Initialize-CartellaDownload {
    [IO.Directory]::CreateDirectory($CartellaDownload) | Out-Null
}

function Remove-CartellaDownload {
    try {
        if (Test-Path -LiteralPath $CartellaDownload) {
            Remove-Item -LiteralPath $CartellaDownload -Recurse -Force
        }
        if ((Test-Path -LiteralPath $CartellaMobileTools -PathType Container) -and @(Get-ChildItem -LiteralPath $CartellaMobileTools -Force).Count -eq 0) {
            Remove-Item -LiteralPath $CartellaMobileTools -Force
        }
    } catch {
        Write-Warning "Impossibile eliminare la cartella di lavoro $CartellaDownload ($($_.Exception.Message))."
    }
}

function Save-FileDaRete {
    param([string]$Url, [string]$Destinazione)
    Initialize-CartellaDownload
    Write-Host "Download da $Url"
    Invoke-WebRequest -Uri $Url -OutFile $Destinazione -UseBasicParsing
    if (-not (Test-Path -LiteralPath $Destinazione -PathType Leaf)) {
        throw "Il download da $Url non ha prodotto alcun file."
    }
}

function Assert-Impronta {
    param([string]$File, [string]$Algoritmo, [string]$Attesa)
    $calcolata = (Get-FileHash -LiteralPath $File -Algorithm $Algoritmo).Hash
    if (-not [string]::Equals($calcolata, $Attesa.Trim(), [StringComparison]::OrdinalIgnoreCase)) {
        Remove-Item -LiteralPath $File -Force
        throw "L'impronta $Algoritmo del file $(Split-Path -Leaf $File) non corrisponde al valore pubblicato dal produttore. Il file scaricato è stato eliminato."
    }
}

function Install-CartellaDaArchivio {
    param([string]$Archivio, [string]$Destinazione)
    $cartellaPadre = Split-Path -Parent $Destinazione
    [IO.Directory]::CreateDirectory($cartellaPadre) | Out-Null
    $cartellaEstrazione = Join-Path $cartellaPadre ('.mobiletools-' + [guid]::NewGuid().ToString('N'))
    try {
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [System.IO.Compression.ZipFile]::ExtractToDirectory($Archivio, $cartellaEstrazione)
        $contenuto = @(Get-ChildItem -LiteralPath $cartellaEstrazione -Force)
        if ($contenuto.Count -ne 1 -or -not $contenuto[0].PSIsContainer) {
            throw "La struttura dell'archivio $(Split-Path -Leaf $Archivio) non è quella attesa."
        }
        if (Test-Path -LiteralPath $Destinazione) {
            Remove-Item -LiteralPath $Destinazione -Recurse -Force
        }
        Move-Item -LiteralPath $contenuto[0].FullName -Destination $Destinazione
    } finally {
        if (Test-Path -LiteralPath $cartellaEstrazione) {
            Remove-Item -LiteralPath $cartellaEstrazione -Recurse -Force
        }
    }
}

function Test-CartellaScrivibile {
    param([string]$Cartella)
    $cartellaEsistente = $Cartella
    while ($cartellaEsistente -and -not (Test-Path -LiteralPath $cartellaEsistente -PathType Container)) {
        $cartellaEsistente = Split-Path -Parent $cartellaEsistente
    }
    if (-not $cartellaEsistente) { return $false }
    $fileProva = Join-Path $cartellaEsistente ('.mobiletools-prova-' + [guid]::NewGuid().ToString('N'))
    try {
        [IO.File]::WriteAllText($fileProva, 'prova')
        [IO.File]::Delete($fileProva)
        return $true
    } catch {
        return $false
    }
}

function Get-EseguibilePowerShell {
    foreach ($nomeEseguibile in @('pwsh.exe', 'powershell.exe')) {
        $candidato = Join-Path $PSHOME $nomeEseguibile
        if (Test-Path -LiteralPath $candidato -PathType Leaf) { return $candidato }
    }
    throw "Impossibile determinare l'eseguibile di PowerShell in uso."
}

function ConvertTo-VersioneOrdinabile {
    param([string]$Testo)
    $versione = $null
    if ([version]::TryParse($Testo, [ref]$versione)) { return $versione }
    return [version]'0.0'
}

function Get-ValoriRegistroVisualStudio {
    param([string]$NomeValore)
    $valori = New-Object 'System.Collections.Generic.List[string]'
    $chiaveBase = 'HKCU:\SOFTWARE\Xamarin\VisualStudio'
    if (Test-Path -LiteralPath $chiaveBase) {
        foreach ($chiave in @(Get-ChildItem -LiteralPath $chiaveBase -ErrorAction SilentlyContinue)) {
            $chiaveAndroid = "$($chiave.PSPath)\Android"
            if (Test-Path -LiteralPath $chiaveAndroid) {
                $proprieta = Get-ItemProperty -LiteralPath $chiaveAndroid -ErrorAction SilentlyContinue
                if ($null -ne $proprieta) {
                    $voce = $proprieta.PSObject.Properties[$NomeValore]
                    if ($null -ne $voce -and -not [string]::IsNullOrWhiteSpace([string]$voce.Value)) {
                        $valori.Add([string]$voce.Value)
                    }
                }
            }
        }
    }
    return $valori.ToArray()
}

function Read-ProprietaLocali {
    param([string]$File)
    $valori = @{ AndroidSdkDirectory = $null; JavaSdkDirectory = $null }
    if (Test-Path -LiteralPath $File -PathType Leaf) {
        try {
            $documento = New-Object System.Xml.XmlDocument
            $documento.XmlResolver = $null
            $documento.LoadXml([IO.File]::ReadAllText($File))
            foreach ($nomeProprieta in @('AndroidSdkDirectory', 'JavaSdkDirectory')) {
                $nodo = $documento.SelectSingleNode("//*[local-name()='$nomeProprieta']")
                if ($null -ne $nodo -and -not [string]::IsNullOrWhiteSpace($nodo.InnerText)) {
                    $valori[$nomeProprieta] = [Uri]::UnescapeDataString($nodo.InnerText.Trim())
                }
            }
        } catch {
            Write-Warning "Il file $File non è leggibile e verrà rigenerato."
        }
    }
    return $valori
}

function ConvertTo-ValoreMsBuild {
    param([string]$Valore)
    $protetto = $Valore.Replace('%', '%25').Replace('$', '%24').Replace('@', '%40').Replace(';', '%3B').Replace("'", '%27')
    return [Security.SecurityElement]::Escape($protetto)
}

function Write-ProprietaLocali {
    param([string]$File, [string]$Sdk, [string]$Java)
    $righe = New-Object 'System.Collections.Generic.List[string]'
    $righe.Add('<Project>')
    $righe.Add('  <PropertyGroup>')
    if ($Sdk) { $righe.Add("    <AndroidSdkDirectory>$(ConvertTo-ValoreMsBuild $Sdk)</AndroidSdkDirectory>") }
    if ($Java) { $righe.Add("    <JavaSdkDirectory>$(ConvertTo-ValoreMsBuild $Java)</JavaSdkDirectory>") }
    $righe.Add('  </PropertyGroup>')
    $righe.Add('</Project>')
    $contenuto = ($righe.ToArray() -join "`r`n") + "`r`n"
    if (Test-Path -LiteralPath $File -PathType Leaf) {
        if ([IO.File]::ReadAllText($File) -ceq $contenuto) { return 'Invariato' }
    }
    [IO.File]::WriteAllText($File, $contenuto, (New-Object System.Text.UTF8Encoding($false)))
    return 'Scritto'
}

function Get-SdkDotnet {
    param([string]$Dotnet)
    $risultato = Invoke-Comando -Eseguibile $Dotnet -Argomenti @('--list-sdks')
    if ($risultato.Codice -ne 0) { return @() }
    $versioni = foreach ($riga in $risultato.Righe) {
        $corrispondenza = [regex]::Match($riga, '^\s*(?<versione>\d+\.\d+\.\d+(?:-\S+)?)\s+\[')
        if ($corrispondenza.Success) { $corrispondenza.Groups['versione'].Value }
    }
    return @($versioni)
}

function Find-Dotnet10 {
    $candidati = New-Object 'System.Collections.Generic.List[string]'
    $comando = Get-Command -Name 'dotnet.exe' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $comando) { Add-Candidato $candidati $comando.Path }
    if ($env:DOTNET_ROOT) { Add-Candidato $candidati (Join-Path $env:DOTNET_ROOT 'dotnet.exe') }
    Add-Candidato $candidati (Join-Path $env:ProgramFiles 'dotnet\dotnet.exe')
    Add-Candidato $candidati (Join-Path $DotnetUtente 'dotnet.exe')
    foreach ($eseguibile in $candidati) {
        if (-not (Test-Path -LiteralPath $eseguibile -PathType Leaf)) { continue }
        $migliore = $null
        foreach ($testoVersione in @(Get-SdkDotnet -Dotnet $eseguibile)) {
            if ($testoVersione.Contains('-')) { continue }
            $versione = [version]$testoVersione
            if ($versione.Major -eq 10 -and $versione.Minor -eq 0 -and $versione.Build -ge 100) {
                if ($null -eq $migliore -or $versione -gt $migliore) { $migliore = $versione }
            }
        }
        if ($null -ne $migliore) {
            return [pscustomobject]@{ Dotnet = $eseguibile; Radice = (Split-Path -Parent $eseguibile); Versione = $migliore.ToString() }
        }
    }
    return $null
}

function Install-DotnetUtente {
    $scriptInstallazione = Join-Path $CartellaDownload 'dotnet-install.ps1'
    Save-FileDaRete -Url $UrlDotnetInstall -Destinazione $scriptInstallazione
    $archivio = Join-Path $CartellaDownload 'dotnet-sdk.zip'
    $powershell = Get-EseguibilePowerShell
    $argomenti = @('-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', $scriptInstallazione, '-Channel', '10.0', '-InstallDir', $DotnetUtente, '-NoPath', '-ZipPath', $archivio)
    $codice = Invoke-ComandoVisibile -Eseguibile $powershell -Argomenti $argomenti
    if ($codice -ne 0) {
        throw "L'installazione dell'SDK .NET 10 tramite dotnet-install.ps1 non è riuscita (codice $codice)."
    }
}

function Get-WorkloadInstallati {
    param([string]$Dotnet)
    $installati = New-Object 'System.Collections.Generic.List[string]'
    Push-Location -LiteralPath $Radice
    try {
        $risultato = Invoke-Comando -Eseguibile $Dotnet -Argomenti @('workload', 'list', '--machine-readable')
        $testo = $risultato.Righe -join "`n"
        $blocco = [regex]::Match($testo, '==workloadListJsonOutputStart==(?<json>.*?)==workloadListJsonOutputEnd==', [Text.RegularExpressions.RegexOptions]::Singleline)
        if ($risultato.Codice -eq 0 -and $blocco.Success) {
            $dati = $blocco.Groups['json'].Value | ConvertFrom-Json
            if ($null -ne $dati.PSObject.Properties['installed']) {
                foreach ($identificativo in @($dati.installed)) {
                    if ($identificativo) { $installati.Add([string]$identificativo) }
                }
            }
            return $installati.ToArray()
        }
        $risultato = Invoke-Comando -Eseguibile $Dotnet -Argomenti @('workload', 'list')
        if ($risultato.Codice -ne 0) {
            throw "Il comando dotnet workload list è terminato con codice $($risultato.Codice)."
        }
        foreach ($riga in $risultato.Righe) {
            $corrispondenza = [regex]::Match($riga, '^\s*(?<id>[a-z][a-z0-9\-\.]*)\s+\d[^\s/]*/\d')
            if ($corrispondenza.Success) { $installati.Add($corrispondenza.Groups['id'].Value) }
        }
        return $installati.ToArray()
    } finally {
        Pop-Location
    }
}

function Get-WorkloadCorrispondente {
    param($Workload, [string[]]$Installati)
    foreach ($equivalente in $Workload.Equivalenti) {
        if ($Installati -contains $equivalente) { return $equivalente }
    }
    return $null
}

function Get-InformazioniJdk {
    param([string]$Cartella)
    if ([string]::IsNullOrWhiteSpace($Cartella)) { return $null }
    $java = Join-Path $Cartella 'bin\java.exe'
    $keytool = Join-Path $Cartella 'bin\keytool.exe'
    $fileRelease = Join-Path $Cartella 'release'
    if (-not (Test-Path -LiteralPath $java -PathType Leaf)) { return $null }
    if (-not (Test-Path -LiteralPath $keytool -PathType Leaf)) { return $null }
    if (-not (Test-Path -LiteralPath $fileRelease -PathType Leaf)) { return $null }
    $corrispondenza = [regex]::Match([IO.File]::ReadAllText($fileRelease), 'JAVA_VERSION="(?<versione>[^"]+)"')
    if (-not $corrispondenza.Success) { return $null }
    $testoVersione = $corrispondenza.Groups['versione'].Value
    $maggiore = [regex]::Match($testoVersione, '^(?:1\.)?(?<maggiore>\d+)')
    if (-not $maggiore.Success) { return $null }
    return [pscustomobject]@{ Percorso = $Cartella; Versione = $testoVersione; Maggiore = [int]$maggiore.Groups['maggiore'].Value }
}

function Find-Jdk {
    param([string]$DaProprieta)
    $candidati = New-Object 'System.Collections.Generic.List[string]'
    Add-Candidato $candidati $DaProprieta
    foreach ($valore in @(Get-ValoriRegistroVisualStudio -NomeValore 'JavaSdkDirectory')) { Add-Candidato $candidati $valore }
    Add-Candidato $candidati $env:JAVA_HOME
    Add-Candidato $candidati $JdkUtente
    foreach ($cartellaBase in @((Join-Path $env:ProgramFiles 'Microsoft'), (Join-Path $env:ProgramFiles 'Android\openjdk'))) {
        if (Test-Path -LiteralPath $cartellaBase -PathType Container) {
            foreach ($cartellaJdk in @(Get-ChildItem -LiteralPath $cartellaBase -Directory -Filter 'jdk-*' -ErrorAction SilentlyContinue | Sort-Object Name -Descending)) {
                Add-Candidato $candidati $cartellaJdk.FullName
            }
        }
    }
    Add-Candidato $candidati (Join-Path $env:ProgramFiles 'Android\Android Studio\jbr')
    Add-Candidato $candidati (Join-Path $env:LOCALAPPDATA 'Programs\Android Studio\jbr')
    foreach ($candidato in $candidati) {
        $informazioni = Get-InformazioniJdk -Cartella $candidato
        if ($null -eq $informazioni) { continue }
        if ($informazioni.Maggiore -eq 17 -or $informazioni.Maggiore -eq 21) { return $informazioni }
        Add-Indicazione "Il JDK presente in $candidato (versione $($informazioni.Versione)) non è stato considerato: sono accettate esclusivamente le versioni 17 e 21."
    }
    return $null
}

function Install-JdkUtente {
    $archivio = Join-Path $CartellaDownload 'microsoft-jdk-21-windows-x64.zip'
    $fileImpronta = Join-Path $CartellaDownload 'microsoft-jdk-21-windows-x64.zip.sha256sum.txt'
    Save-FileDaRete -Url $UrlJdk -Destinazione $archivio
    Save-FileDaRete -Url $UrlJdkImpronta -Destinazione $fileImpronta
    $attesa = [regex]::Match([IO.File]::ReadAllText($fileImpronta), '\b[0-9A-Fa-f]{64}\b').Value
    if (-not $attesa) {
        throw "Il file dell'impronta SHA-256 di Microsoft OpenJDK 21 non contiene un valore valido."
    }
    Assert-Impronta -File $archivio -Algoritmo 'SHA256' -Attesa $attesa
    Install-CartellaDaArchivio -Archivio $archivio -Destinazione $JdkUtente
}

function Find-StrumentoSdk {
    param([string]$Sdk, [string]$Nome)
    $preferito = Join-Path $Sdk "cmdline-tools\latest\bin\$Nome"
    if (Test-Path -LiteralPath $preferito -PathType Leaf) { return $preferito }
    $cartellaStrumenti = Join-Path $Sdk 'cmdline-tools'
    if (Test-Path -LiteralPath $cartellaStrumenti -PathType Container) {
        $versioni = @(Get-ChildItem -LiteralPath $cartellaStrumenti -Directory -ErrorAction SilentlyContinue |
            Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName "bin\$Nome") -PathType Leaf } |
            Sort-Object -Property @{ Expression = { ConvertTo-VersioneOrdinabile $_.Name } } -Descending)
        if ($versioni.Count -gt 0) { return (Join-Path $versioni[0].FullName "bin\$Nome") }
    }
    return $null
}

function Test-PacchettoAndroid {
    param([string]$Sdk, $Pacchetto, [bool]$Flessibile)
    if ($Flessibile -and $Pacchetto.Id -eq 'cmdline-tools;latest') {
        return ($null -ne (Find-StrumentoSdk -Sdk $Sdk -Nome 'sdkmanager.bat'))
    }
    return (Test-Path -LiteralPath (Join-Path $Sdk $Pacchetto.Verifica) -PathType Leaf)
}

function Test-SdkCompleto {
    param([string]$Sdk, $Richiesti)
    foreach ($pacchetto in $Richiesti) {
        if (-not (Test-PacchettoAndroid -Sdk $Sdk -Pacchetto $pacchetto -Flessibile $true)) { return $false }
    }
    return $true
}

function Resolve-SdkAndroid {
    param([string]$DaProprieta, $Richiesti)
    if ($SdkAndroid) {
        $indicato = Get-PercorsoNormalizzato -Originale (Resolve-PercorsoUtente $SdkAndroid)
        $esiste = Test-Path -LiteralPath $indicato -PathType Container
        if (Test-CartellaScrivibile -Cartella $indicato) {
            $statoIndicato = 'Presente'
            if (-not $esiste) { $statoIndicato = 'Creato' }
            return [pscustomobject]@{ Percorso = $indicato; Scrivibile = $true; Origine = $null; Stato = $statoIndicato }
        }
        if ($esiste -and (Test-SdkCompleto -Sdk $indicato -Richiesti $Richiesti)) {
            return [pscustomobject]@{ Percorso = $indicato; Scrivibile = $false; Origine = $null; Stato = 'Presente (sola lettura)' }
        }
        throw "La cartella indicata con -SdkAndroid ($indicato) non è scrivibile dall'utente corrente e non contiene tutti i pacchetti richiesti."
    }
    $candidati = New-Object 'System.Collections.Generic.List[string]'
    Add-Candidato $candidati $DaProprieta
    foreach ($valore in @(Get-ValoriRegistroVisualStudio -NomeValore 'AndroidSdkDirectory')) { Add-Candidato $candidati $valore }
    Add-Candidato $candidati $env:ANDROID_HOME
    Add-Candidato $candidati $env:ANDROID_SDK_ROOT
    if (${env:ProgramFiles(x86)}) { Add-Candidato $candidati (Join-Path ${env:ProgramFiles(x86)} 'Android\android-sdk') }
    Add-Candidato $candidati $SdkAndroidUtente
    $configurato = $null
    foreach ($candidato in $candidati) {
        if (Test-Path -LiteralPath $candidato -PathType Container) {
            $configurato = $candidato
            break
        }
    }
    if ($null -eq $configurato) {
        return [pscustomobject]@{ Percorso = $SdkAndroidUtente; Scrivibile = (Test-CartellaScrivibile -Cartella $SdkAndroidUtente); Origine = $null; Stato = 'Creato' }
    }
    if (Test-CartellaScrivibile -Cartella $configurato) {
        return [pscustomobject]@{ Percorso = $configurato; Scrivibile = $true; Origine = $null; Stato = 'Presente' }
    }
    if (Test-SdkCompleto -Sdk $configurato -Richiesti $Richiesti) {
        return [pscustomobject]@{ Percorso = $configurato; Scrivibile = $false; Origine = $null; Stato = 'Presente (sola lettura)' }
    }
    Add-Indicazione "L'SDK Android configurato in $configurato non è scrivibile senza privilegi di amministratore e non contiene tutti i pacchetti richiesti: viene utilizzato l'SDK nel profilo utente in $SdkAndroidUtente, nel quale sono stati copiati i pacchetti già disponibili."
    $statoUtente = 'Presente'
    if (-not (Test-Path -LiteralPath $SdkAndroidUtente -PathType Container)) { $statoUtente = 'Creato' }
    return [pscustomobject]@{ Percorso = $SdkAndroidUtente; Scrivibile = $true; Origine = $configurato; Stato = $statoUtente }
}

function Copy-PacchettiEsistenti {
    param([string]$SdkOrigine, [string]$SdkDestinazione, $Richiesti, [hashtable]$Esiti)
    foreach ($pacchetto in $Richiesti) {
        $marcatoreOrigine = Join-Path $SdkOrigine $pacchetto.Verifica
        $marcatoreDestinazione = Join-Path $SdkDestinazione $pacchetto.Verifica
        if ((Test-Path -LiteralPath $marcatoreOrigine -PathType Leaf) -and -not (Test-Path -LiteralPath $marcatoreDestinazione -PathType Leaf)) {
            $cartellaOrigine = Join-Path $SdkOrigine $pacchetto.Cartella
            $cartellaDestinazione = Join-Path $SdkDestinazione $pacchetto.Cartella
            Write-Host "Copia del pacchetto $($pacchetto.Id) da $SdkOrigine."
            if (Test-Path -LiteralPath $cartellaDestinazione) {
                Remove-Item -LiteralPath $cartellaDestinazione -Recurse -Force
            }
            [IO.Directory]::CreateDirectory((Split-Path -Parent $cartellaDestinazione)) | Out-Null
            Copy-Item -LiteralPath $cartellaOrigine -Destination $cartellaDestinazione -Recurse -Force
            $Esiti[$pacchetto.Id] = 'Copiato'
        }
    }
    $licenzeOrigine = Join-Path $SdkOrigine 'licenses'
    if (Test-Path -LiteralPath $licenzeOrigine -PathType Container) {
        $licenzeDestinazione = Join-Path $SdkDestinazione 'licenses'
        [IO.Directory]::CreateDirectory($licenzeDestinazione) | Out-Null
        foreach ($fileLicenza in @(Get-ChildItem -LiteralPath $licenzeOrigine -File -ErrorAction SilentlyContinue)) {
            $licenzaDestinazione = Join-Path $licenzeDestinazione $fileLicenza.Name
            if (-not (Test-Path -LiteralPath $licenzaDestinazione -PathType Leaf)) {
                Copy-Item -LiteralPath $fileLicenza.FullName -Destination $licenzaDestinazione -Force
            }
        }
    }
}

function Get-ArchivioCmdlineTools {
    $manifesto = Join-Path $CartellaDownload 'repository2-3.xml'
    try {
        Save-FileDaRete -Url $UrlRepositorioAndroid -Destinazione $manifesto
        $documento = New-Object System.Xml.XmlDocument
        $documento.XmlResolver = $null
        $documento.Load($manifesto)
        $pacchetto = $documento.SelectSingleNode("//*[local-name()='remotePackage'][@path='cmdline-tools;latest']")
        if ($null -ne $pacchetto) {
            foreach ($nodoArchivio in @($pacchetto.SelectNodes(".//*[local-name()='archive']"))) {
                $sistema = $nodoArchivio.SelectSingleNode("*[local-name()='host-os']")
                $nodoUrl = $nodoArchivio.SelectSingleNode("*[local-name()='complete']/*[local-name()='url']")
                $nodoSha1 = $nodoArchivio.SelectSingleNode("*[local-name()='complete']/*[local-name()='checksum'][@type='sha1']")
                if ($null -ne $sistema -and $sistema.InnerText.Trim() -eq 'windows' -and $null -ne $nodoUrl -and $null -ne $nodoSha1) {
                    return [pscustomobject]@{ Url = $UrlBaseAndroid + $nodoUrl.InnerText.Trim(); Sha1 = $nodoSha1.InnerText.Trim() }
                }
            }
        }
        Write-Warning "Il manifesto del repository Android non descrive l'archivio di cmdline-tools per Windows: viene utilizzato l'indirizzo stabile $UrlCmdlineToolsStabile."
    } catch {
        Write-Warning "Lettura del manifesto del repository Android non riuscita ($($_.Exception.Message)): viene utilizzato l'indirizzo stabile $UrlCmdlineToolsStabile."
    }
    return [pscustomobject]@{ Url = $UrlCmdlineToolsStabile; Sha1 = $null }
}

function Install-CmdlineTools {
    param([string]$Sdk)
    $sorgente = Get-ArchivioCmdlineTools
    $archivio = Join-Path $CartellaDownload 'commandlinetools-win.zip'
    Save-FileDaRete -Url $sorgente.Url -Destinazione $archivio
    if ($sorgente.Sha1) {
        Assert-Impronta -File $archivio -Algoritmo 'SHA1' -Attesa $sorgente.Sha1
    } else {
        Add-Indicazione "L'archivio di Android SDK Command-line Tools è stato scaricato da $($sorgente.Url) senza verifica dell'impronta, non disponibile nel manifesto del repository."
    }
    Install-CartellaDaArchivio -Archivio $archivio -Destinazione (Join-Path $Sdk 'cmdline-tools\latest')
}

function Get-CartellaAvd {
    if ($env:ANDROID_AVD_HOME) { return $env:ANDROID_AVD_HOME }
    if ($env:ANDROID_USER_HOME) { return (Join-Path $env:ANDROID_USER_HOME 'avd') }
    if ($env:ANDROID_SDK_HOME) { return (Join-Path $env:ANDROID_SDK_HOME '.android\avd') }
    return (Join-Path $env:USERPROFILE '.android\avd')
}

function Invoke-FaseDotnet {
    Write-Fase 'SDK .NET 10'
    try {
        $dotnet = Find-Dotnet10
        $statoDotnet = 'Presente'
        if ($null -eq $dotnet) {
            Write-Host "Nessun SDK .NET 10 rilevato. Installazione nel profilo utente in $DotnetUtente."
            Install-DotnetUtente
            $dotnet = Find-Dotnet10
            if ($null -eq $dotnet) {
                throw "Al termine dell'installazione l'SDK .NET 10 non risulta disponibile in $DotnetUtente."
            }
            $statoDotnet = 'Installato'
        }
        Write-Host "SDK .NET $($dotnet.Versione) in $($dotnet.Radice)."
        Add-Riepilogo 'SDK .NET 10' "$statoDotnet ($($dotnet.Versione))" $dotnet.Radice $true
        $nelPath = Get-Command -Name 'dotnet.exe' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($null -eq $nelPath -or -not [string]::Equals((Get-PercorsoNormalizzato -Originale $nelPath.Path), $dotnet.Dotnet, [StringComparison]::OrdinalIgnoreCase)) {
            Add-Indicazione "L'SDK .NET 10 si trova in $($dotnet.Radice), cartella che non corrisponde al primo comando dotnet presente nel PATH. Per utilizzarlo nella sessione corrente di PowerShell eseguire: `$env:DOTNET_ROOT = '$($dotnet.Radice)'; `$env:PATH = '$($dotnet.Radice);' + `$env:PATH. Per renderlo disponibile in modo permanente aggiungere la cartella al PATH dell'utente dalle impostazioni di sistema (Variabili d'ambiente)."
        }
        return $dotnet
    } catch {
        Add-Riepilogo 'SDK .NET 10' 'Errore' $DotnetUtente $false
        Add-Indicazione "SDK .NET 10: $($_.Exception.Message)"
        return $null
    }
}

function Invoke-FaseWorkload {
    param($Dotnet)
    Write-Fase 'Workload .NET MAUI'
    $richiesti = @(
        [pscustomobject]@{ Id = 'maui-android'; Equivalenti = @('maui-android', 'android', 'maui') }
        [pscustomobject]@{ Id = 'maui-ios'; Equivalenti = @('maui-ios', 'ios', 'maui') }
        [pscustomobject]@{ Id = 'maui-windows'; Equivalenti = @('maui-windows', 'maui') }
    )
    if ($null -eq $Dotnet) {
        foreach ($workload in $richiesti) { Add-Riepilogo "Workload $($workload.Id)" 'Non verificabile' '' $false }
        return
    }
    try {
        $installati = @(Get-WorkloadInstallati -Dotnet $Dotnet.Dotnet)
        $mancanti = @($richiesti | Where-Object { $null -eq (Get-WorkloadCorrispondente -Workload $_ -Installati $installati) } | ForEach-Object { $_.Id })
        $scrivibile = $true
        if ($mancanti.Count -gt 0) {
            $scrivibile = Test-CartellaScrivibile -Cartella $Dotnet.Radice
            $elencoMancanti = $mancanti -join ' '
            if ($scrivibile) {
                Write-Host "Installazione dei workload $elencoMancanti. L'operazione può richiedere diversi minuti."
                Push-Location -LiteralPath $Radice
                try {
                    $codice = Invoke-ComandoVisibile -Eseguibile $Dotnet.Dotnet -Argomenti (@('workload', 'install') + $mancanti)
                } finally {
                    Pop-Location
                }
                if ($codice -ne 0) {
                    Add-Indicazione "Il comando dotnet workload install $elencoMancanti è terminato con codice $codice."
                }
                $installati = @(Get-WorkloadInstallati -Dotnet $Dotnet.Dotnet)
            } else {
                Add-Indicazione "I workload $elencoMancanti non sono installati. L'SDK .NET in uso si trova in $($Dotnet.Radice), cartella modificabile esclusivamente con privilegi di amministratore. Per completare l'installazione eseguire, da una console PowerShell avviata come amministratore, il comando: dotnet workload install $elencoMancanti. In alternativa aprire Visual Studio Installer, selezionare «Modifica» sull'installazione di Visual Studio e attivare il carico di lavoro .NET Multi-platform App UI development. Al termine eseguire nuovamente questo script."
            }
        }
        foreach ($workload in $richiesti) {
            $corrispondente = Get-WorkloadCorrispondente -Workload $workload -Installati $installati
            if ($null -ne $corrispondente) {
                $statoWorkload = 'Presente'
                if ($mancanti -contains $workload.Id) { $statoWorkload = 'Installato' }
                if ($corrispondente -ne $workload.Id) { $statoWorkload = "$statoWorkload (come $corrispondente)" }
                Add-Riepilogo "Workload $($workload.Id)" $statoWorkload $Dotnet.Radice $true
            } elseif (-not $scrivibile) {
                Add-Riepilogo "Workload $($workload.Id)" 'Azione richiesta' $Dotnet.Radice $false
            } else {
                Add-Riepilogo "Workload $($workload.Id)" 'Mancante' $Dotnet.Radice $false
            }
        }
    } catch {
        foreach ($workload in $richiesti) { Add-Riepilogo "Workload $($workload.Id)" 'Errore' $Dotnet.Radice $false }
        Add-Indicazione "Workload .NET MAUI: $($_.Exception.Message)"
    }
}

function Invoke-FaseJdk {
    param([string]$DaProprieta)
    Write-Fase 'JDK (versione 17 o 21)'
    try {
        $jdk = Find-Jdk -DaProprieta $DaProprieta
        $statoJdk = 'Presente'
        if ($null -eq $jdk) {
            Write-Host "Nessun JDK 17 o 21 rilevato. Installazione di Microsoft OpenJDK 21 in $JdkUtente."
            Install-JdkUtente
            $jdk = Get-InformazioniJdk -Cartella $JdkUtente
            if ($null -eq $jdk -or ($jdk.Maggiore -ne 17 -and $jdk.Maggiore -ne 21)) {
                throw "Il JDK installato in $JdkUtente non risulta valido."
            }
            $statoJdk = 'Installato'
        }
        Write-Host "JDK $($jdk.Versione) in $($jdk.Percorso)."
        Add-Riepilogo 'JDK' "$statoJdk ($($jdk.Versione))" $jdk.Percorso $true
        return $jdk
    } catch {
        Add-Riepilogo 'JDK' 'Errore' $JdkUtente $false
        Add-Indicazione "JDK: $($_.Exception.Message)"
        return $null
    }
}

function Invoke-FaseSdkAndroid {
    param([string]$DaProprieta, $Jdk)
    Write-Fase 'SDK Android'
    $richiesti = @($PacchettiAndroid | Where-Object { -not ($SenzaEmulatore -and $_.Emulatore) })
    try {
        $sdk = Resolve-SdkAndroid -DaProprieta $DaProprieta -Richiesti $richiesti
        if ($sdk.Scrivibile) {
            [IO.Directory]::CreateDirectory($sdk.Percorso) | Out-Null
        }
    } catch {
        Add-Riepilogo 'SDK Android' 'Errore' $SdkAndroid $false
        Add-Indicazione "SDK Android: $($_.Exception.Message)"
        foreach ($pacchetto in $richiesti) { Add-Riepilogo "Android $($pacchetto.Id)" 'Non verificabile' '' $false }
        return $null
    }
    Write-Host "SDK Android in $($sdk.Percorso)."
    Add-Riepilogo 'SDK Android' $sdk.Stato $sdk.Percorso $true
    $flessibile = -not $sdk.Scrivibile
    $esiti = @{}
    if ($sdk.Origine) {
        try {
            Copy-PacchettiEsistenti -SdkOrigine $sdk.Origine -SdkDestinazione $sdk.Percorso -Richiesti $richiesti -Esiti $esiti
        } catch {
            Add-Indicazione "Copia dei pacchetti da $($sdk.Origine) non completata ($($_.Exception.Message)): i pacchetti mancanti vengono scaricati."
        }
    }
    $mancanti = @($richiesti | Where-Object { -not (Test-PacchettoAndroid -Sdk $sdk.Percorso -Pacchetto $_ -Flessibile $flessibile) })
    $fileLicenza = Join-Path $sdk.Percorso 'licenses\android-sdk-license'
    $licenzePresenti = Test-Path -LiteralPath $fileLicenza -PathType Leaf
    if ($sdk.Scrivibile -and ($mancanti.Count -gt 0 -or -not $licenzePresenti)) {
        try {
            if ($null -eq $Jdk) {
                throw 'il JDK non è disponibile e sdkmanager non può essere eseguito.'
            }
            Set-VariabileProcesso 'JAVA_HOME' $Jdk.Percorso
            $sdkmanager = Join-Path $sdk.Percorso 'cmdline-tools\latest\bin\sdkmanager.bat'
            if (-not (Test-Path -LiteralPath $sdkmanager -PathType Leaf)) {
                Write-Host 'Installazione di Android SDK Command-line Tools (cmdline-tools;latest).'
                Install-CmdlineTools -Sdk $sdk.Percorso
                if (-not (Test-Path -LiteralPath $sdkmanager -PathType Leaf)) {
                    throw "sdkmanager non è disponibile in $sdkmanager dopo l'installazione di cmdline-tools."
                }
                $esiti['cmdline-tools;latest'] = 'Installato'
            }
            Write-Host "Accettazione delle licenze dell'SDK Android."
            $codice = Approve-LicenzeAndroid -Sdkmanager $sdkmanager -Sdk $sdk.Percorso
            if ($codice -ne 0 -or -not (Test-Path -LiteralPath $fileLicenza -PathType Leaf)) {
                throw "l'accettazione delle licenze tramite sdkmanager è terminata con codice $codice senza registrare la licenza android-sdk-license."
            }
            $daInstallare = @($mancanti | Where-Object { -not (Test-PacchettoAndroid -Sdk $sdk.Percorso -Pacchetto $_ -Flessibile $false) } | ForEach-Object { $_.Id })
            if ($daInstallare.Count -gt 0) {
                Initialize-CartellaDownload
                $elencoPacchetti = Join-Path $CartellaDownload 'pacchetti-android.txt'
                [IO.File]::WriteAllLines($elencoPacchetti, [string[]]$daInstallare, (New-Object System.Text.ASCIIEncoding))
                Write-Host "Installazione dei pacchetti $($daInstallare -join ', '). L'operazione può richiedere diversi minuti."
                $codice = Invoke-ComandoVisibile -Eseguibile $sdkmanager -Argomenti @("--sdk_root=$($sdk.Percorso)", "--package_file=$elencoPacchetti") -Ingresso (New-RisposteAffermative -Numero 20)
                if ($codice -ne 0) {
                    Add-Indicazione "sdkmanager è terminato con codice $codice durante l'installazione dei pacchetti Android."
                }
                foreach ($identificativo in $daInstallare) {
                    if (-not $esiti.ContainsKey($identificativo)) { $esiti[$identificativo] = 'Installato' }
                }
            }
        } catch {
            Add-Indicazione "SDK Android: $($_.Exception.Message)"
        }
    }
    foreach ($pacchetto in $PacchettiAndroid) {
        $componente = "Android $($pacchetto.Id)"
        if ($SenzaEmulatore -and $pacchetto.Emulatore) {
            Add-Riepilogo $componente 'Non richiesto' '' $true
            continue
        }
        $cartellaPacchetto = Join-Path $sdk.Percorso $pacchetto.Cartella
        if ($flessibile -and $pacchetto.Id -eq 'cmdline-tools;latest') {
            $strumento = Find-StrumentoSdk -Sdk $sdk.Percorso -Nome 'sdkmanager.bat'
            if ($null -ne $strumento) { $cartellaPacchetto = Split-Path -Parent (Split-Path -Parent $strumento) }
        }
        if (Test-PacchettoAndroid -Sdk $sdk.Percorso -Pacchetto $pacchetto -Flessibile $flessibile) {
            $statoPacchetto = 'Presente'
            if ($esiti.ContainsKey($pacchetto.Id)) { $statoPacchetto = $esiti[$pacchetto.Id] }
            Add-Riepilogo $componente $statoPacchetto $cartellaPacchetto $true
        } else {
            Add-Riepilogo $componente 'Mancante' $cartellaPacchetto $false
        }
    }
    $cartellaLicenze = Join-Path $sdk.Percorso 'licenses'
    if (Test-Path -LiteralPath $fileLicenza -PathType Leaf) {
        Add-Riepilogo 'Licenze SDK Android' 'Accettate' $cartellaLicenze $true
    } elseif (-not $sdk.Scrivibile) {
        Add-Riepilogo 'Licenze SDK Android' 'Non modificabili (SDK in sola lettura)' $cartellaLicenze $true
    } else {
        Add-Riepilogo 'Licenze SDK Android' 'Non accettate' $cartellaLicenze $false
    }
    return $sdk
}

function Invoke-FaseEmulatore {
    param($Sdk, $Jdk)
    Write-Fase "Emulatore Android ($NomeAvd)"
    $componenteAvd = "Emulatore $NomeAvd"
    $componenteAccelerazione = 'Accelerazione emulatore'
    if ($SenzaEmulatore) {
        Add-Riepilogo $componenteAvd 'Non richiesto' '' $true
        Add-Riepilogo $componenteAccelerazione 'Non richiesto' '' $true
        return
    }
    if ($null -eq $Sdk) {
        Add-Riepilogo $componenteAvd 'Non verificabile' '' $false
        Add-Riepilogo $componenteAccelerazione 'Non verificabile' '' $false
        return
    }
    $cartellaAvd = Get-CartellaAvd
    $fileIni = Join-Path $cartellaAvd "$NomeAvd.ini"
    $cartellaDispositivo = Join-Path $cartellaAvd "$NomeAvd.avd"
    try {
        if (Test-Path -LiteralPath $fileIni -PathType Leaf) {
            Add-Riepilogo $componenteAvd 'Presente' $cartellaDispositivo $true
        } else {
            $immagine = $PacchettiAndroid | Where-Object { $_.Id -eq $ImmagineSistema } | Select-Object -First 1
            if (-not (Test-PacchettoAndroid -Sdk $Sdk.Percorso -Pacchetto $immagine -Flessibile $false)) {
                throw "l'immagine di sistema $ImmagineSistema non è installata."
            }
            if ($null -eq $Jdk) {
                throw 'il JDK non è disponibile e avdmanager non può essere eseguito.'
            }
            $avdmanager = Find-StrumentoSdk -Sdk $Sdk.Percorso -Nome 'avdmanager.bat'
            if ($null -eq $avdmanager) {
                throw "avdmanager non è disponibile nell'SDK Android."
            }
            Set-VariabileProcesso 'JAVA_HOME' $Jdk.Percorso
            Set-VariabileProcesso 'ANDROID_HOME' $Sdk.Percorso
            Set-VariabileProcesso 'ANDROID_SDK_ROOT' $Sdk.Percorso
            Write-Host "Creazione del dispositivo virtuale $NomeAvd (dispositivo $DispositivoAvd, immagine $ImmagineSistema)."
            $codice = Invoke-ComandoVisibile -Eseguibile $avdmanager -Argomenti @('create', 'avd', '--name', $NomeAvd, '--package', $ImmagineSistema, '--device', $DispositivoAvd) -Ingresso @('no')
            if ($codice -ne 0 -or -not (Test-Path -LiteralPath $fileIni -PathType Leaf)) {
                throw "avdmanager non ha creato il dispositivo virtuale (codice $codice)."
            }
            Add-Riepilogo $componenteAvd 'Creato' $cartellaDispositivo $true
        }
    } catch {
        Add-Riepilogo $componenteAvd 'Errore' $cartellaDispositivo $false
        Add-Indicazione "Emulatore $NomeAvd, $($_.Exception.Message)"
    }
    $emulatore = Join-Path $Sdk.Percorso 'emulator\emulator.exe'
    if (-not (Test-Path -LiteralPath $emulatore -PathType Leaf)) {
        Add-Riepilogo $componenteAccelerazione 'Non verificabile' $emulatore $false
        return
    }
    try {
        $risultato = Invoke-Comando -Eseguibile $emulatore -Argomenti @('-accel-check')
        $righe = @($risultato.Righe | ForEach-Object { $_.Trim() } | Where-Object { $_ })
        $codiceAccelerazione = $null
        for ($indice = 0; $indice -lt ($righe.Count - 1); $indice++) {
            if ($righe[$indice] -eq 'accel:') {
                $codiceAccelerazione = $righe[$indice + 1]
                break
            }
        }
        $descrizione = @($righe | Where-Object { $_ -ne 'accel:' -and $_ -ne 'accel' -and $_ -notmatch '^\d+$' }) -join ' '
        $disponibile = $risultato.Codice -eq 0
        if ($null -ne $codiceAccelerazione) { $disponibile = $codiceAccelerazione -eq '0' }
        if ($disponibile) {
            $tecnologia = [regex]::Match($descrizione, '\b(WHPX|AEHD|GVM|HAXM|KVM)\b').Value
            $statoAccelerazione = 'Disponibile'
            if ($tecnologia) { $statoAccelerazione = "Disponibile ($tecnologia)" }
            Add-Riepilogo $componenteAccelerazione $statoAccelerazione $emulatore $true
        } else {
            Add-Riepilogo $componenteAccelerazione 'Azione richiesta' $emulatore $false
            Add-Indicazione "L'accelerazione hardware dell'emulatore non è disponibile ($descrizione). Abilitare la funzionalità «Piattaforma hypervisor Windows» (Windows Hypervisor Platform) da «Attiva o disattiva funzionalità di Windows» oppure, da una console PowerShell avviata come amministratore, con il comando: Enable-WindowsOptionalFeature -Online -FeatureName HypervisorPlatform -All; riavviare quindi il computer. Verificare inoltre che la virtualizzazione dell'hardware (Intel VT-x o AMD-V) sia abilitata nelle impostazioni del firmware UEFI/BIOS."
        }
    } catch {
        Add-Riepilogo $componenteAccelerazione 'Errore' $emulatore $false
        Add-Indicazione "Verifica dell'accelerazione dell'emulatore: $($_.Exception.Message)"
    }
}

function Invoke-FaseProprieta {
    param($Sdk, $Jdk)
    Write-Fase $NomeFileProprieta
    $fileProprieta = Join-Path $Radice $NomeFileProprieta
    $percorsoSdk = $null
    if ($null -ne $Sdk) { $percorsoSdk = $Sdk.Percorso }
    $percorsoJdk = $null
    if ($null -ne $Jdk) { $percorsoJdk = $Jdk.Percorso }
    if (-not $percorsoSdk -and -not $percorsoJdk) {
        Add-Riepilogo $NomeFileProprieta 'Non scritto' $fileProprieta $false
        return
    }
    try {
        $statoProprieta = Write-ProprietaLocali -File $fileProprieta -Sdk $percorsoSdk -Java $percorsoJdk
        Add-Riepilogo $NomeFileProprieta $statoProprieta $fileProprieta ([bool]$percorsoSdk -and [bool]$percorsoJdk)
    } catch {
        Add-Riepilogo $NomeFileProprieta 'Errore' $fileProprieta $false
        Add-Indicazione "${NomeFileProprieta}: $($_.Exception.Message)"
    }
}

function Write-Riepilogo {
    Write-Host ''
    Write-Host 'Riepilogo' -ForegroundColor Cyan
    $tabella = $script:Riepilogo | Select-Object Componente, Stato, Percorso | Format-Table -AutoSize -Wrap | Out-String -Width 300
    Write-Host $tabella.TrimEnd()
    if ($script:Indicazioni.Count -gt 0) {
        Write-Host ''
        Write-Host 'Indicazioni' -ForegroundColor Yellow
        foreach ($indicazione in $script:Indicazioni) {
            Write-Host "- $indicazione"
        }
    }
    Write-Host ''
}

$codiceUscita = 1
try {
    if (-not $Radice) { $Radice = Split-Path -Parent $PSScriptRoot }
    $Radice = Get-PercorsoNormalizzato -Originale (Resolve-PercorsoUtente $Radice)
    if (-not (Test-Path -LiteralPath $Radice -PathType Container)) {
        throw "La radice del repository $Radice non esiste."
    }
    Write-Host 'Mobile Tools, verifica dei prerequisiti della postazione' -ForegroundColor Cyan
    Write-Host "Radice del repository: $Radice"
    Initialize-Rete
    Set-VariabileProcesso 'DOTNET_NOLOGO' '1'
    Set-VariabileProcesso 'DOTNET_SKIP_FIRST_TIME_EXPERIENCE' '1'
    $proprietaLocali = Read-ProprietaLocali -File (Join-Path $Radice $NomeFileProprieta)
    $dotnetRilevato = Invoke-FaseDotnet
    Invoke-FaseWorkload -Dotnet $dotnetRilevato
    $jdkRilevato = Invoke-FaseJdk -DaProprieta $proprietaLocali['JavaSdkDirectory']
    $sdkRilevato = Invoke-FaseSdkAndroid -DaProprieta $proprietaLocali['AndroidSdkDirectory'] -Jdk $jdkRilevato
    Invoke-FaseEmulatore -Sdk $sdkRilevato -Jdk $jdkRilevato
    Invoke-FaseProprieta -Sdk $sdkRilevato -Jdk $jdkRilevato
    Write-Riepilogo
    if (@($script:Riepilogo | Where-Object { -not $_.Pronto }).Count -eq 0) {
        Write-Host 'Tutti i componenti sono pronti.' -ForegroundColor Green
        $codiceUscita = 0
    } else {
        Write-Host 'Alcuni componenti richiedono un intervento: consultare le indicazioni riportate sopra.' -ForegroundColor Yellow
    }
} catch {
    Write-Host "Errore: $($_.Exception.Message)" -ForegroundColor Red
    $codiceUscita = 1
} finally {
    Remove-CartellaDownload
    Restore-VariabiliProcesso
}
exit $codiceUscita
