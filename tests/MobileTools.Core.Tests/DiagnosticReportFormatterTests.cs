using System.Globalization;

namespace MobileTools.Core.Tests;

public sealed class DiagnosticReportFormatterTests
{
    private static readonly DateTimeOffset GeneratedAt = new(2026, 12, 10, 9, 46, 0, TimeSpan.FromHours(1));

    private static readonly ProvisioningProfile SampleProfile = new(
        "Mobile Tools Ad Hoc",
        "Elettrondata S.r.l.",
        "A1B2C3D4E5",
        new DateTimeOffset(2027, 1, 15, 9, 30, 0, TimeSpan.Zero),
        ProvisionsAllDevices: false,
        ProvisionedDeviceCount: 3,
        GetTaskAllow: true,
        ApsEnvironment: "production");

    [Fact]
    public void Format_WithoutProfile_ContainsMainSectionsOnly()
    {
        var lines = Lines(DiagnosticReportFormatter.Format(Snapshot()));

        Assert.Contains("Applicazione", lines);
        Assert.Contains("Installazione", lines);
        Assert.Contains("Dispositivo", lines);
        Assert.DoesNotContain("Profilo di provisioning", lines);
        Assert.DoesNotContain(lines, line => line.StartsWith("Nome del profilo:", StringComparison.Ordinal));
    }

    [Fact]
    public void Format_WithProfile_ContainsProfileSectionAfterTheOthers()
    {
        var lines = Lines(DiagnosticReportFormatter.Format(Snapshot(SampleProfile)));

        var application = Array.IndexOf(lines, "Applicazione");
        var installation = Array.IndexOf(lines, "Installazione");
        var device = Array.IndexOf(lines, "Dispositivo");
        var profile = Array.IndexOf(lines, "Profilo di provisioning");

        Assert.True(application >= 0);
        Assert.True(installation > application);
        Assert.True(device > installation);
        Assert.True(profile > device);
    }

    [Fact]
    public void Format_ApplicationSection_ContainsIdentityAndBuild()
    {
        var lines = Lines(DiagnosticReportFormatter.Format(Snapshot()));

        Assert.Contains("Nome: Mobile Tools", lines);
        Assert.Contains("Identificativo del pacchetto: it.elettrondata.mobiletools", lines);
        Assert.Contains("Versione: 1.0.0", lines);
        Assert.Contains("Numero di build: 42", lines);
        Assert.Contains("Commit sorgente: abc1234def5678", lines);
    }

    [Fact]
    public void Format_InstallationSection_ContainsChannelTitleDescriptionAndInstaller()
    {
        var lines = Lines(DiagnosticReportFormatter.Format(Snapshot()));

        Assert.Contains("Canale: Google Play", lines);
        Assert.Contains("Descrizione del canale: " + InstallChannelText.Description(InstallChannel.GooglePlay), lines);
        Assert.Contains("Pacchetto di installazione: com.android.vending", lines);
    }

    [Fact]
    public void Format_DeviceSection_ContainsAllDeviceValues()
    {
        var lines = Lines(DiagnosticReportFormatter.Format(Snapshot()));

        Assert.Contains("Piattaforma: Android", lines);
        Assert.Contains("Versione del sistema operativo: 15", lines);
        Assert.Contains("Produttore: Google", lines);
        Assert.Contains("Modello: Pixel 9", lines);
        Assert.Contains("Tipo di dispositivo: Fisico", lines);
        Assert.Contains("Formato: Telefono", lines);
    }

    [Fact]
    public void Format_ProfileSection_ContainsAllProfileValues()
    {
        var lines = Lines(DiagnosticReportFormatter.Format(Snapshot(SampleProfile)));

        Assert.Contains("Nome del profilo: Mobile Tools Ad Hoc", lines);
        Assert.Contains("Team: Elettrondata S.r.l.", lines);
        Assert.Contains("Identificativo del team: A1B2C3D4E5", lines);
        Assert.Contains("Scadenza: 15/01/2027 09:30 UTC+00:00", lines);
        Assert.Contains("Valido per tutti i dispositivi: No", lines);
        Assert.Contains("Dispositivi registrati: 3", lines);
        Assert.Contains("Debug consentito (get-task-allow): Sì", lines);
        Assert.Contains("Ambiente delle notifiche push (aps-environment): production", lines);
    }

    [Fact]
    public void Format_ProfileWithMissingValues_ReportsUnavailability()
    {
        var emptyProfile = new ProvisioningProfile(null, null, null, null, true, 0, false, null);

        var lines = Lines(DiagnosticReportFormatter.Format(Snapshot(emptyProfile)));

        Assert.Contains("Profilo di provisioning", lines);
        Assert.Contains("Nome del profilo: non disponibile", lines);
        Assert.Contains("Team: non disponibile", lines);
        Assert.Contains("Identificativo del team: non disponibile", lines);
        Assert.Contains("Scadenza: non disponibile", lines);
        Assert.Contains("Valido per tutti i dispositivi: Sì", lines);
        Assert.Contains("Dispositivi registrati: 0", lines);
        Assert.Contains("Debug consentito (get-task-allow): No", lines);
        Assert.Contains("Ambiente delle notifiche push (aps-environment): non disponibile", lines);
    }

    [Fact]
    public void Format_GenerationDate_UsesExplicitPatternWithOffset()
    {
        var lines = Lines(DiagnosticReportFormatter.Format(Snapshot()));

        Assert.Equal("Rapporto diagnostico", lines[0]);
        Assert.Equal("Data di generazione: 10/12/2026 09:46 UTC+01:00", lines[1]);
    }

    [Theory]
    [InlineData(0, "Data di generazione: 10/12/2026 09:46 UTC+00:00")]
    [InlineData(60, "Data di generazione: 10/12/2026 09:46 UTC+01:00")]
    [InlineData(120, "Data di generazione: 10/12/2026 09:46 UTC+02:00")]
    [InlineData(-300, "Data di generazione: 10/12/2026 09:46 UTC-05:00")]
    [InlineData(330, "Data di generazione: 10/12/2026 09:46 UTC+05:30")]
    public void Format_GenerationDate_ShowsTheOffset(int offsetMinutes, string expectedLine)
    {
        var generatedAt = new DateTimeOffset(2026, 12, 10, 9, 46, 0, TimeSpan.FromMinutes(offsetMinutes));

        var lines = Lines(DiagnosticReportFormatter.Format(Snapshot() with { GeneratedAt = generatedAt }));

        Assert.Contains(expectedLine, lines);
    }

    [Fact]
    public void Format_DateUsesLeadingZerosAndTwentyFourHourClock()
    {
        var generatedAt = new DateTimeOffset(2027, 3, 5, 18, 7, 0, TimeSpan.FromHours(1));

        var lines = Lines(DiagnosticReportFormatter.Format(Snapshot() with { GeneratedAt = generatedAt }));

        Assert.Contains("Data di generazione: 05/03/2027 18:07 UTC+01:00", lines);
    }

    [Theory]
    [InlineData("ar-SA")]
    [InlineData("fa-IR")]
    [InlineData("en-US")]
    [InlineData("it-IT")]
    [InlineData("de-DE")]
    public void Format_IsIndependentFromCurrentCulture(string cultureName)
    {
        var expected = DiagnosticReportFormatter.Format(Snapshot(SampleProfile));
        var previousCulture = CultureInfo.CurrentCulture;
        var previousUiCulture = CultureInfo.CurrentUICulture;

        try
        {
            CultureInfo.CurrentCulture = new CultureInfo(cultureName);
            CultureInfo.CurrentUICulture = new CultureInfo(cultureName);

            var report = DiagnosticReportFormatter.Format(Snapshot(SampleProfile));
            var lines = Lines(report);

            Assert.Equal(expected, report);
            Assert.Contains("Data di generazione: 10/12/2026 09:46 UTC+01:00", lines);
            Assert.Contains("Scadenza: 15/01/2027 09:30 UTC+00:00", lines);
            Assert.Contains("Dispositivi registrati: 3", lines);
        }
        finally
        {
            CultureInfo.CurrentCulture = previousCulture;
            CultureInfo.CurrentUICulture = previousUiCulture;
        }
    }

    [Fact]
    public void Format_UsesLineFeedOnly()
    {
        var report = DiagnosticReportFormatter.Format(Snapshot(SampleProfile));

        Assert.DoesNotContain("\r", report, StringComparison.Ordinal);
        Assert.Contains("\n", report, StringComparison.Ordinal);
        Assert.False(report.EndsWith('\n'));
    }

    [Fact]
    public void Format_EveryContentLine_UsesLabelColonValue()
    {
        string[] titles = ["Rapporto diagnostico", "Applicazione", "Installazione", "Dispositivo", "Profilo di provisioning"];

        var lines = Lines(DiagnosticReportFormatter.Format(Snapshot(SampleProfile)));

        foreach (var line in lines)
        {
            if (line.Length == 0 || titles.Contains(line))
            {
                continue;
            }

            var separator = line.IndexOf(": ", StringComparison.Ordinal);
            Assert.True(separator > 0, $"La riga «{line}» non rispetta il formato «Etichetta: valore».");
            Assert.False(string.IsNullOrWhiteSpace(line[(separator + 2)..]), $"La riga «{line}» non contiene un valore.");
        }
    }

    [Fact]
    public void Format_SectionsAreSeparatedByOneBlankLine()
    {
        var lines = Lines(DiagnosticReportFormatter.Format(Snapshot(SampleProfile)));

        foreach (var title in new[] { "Applicazione", "Installazione", "Dispositivo", "Profilo di provisioning" })
        {
            var index = Array.IndexOf(lines, title);
            Assert.True(index > 0);
            Assert.Equal(string.Empty, lines[index - 1]);
            Assert.NotEqual(string.Empty, lines[index + 1]);
        }
    }

    [Fact]
    public void Format_MissingValues_AreReportedAsUnavailable()
    {
        var snapshot = new DiagnosticSnapshot(
            "",
            "   ",
            BuildIdentity.Create(null, null, null),
            InstallChannel.Unknown,
            null,
            "",
            "",
            "",
            "",
            "",
            "",
            GeneratedAt,
            null);

        var lines = Lines(DiagnosticReportFormatter.Format(snapshot));

        Assert.Contains("Nome: non disponibile", lines);
        Assert.Contains("Identificativo del pacchetto: non disponibile", lines);
        Assert.Contains("Versione: non disponibile", lines);
        Assert.Contains("Numero di build: non disponibile", lines);
        Assert.Contains("Commit sorgente: non disponibile", lines);
        Assert.Contains("Canale: Canale non determinato", lines);
        Assert.Contains("Pacchetto di installazione: non disponibile", lines);
        Assert.Contains("Piattaforma: non disponibile", lines);
        Assert.Contains("Versione del sistema operativo: non disponibile", lines);
        Assert.Contains("Produttore: non disponibile", lines);
        Assert.Contains("Modello: non disponibile", lines);
        Assert.Contains("Tipo di dispositivo: non disponibile", lines);
        Assert.Contains("Formato: non disponibile", lines);
    }

    [Fact]
    public void Format_NullValuesInNonNullableFields_AreReportedAsUnavailable()
    {
        var snapshot = new DiagnosticSnapshot(
            null!,
            null!,
            null!,
            InstallChannel.Unknown,
            null,
            null!,
            null!,
            null!,
            null!,
            null!,
            null!,
            GeneratedAt,
            null);

        var lines = Lines(DiagnosticReportFormatter.Format(snapshot));

        Assert.Contains("Nome: non disponibile", lines);
        Assert.Contains("Versione: non disponibile", lines);
        Assert.Contains("Numero di build: non disponibile", lines);
        Assert.Contains("Commit sorgente: non disponibile", lines);
        Assert.Contains("Modello: non disponibile", lines);
    }

    [Fact]
    public void Format_ValuesWithLineBreaks_StayOnASingleLine()
    {
        var snapshot = Snapshot() with { Model = "Pixel\n9", Manufacturer = "Goo\r\ngle" };

        var lines = Lines(DiagnosticReportFormatter.Format(snapshot));

        Assert.Contains("Modello: Pixel 9", lines);
        Assert.Contains("Produttore: Goo gle", lines);
    }

    [Fact]
    public void Format_ValuesWithSurroundingSpaces_AreTrimmed()
    {
        var snapshot = Snapshot() with { AppName = "  Mobile Tools  ", OsVersion = " 15 " };

        var lines = Lines(DiagnosticReportFormatter.Format(snapshot));

        Assert.Contains("Nome: Mobile Tools", lines);
        Assert.Contains("Versione del sistema operativo: 15", lines);
    }

    [Theory]
    [InlineData(InstallChannel.AppStore)]
    [InlineData(InstallChannel.TestFlight)]
    [InlineData(InstallChannel.WindowsLocal)]
    [InlineData(InstallChannel.AdbShell)]
    public void Format_Channel_UsesTheChannelTitle(InstallChannel channel)
    {
        var lines = Lines(DiagnosticReportFormatter.Format(Snapshot() with { Channel = channel }));

        Assert.Contains("Canale: " + InstallChannelText.Title(channel), lines);
    }

    [Fact]
    public void Format_NullSnapshot_ThrowsArgumentNullException()
    {
        Assert.Throws<ArgumentNullException>(() => DiagnosticReportFormatter.Format(null!));
    }

    private static string[] Lines(string report) => report.Split('\n');

    private static DiagnosticSnapshot Snapshot(ProvisioningProfile? profile = null) => new(
        "Mobile Tools",
        "it.elettrondata.mobiletools",
        BuildIdentity.Create("1.0.0", "42", "abc1234def5678"),
        InstallChannel.GooglePlay,
        "com.android.vending",
        "Android",
        "15",
        "Google",
        "Pixel 9",
        "Fisico",
        "Telefono",
        GeneratedAt,
        profile);
}
