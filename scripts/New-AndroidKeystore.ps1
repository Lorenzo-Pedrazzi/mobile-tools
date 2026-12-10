<#
.SYNOPSIS
Crea la chiave di caricamento Android (upload key) di Mobile Tools e prepara i valori dei segreti ANDROID_* di GitHub Actions.

.DESCRIPTION
Lo script individua keytool nel JDK della postazione (MobileTools.local.props, variabile JAVA_HOME o percorsi noti), richiede la password del keystore senza visualizzarla e crea un keystore PKCS12 con una chiave RSA a 4096 bit valida 10000 giorni.

Il keystore viene salvato in una cartella esterna al repository (per impostazione predefinita %USERPROFILE%\MobileTools-segreti). Accanto al keystore viene scritto un file .txt con la codifica base64 del keystore, da utilizzare come valore del segreto ANDROID_KEYSTORE_BASE64; il contenuto base64 e le password non vengono mai visualizzati a video.

Al termine lo script elenca i segreti da creare nel repository GitHub: ANDROID_KEYSTORE_BASE64, ANDROID_KEYSTORE_PASSWORD, ANDROID_KEY_ALIAS e ANDROID_KEY_PASSWORD. Il formato PKCS12 utilizza un'unica password per il keystore e per la chiave: ANDROID_KEY_PASSWORD assume quindi lo stesso valore di ANDROID_KEYSTORE_PASSWORD.

La chiave creata è la chiave di caricamento prevista da Play App Signing: Google Play conserva la chiave di firma dell'app e verifica con la chiave di caricamento i pacchetti inviati. Il keystore e la password devono essere conservati in un archivio sicuro: in caso di smarrimento la chiave di caricamento può essere sostituita solo tramite una richiesta di reimpostazione dalla Play Console.

.PARAMETER Cartella
Cartella nella quale creare il keystore. Il valore predefinito è %USERPROFILE%\MobileTools-segreti. La cartella non può trovarsi all'interno del repository.

.PARAMETER NomeFile
Nome del file del keystore. Il valore predefinito è mobiletools-upload.keystore.

.PARAMETER Alias
Alias della chiave nel keystore, valore del segreto ANDROID_KEY_ALIAS. Il valore predefinito è upload.

.PARAMETER Password
Password del keystore come SecureString. Se omessa viene richiesta in modo interattivo, con conferma. Deve contenere almeno 8 caratteri.

.PARAMETER NomeComune
Nome comune (CN) del certificato. Il valore predefinito è Mobile Tools.

.PARAMETER Organizzazione
Organizzazione (O) del certificato. Il valore predefinito è Elettrondata S.r.l.

.PARAMETER Paese
Codice ISO del paese (C) del certificato, di due lettere. Il valore predefinito è IT.

.PARAMETER Jdk
Cartella del JDK da utilizzare. Se omessa, keytool viene cercato in MobileTools.local.props, nella variabile JAVA_HOME e nei percorsi di installazione noti.

.EXAMPLE
.\scripts\New-AndroidKeystore.ps1

Crea il keystore in %USERPROFILE%\MobileTools-segreti richiedendo la password in modo interattivo.

.EXAMPLE
.\scripts\New-AndroidKeystore.ps1 -Cartella 'E:\Archivio sicuro\MobileTools' -Alias upload

Crea il keystore nella cartella indicata, ad esempio su un supporto cifrato.
#>
[CmdletBinding()]
param(
    [string]$Cartella,
    [string]$NomeFile = 'mobiletools-upload.keystore',
    [string]$Alias = 'upload',
    [System.Security.SecureString]$Password,
    [string]$NomeComune = 'Mobile Tools',
    [string]$Organizzazione = 'Elettrondata S.r.l.',
    [ValidatePattern('^[A-Za-z]{2}$')]
    [string]$Paese = 'IT',
    [string]$Jdk
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$NomeVariabilePassword = 'MOBILETOOLS_KEYSTORE_PASSWORD'
$LunghezzaMinimaPassword = 8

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

function ConvertTo-ValoreDname {
    param([string]$Valore)
    $risultato = $Valore.Replace('\', '\\')
    foreach ($carattere in @(',', '+', '"', '<', '>', ';', '=')) {
        $risultato = $risultato.Replace($carattere, '\' + $carattere)
    }
    return $risultato
}

function Read-JdkDaProprieta {
    param([string]$File)
    if (-not (Test-Path -LiteralPath $File -PathType Leaf)) { return $null }
    try {
        $documento = New-Object System.Xml.XmlDocument
        $documento.XmlResolver = $null
        $documento.LoadXml([IO.File]::ReadAllText($File))
        $nodo = $documento.SelectSingleNode("//*[local-name()='JavaSdkDirectory']")
        if ($null -ne $nodo -and -not [string]::IsNullOrWhiteSpace($nodo.InnerText)) {
            return [Uri]::UnescapeDataString($nodo.InnerText.Trim())
        }
    } catch {
        Write-Warning "Il file $File non è leggibile: viene ignorato."
    }
    return $null
}

function Find-Keytool {
    param([string]$RadiceRepository)
    $candidati = New-Object 'System.Collections.Generic.List[string]'
    if ($Jdk) {
        $indicato = Resolve-PercorsoUtente $Jdk
        $keytoolIndicato = Join-Path $indicato 'bin\keytool.exe'
        if (-not (Test-Path -LiteralPath $keytoolIndicato -PathType Leaf)) {
            throw "Nella cartella indicata con -Jdk ($indicato) non è presente bin\keytool.exe."
        }
        return $keytoolIndicato
    }
    $daProprieta = Read-JdkDaProprieta -File (Join-Path $RadiceRepository 'MobileTools.local.props')
    if ($daProprieta) { $candidati.Add($daProprieta) }
    if ($env:JAVA_HOME) { $candidati.Add($env:JAVA_HOME) }
    $candidati.Add((Join-Path $env:LOCALAPPDATA 'Programs\Microsoft\jdk-21'))
    foreach ($cartellaBase in @((Join-Path $env:ProgramFiles 'Microsoft'), (Join-Path $env:ProgramFiles 'Android\openjdk'))) {
        if (Test-Path -LiteralPath $cartellaBase -PathType Container) {
            foreach ($cartellaJdk in @(Get-ChildItem -LiteralPath $cartellaBase -Directory -Filter 'jdk-*' -ErrorAction SilentlyContinue | Sort-Object Name -Descending)) {
                $candidati.Add($cartellaJdk.FullName)
            }
        }
    }
    $candidati.Add((Join-Path $env:ProgramFiles 'Android\Android Studio\jbr'))
    foreach ($candidato in $candidati) {
        $keytool = Join-Path $candidato 'bin\keytool.exe'
        if (Test-Path -LiteralPath $keytool -PathType Leaf) { return $keytool }
    }
    $comando = Get-Command -Name 'keytool.exe' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $comando) { return $comando.Path }
    throw "keytool non è stato trovato. Eseguire scripts\Install-Prerequisites.ps1 per installare il JDK, oppure indicare la cartella del JDK con il parametro -Jdk."
}

function Read-PasswordKeystore {
    if ($null -ne $Password) {
        $testo = ConvertTo-TestoInChiaro -Valore $Password
        if ($testo.Length -lt $LunghezzaMinimaPassword) {
            throw "La password indicata deve contenere almeno $LunghezzaMinimaPassword caratteri."
        }
        return $testo
    }
    for ($tentativo = 1; $tentativo -le 3; $tentativo++) {
        $prima = ConvertTo-TestoInChiaro -Valore (Read-Host -Prompt "Password del keystore (almeno $LunghezzaMinimaPassword caratteri)" -AsSecureString)
        if ($prima.Length -lt $LunghezzaMinimaPassword) {
            Write-Host "La password deve contenere almeno $LunghezzaMinimaPassword caratteri." -ForegroundColor Yellow
            continue
        }
        $conferma = ConvertTo-TestoInChiaro -Valore (Read-Host -Prompt 'Conferma della password del keystore' -AsSecureString)
        if ([string]::Equals($prima, $conferma, [StringComparison]::Ordinal)) {
            return $prima
        }
        Write-Host 'Le due password non coincidono.' -ForegroundColor Yellow
    }
    throw 'Password non confermata: operazione annullata.'
}

$codiceUscita = 1
try {
    if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
        throw 'Lo script è destinato esclusivamente ai sistemi Windows.'
    }
    if ([string]::IsNullOrWhiteSpace($Alias) -or $Alias -notmatch '^[A-Za-z0-9._-]+$') {
        throw "L'alias della chiave può contenere esclusivamente lettere, cifre, punti, trattini e trattini bassi."
    }
    if ($NomeFile -match '[\\/:*?"<>|]') {
        throw 'Il nome del file del keystore contiene caratteri non ammessi.'
    }
    $radiceRepository = Get-PercorsoNormalizzato -Originale (Split-Path -Parent $PSScriptRoot)
    if (-not $Cartella) { $Cartella = Join-Path $env:USERPROFILE 'MobileTools-segreti' }
    $cartellaSegreti = Get-PercorsoNormalizzato -Originale (Resolve-PercorsoUtente $Cartella)
    if (Test-PercorsoInterno -Percorso $cartellaSegreti -Base $radiceRepository) {
        throw "La cartella $cartellaSegreti si trova all'interno del repository: il keystore deve essere conservato in una cartella esterna, per evitare che venga incluso per errore nel controllo di versione."
    }
    $keytool = Find-Keytool -RadiceRepository $radiceRepository
    Write-Host "keytool: $keytool"
    [IO.Directory]::CreateDirectory($cartellaSegreti) | Out-Null
    $fileKeystore = Join-Path $cartellaSegreti $NomeFile
    $fileBase64 = "$fileKeystore.base64.txt"
    if (Test-Path -LiteralPath $fileKeystore) {
        throw "Il keystore $fileKeystore esiste già e non viene sovrascritto. Per creare una nuova chiave indicare un nome di file diverso con -NomeFile oppure una cartella diversa con -Cartella; la sostituzione della chiave di caricamento registrata su Google Play richiede una richiesta di reimpostazione dalla Play Console."
    }
    $passwordInChiaro = Read-PasswordKeystore
    $dname = 'CN={0}, O={1}, C={2}' -f (ConvertTo-ValoreDname $NomeComune), (ConvertTo-ValoreDname $Organizzazione), $Paese.ToUpperInvariant()
    [Environment]::SetEnvironmentVariable($NomeVariabilePassword, $passwordInChiaro, 'Process')
    $passwordInChiaro = $null
    try {
        Write-Host 'Creazione della chiave RSA a 4096 bit in corso.'
        $argomentiCreazione = @(
            '-genkeypair', '-noprompt',
            '-storetype', 'PKCS12',
            '-keystore', $fileKeystore,
            '-alias', $Alias,
            '-keyalg', 'RSA',
            '-keysize', '4096',
            '-validity', '10000',
            '-dname', $dname,
            '-storepass:env', $NomeVariabilePassword,
            '-keypass:env', $NomeVariabilePassword
        )
        $creazione = Invoke-Comando -Eseguibile $keytool -Argomenti $argomentiCreazione
        if ($creazione.Codice -ne 0 -or -not (Test-Path -LiteralPath $fileKeystore -PathType Leaf)) {
            throw "keytool non ha creato il keystore (codice $($creazione.Codice)). $($creazione.Righe -join ' ')"
        }
        $elenco = Invoke-Comando -Eseguibile $keytool -Argomenti @('-list', '-v', '-storetype', 'PKCS12', '-keystore', $fileKeystore, '-alias', $Alias, '-storepass:env', $NomeVariabilePassword)
    } finally {
        [Environment]::SetEnvironmentVariable($NomeVariabilePassword, $null, 'Process')
    }
    $impronteSha256 = @($elenco.Righe | ForEach-Object { [regex]::Match($_, 'SHA-?256:\s*(?<impronta>[0-9A-Fa-f:]+)') } | Where-Object { $_.Success } | ForEach-Object { $_.Groups['impronta'].Value })
    $impronteSha1 = @($elenco.Righe | ForEach-Object { [regex]::Match($_, 'SHA-?1:\s*(?<impronta>[0-9A-Fa-f:]+)') } | Where-Object { $_.Success } | ForEach-Object { $_.Groups['impronta'].Value })
    $contenutoBase64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes($fileKeystore))
    [IO.File]::WriteAllText($fileBase64, $contenutoBase64, (New-Object System.Text.ASCIIEncoding))
    $contenutoBase64 = $null

    Write-Host ''
    Write-Host 'Keystore creato.' -ForegroundColor Green
    Write-Host "Keystore:            $fileKeystore"
    Write-Host "Base64 del keystore: $fileBase64"
    Write-Host "Alias:               $Alias"
    Write-Host "Titolare:            $dname"
    Write-Host 'Validità:            10000 giorni'
    if ($impronteSha256.Count -gt 0) { Write-Host "Impronta SHA-256:    $($impronteSha256[0])" }
    if ($impronteSha1.Count -gt 0) { Write-Host "Impronta SHA-1:      $($impronteSha1[0])" }
    Write-Host ''
    Write-Host 'Segreti da creare nel repository GitHub (Settings > Secrets and variables > Actions > New repository secret):' -ForegroundColor Cyan
    $segreti = @(
        [pscustomobject]@{ Segreto = 'ANDROID_KEYSTORE_BASE64'; Valore = "contenuto del file $fileBase64" }
        [pscustomobject]@{ Segreto = 'ANDROID_KEYSTORE_PASSWORD'; Valore = 'password del keystore indicata durante la creazione (non visualizzata)' }
        [pscustomobject]@{ Segreto = 'ANDROID_KEY_ALIAS'; Valore = $Alias }
        [pscustomobject]@{ Segreto = 'ANDROID_KEY_PASSWORD'; Valore = 'stessa password del keystore (il formato PKCS12 utilizza una password unica)' }
    )
    Write-Host (($segreti | Format-Table -AutoSize -Wrap | Out-String -Width 300).TrimEnd())
    Write-Host ''
    Write-Host 'Per copiare il valore base64 negli appunti senza visualizzarlo:'
    Write-Host "  Get-Content -LiteralPath '$fileBase64' -Raw | Set-Clipboard"
    Write-Host ''
    Write-Host 'Avvertenze' -ForegroundColor Yellow
    Write-Host '- La chiave creata è la chiave di caricamento di Play App Signing: alla prima pubblicazione su Google Play attivare Play App Signing, lasciando a Google la custodia della chiave di firma dell''app.'
    Write-Host '- Conservare il keystore e la relativa password in un archivio sicuro (gestore di password aziendale o supporto cifrato) e predisporne una copia di riserva: in caso di smarrimento la sostituzione della chiave di caricamento richiede una richiesta di reimpostazione dalla Play Console.'
    Write-Host '- Non inserire il keystore né il file base64 nel repository. Dopo aver creato il segreto ANDROID_KEYSTORE_BASE64 eliminare il file base64.'
    $codiceUscita = 0
} catch {
    Write-Host "Errore: $($_.Exception.Message)" -ForegroundColor Red
    $codiceUscita = 1
}
exit $codiceUscita
