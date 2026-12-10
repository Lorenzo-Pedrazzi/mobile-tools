namespace MobileTools.Core;

public sealed record DiagnosticSnapshot(
    string AppName,
    string PackageId,
    BuildIdentity Build,
    InstallChannel Channel,
    string? InstallerPackage,
    string Platform,
    string OsVersion,
    string Manufacturer,
    string Model,
    string DeviceType,
    string Idiom,
    DateTimeOffset GeneratedAt,
    ProvisioningProfile? Profile);
