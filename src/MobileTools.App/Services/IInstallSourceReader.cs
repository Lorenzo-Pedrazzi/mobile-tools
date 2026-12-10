using MobileTools.Core;

namespace MobileTools.App.Services;

public interface IInstallSourceReader
{
    InstallSourceResult Read();
}

public sealed record InstallSourceResult(InstallChannel Channel, string? InstallerPackage, ProvisioningProfile? Profile);
