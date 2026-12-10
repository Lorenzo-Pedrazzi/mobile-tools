namespace MobileTools.Core;

public sealed record ProvisioningProfile(
    string? Name,
    string? TeamName,
    string? TeamIdentifier,
    DateTimeOffset? ExpirationDate,
    bool ProvisionsAllDevices,
    int ProvisionedDeviceCount,
    bool GetTaskAllow,
    string? ApsEnvironment);
