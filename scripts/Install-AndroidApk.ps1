<#
.SYNOPSIS
Installa l'APK di Mobile Tools su un dispositivo Android collegato via USB o sull'emulatore, tramite adb install -r.

.DESCRIPTION
Lo script individua adb nell'SDK Android della postazione (MobileTools.local.props, variabili ANDROID_HOME e ANDROID_SDK_ROOT, Visual Studio o percorsi noti), elenca i dispositivi collegati e installa l'APK indicato, mantenendo i dati dell'applicazione eventualmente già installata.

L'APK può essere indicato direttamente, oppure tramite una cartella: in questo caso viene scelto l'APK firmato più recente presente nella cartella e nelle sottocartelle. È accettato anche l'archivio .zip dell'artefatto scaricato da GitHub Actions (per esempio MobileTools-Android-APK.zip).

Lo script fornisce indicazioni specifiche quando nessun dispositivo è collegato, quando il dispositivo non ha autorizzato il debug USB, quando sono collegati più dispositivi (in tal caso occorre indicare il parametro -Seriale) e in caso di errore dell'installazione.

Il codice di uscita è 0 se l'installazione è riuscita, 1 in caso contrario.

.PARAMETER Apk
Percorso del file .apk, dell'archivio .zip dell'artefatto oppure di una cartella nella quale cercare l'APK più recente.

.PARAMETER Cartella
Cartella nella quale cercare l'APK firmato più recente, in alternativa al parametro -Apk.

.PARAMETER Seriale
Numero di serie del dispositivo di destinazione, come riportato da adb devices. Obbligatorio quando sono collegati più dispositivi.

.PARAMETER SdkAndroid
Cartella dell'SDK Android che contiene platform-tools\adb.exe. Se omessa viene utilizzato l'SDK configurato sulla postazione.

.PARAMETER ConsentiVersioneInferiore
Consente l'installazione di una versione inferiore a quella già presente sul dispositivo (opzione -d di adb install).

.PARAMETER Avvia
Avvia l'applicazione al termine dell'installazione.

.PARAMETER IdApplicazione
Identificativo dell'applicazione, utilizzato per l'avvio e nelle indicazioni di disinstallazione. Il valore predefinito è it.elettrondata.mobiletools.

.EXAMPLE
.\scripts\Install-AndroidApk.ps1 -Apk "$env:USERPROFILE\Downloads\it.elettrondata.mobiletools-Signed.apk"

Installa l'APK indicato sull'unico dispositivo collegato.

.EXAMPLE
.\scripts\Install-AndroidApk.ps1 -Cartella '.\src\MobileTools.App\bin\Release\net10.0-android' -Seriale emulator-5554 -Avvia

Installa sull'emulatore l'APK firmato più recente della cartella di compilazione e avvia l'applicazione.

.EXAMPLE
.\scripts\Install-AndroidApk.ps1 -Apk "$env:USERPROFILE\Downloads\MobileTools-Android-APK.zip"

Estrae l'APK dall'archivio dell'artefatto di GitHub Actions e lo installa.
#>
[CmdletBinding(DefaultParameterSetName = 'File')]
param(
    [Parameter(Mandatory = $true, ParameterSetName = 'File', Position = 0)]
    [string]$Apk,
    [Parameter(Mandatory = $true, ParameterSetName = 'Cartella')]
    [string]$Cartella,
    [string]$Seriale,
    [string]$SdkAndroid,
    [switch]$ConsentiVersioneInferiore,
    [switch]$Avvia,
    [string]$IdApplicazione = 'it.elettrondata.mobiletools'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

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

function Invoke-Comando {
    param(
        [Parameter(Mandatory = $true)][string]$Eseguibile,
        [string[]]$Argomenti = @()
    )
    $ErrorActionPreference = 'Continue'
    $global:LASTEXITCODE = 0
    $uscita = & $Eseguibile @Argomenti 2>&1
    $codice = $global:LASTEXITCODE
    $righe = @($uscita | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_ })
    return [pscustomobject]@{ Codice = $codice; Righe = $righe }
}

function Read-SdkDaProprieta {
    param([string]$File)
    if (-not (Test-Path -LiteralPath $File -PathType Leaf)) { return $null }
    try {
        $documento = New-Object System.Xml.XmlDocument
        $documento.XmlResolver = $null
        $documento.LoadXml([IO.File]::ReadAllText($File))
        $nodo = $documento.SelectSingleNode("//*[local-name()='AndroidSdkDirectory']")
        if ($null -ne $nodo -and -not [string]::IsNullOrWhiteSpace($nodo.InnerText)) {
            return [Uri]::UnescapeDataString($nodo.InnerText.Trim())
        }
    } catch {
        Write-Warning "Il file $File non è leggibile: viene ignorato."
    }
    return $null
}

function Get-SdkVisualStudio {
    $valori = New-Object 'System.Collections.Generic.List[string]'
    $chiaveBase = 'HKCU:\SOFTWARE\Xamarin\VisualStudio'
    if (Test-Path -LiteralPath $chiaveBase) {
        foreach ($chiave in @(Get-ChildItem -LiteralPath $chiaveBase -ErrorAction SilentlyContinue)) {
            $chiaveAndroid = "$($chiave.PSPath)\Android"
            if (Test-Path -LiteralPath $chiaveAndroid) {
                $proprieta = Get-ItemProperty -LiteralPath $chiaveAndroid -ErrorAction SilentlyContinue
                if ($null -ne $proprieta) {
                    $voce = $proprieta.PSObject.Properties['AndroidSdkDirectory']
                    if ($null -ne $voce -and -not [string]::IsNullOrWhiteSpace([string]$voce.Value)) {
                        $valori.Add([string]$voce.Value)
                    }
                }
            }
        }
    }
    return $valori.ToArray()
}

function Find-Adb {
    param([string]$RadiceRepository)
    if ($SdkAndroid) {
        $sdkIndicato = Resolve-PercorsoUtente $SdkAndroid
        $adbIndicato = Join-Path $sdkIndicato 'platform-tools\adb.exe'
        if (-not (Test-Path -LiteralPath $adbIndicato -PathType Leaf)) {
            throw "Nell'SDK indicato con -SdkAndroid ($sdkIndicato) non è presente platform-tools\adb.exe."
        }
        return $adbIndicato
    }
    $candidati = New-Object 'System.Collections.Generic.List[string]'
    $daProprieta = Read-SdkDaProprieta -File (Join-Path $RadiceRepository 'MobileTools.local.props')
    if ($daProprieta) { $candidati.Add($daProprieta) }
    if ($env:ANDROID_HOME) { $candidati.Add($env:ANDROID_HOME) }
    if ($env:ANDROID_SDK_ROOT) { $candidati.Add($env:ANDROID_SDK_ROOT) }
    foreach ($valore in @(Get-SdkVisualStudio)) { $candidati.Add($valore) }
    $candidati.Add((Join-Path $env:LOCALAPPDATA 'Android\Sdk'))
    if (${env:ProgramFiles(x86)}) { $candidati.Add((Join-Path ${env:ProgramFiles(x86)} 'Android\android-sdk')) }
    foreach ($candidato in $candidati) {
        $adb = Join-Path $candidato 'platform-tools\adb.exe'
        if (Test-Path -LiteralPath $adb -PathType Leaf) { return $adb }
    }
    $comando = Get-Command -Name 'adb.exe' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $comando) { return $comando.Path }
    throw "adb non è stato trovato. Eseguire scripts\Install-Prerequisites.ps1 per installare l'SDK Android, oppure indicare la cartella dell'SDK con il parametro -SdkAndroid."
}

function Find-ApkRecente {
    param([string]$CartellaRicerca)
    $file = @(Get-ChildItem -LiteralPath $CartellaRicerca -Filter '*.apk' -File -Recurse -ErrorAction SilentlyContinue |
        Sort-Object -Property @{ Expression = { $_.BaseName.EndsWith('-Signed', [StringComparison]::OrdinalIgnoreCase) }; Descending = $true }, @{ Expression = { $_.LastWriteTimeUtc }; Descending = $true })
    if ($file.Count -eq 0) {
        throw "Nella cartella $CartellaRicerca e nelle relative sottocartelle non è presente alcun file .apk."
    }
    return $file[0].FullName
}

function Get-Dispositivi {
    param([string]$Adb)
    $elenco = Invoke-Comando -Eseguibile $Adb -Argomenti @('devices', '-l')
    if ($elenco.Codice -ne 0) {
        throw "Il comando adb devices è terminato con codice $($elenco.Codice). $($elenco.Righe -join ' ')"
    }
    $dispositivi = New-Object 'System.Collections.Generic.List[object]'
    $intestazioneTrovata = $false
    foreach ($riga in $elenco.Righe) {
        if (-not $intestazioneTrovata) {
            if ($riga -match '^List of devices attached') { $intestazioneTrovata = $true }
            continue
        }
        if ([string]::IsNullOrWhiteSpace($riga) -or $riga.TrimStart().StartsWith('*')) { continue }
        $corrispondenza = [regex]::Match($riga, '^(?<seriale>\S+)\s+(?<stato>no permissions|\S+)(?<dettagli>.*)$')
        if (-not $corrispondenza.Success) { continue }
        $dettagli = $corrispondenza.Groups['dettagli'].Value
        $modello = [regex]::Match($dettagli, '\bmodel:(?<modello>\S+)').Groups['modello'].Value
        $dispositivi.Add([pscustomobject]@{
            Seriale = $corrispondenza.Groups['seriale'].Value
            Stato = $corrispondenza.Groups['stato'].Value
            Modello = $modello.Replace('_', ' ')
        })
    }
    return $dispositivi.ToArray()
}

function Write-Dispositivi {
    param($Dispositivi)
    $tabella = @($Dispositivi | ForEach-Object {
        [pscustomobject]@{ Seriale = $_.Seriale; Stato = (Get-DescrizioneStato -Stato $_.Stato); Modello = $_.Modello }
    }) | Format-Table -AutoSize | Out-String -Width 300
    Write-Host $tabella.TrimEnd()
}

function Get-DescrizioneStato {
    param([string]$Stato)
    switch ($Stato) {
        'device' { return 'pronto' }
        'unauthorized' { return 'debug USB non autorizzato' }
        'authorizing' { return 'autorizzazione in corso' }
        'offline' { return 'non raggiungibile' }
        'no permissions' { return 'permessi insufficienti' }
        'recovery' { return 'modalità di ripristino' }
        'sideload' { return 'modalità sideload' }
        'bootloader' { return 'bootloader' }
        default { return $Stato }
    }
}

function Get-MessaggioNonAutorizzato {
    param([string]$SerialeDispositivo)
    return "Il dispositivo $SerialeDispositivo non ha autorizzato il debug USB. Sbloccare lo schermo del dispositivo e confermare la richiesta «Consentire il debug USB?», selezionando «Consenti sempre da questo computer»; quindi eseguire nuovamente lo script. Se la richiesta non compare, scollegare e ricollegare il cavo oppure selezionare «Revoca autorizzazioni debug USB» nelle Opzioni sviluppatore e ripetere il collegamento."
}

function Get-MessaggioErroreInstallazione {
    param([string]$Codice, [string]$SerialeDispositivo)
    switch ($Codice) {
        'INSTALL_FAILED_UPDATE_INCOMPATIBLE' { return "Sul dispositivo è già installata una versione dell'applicazione firmata con un certificato diverso (per esempio una build di sviluppo oppure la versione distribuita da Google Play). Disinstallare la versione presente con il comando: adb -s $SerialeDispositivo uninstall $IdApplicazione (i dati locali dell'applicazione verranno eliminati) e ripetere l'installazione." }
        'INSTALL_FAILED_VERSION_DOWNGRADE' { return 'Sul dispositivo è installata una versione più recente di quella indicata. Per installare comunque la versione inferiore eseguire nuovamente lo script con il parametro -ConsentiVersioneInferiore.' }
        'INSTALL_FAILED_OLDER_SDK' { return "La versione di Android del dispositivo è inferiore alla minima supportata dall'applicazione (Android 5.0, livello API 21)." }
        'INSTALL_FAILED_NO_MATCHING_ABIS' { return "L'APK non contiene librerie native compatibili con l'architettura del processore del dispositivo." }
        'INSTALL_FAILED_INSUFFICIENT_STORAGE' { return 'Lo spazio di archiviazione disponibile sul dispositivo non è sufficiente. Liberare spazio e ripetere l''installazione.' }
        'INSTALL_FAILED_USER_RESTRICTED' { return "L'installazione tramite USB è stata rifiutata dal dispositivo. Confermare la richiesta di installazione sullo schermo; su alcuni dispositivi occorre inoltre abilitare l'opzione «Installa tramite USB» nelle Opzioni sviluppatore." }
        'INSTALL_FAILED_VERIFICATION_FAILURE' { return "L'installazione è stata bloccata dalla verifica delle applicazioni del dispositivo (Google Play Protect). Confermare l'installazione sullo schermo del dispositivo e ripetere l'operazione." }
        'INSTALL_FAILED_TEST_ONLY' { return "L'APK è contrassegnato come destinato esclusivamente ai test. Utilizzare l'APK generato dalla configurazione Release." }
        'INSTALL_PARSE_FAILED_NO_CERTIFICATES' { return "L'APK non è firmato. Utilizzare il file con suffisso -Signed.apk." }
        'INSTALL_PARSE_FAILED_NOT_APK' { return 'Il file indicato non è un APK valido.' }
        'INSTALL_FAILED_INVALID_APK' { return "Il file indicato non è un APK valido oppure è danneggiato. Scaricare nuovamente l'artefatto e ripetere l'installazione." }
        default { return "Installazione non riuscita ($Codice)." }
    }
}

$codiceUscita = 1
$cartellaTemporanea = $null
try {
    if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
        throw 'Lo script è destinato esclusivamente ai sistemi Windows.'
    }
    $radiceRepository = Get-PercorsoNormalizzato -Originale (Split-Path -Parent $PSScriptRoot)

    $origine = $Apk
    if ($PSCmdlet.ParameterSetName -eq 'Cartella') { $origine = $Cartella }
    $percorsoOrigine = Get-PercorsoNormalizzato -Originale (Resolve-PercorsoUtente $origine)
    if (-not (Test-Path -LiteralPath $percorsoOrigine)) {
        throw "Il percorso $percorsoOrigine non esiste."
    }
    if (Test-Path -LiteralPath $percorsoOrigine -PathType Container) {
        $fileApk = Find-ApkRecente -CartellaRicerca $percorsoOrigine
    } else {
        $estensione = [IO.Path]::GetExtension($percorsoOrigine).ToLowerInvariant()
        switch ($estensione) {
            '.apk' {
                $fileApk = $percorsoOrigine
            }
            '.zip' {
                $cartellaTemporanea = Join-Path ([IO.Path]::GetTempPath()) ('MobileTools-apk-' + [guid]::NewGuid().ToString('N'))
                Add-Type -AssemblyName System.IO.Compression.FileSystem
                [System.IO.Compression.ZipFile]::ExtractToDirectory($percorsoOrigine, $cartellaTemporanea)
                $fileApk = Find-ApkRecente -CartellaRicerca $cartellaTemporanea
            }
            '.aab' {
                throw "Il file indicato è un Android App Bundle (.aab), formato destinato al caricamento su Google Play e non installabile direttamente con adb. Utilizzare l'APK firmato."
            }
            default {
                throw "Il file $percorsoOrigine non è un APK: indicare un file .apk, l'archivio .zip dell'artefatto oppure una cartella."
            }
        }
    }
    if (-not [IO.Path]::GetFileNameWithoutExtension($fileApk).EndsWith('-Signed', [StringComparison]::OrdinalIgnoreCase)) {
        Write-Warning "Il nome del file $([IO.Path]::GetFileName($fileApk)) non termina con -Signed: se l'installazione non riesce, verificare di utilizzare l'APK firmato."
    }
    Write-Host "APK: $fileApk"

    $adb = Find-Adb -RadiceRepository $radiceRepository
    Write-Host "adb: $adb"
    $avvio = Invoke-Comando -Eseguibile $adb -Argomenti @('start-server')
    if ($avvio.Codice -ne 0) {
        throw "Impossibile avviare il server adb. $($avvio.Righe -join ' ')"
    }
    $dispositivi = @(Get-Dispositivi -Adb $adb)
    $pronti = @($dispositivi | Where-Object { $_.Stato -eq 'device' })
    $nonAutorizzati = @($dispositivi | Where-Object { $_.Stato -eq 'unauthorized' -or $_.Stato -eq 'authorizing' })

    if ($dispositivi.Count -gt 0) {
        Write-Host ''
        Write-Host 'Dispositivi collegati' -ForegroundColor Cyan
        Write-Dispositivi -Dispositivi $dispositivi
        Write-Host ''
    }

    $destinazione = $null
    if ($Seriale) {
        $destinazione = $dispositivi | Where-Object { $_.Seriale -eq $Seriale } | Select-Object -First 1
        if ($null -eq $destinazione) {
            throw "Il dispositivo con numero di serie $Seriale non risulta collegato. Verificare il collegamento ed eseguire adb devices per l'elenco dei dispositivi disponibili."
        }
        if ($destinazione.Stato -eq 'unauthorized' -or $destinazione.Stato -eq 'authorizing') {
            throw (Get-MessaggioNonAutorizzato -SerialeDispositivo $Seriale)
        }
        if ($destinazione.Stato -ne 'device') {
            throw "Il dispositivo $Seriale non è pronto per l'installazione (stato: $(Get-DescrizioneStato -Stato $destinazione.Stato)). Riavviare il dispositivo o ricollegare il cavo e ripetere l'operazione."
        }
    } elseif ($pronti.Count -eq 1) {
        $destinazione = $pronti[0]
    } elseif ($pronti.Count -gt 1) {
        throw "Sono collegati $($pronti.Count) dispositivi pronti: indicare il dispositivo di destinazione con il parametro -Seriale, per esempio -Seriale $($pronti[0].Seriale)."
    } elseif ($nonAutorizzati.Count -gt 0) {
        throw (Get-MessaggioNonAutorizzato -SerialeDispositivo $nonAutorizzati[0].Seriale)
    } else {
        $sdkAdb = Split-Path -Parent (Split-Path -Parent $adb)
        $emulatore = Join-Path $sdkAdb 'emulator\emulator.exe'
        $suggerimentoEmulatore = ''
        if (Test-Path -LiteralPath $emulatore -PathType Leaf) {
            $suggerimentoEmulatore = " Per utilizzare l'emulatore avviarlo con il comando: & '$emulatore' -avd MobileTools_API36, attendere il completamento dell'avvio ed eseguire nuovamente lo script."
        }
        throw "Nessun dispositivo collegato. Verificare che sul dispositivo siano attive le Opzioni sviluppatore e il Debug USB, che il cavo consenta il trasferimento dei dati e che sia installato il driver USB del produttore (per i dispositivi Google, il Google USB Driver).$suggerimentoEmulatore"
    }

    $serialeDestinazione = $destinazione.Seriale
    $versioneAndroid = (Invoke-Comando -Eseguibile $adb -Argomenti @('-s', $serialeDestinazione, 'shell', 'getprop', 'ro.build.version.release')).Righe -join ''
    $livelloApi = (Invoke-Comando -Eseguibile $adb -Argomenti @('-s', $serialeDestinazione, 'shell', 'getprop', 'ro.build.version.sdk')).Righe -join ''
    $descrizioneDispositivo = $serialeDestinazione
    if ($destinazione.Modello) { $descrizioneDispositivo = "$($destinazione.Modello) ($serialeDestinazione)" }
    Write-Host "Dispositivo di destinazione: $descrizioneDispositivo, Android $($versioneAndroid.Trim()) (API $($livelloApi.Trim()))"

    $argomentiInstallazione = New-Object 'System.Collections.Generic.List[string]'
    foreach ($argomento in @('-s', $serialeDestinazione, 'install', '-r')) { $argomentiInstallazione.Add($argomento) }
    if ($ConsentiVersioneInferiore) { $argomentiInstallazione.Add('-d') }
    $argomentiInstallazione.Add($fileApk)
    Write-Host 'Installazione in corso.'
    $installazione = Invoke-Comando -Eseguibile $adb -Argomenti $argomentiInstallazione.ToArray()
    $testoInstallazione = $installazione.Righe -join "`n"
    if ($installazione.Codice -eq 0 -and $testoInstallazione -match '(?m)^\s*Success\s*$') {
        Write-Host 'Installazione completata.' -ForegroundColor Green
        if ($Avvia) {
            $lancio = Invoke-Comando -Eseguibile $adb -Argomenti @('-s', $serialeDestinazione, 'shell', 'monkey', '-p', $IdApplicazione, '-c', 'android.intent.category.LAUNCHER', '1')
            if ($lancio.Codice -eq 0 -and ($lancio.Righe -join ' ') -match 'Events injected:\s*1') {
                Write-Host "Applicazione $IdApplicazione avviata."
            } else {
                Write-Warning "Impossibile avviare l'applicazione $IdApplicazione. $($lancio.Righe -join ' ')"
            }
        }
        $codiceUscita = 0
    } else {
        $codiceErrore = [regex]::Match($testoInstallazione, '\b(INSTALL_[A-Z_]+)\b').Groups[1].Value
        foreach ($riga in $installazione.Righe) { Write-Host $riga }
        if ($codiceErrore) {
            throw (Get-MessaggioErroreInstallazione -Codice $codiceErrore -SerialeDispositivo $serialeDestinazione)
        }
        throw "Installazione non riuscita (codice di uscita di adb $($installazione.Codice))."
    }
} catch {
    Write-Host "Errore: $($_.Exception.Message)" -ForegroundColor Red
    $codiceUscita = 1
} finally {
    if ($cartellaTemporanea -and (Test-Path -LiteralPath $cartellaTemporanea)) {
        Remove-Item -LiteralPath $cartellaTemporanea -Recurse -Force
    }
}
exit $codiceUscita
