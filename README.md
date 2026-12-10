# Mobile Tools

Mobile Tools è l'applicazione pilota .NET MAUI di Elettrondata S.r.l. per Android e iOS. Il repository dimostra una catena completa di sviluppo, compilazione, firma e distribuzione gestita interamente da una postazione Windows: le compilazioni per iOS, che richiedono macOS e Xcode, sono eseguite dai runner macOS di GitHub Actions, senza alcun Mac in azienda.

## Scopo dell'applicazione pilota

L'applicazione verifica sul campo ciascun anello della catena di distribuzione e mostra all'utente, in un'unica schermata:

- l'identità della build: versione visualizzata, numero di build e commit sorgente da cui il pacchetto è stato prodotto;
- il canale di installazione rilevato: Google Play, Amazon Appstore, Samsung Galaxy Store, Huawei AppGallery, altro store o sistema di gestione, installazione manuale da file APK, installazione tramite ADB, App Store, TestFlight, distribuzione Ad Hoc, distribuzione aziendale (Enterprise), profilo di sviluppo, Simulatore iOS, esecuzione locale su Windows;
- le caratteristiche del dispositivo: piattaforma, versione del sistema operativo, produttore, modello, tipo di dispositivo;
- su iOS, i dati del profilo di provisioning incorporato: nome, team, scadenza, numero di dispositivi autorizzati;
- un rapporto diagnostico in formato testo, che può essere copiato negli appunti o condiviso con le funzioni del sistema operativo.

L'applicazione consente quindi di accertare, per ogni pacchetto distribuito, da quale codice sorgente proviene e attraverso quale canale è stato installato.

## Struttura del repository

```text
global.json                         versione del .NET SDK (10.0.100 o successiva della stessa serie)
Directory.Build.props               impostazioni comuni a tutti i progetti
MobileTools.slnx                    soluzione con i tre progetti
MobileTools.local.props             percorsi locali di Android SDK e JDK (generato, non versionato)
src/MobileTools.Core/               libreria net10.0 con la sola logica applicativa, priva di dipendenze da MAUI
src/MobileTools.App/                applicazione .NET MAUI (Android, iOS e, solo su Windows, Windows)
tests/MobileTools.Core.Tests/       prove automatiche xUnit della libreria Core
scripts/Install-Prerequisites.ps1   installazione e verifica degli strumenti della postazione
scripts/New-AndroidKeystore.ps1     creazione della chiave di caricamento Android
scripts/New-AppleSigningRequest.ps1 creazione della chiave privata e della richiesta di certificato Apple (CSR)
scripts/Convert-AppleCertificate.ps1 creazione del file .p12 e dei valori Base64 per i segreti iOS
scripts/Install-AndroidApk.ps1      installazione di un APK su dispositivo USB o emulatore
.github/workflows/build.yml         workflow «Compilazione»
.github/workflows/release.yml       workflow «Rilascio firmato»
docs/                               documentazione operativa in formato HTML
.lavoro/                            cartella di lavoro locale (non versionata)
```

## Prerequisiti della postazione di sviluppo

La postazione di riferimento è un PC con Windows 10 o Windows 11 a 64 bit, con Git per Windows (che fornisce anche OpenSSL, usato dagli script per i certificati Apple, e il comando `yes.exe`, usato per accettare le licenze dell'SDK Android) e un editor (Visual Studio Code oppure Visual Studio 2026). Per l'emulatore Android è necessario che la virtualizzazione hardware sia attiva nel firmware e che sia disponibile la Piattaforma Windows Hypervisor.

Tutti gli altri strumenti sono installati per l'utente corrente, senza privilegi di amministratore, dallo script `scripts/Install-Prerequisites.ps1`, che verifica e, se mancano, installa:

- .NET SDK 10;
- i workload MAUI `maui-android`, `maui-ios` e `maui-windows`;
- Microsoft OpenJDK 21;
- l'Android SDK (platform-tools, piattaforma Android 36, build-tools 36.0.0, cmdline-tools, emulatore e immagine di sistema Android 36 x86_64), con accettazione delle licenze;
- l'emulatore `MobileTools_API36`.

Lo script genera inoltre il file `MobileTools.local.props` con i percorsi dell'Android SDK e del JDK della postazione e termina con una tabella di riepilogo.

Esecuzione da PowerShell, nella cartella del repository:

```powershell
git clone https://github.com/Lorenzo-Pedrazzi/mobile-tools.git "Mobile Tools"
Set-Location "Mobile Tools"
powershell -NoProfile -ExecutionPolicy Bypass -File ".\scripts\Install-Prerequisites.ps1"
```

Parametri facoltativi:

| Parametro | Effetto |
|---|---|
| `-SdkAndroid "D:\Android\Sdk"` | Installa o utilizza l'Android SDK nella cartella indicata. |
| `-SenzaEmulatore` | Omette l'immagine di sistema e la creazione dell'emulatore `MobileTools_API36`. |

Al termine dell'installazione è opportuno aprire una nuova finestra del terminale, affinché le variabili d'ambiente aggiornate siano disponibili.

## Compilazione ed esecuzione sulla postazione

Tutti i comandi si eseguono da PowerShell nella cartella del repository e fanno riferimento al solo progetto dell'applicazione, mai alla soluzione intera.

### Windows

L'applicazione Windows è non impacchettata e serve a provare rapidamente interfaccia e logica sul PC:

```powershell
dotnet build ".\src\MobileTools.App\MobileTools.App.csproj" -t:Run -f net10.0-windows10.0.19041.0
```

### Emulatore Android

1. Avviare l'emulatore creato dallo script di installazione. Il percorso dell'Android SDK è riportato nel riepilogo dello script e nel file `MobileTools.local.props`:

   ```powershell
   & "<percorso Android SDK>\emulator\emulator.exe" -avd MobileTools_API36
   ```

2. Al termine dell'avvio dell'emulatore, compilare, installare e avviare l'applicazione:

   ```powershell
   dotnet build ".\src\MobileTools.App\MobileTools.App.csproj" -t:Run -f net10.0-android
   ```

### Telefono Android collegato via USB

1. Sul telefono attivare le Opzioni sviluppatore e il Debug USB, quindi collegarlo al PC e autorizzare il computer quando richiesto.
2. Verificare che il dispositivo sia riconosciuto:

   ```powershell
   & "<percorso Android SDK>\platform-tools\adb.exe" devices
   ```

3. Compilare, installare e avviare l'applicazione:

   ```powershell
   dotnet build ".\src\MobileTools.App\MobileTools.App.csproj" -t:Run -f net10.0-android
   ```

   Se sono collegati più dispositivi o è attivo anche l'emulatore, indicare il dispositivo di destinazione con il relativo numero di serie: `"-p:AdbTarget=-s <numero di serie>"`.

In alternativa è possibile installare un APK già compilato, per esempio quello prodotto dal workflow «Compilazione», con lo script dedicato:

```powershell
.\scripts\Install-AndroidApk.ps1 "C:\Download\MobileTools-1.0.0-build42.apk"
Get-Help ".\scripts\Install-AndroidApk.ps1" -Detailed
```

L'APK della configurazione Debug compilato sulla postazione non contiene gli assembly .NET, che `dotnet build -t:Run` trasferisce a parte (Fast Deployment): installato da solo con lo script o con `adb install`, si chiude all'avvio. Per installare un APK compilato sulla postazione si usa quindi la configurazione Release:

```powershell
dotnet publish ".\src\MobileTools.App\MobileTools.App.csproj" -f net10.0-android -c Release -p:AndroidPackageFormats=apk
.\scripts\Install-AndroidApk.ps1 ".\src\MobileTools.App\bin\Release\net10.0-android\publish\it.elettrondata.mobiletools-Signed.apk"
```

Android non consente di aggiornare un'applicazione con un pacchetto firmato da una chiave diversa. Gli APK compilati sulla postazione, quelli del workflow «Compilazione» (chiave di debug del runner) e quelli del workflow «Rilascio firmato» (chiave di caricamento) hanno firme differenti: prima di passare da una provenienza all'altra occorre disinstallare l'applicazione dal dispositivo (`adb uninstall it.elettrondata.mobiletools`).

### iOS

La compilazione per iOS richiede macOS e Xcode e non è eseguibile su Windows. Le build iOS si ottengono esclusivamente dai workflow descritti di seguito:

- il workflow «Compilazione» produce un'app per il Simulatore iOS, utilizzabile soltanto nel Simulatore di Xcode su un Mac;
- il workflow «Rilascio firmato» produce un IPA firmato, installabile su iPhone e iPad tramite TestFlight oppure, con un profilo Ad Hoc o Enterprise, secondo le modalità descritte nella documentazione.

## Prove automatiche

Le prove della libreria Core si eseguono con:

```powershell
dotnet test ".\tests\MobileTools.Core.Tests\MobileTools.Core.Tests.csproj"
```

Le stesse prove sono eseguite automaticamente dal workflow «Compilazione» a ogni modifica del codice.

## Compilazione e rilascio con GitHub Actions

### Workflow «Compilazione» (`.github/workflows/build.yml`)

Si avvia automaticamente a ogni push su qualsiasi ramo e a ogni pull request, oppure manualmente dalla scheda Actions. Non utilizza alcun segreto. Esegue in parallelo tre job:

| Job | Runner | Risultato | Artefatto |
|---|---|---|---|
| `prove` | `ubuntu-latest` | Esecuzione delle prove della libreria Core | `MobileTools-Risultati-Prove` (risultati in formato TRX) |
| `android` | `ubuntu-latest` | APK Release firmato con la chiave di debug generata dall'Android SDK, installabile via USB o sull'emulatore | `MobileTools-Android-APK` |
| `ios-simulatore` | `xcode-27` | App compilata per il Simulatore iOS (Apple Silicon), priva di firma con certificato Apple, compressa in formato ZIP | `MobileTools-iOS-Simulatore` |
| `ios-dispositivo` | `xcode-27` | IPA per iPhone e iPad compilato per `ios-arm64` e privo di firma, da firmare con un Apple Account gratuito per la prova personale (capitolo 2 di `docs/installazione-fuori-store.html`) | `MobileTools-iOS-IPA-NonFirmato` |

Ogni artefatto contiene anche il file `SHA256SUMS.txt` con l'impronta dei pacchetti e, per Android e Simulatore, il file `ISTRUZIONI.txt` con le modalità di installazione.

### Workflow «Rilascio firmato» (`.github/workflows/release.yml`)

Si avvia manualmente dalla scheda Actions oppure con il push di un tag che inizia con `v` (per esempio `v1.2.0`). Parametri dell'avvio manuale:

| Parametro | Significato |
|---|---|
| `versione` | Versione visualizzata dell'app (predefinita `1.0.0`). Con l'avvio da tag è ricavata dal nome del tag, senza la `v` iniziale. |
| `pubblica` | Se selezionato, i pacchetti firmati sono caricati anche su Google Play e su TestFlight, a condizione che i relativi segreti facoltativi siano configurati. L'avvio da tag non esegue mai la pubblicazione sugli store. |

| Job | Runner | Risultato | Artefatto |
|---|---|---|---|
| `android-firmato` | `ubuntu-latest` | AAB e APK firmati con la chiave di caricamento; con `pubblica` attivo, caricamento dell'AAB sul canale di test interno di Google Play come rilascio in bozza | `MobileTools-Android-Firmato` |
| `ios-firmato` | `xcode-27` | IPA firmato con il certificato e il profilo di provisioning configurati; con `pubblica` attivo e profilo di tipo App Store, caricamento su App Store Connect per TestFlight | `MobileTools-iOS-IPA` |

Se mancano segreti obbligatori, il job interessato termina immediatamente con un messaggio che elenca i segreti da configurare. Se la pubblicazione è richiesta ma i segreti facoltativi non sono configurati, i pacchetti firmati sono comunque prodotti e il workflow segnala con un avviso la pubblicazione non eseguita.

Durante la firma, certificato, profilo, keystore e password sono scritti esclusivamente nella cartella temporanea del runner, con permessi riservati, e sono rimossi al termine del job anche in caso di errore; su macOS la firma avviene in un portachiavi temporaneo, eliminato al termine del job. Nessun segreto è riportato nei log.

### Avvio dalla scheda Actions

1. Aprire il repository su GitHub e selezionare la scheda **Actions**.
2. Nell'elenco a sinistra selezionare il workflow **Compilazione** oppure **Rilascio firmato**.
3. Premere **Run workflow**, scegliere il ramo, compilare i parametri richiesti e confermare con **Run workflow**.
4. Al termine dell'esecuzione, aprire la pagina dell'esecuzione: gli artefatti sono scaricabili nella sezione **Artifacts** e restano disponibili per 30 giorni. La sezione di riepilogo riporta le impronte SHA-256 dei pacchetti firmati e i dati del profilo di provisioning utilizzato.

Rilascio firmato da tag, senza pubblicazione sugli store:

```powershell
git tag v1.2.0
git push origin v1.2.0
```

### Numerazione delle versioni

- **Versione visualizzata** (`ApplicationDisplayVersion`, corrispondente a `versionName` su Android e a `CFBundleShortVersionString` su iOS): parametro `versione` oppure nome del tag; sono ammessi da uno a tre numeri interi separati da punti.
- **Numero di build** (`ApplicationVersion`, corrispondente a `versionCode` su Android e a `CFBundleVersion` su iOS): numero progressivo dell'esecuzione del workflow. Ciascun workflow ha una propria numerazione; i caricamenti sugli store provengono soltanto dal workflow «Rilascio firmato», la cui numerazione è sempre crescente, come richiesto da Google Play e da App Store Connect.
- **Commit sorgente**: è incorporato nell'applicazione durante la compilazione e visualizzato nella schermata principale.

### Ambiente di compilazione

| Elemento | Valore |
|---|---|
| .NET SDK | Serie 10.0, ultima versione disponibile (`actions/setup-dotnet`, `10.0.x`), installata nella cartella temporanea del runner |
| JDK per Android | Microsoft OpenJDK 21 (`actions/setup-java`, distribuzione `microsoft`) |
| Runner Android e prove | `ubuntu-latest` |
| Runner iOS | `xcode-27` (macOS 27, Apple Silicon), runner standard gratuito per i repository pubblici |
| Xcode | 27.2, selezionato esplicitamente con `xcode-select` (variabile `XCODE_VERSION` nei due workflow) |

Il workload iOS di .NET 10 richiede una versione precisa di Xcode: la versione 27.2.10029, distribuita con il .NET SDK 10.0.405, richiede Xcode 27.2. Quando Microsoft pubblica un workload che richiede una versione successiva di Xcode, è sufficiente aggiornare la variabile `XCODE_VERSION` in entrambi i workflow e, se GitHub rende disponibile una nuova immagine, l'etichetta del runner. In caso di versione non installata, il passo di selezione di Xcode termina con l'elenco delle versioni disponibili sul runner.

Le azioni ufficiali di GitHub sono referenziate per versione principale (`actions/checkout@v7`, `actions/setup-dotnet@v6`, `actions/setup-java@v6`, `actions/cache@v6`, `actions/upload-artifact@v7`). Le azioni di terze parti che ricevono credenziali degli store sono fissate al commit della versione verificata:

| Azione | Versione | Commit |
|---|---|---|
| `r0adkll/upload-google-play` | 1.1.5 | `e738b9dd8f2476ea806d921b64aacd24f34515a5` |
| `apple-actions/upload-testflight-build` | 5.9.0 | `665328adbecbc3ad929d3da710696d928b8a7ba9` |

## Segreti del repository

I segreti si configurano in **Settings > Secrets and variables > Actions > New repository secret**. Nessun segreto, certificato, keystore o password deve essere salvato nel repository: il file `.gitignore` esclude keystore, certificati, chiavi e profili di provisioning.

| Segreto | Obbligatorio per | Contenuto | Origine |
|---|---|---|---|
| `ANDROID_KEYSTORE_BASE64` | `android-firmato` | File keystore della chiave di caricamento, codificato in Base64 | `scripts/New-AndroidKeystore.ps1` |
| `ANDROID_KEYSTORE_PASSWORD` | `android-firmato` | Password del keystore | Definita alla creazione del keystore |
| `ANDROID_KEY_ALIAS` | `android-firmato` | Alias della chiave nel keystore | `scripts/New-AndroidKeystore.ps1` |
| `ANDROID_KEY_PASSWORD` | `android-firmato` | Password della chiave; per i keystore PKCS12 coincide con la password del keystore | Definita alla creazione del keystore |
| `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON` | Facoltativo | Contenuto integrale del file JSON della chiave dell'account di servizio Google Cloud autorizzato nella Play Console | Google Cloud Console e Play Console |
| `IOS_CERTIFICATE_P12_BASE64` | `ios-firmato` | File .p12 con il certificato Apple Distribution e la relativa chiave privata, codificato in Base64 | `scripts/New-AppleSigningRequest.ps1` e `scripts/Convert-AppleCertificate.ps1` |
| `IOS_CERTIFICATE_PASSWORD` | `ios-firmato` | Password del file .p12 | Definita alla creazione del .p12 |
| `IOS_PROVISIONING_PROFILE_BASE64` | `ios-firmato` | Profilo di provisioning (.mobileprovision) per `it.elettrondata.mobiletools`, codificato in Base64 | Portale Apple Developer e `scripts/Convert-AppleCertificate.ps1` |
| `APPSTORE_API_KEY_ID` | Facoltativo | Identificativo della chiave API di App Store Connect (Key ID) | App Store Connect, Utenti e accesso, Integrazioni |
| `APPSTORE_API_ISSUER_ID` | Facoltativo | Identificativo dell'emittente (Issuer ID) | App Store Connect, Utenti e accesso, Integrazioni |
| `APPSTORE_API_PRIVATE_KEY` | Facoltativo | Contenuto testuale integrale del file `AuthKey_<Key ID>.p8`, comprese le righe `BEGIN PRIVATE KEY` ed `END PRIVATE KEY` | App Store Connect (il file è scaricabile una sola volta) |

Il nome dell'identità di firma iOS e il nome del profilo di provisioning non sono segreti: il workflow li ricava dal file .p12 e dal profilo e li riporta nel riepilogo dell'esecuzione.

Condizioni preliminari per la pubblicazione sugli store:

- **Google Play**: l'applicazione `it.elettrondata.mobiletools` deve essere già creata nella Play Console e il primo AAB deve essere caricato manualmente, perché le API di Google Play non consentono di creare nuove applicazioni; la firma dell'app tramite Google Play deve essere attiva con la chiave di caricamento del keystore; l'account di servizio deve essere abilitato alla Google Play Android Developer API e invitato nella Play Console con le autorizzazioni di rilascio per l'applicazione. Il workflow crea il rilascio sul canale di test interno in stato di bozza, condizione obbligatoria per le applicazioni non ancora pubblicate: il rilascio va confermato dalla Play Console.
- **App Store Connect**: deve esistere il record dell'applicazione con identificativo `it.elettrondata.mobiletools`; il profilo di provisioning deve essere di tipo App Store; la chiave API deve avere il ruolo App Manager o superiore. La build compare in TestFlight al termine dell'elaborazione da parte di Apple.

## Documentazione

La documentazione operativa si trova nella cartella `docs/` ed è composta da pagine HTML autonome, da aprire nel browser dopo aver clonato o scaricato il repository:

- [Compilazione, firma e distribuzione per Android e iOS](docs/deploy-android-ios.html): preparazione delle chiavi e dei certificati, configurazione dei segreti e utilizzo dei workflow.
- [Distribuzione tramite store](docs/distribuzione-store.html): pubblicazione su Google Play e su App Store Connect, compresi i canali di test interno e TestFlight.
- [Installazione fuori dagli store](docs/installazione-fuori-store.html): installazione diretta di APK, distribuzione Ad Hoc e distribuzione aziendale su iOS.
