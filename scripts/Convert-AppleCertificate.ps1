<#
.SYNOPSIS
Unisce il certificato Apple Distribution scaricato dal portale Apple Developer e la chiave privata in un file .p12 e prepara i valori base64 dei segreti IOS_* di GitHub Actions.

.DESCRIPTION
Lo script, eseguibile su Windows senza un Mac:

- converte il certificato .cer scaricato da Apple (formato DER) in formato PEM;
- verifica che la chiave privata creata con New-AppleSigningRequest.ps1 corrisponda al certificato e che il certificato sia in corso di validità;
- unisce chiave e certificato in un file .p12 protetto da password. Il file viene cifrato con l'algoritmo PBE-SHA1-3DES e protetto con un MAC SHA-1, formato importabile dal portachiavi di macOS (comando security import) su tutte le versioni del sistema operativo. Con OpenSSL 3 il risultato equivale a quello dell'opzione -legacy, senza richiedere il provider legacy, che non è disponibile in tutte le distribuzioni di OpenSSL per Windows;
- scrive in file .txt, nella cartella dei segreti, la codifica base64 del file .p12 (segreto IOS_CERTIFICATE_P12_BASE64) e, se indicato, del profilo di provisioning .mobileprovision (segreto IOS_PROVISIONING_PROFILE_BASE64).

Se viene indicato il profilo di provisioning, lo script ne riporta nome, team, tipo di distribuzione, App ID e data di scadenza, e verifica che il profilo includa il certificato convertito.

I valori base64 e le password non vengono mai visualizzati a video.

.PARAMETER Certificato
Percorso del certificato .cer scaricato dal portale Apple Developer (formato DER oppure PEM).

.PARAMETER ChiavePrivata
Percorso della chiave privata creata con New-AppleSigningRequest.ps1. Il valore predefinito è il file <NomeFile>.key nella cartella dei segreti.

.PARAMETER ProfiloProvisioning
Percorso del profilo di provisioning .mobileprovision scaricato dal portale Apple Developer. Facoltativo.

.PARAMETER Password
Password del file .p12 come SecureString, valore del segreto IOS_CERTIFICATE_PASSWORD. Se omessa viene richiesta in modo interattivo, con conferma. Deve contenere almeno 8 caratteri.

.PARAMETER Cartella
Cartella dei segreti nella quale scrivere il file .p12 e i file base64. Il valore predefinito è %USERPROFILE%\MobileTools-segreti. La cartella non può trovarsi all'interno del repository.

.PARAMETER NomeFile
Nome di base dei file generati. Il valore predefinito è apple-distribution: vengono creati apple-distribution.pem, apple-distribution.p12 e apple-distribution.p12.base64.txt.

.PARAMETER OpenSsl
Percorso completo di openssl.exe. Se omesso viene cercato nell'installazione di Git per Windows e nel PATH.

.EXAMPLE
.\scripts\Convert-AppleCertificate.ps1 -Certificato "$env:USERPROFILE\Downloads\distribution.cer" -ProfiloProvisioning "$env:USERPROFILE\Downloads\Mobile_Tools_App_Store.mobileprovision"

Crea apple-distribution.p12 e i file base64 del certificato e del profilo nella cartella %USERPROFILE%\MobileTools-segreti, richiedendo la password in modo interattivo.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$Certificato,
    [string]$ChiavePrivata,
    [string]$ProfiloProvisioning,
    [System.Security.SecureString]$Password,
    [string]$Cartella,
    [string]$NomeFile = 'apple-distribution',
    [string]$OpenSsl
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$NomeVariabilePassword = 'MOBILETOOLS_P12_PASSWORD'
$LunghezzaMinimaPassword = 8
$IdentificativoApplicazione = 'it.elettrondata.mobiletools'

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

function Test-PercorsoInterno {
    param([string]$Percorso, [string]$Base)
    $percorsoConSeparatore = $Percorso.TrimEnd('\') + '\'
    $baseConSeparatore = $Base.TrimEnd('\') + '\'
    return $percorsoConSeparatore.StartsWith($baseConSeparatore, [StringComparison]::OrdinalIgnoreCase)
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

function ConvertTo-TestoInChiaro {
    param([System.Security.SecureString]$Valore)
    $puntatore = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($Valore)
    try {
        return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($puntatore)
    } finally {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($puntatore)
    }
}

function ConvertTo-TestoAscii {
    param([string]$Valore)
    $scomposto = $Valore.Trim().Normalize([Text.NormalizationForm]::FormD)
    $costruttore = New-Object System.Text.StringBuilder
    foreach ($carattere in $scomposto.ToCharArray()) {
        $categoria = [Globalization.CharUnicodeInfo]::GetUnicodeCategory($carattere)
        if ($categoria -ne [Globalization.UnicodeCategory]::NonSpacingMark -and [int]$carattere -ge 32 -and [int]$carattere -lt 127) {
            [void]$costruttore.Append($carattere)
        }
    }
    return $costruttore.ToString().Trim()
}

function Find-OpenSsl {
    if ($OpenSsl) {
        $indicato = Resolve-PercorsoUtente $OpenSsl
        if (-not (Test-Path -LiteralPath $indicato -PathType Leaf)) {
            throw "Il file indicato con -OpenSsl ($indicato) non esiste."
        }
        return $indicato
    }
    $radiciGit = New-Object 'System.Collections.Generic.List[string]'
    $chiaveGit = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\GitForWindows' -ErrorAction SilentlyContinue
    if ($null -ne $chiaveGit) {
        $voce = $chiaveGit.PSObject.Properties['InstallPath']
        if ($null -ne $voce -and $voce.Value) { $radiciGit.Add([string]$voce.Value) }
    }
    $git = Get-Command -Name 'git.exe' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $git) { $radiciGit.Add((Split-Path -Parent (Split-Path -Parent $git.Path))) }
    $radiciGit.Add((Join-Path $env:ProgramFiles 'Git'))
    if (${env:ProgramFiles(x86)}) { $radiciGit.Add((Join-Path ${env:ProgramFiles(x86)} 'Git')) }
    $radiciGit.Add((Join-Path $env:LOCALAPPDATA 'Programs\Git'))
    foreach ($radiceGit in $radiciGit) {
        foreach ($relativo in @('mingw64\bin\openssl.exe', 'usr\bin\openssl.exe')) {
            $candidato = Join-Path $radiceGit $relativo
            if (Test-Path -LiteralPath $candidato -PathType Leaf) { return $candidato }
        }
    }
    $comando = Get-Command -Name 'openssl.exe' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $comando) { return $comando.Path }
    throw 'OpenSSL non è stato trovato. Installare Git per Windows, che include OpenSSL, oppure indicare il percorso di openssl.exe con il parametro -OpenSsl.'
}

function Get-ChiavePubblica {
    param([string[]]$Righe)
    $blocco = [regex]::Match(($Righe -join "`n"), '-----BEGIN PUBLIC KEY-----(?<corpo>[A-Za-z0-9+/=\s]+)-----END PUBLIC KEY-----')
    if (-not $blocco.Success) { return $null }
    return ($blocco.Groups['corpo'].Value -replace '\s', '')
}

function Read-PasswordP12 {
    if ($null -ne $Password) {
        $testo = ConvertTo-TestoInChiaro -Valore $Password
        if ($testo.Length -lt $LunghezzaMinimaPassword) {
            throw "La password indicata deve contenere almeno $LunghezzaMinimaPassword caratteri."
        }
        return $testo
    }
    for ($tentativo = 1; $tentativo -le 3; $tentativo++) {
        $prima = ConvertTo-TestoInChiaro -Valore (Read-Host -Prompt "Password del file .p12 (almeno $LunghezzaMinimaPassword caratteri)" -AsSecureString)
        if ($prima.Length -lt $LunghezzaMinimaPassword) {
            Write-Host "La password deve contenere almeno $LunghezzaMinimaPassword caratteri." -ForegroundColor Yellow
            continue
        }
        $conferma = ConvertTo-TestoInChiaro -Valore (Read-Host -Prompt 'Conferma della password del file .p12' -AsSecureString)
        if ([string]::Equals($prima, $conferma, [StringComparison]::Ordinal)) {
            return $prima
        }
        Write-Host 'Le due password non coincidono.' -ForegroundColor Yellow
    }
    throw 'Password non confermata: operazione annullata.'
}

function Get-VociDizionario {
    param($Dizionario)
    $voci = @{}
    if ($null -eq $Dizionario) { return $voci }
    $chiaveCorrente = $null
    foreach ($figlio in @($Dizionario.ChildNodes)) {
        if ($figlio.NodeType -ne [System.Xml.XmlNodeType]::Element) { continue }
        if ($figlio.LocalName -eq 'key') {
            $chiaveCorrente = $figlio.InnerText
        } elseif ($null -ne $chiaveCorrente) {
            $voci[$chiaveCorrente] = $figlio
            $chiaveCorrente = $null
        }
    }
    return $voci
}

function Get-TestoVoce {
    param([hashtable]$Voci, [string]$Chiave)
    if (-not $Voci.ContainsKey($Chiave)) { return $null }
    return $Voci[$Chiave].InnerText.Trim()
}

function Get-BooleanoVoce {
    param([hashtable]$Voci, [string]$Chiave)
    if (-not $Voci.ContainsKey($Chiave)) { return $false }
    return ($Voci[$Chiave].LocalName -eq 'true')
}

function Read-ProfiloProvisioning {
    param([string]$File)
    $contenuto = [IO.File]::ReadAllBytes($File)
    $testoLatino = [Text.Encoding]::GetEncoding(28591).GetString($contenuto)
    $inizio = $testoLatino.IndexOf('<?xml', [StringComparison]::Ordinal)
    $fine = $testoLatino.IndexOf('</plist>', [StringComparison]::Ordinal)
    if ($inizio -lt 0 -or $fine -lt $inizio) {
        throw "Il file $File non contiene un profilo di provisioning valido."
    }
    $lunghezza = $fine + '</plist>'.Length - $inizio
    $testoXml = [Text.Encoding]::UTF8.GetString($contenuto, $inizio, $lunghezza)
    $impostazioni = New-Object System.Xml.XmlReaderSettings
    $impostazioni.DtdProcessing = [System.Xml.DtdProcessing]::Ignore
    $impostazioni.XmlResolver = $null
    $lettoreTesto = New-Object System.IO.StringReader($testoXml)
    $lettore = [System.Xml.XmlReader]::Create($lettoreTesto, $impostazioni)
    try {
        $documento = New-Object System.Xml.XmlDocument
        $documento.XmlResolver = $null
        $documento.Load($lettore)
    } finally {
        $lettore.Dispose()
        $lettoreTesto.Dispose()
    }
    $dizionarioRadice = $documento.SelectSingleNode('/plist/dict')
    if ($null -eq $dizionarioRadice) {
        throw "Il file $File non contiene un dizionario plist valido."
    }
    $voci = Get-VociDizionario -Dizionario $dizionarioRadice
    $diritti = @{}
    if ($voci.ContainsKey('Entitlements')) { $diritti = Get-VociDizionario -Dizionario $voci['Entitlements'] }
    $team = $null
    if ($voci.ContainsKey('TeamIdentifier')) {
        $primoTeam = $voci['TeamIdentifier'].SelectSingleNode('string')
        if ($null -ne $primoTeam) { $team = $primoTeam.InnerText.Trim() }
    }
    $scadenza = $null
    $testoScadenza = Get-TestoVoce -Voci $voci -Chiave 'ExpirationDate'
    if ($testoScadenza) {
        $scadenza = [DateTimeOffset]::Parse($testoScadenza, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AssumeUniversal)
    }
    $numeroDispositivi = 0
    if ($voci.ContainsKey('ProvisionedDevices')) { $numeroDispositivi = @($voci['ProvisionedDevices'].SelectNodes('string')).Count }
    $certificatiProfilo = New-Object 'System.Collections.Generic.List[string]'
    if ($voci.ContainsKey('DeveloperCertificates')) {
        foreach ($dato in @($voci['DeveloperCertificates'].SelectNodes('data'))) {
            $certificatiProfilo.Add(($dato.InnerText -replace '\s', ''))
        }
    }
    $nomeProfilo = Get-TestoVoce -Voci $voci -Chiave 'Name'
    $nomeTeam = Get-TestoVoce -Voci $voci -Chiave 'TeamName'
    $identificativoApp = Get-TestoVoce -Voci $diritti -Chiave 'application-identifier'
    $tuttiDispositivi = Get-BooleanoVoce -Voci $voci -Chiave 'ProvisionsAllDevices'
    $debugConsentito = Get-BooleanoVoce -Voci $diritti -Chiave 'get-task-allow'
    return [pscustomobject]@{
        Nome = $nomeProfilo
        NomeTeam = $nomeTeam
        IdentificativoTeam = $team
        Scadenza = $scadenza
        IdentificativoApp = $identificativoApp
        TuttiDispositivi = $tuttiDispositivi
        NumeroDispositivi = $numeroDispositivi
        DebugConsentito = $debugConsentito
        Certificati = $certificatiProfilo.ToArray()
    }
}

function Get-TipoProfilo {
    param($Profilo)
    if ($Profilo.TuttiDispositivi) { return 'Distribuzione aziendale (Enterprise)' }
    if ($Profilo.DebugConsentito) { return 'Sviluppo (Development)' }
    if ($Profilo.NumeroDispositivi -gt 0) { return "Ad Hoc ($($Profilo.NumeroDispositivi) dispositivi registrati)" }
    return 'App Store Connect (App Store e TestFlight)'
}

$codiceUscita = 1
$fileConfigurazione = $null
$configurazioneOriginale = [Environment]::GetEnvironmentVariable('OPENSSL_CONF', 'Process')
try {
    if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
        throw 'Lo script è destinato esclusivamente ai sistemi Windows.'
    }
    if ($NomeFile -match '[\\/:*?"<>|]') {
        throw 'Il nome di base dei file contiene caratteri non ammessi.'
    }
    $radiceRepository = Get-PercorsoNormalizzato -Originale (Split-Path -Parent $PSScriptRoot)
    if (-not $Cartella) { $Cartella = Join-Path $env:USERPROFILE 'MobileTools-segreti' }
    $cartellaSegreti = Get-PercorsoNormalizzato -Originale (Resolve-PercorsoUtente $Cartella)
    if (Test-PercorsoInterno -Percorso $cartellaSegreti -Base $radiceRepository) {
        throw "La cartella $cartellaSegreti si trova all'interno del repository: il file .p12 e i valori base64 devono essere conservati in una cartella esterna."
    }
    $fileCertificato = Get-PercorsoNormalizzato -Originale (Resolve-PercorsoUtente $Certificato)
    if (-not (Test-Path -LiteralPath $fileCertificato -PathType Leaf)) {
        throw "Il certificato $fileCertificato non esiste."
    }
    if ($ChiavePrivata) {
        $fileChiave = Get-PercorsoNormalizzato -Originale (Resolve-PercorsoUtente $ChiavePrivata)
    } else {
        $fileChiave = Join-Path $cartellaSegreti "$NomeFile.key"
    }
    if (-not (Test-Path -LiteralPath $fileChiave -PathType Leaf)) {
        throw "La chiave privata $fileChiave non esiste. Indicare con -ChiavePrivata il file .key creato da New-AppleSigningRequest.ps1 per la richiesta di firma caricata sul portale Apple Developer."
    }
    $fileProfilo = $null
    if ($ProfiloProvisioning) {
        $fileProfilo = Get-PercorsoNormalizzato -Originale (Resolve-PercorsoUtente $ProfiloProvisioning)
        if (-not (Test-Path -LiteralPath $fileProfilo -PathType Leaf)) {
            throw "Il profilo di provisioning $fileProfilo non esiste."
        }
    }

    $eseguibileOpenSsl = Find-OpenSsl
    $versione = Invoke-Comando -Eseguibile $eseguibileOpenSsl -Argomenti @('version')
    Write-Host "OpenSSL: $eseguibileOpenSsl ($($versione.Righe -join ' '))"
    [IO.Directory]::CreateDirectory($cartellaSegreti) | Out-Null

    $fileConfigurazione = Join-Path ([IO.Path]::GetTempPath()) ('mobiletools-openssl-' + [guid]::NewGuid().ToString('N') + '.cnf')
    $righeConfigurazione = @(
        '[ req ]'
        'distinguished_name = dn_richiesta'
        'prompt = no'
        '[ dn_richiesta ]'
        'CN = Mobile Tools'
    )
    [IO.File]::WriteAllLines($fileConfigurazione, [string[]]$righeConfigurazione, (New-Object System.Text.ASCIIEncoding))
    [Environment]::SetEnvironmentVariable('OPENSSL_CONF', $fileConfigurazione, 'Process')

    $byteCertificato = [IO.File]::ReadAllBytes($fileCertificato)
    $testoCertificato = [Text.Encoding]::ASCII.GetString($byteCertificato)
    $formatoIngresso = 'DER'
    $der = $byteCertificato
    $bloccoPem = [regex]::Match($testoCertificato, '-----BEGIN CERTIFICATE-----(?<corpo>[A-Za-z0-9+/=\s]+)-----END CERTIFICATE-----')
    if ($bloccoPem.Success) {
        $formatoIngresso = 'PEM'
        $der = [Convert]::FromBase64String(($bloccoPem.Groups['corpo'].Value -replace '\s', ''))
    }
    $filePem = Join-Path $cartellaSegreti "$NomeFile.pem"
    Write-Host "Conversione del certificato ($formatoIngresso) in formato PEM."
    $conversione = Invoke-Comando -Eseguibile $eseguibileOpenSsl -Argomenti @('x509', '-inform', $formatoIngresso, '-in', $fileCertificato, '-out', $filePem)
    if ($conversione.Codice -ne 0 -or -not (Test-Path -LiteralPath $filePem -PathType Leaf)) {
        throw "OpenSSL non ha convertito il certificato (codice $($conversione.Codice)). $($conversione.Righe -join ' ')"
    }

    $oggettoCertificato = [System.Security.Cryptography.X509Certificates.X509Certificate2]::new([byte[]]$der)
    $nomeComune = $oggettoCertificato.GetNameInfo([System.Security.Cryptography.X509Certificates.X509NameType]::SimpleName, $false)
    $teamCertificato = [regex]::Match($oggettoCertificato.Subject, '(?:^|,\s*)OU=(?<team>[A-Z0-9]{10})(?:,|$)').Groups['team'].Value
    if ($oggettoCertificato.NotAfter -lt [DateTime]::Now) {
        throw "Il certificato $nomeComune è scaduto il $($oggettoCertificato.NotAfter.ToString('dd/MM/yyyy', [Globalization.CultureInfo]::InvariantCulture)): occorre emettere un nuovo certificato sul portale Apple Developer."
    }
    if ($nomeComune -notmatch '^(Apple Distribution|iPhone Distribution)') {
        Write-Warning "Il certificato $nomeComune non è di tipo Apple Distribution: per firmare le build destinate ad App Store, TestFlight o alla distribuzione Ad Hoc occorre un certificato Apple Distribution."
    }

    $pubblicaCertificato = Invoke-Comando -Eseguibile $eseguibileOpenSsl -Argomenti @('x509', '-in', $filePem, '-noout', '-pubkey')
    $pubblicaChiave = Invoke-Comando -Eseguibile $eseguibileOpenSsl -Argomenti @('pkey', '-in', $fileChiave, '-pubout')
    $corpoCertificato = Get-ChiavePubblica -Righe $pubblicaCertificato.Righe
    $corpoChiave = Get-ChiavePubblica -Righe $pubblicaChiave.Righe
    if ($pubblicaCertificato.Codice -ne 0 -or $pubblicaChiave.Codice -ne 0 -or -not $corpoCertificato -or -not $corpoChiave) {
        throw "Impossibile leggere la chiave pubblica del certificato o della chiave privata. $($pubblicaCertificato.Righe -join ' ') $($pubblicaChiave.Righe -join ' ')"
    }
    if (-not [string]::Equals($corpoCertificato, $corpoChiave, [StringComparison]::Ordinal)) {
        throw "La chiave privata $fileChiave non corrisponde al certificato $fileCertificato. Utilizzare la chiave creata insieme alla richiesta di firma caricata sul portale Apple Developer."
    }
    Write-Host 'La chiave privata corrisponde al certificato.'

    $profilo = $null
    if ($fileProfilo) {
        $profilo = Read-ProfiloProvisioning -File $fileProfilo
    }

    $passwordInChiaro = Read-PasswordP12
    $fileP12 = Join-Path $cartellaSegreti "$NomeFile.p12"
    $fileP12Base64 = "$fileP12.base64.txt"
    $nomeAmichevole = ConvertTo-TestoAscii $nomeComune
    if (-not $nomeAmichevole) { $nomeAmichevole = 'Apple Distribution' }
    [Environment]::SetEnvironmentVariable($NomeVariabilePassword, $passwordInChiaro, 'Process')
    $passwordInChiaro = $null
    try {
        Write-Host 'Creazione del file .p12.'
        $argomentiEsportazione = @(
            'pkcs12', '-export',
            '-inkey', $fileChiave,
            '-in', $filePem,
            '-out', $fileP12,
            '-name', $nomeAmichevole,
            '-certpbe', 'PBE-SHA1-3DES',
            '-keypbe', 'PBE-SHA1-3DES',
            '-macalg', 'sha1',
            '-passout', "env:$NomeVariabilePassword"
        )
        $esportazione = Invoke-Comando -Eseguibile $eseguibileOpenSsl -Argomenti $argomentiEsportazione
        if ($esportazione.Codice -ne 0 -or -not (Test-Path -LiteralPath $fileP12 -PathType Leaf)) {
            throw "OpenSSL non ha creato il file .p12 (codice $($esportazione.Codice)). $($esportazione.Righe -join ' ')"
        }
        $verificaP12 = Invoke-Comando -Eseguibile $eseguibileOpenSsl -Argomenti @('pkcs12', '-in', $fileP12, '-noout', '-passin', "env:$NomeVariabilePassword")
        if ($verificaP12.Codice -ne 0) {
            throw "La verifica del file .p12 non è riuscita. $($verificaP12.Righe -join ' ')"
        }
    } finally {
        [Environment]::SetEnvironmentVariable($NomeVariabilePassword, $null, 'Process')
    }
    [IO.File]::WriteAllText($fileP12Base64, [Convert]::ToBase64String([IO.File]::ReadAllBytes($fileP12)), (New-Object System.Text.ASCIIEncoding))

    $fileProfiloBase64 = $null
    if ($fileProfilo) {
        $fileProfiloBase64 = Join-Path $cartellaSegreti ([IO.Path]::GetFileName($fileProfilo) + '.base64.txt')
        [IO.File]::WriteAllText($fileProfiloBase64, [Convert]::ToBase64String([IO.File]::ReadAllBytes($fileProfilo)), (New-Object System.Text.ASCIIEncoding))
    }

    Write-Host ''
    Write-Host 'Conversione completata.' -ForegroundColor Green
    Write-Host "Identità di firma:      $nomeComune"
    if ($teamCertificato) { Write-Host "Team:                   $teamCertificato" }
    Write-Host "Scadenza certificato:   $($oggettoCertificato.NotAfter.ToString('dd/MM/yyyy HH:mm', [Globalization.CultureInfo]::InvariantCulture))"
    Write-Host "Certificato PEM:        $filePem"
    Write-Host "File .p12:              $fileP12"
    Write-Host "Base64 del file .p12:   $fileP12Base64"

    if ($null -ne $profilo) {
        Write-Host ''
        Write-Host 'Profilo di provisioning' -ForegroundColor Cyan
        Write-Host "Nome:                   $($profilo.Nome)"
        Write-Host "Team:                   $($profilo.NomeTeam) ($($profilo.IdentificativoTeam))"
        Write-Host "Tipo:                   $(Get-TipoProfilo -Profilo $profilo)"
        Write-Host "App ID:                 $($profilo.IdentificativoApp)"
        if ($null -ne $profilo.Scadenza) {
            Write-Host "Scadenza:               $($profilo.Scadenza.ToString('dd/MM/yyyy HH:mm zzz', [Globalization.CultureInfo]::InvariantCulture))"
        }
        Write-Host "Base64 del profilo:     $fileProfiloBase64"
        $derBase64 = [Convert]::ToBase64String([byte[]]$der)
        if (-not ($profilo.Certificati -ccontains $derBase64)) {
            Write-Warning 'Il profilo di provisioning non include il certificato convertito: la firma non riuscirebbe. Modificare il profilo sul portale Apple Developer selezionando il certificato Apple Distribution corretto, scaricarlo nuovamente e ripetere la conversione.'
        }
        if ($null -ne $profilo.Scadenza -and $profilo.Scadenza -lt [DateTimeOffset]::Now) {
            Write-Warning 'Il profilo di provisioning è scaduto: rigenerarlo sul portale Apple Developer.'
        }
        if ($profilo.IdentificativoApp -and -not ($profilo.IdentificativoApp.EndsWith(".$IdentificativoApplicazione", [StringComparison]::Ordinal) -or $profilo.IdentificativoApp.EndsWith('.*', [StringComparison]::Ordinal))) {
            Write-Warning "Il profilo è associato all'App ID $($profilo.IdentificativoApp), diverso dal bundle identifier dell'applicazione ($IdentificativoApplicazione)."
        }
        if ($profilo.DebugConsentito) {
            Write-Warning 'Il profilo è di sviluppo: per App Store e TestFlight occorre un profilo di distribuzione App Store Connect.'
        } elseif ($profilo.NumeroDispositivi -gt 0) {
            Write-Warning 'Il profilo Ad Hoc consente l''installazione sui soli dispositivi registrati e non è accettato da App Store Connect per TestFlight.'
        }
    }

    Write-Host ''
    Write-Host 'Segreti da creare nel repository GitHub (Settings > Secrets and variables > Actions > New repository secret):' -ForegroundColor Cyan
    $valoreProfilo = 'eseguire nuovamente lo script con il parametro -ProfiloProvisioning'
    if ($fileProfiloBase64) { $valoreProfilo = "contenuto del file $fileProfiloBase64" }
    $segreti = @(
        [pscustomobject]@{ Segreto = 'IOS_CERTIFICATE_P12_BASE64'; Valore = "contenuto del file $fileP12Base64" }
        [pscustomobject]@{ Segreto = 'IOS_CERTIFICATE_PASSWORD'; Valore = 'password del file .p12 indicata durante la conversione (non visualizzata)' }
        [pscustomobject]@{ Segreto = 'IOS_PROVISIONING_PROFILE_BASE64'; Valore = $valoreProfilo }
    )
    Write-Host (($segreti | Format-Table -AutoSize -Wrap | Out-String -Width 300).TrimEnd())
    Write-Host ''
    Write-Host 'Per copiare un valore base64 negli appunti senza visualizzarlo:'
    Write-Host "  Get-Content -LiteralPath '$fileP12Base64' -Raw | Set-Clipboard"
    Write-Host ''
    Write-Host 'Caricamento facoltativo su TestFlight' -ForegroundColor Cyan
    Write-Host 'In App Store Connect (Users and Access > Integrations > App Store Connect API) generare una chiave API con ruolo App Manager e creare i segreti APPSTORE_API_KEY_ID (Key ID), APPSTORE_API_ISSUER_ID (Issuer ID) e APPSTORE_API_PRIVATE_KEY (contenuto del file AuthKey_<Key ID>.p8, scaricabile una sola volta).'
    Write-Host ''
    Write-Host 'Avvertenze' -ForegroundColor Yellow
    Write-Host '- Conservare il file .p12, la chiave privata e la password in un archivio sicuro e non inserirli nel repository.'
    Write-Host '- Dopo aver creato i segreti eliminare i file base64 dalla cartella dei segreti.'
    $codiceUscita = 0
} catch {
    Write-Host "Errore: $($_.Exception.Message)" -ForegroundColor Red
    $codiceUscita = 1
} finally {
    [Environment]::SetEnvironmentVariable('OPENSSL_CONF', $configurazioneOriginale, 'Process')
    [Environment]::SetEnvironmentVariable($NomeVariabilePassword, $null, 'Process')
    if ($fileConfigurazione -and (Test-Path -LiteralPath $fileConfigurazione)) {
        Remove-Item -LiteralPath $fileConfigurazione -Force
    }
}
exit $codiceUscita
