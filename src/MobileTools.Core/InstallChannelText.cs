namespace MobileTools.Core;

public static class InstallChannelText
{
    public static string Title(InstallChannel channel) => channel switch
    {
        InstallChannel.GooglePlay => "Google Play",
        InstallChannel.AmazonAppstore => "Amazon Appstore",
        InstallChannel.SamsungGalaxyStore => "Samsung Galaxy Store",
        InstallChannel.HuaweiAppGallery => "Huawei AppGallery",
        InstallChannel.OtherStore => "Altro store o sistema di gestione",
        InstallChannel.PackageInstaller => "Installazione manuale da file APK",
        InstallChannel.AdbShell => "Installazione tramite ADB (sviluppo)",
        InstallChannel.AppStore => "App Store",
        InstallChannel.TestFlight => "TestFlight",
        InstallChannel.AdHoc => "Distribuzione Ad Hoc",
        InstallChannel.Enterprise => "Distribuzione aziendale (Enterprise)",
        InstallChannel.Development => "Profilo di sviluppo",
        InstallChannel.Simulator => "Simulatore iOS",
        InstallChannel.WindowsLocal => "Esecuzione locale su Windows",
        _ => "Canale non determinato",
    };

    public static string Description(InstallChannel channel) => channel switch
    {
        InstallChannel.GooglePlay =>
            "L'applicazione è stata installata o aggiornata tramite Google Play, il canale di distribuzione ufficiale di Google per i dispositivi Android.",
        InstallChannel.AmazonAppstore =>
            "L'applicazione è stata installata tramite Amazon Appstore, il canale di distribuzione di Amazon per i dispositivi Android e Fire OS.",
        InstallChannel.SamsungGalaxyStore =>
            "L'applicazione è stata installata tramite Samsung Galaxy Store, il canale di distribuzione di Samsung per i propri dispositivi.",
        InstallChannel.HuaweiAppGallery =>
            "L'applicazione è stata installata tramite Huawei AppGallery, il canale di distribuzione di Huawei per i propri dispositivi.",
        InstallChannel.OtherStore =>
            "L'applicazione è stata installata da un altro store o da un sistema di gestione dei dispositivi (MDM). Il pacchetto di installazione riportato identifica l'origine.",
        InstallChannel.PackageInstaller =>
            "L'applicazione è stata installata manualmente da un file APK mediante il programma di installazione dei pacchetti del sistema, al di fuori di uno store.",
        InstallChannel.AdbShell =>
            "L'applicazione è stata installata da un computer collegato tramite Android Debug Bridge (ADB), modalità tipica delle attività di sviluppo e collaudo.",
        InstallChannel.AppStore =>
            "L'applicazione è stata installata dall'App Store di Apple ed è firmata per la distribuzione pubblica.",
        InstallChannel.TestFlight =>
            "L'applicazione è stata installata tramite TestFlight, il servizio di Apple per la distribuzione delle versioni di prova prima della pubblicazione.",
        InstallChannel.AdHoc =>
            "L'applicazione è firmata con un profilo Ad Hoc ed è installabile esclusivamente sui dispositivi registrati nel profilo di provisioning.",
        InstallChannel.Enterprise =>
            "L'applicazione è firmata con un profilo dell'Apple Developer Enterprise Program ed è destinata alla distribuzione interna all'organizzazione.",
        InstallChannel.Development =>
            "L'applicazione è firmata con un profilo di sviluppo, che consente il collegamento del debugger ed è limitato ai dispositivi di sviluppo registrati.",
        InstallChannel.Simulator =>
            "L'applicazione è in esecuzione nel Simulatore iOS di Xcode su un computer Mac e non su un dispositivo fisico.",
        InstallChannel.WindowsLocal =>
            "L'applicazione è in esecuzione come programma Windows non impacchettato, destinato alla verifica dell'interfaccia sul computer di sviluppo.",
        _ =>
            "Non è stato possibile determinare l'origine dell'installazione con le informazioni fornite dal sistema operativo.",
    };
}
