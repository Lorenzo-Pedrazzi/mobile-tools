using System.ComponentModel;
using System.Globalization;
using System.Runtime.CompilerServices;
using System.Windows.Input;
using MobileTools.App.Services;
using MobileTools.Core;

namespace MobileTools.App.ViewModels;

public sealed class MainViewModel : INotifyPropertyChanged
{
    private const string NotAvailable = "non disponibile";
    private const string NotApplicable = "non applicabile";
    private const string ReportTitle = "Rapporto diagnostico Mobile Tools";
    private const string DateTimePattern = "dd/MM/yyyy HH:mm:ss";
    private const string ExpirationPattern = "dd/MM/yyyy HH:mm";

    private readonly IAppInfo _appInfo;
    private readonly IDeviceInfo _deviceInfo;
    private readonly IClipboard _clipboard;
    private readonly IShare _share;
    private readonly IInstallSourceReader _installSourceReader;

    private DiagnosticSnapshot? _snapshot;

    private string _appName = NotAvailable;
    private string _packageId = NotAvailable;
    private string _version = NotAvailable;
    private string _buildNumber = NotAvailable;
    private string _commit = NotAvailable;
    private string _buildSummary = NotAvailable;
    private string _generatedAt = NotAvailable;
    private string _channelTitle = string.Empty;
    private string _channelDescription = string.Empty;
    private string _installerPackage = NotAvailable;
    private bool _hasProfile;
    private string _profileName = NotAvailable;
    private string _profileTeam = NotAvailable;
    private string _profileExpiration = NotAvailable;
    private string _profileDevices = NotAvailable;
    private string _profileDebugging = NotAvailable;
    private string _profilePushEnvironment = NotAvailable;
    private string _platformText = NotAvailable;
    private string _osVersion = NotAvailable;
    private string _manufacturer = NotAvailable;
    private string _model = NotAvailable;
    private string _deviceTypeText = NotAvailable;
    private string _idiomText = NotAvailable;
    private string _statusMessage = string.Empty;
    private bool _hasStatusMessage;
    private bool _isStatusError;

    public MainViewModel(
        IAppInfo appInfo,
        IDeviceInfo deviceInfo,
        IClipboard clipboard,
        IShare share,
        IInstallSourceReader installSourceReader)
    {
        ArgumentNullException.ThrowIfNull(appInfo);
        ArgumentNullException.ThrowIfNull(deviceInfo);
        ArgumentNullException.ThrowIfNull(clipboard);
        ArgumentNullException.ThrowIfNull(share);
        ArgumentNullException.ThrowIfNull(installSourceReader);

        _appInfo = appInfo;
        _deviceInfo = deviceInfo;
        _clipboard = clipboard;
        _share = share;
        _installSourceReader = installSourceReader;

        RefreshCommand = new Command(Refresh);
        CopyReportCommand = new AsyncCommand(CopyReportAsync);
        ShareReportCommand = new AsyncCommand(ShareReportAsync);
    }

    public event PropertyChangedEventHandler? PropertyChanged;

    public ICommand RefreshCommand { get; }

    public ICommand CopyReportCommand { get; }

    public ICommand ShareReportCommand { get; }

    public string AppName
    {
        get => _appName;
        private set => SetProperty(ref _appName, value);
    }

    public string PackageId
    {
        get => _packageId;
        private set => SetProperty(ref _packageId, value);
    }

    public string Version
    {
        get => _version;
        private set => SetProperty(ref _version, value);
    }

    public string BuildNumber
    {
        get => _buildNumber;
        private set => SetProperty(ref _buildNumber, value);
    }

    public string Commit
    {
        get => _commit;
        private set => SetProperty(ref _commit, value);
    }

    public string BuildSummary
    {
        get => _buildSummary;
        private set => SetProperty(ref _buildSummary, value);
    }

    public string GeneratedAt
    {
        get => _generatedAt;
        private set => SetProperty(ref _generatedAt, value);
    }

    public string ChannelTitle
    {
        get => _channelTitle;
        private set => SetProperty(ref _channelTitle, value);
    }

    public string ChannelDescription
    {
        get => _channelDescription;
        private set => SetProperty(ref _channelDescription, value);
    }

    public string InstallerPackage
    {
        get => _installerPackage;
        private set => SetProperty(ref _installerPackage, value);
    }

    public bool HasProfile
    {
        get => _hasProfile;
        private set => SetProperty(ref _hasProfile, value);
    }

    public string ProfileName
    {
        get => _profileName;
        private set => SetProperty(ref _profileName, value);
    }

    public string ProfileTeam
    {
        get => _profileTeam;
        private set => SetProperty(ref _profileTeam, value);
    }

    public string ProfileExpiration
    {
        get => _profileExpiration;
        private set => SetProperty(ref _profileExpiration, value);
    }

    public string ProfileDevices
    {
        get => _profileDevices;
        private set => SetProperty(ref _profileDevices, value);
    }

    public string ProfileDebugging
    {
        get => _profileDebugging;
        private set => SetProperty(ref _profileDebugging, value);
    }

    public string ProfilePushEnvironment
    {
        get => _profilePushEnvironment;
        private set => SetProperty(ref _profilePushEnvironment, value);
    }

    public string PlatformText
    {
        get => _platformText;
        private set => SetProperty(ref _platformText, value);
    }

    public string OsVersion
    {
        get => _osVersion;
        private set => SetProperty(ref _osVersion, value);
    }

    public string Manufacturer
    {
        get => _manufacturer;
        private set => SetProperty(ref _manufacturer, value);
    }

    public string Model
    {
        get => _model;
        private set => SetProperty(ref _model, value);
    }

    public string DeviceTypeText
    {
        get => _deviceTypeText;
        private set => SetProperty(ref _deviceTypeText, value);
    }

    public string IdiomText
    {
        get => _idiomText;
        private set => SetProperty(ref _idiomText, value);
    }

    public string StatusMessage
    {
        get => _statusMessage;
        private set => SetProperty(ref _statusMessage, value);
    }

    public bool HasStatusMessage
    {
        get => _hasStatusMessage;
        private set => SetProperty(ref _hasStatusMessage, value);
    }

    public bool IsStatusError
    {
        get => _isStatusError;
        private set => SetProperty(ref _isStatusError, value);
    }

    public void EnsureLoaded()
    {
        if (_snapshot is null)
        {
            Load();
        }
    }

    public void Refresh()
    {
        var snapshot = Load();
        var time = snapshot.GeneratedAt.ToString("HH:mm:ss", CultureInfo.InvariantCulture);
        ShowStatus("Dati aggiornati alle " + time + ".", isError: false);
    }

    private async Task CopyReportAsync()
    {
        try
        {
            var report = DiagnosticReportFormatter.Format(CurrentSnapshot());
            await _clipboard.SetTextAsync(report);
            ShowStatus("Rapporto copiato negli appunti.", isError: false);
        }
        catch (Exception)
        {
            ShowStatus("Non è stato possibile copiare il rapporto negli appunti.", isError: true);
        }
    }

    private async Task ShareReportAsync()
    {
        try
        {
            var snapshot = CurrentSnapshot();
            var report = DiagnosticReportFormatter.Format(snapshot);
            ClearStatus();
            await _share.RequestAsync(new ShareTextRequest
            {
                Title = ReportTitle,
                Subject = ReportTitle + " " + snapshot.Build.Describe(),
                Text = report,
            });
        }
        catch (Exception)
        {
            ShowStatus("Non è stato possibile avviare la condivisione del rapporto.", isError: true);
        }
    }

    private DiagnosticSnapshot CurrentSnapshot() => _snapshot ?? Load();

    private DiagnosticSnapshot Load()
    {
        var snapshot = CreateSnapshot();
        _snapshot = snapshot;
        Apply(snapshot);
        return snapshot;
    }

    private DiagnosticSnapshot CreateSnapshot()
    {
        var build = BuildIdentity.Create(
            TryRead(() => _appInfo.VersionString),
            TryRead(() => _appInfo.BuildString),
            BuildInfo.Commit);

        var source = ReadInstallSource();
        var installer = string.IsNullOrWhiteSpace(source.InstallerPackage) ? null : source.InstallerPackage.Trim();

        return new DiagnosticSnapshot(
            AppName: TextOrNotAvailable(TryRead(() => _appInfo.Name)),
            PackageId: TextOrNotAvailable(TryRead(() => _appInfo.PackageName)),
            Build: build,
            Channel: source.Channel,
            InstallerPackage: installer,
            Platform: DescribePlatform(),
            OsVersion: DescribeOsVersion(),
            Manufacturer: TextOrNotAvailable(TryRead(() => _deviceInfo.Manufacturer)),
            Model: TextOrNotAvailable(TryRead(() => _deviceInfo.Model)),
            DeviceType: DescribeDeviceType(_deviceInfo.DeviceType),
            Idiom: DescribeIdiom(_deviceInfo.Idiom),
            GeneratedAt: DateTimeOffset.Now,
            Profile: source.Profile);
    }

    private InstallSourceResult ReadInstallSource()
    {
        try
        {
            return _installSourceReader.Read();
        }
        catch (Exception)
        {
            return new InstallSourceResult(InstallChannel.Unknown, null, null);
        }
    }

    private void Apply(DiagnosticSnapshot snapshot)
    {
        AppName = snapshot.AppName;
        PackageId = snapshot.PackageId;
        Version = snapshot.Build.Version;
        BuildNumber = snapshot.Build.BuildNumber;
        Commit = snapshot.Build.ShortCommit ?? NotAvailable;
        BuildSummary = snapshot.Build.Describe();
        GeneratedAt = snapshot.GeneratedAt.ToString(DateTimePattern, CultureInfo.InvariantCulture);
        ChannelTitle = InstallChannelText.Title(snapshot.Channel);
        ChannelDescription = InstallChannelText.Description(snapshot.Channel);
        InstallerPackage = snapshot.InstallerPackage
            ?? (_deviceInfo.Platform == DevicePlatform.Android ? NotAvailable : NotApplicable);
        PlatformText = snapshot.Platform;
        OsVersion = snapshot.OsVersion;
        Manufacturer = snapshot.Manufacturer;
        Model = snapshot.Model;
        DeviceTypeText = snapshot.DeviceType;
        IdiomText = snapshot.Idiom;
        ApplyProfile(snapshot.Profile, snapshot.GeneratedAt);
    }

    private void ApplyProfile(ProvisioningProfile? profile, DateTimeOffset now)
    {
        if (profile is null)
        {
            HasProfile = false;
            ProfileName = NotAvailable;
            ProfileTeam = NotAvailable;
            ProfileExpiration = NotAvailable;
            ProfileDevices = NotAvailable;
            ProfileDebugging = NotAvailable;
            ProfilePushEnvironment = NotAvailable;
            return;
        }

        ProfileName = TextOrNotAvailable(profile.Name);
        ProfileTeam = DescribeTeam(profile.TeamName, profile.TeamIdentifier);
        ProfileExpiration = DescribeExpiration(profile.ExpirationDate, now);
        ProfileDevices = DescribeDevices(profile);
        ProfileDebugging = profile.GetTaskAllow ? "Sì" : "No";
        ProfilePushEnvironment = DescribePushEnvironment(profile.ApsEnvironment);
        HasProfile = true;
    }

    private string DescribePlatform()
    {
        var platform = _deviceInfo.Platform;
        if (platform == DevicePlatform.Android)
        {
            return "Android";
        }

        if (platform == DevicePlatform.iOS)
        {
            return _deviceInfo.Idiom == DeviceIdiom.Tablet ? "iPadOS" : "iOS";
        }

        if (platform == DevicePlatform.WinUI)
        {
            return "Windows";
        }

        if (platform == DevicePlatform.MacCatalyst)
        {
            return "macOS (Mac Catalyst)";
        }

        if (platform == DevicePlatform.macOS)
        {
            return "macOS";
        }

        if (platform == DevicePlatform.Unknown)
        {
            return NotAvailable;
        }

        return TextOrNotAvailable(platform.ToString());
    }

    private string DescribeOsVersion()
    {
        var version = TextOrNotAvailable(TryRead(() => _deviceInfo.VersionString));
#if ANDROID
        var apiLevel = ((int)global::Android.OS.Build.VERSION.SdkInt).ToString(CultureInfo.InvariantCulture);
        return version + " (livello API " + apiLevel + ")";
#else
        return version;
#endif
    }

    private static string DescribeDeviceType(DeviceType deviceType) => deviceType switch
    {
        DeviceType.Physical => "Dispositivo fisico",
        DeviceType.Virtual => "Dispositivo virtuale (emulatore o simulatore)",
        _ => NotAvailable,
    };

    private static string DescribeIdiom(DeviceIdiom idiom)
    {
        if (idiom == DeviceIdiom.Phone)
        {
            return "Telefono";
        }

        if (idiom == DeviceIdiom.Tablet)
        {
            return "Tablet";
        }

        if (idiom == DeviceIdiom.Desktop)
        {
            return "Computer";
        }

        if (idiom == DeviceIdiom.TV)
        {
            return "Televisore";
        }

        if (idiom == DeviceIdiom.Watch)
        {
            return "Orologio";
        }

        return NotAvailable;
    }

    private static string DescribeTeam(string? teamName, string? teamIdentifier)
    {
        var hasName = !string.IsNullOrWhiteSpace(teamName);
        var hasIdentifier = !string.IsNullOrWhiteSpace(teamIdentifier);

        if (hasName && hasIdentifier)
        {
            return teamName!.Trim() + " (" + teamIdentifier!.Trim() + ")";
        }

        if (hasName)
        {
            return teamName!.Trim();
        }

        if (hasIdentifier)
        {
            return teamIdentifier!.Trim();
        }

        return NotAvailable;
    }

    private static string DescribeExpiration(DateTimeOffset? expiration, DateTimeOffset now)
    {
        if (expiration is not { } value)
        {
            return NotAvailable;
        }

        var text = value.ToLocalTime().ToString(ExpirationPattern, CultureInfo.InvariantCulture);
        if (value <= now)
        {
            return text + " (profilo scaduto)";
        }

        var days = (int)Math.Floor((value - now).TotalDays);
        return days switch
        {
            0 => text + " (scadenza entro 24 ore)",
            1 => text + " (validità residua: 1 giorno)",
            _ => text + " (validità residua: " + days.ToString(CultureInfo.InvariantCulture) + " giorni)",
        };
    }

    private static string DescribeDevices(ProvisioningProfile profile)
    {
        if (profile.ProvisionsAllDevices)
        {
            return "Tutti i dispositivi dell'organizzazione";
        }

        return profile.ProvisionedDeviceCount switch
        {
            <= 0 => "Nessun dispositivo elencato nel profilo",
            1 => "1 dispositivo registrato",
            var count => count.ToString(CultureInfo.InvariantCulture) + " dispositivi registrati",
        };
    }

    private static string DescribePushEnvironment(string? environment)
    {
        if (string.IsNullOrWhiteSpace(environment))
        {
            return "non configurato";
        }

        var value = environment.Trim();
        return value.ToLowerInvariant() switch
        {
            "production" => "Produzione",
            "development" => "Sviluppo",
            _ => value,
        };
    }

    private static string? TryRead(Func<string?> read)
    {
        try
        {
            return read();
        }
        catch (Exception)
        {
            return null;
        }
    }

    private static string TextOrNotAvailable(string? value)
        => string.IsNullOrWhiteSpace(value) ? NotAvailable : value.Trim();

    private void ShowStatus(string message, bool isError)
    {
        StatusMessage = message;
        IsStatusError = isError;
        HasStatusMessage = message.Length > 0;
        Announce(message);
    }

    private void ClearStatus()
    {
        StatusMessage = string.Empty;
        IsStatusError = false;
        HasStatusMessage = false;
    }

    private static void Announce(string message)
    {
        if (string.IsNullOrEmpty(message))
        {
            return;
        }

        try
        {
            SemanticScreenReader.Default.Announce(message);
        }
        catch (Exception)
        {
            return;
        }
    }

    private void SetProperty<T>(ref T field, T value, [CallerMemberName] string? propertyName = null)
    {
        if (EqualityComparer<T>.Default.Equals(field, value))
        {
            return;
        }

        field = value;
        PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(propertyName));
    }
}
