<#
.SYNOPSIS
Crea su Windows, con OpenSSL, la chiave privata e la richiesta di firma del certificato (CSR) da caricare sul portale Apple Developer.

.DESCRIPTION
Lo script individua OpenSSL (incluso in Git per Windows, oppure presente nel PATH) e genera, nella cartella dei segreti esterna al repository:

- una chiave privata RSA a 2048 bit (file .key);
- una richiesta di firma del certificato (file .certSigningRequest) con l'indirizzo e-mail e il nome comune indicati.

I caratteri accentati del nome comune vengono convertiti nei corrispondenti caratteri ASCII: Apple utilizza della richiesta soltanto la chiave pubblica e assegna al certificato il nome del team registrato.

La richiesta va caricata sul portale Apple Developer, nella sezione Certificates, Identifiers & Profiles, per ottenere un certificato Apple Distribution. Il certificato scaricato (.cer) si converte quindi nel file .p12 richiesto dai segreti IOS_* con lo script Convert-AppleCertificate.ps1.

La procedura non richiede un Mac. La chiave privata non deve essere condivisa né inserita nel repository: resta nella cartella dei segreti fino alla creazione del file .p12.

.PARAMETER Email
Indirizzo e-mail dell'account Apple Developer, inserito nella richiesta di firma.

.PARAMETER NomeComune
Nome comune (CN) della richiesta, per esempio la ragione sociale o il nome del responsabile dell'account.

.PARAMETER Paese
Codice ISO del paese, di due lettere. Il valore predefinito è IT.

.PARAMETER Cartella
Cartella nella quale salvare la chiave e la richiesta. Il valore predefinito è %USERPROFILE%\MobileTools-segreti. La cartella non può trovarsi all'interno del repository.

.PARAMETER NomeFile
Nome di base dei file generati. Il valore predefinito è apple-distribution: vengono creati apple-distribution.key e apple-distribution.certSigningRequest.

.PARAMETER OpenSsl
Percorso completo di openssl.exe. Se omesso viene cercato nell'installazione di Git per Windows e nel PATH.

.EXAMPLE
.\scripts\New-AppleSigningRequest.ps1 -Email 'sviluppo@example.com' -NomeComune 'Elettrondata S.r.l.'

Crea apple-distribution.key e apple-distribution.certSigningRequest in %USERPROFILE%\MobileTools-segreti.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidatePattern('^[^@\s/]+@[^@\s/]+\.[^@\s/]+$')]
    [string]$Email,
    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string]$NomeComune,
    [ValidatePattern('^[A-Za-z]{2}$')]
    [string]$Paese = 'IT',
    [string]$Cartella,
    [string]$NomeFile = 'apple-distribution',
    [string]$OpenSsl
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

function ConvertTo-ValoreSoggetto {
    param([string]$Valore)
    return $Valore.Replace('\', '\\').Replace('/', '\/').Replace('+', '\+').Replace('=', '\=')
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
        throw "La cartella $cartellaSegreti si trova all'interno del repository: la chiave privata deve essere conservata in una cartella esterna."
    }
    $eseguibileOpenSsl = Find-OpenSsl
    $versione = Invoke-Comando -Eseguibile $eseguibileOpenSsl -Argomenti @('version')
    Write-Host "OpenSSL: $eseguibileOpenSsl ($($versione.Righe -join ' '))"

    [IO.Directory]::CreateDirectory($cartellaSegreti) | Out-Null
    $fileChiave = Join-Path $cartellaSegreti "$NomeFile.key"
    $fileRichiesta = Join-Path $cartellaSegreti "$NomeFile.certSigningRequest"
    if (Test-Path -LiteralPath $fileChiave) {
        throw "La chiave privata $fileChiave esiste già e non viene sovrascritta. Se il certificato corrispondente è già stato emesso, procedere con Convert-AppleCertificate.ps1; per creare una nuova richiesta indicare un nome diverso con -NomeFile."
    }

    $fileConfigurazione = Join-Path ([IO.Path]::GetTempPath()) ('mobiletools-openssl-' + [guid]::NewGuid().ToString('N') + '.cnf')
    $righeConfigurazione = @(
        '[ req ]'
        'distinguished_name = dn_richiesta'
        'prompt = no'
        'string_mask = utf8only'
        '[ dn_richiesta ]'
        'CN = Mobile Tools'
    )
    [IO.File]::WriteAllLines($fileConfigurazione, [string[]]$righeConfigurazione, (New-Object System.Text.ASCIIEncoding))
    [Environment]::SetEnvironmentVariable('OPENSSL_CONF', $fileConfigurazione, 'Process')

    Write-Host 'Generazione della chiave privata RSA a 2048 bit.'
    $chiave = Invoke-Comando -Eseguibile $eseguibileOpenSsl -Argomenti @('genrsa', '-out', $fileChiave, '2048')
    if ($chiave.Codice -ne 0 -or -not (Test-Path -LiteralPath $fileChiave -PathType Leaf)) {
        throw "OpenSSL non ha generato la chiave privata (codice $($chiave.Codice)). $($chiave.Righe -join ' ')"
    }

    $emailAscii = ConvertTo-TestoAscii $Email
    $nomeComuneAscii = ConvertTo-TestoAscii $NomeComune
    $paeseMaiuscolo = $Paese.ToUpperInvariant()
    if (-not $nomeComuneAscii) {
        throw 'Il nome comune deve contenere almeno un carattere alfanumerico.'
    }
    $soggetto = '/emailAddress={0}/CN={1}/C={2}' -f (ConvertTo-ValoreSoggetto $emailAscii), (ConvertTo-ValoreSoggetto $nomeComuneAscii), $paeseMaiuscolo
    Write-Host 'Generazione della richiesta di firma del certificato.'
    $richiesta = Invoke-Comando -Eseguibile $eseguibileOpenSsl -Argomenti @('req', '-new', '-sha256', '-config', $fileConfigurazione, '-key', $fileChiave, '-out', $fileRichiesta, '-subj', $soggetto)
    if ($richiesta.Codice -ne 0 -or -not (Test-Path -LiteralPath $fileRichiesta -PathType Leaf)) {
        throw "OpenSSL non ha generato la richiesta di firma (codice $($richiesta.Codice)). $($richiesta.Righe -join ' ')"
    }
    $verifica = Invoke-Comando -Eseguibile $eseguibileOpenSsl -Argomenti @('req', '-in', $fileRichiesta, '-noout', '-verify')
    if ($verifica.Codice -ne 0) {
        throw "La verifica della richiesta di firma non è riuscita. $($verifica.Righe -join ' ')"
    }

    Write-Host ''
    Write-Host 'Richiesta di firma creata.' -ForegroundColor Green
    Write-Host "Chiave privata:       $fileChiave"
    Write-Host "Richiesta di firma:   $fileRichiesta"
    Write-Host "Soggetto:             emailAddress=$emailAscii, CN=$nomeComuneAscii, C=$paeseMaiuscolo"
    Write-Host ''
    Write-Host 'Procedura sul portale Apple Developer' -ForegroundColor Cyan
    Write-Host '1. Accedere a https://developer.apple.com/account/resources/certificates/list con un account dell''Apple Developer Program con ruolo Account Holder o Admin.'
    Write-Host '2. In Certificates, Identifiers & Profiles > Certificates selezionare il pulsante «+», scegliere «Apple Distribution» e premere «Continue».'
    Write-Host "3. Caricare il file $fileRichiesta, premere «Continue» e quindi «Download» per scaricare il certificato (distribution.cer)."
    Write-Host '4. In Identifiers verificare che esista l''App ID con bundle identifier it.elettrondata.mobiletools; in caso contrario crearlo.'
    Write-Host '5. In Profiles creare un profilo di distribuzione «App Store Connect» (per App Store e TestFlight) oppure «Ad Hoc» (per i dispositivi registrati), associarlo all''App ID e al certificato appena emesso e scaricare il file .mobileprovision.'
    Write-Host '6. Eseguire la conversione del certificato:'
    Write-Host "   .\scripts\Convert-AppleCertificate.ps1 -Certificato '<percorso>\distribution.cer' -ChiavePrivata '$fileChiave' -ProfiloProvisioning '<percorso>\<profilo>.mobileprovision'"
    Write-Host ''
    Write-Host 'Avvertenze' -ForegroundColor Yellow
    Write-Host '- La chiave privata non è protetta da password: conservarla esclusivamente nella cartella dei segreti, non condividerla e non inserirla nel repository.'
    Write-Host '- Il certificato Apple Distribution è utilizzabile solo insieme a questa chiave privata: in caso di smarrimento occorre revocare il certificato e ripetere la procedura.'
    $codiceUscita = 0
} catch {
    Write-Host "Errore: $($_.Exception.Message)" -ForegroundColor Red
    $codiceUscita = 1
} finally {
    [Environment]::SetEnvironmentVariable('OPENSSL_CONF', $configurazioneOriginale, 'Process')
    if ($fileConfigurazione -and (Test-Path -LiteralPath $fileConfigurazione)) {
        Remove-Item -LiteralPath $fileConfigurazione -Force
    }
}
exit $codiceUscita
