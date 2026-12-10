using System.Globalization;

namespace MobileTools.Core;

public static class DiagnosticReportFormatter
{
    private const string NotAvailable = "non disponibile";
    private const string DateFormat = "dd/MM/yyyy HH:mm 'UTC'zzz";
    private const string LineSeparator = "\n";

    public static string Format(DiagnosticSnapshot snapshot)
    {
        ArgumentNullException.ThrowIfNull(snapshot);

        var build = snapshot.Build ?? BuildIdentity.Create(null, null, null);

        var lines = new List<string>
        {
            "Rapporto diagnostico",
            Line("Data di generazione", FormatDate(snapshot.GeneratedAt)),
            string.Empty,
            "Applicazione",
            Line("Nome", snapshot.AppName),
            Line("Identificativo del pacchetto", snapshot.PackageId),
            Line("Versione", build.Version),
            Line("Numero di build", build.BuildNumber),
            Line("Commit sorgente", build.Commit),
            string.Empty,
            "Installazione",
            Line("Canale", InstallChannelText.Title(snapshot.Channel)),
            Line("Descrizione del canale", InstallChannelText.Description(snapshot.Channel)),
            Line("Pacchetto di installazione", snapshot.InstallerPackage),
            string.Empty,
            "Dispositivo",
            Line("Piattaforma", snapshot.Platform),
            Line("Versione del sistema operativo", snapshot.OsVersion),
            Line("Produttore", snapshot.Manufacturer),
            Line("Modello", snapshot.Model),
            Line("Tipo di dispositivo", snapshot.DeviceType),
            Line("Formato", snapshot.Idiom),
        };

        if (snapshot.Profile is { } profile)
        {
            lines.Add(string.Empty);
            lines.Add("Profilo di provisioning");
            lines.Add(Line("Nome del profilo", profile.Name));
            lines.Add(Line("Team", profile.TeamName));
            lines.Add(Line("Identificativo del team", profile.TeamIdentifier));
            lines.Add(Line("Scadenza", profile.ExpirationDate is { } expiration ? FormatDate(expiration) : null));
            lines.Add(Line("Valido per tutti i dispositivi", FormatBoolean(profile.ProvisionsAllDevices)));
            lines.Add(Line("Dispositivi registrati", profile.ProvisionedDeviceCount.ToString(CultureInfo.InvariantCulture)));
            lines.Add(Line("Debug consentito (get-task-allow)", FormatBoolean(profile.GetTaskAllow)));
            lines.Add(Line("Ambiente delle notifiche push (aps-environment)", profile.ApsEnvironment));
        }

        return string.Join(LineSeparator, lines);
    }

    private static string Line(string label, string? value) => $"{label}: {Clean(value)}";

    private static string Clean(string? value)
        => string.IsNullOrWhiteSpace(value) ? NotAvailable : value.Trim().ReplaceLineEndings(" ");

    private static string FormatDate(DateTimeOffset value)
        => value.ToString(DateFormat, CultureInfo.InvariantCulture);

    private static string FormatBoolean(bool value) => value ? "Sì" : "No";
}
