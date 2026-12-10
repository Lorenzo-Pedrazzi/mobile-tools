using MobileTools.Core;

namespace MobileTools.App.Services;

public sealed class UnsupportedPlatformInstallSourceReader : IInstallSourceReader
{
    public InstallSourceResult Read() => new(InstallChannel.Unknown, null, null);
}
